// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Estado interno del motor y las piezas que comparten la generación normal
// (vierordt_llm.cpp) y la de varios candidatos (candidatos.cpp). No es parte de la ABI.
#pragma once

#include <atomic>
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

#include "conversacion.h"
#include "llama.h"
#include "reparto.h"
#include "vierordt_llm.h"

struct vllm_model {
  llama_model *model = nullptr;
  llama_context *ctx = nullptr;
  const llama_vocab *vocab = nullptr;
  llama_context_params cp;  // con lo que se creó ctx: los candidatos lo copian
  std::string chat_template;
  bool has_template = false;
  int32_t n_batch = 512;
  std::atomic<bool> stop{false};
  // Tokens que hay AHORA en la caché KV (secuencia 0), en orden de posición.
  // Permite reutilizar el prefijo común entre peticiones: el prompt de sistema
  // y los turnos previos no se vuelven a evaluar.
  std::vector<llama_token> kv_tokens;
  int32_t last_reused = 0;
  int32_t last_prompt = 0;
  bool last_truncated = false;
  std::vector<int32_t> last_candidatos;  // cómo acabó cada uno (vllm_candidate_state)
  // Arquitecturas con estado recurrente (Qwen3.5, Mamba, Jamba…): su memoria no
  // se puede recortar a voluntad. Se guardan copias del estado durante el
  // prefill y se vuelve a la más cercana, en vez de releer el prompt entero.
  struct punto {
    int32_t n;  // tokens evaluados cuando se guardó
    std::vector<uint8_t> datos;
    bool fijo;  // donde divergió la última petición: el más útil
  };
  bool recurrente = false;
  std::vector<punto> puntos;  // ordenados por n
  // Borrador por copia (prompt lookup): tokens propuestos por paso, 0 = no.
  int32_t max_borrador = 0;
  std::string gramatica;  // GBNF, vacía = sin restricción
  int32_t last_aceptados = 0;
  int32_t last_propuestos = 0;
  reparto sitio;
  std::string donde;
  charla_ptr charla;  // solo si se usan herramientas
};

// Tokens de [prompt], o vacío si no se pudo.
std::vector<llama_token> tokenizar(vllm_model *m, const char *prompt);

// Deja en la memoria (secuencia 0) el prompt entero, releyendo solo lo que cambia
// respecto a la petición anterior. Devuelve 0, o el código de llama_process.
int32_t leer_prompt(vllm_model *m, llama_batch_ext *batch, const std::vector<llama_token> &toks);

// Corta el cálculo en cuanto alguien pide parar.
bool abort_cb(void *data);

llama_sampler *cadena_de(vllm_model *m, const vllm_sampling &s, llama_token vetado = LLAMA_TOKEN_NULL);
llama_sampler *gramatica_de(vllm_model *m);
llama_token elegir(vllm_model *m, llama_context *ctx, llama_sampler *cadena, llama_sampler *gramatica,
                   std::vector<llama_token_data> &cand, int32_t idx);

// Genera desde [toks]. [recibir] se queda cada token y dice si se sigue; quien llama
// cuenta en [generados] los que valen. [vetado] no sale nunca. Devuelve [generados] o el error de vllm_generate.
int32_t generar(vllm_model *m, const std::vector<llama_token> &toks, const vllm_sampling &s,
                llama_sampler *gram, int32_t &generados, const std::function<bool(llama_token)> &recibir,
                llama_token vetado = LLAMA_TOKEN_NULL);

// Propone lo que siguió a los últimos tokens de [h] la última vez que salieron en [donde].
void proponer(const std::vector<llama_token> &h, const std::vector<llama_token> &donde,
              int32_t max, std::vector<llama_token> &out);

// De tokens a texto: junta los caracteres UTF-8 partidos y corta en las paradas.
class emisor {
 public:
  emisor(vllm_model *m, const char *const *paradas, int32_t n);
  // Añade un token. Deja en [out] lo que ya se puede enseñar. Falso si aquí se acaba.
  bool anadir(llama_token id, std::string &out);
  std::string resto() { return std::move(pendiente); }
  int32_t generados = 0;

 private:
  vllm_model *m;
  std::vector<std::string> paradas;
  std::string pendiente;
};
