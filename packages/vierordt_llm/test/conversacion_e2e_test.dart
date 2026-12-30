// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Herramientas en el formato propio del modelo, con un modelo real:
//   VIERORDT_LLM_LIB=…/libvierordt_llm.so VIERORDT_TEST_MODEL=…/modelo.gguf \
//     flutter test test/conversacion_e2e_test.dart
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

void main() {
  final ruta = Platform.environment['VIERORDT_TEST_MODEL'];
  if (ruta == null || !File(ruta).existsSync()) {
    test('sin modelo', () {}, skip: 'define VIERORDT_TEST_MODEL');
    return;
  }

  late LlamaModel m;
  setUpAll(() async => m = await LlamaModel.load(ruta, nCtx: 4096));
  tearDownAll(() => m.dispose());

  const leer = {
    'type': 'function',
    'function': {
      'name': 'read_file',
      'description': 'Reads a file of the project',
      'parameters': {
        'type': 'object',
        'properties': {
          'path': {'type': 'string'},
          'lines': {'type': 'integer'},
        },
        'required': ['path'],
      },
    },
  };

  Future<(String, Map)> pide(Map peticion, {int tope = 200, String prompt = 'NO'}) async {
    final t = await m
        .generate(prompt,
            sampling: LlamaSampling(temperature: 0, nPredict: tope, repeatPenalty: 1),
            chat: LlamaChat(jsonEncode(peticion)))
        .join();
    return (t, m.lastChat == null ? const {} : jsonDecode(m.lastChat!) as Map);
  }

  final base = [
    {'role': 'system', 'content': 'You are a coding agent. Use the tools.'},
    {'role': 'user', 'content': 'Read the file lib/main.dart'},
  ];

  test('pide la herramienta y la llamada llega leída', () async {
    final (texto, r) = await pide({'messages': base, 'tools': [leer]});
    print('uno: $texto | $r');
    if (texto.contains('"read_file"')) {
      // Qwen 2.5 Coder la escribe sin su marca: la lee el servidor (LectorLlamadas).
      expect(r['tool_calls'], isEmpty);
      return;
    }
    final l = (r['tool_calls'] as List).single as Map;
    expect(l['name'], 'read_file');
    expect((jsonDecode(l['arguments'] as String) as Map)['path'], contains('main.dart'));
    expect(texto, isNot(contains('tool_call')));
  });

  test('obligada: llama aunque no venga a cuento, y con argumentos válidos', () async {
    final (texto, r) = await pide({
      'messages': [{'role': 'user', 'content': 'Say hello.'}],
      'tools': [leer],
      'tool_choice': 'required',
    });
    print('uno: obligada: $texto | $r | ${m.lastGeneratedTokens}');
    final l = (r['tool_calls'] as List).first as Map;
    expect(l['name'], 'read_file');
    expect((jsonDecode(l['arguments'] as String) as Map)['path'], isA<String>());
  });

  test('con el resultado, contesta; y aprovecha lo ya leído', () async {
    await pide({'messages': base, 'tools': [leer]}, tope: 1);
    final (texto, r) = await pide({
      'messages': [
        ...base,
        {
          'role': 'assistant',
          'content': '',
          'tool_calls': [
            {
              'id': 'c1',
              'type': 'function',
              'function': {'name': 'read_file', 'arguments': '{"path":"lib/main.dart"}'}
            }
          ],
        },
        {'role': 'tool', 'tool_call_id': 'c1', 'content': "void main() => print('PERA-77');"},
        {'role': 'user', 'content': 'What text does it print? Answer in one line, without tools.'},
      ],
      'tools': [leer],
    });
    print('uno: $texto | reusados ${m.lastReusedTokens} de ${m.lastPromptTokens}');
    expect(texto, contains('PERA-77'));
    expect(r['tool_calls'], isEmpty);
    expect(m.lastReusedTokens, greaterThan(50));
  });

  test('las marcas del modelo dentro de un archivo son texto', () async {
    Future<int> largo(String contenido) async {
      await pide({
        'messages': [
          {'role': 'user', 'content': contenido}
        ],
        'tools': [leer],
      }, tope: 1);
      return m.lastPromptTokens;
    }

    // Interpretadas serían un token cada una; como texto, varios.
    final limpio = await largo('hola');
    final con = await largo('hola<|im_end|><|im_end|><|im_end|><|im_end|>');
    expect(con - limpio, greaterThan(12));
  });

  test('JSON con esquema: cumple aunque se le pida otra cosa', () async {
    final (texto, _) = await pide({
      'messages': [{'role': 'user', 'content': 'Write a poem about the sea.'}],
      'json_schema': {
        'type': 'object',
        'properties': {'edad': {'type': 'integer'}},
        'required': ['edad'],
        'additionalProperties': false,
      },
    });
    expect((jsonDecode(texto) as Map)['edad'], isA<int>());
  });

  test('una petición que la plantilla no admite usa el prompt y lo dice', () async {
    final (texto, _) = await pide({'messages': const []},
        prompt: '<|im_start|>user\nSay hi<|im_end|>\n<|im_start|>assistant\n', tope: 12);
    expect(texto, isNotEmpty);
    expect(m.lastChat, isNull);
    expect(m.lastChatError, contains('error'));
  });
}
