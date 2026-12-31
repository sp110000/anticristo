// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/pieza.dart
//
// De qué está hecha una lámina: textos, formas, líneas, imágenes, tablas y gráficos, cada
// uno en su sitio, y los temas y diseños que se ofrecen. Medidas en puntos.

import 'dart:math' as math;
import 'dart:typed_data';

import 'edicion.dart';
import 'estilo.dart';
import 'grafico.dart';
import 'lienzo.dart';
import 'maqueta.dart';
import 'parrafo.dart';

const _no = Object();

/// Un color, un degradado de [color] a [hasta], o una imagen.
class Fondo {
  final int color;
  final int? hasta;

  /// Hacia dónde va el degradado: 0, a la derecha; 90, hacia abajo.
  final double grados;
  final Uint8List? imagen;
  const Fondo(this.color, {this.hasta, this.grados = 90, this.imagen});

  /// El color sobre el que se lee la tinta.
  int get medio => hasta == null ? color : mezcla(color, hasta!, .5);

  void pinta(Lienzo l, List<Punto> p, {double opaco = 1}) {
    if (hasta case final b?) {
      l.degradado(p, color, b, grados, opaco: opaco);
    } else {
      l.poligono(p, relleno: color, opaco: opaco);
    }
  }

  Fondo cambia(int Function(int) f) => Fondo(f(color),
      hasta: hasta == null ? null : f(hasta!), grados: grados, imagen: imagen);
}

enum FormaPieza {
  rect('Rectángulo', 'rect'),
  redondeado('Rectángulo redondeado', 'roundRect'),
  elipse('Elipse', 'ellipse'),
  triangulo('Triángulo', 'triangle'),
  rombo('Rombo', 'diamond'),
  paralelogramo('Paralelogramo', 'parallelogram'),
  pentagono('Pentágono', 'pentagon'),
  hexagono('Hexágono', 'hexagon'),
  cheuron('Paso', 'chevron'),
  etiqueta('Etiqueta', 'homePlate'),
  derecha('Flecha a la derecha', 'rightArrow'),
  izquierda('Flecha a la izquierda', 'leftArrow'),
  arriba('Flecha hacia arriba', 'upArrow'),
  abajo('Flecha hacia abajo', 'downArrow'),
  doble('Flecha doble', 'leftRightArrow'),
  estrella('Estrella', 'star5'),
  corazon('Corazón', 'heart'),
  cruz('Cruz', 'mathPlus'),
  bocadillo('Bocadillo', 'wedgeRoundRectCallout'),
  linea('Línea', 'line'),
  libre('Dibujo', '');

  const FormaPieza(this.nombre, this.prst);

  /// Cómo se llama en un PPTX.
  final String nombre, prst;

