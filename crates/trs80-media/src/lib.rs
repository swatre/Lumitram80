//! Programmes TRS-80 trouvés sur le PC, convertis en cassettes à 500 bauds :
//! la ROM les charge tous par CLOAD ou SYSTEM.

mod basic;
mod cassette;
mod disk;
mod format;
mod library;
mod module;
mod rom;

pub use basic::Keywords;
pub use cassette::{Cassette, Kind};
pub use format::to_tape;
pub use library::{scan, Error, Program};
pub use rom::{Chip, Rom, ROM_A_SIZE};

/// Amorce de zéros au début de la bande, puis octet de synchronisation.
const LEADER: usize = 256;
const SYNC: u8 = 0xA5;

fn start_tape() -> Vec<u8> {
    let mut tape = vec![0; LEADER];
    tape.push(SYNC);
    tape
}

/// Mot de 16 bits, octet faible en premier.
fn word(data: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_le_bytes([*data.get(at)?, *data.get(at + 1)?]))
}
