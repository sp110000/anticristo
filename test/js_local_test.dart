// La VM nativa necesita la librería compilada: ANTICRISTO_JS_LIB=…/libanticristo_js.so
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/suite_js.dart';

void main() {
  test('la suite nativa es la misma que la de la web', () {
    final f = File('tool/code_web/suite.js');
    // La copia aislada en la que Code prueba este proyecto no incluye tool/.
    if (!f.existsSync()) return markTestSkipped('sin tool/');
    final fuente = f.readAsStringSync();
    expect(suiteJs, fuente.replaceFirst('export function', 'function'));
  });

  final sinMotor = !JsLocal.disponible;
  group('QuickJS nativo', () {
    Future<(bool, String)> run(Map<String, String> f) async {
      final r = await JsLocal.probar(f);
      return (r.passed, r.output);
    }

    test('fallo con esperado y obtenido, y éxito tras corregir', () async {
      final f = {
        'lib/a.js': 'module.exports=(a,b)=>a-b;',
        'lib/a.test.js': "const t=require('node:test');const s=require('./a');"
            "t('suma',()=>require('node:assert/strict').equal(s(1,2),3));",
      };
      final (mal, texto) = await run(f);
      expect(mal, isFalse);
      expect(texto, contains('not ok - lib/a.test.js › suma'));
      expect(texto, contains('expected 3, got -1'));
      f['lib/a.js'] = 'module.exports=(a,b)=>a+b;';
      expect((await run(f)).$1, isTrue);
    });

    test('sin acceso al anfitrión', () async {
      final (ok, texto) = await run({
        'x.test.js': "const a=require('assert');"
            "for (const n of ['process','std','os','fetch','Deno','scriptArgs']) a.equal(typeof globalThis[n],'undefined',n);"
            "a.throws(()=>require('fs'),/no disponible/);"
            "a.throws(()=>require('../../etc/passwd'),/Fuera del proyecto/);",
      });
      expect(ok, isTrue, reason: texto);
    });

    test('bucle infinito, memoria y pila acotados', () async {
      final sw = Stopwatch()..start();
      expect((await run({'x.test.js': 'while(true){}'})).$2, contains('Tiempo'));
      expect(sw.elapsed.inSeconds, lessThan(12));
      expect((await run({
        'x.test.js': "const a=[];while(true)a.push('x'.repeat(1e6)+a.length)"
      })).$1, isFalse);
      expect((await run({
        'x.test.js': "const f=()=>f()+1;f();"
      })).$2, contains('stack'));
    });

    test('asíncronas, deepEqual, throws y Unicode', () async {
      final (ok, texto) = await run({
        'x.test.js': "const {describe,it,beforeEach}=require('node:test');"
            "const a=require('node:assert');let n=0;"
            "describe('g',()=>{beforeEach(()=>{n++});"
            "it('uno',async()=>{await null;a.deepStrictEqual({x:[1,{y:2}]},{x:[1,{y:2}]});});"
            "it('dos',()=>{a.equal(n,2);a.throws(()=>{throw new TypeError('no')},TypeError);"
            "a.equal('Canción'.normalize('NFD').replace(/[\\u0300-\\u036f]/g,'').toLowerCase(),'cancion');});});",
      });
      expect(ok, isTrue, reason: texto);
      expect(texto, contains('2 pruebas correctas'));
    });

    test('una suite sin aserciones o con una promesa rechazada no pasa',
        () async {
      expect((await run({'x.test.js': ''})).$1, isFalse);
      expect((await run({
        'x.test.js': "require('node:test')('x',async()=>{throw Error('ay')})"
      })).$2, contains('ay'));
      expect((await run({
        'x.test.js': "require('node:test')('x',()=>new Promise(()=>{}))"
      })).$1, isFalse);
    });
  }, skip: sinMotor ? 'Falta ANTICRISTO_JS_LIB' : false);
}