  List<Punto> puntos(double x, double y, double w, double h) {
    List<Punto> de(List<(num, num)> p) =>
        [for (final (a, b) in p) (x + a * w, y + b * h)];
    // La punta de una flecha es tan larga como media anchura.
    final a = (math.min(w, h) / 2 / math.max(w, .01)).clamp(0, 1).toDouble(),
        b = (math.min(w, h) / 2 / math.max(h, .01)).clamp(0, 1).toDouble();
    switch (this) {
      case rect || libre:
        return de([(0, 0), (1, 0), (1, 1), (0, 1)]);
      case redondeado:
        return Lienzo.redondeado(x, y, w, h, math.min(w, h) * .16667);
      case elipse:
        return Lienzo.elipse(x, y, w, h);
      case triangulo:
        return de([(.5, 0), (1, 1), (0, 1)]);
      case rombo:
        return de([(.5, 0), (1, .5), (.5, 1), (0, .5)]);
      case paralelogramo:
        return de([(a / 2, 0), (1, 0), (1 - a / 2, 1), (0, 1)]);
      case pentagono:
        return de([(.5, 0), (1, .382), (.809, 1), (.191, 1), (0, .382)]);
      case hexagono:
        return de([
          (a / 2, 0), (1 - a / 2, 0), (1, .5), (1 - a / 2, 1), (a / 2, 1), //
          (0, .5)
        ]);
      case cheuron:
        return de([(0, 0), (1 - a, 0), (1, .5), (1 - a, 1), (0, 1), (a, .5)]);
      case etiqueta:
        return de([(0, 0), (1 - a, 0), (1, .5), (1 - a, 1), (0, 1)]);
      case derecha:
        return de([
          (0, .25), (1 - a, .25), (1 - a, 0), (1, .5), (1 - a, 1), //
          (1 - a, .75), (0, .75)
        ]);
      case izquierda:
        return de([
          (1, .25), (a, .25), (a, 0), (0, .5), (a, 1), (a, .75), (1, .75) //
        ]);
      case arriba:
        return de([
          (.25, 1), (.25, b), (0, b), (.5, 0), (1, b), (.75, b), (.75, 1) //
        ]);
      case abajo:
        return de([
          (.25, 0), (.25, 1 - b), (0, 1 - b), (.5, 1), (1, 1 - b), //
          (.75, 1 - b), (.75, 0)
        ]);
      case doble:
        final c = math.min(a, .5);
        return de([
          (0, .5), (c, 0), (c, .25), (1 - c, .25), (1 - c, 0), (1, .5), //
          (1 - c, 1), (1 - c, .75), (c, .75), (c, 1)
        ]);
      case estrella:
        return de([
          for (var i = 0; i < 10; i++)
            (
              .5 + (i.isEven ? .5257 : .2008) * math.sin(i * math.pi / 5),
              .5528 - (i.isEven ? .5528 : .2111) * math.cos(i * math.pi / 5)
            )
        ]);
      case corazon:
        return de([
          for (var i = 0; i < 48; i++)
            () {
              final t = i * math.pi / 24, s = math.sin(t);
              final yy = 13 * math.cos(t) -
                  5 * math.cos(2 * t) -
                  2 * math.cos(3 * t) -
                  math.cos(4 * t);
              return (.5 + s * s * s / 2, (12 - yy) / 29);
            }()
        ]);
      case cruz:
        return de([
          (.36, .1), (.64, .1), (.64, .36), (.9, .36), (.9, .64), (.64, .64), //
          (.64, .9), (.36, .9), (.36, .64), (.1, .64), (.1, .36), (.36, .36)
        ]);
      case bocadillo:
        final r = Lienzo.redondeado(x, y, w, h, math.min(w, h) * .16667);
        // La esquina de abajo a la derecha va primero: el pico, entre las dos de abajo.
        return [
          ...r.take(7),
          (x + w * .42, y + h),
          (x + w * .29, y + h * 1.125),
          (x + w * .17, y + h),
          ...r.skip(7)
        ];
      case linea:
        return [(x, y), (x + w, y + h)];
    }
  }
}

/// Qué hace un texto en su lámina.
enum Papel {
  libre('', 18),
  titular('ctrTitle', 54),
  titulo('title', 36),
  subtitulo('subTitle', 24),
  ideas('body', 24);

  const Papel(this.ph, this.cuerpo);
  final String ph;
  final double cuerpo;
  bool get esTitulo => this == titular || this == titulo;
  String get pista => switch (this) {
        titular || titulo => 'Título',
        subtitulo => 'Subtítulo',
        ideas => 'Ideas',
        libre => 'Texto'
      };
}

/// Cómo entra una pieza al presentar.
enum Entrada {
  ninguna('Siempre a la vista', 0),
  aparece('Aparecer', 1),
  funde('Fundirse', 10),
  sube('Subir', 2),
  barre('Barrido', 22),
  crece('Crecer', 23);

  const Entrada(this.nombre, this.preset);
  final String nombre;
  final int preset;
}

enum Transicion {
  ninguna('Ninguna', ''),
  fundido('Fundido', '<p:fade/>'),
  empuje('Empujar', '<p:push dir="l"/>'),
  barrido('Barrido', '<p:wipe dir="l"/>'),
  tapar('Tapar', '<p:cover dir="l"/>'),
  acercar('Acercar', '<p:zoom dir="in"/>');

  const Transicion(this.nombre, this.xml);
  final String nombre, xml;
}

