// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Trabajo de bajo nivel con PDF. Saca sus IMÁGENES, página a página, sin rasterizador: sirve para
// los escaneados y las figuras en cualquier plataforma (en Linux no hay
// `pdfx`). Lee solo lo necesario del formato: objetos, árbol de páginas y
// XObject de imagen. Dart puro. No lanza: lo que no entiende, no lo devuelve.
//
// Admite JPEG (DCTDecode) tal cual y Flate de 1, 2, 4 y 8 bits en gris, RGB o
// paleta (se envuelve en PNG). No admite CCITT, JBIG2 ni JPEG 2000: esas páginas
// se rasterizan donde se puede.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

class ImagenPdf {
  final int pagina; // desde 1
  final int ancho, alto;
  final Uint8List bytes; // JPEG o PNG
  const ImagenPdf(this.pagina, this.ancho, this.alto, this.bytes);
}

/// Imágenes de al menos [minLado] px por lado, en orden de página.
List<ImagenPdf> imagenesDePdf(Uint8List pdf, {int minLado = 120}) {
  try {
    return _Pdf(pdf).imagenes(minLado);
  } catch (_) {
    return const [];
  }
}

/// Corrige un fallo de syncfusion antes de darle el PDF: a su tabla Windows-1252
/// le falta la «ù», así que los octales `\\371`–`\\377` salen corridos una letra
/// («público» → «pûblico») y `\\377` lanza. Se sustituyen por el byte directo,
/// que lee bien. Se reescribe cada flujo EN SU SITIO: si el nuevo no cabe, se
/// deja como estaba. [comprimir] es zlib al máximo (solo se usa en nativo).
Uint8List sinOctalesAltos(
    Uint8List pdf, List<int> Function(List<int>) comprimir) {
  try {
    return _Pdf(pdf).sinOctalesAltos(comprimir);
  } catch (_) {
    return pdf;
  }
}

class _Pdf {
  final Uint8List b;
  late final String s = latin1.decode(b);

  /// Número de objeto → (inicio del cuerpo, texto en el que está).
  final Map<int, (int, String)> obj = {};

  _Pdf(this.b) {
    if (s.contains('/Encrypt')) return;
    for (final m in RegExp(r'(\d+)\s+\d+\s+obj\b').allMatches(s)) {
      obj[int.parse(m[1]!)] = (m.end, s); // el último gana (actualizaciones)
    }
    // Objetos comprimidos.
    for (final e in obj.entries.toList()) {
      final d = _dic(e.value.$1, s);
      if (d == null || !RegExp(r'/Type\s*/ObjStm').hasMatch(d.$1)) continue;
      final datos = _flujo(d, plano: true);
      if (datos == null) continue;
      final t = latin1.decode(datos);
      final n = _entero(d.$1, 'N') ?? 0, first = _entero(d.$1, 'First') ?? 0;
      final nums = RegExp(r'\d+')
          .allMatches(t.substring(0, first.clamp(0, t.length)))
          .map((m) => int.parse(m[0]!))
          .toList();
      for (var i = 0; i < n && i * 2 + 1 < nums.length; i++) {
        final ini = first + nums[i * 2 + 1];
        if (ini < t.length) obj.putIfAbsent(nums[i * 2], () => (ini, t));
      }
    }
  }

  /// Diccionario que empieza en [i] (tras espacios): texto y final.
  (String, int)? _dic(int i, String t) {
    while (i < t.length && ' \r\n\t\u0000'.contains(t[i])) {
      i++;
    }
    if (!t.startsWith('<<', i)) return null;
    var prof = 0;
    for (var j = i; j < t.length; j++) {
      final c = t.codeUnitAt(j);
      if (c == 0x28) {
        var p = 1;
        while (p > 0 && ++j < t.length) {
          final d = t.codeUnitAt(j);
          if (d == 0x5C) {
            j++;
          } else if (d == 0x28) {
            p++;
          } else if (d == 0x29) {
            p--;
          }
        }
      } else if (c == 0x3C && t.startsWith('<<', j)) {
        prof++;
        j++;
      } else if (c == 0x3E && t.startsWith('>>', j)) {
        prof--;
        j++;
        if (prof == 0) return (t.substring(i, j + 1), j + 1);
      }
      if (j - i > 2000000) return null;
    }
    return null;
  }

