// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/embedding/embedding_model.dart
//
// Modelo de EMBEDDINGS de la búsqueda por significado: multilingual-e5-small
// (intfloat, MIT) en GGUF, lo ejecuta el mismo llama.cpp que el chat. Lo genera
// `.github/workflows/modelos.yml` (los GGUF de terceros traían el tokenizador
// mal) y se descarga bajo demanda desde Gestión de modelos.

/// Datos fijos del modelo de embeddings.
abstract final class EmbeddingModel {
  static const String displayName = 'multilingual-e5-small';
  static const String fileName = 'multilingual-e5-small-q5_0.gguf';
  static const String sha256 =
      '028f03b46cf774e55ba41cf355f4bc44455c657a27e08716a928f8cd67ecfa52';
  static const int sizeMb = 92;
  static const int dimension = 384;

  /// Escritorio/móvil: release `modelos` del repositorio de Vierordt.
  static const String nativeUrl =
      'https://github.com/sp110000/anticristo/releases/download/modelos/$fileName';

  /// Web: servido junto a la app (mismo origen; las descargas de GitHub no
  /// llevan CORS). Lo copia ahí `.github/workflows/pages.yml`.
  static const String webUrl = 'embed/$fileName';

  /// e5 se entrenó con prefijos: «query: » para la pregunta y «passage: »
  /// para el texto indexado. Sin ellos la similitud empeora.
  static String query(String text) => 'query: $text';
  static String passage(String text) => 'passage: $text';

  /// Similitud coseno mínima para considerar relevante un fragmento. e5 da
  /// valores altos incluso a textos ajenos (~0,72); los relevantes, ≥ ~0,80
  /// (medido con `packages/vierordt_llm/test/embed_e2e_test.dart`).
  static const double minSimilarity = 0.78;
}
