// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/parrafo.dart
//
// De qué está hecho un documento: párrafos con formato, tablas, imágenes y gráficos.
// Todo inmutable, en puntos (72 por pulgada).

import 'dart:typed_data';

import 'estilo.dart';
import 'grafico.dart';
import 'obra.dart';

const _no = Object();

enum TipoParrafo {
  titulo('Título', '# ', 'Title'),
  apartado('Apartado', '## ', 'Heading1'),
  subapartado('Subapartado', '### ', 'Heading2'),
  menor('Apartado menor', '#### ', 'Heading3'),
  subtitulo('Subtítulo', '', 'Subtitle'),
  texto('Texto', '', 'Normal'),
  cita('Cita', '> ', 'Quote'),
  punto('Lista', '- ', 'ListBullet'),
  numero('Lista numerada', '1. ', 'ListNumber'),
  tabla('Tabla', '', ''),
  imagen('Imagen', '', ''),
  grafico('Gráfico', '', ''),
  salto('Salto de página', '', ''),
  indice('Índice', '', '');

  const TipoParrafo(this.nombre, this.marca, this.estilo);
  final String nombre, marca, estilo;

  bool get esLista => this == punto || this == numero;

  /// Los que tienen texto que se escribe.
  bool get conTexto => index <= numero.index;

  /// 0 el título, 1 un apartado…; `null` si no es un encabezado.
  int? get nivel => index <= menor.index ? index : null;
}

/// Cómo se ve un tipo de párrafo mientras no diga otra cosa.
class Forma {
  final Letra letra;
  final double antes, despues, interlinea;
  final Alinea alinea;
  const Forma(this.letra,
      {this.antes = 0,
      this.despues = 8,
      this.interlinea = 1.15,
      this.alinea = Alinea.izquierda});
}

const _negra = Letra(negrita: true, cuerpo: 16);
const formasNormales = <TipoParrafo, Forma>{
  TipoParrafo.titulo:
      Forma(Letra(negrita: true, cuerpo: 26), despues: 12, interlinea: 1),
  TipoParrafo.subtitulo: Forma(Letra(cuerpo: 14, color: 0x666666), despues: 12),
  TipoParrafo.apartado: Forma(_negra, antes: 16, despues: 6),
  TipoParrafo.subapartado:
      Forma(Letra(negrita: true, cuerpo: 13), antes: 10, despues: 6),
  TipoParrafo.menor:
      Forma(Letra(negrita: true, cuerpo: 11.5), antes: 8, despues: 4),
  TipoParrafo.texto: Forma(Letra(cuerpo: 11)),
  TipoParrafo.cita: Forma(Letra(cuerpo: 11, cursiva: true, color: 0x555555)),
  TipoParrafo.punto: Forma(Letra(cuerpo: 11), despues: 3),
  TipoParrafo.numero: Forma(Letra(cuerpo: 11), despues: 3),
};

/// Los aspectos que se ofrecen para todo el documento.
final aspectos = <String, Map<TipoParrafo, Forma>>{
  'Sencillo': formasNormales,
  'Formal': _aspecto(
      familia: 'Times New Roman', cuerpo: 12, centrado: true, justo: true),
  'Limpio': _aspecto(familia: 'Arial', cuerpo: 10.5),
  'Azul': _aspecto(color: 0x1565C0),
  'Verde': _aspecto(color: 0x1B5E20),
  'Granate': _aspecto(familia: 'Times New Roman', cuerpo: 12, color: 0x7F1D1D),
};

Map<TipoParrafo, Forma> _aspecto(
        {String? familia,
        double cuerpo = 11,
        int? color,
        bool centrado = false,
        bool justo = false}) =>
    {
      for (final e in formasNormales.entries)
        e.key: Forma(
            e.value.letra.con(
                familia: familia,
                cuerpo:
                    e.value.letra.cuerpo == 11 ? cuerpo : e.value.letra.cuerpo,
                color: e.key.nivel != null ? color : e.value.letra.color),
            antes: e.value.antes,
            despues: e.value.despues,
            interlinea: e.value.interlinea,
            alinea: centrado &&
                    (e.key == TipoParrafo.titulo ||
                        e.key == TipoParrafo.subtitulo)
                ? Alinea.centro
                : justo && e.key == TipoParrafo.texto
                    ? Alinea.justificado
                    : Alinea.izquierda)
    };

class CeldaTexto {
  final Rico rico;
  final Alinea? alinea;
  final int? fondo;

  /// Cuántas columnas ocupa.
  final int columnas;
  const CeldaTexto(this.rico, {this.alinea, this.fondo, this.columnas = 1});
  static const vacia = CeldaTexto(Rico.vacio);

  CeldaTexto con(
          {Rico? rico,
          Object? alinea = _no,
          Object? fondo = _no,
          int? columnas}) =>
      CeldaTexto(rico ?? this.rico,
          alinea: identical(alinea, _no) ? this.alinea : alinea as Alinea?,
          fondo: identical(fondo, _no) ? this.fondo : fondo as int?,
          columnas: columnas ?? this.columnas);
}

