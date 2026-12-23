// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/engine/motor_info_io.dart
import 'dart:io';

import 'package:vierordt_llm/vierordt_llm.dart';

String motorDescripcion() {
  if (Platform.isIOS) return 'fllama 0.0.1';
  try {
    return 'llama.cpp ${llamaCppBuild()}';
  } catch (_) {
    return 'llama.cpp no disponible';
  }
}