enum Ancla {
  arriba('Arriba', 't'),
  medio('En medio', 'ctr'),
  abajo('Abajo', 'b');

  const Ancla(this.nombre, this.a);
  final String nombre, a;
}

/// Cuánto se quita de cada lado de una imagen, de 0 a 1.
typedef Recorte = ({double i, double a, double d, double b});

class Pieza {
  final double x, y, w, h, giro;
  final bool espejoH, espejoV;
  final Papel papel;
  final FormaPieza forma;

  /// Los puntos de un dibujo, de 0 a 1.
  final List<Punto>? trazo;
  final Fondo? relleno;
  final int? borde;
  final double grueso, opaco;
  final bool rayas, sombra;

  /// Las puntas de una línea.
  final bool puntaInicio, puntaFin;
  final List<Parrafo> texto;
  final Ancla ancla;
  final double margenX, margenY;
  final Imagen? imagen;
  final Recorte? recorte;
  final Grafico? grafico;
  final Entrada entrada;

  /// Con qué toque aparece; las que comparten turno aparecen juntas.
  final int turno;
  final bool porParrafos;

  /// Las que comparten grupo se eligen y se mueven juntas. 0: ninguno.
  final int grupo;

  const Pieza(this.x, this.y, this.w, this.h,
      {this.giro = 0,
      this.espejoH = false,
      this.espejoV = false,
      this.papel = Papel.libre,
      this.forma = FormaPieza.rect,
      this.trazo,
      this.relleno,
      this.borde,
      this.grueso = 1.5,
      this.opaco = 1,
      this.rayas = false,
      this.sombra = false,
      this.puntaInicio = false,
      this.puntaFin = false,
      this.texto = const [],
      this.ancla = Ancla.arriba,
      this.margenX = 7.2,
      this.margenY = 3.6,
      this.imagen,
      this.recorte,
      this.grafico,
      this.entrada = Entrada.ninguna,
      this.turno = 0,
      this.porParrafos = false,
      this.grupo = 0});

  /// Un texto suelto.
  factory Pieza.texto(double x, double y, double w, String t,
          {Letra letra = const Letra()}) =>
      Pieza(x, y, w, 32,
          texto: [Parrafo.rico(TipoParrafo.texto, Rico.de(t, letra))]);
  factory Pieza.tabla(double x, double y, double w, Tabla t) =>
      Pieza(x, y, w, 30.0 * t.filas.length,
          texto: [Parrafo.tabla(t)], margenX: 0, margenY: 0);

  Tabla? get tabla => texto.length == 1 ? texto.first.tabla : null;
  bool get esLinea => forma == FormaPieza.linea;
  bool get esObjeto => imagen != null || grafico != null;
  bool get conTexto => !esObjeto && !esLinea && forma != FormaPieza.libre;

  /// Una caja sin marco: crece con su texto en vez de encogerlo.
  bool get crece =>
      tabla != null ||
      conTexto &&
          papel == Papel.libre &&
          forma == FormaPieza.rect &&
          relleno == null &&
          borde == null;
  bool get escrita => texto.any((p) => !p.tipo.conTexto || !p.rico.esVacio);
  String get llano => [
        for (final p in texto)
          p.tabla == null
              ? p.texto
              : [
                  for (final f in p.tabla!.filas)
                    [for (final c in f) c.rico.texto].join('\t')
                ].join('\n')
      ].join('\n');
  String get nombre => imagen != null
      ? 'Imagen'
      : grafico != null
          ? 'Gráfico'
          : tabla != null
              ? 'Tabla'
              : esLinea || forma == FormaPieza.libre || relleno != null
                  ? forma.nombre
                  : papel.pista;

