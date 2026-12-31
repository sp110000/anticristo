// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/grafico.dart
//
// Los gráficos: qué enseñan, cómo se dibujan y cómo van en el archivo. En XLSX, DOCX y
// PPTX son gráficos de verdad, que otro programa puede cambiar, no una foto.

import 'dart:math' as math;

import 'package:xml/xml.dart';

import '../documentos/lector_office.dart';
import 'estilo.dart';
import 'formula.dart';
import 'lienzo.dart';
import 'obra.dart';

enum TipoGrafico {
  columnas('Columnas'),
  columnasApiladas('Columnas apiladas'),
  barras('Barras'),
  barrasApiladas('Barras apiladas'),
  lineas('Líneas'),
  areas('Áreas'),
  circular('Circular'),
  anillo('Anillo'),
  dispersion('Dispersión');

  const TipoGrafico(this.nombre);
  final String nombre;
  bool get redondo => this == circular || this == anillo;
  bool get tumbado => this == barras || this == barrasApiladas;
  bool get apilado => this == columnasApiladas || this == barrasApiladas;
}

class Serie {
  final String nombre;
  final List<double?> valores;
  final int? color;
  const Serie(this.nombre, this.valores, [this.color]);
}

class Grafico {
  final TipoGrafico tipo;
  final String titulo, ejeX, ejeY;
  final List<String> categorias;
  final List<Serie> series;
  final bool leyenda, valores;
  const Grafico(this.tipo, this.categorias, this.series,
      {this.titulo = '',
      this.ejeX = '',
      this.ejeY = '',
      this.leyenda = true,
      this.valores = false});

  Grafico con(
          {TipoGrafico? tipo,
          List<String>? categorias,
          List<Serie>? series,
          String? titulo,
          String? ejeX,
          String? ejeY,
          bool? leyenda,
          bool? valores}) =>
      Grafico(tipo ?? this.tipo, categorias ?? this.categorias,
          series ?? this.series,
          titulo: titulo ?? this.titulo,
          ejeX: ejeX ?? this.ejeX,
          ejeY: ejeY ?? this.ejeY,
          leyenda: leyenda ?? this.leyenda,
          valores: valores ?? this.valores);

  static const ejemplo = Grafico(TipoGrafico.columnas, [
    'Uno', 'Dos', 'Tres' //
  ], [
    Serie('Serie 1', [4, 7, 5])
  ]);

  /// Como tabla: la primera fila son las series; la primera columna, las categorías.
  List<List<String>> get tabla => [
        ['', for (final s in series) s.nombre],
        for (final (i, c) in categorias.indexed)
          [
            c,
            for (final s in series)
              switch (i < s.valores.length ? s.valores[i] : null) {
                final v? => escribirNumero(v),
                _ => ''
              }
          ]
      ];

  Grafico conTabla(List<List<String>> t) {
    final n = t.fold(1, (m, f) => math.max(m, f.length));
    return con(categorias: [
      for (final f in t.skip(1)) f.isEmpty ? '' : f[0]
    ], series: [
      for (var c = 1; c < n; c++)
        Serie(
            c < t.first.length && t.first[c].isNotEmpty
                ? t.first[c]
                : 'Serie $c',
            [
              for (final f in t.skip(1))
                c < f.length ? leerNumero(f[c])?.valor : null
            ],
            c - 1 < series.length ? series[c - 1].color : null)
    ]);
  }

  int colorDe(int i) => tipo.redondo ? _tono(i) : series[i].color ?? _tono(i);
  static int _tono(int i) {
    final c = coloresSerie[i % coloresSerie.length];
    return i < coloresSerie.length ? c : mezcla(c, 0x111111, .4);
  }

  // ───────────────────────────── Dibujo ─────────────────────────────

