// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Elige el motor de lectura de imágenes de cada plataforma.
export 'motor_vision_io.dart'
    if (dart.library.js_interop) 'motor_vision_web.dart';
