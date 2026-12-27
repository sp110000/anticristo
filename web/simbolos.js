// Una sesión aislada por instantánea. No persiste texto ni comparte proyectos.
window.intelligenceSymbols = async (file, text) => {
  const lang = ({js:'javascript',jsx:'javascript',cjs:'javascript',mjs:'javascript',
    ts:'typescript',tsx:'tsx',py:'python',json:'json'})[file.split('.').pop().toLowerCase()];
  if (typeof lang !== 'string' || text.length > 500000) throw Error('Documento incompatible');
  const worker = new Worker(new URL('lenguaje_worker.js', document.baseURI));
  let seq = 0, timer;
  const send = (method, params, id) => worker.postMessage({jsonrpc:'2.0', method, params, id});
  function request(method, params) {
    return new Promise((resolve,reject)=>{
      const id = ++seq;
      worker.onerror = () => reject(Error('Motor no disponible'));
      worker.onmessage = ({data})=>{
        if (data.id !== id) return;
        clearTimeout(timer);
        if (data.error) reject(Error(data.error.message));
        else resolve(data.result);
      };
      timer = setTimeout(()=>reject(Error('Tiempo agotado')),10000);
      send(method,params,id);
    });
  }
  try {
    const uri = 'file:///editor/' + encodeURIComponent(file.split('/').pop());
    await request('initialize',{processId:null,rootUri:null,capabilities:{
      textDocument:{documentSymbol:{hierarchicalDocumentSymbolSupport:true}, diagnostic:{}}
    }});
    send('initialized',{});
    send('textDocument/didOpen',{textDocument:{uri,languageId:lang,version:1,text}});
    const params = {textDocument:{uri}};
    const symbols = await request('textDocument/documentSymbol',params);
    const {items} = await request('textDocument/diagnostic',params);
    send('textDocument/didClose',params);
    await request('shutdown',null);
    send('exit');
    return JSON.stringify({symbols,items});
  } finally {
    clearTimeout(timer);
    worker.terminate();
  }
};
