import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'diary.dart';

/// Todos os ajustes do Labs, com os mesmos nomes do LabsConfig do Lume. Não muda: [change] faz outro.
@immutable
class Labs {
  const Labs(this._v);

  final Map<Object?, Object?> _v;

  int n(String key) => _v[key]! as int;
  bool on(String key) => _v[key]! as bool;
  String text(String key) => _v[key]! as String;

  bool get eqEnabled => on('eqEnabled');
  bool get eqLocked => on('eqLocked');
  String get preset => text('preset');

  /// A curva do equalizador nas 32 frequências de [eqHertz]. É uma só, em qualquer jeito de ver.
  List<double> get curve => _v['curve']! as List<double>;

  /// Em %: 85 é 0,85×.
  int get speed => n('speed');

  /// Pedido pela pessoa; se o Android aceitou, quem diz é a saída de som.
  bool get bitPerfect => on('bitPerfect');

  Labs change(Map<String, Object?> changes) => Labs({..._v, ...changes});

  /// Só estas chaves de agora, para poder desfazer.
  Map<String, Object?> only(Iterable<String> keys) => {for (final k in keys) k: _v[k]};

  /// A página Efeitos inteira desligada.
  static const noEffects = <String, Object?>{
    'speed': 100, 'reverb': 0, 'echo': 0, 'wide': 0, 'spin': false, 'toneBass': 0, 'toneTreble': 0, 'exciter': 0, 'deEsser': 0, 'chorus': 0, 'night': 0, //
  };

  /// Efeitos ligados, na ordem da página.
  List<String> get effects => [
        if (speed != 100) speedNames[(speed, on('keepPitch'))] ?? 'Velocidade ${times(speed)}',
        if (n('reverb') > 0) 'Reverb',
        if (n('echo') > 0) 'Eco',
        if (n('wide') > 0) 'Surround',
        if (on('spin')) '8D',
        if (n('toneBass') != 0) 'Grave',
        if (n('toneTreble') != 0) 'Agudo',
        if (n('exciter') > 0) 'Brilho',
        if (n('deEsser') > 0) 'Menos "S"',
        if (n('chorus') > 0) 'Chorus',
        if (n('night') > 0) 'Volume noturno',
      ];
}

/// As velocidades com nome. O tom muda junto.
const speedNames = {(85, false): 'Slowed', (115, false): 'Speed up', (125, false): 'Nightcore'};

/// "0,85×".
String times(int percent) => '${(percent / 100).toStringAsFixed(2).replaceAll('.', ',')}×';

/// "+3", "−3", "0".
String decibels(double v) {
  final whole = v.round();
  return whole == 0 ? '0' : '${whole > 0 ? '+' : '−'}${whole.abs()}';
}

/// As 32 frequências da curva, de 20 Hz a 20 kHz (as mesmas do motor).
final eqHertz = [for (var i = 0; i < 32; i++) 20 * pow(1000, i / 31).toDouble()];

/// "250", "1,6k", "20k".
String hertz(double hz) => hz >= 10000
    ? '${(hz / 1000).round()}k'
    : hz >= 1000
        ? '${(hz / 1000).toStringAsFixed(1).replaceAll('.', ',').replaceFirst(',0', '')}k'
        : '${hz.round()}';

/// Um preset, do app ou da pessoa: o nome e a curva de 32 pontos.
typedef Eq = ({String name, List<double> gains});

/// Os jeitos de ver a mesma curva. Cada barra é um dos 32 pontos dela.
enum EqView {
  basic('Básico', 'Cinco barras com nome. Bom para começar.', [5, 11, 17, 24, 29], ['']),
  /// Só na tela cheia: uma barra por oitava.
  ten('10 bandas', '', [2, 5, 8, 11, 14, 18, 21, 24, 27, 30], ['']),
  sixteen('16 bandas', 'O mesmo som, com mais detalhe. Escolha uma parte da curva.', [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 27, 29, 31], ['Graves e corpo', 'Voz e agudos']),
  all('32 bandas', 'Ajuste fino. Escolha uma parte da curva e mexa em 8 barras por vez.', [
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, //
  ], ['Graves', 'Corpo', 'Voz', 'Agudos']);

  const EqView(this.label, this.about, this.points, this.parts);

  final String label;
  final String about;
  final List<int> points;
  final List<String> parts;

