// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// test/seguridad/banco_seguridad.dart
//
// La ventaja con cifras: igual que tool/banco_code.py mide al agente, esto mide
// al detector sobre un corpus etiquetado (casos con la lista de reglas que DEBEN
// salir, y casos limpios que no deben disparar nada). Da recall y precisión, sin
// modelo y offline. Vale como prueba de regresión y, más adelante, para comparar
// qué modelo tría mejor.

import 'package:vierordt/services/seguridad/auditor.dart';

/// Un caso del banco: unos archivos y las reglas que se espera detectar.
class CasoSeguridad {
  final String nombre;
  final Map<String, String> archivos;

  /// Reglas que DEBEN detectarse. Vacío = caso limpio (no debe disparar nada).
  final Set<String> esperadas;

  const CasoSeguridad(this.nombre, this.archivos, this.esperadas);
}

/// Cifras del banco.
class ResultadoBanco {
  /// Verdaderos positivos: esperadas que se detectaron.
  final int vp;

  /// Falsos positivos: reglas que saltaron sin esperarse.
  final int fp;

  /// Falsos negativos: esperadas que no se detectaron.
  final int fn;

  /// Qué falló, por caso, para poder corregirlo.
  final List<String> detalles;

  const ResultadoBanco(this.vp, this.fp, this.fn, this.detalles);

  double get recall => (vp + fn) == 0 ? 1 : vp / (vp + fn);
  double get precision => (vp + fp) == 0 ? 1 : vp / (vp + fp);

  @override
  String toString() => 'recall=${(recall * 100).toStringAsFixed(1)}% '
      'precisión=${(precision * 100).toStringAsFixed(1)}% '
      '(vp=$vp fp=$fp fn=$fn)';
}

class BancoSeguridad {
  /// Mide el detector sobre el corpus. [auditor] por defecto usa todas las reglas.
  static ResultadoBanco medir(List<CasoSeguridad> casos, {Auditor? auditor}) {
    final a = auditor ?? Auditor();
    var vp = 0, fp = 0, fn = 0;
    final detalles = <String>[];
    for (final caso in casos) {
      final halladas =
          a.auditar(caso.archivos).map((h) => h.regla).toSet();
      for (final e in caso.esperadas) {
        if (halladas.contains(e)) {
          vp++;
        } else {
          fn++;
          detalles.add('${caso.nombre}: no detectó «$e» (falso negativo)');
        }
      }
      for (final h in halladas) {
        if (!caso.esperadas.contains(h)) {
          fp++;
          detalles.add('${caso.nombre}: disparó «$h» sin esperarse (falso positivo)');
        }
      }
    }
    return ResultadoBanco(vp, fp, fn, detalles);
  }
}
