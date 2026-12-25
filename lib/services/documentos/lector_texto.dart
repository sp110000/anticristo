// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Formatos de texto: Markdown, texto, CSV/TSV, JSON, cuadernos de Jupyter,
// subtítulos, correos (.eml) y RTF. Dart puro.

import 'dart:convert';
import 'dart:typed_data';

import 'bloque.dart';
import 'lector_html.dart';
import 'lector_office.dart' show maxFilas;
import 'limpieza.dart';

/// Bytes a texto: UTF-8 y UTF-16 con marca; si no es UTF-8 válido, Windows-1252
/// (lo que guarda Excel en España), nunca un error.
String decodificar(Uint8List b, {String? juego}) {
  if (b.length >= 2 &&
      ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
    final le = b[0] == 0xFF;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < b.length; i += 2)
        le ? b[i] | b[i + 1] << 8 : b[i] << 8 | b[i + 1]
    ]);
  }
  final j = (juego ?? '').toLowerCase();
  if (!j.contains('1252') && !j.contains('8859')) {
    try {
      final t = utf8.decode(b);
      return t.startsWith('\uFEFF') ? t.substring(1) : t;
    } on FormatException {/* no es UTF-8 */}
  }
  return cp1252(b);
}

String cp1252(List<int> b) => String.fromCharCodes(
    b.map((c) => c >= 0x80 && c < 0xA0 ? _alto1252[c - 0x80] : c));
const _alto1252 = [
  0x20AC, 0x81, 0x201A, 0x192, 0x201E, 0x2026, 0x2020, 0x2021, 0x2C6, 0x2030, //
  0x160, 0x2039, 0x152, 0x8D, 0x17D, 0x8F, 0x90, 0x2018, 0x2019, 0x201C, 0x201D,
  0x2022, 0x2013, 0x2014, 0x2DC, 0x2122, 0x161, 0x203A, 0x153, 0x9D, 0x17E,
  0x178
];

/// ¿Parece binario? (bytes nulos al principio, sin ser UTF-16).
bool pareceBinario(Uint8List b) {
  if (b.length >= 2 &&
      (b[0] == 0xFF && b[1] == 0xFE || b[0] == 0xFE && b[1] == 0xFF)) {
    return false;
  }
  final n = b.length < 8000 ? b.length : 8000;
  for (var i = 0; i < n; i++) {
    if (b[i] == 0) return true;
  }
  return false;
}

// ── Markdown y texto ────────────────────────────────────────────────────────

Extraccion leerMarkdown(String t) {
  final out = <Bloque>[];
  final buf = <String>[];
  void soltar() {
    final s = limpiarTexto(buf.join('\n'));
    buf.clear();
    if (s.isNotEmpty) out.add(Bloque.parrafo(s));
  }

  final l = t.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final sepTabla = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$');
  for (var i = 0; i < l.length; i++) {
    final s = l[i];
    final valla = RegExp(r'^\s*(```+|~~~+)').firstMatch(s);
    if (valla != null) {
      soltar();
      final cod = <String>[];
      while (++i < l.length && !l[i].trimLeft().startsWith(valla[1]!)) {
        cod.add(l[i]);
      }
      if (cod.isNotEmpty) out.add(Bloque(TipoBloque.codigo, cod.join('\n')));
      continue;
    }
    final h = RegExp(r'^(#{1,6})\s+(.+?)\s*#*\s*$').firstMatch(s);
    if (h != null) {
      soltar();
      out.add(Bloque.titulo(limpiarLinea(h[2]!), nivel: h[1]!.length));
      continue;
    }
    if (s.contains('|') &&
        i + 1 < l.length &&
        l[i + 1].contains('-') &&
        sepTabla.hasMatch(l[i + 1])) {
      soltar();
      final filas = [_filaMd(s)];
      i++;
      while (i + 1 < l.length && l[i + 1].contains('|')) {
        filas.add(_filaMd(l[++i]));
      }
      out.add(Bloque.tabla(filas));
      continue;
    }
    if (s.trim().isEmpty) {
      soltar();
    } else {
      buf.add(s);
    }
  }
  soltar();
  return Extraccion(out);
}