  /// Marcas redondas que cubren de [a] a [b].
  static List<double> marcas(double a, double b, [int cuantas = 5]) {
    if (a == b) b = a + 1;
    final bruto = (b - a) / cuantas;
    final p = math.pow(10, (math.log(bruto) / math.ln10).floor()).toDouble();
    final paso = p *
        [1, 2, 2.5, 5, 10]
            .firstWhere((k) => k * p >= bruto * .999, orElse: () => 10);
    final r = <double>[];
    for (var i = (a / paso).floor(); i <= (b / paso - 1e-9).ceil(); i++) {
      r.add(double.parse((i * paso).toStringAsPrecision(12)));
    }
    return r;
  }

  static String corto(double v, double mayor) => mayor >= 1e9
      ? '${escribirNumero(v / 1e9)} mil M'
      : mayor >= 1e6
          ? '${escribirNumero(v / 1e6)} M'
          : mayor >= 1e4
              ? '${escribirNumero(v / 1e3)} mil'
              : escribirNumero(v);

  /// [fondo] y [tinta]: los de la página o la diapositiva.
  void dibuja(Lienzo l, double x, double y, double w, double h,
      {int fondo = 0xFFFFFF,
      int tinta = 0x111111,
      String? familia,
      double escala = 1}) {
    if (w < 20 || h < 20) return;
    final gris = mezcla(tinta, fondo, .35), raya = mezcla(tinta, fondo, .85);
    final letra = Letra(familia: familia, cuerpo: 10 * escala, color: gris);
    final fuerte = letra.con(cuerpo: 14 * escala, negrita: true, color: tinta);
    final alto = Lienzo.altoLinea(letra);
    final m = 8 * escala;
    var x0 = x + m, x1 = x + w - m, y0 = y + m, y1 = y + h - m;
    if (titulo.isNotEmpty) {
      l.texto(l.recorta(titulo, fuerte, x1 - x0), x0, y0, fuerte);
      y0 += Lienzo.altoLinea(fuerte) + m / 2;
    }
    // Una sola serie no necesita leyenda: ya lo dice el título.
    final claves = tipo.redondo
        ? [for (final (i, c) in categorias.indexed) (c, _tono(i))]
        : [for (final (i, s) in series.indexed) (s.nombre, colorDe(i))];
    if (leyenda && claves.length > 1) {
      var lx = x0;
      for (final (n, c) in claves) {
        final t = l.recorta(n, letra, (x1 - x0) * .6),
            a = l.ancho(t, letra) + alto + m;
        if (lx + a > x1 + m && lx > x0) {
          lx = x0;
          y0 += alto * 1.2;
        }
        if (y0 > y1 - alto * 3) break;
        l.rect(lx, y0 + alto * .2, alto * .6, alto * .6,
            relleno: c, radio: 2 * escala);
        l.texto(t, lx + alto * .8, y0, letra);
        lx += a;
      }
      y0 += alto * 1.2 + m / 2;
    }
    if (series.isEmpty ||
        series.every((s) => s.valores.every((v) => v == null))) {
      return l.texto('Sin datos', x0, y0, letra);
    }
    if (tipo.redondo) {
      return _redondo(
          l, x0, y0, x1, y1, fondo, letra.con(color: tinta), escala);
    }
    final n = math.max(
        1,
        series.fold(
            categorias.length, (m, s) => math.max(m, s.valores.length)));
    String cat(int i) => i < categorias.length ? categorias[i] : '${i + 1}';
    double v(Serie s, int i) => i < s.valores.length ? s.valores[i] ?? 0 : 0;

    var bajo = 0.0, tope = 0.0;
    final equis = [
      for (var i = 0; i < n; i++) leerNumero(cat(i))?.valor ?? i + 1.0
    ];
    if (tipo.apilado) {
      for (var i = 0; i < n; i++) {
        var a = 0.0, b = 0.0;
        for (final s in series) {
          v(s, i) >= 0 ? a += v(s, i) : b += v(s, i);
        }
        tope = math.max(tope, a);
        bajo = math.min(bajo, b);
      }
    } else {
      final t = [for (final s in series) ...s.valores.whereType<double>()];
      tope = t.reduce(math.max);
      bajo = t.reduce(math.min);
      // Las líneas pueden no empezar en cero si se verían planas; las barras, nunca.
      final plana =
          (tipo == TipoGrafico.lineas || tipo == TipoGrafico.dispersion) &&
              bajo > 0 &&
              bajo > tope * .7;
      if (!plana) {
        tope = math.max(tope, 0);
        bajo = math.min(bajo, 0);
      }
    }
    final ms = marcas(bajo, tope);
    bajo = ms.first;
    tope = ms.last;
    final mayor = math.max(bajo.abs(), tope.abs());
    final textos = [for (final k in ms) corto(k, mayor)];

    if (ejeY.isNotEmpty) {
      l.texto(l.recorta(ejeY, letra, x1 - x0), x0, y0, letra);
      y0 += alto * 1.2;
    }
    if (ejeX.isNotEmpty) {
      y1 -= alto;
      l.textoEn(l.recorta(ejeX, letra, x1 - x0), (x0 + x1) / 2, y1, letra,
          Alinea.centro);
      y1 -= m / 2;
    }

    if (tipo.tumbado) {
      final izq = math.min(
          (x1 - x0) * .35,
          [for (var i = 0; i < n; i++) l.ancho(cat(i), letra)]
                  .reduce(math.max) +
              m);
      x0 += izq;
      y1 -= alto * 1.3;
      x1 -= l.ancho(textos.last, letra) / 2;
      double px(double k) => x0 + (k - bajo) / (tope - bajo) * (x1 - x0);
      for (final (i, k) in ms.indexed) {
        l.linea(px(k), y0, px(k), y1, color: raya, grueso: .75 * escala);
        l.textoEn(textos[i], px(k), y1 + alto * .2, letra, Alinea.centro);
      }
      final banda = (y1 - y0) / n;
      final por = tipo.apilado ? 1 : series.length;
      final g = math.min(24 * escala, banda * .72 / por);
      for (var i = 0; i < n; i++) {
        final cy = y0 + banda * (i + .5);
        l.textoEn(l.recorta(cat(i), letra, izq - m), x0 - m, cy - alto / 2,
            letra, Alinea.derecha);
        var a = 0.0, b = 0.0;
        for (final (j, s) in series.indexed) {
          final k = v(s, i);
          final desde = tipo.apilado ? (k >= 0 ? a : b) : 0.0;
          k >= 0 ? a += k : b += k;
          final yy = tipo.apilado ? cy - g / 2 : cy - g * por / 2 + g * j;
          final p = px(desde), q = px(desde + k);
          _barra(l, math.min(p, q), yy + escala * .5, (q - p).abs(), g - escala,
              colorDe(j),
              derecha: k >= 0,
              tumbada: true,
              r: tipo.apilado ? 0 : 4 * escala,
              fondo: fondo);
          if (valores && !tipo.apilado) {
            l.textoEn(
                corto(k, mayor),
                q + (k >= 0 ? m / 2 : -m / 2),
                yy + g / 2 - alto / 2,
                letra,
                k >= 0 ? Alinea.izquierda : Alinea.derecha);
          }
        }
      }
      l.linea(px(0), y0, px(0), y1, color: gris, grueso: escala);
      return;
    }

    x0 += textos.map((t) => l.ancho(t, letra)).reduce(math.max) + m;
    y0 += alto / 2;
    // Las categorías que no caben de lado se saltan, no se amontonan.
    final banda = (x1 - x0) / n;
    final disperso = tipo == TipoGrafico.dispersion;
    final anchos =
        [for (var i = 0; i < n; i++) l.ancho(cat(i), letra)].reduce(math.max);
    final salta =
        math.max(1, (math.min(anchos, 90 * escala) + m) / banda).ceil();
    y1 -= alto * 1.4;
    double py(double k) => y1 - (k - bajo) / (tope - bajo) * (y1 - y0);
    for (final (i, k) in ms.indexed) {
      l.linea(x0, py(k), x1, py(k),
          color: k == 0 ? gris : raya, grueso: .75 * escala);
      l.textoEn(textos[i], x0 - m, py(k) - alto / 2, letra, Alinea.derecha);
    }
    double centro(int i) => x0 + banda * (i + .5);
    if (disperso) {
      final mx = marcas(equis.reduce(math.min), equis.reduce(math.max));
      double px(double k) =>
          x0 + m + (k - mx.first) / (mx.last - mx.first) * (x1 - x0 - 2 * m);
      for (final k in mx) {
        l.textoEn(
            escribirNumero(k), px(k), y1 + alto * .3, letra, Alinea.centro);
      }
      for (final (j, s) in series.indexed) {
        for (var i = 0; i < s.valores.length && i < n; i++) {
          if (s.valores[i] case final k?) {
            l.circulo(px(equis[i]), py(k), 4.5 * escala,
                relleno: colorDe(j), borde: fondo, grueso: 1.5 * escala);
          }
        }
      }
      return;
    }
    for (var i = 0; i < n; i += salta) {
      l.textoEn(l.recorta(cat(i), letra, banda * salta - m / 2), centro(i),
          y1 + alto * .3, letra, Alinea.centro);
    }
    if (tipo == TipoGrafico.lineas || tipo == TipoGrafico.areas) {
      for (final (j, s) in series.indexed) {
        // Un hueco en los datos es un hueco en la línea.
        var tramo = <Punto>[];
        void suelta() {
          if (tramo.isEmpty) return;
          if (tipo == TipoGrafico.areas) {
            l.poligono([
              ...tramo,
              (tramo.last.$1, py(math.max(bajo, 0))),
              (tramo.first.$1, py(math.max(bajo, 0)))
            ], relleno: colorDe(j), opaco: .16);
          }
          if (tramo.length > 1) {
            l.poligono(tramo,
                borde: colorDe(j), grueso: 2 * escala, cerrado: false);
          }
          if (n <= 24) {
            for (final (a, b) in tramo) {
              l.circulo(a, b, 4 * escala,
                  relleno: colorDe(j), borde: fondo, grueso: 1.5 * escala);
            }
          }
          tramo = [];
        }

        for (var i = 0; i < n; i++) {
          final k = i < s.valores.length ? s.valores[i] : null;
          k == null ? suelta() : tramo.add((centro(i), py(k)));
        }
        suelta();
        if (valores) {
          for (var i = 0; i < s.valores.length && i < n; i += salta) {
            if (s.valores[i] case final k?) {
              l.textoEn(corto(k, mayor), centro(i), py(k) - alto - 4 * escala,
                  letra, Alinea.centro);
            }
          }
        }
      }
      return;
    }
    final por = tipo.apilado ? 1 : series.length;
    final g = math.min(36 * escala, banda * .72 / por);
    for (var i = 0; i < n; i++) {
      var a = 0.0, b = 0.0;
      for (final (j, s) in series.indexed) {
        final k = v(s, i);
        final desde = tipo.apilado ? (k >= 0 ? a : b) : 0.0;
        k >= 0 ? a += k : b += k;
        final xx =
            tipo.apilado ? centro(i) - g / 2 : centro(i) - g * por / 2 + g * j;
        final p = py(desde), q = py(desde + k);
        _barra(l, xx + escala * .5, math.min(p, q), g - escala, (q - p).abs(),
            colorDe(j),
            derecha: k >= 0,
            tumbada: false,
            r: tipo.apilado ? 0 : 4 * escala,
            fondo: fondo);
        if (valores && !tipo.apilado) {
          final t = corto(k, mayor);
          if (l.ancho(t, letra) <= math.max(g, banda / por) + m / 2) {
            l.textoEn(
                t, xx + g / 2, k >= 0 ? q - alto : q + 2, letra, Alinea.centro);
          }
        }
      }
    }
  }

