import 'dart:math' as math;

/// One window for the engine, chat and tools. Character counts are estimates.
class ContextPolicy {
  final int tokens;
  const ContextPolicy(this.tokens);

  static int window(String? platform, int? ramMb) {
    final ram = ramMb ?? 0;
    if (platform == 'linux' || platform == 'windows') {
      if (ram >= 30000) return 32768;
      if (ram >= 15000) return 16384;
      return ram >= 7500 ? 8192 : 4096;
    }
    if (platform == 'android' && ram >= 15000) return 8192;
    return ram >= 7500 ? 4096 : 2048;
  }

  // Reserve space for template markers and completion.
  int get inputChars => (tokens - (tokens <= 2048 ? 512 : 1024) - 128) * 3;
  int remaining(String system, String question) =>
      math.max(0, inputChars - system.length - question.length);
  int documents(int available) =>
      math.min(tokens <= 2048 ? 2000 : 24000, available * 2 ~/ 3);
}
