// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/plantilla_jinja.dart
//
// Plantillas de chat de familias que no conocemos: se interpreta la Jinja que
// trae el propio GGUF. Solo para esos modelos; las familias de `ChatTemplate`
// siguen con su formato probado. Jinja no puede leer archivos ni ejecutar nada:
// recibe los turnos y devuelve texto.

import 'dart:typed_data';

import 'chat_template.dart' show LectorGguf, TemplateTurn;
import 'mini_jinja.dart';

class PlantillaJinja {
  final String fuente, bos, eos;
  final MiniJinja _t;
  PlantillaJinja._(this.fuente, this.bos, this.eos, this._t);

  /// La del modelo cargado. `formatChat` la usa con `ChatTemplate.propia`.
  static PlantillaJinja? activa;

  static const _prueba = [
    TemplateTurn('system', 'SISTEMA-1'),
    TemplateTurn('user', 'PREGUNTA-1'),
    TemplateTurn('assistant', 'RESPUESTA-1'),
    TemplateTurn('user', 'PREGUNTA-2'),
  ];

  /// Compila [fuente] y comprueba que coloca todos los turnos. `null` si no se
  /// puede usar.
  static PlantillaJinja? compilar(String? fuente,
      {String bos = '', String eos = ''}) {
    if (fuente == null || fuente.trim().isEmpty) return null;
    try {
      final p = PlantillaJinja._(fuente, bos, eos, MiniJinja(fuente));
      final r = p.formatear(_prueba);
      var pos = -1;
      for (final t in _prueba.skip(1)) {
        final i = r.indexOf(t.content, pos + 1);
        if (i < 0) return null;
        pos = i;
      }
      return r.contains('SISTEMA-1') ? p : null;
    } catch (_) {
      return null;
    }
  }

  /// Turnos con el del asistente abierto. Sin BOS: lo pone llama.cpp.
  String formatear(List<TemplateTurn> turnos) {
    String r;
    try {
      r = _render(turnos);
      if (turnos.first.role == 'system' && !r.contains(turnos.first.content.trim())) {
        r = _render(_sinSistema(turnos));
      }
    } catch (_) {
      // Plantillas que rechazan el rol de sistema.
      r = _render(_sinSistema(turnos));
    }
    if (bos.isNotEmpty && r.startsWith(bos)) r = r.substring(bos.length);
    return _cerrarPensamiento(r);
  }

  /// Pide responder sin razonar; si la plantilla rechaza la combinación, solo
  /// con lo imprescindible.
  String _render(List<TemplateTurn> turnos) {
    final base = <String, Object?>{
      'messages': [
        for (final t in turnos)
          <String, Object?>{'role': t.role, 'content': t.content}
      ],
      'bos_token': bos,
      'eos_token': eos,
      'add_generation_prompt': true,
      'tools': null,
      'documents': null,
    };
    try {
      return _t.render({
        ...base,
        'enable_thinking': false,
        'thinking': false,
        'reasoning_effort': 'low',
      });
    } on JinjaError {
      return _t.render(base);
    }
  }

  static List<TemplateTurn> _sinSistema(List<TemplateTurn> t) {
    if (t.first.role != 'system' || t.length < 2) return t;
    return [
      TemplateTurn(t[1].role, '${t.first.content}\n\n${t[1].content}'),
      ...t.skip(2),
    ];
  }

  /// Si la plantilla deja abierto el razonamiento, se cierra: en CPU un modelo
  /// que piensa en voz alta puede gastar toda la respuesta antes de contestar.
  static String _cerrarPensamiento(String r) {
    final cola = r.trimRight();
    return cola.endsWith('<think>') ? '$cola\n\n</think>\n\n' : r;
  }

  /// Texto de los tokens de inicio y fin que declara la cabecera del GGUF.
  static ({String bos, String eos}) tokens(Uint8List cabecera) {
    var bos = '', eos = '';
    try {
      final r = LectorGguf(cabecera)..saltar(16);
      final n = r.u64();
      int? idBos, idEos, lista;
      for (var i = 0; i < n; i++) {
        final clave = r.str();
        final tipo = r.u32();
        if (clave == 'tokenizer.ggml.tokens' && tipo == 9) lista = r.posicion;
        final v = r.valor(tipo);
        if (clave == 'tokenizer.ggml.bos_token_id') idBos = v as int?;
        if (clave == 'tokenizer.ggml.eos_token_id') idEos = v as int?;
      }
      if (lista != null) {
        final t = LectorGguf(cabecera)..saltar(lista);
        if (t.u32() == 8) {
          final total = t.u64();
          for (var i = 0; i < total; i++) {
            final s = t.str();
            if (i == idBos) bos = s;
            if (i == idEos) eos = s;
          }
        }
      }
    } on RangeError {
      // Cabecera cortada: la plantilla se prueba con lo que haya.
    }
    return (bos: bos, eos: eos);
  }
}
