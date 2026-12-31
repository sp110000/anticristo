// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/custodia_app_io.dart
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'boveda.dart';
import 'custodia_sistema.dart';

const _android = MethodChannel('lili/boveda');

Future<(Uint8List, Guarda)> custodiaDeLaApp({bool nueva = false}) async =>
    CustodiaSistema(await getApplicationSupportDirectory(), 'LILI',
        sello: Platform.isAndroid
            ? (cerrar, datos) async =>
                (await _android.invokeMethod<Uint8List>(cerrar ? 'cerrar' : 'abrir', datos))!
            : null).clave(nueva: nueva);
