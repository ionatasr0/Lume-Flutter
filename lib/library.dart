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

  static final _art = LinkedHashMap<String, Future<Uint8List?>>();

  static Future<Uint8List?> art(Song song, int px) {
    final key = '${song.albumId}_${song.id}_$px';
    final cached = _art.remove(key);
    final future = cached ??
        _channel
            .invokeMethod<Uint8List>('art', {'id': song.id, 'albumId': song.albumId, 'px': px})
            .catchError((Object _) => null);
    _art[key] = future;
    if (_art.length > 400) _art.remove(_art.keys.first);
    return future;
  }

  static Future<int?> color(Song song) =>
      _channel.invokeMethod<int>('color', {'id': song.id, 'albumId': song.albumId}).catchError((Object _) => null);

  static Future<Map<String, Object?>> details(Song song) async =>
      await _channel.invokeMapMethod<String, Object?>('details', {'id': song.id}) ?? const {};

  static Future<Map<String, String>> output() async =>
      await _channel.invokeMapMethod<String, String>('output') ?? const {};
}
