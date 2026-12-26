// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
#pragma once

#include <string>
#include <vector>

#include "llama.h"

// Memoria a la que apuntan los parámetros de carga: tiene que durar lo mismo
// que el modelo.
struct reparto {
  std::vector<float> split;
  std::vector<llama_model_tensor_buft_override> sitios;
};

// Ajusta `mp` a la memoria libre de las GPU. `false`: no cabe nada útil o no se
// pudo calcular, y hay que cargar en la CPU.
bool repartir(const char *path, llama_model_params &mp, llama_context_params cp,
              reparto &r);

// Megas en cada sitio, «GPU Vulkan0=14200;RAM Host=6100».
std::string donde_esta(const llama_context *ctx);
