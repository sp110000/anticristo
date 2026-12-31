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

/// Un rectángulo de celdas, con los bordes dentro.
class Zona {
  final int f1, c1, f2, c2;
  const Zona(this.f1, this.c1, this.f2, this.c2);
  factory Zona.entre(int fa, int ca, int fb, int cb) => Zona(
      math.min(fa, fb), math.min(ca, cb), math.max(fa, fb), math.max(ca, cb));
  const Zona.celda(int f, int c) : this(f, c, f, c);
  int get alto => f2 - f1 + 1;
  int get ancho => c2 - c1 + 1;
  bool get unica => alto == 1 && ancho == 1;
  bool tiene(int f, int c) => f >= f1 && f <= f2 && c >= c1 && c <= c2;
  bool toca(Zona o) => f1 <= o.f2 && o.f1 <= f2 && c1 <= o.c2 && o.c1 <= c2;
  Zona con(Zona o) => Zona(math.min(f1, o.f1), math.min(c1, o.c1),
      math.max(f2, o.f2), math.max(c2, o.c2));
  Iterable<(int, int)> get celdas sync* {
    for (var f = f1; f <= f2; f++) {
      for (var c = c1; c <= c2; c++) {
        yield (f, c);
      }
    }
  }

  String get texto => unica
      ? '${letraColumna(c1)}${f1 + 1}'
      : '${letraColumna(c1)}${f1 + 1}:${letraColumna(c2)}${f2 + 1}';
  static Zona? lee(String s) {
    final n = Nodo.lee(s.replaceAll(r'$', ''));
    return switch (n) {
      Ref r => Zona.celda(r.fila, r.columna),
      Rango r => Zona.entre(r.a.fila, r.a.columna, r.b.fila, r.b.columna),
      _ => null
    };
  }

  @override
  bool operator ==(Object other) =>
      other is Zona &&
      f1 == other.f1 &&
      c1 == other.c1 &&
      f2 == other.f2 &&
      c2 == other.c2;
  @override
  int get hashCode => Object.hash(f1, c1, f2, c2);
}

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

class Recorte {
  final Zona zona;
  final List<List<String>> celdas, vistas;
  final List<List<FormatoCelda>> formatos;
  final bool cortado;
  const Recorte(this.zona, this.celdas, this.vistas, this.formatos,
      {this.cortado = false});

  /// Para pegarlo en otro programa.
  String get texto => vistas.map((f) => f.join('\t')).join('\n');
}

class Hoja {
  final String titulo;

  /// Rectangular: todas las filas tienen las mismas columnas.
  final List<List<String>> celdas;
  final List<String> avisos;

  /// Lo que no es lo normal, por celda (`fila * maxColumnasHoja + columna`).
  final Map<int, FormatoCelda> formatos;
  final Map<int, String> notas;

  /// Lo que se puede elegir en una celda.
  final Map<int, List<String>> listas;
  final Map<int, double> anchos, altos;
  final List<Zona> uniones;
  final int filasFijas, columnasFijas;

