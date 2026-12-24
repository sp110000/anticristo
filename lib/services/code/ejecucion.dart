// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/ejecucion.dart
//
// Una aplicación del proyecto en marcha, sin depender de cómo se ejecuta.

import 'dart:async';
import 'dart:typed_data';

/// Qué se puede ver o ejecutar en un proyecto.
class Arranque {
  final String titulo;

  /// Archivo de entrada, o `null` si es el proyecto entero.
  final String? archivo;

  /// Página que se pinta directamente, sin ejecutar nada en el equipo.
  final bool pagina;

  /// Orden fija ya resuelta. La rellena [Lanzador]; nunca sale del modelo.
  final List<String> comando;
  final Map<String, String> montajes, variables;
  const Arranque(this.titulo,
      {this.archivo,
      this.pagina = false,
      this.comando = const [],
      this.montajes = const {},
      this.variables = const {}});
}

/// Imagen de la pantalla virtual, en BGRA.
typedef Pantalla = ({int ancho, int alto, Uint8List bgra});

abstract class Ejecucion {
  static const maximo = 200000;
  static final _ansi = RegExp(r'\x1B(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[@-_])');

  String salida = '';
  int? codigo;
  bool get viva => codigo == null;

  /// Dirección local de la aplicación, cuando abre un puerto.
  Uri? url;
  Pantalla? pantalla;

  /// La ha parado la persona.
  bool detenida = false;

  final _cambios = StreamController<void>.broadcast();
  Stream<void> get cambios => _cambios.stream;
  void avisar() {
    if (!_cambios.isClosed) _cambios.add(null);
  }

  void anotar(String texto) {
    salida += texto.replaceAll(_ansi, '').replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (salida.length > maximo) salida = salida.substring(salida.length - maximo);
    avisar();
  }

  /// Mensaje de la consola de una página.
  void registrar(String nivel, String texto) {
    if (nivel == 'error') errores = true;
    anotar('${const {'error': 'Error: ', 'warn': 'Aviso: '}[nivel] ?? ''}$texto\n');
  }

  /// La página ha dado algún error.
  bool errores = false;

  void escribir(String texto) {}

  /// Manda a la aplicación en marcha los archivos que han cambiado (`null`:
  /// borrado). Si recarga sola, el cambio se ve al momento.
  void actualizar(Map<String, String?> archivos) {}
  void raton(int x, int y, {int? boton, bool abajo = false}) {}
  void tecla(int simbolo, bool abajo) {}
  void texto(String t) {}
  Future<void> detener();
  void cerrar() => _cambios.close();
}

/// Página que se pinta dentro de la propia app.
class PaginaEnMarco extends Ejecucion {
  final String Function(String ruta) empaquetar;
  String ruta;
  String html;
  PaginaEnMarco(this.ruta, this.empaquetar) : html = empaquetar(ruta);

  void ir(String nueva) {
    ruta = nueva;
    _pintar();
  }

  void _pintar() {
    errores = false;
    html = empaquetar(ruta);
    avisar();
  }

  @override
  void actualizar(Map<String, String?> archivos) => _pintar();
  @override
  Future<void> detener() async {
    if (!viva) return;
    detenida = true;
    codigo = 0;
    avisar();
  }
}
