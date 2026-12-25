import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/engine/hilos.dart';
import 'package:vierordt/services/platform/device_info_io.dart';

void main() {
  test('hilos: los núcleos rápidos, nunca más de los que hay', () {
    expect(hilosRecomendados(), inInclusiveRange(Platform.isLinux || Platform.isMacOS ? 1 : 0,
        Platform.numberOfProcessors));
  });

  test('mide la memoria del equipo', () async {
    final p = await readDeviceProfile();
    expect(p.platform, Platform.operatingSystem);
    // Cualquier equipo que ejecute esto tiene entre 1 GB y 4 TB.
    expect(p.totalRamMb, inInclusiveRange(1024, 4 << 20));
  }, skip: Platform.isWindows ? 'Windows no la mide todavía' : false);
}
