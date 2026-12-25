// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:async';
import 'dart:math';

import 'ficha.dart';
import 'vehiculo.dart';

/// Una máquina de mentira, con su propio reloj, para probar el ejecutor en segundos y con
/// averías que no se pueden provocar a voluntad en una de verdad. No imita la física de ningún
/// aparato: para eso está el ensayo con ArduPilot.
class Simulado implements Vehiculo {
  Simulado(this.f, {this.porVelocidad = false});

  final Ficha f;
  @override
  final bool porVelocidad;

  // Averías y sorpresas; los tiempos, en milisegundos de su reloj.
  double vientoX = 0, vientoY = 0;
  int? callaEn, paroEn, mandoAjenoEn, desobedeceEn, rechazaEn;
  double gasto = 1;
  bool lista = true;

  /// Cosas que ve su sensor: x, y, radio.
  final obstaculos = <(double, double, double)>[];
  final ordenes = <String>[];

  /// Todo lo recorrido, para comprobar después que no se salió.
  final rastro = <(double, double, double)>[];

  int _t = 0, _notificado = 0;
  double _x = 0, _y = 0, _z = 0, _vx = 0, _vy = 0, _vz = 0, _bateria = 1;
  (double, double, double, double)? _destino;
  (double, double) _pide = (0, 0);
  double? _subeA;
  int _lado = 1;
  bool _baja = false, _tierra = true, _vuelve = false, _circulo = false;
  Estado? _estado;
  final _avisos = StreamController<String>.broadcast();

  @override
  int get ahora => _t;
  @override
  Estado? get estado => _estado;
  @override
  Stream<String> get avisos => _avisos.stream;

  /// Hace pasar el tiempo.
  Future<void> pausa(Duration d) async {
    final hasta = _t + d.inMilliseconds;
    while (_t < hasta) {
      _avanza();
    }
    await Future<void>.delayed(Duration.zero);
  }

  double _libre() {
    if (obstaculos.isEmpty) return -1;
    final v = sqrt(_vx * _vx + _vy * _vy);
    final (ux, uy) = v > 0.05
        ? (_vx / v, _vy / v)
        : _destino == null && _pide == (0.0, 0.0)
            ? (1.0, 0.0)
            : () {
                final (dx, dy) = _destino == null ? _pide : (_destino!.$1 - _x, _destino!.$2 - _y);
                final d = max(1e-6, sqrt(dx * dx + dy * dy));
                return (dx / d, dy / d);
              }();
    var libre = 50.0;
    for (final (ox, oy, r) in obstaculos) {
      final a = (ox - _x) * ux + (oy - _y) * uy, l = ((ox - _x) * uy - (oy - _y) * ux).abs();
      if (a > 0 && l < r) libre = min(libre, max<double>(0, a - sqrt(r * r - l * l)));
    }
    return libre;
  }

