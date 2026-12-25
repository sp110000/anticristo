// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'ficha.dart';
import 'mavlink.dart';
import 'vehiculo.dart';

/// Un dron, un planeador o un auto con ArduPilot, por MAVLink.
///
/// ArduPilot es un programa aparte (GPLv3) que va en su propia placa: se le habla por su
/// protocolo, no se enlaza ni se copia. Él estabiliza, navega y se protege; aquí solo se le
/// dice adónde ir.
class Ardupilot extends Vehiculo {
  Ardupilot._(this.f, this._s, this._mav, this.ritmo);

  /// Con [nivelMaximo] en `simulador` solo se conecta a este equipo.
  ///
  /// [ritmo]: cuántas veces más deprisa que el reloj corre el simulador.
  static Future<Ardupilot> conecta(Ficha f, String equipo, int puerto, {Firma? firma, int ritmo = 1}) async {
    if (nivelMaximo == Nivel.simulador && !(InternetAddress.tryParse(equipo)?.isLoopback ?? false)) {
      throw FalloVehiculo('Esta versión solo habla con un simulador de este mismo equipo.');
    }
    final Socket s;
    try {
      s = await Socket.connect(equipo, puerto, timeout: const Duration(seconds: 5));
    } on SocketException catch (e) {
      throw FalloVehiculo('No hay nadie en $equipo:$puerto (${e.osError?.message ?? e.message}).');
    }
    s.setOption(SocketOption.tcpNoDelay, true);
    return Ardupilot._(f, s, Mavlink(firma: firma), ritmo).._empieza();
  }

  final Ficha f;
  final int ritmo;
  final Socket _s;
  final Mavlink _mav;
  final _reloj = Stopwatch()..start();
  final _avisos = StreamController<String>.broadcast();
  final _llega = StreamController<Mensaje>.broadcast(sync: true);
  Timer? _latido;
  bool _cerrado = false;

  int? _modo, _tipo, _piloto;
  bool _armado = false, _simulado = false, _listo = false, _situado = false, _armadoPorMi = false;
  final _permitidos = <int, int>{}; // modo -> hasta cuándo vale (-1: es el pedido)
  (int, int)? _base;
  double _bateria = 0, _libre = -1;
  int _libreEn = -10000;
  bool _aterrizaAlLlegar = false;
  Estado? _estado;

  bool get _dron => f.tipo == Tipo.dron;
  bool get _ala => f.tipo == Tipo.planeador;

  // Números de modo de cada familia de ArduPilot.
  int get _guiado => _dron ? 4 : 15;
  int get _quieto => _dron ? 17 : 4; // BRAKE en dron, HOLD en tierra
  static const _despegue = 13, _volver = 11, _volverDron = 6, _tierraDron = 9, _tierraAla = 26;

  @override
  int get ahora => _reloj.elapsedMilliseconds * ritmo;
  @override
  Estado? get estado => _estado;
  @override
  Stream<String> get avisos => _avisos.stream;
  @override
  bool get porVelocidad => false;

  void _empieza() {
    _s.listen((b) {
      for (final m in _mav.recibe(b)) {
        if (m.sistema == 1 && m.componente == 1) _recibe(m);
      }
    }, onError: (Object _) => _corta(), onDone: _corta, cancelOnError: true);
    // Si esto se para, ArduPilot vuelve o se detiene solo (FS_GCS_ENABLE).
    void late_() => _envia('HEARTBEAT', {'type': 6, 'autopilot': 8, 'system_status': 4, 'mavlink_version': 3});
    late_();
    _latido = Timer.periodic(Duration(milliseconds: 1000 ~/ ritmo), (_) => late_());
  }

  void _corta() {
    if (_cerrado) return;
    _avisos.add('Se cortó la conexión.');
    _latido?.cancel();
  }

  void _envia(String n, Map<String, Object> d) {
    if (_cerrado) return;
    try {
      _s.add(_mav.codifica(n, d));
    } on StateError {
      _corta();
    }
  }

