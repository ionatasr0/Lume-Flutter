import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'diary.dart';
import 'library.dart';
import 'player.dart';
import 'theme.dart';
import 'widgets.dart';

void openDiagnosis(BuildContext context, LumePlayer player) {
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DiagnosisScreen(player: player)));
}

class DiagnosisScreen extends StatefulWidget {
  const DiagnosisScreen({super.key, required this.player});

  final LumePlayer player;

  @override
  State<DiagnosisScreen> createState() => _DiagnosisScreenState();
}

class _DiagnosisScreenState extends State<DiagnosisScreen> {
  String _report = 'Lendo…';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    String text;
    try {
      text = await Library.report();
    } catch (e) {
      text = 'Não consegui ler o registro do Android: $e';
    }
    if (mounted) setState(() => _report = text);
  }

  String get _all => [
        _report.trim(),
        'ROLAGEM\n${Smooth.summary}, modo ${Lab.looseScroll.value ? 'solto' : 'Android'}',
        'AGORA\n${Diary.lines.join('\n')}',
        if (Diary.before.isNotEmpty) 'ANTES DE FECHAR\n${Diary.before.join('\n')}',
      ].join('\n\n');

  Future<void> _markGlitch() async {
    final song = widget.player.current?.song;
    final output = await Library.output().catchError((Object _) => <String, String>{});
    Diary.note('PICOTOU: ${song?.format ?? 'nada tocando'}, saída ${output['kind'] ?? '?'}, '
        'motor ${widget.player.audio.processingState.name}, posição ${widget.player.audio.position.inSeconds} s');
    if (!mounted) return;
    setState(() {});
    _say('Anotado.');
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Row(
                  children: [
                    Btn(Icons.arrow_back_rounded, 'Voltar', () => Navigator.pop(context)),
                    const SizedBox(width: 4),
                    Expanded(child: Text('Diagnóstico', style: inter(22, weight: 800))),
                    TextButton(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _all));
                        if (mounted) _say('Copiado. É só colar na conversa.');
                      },
                      child: Text('Copiar', style: inter(14, weight: 600, color: Lume.accent)),
                    ),
                  ],
                ),
              ),
              ValueListenableBuilder(
                valueListenable: Lab.looseScroll,
                builder: (context, loose, _) => SwitchListTile(
                  title: Text('Rolagem solta', style: inter(15, weight: 600)),
                  subtitle: Text('Desliza mais e quica nas pontas. Desligada, imita o Android.', style: inter(12.5, color: Lume.muted)),
                  value: loose,
                  onChanged: (on) {
                    Lab.looseScroll.value = on;
                    Smooth.reset();
                    Library.setLooseScroll(on);
                    setState(() {});
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: OutlinedButton(onPressed: _markGlitch, child: const Text('Picotou agora')),
              ),
              const Divider(height: 1, color: Lume.line),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Text(_all, style: inter(12.5, color: Lume.soft, height: 1.5)),
                ),
              ),
            ],
          ),
        ),
      );
}
