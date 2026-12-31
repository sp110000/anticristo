// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/hoja.dart
//
// Una hoja de un libro. Cada celda guarda lo que se escribió; lo que se ve se
// calcula aquí. El modelo no escribe referencias (se equivoca de celda): nombra
// las columnas y las fórmulas se ponen en este archivo.
//
//   título: Gastos de enero
//   columnas: Concepto | Precio | Cantidad | Importe = Precio * Cantidad
//   fila: Luz | 40 € | 2
//   total: Importe suma

import 'dart:math' as math;

import '../code/gramatica_code.dart';
import 'estilo.dart';
import 'formato_numero.dart';
import 'formula.dart';
import 'funciones.dart';
import 'grafico.dart';
import 'libro.dart';
import 'rejilla.dart';

export 'rejilla.dart';

/// Cómo se ve una celda. Los bordes son una suma: 1 arriba, 2 derecha, 4 abajo, 8 izquierda.
class FormatoCelda {
  final Letra letra;
  final int? fondo;
  final Alinea? alinea;

  /// -1 arriba, 0 en medio, 1 abajo.
  final int vertical;
  final bool ajusta;
  final String numero;
  final int bordes, grosor;
  final int? colorBorde;
  const FormatoCelda(
      {this.letra = const Letra(),
      this.fondo,
      this.alinea,
      this.vertical = 1,
      this.ajusta = false,
      this.numero = '',
      this.bordes = 0,
      this.grosor = 1,
      this.colorBorde});
  static const liso = FormatoCelda();
  static const cabecera =
      FormatoCelda(letra: Letra(negrita: true), fondo: 0xE8E8E8);

  static const _no = Object();
  FormatoCelda con(
          {Letra? letra,
          Object? fondo = _no,
          Object? alinea = _no,
          int? vertical,
          bool? ajusta,
          String? numero,
          int? bordes,
          int? grosor,
          Object? colorBorde = _no}) =>
      FormatoCelda(
          letra: letra ?? this.letra,
          fondo: identical(fondo, _no) ? this.fondo : fondo as int?,
          alinea: identical(alinea, _no) ? this.alinea : alinea as Alinea?,
          vertical: vertical ?? this.vertical,
          ajusta: ajusta ?? this.ajusta,
          numero: numero ?? this.numero,
          bordes: bordes ?? this.bordes,
          grosor: grosor ?? this.grosor,
          colorBorde: identical(colorBorde, _no)
              ? this.colorBorde
              : colorBorde as int?);

  List<Object?> get _todo => [
        letra, fondo, alinea, vertical, ajusta, numero, bordes, grosor, //
        colorBorde
      ];
  @override
  bool operator ==(Object other) {
    if (other is! FormatoCelda) return false;
    final a = _todo, b = other._todo;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_todo);
}

/// Un gráfico sobre la hoja: de qué celdas sale y dónde está, en puntos.
class GraficoHoja {
  final Zona datos;
  final Grafico estilo;

  /// La primera fila son los nombres de las series; la primera columna, las categorías.
  final bool cabecera, categorias;

  /// Las series van en filas, no en columnas.
  final bool enFilas;
  final double x, y, ancho, alto;
  const GraficoHoja(this.datos, this.estilo,
      {this.cabecera = true,
      this.categorias = true,
      this.enFilas = false,
      this.x = 40,
      this.y = 40,
      this.ancho = 420,
      this.alto = 260});
  GraficoHoja con(
          {Zona? datos,
          Grafico? estilo,
          bool? cabecera,
          bool? categorias,
          bool? enFilas,
          double? x,
          double? y,
          double? ancho,
          double? alto}) =>
      GraficoHoja(datos ?? this.datos, estilo ?? this.estilo,
          cabecera: cabecera ?? this.cabecera,
          categorias: categorias ?? this.categorias,
          enFilas: enFilas ?? this.enFilas,
          x: x ?? this.x,
          y: y ?? this.y,
          ancho: ancho ?? this.ancho,
          alto: alto ?? this.alto);
}

enum Regla {
  mayor('Mayor que', 'greaterThan'),
  menor('Menor que', 'lessThan'),
  igual('Igual a', 'equal'),
  distinto('Distinto de', 'notEqual'),
  entre('Entre', 'between'),
  contiene('Contiene el texto', 'containsText'),
  repetido('Repetido', 'duplicateValues'),
  escala('Escala de color', 'colorScale');

  const Regla(this.nombre, this.xml);
  final String nombre, xml;
}

/// Un color que depende del valor.
class Condicion {
  final Zona zona;
  final Regla regla;
  final String a, b;
  final int color;
  const Condicion(this.zona, this.regla, this.a, this.b, this.color);
}

/// Lo copiado: de qué hoja, qué zona y qué filas de ella (sin las que esconde un filtro).
/// La hoja no cambia, así que basta con recordarla.
class Recorte {
  final Hoja hoja;
  final Zona zona;
  final List<int>? _filas;
  final bool cortado;
  Recorte(this.hoja, this.zona, this._filas, {this.cortado = false});

  int get alto => _filas?.length ?? zona.alto;
  int get ancho => zona.ancho;
  int fila(int i) => _filas?[i] ?? zona.f1 + i;

  /// Las celdas escritas, contando desde la esquina.
  Iterable<(int, int, String)> get escritas sync* {
    final l = _filas;
    if (l == null) {
      for (final (f, c, t) in hoja.escritas(zona)) {
        yield (f - zona.f1, c - zona.c1, t);
      }
      return;
    }
    for (final (i, f) in l.indexed) {
      for (final (c, t) in hoja.celdas.fila(f).entre(zona.c1, zona.c2)) {
        yield (i, c - zona.c1, t);
      }
    }
  }

  /// Los formatos, por trozos, contando desde la esquina.
  Iterable<(Zona, FormatoCelda)> get formatos sync* {
    Zona en(Zona z, int f) =>
        Zona(z.f1 - f, z.c1 - zona.c1, z.f2 - f, z.c2 - zona.c1);
    final l = _filas;
    if (l == null) {
      for (final (z, v) in hoja.formatos.trozos(zona)) {
        yield (en(z, zona.f1), v);
      }
      return;
    }
    for (final (i, f) in l.indexed) {
      for (final (z, v) in hoja.formatos.trozos(Zona(f, zona.c1, f, zona.c2))) {
        yield (en(z, f - i), v);
      }
    }
  }

  /// Para pegarlo en otro programa.
  late final String texto = () {
    final u = hoja.enUso(zona);
    return [
      for (var i = 0; i < alto && fila(i) <= u.f2; i++)
        [for (var c = u.c1; c <= u.c2; c++) hoja.visto(fila(i), c)].join('\t')
    ].join('\n');
  }();
}

class Hoja implements Lector {
  final String titulo;

  /// Lo escrito. La hoja sigue más allá, hasta [maxFilasHoja] y [maxColumnasHoja].
  final Celdas celdas;
  final List<String> avisos;

  final Capa<FormatoCelda> formatos;

  /// Por celda, con su [clave].
  final Map<int, String> notas;

  /// Lo que se puede elegir en una celda.
  final Capa<List<String>?> listas;

  /// Lo que mide cada columna y cada fila, si se ha puesto a mano.
  final Tramos<double?> anchos, altos;
  final List<Zona> uniones;
  final int filasFijas, columnasFijas;

  /// Filas y columnas escondidas a mano.
  final Tramos<bool> filasOcultas, columnasOcultas;

  /// La fila de cabecera y lo que abarca. En [filtrados], lo que NO se enseña.
  final Zona? filtro;
  final Map<int, Set<String>> filtrados;
  final List<GraficoHoja> graficos;
  final List<Condicion> condiciones;
  final int? colorPestana;

  /// El libro al que pertenece, para las fórmulas que miran otra hoja.
  Libro? libro;

