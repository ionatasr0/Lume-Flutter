import 'dart:async';

import 'package:flutter/foundation.dart';

import 'diary.dart';
import 'library.dart';
import 'player.dart';
import 'shelves.dart';
import 'song.dart';

enum StoreState { loading, denied, failed, ready }

/// As músicas do aparelho.
class SongStore extends ChangeNotifier {
  SongStore(this._player);

  final LumePlayer _player;

  StoreState state = StoreState.loading;
  Shelves shelves = Shelves();
  String problem = '';

  List<Song> get songs => shelves.songs;

  /// As que acabaram de chegar no aparelho, só enquanto entram na lista.
  Set<int> fresh = const {};
  Timer? _settled;

  int _asking = 0;
  bool _again = false;

  /// O aparelho avisou que mudou: busca a lista nova sem ninguém pedir. A de antes fica até ela chegar.
  Future<void> refresh() async {
    if (_asking > 0) {
      _again = true;
      return;
    }
    if (state != StoreState.ready) return;
    final before = {for (final s in songs) s.id};
    _asking++;
    try {
      shelves = await Library.shelves(now: true);
      _welcome({for (final s in songs) if (!before.contains(s.id)) s.id});
      _player.learn(songs);
      _go(StoreState.ready);
    } catch (e) {
      Diary.note('ERRO ao atualizar as músicas: $e');
    } finally {
      _done();
    }
  }

  void _welcome(Set<int> ids) {
    fresh = ids;
    _settled?.cancel();
    if (ids.isNotEmpty) _settled = Timer(const Duration(milliseconds: 900), () => fresh = const {});
  }

  void _done() {
    _asking--;
    if (_asking > 0 || !_again) return;
    _again = false;
    refresh();
  }

  @override
  void dispose() {
    _settled?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    // Procurando de novo, a lista antiga fica na tela até a nova chegar.
    if (songs.isEmpty) _go(StoreState.loading);
    _asking++;
    try {
      if (!await Library.permission()) return _go(StoreState.denied);
      shelves = await Library.shelves();
      _player.learn(songs);
      _go(StoreState.ready);
    } catch (e) {
      problem = 'Não consegui ler as músicas: $e';
      _go(StoreState.failed);
    } finally {
      _done();
    }
  }

  void _go(StoreState next) {
    state = next;
    notifyListeners();
  }
}
