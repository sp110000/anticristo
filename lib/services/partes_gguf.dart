// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/partes_gguf.dart
//
// Nombres de un GGUF repartido en varios archivos (`…-00001-of-0000N.gguf`),
// el esquema de llama.cpp. Lógica pura: vale para rutas y para URLs.

final _parte = RegExp(r'^(.+)-(\d{5})-of-(\d{5})(\.gguf)$', caseSensitive: false);

/// Todas las partes de [nombre], en orden; solo él si no está repartido.
List<String> partesGguf(String nombre) {
  final m = _parte.firstMatch(nombre);
  final total = m == null ? 0 : int.parse(m[3]!);
  if (total < 1 || total > 1024) return [nombre];
  return [
    for (var i = 1; i <= total; i++)
      '${m![1]}-${'$i'.padLeft(5, '0')}-of-${m[3]}${m[4]}'
  ];
}
