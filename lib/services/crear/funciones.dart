// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/funciones.dart
//
// Las funciones de las hojas de cálculo: nombre en español, qué hacen y cuántos
// argumentos admiten. Es también lo que enseña el buscador de funciones del editor.

import 'dart:math' as math;

import 'formato_numero.dart';
import 'formula.dart';

typedef Def = ({
  String es,
  String grupo,
  String uso,
  String ayuda,
  int min,
  int max,

  /// Posterior al formato original: en el archivo lleva un prefijo.
  bool nueva
});

const _s = 'Cuentas', _e = 'Estadística', _l = 'Lógica', _t = 'Texto';
const _f = 'Fecha y hora', _b = 'Buscar', _i = 'Información', _d = 'Dinero';
const _n = 255;

Def _(String es, String grupo, String uso, String ayuda, int min, int max,
        [bool nueva = false]) =>
    (
      es: es,
      grupo: grupo,
      uso: uso,
      ayuda: ayuda,
      min: min,
      max: max,
      nueva: nueva
    );

/// Por su nombre en inglés, que es como van en el archivo.
final Map<String, Def> funciones = {
  'SUM': _('SUMA', _s, 'rango', 'Suma números.', 1, _n),
  'SUMIF': _('SUMAR.SI', _s, 'rango; condición; sumar',
      'Suma lo que cumple una condición.', 2, 3),
  'SUMIFS': _('SUMAR.SI.CONJUNTO', _s, 'sumar; rango; condición; …',
      'Suma lo que cumple varias condiciones.', 3, _n),
  'SUMPRODUCT': _('SUMAPRODUCTO', _s, 'rango; rango',
      'Multiplica fila a fila y suma.', 1, _n),
  'SUMSQ': _('SUMA.CUADRADOS', _s, 'rango', 'Suma los cuadrados.', 1, _n),
  'SUBTOTAL': _('SUBTOTALES', _s, 'operación; rango',
      '9 suma, 1 promedio, 2 cuenta, 4 máximo, 5 mínimo.', 2, _n),
  'PRODUCT': _('PRODUCTO', _s, 'rango', 'Multiplica números.', 1, _n),
  'QUOTIENT':
      _('COCIENTE', _s, 'número; divisor', 'División sin decimales.', 2, 2),
  'MOD': _('RESIDUO', _s, 'número; divisor', 'Lo que sobra al dividir.', 2, 2),
  'POWER':
      _('POTENCIA', _s, 'número; exponente', 'Eleva a una potencia.', 2, 2),
  'SQRT': _('RAIZ', _s, 'número', 'Raíz cuadrada.', 1, 1),
  'ABS': _('ABS', _s, 'número', 'Quita el signo.', 1, 1),
  'SIGN': _('SIGNO', _s, 'número', '1, 0 o -1.', 1, 1),
  'ROUND': _('REDONDEAR', _s, 'número; decimales', 'Redondea.', 1, 2),
  'ROUNDUP': _(
      'REDONDEAR.MAS', _s, 'número; decimales', 'Redondea hacia arriba.', 1, 2),
  'ROUNDDOWN': _('REDONDEAR.MENOS', _s, 'número; decimales',
      'Redondea hacia abajo.', 1, 2),
  'MROUND': _('REDOND.MULT', _s, 'número; múltiplo',
      'Redondea al múltiplo más cercano.', 2, 2),
  'CEILING': _('MULTIPLO.SUPERIOR', _s, 'número; múltiplo',
      'Sube al múltiplo siguiente.', 1, 2),
  'FLOOR': _('MULTIPLO.INFERIOR', _s, 'número; múltiplo',
      'Baja al múltiplo anterior.', 1, 2),
  'INT': _('ENTERO', _s, 'número', 'Baja al entero.', 1, 1),
  'TRUNC': _('TRUNCAR', _s, 'número; decimales', 'Corta los decimales.', 1, 2),
  'EVEN': _('REDONDEA.PAR', _s, 'número', 'Sube al par siguiente.', 1, 1),
  'ODD': _('REDONDEA.IMPAR', _s, 'número', 'Sube al impar siguiente.', 1, 1),
  'EXP': _('EXP', _s, 'número', 'e elevado al número.', 1, 1),
  'LN': _('LN', _s, 'número', 'Logaritmo natural.', 1, 1),
  'LOG':
      _('LOG', _s, 'número; base', 'Logaritmo (base 10 si no se dice).', 1, 2),
  'LOG10': _('LOG10', _s, 'número', 'Logaritmo en base 10.', 1, 1),
  'PI': _('PI', _s, '', '3,14159…', 0, 0),
  'SIN': _('SENO', _s, 'radianes', 'Seno.', 1, 1),
  'COS': _('COS', _s, 'radianes', 'Coseno.', 1, 1),
  'TAN': _('TAN', _s, 'radianes', 'Tangente.', 1, 1),
  'ASIN': _('ASENO', _s, 'número', 'Arcoseno.', 1, 1),
  'ACOS': _('ACOS', _s, 'número', 'Arcocoseno.', 1, 1),
  'ATAN': _('ATAN', _s, 'número', 'Arcotangente.', 1, 1),
  'RADIANS': _('RADIANES', _s, 'grados', 'Grados a radianes.', 1, 1),
  'DEGREES': _('GRADOS', _s, 'radianes', 'Radianes a grados.', 1, 1),
  'FACT': _('FACT', _s, 'número', 'Factorial.', 1, 1),
  'COMBIN':
      _('COMBINAT', _s, 'total; elegidos', 'Combinaciones posibles.', 2, 2),
  'GCD': _('M.C.D', _s, 'números', 'Máximo común divisor.', 1, _n),
  'LCM': _('M.C.M', _s, 'números', 'Mínimo común múltiplo.', 1, _n),
  'RAND': _('ALEATORIO', _s, '', 'Un número al azar entre 0 y 1.', 0, 0),
  'RANDBETWEEN':
      _('ALEATORIO.ENTRE', _s, 'desde; hasta', 'Un entero al azar.', 2, 2),
  'ROMAN': _('NUMERO.ROMANO', _s, 'número', 'En números romanos.', 1, 1),
  // Estadística
  'AVERAGE': _('PROMEDIO', _e, 'rango', 'La media.', 1, _n),
  'AVERAGEIF': _('PROMEDIO.SI', _e, 'rango; condición; promediar',
      'Media de lo que cumple una condición.', 2, 3),
  'AVERAGEIFS': _('PROMEDIO.SI.CONJUNTO', _e, 'promediar; rango; condición; …',
      'Media con varias condiciones.', 3, _n),
  'MIN': _('MIN', _e, 'rango', 'El menor.', 1, _n),
  'MAX': _('MAX', _e, 'rango', 'El mayor.', 1, _n),
  'MINIFS': _('MIN.SI.CONJUNTO', _e, 'rango; rango; condición; …',
      'El menor de los que cumplen.', 3, _n, true),
  'MAXIFS': _('MAX.SI.CONJUNTO', _e, 'rango; rango; condición; …',
      'El mayor de los que cumplen.', 3, _n, true),
  'COUNT': _('CONTAR', _e, 'rango', 'Cuántos números hay.', 1, _n),
  'COUNTA': _('CONTARA', _e, 'rango', 'Cuántas celdas no están vacías.', 1, _n),
  'COUNTBLANK':
      _('CONTAR.BLANCO', _e, 'rango', 'Cuántas celdas están vacías.', 1, 1),
  'COUNTIF': _('CONTAR.SI', _e, 'rango; condición',
      'Cuántas cumplen una condición.', 2, 2),
  'COUNTIFS': _('CONTAR.SI.CONJUNTO', _e, 'rango; condición; …',
      'Cuántas cumplen varias condiciones.', 2, _n),
  'MEDIAN': _('MEDIANA', _e, 'rango', 'El del medio.', 1, _n),
  'MODE': _('MODA', _e, 'rango', 'El que más se repite.', 1, _n),
  'STDEV':
      _('DESVEST', _e, 'rango', 'Desviación típica de una muestra.', 1, _n),
  'STDEVP': _('DESVESTP', _e, 'rango', 'Desviación típica de todos.', 1, _n),
  'VAR': _('VAR', _e, 'rango', 'Varianza de una muestra.', 1, _n),
  'VARP': _('VARP', _e, 'rango', 'Varianza de todos.', 1, _n),
  'LARGE': _('K.ESIMO.MAYOR', _e, 'rango; puesto',
      'El segundo mayor, el tercero…', 2, 2),
  'SMALL': _('K.ESIMO.MENOR', _e, 'rango; puesto',
      'El segundo menor, el tercero…', 2, 2),
  'RANK':
      _('JERARQUIA', _e, 'número; rango; orden', 'El puesto que ocupa.', 2, 3),
  'PERCENTILE':
      _('PERCENTIL', _e, 'rango; de 0 a 1', 'El valor en ese percentil.', 2, 2),
  'QUARTILE':
      _('CUARTIL', _e, 'rango; de 0 a 4', 'El valor en ese cuartil.', 2, 2),
  'CORREL': _('COEF.DE.CORREL', _e, 'rango; rango',
      'Cuánto se parecen dos series.', 2, 2),
  'SLOPE': _('PENDIENTE', _e, 'rango y; rango x',
      'Pendiente de la recta de tendencia.', 2, 2),
  'INTERCEPT': _('INTERSECCION.EJE', _e, 'rango y; rango x',
      'Dónde corta la tendencia el eje.', 2, 2),
  'FORECAST': _('PRONOSTICO', _e, 'x; rango y; rango x',
      'Valor previsto por la tendencia.', 3, 3),
  // Lógica
  'IF': _(
      'SI', _l, 'condición; si sí; si no', 'Elige según una condición.', 2, 3),
  'IFS': _('SI.CONJUNTO', _l, 'condición; valor; …',
      'La primera condición que se cumpla.', 2, _n, true),
  'SWITCH': _('CAMBIAR', _l, 'valor; caso; resultado; …',
      'Elige según un valor.', 3, _n, true),
  'IFERROR':
      _('SI.ERROR', _l, 'cuenta; si falla', 'Qué poner si hay un error.', 2, 2),
  'IFNA': _('SI.ND', _l, 'cuenta; si no está', 'Qué poner si no se encuentra.',
      2, 2, true),
  'AND': _('Y', _l, 'condición; condición', 'Se cumplen todas.', 1, _n),
  'OR': _('O', _l, 'condición; condición', 'Se cumple alguna.', 1, _n),
  'XOR': _('XO', _l, 'condición; condición', 'Se cumple un número impar.', 1,
      _n, true),
  'NOT': _('NO', _l, 'condición', 'Lo contrario.', 1, 1),
  // Texto
  'CONCATENATE': _('CONCATENAR', _t, 'texto; texto', 'Une textos.', 1, _n),
  'CONCAT':
      _('CONCAT', _t, 'texto; texto', 'Une textos y rangos.', 1, _n, true),
  'TEXTJOIN': _('UNIRCADENAS', _t, 'separador; sin vacías; rango',
      'Une con un separador.', 3, _n, true),
  'LEFT': _('IZQUIERDA', _t, 'texto; cuántos', 'Las primeras letras.', 1, 2),
  'RIGHT': _('DERECHA', _t, 'texto; cuántos', 'Las últimas letras.', 1, 2),
  'MID': _('EXTRAE', _t, 'texto; desde; cuántos', 'Letras de en medio.', 3, 3),
  'LEN': _('LARGO', _t, 'texto', 'Cuántas letras tiene.', 1, 1),
  'UPPER': _('MAYUSC', _t, 'texto', 'En mayúsculas.', 1, 1),
  'LOWER': _('MINUSC', _t, 'texto', 'En minúsculas.', 1, 1),
  'PROPER': _('NOMPROPIO', _t, 'texto', 'Cada palabra con mayúscula.', 1, 1),
  'TRIM': _('ESPACIOS', _t, 'texto', 'Quita los espacios de más.', 1, 1),
  'SUBSTITUTE': _('SUSTITUIR', _t, 'texto; antes; después; cuál',
      'Cambia un texto por otro.', 3, 4),
  'REPLACE': _('REEMPLAZAR', _t, 'texto; desde; cuántos; nuevo',
      'Cambia letras por su posición.', 4, 4),
  'FIND': _(
      'ENCONTRAR', _t, 'buscado; texto; desde', 'En qué posición está.', 2, 3),
  'SEARCH': _('HALLAR', _t, 'buscado; texto; desde',
      'Igual, sin mirar mayúsculas.', 2, 3),
  'TEXT': _('TEXTO', _t, 'número; "formato"',
      'Un número escrito con un formato.', 2, 2),
  'VALUE': _('VALOR', _t, 'texto', 'Un texto como número.', 1, 1),
  'REPT': _('REPETIR', _t, 'texto; veces', 'Repite un texto.', 2, 2),
  'EXACT': _('IGUAL', _t, 'texto; texto', 'Son idénticos.', 2, 2),
  'CHAR': _('CARACTER', _t, 'código', 'La letra de un código.', 1, 1),
  'CODE': _('CODIGO', _t, 'texto', 'El código de una letra.', 1, 1),
  // Fecha y hora
  'TODAY': _('HOY', _f, '', 'La fecha de hoy.', 0, 0),
  'NOW': _('AHORA', _f, '', 'La fecha y la hora.', 0, 0),
  'DATE': _('FECHA', _f, 'año; mes; día', 'Una fecha.', 3, 3),
  'TIME': _('NSHORA', _f, 'hora; minuto; segundo', 'Una hora.', 3, 3),
  'DATEVALUE': _('FECHANUMERO', _f, 'texto', 'Un texto como fecha.', 1, 1),
  'YEAR': _('AÑO', _f, 'fecha', 'El año.', 1, 1),
  'MONTH': _('MES', _f, 'fecha', 'El mes, de 1 a 12.', 1, 1),
  'DAY': _('DIA', _f, 'fecha', 'El día del mes.', 1, 1),
  'HOUR': _('HORA', _f, 'hora', 'La hora.', 1, 1),
  'MINUTE': _('MINUTO', _f, 'hora', 'Los minutos.', 1, 1),
  'SECOND': _('SEGUNDO', _f, 'hora', 'Los segundos.', 1, 1),
  'WEEKDAY': _('DIASEM', _f, 'fecha; tipo',
      'El día de la semana. Con tipo 2, el lunes es 1.', 1, 2),
  'ISOWEEKNUM':
      _('ISO.NUM.DE.SEMANA', _f, 'fecha', 'El número de semana.', 1, 1, true),
  'EDATE': _(
      'FECHA.MES', _f, 'fecha; meses', 'La misma fecha, meses después.', 2, 2),
  'EOMONTH': _('FIN.MES', _f, 'fecha; meses', 'El último día del mes.', 2, 2),
  'DATEDIF': _('SIFECHA', _f, 'desde; hasta; "y", "m" o "d"',
      'Años, meses o días entre dos fechas.', 3, 3),
  'DAYS': _('DIAS', _f, 'hasta; desde', 'Días entre dos fechas.', 2, 2, true),
  'NETWORKDAYS': _('DIAS.LAB', _f, 'desde; hasta; festivos',
      'Días laborables entre dos fechas.', 2, 3),
  'WORKDAY': _('DIA.LAB', _f, 'desde; días; festivos',
      'La fecha tras esos días laborables.', 2, 3),
  // Buscar
  'VLOOKUP': _('BUSCARV', _b, 'qué; tabla; columna; FALSO',
      'Busca en la primera columna y da otra de esa fila.', 3, 4),
  'HLOOKUP': _('BUSCARH', _b, 'qué; tabla; fila; FALSO',
      'Busca en la primera fila y da otra de esa columna.', 3, 4),
  'XLOOKUP': _('BUSCARX', _b, 'qué; dónde; dar; si no está',
      'Busca en un rango y da el de al lado.', 3, 6, true),
  'LOOKUP':
      _('BUSCAR', _b, 'qué; dónde; dar', 'Busca en un rango ordenado.', 2, 3),
  'MATCH': _('COINCIDIR', _b, 'qué; rango; 0', 'En qué puesto está.', 2, 3),
  'INDEX': _(
      'INDICE', _b, 'rango; fila; columna', 'La celda de esa posición.', 2, 3),
  'CHOOSE': _('ELEGIR', _b, 'número; valor; valor; …',
      'El valor de ese puesto.', 2, _n),
  'ROW': _('FILA', _b, 'celda', 'El número de fila.', 0, 1),
  'COLUMN': _('COLUMNA', _b, 'celda', 'El número de columna.', 0, 1),
  'ROWS': _('FILAS', _b, 'rango', 'Cuántas filas tiene.', 1, 1),
  'COLUMNS': _('COLUMNAS', _b, 'rango', 'Cuántas columnas tiene.', 1, 1),
  // Información
  'ISBLANK': _('ESBLANCO', _i, 'celda', 'Está vacía.', 1, 1),
  'ISNUMBER': _('ESNUMERO', _i, 'celda', 'Es un número.', 1, 1),
  'ISTEXT': _('ESTEXTO', _i, 'celda', 'Es un texto.', 1, 1),
  'ISERROR': _('ESERROR', _i, 'celda', 'Es un error.', 1, 1),
  'ISNA': _('ESNOD', _i, 'celda', 'No se ha encontrado.', 1, 1),
  'ISEVEN': _('ES.PAR', _i, 'número', 'Es par.', 1, 1),
  'ISODD': _('ES.IMPAR', _i, 'número', 'Es impar.', 1, 1),
  'NA': _('NOD', _i, '', 'El error de «no está».', 0, 0),
  // Dinero
  'PMT': _(
      'PAGO', _d, 'interés; pagos; préstamo', 'La cuota de un préstamo.', 3, 5),
  'PV': _(
      'VA', _d, 'interés; pagos; cuota', 'Lo que valen hoy unos pagos.', 3, 5),
  'FV': _('VF', _d, 'interés; pagos; cuota; inicial',
      'Lo que se tendrá al final.', 3, 5),
  'NPER': _('NPER', _d, 'interés; cuota; préstamo',
      'Cuántos pagos hacen falta.', 3, 5),
  'RATE':
      _('TASA', _d, 'pagos; cuota; préstamo', 'El interés de cada pago.', 3, 5),
  'NPV':
      _('VNA', _d, 'interés; rango', 'Valor actual de una inversión.', 2, _n),
  'IRR': _('TIR', _d, 'rango', 'Rentabilidad de una inversión.', 1, 2),
};

