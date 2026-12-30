import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:vierordt/app_version.dart';
import 'package:vierordt/services/gguf_file.dart';
import 'package:vierordt/services/code/parallel_repair.dart';
import 'package:vierordt/services/code/second_context.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:path/path.dart' as p;
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/server/servidor_openai.dart';
import 'package:vierordt/services/engine/hilos.dart';
import 'package:vierordt/services/code/cambios.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/consola/ajustes_consola.dart';
import 'package:vierordt/services/code/consola/consola.dart';
import 'package:vierordt/services/code/consola/motor_local.dart';
import 'package:vierordt/services/code/consola/ordenes.dart';
import 'package:vierordt/services/code/consola/sesiones.dart';
import 'package:vierordt/services/code/guardado.dart';
import 'package:vierordt/services/code/project_team.dart';
import 'package:vierordt/services/code/memoria_proyecto.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/selector_modelo.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt/services/seguridad/cve.dart';
import 'package:vierordt/services/seguridad/informe.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

const usage = '''
Intelligence Code $kAppVersion
intelligence-code [modelo.gguf | carpeta]         (conversación con el proyecto en
    el que estás; el modelo se carga una vez y se recuerda. Dentro, /ayuda)

Órdenes sueltas, para guiones:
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
    Sale con 0 si está verificado, 3 si las pruebas pasan pero falta comprobar el
    encargo, 2 si no hay cambio que sirva, 1 si hay un error y 130 si lo paras.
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
--rapido            solo pasa las pruebas: nunca sale «verificado»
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
  if (const {'--help', '-h', 'help'}.contains(args.firstOrNull)) {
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

/// Los modelos de [carpeta] que caben ahora, del más indicado al menos.
List<Eleccion> _elegir(Directory carpeta, String objetivo, int archivos) {
  final nCtx = int.tryParse(Platform.environment['ANTICRISTO_CTX'] ?? '') ?? 8192;
  final modelos = <ModeloLocal>[
    for (final f in carpeta.listSync())
      if (f is File && f.path.endsWith('.gguf') && !RegExp(r'-0000[2-9]-of-').hasMatch(f.path))
        ModeloLocal(f.path, f.lengthSync(), contextoMb: nCtx ~/ 16)
  ];
  final libre = _memoriaLibreMb();
  final orden = SelectorModelo.orden(modelos, Dificultad.de(objetivo, archivos: archivos),
      libreMb: libre, nucleos: Platform.numberOfProcessors);
  if (orden.isEmpty) throw StateError('Ningún modelo de ${carpeta.path} cabe en los $libre MB libres.');
  return orden;
}

/// Fuera de Linux no hay una medida igual de fiable: se supone la mitad de 8 GB.
int _memoriaLibreMb() {
  final f = File('/proc/meminfo');
  if (!f.existsSync()) return 4096;
  return int.parse(RegExp(r'MemAvailable:\s+(\d+)').firstMatch(f.readAsStringSync())![1]!) ~/ 1024;
}

/// Una carpeta en el sitio del modelo: se ordenan los que caben y se prueban de
/// uno en uno, cada uno en su propio proceso para soltar toda la memoria. Se queda
/// el mejor resultado, no el último.
Future<void> _automatico(List<String> original) async {
  final args = [...original];
  final parche = _opcion(args, '--patch'), medidas = _opcion(args, '--stats');
  final objetivo = args.skip(2).where((a) => !a.startsWith('--')).join(' ');
  final repo = await LocalRepo.open(Directory.current.path);
  final orden = _elegir(Directory(args[1]), objetivo,
      repo.files.names.where((n) => !Proteccion.esPrueba(n)).length);
  final quien = Platform.script.path.endsWith('.dart')
      ? [Platform.resolvedExecutable, Platform.script.toFilePath()]
      : [Platform.resolvedExecutable];
  final tmp = Directory.systemTemp.createTempSync('intelligence-intentos-');
  try {
    // De peor a mejor: sin nada, con un parche que no pasa, con duda, verificado.
    int nota(int codigo, int i) => switch (codigo) {
          0 => 3,
          3 => 2,
          _ => File('${tmp.path}/$i.patch').existsSync() ? 1 : 0
        };
    (int, int, int)? mejor; // nota, intento, código
    for (final (i, e) in orden.take(3).indexed) {
      report('Modelo · ${e.modelo.nombre}: ${e.porque}');
      final p = await Process.start(quien.first, [
        ...quien.skip(1), args.first, e.modelo.ruta, ...args.skip(2),
        if (parche != null || args.first == 'task') ...['--patch', '${tmp.path}/$i.patch'],
        if (medidas != null) ...['--stats', '${tmp.path}/$i.json'],
      ], mode: ProcessStartMode.inheritStdio);
      final s = ProcessSignal.sigint.watch().listen((_) => p.kill(ProcessSignal.sigint));
      final codigo = await p.exitCode;
      await s.cancel();
      final n = nota(codigo, i);
      if (mejor == null || n > mejor.$1) mejor = (n, i, codigo);
      // Solo merece la pena uno mayor si este no ha dado un cambio que sirva.
      if (codigo != 2) break;
    }
    exitCode = mejor!.$3;
    for (final (destino, ext) in [(parche, 'patch'), (medidas, 'json')]) {
      final f = File('${tmp.path}/${mejor.$2}.$ext');
      if (destino != null && f.existsSync()) f.copySync(destino);
    }
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

/// La conversación. Un solo lector de la entrada: las preguntas del agente se
/// contestan por el mismo sitio.
Future<void> _conversar(String? pedido, {required bool gpu, required bool conMemoria, required bool rapido}) async {
  final repo = await LocalRepo.open(Directory.current.path);
  final ajustes = AjustesConsola.leer();
  Future<MotorConsola> abrir(String? cual) async {
    final donde = cual ?? pedido ?? Platform.environment['ANTICRISTO_MODELO'] ?? ajustes.modelo ??
        AjustesConsola.carpetaDeLaApp()?.path;
    if (donde == null) {
      throw StateError('Falta el modelo. Dime dónde está: /modelo ruta/al/archivo.gguf');
    }
    final ruta = Directory(donde).existsSync()
        ? _elegir(Directory(donde), '', repo.files.names.length).first.modelo.ruta : donde;
    final m = await MotorLocal.abrir(ruta, gpu: gpu);
    report('Modelo · ${m.nombre} · ventana de ${m.modelo.nCtx} tokens');
    ajustes
      ..modelo = File(donde).absolute.path
      ..guardar();
    return m;
  }

  final consola = Consola(repo, SesionesConsola(Directory.current.resolveSymbolicLinksSync()),
      (t) => stdout.writeln(plain(t)), abrir,
      servidores: ajustes.servidores, conMemoria: conMemoria)
    ..aFondo = !rapido;
  void cursor() => stdin.hasTerminal ? stdout.write('› ') : null;
  final fin = Completer<void>();
  void acabar() => fin.isCompleted ? null : fin.complete();
  final senal = ProcessSignal.sigint.watch().listen((_) {
    if (!consola.parar()) acabar();
  });
  consola.presentar();
  cursor();
  // Sin terminal, las líneas llegan todas de golpe: van una detrás de otra.
  var cola = Future<void>.value();
  final entrada = stdin.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).listen((l) {
    Future<void> hacer() async {
      if (fin.isCompleted) return;
      if (!await consola.linea(l)) return acabar();
      if (!consola.trabajando) cursor();
    }

    stdin.hasTerminal ? unawaited(hacer()) : cola = cola.then((_) => hacer());
  }, onDone: () {
    consola.sinEntrada();
    unawaited(cola.whenComplete(acabar));
  });
  await fin.future;
  await senal.cancel();
  unawaited(entrada.cancel());
  await consola.cerrar();
}

Future<void> run(List<String> original) async {
  final args = [...original];
  // Sin orden, o con un modelo en su sitio: conversación.
  final sueltas = args.where((a) => !a.startsWith('--')).toList();
  if (abreConversacion(args)) {
    const conocidas = {'--gpu', '--rapido', '--sin-memoria'};
    if (args.any((a) => a.startsWith('--') && !conocidas.contains(a))) throw ArgumentError(usage);
    llamaConfigure(allowGpu: args.contains('--gpu'));
    return _conversar(sueltas.firstOrNull,
        gpu: args.contains('--gpu'),
        rapido: args.contains('--rapido'),
        conMemoria: !args.contains('--sin-memoria') && Platform.environment['ANTICRISTO_SIN_MEMORIA'] == null);
  }
  if (args.length > 2 && const {'task', 'plan', 'ask'}.contains(args.first) && Directory(args[1]).existsSync()) {
    return _automatico(args);
  }
  final conMemoria = !args.remove('--sin-memoria') && Platform.environment['ANTICRISTO_SIN_MEMORIA'] == null;
  final parche = _opcion(args, '--patch');
  final medidas = _opcion(args, '--stats');
  final gpu = args.remove('--gpu');
  final rapido = args.remove('--rapido');
  llamaConfigure(allowGpu: gpu);
  final continuar = args.first == 'resume';
  final action = continuar ? 'task' : args.first;
  if (args.length < (ordenesSueltas[args.first] ?? 999)) {
    throw ArgumentError(usage);
  }
  if (action == 'probe') {
    final info = await GgufFile.inspect(args[1]);
    final model = await LlamaModel.load(info.path,nCtx:2048,nThreads:2);
    try {
      final template = MotorLocal.plantillaDe(model.chatTemplate, info.path);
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
  final sesiones = SesionesConsola(Directory.current.resolveSymbolicLinksSync());
  final consola = Consola(repo, sesiones, report, (_) => throw StateError('sin uso'));
  if (continuar && !consola.abrirInterrumpida()) {
    throw StateError('No hay ninguna tarea interrumpida en este proyecto');
  }
  final sesion = consola.sesion;
  final goal = continuar ? sesion.interrumpida! : args.skip(2).join(' ').trim();
  if (continuar) report('Continúa · $goal');
  if (goal.isEmpty) throw ArgumentError(usage);
  final completa = action == 'task' || action == 'plan';
  final reloj = Stopwatch()..start();
  final motor = await MotorLocal.abrir(args[1],
      contexto: completa ? 8192 : 4096, hilos: action == 'parallel' ? 2 : null,
      gpu: gpu, penaliza: completa ? 1 : 1.1);
  final model = motor.modelo, policy = motor.policy;
  Future<String> generate(String s, String x, {int? maxTokens, double? temperatura}) =>
      motor.generar(s, x, maxTokens: maxTokens, temperatura: temperatura);
  if (gpu) report('Memoria (MB) · ${model.memoria}');
  ResultadoTarea? tarea;
  final second = SecondContext();
  var cancelled = false;
  final signal = ProcessSignal.sigint.watch().listen((_) {
    cancelled = true;
    repo.cancel();
    motor.parar();
    second.stop();
  });
  void anotarSesion() {
    if (sesion.titulo.isEmpty) sesion.titulo = ProjectTeam.clip(goal.split('\n').first, 60);
    if (sesion.dicho.isEmpty) sesion.dicho.add((true, goal));
    sesiones.guardar(sesion, repo);
  }

  try {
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
    var adelantado = false; // el parche de --patch ya se escribió a mitad
    if (action == 'task' || action == 'plan') {
      if (action == 'task') sesion.interrumpida = goal;
      void registro(String t) {
        report(t);
        if (action == 'task') anotarSesion();
      }

      agente = TareaCode(repo, policy, generate, registro, stopped,
          conMemoria: conMemoria, medidor: motor.medidor, guiado: motor.guiado, varios: motor.varios)
        ..aFondo = !rapido
        // Desde que pasa las pruebas hay algo que revisar, aunque se corte luego.
        ..alPasar = () {
          if (parche == null) return;
          File(parche).writeAsStringSync(repo.parche());
          adelantado = true;
        };
      tarea = await agente.ejecutar(
          goal, action == 'plan' ? ModoCode.planificar : ModoCode.programar, continua: continuar);
      report(tarea.respuesta);
      tarea.evidencia.forEach(report);
      verified = tarea.verificado;
      if (action == 'task') {
        // Se conserva hasta que se guarde o la persona lo descarte.
        if (!cancelled) sesion.interrumpida = null;
        anotarSesion();
        if (cancelled) report('Interrumpida. Sigue con: intelligence-code resume <modelo.gguf>');
      }
    } else if (action == 'parallel') {
      await second.open(motor.ruta, motor.plantilla);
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
    if (parche != null) {
      if (files.conCambios) {
        File(parche).writeAsStringSync(repo.parche());
      } else if (adelantado) {
        File(parche).deleteSync();
      }
    }
    if (medidas != null) {
      File(medidas).writeAsStringSync(jsonEncode({
        'modelo': motor.nombre,
        'motor': llamaCppBuild(),
        'verificado': verified,
        'duda': tarea?.duda ?? pasan,
        'sinProbar': agente?.sinProbar,
        'cancelado': cancelled,
        'concursos': agente?.concursos,
        'segundos': reloj.elapsedMilliseconds / 1000,
        'cargaMs': motor.cargaMs,
        'llamadas': motor.cuenta.llamadas,
        'tokensGenerados': motor.cuenta.tokens,
        'tokensPorCopia': motor.cuenta.copiados,
        'tokensPromptReutilizados': motor.cuenta.reusados,
        'tokPorSegundo': motor.cuenta.ritmo,
        'prefillMs': motor.cuenta.prefillMs,
        'caracteresPrompt': motor.cuenta.letras,
        'ramMaxMb': _memoriaMaxMb(),
        'memoria': model.memoria,
        'modificados': files.modified.toList(),
        'creados': files.created.toList(),
        'borrados': files.deleted.toList(),
        'faltan': tarea?.faltan,
        'pedidos': tarea?.pedidos,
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
    if (!verified && !duda || !files.conCambios) {
      report('No hay un cambio verificado para guardar.');
      exitCode = 2;
      return;
    }
    stdout.write(plain(repo.parche()));
    if (duda) {
      // Para un guion no es un éxito, pero tampoco lo mismo que no tener nada.
      exitCode = 3;
      report('Las pruebas pasan, pero el encargo no está comprobado del todo. Revísalo tú.');
    }
    if (!stdin.hasTerminal || !stdout.hasTerminal) {
      if (action == 'task') report('Para revisarlo y guardarlo: intelligence-code y /sesiones 1');
      return;
    }
    final borrados = [for (final c in repo.cambios) if (c.tipo == TipoCambio.borrado) c.ruta];
    if (borrados.isNotEmpty) report('Se borran de tu proyecto: ${borrados.join(', ')}');
    report('Escribe GUARDAR para aplicar esta revisión, o DESCARTAR para tirarla. Intro la deja para luego.');
    final answer = await stdin.transform(utf8.decoder).transform(const LineSplitter()).firstWhere((_) => true, orElse: () => '');
    if (cancelled) return;
    if (answer == 'DESCARTAR') {
      sesiones.borrar(sesion);
      return;
    }
    if (answer != 'GUARDAR') return report('Sigue ahí: intelligence-code y /sesiones 1');
    try {
      final (:ajenos, escrito: _) = await guardarCopia(repo, comprobado: true, alTraer: () {});
      if (ajenos.isNotEmpty) report('Habían cambiado fuera y ya están al día: ${ajenos.join(', ')}');
    } catch (_) {
      report('No se ha guardado, pero no se pierde: intelligence-code y /sesiones 1');
      rethrow;
    }
    sesiones.borrar(sesion);
    exitCode = 0;
    report('Cambios guardados. Sin commit ni push.');
  } finally {
    await signal.cancel();
    await second.close();
    await motor.cerrar();
  }
}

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
  final plantilla = MotorLocal.plantillaDe(model.chatTemplate, ruta);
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
                  stops: [...allStopSequences, ...o.stop],
                  chat: o.nativa == null ? null : LlamaChat(o.nativa!.peticion, stops: o.stop));
              o.nativa?.anotar(model.lastChat);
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
