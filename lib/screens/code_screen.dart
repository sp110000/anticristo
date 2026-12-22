import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/code/code_agent.dart';
import '../services/code/context_policy.dart';
import '../services/model_manager.dart';
import '../services/prompt_builder.dart';

class CodeScreen extends StatefulWidget {
  const CodeScreen({super.key});

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  final files = CodeWorkspace();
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
        title: Text('Editar copia de $name'),
        content: SingleChildScrollView(
          child: SelectableText('ANTES\n$before\n\nDESPUÉS\n$after')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Rechazar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Aplicar a la copia')),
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
        template: manager.activeTemplate);
    final stream = StreamIterator(manager.generateStream(
        contextId: ctx, prompt: prompt));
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

  Future<void> run() async {
    final goal = task.text.trim();
    if (goal.isEmpty || busy || picking) return;
    setState(() {
      events.clear();
      busy = true;
      stopped = false;
    });
    try {
      final agent = CodeAgent(files, ContextPolicy(manager.contextSize));
      log(await agent.run(goal, generate: generate, review: review,
          log: log, cancelled: () => stopped));
    } catch (e) {
      log(stopped ? 'Cancelado' : 'No se completó la tarea: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Anticristo Code')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      Text('GGUF local · ${manager.contextSize} tokens · máximo 8 pasos'),
      const SizedBox(height: 8),
      const Text('Selecciona hasta 20 archivos UTF-8 de 200 KB. Solo se editan '
          'copias en memoria. Copia los cambios antes de salir.'),
      OutlinedButton.icon(onPressed: busy || picking ? null : pick,
          icon: const Icon(Icons.folder_open), label: const Text('Añadir archivos')),
      for (final name in files.names)
        ListTile(title: Text(name),
          subtitle: files.modified.contains(name) ? const Text('Modificado') : null,
          trailing: IconButton(icon: const Icon(Icons.copy), tooltip: 'Copiar contenido',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: files.contents(name)));
              log('Copiado · $name');
            })),
      TextField(controller: task, enabled: !busy, minLines: 2, maxLines: 6,
          decoration: const InputDecoration(labelText: 'Tarea de programación')),
      if (busy) ...[
        const LinearProgressIndicator(),
        TextButton(onPressed: () {
          stopped = true;
          tokens?.cancel();
        }, child: const Text('Detener')),
      ] else
        FilledButton(onPressed: picking ? null : run, child: const Text('Ejecutar')),
      for (final event in events)
        Padding(padding: const EdgeInsets.only(top: 10), child: SelectableText(event)),
    ])),
  );
}
