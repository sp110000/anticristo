// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/documento.dart
//
// Un documento de texto. El guion es Markdown sencillo: títulos, párrafos, listas,
// tablas, negrita y cursiva. Se guarda en Word y se abre desde Word.

import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../code/gramatica_code.dart';
import '../documentos/bloque.dart';
import '../documentos/lector_office.dart';
import 'obra.dart';

enum TipoParrafo {
  titulo('Título', '# ', 'Title'),
  apartado('Apartado', '## ', 'Heading1'),
  subapartado('Subapartado', '### ', 'Heading2'),
  texto('Texto', '', 'Normal'),
  punto('Lista', '- ', 'ListBullet'),
  numero('Lista numerada', '1. ', 'ListNumber'),
  tabla('Tabla', '', '');

  const TipoParrafo(this.nombre, this.marca, this.estilo);
  final String nombre, marca, estilo;
}

class Parrafo {
  final TipoParrafo tipo;

  /// Con sus marcas: `**negrita**` y `*cursiva*`.
  final String texto;
  final List<List<String>> filas;
  const Parrafo(this.tipo, this.texto, [this.filas = const []]);

  static final _marcas = RegExp(
      r'\*\*(?=\S)(.+?)(?<=\S)\*\*|(?<![\w*])\*(?=\S)([^*]+?)(?<=\S)\*(?![\w*])');

  /// Los trozos con su letra. [marcas]: también los asteriscos, para quien edita.
  static List<({String t, bool negrita, bool cursiva, bool marca})> trozos(
      String s,
      {bool marcas = false}) {
    final r = <({String t, bool negrita, bool cursiva, bool marca})>[];
    void pon(String t, {bool n = false, bool c = false, bool m = false}) {
      if (t.isNotEmpty) r.add((t: t, negrita: n, cursiva: c, marca: m));
    }

    var i = 0;
    for (final m in _marcas.allMatches(s)) {
      final n = m[1] != null, a = n ? '**' : '*';
      pon(s.substring(i, m.start));
      if (marcas) pon(a, m: true);
      pon(m[1] ?? m[2]!, n: n, c: !n);
      if (marcas) pon(a, m: true);
      i = m.end;
    }
    pon(s.substring(i));
    return r;
  }
}

class Documento extends Obra {
  final List<Parrafo> parrafos;
  final String? _nombre;
  @override
  final List<String> avisos;
  const Documento(this.parrafos, {String? nombre, this.avisos = const []})
      : _nombre = nombre;

  Documento conParrafos(List<Parrafo> p) => Documento(p, nombre: _nombre);

  factory Documento.vacio() => const Documento(
      [Parrafo(TipoParrafo.titulo, ''), Parrafo(TipoParrafo.texto, '')]);

  @override
  String get titulo {
    final t = _nombre ??
        parrafos
            .where((p) => p.tipo.index < 3 && p.texto.trim().isNotEmpty)
            .firstOrNull
            ?.texto ??
        '';
    final limpio = [for (final x in Parrafo.trozos(t)) x.t].join().trim();
    return limpio.isEmpty ? 'Documento' : limpio;
  }

  static const instrucciones = '''
Escribes documentos. Usa el idioma de la petición. Responde solo con el documento, sin comentarios antes ni después.
Empieza con «# » y el título. Usa «## » para los apartados, «- » para listas, «1. » para pasos, **negrita** para lo importante y tablas con | si ayudan.
Escribe párrafos completos y claros. No inventes datos, nombres, cifras ni fechas: si faltan, deja un hueco entre corchetes, como [fecha].''';

  static const gramatica = '''
root ::= pienso? "# " linea bloque{1,120}
bloque ::= linea "\\n"?
linea ::= [^`\\n] [^\\n]{0,1500} "\\n"
${GramaticaCode.pienso}
''';

