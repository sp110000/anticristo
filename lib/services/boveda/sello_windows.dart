// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/sello_windows.dart
//
// DPAPI: Windows cifra con una clave que sale de la contraseña del usuario.
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

final class _Bloque extends Struct {
  @Uint32()
  external int largo;
  external Pointer<Uint8> datos;
}

typedef _N = Int32 Function(Pointer<_Bloque>, Pointer<Void>, Pointer<Void>, Pointer<Void>,
    Pointer<Void>, Uint32, Pointer<_Bloque>);
typedef _D = int Function(Pointer<_Bloque>, Pointer<Void>, Pointer<Void>, Pointer<Void>,
    Pointer<Void>, int, Pointer<_Bloque>);

Future<Uint8List> selloWindows(bool cerrar, Uint8List datos) async => using((m) {
      final f = DynamicLibrary.open('crypt32.dll')
          .lookupFunction<_N, _D>(cerrar ? 'CryptProtectData' : 'CryptUnprotectData');
      final libera = DynamicLibrary.open('kernel32.dll')
          .lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('LocalFree');
      final entra = m<_Bloque>(), sale = m<_Bloque>();
      entra.ref
        ..largo = datos.length
        ..datos = m<Uint8>(datos.length);
      entra.ref.datos.asTypedList(datos.length).setAll(0, datos);
      // 1: sin ventanas.
      if (f(entra, nullptr, nullptr, nullptr, nullptr, 1, sale) == 0) {
        throw StateError('Windows no ha podido ${cerrar ? 'cifrar' : 'descifrar'} la clave');
      }
      final r = Uint8List.fromList(sale.ref.datos.asTypedList(sale.ref.largo));
      libera(sale.ref.datos.cast());
      return r;
    });
