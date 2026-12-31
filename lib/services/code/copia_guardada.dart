// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/copia_guardada.dart
//
// La copia de trabajo en JSON, para seguir otro día. La usan la app y la
// terminal: lleva el original de cada archivo, y si el proyecto ha cambiado
// entretanto no se pisa nada.

import 'repository.dart';
import 'texto/fusion.dart';

abstract final class CopiaGuardada {
  static Map<String, dynamic> de(LocalRepo r) {
    final f = r.files;
    return {
      'v': 2,
      'cambios': {for (final n in f.modified) n: f.contents(n)},
      'creados': f.created.toList(),
      'borrados': f.deleted.toList(),
      'porRevisar': f.porRevisar.toList(),
      'antes': {
        for (final n in f.modified.followedBy(f.deleted))
          if (!f.created.contains(n)) n: r.original(n)
      },
    };
  }

  /// Vuelve a poner la copia en [r]. Devuelve lo que no se ha aplicado porque el
  /// archivo ha cambiado en las mismas líneas (ruta → lo que tenía la copia) y lo
  /// que sí se ha podido unir con los cambios del proyecto. Un borrado no se repite si
  /// el archivo ha cambiado: va en `sinBorrar`.
  static ({Map<String, String> conflictos, List<String> unidos, List<String> sinBorrar}) aplicar(
      LocalRepo r, Map<String, dynamic> j) {
    final conflictos = <String, String>{};
    final unidos = <String>[], sinBorrar = <String>[];
    final cambios = (j['cambios'] as Map? ?? {}).cast<String, String>();
    final creados = {...(j['creados'] as List? ?? []).cast<String>()};
    final antes = (j['antes'] as Map? ?? {}).cast<String, String>();
    final f = r.files;
    cambios.forEach((n, t) {
      final existe = f.names.contains(n);
      if (creados.contains(n)) {
        if (!existe) {
          f.create(n, t);
        } else if (f.contents(n) != t) {
          conflictos[n] = t;
        }
      } else if (existe && r.original(n) == antes[n]) {
        f.updateCopy(n, t, r.original(n));
      } else if (!existe) {
        conflictos[n] = t;
      } else if (f.contents(n) != t) {
        final u = antes[n] == null ? null : Fusion.unir(antes[n]!, t, r.original(n));
        if (u == null || u.choques.isNotEmpty) {
          conflictos[n] = t;
        } else {
          f.updateCopy(n, u.texto, r.original(n));
          unidos.add(n);
        }
      }
    });
    for (final n in (j['borrados'] as List? ?? []).cast<String>()) {
      if (!f.names.contains(n)) continue;
      r.original(n) == antes[n] ? f.delete(n, antes[n]!) : sinBorrar.add(n);
    }
    f.porRevisar.addAll((j['porRevisar'] as List? ?? []).cast<String>());
    return (conflictos: conflictos, unidos: unidos, sinBorrar: sinBorrar);
  }
}
