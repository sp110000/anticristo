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

  /// `agregar(nombre) {`, `static Pedido crear(int n) {`, `Future<int> x() async =>`.
  static final _metodo = RegExp(
      r'^\s*(?!(?:if|for|while|switch|catch|return|else|do|new|await|throw|function)\b)'
      r'(?:[\w<>?,\[\]*&:]+\s+)*[*&]?(\w+)\s*\([^;{}()]*\)\s*(?:async\*?|const|override|throws [\w, ]+)?\s*(?:\{|=>)');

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

  final _inverso = <String, Set<String>>{};

  /// Caminos mínimos desde un archivo hasta quienes dependen de él.
  /// Una sola visita por nodo, incluso en ciclos o dependencias en diamante.
  List<List<String>> impacto(String origen, {int max = 24, int profundidad = 4}) {
    if (!_rows.containsKey(origen) || max <= 0) return [];
    final vistos = {origen};
    final caminos = <List<String>>[[origen]];
    for (var i = 0; i < caminos.length; i++) {
      final camino = caminos[i];
      if (camino.length > profundidad) break;
      for (final uso in _inverso[camino.last] ?? const <String>{}) {
        if (!vistos.add(uso)) continue;
        caminos.add([...camino, uso]);
        if (caminos.length > max) return caminos.sublist(1);
      }
    }
    return caminos.sublist(1);
  }

  String informe(String ruta) {
    if (!_rows.containsKey(ruta)) return 'Archivo no disponible';
    final rutas = impacto(ruta);
    return rutas.isEmpty ? 'Sin dependientes detectados en la copia de $ruta' :
        ['Impacto estimado · hasta 24 rutas y 4 saltos',
          for (final c in rutas) c.join(' ← ')].join('\n');
  }

  void refresh(Map<String,String> files) {
    if (_rows.length != files.length || !files.keys.every(_rows.containsKey)) {
      // Al cambiar el conjunto de rutas también se resuelven imports antiguos.
      _rows.clear();
      _inverso.clear();
    }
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
        final nombre = match?[1] ?? _metodo.firstMatch(line)?[1];
        if (nombre != null) symbols.add('$nombre:$i');
        if (symbols.length >= 400) break;
      }
      for (final anterior in _rows[entry.key]?.$2 ?? const <String>{}) {
        _inverso[anterior]?.remove(entry.key);
      }
      for (final destino in edges) {
        (_inverso[destino] ??= <String>{}).add(entry.key);
      }
      _rows[entry.key] = (entry.value, edges, symbols);
    }
  }

  /// Dónde se define [nombre]: (archivo, línea).
  List<(String, int)> definiciones(String nombre) => [
        for (final e in _rows.entries)
          for (final s in e.value.$3)
            if (s.startsWith('$nombre:')) (e.key, int.parse(s.substring(nombre.length + 1)))
      ];

  /// Líneas que nombran [nombre] como palabra entera, definiciones incluidas.
  List<(String, int, String)> referencias(String nombre, {int max = 60}) {
    final re = RegExp('(?<![\\p{L}\\p{N}_\$])${RegExp.escape(nombre)}(?![\\p{L}\\p{N}_])', unicode: true);
    final out = <(String, int, String)>[];
    for (final e in _rows.entries) {
      if (!e.value.$1.contains(nombre)) continue;
      var n = 0;
      for (final l in const LineSplitter().convert(e.value.$1)) {
        n++;
        if (!re.hasMatch(l)) continue;
        out.add((e.key, n, l.trim()));
        if (out.length >= max) return out;
      }
    }
    return out;
  }

  /// `nombre:línea` de lo que define [name].
  List<String> simbolos(String name) => [...?_rows[name]?.$3];

  /// Archivos que importa [name].
  List<String> usa(String name) => [...?_rows[name]?.$2];

  List<String> related(String name) => [
    ...?_rows[name]?.$2,
    ...?_inverso[name],
  ];

  String describe(String name) {
    final row = _rows[name];
    if (row == null) return 'Archivo no disponible';
    return jsonEncode({
      'file': name,
      'symbols': row.$3.take(100).toList(),
      'imports': row.$2.toList(),
      'usedBy': [...?_inverso[name]],
    });
  }
}
