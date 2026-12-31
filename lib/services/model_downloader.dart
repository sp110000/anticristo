// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/model_downloader.dart
//
// Descargador de ficheros grandes (modelos GGUF) con:
//   - Reanudación mediante HTTP Range (continúa desde un .part existente).
//   - Verificación de integridad por checksum SHA-256 (opcional).
//   - Progreso y cancelación cooperativa.
//   - Escritura atómica (fichero temporal .part -> destino final).
//
// No depende de fllama ni de Drift: su única responsabilidad es descargar
// un fichero de forma robusta (SRP).

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:lili_llm/huella.dart';
import 'package:logging/logging.dart';

// Los tipos de resultado/error de descarga viven en el almacén web-safe
// (`storage/model_store.dart`) para que el lado sin `dart:io` pueda usarlos;
// aquí se reexportan por compatibilidad con los consumidores de este archivo.
import 'partes_gguf.dart';
import 'storage/model_store.dart';
export 'storage/model_store.dart'
    show DownloadStatus, DownloadErrorKind, DownloadException;

/// Descargador reanudable y verificable de ficheros grandes.
class ModelDownloader {
  ModelDownloader({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final _log = Logger('ModelDownloader');

  /// Descarga [url] hacia [target] de forma atómica.
  ///
  /// - Reanuda desde `${target.path}.part` si existe (HTTP Range).
  /// - Verifica [expectedSha256] si se proporciona (hex, sin distinción de mayúsculas).
  /// - Invoca [onProgress] con (fracción 0..1, bytes recibidos, bytes totales|null).
  /// - Se cancela cooperativamente cuando [isCancelled] devuelve true; en ese
  ///   caso conserva el fichero `.part` para poder reanudar más tarde.
  ///
  /// Lanza [DownloadException] ante fallos de red, checksum o E/S.
  Future<DownloadStatus> download({
    required String url,
    required File target,
    String? expectedSha256,
    void Function(double progress, int received, int? total)? onProgress,
    required bool Function() isCancelled,
  }) async {
    if (url.trim().isEmpty) {
      throw DownloadException(
        DownloadErrorKind.notConfigured,
        'URL de descarga no configurada.',
      );
    }

    final partFile = File('${target.path}.part');
    var existing = 0;
    if (await partFile.exists()) {
      existing = await partFile.length();
    }

    final request = http.Request('GET', Uri.parse(url))..followRedirects = true;
    if (existing > 0) {
      request.headers['Range'] = 'bytes=$existing-';
    }

    http.StreamedResponse response;
    try {
      response = await _client.send(request);
    } catch (e) {
      throw DownloadException(DownloadErrorKind.network, 'Fallo de red: $e');
    }

    IOSink sink;
    int received;
    int? total;

    if (response.statusCode == 206) {
      // Contenido parcial: el servidor acepta reanudar.
      sink = partFile.openWrite(mode: FileMode.writeOnlyAppend);
      received = existing;
      total = _totalFromContentRange(response.headers['content-range']) ??
          (response.contentLength != null
              ? existing + response.contentLength!
              : null);
    } else if (response.statusCode == 200) {
      // El servidor ignoró el Range (o no había parcial): empezar de cero.
      sink = partFile.openWrite(mode: FileMode.writeOnly);
      received = 0;
      total = response.contentLength;
    } else {
      throw DownloadException(
        DownloadErrorKind.network,
        'Respuesta HTTP inesperada: ${response.statusCode}.',
      );
    }

    try {
      await for (final chunk in response.stream) {
        if (isCancelled()) {
          await sink.flush();
          await sink.close();
          _log.info('Descarga cancelada; se conserva ${partFile.path}.');
          return DownloadStatus.cancelled;
        }
        sink.add(chunk);
        received += chunk.length;
        if (total != null && total > 0) {
          onProgress?.call(received / total, received, total);
        } else {
          onProgress?.call(0, received, null);
        }
      }
      await sink.flush();
      await sink.close();
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      // Se conserva el .part para poder reanudar.
      throw DownloadException(
          DownloadErrorKind.network, 'Descarga interrumpida: $e');
    }

    // Verificación de integridad.
    if (expectedSha256 != null && expectedSha256.trim().isNotEmpty) {
      final actual = await _sha256OfFile(partFile);
      if (actual.toLowerCase() != expectedSha256.trim().toLowerCase()) {
        await _safeDelete(partFile);
        throw DownloadException(
          DownloadErrorKind.checksum,
          'Checksum SHA-256 no coincide (esperado $expectedSha256, obtenido $actual).',
        );
      }
      _log.info('Checksum SHA-256 verificado para ${target.path}.');
    } else {
      _log.warning(
          'Sin checksum configurado para ${target.path}: descarga NO verificada.');
    }

    // Publicación atómica: .part -> destino final.
    try {
      if (await target.exists()) await target.delete();
      await partFile.rename(target.path);
    } catch (e) {
      throw DownloadException(DownloadErrorKind.io,
          'No se pudo finalizar el archivo del modelo: $e');
    }

    return DownloadStatus.completed;
  }

  /// Descarga un modelo repartido: [url] y [target] son la primera parte y
  /// [sha256s] trae la huella de cada una. Las que ya están (se publican solo
  /// tras verificarlas) no se repiten.
  Future<DownloadStatus> downloadParts({
    required String url,
    required File target,
    required List<String> sha256s,
    required int totalBytes,
    void Function(double progress, int received, int? total)? onProgress,
    required bool Function() isCancelled,
  }) async {
    final urls = partesGguf(url), rutas = partesGguf(target.path);
    if (urls.length != sha256s.length || rutas.length != sha256s.length) {
      throw DownloadException(DownloadErrorKind.notConfigured,
          'Las partes del modelo no cuadran con sus huellas.');
    }
    var hechos = 0;
    for (var i = 0; i < urls.length; i++) {
      if (isCancelled()) return DownloadStatus.cancelled;
      final destino = File(rutas[i]);
      if (!await destino.exists()) {
        final estado = await download(
          url: urls[i],
          target: destino,
          expectedSha256: sha256s[i],
          isCancelled: isCancelled,
          onProgress: (_, recibidos, __) => onProgress?.call(
              totalBytes <= 0
                  ? 0
                  : ((hechos + recibidos) / totalBytes).clamp(0, 1).toDouble(),
              hechos + recibidos,
              totalBytes),
        );
        if (estado != DownloadStatus.completed) return estado;
      }
      hechos += await destino.length();
    }
    return DownloadStatus.completed;
  }

  /// En otro hilo: son gigas, y la pantalla se quedaría a tirones.
  static Future<String> _sha256OfFile(File file) async =>
      await sha256Nativo(file.path) ?? await _sha256Dart(file.path);

  static Future<String> _sha256Dart(String ruta) => Isolate.run(() async =>
      (await sha256.bind(File(ruta).openRead()).first).toString());

  int? _totalFromContentRange(String? header) {
    // Formato: "bytes 200-1023/1024"
    if (header == null) return null;
    final slash = header.lastIndexOf('/');
    if (slash == -1) return null;
    return int.tryParse(header.substring(slash + 1).trim());
  }

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {/* ignorar */}
  }

  void close() => _client.close();
}
