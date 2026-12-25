// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Web: wllama no usa la GPU en esta versión.
bool gpuSupported() => false;
bool gpuPorDefecto() => false;
void configureGpu({required bool allow}) {}
Future<String> gpuDevices() async => '';
