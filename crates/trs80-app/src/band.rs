//! Bandeau de deux lignes sous la photo : état de la cassette et menu.

use crate::app::Action;
use crate::layout::{Rect, BAND_RATIO};
use crate::text::{Block, FULL_BLOCK, MIDDLE_BLOCK};
use crate::tube::phosphor;

const COLUMNS: usize = 124;
const CELL_W: usize = 6;
const W: usize = COLUMNS * CELL_W;
const H: usize = (W as f32 * BAND_RATIO) as usize;
const STATUS_Y: usize = 2;
const MENU_Y: usize = 16;
const DIM: f32 = 0.5;
const PROGRESS_COLUMN: usize = 83;
const PROGRESS_CELLS: usize = 24;
const BACKGROUND: f32 = 8.0;

/// Tout ce que le bandeau montre.
#[derive(Clone, PartialEq)]
pub struct Band {
    pub title: String,
    pub detail: String,
    /// Part de la bande déjà lue, de 0 à 1.
    pub progress: Option<f32>,
    pub state: &'static str,
    pub green: bool,
    pub menu: Vec<MenuItem>,
}

#[derive(Clone, PartialEq)]
pub struct MenuItem {
    pub key: &'static str,
    pub label: &'static str,
    pub lit: bool,
    pub action: Action,
}

impl MenuItem {
    fn width(&self) -> usize {
        (self.key.len() + 1 + self.label.len()) * CELL_W
    }
}

/// Premier point de chaque élément, répartis sur toute la largeur.
fn positions(menu: &[MenuItem]) -> Vec<usize> {
    let used: usize = menu.iter().map(MenuItem::width).sum();
    let free = (W - 2 * CELL_W).saturating_sub(used);
    let gaps = menu.len().saturating_sub(1).max(1);
    let mut left = CELL_W;
    let mut positions = Vec::with_capacity(menu.len());
    for (index, item) in menu.iter().enumerate() {
        positions.push(left + free * index / gaps);
        left += item.width();
    }
    positions
}

impl Band {
    /// Élément du menu sous un point, donné de 0 à 1 dans le bandeau.
    pub fn action_at(menu: &[MenuItem], x: f32, y: f32) -> Option<Action> {
        if (y * H as f32) < MENU_Y as f32 - 1.0 {
            return None;
        }
        let dot = (x * W as f32) as usize;
        let found = positions(menu).into_iter().zip(menu);
        found
            .filter(|(start, item)| (*start..start + item.width()).contains(&dot))
            .map(|(_, item)| item.action)
            .next()
    }

    pub fn draw(&self, frame: &mut [u32], width: usize, height: usize, area: Rect) {
        let mut block = Block::new(W, H);
        let mut write = |x: usize, y: usize, value: &str, level: f32| {
            block.write(x, y, value, level);
        };
        let end = if self.progress.is_some() {
            PROGRESS_COLUMN
        } else {
            COLUMNS - 9
        };
        let room = end - 3;
        let mut title: String = self.title.chars().take(room).collect();
        write(CELL_W, STATUS_Y, &title, 1.0);
        title.push_str("  ");
        let used = title.chars().count();
        if used + self.detail.chars().count() <= room {
            write((1 + used) * CELL_W, STATUS_Y, &self.detail, DIM);
        }
        if let Some(progress) = self.progress {
            let done = (progress * PROGRESS_CELLS as f32).round() as usize;
            let bar = |block: char, count: usize| block.to_string().repeat(count);
            write(
                PROGRESS_COLUMN * CELL_W,
                STATUS_Y,
                &bar(MIDDLE_BLOCK, PROGRESS_CELLS),
                DIM,
            );
            write(
                PROGRESS_COLUMN * CELL_W,
                STATUS_Y,
                &bar(FULL_BLOCK, done),
                1.0,
            );
        }
        write(
            (COLUMNS - 1 - self.state.len()) * CELL_W,
            STATUS_Y,
            self.state,
            1.0,
        );
        for (x, item) in positions(&self.menu).into_iter().zip(&self.menu) {
            write(x, MENU_Y, item.key, DIM);
            write(
                x + (item.key.len() + 1) * CELL_W,
                MENU_Y,
                item.label,
                if item.lit { 1.0 } else { DIM },
            );
        }

        block.draw(frame, width, height, area, phosphor(self.green), BACKGROUND);
    }
}
