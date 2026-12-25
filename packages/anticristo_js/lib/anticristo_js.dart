// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// API Dart de la VM QuickJS aislada. Sin Flutter: también la usa la CLI.
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

typedef _RunC = Int32 Function(Pointer<Utf8>, Int64, Int32, Pointer<Int32>,
    Pointer<Utf8>, Int32);
typedef _RunD = int Function(
    Pointer<Utf8>, int, int, Pointer<Int32>, Pointer<Utf8>, int);

enum EstadoJs { correcto, excepcion, agotado, noDisponible }

class ResultadoJs {
  final EstadoJs estado;
  final String texto;
  const ResultadoJs(this.estado, this.texto);
}

/// Plataformas con la librería empaquetada.
bool get motorJsSoportado =>
    Platform.isAndroid || Platform.isLinux || Platform.isWindows || Platform.isMacOS;

DynamicLibrary _abrir() {
  // `ANTICRISTO_JS_LIB` lo fija el lanzador de la CLI y los tests.
  final ruta = Platform.environment['ANTICRISTO_JS_LIB'];
  if (ruta != null && ruta.isNotEmpty) return DynamicLibrary.open(ruta);
  return DynamicLibrary.open(Platform.isWindows
      ? 'anticristo_js.dll'
      : Platform.isMacOS
          ? '@rpath/libanticristo_js.dylib'
          : 'libanticristo_js.so');
}

/// Versión de QuickJS, o `null` si la librería no se puede cargar.
String? versionJs() {
  if (!motorJsSoportado) return null;
  try {
    return _abrir()
        .lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>(
            'ajs_version')()
        .toDartString();
  } catch (_) {
    return null;
  }
}

/// Una ejecución. [cancelar] la detiene aunque esté en un bucle infinito.
class EjecucionJs {
  final Pointer<Int32> _parar = calloc<Int32>();
  late final Future<ResultadoJs> resultado;
  bool _terminada = false;

  EjecucionJs(String codigo,
      {int memoria = 64 * 1024 * 1024,
      Duration limite = const Duration(seconds: 5)}) {
    final senal = _parar.address;
    final ms = limite.inMilliseconds;
    resultado = Isolate.run(() => _ejecutar(codigo, memoria, ms, senal))
        .whenComplete(() {
      _terminada = true;
      calloc.free(_parar);
    });
  }

  void cancelar() {
    if (!_terminada) _parar.value = 1;
  }
}

ResultadoJs _ejecutar(String codigo, int memoria, int ms, int senal) {
  final _RunD run;
  try {
    run = _abrir().lookupFunction<_RunC, _RunD>('ajs_run');
  } catch (e) {
    return ResultadoJs(
        EstadoJs.noDisponible, 'Motor de JavaScript no disponible: $e');
  }
  const cap = 64 * 1024;
  final c = codigo.toNativeUtf8();
  final out = calloc<Uint8>(cap).cast<Utf8>();
  try {
    final r = run(c, memoria, ms, Pointer<Int32>.fromAddress(senal), out, cap);
    return ResultadoJs(
        switch (r) {
          0 => EstadoJs.correcto,
          1 => EstadoJs.excepcion,
          2 => EstadoJs.agotado,
          _ => EstadoJs.noDisponible,
        },
        out.toDartString());
  } finally {
    calloc
      ..free(c)
      ..free(out);
  }
}
