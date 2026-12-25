// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/prompt_builder.dart';

const _turns = [
  TemplateTurn('system', 'SYS'),
  TemplateTurn('user', 'hola'),
  TemplateTurn('assistant', 'buenas'),
  TemplateTurn('user', 'adiós'),
];

/// GGUF v3 mínimo: un entero, un array de cadenas (como el vocabulario) y,
/// opcionalmente, `tokenizer.chat_template`.
Uint8List _gguf({String? template}) {
  final b = BytesBuilder();
  void u32(int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void u64(int v) =>
      b.add((ByteData(8)..setUint64(0, v, Endian.little)).buffer.asUint8List());
  void str(String s) {
    final e = utf8.encode(s);
    u64(e.length);
    b.add(e);
  }

  u32(0x46554747);
  u32(3);
  u64(0); // tensores
  u64(template == null ? 2 : 3);
  str('general.context_length');
  u32(4);
  u32(4096);
  str('tokenizer.ggml.tokens');
  u32(9);
  u32(8);
  u64(3);
  for (final t in ['a', 'b', '<|im_end|>']) {
    str(t);
  }
  if (template != null) {
    str('tokenizer.chat_template');
    u32(8);
    str(template);
  }
  return b.toBytes();
}

void main() {
  group('formatChat', () {
    test('chatml', () {
      expect(
          formatChat(ChatTemplate.chatml, _turns),
          '<|im_start|>system\nSYS<|im_end|>\n<|im_start|>user\nhola<|im_end|>\n'
          '<|im_start|>assistant\nbuenas<|im_end|>\n'
          '<|im_start|>user\nadiós<|im_end|>\n<|im_start|>assistant\n');
    });

    test('llama3 (sin BOS: lo añade llama.cpp)', () {
      final p = formatChat(ChatTemplate.llama3, _turns);
      expect(
          p,
          startsWith(
              '<|start_header_id|>system<|end_header_id|>\n\nSYS<|eot_id|>'));
      expect(p, endsWith('<|start_header_id|>assistant<|end_header_id|>\n\n'));
      expect(p, isNot(contains('<|begin_of_text|>')));
    });

    test('gemma: sistema dentro del primer turno de usuario, rol model', () {
      expect(
          formatChat(ChatTemplate.gemma, _turns),
          '<start_of_turn>user\nSYS\n\nhola<end_of_turn>\n'
          '<start_of_turn>model\nbuenas<end_of_turn>\n'
          '<start_of_turn>user\nadiós<end_of_turn>\n<start_of_turn>model\n');
    });

    test('phi3', () {
      final p = formatChat(ChatTemplate.phi3, _turns);
      expect(p, startsWith('<|system|>\nSYS<|end|>\n<|user|>\nhola<|end|>\n'));
      expect(p, endsWith('<|assistant|>\n'));
    });

    test('mistral', () {
      expect(formatChat(ChatTemplate.mistral, _turns),
          '[INST] SYS\n\nhola [/INST] buenas</s>[INST] adiós [/INST]');
    });

    test('los fines de turno de cada familia están en la unión de stops', () {
      for (final s in [
        '<|im_end|>',
        '<|eot_id|>',
        '<end_of_turn>',
        '<|end|>',
        '</s>'
      ]) {
        expect(allStopSequences, contains(s));
      }
    });
  });

  group('detección', () {
    test('desde la plantilla Jinja del GGUF', () {
      expect(
          detectFromJinja("{{ '<|im_start|>' + role }}"), ChatTemplate.chatml);
      expect(detectFromJinja('<|start_header_id|>'), ChatTemplate.llama3);
      expect(detectFromJinja('<start_of_turn>'), ChatTemplate.gemma);
      expect(detectFromJinja('<|assistant|> … <|end|>'), ChatTemplate.phi3);
      expect(detectFromJinja('[INST] … [/INST]'), ChatTemplate.mistral);
      expect(detectFromJinja('desconocida'), isNull);
    });

    test('desde el nombre del fichero', () {
      expect(detectFromName('Meta-Llama-3.1-8B-Instruct-Q4_K_M.gguf'),
          ChatTemplate.llama3);
      expect(detectFromName('gemma-2-2b-it.gguf'), ChatTemplate.gemma);
      expect(detectFromName('Phi-3.5-mini'), ChatTemplate.phi3);
      expect(detectFromName('mixtral-8x7b'), ChatTemplate.mistral);
      expect(detectFromName('qwen2.5-1.5b'), ChatTemplate.chatml);
      expect(detectFromName('general.gguf'), isNull);
    });

    test('la plantilla del GGUF manda sobre el nombre; ChatML por defecto', () {
      expect(resolveTemplate(jinja: '<start_of_turn>', name: 'qwen'),
          ChatTemplate.gemma);
      expect(resolveTemplate(name: 'general.gguf'), ChatTemplate.chatml);
    });
  });

  group('readGgufChatTemplate', () {
    test('lee la plantilla saltando arrays del vocabulario', () {
      expect(readGgufChatTemplate(_gguf(template: '<|start_header_id|>x')),
          '<|start_header_id|>x');
    });

    test('null si el GGUF no trae plantilla', () {
      expect(readGgufChatTemplate(_gguf()), isNull);
    });

    test('null si la cabecera está truncada o no es GGUF', () {
      final full = _gguf(template: 'T');
      expect(
          readGgufChatTemplate(Uint8List.sublistView(full, 0, full.length - 3)),
          isNull);
      expect(
          readGgufChatTemplate(Uint8List.fromList(utf8.encode('no es gguf'))),
          isNull);
    });
  });

  test('PromptBuilder usa la plantilla indicada', () {
    final p = const PromptBuilder().build(
        systemPrompt: 'S',
        history: const [],
        userMessage: 'q',
        template: ChatTemplate.gemma);
    expect(
        p, '<start_of_turn>user\nS\n\nq<end_of_turn>\n<start_of_turn>model\n');
  });

  test('DeepSeek V4: igual que su plantilla oficial sin razonamiento', () {
    // Salida de la Jinja del GGUF de V4.1 Flash 1214 con enable_thinking=false.
    expect(
        formatChat(ChatTemplate.deepseek4, const [
          TemplateTurn('system', 'Eres X.'),
          TemplateTurn('user', 'Hola'),
          TemplateTurn('assistant', 'Buenas'),
          TemplateTurn('user', '¿2+2?'),
        ]),
        '<｜begin▁of▁sentence｜><｜System｜>Eres X.<｜User｜>Hola<｜Assistant｜></think>Buenas'
        '<｜end▁of▁sentence｜><｜User｜>¿2+2?<｜Assistant｜></think>');
    expect(detectFromJinja('<｜System｜><｜User｜><｜Assistant｜>'), ChatTemplate.deepseek4);
    expect(resolveTemplate(name: 'DeepSeek-V4.1-Flash-1214'), ChatTemplate.deepseek4);
  });
}
