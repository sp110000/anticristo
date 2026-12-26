// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/code_chunker.dart
//
// Fragmentación de CÓDIGO FUENTE para el índice de documentos (RAG). Lógica
// pura, sin Flutter ni E/S: la usan los importadores de proyectos de código.
//
// Cada fragmento:
//   - corta en límites naturales (líneas en blanco antes de una definición:
//     `def`, `class`, `function`, `fn`, `func`, …), nunca a mitad de línea;
//   - no pasa de [CodeChunker.maxChars] caracteres;
//   - lleva una cabecera con la ruta y las líneas, para que la búsqueda por
//     palabras encuentre también por nombre de fichero y la respuesta pueda
//     citar «lib/main.dart, líneas 10–42».

import 'lenguajes.dart';

/// Un fragmento de código listo para indexar.
class CodeChunk {
  final String path;
  final String language;
  final int startLine; // 1-based
  final int endLine; // inclusivo
  final String code;

  const CodeChunk({
    required this.path,
    required this.language,
    required this.startLine,
    required this.endLine,
    required this.code,
  });

  /// Texto que se indexa y se le pasa al modelo.
  String get content => 'Archivo: $path (líneas $startLine–$endLine)\n'
      '```$language\n$code\n```';
}

class CodeChunker {
  /// Tamaño máximo del código de un fragmento (sin la cabecera).
  static const int maxChars = 1400;

  /// Extensiones reconocidas → nombre de lenguaje (el de los bloques ```).
  static const Map<String, String> extensions = {
    'dart': 'dart',
    'py': 'python',
    'js': 'javascript',
    'jsx': 'javascript',
    'mjs': 'javascript',
    'cjs': 'javascript',
    'ts': 'typescript',
    'tsx': 'typescript',
    'java': 'java',
    'kt': 'kotlin',
    'kts': 'kotlin',
    'swift': 'swift',
    'c': 'c',
    'h': 'c',
    'cc': 'cpp',
    'cpp': 'cpp',
    'hpp': 'cpp',
    'cs': 'cs',
    'go': 'go',
    'rs': 'rust',
    'rb': 'ruby',
    'php': 'php',
    'sql': 'sql',
    'sh': 'bash',
    'bash': 'bash',
    'ps1': 'powershell',
    'r': 'r',
    'html': 'html',
    'css': 'css',
    'scss': 'css',
    'json': 'json',
    'yaml': 'yaml',
    'yml': 'yaml',
    'xml': 'xml',
    'gradle': 'gradle',
    'md': 'markdown',
    'txt': 'text',
    'toml': 'toml',
    'ini': 'ini',
    'cmake': 'cmake',
  };

  /// Ficheros sin extensión que también son código.
  static const Map<String, String> specialNames = {
    'Dockerfile': 'dockerfile',
    'Makefile': 'makefile',
    'CMakeLists.txt': 'cmake',
  };

  /// Carpetas que nunca se importan (dependencias, compilados, VCS).
  static const Set<String> ignoredDirs = {
    '.git',
    '.hg',
    '.svn',
    'node_modules',
    'build',
    'dist',
    'out',
    'target',
    '.dart_tool',
    '.idea',
    '.vscode',
    '.gradle',
    '__pycache__',
    '.venv',
    'venv',
    'vendor',
    'third_party',
    'Pods',
    '.next',
    'coverage',
  };

  /// Ficheros más grandes que esto se saltan (suelen ser generados).
  static const int maxFileBytes = 300 * 1024;

  /// Lenguaje del fichero [path] o `null` si no es código reconocido.
  static String? languageOf(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    if (specialNames.containsKey(name)) return specialNames[name];
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return null;
    if (name.endsWith('.g.dart') || name.endsWith('.min.js')) return null;
    final e = name.substring(dot + 1).toLowerCase();
    return extensions[e] ?? Lenguaje.soloEdicion[e] ?? Lenguaje.de(name)?.nombre.toLowerCase();
  }

  /// ¿Hay que saltar [path] por estar dentro de una carpeta ignorada?
  static bool isIgnoredPath(String path) =>
      path.split(RegExp(r'[\\/]')).any((p) =>
          ignoredDirs.contains(p) ||
          (p.startsWith('.') && p.length > 1 && p != '..'));

  /// ¿Parece binario? (bytes nulos en el principio).
  static bool looksBinary(String text) => text
      .substring(0, text.length < 4096 ? text.length : 4096)
      .contains('\u0000');

  static final RegExp _definicion = RegExp(
    r'^\s*(export\s+|public\s+|private\s+|protected\s+|static\s+|async\s+|'
    r'abstract\s+|final\s+|override\s+|pub\s+|@\w+)*'
    r'(def|class|function|fn|func|fun|interface|enum|struct|impl|trait|'
    r'module|namespace|void|Future|Widget|const\s+\w+\s*=\s*\(|let\s+\w+\s*=\s*\()\b',
  );

  /// Parte [source] (contenido de [path]) en fragmentos.
  static List<CodeChunk> chunk(String path, String source) {
    final language = languageOf(path) ?? 'text';
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    if (lines.isEmpty) return const [];

    // Puntos de corte preferidos: línea en blanco seguida de una definición,
    // o cualquier línea en blanco (peor opción).
    bool corteBueno(int i) =>
        i > 0 && lines[i - 1].trim().isEmpty && _definicion.hasMatch(lines[i]);
    bool corteRegular(int i) => i > 0 && lines[i - 1].trim().isEmpty;

    final out = <CodeChunk>[];
    var inicio = 0;
    while (inicio < lines.length) {
      var fin = inicio; // exclusivo
      var chars = 0;
      int? mejor;
      int? regular;
      while (fin < lines.length) {
        final len = lines[fin].length + 1;
        if (chars + len > maxChars && fin > inicio) break;
        chars += len;
        fin++;
        if (fin < lines.length && fin - inicio > 3) {
          if (corteBueno(fin)) mejor = fin;
          if (corteRegular(fin)) regular = fin;
        }
      }
      if (fin < lines.length) {
        // No cabe todo: cortar en el mejor límite visto (si deja algo útil).
        final c = mejor ?? regular;
        if (c != null && c > inicio) fin = c;
      }
      var codigo = lines.sublist(inicio, fin).join('\n');
      // Una sola línea enorme (minificado): se recorta.
      if (codigo.length > maxChars) codigo = codigo.substring(0, maxChars);
      if (codigo.trim().isNotEmpty) {
        // Sin líneas en blanco al final del fragmento.
        var ultima = fin;
        while (ultima > inicio + 1 && lines[ultima - 1].trim().isEmpty) {
          ultima--;
        }
        out.add(CodeChunk(
          path: path,
          language: language,
          startLine: inicio + 1,
          endLine: ultima,
          code: lines.sublist(inicio, ultima).join('\n').length > maxChars
              ? codigo
              : lines.sublist(inicio, ultima).join('\n'),
        ));
      }
      inicio = fin;
    }
    return out;
  }
}
