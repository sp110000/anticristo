# hayro-font 0.6.0, con un añadido

Copia de https://crates.io/crates/hayro-font/0.6.0 (Apache-2.0 o MIT). Añade
`OutlineGlyph::is_bold`: la original no dice si una letra Type1 o estándar va en
negrita, y de ahí salen los títulos de los documentos. Lo añadido lleva `[LILI]` y
está en `src/negrita.rs`.

Para actualizar: copiar la versión nueva encima, repetir lo marcado con `[LILI]` y pasar
`cargo test` y `test/documentos/lector_pdf_test.dart`.
