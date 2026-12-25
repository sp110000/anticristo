// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/chat_template.dart
//
// Plantillas de chat por familia de modelo, detección automática y lectura de
// la plantilla incrustada en la cabecera de un GGUF. Lógica pura (sin Flutter
// ni E/S), probada en `test/chat_template_test.dart`.
//
// Por qué: cada familia de modelos espera su propio formato de turnos. Con el
// formato equivocado el modelo no distingue dónde termina su turno y divaga o
// simula al usuario. Antes Vierordt asumía ChatML (Qwen) para todo.

import 'dart:convert';
import 'dart:typed_data';

import 'plantilla_jinja.dart';

/// Familias de plantilla soportadas.
enum ChatTemplate {
  /// Qwen, Phi-4, SmolLM, Hermes, Yi y muchos *fine-tunes*.
  chatml,

  /// ChatML con razonamiento opcional (Qwen3, Qwen3.5…): el turno del
  /// asistente se abre con el bloque `<think>` ya cerrado, que es como su
  /// plantilla desactiva el razonamiento (`enable_thinking=false`).
  qwen3,
  qwen4,
  deepseek,

  /// DeepSeek V4 / V4.1: rol de sistema propio, razonamiento cerrado con
  /// `</think>` y BOS escrito (su GGUF declara `add_bos_token = false`).
  deepseek4,
  zephyr,
  falcon,
  plain,

  /// Llama 3 / 3.1 / 3.2 / 3.3.
  llama3,

  /// Gemma 1/2/3 (sin rol de sistema: se antepone al primer turno de usuario).
  gemma,

  /// Gemma 4: `<|turn>rol … <turn|>`, ahora con rol de sistema propio.
  gemma4,

  /// Phi-3 / Phi-3.5.
  phi3,

  /// Mistral / Mixtral (`[INST]`); sin rol de sistema propio.
  mistral,

  /// Familia desconocida: se interpreta la Jinja del GGUF ([PlantillaJinja]).
  propia,
}

/// Unión de los fines de turno de todas las plantillas. Los motores la usan
/// como `stop`: una secuencia que el modelo cargado no emite no tiene coste, y
/// así no hay que reconfigurar el motor al cambiar de modelo.
const List<String> allStopSequences = [
  '<｜end▁of▁sentence｜>',
  '<｜User｜>',
  '<|im_end|>',
  '<|im_start|>',
  '<|endoftext|>',
  '<|eot_id|>',
  '<|end_of_text|>',
  '<end_of_turn>',
  '<turn|>',
  '<|turn>',
  '<|end|>',
  '<|user|>',
  '</s>',
  '[INST]',
];

/// Un turno ya resuelto (rol `system` | `user` | `assistant`).
class TemplateTurn {
  final String role;
  final String content;
  const TemplateTurn(this.role, this.content);
}

/// Formatea [turns] (el primero puede ser `system`) y deja abierto el turno
/// del asistente. No añade BOS (`<s>`, `<|begin_of_text|>`): llama.cpp lo
/// inserta al tokenizar según los metadatos del modelo, y duplicarlo degrada
/// la respuesta.
String formatChat(ChatTemplate t, List<TemplateTurn> turns) {
  final b = StringBuffer();
  switch (t) {
    case ChatTemplate.propia:
      final p = PlantillaJinja.activa;
      if (p == null || turns.isEmpty) return formatChat(ChatTemplate.chatml, turns);
      return p.formatear(turns);
    case ChatTemplate.deepseek:
      for (final x in turns) {
        if (x.role == 'system') {
          b.write(x.content);
        } else if (x.role == 'user') {
          b.write('<｜User｜>${x.content}');
        } else {
          b.write('<｜Assistant｜>${x.content}<｜end▁of▁sentence｜>');
        }
      }
      b.write('<｜Assistant｜>');
    case ChatTemplate.deepseek4:
      b.write('<｜begin▁of▁sentence｜>');
      for (final x in turns) {
        b.write(switch (x.role) {
          'system' => '<｜System｜>${x.content}',
          'user' => '<｜User｜>${x.content}',
          _ => '<｜Assistant｜></think>${x.content}<｜end▁of▁sentence｜>',
        });
      }
      b.write('<｜Assistant｜></think>');
    case ChatTemplate.zephyr:
      for (final x in turns) {
        b.write('<|${x.role}|>\n${x.content}</s>\n');
      }
      b.write('<|assistant|>\n');
    case ChatTemplate.falcon:
      for (final x in _foldSystem(turns)) {
        b.write('${x.role == "user" ? "User" : "Assistant"}: ${x.content}\n\n');
      }
      b.write('Assistant:');
    case ChatTemplate.plain:
      b.write(turns.map((t) => t.content).join('\n\n'));
    case ChatTemplate.qwen4:
      // Text-only encoder with reasoning_effort=off. No padding after the block.
      b.write('<|im_start|>system\nReasoning effort is set to off.<|im_end|>\n');
      for (final x in turns) {
        b.write('<|im_start|>${x.role}\n');
        if (x.role == 'assistant') b.write('<think></think>');
        b.write('${x.content}<|im_end|>\n');
      }
      b.write('<|im_start|>assistant\n<think></think>');
    case ChatTemplate.chatml:
    case ChatTemplate.qwen3:
      for (final x in turns) {
        b.write('<|im_start|>${x.role}\n${x.content}<|im_end|>\n');
      }
      b.write('<|im_start|>assistant\n');
      if (t == ChatTemplate.qwen3) b.write('<think>\n\n</think>\n\n');
    case ChatTemplate.gemma4:
      for (final x in turns) {
        final role = x.role == 'assistant' ? 'model' : x.role;
        b.write('<|turn>$role\n${x.content.trim()}<turn|>\n');
      }
      b.write('<|turn>model\n');
    case ChatTemplate.llama3:
      for (final x in turns) {
        b.write('<|start_header_id|>${x.role}<|end_header_id|>\n\n'
            '${x.content}<|eot_id|>');
      }
      b.write('<|start_header_id|>assistant<|end_header_id|>\n\n');
    case ChatTemplate.phi3:
      for (final x in turns) {
        b.write('<|${x.role}|>\n${x.content}<|end|>\n');
      }
      b.write('<|assistant|>\n');
    case ChatTemplate.gemma:
      for (final x in _foldSystem(turns)) {
        final role = x.role == 'assistant' ? 'model' : 'user';
        b.write('<start_of_turn>$role\n${x.content}<end_of_turn>\n');
      }
      b.write('<start_of_turn>model\n');
    case ChatTemplate.mistral:
      for (final x in _foldSystem(turns)) {
        if (x.role == 'assistant') {
          b.write(' ${x.content}</s>');
        } else {
          b.write('[INST] ${x.content} [/INST]');
        }
      }
  }
  return b.toString();
}

