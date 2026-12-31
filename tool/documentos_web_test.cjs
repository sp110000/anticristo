// Documentos en la web de verdad (build/web en Chromium): se sueltan archivos en
// la ventana, se importan y se abren. Uso: node tool/documentos_web_test.cjs [url]
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const url = process.argv[2] || 'http://127.0.0.1:8188/';
const dir = path.join(__dirname, '../test/rag_eval/archivos');
const casos = [
  // archivo, algo que solo se ve si se ha leído bien
  ['inventario.xlsx', /inventario/i],
  ['contrato.docx', /contrato/i],
  ['informe_ventas.pdf', /ventas/i],
  ['chayuan_zh.pdf', /[\u4e00-\u9fff]{4}/],
];

(async () => {
  const navegador = await chromium.launch();
  try {
    const p = await navegador.newPage({ viewport: { width: 1100, height: 800 } });
    const errores = [];
    p.on('pageerror', (e) => errores.push(e.message));
    await p.goto(url);
    // Flutter dibuja en un lienzo: el árbol de accesibilidad da los textos.
    const semantica = p.locator('flt-semantics-placeholder');
    await semantica.waitFor({ state: 'attached', timeout: 60000 });
    await semantica.evaluate((e) => e.click());
    await p.locator('flt-semantics').first().waitFor({ state: 'attached' });
    const texto = () => p.evaluate(() =>
      [...document.querySelectorAll('flt-semantics, flt-semantics *')]
        .map((e) => (e.getAttribute('aria-label') || '') + ' ' +
          [...e.childNodes].filter((n) => n.nodeType === 3).map((n) => n.data).join(' '))
        .join('\n'));
    const esperar = async (re, que) => {
      for (let i = 0; i < 120; i++) {
        if (re.test(await texto())) return;
        await p.waitForTimeout(500);
      }
      if (process.env.CAPTURA) await p.screenshot({ path: process.env.CAPTURA });
      throw new Error(`no aparece ${que}. En pantalla:\n${(await texto()).slice(0, 1500)}`);
    };
    await p.waitForTimeout(1500);

    const datos = casos.map(([n]) => [n, fs.readFileSync(path.join(dir, n)).toString('base64')]);
    await p.evaluate((lista) => {
      const dt = new DataTransfer();
      for (const [n, b] of lista) {
        dt.items.add(new File([Uint8Array.from(atob(b), (c) => c.charCodeAt(0))], n));
      }
      window.dispatchEvent(new DragEvent('drop', { dataTransfer: dt, bubbles: true, cancelable: true }));
    }, datos);

    for (const [n] of casos) {
      await esperar(new RegExp(n.replace('.', '\\.')), n);
      console.log('importado ' + n);
    }
    for (const [n, re] of casos) {
      // Esperar a que el navegador anidado reconstruya la lista antes
      // de elegir entre etiquetas ARIA y nodos de texto.
      await esperar(new RegExp(n.replace('.', '\\.')), 'fila de ' + n);
      const fila = p.locator('flt-semantics', { hasText: n }).last();
      const conEtiqueta = p.locator(`flt-semantics[aria-label*="${n}"]`).last();
      await conEtiqueta.or(fila).last().click({ force: true });
      await p.waitForTimeout(1200);
      // El PDF se abre por su página; el texto leído está detrás de un botón.
      if (n.endsWith('.pdf')) {
        await esperar(new RegExp('Página 1 de ' + n.replace('.', '\\.')), 'la página de ' + n);
        await p.getByRole('button', { name: 'Leer texto' }).click();
        await p.waitForTimeout(800);
      }
      const t = (await texto()).replaceAll(n, '');
      assert.match(t, re, `el contenido de ${n} no se ve`);
      console.log('abierto ' + n);
      if (process.env.CAPTURA && n.endsWith('.pdf')) {
        await p.screenshot({ path: `${process.env.CAPTURA}.${n}.png` });
      }
      // El panel lateral también tiene botones antes del visor.
      await p.getByRole('button', { name: /^(Back|Atrás|Volver|Regresar)$/i }).last().click();
      await esperar(n === casos[0][0] ? /contrato\.docx/ : /inventario\.xlsx/, 'lista tras cerrar ' + n);
    }
    if (process.env.CAPTURA) await p.screenshot({ path: process.env.CAPTURA });
    assert.deepEqual(errores, []);
    console.log('✓ documentos en la web');
  } finally {
    await navegador.close();
  }
})().catch((e) => { console.error(e.message ?? e); process.exitCode = 1; });
