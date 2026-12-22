import 'package:flutter/foundation.dart';

import 'library.dart';
import 'player.dart';
import 'song.dart';

enum StoreState { loading, denied, failed, ready }

/// As músicas do aparelho.
class SongStore extends ChangeNotifier {
  SongStore(this._player);

  final LumePlayer _player;

  StoreState state = StoreState.loading;
  List<Song> songs = const [];
  String problem = '';

  Future<void> load() async {
    // Procurando de novo, a lista antiga fica na tela até a nova chegar.
    if (songs.isEmpty) _go(StoreState.loading);
    try {
      if (!await Library.permission()) return _go(StoreState.denied);
      songs = await Library.songs();
      _player.learn(songs);
      _go(StoreState.ready);
    } catch (e) {
      problem = 'Não consegui ler as músicas: $e';
      _go(StoreState.failed);
    }
  }

  void _go(StoreState next) {
    state = next;
    notifyListeners();
  }

  /// As seis pastas com mais músicas, para os filtros de Faixas.
  late List<Song> _counted = const [];
  List<({String path, String name})> _folders = const [];

  List<({String path, String name})> get folders {
    if (identical(_counted, songs)) return _folders;
    _counted = songs;
    final count = <String, int>{};
    final names = <String, String>{};
    for (final s in songs) {
      if (s.folder.isEmpty) continue;
      count[s.folder] = (count[s.folder] ?? 0) + 1;
      names[s.folder] = s.folderName;
    }
    final paths = count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!));
    return _folders = [for (final p in paths.take(6)) (path: p, name: names[p]!)];
  }
}
