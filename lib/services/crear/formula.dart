// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/formula.dart
//
// Las fórmulas de la hoja de cálculo. Se leen en español o en inglés, con coma o
// con punto; se calculan aquí y se escriben como las espera el formato XLSX.

import 'dart:math' as math;

class ErrorHoja {
  final String texto;
  const ErrorHoja(this.texto);
  static const division = ErrorHoja('#¡DIV/0!'),
      valor = ErrorHoja('#¡VALOR!'),
      ref = ErrorHoja('#¡REF!');
  static const ciclo = ErrorHoja('#CICLO'),
      num = ErrorHoja('#¡NUM!'),
      formula = ErrorHoja('#FÓRMULA');
  @override
  String toString() => texto;
}

const maxFilasHoja = 2000, maxColumnasHoja = 60;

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

const _funciones = <String, String>{
  'SUMA': 'SUM', 'PROMEDIO': 'AVERAGE', 'MIN': 'MIN', 'MAX': 'MAX',
  'CONTAR': 'COUNT', 'CONTARA': 'COUNTA', //
  'SI': 'IF', 'Y': 'AND', 'O': 'OR', 'NO': 'NOT', 'REDONDEAR': 'ROUND',
  'ABS': 'ABS', 'RAIZ': 'SQRT',
  'SUMAR.SI': 'SUMIF', 'CONTAR.SI': 'COUNTIF', 'ENTERO': 'INT',
  'RESIDUO': 'MOD', 'POTENCIA': 'POWER',
  'PRODUCTO': 'PRODUCT', 'SI.ERROR': 'IFERROR', 'MEDIANA': 'MEDIAN',
  'CONCATENAR': 'CONCATENATE',
};
final _aEspanol = {for (final e in _funciones.entries) e.value: e.key};

/// Funciones que se entienden, para la ayuda.
Iterable<String> get funcionesHoja => _funciones.keys;

typedef Lector = Object? Function(int fila, int columna);

abstract class Nodo {
  const Nodo();
  Object? valor(Lector celda);

  /// En inglés es como se guarda en el archivo; en español, como se ve.
  String escrita({required bool ingles});

  /// La misma fórmula con las referencias cambiadas por [f].
  Nodo cambia(Nodo Function(Nodo) f) => f(this);
  Iterable<Nodo> get dentro => [this];

  /// Lee una fórmula, con o sin «=». `null` si no se entiende.
  static Nodo? lee(String s) {
    try {
      final l = _Lectura(s.trim().replaceFirst(RegExp('^='), ''));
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
      String s => leerNumero(s)?.valor,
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
        ErrorHoja e => ingles ? '#REF!' : e.texto,
        _ => '"${'$v'.replaceAll('"', '""')}"',
      };
}

class Ref extends Nodo {
  final int fila, columna;
  final bool filaFija, columnaFija;
  const Ref(this.fila, this.columna,
      {this.filaFija = false, this.columnaFija = false});
  Ref en(int f, int c) =>
      Ref(f, c, filaFija: filaFija, columnaFija: columnaFija);
  @override
  Object? valor(Lector celda) => celda(fila, columna);
  @override
  String escrita({required bool ingles}) =>
      '${columnaFija ? r'$' : ''}${letraColumna(columna)}${filaFija ? r'$' : ''}${fila + 1}';
}

class Rango extends Nodo {
  final Ref a, b;
  const Rango(this.a, this.b);
  List<Object?> valores(Lector celda) {
    final r = <Object?>[];
    // «A1:ZZ999999» se puede escribir, pero la hoja no llega tan lejos.
    final f1 = math.min(math.max(a.fila, b.fila), maxFilasHoja - 1);
    final c1 = math.min(math.max(a.columna, b.columna), maxColumnasHoja - 1);
    for (var f = math.min(a.fila, b.fila); f <= f1; f++) {
      for (var c = math.min(a.columna, b.columna); c <= c1; c++) {
        r.add(celda(f, c));
      }
    }
    return r;
  }

