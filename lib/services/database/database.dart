// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:drift/drift.dart';

import '../documentos/claves.dart';
import '../vector_math.dart';
import 'cifrado.dart';
import 'connection/connection.dart';
import 'tables.dart';
import 'daos.dart';

// Esto genera el archivo 'database.g.dart'. Debes ejecutar:
// flutter pub run build_runner build
part 'database.g.dart';

@DriftDatabase(tables: [
  Conversations,
  Messages,
  Documents,
  KnowledgeChunks,
  Cuadernos,
  CuadernoDocumentos,
  AuditLogs
], daos: [
  ConversationsDao,
  KnowledgeDao,
  AuditDao
])
class AppDatabase extends _$AppDatabase {
  /// [conexion] solo la dan las pruebas (base en memoria).
  AppDatabase([QueryExecutor? conexion]) : super(conexion ?? openConnection());

  /// Se asegura de que la base de datos esté abierta y las migraciones se hayan ejecutado.
  Future<void> initialize() async {
    // Esta llamada fuerza la apertura de la base de datos y la ejecución de `onCreate`.
    await customSelect('SELECT 1').get();
  }

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        // Lo que se borra o se cambia no se queda en el archivo.
        beforeOpen: (_) => customStatement('PRAGMA secure_delete = ON'),
        onCreate: (m) async {
          await m.createAll();
          await _createKnowledgeFts();
        },
        onUpgrade: (m, from, to) async {
          if (from < 3) {
            // v2 -> v3: búsqueda en cualquier idioma y cuadernos.
            // FTS5 indexa la columna nueva `search_text`, calculada en Dart, en
            // vez del contenido con `porter` (que solo sabe inglés y no separa
            // chino ni japonés). Solo AÑADE columnas y tablas: no toca los
            // documentos ni las conversaciones. También repara una v1, cuyo
            // índice usaba el UUID como rowid: aquí se rehace entero.
            await m.addColumn(knowledgeChunks, knowledgeChunks.searchText);
            await m.addColumn(conversations, conversations.cuadernoId);
            await m.createTable(cuadernos);
            await m.createTable(cuadernoDocumentos);
            await _dropKnowledgeFts();
            await _rellenarSearchText();
            await _createKnowledgeFts();
            await customStatement(
              'INSERT INTO knowledge_chunks_fts(rowid, search_text) '
              'SELECT rowid, search_text FROM knowledge_chunks;',
            );
          }
          if (from < 4) await transaction(() => _vectoresEnBinario(m));
        },
      );

  /// v3 -> v4: los vectores se guardaban como texto JSON, cinco veces más grandes
  /// y mil veces más lentos de leer. De una vez: si se corta, no cambia nada.
  Future<void> _vectoresEnBinario(Migrator m) async {
    await m.addColumn(knowledgeChunks, knowledgeChunks.vector);
    var ultimo = 0;
    while (true) {
      final filas = await customSelect(
              'SELECT rowid AS r, embedding AS e FROM knowledge_chunks '
              'WHERE rowid > ? ORDER BY rowid LIMIT 500',
              variables: [Variable.withInt(ultimo)])
          .get();
      if (filas.isEmpty) break;
      for (final f in filas) {
        final v = vectorDeJson(f.read<String>('e'));
        if (v == null) continue; // se recalcula al abrir la búsqueda
        await customStatement(
            'UPDATE knowledge_chunks SET vector = ? WHERE rowid = ?',
            [bytesDeVector(v), f.read<int>('r')]);
      }
      ultimo = filas.last.read<int>('r');
    }
    await customStatement('ALTER TABLE knowledge_chunks DROP COLUMN embedding;');
  }

  /// Calcula `search_text` de los fragmentos que ya había, por tandas: con
  /// miles de ellos no caben todos en la memoria de un móvil.
  Future<void> _rellenarSearchText() async {
    var ultimo = 0;
    while (true) {
      final filas = await customSelect(
              'SELECT rowid AS r, document_name AS n, content AS c, '
              'metadata AS m FROM knowledge_chunks WHERE rowid > ? '
              'ORDER BY rowid LIMIT 500',
              variables: [Variable.withInt(ultimo)])
          .get();
      if (filas.isEmpty) return;
      for (final f in filas) {
        await customStatement(
          'UPDATE knowledge_chunks SET search_text = ? WHERE rowid = ?',
          [
            textoDeBusqueda(f.read<String>('n'), f.read<String>('c'),
                f.readNullable<String>('m')),
            f.read<int>('r')
          ],
        );
      }
      ultimo = filas.last.read<int>('r');
    }
  }

  /// Elimina la tabla FTS5 y sus triggers (idempotente).
  Future<void> _dropKnowledgeFts() async {
    await customStatement('DROP TRIGGER IF EXISTS knowledge_chunks_ai;');
    await customStatement('DROP TRIGGER IF EXISTS knowledge_chunks_ad;');
    await customStatement('DROP TRIGGER IF EXISTS knowledge_chunks_au;');
    await customStatement('DROP TABLE IF EXISTS knowledge_chunks_fts;');
  }

  /// Crea el índice FTS5 y los triggers de sincronización.
  ///
  /// Indexa `search_text`, que rellena quien inserta (`KnowledgeChunk`).
  ///
  /// Clave: el `rowid` ENTERO de `knowledge_chunks` (no su `id` textual UUID),
  /// que es lo que FTS5 exige para su rowid. `searchFts` mapea ese rowid de
  /// vuelta al `id` con un JOIN.
  Future<void> _createKnowledgeFts() async {
    await customStatement(
      'CREATE VIRTUAL TABLE knowledge_chunks_fts USING fts5('
      '  search_text, '
      '  tokenize="unicode61 remove_diacritics 2"'
      ');',
    );
    // INSERT: indexa el nuevo fragmento usando su rowid entero.
    await customStatement(
      'CREATE TRIGGER knowledge_chunks_ai AFTER INSERT ON knowledge_chunks BEGIN '
      '  INSERT INTO knowledge_chunks_fts(rowid, search_text) VALUES (new.rowid, new.search_text); '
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
      'CREATE TRIGGER knowledge_chunks_au AFTER UPDATE OF search_text ON knowledge_chunks BEGIN '
      '  DELETE FROM knowledge_chunks_fts WHERE rowid = old.rowid; '
      '  INSERT INTO knowledge_chunks_fts(rowid, search_text) VALUES (new.rowid, new.search_text); '
      'END;',
    );
  }
}
