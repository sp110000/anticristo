import 'dart:typed_data';

import 'code_agent.dart';

void stop() {}
Future<Map<String, Uint8List>> pick(bool folder) async => throw UnsupportedError('Web');
Future<TestResult> test(Map<String,String> files) async => throw UnsupportedError('Web');
void download(String data, bool patch) => throw UnsupportedError('Web');
void guardar(String nombre, List<int> bytes, String tipo) => throw UnsupportedError('Web');

Future<({String nombre, List<(String, int)> rutas, Future<Uint8List> Function(int) leer})?>
    elegirProyecto(String modo) async => throw UnsupportedError('Web');
