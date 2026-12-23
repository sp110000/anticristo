import {newQuickJSWASMModuleFromVariant} from 'quickjs-emscripten-core';
import variant from '@jitl/quickjs-singlefile-cjs-release-sync';
import {suite} from './suite.js';

// `suite` se evalúa DENTRO de la VM. No se le expone ninguna función del
// anfitrión. La misma suite corre en la VM nativa (packages/anticristo_js).
self.onmessage=async ({data})=>{
  try {
    const engine=await newQuickJSWASMModuleFromVariant(variant);
    const vm=engine.newContext();
    try {
      vm.runtime.setMemoryLimit(64*1024*1024);
      vm.runtime.setMaxStackSize(512*1024);
      const deadline=Date.now()+5000;
      vm.runtime.setInterruptHandler(()=>Date.now()>deadline);
      const fallo=(r)=>{
        const err=vm.dump(r.error);
        r.error.dispose();
        return Error(String(err?.message || err).slice(0,1500));
      };
      const code='('+suite.toString()+')(JSON.parse('+JSON.stringify(JSON.stringify(data))+'))';
      const value=vm.evalCode(code);
      if(value.error) throw fallo(value);
      value.value.dispose();
      const jobs=vm.runtime.executePendingJobs();
      if(jobs.error) throw fallo(jobs);
      const h=vm.getProp(vm.global,'__informe');
      const texto=vm.dump(h);
      h.dispose();
      // Resumen directo (passed, output) y el informe completo para Dart.
      const informe=typeof texto==='string'?texto:null;
      const {passed=false,output='Sin resultado'}=informe?JSON.parse(informe):{};
      self.postMessage({passed,output,informe});
    } finally {vm.dispose();}
  } catch(e){self.postMessage({passed:false,output:String(e).slice(0,1600)});}
};
