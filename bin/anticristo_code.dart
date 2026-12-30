import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:vierordt/app_version.dart';
import 'package:vierordt/services/gguf_file.dart';
import 'package:vierordt/services/code/parallel_repair.dart';
import 'package:vierordt/services/code/second_context.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/plantilla_jinja.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/server/servidor_openai.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/engine/hilos.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/project_team.dart';
import 'package:vierordt/services/code/medidor.dart';
import 'package:vierordt/services/code/memoria_proyecto.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/selector_modelo.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt/services/prompt_builder.dart';
import 'package:vierordt/services/seguridad/cve.dart';
import 'package:vierordt/services/seguridad/informe.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

const usage = '''
Intelligence Code $kAppVersion · Linux
intelligence-code test
intelligence-code seguridad                       (busca fallos de seguridad, los
    demuestra y revisa las dependencias; sin modelo. Sale con 1 si confirma alguno)
intelligence-code probe <modelo.gguf>
intelligence-code parallel <modelo.gguf> <objetivo>
ANTICRISTO_TEMPLATE admite chatml, llama3, gemma, mistral, qwen4, phi3, deepseek, deepseek4,
zephyr, falcon y plain.
intelligence-code map <ruta>
intelligence-code search <texto>
intelligence-code git <status|log|diff>
intelligence-code ask <modelo.gguf> <objetivo>
intelligence-code repair <modelo.gguf> <objetivo>
intelligence-code team <modelo.gguf> <objetivo>
intelligence-code task <modelo.gguf> <objetivo>   (como la app: planifica, crea
    archivos y pruebas, prueba, corrige y comprueba el resultado)
intelligence-code plan <modelo.gguf> <objetivo>   (solo lee)
    En lugar de un modelo puedes dar una carpeta con varios: elige según la
    dificultad y la memoria libre, y si no lo resuelve prueba con el siguiente.
    Nunca abre dos a la vez.
intelligence-code memoria                         (lo que recuerda de este proyecto)
intelligence-code memoria prefiere|decide|pendiente <texto>
intelligence-code memoria borrar
intelligence-code compilar                        (compila la app Flutter entera)

intelligence-code resume <modelo.gguf>            (sigue la última tarea
    interrumpida de este proyecto, también con otro modelo)
intelligence-code serve <modelo.gguf> [puerto]    (API compatible con OpenAI, solo
    para este equipo; la clave sale en pantalla o se fija con ANTICRISTO_TOKEN)

--patch <archivo>   guarda el parche revisable sin tocar el proyecto
--stats <archivo>   guarda medidas en JSON (tiempo, tokens, memoria)
--sin-memoria       no lee ni guarda lo que sabe del proyecto
--gpu               usa la GPU (Vulkan); lo que no quepa se queda en la RAM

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

String? _opcion(List<String> args, String nombre) {
  final i = args.indexOf(nombre);
  if (i < 0) return null;
  if (i + 1 >= args.length) throw ArgumentError('Falta el valor de $nombre');
  final valor = args[i + 1];
  args.removeRange(i, i + 2);
  return valor;
}

int? _memoriaMaxMb() {
  final m = RegExp(r'VmHWM:\s+(\d+)')
      .firstMatch(File('/proc/self/status').readAsStringSync());
  return m == null ? null : int.parse(m[1]!) ~/ 1024;
}

/// Copia de trabajo de una tarea a medias, fuera del proyecto. Se borra al
/// terminar bien. Lleva el original de cada archivo: si el proyecto ha cambiado
/// entretanto, esa copia no se recupera.
class SesionCli {
  final File archivo;
  SesionCli(String root) : archivo = File(p.join(
      Platform.environment['XDG_DATA_HOME'] ??
          '${Platform.environment['HOME']}/.local/share',
      'intelligence-code',
      '${'${sha256.convert(utf8.encode(root))}'.substring(0, 24)}.json'));

  void guardar(String objetivo, LocalRepo repo) {
    final f = repo.files;
    archivo.parent.createSync(recursive: true);
    final tmp = File('${archivo.path}.tmp')
      ..writeAsStringSync(jsonEncode({
        'objetivo': objetivo,
        'archivos': [
          for (final n in f.modified)
            [n, f.contents(n), f.created.contains(n) ? null : repo.original(n)]
        ],
      }), flush: true);
    Process.runSync('chmod', ['600', tmp.path]);
    tmp.renameSync(archivo.path);
  }

  String recuperar(LocalRepo repo) {
    if (!archivo.existsSync()) {
      throw StateError('No hay ninguna tarea interrumpida en este proyecto');
    }
    final j = jsonDecode(archivo.readAsStringSync()) as Map;
    for (final fila in j['archivos'] as List) {
      final n = fila[0] as String, texto = fila[1] as String;
      final existe = repo.files.names.contains(n);
      if (fila[2] == null ? existe : !existe || repo.original(n) != fila[2]) {
        report('Aviso: $n ha cambiado en el proyecto; no se recupera su copia.');
      } else if (existe) {
        repo.files.updateCopy(n, texto, repo.original(n));
      } else {
        repo.files.create(n, texto);
      }
    }
    return j['objetivo'] as String;
  }

  void borrar() {
    if (archivo.existsSync()) archivo.deleteSync();
  }
}

/// Va dentro de la app: junto al ejecutable o, desde el código, en `assets/`.
CvePack? _avisosConocidos() {
  for (final f in [
    p.join(p.dirname(Platform.resolvedExecutable), 'data', 'flutter_assets', CvePack.recurso),
    if (Platform.script.isScheme('file'))
      p.join(p.dirname(p.dirname(Platform.script.toFilePath())), CvePack.recurso),
  ]) {
    if (File(f).existsSync()) return CvePack.deBytes(File(f).readAsBytesSync());
  }
  return null;
}

/// Una carpeta en el sitio del modelo: se ordenan los que caben y se prueban de
/// uno en uno, cada uno en su propio proceso para soltar toda la memoria.
Future<void> _automatico(List<String> args) async {
  final carpeta = Directory(args[1]);
  final limpio = args.where((a) => !a.startsWith('--')).toList();
  final objetivo = limpio.skip(2).join(' ');
  final repo = await LocalRepo.open(Directory.current.path);
  final nCtx = int.tryParse(Platform.environment['ANTICRISTO_CTX'] ?? '') ?? 8192;
  final modelos = <ModeloLocal>[
    for (final f in carpeta.listSync())
      if (f is File && f.path.endsWith('.gguf') && !RegExp(r'-0000[2-9]-of-').hasMatch(f.path))
        ModeloLocal(f.path, f.lengthSync(), contextoMb: nCtx ~/ 16)
  ];
  final libre = int.parse(RegExp(r'MemAvailable:\s+(\d+)')
      .firstMatch(File('/proc/meminfo').readAsStringSync())![1]!) ~/ 1024;
  final d = Dificultad.de(objetivo, archivos: repo.files.names.where((n) => !Proteccion.esPrueba(n)).length);
  final orden = SelectorModelo.orden(modelos, d, libreMb: libre, nucleos: Platform.numberOfProcessors);
  if (orden.isEmpty) throw StateError('Ningún modelo de ${carpeta.path} cabe en los $libre MB libres.');
  final quien = Platform.script.path.endsWith('.dart')
      ? [Platform.resolvedExecutable, Platform.script.toFilePath()]
      : [Platform.resolvedExecutable];
  for (final (i, e) in orden.take(3).indexed) {
    report('Modelo · ${e.modelo.nombre}: ${e.porque}');
    final p = await Process.start(quien.first,
        [...quien.skip(1), args.first, e.modelo.ruta, ...args.skip(2)], mode: ProcessStartMode.inheritStdio);
    final s = ProcessSignal.sigint.watch().listen((_) => p.kill(ProcessSignal.sigint));
    final codigo = exitCode = await p.exitCode;
    await s.cancel();
    // 2 sin parche o sin verificar: merece la pena uno mayor. El resto, no.
    if (codigo != 2 || i == orden.length - 1) return;
  }
}

Future<void> run(List<String> original) async {
  final args = [...original];
  if (args.length > 2 && const {'task', 'plan', 'ask'}.contains(args.first) && Directory(args[1]).existsSync()) {
    return _automatico(args);
  }
  final conMemoria = !args.remove('--sin-memoria') && Platform.environment['ANTICRISTO_SIN_MEMORIA'] == null;
  final parche = _opcion(args, '--patch');
  final medidas = _opcion(args, '--stats');
  final gpu = args.remove('--gpu');
  llamaConfigure(allowGpu: gpu);
  final continuar = args.first == 'resume';
  final action = continuar ? 'task' : args.first;
  const arity = {'probe':2,'parallel':3,'test':1,'compilar':1,'memoria':1,'seguridad':1,'map':2,'search':2,'git':2,'ask':3,'repair':3,'team':3,'task':3,'plan':3,'serve':2};
  if (!Platform.isLinux || args.length < (continuar ? 2 : arity[action] ?? 999)) {
    throw ArgumentError(usage);
  }
  if (action == 'probe') {
    final info = await GgufFile.inspect(args[1]);
    final model = await LlamaModel.load(info.path,nCtx:2048,nThreads:2);
    try {
      final template = _plantilla(model.chatTemplate, info.path);
      final prompt = formatChat(template,const [TemplateTurn('user','Reply with OK')]);
      final reply = await model.generate(prompt,sampling:const LlamaSampling(
          nPredict:16,temperature:0),stops:allStopSequences).join();
      if (reply.trim().isEmpty) throw StateError('El modelo no generó texto');
      stdout.writeln(jsonEncode({'engine':llamaCppBuild(),'template':template.name,
        'parts':info.parts,'bytes':info.bytes,'version':info.version,'sample':reply}));
    } finally {
      await model.dispose();
    }
    return;
  }
  if (action == 'serve') return _servir(args[1], int.tryParse(args.elementAtOrNull(2) ?? '') ?? 8765);
  final repo = await LocalRepo.open(Directory.current.path);
  final files = repo.files;
  repo.avisos.forEach(report);
  if (action == 'test') {
    final result = await repo.test();
    report(result.output);
    if (!result.passed) exitCode = 1;
    return;
  }
  if (action == 'compilar') {
    final r = await repo.compilar();
    report(r?.output ?? 'Solo se compilan proyectos de Flutter con carpeta web/ y Flutter instalado.');
    if (!(r?.passed ?? false)) exitCode = 1;
    return;
  }
  if (action == 'memoria') {
    if (args.length > 1 && args[1] == 'borrar') {
      await repo.forget();
      report('Memoria de este proyecto borrada.');
      return;
    }
    final m = MemoriaProyecto.leer(await repo.leerMemoria());
    final texto = args.skip(2).join(' ').trim();
    if (args.length > 1) {
      if (texto.isEmpty) throw ArgumentError(usage);
      switch (args[1]) {
        case 'prefiere': m.prefiere(texto);
        case 'decide': m.decide(texto);
        case 'pendiente': m.pendiente(texto);
        default: throw ArgumentError(usage);
      }
    }
    m.indexar({for (final n in files.names) n: files.contents(n)});
    await repo.escribirMemoria(m.json());
    stdout.writeln(plain(m.resumen));
    return;
  }
  if (action == 'seguridad') {
    final (texto, confirmados) = await InformeTexto.de(repo, _avisosConocidos(),
        avance: (i, n) => report('Comprobando si se pueden aprovechar: $i de $n'));
    stdout.writeln(plain(texto));
    if (confirmados > 0) exitCode = 1;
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
  final readOnly = action == 'ask' || action == 'plan';
  if (!readOnly && !(action == 'task' ? repo.puedeProbar || MemoryRepo.sinEmpezar(files) : repo.canTest)) throw StateError('Falta una suite compatible');
  final sesion = SesionCli(Directory.current.resolveSymbolicLinksSync());
  final goal = continuar
      ? sesion.recuperar(repo)
      : args.skip(2).join(' ').trim();
  if (continuar) report('Continúa · $goal');
  if (goal.isEmpty) throw ArgumentError(usage);
  final path = (await GgufFile.inspect(File(args[1]).absolute.path)).path;
  final nCtx = int.tryParse(Platform.environment['ANTICRISTO_CTX'] ?? '') ??
      (action == 'task' || action == 'plan' ? 8192 : 4096);
  final hilos = int.tryParse(Platform.environment['ANTICRISTO_THREADS'] ?? '');
  final reloj = Stopwatch()..start();
  final model = await LlamaModel.load(path, nCtx: nCtx,
      nThreads: hilos ?? (action == 'parallel' ? 2 : hilosRecomendados()),
      nGpuLayers: gpu ? -1 : 0);
  if (gpu) report('Memoria (MB) · ${model.memoria}');
  final cargaMs = reloj.elapsedMilliseconds;
  var reusados = 0, copiados = 0;
  var llamadas = 0, tokens = 0, promptChars = 0, prefillMs = 0, genMs = 0;
  ResultadoTarea? tarea;
  final second = SecondContext();
  var cancelled = false;
  final signal = ProcessSignal.sigint.watch().listen((_) {
    cancelled = true;
    repo.cancel();
    model.stop();
    second.stop();
  });
  try {
    final override = Platform.environment['ANTICRISTO_TEMPLATE'];
    final template = override != null ? ChatTemplate.values.byName(override) :
        _plantilla(model.chatTemplate, path);
    final policy = ContextPolicy(model.nCtx);
    final medidor = Medidor();
    Future<String> generate(String system, String input,
        {int? maxTokens, double? temperatura, String gramatica = ''}) async {
      if (cancelled) throw StateError('Cancelado');
      final prompt = const PromptBuilder().build(
          systemPrompt:system, history:const [], userMessage:input, template:template);
      final sw = Stopwatch()..start();
      final salida = StringBuffer();
      int? primero;
      var piezas = 0;
      await for (final t in model.generate(prompt, sampling: LlamaSampling(
          temperature: temperatura ?? 0,
          nPredict: maxTokens ?? policy.salida,
          repeatPenalty: action == 'task' || action == 'plan' ? 1.0 : 1.1,
          gramatica: gramatica),
          stops: allStopSequences)) {
        primero ??= sw.elapsedMilliseconds;
        salida.write(t);
        if (++piezas % 16 == 0 && AccionModelo.basta(salida.toString())) break;
      }
      medidor.anota(letras: prompt.length, tokens: model.lastPromptTokens, cortada: model.lastTruncated);
      llamadas++;
      promptChars += prompt.length;
      tokens += model.lastGeneratedTokens;
      reusados += model.lastReusedTokens;
      copiados += model.lastAcceptedTokens;
      prefillMs += primero ?? sw.elapsedMilliseconds;
      genMs += sw.elapsedMilliseconds - (primero ?? sw.elapsedMilliseconds);
      if (Platform.environment['ANTICRISTO_TRACE'] case final traza?) {
        File(traza).writeAsStringSync(
            '##### ENTRADA $llamadas\n$prompt\n##### SALIDA $llamadas\n$salida\n',
            mode: FileMode.append);
      }
      return salida.toString();
    }
    Future<bool> review(String name,String before,String after) async =>
        !readOnly && !cancelled && repo.editable(name);
    bool stopped() => cancelled;
    final paths = action == 'task' || action == 'plan'
        ? const <String>[]
        : await ProjectIndex().rank(files, goal, stopped:stopped);
    var verified = false;
    // Pasan las pruebas, pero esa forma de trabajar no comprueba el encargo.
    var pasan = false;
    TareaCode? agente;
    if (action == 'task' || action == 'plan') {
      void registro(String t) {
        report(t);
        if (action == 'task') sesion.guardar(goal, repo);
      }

      agente = TareaCode(repo, policy, generate, registro, stopped, conMemoria: conMemoria, medidor: medidor,
          guiado: Platform.environment['ANTICRISTO_SIN_GRAMATICA'] != null ? null :
              (s, x, g, {maxTokens, temperatura}) =>
                  generate(s, x, maxTokens: maxTokens, temperatura: temperatura, gramatica: g));
      tarea = await agente.ejecutar(
          goal, action == 'plan' ? ModoCode.planificar : ModoCode.programar);
      report(tarea.respuesta);
      tarea.evidencia.forEach(report);
      verified = tarea.verificado;
      if (action == 'task') {
        if (cancelled) {
          sesion.guardar(goal, repo);
          report('Interrumpida. Sigue con: intelligence-code resume <modelo.gguf>');
        } else {
          sesion.borrar();
        }
      }
    } else if (action == 'parallel') {
      await second.open(path,template);
      pasan = await ParallelRepair(files,[generate,second.generate],repo.test,
          repo.editable,stopped,report).run(goal,paths);
    } else if (action == 'team') {
      final team = ProjectTeam(files,policy,generate,report,stopped,
          inspect:repo.git?.inspect);
      pasan = await team.run(goal, paths, '', review, repo.test);
    } else {
      final agent = CodeAgent(files,policy,runTests:readOnly ? null : repo.test,
          inspect:repo.git?.inspect);
      final task = readOnly ? 'Solo lectura. $goal' : goal;
      final scope = ProjectTeam.clip(jsonEncode(paths),500);
      final result = await agent.run('$task\nRutas sugeridas: $scope',
          generate:generate, review:review, log:report, cancelled:stopped);
      report(result);
      pasan = agent.verified;
    }
    if (parche != null && files.modified.isNotEmpty) {
      File(parche).writeAsStringSync(repo.parche());
    }
    if (medidas != null) {
      File(medidas).writeAsStringSync(jsonEncode({
        'modelo': path.split('/').last,
        'motor': llamaCppBuild(),
        'verificado': verified,
        'duda': tarea?.duda ?? pasan,
        'sinProbar': agente?.sinProbar,
        'cancelado': cancelled,
        'segundos': reloj.elapsedMilliseconds / 1000,
        'cargaMs': cargaMs,
        'llamadas': llamadas,
        'tokensGenerados': tokens,
        'tokensPorCopia': copiados,
        'tokensPromptReutilizados': reusados,
        'tokPorSegundo': genMs == 0 ? null : tokens * 1000 / genMs,
        'prefillMs': prefillMs,
        'caracteresPrompt': promptChars,
        'ramMaxMb': _memoriaMaxMb(),
        'memoria': model.memoria,
        'modificados': files.modified.toList(),
        'creados': files.created.toList(),
        'evidencia': tarea?.evidencia,
        'contraste': agente?.casosContraste,
        'injertos': agente?.injertos,
        'restauraciones': agente?.restauraciones,
        'casosDescartados': agente?.casosDescartados,
        'papeles': {for (final e in (agente?.vigilante.gasto ?? const {}).entries) e.key.name: e.value},
        'limite': agente?.vigilante.motivo,
      }));
    }
    if (cancelled) { exitCode = 130; return; }
    if (readOnly) return;
    final duda = tarea?.duda ?? pasan;
    if (!verified && !duda || files.modified.isEmpty) {
      report('No hay un cambio verificado para guardar.');
      exitCode = 2;
      return;
    }
    stdout.write(plain(repo.parche()));
    if (duda) {
      // Para un script no es un éxito: 2 = sin verificar.
      exitCode = 2;
      report('Las pruebas pasan, pero el encargo no está comprobado del todo. Revísalo tú.');
    }
    if (!stdin.hasTerminal || !stdout.hasTerminal || cancelled) return;
    report('Escribe GUARDAR para aplicar esta revisión. Intro para descartar.');
    final answer = await stdin.transform(utf8.decoder).transform(const LineSplitter()).first;
    if (answer != 'GUARDAR' || cancelled) return;
    final finalCheck = await repo.test();
    if (!finalCheck.passed || cancelled) throw StateError('Falló la comprobación final');
    await repo.save();
    exitCode = 0;
    report('Cambios guardados. Sin commit ni push.');
  } finally {
    await signal.cancel();
    await second.close();
    await model.dispose();
  }
}

/// Plantilla del GGUF; si su familia es desconocida se interpreta su Jinja.
/// El mismo servidor que la app, para usar el modelo desde un editor o desde otro
/// agente sin abrirla. No toca archivos ni ejecuta nada.
Future<void> _servir(String gguf, int puerto) async {
  final ruta = (await GgufFile.inspect(File(gguf).absolute.path)).path;
  final entorno = Platform.environment;
  final azar = Random.secure();
  final token = entorno['ANTICRISTO_TOKEN'] ??
      base64UrlEncode([for (var i = 0; i < 24; i++) azar.nextInt(256)]);
  final model = await LlamaModel.load(ruta,
      nCtx: int.tryParse(entorno['ANTICRISTO_CTX'] ?? '') ?? 16384,
      nThreads: int.tryParse(entorno['ANTICRISTO_THREADS'] ?? '') ?? hilosRecomendados());
  final pedida = entorno['ANTICRISTO_TEMPLATE'];
  final plantilla = pedida == null
      ? _plantilla(model.chatTemplate, ruta)
      : ChatTemplate.values.byName(pedida);
  final servidor = ServidorOpenAi(
      token: () => token,
      motor: () async => (
            aviso: null,
            plantilla: plantilla,
            generar: (String prompt, GenerationOptions o) async* {
              yield* model.generate(prompt,
                  sampling: LlamaSampling(
                      nPredict: o.maxTokens ?? 8192,
                      temperature: o.temperature ?? 0.3,
                      topP: o.topP ?? 0.95,
                      repeatPenalty: o.repeatPenalty ?? 1.1,
                      seed: o.seed ?? 0xC0FFEE),
                  stops: [...allStopSequences, ...o.stop]);
              o.usage
                ?..completionTokens = model.lastGeneratedTokens
                ..promptTokens = model.lastPromptTokens
                ..truncated = model.lastTruncated;
            },
          ));
  await servidor.abrir(puerto);
  report('Dirección: http://127.0.0.1:${servidor.puerto}/v1\n'
      'Clave: $token\nModelo: vierordt · ventana de ${model.nCtx} tokens\n'
      'Ctrl+C para cerrar.');
  final fin = Completer<void>();
  final avisos = [
    for (final s in [ProcessSignal.sigint, ProcessSignal.sigterm])
      s.watch().listen((_) => fin.isCompleted ? null : fin.complete())
  ];
  await fin.future;
  // Con uno abierto, el programa no terminaría.
  await Future.wait([for (final a in avisos) a.cancel()]);
  await servidor.cerrar();
  model.stop();
  await model.dispose();
}

ChatTemplate _plantilla(String? jinja, String path) {
  final t = resolveTemplate(jinja: jinja, name: path.split('/').last);
  if (t == ChatTemplate.propia) {
    final f = File(path).openSync();
    try {
      final k = PlantillaJinja.tokens(f.readSync(32 * 1024 * 1024));
      PlantillaJinja.activa =
          PlantillaJinja.compilar(jinja, bos: k.bos, eos: k.eos);
    } finally {
      f.closeSync();
    }
  }
  return t;
}
