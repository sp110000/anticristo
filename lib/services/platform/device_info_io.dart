// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/platform/device_info_io.dart
//
// Variante nativa. La RAM se lee de `/proc/meminfo` (Android y Linux) o del sistema
// (macOS). En iOS y Windows aún no se mide: devuelve `null` y el
// catálogo asume un valor conservador.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../catalog/model_catalog.dart';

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
  if (Platform.isMacOS) ramMb = _memoriaMac();
  return DeviceProfile(platform: platform, totalRamMb: ramMb);
}

/// Extrae `MemTotal` (kB) de `/proc/meminfo` y lo devuelve en MB.
int? parseMemTotalMb(String meminfo) {
  final m =
      RegExp(r'^MemTotal:\s+(\d+)\s+kB', multiLine: true).firstMatch(meminfo);
  return m == null ? null : int.parse(m.group(1)!) ~/ 1024;
}

int? _memoriaMac() => using((a) {
      final sysctl = DynamicLibrary.process().lookupFunction<
          Int32 Function(Pointer<Utf8>, Pointer<Uint64>, Pointer<Size>, Pointer<Void>, Size),
          int Function(Pointer<Utf8>, Pointer<Uint64>, Pointer<Size>, Pointer<Void>,
              int)>('sysctlbyname');
      final valor = a<Uint64>(), largo = a<Size>()..value = 8;
      return sysctl('hw.memsize'.toNativeUtf8(allocator: a), valor, largo, nullptr, 0) == 0
          ? valor.value ~/ (1024 * 1024)
          : null;
    });
