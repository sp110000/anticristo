// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// La persona y el agente trabajando a la vez sobre el mismo proyecto.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/estudio.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/tarea_code.dart';

void main() {
  test('el hueco no repite lo que ya hay alrededor', () {
    const antes = 'function area(r) {\n  return ';
    const despues = ';\n}\n';
    expect(Estudio.limpiarHueco('```js\nMath.PI * r * r\n```', antes, despues), 'Math.PI * r * r');
    expect(
        Estudio.limpiarHueco('```js\nfunction area(r) {\n  return Math.PI * r * r;\n}\n```', antes, despues),
        'Math.PI * r * r');
    expect(Estudio.limpiarHueco('```\n```', antes, despues), '');
  });

  MemoryRepo proyecto() => MemoryRepo({
        'src/a.js': 'exports.a = 1;\n',
        'src/b.js': 'exports.b = 1;\n',
      });
  String write(String r, String t) => '{"tool":"write","file":"$r"}\n```\n$t\n```\n';

  test('el agente no pisa el archivo que edita la persona', () async {
    final r = proyecto();
    var n = 0;
    await TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
      if (n++ == 0) return 'plan';
      if (n == 2) {
        // La persona escribe mientras el modelo piensa.
        r.files.dePersona.add('src/a.js');
        r.files.updateCopy('src/a.js', 'exports.a = "mío";\n', r.original('src/a.js'));
        return '${write('src/a.js', 'exports.a = 2;')}${write('src/b.js', 'exports.b = 2;')}';
      }
      return '{"final":"hecho"}';
    }, (_) {}, () => false).ejecutar('Cambia a y b', ModoCode.programar);
    expect(r.files.contents('src/a.js'), 'exports.a = "mío";\n');
    expect(r.files.contents('src/b.js'), 'exports.b = 2;\n');
  });

  test('la conversación y las instrucciones del proyecto llegan al modelo', () async {
    final r = MemoryRepo({'AGENTS.md': 'Usa comillas simples.', 'a.js': 'exports.a = 1;\n'});
    final leido = <String>[];
    await TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
      leido.add(x);
      return 'Está en a.js';
    }, (_) {}, () => false)
        .ejecutar('¿Y dónde está?', ModoCode.preguntar, conversacion: 'Persona: busca exports.a');
    expect(leido.first, allOf(contains('Usa comillas simples.'), contains('busca exports.a')));
  });

  test('buscar dónde se define y se usa algo', () {
    final w = CodeWorkspace();
    ({
      'a.js': 'class Caja {\n  meter(x) {\n    return x;\n  }\n}\n',
      'b.js': 'const c = new Caja();\nc.meter(1);\nc.meterse();\n',
    }).forEach(w.add);
    expect(w.graph.definiciones('meter'), [('a.js', 2)]);
    expect(w.graph.referencias('meter').map((r) => (r.$1, r.$2)), [('a.js', 2), ('b.js', 2)]);
    expect(w.graph.definiciones('return'), isEmpty);
  });
}
