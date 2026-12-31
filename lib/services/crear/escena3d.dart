// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/escena3d.dart
//
// Un objeto 3D hecho con piezas. El modelo dice qué partes tiene y cómo se unen;
// las posiciones, la malla y los archivos salen de aquí. Con coordenadas, un
// modelo pequeño apilaba cajas sueltas; con partes con nombre, no se pierde.
//
//   título: Mesa
//   tablero: caja marrón 4 0.2 2
//   patas: cilindro marrón 0.2 2 0.2 cuatro debajo de tablero
//
// Los números son ancho, alto y fondo.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../code/gramatica_code.dart';
import 'obra.dart';

/// La rueda es un cilindro con el eje de lado a lado; el prisma, un tejado a dos aguas.
enum Forma { caja, esfera, cilindro, cono, anillo, rueda, prisma }

enum Union {
  encima('encima de'),
  debajo('debajo de'),
  delante('delante de'),
  detras('detrás de'),
  izquierda('a la izquierda de'),
  derecha('a la derecha de'),
  lados('a los lados de'),
  junto('junto a');

  const Union(this.texto);
  final String texto;
}

typedef V3 = (double, double, double);

/// Una parte tal como se escribe.
class Pieza {
  final String nombre, de, ajuste;
  final Forma forma;
  final int color, cuantas;
  final V3 mide, gira;
  final Union? union;
  const Pieza(this.nombre, this.forma, this.color, this.mide,
      {this.cuantas = 1,
      this.union,
      this.de = '',
      this.ajuste = '',
      this.gira = (0, 0, 0)});
}

/// Una parte ya colocada: [en] es su centro.
class Cuerpo {
  final Forma forma;
  final int color;
  final V3 en, mide, gira;
  const Cuerpo(this.forma, this.color, this.en, this.mide,
      [this.gira = (0, 0, 0)]);
}

/// Un triángulo de la malla, visto desde fuera en sentido contrario al reloj.
class Cara {
  final V3 a, b, c;
  final int color;
  const Cara(this.a, this.b, this.c, this.color);

  V3 get normal {
    final u = (b.$1 - a.$1, b.$2 - a.$2, b.$3 - a.$3),
        v = (c.$1 - a.$1, c.$2 - a.$2, c.$3 - a.$3);
    final n = (
      u.$2 * v.$3 - u.$3 * v.$2,
      u.$3 * v.$1 - u.$1 * v.$3,
      u.$1 * v.$2 - u.$2 * v.$1
    );
    final l = math.sqrt(n.$1 * n.$1 + n.$2 * n.$2 + n.$3 * n.$3);
    return l == 0 ? (0, 1, 0) : (n.$1 / l, n.$2 / l, n.$3 / l);
  }
}

class Escena3D extends Obra {
  @override
  final String titulo;
  final List<Pieza> piezas;
  Escena3D(this.titulo, this.piezas);

  static const maxPiezas = 24;

  static const colores = {
    'blanco': 0xf2f2f2, 'negro': 0x222222, 'gris': 0x8a8f98, 'plata': 0xc4c9d0,
    'rojo': 0xd0342c, //
    'naranja': 0xf0862b, 'amarillo': 0xf5cf3a, 'verde': 0x3f9b4b,
    'azul': 0x2f6fd0, 'celeste': 0x7cc4ea,
    'morado': 0x7d4bb3, 'rosa': 0xef8fb3, 'marrón': 0x8a5a33, 'beige': 0xdcc49c,
    'dorado': 0xd4a531,
  };

