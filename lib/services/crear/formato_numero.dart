// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/formato_numero.dart
//
// Fechas y formatos de número de las hojas de cálculo. Una fecha es el número de
// días desde el 30-12-1899, como en los archivos XLSX. Los formatos usan sus mismos
// códigos (`#,##0.00`, `dd/mm/yyyy`) y se ven con coma decimal.

import 'dart:math' as math;

const formatosNumero = <(String nombre, String codigo)>[
  ('Automático', ''),
  ('Número (1.234,50)', '#,##0.00'),
  ('Número sin decimales', '#,##0'),
  ('Euros', '#,##0.00 "€"'),
  ('Dólares', r'"$"#,##0.00'),
  ('Libras', '"£"#,##0.00'),
  ('Contable, negativos en rojo', '#,##0.00 "€";[Red]-#,##0.00 "€"'),
  ('Porcentaje', '0%'),
  ('Porcentaje con decimales', '0.00%'),
  ('Fecha (31/12/2026)', 'dd/mm/yyyy'),
  ('Fecha corta (31 dic)', 'd mmm'),
  ('Fecha larga', 'dddd, d "de" mmmm "de" yyyy'),
  ('Mes y año', 'mmmm yyyy'),
  ('Hora (14:30)', 'hh:mm'),
  ('Fecha y hora', 'dd/mm/yyyy hh:mm'),
  ('Duración (30:15:00)', '[h]:mm:ss'),
  ('Científico', '0.00E+00'),
  ('Texto', '@'),
];

const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'
];
const _dias = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo' //
];
List<String> get mesesDelAno => _meses;
List<String> get diasDeLaSemana => _dias;

final _origen = DateTime.utc(1899, 12, 30);
double serieDe(int ano, int mes, int dia, [int h = 0, int m = 0, int s = 0]) =>
    DateTime.utc(ano, mes, dia, h, m, s).difference(_origen).inSeconds / 86400;
DateTime fechaDe(double serie) =>
    _origen.add(Duration(seconds: (serie * 86400).round()));

/// Una fecha u hora escrita a mano: «31/12/2026», «2026-12-31», «14:30»,
/// «31/12/2026 9:05». [unidad]: el formato con el que se ve.
({double valor, String unidad})? leerFecha(String s) {
  final m = RegExp(
          r'^(?:(\d{1,2})[/-](\d{1,2})[/-](\d{4}|\d{2})|(\d{4})-(\d{1,2})-(\d{1,2}))?'
          r'(?:\s*(\d{1,3}):(\d{2})(?::(\d{2}))?)?$')
      .firstMatch(s.trim());
  if (m == null || m[0]!.isEmpty) return null;
  int? n(int i) => m[i] == null ? null : int.parse(m[i]!);
  var ano = n(3) ?? n(4);
  final mes = n(2) ?? n(5), dia = n(1) ?? n(6);
  if (ano != null && ano < 100) ano += ano < 50 ? 2000 : 1900;
  final h = n(7), min = n(8), seg = n(9) ?? 0;
  if (min != null && (min > 59 || seg > 59)) return null;
  final hora = h == null ? 0.0 : (h * 3600 + min! * 60 + seg) / 86400;
  if (ano == null) {
    return h == null
        ? null
        : (valor: hora, unidad: h > 23 ? '[h]:mm' : 'hh:mm');
  }
  final d = DateTime.utc(ano, mes!, dia!);
  // «31/02» no existe: es texto.
  if (d.month != mes || d.day != dia || ano < 1900) return null;
  if (h != null && h > 23) return null;
  return (
    valor: serieDe(ano, mes, dia) + hora,
    unidad: h == null ? 'dd/mm/yyyy' : 'dd/mm/yyyy hh:mm'
  );
}

bool esFormatoFecha(String codigo) =>
    codigo != '@' &&
    codigo
        .replaceAll(
            RegExp(r'"[^"]*"|\\.|\[(?!h|m|s)[^\]]*\]', caseSensitive: false),
            '')
        .contains(RegExp('[dyhs]|m(?!l)', caseSensitive: false)) &&
    !codigo.contains(RegExp('[0#]'));

