// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// [CreadorImagenes] nativo: `MotorImagen` de `vierordt_llm`. Dibujar ocupa la
// memoria del modelo del chat, así que antes se suelta ese, y mientras dura
// nadie más puede cargarlo.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:vierordt_llm/imagen.dart';

import '../model_downloader.dart';
import '../model_manager.dart';
import '../uso_modelo.dart';
import 'modelo_imagen.dart';

CreadorImagenes? crearCreadorImagenes() => MotorImagen.disponible ? CreadorImagenesIo() : null;

class CreadorImagenesIo implements CreadorImagenes {
  CreadorImagenesIo({this.carpeta});

  /// Para las pruebas; por defecto, la de datos de la app.
  final Directory? carpeta;
  MotorImagen? _motor;
  bool _parado = false;

  Future<File> _fichero(FicheroImagen f) async {
    final d = carpeta ?? Directory(p.join((await getApplicationSupportDirectory()).path, 'IntelligenceImagenes'));
    await d.create(recursive: true);
    return File(p.join(d.path, f.nombre));
  }

  @override
  Future<bool> instalado() async {
    for (final f in ModeloImagen.ficheros) {
      final d = await _fichero(f);
      if (!await d.exists() || await d.length() != f.bytes) return false;
    }
    return true;
  }

  @override
  Future<bool> instalar({void Function(double parte)? alAvanzar, required bool Function() cancelado}) async {
    var antes = 0;
    for (final f in ModeloImagen.ficheros) {
      final d = await _fichero(f);
      if (!await d.exists()) {
        final r = await ModelDownloader().download(
            url: f.url,
            target: d,
            expectedSha256: f.sha256,
            onProgress: (x, _, __) => alAvanzar?.call((antes + x * f.bytes) / ModeloImagen.bytes),
            isCancelled: cancelado);
        if (r == DownloadStatus.cancelled) return false;
      }
      antes += f.bytes;
    }
    return true;
  }

  @override
  Future<void> desinstalar() async {
    for (final f in ModeloImagen.ficheros) {
      final d = await _fichero(f);
      for (final x in [d, File('${d.path}.part')]) {
        if (await x.exists()) await x.delete();
      }
    }
  }

  @override
  Future<Pixeles?> crear(String encargo,
      {required int ancho, required int alto, required int semilla,
      Pixeles? referencia, void Function(double? parte)? alAvanzar}) async {
    final m = ModelManager.instance;
    if (!m.uso.ocupar(UsuarioModelo.imagenes)) throw StateError(m.uso.impedimento(null)!);
    _parado = false;
    try {
      await m.releaseAllContexts(reason: 'crear una imagen');
      final x = _motor = await MotorImagen.cargar(
          difusion: (await _fichero(ModeloImagen.difusion)).path,
          texto: (await _fichero(ModeloImagen.texto)).path,
          vae: (await _fichero(ModeloImagen.pixeles)).path);
      if (_parado) return null;
      final r = await x.crear(encargo,
          ancho: ancho,
          alto: alto,
          pasos: ModeloImagen.pasos,
          semilla: semilla,
          referencia: referencia == null
              ? null
              : ImagenRgb(referencia.rgb, referencia.ancho, referencia.alto),
          avance: (h, t) => alAvanzar?.call(t == 0 ? null : h / t));
      return r == null ? null : (rgb: r.datos, ancho: r.ancho, alto: r.alto);
    } finally {
      await _motor?.cerrar();
      _motor = null;
      m.uso.liberar(UsuarioModelo.imagenes);
    }
  }

  @override
  void parar() {
    _parado = true;
    _motor?.parar();
  }
}