  Pieza con(
          {double? x,
          double? y,
          double? w,
          double? h,
          double? giro,
          bool? espejoH,
          bool? espejoV,
          Papel? papel,
          FormaPieza? forma,
          Object? relleno = _no,
          Object? borde = _no,
          double? grueso,
          double? opaco,
          bool? rayas,
          bool? sombra,
          bool? puntaInicio,
          bool? puntaFin,
          List<Parrafo>? texto,
          Ancla? ancla,
          Imagen? imagen,
          Object? recorte = _no,
          Grafico? grafico,
          Entrada? entrada,
          int? turno,
          bool? porParrafos,
          int? grupo}) =>
      Pieza(x ?? this.x, y ?? this.y, w ?? this.w, h ?? this.h,
          giro: giro ?? this.giro,
          espejoH: espejoH ?? this.espejoH,
          espejoV: espejoV ?? this.espejoV,
          papel: papel ?? this.papel,
          forma: forma ?? this.forma,
          trazo: trazo,
          relleno: identical(relleno, _no) ? this.relleno : relleno as Fondo?,
          borde: identical(borde, _no) ? this.borde : borde as int?,
          grueso: grueso ?? this.grueso,
          opaco: opaco ?? this.opaco,
          rayas: rayas ?? this.rayas,
          sombra: sombra ?? this.sombra,
          puntaInicio: puntaInicio ?? this.puntaInicio,
          puntaFin: puntaFin ?? this.puntaFin,
          texto: texto ?? this.texto,
          ancla: ancla ?? this.ancla,
          margenX: margenX,
          margenY: margenY,
          imagen: imagen ?? this.imagen,
          recorte: identical(recorte, _no) ? this.recorte : recorte as Recorte?,
          grafico: grafico ?? this.grafico,
          entrada: entrada ?? this.entrada,
          turno: turno ?? this.turno,
          porParrafos: porParrafos ?? this.porParrafos,
          grupo: grupo ?? this.grupo);

  /// Los puntos de su contorno, con sus espejos y sin girar.
  List<Punto> get contorno {
    final p = trazo == null
        ? forma.puntos(x, y, w, h)
        : [for (final (a, b) in trazo!) (x + a * w, y + b * h)];
    if (!espejoH && !espejoV) return p;
    return [
      for (final (a, b) in p)
        (espejoH ? 2 * x + w - a : a, espejoV ? 2 * y + h - b : b)
    ];
  }

  /// Un punto de la lámina, visto desde la pieza sin girar.
  Punto sinGiro(double px, double py) => _gira(px, py, -giro);
  Punto conGiro(double px, double py) => _gira(px, py, giro);
  Punto _gira(double px, double py, double g) {
    if (g == 0) return (px, py);
    final a = g * math.pi / 180, cx = x + w / 2, cy = y + h / 2;
    final dx = px - cx, dy = py - cy;
    return (
      cx + dx * math.cos(a) - dy * math.sin(a),
      cy + dx * math.sin(a) + dy * math.cos(a)
    );
  }

  bool contiene(double px, double py, [double cerca = 0]) {
    final (a, b) = sinGiro(px, py);
    if (esLinea) {
      final [(x1, y1), (x2, y2)] = contorno;
      final dx = x2 - x1, dy = y2 - y1, l2 = dx * dx + dy * dy;
      final t = l2 == 0
          ? 0.0
          : (((a - x1) * dx + (b - y1) * dy) / l2).clamp(0.0, 1.0);
      final ex = a - x1 - t * dx, ey = b - y1 - t * dy;
      return math.sqrt(ex * ex + ey * ey) <= math.max(6, grueso) + cerca;
    }
    return a >= x - cerca &&
        a <= x + w + cerca &&
        b >= y - cerca &&
        b <= y + h + cerca;
  }
}

// ───────────────────────────────── Temas ─────────────────────────────────

enum Adorno { nada, linea, banda, franja, esquina }

class Tema {
  final String nombre;
  final Fondo fondo;

  /// [suave]: lo secundario.
  final int tinta, suave;
  final int? tintaTitulo;
  final List<int> acentos;
  final String familia, familiaTitulo;
  final Adorno adorno;
  Tema(this.nombre, this.fondo, this.tinta, this.suave, this.acentos,
      {this.tintaTitulo,
      this.familia = 'Calibri',
      String? titulos,
      this.adorno = Adorno.nada})
      : familiaTitulo = titulos ?? familia;

  final _sobre = <int, Tema>{};

