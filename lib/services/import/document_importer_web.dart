// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/import/document_importer_web.dart
//
// Variante WEB del importador: `file_picker` entrega los bytes en el navegador.
// Conserva los PDF en OPFS cuando está disponible. El texto se indexa aparte.

import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../platform/file_ops_web.dart';
import '../code/code_chunker.dart';
import '../documentos/formatos.dart';
import '../storage/model_source_picker_factory.dart';
import '../storage/web_glue.dart';
import 'document_importer.dart';

DocumentImporter createDocumentImporter() => WebDocumentImporter();

class WebDocumentImporter implements DocumentImporter {
  @override
  bool get isSupported => true;

  @override
  Future<List<ArchivoElegido>?> elegir() async {
    final r = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: Formatos.todos.toList(),
      allowMultiple: true,
      withData: true, // en web necesitamos los bytes (no hay ruta de disco)
    );
    if (r == null) return null;
    return [
      for (final f in r.files)
        if (f.bytes != null)
          ArchivoElegido(f.name, f.size, () async => f.bytes!)
    ];
  }

  final _picker = createModelSourcePicker();

  @override
  Stream<ArchivoElegido> get soltados => !_picker.isSupported
      ? const Stream.empty()
      : _picker.dropped(extensions: Formatos.todos.toList()).map((f) =>
          ArchivoElegido(
              f.fileName,
              f.sizeBytes,
              () async =>
                  (await requireGlue().leerFichero(f.token).toDart).toDart));

  @override
  Future<Uint8List?> leerCopia(String path) => leerPdf(path);

  @override
  Future<String> guardarCopia(String nombre, Uint8List bytes) async {
    if (Formatos.extension(nombre) == 'pdf') {
      try {
        return await guardarPdf(bytes);
      } catch (_) {
        // Sin cuota o sin OPFS la lectura del texto sigue disponible.
      }
    }
    return 'web://$nombre';
  }

  @override
  Future<void> deleteStored(String? path) async {
    if (path != null) await deleteFileIfExists(path);
  }

  @override
  bool get supportsCodeFolders => false;

  @override
  Future<ImportedDocument?> pickCodeFiles({
    void Function(String status)? onStatus,
  }) async {
    final result =
        await FilePicker.pickFiles(allowMultiple: true, withData: true);
    if (result == null || result.files.isEmpty) return null;
    final ficheros = <String, String>{};
    for (final f in result.files) {
      final b = f.bytes;
      if (b == null || CodeChunker.languageOf(f.name) == null) continue;
      if (b.length > CodeChunker.maxFileBytes) continue;
      try {
        ficheros[f.name] = utf8.decode(b);
      } catch (_) {/* no es texto UTF-8 */}
    }
    final nombre = result.files.length == 1
        ? result.files.single.name
        : 'Código (${ficheros.length} ficheros)';
    return codeDocumentFrom(nombre, ficheros, onStatus: onStatus);
  }

  @override
  Future<ImportedDocument?> pickCodeFolder({
    void Function(String status)? onStatus,
  }) =>
      throw UnsupportedError('En el navegador, elige varios ficheros.');
}
