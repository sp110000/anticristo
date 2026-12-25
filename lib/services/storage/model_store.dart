// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/storage/model_store.dart
//
// Abstracción del ALMACENAMIENTO de modelos (ficheros GGUF), independiente de la
// plataforma. Dart **puro** (sin `dart:io`): es la costura que permite que
// `ModelManager` no dependa del sistema de ficheros.
//
// Implementaciones (seleccionadas por `model_store_factory.dart`):
//   - `IoModelStore` (escritorio/móvil): ficheros en disco vía `dart:io` +
//     `path_provider`, descarga reanudable con `ModelDownloader`.
//   - `WebModelStore` (navegador): ESQUELETO. En web no hay sistema de ficheros;
//     el modelo viviría en IndexedDB/OPFS.
//
// Los tipos de resultado/error de descarga se definen aquí (y no en
// `model_downloader.dart`, que es `dart:io`) para que el lado web-safe pueda
// usarlos sin arrastrar el binding nativo. `model_downloader.dart` los reexporta
// por compatibilidad.

import 'dart:typed_data';

import 'model_file_ref.dart';

/// Resultado de una descarga que no lanzó excepción.
enum DownloadStatus { completed, cancelled }

/// Causa tipificada de un fallo de descarga.
enum DownloadErrorKind { network, checksum, io, notConfigured }

/// Excepción de descarga con causa clasificada para permitir un manejo robusto.
class DownloadException implements Exception {
  final DownloadErrorKind kind;
  final String message;
  DownloadException(this.kind, this.message);

  @override
  String toString() => 'DownloadException(${kind.name}): $message';
}

/// Modelo presente en el almacén, tal como lo devuelve [ModelStore.listStored].
class StoredModel {
  /// Localizador que consume el motor de **esta misma** plataforma: ruta de
  /// disco en nativo, URL `local://…` (clave OPFS) en web. Ver la nota sobre el
  /// contrato emparejado en [ModelStore.locate].
  final String locator;

  /// Nombre para mostrar (el del fichero original).
  final String name;

  final int sizeBytes;

  const StoredModel({
    required this.locator,
    required this.name,
    required this.sizeBytes,
  });
}

/// Almacén de modelos: localiza, descarga, mide y elimina ficheros de modelo
/// identificados por su [String] `fileName` (p. ej. `general.gguf`).
///
/// ⚠️ **Contrato emparejado por plataforma.** Los `String` que este almacén
/// entrega como *localizadores* ([locate], [StoredModel.locator]) son opacos: los
/// interpreta el [InferenceEngine] de la misma plataforma, elegido por el mismo
/// factory. En nativo son rutas de disco; en web, URLs `local://` que indexan
/// OPFS. Ninguna capa superior debe intentar leerlos.
abstract class ModelStore {
  /// ¿Está presente el modelo [fileName] con un tamaño superior a [minBytes]?
  /// El umbral descarta descargas truncadas.
  Future<bool> exists(String fileName, {required int minBytes});

  /// Tamaño del modelo [fileName] en MB (o -1 si no existe/no accesible). Para
  /// diagnóstico.
  Future<int> sizeMb(String fileName);

  /// Localizador que el **motor de inferencia** consume para cargar [fileName]
  /// (una ruta de fichero en nativo). Lanza si la plataforma no lo soporta.
  Future<String> locate(String fileName);

  /// Descarga [url] al almacenamiento local para [fileName]. Reanudable y con
  /// verificación de checksum [sha256] (si se da). Invoca [onProgress] con
  /// (fracción 0..1, bytes recibidos, bytes totales|null). Se cancela
  /// cooperativamente cuando [isCancelled] devuelve `true` (conservando el
  /// parcial). Lanza [DownloadException] ante fallos de red/checksum/E-S.
  /// Con [partes] (SHA-256 de cada una), [url] y [fileName] son la primera de
  /// un modelo repartido y [totalBytes] su tamaño completo.
  Future<DownloadStatus> download(
    String fileName, {
    required String url,
    String? sha256,
    List<String> partes = const [],
    int totalBytes = 0,
    required bool Function() isCancelled,
    void Function(double progress, int received, int? total)? onProgress,
  });

  /// Aborta de forma dura una descarga en curso de [fileName] (cierra el cliente
  /// si está bloqueado en red). Conserva el parcial para reanudar.
  void cancelDownload(String fileName);

  /// Elimina el modelo [fileName] y cualquier descarga parcial pendiente.
  Future<void> delete(String fileName);

  /// Incorpora al almacén el fichero al que apunta [ref] **sin materializar sus
  /// bytes**: en web se canaliza el `ReadableStream` del `File` a OPFS; en
  /// nativo basta con la ruta que ya tenemos.
  ///
  /// [onProgress] recibe `(bytes procesados, total)`. Devuelve el [StoredModel]
  /// resultante, cuyo `locator` ya puede cargarse.
  ///
  /// Nunca uses `readAsBytes`/`withData` para implementarlo: un GGUF de 2–8 GB
  /// no cabe en el heap del navegador (ver `docs/17-plan-dropgguf.md` §4.4).
  Future<StoredModel> importFile(
    ModelFileRef ref, {
    void Function(int done, int total)? onProgress,
  });

  /// Modelos ya presentes en el almacén. Alimenta la auto-detección al arrancar:
  /// si el usuario ya había cargado un modelo, la app lo encuentra sin volver a
  /// pedírselo.
  Future<List<StoredModel>> listStored();

  /// Elimina del almacén el modelo identificado por [locator] (el que devuelven
  /// [listStored] e [importFile]).
  Future<void> deleteStored(String locator);

  /// Primeros [maximo] bytes de un modelo del almacén, para leer su cabecera.
  Future<Uint8List> cabecera(String locator, {int maximo = 32 * 1024 * 1024});
}