  /// Este tema con la tinta que se lee sobre el fondo propio de una lámina.
  Tema sobre(Fondo? f) {
    if (f == null || f.imagen != null) return this;
    final m = f.medio, t = tintaSobre(m);
    if (t == tintaSobre(fondo.medio)) return this;
    return _sobre[m] ??= Tema(nombre, f, t, mezcla(t, m, .35), acentos,
        familia: familia, titulos: familiaTitulo, adorno: adorno);
  }

  bool get oscuro => tintaSobre(fondo.medio) == 0xFFFFFF;

  /// Los colores que cambian al cambiar de tema, en su orden.
  List<int> get paleta => [
        tinta, fondo.color, suave, tintaTitulo ?? tinta, //
        for (var i = 0; i < 6; i++) acentos[i % acentos.length]
      ];

  List<Pieza> decor(Diseno d, double w, double h) {
    final c = Fondo(acentos.first);
    final grande = d == Diseno.portada || d == Diseno.seccion;
    Pieza r(double x, double y, double a, double b, [Fondo? f]) =>
        Pieza(x, y, a, b, relleno: f ?? c);
    return switch (adorno) {
      Adorno.nada => const [],
      Adorno.linea => d == Diseno.vacia
          ? const []
          : [r(w * .07 + 7.2, grande ? h * .24 : h * .065, 56, 5)],
      Adorno.banda => [r(0, 0, grande ? w * .035 : w * .015, h)],
      Adorno.franja =>
        grande ? [r(0, h * .86, w, h * .14)] : [r(0, h - 10, w, 10)],
      Adorno.esquina => [
          Pieza(grande ? w * .68 : w * .84, grande ? h * .5 : h * .72,
              grande ? w * .32 : w * .16, grande ? h * .5 : h * .28,
              forma: FormaPieza.libre,
              trazo: const [(1, 0), (1, 1), (0, 1)],
              relleno: c,
              opaco: grande ? .9 : .35)
        ],
    };
  }

  final _formas = <(Papel, bool, int?), Map<TipoParrafo, Forma>>{};

  /// La letra de los textos de [p]. Dentro de una forma se lee sobre su color.
  Map<TipoParrafo, Forma> formasDe(Pieza p) {
    final sobre = p.relleno?.medio;
    final dentro = p.papel == Papel.libre && !p.crece;
    return _formas[(p.papel, dentro, sobre)] ??= () {
      final t = p.papel.esTitulo;
      final l = Letra(
          familia: t ? familiaTitulo : familia,
          cuerpo: p.papel.cuerpo,
          negrita: t ? true : null,
          color: sobre != null
              ? (tintaSobre(sobre) == tintaSobre(fondo.medio)
                  ? tinta
                  : tintaSobre(sobre))
              : t
                  ? tintaTitulo ?? tinta
                  : p.papel == Papel.subtitulo
                      ? suave
                      : tinta);
      final f = Forma(l,
          interlinea: t ? .95 : 1.05,
          despues: p.papel == Papel.ideas ? 10 : 4,
          alinea: dentro ? Alinea.centro : Alinea.izquierda);
      return {
        TipoParrafo.texto: f,
        TipoParrafo.punto: f,
        TipoParrafo.numero: f
      };
    }();
  }

