// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/filtro_fuentes.dart
//
// Qué ficheros de una carpeta o un ZIP entran en Code: fuentes de texto, sin
// secretos, sin carpetas generadas y sin lo que el propio proyecto ignora
// (`.gitignore`). Un modelo nunca ve lo que se descarta aquí.

import 'package:path/path.dart' as p;

const int maxArchivosProyecto = 1500;
const int maxBytesArchivo = 200000;
const int maxBytesProyecto = 8000000;

/// En escritorio caben repositorios mayores. Lo que no entra en el índice se
/// copia igualmente para las pruebas, pero el modelo no lo ve.
const int maxArchivosEscritorio = 5000;
const int maxBytesEscritorio = 40000000;

class FiltroFuentes {
  static const extensiones = {
    '.js', '.jsx', '.cjs', '.mjs', '.ts', '.tsx', '.dart', '.py', '.java', //
    '.rs', '.go', '.php', '.kt', '.swift', '.rb', '.cpp', '.cc', '.hpp', //
    '.cs', '.c', '.h', '.html', '.css', '.scss', '.sql', '.sh', '.json', //
    '.yml', '.yaml', '.md', '.txt', '.xml', '.toml', '.csv', '.svg', //
    '.kts', '.scala', '.lua', '.r', '.jl', '.ex', '.exs', '.erl', '.hs', //
    '.pl', '.vue', '.svelte', '.astro', '.sass', '.less', '.graphql', //
    '.proto', '.ps1', '.bat', '.cmake', '.gradle', '.m', '.mm', '.cxx', //
    '.hh', '.hxx', '.pyi', '.mts', '.cts', '.zig', '.nim', '.sol', '.mod', //
  };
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

  /// Archivos sin extensión que son texto de proyecto.
  static const _sinExtension = {
    'Makefile', 'Dockerfile', 'Gemfile', 'Rakefile', 'CMakeLists.txt', //
  };

  static bool _extension(String ruta) =>
      _sinExtension.contains(p.posix.basename(ruta)) ||
      extensiones.contains(p.posix.extension(ruta).toLowerCase()) &&
      !RegExp(r'\.(min\.js|g\.dart|freezed\.dart)$').hasMatch(ruta);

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
    if (!rutaValida(ruta) || !_extension(ruta) || esSecreto(ruta)) return false;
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
