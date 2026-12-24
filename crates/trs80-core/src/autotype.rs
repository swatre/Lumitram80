//! Texte tapé tout seul, au rythme de la file du clavier.

use alloc::string::String;

use crate::{Trs80, CLOCK_HZ};

/// Caractère qui attend une seconde émulée avant de continuer.
pub const PAUSE: char = '\u{7}';

#[derive(Default)]
pub struct AutoType {
    text: String,
    position: usize,
    next: u64,
}

impl AutoType {
    /// Commence à taper au cycle donné.
    pub fn new(text: impl Into<String>, start: u64) -> Self {
        Self {
            text: text.into(),
            position: 0,
            next: start,
        }
    }

    pub fn is_done(&self) -> bool {
        self.position >= self.text.len()
    }

    pub fn feed(&mut self, machine: &mut Trs80) {
        let now = machine.cycles();
        if now < self.next {
            return;
        }
        for c in self.text[self.position..].chars() {
            if machine.type_queue_full() {
                break;
            }
            self.position += c.len_utf8();
            if c == PAUSE {
                self.next = now + u64::from(CLOCK_HZ);
                break;
            }
            machine.type_char(c); // un caractère sans touche est ignoré
        }
    }
}

/// Dans un texte de commande, `\n` vaut ENTER et `\w` attend une seconde : la
/// ROM ignore le clavier pendant son test mémoire.
pub fn unescape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        let replacement = match (c, chars.peek()) {
            ('\\', Some('n')) => Some('\n'),
            ('\\', Some('w')) => Some(PAUSE),
            _ => None,
        };
        if replacement.is_some() {
            chars.next();
        }
        out.push(replacement.unwrap_or(c));
    }
    out
}
