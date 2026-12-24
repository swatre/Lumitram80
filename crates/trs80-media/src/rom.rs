//! Reconnaît les deux ROM Level II à leur contenu, sans se fier au nom.

/// ROM A, puce 1 de la carte : 8 Ko en `0000`.
pub const ROM_A_SIZE: usize = 0x2000;
/// ROM B, puce 2 : 4 Ko en `2000`. Son fichier en fait souvent 8, avec une
/// seconde moitié inutile.
pub const ROM_B_SIZE: usize = 0x1000;

/// Début de la table des mots du BASIC : END, FOR.
const WORDS: &[u8] = b"\xC5ND\xC6OR";
const WORDS_AT: usize = 0x1650;
const START: &[u8] = &[0xF3, 0xAF, 0xC3];
/// Message de INPUT, en majuscules ou non selon la version.
const EXTRA: &[u8] = b"?EXTRA IGNORED";

/// Sommes CRC-32 de la version 1.3.
const V13_A: u32 = 0x8D7C_283C;
const V13_B: u32 = 0x55B3_AD13;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Chip {
    A,
    B,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Rom {
    pub chip: Chip,
    pub data: Vec<u8>,
    /// Identique à la version 1.3, avec laquelle l'émulateur est vérifié.
    pub verified: bool,
}

impl Rom {
    /// ROM contenues dans un fichier : une, deux si elles se suivent, ou aucune.
    pub fn find(file: &[u8]) -> Vec<Self> {
        let first = file.get(..ROM_A_SIZE).filter(|data| is_rom_a(data));
        let rest = if first.is_some() {
            &file[ROM_A_SIZE..]
        } else {
            file
        };
        let second = rest.get(..ROM_B_SIZE).filter(|data| is_rom_b(data));
        let rom = |chip, data: &[u8], expected| Self {
            chip,
            data: data.to_vec(),
            verified: crc32(data) == expected,
        };
        first
            .map(|data| rom(Chip::A, data, V13_A))
            .into_iter()
            .chain(second.map(|data| rom(Chip::B, data, V13_B)))
            .collect()
    }
}

fn is_rom_a(data: &[u8]) -> bool {
    data.starts_with(START) && data[WORDS_AT..].starts_with(WORDS)
}

fn is_rom_b(data: &[u8]) -> bool {
    data.windows(EXTRA.len())
        .any(|text| text.eq_ignore_ascii_case(EXTRA))
}

fn crc32(data: &[u8]) -> u32 {
    !data.iter().fold(!0, |crc, byte| {
        (0..8).fold(crc ^ u32::from(*byte), |crc, _| {
            (crc >> 1) ^ (0xEDB8_8320 & (crc & 1).wrapping_neg())
        })
    })
}
