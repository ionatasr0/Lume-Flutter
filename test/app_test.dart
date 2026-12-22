import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lume_mini/art.dart';
import 'package:lume_mini/look.dart';
import 'package:lume_mini/main.dart';
import 'package:lume_mini/player.dart';
import 'package:lume_mini/player_screen.dart';
import 'package:lume_mini/shell.dart';
import 'package:lume_mini/song_store.dart';
import 'package:lume_mini/theme.dart';

/// Com LUME_TELAS=pasta, cada parada do teste também vira uma imagem, para conferir a aparência.
final _shots = Platform.environment['LUME_TELAS'];

const _names = [
  ('Noite adentro', 'Marés'), ('Vidro', 'Lina Prado'), ('Canção do asfalto', 'Os Postes'), ('Azul demais', 'Marés'),
  ('Um título comprido demais para caber numa linha só da tela', 'Quarteto Imaginário'), ('Ciranda elétrica', 'Lina Prado'),
  ('Passo a passo', 'Tamborim'), ('Sol de março', 'Os Postes'), ('Lanterna', 'Marés'), ('Ímã', 'Tamborim'), ('Maré baixa', 'Marés'), ('Trem das sete', 'Os Postes'),
];

Map<String, Object?> _song(int i) {
  final (title, artist) = _names[i % _names.length];
  final flac = i.isEven;
  return {
    'id': i + 1, 'title': title, 'artist': artist, 'album': 'Álbum', 'albumId': i, 'durationMs': 185000 + i * 7000, 'uri': 'content://$i',
    'format': flac ? 'FLAC' : 'MP3', 'lossless': flac, 'added': 1000 - i, 'year': 2000 + i, 'folder': i < 14 ? '/Music' : '/Download',
    'folderName': i < 14 ? 'Music' : 'Download', 'words': 'faixa $i ${title.toLowerCase().replaceAll('ç', 'c').replaceAll('ã', 'a')}',
  };
}

