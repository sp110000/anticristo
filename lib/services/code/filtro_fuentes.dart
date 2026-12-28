// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/filtro_fuentes.dart
//
// Qué ficheros de una carpeta o un ZIP entran en Code: fuentes de texto, sin
// secretos, sin carpetas generadas y sin lo que el propio proyecto ignora
// (`.gitignore`). Un modelo nunca ve lo que se descarta aquí.

import 'package:path/path.dart' as p;

const int maxArchivosProyecto = 5000;
const int maxBytesArchivo = 200000;
const int maxBytesProyecto = 40000000;

/// En escritorio se conserva el resto en disco. Lo que no entra en el índice se
/// copia igualmente para las pruebas, pero el modelo no lo ve.
const int maxArchivosEscritorio = 5000;
const int maxBytesEscritorio = 40000000;

/// Imágenes, fuentes y sonidos de un proyecto en memoria.
const int maxBytesRecurso = 4000000;
const int maxBytesRecursos = 30000000;

/// Un `package-lock.json` real pasa de 1 MB.
const int maxBytesBloqueo = 8000000;

class FiltroFuentes {
  static final _revisar = RegExp(
      r'^\.github/workflows/[^/]+\.ya?ml$|'
      r'^(?!.*(^|/)(node_modules|vendor|venv|build)/)([^.][^/]*/)*'
      r'(pubspec\.lock|package-lock\.json|yarn\.lock|poetry\.lock|uv\.lock)$');

  /// Lo que la revisión de seguridad lee aunque no sea una fuente de Code.
  static bool paraRevisar(String ruta) => _revisar.hasMatch(ruta);

  static final _recurso = RegExp(
      r'\.(png|jpe?g|gif|webp|bmp|ico|avif|mp[34]|m4a|wav|ogg|webm|ttf|otf|woff2?|wasm)$',
      caseSensitive: false);
  static bool esRecurso(String ruta) => _recurso.hasMatch(ruta);

  /// Se abre cualquier archivo de texto, sea del lenguaje que sea; esto solo
  /// descarta lo que nunca es una fuente. Lo binario que no esté aquí se
  /// detecta después por su contenido.
  static final _noFuente = RegExp(
      r'\.(png|jpe?g|gif|webp|bmp|ico|icns|tiff?|psd|avif|heic|mp[34]|m4[av]|wav|ogg|flac|'
      r'webm|mov|avi|mkv|pdf|docx?|xlsx?|pptx?|od[tsp]|zip|gz|tgz|bz2|xz|zst|7z|rar|jar|war|'
      r'aar|apk|aab|ipa|exe|dll|so|dylib|a|o|obj|lib|class|pyc|wasm|bin|dat|db|sqlite3?|'
      r'gguf|onnx|safetensors|pt|npy|ttf|otf|woff2?|eot|lock|log|map|sum|snap|'
      r'min\.js|min\.css|g\.dart|freezed\.dart)$',
      caseSensitive: false);
  static const carpetasGeneradas = {
    'node_modules', 'build', 'dist', 'venv', '__pycache__', 'target', //
    'vendor', 'coverage', 'Pods',
  };
  static final _secreto = RegExp(
      r'^(credentials?|secrets?|service[-_]?account.*|key\.properties|'
      r'google-services|id_(rsa|dsa|ecdsa|ed25519).*|.*\.(pem|key|p12|pfx|jks|keystore))'
      r'(\.(json|ya?ml|txt|toml|xml|properties))?$',
      caseSensitive: false);

  /// Contenido que delata una credencial real aunque el nombre no lo diga.
  static final _contenidoSecreto = RegExp(
      r'-----BEGIN [A-Z ]*PRIVATE KEY-----|\bAKIA[0-9A-Z]{16}\b|'
      r'\bgh[pousr]_[A-Za-z0-9]{36,}\b|\bsk-[A-Za-z0-9_-]{32,}\b');

  final List<(String, List<_Regla>)> _reglas = [];

  static bool esSecreto(String nombre) =>
      _secreto.hasMatch(p.posix.basename(nombre));
  static bool contieneSecreto(String texto) => _contenidoSecreto.hasMatch(texto);

