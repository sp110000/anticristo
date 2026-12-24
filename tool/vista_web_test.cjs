// Vista previa en Chromium con el service worker y la CSP de la app.
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const [dir, web] = process.argv.slice(2);
const csp = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; " +
  "connect-src 'self' data: blob:; worker-src 'self' blob:; object-src 'none'; base-uri 'self'; form-action 'none'";
const servidor = http.createServer((q, r) => {
  const n = decodeURIComponent(new URL(q.url, 'http://x').pathname).slice(1);
  if (!n) {
    r.setHeader('content-type', 'text/html');
    r.setHeader('content-security-policy', csp);
    return r.end('<!doctype html><title>app</title><iframe id="v" style="width:600px;height:400px"></iframe><script type="module" src="code_workspace.js"></script>');
  }
  const f = path.join(web, n);
  if (!f.startsWith(path.resolve(web)) || !fs.existsSync(f)) { r.statusCode = 404; return r.end(); }
  r.setHeader('content-type', n.endsWith('.js') ? 'text/javascript' : 'application/octet-stream');
  r.end(fs.readFileSync(f));
});
(async () => {
  await new Promise((ok) => servidor.listen(0, '127.0.0.1', ok));
  const url = `http://127.0.0.1:${servidor.address().port}/`;
  const nav = await chromium.launch();
  try {
    const p = await nav.newPage();
    await p.goto(url);
    await p.evaluate(async () => { await navigator.serviceWorker.register('coi_sw.js'); await navigator.serviceWorker.ready; });
    await p.reload();
    await p.waitForFunction(() => window.anticristoWorkspace && navigator.serviceWorker.controller);
    assert.equal(await p.evaluate(() => crossOriginIsolated), true);
    const politica = fs.readFileSync(dir + '/politica', 'utf8');
    await p.evaluate(() => { window.m = []; });
    const monta = (n, pol = politica) => p.evaluate(([h, pol]) =>
      anticristoWorkspace.montarVista(document.getElementById('v'), h, pol, (...a) => m.push(a)),
      [fs.readFileSync(`${dir}/${n}.vista`, 'utf8'), pol]);
    const espera = (t) => p.waitForFunction((t) => m.some((x) => x.join('|').includes(t)), t, { timeout: 8000 })
      .catch(async () => { throw Error(`falta «${t}»: ` + JSON.stringify(await p.evaluate(() => m), null, 1)); });
    await monta('index.html');
    for (const t of ['datos 42 1 clásico', 'tarde 7', 'red bloqueado', 'app aislada', 'cache cerrada', 'listo', 'a propósito']) await espera(t);
    const marco = p.frames().find((f) => f.url().includes('/vista/'));
    assert.equal(await marco.evaluate(() => document.getElementById('t').textContent), 'Hola, Ñandú');
    assert.equal(await marco.evaluate(() => getComputedStyle(document.getElementById('t')).color), 'rgb(1, 2, 3)');
    assert.equal(await marco.evaluate(() => document.getElementById('i').naturalWidth), 9);
    assert.equal(await marco.evaluate(() => origin), 'null');
    // No queda copia: abrir la dirección fuera del marco no enseña nada.
    assert.equal((await p.evaluate((u) => fetch(u).then((r) => r.status), marco.url())), 404);
    await marco.evaluate(() => document.getElementById('e').click());
    await espera('||otra.html');
    await monta('otra.html'); await espera('en otra');
    await monta('main.js'); await espera('node 5 2');
    // Una política que no aísle se rechaza.
    await monta('otra.html', "default-src 'self'");
    await p.waitForTimeout(300);
    const abierto = p.frames().find((f) => f.url().includes('/vista/'));
    assert.equal(await abierto.evaluate(() => document.body.textContent), 'Vista cerrada');
    console.log('Vista previa web: correcta');
  } finally { await nav.close(); servidor.close(); }
})().catch((e) => { console.error(e); process.exitCode = 1; servidor.close(); });
