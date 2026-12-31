// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// El lector de PDF nativo (packages/lili_pdf) con archivos de verdad.
//   LILI_PDF_LIB=…/liblili_pdf.so flutter test test/documentos/lector_pdf_test.dart

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/documentos/pdf_imagenes.dart';
import 'package:lili/services/documentos/pdf_maquetacion.dart';
import 'package:lili/services/documentos/procesador_documentos.dart';
import 'package:lili/services/pdf/pdf_rasterizer_factory.dart';
import 'package:lili/services/pdf/pdf_text_reader.dart';
import 'package:lili/services/pdf/pdf_text_reader_syncfusion.dart';
import 'package:lili_pdf/lili_pdf.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

const _dir = 'test/rag_eval';

Uint8List _de(String f) => File('$_dir/$f').readAsBytesSync();

Uint8List _nuevo(void Function(PdfDocument d) f) {
  final d = PdfDocument();
  f(d);
  final b = Uint8List.fromList(d.saveSync());
  d.dispose();
  return b;
}

/// El lector anterior, con su arreglo para los acentos.
List<PaginaPdf> _antes(Uint8List b) =>
    extraerConSyncfusion(sinOctalesAltos(b, ZLibCodec(level: 9).encode));

void main() {
  final falta =
      lectorPdfDisponible ? null : 'sin LILI_PDF_LIB (packages/lili_pdf)';

  test('si la librería se pide, tiene que cargar', () {
    final pedida = (Platform.environment['LILI_PDF_LIB'] ?? '').isNotEmpty;
    expect(lectorPdfDisponible, pedida ? isTrue : anything);
  });

  test('lee lo mismo que el lector anterior en los manuales', () async {
    for (final f in ['cafetera_brisa', 'ciclo_agua', 'huertos_villaclara']) {
      final b = _de('pdfs/$f.pdf');
      String texto(List<PaginaPdf> p) => [
            for (final q in p)
              for (final w in q.palabras) w.texto.trim()
          ].join().replaceAll(' ', '');
      final nuevo = await createPdfTextReader().leerPaginas(b);
      expect(texto(nuevo), texto(_antes(b)), reason: f);
      expect([
        for (final x in maquetar(nuevo)) x.tipo
      ], [
        for (final x in maquetar(_antes(b))) x.tipo
      ], reason: f);
    }
  }, skip: falta);

  test('posición, cuerpo y negrita', () async {
    final b = _nuevo((d) {
      final g = d.pages.add().graphics;
      g.drawString(
          'Título',
          PdfStandardFont(PdfFontFamily.helvetica, 20,
              style: PdfFontStyle.bold),
          bounds: const Rect.fromLTWH(100, 50, 300, 40));
      g.drawString('texto normal', PdfStandardFont(PdfFontFamily.helvetica, 10),
          bounds: const Rect.fromLTWH(100, 200, 300, 40));
    });
    final p = (await createPdfTextReader().leerPaginas(b)).single;
    expect(p.palabras.map((w) => w.texto), ['Título', 'texto', 'normal']);
    final [t, x, n] = p.palabras;
    expect((t.negrita, t.cuerpo.round(), x.negrita, x.cuerpo.round()),
        (true, 20, false, 10));
    expect(x.y - t.y, closeTo(150, 15));
    expect(n.x, greaterThan(x.fin));
    expect(t.x, closeTo(x.x, 2));
  }, skip: falta);

  test('una página escaneada no trae palabras', () async {
    final p = await createPdfTextReader()
        .leerPaginas(_de('archivos/acta_escaneada.pdf'));
    expect(p, isNotEmpty);
    expect(p.expand((q) => q.palabras), isEmpty);
  }, skip: falta);

  test('informa del avance y no para la interfaz', () async {
    final b = _nuevo((d) {
      final f = PdfStandardFont(PdfFontFamily.helvetica, 8);
      for (var i = 0; i < 40; i++) {
        d.pages.add().graphics.drawString('palabras de relleno ' * 200, f,
            bounds: const Rect.fromLTWH(0, 0, 500, 700));
      }
    });
    // Como la app: el aviso lleva consigo algo que no puede ir a otro isolate.
    final puerto = ReceivePort();
    addTearDown(puerto.close);
    final p = await leerPdf(b, onPagina: (h, t) {
      expect(puerto.isBroadcast, isFalse);
      expect(h <= t, isTrue);
    });
    expect(p, hasLength(40));
    expect(p.last.textos.length, greaterThan(300));
  }, skip: falta);

  test('con contraseña o dañado, un error claro y nada se cierra', () async {
    final b = _nuevo((d) {
      d.pages.add();
      d.security.userPassword = 'secreta';
    });
    await expectLater(
        leerPdf(b),
        throwsA(isA<PdfNoLeido>()
            .having((e) => e.motivo, 'motivo', ErrorPdf.conClave)));
    final r = await ProcesadorDocumentos.procesar(b, 'nomina.pdf');
    expect(r.errorMessage, contains('contraseña'));
    final roto = _de('pdfs/ciclo_agua.pdf');
    for (final malo in [
      Uint8List(0),
      Uint8List.fromList('esto no es un PDF'.codeUnits),
      Uint8List.sublistView(roto, 0, roto.length ~/ 3),
    ]) {
      try {
        await leerPdf(malo);
      } on PdfNoLeido catch (_) {}
    }
  }, skip: falta);

  test('dibuja una página', () async {
    final b = _de('archivos/informe_ventas.pdf');
    expect(await paginasDePdf(b), greaterThan(0));
    final png = await pintarPagina(b, 0);
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
    expect(ByteData.sublistView(png).getUint32(16), greaterThan(1000));
    await expectLater(pintarPagina(b, 999), throwsA(isA<PdfNoLeido>()));
    if (!Platform.isLinux) return; // en los demás la dibuja pdfx
    final r = createPdfRasterizer();
    expect(r.isSupported, isTrue);
    final doc = (await r.open(b))!;
    expect(doc.paginas, await paginasDePdf(b));
    expect((await doc.renderPagePng(1))!.sublist(1, 4), 'PNG'.codeUnits);
  }, skip: falta);
}
