// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/indice_proyecto.dart
//
// Qué archivos importan para un encargo. BM25 sobre las palabras del código, con
// más peso para la ruta y para lo que el archivo define; si hay modelo de
// búsqueda por significado, también por fragmentos. Los pesos no están
// ajustados a ningún proyecto; cómo medirlos: `tool/mide_busqueda.dart`.

import 'dart:convert';
import 'dart:math' as math;

import 'code_agent.dart';
import 'code_chunker.dart';

typedef Encoder = Future<List<double>> Function(String text, {required bool query});

class _Ficha {
  final String fuente;
  final Map<String, int> veces;
  final int largo;
  final Set<String> ruta, define;
  List<List<double>> vectores = const [];
  _Ficha(this.fuente, this.veces, this.largo, this.ruta, this.define);
}

class ProjectIndex {
  final _fichas = <String, _Ficha>{};

  static final _camello = RegExp(r'(\p{Ll})(\p{Lu})', unicode: true);
  static final _camelloAscii = RegExp(r'([a-z])([A-Z])');
  static final _palabra = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
  static final _palabraAscii = RegExp(r'[a-z0-9]+');
  static final _noAscii = RegExp(r'[^\x00-\x7f]');

  /// Escrituras sin espacios entre palabras: se comparan por pares de letras.
  static final _continua = RegExp(
      r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Thai}\p{Script=Khmer}\p{Script=Lao}]{2,}',
      unicode: true);

  static Iterable<String> _palabras(String s) sync* {
    for (final l in const LineSplitter().convert(s)) {
      if (!_noAscii.hasMatch(l)) {
        final t = l.replaceAllMapped(_camelloAscii, (m) => '${m[1]} ${m[2]}').toLowerCase();
        for (final m in _palabraAscii.allMatches(t)) {
          if (m.end - m.start > 2) yield m[0]!;
        }
        continue;
      }
      final t = l.replaceAllMapped(_camello, (m) => '${m[1]} ${m[2]}').toLowerCase();
      for (final m in _palabra.allMatches(t)) {
        if (m[0]!.length > 2) yield m[0]!;
      }
      for (final m in _continua.allMatches(l)) {
        final r = m[0]!.runes.toList();
        for (var i = 0; i + 1 < r.length; i++) {
          yield String.fromCharCodes(r.sublist(i, i + 2));
        }
      }
    }
  }

  /// Palabras de un texto o un código, en cualquier idioma.
  static Set<String> terms(String s) => _palabras(s).toSet();

  static const _acentos = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ñ': 'n', 'ç': 'c',
  };
  static final _conAcento = RegExp('[${_acentos.keys.join()}]');
  static final _final = RegExp(
      r'(?:aciones|acion|amiento|imiento|iendo|ando|adas|ados|idas|idos|ada|ado|ida|ido|'
      r'ings?|ers?|ed|es|ar|er|ir|as|os|an|en|s|a|e|o)$');

  /// «búsquedas», «busqueda» y «buscar» se parecen más que sus letras. Solo para
  /// comparar: nunca se enseña.
  static String raiz(String t) {
    if (_conAcento.hasMatch(t)) t = t.replaceAllMapped(_conAcento, (m) => _acentos[m[0]]!);
    if (t.length < 5) return t;
    final r = t.replaceFirst(_final, '');
    return r.length < 4 ? t : r;
  }

  static final _raices = <String, String>{};
  static String _raiz(String t) {
    if (_raices.length > 60000) _raices.clear();
    return _raices[t] ??= raiz(t);
  }

  static double cosine(List<double> a, List<double> b) {
    if (a.length != b.length) return 0;
    double aa = 0, bb = 0, ab = 0;
    for (var i = 0; i < a.length; i++) {
      aa += a[i] * a[i];
      bb += b[i] * b[i];
      ab += a[i] * b[i];
    }
    return aa * bb > 0 ? ab / math.sqrt(aa * bb) : 0;
  }

  static final _apoyo = RegExp(r'\.(md|txt|rst|adoc|json|ya?ml|toml|xml|csv|html?|css|svg)$', caseSensitive: false);

  static const _k = 1.2, _b = .5, _pesoRuta = 1.6, _pesoDefine = .5, _pesoApoyo = .5, _pesoVector = .8;

  /// Los fragmentos que mejor representan un archivo: con más, indexar un
  /// proyecto en un teléfono tardaría minutos.
  static const _maxFragmentos = 6;

  Future<List<String>> rank(CodeWorkspace files, String task,
      {Encoder? encode, required bool Function() stopped, int max = 8}) async {
    final q = encode == null ? const <double>[] : await encode(task, query: true);
    final grafo = files.graph;
    final reloj = Stopwatch()..start();
    _fichas.removeWhere((n, _) => !files.names.contains(n));
    for (final n in files.names) {
      if (stopped()) return [];
      final fuente = files.contents(n);
      var f = _fichas[n];
      if (f == null || f.fuente != fuente) {
        // Se cede el turno: en un proyecto grande la app no puede congelarse.
        if (reloj.elapsedMilliseconds > 12) {
          await Future<void>.delayed(Duration.zero);
          reloj.reset();
        }
        final veces = <String, int>{};
        var largo = 0;
        for (final t in _palabras(fuente)) {
          largo++;
          veces.update(_raiz(t), (v) => v + 1, ifAbsent: () => 1);
        }
        f = _fichas[n] = _Ficha(fuente, veces, largo, {for (final t in terms(n)) _raiz(t)}, {
          for (final s in grafo.simbolos(n))
            for (final t in terms(s.substring(0, s.lastIndexOf(':')))) _raiz(t)
        });
      }
      if (q.isNotEmpty && (f.vectores.isEmpty || f.vectores.first.length != q.length)) {
        f.vectores = [
          for (final c in _muestras(n, fuente))
            if (!stopped()) await encode!(c, query: false)
        ];
      }
    }
    final palabras = {for (final t in terms(task)) _raiz(t)};
    final total = _fichas.length;
    final medio = _fichas.values.fold(0, (s, f) => s + f.largo) / math.max(1, total);
    final peso = <String, double>{
      for (final t in palabras)
        if (_fichas.values.where((f) => f.veces.containsKey(t) || f.ruta.contains(t)).length case final n when n > 0)
          t: math.log(1 + (total - n + .5) / (n + .5))
    };
    final suma = peso.values.fold(0.0, (a, b) => a + b);
    final deApoyo = _hablaDeDocs.hasMatch(task);
    final puntos = <String, double>{};
    _fichas.forEach((n, f) {
      var p = 0.0;
      if (suma > 0) {
        peso.forEach((t, w) {
          final v = f.veces[t] ?? 0;
          p += w * v * (_k + 1) / (v + _k * (1 - _b + _b * f.largo / math.max(1, medio)));
          if (f.ruta.contains(t)) p += w * _pesoRuta;
          if (f.define.contains(t)) p += w * _pesoDefine;
        });
        p /= suma;
      }
      if (q.isNotEmpty) {
        p += _pesoVector * f.vectores.fold(0.0, (m, v) => math.max(m, cosine(q, v)));
      }
      puntos[n] = !deApoyo && _apoyo.hasMatch(n) ? p * _pesoApoyo : p;
    });
    // Un poco de lo que vale un archivo llega a los que importa y a quien lo usa.
    final base = {...puntos};
    final orden = base.keys.toList()..sort((a, b) => base[b]!.compareTo(base[a]!));
    for (final n in orden.take(max)) {
      for (final otro in grafo.related(n).toSet()) {
        puntos[otro] = puntos[otro]! + base[n]! * _pesoVecino;
      }
    }
    final salida = puntos.keys.toList()
      ..sort((a, b) {
        final c = puntos[b]!.compareTo(puntos[a]!);
        return c != 0 ? c : a.compareTo(b);
      });
    return salida.take(max).toList();
  }

  static const _pesoVecino = .05;
  static final _hablaDeDocs = RegExp(
      r'readme|document|docs|changelog|licen|config|css|html|estilo|\.(md|txt|json|ya?ml|toml|html?|css)\b',
      caseSensitive: false);

  static Iterable<String> _muestras(String ruta, String fuente) {
    final l = CodeChunker.chunk(ruta, fuente);
    if (l.length <= _maxFragmentos) return l.map((c) => c.content);
    final paso = l.length / _maxFragmentos;
    return [for (var i = 0; i < _maxFragmentos; i++) l[(i * paso).floor()].content];
  }
}
