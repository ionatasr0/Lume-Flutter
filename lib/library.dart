import 'dart:collection';

import 'package:flutter/services.dart';

import 'song.dart';

/// Fala com o lado Kotlin. As capas ficam guardadas pra não carregar de novo ao rolar.
class Library {
  static const _channel = MethodChannel('lume/library');

  static Future<bool> permission() async => await _channel.invokeMethod<bool>('permission') ?? false;

  static Future<List<Song>> songs() async {
    final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('songs') ?? const [];
    return raw.map(Song.fromMap).toList();
  }

  /// Miniaturas prontas, pra aparecer na hora ao rolar de volta.
  static final _small = LinkedHashMap<int, Uint8List?>();
  static final _waiting = <_ArtRequest>[];
  static int _running = 0;

  static bool hasSmall(Song song) => _small.containsKey(song.id);
  static Uint8List? small(Song song) => _small[song.id];

  /// Pede uma miniatura. As pedidas por último (as que estão na tela) passam na frente,
  /// e quem já saiu da tela desiste com [ArtTicket.cancel].
  static ArtTicket askSmall(Song song, void Function(Uint8List?) done) {
    final request = _ArtRequest(song, done);
    _waiting.add(request);
    _pump();
    return request;
  }

  static void _pump() {
    while (_running < 2 && _waiting.isNotEmpty) {
      final r = _waiting.removeLast();
      if (r.cancelled) continue;
      _running++;
      _fetch(r.song, 132).then((bytes) {
        _running--;
        _small[r.song.id] = bytes;
        if (_small.length > 500) _small.remove(_small.keys.first);
        if (!r.cancelled) r.done(bytes);
        _pump();
      });
    }
  }

  static Future<Uint8List?> _fetch(Song song, int px) => _channel
      .invokeMethod<Uint8List>('art', {'id': song.id, 'albumId': song.albumId, 'px': px, 'modified': song.modified})
      .catchError((Object _) => null);

  /// Capa grande (player e notificação): só as três últimas ficam guardadas.
  static final _large = LinkedHashMap<int, Future<Uint8List?>>();

  static Future<Uint8List?> large(Song song) {
    final future = _large.remove(song.id) ?? _fetch(song, 800);
    _large[song.id] = future;
    if (_large.length > 3) _large.remove(_large.keys.first);
    return future;
  }

  static Future<int?> color(Song song) =>
      _channel.invokeMethod<int>('color', {'id': song.id, 'albumId': song.albumId}).catchError((Object _) => null);

  static Future<Map<String, Object?>> details(Song song) async =>
      await _channel.invokeMapMethod<String, Object?>('details', {'id': song.id}) ?? const {};

  static Future<Map<String, String>> output() async =>
      await _channel.invokeMapMethod<String, String>('output') ?? const {};

  static Future<bool> looseScroll() async =>
      await _channel.invokeMethod<bool>('looseScroll').catchError((Object _) => false) ?? false;

  static Future<void> setLooseScroll(bool on) => _channel.invokeMethod<void>('setLooseScroll', {'on': on});

  static Future<String> report() async => await _channel.invokeMethod<String>('report') ?? '';
}

abstract interface class ArtTicket {
  void cancel();
}

class _ArtRequest implements ArtTicket {
  _ArtRequest(this.song, this.done);

  final Song song;
  final void Function(Uint8List?) done;
  bool cancelled = false;

  @override
  void cancel() => cancelled = true;
}
