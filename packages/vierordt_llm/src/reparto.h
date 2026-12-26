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

// VIERORDT_GPU_TRAZA=1: el motor cuenta por la consola qué ve en cada GPU.
bool gpu_traza();

// Ajusta `mp` a la memoria libre de las GPU. Devuelve por qué hay que cargar en la
// CPU, o vacío si la GPU sirve.
std::string repartir(const char *path, llama_model_params &mp, llama_context_params cp,
                     reparto &r);

// Megas en cada sitio, «GPU Vulkan0=14200;RAM Host=6100».
std::string donde_esta(const llama_context *ctx);
