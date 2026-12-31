// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/formula.dart
//
// Las fórmulas de la hoja de cálculo. Se leen en español o en inglés, con coma o
// con punto; se calculan aquí y se escriben como las espera el formato XLSX.

import 'dart:math' as math;

import 'formato_numero.dart';
import 'funciones.dart';

class ErrorHoja {
  final String texto;

  /// Como se guarda en el archivo.
  final String clave;
  const ErrorHoja(this.texto, this.clave);
  static const division = ErrorHoja('#¡DIV/0!', '#DIV/0!'),
      valor = ErrorHoja('#¡VALOR!', '#VALUE!'),
      ref = ErrorHoja('#¡REF!', '#REF!');
  static const ciclo = ErrorHoja('#CICLO', '#REF!'),
      num = ErrorHoja('#¡NUM!', '#NUM!'),
      nd = ErrorHoja('#N/D', '#N/A'),
      formula = ErrorHoja('#FÓRMULA', '#NAME?');
  @override
  String toString() => texto;
}

/// Lo que mide una hoja.
const maxFilasHoja = 20000, maxColumnasHoja = 256;

/// Lo que puede citar un archivo. Más allá de la hoja no hay nada, pero una fórmula
/// que lo nombra se entiende: `A1:A1048576` es la columna entera.
const maxFilasArchivo = 1048576, maxColumnasArchivo = 16384;

String letraColumna(int c) {
  var r = '';
  for (c++; c > 0; c = (c - 1) ~/ 26) {
    r = String.fromCharCode(65 + (c - 1) % 26) + r;
  }
  return r;
}

/// «BC» → 54.
int columnaDe(String letras) =>
    letras.toUpperCase().codeUnits.fold(0, (n, u) => n * 26 + u - 64) - 1;

/// Un número escrito a mano: «1.234,50 €», «12.5», «20 %». `null` si es texto.
({double valor, String unidad})? leerNumero(String s) {
  final m = RegExp(r'^([€$£]?)\s*([-+]?)\s*([€$£]?)\s*(\d[\d.,]*)\s*([€$£%]?)$')
      .firstMatch(s.trim());
  if (m == null) return null;
  var n = m[4]!;
  // «007» o un código postal no son cantidades.
  if (RegExp(r'^0\d').hasMatch(n)) return null;
  final coma = n.lastIndexOf(','), punto = n.lastIndexOf('.');
  if (coma >= 0 && punto >= 0) {
    n = coma > punto
        ? n.replaceAll('.', '').replaceFirst(',', '.')
        : n.replaceAll(',', '');
  } else if (coma >= 0) {
    n = ','.allMatches(n).length > 1
        ? n.replaceAll(',', '')
        : n.replaceFirst(',', '.');
  } else if (RegExp(r'^[1-9]\d{0,2}(\.\d{3})+$').hasMatch(n)) {
    n = n.replaceAll('.', '');
  }
  final v = double.tryParse(n);
  if (v == null) return null;
  final unidad =
      [m[1]!, m[3]!, m[5]!].firstWhere((u) => u.isNotEmpty, orElse: () => '');
  final con = m[2] == '-' ? -v : v;
  return (valor: unidad == '%' ? con / 100 : con, unidad: unidad);
}