/// Para plantillas sin rol de sistema: lo antepone al primer turno de usuario.
List<TemplateTurn> _foldSystem(List<TemplateTurn> turns) {
  if (turns.isEmpty || turns.first.role != 'system') return turns;
  final sys = turns.first.content;
  final rest = turns.sublist(1);
  final i = rest.indexWhere((x) => x.role == 'user');
  if (i < 0) return [TemplateTurn('user', sys), ...rest];
  return [
    ...rest.sublist(0, i),
    TemplateTurn('user', '$sys\n\n${rest[i].content}'),
    ...rest.sublist(i + 1),
  ];
}

/// Deduce la familia desde la plantilla Jinja incrustada en el GGUF
/// (`tokenizer.chat_template`). `null` si no se reconoce.
ChatTemplate? detectFromJinja(String? jinja) {
  if (jinja == null || jinja.isEmpty) return null;
  if (jinja.contains('<|start_header_id|>')) return ChatTemplate.llama3;
  if (jinja.contains('<start_of_turn>')) return ChatTemplate.gemma;
  if (jinja.contains('<|turn>')) return ChatTemplate.gemma4;
  if (jinja.contains('<|im_start|>')) {
    return jinja.contains('enable_thinking')
        ? ChatTemplate.qwen3
        : ChatTemplate.chatml;
  }
  if (jinja.contains('<|assistant|>') && jinja.contains('<|end|>')) {
    return ChatTemplate.phi3;
  }
  if (jinja.contains('<｜User｜>') && jinja.contains('<｜Assistant｜>')) {
    return jinja.contains('<｜System｜>')
        ? ChatTemplate.deepseek4
        : ChatTemplate.deepseek;
  }
  if (jinja.contains('<|assistant|>') && jinja.contains('<|user|>')) {
    return ChatTemplate.zephyr;
  }
  if (jinja.contains('[INST]')) return ChatTemplate.mistral;
  return null;
}

/// Deduce la familia desde el nombre del modelo o del fichero. `null` si no
/// se reconoce.
ChatTemplate? detectFromName(String? name) {
  if (name == null) return null;
  final n = name.toLowerCase().replaceAll(RegExp(r'[\s_.]'), '-');
  if (RegExp(r'llama-?3').hasMatch(n)) return ChatTemplate.llama3;
  if (n.contains('zephyr')) return ChatTemplate.zephyr;
  // Los DeepSeek V4 pequeños son Qwen destilados: hablan el formato de Qwen.
  final v4 = RegExp(r'deepseek-?v4').hasMatch(n);
  if (v4 && !n.contains('qwen')) return ChatTemplate.deepseek4;
  if (n.contains('deepseek-r1') && !n.contains('distill')) return ChatTemplate.deepseek;
  if (RegExp(r'gemma-?4').hasMatch(n)) return ChatTemplate.gemma4;
  if (n.contains('gemma')) return ChatTemplate.gemma;
  if (RegExp(r'phi-?3').hasMatch(n)) return ChatTemplate.phi3;
  if (n.contains('mistral') || n.contains('mixtral')) {
    return ChatTemplate.mistral;
  }
  if (RegExp(r'qwen-?4(?:exp|[^0-9]|$)').hasMatch(n)) return ChatTemplate.qwen4;
  // Ornith 1.5 usa la arquitectura y la plantilla de Qwen3.5.
  if (v4 ||
      n.contains('ornith') ||
      RegExp(r'qwen-?3').hasMatch(n) && !n.contains('coder')) {
    return ChatTemplate.qwen3;
  }
  if (n.contains('qwen') ||
      RegExp(r'phi-?4').hasMatch(n) ||
      n.contains('smollm') ||
      n.contains('hermes')) {
    return ChatTemplate.chatml;
  }
  return null;
}

