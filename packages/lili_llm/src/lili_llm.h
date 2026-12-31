// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lili_llm.h — interfaz C ESTABLE entre LILI (Dart FFI) y llama.cpp.
//
// Por qué existe: la API C de llama.cpp cambia con frecuencia (p. ej.
// `llama_decode` → `llama_process`). Dart solo se enlaza a ESTAS funciones;
// al actualizar llama.cpp solo se adapta `lili_llm.cpp`. Si cambias esta
// interfaz, sube VLLM_ABI_VERSION y actualiza `lib/src/bindings.dart`.

#ifndef LILI_LLM_H
#define LILI_LLM_H

#include <stdint.h>

#if defined(_WIN32)
#define VLLM_API __declspec(dllexport)
#else
#define VLLM_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define VLLM_ABI_VERSION 11

typedef struct vllm_model vllm_model;

// Recibe cada fragmento de texto generado (UTF-8 completo, ya filtrado de
// secuencias de parada). Se invoca en el MISMO hilo que vllm_generate.
// Devolver != 0 pide detener la generación.
typedef int32_t (*vllm_token_cb)(const char *piece, void *user);

typedef struct vllm_params {
  int32_t n_ctx;          // tokens de contexto (0 = el del modelo, acotado)
  int32_t n_threads;      // 0 = automático
  int32_t n_gpu_layers;   // capas a GPU (-1 = las que quepan; el resto, en RAM)
  int32_t use_mmap;       // 1 recomendado
} vllm_params;

typedef struct vllm_sampling {
  int32_t n_predict;      // tope de tokens de respuesta
  float temperature;      // 0 = voraz (greedy)
  int32_t top_k;
  float top_p;
  float min_p;
  float repeat_penalty;   // 1.0 = desactivada
  int32_t repeat_last_n;
  uint32_t seed;
} vllm_sampling;

// Llamar ANTES que cualquier otra función. allow_gpu = 0 (por defecto): el
// módulo de GPU (Vulkan) ni se carga. Solo surte efecto la primera vez que se
// inicializan los backends (es decir, cambiarlo exige reiniciar el proceso).
VLLM_API void vllm_configure(int32_t allow_gpu);

// Dispositivos GPU que ve ggml (Vulkan, Metal…), separados por «; ». Cadena
// vacía si no hay ninguno (solo CPU). Válida mientras viva el proceso.
VLLM_API const char *vllm_gpu_info(void);

// Versión de la ABI de este fichero y de llama.cpp con la que se compiló.
VLLM_API int32_t vllm_abi_version(void);
VLLM_API const char *vllm_llama_build(void);

// SHA-256 de un archivo (ABI 11), en hexadecimal: `out` tiene sitio para 65 bytes.
// Con `simple`, sin las instrucciones del procesador (para comparar). 0, o -1 si no
// se pudo leer. No toca ningún modelo.
VLLM_API int32_t vllm_sha256_file(const char *path, int32_t simple, char *out);

// Carga un GGUF. Devuelve NULL si falla y escribe el motivo en err.
VLLM_API vllm_model *vllm_load(const char *path, vllm_params params,
                               char *err, int32_t err_len);

// Plantilla Jinja incrustada en el GGUF (o NULL). Válida hasta vllm_free.
VLLM_API const char *vllm_chat_template(vllm_model *m);

// Tamaño de contexto efectivo.
VLLM_API int32_t vllm_n_ctx(vllm_model *m);

// Megas del modelo en cada sitio: «GPU Vulkan0=14200;RAM Host=6100».
VLLM_API const char *vllm_memory(vllm_model *m);

// Genera a partir de `prompt` (ya formateado con su plantilla). Bloquea hasta
// terminar. Devuelve el nº de tokens generados (>= 0) o un código < 0:
//   -1 modelo nulo · -2 fallo al tokenizar · -3 el prompt no cabe en el
//   contexto · -4 fallo de evaluación. Una parada pedida (vllm_stop o el
//   callback) NO es un error: devuelve los tokens generados hasta entonces.
VLLM_API int32_t vllm_generate(vllm_model *m, const char *prompt,
                               vllm_sampling s, const char *const *stops,
                               int32_t n_stops, vllm_token_cb cb, void *user);

// Gramática GBNF (ABI 7) que tienen que cumplir las siguientes vllm_generate:
// el motor no deja salir otra cosa. NULL o "" la quita. Devuelve 0, o -1 si la
// gramática no es válida (y entonces no queda ninguna).
VLLM_API int32_t vllm_set_grammar(vllm_model *m, const char *gbnf);

// Tokens del prompt reutilizados de la caché KV en la última vllm_generate
// (diagnóstico). La caché se conserva entre peticiones: solo se evalúa lo que
// difiere del prompt anterior (prompt de sistema e historial ya están).
VLLM_API int32_t vllm_last_reused(vllm_model *m);

// ABI 8. Tokens del prompt de la última vllm_generate, y si terminó por falta de
// sitio (n_predict o la ventana) y no porque el modelo acabara.
VLLM_API int32_t vllm_last_prompt(vllm_model *m);
VLLM_API int32_t vllm_last_truncated(vllm_model *m);

