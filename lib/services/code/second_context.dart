import 'dart:io';
import 'package:vierordt_llm/vierordt_llm.dart';
import '../chat_template.dart';
import '../gguf_file.dart';
import '../prompt_builder.dart';

bool get parallelAvailable => Platform.isLinux;

class SecondContext {
  LlamaModel? _model;
  late ChatTemplate _template;

  Future<void> open(String path, ChatTemplate template) async {
    final file = await GgufFile.inspect(path);
    final info = await File('/proc/meminfo').readAsString();
    final available = int.tryParse(RegExp(r'MemAvailable:\s+(\d+)').firstMatch(info)?[1] ?? '') ?? 0;
    if (available * 1024 < file.bytes + 1536 * 1024 * 1024) {
      throw StateError('Memoria disponible insuficiente para dos contextos. Usa Equipo local.');
    }
    _template = template;
    _model = await LlamaModel.load(file.path,nCtx:4096,nThreads:2);
  }

  Future<String> generate(String system, String input) {
    final prompt = const PromptBuilder().build(systemPrompt:system,
        history:const [],userMessage:input,template:_template);
    return _model!.generate(prompt, sampling:const LlamaSampling(
        temperature:0,nPredict:768),stops:allStopSequences).join();
  }

  void stop() => _model?.stop();
  Future<void> close() async {
    await _model?.dispose();
    _model = null;
  }
}