  static void _barra(Lienzo l, double x, double y, double w, double h, int c,
      {required bool derecha,
      required bool tumbada,
      required double r,
      required int fondo}) {
    if (w <= 0 || h <= 0) return;
    // Redonda solo por donde acaba el dato. Sin redondeo es apilada: un hueco las separa.
    l.poligono(
        Lienzo.redondeado(x, y, w, h, r,
            izquierda: !tumbada || !derecha,
            derecha: !tumbada || derecha,
            arriba: tumbada || derecha,
            abajo: tumbada || !derecha),
        relleno: c,
        borde: r == 0 ? fondo : null,
        grueso: 1);
  }

  void _redondo(Lienzo l, double x0, double y0, double x1, double y1, int fondo,
      Letra letra, double escala) {
    final v = [for (final k in series.first.valores) math.max(0.0, k ?? 0)];
    final total = v.fold(0.0, (a, b) => a + b);
    if (total <= 0) return l.texto('Sin datos', x0, y0, letra);
    final cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
    final hueco = Lienzo.altoLinea(letra) * 1.3;
    final r =
        math.max(10.0, math.min(x1 - x0 - hueco * 3, y1 - y0 - hueco * 2) / 2);
    final dentro = tipo == TipoGrafico.anillo ? r * .58 : 0.0;
    var a = -math.pi / 2;
    for (final (i, k) in v.indexed) {
      if (k <= 0) continue;
      final b = a + k / total * 2 * math.pi;
      final pasos = math.max(2, ((b - a) / .06).ceil());
      List<Punto> arco(double radio, bool vuelta) => [
            for (var p = 0; p <= pasos; p++)
              () {
                final q = a + (b - a) * (vuelta ? pasos - p : p) / pasos;
                return (cx + radio * math.cos(q), cy + radio * math.sin(q));
              }()
          ];
      l.poligono([
        ...arco(r, false),
        if (dentro > 0) ...arco(dentro, true) else (cx, cy)
      ],
          relleno: _tono(i),
          borde: v.where((x) => x > 0).length > 1 ? fondo : null,
          grueso: 2 * escala);
      final parte = k / total;
      if (parte >= .04) {
        final med = (a + b) / 2, d = r + hueco * .75;
        final t = valores ? escribirNumero(k) : '${(parte * 100).round()} %';
        l.textoEn(
            t,
            cx + d * math.cos(med),
            cy + d * math.sin(med) - Lienzo.altoLinea(letra) / 2,
            letra,
            math.cos(med).abs() < .3
                ? Alinea.centro
                : math.cos(med) > 0
                    ? Alinea.izquierda
                    : Alinea.derecha);
      }
      a = b;
    }
  }

