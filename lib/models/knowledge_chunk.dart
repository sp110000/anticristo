// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/models/knowledge_chunk.dart
import 'dart:convert';
import 'package:drift/drift.dart';
import '../services/database_exports.dart' as drift;
import '../services/documentos/claves.dart';
import '../services/vector_math.dart';

class KnowledgeChunk {
  final String id;
  final String documentId;
  final String documentName;
  final String content;
  final int chunkIndex;
  final List<double> embedding;
  final String? categoria; // TAREA 1: Añadir campo
  final Map<String, dynamic>? metadata;

  KnowledgeChunk({
    required this.id,
    required this.documentId,
    required this.documentName,
    required this.content,
    required this.chunkIndex,
    required this.embedding,
    this.categoria,
    this.metadata,
  });

  /// Documento y títulos por encima del fragmento, en una línea.
  String get contexto =>
      contextoDe(documentName, metadata == null ? null : jsonEncode(metadata));

  KnowledgeChunk copyWith({
    String? id,
    String? documentId,
    String? documentName,
    String? content,
    int? chunkIndex,
    List<double>? embedding,
    String? categoria,
    Map<String, dynamic>? metadata,
  }) {
    return KnowledgeChunk(
      id: id ?? this.id,
      documentId: documentId ?? this.documentId,
      documentName: documentName ?? this.documentName,
      content: content ?? this.content,
      chunkIndex: chunkIndex ?? this.chunkIndex,
      embedding: embedding ?? this.embedding,
      categoria: categoria ?? this.categoria,
      metadata: metadata ?? this.metadata,
    );
  }

  factory KnowledgeChunk.fromDriftEntry(drift.KnowledgeChunkEntry entry) =>
      KnowledgeChunk(
        id: entry.id,
        documentId: entry.documentId,
        documentName: entry.documentName,
        content: entry.content,
        chunkIndex: entry.chunkIndex,
        embedding: entry.vector == null ? const [] : vectorDeBytes(entry.vector!),
        categoria: entry.categoria,
        metadata: entry.metadata == null ? null : jsonDecode(entry.metadata!),
      );

  drift.KnowledgeChunksCompanion toDriftCompanion() =>
      drift.KnowledgeChunksCompanion(
        id: Value(id),
        documentId: Value(documentId),
        documentName: Value(documentName),
        content: Value(content),
        chunkIndex: Value(chunkIndex),
        vector: Value(embedding.isEmpty ? null : bytesDeVector(embedding)),
        categoria: Value(categoria),
        metadata: Value(metadata == null ? null : jsonEncode(metadata)),
        searchText: Value(textoDeBusqueda(documentName, content,
            metadata == null ? null : jsonEncode(metadata))),
      );
}

class KnowledgeDocument {
  final String id;
  final String name;
  final String path;
  final int chunkCount;
  final DateTime addedAt;
  final int sizeKb;

  KnowledgeDocument({
    required this.id,
    required this.name,
    required this.path,
    required this.chunkCount,
    required this.addedAt,
    required this.sizeKb,
  });

  factory KnowledgeDocument.fromDriftEntry(drift.DocumentEntry entry) =>
      KnowledgeDocument(
        id: entry.id,
        name: entry.name,
        path: entry.path,
        chunkCount: entry.chunkCount,
        addedAt: entry.addedAt,
        sizeKb: entry.sizeKb,
      );
}
