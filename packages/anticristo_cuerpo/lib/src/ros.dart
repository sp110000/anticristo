// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'ficha.dart';
import 'vehiculo.dart';

/// Un robot con ROS 2, por rosbridge (JSON sobre WebSocket): sin compilar nada de ROS aquí.
///
/// Las velocidades no van al robot sino a `ros/vigia.py`, que corre a su lado y lo para si esto
/// se calla. Sin vigía no arranca.
class Ros extends Vehiculo {
  Ros._(this.f, this._s, this.semiancho);

  /// [semiancho]: medio ancho del robot, en metros, para saber si cabe por donde va.
  static Future<Ros> conecta(Ficha f, Uri u, {double semiancho = 0.2}) async {
    // rosbridge no firma nada: con esto, por ROS solo hay simulador.
    if (f.prohibeConectar(u.host, firmado: false) case final no?) throw FalloVehiculo(no);
    if (f.tipo.vuela) throw FalloVehiculo('Por ROS solo se llevan robots y autos.');
    final WebSocket s;
    try {
      s = await WebSocket.connect('$u').timeout(const Duration(seconds: 5));
    } on Exception catch (e) {
      throw FalloVehiculo('No hay nadie en $u ($e).');
    }
    return Ros._(f, s, semiancho).._empieza();
  }

  static const _pide = '/anticristo/cmd_vel', _vigia = '/anticristo/vigia', _paroT = '/anticristo/paro';

  final Ficha f;
  final WebSocket _s;
  final double semiancho;
  final _reloj = Stopwatch()..start();
  final _avisos = StreamController<String>.broadcast();
  bool _cerrado = false, _simulado = false, _paro = false, _mideBateria = false;
  int _vigiaEn = -100000, _laserEn = -100000;
  double _bateria = 1;
  (double, double, double)? _base, _pose;
  (double, double)? _hacia;
  List<(double, double)> _puntos = const [];
  List<(double, double)> _arcos = const [];
  double _alcance = 0;
  Estado? _estado;

  @override
  int get ahora => _reloj.elapsedMilliseconds;
  @override
  Estado? get estado => _estado;
  @override
  Stream<String> get avisos => _avisos.stream;
  @override
  bool get porVelocidad => true;

  void _manda(Map<String, Object?> m) {
    if (!_cerrado && _s.readyState == WebSocket.open) _s.add(jsonEncode(m));
  }

  void _empieza() {
    _s.listen((t) {
      try {
        final m = jsonDecode(t as String);
        if (m is Map && m['op'] == 'publish') _recibe(m['topic'] as String, m['msg'] as Map);
      } on Object catch (e) {
        if (!_avisos.isClosed) _avisos.add('Mensaje de ROS que no se entiende: $e');
      }
    }, onDone: () {
      if (!_cerrado) _avisos.add('Se cortó la conexión.');
    }, onError: (Object _) {});
    _manda({'op': 'advertise', 'topic': _pide, 'type': 'geometry_msgs/msg/Twist'});
    for (final (t, tipo, ms) in const [
      ('/odom', 'nav_msgs/msg/Odometry', 50),
      ('/scan', 'sensor_msgs/msg/LaserScan', 100),
      ('/clock', 'rosgraph_msgs/msg/Clock', 1000),
      ('/battery_state', 'sensor_msgs/msg/BatteryState', 1000),
      (_vigia, 'std_msgs/msg/Bool', 100),
      (_paroT, 'std_msgs/msg/Bool', 0),
    ]) {
      _manda({'op': 'subscribe', 'topic': t, 'type': tipo, 'throttle_rate': ms, 'queue_length': 1});
    }
  }

  /// Los números que JSON no sabe escribir (infinito, no-número) llegan como null.
  static double _n(Object? v) => v is num ? v.toDouble() : double.nan;

