// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/database_service.dart
import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:logging/logging.dart';
import 'package:drift/drift.dart';

import 'database_exports.dart' as drift;
import '../models/conversation.dart';
import '../models/message.dart';
import '../models/knowledge_chunk.dart';
import 'platform/file_ops.dart';
import 'vector_math.dart';
import 'ranking_util.dart';
import 'citation_util.dart';
import 'database/fts_query.dart';
import '../models/source_citation.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._();
  DatabaseService._();

  final _log = Logger('DatabaseService');

  late final drift.AppDatabase _db;

  /// Inicialización en curso o terminada. Hace [initialize] **idempotente**.
  ///
  /// Sin esto, una segunda llamada construía un `AppDatabase` **nuevo sobre el
  /// mismo fichero** antes de fallar al reasignar el `late final`. Drift avisa
  /// de ello por un motivo serio: dos instancias sobre el mismo ejecutor
  /// producen condiciones de carrera que pueden **corromper la base de datos**,
  /// que contiene las conversaciones y los documentos del usuario. Además, la
  /// reasignación lanzaba `LateInitializationError` dentro del `FutureProvider`
  /// de `main.dart`, dejando la app sin arrancar.
  Future<void>? _initialization;

  /// Abre la base de datos. Llamarla varias veces es seguro: devuelve siempre la
  /// misma inicialización.
  ///
  /// La base arranca **vacía**: antes se sembraba aquí una guía médica de 15
  /// fragmentos, de modo que una instalación nueva ya tenía contexto RAG. Para
  /// Vierordt eso es incorrecto: sin documentos importados el modelo debe
  /// responder en modo conversacional, y el contexto sale solo de los ficheros
  /// que aporte el usuario.
  /// [base] solo la dan las pruebas (base en memoria).
  Future<void> initialize({drift.AppDatabase? base}) =>
      _initialization ??= _initializeOnce(base);

  Future<void> _initializeOnce(drift.AppDatabase? base) async {
    _db = base ?? drift.AppDatabase();
    // Fuerza la apertura de la base y la ejecución de las migraciones.
    await _db.initialize();
  }

  // Mantiene la instancia de la DB de Drift para tests si es necesario.
  drift.AppDatabase get db => _db;

  /// Similitud de coseno para la rama semántica (embeddings ONNX).
  /// Delega en `VectorMath` (Dart puro).
  static double cosineSimilarity(List<double> a, List<double> b) =>
      VectorMath.cosineSimilarity(a, b);

  // ─── Conversations ─────────────────────────────────────
  Future<List<Conversation>> getConversations() async {
    final entries = await _db.conversationsDao.getAllConversations();
    return entries.map(Conversation.fromDriftEntry).toList();
  }

  Future<Conversation> createConversation(String title) async {
    const uuid = Uuid();
    final entry = drift.ConversationEntry(
      id: uuid.v4(),
      title: title,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      messageCount: 0, // Argumento requerido que faltaba
    );
    await _db.conversationsDao.insertConversation(entry);
    return Conversation.fromDriftEntry(entry);
  }

  Future<void> updateConversationTitle(String id, String title) async {
    await _db.conversationsDao.updateConversation(
      drift.ConversationsCompanion(
        id: Value(id),
        title: Value(title),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deleteConversation(String id) async {
    await _db.conversationsDao.deleteConversation(id);
  }

  /// Elimina un documento y todos sus fragmentos asociados de la base de datos.
  Future<void> deleteDocument(String id) async {
    try {
      // 1. Obtener la ruta del archivo antes de borrar los registros
      final doc = await (_db.select(_db.documents)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      // Si el documento no existe, no hay nada que hacer.
      if (doc == null) return;

      final path = doc.path;

      // 2. Eliminar el archivo físico si no es un recurso semilla (internal://).
      //    En web es un no-op (no hay ficheros en disco); ver platform/file_ops.
      if (!path.startsWith('internal://')) {
        await deleteFileIfExists(path);
      }

      // 3. Eliminar de la base de datos (los chunks primero por la clave foránea)
      await (_db.delete(_db.knowledgeChunks)
            ..where((t) => t.documentId.equals(id)))
          .go();
      await (_db.delete(_db.documents)..where((t) => t.id.equals(id))).go();
    } catch (e, stackTrace) {
      _log.severe('Error al eliminar documento', e, stackTrace);
      rethrow;
    }
  }

  // ─── Messages ──────────────────────────────────────────
  Future<List<ChatMessage>> getMessages(String conversationId) async {
    final entries =
        await _db.conversationsDao.getMessagesForConversation(conversationId);
    return entries.map(ChatMessage.fromDriftEntry).toList();
  }

  /// Guarda un mensaje y devuelve el número real de mensajes de la conversación
  /// (fuente única para mantener sincronizado el contador en memoria).
  Future<int> saveMessage(ChatMessage msg) async {
    await _db.conversationsDao.insertMessage(msg.toDriftEntry());

    // Actualizar contador y fecha de la conversación
    final countExp = _db.messages.id
        .count(filter: _db.messages.conversationId.equals(msg.conversationId));
    final count = await (_db.selectOnly(_db.messages)..addColumns([countExp]))
            .map((row) => row.read(countExp))
            .getSingle() ??
        0;

    await _db.conversationsDao.updateConversation(drift.ConversationsCompanion(
      id: Value(msg.conversationId),
      updatedAt: Value(DateTime.now()),
      messageCount: Value(count),
    ));
    return count;
  }

  /// Recupera las citas (documento + fragmento + id de chunk) que respaldan una
  /// respuesta del asistente.
  ///
  /// **Reutiliza** los IDs de chunk ya guardados en la traza
  /// (`AuditLogs.ragChunksIds`) y resuelve el contenido vivo desde
  /// `knowledge_chunks`; no se duplica ningún dato. Si un fragmento ya no existe
  /// (documento borrado) se omite. Devuelve `[]` si no hay traza todavía
  /// (p. ej. respuesta aún en streaming) o si el mensaje no usó RAG.
  Future<List<SourceCitation>> getMessageCitations(String messageId) async {
    // 1. Localizar la traza más reciente del mensaje.
    final audit = await (_db.select(_db.auditLogs)
          ..where((t) => t.messageId.equals(messageId))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(1))
        .getSingleOrNull();

    final ids = parseCitedChunkIds(audit?.ragChunksIds);
    if (ids.isEmpty) return [];

    // 2. Cargar solo los fragmentos aún presentes.
    final rows = await (_db.select(_db.knowledgeChunks)
          ..where((t) => t.id.isIn(ids)))
        .get();

    final byId = {
      for (final r in rows)
        r.id: SourceCitation(
          chunkId: r.id,
          documentName: r.documentName,
          content: r.content,
          ubicacion: SourceCitation.ubicacionDe(_metadatos(r.metadata)),
        )
    };

    // 3. Devolver en el orden original (relevancia del RAG).
    return orderCitations(audit?.ragChunksIds, byId);
  }

  static Map<String, dynamic>? _metadatos(String? json) {
    if (json == null) return null;
    try {
      return jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Guarda la traza de una generación (pregunta, respuesta, modelo y fragmentos
  /// citados). Es la fuente de [getMessageCitations].
  Future<void> saveAuditLog(Map<String, dynamic> log) async {
    await _db.auditDao.insertAuditLog(drift.AuditLogEntry(
      id: log['id'],
      messageId: log['message_id'],
      userQuery: log['user_query'],
      aiResponse: log['ai_response'],
      modelUsed: log['model_used'],
      ragChunksIds: log['rag_chunks_ids'],
      timestamp: DateTime.parse(log['timestamp']),
    ));
  }

  // ─── Knowledge / RAG ───────────────────────────────────
  /// Recuperación **léxica por BM25** (FTS5). Funciona con cualquier término que
  /// aparezca en los documentos importados —sin vocabulario codificado— porque
  /// BM25 pondera cada palabra por su rareza en el corpus (IDF).
  ///
  /// `searchFts` devuelve los IDs ya ordenados por `rank` (BM25); aquí se cargan
  /// los chunks y se **preserva ese orden** (SQL `IN` no lo garantiza),
  /// limitando a [topK].
  ///
  /// NOTA: [category] ya **no filtra** la recuperación y se conserva solo por
  /// compatibilidad de firma. Filtrar por una categoría inferida descartaba el
  /// fragmento correcto cuando esa categoría no coincidía con la adivinada para
  /// la pregunta. La relevancia la decide el ranking (BM25 + reranking
  /// semántico), no la categoría. El clasificador que la producía se retiró
  /// junto con el dominio clínico.
  Future<List<KnowledgeChunk>> searchRelevantChunks(String query,
      {int topK = 3, String? category}) async {
    final rankedIds = await _db.knowledgeDao.searchFts(query);
    _log.info(
        '[PIPE] searchRelevantChunks: BM25 candidatos=${rankedIds.length}');
    if (rankedIds.isEmpty) return [];

    final topIds = rankedIds.take(topK * 5).toList();
    final entries = await (_db.select(_db.knowledgeChunks)
          ..where((t) => t.id.isIn(topIds)))
        .get();
    final chunks = entries.map(KnowledgeChunk.fromDriftEntry).toList();

    // Umbral de relevancia: BM25 ordena pero no descarta. Un fragmento que solo
    // comparte una palabra suelta con una pregunta larga no es contexto útil
    // (y hacía que el PDF se citase en preguntas ajenas a él).
    final terms = informativeTerms(query);
    final need = minTermHits(terms.length);

    // Reordenar por el ranking BM25 de FTS5, filtrar y limitar a topK.
    final result = orderByIds(chunks, topIds, (c) => c.id)
        .where((c) => countTermHits(c.content, terms) >= need)
        .take(topK)
        .toList();
    _log.info(
        '[PIPE] searchRelevantChunks -> ${result.length} chunk(s) por BM25');
    return result;
  }

  /// OPTIMIZACIÓN PARA ONNX: Usa FTS5 para obtener una lista de chunks candidatos.
  ///
  /// Este método actúa como un primer filtro rápido y eficiente. En lugar de
  /// cargar todos los chunks de la base de datos en memoria, solo recupera
  /// aquellos que tienen una alta probabilidad de ser relevantes según la
  /// búsqueda de texto completo. El `RagService` luego puede realizar el
  /// re-ranking semántico (cosine similarity) en esta lista mucho más pequeña.
  Future<List<KnowledgeChunk>> searchCandidateChunksFTS(String query,
      {int limit = 25, String? category}) async {
    // NOTA: searchFts no soporta 'limit'. El filtrado se hace en Dart.
    var candidateIds = await _db.knowledgeDao.searchFts(query);
    _log.info('[PIPE] searchCandidateChunksFTS: FTS candidatos='
        '${candidateIds.length}');
    candidateIds = candidateIds.take(limit).toList();
    if (candidateIds.isEmpty) return [];

    // Sin filtro de categoría: la relevancia la decide el reranking semántico
    // (ver nota en searchRelevantChunks).
    final entries = await (_db.select(_db.knowledgeChunks)
          ..where((t) => t.id.isIn(candidateIds)))
        .get();
    return entries.map(KnowledgeChunk.fromDriftEntry).toList();
  }

  Future<List<KnowledgeDocument>> getDocuments() async {
    final entries = await _db.knowledgeDao.getAllDocuments();
    return entries.map(KnowledgeDocument.fromDriftEntry).toList();
  }

  /// Crea un nuevo registro de documento en la base de datos (v1.3).
  Future<KnowledgeDocument> createDocument(String name,
      {String path = '', int sizeKb = 0}) async {
    final id = const Uuid().v4();
    final now = DateTime.now();
    final entry = drift.DocumentEntry(
      id: id,
      name: name,
      path: path,
      chunkCount: 0,
      addedAt: now,
      sizeKb: sizeKb,
    );
    await _db.knowledgeDao.insertDocument(entry);
    return KnowledgeDocument.fromDriftEntry(entry);
  }

  /// Guarda un fragmento de conocimiento individualmente (v1.3).
  /// Esto permite al AppState generar embeddings uno a uno con ONNX.
  Future<void> saveChunk(KnowledgeChunk chunk) async {
    await _db.into(_db.knowledgeChunks).insert(chunk.toDriftCompanion());

    // Actualizamos el contador de fragmentos en la tabla de documentos
    final countExp = _db.knowledgeChunks.id
        .count(filter: _db.knowledgeChunks.documentId.equals(chunk.documentId));
    final count = await (_db.selectOnly(_db.knowledgeChunks)
              ..addColumns([countExp]))
            .map((row) => row.read(countExp))
            .getSingle() ??
        0;

    await (_db.update(_db.documents)
          ..where((t) => t.id.equals(chunk.documentId)))
        .write(drift.DocumentsCompanion(
      chunkCount: Value(count),
    ));
  }

  // ── NUEVOS MÉTODOS PARA ONNX ──────────────────────────────

  /// Obtiene todos los chunks de conocimiento (útil para re-embedding)
  Future<List<KnowledgeChunk>> getAllChunks({String? category}) async {
    final entries = await _db.knowledgeDao.getAllChunks(category: category);
    return entries.map(KnowledgeChunk.fromDriftEntry).toList();
  }

  /// Actualiza el embedding de un chunk específico
  Future<void> updateChunkEmbedding(
      String chunkId, List<double> embedding) async {
    await (_db.update(_db.knowledgeChunks)..where((t) => t.id.equals(chunkId)))
        .write(drift.KnowledgeChunksCompanion(
            embedding: Value(jsonEncode(embedding))));
  }
}
