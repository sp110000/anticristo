//! [LILI] Whether a font is bold, for text extraction. Not part of hayro-font.

use crate::strip_subset_prefix;
use hayro_syntax::object::dict::keys::{BASE_FONT, FLAGS, FONT_DESC, FONT_WEIGHT};
use hayro_syntax::object::{Dict, Name};

const FORCE_BOLD: u32 = 1 << 18;

/// `dict` is the font dictionary; `desc`, the descriptor of its descendant if any.
pub(crate) fn is_bold(dict: &Dict<'_>, desc: Option<&Dict<'_>>) -> bool {
    let own = dict.get::<Dict<'_>>(FONT_DESC);
    let by_desc = desc.or(own.as_ref()).is_some_and(|d| {
        d.get::<f32>(FONT_WEIGHT).is_some_and(|w| w >= 600.0)
            || d.get::<u32>(FLAGS).is_some_and(|f| f & FORCE_BOLD != 0)
    });
    by_desc
        || dict
            .get::<Name<'_>>(BASE_FONT)
            .is_some_and(|n| bold_name(strip_subset_prefix(n.as_str())))
}

fn bold_name(n: &str) -> bool {
    let n = n.to_ascii_lowercase();
    ["bold", "black", "heavy", "semib", "demi"].iter().any(|k| n.contains(k))
        // Computer Modern (LaTeX) and the Nimbus substitutes.
        || ["cmbx", "cmssbx", "ecbx", "sfbx", "cmb1"].iter().any(|k| n.starts_with(k))
        || n.ends_with("-medi")
        || n.ends_with("-mediital")
}

