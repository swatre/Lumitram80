//! Place de chaque élément, en points de l'image d'accueil (1536 x 1024).

pub const IMAGE_W: f32 = 1536.0;
pub const IMAGE_H: f32 = 1024.0;
/// Hauteur du bandeau par rapport à la largeur affichée.
pub const BAND_RATIO: f32 = 0.05;
/// Deux clics plus rapprochés forment un double-clic.
pub const DOUBLE_CLICK: f64 = 0.4;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Rect {
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
}

impl Rect {
    pub const fn new(x: f32, y: f32, w: f32, h: f32) -> Self {
        Self { x, y, w, h }
    }

    pub fn contains(&self, x: f32, y: f32) -> bool {
        x >= self.x && x < self.x + self.w && y >= self.y && y < self.y + self.h
    }
}

/// Écran du TRS-80, au format 4:3, à l'intérieur du verre.
pub const SCREEN: Rect = Rect::new(278.0, 126.0, 532.0, 399.0);
/// Verre noir du tube.
pub const GLASS: Rect = Rect::new(235.0, 90.0, 618.0, 469.0);
/// Partie de l'image montrée par le zoom : le moniteur seul.
const ZOOM: Rect = Rect::new(185.0, 58.0, 720.0, 532.0);

/// Quadrilatère à bords gauche et droit penchés, comme les touches.
#[derive(Clone, Copy, Debug)]
pub struct Slanted {
    pub top: f32,
    pub bottom: f32,
    /// Bords gauche et droit, en haut puis en bas.
    pub at_top: (f32, f32),
    pub at_bottom: (f32, f32),
}

impl Slanted {
    pub fn contains(&self, x: f32, y: f32) -> bool {
        let depth = (y - self.top) / (self.bottom - self.top);
        let edge = |top: f32, bottom: f32| top + (bottom - top) * depth;
        (0.0..1.0).contains(&depth)
            && x >= edge(self.at_top.0, self.at_bottom.0)
            && x < edge(self.at_top.1, self.at_bottom.1)
    }

