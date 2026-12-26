// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'ficha.dart';
import 'guardian.dart';
import 'vehiculo.dart';

sealed class Paso {
  const Paso();
  Map<String, Object?> get json;
}

class Despegar extends Paso {
  const Despegar(this.altura);
  final double altura;
  @override
  Map<String, Object?> get json => {'accion': 'despegar', 'altura': altura};
  @override
  String toString() => 'Despegar hasta ${_m(altura)}';
}

class Ir extends Paso {
  const Ir(this.x, this.y, this.altura, this.velocidad);
  final double x, y, altura, velocidad;
  @override
  Map<String, Object?> get json =>
      {'accion': 'ir', 'x': x, 'y': y, 'altura': altura, 'velocidad': velocidad};
  @override
  String toString() => 'Ir a ${_m(x.abs())} al ${x < 0 ? 'oeste' : 'este'} y ${_m(y.abs())} al '
      '${y < 0 ? 'sur' : 'norte'}${altura > 0 ? ', a ${_m(altura)} de altura' : ''}, '
      'a ${_c(velocidad)} m/s';
}

class Esperar extends Paso {
  const Esperar(this.segundos);
  final double segundos;
  @override
  Map<String, Object?> get json => {'accion': 'esperar', 'segundos': segundos};
  @override
  String toString() => 'Esperar ${_c(segundos)} s';
}

class Volver extends Paso {
  const Volver();
  @override
  Map<String, Object?> get json => {'accion': 'volver'};
  @override
  String toString() => 'Volver a la base';
}

class Aterrizar extends Paso {
  const Aterrizar();
  @override
  Map<String, Object?> get json => {'accion': 'aterrizar'};
  @override
  String toString() => 'Aterrizar donde esté';
}

class Parar extends Paso {
  const Parar();
  @override
  Map<String, Object?> get json => {'accion': 'parar'};
  @override
  String toString() => 'Parar';
}

