// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/line_diff.dart
//
// Diferencias línea a línea entre dos textos, para mostrar al usuario
// qué cambiaría un fichero ANTES de aplicarlo. Lógica pura y probada.

import 'texto/diferencias.dart';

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
    final out = <DiffLine>[];
    var i = 0;
    for (final t in Diferencias.calcular(a, b)) {
      for (; i < t.a0; i++) {
        out.add(DiffLine(DiffOp.igual, a[i]));
      }
      for (; i < t.a1; i++) {
        out.add(DiffLine(DiffOp.quitada, a[i]));
      }
      for (var j = t.b0; j < t.b1; j++) {
        out.add(DiffLine(DiffOp.anadida, b[j]));
      }
    }
    for (; i < a.length; i++) {
      out.add(DiffLine(DiffOp.igual, a[i]));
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
