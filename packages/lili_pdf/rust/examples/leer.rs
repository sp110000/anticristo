// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Para medir y depurar: cargo run --release --example leer entrada.pdf salida.json
use std::fmt::Write;
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let b = std::fs::read(&a[1]).unwrap();
    let t = std::time::Instant::now();
    let r = match lili_pdf_nucleo::lee(&b, |_, _| {}) {
        Ok(r) => r,
        Err(e) => {
            println!("ERR {e}");
            std::process::exit(2)
        }
    };
    let ms = t.elapsed().as_secs_f64() * 1e3;
    let f = |i: usize| f32::from_le_bytes(r[i..i + 4].try_into().unwrap());
    let u = |i: usize| u32::from_le_bytes(r[i..i + 4].try_into().unwrap()) as usize;
    let (mut o, mut i, mut total) = (String::from("["), 4, 0);
    for p in 0..u(0) {
        let (n, m) = (u(i + 8), u(i + 12));
        let _ = write!(o, "{}{{\"w\":{},\"h\":{},\"p\":[", if p > 0 { "," } else { "" }, f(i), f(i + 4));
        i += 16;
        let texto = std::str::from_utf8(&r[i + n * 24..i + n * 24 + m]).unwrap();
        for (k, w) in texto.split('\n').take(n).enumerate() {
            let q = |j: usize| f(i + k * 24 + j * 4);
            let w = w.replace('\\', "\\\\").replace('"', "\\\"");
            let _ = write!(o, "{}[\"{w}\",{:.2},{:.2},{:.2},{:.2},{:.2},{}]", if k > 0 { "," } else { "" }, q(0), q(1), q(2), q(3), q(4), q(5));
        }
        o.push_str("]}");
        i += (n * 24 + m).next_multiple_of(4);
        total += n;
    }
    o.push(']');
    println!("OK {ms:.2} {} {total}", u(0));
    std::fs::write(&a[2], o).unwrap();
}
