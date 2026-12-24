//! Émulation sans fenêtre : exécute un scénario, rend l'écran et le son.

pub mod options;

use std::fs;
use std::path::Path;
use std::time::Instant;

use options::Options;
use trs80_core::autotype::{unescape, AutoType};
use trs80_core::video::COLS;
use trs80_core::{Trs80, CLOCK_HZ};
use trs80_media::{Cassette, Keywords, Program};

const AUDIO_RATE: u32 = 44_100;
const ROM_A_SIZE: usize = 0x2000;
/// La ROM B fait 4 Ko, même si les fichiers sont complétés à 8 Ko.
const ROM_B_SIZE: usize = 0x1000;

pub struct Outcome {
    pub screen: String,
    /// Vide si aucun enregistrement n'est demandé.
    pub sound: Vec<i16>,
    /// Cycles émulés par seconde réelle.
    pub speed: f64,
}

pub fn emulate(options: &Options) -> Result<Outcome, String> {
    let mut machine = Trs80::new(options.ram_kb.saturating_mul(1024));
    load_rom(&mut machine, &options.rom_a, 0, ROM_A_SIZE)?;
    if let Some(path) = &options.rom_b {
        load_rom(&mut machine, path, ROM_A_SIZE, ROM_B_SIZE)?;
    }
    if let Some(path) = &options.tape {
        let keywords = Keywords::from_rom(|addr| machine.peek(addr));
        let cassette = Cassette::load(&Program::new(path), &keywords)
            .map_err(|e| format!("{} : {e}", path.display()))?;
        machine.insert_tape(cassette.data);
    }

    let mut sound = Vec::new();
    let mut chunk = [0; AUDIO_RATE as usize / 10];
    if options.wav.is_some() {
        machine.enable_audio(AUDIO_RATE);
    }
    let mut auto_type = AutoType::new(unescape(&options.text), cycles(options.type_delay));
    let total = cycles(options.seconds);

    let start = Instant::now();
    while machine.cycles() < total {
        machine.run(CLOCK_HZ / 60);
        auto_type.feed(&mut machine);
        let count = machine.read_audio(&mut chunk);
        sound.extend_from_slice(&chunk[..count]);
    }
    let speed = machine.cycles() as f64 / start.elapsed().as_secs_f64();

    Ok(Outcome {
        screen: screen_text(&machine),
        sound,
        speed,
    })
}

fn cycles(seconds: f64) -> u64 {
    (seconds * f64::from(CLOCK_HZ)) as u64
}

fn read_file(path: &Path) -> Result<Vec<u8>, String> {
    fs::read(path).map_err(|e| format!("Lecture impossible de {} : {e}", path.display()))
}

fn load_rom(machine: &mut Trs80, path: &Path, offset: usize, size: usize) -> Result<(), String> {
    let data = read_file(path)?;
    machine.load_rom(&data[..data.len().min(size)], offset);
    Ok(())
}

/// Une ligne de texte par rangée, entre deux barres.
fn screen_text(machine: &Trs80) -> String {
    let mut text = String::new();
    for line in machine.video().chunks(COLS) {
        text.push('|');
        text.extend(line.iter().map(|code| to_ascii(*code)));
        text.push_str("|\n");
    }
    text
}

fn to_ascii(code: u8) -> char {
    match code {
        0x80 => ' ',
        0x81.. => '#', // graphismes
        0x00..=0x1F => char::from(code + 0x40),
        _ => char::from(code),
    }
}

/// Fichier WAV mono, 16 bits.
pub fn wav_file(samples: &[i16]) -> Vec<u8> {
    const SAMPLE_BYTES: u16 = 2;
    let size = (samples.len() * usize::from(SAMPLE_BYTES)) as u32;
    let mut file = Vec::with_capacity(44 + size as usize);
    file.extend(b"RIFF");
    file.extend((size + 36).to_le_bytes());
    file.extend(b"WAVEfmt ");
    file.extend(16u32.to_le_bytes());
    file.extend(1u16.to_le_bytes()); // PCM
    file.extend(1u16.to_le_bytes()); // une voie
    file.extend(AUDIO_RATE.to_le_bytes());
    file.extend((AUDIO_RATE * u32::from(SAMPLE_BYTES)).to_le_bytes());
    file.extend(SAMPLE_BYTES.to_le_bytes());
    file.extend((8 * SAMPLE_BYTES).to_le_bytes());
    file.extend(b"data");
    file.extend(size.to_le_bytes());
    file.extend(samples.iter().flat_map(|s| s.to_le_bytes()));
    file
}
