//! Cassette prête à être insérée, avec le nom et le type lus dans son en-tête.

use std::fs::{self, File};
use std::io::{self, Write};
use std::path::{Path, PathBuf};

use crate::{to_tape, Error, Keywords, Program, SYNC};

const BASIC_HEADER: [u8; 3] = [0xD3; 3];
const SYSTEM_HEADER: u8 = 0x55;
const SYSTEM_NAME: usize = 6;
/// Partie sauvée par un de nos jeux, suivie de son nom sur six caractères.
const GAME_HEADER: &[u8] = b"PARTIE";
const MIN_LEADER: usize = 16;

/// Type de programme et nom enregistré sur la bande.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Kind {
    Basic(String),
    System(String),
    /// Partie sauvée par ce jeu, qui seul sait la relire.
    Saved(String),
    Unknown,
}

pub struct Cassette {
    /// Nom du fichier d'origine.
    pub label: String,
    pub kind: Kind,
    pub data: Vec<u8>,
}

impl Cassette {
    /// Lit un programme et le convertit.
    pub fn load(program: &Program, keywords: &Keywords) -> Result<Self, Error> {
        let (name, file) = program.read()?;
        let data = to_tape(&name, &file, keywords).ok_or(Error::NotAProgram)?;
        Ok(Self {
            label: name.rsplit(['/', '\\']).next().unwrap_or(&name).to_string(),
            kind: Kind::of(&data),
            data,
        })
    }

    /// Bande que la ROM vient d'écrire. Rien si ce n'en est pas une : les jeux
    /// font leurs sons sur la même sortie.
    pub fn recorded(data: Vec<u8>) -> Option<Self> {
        let leader = data.iter().take_while(|b| **b == 0).count();
        let is_tape = leader >= MIN_LEADER && data.get(leader) == Some(&SYNC);
        is_tape.then(|| Self {
            label: String::new(),
            kind: Kind::of(&data),
            data,
        })
    }

    /// Écrit la bande dans un nouveau fichier du dossier, sans jamais en
    /// remplacer un, et prend son nom. Rend le chemin du fichier.
    pub fn save_new(&mut self, folder: &Path) -> io::Result<PathBuf> {
        fs::create_dir_all(folder)?;
        let (name, written) = match &self.kind {
            Kind::Basic(letter) => ("PROG", letter.as_str()),
            Kind::System(name) => ("SYSTEM", name.as_str()),
            Kind::Saved(game) => ("PARTIE", game.as_str()),
            Kind::Unknown => ("DONNEES", ""),
        };
        // Le nom vient du programme : seuls lettres et chiffres vont dans
        // celui du fichier.
        let written: String = written
            .chars()
            .filter(char::is_ascii_alphanumeric)
            .collect();
        let name = if written.is_empty() {
            name.into()
        } else {
            format!("{name}-{written}")
        };
        let mut number = 1;
        loop {
            let label = format!("{name}-{number:02}.cas");
            let path = folder.join(&label);
            match File::create_new(&path) {
                Ok(mut file) => {
                    if let Err(error) = file.write_all(&self.data) {
                        // Disque plein : pas de cassette à moitié écrite.
                        drop(file);
                        let _ = fs::remove_file(&path);
                        return Err(error);
                    }
                    self.label = label;
                    return Ok(path);
                }
                Err(error) if error.kind() == io::ErrorKind::AlreadyExists => number += 1,
                Err(error) => return Err(error),
            }
        }
    }

    /// Ce qu'il faut taper à l'invite READY, ENTER compris.
    pub fn load_command(&self) -> String {
        match &self.kind {
            Kind::System(name) => format!("SYSTEM\n{name}\n"),
            _ => "CLOAD\n".into(),
        }
    }
}

impl Kind {
    /// Après l'amorce de zéros et la synchronisation viennent D3 D3 D3 et une
    /// lettre pour le BASIC, 55 et six caractères pour le langage machine, ou
    /// PARTIE et six caractères pour une partie sauvée.
    pub fn of(tape: &[u8]) -> Self {
        let leader = tape.iter().take_while(|b| **b == 0).count();
        let Some(header) = tape[leader..].strip_prefix(&[SYNC]) else {
            return Self::Unknown;
        };
        let name = |bytes: &[u8]| {
            bytes
                .iter()
                .filter(|b| **b != b' ')
                .map(|b| char::from(*b))
                .collect()
        };
        if let Some(&[letter, ..]) = header.strip_prefix(&BASIC_HEADER) {
            return Self::Basic(char::from(letter).into());
        }
        let named = |prefix: &[u8]| header.strip_prefix(prefix)?.get(..SYSTEM_NAME);
        if let Some(bytes) = named(&[SYSTEM_HEADER]) {
            Self::System(name(bytes))
        } else if let Some(bytes) = named(GAME_HEADER) {
            Self::Saved(name(bytes))
        } else {
            Self::Unknown
        }
    }
}

/// Reconnaît une cassette sans se fier à son nom. L'amorce évite de confondre
/// avec un fichier quelconque.
pub(crate) fn has_header(file: &[u8]) -> bool {
    file.starts_with(&[0; MIN_LEADER]) && Kind::of(file) != Kind::Unknown
}
