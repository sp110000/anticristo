// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/salida_pruebas.dart
//
// pytest enseña veinte líneas de sus tripas antes de decir qué falla. Recortadas a lo
// que cabe, al modelo no le llegaba el error.
import 'project_team.dart';

abstract final class SalidaPruebas {
  static final _bloque = RegExp(r'^_{3,} .+ _{3,}$', multiLine: true);
  static final _dice = RegExp(r'^(?:E\s|>\s)');

  /// Lo que dice [salida] en [max] letras, empezando por lo que importa.
  static String breve(String salida, int max) {
    final bloques = _bloque.allMatches(salida).toList();
    if (bloques.isEmpty) return ProjectTeam.clip(salida, max);
    final vistos = <String>{}, out = <String>[];
    for (final (i, m) in bloques.indexed) {
      final fin = i + 1 < bloques.length ? bloques[i + 1].start : salida.length;
      final dice = [
        for (final l in salida.substring(m.end, fin).split('\n'))
          if (_dice.hasMatch(l)) l.replaceFirst(RegExp(r'^E {3}'), 'E ').trimRight()
      ];
      // El mismo error en cada archivo que lo importa no dice nada nuevo.
      if (dice.isNotEmpty && vistos.add(dice.join('\n'))) {
        out.add('${m[0]!.replaceAll(RegExp(r'^_+ | _+$'), '')}\n${dice.join('\n')}');
      }
    }
    return ProjectTeam.clip(out.isEmpty ? salida : out.join('\n'), max);
  }
}