  static final todos = <Tema>[
    Tema(
        'Claro',
        const Fondo(0xFFFFFF),
        0x111111,
        0x5F6368,
        const [
          0xF47230, 0x257DE0, 0x00B894, 0xF2A600, 0x6A4CE2, 0xEC4647 //
        ],
        adorno: Adorno.linea),
    Tema('Liso', const Fondo(0xFFFFFF), 0x111111, 0x666666, const [
      0x333333, 0x257DE0, 0xF47230, 0x00B894, 0xF2A600, 0x6A4CE2 //
    ]),
    Tema(
        'Noche',
        const Fondo(0x12161F),
        0xF4F5F7,
        0xA9B1BD,
        const [
          0xF47230, 0x64B5F6, 0x5AD1B0, 0xFFCC80, 0xB39DDB, 0xE57373 //
        ],
        adorno: Adorno.linea),
    Tema(
        'Océano',
        const Fondo(0x0D3B66, hasta: 0x08203A, grados: 60),
        0xFFFFFF,
        0xBFD7EE,
        const [0x3FC1C9, 0xFFD166, 0x64B5F6, 0xF48FB1, 0x80CBC4, 0xFFAB91],
        adorno: Adorno.esquina),
    Tema(
        'Papel',
        const Fondo(0xFBF6EC),
        0x2B2420,
        0x7A6C5D,
        const [
          0x7F1D1D, 0xB7791F, 0x2F5D50, 0x34507A, 0x8A5A44, 0x5E4B8B //
        ],
        tintaTitulo: 0x7F1D1D,
        familia: 'Times New Roman',
        adorno: Adorno.linea),
    Tema(
        'Bosque',
        const Fondo(0xF3F7F1),
        0x1B2A20,
        0x5C6F62,
        const [
          0x1B5E20, 0x81A33A, 0xD9822B, 0x2A7F8E, 0x8D6E00, 0xA23E48 //
        ],
        tintaTitulo: 0x1B5E20,
        adorno: Adorno.banda),
    Tema(
        'Empresa',
        const Fondo(0xFFFFFF),
        0x1C2733,
        0x5B6B7B,
        const [
          0x1565C0, 0x00897B, 0xF2A600, 0x5E35B1, 0xC62828, 0x607D8B //
        ],
        tintaTitulo: 0x0D3B66,
        familia: 'Arial',
        adorno: Adorno.franja),
    Tema(
        'Atardecer',
        const Fondo(0x5B1A6E, hasta: 0xC2452D, grados: 45),
        0xFFFFFF,
        0xFFD9C7,
        const [0xFFD166, 0xFF8A65, 0xF48FB1, 0x80DEEA, 0xC5E1A5, 0xB39DDB],
        adorno: Adorno.linea),
    Tema(
        'Pizarra',
        const Fondo(0x24332C),
        0xF7F5E9,
        0xB9C4B8,
        const [
          0xFFE082, 0xF8BBD0, 0x90CAF9, 0xA5D6A7, 0xFFAB91, 0xCE93D8 //
        ],
        tintaTitulo: 0xFFE082),
  ];
  static Tema get normal => todos.first;
}

enum Diseno {
  portada('Portada'),
  contenido('Título e ideas'),
  columnas('Dos columnas'),
  seccion('Sección'),
  imagen('Ideas y hueco para una imagen'),
  titulo('Solo el título'),
  vacia('Vacía');

  const Diseno(this.nombre);
  final String nombre;

  List<Pieza> piezas(double w, double h) {
    final m = w * .07, a = w - 2 * m;
    Pieza p(Papel p, double x, double y, double w, double h, [Ancla? ancla]) =>
        Pieza(x, y, w, h, papel: p, ancla: ancla ?? Ancla.arriba, texto: [
          Parrafo.vacio(
              p == Papel.ideas ? TipoParrafo.punto : TipoParrafo.texto)
        ]);
    final t = p(Papel.titulo, m, h * .085, a, h * .15, Ancla.medio);
    final c = (a - 24) / 2;
    return switch (this) {
      portada => [
          p(Papel.titular, m, h * .27, a, h * .33, Ancla.medio),
          p(Papel.subtitulo, m, h * .62, a * .8, h * .16)
        ],
      contenido => [t, p(Papel.ideas, m, h * .27, a, h * .6)],
      columnas => [
          t,
          p(Papel.ideas, m, h * .27, c, h * .6),
          p(Papel.ideas, m + c + 24, h * .27, c, h * .6)
        ],
      seccion => [p(Papel.titular, m, h * .27, a, h * .4, Ancla.medio)],
      imagen => [t, p(Papel.ideas, m, h * .27, c, h * .6)],
      titulo => [t],
      vacia => const [],
    };
  }
}

// ───────────────────────────────── Dibujo ─────────────────────────────────

