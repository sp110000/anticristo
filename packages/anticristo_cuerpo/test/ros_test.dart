// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anticristo_cuerpo/anticristo_cuerpo.dart';
import 'package:test/test.dart';

import 'mision_test.dart' show ficha;

/// Un rosbridge de mentira con un robot de dos ruedas detrás.
class Puente {
  late HttpServer _s;
  Timer? _t;
  bool vigia = true, reloj = true, laser = true, callado = false;
  (double, double, double)? columna;
  double x = 0, y = 0, g = 0, v = 0, w = 0;
  int ordenes = 0;

  Uri get uri => Uri.parse('ws://127.0.0.1:${_s.port}');

  Future<void> abre() async {
    _s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _s.listen((q) async {
      final c = await WebSocketTransformer.upgrade(q);
      void di(String t, Object m) => c.add(jsonEncode({'op': 'publish', 'topic': t, 'msg': m}));
      c.listen((m) {
        final j = jsonDecode(m as String) as Map;
        if (j['op'] == 'publish') {
          ordenes++;
          v = ((j['msg']['linear'] as Map)['x'] as num).toDouble();
          w = ((j['msg']['angular'] as Map)['z'] as num).toDouble();
        }
      });
      var n = 0;
      _t = Timer.periodic(const Duration(milliseconds: 20), (_) {
        g += w * 0.02;
        x += v * cos(g) * 0.02;
        y += v * sin(g) * 0.02;
        n++;
        if (callado || n.isOdd) return;
        if (vigia) di('/anticristo/vigia', {'data': true});
        if (reloj) di('/clock', {'clock': {'sec': 1}});
        if (laser) {
          di('/scan', {
            'angle_min': 0.0, 'angle_increment': pi / 90, 'range_min': 0.12, 'range_max': 3.5, //
            'ranges': [
              for (var i = 0; i < 180; i++)
                () {
                  final o = columna;
                  if (o == null) return null; // infinito
                  final a = g + i * pi / 90, dx = o.$1 - x, dy = o.$2 - y;
                  final l = dx * cos(a) + dy * sin(a), t = (dx * sin(a) - dy * cos(a)).abs();
                  return l > 0 && t < o.$3 ? l - sqrt(o.$3 * o.$3 - t * t) : null;
                }()
            ],
          });
        }
        di('/odom', {
          'pose': {'pose': {'position': {'x': x, 'y': y}, 'orientation': {'x': 0, 'y': 0, 'z': sin(g / 2), 'w': cos(g / 2)}}},
          'twist': {'twist': {'linear': {'x': v, 'y': 0}}},
        });
      });
    });
  }

  Future<void> cierra() async {
    _t?.cancel();
    await _s.close(force: true);
  }
}

void main() {
  late Puente p;
  final f = ficha('robot');
  setUp(() async => (p = Puente()).abre());
  tearDown(() => p.cierra());

  Future<Resultado> corre(List<Map<String, Object?>> pasos, {void Function(Ejecutor)? luego, Ficha? de}) async {
    final f = de ?? ficha('robot');
    final d = Directory.systemTemp.createTempSync('ros');
    addTearDown(() => d.deleteSync(recursive: true));
    final m = Mision.lee(jsonEncode({'pasos': pasos}), f).$1!;
    final v = await Ros.conecta(f, p.uri);
    final c = CajaNegra('${d.path}/c.log'), e = Ejecutor(v, c);
    luego?.call(e);
    final r = await e.ejecuta(m, aprobada: m.huella);
    c.cierra();
    await v.cierra();
    return r;
  }

  test('gira, avanza y llega', () async {
    final r = await corre([{'accion': 'ir', 'x': -0.6, 'y': 0.6}, {'accion': 'parar'}]);
    expect(r.fin, Final.completada, reason: r.motivo);
    expect(sqrt(pow(p.x + 0.6, 2) + pow(p.y - 0.6, 2)), lessThan(0.2));
    expect(p.v.abs(), lessThan(0.01));
  });
  test('entre el último rayo y el primero también ve', () async {
    final avisos = <String>[];
    // Un pelo a la derecha: cae justo en la rendija de un láser que da la vuelta entera.
    final r = await corre([{'accion': 'ir', 'x': 0.6, 'y': -0.008}, {'accion': 'parar'}],
        luego: (e) => e.dice.listen(avisos.add), de: ficha('turtlebot3'));
    expect(r.fin, Final.completada, reason: r.motivo);
    expect(avisos.where((a) => a.startsWith('Frena')), isEmpty);
  });
  test('ve una columna a su espalda, gira hacia ella y para antes', () async {
    p.columna = (-1.5, 0.05, 0.2);
    final r = await corre([{'accion': 'ir', 'x': -2, 'y': 0}, {'accion': 'parar'}]);
    expect(r.motivo, contains('delante'));
    expect(p.x, greaterThan(-1.1)); // borde de la columna menos medio robot
    expect(p.x, lessThan(-0.3), reason: 'llegó a acercarse');
  }, timeout: const Timeout(Duration(minutes: 1)));
  test('el paro lo deja quieto', () async {
    final r = await corre([{'accion': 'ir', 'x': 3, 'y': 0}, {'accion': 'parar'}],
        luego: (e) => Timer(const Duration(seconds: 2), e.para));
    expect(r.motivo, contains('paro'));
    expect(p.v.abs(), lessThan(0.01));
  });
  test('sin vigía no arranca; y si se cae a mitad, se deja de mandar', () async {
    p.vigia = false;
    expect((await corre([{'accion': 'ir', 'x': 1, 'y': 0}, {'accion': 'parar'}])).motivo, contains('vigia'));
    p.vigia = true;
    final r = await corre([{'accion': 'ir', 'x': 3, 'y': 0}, {'accion': 'parar'}],
        luego: (_) => Timer(const Duration(milliseconds: 1500), () => p.vigia = false));
    expect(r.fin, Final.cedida);
  }, timeout: const Timeout(Duration(minutes: 1)));
  test('si no es un simulador, no', () async {
    p.reloj = false;
    expect((await corre([{'accion': 'ir', 'x': 1, 'y': 0}, {'accion': 'parar'}])).motivo, contains('simulador'));
    await expectLater(Ros.conecta(f, Uri.parse('ws://10.0.0.1:9090')), throwsA(isA<FalloVehiculo>()));
    await expectLater(Ros.conecta(ficha('dron'), p.uri), throwsA(isA<FalloVehiculo>()));
  }, timeout: const Timeout(Duration(minutes: 1)));
}
