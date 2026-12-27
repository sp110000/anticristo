// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
/// Cómo está la máquina. Metros desde la base (x este, y norte, z arriba) y m/s.
class Estado {
  const Estado({
    required this.t,
    required this.x,
    required this.y,
    required this.z,
    this.vx = 0,
    this.vy = 0,
    this.vz = 0,
    this.bateria = 1,
    this.libre = -1,
    this.paro = false,
    this.enTierra = false,
    this.mandoAjeno = false,
  });

  /// Cuándo se recibió, en el reloj de [Vehiculo.ahora].
  final int t;
  final double x, y, z, vx, vy, vz;

  /// De 0 a 1.
  final double bateria;

  /// Metros libres hacia donde va; negativo si no se sabe.
  final double libre;

  /// Alguien ha pulsado el paro.
  final bool paro;
  final bool enTierra;

  /// Manda otro: una persona con el mando o una protección del propio aparato.
  final bool mandoAjeno;
}

/// No se ha podido hacer lo que se pedía, y por qué.
class FalloVehiculo implements Exception {
  FalloVehiculo(this.motivo);
  final String motivo;
  @override
  String toString() => motivo;
}

/// Lo que Intelligence puede pedirle a una máquina. No hay nada por debajo de esto: ni motores,
/// ni timones, ni par. De eso se encarga su propia electrónica, que sigue funcionando y se
/// protege sola si Intelligence se calla.
abstract class Vehiculo {
  /// Milisegundos de un reloj que no salta.
  int get ahora;

  /// El último estado recibido.
  Estado? get estado;

  /// Lo que va diciendo la máquina.
  Stream<String> get avisos;

  /// true: se lleva con velocidades desde el ejecutor. false: se le dan puntos y va sola.
  bool get porVelocidad;

  /// Hacia dónde se la va a mover, para que mire si hay algo.
  void apunta(double dx, double dy) {}

  /// Comprueba que está lista y que se protege sola si se corta la comunicación.
  Future<void> prepara();
  Future<void> despega(double altura);
  Future<void> ve(double x, double y, double z, double velocidad);
  Future<void> velocidad(double vx, double vy, double vz);

  /// Quieta, o dando vueltas si no puede pararse. [lado]: 1 izquierda, -1 derecha.
  Future<void> espera({int lado = 1});
  Future<void> vuelve();
  Future<void> aterriza();
  Future<void> cierra();
}
