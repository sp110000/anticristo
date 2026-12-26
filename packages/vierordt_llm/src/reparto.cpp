// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Reparto de un modelo entre la memoria de la GPU y la del equipo. Usa el
// cálculo de llama.cpp (`common/fit.cpp`), que mide sin cargar los pesos: si no
// cabe entero, deja en la GPU lo que más acelera y, en los modelos por
// expertos, manda antes los expertos a la memoria del equipo.
//
// `common` no se enlaza entera (trae descargas y servidor): solo fit, log y json.

#include "reparto.h"

#include <cinttypes>
#include <cstdio>
#include <cstdlib>
#include <stdexcept>

#include "common.h"
#include "fit.h"
#include "log.h"

// Las piden funciones de fit.cpp que aquí no se usan (`common_fit_apply` y
// `common_measure_memory`).
llama_model_params common_model_params_to_llama(common_params &) {
  throw std::logic_error("no disponible");
}
llama_context_params common_context_params_to_llama(const common_params &) {
  throw std::logic_error("no disponible");
}
void common_fit_apply(common_params &, llama_model_params &, llama_context_params &) {
  throw std::logic_error("no disponible");
}

// El registro va sin colores.
bool tty_can_use_colors() { return false; }
bool tty_enable_ansi() { return false; }

// Esta sí se usa. llama.cpp encuentra solo las demás partes de un modelo
// repartido en varios archivos.
llama_model *common_model_load(const std::vector<std::string> &rutas,
                               const llama_model_params &mp) {
  return llama_model_load_from_file(rutas.at(0).c_str(), mp);
}

bool gpu_traza() {
  const char *e = std::getenv("VIERORDT_GPU_TRAZA");
  return e && *e == '1';
}

static void traza_memoria(const char *cuando) {
  if (!gpu_traza()) return;
  for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
    ggml_backend_dev_t d = ggml_backend_dev_get(i);
    if (ggml_backend_dev_type(d) == GGML_BACKEND_DEVICE_TYPE_CPU) continue;
    size_t libre = 0, total = 0;
    ggml_backend_dev_memory(d, &libre, &total);
    fprintf(stderr, "[GPU] %s: %s, %zu MB libres de %zu\n", cuando, ggml_backend_dev_name(d),
            libre / (1024 * 1024), total / (1024 * 1024));
  }
}

std::string repartir(const char *path, llama_model_params &mp, llama_context_params cp,
                     reparto &r) {
  // El registro de common va a la consola.
  common_log_set_verbosity_thold(gpu_traza() ? 10 : -1);
  const auto nivel = gpu_traza() ? GGML_LOG_LEVEL_DEBUG : GGML_LOG_LEVEL_ERROR;
  traza_memoria("antes de repartir");
  size_t reserva = 1024;               // MiB libres por GPU
  if (const char *e = std::getenv("VIERORDT_GPU_RESERVA_MB")) {
    reserva = std::strtoull(e, nullptr, 10);
  }
  r.split.assign(llama_max_devices(), 0.0f);
  r.sitios.assign(llama_max_tensor_buft_overrides(), {nullptr, nullptr});
  std::vector<size_t> margen(llama_max_devices(), reserva * 1024 * 1024);
  try {
    const auto estado = common_fit_params(
        {path}, &mp, &cp, r.split.data(), r.sitios.data(), margen.data(),
        cp.n_ctx, nullptr, nivel);
    traza_memoria("después de repartir");
    // Sin ninguna capa en la GPU solo quedarían allí los búferes de cálculo:
    // más lento que la CPU sola.
    if (estado != COMMON_PARAMS_FIT_STATUS_SUCCESS || mp.n_gpu_layers == 0) {
      return "el modelo no cabe en la GPU";
    }
    // Una GPU que no multiplica matrices se queda solo con las normas (del 0,02 al
    // 0,1 % del modelo; una capa es más del 0,7 %) y todo lo demás va en la CPU:
    // también es más lento que la CPU sola.
    size_t en_gpu = 0, total = 0;
    for (const auto &f : common_fit_measure({path}, &mp, &cp, nullptr, nullptr, nivel)) {
      total += f.model;
      if (f.kind == common_memory_breakdown_row::DEVICE) en_gpu += f.model;
    }
    if (gpu_traza()) fprintf(stderr, "[GPU] pesos: %zu KB de %zu\n", en_gpu / 1024, total / 1024);
    return en_gpu < total / 400 ? "esta GPU no puede con el modelo" : "";
  } catch (const std::exception &e) {
    return std::string("no se pudo repartir el modelo: ") + e.what();
  }
}

std::string donde_esta(const llama_context *ctx) {
  std::string t;
  try {
    for (const auto &f : common_memory_breakdown_rows(ctx)) {
      const size_t n = f.model + f.context + f.compute;
      if (n == 0) continue;
      const bool gpu = f.kind == common_memory_breakdown_row::DEVICE;
      char b[32];
      snprintf(b, sizeof b, "=%zu", n / (1024 * 1024));
      t += (t.empty() ? "" : ";") + (gpu ? "GPU " + f.name : "RAM " + f.name) + b;
    }
  } catch (const std::exception &) {
  }
  return t;
}
