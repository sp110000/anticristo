// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/testigos/testigo_js.dart
//
// Lo mismo que testigo_py.dart para JavaScript. Corre en la VM QuickJS de la app
// (también en el teléfono y en el navegador), sin red ni disco: carga los
// archivos del proyecto con su propio `require` y finge todo lo demás.

const testigoJs = r'''
const test = require('node:test');
const assert = require('node:assert/strict');
test('testigo', async () => {
  const [FICHA, CASOS, FUENTES, SIN_LINEAS] = JSON.parse(__DATOS__);
  const Fn = Function, decir = console.log, HUECO = 20000;
  const M = 'anticristo7f3a';
  const CARGAS = {
    'CWE-78': ['x; ' + M + ' ;', "x'; " + M + " ;'", 'x"; ' + M + ' ;"', '$(' + M + ')'],
    'CWE-95': [M, "';" + M + ";'", '";' + M + ';"', '`;' + M + ';`'],
    'CWE-89': ["x' OR " + M + ' --', 'x" OR ' + M + ' --', 'x OR ' + M],
    'CWE-79': ['<img src=x onerror=' + M + '>', '" onerror=' + M + ' x="'],
  };
  const SQL = /^\s*(select|insert|update|delete|with|replace)\b/i;
  let carga = M, cwe = '', golpes = [], activo = '', hondo = 0;

  function fuera(t, codigo) {
    let q = '';
    for (let i = 0; i < t.length; i++) {
      const c = t[i];
      if (t.startsWith(M, i)) {
        const antes = t.slice(0, i).trimEnd();
        if (codigo === 'CWE-78') {
          if (q !== "'" && /(^|[^\\])(\$\(|`)$/.test(antes)) return true;
          if (!q && (!antes || /(^|[^\\])[;|&(\n]$/.test(antes))) return true;
        } else if (!q) return true;
        i += M.length - 1;
      } else if (codigo === 'CWE-89') {
        if (q && c === q) { if (t[i + 1] === q) i++; else q = ''; }
        else if (!q && (c === "'" || c === '"')) q = c;
      } else if (c === '\\' && q !== (codigo === 'CWE-78' ? "'" : '-')) i++;
      else if (q) { if (c === q) q = ''; }
      else if (c === "'" || c === '"' || (c === '`' && codigo === 'CWE-95')) q = c;
    }
    return false;
  }
  // El motor del navegador no da la línea en una función de una sola línea ni al
  // asignar innerHTML: ahí cada llamada deja apuntada la suya (`marcar`).
  const LINEAS = !SIN_LINEAS && (() => {
    let pila = '';
    Fn('g', '\n'.repeat(HUECO) + '\nreturn (t) => g(t);')(() => { pila = new Error('x').stack; })(1);
    return new RegExp(':' + String(HUECO).slice(0, -1) + '\\d\\b').test(pila);
  })();
  const METODO = /(\?\.|\.)\s*(innerHTML|outerHTML)(?=\s*\+?=(?!=))|(\?\.|\.)\s*([A-Za-z_$][\w$]*)\s*\(|(new\s+)?(?<![\w$])(eval|Function|exec|execSync|execFile|execFileSync|spawn|spawnSync|fork|query|setTimeout|setInterval)\s*\(/g;
  function marcar(t, base) {
    if (LINEAS) return t;
    return t.split('\n').map((l, i) => {
      const n = base + i + 3; // la función añade dos líneas delante
      // Dentro de comillas o de un comentario no hay llamadas.
      const fuera_ = [];
      for (let k = 0, q = ''; k < l.length; k++) {
        fuera_[k] = !q;
        if (l[k] === '\\') fuera_[++k] = false;
        else if (q) { if (l[k] === q) q = ''; }
        else if (l[k] === '"' || l[k] === "'") q = l[k];
        else if (l.startsWith('//', k) && l[k - 1] !== ':') q = '\n';
      }
      return l.replace(METODO, (m, p1, html, p2, metodo, nuevo, suelta, donde) => {
        if (!fuera_[donde]) return m;
        const antes = l.slice(0, donde);
        if (html) return (p1 === '?.' ? '?.' : '') + "[(__l=" + n + ",'" + html + "')]";
        if (metodo) return antes.endsWith('.') ? m : (p2 === '?.' ? '?.' : '') + "[(__l=" + n + ",'" + metodo + "')](";
        if (nuevo) return 'new (__l=' + n + ',' + suelta + ')(';
        // `function exec(…)` y `query(sql) {` la declaran, no la llaman.
        if (/(\.|\bfunction\*?\s*)$/.test(antes) || /^\s*((static|async|get|set)\s+)*\*?\s*$/.test(antes) && /^[^()]*\)\s*\{/.test(l.slice(donde + m.length))) return m;
        return suelta + "[(__l=" + n + ",'call')](undefined,";
      });
    }).join('\n');
  }
  // Qué archivo y qué línea del proyecto han llamado al punto peligroso.
  function sitio() {
    if (!LINEAS) {
      const n = globalThis.__l, k = Math.floor(n / HUECO);
      return k > 0 && ORDEN[k - 1] ? [ORDEN[k - 1], n - k * HUECO - 2] : ['', 0];
    }
    for (const m of new Error('x').stack.matchAll(/:(\d+)(?::\d+)?\)?$/gm)) {
      const n = Number(m[1]), k = Math.floor(n / HUECO);
      if (k > 0 && ORDEN[k - 1]) return [ORDEN[k - 1], n - k * HUECO - 2];
    }
    return ['', 0];
  }
  function sumidero(tipo, texto) {
    if (tipo !== cwe) return;
    texto = String(texto);
    const [f, l] = sitio();
    if (f !== activo) return;
    let mal = texto.includes(M);
    if (mal && tipo === 'CWE-79') {
      mal = CARGAS[tipo].slice(0, 1).some((c) => texto.includes(c)) ||
        /<[^<>]*"\s*onerror=anticristo7f3a/.test(texto);
    } else if (mal) mal = fuera(texto, tipo);
    golpes.push([l, mal, texto.slice(0, 200), carga]);
  }

  // Vale por cualquier cosa: petición, conexión, elemento de la página.
  function U(nombre) {
    const yo = function () {};
    return new Proxy(yo, {
      get(_, k) {
        if (k === Symbol.toPrimitive || k === 'toString' || k === 'valueOf' || k === 'toJSON') return () => carga;
        if (k === Symbol.iterator) return function* () { yield U(''); };
        if (k === 'then' || typeof k === 'symbol') return undefined;
        if (k === 'length') return carga.length;
        if (k === 'prototype') return yo.prototype;
        if (k !== 'link' && k !== 'big' && k !== 'sub' && k !== 'bold' && typeof String.prototype[k] === 'function') return String.prototype[k].bind(carga);
        return U(String(k));
      },
      set(_, k, v) {
        if (k === 'innerHTML' || k === 'outerHTML') sumidero('CWE-79', v);
        return true;
      },
      apply(_, __, a) { return usar(nombre, a); },
      construct(_, a) { usar(nombre, a); return U(''); },
      has: () => true,
    });
  }
  function usar(nombre, a) {
    if (nombre === 'call') a = a.slice(1);
    if (typeof a[0] === 'string' && SQL.test(a[0])) sumidero('CWE-89', a[0]);
    if (nombre === 'write' || nombre === 'writeln') sumidero('CWE-79', a[0]);
    if (nombre === 'insertAdjacentHTML') sumidero('CWE-79', a[1]);
    // Manejadores: app.get('/ruta', (req, res) => …).
    for (const f of a) if (typeof f === 'function' && !esU(f)) llamar(f);
    return U('');
  }
  const esU = (f) => { try { return f.anticristo_ !== undefined; } catch (_) { return false; } };

  function llamar(f) {
    if (hondo > 3) return;
    hondo++;
    try {
      const n = Math.max(f.length, (String(f).match(/^[^(]*\(([^)]*)\)/) || ['', ''])[1].split(',').filter((x) => x.trim()).length);
      for (let v = 0; v <= Math.min(n, 5) + 1; v++) {
        // Todo comodín; uno a uno como texto de verdad; y todo texto.
        const a = Array.from({ length: n }, (_, i) => v === n + 1 || i === v - 1 ? carga : U(''));
        try {
          const r = f(...a);
          if (r && typeof r.then === 'function' && !esU(r)) r.then(() => {}, () => {});
          else if (r && typeof r.next === 'function' && !esU(r)) for (let i = 0; i < 20 && !r.next().done; i++);
        } catch (e) { ultimo = e; }
      }
    } finally { hondo--; }
  }
  let ultimo = null;

  function proceso() {
    const shell = (c) => { sumidero('CWE-78', c); return U(''); };
    const exe = (c, a, o) => {
      const op = [a, o].find((x) => x && !Array.isArray(x) && typeof x === 'object' && !esU(x));
      const args = Array.isArray(a) ? a.map(String) : [];
      if (op && op.shell) shell([c, ...args].join(' '));
      else if (/(^|[\\/])(ba|z|da)?sh$|cmd(\.exe)?$/.test(String(c)) && /^(-l?c|\/c)$/i.test(args[0] || '')) shell(args[1] || '');
      else if (cwe === 'CWE-78') {
        const [f, l] = sitio();
        if (f === activo) golpes.push([l, false, [c, ...args].join(' ').slice(0, 200), carga]);
      }
      return U('');
    };
    const conCb = (g) => (...a) => { const r = g(...a); const cb = a[a.length - 1]; if (typeof cb === 'function' && !esU(cb)) llamar(cb); return r; };
    return { exec: conCb(shell), execSync: (c) => { shell(c); return '1'; }, spawn: exe, spawnSync: exe,
      execFile: conCb(exe), execFileSync: exe, fork: exe };
  }
  const HIJO = proceso();

  // import/export → require/exports, línea a línea para no mover ninguna.
  function comun(t) {
    if (!/^\s*(import|export)\b/m.test(t)) return t;
    const saltos = (s) => '\n'.repeat((s.match(/\n/g) || []).length);
    return t
      .replace(/^(\s*)import\s+([\w$]+)\s*,\s*\{([^}]*)\}\s*from\s*(['"][^'"]+['"])/gm, (m, e, d, l, r) => e + 'const ' + d + '=__def(require(' + r + ')),{' + l.replace(/\s+as\s+/g, ':').replace(/\n/g, ' ') + '}=require(' + r + ')' + saltos(m))
      .replace(/^(\s*)import\s*\{([^}]*)\}\s*from\s*(['"][^'"]+['"])/gm, (m, e, l, r) => e + 'const {' + l.replace(/\s+as\s+/g, ':').replace(/\n/g, ' ') + '}=require(' + r + ')' + saltos(m))
      .replace(/^(\s*)import\s*\*\s*as\s+([\w$]+)\s+from\s*(['"][^'"]+['"])/gm, '$1const $2=require($3)')
      .replace(/^(\s*)import\s+([\w$]+)\s+from\s*(['"][^'"]+['"])/gm, '$1const $2=__def(require($3))')
      .replace(/^(\s*)import\s*(['"][^'"]+['"])/gm, '$1require($2)')
      .replace(/^(\s*)export\s*\{[^}]*\}(\s*from\s*['"][^'"]+['"])?/gm, saltos)
      .replace(/^(\s*)export\s*\*.*$/gm, '')
      .replace(/^(\s*)export\s+default\s+(async\s+)?(function|class)(\s+[\w$]+)/gm, '$1$2$3$4')
      .replace(/^(\s*)export\s+default\s+/gm, '$1module.exports.default=')
      .replace(/^(\s*)export\s+/gm, '$1')
      .replace(/\bimport\.meta\.\w+/g, "'x'");
  }
  const ORDEN = Object.keys(FUENTES);
  let cache = {};
  function cargar(ruta) {
    if (cache[ruta]) return cache[ruta].exports;
    const m = cache[ruta] = { exports: {} };
    if (ruta.endsWith('.json')) return m.exports = JSON.parse(FUENTES[ruta]);
    const req = (id) => {
      if (/^(node:)?child_process$/.test(id)) return HIJO;
      if (/^(node:)?util$/.test(id)) return { promisify: (f) => async (...a) => f(...a), inspect: String, format: (...a) => a.join(' ') };
      if (!/^\.\.?\//.test(id)) return U(id);
      const p = ruta.split('/').slice(0, -1);
      for (const x of id.split('/')) { if (x === '..') p.pop(); else if (x !== '.' && x) p.push(x); }
      const b = p.join('/');
      const f = [b, b + '.js', b + '.cjs', b + '.mjs', b + '.json', b + '/index.js'].find((n) => Object.hasOwn(FUENTES, n));
      return f ? cargar(f) : U(id);
    };
    const t = comun(FUENTES[ruta]);
    // Lo declarado arriba del todo también se llama, se exporte o no.
    const nombres = [...new Set([...t.matchAll(/^(?:async\s+)?(?:function\s*\*?|class|const|let|var)\s+([\w$]+)/gm)].map((x) => x[1]))];
    const cola = '\n;__expone({' + nombres.map((n) => n + ':typeof ' + n + "==='undefined'?undefined:" + n).join(',') + '});';
    const base = HUECO * (ORDEN.indexOf(ruta) + 1);
    const crear = (x) => Fn('module', 'exports', 'require', '__filename', '__dirname', '__expone', '__def',
      '\n'.repeat(base) + x + cola);
    let f;
    try { f = crear(marcar(t, base)); } catch (e) { f = crear(t); }
    f(m, m.exports, req, ruta, ruta.split('/').slice(0, -1).join('/'),
      (o) => { m.sueltos = o; }, (x) => (x && x.default !== undefined && !esU(x) ? x.default : x));
    return m.exports;
  }
  function funciones(ruta) {
    const out = {}, m = cache[ruta];
    const anadir = (n, v) => {
      if (typeof v !== 'function' || esU(v) || n in out) return;
      if (/^class\b/.test(Fn.prototype.toString.call(v))) {
        for (const k of Object.getOwnPropertyNames(v.prototype)) {
          if (k === 'constructor') continue;
          out[n + '.' + k] = (...a) => {
            let o;
            try { o = new v(...Array.from({ length: v.length }, () => U(''))); } catch (_) { o = Object.create(v.prototype); }
            return (/#\w/.test(String(v)) ? o : new Proxy(o, { get: (t, p, r) => (p in t ? Reflect.get(t, p, r) : U(String(p))) }))[k](...a);
          };
          Object.defineProperty(out[n + '.' + k], 'length', { value: v.prototype[k].length || 0 });
        }
        for (const k of Object.getOwnPropertyNames(v)) if (typeof v[k] === 'function' && k !== 'prototype') out[n + '.' + k] = v[k].bind(v);
      } else out[n] = v;
    };
    for (const [n, v] of Object.entries(m.sueltos || {})) anadir(n, v);
    const e = m.exports;
    if (typeof e === 'function') anadir(Object.keys(out).find((n) => out[n] === e) || 'module.exports', e);
    if (e && !esU(e)) for (const n of Object.keys(e)) if (!Object.values(out).includes(e[n])) anadir(n, e[n]);
    return out;
  }

  const g = globalThis;
  g.__l = 0;
  g.eval = (s) => { sumidero('CWE-95', s); return 1; };
  g.Function = new Proxy(Fn, {
    apply(t, _, a) { sumidero('CWE-95', a[a.length - 1]); return () => 1; },
    construct(t, a) { sumidero('CWE-95', a[a.length - 1]); return () => 1; },
  });
  g.setTimeout = g.setInterval = g.setImmediate = g.requestAnimationFrame = (f) => {
    if (typeof f === 'string') sumidero('CWE-95', f);
    else if (typeof f === 'function') Promise.resolve().then(() => llamar(f));
    return 1;
  };
  g.clearTimeout = g.clearInterval = () => {};
  g.window = g.document = undefined;
  for (const n of ['window', 'document', 'process', 'localStorage', 'sessionStorage', 'location', 'navigator', 'fetch', 'Buffer', 'URL', 'URLSearchParams', 'FormData', 'XMLHttpRequest', 'WebSocket']) g[n] = U(n);

  const salida = [];
  for (const [i, caso] of CASOS.entries()) {
    let r = null, visto = null;
    const todos = [];
    ultimo = null;
    ({ cwe, archivo: activo } = caso);
    // `sql = …` y, más abajo, `db.query(sql)`: también es este fallo.
    const lineas = (FUENTES[activo] || '').split('\n');
    const nombre_ = caso.linea ? (lineas[caso.linea - 1] || '').match(/^\s*(?:const\s+|let\s+|var\s+)?([\w$]+)\s*\+?=(?![=>])/) : null;
    const suya = (l) => l >= caso.linea && l <= caso.hasta || nombre_ && l > caso.hasta &&
      lineas.slice(l - 1, l + 3).join('\n').split(/[^\w$]+/).includes(nombre_[1]);
    try {
      for (carga of CARGAS[cwe]) {
        // Al cargar el archivo también puede ejecutarse la línea.
        const mira = async (nombre, hacer) => {
          golpes = [];
          hacer();
          for (let k = 0; k < 20; k++) await null;
          for (const [linea, mal, texto, dato] of golpes) {
            if (caso.linea && !suya(linea)) continue;
            if (mal && !caso.linea) {
              const x = [linea, texto.slice(0, 160), dato];
              if (todos.length < 60 && !todos.some((y) => y[0] === x[0] && y[1] === x[1])) todos.push(x);
              continue;
            }
            const x = { estado: mal ? 'dispara' : 'protegida', funcion: nombre, linea, texto, dato };
            if (mal) { r = x; return; }
            visto = visto || x;
          }
        };
        cache = {};
        await mira('', () => cargar(activo));
        const fs = funciones(activo);
        if (caso.funcion && !(caso.funcion in fs)) { r = { estado: 'rota', texto: 'Ya no existe ' + caso.funcion }; break; }
        for (const n of Object.keys(fs).slice(0, 80)) {
          if (r) break;
          if (caso.funcion && n !== caso.funcion) continue;
          await mira(n, () => llamar(fs[n]));
        }
        if (r) break;
      }
    } catch (e) { r = { estado: 'rota', texto: String(e && e.name) + ': ' + String(e && e.message).slice(0, 200) }; }
    if (!r && todos.length) r = { estado: 'dispara', funcion: caso.funcion, golpes: todos };
    if (!r && ultimo && !caso.linea && ultimo.name === 'ReferenceError') r = { estado: 'rota', texto: ultimo.name + ': ' + ultimo.message };
    r = r || visto || { estado: 'noLlega', texto: ultimo ? String(ultimo.message).slice(0, 200) : '' };
    salida.push([i, { ...r, hasta: caso.hasta, texto: (r.texto || '').slice(0, 160) }]);
  }
  // La consola de la VM recorta cada línea: va en trozos.
  const todo = JSON.stringify(salida);
  for (let i = 0; i < todo.length; i += 150) decir(FICHA + todo.slice(i, i + 150));
  assert.ok(true);
});
''';
