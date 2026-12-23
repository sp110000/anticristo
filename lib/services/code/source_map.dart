import 'dart:convert';
import 'package:path/path.dart' as p;

/// Lightweight dependency map over the imported snapshot only. Never resolves
/// an import on the host. The package name is inferred from local Dart paths.
class SourceMap {
  final _rows = <String, (String, Set<String>, List<String>)>{};
  static final _imports = RegExp(
    r'''(?:^\s*(?:import|export|part)\s+|\bfrom\s+|\brequire\s*\(\s*)['"]([^'"]+)['"]''',
    multiLine: true);
  static final _decl = RegExp(
    r'^\s*(?:(?:abstract|sealed|final|base|export|async|static)\s+)*(?:pub(?:\([^)]*\))?\s+|public\s+|private\s+|protected\s+|default\s+)*(?:class|enum|mixin|typedef|extension|function|def|void|Future<[^>]+>|String|int|bool|double|func(?:\s*\([^)]*\))?|fn|fun|struct|trait|interface|module|type|const|val|var)\s+(\w+)',
    multiLine: true);

  static final _python = RegExp(
      r'^\s*(?:from\s+([.\w]+)\s+import\b|import\s+([\w.]+))', multiLine: true);
  static final _rust = RegExp(r'^\s*(?:pub\s+)?mod\s+(\w+)\s*;', multiLine: true);

  static String? _modulo(String file, String m, Map<String, String> files) {
    final puntos = m.length - m.replaceFirst(RegExp(r'^\.+'), '').length;
    var dir = p.posix.dirname(file);
    for (var i = 1; i < puntos; i++) {
      dir = p.posix.dirname(dir);
    }
    final ruta = m.substring(puntos).replaceAll('.', '/');
    for (final base in [if (puntos > 0) dir else ...['.', 'src', dir]]) {
      final t = p.posix.normalize(p.posix.join(base, ruta));
      for (final c in ['$t.py', '$t/__init__.py']) {
        if (files.containsKey(c)) return c;
      }
    }
    return null;
  }

  String? _resolve(String file, String uri, Map<String,String> files) {
    String target;
    if (uri.startsWith('package:') && uri.contains('/')) {
      target = 'lib/${uri.substring(uri.indexOf('/')+1)}';
    } else {
      if (uri.contains(':') || uri.startsWith('/')) return null;
      target = p.posix.normalize(p.posix.join(p.posix.dirname(file), uri));
    }
    for (final candidate in [
      target,
      for (final e in const ['js', 'cjs', 'mjs', 'jsx', 'ts', 'tsx', 'vue', 'svelte'])
        '$target.$e',
      '$target/index.js', '$target/index.ts', '$target/index.tsx',
      '$target.rb', '$target.php',
    ]) {
      if (files.containsKey(candidate)) return candidate;
    }
    return null;
  }

  void refresh(Map<String,String> files) {
    if (_rows.length != files.length) _rows.clear();
    for (final entry in files.entries) {
      if (_rows[entry.key]?.$1 == entry.value) continue;
      final edges = <String>{};
      for (final m in _imports.allMatches(entry.value)) {
        final dest = _resolve(entry.key,m[1]!,files);
        if (dest != null) edges.add(dest);
      }
      if (entry.key.endsWith('.py')) {
        for (final m in _python.allMatches(entry.value)) {
          final dest = _modulo(entry.key, (m[1] ?? m[2])!, files);
          if (dest != null) edges.add(dest);
        }
      } else if (entry.key.endsWith('.rs')) {
        for (final m in _rust.allMatches(entry.value)) {
          final dir = p.posix.dirname(entry.key);
          for (final c in ['$dir/${m[1]}.rs', '$dir/${m[1]}/mod.rs']) {
            if (files.containsKey(c)) edges.add(c);
          }
        }
      }
      final symbols = <String>[];
      var i = 0;
      for (final line in const LineSplitter().convert(entry.value)) {
        i++;
        final match = _decl.firstMatch(line);
        if (match != null) symbols.add('${match[1]}:$i');
        if (symbols.length >= 100) break;
      }
      _rows[entry.key] = (entry.value, edges, symbols);
    }
  }

  /// Archivos que importa [name].
  List<String> usa(String name) => [...?_rows[name]?.$2];

  List<String> related(String name) => [
    ...?_rows[name]?.$2,
    for (final e in _rows.entries) if (e.value.$2.contains(name)) e.key,
  ];

  String describe(String name) {
    final row = _rows[name];
    if (row == null) return 'Archivo no disponible';
    return jsonEncode({
      'file': name,
      'symbols': row.$3,
      'imports': row.$2.toList(),
      'usedBy': [for (final e in _rows.entries) if (e.value.$2.contains(name)) e.key],
    });
  }
}
