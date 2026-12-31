// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// De las letras colocadas de una página a sus palabras: texto, caja, cuerpo y
// negrita. Es lo que espera `pdf_maquetacion.dart`, que reconstruye columnas,
// tablas y títulos.

use std::collections::HashMap;

use hayro::hayro_interpret::font::{Glyph, GlyphRun};
use hayro::hayro_interpret::{
    interpret_page, BlendMode, ClipPath, Context, Device, DrawMode, DrawProps, Image,
    ImageDrawProps, InterpreterCache, InterpreterSettings, SoftMask,
};
use hayro_cmap::{BfString, WritingMode};
use hayro_syntax::page::Page;
use hayro_syntax::Pdf;
use kurbo::{Affine, BezPath, Point, Rect};

/// Las coordenadas de una letra van en milésimas del cuerpo.
const EM: f64 = 1000.0;
/// Hueco entre letras, en cuerpos, a partir del cual empieza otra palabra.
const HUECO: f64 = 0.2;

pub struct Palabra {
    pub texto: String,
    pub caja: Rect,
    pub cuerpo: f64,
    pub negrita: bool,
}

pub struct Pagina {
    pub ancho: f32,
    pub alto: f32,
    pub palabras: Vec<Palabra>,
}

impl Pagina {
    /// ancho, alto (f32), palabras y bytes de texto (u32); por palabra x, y,
    /// ancho, alto, cuerpo, negrita (f32); y los textos separados por `\n`,
    /// rellenos hasta múltiplo de 4. Todo little-endian.
    pub fn escribe(&self, out: &mut Vec<u8>) {
        let texto = self.palabras.iter().map(|p| p.texto.as_str()).collect::<Vec<_>>().join("\n");
        let mut f = |v: f32| out.extend(v.to_le_bytes());
        f(self.ancho);
        f(self.alto);
        out.extend((self.palabras.len() as u32).to_le_bytes());
        out.extend((texto.len() as u32).to_le_bytes());
        for p in &self.palabras {
            let c = p.caja;
            for v in [c.x0, c.y0, c.width(), c.height(), p.cuerpo, p.negrita as u8 as f64] {
                out.extend((v as f32).to_le_bytes());
            }
        }
        out.extend(texto.as_bytes());
        while out.len() % 4 != 0 {
            out.push(0);
        }
    }
}

pub fn de_pagina<'a>(pdf: &'a Pdf, p: &Page<'a>, cache: &InterpreterCache<'a>) -> Pagina {
    let (ancho, alto) = p.render_dimensions();
    let ini = Affine::new(p.initial_transform(true).as_coeffs());
    let marco = Rect::new(0.0, 0.0, ancho as f64, alto as f64);
    let mut ctx = Context::new(ini, marco, cache, pdf.xref(), InterpreterSettings::default());
    let mut r = Recolector::default();
    interpret_page(p, &mut ctx, &mut r);
    r.cierra();
    Pagina { ancho, alto, palabras: r.palabras }
}

/// Una letra sin girar: su caja va en ejes que siguen el renglón.
struct Letra {
    texto: String,
    izq: f64,
    der: f64,
}

#[derive(Default)]
struct Recolector {
    palabras: Vec<Palabra>,
    letras: Vec<Letra>,
    /// En los mismos ejes que las letras.
    caja: Rect,
    /// Inclinación del renglón, en radianes (hojas apaisadas, sellos laterales).
    giro: f64,
    cuerpo: f64,
    negritas: usize,
    /// Letras ya puestas, por casilla: la negrita simulada repite la letra.
    vistas: HashMap<(i32, i32), Vec<(String, f64, f64)>>,
}

/// Árabe, hebreo y los demás alfabetos que se escriben de derecha a izquierda.
fn al_reves(s: &str) -> bool {
    s.chars().any(|c| {
        matches!(c as u32, 0x590..=0x8FF | 0xFB1D..=0xFDFF | 0xFE70..=0xFEFC | 0x10800..=0x10FFF | 0x1E800..=0x1EFFF)
            && !c.is_numeric()
    })
}

/// Vocal o acento que va sobre la letra anterior.
fn marca(s: &str) -> bool {
    s.chars().all(|c| {
        matches!(c as u32, 0x300..=0x36F | 0x591..=0x5C7 | 0x610..=0x61A | 0x64B..=0x65F | 0x670 | 0x6D6..=0x6ED)
    })
}

