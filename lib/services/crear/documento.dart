// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/documento.dart
//
// Un documento de texto. El modelo lo escribe en Markdown sencillo; el formato, las
// imágenes y los gráficos que pone la persona van aparte. Se guarda y se abre en DOCX.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../code/gramatica_code.dart';
import '../documentos/bloque.dart';
import 'docx.dart';
import 'estilo.dart';
import 'lienzo.dart';
import 'lienzo_pdf.dart';
import 'maqueta.dart';
import 'obra.dart';
import 'parrafo.dart';

export 'parrafo.dart';

class Documento extends Obra {
  final List<Parrafo> parrafos;
  final Pagina pagina;
  final Map<TipoParrafo, Forma> formas;
  final String? _nombre;
  @override
  final List<String> avisos;
  const Documento(this.parrafos,
      {this.pagina = const Pagina(),
      this.formas = formasNormales,
      String? nombre,
      this.avisos = const []})
      : _nombre = nombre;

  Documento con(
          {List<Parrafo>? parrafos,
          Pagina? pagina,
          Map<TipoParrafo, Forma>? formas,
          List<String>? avisos}) =>
      Documento(parrafos ?? this.parrafos,
          pagina: pagina ?? this.pagina,
          formas: formas ?? this.formas,
          nombre: _nombre,
          avisos: avisos ?? this.avisos);

  factory Documento.vacio() => const Documento([Parrafo.vacio()]);

