// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Crear y retocar imágenes: interfaz C estable sobre stable-diffusion.cpp.
// Va en una librería aparte (`vierordt_imagen`), que solo se abre si la persona
// lo usa, y comparte con el chat el mismo ggml: las mismas variantes de CPU, el
// mismo permiso de GPU y una sola copia en memoria.
#ifndef VIERORDT_IMAGEN_H
#define VIERORDT_IMAGEN_H

#include <stdint.h>

#if defined(_WIN32)
#define VIMG_API __declspec(dllexport)
#else
#define VIMG_API __attribute__((visibility("default")))
#endif

#define VIMG_ABI_VERSION 1

#ifdef __cplusplus
extern "C" {
#endif

typedef struct vimg_model vimg_model;

VIMG_API int32_t vimg_abi_version(void);

// Comprueba los ficheros y prepara el motor. Los backends de ggml ya tienen que
// estar cargados: llama antes a vllm_llama_build(). NULL si falla (motivo en err).
VIMG_API vimg_model *vimg_load(const char *difusion, const char *texto, const char *vae,
                               int32_t hilos, char *err, int32_t err_len);

typedef struct {
  int32_t ancho, alto;
  int32_t pasos;
  int64_t semilla;
  // Imagen que hay que retocar, RGB de 8 bits. NULL para crear desde cero.
  const uint8_t *referencia;
  int32_t ref_ancho, ref_alto;
} vimg_params;

// 0 y RGB en *rgb (de ancho*alto*3, se libera con vimg_free_rgb); 1 si se ha
// parado con vimg_stop; negativo si falla, con el motivo en err.
VIMG_API int32_t vimg_generate(vimg_model *m, const char *encargo, const vimg_params *p,
                               uint8_t **rgb, int32_t *ancho, int32_t *alto, char *err, int32_t err_len);

// Desde cualquier hilo. Pasos hechos y totales; totales = 0 mientras carga.
VIMG_API void vimg_progress(const vimg_model *m, int32_t *hechos, int32_t *total);
VIMG_API void vimg_stop(vimg_model *m);

VIMG_API void vimg_free_rgb(uint8_t *rgb);
VIMG_API void vimg_free(vimg_model *m);

#ifdef __cplusplus
}
#endif
#endif
