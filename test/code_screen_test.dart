// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// Pantalla de Code en escritorio: cambiar de proyecto y respetar la reserva.
import 'dart:io';

import 'package:file_picker/src/platform/file_picker_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/screens/code_screen.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/uso_modelo.dart';

class _Selector extends FilePickerPlatform {
  _Selector(this.rutas);
  final List<String> rutas;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async =>
      rutas.removeAt(0);
}

void main() {
  if (!LocalRepo.supported) return;
  late Directory uno;
  late Directory dos;

  setUp(() {
    uno = Directory.systemTemp.createTempSync('code-uno-');
    dos = Directory.systemTemp.createTempSync('code-dos-');
    File('${uno.path}/a.py').writeAsStringSync('a = 1');
    File('${dos.path}/b.py').writeAsStringSync('b = 1');
    File('${dos.path}/c.py').writeAsStringSync('c = 1');
    FilePickerPlatform.instance = _Selector([uno.path, dos.path]);
  });
  tearDown(() {
    uno.deleteSync(recursive: true);
    dos.deleteSync(recursive: true);
  });

  Future<void> pulsarYEsperar(WidgetTester t, String boton, Finder f) async {
    await t.ensureVisible(find.text(boton));
    await t.tap(find.text(boton));
    for (var i = 0; i < 50 && f.evaluate().isEmpty; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
    }
    expect(f, findsOneWidget);
  }

  testWidgets('cerrar un proyecto permite abrir otro', (t) async {
    t.view.physicalSize = const Size(1200, 3000);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: CodeScreen()));

    final cerrar = find.text('Cerrar proyecto');
    expect(cerrar, findsNothing);
    await pulsarYEsperar(t, 'Abrir repositorio', cerrar);
    expect(find.text('Abrir repositorio'), findsNothing);

    await pulsarYEsperar(
        t, 'Cerrar proyecto', find.text('Abrir repositorio'));
    expect(cerrar, findsNothing);

    await pulsarYEsperar(t, 'Abrir repositorio', cerrar);
    await t.tap(find.text('Mapa del proyecto'));
    await t.pumpAndSettle();
    expect(find.text('b.py'), findsOneWidget);
    expect(find.text('a.py'), findsNothing);
  });

  testWidgets('no arranca el agente si el chat tiene el modelo', (t) async {
    final uso = ModelManager.instance.uso..ocupar(UsuarioModelo.chat);
    addTearDown(() => uso.liberar(UsuarioModelo.chat));
    await t.pumpWidget(const MaterialApp(home: CodeScreen()));
    await t.enterText(find.byType(TextField), 'tarea');
    await t.tap(find.byTooltip('Ejecutar agente'));
    await t.pump();
    expect(find.textContaining('El chat está usando el modelo'), findsOneWidget);
    expect(uso.titular, UsuarioModelo.chat);
  });

  testWidgets('libera el modelo aunque la tarea falle', (t) async {
    await t.pumpWidget(const MaterialApp(home: CodeScreen()));
    await t.enterText(find.byType(TextField), 'tarea');
    await t.tap(find.byTooltip('Ejecutar agente'));
    await t.pumpAndSettle();
    expect(find.textContaining('No se completó la tarea'), findsOneWidget);
    expect(ModelManager.instance.uso.titular, isNull);
  });
}