  /// El mismo texto con las credenciales tapadas: la revisión de seguridad dice
  /// dónde están sin que nadie más guarde su valor.
  static String sinSecretos(String texto) => texto
      .replaceAllMapped(
          RegExp(r'(-----BEGIN [A-Z ]*PRIVATE KEY-----)([\s\S]*?)(-----END|$)'),
          (m) => '${m[1]}${m[2]!.replaceAll(RegExp(r'[^\s\\]'), 'X')}${m[3]}')
      .replaceAllMapped(RegExp(r'\b(AKIA|gh[pousr]_|sk-)([A-Za-z0-9_-]{16,})'),
          (m) => '${m[1]}${'X' * m[2]!.length}');

  /// Ruta relativa segura para usarla dentro de un proyecto.
  static bool rutaValida(String ruta) =>
      ruta.isNotEmpty &&
      ruta.length <= 150 &&
      !RegExp(r'[\\:\x00-\x1f"*?<>|]').hasMatch(ruta) &&
      ruta.split('/').every((s) =>
          s.isNotEmpty &&
          !s.startsWith('.') &&
          s.trim() == s &&
          !{'__proto__', 'constructor', 'prototype'}.contains(s));

  /// Reglas del `.gitignore` de la carpeta [base] ('' = raíz).
  void ignorar(String base, String gitignore) {
    final reglas = [
      for (final l in gitignore.split('\n'))
        if (_Regla.leer(l) case final r?) r
    ];
    if (reglas.isNotEmpty) _reglas.add((base, reglas));
  }

  bool ignorado(String ruta, {required bool carpeta}) {
    var fuera = false;
    for (final (base, reglas) in _reglas) {
      if (base.isNotEmpty && !ruta.startsWith('$base/')) continue;
      final rel = base.isEmpty ? ruta : ruta.substring(base.length + 1);
      for (final r in reglas) {
        if (r.soloCarpeta && !carpeta) continue;
        if (r.patron.hasMatch(rel)) fuera = !r.negada;
      }
    }
    return fuera;
  }

  bool carpeta(String ruta) {
    final base = p.posix.basename(ruta);
    return !base.startsWith('.') &&
        !carpetasGeneradas.contains(base) &&
        !ignorado(ruta, carpeta: true);
  }

  /// Archivo que no se enseña al modelo pero que las pruebas pueden necesitar
  /// (imágenes, datos, configuración con punto). Nunca credenciales.
  bool auxiliar(String ruta) {
    final base = p.posix.basename(ruta);
    return base.length < 120 &&
        !RegExp(r'[\\\x00-\x1f]').hasMatch(ruta) &&
        !esSecreto(base) &&
        !RegExp(r'^\.(env.*|npmrc|yarnrc.*|netrc|pypirc|git.*|htpasswd|DS_Store)$')
            .hasMatch(base) &&
        !ignorado(ruta, carpeta: false);
  }

  /// ¿Entra [ruta]? Comprueba también las carpetas que la contienen.
  bool fichero(String ruta) {
    if (!rutaValida(ruta) || _noFuente.hasMatch(ruta) || esSecreto(ruta)) return false;
    final partes = ruta.split('/');
    for (var i = 1; i < partes.length; i++) {
      if (!carpeta(partes.take(i).join('/'))) return false;
    }
    return !ignorado(ruta, carpeta: false);
  }
}

class _Regla {
  final RegExp patron;
  final bool negada, soloCarpeta;
  const _Regla(this.patron, this.negada, this.soloCarpeta);

  static _Regla? leer(String linea) {
    var s = linea.trimRight();
    if (s.isEmpty || s.startsWith('#')) return null;
    final negada = s.startsWith('!');
    if (negada) s = s.substring(1);
    final soloCarpeta = s.endsWith('/');
    if (soloCarpeta) s = s.substring(0, s.length - 1);
    final anclada = s.contains('/');
    if (s.startsWith('/')) s = s.substring(1);
    if (s.isEmpty) return null;
    final b = StringBuffer(anclada ? '^' : r'^(?:.*/)?');
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (c == '*') {
        if (s.startsWith('**/', i)) {
          b.write('(?:.*/)?');
          i += 2;
        } else if (s.startsWith('**', i)) {
          b.write('.*');
          i++;
        } else {
          b.write('[^/]*');
        }
      } else if (c == '?') {
        b.write('[^/]');
      } else {
        b.write(RegExp.escape(c));
      }
    }
    return _Regla(RegExp('$b\$'), negada, soloCarpeta);
  }
}
