// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/maqueta.dart
//
// Coloca los párrafos en sus páginas, línea a línea. De aquí salen lo que se ve al
// escribir, dónde cae el cursor y el PDF: son la misma cuenta.

import 'dart:math' as math;

import 'edicion.dart';
import 'estilo.dart';
import 'lienzo.dart';
import 'parrafo.dart';

/// Una línea en su sitio. [x] e [y] son de la página.
class Renglon {
  final Sitio de;
  final Linea linea;
  final int pagina;
  final double x, y, ancho;
  final Alinea alinea;

  /// El punto o el número de una lista, y a la derecha de qué se pone.
  final (String, Letra)? marca;
  const Renglon(
      this.de, this.linea, this.pagina, this.x, this.y, this.ancho, this.alinea,
      [this.marca]);
  double get alto => linea.alto;
}

/// Una imagen, un gráfico, un fondo o la línea de una tabla.
class Cuadro {
  final int p, pagina;
  final double x, y, ancho, alto;
  final void Function(Lienzo l) pinta;

  /// Se puede elegir tocándolo.
  final bool objeto;
  const Cuadro(
      this.p, this.pagina, this.x, this.y, this.ancho, this.alto, this.pinta,
      {this.objeto = false});
}

typedef Medido = ({
  double ancho,
  Letra base,
  double interlinea,
  List<Linea> lineas
});

class Maqueta {
  final Lienzo l;
  final List<Parrafo> parrafos;
  final Map<TipoParrafo, Forma> formas;
  final Pagina pagina;

  /// Una tira sin páginas del ancho dicho, para pantallas estrechas y cajas de texto.
  final double? tira;
  final String titulo;

  final renglones = <Renglon>[];
  final cuadros = <Cuadro>[];
  int paginas = 1;

  /// Dónde acaba lo último de la última página.
  double fin = 0;

  // Lo ya medido de cada párrafo y cada celda: al teclear solo se mide el que cambia.
  static final _hecho = Expando<Medido>();
  static int _version = 0;
  static int get version => _version;
  static void olvida() => _version++;
  static final _con = Expando<int>();

  Maqueta(this.l, this.parrafos,
      {this.formas = formasNormales,
      this.pagina = const Pagina(),
      this.tira,
      this.titulo = ''}) {
    _coloca();
  }

  static const sangria = 24.0, hueco = 5.0;
  double get _izq => tira == null ? pagina.izquierda : 0;
  double get _arriba => tira == null ? pagina.arriba : 0;
  double get _util => tira ?? pagina.util;
  double get _abajo =>
      tira == null ? pagina.alto - pagina.abajo : double.infinity;

  Forma formaDe(Parrafo p) =>
      formas[p.tipo] ??
      formas[TipoParrafo.texto] ??
      const Forma(Letra(cuerpo: 11));

  List<Linea> _mide(
      Object de, Rico r, double ancho, Letra base, double interlinea) {
    final m = _hecho[de];
    if (m != null &&
        _con[de] == _version &&
        m.ancho == ancho &&
        m.base == base &&
        m.interlinea == interlinea) {
      return m.lineas;
    }
    final n = reparte(l, r, math.max(20, ancho), base, interlinea: interlinea);
    _hecho[de] = (ancho: ancho, base: base, interlinea: interlinea, lineas: n);
    _con[de] = _version;
    return n;
  }

  /// El número de cada párrafo de lista. Una lista nueva empieza en 1.
  static List<int> numeros(List<Parrafo> ps) {
    final cuenta = List.filled(9, 0), r = <int>[];
    for (final p in ps) {
      if (!p.tipo.esLista) {
        // Un objeto en medio no corta la lista.
        if (p.tipo.conTexto) cuenta.fillRange(0, 9, 0);
        r.add(0);
        continue;
      }
      cuenta.fillRange(p.nivel + 1, 9, 0);
      r.add(p.tipo == TipoParrafo.numero ? ++cuenta[p.nivel] : 0);
      if (p.tipo == TipoParrafo.punto) cuenta[p.nivel] = 0;
    }
    return r;
  }

