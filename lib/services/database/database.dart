// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:drift/drift.dart';

import 'connection/connection.dart';
import 'tables.dart';
import 'daos.dart';

// Esto genera el archivo 'database.g.dart'. Debes ejecutar:
// flutter pub run build_runner build
part 'database.g.dart';

@DriftDatabase(
    tables: [Conversations, Messages, Documents, KnowledgeChunks, AuditLogs],
    daos: [ConversationsDao, KnowledgeDao, AuditDao])
class AppDatabase extends _$AppDatabase {
  /// [conexion] solo la dan las pruebas (base en memoria).
  AppDatabase([QueryExecutor? conexion]) : super(conexion ?? openConnection());

  /// Se asegura de que la base de datos esté abierta y las migraciones se hayan ejecutado.
  Future<void> initialize() async {
    // Esta llamada fuerza la apertura de la base de datos y la ejecución de `onCreate`.
    await customSelect('SELECT 1').get();
  }

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createKnowledgeFts();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // v1 -> v2: reparación del índice FTS5.
            // La v1 insertaba el UUID (texto) de knowledge_chunks en el rowid
            // (entero) de la tabla FTS, lo que provoca "datatype mismatch" en
            // SQLite. Se recrea el índice usando el rowid ENTERO de
            // knowledge_chunks y se reconstruye a partir de los datos actuales.
            await _dropKnowledgeFts();
            await _createKnowledgeFts();
            await customStatement(
              'INSERT INTO knowledge_chunks_fts(rowid, content) '
              'SELECT rowid, content FROM knowledge_chunks;',
            );
          }
        },
      );

  /// Elimina la tabla FTS5 y sus triggers (idempotente).
  Future<void> _dropKnowledgeFts() async {
    await customStatement('DROP TRIGGER IF EXISTS knowledge_chunks_ai;');
    await customStatement('DROP TRIGGER IF EXISTS knowledge_chunks_ad;');
    await customStatement('DROP TRIGGER IF EXISTS knowledge_chunks_au;');
    await customStatement('DROP TABLE IF EXISTS knowledge_chunks_fts;');
  }

  /// Crea el índice FTS5 y los triggers de sincronización.
  ///
  /// Clave: el `rowid` ENTERO de `knowledge_chunks` (no su `id` textual UUID),
  /// que es lo que FTS5 exige para su rowid. `searchFts` mapea ese rowid de
  /// vuelta al `id` con un JOIN.
  Future<void> _createKnowledgeFts() async {
    await customStatement(
      'CREATE VIRTUAL TABLE knowledge_chunks_fts USING fts5('
      '  content, '
      '  tokenize="porter unicode61"'
      ');',
    );
    // INSERT: indexa el nuevo fragmento usando su rowid entero.
    await customStatement(
      'CREATE TRIGGER knowledge_chunks_ai AFTER INSERT ON knowledge_chunks BEGIN '
      '  INSERT INTO knowledge_chunks_fts(rowid, content) VALUES (new.rowid, new.content); '
      'END;',
    );
    // DELETE: elimina la fila del índice por rowid (DELETE estándar de FTS5).
    await customStatement(
      'CREATE TRIGGER knowledge_chunks_ad AFTER DELETE ON knowledge_chunks BEGIN '
      '  DELETE FROM knowledge_chunks_fts WHERE rowid = old.rowid; '
      'END;',
    );
    // UPDATE: reemplaza el contenido indexado.
    await customStatement(
      'CREATE TRIGGER knowledge_chunks_au AFTER UPDATE ON knowledge_chunks BEGIN '
      '  DELETE FROM knowledge_chunks_fts WHERE rowid = old.rowid; '
      '  INSERT INTO knowledge_chunks_fts(rowid, content) VALUES (new.rowid, new.content); '
      'END;',
    );
  }
}
