// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/js_local_io.dart

import 'dart:convert';

import 'package:anticristo_js/anticristo_js.dart';

import 'code_agent.dart';
import 'js_local.dart';
import 'suite_js.dart';

final String? version = versionJs();
bool get disponible => version != null;

EjecucionJs? _activa;
void detener() => _activa?.cancelar();

Future<TestResult> probar(Map<String, String> archivos) async {
  final datos = jsonEncode(jsonEncode(archivos));
  final e = _activa = EjecucionJs('($suiteJs)(JSON.parse($datos))');
  try {
    final r = await e.resultado;
    return switch (r.estado) {
      EstadoJs.correcto => JsLocal.informe(r.texto),
      EstadoJs.agotado => (
          passed: false,
          output: 'Tiempo agotado: ¿hay un bucle infinito?'
        ),
      _ => (passed: false, output: r.texto),
    };
  } finally {
    if (identical(_activa, e)) _activa = null;
  }
}