  @override
  Object? valor(Lector celda) => ErrorHoja.valor;
  @override
  String escrita({required bool ingles}) =>
      '${a.escrita(ingles: ingles)}:${b.escrita(ingles: ingles)}';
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
    final n = numeroDe(x), m = numeroDe(y);
    if (const {'=', '<>', '<', '>', '<=', '>='}.contains(op)) {
      final c = n != null && m != null
          ? n.compareTo(m)
          : textoDe(x).toLowerCase().compareTo(textoDe(y).toLowerCase());
      return switch (op) {
        '=' => c == 0,
        '<>' => c != 0,
        '<' => c < 0,
        '>' => c > 0,
        '<=' => c <= 0,
        _ => c >= 0
      };
    }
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
      '${ingles ? nombre : _aEspanol[nombre]}(${args.map((a) => a.escrita(ingles: ingles)).join(ingles ? ',' : '; ')})';
  @override
  Nodo cambia(Nodo Function(Nodo) f) =>
      Funcion(nombre, [for (final a in args) a.cambia(f)]);
  @override
  Iterable<Nodo> get dentro => args.expand((a) => a.dentro).followedBy([this]);

  static bool Function(Object?) _criterio(Object? c) {
    final m = RegExp(r'^(<=|>=|<>|<|>|=)?(.*)$', dotAll: true)
        .firstMatch(textoDe(c))!;
    final contra = Fijo(leerNumero(m[2]!)?.valor ?? m[2]!);
    final op = m[1] ?? '=';
    return (v) =>
        v != null &&
        v is! ErrorHoja &&
        Cuenta(op, Fijo(v), contra).valor((_, __) => null) == true;
  }

