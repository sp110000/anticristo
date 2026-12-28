// Lee el directorio central y solo los miembros solicitados. Sin extraer al disco.
(() => {
  'use strict';
  const invalid = () => { throw Error('ZIP no compatible o dañado. Prueba Abrir carpeta.'); };
  async function part(file, start, size) {
    if (!Number.isSafeInteger(start) || start < 0 || start+size > file.size) invalid();
    return new DataView(await file.slice(start,start+size).arrayBuffer());
  }
  const table = Uint32Array.from({length:256}, (_,i)=>{
    for(let j=0;j<8;j++) i = (i>>>1) ^ ((i&1) ? 0xedb88320 : 0);
    return i;
  });
  async function extract(file, entry) {
    const {offset, method, packed, size, crc} = entry;
    if (size > 8000000 || packed > 8100000 || ![0,8].includes(method)) invalid();
    const h = await part(file,offset,30);
    if(h.getUint32(0,true)!==0x04034b50 || h.getUint16(8,true)!==method) invalid();
    const start = offset + 30 + h.getUint16(26,true) + h.getUint16(28,true);
    if(start+packed>file.size) invalid();
    let stream = file.slice(start,start+packed).stream();
    if(method===8) stream=stream.pipeThrough(new DecompressionStream('deflate-raw'));
    const reader=stream.getReader(), result=new Uint8Array(size);
    let used=0, check=0xffffffff;
    try {
      while(true) {
        const {done,value}=await reader.read();
        if(done) break;
        if(used+value.length>size) invalid();
        result.set(value,used);
        used+=value.length;
        for(const byte of value) check=(check>>>8)^table[(check^byte)&255];
      }
    } finally { await reader.cancel(); }
    if(used!==size || ((check^0xffffffff)>>>0)!==crc) invalid();
    return result;
  }
  async function zip(file) {
    const len=Math.min(65557,file.size);
    const end=await part(file,file.size-len,len);
    let pos=len-22;
    while(pos>=0 && (end.getUint32(pos,true)!==0x06054b50 ||
      pos+22+end.getUint16(pos+20,true)!==len)) pos--;
    if(pos<0 || end.getUint32(pos+4,true)!==0) invalid();
    let count=end.getUint16(pos+10,true), offset=end.getUint32(pos+16,true);
    if(count===65535 || offset===0xffffffff || end.getUint32(pos+12,true)===0xffffffff) {
      const locator=await part(file,file.size-len+pos-20,20);
      if(locator.getUint32(0,true)!==0x07064b50) invalid();
      const ext=await part(file,Number(locator.getBigUint64(8,true)),56);
      if(ext.getUint32(0,true)!==0x06064b50) invalid();
      count=Number(ext.getBigUint64(32,true));
      offset=Number(ext.getBigUint64(48,true));
    }
    const entries=[], decoder=new TextDecoder('utf-8',{fatal:true});
    let block, base=0;
    for(let i=0;i<count;i++) {
      if(!block || offset-base+196651>block.byteLength && base+block.byteLength<file.size) {
        base=offset;
        block=await part(file,base,Math.min(1048576,file.size-base));
      }
      const at=offset-base;
      const u=n=>block.getUint16(at+n,true), d=n=>block.getUint32(at+n,true);
      if(d(0)!==0x02014b50 || u(8)&1) invalid();
      const name=decoder.decode(new Uint8Array(block.buffer,at+46,u(28))).replaceAll('\\','/');
      let size=d(24), packed=d(20), local=d(42);
      if([size,packed,local].includes(0xffffffff)) {
        let x=at+46+u(28), stop=x+u(30);
        while(x+4<=stop && block.getUint16(x,true)!==1) x+=4+block.getUint16(x+2,true);
        if(x+4>stop) invalid();
        x+=4;
        const read=()=>{if(x+8>stop) invalid(); x+=8; return Number(block.getBigUint64(x-8,true));};
        if(size===0xffffffff) size=read();
        if(packed===0xffffffff) packed=read();
        if(local===0xffffffff) local=read();
      }
      if(!name.endsWith('/') && (d(38)>>>28)!==10)
        entries.push({name,size,packed,offset:local,method:u(10),crc:d(16)});
      offset+=46+u(28)+u(30)+u(32);
    }
    const root=entries[0]?.name.split('/')[0]+'/';
    const common=entries.every(e=>e.name.startsWith(root)) && !['../','./','/'].includes(root);
    return {name:file.name.replace(/\.zip$/i,''), rows:entries.map(e=>[common?e.name.slice(root.length):e.name,e.size]),
      read:i=>extract(file,entries[i])};
  }
  window.intelligenceFiles = async mode => {
    const el=document.createElement('input');
    el.type='file';
    if(mode==='zip') el.accept='.zip';
    else {
      el.multiple=true;
      if(mode==='folder') {
        if(!('webkitdirectory' in el)) throw Error('Usa Abrir ZIP.');
        el.webkitdirectory=true;
      }
    }
    const files=await new Promise(resolve=>{
      el.oncancel=()=>resolve([]);
      el.onchange=()=>resolve(Array.from(el.files));
      el.click();
    });
    if(!files.length) return null;
    if(mode==='zip') return zip(files[0]);
    const paths=files.map(f=>f.webkitRelativePath || f.name);
    return {name:mode==='folder'?paths[0].split('/')[0]:'Archivos',
      rows:files.map((f,i)=>[mode==='folder'?paths[i].split('/').slice(1).join('/'):paths[i],f.size]),
      read:async i=>new Uint8Array(await files[i].arrayBuffer())};
  };
})();
