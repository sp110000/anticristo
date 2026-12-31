// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/obra.dart
//
// Lo que se crea en LILI: un guion de texto que escribe el modelo y edita la
// persona, y los archivos en que se guarda.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Un formato en el que se guarda: extensión y texto del botón.
typedef Formato = ({
  String extension,
  String boton,
  FutureOr<Uint8List> Function() bytes
});

abstract class Obra {
  const Obra();
  String get titulo;
  String get guion;
  List<Formato> get formatos;

  /// Lo que la persona debe saber de cómo ha quedado.
  List<String> get avisos => const [];

  /// Lo que ha escrito el modelo al pedirle un cambio, con lo que esta obra tenía y el
  /// guion no cuenta: formato, imágenes, gráficos.
  Obra tras(Obra nueva) => nueva;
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

  /// Relaciones rId1, rId2… Un destino con «://» o «mailto:» está fuera del archivo.
  static String relaciones(List<(String, String)> r) =>
      '$cabecera<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${r.indexed.map((e) => '<Relationship Id="rId${e.$1 + 1}" Type="$tiposRelacion/${e.$2.$1}" Target="${texto(e.$2.$2)}"${e.$2.$1 == 'hyperlink' ? ' TargetMode="External"' : ''}/>').join()}</Relationships>';

  static const _tiposImagen = {
    'png': 'image/png', 'jpeg': 'image/jpeg', 'gif': 'image/gif', //
    'bmp': 'image/bmp', 'webp': 'image/webp'
  };

  /// La extensión de una imagen por sus primeros bytes, o `null` si no lo es.
  static String? extension(Uint8List b) {
    if (b.length < 12) return null;
    if (b[0] == 0x89 && b[1] == 0x50) return 'png';
    if (b[0] == 0xFF && b[1] == 0xD8) return 'jpeg';
    if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'gif';
    if (b[0] == 0x42 && b[1] == 0x4D) return 'bmp';
    if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) return 'webp';
    return null;
  }

  /// Empaqueta [f] (ruta → XML o bytes) con el tipo que diga [tipo].
  static Uint8List empaqueta(
      Map<String, Object> f, String Function(String ruta) tipo) {
    final extensiones = {
      for (final r in f.keys)
        if (f[r] is! String) r.split('.').last
    };
    final todo = {
      '[Content_Types].xml':
          '$cabecera<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '${extensiones.map((e) => '<Default Extension="$e" ContentType="${_tiposImagen[e] ?? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'}"/>').join()}'
              '${f.keys.where((r) => r.endsWith('.xml')).map((r) => '<Override PartName="/$r" ContentType="${tipo(r)}"/>').join()}</Types>',
      ...f,
    };
    final zip = Archive();
    for (final e in todo.entries) {
      final v = e.value;
      final b = v is String ? utf8.encode(v) : v as Uint8List;
      zip.addFile(ArchiveFile(e.key, b.length, b));
    }
    return Uint8List.fromList(ZipEncoder().encode(zip));
  }
}
