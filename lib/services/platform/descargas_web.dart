// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
import 'dart:js_interop';

@JS('window.open')
external JSAny? _abrir(JSString url, JSString destino, JSString opciones);

/// Solo se llama al pulsar el botón.
void abrirDescarga(String url) => _abrir(url.toJS, '_blank'.toJS, 'noopener'.toJS);