Future<Uint8List> _picture(int seed, int px) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = px.toDouble();
  final hue = seed * 47.0 % 360;
  canvas.drawRect(
    Offset.zero & Size.square(size),
    Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(size, size), [HSLColor.fromAHSL(1, hue, 0.6, 0.6).toColor(), HSLColor.fromAHSL(1, (hue + 60) % 360, 0.7, 0.25).toColor()]),
  );
  canvas.drawCircle(Offset(size * 0.5, size * 0.45), size * 0.25, Paint()..color = HSLColor.fromAHSL(1, (hue + 180) % 360, 0.6, 0.7).toColor());
  final image = await recorder.endRecording().toImage(px, px);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sent = <MethodCall>[];
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late LumePlayer player;
  late Map<(int, int), Uint8List> art;
  final playing = <Object?, Object?>{
    'ids': Int64List.fromList([for (var i = 1; i <= 24; i++) i]),
    'keys': Int32List.fromList([for (var i = 1; i <= 24; i++) i]),
    'songs': const <Object?>[],
    'index': 0,
    'upcoming': Int32List.fromList([for (var i = 1; i < 24; i++) i]),
    // Parado: tocando, os relógios da tela nunca deixariam o teste sossegar.
    'playing': false,
    'positionMs': 62000,
    'durationMs': 185000,
    'speed': 1.0,
    'shuffle': false,
    'repeat': 2,
    'origin': 'Todas as músicas',
    'error': null,
  };

  setUpAll(() async {
    for (final (family, file) in const [('Inter', 'inter'), ('Sora', 'sora'), ('Bricolage', 'bricolage')]) {
      final bytes = File('assets/fonts/$file.ttf').readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  Future<void> settle(WidgetTester tester) async {
    // Imagem de verdade só abre fora do relógio falso do teste.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 350));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots == null) return;
    final view = tester.binding.renderViews.first;
    await tester.runAsync(() async {
      final layer = view.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$_shots/$name.png').writeAsBytesSync(png.buffer.asUint8List());
    });
  }

  Future<void> open(WidgetTester tester, {bool music = true}) async {
    sent.clear();
    // O que um teste deixou pronto é do relógio falso dele.
    Artwork.forget();
    tester.view.physicalSize = const Size(1080, 2408);
    tester.view.devicePixelRatio = 2.625;
    tester.view.padding = const FakeViewPadding(top: 80, bottom: 126);
    tester.view.viewPadding = const FakeViewPadding(top: 80, bottom: 126);
    addTearDown(tester.view.reset);
    art = {};
    await tester.runAsync(() async {
      for (var i = 1; i <= 24; i++) {
        art[(i, 132)] = await _picture(i, 132);
      }
      for (var i = 1; i <= 2; i++) {
        art[(i, 1024)] = await _picture(i, 600);
        art[(i, 96)] = await _picture(i, 12);
      }
    });
    messenger.setMockMethodCallHandler(const MethodChannel('lume/library'), (call) async {
      final args = call.arguments as Map<Object?, Object?>?;
      switch (call.method) {
        case 'permission':
          return true;
        case 'songs':
          return [for (var i = 0; i < 24; i++) _song(i)];
        case 'art':
          final px = args!['px']! as int;
          return art[(args['id']! as int, px == 320 ? 132 : px)];
        case 'backdrop':
          final png = art[(args!['id']! as int, 96)];
          return png == null ? null : {'png': png, 'tone': 0xFFD0A060};
        case 'report':
          return 'REGISTRO';
        case 'setLook':
          sent.add(call);
      }
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('lume/player'), (call) async {
      if (call.method != 'pulse') sent.add(call);
      return null;
    });
    Look.now
      ..theme = LumeTheme.preto
      ..change(theme: LumeTheme.preto, columns: 1, sort: SongSort.recentes, descending: true);
    player = LumePlayer();
    await tester.pumpWidget(LumeApp(player: player, store: SongStore(player)));
    await settle(tester);
    if (music) {
      player.apply(playing);
      await settle(tester);
    }
    sent.clear();
  }

  ShellState shell(WidgetTester tester) => tester.state<ShellState>(find.byType(Shell));

  testWidgets('tocar uma faixa da lista toca a partir dela', (tester) async {
    await open(tester, music: false);
    await tester.tap(find.text('Vidro').first);
    final call = sent.singleWhere((c) => c.method == 'play');
    expect((call.arguments as Map)['start'], 1);
    expect((call.arguments as Map)['from'], 'Todas as músicas');
    await settle(tester);
  });

  testWidgets('filtro de pasta e Organizar', (tester) async {
    await open(tester);
    await shot(tester, '1-faixas');
    await tester.tap(find.text('Download'));
    await settle(tester);
    await tester.tap(find.text('Tocar'));
    expect(((sent.last.arguments as Map)['ids'] as List).length, 10);
    await tester.tap(find.text('Tudo'));
    await tester.tap(find.text('Organizar'));
    await settle(tester);
    await shot(tester, '2-organizar');
    await tester.tap(find.text('3×3'));
    await tester.tap(find.text('Nome'));
    expect(Look.now.columns, 3);
    expect(Look.now.descending, isFalse);
    await tester.tapAt(const Offset(30, 800));
    await settle(tester);
    await shot(tester, '3-grade3');
    Look.now.change(columns: 2);
    await settle(tester);
    await shot(tester, '3-grade2');
    Look.now.change(columns: 4);
    await settle(tester);
    await shot(tester, '3-grade4');
  });

  testWidgets('segurar a faixa abre as opções', (tester) async {
    await open(tester);
    await tester.longPress(find.text('Canção do asfalto').first);
    await settle(tester);
    await shot(tester, '4-menu');
    await tester.tap(find.text('A seguir'));
    expect(sent.last.method, 'playNext');
    expect((sent.last.arguments as Map)['id'], 3);
    await settle(tester);
    expect(find.text('A seguir'), findsNothing);
  });

  testWidgets('busca ignora acento e toca o que achou', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Buscar'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'cançao');
    await settle(tester);
    await shot(tester, '5-busca');
    expect(find.text('Canção do asfalto'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester);
    expect(find.text('Nada encontrado para “zzz”.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('o player abre pelo miniplayer, troca de painel e fecha arrastando', (tester) async {
    await open(tester);
    final s = shell(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Abrir o player')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await shot(tester, '6-player-abrindo');
    await settle(tester);
    expect(s.playerSlide.covering, isTrue);
    await shot(tester, '7-player');
    expect(tester.getCenter(find.bySemanticsLabel('Fechar player')).dy, lessThan(80));
    await tester.tap(find.text('Letras'));
    await settle(tester);
    await shot(tester, '8-painel');
    expect(find.text('As letras chegam na etapa 4.'), findsOneWidget);
    await tester.tap(find.text('Player'));
    await settle(tester);

    // Um tantinho e volta; depois, longe o bastante para fechar.
    var hand = await tester.startGesture(const Offset(200, 300));
    await hand.moveBy(const Offset(0, 30));
    await hand.moveBy(const Offset(0, 60));
    await tester.pump(const Duration(seconds: 1));
    expect(s.playerSlide.covering, isFalse);
    await hand.up();
    await settle(tester);
    expect(s.playerSlide.covering, isTrue);
    hand = await tester.startGesture(const Offset(200, 300));
    await hand.moveBy(const Offset(0, 30));
    await hand.moveBy(const Offset(0, 300));
    await tester.pump(const Duration(seconds: 1));
    await hand.up();
    await settle(tester);
    expect(s.playerSlide.isOpen, isFalse);
    expect(s.playerSlide.shown, isFalse);
  });

  testWidgets('a barra de tempo pula para onde o dedo toca', (tester) async {
    await open(tester);
    shell(tester).openPlayer();
    await settle(tester);
    final bar = tester.getRect(find.bySemanticsLabel('Posição da música'));
    await tester.tapAt(Offset(bar.left + bar.width / 2, bar.center.dy));
    final call = sent.singleWhere((c) => c.method == 'seek');
    expect((call.arguments as Map)['ms'], closeTo(92500, 600));
  });

  testWidgets('voltar fecha a fila, depois o player, depois a aba', (tester) async {
    await open(tester);
    final s = shell(tester);
    s.goTo(LumeTab.labs);
    await settle(tester);
    expect(s.tab.value, LumeTab.labs);
    s.openPlayer();
    await settle(tester);
    await tester.tap(find.text('Fila'));
    await settle(tester);
    expect(s.queueSlide.covering, isTrue);
    await shot(tester, '9-fila');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(s.queueSlide.shown, isFalse);
    expect(s.playerSlide.covering, isTrue);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(s.playerSlide.shown, isFalse);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(s.tab.value, LumeTab.faixas);
    expect(find.text('Vidro'), findsWidgets);
  });

  testWidgets('tocando, o tempo anda e trocar de faixa atualiza as telas', (tester) async {
    await open(tester);
    player.apply({...playing, 'playing': true});
    shell(tester).openPlayer();
    await settle(tester);
    expect(find.bySemanticsLabel('Pausar'), findsOneWidget);
    player.apply({...playing, 'playing': true, 'index': 1, 'positionMs': 0, 'upcoming': Int32List.fromList([2, 3])});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester);
    expect(find.descendant(of: find.byType(PlayerScreen), matching: find.text('Lina Prado')), findsOneWidget);
    // Acabou a fila: o player sai e a lista volta.
    player.apply({...playing, 'index': -1, 'ids': Int64List(0), 'keys': Int32List(0), 'upcoming': Int32List(0)});
    await settle(tester);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(shell(tester).playerSlide.covering, isFalse);
    expect(find.text('Faixas'), findsOneWidget);
  });

  testWidgets('favorita e timer', (tester) async {
    await open(tester);
    shell(tester).openPlayer();
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Favoritar'));
    expect(sent.last.method, 'favorite');
    player.apply({'favorites': Int64List.fromList([1])});
    await settle(tester);
    expect(find.bySemanticsLabel('Remover das favoritas'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Mais opções'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Timer para dormir')));
    await settle(tester);
    await shot(tester, '10-timer');
    await tester.tap(find.text('30'));
    expect((sent.last.arguments as Map)['minutes'], 30);
    await settle(tester);
  });

  testWidgets('tema claro e cor mudam na hora e são guardados', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Ajustes'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Claro'));
    await tester.tap(find.bySemanticsLabel('Cor de destaque 4'));
    await settle(tester);
    await shot(tester, '11-ajustes-claro');
    expect(sent.last.method, 'setLook');
    expect((sent.last.arguments as Map)['theme'], 'claro');
    expect((sent.last.arguments as Map)['accent'], 0xFFE8734A.toSigned(32));
    await tester.tap(find.bySemanticsLabel(RegExp('Diagnóstico')));
    await settle(tester);
    await shot(tester, '12-diagnostico-claro');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await shot(tester, '13-faixas-claro');
    shell(tester).openPlayer();
    await settle(tester);
    await shot(tester, '14-player-claro');
  });

  testWidgets('letra grande do Android não quebra as telas', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await shot(tester, '15-letra-grande');
    Look.now.change(columns: 3);
    await settle(tester);
    shell(tester).openPlayer();
    await settle(tester);
    await shot(tester, '16-letra-grande-player');
  });
}