  static const _mPorGrado = 6378137.0 * pi / 180 * 1e-7;

  void _recibe(Mensaje m) {
    switch (m.nombre) {
      case 'HEARTBEAT':
        _tipo = m.entero('type');
        _piloto = m.entero('autopilot');
        _modo = m.entero('custom_mode');
        _armado = m.entero('base_mode') & 128 != 0;
      case 'SIMSTATE':
        _simulado = true;
      case 'SYS_STATUS':
        final b = m.entero('bateria');
        // Sin medida de batería (-1) no se puede prometer la vuelta: cuenta como vacía.
        _bateria = b < 0 ? 0 : b / 100;
        _listo = m.entero('presentes') & m.entero('sanos') & 0x10000000 != 0;
      case 'EKF_STATUS_REPORT':
        _situado = m.entero('marcas') & 16 != 0; // sabe dónde está, no lo estima a ciegas
      case 'DISTANCE_SENSOR':
        if (m.entero('hacia') == 0) {
          _libre = m.entero('distancia') / 100;
          _libreEn = ahora;
        }
      case 'STATUSTEXT':
        _avisos.add(m.texto('texto'));
      case 'GLOBAL_POSITION_INT':
        // Una posición sin GPS que la sujete es peor que ninguna: que caduque la última buena.
        if (_base != null && !_situado) break;
        final b = _base ?? (m.entero('lat'), m.entero('lon'));
        _estado = Estado(
          t: ahora,
          x: (m.entero('lon') - b.$2) * _mPorGrado * cos(b.$1 * 1e-7 * pi / 180),
          y: (m.entero('lat') - b.$1) * _mPorGrado,
          z: m.entero('alt_rel') / 1000,
          vx: m.entero('vy') / 100,
          vy: m.entero('vx') / 100,
          vz: -m.entero('vz') / 100,
          bateria: _bateria,
          libre: ahora - _libreEn < 1000 ? _libre : -1,
          enTierra: !_armado,
          mandoAjeno: _ajeno(),
        );
        final e = _estado!;
        if (_aterrizaAlLlegar && sqrt(e.x * e.x + e.y * e.y) < f.radioGiro + f.cerca) {
          _aterrizaAlLlegar = false;
          unawaited(_cambia(_tierraAla).catchError((Object e) => _avisos.add('No acepta el aterrizaje: $e')));
        }
    }
    if (!_llega.isClosed) _llega.add(m);
  }

  /// ¿Está en un modo que nadie de aquí ha pedido?
  bool _ajeno() {
    if (!_armadoPorMi || !_armado) return false;
    final hasta = _permitidos[_modo];
    return hasta == null || hasta >= 0 && ahora > hasta;
  }

  /// A partir de ahora vale [modo]; el anterior, solo mientras se cambia.
  void _espero(int modo) {
    for (final k in _permitidos.keys.toList()) {
      if (_permitidos[k] == -1) _permitidos[k] = ahora + 4000;
    }
    _permitidos[modo] = -1;
  }

  Future<Mensaje?> _espera(String n, bool Function(Mensaje) vale, Duration d) async {
    try {
      return await _llega.stream.firstWhere((m) => m.nombre == n && vale(m)).timeout(d);
    } on TimeoutException {
      return null;
    } on StateError {
      return null;
    }
  }

  static const _respuestas = ['', 'ocupado', 'denegada', 'no la conoce', 'ha fallado', '', 'cancelada'];

