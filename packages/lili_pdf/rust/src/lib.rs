// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Entrada en C del lector de PDF. Todo son llamadas sueltas: entra el PDF
// entero, sale un bloque de memoria que se devuelve con `lpr_suelta`. Cada una
// corre en un hilo propio con pila amplia (un PDF puede anidar mucho) y ningún
// `panic` sale de aquí.

pub mod palabras;

use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::atomic::{AtomicI32, Ordering};

use hayro::hayro_interpret::InterpreterSettings;
use hayro::vello_cpu::color::palette::css::WHITE;
use hayro_syntax::{LoadPdfError, Pdf};

pub const CORRECTO: i32 = 0;
pub const ILEGIBLE: i32 = 1;
pub const CON_CLAVE: i32 = 2;
pub const FALLO: i32 = 3;

const PILA: usize = 32 << 20;
/// Lado máximo de una página dibujada, en píxeles.
const LADO: f32 = 6000.0;

fn abre(b: &[u8]) -> Result<Pdf, i32> {
    Pdf::new(b.to_vec()).map_err(|e| match e {
        LoadPdfError::Decryption(_) => CON_CLAVE,
        _ => ILEGIBLE,
    })
}

/// Las palabras de todas las páginas. `avance(hechas, total)` tras cada una.
pub fn lee(b: &[u8], avance: impl Fn(usize, usize)) -> Result<Vec<u8>, i32> {
    let pdf = abre(b)?;
    let paginas = pdf.pages();
    let cache = hayro::hayro_interpret::InterpreterCache::new();
    let mut out = (paginas.len() as u32).to_le_bytes().to_vec();
    avance(0, paginas.len());
    for (i, p) in paginas.iter().enumerate() {
        palabras::de_pagina(&pdf, p, &cache).escribe(&mut out);
        avance(i + 1, paginas.len());
    }
    Ok(out)
}

/// Una página como PNG sobre blanco.
pub fn pinta(b: &[u8], pagina: usize, escala: f32) -> Result<Vec<u8>, i32> {
    let pdf = abre(b)?;
    let p = pdf.pages().get(pagina).ok_or(ILEGIBLE)?;
    let (w, h) = p.render_dimensions();
    let e = escala.min(LADO / w.max(h).max(1.0)).max(0.01);
    let ajustes = hayro::PixmapSettings { x_scale: e, y_scale: e, bg_color: WHITE };
    hayro::render(
        p,
        &hayro::RenderCache::new(),
        &InterpreterSettings::default(),
        &hayro::RenderSettings::default(),
        &ajustes,
    )
    .into_png()
    .map_err(|_| FALLO)
}

unsafe fn corre(
    datos: *const u8,
    n: usize,
    salida: *mut *mut u8,
    tam: *mut usize,
    f: impl FnOnce(&[u8]) -> Result<Vec<u8>, i32> + Send,
) -> i32 {
    if datos.is_null() || salida.is_null() || tam.is_null() {
        return FALLO;
    }
    let b = std::slice::from_raw_parts(datos, n);
    let r = std::thread::scope(|s| {
        std::thread::Builder::new()
            .stack_size(PILA)
            .spawn_scoped(s, || catch_unwind(AssertUnwindSafe(|| f(b))).unwrap_or(Err(FALLO)))
            .map_err(|_| FALLO)
            .and_then(|h| h.join().unwrap_or(Err(FALLO)))
    });
    match r {
        Ok(v) => {
            let v = v.into_boxed_slice();
            *tam = v.len();
            *salida = Box::into_raw(v) as *mut u8;
            CORRECTO
        }
        Err(e) => e,
    }
}

/// `avance`: dos enteros (páginas hechas y total) que se pueden mirar desde otro
/// hilo, o nulo.
///
/// # Safety
/// `datos` debe tener `n` bytes; `salida` y `tam`, sitio para un valor.
#[no_mangle]
pub unsafe extern "C" fn lpr_lee(
    datos: *const u8,
    n: usize,
    avance: *const i32,
    salida: *mut *mut u8,
    tam: *mut usize,
) -> i32 {
    let av = (!avance.is_null()).then(|| std::slice::from_raw_parts(avance as *const AtomicI32, 2));
    corre(datos, n, salida, tam, |b| {
        lee(b, |h, t| {
            if let Some(a) = av {
                a[1].store(t as i32, Ordering::Relaxed);
                a[0].store(h as i32, Ordering::Relaxed);
            }
        })
    })
}

/// Número de páginas, o el error en negativo.
///
/// # Safety
/// `datos` debe tener `n` bytes.
#[no_mangle]
pub unsafe extern "C" fn lpr_paginas(datos: *const u8, n: usize) -> i32 {
    let (mut p, mut t) = (std::ptr::null_mut(), 0);
    let r = corre(datos, n, &mut p, &mut t, |b| Ok((abre(b)?.pages().len() as i32).to_le_bytes().to_vec()));
    if r != CORRECTO {
        return -r;
    }
    let v = i32::from_le_bytes(std::slice::from_raw_parts(p, t).try_into().unwrap_or_default());
    lpr_suelta(p, t);
    v
}

/// # Safety
/// Como [`lpr_lee`].
#[no_mangle]
pub unsafe extern "C" fn lpr_pinta(
    datos: *const u8,
    n: usize,
    pagina: i32,
    escala: f32,
    salida: *mut *mut u8,
    tam: *mut usize,
) -> i32 {
    corre(datos, n, salida, tam, |b| pinta(b, usize::try_from(pagina).map_err(|_| ILEGIBLE)?, escala))
}

/// # Safety
/// `p` y `n` deben venir de una de las funciones anteriores, una sola vez.
#[no_mangle]
pub unsafe extern "C" fn lpr_suelta(p: *mut u8, n: usize) {
    if !p.is_null() {
        drop(Box::from_raw(std::ptr::slice_from_raw_parts_mut(p, n)));
    }
}
