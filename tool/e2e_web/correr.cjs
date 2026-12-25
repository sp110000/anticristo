// Abre tool/e2e_web/prueba.html en Chromium (Playwright) y sale con código 1
// si alguna comprobación falla. Uso: node correr.cjs <url> [timeout_s]
const { chromium } = require('playwright');

(async () => {
  const url = process.argv[2];
  const limite = Number(process.argv[3] || 900) * 1000;
  // E2E_PERFIL: carpeta de perfil. En una ventana privada el navegador deja muy
  // poco sitio y un modelo de 1 GB no cabe.
  const navegador = process.env.E2E_PERFIL
    ? await chromium.launchPersistentContext(process.env.E2E_PERFIL)
    : await chromium.launch();
  const pagina = await navegador.newPage();
  pagina.on('console', (m) => { if (m.text().startsWith('[e2e]')) console.log(m.text()); });
  pagina.on('pageerror', (e) => console.log('[pageerror] ' + e.message));
  await pagina.goto(url);
  let r;
  try {
    await pagina.waitForFunction(() => window.E2E, null, { timeout: limite, polling: 1000 });
    r = await pagina.evaluate(() => window.E2E);
  } catch (e) {
    r = { ok: false, fallos: ['tiempo agotado: la prueba no terminó (¿el motor se colgó?)'] };
  }
  await navegador.close();
  if (!r.ok) {
    console.log('\n✗ Prueba e2e del motor web: FALLA');
    for (const f of r.fallos) console.log('  - ' + f);
    process.exit(1);
  }
  console.log('\n✓ Prueba e2e del motor web: todo en verde');
})();
