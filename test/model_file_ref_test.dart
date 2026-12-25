// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Pruebas de la costura de aportación de modelos. Dart puro (`dart test`).
//
// Sustituye a `web_model_store_test.dart`, que ya no puede correr en la VM:
// `WebModelStore` importa `dart:js_interop` porque es una fachada sobre OPFS
// (misma situación que `WebLlamaEngine`, ver `docs/16`). Lo que sí es verificable
// sin navegador —y lo que de verdad importa— es el **contrato** del que depende
// `ModelManager.importAndLoadModel`, y aquí se cubre con un doble:
//
//   1. `ModelFileRef` describe el fichero SIN sus bytes (la invariante que hace
//      posible cargar un GGUF de varios GB) y formatea su tamaño para la UI.
//   2. `importFile` recibe la referencia, informa del progreso y devuelve un
//      `StoredModel` con un localizador cargable.
//   3. `listStored` es lo que alimenta la auto-detección al arrancar.

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vierordt/services/storage/model_file_ref.dart';
import 'package:vierordt/services/storage/model_store.dart';

/// Doble de [ModelStore] que registra lo que recibe. Simula un almacén por
/// streaming: emite progreso por bloques y nunca ve los bytes.
class _FakeStore implements ModelStore {
  @override
  Future<Uint8List> cabecera(String locator, {int maximo = 0}) async =>
      Uint8List(0);

  final List<StoredModel> stored = [];
  final List<String> deleted = [];
  ModelFileRef? lastImported;

  /// Tamaño del bloque con el que se simula el streaming.
  static const int _chunk = 64 * 1024 * 1024;

  @override
  Future<StoredModel> importFile(
    ModelFileRef ref, {
    void Function(int done, int total)? onProgress,
  }) async {
    lastImported = ref;
    var done = 0;
    while (done < ref.sizeBytes) {
      done = (done + _chunk).clamp(0, ref.sizeBytes);
      onProgress?.call(done, ref.sizeBytes);
    }
    final model = StoredModel(
      locator: 'local://${ref.fileName}-${ref.sizeBytes}',
      name: ref.fileName,
      sizeBytes: ref.sizeBytes,
    );
    stored.add(model);
    return model;
  }

  @override
  Future<List<StoredModel>> listStored() async => List.of(stored);

  @override
  Future<void> deleteStored(String locator) async {
    deleted.add(locator);
    stored.removeWhere((m) => m.locator == locator);
  }

  // Resto de la interfaz: no participa en estas pruebas.
  @override
  Future<bool> exists(String fileName, {required int minBytes}) async => false;
  @override
  Future<int> sizeMb(String fileName) async => -1;
  @override
  Future<String> locate(String fileName) async => fileName;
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
      DownloadStatus.completed;
  @override
  void cancelDownload(String fileName) {}
  @override
  Future<void> delete(String fileName) async {}
}

void main() {
  group('ModelFileRef', () {
    test('describe el fichero sin exponer sus bytes', () {
      const ref = ModelFileRef(
        token: 'f1',
        fileName: 'qwen2.5-7b-q4_k_m.gguf',
        sizeBytes: 4500000000,
      );
      // La clase NO tiene ningún campo de contenido: es la invariante que
      // permite manejar modelos de varios GB. Si alguien añade un `bytes`, este
      // test seguirá pasando, pero el nombre de la prueba documenta la intención.
      expect(ref.token, 'f1');
      expect(ref.fileName, 'qwen2.5-7b-q4_k_m.gguf');
      expect(ref.sizeBytes, 4500000000);
    });

    test('sizeLabel usa GB por encima de 1024 MB y MB por debajo', () {
      expect(
        const ModelFileRef(
                token: 't', fileName: 'm.gguf', sizeBytes: 640 * 1024 * 1024)
            .sizeLabel,
        '640 MB',
      );
      expect(
        const ModelFileRef(
                token: 't',
                fileName: 'm.gguf',
                sizeBytes: 4 * 1024 * 1024 * 1024)
            .sizeLabel,
        '4.0 GB',
      );
      // Justo en el límite: 1024 MB ya se expresa en GB.
      expect(
        const ModelFileRef(
                token: 't', fileName: 'm.gguf', sizeBytes: 1024 * 1024 * 1024)
            .sizeLabel,
        '1.0 GB',
      );
    });
  });

  group('contrato de ModelStore para modelos aportados', () {
    test('importFile informa del progreso y termina en el total exacto',
        () async {
      final store = _FakeStore();
      const size = 3 * 1024 * 1024 * 1024; // 3 GB
      const ref =
          ModelFileRef(token: 'f7', fileName: 'grande.gguf', sizeBytes: size);

      final progreso = <int>[];
      final model = await store.importFile(ref,
          onProgress: (done, _) => progreso.add(done));

      expect(store.lastImported, same(ref));
      expect(progreso, isNotEmpty);
      // El progreso es monótono y nunca sobrepasa el total: si el último valor
      // no fuese exactamente el tamaño, la barra de la UI quedaría a medias.
      expect(progreso.last, size);
      for (var i = 1; i < progreso.length; i++) {
        expect(progreso[i], greaterThan(progreso[i - 1]));
        expect(progreso[i], lessThanOrEqualTo(size));
      }
      expect(model.name, 'grande.gguf');
      expect(model.sizeBytes, size);
      expect(model.locator, isNotEmpty);
    });

    test('listStored devuelve lo importado (auto-detección al arrancar)',
        () async {
      final store = _FakeStore();
      expect(await store.listStored(), isEmpty);

      await store.importFile(const ModelFileRef(
          token: 'a', fileName: 'uno.gguf', sizeBytes: 1024));
      await store.importFile(const ModelFileRef(
          token: 'b', fileName: 'dos.gguf', sizeBytes: 2048));

      final listed = await store.listStored();
      expect(listed.map((m) => m.name), ['uno.gguf', 'dos.gguf']);
    });

    test('deleteStored elimina por localizador, no por nombre', () async {
      final store = _FakeStore();
      final model = await store.importFile(const ModelFileRef(
          token: 'a', fileName: 'uno.gguf', sizeBytes: 1024));

      await store.deleteStored(model.locator);
      expect(store.deleted, [model.locator]);
      expect(await store.listStored(), isEmpty);
    });
  });
}
