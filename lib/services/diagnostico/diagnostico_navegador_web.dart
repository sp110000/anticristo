// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/diagnostico/diagnostico_navegador_web.dart
//
// Variante web: lee `globalThis.lili.diagnostico()` (web/wllama_glue.js).

import 'dart:convert';
import 'dart:js_interop';

import '../storage/web_glue.dart';

const bool diagnosticoDisponible = true;

Future<Map<String, dynamic>?> leerDiagnostico() async {
  final glue = liliGlue;
  if (glue == null) return null;
  final s = (await glue.diagnostico().toDart).toDart;
  return jsonDecode(s) as Map<String, dynamic>;
}

Future<Map<String, dynamic>?> probarEscritura(int mb) async {
  final glue = liliGlue;
  if (glue == null) return null;
  final s = (await glue.probarEscritura(mb).toDart).toDart;
  return jsonDecode(s) as Map<String, dynamic>;
}

void borrarErroresAnotados() => liliGlue?.borrarErrores();

/// Anota [mensaje] en «Últimos errores» del diagnóstico.
void anotarEnNavegador(String contexto, String mensaje) {
  try {
    liliGlue?.anotar(contexto, mensaje);
  } catch (_) {}
}
