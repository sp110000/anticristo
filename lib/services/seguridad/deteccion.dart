// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/deteccion.dart
//
// Fase 4 (defensa): reglas de detección al estilo Sigma y su verificación. Igual
// que un arreglo no vale sin prueba, una regla de detección no vale hasta que
// demuestra que DISPARA con eventos de ataque y CALLA con eventos benignos. Así
// no se entregan reglas ruidosas ni ciegas. Offline, sin red.

import 'hallazgo.dart';

enum Operador { igual, contiene, regex }

/// Una condición sobre un campo del evento.
class Condicion {
  final String campo;
  final Operador operador;
  final String valor;
  const Condicion(this.campo, this.operador, this.valor);

  bool casa(Map<String, String> evento) {
    final v = evento[campo];
    if (v == null) return false;
    switch (operador) {
      case Operador.igual:
        return v == valor;
      case Operador.contiene:
        return v.toLowerCase().contains(valor.toLowerCase());
      case Operador.regex:
        return RegExp(valor, caseSensitive: false).hasMatch(v);
    }
  }
}

/// Una regla de detección: todas las condiciones en Y (AND).
class ReglaDeteccion {
  final String titulo;
  final Severidad nivel;
  final List<Condicion> condiciones;
  const ReglaDeteccion(this.titulo, this.nivel, this.condiciones);

  bool evalua(Map<String, String> evento) =>
      condiciones.isNotEmpty && condiciones.every((c) => c.casa(evento));
}

/// Resultado de verificar una regla contra muestras.
class VerificacionDeteccion {
  final bool ok;
  final List<String> fallos;
  const VerificacionDeteccion(this.ok, this.fallos);
}

class Detector {
  /// Una regla solo es buena si dispara con TODOS los ataques y con NINGÚN
  /// benigno. Devuelve qué falló para poder corregirla.
  static VerificacionDeteccion verificar(
    ReglaDeteccion regla, {
    required List<Map<String, String>> ataques,
    required List<Map<String, String>> benignos,
  }) {
    final fallos = <String>[];
    if (regla.condiciones.isEmpty) {
      fallos.add('La regla no tiene condiciones: dispararía con todo o con nada.');
    }
    for (var i = 0; i < ataques.length; i++) {
      if (!regla.evalua(ataques[i])) {
        fallos.add('No dispara con el ataque #${i + 1} (falso negativo).');
      }
    }
    for (var i = 0; i < benignos.length; i++) {
      if (regla.evalua(benignos[i])) {
        fallos.add('Dispara con el evento benigno #${i + 1} (falso positivo).');
      }
    }
    return VerificacionDeteccion(fallos.isEmpty, fallos);
  }
}
