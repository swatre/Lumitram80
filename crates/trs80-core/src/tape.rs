//! Lecture et écriture d'une cassette à 500 bauds : une impulsion d'horloge toutes les
//! 2 ms, suivie 1 ms plus tard d'une impulsion de donnée si le bit vaut 1.

use alloc::vec::Vec;
use core::mem;

use crate::CLOCK_HZ;

const HALF_BIT: u64 = CLOCK_HZ as u64 / 1000;

/// Au-delà, ce n'est plus un programme : un jeu a laissé le moteur en marche.
const MAX_RECORDING: usize = 1 << 20;
/// Tension haute sur la sortie cassette : début d'une impulsion.
const HIGH: u8 = 0b01;
const LEVEL_BITS: u8 = 0b11;
const MOTOR_BIT: u8 = 0b100;

/// Décode ce que la ROM écrit, de l'allumage du moteur à son arrêt.
#[derive(Default)]
struct Recorder {
    bytes: Vec<u8>,
    bits: usize,
    high: bool,
    /// Dernière impulsion d'horloge, dont le bit n'est pas encore rangé.
    clock: Option<u64>,
    one: bool,
    finished: Option<Vec<u8>>,
}

impl Recorder {
    fn level(&mut self, now: u64, high: bool) {
        if high && !self.high {
            match self.clock {
                // Plus tôt que l'horloge suivante : c'est la donnée.
                Some(clock) if now - clock < HALF_BIT * 3 / 2 => self.one = true,
                _ => {
                    self.store();
                    self.clock = Some(now);
                }
            }
        }
        self.high = high;
    }

    fn store(&mut self) {
        if self.clock.take().is_some() && self.bytes.len() < MAX_RECORDING {
            if self.bits.is_multiple_of(8) {
                self.bytes.push(0);
            }
            if let Some(last) = self.bytes.last_mut().filter(|_| self.one) {
                *last |= 0x80 >> (self.bits & 7);
            }
            self.bits += 1;
        }
        self.one = false;
    }

    fn finish(&mut self) {
        self.store();
        self.bits = 0;
        self.high = false;
        self.finished = Some(mem::take(&mut self.bytes)).filter(|bytes| !bytes.is_empty());
    }
}

#[derive(Default)]
pub struct Tape {
    data: Vec<u8>,
    position: usize,
    data_phase: bool,
    motor: bool,
    /// Touche STOP du magnétophone : la bande n'avance plus, moteur alimenté ou non.
    stopped: bool,
    /// Bascule d'entrée : mise à 1 par une impulsion, à 0 par une écriture.
    latch: bool,
    next: u64,
    recorder: Recorder,
}

impl Tape {
    pub fn insert(&mut self, data: Vec<u8>) {
        self.data = data;
        self.rewind();
    }

    pub fn rewind(&mut self) {
        self.position = 0;
        self.data_phase = false;
        self.latch = false;
    }

    /// Coupe le moteur sans déplacer la bande. Une écriture en cours est perdue.
    pub fn stop(&mut self) {
        self.recorder = Recorder::default();
        self.motor = false;
        self.latch = false;
    }

    pub fn set_stopped(&mut self, now: u64, stopped: bool) {
        self.stopped = stopped;
        self.next = now + HALF_BIT;
    }

    /// Avance ou recule la bande, au début d'un bit.
    pub fn seek(&mut self, position: usize) {
        self.position = position.min(self.bit_count());
        self.data_phase = false;
    }

    /// Écriture sur le port de la cassette.
    pub fn control(&mut self, now: u64, value: u8) {
        let motor = value & MOTOR_BIT != 0;
        if motor {
            self.recorder.level(now, value & LEVEL_BITS == HIGH);
        } else if self.motor {
            self.recorder.finish();
        }
        if motor && !self.motor {
            self.next = now + HALF_BIT;
        }
        self.motor = motor;
        self.latch = false;
    }

    pub fn update(&mut self, now: u64) {
        while !self.stopped && self.position < self.bit_count() && now >= self.next {
            if self.data_phase {
                let bit = 0x80 >> (self.position & 7);
                if self.data[self.position >> 3] & bit != 0 {
                    self.latch = true;
                }
                self.position += 1;
            } else {
                self.latch = true;
            }
            self.data_phase = !self.data_phase;
            self.next += HALF_BIT;
        }
    }

    /// Ce qui a été écrit pendant la dernière marche du moteur, une seule fois.
    pub fn take_recording(&mut self) -> Option<Vec<u8>> {
        self.recorder.finished.take()
    }

    pub fn motor(&self) -> bool {
        self.motor
    }

    pub fn stopped(&self) -> bool {
        self.stopped
    }

    pub fn latch(&self) -> bool {
        self.latch
    }

    pub fn position(&self) -> usize {
        self.position
    }

    pub fn bit_count(&self) -> usize {
        self.data.len() * 8
    }
}
