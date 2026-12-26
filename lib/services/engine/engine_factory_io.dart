// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/engine/engine_factory_io.dart
//
// Variante NATIVA del selector de motor (la elige `engine_factory.dart`).
//   - Android / Linux / Windows / macOS → `LlamaCppEngine` (llama.cpp actual vía
//     packages/vierordt_llm).
//   - iOS → `FllamaEngine` (fllama vendorizado) hasta integrar vierordt_llm con
//     Xcode.
import 'dart:io';

import '../enlace/enlace.dart';
import '../enlace/motor_con_remotos.dart';
import '../generation_coordinator.dart';
import 'fllama_engine.dart';
import 'llama_cpp_engine.dart';

InferenceEngine createInferenceEngine() =>
    enlaceHabilitado ? MotorConRemotos(_local()) : _local();

InferenceEngine _local() => Platform.isIOS ? FllamaEngine() : LlamaCppEngine();
