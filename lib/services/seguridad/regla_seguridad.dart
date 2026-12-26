// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/regla_seguridad.dart
//
// Una regla determinista de detección. Deterministas a propósito: hallan los
// candidatos sin necesidad de modelo (rápidas, funcionan con un GGUF pequeño); el
// modelo solo se usa luego para triar, explicar y arreglar. Cada regla dice qué
// lenguajes mira, con qué patrón, y qué arreglo propone.

import 'hallazgo.dart';

/// Comprobación de una sola línea. Si la línea casa con [patron] y además pasa
/// el filtro opcional [cuando], se emite un hallazgo.
class ReglaSeguridad {
  final String id;
  final String? cwe;
  final Severidad severidad;

  /// Extensiones de archivo a las que aplica (sin punto). Vacío = cualquiera.
  final Set<String> extensiones;

  final RegExp patron;

  /// Filtro extra sobre la línea casada, para bajar falsos positivos.
  final bool Function(String linea)? cuando;

  final String descripcion;
  final String arreglo;

  /// Arreglo según lo que se ve en la sentencia, si depende de ella.
  final String? Function(String trozo)? arregloPara;

  const ReglaSeguridad({
    required this.id,
    required this.severidad,
    required this.extensiones,
    required this.patron,
    required this.descripcion,
    required this.arreglo,
    this.cwe,
    this.cuando,
    this.arregloPara,
  });

  bool aplicaA(String extension) =>
      extensiones.isEmpty || extensiones.contains(extension);

  /// ¿Casa esta línea? Devuelve el fragmento casado, o `null`.
  String? casa(String linea) {
    final m = patron.firstMatch(linea);
    if (m == null) return null;
    if (cuando != null && !cuando!(linea)) return null;
    return m.group(0);
  }
}
