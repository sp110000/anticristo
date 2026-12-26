import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:vierordt/services/storage/io_model_store.dart';

/// Un archivo solo cuenta como modelo si pesa lo esperado y empieza por «GGUF».
void main() {
  test('una página de error guardada como .gguf no es un modelo', () async {
    final dir = Directory.systemTemp.createTempSync('almacen');
    addTearDown(() => dir.deleteSync(recursive: true));
    PathProviderPlatform.instance = _Rutas(dir.path);
    final store = IoModelStore();
    final f = File(await store.locate('general.gguf'));

    expect(await store.exists('general.gguf', minBytes: 10), isFalse);
    f.writeAsStringSync('<html>${'x' * 100}</html>');
    expect(await store.exists('general.gguf', minBytes: 10), isFalse);
    f.writeAsStringSync('GGUF${'x' * 100}');
    expect(await store.exists('general.gguf', minBytes: 10), isTrue);
    expect(await store.exists('general.gguf', minBytes: 1000), isFalse);

    // En partes: están todas y la primera lleva la firma.
    String parte(int n) => p.join(p.dirname(f.path), 'gordo-0000$n-of-00002.gguf');
    File(parte(1)).writeAsStringSync('GGUF${'x' * 100}');
    expect(await store.exists('gordo-00001-of-00002.gguf', minBytes: 10), isFalse);
    File(parte(2)).writeAsStringSync('GGUF${'x' * 100}');
    expect(await store.exists('gordo-00001-of-00002.gguf', minBytes: 150), isTrue);
  });
}

class _Rutas extends PathProviderPlatform {
  _Rutas(this.ruta);
  final String ruta;
  @override
  Future<String?> getApplicationDocumentsPath() async => ruta;
  @override
  Future<String?> getExternalStoragePath() async => ruta;
}
