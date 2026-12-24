// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Modelo que LEE IMÁGENES: PaddleOCR-VL 1.8 (Baidu, Apache 2.0) en GGUF. Se
// descarga bajo demanda desde Gestión de modelos. Son dos ficheros: el modelo
// y su proyector de imagen (`mmproj`).

abstract final class VisionModel {
  static const displayName = 'PaddleOCR-VL 1.8';

  // Revisión fija: el contenido no puede cambiar sin que cambie el SHA-256.
  static const _base =
      'https://huggingface.co/prithivMLmods/PaddleOCR-VL-1.8-GGUF/resolve/'
      'bd27775edfad7751fbe1ed80bc24e1c1f964cb24';

  static const fileName = 'PaddleOCR-VL-1.8.Q8_0.gguf';
  static const url = '$_base/$fileName';
  static const sha256 =
      '6447c7cf0dfa0d250f686c6ac2e0d70757991bf7939c25b08e91ec09167515c9';
  static const bytes = 498315616;

  static const mmprojFileName = 'PaddleOCR-VL-1.8.mmproj-q8_0.gguf';
  static const mmprojUrl = '$_base/$mmprojFileName';
  static const mmprojSha256 =
      '17f1c8b426921d7dfe88e9c58385d4767d444ba934ec18cb73e0ded53f128c5f';
  static const mmprojBytes = 597566080;

  static const sizeMb = (bytes + mmprojBytes) ~/ 1000000;
}

/// Qué se le pide al modelo. Son las tareas con las que se entrenó.
enum TareaVision {
  texto('OCR:'),
  tabla('Table Recognition:'),
  grafico('Chart Recognition:');

  const TareaVision(this.orden);
  final String orden;
}

/// Ejecuta el modelo en cada plataforma.
abstract class MotorVision {
  Future<bool> instalado();

  /// Descarga lo que falte. `onProgress` en 0..1.
  Future<void> instalar({void Function(double progreso)? onProgress});

  /// Carga el modelo si no lo está y lee la imagen (PNG o JPEG).
  Future<String> leer(List<int> imagen, TareaVision tarea);

  /// Libera la memoria (más de 1 GB); la próxima lectura lo vuelve a cargar.
  Future<void> soltar();
}
