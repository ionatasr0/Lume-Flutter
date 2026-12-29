import 'package:flutter/material.dart';

import 'dialogs.dart';
import 'icons.dart';
import 'labs.dart';
import 'labs_eq_full.dart';
import 'labs_screen.dart';
import 'labs_widgets.dart';
import 'player.dart';
import 'settings_parts.dart';
import 'theme.dart';
import 'widgets.dart';

/// Labs › Equalização: uma curva só, com três jeitos de ver.
class EqPage extends StatefulWidget {
  const EqPage({super.key, required this.player});

  final LumePlayer player;

  @override
  State<EqPage> createState() => _EqPageState();
}

class _EqPageState extends State<EqPage> {
  /// Continua igual ao voltar para a página.
  static var _view = EqView.basic;
  int _part = 0;
  late int _chosen = _first;

  /// No Básico começa pelo Grave, o que mais se mexe.
  int get _first => _view == EqView.basic ? _view.points[1] : _view.bars(_part).first;

  void _see(EqView view) => setState(() {
        _view = view;
        _part = 0;
        _chosen = _first;
      });

  void _open(int part) => setState(() {
        _part = part;
        _chosen = _first;
      });

  @override
  Widget build(BuildContext context) => LabsPage('Equalização', widget.player, [
        const SizedBox(height: 22),
        SettingsGroup([
          const _Header(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [EqViews(_view, _see), Text(_view.about, style: context.c.small)],
            ),
          ),
          Pick((l) => (l.eqEnabled, l.eqLocked), (context, now) {
            final (on, locked) = now;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                children: [
                  _Curve(_view, _part, on: on),
                  if (_view != EqView.basic) Padding(padding: const EdgeInsets.only(top: 6), child: _Parts(_view, _part, _open)),
                  const SizedBox(height: 14),
                  Dim(locked, child: EqBars(_view, _view.bars(_part), _chosen, (i) => setState(() => _chosen = i), on: on)),
                ],
              ),
            );
          }),
          _Fine(_view, _chosen),
          SettingsRow(
            'Tela cheia',
            'Deitado, com todas as barras de uma vez.',
            trailing: Drawn(Glyphs.expand, size: 22, color: context.c.accentOnBg),
            onTap: () => openFullEq(context),
          ),
        ]),
        const SettingsSection('Presets', _Presets()),
        SettingsSection(
          'Reforço de graves',
          SettingsGroup([Pick((l) => l.eqLocked, (context, locked) => LevelRow('bass', '', 'Mais peso embaixo, sem mexer nas barras.', const [300, 600, 1000], locked: locked))]),
        ),
      ]);
}

/// O preset de agora, a trava e a chave.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => Pick((l) => (l.eqEnabled, l.eqLocked, l.preset), (context, now) {
        final (on, locked, preset) = now;
        final c = context.c;
        final ink = locked ? c.accentInk : c.text;
        final lock = Semantics(
          toggled: locked,
          child: Tap(
            onTap: () => LabsLink.change({'eqLocked': !locked}),
            label: locked ? 'Travado' : 'Travar',
            color: locked ? c.accent : c.surface3,
            press: 0.96,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 7,
                children: [
                  Drawn(locked ? Glyphs.lock : Glyphs.unlock, size: 18, color: ink),
                  Text(locked ? 'Travado' : 'Travar', style: c.button.weight(600).copyWith(fontSize: 13.5, color: ink)),
                ],
              ),
            ),
          ),
        );
        // Com letra grande a trava desce, para o nome caber inteiro.
        final big = MediaQuery.textScalerOf(context).scale(10) > 12.5;
        final row = SettingsRow(
          'Equalizador',
          on ? preset : 'Desligado',
          trailing: Row(spacing: 10, children: [if (!big) lock, LabSwitch(on, locked ? null : (v) => LabsLink.eq({'eqEnabled': v}), label: 'Equalizador')]),
        );
        if (!big) return row;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [row, Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: lock)]);
      });
}

class EqViews extends StatelessWidget {
  const EqViews(this.now, this.onPick, {super.key});

