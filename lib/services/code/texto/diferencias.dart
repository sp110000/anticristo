// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/texto/diferencias.dart
//
// Diferencias entre dos listas de líneas. Portado a Dart de Visual Studio Code
// (src/vs/editor/common/diff/defaultLinesDiffComputer), con licencia MIT:
// Copyright (c) Microsoft Corporation. Ver assets/licencias/vscode.txt.
//
// En archivos corrientes, alineado por programación dinámica que prefiere las
// líneas largas y seguidas; en los grandes, Myers O(ND). Después cada cambio se
// une con su vecino o se desplaza hasta donde empieza un bloque, para que se
// lea como lo escribiría una persona.

import 'dart:math' as math;
import 'dart:typed_data';

/// Las líneas [a0, a1) del primer texto pasan a ser las [b0, b1) del segundo.
class Tramo {
  final int a0, a1, b0, b1;
  const Tramo(this.a0, this.a1, this.b0, this.b1);
  int get quita => a1 - a0;
  int get pone => b1 - b0;
  Tramo mover(int d) => Tramo(a0 + d, a1 + d, b0 + d, b1 + d);
  Tramo get reves => Tramo(b0, b1, a0, a1);
  @override
  bool operator ==(Object other) =>
      other is Tramo && a0 == other.a0 && a1 == other.a1 && b0 == other.b0 && b1 == other.b1;
  @override
  int get hashCode => Object.hash(a0, a1, b0, b1);
  @override
  String toString() => '[$a0,$a1)→[$b0,$b1)';
}

abstract final class Diferencias {
  /// Por encima, la tabla cuesta demasiado y se usa Myers.
  static const lineasTabla = 1700;

  /// Cambios que Myers sigue antes de dar el resto por distinto. Su coste crece
  /// con el cuadrado de esta cifra.
  static const maxPasos = 3000;

  static List<Tramo> calcular(List<String> a, List<String> b) {
    var ini = 0, finA = a.length, finB = b.length;
    while (ini < finA && ini < finB && a[ini] == b[ini]) {
      ini++;
    }
    while (finA > ini && finB > ini && a[finA - 1] == b[finB - 1]) {
      finA--;
      finB--;
    }
    if (ini == finA && ini == finB) return const [];
    // Un número por línea distinta: comparar enteros, no textos.
    final ids = <String, int>{};
    Int32List numeros(List<String> l) =>
        Int32List.fromList([for (final x in l) ids.putIfAbsent(x, () => ids.length)]);
    final na = numeros(a), nb = numeros(b);
    final x = Int32List.sublistView(na, ini, finA), y = Int32List.sublistView(nb, ini, finB);
    final t = x.isEmpty || y.isEmpty
        ? [Tramo(0, x.length, 0, y.length)]
        : x.length + y.length < lineasTabla
            ? _tabla(x, y, (j) => b[ini + j].isEmpty ? 0.1 : 1 + math.log(1 + b[ini + j].length))
            : _myers(x, y);
    // El desplazamiento puede entrar en el principio y el final comunes.
    var out = [for (final d in t) d.mover(ini)];
    out = _unir(na, nb, _unir(na, nb, out));
    return _colocar(a, b, na, nb, out);
  }

