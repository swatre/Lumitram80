//! Clavier du PC vers la matrice du TRS-80. Une touche reste enfoncée tant que
//! l'utilisateur la tient, quelle que soit la disposition du clavier.

use std::hash::Hash;

use trs80_core::keyboard::{key_for_char, Key};
use trs80_core::{Trs80, CLOCK_HZ};

use crate::text::without_accent;

/// Durée minimale d'appui : la ROM filtre les contacts plus courts.
const MIN_HOLD: u64 = CLOCK_HZ as u64 / 20;

/// Sens d'une touche du PC.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum PcKey {
    /// Caractère produit, AltGr et majuscules compris.
    Char(char),
    Enter,
    Escape,
    Home,
    Backspace,
    Left,
    Right,
    Up,
    Down,
    PageUp,
    PageDown,
    Shift,
    Function(u8),
}

impl PcKey {
    /// Touche du TRS-80, et état de SHIFT si le caractère l'impose.
    fn target(self) -> Option<(Key, Option<bool>)> {
        let key = match self {
            // La flèche haut est aussi le signe puissance du BASIC.
            Self::Char('^' | '[') => return Some((Key::UP, Some(false))),
            Self::Char(' ') => Key::SPACE,
            Self::Char(c) => {
                let (key, shift) = key_for_char(without_accent(c))?;
                return Some((key, Some(shift)));
            }
            Self::Enter => Key::ENTER,
            Self::Escape => Key::BREAK,
            Self::Home => Key::CLEAR,
            Self::Backspace | Self::Left => Key::LEFT,
            Self::Right => Key::RIGHT,
            Self::Up => Key::UP,
            Self::Down => Key::DOWN,
            _ => return None,
        };
        Some((key, None))
    }
}

struct Held<Id> {
    id: Id,
    key: Key,
    shift: Option<bool>,
    since: u64,
    released: bool,
}

/// `Id` désigne la touche physique : le caractère peut changer entre l'appui et
/// le relâchement, si SHIFT est lâché avant.
pub struct Keys<Id> {
    held: Vec<Held<Id>>,
    shift: Vec<Id>,
}

impl<Id> Default for Keys<Id> {
    fn default() -> Self {
        Self {
            held: Vec::new(),
            shift: Vec::new(),
        }
    }
}

impl<Id: Copy + Eq + Hash> Keys<Id> {
    pub fn press(&mut self, machine: &mut Trs80, id: Id, key: PcKey) {
        if key == PcKey::Shift {
            self.shift.push(id);
        } else if let Some((key, shift)) = key.target() {
            self.held.retain(|held| held.id != id);
            let since = machine.cycles();
            self.held.push(Held {
                id,
                key,
                shift,
                since,
                released: false,
            });
            machine.set_key(key, true);
        }
        self.update_shift(machine);
    }

    pub fn release(&mut self, machine: &mut Trs80, id: Id) {
        self.shift.retain(|shift| *shift != id);
        if let Some(held) = self.held.iter_mut().find(|held| held.id == id) {
            held.released = true;
        }
        self.update(machine);
    }

    /// Relâche les touches lâchées depuis assez longtemps.
    pub fn update(&mut self, machine: &mut Trs80) {
        let now = machine.cycles();
        let done = |held: &Held<Id>| held.released && now >= held.since + MIN_HOLD;
        let (ended, held): (Vec<_>, Vec<_>) = self.held.drain(..).partition(done);
        self.held = held;
        for key in ended.into_iter().map(|held| held.key) {
            if self.held.iter().all(|held| held.key != key) {
                machine.set_key(key, false);
            }
        }
        self.update_shift(machine);
    }

    pub fn release_all(&mut self, machine: &mut Trs80) {
        for held in self.held.drain(..) {
            machine.set_key(held.key, false);
        }
        self.shift.clear();
        machine.set_key(Key::SHIFT, false);
    }

    /// Le dernier caractère tapé impose SHIFT, sinon c'est celui du PC.
    fn update_shift(&self, machine: &mut Trs80) {
        let imposed = self.held.iter().rev().find_map(|held| held.shift);
        machine.set_key(Key::SHIFT, imposed.unwrap_or(!self.shift.is_empty()));
    }
}
