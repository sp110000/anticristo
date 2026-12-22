import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/prompt_builder.dart';

/// Single-edit benchmark. Never execute model output or reveal the oracle.
Future<void> main(List<String> args) async {
  final shard = args.length > 1 ? int.parse(args[1]) : 0;
  final shards = args.length > 2 ? int.parse(args[2]) : 1;
  if (shard < 0 || shard >= shards) throw ArgumentError('shard');
  final cases = <(String, String, String, String)>[];
  const tools = 'lib/services/tools/herramientas.dart';
  const policy = 'lib/services/code/context_policy.dart';
  const template = 'lib/services/chat_template.dart';
  final table = File(tools).readAsStringSync().split('_unidades = {').last.split('};').first;
  final units = RegExp(r"'([^']+)': \('([^']+)', ([\d.e-]+)\)");
  for (final m in units.allMatches(table)) {
    final base = {'longitud':'m', 'masa':'kg', 'volumen':'l', 'tiempo':'s'}[m[2]]!;
    cases.add((tools, m[0]!, m[0]!.replaceFirst(m[3]!, '99999', m[0]!.lastIndexOf(m[3]!)),
        'Corrige el factor de conversión de ${m[1]} a $base.'));
  }
  cases.addAll([
    (tools,'v + d','v - d + 99','La suma 3+4 debe dar 7.'),
    (tools,'v - d','v + d + 99','La resta 7-3 debe dar 4.'),
    (tools,'v * d','v / d + 99','El producto 6*3 debe dar 18.'),
    (tools,'v / d','v * d + 99','La división 8/2 debe dar 4.'),
    (tools,'return -unario();','return unario();','Los números negativos pierden el signo.'),
    (tools,'math.pow(b, potencia())','math.pow(potencia(), b)','2^3 debe dar 8, no 9.'),
    (policy,'return 32768;', 'return 12345;', 'Linux 64 GB debe usar 32k tokens.'),
    (policy,'return 16384;', 'return 12345;', 'Linux 16 GB debe usar 16k tokens.'),
    (policy,'? 8192 : 4096','? 12345 : 4096','Windows 8 GB debe usar 8k tokens.'),
    (policy,'? 4096 : 2048','? 12345 : 2048','Android 8 GB debe usar 4k tokens.'),
    (policy,'? 2000 : 24000','? 9999 : 24000','El límite en gama baja es dos mil caracteres.'),
    (policy,'available * 2 ~/ 3','available * 3 ~/ 2','El presupuesto debe ser dos tercios del disponible.'),
    (policy,'- system.length - question.length','+ system.length + question.length','Descuenta el sistema y la consulta del espacio disponible.'),
    for (final family in ['gemma','mistral','mixtral','smollm','hermes'])
      (template, "n.contains('$family')", "n.contains('invalid_family')",
        'Restaura la detección del nombre de modelo $family.'),
  ]);
  if (cases.length != 50) throw StateError('Número de casos: ${cases.length}');
  final process = await Process.start('node', ['tool/agent_gguf.cjs', args.first]);
  process.stderr.listen(stderr.add);
  final lines = StreamIterator(process.stdout.transform(utf8.decoder).transform(const LineSplitter()));
  var hits = 0;
  final guided = Platform.environment['REPAIR_GUIDED'] == '1';
  var total = 0;
  try {
    for (var i = shard; i < cases.length; i += shards) {
      final (path, correct, broken, task) = cases[i];
      final source = File(path).readAsStringSync();
      final pos = source.indexOf(correct);
      if (pos < 0) throw StateError('Fuente modificada: caso $i');
      final before = source.substring(0,pos).split('\n').last;
      final after = source.substring(pos + correct.length).split('\n').first;
      final line = '$before$broken$after';
      final files = CodeWorkspace()..add(path, source.replaceFirst(correct, broken));
      var prompt = const PromptBuilder().build(
        systemPrompt: 'Fix only the incorrect Dart fragment. Return exactly the corrected fragment '
            'in a JSON object. Keep punctuation, quotes, spacing and all other text. '
            'Example: for "return 99;" when the answer must be zero, output {"new":"return 0;"}. '
            'No full lines or explanations.',
        history: const [], userMessage: '$task\nLínea: $line\nFragmento a sustituir: $broken');
      final number = broken.contains('99999') || broken.contains('12345');
      final hole = number ? (broken.contains('99999') ? '99999' : '12345') :
          broken.contains('invalid_family') ? 'invalid_family' : broken;
      if (guided) {
        prompt = const PromptBuilder().build(
          systemPrompt: 'Complete the single [MASK] in Dart. Answer with only the missing '
              'text, no explanation or quotes around the answer.',
          history: const [], userMessage: '$task\n${line.replaceFirst(hole, "[MASK]")}\n'
              '${number ? "Answer with just a number." : "Return only the missing fragment."}');
      }
      process.stdin.writeln(jsonEncode(prompt));
      if (!await lines.moveNext()) throw StateError('Inferencia interrumpida');
      final raw = (jsonDecode(lines.current) as String).trim();
      stdout.writeln('PROPOSAL $i ${jsonEncode(raw)}');
      if (guided) {
        final value = raw.replaceAll('```dart','').replaceAll('```','').trim();
        if (value.isNotEmpty && !value.contains('\n')) {
          await files.execute({'tool':'replace','file':path,'old':broken,
            'new':broken.replaceFirst(hole,value)}, (name, old, next) async => name == path);
        }
      } else {
      try {
        final response = jsonDecode(raw.replaceAll('```json','').replaceAll('```','').trim());
        if (response is Map && response['new'] is String) {
          await files.execute({'tool':'replace','file':path,'old':broken,'new':response['new']},
              (name, old, next) async => name == path);
        }
      } on FormatException {
        // Invalid JSON counts as a miss.
      }
      }
      final ok = files.contents(path) == source;
      total++;
      if (ok) hits++;
      stdout.writeln('CASE $i exact=$ok $path');
    }
    stdout.writeln('REPAIR50 guided=$guided exact=$hits total=$total');
  } finally {
    await process.stdin.close();
    await lines.cancel();
    await process.exitCode;
  }
}
