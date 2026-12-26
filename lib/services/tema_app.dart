// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/tema_app.dart
// Claro, oscuro o el del sistema. Se guarda en el dispositivo.
import 'package:flutter/material.dart';

import '../app_colors.dart';
import 'catalog/catalog_persistence.dart';

class TemaApp extends ChangeNotifier with WidgetsBindingObserver {
  TemaApp._();
  static final TemaApp instance = TemaApp._();
  static const _clave = 'tema_app';

  ThemeMode _modo = ThemeMode.system;
  ThemeMode get modo => _modo;

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    final v = await readCatalogFile(_clave);
    _modo = ThemeMode.values.asNameMap()[v?.trim()] ?? ThemeMode.system;
    _aplicar();
  }

  Future<void> cambiar(ThemeMode m) async {
    _modo = m;
    _aplicar();
    await writeCatalogFile(_clave, m.name);
  }

  @override
  void didChangePlatformBrightness() => _aplicar();

  void _aplicar() {
    final oscuro = switch (_modo) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark,
    };
    final cambia = oscuro != AppColors.oscuro;
    AppColors.oscuro = oscuro;
    notifyListeners();
    if (cambia) _repintar();
  }

  /// `AppColors` no pasa por el contexto: al cambiar de tema se marca todo el
  /// árbol para que lo vuelva a leer, sin perder el estado de las pantallas.
  void _repintar() {
    void marcar(Element e) {
      e.markNeedsBuild();
      e.visitChildren(marcar);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(marcar);
  }
}