  int? _entero(String d, String k) {
    final m = RegExp('/$k\\s+(\\d+)(\\s+\\d+\\s+R)?').firstMatch(d);
    if (m == null) return null;
    final n = int.parse(m[1]!);
    if (m[2] == null) return n;
    final o = obj[n];
    if (o == null) return null;
    final v = RegExp(r'\s*(\d+)').matchAsPrefix(o.$2, o.$1);
    return v == null ? null : int.parse(v[1]!);
  }

  static final _octal = RegExp(r'\\37[1-7]');

  Uint8List sinOctalesAltos(List<int> Function(List<int>) comprimir) {
    final out = Uint8List.fromList(b);
    for (final o in obj.values) {
      if (!identical(o.$2, s)) continue;
      final d = _dic(o.$1, s);
      if (d == null ||
          RegExp(r'/Subtype\s*/(Image|Type1C|CIDFontType0C|OpenType)|/Type\s*/(XRef|ObjStm|Metadata)|/Length1')
              .hasMatch(d.$1)) {
        continue;
      }
      final crudo = _flujo(d);
      if (crudo == null) continue;
      final a85 = d.$1.contains('/ASCII85Decode');
      final z = d.$1.contains('/FlateDecode');
      if (d.$1.contains(RegExp(r'/(LZWDecode|ASCIIHexDecode|DecodeParms)'))) {
        continue;
      }
      var plano = a85 ? _a85(crudo) : crudo;
      if (z) plano = Uint8List.fromList(const ZLibDecoder().decodeBytes(plano));
      final t = latin1.decode(plano);
      if (!_octal.hasMatch(t)) continue;
      var nuevo = latin1.encode(t.replaceAllMapped(
          // Una barra escapada (`\\\\`) no empieza un octal.
          RegExp(r'\\(?:37[1-7]|[\s\S])'),
          (m) => m[0]!.length == 4
              ? String.fromCharCode(int.parse(m[0]!.substring(1), radix: 8))
              : m[0]!));
      if (z) nuevo = Uint8List.fromList(comprimir(nuevo));
      if (a85) nuevo = _aA85(nuevo);
      if (nuevo.length > crudo.length) continue;
      final ini = crudo.offsetInBytes - b.offsetInBytes;
      out.setRange(ini, ini + nuevo.length, nuevo);
      out.fillRange(ini + nuevo.length, ini + crudo.length, 0x20);
    }
    return out;
  }

  /// Bytes del flujo que sigue al diccionario [d] del fichero.
  Uint8List? _flujo((String, int) d, {bool plano = false}) {
    var i = s.indexOf('stream', d.$2);
    if (i < 0 || i - d.$2 > 20) return null;
    i += 6;
    if (i < s.length && s[i] == '\r') i++;
    if (i < s.length && s[i] == '\n') i++;
    var n = _entero(d.$1, 'Length') ?? -1;
    if (n < 0 || i + n > b.length) {
      n = s.indexOf('endstream', i) - i;
      if (n < 0) return null;
    }
    final crudo = Uint8List.sublistView(b, i, i + n);
    if (!plano || !d.$1.contains('/FlateDecode')) return crudo;
    return Uint8List.fromList(const ZLibDecoder().decodeBytes(crudo));
  }

  /// Diccionario del valor de [k] en [d], sea en línea o una referencia.
  String? _sub(String d, String k) {
    final m = RegExp('/$k(?![A-Za-z0-9])\\s*').firstMatch(d);
    if (m == null) return null;
    final r = RegExp(r'(\d+)\s+\d+\s+R').matchAsPrefix(d, m.end);
    if (r != null) return _objeto(int.parse(r[1]!));
    return _dic(m.end, d)?.$1;
  }

  String? _objeto(int n) {
    final o = obj[n];
    return o == null ? null : _dic(o.$1, o.$2)?.$1;
  }