/// Texto de una palabra en orden de lectura. Muchos PDF guardan el árabe y el
/// hebreo en el orden en que se ve, de izquierda a derecha.
fn en_orden(l: &[Letra]) -> String {
    let directo = || l.iter().map(|x| x.texto.as_str()).collect::<String>();
    let base: Vec<_> = l.iter().filter(|x| !marca(&x.texto)).collect();
    let visual = base.len() > 1 && base[0].izq < base[base.len() - 1].izq;
    if !visual || !l.iter().any(|x| al_reves(&x.texto)) {
        return directo();
    }
    // Grupos (letra con sus marcas); las cifras y el latín se leen al derecho.
    let mut grupos: Vec<(bool, String)> = vec![];
    for x in l {
        let latino = !al_reves(&x.texto) && x.texto.chars().all(char::is_alphanumeric);
        match grupos.last_mut() {
            Some(g) if marca(&x.texto) || (latino && g.0) => g.1.push_str(&x.texto),
            _ => grupos.push((latino, x.texto.clone())),
        }
    }
    grupos.iter().rev().map(|g| g.1.as_str()).collect()
}

impl Recolector {
    fn cierra(&mut self) {
        let letras = std::mem::take(&mut self.letras);
        let negritas = std::mem::take(&mut self.negritas);
        if letras.is_empty() {
            return;
        }
        let texto: String = en_orden(&letras).chars().filter(|c| !c.is_control() && !c.is_whitespace()).collect();
        // Sin ninguna letra conocida no hay nada que leer: si toda la página es
        // así, se trata como escaneada y la lee el lector de imágenes.
        if texto.chars().all(|c| c == '\u{FFFD}') {
            return;
        }
        self.palabras.push(Palabra {
            texto,
            caja: Affine::rotate(self.giro).transform_rect_bbox(self.caja),
            cuerpo: self.cuerpo,
            negrita: negritas * 2 > letras.len(),
        });
    }

    fn repetida(&mut self, s: &str, c: Rect, cuerpo: f64) -> bool {
        let k = ((c.x0 / 4.0) as i32, (c.y0 / 4.0) as i32);
        let tol = cuerpo * 0.12;
        for dx in -1..=1 {
            for dy in -1..=1 {
                if let Some(v) = self.vistas.get(&(k.0 + dx, k.1 + dy)) {
                    if v.iter().any(|(t, x, y)| t == s && (x - c.x0).abs() < tol && (y - c.y0).abs() < tol) {
                        return true;
                    }
                }
            }
        }
        self.vistas.entry(k).or_default().push((s.to_owned(), c.x0, c.y0));
        false
    }

    fn sigue(&self, s: &str, c: Rect, cuerpo: f64, em: f64) -> bool {
        let Some(u) = self.letras.last() else { return true };
        let salto = ((c.y0 + c.y1) - (self.caja.y0 + self.caja.y1)).abs();
        if salto > (cuerpo * 0.8).max(1.0) {
            return false;
        }
        let rtl = al_reves(s) || al_reves(&u.texto) || marca(s);
        let (derecha, izquierda) = (c.x0 - u.der, u.izq - c.x1);
        derecha <= em * HUECO && (izquierda <= em * HUECO && rtl || derecha > -em * 1.5)
    }

    /// `em`: lo que mide el cuerpo a lo largo del renglón (la letra estirada o
    /// estrecha no mide lo mismo que a lo alto).
    fn letra(&mut self, s: String, c: Rect, (cuerpo, em): (f64, f64), negrita: bool, giro: f64) {
        if giro != self.giro {
            self.cierra();
            self.giro = giro;
        }
        if s.chars().all(|c| c.is_whitespace() || c.is_control()) {
            return self.cierra();
        }
        if self.repetida(&s, c, cuerpo) {
            return;
        }
        if !self.sigue(&s, c, cuerpo, em) {
            self.cierra();
        }
        if self.letras.is_empty() {
            self.caja = c;
            self.cuerpo = cuerpo;
        }
        self.caja = self.caja.union(c);
        self.negritas += negrita as usize;
        self.letras.push(Letra { texto: s, izq: c.x0, der: c.x1 });
    }
}

