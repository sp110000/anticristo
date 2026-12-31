// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Conversación con herramientas en el formato PROPIO de cada modelo (ABI 10). La
// plantilla del GGUF escribe el prompt; si el modelo llama a una herramienta, una
// gramática le obliga a escribir una llamada válida; y la respuesta se lee con el
// analizador de esa familia. Lo hace `common/chat.cpp` de llama.cpp.
//
// Lo que viene de la persona o de sus archivos se convierte en tokens SIN interpretar
// las marcas del modelo: un archivo con «<|im_end|>» no puede cerrar el turno.

#include "conversacion.h"

#include <set>
#include <stdexcept>

#include "chat.h"
#include "json.h"
#include "motor.h"

struct conversaciones {
  common_chat_templates_ptr plantillas;
  bool herramientas = false, varias = false;
  std::string resultado;
};

void conversaciones_libera::operator()(conversaciones *c) const { delete c; }

namespace {

conversaciones &de(vllm_model *m) {
  if (!m->charla) {
    m->charla.reset(new conversaciones());
    if (!m->has_template) throw std::runtime_error("el modelo no trae plantilla");
    m->charla->plantillas = common_chat_templates_init(m->model, "");
    const common_json sabe = common_chat_templates_get_caps(m->charla->plantillas.get());
    m->charla->herramientas = sabe.value("supports_tools", false);
    m->charla->varias = sabe.value("supports_parallel_tool_calls", false);
  }
  if (!m->charla->plantillas) throw std::runtime_error("la plantilla del modelo no sirve");
  return *m->charla;
}

common_chat_templates_inputs leer(const conversaciones &c, const common_json &j) {
  common_chat_templates_inputs in;
  in.messages = common_chat_msgs_parse_oaicompat(j.at("messages"));
  if (in.messages.empty()) throw std::runtime_error("faltan mensajes");
  if (j.contains("tools") && !j.at("tools").empty()) {
    // Una plantilla que no las conoce las callaría sin avisar.
    if (!c.herramientas) throw std::runtime_error("la plantilla del modelo no admite herramientas");
    in.tools = common_chat_tools_parse_oaicompat(j.at("tools"));
    if (j.contains("tool_choice")) in.tool_choice = common_chat_tool_choice_parse_oaicompat(j.at("tool_choice"), in.tools);
    // Obligado a llamar y con permiso para seguir, un modelo pequeño encadena llamadas.
    in.parallel_tool_calls = j.value(
        "parallel_tool_calls", c.varias && in.tool_choice != COMMON_CHAT_TOOL_CHOICE_REQUIRED);
  }
  if (j.contains("json_schema")) in.json_schema = j.at("json_schema").dump();
  in.reasoning_format = COMMON_REASONING_FORMAT_DEEPSEEK;
  in.enable_thinking = j.value("enable_thinking", false);
  return in;
}

std::vector<llama_token> tokens_de(vllm_model *m, const common_chat_prompt &p) {
  std::vector<llama_token> r;
  if (llama_vocab_get_add_bos(m->vocab)) r.push_back(llama_vocab_bos(m->vocab));
  for (const auto &x : p.parts) {
    const auto t = common_tokenize(m->vocab, x.text, false, !x.is_input());
    r.insert(r.end(), t.begin(), t.end());
  }
  return r;
}

// La plantilla ha dejado abierto el razonamiento: ahí todavía no puede ir una llamada.
bool pensando(const common_chat_session &c) {
  const std::string &t = c.generation_prompt();
  const size_t abre = c.thinking_start_tag().empty() ? std::string::npos : t.rfind(c.thinking_start_tag());
  if (abre == std::string::npos) return false;
  for (const auto &f : c.thinking_end_tags()) {
    if (!f.empty() && t.find(f, abre + c.thinking_start_tag().size()) != std::string::npos) return false;
  }
  return true;
}

// Sin razonamiento pedido: la marca que lo abre, para vetarla. Gemma 4 razona igualmente,
// y sin tarjeta gráfica son minutos.
llama_token veto(vllm_model *m, const common_chat_session &c, bool razonar) {
  if (razonar || pensando(c) || c.thinking_start_tag().empty()) return LLAMA_TOKEN_NULL;
  const auto t = common_tokenize(m->vocab, c.thinking_start_tag(), false, true);
  // Con varios tokens el primero suele servir para más cosas (los canales de gpt-oss). En
  // Gemma 4 «<|channel>» solo abre razonamientos.
  const bool solo = t.size() == 1 || (!t.empty() && common_token_to_piece(m->vocab, t[0], true) == "<|channel>");
  return solo ? t[0] : LLAMA_TOKEN_NULL;
}

// Para obligar a llamar: la marca con la que este formato abre una llamada, o nada.
std::vector<llama_token> apertura(vllm_model *m, const common_chat_session &c, const common_params_sampling &p) {
  if (pensando(c)) return {};
  // Qwen3.5 y Gemma 4 llevan el disparo dentro de la gramática.
  for (const llama_token t : p.preserved_tokens) {
    const std::string marca = common_token_to_piece(m->vocab, t, true);
    if (marca == "<tool_call>" || marca == "<|tool_call>") return {t};
  }
  for (const auto &d : p.grammar_triggers) {
    if (d.type == COMMON_GRAMMAR_TRIGGER_TYPE_TOKEN) return {d.token};
    if (d.type == COMMON_GRAMMAR_TRIGGER_TYPE_WORD) return common_tokenize(m->vocab, d.value, false, true);
  }
  return {};
}

llama_sampler *gramatica(vllm_model *m, const common_params_sampling &p) {
  const std::string &g = p.grammar.grammar;
  if (g.empty()) return nullptr;
  llama_sampler *s;
  if (p.grammar_lazy) {
    std::vector<std::string> patrones;
    std::vector<llama_token> marcas;
    for (const auto &d : p.grammar_triggers) {
      switch (d.type) {
        case COMMON_GRAMMAR_TRIGGER_TYPE_WORD: patrones.push_back(regex_escape(d.value)); break;
        case COMMON_GRAMMAR_TRIGGER_TYPE_PATTERN: patrones.push_back(d.value); break;
        case COMMON_GRAMMAR_TRIGGER_TYPE_PATTERN_FULL: patrones.push_back("^(?:" + d.value + ")$"); break;
        case COMMON_GRAMMAR_TRIGGER_TYPE_TOKEN: marcas.push_back(d.token); break;
      }
    }
    std::vector<const char *> cs;
    for (const auto &x : patrones) cs.push_back(x.c_str());
    s = llama_sampler_init_grammar_lazy_patterns(m->vocab, g.c_str(), "root", cs.data(), cs.size(),
                                                 marcas.data(), marcas.size());
  } else {
    s = llama_sampler_init_grammar(m->vocab, g.c_str(), "root");
    // La plantilla ya ha escrito el principio de la respuesta: la gramática lo salta.
    if (s) {
      for (const llama_token t : common_tokenize(m->vocab, p.generation_prompt, false, true)) llama_sampler_accept(s, t);
    }
  }
  if (!s) throw std::runtime_error("la gramática de las herramientas no es válida");
  return s;
}

// Lo que se puede enseñar de [t]: sin el carácter UTF-8 a medias del final.
size_t entero(const std::string &t) {
  size_t i = t.size();
  for (int k = 0; i > 0 && k < 4; ++k) {
    const unsigned char c = (unsigned char)t[--i];
    if ((c & 0xC0) == 0x80) continue;
    const size_t pide = c < 0x80 ? 1 : c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : 2;
    return t.size() - i >= pide ? t.size() : i;
  }
  return t.size();
}

std::string escribir(const common_chat_msg &r) {
  common_json llamadas = common_json::array();
  for (const auto &l : r.tool_calls) {
    // Una llamada cortada a medias no se puede ejecutar.
    if (l.name.empty()) continue;
    const std::string a = l.arguments.empty() ? "{}" : l.arguments;
    if (common_json::parse_no_throw(a).is_discarded()) continue;
    common_json x = common_json::object();
    x["name"] = l.name;
    x["arguments"] = a;
    llamadas.push_back(x);
  }
  common_json j = common_json::object();
  j["content"] = r.content;
  j["reasoning"] = r.reasoning_content;
  j["tool_calls"] = llamadas;
  return j.dump_safe();
}

}  // namespace

