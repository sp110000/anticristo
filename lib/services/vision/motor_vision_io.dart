// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// [MotorVision] nativo: llama.cpp + mtmd (`LlamaVision` de `vierordt_llm`).

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

import '../model_downloader.dart';
import 'vision_model.dart';

/// `null` donde no hay motor (iOS y macOS).
MotorVision? crearMotorVision() =>
    Platform.isAndroid || Platform.isLinux || Platform.isWindows
        ? MotorVisionIo()
        : null;

class MotorVisionIo implements MotorVision {
  /// [carpeta]: para las pruebas; por defecto, la de datos de la app.
  MotorVisionIo({this.carpeta});
  final Directory? carpeta;

  Future<LlamaVision>? _modelo;

  Future<(File, File)> _ficheros() async {
    final dir = carpeta ??
        Directory(p.join(
            (await getApplicationSupportDirectory()).path, 'VierordtVision'));
    await dir.create(recursive: true);
    return (
      File(p.join(dir.path, VisionModel.fileName)),
      File(p.join(dir.path, VisionModel.mmprojFileName))
    );
  }

  @override
  Future<bool> instalado() async {
    final (a, b) = await _ficheros();
    return await a.exists() && await b.exists();
  }

  @override
  Future<void> instalar({void Function(double progreso)? onProgress}) async {
    final (a, b) = await _ficheros();
    const total = VisionModel.bytes + VisionModel.mmprojBytes;
    var antes = 0;
    for (final (f, url, sha, bytes) in [
      (a, VisionModel.url, VisionModel.sha256, VisionModel.bytes),
      (
        b,
        VisionModel.mmprojUrl,
        VisionModel.mmprojSha256,
        VisionModel.mmprojBytes
      ),
    ]) {
      if (!await f.exists()) {
        await ModelDownloader().download(
          url: url,
          target: f,
          expectedSha256: sha,
          onProgress: (fr, _, __) =>
              onProgress?.call((antes + fr * bytes) / total),
          isCancelled: () => false,
        );
      }
      antes += bytes;
    }
  }

  @override
  Future<String> leer(List<int> imagen, TareaVision tarea) async {
    final m = await (_modelo ??= _cargar());
    return m.read(imagen is Uint8List ? imagen : Uint8List.fromList(imagen),
        '<|begin_of_sentence|>User: <__media__>${tarea.orden}\nAssistant:\n');
  }

  Future<LlamaVision> _cargar() async {
    try {
      final (a, b) = await _ficheros();
      return await LlamaVision.load(a.path, b.path);
    } catch (_) {
      _modelo = null; // que se pueda reintentar
      rethrow;
    }
  }

  @override
  Future<void> soltar() async {
    final m = _modelo;
    _modelo = null;
    await (await m)?.dispose();
  }
}
