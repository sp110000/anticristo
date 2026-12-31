// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/embedding/embedding_model.dart
//
// Modelos de EMBEDDINGS de la búsqueda por significado. Los ejecuta el mismo
// llama.cpp que el chat y se descargan bajo demanda desde Gestión de modelos.
// Comparados en `docs/21-evaluacion-rag.md`: e5 es el ligero (va bien en
// cualquier equipo) y EmbeddingGemma, el preciso.

/// Datos fijos de cada modelo de embeddings.
enum EmbeddingModel {
  /// multilingual-e5-small (intfloat, MIT). El GGUF lo genera
  /// `.github/workflows/modelos.yml`: los de terceros traían el tokenizador mal.
  e5(
    displayName: 'multilingual-e5-small',
    fileName: 'multilingual-e5-small-q5_0.gguf',
    sha256: '028f03b46cf774e55ba41cf355f4bc44455c657a27e08716a928f8cd67ecfa52',
    sizeMb: 92,
    dimension: 384,
    nativeUrl: 'https://github.com/sp110000/intelligence/releases/download/'
        'modelos/multilingual-e5-small-q5_0.gguf',
    // Servido junto a la app (las descargas de GitHub no llevan CORS). Lo copia
    // ahí `.github/workflows/pages.yml`.
    webUrl: 'embed/multilingual-e5-small-q5_0.gguf',
    // Se entrenó con prefijos; sin ellos la similitud empeora.
    prefijoPregunta: 'query: ',
    prefijoTexto: 'passage: ',
    // Da valores altos incluso a textos ajenos (~0,72); los relevantes, ≥ ~0,80
    // (medido con `packages/vierordt_llm/test/embed_e2e_test.dart`).
    minSimilarity: 0.78,
  ),

  /// EmbeddingGemma 300M (Google, licencia Gemma), Q8_0 de ggml-org.
  gemma(
    displayName: 'EmbeddingGemma 300M',
    fileName: 'embeddinggemma-300M-Q8_0.gguf',
    sha256: 'b5ce9d77a3fc4b3b39ccb5643c36777911cc4eb46a66962eadfa3f5f60490d63',
    sizeMb: 334,
    dimension: 768,
    nativeUrl: _urlGemma,
    webUrl: _urlGemma,
    prefijoPregunta: 'task: search result | query: ',
    prefijoTexto: 'title: none | text: ',
    // Medido (tool/rag_eval): el 98 % de los fragmentos buenos pasa de 0,26 y
    // lo ajeno queda por debajo; separa mucho mejor que e5.
    minSimilarity: 0.26,
  );

  const EmbeddingModel({
    required this.displayName,
    required this.fileName,
    required this.sha256,
    required this.sizeMb,
    required this.dimension,
    required this.nativeUrl,
    required this.webUrl,
    required this.prefijoPregunta,
    required this.prefijoTexto,
    required this.minSimilarity,
  });

  // Revisión fija: el contenido no puede cambiar sin que cambie el SHA-256.
  static const _urlGemma =
      'https://huggingface.co/ggml-org/embeddinggemma-300M-GGUF/resolve/'
      '0f741b5a6585bd53aeb15cd1372c56f2a0f65e12/embeddinggemma-300M-Q8_0.gguf';

  final String displayName;
  final String fileName;
  final String sha256;
  final int sizeMb;
  final int dimension;

  /// Escritorio y móvil.
  final String nativeUrl;
  final String webUrl;
  final String prefijoPregunta;
  final String prefijoTexto;

  /// Similitud coseno mínima para considerar relevante un fragmento.
  final double minSimilarity;

  String query(String text) => '$prefijoPregunta$text';
  String passage(String text) => '$prefijoTexto$text';
}
