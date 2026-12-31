// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lo que el modelo guarda entre conversaciones con herramientas (conversacion.cpp).
#pragma once

#include <memory>

struct conversaciones;
struct conversaciones_libera {
  void operator()(conversaciones *c) const;
};
using charla_ptr = std::unique_ptr<conversaciones, conversaciones_libera>;