  static const vinetas = ['•', '◦', '▪'];
  static String marcaDe(int nivel, int n) => switch (nivel % 3) {
        0 => '$n.',
        1 => '${String.fromCharCode(97 + (n - 1) % 26)}.',
        _ => '${_romano(n)}.'
      };
  static String _romano(int n) {
    const v = [
      (100, 'c'),
      (90, 'xc'),
      (50, 'l'),
      (40, 'xl'),
      (10, 'x'),
      (9, 'ix'),
      (5, 'v'),
      (4, 'iv'),
      (1, 'i')
    ];
    final b = StringBuffer();
    for (final (k, s) in v) {
      while (n >= k) {
        b.write(s);
        n -= k;
      }
    }
    return '$b';
  }

  void _coloca() {
    var pag = 0, y = _arriba, antes = 0.0;
    final nums = numeros(parrafos);
    final titulos = <(int, int)>[]; // Párrafo y página, para el índice.
    final indices = <(int, int, double)>[];
    void nueva() {
      pag++;
      y = _arriba;
      antes = 0;
    }

    double sitio(Parrafo p, Forma f) {
      final a = p.antes ?? f.antes;
      return y == _arriba ? 0 : math.max(antes, a);
    }

    for (final (i, p) in parrafos.indexed) {
      final f = formaDe(p);
      final despues = p.despues ?? f.despues;
      switch (p.tipo) {
        case TipoParrafo.salto:
          final yy = y + antes;
          final enPag = pag;
          cuadros
              .add(Cuadro(i, enPag, _izq, yy, _util, 14, (l) {}, objeto: true));
          if (tira == null) {
            nueva();
          } else {
            y = yy + 14;
            antes = 4;
          }
        case TipoParrafo.indice:
          y += sitio(p, f);
          indices.add((i, pag, y));
          final n = parrafos
              .where((x) => (x.tipo.nivel ?? 0) > 0 && !x.rico.esVacio)
              .length;
          final alto = math.max(1, n) * 18.0;
          for (var k = 0; k < math.max(1, n); k++) {
            if (y + 18 > _abajo) nueva();
            y += 18;
          }
          if (alto == 0) y += 18;
          antes = 8;
        case TipoParrafo.imagen || TipoParrafo.grafico:
          final margen = p.nivel * sangria;
          var w = (_util - margen) * p.ancho.clamp(.05, 1.0);
          var h = w * (p.imagen?.proporcion ?? .6);
          // Lo que no cabe en una página se encoge.
          final tope = tira == null ? _abajo - _arriba : 4000.0;
          if (h > tope) {
            w *= tope / h;
            h = tope;
          }
          var yy = y + sitio(p, f);
          if (yy + h > _abajo + .5 && y > _arriba) {
            nueva();
            yy = y;
          }
          final x = _izq +
              margen +
              switch (p.alinea ?? Alinea.centro) {
                Alinea.izquierda || Alinea.justificado => 0.0,
                Alinea.centro => (_util - margen - w) / 2,
                Alinea.derecha => _util - margen - w
              };
          cuadros.add(Cuadro(i, pag, x, yy, w, h, (l) {
            if (p.imagen case final g?) {
              l.imagen(g.bytes, x, yy, w, h);
            } else {
              p.grafico!
                  .dibuja(l, x, yy, w, h, escala: (w / 420).clamp(.6, 1.3));
            }
          }, objeto: true));
          y = yy + h;
          antes = despues;
        case TipoParrafo.tabla:
          y += sitio(p, f);
          (pag, y) = _tabla(i, p.tabla!, pag, y, p.nivel * sangria);
          antes = 10;
        default:
          final base = f.letra;
          final margen = (p.nivel +
                  (p.tipo.esLista || p.tipo == TipoParrafo.cita ? 1 : 0)) *
              sangria;
          final lineas = _mide(
              p, p.rico, _util - margen, base, p.interlinea ?? f.interlinea);
          var yy = y + sitio(p, f);
          // Un título no se queda solo al final de la página.
          if (p.tipo.nivel != null && y > _arriba) {
            final alto = lineas.fold(0.0, (s, x) => s + x.alto);
            if (yy + alto + 40 > _abajo) {
              nueva();
              yy = y;
            }
          }
          y = yy;
          if ((p.tipo.nivel ?? 0) > 0 && !p.rico.esVacio) titulos.add((i, pag));
          // Una línea suelta en la página siguiente se lleva otra consigo.
          var corta = lineas.length;
          if (lineas.length > 2) {
            final h = lineas.fold(0.0, (s, x) => s + x.alto);
            if (y + h > _abajo && y + h - lineas.last.alto <= _abajo) {
              corta = lineas.length - 2;
            }
          }
          var desdeY = y;
          void fondo() {
            if (p.fondo case final c?) {
              final a = desdeY, h = y - desdeY, x = _izq + margen;
              cuadros.add(Cuadro(
                  i,
                  pag,
                  x,
                  a,
                  _util - margen,
                  h,
                  (l) => l.rect(x - 4, a - 2, _util - margen + 8, h + 4,
                      relleno: c)));
            }
          }

          for (final (k, li) in lineas.indexed) {
            if ((y + li.alto > _abajo + .5 || k == corta) && y > _arriba) {
              fondo();
              nueva();
              desdeY = y;
            }
            (String, Letra)? marca;
            if (k == 0 && p.tipo.esLista) {
              final le =
                  (p.rico.esVacio ? const Letra() : p.rico.tramos.first.letra)
                      .sobre(base);
              marca = (
                p.tipo == TipoParrafo.punto
                    ? vinetas[p.nivel % 3]
                    : marcaDe(p.nivel, nums[i]),
                le.con(
                    subrayado: false,
                    tachado: false,
                    enlace: null,
                    resalte: null)
              );
            }
            renglones.add(Renglon(Sitio(i, 0), li, pag, _izq + margen, y,
                _util - margen, p.alinea ?? f.alinea, marca));
            y += li.alto;
          }
          fondo();
          antes = despues;
      }
    }
    fin = y;
    paginas = pag + 1;
    for (final (i, pg, y0) in indices) {
      _indice(i, pg, y0, titulos);
    }
  }

