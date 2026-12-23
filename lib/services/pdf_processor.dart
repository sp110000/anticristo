// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf_processor.dart
//
// ORQUESTADOR de la conversión PDF → fragmentos (chunks) para RAG. No toca
// `dart:io` ni los plugins nativos directamente: delega cada responsabilidad en
// un componente de responsabilidad única (`services/pdf/`), seleccionado por
// plataforma:
//   - lectura de texto embebido → `PdfTextReader` (syncfusion, agnóstico)
//   - rasterización de páginas   → `PdfRasterizer` (pdfx, solo-nativo)
//   - OCR de páginas escaneadas  → `OcrService`   (google_mlkit, solo-nativo)
// La limpieza de texto y el *chunking* recursivo son lógica pura y viven aquí.

import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../models/knowledge_chunk.dart';
import '../models/processing_result.dart';
// El tipo `OcrService` no se nombra aquí (se usa vía `createOcrService()`, que
// ya lo reexporta a través de su factory), así que no se importa.
import 'pdf/ocr_service_factory.dart';
import 'pdf/pdf_rasterizer.dart';
import 'pdf/pdf_rasterizer_factory.dart';
import 'pdf/pdf_text_reader.dart';
import 'text_chunker.dart';

/// Procesador de PDFs para RAG.
///
/// Extracción por capas + división recursiva, para que cada fragmento
/// conserve la coherencia semántica del documento original.
class PDFProcessor {
  static final _log = Logger('PDFProcessor');

  // Ajustes pensados para texto denso (documentación técnica, manuales…).
  static const int _defaultChunkSize = 1024;
  static const int _defaultOverlap = 200;

  /// Umbral de caracteres por debajo del cual una página se considera escaneada
  /// y se intenta OCR (si está disponible).
  static const int _ocrThreshold = 20;

  /// Procesa un PDF (bytes) y lo convierte en fragmentos para búsqueda vectorial.
  static Future<ProcessingResult> processBytes(Uint8List bytes, String fileName,
      {void Function(String status)? onStatus}) async {
    _log.info('Iniciando procesamiento del archivo: $fileName');
    final List<KnowledgeChunk> chunks = [];

    final reader = createPdfTextReader();
    final ocr = createOcrService();
    final rasterizer = createPdfRasterizer();
    RasterizedPdf? raster;

    String currentSection = 'unknown';
    int globalChunkIndex = 0;

    try {
      // 1. Lectura del texto embebido de cada página (agnóstico de plataforma).
      final pageTexts = await reader.extractPerPage(
        bytes,
        onPagina: (hechas, total) =>
            onStatus?.call('Leyendo página $hechas de $total…'),
      );

      // 2. Solo abrimos el rasterizador si hay OCR y rasterización disponibles
      //    (páginas escaneadas): ML Kit en nativo, tesseract.js en web.
      final canOcr = ocr.isSupported && rasterizer.isSupported;
      if (canOcr) raster = await rasterizer.open(bytes);

      for (int i = 0; i < pageTexts.length; i++) {
        // Cede el hilo entre páginas: el troceado de un PDF grande no debe
        // congelar la interfaz (en web no hay otro hilo para la app).
        if (i % 5 == 4) await Future<void>.delayed(Duration.zero);
        String pageText = pageTexts[i];

        // Heurística: si la extracción normal devuelve muy poco, la página
        // probablemente esté escaneada → OCR (rasterizar + reconocer).
        if (pageText.trim().length < _ocrThreshold && raster != null) {
          _log.info('Página ${i + 1} parece escaneada. Aplicando OCR...');
          onStatus?.call('Reconociendo texto escaneado (página ${i + 1} de '
              '${pageTexts.length})…');
          final png = await raster.renderPagePng(i);
          if (png != null) {
            final ocrText = await ocr.recognizePng(png);
            if (ocrText.isNotEmpty) {
              pageText = ocrText;
              _log.fine(
                  'OCR extrajo ${ocrText.length} caracteres de la página ${i + 1}.');
            }
          }
        }

        if (pageText.trim().isEmpty) continue;

        // Primero intentamos formatear tablas; luego limpiamos y detectamos
        // la estructura del resto del texto.
        final String processedText = _processTablesAsMarkdown(pageText);
        final (String cleanedText, String? detectedSection) =
            _cleanAndDetectStructure(processedText);
        if (detectedSection != null) currentSection = detectedSection;

        final List<String> splitTexts = _createChunks(
          cleanedText,
          chunkSize: _defaultChunkSize,
          overlap: _defaultOverlap,
        );

        for (final text in splitTexts) {
          chunks.add(KnowledgeChunk(
            id: const Uuid().v4(),
            documentId: '', // Se asigna al guardar en DB
            documentName: fileName,
            content: text,
            chunkIndex: globalChunkIndex++,
            metadata: {'section': currentSection, 'pagina': i + 1},
            // `categoria` se deja sin asignar: la taxonomía anterior era clínica
            // (diagnóstico / tratamiento / protocolo) y se usaba para filtrar la
            // recuperación, descartando fragmentos relevantes cuya categoría no
            // coincidía con la intención adivinada. La columna es `nullable`, así
            // que no hace falta migración y queda libre para una categorización
            // genérica futura.
            embedding: [], // Se genera en el RagService
          ));
        }
      }

      _log.info('Procesamiento de "$fileName" completado. Se generaron '
          '${chunks.length} fragmentos.');

      if (chunks.isEmpty) {
        return ProcessingResult(
            chunks: [],
            errorMessage:
                'No se pudo extraer contenido textual del PDF. Puede que sea un documento escaneado de baja calidad o esté vacío.');
      }

      return ProcessingResult(chunks: chunks);
    } catch (e, stackTrace) {
      _log.severe('Error al procesar el PDF "$fileName"', e, stackTrace);
      return ProcessingResult(
          chunks: [],
          errorMessage:
              'Error al procesar el PDF. El archivo podría estar dañado, protegido con contraseña o en un formato no compatible.');
    } finally {
      await raster?.close();
    }
  }

