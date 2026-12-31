// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Crear y retocar imágenes (`src/imagen.h`). La librería es opcional: donde no se
// ha compilado, [MotorImagen.disponible] es `false` y no hay nada que enseñar.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'src/bindings.dart';
import 'vierordt_llm.dart';

/// Píxeles RGB de 8 bits, sin transparencia.
class ImagenRgb {
  final Uint8List datos;
  final int ancho, alto;
  ImagenRgb(this.datos, this.ancho, this.alto) {
    if (ancho < 1 || alto < 1 || datos.length != ancho * alto * 3) {
      throw ArgumentError('Los píxeles no cuadran con $ancho×$alto.');
    }
  }
}

final class _Params extends Struct {
  @Int32()
  external int ancho;
  @Int32()
  external int alto;
  @Int32()
  external int pasos;
  @Int64()
  external int semilla;
  external Pointer<Uint8> referencia;
  @Int32()
  external int refAncho;
  @Int32()
  external int refAlto;
}

class _Nativo {
  static const abi = 1;
  final Pointer<Void> Function(
      Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int, Pointer<Utf8>, int) carga;
  final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<_Params>, Pointer<Pointer<Uint8>>,
      Pointer<Int32>, Pointer<Int32>, Pointer<Utf8>, int) genera;
  final void Function(Pointer<Void>, Pointer<Int32>, Pointer<Int32>) avance;
  final void Function(Pointer<Void>) para, libera;
  final void Function(Pointer<Uint8>) liberaRgb;

  _Nativo._(DynamicLibrary l)
      : carga = l.lookupFunction<
            Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Int32, Pointer<Utf8>, Int32),
            Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int, Pointer<Utf8>,
                int)>('vimg_load'),
        genera = l.lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>, Pointer<_Params>, Pointer<Pointer<Uint8>>,
                Pointer<Int32>, Pointer<Int32>, Pointer<Utf8>, Int32),
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<_Params>, Pointer<Pointer<Uint8>>,
                Pointer<Int32>, Pointer<Int32>, Pointer<Utf8>, int)>('vimg_generate'),
        avance = l.lookupFunction<Void Function(Pointer<Void>, Pointer<Int32>, Pointer<Int32>),
            void Function(Pointer<Void>, Pointer<Int32>, Pointer<Int32>)>('vimg_progress'),
        para = l.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('vimg_stop'),
        libera = l.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('vimg_free'),
        liberaRgb = l.lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>(
            'vimg_free_rgb');

  static _Nativo abrir() {
    final junto = Platform.environment['VIERORDT_LLM_LIB'];
    final nombre = Platform.isWindows ? 'vierordt_imagen.dll' : 'libvierordt_imagen.so';
    final l = DynamicLibrary.open(
        junto == null || junto.isEmpty ? nombre : '${File(junto).parent.path}/$nombre');
    final v = l.lookupFunction<Int32 Function(), int Function()>('vimg_abi_version')();
    if (v != abi) throw StateError('vierordt_imagen: ABI $v, se esperaba $abi');
    return _Nativo._(l);
  }
}

/// Un modelo de imágenes en su propio isolate. Se carga por partes mientras
/// trabaja: entre una imagen y otra apenas ocupa memoria.
class MotorImagen {
  MotorImagen._(this._isolate, this._ordenes, this._modelo);
  final Isolate _isolate;
  final SendPort _ordenes;
  final Pointer<Void> _modelo;
  Future<void> _cola = Future.value();
  bool _cerrado = false;

  static bool? _hay;

  /// Esta instalación trae el motor.
  static bool get disponible => _hay ??= () {
        if (!Platform.isLinux && !Platform.isWindows) return false;
        try {
          _Nativo.abrir();
          return true;
        } catch (_) {
          return false;
        }
      }();

  static Future<MotorImagen> cargar(
      {required String difusion, required String texto, required String vae, int hilos = 0}) async {
    VllmBindings.open().gpuInfo(); // prepara ggml, con el permiso de GPU de la persona
    final puerto = ReceivePort();
    final i = await Isolate.spawn(_trabajo, (puerto.sendPort, difusion, texto, vae, hilos),
        debugName: 'vierordt_imagen');
    final r = await puerto.first;
    if (r is! (SendPort, int)) {
      i.kill();
      throw LlamaException('$r');
    }
    return MotorImagen._(i, r.$1, Pointer.fromAddress(r.$2));
  }