  static const instrucciones = '''
Construyes objetos 3D con piezas. Responde solo con este formato, sin nada más:

título: <nombre del objeto>
<parte>: <pieza> <color> <ancho> <alto> <fondo>
<parte>: <pieza> <color> <ancho> <alto> <fondo> <dónde> <otra parte>

Piezas: caja, esfera, cilindro, cono, anillo, rueda, prisma (tejado).
Colores: blanco, negro, gris, plata, rojo, naranja, amarillo, verde, azul, celeste, morado, rosa, marrón, beige, dorado.
Dónde: encima de, debajo de, delante de, detrás de, a la izquierda de, a la derecha de, a los lados de, junto a. Si hay varias iguales, escribe antes dos o cuatro. Al final puedes añadir arriba, abajo, izquierda o derecha.

La primera parte es la principal. Cada parte se une a otra que ya está escrita. Usa de 4 a 14 partes, sin repetir ninguna, y termina.

Ejemplos:
título: Coche
carrocería: caja rojo 4 0.8 2
cabina: caja celeste 2 0.8 1.8 encima de carrocería
ruedas: rueda negro 0.3 0.9 0.9 cuatro a los lados de carrocería abajo
faros: esfera amarillo 0.3 0.3 0.2 dos delante de carrocería

título: Casa
paredes: caja beige 4 2.4 3
tejado: prisma rojo 4.6 1.4 3.4 encima de paredes
puerta: caja marrón 0.8 1.5 0.1 delante de paredes abajo
ventanas: caja celeste 0.7 0.7 0.1 dos delante de paredes arriba

título: Persona
torso: caja azul 1.2 1.6 0.7
cabeza: esfera beige 0.9 0.9 0.9 encima de torso
ojos: esfera negro 0.12 0.12 0.1 dos delante de cabeza arriba
brazos: cilindro azul 0.3 1.4 0.3 dos a los lados de torso arriba
piernas: cilindro negro 0.4 1.6 0.4 dos debajo de torso
zapatos: caja marrón 0.4 0.2 0.7 dos debajo de piernas''';

  static final gramatica = '''
root ::= pienso? "título: " [^ \\n] [^\\n]{0,60} "\\n" nombre ": " que "\\n" parte{2,${maxPiezas - 1}}
parte ::= nombre ": " que " " (("dos" | "cuatro") " ")? donde " " nombre (" " ("arriba" | "abajo" | "izquierda" | "derecha"))? "\\n"
que ::= (${_o(Forma.values.map((f) => f.name))}) " " (${_o(colores.keys)}) " " num " " num " " num
donde ::= ${_o(Union.values.map((u) => u.texto))}
nombre ::= [a-zñáéíóú] [a-zñáéíóú0-9]{1,20}
num ::= [0-9] [0-9]? ("." [0-9] [0-9]?)?
${GramaticaCode.pienso}
''';
  static String _o(Iterable<String> v) => v.map((x) => '"$x"').join(' | ');

  static String _llano(String s) {
    const de = 'áéíóúü', a = 'aeiouu';
    var r = s.toLowerCase();
    for (var i = 0; i < de.length; i++) {
      r = r.replaceAll(de[i], a[i]);
    }
    return r;
  }

  // Sobre el texto sin tildes: [_llano] no cambia las longitudes.
  static final _linea = RegExp(
      '^[-*\\s]*([a-z0-9_ñ ]+?)\\s*:\\s*(${Forma.values.map((f) => f.name).join('|')})s?\\s+'
      '(#[0-9a-f]{6}|[a-zñ]+)\\s+(\\d+(?:[.,]\\d+)?)\\s+(\\d+(?:[.,]\\d+)?)\\s+(\\d+(?:[.,]\\d+)?)'
      '(?:\\s+(una|dos|cuatro))?(?:\\s+(${Union.values.map((u) => _llano(u.texto)).join('|')})\\s+(?:(?:el|la|los|las)\\s+)?([a-z0-9_ñ ]+?))?'
      '(?:\\s+(arriba|abajo|izquierda|derecha))?(?:\\s+gira\\s+(-?\\d+)\\s+(-?\\d+)\\s+(-?\\d+))?\\s*\$');

  static final _colores = {
    for (final e in colores.entries) _llano(e.key): e.value
  };

