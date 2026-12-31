import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/code/almacen_sesion.dart';
import 'package:lili/services/code/estudio.dart';
import 'package:lili/services/code/js_local.dart';
import 'package:lili/services/code/repository.dart';

class _Memoria implements AlmacenSesion {
  final d = <String, String>{};
  bool llena = false;
  @override
  Future<String?> leer(String k) async => d[k];
  @override
  Future<bool> escribir(String k, String? t) async {
    if (llena && t != null) return false;
    t == null ? d.remove(k) : d[k] = t;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('el resultado del PC no verifica la copia y se puede cancelar', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    addTearDown(e.dispose);
    await e.abrirArchivos({'x.js': 'const x = 1;'});
    await e.pruebaExterna((_) async => (passed: true, output: 'informe privado'));
    expect(e.verificado, isFalse);
    expect(e.consola.last, contains('informe privado'));
    await e.guardarSesion();
    expect(m.d['sesion'], isNot(contains('informe privado')));
    final activa = e.pruebaExterna((corte) async {
      await corte;
      return (passed: true, output: 'respuesta tardía');
    });
    expect(e.bloqueado, isTrue);
    e.detener();
    await activa;
    expect(e.bloqueado, isFalse);
    expect(e.consola.last, contains('Cancelada'));
    expect(e.consola.last, isNot(contains('respuesta tardía')));
  });

