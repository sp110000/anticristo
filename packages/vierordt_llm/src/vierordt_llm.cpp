// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// vierordt_llm.cpp — implementación de la interfaz estable sobre llama.cpp.
//
// Con `candidatos.cpp` y `reparto.cpp`, lo único que toca la API C de llama.cpp. Al subir
// `src/llama.cpp`, adapta ahí lo que cambie (ver README del paquete).

#include "vierordt_llm.h"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "gguf.h"
#include "llama.h"
#include "mtmd-helper.h"
#include "mtmd.h"
#include "reparto.h"

#if defined(VLLM_CPU_VARIANTS) || defined(VLLM_CPU_VARIANTS_DIR)
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX  // windows.h no debe redefinir min/max (rompe std::min)
#include <windows.h>
#else
#include <dlfcn.h>
#endif
#endif
#include "ggml-backend.h"

#include "motor.h"

static constexpr int32_t kBorrador = 12;
// Cada token de marcha atrás cuesta una copia del estado (62 MB en Qwen3.5 4B).
#ifdef __ANDROID__
static constexpr int32_t kBorradorRecurrente = 2;
static constexpr size_t kMaxBytesPuntos = 128u * 1024 * 1024;
#else
static constexpr int32_t kBorradorRecurrente = 4;
static constexpr size_t kMaxBytesPuntos = 256u * 1024 * 1024;
#endif
static constexpr int32_t kPasoPunto = 512;      // tokens entre copias de estado
static constexpr size_t kMaxPuntos = 8;

static std::once_flag g_backend_once;
static std::string g_build_info;

#if defined(VLLM_CPU_VARIANTS) || defined(VLLM_CPU_VARIANTS_DIR)
// ── Módulos de ggml cargados en ejecución ──────────────────────────────────
//
// CPU: varias variantes (de genérica a la más moderna); se elige la de mayor
// ggml_backend_score (0 = la CPU no admite sus instrucciones). Cargar una que
// no admite cierra la app (SIGILL / 0xc000001d).
// GPU (Vulkan): solo si el usuario la activó (vllm_configure). Si no, el
// módulo NI SE ABRE: un driver defectuoso no puede afectar al modo CPU.

static void *dyn_open(const std::string &path) {
#ifdef _WIN32
  const int n = MultiByteToWideChar(CP_UTF8, 0, path.c_str(), -1, nullptr, 0);
  std::wstring w(n > 0 ? n : 1, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, path.c_str(), -1, w.data(), n);
  return reinterpret_cast<void *>(LoadLibraryW(w.c_str()));
#else
  return dlopen(path.c_str(), RTLD_NOW | RTLD_LOCAL);
#endif
}

static void *dyn_sym(void *h, const char *name) {
#ifdef _WIN32
  return reinterpret_cast<void *>(
      GetProcAddress(reinterpret_cast<HMODULE>(h), name));
#else
  return dlsym(h, name);
#endif
}

static void dyn_close(void *h) {
#ifdef _WIN32
  FreeLibrary(reinterpret_cast<HMODULE>(h));
#else
  dlclose(h);
#endif
}

static int variant_score(const std::string &path) {
  void *h = dyn_open(path);
  if (!h) return 0;
  using score_fn = int (*)(void);
  auto fn = reinterpret_cast<score_fn>(dyn_sym(h, "ggml_backend_score"));
  const int sc = fn ? fn() : 0;
  dyn_close(h);
  return sc;
}

// Rutas candidatas de las variantes de CPU y del módulo Vulkan.
static std::vector<std::string> cpu_variant_paths();
static std::string vulkan_module_path();

static std::string load_best_cpu_variant() {
  std::string best;
  int best_score = 0;
  for (const auto &path : cpu_variant_paths()) {
    const int sc = variant_score(path);
    if (sc > best_score) {
      best_score = sc;
      best = path;
    }
  }
  if (!best.empty() && ggml_backend_load(best.c_str())) {
    return best.substr(best.find_last_of("/\\") + 1);
  }
  return "ninguna";
}
#endif

#ifdef VLLM_CPU_VARIANTS
// Android arm64. SOLO ARMv8 (hasta armv8.6: dotprod + fp16 + i8mm): con las
// ARMv9 (SVE/SVE2/SME) la app se cerraba al responder en un Samsung S22. Se
// cargan POR NOMBRE: las .so no se extraen del APK y el enlazador del sistema
// las resuelve dentro de él.
static std::vector<std::string> cpu_variant_paths() {
  return {"libggml-cpu-android_armv8.6_1.so", "libggml-cpu-android_armv8.2_2.so",
          "libggml-cpu-android_armv8.2_1.so", "libggml-cpu-android_armv8.0_1.so"};
}
static std::string vulkan_module_path() { return "libggml-vulkan.so"; }
#endif

#ifdef VLLM_CPU_VARIANTS_DIR
// Windows/Linux x64: los módulos van en la carpeta de ESTA librería (junto al
// exe en Windows; `bundle/lib/` en Linux).
static std::string own_dir() {
#ifdef _WIN32
  HMODULE h = nullptr;
  if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                              GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                          reinterpret_cast<LPCWSTR>(&own_dir), &h)) {
    return ".";
  }
  wchar_t w[MAX_PATH];
  const DWORD n = GetModuleFileNameW(h, w, MAX_PATH);
  if (n == 0 || n == MAX_PATH) return ".";
  std::wstring path(w, n);
  path = path.substr(0, path.find_last_of(L"\\/"));
  const int len = WideCharToMultiByte(CP_UTF8, 0, path.c_str(), -1, nullptr,
                                      0, nullptr, nullptr);
  std::string out(len > 0 ? len - 1 : 0, '\0');
  if (len > 0) {
    WideCharToMultiByte(CP_UTF8, 0, path.c_str(), -1, out.data(), len,
                        nullptr, nullptr);
  }
  return out;
