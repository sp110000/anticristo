// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// API Dart del motor llama.cpp de Vierordt.
//
// Cada modelo vive en un **isolate de trabajo** propio: la carga y la
// generación de llama.cpp son llamadas bloqueantes que, en el isolate de la UI,
// congelarían la app. Los tokens llegan por un `SendPort`. La parada se pide
// desde el isolate llamante con `vllm_stop` (atómica en C), así que corta al
// instante incluso durante el prefill.
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'src/bindings.dart';

/// Parámetros de muestreo de una generación.
class LlamaSampling {
  final int nPredict;
  final double temperature;
  final int topK;
  final double topP;
  final double minP;
  final double repeatPenalty;
  final int repeatLastN;
  final int seed;

  /// Gramática GBNF que la respuesta tiene que cumplir, o vacía.
  final String gramatica;

  const LlamaSampling({
    this.nPredict = 512,
    this.temperature = 0.3,
    this.topK = 40,
    this.topP = 0.95,
    this.minP = 0.05,
    this.repeatPenalty = 1.1,
    this.repeatLastN = 256,
    this.seed = 0xC0FFEE,
    this.gramatica = '',
  });
}

/// Una conversación en el formato propio del modelo: su plantilla escribe el prompt y sus
/// llamadas a herramientas salen ya leídas. [peticion] es el JSON de `vllm_chat`.
class LlamaChat {
  final String peticion;

  /// Paradas de quien pide; las del modelo las pone él.
  final List<String> stops;
  const LlamaChat(this.peticion, {this.stops = const []});
}

/// Una de las respuestas de [LlamaModel.generateMany].
class LlamaCandidate {
  final String texto;

  /// Acabó por falta de sitio, no porque el modelo terminara.
  final bool cortada;
  const LlamaCandidate(this.texto, {this.cortada = false});
}

class LlamaException implements Exception {
  final String message;
  LlamaException(this.message);
  @override
  String toString() => 'LlamaException: $message';
}

/// Versión de llama.cpp compilada en la librería nativa.
String llamaCppBuild() => VllmBindings.open().llamaBuild().toDartString();

/// Permite (o no) cargar el módulo de GPU. Llamar ANTES de cargar ningún
/// modelo: solo cuenta la primera inicialización del proceso. Sin llamarla, no
/// se usa GPU.
void llamaConfigure({required bool allowGpu}) {
  try {
    VllmBindings.open().configure(allowGpu ? 1 : 0);
  } catch (_) {}
}

/// GPUs que ve el motor (p. ej. «NVIDIA GeForce RTX 3060»), separadas por
/// «; ». Vacío si solo hay CPU, si la librería no trae backend de GPU o si no
/// se permitió con [llamaConfigure]. Inicializa los backends.
String llamaGpuInfo() {
  try {
    return VllmBindings.open().gpuInfo().toDartString();
  } catch (_) {
    return '';
  }
}

/// Un modelo GGUF cargado en un isolate de trabajo.
class LlamaModel {
  LlamaModel._(this._isolate, this._commands, this._address, this.chatTemplate,
      this.nCtx, this.memoria);

  final Isolate _isolate;
  final SendPort _commands;
  final int _address;

  /// Plantilla Jinja incrustada en el GGUF, o `null`.
  final String? chatTemplate;

  /// Tamaño de contexto efectivo (tokens).
  final int nCtx;

  /// Megas del modelo en cada sitio: `GPU Vulkan0=14200;RAM Host=6100`.
  final String memoria;

  bool _busy = false;

  /// Tokens del prompt reutilizados de la caché KV en la última generación (el
  /// resto se evaluó). En una conversación, casi todo el prompt se reutiliza.
  int lastReusedTokens = 0;

  /// Tokens generados en la última generación (lo que devuelve
  /// `vllm_generate`; 0 si terminó con error).
  int lastGeneratedTokens = 0;

  /// Tokens que ocupaba el prompt de la última generación.
  int lastPromptTokens = 0;

  /// La última generación acabó por falta de sitio (`nPredict` o la ventana).
  bool lastTruncated = false;

  /// Tokens propuestos copiando del contexto y cuántos aceptó el modelo en la
  /// última generación. Los aceptados salen casi gratis.
  int lastDraftedTokens = 0;
  int lastAcceptedTokens = 0;

  /// Lo que se entendió de la última [LlamaChat] (JSON de `vllm_chat_result`), o `null`
  /// si no se pudo usar y la respuesta salió del prompt normal.
  String? lastChat;

  /// Por qué no se pudo usar la última [LlamaChat].
  String? lastChatError;
  bool _disposed = false;
  VllmBindings? _stopBindings;

