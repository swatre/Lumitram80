//! Programmes BASIC, compactés ou en texte.

use crate::{start_tape, word};

/// Début du programme en Level II sans DOS.
const PROGRAM_START: u16 = 0x42E9;
const TAPE_HEADER: [u8; 4] = [0xD3, 0xD3, 0xD3, b'A'];
/// Premier octet d'un fichier enregistré par SAVE.
const TOKENIZED: u8 = 0xFF;
/// Fin de texte de CP/M et de TRSDOS.
const END_OF_TEXT: u8 = 0x1A;
/// Apostrophe de commentaire, rangée sous la forme `:REM'`.
const REM_QUOTE: u8 = 0xFB;

const KEYWORD_TABLE: u16 = 0x1650;
const KEYWORD_TABLE_LIMIT: u16 = 0x2000;
const FIRST_TOKEN: u8 = 0x80;

/// Mots-clés du BASIC et leurs codes, lus dans la ROM de la machine.
#[derive(Default)]
pub struct Keywords {
    words: Vec<(Vec<u8>, u8)>,
}

impl Keywords {
    /// Lit la table. Elle est vide si la ROM n'est pas celle du Level II.
    pub fn from_rom(read: impl Fn(u16) -> u8) -> Self {
        let mut words: Vec<(Vec<u8>, u8)> = Vec::new();
        for addr in KEYWORD_TABLE..KEYWORD_TABLE_LIMIT {
            let value = read(addr);
            if value == 0x80 {
                return Self { words };
            }
            // Le bit 7 marque la première lettre de chaque mot.
            if value & 0x80 != 0 {
                let Some(token) = FIRST_TOKEN.checked_add(words.len() as u8) else {
                    break;
                };
                words.push((vec![value & 0x7F], token));
            } else if let Some((word, _)) = words.last_mut() {
                word.push(value);
            } else {
                break;
            }
        }
        Self::default()
    }

    fn token(&self, word: &str) -> Option<u8> {
        let found = self.words.iter().find(|(w, _)| w == word.as_bytes());
        found.map(|(_, token)| *token)
    }

    /// Premier mot de la table placé au début du texte, avec sa longueur.
    fn match_start(&self, text: &[u8]) -> Option<(usize, u8)> {
        self.words
            .iter()
            .find(|(word, _)| {
                text.get(..word.len())
                    .is_some_and(|start| start.eq_ignore_ascii_case(word))
            })
            .map(|(word, token)| (word.len(), *token))
    }
}

pub fn to_tape(file: &[u8], keywords: &Keywords) -> Option<Vec<u8>> {
    if file.first() == Some(&TOKENIZED) {
        tokenized_to_tape(file)
    } else {
        text_to_tape(file, keywords)
    }
}

/// Reconnaît un programme compacté complet d'au moins une ligne.
pub fn is_tokenized_program(file: &[u8]) -> bool {
    file.first() == Some(&TOKENIZED)
        && word(file, 1).is_some_and(|next| next != 0)
        && tokenized_to_tape(file).is_some()
}

fn start_basic_tape() -> Vec<u8> {
    let mut tape = start_tape();
    tape.extend(TAPE_HEADER);
    tape
}

/// Avec la fin de la dernière ligne, cela fait trois zéros.
fn end_basic_tape(mut tape: Vec<u8>) -> Vec<u8> {
    tape.extend([0, 0]);
    tape
}

/// Les lignes sont chaînées par les adresses de la machine d'origine. L'écart
/// entre deux adresses donne la longueur de la ligne, même si elle contient du
/// code machine. Seule la première est mesurée, pour trouver l'adresse de base.
fn tokenized_to_tape(file: &[u8]) -> Option<Vec<u8>> {
    const FIRST_LINE: usize = 1;
    const LINE_HEADER: usize = 4;
    let body = FIRST_LINE + LINE_HEADER;
    if file.len() < body + 1 {
        return None;
    }
    let first_length = file[body..].iter().position(|b| *b == 0);
    let first_end = first_length.map_or(file.len(), |length| body + length);
    let base = i64::from(word(file, FIRST_LINE)?) - (first_end + 1 - FIRST_LINE) as i64;

    let mut tape = start_basic_tape();
    let mut position = FIRST_LINE;
    while let Some(next) = word(file, position) {
        if next == 0 {
            break;
        }
        let from_base = i64::from(next) - base;
        let end = usize::try_from(from_base + FIRST_LINE as i64).ok()?;
        if end <= position + LINE_HEADER || end > file.len() {
            return None;
        }
        let address = (from_base + i64::from(PROGRAM_START)) as u16;
        tape.extend(address.to_le_bytes());
        tape.extend(&file[position + 2..end]);
        position = end;
    }
    Some(end_basic_tape(tape))
}