  @override
  String get titulo {
    final t = _nombre ??
        parrafos
            .where((p) => p.tipo.nivel != null && p.texto.trim().isNotEmpty)
            .firstOrNull
            ?.texto ??
        '';
    return t.trim().isEmpty ? 'Documento' : t.trim();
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

  /// Un objeto que el guion no puede contar: `![imagen 2]`.
  static final _objeto = RegExp(r'^!\[(imagen|gráfico|índice|salto) ?(\d*)\]',
      caseSensitive: false);

  static Documento? leer(String guion) {
    final r = <Parrafo>[];
    var tabla = <List<String>>[];
    void cierra() {
      if (tabla.isNotEmpty) r.add(Parrafo.tabla(Tabla.de(tabla, marcas: true)));
      tabla = [];
    }

    for (final cruda in guion.split('\n')) {
      final l = cruda.trim();
      if (l.startsWith('|') && l.length > 1) {
        if (!(_separador.hasMatch(l) && l.contains('-'))) tabla.add(_fila(l));
        continue;
      }
      if (l.isEmpty || l.startsWith('```')) continue;
      cierra();
      if (RegExp(r'^([-*_])\1{2,}$').hasMatch(l)) continue;
      if (_objeto.firstMatch(l) case final m?) {
        if (m[1]!.toLowerCase() == 'índice') {
          r.add(const Parrafo.vacio(TipoParrafo.indice));
        }
        if (m[1]!.toLowerCase() == 'salto') {
          r.add(const Parrafo.vacio(TipoParrafo.salto));
        }
        // Las imágenes y los gráficos los devuelve [tras].
        if (m[2]!.isNotEmpty) r.add(Parrafo(TipoParrafo.texto, l));
        continue;
      }
      final m = RegExp(r'^(#{1,6}|[-*•+>]|\d{1,3}[.)])\s+(.*)$').firstMatch(l);
      if (m == null) {
        // Cada línea, un párrafo: la firma de una carta son varias.
        r.add(Parrafo.rico(TipoParrafo.texto, Rico.marcado(l)));
        continue;
      }
      final marca = m[1]!;
      final tipo = switch (marca) {
        '#' => r.any((p) => p.tipo == TipoParrafo.titulo)
            ? TipoParrafo.apartado
            : TipoParrafo.titulo,
        '##' => TipoParrafo.apartado,
        '###' => TipoParrafo.subapartado,
        '>' => TipoParrafo.cita,
        _ when marca.startsWith('#') => TipoParrafo.menor,
        _ when RegExp(r'^\d').hasMatch(marca) => TipoParrafo.numero,
        _ => TipoParrafo.punto,
      };
      final sangra = cruda.replaceAll('\t', '    ').length -
          cruda.replaceAll('\t', '    ').trimLeft().length;
      r.add(Parrafo.rico(
          tipo,
          // Un encabezado ya va en negrita.
          tipo.nivel == null
              ? Rico.marcado(m[2]!)
              : Rico.de(Rico.marcado(m[2]!).texto),
          nivel: tipo.esLista ? math.min(3, (sangra + 1) ~/ 3) : 0));
    }
    cierra();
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
  String get guion => _escribe(true);

  /// [objetos]: con las señas de las imágenes y los gráficos, para el modelo.
  String _escribe(bool objetos) {
    final b = StringBuffer();
    TipoParrafo? antes;
    final nums = Maqueta.numeros(parrafos);
    for (final (i, p) in parrafos.indexed) {
      final String t;
      switch (p.tipo) {
        case TipoParrafo.tabla:
          t = tablaMarkdown([
            for (final f in p.tabla!.filas)
              [
                for (final c in f) ...[
                  c.rico.marcado.replaceAll('\n', ' '),
                  for (var k = 1; k < c.columnas; k++) ''
                ]
              ]
          ]);
        case TipoParrafo.imagen || TipoParrafo.grafico:
          t = objetos
              ? '![${p.tipo == TipoParrafo.imagen ? 'imagen' : 'gráfico'} $i]'
              : '';
        case TipoParrafo.indice:
          t = objetos ? '![índice]' : '';
        case TipoParrafo.salto:
          t = objetos ? '![salto]' : '';
        default:
          final texto = p.tipo.nivel != null ? p.texto : p.rico.marcado;
          t = p.rico.esVacio
              ? ''
              : '${'   ' * (p.tipo.esLista ? p.nivel : 0)}${nums[i] > 0 ? '${nums[i]}. ' : p.tipo.marca}${texto.replaceAll('\n', ' ')}';
      }
      if (t.isEmpty) continue;
      if (antes != null) {
        b.write(
            p.tipo.esLista && antes.esLista && (p.tipo == antes || p.nivel > 0)
                ? '\n'
                : '\n\n');
      }
      b.write(t);
      antes = p.tipo;
    }
    return '$b';
  }

  /// Lo que el modelo no ha cambiado conserva su formato; las imágenes vuelven a su sitio.
  @override
  Obra tras(Obra nueva) {
    if (nueva is! Documento) return nueva;
    String clave(Parrafo p) => p.tabla != null
        ? 'tabla ${p.tabla!.filas.map((f) => f.map((c) => c.rico.texto.trim()).join('|')).join('\n')}'
        : '${p.tipo.esLista} ${p.texto.trim()}';
    final libres = <String, List<int>>{};
    for (final (i, p) in parrafos.indexed) {
      if (p.tipo.conTexto || p.tabla != null) (libres[clave(p)] ??= []).add(i);
    }
    final usados = <int, Parrafo>{}, out = <Parrafo>[];
    final modelos = <TipoParrafo, Parrafo>{};
    for (final p in parrafos) {
      if (p.tipo.conTexto && !p.rico.esVacio) {
        modelos.putIfAbsent(p.tipo, () => p);
      }
    }
    final tablas = [
      for (final p in parrafos)
        if (p.tabla != null) p
    ];
    for (final p in nueva.parrafos) {
      if (_objeto.firstMatch(p.texto)?[2] case final n? when n.isNotEmpty) {
        final i = int.parse(n);
        if (i < parrafos.length &&
            !parrafos[i].tipo.conTexto &&
            !usados.containsKey(i)) {
          out.add(usados[i] = parrafos[i]);
        }
        continue;
      }
      final i = libres[clave(p)]?.firstOrNull;
      if (i != null) {
        libres[clave(p)]!.removeAt(0);
        out.add(usados[i] = parrafos[i]
            .con(tipo: p.tipo, nivel: math.max(p.nivel, parrafos[i].nivel)));
        continue;
      }
      if (p.tabla case final t?) {
        final v = tablas
            .where((x) => x.tabla!.columnas == t.columnas)
            .firstOrNull
            ?.tabla;
        out.add(v == null
            ? p
            : Parrafo.tabla(
                t.con(anchos: v.anchos, borde: v.borde, cabecera: v.cabecera)));
        continue;
      }
      // Uno nuevo se ve como los demás de su tipo.
      final m = modelos[p.tipo];
      if (m == null) {
        out.add(p);
        continue;
      }
      final le = m.rico.tramos.first.letra;
      final igual = m.rico.tramos.every((t) =>
          t.letra.familia == le.familia &&
          t.letra.cuerpo == le.cuerpo &&
          t.letra.color == le.color);
      out.add(m.con(
          rico: igual
              ? p.rico.formatea(
                  0,
                  p.rico.largo,
                  (l) => l.con(
                      familia: le.familia, cuerpo: le.cuerpo, color: le.color))
              : p.rico,
          nivel: p.nivel));
    }
    // Las que el modelo se ha dejado, igual de lejos de lo último que sigue.
    for (final (i, p) in parrafos.indexed) {
      if (p.imagen == null && p.grafico == null || usados.containsKey(i)) {
        continue;
      }
      var j = i - 1;
      while (j >= 0 && !usados.containsKey(j)) {
        j--;
      }
      final en =
          j < 0 ? i : out.indexWhere((x) => identical(x, usados[j])) + i - j;
      out.insert(math.min(en, out.length), usados[i] = p);
    }
    return Documento(out,
        pagina: pagina, formas: formas, nombre: _nombre, avisos: nueva.avisos);
  }

  ({int palabras, int letras, int parrafos}) get cuenta {
    var palabras = 0, letras = 0, n = 0;
    void suma(String t) {
      if (t.trim().isEmpty) return;
      n++;
      letras += t.runes.length;
      palabras += RegExp(r"[\p{L}\p{N}][\p{L}\p{N}'’.,-]*", unicode: true)
          .allMatches(t)
          .length;
    }

    for (final p in parrafos) {
      if (p.tabla case final t?) {
        for (final f in t.filas) {
          for (final c in f) {
            suma(c.rico.texto);
          }
        }
      } else {
        suma(p.texto);
      }
    }
    return (palabras: palabras, letras: letras, parrafos: n);
  }

  Maqueta maqueta(Lienzo l, {double? tira}) => Maqueta(l, parrafos,
      formas: formas, pagina: pagina, tira: tira, titulo: titulo);

  @override
  List<Formato> get formatos => [
        (extension: 'docx', boton: 'Guardar', bytes: docx),
        (extension: 'pdf', boton: 'Guardar en PDF', bytes: pdf),
        (
          extension: 'md',
          boton: 'Guardar Markdown',
          bytes: () => utf8.encode('${_escribe(false)}\n')
        ),
        (
          extension: 'txt',
          boton: 'Guardar solo el texto',
          bytes: () => utf8.encode(texto)
        ),
      ];

  String get texto => [
        for (final p in parrafos)
          if (p.tabla case final t?)
            t.filas.map((f) => f.map((c) => c.rico.texto).join('\t')).join('\n')
          else
            p.texto
      ].join('\n');

  Uint8List docx() => guardaDocx(this);
  static Documento abrir(Uint8List bytes, String nombre) =>
      abreDocx(bytes, nombre);

  /// De un archivo de texto o Markdown.
  static Documento deTexto(Uint8List bytes, String nombre) {
    var s = utf8.decode(bytes, allowMalformed: true);
    if (s.contains('\uFFFD')) s = latin1.decode(bytes);
    s = s.replaceFirst('\uFEFF', '');
    final d = leer(s) ?? Documento.vacio();
    return Documento(d.parrafos, nombre: nombre);
  }

  Future<Uint8List> pdf() => hacePdfCon((l) {
        final m = maqueta(l);
        return [
          for (var i = 0; i < m.paginas; i++)
            (
              ancho: pagina.ancho,
              alto: pagina.alto,
              pinta: (Lienzo l) => m.dibuja(l, i)
            )
        ];
      }, titulo: titulo, imagenes: [
        for (final p in parrafos)
          if (p.imagen case final i?) i.bytes
      ]);
}
