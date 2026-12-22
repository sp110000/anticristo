// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/rag_service.dart
//
// Recuperación de fragmentos de los documentos del usuario (RAG).
//
// Dos ramas combinadas con Reciprocal Rank Fusion (RRF):
//   - léxica: FTS5/BM25 sin palabras vacías y con mínimo de términos
//     (`DatabaseService.searchRelevantChunks`). Siempre disponible.
//   - semántica: embeddings de multilingual-e5-small (GGUF, el mismo llama.cpp
//     que el chat; ver `embedding/`) comparados por coseno con TODOS los
//     fragmentos indexados, con umbral `EmbeddingModel.minSimilarity`. Solo si
//     el usuario instaló el modelo (Gestión de modelos).
//
// Los vectores guardados se marcan con el SHA del modelo que los generó
// (`_indexMarker`); al cambiar de modelo se re-indexan (`migrateEmbeddings`).

import '../models/knowledge_chunk.dart';
import 'package:logging/logging.dart';
import '../services/database_service.dart';
import 'embedding/embedder.dart';
import 'embedding/embedder_factory.dart';
import 'embedding/embedding_model.dart';
import 'catalog/catalog_persistence.dart';

/// Servicio encargado de la Recuperación Aumentada por Generación (RAG).
///
/// Gestiona la conversión de texto a vectores y la búsqueda de información
/// relevante en la base de datos de conocimiento local.
class RagService {
  /// Instancia única del servicio (Singleton).
  static final RagService instance = RagService._();
  RagService._();

  final _log = Logger('RagService');

  /// Motor de embeddings **seleccionado por plataforma** (`embedding/`):
  /// `GgufEmbedder` (llama.cpp) en escritorio/móvil, `WebEmbedder` (wllama)
  /// en web. Toda la generación de vectores pasa por esta interfaz.
  final Embedder _embedder = createEmbedder();

  /// Indica si el motor de embeddings semántico está cargado y listo.
  bool _onnxReady = false;

  // ─── Inicialización ─────────────────────────────────────────

  /// Llama a init() en AppState.init() después de DatabaseService.initialize().
  /// Carga el modelo de embeddings si ya está descargado (sin red).
  Future<void> init() async {
    try {
      await _embedder.init();
      _onnxReady = _embedder.isAvailable;
      _log.info(_onnxReady
          ? 'Embedder semántico listo. Dim=${_embedder.dimension}'
          : 'Embedder semántico no instalado; recuperación léxica BM25 (FTS5).');
    } catch (e, stackTrace) {
      _onnxReady = false; // Fallback automático a recuperación léxica BM25
      _log.warning(
          'Embedder semántico no disponible; BM25 (FTS5).', e, stackTrace);
    }
  }

  /// ¿Está activa la búsqueda por significado?
  bool get isOnnxActive => _onnxReady;

  /// ¿Está descargado el modelo de embeddings?
  Future<bool> isSemanticInstalled() => _embedder.isInstalled();

  /// Descarga y activa la búsqueda por significado; después re-indexa los
  /// documentos ya importados. `onProgress(fase, 0..1)`.
  Future<void> installSemantic(
      {void Function(String phase, double progress)? onProgress}) async {
    await _embedder.install(
        onProgress: (p) => onProgress?.call('Descargando modelo', p));
    _onnxReady = _embedder.isAvailable;
    await migrateEmbeddings(
        onProgress: (d, t) =>
            onProgress?.call('Indexando documentos', t == 0 ? 1 : d / t));
  }

  static const _indexMarker = 'embedding_index';

  // ─── Retrieve ───────────────────────────────────────────────

  /// Recupera los chunks más relevantes para una consulta.
  ///
  /// Implementa búsqueda híbrida:
  /// 1. Similitud semántica (embeddings e5).
  /// 2. Coincidencia de palabras clave (FTS5/BM25).
  /// Retorna una lista de [KnowledgeChunk] limitada por [topK].
  Future<List<KnowledgeChunk>> retrieve(
    String query, {
    int topK = 3,
    String? category,
  }) async {
    _log.info('[PIPE] retrieve query="$query" onnxReady=$_onnxReady '
        'topK=$topK category=$category');

    if (!_onnxReady) {
      // El método legacy de DB también debe ser actualizado para soportar categorías.
      // Por ahora, lo llamamos sin categoría.
      final r = await DatabaseService.instance
          .searchRelevantChunks(query, topK: topK, category: category);
      _log.info('[PIPE] retrieve (solo BM25 léxico, sin embeddings) -> '
          '${r.length} chunks: ${_shortIds(r)}');
      return r;
    }

    // Búsqueda Híbrida: Combinamos semántica y palabras clave
    // Si el embedding de la pregunta falla (visto en Firefox Android:
    // «wllama: embedding vacío»), la respuesta sigue solo con BM25 en vez de
    // abortar el envío del mensaje.
    var semanticResults = <KnowledgeChunk>[];
    try {
      semanticResults =
          await _retrieveOnnx(query, topK: topK * 2, category: category);
    } catch (e, st) {
      _log.warning(
          '[PIPE] búsqueda semántica fallida; se sigue solo con BM25', e, st);
    }
    final keywordResults = await DatabaseService.instance
        .searchRelevantChunks(query, topK: topK * 2, category: category);
    _log.info('[PIPE] retrieve hibrido: semantico=${semanticResults.length} '
        'keyword=${keywordResults.length}');

    // --- INICIO DE LA MEJORA: Reciprocal Rank Fusion (RRF) ---
    final Map<String, double> rrfScores = {};
    const k = 60; // Constante de suavizado, valor común en la literatura.

    // Procesar resultados semánticos
    for (int i = 0; i < semanticResults.length; i++) {
      final chunkId = semanticResults[i].id;
      final rank = i + 1;
      rrfScores[chunkId] = (rrfScores[chunkId] ?? 0.0) + 1.0 / (k + rank);
    }

    // Procesar resultados de palabras clave
    for (int i = 0; i < keywordResults.length; i++) {
      final chunkId = keywordResults[i].id;
      final rank = i + 1;
      rrfScores[chunkId] = (rrfScores[chunkId] ?? 0.0) + 1.0 / (k + rank);
    }

    // Ordenar los chunks por su puntuación RRF combinada
    final sortedIds = rrfScores.keys.toList()
      ..sort((a, b) => rrfScores[b]!.compareTo(rrfScores[a]!));

    // Mapear los IDs ordenados de vuelta a los objetos KnowledgeChunk
    final allChunks = {
      ...{for (var v in semanticResults) v.id: v},
      ...{for (var v in keywordResults) v.id: v}
    };
    final finalResults = sortedIds.map((id) => allChunks[id]!).toList();
    // --- FIN DE LA MEJORA ---

    final out = finalResults.take(topK).toList();
    _log.info(
        '[PIPE] retrieve final -> ${out.length} chunks: ${_shortIds(out)}');
    return out;
  }

