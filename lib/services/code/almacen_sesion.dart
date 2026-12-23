// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/almacen_sesion.dart
//
// Sesión de Code en el propio dispositivo: archivo en la carpeta de la app en
// nativo, IndexedDB en el navegador (localStorage no admite proyectos enteros).
export 'almacen_sesion_io.dart'
    if (dart.library.js_interop) 'almacen_sesion_web.dart';
