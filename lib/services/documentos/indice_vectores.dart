// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Vectores de los fragmentos en memoria, para comparar la pregunta con todos en
// milisegundos. Antes se leían de la base y se decodificaba su JSON en CADA
// pregunta. Dart puro.

import 'dart:math' as math;
import 'dart:typed_data';

class IndiceVectores {
  final int dimension;
  final List<String> _ids = [];
  final List<String> _docs = [];
  Float32List _v;
  IndiceVectores(this.dimension) : _v = Float32List(dimension * 64);

  int get largo => _ids.length;

  /// Añade un vector (se normaliza). Los de otra dimensión se ignoran.
  void poner(String id, String documento, List<double> v) {
    if (v.length != dimension) return;
    var n = 0.0;
    for (final x in v) {
      n += x * x;
    }
    if (n == 0) return;
    final k = 1 / math.sqrt(n);
    final base = _ids.length * dimension;
    if (base + dimension > _v.length) {
      _v = Float32List(_v.length * 2)..setAll(0, _v);
    }
    for (var i = 0; i < dimension; i++) {
      _v[base + i] = v[i] * k;
    }
    _ids.add(id);
    _docs.add(documento);
  }

  void quitarDocumento(String documento) {
    var j = 0;
    for (var i = 0; i < _ids.length; i++) {
      if (_docs[i] == documento) continue;
      if (i != j) {
        _ids[j] = _ids[i];
        _docs[j] = _docs[i];
        _v.setRange(j * dimension, (j + 1) * dimension, _v, i * dimension);
      }
      j++;
    }
    _ids.length = j;
    _docs.length = j;
  }

  /// Los [n] más parecidos a [q] (coseno), de mayor a menor. Con [documentos],
  /// solo entre los suyos.
  List<(String, double)> buscar(List<double> q, int n,
      {Set<String>? documentos}) {
    if (q.length != dimension) return const [];
    var m = 0.0;
    for (final x in q) {
      m += x * x;
    }
    if (m == 0) return const [];
    final k = 1 / math.sqrt(m);
    final qf = Float32List.fromList([for (final x in q) x * k]);
    // De cuatro en cuatro donde el procesador lo hace de una vez. En la web se
    // imita y sería más lento.
    final junto = !_enJs && dimension % 4 == 0;
    final v4 = junto ? _v.buffer.asFloat32x4List() : null;
    final q4 = junto ? qf.buffer.asFloat32x4List() : null;
    // Solo se guardan los n mejores, ya en orden: ordenar todos costaba más que
    // compararlos.
    final ids = <int>[], notas = <double>[];
    for (var i = 0; i < _ids.length; i++) {
      if (documentos != null && !documentos.contains(_docs[i])) continue;
      final s = junto ? _producto4(v4!, q4!, i) : _producto(qf, i);
      if (ids.length == n) {
        if (n == 0 || s <= notas.last) continue;
        ids.removeLast();
        notas.removeLast();
      }
      var p = notas.length;
      while (p > 0 && notas[p - 1] < s) {
        p--;
      }
      ids.insert(p, i);
      notas.insert(p, s);
    }
    return [for (final (j, i) in ids.indexed) (_ids[i], notas[j])];
  }

  static const _enJs = identical(0, 0.0);

  double _producto(Float32List q, int i) {
    var s = 0.0;
    final b = i * dimension;
    for (var j = 0; j < dimension; j++) {
      s += _v[b + j] * q[j];
    }
    return s;
  }

  double _producto4(Float32x4List v, Float32x4List q, int i) {
    var s = Float32x4.zero();
    final b = i * q.length;
    for (var j = 0; j < q.length; j++) {
      s += v[b + j] * q[j];
    }
    return s.x + s.y + s.z + s.w;
  }
}

/// Fusión por rango recíproco: suma 1/(k+puesto) de cada lista. No mira las
/// puntuaciones, que no son comparables entre BM25 y coseno.
List<String> fusionar(List<List<String>> listas, {int k = 60}) {
  final p = <String, double>{};
  for (final l in listas) {
    for (var i = 0; i < l.length; i++) {
      p[l[i]] = (p[l[i]] ?? 0) + 1 / (k + i + 1);
    }
  }
  return p.keys.toList()..sort((a, b) => p[b]!.compareTo(p[a]!));
}
