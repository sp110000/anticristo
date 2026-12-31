// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:lili/services/prompt_builder.dart';

void main() {
  const builder = PromptBuilder(historyBudgetChars: 20);

  test('sin historial: sistema + usuario + asistente abierto', () {
    final p = const PromptBuilder()
        .build(systemPrompt: 'SYS', history: const [], userMessage: 'hola');
    expect(
        p,
        '<|im_start|>system\nSYS<|im_end|>\n'
        '<|im_start|>user\nhola<|im_end|>\n'
        '<|im_start|>assistant\n');
  });

  test('incluye los turnos previos en orden', () {
    final p = const PromptBuilder().build(
      systemPrompt: 'S',
      history: const [
        ChatTurn('user', 'me llamo Ana'),
        ChatTurn('assistant', 'hola Ana')
      ],
      userMessage: '¿cómo me llamo?',
    );
    expect(p.indexOf('me llamo Ana'), lessThan(p.indexOf('hola Ana')));
    expect(p.indexOf('hola Ana'), lessThan(p.indexOf('¿cómo me llamo?')));
    expect('<|im_start|>assistant\nhola Ana<|im_end|>'.allMatches(p).length, 1);
  });

  test('no duplica el mensaje actual si ya está al final del historial', () {
    final turns = builder.selectHistory(
        const [ChatTurn('assistant', 'a'), ChatTurn('user', 'pregunta')],
        'pregunta');
    expect(turns.map((t) => t.content), ['a']);
  });

  test('recorta por presupuesto descartando primero los más antiguos', () {
    final turns = builder.selectHistory(const [
      ChatTurn('user', 'aaaaaaaaaa'), // 10, el más antiguo
      ChatTurn('assistant', 'bbbbbbbbbb'), // 10
      ChatTurn('user', 'cccccccccc'), // 10
    ], 'nuevo');
    expect(turns.map((t) => t.content), ['bbbbbbbbbb', 'cccccccccc']);
  });

  test('un turno reciente enorme se trunca conservando su final', () {
    final turns = builder
        .selectHistory([ChatTurn('assistant', 'x' * 50 + 'FIN')], 'nuevo');
    expect(turns, hasLength(1));
    expect(turns.single.content, endsWith('FIN'));
    expect(turns.single.content.length, 21); // '…' + 20
  });

  test('descarta turnos vacíos', () {
    final turns = builder.selectHistory(
        const [ChatTurn('user', '  '), ChatTurn('assistant', 'ok')], 'n');
    expect(turns.map((t) => t.content), ['ok']);
  });

  test('el inicio se alinea a bloques: el prefijo no cambia en cada turno', () {
    const b = PromptBuilder(historyBudgetChars: 35, bloqueTurnos: 4);
    List<ChatTurn> conv(int n) => [
          for (var i = 0; i < n; i++)
            ChatTurn(i.isEven ? 'user' : 'assistant', 'turno-$i'.padRight(10)),
        ];
    // 10 turnos de 10 caracteres: caben 3 (desde el 7), alineado al 8.
    final a = b.selectHistory(conv(10), 'nuevo');
    // Un turno más: caben desde el 8 → sigue empezando en el 8.
    final c = b.selectHistory(conv(11), 'nuevo');
    expect(a.first.content.trim(), 'turno-8');
    expect(c.first.content.trim(), 'turno-8');
  });

  test('presupuesto según el contexto', () {
    expect(PromptBuilder.budgetForContext(2048),
        PromptBuilder.defaultHistoryBudgetChars);
    expect(PromptBuilder.budgetForContext(4096), greaterThan(8000));
  });
}