#else
  Dl_info info;
  if (!dladdr(reinterpret_cast<void *>(&own_dir), &info) || !info.dli_fname) {
    return ".";
  }
  std::string path = info.dli_fname;
  const auto slash = path.find_last_of('/');
  return slash == std::string::npos ? "." : path.substr(0, slash);
#endif
}

static std::string module_path(const std::string &name) {
#ifdef _WIN32
  return own_dir() + "\\" + name + ".dll";
#else
  return own_dir() + "/lib" + name + ".so";
#endif
}

static std::vector<std::string> cpu_variant_paths() {
  std::vector<std::string> out;
  std::string list = VLLM_X86_VARIANTS;
  size_t pos = 0;
  while (pos <= list.size()) {
    const size_t comma = list.find(',', pos);
    const std::string v = list.substr(pos, comma == std::string::npos ? std::string::npos : comma - pos);
    if (!v.empty()) out.push_back(module_path("ggml-cpu-" + v));
    if (comma == std::string::npos) break;
    pos = comma + 1;
  }
  return out;
}
static std::string vulkan_module_path() { return module_path("ggml-vulkan"); }
#endif

static std::atomic<bool> g_allow_gpu{false};

static void quiet_log(enum ggml_log_level level, const char *text, void *) {
  // Solo errores: el resto del log de llama.cpp es ruido en la app.
  static const bool todo = gpu_traza();
  if (todo || level == GGML_LOG_LEVEL_ERROR) fputs(text, stderr);
}

bool abort_cb(void *data) {
  return static_cast<vllm_model *>(data)->stop.load();
}

static void set_err(char *err, int32_t len, const char *msg) {
  if (err && len > 0) snprintf(err, (size_t)len, "%s", msg);
}

static void init_backends() {
  std::call_once(g_backend_once, [] {
    llama_log_set(quiet_log, nullptr);
#ifdef VLLM_LLAMA_TAG
    g_build_info = VLLM_LLAMA_TAG;
#endif
#if defined(VLLM_CPU_VARIANTS) || defined(VLLM_CPU_VARIANTS_DIR)
    // Si no se localiza ninguna variante, vllm_load falla con un error claro
    // («no se pudo cargar el modelo») en vez de cerrar la app; la traza de
    // vllm_llama_build() lo delata con «cpu=ninguna».
    g_build_info += " cpu=" + load_best_cpu_variant();
#ifdef VLLM_HAS_VULKAN
    if (g_allow_gpu.load() &&
        ggml_backend_load(vulkan_module_path().c_str())) {
      g_build_info += " vulkan";
    }
#endif
#endif
    llama_backend_init();
  });

}


int32_t vllm_abi_version(void) { return VLLM_ABI_VERSION; }

void vllm_configure(int32_t allow_gpu) { g_allow_gpu.store(allow_gpu != 0); }

const char *vllm_gpu_info(void) {
  static std::string info;
  static std::once_flag once;
  init_backends();
  std::call_once(once, [] {
    for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
      ggml_backend_dev_t d = ggml_backend_dev_get(i);
      const auto t = ggml_backend_dev_type(d);
      if (t != GGML_BACKEND_DEVICE_TYPE_GPU &&
          t != GGML_BACKEND_DEVICE_TYPE_IGPU) {
        continue;
      }
      if (!info.empty()) info += "; ";
      info += ggml_backend_dev_description(d);
    }
  });
  return info.c_str();
}

const char *vllm_llama_build(void) {
  if (!g_build_info.empty()) return g_build_info.c_str();
#ifdef VLLM_LLAMA_TAG
  return VLLM_LLAMA_TAG;
#else
  return "desconocida";
#endif
}

// `general.architecture` de la cabecera, sin leer los pesos.
static std::string arquitectura(const char *path) {
  gguf_init_params gp = {/*no_alloc=*/true, /*ctx=*/nullptr};
  gguf_context *g = gguf_init_from_file(path, gp);
  if (!g) return "";
  const int64_t k = gguf_find_key(g, "general.architecture");
  std::string a;
  if (k >= 0 && gguf_get_kv_type(g, k) == GGUF_TYPE_STRING) a = gguf_get_val_str(g, k);
  gguf_free(g);
  return a;
}

static bool hay_gpu() {
  for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
    const auto t = ggml_backend_dev_type(ggml_backend_dev_get(i));
    if (t == GGML_BACKEND_DEVICE_TYPE_GPU || t == GGML_BACKEND_DEVICE_TYPE_IGPU) {
      return true;
    }
  }
  return false;
}

