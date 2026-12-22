/// O que o motor deve ter carregado depois da faixa atual: só as próximas [ahead],
/// e não a biblioteca inteira. Com repetir fila, dá a volta pro começo.
List<T> nextUp<T>(List<T> items, int index, {required int ahead, required bool wrap}) {
  final out = <T>[];
  for (var step = 1; step <= ahead; step++) {
    final i = index + step;
    if (i < items.length) {
      out.add(items[i]);
    } else if (wrap && items.isNotEmpty) {
      out.add(items[i % items.length]);
    } else {
      break;
    }
  }
  return out;
}

/// Quantos do começo das duas listas são os mesmos.
int samePrefix<T>(List<T> a, List<T> b) {
  var n = 0;
  while (n < a.length && n < b.length && identical(a[n], b[n])) {
    n++;
  }
  return n;
}
