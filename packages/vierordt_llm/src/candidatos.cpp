// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Varias respuestas al mismo prompt en un solo lote.
//
// Un modelo pequeño acierta a veces, no siempre. Preguntarle otra vez cuesta lo mismo
// que la primera; generar varias a la vez, bastante menos: cada paso recorre los pesos
// una sola vez para todas, y el prompt se lee una. Cuál vale no lo decide el motor: lo
// decide quien pueda ejecutarlas.

#include <algorithm>
#include <memory>

#include "motor.h"

namespace {

struct libera_sampler {
  void operator()(llama_sampler *s) const { llama_sampler_free(s); }
};
using sampler_ptr = std::unique_ptr<llama_sampler, libera_sampler>;

struct libera_ctx {
  void operator()(llama_context *c) const { llama_free(c); }
};
using ctx_ptr = std::unique_ptr<llama_context, libera_ctx>;

// Contexto con sitio para [n] respuestas que parten del prompt que hay en m->ctx. Los
// pesos son los mismos; lo leído se copia, no se vuelve a evaluar.
ctx_ptr abrir_para(vllm_model *m, int32_t n, int32_t celdas) {
  // Con otro n_rs_seq, el estado recurrente no se podría copiar.
  llama_context_params cp = m->cp;
  cp.n_ctx = (uint32_t)celdas;
  cp.n_seq_max = (uint32_t)n;
  cp.kv_unified = true;  // el prompt ocupa sus celdas una vez, no n
  ctx_ptr ctx(llama_init_from_model(m->model, cp));
  if (!ctx) return nullptr;
  std::vector<uint8_t> estado(llama_state_seq_get_size(m->ctx, 0));
  const size_t tam = llama_state_seq_get_data(m->ctx, estado.data(), estado.size(), 0);
  if (tam == 0 || llama_state_seq_set_data(ctx.get(), estado.data(), tam, 0) == 0) return nullptr;
  for (int32_t i = 1; i < n; ++i) {
    llama_memory_seq_cp(llama_get_memory(ctx.get()), 0, i, -1, -1);
  }
  llama_set_abort_callback(ctx.get(), abort_cb, m);
  return ctx;
}

struct candidato {
  candidato(vllm_model *m, const vllm_sampling &s, const char *const *paradas, int32_t n)
      : cadena(cadena_de(m, s)), gramatica(gramatica_de(m)), sale(m, paradas, n),
        largo(std::min(4, m->max_borrador)) {}

  sampler_ptr cadena, gramatica;
  emisor sale;
  std::vector<llama_token> escrito;   // prompt y lo suyo, tal como está en la memoria
  std::vector<llama_token> borrador;
  llama_token id = LLAMA_TOKEN_NULL;  // elegido y aún sin evaluar
  int32_t en_lote = 0;                // dónde empieza lo suyo en el lote
  int32_t largo;                      // borrador: se adapta a los aciertos
  bool vivo = true;
};

}  // namespace

int32_t vllm_candidate_state(vllm_model *m, int32_t i) {
  if (!m || i < 0 || (size_t)i >= m->last_candidatos.size()) return -1;
  return m->last_candidatos[(size_t)i];
}