vllm_model *vllm_load(const char *path, vllm_params p, char *err,
                      int32_t err_len) {
  init_backends();
  if (p.n_gpu_layers < 0 && !hay_gpu()) p.n_gpu_layers = 0;

  auto mp = llama_model_default_params();
  mp.n_gpu_layers = p.n_gpu_layers;
  // Sin GPU pedida: NINGÚN dispositivo (lista vacía). Con n_gpu_layers = 0 a
  // secas, llama.cpp seguiría usando la GPU para los pesos de salida y para
  // descargar operaciones grandes (op_offload): un driver defectuoso podría
  // cerrar la app aunque el usuario no haya activado la GPU.
  static ggml_backend_dev_t no_devices[] = {nullptr};
  const bool cpu_only = p.n_gpu_layers == 0;
  if (cpu_only) mp.devices = no_devices;
  // DeepSeek V4 y V4.1: en CPU con AMX, llama.cpp pone `attn_output_a` en
  // memoria AMX (al cargar lo prueba con una entrada contigua) y al calcular la
  // entrada va permutada, que AMX no admite: `GGML_ASSERT` y se cierra la app.
  // Sin memorias especiales, además, los pesos se quedan mapeados del disco.
  if (arquitectura(path).rfind("deepseek4", 0) == 0) mp.use_extra_bufts = false;
  mp.load_mode = p.use_mmap ? LLAMA_LOAD_MODE_MMAP : LLAMA_LOAD_MODE_NONE;

  auto *m = new vllm_model();
  auto cp = llama_context_default_params();
  int32_t n_ctx = p.n_ctx > 0 ? p.n_ctx : 4096;
  cp.n_ctx = (uint32_t)n_ctx;
  cp.n_batch = (uint32_t)m->n_batch;
  int32_t threads = p.n_threads;
  if (threads <= 0) {
    const unsigned hw = std::thread::hardware_concurrency();
    threads = hw > 1 ? (int32_t)(hw / 2 > 0 ? hw / 2 : 1) : 1;
  }
  cp.n_threads = threads;
  cp.n_threads_batch = threads;

  if (cpu_only) cp.op_offload = false;

  // Un modelo mayor que la memoria de la GPU se reparte, en vez de ir entero a
  // la CPU. Con un número de capas concreto manda quien lo pide.
  if (p.n_gpu_layers < 0) {
    const std::string motivo = repartir(path, mp, cp, m->sitio);
    if (!motivo.empty()) {
      delete m;
      set_err(err, err_len, motivo.c_str());
      return nullptr;
    }
  }

  llama_model *model = llama_model_load_from_file(path, mp);
  if (!model) {
    set_err(err, err_len, "no se pudo cargar el modelo (¿GGUF válido y arquitectura soportada?)");
    delete m;
    return nullptr;
  }
  m->model = model;
  m->vocab = llama_model_get_vocab(model);
  const int32_t train = llama_model_n_ctx_train(model);
  if (train > 0 && n_ctx > train) n_ctx = train;
  cp.n_ctx = (uint32_t)n_ctx;

  m->recurrente = llama_model_is_recurrent(model) || llama_model_is_hybrid(model);
  // Marcha atrás de unos pocos tokens en estados recurrentes. llama.cpp la
  // pone a 0 si la arquitectura no la admite: entonces no hay borrador.
  if (m->recurrente) cp.n_rs_seq = kBorradorRecurrente;
  m->cp = cp;
  m->ctx = llama_init_from_model(model, cp);
  if (!m->ctx) {
    set_err(err, err_len, "no se pudo crear el contexto (¿memoria insuficiente?)");
    llama_model_free(model);
    delete m;
    return nullptr;
  }
  llama_set_abort_callback(m->ctx, abort_cb, m);
  m->donde = donde_esta(m->ctx);
  m->max_borrador = m->recurrente ? (int32_t)llama_n_rs_seq(m->ctx) : kBorrador;

  const char *tmpl = llama_model_chat_template(model, nullptr);
  if (tmpl) {
    m->chat_template = tmpl;
    m->has_template = true;
  }
  return m;
}

const char *vllm_chat_template(vllm_model *m) {
  return (m && m->has_template) ? m->chat_template.c_str() : nullptr;
}

const char *vllm_memory(vllm_model *m) { return m ? m->donde.c_str() : ""; }

int32_t vllm_n_ctx(vllm_model *m) {
  return m ? (int32_t)llama_n_ctx(m->ctx) : 0;
}

// Longitud del prefijo de `text` que se puede emitir sin riesgo: retiene el
// final si podría ser el comienzo de una secuencia de parada.
static size_t safe_emit_len(const std::string &text,
                            const std::vector<std::string> &stops) {
  size_t hold = 0;
  for (const auto &s : stops) {
    const size_t max = std::min(s.size() - 1, text.size());
    for (size_t k = max; k > hold; --k) {
      if (text.compare(text.size() - k, k, s, 0, k) == 0) {
        hold = k;
        break;
      }
    }
  }
  return text.size() - hold;
}

// Recorta un posible carácter UTF-8 incompleto al final.
static size_t utf8_complete_len(const std::string &s, size_t len) {
  size_t i = len;
  int back = 0;
  while (i > 0 && back < 4) {
    const unsigned char c = (unsigned char)s[i - 1];
    if ((c & 0xC0) != 0x80) {
      const int need = (c & 0x80) == 0 ? 1 : (c & 0xE0) == 0xC0 ? 2
                       : (c & 0xF0) == 0xE0 ? 3 : (c & 0xF8) == 0xF0 ? 4 : 1;
      return (back + 1 >= need) ? len : i - 1;
    }
    --i;
    ++back;
  }
  return len;
}

// [logits_todos]: pide la salida de cada token (para comprobar un borrador).
static int32_t eval(vllm_model *m, llama_batch_ext *batch,
                    const llama_token *toks, int32_t n, llama_pos pos0,
                    bool logits_todos = false) {
  for (int32_t off = 0; off < n; off += m->n_batch) {
    const int32_t cnt = std::min(m->n_batch, n - off);
    llama_batch_ext_clear(batch);
    for (int32_t i = 0; i < cnt; ++i) {
      const int32_t idx = llama_batch_ext_add_token(batch, 0, toks[off + i]);
      const llama_pos pos = pos0 + off + i;
      llama_batch_ext_set_pos(batch, idx, &pos);
      if (logits_todos) llama_batch_ext_set_output_logits(batch, idx, true);
    }
    if (!logits_todos && off + cnt == n) {
      llama_batch_ext_set_output_logits(batch, cnt - 1, true);
    }
    const int32_t rc = llama_process(m->ctx, LLAMA_PROCESS_TYPE_DECODE, batch);
    if (rc != 0) return rc;
  }
  return 0;
}

static void olvidar(vllm_model *m) {
  m->kv_tokens.clear();
  m->puntos.clear();
  llama_memory_clear(llama_get_memory(m->ctx), true);
}

