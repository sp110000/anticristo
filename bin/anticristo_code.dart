import 'dart:convert';
import 'dart:io';

import 'package:vierordt/app_version.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/project_team.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/prompt_builder.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

const usage = '''
Anticristo Code $kAppVersion · Linux
anticristo-code test
anticristo-code map <ruta>
anticristo-code search <texto>
anticristo-code git <status|log|diff>
anticristo-code ask <modelo.gguf> <objetivo>
anticristo-code repair <modelo.gguf> <objetivo>
anticristo-code team <modelo.gguf> <objetivo>

Ejecuta desde la raíz de un proyecto de confianza. ask solo lee.
repair y team prueban copias aisladas. Para guardar escribe GUARDAR
después de revisar el diff. Sin terminal interactiva nunca se escribe.
''';

String plain(String text) =>
    text.replaceAll(RegExp(r'[\x00-\x08\x0b-\x1f\x7f-\x9f]'), '');

void report(String text) => stderr.writeln(plain(text));

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.first == '--help') {
    stdout.write(usage);
    return;
  }
  try {
    await run(args);
  } catch (e) {
    report('Error: $e');
    exitCode = 1;
  }
}

Future<void> run(List<String> args) async {
  final action = args.first;
  const arity = {'test':1,'map':2,'search':2,'git':2,'ask':3,'repair':3,'team':3};
  if (!Platform.isLinux || args.length < (arity[action] ?? 999)) {
    throw ArgumentError(usage);
  }
  final repo = await LocalRepo.open(Directory.current.path);
  final files = repo.files;
  if (action == 'test') {
    final result = await repo.test();
    report(result.output);
    if (!result.passed) exitCode = 1;
    return;
  }
  if (action == 'git') {
    if (repo.git == null) throw StateError('No hay sesión Git');
    report(await repo.git!.inspect(args[1]));
    return;
  }
  if (action == 'map' || action == 'search') {
    final query = args.skip(1).join(' ');
    report(await files.execute({'tool':action,'file':query,'query':query},
        (_,old,next) async => false));
    return;
  }
  final readOnly = action == 'ask';
  if (!readOnly && !repo.canTest) throw StateError('Falta una suite compatible');
  final goal = args.skip(2).join(' ').trim();
  if (goal.isEmpty) throw ArgumentError(usage);
  final path = File(args[1]).absolute.path;
  if (!File(path).existsSync()) throw StateError('No se encontró el GGUF');
  final model = await LlamaModel.load(path, nCtx: 4096);
  var cancelled = false;
  final signal = ProcessSignal.sigint.watch().listen((_) {
    cancelled = true;
    repo.cancel();
    model.stop();
  });
  try {
    final template = resolveTemplate(jinja:model.chatTemplate,name:path.split('/').last);
    final policy = ContextPolicy(model.nCtx);
    Future<String> generate(String system, String input) async {
      if (cancelled) throw StateError('Cancelado');
      final prompt = const PromptBuilder().build(
          systemPrompt:system, history:const [], userMessage:input, template:template);
      return model.generate(prompt, sampling:const LlamaSampling(
          temperature:0, nPredict:768), stops:allStopSequences).join();
    }
    Future<bool> review(String name,String before,String after) async =>
        !readOnly && !cancelled && repo.editable(name);
    bool stopped() => cancelled;
    final paths = await ProjectIndex().rank(files, goal, stopped:stopped);
    bool verified;
    if (action == 'team') {
      final team = ProjectTeam(files,policy,generate,report,stopped,
          inspect:repo.git?.inspect);
      verified = await team.run(goal, paths, '', review, repo.test);
    } else {
      final agent = CodeAgent(files,policy,runTests:readOnly ? null : repo.test,
          inspect:repo.git?.inspect);
      final task = readOnly ? 'Solo lectura. $goal' : goal;
      final scope = ProjectTeam.clip(jsonEncode(paths),500);
      final result = await agent.run('$task\nRutas sugeridas: $scope',
          generate:generate, review:review, log:report, cancelled:stopped);
      report(result);
      verified = agent.verified;
    }
    if (cancelled) { exitCode = 130; return; }
    if (readOnly) return;
    if (!verified || files.modified.isEmpty) {
      report('No hay un cambio verificado para guardar.');
      exitCode = 2;
      return;
    }
    for (final name in files.modified) {
      final temp = await Directory.systemTemp.createTemp('anticristo-diff-');
      try {
        final a = File('${temp.path}/before')..writeAsStringSync(repo.original(name));
        final b = File('${temp.path}/after')..writeAsStringSync(files.contents(name));
        final diff = await Process.run('/usr/bin/diff',
            ['-u','--label','a/$name','--label','b/$name',a.path,b.path]);
        if (diff.exitCode != 1) throw StateError('Diff vacío o no disponible');
        stdout.write(plain(diff.stdout.toString()));
      } finally {
        await temp.delete(recursive:true);
      }
    }
    if (!stdin.hasTerminal || !stdout.hasTerminal || cancelled) return;
    report('Escribe GUARDAR para aplicar esta revisión. Intro para descartar.');
    final answer = await stdin.transform(utf8.decoder).transform(const LineSplitter()).first;
    if (answer != 'GUARDAR' || cancelled) return;
    final finalCheck = await repo.test();
    if (!finalCheck.passed || cancelled) throw StateError('Falló la comprobación final');
    await repo.save();
    report('Cambios guardados. Sin commit ni push.');
  } finally {
    await signal.cancel();
    await model.dispose();
  }
}
