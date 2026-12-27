// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/enlace/enlace.dart
//
// Usar desde un equipo el modelo de otro: el PC de casa o un servidor propio.
// APAGADO: sin `--dart-define=ANTICRISTO_ENLACE=true` la app no lo compila, no lo
// enseña y no abre ni busca nada en la red. Cómo activarlo: docs/26-enlace-y-servidor.md

import '../chat_template.dart';

/// La compuerta. Encenderla en una versión publicada cambia una promesa de la app
/// («nada sale de tu equipo»): solo con permiso expreso del propietario.
const bool enlaceHabilitado = bool.fromEnvironment('ANTICRISTO_ENLACE');

/// Un equipo al que se le puede pedir que genere.
class DestinoRemoto {
  final String nombre;

  /// Raíz del servicio, sin `/v1`.
  final Uri url;
  final String token;
  final String? dispositivo;

  /// SHA-256 del certificado del PC emparejado. `null`: un servidor con un
  /// certificado público normal.
  final String? huella;

  /// Formato y ventana del modelo, para servidores que no los dicen (vLLM).
  final ChatTemplate? plantilla;
  final int? ventana;

  DestinoRemoto({required this.nombre, required this.url, required this.token,
      this.huella, this.plantilla, this.ventana, this.dispositivo}) {
    if (!(url.isScheme('https') || url.isScheme('http') && _local.contains(url.host)) ||
        url.host.isEmpty || url.userInfo.isNotEmpty || url.hasQuery || url.hasFragment) {
      throw const FormatException('La dirección debe empezar por https://');
    }
    if (token.isEmpty || token.contains(RegExp(r'\s'))) {
      throw const FormatException('Falta la clave de acceso.');
    }
  }

  static const _local = {'127.0.0.1', 'localhost'};

  /// Con lo que `ModelManager` lo nombra, como si fuera la ruta de un modelo.
  String get locator => '$esquema$url';
  static const esquema = 'anticristo-enlace:';
  static bool es(String locator) => locator.startsWith(esquema);

  Uri ruta(String r) =>
      url.replace(path: '${url.path.replaceAll(RegExp(r'/+$'), '')}$r');

  Map<String, Object?> toJson() => {
        'nombre': nombre, 'url': '$url', 'token': token, 'huella': huella,
        if (dispositivo != null) 'dispositivo': dispositivo,
        'plantilla': plantilla?.name, 'ventana': ventana,
      };
  factory DestinoRemoto.fromJson(Map j) => DestinoRemoto(
        nombre: j['nombre'] as String,
        url: Uri.parse(j['url'] as String),
        token: j['token'] as String,
        huella: j['huella'] as String?,
        dispositivo: j['dispositivo'] as String?,
        plantilla: ChatTemplate.values.asNameMap()[j['plantilla']],
        ventana: (j['ventana'] as num?)?.toInt(),
      );
}

/// Qué modelo responde al otro lado. [plantilla] solo la dice un Intelligence; los demás
/// servidores dan, si acaso, la del GGUF en [jinja].
typedef FichaRemota = ({String modelo, String? jinja, String bos, String eos,
  ChatTemplate? plantilla, int? ventana});

/// Lo que `ModelManager` pregunta a un motor que también habla con otros equipos.
abstract interface class ConRemotos {
  /// Comprueba la conexión y la clave, y deja [destino] listo para cargarse.
  Future<FichaRemota> registrar(DestinoRemoto destino);
  FichaRemota? fichaRemota(String? locator);
}