// Deja la memoria del modelo con los primeros `n` tokens de kv_tokens, o con
// menos si la arquitectura no permite más. Devuelve cuántos han quedado.
static int32_t retroceder(vllm_model *m, int32_t n) {
  llama_memory_t mem = llama_get_memory(m->ctx);
  if (n > 0 && llama_memory_seq_rm(mem, 0, n, -1)) {
    m->kv_tokens.resize((size_t)n);
    while (!m->puntos.empty() && m->puntos.back().n > n) m->puntos.pop_back();
    return n;
  }
  while (!m->puntos.empty()) {
    const auto &p = m->puntos.back();
    if (p.n <= n &&
        llama_state_seq_set_data_ext(m->ctx, p.datos.data(), p.datos.size(), 0,
                                     LLAMA_STATE_SEQ_FLAGS_PARTIAL_ONLY) ==
            p.datos.size() &&
        llama_memory_seq_rm(mem, 0, p.n, -1)) {
      m->kv_tokens.resize((size_t)p.n);
      return p.n;
    }
    m->puntos.pop_back();
  }
  olvidar(m);
  return 0;
}

// Guarda el estado recurrente actual (kv_tokens.size() tokens evaluados).
static void guardar_punto(vllm_model *m, bool fijo) {
  const int32_t n = (int32_t)m->kv_tokens.size();
  if (!m->recurrente || n == 0) return;
  if (!m->puntos.empty() && m->puntos.back().n >= n) return;
  const size_t tam = llama_state_seq_get_size_ext(
      m->ctx, 0, LLAMA_STATE_SEQ_FLAGS_PARTIAL_ONLY);
  if (tam == 0 || tam > kMaxBytesPuntos / 2) return;
  const size_t tope = std::max<size_t>(3, std::min(kMaxPuntos, kMaxBytesPuntos / tam));
  while (m->puntos.size() >= tope) {
    // Se quita el que menos separación deja, salvo el fijo y el último.
    size_t peor = 0;
    int32_t hueco = INT32_MAX;
    for (size_t i = 0; i + 1 < m->puntos.size(); ++i) {
      const int32_t h = m->puntos[i + 1].n - (i ? m->puntos[i - 1].n : 0);
      if (!m->puntos[i].fijo && h < hueco) {
        hueco = h;
        peor = i;
      }
    }
    m->puntos.erase(m->puntos.begin() + (std::ptrdiff_t)peor);
  }
  if (fijo) {
    for (auto &x : m->puntos) x.fijo = false;
  }
  vllm_model::punto p;
  p.n = n;
  p.fijo = fijo;
  p.datos.resize(tam);
  if (llama_state_seq_get_data_ext(m->ctx, p.datos.data(), tam, 0,
                                   LLAMA_STATE_SEQ_FLAGS_PARTIAL_ONLY) == tam) {
    m->puntos.push_back(std::move(p));
  }
}

// Evalúa toks[desde..] y lo anota en kv_tokens. Con estado recurrente guarda
// copias por el camino y en `corte`, donde divergió la petición anterior: la
// siguiente suele divergir en el mismo sitio.
static int32_t prefill(vllm_model *m, llama_batch_ext *batch,
                       const std::vector<llama_token> &toks, int32_t desde,
                       int32_t corte) {
  const int32_t n = (int32_t)toks.size();
  while (desde < n) {
    int32_t hasta = n;
    if (m->recurrente) {
      hasta = std::min(n, (desde / kPasoPunto + 1) * kPasoPunto);
      if (corte > desde && corte < hasta) hasta = corte;
    }
    const int32_t rc = eval(m, batch, toks.data() + desde, hasta - desde, desde);
    if (rc != 0) return rc;
    m->kv_tokens.insert(m->kv_tokens.end(), toks.begin() + desde, toks.begin() + hasta);
    guardar_punto(m, hasta == corte);
    desde = hasta;
  }
  return 0;
}

// Borrador por copia: si los últimos tokens ya aparecieron antes (en el prompt
// o en la respuesta), propone los que les siguieron. Al reescribir código, casi
// todo es copia del archivo. Es solo una propuesta: cada token se comprueba
// con el modelo, que decide igual que sin borrador (salvo redondeo por lotes).
void proponer(const std::vector<llama_token> &h, const std::vector<llama_token> &donde,
              int32_t max, std::vector<llama_token> &out) {
  out.clear();
  const int32_t n = (int32_t)donde.size(), nh = (int32_t)h.size();
  if (max <= 0) return;
  for (int32_t g : {5, 3}) {
    if (nh <= g || n <= g) continue;
    // Lo que acaba en el último token no tiene nada detrás que copiar.
    for (int32_t i = n - g - 1; i >= 0; --i) {
      if (!std::equal(h.end() - g, h.end(), donde.begin() + i)) continue;
      const int32_t a = i + g, b = std::min(n, a + max);
      out.assign(donde.begin() + a, donde.begin() + b);
      return;
    }
  }
}

int32_t vllm_last_accepted(vllm_model *m) { return m ? m->last_aceptados : 0; }
int32_t vllm_last_drafted(vllm_model *m) { return m ? m->last_propuestos : 0; }

void vllm_set_lookup(vllm_model *m, int32_t max_draft) {
  if (!m) return;
  const int32_t tope = m->recurrente ? (int32_t)llama_n_rs_seq(m->ctx) : 32;
  m->max_borrador = std::max(0, std::min(max_draft, tope));
}

int32_t vllm_last_prompt(vllm_model *m) { return m ? m->last_prompt : 0; }
int32_t vllm_last_truncated(vllm_model *m) { return m && m->last_truncated; }
int32_t vllm_last_reused(vllm_model *m) { return m ? m->last_reused : 0; }

int32_t vllm_set_grammar(vllm_model *m, const char *gbnf) {
  if (!m) return -1;
  m->gramatica.clear();
  if (!gbnf || !*gbnf) return 0;
  llama_sampler *g = llama_sampler_init_grammar(m->vocab, gbnf, "root");
  if (!g) return -1;
  llama_sampler_free(g);
  m->gramatica = gbnf;
  return 0;
}