String _c(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
String _m(double v) => '${_c(v)} m';

/// Lo que se va a hacer, ya comprobado contra la ficha. Solo se construye con [Mision.lee].
class Mision {
  Mision._(this.ficha, this.motivo, this.pasos, this.metros, this.duracion);

  final Ficha ficha;
  final String motivo;
  final List<Paso> pasos;
  final double metros;
  final Duration duracion;

  static const pasosMax = 40;

  /// Identifica esta misión con esta ficha: aprobar una no aprueba otra parecida.
  late final String huella = sha256
      .convert(utf8.encode(jsonEncode([ficha.json, [for (final p in pasos) p.json]])))
      .toString()
      .substring(0, 16);

  /// Lo que admite cada máquina.
  static List<String> acciones(Tipo t) => [
        if (t.vuela) 'despegar',
        'ir',
        'esperar',
        'volver',
        if (t == Tipo.dron) 'aterrizar',
        if (!t.vuela) 'parar',
      ];

  /// La misión, o la lista de lo que está mal. [texto] viene de un modelo: no se fía de nada.
  static (Mision?, List<String>) lee(String texto, Ficha f,
      {double bateria = 1, String? biblioteca}) {
    final Object? j;
    try {
      j = jsonDecode(texto);
    } on FormatException {
      return (null, ['La respuesta no es JSON válido.']);
    }
    if (j is! Map) return (null, ['La respuesta tiene que ser un objeto con «pasos».']);
    final errores = <String>[];
    for (final k in j.keys) {
      if (k != 'pasos' && k != 'motivo') errores.add('Sobra el campo «$k».');
    }
    final lista = j['pasos'];
    if (lista is! List || lista.isEmpty) return (null, [...errores, 'Falta la lista «pasos».']);
    if (lista.length > pasosMax) return (null, [...errores, 'Como mucho $pasosMax pasos.']);

    if (f.tipo.vuela && (lista.first is! Map || (lista.first as Map)['accion'] != 'despegar')) {
      return (null, [...errores, 'El primer paso tiene que ser «despegar».']);
    }

    final pasos = <Paso>[];
    var altura = 0.0;
    for (final (i, p) in lista.indexed) {
      final n = i + 1;
      if (p is! Map) {
        errores.add('Paso $n: tiene que ser un objeto con «accion».');
        continue;
      }
      final a = p['accion'];
      if (!acciones(f.tipo).contains(a)) {
        errores.add('Paso $n: «$a» no vale. Un ${f.tipo.name} admite: ${acciones(f.tipo).join(', ')}.');
        continue;
      }
      final campos = switch (a) {
        'despegar' => const {'altura'},
        'ir' => {'x', 'y', 'velocidad', if (f.tipo.vuela) 'altura'},
        'esperar' => const {'segundos'},
        _ => const <String>{},
      };
      for (final k in p.keys) {
        if (k != 'accion' && !campos.contains(k)) errores.add('Paso $n ($a): sobra «$k».');
      }
      double? num_(String k, {double? defecto, double min = -1e6, double max = 1e6}) {
        final v = p[k] ?? defecto;
        if (v is num && v.isFinite && v >= min && v <= max) return v.toDouble();
        errores.add(v is num
            ? 'Paso $n ($a): «$k» es ${_c(v.toDouble())} y tiene que estar entre ${_c(min)} y ${_c(max)}.'
            : 'Paso $n ($a): falta «$k», un número.');
        return null;
      }

      switch (a) {
        case 'despegar':
          final z = num_('altura', min: max(f.alturaMin, 1), max: f.alturaMax);
          if (z != null) {
            pasos.add(Despegar(z));
            altura = z;
          }
        case 'ir':
          final x = num_('x'), y = num_('y');
          final z = f.tipo.vuela
              ? num_('altura', defecto: altura, min: f.alturaMin, max: f.alturaMax)
              : 0.0;
          final v = num_('velocidad', defecto: f.velocidad, min: 0.05, max: f.velocidadMax);
          if (x != null && y != null && z != null && v != null) {
            pasos.add(Ir(x, y, z, v));
            altura = z;
          }
        case 'esperar':
          final s = num_('segundos', min: 0, max: f.duracionMax.inSeconds.toDouble());
          if (s != null) pasos.add(Esperar(s));
        case 'volver':
          pasos.add(const Volver());
        case 'aterrizar':
          pasos.add(const Aterrizar());
        case 'parar':
          pasos.add(const Parar());
      }
    }
    if (errores.isNotEmpty) return (null, errores);

    bool acaba(Paso p) => p is Volver || p is Aterrizar || p is Parar;
    for (final (i, p) in pasos.indexed) {
      if (i > 0 && p is Despegar) errores.add('Paso ${i + 1}: solo se despega al principio.');
      if (i < pasos.length - 1 && acaba(p)) errores.add('Paso ${i + 1}: «${p.json['accion']}» es el final; no puede haber pasos detrás.');
    }
    if (!acaba(pasos.last)) {
      errores.add('El último paso tiene que ser ${[
        '«volver»',
        if (f.tipo == Tipo.dron) '«aterrizar»',
        if (!f.tipo.vuela) '«parar»'
      ].join(' o ')}.');
    }
    if (errores.isNotEmpty) return (null, errores);

    // El recorrido lo mira el mismo guardián que luego vigilará la marcha.
    final Guardian g;
    try {
      g = Guardian(f, ahora: 0, biblioteca: biblioteca);
    } on FichaInvalida catch (e) {
      return (null, [e.motivo]);
    }
    var x = 0.0, y = 0.0, z = 0.0, b = bateria, metros = 0.0, segundos = 0.0;
    try {
      for (final (i, p) in pasos.indexed) {
        final n = i + 1;
        g.vigila(Estado(t: 0, x: x, y: y, z: z, bateria: b.clamp(0, 1)), 0);
        if (g.motivos.isNotEmpty) {
          errores.add('Paso $n: ${g.motivos.map((m) => m.texto).join(', ')}.');
          break;
        }
        switch (p) {
          case Despegar(:final altura):
            segundos += altura / f.velocidadVertical;
            z = altura;
          case Ir(x: final x2, y: final y2, altura: final z2, :final velocidad):
            if (g.punto(x2, y2, z2, velocidad, 0) != Accion.pasa) {
              errores.add('Paso $n (ir a x=${_c(x2)}, y=${_c(y2)}): '
                  '${g.motivos.map((m) => m.texto).join(', ')}, al llegar o por el camino.${_rodeo(f, x, y, x2, y2)}');
            }
            final d = sqrt(pow(x2 - x, 2) + pow(y2 - y, 2));
            metros += d;
            segundos += d / velocidad + (z2 - z).abs() / f.velocidadVertical;
            b -= d / 1000 * f.bateriaPorKm;
            (x, y, z) = (x2, y2, z2);
          case Esperar(segundos: final s):
            segundos += s;
            // Quieto en el aire también gasta: como si avanzara a su velocidad normal.
            if (f.tipo.vuela) b -= s * f.velocidad / 1000 * f.bateriaPorKm;
          case Volver():
            if (!g.vueltaLibre) {
              errores.add('Paso $n: en línea recta hasta la base hay una zona prohibida. '
                  'Añade antes pasos «ir» que la rodeen.${_rodeo(f, x, y, 0, 0)}');
            }
            final d = sqrt(x * x + y * y);
            metros += d;
            segundos += d / f.velocidad + z / f.velocidadVertical;
          case Aterrizar():
            segundos += z / f.velocidadVertical;
          case Parar():
            break;
        }
        if (errores.isNotEmpty) break; // el resto depende de este paso
      }
    } finally {
      g.cierra();
    }
    final tope = f.duracionMax.inSeconds * 0.8;
    if (errores.isEmpty && segundos > tope) {
      errores.add('Tarda unos ${_c(segundos)} s y el máximo prudente es ${_c(tope)} s.');
    }
    if (errores.isNotEmpty) return (null, errores);
    final m = j['motivo'];
    return (
      Mision._(f, m is String ? m.trim() : '', List.unmodifiable(pasos), metros,
          Duration(seconds: segundos.ceil())),
      const []
    );
  }

  /// Por dónde pasar para no cruzar una zona prohibida entre dos puntos. Es una pista: lo que
  /// se proponga se vuelve a comprobar entero.
  static String _rodeo(Ficha f, double ax, double ay, double bx, double by) {
    final l = sqrt(pow(bx - ax, 2) + pow(by - ay, 2));
    if (l < 1) return '';
    final ux = (bx - ax) / l, uy = (by - ay) / l;
    for (final (cx, cy, r) in f.prohibidas) {
      final a = (cx - ax) * ux + (cy - ay) * uy, lado = (cx - ax) * uy - (cy - ay) * ux;
      final libre = r + f.margen + (f.tipo.puedeParar ? 0 : f.radioGiro), cerca = min(a, l - a);
      if (lado.abs() >= libre || cerca <= libre * 1.05) continue;
      // Lo bastante lejos para que tampoco la rocen los dos tramos hasta ese punto.
      final h = libre / sqrt(1 - pow(libre / cerca, 2)) * 1.1 + 1;
      for (final s in lado > 0 ? const [1, -1] : const [-1, 1]) {
        final x = cx - s * uy * h, y = cy + s * ux * h;
        if (_dentro(f.zona, x, y)) return ' Pasa antes por x=${x.round()}, y=${y.round()}.';
      }
    }
    return '';
  }

  static bool _dentro(List<(double, double)> zona, double x, double y) {
    var si = false;
    for (var i = 0, j = zona.length - 1; i < zona.length; j = i++) {
      final (ax, ay) = zona[i];
      final (bx, by) = zona[j];
      if ((ay > y) != (by > y) && x < (bx - ax) * (y - ay) / (by - ay) + ax) si = !si;
    }
    return si;
  }

  /// Lo que lee la persona antes de aprobar.
  String get resumen => [
        '${ficha.nombre} (${ficha.tipo.name}, ${ficha.nivel.name})',
        if (motivo.isNotEmpty) motivo,
        for (final (i, p) in pasos.indexed) '${i + 1}. $p',
        '${_m(metros)} de recorrido, unos ${duracion.inSeconds} s. Huella $huella',
      ].join('\n');
}