  Hoja._(this.titulo, this.celdas,
      {this.avisos = const [],
      Capa<FormatoCelda>? formatos,
      this.notas = const {},
      Capa<List<String>?>? listas,
      Tramos<double?>? anchos,
      Tramos<double?>? altos,
      this.uniones = const [],
      this.filasFijas = 0,
      this.columnasFijas = 0,
      Tramos<bool>? filasOcultas,
      Tramos<bool>? columnasOcultas,
      this.filtro,
      this.filtrados = const {},
      this.graficos = const [],
      this.condiciones = const [],
      this.colorPestana})
      : formatos = formatos ?? _sinFormato,
        listas = listas ?? _sinListas,
        anchos = anchos ?? _sinAnchos,
        altos = altos ?? _sinAltos,
        filasOcultas = filasOcultas ?? _filasTodas,
        columnasOcultas = columnasOcultas ?? _columnasTodas;

  static final _sinFormato = Capa<FormatoCelda>(FormatoCelda.liso);
  static final _sinListas = Capa<List<String>?>(null);
  static final _sinAnchos = Tramos<double?>.todo(maxColumnasHoja, null);
  static final _sinAltos = Tramos<double?>.todo(maxFilasHoja, null);
  static final _filasTodas = Tramos.todo(maxFilasHoja, false);
  static final _columnasTodas = Tramos.todo(maxColumnasHoja, false);

  factory Hoja(String titulo, List<List<String>> filas,
          [List<String> avisos = const []]) =>
      Hoja.celdas(
          titulo,
          Celdas.de(filas.indexed.map(
              (e) => (e.$1, FilaCeldas([for (final t in e.$2) t.trim()])))),
          avisos: avisos);
  Hoja.celdas(String titulo, Celdas celdas, {List<String> avisos = const []})
      : this._(titulo, celdas, avisos: avisos);

  factory Hoja.vacia([String nombre = 'Hoja 1']) =>
      Hoja.celdas(nombre, Celdas());

  static const _nada = Object();
  Hoja con(
          {String? titulo,
          Celdas? celdas,
          List<String>? avisos,
          Capa<FormatoCelda>? formatos,
          Map<int, String>? notas,
          Capa<List<String>?>? listas,
          Tramos<double?>? anchos,
          Tramos<double?>? altos,
          List<Zona>? uniones,
          int? filasFijas,
          int? columnasFijas,
          Tramos<bool>? filasOcultas,
          Tramos<bool>? columnasOcultas,
          Object? filtro = _nada,
          Map<int, Set<String>>? filtrados,
          List<GraficoHoja>? graficos,
          List<Condicion>? condiciones,
          Object? colorPestana = _nada}) =>
      Hoja._(titulo ?? this.titulo, celdas ?? this.celdas,
          avisos: avisos ?? this.avisos,
          formatos: formatos ?? this.formatos,
          notas: notas ?? this.notas,
          listas: listas ?? this.listas,
          anchos: anchos ?? this.anchos,
          altos: altos ?? this.altos,
          uniones: uniones ?? this.uniones,
          filasFijas: filasFijas ?? this.filasFijas,
          columnasFijas: columnasFijas ?? this.columnasFijas,
          filasOcultas: filasOcultas ?? this.filasOcultas,
          columnasOcultas: columnasOcultas ?? this.columnasOcultas,
          filtro: identical(filtro, _nada) ? this.filtro : filtro as Zona?,
          filtrados: filtrados ?? this.filtrados,
          graficos: graficos ?? this.graficos,
          condiciones: condiciones ?? this.condiciones,
          colorPestana: identical(colorPestana, _nada)
              ? this.colorPestana
              : colorPestana as int?)
        ..libro = libro;

  /// Hasta dónde hay algo escrito.
  int get filas => celdas.filas;
  int get columnas => celdas.columnas;
  Zona? get usada => filas == 0 ? null : Zona(0, 0, filas - 1, columnas - 1);
  String texto(int f, int c) => celdas.en(f, c);
  Iterable<(int, int, String)> escritas(Zona z) => celdas.zona(z);
  static int clave(int f, int c) => claveCelda(f, c);

  /// De unas columnas o filas enteras, la parte con datos.
  Zona enUso(Zona z) => Zona(
      z.f1,
      z.c1,
      z.deColumnas ? math.max(z.f1, filas - 1) : z.f2,
      z.deFilas ? math.max(z.c1, columnas - 1) : z.c2);

  static const instrucciones = '''
Escribes hojas de cálculo. Usa el idioma de la petición. Responde solo con este formato, sin nada más:

título: <título>
columnas: <nombre> | <nombre> | <nombre> = <cuenta con los nombres de otras columnas>
fila: <valor> | <valor>
total: <nombre de columna> suma

En «columnas», pon primero las que se rellenan y al final las que se calculan. En cada fila escribe solo los valores de las que se rellenan. No calcules tú nada: una media, un total o una diferencia es siempre una columna con su cuenta.
Las cuentas usan + - * / y paréntesis. En total vale suma, promedio, máximo, mínimo o cuenta.
Usa los datos que te den. Si faltan, pon ejemplos razonables o deja el valor vacío.

Ejemplo:
título: Compra de la semana
columnas: Producto | Precio | Cantidad | Importe = Precio * Cantidad | Con IVA = Importe * 1.21
fila: Manzanas | 2.40 € | 3
fila: Pan | 1.10 € | 5
total: Importe suma
total: Con IVA suma''';

  static const gramatica = '''
root ::= pienso? "título: " texto "\\n" "columnas: " celda (sep celda){1,9} "\\n" fila{1,40} total{0,4}
fila ::= "fila: " valor (sep valor){0,9} "\\n"
total ::= "total: " texto "\\n"
sep ::= " "? "|" " "?
texto ::= [^ |\\n] [^|\\n]{0,80}
celda ::= [^ |\\n] [^|\\n]{0,80}
valor ::= [^|\\n]{0,80}
${GramaticaCode.pienso}
''';

  static const _totales = {
    'suma': ('SUM', 'Total'), 'promedio': ('AVERAGE', 'Promedio'),
    'maximo': ('MAX', 'Máximo'), //
    'minimo': ('MIN', 'Mínimo'), 'cuenta': ('COUNTA', 'Cuenta'),
  };

  static String _llano(String s) {
    const de = 'áéíóúü', a = 'aeiouu';
    var r = s.toLowerCase();
    for (var i = 0; i < de.length; i++) {
      r = r.replaceAll(de[i], a[i]);
    }
    return r.trim();
  }

