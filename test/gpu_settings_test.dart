import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/gpu/gpu_settings.dart';

void main() {
  test('dice dónde quedó el modelo, con palabras', () {
    final g = GpuSettings.instance;
    var avisos = 0;
    g.addListener(() => avisos++);
    expect(g.reparto, isNull);
    g.memoria = 'GPU Vulkan0=14541;RAM Host=6246';
    expect(g.reparto, 'Modelo repartido: 14,2 GB en la GPU y 6,1 GB en la memoria');
    g.memoria = 'GPU Vulkan0=3072;GPU Vulkan1=1024;RAM Host=90';
    expect(g.reparto, 'Modelo entero en la GPU (4,0 GB)');
    expect(g.enProcesador, isFalse);
    g.memoria = 'RAM Host=2048';
    expect(g.reparto, contains('va en el procesador'));
    expect(g.enProcesador, isTrue);
    expect(avisos, 3);
    g.memoria = '';
  });
}
