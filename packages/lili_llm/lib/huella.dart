// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'src/bindings.dart';

/// SHA-256 de un archivo, en hexadecimal, calculado por la librería nativa en su
/// propio hilo. `null` si no está (iOS, pruebas) o no se pudo leer: quien llama
/// tiene que saber hacerlo de otra manera.
Future<String?> sha256Nativo(String ruta, {bool simple = false}) =>
    Isolate.run(() {
      final VllmBindings b;
      try {
        b = VllmBindings.open();
      } catch (_) {
        return null;
      }
      final r = ruta.toNativeUtf8();
      final sale = calloc<Uint8>(65).cast<Utf8>();
      try {
        return b.sha256File(r, simple ? 1 : 0, sale) == 0
            ? sale.toDartString()
            : null;
      } finally {
        calloc.free(r);
        calloc.free(sale);
      }
    });
