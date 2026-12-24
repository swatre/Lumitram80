//! Réglages gardés d'une fois sur l'autre, un par ligne : `nom=valeur`.

use std::fs;
use std::io;
use std::path::Path;

pub const MAX_LEVEL: u8 = 10;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Settings {
    pub green: bool,
    pub fast_tape: bool,
    pub fast_cpu: bool,
    pub sound: bool,
    pub effect: bool,
    pub brightness: u8,
    pub volume: u8,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            green: false,
            fast_tape: false,
            fast_cpu: false,
            sound: true,
            effect: true,
            brightness: 8,
            volume: 7,
        }
    }
}

impl Settings {
    /// Un fichier absent ou abîmé laisse les valeurs par défaut.
    pub fn load(path: &Path) -> Self {
        let mut settings = Self::default();
        let text = fs::read_to_string(path).unwrap_or_default();
        for (name, value) in text.lines().filter_map(|line| line.split_once('=')) {
            let Ok(value) = value.trim().parse::<u8>() else {
                continue;
            };
            match name.trim() {
                "vert" => settings.green = value != 0,
                // Jusqu'à la version 1.1, « bande_rapide » valait 1 d'office :
                // le nouveau nom fait repartir tout le monde à la vitesse d'époque.
                "k7_rapide" => settings.fast_tape = value != 0,
                "z80_rapide" => settings.fast_cpu = value != 0,
                "son" => settings.sound = value != 0,
                "effet" => settings.effect = value != 0,
                "luminosite" => settings.brightness = value.clamp(1, MAX_LEVEL),
                "volume" => settings.volume = value.min(MAX_LEVEL),
                _ => {}
            }
        }
        settings
    }

    pub fn save(&self, path: &Path) -> io::Result<()> {
        if let Some(folder) = path.parent() {
            fs::create_dir_all(folder)?;
        }
        let text = format!(
            "vert={}\nk7_rapide={}\nz80_rapide={}\nson={}\neffet={}\nluminosite={}\nvolume={}\n",
            u8::from(self.green),
            u8::from(self.fast_tape),
            u8::from(self.fast_cpu),
            u8::from(self.sound),
            u8::from(self.effect),
            self.brightness,
            self.volume
        );
        fs::write(path, text)
    }
}
