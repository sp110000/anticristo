// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/llavero_apple.dart
//
// El llavero de macOS e iOS, por Security.framework. No se copia a otros aparatos.
import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'custodia_sistema.dart';

typedef _P = Pointer<Void>;

class LlaveroApple implements Llavero {
  final String nombre;
  const LlaveroApple(this.nombre);

  static const _noEsta = -25300;

  @override
  String? lee() => using((m) {
        final a = _Apple(m);
        final sale = m<_P>()..value = nullptr;
        final r = a.busca(a.ficha(nombre, {'kSecReturnData': a.cierto, 'kSecMatchLimit': a.sec('kSecMatchLimitOne')}), sale);
        if (r == _noEsta) return null;
        if (r != 0) throw StateError('Llavero: $r');
        final d = sale.value;
        final s = utf8.decode(a.bytes(d).asTypedList(a.largo(d)));
        a.suelta(d);
        return s;
      });

  @override
  void guarda(String valor) => using((m) {
        final a = _Apple(m);
        final b = a.borra(a.ficha(nombre));
        if (b != 0 && b != _noEsta) throw StateError('Llavero: $b');
        final r = a.pone(
            a.ficha(nombre, {
              'kSecValueData': a.datos(utf8.encode(valor)),
              'kSecAttrAccessible': a.sec('kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly'),
            }),
            nullptr);
        if (r != 0) throw StateError('Llavero: $r');
      });
}

/// Lo justo de CoreFoundation y Security.
class _Apple {
  final Arena m;
  final _cf = DynamicLibrary.open('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation');
  final _s = DynamicLibrary.open('/System/Library/Frameworks/Security.framework/Security');
  _Apple(this.m);

  _P sec(String n) => _s.lookup<_P>(n).value;
  _P get cierto => _cf.lookup<_P>('kCFBooleanTrue').value;
  late final suelta = _cf.lookupFunction<Void Function(_P), void Function(_P)>('CFRelease');
  late final bytes = _cf.lookupFunction<Pointer<Uint8> Function(_P), Pointer<Uint8> Function(_P)>('CFDataGetBytePtr');
  late final largo = _cf.lookupFunction<Long Function(_P), int Function(_P)>('CFDataGetLength');
  late final busca = _s.lookupFunction<Int32 Function(_P, Pointer<_P>), int Function(_P, Pointer<_P>)>('SecItemCopyMatching');
  late final pone = _s.lookupFunction<Int32 Function(_P, Pointer<_P>), int Function(_P, Pointer<_P>)>('SecItemAdd');
  late final borra = _s.lookupFunction<Int32 Function(_P), int Function(_P)>('SecItemDelete');

  _P _mia(_P o) => m.using(o, suelta);

  _P texto(String s) => _mia(_cf.lookupFunction<_P Function(_P, Pointer<Utf8>, Uint32),
          _P Function(_P, Pointer<Utf8>, int)>('CFStringCreateWithCString')(
      nullptr, s.toNativeUtf8(allocator: m), 0x08000100));

  _P datos(List<int> b) {
    final n = m<Uint8>(b.length)..asTypedList(b.length).setAll(0, b);
    return _mia(_cf.lookupFunction<_P Function(_P, Pointer<Uint8>, Long), _P Function(_P, Pointer<Uint8>, int)>(
        'CFDataCreate')(nullptr, n, b.length));
  }

  _P ficha(String nombre, [Map<String, _P> mas = const {}]) {
    final d = _mia(_cf.lookupFunction<_P Function(_P, Long, _P, _P), _P Function(_P, int, _P, _P)>(
            'CFDictionaryCreateMutable')(nullptr, 0, _cf.lookup<Void>('kCFTypeDictionaryKeyCallBacks'),
        _cf.lookup<Void>('kCFTypeDictionaryValueCallBacks')));
    final pon = _cf.lookupFunction<Void Function(_P, _P, _P), void Function(_P, _P, _P)>('CFDictionarySetValue');
    pon(d, sec('kSecClass'), sec('kSecClassGenericPassword'));
    pon(d, sec('kSecAttrService'), texto('net.historiasclinicas.lili'));
    pon(d, sec('kSecAttrAccount'), texto(nombre));
    mas.forEach((k, v) => pon(d, sec(k), v));
    return d;
  }
}