// Elige con la cadena y solo si la gramática rechaza lo elegido la aplica a todo
// el vocabulario: comprobar 150 000 tokens en cada paso frenaría la generación.
// Sin salida posible devuelve LLAMA_TOKEN_NULL.
llama_token elegir(vllm_model *m, llama_context *ctx, llama_sampler *cadena, llama_sampler *gramatica,
                   std::vector<llama_token_data> &cand, int32_t idx) {
  if (!gramatica) return llama_sampler_sample(cadena, ctx, idx);
  const float *logits = llama_get_logits_ith(ctx, idx);
  const int32_t n = llama_vocab_n_tokens(m->vocab);
  for (int vuelta = 0; vuelta < 2; ++vuelta) {
    cand.resize((size_t)n);
    for (llama_token t = 0; t < n; ++t) cand[(size_t)t] = {t, logits[t], 0.f};
    llama_token_data_array a = {cand.data(), cand.size(), -1, false};
    if (vuelta == 1) {
      llama_sampler_apply(gramatica, &a);
      bool alguno = false;
      for (size_t i = 0; i < a.size && !alguno; ++i) alguno = !std::isinf(a.data[i].logit);
      if (!alguno) return LLAMA_TOKEN_NULL;
    }
    llama_sampler_apply(cadena, &a);
    if (a.selected < 0) return LLAMA_TOKEN_NULL;
    const llama_token id = a.data[a.selected].id;
    if (vuelta == 0) {
      llama_token_data uno = {id, 1.f, 0.f};
      llama_token_data_array solo = {&uno, 1, -1, false};
      llama_sampler_apply(gramatica, &solo);
      if (std::isinf(uno.logit)) continue;
    } else if (std::isinf(a.data[a.selected].logit)) {
      return LLAMA_TOKEN_NULL;
    }
    llama_sampler_accept(cadena, id);
    llama_sampler_accept(gramatica, id);
    return id;
  }
  return LLAMA_TOKEN_NULL;
}

std::vector<llama_token> tokenizar(vllm_model *m, const char *prompt) {
  const int32_t plen = (int32_t)strlen(prompt);
  const int32_t n = -llama_tokenize(m->vocab, prompt, plen, nullptr, 0, true, true);
  if (n <= 0) return {};
  std::vector<llama_token> toks((size_t)n);
  if (llama_tokenize(m->vocab, prompt, plen, toks.data(), n, true, true) < 0) return {};
  return toks;
}

// Cada petición trae el historial completo, pero casi todo ya está en la caché KV
// de la anterior: solo se evalúa lo nuevo. Se deja al menos 1 token por evaluar
// para obtener logits.
int32_t leer_prompt(vllm_model *m, llama_batch_ext *batch, const std::vector<llama_token> &toks) {
  int32_t n = 0;
  const size_t lim = std::min(m->kv_tokens.size(), toks.size() - 1);
  while ((size_t)n < lim && m->kv_tokens[(size_t)n] == toks[(size_t)n]) ++n;
  const int32_t corte = n;
  n = retroceder(m, n);
  m->last_reused = n;
  const int32_t rc = prefill(m, batch, toks, n, corte);
  // Tras un fallo o aborto la caché queda en estado incierto: no reutilizar.
  if (rc != 0) olvidar(m);
  return rc;
}

llama_sampler *cadena_de(vllm_model *m, const vllm_sampling &s, llama_token vetado) {
  llama_sampler *c = llama_sampler_chain_init(llama_sampler_chain_default_params());
  if (vetado != LLAMA_TOKEN_NULL) {
    const llama_logit_bias no = {vetado, -INFINITY};
    llama_sampler_chain_add(c, llama_sampler_init_logit_bias(llama_vocab_n_tokens(m->vocab), 1, &no));
  }
  if (s.repeat_penalty > 0.f && s.repeat_penalty != 1.f) {
    llama_sampler_chain_add(
        c, llama_sampler_init_penalties(llama_vocab_n_tokens(m->vocab), s.repeat_last_n,
                                        s.repeat_penalty, 0.f, 0.f));
  }
  if (s.temperature <= 0.f) {
    llama_sampler_chain_add(c, llama_sampler_init_greedy());
    return c;
  }
  if (s.top_k > 0) llama_sampler_chain_add(c, llama_sampler_init_top_k(s.top_k));
  if (s.top_p > 0.f && s.top_p < 1.f) llama_sampler_chain_add(c, llama_sampler_init_top_p(s.top_p, 1));
  if (s.min_p > 0.f) llama_sampler_chain_add(c, llama_sampler_init_min_p(s.min_p, 1));
  llama_sampler_chain_add(c, llama_sampler_init_temp(s.temperature));
  llama_sampler_chain_add(c, llama_sampler_init_dist(s.seed));
  return c;
}

llama_sampler *gramatica_de(vllm_model *m) {
  return m->gramatica.empty() ? nullptr
                              : llama_sampler_init_grammar(m->vocab, m->gramatica.c_str(), "root");
}

emisor::emisor(vllm_model *m, const char *const *p, int32_t n) : m(m) {
  for (int32_t i = 0; i < n; ++i) {
    if (p[i] && *p[i]) paradas.emplace_back(p[i]);
  }
}