  List<ImagenPdf> imagenes(int minLado) {
    final paginas = <(String, String?)>[];
    final vistos = <int>{};
    void baja(int n, String? recursos) {
      if (!vistos.add(n) || paginas.length > 20000) return;
      final d = _objeto(n);
      if (d == null) return;
      final r = _sub(d, 'Resources') ?? recursos;
      final k = RegExp(r'/Kids\s*\[([^\]]*)\]').firstMatch(d);
      if (k == null) {
        paginas.add((d, r));
        return;
      }
      for (final m in RegExp(r'(\d+)\s+\d+\s+R').allMatches(k[1]!)) {
        baja(int.parse(m[1]!), r);
      }
    }

    final cat = obj.keys
        .map(_objeto)
        .whereType<String>()
        .where((d) => RegExp(r'/Type\s*/Catalog').hasMatch(d))
        .lastOrNull;
    final raiz = RegExp(r'/Pages\s+(\d+)').firstMatch(cat ?? '');
    if (raiz == null) return const [];
    baja(int.parse(raiz[1]!), null);

    final out = <ImagenPdf>[];
    for (var p = 0; p < paginas.length; p++) {
      final hechas = <int>{};
      void xobj(String? rec, int prof) {
        final x = rec == null ? null : _sub(rec, 'XObject');
        if (x == null || prof > 3) return;
        for (final m
            in RegExp(r'/[^\s/<>\[\]()]+\s+(\d+)\s+\d+\s+R').allMatches(x)) {
          final n = int.parse(m[1]!);
          if (!hechas.add(n)) continue;
          final o = obj[n];
          final d = o == null || !identical(o.$2, s) ? null : _dic(o.$1, s);
          if (d == null) continue;
          if (RegExp(r'/Subtype\s*/Form').hasMatch(d.$1)) {
            xobj(_sub(d.$1, 'Resources'), prof + 1);
          } else {
            final i = _imagen(d, p + 1, minLado);
            if (i != null) out.add(i);
          }
        }
      }

      xobj(paginas[p].$2, 0);
    }
    return out;
  }

  ImagenPdf? _imagen((String, int) d, int pagina, int minLado) {
    final t = d.$1;
    if (!RegExp(r'/Subtype\s*/Image').hasMatch(t)) return null;
    final w = _entero(t, 'Width') ?? 0, h = _entero(t, 'Height') ?? 0;
    if (w < minLado || h < minLado || w * h > 120000000) return null;
    final filtros =
        RegExp(r'/Filter\s*(\[[^\]]*\]|/\w+)').firstMatch(t)?[1] ?? '';
    final fs = RegExp(r'/(\w+)').allMatches(filtros).map((m) => m[1]!).toList();
    var datos = _flujo(d);
    if (datos == null) return null;
    if (fs.isNotEmpty && fs.first == 'ASCII85Decode') {
      datos = _a85(datos);
      fs.removeAt(0);
    }
    if (fs.length == 1 && fs.first == 'DCTDecode') {
      return ImagenPdf(pagina, w, h, Uint8List.fromList(datos));
    }
    if (fs.length != 1 || fs.first != 'FlateDecode') return null;
    if (RegExp(r'/ImageMask\s+true').hasMatch(t)) return null;
    final bits = _entero(t, 'BitsPerComponent') ?? 8;
    if (bits > 8) return null;
    var canales = 0;
    Uint8List? paleta;
    final cs = RegExp(r'/ColorSpace\s*').firstMatch(t);
    var c = cs == null ? '' : t.substring(cs.end);
    final ref = RegExp(r'(\d+)\s+\d+\s+R').matchAsPrefix(c);
    if (ref != null) {
      final o = obj[int.parse(ref[1]!)];
      c = o == null
          ? ''
          : o.$2
              .substring(o.$1, (o.$1 + 4000).clamp(0, o.$2.length))
              .trimLeft();
    }
    int canalesDe(String x) {
      if (x.startsWith('/DeviceGray') || x.startsWith('/CalGray')) return 1;
      if (x.startsWith('/DeviceRGB') || x.startsWith('/CalRGB')) return 3;
      final icc =
          RegExp(r'\[\s*/(ICCBased|CalRGB|CalGray)(?:\s+(\d+)\s+\d+\s+R)?')
              .matchAsPrefix(x);
      if (icc == null) return 0;
      if (icc[1] == 'CalRGB') return 3;
      if (icc[1] == 'CalGray') return 1;
      return _entero(_objeto(int.parse(icc[2] ?? '-1')) ?? '', 'N') ?? 0;
    }

    canales = canalesDe(c);
    if (canales == 0) {
      final idx = RegExp(r'\[\s*/Indexed\s*').matchAsPrefix(c);
      if (idx == null) return null;
      var base = c.substring(idx.end);
      final rb = RegExp(r'(\d+)\s+\d+\s+R').matchAsPrefix(base);
      if (rb != null) {
        final o = obj[int.parse(rb[1]!)];
        if (o == null) return null;
        base =
            o.$2.substring(o.$1, (o.$1 + 400).clamp(0, o.$2.length)).trimLeft();
      }
      if (canalesDe(base) != 3) return null;
      final cola = RegExp(
              r'(?:R|\]|/DeviceRGB)\s*(\d+)\s*(?:(\d+)\s+\d+\s+R|<([0-9A-Fa-f\s]+)>)')
          .firstMatch(c.substring(idx.end));
      if (cola == null) return null;
      if (cola[2] != null) {
        final o = obj[int.parse(cola[2]!)];
        final e = o == null || !identical(o.$2, s) ? null : _dic(o.$1, s);
        paleta = e == null ? null : _flujo(e, plano: true);
      } else {
        final hx = cola[3]!.replaceAll(RegExp(r'\s'), '');
        paleta = Uint8List.fromList([
          for (var i = 0; i + 1 < hx.length; i += 2)
            int.parse(hx.substring(i, i + 2), radix: 16)
        ]);
      }
      if (paleta == null) return null;
      paleta = Uint8List.sublistView(
          paleta, 0, (paleta.length ~/ 3).clamp(0, 256) * 3);
      canales = 1;
    }
    if (canales != 1 && canales != 3) return null; // CMYK sin comprimir en JPEG
    final pred = _entero(t, 'Predictor') ?? 1;
    Uint8List idat;
    if (pred >= 10) {
      idat = datos; // PDF usa los mismos filtros de fila que PNG
    } else if (pred == 1) {
      final cr = const ZLibDecoder().decodeBytes(datos);
      final fila = (w * canales * bits + 7) ~/ 8;
      if (cr.length < fila * h) return null;
      final con = Uint8List((fila + 1) * h);
      for (var y = 0; y < h; y++) {
        con.setRange(y * (fila + 1) + 1, (y + 1) * (fila + 1), cr, y * fila);
      }
      idat = Uint8List.fromList(const ZLibEncoder().encode(con));
    } else {
      return null;
    }
    return ImagenPdf(
        pagina,
        w,
        h,
        _png(
            w,
            h,
            bits,
            paleta != null
                ? 3
                : canales == 3
                    ? 2
                    : 0,
            idat,
            paleta));
  }
}

