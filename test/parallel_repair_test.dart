import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/parallel_repair.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/gguf_file.dart';

void main() {
  test('opciones acotadas a una sola expresión sin añadir declaraciones', () {
    final candidates = ParallelRepair.options('x.dart','bool allowed(int n) => n > 0;');
    expect(candidates.map((e)=>e['new']), contains('n >= 0'));
    expect(candidates.every((e)=>e['old']=='n > 0'),isTrue);
    expect(ParallelRepair.options('x.dart','int x()=>1; int y()=>2;'),isEmpty);
    expect(ParallelRepair.options('x.dart',"String x()=> 'x + y';"),isEmpty);
  });
  test('la suite rechaza la combinación propuesta y verifica una alternativa', () async {
    final w = CodeWorkspace()..add('a','return i + j')..add('b','return p - q');
    var count = 0;
    final team = ParallelRepair(w,[(_,q)async=>'1',(_,q)async=>'1'],() async {
      count++;
      return (passed:w.contents('a')=='return i * j' && w.contents('b')=='return p + q',
          output:'test');
    },(_)=>true,()=>false,(_){});
    expect(await team.run('fix',['a','b']),isTrue);
    expect(count,greaterThan(2));
  });
  late CodeWorkspace files;
  setUp(() {
    files = CodeWorkspace()..add('a','a=1')..add('b','b=2')..add('test','secret');
  });
  test('dos generaciones simultáneas, sin publicar resultados parciales', () async {
    final gate = Completer<void>();
    var count = 0;
    Future<String> generate(String system,String input) async {
      expect(files.modified,isEmpty);
      if (++count == 2) gate.complete();
      await gate.future.timeout(const Duration(seconds:2));
      return input.contains('File: a') ? '{"old":"1","new":"3"}' : '{"old":"2","new":"4"}';
    }
    final team = ParallelRepair(files,[generate,generate],
        () async => (passed:files.contents('a')=='a=3' && files.contents('b')=='b=4',output:'suite'),
        (n)=>n!='test',()=>false,(_){});
    expect(await team.run('fix',['a','test','b','a']),isTrue);
    expect(count,2);
    expect(files.modified,unorderedEquals(['a','b']));
  });
  for (final reason in ['failed','cancel','exception']) {
    test('rollback preserva ediciones previas · $reason', () async {
      files.updateCopy('a','a=7','a=1');
      var stop=false;
      var checks=0;
      Future<TestResult> run() async {
        if (++checks>1) {
          if (reason=='cancel') stop=true;
          if (reason=='exception') throw StateError('runner');
        }
        return (passed:false,output:'fail');
      }
      final task=ParallelRepair(files,[
        (_,input) async=>'{"old":"7","new":"9"}',
        (_,input) async=>'{"file":"test","old":"secret","new":"tamper"}',
      ],run,(p)=>p!='test',()=>stop,(_){}).run('fix',['a','b']);
      if (reason=='exception') {
        await expectLater(task,throwsStateError);
      } else {
        expect(await task,isFalse);
      }
      expect(files.contents('a'),'a=7');
      expect(files.contents('test'),'secret');
      expect(files.modified,{'a'});
    });
  }
  test('partes GGUF, archivos inválidos y plantilla', () async {
    final dir=await Directory.systemTemp.createTemp('gguf-');
    addTearDown(()=>dir.delete(recursive:true));
    final data=Uint8List(30)..setAll(0,[71,71,85,70,3]);
    final first=File('${dir.path}/x-00001-of-00002.gguf');
    final last=File('${dir.path}/x-00002-of-00002.gguf')..writeAsBytesSync(data);
    await expectLater(GgufFile.inspect(last.path),throwsFormatException);
    first.writeAsBytesSync(data);
    final info=await GgufFile.inspect(last.path);
    expect(info.path,first.path);
    expect(info.bytes,60);
    first.writeAsStringSync('bad');
    await expectLater(GgufFile.inspect(last.path),throwsFormatException);
    expect(detectFromJinja('<｜User｜><｜Assistant｜>'),ChatTemplate.deepseek);
    expect(detectFromJinja('<|user|> <|assistant|> </s>'),ChatTemplate.zephyr);
    for(final t in ChatTemplate.values) {
      expect(formatChat(t,const [TemplateTurn('user','hola')]),contains('hola'));
    }
  });
}
