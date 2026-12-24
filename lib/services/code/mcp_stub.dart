import 'mcp.dart';
import 'repository.dart';

class ClienteMcp {
  static bool get disponible => false;
  static Future<SesionMcp> abrir(LocalRepo repo, ServidorMcp s) async =>
      throw UnsupportedError('Las herramientas externas requieren Linux con Bubblewrap');
}
