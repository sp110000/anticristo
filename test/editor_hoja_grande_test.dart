// El editor de Hojas de cálculo por toda la hoja: la última celda, columnas enteras y la barra.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/crear/formula.dart';
import 'package:lili/services/crear/hoja.dart';
import 'package:lili/services/crear/libro.dart';
import 'package:lili/widgets/crear/editor_hoja.dart';

void main() {
  for (final ancho in [390.0, 1280.0]) {
    testWidgets('por toda la hoja, a $ancho', (t) async {
      t.view.physicalSize = Size(ancho, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var libro = Libro([
        Hoja('x', [
          for (var i = 1; i <= 100; i++) ['$i', 'b']
        ])
      ]);
      final con = GlobalKey<EditorHojaState>();
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: StatefulBuilder(
                  builder: (_, pon) => EditorHoja(
                      libro: libro,
                      key: con,
                      alCambiar: (l) => pon(() => libro = l))))));
      await t.pump();
      EditorHojaState e() => con.currentState!;
      Future<void> tecla(LogicalKeyboardKey k, {bool ctrl = false}) async {
        if (ctrl) await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await t.sendKeyEvent(k);
        if (ctrl) await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await t.pump();
        await t.pump();
      }

      Future<void> toca(Offset p) async {
        await t.tapAt(p, kind: PointerDeviceKind.mouse);
        await t.pump(const Duration(milliseconds: 400));
      }

      final caja = t.getRect(find.byType(CustomPaint).last);
      expect(caja.isEmpty, isFalse);
      await toca(e().centroDe(0, 0));
      // Ctrl y las flechas: el final de los datos, y después el de la hoja.
      await tecla(LogicalKeyboardKey.arrowDown, ctrl: true);
      expect(e().seleccion.texto, 'A100');
      await tecla(LogicalKeyboardKey.arrowDown, ctrl: true);
      expect(e().seleccion.texto, 'A1048576');
      await tecla(LogicalKeyboardKey.arrowRight, ctrl: true);
      expect(e().seleccion.texto, 'XFD1048576');
      // Está a la vista: se toca, y se escribe.
      await toca(e().centroDe(maxFilasHoja - 2, maxColumnasHoja - 1));
      expect(e().seleccion.texto, 'XFD1048575');
      await t.enterText(find.byKey(const ValueKey('celda')), '=SUMA(A:A)');
      await tecla(LogicalKeyboardKey.arrowDown);
      expect(libro.hoja.valor(maxFilasHoja - 2, maxColumnasHoja - 1), 5050.0);
      await tecla(LogicalKeyboardKey.arrowUp, ctrl: true);
      await tecla(LogicalKeyboardKey.home, ctrl: true);
      expect(e().seleccion.texto, 'A1');
      // Una columna entera desde su letra: se suma y toma formato hasta el final.
      final arriba = e().centroDe(0, 1);
      await toca(Offset(arriba.dx, arriba.dy - 27));
      expect(e().seleccion.nombre, 'B:B');
      expect(find.textContaining('Celdas: 100'), findsOneWidget);
      await tecla(LogicalKeyboardKey.keyB, ctrl: true);
      expect(libro.hoja.formato(maxFilasHoja - 1, 1).letra.esNegrita, isTrue);
      await tecla(LogicalKeyboardKey.delete);
      expect(libro.hoja.texto(50, 1), '');
      expect(libro.hoja.texto(50, 0), '51');
      expect(t.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  }

  testWidgets('la hoja sigue al desplazarse', (t) async {
    var libro = Libro.vacio();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
                builder: (_, pon) => EditorHoja(
                    libro: libro, alCambiar: (l) => pon(() => libro = l))))));
    final p = t
        .state<ScrollableState>(find.byWidgetPredicate((w) =>
            w is Scrollable &&
            w.axisDirection == AxisDirection.down &&
            w.controller != null))
        .position;
    final antes = p.maxScrollExtent;
    for (var i = 0; i < 40; i++) {
      p.jumpTo(p.maxScrollExtent);
      await t.pump();
      await t.pump();
    }
    expect(p.maxScrollExtent, greaterThan(antes * 100));
    expect(p.pixels, closeTo(maxFilasHoja * 28.0, 2000));
    expect(t.takeException(), isNull);
  });
}