  /// As barras de uma parte, no máximo 8; a tela cheia mostra [points] inteiro.
  List<int> bars(int part) => this == basic ? points : points.sublist(part * 8, part * 8 + 8);

  static const _names = ['Fundo', 'Grave', 'Voz', 'Detalhe', 'Brilho'];
  /// Os nomes de sempre das dez oitavas; cada barra leva a oitava dela inteira.
  static const _octaves = ['31', '62', '125', '250', '500', '1k', '2k', '4k', '8k', '16k'];
  String name(int point) => switch (this) { basic => _names[points.indexOf(point)], ten => _octaves[points.indexOf(point)], _ => hertz(eqHertz[point]) };
  String fullName(int point) {
    final short = name(point);
    return this == basic ? short : short.endsWith('k') ? '${short.replaceFirst('k', '')} kHz' : '$short Hz';
  }

  /// Põe [db] num ponto. O que muda se espalha até as barras vizinhas deste jeito de ver e soma com a curva
  /// que já existe: o ajuste fino feito nas 32 continua lá.
  List<double> put(List<double> curve, int point, double db) {
    final at = points.indexOf(point);
    final from = at == 0 ? -1 : points[at - 1];
    final to = at == points.length - 1 ? 32 : points[at + 1];
    final delta = db.clamp(-12.0, 12.0) - curve[point];
    double part(int i) => i == point || (i < point && from < 0) || (i > point && to > 31)
        ? 1
        : i <= from || i >= to
            ? 0
            : (1 - cos(pi * (i < point ? (i - from) / (point - from) : (to - i) / (to - point)))) / 2;
    return Float64List.fromList([for (var i = 0; i < 32; i++) i == point ? curve[i] + delta : (curve[i] + delta * part(i)).clamp(-12.0, 12.0)]);
  }
}

/// O que mora em cada pedaço do som, em português simples.
String aboutHertz(double hz) => switch (hz) {
      < 50 => 'O tremor, mais sentido do que ouvido',
      < 115 => 'O peso do bumbo e do baixo',
      < 260 => 'O corpo do baixo e da bateria',
      < 720 => 'O calor da voz. Demais, fica abafado',
      < 1500 => 'Traz a voz para a frente',
      < 4600 => 'Clareza da voz. Demais, cansa',
      < 9000 => 'O som do S e dos pratos',
      _ => 'O brilho lá em cima',
    };

/// Os presets salvos pela pessoa.
extension MyEqs on List<Eq> {
  static const custom = 'Personalizado';
  static const maxName = 30;
  static const _most = 100;

  static String clean(String name) => name.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();
  static bool _same(String a, String b) => clean(a).toLowerCase() == clean(b).toLowerCase();

  Eq? find(String name) => where((e) => _same(e.name, name)).firstOrNull;

  /// Com um nome que já existe, atualiza no mesmo lugar.
  List<Eq> saved(String name, List<double> gains) {
    final item = (name: clean(name), gains: gains);
    return find(name) == null ? [item, ...this] : [for (final e in this) _same(e.name, name) ? item : e];
  }

  List<Eq> without(String name) => [for (final e in this) if (!_same(e.name, name)) e];
  List<Eq> renamed(String from, String to) => [for (final e in this) _same(e.name, from) ? (name: clean(to), gains: e.gains) : e];

  /// O que impede salvar com esse nome; nulo se pode. [renaming] é o nome atual, quando for renomear.
  String? problem(String name, {String? renaming}) {
    final it = clean(name);
    final existing = find(it);
    if (it.isEmpty) return 'Dê um nome para o preset.';
    if (it.length > maxName) return 'Use até $maxName letras.';
    if ([custom, for (final p in LabsLink.presets) p.name].any((r) => _same(r, it))) return '"$it" já é um nome do app. Escolha outro.';
    if (renaming != null && existing != null && !_same(existing.name, renaming)) return 'Já existe um preset com esse nome.';
    if (renaming == null && existing == null && length >= _most) return 'Já são $_most presets salvos. Apague um para salvar outro.';
    return null;
  }

  /// O primeiro "Meu EQ 1" livre.
  String suggest() {
    var n = 1;
    while (find('Meu EQ $n') != null) {
      n++;
    }
    return 'Meu EQ $n';
  }
}

/// Um fone medido pelo projeto AutoEq.
class Phone {
  const Phone(this.name, this.type, [this.source = '']);

