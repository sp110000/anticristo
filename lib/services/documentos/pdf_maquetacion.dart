// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Reconstruye la MAQUETACIÓN de un PDF a partir de sus palabras y posiciones:
// columnas en su orden de lectura, tablas, títulos y párrafos, y quita la
// cabecera y el pie que se repiten. Dart puro: lo usan igual el lector nativo
// (syncfusion) y el del navegador (pdf.js).

import 'dart:math' as math;

import 'bloque.dart';
import 'limpieza.dart';

class PalabraPdf {
  final String texto;
  final double x, y, ancho, alto;

  /// Cuerpo de la letra en puntos.
  final double cuerpo;
  final bool negrita;
  const PalabraPdf(this.texto, this.x, this.y, this.ancho, this.alto,
      this.cuerpo, this.negrita);
  double get fin => x + ancho;
  double get medio => y + alto / 2;
}

class PaginaPdf {
  final double ancho, alto;
  final List<PalabraPdf> palabras;
  const PaginaPdf(this.ancho, this.alto, this.palabras);
}

/// Trozo de línea sin huecos grandes: una celda, o una línea de una columna.
class _Tramo {
  final List<PalabraPdf> p;
  _Tramo(this.p);
  double get x => p.first.x;
  double get fin => p.map((w) => w.fin).reduce(math.max);
  double get y => p.map((w) => w.y).reduce(math.min);
  double get abajo => p.map((w) => w.y + w.alto).reduce(math.max);
  double get cuerpo => p.map((w) => w.cuerpo).reduce(math.max);
  bool get negrita => p.every((w) => w.negrita);
  late final String texto = _texto();

  String _texto() {
    final b = StringBuffer(p.first.texto);
    for (var i = 1; i < p.length; i++) {
      final hueco = p[i].x - p[i - 1].fin;
      final a = p[i - 1].texto.runes.last, c = p[i].texto.runes.first;
      final junto = hueco < p[i].cuerpo * .12 ||
          (sinEspacios(a) && sinEspacios(c) && hueco < p[i].cuerpo * .6);
      b.write(junto ? p[i].texto : ' ${p[i].texto}');
    }
    return limpiarLinea(b.toString());
  }
}

class _Fila {
  final List<_Tramo> t;
  _Fila(this.t);
  double get y => t.map((e) => e.y).reduce(math.min);
  double get abajo => t.map((e) => e.abajo).reduce(math.max);
}

/// Bloques de todas las páginas. `null` en [paginas] no se admite: una página
/// sin palabras (escaneada) simplemente no aporta bloques.
List<Bloque> maquetar(List<PaginaPdf> paginas) {
  final filas = [for (final p in paginas) _filas(p)];
  _quitarRepetidas(paginas, filas);
  final cuerpo = _cuerpoNormal(filas);
  final titulos = _tamanosDeTitulo(filas, cuerpo);
  final out = <Bloque>[];
  for (var i = 0; i < paginas.length; i++) {
    final de = <Bloque>[];
    _bloquesDe(filas[i], paginas[i].ancho, cuerpo, titulos, i + 1, de);
    // Un párrafo que sigue en la página siguiente se deja en su página: la
    // cita debe abrir la correcta.
    out.addAll(de);
  }
  return out;
}

List<_Fila> _filas(PaginaPdf pag) {
  final ps = [
    for (final w in pag.palabras)
      if (w.texto.trim().isNotEmpty) w
  ]..sort((a, b) => a.medio.compareTo(b.medio));
  final grupos = <List<PalabraPdf>>[];
  for (final w in ps) {
    // Misma línea si su centro cae dentro de la altura de la línea.
    if (grupos.isNotEmpty) {
      final g = grupos.last;
      final medio = g.fold<double>(0, (s, e) => s + e.medio) / g.length;
      final alto = math.min(w.alto, g.map((e) => e.alto).reduce(math.max));
      if ((w.medio - medio).abs() <= math.max(1.5, alto * .4)) {
        g.add(w);
        continue;
      }
    }
    grupos.add([w]);
  }
  return [
    for (final g in grupos)
      _Fila(_tramos(g..sort((a, b) => a.x.compareTo(b.x))))
  ];
}