  test('terminal: trabaja en la copia, limita comandos y separa sesiones', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    addTearDown(e.dispose);
    const ruta = 'src/con espacio.js';
    await e.abrirArchivos({ruta: 'const a = 1;\nconst b = 2;\n'});
    await e.terminal('ls src');
    expect(e.consola.last, contains(ruta));
    expect(e.editar(ruta, 'const a = 1;\nconst b = 7;\n'), isTrue);
    await e.terminal('read $ruta:2');
    expect(e.consola.last, contains('2: const b = 7;'));
    await e.terminal('search b = 7');
    expect(e.consola.last, contains('$ruta:2'));
    await e.terminal('diff $ruta');
    expect(e.consola.last, contains('+const b = 7;'));
    expect(e.repo!.original(ruta), contains('b = 2'));
    await e.terminal('git status');
    expect(e.consola.last, contains('carpeta local'));
    await e.terminal('git commit');
    expect(e.consola.last, contains('Usa git status'));
    await e.terminal('write $ruta');
    expect(e.consola.last, contains('Orden no disponible'));
    expect(e.files!.contents(ruta), contains('b = 7'));
    await e.terminal('test');
    expect(e.consola.last, contains('No hay pruebas'));
    expect(e.verificado, isFalse);
    await e.terminal('search solo-en-terminal');
    await e.guardarSesion();
    expect(m.d['sesion'], isNot(contains('solo-en-terminal')));
    await e.abrirArchivos({'otro.js':'const x = 1;'});
    expect(e.historialTerminal, isEmpty);
    expect(e.consola, isEmpty);
    await e.terminal('status');
    await e.terminal('clear');
    expect(e.historialTerminal, isEmpty);
    expect(e.consola, isEmpty);
  });

  test('misma etiqueta, proyectos separados y memoria opcional tras reabrir', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    await e.abrirArchivos({'a.js': 'uno', 'b.js': 'dos'});
    await e.repo!.remember('Solo para el primero');
    await e.abrirArchivos({'a.js': 'otro', 'b.js': 'dos'});
    expect(await e.verMemoria(), isEmpty);
    await e.abrirArchivos({'b.js': 'dos', 'a.js': 'uno'});
    expect(e.memoria, contains('Solo para el primero'));
    await e.guardarSesion();
    e.dispose();
    final f = Estudio(almacen: m);
    expect(await f.recuperar(), isTrue);
    expect(f.usarMemoria, isTrue);
    expect(f.memoria, contains('Solo para el primero'));
    await f.cambiarMemoria(false);
    await f.guardarSesion();
    f.dispose();
    final g = Estudio(almacen: m);
    expect(await g.recuperar(), isTrue);
    expect(g.usarMemoria, isFalse);
    expect(g.memoria, isEmpty);
    g.dispose();
  });

  test('eliminar el chat de Code no deja copia y conserva los cambios', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    await e.abrirArchivos({'a.js': 'uno'});
    e.editar('a.js', 'uno cambiado');
    e.mensajes.add(const MensajeCode(TipoMensaje.persona, 'un secreto'));
    await e.guardarSesion();
    expect(m.d.values.join(), contains('un secreto'));
    e.eliminarChat();
    await e.guardarSesion();
    await pumpEventQueue();
    expect(e.mensajes, isEmpty);
    expect(e.files!.contents('a.js'), 'uno cambiado');
    expect(await e.sesiones(), isEmpty);
    expect(m.d.values.join(), isNot(contains('un secreto')));
    e.dispose();
  });

  test('varias sesiones: cerrar no pierde nada y se vuelve a cada una', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    await e.abrirArchivos({'a.js': 'uno'});
    e.editar('a.js', 'uno cambiado');
    e.mensajes.add(const MensajeCode(TipoMensaje.persona, 'Primer encargo'));
    await e.abrirArchivos({'b.js': 'dos'});
    e.mensajes.add(const MensajeCode(TipoMensaje.persona, 'Segundo encargo'));
    e.editar('b.js', 'dos cambiado');
    e.nuevaSesion();
    expect(e.files!.contents('b.js'), 'dos cambiado');
    await pumpEventQueue();
    var l = await e.sesiones();
    expect([for (final s in l) (s.titulo, s.pendientes)], [('Segundo encargo', 0), ('Primer encargo', 1)]);

    expect(await e.abrirSesion(l.last.id), isTrue);
    expect(e.files!.contents('a.js'), 'uno cambiado');
    expect(e.repo!.original('a.js'), 'uno');
    expect(e.mensajes.first.texto, 'Primer encargo');
    l = await e.sesiones();
    expect(l.first.pendientes, 1, reason: 'la que estaba abierta se aparta con sus cambios');

    await e.cerrar();
    expect(await e.abrirSesion((await e.sesiones()).first.id), isTrue);
    expect(e.files!.contents('a.js'), 'uno cambiado');
    for (final s in await e.sesiones()) {
      await e.borrarSesion(s.id);
    }
    expect(m.d.keys.where((k) => RegExp(r'-\d{10}').hasMatch(k) && m.d[k] != null), isEmpty);
    // Las limpias se podan; las que tienen cambios, nunca.
    for (var i = 0; i < 16; i++) {
      await e.abrirArchivos({'c.js': '$i'});
      e.mensajes.add(MensajeCode(TipoMensaje.persona, 'n$i'));
      if (i < 3) e.editar('c.js', 'x$i');
    }
    l = await e.sesiones();
    expect(l.where((s) => s.pendientes > 0), hasLength(4));
    expect(l.length, lessThanOrEqualTo(16));
    e.dispose();
  });

  test('si no cabe la sesión abierta, no se abre otra ni se cierra', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    await e.abrirArchivos({'a.js': 'uno'});
    e.mensajes.add(const MensajeCode(TipoMensaje.persona, 'La otra'));
    await e.abrirArchivos({'b.js': 'dos'});
    e.editar('b.js', 'dos cambiado');
    final otra = (await e.sesiones()).single.id;
    m.llena = true;
    expect(await e.abrirSesion(otra), isFalse);
    await e.abrirArchivos({'c.js': 'tres'});
    expect(await e.cerrar(), isFalse);
    expect(e.files!.contents('b.js'), 'dos cambiado');
    expect(e.mensajes.where((x) => x.texto.contains('No hay sitio')), hasLength(2));
    expect(await e.cerrar(descartar: true), isTrue);
    expect(e.repo, isNull);
    expect(m.d.keys.where((k) => k.startsWith('sesion-')), ['sesion-$otra']);
    e.dispose();
  });

  test('una sesión de la 1.24.5 se recupera', () async {
    final m = _Memoria();
    m.d['base'] = jsonEncode({'a.js': '1', 'b.js': '2'});
    m.d['sesion'] = jsonEncode({
      'nombre': 'Archivos', 'raiz': null, 'cambios': {'a.js': '1b', 'n.js': '3'}, 'creados': ['n.js'],
      'antes': {'a.js': '1'}, 'conflictos': <String, String>{}, 'abiertos': ['a.js'], 'activo': 'a.js',
      'mensajes': [{'t': 'persona', 'x': 'hola'}], 'consola': <String>[], 'modo': 'programar', 'borrador': 'b',
      'interrumpida': null, 'verificado': false, 'duda': true, 'evidencia': ['e'],
    });
    final e = Estudio(almacen: m);
    expect(await e.recuperar(), isTrue);
    expect(e.files!.contents('a.js'), '1b');
    expect(e.files!.created, {'n.js'});
    expect((e.duda, e.aFondo, e.mensajes.single.texto), (true, true, 'hola'));
    e.dispose();
  });

  test('editar, deshacer, rechazar un fragmento y recuperar la sesión', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    await e.nuevo('demo');
    e.abrirArchivo('src/index.js');
    final antes = e.files!.contents('src/index.js');
    expect(e.editar('src/index.js', '$antes// uno\n'), isTrue);
    e.deshacer();
    expect(e.files!.contents('src/index.js'), antes);
    e.rehacer();
    expect(e.files!.contents('src/index.js'), endsWith('// uno\n'));
    e.crear('src/otro.js');
    expect(e.activo, 'src/otro.js');
    e.interrumpida = 'algo';
    await e.guardarSesion();
    e.dispose();

    final f = Estudio(almacen: m);
    expect(await f.recuperar(), isTrue);
    expect(f.files!.contents('src/index.js'), endsWith('// uno\n'));
    expect(f.abiertos, ['src/index.js', 'src/otro.js']);
    expect(f.interrumpida, 'algo');
    f.dispose();
  });

  test('un cambio externo en disco no se pisa al recuperar', () async {
    if (!LocalRepo.supported) return;
    final dir = Directory.systemTemp.createTempSync('estudio-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = File('${dir.path}/a.js')..writeAsStringSync('1\n');
    File('${dir.path}/b.js').writeAsStringSync('1\n');
    final m = _Memoria();
    final e = Estudio(almacen: m);
    await e.abrirCarpeta(dir.path);
    e.editar('a.js', 'mío\n');
    e.editar('b.js', 'mío\n');
    await e.guardarSesion();
    e.dispose();
    a.writeAsStringSync('de otra persona\n');

    final f = Estudio(almacen: m);
    await f.recuperar();
    expect(f.files!.contents('a.js'), 'de otra persona\n');
    expect(f.conflictos, {'a.js': 'mío\n'});
    expect(f.files!.contents('b.js'), 'mío\n');
    // Sin verificar no se guarda salvo decisión expresa.
    expect(await f.guardar(), isFalse);
    expect(File('${dir.path}/b.js').readAsStringSync(), '1\n');
    expect(await f.guardar(sinVerificar: true), isTrue);
    expect(File('${dir.path}/b.js').readAsStringSync(), 'mío\n');
    expect(a.readAsStringSync(), 'de otra persona\n');
    f.dispose();
  });

  test('un proyecto nuevo se puede probar y editarlo invalida la prueba', () async {
    final e = Estudio(almacen: _Memoria());
    await e.nuevo('demo');
    await e.probar();
    expect(e.verificado, isTrue, reason: e.consola.join());
    e.editar('src/index.js', 'module.exports = {};\n');
    expect(e.verificado, isFalse);
    await e.probar();
    expect(e.verificado, isFalse);
    e.dispose();
  }, skip: !JsLocal.disponible);
}
