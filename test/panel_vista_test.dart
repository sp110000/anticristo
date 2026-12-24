// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// La pestaña «Vista previa» ejecutando de verdad un programa del proyecto.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/almacen_sesion.dart';
import 'package:vierordt/services/code/estudio.dart';
import 'package:vierordt/services/code/lanzador.dart';
import 'package:vierordt/widgets/code/panel_vista.dart';

class _Memoria implements AlmacenSesion {
  @override
  Future<String?> leer(String clave) async => null;
  @override
  Future<bool> escribir(String clave, String? texto) async => true;
}

void main() {
  Future<Estudio> montar(WidgetTester t, Map<String, String> f, List<String> pedido) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(500, 800);
    addTearDown(t.view.reset);
    final e = Estudio(almacen: _Memoria());
    addTearDown(e.dispose);
    await e.abrirArchivos(f);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
                listenable: e, builder: (_, __) => PanelVista(estudio: e, alPedir: pedido.add)))));
    return e;
  }

  Future<void> hasta(WidgetTester t, bool Function() c) async {
    for (var i = 0; i < 300 && !c(); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
    }
    expect(c(), isTrue);
  }

  testWidgets('ejecuta, conversa con el programa y lleva el error al agente', (t) async {
    final pedido = <String>[];
    final e = await montar(t, {
      'main.py': "n = input('Nombre: ')\nprint('Hola', n)\nraise SystemExit(1 / 0)\n"
    }, pedido);
    expect(e.arranques.first.archivo, 'main.py');
    expect(find.text('Ver'), findsOneWidget);
    await t.runAsync(() => e.ver(e.arranques.first));
    await t.pump();
    await hasta(t, () => e.ejecucion?.salida.contains('Nombre:') ?? false);
    await t.enterText(find.byType(TextField), 'Ñandú');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await hasta(t, () => e.ejecucion?.viva == false);
    await t.pump();
    expect(e.ejecucion!.salida, allOf(contains('Hola Ñandú'), contains('ZeroDivisionError')));
    expect(t.takeException(), isNull);
    await t.tap(find.text('Pedir al agente que lo corrija'));
    expect(pedido.single, allOf(contains('@main.py'), contains('ZeroDivisionError')));
    await t.pump(const Duration(seconds: 1));
  }, skip: !Lanzador.disponible);

  testWidgets('sin nada que ejecutar, dice qué hacer', (t) async {
    await montar(t, {'notas.txt': 'hola'}, []);
    expect(find.textContaining('No encuentro por dónde arranca').evaluate().length +
        find.textContaining('se pueden ver páginas web').evaluate().length, 1);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1));
  });
}
