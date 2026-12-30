// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/platform/carpeta_documentos.dart';

class _Rutas {
  _Rutas(String base) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (c) async => c.method == 'getApplicationSupportDirectory' ? '$base/datos' : documentos);
  }
  String? documentos;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('sin xdg-user-dir se guarda igual, y no cambia de sitio si aparece después', () async {
    final d = Directory.systemTemp.createTempSync('docs');
    addTearDown(() => d.deleteSync(recursive: true));
    final r = _Rutas(d.path);
    final a = await carpetaDocumentos();
    expect(a.existsSync(), isTrue);
    r.documentos = '${d.path}/Documentos-del-sistema';
    expect((await carpetaDocumentos()).path, a.path);
  });

  test('con xdg-user-dir, la de siempre', () async {
    final d = Directory.systemTemp.createTempSync('docs');
    addTearDown(() => d.deleteSync(recursive: true));
    _Rutas(d.path).documentos = '${d.path}/D';
    expect((await carpetaDocumentos()).path, '${d.path}/D');
    expect(Directory('${d.path}/datos').existsSync(), isFalse);
  });
}
