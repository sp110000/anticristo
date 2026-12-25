// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/engine/hilos.dart · lo comparten la app y la CLI.
import 'dart:io';

import '../platform/sysctl_mac.dart';

/// Hilos en automático. En escritorio Linux, los núcleos físicos: medido con
/// Qwen2.5-Coder 3B en 4 núcleos, 4 hilos frente a 2 dan 1,7 veces más
/// velocidad de lectura del prompt y 1,4 de generación. En macOS, los núcleos de
/// rendimiento. En el resto, 0: decide la librería
/// (la mitad, que en un móvil evita los núcleos lentos).
int hilosRecomendados() {
  if (Platform.isMacOS) return (sysctlMac('hw.perflevel0.physicalcpu') ?? 0).clamp(0, 16);
  if (!Platform.isLinux) return 0;
  try {
    final fisicos = <String>{};
    String? zocalo;
    for (final l in File('/proc/cpuinfo').readAsLinesSync()) {
      if (l.startsWith('physical id')) zocalo = l.split(':').last.trim();
      if (l.startsWith('core id')) fisicos.add('$zocalo/${l.split(':').last.trim()}');
    }
    return fisicos.length.clamp(0, 16);
  } on FileSystemException {
    return 0;
  }
}
