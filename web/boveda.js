// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// La clave que cifra las conversaciones en este navegador. Se guarda cifrada con
// otra que el navegador no deja sacar (`extractable: false`), en IndexedDB. La usa
// lib/services/boveda/custodia_app_web.dart.
(() => {
  const abrir = () => new Promise((si, no) => {
    const p = indexedDB.open('lili_boveda', 1);
    p.onupgradeneeded = () => p.result.createObjectStore('clave');
    p.onsuccess = () => si(p.result);
    p.onerror = () => no(p.error);
  });

  async function clave(nueva) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const llave = await crypto.subtle.generateKey(
      {name: 'AES-GCM', length: 256}, false, ['encrypt', 'decrypt']);
    const datos = await crypto.subtle.encrypt(
      {name: 'AES-GCM', iv}, llave, crypto.getRandomValues(new Uint8Array(32)));
    const bd = await abrir();
    try {
      // En una sola transacción: dos pestañas que empiezan a la vez acaban con la misma.
      const g = await new Promise((si, no) => {
        const t = bd.transaction('clave', 'readwrite', {durability: 'strict'});
        const a = t.objectStore('clave');
        const p = a.get('v1');
        let r;
        p.onsuccess = () => {
          r = p.result;
          if (nueva || !r) a.put(r = {llave, iv, datos}, 'v1');
        };
        t.oncomplete = () => si(r);
        t.onerror = t.onabort = () => no(t.error);
      });
      return new Uint8Array(await crypto.subtle.decrypt({name: 'AES-GCM', iv: g.iv}, g.llave, g.datos));
    } finally {
      bd.close();
    }
  }
  globalThis.liliBoveda = {clave};
})();
