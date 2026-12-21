// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/llm_engine.dart
//
// Ensamblado del prompt y puesta en marcha de la generación. 100% offline: el
// modelo GGUF se ejecuta en el dispositivo (fllama en nativo, wllama en web).

import 'dart:async';
import 'package:logging/logging.dart';
import '../models/knowledge_chunk.dart';
import '../models/source_citation.dart';
import 'memoria/memoria.dart';
import 'tools/herramientas.dart';
import 'generation_trace.dart';
import 'model_manager.dart';
import 'prompt_builder.dart';

/// Motor de inferencia lógico.
///
/// Construye el prompt (sistema + contexto documental + pregunta) y delega la
/// generación en el [ModelManager], que resuelve el motor y el contexto.
///
/// FUTURO (fase 2, `docs/17-plan-dropgguf.md` §5.4): esta clase es `static`, lo
/// que impide inyectarla y probarla. Se dividirá en `ModelRouter` (qué modelo
/// atiende la petición) y `PromptBuilder` (cómo se formatea), ambos como
/// instancias.
class LLMEngine {
  static final _log = Logger('LLMEngine');

  /// Prompt de sistema: **identidad de Vierordt**, IA general local.
  ///
  /// Vierordt ejecuta el modelo GGUF que aporta el usuario, así que el prompt no
  /// asume un dominio (antes era un asistente médico clínico, lo que desviaba
  /// cualquier consulta ajena). Fija el nombre y el carácter del asistente, y
  /// dos reglas que aplican a todo modelo: honestidad sobre lo que no sabe y uso
  /// del contexto documental cuando existe.
  static const String systemPrompt =
      'Eres Anticristo, una inteligencia artificial de propósito general que se '
      'ejecuta de forma local y privada en el dispositivo de la persona, sin '
      'conexión a internet. Si te preguntan quién eres, preséntate como '
      'Anticristo.\n\n'
      '- Responde en el mismo idioma en el que te escriba la persona.\n'
      '- Ten en cuenta los mensajes anteriores de la conversación.\n'
      '- Si se te proporciona un CONTEXTO de documentos, básate en él y cítalo '
      'cuando sea pertinente.\n'
      '- Si el contexto no contiene la respuesta, dilo explícitamente y '
      'responde con tu conocimiento general, indicando que lo haces.\n'
      '- Si el contexto no guarda relación con la pregunta, ignóralo.\n'
      '- No inventes datos, cifras, citas ni fuentes. Si no tienes certeza, '
      'dilo claramente. No tienes acceso a internet ni a información en tiempo '
      'real.\n'
      '- Sé conciso; usa listas o pasos numerados cuando aporten claridad y '
      'negritas (**texto**) para lo esencial.';

