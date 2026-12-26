// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';

/// Qué clase de máquina es. Decide qué pasos admite una misión.
enum Tipo {
  dron(vuela: true, puedeParar: true),
  planeador(vuela: true, puedeParar: false),
  auto(vuela: false, puedeParar: true),
  robot(vuela: false, puedeParar: true);

  const Tipo({required this.vuela, required this.puedeParar});
  final bool vuela, puedeParar;
}

/// Hasta dónde se deja llegar a Intelligence con una máquina. Cada nivel exige haber pasado el
/// anterior.
enum Nivel {
  /// Solo contra un simulador en este mismo equipo.
  simulador,

  /// Con la máquina de verdad, mirando: propone y se compara, pero no se le envía nada.
  sombra,

  /// La máquina de verdad sujeta: sin hélices, con las ruedas en el aire o el brazo vacío.
  banco,

  /// En marcha.
  real,
}

/// Lo más que admite esta versión. Subirlo es una decisión de la empresa, no del modelo ni de
/// un archivo de configuración: por eso está en el código (docs/27-cuerpo.md, «Encenderlo»).
const nivelMaximo = Nivel.simulador;

/// Un archivo que no se entiende entero no se usa: se dice qué falla.
class FichaInvalida implements Exception {
  FichaInvalida(this.motivo);
  final String motivo;
  @override
  String toString() => motivo;
}

/// Lo que una máquina concreta puede hacer y hasta dónde. La escribe quien la construye.
class Ficha {
  Ficha._(this._m, this.tipo, this.nivel, this.zona, this.prohibidas);

  final Map<String, Object?> _m;
  final Tipo tipo;
  final Nivel nivel;

  /// Metros desde la base: x este, y norte.
  final List<(double, double)> zona;
  final List<(double, double, double)> prohibidas;

  String get nombre => _m['nombre'] as String;

  /// Por qué no se puede mover esta máquina, o null. Junto con [prohibeConectar], el único sitio
  /// que mira el nivel: cuanto menos sepa de quién hay al otro lado, más se niega.
  String? prohibeMover({Nivel maximo = nivelMaximo}) {
    if (nivel.index > maximo.index) return 'El nivel «${nivel.name}» no está habilitado en esta versión.';
    if (nivel == Nivel.sombra) return 'En «sombra» no se envía nada a la máquina.';
    return null;
  }

  /// Lo mismo antes de conectarse a [equipo]. Un simulador, solo en este equipo; una máquina de
  /// verdad, solo con las órdenes firmadas.
  String? prohibeConectar(String equipo, {required bool firmado, Nivel maximo = nivelMaximo}) {
    if (prohibeMover(maximo: maximo) case final no?) return no;
    if (nivel == Nivel.simulador) {
      return InternetAddress.tryParse(equipo)?.isLoopback ?? false
          ? null
          : 'Con esta ficha solo se habla con un simulador de este mismo equipo.';
    }
    return firmado ? null : 'Fuera del simulador, las órdenes tienen que ir firmadas.';
  }

  /// Todo lo que decide qué se permite, en un orden fijo.
  Map<String, Object?> get json => {
        'version': 1,
        ..._m,
        'tipo': tipo.name,
        'nivel': nivel.name,
        'zona': [for (final (x, y) in zona) [x, y]],
        'prohibidas': [for (final (x, y, r) in prohibidas) [x, y, r]],
      };

  double _n(String k) => (_m[k] as num).toDouble();

  double get velocidadMax => _n('velocidad_max');
  double get velocidad => _n('velocidad');
  double get velocidadVertical => _n('velocidad_vertical');
  double get alturaMin => _n('altura_min');
  double get alturaMax => _n('altura_max');
  double get frenada => _n('frenada');
  double get reaccion => _n('reaccion');
  double get radioGiro => _n('radio_giro');
  double get margen => _n('margen');
  double get bateriaMin => _n('bateria_min');
  double get bateriaPorKm => _n('bateria_por_km');
  double get velocidadSinSensor => _n('velocidad_sin_sensor');
  double get cerca => _n('cerca');
  Duration get duracionMax => Duration(seconds: _n('duracion_max').round());
  Duration get caducaEstado => Duration(milliseconds: _n('caduca_estado_ms').round());
  Duration get caducaOrden => Duration(milliseconds: _n('caduca_orden_ms').round());

