// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:drift/drift.dart';

import 'cifrado.dart';

@DataClassName('ConversationEntry')
class Conversations extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().map(const TextoCifrado())();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get messageCount => integer().withDefault(const Constant(0))();

  /// Cuaderno en el que se trabaja (v3). `null` = todas las fuentes.
  TextColumn get cuadernoId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MessageEntry')
class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text().references(Conversations, #id)();
  TextColumn get role => text()();
  TextColumn get content => text().map(const TextoCifrado())();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get sources =>
      text().map(const TextoCifrado('[]')).nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('DocumentEntry')
class Documents extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get path => text()();
  IntColumn get chunkCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get addedAt => dateTime()();
  IntColumn get sizeKb => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('KnowledgeChunkEntry')
class KnowledgeChunks extends Table {
  TextColumn get id => text()();
  TextColumn get documentId => text().references(Documents, #id)();
  TextColumn get documentName => text()();
  TextColumn get content => text()();
  IntColumn get chunkIndex => integer()();
  /// Vector del fragmento (v4): sus números de 32 bits seguidos. Nulo si aún no
  /// se ha calculado.
  BlobColumn get vector => blob().nullable()();
  TextColumn get categoria => text().nullable()();
  TextColumn get metadata =>
      text().nullable()(); // Almacenará el JSON como texto

  /// Lo que indexa FTS5 (v3): palabras sin tildes y sus claves, con el nombre
  /// del documento y los títulos por encima (`textoDeBusqueda`).
  TextColumn get searchText => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cuaderno (v3): un tema con sus fuentes.
@DataClassName('CuadernoEntry')
class Cuadernos extends Table {
  TextColumn get id => text()();
  TextColumn get nombre => text()();
  DateTimeColumn get creado => dateTime()();
  DateTimeColumn get actualizado => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Fuentes de cada cuaderno (v3). Un documento puede estar en varios.
@DataClassName('CuadernoDocumentoEntry')
class CuadernoDocumentos extends Table {
  TextColumn get cuadernoId => text().references(Cuadernos, #id)();
  TextColumn get documentId => text().references(Documents, #id)();

  /// Marcada para consultarse, o apartada sin quitarla del cuaderno.
  BoolColumn get activa => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {cuadernoId, documentId};
}

@DataClassName('AuditLogEntry')
class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get messageId => text().references(Messages, #id)();
  TextColumn get userQuery => text().map(const TextoCifrado())();
  TextColumn get aiResponse => text().map(const TextoCifrado())();
  TextColumn get modelUsed => text()();
  TextColumn get ragChunksIds => text().nullable()();
  DateTimeColumn get timestamp => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