  static Escena3D? leer(String guion) {
    var titulo = '';
    final piezas = <Pieza>[];
    for (final cruda in guion.split('\n')) {
      final l = cruda.replaceAll('**', '').trim();
      final t =
          RegExp(r'^t[ií]tulo\s*:\s*(.+)$', caseSensitive: false).firstMatch(l);
      if (t != null) {
        // Un segundo título es que ha empezado otro objeto.
        if (piezas.isNotEmpty) break;
        titulo = t[1]!.trim();
        continue;
      }
      final m = _linea.firstMatch(_llano(l));
      if (m == null || piezas.length >= maxPiezas) continue;
      double mide(int i) =>
          double.parse(m[i]!.replaceFirst(',', '.')).clamp(.02, 99).toDouble();
      final nombre = l
          .replaceFirst(RegExp(r'^[-*\s]+'), '')
          .split(':')
          .first
          .trim()
          .toLowerCase();
      final p = Pieza(
          nombre,
          Forma.values.byName(m[2]!),
          m[3]!.startsWith('#')
              ? int.parse(m[3]!.substring(1), radix: 16)
              : _colores[m[3]] ?? colores['gris']!,
          (mide(4), mide(5), mide(6)),
          cuantas: const {'dos': 2, 'cuatro': 4}[m[7]] ?? 1,
          union: m[8] == null
              ? null
              : Union.values.firstWhere((u) => _llano(u.texto) == m[8]),
          de: m[9] ?? '',
          ajuste: m[10] ?? '',
          gira: (
            double.parse(m[11] ?? '0'),
            double.parse(m[12] ?? '0'),
            double.parse(m[13] ?? '0')
          ));
      // «brazo a la izquierda» y «brazo a la derecha» son dos; el mismo sitio, no.
      if (piezas.any((q) =>
          q.nombre == p.nombre &&
          q.union == p.union &&
          q.de == p.de &&
          q.ajuste == p.ajuste)) {
        continue;
      }
      piezas.add(p);
    }
    return piezas.isEmpty
        ? null
        : Escena3D(titulo.isEmpty ? 'Objeto' : titulo, piezas);
  }

  /// Si ha vuelto a una parte que ya estaba: no va a decir nada nuevo.
  static bool seRepite(String guion) {
    final nombres = [
      for (final l
          in guion.substring(0, guion.lastIndexOf('\n') + 1).split('\n'))
        if (_linea.firstMatch(_llano(l.trim())) case final m?)
          '${m[1]}|${m[8]}|${m[9]}|${m[10]}'
    ];
    return nombres.toSet().length < nombres.length;
  }

  static String _num(double v) =>
      v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  @override
  String get guion => [
        'título: $titulo',
        for (final p in piezas)
          [
            '${p.nombre}: ${p.forma.name}',
            colores.entries
                    .where((c) => c.value == p.color)
                    .map((c) => c.key)
                    .firstOrNull ??
                '#${p.color.toRadixString(16).padLeft(6, '0')}',
            _num(p.mide.$1), _num(p.mide.$2), _num(p.mide.$3), //
            if (p.cuantas > 1) p.cuantas == 2 ? 'dos' : 'cuatro',
            if (p.union != null) '${p.union!.texto} ${p.de}',
            if (p.ajuste.isNotEmpty) p.ajuste,
            if (p.gira != (0.0, 0.0, 0.0))
              'gira ${p.gira.$1.round()} ${p.gira.$2.round()} ${p.gira.$3.round()}',
          ].join(' '),
      ].join('\n');

  // ───────────────────────────── Colocación ─────────────────────────────

  late final List<Cuerpo> cuerpos = _coloca();