/// Como se escribe un número aquí: «1.234,5».
String escribirNumero(double v, {String unidad = ''}) {
  if (unidad == '%') v *= 100;
  final fijo = '€\$£'.contains(unidad) && unidad.isNotEmpty;
  // 5,5 × 1,21 da 6,65499999…: sin esto se vería 6,65.
  if (v.isFinite) v = double.parse(v.toStringAsPrecision(14));
  var s = v.abs() >= 1e15
      ? v.toStringAsExponential(6)
      : v.toStringAsFixed(fijo ? 2 : 4);
  if (!fijo && s.contains('.') && !s.contains('e')) {
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  if (s == '-0' || s == '-0.00') s = s.substring(1);
  final p = s.split('.');
  if (p[0].replaceFirst('-', '').length > 4 && !s.contains('e')) {
    p[0] = p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  }
  return '${p.join(',')}${unidad.isEmpty ? '' : ' $unidad'}';
}

/// Lee una celda. [hoja]: el nombre de otra hoja, o la misma si falta.
abstract interface class Lector {
  Object? call(int fila, int columna, [String? hoja]);

  /// Cuántas filas y columnas tienen algo.
  (int, int) hasta([String? hoja]);

  /// Las celdas con algo entre esas dos, por filas.
  Iterable<(int, int, Object?)> llenas(int f1, int c1, int f2, int c2,
      [String? hoja]);
}

abstract class Nodo {
  const Nodo();
  Object? valor(Lector celda);

  /// En inglés es como se guarda en el archivo; en español, como se ve.
  String escrita({required bool ingles});

  /// La misma fórmula con las referencias cambiadas por [f].
  Nodo cambia(Nodo Function(Nodo) f) => f(this);
  Iterable<Nodo> get dentro => [this];

  /// Lee una fórmula, con o sin «=». `null` si no se entiende. Con [ingles],
  /// como va en el archivo: la coma siempre separa.
  static Nodo? lee(String s, {bool ingles = false}) {
    try {
      final l =
          _Lectura(s.trim().replaceFirst(RegExp('^='), ''), ingles: ingles);
      final n = l.expresion();
      l.blanco();
      return l.i == l.s.length ? n : null;
    } on FormatException {
      return null;
    }
  }
}

double? numeroDe(Object? v) => switch (v) {
      null => 0,
      double d => d,
      bool b => b ? 1 : 0,
      String s => leerNumero(s)?.valor ?? leerFecha(s)?.valor,
      _ => null,
    };

String textoDe(Object? v) => switch (v) {
      null => '',
      double d => escribirNumero(d),
      bool b => b ? 'VERDADERO' : 'FALSO',
      _ => '$v',
    };

class Fijo extends Nodo {
  final Object v;
  const Fijo(this.v);
  @override
  Object? valor(Lector celda) => v;
  @override
  String escrita({required bool ingles}) => switch (v) {
        double d => () {
            final s = d == d.roundToDouble() && d.abs() < 1e15
                ? d.toInt().toString()
                : '$d';
            return ingles ? s : s.replaceFirst('.', ',');
          }(),
        bool b => ingles ? (b ? 'TRUE' : 'FALSE') : (b ? 'VERDADERO' : 'FALSO'),
        ErrorHoja e =>
          ingles ? (e == ErrorHoja.nd ? '#N/A' : '#REF!') : e.texto,
        _ => '"${'$v'.replaceAll('"', '""')}"',
      };
}

class Ref extends Nodo {
  final int fila, columna;
  final bool filaFija, columnaFija;

  /// Otra hoja del mismo libro.
  final String? hoja;
  const Ref(this.fila, this.columna,
      {this.filaFija = false, this.columnaFija = false, this.hoja});
  Ref en(int f, int c) =>
      Ref(f, c, filaFija: filaFija, columnaFija: columnaFija, hoja: hoja);
  Ref deHoja(String? h) =>
      Ref(fila, columna, filaFija: filaFija, columnaFija: columnaFija, hoja: h);
  static String prefijo(String? h) => h == null
      ? ''
      : RegExp(r'^[A-Za-zÁÉÍÓÚÑáéíóúñ_][\wÁÉÍÓÚÑáéíóúñ]*$').hasMatch(h) &&
              !RegExp(r'^[A-Za-z]{1,3}\d+$').hasMatch(h)
          ? '$h!'
          : "'${h.replaceAll("'", "''")}'!";
  @override
  Object? valor(Lector celda) => celda(fila, columna, hoja);
  @override
  String escrita({required bool ingles}) => '${prefijo(hoja)}$_sitio';
  String get _sitio =>
      '${columnaFija ? r'$' : ''}${letraColumna(columna)}${filaFija ? r'$' : ''}${fila + 1}';
}

class Rango extends Nodo {
  final Ref a, b;
  const Rango(this.a, this.b);
  int get alto => (b.fila - a.fila).abs() + 1;
  int get ancho => (b.columna - a.columna).abs() + 1;
  int get fila => math.min(a.fila, b.fila);
  int get columna => math.min(a.columna, b.columna);
  int get celdas => alto * ancho;
  bool get _columnas =>
      a.filaFija && b.filaFija && a.fila == 0 && b.fila == maxFilasHoja - 1;
  bool get _filas =>
      a.columnaFija &&
      b.columnaFija &&
      a.columna == 0 &&
      b.columna == maxColumnasHoja - 1;

  /// Todos, por filas. Las filas vacías del final no van: en «A:A» son casi todas.
  List<Object?> valores(Lector celda) {
    final r = <Object?>[];
    final f1 = math.min(fila + alto, celda.hasta(a.hoja).$1) - 1;
    final c1 = columna + ancho - 1;
    for (var f = fila; f <= f1; f++) {
      for (var c = columna; c <= c1; c++) {
        r.add(celda(f, c, a.hoja));
      }
    }
    return r;
  }

  /// Solo los de las celdas con algo.
  Iterable<Object?> llenos(Lector celda) => celda
      .llenas(fila, columna, fila + alto - 1, columna + ancho - 1, a.hoja)
      .map((x) => x.$3);

  @override
  Object? valor(Lector celda) => ErrorHoja.valor;
  @override
  String escrita({required bool ingles}) {
    if (_columnas) {
      String l(Ref r) =>
          '${r.columnaFija ? r'$' : ''}${letraColumna(r.columna)}';
      return '${Ref.prefijo(a.hoja)}${l(a)}:${l(b)}';
    }
    if (_filas) {
      String l(Ref r) => '${r.filaFija ? r'$' : ''}${r.fila + 1}';
      return '${Ref.prefijo(a.hoja)}${l(a)}:${l(b)}';
    }
    return '${a.escrita(ingles: ingles)}:${b._sitio}';
  }
}

class Entre extends Nodo {
  final Nodo n;
  const Entre(this.n);
  @override
  Object? valor(Lector celda) => n.valor(celda);
  @override
  String escrita({required bool ingles}) => '(${n.escrita(ingles: ingles)})';
  @override
  Nodo cambia(Nodo Function(Nodo) f) => Entre(n.cambia(f));
  @override
  Iterable<Nodo> get dentro => n.dentro;
}

class Signo extends Nodo {
  final Nodo n;
  final String que;
  const Signo(this.que, this.n);
  @override
  Object? valor(Lector celda) {
    final v = n.valor(celda);
    if (v is ErrorHoja) return v;
    final x = numeroDe(v);
    return x == null
        ? ErrorHoja.valor
        : que == '%'
            ? x / 100
            : que == '-'
                ? -x
                : x;
  }

  @override
  String escrita({required bool ingles}) => que == '%'
      ? '${n.escrita(ingles: ingles)}%'
      : '$que${n.escrita(ingles: ingles)}';
  @override
  Nodo cambia(Nodo Function(Nodo) f) => Signo(que, n.cambia(f));
  @override
  Iterable<Nodo> get dentro => n.dentro;
}

class Cuenta extends Nodo {
  final String op;
  final Nodo a, b;
  const Cuenta(this.op, this.a, this.b);
  @override
  Object? valor(Lector celda) {
    final x = a.valor(celda), y = b.valor(celda);
    if (x is ErrorHoja) return x;
    if (y is ErrorHoja) return y;
    if (op == '&') return textoDe(x) + textoDe(y);
    if (const {'=', '<>', '<', '>', '<=', '>='}.contains(op)) {
      // Una celda vacía vale 0 junto a un número, y nada junto a un texto.
      Object? frente(Object? v, Object? otro) =>
          v ?? switch (otro) { String _ => '', bool _ => false, _ => 0.0 };
      final c = comparaValores(frente(x, y), frente(y, x));
      return switch (op) {
        '=' => c == 0,
        '<>' => c != 0,
        '<' => c < 0,
        '>' => c > 0,
        '<=' => c <= 0,
        _ => c >= 0
      };
    }
    final n = numeroDe(x), m = numeroDe(y);
    if (n == null || m == null) return ErrorHoja.valor;
    if (op == '/' && m == 0) return ErrorHoja.division;
    final r = switch (op) {
      '+' => n + m,
      '-' => n - m,
      '*' => n * m,
      '/' => n / m,
      _ => math.pow(n, m).toDouble()
    };
    return r.isFinite ? r : ErrorHoja.num;
  }

  @override
  String escrita({required bool ingles}) {
    final o = op == '^' ? op : ' $op ';
    return '${a.escrita(ingles: ingles)}$o${b.escrita(ingles: ingles)}';
  }

  @override
  Nodo cambia(Nodo Function(Nodo) f) => Cuenta(op, a.cambia(f), b.cambia(f));
  @override
  Iterable<Nodo> get dentro => a.dentro.followedBy(b.dentro);
}

class Funcion extends Nodo {
  /// Nombre en inglés.
  final String nombre;
  final List<Nodo> args;
  const Funcion(this.nombre, this.args);

  @override
  String escrita({required bool ingles}) =>
      '${ingles ? '${funciones[nombre]!.nueva ? '_xlfn.' : ''}$nombre' : funciones[nombre]!.es}(${args.map((a) => a.escrita(ingles: ingles)).join(ingles ? ',' : '; ')})';
  @override
  Nodo cambia(Nodo Function(Nodo) f) =>
      Funcion(nombre, [for (final a in args) a.cambia(f)]);
  @override
  Iterable<Nodo> get dentro => args.expand((a) => a.dentro).followedBy([this]);

  @override
  Object? valor(Lector celda) => llamar(nombre, args, celda);
}

class _Lectura {
  final String s;
  int i = 0;
  final bool ingles;
  int _enFuncion = 0;
  var _hondo = 0;
  late final _comaDecimal = !ingles && _esDecimal();
  _Lectura(this.s, {this.ingles = false}) {
    if (s.length > 8000) throw const FormatException();
  }

  /// Si la coma que va entre dos cifras, dentro de una función, es decimal:
  /// `RAIZ(2,5)`. No lo es si en la fórmula hay otra que separa o un nombre inglés.
  bool _esDecimal() {
    final t = s.replaceAll(RegExp('"[^"]*"|\'[^\']*\''), '_');
    if (t.contains(';')) return true;
    for (final m in RegExp(r'([A-Za-z][A-Za-z0-9.]*)\s*\(').allMatches(t)) {
      final n = m[1]!.toUpperCase();
      if (funciones[n] case final f? when f.es != n && aIngles[n] == null) {
        return false;
      }
    }
    return !t
        .replaceAll(RegExp(r'(?<![\w$.,])\d+,\d+(?![\w.,])'), '')
        .contains(',');
  }

  void blanco() {
    while (i < s.length && s[i].trim().isEmpty) {
      i++;
    }
  }

  bool _hay(String t) {
    blanco();
    if (!s.startsWith(t, i)) return false;
    i += t.length;
    return true;
  }

  Match? _casa(RegExp r) {
    blanco();
    final m = r.matchAsPrefix(s, i);
    if (m != null) i = m.end;
    return m;
  }

  Nodo expresion() {
    if (++_hondo > 60) throw const FormatException();
    var a = _union();
    for (Match? m; (m = _casa(RegExp('<=|>=|<>|=|<|>'))) != null;) {
      a = Cuenta(m![0]!, a, _union());
    }
    _hondo--;
    return a;
  }

  Nodo _union() {
    var a = _suma();
    while (_hay('&')) {
      a = Cuenta('&', a, _suma());
    }
    return a;
  }

  Nodo _suma() {
    var a = _producto();
    for (Match? m; (m = _casa(RegExp('[-+−–]'))) != null;) {
      a = Cuenta(m![0] == '+' ? '+' : '-', a, _producto());
    }
    return a;
  }

  Nodo _producto() {
    var a = _potencia();
    for (Match? m; (m = _casa(RegExp('[*/×·÷]'))) != null;) {
      a = Cuenta('/÷'.contains(m![0]!) ? '/' : '*', a, _potencia());
    }
    return a;
  }

  Nodo _potencia() {
    var a = _signo();
    while (_hay('^')) {
      a = Cuenta('^', a, _signo());
    }
    return a;
  }

  Nodo _signo() {
    if (_casa(RegExp('[-+]')) case final m?) {
      if (++_hondo > 60) throw const FormatException();
      final n = _signo();
      _hondo--;
      return Signo(m[0]!, n);
    }
    var a = _atomo();
    while (_hay('%')) {
      a = Signo('%', a);
    }
    return a;
  }

  static final _ref =
      RegExp(r'(\$?)([A-Za-z]{1,3})(\$?)([1-9]\d{0,6})(?![\w(.])');
  Ref? _referencia() {
    final antes = i;
    final m = _casa(_ref);
    if (m == null) return null;
    final f = int.parse(m[4]!) - 1, c = columnaDe(m[2]!);
    if (f >= maxFilasArchivo || c >= maxColumnasArchivo) {
      i = antes;
      return null;
    }
    return Ref(f, c, filaFija: m[3] != '', columnaFija: m[1] != '');
  }

  static final _otra =
      RegExp(r"(?:'((?:[^']|'')+)'|([A-Za-zÁÉÍÓÚÑáéíóúñ_][\wÁÉÍÓÚÑáéíóúñ]*))!");

  /// Un argumento que falta: `SI(A1; ; 2)`.
  Nodo _argumento() {
    blanco();
    return i < s.length && ';,)'.contains(s[i]) ? const Fijo('') : expresion();
  }

  Nodo _atomo() {
    if (_hay('(')) {
      final antes = _enFuncion;
      _enFuncion = 0;
      final n = expresion();
      _enFuncion = antes;
      if (!_hay(')')) throw const FormatException();
      return Entre(n);
    }
    if (_casa(RegExp('"((?:[^"]|"")*)"')) case final m?) {
      return Fijo(m[1]!.replaceAll('""', '"'));
    }
    // Lo que deja una fila borrada.
    if (_casa(RegExp('#¡?REF!')) != null) return const Fijo(ErrorHoja.ref);
    if (_casa(RegExp('#N/[AD]')) != null) return const Fijo(ErrorHoja.nd);
    final otra = _casa(_otra);
    final h = otra?[1]?.replaceAll("''", "'") ?? otra?[2];
    // «2:5», filas enteras.
    if (_casa(RegExp(r'(\$?)([1-9]\d{0,6}):(\$?)([1-9]\d{0,6})(?![\w.])'))
        case final m?) {
      Ref lado(int en, int columna) => Ref(int.parse(m[en + 1]!) - 1, columna,
          filaFija: m[en] != '', columnaFija: true, hoja: h);
      final a = lado(1, 0), b = lado(3, maxColumnasHoja - 1);
      if (math.max(a.fila, b.fila) >= maxFilasHoja) {
        throw const FormatException();
      }
      return Rango(a, b);
    }
    if (otra != null && i < s.length && '0123456789'.contains(s[i])) {
      throw const FormatException();
    }
    // Fuera de una función, la coma solo puede ser decimal.
    final coma = _enFuncion == 0 ? !ingles : _comaDecimal;
    if (_casa(RegExp(coma ? r'\d+(?:[.,]\d+)?' : r'\d+(?:\.\d+)?'))
        case final m?) {
      return Fijo(double.parse(m[0]!.replaceFirst(',', '.')));
    }
    if (_referencia() case final a?) {
      if (!_hay(':')) return a.deHoja(h);
      final b = _referencia();
      if (b == null) throw const FormatException();
      // Hasta la última fila o columna del archivo: es la fila o la columna entera.
      final abajo = a.fila == 0 && b.fila == maxFilasArchivo - 1,
          lado = a.columna == 0 && b.columna == maxColumnasArchivo - 1;
      Ref r(Ref x, bool fin) => Ref(abajo && fin ? maxFilasHoja - 1 : x.fila,
          lado && fin ? maxColumnasHoja - 1 : x.columna,
          filaFija: abajo || x.filaFija,
          columnaFija: lado || x.columnaFija,
          hoja: h);
      return Rango(r(a, false), r(b, true));
    }
    // «A:C», columnas enteras.
    if (_casa(RegExp(r'(\$?)([A-Za-z]{1,3}):(\$?)([A-Za-z]{1,3})(?![\w(.])'))
        case final m?) {
      Ref lado(int en, int fila) => Ref(fila, columnaDe(m[en + 1]!),
          columnaFija: m[en] != '', filaFija: true, hoja: h);
      final a = lado(1, 0), b = lado(3, maxFilasHoja - 1);
      if (math.max(a.columna, b.columna) >= maxColumnasHoja) {
        throw const FormatException();
      }
      return Rango(a, b);
    }
    if (otra != null) throw const FormatException();
    if (_casa(RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ_][\wÁÉÍÓÚÑáéíóúñ.]*'))
        case final m?) {
      var n = m[0]!
          .toUpperCase()
          .replaceFirst('_XLFN.', '')
          .replaceAll('Á', 'A')
          .replaceAll('É', 'E')
          .replaceAll('Í', 'I')
          .replaceAll('Ó', 'O')
          .replaceAll('Ú', 'U');
      if (n == 'VERDADERO' || n == 'TRUE') {
        if (_hay('(') && !_hay(')')) throw const FormatException();
        return const Fijo(true);
      }
      if (n == 'FALSO' || n == 'FALSE') {
        if (_hay('(') && !_hay(')')) throw const FormatException();
        return const Fijo(false);
      }
      n = aIngles[n] ??
          (funciones.containsKey(n) ? n : throw const FormatException());
      if (!_hay('(')) throw const FormatException();
      final args = <Nodo>[];
      _enFuncion++;
      if (!_hay(')')) {
        do {
          args.add(_argumento());
        } while (_hay(';') || _hay(','));
        if (!_hay(')')) throw const FormatException();
      }
      _enFuncion--;
      return Funcion(n, args);
    }
    throw const FormatException();
  }
}
