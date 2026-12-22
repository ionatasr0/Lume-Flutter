import 'package:flutter_test/flutter_test.dart';
import 'package:lume_mini/window.dart';

void main() {
  final items = List.generate(8, (i) => 'm$i');

  test('carrega só as próximas', () {
    expect(nextUp(items, 1, ahead: 3, wrap: false), ['m2', 'm3', 'm4']);
    expect(nextUp(items, 6, ahead: 3, wrap: false), ['m7']);
    expect(nextUp(items, 7, ahead: 3, wrap: false), isEmpty);
  });

  test('repetir fila dá a volta', () {
    expect(nextUp(items, 6, ahead: 3, wrap: true), ['m7', 'm0', 'm1']);
    expect(nextUp(['só'], 0, ahead: 2, wrap: true), ['só', 'só']);
  });

  test('acha onde a fila mudou', () {
    expect(samePrefix(['a', 'b', 'c'], ['a', 'x', 'c']), 1);
    expect(samePrefix(['a', 'b'], ['a', 'b', 'c']), 2);
  });
}