  /// Carga [path]. `nGpuLayers = 0` (por defecto) usa solo la CPU; `-1`
  /// pone en la GPU lo que quepa y el resto en RAM (Vulkan/Metal, si la librería
  /// trae ese backend y hay dispositivo). Falla si no cabe nada útil.
  static Future<LlamaModel> load(String path,
      {int nCtx = 4096, int nThreads = 0, int nGpuLayers = 0}) async {
    final ready = ReceivePort();
    final isolate =
        await Isolate.spawn(_worker, ready.sendPort, debugName: 'vierordt_llm');
    final events = StreamIterator(ready);
    await events.moveNext();
    final commands = events.current as SendPort;
    commands.send(['load', path, nCtx, nThreads, nGpuLayers]);
    await events.moveNext();
    final reply = events.current as List;
    await events.cancel();
    if (reply[0] != 'loaded') {
      isolate.kill(priority: Isolate.immediate);
      throw LlamaException(reply[1] as String);
    }
    return LlamaModel._(isolate, commands, reply[1] as int, reply[2] as String?,
        reply[3] as int, reply[4] as String);
  }

  /// Genera desde [prompt] (ya formateado). Emite fragmentos de texto. Cancelar
  /// la suscripción detiene la generación. Con [chat] se usa el formato propio del
  /// modelo, y [prompt] solo si no lo admite (ver [lastChat]).
  Stream<String> generate(String prompt,
      {LlamaSampling sampling = const LlamaSampling(),
      List<String> stops = const [],
      LlamaChat? chat}) {
    if (_disposed) throw StateError('Modelo liberado.');
    if (_busy) throw StateError('El modelo ya está generando.');
    _busy = true;
    final port = ReceivePort();
    late final StreamController<String> out;
    // Cancelar termina cuando el motor ha parado de verdad: así quien corta un
    // `await for` puede pedir otra generación a continuación.
    final parado = Completer<void>();
    out = StreamController<String>(onCancel: () {
      if (!parado.isCompleted) stop();
      return parado.future;
    });
    port.listen((msg) {
      final m = msg as List;
      switch (m[0]) {
        case 'tok':
          if (!out.isClosed) out.add(m[1] as String);
        case 'done':
          _busy = false;
          parado.complete();
          _anotar(m);
          lastChat = m[7] as String?;
          lastChatError = m[8] as String?;
          port.close();
          final code = m[1] as int;
          if (code < 0 && !out.isClosed) {
            out.addError(LlamaException(_describe(code)));
          }
          out.close();
      }
    });
    _commands.send(['gen', port.sendPort, prompt, sampling, stops, chat]);
    return out.stream;
  }

  /// Varias respuestas a [prompt] a la vez, una por muestreo: el prompt se lee una
  /// sola vez y todas avanzan en el mismo paso, así que cuestan bastante menos que
  /// una detrás de otra. El tope de tokens y la gramática son los del primero. Si
  /// no caben todas en la ventana, vuelven menos. Con [stop], las que hubiera
  /// terminadas. Gasta memoria solo mientras dura.
  /// [alTrozo] recibe lo que va escribiendo cada una.
  Future<List<LlamaCandidate>> generateMany(
      String prompt, List<LlamaSampling> samplings,
      {List<String> stops = const [],
      void Function(int i, String trozo)? alTrozo}) async {
    if (_disposed) throw StateError('Modelo liberado.');
    if (_busy) throw StateError('El modelo ya está generando.');
    if (samplings.isEmpty) return const [];
    _busy = true;
    final port = ReceivePort();
    _commands.send(['many', port.sendPort, prompt, samplings, stops]);
    try {
      final textos = [for (final _ in samplings) StringBuffer()];
      await for (final msg in port) {
        final m = msg as List;
        if (m[0] == 'tok') {
          textos[m[1] as int].write(m[2]);
          alTrozo?.call(m[1] as int, m[2] as String);
          continue;
        }
        _anotar(m);
        final code = m[1] as int;
        if (code < 0) throw LlamaException(_describe(code));
        return [
          for (final (i, estado) in (m[7] as List<int>).indexed)
            if (estado == 0 || estado == 1)
              LlamaCandidate(textos[i].toString(), cortada: estado == 1)
        ];
      }
      return const [];
    } finally {
      _busy = false;
      port.close();
    }
  }

  void _anotar(List m) {
    final code = m[1] as int;
    lastGeneratedTokens = code < 0 ? 0 : code;
    lastReusedTokens = m[2] as int;
    lastDraftedTokens = m[3] as int;
    lastAcceptedTokens = m[4] as int;
    lastPromptTokens = m[5] as int;
    lastTruncated = m[6] as bool;
  }