List<String> _filaMd(String s) {
  var t = s.trim();
  if (t.startsWith('|')) t = t.substring(1);
  if (t.endsWith('|') && !t.endsWith(r'\|')) t = t.substring(0, t.length - 1);
  return [
    for (final c in t.split(RegExp(r'(?<!\\)\|')))
      limpiarLinea(c.replaceAll(r'\|', '|'))
  ];
}

Extraccion leerTexto(String t) => Extraccion([
      for (final p in limpiarTexto(t).split('\n\n'))
        if (p.trim().isNotEmpty) Bloque.parrafo(p)
    ]);

// ── CSV ─────────────────────────────────────────────────────────────────────

Extraccion leerCsv(String t, {String? separador}) {
  final s = separador ?? _separadorDe(t);
  final filas = <List<String>>[];
  var fila = <String>[];
  final c = StringBuffer();
  var comillas = false, cortado = false;
  void fin() {
    fila.add(limpiarLinea(c.toString()));
    c.clear();
    if (fila.any((x) => x.isNotEmpty)) filas.add(fila);
    fila = [];
  }

  for (var i = 0; i < t.length; i++) {
    final ch = t[i];
    if (comillas) {
      if (ch != '"') {
        c.write(ch);
      } else if (i + 1 < t.length && t[i + 1] == '"') {
        c.write('"');
        i++;
      } else {
        comillas = false;
      }
    } else if (ch == '"' && c.toString().trim().isEmpty) {
      c.clear();
      comillas = true;
    } else if (ch == s) {
      fila.add(limpiarLinea(c.toString()));
      c.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < t.length && t[i + 1] == '\n') i++;
      fin();
      if (filas.length >= maxFilas) {
        cortado = i + 1 < t.length;
        break;
      }
    } else {
      c.write(ch);
    }
  }
  if (!cortado) fin();
  if (filas.every((f) => f.length < 2)) return leerTexto(t);
  return Extraccion([Bloque.tabla(filas)],
      avisos: [if (cortado) 'Solo se han leído las primeras $maxFilas filas.']);
}

/// El separador que da el mismo número de columnas en más líneas.
String _separadorDe(String t) {
  final l =
      t.split(RegExp(r'\r?\n')).where((x) => x.trim().isNotEmpty).take(20);
  var mejor = ',', nota = -1.0;
  for (final s in const [';', '\t', ',', '|']) {
    final n = [
      for (final x in l)
        s.allMatches(x.replaceAll(RegExp('"[^"]*"'), '')).length
    ];
    if (n.isEmpty || n.first == 0) continue;
    final p = n.where((v) => v == n.first).length / n.length + n.first * .001;
    if (p > nota) {
      nota = p;
      mejor = s;
    }
  }
  return mejor;
}

// ── Jupyter y subtítulos ────────────────────────────────────────────────────

Extraccion leerIpynb(String t) {
  final j = jsonDecode(t) as Map;
  String une(Object? s) => s is List ? s.join() : '${s ?? ''}';
  final out = <Bloque>[];
  final ims = <ImagenDocumento>[];
  var n = 0;
  for (final c in (j['cells'] as List? ?? const []).whereType<Map>()) {
    final lugar = 'celda ${++n}';
    final s = une(c['source']);
    if (c['cell_type'] == 'markdown') {
      out.addAll(leerMarkdown(s).bloques.map((b) => b.en(lugar: lugar)));
      continue;
    }
    if (s.trim().isNotEmpty) {
      out.add(Bloque(
          c['cell_type'] == 'code' ? TipoBloque.codigo : TipoBloque.parrafo, s,
          lugar: lugar));
    }
    for (final o in (c['outputs'] as List? ?? const []).whereType<Map>()) {
      final d = o['data'] as Map? ?? const {};
      final txt = limpiarTexto(une(o['text'] ?? d['text/plain'])
          .replaceAll(RegExp('\x1B\\[[0-9;]*m'), ''));
      if (txt.isNotEmpty) {
        out.add(Bloque.parrafo(
            'Resultado: ${txt.length > 4000 ? txt.substring(0, 4000) : txt}',
            lugar: lugar));
      }
      final png = d['image/png'] ?? d['image/jpeg'];
      if (png != null) {
        try {
          ims.add(ImagenDocumento(
              base64Decode(une(png).replaceAll(RegExp(r'\s'), '')),
              antesDe: out.length,
              lugar: lugar));
        } on FormatException {/* imagen dañada */}
      }
    }
  }
  return Extraccion(out, imagenes: ims);
}

