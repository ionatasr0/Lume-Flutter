import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'diary.dart';
import 'library.dart';
import 'player.dart';
import 'theme.dart';
import 'tracks_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Diary.open();
  Smooth.start();
  // Celular de 4 GB: capas decodificadas ocupam no máximo 40 MB.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;
  Lab.looseScroll.value = await Library.looseScroll();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Lume.bg));
  final player = LumePlayer()..connect();
  runApp(MaterialApp(
    title: 'Lume Mini',
    debugShowCheckedModeBanner: false,
    theme: lumeTheme(),
    home: TracksScreen(player: player),
  ));
}
