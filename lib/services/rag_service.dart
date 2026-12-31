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
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:logging/logging.dart';
import '../services/database_service.dart';
import 'embedding/embedder.dart';
import 'embedding/embedder_factory.dart';
import 'embedding/embedding_model.dart';
import 'catalog/catalog_persistence.dart';
import 'documentos/indice_vectores.dart';
import 'vector_math.dart';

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
  Embedder _embedder = createEmbedder(EmbeddingModel.e5);

  /// Modelo de búsqueda por significado elegido.
  EmbeddingModel get modeloEmbeddings => _embedder.modelo;

  /// Solo para las pruebas: usa otro motor de embeddings.
  @visibleForTesting
  void usarEmbedder(Embedder e) {
    _embedder = e;
    _onnxReady = e.isAvailable;
    _indice = null;
  }

  /// Indica si el motor de embeddings semántico está cargado y listo.
  bool _onnxReady = false;

  // ─── Inicialización ─────────────────────────────────────────

  /// Llama a init() en AppState.init() después de DatabaseService.initialize().
  /// Carga el modelo de embeddings si ya está descargado (sin red).
  Future<void> init() async {
    try {
      final elegido = await readCatalogFile(_kModelo);
      if (elegido == EmbeddingModel.gemma.name) {
        final e = createEmbedder(EmbeddingModel.gemma);
        if (await e.isInstalled()) _embedder = e;
      }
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

  /// Descarga y activa la búsqueda por significado con [modelo]; después
  /// re-indexa los documentos ya importados. `onProgress(fase, 0..1)`. Mientras
  /// se descarga (y si falla) sigue el que hubiera.
  Future<void> installSemantic(
      {EmbeddingModel? modelo,
      void Function(String phase, double progress)? onProgress}) async {
    final antes = _embedder;
    final nuevo = modelo == null || modelo == antes.modelo
        ? antes
        : createEmbedder(modelo);
    await nuevo.install(
        onProgress: (p) => onProgress?.call('Descargando modelo', p));
    _embedder = nuevo;
    _onnxReady = nuevo.isAvailable;
    if (!identical(nuevo, antes)) {
      olvidarIndice();
      antes.dispose();
    }
    await writeCatalogFile(_kModelo, nuevo.modelo.name);
    await migrateEmbeddings(
        onProgress: (d, t) =>
            onProgress?.call('Indexando documentos', t == 0 ? 1 : d / t));
  }

  static const _kModelo = 'embedding_model';
  static const _indexMarker = 'embedding_index';

  /// Cambia si cambia lo que se le da al modelo de embeddings: obliga a
  /// recalcular los vectores. `c2`: con el documento y los títulos delante.
  String get _formato => '${_embedder.modelo.sha256}:c2';

  IndiceVectores? _indice;

  /// Hay que llamarlo al añadir o quitar fragmentos.
  void olvidarIndice([String? documento]) {
    if (documento == null) {
      _indice = null;
    } else {
      _indice?.quitarDocumento(documento);
    }
  }

  Future<IndiceVectores> _cargarIndice() async {
    final ya = _indice;
    if (ya != null) return ya;
    final nuevo = IndiceVectores(_embedder.dimension);
    for (final (id, documento, v) in await DatabaseService.instance.vectores()) {
      nuevo.poner(id, documento, vectorDeBytes(v));
    }
    return _indice = nuevo;
  }

  // ─── Retrieve ───────────────────────────────────────────────

  /// Los [topK] fragmentos más útiles para [query], en orden de relevancia.
  ///
  /// Une dos búsquedas: por palabras (FTS5/BM25) y, si el modelo está
  /// instalado, por significado (embeddings). Con [documentos], solo en ellos.
  Future<List<KnowledgeChunk>> retrieve(
    String query, {
    int topK = 3,
    Set<String>? documentos,
  }) async {
    final palabras = await DatabaseService.instance
        .searchRelevantChunks(query, topK: _candidatos, documentos: documentos);
    // Si el embedding de la pregunta falla (visto en Firefox Android:
    // «wllama: embedding vacío»), la respuesta sigue solo con BM25 en vez de
    // abortar el envío del mensaje.
    var significado = const <String>[];
    if (_onnxReady) {
      try {
        significado = await _porSignificado(query, documentos);
      } catch (e, st) {
        _log.warning(
            '[PIPE] búsqueda semántica fallida; se sigue con BM25', e, st);
      }
    }
    final ids = fusionar([
      [for (final c in palabras) c.id],
      significado,
    ]);
    final out =
        await DatabaseService.instance.getChunks(ids.take(topK).toList());
    _log.info('[PIPE] retrieve palabras=${palabras.length} '
        'significado=${significado.length} -> ${out.length}: ${_shortIds(out)}');
    return out;
  }

  /// Candidatos que aporta cada búsqueda antes de unirlas.
  static const _candidatos = 20;

  /// IDs cortos para trazas (`[PIPE]`).
  static String _shortIds(List<KnowledgeChunk> chunks) => chunks
      .map((c) => c.id.length >= 8 ? c.id.substring(0, 8) : c.id)
      .toList()
      .toString();

  /// Compara la pregunta con TODOS los fragmentos: esta rama existe para
  /// encontrar los que no comparten palabras con ella.
  Future<List<String>> _porSignificado(
      String query, Set<String>? documentos) async {
    final q = await _embedder.encode(query, query: true);
    final r =
        (await _cargarIndice()).buscar(q, _candidatos, documentos: documentos);
    return [
      for (final (id, s) in r)
        if (s >= _embedder.modelo.minSimilarity) id
    ];
  }

  // ─── Encode público ──────────────────────────────────────────
  Future<List<double>> encodeCode(String text, {required bool query}) async {
    if (!_onnxReady) return const [];
    return _embedder.encode(text, query: query);
  }

  /// Vector de un fragmento que se va a guardar; vacío sin modelo (la búsqueda
  /// por palabras ya lo cubre y `migrateEmbeddings` lo rellena al instalarlo).
  Future<List<double>> encodeChunk(KnowledgeChunk c) async =>
      _onnxReady ? await _embedder.encode(_paraVector(c)) : const [];

  static String _paraVector(KnowledgeChunk c) => '${c.contexto}\n${c.content}';

  // ─── Migración ───────────────────────────────────────────────
  /// Re-indexa los fragmentos con el modelo de embeddings actual.
  /// Se llama al instalarlo y al arrancar (idempotente: solo re-indexa si
  /// los vectores son de otro modelo o de otro formato).
  ///
  /// Progreso: callback opcional con (processado, total).
  Future<void> migrateEmbeddings({
    void Function(int done, int total)? onProgress,
  }) async {
    if (!_onnxReady) {
      throw StateError('Búsqueda por significado no instalada.');
    }
    final all = await readCatalogFile(_indexMarker) != _formato;
    final allChunks = await DatabaseService.instance.getAllChunks();
    final total = allChunks.length;
    for (int i = 0; i < total; i++) {
      final chunk = allChunks[i];
      if (all || chunk.embedding.length != _embedder.dimension) {
        await DatabaseService.instance
            .updateChunkEmbedding(chunk.id, await encodeChunk(chunk));
      }
      onProgress?.call(i + 1, total);
    }
    await writeCatalogFile(_indexMarker, _formato);
    olvidarIndice();
    _log.info(
        'Re-indexados $total fragmentos con ${_embedder.modelo.displayName}');
  }

  /// Extrae los nombres de documentos fuente de los chunks recuperados.
  List<String> getSources(List<KnowledgeChunk> chunks) {
    return chunks.map((c) => c.documentName).toSet().toList();
  }

  /// Etiqueta descriptiva del motor de búsqueda activo para la UI.
  String get engineLabel =>
      _onnxReady ? 'Búsqueda por significado' : 'Búsqueda por palabras clave';
}