/// SRT y VTT: un párrafo por minuto aproximado, con su marca de tiempo.
Extraccion leerSubtitulos(String t) {
  final out = <Bloque>[];
  final marca = RegExp(r'(?:(\d+):)?(\d{1,2}):(\d{2})[.,]\d+\s*-->');
  String? inicio;
  var desde = 0, ultimo = '';
  final buf = <String>[];
  void soltar() {
    if (buf.isNotEmpty) {
      out.add(Bloque.parrafo('[$inicio] ${buf.join(' ')}',
          lugar: 'minuto $inicio'));
    }
    buf.clear();
  }

  var dentro = false;
  for (final l in t.split(RegExp(r'\r?\n'))) {
    final m = marca.firstMatch(l);
    if (m != null) {
      final h = int.parse(m[1] ?? '0');
      final s = h * 3600 + int.parse(m[2]!) * 60 + int.parse(m[3]!);
      if (buf.isEmpty || s - desde >= 60) {
        soltar();
        desde = s;
        inicio = '${h > 0 ? '$h:' : ''}${m[2]!.padLeft(2, '0')}:${m[3]}';
      }
      dentro = true;
    } else if (l.trim().isEmpty) {
      dentro = false;
    } else if (dentro) {
      final x = limpiarLinea(l.replaceAll(RegExp(r'<[^>]+>|\{\\[^}]*\}'), ''));
      // Los subtítulos automáticos repiten cada línea.
      if (x.isNotEmpty && x != ultimo) buf.add(ultimo = x);
    }
  }
  soltar();
  return Extraccion(out);
}

// ── Correo ──────────────────────────────────────────────────────────────────

