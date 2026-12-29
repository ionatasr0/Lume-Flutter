import 'dart:async';

import 'package:flutter/material.dart';

import 'icons.dart';
import 'labs.dart';
import 'labs_screen.dart';
import 'labs_widgets.dart';
import 'player.dart';
import 'settings_parts.dart';
import 'theme.dart';
import 'widgets.dart';

/// Labs › Perfil do fone. A correção (AutoEq) é uma camada à parte: não mexe na curva do equalizador.
class PhonePage extends StatelessWidget {
  const PhonePage({super.key, required this.player});

  final LumePlayer player;

  static String _width(int v) => switch (v) { 0 => 'Mono', 100 => 'Normal', _ => '$v%' };

  Future<void> _pick(BuildContext context, {required bool mine}) async {
    final labs = LabsLink.labs.value!;
    final now = labs.text('hpMine');
    final key = await showDialog<String>(context: context, builder: (_) => PhonePicker(mine: mine, chosen: now.isNotEmpty));
    if (key == null) return;
    await LabsLink.usePhone(mine ? key : now, target: !mine ? key : key.isEmpty ? '' : labs.text('hpTarget'));
  }

  @override
  Widget build(BuildContext context) => LabsPage('Perfil do fone', player, [
        Pick((l) => (l.text('hpMine'), l.text('hpTarget')), (context, now) {
          final mine = Phone.parse(now.$1);
          final target = Phone.parse(now.$2);
          return SettingsSection(
            'Correção',
            SettingsGroup([
              SettingsRow(
                'Meu fone',
                mine?.label ?? 'Nenhum escolhido',
                trailing: SettingsButton(mine == null ? 'Escolher' : 'Trocar', () => _pick(context, mine: true), main: mine == null, label: mine == null ? 'Escolher meu fone' : 'Trocar meu fone'),
              ),
              SettingsRow(
                'Soar como',
                target?.label ?? 'Neutro (curva JM-1)',
                trailing: SettingsButton('Escolher', mine == null ? null : () => _pick(context, mine: false), label: 'Escolher como soar'),
              ),
            ]),
            note: '${mine == null ? 'Escolha o seu fone primeiro, depois como ele deve soar.' : target == null ? 'O ${mine.label} está corrigido para o som neutro.' : 'O ${mine.label} está imitando o ${target.label}.'}'
                '${mine != null && mine.typical ? ' O seu modelo não foi medido: o resultado é aproximado.' : ''}'
                ' Medições do projeto AutoEq.',
          );
        }),
        SettingsSection(
          'Palco',
          SettingsGroup([
            const LevelRow(
              'crossfeed',
              'Crossfeed',
              'Mistura um pouco de cada lado no outro, como caixas de som. Cansa menos em discos antigos.',
              [1, 2, 3],
              names: ['Não', 'Suave', 'Médio', 'Forte'],
            ),
            Pick(
              (l) => l.n('width'),
              (context, now) => StepSlider(
                'Largura estéreo',
                now,
                (v) => LabsLink.change({'width': v}),
                max: 200,
                step: 10,
                shown: _width,
                about: (_) => 'O quanto o som se espalha para os lados',
                below: (context, _) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      for (final (t, side) in const [('Mono', TextAlign.start), ('Normal', TextAlign.center), ('Bem aberto', TextAlign.end)])
                        Expanded(child: Text(t, textAlign: side, style: context.c.tiny)),
                    ],
                  ),
                ),
              ),
            ),
            Pick(
              (l) => l.on('karaoke'),
              (context, on) => SwitchRow('Karaokê', 'Tira a voz do centro e mantém o grave. Funciona melhor em gravações de estúdio.', on, (v) => LabsLink.change({'karaoke': v}), beta: true),
            ),
          ]),
        ),
      ]);
}

/// Busca entre os fones medidos. Devolve a chave; vazia é o neutro ou, em Meu fone, nenhum.
class PhonePicker extends StatefulWidget {
  const PhonePicker({super.key, required this.mine, this.chosen = false});

  final bool mine;

  /// Já há um: dá para tirar.
  final bool chosen;

  @override
  State<PhonePicker> createState() => _PhonePickerState();
}

class _PhonePickerState extends State<PhonePicker> {
  Timer? _wait;
  String _query = '';
  List<Phone>? _found;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _type(String text) {
    _query = text.trim();
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 160), _search);
  }

  Future<void> _search() async {
    final query = _query;
    final found = await LabsLink.phones(query);
    if (mounted && query == _query) setState(() => _found = found);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final found = _found;
    Widget item(String title, String about, String key) => Tap(
          onTap: () => Navigator.pop(context, key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: c.body), Text(about, style: c.tiny)])),
          ),
        );
    return Dialog(
      backgroundColor: c.light ? c.surface : c.surface2,
      shape: const RoundedRectangleBorder(borderRadius: Corner.card),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(left: 8), child: Text(widget.mine ? 'Qual é o seu fone?' : 'Soar como qual fone?', style: c.cardTitle)),
            const SizedBox(height: 14),
            TextField(
              onChanged: _type,
              style: c.body,
              cursorColor: c.accentOnBg,
              decoration: InputDecoration(
                hintText: 'Marca ou modelo',
                hintStyle: c.body.weight(400).copyWith(color: c.muted),
                filled: true,
                fillColor: c.light ? c.surface2 : c.surface3,
                prefixIcon: Padding(padding: const EdgeInsets.all(12), child: Drawn(Glyphs.search, size: 20, color: c.muted)),
                border: const OutlineInputBorder(borderRadius: Corner.control, borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SizedBox(
                height: 420,
                child: found == null
                    ? null
                    : ListView(
                        children: [
                          if (_query.isEmpty && !widget.mine) item('Neutro (curva JM-1)', 'O som de referência do Lume, sem a cara de nenhum fone', ''),
                          if (_query.isEmpty && widget.mine && widget.chosen) item('Nenhum', 'Tira a correção do fone', ''),
                          for (final p in found)
                            if (!p.typical)
                              item(p.name, '${p.kind} · medido por ${p.source}', p.key)
                            else if (widget.mine)
                              item('Não achei o meu: ${p.label.toLowerCase()}', 'Média de ${p.source} medidos. Resultado aproximado.', p.key),
                          if (found.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('Nenhum modelo com esse nome.', style: c.small)),
                        ],
                      ),
              ),
            ),
            Align(alignment: Alignment.centerRight, child: TextAction('Fechar', () => Navigator.pop(context), color: c.text)),
          ],
        ),
      ),
    );
  }
}
