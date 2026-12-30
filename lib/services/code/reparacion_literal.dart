// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.

/// Propuesta limitada a un valor numérico devuelto literalmente. El mensaje
/// de una prueba no puede seleccionar rutas, operadores ni código ejecutable.
abstract final class ReparacionLiteral {
  static bool esEncargo(String objetivo) =>
      RegExp(r'\b(corrige|repara|arregla|fix|repair)\b', caseSensitive: false).hasMatch(objetivo) &&
      RegExp(r'\b(fallo|pruebas?|tests?|failing)\b', caseSensitive: false).hasMatch(objetivo);

  static bool hayRetorno(String texto) => _retorno.hasMatch(texto);

  static final _fallo = RegExp(
      r'\b(?:expected|esperado)\s*:?\s*<?(-?(?:0|[1-9]\d{0,8}))>?\s*[,;]?\s*'
      r'(?:but was|got|actual|obtenido|recibido)\s*:?\s*<?(-?(?:0|[1-9]\d{0,8}))>?(?=\s|$)',
      caseSensitive: false);
  static final _retorno = RegExp(
      r'^[ \t]*(?:if[ \t]*\([^;{}\n]*\)[ \t]*)?return[ \t]+(-?\d+)[ \t]*;?[ \t]*\r?$',
      multiLine: true);

  static ({String antes, String despues})? proponer(
      String fuente, String error, Iterable<String> pruebas) {
    final fallos = _fallo.allMatches(error).take(2).toList();
    if (fallos.length != 1) return null;
    final esperado = fallos.single[1]!, actual = fallos.single[2]!;
    if (actual == esperado || esperado == '-0') return null;
    final destinos = _retorno.allMatches(fuente).where((m) => m[1] == actual).take(2).toList();
    if (destinos.length != 1) return null;
    // Corroborar la expectativa en una comprobación ya existente, no solo en stdout.
    final asercion = RegExp(r'(?:!=|==|,\s*)\s*' + RegExp.escape(esperado) + r'(?=\s*[,);:\n])');
    if (!pruebas.any(asercion.hasMatch)) return null;
    final linea = destinos.single[0]!;
    final pos = linea.lastIndexOf(actual);
    return (antes: linea, despues: linea.replaceRange(pos, pos + actual.length, esperado));
  }
}