final Map<String, String> aIngles = {
  for (final e in funciones.entries) e.value.es: e.key,
  'PROMEDIOS': 'AVERAGE',
  'STDEV.S': 'STDEV',
  'STDEV.P': 'STDEVP',
  'VAR.S': 'VAR',
  'VAR.P': 'VARP',
  'DESVEST.M': 'STDEV',
  'DESVEST.P': 'STDEVP',
  'RANK.EQ': 'RANK',
  'MODE.SNGL': 'MODE',
};

/// Las que dan una fecha o una hora, y cómo se ve.
const fechaDeFuncion = {
  'TODAY': 'dd/mm/yyyy', 'DATE': 'dd/mm/yyyy', 'EDATE': 'dd/mm/yyyy', //
  'EOMONTH': 'dd/mm/yyyy', 'WORKDAY': 'dd/mm/yyyy',
  'DATEVALUE': 'dd/mm/yyyy',
  'NOW': 'dd/mm/yyyy hh:mm', 'TIME': 'hh:mm',
};

/// Las que devuelven algo que ya no se mide en lo que miden sus celdas.
const sinUnidad = {
  'COUNT', 'COUNTA', 'COUNTIF', 'COUNTIFS', 'COUNTBLANK', 'RANK', 'MATCH', //
  'ROW', 'COLUMN', 'ROWS', 'COLUMNS', 'LEN', 'CORREL', 'NPER', 'SIGN',
  'ISEVEN', 'ISODD', 'YEAR', 'MONTH', 'DAY', 'IRR', 'RATE', 'VAR', 'VARP',
};

