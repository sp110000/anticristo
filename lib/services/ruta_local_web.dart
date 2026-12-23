// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/ruta_local_web.dart
import 'dart:typed_data';

const bool rutasDisponibles = false;

Future<int> tamanoRuta(String ruta) => throw UnsupportedError('Web');
Future<Uint8List> leerRuta(String ruta) => throw UnsupportedError('Web');
Future<void> escribirRuta(String ruta, List<int> bytes) =>
    throw UnsupportedError('Web');