  static List<Tramo> _tabla(Int32List a, Int32List b, double Function(int) vale) {
    final n = a.length, m = b.length;
    final valor = Float64List(n * m), direccion = Uint8List(n * m), seguidas = Int32List(n * m);
    final peso = Float64List.fromList([for (var j = 0; j < m; j++) vale(j)]);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < m; j++) {
        final k = i * m + j;
        final arriba = i == 0 ? 0.0 : valor[k - m], lado = j == 0 ? 0.0 : valor[k - 1];
        final diagonal = i > 0 && j > 0;
        var igual = -1.0;
        if (a[i] == b[j]) {
          igual = diagonal ? valor[k - m - 1] : 0;
          if (diagonal && direccion[k - m - 1] == 3) igual += seguidas[k - m - 1];
          igual += peso[j];
        }
        final v = math.max(math.max(arriba, lado), igual);
        if (v == igual) {
          seguidas[k] = (diagonal ? seguidas[k - m - 1] : 0) + 1;
          direccion[k] = 3;
        } else {
          direccion[k] = v == arriba ? 1 : 2;
        }
        valor[k] = v;
      }
    }
    final out = <Tramo>[];
    var ua = n, ub = m;
    void par(int i, int j) {
      if (i + 1 != ua || j + 1 != ub) out.add(Tramo(i + 1, ua, j + 1, ub));
      ua = i;
      ub = j;
    }

    var i = n - 1, j = m - 1;
    while (i >= 0 && j >= 0) {
      switch (direccion[i * m + j]) {
        case 3:
          par(i--, j--);
        case 1:
          i--;
        default:
          j--;
      }
    }
    par(-1, -1);
    return out.reversed.toList();
  }

  static List<Tramo> _myers(Int32List a, Int32List b) {
    int sigue(int x, int y) {
      while (x < a.length && y < b.length && a[x] == b[y]) {
        x++;
        y++;
      }
      return x;
    }

    // v[k]: hasta dónde llega en `a` el mejor camino de la diagonal k.
    const centro = maxPasos + 2;
    final v = Int32List(centro * 2 + 1);
    final camino = List<_Racha?>.filled(centro * 2 + 1, null);
    v[centro] = sigue(0, 0);
    if (v[centro] > 0) camino[centro] = _Racha(null, 0, 0, v[centro]);
    var k = 0, lejos = centro;
    var fin = false;
    for (var d = 1; !fin && d <= maxPasos; d++) {
      final bajo = -math.min(d, b.length + d % 2), alto = math.min(d, a.length + d % 2);
      for (k = bajo; k <= alto; k += 2) {
        final c = centro + k;
        final baja = k == alto ? -1 : v[c + 1], cruza = k == bajo ? -1 : v[c - 1] + 1;
        final x = math.min(math.max(baja, cruza), a.length), y = x - k;
        if (y > b.length || y < 0) continue;
        final hasta = sigue(x, y);
        final previo = x == baja ? camino[c + 1] : camino[c - 1];
        v[c] = hasta;
        camino[c] = hasta == x ? previo : _Racha(previo, x, y, hasta - x);
        if (hasta == a.length && hasta - k == b.length) {
          fin = true;
          lejos = c;
          break;
        }
        if (d == maxPasos && hasta * 2 - k > v[lejos] * 2 - (lejos - centro)) lejos = c;
      }
    }
    // Si no ha llegado al final, desde el camino que más avanzó todo es distinto.
    final out = <Tramo>[];
    var ua = a.length, ub = b.length;
    for (var p = camino[lejos];; p = p.antes) {
      final x = p == null ? 0 : p.x + p.largo, y = p == null ? 0 : p.y + p.largo;
      if (x != ua || y != ub) out.add(Tramo(x, ua, y, ub));
      if (p == null) break;
      ua = p.x;
      ub = p.y;
    }
    return out.reversed.toList();
  }

  /// Junta dos cambios cuando desplazar uno por líneas repetidas lo pega al otro.
  static List<Tramo> _unir(Int32List a, Int32List b, List<Tramo> l) {
    if (l.length < 2) return l;
    final izq = [l.first];
    for (var t in l.skip(1)) {
      final p = izq.last;
      if (t.quita == 0 || t.pone == 0) {
        final hueco = t.a0 - p.a1;
        var d = 0;
        while (d < hueco && a[t.a0 - d - 1] == a[t.a1 - d - 1] && b[t.b0 - d - 1] == b[t.b1 - d - 1]) {
          d++;
        }
        if (d == hueco) {
          izq.last = Tramo(p.a0, t.a1 - hueco, p.b0, t.b1 - hueco);
          continue;
        }
        t = t.mover(-d);
      }
      izq.add(t);
    }
    final der = <Tramo>[];
    for (var i = 0; i < izq.length - 1; i++) {
      var t = izq[i];
      final s = izq[i + 1];
      if (t.quita == 0 || t.pone == 0) {
        final hueco = s.a0 - t.a1;
        var d = 0;
        while (d < hueco && a[t.a0 + d] == a[t.a1 + d] && b[t.b0 + d] == b[t.b1 + d]) {
          d++;
        }
        if (d == hueco) {
          izq[i + 1] = Tramo(t.a0 + hueco, s.a1, t.b0 + hueco, s.b1);
          continue;
        }
        t = t.mover(d);
      }
      der.add(t);
    }
    return der..add(izq.last);
  }

  static int _sangria(List<String> l, int i) {
    if (i < 0 || i >= l.length) return 0;
    return l[i].length - l[i].replaceFirst(RegExp(r'^[ \t]+'), '').length;
  }

  /// Lleva cada añadido o quitado puro al sitio con menos sangría alrededor.
  static List<Tramo> _colocar(List<String> a, List<String> b, Int32List na, Int32List nb, List<Tramo> l) {
    final out = [...l];
    for (var i = 0; i < out.length; i++) {
      final t = out[i];
      if (t.quita != 0 && t.pone != 0) continue;
      final p = i == 0 ? null : out[i - 1], s = i + 1 < out.length ? out[i + 1] : null;
      final minA = p == null ? 0 : p.a1 + 1, minB = p == null ? 0 : p.b1 + 1;
      final maxA = s == null ? a.length : s.a0 - 1, maxB = s == null ? b.length : s.b0 - 1;
      out[i] = t.quita == 0
          ? _mejor(t, a, b, nb, minA, minB, maxA, maxB)
          : _mejor(t.reves, b, a, na, minB, minA, maxB, maxA).reves;
    }
    return out;
  }

  static Tramo _mejor(Tramo t, List<String> a, List<String> b, Int32List nb,
      int minA, int minB, int maxA, int maxB) {
    const tope = 100;
    var antes = 1;
    while (antes < tope && t.a0 - antes >= minA && t.b0 - antes >= minB &&
        nb[t.b0 - antes] == nb[t.b1 - antes]) {
      antes++;
    }
    antes--;
    var despues = 0;
    while (despues < tope && t.a0 + despues < maxA && t.b1 + despues < maxB &&
        nb[t.b0 + despues] == nb[t.b1 + despues]) {
      despues++;
    }
    var mejor = 0;
    int? menos;
    for (var d = -antes; d <= despues; d++) {
      int borde(List<String> l, int i) => _sangria(l, i - 1) + _sangria(l, i);
      final s = borde(a, t.a0 + d) + borde(b, t.b0 + d) + borde(b, t.b1 + d);
      if (menos == null || s < menos) {
        menos = s;
        mejor = d;
      }
    }
    return t.mover(mejor);
  }

  /// Bloques que solo han cambiado de sitio: lo que se quita entero en un lugar
  /// y se pone igual, o casi, en otro.
  static List<Tramo> movidos(List<String> a, List<String> b, List<Tramo> cambios) {
    final quitados = [for (final t in cambios) if (t.pone == 0 && t.quita >= 3) t];
    final puestos = [for (final t in cambios) if (t.quita == 0 && t.pone >= 3) t];
    final out = <Tramo>[];
    for (final q in quitados) {
      final texto = a.sublist(q.a0, q.a1);
      if (texto.join().replaceAll(RegExp(r'\s'), '').length < 15) continue;
      final hq = _letras(texto);
      Tramo? mejor;
      var parecido = 0.9;
      for (final p in puestos) {
        final s = _parecido(hq, _letras(b.sublist(p.b0, p.b1)));
        if (s > parecido) {
          parecido = s;
          mejor = p;
        }
      }
      if (mejor == null) continue;
      puestos.remove(mejor);
      out.add(Tramo(q.a0, q.a1, mejor.b0, mejor.b1));
    }
    return out;
  }

  static Map<int, int> _letras(List<String> l) {
    final h = <int, int>{};
    for (final x in l) {
      for (final c in x.codeUnits) {
        h[c] = (h[c] ?? 0) + 1;
      }
      h[10] = (h[10] ?? 0) + 1;
    }
    return h;
  }

  static double _parecido(Map<int, int> a, Map<int, int> b) {
    var distintas = 0, total = 0;
    for (final c in {...a.keys, ...b.keys}) {
      final x = a[c] ?? 0, y = b[c] ?? 0;
      distintas += (x - y).abs();
      total += x + y;
    }
    return total == 0 ? 1 : 1 - distintas / total;
  }
}

class _Racha {
  final _Racha? antes;
  final int x, y, largo;
  const _Racha(this.antes, this.x, this.y, this.largo);
}