final azar = math.Random();

/// La celda que se está calculando, para `FILA()` y `COLUMNA()`.
(int, int) celdaEnCurso = (0, 0);

/// Compara como lo hace una hoja: números con números y texto sin mayúsculas.
int comparaValores(Object? a, Object? b) {
  if (a is double && b is double) return a.compareTo(b);
  int clase(Object? v) => v is double
      ? 0
      : v is String
          ? 1
          : v is bool
              ? 2
              : 3;
  if (clase(a) != clase(b)) return clase(a) - clase(b);
  return textoDe(a).toLowerCase().compareTo(textoDe(b).toLowerCase());
}

/// «pan*» y «?a» valen como comodines; «~*» es un asterisco.
String _comodines(String s) => s.replaceAllMapped(
    RegExp(r'~([*?~])|([*?])|[^*?~]+|~', dotAll: true),
    (m) => m[2] != null
        ? (m[2] == '*' ? '.*' : '.')
        : RegExp.escape(m[1] ?? m[0]!));

bool Function(Object?) criterio(Object? c) {
  final m =
      RegExp(r'^(<=|>=|<>|<|>|=)?(.*)$', dotAll: true).firstMatch(textoDe(c))!;
  final op = m[1] ?? '=', resto = m[2]!;
  final n = c is double ? c : (leerNumero(resto) ?? leerFecha(resto))?.valor;
  if (n != null) {
    return (v) {
      final x = v is double
          ? v
          : v is String
              ? leerNumero(v)?.valor
              : null;
      if (x == null) return op == '<>' && v is! ErrorHoja;
      return switch (op) {
        '=' => x == n,
        '<>' => x != n,
        '<' => x < n,
        '>' => x > n,
        '<=' => x <= n,
        _ => x >= n
      };
    };
  }
  final llano = resto.toLowerCase();
  final patron = resto.contains(RegExp('[*?]'))
      ? RegExp('^${_comodines(llano)}\$', dotAll: true)
      : null;
  return (v) {
    if (v is ErrorHoja) return false;
    final t = textoDe(v).toLowerCase();
    if (llano.isEmpty) return op == '<>' ? t.isNotEmpty : t.isEmpty;
    if (v == null) return op == '<>';
    if (patron != null) return patron.hasMatch(t) == (op != '<>');
    final d = t.compareTo(llano);
    return switch (op) {
      '=' => d == 0,
      '<>' => d != 0,
      '<' => d < 0,
      '>' => d > 0,
      '<=' => d <= 0,
      _ => d >= 0
    };
  };
}

