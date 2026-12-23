// Abre tool/benchmark/web/bench.html en Chromium (Playwright) e imprime el
// JSON de window.BENCH. Uso: node bench_web.cjs <url> [timeout_s]
const { chromium } = require('playwright');
(async () => {
  const navegador = await chromium.launch();
  const pagina = await navegador.newPage();
  pagina.on('pageerror', (e) => console.error('[pageerror] ' + e.message));
  await pagina.goto(process.argv[2]);
  await pagina.waitForFunction(() => window.BENCH, null,
    { timeout: Number(process.argv[3] || 1800) * 1000, polling: 1000 });
  const r = await pagina.evaluate(() => window.BENCH);
  r.navegador = 'Chromium ' + navegador.version();
  await navegador.close();
  console.log(JSON.stringify(r, null, 1));
  process.exit(r.ok ? 0 : 1);
})();
