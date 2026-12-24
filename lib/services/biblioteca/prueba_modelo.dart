// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/biblioteca/prueba_modelo.dart
//
// Comprueba en el dispositivo hasta dónde llega un modelo: escribir texto y
// después una tarea real con herramientas (arreglar una suma con su prueba).

import '../code/browser_project.dart';
import '../code/code_agent.dart';
import '../code/context_policy.dart';
import '../code/tarea_code.dart';
import '../code/memory_repo.dart';

class ResultadoPrueba {
  final bool genera;

  /// `null` si no se pudo probar (sin motor de JavaScript).
  final bool? resuelve;
  final String detalle;
  const ResultadoPrueba(this.genera, this.resuelve, this.detalle);
}

Future<ResultadoPrueba> probarModelo(Generar generar, int contexto,
    {required bool Function() parado, void Function(String)? log}) async {
  final t = await generar(
      'Respondes en español, con una sola frase breve.', 'Saluda.',
      maxTokens: 32);
  if (t.trim().isEmpty) {
    return const ResultadoPrueba(false, null, 'No escribió nada.');
  }
  final repo = MemoryRepo({...BrowserProject.example().base});
  if (!repo.canTest) {
    return ResultadoPrueba(true, null,
        'Escribe: «${t.trim()}». Aquí no hay motor de JavaScript para probar una tarea.');
  }
  final r = await TareaCode(
          repo, ContextPolicy(contexto), generar, log ?? (_) {}, parado)
      .ejecutar('La función suma de src/suma.js resta en vez de sumar. Corrígela.',
          ModoCode.programar);
  return ResultadoPrueba(
      true,
      r.verificado || r.duda,
      r.verificado || r.duda
          ? 'Escribe y ha corregido un fallo con sus pruebas.'
          : 'Escribe, pero no resolvió la tarea de prueba. Puede servir para chat y preguntas.');
}
