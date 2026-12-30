// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// Code en teléfono y tableta: qué se ve en cada ancho y con el teclado abierto.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/app_colors.dart';
import 'package:vierordt/screens/code_screen.dart';
import 'package:vierordt/services/code/almacen_sesion.dart';
import 'package:vierordt/services/code/estudio.dart';

class _Memoria implements AlmacenSesion {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<bool> escribir(String clave, String? texto) async {
    texto == null ? datos.remove(clave) : datos[clave] = texto;
    return true;
  }
}

void main() {
  Future<Estudio> montar(WidgetTester t, Size s) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = s;
    addTearDown(t.view.reset);
    final e = Estudio(almacen: _Memoria());
    addTearDown(e.dispose);
    await e.abrirArchivos({
      'src/suma.js': '${'// línea\n' * 40}module.exports = (a, b) => a + b;\n',
      'test/suma.test.js': "require('../src/suma');\n",
    });
    e.abrirArchivo('src/suma.js');
    await t.pumpWidget(MaterialApp(theme: AppColors.oscuro ? ThemeData.dark() : ThemeData.light(), home: CodeScreen(estudio: e)));
    await t.pump();
    return e;
  }

  testWidgets('Code sin proyecto permite cancelar y luego cerrar la sesión', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1012, 636);
    addTearDown(t.view.reset);
    final e = Estudio(almacen: _Memoria());
    addTearDown(e.dispose);
    await t.pumpWidget(MaterialApp(home: CodeScreen(estudio: e)));
    e.anotar(TipoMensaje.persona, 'Pregunta sin proyecto');
    await t.pump();
    expect(find.text('Nueva sesión'), findsOneWidget);
    for (final cancelar in [true, false]) {
      await t.tap(find.text('Cerrar sesión').first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text(cancelar ? 'Cancelar' : 'Cerrar sesión').last);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(e.mensajes.isEmpty, !cancelar);
      expect(t.takeException(), isNull);
    }
    expect(find.text('Abre un proyecto'), findsOneWidget);
  });

  testWidgets('Nueva sesión conserva la edición y descarta solo el diálogo', (t) async {
    final e = await montar(t, const Size(390, 844));
    e.editar('src/suma.js', 'module.exports = () => 3;');
    e.anotar(TipoMensaje.paso, 'Consulta previa');
    await t.pump();
    await t.tap(find.byTooltip('Nueva sesión'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Empezar'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(e.mensajes, isEmpty);
    expect(e.files!.contents('src/suma.js'), 'module.exports = () => 3;');
    expect(e.hayCambios, isTrue);
    expect(t.takeException(), isNull);
  });

  for (final oscuro in [false, true]) {
    testWidgets('Code: volver al proyecto desde el encabezado, oscuro=$oscuro', (t) async {
      final previo = AppColors.oscuro;
      addTearDown(() => AppColors.oscuro = previo);
      AppColors.oscuro = oscuro;
      final e = await montar(t, const Size(390, 844));
      await t.tap(find.text('Vista').first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text(e.repo!.nombre).first);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byTooltip('Nuevo archivo'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('teléfono: cinco pestañas y el teclado deja ver lo escrito', (t) async {
    await montar(t, const Size(360, 740));
    for (final p in ['Proyecto', 'Editor', 'Agente', 'Cambios', 'Vista']) {
      await t.tap(find.text(p).first);
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull, reason: p);
    }
    await t.tap(find.text('Agente').first);
    await t.pump();
    final campo = find.byType(TextField).last;
    await t.tap(campo);
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.pump();
    await t.enterText(campo, 'Cambia la suma\n' * 5);
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    expect(t.getRect(campo).bottom, lessThanOrEqualTo(740 - 320));
    expect(t.getRect(find.byTooltip('Ejecutar agente')).bottom, lessThanOrEqualTo(740 - 320));
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('teléfono: el editor se encoge con el teclado y se puede editar', (t) async {
    final e = await montar(t, const Size(360, 740));
    await t.tap(find.text('Editor').first);
    await t.pump();
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.pump();
    final editor = find.byType(EditableText).first;
    // La ventana de desplazamiento exterior, no el campo (que mide lo que el texto).
    final ventana = find.ancestor(of: editor, matching: find.byType(Scrollable)).last;
    expect(t.getRect(ventana).bottom, lessThanOrEqualTo(740 - 320));
    // Con el cursor en la última línea, esa línea queda a la vista.
    await t.showKeyboard(editor);
    final c = t.widget<EditableText>(editor).controller;
    t.testTextInput.updateEditingValue(TextEditingValue(
        text: '${c.text}// fin', selection: TextSelection.collapsed(offset: c.text.length + 6)));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100)); // desplazamiento animado
    }
    final r = t.state<EditableTextState>(editor).renderEditable;
    final caret = r.localToGlobal(r.getLocalRectForCaret(
        TextPosition(offset: c.text.length)).bottomLeft);
    expect(caret.dy, lessThanOrEqualTo(740 - 320));
    await t.enterText(editor, 'module.exports = 1;\n');
    await t.pump(const Duration(seconds: 1));
    expect(e.files!.contents('src/suma.js'), 'module.exports = 1;\n');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1)); // vence el guardado diferido
  });

  testWidgets('teléfono: terminal con teclado y consulta sin enviar', (t) async {
    final e = await montar(t, const Size(360, 740));
    await t.tap(find.byTooltip('Abrir terminal'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    final campo = find.byKey(const ValueKey('orden-code'));
    await t.enterText(campo, 'read src/suma.js:41');
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    expect(t.getRect(campo).bottom, lessThanOrEqualTo(420));
    await t.tap(find.byTooltip('Ejecutar orden'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    expect(e.consola.last, contains('41: module.exports'));
    await t.tap(find.byTooltip('Preparar consulta al agente'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    expect(e.borrador, contains('module.exports'));
    expect(e.ocupado, isFalse);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('tableta: consola integrada y comandos recientes', (t) async {
    final e = await montar(t, const Size(820, 1180));
    await t.tap(find.text('Consola'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    final campo = find.byKey(const ValueKey('orden-code'));
    await t.enterText(campo, 'status');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    expect(e.historialTerminal, ['status']);
    expect(e.consola.last, contains('Sin cambios'));
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('la cola se abre desde el panel de agente y conserva el editor', (t) async {
    final e = await montar(t, const Size(820, 1180));
    await t.tap(find.byTooltip('Opciones del agente'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.ensureVisible(find.text('Cola de tareas'));
    await t.tap(find.text('Cola de tareas'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    await t.enterText(find.byType(TextFormField).last, 'Mejora @src/suma.js');
    await t.tap(find.byTooltip('Añadir a la cola'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(e.pendientes, ['Mejora @src/suma.js']);
    expect(e.activo, 'src/suma.js');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('especialistas opcionales y resultados plegables en el agente', (t) async {
    final e = await montar(t, const Size(820, 1180));
    expect(e.segundaOpinion, isFalse);
    await t.tap(find.byTooltip('Opciones del agente'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Revisión por especialistas'));
    await t.pump();
    expect(e.segundaOpinion, isTrue);
    Navigator.pop(t.element(find.text('Revisión por especialistas')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    e.anotar(TipoMensaje.paso, 'Especialista · Compatibilidad\nRevisa el valor nulo');
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Especialista · Compatibilidad'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Revisa el valor nulo'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('tableta: proyecto o editor junto al agente', (t) async {
    await montar(t, const Size(820, 1180));
    await t.tap(find.text('Editor').first);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Ejecutar agente'), findsOneWidget);
    expect(find.byType(EditableText), findsAtLeastNWidgets(2));
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1)); // vence el guardado diferido
  });
}
