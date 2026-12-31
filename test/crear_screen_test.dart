import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/screens/crear_screen.dart';
import 'package:lili/widgets/crear/pase.dart';
import 'package:lili/services/crear/documento.dart';
import 'package:lili/services/crear/edicion.dart';
import 'package:lili/services/crear/hoja.dart';
import 'package:lili/widgets/crear/editor_documento.dart';
import 'package:lili/widgets/crear/editor_hoja.dart';
import 'package:lili/widgets/inicio_acciones.dart';
import 'package:lili/widgets/vista_3d.dart';

void main() {
  final peticiones = <String>[];
  Future<void> monta(
      WidgetTester t, Creacion que, Stream<String> Function() da, Size s,
      [double letra = 1]) async {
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
    await t.enterText(find.byKey(const ValueKey('encargo')), texto);
    await t.pump();
    await t.ensureVisible(find.text(boton));
    await t.tap(find.text(boton));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  for (final (s, letra) in [
    (const Size(360, 740), 1.6),
    (const Size(1280, 800), 1.0)
  ]) {
    testWidgets(
        'presentación: se crea, se presenta con el teclado y se cambia · $s',
        (t) async {
      await monta(
          t,
          Creacion.presentacion,
          () => Stream.value(
              'título: Agua\nlámina: Ciclo\n- Llueve\nnotas: Hola\nlámina: Mar\n- Sal\n'),
          s,
          letra);
      await pide(t, 'El agua', 'Crear');
      expect(peticiones.single, 'El agua');
      expect(find.byType(LaminaVista), findsNWidgets(3));
      await t.ensureVisible(find.widgetWithText(FilledButton, 'Presentar'));
      await t.tap(find.widgetWithText(FilledButton, 'Presentar'));
      await t.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      await t.tap(find.widgetWithText(TextButton, 'Notas'));
      await t.pump();
      expect(find.text('Hola'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await pide(t, 'más corta', 'Cambiar');
      expect(peticiones.last,
          allOf(contains('lámina: Ciclo'), contains('más corta')));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
      '3D: se ve mientras llega, se gira, y lo que no se entiende no borra lo hecho',
      (t) async {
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

  testWidgets(
      'hoja: en blanco, se escribe con el teclado, calcula y se deshace',
      (t) async {
    await monta(
        t, Creacion.hoja, () => const Stream.empty(), const Size(1100, 800));
    String? portapapeles;
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (m) async {
      if (m.method == 'Clipboard.setData') {
        portapapeles = (m.arguments as Map)['text'] as String;
      }
      return m.method == 'Clipboard.getData' ? {'text': portapapeles} : null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await t.tap(find.text('Empezar en blanco'));
    await t.pump();
    final barra = find.byKey(const ValueKey('celda'));
    EditorHojaState e() => t.state(find.byType(EditorHoja));
    Hoja h() => t.widget<EditorHoja>(find.byType(EditorHoja)).hoja;
    Future<void> toca(int f, int c) async {
      await t.tapAt(e().centroDe(f, c), kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 400));
    }

    Future<void> tecla(LogicalKeyboardKey k,
        {bool ctrl = false, bool may = false}) async {
      if (ctrl) await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (may) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyEvent(k);
      if (may) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      if (ctrl) await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump();
      await t.pump();
    }

    Future<void> pon(String x) async {
      await t.enterText(barra, x);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
      await t.pump();
    }

    await toca(0, 1);
    for (final x in ['Precio', '2,50 €', '4 €']) {
      await pon(x);
    }
    // Tocar una celda mientras se escribe una fórmula pone su nombre.
    await t.enterText(barra, '=B2+');
    await toca(2, 1);
    expect(t.widget<TextField>(barra).controller!.text, '=B2+B3');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    await t.pump();
    expect(h().visto(3, 1), '6,50 €');
    // Elegir varias con el teclado: el pie dice cuánto suman, y la negrita va a todas.
    await toca(1, 1);
    await tecla(LogicalKeyboardKey.arrowDown, may: true);
    expect(e().seleccion.texto, 'B2:B3');
    expect(find.textContaining('Suma: 6,50 €'), findsOneWidget);
    await t.tap(find.byTooltip('Negrita'));
    await t.pump();
    expect(h().formato(2, 1).letra.esNegrita, isTrue);
    await tecla(LogicalKeyboardKey.keyC, ctrl: true);
    await toca(1, 2);
    await tecla(LogicalKeyboardKey.keyV, ctrl: true);
    await t.pumpAndSettle();
    expect(h().visto(2, 2), '4 €');
    // Lo copiado en otro programa entra en sus celdas.
    portapapeles = 'a\tb\n1\t2\n';
    await toca(5, 0);
    await tecla(LogicalKeyboardKey.keyV, ctrl: true);
    await t.pumpAndSettle();
    expect(h().valor(6, 1), 2.0);
    await toca(2, 2);
    await tecla(LogicalKeyboardKey.delete);
    expect(h().visto(2, 2), '');
    // Quitar una fila que se usa.
    await toca(1, 1);
    await t.tap(find.text('Editar'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Borrar las filas elegidas'));
    await t.pumpAndSettle();
    await t.tap(find.text('Borrar las filas elegidas'));
    await t.pumpAndSettle();
    expect(h().visto(2, 1), '#¡REF!');
    await t.tap(find.byTooltip('Deshacer'));
    await t.pump();
    expect(h().visto(3, 1), '6,50 €');
    await t.tap(find.byTooltip('Rehacer'));
    await t.pump();
    expect(h().visto(2, 1), '#¡REF!');
    // Arrastrar elige; otra hoja, y volver.
    final g =
        await t.startGesture(e().centroDe(0, 0), kind: PointerDeviceKind.mouse);
    await g.moveTo(e().centroDe(3, 2));
    await g.up();
    await t.pump();
    expect(e().seleccion.texto, 'A1:C4');
    await t.tap(find.byTooltip('Hoja nueva'));
    await t.pump();
    expect(h().usada, isNull);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'documento: se escribe, Intro parte, negrita, y salir sin guardar pregunta',
      (t) async {
    await monta(
        t,
        Creacion.documento,
        () => Stream.value(
            '# Carta\n\nHola Ana\n\n- uno\n\n| a | b |\n|---|---|\n| 1 | 2 |\n'),
        const Size(360, 740),
        1.4);
    await pide(t, 'una carta', 'Crear');
    Documento d() =>
        t.widget<EditorDocumento>(find.byType(EditorDocumento)).documento;
    EditorDocumentoState e() => t.state(find.byType(EditorDocumento));
    final campo = find.byKey(const ValueKey('escritura'));
    TextEditingController c() => t.widget<TextField>(campo).controller!;
    Future<void> teclea(String x) async {
      final v = c().value;
      t.testTextInput.updateEditingValue(TextEditingValue(
          text: v.selection.textBefore(v.text) +
              x +
              v.selection.textAfter(v.text),
          selection:
              TextSelection.collapsed(offset: v.selection.start + x.length)));
      await t.pump();
      await t.pump();
    }

    expect(d().guion, contains('Hola Ana'));
    await t.tapAt(e().puntoDe(const Sitio(1, 4)));
    await t.pump(const Duration(milliseconds: 500));
    expect(e().edicion.cursor, const Sitio(1, 4));
    await teclea('\n');
    await teclea('Q');
    expect(
        d().parrafos.map((p) => p.texto).take(3), ['Carta', 'Hola', 'Q Ana']);
    // Sin nada elegido, la negrita vale para lo siguiente.
    await t.tap(find.byTooltip('Negrita'));
    await t.pump();
    await teclea('é');
    expect(d().parrafos[2].rico.marcado, 'Q**é** Ana');
    // Borrar al principio junta con el anterior, también desde un teclado de pantalla.
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await t.pump();
    t.testTextInput.updateEditingValue(const TextEditingValue(
        text: 'Qé Ana', selection: TextSelection.collapsed(offset: 0)));
    await t.pump();
    await t.pump();
    expect(d().parrafos[1].texto, 'HolaQé Ana');
    // Elegir varios párrafos con el teclado y escribir encima.
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();
    expect(e().edicion.b.p, 2);
    await teclea('X');
    expect(d().parrafos[1].texto, startsWith('HolaX'));
    // En la tabla.
    final tabla = d().parrafos.indexWhere((p) => p.tabla != null);
    await t.tapAt(e().puntoDe(Sitio(tabla, 1, 1, 0)));
    await t.pump(const Duration(milliseconds: 500));
    await teclea('5');
    expect(d().parrafos[tabla].tabla!.filas[1][0].rico.texto, '15');
    expect(find.text('Tabla'), findsWidgets);
    await t.tap(find.byTooltip('Deshacer'));
    await t.pump();
    expect(d().parrafos.length, greaterThan(3));
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.maybePop();
    await t.pumpAndSettle();
    expect(find.text('No está guardado'), findsOneWidget);
    await t.tap(find.text('Quedarme'));
    await t.pumpAndSettle();
    expect(find.byType(EditorDocumento), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('un cambio cortado no estropea lo que había', (t) async {
    var guion = 'columnas: A | B\nfila: 1 | 2\nfila: 3 | 4\n';
    var corta = false;
    t.view.physicalSize = const Size(900, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: CrearScreen(
            que: Creacion.hoja,
            escritor: (_, __, uso) {
              uso.truncated = corta;
              return Stream.value(guion);
            })));
    await pide(t, 'x', 'Crear');
    corta = true;
    guion = 'columnas: A | B\nfila: 9 | 9\n';
    await pide(t, 'y', 'Cambiar');
    expect(t.widget<EditorHoja>(find.byType(EditorHoja)).hoja.celdas.tabla,
        hasLength(3));
    expect(find.textContaining('no se ha tocado nada'), findsOneWidget);
  });

  test('todo lo que se puede crear está en el inicio con su nombre', () {
    for (final que in Creacion.values) {
      expect(ideasInicio[que.nombre]?.icono, que.icono);
    }
  });
}
