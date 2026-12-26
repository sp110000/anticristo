#!/usr/bin/env python3
"""Banco de Flutter: tres apps nuevas y tres cambios en proyectos que ya existen.

  python3 tool/banco_flutter.py intelligence-code salida.json modelo.gguf [--tareas a,b]

Cada resultado se valida fuera del agente con `flutter analyze` (sin nada),
`flutter test` (las pruebas del proyecto y las reservadas) y `flutter build web`.
Las reservadas usan la app como una persona: buscan los textos que pide el
encargo, escriben, guardan, la cierran y la vuelven a abrir. No saben cómo está
hecha por dentro, así que sirven igual para otro agente.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

PUBSPEC = '''name: {n}
publish_to: none
version: 1.0.0+1

environment:
  sdk: ^3.3.0

dependencies:
  flutter:
    sdk: flutter

dev_dependencies:
  flutter_test:
    sdk: flutter

flutter:
  uses-material-design: true
'''
INDICE = '<!DOCTYPE html>\n<html>\n<head>\n  <base href="$FLUTTER_BASE_HREF">\n  <meta charset="UTF-8">\n</head>\n<body>\n  <script src="flutter_bootstrap.js" async></script>\n</body>\n</html>\n'

# Ayudas de las reservadas: el disco es de verdad, así que hay que dejarlo correr.
AYUDA = r'''
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/main.dart' as app;

Future<void> espera(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await t.pump(const Duration(milliseconds: 400));
  }
}

Future<void> abre(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.runAsync(() async => app.main());
  await espera(t);
}

Future<void> toca(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first, warnIfMissed: false);
  await espera(t);
}

Finder campo(String nombre) => find.byWidgetPredicate((w) =>
    w is TextField && ((w.decoration?.labelText ?? '') + (w.decoration?.hintText ?? '')).toLowerCase().contains(nombre));

Future<void> escribe(WidgetTester t, String nombre, String valor) async {
  await t.ensureVisible(campo(nombre).first);
  await t.enterText(campo(nombre).first, valor);
  await t.pump();
}
'''

APPS = {
    'flutter-calculadora': dict(
        nivel=1,
        objetivo='Crea en Flutter una calculadora. La lógica va en lib/calculadora.dart, con la función '
                 'double calcular(double a, String operador, double b) para los operadores +, -, * y /, que lanza '
                 'ArgumentError al dividir entre cero o si el operador no existe. La pantalla, en lib/main.dart, tiene '
                 'un botón por cada cifra del 0 al 9 y los botones +, -, *, /, = y C, y muestra el resultado.',
        reservadas={'test/reservada_test.dart': AYUDA + r'''
import '../lib/calculadora.dart';

void main() {
  test('calcula', () {
    expect(calcular(7, '+', 5), 12);
    expect(calcular(7, '-', 5), 2);
    expect(calcular(7, '*', 5), 35);
    expect(calcular(7, '/', 2), 3.5);
    expect(() => calcular(1, '/', 0), throwsArgumentError);
    expect(() => calcular(1, '?', 1), throwsArgumentError);
  });
  testWidgets('se usa', (t) async {
    t.view..physicalSize = const Size(420, 900)..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await abre(t);
    Finder boton(String s) => find.descendant(of: find.byWidgetPredicate((w) => w is ButtonStyleButton || w is InkWell || w is GestureDetector), matching: find.text(s));
    for (final b in ['1', '2', '+', '3', '=']) {
      await toca(t, boton(b));
    }
    expect(find.byWidgetPredicate((w) => w is Text && RegExp(r'(^|[^\d.])15(\.0+)?$').hasMatch(w.data ?? '')), findsWidgets);
    await toca(t, boton('C'));
    expect(find.byWidgetPredicate((w) => w is Text && RegExp(r'15(\.0+)?$').hasMatch(w.data ?? '')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
'''}),
    'flutter-crud': dict(
        nivel=2,
        objetivo='Crea en Flutter una app para gestionar un inventario de productos con nombre, cantidad, precio y '
                 'categoría. Se puede añadir (botón «Añadir»), editar, borrar y buscar, y los datos siguen ahí al '
                 'cerrar y volver a abrir la app. El formulario tiene un botón «Guardar».',
        reservadas={'test/reservada_test.dart': AYUDA + r'''
void main() {
  testWidgets('añade, guarda y sigue ahí al reabrir', (t) async {
    t.view..physicalSize = const Size(420, 900)..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await abre(t);
    await toca(t, find.textContaining('Añadir'));
    await escribe(t, 'nombre', 'Tornillo M4');
    await escribe(t, 'cantidad', '25');
    await escribe(t, 'precio', '3');
    if (campo('categor').evaluate().isNotEmpty) await escribe(t, 'categor', 'Ferretería');
    await toca(t, find.text('Guardar'));
    expect(find.textContaining('Tornillo M4'), findsWidgets);
    await abre(t);
    expect(find.textContaining('Tornillo M4'), findsWidgets, reason: 'no sigue ahí al reabrir');
    expect(t.takeException(), isNull);
  });
}
'''}),
    'flutter-historias': dict(
        nivel=3,
        objetivo='Crea en Flutter una app completa de historias clínicas con datos inventados. Guarda pacientes con '
                 'nombre, documento, fecha de nacimiento, teléfono y alergias, y las consultas de cada paciente con '
                 'fecha, motivo, diagnóstico y tratamiento. Tiene navegación entre pantallas, formularios con botones '
                 '«Añadir» y «Guardar», guarda los datos en el equipo y genera un informe en PDF de cada paciente.',
        reservadas={'test/reservada_test.dart': AYUDA + r'''
void main() {
  testWidgets('paciente, reapertura e informe en PDF', (t) async {
    t.view..physicalSize = const Size(420, 900)..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await abre(t);
    await toca(t, find.textContaining('Añadir'));
    await escribe(t, 'nombre', 'Ana Prueba');
    for (final (c, v) in [('documento', '12345'), ('nacimiento', '05/03/1990'), ('fono', '5550101'), ('alergia', 'Ninguna conocida')]) {
      expect(campo(c), findsWidgets, reason: 'falta el campo $c');
      await escribe(t, c, v);
    }
    await toca(t, find.text('Guardar'));
    expect(find.textContaining('Ana Prueba'), findsWidgets);
    await abre(t);
    expect(find.textContaining('Ana Prueba'), findsWidgets, reason: 'no sigue ahí al reabrir');
    await toca(t, find.textContaining('Ana Prueba'));
    expect(find.textContaining('Consulta'), findsWidgets);
    final pdf = find.byWidgetPredicate((w) => w is IconButton && (w.tooltip ?? '').contains('PDF') || w is Text && (w.data ?? '').contains('PDF'));
    expect(pdf, findsWidgets, reason: 'no hay cómo sacar el PDF');
    await toca(t, pdf);
    final hechos = await t.runAsync(() async => [
      await for (final f in Directory(Platform.environment['HOME']!).list(recursive: true, followLinks: false))
        if (f is File && f.path.endsWith('.pdf')) f
    ]);
    expect(hechos, isNotEmpty, reason: 'no ha creado el PDF');
    final texto = latin1.decode(await t.runAsync(() => hechos!.first.readAsBytes()) ?? const []);
    expect(texto, startsWith('%PDF-'));
    expect(texto.trimRight(), endsWith('%%EOF'));
    expect(t.takeException(), isNull);
  });
}
'''}),
}

_COMPRA = {
    'lib/carrito.dart': "class Articulo {\n  const Articulo(this.nombre, this.precio, {this.cantidad = 1});\n  final String nombre;\n  final double precio;\n  final int cantidad;\n}\n\nclass Carrito {\n  final List<Articulo> _articulos = [];\n\n  List<Articulo> get articulos => List.unmodifiable(_articulos);\n\n  void agregar(Articulo a) => _articulos.add(a);\n\n  double get total => _articulos.fold(0, (s, a) => s + a.precio);\n}\n",
    'lib/main.dart': "import 'package:flutter/material.dart';\n\nimport 'carrito.dart';\n\nvoid main() => runApp(MiApp(carrito: Carrito()..agregar(const Articulo('Pan', 2, cantidad: 3))..agregar(const Articulo('Leche', 1.5))));\n\nclass MiApp extends StatelessWidget {\n  const MiApp({super.key, required this.carrito});\n  final Carrito carrito;\n\n  @override\n  Widget build(BuildContext context) => MaterialApp(home: PantallaCarrito(carrito: carrito));\n}\n\nclass PantallaCarrito extends StatelessWidget {\n  const PantallaCarrito({super.key, required this.carrito});\n  final Carrito carrito;\n\n  @override\n  Widget build(BuildContext context) => Scaffold(\n    appBar: AppBar(title: const Text('Compra')),\n    body: ListView(\n      children: [\n        for (final a in carrito.articulos) ListTile(title: Text(a.nombre), trailing: Text('x${a.cantidad}')),\n      ],\n    ),\n    bottomNavigationBar: Padding(\n      padding: const EdgeInsets.all(16),\n      child: Text('Total: ${carrito.total.toStringAsFixed(2)}'),\n    ),\n  );\n}\n",
    'test/carrito_test.dart': "import 'package:flutter_test/flutter_test.dart';\nimport 'package:compra/carrito.dart';\n\nvoid main() {\n  test('suma los precios', () {\n    final c = Carrito()..agregar(const Articulo('Pan', 2))..agregar(const Articulo('Leche', 1.5));\n    expect(c.total, 3.5);\n    expect(c.articulos, hasLength(2));\n  });\n}\n",
}
_TAREAS = {
    'lib/tareas.dart': "class Tarea {\n  Tarea(this.texto, {this.hecha = false});\n  final String texto;\n  bool hecha;\n}\n\nclass ListaTareas {\n  final List<Tarea> _tareas = [];\n\n  List<Tarea> get todas => List.unmodifiable(_tareas);\n\n  void agregar(String texto) => _tareas.add(Tarea(texto));\n\n  void marcar(int i) => _tareas[i].hecha = !_tareas[i].hecha;\n}\n",
    'lib/main.dart': "import 'package:flutter/material.dart';\n\nimport 'tareas.dart';\n\nvoid main() => runApp(MaterialApp(home: PantallaTareas(lista: ListaTareas()..agregar('Comprar')..agregar('Estudiar'))));\n\nclass PantallaTareas extends StatefulWidget {\n  const PantallaTareas({super.key, required this.lista});\n  final ListaTareas lista;\n\n  @override\n  State<PantallaTareas> createState() => _PantallaTareasState();\n}\n\nclass _PantallaTareasState extends State<PantallaTareas> {\n  @override\n  Widget build(BuildContext context) => Scaffold(\n    appBar: AppBar(title: const Text('Tareas')),\n    body: ListView(\n      children: [\n        for (final (i, t) in widget.lista.todas.indexed)\n          CheckboxListTile(\n            title: Text(t.texto),\n            value: t.hecha,\n            onChanged: (_) => setState(() => widget.lista.marcar(i)),\n          ),\n      ],\n    ),\n  );\n}\n",
    'test/tareas_test.dart': "import 'package:flutter/material.dart';\nimport 'package:flutter_test/flutter_test.dart';\nimport 'package:tareas/main.dart';\nimport 'package:tareas/tareas.dart';\n\nvoid main() {\n  testWidgets('marca una tarea', (t) async {\n    final l = ListaTareas()..agregar('Comprar');\n    await t.pumpWidget(MaterialApp(home: PantallaTareas(lista: l)));\n    await t.tap(find.byType(CheckboxListTile));\n    await t.pump();\n    expect(l.todas.single.hecha, isTrue);\n  });\n}\n",
}
CAMBIOS = {
    'flutter-arregla': dict(
        nivel=0, paquete='compra', archivos=_COMPRA,
        objetivo='El total de la compra está mal: no tiene en cuenta la cantidad de cada artículo. Corrígelo.',
        reservadas={'test/reservada_test.dart': "import 'package:flutter_test/flutter_test.dart';\nimport 'package:compra/carrito.dart';\nimport 'package:compra/main.dart';\n\nvoid main() {\n  testWidgets('reservada', (t) async {\n    final c = Carrito()..agregar(const Articulo('Pan', 2, cantidad: 3))..agregar(const Articulo('Leche', 1.5));\n    expect(c.total, 7.5);\n    expect(Carrito().total, 0);\n    await t.pumpWidget(MiApp(carrito: c));\n    expect(find.text('Total: 7.50'), findsOneWidget);\n  });\n}\n"}),
    'flutter-metodo': dict(
        nivel=0, paquete='tareas', archivos=_TAREAS,
        objetivo='Añade a la clase ListaTareas un getter pendientes que devuelva solo las tareas que no están hechas, y un '
                 'método borrar(int i) que quite la tarea en esa posición.',
        reservadas={'test/reservada_test.dart': "import 'package:flutter_test/flutter_test.dart';\nimport 'package:tareas/tareas.dart';\n\nvoid main() {\n  test('reservada', () {\n    final l = ListaTareas()..agregar('a')..agregar('b')..agregar('c');\n    l.marcar(1);\n    expect(l.pendientes.map((t) => t.texto), ['a', 'c']);\n    l.borrar(0);\n    expect(l.todas.map((t) => t.texto), ['b', 'c']);\n    expect(l.pendientes, hasLength(1));\n  });\n}\n"}),
    'flutter-pantalla': dict(
        nivel=0, paquete='tareas', archivos=_TAREAS,
        objetivo='En la pantalla de tareas añade un botón flotante que abra un diálogo con un campo de texto y un botón '
                 '«Crear», que añade la tarea escrita a la lista. Una tarea vacía no se añade.',
        reservadas={'test/reservada_test.dart': "import 'package:flutter/material.dart';\nimport 'package:flutter_test/flutter_test.dart';\nimport 'package:tareas/main.dart';\nimport 'package:tareas/tareas.dart';\n\nvoid main() {\n  testWidgets('reservada', (t) async {\n    final l = ListaTareas()..agregar('Comprar');\n    await t.pumpWidget(MaterialApp(home: PantallaTareas(lista: l)));\n    await t.tap(find.byType(FloatingActionButton));\n    await t.pumpAndSettle();\n    await t.enterText(find.byType(TextField), 'Pintar');\n    await t.tap(find.text('Crear'));\n    await t.pumpAndSettle();\n    expect(l.todas.map((x) => x.texto), ['Comprar', 'Pintar']);\n    expect(find.text('Pintar'), findsOneWidget);\n    await t.tap(find.byType(FloatingActionButton));\n    await t.pumpAndSettle();\n    await t.tap(find.text('Crear'));\n    await t.pumpAndSettle();\n    expect(l.todas, hasLength(2));\n  });\n}\n"}),
}
TAREAS = {**APPS, **CAMBIOS}


def orden(cwd, args, limite, casa=None):
    env = dict(os.environ, CI='true', FLUTTER_SUPPRESS_ANALYTICS='true')
    if casa:
        env.setdefault('PUB_CACHE', str(Path.home() / '.pub-cache'))
        env.update(HOME=str(casa))
        env.pop('XDG_DATA_HOME', None)
    try:
        r = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=limite, env=env,
                           stdin=subprocess.DEVNULL, check=False)
        return r.returncode, re.sub(r'(?m)^.*(Woah!|strongly recommend|📎|^  /$).*\n', '', r.stdout + r.stderr)
    except subprocess.TimeoutExpired:
        return 124, 'tiempo agotado'


def prepara(nombre, raiz):
    """Proyecto de partida; vacío si la tarea es crear la app."""
    t = TAREAS[nombre]
    raiz.mkdir(parents=True, exist_ok=True)
    if 'archivos' in t:
        for f, s in {'pubspec.yaml': PUBSPEC.format(n=t['paquete']), 'web/index.html': INDICE, **t['archivos']}.items():
            (raiz / f).parent.mkdir(parents=True, exist_ok=True)
            (raiz / f).write_text(s)
        assert orden(raiz, ['flutter', 'pub', 'get', '--offline'], 120)[0] == 0, 'faltan paquetes de Flutter'


def valida(nombre, raiz, casa):
    """Lo mismo para cualquier agente: analizar, probar, reservadas y compilar."""
    t, out = TAREAS[nombre], {}
    if not (raiz / 'pubspec.yaml').exists():
        return dict(resuelta=False, motivo='no hay proyecto de Flutter')
    rc, s = orden(raiz, ['flutter', 'pub', 'get', '--offline'], 120)
    if rc:
        return dict(resuelta=False, motivo='dependencias que no están', fallo=s[-600:])
    for f, x in t.get('archivos', {}).items():
        if f.startswith('test/'):
            (raiz / f).write_text(x)
    rc, s = orden(raiz, ['flutter', 'analyze', '--no-pub'], 200)
    out['analyze'] = rc == 0
    if rc:
        out['fallo'] = s[-900:]
    if (raiz / 'test').exists() and list((raiz / 'test').rglob('*_test.dart')):
        rc, s = orden(raiz, ['flutter', 'test', '--no-pub', '--no-color', '-r', 'failures-only'], 300, casa)
        out['propias'] = rc == 0
        if rc:
            out.setdefault('fallo', s[-900:])
    out['regresion'] = bool(t.get('archivos')) and out.get('propias') is False
    shutil.rmtree(casa, ignore_errors=True)
    casa.mkdir()
    for f, x in t['reservadas'].items():
        (raiz / f).parent.mkdir(parents=True, exist_ok=True)
        (raiz / f).write_text(x)
    rc, s = orden(raiz, ['flutter', 'test', '--no-pub', '--no-color', '-r', 'failures-only', *t['reservadas']], 300, casa)
    out['reservadas'] = rc == 0
    if rc:
        out['fallo_reservadas'] = s[-1500:]
        out['build'] = None
    elif (raiz / 'web').exists():
        rc, s = orden(raiz, ['flutter', 'build', 'web', '--no-pub', '--no-web-resources-cdn'], 400)
        out['build'] = rc == 0
        if rc:
            out['fallo'] = s[-900:]
    else:
        out['build'] = False
        out.setdefault('fallo', 'sin carpeta web')
    falla = [k for k in ('analyze', 'propias', 'reservadas', 'build') if out.get(k) is False]
    return dict(out, resuelta=not falla, motivo='ok' if not falla else 'falla: ' + ', '.join(falla))


def evalua(cli, modelo, nombre, limite, registro, guarda=None):
    t = TAREAS[nombre]
    fila = dict(tarea=nombre, nivel=t['nivel'], modelo=Path(modelo).name)
    with tempfile.TemporaryDirectory(prefix='flutter-') as d:
        d = Path(d)
        raiz = d / 'app'
        prepara(nombre, raiz)
        ini = time.monotonic()
        rc, err = orden(raiz, [cli, 'task', modelo, t['objetivo'], '--patch', str(d / 'p.patch'), '--stats', str(d / 's.json')], limite)
        fila.update(segundos=round(time.monotonic() - ini, 1), salida=rc)
        registro.write_text(err)
        if (d / 's.json').exists():
            m = json.loads((d / 's.json').read_text())
            fila.update({k: m.get(k) for k in ('tokensGenerados', 'llamadas', 'ramMaxMb', 'verificado', 'duda', 'restauraciones')})
        if not (d / 'p.patch').exists() or not (d / 'p.patch').stat().st_size:
            return dict(fila, resuelta=False, motivo='tiempo agotado' if rc == 124 else 'sin parche')
        subprocess.run(['git', 'init', '-q'], cwd=raiz, check=True)
        r = subprocess.run(['git', 'apply', '--whitespace=nowarn', str(d / 'p.patch')], cwd=raiz, capture_output=True, text=True, check=False)
        if r.returncode:
            return dict(fila, resuelta=False, motivo='el parche no aplica: ' + r.stderr[:200])
        fila.update(valida(nombre, raiz, d / 'casa'))
        fila['falso_ok'] = bool(fila.get('verificado')) and not fila['resuelta']
        if guarda:
            shutil.rmtree(guarda / nombre, ignore_errors=True)
            shutil.copytree(raiz, guarda / nombre, ignore=shutil.ignore_patterns('.git', 'build', '.dart_tool'))
        return fila


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('cli')
    p.add_argument('salida', type=Path)
    p.add_argument('modelo')
    p.add_argument('--tareas', default=','.join(TAREAS))
    p.add_argument('--segundos', type=int, default=900)
    p.add_argument('--guarda', type=Path)
    a = p.parse_args()
    filas = []
    for n in a.tareas.split(','):
        r = evalua(str(Path(a.cli).resolve()), str(Path(a.modelo).resolve()), n, a.segundos,
                   a.salida.with_name(f'{a.salida.stem}-{n}.txt'), a.guarda)
        filas.append(r)
        print(json.dumps(r, ensure_ascii=False), flush=True)
        a.salida.write_text(json.dumps(filas, ensure_ascii=False, indent=1))
    print(f"{sum(f['resuelta'] for f in filas)}/{len(filas)}")
