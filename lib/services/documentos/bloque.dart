// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lo que sale de leer CUALQUIER documento: bloques con su sitio (página, hoja,
// diapositiva…) e imágenes que aún hay que mirar. Dart puro.

import 'dart:typed_data';

enum TipoBloque { titulo, parrafo, lista, tabla, codigo }

class Bloque {
  final TipoBloque tipo;

  /// Texto del bloque (vacío en las tablas).
  final String texto;

  /// Filas de una tabla; la primera es la cabecera.
  final List<List<String>> filas;

  /// Nivel del título (1 = el más alto).
  final int nivel;

  /// Página (desde 1), si el formato tiene páginas.
  final int? pagina;

  /// Sitio legible cuando no hay páginas: «hoja Pedidos», «diapositiva 2».
  final String? lugar;

  const Bloque(this.tipo, this.texto,
      {this.nivel = 1, this.pagina, this.lugar, this.filas = const []});

  const Bloque.titulo(String t, {int nivel = 1, int? pagina, String? lugar})
      : this(TipoBloque.titulo, t, nivel: nivel, pagina: pagina, lugar: lugar);
  const Bloque.parrafo(String t, {int? pagina, String? lugar})
      : this(TipoBloque.parrafo, t, pagina: pagina, lugar: lugar);
  const Bloque.tabla(List<List<String>> f, {int? pagina, String? lugar})
      : this(TipoBloque.tabla, '', filas: f, pagina: pagina, lugar: lugar);

  Bloque en({int? pagina, String? lugar}) => Bloque(tipo, texto,
      nivel: nivel,
      filas: filas,
      pagina: pagina ?? this.pagina,
      lugar: lugar ?? this.lugar);

  /// El bloque como texto (las tablas, en Markdown).
  String get comoTexto => switch (tipo) {
        TipoBloque.tabla => tablaMarkdown(filas),
        TipoBloque.lista => '- $texto',
        _ => texto,
      };
}

/// Imagen dentro de un documento: su texto (OCR) o su descripción se insertan
/// en la posición [antesDe] de los bloques.
class ImagenDocumento {
  final Uint8List bytes;
  final int antesDe;
  final int? pagina;
  final String? lugar;

  /// La página entera es esta imagen (documento escaneado).
  final bool escaneo;
  const ImagenDocumento(this.bytes,
      {required this.antesDe, this.pagina, this.lugar, this.escaneo = false});
}

class Extraccion {
  final List<Bloque> bloques;
  final List<ImagenDocumento> imagenes;

  /// Avisos para la persona («se leyeron las primeras 50.000 filas»).
  final List<String> avisos;
  Extraccion(this.bloques, {this.imagenes = const [], this.avisos = const []});

  String get texto => bloques.map((b) => b.comoTexto).join('\n\n');
  int get caracteres => bloques.fold(0, (n, b) => n + b.comoTexto.length);
}

String _celda(String s) =>
    s.replaceAll('|', r'\|').replaceAll(RegExp(r'\s+'), ' ').trim();

String filaMarkdown(List<String> f) => '| ${f.map(_celda).join(' | ')} |';

String tablaMarkdown(List<List<String>> filas) {
  if (filas.isEmpty) return '';
  final n = filas.fold<int>(0, (m, f) => f.length > m ? f.length : m);
  List<String> ancho(List<String> f) =>
      [...f, for (var i = f.length; i < n; i++) ''];
  return [
    filaMarkdown(ancho(filas.first)),
    '|${'---|' * n}',
    for (final f in filas.skip(1)) filaMarkdown(ancho(f)),
  ].join('\n');
}
