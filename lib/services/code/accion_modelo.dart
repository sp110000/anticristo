// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/accion_modelo.dart
//
// Convierte la respuesta de un modelo en UNA acción tipada. Los modelos
// pequeños no tienen llamadas nativas a herramientas fiables: envuelven el
// JSON en ```json, piensan en voz alta, meten saltos de línea sin escapar
// dentro de las cadenas o ponen el código en un bloque aparte. Aquí se admite
// todo eso, pero el resultado es siempre un objeto JSON validado o `null`:
// ningún texto libre llega a ejecutarse.

import 'dart:convert';

class AccionModelo {
  static final _pensamiento = RegExp(
      r'<think>[\s\S]*?</think>|<\|channel>[\s\S]*?<channel\|>');
  static final _bloque = RegExp(r'```[^\n`]*\n([\s\S]*?)\n?```');

  /// Primera acción de [texto], o `null` si no hay ningún objeto JSON válido.
  static Map<String, dynamic>? leer(String texto) {
    final limpio = texto.replaceAll(_pensamiento, '').trim();
    for (var ini = limpio.indexOf('{');
        ini >= 0;
        ini = limpio.indexOf('{', ini + 1)) {
      final fin = _cierre(limpio, ini);
      if (fin < 0) return null;
      final objeto = _objeto(limpio.substring(ini, fin + 1));
      if (objeto == null) continue;
      if (objeto['tool'] is! String && objeto['final'] is! String) continue;
      return _conBloque(objeto, limpio.substring(fin + 1));
    }
    return null;
  }

  /// `{"tool":"write","file":"a.js"}` seguido de un bloque de código: así el
  /// modelo no tiene que escapar el fichero entero dentro de una cadena JSON.
  static Map<String, dynamic> _conBloque(Map<String, dynamic> a, String resto) {
    if (a['tool'] != 'write' || a['content'] is String) return a;
    final m = _bloque.firstMatch(resto);
    if (m == null) return a;
    return {...a, 'content': '${m[1]}\n'};
  }

  /// Índice de la llave que cierra la de [ini], sin contar las que van dentro
  /// de cadenas; -1 si la respuesta se cortó.
  static int _cierre(String s, int ini) {
    var nivel = 0;
    var cadena = false;
    for (var i = ini; i < s.length; i++) {
      final c = s[i];
      if (cadena) {
        if (c == r'\') {
          i++;
        } else if (c == '"') {
          cadena = false;
        }
      } else if (c == '"') {
        cadena = true;
      } else if (c == '{') {
        nivel++;
      } else if (c == '}' && --nivel == 0) {
        return i;
      }
    }
    return -1;
  }

  static Map<String, dynamic>? _objeto(String s) {
    for (final intento in [s, _escaparControles(s)]) {
      try {
        final v = jsonDecode(intento);
        return v is Map<String, dynamic> ? v : null;
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  /// Escapa los saltos de línea y tabuladores que el modelo dejó tal cual
  /// dentro de las cadenas.
  static String _escaparControles(String s) {
    final b = StringBuffer();
    var cadena = false;
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (cadena && c == r'\' && i + 1 < s.length) {
        b
          ..write(c)
          ..write(s[++i]);
        continue;
      }
      if (c == '"') cadena = !cadena;
      b.write(!cadena
          ? c
          : switch (c) { '\n' => r'\n', '\r' => r'\r', '\t' => r'\t', _ => c });
    }
    return b.toString();
  }
}