  /// Punto de entrada para obtener una respuesta de la IA.
  ///
  /// Combina el historial, la pregunta actual y los fragmentos RAG.
  static Future<Stream<String>> chat({
    required List<Map<String, String>> history,
    required String userMessage,
    required List<KnowledgeChunk> ragContext,
    GenerationTrace? trace,
  }) async {
    final gtrace = trace ?? GenerationTrace.disabled();
    final fullMessage = _buildFullMessage(userMessage, ragContext);
    final manager = ModelManager.instance;

    // Un único modelo activo. La selección entre varios modelos registrados es
    // trabajo del `ModelRouter` (fase 2, `docs/17-plan-dropgguf.md` §5.4): antes
    // aquí se elegía por intención clínica (diagnóstico / tratamiento /
    // protocolo), una taxonomía que Vierordt no tiene.
    const effectiveId = ModelId.general;

    _log.info('[PIPE] LLM modelo=${effectiveId.name} '
        'ragContext=${ragContext.length} chunk(s)');

    try {
      // getContext se encarga del lazy-loading. Se traza aparte porque una
      // carga en frío (mmap de ~1 GB) puede dominar el tiempo percibido y no
      // debe confundirse con un prefill lento.
      final estadoPrevio = manager.getState(effectiveId);
      gtrace.phase('modelo.contexto.inicio',
          data: {'modelo': effectiveId.name, 'estado': estadoPrevio.name});
      final contextId = await manager.getContext(effectiveId);
      gtrace.phase('modelo.contexto.listo',
          data: {'cargaEnFrio': estadoPrevio != ModelState.ready});

      // Marcar como usado para el auto-unload
      manager.markUsed(effectiveId);

      // Plantilla de chat **de la familia del modelo cargado** (ChatML, Llama 3,
      // Gemma, Phi-3, Mistral), detectada al cargarlo: con la plantilla
      // incorrecta el modelo no distingue los límites de turno y divaga.
      // Memoria conversacional (T5): el historial reciente entra como turnos
      // previos, recortado por presupuesto en [PromptBuilder].
      // Historial a la medida del contexto real del modelo cargado.
      final builder = PromptBuilder(
          historyBudgetChars:
              PromptBuilder.budgetForContext(manager.contextSize));
      final prompt = builder.build(
        // Instrucciones + lo que el usuario pidió recordar (memoria local).
        systemPrompt: systemPrompt + Memoria.instance.bloque(),
        history: [
          for (final m in history)
            ChatTurn(m['role'] ?? 'user', m['content'] ?? ''),
        ],
        userMessage: fullMessage,
        currentUserMessage: userMessage,
        template: manager.activeTemplate,
      );

      _log.info('[PIPE] LLM: motor NATIVO ${effectiveId.name}, '
          'promptLen=${prompt.length}, contextoIncluido=${ragContext.isNotEmpty}');

      // El coste del prefill lo fija el TAMAÑO DEL PROMPT, así que se registra
      // en la traza junto con una estimación de tokens: es el número con el que
      // se interpreta después el tiempo hasta el primer token.
      gtrace.phase('prompt', data: {
        'chars': prompt.length,
        'estTokens': estimarTokens(prompt),
        'ragChunks': ragContext.length,
        'historyTurns': history.length,
        'plantilla': manager.activeTemplate.name,
      });

      return manager.generateStream(
          contextId: contextId, prompt: prompt, trace: gtrace);
    } catch (e, stackTrace) {
      _log.severe(
          'Error al obtener contexto para ${effectiveId.name}.', e, stackTrace);
      gtrace.phase('motor.sin-modelo', data: {'error': e.runtimeType});
    }

    // Sin modelo cargado no hay nada que generar. Antes había aquí un "motor
    // heurístico" que devolvía protocolos clínicos escritos a mano (malaria,
    // sepsis, dengue…) simulando ser una respuesta de IA. Para un cliente GGUF
    // genérico eso es peor que no responder: inventa contenido que el modelo del
    // usuario nunca produjo. Ahora se explica qué falta y cómo resolverlo.
    _log.info('[PIPE] LLM: sin modelo cargado');
    return _noModelStream(ragContext);
  }

  /// Presupuesto máximo de caracteres del CONTEXTO RAG inyectado en el prompt.
  ///
  /// Acota el tiempo de **prefill** (evaluación del prompt) en gama baja. En un
  /// Samsung A24 (4 GB, inferencia CPU-only) un contexto de ~3 chunks de 1024
  /// chars hacía que el prefill de un prompt de ~1400 tokens superase el
  /// watchdog de inactividad de 120 s **antes** de emitir el primer token →
  /// `TimeoutException` "sin producir tokens". ~2000 chars ≈ 500 tokens deja
  /// margen holgado para el *system prompt* (~430 tokens) + la respuesta dentro
  /// de `nCtx=2048` y mantiene el prefill manejable sin GPU (prompt total
  /// ≈ 1050 tokens en vez de ~1400).
  ///
  /// FUTURO (docs/10): escalar este presupuesto por **gama de dispositivo**
  /// (más contexto en PC con modelos de frontera; menos en gama baja).
  static const int _maxContextChars = 2000;

