import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'diary.dart';
import 'icons.dart';
import 'motion.dart';

/// As abas da barra. A chave é a que o lado Kotlin guarda.
enum LumeTab {
  faixas('inicio', 'Faixas'),
  colecao('colecao', 'Coleção'),
  pastas('pastas', 'Pastas'),
  playlists('playlists', 'Playlists'),
  labs('labs', 'Labs');

  const LumeTab(this.key, this.label);
  final String key;
  final String label;

  Glyph get glyph => switch (this) { faixas => Glyphs.note, colecao => Glyphs.disc, pastas => Glyphs.folder, playlists => Glyphs.playlist, labs => Glyphs.flask };
}

/// O que precisa ser igual para duas faixas ficarem no mesmo álbum.
enum AlbumRule {
  album('Nome do álbum'),
  artista('Artista'),
  compositor('Compositores'),
  ano('Ano');

  const AlbumRule(this.label);
  final String label;
}

/// Os ajustes do app como estão guardados no Kotlin. O Labs e os Ajustes leem e mudam estes mesmos valores.
class Prefs {
  const Prefs([this._raw = const {}]);

  final Map<Object?, Object?> _raw;

  bool _on(String key, {bool or = true}) => _raw[key] as bool? ?? or;
  int _n(String key, [int or = 0]) => _raw[key] as int? ?? or;
  List<T> _list<T>(String key, List<T> all, String Function(T) name, List<T> or) => switch (_raw[key]) {
        final List<Object?> keys => [for (final k in keys) ...all.where((v) => name(v) == k)],
        _ => or,
      };

  /// Todas, na ordem escolhida.
  List<LumeTab> get tabs => _list('tabs', LumeTab.values, (t) => t.key, LumeTab.values);
  Set<LumeTab> get hiddenTabs => _list<LumeTab>('hiddenTabs', LumeTab.values, (t) => t.key, const []).toSet();

  /// As que aparecem na barra. Faixas é a tela inicial: nunca sai.
  List<LumeTab> get visibleTabs => [for (final t in tabs) if (t == LumeTab.faixas || !hiddenTabs.contains(t)) t];

  bool get animations => _on('animations');
  int get shortSeconds => _n('shortSeconds', 30);

  /// Vazio: cada pasta vira um álbum separado.
  Set<AlbumRule> get merge => _list('merge', AlbumRule.values, (r) => r.name, const [AlbumRule.album, AlbumRule.artista]).toSet();
  bool get folderArt => _on('folderArt');

  /// Segundos; zero é desligado.
  int get fadeIn => _n('fadeIn');
  int get fadeOut => _n('fadeOut');
  bool get timerFinish => _on('timerFinish');
  bool get showPhone => _on('showPhone');
  bool get showFile => _on('showFile');

  /// Quem abre os arquivos é o decodificador do Android, por escolha da pessoa.
  bool get system => _on('system', or: false);
  bool get pauseAtZero => _on('pauseAtZero');

  /// "off", "track" ou "album".
  String get normalize => _raw['normalize'] as String? ?? 'track';
  DateTime? get lastBackup => _n('lastBackup') == 0 ? null : DateTime.fromMillisecondsSinceEpoch(_n('lastBackup'));

  Prefs change(Map<String, Object?> changes) => Prefs({..._raw, ...changes});
}

typedef FolderChoice = ({String path, String name, int count, bool hidden});
typedef Space = ({int covers, int lyrics});

/// Fala com o LumeSettings, no lado Kotlin.
abstract final class PrefsLink {
  static const _calls = MethodChannel('lume/settings');
  static const _states = EventChannel('lume/settings/state');

  static final prefs = ValueNotifier(const Prefs());
  static Prefs get now => prefs.value;

  static Map<String, Object?> _waiting = {};
  static bool _sending = false;
  static Future<void> _settled = Future.value();

  /// Tudo o que mudou já chegou ao Kotlin.
  static Future<void> get settled => _sending ? _settled : Future.value();

  /// Antes da primeira tela: a ordem das abas e as animações já nascem certas.
  static Future<void> load() async {
    if (await _tell<Map<Object?, Object?>>('set', const {}) case final now?) receive(now);
  }

  static void connect() => _states.receiveBroadcastStream().listen(
        (s) => receive(s! as Map<Object?, Object?>),
        onError: (Object e) => Diary.note('ERRO nos ajustes: $e'),
      );

  static void receive(Map<Object?, Object?> s) {
    // O eco de um ajuste que já ficou para trás não pode desfazer o de agora.
    if (!_sending) _take(Prefs(s));
  }

  static void _take(Prefs next) {
    Motion.still = !next.animations;
    prefs.value = next;
  }

  /// Muda na tela na hora; o Kotlin guarda e responde como ficou.
  static Future<void> change(Map<String, Object?> changes) async {
    _take(now.change(changes));
    _waiting.addAll(changes);
    if (_sending) return;
    _sending = true;
    final done = Completer<void>();
    _settled = done.future;
    Map<Object?, Object?>? kept;
    while (_waiting.isNotEmpty) {
      final next = _waiting;
      _waiting = {};
      kept = await _tell<Map<Object?, Object?>>('set', next);
    }
    _sending = false;
    done.complete();
    if (kept != null) _take(Prefs(kept));
  }

  static Future<T?> _tell<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _calls.invokeMethod<T>(method, args);
    } catch (e) {
      Diary.note('ERRO nos ajustes ($method): $e');
      return null;
    }
  }

  static List<FolderChoice> _folders(List<Object?>? list) => [
        for (final f in (list ?? const []).cast<Map<Object?, Object?>>()) (path: f['path']! as String, name: f['name']! as String, count: f['count']! as int, hidden: f['hidden']! as bool),
      ];

  static Future<List<FolderChoice>> folders() async => _folders(await _tell('folders'));
  static Future<List<FolderChoice>> hideFolder(String path, {required bool hide}) async => _folders(await _tell('hideFolder', {'path': path, 'hide': hide}));

  /// Quem estava sem capa volta a procurar uma.
  static Future<void> lookAgain() => _tell('look');

  static Space? _space(Map<Object?, Object?>? m) => m == null ? null : (covers: m['covers']! as int, lyrics: m['lyrics']! as int);
  static Future<Space?> space() async => _space(await _tell('space'));
  static Future<Space?> clearCovers() async => _space(await _tell('clear', {'what': 'covers'}));
  static Future<Space?> clearLyrics() async => _space(await _tell('clear', {'what': 'lyrics'}));

  /// Quantos decibéis a normalização pede para esta música; nulo se o arquivo não diz.
  static Future<double?> gain(int id) => _tell('gain', {'id': id});

  static Future<String?> version() => _tell('version');
  static Future<bool> openGitHub() async => await _tell<bool>('github') ?? false;

  /// Nulo se a pessoa desistiu.
  static Future<bool?> backup() async => _done(await _tell('backup'))?.ok;
  static Future<({bool ok, int playlists, int favorites})?> restore() async => _done(await _tell('restore'));

  static ({bool ok, int playlists, int favorites})? _done(Map<Object?, Object?>? m) {
    if (m == null) return null;
    receive(m['state']! as Map<Object?, Object?>);
    return (ok: m['ok']! as bool, playlists: m['playlists'] as int? ?? 0, favorites: m['favorites'] as int? ?? 0);
  }
}
