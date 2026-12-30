const { chromium, firefox } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {execFileSync} = require('node:child_process');
async function comprobar(motor) {
 console.log('Code ·', motor.name());
 const browser=await motor.launch();
 try {
   const page=await browser.newPage({viewport:{width:390,height:840}});
   page.on('pageerror',e=>console.error(e));
   await page.goto('http://127.0.0.1:8188/');
   // El puente JS ya existe antes de la posible recarga de aislamiento.
   // Esperar al motor evita perder el selector ZIP al cambiar de documento.
   await page.locator('flt-semantics-placeholder').waitFor({state:'attached', timeout:60000});
   await page.waitForFunction(()=>!!window.anticristoWorkspace);
   const tmp=fs.mkdtempSync('/tmp/intelligence-zip-');
   try {
     execFileSync('git',['archive','--format=zip','--prefix=anticristo/','-o',tmp+'/repo.zip','HEAD']);
     execFileSync('python3',['-c',`import zipfile,sys
with zipfile.ZipFile(sys.argv[1],'w',allowZip64=True) as z:
 z.writestr('repo/modelo.gguf',bytes(70*1024*1024))
 z.writestr('repo/lib/main.dart','void main() {}',compress_type=zipfile.ZIP_DEFLATED)
`,tmp+'/pesado.zip']);
     for(const name of ['repo','pesado']){
       const choice=page.waitForEvent('filechooser');
       const loaded=page.evaluate(async()=>{
         const s=await window.intelligenceFiles('zip');
         const index=s.rows.findIndex(([path])=>path==='lib/main.dart');
         return [s.rows.length,new TextDecoder().decode(await s.read(index)).includes('main(')];
       });
       await (await choice).setFiles(tmp+'/'+name+'.zip');
       const [entries,ok]=await loaded;
       assert(ok);
       console.log('ZIP',name,entries,'entradas: lib/main.dart correcto');
     }
     const p=await browser.newPage({viewport:{width:1300,height:1100}});
     await p.goto('http://127.0.0.1:8188/');
    const semantica = p.locator('flt-semantics-placeholder');
    await semantica.waitFor({ state: 'attached', timeout: 60000 });
    await semantica.evaluate((e) => e.click());
    const texto = () => p.evaluate(() => [...document.querySelectorAll('flt-semantics')]
      .map((e) => (e.getAttribute('aria-label') || '') + ' ' + (e.textContent || '')).join('\n'));
    const esperar = async (re) => {
      for (let i = 0; i < 360; i++) {
        if (re.test(await texto())) return;
        await p.waitForTimeout(250);
      }
      throw new Error(`no aparece ${re}. En pantalla:\n${(await texto()).slice(0, 3000)}`);
    };
    const tocar = async (re) => {
      const l = p.getByRole('button', { name: re }).or(p.getByText(re)).first();
      await l.waitFor({ state: 'attached' });
      // Mientras se abre un proyecto los botones están desactivados.
      for (let i = 0; i < 120 && await l.getAttribute('aria-disabled') === 'true'; i++) {
        await p.waitForTimeout(100);
      }
      const c = await l.boundingBox();
      await p.mouse.click(c.x + Math.min(c.width / 2, 200), c.y + Math.min(c.height / 2, 20));
      await p.waitForTimeout(600);
    };

    await tocar(/^(?:Intelligence )?Code/);
    const selector = p.waitForEvent('filechooser');
    await tocar(/ZIP/);

     await (await selector).setFiles(tmp+'/repo.zip');
     await esperar(/Elegir código para editar|\d+ archivos ·/);
     if (/Elegir código para editar/.test(await texto())) {
       await tocar(/Abrir grupo 1/);
       await esperar(/\d+ archivos ·/);
     }
     const resumen=(await texto()).match(/\d+ archivos ·/)[0];
     console.log('Code: repo real abierto desde la interfaz',resumen);
     await p.close();
   } finally {fs.rmSync(tmp,{recursive:true,force:true});}
   const map = (file,src)=>page.evaluate(async ([f,s])=>
     JSON.parse(await window.intelligenceSymbols(f,s)),[file,src]);
   for(const [file,src] of [
     ['a.js','// function fake() {}\nfunction real() {}'],
     ['a.jsx','const real = <b/>;'],['a.ts','interface real {}'],
     ['a.tsx','const real = () => <b/>;'],['a.py','def real():\n    pass'],
     ['a.json','{"real":true}']
   ]) {
     const tree = await map(file,src);
     assert.equal(tree.items.length,0,file);
     assert.equal(tree.symbols.length,1,file);
     assert.match(tree.symbols[0].name,/real/);
     if(file==='a.js') assert.equal(tree.symbols[0].selectionRange.start.line,1);
   }
   assert((await map('a.js','function broken( {')).items.length>0);
   console.log('Tree-sitter LSP OK');
   const run=files=>page.evaluate(async data=>JSON.parse(
      await window.anticristoWorkspace.test(JSON.stringify(data))),files);
   const sample={'lib/add.js':'module.exports=(a,b)=>a-b;',
    'lib/add.test.js':"require('node:assert/strict').strictEqual(require('./add')(1,2),3)"};
   const bad=await run(sample);
   console.log(bad);
   assert.match(bad.output,/expected 3, got -1/);
   sample['lib/add.js']='module.exports=(a,b)=>a+b;';
   assert((await run(sample)).passed);
   assert((await run({'safe.test.js':"const a=require('assert');a(typeof fetch==='undefined');a(typeof document==='undefined');a(typeof process==='undefined')"})).passed);
   assert(!(await run({'empty.test.js':''})).passed);
   assert(!(await run({'bad.test.js':'while(true){}'})).passed);
   for(const patch of [true,false]){
     const file=page.waitForEvent('download');
     await page.evaluate(p=>window.anticristoWorkspace.download(JSON.stringify({'lib/add.js':['a-b','a+b']}),p),patch);
     const path=await (await file).path();
     if(patch){
       const cwd=fs.mkdtempSync('/tmp/patch-');
       fs.mkdirSync(cwd+'/lib');
       fs.writeFileSync(cwd+'/lib/add.js','a-b');
       execFileSync('git',['apply',path],{cwd});
       assert.equal(fs.readFileSync(cwd+'/lib/add.js','utf8'),'a+b');
     }else assert.equal(execFileSync('unzip',['-p',path,'lib/add.js']).toString(),'a+b');
   }
   console.log('QuickJS, ZIP y git apply correctos');
 }finally{await browser.close();}
}
(async()=>{ for (const motor of [chromium, firefox]) await comprobar(motor); })().catch(e=>{console.error(e);process.exitCode=1});
