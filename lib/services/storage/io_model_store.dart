// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/storage/io_model_store.dart
//
// Implementación NATIVA de [ModelStore] (escritorio/móvil): ficheros en disco
// vía `dart:io` + `path_provider`, descarga reanudable con `ModelDownloader`.
// Única pieza del almacenamiento que importa `dart:io`; la selecciona
// `model_store_factory_io.dart`. La lógica se conserva verbatim desde el antiguo
// `ModelManager` (rutas de almacenamiento, umbral del 95 %, escritura atómica).

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../model_downloader.dart' show ModelDownloader;
import '../gguf_file.dart';
import '../partes_gguf.dart';
import 'model_file_ref.dart';
import 'model_store.dart';
import '../platform/carpeta_documentos.dart';

class IoModelStore implements ModelStore {
  final _log = Logger('IoModelStore');

  /// Descargadores activos por `fileName`, para poder abortarlos (cerrar el
  /// cliente) desde [cancelDownload].
  final Map<String, ModelDownloader> _downloaders = {};

  // TAREA 4c: Rutas de almacenamiento
  Future<String> _modelsDir() async {
    Directory? dir;
    // EN MODO DEBUG, USA UNA CARPETA PÚBLICA PARA FACILITAR LAS PRUEBAS
    if (kDebugMode) {
      _log.warning(
          'MODO DEBUG: Usando almacenamiento externo para modelos. NO USAR EN PRODUCCIÓN.');
      // SOLUCIÓN ROBUSTA Y MULTIPLATAFORMA:
      // getExternalStorageDirectory() es más fiable que getDownloadsDirectory() en móviles.
      // En iOS, apunta a un directorio accesible a través de la app "Archivos".
      // En Android, apunta al almacenamiento primario compartido.
      dir = await getExternalStorageDirectory();
    } else {
      // EN MODO RELEASE, USA LA CARPETA PRIVADA Y SEGURA
      dir = await carpetaDocumentos();
    }

    if (dir != null) {
      final modelsPath =
          p.join(dir.path, 'VierordtModels'); // Nombre de carpeta claro
      await Directory(modelsPath).create(recursive: true);
      return modelsPath;
    }
    throw Exception("No se pudo obtener un directorio de almacenamiento.");
  }

  @override
  Future<String> locate(String fileName) async {
    final dir = await _modelsDir();
    return p.join(dir, fileName);
  }

  @override
  Future<bool> exists(String fileName, {required int minBytes}) async {
    // Validación robusta contra crashes nativos por archivos incompletos.
    // Comparamos el tamaño real con un umbral razonable del tamaño esperado.
    final ruta = await locate(fileName);
    final bytes = await _bytes(ruta);
    return bytes != null && bytes > minBytes && await _esGguf(ruta);
  }

  /// Una página de error o un archivo de otro tipo puede pesar lo suficiente.
  Future<bool> _esGguf(String ruta) async {
    try {
      final f = await File(partesGguf(ruta).first).open();
      try {
        return String.fromCharCodes(await f.read(4)) == 'GGUF';
      } finally {
        await f.close();
      }
    } on FileSystemException {
      return false;
    }
  }

  /// Tamaño del modelo con todas sus partes; `null` si falta alguna.
  Future<int?> _bytes(String ruta) async {
    var total = 0;
    for (final parte in partesGguf(ruta)) {
      final f = File(parte);
      if (!await f.exists()) return null;
      total += await f.length();
    }
    return total;
  }

  Future<void> _borrar(String ruta) async {
    for (final parte in partesGguf(ruta)) {
      // También la descarga parcial pendiente de reanudar.
      for (final f in [File(parte), File('$parte.part')]) {
        if (await f.exists()) await f.delete();
      }
    }
  }

  @override
  Future<int> sizeMb(String fileName) async {
    try {
      final bytes = await _bytes(await locate(fileName));
      if (bytes != null) return (bytes / (1024 * 1024)).round();
    } catch (_) {/* ignorar */}
    return -1;
  }

