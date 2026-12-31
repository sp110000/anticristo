// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lector de PDF de LILI. Entra el PDF entero, sale un bloque de memoria que se
// devuelve con lili_pdf_suelta. Formato de las palabras: rust/src/palabras.rs.
#pragma once
#include <stddef.h>
#include <stdint.h>

#ifdef _WIN32
#define LILI_PDF_API __declspec(dllexport)
#else
#define LILI_PDF_API __attribute__((visibility("default")))
#endif

// 0: librería compilada sin Rust (no lee). Si no, la versión del formato.
LILI_PDF_API int32_t lili_pdf_version(void);

// 0 correcto, 1 ilegible, 2 pide contraseña, 3 fallo interno.
// `avance`: páginas hechas y total, o NULL.
LILI_PDF_API int32_t lili_pdf_lee(const uint8_t* datos, size_t n, int32_t* avance,
                                  uint8_t** salida, size_t* tam);

// Número de páginas, o el error en negativo.
LILI_PDF_API int32_t lili_pdf_paginas(const uint8_t* datos, size_t n);

// Una página (desde 0) en PNG. `escala` 1 = 72 puntos por pulgada.
LILI_PDF_API int32_t lili_pdf_pinta(const uint8_t* datos, size_t n, int32_t pagina,
                                    float escala, uint8_t** salida, size_t* tam);

LILI_PDF_API void lili_pdf_suelta(uint8_t* p, size_t n);
