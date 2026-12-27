import 'dart:js_interop';

@JS('intelligenceSymbols')
external JSPromise<JSString> _analizar(JSString ruta, JSString texto);

bool admiteSintaxis(String ruta) =>
    RegExp(r'\.(?:[cm]?js|jsx|tsx?|py|json)$', caseSensitive: false).hasMatch(ruta);

Future<String> sintaxis(String ruta, String texto) async =>
    (await _analizar(ruta.toJS, texto.toJS).toDart).toDart;

const motorSintaxis = 'Tree-sitter';
