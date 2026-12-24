// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// [MotorVision] web: otra instancia de wllama (`web/wllama_glue.js`).

import 'dart:js_interop';
import 'dart:typed_data';

import '../storage/web_glue.dart';
import 'vision_model.dart';

MotorVision? crearMotorVision() =>
    vierordtGlue == null ? null : MotorVisionWeb();

class MotorVisionWeb implements MotorVision {
  @override
  Future<bool> instalado() async => (await requireGlue()
          .visionCached(VisionModel.url, VisionModel.mmprojUrl)
          .toDart)
      .toDart;

  @override
  Future<void> instalar({void Function(double progreso)? onProgress}) async {
    const total = VisionModel.bytes + VisionModel.mmprojBytes;
    await requireGlue()
        .visionInstall(
            VisionModel.url,
            VisionModel.mmprojUrl,
            ((JSNumber van, JSNumber de) {
              // El segundo fichero empieza donde acaba el primero.
              final antes = de.toDartDouble == VisionModel.mmprojBytes
                  ? VisionModel.bytes
                  : 0;
              onProgress?.call((antes + van.toDartDouble) / total);
            }).toJS)
        .toDart;
  }

  @override
  Future<String> leer(List<int> imagen, TareaVision tarea) async {
    final g = requireGlue();
    await g.visionLoad(VisionModel.url, VisionModel.mmprojUrl).toDart;
    final b = imagen is Uint8List ? imagen : Uint8List.fromList(imagen);
    return (await g.visionRead(b.toJS, tarea.orden, 1024).toDart).toDart;
  }

  @override
  Future<void> soltar() async {
    await requireGlue().visionFree().toDart;
  }
}
