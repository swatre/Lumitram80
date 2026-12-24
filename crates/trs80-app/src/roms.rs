//! Les deux ROM, que l'utilisateur doit fournir. Elles sont copiées dans un
//! dossier à part, relu au démarrage.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use trs80_media::{Chip, Rom};

/// Aucune image utile n'est plus grande : évite de lire un film par erreur.
const MAX_FILE: u64 = 64 * 1024;

#[derive(Default)]
pub struct Roms {
    pub a: Option<Rom>,
    pub b: Option<Rom>,
}

impl Roms {
    /// Cherche dans le dossier, nos propres copies d'abord. Les noms sont libres.
    pub fn load(folder: &Path) -> Self {
        let mut paths = vec![
            folder.join(copy_name(Chip::A)),
            folder.join(copy_name(Chip::B)),
        ];
        let entries = fs::read_dir(folder).into_iter().flatten().flatten();
        let mut others: Vec<_> = entries.map(|entry| entry.path()).collect();
        others.sort();
        paths.append(&mut others);
        let mut roms = Self::default();
        for rom in paths.iter().flat_map(|path| read(path).unwrap_or_default()) {
            let slot = roms.slot(rom.chip);
            if slot.is_none() {
                *slot = Some(rom);
            }
        }
        roms
    }

    pub fn install(&mut self, rom: Rom) {
        let slot = self.slot(rom.chip);
        *slot = Some(rom);
    }

    /// Les deux, si aucune ne manque.
    pub fn complete(&self) -> Option<(&Rom, &Rom)> {
        self.a.as_ref().zip(self.b.as_ref())
    }

    fn slot(&mut self, chip: Chip) -> &mut Option<Rom> {
        match chip {
            Chip::A => &mut self.a,
            Chip::B => &mut self.b,
        }
    }
}

/// ROM trouvées dans un fichier.
pub fn read(path: &Path) -> io::Result<Vec<Rom>> {
    if fs::metadata(path)?.len() > MAX_FILE {
        return Ok(Vec::new());
    }
    Ok(Rom::find(&fs::read(path)?))
}

pub fn save(folder: &Path, rom: &Rom) -> io::Result<PathBuf> {
    fs::create_dir_all(folder)?;
    let path = folder.join(copy_name(rom.chip));
    fs::write(&path, &rom.data)?;
    Ok(path)
}

fn copy_name(chip: Chip) -> &'static str {
    match chip {
        Chip::A => "rom1.bin",
        Chip::B => "rom2.bin",
    }
}
