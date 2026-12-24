//! Compose la fenêtre. Seules les parties qui changent sont redessinées.

use crate::app::App;
use crate::band::Band;
use crate::board::{Look, Photos};
use crate::layout::{
    Button, Rect, View, KEYBOARD_LIGHT, POWER_LIGHT, REELS, TAPE_KEYS, TAPE_WINDOW,
};
use crate::picture::Picture;
use crate::tube::{Light, Tube};

/// Enfoncement d'une touche, en points de l'image.
const KEY_TRAVEL: f32 = 5.0;
/// Part de l'anneau d'une bobine fondue vers la photo, de chaque côté.
const RING_EDGE: f32 = 0.2;

/// État des éléments mobiles de la photo.
#[derive(Clone, PartialEq)]
pub struct Controls {
    pub power: bool,
    pub pressed: Vec<Button>,
    pub cassette: bool,
    pub reel_angle: f32,
}

pub struct Painter {
    picture: Picture,
    view: View,
    background: Vec<u32>,
    frame: Vec<u32>,
    tube: Tube,
    light: Option<Light>,
    band: Option<Band>,
    controls: Option<Controls>,
    /// Page de la carte, si elle est affichée. Ses photos ne sont décodées qu'alors.
    board: Option<Look>,
    photos: Option<Photos>,
}

impl Default for Painter {
    fn default() -> Self {
        let picture = Picture::load();
        let view = View::new(1, 1, false);
        Self {
            background: picture.scaled(&view),
            frame: vec![0],
            tube: Tube::new(&view),
            picture,
            view,
            light: None,
            band: None,
            controls: None,
            board: None,
            photos: None,
        }
    }
}

impl Painter {
    /// Met l'image à jour. Rend vrai si quelque chose a changé.
    pub fn paint(&mut self, app: &App, view: View) -> bool {
        let board = app.board();
        let resized = view != self.view || board.is_some() != self.board.is_some();
        if resized {
            self.view = view;
            self.board = None;
            if board.is_none() {
                self.background = self.picture.scaled(&view);
                self.frame.clone_from(&self.background);
                self.tube = Tube::new(&view);
            }
            (self.light, self.band, self.controls) = (None, None, None);
        }
        let mut changed = resized;
        if board.is_some() {
            changed |= self.paint_board(board, &view);
        } else {
            changed |= self.paint_machine(app, &view);
        }
        let band = app.band();
        if self.band.as_ref() != Some(&band) {
            band.draw(&mut self.frame, view.width, view.height, view.band);
            self.band = Some(band);
            changed = true;
        }
        changed
    }

    fn paint_machine(&mut self, app: &App, view: &View) -> bool {
        let mut changed = false;
        let light = app.light();
        if self.light.as_ref() != Some(&light) {
            self.tube
                .draw(&mut self.frame, &self.background, view.width, &light);
            self.light = Some(light);
            changed = true;
        }
        let controls = app.controls();
        if self.controls.as_ref() != Some(&controls) {
            self.draw_controls(&controls);
            self.controls = Some(controls);
            changed = true;
        }
        changed
    }

    fn paint_board(&mut self, look: Option<Look>, view: &View) -> bool {
        let changed = self.board != look;
        if let Some(look) = look.as_ref().filter(|_| changed) {
            let photos = self.photos.get_or_insert_with(Photos::load);
            self.frame = photos.draw(view, look);
            self.band = None;
        }
        self.board = look;
        changed
    }

    /// Points de la fenêtre, 0x00RRGGBB.
    pub fn frame(&self) -> &[u32] {
        &self.frame
    }

