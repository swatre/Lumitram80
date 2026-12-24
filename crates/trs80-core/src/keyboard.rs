//! Matrice du clavier et frappe automatique de caractères.

use alloc::collections::VecDeque;

use crate::CLOCK_HZ;

/// Une touche tapée est tenue 50 ms puis relâchée 50 ms : la ROM filtre les
/// rebonds entre les deux.
const TYPED_HOLD: u64 = CLOCK_HZ as u64 / 20;
const QUEUE_LENGTH: usize = 255;

/// Position dans la matrice : rangée et bit.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Key {
    row: u8,
    bit: u8,
}

impl Key {
    pub const ENTER: Self = Self::at(6, 0);
    pub const CLEAR: Self = Self::at(6, 1);
    pub const BREAK: Self = Self::at(6, 2);
    pub const UP: Self = Self::at(6, 3);
    pub const DOWN: Self = Self::at(6, 4);
    pub const LEFT: Self = Self::at(6, 5);
    pub const RIGHT: Self = Self::at(6, 6);
    pub const SPACE: Self = Self::at(6, 7);
    pub const SHIFT: Self = Self::at(7, 0);

    /// Seuls les trois bits bas de chaque valeur comptent.
    pub const fn at(row: u8, bit: u8) -> Self {
        Self {
            row: row & 7,
            bit: bit & 7,
        }
    }

    const fn from_index(index: u8) -> Self {
        Self::at(index >> 3, index)
    }
}

/// Touche et état de SHIFT qui produisent un caractère sur le TRS-80. Un
/// Model I d'origine tape les capitales sans SHIFT.
pub fn key_for_char(c: char) -> Option<(Key, bool)> {
    const DIGITS: u8 = 4 << 3;
    const PUNCTUATION: u8 = (5 << 3) + 2;
    let find = |set: &str| set.bytes().position(|b| char::from(b) == c);

    let c = c.to_ascii_uppercase();
    let plain = |index: u8| Some((Key::from_index(index), false));
    let shifted = |index: u8| Some((Key::from_index(index), true));
    match c {
        '@'..='Z' => return plain(c as u8 - b'@'), // rangées dans l'ordre ASCII
        '0'..='9' => return plain(DIGITS + c as u8 - b'0'),
        ' ' => return Some((Key::SPACE, false)),
        '\n' | '\r' => return Some((Key::ENTER, false)),
        _ => {}
    }
    if let Some(i) = find(":;,-./") {
        plain(PUNCTUATION + i as u8)
    } else if let Some(i) = find("*+<=>?") {
        shifted(PUNCTUATION + i as u8)
    } else {
        find("!\"#$%&'()").and_then(|i| shifted(DIGITS + 1 + i as u8))
    }
}

#[derive(Default)]
pub struct Keyboard {
    rows: [u8; 8],
    typed: VecDeque<(Key, bool)>,
    /// Le premier caractère de la file est enfoncé.
    pressing: bool,
    next: u64,
}

impl Keyboard {
    pub fn reset(&mut self) {
        self.rows = [0; 8];
        self.typed.clear();
        self.pressing = false;
    }

    pub fn set(&mut self, key: Key, pressed: bool) {
        let mask = 1 << key.bit;
        let row = &mut self.rows[usize::from(key.row)];
        if pressed {
            *row |= mask;
        } else {
            *row &= !mask;
        }
    }

    /// Lit les rangées choisies ; plusieurs se combinent par OU.
    pub fn read(&self, selected: u8) -> u8 {
        (0..8)
            .filter(|row| selected & (1 << row) != 0)
            .fold(0, |value, row| value | self.rows[row])
    }

    pub fn type_char(&mut self, c: char) -> bool {
        match key_for_char(c) {
            Some(entry) if !self.is_full() => {
                self.typed.push_back(entry);
                true
            }
            _ => false,
        }
    }

    pub fn is_full(&self) -> bool {
        self.typed.len() >= QUEUE_LENGTH
    }

    pub fn is_idle(&self) -> bool {
        self.typed.is_empty()
    }

    /// Enfonce ou relâche le caractère en cours quand son délai est écoulé.
    pub fn pump(&mut self, now: u64) {
        if now < self.next {
            return;
        }
        let Some(&(key, shift)) = self.typed.front() else {
            return;
        };
        self.pressing = !self.pressing;
        self.set(key, self.pressing);
        if shift {
            self.set(Key::SHIFT, self.pressing);
        }
        if !self.pressing {
            self.typed.pop_front();
        }
        self.next = now + TYPED_HOLD;
    }
}
