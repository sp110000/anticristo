// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/js_local.dart
//
// Pruebas de JavaScript en una VM QuickJS aislada: WebAssembly en el navegador
// y nativa (packages/anticristo_js) en Android, Linux y Windows.

import 'dart:convert';

import 'code_agent.dart';
import 'js_local_io.dart' if (dart.library.js_interop) 'js_local_web.dart'
    as motor;

class JsLocal {
  static final esPrueba = RegExp(r'\.test\.c?js$');

  /// ¿Hay motor en este dispositivo? (No comprueba el proyecto.)
  static bool get disponible => motor.disponible;
  static String? get version => motor.version;

  static Future<TestResult> probar(Map<String, String> archivos) async {
    final fuentes = {
      for (final e in archivos.entries)
        if (RegExp(r'\.(c?js|json)$').hasMatch(e.key)) e.key: e.value
    };
    if (!fuentes.keys.any(esPrueba.hasMatch)) {
      return (
        passed: false,
        output: 'No hay pruebas de JavaScript (.test.js o .test.cjs).'
      );
    }
    return motor.probar(fuentes);
  }

  static void detener() => motor.detener();

  /// Traduce el informe de `suite.js`.
  static TestResult informe(String? json) {
    try {
      final m = jsonDecode(json ?? '') as Map;
      final n = m['correctas'], a = m['aserciones'];
      return (
        passed: m['passed'] == true,
        output: '${m['output']}\n'
            '$n pruebas correctas, ${m['fallos']} fallos, '
            '$a aserciones correctas en QuickJS'
            '${m['omitidas'] == 0 ? '' : ', ${m['omitidas']} omitidas'}',
      );
    } on FormatException {
      return (
        passed: false,
        output: 'Una prueba asíncrona no terminó (promesa sin resolver).'
      );
    }
  }
}
