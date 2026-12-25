// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/storage/web_model_store.dart
//
// Implementación de [ModelStore] para Flutter **WEB**, sobre **OPFS** (Origin
// Private File System).
//
// Decisión de diseño: **no se reimplementa OPFS.** wllama 3.5.1 —que ya está
// vendorizado en `web/wllama/` porque es el motor de inferencia— trae un
// `CacheManager` respaldado por `OPFSBackend` con exactamente las primitivas que
// hacen falta, verificadas leyendo su código fuente:
//
//   · `CacheManager.write(key, ReadableStream, metadata)` → escritura por
//     streaming, sin materializar el fichero      (src/cache-manager.ts:114-122)
//   · `ModelManager.getModels()`                   → listar lo ya guardado
//                                                     (src/model-manager.ts:289-309)
//   · `Model.open() → Blob[]`                      → abrir sin copiar a RAM
//   · `Model.validate()`                           → integridad por tamaño
//                                                     (src/model-manager.ts:139-156)
//
// Escribir un almacén paralelo sería más código, más frágil y sin ninguna ventaja
// (ver `docs/17-plan-dropgguf.md` §5.3). Este fichero es, por tanto, una fachada
// Dart delgada sobre `globalThis.vierordt` (`web/wllama_glue.js`).
//
// Lo que esta implementación **no** hace, deliberadamente: descargar modelos por
// URL con progreso y reanudación (`download`). En web ese papel lo cubre wllama
// al cargar desde una URL (cachea en OPFS por su cuenta), así que la descarga
// gestionada por la app queda solo para nativo.

import 'dart:js_interop';
import 'dart:typed_data';

import 'model_file_ref.dart';
import 'model_store.dart';
import 'web_glue.dart';

class WebModelStore implements ModelStore {
  /// En web los modelos no se identifican por `fileName` sino por su localizador
  /// OPFS, así que las operaciones basadas en nombre de fichero no aplican.
  static const String _porNombre =
      'En web los modelos se identifican por su localizador OPFS, no por nombre '
      'de fichero. Usa listStored() / importFile() / deleteStored().';

  @override
  Future<bool> exists(String fileName, {required int minBytes}) async => false;

  @override
  Future<int> sizeMb(String fileName) async => -1;

  @override
  Future<String> locate(String fileName) async =>
      throw UnsupportedError(_porNombre);

  @override
  Future<DownloadStatus> download(
    String fileName, {
    required String url,
    String? sha256,
    List<String> partes = const [],
    int totalBytes = 0,
    required bool Function() isCancelled,
    void Function(double progress, int received, int? total)? onProgress,
  }) async =>
      throw UnsupportedError(
          'La descarga gestionada no está implementada en web: wllama descarga y '
          'cachea el modelo en OPFS al cargarlo desde una URL.');

  @override
  void cancelDownload(String fileName) {
    // No-op: no hay descarga gestionada por la app en web.
  }

  @override
  Future<void> delete(String fileName) async =>
      throw UnsupportedError(_porNombre);

  @override
  Future<StoredModel> importFile(
    ModelFileRef ref, {
    void Function(int done, int total)? onProgress,
  }) async {
    void handleProgress(int done, int total) => onProgress?.call(done, total);

    final stored =
        await requireGlue().importFile(ref.token, handleProgress.toJS).toDart;
    return StoredModel(
      locator: stored.locator,
      name: stored.name,
      sizeBytes: stored.size,
    );
  }

  @override
  Future<List<StoredModel>> listStored() async {
    final glue = vierordtGlue;
    // Sin el puente cargado no hay error que reportar: simplemente no hay
    // modelos que auto-detectar, y el usuario podrá aportar uno.
    if (glue == null) return const [];
    final list = await glue.listStored().toDart;
    return list.toDart
        .map((m) => StoredModel(
              locator: m.locator,
              name: m.name,
              sizeBytes: m.size,
            ))
        .toList();
  }

  @override
  Future<void> deleteStored(String locator) async {
    await requireGlue().deleteStored(locator).toDart;
  }

  @override
  Future<Uint8List> cabecera(String locator,
          {int maximo = 32 * 1024 * 1024}) async =>
      (await requireGlue().cabecera(locator, maximo).toDart).toDart;
}
