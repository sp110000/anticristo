// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/embedding/embedder.dart
//
// Abstracción del motor de EMBEDDINGS semánticos, independiente de la
// plataforma (Dart puro, web-safe). Ambas implementaciones ejecutan el mismo
// GGUF (un `EmbeddingModel`):
//   - `GgufEmbedder` (escritorio/móvil): llama.cpp vía `vierordt_llm`.
//   - `WebEmbedder` (navegador): wllama, segunda instancia.
// Sin el modelo instalado, `isAvailable` es `false` y `RagService` usa la
// recuperación léxica (FTS5/BM25).

import 'embedding_model.dart';

abstract class Embedder {
  /// Modelo que ejecuta.
  EmbeddingModel get modelo;

  /// Carga el modelo si ya está instalado (sin red). No lanza.
  Future<void> init();

  /// ¿Está el motor semántico cargado y listo?
  bool get isAvailable;

  /// ¿Está el fichero del modelo descargado en este dispositivo?
  Future<bool> isInstalled();

  /// Descarga (si hace falta) y carga el modelo. `onProgress` en 0..1.
  Future<void> install({void Function(double progress)? onProgress});

  /// Dimensión del vector.
  int get dimension;

  /// Vector normalizado L2. [query] = `true` para la pregunta del usuario y
  /// `false` para el texto que se indexa (cada uno lleva su prefijo).
  Future<List<double>> encode(String text, {bool query = false});

  void dispose();
}