bool emisor::anadir(llama_token id, std::string &out) {
  out.clear();
  if (id == LLAMA_TOKEN_NULL || llama_vocab_is_eog(m->vocab, id)) return false;
  char buf[512];
  const int32_t n = llama_token_to_piece(m->vocab, id, buf, sizeof(buf), 0, false);
  if (n > 0) pendiente.append(buf, (size_t)n);
  ++generados;
  bool fin = false;
  for (const auto &p : paradas) {
    const size_t en = pendiente.find(p);
    if (en != std::string::npos) {
      pendiente.resize(en);
      fin = true;
    }
  }
  const size_t cuanto =
      fin ? pendiente.size() : utf8_complete_len(pendiente, safe_emit_len(pendiente, paradas));
  out = pendiente.substr(0, cuanto);
  pendiente.erase(0, cuanto);
  return !fin;
}

int32_t generar(vllm_model *m, const std::vector<llama_token> &toks, const vllm_sampling &s,
                llama_sampler *gram, int32_t &generados, const std::function<bool(llama_token)> &recibir,
                llama_token vetado) {
  m->stop.store(false);
  m->last_truncated = false;
  m->last_prompt = 0;
  if (toks.empty()) return -2;
  const int32_t n_prompt = (int32_t)toks.size();
  const int32_t n_ctx = (int32_t)llama_n_ctx(m->ctx);
  m->last_prompt = n_prompt;
  if (n_prompt >= n_ctx) return -3;
  int32_t n_predict = s.n_predict > 0 ? s.n_predict : 512;
  if (n_prompt + n_predict > n_ctx) n_predict = n_ctx - n_prompt;
  m->last_aceptados = 0;
  m->last_propuestos = 0;

  llama_sampler *smpl = cadena_de(m, s, vetado);
  std::vector<llama_token_data> cand;
  llama_batch_ext *batch = llama_batch_ext_init(m->ctx);
  int32_t result = 0;

  // Una gramática puede lanzar al aceptar un token que no esperaba.
  try {
    if (leer_prompt(m, batch, toks) != 0) {
      result = m->stop.load() ? 0 : -4;
    } else {
      // Entrega un token. Devuelve false cuando hay que terminar.
      auto emitir = [&](llama_token id) {
        return recibir(id) && !m->stop.load() && generados < n_predict;
      };

      std::vector<llama_token> borrador, lote;
      int32_t largo = std::min(4, m->max_borrador);  // se adapta a los aciertos
      llama_token id = elegir(m, m->ctx, smpl, gram, cand, -1);
      bool sigue = !m->stop.load() && emitir(id);
      while (sigue) {
        const int32_t pos = (int32_t)m->kv_tokens.size();
        m->kv_tokens.push_back(id);
        proponer(m->kv_tokens, m->kv_tokens,
                 std::min({largo, n_predict - generados - 1, n_ctx - pos - 2}),
                 borrador);
        lote.assign(1, id);
        lote.insert(lote.end(), borrador.begin(), borrador.end());
        if (eval(m, batch, lote.data(), (int32_t)lote.size(), pos, true) != 0) {
          olvidar(m);
          if (!m->stop.load()) result = -4;
          break;
        }
        size_t ok = 0;
        while (true) {
          id = elegir(m, m->ctx, smpl, gram, cand, (int32_t)ok);
          const bool acierto = ok < borrador.size() && id == borrador[ok];
          sigue = emitir(id);
          if (!acierto) break;
          m->kv_tokens.push_back(id);
          ++ok;
          if (!sigue) break;
        }
        if (!borrador.empty()) {
          m->last_propuestos += (int32_t)borrador.size();
          m->last_aceptados += (int32_t)ok;
          largo = ok == borrador.size() ? std::min(m->max_borrador, largo * 2)
                  : ok == 0             ? std::max(1, largo / 2)
                                        : largo;
        }
        if (ok < borrador.size()) {
          // Lo rechazado sale de la memoria del modelo.
          const std::vector<llama_token> buenos = m->kv_tokens;
          const int32_t queda = retroceder(m, (int32_t)buenos.size());
          if (queda < (int32_t)buenos.size() && sigue &&
              prefill(m, batch, buenos, queda, 0) != 0) {
            olvidar(m);
            if (!m->stop.load()) result = -4;
            break;
          }
        }
      }
    }
  } catch (const std::exception &) {
    olvidar(m);
    result = -4;
  }

  llama_batch_ext_free(batch);
  llama_sampler_free(smpl);
  m->last_truncated = result == 0 && !m->stop.load() && generados >= n_predict;
  m->stop.store(false);
  return result < 0 ? result : generados;
}

int32_t vllm_generate(vllm_model *m, const char *prompt, vllm_sampling s,
                      const char *const *stops_c, int32_t n_stops,
                      vllm_token_cb cb, void *user) {
  if (!m || !prompt) return -1;
  llama_sampler *gram = gramatica_de(m);
  emisor sale(m, stops_c, n_stops);
  std::string trozo;
  bool corte = false;
  const int32_t r = generar(m, tokenizar(m, prompt), s, gram, sale.generados, [&](llama_token id) {
    const bool mas = sale.anadir(id, trozo);
    if (!trozo.empty() && cb && cb(trozo.c_str(), user) != 0) m->stop.store(true);
    corte = m->stop.load();
    return mas;
  });
  if (gram) llama_sampler_free(gram);
  const std::string resto = sale.resto();
  if (r >= 0 && !resto.empty() && cb && !corte) cb(resto.c_str(), user);
  return r;
}

void vllm_stop(vllm_model *m) {
  if (m) m->stop.store(true);
}

void vllm_free(vllm_model *m) {
  if (!m) return;
  if (m->ctx) llama_free(m->ctx);
  if (m->model) llama_model_free(m->model);
  delete m;
}

// ── Embeddings ─────────────────────────────────────────────────────────────

struct vllm_embedder {
  llama_model *model = nullptr;
  llama_context *ctx = nullptr;
  const llama_vocab *vocab = nullptr;
  int32_t dim = 0;
  int32_t n_ctx = 512;
};

