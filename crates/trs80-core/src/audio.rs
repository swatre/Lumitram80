//! Son de la sortie cassette, la prise AUX de la vraie machine.

use alloc::collections::VecDeque;

use crate::CLOCK_HZ;

/// Niveau choisi par les bits 0 et 1 du port 0xFF : 1 haut, 2 bas, sinon milieu.
const LEVELS: [i32; 4] = [0, 12000, -12000, 0];
/// Suppression de la composante continue, environ 14 Hz à 44,1 kHz.
const DC_SHIFT: u32 = 9;
/// Les échantillons qui ne sont pas lus à temps sont perdus.
const CAPACITY: usize = 8191;

pub struct Audio {
    rate: u64,
    level: i32,
    sum: i64,
    dc: i32,
    /// Numéro de l'échantillon en cours, compté depuis le cycle 0.
    index: u64,
    last: u64,
    start: u64,
    samples: VecDeque<i16>,
}

impl Audio {
    pub fn new(rate: u32, now: u64) -> Self {
        let rate = u64::from(rate.max(1));
        Self {
            rate,
            level: 0,
            sum: 0,
            dc: 0,
            index: now * rate / u64::from(CLOCK_HZ),
            last: now,
            start: now,
            samples: VecDeque::with_capacity(CAPACITY),
        }
    }

    pub fn set_level(&mut self, now: u64, bits: u8) {
        self.advance(now);
        self.level = LEVELS[usize::from(bits & 3)];
    }

    /// Fait la moyenne du niveau sur chaque échantillon, jusqu'au cycle donné.
    pub fn advance(&mut self, now: u64) {
        loop {
            let end = (self.index + 1) * u64::from(CLOCK_HZ) / self.rate;
            if end > now {
                break;
            }
            self.accumulate(end);
            // La période est vide si le son est activé juste sur une limite.
            let period = (end - self.start).max(1) as i64;
            let mean = (self.sum / period) as i32;
            self.dc += (mean * 256 - self.dc) >> DC_SHIFT;
            if self.samples.len() < CAPACITY {
                self.samples.push_back((mean - self.dc / 256) as i16);
            }
            self.sum = 0;
            self.start = end;
            self.index += 1;
        }
        self.accumulate(now);
    }

    fn accumulate(&mut self, until: u64) {
        self.sum += i64::from(self.level) * (until - self.last) as i64;
        self.last = until;
    }

    pub fn read(&mut self, out: &mut [i16]) -> usize {
        let count = out.len().min(self.samples.len());
        for (slot, sample) in out.iter_mut().zip(self.samples.drain(..count)) {
            *slot = sample;
        }
        count
    }
}