  /// IDs cortos para trazas (`[PIPE]`).
  static String _shortIds(List<KnowledgeChunk> chunks) => chunks
      .map((c) => c.id.length >= 8 ? c.id.substring(0, 8) : c.id)
      .toList()
      .toString();

  /// Búsqueda semántica: coseno de la pregunta contra todos los fragmentos.
  ///
  /// Calcula la similitud de coseno contra todos los fragmentos en la BD.
  Future<List<KnowledgeChunk>> _retrieveOnnx(
    String query, {
    int topK = 3,
    String? category,
  }) async {
    final queryEmb = await _embedder.encode(query, query: true);
    // Todos los fragmentos: la rama semántica existe precisamente para
    // encontrar los que NO comparten palabras con la pregunta (sinónimos,
    // paráfrasis). Filtrarlos antes por FTS la anulaba. El coste es lineal
    // (384 multiplicaciones por fragmento): miles de fragmentos en
    // milisegundos.
    final chunks =
        await DatabaseService.instance.getAllChunks(category: category);
    final scored = chunks
        .where((c) => c.embedding.length == queryEmb.length)
        .map((c) => MapEntry(
            c, DatabaseService.cosineSimilarity(queryEmb, c.embedding)))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    for (final e in scored.take(3)) {
      _log.fine(
          '[PIPE] semántico id=${e.key.id.length >= 8 ? e.key.id.substring(0, 8) : e.key.id} '
          'score=${e.value.toStringAsFixed(3)}');
    }
    final results = scored
        .where((e) => e.value >= EmbeddingModel.minSimilarity)
        .take(topK)
        .map((e) => e.key)
        .toList();
    _log.info('[PIPE] semántico: ${results.length}/${chunks.length} '
        'superan ${EmbeddingModel.minSimilarity}');
    return results;
  }

  // ─── Encode público ──────────────────────────────────────────
  /// Genera embedding para un texto usando el motor activo.
  /// Usado por pdf_processor.dart al insertar nuevos chunks.
  Future<List<double>> encodeCode(String text, {required bool query}) async {
    if (!_onnxReady) return const [];
    return _embedder.encode(text, query: query);
  }

  Future<List<double>> encodeText(String text) async {
    if (_onnxReady) {
      return _embedder.encode(text);
    }
    // Sin modelo de embeddings no hay vector. Se almacena vacío: la recuperación
    // léxica (FTS5/BM25) ya cubre estos chunks, y `migrateEmbeddings` rellena el
    // vector 384-dim cuando el motor semántico se active. (Se elimina el antiguo
    // TF-IDF de vocabulario fijo, que devolvía ceros para términos no listados.)
    return const <double>[];
  }

  // ─── Migración ───────────────────────────────────────────────
  /// Re-indexa los fragmentos con el modelo de embeddings actual.
  /// Se llama al instalarlo y al arrancar (idempotente: solo re-indexa si
  /// los vectores son de otro modelo).
  ///
  /// Progreso: callback opcional con (processado, total).
  Future<void> migrateEmbeddings({
    void Function(int done, int total)? onProgress,
  }) async {
    if (!_onnxReady) {
      throw StateError('Búsqueda por significado no instalada.');
    }
    // Los vectores de MiniLM (ONNX) también tenían 384 dimensiones: la
    // dimensión no basta para saber con qué modelo se generaron.
    final indexed = await readCatalogFile(_indexMarker);
    final all = indexed != EmbeddingModel.sha256;

    final allChunks = await DatabaseService.instance.getAllChunks();
    final total = allChunks.length;
    for (int i = 0; i < total; i++) {
      final chunk = allChunks[i];
      if (all || chunk.embedding.length != _embedder.dimension) {
        final newEmb = await _embedder.encode(chunk.content);
        await DatabaseService.instance.updateChunkEmbedding(chunk.id, newEmb);
      }
      onProgress?.call(i + 1, total);
    }
    await writeCatalogFile(_indexMarker, EmbeddingModel.sha256);
    _log.info(
        'Re-indexados $total fragmentos con ${EmbeddingModel.displayName}');
  }

  /// Extrae los nombres de documentos fuente de los chunks recuperados.
  List<String> getSources(List<KnowledgeChunk> chunks) {
    return chunks.map((c) => c.documentName).toSet().toList();
  }

  /// Etiqueta descriptiva del motor de búsqueda activo para la UI.
  String get engineLabel =>
      _onnxReady ? 'Búsqueda por significado' : 'Búsqueda por palabras clave';
}
