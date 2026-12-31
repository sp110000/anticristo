// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/llavero_linux.dart
//
// El llavero del escritorio (GNOME, KDE…), por libsecret. No hace falta que esté
// instalado: si falta, `CustodiaSistema` guarda la clave en un archivo.
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'custodia_sistema.dart';

typedef _P = Pointer<Void>;

class LlaveroLinux implements Llavero {
  final String nombre;
  const LlaveroLinux(this.nombre);

  @override
  String? lee() => _con((lib, m, esquema, atributos, error) {
        final f = lib.lookupFunction<Pointer<Utf8> Function(_P, _P, _P, Pointer<_P>),
            Pointer<Utf8> Function(_P, _P, _P, Pointer<_P>)>('secret_password_lookupv_sync');
        final r = f(esquema, atributos, nullptr, error);
        if (r == nullptr) return null;
        final s = r.toDartString();
        lib.lookupFunction<Void Function(Pointer<Utf8>), void Function(Pointer<Utf8>)>('secret_password_free')(r);
        return s;
      });

  @override
  void guarda(String valor) => _con((lib, m, esquema, atributos, error) {
        final f = lib.lookupFunction<
            Int32 Function(_P, _P, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, _P, Pointer<_P>),
            int Function(_P, _P, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, _P,
                Pointer<_P>)>('secret_password_storev_sync');
        f(esquema, atributos, 'default'.toNativeUtf8(allocator: m),
            'Conversaciones de $nombre'.toNativeUtf8(allocator: m), valor.toNativeUtf8(allocator: m), nullptr, error);
        return null;
      });

  String? _con(String? Function(DynamicLibrary, Arena, _P esquema, _P atributos, Pointer<_P> error) haz) =>
      using((m) {
        final glib = DynamicLibrary.open('libglib-2.0.so.0');
        final lib = DynamicLibrary.open('libsecret-1.so.0');
        final campo = 'aplicacion'.toNativeUtf8(allocator: m);
        // SecretSchema: nombre, banderas, 32 atributos (nombre, tipo) y reserva.
        final esquema = m<Uint8>(1024);
        esquema.asTypedList(1024).fillRange(0, 1024, 0);
        final e = esquema.cast<IntPtr>();
        e[0] = 'net.historiasclinicas.lili.clave'.toNativeUtf8(allocator: m).address;
        e[2] = campo.address;
        final tabla = glib.lookupFunction<_P Function(_P, _P), _P Function(_P, _P)>('g_hash_table_new')(
            glib.lookup<Void>('g_str_hash'), glib.lookup<Void>('g_str_equal'));
        glib.lookupFunction<Int32 Function(_P, _P, _P), int Function(_P, _P, _P)>('g_hash_table_insert')(
            tabla, campo.cast(), nombre.toNativeUtf8(allocator: m).cast());
        final error = m<_P>()..value = nullptr;
        try {
          final r = haz(lib, m, esquema.cast(), tabla, error);
          if (error.value != nullptr) {
            glib.lookupFunction<Void Function(_P), void Function(_P)>('g_error_free')(error.value);
            throw StateError('El llavero no responde');
          }
          return r;
        } finally {
          glib.lookupFunction<Void Function(_P), void Function(_P)>('g_hash_table_unref')(tabla);
        }
      });
}
