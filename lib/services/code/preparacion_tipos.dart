// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/preparacion_tipos.dart
enum EstadoPunto { listo, aviso, falta }

class PuntoPreparacion {
  final String titulo;
  final EstadoPunto estado;
  final String detalle;
  const PuntoPreparacion(this.titulo, this.estado, this.detalle);
}
