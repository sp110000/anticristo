// Contratos locales que se pueden comprobar sin cargar un modelo ni un SDK.
abstract final class ContratoCode {
  static final _cjs = RegExp(r'\.c?js$');
  static final _exporta = RegExp(r'^\s*module\s*\.\s*exports\s*=(?!=)', multiLine: true);
  static final _miembro = RegExp(
      r'^\s*(?:module\s*\.\s*)?exports\s*\.\s*([a-zA-Z_$][\w$]*)\s*=(?!=)',
      multiLine: true);
  static final _cambioApi = RegExp(
      r'\b(?:elimina\w*|quita\w*|renombra\w*|cambia\w*|migra\w*|convierte\w*|remove|rename|change|convert|migrate)\b[^.\n]{0,65}\b(?:exports?\w*|api|esm|es modules?|commonjs|módulo)\b',
      caseSensitive: false);

  static String perdida(String ruta, String antes, String despues, String objetivo) {
    if (!_cjs.hasMatch(ruta) || _cambioApi.hasMatch(objetivo)) return '';
    if (_exporta.hasMatch(antes) && !_exporta.hasMatch(despues)) {
      return 'falta module.exports en $ruta. Conserva cómo se importa el módulo';
    }
    final nombres = _miembro.allMatches(despues).map((e) => e[1]!).toSet();
    for (final objeto in RegExp(r'module\s*\.\s*exports\s*=\s*\{([^}]*)\}').allMatches(despues)) {
      for (final campo in objeto[1]!.split(',')) {
        nombres.add(campo.split(':').first.trim());
      }
    }
    for (final m in _miembro.allMatches(antes)) {
      final nombre = m[1]!;
      if (!nombres.contains(nombre)) return 'falta la exportación $nombre en $ruta';
    }
    return '';
  }

  // Caso inequívoco: dos operandos en el mismo orden, sin declaraciones,
  // efectos laterales ni comentarios adicionales. Solo se traslada el operador.
  static final _flecha = RegExp(
      r'^\s*module\.exports\s*=\s*\(\s*(\w+)\s*,\s*(\w+)\s*\)\s*=>\s*\1\s*([+*/%-])\s*\2\s*;?\s*$');
  static final _funcion = RegExp(
      r'^\s*function\s+\w+\s*\(\s*(\w+)\s*,\s*(\w+)\s*\)\s*\{\s*return[ \t]+\1\s*([+*/%-])\s*\2\s*;?\s*\}\s*;?\s*$');

  static String minimo(String ruta, String antes, String propuesta, String objetivo) {
    if (!_cjs.hasMatch(ruta) || _cambioApi.hasMatch(objetivo)) return propuesta;
    final a = _flecha.firstMatch(antes);
    final b = _funcion.firstMatch(propuesta);
    if (a == null || b == null || a[1] != b[1] || a[2] != b[2] || a[3] == b[3]) {
      return propuesta;
    }
    final pos = antes.indexOf(a[3]!, antes.indexOf('=>') + 2);
    return antes.replaceRange(pos, pos + 1, b[3]!);
  }

  static final _fallo = RegExp(
      r'^\s*(?:not ok(?: \d+ -)?|FAIL(?:ED)?|ERROR)\s+(.+?)(?:\s*:\s*([a-zA-Z]+Error)\b.*)?$');
  static Set<String> _firmas(String salida, Set<String> pruebas) {
    final firmas = <String>{};
    for (final linea in salida.split('\n')) {
      final m = _fallo.firstMatch(linea);
      if (m == null) continue;
      final ruta = pruebas.where(linea.contains).firstOrNull;
      if (ruta == null) continue;
      final caso = m[1]!.split(': ').first;
      firmas.add('$ruta|$caso|${m[2] ?? ''}');
    }
    return firmas;
  }

  static bool regresion(String inicial, String actual, Set<String> pruebas) {
    if (inicial.isEmpty) return pruebas.any(actual.contains);
    final antes = _firmas(inicial, pruebas);
    if (antes.isEmpty) return false;
    return _firmas(actual, pruebas).difference(antes).isNotEmpty;
  }
}
