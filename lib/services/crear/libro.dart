// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/libro.dart
//
// Un libro de hojas de cálculo: lo que se abre, se edita y se guarda.

import 'dart:convert';
import 'dart:typed_data';

import 'formula.dart';
import 'hoja.dart';
import 'lienzo_pdf.dart';
import 'obra.dart';
import 'pinta_hoja.dart';
import 'xlsx.dart';

class Libro extends Obra {
  final List<Hoja> hojas;

  /// La hoja que se está viendo.
  final int actual;
  final String _titulo;
  @override
  final List<String> avisos;

  Libro._(this.hojas, this.actual, this._titulo, this.avisos);

  factory Libro(List<Hoja> hojas,
      {int actual = 0, String titulo = '', List<String> avisos = const []}) {
    // Cada versión tiene sus propias hojas: lo calculado en una puede depender de otra.
    final h = [for (final x in hojas) hojas.length == 1 ? x : x.con()];
    final l = Libro._(h, actual.clamp(0, h.length - 1), titulo, avisos);
    for (final x in h) {
      x.libro = l;
    }
    return l;
  }

  factory Libro.vacio() => Libro([Hoja.vacia()]);

  static Libro? leer(String guion) {
    final h = Hoja.leer(guion);
    return h == null ? null : Libro([h], avisos: h.avisos);
  }

  static Libro abrir(Uint8List bytes, String nombre) => abreXlsx(bytes, nombre);

