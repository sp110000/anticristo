// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/model_manager.dart

import 'chat_template.dart';
import 'uso_modelo.dart';
import 'code/context_policy.dart';
import 'catalog/catalog_persistence.dart';
import 'catalog/model_catalog.dart';
import 'platform/device_info.dart';
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
// `foundation` ya reexporta `Uint8List` (de `dart:typed_data`), así que no hace
// falta importar `dart:typed_data` por separado.
import 'package:flutter/foundation.dart';

import 'generation_coordinator.dart';
import 'generation_trace.dart';
import 'diagnostics.dart';
import 'token_bus.dart';
// Selección del motor de inferencia por plataforma (nativo vs. web).
import 'engine/engine_factory.dart';
// Almacenamiento de modelos por plataforma (disco en nativo, IndexedDB/OPFS en
// web); ver `storage/`. Provee `ModelStore` y los tipos de descarga.
import 'storage/model_file_ref.dart';
import 'storage/model_store.dart';
import 'storage/model_store_factory.dart';

/// Identificador del modelo dentro del registro.
///
/// Hoy hay un único modelo activo. Antes eran cuatro roles clínicos
/// (`diagnostico`, `tratamiento`, `protocolo`), elegidos por palabras clave
/// médicas: una taxonomía que Vierordt no tiene, y que además no podía
/// representar un modelo aportado por el usuario (el enum es cerrado).
///
/// FUTURO (fase 2, `docs/17-plan-dropgguf.md` §5.1): este enum se sustituye por
/// un `ModelRef` opaco (String) + `ModelDescriptor`, para que el registro admita
/// cualquier número de modelos arbitrarios.
enum ModelId { general }

enum ModelState {
  notDownloaded,
  downloading,
  downloaded,
  loading,
  ready,
  unloading,
  error
}

class ModelConfig {
  final ModelId id;
  final String fileName;

  /// URL completa de descarga del modelo. Vacía = sin configurar.
  final String url;

  /// Checksum SHA-256 esperado (hex). null = descarga sin verificación.
  final String? sha256;

  final String displayName;
  final int estimatedSizeMb;
  final bool isRequired;

  const ModelConfig({
    required this.id,
    required this.fileName,
    required this.url,
    this.sha256,
    required this.displayName,
    required this.estimatedSizeMb,
    this.isRequired = false,
  });

  ModelConfig copyWith(
          {String? url,
          String? sha256,
          String? displayName,
          int? estimatedSizeMb}) =>
      ModelConfig(
        id: id,
        fileName: fileName,
        url: url ?? this.url,
        sha256: sha256 ?? this.sha256,
        displayName: displayName ?? this.displayName,
        estimatedSizeMb: estimatedSizeMb ?? this.estimatedSizeMb,
        isRequired: isRequired,
      );
}

// TAREA 4: Gestor de Modelos
class ModelManager extends ChangeNotifier {
  static final ModelManager instance = ModelManager._();
  ModelManager._();

  final _log = Logger('ModelManager');

  int get contextSize => ContextPolicy.window(
      deviceProfile?.platform, deviceProfile?.totalRamMb);

  /// URL (relativa al origen de la app) desde la que **web** intenta auto-cargar
  /// un modelo al arrancar, para poder probar sin selección manual. Coloca tu
  /// `.gguf` en `web/models/model.gguf` (lo sirve el propio dev-server, mismo
  /// origen → sin CORS; se procesa 100% local en el navegador).
  static const String _webAutoModelUrl = 'models/model.gguf';

  // --- Configuración de modelos ---
  //
  // Registro por defecto. Las URLs y checksums son CONFIGURABLES:
  //   - editando este mapa, o
  //   - en runtime con configureModels() (p. ej. otra región/servidor espejo).
  //
  // NOTA DE PRODUCCIÓN: rellena `sha256` con el checksum real de cada modelo
  // para activar la verificación de integridad. Con `sha256: null` la descarga
  // funciona pero NO se verifica (se registra un aviso por log).
  static final Map<ModelId, ModelConfig> _defaultModels = {
    ModelId.general: const ModelConfig(
      id: ModelId.general,
      fileName: 'general.gguf',
      // Qwen2.5-1.5B-Instruct (GGUF). La plantilla ChatML y los stops del motor
      // están afinados para Qwen (ver LLMEngine). Modelo ligero (~1 GB en
      // Q4_K_M): apto para gama media (p. ej. Samsung A24), a diferencia de
      // Phi-3 Mini (3.8B) que saturaba la memoria. Es solo el modelo POR DEFECTO
      // para quien no aporte uno propio; el uso primario de Vierordt es cargar
      // el `.gguf` que trae el usuario.
      url:
          'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf',
      sha256:
          null, // TODO(config): fijar el SHA-256 real para verificar integridad.
      displayName: 'Qwen2.5 1.5B Instruct',
      // Se mantiene un umbral bajo a propósito: `isDownloaded` solo lo usa como
      // suelo para descartar descargas truncadas; así acepta cualquier cuant.
      // del modelo ya presente (sideload) sin rechazarlo.
      estimatedSizeMb: 640,
      isRequired: true,
    ),
  };