class _Falla implements Exception {
  final ErrorHoja e;
  const _Falla(this.e);
}

Never _mal(ErrorHoja e) => throw _Falla(e);

Object? llamar(String nombre, List<Nodo> args, Lector celda) {
  final d = funciones[nombre];
  if (d == null) return ErrorHoja.formula;
  if (args.length < d.min || args.length > d.max) return ErrorHoja.valor;
  try {
    final v = _Llamada(args, celda)._hace(nombre);
    return v is double && !v.isFinite ? ErrorHoja.num : v;
  } on _Falla catch (f) {
    return f.e;
  }
}

class _Llamada {
  final List<Nodo> args;
  final Lector celda;
  _Llamada(this.args, this.celda);

  /// Un argumento tal cual, también si es un error.
  Object? crudo(int i) => i < args.length ? args[i].valor(celda) : null;
  bool hay(int i) => i < args.length && args[i].valor(celda) != '';

  /// Un valor suelto. Un error corta la cuenta.
  Object? uno(int i) {
    final v = crudo(i);
    if (v is ErrorHoja) _mal(v);
    return v;
  }

  double num(int i, [double? si]) {
    if (i >= args.length && si != null) return si;
    final v = uno(i);
    if (si != null && v == '') return si;
    return numeroDe(v) ?? _mal(ErrorHoja.valor);
  }

  int ent(int i, [int? si]) {
    final v = num(i, si?.toDouble());
    // Un número enorme no cabe en un entero de verdad.
    return v.abs() > 1e15 ? _mal(ErrorHoja.num) : v.floor();
  }

  String txt(int i) => textoDe(uno(i));

  Rango rango(int i) => switch (i < args.length ? args[i] : null) {
        Rango r => r,
        Ref r => Rango(r, r),
        _ => _mal(ErrorHoja.valor)
      };

  /// Todos los valores desde [i]; en un rango, el texto no cuenta como número.
  List<Object?> todos([int i = 0]) => [
        for (final a in args.skip(i))
          if (a is Rango)
            ...a.llenos(celda)
          else
            switch (a.valor(celda)) {
              String s when s.isNotEmpty => numeroDe(s) ?? s,
              final x => x
            }
      ];

  List<double> numeros([int i = 0]) {
    final r = <double>[];
    for (final a in args.skip(i)) {
      if (a is Rango) {
        for (final v in a.llenos(celda)) {
          if (v is ErrorHoja) _mal(v);
          if (v is double) r.add(v);
        }
        continue;
      }
      final v = a.valor(celda);
      if (v is ErrorHoja) _mal(v);
      if (v == null && a is Ref) continue;
      r.add(numeroDe(v) ?? _mal(ErrorHoja.valor));
    }
    return r;
  }

  List<double> deRango(int i) {
    final r = <double>[];
    for (final v in rango(i).llenos(celda)) {
      if (v is ErrorHoja) _mal(v);
      if (v is double) r.add(v);
    }
    return r;
  }

  /// Los puestos en los que se cumplen todas las parejas rango; condición. Detrás,
  /// cuántas celdas vacías del final las cumplen también.
  (List<int>, int) _cumplen(int desde, {int largo = 0}) {
    final pares = [
      for (var i = desde; i + 1 < args.length; i += 2)
        (rango(i).valores(celda), criterio(uno(i + 1)), rango(i).celdas)
    ];
    if (pares.any((p) => p.$3 != pares.first.$3)) _mal(ErrorHoja.valor);
    final n = pares.fold(largo, (a, p) => math.max(a, p.$1.length));
    final si = [
      for (var k = 0; k < n; k++)
        if (pares.every((p) => p.$2(k < p.$1.length ? p.$1[k] : null))) k
    ];
    final resto = pares.isNotEmpty && pares.every((p) => p.$2(null))
        ? math.max(0, pares.first.$3 - n)
        : 0;
    return (si, resto);
  }

  static List<double> _elegidos(List<Object?> v, Iterable<int> cuales) {
    final out = <double>[];
    for (final k in cuales) {
      if (k >= v.length) break;
      if (v[k] case final ErrorHoja e) _mal(e);
      if (v[k] case final double d) out.add(d);
    }
    return out;
  }

  static double _suma(Iterable<double> n) => n.fold(0.0, (a, b) => a + b);
  static double _media(List<double> n) =>
      n.isEmpty ? _mal(ErrorHoja.division) : _suma(n) / n.length;
  static double _varianza(List<double> n, int menos) {
    if (n.length <= menos) _mal(ErrorHoja.division);
    final m = _media(n);
    return _suma(n.map((x) => (x - m) * (x - m))) / (n.length - menos);
  }

  static double _redondea(double x, int d, double Function(double) f) {
    final k = math.pow(10, d.clamp(-300, 300)).toDouble();
    // 1,005 × 100 da 100,49999…: se corrige antes de redondear.
    return f(double.parse((x * k).toStringAsPrecision(14))) / k;
  }

  static double _percentil(List<double> n, double p) {
    if (n.isEmpty || p < 0 || p > 1) _mal(ErrorHoja.num);
    n.sort();
    final x = p * (n.length - 1), i = x.floor();
    return i + 1 >= n.length ? n.last : n[i] + (x - i) * (n[i + 1] - n[i]);
  }