  /// Construye el mensaje completo para el LLM, incluyendo el contexto RAG.
  ///
  /// El contexto se **acota** a [_maxContextChars] respetando el orden de
  /// relevancia (RRF): se incluyen los chunks mejor rankeados hasta agotar el
  /// presupuesto y, si un chunk cruza el límite, se trunca. Así el *prefill* no
  /// crece sin control con documentos densos (p. ej. Harrison) en gama baja.
  static String _buildFullMessage(
      String userMessage, List<KnowledgeChunk> ragContext) {
    // Herramientas deterministas (cálculos, unidades, fecha): resultados
    // exactos que el modelo solo tiene que usar.
    final herramientas =
        Herramientas.bloque(Herramientas.ejecutar(userMessage));
    if (ragContext.isEmpty) {
      return herramientas.isEmpty
          ? userMessage
          : '$herramientas\nPregunta: $userMessage';
    }

    final buffer = StringBuffer();
    if (herramientas.isNotEmpty) buffer.writeln(herramientas);
    buffer.writeln('CONTEXTO DE TUS DOCUMENTOS:');
    var usedChars = 0;
    var includedChunks = 0;
    for (int i = 0; i < ragContext.length; i++) {
      if (usedChars >= _maxContextChars) break; // presupuesto agotado
      var content = ragContext[i].content;
      final remaining = _maxContextChars - usedChars;
      if (content.length > remaining) {
        content = '${content.substring(0, remaining)}…'; // trunca el que cruza
      }
      final donde = SourceCitation.ubicacionDe(ragContext[i].metadata);
      buffer.writeln('Fragmento ${includedChunks + 1} '
          '(${ragContext[i].documentName}${donde == null ? '' : ', $donde'}): '
          '$content');
      usedChars += content.length;
      includedChunks++;
    }
    if (includedChunks < ragContext.length) {
      _log.info('[PIPE] Contexto RAG acotado: $includedChunks/'
          '${ragContext.length} chunks ($usedChars/$_maxContextChars chars) '
          'para limitar el prefill.');
    }
    buffer.writeln('FIN DEL CONTEXTO.');
    // Con código en el contexto: convención para proponer cambios aplicables
    // (el botón «Ver y aplicar» de los bloques la detecta).
    if (ragContext.any((c) => c.metadata?['tipo'] == 'codigo')) {
      buffer.writeln(
          'Si propones cambios en un archivo del contexto, escribe el archivo '
          'COMPLETO en un bloque de código cuya primera línea sea un '
          'comentario con su ruta, por ejemplo: // archivo: lib/main.dart');
    }
    buffer.writeln();
    buffer.writeln(
        'Usa el contexto anterior solo si es pertinente para la pregunta. '
        'Responde directamente, sin repetir la pregunta ni comentar sobre el '
        'idioma.');
    buffer.write('Pregunta: $userMessage');
    return buffer.toString();
  }

  /// Stream para el caso "no hay modelo cargado".
  ///
  /// Devuelve un mensaje corto que dice **qué falta y cómo resolverlo**, en vez
  /// de simular una respuesta del modelo. Si hay contexto documental recuperado
  /// se indica, para que quede claro que los documentos sí se indexaron y lo que
  /// falta es únicamente el modelo.
  static Stream<String> _noModelStream(List<KnowledgeChunk> context) async* {
    final b = StringBuffer()
      ..writeln('**No hay ningún modelo cargado.**')
      ..writeln()
      ..writeln(
          'Arrastra un archivo `.gguf` sobre el chat o selecciónalo con el '
          'botón de carga para empezar a conversar. Todo se procesa en tu '
          'dispositivo: el modelo no se sube a ningún servidor.');

    if (context.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Tus documentos ya están indexados: se encontraron '
            '${context.length} fragmento(s) relevantes para esta pregunta y se '
            'usarán como contexto en cuanto haya un modelo disponible.');
    }

    yield b.toString();
  }
}
