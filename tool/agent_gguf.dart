import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/subagentes.dart';
import 'package:vierordt/services/prompt_builder.dart';

import 'matriz_code.dart';

Future<void> main(List<String> args) async {
  final dir = await Directory.systemTemp.createTemp('agent-gguf-');
  final node = await Process.start('node',
      ['tool/agent_gguf.cjs', args.single]);
  node.stderr.listen(stderr.add);
  final lines = StreamIterator(node.stdout.transform(utf8.decoder)
      .transform(const LineSplitter()));
  try {
    Future<void> medir(String seleccion, {bool estricto = false}) async {
      final ids = seleccion.split(',').toSet();
      final casos = matrizCode().where((c) => ids.contains('all') ||
          ids.contains(c.id) || ids.contains(c.id.split('-').first)).toList();
      if (casos.isEmpty) throw ArgumentError('Selección vacía de CODE_MATRIX');
      var aprobados = 0;
      for (final caso in casos) {
        final reloj = Stopwatch()..start();
        final copia = MemoryRepo(Map.of(caso.archivos));
        var llamadas = 0;
        var correcto = false;
        final diagnostico = <String>[];
        try {
          final r = await TareaCode(copia, const ContextPolicy(4096),
              (s, x, {maxTokens, temperatura}) async {
                final prompt = const PromptBuilder().build(systemPrompt: s, history: const [], userMessage: x);
                llamadas++;
                node.stdin.writeln(jsonEncode({'prompt': prompt, 'limit': maxTokens}));
                if (!await lines.moveNext()) throw StateError('Motor detenido');
                return jsonDecode(lines.current) as String;
              }, (linea) {
                if (linea.startsWith('Sin aplicar') || linea.startsWith('Respuesta sin acciones') ||
                    linea.startsWith('Edición enfocada') || linea.startsWith('Rechazado')) {
                  diagnostico.add(linea.split('\n').first);
                }
              }, () => reloj.elapsed > const Duration(minutes: 5))
              .ejecutar(caso.objetivo, caso.dato == null ? ModoCode.programar : ModoCode.preguntar);
          correcto = caso.acepta(copia.files, r.respuesta);
        } catch (e) {
          stderr.writeln('${caso.id} · $e');
        }
        if (correcto) aprobados++;
        stdout.writeln('CODE_MATRIX ${jsonEncode({
          'id': caso.id, 'ok': correcto, 'calls': llamadas, 'ms': reloj.elapsedMilliseconds,
          'focused': diagnostico.any((s) => s.startsWith('Edición enfocada')),
          if (!correcto) 'events': diagnostico.take(6).toList(),
          if (!correcto) 'modified': copia.files.modified.toList(),
          if (!correcto) 'unexpected': copia.files.names.where((p) => !caso.resultado.containsKey(p)).toList(),
        })}');
      }
      stdout.writeln('CODE_MATRIX_TOTAL $aprobados/${casos.length}');
      if (estricto && aprobados != casos.length) exitCode = 1;
    }
    final seleccion = Platform.environment['CODE_MATRIX'];
    if (seleccion != null) {
      await medir(seleccion, estricto: true);
      return;
    }
    const name = 'lib/services/code/context_policy.dart';
    final original = await File(name).readAsString();
    final source = File('${dir.path}/$name');
    await source.parent.create(recursive: true);
    await source.writeAsString(original.replaceFirst(
        'if (ram >= 30000) return 32768;', 'if (ram >= 30000) return 12345;'));
    await File('${dir.path}/pubspec.yaml').writeAsString('name: regression\n');
    await Directory('${dir.path}/test').create();
    await File('${dir.path}/test/run.dart').writeAsString("""
import '../$name';
void main() {
  final n = ContextPolicy.window('linux', 64000);
  if (n != 32768) throw StateError('Linux 64000 MB expected 32768, got \$n');
  print('TESTS_OK');
}
""");
    final repo = await LocalRepo.open(dir.path);
    final baseline = await repo.test();
    if (baseline.passed || !baseline.output.contains('expected 32768, got 12345')) {
      throw StateError('No se reprodujo el fallo Linux. ${baseline.output}');
    }
    final agent = CodeAgent(repo.files, const ContextPolicy(4096), runTests: repo.test);
    var calls = 0;
    final result = await agent.run(
        'Corrige la constante incorrecta de Linux en $name según la prueba. '
        'En window, revisa la rama if (ram >= 30000). Usa read y luego replace solo del número incorrecto según el error.',
        generate: (system, input) async {
          final prompt = const PromptBuilder().build(systemPrompt: system,
              history: const [], userMessage: input);
          node.stdin.writeln(jsonEncode(prompt));
          if (!await lines.moveNext()) throw StateError('Motor detenido');
          final raw = jsonDecode(lines.current) as String;
          stdout.writeln('GGUF ${++calls}: $raw');
          return raw;
        },
        review: (file, old, next) async => repo.editable(file),
        log: stdout.writeln, cancelled: () => false);
    final exact = repo.files.contents(name) == original;
    stdout.writeln('RESULT calls=$calls verified=${agent.verified} exact=$exact $result');
    if (!agent.verified || !exact || calls == 0) {
      exitCode = 1;
      return;
    }

    // Repetir desde el fallo inicial por la ruta de la interfaz, sin pistas
    // sobre línea, constante ni herramienta. La comparación es byte a byte.
    final app = await LocalRepo.open(dir.path);
    final reloj = Stopwatch()..start();
    var turnos = 0, entrada = 0, salida = 0;
    final reparacion = await TareaCode(app, const ContextPolicy(4096),
        (s, x, {maxTokens, temperatura}) async {
          final prompt = const PromptBuilder().build(
              systemPrompt: s, history: const [], userMessage: x);
          turnos++;
          entrada += prompt.length;
          node.stdin.writeln(jsonEncode({'prompt': prompt, 'limit': maxTokens}));
          if (!await lines.moveNext()) throw StateError('Motor detenido');
          final respuesta = jsonDecode(lines.current) as String;
          salida += respuesta.length;
          return respuesta;
        }, stdout.writeln, () => false)
        .ejecutar('Corrige en @$name el fallo de la prueba de Linux. '
            'Conserva los demás comportamientos.', ModoCode.programar);
    final prueba = await app.test();
    final coincide = app.files.contents(name) == original &&
        app.files.modified.every((p) => p == name);
    stdout.writeln('CODE_BENCH ${jsonEncode({
      'case': 'linux-window', 'context': 4096, 'calls': turnos,
      'input_chars': entrada, 'output_chars': salida,
      'ms': reloj.elapsedMilliseconds, 'tests': prueba.passed,
      'exact': coincide, 'verified': reparacion.verificado,
    })}');
    if (!prueba.passed || !coincide) {
      throw StateError('La ruta de aplicación no recuperó la fuente original');
    }

    const pantalla = 'lib/screens/code_screen.dart';
    final copia = MemoryRepo({pantalla: await File(pantalla).readAsString(),
        'lib/services/code/tarea_code.dart': 'class TareaCode {}'});
    final consulta = await TareaCode(copia, const ContextPolicy(4096),
        (s,x,{maxTokens,temperatura}) async {
          final prompt = const PromptBuilder().build(
              systemPrompt:s, history:const [], userMessage:x);
          node.stdin.writeln(jsonEncode({'prompt':prompt,'limit':maxTokens}));
          if (!await lines.moveNext()) throw StateError('Motor detenido');
          return jsonDecode(lines.current) as String;
        }, stdout.writeln, () => false)
        .ejecutar('Explicame la pantalla code_screen.dart', ModoCode.preguntar);
    stdout.writeln('PREGUNTA GGUF: ${consulta.respuesta}');
    if (consulta.respuesta.length < 70 ||
        !RegExp('CodeScreen|code_screen|Flutter|Widget').hasMatch(consulta.respuesta) ||
        consulta.respuesta.contains('no produjo una respuesta') || copia.files.modified.isNotEmpty) {
      throw StateError('Falta una explicación de la pantalla');
    }

    final informes = await Subagentes.revisar(
      objetivo: 'Corrige el tamaño del contexto en Linux con 64000 MB de RAM.',
      evidencia: 'La prueba Linux con 64000 MB devuelve 32768 y pasa.',
      cambios: {name: (await source.readAsString(), repo.files.contents(name))},
      contexto: const ContextPolicy(4096), cancelar: () => false,
      alEmpezar: (rol) => stdout.writeln('Revisión GGUF · ${rol.nombre}'),
      generar: (s, x, {maxTokens, temperatura}) async {
        final prompt = const PromptBuilder().build(
            systemPrompt: s, history: const [], userMessage: x);
        node.stdin.writeln(jsonEncode({'prompt': prompt, 'limit': maxTokens}));
        if (!await lines.moveNext()) throw StateError('Motor detenido');
        return jsonDecode(lines.current) as String;
      },
    );
    for (final informe in informes) {
      stdout.writeln('${informe.autor.nombre} · ${informe.texto}');
    }
    if (informes.length != 2 || informes.any((i) => i.texto.startsWith('Sin informe útil')) ||
        repo.files.contents(name) != original) {
      exitCode = 1;
    }
    // Muestra fija informativa. El caso Linux y las demás puertas siguen siendo obligatorios.
    await medir('consulta-7,python-6,correccion-9,flutter-3,web-4');
  } finally {
    await node.stdin.close();
    await lines.cancel();
    await node.exitCode;
    await dir.delete(recursive: true);
  }
}
