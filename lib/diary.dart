import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// A caixa-preta: anota o que aconteceu, pra gente entender travadas e fechamentos.
/// Fica só no aparelho; sai daqui apenas se o usuário copiar.
class Diary {
  static final _file = File('${Directory.systemTemp.path}/diario.txt');
  static final List<String> lines = [];
  static List<String> before = const [];

  static void open() {
    try {
      if (_file.existsSync()) {
        final old = _file.readAsLinesSync();
        before = old.length > 60 ? old.sublist(old.length - 60) : old;
      }
      _file.writeAsStringSync('');
    } on FileSystemException {
      // Sem arquivo, o diário vale só enquanto o app está aberto.
    }
    note('App aberto');
    final oldHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      note('ERRO na tela: ${details.exceptionAsString()}');
      oldHandler?.call(details);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      final where = s.toString().split('\n').take(4).join(' | ');
      note('ERRO: $e $where');
      return true;
    };
  }

  static void note(String text) {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final line = '${two(t.hour)}:${two(t.minute)}:${two(t.second)} $text';
    lines.add(line);
    if (lines.length > 150) lines.removeAt(0);
    try {
      _file.writeAsStringSync('$line\n', mode: FileMode.append);
    } on FileSystemException {
      // Idem.
    }
  }
}

/// Mede os quadros desenhados enquanto a lista rola.
class Smooth {
  static bool scrolling = false;
  static int frames = 0;
  static int late = 0;
  static double worst = 0;

  static double get hz {
    final displays = PlatformDispatcher.instance.displays;
    final rate = displays.isEmpty ? 60.0 : displays.first.refreshRate;
    return rate > 0 ? rate : 60;
  }

  static void start() => SchedulerBinding.instance.addTimingsCallback((timings) {
        if (!scrolling) return;
        final budget = 1000 / hz;
        for (final t in timings) {
          final build = t.buildDuration.inMicroseconds / 1000;
          final raster = t.rasterDuration.inMicroseconds / 1000;
          final cost = build > raster ? build : raster;
          frames++;
          if (cost > budget) late++;
          if (cost > worst) worst = cost;
        }
      });

  static void reset() {
    frames = 0;
    late = 0;
    worst = 0;
  }

  static String get summary => frames == 0
      ? 'Role a lista de Faixas pra medir.'
      : '$frames quadros, $late atrasados (${(late * 100 / frames).toStringAsFixed(1).replaceAll('.', ',')}%), pior ${worst.round()} ms, tela a ${hz.round()} Hz';
}

/// Escolhas de teste.
class Lab {
  static final looseScroll = ValueNotifier(false);
}