  @override
  Object? valor(Lector celda) {
    Object? uno(int i) => i < args.length ? args[i].valor(celda) : null;
    double? num(int i) => numeroDe(uno(i));
    switch (nombre) {
      case 'IF':
        final c = uno(0);
        if (c is ErrorHoja) return c;
        final n = numeroDe(c);
        if (n == null) return ErrorHoja.valor;
        return n != 0 ? uno(1) : (args.length > 2 ? uno(2) : false);
      case 'IFERROR':
        final v = uno(0);
        return v is ErrorHoja ? uno(1) : v;
      case 'SUMIF' || 'COUNTIF':
        final r = args.firstOrNull;
        if (r is! Rango || args.length < 2) return ErrorHoja.valor;
        final cumple = _criterio(uno(1));
        final donde = r.valores(celda);
        if (nombre == 'COUNTIF') return donde.where(cumple).length.toDouble();
        final q = args.length > 2 ? args[2] : r;
        if (q is! Rango) return ErrorHoja.valor;
        final suma = q.valores(celda);
        var t = 0.0;
        for (var i = 0; i < donde.length && i < suma.length; i++) {
          if (!cumple(donde[i])) continue;
          if (suma[i] is ErrorHoja) return suma[i];
          if (suma[i] is double) t += suma[i]! as double;
        }
        return t;
    }
    // Las demás trabajan con todo lo que se les da. En un rango, el texto no cuenta.
    final v = <Object?>[];
    final sueltos = <Object?>[];
    for (final a in args) {
      if (a is Rango) {
        v.addAll(a.valores(celda));
      } else {
        final x = a.valor(celda);
        sueltos.add(x);
        v.add(x is String ? numeroDe(x) ?? x : x);
      }
    }
    if (nombre == 'COUNT') return v.whereType<double>().length.toDouble();
    if (nombre == 'COUNTA') {
      return v.where((x) => x != null && x != '').length.toDouble();
    }
    if (v.whereType<ErrorHoja>().firstOrNull case final e?) return e;
    if (nombre == 'CONCATENATE') return v.map(textoDe).join();
    if (nombre == 'AND') return v.every((x) => (numeroDe(x) ?? 0) != 0);
    if (nombre == 'OR') return v.any((x) => (numeroDe(x) ?? 0) != 0);
    if (sueltos.any((x) => numeroDe(x) == null)) return ErrorHoja.valor;
    const listas = {'SUM', 'PRODUCT', 'AVERAGE', 'MIN', 'MAX', 'MEDIAN'};
    if (!listas.contains(nombre) &&
        (args.isEmpty || args.any((a) => a is Rango))) {
      return ErrorHoja.valor;
    }
    final n = v.whereType<double>().toList();
    double r;
    switch (nombre) {
      case 'SUM':
        r = n.fold(0, (a, b) => a + b);
      case 'PRODUCT':
        r = n.isEmpty ? 0 : n.fold(1, (a, b) => a * b);
      case 'AVERAGE':
        if (n.isEmpty) return ErrorHoja.division;
        r = n.fold(0.0, (a, b) => a + b) / n.length;
      case 'MIN':
        r = n.isEmpty ? 0 : n.reduce(math.min);
      case 'MAX':
        r = n.isEmpty ? 0 : n.reduce(math.max);
      case 'MEDIAN':
        if (n.isEmpty) return ErrorHoja.num;
        n.sort();
        r = n.length.isOdd
            ? n[n.length ~/ 2]
            : (n[n.length ~/ 2 - 1] + n[n.length ~/ 2]) / 2;
      case 'NOT':
        return num(0) == 0;
      case 'ABS':
        r = num(0)!.abs();
      case 'SQRT':
        r = num(0)! < 0 ? double.nan : math.sqrt(num(0)!);
      case 'INT':
        r = num(0)!.floorToDouble();
      case 'MOD':
        if (num(1) == 0) return ErrorHoja.division;
        r = num(0)! - num(1)! * (num(0)! / num(1)!).floorToDouble();
      case 'POWER':
        r = math.pow(num(0)!, num(1)!).toDouble();
      case 'ROUND':
        final k = math.pow(10, num(1)!).toDouble(), x = num(0)! * k;
        // 1,005 × 100 da 100,49999…: se corrige antes de redondear.
        r = double.parse(x.toStringAsPrecision(14)).roundToDouble() / k;
      default:
        return ErrorHoja.formula;
    }
    return r.isFinite ? r : ErrorHoja.num;
  }
}

class _Lectura {
  final String s;
  int i = 0;
  int _enFuncion = 0;
  var _hondo = 0;
  late final _puntoYComa = s.contains(';');
  _Lectura(this.s) {
    if (s.length > 4000) throw const FormatException();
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
      RegExp(r'(\$?)([A-Za-z]{1,3})(\$?)([1-9]\d{0,5})(?![\w(.])');
  Ref? _referencia() {
    final m = _casa(_ref);
    return m == null
        ? null
        : Ref(int.parse(m[4]!) - 1, columnaDe(m[2]!),
            filaFija: m[3] != '', columnaFija: m[1] != '');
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
    // Dentro de una función, la coma separa; fuera, o si se separa con «;», es decimal.
    final coma = _enFuncion == 0 || _puntoYComa;
    if (_casa(RegExp(coma ? r'\d+(?:[.,]\d+)?' : r'\d+(?:\.\d+)?'))
        case final m?) {
      return Fijo(double.parse(m[0]!.replaceFirst(',', '.')));
    }
    if (_referencia() case final a?) {
      if (!_hay(':')) return a;
      final b = _referencia();
      if (b == null) throw const FormatException();
      return Rango(a, b);
    }
    if (_casa(RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ_][\wÁÉÍÓÚÑáéíóúñ.]*'))
        case final m?) {
      var n = m[0]!
          .toUpperCase()
          .replaceFirst('_XLFN.', '')
          .replaceAll('Í', 'I')
          .replaceAll('Á', 'A');
      if (n == 'VERDADERO' || n == 'TRUE') return const Fijo(true);
      if (n == 'FALSO' || n == 'FALSE') return const Fijo(false);
      n = _funciones[n] ??
          (_aEspanol.containsKey(n) ? n : throw const FormatException());
      if (!_hay('(')) throw const FormatException();
      final args = <Nodo>[];
      _enFuncion++;
      if (!_hay(')')) {
        do {
          args.add(expresion());
        } while (_hay(';') || _hay(','));
        if (!_hay(')')) throw const FormatException();
      }
      _enFuncion--;
      return Funcion(n, args);
    }
    throw const FormatException();
  }
}
