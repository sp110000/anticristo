import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/crear/presentacion.dart';
import 'package:lili/widgets/crear/editor_presentacion.dart';
import 'package:lili/widgets/crear/pase.dart';

const raton = PointerDeviceKind.mouse;

void main() {
  late Presentacion p;
  Future<EditorPresentacionState> monta(WidgetTester t, Presentacion de,
      [Size s = const Size(1200, 850)]) async {
    p = de;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = s;
    addTearDown(t.view.reset);
    String? copiado;
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (m) async {
      if (m.method == 'Clipboard.setData') {
        copiado = (m.arguments as Map)['text'] as String?;
      }
      return m.method == 'Clipboard.getData' ? {'text': copiado} : null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
                builder: (_, pon) => EditorPresentacion(
                    presentacion: p,
                    alCambiar: (n, {tecleo = false}) => pon(() => p = n))))));
    await t.pump();
    return t.state(find.byType(EditorPresentacion));
  }

  Future<void> toca(WidgetTester t, Offset o) async {
    await t.tapAt(o, kind: raton);
    await t.pump();
    await t.pump(const Duration(milliseconds: 450));
  }

  Future<void> arrastra(WidgetTester t, Offset a, Offset b) async {
    final g = await t.startGesture(a, kind: raton);
    for (var i = 1; i <= 8; i++) {
      await g.moveTo(Offset.lerp(a, b, i / 8)!);
      await t.pump();
    }
    await g.up();
    await t.pump();
  }

  Future<void> orden(WidgetTester t, String menu, String texto,
      [String? dentro]) async {
    await t.tap(find.text(menu).first);
    await t.pumpAndSettle();
    await t.tap(find.text(texto).last);
    await t.pumpAndSettle();
    if (dentro != null) {
      await t.tap(find.text(dentro).last);
      await t.pumpAndSettle();
    }
  }

  Presentacion con(List<Pieza> piezas) => Presentacion([
        Lamina(piezas, diseno: Diseno.vacia),
      ]);
  Pieza forma(double x, double y, {double giro = 0, int grupo = 0}) =>
      Pieza(x, y, 200, 100,
          forma: FormaPieza.rect,
          relleno: const Fondo(0x336699),
          giro: giro,
          grupo: grupo,
          texto: [Parrafo(TipoParrafo.texto, 'Hola')]);

  testWidgets('se elige, se mueve, se agranda, se gira y se borra', (t) async {
    final e = await monta(t, con([forma(100, 100)]));
    await toca(t, e.puntoDe(200, 150));
    expect(e.elegidas, {0});
    await arrastra(t, e.puntoDe(150, 120), e.puntoDe(230, 173));
    var x = p.laminas[0].piezas[0];
    expect(x.x, closeTo(180, 1));
    expect(x.y, closeTo(153, 1));
    await arrastra(t, e.puntoDe(380, 253), e.puntoDe(440, 303));
    x = p.laminas[0].piezas[0];
    expect((x.x.round(), x.w.round(), x.h.round()), (180, 260, 150));
    // Girar: el tirador de arriba, a la derecha del centro.
    final k = (e.puntoDe(100, 0) - e.puntoDe(0, 0)).dx / 100;
    await arrastra(t, e.puntoDe(310, 153 - 26 / k), e.puntoDe(600, 228));
    expect(p.laminas[0].piezas[0].giro, 90);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(p.laminas[0].piezas[0].x, closeTo(181, .5));
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pump();
    expect(p.laminas[0].piezas, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('se pega al centro de la lámina', (t) async {
    final e = await monta(t, con([forma(100, 100)]));
    await arrastra(t, e.puntoDe(120, 110), e.puntoDe(403, 233));
    final x = p.laminas[0].piezas[0];
    expect((x.x.round(), x.y.round()), (380, 220));
  });

  testWidgets('se escribe en un hueco, con formato, y se sale con Escape',
      (t) async {
    final e = await monta(t, Presentacion.vacia());
    final titulo = p.laminas[0].piezas[0];
    await toca(t, e.puntoDe(titulo.x + titulo.w / 2, titulo.y + titulo.h / 2));
    expect(e.edicion, isNotNull);
    // En el navegador con lector de pantalla se escribe en este nodo.
    expect(
        t
            .getSemantics(find.descendant(
                of: find.byKey(const ValueKey('escritura')),
                matching: find.byType(EditableText)))
            .flagsCollection
            .isTextField,
        isTrue);
    t.testTextInput.enterText('Los volcanes');
    await t.pump();
    expect(p.laminas[0].titulo, 'Los volcanes');
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(e.edicion!.textoElegido, 'Los volcanes');
    await t.tap(find.byTooltip('Cursiva'));
    await t.pump();
    expect(p.laminas[0].piezas[0].texto.first.rico.tramos.single.letra.cursiva,
        isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(e.edicion, isNull);
    expect(e.elegidas, {0});
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('insertar, copiar, agrupar, ordenar, alinear y animar',
      (t) async {
    final e = await monta(t, con([forma(60, 60)]));
    await orden(t, 'Insertar', 'Forma', 'Elipse');
    expect(p.laminas[0].piezas.last.forma, FormaPieza.elipse);
    expect(e.elegidas, {1});
    await orden(t, 'Objeto', 'Orden', 'Llevar al fondo');
    expect(p.laminas[0].piezas.first.forma, FormaPieza.elipse);
    expect(e.elegidas, {0});
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyC);
    await t.sendKeyEvent(LogicalKeyboardKey.keyV);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(p.laminas[0].piezas, hasLength(3));
    expect(e.elegidas, {0, 1, 2});
    await orden(t, 'Objeto', 'Alinear entre sí', 'A la izquierda');
    expect({for (final x in p.laminas[0].piezas) x.x}, {60});
    await orden(t, 'Objeto', 'Agrupar');
    expect({for (final x in p.laminas[0].piezas) x.grupo}, {1});
    await toca(t, e.puntoDe(950, 530));
    expect(e.elegidas, isEmpty);
    await toca(t, e.puntoDe(70, 70));
    expect(e.elegidas, {0, 1, 2});
    await orden(
        t, 'Presentar', 'Cómo aparece lo elegido', Entrada.funde.nombre);
    expect(p.laminas[0].pasos, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('láminas: nueva, duplicar, mover, ocultar y borrar', (t) async {
    final e = await monta(t, Presentacion.vacia());
    await orden(t, 'Lámina', 'Nueva', Diseno.columnas.nombre);
    expect((p.laminas.length, e.lamina), (2, 1));
    expect(p.laminas[1].diseno, Diseno.columnas);
    await orden(t, 'Lámina', 'Duplicar la lámina');
    await orden(t, 'Lámina', 'No enseñarla al presentar');
    expect([for (final l in p.laminas) l.oculta], [false, false, true]);
    await orden(t, 'Lámina', 'Pasarla antes');
    expect(e.lamina, 1);
    expect([for (final l in p.laminas) l.oculta], [false, true, false]);
    await t.enterText(find.byKey(const ValueKey('notas')), 'Saludar');
    expect(p.laminas[1].notas, 'Saludar');
    await t.tap(find.byTooltip('Borrar la lámina'));
    await t.pump();
    expect(p.laminas, hasLength(2));
    await orden(t, 'Lámina', 'Medidas', 'Clásica, 4:3');
    expect(p.ancho, 720);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('tabla: se escribe en una celda y se añade una fila', (t) async {
    final e = await monta(t, con(const []));
    await orden(t, 'Insertar', 'Tabla…');
    await t.tap(find.text('Aceptar'));
    await t.pumpAndSettle();
    final x = p.laminas[0].piezas.single;
    expect(x.tabla!.filas, hasLength(3));
    await toca(t, e.puntoDe(x.x + 20, x.y + 10));
    expect(e.edicion!.cursor.enCelda, isTrue);
    t.testTextInput.enterText('Mes');
    await t.pump();
    expect(p.laminas[0].piezas.single.tabla!.filas[0][0].rico.texto, 'Mes');
    await orden(t, 'Tabla', 'Fila debajo');
    final y = p.laminas[0].piezas.single;
    expect(y.tabla!.filas, hasLength(4));
    expect(y.h, greaterThan(x.h));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('un submenú abierto al pasar el ratón no se cierra al pulsarlo',
      (t) async {
    await monta(t, Presentacion.vacia());
    await t.tap(find.text('Insertar'));
    await t.pumpAndSettle();
    final g = await t.createGesture(kind: raton);
    await g.addPointer(location: const Offset(900, 700));
    await g.moveTo(t.getCenter(find.text('Forma').last));
    await t.pumpAndSettle();
    expect(find.text('Elipse'), findsOneWidget);
    await g.down(t.getCenter(find.text('Forma').last));
    await g.up();
    await t.pumpAndSettle();
    await t.tap(find.text('Elipse'));
    await t.pumpAndSettle();
    expect(p.laminas[0].piezas.last.forma, FormaPieza.elipse);
    expect(find.text('Elipse'), findsNothing);
  });

  testWidgets('presentar: por toques, salta las ocultas y transita', (t) async {
    await t.pumpWidget(MaterialApp(
        home: Pase(Presentacion([
      Lamina([
        forma(0, 0),
        forma(300, 200).con(entrada: Entrada.funde, turno: 1),
        forma(600, 300).con(entrada: Entrada.sube, turno: 2)
      ], diseno: Diseno.vacia),
      Lamina([forma(0, 0)], diseno: Diseno.vacia, oculta: true),
      for (final x in Transicion.values)
        Lamina([forma(0, 0)], diseno: Diseno.vacia, transicion: x),
      Lamina([forma(9, 9)], diseno: Diseno.vacia, segundos: 2),
      Lamina([forma(9, 9)], diseno: Diseno.vacia),
    ]))));
    Future<void> sigue() async {
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(t.takeException(), isNull);
      await t.pumpAndSettle();
    }

    expect(find.text('1 / 10'), findsOneWidget);
    await sigue();
    await sigue();
    expect(find.text('1 / 10'), findsOneWidget);
    await sigue();
    expect(find.text('3 / 10'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await sigue();
    }
    expect(find.text('9 / 10'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(find.text('10 / 10'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('presentar tapa también lo que hay fuera del navegador interior',
      (t) async {
    await t.pumpWidget(MaterialApp(
        home: Row(children: [
      const Text('Menú'),
      Expanded(
          child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (c) => TextButton(
                      onPressed: () => presentar(c, Presentacion.vacia(), 0),
                      child: const Text('Ya')))))
    ])));
    await t.tap(find.text('Ya'));
    await t.pumpAndSettle();
    expect(find.text('Menú').hitTestable(), findsNothing);
    await t.tap(find.byTooltip('Cerrar'));
    await t.pumpAndSettle();
    expect(find.text('Ya').hitTestable(), findsOneWidget);
  });

  testWidgets('cabe en un teléfono, también tumbado y con teclado', (t) async {
    for (final s in const [Size(360, 700), Size(740, 300), Size(360, 240)]) {
      await monta(t, Presentacion.vacia(), s);
      expect(t.takeException(), isNull, reason: '$s');
      await t.pumpWidget(const SizedBox());
    }
  });
}
