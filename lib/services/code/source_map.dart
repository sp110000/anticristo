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
    r'^\s*(?:(?:abstract|sealed|final|base|export|async|static)\s+)*(?:class|enum|mixin|typedef|extension|function|def|void|Future<[^>]+>|String|int|bool|double)\s+(\w+)',
    multiLine: true);

  String? _resolve(String file, String uri, Map<String,String> files) {
    String target;
    if (uri.startsWith('package:') && uri.contains('/')) {
      target = 'lib/${uri.substring(uri.indexOf('/')+1)}';
    } else {
      if (uri.contains(':') || uri.startsWith('/')) return null;
      target = p.posix.normalize(p.posix.join(p.posix.dirname(file), uri));
    }
    for (final candidate in [target, '$target.js', '$target.cjs', '$target/index.js']) {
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