/// Resolución completa: plantilla del GGUF → nombre → ChatML por defecto.
ChatTemplate resolveTemplate({String? jinja, String? name}) =>
    detectFromName(name) == ChatTemplate.qwen4 &&
            (jinja == null || jinja.contains('<|im_start|>'))
        ? ChatTemplate.qwen4
        : detectFromJinja(jinja) ??
            detectFromName(name) ??
            (PlantillaJinja.compilar(jinja) != null
                ? ChatTemplate.propia
                : ChatTemplate.chatml);

/// Lee `tokenizer.chat_template` de los **primeros bytes** de un GGUF (v2/v3).
///
/// Recorre los metadatos clave-valor saltando los arrays (vocabulario,
/// *merges*). Devuelve `null` si los bytes no son un GGUF, si la clave no
/// existe o si [header] se corta antes de llegar a ella (basta con leer los
/// primeros ~32 MB del fichero).
String? readGgufChatTemplate(Uint8List header) {
  final r = LectorGguf(header);
  try {
    if (r.u32() != 0x46554747) return null; // 'GGUF' little-endian
    final version = r.u32();
    if (version < 2) return null;
    r.u64(); // tensor_count
    final kvCount = r.u64();
    for (var i = 0; i < kvCount; i++) {
      final key = r.str();
      final type = r.u32();
      if (key == 'tokenizer.chat_template' && type == 8) return r.str();
      r.skipValue(type);
    }
  } on RangeError {
    return null; // cabecera truncada
  }
  return null;
}

/// Lector secuencial de la cabecera de un GGUF. Lanza [RangeError] si se corta.
class LectorGguf {
  final ByteData _d;
  int _o = 0;
  LectorGguf(Uint8List b) : _d = ByteData.sublistView(b);

  int u32() {
    final v = _d.getUint32(_o, Endian.little);
    _o += 4;
    return v;
  }

  int u64() {
    final lo = _d.getUint32(_o, Endian.little);
    final hi = _d.getUint32(_o + 4, Endian.little);
    _o += 8;
    return hi * 0x100000000 + lo;
  }

  String str() {
    final n = u64();
    if (_o + n > _d.lengthInBytes) throw RangeError('cabecera truncada');
    final s = utf8.decode(Uint8List.sublistView(_d, _o, _o + n),
        allowMalformed: true);
    _o += n;
    return s;
  }

  static const _fixed = {
    0: 1,
    1: 1,
    2: 2,
    3: 2,
    4: 4,
    5: 4,
    6: 4,
    7: 1,
    10: 8,
    11: 8,
    12: 8
  };

  void saltar(int n) => _o += n;
  int get posicion => _o;

  /// Valor de tipo [type]. De las listas largas (vocabulario) solo se avanza:
  /// devuelve `null`.
  Object? valor(int type) {
    final ini = _o;
    if (type == 8) return str();
    if (type == 9) {
      final item = u32();
      final n = u64();
      if (_fixed.containsKey(item) && n <= 512) {
        return [for (var i = 0; i < n; i++) valor(item)];
      }
      _o = ini;
      skipValue(type);
      return null;
    }
    skipValue(type);
    return switch (type) {
      0 => _d.getUint8(ini),
      1 => _d.getInt8(ini),
      2 => _d.getUint16(ini, Endian.little),
      3 => _d.getInt16(ini, Endian.little),
      4 => _d.getUint32(ini, Endian.little),
      5 => _d.getInt32(ini, Endian.little),
      6 => _d.getFloat32(ini, Endian.little),
      7 => _d.getUint8(ini) != 0,
      12 => _d.getFloat64(ini, Endian.little),
      _ => _d.getUint32(ini, Endian.little) +
          _d.getUint32(ini + 4, Endian.little) * 0x100000000,
    };
  }

  void skipValue(int type) {
    final size = _fixed[type];
    if (size != null) {
      _o += size;
    } else if (type == 8) {
      // No `_o += u64()`: Dart leería `_o` ANTES de que u64() lo avance.
      final n = u64();
      _o += n;
    } else if (type == 9) {
      final itemType = u32();
      final count = u64();
      final itemSize = _fixed[itemType];
      if (itemSize != null) {
        _o += itemSize * count;
      } else {
        for (var i = 0; i < count; i++) {
          skipValue(itemType);
        }
      }
    } else {
      throw RangeError('tipo GGUF desconocido: $type');
    }
    if (_o > _d.lengthInBytes) throw RangeError('cabecera truncada');
  }
}
