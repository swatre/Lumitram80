//! Chargement automatique : tape la commande, attend la fin de la bande, puis
//! lance le programme.

use trs80_core::autotype::{unescape, AutoType};
use trs80_core::video::{COLS, VIDEO_SIZE};
use trs80_core::{Trs80, CLOCK_HZ};
use trs80_media::Kind;

/// Adresse où la ROM garde la position du curseur.
const CURSOR: u16 = 0x4020;
const VIDEO_BASE: u16 = 0x3C00;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Progress {
    Running,
    Done,
    Failed,
}

enum Step {
    /// Attend une invite, présente depuis ce cycle.
    Prompt { seen: Option<u64> },
    /// La commande est tapée : attend le début puis la fin de la lecture.
    Reading {
        tape_start: usize,
        started: bool,
        /// Cycle où la bande a été vue arrêtée.
        stopped: Option<u64>,
    },
    /// Laisse finir la frappe de la commande de lancement.
    Starting,
}

pub struct Loading {
    command: String,
    kind: Kind,
    step: Step,
    typing: AutoType,
    deadline: u64,
}

impl Loading {
    pub fn new(machine: &Trs80, kind: Kind, command: String) -> Self {
        Self {
            command,
            kind,
            step: Step::Prompt { seen: None },
            typing: AutoType::default(),
            deadline: machine.cycles() + seconds(15),
        }
    }

    pub fn update(&mut self, machine: &mut Trs80) -> Progress {
        let now = machine.cycles();
        self.typing.feed(machine);
        let typed = self.typing.is_done() && machine.type_queue_empty();
        match &mut self.step {
            Step::Prompt { seen } => {
                let boot = at_memory_size(machine);
                if !boot && !at_ready(machine) {
                    *seen = None;
                    return if now > self.deadline {
                        Progress::Failed
                    } else {
                        Progress::Running
                    };
                }
                // La ROM affiche l'invite un peu avant de lire le clavier.
                if now < *seen.get_or_insert(now) + seconds(1) / 2 {
                    return Progress::Running;
                }
                // Elle ignore ensuite le clavier pendant son test mémoire.
                let start = if boot {
                    unescape(r"\n\w\w\w")
                } else {
                    String::new()
                };
                self.typing = AutoType::new(start + &self.command, now);
                self.step = Step::Reading {
                    tape_start: machine.tape_position(),
                    started: false,
                    stopped: None,
                };
                Progress::Running
            }
            Step::Reading {
                tape_start,
                started,
                stopped,
            } => {
                if !typed || machine.tape_motor() {
                    *started |= machine.tape_motor() && typed;
                    *stopped = None;
                    return Progress::Running;
                }
                // En lecture rapide, la bande peut défiler entre deux appels, et la
                // ROM n'a pas encore affiché son invite : l'attente part d'ici.
                let stopped = *stopped.get_or_insert(now);
                *started |= machine.tape_position() > *tape_start;
                let start = match self.kind {
                    _ if !*started => None,
                    Kind::System(_) => at_system_prompt(machine).then_some("/\n"),
                    _ => at_ready(machine).then_some("RUN\n"),
                };
                if let Some(start) = start {
                    self.typing = AutoType::new(start, now);
                    self.step = Step::Starting;
                } else if now > stopped + seconds(3) {
                    return Progress::Failed;
                }
                Progress::Running
            }
            Step::Starting if typed => Progress::Done,
            Step::Starting => Progress::Running,
        }
    }
}

const fn seconds(count: u64) -> u64 {
    count * CLOCK_HZ as u64
}

/// La ROM attend une réponse à MEM SIZE?, sans rien d'affiché dessous.
fn at_memory_size(machine: &Trs80) -> bool {
    machine.video().starts_with(b"MEM SIZE?") && machine.video()[COLS] == b' '
}

fn cursor(machine: &Trs80) -> Option<usize> {
    let address = u16::from_le_bytes([machine.peek(CURSOR), machine.peek(CURSOR + 1)]);
    let position = usize::from(address.checked_sub(VIDEO_BASE)?);
    (position < VIDEO_SIZE).then_some(position)
}

/// Le BASIC attend une commande : `>` en début de ligne, rien de tapé.
pub fn at_ready(machine: &Trs80) -> bool {
    cursor(machine).is_some_and(|at| at % COLS == 1 && machine.video()[at - 1] == b'>')
}

/// La commande SYSTEM attend un nom ou un lancement, après `*? `.
fn at_system_prompt(machine: &Trs80) -> bool {
    cursor(machine).is_some_and(|at| at >= 3 && machine.video()[at - 3..].starts_with(b"*?"))
}