String _miles(String entero) =>
    entero.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

String _fecha(double v, String codigo) {
  final d = fechaDe(v);
  String dos(int n) => '$n'.padLeft(2, '0');
  final doce = RegExp(r'am/pm', caseSensitive: false).hasMatch(codigo);
  final b = StringBuffer();
  var trasHora = false;
  final trozos = RegExp(
          r'"([^"]*)"|\\(.)|\[(h+|m+|s+)\]|\[[^\]]*\]|(am/pm)|(y+|m+|d+|h+|s+)|(.)',
          caseSensitive: false)
      .allMatches(codigo)
      .toList();
  for (final (i, t) in trozos.indexed) {
    if (t[1] ?? t[2] case final x?) {
      b.write(x);
    } else if (t[3] case final x?) {
      final total = (v * 86400).round();
      b.write(dos(switch (x[0].toLowerCase()) {
        'h' => total ~/ 3600,
        'm' => total ~/ 60,
        _ => total
      }));
      trasHora = true;
    } else if (t[4] != null) {
      b.write(d.hour < 12 ? 'a. m.' : 'p. m.');
    } else if (t[5] case final x?) {
      final n = x.length;
      switch (x[0].toLowerCase()) {
        case 'y':
          b.write(n <= 2 ? dos(d.year % 100) : d.year);
        case 'd':
          b.write(switch (n) {
            1 => '${d.day}',
            2 => dos(d.day),
            3 => _dias[d.weekday - 1].substring(0, 3),
            _ => _dias[d.weekday - 1]
          });
        case 'h':
          final h = doce ? (d.hour % 12 == 0 ? 12 : d.hour % 12) : d.hour;
          b.write(n == 1 ? h : dos(h));
          trasHora = true;
        case 's':
          b.write(n == 1 ? d.second : dos(d.second));
        case 'm':
          // «m» son minutos si va detrás de la hora o delante de los segundos.
          final luego = trozos
              .skip(i + 1)
              .where((x) => x[5] != null || x[3] != null)
              .firstOrNull;
          if (trasHora ||
              (luego?[5] ?? luego?[3] ?? '').toLowerCase().startsWith('s')) {
            b.write(n == 1 ? d.minute : dos(d.minute));
            trasHora = false;
          } else {
            b.write(switch (n) {
              1 => '${d.month}',
              2 => dos(d.month),
              3 => _meses[d.month - 1].substring(0, 3),
              _ => _meses[d.month - 1]
            });
          }
      }
    } else if (t[6] case final x?) {
      b.write(x);
    }
  }
  return '$b';
}

