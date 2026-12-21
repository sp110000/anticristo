# 16 · Motor web (wllama / WebAssembly)

> **Estado: VERIFICADO en Chromium.** Este documento decía antes que la pieza
> «no se ha compilado ni ejecutado» y que había que tratarla como un borrador. Ya
> no: el puente se reescribió contra la API real de wllama **3.5.1** (actualizado a **4.1.0** en la v1.3.10) y se ejerció
> en un navegador —importación a OPFS, carga, generación token a token,
> cancelación y auto-detección tras recargar—. Resultados y cifras en
> `docs/17-plan-dropgguf.md` §4.7.
>
> Lo que **sigue sin verificar**: modelos en el extremo alto del rango (se probó
> con 300 MB y con un GGUF real de 1,2 MB, no con uno de 8 GB) y el
> comportamiento en navegadores distintos de Chromium.
>
> ⚠️ Los supuestos que este documento listaba como «a verificar» resultaron
> **falsos**, y esa es la razón de la reescritura: estaban tomados de la API de
> wllama 2.x. Ver `docs/17` §4.1–4.3.

## Qué es

Contrapartida **web** de `FllamaEngine`: implementa la misma interfaz
`InferenceEngine` usando **wllama** (llama.cpp compilado a WebAssembly, que lee
**el mismo GGUF**). La selecciona `engine/engine_factory.dart` cuando
`dart:js_interop` está disponible (Flutter web).

```
Flutter Web
   ↓  createInferenceEngine()  → WebLlamaEngine   (lib/services/engine/web_llama_engine.dart)
   ↓  createModelStore()       → WebModelStore    (lib/services/storage/web_model_store.dart)
   ↓  dart:js_interop                              (lib/services/storage/web_glue.dart)
globalThis.vierordt            (web/wllama_glue.js)   ← aísla la API de wllama
   ↓
wllama 3.5.1 (WASM)  ──OPFS──▶  modelo.gguf
```

Reparto de responsabilidades:

- **`web_glue.dart`**: única declaración `dart:js_interop` de la superficie del
  puente. Sin lógica.
- **`web_llama_engine.dart`** y **`web_model_store.dart`**: fachadas Dart. El
  motor genera; el almacén importa a OPFS y lista lo guardado.
- **`web/wllama_glue.js`**: todo lo específico de wllama (ruta del `.wasm`, forma
  de `createCompletion`, `AbortController`, acceso al `CacheManager`). Ajustar
  aquí sin tocar Dart.

## Contrato con el resto de la app

`loadContext(path)` recibe un **localizador**, no una ruta de disco: una URL
`local://<nombre>-<tamaño>` que indexa OPFS, o una URL http de un modelo servido
junto a la app. Lo produce `WebModelStore` (`importFile` / `listStored`). Es el
contrato *emparejado por plataforma* que documenta `ModelStore`: el mismo factory
elige almacén y motor, así que ambos lados interpretan el localizador igual y
ninguna capa superior lo inspecciona.

`loadContextFromBytes` **lanza a propósito** en web: pasar los bytes obligaría a
materializar el GGUF completo en memoria. Ver `docs/17` §4.4.

## Memoria: por qué esto escala

Los bytes del modelo nunca cruzan el heap de JS/Dart:

1. el `File` del drop o del selector se queda en un registro **en el lado JS**, y
   Dart recibe solo un token (`ModelFileRef`);
2. `importFile` canaliza `file.stream()` —un `ReadableStream`— al `CacheManager`
   de wllama, que escribe en OPFS;
3. al cargar, `Model.open()` devuelve `Blob`s (handles perezosos respaldados por
   OPFS), que es lo que recibe `wllama.loadModel`.

Medido en Chromium: importar 300 MB hace crecer el heap de JS **20 MB**, y ese
coste no depende del tamaño del fichero.

## Preparación

Ya está hecha en el repositorio (wllama vendorizado en `web/wllama/`, glue
cargado en `web/index.html`, cabeceras en `web/_headers`). Para construir y
servir, ver **`docs/18-despliegue-web.md`**; en corto:

```bash
scripts/build_web.sh    # NO `flutter build web` a secas: ver docs/18
```

## Lo que no está verificado

- **Modelos grandes.** Se probó con un fichero de 300 MB y con un GGUF real de
  1,2 MB (`stories260K`). Un modelo de 8 GB no se ha ejercitado: el consumo de la
  importación es independiente del tamaño por construcción, pero la cuota de OPFS
  del navegador y el techo de memoria de WASM al cargarlo **no** están medidos.
- **Otros navegadores.** Solo Chromium.
- **Embeddings semánticos.** `WebEmbedder.isAvailable` es `false`: en web el RAG
  usa solo recuperación léxica (FTS5/BM25). Mejorable con `onnxruntime-web`.
- **OCR.** No hay OCR en web (`google_mlkit` es solo nativo): un PDF escaneado da
  un error claro.

## Defensa frente a un GGUF inválido

wllama 3.5.1 **no rechaza** un fichero que no sea un GGUF: `loadModel()` resuelve
e `isModelLoaded()` devuelve `true`, y el fallo aparece luego en la generación
como un `RangeError` opaco. Por eso el puente comprueba la firma `GGUF` (4 bytes)
antes de escribir en OPFS y de nuevo al cargar. Detalle y evidencia en `docs/17`
§4.9. **No elimines esa comprobación.**

## Pruebas

- No hay test de VM para `WebLlamaEngine` ni para `WebModelStore`: ambos importan
  `dart:js_interop` y solo son ejercitables en **navegador**. Por el mismo motivo
  se retiró `test/web_model_store_test.dart` cuando el store dejó de ser un
  esqueleto.
- Lo que sí se cubre en VM: el contrato de `InferenceEngine` con motores falsos
  (`test/generation_coordinator_test.dart`) y el contrato de `ModelStore` para
  modelos aportados por el usuario, con un doble que simula el streaming
  (`test/model_file_ref_test.dart`).
- La verificación en navegador se hizo con Chromium conducido por Playwright,
  sirviendo `build/web` con las cabeceras de producción. Los resultados están en
  `docs/17` §4.7; los scripts fueron de un solo uso y no se versionan.
