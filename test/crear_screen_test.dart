import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/screens/crear_screen.dart';
import 'package:vierordt/widgets/vista_3d.dart';

void main() {
  final peticiones = <String>[];
  Future<void> monta(WidgetTester t, Creacion que, Stream<String> Function() da, Size s, [double letra = 1]) async {
    peticiones.clear();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = s;
    t.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MaterialApp(
        home: CrearScreen(
            que: que,
            escritor: (_, p, __) {
              peticiones.add(p);
              return da();
            })));
  }

  Future<void> pide(WidgetTester t, String texto, String boton) async {
    await t.enterText(find.byType(TextField), texto);
    await t.pump();
    await t.ensureVisible(find.text(boton));
    await t.tap(find.text(boton));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  for (final (s, letra) in [(const Size(360, 740), 1.6), (const Size(1280, 800), 1.0)]) {
    testWidgets('presentación: se crea, se presenta con el teclado y se cambia · $s', (t) async {
      await monta(t, Creacion.presentacion, () => Stream.value('título: Agua\nlámina: Ciclo\n- Llueve\nnotas: Hola\nlámina: Mar\n- Sal\n'), s, letra);
      await pide(t, 'El agua', 'Crear');
      expect(peticiones.single, 'El agua');
      expect(find.byType(LaminaVista), findsNWidgets(3));
      await t.ensureVisible(find.text('Presentar'));
      await t.tap(find.text('Presentar'));
      await t.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      await t.tap(find.text('Notas'));
      await t.pump();
      expect(find.text('Hola'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await pide(t, 'más corta', 'Cambiar');
      expect(peticiones.last, allOf(contains('lámina: Ciclo'), contains('más corta')));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('3D: se ve mientras llega, se gira, y lo que no se entiende no borra lo hecho', (t) async {
    var c = StreamController<String>();
    await monta(t, Creacion.objeto, () => c.stream, const Size(390, 844));
    await pide(t, 'Una torre', 'Crear');
    c.add('título: Torre\ntorre: caja rojo 1 2 1\ntejado: cono ver');
    await t.pump();
    expect(find.byType(Vista3D), findsOneWidget);
    expect(find.text('Parar'), findsOneWidget);
    c.add('de 1 1 1 encima de torre\n');
    await c.close();
    await t.pump();
    await t.pump();
    expect(t.widget<Vista3D>(find.byType(Vista3D)).escena.piezas, hasLength(2));
    await t.drag(find.byType(Vista3D), const Offset(60, 20));
    await t.tap(find.byTooltip('Acercar'));
    await t.pump();
    c = StreamController<String>();
    await pide(t, 'azul', 'Cambiar');
    c.add('No puedo.');
    await c.close();
    await t.pump();
    await t.pump();
    expect(find.textContaining('no ha escrito nada'), findsOneWidget);
    expect(t.widget<Vista3D>(find.byType(Vista3D)).escena.piezas, hasLength(2));
    expect(t.takeException(), isNull);
  });

  testWidgets('parar conserva lo que ya se veía', (t) async {
    final c = StreamController<String>();
    await monta(t, Creacion.presentacion, () => c.stream, const Size(390, 844));
    await pide(t, 'x', 'Crear');
    c.add('título: A\nlámina: B\n- uno\n');
    await t.pump();
    await t.ensureVisible(find.text('Parar'));
    await t.tap(find.text('Parar'));
    await t.pump();
    await t.pump();
    expect(find.byType(LaminaVista), findsNWidgets(2));
    expect(find.text('Cambiar'), findsOneWidget);
  });
}
