// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Punto de entrada: qué formatos se leen y con qué lector. Dart puro: en nativo
// corre en un isolate para no congelar la interfaz.

import 'dart:typed_data';

import 'bloque.dart';
import 'lector_html.dart';
import 'lector_office.dart';
import 'lector_texto.dart';

export 'lector_office.dart' show DocumentoIlegible;

class Formatos {
  static const pdf = {'pdf'};
  static const imagen = {'png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif'};
  static const _office = {
    'docx', 'docm', 'dotx', 'xlsx', 'xlsm', 'xltx', 'pptx', 'pptm', 'ppsx', //
    'odt', 'ods', 'odp', 'ott', 'ots', 'otp', 'epub'
  };
  static const _texto = {
    'txt', 'md', 'markdown', 'html', 'htm', 'xhtml', 'mht', 'mhtml', 'csv', //
    'tsv', 'json', 'jsonl', 'ndjson', 'xml', 'yaml', 'yml', 'toml', 'ini',
    'log', 'rtf', 'eml', 'ipynb', 'srt', 'vtt', 'tex', 'rst', 'org', 'adoc'
  };
  static const documentos = {...pdf, ..._office, ..._texto};
  static const todos = {...documentos, ...imagen};

  /// De versiones antiguas de Office: binarios sin lector.
  static const antiguos = {'doc': 'docx', 'xls': 'xlsx', 'ppt': 'pptx'};

  static String extension(String nombre) {
    final i = nombre.lastIndexOf('.');
    return i < 0 ? '' : nombre.substring(i + 1).toLowerCase();
  }
}

/// Lee un documento que no sea PDF ni imagen (esos pasan por
/// `procesador_documentos.dart`). Lanza [DocumentoIlegible] con un motivo que
/// se puede enseñar.
Extraccion leerDocumento(String nombre, Uint8List b, {int prof = 0}) {
  final ext = Formatos.extension(nombre);
  final nuevo = Formatos.antiguos[ext];
  if (nuevo != null) {
    throw DocumentoIlegible('«$nombre» es del Office antiguo (.$ext). Ábrelo y '
        'guárdalo como .$nuevo o PDF.');
  }
  switch (ext) {
    case 'docx' || 'docm' || 'dotx':
      return leerDocx(b);
    case 'xlsx' || 'xlsm' || 'xltx':
      return leerXlsx(b);
    case 'pptx' || 'pptm' || 'ppsx':
      return leerPptx(b);
    case 'odt' || 'ods' || 'odp' || 'ott' || 'ots' || 'otp':
      return leerOdf(b);
    case 'epub':
      return leerEpub(b);
    case 'rtf':
      return leerRtf(b);
    case 'eml' || 'mht' || 'mhtml':
      return leerEml(b, adjunto: (n, a) {
        if (prof > 0) return null;
        try {
          return leerDocumento(n, a, prof: prof + 1);
        } on DocumentoIlegible {
          return null;
        }
      });
  }
  if (pareceBinario(b)) {
    throw DocumentoIlegible('No se puede leer el formato de «$nombre».');
  }
  final t = decodificar(b,
      juego: ext.contains('htm')
          ? RegExp('charset=["\']?([\\w-]+)', caseSensitive: false)
              .firstMatch(String.fromCharCodes(b.take(2048)))
              ?.group(1)
          : null);
  switch (ext) {
    case 'html' || 'htm' || 'xhtml':
      return leerHtml(t);
    case 'csv':
      return leerCsv(t);
    case 'tsv':
      return leerCsv(t, separador: '\t');
    case 'ipynb':
      try {
        return leerIpynb(t);
      } catch (_) {
        throw DocumentoIlegible('El cuaderno «$nombre» está dañado.');
      }
    case 'srt' || 'vtt':
      return leerSubtitulos(t);
    case 'md' || 'markdown':
      return leerMarkdown(t);
    case 'json' ||
          'jsonl' ||
          'ndjson' ||
          'xml' ||
          'yaml' ||
          'yml' ||
          'toml' ||
          'ini' ||
          'log' ||
          'tex':
      return Extraccion([
        for (final p in t.split(RegExp(r'\n\s*\n')))
          if (p.trim().isNotEmpty) Bloque(TipoBloque.codigo, p.trimRight())
      ]);
  }
  return leerTexto(t);
}

/// Lo que devuelve quien lee una imagen: Markdown si trae títulos o tablas.
List<Bloque> leerMarkdownSiHace(String t) =>
    (RegExp(r'^\s*(#{1,6}\s|\|)', multiLine: true).hasMatch(t)
            ? leerMarkdown(t)
            : leerTexto(t))
        .bloques;
