//! Lumière de l'écran, ajoutée au verre noir de la photo.

use trs80_core::video::{SCREEN_H, SCREEN_W};

use crate::layout::{View, GLASS, SCREEN};
use crate::scale::Axis;

/// Points ajoutés autour de l'écran, où le halo s'étend.
const MARGIN_X: usize = 31;
const MARGIN_Y: usize = 16;
const W: usize = SCREEN_W + 2 * MARGIN_X;
const H: usize = SCREEN_H + 2 * MARGIN_Y;

const WHITE: [f32; 3] = [232.0, 240.0, 255.0];
const GREEN: [f32; 3] = [51.0, 255.0, 102.0];
const HALO: f32 = 0.22;

#[derive(Clone, PartialEq)]
pub struct Light {
    /// SCREEN_W x SCREEN_H points, 0 ou 1.
    pub pixels: Vec<u8>,
    pub green: bool,
    pub effect: bool,
    /// De 0, éteint, à 1.
    pub brightness: f32,
}

pub fn phosphor(green: bool) -> [f32; 3] {
    if green {
        GREEN
    } else {
        WHITE
    }
}

/// Zone de fenêtre modifiée et tables de mise à l'échelle.
pub struct Tube {
    left: usize,
    top: usize,
    columns: Axis,
    rows: Axis,
    /// Force des lignes de balayage pour chaque ligne de la fenêtre.
    scan: Vec<f32>,
}

impl Tube {
    pub fn new(view: &View) -> Self {
        let glass = view.to_window(GLASS);
        let screen = view.to_window(SCREEN);
        // Le zoom coupe un peu les bords de la photo, jamais le verre.
        let limit = |v: f32, low: f32, size: f32| v.clamp(low, low + size) as usize;
        let left = limit(glass.x.floor(), view.picture.x, view.picture.w);
        let right = limit((glass.x + glass.w).ceil(), view.picture.x, view.picture.w);
        let top = limit(glass.y.floor(), view.picture.y, view.picture.h);
        let bottom = limit((glass.y + glass.h).ceil(), view.picture.y, view.picture.h);
        let step_x = screen.w / SCREEN_W as f32;
        let step_y = screen.h / SCREEN_H as f32;
        let origin_x = screen.x - left as f32 - MARGIN_X as f32 * step_x;
        let origin_y = screen.y - top as f32 - MARGIN_Y as f32 * step_y;

        // Sous trois points par ligne, le balayage ferait des bandes parasites.
        let strength = ((step_y - 2.5) / 1.5).clamp(0.0, 1.0) * 0.35;
        let scan = (0..bottom - top).map(|row| {
            let phase = ((row as f32 + 0.5 - origin_y) / step_y).rem_euclid(1.0);
            1.0 - strength * (1.0 + (phase * std::f32::consts::TAU).cos()) / 2.0
        });
        Self {
            left,
            top,
            columns: Axis::area(right - left, origin_x, step_x, W),
            rows: Axis::area(bottom - top, origin_y, step_y, H),
            scan: scan.collect(),
        }
    }

    /// Redessine le verre à partir de la photo.
    pub fn draw(&self, frame: &mut [u32], picture: &[u32], width: usize, light: &Light) {
        let mut dots = vec![0.0; W * H];
        for (row, line) in light.pixels.chunks(SCREEN_W).enumerate() {
            let start = (row + MARGIN_Y) * W + MARGIN_X;
            for (dot, on) in dots[start..start + SCREEN_W].iter_mut().zip(line) {
                *dot = f32::from(*on);
            }
        }
        if light.effect {
            let halo = blur(&blur(&dots));
            for (dot, halo) in dots.iter_mut().zip(halo) {
                *dot = *dot * (1.0 - HALO * 0.5) + halo * HALO;
            }
        }
        let lines: Vec<Vec<f32>> = dots
            .chunks(W)
            .map(|line| self.columns.samples(line).collect())
            .collect();
        let color = phosphor(light.green);
        let count = self.columns.len();
        let mut values = vec![0.0f32; count];
        for row in 0..self.rows.len() {
            values.fill(0.0);
            for (source, weight) in self.rows.span(row) {
                for (value, dot) in values.iter_mut().zip(&lines[source]) {
                    *value += dot * weight;
                }
            }
            let start = (self.top + row) * width + self.left;
            let output = &mut frame[start..start + count];
            let background = &picture[start..start + count];
            let v = (row as f32 + 0.5) / self.rows.len() as f32 * 2.0 - 1.0;
            let gain = light.brightness * if light.effect { self.scan[row] } else { 1.0 };
            for (column, (pixel, back)) in output.iter_mut().zip(background).enumerate() {
                let value = values[column];
                if value <= 0.002 {
                    *pixel = *back;
                    continue;
                }
                // Un trait plus fin qu'un point de fenêtre reste lisible.
                let mut level = value.min(1.0).sqrt() * 0.5 + value.min(1.0) * 0.5;
                if light.effect {
                    let u = (column as f32 + 0.5) / count as f32 * 2.0 - 1.0;
                    let edge = u * u + v * v;
                    level *= 1.0 - 0.09 * edge * edge;
                }
                *pixel = add(*back, color, level * gain);
            }
        }
    }
}

fn add(back: u32, color: [f32; 3], level: f32) -> u32 {
    let channel = |shift: u32, light: f32| {
        let sum = (back >> shift & 0xFF) as f32 + light * level;
        (sum.min(255.0) as u32) << shift
    };
    channel(16, color[0]) | channel(8, color[1]) | channel(0, color[2])
}

/// Moyenne sur 7 x 3 points.
fn blur(dots: &[f32]) -> Vec<f32> {
    let mut wide = vec![0.0; dots.len()];
    for (out, line) in wide.chunks_mut(W).zip(dots.chunks(W)) {
        for x in 3..W - 3 {
            out[x] = line[x - 3..=x + 3].iter().sum::<f32>() / 7.0;
        }
    }
    let mut out = vec![0.0; dots.len()];
    for at in W..dots.len() - W {
        out[at] = (wide[at - W] + wide[at] + wide[at + W]) / 3.0;
    }
    out
}
