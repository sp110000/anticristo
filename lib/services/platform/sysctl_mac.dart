// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Datos del equipo en macOS, sin lanzar procesos (la app va en el sandbox de Apple).
import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Valor entero de [nombre] (`hw.memsize`…), o `null` si este Mac no lo tiene.
int? sysctlMac(String nombre) => using((a) {
      final leer = DynamicLibrary.process().lookupFunction<
          Int32 Function(Pointer<Utf8>, Pointer<Void>, Pointer<Size>, Pointer<Void>, Size),
          int Function(Pointer<Utf8>, Pointer<Void>, Pointer<Size>, Pointer<Void>,
              int)>('sysctlbyname');
      // Los hay de 32 y de 64 bits; con ceros detrás se leen igual (little endian).
      final valor = a<Uint64>()..value = 0;
      final largo = a<Size>()..value = 8;
      return leer(nombre.toNativeUtf8(allocator: a), valor.cast(), largo, nullptr, 0) == 0
          ? valor.value
          : null;
    });
