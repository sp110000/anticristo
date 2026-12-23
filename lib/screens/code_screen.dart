import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../services/code/browser_project.dart';
import 'package:flutter/services.dart';

import '../services/code/code_agent.dart';
import '../services/chat_template.dart';
import '../services/code/parallel_repair.dart';
import '../services/code/second_context_stub.dart'
    if (dart.library.io) '../services/code/second_context.dart';
import '../services/code/repository.dart';
import '../services/code/context_policy.dart';
import '../services/model_manager.dart';
import '../services/uso_modelo.dart';
import '../services/code/project_team.dart';
import '../services/rag_service.dart';
import '../services/prompt_builder.dart';

class CodeScreen extends StatefulWidget {
  const CodeScreen({super.key});

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  CodeWorkspace files = CodeWorkspace();
  LocalRepo? repo;
  bool verified = false;
  ProjectIndex index = ProjectIndex();
  String filter = '';
  String mapFilter = '';
  String? check;
  bool get locked => busy || picking;

  Future<void> openWeb({bool folder = false, bool example = false}) async {
    setState(() => picking = true);
    try {
      final project = example ? BrowserProject.example() : await BrowserProject.pick(folder);
      if (project == null || !mounted) return;
      setState(() {
        repo = project;
        files = project.files;
        index = ProjectIndex();
        filter = '';
        teamMode = false;
        events.clear();
        verified = false;
        check = null;
        stopped = false;
        task.text = example ? 'Corrige la suma en src/suma.js y verifica las pruebas.' : '';
      });
    } catch (e) {
      log('No se pudo abrir el proyecto: $e');
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> closeProject() async {
    if (files.modified.isNotEmpty) {
      final ok = await showDialog<bool>(context: context, builder: (ctx) =>
        AlertDialog(title: const Text('¿Cerrar el proyecto?'),
          content: const Text('Se perderán los cambios que no hayas ${kIsWeb ? 'exportado' : 'guardado o copiado'}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx,false),child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx,true),child: const Text('Cerrar')),
          ]));
      if (!mounted || ok != true) return;
    }
    setState(() {
      files = CodeWorkspace();
      repo = null;
      checkpoint = null;
      index = ProjectIndex();
      events.clear();
      check = null;
      task.clear();
      // Nada del proyecto anterior puede llegar al siguiente: `saved` acabaría
      // en un commit y `verified` permitiría guardar sin probar.
      saved.clear();
      verified = false;
      teamMode = false;
      parallel = false;
      useMemory = false;
      memory = '';
      lastGoal = '';
      filter = '';
      mapFilter = '';
    });
  }

  Future<void> edit(BrowserProject project, String name) async {
    final before = files.contents(name);
    var draft = before;
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      AlertDialog(title: Text(name), insetPadding: const EdgeInsets.all(12),
        content: SizedBox(width: 720, child: TextFormField(
          initialValue: before, onChanged: (s) => draft = s,
          readOnly: !project.editable(name), autocorrect: false,
          enableSuggestions: false, minLines: 4, maxLines: 18,
          style: const TextStyle(fontFamily:'monospace',fontSize:14))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx,false),child: const Text('Cerrar')),
          if (project.editable(name))
            FilledButton(onPressed: () => Navigator.pop(ctx,true),
              child: const Text('Actualizar copia')),
        ]));
    if (mounted && ok == true && draft != before) {
      try {
        project.edit(name,draft);
        setState(() {verified=false; check=null;});
      } catch (e) {log('$e');}
    }
  }

  Future<void> checkWeb(LocalRepo project) async {
    setState(() {busy=true; stopped=false; verified=false; check=null;});
    try {
      final result = await project.test();
      if (!mounted) return;
      verified = result.passed && !stopped;
      check = '${verified ? "Pruebas correctas" : "Pruebas fallidas"} · ${result.output}';
      log(check!);
    } catch (e) {
      log('Error de pruebas: $e');
    } finally {
      if (mounted) setState(() => busy=false);
    }
  }

  Future<void> loadGguf() async {
    final state = context.read<AppState>();
    setState(() => picking = true);
    try {
      await state.pickAndLoadModel(onError: log);
    } catch (e) {log('$e');}
    finally {if (mounted) setState(() => picking=false);}
  }

  Widget webPanel(BrowserProject? project) {
    final ready = manager.isModelReady(ModelId.general);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      OutlinedButton.icon(onPressed: locked ? null : loadGguf,
        icon: const Icon(Icons.memory),
        label: Text(ready ? 'Modelo local activo · Cambiar GGUF' : 'Cargar modelo GGUF')),
      if (project == null) ...[
        const SizedBox(height: 16),
        Text('Abre tu proyecto',style: Theme.of(context).textTheme.titleLarge),
        const Text('Selecciona una carpeta o archivos de texto. Las copias se mantienen en este navegador. Hasta 400 archivos, 200 KB por archivo y 8 MB en total.'),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: locked ? null : () => openWeb(folder:true),
          icon: const Icon(Icons.folder_open), label: const Text('Abrir carpeta')),
        OutlinedButton(onPressed: locked ? null : () => openWeb(),
          child: const Text('Seleccionar archivos')),
        TextButton.icon(onPressed: locked ? null : () => openWeb(example:true),
          icon: const Icon(Icons.science_outlined), label: const Text('Probar ejemplo sin modelo')),
      ] else ...[
        Row(children: [
          Expanded(child: Text('${files.names.length} archivos · ${files.modified.length} modificados')),
          IconButton(tooltip:'Cerrar proyecto',onPressed: locked ? null : closeProject,
            icon: const Icon(Icons.close)),
        ]),
        const Text('Pulsa un archivo para abrirlo. Exporta antes de recargar. El ZIP contiene solo las fuentes importadas.'),
        Wrap(spacing: 8, children: [
          OutlinedButton(onPressed: locked ? null : () => project.export(false),
            child: const Text('Descargar ZIP')),
          OutlinedButton(onPressed: locked || files.modified.isEmpty ? null : () => project.export(true),
            child: const Text('Parche Git')),
        ]),
        ExpansionTile(title: const Text('Archivos del proyecto'), initiallyExpanded: files.names.length <= 4,
          children: [
            if (files.names.length > 4)
              TextField(decoration: const InputDecoration(hintText:'Filtrar por ruta'),
                onChanged: (s) => setState(() => filter = s.toLowerCase())),
            ConstrainedBox(constraints: const BoxConstraints(maxHeight:250),
              child: ListView(shrinkWrap:true,primary:false, children:[
                for(final name in files.names.where((n) => n.toLowerCase().contains(filter)))
                  ListTile(dense:true, title:Text(name),
                    leading: Icon(files.modified.contains(name) ? Icons.edit : Icons.description_outlined),
                    onTap: locked ? null : () => edit(project,name),
                    trailing: files.modified.contains(name) ? IconButton(
                      tooltip:'Restaurar original',icon: const Icon(Icons.undo),
                      onPressed: locked ? null : () => setState(() {
                        project.edit(name,project.original(name)); check=null; verified=false;
                      })) : null),
              ])),
          ]),
        if (files.names.contains('src/suma.js') && files.names.contains('test/suma.test.js') &&
            project.original('src/suma.js') == 'module.exports = (a, b) => a - b;\n')
          const Text('Ejemplo · Ejecuta las pruebas, abre src/suma.js, cambia a - b por a + b y vuelve a probar.'),
        if (project.canTest) ...[
          FilledButton.icon(onPressed: locked ? null : () => checkWeb(project),
            icon: const Icon(Icons.play_arrow),label: const Text('Ejecutar pruebas')),
          if(check != null) SelectableText(check!),
        ],
        const Text('Pruebas locales de JavaScript síncrono con QuickJS. Usa .test.js o .test.cjs, require y assert. Sin Node completo, red ni acceso al disco.'),
        SwitchListTile(title:const Text('Equipo local'),
          subtitle:const Text('Planificar, editar y revisar con tu GGUF'),
          value:teamMode, onChanged: locked ? null : (v) => setState(() => teamMode=v)),
      ],
      if (picking) const LinearProgressIndicator(),
      const SizedBox(height:12),
    ]);
  }
  bool teamMode = false;
  bool parallel = false;
  ChatTemplate? overrideTemplate;
  final second = SecondContext();
  bool useMemory = false;
  String memory = '';
  String lastGoal = '';

  Future<void> memoryAction({bool clear = false}) async {
    try {
      if (clear) await repo!.forget();
      final value = await repo!.recall();
      if (mounted) setState(() => memory = value);
    } catch (e) {
      log('Memoria local no disponible: $e');
    }
  }
  final saved = <String, String>{};

  Future<void> commitChanges() async {
    final git = repo!.git!;
    setState(() => busy = true);
    try {
      final patch = await git.diff(saved.keys.toList());
      if (!mounted || patch.isEmpty) return;
      final ok = await showDialog<bool>(context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirmar commit local'),
          content: SingleChildScrollView(child: SelectableText(patch)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Crear commit')),
          ],
        ));
      if (!mounted || ok != true) return;
      final hash = await git.commit(saved);
      saved.clear();
      log('Commit local $hash. Cierra el proyecto y vuelve a abrirlo para otro commit.');
    } catch (e) {
      log('Git: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseRepo() async {
    setState(() => picking = true);
    try {
      final path = await FilePicker.getDirectoryPath();
      if (path == null || !mounted) return;
      final selected = await LocalRepo.open(path);
      if (!mounted) return;
      setState(() {
        repo = selected;
        files = selected.files;
        index = ProjectIndex();
        events
          ..clear()
          ..addAll(selected.avisos);
      });
    } catch (e) {
      log('Error: $e');
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> save() async {
    final project = repo;
    if (project == null || !verified || busy) return;
    setState(() => busy = true);
    try {
      for (final name in files.modified) {
        if (!await review(name, project.original(name), files.contents(name))) {
          log('Guardado cancelado. No se escribió ningún archivo.');
          return;
        }
      }
      if (stopped || !mounted) return;
      final updates = {for (final n in files.modified) n: files.contents(n)};
      await project.save();
      checkpoint = null;
      saved.addAll(updates);
      verified = false;
      log('Cambios guardados en el repositorio.');
      if (teamMode && !parallel && useMemory) {
        try {
          await project.remember('$lastGoal · ${updates.keys.join(', ')}');
          await memoryAction();
        } catch (e) {
          log('No se pudo guardar el resumen: $e');
        }
      }
    } catch (e) {
      log('Error: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  final task = TextEditingController();
  final manager = ModelManager.instance;
  final events = <String>[];
  StreamIterator<String>? tokens;
  bool busy = false;
  bool stopped = false;
  bool picking = false;

  @override
  void dispose() {
    stopped = true;
    second.stop();
    repo?.cancel();
    tokens?.cancel();
    task.dispose();
    super.dispose();
  }

  void log(String value) {
    if (mounted) setState(() => events.add(value));
  }

  Future<void> pick() async {
    setState(() => picking = true);
    try {
      final result = await FilePicker.pickFiles(
          allowMultiple: true, withReadStream: true, withData: false);
      if (result == null || !mounted) return;
      for (final file in result.files) {
        if (file.size > 200000 || files.names.length >= 20) {
          log('Omitido por tamaño o cantidad: ${file.name}');
          continue;
        }
        final bytes = <int>[];
        if (file.readStream != null) {
          await for (final chunk in file.readStream!) {
            if (bytes.length + chunk.length > 200000) {
              throw const FormatException('Archivo demasiado grande');
            }
            bytes.addAll(chunk);
          }
        } else if (file.bytes != null) {
          bytes.addAll(file.bytes!);
        } else {
          log('No se pudo leer ${file.name}');
          continue;
        }
        if (!mounted) return;
        files.add(file.name, utf8.decode(bytes));
        log('Copia local · ${file.name}');
      }
    } catch (e) {
      log('Importación interrumpida: $e');
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<bool> review(String name, String before, String after) async {
    if (stopped || !mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(repo == null ? 'Editar copia de $name' : 'Guardar en disco · $name'),
        content: SingleChildScrollView(
          child: SelectableText('ANTES\n$before\n\nDESPUÉS\n$after')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Rechazar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text(repo == null ? 'Aplicar a la copia' : 'Aprobar archivo')),
        ],
      ),
    );
    return mounted && !stopped && ok == true;
  }

  Future<String> generate(String system, String input) async {
    const id = ModelId.general;
    final ctx = await manager.getContext(id);
    if (stopped) return '';
    if (ctx == null) throw StateError('Carga un GGUF en el chat.');
    manager.markUsed(id);
    final prompt = const PromptBuilder().build(
        systemPrompt: system, history: const [], userMessage: input,
        template: overrideTemplate ?? manager.activeTemplate);
    final stream = StreamIterator(manager.generateStream(
        contextId: ctx, prompt: prompt, usuario: UsuarioModelo.code));
    tokens = stream;
    final output = StringBuffer();
    try {
      while (!stopped && await stream.moveNext()) {
        output.write(stream.current);
        if (output.length > 16000) throw StateError('Salida demasiado larga');
      }
      return output.toString();
    } finally {
      tokens = null;
      await stream.cancel();
    }
  }

  Map<String,String>? checkpoint;

  void rewind() {
    final snapshot = checkpoint;
    final project = repo;
    if (locked || snapshot == null || project == null) return;
    setState(() {
      for (final e in snapshot.entries) {
        files.updateCopy(e.key, e.value, project.original(e.key));
      }
      verified = false;
      check = null;
      checkpoint = null;
      events.add('Copia restaurada al inicio de la tarea. Vuelve a ejecutar las pruebas.');
    });
  }

  Future<void> inspectGit(String command) async {
    setState(() => busy = true);
    try {
      final output = await repo!.git!.inspect(command);
      log('git $command · disco\n$output');
    } catch (e) {
      log('Git · $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> run() async {
    final goal = task.text.trim();
    if (goal.isEmpty || busy || picking) return;
    // Reservado hasta el final de la tarea, también mientras corren las pruebas.
    if (!manager.uso.ocupar(UsuarioModelo.code)) {
      log(manager.uso.impedimento(null)!);
      return;
    }
    setState(() {
      events.clear();
      busy = true;
      stopped = false;
      verified = false;
    });
    try {
      check = null;
      if (kIsWeb && !manager.isModelReady(ModelId.general)) {
        log('Carga un GGUF para usar el agente. Puedes editar y probar sin modelo.');
        return;
      }
      if (repo != null) {
        checkpoint = {for (final n in files.names) n: files.contents(n)};
      }
      lastGoal = goal;
      final project = repo;
      if (project != null && teamMode) {
        log('Indexando símbolos y rutas…');
        final rag = RagService.instance;
        List<String> paths;
        try {
          paths = await index.rank(files, goal, stopped: () => stopped,
              encode: rag.isOnnxActive ? rag.encodeCode : null);
        } catch (_) {
          log('Búsqueda por símbolos sin vectores.');
          paths = await index.rank(files, goal, stopped: () => stopped);
        }
        if (stopped) return;
        if (parallel && parallelAvailable && project.canTest) {
          final path = manager.activeLocator;
          if (path == null || !manager.isModelReady(ModelId.general)) {
            throw StateError('Carga un GGUF local antes de iniciar el equipo');
          }
          try {
            await second.open(path,overrideTemplate ?? manager.activeTemplate);
            if (stopped) return;
            verified = await ParallelRepair(files,[generate,second.generate],project.test,
                project.editable,() => stopped,log).run(goal,paths);
          } finally {
            await second.close();
          }
          return;
        }
        final team = ProjectTeam(files, ContextPolicy(manager.contextSize),
            generate, log, () => stopped, inspect: project.git?.inspect);
        verified = await team.run(goal, paths, useMemory ? memory : '',
            project.canTest ? (name, old, next) async => !stopped && project.editable(name)
                : review, project.canTest ? project.test : null);
        if (!verified) log('Sin verificación. Guardado bloqueado.');
        return;
      }
      final agent = CodeAgent(files, ContextPolicy(manager.contextSize),
          inspect: project?.git?.inspect,
          runTests: project != null && project.canTest ? project.test : null);
      log(await agent.run(goal, generate: generate,
          review: project == null || !project.canTest ? review : (name, old, next) async =>
              !stopped && project.editable(name),
          log: log, cancelled: () => stopped));
      verified = !stopped && agent.verified;
      if (repo != null && !verified) log('Sin verificación. Guardado bloqueado.');
    } catch (e) {
      log(stopped ? 'Cancelado' : 'No se completó la tarea: $e');
    } finally {
      manager.uso.liberar(UsuarioModelo.code);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Anticristo Code')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      if (parallel && teamMode)
        const Text('GGUF local · 2 agentes · 3 rondas · hasta 48 combinaciones en suites rápidas')
      else Text('GGUF local · ${manager.contextSize} tokens · máximo ${teamMode && repo != null ? 48 : repo?.canTest == true ? 16 : 8} pasos'),
      if (manager.isModelReady(ModelId.general))
        DropdownButton<String>(isExpanded:true, value:overrideTemplate?.name ?? 'auto',
          items:[
            DropdownMenuItem(value:'auto',child:Text('Plantilla automática · ${manager.activeTemplate.name}')),
            for (final t in ChatTemplate.values)
              DropdownMenuItem(value:t.name,child:Text('Plantilla · ${t.name}')),
          ], onChanged:locked ? null : (v) => setState(() {
            overrideTemplate = v == 'auto' || v == null ? null : ChatTemplate.values.byName(v);
          })),
      if (kIsWeb) webPanel(repo as BrowserProject?) else ...[
      OutlinedButton.icon(onPressed: locked ? null : loadGguf,
        icon: const Icon(Icons.memory), label: const Text('Cargar modelo GGUF')),
      if (LocalRepo.supported && files.names.isEmpty)
        OutlinedButton.icon(onPressed: busy || picking ? null : chooseRepo,
          icon: const Icon(Icons.folder), label: const Text('Abrir repositorio')),
      if (files.names.isNotEmpty)
        OutlinedButton.icon(onPressed: locked ? null : closeProject,
          icon: const Icon(Icons.close), label: const Text('Cerrar proyecto')),
      if (repo != null) ...[
        SwitchListTile(title: const Text('Equipo local'),
          subtitle: const Text('Planificación, edición y revisión con el mismo GGUF'),
          value: teamMode, onChanged: busy ? null : (v) => setState(() => teamMode = v)),
        if (teamMode && repo!.canTest) ...[
          if (parallelAvailable)
            SwitchListTile(title: const Text('Dos agentes en paralelo'),
              subtitle: const Text('Dos contextos locales, hasta seis archivos y tres rondas. Requiere RAM adicional.'),
              value: parallel, onChanged: locked ? null : (v) => setState(() => parallel = v)),
          if (!parallel) SwitchListTile(title: const Text('Memoria del proyecto'),
            subtitle: const Text('Guarda localmente las últimas cinco tareas y rutas aprobadas'),
            value: useMemory, onChanged: busy ? null : (v) {
              setState(() => useMemory = v);
              if (v) memoryAction();
            }),
          if (!parallel && useMemory && memory.isNotEmpty) ...[
            Text(memory),
            TextButton(onPressed: busy ? null : () => memoryAction(clear: true),
                child: const Text('Borrar memoria')),
          ],
        ],
        if (!repo!.canTest)
          const Text('Revisa y copia las ediciones. Las pruebas, Git y el guardado directo requieren Linux y una suite compatible.')
        else
        Text('${repo!.suite} · ${files.names.length} archivos. Al ejecutar se prueban '
          'copias locales sin red con Bubblewrap. Usa proyectos de confianza. '
          'Los cambios solo se guardan tras tu revisión.'),
        if (repo!.canTest)
          OutlinedButton.icon(onPressed: locked ? null : () => checkWeb(repo!),
            icon: const Icon(Icons.play_arrow), label: const Text('Ejecutar pruebas')),
        if (repo!.git != null)
          Wrap(spacing: 8, children: [
            for (final command in ['status','diff','log'])
              OutlinedButton(onPressed: locked ? null : () => inspectGit(command),
                child: Text('git $command')),
          ]),
        if (repo!.git != null) Text('Git · ${repo!.git!.head.substring(0, 8)}'),
        if (repo!.git != null && saved.isNotEmpty && files.modified.isEmpty)
          OutlinedButton(onPressed: busy ? null : commitChanges,
            child: const Text('Ver diff y crear commit local')),
        if (verified && files.modified.isNotEmpty)
          FilledButton(onPressed: busy ? null : save,
            child: const Text('Revisar y guardar en disco')),
      ] else ...[
      const SizedBox(height: 8),
      const Text('Selecciona hasta 20 archivos UTF-8 de 200 KB. Solo se editan '
          'copias en memoria. Copia los cambios antes de salir.'),
      OutlinedButton.icon(onPressed: busy || picking ? null : pick,
          icon: const Icon(Icons.folder_open), label: const Text('Añadir archivos')),
      ],
      for (final name in files.names.where((n) => repo == null || files.modified.contains(n)))
        ListTile(title: Text(name),
          subtitle: files.modified.contains(name) ? const Text('Modificado') : null,
          trailing: IconButton(icon: const Icon(Icons.copy), tooltip: 'Copiar contenido',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: files.contents(name)));
              log('Copiado · $name');
            })),
      ],
      if (!kIsWeb || repo != null) ...[
      if (repo != null) ...[
        if (checkpoint != null)
          TextButton.icon(onPressed: locked ? null : rewind,
              icon: const Icon(Icons.restore), label: const Text('Deshacer última tarea en la copia')),
        ExpansionTile(title: const Text('Mapa del proyecto'),
          subtitle: const Text('Símbolos, dependencias y archivos que los usan'),
          children: [
            TextField(decoration: const InputDecoration(hintText: 'Buscar archivo'),
              onChanged: (s) => setState(() => mapFilter = s.toLowerCase())),
            for (final n in files.names.where((n) => n.toLowerCase().contains(mapFilter)).take(15))
              ListTile(dense:true, title:Text(n), onTap: () {
                final info = files.graph.describe(n);
                showDialog<void>(context: context, builder: (ctx) => AlertDialog(
                  title: Text(n), content: SingleChildScrollView(child: SelectableText(
                    const JsonEncoder.withIndent('  ').convert(jsonDecode(info)))),
                  actions:[TextButton(onPressed: () => Navigator.pop(ctx), child:const Text('Cerrar'))]));
              }),
          ]),
      ],
      TextField(controller: task, enabled: !busy, minLines: 2, maxLines: 6,
          decoration: const InputDecoration(labelText: 'Tarea de programación')),
      if (busy) ...[
        const LinearProgressIndicator(),
        TextButton(onPressed: () {
          stopped = true;
          second.stop();
          repo?.cancel();
          tokens?.cancel();
        }, child: const Text('Detener')),
      ] else
        FilledButton(onPressed: picking ? null : run, child: const Text('Ejecutar agente')),
      ],
      for (final event in events.reversed)
        Padding(padding: const EdgeInsets.only(top: 10), child: SelectableText(event)),
    ])),
  );
}