  final EqView now;
  final ValueChanged<EqView> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.bg, borderRadius: Corner.card),
      child: Row(
        spacing: 4,
        children: [
          for (final v in EqView.values)
            Expanded(
              child: Semantics(
                selected: v == now,
                child: Tap(
                  onTap: () => onPick(v),
                  label: v.label,
                  color: v == now ? c.accent : Colors.transparent,
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(v.label, style: c.button.weight(600).copyWith(color: v == now ? c.accentInk : c.text))),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A curva inteira, com a parte das barras destacada.
class _Curve extends StatelessWidget {
  const _Curve(this.view, this.part, {required this.on});

  final EqView view;
  final int part;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final n = view.parts.length;
    return Semantics(
      label: 'Curva do equalizador',
      image: true,
      child: Pick(
        (l) => l.curve,
        (context, curve) => CustomPaint(
          size: const Size(double.infinity, 96),
          painter: CurvePainter(curve, on ? c.accentOnBg : c.muted, middle: c.faint, zone: n == 1 ? null : (part / n, (part + 1) / n), zoneColor: c.surface3),
        ),
      ),
    );
  }
}

class _Parts extends StatelessWidget {
  const _Parts(this.view, this.now, this.onPick);

  final EqView view;
  final int now;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      spacing: 4,
      children: [
        for (final (i, name) in view.parts.indexed)
          Expanded(
            child: Semantics(
              selected: i == now,
              child: Tap(
                onTap: () => onPick(i),
                label: name,
                color: i == now ? c.surface3 : Colors.transparent,
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: c.button.weight(600).copyWith(fontSize: 13, color: i == now ? c.accentOnBg : c.muted))),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class EqBars extends StatelessWidget {
  const EqBars(this.view, this.bars, this.chosen, this.onChoose, {super.key, required this.on, this.tall = false});

  final EqView view;
  final List<int> bars;
  final int chosen;
  final ValueChanged<int> onChoose;
  final bool on;

  /// Ocupa toda a altura que tiver.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        for (final i in bars)
          Expanded(
            key: ValueKey(i),
            child: Pick((l) => l.curve[i], (context, gain) {
              final color = i == chosen ? c.text : c.muted;
              // Letra grande no Android não pode juntar os números de barras vizinhas.
              Widget fit(String text, TextStyle style) {
                final fitted = FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: style));
                // Com muitas barras, a altura é fixa: número encolhido não desalinha a barra dele das outras.
                return tall ? Container(height: 20, padding: const EdgeInsets.symmetric(horizontal: 1), alignment: Alignment.center, child: fitted) : fitted;
              }

              final band = Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Band(name: view.fullName(i), gain: gain, onChange: (db) => LabsLink.setBar(view, i, db), onTouch: () => onChoose(i), enabled: on, chosen: i == chosen),
              );
              return Column(
                children: [
                  fit(decibels(gain), c.button.weight(600).copyWith(fontSize: 13, color: color)),
                  if (tall) Expanded(child: band) else SizedBox(height: 202, child: band),
                  fit(view.name(i), c.tiny.copyWith(color: color)),
                ],
              );
            }),
          ),
      ],
    );
  }
}

/// A barra escolhida: quanto está, o que ela faz e de 1 em 1.
class _Fine extends StatelessWidget {
  const _Fine(this.view, this.point);

  final EqView view;
  final int point;

  @override
  Widget build(BuildContext context) => Pick((l) => (l.curve[point], l.eqLocked), (context, now) {
        final (gain, locked) = now;
        final c = context.c;
        Widget step(Glyph glyph, String label, int by) => Dim(
              locked,
              child: Btn(glyph, label, locked ? null : () => LabsLink.setBar(view, point, LabsLink.labs.value!.curve[point].roundToDouble() + by), bg: c.surface3),
            );
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 88),
          child: Center(
            child: SettingsRow(
              '${view.fullName(point)}, ${decibels(gain)} dB',
              locked ? 'Travado. Toque em Travado para mexer.' : aboutHertz(eqHertz[point]),
              trailing: Row(spacing: 8, children: [step(Glyphs.minus, 'Diminuir', -1), step(Glyphs.plus, 'Aumentar', 1)]),
            ),
          ),
        );
      });
}

/// Os da pessoa primeiro, depois os do app, cada um com o desenho da curva.
class _Presets extends StatefulWidget {
  const _Presets();