  Future<void> _comando(int orden, Map<String, Object> d, {bool entero = false}) async {
    for (var i = 0; i < 3; i++) {
      final r = _espera('COMMAND_ACK', (m) => m.entero('orden') == orden && m.entero('resultado') != 5,
          const Duration(milliseconds: 1500));
      _envia(entero ? 'COMMAND_INT' : 'COMMAND_LONG',
          {'sistema': 1, 'componente': 1, 'orden': orden, if (!entero) 'vez': i, ...d});
      final m = await r;
      if (m == null) continue;
      final x = m.entero('resultado');
      if (x == 0) return;
      throw FalloVehiculo('orden $orden rechazada (${x < _respuestas.length ? _respuestas[x] : x})');
    }
    throw FalloVehiculo('la orden $orden no tuvo respuesta');
  }

  /// Si no acepta el cambio, sigue valiendo el modo en que estaba.
  Future<void> _conModo(int modo, Future<void> Function() f) async {
    final antes = Map.of(_permitidos);
    _espero(modo);
    try {
      await f();
    } on FalloVehiculo {
      _permitidos.addAll(antes);
      rethrow;
    }
  }

  Future<void> _cambia(int modo) =>
      _conModo(modo, () => _comando(176, {'p1': 1, 'p2': modo}));

  Future<void> _pone(String n, num v) async {
    for (var i = 0; i < 4; i++) {
      final r = _espera('PARAM_VALUE', (m) => m.texto('nombre') == n, const Duration(seconds: 1));
      _envia('PARAM_SET', {'sistema': 1, 'componente': 1, 'nombre': n, 'valor': v, 'tipo': 9});
      final m = await r;
      if (m != null && (m.real('valor') - v).abs() <= 1e-3 * max(1, v.abs())) return;
    }
    throw FalloVehiculo('no se pudo fijar $n');
  }