  void _indice(int i, int pag, double y, List<(int, int)> titulos) {
    const letra = Letra(cuerpo: 11);
    if (titulos.isEmpty) {
      cuadros.add(Cuadro(
          i,
          pag,
          _izq,
          y,
          _util,
          18,
          (l) => l.texto('El índice sale de los apartados.', _izq, y + 2,
              letra.con(color: 0x888888)),
          objeto: true));
      return;
    }
    for (final (p, n) in titulos) {
      if (y + 18 > _abajo) {
        pag++;
        y = _arriba;
      }
      final yy = y, x = _izq + (parrafos[p].tipo.nivel! - 1) * 16;
      cuadros.add(Cuadro(i, pag, _izq, yy, _util, 18, (l) {
        final num = '${n + 1}', fin = _izq + _util, wn = l.ancho(num, letra);
        final t = l.recorta(
            parrafos[p].texto.replaceAll('\n', ' '), letra, fin - x - wn - 24);
        l.texto(t, x, yy + 2, letra);
        if (tira != null) return;
        l.texto(num, fin - wn, yy + 2, letra);
        final a = x + l.ancho(t, letra) + 6,
            b = fin - wn - 6,
            paso = l.ancho('.', letra) * 1.8;
        for (var q = b - paso; q > a; q -= paso) {
          l.texto('.', q, yy + 2, letra.con(color: 0x888888));
        }
      }, objeto: true));
      y += 18;
    }
  }

  (int, double) _tabla(int p, Tabla t, int pag, double y, double margen) {
    final x0 = _izq + margen, w = _util - margen;
    final xs = [x0];
    for (final a in t.anchos) {
      xs.add(xs.last + a * w);
    }
    final base =
        (formas[TipoParrafo.texto] ?? formasNormales[TipoParrafo.texto]!).letra;
    (List<List<Linea>>, double) mide(int f) {
      final r = <List<Linea>>[];
      var alto = 0.0, k = 0;
      for (final c in t.filas[f]) {
        final cw = xs[k + c.columnas] - xs[k] - 2 * hueco;
        final ls = _mide(c, c.rico, cw,
            f == 0 && t.cabecera ? base.con(negrita: true) : base, 1.1);
        alto = math.max(alto, ls.fold(0.0, (s, x) => s + x.alto));
        r.add(ls);
        k += c.columnas;
      }
      return (r, alto + 6);
    }

    void pinta(int f, List<List<Linea>> ls, double alto,
        {bool repetida = false}) {
      var k = 0;
      for (final (c, z) in t.filas[f].indexed) {
        final a = xs[k], b = xs[k + z.columnas], yy = y;
        k += z.columnas;
        cuadros.add(Cuadro(
            p,
            pag,
            a,
            yy,
            b - a,
            alto,
            (l) => l.rect(a, yy, b - a, alto,
                relleno: z.fondo, borde: t.borde, grueso: .6)));
        var ly = yy + 3;
        final al = z.alinea ?? Alinea.izquierda;
        if (repetida) {
          final lineas = ls[c];
          cuadros.add(Cuadro(
              p,
              pag,
              a,
              yy,
              b - a,
              alto,
              (l) => dibujaLineas(
                  l, lineas, a + hueco, yy + 3, b - a - 2 * hueco, al)));
          continue;
        }
        for (final li in ls[c]) {
          renglones.add(Renglon(Sitio(p, 0, f, c), li, pag, a + hueco, ly,
              b - a - 2 * hueco, al));
          ly += li.alto;
        }
      }
      y += alto;
    }

    for (var f = 0; f < t.filas.length; f++) {
      final (ls, alto) = mide(f);
      if (y + alto > _abajo + .5 && y > _arriba) {
        pag++;
        y = _arriba;
        // La cabecera se repite en cada página.
        if (t.cabecera && f > 0) {
          final (c, h) = mide(0);
          if (h + alto < _abajo - _arriba) pinta(0, c, h, repetida: true);
        }
      }
      pinta(f, ls, alto);
    }
    return (pag, y);
  }