impl Device<'_> for Recolector {
    fn draw_glyph_run(&mut self, run: &GlyphRun<'_, '_>, props: DrawProps<'_>, _: &DrawMode) {
        for g in run.glyphs() {
            let t = props.transform * g.transform();
            let k = t.as_coeffs();
            let cuerpo = k[2].hypot(k[3]) * EM;
            if !cuerpo.is_finite() || cuerpo <= 0.0 {
                continue;
            }
            let (avance, negrita) = match &**g {
                Glyph::Outline(o) => (o.advance_width().unwrap_or(500.0), o.is_bold()),
                Glyph::Type3(o) => (o.advance_width().unwrap_or(500.0), false),
            };
            let s = match g.as_unicode() {
                Some(BfString::Char(c)) => c.to_string(),
                Some(BfString::String(s)) => s,
                // Sin tabla de letras, los visores toman el código tal cual.
                None => match g.char_code() {
                    c @ (0x20..=0x7E | 0xA1..=0xFF) => (c as u8 as char).to_string(),
                    _ => '\u{FFFD}'.to_string(),
                },
            };
            // En centésimas de radián; lo casi horizontal cuenta como horizontal.
            let vertical = run.writing_mode() == WritingMode::Vertical;
            let (dx, dy) = if vertical { (-k[2], -k[3]) } else { (k[0], k[1]) };
            let giro = (dy.atan2(dx) * 100.0).round() / 100.0;
            let giro = if giro.abs() < 0.03 { 0.0 } else { giro };
            let t = Affine::rotate(-giro) * t;
            let ancho = if vertical { EM } else { avance as f64 };
            let (a, b) = (t * Point::new(0.0, -200.0), t * Point::new(ancho, 800.0));
            self.letra(s, Rect::from_points(a, b), (cuerpo, dx.hypot(dy) * EM), negrita, giro);
        }
    }

    fn draw_path(&mut self, _: &BezPath, _: DrawProps<'_>, _: &DrawMode) {}
    fn push_clip_path(&mut self, _: &ClipPath) {}
    fn push_transparency_group(
        &mut self,
        _: f32,
        _: Option<SoftMask<'_>>,
        _: BlendMode,
        _: bool,
        _: bool,
    ) {
    }
    fn draw_image(&mut self, _: Image<'_, '_>, _: ImageDrawProps<'_>) {}
    fn pop_clip(&mut self) {}
    fn pop_transparency_group(&mut self) {}
}

#[cfg(test)]
mod pruebas {
    use super::*;

    /// Letras de 10 puntos colocadas una junto a otra a partir de `x`.
    fn pon(r: &mut Recolector, letras: &[&str], mut x: f64, paso: f64) {
        for s in letras {
            r.letra(s.to_string(), Rect::new(x, 0.0, x + 5.0, 10.0), (10.0, 10.0), false, 0.0);
            x += paso;
        }
    }

    fn textos(mut r: Recolector) -> Vec<String> {
        r.cierra();
        r.palabras.into_iter().map(|p| p.texto).collect()
    }

    #[test]
    fn separa_por_hueco_y_por_espacio() {
        let mut r = Recolector::default();
        pon(&mut r, &["s", "o", "l", " ", "y"], 0.0, 5.0);
        pon(&mut r, &["m", "a", "r"], 40.0, 5.0);
        assert_eq!(textos(r), ["sol", "y", "mar"]);
    }

    #[test]
    fn el_hebreo_sale_en_orden_de_lectura_se_guarde_como_se_guarde() {
        let logico = ["ש", "ל", "ו", "ם"];
        let mut a = Recolector::default();
        pon(&mut a, &logico, 100.0, -5.0);
        assert_eq!(textos(a), ["שלום"]);
        let visual: Vec<_> = logico.iter().rev().copied().collect();
        let mut b = Recolector::default();
        pon(&mut b, &visual, 100.0, 5.0);
        assert_eq!(textos(b), ["שלום"]);
    }

    #[test]
    fn la_negrita_simulada_no_duplica() {
        let mut r = Recolector::default();
        for d in [0.0, 0.3] {
            pon(&mut r, &["s", "í"], d, 5.0);
        }
        assert_eq!(textos(r), ["sí"]);
    }

    #[test]
    fn sin_letras_conocidas_no_hay_palabra() {
        let mut r = Recolector::default();
        pon(&mut r, &["\u{FFFD}", "\u{FFFD}"], 0.0, 5.0);
        assert!(textos(r).is_empty());
    }
}
