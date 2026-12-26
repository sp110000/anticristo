// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/verja.dart
//
// La verja de verificación: lo que separa a Anticristo de los analizadores que
// ahogan en ruido. No basta con detectar por patrón; hay que DEMOSTRAR.
//
//   1. Se genera un PoC (una prueba que debería disparar la vulnerabilidad) y se
//      ejecuta sobre el código actual. Si no dispara, el hallazgo baja a «duda»
//      (posible falso positivo), no se reporta como real.
//   2. Si dispara, queda «confirmada». Entonces se propone el arreglo y se exige:
//        · que el PoC ya no dispare (cierra el hueco), y
//        · que la batería de pruebas del proyecto siga pasando (no rompe nada).
//      Solo entonces el arreglo es «verificado».
//
// El motor real (modelo + aislamiento de ejecución) se inyecta; así la lógica se
// prueba sin modelo, igual que el resto de Anticristo Code.

import 'hallazgo.dart';

/// Operaciones que la verja necesita del exterior. Las implementa el motor real
/// (LLM + ejecución aislada); en las pruebas se inyecta un doble.
abstract class MotorVerja {
  /// Genera un PoC que debería disparar [h]. `null` si no se pudo.
  Future<String?> generarPoc(Hallazgo h, Map<String, String> codigo);

  /// Ejecuta el PoC sobre [codigo]. `true` = la vulnerabilidad se dispara.
  Future<bool> disparaPoc(String poc, Map<String, String> codigo);

  /// Propone el arreglo: los archivos ya parcheados. `null` si no se pudo.
  Future<Map<String, String>?> generarArreglo(
      Hallazgo h, Map<String, String> codigo);

  /// Ejecuta la batería de pruebas existente del proyecto. `true` = todo pasa.
  Future<bool> pruebasPasan(Map<String, String> codigo);
}

/// Resultado de pasar un hallazgo por la verja.
class ResultadoVerja {
  /// El hallazgo con el estado ya actualizado.
  final Hallazgo hallazgo;

  /// Archivos parcheados, solo si el arreglo quedó verificado.
  final Map<String, String>? arreglo;

  /// El arreglo cierra el hueco y no rompe nada.
  final bool arregloVerificado;

  /// Explicación en español de qué pasó.
  final String motivo;

  const ResultadoVerja(
      this.hallazgo, this.arreglo, this.arregloVerificado, this.motivo);
}

class Verja {
  final MotorVerja motor;
  Verja(this.motor);

  Future<ResultadoVerja> verificar(
      Hallazgo h, Map<String, String> codigo) async {
    // Paso 1 · demostrar (los hallazgos ya confirmados por formato lo saltan).
    String? poc;
    if (h.estado != EstadoHallazgo.confirmada) {
      poc = await motor.generarPoc(h, codigo);
      if (poc == null) {
        return ResultadoVerja(h.con(EstadoHallazgo.sinProbar), null, false,
            'No se pudo generar un PoC: queda sin demostrar.');
      }
      if (!await motor.disparaPoc(poc, codigo)) {
        return ResultadoVerja(h.con(EstadoHallazgo.duda), null, false,
            'El PoC no disparó la vulnerabilidad: posible falso positivo.');
      }
    }
    final confirmada = h.con(EstadoHallazgo.confirmada);

    // Paso 2 · arreglar y exigir prueba.
    final arreglo = await motor.generarArreglo(confirmada, codigo);
    if (arreglo == null) {
      return ResultadoVerja(
          confirmada, null, false, 'Confirmada, pero sin arreglo propuesto.');
    }
    if (poc != null && await motor.disparaPoc(poc, arreglo)) {
      return ResultadoVerja(confirmada, null, false,
          'El arreglo NO cierra el hueco: el PoC sigue disparando.');
    }
    if (!await motor.pruebasPasan(arreglo)) {
      return ResultadoVerja(confirmada, null, false,
          'El arreglo rompe pruebas existentes: rechazado.');
    }
    return ResultadoVerja(confirmada, arreglo, true,
        'Arreglo verificado: cierra el hueco y no rompe nada.');
  }
}
