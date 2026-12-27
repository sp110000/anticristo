// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// En el navegador no hay acceso a las carpetas del usuario.

const bool ficherosProyectoDisponibles = false;

Future<String?> leerFicheroProyecto(String raiz, String ruta) async => null;

Future<void> escribirFicheroProyecto(
        String raiz, String ruta, String contenido) =>
    throw UnsupportedError('No disponible en el navegador.');

Future<bool> existeFicheroProyecto(String raiz, String ruta) async => false;

Future<String?> carpetaNueva(String nombre) async => null;