/// [v] con el formato [codigo]. `null` si es el automático.
String? conFormato(double v, String codigo) {
  if (codigo.isEmpty || codigo.toLowerCase() == 'general') return null;
  if (!v.isFinite) return '$v';
  if (codigo == '@') return null;
  if (esFormatoFecha(codigo)) {
    return v < 0 || v > 2958466 ? '########' : _fecha(v, codigo);
  }
  // «[$€-C0A]» es la moneda con su país.
  final partes = codigo
      .replaceAllMapped(
          RegExp(r'\[\$([^\]-]*)(?:-[^\]]*)?\]'), (m) => '"${m[1]}"')
      .split(';');
  var usa = partes.first, signo = v < 0 ? '-' : '';
  if (v < 0 && partes.length > 1) {
    usa = partes[1];
    signo = '';
  } else if (v == 0 && partes.length > 2) {
    usa = partes[2];
  }
  usa = usa.replaceAll(RegExp(r'\[[^\]]*\]'), '');
  // El molde del número y lo que va delante y detrás.
  final m = RegExp(r'[#0?][#0?,.]*(?:E[+-]0+)?').firstMatch(
      usa.replaceAllMapped(
          RegExp(r'"[^"]*"|\\.'), (x) => '\u0001' * x[0]!.length));
  String fijo(String s) => s.replaceAllMapped(
      RegExp(r'"([^"]*)"|\\(.)|_.|\*.'), (x) => x[1] ?? x[2] ?? ' ');
  if (m == null) return fijo(usa);
  final molde = m[0]!;
  final delante = fijo(usa.substring(0, m.start)),
      detras = fijo(usa.substring(m.end));
  var n = v.abs();
  if (usa.replaceAll(RegExp(r'"[^"]*"|\\.'), '').contains('%')) n *= 100;
  final cientifico = RegExp(r'^(.*)E([+-])(0+)$').firstMatch(molde);
  if (cientifico != null) {
    final dec = cientifico[1]!.split('.').elementAtOrNull(1)?.length ?? 0;
    final p = n.toStringAsExponential(dec).split('e');
    final e = int.parse(p[1]);
    return '$delante$signo${p[0].replaceFirst('.', ',')}E${e < 0 ? '-' : '+'}'
        '${'${e.abs()}'.padLeft(cientifico[3]!.length, '0')}$detras';
  }
  final [entero, ...resto] = molde.split('.');
  final decimales = resto.isEmpty ? '' : resto.first;
  // Una coma al final divide entre mil.
  final escala = RegExp(r',+$').firstMatch(molde)?[0]?.length ?? 0;
  n /= math.pow(1000, escala);
  final dec = decimales.replaceAll(',', '').length;
  // 1,005 en binario es 1,00499999…
  n = double.parse(n.toStringAsPrecision(15));
  final escritos = n >= 1e20
      ? n.toString().split('.')
      : n.toStringAsFixed(dec.clamp(0, 20)).split('.');
  var e = escritos[0];
  final minimo = '0'.allMatches(entero).length;
  if (e == '0' && minimo == 0) e = '';
  e = e.padLeft(minimo, '0');
  if (entero.replaceFirst(RegExp(r',+$'), '').contains(',')) e = _miles(e);
  var d = escritos.length > 1 ? escritos[1] : '';
  final obligados = decimales.lastIndexOf('0') + 1;
  while (d.length > obligados && d.endsWith('0')) {
    d = d.substring(0, d.length - 1);
  }
  // «-0» no se enseña.
  if (RegExp(r'^[0.]*$').hasMatch(e) && RegExp(r'^0*$').hasMatch(d)) signo = '';
  return '$signo$delante$e${d.isEmpty ? '' : ',$d'}$detras';
}

/// ¿Pide el formato que los negativos salgan en rojo?
bool enRojo(double v, String codigo) {
  final p = codigo.split(';');
  return v < 0 &&
      p.length > 1 &&
      RegExp(r'\[(red|rojo)\]', caseSensitive: false).hasMatch(p[1]);
}

/// El mismo formato con más o menos decimales.
String conDecimales(String codigo, int cuantos) {
  if (codigo.isEmpty || codigo == '@' || esFormatoFecha(codigo)) {
    codigo = '#,##0';
  }
  return codigo.split(';').map((p) {
    final m = RegExp(r'[#0?][#0?,]*(?:\.([0#?]*))?').firstMatch(p);
    if (m == null) return p;
    final n = ((m[1]?.length ?? 0) + cuantos).clamp(0, 10);
    return p.replaceRange(m.start, m.end,
        '${m[0]!.split('.').first}${n == 0 ? '' : '.${'0' * n}'}');
  }).join(';');
}

/// Un formato escrito a la española, `dd/mm/aaaa` o `#.##0,00`, como código del archivo.
String codigoDe(String s) {
  final c = s.replaceAll(RegExp('a', caseSensitive: false), 'y');
  if (RegExp(r'^[dmyhs/: \-.\[\]]+$', caseSensitive: false).hasMatch(c)) {
    return c;
  }
  final coma = s.lastIndexOf(','), punto = s.lastIndexOf('.');
  final espanol =
      coma > punto && !RegExp(r'^,0{3}|^,##0').hasMatch(s.substring(coma)) ||
          punto >= 0 && coma < 0 && s.startsWith('#.##0');
  if (!espanol) return s;
  return s
      .replaceAll('.', '\u0001')
      .replaceAll(',', '.')
      .replaceAll('\u0001', ',');
}
