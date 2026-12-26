// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// La demostración con código real: vulnerable, protegido y ya arreglado.
@TestOn('linux || windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/repository_io.dart';
import 'package:vierordt/services/seguridad/auditor.dart';
import 'package:vierordt/services/seguridad/cura.dart';
import 'package:vierordt/services/seguridad/demostrador.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';

/// Cada función: `v` vulnerable, `p` protegida, `n` no se puede llegar.
const _py = '''
import os
import pickle
import shlex
import sqlite3
import subprocess
import yaml
from flask import Flask, request

app = Flask(__name__)


def v_concat(ruta):
    return int(subprocess.run("wc -l < " + ruta, shell=True, capture_output=True, text=True).stdout)


def v_comillas(ruta):
    subprocess.check_output(f"cat '{ruta}' | wc -l", shell=True)


def v_varias_lineas(a, b=3):
    return subprocess.Popen(
        "ls %s" % a,
        shell=True,
    ).communicate()


def p_quote(ruta):
    subprocess.run("cat " + shlex.quote(ruta) + " | wc -l", shell=True)


def p_constante():
    subprocess.run("ls | wc -l", shell=True)


def p_entero(n):
    subprocess.run(f"head -{int(n)} x | wc", shell=True)


@app.route("/ver")
def v_flask():
    nombre = request.args.get("nombre")
    return subprocess.getoutput("grep x " + nombre) + str(subprocess.run("a " + nombre, shell=True))


class Repo:
    def __init__(self, ruta):
        self.con = sqlite3.connect(ruta)

    def v_sql(self, nombre):
        return self.con.execute("SELECT id FROM u WHERE nombre = '" + nombre + "'").fetchall()

    def v_sql_numero(self, n):
        return self.con.execute("SELECT id FROM u LIMIT " + str(n)).fetchall()

    def v_sql_variable(self, nombre):
        sql = "SELECT id FROM u WHERE nombre = '" + nombre + "'"
        cur = self.con.cursor()
        return cur.execute(sql).fetchall()

    def p_sql(self, orden):
        if orden not in ("id", "nombre"):
            raise ValueError(orden)
        return self.con.execute("SELECT id FROM u ORDER BY " + orden).fetchall()


async def v_async(db, nombre):
    return await db.execute("SELECT id FROM u WHERE n = '%s'" % (nombre,))


def v_eval(t):
    return eval(t)


def v_pickle(datos):
    return pickle.loads(datos)


def n_pickle(ruta):
    with open(ruta, "rb") as f:
        return pickle.load(f)


def v_yaml(t):
    return yaml.load(t, Loader=yaml.Loader)


def n_salta(x):
    if x == "clave":
        return eval(x)
''';

const _js = r'''
const { exec, execSync } = require('child_process');
const express = require('express');
const db = require('./db');
const app = express();

app.get('/v_ruta', (req, res) => {
  exec(`ping ${req.query.host}`, (e, salida) => res.send(salida));
});

function v_eval(t) { return eval(t); }
const v_exec = (ruta) => execSync('cat "' + ruta + '"').toString();
const v_sql = async (nombre) => db.query("SELECT * FROM u WHERE n = '" + nombre + "'");
function v_sql_variable(nombre) {
  const sql = `SELECT * FROM u WHERE n = '${nombre}'`;
  return db.query(sql);
}
function p_sql(orden) {
  if (!['id', 'n'].includes(orden)) throw Error('no');
  return db.query('SELECT * FROM u ORDER BY ' + orden + ' LIMIT 3');
}
class Vista {
  v_html(nombre) { document.getElementById('x').innerHTML = '<b>' + nombre + '</b>'; }
  p_html(nombre) {
    const limpio = nombre.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
    document.getElementById('x').innerHTML = '<b>' + limpio + '</b>';
  }
}
module.exports = { v_eval, Vista };
''';

void main() {
  Future<void> comparar(List<Hallazgo> hs, List<Demostracion?> ds, String texto) async {
    final lineas = texto.split('\n');
    final malas = <String>[];
    for (final (i, h) in hs.indexed) {
      // Lo que se espera lo dice el nombre de la función que lo contiene.
      var tipo = '';
      for (var k = h.linea - 1; k >= 0 && tipo.isEmpty; k--) {
        tipo = RegExp(r'\b([vpn])_\w+').firstMatch(lineas[k])?[1] ?? '';
      }
      final espera = const {'v': 'dispara', 'p': 'protegida', 'n': 'noLlega'}[tipo];
      // Un valor rechazado antes de llegar no dispara, y tampoco se llega.
      final dado = ds[i]?.estado.name;
      if (dado != espera && !(tipo == 'p' && dado == 'noLlega')) {
        malas.add('${h.linea} ${lineas[h.linea - 1].trim()}: $dado, se esperaba $espera · ${ds[i]?.texto}');
      }
    }
    expect(malas, isEmpty, reason: malas.join('\n'));
  }

  /// Arregla uno a uno los fallos que se demuestran y repite su prueba. Devuelve
  /// los que no tienen arreglo mecánico.
  Future<List<String>> curar(Demostrador demo, String ruta, String texto) async {
    final hs = Auditor().auditarArchivo(ruta, texto).where(Demostrador.sabe).toList();
    final ds = await demo.probar(hs);
    final sin = <String>[], malas = <String>[];
    for (final (i, h) in hs.indexed) {
      if (!(ds[i]?.dispara ?? false)) continue;
      final nuevo = Cura.proponer(h, texto);
      if (nuevo == null) {
        sin.add(ds[i]!.funcion);
        continue;
      }
      final r = await demo.repetir(ds[i]!, {ruta: nuevo});
      if (r == null || r.dispara || r.estado == EstadoDemostracion.rota) {
        malas.add('${h.linea}: ${r?.estado.name} ${r?.texto}');
      }
    }
    expect(malas, isEmpty, reason: malas.join('\n'));
    return sin;
  }

  group('Python', () {
    late Directory dir;
    late DiskRepo repo;
    setUp(() async {
      dir = Directory.systemTemp.createTempSync('demo-');
      File('${dir.path}/src/app.py')
        ..createSync(recursive: true)
        ..writeAsStringSync(_py);
      repo = DiskRepo(dir.resolveSymbolicLinksSync());
      await repo.scan(Directory(repo.root));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('distingue lo vulnerable de lo protegido', () async {
      final hs = Auditor().auditarArchivo('src/app.py', _py).where(Demostrador.sabe).toList();
      expect(hs.length, greaterThan(14));
      await comparar(hs, await Demostrador(repo).probar(hs), _py);
    });

    test('el arreglo mecánico cierra lo que se demuestra', () async {
      expect(await curar(Demostrador(repo), 'src/app.py', _py), ['v_pickle']);
    });

    test('el arreglo se comprueba con la misma prueba', () async {
      final h = Auditor().auditarArchivo('src/app.py', _py).firstWhere((h) => h.regla == 'py-shell-true');
      final demo = Demostrador(repo);
      final d = (await demo.probar([h])).single!;
      expect(d.dispara, isTrue);
      expect(d.funcion, 'v_concat');
      expect(d.explicacion, contains('wc -l < x; anticristo'));
      Future<EstadoDemostracion> con(String linea) async => (await demo.repetir(d, {
            'src/app.py': _py.replaceFirst(
                'return int(subprocess.run("wc -l < " + ruta, shell=True, capture_output=True, text=True).stdout)',
                linea)
          }))!.estado;
      expect(await con('return int(subprocess.run("wc -l < " + shlex.quote(ruta), shell=True, text=True).stdout)'),
          EstadoDemostracion.protegida);
      expect(await con('return int(subprocess.run(["wc", "-l", ruta], text=True, capture_output=True).stdout)'),
          EstadoDemostracion.protegida);
      final e = Auditor().auditarArchivo('src/app.py', _py).firstWhere((h) => h.regla == 'py-eval-exec');
      final de = (await demo.probar([e])).single!;
      expect((await demo.repetir(de, {
        'src/app.py': _py.replaceFirst('return eval(t)', 'import ast\n    return ast.literal_eval(t)')
      }))!.estado, EstadoDemostracion.noLlega);
      // Falsos arreglos.
      expect(await con('return subprocess.run(["sh", "-c", "wc -l < " + ruta])'), EstadoDemostracion.dispara);
      expect(await con('return os.system("wc -l < " + ruta)'), EstadoDemostracion.dispara);
      expect(await con('return subprocess.run("wc -l < \'" + ruta + "\'", shell=True)'), EstadoDemostracion.dispara);
      expect(await con('return subprocess.run(["wc", noexiste], text=True)'), EstadoDemostracion.rota);
    });
  }, skip: Platform.isLinux && !File('/usr/bin/bwrap').existsSync() ? 'Sin aislamiento' : false);

  // El motor del navegador no da siempre la línea: las dos formas de saberla.
  for (final sinLineas in [false, true]) {
  group('JavaScript${sinLineas ? ' sin líneas' : ''}', () {
    test('distingue lo vulnerable de lo protegido', () async {
      final repo = MemoryRepo({'src/app.js': _js, 'src/db.js': 'module.exports = { query: () => 1 };\n'});
      final hs = Auditor().auditarArchivo('src/app.js', _js).where(Demostrador.sabe).toList();
      expect(hs.length, greaterThan(6));
      // db.js es del proyecto y no consulta nada: con él no hay fallo que ver.
      final sinDb = MemoryRepo({'src/app.js': _js.replaceFirst('./db', 'pg')});
      await comparar(hs, await Demostrador(sinDb, sinLineas: sinLineas).probar(hs), _js);
      final conDb = await Demostrador(repo, sinLineas: sinLineas).probar(hs);
      expect(conDb.whereType<Demostracion>().where((d) => d.cwe == 'CWE-89' && d.dispara), isEmpty);
    });

    test('el arreglo mecánico cierra lo que se demuestra', () async {
      final t = _js.replaceFirst('./db', 'pg');
      expect(await curar(Demostrador(MemoryRepo({'src/app.js': t}), sinLineas: sinLineas), 'src/app.js', t), isEmpty);
    });

    test('módulos ES y arreglos falsos', () async {
      const t = "import { exec as lanza } from 'node:child_process';\n"
          "export default function ver(ruta) {\n  return exec('cat ' + ruta);\n}\nconst exec = lanza;\n";
      final demo = Demostrador(MemoryRepo({'a.mjs': t, 'b.js': 'module.exports = (t) => eval(t);\n'}), sinLineas: sinLineas);
      final hs = [
        ...Auditor().auditarArchivo('a.mjs', t),
        ...Auditor().auditarArchivo('b.js', 'module.exports = (t) => eval(t);\n'),
      ];
      final ds = await demo.probar(hs);
      expect(ds.map((d) => d!.estado).toSet(), {EstadoDemostracion.dispara});
      Future<EstadoDemostracion> con(String x) async =>
          (await demo.repetir(ds.last!, {'b.js': 'module.exports = (t) => $x;\n'}))!.estado;
      expect(await con('JSON.parse(t)'), EstadoDemostracion.noLlega);
      expect(await con("new Function('return ' + t)()"), EstadoDemostracion.dispara);
      expect(await con('noExiste(t)'), EstadoDemostracion.rota);
    });

    test('dos fallos iguales en un archivo no se confunden', () async {
      const lineas = [
        "const { exec } = require('child_process');",
        "const app = require('express')();",
        "app.get('/a', (q, r) => exec('cat ' + q.query.a));",
        "app.get('/b', (q, r) => exec('cat ' + q.query.b));",
      ];
      final t = lineas.join('\n');
      final hs = Auditor().auditarArchivo('a.js', t);
      final demo = Demostrador(MemoryRepo({'a.js': t}), sinLineas: sinLineas);
      final ds = await demo.probar(hs);
      expect(ds.map((d) => d!.dispara), [true, true]);
      for (final (i, h) in hs.indexed) {
        Future<bool> sigue(String x) async => (await demo.repetir(ds[i]!, {'a.js': x}))!.dispara;
        expect(await sigue(Cura.proponer(h, t)!), isFalse);
        // Sin tocar esa línea, o si solo se lleva a otro sitio, sigue abierto.
        expect(await sigue('$t\n// nada'), isTrue);
        final otra = [...lineas, 'function lanza(x) { exec(x); }'];
        otra[h.linea - 1] = otra[h.linea - 1].replaceFirst('exec(', 'lanza(');
        expect(await sigue(otra.join('\n')), isTrue);
      }
    });

    test('un bucle sin fin no se lleva a los demás', () async {
      const t = 'function a(t) { while (true) {} return eval(t); }\nfunction b(t) { return eval(t); }\n';
      final hs = Auditor().auditarArchivo('a.js', t);
      final ds = await Demostrador(MemoryRepo({'a.js': t, 'b.js': 'module.exports = (t) => eval(t);'}), sinLineas: sinLineas).probar([
        ...hs,
        ...Auditor().auditarArchivo('b.js', 'module.exports = (t) => eval(t);'),
      ]);
      expect(ds.last!.dispara, isTrue);
    });
  }, skip: JsLocal.disponible ? false : 'Sin QuickJS');
  }
}
