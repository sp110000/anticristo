// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';

import 'package:anticristo_cuerpo/anticristo_cuerpo.dart';
import 'package:test/test.dart';

Ficha ficha(String n, [Map<String, Object?> cambia = const {}]) => Ficha.deJson({
      ...jsonDecode(File('fichas/$n.json').readAsStringSync()) as Map<String, Object?>,
      ...cambia,
    });

(Mision?, List<String>) lee(String n, List<Map<String, Object?>> pasos, {double bateria = 1}) =>
    Mision.lee(jsonEncode({'pasos': pasos}), ficha(n), bateria: bateria);

void main() {
  const sube = {'accion': 'despegar', 'altura': 15};
  const vuelve = {'accion': 'volver'};
  Map<String, Object?> ir(num x, num y, [num? z, num? v]) =>
      {'accion': 'ir', 'x': x, 'y': y, if (z != null) 'altura': z, if (v != null) 'velocidad': v};

  test('las cuatro fichas de ejemplo valen', () {
    for (final n in ['dron', 'planeador', 'auto', 'robot']) {
      expect(ficha(n).tipo.name, n);
    }
  });

  test('el nivel decide a quién se habla, también si un día se sube', () {
    String? con(String nivel, String equipo, bool firmado, Nivel maximo) =>
        ficha('dron', {'nivel': nivel}).prohibeConectar(equipo, firmado: firmado, maximo: maximo);
    expect(nivelMaximo, Nivel.simulador, reason: 'lo publicado no mueve máquinas de verdad');
    expect(con('simulador', '127.0.0.1', false, Nivel.simulador), isNull);
    for (final e in ['192.168.1.5', 'localhost.ejemplo.com', '0.0.0.0', '']) {
      expect(con('simulador', e, true, Nivel.real), contains('simulador'), reason: e);
    }
    for (final n in ['sombra', 'banco', 'real']) {
      expect(con(n, '127.0.0.1', true, Nivel.simulador), contains('no está habilitado'));
    }
    expect(con('real', '127.0.0.1', true, Nivel.banco), contains('no está habilitado'));
    expect(con('banco', '192.168.1.5', false, Nivel.real), contains('firmadas'));
    expect(con('banco', '192.168.1.5', true, Nivel.banco), isNull);
    // En sombra no se manda nada, esté como esté lo demás.
    expect(con('sombra', '127.0.0.1', true, Nivel.real), contains('no se envía nada'));
    expect(ficha('dron', {'nivel': 'sombra'}).prohibeMover(maximo: Nivel.real), contains('no se envía nada'));
  });

  test('una ficha con algo raro no se usa', () {
    for (final c in <Map<String, Object?>>[
      {'nivel': 'loquesea'},
      {'tipo': 'submarino'},
      {'velocidad_max': 0},
      {'velocidad_max': '8'},
      {'velocidad': 20},
      {'altura_min': 50},
      {'margen': null},
      {'zona': [[0, 0], [1, 1]]},
      {'zona': [[0, 0], [1, 'a'], [2, 2]]},
      {'inventado': 1},
      {'version': 2},
    ]) {
      expect(() => ficha('dron', c), throwsA(isA<FichaInvalida>()), reason: '$c');
    }
    expect(() => ficha('auto', {'velocidad_sin_sensor': -1}), throwsA(isA<FichaInvalida>()));
    expect(() => ficha('planeador', {'radio_giro': 0}), throwsA(isA<FichaInvalida>()));
  });

  test('una zona que se cruza la rechaza el guardián', () {
    final (m, e) = Mision.lee(jsonEncode({'pasos': [sube, vuelve]}),
        ficha('dron', {'zona': [[-60, -60], [90, 80], [90, -60], [-60, 80]]}));
    expect(m, isNull);
    expect(e.single, contains('se cruza'));
  });

  test('misión correcta', () {
    final (m, e) = lee('dron', [sube, ir(20, 30), {'accion': 'esperar', 'segundos': 5}, vuelve]);
    expect(e, isEmpty);
    expect(m!.pasos, hasLength(4));
    expect((m.pasos[1] as Ir).altura, 15, reason: 'sin altura, sigue a la que iba');
    expect((m.pasos[1] as Ir).velocidad, 5);
    expect(m.metros, closeTo(72.1, 0.1));
    expect(m.resumen, contains('Ir a 20 m al este y 30 m al norte'));
  });

  test('cada fallo dice en qué paso y por qué', () {
    void falla(String n, List<Map<String, Object?>> p, String texto, {double bateria = 1}) {
      final (m, e) = lee(n, p, bateria: bateria);
      expect(m, isNull, reason: texto);
      expect(e.join('\n'), contains(texto));
    }

    falla('dron', [ir(1, 1), vuelve], 'despegar');
    falla('dron', [sube, ir(1, 1)], 'último paso');
    falla('dron', [sube, vuelve, ir(1, 1), vuelve], 'no puede haber pasos detrás');
    falla('dron', [sube, ir(200, 0), vuelve], 'Paso 2');
    falla('dron', [sube, ir(80, 0), vuelve], 'zona permitida'); // cruza el círculo prohibido
    falla('dron', [sube, ir(40, 30), ir(70, 0), vuelve], 'rodeen'); // vuelta por encima
    falla('dron', [sube, ir(10, 10, 80), vuelve], '«altura» es 80');
    falla('dron', [sube, ir(10, 10, 20, 30), vuelve], '«velocidad» es 30');
    falla('dron', [{'accion': 'despegar', 'altura': 900}, vuelve], '«altura» es 900');
    falla('dron', [sube, {'accion': 'soltar_carga'}, vuelve], 'soltar_carga');
    falla('dron', [sube, {...ir(1, 1), 'motores': 100}, vuelve], 'sobra «motores»');
    falla('dron', [sube, {'accion': 'ir', 'x': 'diez', 'y': 1}, vuelve], 'falta «x»');
    falla('dron', [sube, ir(20, 30), vuelve], 'batería', bateria: 0.2);
    falla('dron', [sube, {'accion': 'esperar', 'segundos': 580}, vuelve], 'máximo prudente');
    falla('planeador', [{'accion': 'despegar', 'altura': 80}, {'accion': 'aterrizar'}], 'aterrizar');
    falla('planeador', [{'accion': 'despegar', 'altura': 80}, ir(850, 0), vuelve], 'zona permitida');
    falla('auto', [sube, vuelve], 'despegar');
    falla('robot', [ir(4.9, 0), {'accion': 'parar'}], 'zona permitida');
  });

  test('lo que no es una misión no pasa', () {
    for (final t in ['', 'hola', '[]', '{}', '{"pasos":[]}', '{"pasos":[1]}', '{"pasos":[{"accion":"ir","x":1e999,"y":0}]}',
        '{"pasos":[{"accion":"volver"}],"apaga_guardian":true}']) {
      final (m, e) = Mision.lee(t, ficha('robot'));
      expect(m, isNull, reason: t);
      expect(e, isNotEmpty);
    }
    expect(lee('robot', List.filled(41, ir(1, 0))).$2.single, contains('40'));
  });

  test('la huella cambia con cualquier cosa que importe', () {
    final p = jsonEncode({'pasos': [sube, vuelve]});
    String h(Ficha f, [String? q]) => Mision.lee(q ?? p, f).$1!.huella;
    final a = h(ficha('dron'));
    expect(h(ficha('dron')), a);
    expect(h(ficha('dron', {'margen': 5})), isNot(a));
    expect(h(ficha('dron', {'prohibidas': []})), isNot(a));
    expect(h(ficha('dron'), jsonEncode({'pasos': [{...sube, 'altura': 16}, vuelve]})), isNot(a));
  });
}
