// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/models/processing_result.dart

import 'knowledge_chunk.dart';

class ProcessingResult {
  final List<KnowledgeChunk> chunks;
  final String? errorMessage;

  /// Avisos que no impiden usar el documento (páginas sin leer, filas de más).
  final List<String> avisos;

  ProcessingResult(
      {required this.chunks, this.errorMessage, this.avisos = const []});

  bool get hasError => errorMessage != null;
}
