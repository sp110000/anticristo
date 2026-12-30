// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/medidor.dart
//
// Lo que el motor sabe de la última respuesta y el texto no cuenta: si se cortó
// y cuántos tokens ocupaba de verdad lo que se le dio.

import 'context_policy.dart';

class Medidor {
  /// La última respuesta se acabó por falta de sitio, no porque hubiera terminado.
  bool cortada = false;

  /// Letras que caben en un token con este modelo y estos textos.
  double _letras = ContextPolicy.letrasPorDefecto;
  int _vistas = 0;

  void empieza() => cortada = false;

  void anota({required int letras, int? tokens, bool cortada = false}) {
    this.cortada = cortada;
    if (tokens == null || tokens < 200 || letras < 200) return;
    final r = letras / tokens;
    // Manda lo peor que se ha visto: pasarse de la ventana cuesta la respuesta.
    _letras = _vistas++ == 0 || r < _letras ? r : _letras;
  }

  /// La misma ventana con la medida real. En una ventana grande sobra sitio y más
  /// texto solo tarda más, así que ahí nunca se amplía.
  ContextPolicy ajustar(ContextPolicy p) {
    if (_vistas == 0) return p;
    final tope = p.tokens <= 4096 ? 3.6 : ContextPolicy.letrasPorDefecto;
    return p.con(letras: (_letras * .95).clamp(1.5, tope));
  }
}
