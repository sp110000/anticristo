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
import '../models/cuaderno.dart';
import '../models/message.dart';
import '../models/knowledge_chunk.dart';
import 'boveda/boveda.dart';
import 'database/cifrado.dart';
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
  bool _lista = false;
  bool get lista => _lista;

  /// Abre la base de datos. Llamarla varias veces es seguro: devuelve siempre la
  /// misma inicialización.
  ///
  /// La base arranca **vacía**: antes se sembraba aquí una guía médica de 15
  /// fragmentos, de modo que una instalación nueva ya tenía contexto RAG. Para
  /// LILI eso es incorrecto: sin documentos importados el modelo debe
  /// responder en modo conversacional, y el contexto sale solo de los ficheros
  /// que aporte el usuario.
  /// [base] solo la dan las pruebas (base en memoria).
  Future<void> initialize({drift.AppDatabase? base}) =>
      _initialization ??= _initializeOnce(base);

  Future<void> _initializeOnce(drift.AppDatabase? base) async {
    await Boveda.instance.abre();
    _db = base ?? drift.AppDatabase();
    // Fuerza la apertura de la base y la ejecución de las migraciones.
    await _db.initialize();
    await cifraPendiente();
    _lista = true;
  }

  /// Cifra lo que aún esté en claro. Que falle no impide usar la app: se lee igual y
  /// se vuelve a intentar la próxima vez.
  Future<void> cifraPendiente() async {
    try {
      final n = await cifraLoQueHaya(_db);
      if (n > 0) _log.info('Conversaciones cifradas: $n filas');
    } catch (e, s) {
      _log.warning('No se han podido cifrar las conversaciones anteriores', e, s);
    }
  }

  // Mantiene la instancia de la DB de Drift para tests si es necesario.
  drift.AppDatabase get db => _db;


  // ─── Conversations ─────────────────────────────────────
  Future<List<Conversation>> getConversations() async {
    final entries = await _db.conversationsDao.getAllConversations();
    return entries.map(Conversation.fromDriftEntry).toList();
  }

  Future<Conversation> createConversation(String title,
      {String? cuadernoId}) async {
    const uuid = Uuid();
    final entry = drift.ConversationEntry(
      id: uuid.v4(),
      title: title,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      messageCount: 0,
      cuadernoId: cuadernoId,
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

  /// Cambia las fuentes de una conversación (`null` = todas).
  Future<void> setConversationCuaderno(String id, String? cuaderno) =>
      _db.conversationsDao.updateConversation(drift.ConversationsCompanion(
          id: Value(id), cuadernoId: Value(cuaderno)));

  /// Borra la conversación, sus mensajes y su registro de respuestas, que guarda
  /// una copia de lo hablado. También lo que dejaron ahí los chats borrados antes.
  Future<void> deleteConversation(String id) => _db.transaction(() async {
        final otros = _db.selectOnly(_db.messages)
          ..addColumns([_db.messages.id])
          ..where(_db.messages.conversationId.equals(id).not());
        await (_db.delete(_db.auditLogs)
              ..where((t) => t.messageId.isNotInQuery(otros)))
            .go();
        await _db.conversationsDao.deleteConversation(id);
      });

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
      //    En web también se retira la copia del PDF de OPFS.
      if (!path.startsWith('internal://')) {
        await deleteFileIfExists(path);
      }

      // 3. Eliminar de la base de datos (los chunks primero por la clave foránea)
      await (_db.delete(_db.knowledgeChunks)
            ..where((t) => t.documentId.equals(id)))
          .go();
      await (_db.delete(_db.cuadernoDocumentos)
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
  /// Preguntas de cada día (hora de este equipo) en el último año.
  Future<Map<DateTime, int>> preguntasPorDia() async {
    final hoy = DateTime.now();
    final dias = <DateTime, int>{};
    for (final m in await _db.conversationsDao
        .momentosDePreguntas(DateTime(hoy.year - 1, hoy.month, hoy.day - 7))) {
      final d = m.toLocal();
      dias.update(DateTime(d.year, d.month, d.day), (n) => n + 1, ifAbsent: () => 1);
    }
    return dias;
  }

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

    final numeros = {for (final (i, id) in ids.indexed) id: i + 1};
    final byId = {
      for (final r in rows)
        r.id: SourceCitation(
          chunkId: r.id,
          documentId: r.documentId,
          documentName: r.documentName,
          content: r.content,
          ubicacion: SourceCitation.ubicacionDe(_metadatos(r.metadata)),
          numero: numeros[r.id],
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
  /// Con [documentos], busca solo en ellos.
  Future<List<KnowledgeChunk>> searchRelevantChunks(String query,
      {int topK = 3, Set<String>? documentos}) async {
    final ids = await _db.knowledgeDao
        .searchFts(query, documentos: documentos, limite: topK * 5);
    if (ids.isEmpty) return [];

    // Umbral de relevancia: BM25 ordena pero no descarta. Un fragmento que solo
    // comparte una palabra suelta con una pregunta larga no es contexto útil
    // (y hacía que el PDF se citase en preguntas ajenas a él). El nombre del
    // documento y los títulos cuentan como parte del fragmento.
    final terms = informativeTerms(query);
    final need = minTermHits(terms.length);
    final result = (await getChunks(ids))
        .where(
            (c) => countTermHits('${c.contexto}\n${c.content}', terms) >= need)
        .take(topK)
        .toList();
    _log.info('[PIPE] BM25: ${ids.length} candidatos -> ${result.length}');
    return result;
  }

  /// Fragmentos por id, en el orden de [ids]. Los que ya no existen se omiten.
  Future<List<KnowledgeChunk>> getChunks(List<String> ids) async {
    if (ids.isEmpty) return [];
    final r = await (_db.select(_db.knowledgeChunks)
          ..where((t) => t.id.isIn(ids)))
        .get();
    return orderByIds(
        r.map(KnowledgeChunk.fromDriftEntry).toList(), ids, (c) => c.id);
  }

  /// Todos los fragmentos de un documento, en orden de lectura.
  Future<List<KnowledgeChunk>> getDocumentChunks(String documentId) async {
    final r = await (_db.select(_db.knowledgeChunks)
          ..where((t) => t.documentId.equals(documentId))
          ..orderBy([(t) => OrderingTerm(expression: t.chunkIndex)]))
        .get();
    return r.map(KnowledgeChunk.fromDriftEntry).toList();
  }

  /// Letras de cada documento (para saber si cabe entero).
  Future<Map<String, int>> letrasPorDocumento() async {
    final r = await _db
        .customSelect('SELECT document_id AS d, SUM(LENGTH(content)) AS n '
            'FROM knowledge_chunks GROUP BY document_id')
        .get();
    return {for (final f in r) f.read<String>('d'): f.read<int>('n')};
  }

  // ─── Cuadernos ─────────────────────────────────────────
  Future<List<Cuaderno>> getCuadernos() async {
    final cs = await (_db.select(_db.cuadernos)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.actualizado, mode: OrderingMode.desc)
          ]))
        .get();
    final fs = await _db.select(_db.cuadernoDocumentos).get();
    return [
      for (final c in cs)
        Cuaderno(c.id, c.nombre, {
          for (final f in fs)
            if (f.cuadernoId == c.id) f.documentId: f.activa
        })
    ];
  }

  Future<String> crearCuaderno(String nombre) async {
    final id = const Uuid().v4();
    final ahora = DateTime.now();
    await _db.into(_db.cuadernos).insert(drift.CuadernoEntry(
        id: id, nombre: nombre, creado: ahora, actualizado: ahora));
    return id;
  }

  Future<void> renombrarCuaderno(String id, String nombre) =>
      (_db.update(_db.cuadernos)..where((t) => t.id.equals(id))).write(
          drift.CuadernosCompanion(
              nombre: Value(nombre), actualizado: Value(DateTime.now())));

  /// Borra el cuaderno; sus documentos y conversaciones se conservan.
  Future<void> borrarCuaderno(String id) => _db.transaction(() async {
        await (_db.delete(_db.cuadernoDocumentos)
              ..where((t) => t.cuadernoId.equals(id)))
            .go();
        await (_db.update(_db.conversations)
              ..where((t) => t.cuadernoId.equals(id)))
            .write(const drift.ConversationsCompanion(cuadernoId: Value(null)));
        await (_db.delete(_db.cuadernos)..where((t) => t.id.equals(id))).go();
      });

  /// Pone [documento] en el cuaderno (consultándose o no) o, con `null`, lo
  /// quita de él.
  Future<void> ponerFuente(
      String cuaderno, String documento, bool? activa) async {
    if (activa == null) {
      await (_db.delete(_db.cuadernoDocumentos)
            ..where((t) =>
                t.cuadernoId.equals(cuaderno) & t.documentId.equals(documento)))
          .go();
    } else {
      await _db.into(_db.cuadernoDocumentos).insertOnConflictUpdate(
          drift.CuadernoDocumentoEntry(
              cuadernoId: cuaderno, documentId: documento, activa: activa));
    }
    await (_db.update(_db.cuadernos)..where((t) => t.id.equals(cuaderno)))
        .write(drift.CuadernosCompanion(actualizado: Value(DateTime.now())));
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
  Future<List<KnowledgeChunk>> getAllChunks() async {
    final entries = await _db.knowledgeDao.getAllChunks();
    return entries.map(KnowledgeChunk.fromDriftEntry).toList();
  }

  /// Id, documento y vector de los fragmentos que ya lo tienen.
  Future<List<(String, String, Uint8List)>> vectores() =>
      _db.knowledgeDao.vectores();

  /// Actualiza el embedding de un chunk específico
  Future<void> updateChunkEmbedding(
      String chunkId, List<double> embedding) async {
    await (_db.update(_db.knowledgeChunks)..where((t) => t.id.equals(chunkId)))
        .write(drift.KnowledgeChunksCompanion(
            vector: Value(bytesDeVector(embedding))));
  }
}
