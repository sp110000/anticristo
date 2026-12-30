// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Elige el creador de imágenes de cada plataforma. `null` donde no lo hay.
export 'creador_imagenes_io.dart'
    if (dart.library.js_interop) 'creador_imagenes_web.dart';