vllm_embedder *vllm_embed_load(const char *path, int32_t n_threads, char *err,
                               int32_t err_len) {
  init_backends();
  auto mp = llama_model_default_params();
  mp.n_gpu_layers = 0;  // modelo pequeño: la CPU basta y evita sorpresas
  static ggml_backend_dev_t no_devices[] = {nullptr};
  mp.devices = no_devices;
  llama_model *model = llama_model_load_from_file(path, mp);
  if (!model) {
    set_err(err, err_len, "no se pudo cargar el modelo de embeddings");
    return nullptr;
  }
  auto *e = new vllm_embedder();
  e->model = model;
  e->vocab = llama_model_get_vocab(model);
  e->dim = llama_model_n_embd_out(model);
  if (e->dim <= 0) e->dim = llama_model_n_embd(model);
  const int32_t train = llama_model_n_ctx_train(model);
  e->n_ctx = train > 0 && train < 512 ? train : 512;

  auto cp = llama_context_default_params();
  cp.embeddings = true;
  cp.op_offload = false;
  cp.n_ctx = (uint32_t)e->n_ctx;
  // Sin atención causal la secuencia entera va en un único ubatch.
  cp.n_batch = (uint32_t)e->n_ctx;
  cp.n_ubatch = (uint32_t)e->n_ctx;
  int32_t threads = n_threads;
  if (threads <= 0) {
    const unsigned hw = std::thread::hardware_concurrency();
    threads = hw > 1 ? (int32_t)(hw / 2) : 1;
  }
  cp.n_threads = threads;
  cp.n_threads_batch = threads;
  e->ctx = llama_init_from_model(model, cp);
  if (!e->ctx) {
    set_err(err, err_len, "no se pudo crear el contexto de embeddings");
    llama_model_free(model);
    delete e;
    return nullptr;
  }
  if (llama_pooling_type(e->ctx) == LLAMA_POOLING_TYPE_NONE) {
    set_err(err, err_len, "el modelo no declara pooling: no es de embeddings");
    llama_free(e->ctx);
    llama_model_free(model);
    delete e;
    return nullptr;
  }
  return e;
}

int32_t vllm_embed_dim(vllm_embedder *e) { return e ? e->dim : 0; }

int32_t vllm_embed(vllm_embedder *e, const char *text, float *out,
                   int32_t cap) {
  if (!e || !text) return -1;
  if (cap < e->dim) return -3;
  const int32_t len = (int32_t)strlen(text);
  int32_t n = -llama_tokenize(e->vocab, text, len, nullptr, 0, true, true);
  if (n <= 0) return -2;
  std::vector<llama_token> toks(n);
  if (llama_tokenize(e->vocab, text, len, toks.data(), n, true, true) < 0) {
    return -2;
  }
  if (n > e->n_ctx) n = e->n_ctx;  // truncar (el fragmento ya es corto)

  llama_memory_clear(llama_get_memory(e->ctx), true);
  llama_batch_ext *batch = llama_batch_ext_init(e->ctx);
  for (int32_t i = 0; i < n; ++i) {
    const int32_t idx = llama_batch_ext_add_token(batch, 0, toks[i]);
    const llama_pos pos = i;
    llama_batch_ext_set_pos(batch, idx, &pos);
    llama_batch_ext_set_output_embd(batch, idx, true);
  }
  const int32_t rc = llama_process(e->ctx, LLAMA_PROCESS_TYPE_DECODE, batch);
  llama_batch_ext_free(batch);
  if (rc < 0) return -4;

  const float *v = llama_get_embeddings_seq(e->ctx, 0);
  if (!v) return -4;
  double norm = 0;
  for (int32_t i = 0; i < e->dim; ++i) norm += (double)v[i] * v[i];
  const float inv = norm > 0 ? (float)(1.0 / std::sqrt(norm)) : 0.f;
  for (int32_t i = 0; i < e->dim; ++i) out[i] = v[i] * inv;
  return e->dim;
}

void vllm_embed_free(vllm_embedder *e) {
  if (!e) return;
  if (e->ctx) llama_free(e->ctx);
  if (e->model) llama_model_free(e->model);
  delete e;
}

// ── Leer imágenes ─────────────────────────────────────────────────────────

struct vllm_vision {
  llama_model *model = nullptr;
  llama_context *ctx = nullptr;
  mtmd_context *mm = nullptr;
  const llama_vocab *vocab = nullptr;
  std::atomic<bool> stop{false};
  // Última imagen leída y posición en la que acaba dentro de la caché KV: otra
  // pregunta sobre ella (la tabla, el gráfico) no la vuelve a mirar entera.
  std::vector<uint8_t> imagen;
  std::string antes;  // texto del prompt anterior a la imagen
  llama_pos fin_imagen = 0;
};

static bool abort_vision(void *data) {
  return static_cast<vllm_vision *>(data)->stop.load();
}

void vllm_vision_free(vllm_vision *v) {
  if (!v) return;
  if (v->mm) mtmd_free(v->mm);
  if (v->ctx) llama_free(v->ctx);
  if (v->model) llama_model_free(v->model);
  delete v;
}