class Tabla {
  final List<List<CeldaTexto>> filas;

  /// Cuánto del ancho ocupa cada columna; suman 1.
  final List<double> anchos;
  final bool cabecera;

  /// Color de las líneas, o `null` si no lleva.
  final int? borde;
  const Tabla._(this.filas, this.anchos, this.cabecera, this.borde);

  factory Tabla(List<List<CeldaTexto>> filas,
      {List<double>? anchos, bool cabecera = true, int? borde = 0x999999}) {
    int ocupa(List<CeldaTexto> f) => f.fold(0, (n, c) => n + c.columnas);
    final n = filas.fold(1, (m, f) => ocupa(f) > m ? ocupa(f) : m);
    final iguales = [
      for (final f in filas)
        ocupa(f) == n
            ? f
            : [...f, for (var i = ocupa(f); i < n; i++) CeldaTexto.vacia]
    ];
    final a = anchos == null || anchos.length != n || anchos.any((x) => x <= 0)
        ? List.filled(n, 1 / n)
        : anchos;
    final s = a.fold(0.0, (x, y) => x + y);
    return Tabla._(iguales, [for (final x in a) x / s], cabecera, borde);
  }

  factory Tabla.de(List<List<String>> t, {bool marcas = false}) => Tabla([
        for (final f in t)
          [for (final c in f) CeldaTexto(marcas ? Rico.marcado(c) : Rico.de(c))]
      ]);
  factory Tabla.nueva(int filas, int columnas) => Tabla([
        for (var f = 0; f < filas; f++)
          [for (var c = 0; c < columnas; c++) CeldaTexto.vacia]
      ]);

  int get columnas => anchos.length;

  /// En qué columna empieza la celda [c] de la fila [f].
  int columnaDe(int f, int c) =>
      filas[f].take(c).fold(0, (n, x) => n + x.columnas);

  Tabla con(
          {List<List<CeldaTexto>>? filas,
          List<double>? anchos,
          bool? cabecera,
          Object? borde = _no}) =>
      Tabla(filas ?? this.filas,
          anchos: anchos ?? this.anchos,
          cabecera: cabecera ?? this.cabecera,
          borde: identical(borde, _no) ? this.borde : borde as int?);

  Tabla conCelda(int f, int c, CeldaTexto x) => con(filas: [
        for (final (i, r) in filas.indexed) i == f ? ([...r]..[c] = x) : r
      ]);

  Tabla ponFila(int en) => con(
      filas: [...filas]..insert(en, List.filled(columnas, CeldaTexto.vacia)));
  Tabla quitaFila(int f) => con(filas: [...filas]..removeAt(f));

  /// Una columna nueva delante de la [en]. Una celda unida que la cruza se ensancha.
  Tabla ponColumna(int en) {
    final n = columnas;
    return con(filas: [
      for (final r in filas)
        () {
          final out = <CeldaTexto>[];
          var k = 0, puesta = false;
          for (final c in r) {
            if (!puesta && k == en) {
              out.add(CeldaTexto.vacia);
              puesta = true;
            }
            final cruza = !puesta && en > k && en < k + c.columnas;
            out.add(cruza ? c.con(columnas: c.columnas + 1) : c);
            puesta = puesta || cruza;
            k += c.columnas;
          }
          if (!puesta) out.add(CeldaTexto.vacia);
          return out;
        }()
    ], anchos: [
      for (final (i, a) in anchos.indexed) ...[if (i == en) 1 / n, a],
      if (en >= n) 1 / n
    ]);
  }

  Tabla quitaColumna(int en) => con(filas: [
        for (final r in filas)
          () {
            final out = <CeldaTexto>[];
            var k = 0;
            for (final c in r) {
              final dentro = en >= k && en < k + c.columnas;
              k += c.columnas;
              if (!dentro) {
                out.add(c);
              } else if (c.columnas > 1) {
                out.add(c.con(columnas: c.columnas - 1));
              }
            }
            return out;
          }()
      ], anchos: [...anchos]..removeAt(en));

  /// La une con la de su derecha.
  Tabla une(int f, int c) {
    final r = filas[f];
    if (c + 1 >= r.length) return this;
    final a = r[c], b = r[c + 1];
    return con(filas: [
      for (final (i, x) in filas.indexed)
        i != f
            ? x
            : [
                ...x.take(c),
                a.con(
                    rico: a.rico.esVacio
                        ? b.rico
                        : b.rico.esVacio
                            ? a.rico
                            : a.rico + Rico.de(' ') + b.rico,
                    columnas: a.columnas + b.columnas),
                ...x.skip(c + 2)
              ]
    ]);
  }

  Tabla separa(int f, int c) => con(filas: [
        for (final (i, x) in filas.indexed)
          i != f
              ? x
              : [
                  ...x.take(c),
                  x[c].con(columnas: 1),
                  for (var k = 1; k < x[c].columnas; k++) CeldaTexto.vacia,
                  ...x.skip(c + 1)
                ]
      ]);
}

