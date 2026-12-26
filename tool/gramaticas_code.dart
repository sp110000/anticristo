// Las gramáticas de Code en un JSON, para probarlas en el motor web
// (`scripts/e2e_web.sh`): dart run tool/gramaticas_code.dart tool/e2e_web/gramaticas.json
import 'dart:convert';
import 'dart:io';

import 'package:vierordt/services/code/app_datos.dart';
import 'package:vierordt/services/code/casos.dart';
import 'package:vierordt/services/code/gramatica_code.dart';

void main(List<String> args) => File(args.single).writeAsStringSync(gramaticasCode());

String gramaticasCode() => jsonEncode({
      'bloque': {'gramatica': GramaticaCode.codigo, 'empieza': '^```', 'tokens': 40},
      'archivos': {'gramatica': GramaticaCode.archivos('py'), 'empieza': r'^[a-zA-Z]\w*\.py: ', 'tokens': 40},
      'acciones': {
        'gramatica': GramaticaCode.acciones(['src/a.js'], ['src/a.js', 'test/b.js'], bloque: true),
        'empieza': r'^(Causa: |\{"(tool|final)":"|```)', 'tokens': 60
      },
      'casos': {'gramatica': Casos.gramatica, 'empieza': '^caso: ', 'tokens': 60},
      'app': {'gramatica': AppDatos.gramatica, 'empieza': r'^app: .+\nentidad: ', 'tokens': 90},
    });
