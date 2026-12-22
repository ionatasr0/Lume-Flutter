import 'package:flutter/material.dart';

import 'library.dart';
import 'theme.dart';

enum SongSort {
  nome('az', 'Nome'),
  recentes('recentes', 'Recentes'),
  ano('ano', 'Ano');

  const SongSort(this.key, this.label);
  final String key;
  final String label;
}

/// As escolhas de aparência. Quem guarda é o lado Android, no mesmo lugar do Lume.
class Look extends ChangeNotifier {
  Look._(Map<String, Object?> saved) {
    theme = LumeTheme.values.firstWhere((t) => t.key == saved['theme'], orElse: () => LumeTheme.preto);
    accent = saved['accent'] == null ? accentChoices.first : Color(saved['accent']! as int);
    columns = (saved['cols'] as int? ?? 1).clamp(1, 4);
    sort = SongSort.values.firstWhere((s) => s.key == saved['sort'], orElse: () => SongSort.recentes);
    descending = saved['desc'] as bool? ?? true;
    _paint();
  }

  static Future<void> load() async => now = Look._(await Library.look());

  static Look now = Look._(const {});

  late LumeTheme theme;
  late Color accent;

  /// Faixas por linha: 1 é a lista.
  late int columns;
  late SongSort sort;
  late bool descending;

  /// As cores das telas, e as do player, das letras e da fila, sempre escuras por cima da capa.
  late Palette palette;
  late Palette dark;

  void _paint() {
    palette = Palette(theme, accent);
    dark = theme == LumeTheme.preto ? palette : Palette(LumeTheme.preto, accent);
  }

  void change({LumeTheme? theme, Color? accent, int? columns, SongSort? sort, bool? descending}) {
    this.theme = theme ?? this.theme;
    this.accent = accent ?? this.accent;
    this.columns = columns ?? this.columns;
    this.sort = sort ?? this.sort;
    this.descending = descending ?? this.descending;
    if (theme != null || accent != null) _paint();
    Library.saveLook({
      'theme': this.theme.key,
      'accent': this.accent.toARGB32().toSigned(32),
      'cols': this.columns,
      'sort': this.sort.key,
      'desc': this.descending,
    });
    notifyListeners();
  }
}
