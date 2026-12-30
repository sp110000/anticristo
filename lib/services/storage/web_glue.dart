// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/storage/web_glue.dart
//
// Enlace `dart:js_interop` ÚNICO a la superficie que expone `web/wllama_glue.js`
// en `globalThis.vierordt`. Aquí no hay lógica: solo la declaración de tipos.
// Todo lo específico de la versión de wllama vive en el JS, para que ajustarlo no
// obligue a tocar Dart.
//
// Solo se compila en web (lo importan las variantes `_web` de los factories, que
// se seleccionan con imports condicionales).

import 'dart:js_interop';

/// Puente JS instalado por `web/wllama_glue.js`. Es `null` si el script no se ha
/// cargado en `index.html`.
@JS('vierordt')
external VierordtGlue? get vierordtGlue;

/// Descriptor de un fichero registrado en el lado JS: **sin sus bytes**.
extension type JsFileHandle._(JSObject _) implements JSObject {
  /// Token opaco con el que el JS localiza el `File` retenido.
  external String get token;
  external String get name;
  external int get size;
}

/// Descriptor de un modelo presente en OPFS.
extension type JsStoredModel._(JSObject _) implements JSObject {
  /// Localizador con el que se carga (URL `local://…` o http).
  external String get locator;
  external String get name;
  external int get size;
}

/// Superficie estable de `globalThis.vierordt`.
extension type VierordtGlue._(JSObject _) implements JSObject {
  // ── Ficheros ──────────────────────────────────────────────────────────────

  /// Abre el selector del navegador. `accept` es la lista de extensiones en el
  /// formato del atributo HTML (`'.gguf'`, `'.pdf'`). Resuelve a `null` si se
  /// cancela.
  external JSPromise<JsFileHandle?> pickFile(String accept);

  /// Instala los listeners de drag & drop. `onDrop` recibe un descriptor por
  /// cada fichero soltado cuya extensión coincida.
  external void installDropTarget(
      JSArray<JSString> extensions, JSFunction onDrop);

  /// Bytes de un DOCUMENTO soltado.
  external JSPromise<JSUint8Array> leerFichero(String token);

  // ── Almacén OPFS ──────────────────────────────────────────────────────────

  /// Copia a OPFS el fichero de `token` **por streaming** (sin materializarlo).
  /// `onProgress(escritos, total)` informa del avance.
  external JSPromise<JsStoredModel> importFile(
      String token, JSFunction onProgress);

  /// Modelos válidos ya presentes en OPFS.
  external JSPromise<JSArray<JsStoredModel>> listStored();

  /// Elimina de OPFS el modelo de `locator`.
  external JSPromise<JSAny?> deleteStored(String locator);

  // ── Inferencia ────────────────────────────────────────────────────────────

  /// Carga el modelo de `locator`; resuelve a `true` si quedó cargado.
  /// [nThreads] 0 = automático.
  external JSPromise<JSBoolean> load(String locator, int nCtx, int nThreads);

  /// `(recibidos, total)` mientras [load] descarga de una URL.
  external set alDescargar(JSFunction? f);

  /// Primeros bytes de un modelo de OPFS, para leer su cabecera.
  external JSPromise<JSUint8Array> cabecera(String locator, int maximo);

  /// Genera desde `prompt` invocando `onToken` por fragmento; resuelve al texto
  /// completo.
  external JSPromise<JSString> complete(
    String prompt,
    int nPredict,
    double temp,
    double penaltyRepeat,
    int penaltyLastN,
    JSArray<JSString> stopSeqs,
    JSFunction onToken,
    String gramatica,
  );

  /// Aborta la generación en curso.
  external void stop();

  // ── Embeddings ────────────────────────────────────────────────────────────

  /// ¿Está ya en OPFS el modelo de embeddings de `url`?
  external JSPromise<JSBoolean> embedCached(String url);

  /// Descarga (o abre de OPFS) y carga el modelo de embeddings; resuelve a la
  /// dimensión. `onProgress(recibidos, total)`.
  external JSPromise<JSNumber> embedLoad(String url, JSFunction onProgress);

  /// Vector normalizado L2 de `text`.
  external JSPromise<JSArray<JSNumber>> embed(String text);

  // ── Leer imágenes ─────────────────────────────────────────────────────────

  external JSPromise<JSBoolean> visionCached(String url, String mmproj);
  external JSPromise<JSAny?> visionInstall(
      String url, String mmproj, JSFunction onProgress);
  external JSPromise<JSAny?> visionLoad(String url, String mmproj);
  external JSPromise<JSString> visionRead(
      JSUint8Array imagen, String tarea, int maxTokens);
  external JSPromise<JSAny?> visionFree();

  /// Plantilla de chat Jinja del GGUF cargado, o `null` si no la trae.
  external String? chatTemplate();

  /// La última respuesta se cortó por falta de sitio.
  external bool cortada();

  /// Descarga el modelo de memoria (el fichero sigue en OPFS).
  external JSPromise<JSAny?> unload();

  // ── Diagnóstico del navegador ─────────────────────────────────────────────

  /// Estado del almacenamiento (cuota, persistencia, ficheros de OPFS y
  /// últimos errores) como JSON.
  external JSPromise<JSString> diagnostico();

  /// Escribe [mb] MB en OPFS y comprueba lo leído. Resultado en JSON.
  external JSPromise<JSString> probarEscritura(int mb);

  /// Borra los errores anotados.
  external void borrarErrores();

  /// Anota un error de la app en la misma lista.
  external void anotar(String contexto, String mensaje);
}

/// Devuelve el puente o lanza un error explicando qué falta.
VierordtGlue requireGlue() {
  final glue = vierordtGlue;
  if (glue == null) {
    throw StateError('El puente de wllama no está disponible: falta cargar '
        '`wllama_glue.js` en web/index.html (ver docs/16-motor-web-wllama.md).');
  }
  return glue;
}