  // ───────────────────────────── Archivo ─────────────────────────────

  static const tipoPieza =
      'application/vnd.openxmlformats-officedocument.drawingml.chart+xml';

  /// La pieza `chartN.xml`. [cat] y [val]: de qué celdas salen, si salen de alguna.
  /// [libro]: el gráfico lleva dentro su propia hoja, enlazada como rId1.
  String xml(
      {String Function(int serie)? cat,
      String Function(int serie)? val,
      String Function(int serie)? nombre,
      bool libro = false}) {
    String t(String s) => Ooxml.texto(s);
    final n =
        series.fold(categorias.length, (m, s) => math.max(m, s.valores.length));
    String letras(int cuerpo, {bool negrita = false}) =>
        '<a:defRPr sz="${cuerpo * 100}" b="${negrita ? 1 : 0}"/>';
    String rotulo(String s, int cuerpo, bool negrita) => s.isEmpty
        ? ''
        : '<c:title><c:tx><c:rich><a:bodyPr/><a:p><a:pPr>${letras(cuerpo, negrita: negrita)}</a:pPr>'
            '<a:r><a:rPr lang="es" sz="${cuerpo * 100}" b="${negrita ? 1 : 0}"/><a:t>${t(s)}</a:t></a:r></a:p></c:rich></c:tx><c:overlay val="0"/></c:title>';
    final disperso = tipo == TipoGrafico.dispersion;
    final lineal = tipo == TipoGrafico.lineas || disperso;
    String color(int c) =>
        '<a:solidFill><a:srgbClr val="${hex(c)}"/></a:solidFill>';
    String serie(int i) {
      final s = series[i];
      final nums =
          '<c:formatCode>General</c:formatCode><c:ptCount val="${s.valores.length}"/>'
          '${[
        for (final (k, v) in s.valores.indexed)
          if (v != null) '<c:pt idx="$k"><c:v>$v</c:v></c:pt>'
      ].join()}';
      final fv = val?.call(i) ??
          'Hoja1!\$${letraColumna(i + 1)}\$2:\$${letraColumna(i + 1)}\$${n + 1}';
      final fc = cat?.call(i) ?? 'Hoja1!\$A\$2:\$A\$${n + 1}';
      final fn = nombre?.call(i) ?? 'Hoja1!\$${letraColumna(i + 1)}\$1';
      final cats = [
        for (var k = 0; k < n; k++)
          '<c:pt idx="$k"><c:v>${disperso ? leerNumero(k < categorias.length ? categorias[k] : '')?.valor ?? k + 1 : t(k < categorias.length ? categorias[k] : '')}</c:v></c:pt>'
      ].join();
      final x = disperso
          ? fc.isEmpty
              ? '<c:xVal><c:numLit><c:formatCode>General</c:formatCode><c:ptCount val="$n"/>$cats</c:numLit></c:xVal>'
              : '<c:xVal><c:numRef><c:f>${t(fc)}</c:f><c:numCache><c:formatCode>General</c:formatCode><c:ptCount val="$n"/>$cats</c:numCache></c:numRef></c:xVal>'
          : fc.isEmpty
              ? '<c:cat><c:strLit><c:ptCount val="$n"/>$cats</c:strLit></c:cat>'
              : '<c:cat><c:strRef><c:f>${t(fc)}</c:f><c:strCache><c:ptCount val="$n"/>$cats</c:strCache></c:strRef></c:cat>';
      final y =
          '<c:numRef><c:f>${t(fv)}</c:f><c:numCache>$nums</c:numCache></c:numRef>';
      final c = colorDe(i);
      return '<c:ser><c:idx val="$i"/><c:order val="$i"/>'
          '<c:tx>${fn.isEmpty ? '<c:v>${t(s.nombre)}</c:v>' : '<c:strRef><c:f>${t(fn)}</c:f><c:strCache><c:ptCount val="1"/><c:pt idx="0"><c:v>${t(s.nombre)}</c:v></c:pt></c:strCache></c:strRef>'}</c:tx>'
          '${tipo.redondo ? '' : '<c:spPr>${disperso ? '<a:ln w="25400"><a:noFill/></a:ln>' : lineal ? '<a:ln w="25400" cap="rnd">${color(c)}<a:round/></a:ln>' : tipo == TipoGrafico.areas ? '<a:solidFill><a:srgbClr val="${hex(c)}"><a:alpha val="35000"/></a:srgbClr></a:solidFill><a:ln w="25400">${color(c)}</a:ln>' : color(c)}</c:spPr>'}'
          '${lineal ? '<c:marker><c:symbol val="circle"/><c:size val="7"/><c:spPr>${color(c)}</c:spPr></c:marker>' : ''}'
          '${!lineal && !tipo.redondo && tipo != TipoGrafico.areas ? '<c:invertIfNegative val="0"/>' : ''}'
          '${tipo.redondo ? [
              for (var k = 0; k < s.valores.length; k++)
                '<c:dPt><c:idx val="$k"/><c:bubble3D val="0"/><c:spPr>${color(_tono(k))}<a:ln w="19050">${color(0xFFFFFF)}</a:ln></c:spPr></c:dPt>'
            ].join() : ''}'
          '${valores || tipo.redondo ? '<c:dLbls><c:showLegendKey val="0"/><c:showVal val="${valores ? 1 : 0}"/><c:showCatName val="0"/><c:showSerName val="0"/><c:showPercent val="${valores ? 0 : 1}"/><c:showBubbleSize val="0"/></c:dLbls>' : ''}'
          '$x${disperso ? '<c:yVal>$y</c:yVal><c:smooth val="0"/>' : '<c:val>$y</c:val>${lineal ? '<c:smooth val="0"/>' : ''}'}</c:ser>';
    }

    final todas = [
      for (var i = 0;
          i < (tipo.redondo ? math.min(1, series.length) : series.length);
          i++)
        serie(i)
    ].join();
    const ejes = '<c:axId val="111111"/><c:axId val="222222"/>';
    final cuerpo = switch (tipo) {
      TipoGrafico.circular =>
        '<c:pieChart><c:varyColors val="1"/>$todas<c:firstSliceAng val="0"/></c:pieChart>',
      TipoGrafico.anillo =>
        '<c:doughnutChart><c:varyColors val="1"/>$todas<c:firstSliceAng val="0"/><c:holeSize val="58"/></c:doughnutChart>',
      TipoGrafico.lineas =>
        '<c:lineChart><c:grouping val="standard"/><c:varyColors val="0"/>$todas<c:marker val="1"/>$ejes</c:lineChart>',
      TipoGrafico.areas =>
        '<c:areaChart><c:grouping val="standard"/><c:varyColors val="0"/>$todas$ejes</c:areaChart>',
      TipoGrafico.dispersion =>
        '<c:scatterChart><c:scatterStyle val="lineMarker"/><c:varyColors val="0"/>$todas$ejes</c:scatterChart>',
      _ =>
        '<c:barChart><c:barDir val="${tipo.tumbado ? 'bar' : 'col'}"/><c:grouping val="${tipo.apilado ? 'stacked' : 'clustered'}"/><c:varyColors val="0"/>$todas'
            '<c:gapWidth val="60"/>${tipo.apilado ? '<c:overlap val="100"/>' : ''}$ejes</c:barChart>',
    };
    String eje(int id, int cruza, String lado, String rot, bool valores,
            {bool reves = false}) =>
        '<c:${valores ? 'valAx' : 'catAx'}><c:axId val="$id"/><c:scaling><c:orientation val="${reves ? 'maxMin' : 'minMax'}"/></c:scaling><c:delete val="0"/><c:axPos val="$lado"/>'
        '${valores && lado != 'x' && id == 222222 ? '<c:majorGridlines><c:spPr><a:ln w="9525">${color(0xDDDDDD)}</a:ln></c:spPr></c:majorGridlines>' : ''}'
        '${rotulo(rot, 10, false)}<c:numFmt formatCode="General" sourceLinked="0"/><c:majorTickMark val="none"/><c:minorTickMark val="none"/><c:tickLblPos val="low"/>'
        '<c:crossAx val="$cruza"/><c:crosses val="${reves ? 'autoZero' : 'autoZero'}"/>'
        '${valores ? '<c:crossBetween val="${disperso ? 'midCat' : 'between'}"/>' : '<c:auto val="1"/><c:lblAlgn val="ctr"/><c:lblOffset val="100"/><c:noMultiLvlLbl val="0"/>'}</c:${valores ? 'valAx' : 'catAx'}>';
    final cuantas = tipo.redondo ? categorias.length : series.length;
    return '${Ooxml.cabecera}<c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<c:roundedCorners val="0"/><c:chart>${rotulo(titulo, 14, true)}<c:autoTitleDeleted val="${titulo.isEmpty ? 1 : 0}"/><c:plotArea><c:layout/>$cuerpo'
        '${tipo.redondo ? '' : tipo.tumbado ? eje(111111, 222222, 'l', ejeX, false, reves: true) + eje(222222, 111111, 't', ejeY, true) : eje(111111, 222222, 'b', ejeX, disperso) + eje(222222, 111111, 'l', ejeY, true)}</c:plotArea>'
        '${leyenda && cuantas > 1 ? '<c:legend><c:legendPos val="t"/><c:overlay val="0"/></c:legend>' : ''}'
        '<c:plotVisOnly val="1"/><c:dispBlanksAs val="gap"/></c:chart>'
        '${libro ? '<c:externalData r:id="rId1"><c:autoUpdate val="0"/></c:externalData>' : ''}</c:chartSpace>';
  }

  /// Lee una pieza de gráfico. [refs]: las celdas de cada serie (nombre, categorías, valores).
  static ({Grafico grafico, List<(String?, String?, String?)> refs})? lee(
      XmlElement? raiz) {
    final plot = raiz?.dentro('plotArea').firstOrNull;
    if (plot == null) return null;
    XmlElement? g;
    TipoGrafico? tipo;
    for (final e in plot.childElements) {
      final apilado = (e.hijo('grouping')?.at('val') ?? '').contains('tacked');
      tipo = switch (e.n) {
        'barChart' || 'bar3DChart' => e.hijo('barDir')?.at('val') == 'bar'
            ? (apilado ? TipoGrafico.barrasApiladas : TipoGrafico.barras)
            : (apilado ? TipoGrafico.columnasApiladas : TipoGrafico.columnas),
        'lineChart' ||
        'line3DChart' ||
        'stockChart' ||
        'radarChart' =>
          TipoGrafico.lineas,
        'areaChart' || 'area3DChart' => TipoGrafico.areas,
        'pieChart' || 'pie3DChart' || 'ofPieChart' => TipoGrafico.circular,
        'doughnutChart' => TipoGrafico.anillo,
        'scatterChart' || 'bubbleChart' => TipoGrafico.dispersion,
        _ => null
      };
      if (tipo != null) {
        g = e;
        break;
      }
    }
    if (g == null || tipo == null) return null;
    Map<int, String> puntos(XmlElement? e) => {
          for (final p in e?.dentro('pt') ?? const <XmlElement>[])
            int.tryParse(p.at('idx') ?? '') ?? 0: p.hijo('v')?.innerText ?? ''
        };
    List<String> lista(XmlElement? e) {
      final p = puntos(e);
      final n = math.min(
          5000,
          int.tryParse(e?.dentro('ptCount').firstOrNull?.at('val') ?? '') ??
              (p.isEmpty ? 0 : p.keys.reduce(math.max) + 1));
      return [for (var i = 0; i < n; i++) p[i] ?? ''];
    }

    String? f(XmlElement? e) => e?.dentro('f').firstOrNull?.innerText;
    var cats = <String>[];
    final series = <Serie>[], refs = <(String?, String?, String?)>[];
    for (final s in g.hijos('ser')) {
      final cx = s.hijo('cat') ?? s.hijo('xVal'),
          vx = s.hijo('val') ?? s.hijo('yVal');
      if (lista(cx) case final c when c.length > cats.length) cats = c;
      series.add(Serie(
          lista(s.hijo('tx')).firstOrNull ??
              s.hijo('tx')?.dentro('v').firstOrNull?.innerText ??
              'Serie ${series.length + 1}',
          [for (final v in lista(vx)) double.tryParse(v)],
          tipo.redondo
              ? null
              : deHex(
                  s.hijo('spPr')?.dentro('srgbClr').firstOrNull?.at('val'))));
      refs.add((f(s.hijo('tx')), f(cx), f(vx)));
    }
    if (series.isEmpty) return null;
    String rot(XmlElement? e) => [
          for (final t in e?.hijo('title')?.dentro('t') ?? const <XmlElement>[])
            t.innerText
        ].join();
    final ejes = [
      for (final e in plot.childElements)
        if (const {'catAx', 'valAx', 'dateAx'}.contains(e.n)) e
    ];
    return (
      grafico: Grafico(
          tipo,
          [
            for (final c in cats)
              double.tryParse(c) == null ? c : escribirNumero(double.parse(c))
          ],
          series,
          titulo: rot(raiz!.dentro('chart').firstOrNull),
          ejeX: rot(ejes.firstOrNull),
          ejeY: rot(ejes.elementAtOrNull(1)),
          leyenda: raiz.dentro('legend').isNotEmpty ||
              (tipo.redondo ? cats.length : series.length) < 2,
          valores: g.dentro('showVal').any((e) => e.at('val') == '1')),
      refs: refs
    );
  }
}
