import '../chat_template.dart';

bool get parallelAvailable => false;

class SecondContext {
  Future<void> open(String path, ChatTemplate template) async =>
      throw UnsupportedError('Se requiere Linux');
  Future<String> generate(String system,String input) async =>
      throw UnsupportedError('Se requiere Linux');
  void stop() {}
  Future<void> close() async {}
}
