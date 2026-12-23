import 'code_agent.dart';
import 'repository_stub.dart'
    if (dart.library.io) 'repository_io.dart' as platform;

abstract class LocalRepo {
  static bool get supported => platform.supported;
  static Future<LocalRepo> open(String root) => platform.open(root);
  CodeWorkspace get files;

  /// Qué no está disponible en este proyecto y por qué (vacío si nada falta).
  List<String> get avisos;
  String get suite;
  bool get canTest;
  Future<String> recall();
  Future<void> remember(String summary);
  Future<void> forget();
  GitSession? get git;
  bool editable(String name);
  String original(String name);
  Future<TestResult> test();
  Future<void> save();
  void cancel();
}

abstract class GitSession {
  String get head;
  Future<String> status();
  Future<String> inspect(String command);
  Future<String> diff(List<String> paths);
  Future<String> commit(Map<String, String> expected);
}
