// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/vector_math.dart
//
// Cómo se guardan los vectores de los fragmentos: sus números de 32 bits, uno
// detrás de otro. Dart puro (sin Flutter/Drift): testeable con `dart test`.

import 'dart:convert';
import 'dart:typed_data';

Uint8List bytesDeVector(List<double> v) =>
    Float32List.fromList(v).buffer.asUint8List();

/// Vacío si el tamaño no cuadra (una base dañada): el fragmento se recalcula.
Float32List vectorDeBytes(Uint8List b) {
  if (b.length % 4 != 0) return Float32List(0);
  // SQLite puede dar los bytes en una posición que no admite números de 32 bits.
  return (b.offsetInBytes % 4 == 0 ? b : Uint8List.fromList(b))
      .buffer
      .asFloat32List(b.offsetInBytes % 4 == 0 ? b.offsetInBytes : 0, b.length ~/ 4);
}

/// El formato anterior (texto JSON). `null` si no hay vector o no se entiende.
List<double>? vectorDeJson(String s) {
  try {
    final v = [for (final x in jsonDecode(s) as List) (x as num).toDouble()];
    return v.isEmpty ? null : v;
  } catch (_) {
    return null;
  }
}
