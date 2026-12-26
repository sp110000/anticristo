// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/engine/sampling_defaults.dart
//
// Muestreo por defecto de Intelligence en llama.cpp (`LlamaCppEngine`). Aparte y
// sin Flutter para que el benchmark (`tool/benchmark/`) mida con los MISMOS
// valores que la app. Lo que no se fija aquí (top_k 40, top_p 0,95, min_p 0,05,
// semilla 0xC0FFEE) son los valores por defecto de `LlamaSampling`.
import 'package:vierordt_llm/vierordt_llm.dart';

const appSampling = LlamaSampling(
  nPredict: 1024,
  temperature: 0.3,
  repeatPenalty: 1.1,
  repeatLastN: 256,
);
