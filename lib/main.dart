import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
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
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  final player = await AudioService.init(
    builder: LumePlayer.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.jonatas.lume_mini.audio',
      androidNotificationChannelName: 'Reprodução',
      // Fica em primeiro plano também na pausa: o Android 12+ derruba o app que tenta
      // voltar a tocar em segundo plano (depois de uma ligação, por exemplo).
      androidStopForegroundOnPause: false,
      androidNotificationIcon: 'drawable/ic_mini_notification',
    ),
  );
  runApp(MaterialApp(
    title: 'Lume Mini',
    debugShowCheckedModeBanner: false,
    theme: lumeTheme(),
    home: TracksScreen(player: player),
  ));
}
