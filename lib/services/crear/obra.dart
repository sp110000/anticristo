// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/obra.dart
//
// Lo que se crea en LILI: un guion de texto que escribe el modelo y edita la
// persona, y los archivos en que se guarda.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Un formato en el que se guarda: extensión y texto del botón.
typedef Formato = ({
  String extension,
  String boton,
  Uint8List Function() bytes
});

abstract class Obra {
  const Obra();
  String get titulo;
  String get guion;
  List<Formato> get formatos;

  /// Lo que la persona debe saber de cómo ha quedado.
  List<String> get avisos => const [];
}

/// Las piezas comunes de un archivo DOCX, XLSX o PPTX.
abstract final class Ooxml {
  static const cabecera =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
  static const tiposRelacion =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

  /// XML no admite los caracteres de control.
  static String texto(String s) => const HtmlEscape().convert(
      s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), ''));

  static String relaciones(List<(String, String)> r) =>
      '$cabecera<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${r.indexed.map((e) => '<Relationship Id="rId${e.$1 + 1}" Type="$tiposRelacion/${e.$2.$1}" Target="${e.$2.$2}"/>').join()}</Relationships>';

  /// Empaqueta [f] (ruta → XML) con el tipo que diga [tipo].
  static Uint8List empaqueta(
      Map<String, String> f, String Function(String ruta) tipo) {
    final todo = {
      '[Content_Types].xml':
          '$cabecera<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '${f.keys.where((r) => r.endsWith('.xml')).map((r) => '<Override PartName="/$r" ContentType="${tipo(r)}"/>').join()}</Types>',
      ...f,
    };
    final zip = Archive();
    for (final e in todo.entries) {
      final b = utf8.encode(e.value);
      zip.addFile(ArchiveFile(e.key, b.length, b));
    }
    return Uint8List.fromList(ZipEncoder().encode(zip));
  }
}
