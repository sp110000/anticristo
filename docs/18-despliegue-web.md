# 18 · Despliegue web (Cloudflare Pages · GitHub Pages)

> **Estado: verificado en local, no en un despliegue real.** El bundle se sirvió
> con las cabeceras de producción y se ejercitó en Chromium (resultados en
> `docs/17-plan-dropgguf.md` §4.7), pero no se ha publicado el sitio en
> Cloudflare Pages ni en GitHub Pages. Criterio de confianza:
> `docs/09-known-issues.md`.

## Build

**Usa el script, no `flutter build web` a secas:**

```bash
scripts/build_web.sh          # salida en build/web
```

Con un `--base-href` distinto de `/` (p. ej. GitHub Pages en un subdirectorio):

```bash
scripts/build_web.sh --base-href /lili/
```

### Por qué el script y no `flutter build web`

El script añade `--no-web-resources-cdn` y comprueba los assets. Sin ese flag,
**la app no pinta nada**: el runtime de Flutter descarga CanvasKit —el
renderizador— de `https://www.gstatic.com`, y si esa petición no llega (usuario
sin conexión, o `COEP: require-corp` bloqueando un subrecurso de otro origen sin
CORP) falla con

```
TypeError: Failed to fetch dynamically imported module:
  https://www.gstatic.com/flutter-canvaskit/<hash>/chromium/canvaskit.js
```

`flutter build` ya copia CanvasKit a `build/web/canvaskit/`; el flag solo le dice
al runtime que use esa copia.

La otra salida de red del arranque era la fuente **Roboto** desde
`fonts.gstatic.com`. Se cerró empaquetando la fuente (`assets/fonts/`,
Apache-2.0). Merece énfasis porque su fallo es silencioso y desconcertante: sin
fuente, CanvasKit pinta la interfaz **entera sin texto**, solo iconos.

Tras ambas correcciones, el arranque no hace **ninguna** petición a otro origen.
Verificado en Chromium.

(`web/index.html` contiene el marcador `$FLUTTER_BASE_HREF`, que `flutter build`
sustituye por el valor de `--base-href`.)

## Lo que hay que servir

Además del bundle de Flutter, `build/web` incluye estos assets, todos necesarios:

| Ruta | Qué es | Sin él |
|---|---|---|
| `wllama_glue.js` | puente a wllama | no hay inferencia |
| `wllama/esm/index.js` | wllama (ESM, vendorizado) | idem |
| `wllama/esm/wasm/wllama.wasm` | llama.cpp compilado a WASM (7,3 MB) | idem |
| `boveda.js` | la clave que cifra las conversaciones | se guardan sin cifrar |
| `sqlite3.wasm` | motor SQLite para el navegador | no hay base de datos |
| `drift_worker.js` | worker precompilado de drift | idem |
| `canvaskit/canvaskit.wasm` | renderizador de Flutter | **la app no pinta nada** |
| `assets/fonts/Roboto-*.ttf` | fuente empaquetada | la interfaz sale **sin texto** |
| `code_workspace.js`, `code_worker.js` | LILI Code; fuentes en `tool/code_web/`, se regeneran con `scripts/vendor_code_web.sh` | Code no puede abrir ni probar proyectos |
| `pdfjs/pdf.min.mjs` | pdf.js 4.6.82 vendorizado | **la app no arranca en debug** (assert de `pdfx`) |

⚠️ Los `.wasm` deben servirse con `Content-Type: application/wasm`. Si el host
devuelve el `index.html` de *fallback* para una ruta no encontrada, el navegador
falla con *«Incorrect response MIME type. Expected 'application/wasm'»* — y esa
es la pista de que el fichero **no está**, no de que el tipo MIME esté mal
configurado.

## Cabeceras: COOP/COEP y el multihilo

WebAssembly multihilo necesita `SharedArrayBuffer`, que los navegadores solo
exponen en contextos *cross-origin isolated*:

```
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Embedder-Policy: require-corp
```

**Y no son un requisito duro.** Verificado en el código de wllama 3.5.1: el
soporte se sondea en runtime y, si no lo hay, se desactivan los *pthreads* en vez
de fallar (`src/wllama.ts:481-486`, `src/utils.ts:217-224`):

