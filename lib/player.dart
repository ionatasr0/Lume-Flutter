import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'diary.dart';
import 'library.dart';
import 'song.dart';
import 'window.dart';

/// Um lugar na fila. A chave diferencia a mesma música colocada duas vezes.
class QueueEntry {
  QueueEntry(this.song) : key = _next++;
  static int _next = 0;
  final Song song;
  final int key;
}

/// O motor: just_audio toca, audio_service cuida da notificação e do segundo plano.
/// [items] é a fila inteira; o just_audio recebe só a faixa atual e as próximas ([_loaded]).
class LumePlayer extends BaseAudioHandler with SeekHandler, ChangeNotifier {
  LumePlayer() {
    audio.playbackEventStream.listen(_broadcast, onError: (Object e, StackTrace s) => _failed(e));
    audio.errorStream.listen(_failed);
    audio.currentIndexStream.listen(_onIndex);
    audio.playingStream.listen((playing) {
      Diary.note(playing ? 'Tocando' : 'Pausado');
      // Pausado por muito tempo: solta o serviço, pra não gastar bateria à toa.
      _idle?.cancel();
      if (!playing) _idle = Timer(const Duration(minutes: 10), stop);
      notifyListeners();
    });
    audio.processingStateStream.listen((s) {
      if (s == ProcessingState.buffering && audio.playing) Diary.note('Motor ficou sem áudio pronto (buffer)');
      if (s == ProcessingState.completed) _onEnd();
    });
  }

  static const _ahead = 5;

  final AudioPlayer audio = AudioPlayer(maxSkipsOnError: 3);
  final List<QueueEntry> items = [];
  final List<QueueEntry> _loaded = [];
  List<Song> _source = const [];
  int index = 0;
  bool shuffled = false;
  LoopMode loop = LoopMode.off;
  String? error;
  int? _published;
  Timer? _idle;
  Future<void> _work = Future.value();
  bool _loading = false;

  QueueEntry? get current => index >= 0 && index < items.length ? items[index] : null;
  List<QueueEntry> get upcoming => index + 1 < items.length ? items.sublist(index + 1) : const [];

  AudioSource _sourceOf(QueueEntry e) => AudioSource.uri(Uri.parse(e.song.uri));

  void _failed(Object e) {
    Diary.note('ERRO no motor (${current?.song.format}): $e');
    error = 'Não consegui tocar esse arquivo.';
    notifyListeners();
  }

  void _onIndex(int? i) {
    if (i == null || _loading || i >= _loaded.length) return;
    final at = items.indexOf(_loaded[i]);
    if (at < 0) return;
    if (at != index) error = null;
    index = at;
    _publish();
    notifyListeners();
    _sync();
  }

  Future<void> _onEnd() async {
    if (_loading || items.isEmpty) return;
    if (index + 1 < items.length) {
      await _load(index + 1);
    } else {
      await audio.pause();
      await _load(0, play: false);
    }
  }

  /// As mexidas no motor vão uma de cada vez, na ordem em que foram pedidas.
  Future<void> _queueWork(Future<void> Function() job) => _work = _work.then((_) async {
        try {
          await job();
        } on PlayerInterruptedException {
          // Outra música foi pedida no meio do caminho; normal.
        } on PlayerException catch (e) {
          _failed(e);
        }
      });

  Future<void> _load(int at, {bool play = true}) {
    index = at;
    error = null;
    _publish();
    notifyListeners();
    return _queueWork(() async {
      // Se já pediram outra depois desta, pula direto pra última.
      if (at != index || at >= items.length) return;
      _loading = true;
      try {
        _loaded
          ..clear()
          ..add(items[at])
          ..addAll(nextUp(items, at, ahead: _ahead, wrap: loop == LoopMode.all));
        await audio.setAudioSources(_loaded.map(_sourceOf).toList(), initialIndex: 0, initialPosition: Duration.zero);
      } finally {
        _loading = false;
      }
      if (play) unawaited(audio.play());
    });
  }

  /// Deixa o motor com as próximas faixas certas, trocando só o que mudou.
  Future<void> _sync() => _queueWork(() async {
        final at = audio.currentIndex;
        if (at == null || at >= _loaded.length || items.isEmpty) return;
        final want = nextUp(items, items.indexOf(_loaded[at]), ahead: _ahead, wrap: loop == LoopMode.all);
        final have = _loaded.sublist(at + 1);
        final same = samePrefix(have, want);
        final cut = at + 1 + same;
        if (cut < _loaded.length) {
          final end = _loaded.length;
          _loaded.removeRange(cut, end);
          await audio.removeAudioSourceRange(cut, end);
        }
        if (same < want.length) {
          final add = want.sublist(same);
          _loaded.addAll(add);
          await audio.addAudioSources(add.map(_sourceOf).toList());
        }
      });

