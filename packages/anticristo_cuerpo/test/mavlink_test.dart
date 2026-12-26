// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anticristo_cuerpo/anticristo_cuerpo.dart';
import 'package:test/test.dart';

List<int> _bytes(String h) =>
    [for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];
String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  final oficial = jsonDecode(File('test/mavlink_oficial.json').readAsStringSync()) as Map;
  final tramas = (oficial['tramas'] as Map).cast<String, String>();

  test('escribe lo mismo, byte a byte, que la biblioteca oficial', () {
    final m = Mavlink();
    final datos = <String, Map<String, Object>>{
      'HEARTBEAT': {'type': 6, 'autopilot': 8, 'system_status': 4, 'mavlink_version': 3},
      'COMMAND_LONG': {'sistema': 1, 'componente': 1, 'orden': 400, 'p1': 1, 'p2': 21196},
      'COMMAND_INT': {
        'sistema': 1, 'componente': 1, 'marco': 6, 'orden': 192, 'p1': 5.5, 'p2': 1, 'p3': -60, //
        'x': 399990000, 'y': -30012345, 'z': 20.25,
      },
      'PARAM_SET': {'sistema': 1, 'componente': 1, 'nombre': 'FENCE_ENABLE', 'valor': 1, 'tipo': 2},
      'SET_POSITION_TARGET_LOCAL_NED': {
        't': 1234, 'sistema': 1, 'componente': 1, 'marco': 1, 'mascara': 3527, 'vx': 1.5, 'vy': -2, //
      },
      'GLOBAL_POSITION_INT': {
        't': 98765, 'lat': 399990000, 'lon': -30012345, 'alt': 612000, 'alt_rel': 12000, //
        'vx': -150, 'vy': 220, 'vz': -30, 'rumbo': 27000,
      },
      'HOME_POSITION': {'lat': 400000000, 'lon': -30000000, 'alt': 600000, 'q0': 1, 't': 1234567890123},
      'STATUSTEXT': {'gravedad': 4, 'texto': 'PreArm: Ñ no'},
    };
    for (final MapEntry(:key, :value) in datos.entries) {
      expect(_hex(m.codifica(key, value)), tramas[key], reason: key);
    }
  });

  test('las formas de todos los mensajes son las oficiales', () {
    for (final MapEntry(:key, :value) in (oficial['formas'] as Map).entries) {
      final (id, extra, largo) = formaMavlink(key as String);
      expect([id, extra, largo], value, reason: key);
    }
  });

  test('lee lo que escribe la oficial, aunque llegue a trozos y entre basura', () {
    final m = Mavlink();
    final todo = [
      0x00, 0xFD, 0x03, //
      ..._bytes(tramas['GLOBAL_POSITION_INT']!),
      0xFE, 0x12,
      ..._bytes(tramas['HOME_POSITION']!),
      ..._bytes(tramas['STATUSTEXT']!),
    ];
    final salen = <Mensaje>[];
    for (final b in todo) {
      salen.addAll(m.recibe([b]));
    }
    salen.addAll(m.recibe(List.filled(300, 0)));
    expect(salen.map((x) => x.nombre), ['GLOBAL_POSITION_INT', 'HOME_POSITION', 'STATUSTEXT']);
    expect(salen[0].entero('lon'), -30012345);
    expect(salen[0].entero('vy'), 220);
    expect(salen[1].entero('t'), 1234567890123);
    expect(salen[2].texto('texto'), 'PreArm: Ñ no');
  });

  test('no se cree una trama con un bit cambiado', () {
    final buena = _bytes(tramas['GLOBAL_POSITION_INT']!);
    for (var i = 1; i < buena.length; i++) {
      final mala = [...buena]..[i] ^= 0x10;
      expect(Mavlink().recibe([...mala, ...List.filled(300, 0)]), isEmpty, reason: 'byte $i');
    }
  });

  test('basura al azar: ni se cuelga ni inventa', () {
    final r = Random(7), m = Mavlink();
    var n = 0;
    for (var i = 0; i < 300; i++) {
      n += m.recibe([for (var j = 0; j < 500; j++) r.nextInt(4) == 0 ? 0xFD : r.nextInt(256)]).length;
    }
    expect(n, lessThan(3)); // el CRC son 16 bits: alguna puede colar por azar
  });

  group('firma', () {
    final clave = List.generate(32, (i) => i);
    test('acepta la oficial y firma igual', () {
      final t = _bytes(tramas['firmada']!);
      final sello = [for (var i = 0; i < 6; i++) t[t.length - 12 + i] << (8 * i)].reduce((a, b) => a | b);
      final m = Mavlink(firma: Firma(clave, reloj: () => sello));
      expect(m.recibe(t).single.nombre, 'COMMAND_LONG');
      expect(m.recibe(t), isEmpty, reason: 'la misma otra vez es una repetición');
      final n = Mavlink(firma: Firma(clave, enlace: 3, reloj: () => sello));
      expect(_hex(n.codifica('COMMAND_LONG', {'sistema': 1, 'componente': 1, 'orden': 400, 'p1': 1})),
          tramas['firmada']);
    });
    test('rechaza sin firma, con otra clave, cambiada y vieja', () {
      final otra = Mavlink(firma: Firma(List.filled(32, 9)));
      final yo = Mavlink(firma: Firma(clave));
      const orden = {'sistema': 1, 'componente': 1, 'orden': 400};
      expect(yo.recibe(Mavlink().codifica('COMMAND_LONG', orden)), isEmpty);
      expect(yo.recibe(otra.codifica('COMMAND_LONG', orden)), isEmpty);
      final t = Mavlink(firma: Firma(clave)).codifica('COMMAND_LONG', orden);
      expect(yo.recibe([...t]..[t.length - 1] ^= 1), isEmpty);
      expect(yo.recibe(Mavlink(firma: Firma(clave, reloj: () => 5)).codifica('COMMAND_LONG', orden)), isEmpty);
      expect(yo.rechazadas, 4);
      expect(yo.recibe(t), hasLength(1));
    });
  });
}
