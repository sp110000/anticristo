// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Integración real del motor de escritorio con el pipeline de prompt de la app.
// Requiere VIERORDT_LLM_LIB y VIERORDT_TEST_MODEL (ver
// packages/vierordt_llm/test/llama_e2e_test.dart); sin ellas se omite.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/engine/llama_cpp_engine.dart';
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/llm_engine.dart';
import 'package:vierordt/services/prompt_builder.dart';

void main() {
  final model = Platform.environment['VIERORDT_TEST_MODEL'];
  final skip =
      (model == null || Platform.environment['VIERORDT_LLM_LIB'] == null)
          ? 'define VIERORDT_LLM_LIB y VIERORDT_TEST_MODEL'
          : null;

  test('opciones de la API sobre el muestreo por defecto (sin modelo)', () {
    final d = LlamaCppEngine.samplingFor(null);
    expect(d.temperature, 0.3);
    expect(d.nPredict, 1024);
    final o = LlamaCppEngine.samplingFor(const GenerationOptions(
        maxTokens: 9, temperature: 0, topP: 0.5, seed: 7));
    expect([o.nPredict, o.temperature, o.topP, o.seed], [9, 0.0, 0.5, 7]);
    // Lo no pedido conserva el valor de Anticristo.
    expect(
        [o.topK, o.minP, o.repeatPenalty], [d.topK, d.minP, d.repeatPenalty]);
  });

  test('pipeline completo: plantilla del GGUF + memoria + motor llama.cpp',
      () async {
    final engine = LlamaCppEngine();
    final id = await engine.loadContext(model!,
        nCtx: 2048, nThreads: 0, useMlock: false);
    expect(id, isNotNull);

    final template =
        resolveTemplate(jinja: await engine.readChatTemplate(model), name: '');
    expect(template, ChatTemplate.chatml); // detectado del GGUF, no del nombre

    final prompt = const PromptBuilder().build(
      systemPrompt: LLMEngine.systemPrompt,
      history: const [
        ChatTurn('user', 'Me llamo Lucía y vivo en Bogotá.'),
        ChatTurn('assistant', 'Encantado, Lucía.'),
      ],
      userMessage: '¿En qué ciudad vivo? Responde solo con la ciudad.',
      template: template,
    );

    final tokens = <String>[];
    final text = await engine.complete(id!, prompt, onToken: tokens.add);
    // ignore: avoid_print
    print('respuesta="$text"');
    expect(tokens, isNotEmpty);
    expect(text!.toLowerCase(), contains('bogot')); // memoria conversacional
    for (final s in allStopSequences) {
      expect(text, isNot(contains(s)));
    }
    await engine.releaseContext(id);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));
}
