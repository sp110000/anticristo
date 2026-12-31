import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'code_agent.dart';
import 'js_local.dart';

@JS('liliWorkspace.open')
external JSPromise<JSArray<JSArray<JSAny>>> _open(JSBoolean folder);
@JS('liliWorkspace.test')
external JSPromise<JSString> _test(JSString source);
@JS('liliWorkspace.download')
external void _download(JSString data, JSBoolean patch);
@JS('liliWorkspace.guardar')
external void _guardar(JSString nombre, JSString base64, JSString tipo);
@JS('liliWorkspace.stop')
external void stop();

Future<Map<String, Uint8List>> pick(bool folder) async => {
      for (final e in (await _open(folder.toJS).toDart).toDart)
        (e.toDart[0] as JSString).toDart: (e.toDart[1] as JSUint8Array).toDart
    };

Future<TestResult> test(Map<String, String> files) async {
  final output = (await _test(jsonEncode(files).toJS).toDart).toDart;
  final data = jsonDecode(output) as Map;
  if (data.containsKey('informe')) {
    return JsLocal.informe(data['informe'] as String?);
  }
  return (passed: data['passed'] == true, output: data['output'] as String);
}

void download(String data, bool patch) => _download(data.toJS,patch.toJS);

void guardar(String nombre, List<int> bytes, String tipo) =>
    _guardar(nombre.toJS, base64Encode(bytes).toJS, tipo.toJS);

extension type _Seleccion(JSObject _) implements JSObject {
  external JSString get name;
  external JSArray<JSArray<JSAny>> get rows;
  external JSPromise<JSUint8Array> read(JSNumber index);
}

@JS('liliFiles')
external JSPromise<_Seleccion?> _elegir(JSString modo);

Future<({String nombre, List<(String, int)> rutas, Future<Uint8List> Function(int) leer})?>
    elegirProyecto(String modo) async {
  final s = await _elegir(modo.toJS).toDart;
  if (s == null) return null;
  return (nombre: s.name.toDart, rutas: [
    for (final fila in s.rows.toDart)
      ((fila.toDart[0] as JSString).toDart, (fila.toDart[1] as JSNumber).toDartInt),
  ], leer: (int i) async => (await s.read(i.toJS).toDart).toDart);
}
