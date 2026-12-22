// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/prompt_builder.dart
//
// Construcción del prompt en formato ChatML a partir del prompt de sistema, el
// historial de la conversación y el mensaje actual. Lógica pura (sin Flutter ni
// motor), probada en `test/prompt_builder_test.dart`.

import 'chat_template.dart';

/// Un turno de la conversación ya formateable.
class ChatTurn {
  final String role; // 'user' | 'assistant'
  final String content;
  const ChatTurn(this.role, this.content);
}

/// Ensambla el prompt en la plantilla de la familia del modelo
/// ([ChatTemplate]; ChatML por defecto) con **memoria conversacional** acotada.
///
/// El historial se recorta por presupuesto de caracteres empezando por los
/// turnos **más antiguos**, para que el prompt quepa en el contexto del modelo
/// (`nCtx`) sin disparar el tiempo de prefill en gama baja. Se descartan turnos
/// completos, nunca a medias, salvo que un único turno supere el presupuesto.
class PromptBuilder {
  /// Presupuesto por defecto del historial: ~2400 caracteres ≈ 700 tokens
  /// (estimación de `estimarTokens`, 3,5 chars/token). Con el prompt de sistema
  /// y el contexto RAG acotado a 2000 chars, el total queda dentro de
  /// `nCtx=2048` dejando margen para la respuesta.
  static const int defaultHistoryBudgetChars = 2400;

  final int historyBudgetChars;

  /// Tamaño del bloque (en turnos) al que se alinea el inicio del historial
  /// cuando hay que recortarlo. Ver [selectHistory].
  final int bloqueTurnos;

  const PromptBuilder({
    this.historyBudgetChars = defaultHistoryBudgetChars,
    this.bloqueTurnos = 4,
  });

  /// Presupuesto de historial para un contexto de [nCtx] tokens: lo que queda
  /// tras reservar ~1500 tokens (instrucciones ~430, documentos ~600,
  /// respuesta ~512), a ~3,5 caracteres por token. Nunca menos que
  /// [defaultHistoryBudgetChars].
  static int budgetForContext(int nCtx) {
    final chars = ((nCtx - 1500) * 3.5).floor();
    return chars > defaultHistoryBudgetChars
        ? chars
        : defaultHistoryBudgetChars;
  }

  /// Selecciona los turnos de [history] que caben en el presupuesto.
  ///
  /// Si el último turno del historial es el mismo mensaje de usuario que
  /// [currentUserMessage] (la UI lo añade antes de generar), se excluye para
  /// no duplicarlo. También se descartan turnos vacíos.
  List<ChatTurn> selectHistory(
      List<ChatTurn> history, String currentUserMessage) {
    if (historyBudgetChars <= 0) return const [];
    var turns = history.where((t) => t.content.trim().isNotEmpty).toList();
    if (turns.isNotEmpty &&
        turns.last.role == 'user' &&
        turns.last.content.trim() == currentUserMessage.trim()) {
      turns = turns.sublist(0, turns.length - 1);
    }

    // Primer turno que cabe contando desde el final.
    var inicio = turns.length;
    var used = 0;
    while (inicio > 0 &&
        used + turns[inicio - 1].content.length <= historyBudgetChars) {
      used += turns[inicio - 1].content.length;
      inicio--;
    }

    if (inicio == turns.length) {
      // Ni el turno más reciente cabe: mejor conservar su final que perder
      // todo el contexto.
      if (turns.isEmpty) return const [];
      final t = turns.last;
      final c = t.content;
      return [
        ChatTurn(t.role, '…${c.substring(c.length - historyBudgetChars)}')
      ];
    }

    // Inicio ALINEADO a bloques de [bloqueTurnos]: el principio del prompt no
    // cambia en cada mensaje sino una vez por bloque, y el motor (llama.cpp y
    // wllama) reutiliza lo ya procesado de ese prefijo. Medido en Chromium:
    // con el mismo prefijo, la primera palabra pasa de ~90 s a ~1 s. Recortar
    // de uno en uno cambiaba el prefijo en cada turno y obligaba a procesarlo
    // todo de nuevo.
    if (inicio > 0 && bloqueTurnos > 1) {
      final alineado =
          ((inicio + bloqueTurnos - 1) ~/ bloqueTurnos) * bloqueTurnos;
      if (alineado < turns.length) inicio = alineado;
    }
    return turns.sublist(inicio);
  }

  /// Construye el prompt completo, dejando abierto el turno del asistente.
  String build({
    required String systemPrompt,
    required List<ChatTurn> history,
    required String userMessage,
    String? currentUserMessage,
    ChatTemplate template = ChatTemplate.chatml,
  }) {
    return formatChat(template, [
      TemplateTurn('system', systemPrompt),
      for (final t in selectHistory(history, currentUserMessage ?? userMessage))
        TemplateTurn(t.role == 'assistant' ? 'assistant' : 'user', t.content),
      TemplateTurn('user', userMessage),
    ]);
  }
}
