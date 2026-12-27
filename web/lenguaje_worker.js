// Servidor LSP local de lectura. El transporte JSON-RPC usa postMessage.
importScripts('gramaticas/tree-sitter.js');
const kinds = new Map(Object.entries({
  function_definition:12, function_declaration:12, generator_function_declaration:12,
  method_definition:6, class_definition:5, class_declaration:5, interface_declaration:11,
  type_alias_declaration:26, enum_declaration:10, variable_declarator:13, pair:20
}));
const pos = p => ({line:p.row,character:p.column});
const range = n => ({start:pos(n.startPosition),end:pos(n.endPosition)});
async function analyze({languageId,text}) {
  if (!['javascript','typescript','tsx','python','json'].includes(languageId) ||
      text.length > 500000) throw Error('Documento incompatible');
  const parser = new CodeParser();
  let tree;
  try {
    parser.setLanguage(await CodeParser.Language.load('gramaticas/tree-sitter-'+languageId+'.wasm'));
    tree = parser.parse(text);
    const items = [], symbols = [], stack = [tree.rootNode];
    while (stack.length) {
      const n = stack.pop();
      if (n.type === 'ERROR' || n.isMissing) {
        items.push({severity:1,source:'Tree-sitter',range:range(n),
          message:n.isMissing ? 'Falta '+n.type : 'Sintaxis inesperada'});
      }
      if (kinds.has(n.type)) {
        const name = n.childForFieldName(n.type === 'pair' ? 'key' : 'name');
        if (name) symbols.push({name:name.text.slice(0,160),kind:kinds.get(n.type),
          range:range(n),selectionRange:range(name)});
      }
      if (items.length+symbols.length>3000) throw Error('Demasiados resultados');
      for(let i=n.childCount-1;i>=0;i--) stack.push(n.child(i));
    }
    return {symbols,items};
  } finally { if (tree) tree.delete(); parser.delete(); }
}
let doc, uri, queue = Promise.resolve();
async function dispatch({method,params}) {
  switch(method) {
    case 'initialize':
      await CodeParser.init({locateFile:name=>new URL('gramaticas/'+name,self.location.href).href});
      return {capabilities:{textDocumentSync:{openClose:true,change:0},documentSymbolProvider:true,
        diagnosticProvider:{interFileDependencies:false,workspaceDiagnostics:false}}};
    case 'initialized': return;
    case 'textDocument/didOpen':
      uri = params.textDocument.uri;
      doc = await analyze(params.textDocument);
      return;
    case 'textDocument/didClose': doc = uri = null; return;
    case 'shutdown': return null;
    case 'exit': self.close(); return;
    default:
      if (!doc || uri !== params.textDocument?.uri) throw Error('Documento no disponible');
      if(method==='textDocument/documentSymbol') return doc.symbols;
      if(method==='textDocument/diagnostic') return {kind:'full',items:doc.items};
      throw Error('Método no disponible');
  }
}
self.onmessage = ({data}) => {
  queue = queue.then(async()=>{
    const reply = {jsonrpc:'2.0',id:data.id};
    try { reply.result = await dispatch(data); }
    catch(e) { reply.error = {code:-32603,message:String(e)}; }
    if(data.id !== undefined) self.postMessage(reply);
  });
};