  /// De un CSV o TSV: el separador es el que más se repite en la primera línea.
  static Libro deCsv(Uint8List bytes, String nombre) {
    var s = utf8.decode(bytes, allowMalformed: true);
    if (s.contains('\uFFFD')) s = latin1.decode(bytes);
    s = s.replaceFirst('\uFEFF', '');
    final primera = s.split('\n').first;
    final sep = [';', '\t', ','].reduce((a, b) =>
        a.allMatches(primera).length >= b.allMatches(primera).length ? a : b);
    final filas = <List<String>>[];
    var fila = <String>[];
    final b = StringBuffer();
    var entre = false;
    void celda() {
      final t = '$b';
      // Lo que parece fórmula en un archivo de datos es texto.
      fila.add(t.startsWith('=') ? "'$t" : t);
      b.clear();
    }

    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (entre) {
        if (c == '"') {
          if (i + 1 < s.length && s[i + 1] == '"') {
            b.write('"');
            i++;
          } else {
            entre = false;
          }
        } else {
          b.write(c);
        }
      } else if (c == '"' && b.isEmpty) {
        entre = true;
      } else if (c == sep) {
        celda();
      } else if (c == '\n') {
        celda();
        filas.add(fila);
        fila = [];
      } else if (c != '\r') {
        b.write(c);
      }
    }
    if (b.isNotEmpty || fila.isNotEmpty) {
      celda();
      filas.add(fila);
    }
    if (filas.length > maxFilasHoja ||
        filas.any((f) => f.length > maxColumnasHoja)) {
      throw const FormatException(
          'La hoja es demasiado grande: el máximo son $maxFilasHoja filas y $maxColumnasHoja columnas.');
    }
    return Libro([Hoja(nombre, filas)], titulo: nombre);
  }

  Hoja get hoja => hojas[actual];
  Hoja? porNombre(String n) {
    final b = n.toLowerCase();
    return hojas.where((h) => h.titulo.toLowerCase() == b).firstOrNull;
  }

  @override
  String get titulo => _titulo.isEmpty ? hojas.first.titulo : _titulo;
  @override
  String get guion => hoja.guion;

  /// El modelo reescribe la hoja que se ve; las demás no se tocan.
  @override
  Obra tras(Obra nueva) {
    if (nueva is! Libro) return nueva;
    final n = nueva.hoja, a = hoja;
    final misma = n.columnas == a.columnas ||
        n.celdas.first.join() == a.celdas.first.join();
    return conHoja(n.con(
            titulo: hojas.length > 1 ? a.titulo : n.titulo,
            anchos: misma ? a.anchos : null,
            formatos: misma && n.filas == a.filas ? a.formatos : null,
            graficos: misma ? a.graficos : null,
            colorPestana: a.colorPestana))
        ._con(avisos: nueva.avisos);
  }

  Libro _con({List<Hoja>? hojas, int? actual, List<String>? avisos}) =>
      Libro(hojas ?? this.hojas,
          actual: actual ?? this.actual,
          titulo: _titulo,
          avisos: avisos ?? const []);

  Libro ver(int i) => _con(actual: i);
  Libro conHoja(Hoja h) =>
      _con(hojas: [for (final (i, x) in hojas.indexed) i == actual ? h : x]);

  /// Un nombre que no esté cogido y que admita el archivo.
  String _libre(String n, [int? salvo]) {
    var base = n.replaceAll(RegExp(r"[\[\]:*?/\\]"), ' ').trim();
    if (base.isEmpty) base = 'Hoja';
    if (base.length > 28) base = base.substring(0, 28).trim();
    var r = base;
    for (var i = 2;
        hojas.indexed.any((e) =>
            e.$1 != salvo && e.$2.titulo.toLowerCase() == r.toLowerCase());
        i++) {
      r = '$base $i';
    }
    return r;
  }

  Libro anade() => _con(
      hojas: [...hojas, Hoja.vacia(_libre('Hoja ${hojas.length + 1}'))],
      actual: hojas.length);
  Libro duplica() => _con(
      hojas: [...hojas]
        ..insert(actual + 1, hoja.con(titulo: _libre(hoja.titulo))),
      actual: actual + 1);
  Libro quita() {
    if (hojas.length < 2) return this;
    final fuera = hoja.titulo;
    return _con(hojas: [
      for (final (i, h) in hojas.indexed)
        if (i != actual)
          _sigue(
              h,
              (r) => r.hoja?.toLowerCase() == fuera.toLowerCase()
                  ? const Fijo(ErrorHoja.ref)
                  : r)
    ], actual: actual == 0 ? 0 : actual - 1);
  }

  Libro mueve(int cuanto) {
    final a = actual + cuanto;
    if (a < 0 || a >= hojas.length) return this;
    final h = [...hojas];
    h.insert(a, h.removeAt(actual));
    return _con(hojas: h, actual: a);
  }

  /// Le cambia el nombre, también en las fórmulas de las demás.
  Libro renombra(String n) {
    final antes = hoja.titulo, r = _libre(n, actual);
    return _con(hojas: [
      for (final (i, h) in hojas.indexed)
        _sigue(
            i == actual ? h.con(titulo: r) : h,
            (x) =>
                x.hoja?.toLowerCase() == antes.toLowerCase() ? x.deHoja(r) : x)
    ]);
  }

  static Hoja _sigue(Hoja h, Nodo Function(Ref) f) {
    if (!h.celdas
        .any((r) => r.any((t) => t.startsWith('=') && t.contains('!')))) {
      return h;
    }
    return h.con(celdas: [
      for (final r in h.celdas)
        [
          for (final t in r)
            if (!t.startsWith('=') || !t.contains('!'))
              t
            else if (Nodo.lee(t) case final n?)
              '=${n.cambia((x) => switch (x) {
                    Ref x => f(x),
                    Rango x => switch (f(x.a)) {
                        Ref a => Rango(a, x.b.deHoja(a.hoja)),
                        final otro => otro
                      },
                    _ => x
                  }).escrita(ingles: false)}'
            else
              t
        ]
    ]);
  }

  /// Pone o quita filas o columnas en la hoja actual; las fórmulas de todas la siguen.
  Libro lineas(bool filas, int en, int cuantas) {
    final nueva = cuantas > 0
        ? hoja.pone(filas, en, cuantas)
        : hoja.quita(filas, en, -cuantas);
    if (identical(nueva, hoja)) return this;
    final n = hoja.titulo;
    return _con(hojas: [
      for (final (i, h) in hojas.indexed)
        if (i == actual)
          nueva
        else if (!h.celdas
            .any((r) => r.any((t) => t.startsWith('=') && t.contains('!'))))
          h
        else
          h.con(celdas: [
            for (final r in h.celdas)
              [for (final t in r) Hoja.mueve(t, filas, en, cuantas, hoja: n)]
          ])
    ]);
  }

  /// Cambia un texto por otro. [soloHoja]: solo en la que se ve.
  ({Libro libro, int cuantas}) reemplaza(String que, String por,
      {bool soloHoja = true, bool mayusculas = false}) {
    var n = 0;
    if (que.isEmpty) return (libro: this, cuantas: 0);
    final r = RegExp(RegExp.escape(que), caseSensitive: mayusculas);
    final h = [
      for (final (i, x) in hojas.indexed)
        if (soloHoja && i != actual)
          x
        else
          x.escribeVarias({
            for (final (f, c) in x.todo.celdas)
              if (x.celdas[f][c].contains(r))
                (f, c): () {
                  n += r.allMatches(x.celdas[f][c]).length;
                  return Hoja.limpia(x.celdas[f][c].replaceAll(r, por));
                }()
          })
    ];
    return (libro: n == 0 ? this : _con(hojas: h), cuantas: n);
  }

  @override
  List<Formato> get formatos => [
        (extension: 'xlsx', boton: 'Guardar', bytes: xlsx),
        (extension: 'pdf', boton: 'Guardar en PDF', bytes: pdf),
        (extension: 'csv', boton: 'Guardar CSV', bytes: csv),
      ];

  /// Todas las hojas, cada una en sus páginas.
  Future<Uint8List> pdf() =>
      hacePdf([for (final h in hojas) ...PintaHoja.paginas(h)], titulo: titulo);

  Uint8List xlsx() => guardaXlsx(this);

  /// Separado por «;», que es como lo abren las hojas de cálculo en español.
  Uint8List csv() {
    String campo(String s) =>
        s.contains(RegExp('[;"\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
    final u = hoja.usada;
    final filas = [
      for (var f = 0; f <= (u?.f2 ?? 0); f++)
        [for (var c = 0; c <= (u?.c2 ?? 0); c++) campo(hoja.visto(f, c))]
            .join(';')
    ];
    // Con la marca del principio, se sabe que es UTF-8.
    return utf8.encode('\uFEFF${filas.join('\r\n')}\r\n');
  }
}
