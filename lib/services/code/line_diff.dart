// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/line_diff.dart
//
// Diferencias línea a línea (LCS) entre dos textos, para mostrar al usuario
// qué cambiaría un fichero ANTES de aplicarlo. Lógica pura y probada.

enum DiffOp { igual, quitada, anadida }

class DiffLine {
  final DiffOp op;
  final String texto;
  const DiffLine(this.op, this.texto);

  @override
  String toString() =>
      '${op == DiffOp.igual ? ' ' : op == DiffOp.quitada ? '-' : '+'}$texto';
}

class LineDiff {
  /// Límite de líneas×líneas para la tabla LCS (memoria). Por encima se
  /// devuelve «todo quitado / todo añadido».
  static const int maxCeldas = 4000000;

  static List<String> _lineas(String s, bool normalizar) {
    final l = (normalizar ? s.replaceAll('\r\n', '\n') : s).split('\n');
    if (l.isNotEmpty && l.last.isEmpty) l.removeLast();
    return l;
  }

  /// Diferencias de [antes] a [despues]. Con [normalizar], un cambio de CRLF a
  /// LF no cuenta como diferencia; un parche exacto necesita `false`.
  static List<DiffLine> calcular(String antes, String despues,
      {bool normalizar = true}) {
    final a = _lineas(antes, normalizar), b = _lineas(despues, normalizar);
    // Prefijo y sufijo comunes fuera de la tabla (lo habitual en un cambio).
    var ini = 0;
    while (ini < a.length && ini < b.length && a[ini] == b[ini]) {
      ini++;
    }
    var finA = a.length, finB = b.length;
    while (finA > ini && finB > ini && a[finA - 1] == b[finB - 1]) {
      finA--;
      finB--;
    }
    final out = <DiffLine>[
      for (var i = 0; i < ini; i++) DiffLine(DiffOp.igual, a[i])
    ];
    final n = finA - ini, m = finB - ini;
    if (n * m > maxCeldas) {
      out
        ..addAll(
            [for (var i = ini; i < finA; i++) DiffLine(DiffOp.quitada, a[i])])
        ..addAll(
            [for (var j = ini; j < finB; j++) DiffLine(DiffOp.anadida, b[j])]);
    } else {
      // Tabla LCS (longitud de la subsecuencia común desde i, j).
      final t = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
      for (var i = n - 1; i >= 0; i--) {
        for (var j = m - 1; j >= 0; j--) {
          t[i][j] = a[ini + i] == b[ini + j]
              ? t[i + 1][j + 1] + 1
              : (t[i + 1][j] >= t[i][j + 1] ? t[i + 1][j] : t[i][j + 1]);
        }
      }
      var i = 0, j = 0;
      while (i < n && j < m) {
        if (a[ini + i] == b[ini + j]) {
          out.add(DiffLine(DiffOp.igual, a[ini + i]));
          i++;
          j++;
        } else if (t[i + 1][j] >= t[i][j + 1]) {
          out.add(DiffLine(DiffOp.quitada, a[ini + i]));
          i++;
        } else {
          out.add(DiffLine(DiffOp.anadida, b[ini + j]));
          j++;
        }
      }
      for (; i < n; i++) {
        out.add(DiffLine(DiffOp.quitada, a[ini + i]));
      }
      for (; j < m; j++) {
        out.add(DiffLine(DiffOp.anadida, b[ini + j]));
      }
    }
    for (var k = finA; k < a.length; k++) {
      out.add(DiffLine(DiffOp.igual, a[k]));
    }
    return out;
  }

  /// Número de líneas añadidas y quitadas.
  static (int, int) resumen(List<DiffLine> d) => (
        d.where((l) => l.op == DiffOp.anadida).length,
        d.where((l) => l.op == DiffOp.quitada).length,
      );
}

/// Marca con la que el modelo indica a qué fichero va un bloque de código:
/// primera línea `// archivo: ruta/relativa.ext` (o `#`, `--`, `<!--`).
class MarcaArchivo {
  static final RegExp _re = RegExp(
      r'^\s*(?://|#|--|<!--|/\*)\s*(?:archivo|fichero|file)\s*:\s*([^\s*>]+)',
      caseSensitive: false);

  /// Ruta indicada en la primera línea de [codigo], o `null`.
  static String? ruta(String codigo) {
    final primera = codigo.split('\n').first;
    final m = _re.firstMatch(primera);
    if (m == null) return null;
    final r = m.group(1)!.replaceAll('\\', '/');
    // Nunca rutas absolutas ni que salgan de la carpeta del proyecto.
    if (r.startsWith('/') || RegExp(r'^[a-zA-Z]:').hasMatch(r)) return null;
    if (r.split('/').contains('..')) return null;
    return r;
  }

  /// [codigo] sin la línea de la marca (lo que se escribiría en el fichero).
  static String sinMarca(String codigo) {
    final i = codigo.indexOf('\n');
    return i < 0 ? '' : codigo.substring(i + 1);
  }
}