/// Un correo. [adjunto] lee los adjuntos con el lector de su formato.
Extraccion leerEml(Uint8List bytes,
    {Extraccion? Function(String nombre, Uint8List b)? adjunto}) {
  final out = <Bloque>[];
  void parte(String crudo, int prof) {
    final corte = RegExp(r'\r?\n\r?\n').firstMatch(crudo);
    final cab = <String, String>{};
    final cabeza = (corte == null ? crudo : crudo.substring(0, corte.start))
        .replaceAll(RegExp(r'\r?\n[ \t]+'), ' ');
    for (final l in cabeza.split(RegExp(r'\r?\n'))) {
      final i = l.indexOf(':');
      if (i > 0) {
        cab[l.substring(0, i).toLowerCase()] = l.substring(i + 1).trim();
      }
    }
    final cuerpo = corte == null ? '' : crudo.substring(corte.end);
    if (prof == 0) {
      final asunto = _cabecera(cab['subject'] ?? '');
      out.add(Bloque.titulo(asunto.isEmpty ? 'Correo' : asunto));
      out.add(Bloque.parrafo([
        for (final (k, n) in const [
          ('from', 'De'),
          ('to', 'Para'),
          ('cc', 'Copia'),
          ('date', 'Fecha')
        ])
          if ((cab[k] ?? '').isNotEmpty) '$n: ${_cabecera(cab[k]!)}'
      ].join('\n')));
    }
    final tipo = cab['content-type'] ?? 'text/plain';
    String? par(String de, String n) =>
        RegExp('$n\\*?="?([^";]+)"?', caseSensitive: false).firstMatch(de)?[1];
    if (tipo.toLowerCase().startsWith('multipart/') && prof < 8) {
      final f = par(tipo, 'boundary');
      if (f == null) return;
      var ps = cuerpo.split(
          RegExp('(?:^|\r?\n)--${RegExp.escape(f)}(?:--)?[ \t]*(?:\r?\n|\$)'));
      ps = ps.skip(1).where((p) => p.trim().isNotEmpty).toList();
      if (tipo.toLowerCase().startsWith('multipart/alternative')) {
        // Mismo contenido en varios formatos: basta el texto plano, o el HTML.
        bool es(String p, String t) =>
            RegExp('content-type:\\s*$t', caseSensitive: false)
                .hasMatch(p.split(RegExp(r'\r?\n\r?\n')).first);
        final uno = ps.where((p) => es(p, 'text/plain')).firstOrNull ??
            ps.where((p) => es(p, 'text/html')).firstOrNull ??
            ps.lastOrNull;
        if (uno != null) parte(uno, prof + 1);
      } else {
        for (final p in ps) {
          parte(p, prof + 1);
        }
      }
      return;
    }
    final cte = (cab['content-transfer-encoding'] ?? '').toLowerCase();
    Uint8List b;
    try {
      b = cte.contains('base64')
          ? base64Decode(cuerpo.replaceAll(RegExp(r'[^A-Za-z0-9+/=]'), ''))
          : Uint8List.fromList(
              cte.contains('quoted') ? _qp(cuerpo) : latin1.encode(cuerpo));
    } on FormatException {
      return;
    }
    final nombre =
        par(cab['content-disposition'] ?? '', 'filename') ?? par(tipo, 'name');
    if (nombre != null) {
      final n = _cabecera(nombre);
      out.add(Bloque.titulo('Adjunto: $n', nivel: 2));
      final e = adjunto?.call(n, b);
      if (e != null) {
        out.addAll(e.bloques.map((x) => x.en(lugar: 'adjunto $n')));
      }
      return;
    }
    if (!tipo.toLowerCase().startsWith('text/')) return;
    final t = decodificar(b, juego: par(tipo, 'charset'));
    out.addAll(
        (tipo.toLowerCase().contains('html') ? leerHtml(t) : leerTexto(t))
            .bloques);
  }

  parte(latin1.decode(bytes), 0);
  return Extraccion(out);
}

List<int> _qp(String s) {
  final b = <int>[];
  final t = s.replaceAll(RegExp(r'=[ \t]*\r?\n'), '');
  for (var i = 0; i < t.length; i++) {
    final h = t[i] == '=' && i + 2 < t.length
        ? int.tryParse(t.substring(i + 1, i + 3), radix: 16)
        : null;
    if (h != null) {
      b.add(h);
      i += 2;
    } else {
      b.add(t.codeUnitAt(i) & 0xFF);
    }
  }
  return b;
}

/// «=?utf-8?Q?Mi=C3=A9rcoles?=» → «Miércoles».
String _cabecera(String s) => decodificar(Uint8List.fromList(latin1.encode(s)))
        .replaceAll(RegExp(r'\?=\s+=\?'), '?==?')
        .replaceAllMapped(RegExp(r'=\?([^?]+)\?([bqBQ])\?([^?]*)\?='), (m) {
      try {
        final b = m[2]!.toLowerCase() == 'b'
            ? base64Decode(m[3]!)
            : _qp(m[3]!.replaceAll('_', ' '));
        return decodificar(Uint8List.fromList(b), juego: m[1]);
      } on FormatException {
        return m[0]!;
      }
    });

// ── RTF ─────────────────────────────────────────────────────────────────────

