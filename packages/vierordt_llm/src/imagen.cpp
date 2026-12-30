// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

#include "imagen.h"

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>

#include "stable-diffusion.h"

struct vimg_model {
  sd_ctx_t *ctx = nullptr;
  std::atomic<int32_t> hechos{0}, total{0};
  std::atomic<bool> parar{false};
  ~vimg_model() { sd_ctx_free(ctx); }
};

namespace {

template <auto F> struct Libera {
  template <class T> void operator()(T *p) const { F(p); }
};
using Opciones = std::unique_ptr<sd_opt_t, Libera<sd_opt_free>>;
using Resultado = std::unique_ptr<sd_result_t, Libera<sd_result_free>>;
using Tensor = std::unique_ptr<sd_tensor_t, Libera<sd_tensor_free>>;

// El primer error del registro es la causa; el que devuelve la API, su consecuencia.
std::mutex causa_mx;
std::string causa;

void registro(sd_log_level_t nivel, const char *texto, void *) {
  if (nivel != SD_LOG_ERROR || !texto) return;
  std::lock_guard<std::mutex> l(causa_mx);
  if (causa.empty()) causa = texto;
}

void sin_causa() {
  std::lock_guard<std::mutex> l(causa_mx);
  causa.clear();
}

void motivo(char *err, int32_t n, const char *que) {
  if (!err || n <= 0) return;
  std::lock_guard<std::mutex> l(causa_mx);
  while (!causa.empty() && causa.back() == '\n') causa.pop_back();
  const bool hay = que && *que;
  snprintf(err, (size_t)n, "%s%s%s", causa.c_str(), hay && !causa.empty() ? " · " : "",
           hay ? que : causa.empty() ? "sin detalles" : "");
}

// Encadena opciones y se queda con el primer error.
struct Pone {
  sd_opt_t *o;
  bool bien = true;
  Pone &operator()(const char *k, const char *v) { return ver(bien ? sd_opt_set_string(o, k, v) : SD_STATUS_OK); }
  Pone &entero(const char *k, int64_t v) { return ver(bien ? sd_opt_set_int(o, k, v) : SD_STATUS_OK); }
  Pone &si(const char *k, bool v) { return ver(bien ? sd_opt_set_bool(o, k, v) : SD_STATUS_OK); }
  Pone &real(const char *k, double v) { return ver(bien ? sd_opt_set_float(o, k, v) : SD_STATUS_OK); }
  Pone &ver(sd_status_t s) {
    bien = bien && s == SD_STATUS_OK;
    return *this;
  }
};

void avance(const sd_generation_progress_t *p, void *user) {
  auto *m = static_cast<vimg_model *>(user);
  if (!p->stage || strcmp(p->stage, "sampling") != 0) return;
  m->total.store((int32_t)p->total);
  m->hechos.store((int32_t)p->completed);
}

} // namespace

int32_t vimg_abi_version(void) { return VIMG_ABI_VERSION; }

vimg_model *vimg_load(const char *difusion, const char *texto, const char *vae, int32_t hilos,
                      char *err, int32_t err_len) {
  // El registro de la librería no sale por la consola de la app.
  sd_set_log_callback(registro, nullptr, false);
  sin_causa();
  Opciones o(sd_ctx_opt_create());
  auto m = std::make_unique<vimg_model>();
  Pone pon{o.get()};
  pon("diffusion_model_path", difusion)("llm_path", texto)("vae_path", vae)
      .si("diffusion_flash_attn", true)
      // Cada parte se carga cuando toca y se suelta: nunca están las tres a la vez.
      .si("enable_mmap", true)
      .si("run_once", true);
  if (hilos > 0) pon.entero("n_threads", hilos);
  if (!pon.bien || sd_ctx_create(o.get(), &m->ctx) != SD_STATUS_OK) {
    motivo(err, err_len, sd_get_last_error());
    return nullptr;
  }
  sd_progress_options_t po{};
  if (sd_ctx_set_progress_callback(m->ctx, avance, m.get(), &po) != SD_STATUS_OK) {
    motivo(err, err_len, sd_get_last_error());
    return nullptr;
  }
  return m.release();
}

int32_t vimg_generate(vimg_model *m, const char *encargo, const vimg_params *p, uint8_t **rgb,
                      int32_t *ancho, int32_t *alto, char *err, int32_t err_len) {
  *rgb = nullptr;
  m->hechos.store(0);
  m->total.store(0);
  m->parar.store(false);
  sin_causa();
  sd_cancel_generation(m->ctx, SD_CANCEL_RESET);
  Opciones o(sd_img_gen_opt_create());
  Pone pon{o.get()};
  pon("prompt", encargo)("sample.method", "euler")
      .entero("width", p->ancho)
      .entero("height", p->alto)
      .entero("seed", p->semilla)
      .entero("sample.steps", p->pasos)
      // Los modelos destilados van sin guía: con ella salen quemados.
      .real("sample.guidance.txt_cfg", 1.0);
  Tensor ref;
  if (pon.bien && p->referencia) {
    const int64_t forma[] = {3, p->ref_ancho, p->ref_alto};
    ref.reset(sd_tensor_create(SD_TENSOR_U8, 3, forma, p->referencia,
                               (size_t)3 * p->ref_ancho * p->ref_alto));
    const sd_tensor_t *una = ref.get();
    pon.bien = una != nullptr;
    pon.ver(pon.bien ? sd_opt_set_tensors(o.get(), "ref_images", &una, 1) : SD_STATUS_OK);
  }
  if (!pon.bien) {
    motivo(err, err_len, sd_get_last_error());
    return -1;
  }
  sd_result_t *crudo = nullptr;
  const sd_status_t s = sd_generate_image(m->ctx, o.get(), &crudo);
  Resultado r(crudo);
  if (m->parar.load() || s == SD_STATUS_CANCELLED) return 1;
  if (s != SD_STATUS_OK) {
    motivo(err, err_len, sd_get_last_error());
    return s == SD_STATUS_OUT_OF_MEMORY ? -6 : -2;
  }
  const sd_tensor_t *t = sd_result_get_image_count(r.get()) ? sd_result_get_image(r.get(), 0) : nullptr;
  if (!t || sd_tensor_type(t) != SD_TENSOR_U8 || sd_tensor_rank(t) != 3 || sd_tensor_dim(t, 0) != 3) {
    motivo(err, err_len, "el modelo no ha devuelto una imagen");
    return -3;
  }
  const size_t n = sd_tensor_byte_size(t);
  *rgb = static_cast<uint8_t *>(malloc(n));
  if (!*rgb) {
    motivo(err, err_len, "sin memoria");
    return -6;
  }
  memcpy(*rgb, sd_tensor_data(t), n);
  *ancho = (int32_t)sd_tensor_dim(t, 1);
  *alto = (int32_t)sd_tensor_dim(t, 2);
  return 0;
}

void vimg_progress(const vimg_model *m, int32_t *hechos, int32_t *total) {
  *hechos = m->hechos.load();
  *total = m->total.load();
}

void vimg_stop(vimg_model *m) {
  m->parar.store(true);
  sd_cancel_generation(m->ctx, SD_CANCEL_ALL);
}

void vimg_free_rgb(uint8_t *rgb) { free(rgb); }
void vimg_free(vimg_model *m) { delete m; }
