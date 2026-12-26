// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/enlace/enlace_app.dart
//
// El enlace dentro de la app: el PC que comparte y los destinos guardados. Solo se
// llega aquí con `enlaceHabilitado`.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../chat_template.dart';
import '../model_manager.dart';
import '../plantilla_jinja.dart';
import '../server/local_api_server_io.dart';
import '../server/servidor_openai.dart';
import 'emparejamiento.dart';
import 'enlace.dart';
import 'servidor_enlace.dart';

class EnlaceApp {
  EnlaceApp._();
  static final instance = EnlaceApp._();

  ServidorEnlace? servidor;

  /// Compartir solo tiene sentido en un ordenador.
  bool get puedeCompartir =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  static Future<Directory> _carpeta() async =>
      Directory(p.join((await getApplicationSupportDirectory()).path, 'enlace'));

  /// Abre la puerta hasta que se apague o se cierre la app: nunca se abre sola.
  Future<void> compartir() async {
    final s = servidor ??= ServidorEnlace(carpeta: await _carpeta(), motor: _motor, ficha: _ficha);
    await s.abrir();
  }

  Future<void> dejarDeCompartir() async => servidor?.cerrar();

  /// Lo que hay que escribir en el teléfono.
  Future<List<String>> direcciones() async => [
        for (final r in await NetworkInterface.list(type: InternetAddressType.IPv4))
          for (final d in r.addresses)
            if (!d.isLoopback && esDeCasa(d)) '${d.address}:${servidor?.puerto}',
      ];

  static Future<Motor> _motor() async {
    // Dos equipos que se piden el uno al otro no acabarían nunca.
    if (DestinoRemoto.es(ModelManager.instance.activeLocator ?? '')) {
      return (aviso: 'Este PC también está usando el modelo de otro equipo.',
          plantilla: ChatTemplate.chatml, generar: (_, __) => const Stream<String>.empty());
    }
    return LocalApiServer.instance.motor();
  }

  static Map<String, Object?> _ficha() {
    final m = ModelManager.instance;
    final j = m.activeTemplate == ChatTemplate.propia ? PlantillaJinja.activa : null;
    return {
      'modelo': m.activeModelName,
      'plantilla': m.activeTemplate.name,
      'ventana': m.contextSize,
      if (j != null) ...{'jinja': j.fuente, 'bos': j.bos, 'eos': j.eos},
      if (m.activeModelName == null) 'aviso': 'El PC no tiene ningún modelo cargado.',
    };
  }

  // ───────────────────────────── Destinos guardados ─────────────────────────────

  static Future<File> _archivo() async => File(p.join((await _carpeta()).path, 'destinos.json'));

  static Future<List<DestinoRemoto>> destinos() async {
    final f = await _archivo();
    if (!f.existsSync()) return [];
    return [
      for (final j in jsonDecode(f.readAsStringSync()) as List) DestinoRemoto.fromJson(j as Map)
    ];
  }

  static Future<void> guardar(DestinoRemoto d) async => escribirPrivado(await _archivo(),
      jsonEncode([for (final x in await destinos()) if (x.url != d.url) x, d]));

  static Future<void> olvidar(DestinoRemoto d) async => escribirPrivado(await _archivo(),
      jsonEncode([for (final x in await destinos()) if (x.url != d.url) x]));
}
