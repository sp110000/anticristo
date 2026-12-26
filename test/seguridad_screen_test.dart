// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// Revisión de seguridad desde Code: encuentra, agrupa y prepara el encargo.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/screens/code_screen.dart';
import 'package:vierordt/services/code/almacen_sesion.dart';
import 'package:vierordt/services/code/code_agent.dart' show ModoCode;
import 'package:vierordt/services/code/estudio.dart';

class _Memoria implements AlmacenSesion {
  @override
  Future<String?> leer(String clave) async => null;
  @override
  Future<bool> escribir(String clave, String? texto) async => true;
}

void main() {
  // La letra de relleno de las pruebas es mucho más ancha y desborda a 800.
  setUpAll(() => (FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(
            File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync()))))
      .load());

  Future<Estudio> abrir(WidgetTester t, Map<String, String> archivos,
      {Size s = const Size(360, 740)}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = s;
    addTearDown(t.view.reset);
    final e = Estudio(almacen: _Memoria());
    addTearDown(e.dispose);
    await e.abrirArchivos(archivos);
    await t.pumpWidget(MaterialApp(home: CodeScreen(estudio: e)));
    await t.pump();
    await t.tap(find.byTooltip('Revisar la seguridad del proyecto'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 100 && find.text('Revisando el código…').evaluate().isNotEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    }
    expect(find.text('Revisando el código…'), findsNothing);
    await t.pump(const Duration(seconds: 1)); // guardado de la sesión
    return e;
  }

  const conFallos = {
    'src/a.js': 'const x = 1;\nmodule.exports = (t) => eval(t);\n',
    'src/b.js': 'module.exports = (t) => eval(t + 1);\n',
    'src/clave.js': "const password = 'q7Zk2Lw9Xc4Vb8Nm1Rt6';\n",
    'test/a.test.js': "eval('1');\n",
  };

  for (final s in const [Size(360, 740), Size(800, 900), Size(1300, 900)]) {
    testWidgets('${s.width.toInt()}: agrupa y lleva el encargo al agente', (t) async {
      final e = await abrir(t, conFallos, s: s);
      expect(find.text('Conviene mirar 4 sitios del código'), findsOneWidget);
      expect(find.textContaining('3 sitios'), findsOneWidget);
      await t.tap(find.textContaining('eval() ejecuta como código'));
      await t.pumpAndSettle();
      expect(find.text('src/a.js:2'), findsOneWidget);
      expect(find.text('module.exports = (t) => eval(t);'), findsOneWidget);
      // La prueba que ya existía no la toca Code.
      expect(find.text('Arreglar'), findsNWidgets(2));
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);

      await t.ensureVisible(find.text('Arreglar').first);
      await t.pumpAndSettle();
      e.modo = ModoCode.preguntar;
      await t.tap(find.text('Arreglar').first);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(e.activo, 'src/a.js');
      expect(e.modo, ModoCode.programar);
      expect(find.textContaining('@src/a.js:2 Corrige el fallo de seguridad CWE-95'), findsOneWidget);
      // Solo se prepara: lo manda la persona.
      expect(e.ocupado, isFalse);
      expect(e.mensajes, isEmpty);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('una credencial no se enseña', (t) async {
    await abrir(t, conFallos);
    await t.tap(find.textContaining('Parece una credencial'));
    await t.pumpAndSettle();
    expect(find.text('Credencial oculta'), findsOneWidget);
    expect(find.textContaining('q7Zk2Lw9'), findsNothing);
  });

  testWidgets('sin hallazgos no promete que sea seguro', (t) async {
    await abrir(t, {'src/a.js': 'module.exports = 1;\n'});
    expect(find.text('No se ha encontrado ningún problema conocido'), findsOneWidget);
    expect(find.textContaining('no demuestra que el proyecto sea seguro'), findsOneWidget);
    expect(find.text('Arreglar'), findsNothing);
  });
}