  void _recibe(String tema, Map m) {
    switch (tema) {
      case '/clock':
        _simulado = true;
      case _vigia:
        _vigiaEn = ahora;
      case _paroT:
        _paro = _paro || m['data'] == true;
      case '/battery_state':
        final p = _n(m['percentage']);
        if (p.isFinite) {
          _mideBateria = true;
          _bateria = p.clamp(0, 1);
        }
      case '/scan':
        final min = _n(m['range_min']), max_ = _n(m['range_max']), paso = _n(m['angle_increment']);
        final desde = _n(m['angle_min']);
        final r = m['ranges'] as List;
        if (!(max_ > 0) || !paso.isFinite || r.isEmpty) return;
        _puntos = [
          for (final (i, d) in r.indexed)
            // Más cerca de lo que mide cuenta como tocando; sin eco, como despejado.
            if (d is num && d.isFinite && d < max_)
              (desde + i * paso, d < min ? 0.0 : d.toDouble())
        ];
        final hasta = desde + (r.length - 1) * paso;
        // Si da la vuelta entera, entre el último rayo y el primero no hay ningún hueco.
        _arcos = [hasta - desde + 1.5 * paso >= 2 * pi ? (-2 * pi, 2 * pi) : (desde, hasta)];
        _alcance = max_;
        _laserEn = ahora;
      case '/odom':
        final p = (m['pose'] as Map)['pose'] as Map, q = p['orientation'] as Map;
        final v = ((m['twist'] as Map)['twist'] as Map)['linear'] as Map;
        final x = _n((p['position'] as Map)['x']), y = _n((p['position'] as Map)['y']);
        final qx = _n(q['x']), qy = _n(q['y']), qz = _n(q['z']), qw = _n(q['w']);
        final g = atan2(2 * (qw * qz + qx * qy), 1 - 2 * (qy * qy + qz * qz));
        if (!x.isFinite || !y.isFinite || !g.isFinite) return;
        _pose = (x, y, g);
        final b = _base ?? _pose!;
        final a = _n(v['x']), l = _n(v['y']);
        _estado = Estado(
          t: ahora, x: x - b.$1, y: y - b.$2, z: 0, //
          vx: a * cos(g) - l * sin(g), vy: a * sin(g) + l * cos(g),
          bateria: _bateria,
          libre: _libre(g),
          paro: _paro,
          enTierra: true,
          // Sin vigía manda cualquiera: no se sigue.
          mandoAjeno: _base != null && ahora - _vigiaEn > 1000,
        );
    }
  }

  /// Metros libres hacia donde quiere ir, por un pasillo de su ancho. -1 si por ahí no ve.
  double _libre(double g) {
    if (ahora - _laserEn > 500) return -1;
    final h = _hacia == null ? 0.0 : _vuelta(atan2(_hacia!.$2, _hacia!.$1) - g);
    if (!_arcos.any((a) => (h >= a.$1 && h <= a.$2) || (h + 2 * pi >= a.$1 && h + 2 * pi <= a.$2))) return -1;
    var libre = _alcance;
    for (final (a, d) in _puntos) {
      final x = d * cos(a - h), y = d * sin(a - h);
      if (x >= 0 && y.abs() <= semiancho * 1.2) libre = min(libre, max(0, x - semiancho));
    }
    return libre;
  }

  static double _vuelta(double a) {
    final r = a % (2 * pi);
    return r > pi ? r - 2 * pi : r;
  }

  @override
  void apunta(double dx, double dy) => _hacia = (dx, dy);

  @override
  Future<void> prepara() async {
    final hasta = ahora + 15000;
    while (_estado == null || ahora - _vigiaEn > 1000 || (f.nivel == Nivel.simulador && !_simulado)) {
      if (ahora > hasta) {
        throw FalloVehiculo(_estado == null
            ? 'no llega su posición (/odom)'
            : ahora - _vigiaEn > 1000
                ? 'no está en marcha ros/vigia.py, que lo para si esto se calla'
                : 'no es un simulador (/clock), y esta ficha es solo para simulador');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!_mideBateria) _avisos.add('Este robot no dice cuánta batería le queda: vigílala tú.');
    _base = _pose;
    final t = _estado!.t;
    while (_estado!.t == t && ahora < hasta) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  @override
  Future<void> velocidad(double vx, double vy, double vz) async {
    final v = sqrt(vx * vx + vy * vy), g = _pose?.$3 ?? 0;
    var avance = 0.0, giro = 0.0;
    if (v > 0.005) {
      // Primero mira hacia donde va y luego avanza: así no pasa por donde no se comprobó.
      final e = _vuelta(atan2(vy, vx) - g);
      giro = (1.5 * e).clamp(-0.8, 0.8);
      if (e.abs() < 0.15) avance = v * cos(e);
    }
    _manda({
      'op': 'publish',
      'topic': _pide,
      'msg': {
        'linear': {'x': avance, 'y': 0.0, 'z': 0.0},
        'angular': {'x': 0.0, 'y': 0.0, 'z': giro},
      }
    });
  }

  @override
  Future<void> espera({int lado = 1}) => velocidad(0, 0, 0);
  @override
  Future<void> ve(double x, double y, double z, double v) => throw FalloVehiculo('este robot se lleva con velocidades');
  @override
  Future<void> despega(double altura) => throw FalloVehiculo('un ${f.tipo.name} no despega');
  @override
  Future<void> vuelve() => throw FalloVehiculo('la vuelta la lleva el ejecutor');
  @override
  Future<void> aterriza() => throw FalloVehiculo('un ${f.tipo.name} no aterriza');

  @override
  Future<void> cierra() async {
    if (_cerrado) return;
    await velocidad(0, 0, 0);
    _cerrado = true;
    await _s.close();
    await _avisos.close();
  }
}