  @override
  Future<void> prepara() async {
    if (_tipo == null) await _espera('HEARTBEAT', (_) => true, const Duration(seconds: 15));
    if (_tipo == null) throw FalloVehiculo('No responde nadie.');
    if (_piloto != 3) throw FalloVehiculo('No es ArduPilot.');
    final clases = switch (f.tipo) {
      Tipo.dron => const [2, 13, 14, 15, 29],
      Tipo.planeador => const [1],
      Tipo.auto || Tipo.robot => const [10],
    };
    if (!clases.contains(_tipo)) throw FalloVehiculo('La ficha es de un ${f.tipo.name} y lo conectado no.');
    // Cada cuánto manda cada cosa, en microsegundos.
    for (final (id, us) in const [(33, 100000), (1, 500000), (193, 500000), (164, 1000000), (132, 100000)]) {
      await _comando(511, {'p1': id, 'p2': us});
    }
    if (nivelMaximo == Nivel.simulador && !_simulado) {
      await _espera('SIMSTATE', (_) => true, const Duration(seconds: 5));
      if (!_simulado) throw FalloVehiculo('Lo conectado no es un simulador, y esta versión no maneja otra cosa.');
    }

    // Que se proteja solo: si esto se calla, y con su propia valla por fuera de la zona.
    final radio = f.zona.map((p) => sqrt(p.$1 * p.$1 + p.$2 * p.$2)).reduce(max) + f.margen;
    for (final (n, v) in [
      if (_ala) ...[
        // 5 y 8: aterriza solo. Con 1 volvería, pero daría vueltas hasta quedarse sin batería.
        ('FS_GCS_ENABL', 1), ('FS_LONG_ACTN', 5), ('FS_LONG_TIMEOUT', 3), //
        ('AIRSPEED_CRUISE', f.velocidad), ('WP_LOITER_RAD', f.radioGiro), ('RTL_AUTOLAND', 0), //
        ('RTL_ALTITUDE', min(f.alturaMax - 10, max(f.alturaMin, 60))),
      ] else ...[
        ('FS_GCS_ENABLE', 1), ('FS_GCS_TIMEOUT', 3), //
        if (_dron) ...[('RTL_ALT_M', 0), ('WP_SPD', f.velocidad), ('WP_SPD_UP', f.velocidadVertical), ('WP_ACC', f.frenada)] //
        else ...[('FS_ACTION', 2), ('WP_SPEED', f.velocidad)],
      ],
      ('FENCE_RADIUS', radio), ('FENCE_ACTION', _ala ? 8 : _dron ? 1 : 2), ('FENCE_TYPE', f.tipo.vuela ? 3 : 2), //
      if (f.tipo.vuela) ('FENCE_ALT_MAX', f.alturaMax + 5),
      ('FENCE_ENABLE', 1),
    ]) {
      await _pone(n, v);
    }

    final hasta = ahora + 90000;
    while (!_listo || !_situado || _estado == null || _bateria <= 0) {
      if (ahora > hasta) throw FalloVehiculo('No pasa sus propias comprobaciones.');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final p = await _espera('GLOBAL_POSITION_INT', (_) => true, const Duration(seconds: 2)) ??
        (throw FalloVehiculo('No da su posición.'));
    _base = (p.entero('lat'), p.entero('lon'));
    if (!f.tipo.vuela) {
      await _cambia(_guiado);
      await _arma();
    }
    await _espera('GLOBAL_POSITION_INT', (_) => true, const Duration(seconds: 2));
  }

  Future<void> _arma() async {
    await _comando(400, {'p1': 1});
    _armadoPorMi = true;
  }

  @override
  Future<void> despega(double altura) async {
    if (_ala) {
      await _pone('TKOFF_ALT', altura);
      await _cambia(_despegue);
      await _arma();
      return;
    }
    await _cambia(_guiado);
    await _arma();
    await _comando(22, {'p7': altura});
  }

  @override
  Future<void> ve(double x, double y, double z, double v) => _coloca(x, y, z, v, 0);

  Future<void> _coloca(double x, double y, double z, double v, double giro) async {
    final b = _base!;
    await _conModo(
        _guiado,
        () => _comando(
            192,
            {
              'marco': 3, // altura sobre la base
              'p1': _dron ? v : -1, 'p2': 1, 'p3': giro, 'p4': double.nan,
              'x': b.$1 + (y / _mPorGrado).round(),
              'y': b.$2 + (x / (_mPorGrado * cos(b.$1 * 1e-7 * pi / 180))).round(),
              'z': z,
            },
            entero: true));
    // Los demás solo admiten la velocidad cuando ya van hacia un punto.
    if (!_dron) await _comando(178, {'p1': _ala ? 0 : 1, 'p2': v, 'p3': -1});
  }

  @override
  Future<void> velocidad(double vx, double vy, double vz) async {
    if (_ala) throw FalloVehiculo('un ala fija no se lleva con velocidades');
    _envia('SET_POSITION_TARGET_LOCAL_NED',
        {'sistema': 1, 'componente': 1, 'marco': 1, 'mascara': 3527, 'vx': vy, 'vy': vx, 'vz': -vz});
  }

  @override
  Future<void> espera({int lado = 1}) async {
    _aterrizaAlLlegar = false;
    if (!_ala) return _cambia(_quieto);
    // Un círculo que empieza donde está, hacia el lado libre.
    final e = _estado!, v = max(1.0, sqrt(e.vx * e.vx + e.vy * e.vy)), r = f.radioGiro;
    await _coloca(e.x - e.vy / v * r * lado, e.y + e.vx / v * r * lado, max(e.z, f.alturaMin), f.velocidad, -r * lado);
  }

  @override
  Future<void> vuelve() async {
    if (_ala) {
      await _cambia(_volver);
      _aterrizaAlLlegar = true;
    } else {
      await _cambia(_dron ? _volverDron : _volver);
    }
  }

  @override
  Future<void> aterriza() =>
      _dron ? _cambia(_tierraDron) : Future.error(FalloVehiculo('un ${f.tipo.name} no puede bajar donde está'));

  @override
  Future<void> cierra() async {
    if (_cerrado) return;
    _cerrado = true;
    _latido?.cancel();
    _s.destroy();
    await _llega.close();
    await _avisos.close();
  }
}
