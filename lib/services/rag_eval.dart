// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/rag_eval.dart
//
// Métricas de evaluación del RAG y comprobación de citas (lógica pura, sin
// Flutter): las usa `test/rag_eval/rag_eval_test.dart` (Fase 0, «medir antes
// de afirmar»; resultados en docs/21-evaluacion-rag.md).

/// Recall@k medio: fracción de preguntas en las que al menos un fragmento
/// relevante aparece entre los [k] primeros. (Con un relevante por pregunta,
/// que es el caso del gold set, coincide con el «hit rate».)
double recallAtK(List<List<String>> ranked, List<Set<String>> relevant, int k) {
  if (ranked.isEmpty) return 0;
  var hits = 0;
  for (var i = 0; i < ranked.length; i++) {
    if (ranked[i].take(k).any(relevant[i].contains)) hits++;
  }
  return hits / ranked.length;
}

/// Mean Reciprocal Rank: media de 1/posición del primer relevante (0 si no
/// aparece). [cutoff] limita la lista considerada (null = entera).
double meanReciprocalRank(List<List<String>> ranked, List<Set<String>> relevant,
    {int? cutoff}) {
  if (ranked.isEmpty) return 0;
  var sum = 0.0;
  for (var i = 0; i < ranked.length; i++) {
    final list = cutoff == null ? ranked[i] : ranked[i].take(cutoff).toList();
    final pos = list.indexWhere(relevant[i].contains);
    if (pos >= 0) sum += 1 / (pos + 1);
  }
  return sum / ranked.length;
}

/// Reciprocal Rank Fusion con la MISMA fórmula que `RagService.retrieve`
/// (`rag_service.dart:127-147`): `Σ 1/(k + rank)`, k = 60, rank desde 1.
/// Copia para evaluar sin Drift; si cambia allí, debe cambiar aquí.
List<String> reciprocalRankFusion(List<List<String>> lists, {int k = 60}) {
  final scores = <String, double>{};
  for (final list in lists) {
    for (var i = 0; i < list.length; i++) {
      scores[list[i]] = (scores[list[i]] ?? 0) + 1.0 / (k + i + 1);
    }
  }
  return scores.keys.toList()..sort((a, b) => scores[b]!.compareTo(scores[a]!));
}

/// Referencias a fragmentos de una respuesta que NO existen en el contexto.
///
/// El prompt numera el contexto como `Fragmento 1…N` (`llm_engine.dart`,
/// `_buildFullMessage`). Se reconocen las dos formas en que un modelo cita:
/// `[n]` / `[n, m]` y «Fragmento n». Devuelve los números fuera de `1..N`
/// (ordenados y sin repetir); vacío = todas las citas son válidas.
List<int> citasInvalidas(String respuesta, int numFragmentos) {
  final citados = <int>{};
  for (final m
      in RegExp(r'\[(\d+(?:\s*[,;]\s*\d+)*)\]').allMatches(respuesta)) {
    for (final n in m.group(1)!.split(RegExp(r'[,;]'))) {
      citados.add(int.parse(n.trim()));
    }
  }
  for (final m in RegExp(r'[Ff]ragmento\s+(\d+)').allMatches(respuesta)) {
    citados.add(int.parse(m.group(1)!));
  }
  return citados.where((n) => n < 1 || n > numFragmentos).toList()..sort();
}
