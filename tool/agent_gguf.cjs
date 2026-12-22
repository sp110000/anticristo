const { chromium } = require('playwright');
const readline = require('node:readline');
(async () => {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage();
    page.on('pageerror', e => console.error(e.message));
    await page.goto(process.argv[2]);
    await page.waitForFunction(() => !!globalThis.vierordt);
    await page.evaluate(async () => {
      if (!await globalThis.vierordt.load(new URL('agent.gguf', location.href).href, 4096))
        throw Error('Error al cargar GGUF');
    });
    for await (const prompt of readline.createInterface({input: process.stdin})) {
      const answer = await page.evaluate(q => globalThis.vierordt.complete(
        q, 180, 0, 1.02, 64, ['<|im_end|>', '<|endoftext|>', '<|im_start|>'], () => {}),
        JSON.parse(prompt));
      console.log(JSON.stringify(answer));
    }
  } finally { await browser.close(); }
})().catch(e => { console.error(e); process.exitCode = 1; });
