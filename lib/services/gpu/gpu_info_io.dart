// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'dart:io';
import 'dart:isolate';

import 'package:vierordt_llm/vierordt_llm.dart';

/// Donde el motor es `vierordt_llm` (todo menos iOS).
bool gpuSupported() => !Platform.isIOS;

/// Metal viene con el sistema y es donde se desarrolla llama.cpp: activada de fábrica.
/// Vulkan depende del driver de cada equipo.
bool gpuPorDefecto() => Platform.isMacOS;

void configureGpu({required bool allow}) {
  if (gpuSupported()) llamaConfigure(allowGpu: allow);
}

/// Aparte de la interfaz: el primer contacto con el driver puede tardar segundos.
Future<String> gpuDevices() async => gpuSupported() ? await Isolate.run(llamaGpuInfo) : '';