  // ───────────────────────────── Sitios y puntos ─────────────────────────────

  late final _porParrafo = () {
    final m = <int, List<Renglon>>{};
    for (final r in renglones) {
      (m[r.de.p] ??= []).add(r);
    }
    return m;
  }();

  Iterable<Renglon> _de(Sitio s) =>
      (_porParrafo[s.p] ?? const <Renglon>[]).where((r) => r.de.mismo(s));

  Renglon? renglonDe(Sitio s) {
    Renglon? r;
    for (final x in _de(s)) {
      if (r == null || s.i >= x.linea.desde) r = x;
    }
    return r;
  }

  /// Dónde está el cursor: página, x, y, alto.
  (int, double, double, double) cursor(Sitio s) {
    final r = renglonDe(s);
    if (r != null) {
      final x = r.x + r.linea.xDe(l, s.i, r.ancho, r.alinea);
      return (r.pagina, x, r.y, r.alto);
    }
    final c = cuadros.where((c) => c.p == s.p && c.objeto).toList();
    if (c.isEmpty) return (0, _izq, _arriba, 14);
    return s.i == 0
        ? (c.first.pagina, c.first.x - 2, c.first.y, c.first.alto)
        : (c.last.pagina, c.last.x + c.last.ancho + 2, c.last.y, c.last.alto);
  }

  /// La línea entre dos columnas de una tabla que pasa por un punto: párrafo y columna.
  (int, int)? columnaEn(int pag, double x, double y, double cerca) {
    for (final c in cuadros) {
      final t = parrafos[c.p].tabla;
      if (t == null || c.pagina != pag || y < c.y || y > c.y + c.alto) continue;
      var a = xTabla(c.p);
      for (var i = 0; i < t.columnas - 1; i++) {
        a += t.anchos[i] * anchoTabla(c.p);
        if ((x - a).abs() < cerca) return (c.p, i);
      }
    }
    return null;
  }

  double xTabla(int p) => _izq + parrafos[p].nivel * sangria;
  double anchoTabla(int p) => _util - parrafos[p].nivel * sangria;

  Cuadro? objetoEn(int pag, double x, double y) => cuadros
      .where((c) =>
          c.objeto &&
          c.pagina == pag &&
          x >= c.x - 4 &&
          x <= c.x + c.ancho + 4 &&
          y >= c.y &&
          y <= c.y + c.alto)
      .firstOrNull;

  /// El sitio más cercano a un punto.
  Sitio en(int pag, double x, double y) {
    Renglon? mejor;
    var d = double.infinity;
    for (final r in renglones) {
      if (r.pagina != pag) continue;
      final dy = y < r.y
          ? r.y - y
          : y > r.y + r.alto
              ? y - r.y - r.alto
              : 0.0;
      final dx = x < r.x
          ? r.x - x
          : x > r.x + r.ancho
              ? x - r.x - r.ancho
              : 0.0;
      // Primero la altura; entre celdas de la misma fila, la columna.
      final k = dy * 1000 + dx;
      if (k < d) {
        d = k;
        mejor = r;
      }
    }
    Cuadro? o;
    for (final c in cuadros) {
      if (c.pagina != pag || !c.objeto) continue;
      final dy = y < c.y
          ? c.y - y
          : y > c.y + c.alto
              ? y - c.y - c.alto
              : 0.0;
      if (dy * 1000 < d) {
        d = dy * 1000;
        o = c;
      }
    }
    if (o != null) return Sitio(o.p, x > o.x + o.ancho / 2 ? 1 : 0);
    if (mejor == null) {
      return pag > 0 && renglones.isNotEmpty
          ? renglones.last.de.en(renglones.last.linea.hasta)
          : const Sitio(0, 0);
    }
    return mejor.de
        .en(mejor.linea.letraEn(l, x - mejor.x, mejor.ancho, mejor.alinea));
  }