```ts
const supportMultiThread = await isSupportMultiThread();   // sonda SharedArrayBuffer
this.useMultiThread = supportMultiThread && nbThreads > 1;
new ProxyToWorker(res, this.useMultiThread ? nbThreads : 0, …)  // 0 = sin pthread
```

Consecuencia práctica para el objetivo de negocio:

| Destino | Cabeceras propias | Resultado |
|---|---|---|
| **Cloudflare Pages** | sí (`_headers`) | multihilo |
| **Netlify** | sí (mismo formato) | multihilo |
| **GitHub Pages** | **no** | un hilo, funcional pero más lento |

Es decir: **GitHub Pages no es un bloqueo**, solo una penalización de
rendimiento.

⚠️ `require-corp` bloquea todo subrecurso de otro origen que no envíe
`Cross-Origin-Resource-Policy`. Por eso `web/index.html` no carga **nada** de un
CDN: pdf.js está vendorizado en `web/pdfjs/` (obligatorio, aunque no se use: ver
`docs/17` §4.5), la fuente en `assets/fonts/` y CanvasKit se sirve desde el propio
build. Si añades un recurso externo, sírvelo desde este mismo origen o perderás el
aislamiento — y con él el multihilo.

### Cloudflare Pages

1. Build command: `scripts/build_web.sh`; output directory: `build/web`.
   (Si prefieres el comando literal: `flutter build web --release
   --no-web-resources-cdn`. El flag no es opcional; ver arriba.)
2. `web/_headers` ya está en el repositorio y Flutter lo copia al build. No hace
   falta configurar nada más.
3. Dominio: añade `LILI.com` en *Custom domains*.

### GitHub Pages

No admite cabeceras personalizadas. Se resuelve con **`web/coi_sw.js`**, un
service worker que reinyecta COOP/COEP en las respuestas del propio origen
(técnica *coi-serviceworker*). `web/index.html` lo registra y recarga **una vez**
cuando toma el control (la primera visita aún no está aislada). Sustituye al SW
de Flutter, desactivado en `web/flutter_bootstrap.js` (dos SW no conviven en el
mismo ámbito), y cachea la app con estrategia red primero.

Verificado en Chromium sirviendo el build sin cabeceras:
`crossOriginIsolated=true` y wllama con 3 hilos. Sin él, un hilo: ~3× más lento.

Añade `.nojekyll` a la raíz publicada para que GitHub no descarte los ficheros
que empiezan por `_`.

## Almacenamiento del modelo (OPFS)

El `.gguf` que aporta el usuario **no se sube a ningún sitio**: se copia por
streaming al *Origin Private File System* del navegador y se vuelve a abrir en
arranques posteriores. Implementación en `lib/services/storage/web_model_store.dart`
(fachada sobre el `CacheManager` de wllama) y `web/wllama_glue.js`.

Dos consecuencias operativas:

- **El almacenamiento está ligado al origen.** Cambiar de dominio (o de
  `http://localhost:port`) implica volver a importar el modelo: OPFS no se
  comparte entre orígenes.
- **La cuota es del navegador.** Un modelo de varios GB puede chocar con la cuota
  de almacenamiento persistente; el error llega desde OPFS al importar.

## Verificar un despliegue

En la consola del navegador:

```js
crossOriginIsolated                  // true  → multihilo disponible
globalThis.lili                  // objeto → el puente cargó
await globalThis.lili.listStored()   // modelos en OPFS
await navigator.storage.estimate()   // cuota y uso de OPFS
```

Y en la pestaña *Network*: **ninguna** petición a `gstatic.com` ni a ningún otro
origen. Si aparece `canvaskit.js` desde gstatic, el build se hizo sin
`scripts/build_web.sh`.

Y en la propia app: el chat debe mostrar la zona «Arrastra aquí un archivo
.gguf»; al soltar uno, la barra de progreso avanza y el estado bajo el título
pasa a mostrar el nombre del modelo. Tras recargar la página, el modelo debe
detectarse solo (viene de OPFS).
