// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/js_local_web.dart

import 'browser_api.dart' as api;
import 'code_agent.dart';

const bool disponible = true;
const String version = 'WebAssembly';

Future<TestResult> probar(Map<String, String> archivos) => api.test(archivos);
void detener() => api.stop();
