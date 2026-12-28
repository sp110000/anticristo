const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {execFileSync} = require('node:child_process');
(async()=>{
 const browser=await chromium.launch();
 try {
   const page=await browser.newPage({viewport:{width:390,height:840}});
   page.on('pageerror',e=>console.error(e));
   await page.goto('http://127.0.0.1:8188/');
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
})().catch(e=>{console.error(e);process.exitCode=1});