  /// Detiene la generación en curso (también durante el prefill).
  void stop() {
    if (_disposed) return;
    (_stopBindings ??= VllmBindings.open())
        .stop(Pointer<Void>.fromAddress(_address));
  }

  bool get isGenerating => _busy;

  /// Libera el modelo y su isolate.
  Future<void> dispose() async {
    if (_disposed) return;
    stop();
    _disposed = true;
    final done = ReceivePort();
    _commands.send(['free', done.sendPort]);
    await done.first
        .timeout(const Duration(seconds: 30), onTimeout: () => null);
    done.close();
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }

  static String _describe(int code) => switch (code) {
        -2 => 'no se pudo tokenizar el prompt',
        -3 => 'el prompt no cabe en el contexto del modelo',
        -4 => 'fallo al evaluar el modelo',
        -5 => 'la gramática no es válida',
        -6 => 'no hay memoria para varias respuestas a la vez',
        _ => 'error del motor ($code)',
      };
}

// ── Isolate de trabajo ──────────────────────────────────────────────────────

SendPort? _genPort;

int _onToken(Pointer<Utf8> piece, Pointer<Void> user) {
  _genPort?.send(['tok', piece.toDartString()]);
  return 0;
}

void _muestreo(VllmSampling s, LlamaSampling p) => s
  ..nPredict = p.nPredict
  ..temperature = p.temperature
  ..topK = p.topK
  ..topP = p.topP
  ..minP = p.minP
  ..repeatPenalty = p.repeatPenalty
  ..repeatLastN = p.repeatLastN
  ..seed = p.seed;

/// Prepara lo común a las dos formas de generar y devuelve el mensaje de fin.
List _generar(VllmBindings b, Pointer<Void> model, String texto,
    List<LlamaSampling> muestreos, List<String> paradas,
    int Function(Pointer<Utf8>, Pointer<VllmSampling>, Pointer<Pointer<Utf8>>) motor) {
  final prompt = texto.toNativeUtf8();
  final gramatica = muestreos.first.gramatica.toNativeUtf8();
  final s = calloc<VllmSampling>(muestreos.length);
  for (var i = 0; i < muestreos.length; i++) {
    _muestreo((s + i).ref, muestreos[i]);
  }
  final arr = calloc<Pointer<Utf8>>(paradas.isEmpty ? 1 : paradas.length);
  for (var i = 0; i < paradas.length; i++) {
    arr[i] = paradas[i].toNativeUtf8();
  }
  final code = b.setGrammar(model, gramatica) != 0 ? -5 : motor(prompt, s, arr);
  for (var i = 0; i < paradas.length; i++) {
    calloc.free(arr[i]);
  }
  calloc
    ..free(arr)
    ..free(s)
    ..free(gramatica)
    ..free(prompt);
  return [
    'done',
    code,
    b.lastReused(model),
    b.lastDrafted(model),
    b.lastAccepted(model),
    b.lastPrompt(model),
    b.lastTruncated(model) != 0,
  ];
}

int _onCandidate(int i, Pointer<Utf8> piece, Pointer<Void> user) {
  _genPort?.send(['tok', i, piece.toDartString()]);
  return 0;
}

