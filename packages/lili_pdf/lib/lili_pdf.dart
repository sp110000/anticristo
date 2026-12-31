// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// API Dart del lector de PDF nativo. Sin Flutter. El trabajo va en un isolate:
// la interfaz no se para aunque el PDF sea grande.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _LeeC = Int32 Function(Pointer<Uint8>, Size, Pointer<Int32>,
    Pointer<Pointer<Uint8>>, Pointer<Size>);
typedef _LeeD = int Function(Pointer<Uint8>, int, Pointer<Int32>,
    Pointer<Pointer<Uint8>>, Pointer<Size>);
typedef _PintaC = Int32 Function(
    Pointer<Uint8>, Size, Int32, Float, Pointer<Pointer<Uint8>>, Pointer<Size>);
typedef _PintaD = int Function(
    Pointer<Uint8>, int, int, double, Pointer<Pointer<Uint8>>, Pointer<Size>);
typedef _Llamada = int Function(
    DynamicLibrary, Pointer<Uint8>, Pointer<Pointer<Uint8>>, Pointer<Size>);

enum ErrorPdf { ilegible, conClave, interno }

class PdfNoLeido implements Exception {
  final ErrorPdf motivo;
  const PdfNoLeido(this.motivo);
  @override
  String toString() => 'PdfNoLeido(${motivo.name})';
}

/// Palabras de una página. La i ocupa seis números de [datos]: x, y, ancho,
/// alto y cuerpo, en puntos, y 1 si va en negrita.
class PaginaLeida {
  final double ancho, alto;
  final List<String> textos;
  final Float32List datos;
  const PaginaLeida(this.ancho, this.alto, this.textos, this.datos);
}

/// Formato que entiende este fichero (`lili_pdf_version`).
const _version = 1;

DynamicLibrary _abrir() {
  final ruta = Platform.environment['LILI_PDF_LIB'];
  if (ruta != null && ruta.isNotEmpty) return DynamicLibrary.open(ruta);
  return DynamicLibrary.open(Platform.isWindows
      ? 'lili_pdf.dll'
      : Platform.isMacOS
          ? '@rpath/liblili_pdf.dylib'
          : 'liblili_pdf.so');
}

/// ¿Está el lector en este equipo? No lo está en iOS, ni si se compiló sin Rust.
final bool lectorPdfDisponible = () {
  if (Platform.isIOS) return false;
  try {
    return _abrir().lookupFunction<Int32 Function(), int Function()>(
            'lili_pdf_version')() ==
        _version;
  } catch (_) {
    return false;
  }
}();

/// Las palabras de todas las páginas. Lanza [PdfNoLeido].
Future<List<PaginaLeida>> leerPdf(Uint8List pdf,
    {void Function(int hechas, int total)? onPagina}) async {
  final avance = calloc<Int32>(2);
  Timer? reloj;
  if (onPagina != null) {
    var ultima = 0;
    reloj = Timer.periodic(const Duration(milliseconds: 150), (_) {
      final h = avance[0];
      if (h > ultima) onPagina(ultima = h, avance[1]);
    });
  }
  final dir = avance.address;
  try {
    return await _leerAparte(pdf, dir);
  } finally {
    reloj?.cancel();
    calloc.free(avance);
  }
}

/// En su propia función: el cierre que se manda al isolate arrastra lo que haya
/// alrededor, y con `onPagina` iría la app entera, que no se puede enviar.
Future<List<PaginaLeida>> _leerAparte(Uint8List pdf, int avance) =>
    Isolate.run(() => _paginas(_llama(
        pdf,
        (l, d, s, t) => l.lookupFunction<_LeeC, _LeeD>('lili_pdf_lee')(
            d, pdf.length, Pointer.fromAddress(avance), s, t))));

/// La página [pagina] (desde 0) en PNG. Con [escala] 1, 72 puntos por pulgada.
Future<Uint8List> pintarPagina(Uint8List pdf, int pagina,
        {double escala = 2}) =>
    Isolate.run(() => _llama(
        pdf,
        (l, d, s, t) => l.lookupFunction<_PintaC, _PintaD>('lili_pdf_pinta')(
            d, pdf.length, pagina, escala, s, t)));

/// Cuántas páginas tiene. Lanza [PdfNoLeido].
Future<int> paginasDePdf(Uint8List pdf) => Isolate.run(() {
      final d = _copia(pdf);
      try {
        final n = _abrir().lookupFunction<
            Int32 Function(Pointer<Uint8>, Size),
            int Function(
                Pointer<Uint8>, int)>('lili_pdf_paginas')(d, pdf.length);
        if (n < 0) throw _error(-n);
        return n;
      } finally {
        malloc.free(d);
      }
    });

PdfNoLeido _error(int c) => PdfNoLeido(switch (c) {
      1 => ErrorPdf.ilegible,
      2 => ErrorPdf.conClave,
      _ => ErrorPdf.interno,
    });

Pointer<Uint8> _copia(Uint8List b) {
  final p = malloc<Uint8>(b.isEmpty ? 1 : b.length);
  p.asTypedList(b.length).setAll(0, b);
  return p;
}

Uint8List _llama(Uint8List pdf, _Llamada f) {
  final l = _abrir();
  final datos = _copia(pdf);
  final salida = calloc<Pointer<Uint8>>();
  final tam = calloc<Size>();
  try {
    final r = f(l, datos, salida, tam);
    if (r != 0) throw _error(r);
    final b = Uint8List.fromList(salida.value.asTypedList(tam.value));
    l.lookupFunction<
        Void Function(Pointer<Uint8>, Size),
        void Function(
            Pointer<Uint8>, int)>('lili_pdf_suelta')(salida.value, tam.value);
    return b;
  } finally {
    malloc.free(datos);
    calloc.free(salida);
    calloc.free(tam);
  }
}

/// Formato en `rust/src/palabras.rs`.
List<PaginaLeida> _paginas(Uint8List b) {
  final d = ByteData.sublistView(b);
  int u(int i) => d.getUint32(i, Endian.little);
  double f(int i) => d.getFloat32(i, Endian.little);
  final out = <PaginaLeida>[];
  var i = 4;
  for (var p = u(0); p > 0; p--) {
    final n = u(i + 8), letras = u(i + 12);
    final texto = i + 16 + n * 24;
    out.add(PaginaLeida(
        f(i),
        f(i + 4),
        n == 0
            ? const []
            : utf8
                .decode(Uint8List.sublistView(b, texto, texto + letras))
                .split('\n'),
        Float32List.sublistView(b, i + 16, texto)));
    i = (texto + letras + 3) & ~3;
  }
  return out;
}
