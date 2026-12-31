# lili_pdf

Lector de PDF de LILI: las palabras de cada página con su posición, cuerpo y negrita, y la
página dibujada en PNG. Núcleo en Rust sobre [hayro](https://github.com/LaurenzV/hayro)
(MIT o Apache 2.0), enlazado dentro de una librería C para que se empaquete como las demás.

- `rust/src/palabras.rs`: de letras a palabras. `rust/src/lib.rs`: entrada en C.
- `rust/vendor/hayro-font`: copia con un añadido, ver su `LILI.md`.
- `src/`: librería C y CMake. `lib/lili_pdf.dart`: API en Dart.

```bash
cargo test --release --lib --manifest-path rust/Cargo.toml
cmake -S src -B /tmp/pdf -DCMAKE_BUILD_TYPE=Release && cmake --build /tmp/pdf
# Desde la raíz del repositorio:
LILI_PDF_LIB=/tmp/pdf/liblili_pdf.so flutter test test/documentos/lector_pdf_test.dart
```

Medir con otros PDF: `cargo run --release --example leer entrada.pdf salida.json`.
Cómo se eligió y cifras: `docs/33-rendimiento.md`.
