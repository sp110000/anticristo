// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/aclaraciones.dart
//
// Un modelo pequeño lee «a partir de 100» y aplica la regla siempre. Las frases
// que fijan límites, porcentajes o redondeos tienen un significado exacto: se le
// da ya escrito con símbolos, a él y a quien luego comprueba.
abstract final class Aclaraciones {
  static const _n = r'(-?\d+(?:[.,]\d+)?)(?![\d.,]*\d)(\s*%)?';
  static final _limites = <(RegExp, String, String)>[
    (_re('a partir de(?: los| las)?'), '>=', '<'),
    (_re(r'(?:al menos|como m[ií]nimo|m[ií]nimo(?: de)?|desde)'), '>=', '<'),
    (_re(r'(?:m[aá]s de|por encima de|superior(?:es)? a|mayor(?:es)? (?:que|de)|supera(?:n|r)?(?: los| las)?)'), '>', '<='),
    (_re(r'(?:menos de|por debajo de|inferior(?:es)? a|menor(?:es)? (?:que|de))'), '<', '>='),
    (_re(r'(?:hasta|como m[aá]ximo|m[aá]ximo(?: de)?|no m[aá]s de)'), '<=', '>'),
  ];
  static RegExp _re(String s) => RegExp('(?<!\\w)$s\\s+$_n', caseSensitive: false);

  static List<String> de(String encargo) {
    final out = <String>{};
    final rango = RegExp(r'\b(?:de|entre|desde)\s+(-?\d+)\s+(?:a|y|hasta)\s+(-?\d+)\b', caseSensitive: false);
    for (final m in rango.allMatches(encargo)) {
      out.add('«${m[0]}» incluye los dos extremos: ${m[1]} y ${m[2]} valen.');
    }
    final resto = encargo.replaceAll(rango, '');
    for (final (re, op, contrario) in _limites) {
      for (final m in re.allMatches(resto)) {
        if (m[2] != null) continue; // «más de un 10 %» no compara cantidades
        // «no más de» ya lo dice la regla de máximo.
        if (op == '>' && RegExp(r'no\s+$', caseSensitive: false).hasMatch(resto.substring(0, m.start))) continue;
        out.add('«${m[0]!.trim()}» quiere decir $op ${m[1]}. Si es $contrario ${m[1]}, esa regla NO se aplica y el valor queda igual.');
      }
    }
    for (final m in RegExp(r'(descuent\w*|rebaj\w*|quita\w*|resta\w*)[^.\n]{0,12}?(\d+(?:[.,]\d+)?)\s*%', caseSensitive: false).allMatches(encargo)) {
      final p = double.parse(m[2]!.replaceAll(',', '.'));
      if (p < 100) out.add('Descontar el ${m[2]} % es multiplicar por ${_corto(1 - p / 100)}.');
    }
    if (_decimal.hasMatch(encargo)) {
      out.add('Las divisiones se hacen con decimales, nunca división entera, y se redondea solo al final.');
    }
    if (RegExp(r'\b(cada|todo) (grupo|secuencia|racha|conjunto) de\b|\b(uno o m[aá]s|varios) seguidos\b', caseSensitive: false).hasMatch(encargo)) {
      out.add('Varios seguidos cuentan como UN solo grupo y se cambian todos juntos por uno, no uno a uno (en una expresión regular, con +).');
    }
    return out.take(7).toList();
  }

  static final _decimal = RegExp(r'\bdecimal(es)?\b', caseSensitive: false);

  /// En estos lenguajes `5 / 9` da 0. Si el encargo pide decimales, el divisor
  /// escrito como entero pasa a decimal: en Ruby siempre, porque el otro número
  /// puede llegar entero; en los demás, solo entre dos números escritos.
  static String divisiones(String extension, String encargo, String codigo) {
    if (!_decimal.hasMatch(encargo)) return codigo;
    final re = switch (extension) {
      'rb' => RegExp(r'([\w)\]] *)/( *)(\d+)(?![\w.])'),
      'c' || 'cpp' || 'java' || 'go' || 'cs' => RegExp(r'((?<![\w.])\d+ *)/( *)(\d+)(?![\w.])'),
      _ => null
    };
    if (re == null) return codigo;
    return codigo.split('\n').map((l) => RegExp(r'^\s*(#|//|\*)').hasMatch(l) || l.contains(RegExp('["\'`]'))
        ? l : l.replaceAllMapped(re, (m) => '${m[1]}/${m[2]}${m[3]}.0')).join('\n');
  }

  static String _corto(double x) => x.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '');

  /// [encargo] con las aclaraciones detrás, o igual si no hay ninguna.
  static String con(String encargo) {
    final l = de(encargo);
    return l.isEmpty ? encargo : '$encargo\nAclaraciones:\n${l.map((x) => '- $x').join('\n')}';
  }
}