Uint8List _png(
    int w, int h, int bits, int tipo, Uint8List idat, Uint8List? plte) {
  final out = BytesBuilder()..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void trozo(String n, List<int> d) {
    final c = [...ascii.encode(n), ...d];
    final l = ByteData(4)..setUint32(0, d.length);
    final k = ByteData(4)..setUint32(0, getCrc32(c));
    out
      ..add(l.buffer.asUint8List())
      ..add(c)
      ..add(k.buffer.asUint8List());
  }

  final ih = ByteData(13)
    ..setUint32(0, w)
    ..setUint32(4, h)
    ..setUint8(8, bits)
    ..setUint8(9, tipo);
  trozo('IHDR', ih.buffer.asUint8List());
  if (plte != null) trozo('PLTE', plte);
  trozo('IDAT', idat);
  trozo('IEND', const []);
  return out.takeBytes();
}

Uint8List _a85(Uint8List d) {
  final out = BytesBuilder();
  final g = <int>[];
  for (final c in d) {
    if (c == 0x7E) break;
    if (c == 0x7A && g.isEmpty) {
      out.add(const [0, 0, 0, 0]);
      continue;
    }
    if (c < 0x21 || c > 0x75) continue;
    g.add(c - 0x21);
    if (g.length == 5) {
      final v = g.fold<int>(0, (a, x) => a * 85 + x);
      out.add([v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255]);
      g.clear();
    }
  }
  if (g.length > 1) {
    final n = g.length;
    while (g.length < 5) {
      g.add(84);
    }
    final v = g.fold<int>(0, (a, x) => a * 85 + x);
    out.add([v >> 24 & 255, v >> 16 & 255, v >> 8 & 255].sublist(0, n - 1));
  }
  return out.takeBytes();
}

Uint8List _aA85(Uint8List d) {
  final out = BytesBuilder();
  for (var i = 0; i < d.length; i += 4) {
    final n = (d.length - i).clamp(0, 4);
    var v = 0;
    for (var k = 0; k < 4; k++) {
      v = v * 256 + (k < n ? d[i + k] : 0);
    }
    if (v == 0 && n == 4) {
      out.addByte(0x7A);
      continue;
    }
    final c = List.filled(5, 0);
    for (var k = 4; k >= 0; k--) {
      c[k] = v % 85 + 0x21;
      v ~/= 85;
    }
    out.add(c.sublist(0, n + 1));
  }
  out.add(const [0x7E, 0x3E]);
  return out.takeBytes();
}
