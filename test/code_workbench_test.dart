import 'dart:convert';
import 'package:test/test.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';

void main() {
  late CodeWorkspace files;
  setUp(() {
    files = CodeWorkspace()
      ..add('lib/main.dart', "import 'src/a.dart';\nvoid main() => one();")
      ..add('lib/src/a.dart', 'void one() {}')
      ..add('test/a.dart', "import 'package:vierordt/src/a.dart';");
  });
  Future<bool> approve(String name, String old, String next) async => !name.startsWith('test/');
  final batch = {'tool':'batch', 'edits':[
    {'file':'lib/main.dart','old':'one','new':'two'},
    {'file':'lib/src/a.dart','old':'one','new':'two'},
  ]};
  test('grafo inverso y símbolos cambian con la copia', () async {
    final before = jsonDecode(files.graph.describe('lib/src/a.dart'));
    expect(before['usedBy'], containsAll(['lib/main.dart','test/a.dart']));
    await files.execute(batch, approve);
    expect(files.graph.describe('lib/src/a.dart'),contains('two:1'));
    expect(files.graph.describe('lib/src/a.dart'),isNot(contains('one:1')));
  });
  test('rechazar el segundo cambio conserva toda la copia', () async {
    await files.execute(batch, (name,old,next) async => name == 'lib/main.dart');
    expect(files.modified,isEmpty);
    expect(files.contents('lib/main.dart'),contains('one'));
    final invalid = {'tool':'batch','edits':[
      {'file':'lib/main.dart','old':'one','new':'two'},
      {'file':'../other','old':'one','new':'two'},
    ]};
    await files.execute(invalid,approve);
    expect(files.modified,isEmpty);
  });
  test('solo comandos autorizados y una prueba para todo el lote', () async {
    var checks = 0;
    final commands = <String>[];
    final replies = ['{"tool":"git","command":"push"}',
      '{"tool":"git","command":"status"}',jsonEncode(batch),'{"final":"ok"}'];
    final agent = CodeAgent(files,const ContextPolicy(4096),multiFile:true,
      inspect: (cmd) async { commands.add(cmd); return 'clean'; },
      runTests: () async {
        checks++;
        return (passed:files.modified.length == 2, output:'fixture');
      });
    await agent.run('renombrar', generate: (_,input) async => replies.removeAt(0),
      review:approve, log:(_){}, cancelled:()=>false);
    expect(commands,['status']);
    expect(checks,2);
    expect(agent.verified,isTrue);
  });
}