// ── Varios candidatos a la vez (ABI 9) ─────────────────────────────────────
// Respuestas distintas al mismo prompt, que se lee una sola vez, avanzando todas en
// el mismo lote: comparten el paso por los pesos, que en CPU es lo que tarda. Se
// copian borradores unas a otras. Usan un contexto propio que solo existe mientras
// dura la llamada: quien no las pide no gasta memoria en ellas.
//
// Recibe los fragmentos del candidato `i`. Devolver != 0 para ese y solo ese.
typedef int32_t (*vllm_candidate_cb)(int32_t i, const char *piece, void *user);

// `s` tiene `n` muestreos, uno por candidato (como mucho 8); el tope de tokens es el
// del primero. Juntos no ocupan más celdas que la ventana del modelo: si no caben
// todos se hacen menos, empezando por el primero. Devuelve los tokens generados entre
// todos, o < 0 como vllm_generate; -6: no hay memoria para el contexto.
VLLM_API int32_t vllm_generate_many(vllm_model *m, const char *prompt,
                                    const vllm_sampling *s, int32_t n,
                                    const char *const *stops, int32_t n_stops,
                                    vllm_candidate_cb cb, void *user);

// Cómo acabó el candidato `i` de la última: 0 entero, 1 cortado por falta de sitio,
// 2 parado, -1 no se hizo.
VLLM_API int32_t vllm_candidate_state(vllm_model *m, int32_t i);

// ── Conversación con herramientas (ABI 10) ─────────────────────────────────
// [peticion] es JSON con lo de la API de OpenAI: {"messages", "tools", "tool_choice",
// "parallel_tool_calls", "json_schema", "enable_thinking"}. La plantilla del modelo escribe el prompt y
// una gramática hace que sus llamadas sean válidas. [cb] recibe solo el texto para la
// persona. Devuelve lo mismo que vllm_generate, o -7 si este modelo no puede (no se ha
// generado nada: usa vllm_generate con tu propio prompt).
VLLM_API int32_t vllm_chat(vllm_model *m, const char *peticion, vllm_sampling s,
                           const char *const *stops, int32_t n_stops,
                           vllm_token_cb cb, void *user);
// De la última vllm_chat: {"content", "reasoning", "tool_calls": [{"name", "arguments"}]},
// con `arguments` como texto JSON; o {"error"} tras un -7. Válido hasta la siguiente.
VLLM_API const char *vllm_chat_result(vllm_model *m);

// Borrador por copia (ABI 4): cuando lo último generado ya apareció en el
// prompt, se proponen los tokens que seguían y el modelo los comprueba en un
// solo paso. Decide el modelo, no la copia: solo ahorra pasos. Activo por
// defecto; 0 lo desactiva.
VLLM_API void vllm_set_lookup(vllm_model *m, int32_t max_draft);
// Tokens propuestos y aceptados en la última vllm_generate (diagnóstico).
VLLM_API int32_t vllm_last_drafted(vllm_model *m);
VLLM_API int32_t vllm_last_accepted(vllm_model *m);

// Pide detener la generación en curso. Seguro desde CUALQUIER hilo: corta
// también el prefill (callback de aborto de llama.cpp).
VLLM_API void vllm_stop(vllm_model *m);

VLLM_API void vllm_free(vllm_model *m);

// ── Embeddings (ABI 3) ─────────────────────────────────────────────────────
// Modelo de EMBEDDINGS (p. ej. multilingual-e5-small): contexto aparte con
// `embeddings = true` y el pooling que declara el GGUF. Sustituye a ONNX: el
// mismo llama.cpp genera los vectores de la búsqueda por significado.
typedef struct vllm_embedder vllm_embedder;

VLLM_API vllm_embedder *vllm_embed_load(const char *path, int32_t n_threads,
                                        char *err, int32_t err_len);
// Dimensión del vector.
VLLM_API int32_t vllm_embed_dim(vllm_embedder *e);
// Escribe en `out` (capacidad `cap` floats) el vector normalizado L2 de
// `text` (se trunca al contexto del modelo). Devuelve la dimensión o < 0:
//   -1 nulo · -2 tokenizar · -3 cap insuficiente · -4 evaluación.
VLLM_API int32_t vllm_embed(vllm_embedder *e, const char *text, float *out,
                            int32_t cap);
VLLM_API void vllm_embed_free(vllm_embedder *e);

// ── Leer imágenes (ABI 5) ──────────────────────────────────────────────────
// Modelo de visión (GGUF de texto + su proyector `mmproj`), p. ej.
// PaddleOCR-VL: convierte la imagen de una página en texto.
typedef struct vllm_vision vllm_vision;

VLLM_API vllm_vision *vllm_vision_load(const char *path, const char *mmproj,
                                       int32_t n_threads, char *err,
                                       int32_t err_len);
// Lee la imagen `data` (fichero PNG o JPEG completo) con `prompt`, donde
// «<__media__>» marca el sitio de la imagen, ya con la plantilla del modelo.
// Devuelve los tokens generados o < 0: -1 nulo · -2 imagen o prompt no
// válidos · -3 no cabe en el contexto · -4 evaluación.
VLLM_API int32_t vllm_vision_read(vllm_vision *v, const uint8_t *data,
                                  int32_t len, const char *prompt,
                                  int32_t n_predict, vllm_token_cb cb,
                                  void *user);
// Pide parar. Seguro desde cualquier hilo.
VLLM_API void vllm_vision_stop(vllm_vision *v);
VLLM_API void vllm_vision_free(vllm_vision *v);

#ifdef __cplusplus
}
#endif

#endif  // LILI_LLM_H