  List<Cuerpo> _coloca() {
    final puestos = <String, List<Cuerpo>>{};
    final ocupado = <String, String>{};
    String? anterior;
    for (final p in piezas) {
      if (anterior == null) {
        puestos[p.nombre] = [
          Cuerpo(p.forma, p.color, (0, p.mide.$2 / 2, 0), p.mide, p.gira)
        ];
        anterior = p.nombre;
        continue;
      }
      final de = _llano(p.de);
      var padre = puestos.keys.where((n) => _llano(n) == de).firstOrNull ??
          puestos.keys
              .where((n) =>
                  de.length > 2 &&
                  (_llano(n).startsWith(de) || de.startsWith(_llano(n))))
              .firstOrNull ??
          (de.isEmpty ? anterior : puestos.keys.first);
      final union = p.union ?? Union.encima;
      // Si ese sitio ya tiene algo, lo nuevo va a continuación.
      if (union == Union.encima ||
          union == Union.debajo ||
          union == Union.junto) {
        String sitio() => '$padre|$union|${p.ajuste}';
        final vistos = <String>{};
        while (ocupado[sitio()] != null && vistos.add(padre)) {
          padre = ocupado[sitio()]!;
        }
        ocupado[sitio()] = p.nombre;
      }
      final padres = puestos[padre]!;
      // Dos pies debajo de dos piernas: uno en cada una.
      final cuantas =
          padres.length > 1 && p.cuantas <= padres.length ? 1 : p.cuantas;
      final nuevas = [for (final q in padres) ..._une(p, q, union, cuantas)];
      (puestos[p.nombre] ??= []).addAll(nuevas);
      anterior = p.nombre;
    }
    return [for (final c in puestos.values) ...c];
  }

  /// Hasta dónde llega [f] en el eje [eje] (0 x, 1 y, 2 z) y sentido [s], a [a] y [b]
  /// del centro en los otros dos. Todo va de 0 a 1.
  static double _llega(Forma f, int eje, double s, double a, double b) {
    double raiz(double v) => v <= 0 ? 0 : math.sqrt(v);
    return switch (f) {
      Forma.caja || Forma.anillo => 1,
      Forma.esfera => raiz(1 - a * a - b * b),
      Forma.cilindro => eje == 1 ? 1 : raiz(1 - a * a),
      Forma.rueda => eje == 0 ? 1 : raiz(1 - b * b),
      Forma.prisma => eje == 1
          ? (s < 0 ? 1 : 1 - a.abs())
          : eje == 0
              ? (1 - b) / 2
              : 1,
      Forma.cono => eje == 1
          ? (s < 0 ? 1 : 1 - 2 * raiz(a * a + b * b))
          : raiz(math.pow((1 - b) / 2, 2) - a * a),
    };
  }

  static List<Cuerpo> _une(Pieza p, Cuerpo q, Union union, int cuantas) {
    final h = [q.mide.$1 / 2, q.mide.$2 / 2, q.mide.$3 / 2],
        c = [p.mide.$1 / 2, p.mide.$2 / 2, p.mide.$3 / 2];
    final o = [q.en.$1, q.en.$2, q.en.$3];
    Cuerpo en(List<double> v) =>
        Cuerpo(p.forma, p.color, (v[0], v[1], v[2]), p.mide, p.gira);
    if (union == Union.junto) {
      final x = h[0] + math.max(c[0] * 3, h[0] * .5) + c[0];
      final alLado = p.ajuste == 'izquierda' ? -1 : 1;
      return [
        for (final s in cuantas == 1 ? [alLado] : [1, -1])
          en([o[0] + s * x, o[1] - h[1] + c[1], o[2]])
      ];
    }
    final eje = switch (union) {
      Union.encima || Union.debajo => 1,
      Union.delante || Union.detras => 2,
      _ => 0
    };
    // Los otros dos ejes: a es donde se reparten las copias y b, la altura (o el fondo).
    final (ia, ib) = switch (eje) { 0 => (2, 1), 1 => (0, 2), _ => (0, 1) };
    final sentidos = switch (union) {
      Union.lados => [1.0, -1.0],
      Union.debajo || Union.detras || Union.izquierda => [-1.0],
      _ => [1.0],
    };
    final porLado = math.max(1, cuantas ~/ sentidos.length);
    // Separadas lo justo para no pisarse; las patas, pegadas a las esquinas.
    double aparta(int i, double normal) => math.max(
        cuantas == 4 && eje == 1 ? h[i] - c[i] : h[i] * normal, c[i] * 1.05);
    final da = porLado == 1 ? [0.0] : [aparta(ia, .4), -aparta(ia, .4)];
    var db = porLado == 4 ? [aparta(ib, .4), -aparta(ib, .4)] : [0.0];
    var ajusteA = 0.0;
    // En una pared, una puerta llega al suelo; en una cara redonda se saldría.
    double frente(double cuanto) =>
        q.forma == Forma.caja ? math.max(0, h[1] - c[1]) * cuanto : h[1] * .35;
    switch (p.ajuste) {
      case 'arriba' when eje != 1:
        db = [
          for (final b in db)
            b + (eje == 0 ? math.max(0, h[1] - c[1]) : frente(.5))
        ];
      case 'abajo' when eje != 1:
        db = [
          for (final b in db)
            b - (eje == 0 ? h[1] : frente(c[1] > h[1] * .4 ? 1 : .6))
        ];
      case 'izquierda' when eje != 0:
        ajusteA = -h[0] * .5;
      case 'derecha' when eje != 0:
        ajusteA = h[0] * .5;
    }
    final curva = q.forma != Forma.caja || p.forma == Forma.esfera;
    return [
      for (final s in sentidos)
        for (final a in da)
          for (final b in db)
            en([0, 0, 0]
              ..[ia] = o[ia] + a + ajusteA
              ..[ib] = o[ib] + b
              // Metida un poco, para que se toquen de verdad al imprimir.
              ..[eje] = o[eje] +
                  s *
                      (h[eje] *
                              _llega(q.forma, eje, s, (a + ajusteA) / h[ia],
                                  b / h[ib]) +
                          c[eje] * (curva ? .8 : .94)))
    ];
  }

