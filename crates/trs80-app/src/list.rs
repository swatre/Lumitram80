//! Liste des cassettes, affichée dans le tube en 64 x 16.

use trs80_core::video::{COLS, ROWS, VIDEO_SIZE};
use trs80_media::Program;

use crate::text::{write_row, MIDDLE_BLOCK};

const FIRST_ROW: usize = 2;
const VISIBLE: usize = 12;

pub struct List {
    programs: Vec<Program>,
    folder: String,
    selected: usize,
    first: usize,
}

impl List {
    pub fn new(programs: Vec<Program>, folder: String) -> Self {
        Self {
            programs,
            folder,
            selected: 0,
            first: 0,
        }
    }

    pub fn move_by(&mut self, delta: isize) {
        let last = self.programs.len().saturating_sub(1);
        self.selected = self.selected.saturating_add_signed(delta).min(last);
        self.first = self
            .first
            .clamp((self.selected + 1).saturating_sub(VISIBLE), self.selected);
    }

    pub fn page(&mut self, direction: isize) {
        self.move_by(direction * VISIBLE as isize);
    }

    pub fn selected(&self) -> Option<&Program> {
        self.programs.get(self.selected)
    }

    /// Choisit le programme affiché sur cette rangée de l'écran.
    pub fn select_row(&mut self, row: usize) -> bool {
        let Some(offset) = row
            .checked_sub(FIRST_ROW)
            .filter(|offset| *offset < VISIBLE)
        else {
            return false;
        };
        let found = self.first + offset < self.programs.len();
        if found {
            self.selected = self.first + offset;
        }
        found
    }

    /// Contenu de la mémoire vidéo.
    pub fn screen(&self) -> [u8; VIDEO_SIZE] {
        let mut screen = [b' '; VIDEO_SIZE];
        let mut line = |row: usize, text: &str| write_row(&mut screen, row, text);
        let title = "CASSETTES";
        let position = if self.programs.is_empty() {
            0
        } else {
            self.selected + 1
        };
        let count = format!("{position}/{}", self.programs.len());
        line(
            0,
            &format!("{title}{count:>width$}", width = COLS - title.len()),
        );
        line(1, &MIDDLE_BLOCK.to_string().repeat(COLS));
        if self.programs.is_empty() {
            line(3, "AUCUN PROGRAMME DANS LE DOSSIER");
            line(4, &self.folder);
            line(6, "ON PEUT AUSSI GLISSER UN FICHIER SUR LA FENETRE.");
        }
        for (offset, program) in self
            .programs
            .iter()
            .skip(self.first)
            .take(VISIBLE)
            .enumerate()
        {
            let cursor = if self.first + offset == self.selected {
                '>'
            } else {
                ' '
            };
            line(
                FIRST_ROW + offset,
                &format!("{cursor} {}", program.display_name()),
            );
        }
        line(
            ROWS - 1,
            "FLECHES ET ENTER POUR CHOISIR, ECHAP POUR REVENIR",
        );
        screen
    }
}