  void _avanza() {
    const dt = 0.02;
    _t += 20;
    final loco = desobedeceEn != null && _t >= desobedeceEn!;
    var px = _pide.$1, py = _pide.$2, pz = 0.0, vx = _vx, vy = _vy;
    if (_destino case (final x, final y, final z, final v)?) {
      final dx = x - _x, dy = y - _y, d = sqrt(dx * dx + dy * dy);
      final q = f.tipo.puedeParar ? min(v, sqrt(2 * f.frenada * 0.8 * d)) : v;
      if (d > 0.01) (px, py) = (dx / d * q, dy / d * q);
      if (!f.tipo.puedeParar && _circulo) {
        // Alrededor del punto, hacia el lado pedido.
        final r = f.radioGiro;
        final a = atan2(dy, dx) - _lado * (d > r ? asin(r / d) : pi / 2 + min(0.6, (r - d) / r));
        (px, py) = (cos(a) * v, sin(a) * v);
      }
      pz = (z - _z).clamp(-f.velocidadVertical, f.velocidadVertical);
      if (_vuelve && d < (f.tipo.puedeParar ? 1 : f.radioGiro * 1.5)) _baja = true;
    }
    if (_subeA case final z?) {
      pz = (z - _z).clamp(-f.velocidadVertical, f.velocidadVertical);
      if (!f.tipo.puedeParar && _destino == null) px = f.velocidad;
    }
    if (_baja) pz = -min<double>(1, f.velocidadVertical);
    if (loco) (px, py) = (f.velocidadMax, 0);
    if (!f.tipo.puedeParar && !_tierra) {
      // Gira como mucho lo que da su radio.
      final v = max(f.velocidad, 1.0), r = atan2(_vy, _vx);
      final quiere = px == 0 && py == 0 ? r + _lado : atan2(py, px);
      var dif = (quiere - r) % (2 * pi);
      if (dif > pi) dif -= 2 * pi;
      final g = v / f.radioGiro * dt, n = r + dif.clamp(-g, g);
      (vx, vy) = (cos(n) * v, sin(n) * v);
    } else {
      final dx = px - _vx, dy = py - _vy, d = sqrt(dx * dx + dy * dy), a = f.frenada * dt;
      final k = d > a ? a / d : 1.0;
      vx += dx * k;
      vy += dy * k;
    }
    _vx = vx;
    _vy = vy;
    _vz += (pz - _vz).clamp(-f.frenada * dt, f.frenada * dt);
    if (_tierra && f.tipo.vuela && _vz <= 0) {
      _vx = _vy = _vz = 0;
    } else {
      _tierra = false;
    }
    _x += (_vx + (_tierra ? 0 : vientoX)) * dt;
    _y += (_vy + (_tierra ? 0 : vientoY)) * dt;
    _z = max(0, _z + _vz * dt);
    if (_baja && _z <= 0) {
      _tierra = true;
      _baja = false;
      _destino = null;
      _subeA = null;
      _vx = _vy = _vz = 0;
    }
    _bateria = max(0, _bateria - sqrt(_vx * _vx + _vy * _vy) * dt / 1000 * f.bateriaPorKm * gasto);
    rastro.add((_x, _y, _z));
    if (_t - _notificado >= 100 && !(callaEn != null && _t >= callaEn!)) {
      _notificado = _t;
      _estado = Estado(
          t: _t, x: _x, y: _y, z: _z, vx: _vx + (_tierra ? 0 : vientoX), vy: _vy + (_tierra ? 0 : vientoY),
          vz: _vz, bateria: _bateria, libre: _libre(),
          paro: paroEn != null && _t >= paroEn!,
          enTierra: _tierra,
          mandoAjeno: mandoAjenoEn != null && _t >= mandoAjenoEn!);
    }
  }

  void _orden(String s) {
    ordenes.add(s);
    if (rechazaEn != null && _t >= rechazaEn! && s.startsWith('ve ')) throw FalloVehiculo('orden rechazada');
    _circulo = false;
    _pide = (0, 0);
  }

  @override
  Future<void> prepara() async {
    if (!lista) throw FalloVehiculo('no está lista');
    await pausa(const Duration(milliseconds: 200));
  }

  @override
  Future<void> despega(double altura) async {
    _orden('despega');
    _tierra = false;
    if (!f.tipo.puedeParar) _vx = f.velocidad;
    _subeA = altura;
    if (f.tipo.puedeParar) _destino = (0, 0, altura, 1);
  }

  @override
  Future<void> ve(double x, double y, double z, double v) async {
    _orden('ve ${x.round()},${y.round()}');
    _subeA = null;
    _destino = (x, y, z, v);
    _circulo = !f.tipo.puedeParar;
  }

  @override
  Future<void> velocidad(double vx, double vy, double vz) async {
    _orden('velocidad');
    _destino = null;
    _pide = (vx, vy);
  }

  @override
  Future<void> espera({int lado = 1}) async {
    _orden('espera');
    _subeA = null;
    _lado = lado;
    if (f.tipo.puedeParar) {
      final v = sqrt(_vx * _vx + _vy * _vy), k = v > 0 ? v / (2 * f.frenada * 0.8) : 0.0;
      _destino = f.tipo.vuela ? (_x + _vx * k, _y + _vy * k, _z, f.velocidad) : null;
    } else {
      final v = max(1e-6, sqrt(_vx * _vx + _vy * _vy));
      _destino = (_x - _vy / v * f.radioGiro * lado, _y + _vx / v * f.radioGiro * lado, _z, f.velocidad);
      _circulo = true;
    }
  }

  @override
  Future<void> vuelve() async {
    _orden('vuelve');
    _subeA = null;
    _vuelve = true;
    _destino = (0, 0, _z, f.velocidad);
    _circulo = !f.tipo.puedeParar;
  }

  @override
  Future<void> aterriza() async {
    _orden('aterriza');
    _subeA = null;
    _baja = true;
    final v = sqrt(_vx * _vx + _vy * _vy), k = v > 0 ? v / (2 * f.frenada * 0.8) : 0.0;
    _destino = (_x + _vx * k, _y + _vy * k, 0, f.velocidad);
  }

  @override
  Future<void> cierra() async => _avisos.close();
}
