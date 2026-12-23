// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/ruta_local_io.dart
import 'dart:io';
import 'dart:typed_data';

const bool rutasDisponibles = true;

Future<int> tamanoRuta(String ruta) => File(ruta).length();
Future<Uint8List> leerRuta(String ruta) => File(ruta).readAsBytes();

/// No sobrescribe: exportar nunca puede llevarse por delante otro archivo.
Future<void> escribirRuta(String ruta, List<int> bytes) async {
  final f = File(ruta);
  await f.create(exclusive: true);
  await f.writeAsBytes(bytes, flush: true);
}