  // TAREA 4d: Descarga de modelos (reanudable + verificación de checksum).
  @override
  Future<DownloadStatus> download(
    String fileName, {
    required String url,
    String? sha256,
    List<String> partes = const [],
    int totalBytes = 0,
    required bool Function() isCancelled,
    void Function(double progress, int received, int? total)? onProgress,
  }) async {
    final downloader = ModelDownloader();
    _downloaders[fileName] = downloader;
    try {
      final target = File(await locate(fileName));
      if (partes.isNotEmpty) {
        return await downloader.downloadParts(
          url: url,
          target: target,
          sha256s: partes,
          totalBytes: totalBytes,
          isCancelled: isCancelled,
          onProgress: onProgress,
        );
      }
      return await downloader.download(
        url: url,
        target: target,
        expectedSha256: sha256,
        isCancelled: isCancelled,
        onProgress: onProgress,
      );
    } finally {
      downloader.close();
      _downloaders.remove(fileName);
    }
  }

  @override
  void cancelDownload(String fileName) {
    // Cerrar el cliente aborta el stream si está bloqueado en red.
    _downloaders[fileName]?.close();
    // Se CONSERVA el fichero .part para permitir reanudar la descarga después.
  }

  @override
  Future<void> delete(String fileName) async {
    await _borrar(await locate(fileName));
  }

  /// Aquí no hay nada que importar: en nativo el motor mapea el fichero con
  /// `mmap` desde su ruta original, así que **copiarlo al directorio de modelos
  /// sería duplicar varios GB en disco sin ninguna ventaja**. Se devuelve la ruta
  /// que ya teníamos como localizador.
  ///
  /// El progreso se reporta como completado de una vez, porque no hay copia.
  @override
  Future<StoredModel> importFile(
    ModelFileRef ref, {
    void Function(int done, int total)? onProgress,
  }) async {
    var file = await GgufFile.inspect(ref.token);
    // En el móvil el selector entrega una COPIA en la caché, que el sistema
    // borra cuando quiere: se mueve a la carpeta de modelos para poder abrirla
    // otro día sin conexión. En escritorio la ruta ya es la del usuario.
    if ((Platform.isAndroid || Platform.isIOS) && file.parts == 1) {
      final cache = (await getTemporaryDirectory()).path;
      if (p.isWithin(cache, file.path)) {
        final destino = p.join(await _modelsDir(), p.basename(ref.fileName));
        final origen = File(file.path);
        try {
          await origen.rename(destino);
        } on FileSystemException {
          await origen.copy(destino);
          await origen.delete();
        }
        file = GgufFile(destino, file.bytes, 1, file.version);
      }
    }
    onProgress?.call(ref.sizeBytes, ref.sizeBytes);
    return StoredModel(
      locator: file.path, // en nativo el token ES la ruta del fichero
      name: file.parts == 1 ? ref.fileName : p.basename(file.path),
      sizeBytes: file.bytes,
    );
  }

  /// Modelos presentes en el directorio de modelos de la app. No incluye los que
  /// el usuario cargó desde otra ubicación del disco (esos no se copian, ver
  /// [importFile]); la fase 2 los recordará en el `ModelRegistry` persistido.
  @override
  Future<List<StoredModel>> listStored() async {
    try {
      final dir = Directory(await _modelsDir());
      if (!await dir.exists()) return const [];
      final out = <StoredModel>[];
      await for (final entry in dir.list()) {
        if (entry is! File || !entry.path.toLowerCase().endsWith('.gguf')) {
          continue;
        }
        // De un modelo repartido cuenta la primera parte, y solo si está entero.
        if (partesGguf(entry.path).first != entry.path) continue;
        final bytes = await _bytes(entry.path);
        if (bytes == null) continue;
        out.add(StoredModel(
          locator: entry.path,
          name: p.basename(entry.path),
          sizeBytes: bytes,
        ));
      }
      return out;
    } catch (e, st) {
      _log.warning('No se pudo listar el directorio de modelos', e, st);
      return const [];
    }
  }

  /// Borra el fichero de [locator], **solo si vive en el directorio de modelos de
  /// la app**. Un `.gguf` que el usuario cargó desde su disco no es nuestro: la
  /// app lo olvida, pero no lo borra.
  @override
  Future<void> deleteStored(String locator) async {
    final managed = await _modelsDir();
    if (!p.isWithin(managed, locator)) {
      _log.info('No se borra "$locator": está fuera del directorio de modelos '
          'de la app (es un fichero del usuario).');
      return;
    }
    await _borrar(locator);
  }

  @override
  Future<Uint8List> cabecera(String locator,
      {int maximo = 32 * 1024 * 1024}) async {
    final f = await File(locator).open();
    try {
      final n = await f.length();
      return await f.read(n < maximo ? n : maximo);
    } finally {
      await f.close();
    }
  }
}