  (double pendiente, double corte, double r) _recta(int iy, int ix) {
    final ys = rango(iy).valores(celda), xs = rango(ix).valores(celda);
    if (rango(iy).celdas != rango(ix).celdas) _mal(ErrorHoja.nd);
    final p = [
      for (var i = 0; i < math.min(xs.length, ys.length); i++)
        if ((xs[i], ys[i]) case (final double x, final double y)) (x, y)
    ];
    if (p.length < 2) _mal(ErrorHoja.division);
    final mx = _media([for (final q in p) q.$1]),
        my = _media([for (final q in p) q.$2]);
    var xy = 0.0, xx = 0.0, yy = 0.0;
    for (final (x, y) in p) {
      xy += (x - mx) * (y - my);
      xx += (x - mx) * (x - mx);
      yy += (y - my) * (y - my);
    }
    if (xx == 0) _mal(ErrorHoja.division);
    return (xy / xx, my - xy / xx * mx, yy == 0 ? 0 : xy / math.sqrt(xx * yy));
  }

  DateTime fecha(int i) {
    final v = num(i);
    if (v < 0 || v > 2958466) _mal(ErrorHoja.num);
    return fechaDe(v);
  }

  Set<int> _festivos(int i) =>
      i < args.length ? {for (final d in numeros(i)) d.floor()} : const {};

  static double _enMeses(DateTime d, int meses, {bool fin = false}) {
    final m = DateTime.utc(d.year, d.month + meses + 1, 0);
    return serieDe(m.year, m.month, fin ? m.day : math.min(d.day, m.day));
  }

  /// El puesto de [que] en [v]; aproximado: el último que no lo pasa.
  static int? _busca(Object? que, List<Object?> v, {required bool exacto}) {
    if (que == null) return null;
    if (exacto) {
      final c = que is String ? criterio('=$que') : null;
      for (var i = 0; i < v.length; i++) {
        if (v[i] == null) continue;
        if (c != null
            ? v[i] is String && c(v[i])
            : comparaValores(v[i], que) == 0) {
          return i;
        }
      }
      return null;
    }
    int? r;
    for (var i = 0; i < v.length; i++) {
      final x = v[i];
      if (x == null || (x is double) != (que is double)) continue;
      if (comparaValores(x, que) <= 0) {
        r = i;
      } else {
        break;
      }
    }
    return r;
  }

