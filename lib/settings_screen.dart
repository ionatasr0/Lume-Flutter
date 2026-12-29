import 'package:flutter/material.dart';

import 'icons.dart';
import 'player.dart';
import 'settings_about.dart';
import 'settings_library.dart';
import 'settings_look.dart';
import 'settings_parts.dart';
import 'settings_playback.dart';
import 'settings_storage.dart';
import 'shell.dart';
import 'song_store.dart';

/// A entrada dos Ajustes.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.player, required this.store});

  final LumePlayer player;
  final SongStore store;

  @override
  Widget build(BuildContext context) {
    final shell = Shell.of(context);
    return SettingsPage('Ajustes', [
      const SizedBox(height: 22),
      SettingsGroup([
        LinkRow('Aparência', 'Tema, cor, hotbar e descanso', () => shell.openPage('aparencia', const LookSettings()), glyph: Glyphs.contrast),
        LinkRow('Biblioteca e tags', 'Pastas, álbuns, capas e letras', () => shell.openPage(LibrarySettings.route, LibrarySettings(store: store)), glyph: Glyphs.folder),
        LinkRow('Reprodução', 'Fade, timer, player e decodificador', () => shell.openPage('reproducao', PlaybackSettings(player: player)), glyph: Glyphs.sliders),
        LinkRow('Armazenamento', 'Backup, capas e letras salvas', () => shell.openPage('armazenamento', StorageSettings(store: store)), glyph: Glyphs.save),
        LinkRow('Sobre e privacidade', 'Dev, créditos e o que usa internet', () => shell.openPage('sobre', AboutSettings(player: player, store: store)), glyph: Glyphs.info),
      ]),
    ]);
  }
}