  /// Lee el guion, también a medias. `null` si todavía no hay columnas.
  static Hoja? leer(String guion) {
    var titulo = '';
    List<String>? cabecera;
    final cuentas = <int, String>{};
    final datos = <List<String>>[];
    final totales = <(int, String)>[];
    final avisos = <String>[];
    for (final cruda in guion.split('\n')) {
      final l = cruda.replaceAll('**', '').trim();
      final m = RegExp(
              r'^[-#*\s]*(t[ií]tulo|columnas|fila|total)(?:\s+\d+)?\s*:\s*(.*)$',
              caseSensitive: false)
          .firstMatch(l);
      if (m == null) continue;
      final resto = m[2]!;
      switch (_llano(m[1]!)) {
        case 'titulo':
          if (titulo.isEmpty) titulo = resto.trim();
        case 'columnas' when cabecera == null:
          final nombres = <String>[];
          for (final c in resto.split('|')) {
            final i = c.indexOf('=');
            if (i > 0) cuentas[nombres.length] = c.substring(i + 1).trim();
            nombres.add((i > 0 ? c.substring(0, i) : c).trim());
          }
          cabecera = nombres;
        case 'fila' when cabecera != null:
          final cab = cabecera;
          final v = resto.split('|').map((c) => c.trim()).toList();
          final aMano = [
            for (var c = 0; c < cab.length; c++)
              if (!cuentas.containsKey(c)) c
          ];
          final fila = List.filled(cab.length, '');
          // Con todas las celdas, también las calculadas, cada una va en su sitio.
          final donde = v.length > aMano.length
              ? [for (var c = 0; c < cab.length; c++) c]
              : aMano;
          for (var i = 0; i < v.length && i < donde.length; i++) {
            if (!cuentas.containsKey(donde[i])) fila[donde[i]] = v[i];
          }
          if (datos.length < maxFilasHoja - 10) datos.add(fila);
        case 'total' when cabecera != null:
          final t = _llano(resto);
          final f = _totales.keys
                  .where((k) => RegExp('\\b$k').hasMatch(t))
                  .firstOrNull ??
              'suma';
          final c = _masLarga(cabecera, t);
          if (c != null && !totales.contains((c, f))) totales.add((c, f));
      }
    }
    if (cabecera == null || cabecera.every((c) => c.isEmpty)) return null;
    final cab = cabecera;
    final r = [cab, ...datos];
    // Los nombres largos primero: «Precio total» antes que «Precio».
    final nombres = [for (var i = 0; i < cab.length; i++) i]
      ..sort((a, b) => cab[b].length.compareTo(cab[a].length));
    for (final e in cuentas.entries) {
      Nodo? en(int fila) {
        final llana = _llano(e.value);
        final b = StringBuffer();
        for (var i = 0; i < llana.length;) {
          final c = nombres
              .where((c) =>
                  c != e.key &&
                  cab[c].isNotEmpty &&
                  llana.startsWith(_llano(cab[c]), i) &&
                  (i == 0 || !RegExp(r'[a-z0-9ñ]').hasMatch(llana[i - 1])) &&
                  !RegExp(r'^[a-z0-9ñ]')
                      .hasMatch(llana.substring(i + _llano(cab[c]).length)))
              .firstOrNull;
          if (c == null) {
            b.write(llana[i++]);
          } else {
            b.write('${letraColumna(c)}${fila + 1}');
            i += _llano(cab[c]).length;
          }
        }
        return Nodo.lee('$b');
      }

      if (en(1) == null) {
        avisos.add(
            'No se entiende la cuenta de «${cab[e.key]}» (${e.value}). Escríbela en su primera celda y cópiala hacia abajo.');
        continue;
      }
      for (var f = 1; f < r.length; f++) {
        r[f][e.key] = '=${en(f)!.escrita(ingles: false)}';
      }
    }
    // Un modelo que calcula de cabeza se equivoca, y en una tabla no se nota.
    for (var c = 0; c < cab.length; c++) {
      if (cuentas.containsKey(c) ||
          !RegExp(r'\b(total|subtotal|media|promedio|importe|diferencia|resto|saldo)\b')
              .hasMatch(_llano(cab[c]))) {
        continue;
      }
      if (datos.any((f) => leerNumero(f[c]) != null)) {
        avisos.add(
            '«${cab[c]}» trae números escritos, no una cuenta. Compruébalos o cámbialos por una fórmula.');
      }
    }
    if (datos.isNotEmpty) {
      for (final f in _totales.keys) {
        final cols = [
          for (final (c, g) in totales)
            if (g == f) c
        ];
        if (cols.isEmpty) continue;
        final fila = List.filled(cab.length, '');
        for (final c in cols) {
          fila[c] = '=${Funcion(_totales[f]!.$1, [
                Rango(Ref(1, c), Ref(datos.length, c))
              ]).escrita(ingles: false)}';
        }
        if (fila.first.isEmpty) fila[0] = _totales[f]!.$2;
        r.add(fila);
      }
    }
    final h = Hoja(titulo.isEmpty ? 'Hoja' : titulo, r, avisos);
    final ancho = h.columnas - 1;
    return h.con(
        filasFijas: 1,
        formatos: h.formatos.conTrozos([
          (Zona(0, 0, 0, ancho), FormatoCelda.cabecera),
          if (h.filas > datos.length + 1)
            (
              Zona(datos.length + 1, 0, h.filas - 1, ancho),
              const FormatoCelda(letra: Letra(negrita: true), bordes: 1)
            )
        ]));
  }

  static int? _masLarga(List<String> nombres, String en) {
    int? r;
    for (var i = 0; i < nombres.length; i++) {
      final n = _llano(nombres[i]);
      if (n.isNotEmpty &&
          en.startsWith(n) &&
          (r == null || n.length > nombres[r].length)) {
        r = i;
      }
    }
    return r;
  }

  /// El guion que da esta misma hoja: las columnas con la misma cuenta en todas las
  /// filas, por su nombre; lo demás, celda a celda.
  String get guion {
    final columnas = math.max(1, this.columnas);
    var ultima = math.max(0, filas - 1);
    // Las filas de totales, desde abajo.
    final totales = <String>[];
    while (ultima > 1) {
      final f = celdas.fila(ultima);
      final suyos = <String>[];
      var vale = true;
      for (var c = 0; c < columnas && vale; c++) {
        final n = nodo(ultima, c);
        if (n case Funcion(:final nombre, args: [Rango(:final a, :final b)])
            when a.columna == c &&
                b.columna == c &&
                a.fila == 1 &&
                b.fila < ultima &&
                b.fila >= ultima - _totales.length) {
          final k =
              _totales.entries.where((e) => e.value.$1 == nombre).firstOrNull;
          vale = k != null && texto(0, c).isNotEmpty;
          if (vale) suyos.add('total: ${texto(0, c)} ${k.key}');
        } else {
          vale = f[c].isEmpty ||
              (c == 0 && _totales.values.any((t) => t.$2 == f[c]));
        }
      }
      if (!vale || suyos.isEmpty) break;
      totales.insertAll(0, suyos);
      ultima--;
    }
    final cuentas = <int, String>{};
    for (var c = 0; c < columnas; c++) {
      String? comun;
      for (var f = 1; f <= ultima; f++) {
        final n = nodo(f, c);
        if (n == null ||
            n.dentro.any((x) =>
                x is Rango ||
                x is Ref &&
                    (x.fila != f ||
                        x.hoja != null ||
                        x.columna >= columnas ||
                        texto(0, x.columna).isEmpty))) {
          comun = null;
          break;
        }
        final t = n
            .cambia((x) => x is Ref ? _Nombre(texto(0, x.columna)) : x)
            .escrita(ingles: false);
        if (comun != null && comun != t) {
          comun = null;
          break;
        }
        comun = t;
      }
      if (comun != null) cuentas[c] = comun;
    }
    return [
      'título: $titulo',
      'columnas: ${[
        for (var c = 0; c < columnas; c++)
          cuentas.containsKey(c)
              ? '${texto(0, c)} = ${cuentas[c]}'
              : texto(0, c)
      ].join(' | ')}',
      for (var f = 1; f <= ultima; f++)
        'fila: ${[
          for (var c = 0; c < columnas; c++)
            if (!cuentas.containsKey(c)) texto(f, c)
        ].join(' | ')}',
      ...totales,
    ].join('\n');
  }

  // ─────────────────────────────── Cálculo ───────────────────────────────

  /// Lo que dan las fórmulas ya calculadas.
  final _valores = <int, Object?>{};
  final _enCurso = <int>{};
  static var _hondo = 0;

  /// La fórmula de una celda, o `null` si no lo es.
  Nodo? nodo(int f, int c) =>
      f < 0 || c < 0 ? null : _nodoDe(celdas.fila(f).leida(c));
  static Nodo? _nodoDe(Object? v) => v is Nodo ? v : null;

  @override
  Object? call(int f, int c, [String? otra]) => valor(f, c, otra);
  @override
  (int, int) hasta([String? otra]) {
    final h = otra == null ? this : libro?.porNombre(otra);
    return h == null ? (1, 1) : (h.filas, h.columnas);
  }

  @override
  Iterable<(int, int, Object?)> llenas(int f1, int c1, int f2, int c2,
      [String? otra]) {
    if (otra != null) {
      final h = libro?.porNombre(otra);
      return h == null ? [(f1, c1, ErrorHoja.ref)] : h.llenas(f1, c1, f2, c2);
    }
    return escritas(Zona(f1, c1, f2, c2))
        .map((x) => (x.$1, x.$2, valor(x.$1, x.$2)));
  }

  late final _conTexto = formatos.columnas.valores
      .any((x) => x.valores.any((v) => v.numero == '@'));

  /// Lo que vale: `null`, `double`, `String`, `bool` o [ErrorHoja].
  Object? valor(int f, int c, [String? otra]) {
    if (otra != null) {
      final h = libro?.porNombre(otra);
      return h == null ? ErrorHoja.ref : h.valor(f, c);
    }
    if (f < 0 || c < 0) return ErrorHoja.ref;
    final fila = celdas.fila(f);
    final v0 = fila.leida(c);
    if (v0 is! Nodo) {
      if (v0 is! ErrorHoja && v0 != null && _conTexto) {
        // Las celdas con formato de texto se quedan como están.
        if (formato(f, c).numero == '@') {
          final t = fila[c];
          return t.startsWith("'") ? t.substring(1) : t;
        }
      }
      return v0;
    }
    final n = v0;
    final ya = _valores[clave(f, c)];
    if (ya != null) return ya;
    final k = clave(f, c);
    // Una cadena larguísima de celdas agotaría la pila.
    if (_hondo > 900 || !_enCurso.add(k)) return ErrorHoja.ciclo;
    _hondo++;
    final antes = celdaEnCurso;
    celdaEnCurso = (f, c);
    Object? v;
    try {
      v = n.valor(this);
    } finally {
      celdaEnCurso = antes;
      _hondo--;
      _enCurso.remove(k);
    }
    return _valores[k] = v ?? 0.0;
  }

  /// € o %: el de la celda o el de la primera que usa su fórmula.
  String unidad(int f, int c, [int hondo = 0]) {
    if (f < 0 || c < 0 || hondo > 20) return '';
    final n = nodo(f, c);
    if (n == null) {
      final propia = leerNumero(texto(f, c))?.unidad ?? '';
      if (propia.isNotEmpty || texto(f, c).isEmpty) return propia;
      final codigo = formato(f, c).numero;
      return ['€', '£', r'$'].where(codigo.contains).firstOrNull ??
          (codigo.contains('%') ? '%' : '');
    }
    if (n.dentro.any((x) => x is Funcion && sinUnidad.contains(x.nombre))) {
      return '';
    }
    // Un cociente entre euros no son euros.
    if (n case Cuenta(op: '/', a: Ref a, b: Ref b)
        when a.hoja == b.hoja &&
            unidad(a.fila, a.columna, hondo + 1) ==
                unidad(b.fila, b.columna, hondo + 1)) {
      return '';
    }
    for (final x in _refs(n)) {
      final h = x.hoja == null ? this : libro?.porNombre(x.hoja!);
      final u = h?.unidad(x.fila, x.columna, hondo + 1) ?? '';
      if (u.isNotEmpty && u != '%') return u;
    }
    return '';
  }

  static Iterable<Ref> _refs(Nodo n) => n.dentro.expand(
      (x) => switch (x) { Ref r => [r], Rango r => [r.a], _ => const <Ref>[] });

  /// El formato de fecha u hora de una celda, o vacío: sumar días a una fecha da una fecha.
  String fechaDeCelda(int f, int c, [int hondo = 0]) {
    if (f < 0 || c < 0 || hondo > 20) return '';
    final propio = formato(f, c).numero;
    if (propio.isNotEmpty) return esFormatoFecha(propio) ? propio : '';
    final n = nodo(f, c);
    if (n == null) return leerFecha(texto(f, c))?.unidad ?? '';
    String de(Nodo n) => switch (n) {
          Ref r => (r.hoja == null ? this : libro?.porNombre(r.hoja!))
                  ?.fechaDeCelda(r.fila, r.columna, hondo + 1) ??
              '',
          Rango r => de(r.a),
          Entre e => de(e.n),
          Cuenta(:final op, :final a, :final b) when op == '+' || op == '-' =>
            () {
              final x = de(a), y = de(b);
              if (op == '-' && y.isNotEmpty) {
                // Entre dos horas hay horas; entre dos fechas, días.
                return x.startsWith(RegExp(r'\[?h')) ? '[h]:mm' : '';
              }
              return x.isEmpty ? y : x;
            }(),
          Funcion(:final nombre, :final args) => fechaDeFuncion[nombre] ??
              switch (nombre) {
                'MIN' ||
                'MAX' ||
                'LARGE' ||
                'SMALL' ||
                'INDEX' =>
                  de(args.first),
                'SUM' when de(args.first).startsWith(RegExp(r'\[?h')) =>
                  '[h]:mm',
                'IFERROR' => de(args.first),
                'IF' when args.length > 1 => de(args[1]),
                'XLOOKUP' when args.length > 2 => de(args[2]),
                _ => ''
              },
          _ => ''
        };
    return de(n);
  }

  FormatoCelda formato(int f, int c) => formatos.en(f, c);

  /// Lo que se ve en la celda.
  String visto(int f, int c) {
    final t = texto(f, c);
    if (t.isEmpty) return t;
    final codigo = formato(f, c).numero;
    final formula = t.startsWith('=');
    if (!formula && (codigo.isEmpty || codigo == '@')) {
      return t.startsWith("'") ? t.substring(1) : t;
    }
    final v = valor(f, c);
    if (v is! double) return textoDe(v);
    final usa = codigo.isEmpty || codigo == '@' ? fechaDeCelda(f, c) : codigo;
    return conFormato(v, usa) ??
        (formula ? escribirNumero(v, unidad: unidad(f, c)) : t);
  }

  /// Cómo se pinta, contando las condiciones.
  FormatoCelda pintado(int f, int c) {
    var r = formato(f, c);
    final v = valor(f, c);
    if (v is double && r.numero.isNotEmpty && enRojo(v, r.numero)) {
      r = r.con(letra: r.letra.con(color: 0xC62828));
    }
    for (final (i, k) in condiciones.indexed) {
      if (!k.zona.tiene(f, c)) continue;
      final color = _cumple(i, k, v);
      if (color != null) {
        r = r.con(fondo: color, letra: r.letra.con(color: tintaSobre(color)));
      }
    }
    return r;
  }

  final _resumen = <int, Object>{};
  int? _cumple(int i, Condicion k, Object? v) {
    if (v == null || v is ErrorHoja) return null;
    Object? lado(String s) => s.startsWith('=')
        ? Nodo.lee(s)?.valor(this)
        : leerNumero(s)?.valor ?? leerFecha(s)?.valor ?? s;
    switch (k.regla) {
      case Regla.escala:
        if (v is! double) return null;
        final (a, b) = _resumen.putIfAbsent(i, () {
          final n = [for (final (f, c, _) in escritas(k.zona)) valor(f, c)]
              .whereType<double>();
          return n.isEmpty
              ? (0.0, 0.0)
              : (n.reduce(math.min), n.reduce(math.max));
        }) as (double, double);
        return mezcla(0xFFFFFF, k.color, a == b ? .5 : (v - a) / (b - a));
      case Regla.repetido:
        final veces = _resumen.putIfAbsent(i, () {
          final m = <String, int>{};
          for (final (f, c, _) in escritas(k.zona)) {
            final t = textoDe(valor(f, c)).toLowerCase();
            if (t.isNotEmpty) m[t] = (m[t] ?? 0) + 1;
          }
          return m;
        }) as Map<String, int>;
        return (veces[textoDe(v).toLowerCase()] ?? 0) > 1 ? k.color : null;
      case Regla.contiene:
        return k.a.isNotEmpty &&
                textoDe(v).toLowerCase().contains(k.a.toLowerCase())
            ? k.color
            : null;
      case Regla.entre:
        final a = lado(k.a), b = lado(k.b);
        return v is double && a is double && b is double && v >= a && v <= b
            ? k.color
            : null;
      default:
        final a = lado(k.a);
        if (a == null || a == '') return null;
        // «Mayor que 5» no va con los textos.
        if (a is double != v is double) {
          return k.regla == Regla.distinto ? k.color : null;
        }
        final d = comparaValores(v, a);
        return switch (k.regla) {
          Regla.mayor => d > 0,
          Regla.menor => d < 0,
          Regla.igual => d == 0,
          _ => d != 0
        }
            ? k.color
            : null;
    }
  }

  /// Las filas que no se ven, contando el filtro.
  late final Tramos<bool> filasTapadas = () {
    final z = filtro;
    if (z == null || filtrados.values.every((v) => v.isEmpty)) {
      return filasOcultas;
    }
    final fin = math.min(z.f2, filas - 1);
    final m = {
      for (var f = z.f1 + 1; f <= fin; f++)
        if (_filtrada(f)) f: true
    };
    final r = filasOcultas.con(m);
    // Debajo de los datos todas están vacías: basta mirar una.
    return z.f2 > fin && _filtrada(math.max(fin, z.f1) + 1)
        ? r.pon(math.max(fin, z.f1) + 1, z.f2, true)
        : r;
  }();
  bool seVe(int f) => !filasTapadas[f];
  bool _filtrada(int f) {
    final z = filtro;
    if (z == null || f <= z.f1 || f > z.f2) return false;
    return filtrados.entries.any((e) => e.value.contains(visto(f, e.key)));
  }

  Zona? unionDe(int f, int c) =>
      uniones.where((z) => z.tiene(f, c)).firstOrNull;

  final _graficos = <GraficoHoja, Grafico>{};

  /// Los datos de un gráfico de esta hoja. Con más puntos de los que caben en una
  /// pantalla se quedan el mayor y el menor de cada trozo, salvo que se pida [entero].
  Grafico graficoDe(GraficoHoja g, {bool entero = false}) =>
      entero ? _grafico(g, true) : _graficos[g] ??= _grafico(g, false);
  Grafico _grafico(GraficoHoja g, bool entero) {
    final z = g.datos, t = g.enFilas;
    // (a, b): a recorre las categorías; b, las series.
    final a1 = t ? z.c1 : z.f1, b1 = t ? z.f1 : z.c1;
    final a2 = math.min(t ? z.c2 : z.f2, (t ? columnas : filas) - 1);
    final b2 = math.min(t ? z.f2 : z.c2, (t ? filas : columnas) - 1);
    (int, int) en(int a, int b) => t ? (b, a) : (a, b);
    String ve(int a, int b) {
      final (f, c) = en(a, b);
      return visto(f, c);
    }

    final a0 = a1 + (g.cabecera ? 1 : 0), b0 = b1 + (g.categorias ? 1 : 0);
    // Lo escondido o filtrado no cuenta.
    final fuera = t ? columnasOcultas : filasTapadas;
    var cuales = [
      for (var a = a0; a <= a2; a++)
        if (!fuera[a]) a
    ];
    if (!entero && cuales.length > 4000) {
      final paso = cuales.length / 1000;
      cuales = [
        for (var k = 0; k < 1000; k++)
          ...() {
            final trozo = cuales.sublist((k * paso).floor(),
                math.min(cuales.length, ((k + 1) * paso).floor()));
            final si = <int>{};
            for (var b = b0; b <= math.min(b2, b0 + 5); b++) {
              int? mn, mx;
              double x(int a) => valor(en(a, b).$1, en(a, b).$2) as double;
              for (final a in trozo) {
                if (valor(en(a, b).$1, en(a, b).$2) is! double) continue;
                if (mn == null || x(a) < x(mn)) mn = a;
                if (mx == null || x(a) > x(mx)) mx = a;
              }
              if (mn != null) si.addAll([mn, mx!]);
            }
            return si.toList()..sort();
          }()
      ];
    }
    return g.estilo.con(categorias: [
      for (final a in cuales) g.categorias ? ve(a, b1) : '${a - a0 + 1}'
    ], series: [
      for (var b = b0; b <= b2; b++)
        Serie(
            g.cabecera && ve(a1, b).isNotEmpty
                ? ve(a1, b)
                : 'Serie ${b - b0 + 1}',
            [
              for (final a in cuales)
                switch (valor(en(a, b).$1, en(a, b).$2)) {
                  double d => d,
                  _ => null
                }
            ],
            b - b0 < g.estilo.series.length
                ? g.estilo.series[b - b0].color
                : null)
    ]);
  }

  // ── Tamaños, en puntos de pantalla ──

  static const anchoNormal = 88.0, altoNormal = 28.0;

  double anchoDe(int c) => anchos[c] ?? _medidos[c] ?? anchoNormal;

  /// El ancho de cada columna con algo, por sus primeras filas y las últimas, donde
  /// van los totales.
  late final Map<int, double> _medidos = () {
    final n = <int, double>{};
    const c2 = maxColumnasHoja - 1;
    for (final (f, c, _) in escritas(const Zona(0, 0, 199, c2)).followedBy(
        escritas(Zona(math.max(200, filas - 50), 0, filas - 1, c2)))) {
      if (uniones.isNotEmpty && unionDe(f, c) != null) continue;
      final fo = formato(f, c);
      n[c] = math.max(
          n[c] ?? 0,
          visto(f, c).length *
              (fo.letra.cuerpo ?? 11) /
              11 *
              (fo.letra.esNegrita ? 1.08 : 1));
    }
    return n
        .map((c, x) => MapEntry(c, (x * 7.6 + 22).clamp(anchoNormal, 300.0)));
  }();

  /// Las columnas con letra grande o texto en varias líneas: solo ellas cambian el
  /// alto de sus filas.
  late final List<(int, int, Tramos<FormatoCelda>)> _altas = [
    for (final t in formatos.columnas.entre(0, columnas - 1))
      if (t.$3.valores.any((v) => v.ajusta || (v.letra.cuerpo ?? 11) > 12)) t
  ];

  /// Los altos que salen de lo escrito. Cada bloque de filas recuerda los suyos.
  late final Map<int, double> _calculados = () {
    if (_altas.isEmpty) return const <int, double>{};
    final ajusta = _altas.any((t) => t.$3.valores.any((v) => v.ajusta));
    final clave = <Object?>[
      for (final (a, b, t) in _altas) ...[
        a,
        t,
        if (ajusta)
          for (var c = a; c <= b; c++) anchoDe(c)
      ]
    ];
    bool igual(List<Object?>? o) =>
        o != null &&
        o.length == clave.length &&
        [for (var i = 0; i < o.length; i++) i].every((i) =>
            identical(o[i], clave[i]) || o[i] is num && o[i] == clave[i]);
    final r = <int, double>{};
    for (final (k, b) in celdas.bloques.indexed) {
      if (b == null) continue;
      if (!igual(b.claveAltos)) {
        final m = <int, double>{};
        for (var i = 0; i < b.filas.length; i++) {
          if (b.filas[i].esVacia) continue;
          final f = k * Celdas.porBloque + i, a = _altoDe(f, b.filas[i]);
          if (a != altoNormal) m[f] = a;
        }
        b.altos = m;
        // Lo que da una fórmula puede cambiar sin que cambie la fila.
        b.claveAltos = ajusta && b.tieneFormulas ? null : clave;
      }
      r.addAll(b.altos);
    }
    return r;
  }();

  double altoDe(int f) => altos[f] ?? _calculados[f] ?? altoNormal;
  double _altoDe(int f, FilaCeldas fila) {
    var r = altoNormal;
    for (final (a, b, t) in _altas) {
      final fo = t[f];
      if (!fo.ajusta && (fo.letra.cuerpo ?? 11) <= 12) continue;
      final cuerpo = fo.letra.cuerpo ?? 11;
      for (final (c, _) in fila.entre(a, b)) {
        var n = 1;
        if (fo.ajusta) {
          final caben = math.max(1, (anchoDe(c) - 12) / (cuerpo * .7));
          n = visto(f, c)
              .split('\n')
              .fold(0, (a, l) => a + math.max(1, (l.length / caben).ceil()));
        }
        r = math.max(r, cuerpo * 1.65 * n + 8);
      }
    }
    return math.min(r, 400);
  }

  /// Dónde cae cada columna y cada fila.
  late final Sitios sitiosColumnas = Sitios(Tramos.junta(
      Tramos.junta(Tramos.todo(maxColumnasHoja, anchoNormal).con(_medidos),
          anchos, (double a, double? b) => b ?? a),
      columnasOcultas,
      (double a, bool no) => no ? 0.0 : a));
  late final Sitios sitiosFilas = Sitios(Tramos.junta(
      Tramos.junta(Tramos.todo(maxFilasHoja, altoNormal).con(_calculados),
          altos, (double a, double? b) => b ?? a),
      filasTapadas,
      (double a, bool no) => no ? 0.0 : a));

  static final _soloCifras = RegExp(r'^-?\d+(,\d+)?$');

  /// El código con el que va un número al archivo, para que allí se vea igual.
  String codigoDeCelda(int f, int c) {
    final propio = formato(f, c).numero;
    if (propio.isNotEmpty) return propio;
    final llana = texto(f, c);
    if (!llana.startsWith('=') &&
        (valor(f, c) is! double || _soloCifras.hasMatch(llana))) {
      return '';
    }
    if (fechaDeCelda(f, c) case final x when x.isNotEmpty) return x;
    final u = unidad(f, c), t = texto(f, c);
    if (t.startsWith('=')) return u.isEmpty ? '' : '#,##0.00\\ "$u"';
    final n = leerNumero(t);
    if (n == null) return '';
    final d = RegExp(r',(\d+)\D*$').firstMatch(t)?[1]?.length ??
        RegExp(r'\.(\d{1,2}|\d{4,})\D*$').firstMatch(t)?[1]?.length ??
        0;
    final decimales = d == 0 ? '' : '.${'0' * d}';
    if (u == '%') return '0$decimales\\ %';
    if (u.isNotEmpty) return '#,##0${d == 0 ? '' : decimales}\\ "$u"';
    return RegExp(r'\d\.\d{3}(\D|$)').hasMatch(t) && n.valor.abs() >= 1000
        ? '#,##0$decimales'
        : '';
  }

  // ─────────────────────────────── Cambios ───────────────────────────────

  Hoja conTitulo(String t) => con(titulo: t);

  static String limpia(String texto) {
    final t = texto.trim();
    if (!t.startsWith('=')) return t;
    final n = Nodo.lee(t);
    return n == null ? t : '=${n.escrita(ingles: false)}';
  }

  /// Escribe en una celda, y agranda la hoja si hace falta. Las fórmulas quedan
  /// escritas siempre igual.
  Hoja escribe(int f, int c, String texto) =>
      escribeVarias({(f, c): limpia(texto)});

  Hoja escribeVarias(Map<(int, int), String> que) {
    final por = <int, Map<int, String>>{};
    que.forEach((k, t) => (por[k.$1] ??= {})[k.$2] = t);
    return conFilas(por);
  }

  /// Lo mismo, ya puesto por filas.
  Hoja conFilas(Map<int, Map<int, String>> que) =>
      que.isEmpty ? this : con(celdas: celdas.con(que));

  Hoja borra(Zona z) {
    final por = <int, Map<int, String>>{};
    for (final (f, c, _) in escritas(z)) {
      (por[f] ??= {})[c] = '';
    }
    return conFilas(por);
  }

  Hoja formatea(Zona z, FormatoCelda Function(FormatoCelda) cambia) =>
      con(formatos: formatos.cambia(z, cambia));

  /// Bordes de una zona: `todos`, `fuera`, `abajo`, `arriba` o `ninguno`.
  Hoja conBordes(Zona z, String cuales, {int grosor = 1, int? color}) {
    final todos = switch (cuales) { 'todos' => 15, 'ninguno' => 0, _ => null };
    var r = formatos.cambia(
        z, (a) => a.con(bordes: todos, grosor: grosor, colorBorde: color));
    void lado(int bit, Zona donde) =>
        r = r.cambia(donde, (a) => a.con(bordes: a.bordes | bit));
    final fuera = cuales == 'fuera';
    if (fuera || cuales == 'arriba') lado(1, Zona(z.f1, z.c1, z.f1, z.c2));
    if (fuera || cuales == 'abajo') lado(4, Zona(z.f2, z.c1, z.f2, z.c2));
    if (fuera) {
      lado(2, Zona(z.f1, z.c2, z.f2, z.c2));
      lado(8, Zona(z.f1, z.c1, z.f2, z.c1));
    }
    return con(formatos: r);
  }

  Hoja une(Zona z) {
    if (z.unica) return this;
    final otras = [
      for (final u in uniones)
        if (!u.toca(z)) u
    ];
    // Se queda lo primero que haya escrito.
    final primera = escritas(z).firstOrNull;
    return borra(z).escribeVarias({(z.f1, z.c1): primera?.$3 ?? ''}).con(
        uniones: [...otras, z]);
  }

  Hoja separa(Zona z) => con(uniones: [
        for (final u in uniones)
          if (!u.toca(z)) u
      ]);

  /// Una fórmula llevada [df] filas y [dc] columnas más allá, como al copiar.
  static String lleva(String t, int df, int dc) {
    if (!t.startsWith('=')) return t;
    final n = Nodo.lee(t);
    if (n == null) return t;
    var rota = false;
    Ref a(Ref r) {
      final f = r.filaFija ? r.fila : r.fila + df,
          c = r.columnaFija ? r.columna : r.columna + dc;
      if (f < 0 || c < 0 || f >= maxFilasHoja || c >= maxColumnasHoja) {
        rota = true;
        return r;
      }
      return r.en(f, c);
    }

    final m = n.cambia((x) {
      rota = false;
      final y = switch (x) {
        Ref x => a(x),
        Rango x => Rango(a(x.a), a(x.b)),
        _ => x
      };
      return rota ? const Fijo(ErrorHoja.ref) : y;
    });
    return '=${m.escrita(ingles: false)}';
  }

  /// Copia una celda en las de debajo que estén vacías, mientras la fila tenga datos.
  Hoja copiaAbajo(int f, int c) {
    var i = f;
    while (texto(i + 1, c).isEmpty && !celdas.fila(i + 1).esVacia) {
      i++;
    }
    return i == f
        ? this
        : rellena(Zona.celda(f, c), Zona(f, c, i, c), serie: false);
  }

  /// La tabla en la que está una celda: hasta la primera fila y columna vacías.
  Zona tabla(int f, int c) {
    var z = Zona.celda(f, c);
    while (true) {
      var (f1, c1, f2, c2) = (z.f1, z.c1, z.f2, z.c2);
      bool fila(int f) =>
          f >= 0 && celdas.fila(f).algoEntre(math.max(0, c1 - 1), c2 + 1);
      while (fila(f1 - 1)) {
        f1--;
      }
      while (fila(f2 + 1)) {
        f2++;
      }
      bool columna(int c) =>
          c >= 0 &&
          celdas
              .entre(math.max(0, f1 - 1), f2 + 1)
              .any((x) => x.$2[c].isNotEmpty);
      while (columna(c1 - 1)) {
        c1--;
      }
      while (columna(c2 + 1)) {
        c2++;
      }
      final n = Zona(f1, c1, f2, c2);
      if (n == z) return z;
      z = n;
    }
  }

  Recorte recorta(Zona z, {bool cortado = false}) => Recorte(
      this,
      z,
      // Lo que un filtro esconde no se copia.
      cortado || identical(filasTapadas, filasOcultas)
          ? null
          : [
              for (var f = z.f1; f <= enUso(z).f2; f++)
                if (!_filtrada(f)) f
            ],
      cortado: cortado);

  /// Cuántas celdas escribiría [pega].
  static int alPegar(Recorte r, Zona z, {bool gira = false}) {
    final (a, b, alto, ancho) = _hueco(r, z, gira);
    return r.hoja.celdas.zona(r.zona).length *
        (alto ~/ math.max(1, a)) *
        (ancho ~/ math.max(1, b));
  }

  static (int, int, int, int) _hueco(Recorte r, Zona z, bool gira) {
    final a = gira ? r.ancho : r.alto, b = gira ? r.alto : r.ancho;
    if (a == 0 || b == 0) return (a, b, 0, 0);
    return (a, b, z.alto % a == 0 ? z.alto : a, z.ancho % b == 0 ? z.ancho : b);
  }

  /// Pega en [z]; si es mayor que lo copiado, lo repite. [que]: `todo`, `valores` o `formato`.
  Hoja pega(Recorte r, Zona z, {String que = 'todo', bool gira = false}) {
    final (a, b, alto, ancho) = _hueco(r, z, gira);
    if (alto == 0) return this;
    var h = this;
    if (r.cortado) {
      h = h.borra(r.zona).formatea(r.zona, (_) => FormatoCelda.liso);
    }
    final destino = Zona(z.f1, z.c1, math.min(z.f1 + alto, maxFilasHoja) - 1,
        math.min(z.c1 + ancho, maxColumnasHoja) - 1);
    final filas = <int, Map<int, String>>{};
    final trozos = <(Zona, FormatoCelda)>[];
    if (que != 'formato') h = h.borra(destino);
    // Con un solo formato no hay que ir copia a copia.
    final suyos = que == 'valores' ? null : r.formatos.take(2).toList();
    final uno = suyos?.length == 1;
    if (uno) trozos.add((destino, suyos!.first.$2));
    for (var i = z.f1; i <= destino.f2; i += a) {
      for (var j = z.c1; j <= destino.c2; j += b) {
        if (que != 'formato') {
          for (final (x, y, t) in r.escritas) {
            final f = i + (gira ? y : x), c = j + (gira ? x : y);
            if (f >= maxFilasHoja || c >= maxColumnasHoja) continue;
            final of = r.fila(x), oc = r.zona.c1 + y;
            (filas[f] ??= {})[c] = que == 'valores'
                ? r.hoja.visto(of, oc)
                : r.cortado
                    ? t
                    : lleva(t, f - of, c - oc);
          }
        }
        if (que != 'valores' && !uno) {
          for (final (x, v) in r.formatos) {
            final y = gira
                ? Zona(i + x.c1, j + x.f1, i + x.c2, j + x.f2)
                : Zona(i + x.f1, j + x.c1, i + x.f2, j + x.c2);
            if (y.toca(destino)) trozos.add((y.dentroDe(destino), v));
          }
        }
      }
    }
    return h.con(formatos: h.formatos.conTrozos(trozos)).conFilas(filas);
  }

  /// Lo que viene de otro programa: celdas separadas por tabuladores.
  Hoja pegaTexto(String s, int f, int c) => escribeVarias({
        for (final (i, l) in s
            .replaceAll('\r\n', '\n')
            .replaceFirst(RegExp(r'\n$'), '')
            .split('\n')
            .indexed)
          for (final (j, t) in l.split('\t').indexed)
            if (f + i < maxFilasHoja && c + j < maxColumnasHoja)
              (f + i, c + j): limpia(t)
      });

  /// Rellena [hasta] siguiendo lo que hay en [de]: series, fechas, meses y fórmulas.
  Hoja rellena(Zona de, Zona hasta, {bool serie = true}) {
    final abajo = hasta.alto > de.alto;
    final textos = <int, Map<int, String>>{};
    final m = <int, FormatoCelda>{};
    final n = abajo ? de.alto : de.ancho;
    for (var k = 0; k < (abajo ? de.ancho : de.alto); k++) {
      (int, int) sitio(int i) =>
          abajo ? (hasta.f1 + i, de.c1 + k) : (de.f1 + k, hasta.c1 + i);
      final antes = abajo ? de.f1 - hasta.f1 : de.c1 - hasta.c1;
      final base = [
        for (var i = 0; i < n; i++)
          abajo ? texto(de.f1 + i, de.c1 + k) : texto(de.f1 + k, de.c1 + i)
      ];
      final sigue = serie ? _serie(base) : null;
      for (var i = 0; i < (abajo ? hasta.alto : hasta.ancho); i++) {
        final d = i - antes;
        if (d >= 0 && d < n) continue;
        final (f, c) = sitio(i);
        if (f >= maxFilasHoja || c >= maxColumnasHoja) continue;
        final o = d % n;
        (textos[f] ??= {})[c] = sigue?.call(d) ??
            lleva(base[o], abajo ? d - o : 0, abajo ? 0 : d - o);
        final (of, oc) = sitio(o + antes);
        final fo = formato(of, oc);
        if (fo != formato(f, c)) m[clave(f, c)] = fo;
      }
    }
    return con(formatos: formatos.con(m)).conFilas(textos);
  }

  static String Function(int)? _serie(List<String> b) {
    if (b.any((t) => t.isEmpty || t.startsWith('='))) return null;
    final fechas = [for (final t in b) leerFecha(t)];
    if (fechas.every((x) => x != null)) {
      final paso = b.length > 1
          ? fechas[1]!.valor - fechas[0]!.valor
          : fechas[0]!.valor < 1
              ? 1 / 24
              : 1.0;
      return (i) => conFormato(fechas[0]!.valor + paso * i, fechas[0]!.unidad)!;
    }
    final n = [for (final t in b) leerNumero(t)];
    if (n.every((x) => x != null)) {
      // Un número solo se repite; dos o más marcan el paso.
      if (b.length < 2) return null;
      final paso = n[1]!.valor - n[0]!.valor;
      return (i) => escribirNumero(
          double.parse((n[0]!.valor + paso * i).toStringAsPrecision(12)),
          unidad: n[0]!.unidad);
    }
    for (final lista in [mesesDelAno, diasDeLaSemana]) {
      for (final corta in [false, true]) {
        final l = [for (final x in lista) corta ? x.substring(0, 3) : x];
        final i = l.indexOf(b.first.toLowerCase());
        if (i < 0) continue;
        final j = b.length > 1 ? l.indexOf(b[1].toLowerCase()) : i + 1;
        if (j < 0) return null;
        final mayus = b.first[0] != b.first[0].toLowerCase();
        return (k) {
          final t = l[(i + (j - i) * k) % l.length];
          return mayus ? t[0].toUpperCase() + t.substring(1) : t;
        };
      }
    }
    // «Semana 1», «Semana 2»…
    final m = [for (final t in b) RegExp(r'^(.*?)(\d{1,9})$').firstMatch(t)];
    if (m.every((x) => x != null && x[1] == m.first![1])) {
      final a = int.parse(m.first![2]!), largo = m.first![2]!.length;
      final paso = b.length > 1 ? int.parse(m[1]![2]!) - a : 1;
      return (i) =>
          '${m.first![1]}${'${math.max(0, a + paso * i)}'.padLeft(largo, '0')}';
    }
    return null;
  }

  /// Ordena las filas de [z] por esas columnas. Cada fila se mueve con su formato.
  Hoja ordena(Zona z, List<(int columna, bool sube)> por,
      {bool cabecera = true}) {
    final f0 = z.f1 + (cabecera ? 1 : 0), f2 = math.min(z.f2, filas - 1);
    final orden = [for (var f = f0; f <= f2; f++) f];
    orden.sort((a, b) {
      for (final (c, sube) in por) {
        final x = valor(a, c), y = valor(b, c);
        // Las vacías, siempre al final.
        if (x == null || y == null) {
          if (x == null && y == null) continue;
          return x == null ? 1 : -1;
        }
        final d = comparaValores(x, y);
        if (d != 0) return sube ? d : -d;
      }
      return a - b;
    });
    return _recoloca(z, f0, orden);
  }

  /// Quita las filas repetidas de [z]: las de debajo suben.
  Hoja sinRepetidas(Zona z, {bool cabecera = true}) {
    final f0 = z.f1 + (cabecera ? 1 : 0), u = enUso(z), vistas = <String>{};
    return _recoloca(z, f0, [
      for (var f = f0; f <= math.min(u.f2, filas - 1); f++)
        if (vistas.add(
            [for (var c = u.c1; c <= u.c2; c++) visto(f, c)].join('\u0000')))
          f
    ]);
  }

  /// Pone en [f0] y las siguientes las filas [orden]; las que sobran quedan vacías.
  Hoja _recoloca(Zona z, int f0, List<int> orden) {
    final c2 = math.min(z.c2, columnas - 1), fin = math.min(z.f2, filas - 1);
    final textos = <int, Map<int, String>>{};
    final m = <int, FormatoCelda>{}, no = {...notas};
    // Las columnas con un solo formato de arriba abajo no hay que moverlas.
    final conFormato = [
      for (var c = z.c1; c <= c2; c++)
        if (!formatos.columnas[c].igualEntre(f0, math.max(f0, fin))) c
    ];
    for (var a = f0; a <= fin; a++) {
      final i = a - f0, de = i < orden.length ? orden[i] : -1;
      if (a == de) continue;
      final vieja = celdas.fila(a),
          nueva = <int, String>{
            for (final (c, _) in vieja.entre(z.c1, c2)) c: ''
          };
      if (de >= 0) {
        for (final (c, t) in celdas.fila(de).entre(z.c1, c2)) {
          nueva[c] = lleva(t, a - de, 0);
        }
      }
      textos[a] = nueva;
      for (final c in conFormato) {
        m[clave(a, c)] = de < 0 ? FormatoCelda.liso : formato(de, c);
      }
      if (notas.isEmpty) continue;
      for (var c = z.c1; c <= c2; c++) {
        final nota = de < 0 ? null : notas[clave(de, c)];
        nota == null ? no.remove(clave(a, c)) : no[clave(a, c)] = nota;
      }
    }
    return con(formatos: formatos.con(m), notas: no).conFilas(textos);
  }

  // ── Filas y columnas ──

  /// Cambia una fórmula para que siga apuntando a las mismas celdas tras poner
  /// ([cuanto] > 0) o quitar filas o columnas. [hoja]: en qué hoja ha sido, si no es esta.
  static String mueve(String t, bool filas, int en, int cuanto,
      {bool alarga = false, String? hoja}) {
    if (!t.startsWith('=')) return t;
    final n = Nodo.lee(t);
    if (n == null) return t;
    int de(Ref r) => filas ? r.fila : r.columna;
    final tope = (filas ? maxFilasHoja : maxColumnasHoja) - 1;
    Ref a(Ref r, int v) => filas ? r.en(v, r.columna) : r.en(r.fila, v);
    bool suya(Ref r) => r.hoja?.toLowerCase() == hoja?.toLowerCase();
    const rota = Fijo(ErrorHoja.ref);
    final fin = en - cuanto;
    return '=${n.cambia((x) {
      if (x is Ref && suya(x)) {
        final v = de(x);
        if (cuanto > 0) {
          return v < en
              ? x
              : v + cuanto > tope
                  ? rota
                  : a(x, v + cuanto);
        }
        return v < en
            ? x
            : v < fin
                ? rota
                : a(x, v + cuanto);
      }
      if (x is Rango && suya(x.a)) {
        final i = de(x.a), j = de(x.b);
        // Una columna entera sigue siéndolo.
        if (i == 0 && j == tope) return x;
        if (cuanto > 0) {
          if (i >= en && i + cuanto > tope) return rota;
          // Una fila nueva justo debajo de lo que se suma también se suma.
          final crece = j >= en || (alarga && j == en - 1 && j > i);
          return Rango(a(x.a, i >= en ? i + cuanto : i),
              a(x.b, crece ? math.min(tope, j + cuanto) : j));
        }
        if (i >= en && j < fin) return rota;
        return Rango(
            a(x.a, i < en ? i : math.max(en, i + cuanto)),
            a(
                x.b,
                j < en
                    ? j
                    : j < fin
                        ? en - 1
                        : j + cuanto));
      }
      return x;
    }).escrita(ingles: false)}';
  }

  /// Dónde acaba un puesto, o `null` si se ha quitado.
  static int? _pasa(int v, int en, int cuanto) => cuanto > 0
      ? (v >= en ? v + cuanto : v)
      : v < en
          ? v
          : v < en - cuanto
              ? null
              : v + cuanto;

  Zona? _zonaTras(Zona z, bool filas, int en, int cuanto) {
    final tope = (filas ? maxFilasHoja : maxColumnasHoja) - 1;
    (int, int)? tramo(int a, int b) {
      if (a == 0 && b == tope) return (a, b);
      if (cuanto > 0) {
        if (a >= en && a + cuanto > tope) return null;
        return (
          a >= en ? a + cuanto : a,
          b >= en ? math.min(tope, b + cuanto) : b
        );
      }
      final fin = en - cuanto;
      if (a >= en && b < fin) return null;
      return (
        a < en ? a : math.max(en, a + cuanto),
        b < en
            ? b
            : b < fin
                ? en - 1
                : b + cuanto
      );
    }

    final t = filas ? tramo(z.f1, z.f2) : tramo(z.c1, z.c2);
    if (t == null) return null;
    return filas ? Zona(t.$1, z.c1, t.$2, z.c2) : Zona(z.f1, t.$1, z.f2, t.$2);
  }

  Hoja _cambiado(Celdas r, bool deFilas, int en, int cuanto, {int? como}) {
    Map<int, T> porCelda<T>(Map<int, T> m) => {
          for (final e in m.entries)
            if (_pasa(
                    deFilas
                        ? e.key ~/ maxColumnasHoja
                        : e.key % maxColumnasHoja,
                    en,
                    cuanto)
                case final v?)
              deFilas
                  ? clave(v, e.key % maxColumnasHoja)
                  : clave(e.key ~/ maxColumnasHoja, v): e.value
        };
    Map<int, T> porLinea<T>(Map<int, T> m) => {
          for (final e in m.entries)
            if (_pasa(e.key, en, cuanto) case final v?) v: e.value
        };
    Tramos<T> tramos<T>(Tramos<T> t, T nuevo) =>
        cuanto > 0 ? t.mete(en, cuanto, nuevo) : t.quita(en, -cuanto, t.ultimo);
    Zona? z(Zona? x) => x == null ? null : _zonaTras(x, deFilas, en, cuanto);
    final fijas = deFilas ? filasFijas : columnasFijas;
    final int nuevas =
        en < fijas ? math.max(0, fijas + math.max(cuanto, en - fijas)) : fijas;
    return con(
        celdas: r,
        formatos: formatos.lineas(deFilas, en, cuanto, como: como),
        notas: porCelda(notas),
        listas: listas.lineas(deFilas, en, cuanto),
        anchos: deFilas ? anchos : tramos(anchos, null),
        altos: deFilas ? tramos(altos, null) : altos,
        filasOcultas: deFilas ? tramos(filasOcultas, false) : filasOcultas,
        columnasOcultas:
            deFilas ? columnasOcultas : tramos(columnasOcultas, false),
        filasFijas: deFilas ? nuevas : filasFijas,
        columnasFijas: deFilas ? columnasFijas : nuevas,
        uniones: [
          for (final u in uniones)
            if (z(u) case final v? when !v.unica) v
        ],
        filtro: z(filtro),
        filtrados: deFilas ? filtrados : porLinea(filtrados),
        graficos: [
          for (final g in graficos)
            if (z(g.datos) case final v?) g.con(datos: v)
        ],
        condiciones: [
          for (final k in condiciones)
            if (z(k.zona) case final v?)
              Condicion(v, k.regla, k.a, k.b, k.color)
        ]);
  }

  /// Pone [cuantas] filas (o columnas) vacías en [en].
  Hoja pone(bool deFilas, int en, [int cuantas = 1]) {
    if (deFilas
        ? filas + cuantas > maxFilasHoja
        : columnas + cuantas > maxColumnasHoja) {
      return this;
    }
    var r = celdas
        .conFormulas((t) => mueve(t, deFilas, en, cuantas, alarga: deFilas))
        .lineas(deFilas, en, cuantas);
    if (deFilas && en >= 2) {
      // Las columnas calculadas siguen calculándose en la fila nueva.
      final nuevas = <int, Map<int, String>>{};
      for (final (c, _) in celdas.fila(en - 1).todas) {
        final n = nodo(en - 1, c);
        if (n == null ||
            n.dentro.any((x) =>
                x is Rango ||
                x is Ref && !x.filaFija && x.fila != en - 1 ||
                x is Ref && x.hoja != null)) {
          continue;
        }
        for (var i = 0; i < cuantas; i++) {
          (nuevas[en + i] ??= {})[c] =
              '=${n.cambia((x) => x is Ref && !x.filaFija ? x.en(en + i, x.columna) : x).escrita(ingles: false)}';
        }
      }
      if (nuevas.isNotEmpty) r = r.con(nuevas);
    }
    // La nueva se ve como la de antes, salvo si la de antes es la cabecera.
    return _cambiado(r, deFilas, en, cuantas,
        como: en > (deFilas ? 1 : 0) ? en - 1 : null);
  }

  Hoja quita(bool deFilas, int en, [int cuantas = 1]) => _cambiado(
      celdas
          .lineas(deFilas, en, -cuantas)
          .conFormulas((t) => mueve(t, deFilas, en, -cuantas)),
      deFilas,
      en,
      -cuantas);

  Hoja conFila(int en) => pone(true, en);
  Hoja conColumna(int en) => pone(false, en);
  Hoja sinFila(int f) => quita(true, f);
  Hoja sinColumna(int c) => quita(false, c);
}

/// Un nombre de columna en lugar de una celda, para escribir el guion.
class _Nombre extends Nodo {
  final String n;
  const _Nombre(this.n);
  @override
  Object? valor(Lector celda) => null;
  @override
  String escrita({required bool ingles}) => n;
}
