import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/almacen_sesion.dart';
import 'package:vierordt/services/code/estudio.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/repository.dart';

class _Memoria implements AlmacenSesion {
  final d = <String, String>{};
  @override
  Future<String?> leer(String k) async => d[k];
  @override
  Future<bool> escribir(String k, String? t) async {
    t == null ? d.remove(k) : d[k] = t;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _RepoCola extends MemoryRepo {
  _RepoCola() : super({
    'lib/iva.dart': 'int iva() {\n  return 7;\n}\n',
    'lib/otro.dart': 'int otro() {\n  return 8;\n}\n',
    'test/run.dart': 'if (iva() != 19) throw StateError("iva");\n'
        'if (otro() != 25) throw StateError("otro");\n',
  });
  int ejecuciones = 0;
  bool rechazarFinal = false;
  @override
  bool get puedeProbar => true;
  @override
  bool get canTest => true;
  @override
  Future<TestResult> test() async {
    ejecuciones++;
    if (files.contents('lib/iva.dart').contains('return 7;')) {
      return (passed: false, output: 'expected 19, got 7');
    }
    if (rechazarFinal && ejecuciones >= 4) return (passed: false, output: 'prueba inestable');
    return (passed: true, output: 'OK');
  }
}

void main() {
  for (final inestable in [false, true]) {
    test('la cola contrasta cada paso sin cargar GGUF · inestable=$inestable', () async {
      final e = Estudio(almacen: _Memoria());
      addTearDown(e.dispose);
      final repo = _RepoCola()..rechazarFinal = inestable;
      e.repo = repo;
      e.borrador = 'sin enviar';
      e.encolar('Corrige la prueba en @lib/iva.dart');
      await e.ejecutarCola();
      expect(e.borrador, 'sin enviar');
      expect(e.bloqueado, isFalse);
      expect(e.medicion.llamadas, 0);
      expect(repo.files.contents('lib/iva.dart'), contains('return 19;'),
          reason: e.mensajes.map((m) => m.texto).join('\n'));
      expect(repo.original('lib/iva.dart'), contains('return 7;'));
      expect(repo.ejecuciones, greaterThanOrEqualTo(4), reason: e.mensajes.map((m) => m.texto).join('\n'));
      expect(e.verificado, !inestable);
      expect(e.pendientes.isNotEmpty, inestable);
    });
  }

  test('cola persiste sin arrancar y se detiene sin ejecutor', () async {
    final m = _Memoria();
    final e = Estudio(almacen: m);
    addTearDown(e.dispose);
    await e.abrirArchivos({'fn.dart': 'int a() => 9;'});
    await e.terminal('queue add Corrige @fn.dart');
    expect(e.encolar('segunda'), isTrue);
    expect(e.encolar('dos\nlíneas'), isFalse);
    await e.ejecutarCola();
    expect(e.pendientes.length, 2);
    expect(e.files!.modified, isEmpty);
    e.exigirAnalisis = true;
    await e.guardarSesion();
    final f = Estudio(almacen: m);
    addTearDown(f.dispose);
    expect(await f.recuperar(), isTrue);
    expect(f.pendientes, ['Corrige @fn.dart', 'segunda']);
    expect(f.exigirAnalisis, isTrue);
    await f.terminal('queue drop');
    expect(f.pendientes, ['segunda']);
    f.nuevaSesion();
    expect(f.pendientes, isEmpty);
  });

  test('variantes en RAM conservan archivos nuevos, permiten deshacer e invalidan pruebas', () async {
    final e = Estudio(almacen: _Memoria());
    addTearDown(e.dispose);
    await e.abrirArchivos({'x.js': 'const x = 1;'});
    await e.terminal('snapshot base');
    e.crear('y.js');
    expect(e.editar('x.js', 'const x = 2;'), isTrue);
    await e.terminal('snapshot idea');
    e.verificado = true;
    await e.terminal('restore base');
    expect(e.verificado, isFalse);
    expect(e.files!.names, ['x.js']);
    expect(e.files!.modified, isEmpty);
    e.deshacer();
    expect(e.files!.created, contains('y.js'));
    await e.terminal('restore base');
    await e.terminal('restore idea');
    expect(e.files!.contents('x.js'), contains('2'));
    expect(e.repo!.original('x.js'), contains('1'));
    await e.terminal('review');
    expect(e.consola.last, contains('Alcance estimado'));
    await e.abrirArchivos({'otro.dart': ''});
    await e.terminal('restore idea');
    expect(e.files!.names, ['otro.dart']);
  });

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
