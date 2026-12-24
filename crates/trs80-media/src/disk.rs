//! Images de disquettes, DMK ou JV1. Le contrôleur n'est pas émulé : on cherche
//! dans les secteurs un programme au format module, comme sur les disquettes de
//! jeu qui démarrent seules.

use crate::module::{record, CODE, ENTRY};
use crate::word;

const DMK_HEADER: usize = 16;
const DMK_SINGLE_SIDED: u8 = 0x10;
const DMK_SINGLE_BYTES: u8 = 0x40;
/// Table des secteurs au début de chaque piste : 64 mots.
const INDEX_SIZE: usize = 128;
const INDEX_DOUBLE: u16 = 0x8000;
const INDEX_OFFSET: u16 = 0x3FFF;
const ID_SIZE: usize = 7;
const DATA_MARK_SEARCH: usize = 60;

const JV1_SECTOR: usize = 256;
const JV1_TRACK_SECTORS: usize = 10;

const COMMENT: u8 = 0x05;
const COPYRIGHT: u8 = 0x1F;
/// RAM vidéo : aucun jeu ne se charge plus bas.
const LOWEST_ADDRESS: u16 = 0x3C00;
const MIN_CODE_RECORDS: usize = 2;

struct Sector {
    track: usize,
    number: u8,
    data: Vec<u8>,
}

/// Rend le plus long module complet de la disquette.
pub fn extract_program(disk: &[u8]) -> Option<Vec<u8>> {
    // Une disquette hybride répète le programme en double densité pour les
    // autres modèles. Le Model I lit la simple densité : elle passe en premier.
    [false, true]
        .into_iter()
        .filter_map(|double| read_dmk(disk, double))
        .find_map(longest_module)
        .or_else(|| longest_module(read_jv1(disk)?))
}

fn read_dmk(disk: &[u8], double: bool) -> Option<Vec<Sector>> {
    let header = disk.get(..DMK_HEADER)?;
    let tracks = usize::from(header[1]);
    let length = usize::from(word(header, 2)?);
    let sides = if header[4] & DMK_SINGLE_SIDED != 0 {
        1
    } else {
        2
    };
    if tracks == 0 || length <= INDEX_SIZE || disk.len() != DMK_HEADER + tracks * sides * length {
        return None;
    }
    let single_bytes = header[4] & DMK_SINGLE_BYTES != 0;
    let sectors = disk[DMK_HEADER..]
        .chunks_exact(length)
        .step_by(sides) // première face seulement
        .enumerate()
        .flat_map(|(track, data)| dmk_track(data, track, double, single_bytes))
        .collect();
    Some(sectors)
}

/// Secteurs d'une densité. En simple densité, chaque octet est écrit deux fois,
/// sauf indication contraire de l'en-tête.
fn dmk_track(data: &[u8], track: usize, double: bool, single_bytes: bool) -> Vec<Sector> {
    let step = if double || single_bytes { 1 } else { 2 };
    (0..INDEX_SIZE)
        .step_by(2)
        .map_while(|at| word(data, at).filter(|entry| *entry != 0))
        .filter(|entry| (entry & INDEX_DOUBLE != 0) == double)
        .filter_map(|entry| dmk_sector(data, usize::from(entry & INDEX_OFFSET), step, track))
        .collect()
}

fn dmk_sector(data: &[u8], id: usize, step: usize, track: usize) -> Option<Sector> {
    let first = id + ID_SIZE * step;
    if id < INDEX_SIZE || first >= data.len() {
        return None;
    }
    let number = data[id + 3 * step];
    let size = 128usize << (data[id + 4 * step] & 3);
    let mark = (first..first + DATA_MARK_SEARCH * step)
        .step_by(step)
        .take_while(|at| at + (size + 1) * step <= data.len())
        .find(|&at| matches!(data[at], 0xF8..=0xFB) && matches!(data[at - step], 0 | 0xA1))?;
    let content = data[mark + step..].iter().step_by(step).take(size);
    Some(Sector {
        track,
        number,
        data: content.copied().collect(),
    })
}

/// Suite de secteurs sans en-tête, dix par piste.
fn read_jv1(disk: &[u8]) -> Option<Vec<Sector>> {
    if disk.is_empty() || !disk.len().is_multiple_of(JV1_SECTOR * JV1_TRACK_SECTORS) {
        return None;
    }
    let sector = |(index, data): (usize, &[u8; JV1_SECTOR])| Sector {
        track: index / JV1_TRACK_SECTORS,
        number: (index % JV1_TRACK_SECTORS) as u8,
        data: data.to_vec(),
    };
    Some(disk.as_chunks().0.iter().enumerate().map(sector).collect())
}

fn longest_module(mut sectors: Vec<Sector>) -> Option<Vec<u8>> {
    sectors.sort_by_key(|sector| (sector.track, sector.number));
    let mut data = Vec::new();
    let mut starts = Vec::with_capacity(sectors.len());
    for sector in &sectors {
        starts.push(data.len());
        data.extend(&sector.data);
    }
    let mut best = 0..0;
    for start in starts {
        if let Some(end) = module_end(&data, start) {
            if end - start > best.len() {
                best = start..end;
            }
        }
    }
    (!best.is_empty()).then(|| data[best].to_vec())
}

/// Fin du module qui commence à cet endroit, s'il est complet.
fn module_end(data: &[u8], start: usize) -> Option<usize> {
    let mut code_records = 0;
    let mut position = start;
    loop {
        let (kind, content) = record(data, position)?;
        if !matches!(kind, CODE | ENTRY | COMMENT | COPYRIGHT) {
            return None;
        }
        let content = content?;
        if matches!(kind, CODE | ENTRY) && word(content.data, 0)? < LOWEST_ADDRESS {
            return None;
        }
        match kind {
            CODE => code_records += 1,
            ENTRY => {
                let complete = content.data.len() == 2 && code_records >= MIN_CODE_RECORDS;
                return complete.then_some(content.end);
            }
            _ => {}
        }
        position = content.end;
    }
}
