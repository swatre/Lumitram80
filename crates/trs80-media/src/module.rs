//! Programmes en langage machine : module de chargement TRSDOS (.cmd) vers une
//! cassette SYSTEM.

use crate::{start_tape, word};

pub const CODE: u8 = 0x01;
pub const ENTRY: u8 = 0x02;
const LAST_RECORD_TYPE: u8 = 0x1F;

const SYSTEM_HEADER: u8 = 0x55;
const BLOCK: u8 = 0x3C;
const START: u8 = 0x78;
const NAME_LENGTH: usize = 6;

/// Contenu d'un enregistrement, et position du suivant.
pub struct Record<'a> {
    pub data: &'a [u8],
    pub end: usize,
}

/// Type et contenu de l'enregistrement placé à cet endroit. Le contenu est
/// `None` s'il dépasse la fin du fichier.
pub fn record(file: &[u8], position: usize) -> Option<(u8, Option<Record<'_>>)> {
    let header = file.get(position..position + 2)?;
    let kind = header[0];
    let mut length = usize::from(header[1]);
    // 2 octets d'adresse, puis jusqu'à 256 octets de code.
    if kind == CODE && length <= 2 {
        length += 256;
    }
    let start = position + 2;
    let end = start + length;
    let data = file.get(start..end);
    Some((kind, data.map(|data| Record { data, end })))
}

pub fn to_tape(name: &str, file: &[u8]) -> Option<Vec<u8>> {
    let mut tape = start_tape();
    tape.push(SYSTEM_HEADER);
    tape.extend(system_name(name));
    let mut any_code = false;
    let mut position = 0;
    loop {
        let (kind, content) = record(file, position)?;
        if kind == 0 || kind > LAST_RECORD_TYPE {
            return None; // pas un module de chargement
        }
        let Record { data, end } = content?;
        match kind {
            CODE => {
                add_block(&mut tape, word(data, 0)?, &data[2..]);
                any_code = true;
            }
            ENTRY if any_code => {
                tape.push(START);
                tape.extend(word(data, 0)?.to_le_bytes());
                return Some(tape);
            }
            ENTRY => return None,
            _ => {} // commentaire ou autre enregistrement
        }
        position = end;
    }
}

/// Bloc de 1 à 256 octets, suivi de sa somme de contrôle.
fn add_block(tape: &mut Vec<u8>, address: u16, code: &[u8]) {
    let address = address.to_le_bytes();
    tape.extend([BLOCK, code.len() as u8]); // 0 pour 256
    tape.extend(address);
    tape.extend(code);
    let sum = address
        .iter()
        .chain(code)
        .fold(0u8, |sum, b| sum.wrapping_add(*b));
    tape.push(sum);
}

/// Nom de cassette tiré du nom de fichier, complété par des espaces.
fn system_name(path: &str) -> [u8; NAME_LENGTH] {
    let file = path.rsplit(['/', '\\']).next().unwrap_or(path);
    let stem = file.split('.').next().unwrap_or(file);
    let mut name = [b' '; NAME_LENGTH];
    let letters = stem.bytes().filter(u8::is_ascii_alphanumeric);
    for (slot, letter) in name.iter_mut().zip(letters) {
        *slot = letter.to_ascii_uppercase();
    }
    if name[0] == b' ' {
        name = *b"PROG  ";
    }
    name
}
