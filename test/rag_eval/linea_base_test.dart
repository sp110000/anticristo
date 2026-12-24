// Línea base (código anterior): qué sobrevive a la importación de PDF.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/pdf_processor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('extracción', () async {
    final gold = jsonDecode(File('test/rag_eval/gold_archivos.json').readAsStringSync()) as Map;
    for (final e in gold.entries) {
      if (!(e.key as String).endsWith('.pdf')) continue;
      final r = await PDFProcessor.processBytes(
          File('test/rag_eval/archivos/${e.key}').readAsBytesSync(), e.key);
      final t = r.chunks.map((c) => c.content).join('\n').replaceAll(RegExp(r'\s'), '');
      final datos = (e.value['datos'] as List);
      final ok = datos.where((d) => t.contains((d['texto'] as String).replaceAll(RegExp(r'\s'), ''))).length;
      print('${e.key}: $ok/${datos.length} ${r.errorMessage ?? ''}');
    }
  });
}