const _destinosRtf = {
  'fonttbl', 'colortbl', 'stylesheet', 'info', 'pict', 'object', 'themedata', //
  'colorschememapping', 'latentstyles', 'datastore', 'header', 'footer',
  'headerl', 'headerr', 'footerl', 'footerr', 'headerf', 'footerf', 'fldinst',
  'listtable', 'listoverridetable', 'generator', 'xmlnstbl', 'rsidtbl',
  'pgdsctbl', 'pgptbl', 'filetbl', 'revtbl', 'listtext', 'pntext'
};

Extraccion leerRtf(Uint8List bytes) {
  final s = latin1.decode(bytes);
  final out = <Bloque>[];
  final buf = StringBuffer();
  final pend = <int>[];
  final pila = <(bool, int)>[];
  var oculto = false, uc = 1, saltar = 0;
  var nivel = -1;
  final celdas = <String>[];
  final filas = <List<String>>[];
  void vaciar() {
    if (pend.isNotEmpty) buf.write(cp1252(pend));
    pend.clear();
  }

  void finTabla() {
    if (filas.isNotEmpty) out.add(Bloque.tabla(List.of(filas)));
    filas.clear();
  }

  void parrafo() {
    vaciar();
    final t = limpiarTexto(buf.toString());
    buf.clear();
    if (t.isEmpty) return;
    finTabla();
    out.add(nivel >= 0 && nivel < 6
        ? Bloque.titulo(limpiarLinea(t), nivel: nivel + 1)
        : Bloque.parrafo(t));
  }

  final ctl =
      RegExp(r"\\(?:'([0-9a-fA-F]{2})|([a-zA-Z]+)(-?\d+)? ?|([^a-zA-Z]))");
  for (var i = 0; i < s.length;) {
    final c = s[i];
    if (c == '{') {
      vaciar();
      pila.add((oculto, uc));
      i++;
      if (s.startsWith(r'{\*', i - 1)) oculto = true;
      continue;
    }
    if (c == '}') {
      vaciar();
      if (pila.isNotEmpty) (oculto, uc) = pila.removeLast();
      i++;
      continue;
    }
    if (c == '\\') {
      final m = ctl.matchAsPrefix(s, i);
      if (m == null) {
        i++;
        continue;
      }
      i = m.end;
      if (m[1] != null) {
        if (saltar > 0) {
          saltar--;
        } else if (!oculto) {
          pend.add(int.parse(m[1]!, radix: 16));
        }
        continue;
      }
      if (m[4] != null) {
        if (oculto) continue;
        if (m[4] == '~') buf.write(' ');
        if (r'\{}'.contains(m[4]!)) {
          vaciar();
          buf.write(m[4]);
        }
        continue;
      }
      final p = m[2]!;
      final n = int.tryParse(m[3] ?? '');
      if (_destinosRtf.contains(p)) oculto = true;
      if (p == 'bin' && n != null) i += n;
      if (p == 'uc') uc = n ?? 1;
      if (oculto) continue;
      vaciar();
      switch (p) {
        case 'u':
          buf.writeCharCode((n ?? 63) < 0 ? n! + 65536 : n ?? 63);
          saltar = uc;
        case 'par' || 'sect':
          parrafo();
        case 'pard':
          nivel = -1;
        case 'outlinelevel':
          nivel = n ?? -1;
        case 'line':
          buf.write('\n');
        case 'tab':
          buf.write('\t');
        case 'cell':
          celdas.add(limpiarLinea(buf.toString()));
          buf.clear();
        case 'row':
          if (celdas.isNotEmpty) filas.add(List.of(celdas));
          celdas.clear();
        case 'emdash':
          buf.write('—');
        case 'endash':
          buf.write('–');
        case 'bullet':
          buf.write('•');
        case 'lquote' || 'rquote':
          buf.write('’');
        case 'ldblquote' || 'rdblquote':
          buf.write('"');
      }
      continue;
    }
    i++;
    if (c == '\r' || c == '\n') continue;
    if (saltar > 0) {
      saltar--;
      continue;
    }
    if (!oculto) {
      vaciar();
      buf.write(c);
    }
  }
  parrafo();
  finTabla();
  return Extraccion(out);
}
