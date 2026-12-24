// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lectura de imágenes. Las respuestas del modelo son las que dio de verdad
// PaddleOCR-VL 1.8 Q8 con los archivos de test/rag_eval/archivos.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/documentos/procesador_documentos.dart';
import 'package:vierordt/services/vision/lector_vision.dart';
import 'package:vierordt/services/vision/motor_vision_io.dart';
import 'package:vierordt/services/vision/vision_model.dart';

class _Motor implements MotorVision {
  _Motor(this.r);
  final Map<TareaVision, String> r;
  final pedidas = <TareaVision>[];
  @override
  Future<bool> instalado() async => true;
  @override
  Future<void> instalar({void Function(double)? onProgress}) async {}
  @override
  Future<void> soltar() async {}
  @override
  Future<String> leer(List<int> imagen, TareaVision tarea) async {
    pedidas.add(tarea);
    return r[tarea] ?? '';
  }
}

const _horarioTexto = 'Horario de trenes - Estación de Villarreal\n'
    'Línea\nSalida\nLlegada\nAndén\nR4\n08:15\n09:02\n3\nC2\n10:40\n11:25\n7\n'
    'R9\n17:05\n18:48\n1';
const _horarioTabla = '<fcel>Horario de trenes - Estación de Villarreal<lcel>'
    '<lcel><lcel><nl><fcel>Línea<fcel>Salida<fcel>Llegada<fcel>Andén<nl>'
    '<fcel>R4<fcel>08:15<fcel>09:02<fcel>3<nl>'
    '<fcel>C2<fcel>10:40<fcel>11:25<fcel>7<nl>'
    '<fcel>R9<fcel>17:05<fcel>18:48<fcel>1<nl>';
const _figura = 'Figura 1. Visitantes por mes\n3975\n2140\n820\nEnero\nMayo\n'
    'Agosto';

void main() {
  final imagen = Uint8List(4);

  test('una tabla conserva sus filas', () async {
    final m = _Motor({
      TareaVision.texto: _horarioTexto,
      TareaVision.tabla: _horarioTabla,
    });
    final r = await LectorVision(m).leer(imagen);
    expect(r, startsWith('Horario de trenes'));
    expect(r, contains('| C2 | 10:40 | 11:25 | 7 |'));
  });

  test('un gráfico une cada valor con su nombre', () async {
    final m = _Motor({
      TareaVision.texto: _figura,
      TareaVision.grafico:
          'Platform | Value\nEnero | 820\nMayo | 2140\nAgosto | 3975',
    });
    final r = await LectorVision(m).leer(imagen);
    expect(r, contains('| Agosto | 3975 |'));
    expect(r, contains('Figura 1'));
  });

  test('no acepta una tabla ni un gráfico inventados', () async {
    final t = _Motor({
      TareaVision.texto: _horarioTexto,
      TareaVision.tabla: '<fcel>Mes<fcel>Euros<nl><fcel>Abril<fcel>99<nl>',
    });
    expect(await LectorVision(t).leer(imagen), _horarioTexto);
    final g = _Motor({
      TareaVision.texto: _figura,
      TareaVision.grafico: 'Mes | Valor\nEnero | 900\nMarzo | 1500',
    });
    expect(await LectorVision(g).leer(imagen), _figura);
  });

  test('un texto corrido se lee una sola vez', () async {
    final m = _Motor({
      TareaVision.texto: 'Acta de la reunión del 4 de marzo de 2024.\n'
          'Asisten doce vecinos y se aprueba el presupuesto por unanimidad.',
    });
    await LectorVision(m).leer(imagen, pagina: true);
    expect(m.pedidas, [TareaVision.texto]);
  });

  test('corta la repetición sin fin y repite las celdas unidas', () {
    expect(sinBucle('uno\n${'hola mundo\n' * 30}'), 'uno\nhola mundo');
    expect(tablaDeOtsl('<fcel>A<fcel>B<nl><fcel>x<fcel>1<nl><ucel><fcel>2<nl>'),
        '| A | B |\n| --- | --- |\n| x | 1 |\n| x | 2 |');
    expect(tablaDeOtsl('sin tabla'), isNull);
  });

  // Con el modelo de verdad: VIERORDT_LLM_LIB y VIERORDT_VISION_DIR (carpeta
  // con los dos ficheros, con sus nombres de descarga).
  final dir = Platform.environment['VIERORDT_VISION_DIR'];
  for (final (archivo, dato) in [
    ('horario_trenes.png', '| C2 | 10:40 | 11:25 | 7 |'),
    ('museo_con_figura.pdf', '| Agosto | 3975 |'),
  ]) {
    test('modelo real: $archivo', () async {
      final motor = MotorVisionIo(carpeta: Directory(dir!));
      final antes = ProcesadorDocumentos.lectorImagenes;
      ProcesadorDocumentos.lectorImagenes = () => LectorVision(motor);
      addTearDown(() async {
        ProcesadorDocumentos.lectorImagenes = antes;
        await motor.soltar();
      });
      final r = await ProcesadorDocumentos.procesar(
          File('test/rag_eval/archivos/$archivo').readAsBytesSync(), archivo);
      expect(r.errorMessage, isNull);
      expect(r.chunks.map((c) => c.content).join('\n'), contains(dato));
    },
        skip: dir == null ? 'sin modelo' : null,
        timeout: const Timeout(Duration(minutes: 5)));
  }
}
