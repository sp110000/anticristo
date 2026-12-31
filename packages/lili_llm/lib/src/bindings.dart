// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Enlaces FFI a `src/lili_llm.h`. Mantener sincronizado con
// VLLM_ABI_VERSION: si cambia la interfaz C, cambia aquí.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

const int expectedAbiVersion = 11;

final class VllmParams extends Struct {
  @Int32()
  external int nCtx;
  @Int32()
  external int nThreads;
  @Int32()
  external int nGpuLayers;
  @Int32()
  external int useMmap;
}

final class VllmSampling extends Struct {
  @Int32()
  external int nPredict;
  @Float()
  external double temperature;
  @Int32()
  external int topK;
  @Float()
  external double topP;
  @Float()
  external double minP;
  @Float()
  external double repeatPenalty;
  @Int32()
  external int repeatLastN;
  @Uint32()
  external int seed;
}

typedef TokenCbNative = Int32 Function(Pointer<Utf8> piece, Pointer<Void> user);
typedef CandidateCbNative = Int32 Function(
    Int32 i, Pointer<Utf8> piece, Pointer<Void> user);

class VllmBindings {
  VllmBindings(DynamicLibrary lib)
      : abiVersion = lib.lookupFunction<Int32 Function(), int Function()>(
            'vllm_abi_version'),
        sha256File = lib.lookupFunction<
            Int32 Function(Pointer<Utf8>, Int32, Pointer<Utf8>),
            int Function(
                Pointer<Utf8>, int, Pointer<Utf8>)>('vllm_sha256_file'),
        llamaBuild = lib.lookupFunction<Pointer<Utf8> Function(),
            Pointer<Utf8> Function()>('vllm_llama_build'),
        gpuInfo = lib.lookupFunction<Pointer<Utf8> Function(),
            Pointer<Utf8> Function()>('vllm_gpu_info'),
        configure =
            lib.lookupFunction<Void Function(Int32), void Function(int)>(
                'vllm_configure'),
        load = lib.lookupFunction<
            Pointer<Void> Function(
                Pointer<Utf8>, VllmParams, Pointer<Utf8>, Int32),
            Pointer<Void> Function(
                Pointer<Utf8>, VllmParams, Pointer<Utf8>, int)>('vllm_load'),
        chatTemplate = lib.lookupFunction<Pointer<Utf8> Function(Pointer<Void>),
            Pointer<Utf8> Function(Pointer<Void>)>('vllm_chat_template'),
        nCtx = lib.lookupFunction<Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('vllm_n_ctx'),
        memory = lib.lookupFunction<Pointer<Utf8> Function(Pointer<Void>),
            Pointer<Utf8> Function(Pointer<Void>)>('vllm_memory'),
        generate = lib.lookupFunction<
            Int32 Function(
                Pointer<Void>,
                Pointer<Utf8>,
                VllmSampling,
                Pointer<Pointer<Utf8>>,
                Int32,
                Pointer<NativeFunction<TokenCbNative>>,
                Pointer<Void>),
            int Function(
                Pointer<Void>,
                Pointer<Utf8>,
                VllmSampling,
                Pointer<Pointer<Utf8>>,
                int,
                Pointer<NativeFunction<TokenCbNative>>,
                Pointer<Void>)>('vllm_generate'),
        chat = lib.lookupFunction<
            Int32 Function(
                Pointer<Void>,
                Pointer<Utf8>,
                VllmSampling,
                Pointer<Pointer<Utf8>>,
                Int32,
                Pointer<NativeFunction<TokenCbNative>>,
                Pointer<Void>),
            int Function(
                Pointer<Void>,
                Pointer<Utf8>,
                VllmSampling,
                Pointer<Pointer<Utf8>>,
                int,
                Pointer<NativeFunction<TokenCbNative>>,
                Pointer<Void>)>('vllm_chat'),
        chatResult = lib.lookupFunction<Pointer<Utf8> Function(Pointer<Void>),
            Pointer<Utf8> Function(Pointer<Void>)>('vllm_chat_result'),
        generateMany = lib.lookupFunction<
            Int32 Function(
                Pointer<Void>,
                Pointer<Utf8>,
                Pointer<VllmSampling>,
                Int32,
                Pointer<Pointer<Utf8>>,
                Int32,
                Pointer<NativeFunction<CandidateCbNative>>,
                Pointer<Void>),
            int Function(
                Pointer<Void>,
                Pointer<Utf8>,
                Pointer<VllmSampling>,
                int,
                Pointer<Pointer<Utf8>>,
                int,
                Pointer<NativeFunction<CandidateCbNative>>,
                Pointer<Void>)>('vllm_generate_many'),
        candidateState = lib.lookupFunction<
            Int32 Function(Pointer<Void>, Int32),
            int Function(Pointer<Void>, int)>('vllm_candidate_state'),
        setGrammar = lib.lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)>('vllm_set_grammar'),
        lastReused = lib.lookupFunction<Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('vllm_last_reused'),
        lastPrompt = lib.lookupFunction<Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('vllm_last_prompt'),
        lastTruncated = lib.lookupFunction<Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('vllm_last_truncated'),
        lastDrafted = lib.lookupFunction<Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('vllm_last_drafted'),
        lastAccepted = lib.lookupFunction<Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('vllm_last_accepted'),
        stop = lib.lookupFunction<Void Function(Pointer<Void>),
            void Function(Pointer<Void>)>('vllm_stop'),
        free = lib.lookupFunction<Void Function(Pointer<Void>),
            void Function(Pointer<Void>)>('vllm_free'),
        embedLoad = lib.lookupFunction<
            Pointer<Void> Function(Pointer<Utf8>, Int32, Pointer<Utf8>, Int32),
            Pointer<Void> Function(
                Pointer<Utf8>, int, Pointer<Utf8>, int)>('vllm_embed_load'),
        embedDim = lib.lookupFunction<Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('vllm_embed_dim'),
        embed = lib.lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, Int32),
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>,
                int)>('vllm_embed'),
        embedFree = lib.lookupFunction<Void Function(Pointer<Void>),
            void Function(Pointer<Void>)>('vllm_embed_free'),
        visionLoad = lib.lookupFunction<
            Pointer<Void> Function(
                Pointer<Utf8>, Pointer<Utf8>, Int32, Pointer<Utf8>, Int32),
            Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, int,
                Pointer<Utf8>, int)>('vllm_vision_load'),
        visionRead = lib.lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Uint8>, Int32, Pointer<Utf8>,
                Int32, Pointer<NativeFunction<TokenCbNative>>, Pointer<Void>),
            int Function(
                Pointer<Void>,
                Pointer<Uint8>,
                int,
                Pointer<Utf8>,
                int,
                Pointer<NativeFunction<TokenCbNative>>,
                Pointer<Void>)>('vllm_vision_read'),
        visionStop = lib.lookupFunction<Void Function(Pointer<Void>),
            void Function(Pointer<Void>)>('vllm_vision_stop'),
        visionFree = lib.lookupFunction<Void Function(Pointer<Void>),
            void Function(Pointer<Void>)>('vllm_vision_free');

  final int Function() abiVersion;
  final Pointer<Utf8> Function() llamaBuild;
  final Pointer<Utf8> Function() gpuInfo;
  final void Function(int) configure;
  final Pointer<Void> Function(Pointer<Utf8>, VllmParams, Pointer<Utf8>, int)
      load;
  final Pointer<Utf8> Function(Pointer<Void>) chatTemplate;
  final int Function(Pointer<Void>) nCtx;
  final Pointer<Utf8> Function(Pointer<Void>) memory;
  final int Function(
      Pointer<Void>,
      Pointer<Utf8>,
      VllmSampling,
      Pointer<Pointer<Utf8>>,
      int,
      Pointer<NativeFunction<TokenCbNative>>,
      Pointer<Void>) generate;
  final int Function(
      Pointer<Void>,
      Pointer<Utf8>,
      VllmSampling,
      Pointer<Pointer<Utf8>>,
      int,
      Pointer<NativeFunction<TokenCbNative>>,
      Pointer<Void>) chat;
  final Pointer<Utf8> Function(Pointer<Void>) chatResult;
  final int Function(
      Pointer<Void>,
      Pointer<Utf8>,
      Pointer<VllmSampling>,
      int,
      Pointer<Pointer<Utf8>>,
      int,
      Pointer<NativeFunction<CandidateCbNative>>,
      Pointer<Void>) generateMany;
  final int Function(Pointer<Void>, int) candidateState;
  final int Function(Pointer<Void>, Pointer<Utf8>) setGrammar;
  final int Function(Pointer<Void>) lastReused;
  final int Function(Pointer<Void>) lastPrompt;
  final int Function(Pointer<Void>) lastTruncated;
  final int Function(Pointer<Void>) lastDrafted;
  final int Function(Pointer<Void>) lastAccepted;
  final void Function(Pointer<Void>) stop;
  final void Function(Pointer<Void>) free;
  final Pointer<Void> Function(Pointer<Utf8>, int, Pointer<Utf8>, int)
      embedLoad;
  final int Function(Pointer<Void>) embedDim;
  final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, int) embed;
  final void Function(Pointer<Void>) embedFree;
  final int Function(Pointer<Utf8>, int, Pointer<Utf8>) sha256File;
  final Pointer<Void> Function(
      Pointer<Utf8>, Pointer<Utf8>, int, Pointer<Utf8>, int) visionLoad;
  final int Function(Pointer<Void>, Pointer<Uint8>, int, Pointer<Utf8>, int,
      Pointer<NativeFunction<TokenCbNative>>, Pointer<Void>) visionRead;
  final void Function(Pointer<Void>) visionStop;
  final void Function(Pointer<Void>) visionFree;

  /// Abre la librería nativa. `LILI_LLM_LIB` permite apuntar a un binario
  /// concreto (tests fuera de Flutter).
  static VllmBindings open() {
    final override = Platform.environment['LILI_LLM_LIB'];
    final DynamicLibrary lib;
    if (override != null && override.isNotEmpty) {
      lib = DynamicLibrary.open(override);
    } else if (Platform.isWindows) {
      lib = DynamicLibrary.open('lili_llm.dll');
    } else if (Platform.isMacOS) {
      // En Contents/Frameworks (scripts/build_macos.sh).
      lib = DynamicLibrary.open('@rpath/liblili_llm.dylib');
    } else if (Platform.isIOS) {
      lib = DynamicLibrary.process();
    } else {
      lib = DynamicLibrary.open('liblili_llm.so');
    }
    final b = VllmBindings(lib);
    final abi = b.abiVersion();
    if (abi != expectedAbiVersion) {
      throw StateError(
          'lili_llm: ABI $abi, se esperaba $expectedAbiVersion');
    }
    return b;
  }
}
