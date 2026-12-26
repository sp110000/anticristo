// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/gpu/gpu_settings.dart
//
// Ajuste «Usar GPU (experimental)». Salvo en macOS, DESACTIVADO por defecto: la aceleración
// por Vulkan solo se ha probado con Vulkan por software (Mesa llvmpipe), no
// en GPUs reales, y un driver defectuoso puede cerrar la app sin excepción
// que capturar.
//
// Se decide AL ARRANCAR (`init`, antes de cargar ningún modelo): el motor
// nativo solo abre el módulo de GPU si se le permite (`llamaConfigure`), y solo
// cuenta la primera inicialización del proceso. Cambiar el ajuste exige
// reiniciar la app.
//
// Protección ante cierres: la marca `gpu_pending` rodea cada momento en que
// se usa el driver por primera vez: la detección de GPUs (`init`) y cada carga
// de modelo en GPU (`beginLoad`/`markLoaded`). Si la app se cerró por el
// camino, al volver a abrirla la marca sigue ahí: se desactiva la GPU y se
// avisa (`crashedLastTime`). Un cierre normal nunca la deja puesta.

import 'package:flutter/foundation.dart';

import '../catalog/catalog_persistence.dart';
import 'gpu_info.dart';

class GpuSettings extends ChangeNotifier {
  GpuSettings._();
  static final GpuSettings instance = GpuSettings._();

  static const _kEnabled = 'gpu_enabled';
  static const _kPending = 'gpu_pending';

  bool _enabled = false;
  bool _activeThisRun = false;
  bool _crashedLastTime = false;
  String _devices = '';
  bool _loaded = false;

  /// ¿Hay motor nativo capaz de usar GPU en esta plataforma?
  bool get supported => gpuSupported();

  /// Lo que el usuario eligió (se aplica al reiniciar).
  bool get enabled => _enabled;

  /// ¿Se arrancó esta ejecución con la GPU permitida?
  bool get activeThisRun => _activeThisRun;

  /// La última vez la app se cerró al usar la GPU: se desactivó sola.
  bool get crashedLastTime => _crashedLastTime;

  /// GPUs detectadas en esta ejecución (vacío si no se permitió o no hay).
  String get devices => _devices;

  /// Dónde quedó el último modelo cargado: `GPU Vulkan0=14200;RAM Host=6100`.
  /// Vacío: todavía no se ha cargado ninguno con la GPU activada.
  String get memoria => _memoria;
  String _memoria = '';
  set memoria(String v) {
    if (v == _memoria) return;
    _memoria = v;
    notifyListeners();
  }

  bool get enProcesador => _memoria.isNotEmpty && !_memoria.contains('GPU ');

  /// Lo mismo, para la persona: «14,2 GB en la GPU y 6,1 GB en la memoria».
  String? get reparto {
    var gpu = 0, ram = 0;
    for (final t in _memoria.split(';')) {
      final n = int.tryParse(t.split('=').last) ?? 0;
      t.startsWith('GPU') ? gpu += n : ram += n;
    }
    if (_memoria.isEmpty) return null;
    if (gpu == 0) return 'Este modelo va en el procesador: no cabe en la GPU o la GPU no puede con él';
    String g(int mb) => (mb / 1024).toStringAsFixed(1).replaceAll('.', ',');
    return ram < 512
        ? 'Modelo entero en la GPU (${g(gpu)} GB)'
        : 'Modelo repartido: ${g(gpu)} GB en la GPU y ${g(ram)} GB en la memoria';
  }

  /// ¿Se cargarán los modelos en GPU en esta ejecución?
  bool get useForThisRun => _activeThisRun && _devices.isNotEmpty;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    if (!supported) return;
    final elegido = await readCatalogFile(_kEnabled);
    _enabled = elegido == null ? gpuPorDefecto() : elegido == '1';
    if (await readCatalogFile(_kPending) == '1') {
      _crashedLastTime = _enabled;
      _enabled = false;
      await writeCatalogFile(_kEnabled, '0');
      await writeCatalogFile(_kPending, '0');
    }
    configureGpu(allow: _enabled);
    if (_enabled) {
      await writeCatalogFile(_kPending, '1');
      _activeThisRun = true;
      _devices = await gpuDevices(); // primer contacto con el driver
      await writeCatalogFile(_kPending, '0');
    }
    notifyListeners();
  }

  /// Antes de cargar un modelo en GPU.
  Future<void> beginLoad() => writeCatalogFile(_kPending, '1');

  /// El modelo cargó (en GPU o, tras un fallo, en CPU) sin cerrar la app.
  Future<void> markLoaded() => writeCatalogFile(_kPending, '0');

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    _crashedLastTime = false;
    await writeCatalogFile(_kEnabled, value ? '1' : '0');
    notifyListeners();
  }
}
