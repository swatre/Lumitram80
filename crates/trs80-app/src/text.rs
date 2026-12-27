//! Texte écrit avec les caractères du TRS-80.

use trs80_core::video::{glyph, CHAR_H, CHAR_W, COLS};

use crate::layout::Rect;
use crate::scale::Axis;

/// Bloc graphique plein.
pub const FULL_BLOCK: char = '\u{BF}';
/// Bande horizontale au milieu de la cellule.
pub const MIDDLE_BLOCK: char = '\u{8C}';

/// La machine n'a pas d'accents : la capitale simple, ou le caractère tel quel.
pub fn without_accent(c: char) -> char {
    match c {
        'à' | 'â' | 'ä' | 'À' | 'Â' | 'Ä' => 'A',
        'ç' | 'Ç' => 'C',
        'é' | 'è' | 'ê' | 'ë' | 'É' | 'È' | 'Ê' | 'Ë' => 'E',
        'î' | 'ï' | 'Î' | 'Ï' => 'I',
        'ô' | 'ö' | 'Ô' | 'Ö' => 'O',
        'ù' | 'û' | 'ü' | 'Ù' | 'Û' | 'Ü' => 'U',
        '’' => '\'',
        _ => c,
    }
}

/// Codes TRS-80 d'un texte : capitales sans accents, `?` pour ce qui n'existe
/// pas. Les caractères 0x80 à 0xBF sont les blocs graphiques.
pub fn codes(text: &str) -> impl Iterator<Item = u8> + '_ {
    text.chars().map(|c| match without_accent(c) {
        '\u{80}'..='\u{BF}' => c as u8,
        // À la place des crochets, le TRS-80 a des flèches.
        '[' => b'(',
        '\\' => b'/',
        ']' => b')',
        c => match c.to_ascii_uppercase() {
            upper @ ' '..='_' => upper as u8,
            _ => b'?',
        },
    })
}

/// Écrit un texte sur une rangée d'un écran de 64 colonnes. Ce qui dépasse est
/// coupé.
pub fn write_row(screen: &mut [u8], row: usize, text: &str) {
    let cells = screen[row * COLS..].iter_mut().take(COLS);
    cells.zip(codes(text)).for_each(|(cell, code)| *cell = code);
}

/// Dessine un texte dans une image d'un octet par point.
fn draw(target: &mut [f32], width: usize, x: usize, y: usize, text: &str, level: f32) {
    for (index, code) in codes(text).enumerate() {
        let left = x + index * CHAR_W;
        if left + CHAR_W > width {
            break;
        }
        for (row, bits) in glyph(code).into_iter().enumerate().take(CHAR_H) {
            for column in (0..CHAR_W).filter(|c| bits >> (CHAR_W - 1 - c) & 1 != 0) {
                target[(y + row) * width + left + column] = level;
            }
        }
    }
}

/// Zone de texte, dessinée point par point puis agrandie.
pub struct Block {
    width: usize,
    height: usize,
    dots: Vec<f32>,
}

impl Block {
    pub fn new(width: usize, height: usize) -> Self {
        Self {
            width,
            height,
            dots: vec![0.0; width * height],
        }
    }

    /// Ce qui dépasse est coupé.
    pub fn write(&mut self, x: usize, y: usize, text: &str, level: f32) {
        if y + CHAR_H <= self.height {
            draw(&mut self.dots, self.width, x, y, text, level);
        }
    }

    pub fn draw(
        &self,
        frame: &mut [u32],
        frame_width: usize,
        frame_height: usize,
        place: Rect,
        color: [f32; 3],
        background: f32,
    ) {
        let left = (place.x as usize).min(frame_width);
        let top = (place.y as usize).min(frame_height);
        let count = (place.w as usize).min(frame_width - left);
        let height = (place.h as usize).min(frame_height - top);
        let columns = Axis::area(count, 0.0, place.w / self.width as f32, self.width);
        let rows = Axis::area(height, 0.0, place.h / self.height as f32, self.height);
        for row in 0..height {
            let mut line = vec![0.0; self.width];
            for (source, weight) in rows.span(row) {
                line.iter_mut()
                    .zip(&self.dots[source * self.width..])
                    .for_each(|(l, d)| *l += d * weight);
            }
            let start = (top + row) * frame_width + left;
            for (pixel, level) in frame[start..start + count]
                .iter_mut()
                .zip(columns.samples(&line))
            {
                let [r, g, b] = color.map(|c| (background + level * (c * 0.9 - background)) as u32);
                *pixel = r << 16 | g << 8 | b;
            }
        }
    }
}