  Future<void> playSongs(List<Song> songs, {int start = 0, bool shuffle = false}) async {
    if (songs.isEmpty) return;
    _source = songs;
    shuffled = shuffle;
    final list = songs.map(QueueEntry.new).toList();
    if (shuffle) list.shuffle(Random());
    items
      ..clear()
      ..addAll(list);
    _published = null;
    await _load(shuffle ? 0 : start);
  }

  Future<void> _edited() {
    notifyListeners();
    return _sync();
  }

  Future<void> playNext(Song song) async {
    if (items.isEmpty) return playSongs([song]);
    items.insert(index + 1, QueueEntry(song));
    await _edited();
  }

  Future<void> addToQueue(Song song) async {
    if (items.isEmpty) return playSongs([song]);
    items.add(QueueEntry(song));
    await _edited();
  }

  Future<void> jumpTo(int i) => _load(i);

  Future<void> removeAt(int i) async {
    if (i <= index || i >= items.length) return;
    items.removeAt(i);
    await _edited();
  }

  Future<void> move(int from, int to) async {
    if (from == to) return;
    items.insert(to, items.removeAt(from));
    await _edited();
  }

  Future<void> clearUpcoming() async {
    if (index + 1 >= items.length) return;
    items.removeRange(index + 1, items.length);
    await _edited();
  }

  /// Embaralha (ou desembaralha) só o que ainda vai tocar.
  Future<void> toggleShuffle() async {
    shuffled = !shuffled;
    final tail = List<QueueEntry>.of(upcoming);
    if (shuffled) {
      tail.shuffle(Random());
    } else {
      final order = {for (var i = 0; i < _source.length; i++) _source[i].id: i};
      tail.sort((a, b) => (order[a.song.id] ?? _source.length).compareTo(order[b.song.id] ?? _source.length));
    }
    items.replaceRange(index + 1, items.length, tail);
    await _edited();
  }

  Future<void> cycleRepeat() async {
    loop = switch (loop) { LoopMode.off => LoopMode.all, LoopMode.all => LoopMode.one, LoopMode.one => LoopMode.off };
    notifyListeners();
    // "Repetir fila" é a gente que faz, já que o motor só conhece as próximas.
    await audio.setLoopMode(loop == LoopMode.one ? LoopMode.one : LoopMode.off);
    await _sync();
  }

  Future<void> toggle() => audio.playing ? pause() : play();

  @override
  Future<void> play() => audio.play();

  @override
  Future<void> pause() => audio.pause();

  @override
  Future<void> seek(Duration position) => audio.seek(position);

  @override
  Future<void> skipToNext() async {
    if (index + 1 < items.length) {
      await _load(index + 1);
    } else if (loop == LoopMode.all && items.isNotEmpty) {
      await _load(0);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (audio.position > const Duration(seconds: 3) || index == 0) {
      await audio.seek(Duration.zero);
    } else {
      await _load(index - 1);
    }
  }

  @override
  Future<void> stop() async {
    _idle?.cancel();
    Diary.note('Serviço parado');
    await audio.stop();
    await super.stop();
  }

  Future<void> _publish() async {
    final e = current;
    if (e == null || _published == e.key) return;
    _published = e.key;
    final song = e.song;
    final item = MediaItem(
      id: song.uri,
      title: song.title,
      artist: song.artist,
      duration: Duration(milliseconds: song.durationMs),
    );
    mediaItem.add(item);
    // A capa da notificação vai por um arquivo temporário.
    try {
      final bytes = await Library.large(song);
      if (bytes == null || _published != e.key) return;
      final file = File('${Directory.systemTemp.path}/capa_${song.id}.jpg');
      await file.writeAsBytes(bytes);
      if (_published == e.key) mediaItem.add(item.copyWith(artUri: file.uri));
    } on FileSystemException {
      // Sem capa na notificação; a música continua normal.
    }
  }

  void _broadcast(PlaybackEvent event) {
    playbackState.add(playbackState.value.copyWith(
      controls: [MediaControl.skipToPrevious, audio.playing ? MediaControl.pause : MediaControl.play, MediaControl.skipToNext],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (audio.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: audio.playing,
      updatePosition: audio.position,
      bufferedPosition: audio.bufferedPosition,
      speed: audio.speed,
      queueIndex: event.currentIndex,
    ));
  }
}