  Object? _hace(String nombre) {
    switch (nombre) {
      // ── Lógica ──
      case 'IF':
        return num(0) != 0
            ? crudo(1)
            : args.length > 2
                ? crudo(2)
                : false;
      case 'IFS':
        for (var i = 0; i + 1 < args.length; i += 2) {
          if (num(i) != 0) return crudo(i + 1);
        }
        return ErrorHoja.nd;
      case 'SWITCH':
        final v = uno(0);
        var i = 1;
        for (; i + 1 < args.length; i += 2) {
          if (comparaValores(uno(i), v) == 0) return crudo(i + 1);
        }
        return i < args.length ? crudo(i) : ErrorHoja.nd;
      case 'IFERROR':
        final v = crudo(0);
        return v is ErrorHoja ? crudo(1) : v;
      case 'IFNA':
        final v = crudo(0);
        return identical(v, ErrorHoja.nd) ? crudo(1) : v;
      case 'AND' || 'OR' || 'XOR':
        final v = todos();
        if (v.whereType<ErrorHoja>().firstOrNull case final e?) return e;
        final si = v.where((x) => (numeroDe(x) ?? 0) != 0).length;
        return switch (nombre) {
          'AND' => si == v.length,
          'OR' => si > 0,
          _ => si.isOdd
        };
      case 'NOT':
        return num(0) == 0;

      // ── Cuentas ──
      case 'SUM':
        return _suma(numeros());
      case 'SUMIF' || 'AVERAGEIF':
        final suma = rango(args.length > 2 ? 2 : 0).valores(celda);
        final c = criterio(uno(1)), v = rango(0).valores(celda);
        final n = _elegidos(suma, [
          for (var i = 0; i < math.max(v.length, suma.length); i++)
            if (c(i < v.length ? v[i] : null)) i
        ]);
        return nombre == 'SUMIF' ? _suma(n) : _media(n);
      case 'SUMIFS' || 'AVERAGEIFS' || 'MINIFS' || 'MAXIFS':
        final suma = rango(0).valores(celda);
        final n = _elegidos(suma, _cumplen(1, largo: suma.length).$1);
        return switch (nombre) {
          'SUMIFS' => _suma(n),
          'AVERAGEIFS' => _media(n),
          _ when n.isEmpty => 0.0,
          'MINIFS' => n.reduce(math.min),
          _ => n.reduce(math.max)
        };
      case 'SUMPRODUCT':
        final l = [
          for (var i = 0; i < args.length; i++) rango(i).valores(celda)
        ];
        if ([for (var i = 0; i < args.length; i++) rango(i).celdas]
            .any((n) => n != rango(0).celdas)) {
          _mal(ErrorHoja.valor);
        }
        var t = 0.0;
        for (var i = 0; i < l.map((x) => x.length).reduce(math.min); i++) {
          var p = 1.0;
          for (final x in l) {
            if (x[i] case final ErrorHoja e) _mal(e);
            p *= x[i] is double ? x[i]! as double : 0;
          }
          t += p;
        }
        return t;
      case 'SUMSQ':
        return _suma(numeros().map((x) => x * x));
      case 'SUBTOTAL':
        final q = const {
          1: 'AVERAGE', 2: 'COUNT', 3: 'COUNTA', 4: 'MAX', 5: 'MIN', //
          6: 'PRODUCT', 7: 'STDEV', 8: 'STDEVP', 9: 'SUM', 10: 'VAR', 11: 'VARP'
        }[ent(0) % 100];
        return q == null
            ? ErrorHoja.valor
            : _Llamada(args.sublist(1), celda)._hace(q);
      case 'PRODUCT':
        final n = numeros();
        return n.isEmpty ? 0.0 : n.fold<double>(1, (a, b) => a * b);
      case 'QUOTIENT':
        if (num(1) == 0) return ErrorHoja.division;
        return (num(0) / num(1)).truncateToDouble();
      case 'MOD':
        if (num(1) == 0) return ErrorHoja.division;
        return num(0) - num(1) * (num(0) / num(1)).floorToDouble();
      case 'POWER':
        return math.pow(num(0), num(1)).toDouble();
      case 'SQRT':
        return num(0) < 0 ? ErrorHoja.num : math.sqrt(num(0));
      case 'ABS':
        return num(0).abs();
      case 'SIGN':
        return num(0).sign;
      case 'ROUND':
        return _redondea(num(0), ent(1, 0), (x) => x.roundToDouble());
      case 'ROUNDUP':
        return _redondea(num(0), ent(1, 0),
            (x) => x < 0 ? x.floorToDouble() : x.ceilToDouble());
      case 'ROUNDDOWN' || 'TRUNC':
        return _redondea(num(0), ent(1, 0), (x) => x.truncateToDouble());
      case 'MROUND' || 'CEILING' || 'FLOOR':
        final m = num(1, 1);
        if (m == 0) return 0.0;
        final x = double.parse((num(0) / m).toStringAsPrecision(14));
        return m *
            switch (nombre) {
              'MROUND' => x.roundToDouble(),
              'CEILING' => x.ceilToDouble(),
              _ => x.floorToDouble()
            };
      case 'INT':
        return num(0).floorToDouble();
      case 'EVEN' || 'ODD':
        final x = num(0), a = x.abs().ceil();
        final par = nombre == 'EVEN';
        return (a.isEven == par ? a : a + 1).toDouble() * (x < 0 ? -1 : 1);
      case 'EXP':
        return math.exp(num(0));
      case 'LN' || 'LOG10' || 'LOG':
        if (num(0) <= 0) return ErrorHoja.num;
        final base = nombre == 'LN'
            ? math.e
            : nombre == 'LOG10'
                ? 10.0
                : num(1, 10);
        if (base <= 0 || base == 1) return ErrorHoja.num;
        return double.parse(
            (math.log(num(0)) / math.log(base)).toStringAsPrecision(15));
      case 'PI':
        return math.pi;
      case 'SIN':
        return math.sin(num(0));
      case 'COS':
        return math.cos(num(0));
      case 'TAN':
        return math.tan(num(0));
      case 'ASIN':
        return math.asin(num(0));
      case 'ACOS':
        return math.acos(num(0));
      case 'ATAN':
        return math.atan(num(0));
      case 'RADIANS':
        return num(0) * math.pi / 180;
      case 'DEGREES':
        return num(0) * 180 / math.pi;
      case 'FACT':
        final n = ent(0);
        if (n < 0 || n > 170) return ErrorHoja.num;
        var r = 1.0;
        for (var i = 2; i <= n; i++) {
          r *= i;
        }
        return r;
      case 'COMBIN':
        final n = ent(0), k = ent(1);
        if (n < 0 || k < 0 || k > n) return ErrorHoja.num;
        var r = 1.0;
        for (var i = 1; i <= math.min(k, n - k) && r.isFinite; i++) {
          r = r * (n - i + 1) / i;
        }
        return r.roundToDouble();
      case 'GCD' || 'LCM':
        final n = [for (final x in numeros()) x.truncate()];
        if (n.isEmpty || n.any((x) => x < 0)) return ErrorHoja.num;
        return (nombre == 'GCD'
                ? n.reduce((a, b) => a.gcd(b))
                : n.reduce((a, b) => a == 0 || b == 0 ? 0 : a ~/ a.gcd(b) * b))
            .toDouble();
      case 'RAND':
        return azar.nextDouble();
      case 'RANDBETWEEN':
        final a = ent(0), b = ent(1);
        if (b < a) return ErrorHoja.num;
        return a + (azar.nextDouble() * (b - a + 1)).floorToDouble();
      case 'ROMAN':
        var n = ent(0);
        if (n < 0 || n > 3999) return ErrorHoja.valor;
        final b = StringBuffer();
        for (final (v, s) in const [
          (1000, 'M'), (900, 'CM'), (500, 'D'), (400, 'CD'), (100, 'C'), //
          (90, 'XC'), (50, 'L'), (40, 'XL'), (10, 'X'), (9, 'IX'), (5, 'V'),
          (4, 'IV'), (1, 'I')
        ]) {
          for (; n >= v; n -= v) {
            b.write(s);
          }
        }
        return '$b';

      // ── Estadística ──
      case 'AVERAGE':
        return _media(numeros());
      case 'MIN':
        final n = numeros();
        return n.isEmpty ? 0.0 : n.reduce(math.min);
      case 'MAX':
        final n = numeros();
        return n.isEmpty ? 0.0 : n.reduce(math.max);
      case 'COUNT':
        return todos().whereType<double>().length.toDouble();
      case 'COUNTA':
        return todos().where((x) => x != null && x != '').length.toDouble();
      case 'COUNTBLANK':
        final r = rango(0);
        return (r.celdas -
                r.llenos(celda).where((x) => x != null && x != '').length)
            .toDouble();
      case 'COUNTIF':
        final r = rango(0), c = criterio(uno(1));
        var n = 0, llenas = 0;
        for (final x in r.llenos(celda)) {
          llenas++;
          if (c(x)) n++;
        }
        return (n + (c(null) ? r.celdas - llenas : 0)).toDouble();
      case 'COUNTIFS':
        final (si, resto) = _cumplen(0);
        return (si.length + resto).toDouble();
      case 'MEDIAN':
        return _percentil(numeros(), .5);
      case 'MODE':
        final veces = <double, int>{};
        for (final x in numeros()) {
          veces[x] = (veces[x] ?? 0) + 1;
        }
        final m = veces.values.fold(0, math.max);
        return m < 2
            ? ErrorHoja.nd
            : veces.entries.firstWhere((e) => e.value == m).key;
      case 'STDEV':
        return math.sqrt(_varianza(numeros(), 1));
      case 'STDEVP':
        return math.sqrt(_varianza(numeros(), 0));
      case 'VAR':
        return _varianza(numeros(), 1);
      case 'VARP':
        return _varianza(numeros(), 0);
      case 'LARGE' || 'SMALL':
        final n = deRango(0)..sort(), k = ent(1);
        if (k < 1 || k > n.length) return ErrorHoja.num;
        return nombre == 'SMALL' ? n[k - 1] : n[n.length - k];
      case 'RANK':
        final x = num(0), n = deRango(1), sube = num(2, 0) != 0;
        if (!n.contains(x)) return ErrorHoja.nd;
        return 1.0 + n.where((y) => sube ? y < x : y > x).length;
      case 'PERCENTILE':
        return _percentil(deRango(0), num(1));
      case 'QUARTILE':
        return _percentil(deRango(0), ent(1) / 4);
      case 'CORREL':
        return _recta(0, 1).$3;
      case 'SLOPE':
        return _recta(0, 1).$1;
      case 'INTERCEPT':
        return _recta(0, 1).$2;
      case 'FORECAST':
        final (m, n, _) = _recta(1, 2);
        return m * num(0) + n;

      // ── Texto ──
      case 'CONCATENATE' || 'CONCAT':
        final v = todos();
        if (v.whereType<ErrorHoja>().firstOrNull case final e?) return e;
        return [
          for (final (i, a) in args.indexed)
            if (a is Rango) a.llenos(celda).map(textoDe).join() else txt(i)
        ].join();
      case 'TEXTJOIN':
        final sinVacias = num(1) != 0;
        final v = [
          for (final a in args.skip(2))
            if (a is Rango)
              ...sinVacias ? a.llenos(celda) : a.valores(celda)
            else
              a.valor(celda)
        ];
        if (v.whereType<ErrorHoja>().firstOrNull case final e?) return e;
        return v
            .map(textoDe)
            .where((s) => !sinVacias || s.isNotEmpty)
            .join(txt(0));
      case 'LEFT' || 'RIGHT':
        final s = txt(0), n = ent(1, 1);
        if (n < 0) return ErrorHoja.valor;
        final k = math.min(n, s.length);
        return nombre == 'LEFT' ? s.substring(0, k) : s.substring(s.length - k);
      case 'MID':
        final s = txt(0), a = ent(1) - 1, n = ent(2);
        if (a < 0 || n < 0) return ErrorHoja.valor;
        return a >= s.length ? '' : s.substring(a, math.min(s.length, a + n));
      case 'LEN':
        return txt(0).length.toDouble();
      case 'UPPER':
        return txt(0).toUpperCase();
      case 'LOWER':
        return txt(0).toLowerCase();
      case 'PROPER':
        return txt(0).toLowerCase().replaceAllMapped(
            RegExp(r'(^|[^\p{L}])(\p{L})', unicode: true),
            (m) => '${m[1]}${m[2]!.toUpperCase()}');
      case 'TRIM':
        return txt(0).trim().replaceAll(RegExp(' +'), ' ');
      case 'SUBSTITUTE':
        final s = txt(0), a = txt(1), b = txt(2);
        if (a.isEmpty) return s;
        if (args.length < 4) return s.replaceAll(a, b);
        var i = -1;
        for (var k = ent(3); k > 0; k--) {
          i = s.indexOf(a, i + 1);
          if (i < 0) return s;
        }
        return i < 0 ? ErrorHoja.valor : s.replaceRange(i, i + a.length, b);
      case 'REPLACE':
        final s = txt(0), a = ent(1) - 1, n = ent(2);
        if (a < 0 || n < 0) return ErrorHoja.valor;
        final i = math.min(a, s.length);
        return s.replaceRange(i, math.min(s.length, i + n), txt(3));
      case 'FIND' || 'SEARCH':
        var q = txt(0), s = txt(1);
        if (nombre == 'SEARCH') {
          q = q.toLowerCase();
          s = s.toLowerCase();
        }
        final a = ent(2, 1) - 1;
        if (a < 0 || a > s.length) return ErrorHoja.valor;
        final i = nombre == 'FIND'
            ? s.indexOf(q, a)
            : s.indexOf(RegExp(_comodines(q), dotAll: true), a);
        return i < 0 ? ErrorHoja.valor : i + 1.0;
      case 'TEXT':
        final v = uno(0), n = numeroDe(v);
        // Lo que se escribe aquí («0,00», «dd/mm/aaaa») se pasa al código del archivo.
        return n == null
            ? textoDe(v)
            : conFormato(n, codigoDe(txt(1))) ?? textoDe(n);
      case 'VALUE' || 'DATEVALUE':
        final n = numeroDe(txt(0));
        return n == null || txt(0).isEmpty
            ? ErrorHoja.valor
            : nombre == 'VALUE'
                ? n
                : n.floorToDouble();
      case 'REPT':
        final n = ent(1), s = txt(0);
        if (n < 0 || n * s.length > 32767) return ErrorHoja.valor;
        return s * n;
      case 'EXACT':
        return txt(0) == txt(1);
      case 'CHAR':
        final n = ent(0);
        return n < 1 || n > 0x10FFFF || (n >= 0xD800 && n < 0xE000)
            ? ErrorHoja.valor
            : String.fromCharCode(n);
      case 'CODE':
        final s = txt(0);
        return s.isEmpty ? ErrorHoja.valor : s.runes.first.toDouble();

      // ── Fecha y hora ──
      case 'TODAY' || 'NOW':
        final d = DateTime.now();
        return nombre == 'TODAY'
            ? serieDe(d.year, d.month, d.day)
            : serieDe(d.year, d.month, d.day, d.hour, d.minute, d.second);
      case 'DATE':
        final a = ent(0);
        final v = serieDe(a < 1900 ? a + 1900 : a, ent(1), ent(2));
        return v < 0 || v > 2958466 ? ErrorHoja.num : v;
      case 'TIME':
        final s = ent(0) * 3600 + ent(1) * 60 + ent(2);
        return s < 0 ? ErrorHoja.num : s % 86400 / 86400;
      case 'YEAR':
        return fecha(0).year.toDouble();
      case 'MONTH':
        return fecha(0).month.toDouble();
      case 'DAY':
        return fecha(0).day.toDouble();
      case 'HOUR':
        return fecha(0).hour.toDouble();
      case 'MINUTE':
        return fecha(0).minute.toDouble();
      case 'SECOND':
        return fecha(0).second.toDouble();
      case 'WEEKDAY':
        final d = fecha(0).weekday;
        return switch (ent(1, 1)) {
          2 => d.toDouble(),
          3 => d - 1.0,
          _ => d % 7 + 1.0
        };
      case 'ISOWEEKNUM':
        final d = fecha(0);
        final jueves = d.add(Duration(days: 4 - d.weekday));
        return (jueves.difference(DateTime.utc(jueves.year)).inDays ~/ 7 + 1)
            .toDouble();
      case 'EDATE':
        return _enMeses(fecha(0), ent(1));
      case 'EOMONTH':
        return _enMeses(fecha(0), ent(1), fin: true);
      case 'DAYS':
        return num(0).floorToDouble() - num(1).floorToDouble();
      case 'DATEDIF':
        final a = fecha(0), b = fecha(1);
        if (b.isBefore(a)) return ErrorHoja.num;
        final m = (b.year - a.year) * 12 +
            b.month -
            a.month -
            (b.day < a.day ? 1 : 0);
        return switch (txt(2).toLowerCase()) {
          'y' || 'a' => (m ~/ 12).toDouble(),
          'm' => m.toDouble(),
          'd' => b.difference(a).inDays.toDouble(),
          'ym' => (m % 12).toDouble(),
          'md' => fechaDe(num(1))
              .difference(fechaDe(_enMeses(a, m)))
              .inDays
              .toDouble(),
          _ => ErrorHoja.valor
        };
      case 'NETWORKDAYS':
        var a = fecha(0), b = fecha(1);
        final signo = b.isBefore(a) ? -1.0 : 1.0;
        if (signo < 0) (a, b) = (b, a);
        final fiestas = _festivos(2);
        final n = b.difference(a).inDays + 1;
        // Las semanas enteras, de una vez.
        var r = n ~/ 7 * 5;
        for (var i = n ~/ 7 * 7; i < n; i++) {
          if (a.add(Duration(days: i)).weekday < 6) r++;
        }
        final d0 = serieDe(a.year, a.month, a.day).toInt();
        r -= fiestas
            .where((f) => f >= d0 && f < d0 + n && fechaDe(f + 0.0).weekday < 6)
            .length;
        return r * signo;
      case 'WORKDAY':
        var d = fecha(0), n = ent(1);
        if (n.abs() > 100000) return ErrorHoja.num;
        final fiestas = _festivos(2), paso = n < 0 ? -1 : 1;
        while (n != 0) {
          d = d.add(Duration(days: paso));
          if (d.weekday < 6 &&
              !fiestas.contains(serieDe(d.year, d.month, d.day).toInt())) {
            n -= paso;
          }
        }
        return serieDe(d.year, d.month, d.day);

      // ── Buscar ──
      case 'VLOOKUP' || 'HLOOKUP':
        final r = rango(1), k = ent(2) - 1, v = nombre == 'VLOOKUP';
        if (k < 0) return ErrorHoja.valor;
        if (k >= (v ? r.ancho : r.alto)) return ErrorHoja.ref;
        final h = r.a.hoja;
        final claves = v
            ? Rango(Ref(r.fila, r.columna, hoja: h),
                Ref(r.fila + r.alto - 1, r.columna))
            : Rango(Ref(r.fila, r.columna, hoja: h),
                Ref(r.fila, r.columna + r.ancho - 1));
        final i = _busca(uno(0), claves.valores(celda),
            exacto: args.length > 3 && num(3) == 0);
        return i == null
            ? ErrorHoja.nd
            : v
                ? celda(r.fila + i, r.columna + k, h)
                : celda(r.fila + k, r.columna + i, h);
      case 'XLOOKUP':
        final i =
            _busca(uno(0), rango(1).valores(celda), exacto: num(4, 0) == 0);
        if (i == null) return hay(3) ? crudo(3) : ErrorHoja.nd;
        final v = rango(2).valores(celda);
        return i < v.length
            ? v[i]
            : i < rango(2).celdas
                ? null
                : ErrorHoja.valor;
      case 'LOOKUP':
        final i = _busca(uno(0), rango(1).valores(celda), exacto: false);
        if (i == null) return ErrorHoja.nd;
        final r = rango(args.length > 2 ? 2 : 1), v = r.valores(celda);
        return i < v.length
            ? v[i]
            : i < r.celdas
                ? null
                : ErrorHoja.nd;
      case 'MATCH':
        final v = rango(1).valores(celda), modo = num(2, 1);
        if (modo < 0) {
          int? r;
          final q = uno(0);
          for (var i = 0; i < v.length && comparaValores(v[i], q) >= 0; i++) {
            r = i;
          }
          return r == null ? ErrorHoja.nd : r + 1.0;
        }
        final i = _busca(uno(0), v, exacto: modo == 0);
        return i == null ? ErrorHoja.nd : i + 1.0;
      case 'INDEX':
        final r = rango(0);
        var f = ent(1), c = ent(2, 0);
        if (args.length < 3 && r.alto == 1) (f, c) = (1, f);
        if (f == 0) f = 1;
        if (c == 0) c = 1;
        return f < 0 || c < 0 || f > r.alto || c > r.ancho
            ? ErrorHoja.ref
            : celda(r.fila + f - 1, r.columna + c - 1, r.a.hoja);
      case 'CHOOSE':
        final i = ent(0);
        return i < 1 || i >= args.length ? ErrorHoja.valor : crudo(i);
      case 'ROW':
        return (args.isEmpty ? celdaEnCurso.$1 : rango(0).fila) + 1.0;
      case 'COLUMN':
        return (args.isEmpty ? celdaEnCurso.$2 : rango(0).columna) + 1.0;
      case 'ROWS':
        return rango(0).alto.toDouble();
      case 'COLUMNS':
        return rango(0).ancho.toDouble();

      // ── Información ──
      case 'ISBLANK':
        return crudo(0) == null;
      case 'ISNUMBER':
        return crudo(0) is double;
      case 'ISTEXT':
        return crudo(0) is String;
      case 'ISERROR':
        return crudo(0) is ErrorHoja;
      case 'ISNA':
        return identical(crudo(0), ErrorHoja.nd);
      case 'ISEVEN':
        return num(0).truncate().isEven;
      case 'ISODD':
        return num(0).truncate().isOdd;
      case 'NA':
        return ErrorHoja.nd;

      // ── Dinero ──
      case 'PMT' || 'PV' || 'FV' || 'NPER':
        return _credito(nombre, num(0), num(1), num(2), num(3, 0), num(4, 0));
      case 'RATE':
        final n = num(0), p = num(1), v = num(2), f = num(3, 0), t = num(4, 0);
        double falta(double i) {
          if (i.abs() < 1e-12) return v + p * n + f;
          final k = math.pow(1 + i, n);
          return v * k + p * (1 + i * t) * (k - 1) / i + f;
        }
        return _raiz(falta, -.99, 10);
      case 'NPV':
        final i = num(0);
        var r = 0.0;
        for (final (k, x) in numeros(1).indexed) {
          r += x / math.pow(1 + i, k + 1);
        }
        return r;
      case 'IRR':
        final n = deRango(0);
        if (!n.any((x) => x < 0) || !n.any((x) => x > 0)) return ErrorHoja.num;
        return _raiz((i) {
          var r = 0.0;
          for (final (k, x) in n.indexed) {
            r += x / math.pow(1 + i, k);
          }
          return r;
        }, -.99, 10);
    }
    return ErrorHoja.formula;
  }

