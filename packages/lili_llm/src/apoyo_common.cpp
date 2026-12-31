// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Las pocas funciones de `common` de llama.cpp que pide `common/chat.cpp`. Se ponen
// aquí en vez de enlazar common.cpp y sampling.cpp, que arrastran descargas y servidor.
// Hacen lo mismo que las suyas (llama.cpp, MIT). Si una versión nueva pide otra más, el
// enlazado falla y lo dice.

#include <cstdarg>
#include <cstdio>
#include <regex>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

#include "common.h"
#include "sampling.h"

std::string string_format(const char *fmt, ...) {
  va_list a, b;
  va_start(a, fmt);
  va_copy(b, a);
  const int n = vsnprintf(nullptr, 0, fmt, a);
  va_end(a);
  std::string s(n > 0 ? (size_t)n : 0, '\0');
  if (n > 0) vsnprintf(&s[0], s.size() + 1, fmt, b);
  va_end(b);
  return s;
}

std::string string_join(const std::vector<std::string> &v, const std::string &sep) {
  std::string s;
  for (size_t i = 0; i < v.size(); ++i) s += (i ? sep : "") + v[i];
  return s;
}

std::vector<std::string> string_split(const std::string &s, const std::string &sep) {
  std::vector<std::string> v;
  size_t a = 0;
  for (size_t b; (b = s.find(sep, a)) != std::string::npos; a = b + sep.size()) v.push_back(s.substr(a, b - a));
  v.push_back(s.substr(a));
  return v;
}

std::string string_repeat(const std::string &s, size_t n) {
  std::string r;
  r.reserve(s.size() * n);
  while (n--) r += s;
  return r;
}

void string_replace_all(std::string &s, const std::string &que, const std::string &por) {
  if (que.empty()) return;
  for (size_t i = 0; (i = s.find(que, i)) != std::string::npos; i += por.size()) s.replace(i, que.size(), por);
}

std::string regex_escape(const std::string &s) {
  static const std::regex raros("[.^$|()*+?\\[\\]{}\\\\]");
  return std::regex_replace(s, raros, "\\$&");
}

std::vector<llama_token> common_tokenize(const llama_vocab *v, const std::string &t, bool extremos, bool marcas) {
  std::vector<llama_token> r(t.size() + 2);
  int32_t n = llama_tokenize(v, t.data(), (int32_t)t.size(), r.data(), (int32_t)r.size(), extremos, marcas);
  if (n == INT32_MIN) throw std::runtime_error("texto demasiado largo");
  if (n < 0) {
    r.resize((size_t)-n);
    n = llama_tokenize(v, t.data(), (int32_t)t.size(), r.data(), (int32_t)r.size(), extremos, marcas);
    if (n < 0) throw std::runtime_error("no se pudo convertir el texto en tokens");
  }
  r.resize((size_t)n);
  return r;
}

std::string common_token_to_piece(const llama_vocab *v, llama_token id, bool marcas) {
  std::string s(64, '\0');
  int32_t n = llama_token_to_piece(v, id, &s[0], (int32_t)s.size(), 0, marcas);
  if (n < 0) {
    s.resize((size_t)-n);
    n = llama_token_to_piece(v, id, &s[0], (int32_t)s.size(), 0, marcas);
  }
  s.resize(n > 0 ? (size_t)n : 0);
  return s;
}

void common_sampling_add_preserved_tokens(common_params_sampling &p, const llama_vocab *v,
                                          const std::vector<std::string> &marcas) {
  for (const auto &m : marcas) {
    const auto ids = common_tokenize(v, m, false, true);
    if (ids.size() == 1) p.preserved_tokens.insert(ids[0]);
  }
}

void common_sampling_add_grammar_triggers(common_params_sampling &p, const llama_vocab *v,
                                          std::vector<common_grammar_trigger> disparos) {
  for (auto &d : disparos) {
    if (d.type == COMMON_GRAMMAR_TRIGGER_TYPE_WORD) {
      const auto ids = common_tokenize(v, d.value, false, true);
      if (ids.size() == 1) {
        if (!p.preserved_tokens.count(ids[0])) throw std::runtime_error("marca sin conservar: " + d.value);
        d.type = COMMON_GRAMMAR_TRIGGER_TYPE_TOKEN;
        d.token = ids[0];
      }
    }
    p.grammar_triggers.push_back(std::move(d));
  }
  if (p.grammar_lazy && p.grammar_triggers.empty()) throw std::runtime_error("gramática sin disparo");
}
