// Revisión de seguridad en la web de verdad (build/web en Chromium): abre un ZIP,
// demuestra los fallos con el motor de JavaScript del navegador y arregla uno sin
// modelo. Uso: node tool/seguridad_web_test.cjs [url]
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const url = process.argv[2] || 'http://127.0.0.1:8188/';
const archivos = {
  'src/red.js': "const { exec } = require('child_process');\nconst app = require('express')();\n\n"
    + "app.get('/ping', (req, res) => {\n  exec(`ping -c1 ${req.query.host}`, (e, s) => res.send(s));\n});\n",
  'src/saludo.js': "module.exports = function saluda(caja, nombre) {\n  caja.innerHTML = '<b>' + nombre + '</b>';\n};\n",
  'src/leer.js': 'module.exports = (texto) => eval(texto);\n',
  'test/leer.test.js': "const test = require('node:test');\nconst assert = require('node:assert');\n"
    + "const leer = require('../src/leer');\ntest('lista', () => assert.deepEqual(leer('[1,2]'), [1, 2]));\n",
  'package.json': '{"dependencies":{"lodash":"4.17.20"}}\n',
};

(async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'seguridad-web-'));
  const navegador = await chromium.launch();
  try {
    for (const [n, t] of Object.entries(archivos)) {
      fs.mkdirSync(path.dirname(path.join(dir, n)), { recursive: true });
      fs.writeFileSync(path.join(dir, n), t);
    }
    execFileSync('python3', ['-m', 'zipfile', '-c', 'p.zip', ...new Set(Object.keys(archivos).map((n) => n.split('/')[0]))], { cwd: dir });

    const p = await navegador.newPage({ viewport: { width: 1300, height: 1600 } });
    const errores = [];
    p.on('pageerror', (e) => errores.push(e.message));
    p.on('response', (r) => { if (r.status() >= 400) errores.push(`${r.status()} ${r.url()}`); });
    await p.goto(url);
    const semantica = p.locator('flt-semantics-placeholder');
    await semantica.waitFor({ state: 'attached', timeout: 60000 });
    await semantica.evaluate((e) => e.click());
    const texto = () => p.evaluate(() => [...document.querySelectorAll('flt-semantics')]
      .map((e) => (e.getAttribute('aria-label') || '') + ' ' + (e.textContent || '')).join('\n'));
    const esperar = async (re) => {
      for (let i = 0; i < 120; i++) {
        if (re.test(await texto())) return;
        await p.waitForTimeout(250);
      }
      throw new Error(`no aparece ${re}. En pantalla:\n${(await texto()).slice(0, 3000)}`);
    };
    const tocar = async (re) => {
      const l = p.getByRole('button', { name: re }).or(p.getByRole('menuitem', { name: re })).or(p.getByText(re)).first();
      await l.waitFor({ state: 'attached' });
      // Mientras se abre un proyecto los botones están desactivados.
      for (let i = 0; i < 120 && await l.getAttribute('aria-disabled') === 'true'; i++) {
        await p.waitForTimeout(100);
      }
      // Un menú que aún se despliega mueve sus opciones: se pulsa cuando paran.
      let c = await l.boundingBox();
      for (let i = 0, quieto = 0; i < 100 && quieto < 3; i++) {
        await p.waitForTimeout(50);
        const d = await l.boundingBox();
        quieto = c && d && c.x === d.x && c.y === d.y && c.width === d.width && c.height === d.height ? quieto + 1 : 0;
        c = d;
      }
      await p.mouse.click(c.x + Math.min(c.width / 2, 200), c.y + Math.min(c.height / 2, 20));
      await p.waitForTimeout(600);
    };

    await tocar(/^Seleccionar proyecto/);
    const selector = p.waitForEvent('filechooser');
    await tocar(/ZIP/);
    await (await selector).setFiles(path.join(dir, 'p.zip'));
    // Está en el menú de herramientas del proyecto cuando no cabe en la barra.
    await esperar(/Herramientas del proyecto|Revisar la seguridad/);
    if (!/Revisar la seguridad/.test(await texto())) await tocar(/Herramientas del proyecto/);
    await tocar(/Revisar la seguridad/);
    await esperar(/Conviene mirar 4 sitios/);
    for (const re of [/shell concatenando[^]*?confirmado/, /eval\(\) ejecuta[^]*?confirmado/,
      /innerHTML abre XSS[^]*?confirmado/, /lodash 4\.17\.20 tiene/]) await esperar(re);
    assert.doesNotMatch(await texto(), /por comprobar · /, 'algo ha quedado sin demostrar');
    console.log('demostrados los tres fallos');

    await tocar(/eval\(\) ejecuta/);
    await esperar(/es vulnerable: se ejecuta como código/);
    await tocar(/^Arreglar/);
    await tocar(/^Ejecutar agente/);
    await esperar(/demostrado y cerrado[^]*Las pruebas del proyecto pasan por esa línea/);
    console.log('arreglado y verificado sin modelo');
    assert.deepEqual(errores, []);
  } finally {
    await navegador.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
