import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'code_agent.dart';
import 'js_local.dart';

@JS('anticristoWorkspace.open')
external JSPromise<JSArray<JSArray<JSAny>>> _open(JSBoolean folder);
@JS('anticristoWorkspace.test')
external JSPromise<JSString> _test(JSString source);
@JS('anticristoWorkspace.download')
external void _download(JSString data, JSBoolean patch);
@JS('anticristoWorkspace.guardar')
external void _guardar(JSString nombre, JSString base64, JSString tipo);
@JS('anticristoWorkspace.stop')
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