  /// Configuración activa de modelos (copia mutable del registro por defecto).
  final Map<ModelId, ModelConfig> models = Map.of(_defaultModels);

  /// Sobreescribe la configuración de uno o varios modelos (URL, checksum...).
  /// Permite cambiar la fuente de descarga sin recompilar.
  void configureModels(Map<ModelId, ModelConfig> overrides) {
    models.addAll(overrides);
    notifyListeners();
  }

  // TAREA 4b: Estado de cada modelo
  final Map<ModelId, ModelState> _states = {};
  final Map<ModelId, double> _downloadProgress = {};
  final Map<ModelId, String> _errorMessages = {};

  /// Almacenamiento de modelos (ficheros GGUF), **seleccionado por plataforma**
  /// por el factory (`storage/model_store_factory.dart`): `IoModelStore` (disco)
  /// en escritorio/móvil, `WebModelStore` en Flutter web. Encapsula todo el
  /// acceso a `dart:io`; `ModelManager` solo orquesta la máquina de estados.
  final ModelStore _store = createModelStore();

  // --- Gestión de Memoria ---
  // Contexto nativo cargado por modelo: el identificador que devuelve
  // `_engine.loadContext` y que consumen `_engine.complete/stop/releaseContext`.
  final Map<ModelId, double> _contexts = {};
  final Map<ModelId, DateTime> _lastUsed = {};
  final Map<ModelId, bool> _isGenerating = {};
  Timer? _autoUnloadTimer;

  /// Modelo cargado actualmente, o `null` si no hay ninguno. Al ser el usuario
  /// quien lo aporta, su nombre no puede venir de `ModelConfig.displayName`
  /// (que es estático): sale del fichero que soltó.
  StoredModel? _activeModel;

  /// Nombre del modelo activo para la UI (`null` si no hay ninguno cargado).
  String? get activeModelName => _activeModel?.name;

  /// Motor de inferencia activo, **seleccionado por plataforma** por el factory
  /// (`engine/engine_factory.dart`): `FllamaEngine` (llama.cpp nativo) en
  /// escritorio/móvil, `WebLlamaEngine` en Flutter web.
  ///
  /// **Toda** la interacción con el backend de inferencia —cargar/soltar
  /// contexto, generar, abortar— pasa por esta interfaz [InferenceEngine]. Es la
  /// costura por la que cada plataforma conecta su implementación **sin tocar**
  /// el resto del `ModelManager`.
  final InferenceEngine _engine = createInferenceEngine();

  /// Coordinador de generaciones **por contexto**. Serializa las `completion`
  /// nativas y las aborta de forma determinista (`stopCompletion`), evitando el
  /// error nativo `PlatformException(500, context is busy)`. Indexado por
  /// `contextId`, por lo que distintos modelos/contextos se coordinan de forma
  /// independiente (preparado para múltiples motores bajo un mismo manager).
  late final GenerationCoordinator _generation = GenerationCoordinator(
    _engine,
    // En web la inferencia es WebAssembly en CPU, sin GPU: el prefill de un
    // prompt con PDF + historial puede pasar de los 3 min del nativo. El usuario
    // siempre puede cortar con ⏹, así que el vigilante solo debe atrapar
    // cuelgues reales.
    firstTokenTimeout:
        kIsWeb ? const Duration(minutes: 15) : const Duration(seconds: 180),
    interTokenTimeout:
        kIsWeb ? const Duration(minutes: 2) : const Duration(seconds: 45),
    // Mantiene el flag de "generando" por modelo para el auto-unload.
    onStateChange: (contextId, generating) {
      final id = _modelIdForContext(contextId);
      if (id != null) _isGenerating[id] = generating;
    },
    onStopError: (e, st) =>
        _log.warning('stopCompletion falló al abortar la generación', e, st),
    // Traza estructurada por generación: es la que permite localizar la primera
    // divergencia (carga · prefill · primer token · ritmo) sin adivinar.
    traceFactory: GenerationTrace.start,
  );

  /// Reserva del modelo entre el chat y Code (ver [UsoModelo]).
  final uso = UsoModelo();

  /// Contadores del bus de tokens, para incluirlos en la traza al cerrar una
  /// generación: si el bus vio eventos pero ninguno tenía destinatario, el motor
  /// nativo estaba emitiendo y el fallo está en el enrutado, no en el modelo.
  /// Se obtiene del motor activo a través de la interfaz (el esqueleto web
  /// devuelve contadores en cero).
  TokenBusStats get tokenBusStats => _engine.tokenBusStats;

  /// Modelo dueño de un `contextId` (o `null` si no está cargado).
  ModelId? _modelIdForContext(double contextId) {
    for (final entry in _contexts.entries) {
      if (entry.value == contextId) return entry.key;
    }
    return null;
  }

  // --- Getters Públicos ---
  ModelState getState(ModelId id) => _states[id] ?? ModelState.notDownloaded;
  double getProgress(ModelId id) => _downloadProgress[id] ?? 0.0;
  String? getError(ModelId id) => _errorMessages[id];
  bool isModelReady(ModelId id) => getState(id) == ModelState.ready;

