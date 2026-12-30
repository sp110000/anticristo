// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/texto/difusa.dart
//
// Encontrar un archivo escribiendo unas pocas letras suyas («tcode» →
// tarea_code.dart). Puntuación portada a Dart de Visual Studio Code
// (src/vs/base/common/fuzzyScorer.ts), con licencia MIT:
// Copyright (c) Microsoft Corporation. Ver assets/licencias/vscode.txt.

import 'dart:math' as math;
import 'dart:typed_data';

abstract final class Difusa {
  /// Lo que [consulta] se parece a [texto]; 0 si no están todas sus letras y en
  /// orden. Puntúan más las seguidas, las de principio de palabra y las que
  /// coinciden en mayúsculas.
  static int puntos(String texto, String consulta) {
    final n = consulta.length, m = texto.length;
    if (n == 0 || m < n || n > 100) return 0;
    final q = consulta.toLowerCase(), t = texto.toLowerCase();
    if (q.length != n || t.length != m) return 0;
    var k = 0;
    for (var j = 0; j < m && k < n; j++) {
      if (_igual(q.codeUnitAt(k), t.codeUnitAt(j))) k++;
    }
    if (k < n) return 0;
    var antes = Int32List(m), rachaAntes = Int32List(m);
    for (var i = 0; i < n; i++) {
      final ahora = Int32List(m), racha = Int32List(m);
      for (var j = 0; j < m; j++) {
        final lado = j == 0 ? 0 : ahora[j - 1];
        ahora[j] = lado;
        if (!_igual(q.codeUnitAt(i), t.codeUnitAt(j))) continue;
        final diagonal = i > 0 && j > 0 ? antes[j - 1] : 0;
        if (i > 0 && diagonal == 0) continue;
        final seguidas = i > 0 && j > 0 ? rachaAntes[j - 1] : 0;
        final p = diagonal + _letra(consulta, i, texto, j, seguidas);
        if (p >= lado) {
          ahora[j] = p;
          racha[j] = seguidas + 1;
        }
      }
      antes = ahora;
      rachaAntes = racha;
    }
    return antes[m - 1];
  }

  static bool _barra(int c) => c == 0x2F || c == 0x5C;
  static bool _igual(int a, int b) => a == b || _barra(a) && _barra(b);

  static int _letra(String q, int i, String t, int j, int seguidas) {
    var p = 1;
    if (seguidas > 0) p += math.min(seguidas, 3) * 6 + math.max(0, seguidas - 3) * 3;
    final c = t.codeUnitAt(j);
    if (q.codeUnitAt(i) == c) p++;
    if (j == 0) return p + 8;
    final previa = t.codeUnitAt(j - 1);
    if (_barra(previa)) return p + 5;
    if ('_-. \'":'.codeUnits.contains(previa)) return p + 4;
    return c >= 0x41 && c <= 0x5A && seguidas == 0 ? p + 2 : p;
  }

  /// Las rutas que casan con [consulta], mejor primero. Acertar en el nombre del
  /// archivo vale más que en sus carpetas, y más aún si empieza así.
  static List<String> rutas(Iterable<String> rutas, String consulta, {int max = 40}) {
    final q = consulta.trim().replaceAll(RegExp(r'\s+'), '');
    if (q.isEmpty) return const [];
    final notas = <(int, String)>[];
    for (final r in rutas) {
      final nombre = r.substring(r.lastIndexOf('/') + 1);
      final enNombre = q.contains('/') ? 0 : puntos(nombre, q);
      final p = r == q
          ? 1 << 18
          : enNombre > 0
              ? (nombre.toLowerCase().startsWith(q.toLowerCase()) ? 1 << 17 : 1 << 16) + enNombre
              : puntos(r, q);
      if (p > 0) notas.add((p, r));
    }
    int nombre(String r) => r.length - r.lastIndexOf('/');
    notas.sort((a, b) => [
          b.$1.compareTo(a.$1),
          nombre(a.$2).compareTo(nombre(b.$2)),
          a.$2.length.compareTo(b.$2.length),
          a.$2.compareTo(b.$2),
        ].firstWhere((x) => x != 0, orElse: () => 0));
    return [for (final n in notas.take(max)) n.$2];
  }
}