  @override
  State<_Presets> createState() => _PresetsState();
}

class _PresetsState extends State<_Presets> {
  bool _all = false;

  /// Mexer numa barra vira "Personalizado", mas o preset de onde ela saiu continua sendo a sugestão para salvar por cima.
  String? _from;

  List<Eq> get _mine => LabsLink.saved.value;

  Future<void> _save() async {
    final name = await askName(
      context,
      'Salvar como preset',
      initial: _from != null && _mine.find(_from!) != null ? _from! : _mine.suggest(),
      problem: _mine.problem,
      note: (n) => _mine.find(n) == null ? null : 'Já existe com esse nome: a curva salva será trocada pela de agora.',
      most: MyEqs.maxName,
    );
    if (name == null || !mounted) return;
    final clean = MyEqs.clean(name);
    final existed = _mine.find(clean) != null;
    LabsLink.save(_mine.saved(clean, LabsLink.labs.value!.curve));
    LabsLink.change({'preset': clean});
    say(context, existed ? '“$clean” atualizado.' : '“$clean” salvo.');
  }

  Future<void> _rename(String now) async {
    final name = await askName(context, 'Renomear', confirm: 'Renomear', initial: now, problem: (n) => _mine.problem(n, renaming: now), most: MyEqs.maxName);
    if (name == null) return;
    LabsLink.save(_mine.renamed(now, name));
    LabsLink.change({'preset': MyEqs.clean(name)});
  }

  void _delete(String name) {
    final before = _mine;
    LabsLink.save(before.without(name));
    LabsLink.change({'preset': MyEqs.custom});
    say(context, '“$name” foi apagado. O som continua igual.', undo: () {
      LabsLink.save(before);
      LabsLink.change({'preset': name});
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ValueListenableBuilder(
          valueListenable: LabsLink.saved,
          builder: (context, mine, _) => Pick((l) => (l.preset, l.eqLocked), (context, now) {
            final (name, locked) = now;
            final own = mine.find(name)?.name;
            if (own != null) _from = own;
            final all = [...mine, ...LabsLink.presets];
            // Os da pessoa sempre aparecem, com pelo menos seis do app, sem deixar buraco na linha.
            final shown = _all ? all : all.take(((mine.length + 6) / 3).ceil() * 3).toList();
            return Column(
              spacing: 8,
              children: [
                Dim(
                  locked,
                  child: Column(
                    spacing: 8,
                    children: [
                      for (var i = 0; i < shown.length; i += 3)
                        IntrinsicHeight(
                          child: Row(
                            spacing: 8,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [for (var k = i; k < i + 3; k++) Expanded(child: k < shown.length ? _Preset(shown[k], on: shown[k].name == name) : const SizedBox())],
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  spacing: 8,
                  children: [
                    _Wide(_all ? 'Ver menos' : 'Ver todos (${all.length})', () => setState(() => _all = !_all)),
                    _Wide('Salvar como preset', _save),
                  ],
                ),
                if (own != null) Row(spacing: 8, children: [_Wide('Renomear', () => _rename(own)), _Wide('Apagar', () => _delete(own))]),
              ],
            );
          }),
        ),
      );
}

class _Preset extends StatelessWidget {
  const _Preset(this.eq, {required this.on});

  final Eq eq;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: on,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: Corner.segment, border: c.light && !on ? Border.all(color: c.line) : null),
        child: Tap(
          onTap: () => LabsLink.useEq(eq),
          label: eq.name,
          color: on ? c.accent : c.surface,
          radius: Corner.segment,
          press: 0.96,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                RepaintBoundary(child: CustomPaint(size: const Size(80, 28), painter: CurvePainter(eq.gains, on ? c.accentInk : c.accentOnBg, stroke: 2.5))),
                Text(eq.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: c.button.weight(600).copyWith(fontSize: 13, color: on ? c.accentInk : c.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Um botão que divide a linha por igual.
class _Wide extends StatelessWidget {
  const _Wide(this.text, this.onTap);

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Tap(
          onTap: onTap,
          label: text,
          color: context.c.surface3,
          press: 0.97,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: context.c.button.weight(600).copyWith(fontSize: 13.5))),
          ),
        ),
      );
}
