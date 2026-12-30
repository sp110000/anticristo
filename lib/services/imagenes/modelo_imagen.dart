// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Modelo que CREA y RETOCA imágenes: FLUX.2 klein 4B (Black Forest Labs, Apache
// 2.0). Son tres ficheros: el que dibuja, el que entiende el encargo (Qwen3 4B) y
// el que convierte el resultado en píxeles. Revisión fija en cada uno: el
// contenido no puede cambiar sin que cambie su SHA-256.

import 'dart:typed_data';

typedef FicheroImagen = ({String nombre, String url, String sha256, int bytes});

abstract final class ModeloImagen {
  static const nombre = 'FLUX.2 klein 4B';

  static const difusion = (
    nombre: 'flux-2-klein-4b-Q4_0.gguf',
    url: 'https://huggingface.co/leejet/FLUX.2-klein-4B-GGUF/resolve/'
        '3b1f5a9dc3abb32238b053aeb3d823c30afdacbd/flux-2-klein-4b-Q4_0.gguf',
    sha256: 'd1023499ef3f2f82ff7c50e6778495195c1b6cc34835741778868428111f9ff4',
    bytes: 2460378560,
  );
  static const texto = (
    nombre: 'Qwen3-4B-Q4_K_M.gguf',
    url: 'https://huggingface.co/unsloth/Qwen3-4B-GGUF/resolve/'
        '22c9fc8a8c7700b76a1789366280a6a5a1ad1120/Qwen3-4B-Q4_K_M.gguf',
    sha256: 'f6f851777709861056efcdad3af01da38b31223a3ba26e61a4f8bf3a2195813a',
    bytes: 2497281312,
  );
  static const pixeles = (
    nombre: 'flux-2-klein-vae.safetensors',
    url: 'https://huggingface.co/black-forest-labs/FLUX.2-klein-4B/resolve/'
        'e7b7dc27f91deacad38e78976d1f2b499d76a294/vae/diffusion_pytorch_model.safetensors',
    sha256: 'ca70d2202afe6415bdbcb8793ba8cd99fd159cfe6192381504d6c4d3036e0f04',
    bytes: 168120878,
  );
  static const List<FicheroImagen> ficheros = [difusion, texto, pixeles];
  static int get bytes => ficheros.fold(0, (s, f) => s + f.bytes);

  /// El modelo está destilado para esto: con más pasos no mejora.
  static const pasos = 4;
}

enum TamanoImagen {
  pequena('Pequeña', 384, 384),
  cuadrada('Cuadrada', 512, 512),
  apaisada('Apaisada', 640, 384),
  vertical('Vertical', 384, 640),
  grande('Grande', 768, 768);

  const TamanoImagen(this.nombre, this.ancho, this.alto);
  final String nombre;
  final int ancho, alto;
}

/// Píxeles RGB de 8 bits.
typedef Pixeles = ({Uint8List rgb, int ancho, int alto});

abstract class CreadorImagenes {
  Future<bool> instalado();

  /// Descarga lo que falte; se puede cortar y seguir otro día. `false` si se cancela.
  Future<bool> instalar({void Function(double parte)? alAvanzar, required bool Function() cancelado});
  Future<void> desinstalar();

  /// `null` si se para. [alAvanzar]: parte hecha de 0 a 1, o `null` mientras carga.
  Future<Pixeles?> crear(String encargo,
      {required int ancho, required int alto, required int semilla,
      Pixeles? referencia, void Function(double? parte)? alAvanzar});
  void parar();
}
