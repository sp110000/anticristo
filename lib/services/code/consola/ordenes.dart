// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/consola/ordenes.dart
//
// Qué quiere decir lo que se escribe detrás de `intelligence-code`.

import 'dart:io';

/// Las órdenes sueltas y cuántas palabras necesitan, contándose a sí mismas.
const ordenesSueltas = {
  'probe': 2, 'parallel': 3, 'test': 1, 'compilar': 1, 'memoria': 1, 'seguridad': 1, 'map': 2, //
  'search': 2, 'git': 2, 'ask': 3, 'repair': 3, 'team': 3, 'task': 3, 'plan': 3, 'serve': 2, 'resume': 2,
};

/// ¿Abre la conversación? Sin nada, o con un modelo o una carpeta de modelos. Una
/// orden gana a una carpeta que se llame igual: casi todo proyecto tiene `test`.
bool abreConversacion(List<String> args) {
  final sueltas = args.where((a) => !a.startsWith('--')).toList();
  if (sueltas.isEmpty) return true;
  final a = sueltas.first;
  return sueltas.length == 1 && !ordenesSueltas.containsKey(a) &&
      (a.endsWith('.gguf') || Directory(a).existsSync());
}
