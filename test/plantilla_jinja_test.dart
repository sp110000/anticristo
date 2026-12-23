import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/mini_jinja.dart';
import 'package:vierordt/services/plantilla_jinja.dart';

void main() {
  String r(String t, [Map<String, Object?> d = const {}]) =>
      MiniJinja(t).render(d);
  const turnos = [
    TemplateTurn('system', 'SIS'),
    TemplateTurn('user', 'P1'),
    TemplateTurn('assistant', 'R1'),
    TemplateTurn('user', 'P2'),
  ];

  test('expresiones, bucles y espacios como en Jinja2', () {
    expect(r("{{ 'a\\n' ~ (1 + 2) }}"), 'a\n3');
    expect(r('{% for x in l[::-1] if x != 2 -%} {{ loop.index }}:{{ x }} {% endfor %}', {'l': [1, 2, 3]}), '1:3 2:1 ');
    expect(r('{% set ns = namespace(a=1) %}{% for x in [1,2] %}{% set ns.a = ns.a + x %}{% endfor %}{{ ns.a }}'), '4');
    expect(r('  {% if true %}\nx\n  {% endif %}\n'), 'x\n');
    expect(r('{% macro f(a, b="z") %}{{ a }}{{ b }}{% endmacro %}{{ f("q") }}{{ f("q", b=none) }}'), 'qzqNone');
    expect(r('{{ x is defined }}{{ x | default("d") }}{{ [1, "a"] | tojson }}'), 'Falsed[1, "a"]');
    expect(() => r('{{ x.y }}'), throwsA(isA<JinjaError>()));
    expect(() => r('{% include "x" %}'), throwsA(isA<JinjaError>()));
  });

  test('las plantillas reales de llama.cpp dan lo mismo que Jinja2 3.1.6', () {
    final dir = Directory('packages/vierordt_llm/src/llama.cpp/models/templates');
    final datos = File('test/datos_plantillas_jinja.json');
    if (!dir.existsSync() || !datos.existsSync()) {
      return markTestSkipped('submódulo sin descargar');
    }
    final esperado = jsonDecode(datos.readAsStringSync()) as Map;
    expect(esperado.length, greaterThan(50));
    esperado.forEach((n, sha) {
      final p = PlantillaJinja.compilar(File('${dir.path}/$n').readAsStringSync(),
          bos: '<BOS>', eos: '<EOS>');
      expect(p, isNotNull, reason: '$n');
      expect('${sha1.convert(utf8.encode(p!.formatear(turnos)))}', sha, reason: '$n');
    });
  });

  test('una familia desconocida usa su propia plantilla y no ChatML', () {
    const t = "{% for m in messages %}<<{{ m.role }}>>{{ m.content }}{{ eos_token }}{% endfor %}"
        "{% if add_generation_prompt %}<<assistant>>{% endif %}";
    expect(resolveTemplate(jinja: t, name: 'raro.gguf'), ChatTemplate.propia);
    expect(resolveTemplate(jinja: 'sin turnos', name: 'raro.gguf'), ChatTemplate.chatml);
    PlantillaJinja.activa = PlantillaJinja.compilar(t, eos: '</e>');
    addTearDown(() => PlantillaJinja.activa = null);
    expect(formatChat(ChatTemplate.propia, turnos),
        '<<system>>SIS</e><<user>>P1</e><<assistant>>R1</e><<user>>P2</e><<assistant>>');
  });

  test('corta cuando el modelo ya no puede aportar nada', () {
    const leer = '{"tool":"read","file":"a.js","line":1}\n';
    expect(AccionModelo.basta('Miro.\n$leer'), isFalse);
    expect(AccionModelo.basta('Miro.\n$leer$leer'), isTrue);
    expect(AccionModelo.basta('<think>\n$leer$leer'), isFalse);
    expect(AccionModelo.basta('{"final":"hecho"}'), isTrue);
    expect(AccionModelo.basta("{\"tool\":\"write\",\"file\":\"a\"}\n```\nx('$leer$leer')\n"), isFalse);
  });

  test('detecta una generación en bucle y no el código normal', () {
    expect(AccionModelo.seRepite('Hola. ' * 200), isTrue);
    expect(AccionModelo.seRepite('x = 1;\n${'  a.push({ nombre: "Ana", ciudad: "León" });\n' * 40}'), isTrue);
    final codigo = File('lib/services/mini_jinja.dart').readAsStringSync();
    for (var i = 700; i < codigo.length; i += 97) {
      expect(AccionModelo.seRepite(codigo.substring(0, i)), isFalse, reason: '$i');
    }
  });
}