  /// Plantilla de chat del modelo cargado. Se resuelve al cargar: plantilla
  /// Jinja del GGUF → nombre del modelo → ChatML ([resolveTemplate]).
  ChatTemplate activeTemplate = ChatTemplate.chatml;
  String? activeLocator;

  Future<void> _detectTemplate(String path, String name) async {
    String? jinja;
    try {
      jinja = await _engine.readChatTemplate(path);
    } catch (e) {
      _log.warning('No se pudo leer la plantilla de chat: $e');
    }
    activeLocator = path;
    activeTemplate = resolveTemplate(jinja: jinja, name: name);
    _log.info('[MODEL] plantilla=${activeTemplate.name} '
        '(origen=${detectFromJinja(jinja) != null ? "gguf" : detectFromName(name) != null ? "nombre" : "por-defecto"})');
  }

  // --- Catálogo de modelos ---

  /// URL del manifiesto remoto del catálogo (JSON, mismo formato que
  /// `catalog/models.json`). Vierordt web se publica en su propio subdominio
  /// (`.github/workflows/pages.yml` de este repo, en cada push a main). Para
  /// actualizar el catálogo sin publicar una versión nueva de la app: edita
  /// `catalog/models.json`, sube `version` y haz push. Las versiones ≤ 1.3.3
  /// lo piden en historiasclinicas.net/vierordt/catalog/, que el `pages.yml`
  /// de historiasclinicas.net sigue publicando. Solo se consulta cuando el
  /// usuario lo pide (vacía = sin red: solo el catálogo empaquetado).
  static const String catalogManifestUrl =
      'https://anticristo.historiasclinicas.net/catalog/models.json';

  static const _catalogCacheFile = 'model_catalog.json';
  static const _selectionFile = 'model_selection.json';

  /// Catálogo activo: el empaquetado, o un manifiesto remoto más nuevo que se
  /// descargó antes y quedó en caché.
  ModelCatalog catalog = ModelCatalog.bundled;

  /// Modelo del catálogo recomendado para este dispositivo (null hasta
  /// `initialize`).
  CatalogEntry? recommendedModel;
  DeviceProfile? deviceProfile;

  /// Id del modelo del catálogo instalado como modelo general (null si el
  /// modelo vino de otra fuente: sideload, `.gguf` del usuario…).
  String? installedCatalogId;

  /// Configura el modelo general a partir de una entrada del catálogo. El
  /// fichero sigue llamándose `general.gguf` para no romper instalaciones.
  void _configureFrom(CatalogEntry e) {
    models[ModelId.general] = models[ModelId.general]!.copyWith(
      url: e.url,
      sha256: e.sha256,
      displayName: e.displayName,
      // Suelo bajo a propósito (ver `isDownloaded`): descarta descargas
      // truncadas sin rechazar otra cuantización del mismo modelo.
      estimatedSizeMb: (e.sizeMb * 0.55).round(),
    );
  }

  Future<void> _persistSelection(String id) async {
    installedCatalogId = id;
    try {
      await writeCatalogFile(_selectionFile, jsonEncode({'id': id}));
    } catch (e) {
      _log.warning('No se pudo guardar el modelo elegido: $e');
    }
  }

  /// Antes de escanear el disco: catálogo en caché y selección del usuario,
  /// para que `isDownloaded` use el tamaño del modelo realmente instalado.
  Future<void> _restoreCatalogState() async {
    try {
      final cached = await readCatalogFile(_catalogCacheFile);
      if (cached != null) {
        final c =
            ModelCatalog.fromJson(jsonDecode(cached) as Map<String, dynamic>);
        if (c.newerThan(catalog) && c.entries.isNotEmpty) catalog = c;
      }
    } catch (e) {
      _log.warning('Catálogo en caché ilegible, se usa el empaquetado: $e');
    }
    try {
      final raw = await readCatalogFile(_selectionFile);
      final id = raw == null
          ? null
          : (jsonDecode(raw) as Map<String, dynamic>)['id'] as String?;
      final entry =
          id == null ? null : catalog.byId(id) ?? ModelCatalog.bundled.byId(id);
      if (entry != null) {
        installedCatalogId = entry.id;
        _configureFrom(entry);
      }
    } catch (e) {
      _log.warning('Selección de modelo ilegible: $e');
    }
  }

  /// Tras escanear: perfil del dispositivo y recomendación. Solo configura el
  /// modelo recomendado si no hay ni selección previa ni modelo en disco:
  /// nunca sustituye un modelo que el usuario ya tiene.
  Future<void> _applyCatalogRecommendation() async {
    try {
      deviceProfile = await readDeviceProfile();
      recommendedModel = catalog.recommend(deviceProfile!);
    } catch (e) {
      _log.warning('No se pudo leer el perfil del dispositivo: $e');
      return;
    }
    final rec = recommendedModel;
    _log.info('[MODEL] dispositivo=${deviceProfile!.platform} '
        'ramMb=${deviceProfile!.totalRamMb ?? "?"} recomendado=${rec?.id} '
        'instalado=${installedCatalogId ?? "-"}');
    if (rec == null ||
        installedCatalogId != null ||
        getState(ModelId.general) != ModelState.notDownloaded) {
      return;
    }
    _configureFrom(rec);
    if (!kIsWeb) await _persistSelection(rec.id);
  }