/// El mismo lienzo, corrido y a otra escala.
class Escalado extends Lienzo {
  final Lienzo l;
  final double k, dx, dy;
  const Escalado(this.l, this.k, this.dx, this.dy);
  @override
  void poligono(List<Punto> p,
          {int? relleno,
          int? borde,
          double grueso = 1,
          bool cerrado = true,
          bool aRayas = false,
          double opaco = 1}) =>
      l.poligono([for (final (x, y) in p) (dx + x * k, dy + y * k)],
          relleno: relleno,
          borde: borde,
          grueso: grueso * k,
          cerrado: cerrado,
          aRayas: aRayas,
          opaco: opaco);
  @override
  void degradado(List<Punto> p, int a, int b, double grados,
          {double opaco = 1}) =>
      l.degradado(
          [for (final (x, y) in p) (dx + x * k, dy + y * k)], a, b, grados,
          opaco: opaco);
  Letra _l(Letra t) => t.con(cuerpo: (t.cuerpo ?? Lienzo.cuerpoBase) * k);
  @override
  void texto(String t, double x, double y, Letra l) =>
      this.l.texto(t, dx + x * k, dy + y * k, _l(l));
  @override
  double ancho(String t, Letra l) => this.l.ancho(t, l);
  @override
  void imagen(Uint8List bytes, double x, double y, double w, double h,
          {double opaco = 1}) =>
      l.imagen(bytes, dx + x * k, dy + y * k, w * k, h * k, opaco: opaco);
  @override
  void girado(double cx, double cy, double grados, void Function() f) =>
      l.girado(dx + cx * k, dy + cy * k, grados, f);
  @override
  void recortado(double x, double y, double w, double h, void Function() f) =>
      l.recortado(dx + x * k, dy + y * k, w * k, h * k, f);
}

/// El texto de una pieza en su sitio: a qué escala cabe y dónde empieza.
class Acomodo {
  final Pieza p;
  final Maqueta m;
  final double k, x, y;
  const Acomodo._(this.p, this.m, this.k, this.x, this.y);

  static final _hechos = Expando<(double, Object, int, Maqueta, double)>();

  factory Acomodo(Lienzo l, Pieza p, Tema t) {
    final f = t.formasDe(p);
    final w = math.max(12.0, p.w - 2 * p.margenX),
        h = math.max(6.0, p.h - 2 * p.margenY);
    final viejo = _hechos[p.texto];
    Maqueta m;
    double k;
    // Igual de ancha y de alta, con la misma letra: ya está hecho.
    final clave = w * 10007 + (p.crece ? 0 : h);
    if (viejo != null &&
        viejo.$1 == clave &&
        identical(viejo.$2, f) &&
        viejo.$3 == Maqueta.version) {
      m = viejo.$4;
      k = viejo.$5;
    } else {
      k = 1;
      m = Maqueta(l, p.texto, formas: f, tira: w);
      if (!p.crece && m.fin > h + .5) {
        // La letra más grande con la que cabe, en veinteavos.
        var a = 5, b = 19;
        while (a < b) {
          final c = (a + b + 1) ~/ 2;
          final n = Maqueta(l, p.texto, formas: f, tira: w * 20 / c);
          n.fin * c / 20 <= h + .5 ? a = c : b = c - 1;
        }
        k = a / 20;
        m = Maqueta(l, p.texto, formas: f, tira: w / k);
      }
      _hechos[p.texto] = (clave, f, Maqueta.version, m, k);
    }
    final sobra = h - m.fin * k;
    return Acomodo._(
        p,
        m,
        k,
        p.x + p.margenX,
        p.y +
            p.margenY +
            switch (p.ancla) {
              Ancla.arriba => 0,
              Ancla.medio => sobra / 2,
              Ancla.abajo => sobra
            });
  }

  /// La altura que necesita una caja que crece.
  double get alto => m.fin * k + 2 * p.margenY;

  Sitio en(double px, double py) {
    final (a, b) = p.sinGiro(px, py);
    return m.en(0, (a - x) / k, (b - y) / k);
  }

  /// El cursor, sin girar: x, y, alto.
  (double, double, double) cursor(Sitio s) {
    final (_, a, b, h) = m.cursor(s);
    return (x + a * k, y + b * k, h * k);
  }