List<_Tramo> _tramos(List<PalabraPdf> linea) {
  final out = <_Tramo>[];
  var act = <PalabraPdf>[linea.first];
  for (final w in linea.skip(1)) {
    final fin = act.map((e) => e.fin).reduce(math.max);
    if (w.x - fin > math.max(w.cuerpo, act.last.cuerpo) * 1.1) {
      out.add(_Tramo(act));
      act = [];
    }
    act.add(w);
  }
  return out..add(_Tramo(act));
}

/// Quita las líneas de los márgenes que se repiten en las páginas (los números
/// cuentan como iguales: «Página 1 de 9» y «Página 2 de 9»).
void _quitarRepetidas(List<PaginaPdf> paginas, List<List<_Fila>> filas) {
  if (paginas.length < 3) return;
  String clave(_Fila f) =>
      f.t.map((t) => t.texto).join(' ').replaceAll(RegExp(r'\d+'), '#');
  bool margen(_Fila f, double alto) => f.abajo < alto * .1 || f.y > alto * .9;
  final veces = <String, int>{};
  for (var i = 0; i < paginas.length; i++) {
    for (final k in {
      for (final f in filas[i])
        if (margen(f, paginas[i].alto)) clave(f)
    }) {
      veces[k] = (veces[k] ?? 0) + 1;
    }
  }
  final minimo = math.max(3, (paginas.length * .4).ceil());
  for (var i = 0; i < paginas.length; i++) {
    filas[i].removeWhere(
        (f) => margen(f, paginas[i].alto) && (veces[clave(f)] ?? 0) >= minimo);
  }
}

