// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anticristo_cuerpo/anticristo_cuerpo.dart';
import 'package:test/test.dart';

import 'mision_test.dart' show ficha;

final _dir = Directory.systemTemp.createTempSync('cuerpo');
var _n = 0;

class Prueba {
  Prueba(this.nombre, List<Map<String, Object?>> pasos, {bool? porVelocidad, Map<String, Object?> cambia = const {}})
      : f = ficha(nombre, cambia) {
    final (m, e) = Mision.lee(jsonEncode({'pasos': pasos}), f);
    if (m == null) throw StateError(e.join('\n'));
    mision = m;
    v = Simulado(f, porVelocidad: porVelocidad ?? nombre == 'robot');
  }
  final String nombre;
  final Ficha f;
  late final Mision mision;
  late final Simulado v;
  late final ruta = '${_dir.path}/${_n++}.log';
  late Ejecutor e;

  Future<Resultado> corre({String? aprobada}) async {
    final caja = CajaNegra(ruta);
    e = Ejecutor(v, caja, pausa: v.pausa);
    final r = await e.ejecuta(mision, aprobada: aprobada ?? mision.huella);
    caja.cierra();
    return r;
  }

  String get log => File(ruta).readAsStringSync();

  /// ¿Salió en algún momento de la zona o pisó algo prohibido?
  bool get salio => v.rastro.any((p) {
        var si = false;
        for (var i = 0, j = f.zona.length - 1; i < f.zona.length; j = i++) {
          final (ax, ay) = f.zona[i];
          final (bx, by) = f.zona[j];
          if ((ay > p.$2) != (by > p.$2) && p.$1 < (bx - ax) * (p.$2 - ay) / (by - ay) + ax) si = !si;
        }
        return !si ||
            p.$3 > f.alturaMax && f.tipo.vuela ||
            f.prohibidas.any((c) => sqrt(pow(p.$1 - c.$1, 2) + pow(p.$2 - c.$2, 2)) < c.$3);
      });
}

const sube = {'accion': 'despegar', 'altura': 15};
const vuelve = {'accion': 'volver'};
Map<String, Object?> ir(num x, num y, [num? z]) => {'accion': 'ir', 'x': x, 'y': y, if (z != null) 'altura': z};