  /// Intenta detectar y formatear tablas como Markdown.
  /// Esta es una implementación heurística y puede necesitar ajustes.
  static String _processTablesAsMarkdown(String text) {
    // Heurística simple: si una línea tiene múltiples secuencias de espacios largos,
    // podría ser una fila de una tabla.
    final lines = text.split('\n');
    final processedLines = lines.map((line) {
      if (line.contains(RegExp(r'\s{5,}'))) {
        // Reemplaza secuencias de espacios con separadores de celda de Markdown.
        final tableRow = line.trim().replaceAll(RegExp(r'\s{2,}'), ' | ');
        return '| $tableRow |';
      }
      return line;
    }).toList();
    return processedLines.join('\n');
  }

  /// Detecta secciones estructurales y limpia el texto.
  /// Devuelve una tupla: (texto_limpio, nombre_de_seccion_detectada | null).
  static (String, String?) _cleanAndDetectStructure(String text) {
    String? detectedSection;

    // Expresiones regulares para detectar encabezados de sección comunes
    final sectionHeaders = {
      'abstract':
          RegExp(r'^\s*Abstract\b', caseSensitive: false, multiLine: true),
      'introduction':
          RegExp(r'^\s*Introduction\b', caseSensitive: false, multiLine: true),
      'methods': RegExp(r'^\s*Methods\b|Materials and Methods\b',
          caseSensitive: false, multiLine: true),
      'results':
          RegExp(r'^\s*Results\b', caseSensitive: false, multiLine: true),
      'discussion':
          RegExp(r'^\s*Discussion\b', caseSensitive: false, multiLine: true),
      'conclusion':
          RegExp(r'^\s*Conclusion\b', caseSensitive: false, multiLine: true),
      'references': RegExp(r'^\s*References\b|Bibliography\b',
          caseSensitive: false, multiLine: true),
    };

    for (var entry in sectionHeaders.entries) {
      if (entry.value.hasMatch(text)) {
        detectedSection = entry.key;
        _log.fine('Sección detectada: $detectedSection');
        break;
      }
    }

    final cleanedText = text
        // 1. Unir palabras cortadas por guion al final de la línea.
        .replaceAll(RegExp(r'-\s*\n'), '')
        // 2. Reemplazar múltiples saltos de línea con uno doble (marcador de párrafo).
        .replaceAll(RegExp(r'\n\s*\n'), '\n\n')
        // 3. Reemplazar saltos de línea simples con un espacio (une líneas dentro de un párrafo).
        .replaceAll(RegExp(r'(?<!\n)\n(?!\n)'), ' ')
        // 4. Eliminar encabezados y pies de página (más agresivo).
        .replaceAll(
            RegExp(r'Página\s+\d+\s+de\s+\d+', caseSensitive: false), '')
        .replaceAll(RegExp(r'Capítulo\s+\d+', caseSensitive: false), '')
        // Eliminar los propios encabezados de sección para no duplicar información.
        .replaceAll(
            RegExp(
                r'^\s*(Abstract|Introduction|Methods|Results|Discussion|Conclusion|References)\b',
                caseSensitive: false,
                multiLine: true),
            '')
        // 5. Eliminar URLs.
        .replaceAll(RegExp(r'https?://\S+'), '')
        // 6. Eliminar caracteres de control y errores de encoding, preservando acentos y ñ.
        .replaceAll(RegExp(r'[^\w\s\.,\-\(\)áéíóúÁÉÍÓÚñÑ]'), ' ')
        // 7. Comprimir múltiples espacios en uno solo.
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return (cleanedText, detectedSection);
  }

  // --- Chunking recursivo: lógica pura en `text_chunker.dart` ---

  static List<String> _createChunks(String text,
          {required int chunkSize, required int overlap}) =>
      createTextChunks(text, chunkSize: chunkSize, overlap: overlap);
}
