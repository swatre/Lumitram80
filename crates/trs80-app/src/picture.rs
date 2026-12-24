//! Photos intégrées, décodées une fois puis adaptées à la taille de la fenêtre.

use std::io::Cursor;

use crate::layout::{Rect, View};
use crate::scale::Axis;

const FILE: &[u8] = include_bytes!("../../../assets/accueil.png");

#[derive(Clone)]
pub struct Picture {
    width: usize,
    height: usize,
    /// Rouge, vert, bleu.
    data: Vec<u8>,
}

impl Picture {
    pub fn load() -> Self {
        Self::decode(FILE)
    }

    pub fn decode(file: &'static [u8]) -> Self {
        let mut reader = png::Decoder::new(Cursor::new(file))
            .read_info()
            .expect("image intégrée");
        let mut data = vec![0; reader.output_buffer_size().expect("image intégrée")];
        let info = reader.next_frame(&mut data).expect("image intégrée");
        assert_eq!(
            info.color_type,
            png::ColorType::Rgb,
            "image intégrée sans transparence"
        );
        Self {
            width: info.width as usize,
            height: info.height as usize,
            data,
        }
    }

    pub fn bounds(&self) -> Rect {
        Rect::new(0.0, 0.0, self.width as f32, self.height as f32)
    }

    /// Copie une zone d'une photo de même taille, en fondu sur les bords.
    pub fn blend(&mut self, other: &Self, area: Rect, feather: f32) {
        let right = area.x + area.w - 1.0;
        let bottom = area.y + area.h - 1.0;
        for y in area.y as usize..=bottom as usize {
            for x in area.x as usize..=right as usize {
                let (fx, fy) = (x as f32, y as f32);
                let edge = (fx - area.x)
                    .min(right - fx)
                    .min(fy - area.y)
                    .min(bottom - fy);
                let part = ((edge + 1.0) / feather).min(1.0);
                let start = (y * self.width + x) * 3;
                let source = &other.data[start..start + 3];
                for (to, from) in self.data[start..start + 3].iter_mut().zip(source) {
                    let mixed = f32::from(*to) + (f32::from(*from) - f32::from(*to)) * part;
                    *to = (mixed + 0.5) as u8;
                }
            }
        }
    }

    /// Fenêtre complète, bords noirs compris.
    pub fn scaled(&self, view: &View) -> Vec<u32> {
        let mut out = vec![0; view.width * view.height];
        self.draw(&mut out, view.width, view.picture, view.source);
        out
    }

    /// Dessine une partie de la photo dans une zone, qui doit tenir dans la cible.
    pub fn draw(&self, out: &mut [u32], out_width: usize, place: Rect, source: Rect) {
        let (left, top) = (place.x as usize, place.y as usize);
        let (width, height) = (place.w as usize, place.h as usize);
        let columns = Axis::smooth(width, source.x, source.w, self.width);
        let rows = Axis::smooth(height, source.y, source.h, self.height);

        let mut lines: Vec<Option<Vec<[f32; 3]>>> = vec![None; self.height];
        for row in 0..height {
            let mut sum = vec![[0.0f32; 3]; width];
            for (source, weight) in rows.span(row) {
                let line = lines[source].get_or_insert_with(|| self.line(source, &columns));
                for (total, value) in sum.iter_mut().zip(line) {
                    (0..3).for_each(|c| total[c] += value[c] * weight);
                }
            }
            let start = (top + row) * out_width + left;
            for (pixel, value) in out[start..start + width].iter_mut().zip(sum) {
                let [r, g, b] = value.map(|v| (v + 0.5) as u32);
                *pixel = r << 16 | g << 8 | b;
            }
            // Les lignes déjà dépassées ne servent plus.
            if let Some((first, _)) = rows.span(row).next() {
                if first > 0 {
                    lines[first - 1] = None;
                }
            }
        }
    }

    fn line(&self, row: usize, columns: &Axis) -> Vec<[f32; 3]> {
        let line = &self.data[row * self.width * 3..][..self.width * 3];
        (0..columns.len())
            .map(|out| {
                let mut sum = [0.0; 3];
                for (x, weight) in columns.span(out) {
                    (0..3).for_each(|c| sum[c] += f32::from(line[x * 3 + c]) * weight);
                }
                sum
            })
            .collect()
    }
}
