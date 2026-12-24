//! Page de la carte mère : les deux supports de ROM, vides ou garnis, et ce
//! qu'il faut faire. Même repère que la photo d'accueil, 1536 x 1024.

use trs80_media::Chip;

use crate::layout::{Rect, View};
use crate::picture::Picture;
use crate::text::Block;
use crate::tube::phosphor;

const EMPTY: &[u8] = include_bytes!("../../../assets/carte_vide.png");
const FITTED: &[u8] = include_bytes!("../../../assets/carte_rom.png");

/// Points de la photo de la carte par point de la page.
const PHOTO_SCALE: f32 = 1518.0 / 1024.0;
const PHOTO: Rect = Rect::new(0.0, 0.0, 1036.0 / PHOTO_SCALE, 1024.0);
/// Supports, dans la photo de la carte : Z33 en bas, Z34 en haut.
const SOCKETS: [(Chip, Rect); 2] = [
    (Chip::A, Rect::new(76.0, 914.0, 888.0, 466.0)),
    (Chip::B, Rect::new(76.0, 140.0, 888.0, 446.0)),
];
/// Raccord entre les deux photos, en points.
const FEATHER: f32 = 8.0;
/// Texte : 6 x 16 points par caractère, dans la moitié droite.
const PANEL: Rect = Rect::new(738.0, 34.0, 780.0, 960.0);
const COLUMNS: usize = 50;
const LINE: usize = 16;
const DOT: f32 = PANEL.w / (COLUMNS * 6) as f32;
const DIM: f32 = 0.55;
/// Étiquette d'un support vide : 20 caractères et une marge de chaque côté.
const LABEL: usize = 22 * 6;

/// Tout ce que la page montre.
#[derive(Clone, PartialEq)]
pub struct Look {
    /// Pour chaque ROM : absente, ou présente et identique à la version 1.3.
    pub a: Option<bool>,
    pub b: Option<bool>,
    pub note: String,
    pub folder: String,
    pub green: bool,
}

pub fn socket_at(x: f32, y: f32) -> Option<Chip> {
    let (x, y) = (x * PHOTO_SCALE, y * PHOTO_SCALE);
    let found = SOCKETS.iter().find(|(_, area)| area.contains(x, y));
    found.map(|(chip, _)| *chip)
}

/// Milieu d'un support, dans la page.
pub fn socket_center(chip: Chip) -> (f32, f32) {
    let index = usize::from(chip == Chip::B);
    let area = SOCKETS[index].1;
    (
        (area.x + area.w / 2.0) / PHOTO_SCALE,
        (area.y + area.h / 2.0) / PHOTO_SCALE,
    )
}

pub struct Photos {
    empty: Picture,
    fitted: Picture,
}

impl Photos {
    pub fn load() -> Self {
        Self {
            empty: Picture::decode(EMPTY),
            fitted: Picture::decode(FITTED),
        }
    }

    /// Page complète, bandeau non compris.
    pub fn draw(&self, view: &View, look: &Look) -> Vec<u32> {
        let mut frame = vec![0; view.width * view.height];
        let mut photo = self.empty.clone();
        for (chip, area) in SOCKETS {
            if look.state(chip).is_some() {
                photo.blend(&self.fitted, area, FEATHER);
            }
        }
        photo.draw(
            &mut frame,
            view.width,
            view.to_window(PHOTO),
            photo.bounds(),
        );
        let color = phosphor(look.green);
        for (chip, area) in SOCKETS {
            if look.state(chip).is_none() {
                let mut label = Block::new(LABEL, LINE);
                label.write(6, 2, &format!("ROM {} : CLIQUER ICI", number(chip)), 1.0);
                let (w, h) = (LABEL as f32 * DOT, LINE as f32 * DOT);
                let (x, y) = ((area.x + area.w / 2.0), (area.y + area.h / 2.0));
                let (x, y) = (x / PHOTO_SCALE - w / 2.0, y / PHOTO_SCALE - h / 2.0);
                let place = view.to_window(Rect::new(x, y, w, h));
                label.draw(&mut frame, view.width, view.height, place, color, 8.0);
            }
        }
        let mut panel = Block::new(COLUMNS * 6, (PANEL.h / DOT) as usize);
        for (row, (text, level)) in look.lines().iter().enumerate() {
            panel.write(0, row * LINE, text, *level);
        }
        let place = view.to_window(PANEL);
        panel.draw(&mut frame, view.width, view.height, place, color, 0.0);
        frame
    }
}

fn number(chip: Chip) -> u8 {
    match chip {
        Chip::A => 1,
        Chip::B => 2,
    }
}

impl Look {
    fn state(&self, chip: Chip) -> Option<bool> {
        match chip {
            Chip::A => self.a,
            Chip::B => self.b,
        }
    }

    fn lines(&self) -> Vec<(String, f32)> {
        let state = |chip| match self.state(chip) {
            None => "ABSENTE",
            Some(true) => "EN PLACE, VERSION 1.3",
            Some(false) => "EN PLACE, AUTRE VERSION",
        };
        let complete = self.a.is_some() && self.b.is_some();
        let mut lines = Vec::new();
        let mut add = |text: &str, level: f32| lines.push((text.to_string(), level));
        if complete {
            add("LES DEUX ROM SONT EN PLACE", 1.0);
            add("", 1.0);
            add("LA MACHINE EST PRETE : TAPER ENTER.", 1.0);
        } else {
            add("IL MANQUE DES ROM A LA MACHINE", 1.0);
            add("", 1.0);
            add("SANS ELLES, LA MACHINE NE DEMARRE PAS.", 1.0);
        }
        add("", 1.0);
        add("IL FAUT LES DEUX ROM DU BASIC LEVEL II :", DIM);
        add("", 1.0);
        add(" 1  ROM A, 8 KO, SUPPORT Z33 EN BAS", 1.0);
        add(&format!("    {}", state(Chip::A)), DIM);
        add(" 2  ROM B, 4 KO, SUPPORT Z34 EN HAUT", 1.0);
        add(&format!("    {}", state(Chip::B)), DIM);
        add("", 1.0);
        add("ELLES SONT PROTEGEES PAR LE DROIT D'AUTEUR ET", DIM);
        add("NE SONT PAS FOURNIES AVEC CE PROGRAMME.", DIM);
        add("", 1.0);
        add("POUR LES INSTALLER, AU CHOIX :", 1.0);
        add(" - CLIQUER SUR UN SUPPORT ET CHOISIR LE FICHIER", 1.0);
        add(" - GLISSER LES FICHIERS SUR CETTE FENETRE", 1.0);
        add("LEUR NOM EST LIBRE. UN FICHIER UNIQUE DE 12 KO", DIM);
        add("CONVIENT AUSSI. DOSSIER DES ROM :", DIM);
        for part in wrap(&self.folder, COLUMNS - 1).iter().take(2) {
            add(&format!(" {part}"), DIM);
        }
        add("", 1.0);
        for part in wrap(&self.note, COLUMNS) {
            add(&part, 1.0);
        }
        lines
    }
}

fn wrap(text: &str, width: usize) -> Vec<String> {
    let characters: Vec<char> = text.chars().collect();
    characters
        .chunks(width)
        .map(|part| part.iter().collect())
        .collect()
}
