import 'package:flutter/material.dart';

import 'dock.dart';
import 'icons.dart';
import 'labs.dart';
import 'labs_effects.dart';
import 'labs_eq.dart';
import 'labs_phone.dart';
import 'labs_playback.dart';
import 'labs_widgets.dart';
import 'player.dart';
import 'settings_parts.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

/// A aba Labs: as quatro partes do som, cada uma na sua página.
class LabsScreen extends StatelessWidget {
  const LabsScreen({super.key, required this.player, this.alone = false});

  final LumePlayer player;

  /// Aberto como tela, com a aba escondida: precisa do voltar.
  final bool alone;

  @override
  Widget build(BuildContext context) {
    final shell = Shell.of(context);
    final search = Btn(Glyphs.search, 'Buscar', shell.openSearch, iconSize: 22);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.only(bottom: Dock.space(context, withTabs: !alone)),
        children: [
          if (alone)
            PageHeader('Lume Labs', trailing: search)
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
              child: Row(children: [Expanded(child: Text('Lume Labs', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.c.pageTitle)), search]),
            ),
          const SizedBox(height: 22),
          SettingsGroup([
            LinkRow('Equalização', 'Graves, voz e agudos do seu jeito', () => shell.openPage('equalizacao', EqPage(player: player)), glyph: Glyphs.sliders),
            LinkRow('Efeitos', 'Velocidade, espaço e brilho', () => shell.openPage('efeitos', EffectsPage(player: player)), glyph: Glyphs.flask),
            LinkRow('Perfil do fone', 'Corrige o fone e abre o som', () => shell.openPage('fone', PhonePage(player: player)), glyph: Glyphs.headphones),
            LinkRow('Reprodução', 'Fade, silêncios e motor', () => shell.openPage('labs reproducao', LabsPlaybackPage(player: player)), glyph: Glyphs.disc),
          ]),
          Padding(padding: const EdgeInsets.fromLTRB(24, 14, 24, 0), child: Text('O que você ligar aqui vale para tudo o que tocar no Lume.', style: context.c.small.copyWith(height: 1.45))),
          PausedNote(player),
        ],
      ),
    );
  }
}

/// Uma página do Labs: espera o Kotlin contar como está e avisa quando o bit perfect deixa tudo em pausa.
class LabsPage extends StatelessWidget {
  const LabsPage(this.title, this.player, this.children, {super.key});

  final String title;
  final LumePlayer player;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: LabsLink.labs,
        builder: (context, page) => LabsLink.labs.value == null ? SettingsPage(title, const []) : page!,
        child: SettingsPage(title, [PausedNote(player), ...children]),
      );
}

/// Com o bit perfect valendo, nada do Labs muda o som.
class PausedNote extends StatelessWidget {
  const PausedNote(this.player, {super.key});

  final LumePlayer player;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: player.output,
        builder: (context, output, _) => !output.bitPerfect
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: Text('Bit perfect ativo: equalização, efeitos, fades e perfil do fone estão em pausa.', style: context.c.small.copyWith(color: context.c.accentOnBg, height: 1.45)),
              ),
      );
}

/// Nome, explicação e as quatro forças de um ajuste.
class LevelRow extends StatelessWidget {
  const LevelRow(this.id, this.title, this.about, this.steps, {super.key, this.names = const ['Não', 'Baixo', 'Médio', 'Alto'], this.along = const {}, this.locked = false});

  final String id;
  final String title;
  final String about;

  /// O valor de cada botão depois do primeiro, que é zero.
  final List<int> steps;
  final List<String> names;

  /// O que mais volta ao padrão quando a pessoa escolhe uma força.
  final Map<String, Object?> along;
  final bool locked;

  /// O botão mais perto do valor; um valor antigo abaixo de zero não é nenhum deles.
  int _nearest(int v) {
    if (v <= 0) return v == 0 ? 0 : -1;
    var best = 0;
    for (var i = 1; i < steps.length; i++) {
      if ((steps[i] - v).abs() < (steps[best] - v).abs()) best = i;
    }
    return best + 1;
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title.isNotEmpty) Text(title, style: context.c.body),
            Padding(padding: const EdgeInsets.only(top: 2, bottom: 12), child: Text(about, style: context.c.small)),
            Pick(
              (l) => _nearest(l.n(id)),
              (context, now) => Choices(
                title.isEmpty ? 'Reforço de graves' : title,
                names,
                now,
                locked ? null : (i) => LabsLink.change({id: i == 0 ? 0 : steps[i - 1], if (i > 0) ...along}),
              ),
            ),
          ],
        ),
      );
}
