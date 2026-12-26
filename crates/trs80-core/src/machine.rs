//! La machine : plan mémoire et port de la cassette.

use alloc::vec;
use alloc::vec::Vec;

use crate::audio::Audio;
use crate::keyboard::{Key, Keyboard};
use crate::tape::Tape;
use crate::video::{self, VIDEO_SIZE};
use crate::z80::{Bus, Z80};

pub const ROM_SIZE: usize = 0x3000;
pub const MAX_RAM: usize = 0xC000;

const KEYBOARD_BASE: u16 = 0x3800;
const VIDEO_BASE: u16 = 0x3C00;
const RAM_BASE: u16 = 0x4000;
const CASSETTE_PORT: u8 = 0xFF;
/// Port libre sur le Model I. Un programme y écrit `FAST_REQUEST` pour demander
/// un processeur plus rapide, toute autre valeur pour y renoncer. Pendant la
/// demande, le port donne l'heure en dixièmes de seconde.
const SPEED_PORT: u8 = 0xFE;
const FAST_REQUEST: u8 = 0x4C;
/// Ce que rend un port sans rien derrière.
const NO_CLOCK: u8 = 0xFF;

/// Tout ce que le processeur voit à travers son bus.
struct Hardware {
    rom: Vec<u8>,
    ram: Vec<u8>,
    video: [u8; VIDEO_SIZE],
    wide: bool,
    keyboard: Keyboard,
    tape: Tape,
    audio: Option<Audio>,
    fast: bool,
    clock: u8,
}

impl Hardware {
    fn peek(&self, addr: u16) -> u8 {
        match addr {
            RAM_BASE.. => *self.ram.get(usize::from(addr - RAM_BASE)).unwrap_or(&0xFF),
            VIDEO_BASE.. => self.video[usize::from(addr - VIDEO_BASE)],
            KEYBOARD_BASE.. => self.keyboard.read(addr as u8),
            // Au-dessus de la ROM, rien n'est branché : sans interface
            // d'extension, la lecture de 0x37EC fait démarrer le BASIC.
            _ => *self.rom.get(usize::from(addr)).unwrap_or(&0xFF),
        }
    }
}

impl Bus for Hardware {
    fn read(&mut self, addr: u16) -> u8 {
        self.peek(addr)
    }

    fn write(&mut self, addr: u16, value: u8) {
        if addr >= RAM_BASE {
            if let Some(cell) = self.ram.get_mut(usize::from(addr - RAM_BASE)) {
                *cell = value;
            }
        } else if addr >= VIDEO_BASE {
            // La RAM vidéo n'a que 7 bits : le bit 6 vaut NON(bit 5 OU bit 7).
            self.video[usize::from(addr - VIDEO_BASE)] = if value & 0xA0 != 0 {
                value & 0xBF
            } else {
                value | 0x40
            };
        }
    }

    fn input(&mut self, port: u16) -> u8 {
        match port as u8 {
            CASSETTE_PORT if !self.tape.latch() => 0x7F,
            SPEED_PORT if self.fast => self.clock,
            _ => 0xFF,
        }
    }

    fn output(&mut self, port: u16, value: u8, now: u64) {
        if port as u8 == SPEED_PORT {
            self.fast = value == FAST_REQUEST;
        }
        if port as u8 != CASSETTE_PORT {
            return;
        }
        self.tape.control(now, value);
        self.wide = value & 0x08 != 0;
        if let Some(audio) = &mut self.audio {
            audio.set_level(now, value);
        }
    }
}

pub struct Trs80 {
    cpu: Z80,
    hw: Hardware,
}

impl Trs80 {
    /// Machine éteinte puis allumée, sans ROM. La RAM est limitée à `MAX_RAM`.
    pub fn new(ram_bytes: usize) -> Self {
        Self {
            cpu: Z80::new(),
            hw: Hardware {
                rom: vec![0xFF; ROM_SIZE],
                ram: vec![0; ram_bytes.min(MAX_RAM)],
                video: [0x20; VIDEO_SIZE],
                wide: false,
                keyboard: Keyboard::default(),
                tape: Tape::default(),
                audio: None,
                fast: false,
                clock: NO_CLOCK,
            },
        }
    }

    /// Copie une ROM dans la zone de 12 Ko. Ce qui dépasse est ignoré.
    pub fn load_rom(&mut self, data: &[u8], offset: usize) {
        if let Some(area) = self.hw.rom.get_mut(offset..) {
            for (cell, &value) in area.iter_mut().zip(data) {
                *cell = value;
            }
        }
    }

