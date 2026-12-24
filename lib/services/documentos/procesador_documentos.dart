// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// De un archivo cualquiera a sus fragmentos: elige el lector, reconoce el texto
// de las imágenes y trocea respetando la estructura. Sustituye a
// `pdf_processor.dart`.

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../models/knowledge_chunk.dart';
import '../../models/processing_result.dart';
import '../pdf/ocr_service_factory.dart';
import '../pdf/pdf_rasterizer.dart';
import '../pdf/pdf_rasterizer_factory.dart';
import '../pdf/pdf_text_reader.dart';
import 'bloque.dart';
import 'formatos.dart';
import 'limpieza.dart';
import 'pdf_imagenes.dart';
import 'pdf_maquetacion.dart';
import 'troceador.dart';

/// Lee lo que hay en una imagen (PNG o JPEG): su texto, sus tablas o qué se ve.
abstract class LectorImagenes {
  bool get disponible;

  /// [pagina]: es una página entera escaneada, no una figura.
  Future<String> leer(Uint8List imagen, {bool pagina = false});
}

/// OCR del sistema: ML Kit (Android/iOS) o tesseract.js (web).
class LectorOcr implements LectorImagenes {
  final _ocr = createOcrService();
  @override
  bool get disponible => _ocr.isSupported;
  @override
  Future<String> leer(Uint8List imagen, {bool pagina = false}) =>
      _ocr.recognizePng(imagen);
}

class ProcesadorDocumentos {
  static final _log = Logger('ProcesadorDocumentos');

  /// Quién lee las imágenes. La app pone aquí el modelo de visión si está
  /// instalado; si no, el OCR del sistema.
  static LectorImagenes Function() lectorImagenes = LectorOcr.new;

  /// Menos letras que esto en una página: está escaneada.
  static const _minLetras = 20;

  static Future<ProcessingResult> procesar(Uint8List bytes, String nombre,
      {void Function(String estado)? onEstado}) async {
    try {
      final e = await extraer(bytes, nombre, onEstado: onEstado);
      final chunks = fragmentosDe(e, nombre);
      _log.info('"$nombre": ${e.bloques.length} bloques, '
          '${chunks.length} fragmentos');
      if (chunks.isEmpty) {
        return ProcessingResult(
            chunks: [],
            errorMessage: e.avisos.isNotEmpty
                ? e.avisos.join(' ')
                : 'No se ha encontrado texto en «$nombre».');
      }
      return ProcessingResult(chunks: chunks, avisos: e.avisos);
    } on DocumentoIlegible catch (e) {
      return ProcessingResult(chunks: [], errorMessage: e.mensaje);
    } catch (e, st) {
      _log.severe('Error al leer "$nombre"', e, st);
      return ProcessingResult(
          chunks: [],
          errorMessage: 'No se ha podido leer «$nombre». Puede estar dañado o '
              'protegido con contraseña.');
    }
  }

  static List<KnowledgeChunk> fragmentosDe(Extraccion e, String nombre) {
    var i = 0;
    return [
      for (final f in trocear(e.bloques))
        KnowledgeChunk(
          id: const Uuid().v4(),
          documentId: '', // se asigna al guardar
          documentName: nombre,
          content: f.texto,
          chunkIndex: i++,
          metadata: {
            if (f.pagina != null) 'pagina': f.pagina,
            if (f.paginaFin != null && f.paginaFin != f.pagina)
              'paginaFin': f.paginaFin,
            if (f.lugar != null) 'lugar': f.lugar,
            if (f.ruta.isNotEmpty) 'ruta_titulos': f.ruta,
            if (f.solape > 0) 'solape': f.solape,
          },
          embedding: const [], // lo genera el RagService
        )
    ];
  }

  /// Todo el contenido del archivo, ya con el texto de sus imágenes.
  static Future<Extraccion> extraer(Uint8List bytes, String nombre,
      {void Function(String estado)? onEstado}) async {
    final ext = Formatos.extension(nombre);
    final lector = lectorImagenes();
    if (Formatos.imagen.contains(ext)) {
      if (!lector.disponible) throw DocumentoIlegible(_sinLector);
      onEstado?.call('Leyendo la imagen…');
      return Extraccion(_bloquesDeImagen(await lector.leer(bytes)));
    }
    if (Formatos.pdf.contains(ext)) {
      return _pdf(bytes, lector, onEstado);
    }
    onEstado?.call('Leyendo «$nombre»…');
    // `compute` usa un isolate en nativo; en web corre aquí mismo.
    final e = await compute(_leer, (nombre, bytes));
    return _conImagenes(e, lector, onEstado);
  }

  static const _sinLector =
      'Para leer imágenes y páginas escaneadas en este equipo, instala '
      '«Leer imágenes» en Gestión de modelos.';

