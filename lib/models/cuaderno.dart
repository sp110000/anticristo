// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/models/cuaderno.dart

/// Un tema con sus fuentes. Un documento puede estar en varios cuadernos.
class Cuaderno {
  final String id;
  final String nombre;

  /// Documento → ¿se consulta? (se puede apartar sin quitarlo del cuaderno).
  final Map<String, bool> fuentes;
  const Cuaderno(this.id, this.nombre, this.fuentes);

  Set<String> get activas => {
        for (final e in fuentes.entries)
          if (e.value) e.key
      };
}