  /// Filas y columnas escondidas a mano.
  final Set<int> filasOcultas, columnasOcultas;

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
      this.formatos = const {},
      this.notas = const {},
      this.listas = const {},
      this.anchos = const {},
      this.altos = const {},
      this.uniones = const [],
      this.filasFijas = 0,
      this.columnasFijas = 0,
      this.filasOcultas = const {},
      this.columnasOcultas = const {},
      this.filtro,
      this.filtrados = const {},
      this.graficos = const [],
      this.condiciones = const [],
      this.colorPestana});

  factory Hoja(String titulo, List<List<String>> filas,
      [List<String> avisos = const []]) {
    final n = filas
        .fold(1, (m, f) => math.max(m, f.length))
        .clamp(1, maxColumnasHoja);
    return Hoja._(
        titulo,
        [
          for (final f
              in filas.isEmpty ? [<String>[]] : filas.take(maxFilasHoja))
            [for (var c = 0; c < n; c++) c < f.length ? f[c].trim() : '']
        ],
        avisos: avisos);
  }

  factory Hoja.vacia([String nombre = 'Hoja 1']) =>
      Hoja(nombre, List.filled(40, List.filled(12, '')));

  static const _nada = Object();
  Hoja con(
          {String? titulo,
          List<List<String>>? celdas,
          List<String>? avisos,
          Map<int, FormatoCelda>? formatos,
          Map<int, String>? notas,
          Map<int, List<String>>? listas,
          Map<int, double>? anchos,
          Map<int, double>? altos,
          List<Zona>? uniones,
          int? filasFijas,
          int? columnasFijas,
          Set<int>? filasOcultas,
          Set<int>? columnasOcultas,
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

  int get filas => celdas.length;
  int get columnas => celdas.first.length;
  Zona get todo => Zona(0, 0, filas - 1, columnas - 1);
  static int clave(int f, int c) => f * maxColumnasHoja + c;

  /// Hasta dónde hay algo escrito.
  late final Zona? usada = () {
    var f2 = -1, c2 = -1;
    for (var f = 0; f < filas; f++) {
      for (var c = 0; c < columnas; c++) {
        if (celdas[f][c].isNotEmpty) {
          f2 = f;
          if (c > c2) c2 = c;
        }
      }
    }
    return f2 < 0 ? null : Zona(0, 0, f2, c2);
  }();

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
    return h.con(filasFijas: 1, formatos: {
      for (var c = 0; c < h.columnas; c++) c: FormatoCelda.cabecera,
      for (var f = datos.length + 1; f < h.filas; f++)
        for (var c = 0; c < h.columnas; c++)
          clave(f, c):
              const FormatoCelda(letra: Letra(negrita: true), bordes: 1)
    });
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
    // Las columnas vacías del final no son parte de la tabla.
    final columnas = (usada?.c2 ?? 0) + 1;
    var ultima = filas - 1;
    while (ultima > 0 && celdas[ultima].every((c) => c.isEmpty)) {
      ultima--;
    }
    // Las filas de totales, desde abajo.
    final totales = <String>[];
    while (ultima > 1) {
      final f = celdas[ultima];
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
          vale = k != null && celdas[0][c].isNotEmpty;
          if (vale) suyos.add('total: ${celdas[0][c]} ${k.key}');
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
                        celdas[0][x.columna].isEmpty))) {
          comun = null;
          break;
        }
        final t = n
            .cambia((x) => x is Ref ? _Nombre(celdas[0][x.columna]) : x)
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
              ? '${celdas[0][c]} = ${cuentas[c]}'
              : celdas[0][c]
      ].join(' | ')}',
      for (var f = 1; f <= ultima; f++)
        'fila: ${[
          for (var c = 0; c < columnas; c++)
            if (!cuentas.containsKey(c)) celdas[f][c]
        ].join(' | ')}',
      ...totales,
    ].join('\n');
  }

  // ─────────────────────────────── Cálculo ───────────────────────────────

  static const _sinLeer = Object();
  final _nodos = <int, Nodo?>{};
  late final _valores = List<List<Object?>?>.filled(filas, null);
  final _enCurso = <int>{};
  static var _hondo = 0;

  /// La fórmula de una celda, o `null` si no lo es.
  Nodo? nodo(int f, int c) {
    final t = celdas[f][c];
    if (!t.startsWith('=')) return null;
    return _nodos.putIfAbsent(clave(f, c), () => Nodo.lee(t));
  }

  /// Lo que vale: `null`, `double`, `String`, `bool` o [ErrorHoja].
  Object? valor(int f, int c, [String? otra]) {
    if (otra != null) {
      final h = libro?.porNombre(otra);
      return h == null ? ErrorHoja.ref : h.valor(f, c);
    }
    if (f < 0 || c < 0) return ErrorHoja.ref;
    if (f >= filas || c >= columnas) return null;
    // Lo que no es fórmula también se guarda: una suma acumulada vuelve a leer
    // la columna entera en cada fila.
    final fila = _valores[f] ??= List.filled(columnas, _sinLeer);
    final ya = fila[c];
    if (!identical(ya, _sinLeer)) return ya;
    final t = celdas[f][c];
    if (t.isEmpty) return fila[c] = null;
    if (!t.startsWith('=')) {
      // «'007» y las celdas con formato de texto se quedan como están.
      if (t.startsWith("'")) return fila[c] = t.substring(1);
      if (formatos[clave(f, c)]?.numero == '@') return fila[c] = t;
      return fila[c] = switch (t.toUpperCase()) {
        'VERDADERO' => true,
        'FALSO' => false,
        _ => leerNumero(t)?.valor ?? leerFecha(t)?.valor ?? t
      };
    }
    final n = nodo(f, c);
    if (n == null) return fila[c] = ErrorHoja.formula;
    final k = clave(f, c);
    // Una cadena larguísima de celdas agotaría la pila.
    if (_hondo > 900 || !_enCurso.add(k)) return ErrorHoja.ciclo;
    _hondo++;
    final antes = celdaEnCurso;
    celdaEnCurso = (f, c);
    Object? v;
    try {
      v = n.valor(valor);
    } finally {
      celdaEnCurso = antes;
      _hondo--;
      _enCurso.remove(k);
    }
    return fila[c] = v ?? 0.0;
  }

  /// € o %: el de la celda o el de la primera que usa su fórmula.
  String unidad(int f, int c, [int hondo = 0]) {
    if (f < 0 || c < 0 || f >= filas || c >= columnas || hondo > 20) return '';
    final n = nodo(f, c);
    if (n == null) {
      final propia = leerNumero(celdas[f][c])?.unidad ?? '';
      if (propia.isNotEmpty || celdas[f][c].isEmpty) return propia;
      final codigo = formatos[clave(f, c)]?.numero ?? '';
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
    if (f < 0 || c < 0 || f >= filas || c >= columnas || hondo > 20) return '';
    final propio = formatos[clave(f, c)]?.numero ?? '';
    if (propio.isNotEmpty) return esFormatoFecha(propio) ? propio : '';
    final n = nodo(f, c);
    if (n == null) return leerFecha(celdas[f][c])?.unidad ?? '';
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

  FormatoCelda formato(int f, int c) =>
      formatos[clave(f, c)] ?? FormatoCelda.liso;

  /// Lo que se ve en la celda.
  String visto(int f, int c) {
    final t = celdas[f][c];
    if (t.isEmpty) return t;
    final codigo = formatos[clave(f, c)]?.numero ?? '';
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
        ? Nodo.lee(s)?.valor(valor)
        : leerNumero(s)?.valor ?? leerFecha(s)?.valor ?? s;
    switch (k.regla) {
      case Regla.escala:
        if (v is! double) return null;
        final (a, b) = _resumen.putIfAbsent(i, () {
          final n = [for (final (f, c) in k.zona.celdas) valor(f, c)]
              .whereType<double>();
          return n.isEmpty
              ? (0.0, 0.0)
              : (n.reduce(math.min), n.reduce(math.max));
        }) as (double, double);
        return mezcla(0xFFFFFF, k.color, a == b ? .5 : (v - a) / (b - a));
      case Regla.repetido:
        final veces = _resumen.putIfAbsent(i, () {
          final m = <String, int>{};
          for (final (f, c) in k.zona.celdas) {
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

  /// Las filas que se ven, contando el filtro.
  late final List<int> filasVistas = [
    for (var f = 0; f < filas; f++)
      if (!filasOcultas.contains(f) && !_filtrada(f)) f
  ];
  bool _filtrada(int f) {
    final z = filtro;
    if (z == null || f <= z.f1 || f > z.f2) return false;
    return filtrados.entries.any((e) => e.value.contains(visto(f, e.key)));
  }

  Zona? unionDe(int f, int c) =>
      uniones.where((z) => z.tiene(f, c)).firstOrNull;

  /// Los datos de un gráfico de esta hoja.
  late final _tapadas = () {
    final v = filasVistas.toSet();
    return {
      for (var f = 0; f < filas; f++)
        if (!v.contains(f)) f
    };
  }();

  Grafico graficoDe(GraficoHoja g) {
    final z = g.datos, t = g.enFilas;
    // (a, b): a recorre las categorías; b, las series.
    final a1 = t ? z.c1 : z.f1, a2 = t ? z.c2 : z.f2;
    final b1 = t ? z.f1 : z.c1, b2 = t ? z.f2 : z.c2;
    (int, int) en(int a, int b) => t ? (b, a) : (a, b);
    String ve(int a, int b) {
      final (f, c) = en(a, b);
      return f < filas && c < columnas ? visto(f, c) : '';
    }

    final a0 = a1 + (g.cabecera ? 1 : 0), b0 = b1 + (g.categorias ? 1 : 0);
    // Lo escondido o filtrado no cuenta.
    final fuera = t ? columnasOcultas : _tapadas;
    final cuales = [
      for (var a = a0; a <= a2; a++)
        if (!fuera.contains(a)) a
    ];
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

  double anchoDe(int c) => anchos[c] ?? (_medidos[c] ??= _mide(c));
  late final _medidos = <int, double>{};
  double _mide(int c) {
    var n = 0.0;
    for (var f = 0; f < math.min(filas, 200); f++) {
      if (celdas[f][c].isEmpty || unionDe(f, c) != null) continue;
      final fo = formato(f, c);
      n = math.max(
          n,
          visto(f, c).length *
              (fo.letra.cuerpo ?? 11) /
              11 *
              (fo.letra.esNegrita ? 1.08 : 1));
    }
    return (n * 7.6 + 22).clamp(88.0, 300.0);
  }

  late final _conFormato = {
    for (final k in formatos.keys) k ~/ maxColumnasHoja
  };
  double altoDe(int f) {
    if (altos[f] case final a?) return a;
    if (!_conFormato.contains(f)) return 28;
    var r = 28.0;
    for (var c = 0; c < columnas; c++) {
      final fo = formatos[clave(f, c)];
      if (fo == null || celdas[f][c].isEmpty) continue;
      final cuerpo = fo.letra.cuerpo ?? 11;
      final linea = cuerpo * 1.65;
      var n = 1;
      if (fo.ajusta) {
        final caben = math.max(1, (anchoDe(c) - 12) / (cuerpo * .7));
        n = visto(f, c)
            .split('\n')
            .fold(0, (a, l) => a + math.max(1, (l.length / caben).ceil()));
      }
      r = math.max(r, linea * n + 8);
    }
    return math.min(r, 400);
  }

  /// El código con el que va un número al archivo, para que allí se vea igual.
  String codigoDeCelda(int f, int c) {
    final propio = formato(f, c).numero;
    if (propio.isNotEmpty) return propio;
    if (fechaDeCelda(f, c) case final x when x.isNotEmpty) return x;
    final u = unidad(f, c), t = celdas[f][c];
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

  /// Una copia donde se puede escribir en esas filas; las demás son las mismas.
  List<List<String>> _abierta(int hastaFila, int hastaColumna) {
    final n = math.min(math.max(columnas, hastaColumna + 1), maxColumnasHoja);
    final crece = n - columnas;
    return [
      for (final f in celdas)
        crece == 0 ? f : [...f, for (var i = 0; i < crece; i++) ''],
      for (var f = filas; f <= math.min(hastaFila, maxFilasHoja - 1); f++)
        List.filled(n, '', growable: true)
    ];
  }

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
    if (que.isEmpty) return this;
    final r = _abierta(que.keys.map((k) => k.$1).reduce(math.max),
        que.keys.map((k) => k.$2).reduce(math.max));
    final tocadas = <int>{};
    que.forEach((k, t) {
      final (f, c) = k;
      if (f >= r.length || c >= r.first.length) return;
      if (tocadas.add(f)) r[f] = [...r[f]];
      r[f][c] = t;
    });
    return con(celdas: r);
  }

  Hoja borra(Zona z) => escribeVarias({
        for (final (f, c) in z.celdas)
          if (f < filas && c < columnas && celdas[f][c].isNotEmpty) (f, c): ''
      });

  Hoja formatea(Zona z, FormatoCelda Function(FormatoCelda) cambia) {
    final m = {...formatos};
    for (final (f, c) in z.celdas) {
      final n = cambia(formato(f, c));
      n == FormatoCelda.liso ? m.remove(clave(f, c)) : m[clave(f, c)] = n;
    }
    // Un número escrito con «€» y luego pasado a fecha o a porcentaje usa el formato nuevo.
    return con(formatos: m);
  }

  /// Bordes de una zona: `todos`, `fuera`, `abajo`, `arriba` o `ninguno`.
  Hoja conBordes(Zona z, String cuales, {int grosor = 1, int? color}) {
    final m = {...formatos};
    for (final (f, c) in z.celdas) {
      final a = formato(f, c);
      final b = switch (cuales) {
        'todos' => 15,
        'ninguno' => 0,
        'arriba' => a.bordes | (f == z.f1 ? 1 : 0),
        'abajo' => a.bordes | (f == z.f2 ? 4 : 0),
        _ => a.bordes |
            (f == z.f1 ? 1 : 0) |
            (c == z.c2 ? 2 : 0) |
            (f == z.f2 ? 4 : 0) |
            (c == z.c1 ? 8 : 0)
      };
      final n = a.con(bordes: b, grosor: grosor, colorBorde: color);
      n == FormatoCelda.liso ? m.remove(clave(f, c)) : m[clave(f, c)] = n;
    }
    return con(formatos: m);
  }

  Hoja une(Zona z) {
    if (z.unica) return this;
    final otras = [
      for (final u in uniones)
        if (!u.toca(z)) u
    ];
    // Se queda lo primero que haya escrito.
    final primera = z.celdas
        .where((k) => k.$1 < filas && k.$2 < columnas)
        .map((k) => celdas[k.$1][k.$2])
        .where((t) => t.isNotEmpty)
        .firstOrNull;
    return borra(z).escribeVarias({(z.f1, z.c1): primera ?? ''}).con(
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
      if (f < 0 || c < 0) rota = true;
      return r.en(math.max(0, f), math.max(0, c));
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
    while (i + 1 < filas &&
        celdas[i + 1][c].isEmpty &&
        celdas[i + 1].any((t) => t.isNotEmpty)) {
      i++;
    }
    return i == f
        ? this
        : rellena(Zona.celda(f, c), Zona(f, c, i, c), serie: false);
  }

  Recorte recorta(Zona z, {bool cortado = false}) {
    String de(int f, int c, {bool visible = false}) => f < filas && c < columnas
        ? visible
            ? visto(f, c)
            : celdas[f][c]
        : '';
    List<List<T>> tabla<T>(T Function(int, int) g) => [
          for (var f = z.f1; f <= z.f2; f++)
            // Lo que un filtro esconde no se copia.
            if (cortado || filtro == null || !_filtrada(f))
              [for (var c = z.c1; c <= z.c2; c++) g(f, c)]
        ];
    return Recorte(z, tabla((f, c) => de(f, c)),
        tabla((f, c) => de(f, c, visible: true)), tabla(formato),
        cortado: cortado);
  }

  /// Pega en [z]; si es mayor que lo copiado, lo repite. [que]: `todo`, `valores` o `formato`.
  Hoja pega(Recorte r, Zona z, {String que = 'todo', bool gira = false}) {
    if (r.celdas.isEmpty) return this;
    var h = this;
    if (r.cortado) {
      h = h.borra(r.zona).formatea(r.zona, (_) => FormatoCelda.liso);
    }
    final a = gira ? r.celdas.first.length : r.celdas.length;
    final b = gira ? r.celdas.length : r.celdas.first.length;
    final alto = z.alto % a == 0 ? z.alto : a,
        ancho = z.ancho % b == 0 ? z.ancho : b;
    final textos = <(int, int), String>{};
    final m = {...h.formatos};
    for (var i = 0; i < alto; i++) {
      for (var j = 0; j < ancho; j++) {
        final (x, y) = gira ? (j % b, i % a) : (i % a, j % b);
        final f = z.f1 + i, c = z.c1 + j;
        if (f >= maxFilasHoja || c >= maxColumnasHoja) continue;
        if (que != 'formato') {
          textos[(f, c)] = que == 'valores'
              ? r.vistas[x][y]
              : r.cortado
                  ? r.celdas[x][y]
                  : lleva(r.celdas[x][y], f - r.zona.f1 - x, c - r.zona.c1 - y);
        }
        if (que != 'valores') {
          final fo = r.formatos[x][y];
          fo == FormatoCelda.liso ? m.remove(clave(f, c)) : m[clave(f, c)] = fo;
        }
      }
    }
    return h.con(formatos: m).escribeVarias(textos);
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
    final textos = <(int, int), String>{};
    final m = {...formatos};
    final n = abajo ? de.alto : de.ancho;
    for (var k = 0; k < (abajo ? de.ancho : de.alto); k++) {
      (int, int) sitio(int i) =>
          abajo ? (hasta.f1 + i, de.c1 + k) : (de.f1 + k, hasta.c1 + i);
      final antes = abajo ? de.f1 - hasta.f1 : de.c1 - hasta.c1;
      final base = [
        for (var i = 0; i < n; i++)
          abajo ? celdas[de.f1 + i][de.c1 + k] : celdas[de.f1 + k][de.c1 + i]
      ];
      final sigue = serie ? _serie(base) : null;
      for (var i = 0; i < (abajo ? hasta.alto : hasta.ancho); i++) {
        final d = i - antes;
        if (d >= 0 && d < n) continue;
        final (f, c) = sitio(i);
        if (f >= maxFilasHoja || c >= maxColumnasHoja) continue;
        final o = d % n;
        textos[(f, c)] = sigue?.call(d) ??
            lleva(base[o], abajo ? d - o : 0, abajo ? 0 : d - o);
        final (of, oc) = sitio(o + antes);
        final fo = formato(of, oc);
        fo == FormatoCelda.liso ? m.remove(clave(f, c)) : m[clave(f, c)] = fo;
      }
    }
    return con(formatos: m).escribeVarias(textos);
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
    final textos = <(int, int), String>{};
    final m = {...formatos}, no = {...notas};
    for (final (i, de) in orden.indexed) {
      final a = f0 + i;
      if (a == de) continue;
      for (var c = z.c1; c <= math.min(z.c2, columnas - 1); c++) {
        textos[(a, c)] = lleva(celdas[de][c], a - de, 0);
        final fo = formato(de, c), nota = notas[clave(de, c)];
        fo == FormatoCelda.liso ? m.remove(clave(a, c)) : m[clave(a, c)] = fo;
        nota == null ? no.remove(clave(a, c)) : no[clave(a, c)] = nota;
      }
    }
    return con(formatos: m, notas: no).escribeVarias(textos);
  }

  /// Quita las filas repetidas de [z].
  Hoja sinRepetidas(Zona z, {bool cabecera = true}) {
    final vistas = <String>{};
    var h = this;
    for (var f = z.f1 + (cabecera ? 1 : 0), quitadas = 0;
        f <= math.min(z.f2, filas - 1);
        f++) {
      final k = [
        for (var c = z.c1; c <= math.min(z.c2, columnas - 1); c++) visto(f, c)
      ].join('\u0000');
      if (!vistas.add(k)) {
        h = h.quita(true, f - quitadas, 1);
        quitadas++;
      }
    }
    return h;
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
    Ref a(Ref r, int v) => filas ? r.en(v, r.columna) : r.en(r.fila, v);
    bool suya(Ref r) => r.hoja?.toLowerCase() == hoja?.toLowerCase();
    const rota = Fijo(ErrorHoja.ref);
    final fin = en - cuanto;
    return '=${n.cambia((x) {
      if (x is Ref && suya(x)) {
        final v = de(x);
        if (cuanto > 0) return v >= en ? a(x, v + cuanto) : x;
        return v < en
            ? x
            : v < fin
                ? rota
                : a(x, v + cuanto);
      }
      if (x is Rango && suya(x.a)) {
        final i = de(x.a), j = de(x.b);
        if (cuanto > 0) {
          // Una fila nueva justo debajo de lo que se suma también se suma.
          final crece = j >= en || (alarga && j == en - 1 && j > i);
          return Rango(
              a(x.a, i >= en ? i + cuanto : i), a(x.b, crece ? j + cuanto : j));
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
    (int, int)? tramo(int a, int b) {
      if (cuanto > 0) {
        return (a >= en ? a + cuanto : a, b >= en ? b + cuanto : b);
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

  Hoja _cambiado(List<List<String>> r, bool deFilas, int en, int cuanto) {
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
    Set<int> sueltas(Set<int> s) => {
          for (final x in s)
            if (_pasa(x, en, cuanto) case final v?) v
        };
    Zona? z(Zona? x) => x == null ? null : _zonaTras(x, deFilas, en, cuanto);
    final fijas = deFilas ? filasFijas : columnasFijas;
    final int nuevas =
        en < fijas ? math.max(0, fijas + math.max(cuanto, en - fijas)) : fijas;
    return con(
        celdas: r,
        formatos: porCelda(formatos),
        notas: porCelda(notas),
        listas: porCelda(listas),
        anchos: deFilas ? anchos : porLinea(anchos),
        altos: deFilas ? porLinea(altos) : altos,
        filasOcultas: deFilas ? sueltas(filasOcultas) : filasOcultas,
        columnasOcultas: deFilas ? columnasOcultas : sueltas(columnasOcultas),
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
    final r = [
      for (final f in celdas)
        [for (final c in f) mueve(c, deFilas, en, cuantas, alarga: deFilas)]
    ];
    if (deFilas) {
      r.insertAll(en, [
        for (var i = 0; i < cuantas; i++)
          List.filled(columnas, '', growable: true)
      ]);
      // Las columnas calculadas siguen calculándose en la fila nueva.
      for (var c = 0; en >= 2 && c < columnas; c++) {
        final n = nodo(en - 1, c);
        if (n == null ||
            n.dentro.any((x) =>
                x is Rango ||
                x is Ref && !x.filaFija && x.fila != en - 1 ||
                x is Ref && x.hoja != null)) {
          continue;
        }
        for (var i = 0; i < cuantas; i++) {
          r[en + i][c] =
              '=${n.cambia((x) => x is Ref && !x.filaFija ? x.en(en + i, x.columna) : x).escrita(ingles: false)}';
        }
      }
    } else {
      for (final f in r) {
        f.insertAll(en, List.filled(cuantas, ''));
      }
    }
    var h = _cambiado(r, deFilas, en, cuantas);
    // La nueva se ve como la de antes, salvo si la de antes es la cabecera.
    if (en > (deFilas ? 1 : 0)) {
      final m = {...h.formatos};
      for (var i = 0; i < cuantas; i++) {
        for (var k = 0; k < (deFilas ? columnas : h.filas); k++) {
          final de = deFilas ? clave(en - 1, k) : clave(k, en - 1);
          if (h.formatos[de] case final fo?) {
            m[deFilas ? clave(en + i, k) : clave(k, en + i)] = fo;
          }
        }
      }
      h = h.con(formatos: m);
    }
    return h;
  }

  Hoja quita(bool deFilas, int en, [int cuantas = 1]) {
    if (cuantas >= (deFilas ? filas : columnas)) return this;
    return _cambiado([
      for (final (i, r) in celdas.indexed)
        if (!deFilas || i < en || i >= en + cuantas)
          [
            for (final (j, t) in r.indexed)
              if (deFilas || j < en || j >= en + cuantas)
                mueve(t, deFilas, en, -cuantas)
          ]
    ], deFilas, en, -cuantas);
  }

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
