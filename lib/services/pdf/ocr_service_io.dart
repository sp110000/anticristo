// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf/ocr_service_io.dart
//
// Variante NATIVA del OCR: google_mlkit. Única pieza del OCR que arrastra
// `google_mlkit_text_recognition` y `dart:io` (ML Kit en Android necesita una
// **ruta de fichero**, no bytes crudos: se escribe un PNG temporal). La
// selecciona `ocr_service_factory.dart`.

import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:logging/logging.dart';

import 'ocr_service.dart';

OcrService createOcrService() => IoOcrService();

class IoOcrService implements OcrService {
  static final _log = Logger('OcrService');

  @override
  // ML Kit solo existe en Android e iOS.
  bool get isSupported => Platform.isAndroid || Platform.isIOS;

  @override
  Future<String> recognizePng(Uint8List pngBytes) async {
    final textRecognizer = TextRecognizer();
    Directory? tmpDir;
    try {
      // ML Kit en Android exige una ruta de fichero (la ruta de bytes crudos
      // `bgra8888` no es válida): se escribe un PNG temporal.
      tmpDir = await Directory.systemTemp.createTemp('vierordt_ocr');
      final imgFile = File('${tmpDir.path}/page.png');
      await imgFile.writeAsBytes(pngBytes);

      final inputImage = InputImage.fromFilePath(imgFile.path);
      final RecognizedText recognized =
          await textRecognizer.processImage(inputImage);
      return recognized.text;
    } catch (e, stackTrace) {
      _log.severe('Error durante el OCR de una página.', e, stackTrace);
      return '';
    } finally {
      textRecognizer.close();
      if (tmpDir != null && await tmpDir.exists()) {
        try {
          await tmpDir.delete(recursive: true);
        } catch (_) {/* ignorar */}
      }
    }
  }
}
