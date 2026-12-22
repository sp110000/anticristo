import {newQuickJSWASMModuleFromVariant} from 'quickjs-emscripten-core';
import variant from '@jitl/quickjs-singlefile-cjs-release-sync';

// This function is evaluated INSIDE the guest VM. No host functions are exposed.
function suite(files) {
  const cache = Object.create(null);
  let count = 0;
  function assert(value, message) {
    if (!value) throw Error(message || 'Assertion failed');
    count++;
  }
  assert.ok = assert;
  assert.strictEqual = assert.equal = (a,b) =>
    assert(Object.is(a,b),'expected '+b+', got '+a);
  assert.notStrictEqual = (a,b)=>assert(!Object.is(a,b));
  function test(label,fn) {
    try {
      const result=fn();
      if (result && typeof result.then==='function') throw Error('Solo pruebas síncronas');
    } catch(e) {throw Error(label+': '+e.message);}
  }
  test.test=test;
  function load(name) {
    if (cache[name]) return cache[name].exports;
    const module=cache[name]={exports:{}};
    function require(id) {
      if (/^(node:)?assert(\/strict)?$/.test(id)) return assert;
      if (id==='node:test') return test;
      if (!id.startsWith('./') && !id.startsWith('../')) throw Error('Módulo no disponible: '+id);
      const path=name.split('/').slice(0,-1);
      for(const item of id.split('/')) {
        if(item==='..') {if(!path.length) throw Error('Fuera del proyecto');path.pop();}
        else if(item!=='.') path.push(item);
      }
      const base=path.join('/');
      const file=[base,base+'.js',base+'.cjs',base+'/index.js'].find(n=>Object.hasOwn(files,n));
      if(!file) throw Error('No se encontró '+id);
      return load(file);
    }
    Function('module','exports','require',files[name])(module,module.exports,require);
    return module.exports;
  }
  for(const name of Object.keys(files).filter(n=>/\.test\.c?js$/.test(n))) {
    const prior=count;
    try {
      load(name);
      if(prior===count) throw Error('Sin aserciones síncronas compatibles');
    } catch(e) {throw Error(name+': '+e.message);}
  }
  if(!count) throw Error('No hay pruebas');
  return count;
}
self.onmessage=async ({data})=>{
  try {
    const engine=await newQuickJSWASMModuleFromVariant(variant);
    const vm=engine.newContext();
    try {
      vm.runtime.setMemoryLimit(48*1024*1024);
      vm.runtime.setMaxStackSize(512*1024);
      const deadline=Date.now()+3000;
      vm.runtime.setInterruptHandler(()=>Date.now()>deadline);
      const code='('+suite.toString()+')(JSON.parse('+JSON.stringify(JSON.stringify(data))+'))';
      const value=vm.evalCode(code);
      if(value.error) {
        const err=vm.dump(value.error);
        value.error.dispose();
        throw Error(String(err?.message || err).slice(0,1500));
      }
      const count=vm.getNumber(value.value);
      value.value.dispose();
      self.postMessage({passed:true,output:count+' aserciones correctas en QuickJS'});
    } finally {vm.dispose();}
  } catch(e){self.postMessage({passed:false,output:String(e).slice(0,1600)});}
};