  /// Instala [entry] como modelo general **sustituyendo** al actual.
  ///
  /// Nativo: descarga verificada por SHA-256 y carga. El modelo anterior se
  /// borra **antes** de descargar (el almacén usa un único nombre de fichero),
  /// así que la UI debe avisar. Web: wllama descarga desde la URL y lo cachea
  /// en OPFS al cargarlo.
  ///
  /// Lanza [StateError] si hay una generación en curso.
  Future<void> installCatalogModel(CatalogEntry entry) async {
    const id = ModelId.general;
    if (_isGenerating[id] == true) {
      throw StateError('Espera a que termine la respuesta en curso.');
    }
    _log.info('[MODEL] Instalando del catálogo: ${entry.id}');

    if (kIsWeb) {
      if (getState(id) == ModelState.ready) await unloadModel(id, force: true);
      _setState(id, ModelState.loading);
      try {
        await _loadFromLocator(
            id,
            StoredModel(
                locator: entry.url,
                name: entry.displayName,
                sizeBytes: entry.sizeMb * 1024 * 1024));
        _configureFrom(entry);
        await _persistSelection(entry.id);
      } catch (e) {
        _setState(id, ModelState.error,
            error: 'No se pudo cargar ${entry.displayName}: $e');
      }
      return;
    }

    await cancelDownload(id, reason: 'instalar ${entry.id}');
    if (getState(id) == ModelState.ready) await unloadModel(id, force: true);
    try {
      await _store.delete(models[id]!.fileName);
    } catch (e) {
      _log.warning('No se pudo borrar el modelo anterior: $e');
    }
    _configureFrom(entry);
    await _persistSelection(entry.id);
    _setState(id, ModelState.notDownloaded);
    await downloadModel(id);
    if (getState(id) == ModelState.downloaded) await loadModel(id);
  }

