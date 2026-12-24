// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/import/document_importer.dart
//
// Abstracción de la IMPORTACIÓN de documentos (selección + copia + extracción de
// fragmentos), web-safe. Saca del `AppState` toda la dependencia de `dart:io`,
// `file_picker`. La lectura del contenido es de `documentos/`.
//
// Implementaciones (seleccionadas por `document_importer_factory.dart`):
//   - `IoDocumentImporter` (escritorio/móvil): selector + copia a disco.
//   - `WebDocumentImporter` (navegador): selector, sin copia en disco.

import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../models/knowledge_chunk.dart';
import '../code/code_chunker.dart';

/// Resultado de importar un documento: metadatos + fragmentos extraídos.
class ImportedDocument {
  final String fileName;

  /// Ruta en disco del fichero copiado (cadena vacía si no aplica).
  final String storagePath;
  final int sizeKb;
  final List<KnowledgeChunk> chunks;
  final bool hasError;
  final String? errorMessage;

  ImportedDocument({
    required this.fileName,
    required this.storagePath,
    required this.sizeKb,
    this.chunks = const [],
    this.hasError = false,
    this.errorMessage,
  });
}

/// Archivo elegido por la persona, sin leer todavía.
class ArchivoElegido {
  final String nombre;
  final int bytes;
  final Future<Uint8List> Function() leer;
  const ArchivoElegido(this.nombre, this.bytes, this.leer);
}

abstract class DocumentImporter {
  /// ¿Está disponible la importación de documentos en esta plataforma?
  bool get isSupported;

  /// Abre el selector (varios archivos a la vez, cualquier formato de
  /// `Formatos.todos`). `null` si se cancela.
  Future<List<ArchivoElegido>?> elegir();

  /// Archivos que se sueltan sobre la ventana (de momento, solo en la web).
  Stream<ArchivoElegido> get soltados;

  /// Guarda una copia propia del original (permite abrir la página citada).
  /// Devuelve su ruta; en web, una sintética `web://`: no hay disco.
  Future<String> guardarCopia(String nombre, Uint8List bytes);

  /// Bytes de la copia guardada, o `null` si no la hay (siempre en web).
  Future<Uint8List?> leerCopia(String path);

  /// Borra un fichero almacenado (best-effort). No-op si [path] es `null`.
  Future<void> deleteStored(String? path);

  /// ¿Se puede elegir una CARPETA de código? (escritorio)
  bool get supportsCodeFolders;

  /// Abre el selector de ficheros de código (varios a la vez) y los fragmenta.
  /// `null` si se cancela.
  Future<ImportedDocument?> pickCodeFiles({
    void Function(String status)? onStatus,
  });

  /// Abre el selector de carpeta y fragmenta todo el código que contiene
  /// (saltando dependencias, compilados y binarios). `null` si se cancela.
  Future<ImportedDocument?> pickCodeFolder({
    void Function(String status)? onStatus,
  });
}

/// Convierte ficheros de código (ruta relativa → contenido) en un documento
/// con sus fragmentos. Compartido por las variantes nativa y web.
ImportedDocument codeDocumentFrom(
  String nombre,
  Map<String, String> ficheros, {
  void Function(String status)? onStatus,
}) {
  const uuid = Uuid();
  final chunks = <KnowledgeChunk>[];
  var bytes = 0;
  var saltados = 0;
  final rutas = ficheros.keys.toList()..sort();
  for (final ruta in rutas) {
    final texto = ficheros[ruta]!;
    if (CodeChunker.looksBinary(texto)) {
      saltados++;
      continue;
    }
    bytes += texto.length;
    for (final c in CodeChunker.chunk(ruta, texto)) {
      chunks.add(KnowledgeChunk(
        id: uuid.v4(),
        documentId: '',
        documentName: nombre,
        content: c.content,
        chunkIndex: chunks.length,
        embedding: const [],
        metadata: {
          'tipo': 'codigo',
          'ruta': c.path,
          'lenguaje': c.language,
          'lineaInicio': c.startLine,
          'lineaFin': c.endLine,
        },
      ));
    }
  }
  if (chunks.isEmpty) {
    return ImportedDocument(
      fileName: nombre,
      storagePath: '',
      sizeKb: 0,
      hasError: true,
      errorMessage: 'No se encontró código reconocible'
          '${saltados > 0 ? ' ($saltados ficheros binarios saltados)' : ''}.',
    );
  }
  onStatus?.call(
      '${rutas.length - saltados} ficheros, ${chunks.length} fragmentos');
  return ImportedDocument(
    fileName: nombre,
    storagePath: '',
    sizeKb: (bytes / 1024).round(),
    chunks: chunks,
  );
}