  static Extraccion _leer((String, Uint8List) a) => leerDocumento(a.$1, a.$2);

  static List<Bloque> _bloquesDeImagen(String t, {int? pagina, String? lugar}) {
    // El modelo de visión devuelve Markdown (tablas incluidas); el OCR, líneas.
    return leerMarkdownSiHace(t)
        .map((b) => b.en(pagina: pagina, lugar: lugar))
        .toList();
  }

  static Future<Extraccion> _conImagenes(Extraccion e, LectorImagenes lector,
      void Function(String)? onEstado) async {
    if (e.imagenes.isEmpty) return e;
    if (!lector.disponible) {
      final escaneos = e.imagenes.where((i) => i.escaneo).length;
      return Extraccion(e.bloques, avisos: [
        ...e.avisos,
        if (e.bloques.isEmpty)
          _sinLector
        else
          '${escaneos > 0 ? '$escaneos página(s) escaneada(s)' : '${e.imagenes.length} imagen(es)'} '
              'sin leer. $_sinLector'
      ]);
    }
    final out = List.of(e.bloques);
    var mas = 0;
    final porSitio = [...e.imagenes]
      ..sort((a, b) => a.antesDe.compareTo(b.antesDe));
    for (var i = 0; i < porSitio.length; i++) {
      final im = porSitio[i];
      onEstado?.call(im.escaneo
          ? 'Reconociendo página escaneada ${i + 1} de ${porSitio.length}…'
          : 'Leyendo imagen ${i + 1} de ${porSitio.length}…');
      String t;
      try {
        t = await lector.leer(im.bytes, pagina: im.escaneo);
      } catch (err) {
        _log.warning('No se pudo leer una imagen: $err');
        continue;
      }
      // Un logo o una foto sin texto no aportan nada.
      if (limpiarTexto(t).length < 4) continue;
      final b = _bloquesDeImagen(im.escaneo ? t : '[Imagen] $t',
          pagina: im.pagina, lugar: im.lugar);
      out.insertAll((im.antesDe + mas).clamp(0, out.length), b);
      mas += b.length;
    }
    return Extraccion(out, avisos: e.avisos);
  }

  static Future<Extraccion> _pdf(Uint8List bytes, LectorImagenes lector,
      void Function(String)? onEstado) async {
    final paginas = await createPdfTextReader().leerPaginas(bytes,
        onPagina: (h, t) => onEstado?.call('Leyendo página $h de $t…'));
    final bloques = maquetar(paginas);
    final letras = [
      for (final p in paginas)
        p.palabras.fold<int>(0, (n, w) => n + w.texto.trim().length)
    ];
    final escaneadas = {
      for (var i = 0; i < letras.length; i++)
        if (letras[i] < _minLetras) i + 1
    };
    final ims = <ImagenDocumento>[];
    int sitio(int pag) {
      final i = bloques.indexWhere((b) => (b.pagina ?? 0) > pag);
      return i < 0 ? bloques.length : i;
    }

    onEstado?.call('Buscando imágenes…');
    final todas = await compute(imagenesDePdf, bytes);
    final conImagen = <int>{};
    // La misma imagen en muchas páginas es un membrete.
    final veces = <String, int>{};
    String clave(ImagenPdf i) => '${i.ancho}x${i.alto}:${i.bytes.length}';
    for (final i in todas) {
      veces[clave(i)] = (veces[clave(i)] ?? 0) + 1;
    }
    for (final i in todas) {
      final esc = escaneadas.contains(i.pagina);
      if (veces[clave(i)]! > 2) continue;
      if (esc && (i.ancho < 500 || i.alto < 300)) continue;
      conImagen.add(i.pagina);
      ims.add(ImagenDocumento(i.bytes,
          antesDe: sitio(i.pagina), pagina: i.pagina, escaneo: esc));
    }
    // Escaneadas sin imagen legible (CCITT, JBIG2, dibujo vectorial).
    final faltan = escaneadas.difference(conImagen).toList()..sort();
    final raster = createPdfRasterizer();
    if (faltan.isNotEmpty && lector.disponible && raster.isSupported) {
      RasterizedPdf? r;
      try {
        r = await raster.open(bytes);
        for (final p in faltan) {
          final png = await r?.renderPagePng(p - 1);
          if (png == null) continue;
          ims.add(ImagenDocumento(png,
              antesDe: sitio(p), pagina: p, escaneo: true));
        }
      } catch (e) {
        _log.warning('No se pudo rasterizar: $e');
      } finally {
        await r?.close();
      }
    }

    return _conImagenes(Extraccion(bloques, imagenes: ims), lector, onEstado);
  }
}