  /// A chave guardada é "nome|tipo".
  static Phone? parse(String key) {
    final at = key.lastIndexOf('|');
    return at <= 0 ? null : Phone(key.substring(0, at), key.substring(at + 1));
  }

  final String name;
  final String type;
  final String source;

  String get key => '$name|$type';
  bool get typical => name == '__tipico__';
  String get kind => const {'in': 'In-ear', 'over': 'Over-ear', 'bud': 'Earbud'}[type] ?? type;
  String get label => typical ? '$kind típico' : name;
}

/// Fala com o LumeSettings, no lado Kotlin. Quem aplica no som é o motor.
abstract final class LabsLink {
  static const _calls = MethodChannel('lume/labs');
  static const _states = EventChannel('lume/labs/state');

  /// Nulo até o Kotlin contar como está.
  static final labs = ValueNotifier<Labs?>(null);
  static final saved = ValueNotifier(const <Eq>[]);

  /// Os do app, na ordem em que aparecem.
  static List<Eq> presets = const [];
  static int sdk = 0;

  static Map<String, Object?> _waiting = {};
  static bool _sending = false;

  static void connect() => _states.receiveBroadcastStream().listen(
        (s) => receive(s! as Map<Object?, Object?>),
        onError: (Object e) => Diary.note('ERRO nos ajustes do Labs: $e'),
      );

  @visibleForTesting
  static void receive(Map<Object?, Object?> s) {
    List<Eq> read(List<Object?> items) => [for (final e in items.cast<Map<Object?, Object?>>()) (name: e['name']! as String, gains: e['gains']! as List<double>)];
    if (s['presets'] case final List<Object?> list) {
      sdk = s['sdk']! as int;
      presets = read(list);
    }
    if (s['saved'] case final List<Object?> list) saved.value = read(list);
    if (s['labs'] case final Map<Object?, Object?> m) {
      // O eco de um ajuste que já ficou para trás não pode puxar o controle de volta sob o dedo.
      if (!_sending) labs.value = Labs(m);
    }
  }

  /// Muda na tela na hora. Para o motor vai um recado de cada vez, sempre com o valor mais novo.
  static void change(Map<String, Object?> changes) {
    final now = labs.value;
    if (now == null) return;
    labs.value = now.change(changes);
    _waiting.addAll(changes);
    if (!_sending) _flush();
  }

  static Future<void> _flush() async {
    _sending = true;
    Map<Object?, Object?>? now;
    while (_waiting.isNotEmpty) {
      final next = _waiting;
      _waiting = {};
      // A resposta é como ficou de verdade no motor.
      now = await _tell<Map<Object?, Object?>>('set', next);
    }
    _sending = false;
    if (now != null) labs.value = Labs(now);
  }

  static Future<T?> _tell<T>(String method, [Object? args]) async {
    try {
      return await _calls.invokeMethod<T>(method, args);
    } catch (e) {
      Diary.note('ERRO no Labs ($method): $e');
      return null;
    }
  }

  static void save(List<Eq> items) {
    saved.value = items;
    _tell('saved', [for (final e in items) {'name': e.name, 'gains': Float64List.fromList(e.gains)}]);
  }

  static Future<List<Phone>> phones(String query) async {
    final list = await _calls.invokeListMethod<Map<Object?, Object?>>('phones', {'query': query}).catchError((Object _) => null);
    return [for (final p in list ?? const <Map<Object?, Object?>>[]) Phone(p['name']! as String, p['type']! as String, p['source']! as String)];
  }

  /// O Kotlin calcula a correção. Sem [mine], o perfil sai. O equalizador não muda.
  static Future<void> usePhone(String mine, {String target = ''}) => _tell('phone', {'mine': mine, 'target': target});

  /// Todo toque no equalizador passa por aqui: travado, nada muda.
  static void eq(Map<String, Object?> changes) => labs.value!.eqLocked ? null : change(changes);

  static void useEq(Eq eq) => LabsLink.eq({'preset': eq.name, 'curve': eq.gains, 'eqEnabled': true});
  static void setBar(EqView view, int point, double db) =>
      eq({'preset': MyEqs.custom, 'eqEnabled': true, 'curve': view.put(labs.value!.curve, point, db)});

  /// Desliga os efeitos e devolve como estava, para o Desfazer.
  static Map<String, Object?> effectsOff() {
    final before = labs.value!.only(Labs.noEffects.keys);
    change(Labs.noEffects);
    return before;
  }
}