double _cuerpoNormal(List<List<_Fila>> filas) {
  final letras = <double, int>{};
  for (final f in filas.expand((x) => x)) {
    for (final t in f.t) {
      for (final w in t.p) {
        final k = (w.cuerpo * 2).round() / 2;
        letras[k] = (letras[k] ?? 0) + w.texto.length;
      }
    }
  }
  if (letras.isEmpty) return 10;
  return (letras.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
}

/// Tamaños mayores que el texto normal, de mayor a menor: su puesto es el nivel.
List<double> _tamanosDeTitulo(List<List<_Fila>> filas, double cuerpo) {
  final s = <double>{};
  for (final f in filas.expand((x) => x)) {
    if (f.t.length != 1) continue;
    final t = f.t.first;
    if (t.cuerpo > cuerpo * 1.12 && _parecTitulo(t.texto)) {
      s.add((t.cuerpo * 2).round() / 2);
    }
  }
  return s.toList()..sort((a, b) => b.compareTo(a));
}

bool _parecTitulo(String s) =>
    s.length <= 160 && RegExp(r'\p{L}', unicode: true).hasMatch(s);

final _numerado = RegExp(r'^(\d+(\.\d+)*)[.)]?\s+\p{Lu}', unicode: true);
final _vineta = RegExp(r'^[•‣▪◦●○■□·–—*➢✓-]\s+');

int? _nivelTitulo(_Tramo t, double cuerpo, List<double> titulos) {
  final s = t.texto;
  if (!_parecTitulo(s) || _vineta.hasMatch(s)) return null;
  final k = (t.cuerpo * 2).round() / 2;
  if (titulos.contains(k)) return math.min(titulos.indexOf(k) + 1, 6);
  // Mismo tamaño que el texto: solo si va en negrita y es corto, sin punto final.
  if (t.negrita && s.length <= 90 && !RegExp(r'[.:;,]$').hasMatch(s)) {
    final n = _numerado.firstMatch(s)?.group(1);
    return math.min(titulos.length + (n == null ? 1 : n.split('.').length), 6);
  }
  return null;
}

void _bloquesDe(List<_Fila> filas, double ancho, double cuerpo,
    List<double> titulos, int pagina, List<Bloque> out) {
  var i = 0;
  while (i < filas.length) {
    // 1. ¿Columnas? Un pasillo vertical vacío que atraviesa muchas filas.
    final col = _columnas(filas, i, ancho, cuerpo);
    if (col != null) {
      final (fin, corte) = col;
      final a = <_Fila>[], b = <_Fila>[];
      for (final f in filas.sublist(i, fin)) {
        final iz = [
          for (final t in f.t)
            if (t.x < corte) t
        ];
        final de = [
          for (final t in f.t)
            if (t.x >= corte) t
        ];
        if (iz.isNotEmpty) a.add(_Fila(iz));
        if (de.isNotEmpty) b.add(_Fila(de));
      }
      _bloquesDe(a, ancho / 2, cuerpo, titulos, pagina, out);
      _bloquesDe(b, ancho / 2, cuerpo, titulos, pagina, out);
      i = fin;
      continue;
    }
    // 2. ¿Tabla? Dos o más filas seguidas con celdas alineadas.
    final finTabla = _finTabla(filas, i);
    if (finTabla - i >= 2) {
      out.add(
          Bloque.tabla(_celdas(filas.sublist(i, finTabla)), pagina: pagina));
      i = finTabla;
      continue;
    }
    // 3. Título o párrafo.
    final t = _Tramo([for (final x in filas[i].t) ...x.p]);
    final nivel = _nivelTitulo(t, cuerpo, titulos);
    if (nivel != null) {
      var texto = t.texto;
      // Título de varias líneas: mismo tamaño y pegado.
      while (i + 1 < filas.length &&
          filas[i + 1].t.length == 1 &&
          filas[i + 1].t.first.cuerpo == t.cuerpo &&
          filas[i + 1].t.first.negrita == t.negrita &&
          filas[i + 1].y - filas[i].abajo < t.cuerpo * .5 &&
          texto.length < 120) {
        texto = unirLineas(texto, filas[++i].t.first.texto);
      }
      out.add(Bloque.titulo(texto, nivel: nivel, pagina: pagina));
      i++;
      continue;
    }
    var texto = t.texto;
    final lista = _vineta.hasMatch(texto);
    var ant = filas[i];
    i++;
    while (i < filas.length) {
      final f = filas[i];
      final s = _Tramo([for (final x in f.t) ...x.p]);
      if (f.y - ant.abajo > math.max(cuerpo, s.cuerpo) * .75 ||
          _vineta.hasMatch(s.texto) ||
          _nivelTitulo(s, cuerpo, titulos) != null ||
          _finTabla(filas, i) - i >= 2) {
        break;
      }
      texto = unirLineas(texto, s.texto);
      ant = f;
      i++;
    }
    out.add(lista
        ? Bloque(TipoBloque.lista, texto.replaceFirst(_vineta, ''),
            pagina: pagina)
        : Bloque.parrafo(texto, pagina: pagina));
  }
}

/// Dos columnas de TEXTO a partir de la fila [i]: devuelve dónde acaban y la x
/// del pasillo. Se distingue de una tabla en que los tramos son largos.
(int, double)? _columnas(
    List<_Fila> filas, int i, double ancho, double cuerpo) {
  if (ancho < 300) return null;
  for (final frac in const [.5, .48, .52, .45, .55, .4, .6]) {
    // El pasillo: ninguna palabra lo cruza.
    final minX = filas.expand((f) => f.t).map((t) => t.x).reduce(math.min);
    final maxX = filas.expand((f) => f.t).map((t) => t.fin).reduce(math.max);
    final corte = minX + (maxX - minX) * frac;
    var j = i, ambos = 0, soloUno = 0;
    var letrasI = 0, letrasD = 0, tramos = 0;
    while (j < filas.length) {
      if (filas[j].t.any((t) => t.x < corte && t.fin > corte)) break;
      final iz = filas[j].t.where((t) => t.fin <= corte);
      final de = filas[j].t.where((t) => t.x >= corte);
      if (iz.isNotEmpty && de.isNotEmpty) {
        ambos++;
      } else {
        soloUno++;
      }
      letrasI += iz.fold(0, (n, t) => n + t.texto.length);
      letrasD += de.fold(0, (n, t) => n + t.texto.length);
      tramos += filas[j].t.length;
      j++;
    }
    if (ambos < 3 || tramos == 0) continue;
    final media = (letrasI + letrasD) / tramos;
    final lleno = (maxX - minX) / 2 / (cuerpo * .5); // letras por línea
    if (media < math.max(18, lleno * .4) || letrasI < 60 || letrasD < 60) {
      continue;
    }
    if (soloUno > ambos * 6) continue;
    return (j, corte);
  }
  return null;
}

/// Fila siguiente a la última de la tabla que empieza en [i].
int _finTabla(List<_Fila> filas, int i) {
  if (filas[i].t.length < 2) return i;
  var j = i + 1;
  while (j < filas.length) {
    final f = filas[j], prev = filas[j - 1];
    if (f.y - prev.abajo > math.max(14, (prev.abajo - prev.y) * 2.2)) break;
    if (f.t.length < 2) {
      // Celda que ocupa dos líneas: sigue la tabla si está bajo una columna que
      // no es la primera y después continúa.
      final bajo = f.t.first.x > filas[i].t.first.fin &&
          j + 1 < filas.length &&
          filas[j + 1].t.length >= 2;
      if (!bajo) break;
      j++;
      continue;
    }
    if (_alineados(filas[i], f) < 2 && _alineados(prev, f) < 2) break;
    j++;
  }
  return j;
}

/// Cuántas celdas de [b] empiezan, acaban o se centran donde una de [a].
int _alineados(_Fila a, _Fila b) {
  var n = 0;
  for (final t in b.t) {
    for (final u in a.t) {
      final tol = math.max(4, t.cuerpo * .6);
      if ((t.x - u.x).abs() < tol ||
          (t.fin - u.fin).abs() < tol ||
          ((t.x + t.fin) / 2 - (u.x + u.fin) / 2).abs() < tol) {
        n++;
        break;
      }
    }
  }
  return n;
}

List<List<String>> _celdas(List<_Fila> filas) {
  // Columnas: intervalos [x, fin] que se solapan entre filas.
  final col = <List<double>>[];
  final todos = [for (final f in filas) ...f.t]
    ..sort((a, b) => (a.fin - a.x).compareTo(b.fin - b.x));
  for (final t in todos) {
    final c = col.where((c) => t.x < c[1] + 2 && t.fin > c[0] - 2).toList();
    if (c.isEmpty) {
      col.add([t.x, t.fin]);
    } else if (c.length == 1) {
      c.first[0] = math.min(c.first[0], t.x);
      c.first[1] = math.max(c.first[1], t.fin);
    } // si cubre varias columnas es una celda combinada: no las une
  }
  col.sort((a, b) => a[0].compareTo(b[0]));
  final out = <List<String>>[];
  for (final f in filas) {
    final fila = List.filled(col.length, '');
    for (final t in f.t) {
      var mejor = 0;
      var area = -double.infinity;
      for (var k = 0; k < col.length; k++) {
        final s = math.min(t.fin, col[k][1]) - math.max(t.x, col[k][0]);
        if (s > area) {
          area = s;
          mejor = k;
        }
      }
      fila[mejor] = unirLineas(fila[mejor], t.texto);
    }
    if (f.t.length == 1 && out.isNotEmpty && fila.first.isEmpty) {
      for (var k = 0; k < fila.length; k++) {
        out.last[k] = unirLineas(out.last[k], fila[k]);
      }
    } else {
      out.add(fila);
    }
  }
  return out;
}
