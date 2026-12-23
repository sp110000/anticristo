// GENERADO por scripts/vendor_code_web.sh desde tool/code_web/suite.js.
// No lo edites a mano.
const String suiteJs = r'''
// Se evalúa DENTRO de la VM QuickJS (web y nativo). No recibe ninguna función
// del anfitrión: solo el texto de los archivos del proyecto.
// Tras cambiarlo ejecuta scripts/vendor_code_web.sh: regenera la copia de Dart.
function suite(files) {
  const cache = Object.create(null);
  const salida = [];
  const pruebas = [];
  let aserciones = 0;
  let fallos = 0;
  const decir = (s) => { if (salida.length < 200) salida.push(String(s).slice(0, 400)); };
  globalThis.console = { log: (...a) => decir(a.map(ver).join(' ')) };
  console.error = console.warn = console.info = console.debug = console.log;

  function ver(v) {
    if (typeof v === 'string') return JSON.stringify(v);
    if (typeof v === 'function') return '[Function ' + (v.name || 'anónima') + ']';
    if (v instanceof Error) return v.name + ': ' + v.message;
    try {
      const s = JSON.stringify(v);
      return s === undefined ? String(v) : s;
    } catch (_) { return String(v); }
  }
  // Como util.isDeepStrictEqual para los tipos habituales.
  function igual(a, b, laxo) {
    if (laxo ? a == b : Object.is(a, b)) return true;
    if (typeof a !== 'object' || typeof b !== 'object' || !a || !b) return false;
    if (Object.getPrototypeOf(a) !== Object.getPrototypeOf(b) && !laxo) return false;
    if (a instanceof Date && b instanceof Date) return a.getTime() === b.getTime();
    if (a instanceof RegExp && b instanceof RegExp) return String(a) === String(b);
    if (a instanceof Error && b instanceof Error) return a.name === b.name && a.message === b.message;
    if (a instanceof Map && b instanceof Map) return igual([...a], [...b], laxo);
    if (a instanceof Set && b instanceof Set) return igual([...a], [...b], laxo);
    if (Array.isArray(a) !== Array.isArray(b)) return false;
    const ka = Object.keys(a), kb = Object.keys(b);
    return ka.length === kb.length &&
      ka.every((k) => Object.hasOwn(b, k) && igual(a[k], b[k], laxo));
  }
  class AssertionError extends Error {
    constructor(m) { super(m); this.name = 'AssertionError'; }
  }
  function assert(valor, mensaje) {
    aserciones++;
    if (valor) return;
    if (mensaje instanceof Error) throw mensaje;
    throw new AssertionError(mensaje || 'expected a truthy value, got ' + ver(valor));
  }
  const comparar = (prueba, texto) => (a, b, m) =>
    assert(prueba(a, b), (m ? m + ' · ' : '') + texto(a, b));
  const difieren = (a, b) => 'expected ' + ver(b) + ', got ' + ver(a);
  const iguales = (a) => 'expected a different value, got ' + ver(a);
  function coincide(error, esperado) {
    if (esperado === undefined || typeof esperado === 'string') return true;
    if (esperado instanceof RegExp) return esperado.test(String(error));
    if (typeof esperado === 'function') {
      if (esperado.prototype !== undefined && error instanceof esperado) return true;
      return Error.isPrototypeOf(esperado) || esperado === Error ? false : esperado(error) === true;
    }
    return Object.keys(esperado).every((k) => esperado[k] instanceof RegExp
      ? esperado[k].test(String(error[k])) : igual(error[k], esperado[k]));
  }
  Object.assign(assert, {
    ok: (v, m) => assert(v, m),
    equal: comparar((a, b) => a == b || (a !== a && b !== b), difieren),
    notEqual: comparar((a, b) => a != b, iguales),
    strictEqual: comparar(Object.is, difieren),
    notStrictEqual: comparar((a, b) => !Object.is(a, b), iguales),
    deepEqual: comparar((a, b) => igual(a, b, true), difieren),
    deepStrictEqual: comparar((a, b) => igual(a, b, false), difieren),
    notDeepEqual: comparar((a, b) => !igual(a, b, true), iguales),
    notDeepStrictEqual: comparar((a, b) => !igual(a, b, false), iguales),
    match: (s, r, m) => assert(r.test(s), m || 'expected ' + r + ', got ' + ver(s)),
    doesNotMatch: (s, r, m) => assert(!r.test(s), m || 'expected no match for ' + r + ', got ' + ver(s)),
    fail: (m) => assert(false, m || 'Failed'),
    ifError: (e) => assert(e === null || e === undefined, 'expected no error, got ' + ver(e)),
    throws(fn, esperado, m) {
      let error, lanzo = false;
      try { fn(); } catch (e) { error = e; lanzo = true; }
      assert(lanzo, m || 'expected an exception, got none');
      assert(coincide(error, esperado), m || 'expected ' + String(esperado) + ', got ' + ver(error));
    },
    doesNotThrow(fn, m) {
      try { fn(); } catch (e) { assert(false, 'expected no exception, got ' + ver(e)); }
      assert(true, m);
    },
    async rejects(p, esperado, m) {
      let error, lanzo = false;
      try { await (typeof p === 'function' ? p() : p); } catch (e) { error = e; lanzo = true; }
      assert(lanzo, m || 'expected a rejection, got none');
      assert(coincide(error, esperado), m || 'expected ' + String(esperado) + ', got ' + ver(error));
    },
    AssertionError,
  });
  const estricto = Object.assign((v, m) => assert(v, m), assert, {
    equal: assert.strictEqual, notEqual: assert.notStrictEqual,
    deepEqual: assert.deepStrictEqual, notDeepEqual: assert.notDeepStrictEqual,
  });
  assert.strict = estricto.strict = estricto;

  let archivo = '';
  let grupo = null;
  function test(nombre, opciones, fn) {
    if (typeof nombre === 'function') [nombre, fn] = [nombre.name || 'prueba', nombre];
    if (typeof opciones === 'function') fn = opciones;
    if (typeof fn !== 'function') return;
    if (opciones && (opciones.skip || opciones.todo)) return omitir(nombre);
    pruebas.push({ archivo, grupo, nombre: (grupo ? grupo.nombre + ' › ' : '') + nombre, fn });
  }
  let omitidas = 0;
  function omitir(nombre) { omitidas++; decir('omitida - ' + nombre); }
  function describe(nombre, opciones, fn) {
    if (typeof opciones === 'function') fn = opciones;
    const padre = grupo;
    grupo = { padre, nombre: (padre ? padre.nombre + ' › ' : '') + nombre, antes: [], despues: [] };
    try { fn(); } finally { grupo = padre; }
  }
  const raiz = { padre: null, antes: [], despues: [] };
  const ganchos = {
    beforeEach: (f) => (grupo || raiz).antes.push([archivo, f]),
    afterEach: (f) => (grupo || raiz).despues.push([archivo, f]),
    before: (f) => pruebas.push({ archivo, gancho: true, nombre: 'before', fn: f }),
    after: (f) => pruebas.push({ archivo, gancho: true, nombre: 'after', fn: f }),
  };
  Object.assign(test, ganchos, { test, it: test, describe, suite: describe, skip: omitir, todo: omitir });
  describe.skip = omitir;

  function load(name) {
    if (cache[name]) return cache[name].exports;
    const module = cache[name] = { exports: {} };
    if (name.endsWith('.json')) return module.exports = JSON.parse(files[name]);
    function require(id) {
      if (/^(node:)?assert$/.test(id)) return assert;
      if (/^(node:)?assert\/strict$/.test(id)) return estricto;
      if (id === 'node:test') return test;
      if (!id.startsWith('./') && !id.startsWith('../')) throw Error('Módulo no disponible: ' + id);
      const path = name.split('/').slice(0, -1);
      for (const item of id.split('/')) {
        if (item === '..') { if (!path.length) throw Error('Fuera del proyecto'); path.pop(); }
        else if (item !== '.' && item !== '') path.push(item);
      }
      const base = path.join('/');
      const file = [base, base + '.js', base + '.cjs', base + '.json', base + '/index.js'].find((n) => Object.hasOwn(files, n));
      if (!file) throw Error('No se encontró ' + id + ' (desde ' + name + ')');
      return load(file);
    }
    let fn;
    try {
      fn = Function('module', 'exports', 'require', '__filename', '__dirname', files[name]);
    } catch (e) {
      const esm = /^\s*(import\s[\s\S]*?from\s|import\s*['"]|export\s)/m.test(files[name]);
      throw Error(name + ': ' + (esm
        ? 'usa módulos ES (import/export). QuickJS aquí solo admite require y module.exports'
        : e.name + ': ' + e.message));
    }
    fn(module, module.exports, require, name, name.split('/').slice(0, -1).join('/'));
    return module.exports;
  }
  // Mensaje con la línea del archivo cuando la VM la da.
  const causa = (e) => (e && e.message !== undefined ? (e.name && e.name !== 'Error' ? e.name + ': ' : '') + e.message : ver(e));

  (async () => {
    const nombres = Object.keys(files).filter((n) => /\.test\.c?js$/.test(n)).sort();
    let correctas = 0;
    for (const name of nombres) {
      const previas = aserciones, desde = pruebas.length;
      archivo = name;
      let roto = false;
      try { load(name); } catch (e) {
        roto = true; fallos++; decir('not ok - ' + name + ': ' + causa(e));
      }
      for (const p of pruebas.slice(desde)) {
        const cadena = [];
        for (let g = p.grupo; g; g = g.padre) cadena.unshift(g);
        cadena.unshift(raiz);
        const propios = (k) => cadena.flatMap((g) => g[k]).filter(([a]) => a === name).map(([, f]) => f);
        try {
          if (!p.gancho) for (const f of propios('antes')) await f();
          await p.fn({ name: p.nombre, diagnostic: decir });
          if (!p.gancho) { correctas++; decir('ok - ' + p.nombre); }
        } catch (e) { fallos++; decir('not ok - ' + name + ' › ' + p.nombre + ': ' + causa(e)); }
        finally {
          if (!p.gancho) for (const f of propios('despues')) { try { await f(); } catch (e) { fallos++; decir('not ok - afterEach: ' + causa(e)); } }
        }
      }
      if (!roto && previas === aserciones) {
        fallos++; decir('not ok - ' + name + ': Sin aserciones');
      }
    }
    if (!nombres.length) { fallos++; decir('No hay pruebas (.test.js o .test.cjs)'); }
    globalThis.__informe = JSON.stringify({
      passed: fallos === 0 && aserciones > 0, aserciones, correctas, fallos, omitidas,
      // Primero los fallos: es lo que el agente necesita leer.
      output: [...salida.filter((l) => l.startsWith('not ok')), ...salida.filter((l) => !l.startsWith('not ok'))].join('\n').slice(0, 6000),
    });
  })();
}
''';