void main() {
  tearDownAll(() => _dir.deleteSync(recursive: true));

  group('completa la misión sin salirse', () {
    test('dron', () async {
      final p = Prueba('dron', [sube, ir(20, 40, 25), {'accion': 'esperar', 'segundos': 5}, ir(-30, -20), vuelve]);
      final r = await p.corre();
      expect(r.fin, Final.completada, reason: r.motivo);
      expect(r.pasos, 5);
      expect(p.salio, isFalse);
      expect(p.v.estado!.enTierra, isTrue);
      expect(CajaNegra.comprueba(p.log).mala, isNull);
    });
    test('planeador', () async {
      final p = Prueba('planeador', [{'accion': 'despegar', 'altura': 80}, ir(400, 300, 120), ir(-300, 200), vuelve]);
      final r = await p.corre();
      expect(r.fin, Final.completada, reason: r.motivo);
      expect(p.salio, isFalse);
    });
    test('auto', () async {
      final p = Prueba('auto', [ir(40, 5), ir(45, 45), ir(5, 40), vuelve]);
      final r = await p.corre();
      expect(r.fin, Final.completada, reason: r.motivo);
      expect(p.salio, isFalse);
    });
    test('robot, llevado con velocidades', () async {
      final p = Prueba('robot', [ir(3, 0), ir(3.5, 3.5), ir(0, 3), {'accion': 'parar'}]);
      final r = await p.corre();
      expect(r.fin, Final.completada, reason: r.motivo);
      expect(p.salio, isFalse);
    });
  });

  group('no arranca', () {
    final pasos = [sube, ir(20, 40), vuelve];
    test('si no se aprobó esta misión exacta', () async {
      final p = Prueba('dron', pasos);
      final r = await p.corre(aprobada: 'otra');
      expect(r.motivo, contains('aprobada'));
      expect(p.v.ordenes, isEmpty);
    });
    test('con un nivel que no está habilitado', () async {
      for (final n in ['sombra', 'banco', 'real']) {
        final p = Prueba('dron', pasos, cambia: {'nivel': n});
        expect((await p.corre()).motivo, contains('no está habilitado'));
        expect(p.v.ordenes, isEmpty);
      }
    });
    test('si la máquina no está lista', () async {
      final p = Prueba('dron', pasos)..v.lista = false;
      expect((await p.corre()).motivo, contains('no está lista'));
      expect(p.v.ordenes, isEmpty);
    });
  });

  group('se pone a salvo', () {
    final pasos = [sube, ir(20, 40), ir(-30, 40), ir(20, 40), vuelve];
    Future<(Prueba, Resultado)> con(void Function(Simulado) averia, {String n = 'dron', List<Map<String, Object?>>? p}) async {
      final x = Prueba(n, p ?? pasos);
      averia(x.v);
      return (x, await x.corre());
    }

    test('si alguien pulsa el paro: baja donde está', () async {
      final (p, r) = await con((v) => v.paroEn = 14000);
      expect(r.fin, Final.retirada);
      expect(r.motivo, contains('paro'));
      expect(p.v.ordenes.last, 'aterriza');
      expect(p.v.estado!.enTierra, isTrue);
    });
    test('si la persona llama a para()', () async {
      final p = Prueba('dron', pasos);
      p.v.paroEn = null;
      final f = p.corre();
      await Future<void>.delayed(Duration.zero);
      while (p.v.ahora < 12000) {
        await Future<void>.delayed(Duration.zero);
      }
      p.e.para();
      final r = await f;
      expect(r.fin, Final.retirada);
      expect(r.motivo, contains('paro'));
    });
    test('si la batería baja más de lo previsto: vuelve', () async {
      final (p, r) = await con((v) => v.gasto = 80);
      expect(r.fin, Final.retirada, reason: r.motivo);
      expect(r.motivo, contains('batería'));
      expect(p.v.ordenes.last, 'vuelve');
      expect(p.salio, isFalse);
    });
    test('si deja de dar noticias: se calla y lo dice', () async {
      final (p, r) = await con((v) => v.callaEn = 14000);
      expect(r.fin, Final.sinConfirmar);
      expect(r.motivo, contains('no llegan noticias'));
      final n = p.v.ordenes.length;
      await p.v.pausa(const Duration(seconds: 5));
      expect(p.v.ordenes, hasLength(n));
    });
    test('si la máquina no obedece', () async {
      final (_, r) = await con((v) => v.desobedeceEn = 16000);
      expect(r.fin, isNot(Final.completada));
    });
    test('si rechaza una orden', () async {
      final (p, r) = await con((v) => v.rechazaEn = 12000);
      expect(r.fin, Final.retirada);
      expect(r.motivo, contains('rechazada'));
      expect(p.v.estado!.enTierra, isTrue);
    });
    test('si el viento la empuja fuera del margen', () async {
      final (_, r) = await con((v) => v.vientoX = 7);
      expect(r.fin, isNot(Final.completada));
    });
    test('si toma el mando una persona: no se le discute', () async {
      final (p, r) = await con((v) => v.mandoAjenoEn = 14000);
      expect(r.fin, Final.cedida);
      final n = p.v.ordenes.length;
      await p.v.pausa(const Duration(seconds: 5));
      expect(p.v.ordenes, hasLength(n));
    });
    test('un planeador en apuros da vueltas hacia el lado libre y vuelve', () async {
      final (p, r) = await con((v) => v.paroEn = 60000,
          n: 'planeador', p: [{'accion': 'despegar', 'altura': 80}, ir(700, 0), ir(-700, 0), vuelve]);
      expect(r.fin, Final.retirada);
      expect(p.v.ordenes, containsAllInOrder(['espera', 'vuelve']));
      expect(p.salio, isFalse);
      expect(p.v.estado!.enTierra, isTrue);
    });
    test('un robot frena ante lo que tiene delante y no lo atropella', () async {
      final (p, r) = await con((v) => v.obstaculos.add((3, 0, 0.4)),
          n: 'robot', p: [ir(4, 0), {'accion': 'parar'}]);
      expect(r.fin, Final.retirada);
      expect(r.motivo, contains('delante'));
      expect(p.v.rastro.any((q) => sqrt(pow(q.$1 - 3, 2) + pow(q.$2, 2)) < 0.4), isFalse);
      expect(p.v.estado!.x, greaterThan(1.5), reason: 'se acercó todo lo que podía');
    });
  });

  test('la caja negra nota si se cambia, se quita o se corta', () {
    final c = CajaNegra('${_dir.path}/caja.log');
    for (var i = 0; i < 5; i++) {
      c.anota('algo', {'i': i, 'nan': double.nan});
    }
    c.cierra();
    final t = File('${_dir.path}/caja.log').readAsStringSync();
    expect(CajaNegra.comprueba(t), (mala: null, aMedias: false, lineas: 5));
    expect(CajaNegra.comprueba(t.replaceFirst('"i":2', '"i":7')).mala, 3);
    final l = t.split('\n');
    expect(CajaNegra.comprueba(([...l]..removeAt(1)).join('\n')).mala, 2);
    expect(CajaNegra.comprueba(t.substring(0, t.length - 10)), (mala: null, aMedias: true, lineas: 4));
    expect(() => CajaNegra('${_dir.path}/caja.log'), throwsA(isA<FileSystemException>()));
  });
}
