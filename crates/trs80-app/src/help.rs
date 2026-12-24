//! Aide affichée dans le tube : sujets, pages d'un sujet, puis texte. La notice
//! est dans `aide.txt` : `= ` commence un sujet et `- ` une page.

use trs80_core::video::{COLS, ROWS, VIDEO_SIZE};

use crate::app::Folders;
use crate::text::{write_row, MIDDLE_BLOCK};

const TEXT: &str = include_str!("aide.txt");
const TOPIC: &str = "= ";
const PAGE: &str = "- ";
const FIRST_ROW: usize = 2;
/// Lignes disponibles entre le titre et le bas de l'écran.
const VISIBLE: usize = 12;

struct Topic {
    title: String,
    pages: Vec<Page>,
}

struct Page {
    title: String,
    lines: Vec<String>,
}

#[derive(Clone, Copy, PartialEq)]
enum Level {
    Topics,
    Pages,
    Text,
}

pub struct Help {
    topics: Vec<Topic>,
    level: Level,
    topic: usize,
    /// Page du sujet, sans valeur dans le premier menu.
    page: usize,
}

impl Help {
    pub fn new(folders: &Folders) -> Self {
        Self {
            topics: parse(folders),
            level: Level::Topics,
            topic: 0,
            page: 0,
        }
    }

    /// Change de ligne dans un menu, ou de page dans un texte.
    pub fn move_by(&mut self, delta: isize) {
        let last = self.count().saturating_sub(1);
        let place = self.place();
        *place = place.saturating_add_signed(delta).min(last);
    }

    /// Nombre de choix à ce niveau.
    fn count(&self) -> usize {
        match self.level {
            Level::Topics => self.topics.len(),
            Level::Pages | Level::Text => self.topics[self.topic].pages.len(),
        }
    }

    fn place(&mut self) -> &mut usize {
        match self.level {
            Level::Topics => &mut self.topic,
            Level::Pages | Level::Text => &mut self.page,
        }
    }

    /// Ouvre la ligne choisie, ou passe à la page suivante.
    pub fn enter(&mut self) {
        match self.level {
            Level::Topics => (self.level, self.page) = (Level::Pages, 0),
            Level::Pages => self.level = Level::Text,
            Level::Text => self.move_by(1),
        }
    }

    /// Remonte d'un niveau. Rend faux s'il n'y en a plus.
    pub fn back(&mut self) -> bool {
        self.level = match self.level {
            Level::Topics => return false,
            Level::Pages => Level::Topics,
            Level::Text => Level::Pages,
        };
        true
    }

    /// Clic sur une rangée : un choix, ou le retour en bas de l'écran. Rend
    /// faux si l'aide doit se fermer.
    pub fn click(&mut self, row: usize) -> bool {
        if row == ROWS - 1 {
            return self.back();
        }
        let choice = row.checked_sub(FIRST_ROW).filter(|c| *c < self.count());
        if let Some(choice) = choice.filter(|_| self.level != Level::Text) {
            *self.place() = choice;
            self.enter();
        }
        true
    }

    /// Contenu de la mémoire vidéo.
    pub fn screen(&self) -> [u8; VIDEO_SIZE] {
        let mut screen = [b' '; VIDEO_SIZE];
        let topic = &self.topics[self.topic];
        let titles = |titles: Vec<&String>, selected: usize| -> Vec<String> {
            let cursor = |index| if index == selected { '>' } else { ' ' };
            let lines = titles.iter().enumerate();
            lines
                .map(|(index, title)| format!("{} {title}", cursor(index)))
                .collect()
        };
        let choose = "Flèches et ENTER pour choisir, Échap pour";
        let (title, count, lines, footer) = match self.level {
            Level::Topics => (
                "Aide".to_string(),
                String::new(),
                titles(self.topics.iter().map(|t| &t.title).collect(), self.topic),
                format!("{choose} fermer"),
            ),
            Level::Pages => (
                format!("Aide : {}", topic.title),
                String::new(),
                titles(topic.pages.iter().map(|p| &p.title).collect(), self.page),
                format!("{choose} revenir"),
            ),
            Level::Text => (
                topic.pages[self.page].title.clone(),
                format!("{}/{}", self.page + 1, topic.pages.len()),
                topic.pages[self.page].lines.clone(),
                "Flèches pour changer de page, Échap pour revenir".to_string(),
            ),
        };
        write_row(&mut screen, 0, &title);
        write_row(&mut screen[COLS - count.len()..], 0, &count);
        write_row(&mut screen, 1, &MIDDLE_BLOCK.to_string().repeat(COLS));
        for (index, line) in lines.iter().take(VISIBLE).enumerate() {
            write_row(&mut screen, FIRST_ROW + index, line);
        }
        write_row(&mut screen, ROWS - 1, &footer);
        screen
    }
}

fn parse(folders: &Folders) -> Vec<Topic> {
    let mut topics: Vec<Topic> = Vec::new();
    for line in TEXT.lines() {
        if let Some(title) = line.strip_prefix(TOPIC) {
            topics.push(Topic {
                title: title.into(),
                pages: Vec::new(),
            });
            continue;
        }
        let Some(topic) = topics.last_mut() else {
            continue;
        };
        if let Some(title) = line.strip_prefix(PAGE) {
            topic.pages.push(Page {
                title: title.into(),
                lines: Vec::new(),
            });
        } else if let Some(page) = topic.pages.last_mut() {
            match line {
                "{cassettes}" => page.lines.extend(wrap(&folders.cassettes)),
                "{rom}" => page.lines.extend(wrap(&folders.roms)),
                _ => page.lines.push(line.into()),
            }
        }
    }
    // Les lignes vides avant le titre suivant ne font pas partie de la page.
    for page in topics.iter_mut().flat_map(|topic| &mut topic.pages) {
        while page.lines.last().is_some_and(String::is_empty) {
            page.lines.pop();
        }
    }
    topics
}

/// Chemin d'un dossier, sur deux lignes au plus.
fn wrap(folder: &std::path::Path) -> Vec<String> {
    let characters: Vec<char> = folder.display().to_string().chars().collect();
    let lines = characters.chunks(COLS).take(2);
    lines.map(|line| line.iter().collect()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::text::codes;

    /// Rien n'est coupé ni remplacé par un point d'interrogation, même avec de
    /// longs noms de dossiers.
    #[test]
    fn every_page_fits_the_screen() {
        let long = std::path::PathBuf::from("C:/DOSSIER".repeat(20));
        let help = Help::new(&Folders {
            cassettes: long.clone(),
            roms: long,
        });
        assert!((2..=VISIBLE).contains(&help.topics.len()));
        for topic in &help.topics {
            assert!(
                (1..=VISIBLE).contains(&topic.pages.len()),
                "{}",
                topic.title
            );
            for page in &topic.pages {
                let count = page.lines.len();
                assert!((1..=VISIBLE).contains(&count), "{} : {count}", page.title);
                let titles = [&topic.title, &page.title];
                for line in page.lines.iter().chain(titles) {
                    assert!(line.chars().count() <= COLS, "{line}");
                    let unknown = codes(line).filter(|c| *c == b'?').count();
                    assert_eq!(unknown, line.matches('?').count(), "{line}");
                }
            }
        }
    }
}
