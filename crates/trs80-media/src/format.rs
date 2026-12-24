//! Choix du format d'un fichier.

use crate::{basic, cassette, disk, module, Keywords};

/// Plus gros fichier examiné sans extension connue. Un programme tient dans
/// 48 Ko de mémoire.
pub(crate) const MAX_UNNAMED: u64 = 128 * 1024;

#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) enum Format {
    Cassette,
    Basic,
    Module,
    Disk,
}

impl Format {
    /// Format annoncé par l'extension.
    pub fn from_name(name: &str) -> Option<Self> {
        let (_, extension) = name.rsplit_once('.')?;
        match extension.to_ascii_lowercase().as_str() {
            "cas" => Some(Self::Cassette),
            "bas" => Some(Self::Basic),
            "cmd" => Some(Self::Module),
            "dsk" | "dmk" => Some(Self::Disk),
            _ => None,
        }
    }

    /// Format reconnu au contenu. Beaucoup de programmes TRS-80 n'ont pas
    /// d'extension. Le BASIC en texte n'est pas deviné : une notice numérotée
    /// lui ressemble trop.
    pub fn from_content(name: &str, file: &[u8]) -> Option<Self> {
        if cassette::has_header(file) {
            Some(Self::Cassette)
        } else if basic::is_tokenized_program(file) {
            Some(Self::Basic)
        } else if module::to_tape(name, file).is_some() {
            Some(Self::Module)
        } else {
            None
        }
    }
}

/// Convertit un fichier en image de cassette. Rend `None` si le contenu n'est
/// pas un programme complet.
pub fn to_tape(name: &str, file: &[u8], keywords: &Keywords) -> Option<Vec<u8>> {
    if file.is_empty() {
        return None;
    }
    let format = Format::from_name(name).or_else(|| Format::from_content(name, file))?;
    match format {
        Format::Cassette => Some(file.to_vec()),
        Format::Basic => basic::to_tape(file, keywords),
        Format::Module => module::to_tape(name, file),
        Format::Disk => module::to_tape(name, &disk::extract_program(file)?),
    }
}