int32_t vllm_generate_many(vllm_model *m, const char *prompt, const vllm_sampling *s,
                           int32_t n, const char *const *paradas, int32_t n_paradas,
                           vllm_candidate_cb cb, void *user) {
  if (!m || !prompt || !s || n <= 0) return -1;
  m->stop.store(false);
  m->last_truncated = false;
  m->last_prompt = m->last_aceptados = m->last_propuestos = 0;
  m->last_candidatos.clear();

  const std::vector<llama_token> toks = tokenizar(m, prompt);
  if (toks.empty()) return -2;
  const int32_t n_prompt = (int32_t)toks.size();
  const int32_t libre = (int32_t)llama_n_ctx(m->ctx) - n_prompt;
  m->last_prompt = n_prompt;
  if (libre <= 0) return -3;
  int32_t tope = std::min(s[0].n_predict > 0 ? s[0].n_predict : 512, libre);
  // Mejor menos candidatos que cortados.
  const int32_t margen = m->max_borrador + 1;
  n = std::max(1, std::min({n, 8, libre / (tope + margen)}));

  std::vector<std::unique_ptr<candidato>> todos;
  std::vector<llama_token_data> cand;
  std::string trozo;
  int32_t vivos = 0, fallo = 0;
  m->last_candidatos.assign((size_t)n, 2);

  // Da a [c] un token elegido. Falso si el candidato termina.
  auto tomar = [&](int32_t i, candidato &c, llama_token id) {
    const bool mas = c.sale.anadir(id, trozo);
    bool parado = !trozo.empty() && cb && cb(i, trozo.c_str(), user) != 0;
    if (mas && !parado && c.sale.generados < tope && !m->stop.load()) {
      c.id = id;
      return true;
    }
    if (!parado && !m->stop.load()) {
      const std::string resto = c.sale.resto();
      if (!resto.empty() && cb) parado = cb(i, resto.c_str(), user) != 0;
      m->last_candidatos[(size_t)i] = mas ? 1 : 0;
    }
    c.vivo = false;
    --vivos;
    return false;
  };

  llama_batch_ext *lote = llama_batch_ext_init(m->ctx);
  fallo = leer_prompt(m, lote, toks) != 0;
  llama_batch_ext_free(lote);
  if (fallo) return m->stop.exchange(false) ? 0 : -4;
  const ctx_ptr ctx = abrir_para(m, n, n_prompt + n * (tope + margen));
  if (!ctx) return -6;
  llama_memory_t mem = llama_get_memory(ctx.get());
  lote = llama_batch_ext_init(ctx.get());
  for (int32_t i = 0; i < n; ++i) {
    todos.push_back(std::make_unique<candidato>(m, s[i], paradas, n_paradas));
    todos.back()->escrito = toks;
  }
  vivos = n;
  // Todos eligen su primer token de la misma salida: la del prompt.
  for (int32_t i = 0; i < n; ++i) {
    auto &c = *todos[(size_t)i];
    tomar(i, c, elegir(m, m->ctx, c.cadena.get(), c.gramatica.get(), cand, -1));
  }

  while (vivos > 0 && !m->stop.load()) {
    llama_batch_ext_clear(lote);
    int32_t puestos = 0;
    for (int32_t i = 0; i < n; ++i) {
      auto &c = *todos[(size_t)i];
      if (!c.vivo) continue;
      const int32_t pos = (int32_t)c.escrito.size();
      c.escrito.push_back(c.id);
      c.borrador.clear();
      if (m->max_borrador > 0) {
        const int32_t max = std::min(c.largo, tope - c.sale.generados - 1);
        proponer(c.escrito, c.escrito, max, c.borrador);
        // Los demás resuelven lo mismo: si van por delante, sirven de guion.
        for (int32_t k = 0; k < n && c.borrador.empty(); ++k) {
          if (k != i) proponer(c.escrito, todos[(size_t)k]->escrito, max, c.borrador);
        }
      }
      c.en_lote = puestos;
      auto poner = [&](llama_token t, llama_pos p) {
        const int32_t idx = llama_batch_ext_add_token(lote, i, t);
        llama_batch_ext_set_pos(lote, idx, &p);
        llama_batch_ext_set_output_logits(lote, idx, true);
        ++puestos;
      };
      poner(c.id, pos);
      for (size_t k = 0; k < c.borrador.size(); ++k) {
        poner(c.borrador[k], pos + 1 + (llama_pos)k);
      }
    }
    if (llama_process(ctx.get(), LLAMA_PROCESS_TYPE_DECODE, lote) != 0) {
      fallo = 1;
      break;
    }
    for (int32_t i = 0; i < n; ++i) {
      auto &c = *todos[(size_t)i];
      if (!c.vivo) continue;
      size_t ok = 0;
      while (true) {
        const llama_token id =
            elegir(m, ctx.get(), c.cadena.get(), c.gramatica.get(), cand, c.en_lote + (int32_t)ok);
        const bool acierto = ok < c.borrador.size() && id == c.borrador[ok];
        const bool sigue = tomar(i, c, id);
        if (!acierto) break;
        c.escrito.push_back(id);
        ++ok;
        if (!sigue) break;
      }
      if (!c.borrador.empty()) {
        m->last_propuestos += (int32_t)c.borrador.size();
        m->last_aceptados += (int32_t)ok;
        c.largo = ok == c.borrador.size() ? std::min(m->max_borrador, c.largo * 2)
                  : ok == 0               ? std::max(1, c.largo / 2)
                                          : c.largo;
      }
      if (c.vivo && ok < c.borrador.size() &&
          !llama_memory_seq_rm(mem, i, (llama_pos)c.escrito.size(), -1)) {
        c.vivo = false;  // sin poder quitar lo rechazado, lo siguiente saldría mal
        --vivos;
      }
      // Quien termina deja su sitio a los demás.
      if (!c.vivo) llama_memory_seq_rm(mem, i, -1, -1);
    }
  }

  int32_t total = 0;
  for (const auto &c : todos) total += c->sale.generados;
  llama_batch_ext_free(lote);
  m->last_truncated = !m->last_candidatos.empty() && m->last_candidatos[0] == 1;
  const bool parado = m->stop.exchange(false);
  return fallo && !parado ? -4 : total;
}
