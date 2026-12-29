import 'package:flutter/material.dart';

import 'icons.dart';
import 'labs_widgets.dart';
import 'look.dart';
import 'prefs.dart';
import 'rest.dart';
import 'settings_parts.dart';
import 'theme.dart';
import 'widgets.dart';

const _colors = ['lilás', 'azul', 'rosa', 'laranja', 'amarelo', 'vermelho', 'gelo'];

/// Ajustes › Aparência.
class LookSettings extends StatelessWidget {
  const LookSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final look = Look.now;
    return SettingsPage('Aparência', [
      SettingsSection(
        'Tema',
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(spacing: 10, children: [for (final t in LumeTheme.values) Expanded(child: _ThemeCard(t, on: t == look.theme, onTap: () => look.change(theme: t)))]),
        ),
        note: 'O player, as letras e a fila ficam sempre escuros, por cima da capa.',
      ),
      SettingsSection(
        'Cor de destaque',
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            runSpacing: 10,
            children: [
              for (final (i, color) in accentChoices.indexed)
                Semantics(
                  selected: color == look.accent,
                  child: Tap(
                    onTap: () => look.change(accent: color),
                    label: 'Cor ${_colors[i]}',
                    color: color,
                    radius: const BorderRadius.all(Radius.circular(13)),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(borderRadius: const BorderRadius.all(Radius.circular(13)), border: color == look.accent ? Border.all(width: 3, color: c.text) : null),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      SettingsSection('Hotbar', const _Hotbar(), note: 'As setas mudam a ordem e a chave esconde a aba. O app sempre abre em Faixas.'),
      SettingsSection(
        'Movimento',
        PrefsBuilder((context, prefs) => SettingsGroup([
              SwitchRow('Diminuir animações', 'Troca deslizes e entradas por um corte simples', !prefs.animations, (on) => PrefsLink.change({'animations': !on})),
            ])),
      ),
      SettingsSection(
        'Descanso de tela',
        SettingsGroup([
          ValueListenableBuilder(
            valueListenable: Rest.auto,
            builder: (context, on, _) => SwitchRow('Descanso automático', 'Entra depois de 8 segundos sem toque no player', on, Rest.setAuto),
          ),
          ValueListenableBuilder(
            valueListenable: Rest.amoled,
            builder: (context, on, _) => SwitchRow('Descanso para tela AMOLED', 'Fundo preto, que escurece e muda de lugar', on, Rest.setAmoled),
          ),
        ]),
        note: 'No descanso ficam só a capa, o nome, a barra e o verso.',
      ),
    ]);
  }
}

/// A barra como vai ficar e, embaixo, cada aba com as setas e a chave.
class _Hotbar extends StatelessWidget {
  const _Hotbar();

  void _move(List<LumeTab> tabs, int from, int by) {
    final next = [...tabs];
    next.insert(from + by, next.removeAt(from));
    PrefsLink.change({'tabs': [for (final t in next) t.key]});
  }

  void _show(Set<LumeTab> hidden, LumeTab tab, bool on) => PrefsLink.change({
        'hiddenTabs': [for (final t in on ? hidden.difference({tab}) : {...hidden, tab}) t.key],
      });

  @override
  Widget build(BuildContext context) => PrefsBuilder((context, prefs) {
        final c = context.c;
        final tabs = prefs.tabs;
        return SettingsGroup([
          ExcludeSemantics(
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  for (final t in prefs.visibleTabs) Expanded(child: Center(child: Drawn(t.glyph, color: t == LumeTab.faixas ? c.accentOnBg : c.muted))),
                ],
              ),
            ),
          ),
          for (final (i, tab) in tabs.indexed)
            Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  Drawn(tab.glyph, size: 22, color: prefs.hiddenTabs.contains(tab) ? c.faint : c.text),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tab.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body.copyWith(color: prefs.hiddenTabs.contains(tab) ? c.muted : c.text)),
                        if (tab == LumeTab.faixas) Text('Tela inicial', maxLines: 1, style: c.small),
                      ],
                    ),
                  ),
                  Btn(Glyphs.chevronUp, 'Subir ${tab.label}', i == 0 ? null : () => _move(tabs, i, -1), size: 44, color: i == 0 ? c.faint.withValues(alpha: 0.4) : c.soft),
                  Btn(Glyphs.chevronDown, 'Descer ${tab.label}', i == tabs.length - 1 ? null : () => _move(tabs, i, 1), size: 44, color: i == tabs.length - 1 ? c.faint.withValues(alpha: 0.4) : c.soft),
                  SizedBox(
                    width: 72,
                    child: Center(
                      child: tab == LumeTab.faixas
                          ? Semantics(label: 'Faixas não pode ser escondida', child: Drawn(Glyphs.lock, size: 20, color: c.faint))
                          : LabSwitch(!prefs.hiddenTabs.contains(tab), (on) => _show(prefs.hiddenTabs, tab, on), label: 'Mostrar ${tab.label}'),
                    ),
                  ),
                ],
              ),
            ),
        ]);
      });
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard(this.theme, {required this.on, required this.onTap});

  final LumeTheme theme;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final its = Palette(theme, Look.now.accent);
    Widget bar(Color color, {double? width}) => Container(width: width, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)));
    return Semantics(
      selected: on,
      child: Tap(
        onTap: onTap,
        label: theme.label,
        color: c.surface,
        radius: Corner.card,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(borderRadius: Corner.card, border: Border.all(width: 2, color: on ? c.accentOnBg : Colors.transparent)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 72,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: its.bg, borderRadius: Corner.segmentItem, border: Border.all(color: c.line)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    FractionallySizedBox(widthFactor: 0.6, child: bar(its.text)),
                    FractionallySizedBox(widthFactor: 0.85, child: bar(its.surface3)),
                    Align(alignment: Alignment.centerRight, child: bar(its.accent, width: 26)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(padding: const EdgeInsets.only(left: 4, bottom: 2), child: Text(theme.label, style: c.body)),
            ],
          ),
        ),
      ),
    );
  }
}
