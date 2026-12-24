//! Cœur d'émulation du TRS-80 Model I. Aucun accès aux fichiers, à l'horloge
//! ni à l'affichage : il doit rester utilisable hors de Windows.
#![no_std]

extern crate alloc;

mod audio;
pub mod autotype;
pub mod keyboard;
mod machine;
mod tape;
pub mod video;
pub mod z80;

pub use machine::{Trs80, MAX_RAM, ROM_SIZE};

/// Fréquence du processeur : 10,6445 MHz / 6.
pub const CLOCK_HZ: u32 = 1_774_080;
