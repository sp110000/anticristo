// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/text_chunker.dart
//
// Troceado recursivo de texto en fragmentos para el RAG (lógica pura, sin
// Flutter). Movido sin cambios desde `PdfProcessor` para que la evaluación del
// RAG (`test/rag_eval/`) use exactamente el mismo troceado que la app.

/// Crea chunks a partir de un texto usando una estrategia de división recursiva.
List<String> createTextChunks(String text,
    {required int chunkSize, required int overlap}) {
  final finalChunks = <String>[];
  final initialChunks =
      _recursiveSplit(text, ["\n\n", "\n", ". ", " "], chunkSize);

  String? currentChunk;
  for (final chunk in initialChunks) {
    if (currentChunk == null) {
      currentChunk = chunk;
      continue;
    }

    // Si el chunk actual y el siguiente caben juntos, los fusionamos.
    if (currentChunk.length + chunk.length + 1 <= chunkSize) {
      currentChunk += ' $chunk';
    } else {
      // El chunk actual está lleno, lo añadimos a la lista final.
      finalChunks.add(currentChunk);
      // El nuevo chunk actual empieza con el solapamiento del anterior.
      final overlapIndex = currentChunk.length - overlap;
      final overlapText =
          currentChunk.substring(overlapIndex > 0 ? overlapIndex : 0);
      currentChunk = '$overlapText $chunk';
    }
  }

  if (currentChunk != null) {
    finalChunks.add(currentChunk);
  }

  return finalChunks;
}

/// Algoritmo de división recursiva real.
/// Intenta dividir por una lista de separadores, de más a menos importante.
List<String> _recursiveSplit(
    String text, List<String> separators, int chunkSize) {
  // 1. Caso base: si el texto es más pequeño que el tamaño del chunk, lo devolvemos.
  if (text.length <= chunkSize) {
    return [text];
  }

  // 1b. Sin más separadores disponibles pero el texto sigue excediendo el
  //     límite (p. ej. un token larguísimo sin espacios): partimos de forma
  //     dura por tamaño. Evita `StateError: No element` en `separators.first`.
  if (separators.isEmpty) {
    final pieces = <String>[];
    for (var start = 0; start < text.length; start += chunkSize) {
      final end = start + chunkSize;
      pieces.add(text.substring(start, end < text.length ? end : text.length));
    }
    return pieces;
  }

  // 2. Encontrar el mejor separador para este nivel de recursión.
  final separator = separators.first;
  final nextSeparators =
      separators.length > 1 ? separators.sublist(1) : <String>[];

  // 3. Dividir el texto por el separador.
  final splits = text.split(separator);

  // 4. Procesar cada división.
  List<String> goodSplits = [];
  String buffer = "";

  for (final s in splits) {
    // Si la parte es más grande que el chunk, la dividimos recursivamente.
    if (s.length > chunkSize) {
      if (buffer.isNotEmpty) {
        goodSplits.add(buffer.trim());
        buffer = "";
      }
      // Llamada recursiva con los siguientes separadores.
      goodSplits.addAll(_recursiveSplit(s, nextSeparators, chunkSize));
    } else {
      // Si la parte cabe, la añadimos al buffer.
      if ((buffer + separator + s).length > chunkSize) {
        goodSplits.add(buffer.trim());
        buffer = s;
      } else {
        buffer += (buffer.isEmpty ? "" : separator) + s;
      }
    }
  }

  if (buffer.isNotEmpty) {
    goodSplits.add(buffer.trim());
  }

  return goodSplits;
}