void _worker(SendPort ready) {
  final commands = ReceivePort();
  ready.send(commands.sendPort);
  late final VllmBindings b;
  Pointer<Void> model = nullptr;

  commands.listen((msg) {
    final m = msg as List;
    switch (m[0]) {
      case 'load':
        try {
          b = VllmBindings.open();
        } catch (e) {
          ready.send(['error', 'librería nativa no disponible: $e']);
          return;
        }
        final path = (m[1] as String).toNativeUtf8();
        final err = calloc<Uint8>(512).cast<Utf8>();
        final params = calloc<VllmParams>();
        params.ref
          ..nCtx = m[2] as int
          ..nThreads = m[3] as int
          ..nGpuLayers = m[4] as int
          ..useMmap = 1;
        model = b.load(path, params.ref, err, 512);
        if (model == nullptr) {
          ready.send(['error', err.toDartString()]);
        } else {
          final t = b.chatTemplate(model);
          ready.send([
            'loaded',
            model.address,
            t == nullptr ? null : t.toDartString(),
            b.nCtx(model),
            b.memory(model).toDartString(),
          ]);
        }
        calloc
          ..free(path)
          ..free(err)
          ..free(params);
      case 'gen':
        final reply = m[1] as SendPort;
        _genPort = reply;
        final cb = NativeCallable<TokenCbNative>.isolateLocal(_onToken,
            exceptionalReturn: 1);
        final muestreo = [m[3] as LlamaSampling];
        List pedir(String texto, List<String> paradas, {bool chat = false}) =>
            _generar(
                b,
                model,
                texto,
                muestreo,
                paradas,
                (prompt, s, arr) => (chat ? b.chat : b.generate)(model, prompt,
                    s.ref, arr, paradas.length, cb.nativeFunction, nullptr));
        final chat = m[5] as LlamaChat?;
        String? dicho, porque;
        List? fin;
        if (chat != null) {
          fin = pedir(chat.peticion, chat.stops, chat: true);
          final r = b.chatResult(model).toDartString();
          if (fin[1] == -7) {
            fin = null;
            porque = r;
          } else {
            dicho = r;
          }
        }
        fin ??= pedir(m[2] as String, (m[4] as List).cast<String>());
        cb.close();
        _genPort = null;
        reply.send([...fin, dicho, porque]);
      case 'many':
        final cb = NativeCallable<CandidateCbNative>.isolateLocal(_onCandidate,
            exceptionalReturn: 1);
        final muestreos = (m[3] as List).cast<LlamaSampling>();
        final paradas = (m[4] as List).cast<String>();
        final reply = _genPort = m[1] as SendPort;
        final fin = _generar(
            b,
            model,
            m[2] as String,
            muestreos,
            paradas,
            (prompt, s, arr) => b.generateMany(model, prompt, s,
                muestreos.length, arr, paradas.length, cb.nativeFunction, nullptr));
        cb.close();
        _genPort = null;
        reply.send([
          ...fin,
          [for (var i = 0; i < muestreos.length; i++) b.candidateState(model, i)]
        ]);
      case 'free':
        if (model != nullptr) b.free(model);
        model = nullptr;
        (m[1] as SendPort).send(true);
        commands.close();
    }
  });
}

// ── Embeddings ──────────────────────────────────────────────────────────────

/// Modelo de **embeddings** GGUF (p. ej. multilingual-e5-small) en su propio
/// isolate: genera los vectores de la búsqueda por significado con el mismo
/// llama.cpp que el chat.
class LlamaEmbedder {
  LlamaEmbedder._(this._isolate, this._commands, this.dimension);

  final Isolate _isolate;
  final SendPort _commands;

  /// Dimensión de los vectores (384 en multilingual-e5-small).
  final int dimension;
  bool _disposed = false;
  Future<void> _queue = Future.value();

