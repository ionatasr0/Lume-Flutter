import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'diary.dart';
import 'song.dart';

/// Um lugar na fila. A chave diferencia a mesma música colocada duas vezes.
class QueueEntry {
  const QueueEntry(this.song, this.key);
  final Song song;
  final int key;
}

/// Na ordem dos números que o motor usa.
enum Loop { off, one, all }

/// O espelho do player. Quem toca, guarda a fila e cuida da notificação é o motor Lume, no lado
/// Android; aqui ficam os comandos e o último estado que ele contou.
class LumePlayer extends ChangeNotifier {
  static const _commands = MethodChannel('lume/player');
  static const _states = EventChannel('lume/player/state');

  final Map<int, Song> _songs = {};
  Int64List _ids = Int64List(0);
  Int32List _keys = Int32List(0);
  List<int> _order = const [];
  List<QueueEntry>? _upcoming;

  int index = 0;
  bool playing = false;
  bool shuffled = false;
  Loop loop = Loop.off;
  String origin = '';
  String? error;
  Duration duration = Duration.zero;

  double _speed = 1;
  int _baseMs = 0;
  final Stopwatch _since = Stopwatch()..start();
  Timer? _pulse;
  int _underruns = 0;
  StreamSubscription<Object?>? _subscription;

  void connect() {
    _subscription ??= _states.receiveBroadcastStream().listen(
      (state) => apply(state as Map<Object?, Object?>),
      onError: (Object e) => Diary.note('ERRO na ligação com o motor: $e'),
    );
  }

  @override
  void dispose() {
    _pulse?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  QueueEntry? _entry(int i) {
    if (i < 0 || i >= _ids.length) return null;
    final song = _songs[_ids[i]];
    return song == null ? null : QueueEntry(song, _keys[i]);
  }

  QueueEntry? get current => _entry(index);

  /// O que toca depois da atual, na ordem certa (também no aleatório).
  List<QueueEntry> get upcoming => _upcoming ??= [for (final i in _order) ?_entry(i)];

  /// Calculada aqui entre um aviso e outro do motor, para não perguntar a cada quadro.
  Duration get position {
    final ms = _baseMs + (playing ? (_since.elapsedMilliseconds * _speed).round() : 0);
    return Duration(milliseconds: duration > Duration.zero ? ms.clamp(0, duration.inMilliseconds) : ms);
  }

  void _setPosition(int ms) {
    _baseMs = ms;
    _since.reset();
  }

  /// Os dados completos das músicas, quando a biblioteca carrega.
  void learn(List<Song> songs) {
    _remember(songs);
    _upcoming = null;
    notifyListeners();
  }

  @visibleForTesting
  void apply(Map<Object?, Object?> s) {
    for (final raw in (s['songs'] as List<Object?>?) ?? const []) {
      final song = Song.fromMap(raw as Map<Object?, Object?>);
      _songs.putIfAbsent(song.id, () => song);
    }
    _ids = s['ids'] as Int64List? ?? _ids;
    _keys = s['keys'] as Int32List? ?? _keys;
    _order = s['upcoming'] as Int32List;
    _upcoming = null;
    final before = playing;
    index = s['index'] as int;
    playing = s['playing'] as bool;
    shuffled = s['shuffle'] as bool;
    loop = Loop.values[s['repeat'] as int];
    origin = s['origin'] as String;
    duration = Duration(milliseconds: s['durationMs'] as int);
    _speed = s['speed'] as double;
    _setPosition(s['positionMs'] as int);
    if (before != playing) Diary.note(playing ? 'Tocando' : 'Pausado');
    final failure = s['error'] as String?;
    if (failure != null && failure != error) Diary.note('ERRO no motor (${current?.song.format}): $failure');
    error = failure;
    _schedulePulse(const Duration(milliseconds: 600));
    notifyListeners();
  }

  /// Acerta o relógio com o que já saiu no alto-falante e vigia falhas de som.
  void _schedulePulse(Duration wait) {
    _pulse?.cancel();
    if (!playing) return;
    _pulse = Timer(wait, () async {
      try {
        final p = await _commands.invokeMapMethod<String, Object?>('pulse');
        if (p == null || !playing) return;
        _setPosition(p['positionMs'] as int);
        final underruns = p['underruns'] as int;
        if (underruns > _underruns) Diary.note('Falha de som: a saída ficou vazia (${underruns - _underruns}x)');
        _underruns = underruns;
      } on PlatformException catch (e) {
        Diary.note('ERRO ao ler a posição: ${e.message}');
      }
      _schedulePulse(const Duration(seconds: 5));
    });
  }

  Future<void> _send(String method, [Map<String, Object?>? args]) async {
    try {
      await _commands.invokeMethod<void>(method, args);
    } on PlatformException catch (e) {
      Diary.note('ERRO no comando $method: ${e.message}');
    }
  }

  Future<void> playSongs(List<Song> songs, {int start = 0, bool shuffle = false, String? from}) {
    _remember(songs);
    return _send('play', {'ids': Int64List.fromList([for (final s in songs) s.id]), 'start': start, 'shuffle': shuffle, 'from': from});
  }

  void _remember(List<Song> songs) {
    for (final s in songs) {
      _songs[s.id] = s;
    }
  }

  Future<void> playNext(Song song) => _send('playNext', {'id': song.id});
  Future<void> addToQueue(Song song) => _send('addToQueue', {'id': song.id});
  Future<void> jumpTo(QueueEntry e) => _send('jumpTo', {'key': e.key});
  Future<void> remove(QueueEntry e) => _send('remove', {'key': e.key});
  Future<void> clearUpcoming() => _send('clearUpcoming');
  Future<void> toggleShuffle() => _send('shuffle');
  Future<void> cycleRepeat() => _send('repeat');
  Future<void> toggle() => _send('toggle');
  Future<void> skipToNext() => _send('next');
  Future<void> skipToPrevious() => _send('previous');

  /// [from] e [to] são posições em [upcoming]. A lista muda na hora e o motor confirma depois.
  Future<void> move(int from, int to) async {
    final list = [...upcoming];
    if (from == to || from >= list.length || to >= list.length) return;
    final moved = list[from];
    final target = list[to];
    list.insert(to, list.removeAt(from));
    _upcoming = list;
    notifyListeners();
    await _send('move', {'key': moved.key, 'target': target.key});
  }

  Future<void> seek(Duration to) {
    _setPosition(to.inMilliseconds);
    return _send('seek', {'ms': to.inMilliseconds});
  }

  /// O que o motor está fazendo agora, para o Diagnóstico.
  Future<Map<String, Object?>> engine() async {
    try {
      return await _commands.invokeMapMethod<String, Object?>('engine') ?? const {};
    } on PlatformException {
      return const {};
    }
  }
}