  static final _separador = RegExp(r'^\|?[\s:|-]+\|?$');
  static List<String> _fila(String l) => l
      .replaceFirst(RegExp(r'^\|'), '')
      .replaceFirst(RegExp(r'\|$'), '')
      .split(RegExp(r'(?<!\\)\|'))
      .map((c) => c.replaceAll(r'\|', '|').trim())
      .toList();

  static Documento? leer(String guion) {
    final r = <Parrafo>[];
    for (final cruda in guion.split('\n')) {
      final l = cruda.trim();
      if (l.isEmpty || l.startsWith('```')) continue;
      if (l.startsWith('|') && l.length > 1) {
        if (_separador.hasMatch(l) && l.contains('-')) continue;
        final antes = r.lastOrNull;
        if (antes?.tipo == TipoParrafo.tabla) {
          antes!.filas.add(_fila(l));
        } else {
          r.add(Parrafo(TipoParrafo.tabla, '', [_fila(l)]));
        }
        continue;
      }
      if (RegExp(r'^([-*_])\1{2,}$').hasMatch(l)) continue;
      final m = RegExp(r'^(#{1,6}|[-*•+]|\d{1,3}[.)])\s+(.*)$').firstMatch(l);
      if (m == null) {
        // Cada línea, un párrafo: la firma de una carta son varias.
        r.add(Parrafo(TipoParrafo.texto, l));
        continue;
      }
      final marca = m[1]!;
      r.add(Parrafo(
          switch (marca) {
            '#' => r.any((p) => p.tipo == TipoParrafo.titulo)
                ? TipoParrafo.apartado
                : TipoParrafo.titulo,
            '##' => TipoParrafo.apartado,
            _ when marca.startsWith('#') => TipoParrafo.subapartado,
            _ when RegExp(r'^\d').hasMatch(marca) => TipoParrafo.numero,
            _ => TipoParrafo.punto,
          },
          m[2]!));
    }
    // «Aquí tienes el documento:» no es parte de él.
    if (r.length > 1 &&
        r.first.tipo == TipoParrafo.texto &&
        r.first.texto.endsWith(':') &&
        r[1].tipo == TipoParrafo.titulo) {
      r.removeAt(0);
    }
    return r.isEmpty ? null : Documento(r);
  }

  @override
  String get guion {
    final b = StringBuffer();
    TipoParrafo? antes;
    var n = 0;
    for (final p in parrafos) {
      final lista = p.tipo == TipoParrafo.punto || p.tipo == TipoParrafo.numero;
      n = p.tipo == TipoParrafo.numero ? (antes == p.tipo ? n + 1 : 1) : 0;
      if (antes != null) b.write(lista && antes == p.tipo ? '\n' : '\n\n');
      if (p.tipo == TipoParrafo.tabla) {
        b.write(tablaMarkdown(p.filas));
      } else {
        b.write('${n > 0 ? '$n. ' : p.tipo.marca}${p.texto}');
      }
      antes = p.tipo;
    }
    return '$b';
  }

  // ──────────────────────────────── Word ────────────────────────────────

  @override
  List<Formato> get formatos => [
        (extension: 'docx', boton: 'Guardar Word', bytes: docx),
        (
          extension: 'md',
          boton: 'Guardar Markdown',
          bytes: () => utf8.encode('$guion\n')
        ),
      ];

  static String _letras(String s, {bool negrita = false}) => [
        for (final t in Parrafo.trozos(s))
          '<w:r>${t.negrita || t.cursiva || negrita ? '<w:rPr>${t.negrita || negrita ? '<w:b/>' : ''}${t.cursiva ? '<w:i/>' : ''}</w:rPr>' : ''}'
              '<w:t xml:space="preserve">${Ooxml.texto(t.t)}</w:t></w:r>'
      ].join();

