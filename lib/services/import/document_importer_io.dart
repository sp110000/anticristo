// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/import/document_importer_io.dart
//
// Variante NATIVA del importador (escritorio/móvil). Única pieza que arrastra
// `dart:io` y `file_picker`. La selecciona `document_importer_factory.dart`.

import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../code/code_chunker.dart';
import '../code/proyectos.dart';
import '../documentos/formatos.dart';
import 'document_importer.dart';
import '../platform/carpeta_documentos.dart';
import '../platform/nombres_anteriores.dart';

DocumentImporter createDocumentImporter() => IoDocumentImporter();

class IoDocumentImporter implements DocumentImporter {
  @override
  bool get isSupported => true;

  @override
  Future<List<ArchivoElegido>?> elegir() async {
    final r = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: Formatos.todos.toList(),
      allowMultiple: true,
    );
    if (r == null) return null;
    return [
      for (final f in r.files)
        if (f.path != null)
          ArchivoElegido(f.name, f.size, File(f.path!).readAsBytes)
    ];
  }

  @override
  Stream<ArchivoElegido> get soltados => const Stream.empty();

  @override
  Future<Uint8List?> leerCopia(String path) async {
    if (path.isEmpty) return null;
    final f = await _copia(path);
    return await f.exists() ? f.readAsBytes() : null;
  }

  /// La base guarda la ruta entera, y la carpeta puede haber cambiado de nombre
  /// (o de sitio, como hace iOS al actualizar): el nombre del fichero no cambia.
  Future<File> _copia(String path) async {
    final f = File(path);
    if (await f.exists()) return f;
    return File(p.join(await _documentsStorageDir(), p.basename(path)));
  }

  @override
  Future<String> guardarCopia(String nombre, Uint8List bytes) async {
    final dir = await _documentsStorageDir();
    final f =
        File(p.join(dir, '${const Uuid().v4()}.${Formatos.extension(nombre)}'));
    await f.writeAsBytes(bytes);
    return f.path;
  }

  @override
  Future<void> deleteStored(String? path) async {
    if (path == null) return;
    try {
      final f = await _copia(path);
      if (await f.exists()) await f.delete();
    } catch (_) {/* ignorar */}
  }

  @override
  bool get supportsCodeFolders =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  @override
  Future<ImportedDocument?> pickCodeFiles({
    void Function(String status)? onStatus,
  }) async {
    final result = await FilePicker.pickFiles(allowMultiple: true);
    if (result == null || result.files.isEmpty) return null;
    onStatus?.call('Leyendo ${result.files.length} ficheros…');
    final ficheros = <String, String>{};
    for (final f in result.files) {
      final ruta = f.path;
      if (ruta == null || CodeChunker.languageOf(f.name) == null) continue;
      final file = File(ruta);
      if (await file.length() > CodeChunker.maxFileBytes) continue;
      try {
        ficheros[f.name] = await file.readAsString();
      } catch (_) {/* no es texto UTF-8: se salta */}
    }
    final nombre = result.files.length == 1
        ? result.files.single.name
        : 'Código (${ficheros.length} ficheros)';
    return codeDocumentFrom(nombre, ficheros, onStatus: onStatus);
  }

  @override
  Future<ImportedDocument?> pickCodeFolder({
    void Function(String status)? onStatus,
  }) async {
    final carpeta = await FilePicker.getDirectoryPath();
    if (carpeta == null) return null;
    onStatus?.call('Buscando código en la carpeta…');
    final ficheros = <String, String>{};
    await for (final e
        in Directory(carpeta).list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final rel = p.relative(e.path, from: carpeta).replaceAll('\\', '/');
      if (CodeChunker.isIgnoredPath(rel)) continue;
      if (CodeChunker.languageOf(rel) == null) continue;
      if (await e.length() > CodeChunker.maxFileBytes) continue;
      try {
        ficheros[rel] = await e.readAsString();
      } catch (_) {/* no es texto UTF-8 */}
      if (ficheros.length % 50 == 0) {
        onStatus?.call('Leyendo código… ${ficheros.length} ficheros');
      }
      if (ficheros.length >= 3000) break; // tope de seguridad
    }
    // Registrar la carpeta: permite aplicar cambios a sus ficheros (con diff y
    // aprobación) desde el chat.
    await Proyectos.instance.registrar(Proyecto(p.basename(carpeta), carpeta));
    return codeDocumentFrom(p.basename(carpeta), ficheros, onStatus: onStatus);
  }

  /// Directorio propio de la app para los documentos importados (crea si no existe).
  Future<String> _documentsStorageDir() async {
    final base = await carpetaDocumentos();
    return (await carpetaPropia(base, 'LILIDocumentos', 'VierordtDocs')).path;
  }
}
