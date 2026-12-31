// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Cara en C del núcleo de Rust. Con ella el enlazador de cada plataforma produce
// la librería y se empaqueta igual que las demás, sin configurar Rust para cada una.
#include "lili_pdf.h"

#ifdef LILI_PDF_RUST
int32_t lpr_lee(const uint8_t*, size_t, const int32_t*, uint8_t**, size_t*);
int32_t lpr_pinta(const uint8_t*, size_t, int32_t, float, uint8_t**, size_t*);
int32_t lpr_paginas(const uint8_t*, size_t);
void lpr_suelta(uint8_t*, size_t);

int32_t lili_pdf_version(void) { return 1; }
int32_t lili_pdf_lee(const uint8_t* d, size_t n, int32_t* a, uint8_t** s, size_t* t) {
  return lpr_lee(d, n, a, s, t);
}
int32_t lili_pdf_pinta(const uint8_t* d, size_t n, int32_t p, float e, uint8_t** s, size_t* t) {
  return lpr_pinta(d, n, p, e, s, t);
}
int32_t lili_pdf_paginas(const uint8_t* d, size_t n) { return lpr_paginas(d, n); }
void lili_pdf_suelta(uint8_t* p, size_t n) { lpr_suelta(p, n); }
#else
int32_t lili_pdf_version(void) { return 0; }
int32_t lili_pdf_lee(const uint8_t* d, size_t n, int32_t* a, uint8_t** s, size_t* t) {
  (void)d; (void)n; (void)a; (void)s; (void)t;
  return 3;
}
int32_t lili_pdf_pinta(const uint8_t* d, size_t n, int32_t p, float e, uint8_t** s, size_t* t) {
  (void)d; (void)n; (void)p; (void)e; (void)s; (void)t;
  return 3;
}
int32_t lili_pdf_paginas(const uint8_t* d, size_t n) { (void)d; (void)n; return -3; }
void lili_pdf_suelta(uint8_t* p, size_t n) { (void)p; (void)n; }
#endif