  static Future<LlamaEmbedder> load(String path, {int nThreads = 0}) async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(_embedWorker, ready.sendPort,
        debugName: 'vierordt_embed');
    final events = StreamIterator(ready);
    await events.moveNext();
    final commands = events.current as SendPort;
    commands.send(['load', path, nThreads]);
    await events.moveNext();
    final reply = events.current as List;
    await events.cancel();
    if (reply[0] != 'loaded') {
      isolate.kill(priority: Isolate.immediate);
      throw LlamaException(reply[1] as String);
    }
    return LlamaEmbedder._(isolate, commands, reply[1] as int);
  }

  /// Vector normalizado L2 de [text]. Las llamadas se serializan.
  Future<List<double>> embed(String text) {
    if (_disposed) throw StateError('Embedder liberado.');
    final result = _queue.then((_) async {
      final port = ReceivePort();
      _commands.send(['embed', port.sendPort, text]);
      final reply = await port.first as List;
      port.close();
      if (reply[0] != 'ok') throw LlamaException(reply[1] as String);
      return (reply[1] as List).cast<double>();
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _queue;
    final done = ReceivePort();
    _commands.send(['free', done.sendPort]);
    await done.first
        .timeout(const Duration(seconds: 30), onTimeout: () => null);
    done.close();
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }
}

void _embedWorker(SendPort ready) {
  final commands = ReceivePort();
  ready.send(commands.sendPort);
  late final VllmBindings b;
  Pointer<Void> e = nullptr;
  Pointer<Float> buf = nullptr;
  var dim = 0;

  commands.listen((msg) {
    final m = msg as List;
    switch (m[0]) {
      case 'load':
        try {
          b = VllmBindings.open();
        } catch (err) {
          ready.send(['error', 'librería nativa no disponible: $err']);
          return;
        }
        final path = (m[1] as String).toNativeUtf8();
        final err = calloc<Uint8>(512).cast<Utf8>();
        e = b.embedLoad(path, m[2] as int, err, 512);
        if (e == nullptr) {
          ready.send(['error', err.toDartString()]);
        } else {
          dim = b.embedDim(e);
          buf = calloc<Float>(dim);
          ready.send(['loaded', dim]);
        }
        calloc
          ..free(path)
          ..free(err);
      case 'embed':
        final reply = m[1] as SendPort;
        final text = (m[2] as String).toNativeUtf8();
        final rc = b.embed(e, text, buf, dim);
        calloc.free(text);
        if (rc < 0) {
          reply.send(['error', 'fallo al generar el embedding ($rc)']);
        } else {
          reply.send(['ok', List<double>.generate(rc, (i) => buf[i])]);
        }
      case 'free':
        if (e != nullptr) b.embedFree(e);
        if (buf != nullptr) calloc.free(buf);
        e = nullptr;
        (m[1] as SendPort).send(true);
        commands.close();
    }
  });
}

/// Modelo de visión que lee imágenes (PaddleOCR-VL y similares): GGUF + mmproj.
class LlamaVision {
  LlamaVision._(this._isolate, this._commands, this._address);

  final Isolate _isolate;
  final SendPort _commands;
  final int _address;
  bool _disposed = false;
  Future<void> _queue = Future.value();

  static Future<LlamaVision> load(String path, String mmproj,
      {int nThreads = 0}) async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(_visionWorker, ready.sendPort,
        debugName: 'vierordt_vision');
    final events = StreamIterator(ready);
    await events.moveNext();
    final commands = events.current as SendPort;
    commands.send([path, mmproj, nThreads]);
    await events.moveNext();
    final reply = events.current as List;
    await events.cancel();
    if (reply[0] != 'loaded') {
      isolate.kill(priority: Isolate.immediate);
      throw LlamaException(reply[1] as String);
    }
    return LlamaVision._(isolate, commands, reply[1] as int);
  }

  /// Texto de la imagen [data] (PNG o JPEG). [prompt] lleva la plantilla del
  /// modelo y `<__media__>` donde va la imagen. Las llamadas se serializan.
  Future<String> read(Uint8List data, String prompt, {int nPredict = 1024}) {
    if (_disposed) throw StateError('Modelo de visión liberado.');
    final result = _queue.then((_) async {
      final port = ReceivePort();
      _commands.send(['read', port.sendPort, data, prompt, nPredict]);
      final reply = await port.first as List;
      port.close();
      if (reply[0] != 'ok') throw LlamaException(reply[1] as String);
      return reply[1] as String;
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Corta la lectura en curso.
  void stop() {
    if (!_disposed) {
      VllmBindings.open().visionStop(Pointer<Void>.fromAddress(_address));
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    stop();
    _disposed = true;
    await _queue;
    final done = ReceivePort();
    _commands.send(['free', done.sendPort]);
    await done.first
        .timeout(const Duration(seconds: 30), onTimeout: () => null);
    done.close();
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }
}

void _visionWorker(SendPort ready) {
  final commands = ReceivePort();
  ready.send(commands.sendPort);
  VllmBindings? b;
  Pointer<Void> v = nullptr;

  commands.listen((msg) {
    final m = msg as List;
    if (b == null) {
      final VllmBindings lib;
      try {
        lib = b = VllmBindings.open();
      } catch (err) {
        ready.send(['error', 'librería nativa no disponible: $err']);
        return;
      }
      final path = (m[0] as String).toNativeUtf8();
      final mmproj = (m[1] as String).toNativeUtf8();
      final err = calloc<Uint8>(512).cast<Utf8>();
      v = lib.visionLoad(path, mmproj, m[2] as int, err, 512);
      ready.send(
          v == nullptr ? ['error', err.toDartString()] : ['loaded', v.address]);
      calloc
        ..free(path)
        ..free(mmproj)
        ..free(err);
      return;
    }
    switch (m[0]) {
      case 'read':
        final reply = m[1] as SendPort;
        final data = m[2] as Uint8List;
        final buf = calloc<Uint8>(data.length);
        buf.asTypedList(data.length).setAll(0, data);
        final prompt = (m[3] as String).toNativeUtf8();
        final out = StringBuffer();
        final cb = NativeCallable<TokenCbNative>.isolateLocal(
            (Pointer<Utf8> piece, Pointer<Void> _) {
          out.write(piece.toDartString());
          return 0;
        }, exceptionalReturn: 1);
        final rc = b!.visionRead(v, buf, data.length, prompt, m[4] as int,
            cb.nativeFunction, nullptr);
        cb.close();
        calloc
          ..free(buf)
          ..free(prompt);
        reply.send(rc < 0
            ? ['error', 'no se pudo leer la imagen ($rc)']
            : ['ok', out.toString()]);
      case 'free':
        if (v != nullptr) b!.visionFree(v);
        v = nullptr;
        (m[1] as SendPort).send(true);
        commands.close();
    }
  });
}
