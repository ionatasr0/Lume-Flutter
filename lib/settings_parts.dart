import 'package:flutter/material.dart';

import 'dock.dart';
import 'icons.dart';
import 'labs_widgets.dart';
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// Uma tela dos Ajustes.
class SettingsPage extends StatelessWidget {
  const SettingsPage(this.title, this.children, {super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: ListView(padding: EdgeInsets.only(bottom: Dock.space(context)), children: [PageHeader(title), ...children]),
      );
}

/// Um assunto: o nome, o cartão e, embaixo, uma explicação curta.
class SettingsSection extends StatelessWidget {
  const SettingsSection(this.title, this.child, {super.key, this.note});

  final String title;
  final Widget child;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 30, 20, 10), child: Semantics(header: true, child: Text(title, style: c.button.weight(600).copyWith(fontSize: 15)))),
        child,
        if (note != null) Padding(padding: const EdgeInsets.fromLTRB(24, 10, 24, 0), child: Text(note!, style: c.small.copyWith(height: 1.45))),
      ],
    );
  }
}

/// Um cartão com linhas separadas por um fio.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(color: c.surface, borderRadius: Corner.card, border: c.light ? Border.all(color: c.line) : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in rows.indexed) ...[if (i > 0) Container(height: 1, color: c.line), row],
        ],
      ),
    );
  }
}

/// Nome e explicação, com algo à direita.
class SettingsRow extends StatelessWidget {
  const SettingsRow(this.title, this.about, {super.key, this.glyph, this.trailing, this.onTap, this.label, this.beta = false});

  final String title;
  final String about;
  final Glyph? glyph;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? label;
  final bool beta;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          if (glyph != null) ...[Drawn(glyph!, size: 24, color: c.accentOnBg), const SizedBox(width: 16)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [beta ? _Beta(title) : Text(title, style: c.body), if (about.isNotEmpty) Text(about, style: c.small)],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
    return onTap == null ? row : Tap(onTap: onTap, label: label, radius: Corner.card, child: row);
  }
}

/// O nome com o selo BETA do lado; com letra grande, ele desce de linha.
class _Beta extends StatelessWidget {
  const _Beta(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(title, style: c.body),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(border: Border.all(color: c.accentOnBg), borderRadius: const BorderRadius.all(Radius.circular(7))),
          child: Text('BETA', style: c.button.weight(600).copyWith(fontSize: 11, color: c.accentOnBg)),
        ),
      ],
    );
  }
}

/// Leva a outra tela.
class LinkRow extends StatelessWidget {
  const LinkRow(this.title, this.about, this.onTap, {super.key, this.glyph});

  final String title;
  final String about;
  final Glyph? glyph;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      SettingsRow(title, about, glyph: glyph, onTap: onTap, label: '$title. $about', trailing: Drawn(Glyphs.chevronRight, size: 18, color: context.c.faint));
}

/// Nome, explicação e uma chave. A linha inteira responde ao toque.
class SwitchRow extends StatelessWidget {
  const SwitchRow(this.title, this.about, this.on, this.onChange, {super.key, this.glyph, this.beta = false});

  final String title;
  final String about;
  final bool on;
  final ValueChanged<bool> onChange;
  final Glyph? glyph;
  final bool beta;

  @override
  Widget build(BuildContext context) => MergeSemantics(child: SettingsRow(title, about, glyph: glyph, beta: beta, onTap: () => onChange(!on), trailing: LabSwitch(on, onChange)));
}

/// Uma opção de uma lista em que só vale uma por vez.
class RadioRow extends StatelessWidget {
  const RadioRow(this.title, this.about, this.on, this.onTap, {super.key});

  final String title;
  final String about;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MergeSemantics(
      child: Semantics(
        checked: on,
        inMutuallyExclusiveGroup: true,
        child: SettingsRow(
          title,
          about,
          onTap: onTap,
          trailing: Container(
            width: 22,
            height: 22,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: on ? c.accentOnBg : c.faint)),
            child: on ? DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentOnBg)) : null,
          ),
        ),
      ),
    );
  }
}

/// Um botão pequeno dentro de um cartão. Com [main], na cor de destaque.
class SettingsButton extends StatelessWidget {
  const SettingsButton(this.text, this.onTap, {super.key, this.main = false, this.label});

  final String text;
  final VoidCallback? onTap;
  final bool main;

  /// O nome completo para o leitor de tela.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Tap(
        onTap: onTap,
        label: label ?? text,
        color: main ? c.accent : c.surface3,
        press: 0.96,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Center(widthFactor: 1, child: Text(text, maxLines: 1, style: c.button.weight(600).copyWith(fontSize: 13.5, color: main ? c.accentInk : c.text))),
        ),
      ),
    );
  }
}

/// Um número que anda em degraus. Na tela muda sob o dedo; só é guardado ao soltar.
class StepSlider extends StatefulWidget {
  const StepSlider(this.title, this.value, this.onDone, {super.key, required this.max, this.min = 0, this.step = 1, required this.shown, this.about, this.below});

  final String title;
  final int value;
  final ValueChanged<int> onDone;
  final int min;
  final int max;
  final int step;
  final String Function(int value) shown;
  final String Function(int value)? about;

  /// Embaixo do controle, com o valor sob o dedo.
  final Widget Function(BuildContext context, int value)? below;

  @override
  State<StepSlider> createState() => _StepSliderState();
}

class _StepSliderState extends State<StepSlider> {
  int? _held;

  int _step(double v) => widget.min + (v * (widget.max - widget.min) / widget.step).round() * widget.step;

  @override
  Widget build(BuildContext context) {
    final now = _held ?? widget.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabSlider(
            widget.title,
            widget.shown(now),
            (now - widget.min) / (widget.max - widget.min),
            (v) => setState(() => _held = _step(v)),
            onEnd: (v) {
              widget.onDone(_step(v));
              setState(() => _held = null);
            },
            hint: widget.about?.call(now),
          ),
          ?widget.below?.call(context, now),
        ],
      ),
    );
  }
}

/// Refaz [builder] quando algum ajuste muda.
class PrefsBuilder extends StatelessWidget {
  const PrefsBuilder(this.builder, {super.key});

  final Widget Function(BuildContext context, Prefs prefs) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: PrefsLink.prefs, builder: (context, prefs, _) => builder(context, prefs));
}

String _fade(int s) => s == 0 ? 'Desligado' : '$s s';

/// Os dois fades. Os Ajustes e o Labs mostram estes mesmos controles.
List<Widget> fadeSliders(Prefs prefs) => [
      StepSlider('Fade de entrada', prefs.fadeIn, (v) => PrefsLink.change({'fadeIn': v}), max: 12, shown: _fade, about: (_) => 'O volume sobe aos poucos ao começar'),
      StepSlider('Fade de saída', prefs.fadeOut, (v) => PrefsLink.change({'fadeOut': v}), max: 12, shown: _fade, about: (_) => 'O volume desce aos poucos ao terminar'),
    ];

/// Quem abre os arquivos. Também aparece nos dois lugares.
List<Widget> decoderChoices(Prefs prefs) => [
      RadioRow('Lume', 'O motor próprio do app. É o padrão', !prefs.system, () => PrefsLink.change({'system': false})),
      RadioRow('Sistema', 'O decodificador que já vem no Android. WMA e APE podem não abrir', prefs.system, () => PrefsLink.change({'system': true})),
    ];
