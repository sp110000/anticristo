import 'ejecucion.dart';
import 'repository.dart';

/// Sin aislamiento no se ejecutan programas del proyecto.
class Lanzador {
  static bool get disponible => false;
  static List<Arranque> programas(LocalRepo repo, {String? abierto}) => const [];
  static List<String> faltan(LocalRepo repo, {String? abierto}) => const [];
  static Future<Ejecucion> lanzar(LocalRepo repo, Arranque a) async =>
      throw UnsupportedError('Aquí no se pueden ejecutar programas');
}