  Uint8List docx() {
    const ns =
        'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
    final cuerpo = StringBuffer();
    // Cada lista numerada empieza en 1: la 1 es la de puntos.
    var listas = 1;
    TipoParrafo? antes;
    for (final p in parrafos) {
      if (p.tipo == TipoParrafo.tabla) {
        final n = p.filas.fold(1, (m, f) => f.length > m ? f.length : m);
        final ancho = 9000 ~/ n;
        cuerpo.write(
            '<w:tbl><w:tblPr><w:tblW w:w="${ancho * n}" w:type="dxa"/><w:tblBorders>'
            '${[
          'top',
          'left',
          'bottom',
          'right',
          'insideH',
          'insideV'
        ].map((l) => '<w:$l w:val="single" w:sz="4" w:space="0" w:color="999999"/>').join()}'
            '</w:tblBorders><w:tblCellMar><w:left w:w="100" w:type="dxa"/><w:right w:w="100" w:type="dxa"/></w:tblCellMar></w:tblPr>'
            '<w:tblGrid>${'<w:gridCol w:w="$ancho"/>' * n}</w:tblGrid>');
        for (final (i, f) in p.filas.indexed) {
          cuerpo.write(
              '<w:tr>${i == 0 ? '<w:trPr><w:tblHeader/></w:trPr>' : ''}');
          for (var c = 0; c < n; c++) {
            cuerpo.write(
                '<w:tc><w:tcPr><w:tcW w:w="$ancho" w:type="dxa"/></w:tcPr>'
                '<w:p><w:pPr><w:spacing w:after="40"/></w:pPr>${_letras(c < f.length ? f[c] : '', negrita: i == 0)}</w:p></w:tc>');
          }
          cuerpo.write('</w:tr>');
        }
        // Word necesita un párrafo entre dos tablas.
        cuerpo.write('</w:tbl><w:p/>');
      } else {
        if (p.tipo == TipoParrafo.numero && antes != p.tipo) listas++;
        final num = switch (p.tipo) {
          TipoParrafo.punto => 1,
          TipoParrafo.numero => listas,
          _ => 0
        };
        cuerpo.write('<w:p><w:pPr><w:pStyle w:val="${p.tipo.estilo}"/>'
            '${num == 0 ? '' : '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="$num"/></w:numPr>'}</w:pPr>${_letras(p.texto)}</w:p>');
      }
      antes = p.tipo;
    }
    String estilo(String id, String nombre, int cuerpo,
            {bool negrita = false,
            int antes = 0,
            int despues = 120,
            int? nivel}) =>
        '<w:style w:type="paragraph"${id == 'Normal' ? ' w:default="1"' : ''} w:styleId="$id"><w:name w:val="$nombre"/>'
        '${id == 'Normal' ? '' : '<w:basedOn w:val="Normal"/><w:next w:val="${nivel == null ? id : 'Normal'}"/>'}<w:qFormat/>'
        '<w:pPr>${nivel == null ? '' : '<w:keepNext/>'}<w:spacing w:before="$antes" w:after="$despues"${id == 'Normal' ? ' w:line="276" w:lineRule="auto"' : ''}/>'
        '${nivel == null ? '' : '<w:outlineLvl w:val="$nivel"/>'}</w:pPr>'
        '<w:rPr>${negrita ? '<w:b/>' : ''}<w:sz w:val="${cuerpo * 2}"/></w:rPr></w:style>';
    String abstracta(int id, bool numeros) =>
        '<w:abstractNum w:abstractNumId="$id"><w:multiLevelType w:val="singleLevel"/>'
        '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="${numeros ? 'decimal' : 'bullet'}"/><w:lvlText w:val="${numeros ? '%1.' : '•'}"/>'
        '<w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>';
    final f = {
      '_rels/.rels':
          Ooxml.relaciones([('officeDocument', 'word/document.xml')]),
      'word/document.xml':
          '${Ooxml.cabecera}<w:document $ns><w:body>$cuerpo<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
              '<w:pgMar w:top="1418" w:right="1418" w:bottom="1418" w:left="1418" w:header="709" w:footer="709" w:gutter="0"/></w:sectPr></w:body></w:document>',
      'word/_rels/document.xml.rels': Ooxml.relaciones(
          [('styles', 'styles.xml'), ('numbering', 'numbering.xml')]),
      'word/styles.xml': '${Ooxml.cabecera}<w:styles $ns><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/>'
          '<w:sz w:val="22"/><w:lang w:val="es-ES"/></w:rPr></w:rPrDefault></w:docDefaults>'
          '${estilo('Normal', 'Normal', 11, despues: 160)}${estilo('Title', 'Title', 26, negrita: true, despues: 240)}'
          '${estilo('Heading1', 'heading 1', 16, negrita: true, antes: 320, nivel: 0)}'
          '${estilo('Heading2', 'heading 2', 13, negrita: true, antes: 200, nivel: 1)}'
          '${estilo('ListBullet', 'List Bullet', 11, despues: 60)}${estilo('ListNumber', 'List Number', 11, despues: 60)}</w:styles>',
      'word/numbering.xml':
          '${Ooxml.cabecera}<w:numbering $ns>${abstracta(0, false)}${abstracta(1, true)}'
              '${[
        for (var i = 1; i <= listas; i++)
          '<w:num w:numId="$i"><w:abstractNumId w:val="${i == 1 ? 0 : 1}"/>'
              '${i == 1 ? '' : '<w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride>'}</w:num>'
      ].join()}</w:numbering>',
    };
    const tipo =
        'application/vnd.openxmlformats-officedocument.wordprocessingml';
    return Ooxml.empaqueta(
        f,
        (r) =>
            '$tipo.${r.contains('document') ? 'document.main' : r.contains('styles') ? 'styles' : 'numbering'}+xml');
  }

  /// Abre un Word con sus títulos, listas, tablas, negrita y cursiva.
  static Documento abrir(Uint8List bytes, String nombre) {
    final z = ZipDocumento(bytes);
    final cuerpo = z.xml('word/document.xml')?.rootElement.hijo('body');
    if (cuerpo == null) throw DocumentoIlegible('No es un documento de Word.');
    // Estilo → nombre, nivel de título y si es de lista.
    final estilos = <String, ({String nombre, int? nivel, String? lista})>{};
    for (final e in z.xml('word/styles.xml')?.rootElement.hijos('style') ??
        const <XmlElement>[]) {
      final nombre = e.hijo('name')?.at('val')?.toLowerCase() ?? '';
      final nivel =
          int.tryParse(RegExp(r'^heading (\d)').firstMatch(nombre)?[1] ?? '') ??
              switch (int.tryParse(
                  e.dentro('outlineLvl').firstOrNull?.at('val') ?? '')) {
                final n? when n < 6 => n + 1,
                _ => null
              };
      estilos[e.at('styleId') ?? ''] = (
        nombre: nombre,
        nivel: nivel,
        lista: e.dentro('numId').firstOrNull?.at('val')
      );
    }
    final raizNum = z.xml('word/numbering.xml')?.rootElement;
    final conNumeros = {
      for (final a in raizNum?.hijos('abstractNum') ?? const <XmlElement>[])
        if (!const {'bullet', 'none', null}
            .contains(a.dentro('numFmt').firstOrNull?.at('val')))
          a.at('abstractNumId')
    };
    final numeradas = {
      for (final n in raizNum?.hijos('num') ?? const <XmlElement>[])
        if (conNumeros.contains(n.hijo('abstractNumId')?.at('val')))
          n.at('numId')
    };
    var imagenes = 0;
    bool puesto(XmlElement? pr, String que) =>
        pr?.hijo(que) != null &&
        !const {'0', 'false', 'none'}.contains(pr!.hijo(que)!.at('val'));

    List<String> texto(XmlElement p, {bool letra = true}) {
      final trozos = <(String, String)>[];
      void ve(XmlElement e, String marca) {
        switch (e.name.local) {
          case 't':
            trozos.add((e.innerText, marca));
          case 'tab':
            trozos.add((' ', marca));
          case 'br' || 'cr':
            trozos.add(('\n', ''));
          case 'del' || 'instrText' || 'Fallback' || 'pPr' || 'rPr':
            break;
          case 'blip':
            imagenes++;
          case 'r':
            final pr = e.hijo('rPr');
            final m = !letra
                ? ''
                : puesto(pr, 'b')
                    ? '**'
                    : puesto(pr, 'i')
                        ? '*'
                        : '';
            for (final h in e.childElements) {
              ve(h, m);
            }
          default:
            for (final h in e.childElements) {
              ve(h, marca);
            }
        }
      }

      ve(p, '');
      final b = StringBuffer();
      for (var i = 0; i < trozos.length;) {
        final m = trozos[i].$2;
        final t = StringBuffer();
        while (i < trozos.length && trozos[i].$2 == m) {
          t.write(trozos[i++].$1);
        }
        // Los espacios, fuera de las marcas: «** a**» no es negrita.
        final q = RegExp(r'^(\s*)(.*?)(\s*)$', dotAll: true).firstMatch('$t')!;
        b.write(
            m.isEmpty || q[2]!.isEmpty ? '$t' : '${q[1]}$m${q[2]}$m${q[3]}');
      }
      return '$b'
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
    }

    final crudos = <(int?, Parrafo)>[];
    void bloques(XmlElement de) {
      for (final e in de.childElements) {
        switch (e.name.local) {
          case 'p':
            final pr = e.hijo('pPr');
            final estilo = estilos[pr?.hijo('pStyle')?.at('val') ?? ''];
            final nivel = estilo?.nombre == 'title' ? 0 : estilo?.nivel;
            final lineas = texto(e, letra: nivel == null);
            if (lineas.isEmpty) continue;
            final lista =
                pr?.hijo('numPr')?.hijo('numId')?.at('val') ?? estilo?.lista;
            if (nivel != null) {
              crudos.add(
                  (nivel, Parrafo(TipoParrafo.apartado, lineas.join(' '))));
            } else if (lista != null && lista != '0') {
              crudos.add((
                null,
                Parrafo(
                    numeradas.contains(lista)
                        ? TipoParrafo.numero
                        : TipoParrafo.punto,
                    lineas.join(' '))
              ));
            } else {
              crudos.addAll([
                for (final l in lineas) (null, Parrafo(TipoParrafo.texto, l))
              ]);
            }
          case 'tbl':
            final filas = [
              for (final r in e.hijos('tr'))
                [
                  for (final c in r.hijos('tc'))
                    [for (final p in c.dentro('p')) ...texto(p, letra: false)]
                        .join(' ')
                ]
            ];
            if (filas.isNotEmpty) {
              crudos.add((null, Parrafo(TipoParrafo.tabla, '', filas)));
            }
          case 'sdt' || 'sdtContent' || 'ins' || 'customXml' || 'smartTag':
            bloques(e);
        }
      }
    }

    bloques(cuerpo);
    // El título es el que lleva ese estilo o, si no hay, un nivel 1 al principio.
    final niveles = [
      for (final (n, _) in crudos)
        if (n != null) n
    ];
    final cero = niveles.contains(0) ||
        (crudos.firstOrNull?.$1 == 1 &&
            niveles.where((n) => n == 1).length == 1);
    final alto = niveles.contains(0) ? 0 : 1;
    final apartado = niveles
        .where((n) => !cero || n > alto)
        .fold(9, (a, b) => a < b ? a : b);
    var visto = false;
    return Documento(
        [
          for (final (n, p) in crudos)
            if (n == null)
              p
            else if (cero && n == alto && !visto && (visto = true))
              Parrafo(TipoParrafo.titulo, p.texto)
            else
              Parrafo(
                  n <= apartado
                      ? TipoParrafo.apartado
                      : TipoParrafo.subapartado,
                  p.texto)
        ],
        nombre: nombre,
        avisos: [
          if (imagenes > 0)
            'Las $imagenes imágenes del original no se conservan.',
          'Los colores, tipos de letra y márgenes del original no se conservan: guárdalo con otro nombre.',
        ]);
  }
}