  /// clave: (por defecto o null si es obligatoria, mínimo, máximo)
  static const _numeros = <String, (double?, double, double)>{
    'velocidad_max': (null, 0.05, 100),
    'velocidad': (null, 0.05, 100),
    'velocidad_vertical': (2, 0.1, 20),
    'altura_min': (2, 0, 5000),
    'altura_max': (100, 1, 5000),
    'frenada': (null, 0.1, 30),
    'reaccion': (null, 0.05, 10),
    'radio_giro': (0, 0, 2000),
    'margen': (null, 0.1, 1000),
    'bateria_min': (0.25, 0.05, 0.95),
    'bateria_por_km': (null, 0, 1),
    'velocidad_sin_sensor': (-1, -1, 100),
    'cerca': (null, 0.02, 200),
    'duracion_max': (null, 1, 86400),
    'caduca_estado_ms': (1000, 50, 10000),
    'caduca_orden_ms': (500, 20, 10000),
  };

  factory Ficha.deTexto(String texto) {
    final Object? j;
    try {
      j = jsonDecode(texto);
    } on FormatException catch (e) {
      throw FichaInvalida('La ficha no es JSON válido: ${e.message}');
    }
    if (j is! Map<String, Object?>) throw FichaInvalida('La ficha tiene que ser un objeto.');
    return Ficha.deJson(j);
  }

  factory Ficha.deJson(Map<String, Object?> j) {
    Never mal(String m) => throw FichaInvalida(m);
    const otros = {'version', 'nombre', 'tipo', 'nivel', 'zona', 'prohibidas'};
    for (final k in j.keys) {
      if (!otros.contains(k) && !_numeros.containsKey(k)) mal('Campo desconocido: $k');
    }
    if (j['version'] != 1) mal('«version» tiene que ser 1.');
    final nombre = j['nombre'];
    if (nombre is! String || nombre.trim().isEmpty || nombre.length > 80) mal('Falta «nombre».');
    final tipo = Tipo.values.where((t) => t.name == j['tipo']).firstOrNull ??
        mal('«tipo» tiene que ser ${Tipo.values.map((t) => t.name).join(', ')}.');
    final nivel = Nivel.values.where((t) => t.name == j['nivel']).firstOrNull ??
        mal('«nivel» tiene que ser ${Nivel.values.map((t) => t.name).join(', ')}.');
    final m = <String, Object?>{'nombre': nombre.trim()};
    for (final MapEntry(key: k, value: (defecto, min, max)) in _numeros.entries) {
      final v = j[k] ?? defecto ?? mal('Falta «$k».');
      if (v is! num || !v.isFinite || v < min || v > max) mal('«$k» tiene que estar entre $min y $max.');
      m[k] = v;
    }
    List<List<double>> puntos(String k, int n) {
      final v = j[k] ?? const [];
      if (v is! List) mal('«$k» tiene que ser una lista.');
      return [
        for (final p in v)
          if (p is List && p.length == n && p.every((c) => c is num && c.isFinite))
            [for (final c in p) (c as num).toDouble()]
          else
            mal('«$k»: cada punto son $n números.')
      ];
    }

    final zona = [for (final p in puntos('zona', 2)) (p[0], p[1])];
    if (zona.length < 3 || zona.length > 24) mal('«zona» necesita entre 3 y 24 puntos.');
    final prohibidas = [for (final p in puntos('prohibidas', 3)) (p[0], p[1], p[2])];
    if (prohibidas.length > 8) mal('Como mucho 8 zonas prohibidas.');
    final f = Ficha._(m, tipo, nivel, zona, prohibidas);
    if (f.velocidad > f.velocidadMax) mal('«velocidad» no puede pasar de «velocidad_max».');
    if (tipo.vuela && f.alturaMin >= f.alturaMax) mal('«altura_min» tiene que ser menor que «altura_max».');
    if (!tipo.puedeParar && f.radioGiro <= 0) mal('Un ${tipo.name} necesita «radio_giro».');
    if (!tipo.vuela && f.velocidadSinSensor < 0) {
      mal('Un ${tipo.name} necesita «velocidad_sin_sensor»: a cuánto va si no ve lo que tiene delante.');
    }
    return f;
  }
}