  /// Consulta [catalogManifestUrl] y, si trae un catálogo **más nuevo**, lo
  /// adopta y lo guarda en caché para el uso sin red. Solo bajo demanda del
  /// usuario: no hay consultas en segundo plano.
  Future<CatalogRefresh> refreshCatalog({http.Client? client}) async {
    if (catalogManifestUrl.isEmpty) return CatalogRefresh.notConfigured;
    final c = client ?? http.Client();
    try {
      final res = await c
          .get(Uri.parse(catalogManifestUrl))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return CatalogRefresh.failed;
      final remote = ModelCatalog.fromJson(
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
      if (!remote.newerThan(catalog) || remote.entries.isEmpty) {
        return CatalogRefresh.upToDate;
      }
      catalog = remote;
      await writeCatalogFile(_catalogCacheFile, jsonEncode(remote.toJson()));
      if (deviceProfile != null) {
        recommendedModel = catalog.recommend(deviceProfile!);
      }
      notifyListeners();
      return CatalogRefresh.updated;
    } catch (e) {
      _log.warning('No se pudo actualizar el catálogo: $e');
      return CatalogRefresh.failed;
    } finally {
      if (client == null) c.close();
    }
  }

  // TAREA 4j: Inicialización
  Future<void> initialize() async {
    _log.info('Inicializando...');
    for (final id in ModelId.values) {
      _states[id] = ModelState.notDownloaded;
      _isGenerating[id] = false;
    }

    await _restoreCatalogState();
    await _scanForExistingModels();
    await _applyCatalogRecommendation();

    // Lógica de inicialización del modelo general refactorizada para mayor robustez.
    const generalModelId = ModelId.general;
    final generalConfig = models[generalModelId]!;

    if (kIsWeb) {
      // En web no hay descarga gestionada a disco. Se intenta reutilizar un
      // modelo que el usuario ya hubiese importado a OPFS y, si no hay ninguno,
      // un modelo servido junto a la app (`web/models/model.gguf`), útil en
      // desarrollo. En segundo plano, para no bloquear el arranque.
      unawaited(_tryAutoLoadWebModel());
    } else {
      try {
        if (getState(generalModelId) == ModelState.downloaded) {
          await loadModel(generalModelId);
        } else if (getState(generalModelId) == ModelState.notDownloaded &&
            generalConfig.isRequired) {
          _log.info(
              'Motor general no encontrado. Iniciando descarga automática.');
          await downloadModel(generalModelId);
          // Solo intentar cargar si la descarga fue exitosa.
          if (getState(generalModelId) == ModelState.downloaded) {
            await loadModel(generalModelId);
          }
        }
      } catch (e, stackTrace) {
        _log.severe(
            'Fallo crítico durante la inicialización del modelo general.',
            e,
            stackTrace);
        // El estado ya debería estar en 'error' por el fallo en download/load.
      }
    }

    _startAutoUnloadTimer();
    _log.info('Inicialización completa.');
    notifyListeners();
  }

  @override
  void dispose() {
    _autoUnloadTimer?.cancel();
    // Liberar todos los contextos cargados (best-effort, sin await: dispose es
    // síncrono y el proceso puede estar terminando).
    for (final entry in _contexts.entries) {
      try {
        unawaited(_engine.releaseContext(entry.value));
      } catch (e) {
        _log.warning(
            'Error al liberar contexto de ${entry.key.name} en dispose: $e');
      }
    }
    super.dispose();
  }

  // --- Lógica de Estado y Archivos ---

  Future<void> _scanForExistingModels() async {
    for (final config in models.values) {
      if (await isDownloaded(config.id)) {
        _setState(config.id, ModelState.downloaded);
      }
    }
  }

  /// ¿Está el modelo [id] descargado con tamaño suficiente? Usa el 95 % del
  /// tamaño estimado como suelo para descartar descargas truncadas (así acepta
  /// cualquier cuantización ya presente por sideload). El acceso a ficheros lo
  /// resuelve el `_store` (disco en nativo).
  Future<bool> isDownloaded(ModelId id) {
    final config = models[id]!;
    final minBytes = (config.estimatedSizeMb * 1024 * 1024 * 0.95).round();
    return _store.exists(config.fileName, minBytes: minBytes);
  }

  // TAREA 4d: Descarga de modelos (reanudable + verificación de checksum).
  Future<void> downloadModel(ModelId id,
      {void Function(double progress)? onProgress}) async {
    if (getState(id) == ModelState.downloading) return;

    final config = models[id]!;

    // En web no hay descarga gestionada a disco: wllama carga el modelo desde
    // su URL y lo guarda en OPFS. Antes, "Descargar" llegaba a
    // WebModelStore.download y la pantalla mostraba "Unsupported operation: La
    // descarga gestionada no está implementada en web" (visto en
    // historiasclinicas.net/vierordt).
    if (kIsWeb) {
      CatalogEntry? entry;
      for (final e in catalog.entries) {
        if (e.url == config.url) entry = e;
      }
      entry ??= recommendedModel;
      if (entry == null) {
        _setState(id, ModelState.error,
            error: 'Elige un modelo del catálogo o arrastra un archivo .gguf.');
        return;
      }
      await installCatalogModel(entry);
      return;
    }

    if (config.url.trim().isEmpty) {
      _setState(id, ModelState.error,
          error: 'Modelo no configurado: falta la URL de descarga.');
      return;
    }

    _setState(id, ModelState.downloading);

    try {
      _log.info('Descargando ${config.displayName} desde ${config.url}');

      final status = await _store.download(
        config.fileName,
        url: config.url,
        sha256: config.sha256,
        // Cancelación cooperativa: cuando el estado deja de ser "downloading".
        isCancelled: () => getState(id) != ModelState.downloading,
        onProgress: (progress, received, total) {
          _downloadProgress[id] = progress;
          onProgress?.call(progress);
          notifyListeners();
        },
      );

      if (status == DownloadStatus.completed) {
        _log.info('Descarga de ${config.displayName} completa.');
        _setState(id, ModelState.downloaded);
      } else {
        // Cancelada: cancelDownload ya fijó el estado; se conserva el .part.
        _log.info('Descarga de ${id.name} cancelada (parcial conservado).');
      }
    } on DownloadException catch (e) {
      _log.severe('Fallo al descargar ${config.displayName}: $e');
      if (getState(id) == ModelState.downloading) {
        _setState(id, ModelState.error, error: _friendlyDownloadError(e));
      }
    } catch (e, stackTrace) {
      _log.severe(
          'Error inesperado al descargar ${config.displayName}', e, stackTrace);
      if (getState(id) == ModelState.downloading) {
        _setState(id, ModelState.error, error: e.toString());
      }
    } finally {
      _downloadProgress.remove(id);
    }
  }

  Future<void> cancelDownload(ModelId id, {String reason = 'usuario'}) async {
    if (getState(id) != ModelState.downloading) return;
    // Traza con la pila de llamada: un S22 informó de descargas canceladas al
    // salir de la pantalla de modelos y la causa no se ve leyendo el código.
    _log.warning('[MODEL] descarga de ${id.name} CANCELADA (motivo: $reason)\n'
        '${StackTrace.current.toString().split('\n').take(6).join('\n')}');

    // Cambiar el estado hace que isCancelled() sea true en el descargador.
    _setState(id, ModelState.notDownloaded);
    // Aborta el cliente si está bloqueado en red (conserva el .part para reanudar).
    _store.cancelDownload(models[id]!.fileName);
  }

  Future<void> deleteModel(ModelId id) async {
    await cancelDownload(id, reason: 'borrar modelo');
    if (getState(id) == ModelState.ready) await unloadModel(id);
    // Elimina el fichero del modelo y cualquier descarga parcial pendiente.
    await _store.delete(models[id]!.fileName);
    _setState(id, ModelState.notDownloaded);
  }

  /// Traduce una excepción de descarga a un mensaje claro para el usuario.
  String _friendlyDownloadError(DownloadException e) {
    switch (e.kind) {
      case DownloadErrorKind.checksum:
        return 'La descarga se corrompió (checksum no coincide). Reintenta la descarga.';
      case DownloadErrorKind.network:
        return 'Error de red durante la descarga. Verifica tu conexión y reintenta.';
      case DownloadErrorKind.notConfigured:
        return 'Modelo no configurado: falta la URL de descarga.';
      case DownloadErrorKind.io:
        return 'No se pudo guardar el archivo del modelo en el dispositivo.';
    }
  }

  // TAREA 4e: Carga en memoria
  Future<void> loadModel(ModelId id) async {
    if (getState(id) != ModelState.downloaded) {
      throw StateError(
          'El modelo ${id.name} no está descargado. Estado actual: ${getState(id)}');
    }
    _setState(id, ModelState.loading);
    try {
      final fileName = models[id]!.fileName;
      final path = await _store.locate(fileName);
      final sizeMb = await _store.sizeMb(fileName);
      // La RUTA importa para el diagnóstico, no es adorno: el modelo se mapea
      // con `mmap` (useMmap por defecto) y en modo debug vive en almacenamiento
      // **externo** (el `_store`), que en Android es un volumen
      // emulado por FUSE. Los fallos de página del prefill a través de FUSE son
      // mucho más caros que sobre el almacenamiento interno, así que el tiempo
      // hasta el primer token depende de dónde esté el fichero.
      _log.info('[MODEL] Cargando ${id.name} (${sizeMb}MB) nCtx=$contextSize '
          'useMlock=false ruta=$path');
      logMemory('antes-de-cargar:${id.name}');
      final sw = Stopwatch()..start();

      final contextId = await _engine.loadContext(
        path,
        nCtx: contextSize,
        nThreads: 4,
        // `useMlock=false` (no fijar los pesos en RAM) + `nCtx` acotado evitan el
        // OOM que sí provocaba un modelo pesado como Phi-3 Mini (~2.3 GB fijados
        // + ~1.5 GB de KV cache a 4096 → ~4.5 GB → Android mataba el proceso).
        // Con Qwen2.5 1.5B (~1 GB) hay holgura, pero la política se mantiene por
        // prudencia (permite paginar mmap bajo presión de memoria).
        useMlock: false,
      );

      sw.stop();
      logMemory('tras-cargar:${id.name}');

      if (contextId == null) {
        throw Exception('Fallo al inicializar el contexto del modelo.');
      }

      _contexts[id] = contextId;
      await _detectTemplate(path, models[id]!.displayName);
      _setState(id, ModelState.ready);
      _log.info('[MODEL] ${id.name} listo en ${sw.elapsedMilliseconds}ms');
    } catch (e, stackTrace) {
      // Punto más probable de un fallo nativo si el fichero está corrupto o no
      // hay memoria suficiente (aunque un OOM real mata el proceso sin llegar aquí).
      const errorMessage =
          'Fallo al cargar el modelo. El archivo puede estar corrupto o incompleto. '
          'Por favor, elimínelo y descárguelo de nuevo.';
      _log.severe(
          '[MODEL][CRASH] Error al cargar ${id.name}: $errorMessage '
          '| rss=${currentRssMb()}MB',
          e,
          stackTrace);
      _setState(id, ModelState.error, error: errorMessage);
      rethrow;
    }
  }

  // TAREA 4f: Descarga de memoria
  ///
  /// Con [force] se libera también un modelo `isRequired`. `isRequired` significa
  /// "debe estar **disponible**" (descargado en disco), **no** "no puede salir de
  /// RAM": `getContext` lo vuelve a cargar solo cuando haga falta (estado
  /// `downloaded` → `loadModel`). Se usa al ir a segundo plano o bajo presión de
  /// memoria, donde retener ~1,1 GB hace que Android mate el proceso.
  Future<void> unloadModel(ModelId id, {bool force = false}) async {
    if (getState(id) != ModelState.ready) return;
    if (models[id]!.isRequired && !force) {
      _log.info('No se puede descargar el modelo general requerido.');
      return;
    }
    _setState(id, ModelState.unloading);
    try {
      final contextId = _contexts[id];
      if (contextId != null) {
        await _engine.releaseContext(contextId);
      }
      _contexts.remove(id);
      if (id == ModelId.general) activeLocator = null;
      _setState(id, ModelState.downloaded);
      _log.info('Modelo ${id.name} descargado de memoria.');
    } catch (e, stackTrace) {
      _log.severe('Error al descargar ${id.name}', e, stackTrace);
      _setState(id, ModelState.error, error: e.toString());
    }
  }

  /// Importa el fichero de [ref] al almacén y lo carga como modelo activo.
  ///
  /// Es **la** ruta por la que entra un modelo aportado por el usuario (drag &
  /// drop o selector), y está diseñada para que sus bytes **nunca** pasen por el
  /// heap de Dart: en web el almacén canaliza el `ReadableStream` del `File` a
  /// OPFS y devuelve un localizador; en nativo el localizador es la ruta que ya
  /// teníamos y no se copia nada. Ver `docs/17-plan-dropgguf.md` §4.4 y §5.3.
  ///
  /// [onProgress] recibe `(bytes procesados, total)` durante la importación.
  Future<void> importAndLoadModel(
    ModelFileRef ref, {
    void Function(int done, int total)? onProgress,
  }) async {
    const id = ModelId.general;
    if (_isGenerating[id] == true || getState(id) == ModelState.loading) {
      throw StateError('Espera a que termine la generación o la carga actual.');
    }
    final previous = _contexts[id];
    final wasReady = isModelReady(id);
    _setState(id, ModelState.loading);
    try {
      _log.info('[MODEL] Importando "${ref.fileName}" (${ref.sizeLabel})…');
      logMemory('antes-de-importar');
      final sw = Stopwatch()..start();

      final stored = await _store.importFile(ref, onProgress: onProgress);
      _log.info('[MODEL] Importado en ${sw.elapsedMilliseconds}ms → '
          '${stored.locator}');
      logMemory('tras-importar');

      await _loadFromLocator(id, stored);
      if (!kIsWeb && previous != null && previous != _contexts[id]) {
        try {
          await _engine.releaseContext(previous);
        } catch (e) {
          _log.warning('No se pudo liberar el contexto anterior: $e');
        }
      }
    } catch (e, stackTrace) {
      _log.severe('[MODEL] Error al importar y cargar "${ref.fileName}"', e,
          stackTrace);
      if (wasReady && previous != null && _contexts[id] == previous && !kIsWeb) {
        _setState(id, ModelState.ready);
      } else {
        _setState(id, ModelState.error,
            error: 'No se pudo cargar el modelo seleccionado: $e');
      }
      rethrow;
    }
  }

  /// Carga en memoria un modelo ya presente en el almacén.
  Future<void> _loadFromLocator(ModelId id, StoredModel stored) async {
    final sw = Stopwatch()..start();
    final contextId = await _engine.loadContext(
      stored.locator,
      nCtx: contextSize,
      nThreads: 4,
      useMlock: false,
    );
    sw.stop();
    if (contextId == null) {
      throw Exception('Fallo al inicializar el contexto del modelo.');
    }
    _contexts[id] = contextId;
    _activeModel = stored;
    await _detectTemplate(stored.locator, stored.name);
    markUsed(id);
    _setState(id, ModelState.ready);
    logMemory('tras-cargar-contexto');
    _log.info('[MODEL] "${stored.name}" listo en ${sw.elapsedMilliseconds}ms');
  }

  /// Intenta dejar un modelo listo en **web** sin intervención del usuario, en
  /// dos pasos y en este orden:
  ///
  ///   1. **Un modelo que el usuario ya importó** (presente en OPFS). Es el
  ///      requisito de producto «si ya existía un modelo previamente autorizado,
  ///      la app debe detectarlo y cargarlo automáticamente».
  ///   2. Un modelo servido junto a la app ([_webAutoModelUrl]), útil en
  ///      desarrollo.
  ///
  /// Best-effort: si no hay ninguno, el estado queda en `notDownloaded` (no
  /// `error`) y la UI invita a soltar un `.gguf`.
  Future<void> _tryAutoLoadWebModel() async {
    const id = ModelId.general;
    _setState(id, ModelState.loading);

    try {
      final stored = await _store.listStored();
      if (stored.isNotEmpty) {
        _log.info('[MODEL] Web: ${stored.length} modelo(s) en OPFS; cargando '
            '"${stored.first.name}".');
        await _loadFromLocator(id, stored.first);
        return;
      }
    } catch (e) {
      _log.info('[MODEL] Web: no se pudo reutilizar un modelo de OPFS ($e).');
    }

    try {
      _log.info('[MODEL] Web: intentando "$_webAutoModelUrl"…');
      await _loadFromLocator(
        id,
        const StoredModel(
            locator: _webAutoModelUrl, name: 'model.gguf', sizeBytes: -1),
      );
    } catch (e) {
      // Si mientras tanto se instaló un modelo (catálogo o .gguf del usuario),
      // este fallo de la autocarga no debe pisar su estado.
      if (getState(id) == ModelState.loading && _activeModel == null) {
        _setState(id, ModelState.notDownloaded);
      }
      _log.info('[MODEL] Web: sin modelo ($e). Suelta un .gguf sobre el chat, '
          'o coloca uno en web/models/model.gguf.');
    }
  }

  /// Libera de RAM **todos** los contextos cargados (incluido el general).
  ///
  /// Pensado para dos señales del sistema en gama baja (4 GB): la app pasa a
  /// segundo plano y la advertencia de presión de memoria. Un contexto de
  /// Qwen2.5-1.5B ocupa ~1,1 GB; si se retiene mientras la app está en segundo
  /// plano, Android mata el proceso (síntoma observado en A24: `lifecycle:paused`
  /// con `rss≈480MB max≈1154MB` → `memory-pressure` → *Lost connection to device*).
  ///
  /// **Nunca** interrumpe una generación en curso (`_isGenerating`): abortar la
  /// `completion` nativa liberando su contexto provocaría un fallo nativo. Los
  /// modelos omitidos se liberarán en el siguiente ciclo de auto-unload.
  /// La recarga es transparente: `getContext` vuelve a cargar bajo demanda.
  Future<void> releaseAllContexts({String reason = 'sin especificar'}) async {
    final loaded =
        ModelId.values.where((id) => getState(id) == ModelState.ready).toList();
    if (loaded.isEmpty) return;

    final skipped = <String>[];
    for (final id in loaded) {
      if (_isGenerating[id] == true) {
        skipped.add(id.name);
        continue;
      }
      await unloadModel(id, force: true);
    }
    _log.info('[MEMORY] Contextos liberados ($reason): '
        '${loaded.length - skipped.length}/${loaded.length}'
        '${skipped.isEmpty ? '' : ' — omitidos por generación en curso: '
            '${skipped.join(", ")}'}');
  }

  // TAREA 4g: Carga bajo demanda. Devuelve el `contextId` del modelo cargado.
  Future<double?> getContext(ModelId id) async {
    switch (getState(id)) {
      case ModelState.ready:
        return _contexts[id];
      case ModelState.downloaded:
        await loadModel(id);
        return _contexts[id];
      case ModelState.loading:
        _log.info('Esperando a que ${id.name} termine de cargar...');
        return Future.any([
          _waitForState(id, ModelState.ready, const Duration(seconds: 30)),
          Future.delayed(const Duration(seconds: 30)).then((_) =>
              throw TimeoutException(
                  'Timeout esperando la carga del modelo ${id.name}'))
        ]).then((_) => _contexts[id]);
      default:
        throw StateError(
            'El modelo ${id.name} no está disponible para obtener contexto. Estado: ${getState(id)}');
    }
  }

  // --- Lógica de Inferencia y Ciclo de Vida ---

  void markUsed(ModelId id) {
    _lastUsed[id] = DateTime.now();
  }

  /// Inicia la generación de tokens delegando en el [GenerationCoordinator], que
  /// serializa por contexto y aborta con `stopCompletion` al cancelar (evita el
  /// error nativo "context is busy").
  Stream<String> generateStream(
      {required dynamic contextId,
      required String prompt,
      GenerationTrace? trace,
      UsuarioModelo? usuario, GenerationOptions? options}) {
    // Antes de tocar el coordinador: una generación nueva aborta la anterior.
    final impedimento = uso.impedimento(usuario);
    if (impedimento != null) return Stream.error(StateError(impedimento));
    if (contextId == null) {
      final c = StreamController<String>();
      c
        ..addError(StateError('[ModelManager] Contexto no válido.'))
        ..close();
      return c.stream;
    }
    final contextIdDouble = (contextId as num).toDouble();
    return _generation.generate(contextIdDouble, prompt,
        trace: trace, options: options);
  }

  // TAREA 4h: Auto-unload por inactividad
  void _startAutoUnloadTimer() {
    _autoUnloadTimer = Timer.periodic(const Duration(minutes: 5), (timer) {
      _log.info('Ejecutando ciclo de auto-unload...');
      final now = DateTime.now();
      final unloadThreshold = now.subtract(const Duration(minutes: 10));

      for (final id in ModelId.values) {
        if (models[id]!.isRequired ||
            getState(id) != ModelState.ready ||
            _isGenerating[id] == true) {
          continue;
        }
        final lastUsedTime = _lastUsed[id];
        if (lastUsedTime == null || lastUsedTime.isBefore(unloadThreshold)) {
          _log.info('Modelo ${id.name} inactivo. Descargando de memoria...');
          unloadModel(id);
        }
      }
    });
  }

  // --- Utilidades ---

  void _setState(ModelId id, ModelState state, {String? error}) {
    final prev = _states[id];
    if (prev != state) {
      _log.info('[MODEL] ${id.name}: ${prev?.name} -> ${state.name}'
          '${error == null ? '' : ' ($error)'}');
    }
    _states[id] = state;
    if (state == ModelState.error) {
      _errorMessages[id] = error ?? 'Error desconocido';
    } else {
      _errorMessages.remove(id);
    }
    notifyListeners();
  }

  Future<void> _waitForState(
      ModelId id, ModelState targetState, Duration timeout) async {
    final completer = Completer<void>();
    Timer? timer;

    void listener() {
      if (getState(id) == targetState) {
        timer?.cancel();
        if (!completer.isCompleted) completer.complete();
        removeListener(listener);
      }
    }

    addListener(listener);
    timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        removeListener(listener);
        completer.completeError(TimeoutException(
            'Timeout esperando estado $targetState para ${id.name}'));
      }
    });

    return completer.future;
  }
}

/// Resultado de [ModelManager.refreshCatalog].
enum CatalogRefresh { updated, upToDate, notConfigured, failed }
