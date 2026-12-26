// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/platform/device_info_io.dart
//
// Variante nativa. La RAM se lee de `/proc/meminfo` (Android y Linux) o del sistema
// (Windows y macOS). En iOS aún no se mide: devuelve `null` y el catálogo asume un
// valor conservador.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../catalog/model_catalog.dart';
import 'sysctl_mac.dart';

Future<DeviceProfile> readDeviceProfile() async {
  final platform = Platform.operatingSystem;
  int? ramMb;
  if (Platform.isAndroid || Platform.isLinux) {
    try {
      ramMb = parseMemTotalMb(await File('/proc/meminfo').readAsString());
    } catch (_) {
      ramMb = null;
    }
  }
  if (Platform.isMacOS) {
    final bytes = sysctlMac('hw.memsize');
    if (bytes != null) ramMb = bytes ~/ (1024 * 1024);
  }
  if (Platform.isWindows) ramMb = _memoriaWindows();
  return DeviceProfile(platform: platform, totalRamMb: ramMb);
}

/// Extrae `MemTotal` (kB) de `/proc/meminfo` y lo devuelve en MB.
int? parseMemTotalMb(String meminfo) {
  final m =
      RegExp(r'^MemTotal:\s+(\d+)\s+kB', multiLine: true).firstMatch(meminfo);
  return m == null ? null : int.parse(m.group(1)!) ~/ 1024;
}

/// MEMORYSTATUSEX: 64 bytes; el primer campo es su tamaño y la memoria instalada está
/// en el octavo byte.
int? _memoriaWindows() => using((a) {
      final leer = DynamicLibrary.open('kernel32.dll').lookupFunction<
          Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('GlobalMemoryStatusEx');
      final m = a<Uint8>(64)..cast<Uint32>().value = 64;
      return leer(m) == 0 ? null : (m + 8).cast<Uint64>().value ~/ (1024 * 1024);
    });