vllm_vision *vllm_vision_load(const char *path, const char *mmproj,
                              int32_t n_threads, char *err, int32_t err_len) {
  init_backends();
  mtmd_helper_log_set(quiet_log, nullptr);
  auto *v = new vllm_vision();
  auto falla = [&](const char *motivo) -> vllm_vision * {
    set_err(err, err_len, motivo);
    vllm_vision_free(v);
    return nullptr;
  };

  auto mp = llama_model_default_params();
  mp.n_gpu_layers = 0;
  static ggml_backend_dev_t no_devices[] = {nullptr};
  mp.devices = no_devices;
  v->model = llama_model_load_from_file(path, mp);
  if (!v->model) return falla("no se pudo cargar el modelo de lectura de imágenes");
  v->vocab = llama_model_get_vocab(v->model);

  int32_t threads = n_threads;
  if (threads <= 0) {
    const unsigned hw = std::thread::hardware_concurrency();
    threads = hw > 1 ? (int32_t)(hw / 2) : 1;
  }
  auto cp = llama_context_default_params();
  cp.n_ctx = 4096;
  cp.n_batch = 512;
  cp.op_offload = false;
  cp.n_threads = threads;
  cp.n_threads_batch = threads;
  v->ctx = llama_init_from_model(v->model, cp);
  if (!v->ctx) return falla("no se pudo crear el contexto (¿memoria insuficiente?)");
  llama_set_abort_callback(v->ctx, abort_vision, v);

  auto vp = mtmd_context_params_default();
  vp.use_gpu = false;
  vp.print_timings = false;
  vp.warmup = false;
  vp.n_threads = threads;
  v->mm = mtmd_init_from_file(mmproj, v->model, vp);
  if (!v->mm || !mtmd_support_vision(v->mm)) {
    return falla("no se pudo cargar el proyector de imágenes (mmproj)");
  }
  return v;
}

int32_t vllm_vision_read(vllm_vision *v, const uint8_t *data, int32_t len,
                         const char *prompt, int32_t n_predict,
                         vllm_token_cb cb, void *user) {
  if (!v || !data || len <= 0 || !prompt) return -1;
  v->stop.store(false);
  const char *marca = strstr(prompt, mtmd_default_marker());
  if (!marca) return -2;
  const std::string antes(prompt, (size_t)(marca - prompt));

  auto img = mtmd_helper_bitmap_init_from_buf(v->mm, data, (size_t)len, false,
                                              mtmd_helper_init_opt_default());
  if (!img.bitmap) return -2;
  mtmd_input_text texto;
  texto.text = prompt;
  texto.text_len = strlen(prompt);
  texto.add_special = false;  // el prompt ya trae la plantilla completa
  texto.parse_special = true;
  mtmd_input_chunks *trozos = mtmd_input_chunks_init();
  const mtmd_bitmap *mapas[] = {img.bitmap};
  const int32_t tk = mtmd_tokenize(v->mm, trozos, &texto, mapas, 1);
  mtmd_bitmap_free(img.bitmap);
  if (tk != 0) {
    mtmd_input_chunks_free(trozos);
    return -2;
  }
  const int32_t n_ctx = (int32_t)llama_n_ctx(v->ctx);
  const int32_t usados = (int32_t)mtmd_helper_get_n_tokens(trozos);
  if (usados + 16 > n_ctx) {
    mtmd_input_chunks_free(trozos);
    return -3;
  }
  llama_memory_t mem = llama_get_memory(v->ctx);
  const bool misma = v->fin_imagen > 0 && v->antes == antes &&
                     v->imagen.size() == (size_t)len &&
                     memcmp(v->imagen.data(), data, (size_t)len) == 0 &&
                     llama_memory_seq_rm(mem, 0, v->fin_imagen, -1);
  llama_pos pos = misma ? v->fin_imagen : 0;
  if (!misma) {
    v->fin_imagen = 0;
    llama_memory_clear(mem, true);
  }
  int32_t ev = 0;
  const size_t n_trozos = mtmd_input_chunks_size(trozos);
  size_t tras_imagen = 0;  // primer trozo después de la imagen
  for (size_t i = 0; i < n_trozos; ++i) {
    if (mtmd_input_chunk_get_type(mtmd_input_chunks_get(trozos, i)) ==
        MTMD_INPUT_CHUNK_TYPE_IMAGE) {
      tras_imagen = i + 1;
    }
  }
  for (size_t i = misma ? tras_imagen : 0; i < n_trozos && ev == 0; ++i) {
    const mtmd_input_chunk *c = mtmd_input_chunks_get(trozos, i);
    ev = mtmd_helper_eval_chunk_single(v->mm, v->ctx, c, pos, 0, 512,
                                       i + 1 == n_trozos, &pos);
    if (ev == 0 && i + 1 == tras_imagen) {
      v->fin_imagen = pos;
      v->imagen.assign(data, data + len);
      v->antes = antes;
    }
  }
  mtmd_input_chunks_free(trozos);
  if (ev != 0) {
    v->fin_imagen = 0;
    return v->stop.load() ? 0 : -4;
  }

  const int32_t tope = std::min(n_predict > 0 ? n_predict : 1024, n_ctx - usados);
  llama_sampler *voraz = llama_sampler_init_greedy();
  llama_batch_ext *batch = llama_batch_ext_init(v->ctx);
  int32_t n = 0;
  int32_t rc = 0;
  std::string pendiente;
  char buf[512];
  while (n < tope && !v->stop.load()) {
    const llama_token id = llama_sampler_sample(voraz, v->ctx, -1);
    if (llama_vocab_is_eog(v->vocab, id)) break;
    ++n;
    const int32_t k = llama_token_to_piece(v->vocab, id, buf, sizeof(buf), 0, false);
    if (k > 0) pendiente.append(buf, (size_t)k);
    const size_t listo = utf8_complete_len(pendiente, pendiente.size());
    if (listo > 0 && cb) {
      const std::string sale = pendiente.substr(0, listo);
      pendiente.erase(0, listo);
      if (cb(sale.c_str(), user) != 0) break;
    }
    llama_batch_ext_clear(batch);
    const int32_t idx = llama_batch_ext_add_token(batch, 0, id);
    llama_batch_ext_set_pos(batch, idx, &pos);
    llama_batch_ext_set_output_logits(batch, idx, true);
    ++pos;
    if (llama_process(v->ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
      if (!v->stop.load()) rc = -4;
      break;
    }
  }
  llama_batch_ext_free(batch);
  llama_sampler_free(voraz);
  return rc < 0 ? rc : n;
}

void vllm_vision_stop(vllm_vision *v) {
  if (v) v->stop.store(true);
}