  void dibuja(Lienzo l, {int? hastaParrafo}) {
    final e = Escalado(l, k, x, y);
    if (hastaParrafo == null || hastaParrafo >= p.texto.length) {
      return m.dibuja(e, 0);
    }
    if (hastaParrafo <= 0) return;
    // Los que faltan por salir conservan su hueco.
    final (_, _, yy, _) = m.cursor(Sitio(hastaParrafo, 0));
    l.recortado(p.x - 40, p.y - 400, p.w + 80, y + yy * k - p.y + 400,
        () => m.dibuja(e, 0));
  }
}

void dibujaPieza(Lienzo l, Pieza p, Tema t, {int? hastaParrafo}) {
  void f() {
    final c = p.contorno;
    if (p.sombra && !p.esLinea) {
      for (final (d, o) in const [(5.0, .06), (3.5, .07), (2.0, .08)]) {
        l.poligono([for (final (x, y) in c) (x + d * .5, y + d)],
            relleno: 0, opaco: o * p.opaco);
      }
    }
    if (p.imagen case final i?) {
      final r = p.recorte;
      if (r == null) {
        l.imagen(i.bytes, p.x, p.y, p.w, p.h, opaco: p.opaco);
      } else {
        final w = p.w / math.max(.02, 1 - r.i - r.d),
            h = p.h / math.max(.02, 1 - r.a - r.b);
        l.recortado(
            p.x,
            p.y,
            p.w,
            p.h,
            () => l.imagen(i.bytes, p.x - r.i * w, p.y - r.a * h, w, h,
                opaco: p.opaco));
      }
    } else if (p.grafico case final g?) {
      if (p.relleno case final r?) r.pinta(l, c, opaco: p.opaco);
      g.dibuja(l, p.x, p.y, p.w, p.h,
          fondo: (p.relleno ?? t.fondo).medio,
          tinta: p.relleno == null ? t.tinta : tintaSobre(p.relleno!.medio),
          familia: t.familia,
          escala: (p.w / 420).clamp(.7, 1.8));
    } else if (p.relleno case final r? when !p.esLinea) {
      if (r.imagen case final b?) {
        l.recortado(p.x, p.y, p.w, p.h, () => l.imagen(b, p.x, p.y, p.w, p.h));
      } else {
        r.pinta(l, c, opaco: p.opaco);
      }
    }
    if (p.borde case final b?) {
      if (p.puntaInicio || p.puntaFin) {
        _conPuntas(l, p, c, b);
      } else {
        l.poligono(c,
            borde: b,
            grueso: p.grueso,
            aRayas: p.rayas,
            opaco: p.opaco,
            cerrado: !p.esLinea &&
                (p.forma != FormaPieza.libre || p.relleno != null));
      }
    }
    if (p.conTexto && p.escrita) {
      Acomodo(l, p, t).dibuja(l, hastaParrafo: hastaParrafo);
    }
  }

  p.giro == 0 ? f() : l.girado(p.x + p.w / 2, p.y + p.h / 2, p.giro, f);
}

void _conPuntas(Lienzo l, Pieza p, List<Punto> c, int color) {
  final q = [...c];
  final n = math.max(9.0, p.grueso * 3.6);
  void punta(int en, int de) {
    final (x, y) = c[en];
    final (a, b) = c[de];
    final d = math.sqrt((x - a) * (x - a) + (y - b) * (y - b));
    if (d < 1) return;
    final ux = (x - a) / d, uy = (y - b) / d, m = n * .45;
    l.poligono([
      (x, y),
      (x - ux * n - uy * m, y - uy * n + ux * m),
      (x - ux * n + uy * m, y - uy * n - ux * m)
    ], relleno: color, opaco: p.opaco);
    // La línea acaba dentro de la punta, para que no asome.
    q[en] = (x - ux * n * .7, y - uy * n * .7);
  }

  if (p.puntaFin) punta(c.length - 1, c.length - 2);
  if (p.puntaInicio) punta(0, 1);
  l.poligono(q,
      borde: color,
      grueso: p.grueso,
      cerrado: false,
      aRayas: p.rayas,
      opaco: p.opaco);
}