class Imagen {
  final Uint8List bytes;

  /// Alto entre ancho.
  final double proporcion;

  /// Qué se ve, para quien no la ve.
  final String descripcion;
  const Imagen(this.bytes, this.proporcion, [this.descripcion = '']);

  /// `null` si no es una imagen que se pueda usar.
  static Imagen? de(Uint8List b, [String descripcion = '']) {
    final m = Ooxml.medidas(b);
    return m == null || m.$1 <= 0 || m.$2 <= 0
        ? null
        : Imagen(b, m.$2 / m.$1, descripcion);
  }
}

class Parrafo {
  final TipoParrafo tipo;
  final Rico rico;
  final Alinea? alinea;
  final double? interlinea, antes, despues;

  /// Sangría, o el nivel dentro de una lista.
  final int nivel;
  final int? fondo;
  final Tabla? tabla;
  final Imagen? imagen;
  final Grafico? grafico;

  /// De una imagen o un gráfico: cuánto del ancho de la página ocupa.
  final double ancho;

  const Parrafo.rico(this.tipo, this.rico,
      {this.alinea,
      this.interlinea,
      this.antes,
      this.despues,
      this.nivel = 0,
      this.fondo,
      this.tabla,
      this.imagen,
      this.grafico,
      this.ancho = 1});

  Parrafo(TipoParrafo tipo, String texto) : this.rico(tipo, Rico.de(texto));
  const Parrafo.vacio([TipoParrafo tipo = TipoParrafo.texto])
      : this.rico(tipo, Rico.vacio);
  const Parrafo.tabla(Tabla t)
      : this.rico(TipoParrafo.tabla, Rico.vacio, tabla: t);
  const Parrafo.imagen(Imagen i, {double ancho = 1, Alinea? alinea})
      : this.rico(TipoParrafo.imagen, Rico.vacio,
            imagen: i, ancho: ancho, alinea: alinea);
  const Parrafo.grafico(Grafico g, {double ancho = 1})
      : this.rico(TipoParrafo.grafico, Rico.vacio, grafico: g, ancho: ancho);

  String get texto => rico.texto;

  Parrafo con(
          {TipoParrafo? tipo,
          Rico? rico,
          Object? alinea = _no,
          Object? interlinea = _no,
          Object? antes = _no,
          Object? despues = _no,
          int? nivel,
          Object? fondo = _no,
          Tabla? tabla,
          Imagen? imagen,
          Grafico? grafico,
          double? ancho}) =>
      Parrafo.rico(tipo ?? this.tipo, rico ?? this.rico,
          alinea: identical(alinea, _no) ? this.alinea : alinea as Alinea?,
          interlinea: identical(interlinea, _no)
              ? this.interlinea
              : interlinea as double?,
          antes: identical(antes, _no) ? this.antes : antes as double?,
          despues: identical(despues, _no) ? this.despues : despues as double?,
          nivel: (nivel ?? this.nivel).clamp(0, 8),
          fondo: identical(fondo, _no) ? this.fondo : fondo as int?,
          tabla: tabla ?? this.tabla,
          imagen: imagen ?? this.imagen,
          grafico: grafico ?? this.grafico,
          ancho: ancho ?? this.ancho);
}

/// La hoja de papel, en puntos.
class Pagina {
  final double ancho, alto, arriba, derecha, abajo, izquierda;

  /// Lo que se repite en todas: `{página}` y `{páginas}` se cambian por su número.
  final String cabecera, pie;
  final Alinea alineaCabecera, alineaPie;
  const Pagina(
      {this.ancho = 595.3,
      this.alto = 841.9,
      this.arriba = 70.9,
      this.derecha = 70.9,
      this.abajo = 70.9,
      this.izquierda = 70.9,
      this.cabecera = '',
      this.pie = '',
      this.alineaCabecera = Alinea.izquierda,
      this.alineaPie = Alinea.centro});

  static const tamanos = <String, (double, double)>{
    'A4': (595.3, 841.9),
    'Carta': (612, 792),
    'Oficio': (612, 1008),
    'A5': (419.5, 595.3),
    'A3': (841.9, 1190.6),
  };
  static const margenes = <String, double>{
    'Normales': 70.9, 'Estrechos': 36, 'Anchos': 99.2 //
  };

  bool get tumbada => ancho > alto;
  double get util => ancho - izquierda - derecha;

  Pagina con(
          {double? ancho,
          double? alto,
          double? margen,
          String? cabecera,
          String? pie,
          Alinea? alineaCabecera,
          Alinea? alineaPie}) =>
      Pagina(
          ancho: ancho ?? this.ancho,
          alto: alto ?? this.alto,
          arriba: margen ?? arriba,
          derecha: margen ?? derecha,
          abajo: margen ?? abajo,
          izquierda: margen ?? izquierda,
          cabecera: cabecera ?? this.cabecera,
          pie: pie ?? this.pie,
          alineaCabecera: alineaCabecera ?? this.alineaCabecera,
          alineaPie: alineaPie ?? this.alineaPie);
}