  // ─────────────────────────────── La malla ───────────────────────────────

  late final List<Cara> malla = [for (final c in cuerpos) ..._de(c)];

  static List<Cara> _de(Cuerpo p) {
    const lados = 24;
    final r = <(V3, V3, V3)>[];
    void cuatro(V3 a, V3 b, V3 c, V3 d) => r
      ..add((a, b, c))
      ..add((a, c, d));
    // Las caras grandes, en trozos: la vista las ordena por distancia, y una entera
    // taparía piezas que tiene delante.
    void pared(V3 a, V3 b, V3 c, V3 d) {
      V3 en(int i, int j) {
        final (u, v) = (i / 4, j / 4);
        double m(double a, double b, double c, double d) =>
            (a * (1 - u) + b * u) * (1 - v) + (d * (1 - u) + c * u) * v;
        return (
          m(a.$1, b.$1, c.$1, d.$1),
          m(a.$2, b.$2, c.$2, d.$2),
          m(a.$3, b.$3, c.$3, d.$3)
        );
      }

      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4; j++) {
          cuatro(en(i, j), en(i + 1, j), en(i + 1, j + 1), en(i, j + 1));
        }
      }
    }

    V3 aro(double radio, int i, double y) {
      final t = 2 * math.pi * (i % lados) / lados;
      return (radio * math.sin(t), y, radio * math.cos(t));
    }

    switch (p.forma) {
      case Forma.caja:
        const h = .5;
        pared((-h, -h, h), (h, -h, h), (h, h, h), (-h, h, h));
        pared((h, -h, -h), (-h, -h, -h), (-h, h, -h), (h, h, -h));
        pared((h, -h, h), (h, -h, -h), (h, h, -h), (h, h, h));
        pared((-h, -h, -h), (-h, -h, h), (-h, h, h), (-h, h, -h));
        pared((-h, h, h), (h, h, h), (h, h, -h), (-h, h, -h));
        pared((-h, -h, -h), (h, -h, -h), (h, -h, h), (-h, -h, h));
      case Forma.cilindro || Forma.cono || Forma.rueda:
        for (var i = 0; i < lados; i++) {
          r.add(((0, -.5, 0), aro(.5, i + 1, -.5), aro(.5, i, -.5)));
          if (p.forma == Forma.cono) {
            r.add((aro(.5, i, -.5), aro(.5, i + 1, -.5), (0, .5, 0)));
            continue;
          }
          r.add(((0, .5, 0), aro(.5, i, .5), aro(.5, i + 1, .5)));
          for (final y in const [-.5, -.25, .0, .25]) {
            cuatro(aro(.5, i, y), aro(.5, i + 1, y), aro(.5, i + 1, y + .25),
                aro(.5, i, y + .25));
          }
        }
      case Forma.prisma:
        const h = .5;
        r.add(((-h, -h, h), (h, -h, h), (0, h, h)));
        r.add(((h, -h, -h), (-h, -h, -h), (0, h, -h)));
        cuatro((h, -h, h), (h, -h, -h), (0, h, -h), (0, h, h));
        cuatro((-h, -h, -h), (-h, -h, h), (0, h, h), (0, h, -h));
        cuatro((-h, -h, -h), (h, -h, -h), (h, -h, h), (-h, -h, h));
      case Forma.esfera:
        const filas = 12;
        V3 punto(int f, int i) {
          if (f == 0) return (0, -.5, 0);
          if (f == filas) return (0, .5, 0);
          final t = math.pi * f / filas;
          return aro(.5 * math.sin(t), i, -.5 * math.cos(t));
        }
        for (var f = 0; f < filas; f++) {
          for (var i = 0; i < lados; i++) {
            if (f > 0) {
              r.add((punto(f, i), punto(f, i + 1), punto(f + 1, i + 1)));
            }
            if (f < filas - 1) {
              r.add((punto(f, i), punto(f + 1, i + 1), punto(f + 1, i)));
            }
          }
        }
      case Forma.anillo:
        const tubo = 10;
        V3 punto(int i, int j) {
          final t = 2 * math.pi * (j % tubo) / tubo;
          final (x, _, z) = aro(1, i, 0);
          final radio = .4 + .1 * math.cos(t);
          return (x * radio, .5 * math.sin(t), z * radio);
        }
        for (var i = 0; i < lados; i++) {
          for (var j = 0; j < tubo; j++) {
            cuatro(punto(i, j), punto(i + 1, j), punto(i + 1, j + 1),
                punto(i, j + 1));
          }
        }
    }
    final (gx, gy, gz) = (
      p.gira.$1 * math.pi / 180,
      p.gira.$2 * math.pi / 180,
      p.gira.$3 * math.pi / 180
    );
    V3 pon(V3 v) {
      if (p.forma == Forma.rueda) v = (v.$2, -v.$1, v.$3);
      var (x, y, z) = (v.$1 * p.mide.$1, v.$2 * p.mide.$2, v.$3 * p.mide.$3);
      (y, z) = (
        y * math.cos(gx) - z * math.sin(gx),
        y * math.sin(gx) + z * math.cos(gx)
      );
      (x, z) = (
        x * math.cos(gy) + z * math.sin(gy),
        -x * math.sin(gy) + z * math.cos(gy)
      );
      (x, y) = (
        x * math.cos(gz) - y * math.sin(gz),
        x * math.sin(gz) + y * math.cos(gz)
      );
      return (x + p.en.$1, y + p.en.$2, z + p.en.$3);
    }

    return [for (final (a, b, c) in r) Cara(pon(a), pon(b), pon(c), p.color)];
  }

  /// Esquinas de la caja que lo contiene todo.
  late final (V3, V3) limites = () {
    var (a, b, c) = (double.infinity, double.infinity, double.infinity);
    var (d, e, f) = (-double.infinity, -double.infinity, -double.infinity);
    for (final t in malla) {
      for (final v in [t.a, t.b, t.c]) {
        (a, b, c) = (math.min(a, v.$1), math.min(b, v.$2), math.min(c, v.$3));
        (d, e, f) = (math.max(d, v.$1), math.max(e, v.$2), math.max(f, v.$3));
      }
    }
    return ((a, b, c), (d, e, f));
  }();

  // ─────────────────────────────── Archivos ───────────────────────────────

  @override
  List<Formato> get formatos => [
        (extension: 'glb', boton: 'Guardar en 3D (GLB)', bytes: glb),
        (extension: 'stl', boton: 'Para imprimir (STL)', bytes: stl),
      ];

  /// STL binario, para imprimir: Z hacia arriba y el lado mayor de 100 mm. Cada
  /// pieza es un cuerpo cerrado; los programas de impresión unen los que se tocan.
  Uint8List stl() {
    final (min, max) = limites;
    final lado =
        [max.$1 - min.$1, max.$2 - min.$2, max.$3 - min.$3].reduce(math.max);
    final k = lado <= 0 ? 1.0 : 100 / lado;
    final d = ByteData(84 + 50 * malla.length)
      ..setUint32(80, malla.length, Endian.little);
    var o = 84;
    void pon(double v) {
      d.setFloat32(o, v, Endian.little);
      o += 4;
    }

    for (final t in malla) {
      final n = t.normal;
      for (final v in [n.$1, -n.$3, n.$2]) {
        pon(v);
      }
      for (final v in [t.a, t.b, t.c]) {
        pon((v.$1 - min.$1) * k);
        pon((max.$3 - v.$3) * k);
        pon((v.$2 - min.$2) * k);
      }
      o += 2;
    }
    return d.buffer.asUint8List();
  }

  /// glTF binario con los colores, para Blender, Unity o un visor.
  Uint8List glb() {
    final n = malla.length * 3;
    final datos = ByteData(n * 36);
    double lineal(int c) => math.pow(c / 255, 2.2).toDouble();
    var o = 0;
    void pon(V3 v) {
      for (final x in [v.$1, v.$2, v.$3]) {
        datos.setFloat32(o, x, Endian.little);
        o += 4;
      }
    }

    for (final t in malla) {
      pon(t.a);
      pon(t.b);
      pon(t.c);
    }
    for (final t in malla) {
      for (var i = 0; i < 3; i++) {
        pon(t.normal);
      }
    }
    for (final t in malla) {
      for (var i = 0; i < 3; i++) {
        pon((
          lineal(t.color >> 16 & 255),
          lineal(t.color >> 8 & 255),
          lineal(t.color & 255)
        ));
      }
    }
    final p = Float32List(3)
      ..setAll(0, [limites.$1.$1, limites.$1.$2, limites.$1.$3]);
    final q = Float32List(3)
      ..setAll(0, [limites.$2.$1, limites.$2.$2, limites.$2.$3]);
    final json = utf8.encode(jsonEncode({
      'asset': {'version': '2.0', 'generator': 'LILI'},
      'scene': 0,
      'scenes': [
        {
          'nodes': [0]
        }
      ],
      'nodes': [
        {'mesh': 0, 'name': titulo}
      ],
      'materials': [
        {
          'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': .8}
        }
      ],
      'meshes': [
        {
          'primitives': [
            {
              'attributes': {'POSITION': 0, 'NORMAL': 1, 'COLOR_0': 2},
              'material': 0
            }
          ]
        }
      ],
      'accessors': [
        for (var i = 0; i < 3; i++)
          {
            'bufferView': i,
            'componentType': 5126,
            'count': n,
            'type': 'VEC3',
            if (i == 0) 'min': p.toList(),
            if (i == 0) 'max': q.toList(),
          }
      ],
      'bufferViews': [
        for (var i = 0; i < 3; i++)
          {
            'buffer': 0,
            'byteOffset': i * n * 12,
            'byteLength': n * 12,
            'target': 34962
          }
      ],
      'buffers': [
        {'byteLength': n * 36}
      ],
    }));
    final relleno = (4 - json.length % 4) % 4;
    final cab = ByteData(20)
      ..setUint32(0, 0x46546C67, Endian.little)
      ..setUint32(4, 2, Endian.little)
      ..setUint32(8, 28 + json.length + relleno + n * 36, Endian.little)
      ..setUint32(12, json.length + relleno, Endian.little)
      ..setUint32(16, 0x4E4F534A, Endian.little);
    final cab2 = ByteData(8)
      ..setUint32(0, n * 36, Endian.little)
      ..setUint32(4, 0x004E4942, Endian.little);
    return (BytesBuilder()
          ..add(cab.buffer.asUint8List())
          ..add(json)
          ..add(List.filled(relleno, 0x20))
          ..add(cab2.buffer.asUint8List())
          ..add(datos.buffer.asUint8List()))
        .toBytes();
  }
}