  static double _credito(
      String que, double i, double a, double b, double c, double tipo) {
    if (que == 'NPER') {
      // a: cuota, b: valor actual, c: valor final.
      if (i == 0) return a == 0 ? _mal(ErrorHoja.num) : -(b + c) / a;
      final x = a * (1 + i * tipo);
      final q = (x - c * i) / (x + b * i);
      return q <= 0 ? _mal(ErrorHoja.num) : math.log(q) / math.log(1 + i);
    }
    final k = math.pow(1 + i, a).toDouble();
    final s = i == 0 ? a : (1 + i * tipo) * (k - 1) / i;
    return switch (que) {
      'PMT' => s == 0 ? _mal(ErrorHoja.division) : -(b * k + c) / s,
      'PV' => -(c + b * s) / k,
      _ => -(c * k + b * s)
    };
  }

  /// Dónde se hace cero, por bisección en el primer tramo que cambia de signo.
  static double _raiz(double Function(double) f, double a, double b) {
    const pasos = 400;
    double? mejor;
    var x0 = a, y0 = f(a);
    for (var i = 1; i <= pasos; i++) {
      final x1 = a + (b - a) * math.pow(i / pasos, 2), y1 = f(x1);
      if (y0.isFinite && y1.isFinite && y0 * y1 <= 0) {
        var l = x0, h = x1, yl = y0;
        for (var k = 0; k < 100; k++) {
          final m = (l + h) / 2, ym = f(m);
          if (yl * ym <= 0) {
            h = m;
          } else {
            l = m;
            yl = ym;
          }
        }
        final r = (l + h) / 2;
        if (mejor == null || r.abs() < mejor.abs()) mejor = r;
      }
      x0 = x1;
      y0 = y1;
    }
    return mejor == null
        ? _mal(ErrorHoja.num)
        : double.parse(mejor.toStringAsPrecision(12));
  }
}