    pub fn bounds(&self) -> Rect {
        let left = self.at_top.0.min(self.at_bottom.0);
        let right = self.at_top.1.max(self.at_bottom.1);
        Rect::new(left, self.top, right - left, self.bottom - self.top)
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Ellipse {
    pub x: f32,
    pub y: f32,
    pub rx: f32,
    pub ry: f32,
}

impl Ellipse {
    const fn new(x: f32, y: f32, rx: f32, ry: f32) -> Self {
        Self { x, y, rx, ry }
    }

    /// Position ramenée à un cercle de rayon 1.
    pub fn unit(&self, x: f32, y: f32) -> (f32, f32) {
        ((x - self.x) / self.rx, (y - self.y) / self.ry)
    }

    pub fn contains(&self, x: f32, y: f32) -> bool {
        let (u, v) = self.unit(x, y);
        u * u + v * v < 1.0
    }

    pub fn bounds(&self) -> Rect {
        Rect::new(
            self.x - self.rx,
            self.y - self.ry,
            self.rx * 2.0,
            self.ry * 2.0,
        )
    }
}

pub const POWER_LIGHT: Ellipse = Ellipse::new(976.5, 142.0, 14.0, 14.0);
pub const KEYBOARD_LIGHT: Ellipse = Ellipse::new(853.5, 877.5, 9.0, 8.5);
/// Bobine vue de biais : le trou n'est pas au centre du bord.
pub struct Reel {
    pub hole: Ellipse,
    pub rim: Ellipse,
}

impl Reel {
    /// Point de l'anneau : `depth` va de 0 au trou à 1 au bord.
    pub fn point(&self, depth: f32, (cos, sin): (f32, f32)) -> (f32, f32) {
        let ring = self.ring(depth);
        (ring.x + cos * ring.rx, ring.y + sin * ring.ry)
    }

    /// Profondeur et direction d'un point, ou rien s'il est hors de l'anneau.
    pub fn locate(&self, x: f32, y: f32) -> Option<(f32, (f32, f32))> {
        if !self.rim.contains(x, y) || self.hole.contains(x, y) {
            return None;
        }
        let (mut low, mut high) = (0.0, 1.0);
        for _ in 0..12 {
            let middle = (low + high) / 2.0;
            if self.ring(middle).contains(x, y) {
                high = middle;
            } else {
                low = middle;
            }
        }
        Some((high, self.ring(high).unit(x, y)))
    }

    fn ring(&self, depth: f32) -> Ellipse {
        let mix = |hole: f32, rim: f32| hole + (rim - hole) * depth;
        Ellipse::new(
            mix(self.hole.x, self.rim.x),
            mix(self.hole.y, self.rim.y),
            mix(self.hole.rx, self.rim.rx),
            mix(self.hole.ry, self.rim.ry),
        )
    }
}

pub const REELS: [Reel; 2] = [
    Reel {
        hole: Ellipse::new(1241.2, 761.3, 11.8, 6.9),
        rim: Ellipse::new(1241.5, 759.5, 21.5, 12.5),
    },
    Reel {
        hole: Ellipse::new(1347.2, 761.8, 12.1, 7.0),
        rim: Ellipse::new(1348.4, 759.5, 20.9, 12.5),
    },
];
/// Vitre du magnétophone.
pub const TAPE_WINDOW: Slanted = Slanted {
    top: 716.0,
    bottom: 785.0,
    at_top: (1160.0, 1422.0),
    at_bottom: (1160.0, 1437.0),
};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Button {
    Power,
    Brightness,
    Color,
    Volume,
    Record,
    Play,
    Rewind,
    Forward,
    Stop,
    Eject,
}

const ROUND_BUTTONS: [(Button, Ellipse); 4] = [
    (Button::Power, Ellipse::new(975.0, 142.0, 24.0, 24.0)),
    (Button::Brightness, Ellipse::new(906.5, 640.0, 17.0, 17.0)),
    (Button::Color, Ellipse::new(966.0, 640.0, 17.0, 17.0)),
    (Button::Volume, Ellipse::new(1025.5, 640.0, 17.0, 17.0)),
];

const fn tape_key(at_top: (f32, f32), at_bottom: (f32, f32)) -> Slanted {
    Slanted {
        top: 861.0,
        bottom: 921.0,
        at_top,
        at_bottom,
    }
}

pub const TAPE_KEYS: [(Button, Slanted); 6] = [
    (Button::Record, tape_key((1154.0, 1200.0), (1155.0, 1203.0))),
    (Button::Play, tape_key((1205.0, 1252.0), (1208.0, 1256.0))),
    (Button::Rewind, tape_key((1256.0, 1303.0), (1261.0, 1308.0))),
    (
        Button::Forward,
        tape_key((1307.0, 1354.0), (1313.0, 1359.0)),
    ),
    (Button::Stop, tape_key((1358.0, 1405.0), (1365.0, 1412.0))),
    (Button::Eject, tape_key((1408.0, 1456.0), (1417.0, 1465.0))),
];

pub fn button_at(x: f32, y: f32) -> Option<Button> {
    let round = ROUND_BUTTONS
        .iter()
        .find(|(_, shape)| shape.contains(x, y))
        .map(|(b, _)| *b);
    round.or_else(|| {
        TAPE_KEYS
            .iter()
            .find(|(_, shape)| shape.contains(x, y))
            .map(|(b, _)| *b)
    })
}

/// Correspondance entre la fenêtre et l'image, pour une taille donnée.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct View {
    pub width: usize,
    pub height: usize,
    /// Partie visible de l'image.
    pub source: Rect,
    /// Points de fenêtre par point d'image.
    pub scale: f32,
    /// Place de l'image et du bandeau dans la fenêtre.
    pub picture: Rect,
    pub band: Rect,
}

impl View {
    pub fn new(width: usize, height: usize, zoom: bool) -> Self {
        let source = if zoom {
            ZOOM
        } else {
            Rect::new(0.0, 0.0, IMAGE_W, IMAGE_H)
        };
        let (w, h) = (width as f32, height as f32);
        let scale = (w / source.w).min(h / (source.h + source.w * BAND_RATIO));
        let picture_w = (source.w * scale).round().clamp(1.0, w);
        let picture_h = (source.h * scale).round().clamp(1.0, h);
        let band_h = (picture_w * BAND_RATIO).round().min(h - picture_h);
        let left = ((w - picture_w) / 2.0).floor();
        let top = ((h - picture_h - band_h) / 2.0).floor();
        Self {
            width,
            height,
            source,
            scale,
            picture: Rect::new(left, top, picture_w, picture_h),
            band: Rect::new(left, top + picture_h, picture_w, band_h),
        }
    }

    pub fn to_image(&self, x: f32, y: f32) -> (f32, f32) {
        (
            (x - self.picture.x) / self.scale + self.source.x,
            (y - self.picture.y) / self.scale + self.source.y,
        )
    }

    pub fn to_window(&self, area: Rect) -> Rect {
        Rect::new(
            (area.x - self.source.x) * self.scale + self.picture.x,
            (area.y - self.source.y) * self.scale + self.picture.y,
            area.w * self.scale,
            area.h * self.scale,
        )
    }

    /// Position et taille de la fenêtre au démarrage, entière au-dessus de la
    /// barre des tâches. `density` est la mise à l'échelle de Windows.
    pub fn first_window(monitor_w: u32, monitor_h: u32, density: f32) -> [u32; 4] {
        const TITLE_BAR: f32 = 32.0;
        const TASK_BAR: f32 = 48.0;
        const MARGIN: f32 = 0.96;
        let (monitor_w, monitor_h) = (monitor_w as f32, monitor_h as f32);
        let free_h = monitor_h - (TITLE_BAR + TASK_BAR) * density;
        let total_h = IMAGE_H + IMAGE_W * BAND_RATIO;
        let scale = (monitor_w / IMAGE_W).min(free_h / total_h) * MARGIN;
        let (w, h) = (IMAGE_W * scale, total_h * scale);
        [(monitor_w - w) / 2.0, (free_h - h) / 2.0, w, h].map(|v| v.max(0.0) as u32)
    }
}
