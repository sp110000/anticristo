// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// Revisión de seguridad desde Code: encuentra, agrupa y prepara el encargo.
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/screens/code_screen.dart';
import 'package:vierordt/services/code/almacen_sesion.dart';
import 'package:vierordt/services/code/code_agent.dart' show ModoCode;
import 'package:vierordt/services/code/estudio.dart';
import 'package:vierordt/services/code/js_local.dart';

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
      {Size s = const Size(360, 740), bool zip = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = s;
    addTearDown(t.view.reset);
    final e = Estudio(almacen: _Memoria());
    addTearDown(e.dispose);
    if (zip) {
      final z = Archive();
      archivos.forEach((n, t) => z.addFile(ArchiveFile.string(n, t)));
      await e.abrirZip(ZipEncoder().encodeBytes(z), 'p.zip');
    } else {
      await e.abrirArchivos(archivos);
    }
    await t.pumpWidget(MaterialApp(home: CodeScreen(estudio: e)));
    await t.pump();
    if (s.width >= 960) {
      await t.tap(find.byTooltip('Herramientas del proyecto'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text('Revisar la seguridad del proyecto'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    } else {
      await t.tap(find.byTooltip('Revisar la seguridad del proyecto'));
    }
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    final espera = find.byWidgetPredicate((w) => w is Text &&
        (w.data == 'Revisando el código…' || (w.data ?? '').startsWith('Comprobando')));
    for (var i = 0; i < 200 && espera.evaluate().isNotEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    }
    expect(espera, findsNothing);
    expect(find.textContaining('No se pudo revisar'), findsNothing);
    await t.pump(const Duration(seconds: 1)); // guardado de la sesión
    return e;
  }

  final js = JsLocal.disponible;
  const conFallos = {
    'src/a.js': 'const x = 1;\nmodule.exports = (t) => eval(t);\n',
    'src/b.js': 'module.exports = (t) => eval(t + 1);\n',
    'src/clave.js': "const password = 'q7Zk2Lw9Xc4Vb8Nm1Rt6';\n",
    'test/a.test.js': "eval('1');\n",
  };

  for (final s in const [Size(360, 740), Size(800, 900), Size(1300, 900)]) {
    testWidgets('${s.width.toInt()}: agrupa y lleva el encargo al agente', (t) async {
      final e = await abrir(t, conFallos, s: s);
      expect(find.text('Conviene mirar 4 sitios del proyecto'), findsOneWidget);
      // Con motor de JavaScript, los dos de src se demuestran y van aparte.
      expect(find.textContaining(js ? 'confirmado · 2 sitios' : 'por comprobar · 3 sitios'), findsOneWidget);
      await t.tap(find.textContaining('eval() ejecuta como código').first);
      await t.pumpAndSettle();
      expect(find.text('src/a.js:2'), findsOneWidget);
      expect(find.text('module.exports = (t) => eval(t);'), findsOneWidget);
      // La prueba que ya existía no la toca Code.
      expect(find.text('Arreglar'), findsNWidgets(2));
      expect(find.byIcon(Icons.lock_outline), js ? findsNothing : findsOneWidget);
      expect(find.textContaining('es vulnerable: se ejecuta como código'), js ? findsNWidgets(2) : findsNothing);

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

  testWidgets('avisa de la credencial de un archivo que Code no abre', (t) async {
    const clave = 'AKIA${'Q7ZK2LW9XC4VB8NM'}';
    final e = await abrir(t, {'src/a.js': 'let x;\n', 'src/nube.js': "\nconst k = '$clave';\n"}, zip: true);
    expect(e.files!.names, ['a.js']); // el ZIP quita la carpeta común
    expect((await e.repo!.paraRevisar()).values.join(), isNot(contains(clave)));
    await t.tap(find.textContaining('clave de acceso de AWS'));
    await t.pumpAndSettle();
    expect(find.text('nube.js:2'), findsOneWidget);
    expect(find.text('Credencial oculta'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });

  testWidgets('dependencias: dice cuál, a qué versión y de cuándo son los avisos', (t) async {
    await abrir(t, {
      'src/a.js': "const _ = require('lodash');\nmodule.exports = _.trim;\n",
      'package.json': '{\n "dependencies": {\n  "lodash": "4.17.20"\n }\n}\n',
    });
    expect(find.text('Conviene mirar 1 sitio del proyecto'), findsOneWidget);
    expect(find.textContaining('avisos publicados hasta el'), findsOneWidget);
    await t.tap(find.textContaining('lodash 4.17.20 tiene'));
    await t.pumpAndSettle();
    expect(find.text('package.json:3'), findsOneWidget);
    expect(find.textContaining('Actualiza lodash a la 4.'), findsOneWidget);
    // Cambiar la versión sin instalarla no arregla nada: no se ofrece.
    expect(find.text('Arreglar'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('copia la regla de vigilancia', (t) async {
    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (m) async {
      if (m.method == 'Clipboard.setData') copiado = (m.arguments as Map)['text'] as String;
      return null;
    });
    await abrir(t, {'src/a.js': 'module.exports = (t) => eval(t);\n'});
    await t.tap(find.textContaining('eval() ejecuta como código'));
    await t.pumpAndSettle();
    await t.tap(find.text('Copiar regla para detectar intentos'));
    await t.pump();
    expect(copiado, startsWith('title: Intento de ejecutar código'));
    expect(find.textContaining('Regla copiada'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('sin hallazgos no promete que sea seguro', (t) async {
    await abrir(t, {'src/a.js': 'module.exports = 1;\n'});
    expect(find.text('No se ha encontrado ningún problema conocido'), findsOneWidget);
    expect(find.textContaining('no demuestra que el proyecto sea seguro'), findsOneWidget);
    expect(find.text('Arreglar'), findsNothing);
  });
}