  /// Una línea más arriba o más abajo, en la misma vertical [x].
  Sitio? vecino(Sitio s, bool abajo, double x) {
    final (pg, _, y, h) = cursor(s);
    (int, double)? mejor;
    int cmp((int, double) a, (int, double) b) => a.$1 != b.$1
        ? a.$1 - b.$1
        : (a.$2 - b.$2).abs() < .5
            ? 0
            : a.$2.compareTo(b.$2);
    void mira(int p, double yy, double alto) {
      final k = (p, yy);
      if (abajo
          ? cmp(k, (pg, y + h - .6)) < 0
          : cmp((p, yy + alto), (pg, y + .6)) > 0) {
        return;
      }
      if (mejor == null || (abajo ? cmp(k, mejor!) < 0 : cmp(k, mejor!) > 0)) {
        mejor = k;
      }
    }

    for (final r in renglones) {
      mira(r.pagina, r.y, r.alto);
    }
    for (final c in cuadros.where((c) => c.objeto)) {
      mira(c.pagina, c.y, c.alto);
    }
    return mejor == null ? null : en(mejor!.$1, x, mejor!.$2 + 1);
  }

  /// Lo que se pinta de lo elegido.
  Iterable<(int, double, double, double, double)> elegido(Edicion e) sync* {
    if (e.vacia) return;
    for (final (s, a, b) in e.trozos) {
      var hay = false;
      for (final r in _de(s)) {
        hay = true;
        final x = math.max(a, r.linea.desde), y = math.min(b, r.linea.hasta);
        if (x > y ||
            x == y &&
                a != b &&
                !(b > r.linea.hasta || r.linea.desde == r.linea.hasta)) {
          continue;
        }
        final x1 = r.linea.xDe(l, x, r.ancho, r.alinea);
        var x2 = r.linea.xDe(l, y, r.ancho, r.alinea);
        // El final de la línea también está elegido si sigue en la siguiente.
        if (b > r.linea.hasta || y == r.linea.hasta && e.b.p > s.p) x2 += 4;
        if (x2 > x1) yield (r.pagina, r.x + x1, r.y, x2 - x1, r.alto);
      }
      if (!hay && b > a) {
        for (final c in cuadros.where((c) => c.p == s.p && c.objeto)) {
          yield (c.pagina, c.x, c.y, c.ancho, c.alto);
        }
      }
    }
  }

  // ───────────────────────────── Dibujo ─────────────────────────────

  void dibuja(Lienzo l, int pag,
      {double desde = 0, double hasta = double.infinity}) {
    for (final c in cuadros) {
      if (c.pagina == pag && c.y <= hasta && c.y + c.alto >= desde) c.pinta(l);
    }
    for (final r in renglones) {
      if (r.pagina != pag || r.y > hasta || r.y + r.alto < desde) continue;
      if (r.marca case (final m, final le)) {
        final baja = (r.alto - Lienzo.altoLinea(le)) * .8;
        l.textoEn(m, r.x - 7, r.y + baja, le, Alinea.derecha);
      }
      dibujaLinea(l, r.linea, r.x, r.y, r.ancho, r.alinea);
    }
    if (tira != null) return;
    void repetido(String t, double y, Alinea a) {
      if (t.isEmpty) return;
      const letra = Letra(cuerpo: 9, color: 0x666666);
      l.textoEn(
          t
              .replaceAll('{página}', '${pag + 1}')
              .replaceAll('{páginas}', '$paginas')
              .replaceAll('{título}', titulo),
          switch (a) {
            Alinea.centro => _izq + _util / 2,
            Alinea.derecha => _izq + _util,
            _ => _izq
          },
          y,
          letra,
          a);
    }

    repetido(pagina.cabecera, math.max(12, pagina.arriba / 2 - 5),
        pagina.alineaCabecera);
    repetido(pagina.pie, pagina.alto - math.max(20, pagina.abajo / 2 + 5),
        pagina.alineaPie);
  }
}
