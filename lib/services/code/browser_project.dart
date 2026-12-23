import 'dart:convert';

import 'browser_stub.dart' if (dart.library.js_interop) 'browser_api.dart' as api;
import 'code_agent.dart';
import 'repository.dart';

class BrowserProject implements LocalRepo {
  final Map<String,String> _base;
  BrowserProject(this._base) {
    for (final entry in _base.entries) {
      files.add(entry.key, entry.value);
    }
  }

  static Future<BrowserProject?> pick(bool folder) async {
    final data = await api.pick(folder);
    return data.isEmpty ? null : BrowserProject(data);
  }
  factory BrowserProject.example() => BrowserProject({
    'src/suma.js': 'module.exports = (a, b) => a - b;\n',
    'test/suma.test.js': """const assert = require('node:assert/strict');
const suma = require('../src/suma');
assert.strictEqual(suma(2, 3), 5);
assert.strictEqual(suma(-1, 1), 0);
""",
  });
  @override
  List<String> get avisos => const [];
  @override
  final files = CodeWorkspace(limit: 400);
  @override
  bool get canTest => files.names.any((n) => RegExp(r'\.test\.c?js$').hasMatch(n));
  @override
  String get suite => 'QuickJS';
  @override
  GitSession? get git => null;
  @override
  bool editable(String name) => _base.containsKey(name) &&
      !RegExp(r'(^|/)(test|tests|__tests__)/|\.(test|spec)\.').hasMatch(name);
  @override
  String original(String name) => _base[name]!;

  void edit(String name,String text) {
    if (!editable(name) || text.length > 200000 || text.contains('\x00')) {
      throw const FormatException('Revisa el tamaño y el tipo de archivo');
    }
    files.updateCopy(name,text,original(name));
  }

  void export(bool patch) => api.download(jsonEncode({
    for (final n in files.names)
      if (!patch || original(n) != files.contents(n)) n: [original(n),files.contents(n)]
  }),patch);
  @override
  Future<TestResult> test() => api.test({
    for (final n in files.names)
      if (n.endsWith('.js') || n.endsWith('.cjs')) n: files.contents(n)
  });
  @override
  void cancel() => api.stop();
  @override
  Future<void> save() async => throw UnsupportedError('Exporta los cambios');
  @override
  Future<void> forget() async {}
  @override
  Future<String> recall() async => '';
  @override
  Future<void> remember(String summary) async {}
}
