// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Embeddings con modelo real. Requiere LILI_LLM_LIB y LILI_EMBED_MODEL
// (p. ej. multilingual-e5-small-Q8_0.gguf); si faltan, se omite.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

double cos(List<double> a, List<double> b) {
  var s = 0.0;
  for (var i = 0; i < a.length; i++) {
    s += a[i] * b[i];
  }
  return s;
}

void main() {
  final model = Platform.environment['LILI_EMBED_MODEL'];
  test('e5: similitud semántica en español', () async {
    final e = await LlamaEmbedder.load(model!);
    expect(e.dimension, 384);
    final q = await e.embed('query: ¿Cuánto mide el pico más alto de España?');
    final bien = await e.embed(
        'passage: El Teide, en Tenerife, alcanza 3715 metros de altitud.');
    final mal = await e.embed(
        'passage: Para la tortilla se baten huevos con patatas fritas.');
    final norm = sqrt(q.fold<double>(0, (s, x) => s + x * x));
    expect(norm, closeTo(1, 1e-3));
    // ignore: avoid_print
    print('relevante=${cos(q, bien)} ajeno=${cos(q, mal)}');
    expect(cos(q, bien), greaterThan(cos(q, mal) + 0.05));
    await e.dispose();
  }, skip: model == null ? 'sin LILI_EMBED_MODEL' : false,
      timeout: const Timeout(Duration(minutes: 3)));
}
