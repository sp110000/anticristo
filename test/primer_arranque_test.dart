import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/widgets/primeros_pasos.dart';

/// Al abrir la app por primera vez no se descarga nada: lo decide la persona.
void main() {
  testWidgets('el primer arranque no usa la red y ofrece «Descargar IA»', (t) async {
    final dir = Directory.systemTemp.createTempSync('arranque');
    addTearDown(() => dir.deleteSync(recursive: true));
    PathProviderPlatform.instance = _Rutas(dir.path);
    final red = _Red();
    HttpOverrides.global = red;
    addTearDown(() => HttpOverrides.global = null);
    final mm = ModelManager.instance;
    await t.runAsync(mm.initialize);
    expect(red.clientes, 0);
    expect(mm.getState(ModelId.general), ModelState.notDownloaded);
    // Tampoco consta como instalado: el catálogo lo sigue ofreciendo.
    expect(mm.installedCatalogId, isNull);
    expect(dir.listSync(recursive: true).where((f) => f.path.contains('.gguf')), isEmpty);

    await t.pumpWidget(const MaterialApp(home: Scaffold(body: PrepararIA())));
    expect(find.textContaining('Descargar IA ('), findsOneWidget);

    // Y al pulsarlo, sí.
    await t.runAsync(() async {
      await t.tap(find.textContaining('Descargar IA ('));
      for (var i = 0; i < 100 && red.clientes == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(red.clientes, greaterThan(0));
  });
}

class _Rutas extends PathProviderPlatform {
  final String ruta;
  _Rutas(this.ruta);
  @override
  Future<String?> getExternalStoragePath() async => ruta;
  @override
  Future<String?> getApplicationDocumentsPath() async => ruta;
  @override
  Future<String?> getApplicationSupportPath() async => ruta;
}

class _Red extends HttpOverrides {
  var clientes = 0;
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    clientes++;
    throw const SocketException('sin red en la prueba');
  }
}
