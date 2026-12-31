// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:drift/drift.dart';
import 'package:logging/logging.dart';
import 'database.dart';
import 'tables.dart';
import 'fts_query.dart';

part 'daos.g.dart';

@DriftAccessor(tables: [Conversations, Messages])
class ConversationsDao extends DatabaseAccessor<AppDatabase>
    with _$ConversationsDaoMixin {
  ConversationsDao(super.db);

  Future<List<ConversationEntry>> getAllConversations() =>
      (select(conversations)
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)
            ]))
          .get();

  Future<void> insertConversation(ConversationEntry entry) =>
      into(conversations).insert(entry);

  Future<void> updateConversation(ConversationsCompanion entry) =>
      (update(conversations)..where((t) => t.id.equals(entry.id.value)))
          .write(entry);

  Future<void> deleteConversation(String id) async {
    await (delete(messages)..where((t) => t.conversationId.equals(id))).go();
    await (delete(conversations)..where((t) => t.id.equals(id))).go();
  }

  Future<List<MessageEntry>> getMessagesForConversation(
          String conversationId) =>
      (select(messages)
            ..where((t) => t.conversationId.equals(conversationId))
            ..orderBy([(t) => OrderingTerm(expression: t.timestamp)]))
          .get();

  /// Cuándo preguntó algo la persona, desde [desde].
  Future<List<DateTime>> momentosDePreguntas(DateTime desde) => (selectOnly(messages)
        ..addColumns([messages.timestamp])
        ..where(messages.role.equals('user') & messages.timestamp.isBiggerOrEqualValue(desde)))
      .map((f) => f.read(messages.timestamp)!)
      .get();

  Future<void> insertMessage(MessageEntry entry) =>
      into(messages).insert(entry, mode: InsertMode.replace);
}

@DriftAccessor(tables: [Documents, KnowledgeChunks])
class KnowledgeDao extends DatabaseAccessor<AppDatabase>
    with _$KnowledgeDaoMixin {
  KnowledgeDao(super.db);

  static final _log = Logger('KnowledgeDao');

  Future<List<DocumentEntry>> getAllDocuments() => (select(documents)
        ..orderBy([
          (t) => OrderingTerm(expression: t.addedAt, mode: OrderingMode.desc)
        ]))
      .get();
  Future<void> insertDocument(DocumentEntry entry) =>
      into(documents).insert(entry);
  Future<List<KnowledgeChunkEntry>> getAllChunks() =>
      select(knowledgeChunks).get();

  /// Solo lo que necesita el índice por significado: sin los textos, que con
  /// miles de fragmentos ocupan mucho más.
  Future<List<(String, String, Uint8List)>> vectores() =>
      (selectOnly(knowledgeChunks)
            ..addColumns([
              knowledgeChunks.id,
              knowledgeChunks.documentId,
              knowledgeChunks.vector
            ])
            ..where(knowledgeChunks.vector.isNotNull()))
          .map((f) => (
                f.read(knowledgeChunks.id)!,
                f.read(knowledgeChunks.documentId)!,
                f.read(knowledgeChunks.vector)!
              ))
          .get();

  /// Realiza una búsqueda de texto completo usando el índice FTS5.
  /// Retorna los IDs (UUID) de los chunks más relevantes, ordenados por rank.
  ///
  /// La tabla FTS indexa por el `rowid` ENTERO de knowledge_chunks, por lo que
  /// se hace un JOIN para recuperar el `id` textual que consume el resto de la app.
  Future<List<String>> searchFts(String query,
      {Set<String>? documentos, int limite = 200}) async {
    // Construimos una consulta FTS5 segura: cada término se entrecomilla como
    // frase (ver `buildFtsMatchQuery`) para que la puntuación y los operadores
    // de FTS5 no rompan la sintaxis del MATCH.
    final formattedQuery = buildFtsMatchQuery(query);
    if (formattedQuery.isEmpty || (documentos?.isEmpty ?? false)) return [];

    try {
      final result = await customSelect(
        'SELECT kc.id AS id '
        'FROM knowledge_chunks_fts '
        'JOIN knowledge_chunks kc ON kc.rowid = knowledge_chunks_fts.rowid '
        'WHERE knowledge_chunks_fts MATCH ? '
        '${documentos == null ? '' : 'AND kc.document_id IN (${List.filled(documentos.length, '?').join(',')}) '}'
        'ORDER BY knowledge_chunks_fts.rank LIMIT $limite',
        variables: [
          Variable.withString(formattedQuery),
          for (final d in documentos ?? const <String>{}) Variable.withString(d)
        ],
        readsFrom: {knowledgeChunks},
      ).get();
      return result.map((row) => row.read<String>('id')).toList();
    } on Exception catch (e, stackTrace) {
      // Defensa en profundidad: ante cualquier fallo de FTS5, degradamos a
      // "sin candidatos" en lugar de romper la recuperación RAG (que dejaba la
      // consulta del usuario sin respuesta ni aviso).
      _log.warning(
          'Búsqueda FTS5 falló; se devuelve lista vacía.', e, stackTrace);
      return [];
    }
  }
}

@DriftAccessor(tables: [AuditLogs])
class AuditDao extends DatabaseAccessor<AppDatabase> with _$AuditDaoMixin {
  AuditDao(super.db);
  Future<void> insertAuditLog(AuditLogEntry entry) =>
      into(auditLogs).insert(entry, mode: InsertMode.replace);
}