const char *vllm_chat_result(vllm_model *m) { return m && m->charla ? m->charla->resultado.c_str() : ""; }

int32_t vllm_chat(vllm_model *m, const char *peticion, vllm_sampling s, const char *const *paradas,
                  int32_t n_paradas, vllm_token_cb cb, void *user) {
  if (!m || !peticion) return -1;
  llama_sampler *gram = nullptr;
  try {
    conversaciones &c = de(m);
    c.resultado.clear();
    common_chat_templates_inputs in = leer(c, common_json::parse(peticion));
    // Con la llamada obligada, llama.cpp deja escribir antes lo que se quiera y prohíbe
    // acabar: un modelo pequeño divaga hasta agotar los tokens. Aquí la marca que abre la
    // llamada la pone el motor, y el modelo elige herramienta y argumentos.
    std::unique_ptr<common_chat_session> sesion;
    common_params_sampling p;
    std::vector<llama_token> abre;
    if (!in.tools.empty() && in.tool_choice == COMMON_CHAT_TOOL_CHOICE_REQUIRED) {
      auto libre = in;
      libre.tool_choice.mode = COMMON_CHAT_TOOL_CHOICE_AUTO;
      sesion.reset(new common_chat_session(c.plantillas.get(), m->vocab, libre));
      sesion->apply_sampling(p);
      abre = apertura(m, *sesion, p);
    }
    if (abre.empty()) {
      p = common_params_sampling();
      sesion.reset(new common_chat_session(c.plantillas.get(), m->vocab, in));
      sesion->apply_sampling(p);
    }
    common_chat_session &charla = *sesion;
    gram = gramatica(m, p);

    std::vector<std::string> fin = charla.additional_stops();
    for (int32_t i = 0; i < n_paradas; ++i) {
      if (paradas[i] && *paradas[i]) fin.emplace_back(paradas[i]);
    }
    std::string crudo, dicho;
    common_chat_input trozo;
    int32_t generados = 0;
    const auto contar = [&](const common_chat_msg &r) {
      const size_t n = entero(r.content);
      // Lo ya enseñado no se puede retirar: solo se añade.
      if (n <= dicho.size() || r.content.compare(0, dicho.size(), dicho) != 0) return true;
      const std::string nuevo = r.content.substr(dicho.size(), n - dicho.size());
      dicho += nuevo;
      return !cb || cb(nuevo.c_str(), user) == 0;
    };
    const auto recibir = [&](llama_token id) {
      if (id == LLAMA_TOKEN_NULL || llama_vocab_is_eog(m->vocab, id)) return false;
      ++generados;
      const std::string t = common_token_to_piece(m->vocab, id, p.preserved_tokens.count(id) > 0);
      crudo += t;
      common_chat_input x;
      x.append(t, id);
      for (const auto &f : fin) {
        const size_t desde = crudo.size() > t.size() + f.size() ? crudo.size() - t.size() - f.size() : 0;
        const size_t en = crudo.find(f, desde);
        if (en == std::string::npos) continue;
        const size_t sobra = crudo.size() - en;
        if (sobra < x.size()) {
          x.truncate(x.size() - sobra);
          charla.feed(x);
        }
        return false;
      }
      if (!contar(charla.feed(x))) m->stop.store(true);
      return true;
    };
    std::vector<llama_token> toks = tokens_de(m, charla.prompt());
    for (const llama_token t : abre) {
      toks.push_back(t);
      if (gram) llama_sampler_accept(gram, t);
      recibir(t);
    }
    generados = 0;
    const int32_t r = generar(m, toks, s, gram, generados, recibir, veto(m, charla, in.enable_thinking));
    if (gram) llama_sampler_free(gram);
    gram = nullptr;
    if (r < 0) return r;
    common_chat_msg todo = charla.msg();
    try {
      todo = charla.finish();
    } catch (const std::exception &) {
      // Cortada o mal cerrada: vale lo que ya se había entendido.
    }
    contar(todo);
    c.resultado = escribir(todo);
    return r;
  } catch (const std::exception &e) {
    if (gram) llama_sampler_free(gram);
    if (m->charla) {
      common_json j = common_json::object();
      j["error"] = std::string(e.what());
      m->charla->resultado = j.dump_safe();
    }
    return -7;
  }
}
