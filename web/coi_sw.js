// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// web/coi_sw.js — service worker de Vierordt web.
//
// ── Por qué existe ─────────────────────────────────────────────────────────
// wllama solo usa varios hilos con `SharedArrayBuffer`, que el navegador solo
// expone si la página está "cross-origin isolated" (cabeceras COOP/COEP).
// GitHub Pages (historiasclinicas.net/vierordt/) NO permite cabeceras propias,
// así que la IA corría en UN hilo: medido en Chromium, el prefill de ~700
// tokens pasaba de 80 s (3 hilos) a 240 s (1 hilo), y con un PDF + un modelo
// de 3B se agotaba el vigilante de 3 min (`TimeoutException`).
//
// Este SW reinyecta esas cabeceras en las respuestas del propio origen (técnica
// *coi-serviceworker*). En hosts que ya las envían (Cloudflare, `_headers`) no
// cambia nada.
//
// ── Caché ──────────────────────────────────────────────────────────────────
// Sustituye al `flutter_service_worker.js` (desactivado en
// `web/flutter_bootstrap.js`; no pueden convivir dos SW en el mismo ámbito).
// Estrategia **red primero**: siempre la versión publicada más reciente y, sin
// conexión, la última copia guardada. No se cachean modelos (`.gguf`, ni
// peticiones con `Range`): wllama ya los guarda en OPFS.
//
// Sin red nueva: solo intercepta peticiones que la app ya hace.

const CACHE = 'vierordt-shell-v2';

// Vista previa de Intelligence Code. La página de la app deja aquí el documento
// con su Content-Security-Policy (`sandbox`, sin red) y un <iframe> lo abre. Es
// la única forma de dar a ese marco una política propia: `srcdoc` y `blob:`
// heredan la de la app, y GitHub Pages no admite cabeceras.
const VISTA = 'anticristo-vista';
const RUTA_VISTA = new URL('vista/', self.registration.scope).pathname;

async function vista(request) {
  const r = await (await caches.open(VISTA)).match(request.url);
  const csp = r && r.headers.get('content-security-policy');
  if (!csp || !csp.startsWith('sandbox ') || csp.includes('allow-same-origin')) {
    return isolate(new Response('Vista cerrada', { status: 404 }));
  }
  return isolate(r);
}

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      for (const k of await caches.keys()) {
        if (k !== CACHE && k !== VISTA) await caches.delete(k);
      }
      await self.clients.claim();
    })()
  );
});

function isolate(response) {
  if (response.status === 0) return response; // opaca: no se puede tocar
  const headers = new Headers(response.headers);
  headers.set('Cross-Origin-Opener-Policy', 'same-origin');
  headers.set('Cross-Origin-Embedder-Policy', 'require-corp');
  headers.set('Cross-Origin-Resource-Policy', 'cross-origin');
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

function cacheable(request, url) {
  return (
    request.method === 'GET' &&
    url.origin === self.location.origin &&
    !request.headers.has('range') &&
    !url.pathname.endsWith('.gguf') &&
    !url.pathname.includes('/models/')
  );
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.cache === 'only-if-cached' && request.mode !== 'same-origin') {
    return;
  }
  const url = new URL(request.url);
  // Otros orígenes (p. ej. la descarga de un modelo de Hugging Face, que va con
  // CORS): el navegador los gestiona sin intervención.
  if (url.origin !== self.location.origin) return;
  // Modelos (.gguf, cientos de MB) y peticiones por rango: directos, sin pasar
  // por el SW. Reenviar un flujo tan largo a través del SW fallaba en Chrome
  // Android («TypeError: Error in input stream») si el navegador lo detenía a
  // mitad. Son del mismo origen: no necesitan cabeceras CORP.
  if (url.pathname.endsWith('.gguf') || request.headers.has('range')) return;

  if (url.pathname.startsWith(RUTA_VISTA)) {
    event.respondWith(vista(request));
    return;
  }

  event.respondWith(
    (async () => {
      try {
        const response = await fetch(request);
        if (response.ok && cacheable(request, url)) {
          const copy = response.clone();
          caches.open(CACHE).then((c) => c.put(request, copy)).catch(() => {});
        }
        return isolate(response);
      } catch (e) {
        const cached = cacheable(request, url)
          ? await caches.match(request, { ignoreSearch: true })
          : undefined;
        if (cached) return isolate(cached);
        throw e;
      }
    })()
  );
});
