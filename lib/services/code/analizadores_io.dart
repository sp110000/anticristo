// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
import 'dart:convert';
import 'dart:io';

import 'semantica.dart';

/// Solo herramientas del sistema, dentro de la copia de Bubblewrap.
/// Los argumentos de usuario nunca se interpolan en los programas.
abstract final class Analizadores {
  static final _jedi = File('/usr/bin/python3').existsSync() &&
      Directory('/usr/lib/python3/dist-packages/jedi').existsSync();
  static final _ts = [
    '/usr/share/nodejs/typescript/lib/typescript.js',
    '/usr/lib/nodejs/typescript/lib/typescript.js',
    '/usr/local/lib/node_modules/typescript/lib/typescript.js',
    '/usr/lib/node_modules/typescript/lib/typescript.js',
  ].where((p) => File(p).existsSync()).firstOrNull;
  static final _node = File('/usr/bin/node').existsSync();

  static bool disponible(String ruta) => ruta.endsWith('.py') ? _jedi :
      (ruta.endsWith('.ts') || ruta.endsWith('.tsx')) && _node && _ts != null;

  static List<String> comando(UbicacionCode u, bool referencias) => [
    if (u.ruta.endsWith('.py'))
      ...['/usr/bin/python3', '-I', '-B', '-c', _python]
    else
      ...['/usr/bin/node', '--max-old-space-size=384', '-e', _typescript, _ts!],
    u.ruta, u.linea.toString(), u.columna.toString(), referencias ? '1' : '0',
  ];

  static List<UbicacionCode> leer(String salida, Map<String, String> archivos) {
    final ubicaciones = <UbicacionCode>{};
    for (final fila in jsonDecode(salida.trim().split('\n').last) as List) {
      if (fila case [String ruta, int linea, int columna]) {
        final fuente = archivos[ruta];
        final u = (ruta: ruta, linea: linea, columna: columna);
        if (fuente != null && Semantica.valida(u, fuente)) ubicaciones.add(u);
        if (ubicaciones.length == 40) break;
      }
    }
    return ubicaciones.toList();
  }

  static const _python = r'''
import json, sys
from pathlib import Path
import jedi
file, line, col, refs = sys.argv[1:]
root = Path('/work')
path = root / file
text = path.read_text(encoding='utf-8')
row = text.split('\n')[int(line)-1]
offset = len(row.encode('utf-16-le')[:2*(int(col)-1)].decode('utf-16-le'))
project = jedi.Project(str(root), sys_path=[str(root)], smart_sys_path=False,
                       load_unsafe_extensions=False)
script = jedi.Script(text, path=str(path), project=project)
hits = (script.get_references(int(line), offset, scope='project') if refs == '1'
        else script.goto(int(line), offset, follow_imports=True))
out = []
for hit in hits:
    if hit.module_path is None or hit.line is None or hit.column is None:
        continue
    try:
        name = str(hit.module_path.relative_to(root))
    except ValueError:
        continue
    row = hit.module_path.read_text(encoding='utf-8').split('\n')[hit.line-1]
    out.append([name, hit.line, 1+len(row[:hit.column].encode('utf-16-le'))//2])
    if len(out) >= 40:
        break
print(json.dumps(out))
''';

  static const _typescript = r'''
const ts = require(process.argv[1]);
const [name, line, column, refs] = process.argv.slice(2);
const root = '/work/';
const file = root + name;
const opt = {target: ts.ScriptTarget.ESNext, moduleResolution: ts.ModuleResolutionKind.NodeJs,
             noLib: true, types: [], jsx: ts.JsxEmit.Preserve};
const files = ts.sys.readDirectory(root, ['.ts','.tsx'], ['node_modules','.git']);
const snapshots = new Map();
const service = ts.createLanguageService({
  ...ts.sys,
  getCompilationSettings: () => opt,
  getCurrentDirectory: () => root,
  getScriptFileNames: () => files,
  getScriptVersion: () => '1',
  getDefaultLibFileName: () => '',
  useCaseSensitiveFileNames: () => true,
  getScriptSnapshot(p) {
    if (!p.startsWith(root) || !/\.tsx?$/.test(p)) return;
    if (!snapshots.has(p)) {
      const text = ts.sys.readFile(p);
      if (text === undefined) return;
      snapshots.set(p, ts.ScriptSnapshot.fromString(text));
    }
    return snapshots.get(p);
  }
});
const program = service.getProgram();
const pos = program.getSourceFile(file).getPositionOfLineAndCharacter(+line-1,+column-1);
const hits = refs === '1' ? service.getReferencesAtPosition(file,pos)
                          : service.getDefinitionAtPosition(file,pos);
const out = [];
for (const hit of hits || []) {
  const src = program.getSourceFile(hit.fileName);
  if (!src || !hit.fileName.startsWith(root)) continue;
  const p = src.getLineAndCharacterOfPosition(hit.textSpan.start);
  out.push([hit.fileName.slice(root.length),p.line+1,p.character+1]);
  if (out.length >= 40) break;
}
console.log(JSON.stringify(out));
''';
}
