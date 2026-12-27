import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/almacen_sesion.dart';
import 'package:vierordt/services/code/estudio.dart';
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

void main() {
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
