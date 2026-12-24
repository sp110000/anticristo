// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Qué sobrevive al importar archivos REALES (test/rag_eval/archivos/): cada
// dato de gold_archivos.json debe estar en los fragmentos. Los datos que solo
// existen dentro de una imagen (`ocr`) necesitan un lector de imágenes y se
// miden aparte (test/rag_eval/). MOSTRAR=1 imprime los fragmentos.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/documentos/pdf_imagenes.dart';
import 'package:vierordt/services/documentos/procesador_documentos.dart';

String _junto(String s) => s.replaceAll(RegExp(r'\s'), '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const dir = 'test/rag_eval/archivos';
  final gold =
      jsonDecode(File('test/rag_eval/gold_archivos.json').readAsStringSync())
          as Map;

  for (final e in gold.entries) {
    final datos = [
      for (final d in e.value['datos'] as List)
        if (d['ocr'] == false) d['texto'] as String
    ];
    if (datos.isEmpty) continue;
    test('${e.key} conserva sus datos', () async {
      final r = await ProcesadorDocumentos.procesar(
          File('$dir/${e.key}').readAsBytesSync(), e.key as String);
      if (Platform.environment['MOSTRAR'] != null) {
        for (final c in r.chunks) {
          // ignore: avoid_print
          print('--- ${c.metadata}\n${c.content}');
        }
      }
      final t = _junto(r.chunks.map((c) => c.content).join('\n'));
      expect(datos.where((d) => !t.contains(_junto(d))), isEmpty);
      expect(t, isNot(contains('NO_DEBE_SALIR')));
      expect(t, isNot(contains('Documentointerno')), reason: 'pie repetido');
      for (final c in r.chunks) {
        expect(c.content.length, lessThanOrEqualTo(1200));
      }
    });
  }

  test('las imágenes de un PDF salen sin rasterizador', () {
    List<ImagenPdf> de(String f) =>
        imagenesDePdf(File('$dir/$f').readAsBytesSync());
    final acta = de('acta_escaneada.pdf').single;
    expect((acta.pagina, acta.ancho, acta.alto), (1, 1240, 1754));
    expect(acta.bytes.take(2), [0xFF, 0xD8]);
    expect(de('museo_con_figura.pdf').single.ancho, 900);
    expect(de('informe_ventas.pdf'), isEmpty);
  });

  test('sin lector de imágenes, un escaneado explica qué falta', () async {
    final r = await ProcesadorDocumentos.procesar(
        File('$dir/acta_escaneada.pdf').readAsBytesSync(), 'acta.pdf');
    expect(r.errorMessage, contains('Leer imágenes'));
  });
}
