// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Tests de ModelDownloader (descarga reanudable + checksum SHA-256).
//
// Son tests de Dart puro (sin Flutter), por lo que se ejecutan con:
//   dart test test/model_downloader_test.dart
// Levantan un servidor HTTP local que soporta peticiones Range.

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:vierordt/services/model_downloader.dart';

void main() {
  late HttpServer server;
  late List<int> payload;
  late String payloadSha;
  late String url;

  setUp(() async {
    payload = List<int>.generate(5000, (i) => i % 251);
    payloadSha = sha256.convert(payload).toString();

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    url = 'http://${server.address.address}:${server.port}/model.bin';

    server.listen((req) async {
      final range = req.headers.value(HttpHeaders.rangeHeader);
      if (range != null && range.startsWith('bytes=')) {
        final start =
            int.parse(range.substring('bytes='.length).split('-').first);
        final slice = payload.sublist(start);
        req.response.statusCode = HttpStatus.partialContent;
        req.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${payload.length - 1}/${payload.length}',
        );
        req.response.add(slice);
      } else {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentLength = payload.length;
        req.response.add(payload);
      }
      await req.response.close();
    });
  });

  tearDown(() async => server.close(force: true));

  Future<File> tempTarget() async {
    final dir = await Directory.systemTemp.createTemp('vierordt_dl');
    return File('${dir.path}/model.bin');
  }

  test('descarga completa y verifica checksum correcto', () async {
    final target = await tempTarget();
    final downloader = ModelDownloader();
    final status = await downloader.download(
      url: url,
      target: target,
      expectedSha256: payloadSha,
      isCancelled: () => false,
    );
    downloader.close();

    expect(status, DownloadStatus.completed);
    expect(await target.exists(), isTrue);
    expect(await target.length(), payload.length);
    // El fichero .part se renombra al destino final.
    expect(await File('${target.path}.part').exists(), isFalse);
  });

  test('checksum incorrecto lanza DownloadException.checksum y borra .part',
      () async {
    final target = await tempTarget();
    final downloader = ModelDownloader();

    await expectLater(
      downloader.download(
        url: url,
        target: target,
        expectedSha256: 'deadbeef00',
        isCancelled: () => false,
      ),
      throwsA(isA<DownloadException>()
          .having((e) => e.kind, 'kind', DownloadErrorKind.checksum)),
    );
    downloader.close();

    expect(await target.exists(), isFalse);
    expect(await File('${target.path}.part').exists(), isFalse);
  });

  test('reanuda desde un .part parcial usando Range', () async {
    final target = await tempTarget();
    // Simulamos una descarga previa interrumpida: primeros 2000 bytes.
    final part = File('${target.path}.part');
    await part.writeAsBytes(payload.sublist(0, 2000));

    final downloader = ModelDownloader();
    final status = await downloader.download(
      url: url,
      target: target,
      expectedSha256: payloadSha,
      isCancelled: () => false,
    );
    downloader.close();

    expect(status, DownloadStatus.completed);
    // El contenido final debe ser el payload completo e íntegro.
    expect(await target.readAsBytes(), payload);
  });

  test('URL vacía lanza DownloadException.notConfigured', () async {
    final target = await tempTarget();
    final downloader = ModelDownloader();

    await expectLater(
      downloader.download(
        url: '',
        target: target,
        isCancelled: () => false,
      ),
      throwsA(isA<DownloadException>()
          .having((e) => e.kind, 'kind', DownloadErrorKind.notConfigured)),
    );
    downloader.close();
  });

  group('modelo repartido', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('partes'));
    tearDown(() => dir.deleteSync(recursive: true));
    File parte(int i) => File('${dir.path}/m-0000$i-of-00003.gguf');

    Future<DownloadStatus> baja(List<String> shas,
        {List<double>? avance, bool Function()? cancelada}) async {
      final d = ModelDownloader();
      try {
        return await d.downloadParts(
          url: url.replaceFirst('model.bin', 'm-00001-of-00003.gguf'),
          target: parte(1),
          sha256s: shas,
          totalBytes: 15000,
          onProgress: (p, _, __) => avance?.add(p),
          isCancelled: cancelada ?? () => false,
        );
      } finally {
        d.close();
      }
    }

    test('baja todas, con un solo avance, y no repite las que ya están', () async {
      final avance = <double>[];
      expect(await baja([payloadSha, payloadSha, payloadSha], avance: avance),
          DownloadStatus.completed);
      expect([for (var i = 1; i < 4; i++) parte(i).lengthSync()], [5000, 5000, 5000]);
      expect(avance.last, 1);
      expect([...avance]..sort(), avance);

      parte(2).deleteSync();
      final fecha = parte(1).lastModifiedSync();
      avance.clear();
      await baja([payloadSha, payloadSha, payloadSha], avance: avance);
      expect(parte(2).existsSync(), isTrue);
      expect(parte(1).lastModifiedSync(), fecha);
      expect(avance.first, greaterThan(1 / 3));
    });

    test('una parte corrupta detiene la descarga y no se publica', () async {
      await expectLater(baja([payloadSha, 'b' * 64, payloadSha]),
          throwsA(isA<DownloadException>()));
      expect(parte(1).existsSync(), isTrue);
      expect(parte(2).existsSync(), isFalse);
      expect(parte(3).existsSync(), isFalse);
    });

    test('se puede cancelar, y las huellas tienen que cuadrar', () async {
      expect(await baja([payloadSha, payloadSha, payloadSha], cancelada: () => true),
          DownloadStatus.cancelled);
      await expectLater(baja([payloadSha]), throwsA(isA<DownloadException>()));
    });
  });
}
