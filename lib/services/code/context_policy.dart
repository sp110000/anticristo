import 'dart:math' as math;

/// One window for the engine, chat and tools. Character counts are estimates.
class ContextPolicy {
  final int tokens;

  /// Tope de letras de documentos. En un teléfono leer es lento: más texto
  /// tarda minutos en dar la primera palabra, aunque quepa.
  final int maxDocuments;
  const ContextPolicy(this.tokens, {this.maxDocuments = 24000});

  /// Con [bytes] y [kvPorToken] del modelo, la mayor ventana que cabe en la
  /// memoria del equipo; sin ellos, por tramos.
  static int elegir(String? platform, int? ramMb, {int? bytes, int? kvPorToken}) {
    final movil = platform == 'android' || platform == 'ios';
    final escritorio = platform == 'linux' || platform == 'windows' || platform == 'macos';
    // Firefox y Safari no dicen la memoria: si el modelo es pequeño, 4096 cuesta
    // unos 60 MB más y con 2048 Code casi no ve el proyecto.
    if (platform == 'web' && bytes != null && kvPorToken != null &&
        bytes < 1600 << 20 && kvPorToken * 2048 <= 100 << 20) {
      return math.max(4096, window(platform, ramMb));
    }
    if (ramMb == null || bytes == null || kvPorToken == null || !movil && !escritorio) {
      return window(platform, ramMb);
    }
    // Un teléfono cierra antes las apps que gastan mucho.
    final libre = ramMb * (movil ? 0.5 : 0.75) - 350 - bytes / (1 << 20);
    for (var n = movil ? 8192 : 32768; n > 2048; n ~/= 2) {
      if (kvPorToken * n / (1 << 20) <= libre) return n;
    }
    return 2048;
  }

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
      math.min(tokens <= 2048 ? 2000 : maxDocuments, available * 2 ~/ 3);
}
