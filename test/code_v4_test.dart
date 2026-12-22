import 'package:test/test.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/project_team.dart';

void main() {
  test('Qwen4 usa el bloque vacío sin alterar Qwen2.5', () {
    final t = resolveTemplate(name:'Qwen4-35B-A3B-Q4_K_M.gguf', jinja:'<|im_start|>');
    expect(t, ChatTemplate.qwen4);
    expect(resolveTemplate(name:'Qwen2.5'), ChatTemplate.chatml);
    final prompt = formatChat(t, const [
      TemplateTurn('assistant','ok'), TemplateTurn('user','hola')]);
    expect(prompt, contains('<think></think>ok<|im_end|>'));
    expect(prompt, endsWith('assistant\n<think></think>'));
  });

  test('índice híbrido reutiliza vectores y actualiza el archivo editado', () async {
    final w = CodeWorkspace()..add('a.dart','one')..add('b.dart','two');
    final index = ProjectIndex();
    var count = 0;
    Future<List<double>> encode(String text, {required bool query}) async {
      if (!query) count++;
      return query || text.contains('two') ? [1,0] : [0,1];
    }
    Future<List<String>> rank() =>
        index.rank(w, 'segundo', encode: encode, stopped: () => false);
    expect((await rank()).first,'b.dart');
    await rank();
    expect(count,2);
    await w.execute({'tool':'replace','file':'b.dart','old':'two','new':'three'},
        (name, old, next) async => true);
    await rank();
    expect(count,3);
  });

  test('equipo secuencial cambia dos archivos y bloquea un fallo final', () async {
    final w = CodeWorkspace()..add('a','one')..add('b','one');
    final replies = ['plan',
      '{"tool":"replace","file":"a","old":"one","new":"two"}',
      '{"tool":"replace","file":"b","old":"one","new":"two"}',
      '{"final":"ok"}','revisión'];
    var checks = 0;
    final team = ProjectTeam(w, const ContextPolicy(4096),
        (system, input) async => replies.removeAt(0), (_) {}, () => false);
    final ok = await team.run('editar', ['a','b'], '',
        (name, old, next) async => true,
        () async => (passed: ++checks < 4, output:'test'));
    expect(w.modified, containsAll(['a','b']));
    expect(checks,4);
    expect(ok,isFalse);
  });
  test('un reemplazo inventado exige una nueva decisión basada en la fuente', () async {
    final files = CodeWorkspace()..add('a.dart','return 71;');
    final agent = CodeAgent(files, const ContextPolicy(4096),
        runTests: () async => (passed: files.contents('a.dart') == 'return 72;',
            output: 'expected 72, got 71'));
    var calls = 0;
    await agent.run('reparar', generate: (system, input) async {
      if (++calls == 1) {
        return '{"tool":"replace","file":"a.dart","old":"80","new":"72"}';
      }
      expect(input,contains('return 71;'));
      expect(files.modified,isEmpty);
      return '{"tool":"replace","file":"a.dart","old":"71","new":"72"}';
    }, review: (name, old, next) async => true, log: (_) {}, cancelled: () => false);
    expect(agent.verified,isTrue);
    expect(calls,2);
  });
}
