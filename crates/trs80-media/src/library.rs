//! Fichiers du PC et programmes rangés dans des archives ZIP.

use std::ffi::OsStr;
use std::fmt;
use std::fs::{self, File};
use std::io::{self, BufReader, Read, Seek};
use std::path::{Path, PathBuf};

use zip::ZipArchive;

use crate::format::{Format, MAX_UNNAMED};

/// Bien plus que n'importe quel fichier TRS-80.
const MAX_FILE: u64 = 16 * 1024 * 1024;
const ARCHIVE_SEPARATOR: char = '|';

#[derive(Debug)]
pub enum Error {
    Io(io::Error),
    Archive,
    TooLarge,
    /// Rien d'utilisable, ou programme incomplet.
    NotAProgram,
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        match self {
            Self::Io(error) => write!(f, "lecture impossible : {error}"),
            Self::Archive => f.write_str("archive illisible"),
            Self::TooLarge => f.write_str("fichier trop gros"),
            Self::NotAProgram => f.write_str("format non géré ou programme incomplet"),
        }
    }
}

impl std::error::Error for Error {}

impl From<io::Error> for Error {
    fn from(error: io::Error) -> Self {
        Self::Io(error)
    }
}

/// Emplacement d'un programme : un fichier, ou un membre d'archive.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Program {
    file: PathBuf,
    member: Option<String>,
}

impl Program {
    /// Accepte un chemin, ou `archive.zip|nom dans l'archive`. Une archive
    /// seule désigne son premier programme.
    pub fn new(path: impl AsRef<OsStr>) -> Self {
        let path = path.as_ref();
        let split = path.to_str().and_then(|p| p.split_once(ARCHIVE_SEPARATOR));
        match split {
            Some((file, member)) => Self {
                file: file.into(),
                member: Some(member.into()),
            },
            None => Self {
                file: path.into(),
                member: None,
            },
        }
    }

    /// Nom du fichier, suivi de l'archive dont il vient.
    pub fn display_name(&self) -> String {
        let name = |part: Option<&OsStr>| part.unwrap_or_default().to_string_lossy().into_owned();
        match &self.member {
            Some(member) => format!(
                "{} - {}",
                member.rsplit(['/', '\\']).next().unwrap_or(member),
                name(self.file.file_stem())
            ),
            None => name(self.file.file_name()),
        }
    }

    /// Nom et contenu du fichier.
    pub(crate) fn read(&self) -> Result<(String, Vec<u8>), Error> {
        if !is_archive(&self.file) {
            let name = self.file.to_string_lossy().into_owned();
            return Ok((name, read_limited(File::open(&self.file)?, MAX_FILE)?));
        }
        let mut archive = open_archive(&self.file)?;
        let member = match &self.member {
            Some(member) => member.clone(),
            None => programs_in(&mut archive)
                .into_iter()
                .next()
                .ok_or(Error::NotAProgram)?,
        };
        let entry = archive.by_name(&member).map_err(|_| Error::Archive)?;
        Ok((member, read_limited(entry, MAX_FILE)?))
    }
}

/// Programmes d'un dossier et de ses sous-dossiers, archives ouvertes, triés
/// par nom affiché. Ce qui est illisible est ignoré.
pub fn scan(folder: &Path) -> Vec<Program> {
    let mut programs = Vec::new();
    scan_folder(folder, &mut programs);
    programs.sort_by_cached_key(|program| program.display_name().to_lowercase());
    programs
}

fn scan_folder(folder: &Path, programs: &mut Vec<Program>) {
    let entries = fs::read_dir(folder).into_iter().flatten().flatten();
    for entry in entries {
        let path = entry.path();
        // Les liens ne sont pas suivis : ils pourraient tourner en rond.
        let Ok(kind) = entry.file_type() else {
            continue;
        };
        if kind.is_dir() {
            scan_folder(&path, programs);
        } else if kind.is_file() && is_archive(&path) {
            let members = open_archive(&path).map_or(Vec::new(), |mut a| programs_in(&mut a));
            programs.extend(members.into_iter().map(|member| Program {
                file: path.clone(),
                member: Some(member),
            }));
        } else if kind.is_file() {
            let name = path.to_string_lossy();
            let size = entry.metadata().map_or(u64::MAX, |m| m.len());
            if is_program(&name, size, || File::open(&path).ok()) {
                programs.push(Program {
                    file: path,
                    member: None,
                });
            }
        }
    }
}

fn open_archive(path: &Path) -> Result<ZipArchive<BufReader<File>>, Error> {
    ZipArchive::new(BufReader::new(File::open(path)?)).map_err(|_| Error::Archive)
}

/// Noms des programmes d'une archive, dans leur ordre d'origine.
fn programs_in(archive: &mut ZipArchive<impl Read + Seek>) -> Vec<String> {
    let mut names = Vec::new();
    for index in 0..archive.len() {
        // Échoue sur un membre chiffré ou une compression inconnue.
        let Ok(entry) = archive.by_index(index) else {
            continue;
        };
        if !entry.is_file() {
            continue;
        }
        let size = entry.size();
        let Ok(name) = entry.name().map(|name| name.into_owned()) else {
            continue;
        };
        if is_program(&name, size, || Some(entry)) {
            names.push(name);
        }
    }
    names
}

/// Se fie à l'extension si elle est connue, sinon examine le contenu.
fn is_program<R: Read>(name: &str, size: u64, open: impl FnOnce() -> Option<R>) -> bool {
    if Format::from_name(name).is_some() {
        return true;
    }
    size <= MAX_UNNAMED
        && open()
            .and_then(|reader| read_limited(reader, MAX_UNNAMED).ok())
            .is_some_and(|file| Format::from_content(name, &file).is_some())
}

fn is_archive(path: &Path) -> bool {
    path.extension()
        .is_some_and(|e| e.eq_ignore_ascii_case("zip"))
}

/// Lit tout, sans croire la taille annoncée par l'archive.
fn read_limited(reader: impl Read, limit: u64) -> Result<Vec<u8>, Error> {
    let mut data = Vec::new();
    reader.take(limit + 1).read_to_end(&mut data)?;
    if data.len() as u64 > limit {
        return Err(Error::TooLarge);
    }
    Ok(data)
}
