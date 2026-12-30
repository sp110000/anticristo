# 31 · Crear y retocar imágenes

Un texto se convierte en una imagen, o una foto se retoca con una frase. Todo en
el equipo: la única red es la descarga del modelo, una vez. Está en Ajustes →
Imágenes, y solo aparece donde la app lleva el motor.

## Qué modelo y por qué

| Modelo | Pesos | Licencia | Decisión |
|---|---|---|---|
| Qwen-Image-3.5 (30-12-2026) | No publicados: solo API de Alibaba | — | No se puede ejecutar en local. Usarlo sería enviar el texto y las fotos fuera |
| Qwen-Image-2.1 y Turbo | Sí | De investigación, sin uso comercial | No, por la licencia |
| Qwen-Image y -2512 | Sí, 20 B | Apache 2.0 | Demasiado grande para un equipo normal |
| Z-Image-Turbo | Sí, 6 B | Apache 2.0 | Alternativa; no retoca |
| **FLUX.2 klein 4B** | Sí, 4 B | Apache 2.0 | **Elegido**: crea y retoca, en 4 pasos |

Son tres ficheros, 5,1 GB, con revisión y SHA-256 fijos en
`lib/services/imagenes/modelo_imagen.dart`. Si Alibaba publica los pesos de
Qwen-Image-3.5 con licencia libre, entrar es cambiar esas tres fichas: el motor ya
admite la familia Qwen-Image. Habría que medirlo antes.

## Cómo está hecho

- `packages/vierordt_llm/src/imagen.h/.cpp`: interfaz C (`vimg_*`) sobre
  [stable-diffusion.cpp](https://github.com/leejet/stable-diffusion.cpp), en una
  librería aparte, `vierordt_imagen`.
- **Un solo ggml.** Usa el de llama.cpp, no el suyo: las mismas variantes de CPU y
  el mismo permiso de GPU que el chat. Pide nombres de tensor de 160 bytes, así que
  `GGML_MAX_NAME` se define para todo el árbol cuando se compila con imágenes.
- **Opcional al compilar:** `VLLM_IMAGENES=1`. Trae el código con `FetchContent` a
  un commit fijo; no se copia al repositorio porque son 140 MB de vocabularios.
- ⚠️ ggml se prepara antes con `vllm_gpu_info()`. Si no, stable-diffusion.cpp
  carga todos los módulos que encuentre, también el de GPU sin permiso.
- `packages/vierordt_llm/lib/imagen.dart`: `MotorImagen`, en su isolate.
- `lib/services/imagenes/`: descarga, reserva del modelo y conversión de píxeles.
- Antes de dibujar se suelta el modelo del chat, y mientras dura nadie más lo usa.
- No se guarda nada solo. Junto a cada imagen pone que está creada con IA.

## Medidas

Solo CPU: 4 núcleos de un Xeon a 2,3 GHz, el 30-12-2026, una vez cada una.

| Imagen | Crear | Retocar |
|---|---|---|
| 256×256 | 107 s | 132 s |
| 512×512 (por defecto) | 224 s | 432 s |

Memoria a 512: hasta 2,3 GB propios y 3,6 GB contando los ficheros del modelo,
que se leen del disco sin copiarlos y el sistema puede soltar. El encargo iba en
español y salió lo pedido: un coche rojo, y al retocarlo el mismo coche en azul.

Para repetirlas:

```bash
VLLM_IMAGENES=1 cmake -S packages/vierordt_llm/src -B build-img -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build-img --target vierordt_llm
# Reúne en una carpeta las .so de build-img y build-img/bin, y los tres ficheros
# del modelo con los nombres que lee la prueba.
cd packages/vierordt_llm
VIERORDT_LLM_LIB=<carpeta>/libvierordt_llm.so LD_LIBRARY_PATH=<carpeta> \
  VIERORDT_IMAGEN_DIR=<modelos> VIERORDT_IMAGEN_LADO=256 flutter test test/imagen_e2e_test.dart
```

## Lo que falta

- **GPU:** con Vulkan debería bajar de minutos a segundos. Sin probar.
- Windows: compila en la CI (`52762552461`), sin probar en un equipo. macOS, Android e iOS: sin motor de imágenes.
- Navegador: no. El modelo no cabe en los 4 GB de una pestaña.
- Un escritorio de verdad. La app entera de Linux está probada con el modelo real en una pantalla virtual (512×512, ventana sin bloquearse).
