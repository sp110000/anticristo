// Primer envío en la web compilada, sin modelo instalado.
const { firefox, chromium } = require('playwright');
const assert = require('node:assert/strict');

async function comprobar(motor) {
  const browser = await motor.launch();
  try {
    const page = await browser.newPage({ viewport: {width:1280, height:636}, colorScheme:'dark' });
    const errores = [];
    page.on('pageerror', e => {
      console.log(motor.name(), e.name, e.message, e.stack?.slice(0,400));
      if (motor.name()==='firefox' && e.message.trim()==='The operation was aborted.') return;
      errores.push(e.message);
    });
    async function abrir() {
      await page.goto(process.argv[2] || 'http://127.0.0.1:8188/');
      const h = page.locator('flt-semantics-placeholder');
      await h.waitFor({state:'attached', timeout:60000});
      await h.evaluate(e => e.click());
    }
    const esperar = async (patron) => {
      for(let i=0;i<100;i++) {
        const texto = await page.evaluate(() => [...document.querySelectorAll('flt-semantics, flt-semantics *')]
          .map(e => [e.getAttribute('aria-label'),e.getAttribute('title'),e.textContent].join(' ')).join('\n'));
        if (/No se pudo abrir el chat|Chat temporal/.test(texto)) throw Error(texto.slice(-1200));
        if (patron.test(texto)) return;
        if(i===99) throw Error('Falta '+patron+' '+texto.slice(-1200)+' '+errores.join());
        await page.waitForTimeout(300);
      }
    };
    await abrir();
    await esperar(/Qué quieres hacer/);
    const boton = page.getByRole('button', {name:/Enviar mensaje/}).first();
    await boton.waitFor({timeout:15000});
    // Al terminar la detección del motor aparece la tarjeta de descarga
    // y se desplaza el campo. Esperar al diseño definitivo antes del clic.
    await esperar(/Descargar IA|Elegir otra/);
    await page.waitForTimeout(1200);
    const b = await boton.boundingBox();
    await page.mouse.click(b.x-150,b.y+b.height/2);
    await page.waitForTimeout(300);
    await page.keyboard.type('jjj',{delay:90});
    await page.waitForFunction(() => [...document.querySelectorAll('input,textarea')].some(e=>e.value.includes('jjj')), null, {timeout:5000});
    const destino = await boton.boundingBox();
    await page.mouse.click(destino.x+destino.width/2,destino.y+destino.height/2);
    await esperar(/Escribe tu mensaje|Buscar en internet|No hay ningún modelo/);
    await esperar(/jjj/);
    await page.waitForTimeout(800);
    await page.goto('about:blank');
    await abrir();
    await esperar(/jjj/);
    assert.deepEqual(errores, []);
    console.log(motor.name(), 'primer mensaje guardado y recuperado');
  } finally { await browser.close(); }
}
(async()=>{for(const b of [firefox,chromium]) await comprobar(b)})().catch(e=>{console.error(e);process.exitCode=1});
