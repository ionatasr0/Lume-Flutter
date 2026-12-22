import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'player.dart';
import 'theme.dart';
import 'tracks_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Lume.bg));
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  final player = await AudioService.init(
    builder: LumePlayer.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.jonatas.lume_mini.audio',
      androidNotificationChannelName: 'Reprodução',
      androidNotificationOngoing: true,
    ),
  );
  runApp(MaterialApp(
    title: 'Lume Mini',
    debugShowCheckedModeBanner: false,
    theme: lumeTheme(),
    home: TracksScreen(player: player),
  ));
}