fn text_to_tape(file: &[u8], keywords: &Keywords) -> Option<Vec<u8>> {
    if keywords.words.is_empty() {
        return None;
    }
    let text = file.split(|b| *b == END_OF_TEXT).next()?;
    let mut tape = start_basic_tape();
    let mut address = PROGRAM_START;
    let mut any_line = false;
    for line in text.split(|b| matches!(b, b'\n' | b'\r')) {
        // Un texte sans numéro de ligne ne peut pas être rangé.
        let Some((number, statement)) = split_number(line) else {
            continue;
        };
        let body = crunch(statement, keywords);
        address = address.checked_add(u16::try_from(body.len() + 5).ok()?)?;
        tape.extend(address.to_le_bytes());
        tape.extend(number.to_le_bytes());
        tape.extend(body);
        tape.push(0);
        any_line = true;
    }
    any_line.then(|| end_basic_tape(tape))
}

/// Sépare le numéro de ligne et l'espace qui le suit.
fn split_number(line: &[u8]) -> Option<(u16, &[u8])> {
    const MAX_LINE: u32 = 65530;
    let indent = line.iter().take_while(|b| **b == b' ').count();
    let line = &line[indent..];
    let mut number = 0u32;
    let mut digits = 0;
    while let Some(digit) = line.get(digits).filter(|b| b.is_ascii_digit()) {
        if number >= MAX_LINE {
            break;
        }
        number = number * 10 + u32::from(digit - b'0');
        digits += 1;
    }
    if digits == 0 {
        return None;
    }
    let rest = &line[digits..];
    Some((number as u16, rest.strip_prefix(b" ").unwrap_or(rest)))
}

/// Remplace les mots-clés par leur code, avec les règles de la ROM : rien dans
/// les chaînes, les commentaires et les DATA.
fn crunch(text: &[u8], keywords: &Keywords) -> Vec<u8> {
    #[derive(PartialEq)]
    enum State {
        Code,
        Text,
        Data,
        Remark,
    }
    let rem = keywords.token("REM");
    let data = keywords.token("DATA");
    let print = keywords.token("PRINT");
    let otherwise = keywords.token("ELSE");

    let mut out = Vec::with_capacity(text.len());
    let mut state = State::Code;
    // Une chaîne ouverte dans un DATA y revient en se fermant.
    let mut after_text = State::Code;
    let mut position = 0;
    while let Some(&c) = text.get(position) {
        position += 1;
        match state {
            State::Remark => out.push(c),
            State::Text => {
                out.push(c);
                if c == b'"' {
                    state = std::mem::replace(&mut after_text, State::Code);
                }
            }
            _ if c == b'"' => {
                out.push(c);
                after_text = std::mem::replace(&mut state, State::Text);
            }
            State::Data => {
                out.push(c);
                if c == b':' {
                    state = State::Code;
                }
            }
            State::Code if c == b'\'' => {
                out.extend([b':', rem.unwrap_or(0), REM_QUOTE]);
                state = State::Remark;
            }
            State::Code if c == b'?' => out.push(print.unwrap_or(0)),
            State::Code => {
                let Some((length, token)) = keywords.match_start(&text[position - 1..]) else {
                    out.push(c.to_ascii_uppercase());
                    continue;
                };
                if Some(token) == otherwise && out.last() != Some(&b':') {
                    out.push(b':');
                }
                out.push(token);
                if Some(token) == rem {
                    state = State::Remark;
                } else if Some(token) == data {
                    state = State::Data;
                }
                position += length - 1;
            }
        }
    }
    out
}