  /// La imagen, o `null` si se ha parado. Con [referencia] la retoca según
  /// [encargo]. [avance]: pasos hechos y totales; totales 0 mientras carga.
  Future<ImagenRgb?> crear(String encargo,
      {int ancho = 512, int alto = 512, int pasos = 4, int semilla = 0,
      ImagenRgb? referencia, void Function(int hechos, int total)? avance}) {
    if (_cerrado) throw StateError('Motor de imágenes cerrado.');
    final r = _cola.then((_) async {
      final n = _Nativo.abrir();
      final a = calloc<Int32>(2);
      final reloj = avance == null
          ? null
          : Timer.periodic(const Duration(milliseconds: 400), (_) {
              n.avance(_modelo, a, a + 1);
              avance(a[0], a[1]);
            });
      final puerto = ReceivePort();
      try {
        _ordenes.send((puerto.sendPort, encargo, ancho, alto, pasos, semilla,
            referencia == null ? null : (referencia.datos, referencia.ancho, referencia.alto)));
        return switch (await puerto.first) {
          (final TransferableTypedData d, final int w, final int h) =>
            ImagenRgb(d.materialize().asUint8List(), w, h),
          null => null,
          final e => throw LlamaException('$e'),
        };
      } finally {
        puerto.close();
        reloj?.cancel();
        calloc.free(a);
      }
    });
    _cola = r.then((_) {}, onError: (_) {});
    return r;
  }

  /// Para la imagen en curso.
  void parar() {
    if (!_cerrado) _Nativo.abrir().para(_modelo);
  }

  Future<void> cerrar() async {
    if (_cerrado) return;
    parar();
    _cerrado = true;
    await _cola;
    final fin = ReceivePort();
    _ordenes.send(fin.sendPort);
    await fin.first;
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }
}

/// El mensaje se corta a lo que cabe, y puede quedar una letra a medias.
String _texto(Pointer<Utf8> p) =>
    utf8.decode(p.cast<Uint8>().asTypedList(p.length), allowMalformed: true);

void _trabajo((SendPort, String, String, String, int) e) {
  final (listo, difusion, texto, vae, hilos) = e;
  const largo = 1024;
  final n = _Nativo.abrir();
  final modelo = using((z) {
    final err = z<Uint8>(largo).cast<Utf8>();
    final m = n.carga(difusion.toNativeUtf8(allocator: z), texto.toNativeUtf8(allocator: z),
        vae.toNativeUtf8(allocator: z), hilos, err, largo);
    if (m == nullptr) listo.send(_texto(err));
    return m;
  });
  if (modelo == nullptr) return;
  final ordenes = ReceivePort();
  ordenes.listen((o) {
    if (o is SendPort) {
      n.libera(modelo);
      ordenes.close();
      return o.send(null);
    }
    final (SendPort a, String encargo, int ancho, int alto, int pasos, int semilla, (Uint8List, int, int)? ref) =
        o as (SendPort, String, int, int, int, int, (Uint8List, int, int)?);
    a.send(using((z) {
      final p = z<_Params>(), rgb = z<Pointer<Uint8>>(), tam = z<Int32>(2);
      final err = z<Uint8>(largo).cast<Utf8>();
      p.ref
        ..ancho = ancho
        ..alto = alto
        ..pasos = pasos
        ..semilla = semilla;
      if (ref case (final d, final w, final h)) {
        p.ref.referencia = z<Uint8>(d.length)..asTypedList(d.length).setAll(0, d);
        p.ref.refAncho = w;
        p.ref.refAlto = h;
      }
      final r = n.genera(modelo, encargo.toNativeUtf8(allocator: z), p, rgb, tam, tam + 1, err, largo);
      if (r == 1) return null;
      if (r != 0) return _texto(err);
      try {
        return (
          TransferableTypedData.fromList([rgb.value.asTypedList(tam[0] * tam[1] * 3)]),
          tam[0],
          tam[1]
        );
      } finally {
        n.liberaRgb(rgb.value);
      }
    }));
  });
  listo.send((ordenes.sendPort, modelo.address));
}
