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
    if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) {
      return 'webp';
    }
    return null;
  }

  /// Ancho y alto de una imagen, por su cabecera.
  static (int, int)? medidas(Uint8List b) {
    final d = ByteData.sublistView(b);
    try {
      switch (extension(b)) {
        case 'png':
          return (d.getUint32(16), d.getUint32(20));
        case 'gif':
          return (d.getUint16(6, Endian.little), d.getUint16(8, Endian.little));
        case 'bmp':
          return (
            d.getInt32(18, Endian.little),
            d.getInt32(22, Endian.little).abs()
          );
        case 'webp':
          final t = String.fromCharCodes(b, 12, 16);
          if (t == 'VP8X') {
            int tres(int i) => b[i] | b[i + 1] << 8 | b[i + 2] << 16;
            return (tres(24) + 1, tres(27) + 1);
          }
          if (t == 'VP8L') {
            final v = d.getUint32(21, Endian.little);
            return ((v & 0x3FFF) + 1, (v >> 14 & 0x3FFF) + 1);
          }
          return (
            d.getUint16(26, Endian.little) & 0x3FFF,
            d.getUint16(28, Endian.little) & 0x3FFF
          );
        case 'jpeg':
          var i = 2, giro = false;
          while (i + 9 < b.length) {
            if (b[i] != 0xFF) return null;
            final m = b[i + 1];
            if (m == 0xFF) {
              i++;
              continue;
            }
            final n = d.getUint16(i + 2);
            if (m == 0xE1) giro = _girada(b, i + 4, n - 2);
            if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
              final h = d.getUint16(i + 5), w = d.getUint16(i + 7);
              return giro ? (h, w) : (w, h);
            }
            i += 2 + n;
          }
      }
    } on RangeError {
      // Cortada: no se puede usar.
    }
    return null;
  }

  /// Las fotos de un teléfono pueden venir tumbadas con una nota que lo dice.
  static bool _girada(Uint8List b, int i, int n) {
    if (n < 16 || String.fromCharCodes(b, i, i + 4) != 'Exif') return false;
    final d = ByteData.sublistView(b, i + 6, i + n);
    final e = d.getUint8(0) == 0x49 ? Endian.little : Endian.big;
    final t = d.getUint32(4, e), cuantas = d.getUint16(t, e);
    for (var k = 0; k < cuantas; k++) {
      final p = t + 2 + k * 12;
      if (d.getUint16(p, e) == 0x0112) return d.getUint16(p + 8, e) >= 5;
    }
    return false;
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