    fn draw_controls(&mut self, controls: &Controls) {
        for (light, on_gain) in [(POWER_LIGHT, 1.0), (KEYBOARD_LIGHT, 1.7)] {
            let gain = if controls.power { on_gain } else { 0.3 };
            self.repaint(light.bounds(), |pixels, x, y| {
                let color = pixels.at(x, y);
                if light.contains(x, y) {
                    dim(color, gain)
                } else {
                    color
                }
            });
        }
        for (button, shape) in TAPE_KEYS {
            let down = controls.pressed.contains(&button);
            self.repaint(shape.bounds(), |pixels, x, y| {
                if !down || !shape.contains(x, y) {
                    pixels.at(x, y)
                } else if y < shape.top + KEY_TRAVEL {
                    0x0A0A0A // le creux laissé par la touche
                } else {
                    dim(pixels.at(x, y - KEY_TRAVEL), 0.75)
                }
            });
        }
        let (sin, cos) = controls.reel_angle.sin_cos();
        self.repaint(TAPE_WINDOW.bounds(), |pixels, x, y| {
            if !TAPE_WINDOW.contains(x, y) {
                return pixels.at(x, y);
            }
            if !controls.cassette {
                return dim(pixels.at(x, y), 0.25);
            }
            let still = pixels.at(x, y);
            let ring = REELS
                .iter()
                .find_map(|reel| Some((reel, reel.locate(x, y)?)));
            let Some((reel, (depth, (u, v)))) = ring else {
                return still;
            };
            // Seuls les trous de l'anneau tournent : ses deux bords, déformés
            // par la perspective, restent ceux de la photo.
            let source = reel.point(depth, (u * cos + v * sin, v * cos - u * sin));
            let blend = (depth.min(1.0 - depth) / RING_EDGE).min(1.0);
            mix(still, pixels.smooth(source), blend)
        });
    }

    /// Recalcule une zone, donnée en points de l'image, depuis la photo.
    fn repaint(&mut self, area: Rect, color: impl Fn(&Pixels, f32, f32) -> u32) {
        let pixels = Pixels {
            view: &self.view,
            data: &self.background,
        };
        let target = self.view.to_window(area);
        let picture = self.view.picture;
        let range = |start: f32, size: f32, low: f32, limit: f32| {
            let first = start.floor().clamp(low, low + limit) as usize;
            first..(start + size).ceil().clamp(low, low + limit) as usize
        };
        for y in range(target.y, target.h, picture.y, picture.h) {
            for x in range(target.x, target.w, picture.x, picture.w) {
                let (ix, iy) = self.view.to_image(x as f32 + 0.5, y as f32 + 0.5);
                self.frame[y * self.view.width + x] = color(&pixels, ix, iy);
            }
        }
    }
}

/// Photo à l'échelle, lue avec les coordonnées de l'image.
struct Pixels<'a> {
    view: &'a View,
    data: &'a [u32],
}

impl Pixels<'_> {
    fn position(&self, x: f32, y: f32) -> (f32, f32) {
        let point = self.view.to_window(Rect::new(x, y, 0.0, 0.0));
        (point.x, point.y)
    }

    fn get(&self, x: f32, y: f32) -> u32 {
        let x = (x.max(0.0) as usize).min(self.view.width - 1);
        let y = (y.max(0.0) as usize).min(self.view.height - 1);
        self.data[y * self.view.width + x]
    }

    fn at(&self, x: f32, y: f32) -> u32 {
        let (x, y) = self.position(x, y);
        self.get(x, y)
    }

    fn smooth(&self, (x, y): (f32, f32)) -> u32 {
        let (x, y) = self.position(x, y);
        let (x, y) = (x - 0.5, y - 0.5);
        let (fx, fy) = (x - x.floor(), y - y.floor());
        let corners = [
            (self.get(x, y), (1.0 - fx) * (1.0 - fy)),
            (self.get(x + 1.0, y), fx * (1.0 - fy)),
            (self.get(x, y + 1.0), (1.0 - fx) * fy),
            (self.get(x + 1.0, y + 1.0), fx * fy),
        ];
        let channel = |shift: u32| {
            let sum: f32 = corners
                .iter()
                .map(|(c, w)| (c >> shift & 0xFF) as f32 * w)
                .sum();
            (sum + 0.5) as u32
        };
        channel(16) << 16 | channel(8) << 8 | channel(0)
    }
}

fn dim(color: u32, gain: f32) -> u32 {
    let channel = |shift: u32| (((color >> shift & 0xFF) as f32 * gain).min(255.0) as u32) << shift;
    channel(16) | channel(8) | channel(0)
}

fn mix(from: u32, to: u32, part: f32) -> u32 {
    let channel = |shift: u32| {
        let level = |color: u32| (color >> shift & 0xFF) as f32;
        ((level(from) + (level(to) - level(from)) * part + 0.5) as u32) << shift
    };
    channel(16) | channel(8) | channel(0)
}
