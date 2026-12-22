import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'library.dart';
import 'song.dart';

/// Um lugar na fila. A chave diferencia a mesma música colocada duas vezes.
class QueueEntry {
  QueueEntry(this.song) : key = _next++;
  static int _next = 0;
  final Song song;
  final int key;
}

/// O motor: just_audio toca, audio_service cuida da notificação e do segundo plano.
/// A ordem de [items] é sempre a ordem real de tocar, inclusive no aleatório.
class LumePlayer extends BaseAudioHandler with SeekHandler, ChangeNotifier {
  LumePlayer() {
    audio.playbackEventStream.listen(_broadcast, onError: (Object e, StackTrace s) {
      error = 'Não consegui tocar esse arquivo.';
      notifyListeners();
    });
    audio.currentIndexStream.listen((i) {
      if (i == null) return;
      index = i;
      _publish();
      notifyListeners();
    });
    audio.playingStream.listen((_) => notifyListeners());
    audio.processingStateStream.listen((s) async {
      if (s == ProcessingState.completed && items.isNotEmpty) {
        await audio.pause();
        await audio.seek(Duration.zero, index: 0);
      }
    });
  }

  final AudioPlayer audio = AudioPlayer();
  final List<QueueEntry> items = [];
  List<Song> _source = const [];
  int index = 0;
  bool shuffled = false;
  LoopMode loop = LoopMode.off;
  String? error;
  int? _published;

  QueueEntry? get current => index >= 0 && index < items.length ? items[index] : null;
  List<QueueEntry> get upcoming => index + 1 < items.length ? items.sublist(index + 1) : const [];

  AudioSource _sourceOf(QueueEntry e) => AudioSource.uri(Uri.parse(e.song.uri));

  Future<void> playSongs(List<Song> songs, {int start = 0, bool shuffle = false}) async {
    if (songs.isEmpty) return;
    error = null;
    _source = List.of(songs);
    shuffled = shuffle;
    final list = songs.map(QueueEntry.new).toList();
    var first = start;
    if (shuffle) {
      list.shuffle(Random());
      first = 0;
    }
    items
      ..clear()
      ..addAll(list);
    index = first;
    _published = null;
    await audio.setAudioSources(items.map(_sourceOf).toList(), initialIndex: first, initialPosition: Duration.zero);
    _publish();
    notifyListeners();
    audio.play();
  }

  Future<void> playNext(Song song) async {
    if (items.isEmpty) return playSongs([song]);
    final e = QueueEntry(song);
    final at = index + 1;
    items.insert(at, e);
    notifyListeners();
    await audio.insertAudioSource(at, _sourceOf(e));
  }

  Future<void> addToQueue(Song song) async {
    if (items.isEmpty) return playSongs([song]);
    final e = QueueEntry(song);
    items.add(e);
    notifyListeners();
    await audio.addAudioSource(_sourceOf(e));
  }

  Future<void> jumpTo(int i) async {
    await audio.seek(Duration.zero, index: i);
    audio.play();
  }

  Future<void> removeAt(int i) async {
    if (i <= index || i >= items.length) return;
    items.removeAt(i);
    notifyListeners();
    await audio.removeAudioSourceAt(i);
  }

  Future<void> move(int from, int to) async {
    if (from == to) return;
    items.insert(to, items.removeAt(from));
    notifyListeners();
    await audio.moveAudioSource(from, to);
  }

  Future<void> clearUpcoming() async {
    final from = index + 1;
    final end = items.length;
    if (from >= end) return;
    items.removeRange(from, end);
    notifyListeners();
    await audio.removeAudioSourceRange(from, end);
  }

  /// Embaralha (ou desembaralha) só o que ainda vai tocar.
  Future<void> toggleShuffle() async {
    shuffled = !shuffled;
    final from = index + 1;
    final end = items.length;
    final tail = List<QueueEntry>.of(upcoming);
    if (tail.length < 2) {
      notifyListeners();
      return;
    }
    if (shuffled) {
      tail.shuffle(Random());
    } else {
      final order = {for (var i = 0; i < _source.length; i++) _source[i].id: i};
      tail.sort((a, b) => (order[a.song.id] ?? _source.length).compareTo(order[b.song.id] ?? _source.length));
    }
    items.replaceRange(from, end, tail);
    notifyListeners();
    await audio.removeAudioSourceRange(from, end);
    await audio.addAudioSources(tail.map(_sourceOf).toList());
  }

  Future<void> cycleRepeat() async {
    loop = switch (loop) { LoopMode.off => LoopMode.all, LoopMode.all => LoopMode.one, LoopMode.one => LoopMode.off };
    notifyListeners();
    await audio.setLoopMode(loop);
  }

  Future<void> toggle() => audio.playing ? pause() : play();

  @override
  Future<void> play() => audio.play();

  @override
  Future<void> pause() => audio.pause();

  @override
  Future<void> seek(Duration position) => audio.seek(position);

  @override
  Future<void> skipToNext() => audio.seekToNext();

  @override
  Future<void> skipToPrevious() async {
    if (audio.position > const Duration(seconds: 3) || !audio.hasPrevious) {
      await audio.seek(Duration.zero);
    } else {
      await audio.seekToPrevious();
    }
  }

  @override
  Future<void> stop() async {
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
      final bytes = await Library.art(song, 512);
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