    /// Efface la mémoire et redémarre. La cassette garde sa position.
    pub fn reset(&mut self) {
        self.hw.ram.fill(0);
        self.hw.video.fill(0x20);
        self.hw.wide = false;
        self.hw.fast = false;
        self.hw.keyboard.reset();
        self.hw.tape.stop();
        if let Some(audio) = &mut self.hw.audio {
            audio.set_level(self.cpu.cycles, 0);
        }
        self.cpu.reset();
    }

    /// Exécute au moins le nombre de cycles donné.
    pub fn run(&mut self, cycles: u32) {
        let end = self.cpu.cycles + u64::from(cycles);
        while self.cpu.cycles < end {
            self.cpu.step(&mut self.hw);
            if self.hw.tape.motor() {
                self.hw.tape.update(self.cpu.cycles);
            }
        }
        if let Some(audio) = &mut self.hw.audio {
            audio.advance(self.cpu.cycles);
        }
        self.hw.keyboard.pump(self.cpu.cycles);
    }

    /// Le programme demande un processeur plus rapide. Le suivre est facultatif.
    pub fn wants_speed(&self) -> bool {
        self.hw.fast
    }

    /// Heure réelle en dixièmes de seconde, de 0 à 249 puis de nouveau 0. Sans
    /// elle, un programme lit 255 et doit se passer d'horloge.
    pub fn set_clock(&mut self, tenths: u8) {
        self.hw.clock = tenths;
    }

    /// Cycles écoulés depuis la création, `reset` compris.
    pub fn cycles(&self) -> u64 {
        self.cpu.cycles
    }

    /// Lit la mémoire comme le ferait le processeur.
    pub fn peek(&self, addr: u16) -> u8 {
        self.hw.peek(addr)
    }

    // ---- Clavier --------------------------------------------------------

    /// Touche physique, que l'on peut maintenir.
    pub fn set_key(&mut self, key: Key, pressed: bool) {
        self.hw.keyboard.set(key, pressed);
    }

    /// Met un caractère dans la file de frappe. Rend faux s'il n'a pas de
    /// touche ou si la file est pleine.
    pub fn type_char(&mut self, c: char) -> bool {
        self.hw.keyboard.type_char(c)
    }

    pub fn type_queue_full(&self) -> bool {
        self.hw.keyboard.is_full()
    }

    pub fn type_queue_empty(&self) -> bool {
        self.hw.keyboard.is_idle()
    }

    // ---- Cassette -------------------------------------------------------

    pub fn insert_tape(&mut self, data: Vec<u8>) {
        self.hw.tape.insert(data);
    }

    pub fn eject_tape(&mut self) {
        self.insert_tape(Vec::new());
    }

    pub fn rewind_tape(&mut self) {
        self.hw.tape.rewind();
    }

    pub fn tape_motor(&self) -> bool {
        self.hw.tape.motor()
    }

    /// Touche STOP du magnétophone, ou PLAY pour repartir. La ROM ne voit que
    /// l'absence de signal.
    pub fn set_tape_stopped(&mut self, stopped: bool) {
        self.hw.tape.set_stopped(self.cpu.cycles, stopped);
    }

    /// Déplace la bande à une position en bits.
    pub fn seek_tape(&mut self, position: usize) {
        self.hw.tape.seek(position);
    }

    /// La bande défile : moteur alimenté, touche STOP relevée, bande non finie.
    pub fn tape_running(&self) -> bool {
        self.tape_motor() && !self.hw.tape.stopped() && self.tape_position() < self.tape_length()
    }

    /// Octets écrits par la ROM entre l'allumage et l'arrêt du moteur, rendus
    /// une seule fois. Un `reset` les efface.
    pub fn take_recording(&mut self) -> Option<Vec<u8>> {
        self.hw.tape.take_recording()
    }

    /// Position en bits.
    pub fn tape_position(&self) -> usize {
        self.hw.tape.position()
    }

    /// Longueur en bits.
    pub fn tape_length(&self) -> usize {
        self.hw.tape.bit_count()
    }

    // ---- Son et image ---------------------------------------------------

    /// Active le son. Les échantillons doivent ensuite être lus régulièrement.
    pub fn enable_audio(&mut self, sample_rate: u32) {
        self.hw.audio = Some(Audio::new(sample_rate, self.cpu.cycles));
    }

    /// Remplit le début du tableau et rend le nombre d'échantillons écrits.
    pub fn read_audio(&mut self, samples: &mut [i16]) -> usize {
        self.hw
            .audio
            .as_mut()
            .map_or(0, |audio| audio.read(samples))
    }

    pub fn video(&self) -> &[u8; VIDEO_SIZE] {
        &self.hw.video
    }

    pub fn wide_mode(&self) -> bool {
        self.hw.wide
    }

    /// Écrit `SCREEN_W` x `SCREEN_H` octets, 0 ou 1.
    pub fn render(&self, pixels: &mut [u8]) {
        video::render(&self.hw.video, self.hw.wide, pixels);
    }
}
