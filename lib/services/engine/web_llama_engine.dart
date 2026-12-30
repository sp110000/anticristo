// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/engine/web_llama_engine.dart
//
// Implementación de [InferenceEngine] para Flutter **WEB** con **wllama**
// (llama.cpp compilado a WebAssembly, que lee el MISMO fichero GGUF que el motor
// nativo). Es la contrapartida web de `FllamaEngine`: misma interfaz,
// implementación distinta. La selecciona `engine_factory_web.dart`.
//
// La lógica específica de la versión de wllama vive en `web/wllama_glue.js`, que
// expone `globalThis.vierordt`; aquí solo hay enlace `dart:js_interop`, a través
// de `storage/web_glue.dart`.
//
// ⚠️ **No verificado en navegador.** El puente se reescribió contra la API real
// de wllama 3.5.1 leyendo el código fuente vendorizado, lo que corrige los tres
// defectos documentados en `docs/17-plan-dropgguf.md` §4, pero no se ha ejecutado
// en un navegador. Trátalo como "muy probable, requiere ejecución".
//
// Diferencias de contrato respecto al nativo (documentadas, no rupturas):
//   - `loadContext(path)`: en web `path` es el **localizador** que entrega
//     `WebModelStore` (una URL `local://…` que indexa OPFS, o una URL http de un
//     modelo servido junto a la app), no una ruta de disco. Es el contrato
//     emparejado por plataforma que documenta `ModelStore`.
//   - wllama gestiona **un solo contexto** por instancia, así que `contextId` es
//     un valor sintético fijo.
//   - No hay `TokenBus` (el streaming llega por callback JS directo), de modo que
//     `tokenBusStats` devuelve contadores en cero.

import '../chat_template.dart';
import 'dart:js_interop';
import 'dart:typed_data';

import '../generation_coordinator.dart';
import '../storage/web_glue.dart';
import '../token_bus.dart';
import 'progreso_descarga.dart';

/// Motor de inferencia para el navegador (wllama / WASM).
class WebLlamaEngine implements InferenceEngine {
  /// Tope de tokens por respuesta (mismo criterio que el motor nativo).
  static const int _maxResponseTokens = 512;

  /// Temperatura baja: favorece respuestas factuales y reproducibles.
  static const double _temperature = 0.3;

  /// Penalización por repetición (evita bucles de degeneración).
  static const double _penaltyRepeat = 1.1;

  /// Ventana de la penalización por repetición.
  static const int _penaltyLastN = 256;

  /// Secuencias de fin de turno. wllama las aplica de forma **nativa** vía el
  /// parámetro `stop`; ya no se buscan a mano en el texto acumulado.
  ///
  /// Cubren ChatML (Qwen y muchos *fine-tunes*), Llama 3, y la familia
  /// Mistral/Gemma. Las que el modelo cargado no use simplemente no aparecen, y
  /// una secuencia que nunca aparece no tiene coste.
  static const List<String> _stopSequences = allStopSequences;

  /// wllama mantiene un único contexto por instancia: `contextId` sintético.
  static const double _webContextId = 1.0;

  bool _loaded = false;

  @override
  Future<double?> loadContext(String path,
      {required int nCtx,
      required int nThreads,
      required bool useMlock}) async {
    // `path` es el localizador de `WebModelStore` (URL `local://` en OPFS, o
    // http). `useMlock` no aplica en el navegador y se ignora. `nThreads` 0 =
    // decide el puente según `hardwareConcurrency`; sin COOP/COEP se queda en un
    // hilo, en vez de fallar.
    var ultimo = -1;
    requireGlue().alDescargar = ((JSNumber n, JSNumber total) {
      final t = total.toDartDouble;
      if (t <= 0) return;
      final ahora = (n.toDartDouble / t * 100).floor();
      // Un aviso por punto: hay miles de trozos.
      if (ahora == ultimo) return;
      ultimo = ahora;
      alAvanzarDescarga?.call(ahora / 100);
    }).toJS;
    final ok = (await requireGlue().load(path, nCtx, nThreads).toDart).toDart;
    _loaded = ok;
    return ok ? _webContextId : null;
  }

  @override
  Future<double?> loadContextFromBytes(Uint8List bytes,
      {required int nCtx, required int nThreads}) async {
    // Deliberadamente NO soportado: cargar desde bytes obliga a materializar el
    // GGUF completo en el heap de Dart y a copiarlo después a JS, lo que para
    // 2–8 GB no puede funcionar (`docs/17-plan-dropgguf.md` §4.4). La ruta
    // correcta en web es `ModelStore.importFile` (streaming a OPFS) y luego
    // `loadContext(locator)`.
    throw UnsupportedError(
        'En web no se carga un modelo desde sus bytes: importa el fichero a OPFS '
        'con ModelStore.importFile() y carga su localizador. Pasar los bytes '
        'exigiría copiar el modelo entero en memoria.');
  }

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken,
      GenerationOptions? options}) async {
    if (!_loaded) {
      throw StateError('wllama: no hay modelo cargado.');
    }
    void handle(JSString token) {
      if (onToken != null) onToken(token.toDart);
    }

    final result = await requireGlue()
        .complete(
          prompt,
          options?.maxTokens ?? _maxResponseTokens,
          options?.temperature ?? _temperature,
          options?.repeatPenalty ?? _penaltyRepeat,
          _penaltyLastN,
          _stopSequences.map((s) => s.toJS).toList().toJS,
          handle.toJS,
          options?.gramatica ?? '',
        )
        .toDart;
    options?.usage?.truncated = requireGlue().cortada();
    return result.toDart;
  }

  @override
  Future<void> stop(double contextId) async {
    // Aborta de verdad: el puente mantiene un `AbortController` por generación.
    // Antes esto era un no-op y el WASM seguía quemando CPU hasta agotar
    // `max_tokens`, aunque el usuario ya hubiese salido del chat.
    vierordtGlue?.stop();
  }

  @override
  Future<void> releaseContext(double contextId) async {
    final glue = vierordtGlue;
    if (glue != null) await glue.unload().toDart;
    _loaded = false;
  }

  @override
  TokenBusStats get tokenBusStats => TokenBusStats();

  /// Plantilla de chat Jinja incrustada en el GGUF cargado, o `null` si no la
  /// trae. La usará el `PromptBuilder` de la fase 2 para no asumir ChatML con
  /// cualquier modelo.
  String? get chatTemplate => vierordtGlue?.chatTemplate();

  /// En web la plantilla la expone wllama del modelo **ya cargado** (el
  /// fichero vive en OPFS y no se lee desde Dart); [path] no se usa.
  @override
  Future<String?> readChatTemplate(String path) async {
    try {
      return chatTemplate;
    } catch (_) {
      return null;
    }
  }
}
