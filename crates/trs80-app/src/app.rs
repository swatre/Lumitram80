//! Comportement du programme, sans fenêtre ni carte son.

use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use trs80_core::video::{self, CHAR_H, COLS, SCREEN_H, SCREEN_W, VIDEO_SIZE};
use trs80_core::{Trs80, CLOCK_HZ};
use trs80_media::{scan, Cassette, Keywords, Kind, Program, ROM_A_SIZE};
use winit::keyboard::PhysicalKey;

pub use crate::keys::PcKey;

use crate::band::{Band, MenuItem};
use crate::board::{self, Look};
use crate::help::Help;
use crate::keys::Keys;
use crate::layout::{button_at, Button, View, DOUBLE_CLICK, GLASS, SCREEN};
use crate::list::List;
use crate::loading::{at_ready, Loading, Progress};
use crate::painter::Controls;
use crate::roms::{self, Roms};
use crate::settings::{Settings, MAX_LEVEL};
use crate::text::{FULL_BLOCK, MIDDLE_BLOCK};
use crate::tube::Light;

const RAM: usize = 48 * 1024;

/// Retard rattrapé au plus après un blocage, par exemple un déplacement de la
/// fenêtre.
const MAX_ELAPSED: f64 = 0.1;
/// Temps pour que le tube atteigne sa pleine lumière.
const WARM_UP: f64 = 0.8;
const MESSAGE_TIME: f64 = 3.0;
/// Durée d'une avance rapide sur toute la bande, touche FF tenue.
const FORWARD_TIME: f64 = 8.0;
const BITS_PER_SECOND: usize = 500;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    /// Ouvre ou ferme l'aide.
    Help,
    Power,
    Cassettes,
    Load,
    Color,
    TapeSpeed,
    CpuSpeed,
    Rewind,
    Sound,
    Effect,
    Zoom,
    Reset,
    /// Montre ou quitte la page des ROM.
    Roms,
    RomFolder,
}

/// Ce que seule la fenêtre peut faire.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Request {
    ChooseRoms,
    OpenFolder(PathBuf),
}

/// Dossiers de l'utilisateur.
#[derive(Clone, Debug)]
pub struct Folders {
    pub cassettes: PathBuf,
    pub roms: PathBuf,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MouseButton {
    Left,
    Right,
}

/// Cassette insérée. Ses données sont dans la machine.
struct Inserted {
    label: String,
    kind: Kind,
    command: String,
}

/// Touche REC enclenchée, cassette vierge en place.
#[derive(Default)]
struct Recording {
    data: Vec<u8>,
    /// Fichier créé par cet enregistrement, complété à chaque nouvelle écriture.
    file: Option<PathBuf>,
}

pub struct App {
    machine: Trs80,
    power: bool,
    /// Durée depuis l'allumage du tube.
    warm: f64,
    /// Cycles dus pour garder la vitesse d'origine.
    budget: f64,
    time: f64,
    roms: Roms,
    /// Page des ROM affichée, avec son dernier message.
    board: Option<String>,
    request: Option<Request>,
    keywords: Keywords,
    settings: Settings,
    settings_file: Option<PathBuf>,
    folders: Folders,
    cassette: Option<Inserted>,
    /// Touche PLAY enclenchée.
    play: bool,
    record: Option<Recording>,
    loading: Option<Loading>,
    list: Option<List>,
    /// Aide, affichée par-dessus la liste ou la page des ROM.
    help: Option<Help>,
    keys: Keys<PhysicalKey>,
    zoom: bool,
    pressed: Option<Button>,
    last_click: f64,
    message: Option<(String, f64)>,
    forward: f64,
    reel_angle: f64,
    last_position: usize,
    has_audio: bool,
}

impl App {
    /// Sans fichier de réglages, rien n'est enregistré. S'il manque une ROM,
    /// le programme s'ouvre sur la page qui les demande.
    pub fn new(folders: Folders, settings_file: Option<PathBuf>) -> Self {
        let mut app = Self {
            machine: Trs80::new(RAM),
            roms: Roms::default(),
            board: None,
            request: None,
            keywords: Keywords::default(),
            power: false,
            warm: 0.0,
            budget: 0.0,
            time: 0.0,
            settings: settings_file
                .as_deref()
                .map(Settings::load)
                .unwrap_or_default(),
            settings_file,
            folders,
            cassette: None,
            play: false,
            record: None,
            loading: None,
            list: None,
            help: None,
            keys: Keys::default(),
            zoom: false,
            pressed: None,
            last_click: f64::NEG_INFINITY,
            message: None,
            forward: 0.0,
            reel_angle: 0.0,
            last_position: 0,
            has_audio: false,
        };
        app.read_rom_folder();
        if !app.has_roms() {
            app.open_board();
        }
        app
    }

    pub fn machine(&self) -> &Trs80 {
        &self.machine
    }

    pub fn is_on(&self) -> bool {
        self.power
    }

    pub fn is_zoomed(&self) -> bool {
        self.zoom && !self.board_shown()
    }

    pub fn list_open(&self) -> bool {
        self.list.is_some()
    }

    pub fn help_open(&self) -> bool {
        self.help.is_some()
    }

    /// L'aide s'affiche dans le tube, à la place de la page des ROM.
    fn board_shown(&self) -> bool {
        self.board.is_some() && self.help.is_none()
    }

    pub fn is_loading(&self) -> bool {
        self.loading.is_some()
    }

    pub fn is_recording(&self) -> bool {
        self.record.is_some()
    }

    pub fn cassette_label(&self) -> Option<&str> {
        self.cassette.as_ref().map(|c| c.label.as_str())
    }

    // ---- Temps ----------------------------------------------------------

    /// Fait avancer le programme du temps écoulé. `turbo` est le temps de
    /// calcul accordé à la lecture rapide d'une cassette.
    pub fn advance(&mut self, elapsed: f64, turbo: Duration) {
        let elapsed = elapsed.clamp(0.0, MAX_ELAPSED);
        self.time += elapsed;
        if self
            .message
            .as_ref()
            .is_some_and(|(_, end)| self.time >= *end)
        {
            self.message = None;
        }
        self.wind_forward(elapsed);
        // L'aide, la liste et la page des ROM mettent la machine en pause.
        if self.power && !self.is_paused() {
            self.warm += elapsed;
            self.budget += elapsed * f64::from(CLOCK_HZ);
            // La dernière instruction dépasse un peu : c'est à rendre ensuite.
            let start = self.machine.cycles();
            self.machine.set_clock((self.warm * 10.0 % 250.0) as u8);
            self.machine.run(self.budget as u32);
            self.budget -= (self.machine.cycles() - start) as f64;
            self.run_fast(turbo);
            self.collect_recording();
            self.keys.update(&mut self.machine);
            self.update_loading();
        }
        self.turn_reels(elapsed);
    }

    /// Va plus vite que la vraie machine, pendant le temps de calcul donné.
    fn run_fast(&mut self, turbo: Duration) {
        let start = Instant::now();
        while self.is_fast() && start.elapsed() < turbo {
            self.machine.run(CLOCK_HZ / 1000);
        }
    }

    /// Tant que la bande défile, c'est elle qui donne le rythme : un processeur
    /// plus rapide ne saurait plus la lire. Le chargement automatique, lui, tape
    /// au rythme de la ROM. Un programme peut demander la vitesse lui-même.
    fn is_fast(&self) -> bool {
        if self.tape_running() {
            self.settings.fast_tape
        } else {
            (self.settings.fast_cpu || self.machine.wants_speed()) && self.loading.is_none()
        }
    }

    fn is_paused(&self) -> bool {
        self.help.is_some() || self.list.is_some() || self.board.is_some()
    }

    /// La bande défile, en lecture ou en enregistrement.
    fn tape_running(&self) -> bool {
        self.machine.tape_running() || (self.record.is_some() && self.machine.tape_motor())
    }

    /// Range ce que la ROM vient d'écrire sur la bande.
    fn collect_recording(&mut self) {
        let Some(mut cassette) = self.machine.take_recording().and_then(Cassette::recorded) else {
            return;
        };
        let Some(record) = &mut self.record else {
            self.say(match cassette.kind {
                Kind::Saved(_) => "PERDU : ENFONCER REC AVANT ENTER",
                _ => "PERDU : ENFONCER REC AVANT CSAVE",
            });
            return;
        };
        // Les données d'un programme arrivent en plusieurs fois.
        record.data.append(&mut cassette.data);
        cassette.data.clone_from(&record.data);
        let saved = match &record.file {
            Some(file) => {
                cassette.label = file_name(file);
                fs::write(file, &cassette.data)
            }
            None => cassette
                .save_new(&self.folders.cassettes)
                .map(|file| record.file = Some(file)),
        };
        match saved {
            Ok(()) => self.say(&format!("ENREGISTRE : {}", cassette.label)),
            Err(error) => {
                cassette.label = "SANS FICHIER".into();
                self.say(&format!("ENREGISTREMENT IMPOSSIBLE : {}", reason(&error)));
            }
        }
        // Un programme tient en une fois. Une autre écriture irait à la suite, et
        // PLAY relirait l'ancienne version.
        if cassette.kind != Kind::Unknown {
            self.record = None;
        }
        self.place(cassette);
    }

    fn update_loading(&mut self) {
        let Some(loading) = &mut self.loading else {
            return;
        };
        match loading.update(&mut self.machine) {
            Progress::Running => return,
            Progress::Done => {}
            Progress::Failed => self.say("ERREUR DE CHARGEMENT"),
        }
        self.loading = None;
        self.play = false;
    }

    fn wind_forward(&mut self, elapsed: f64) {
        if self.pressed != Some(Button::Forward) {
            return;
        }
        self.forward += elapsed / FORWARD_TIME * self.machine.tape_length() as f64;
        let bits = self.forward as usize;
        self.forward -= bits as f64;
        self.machine.seek_tape(self.machine.tape_position() + bits);
    }

    fn turn_reels(&mut self, elapsed: f64) {
        let position = self.machine.tape_position();
        if position > self.last_position || (self.record.is_some() && self.tape_running()) {
            let fast = self.settings.fast_tape || self.pressed == Some(Button::Forward);
            let speed = if fast { 9.0 } else { 2.0 };
            self.reel_angle = (self.reel_angle + elapsed * speed) % std::f64::consts::TAU;
        }
        self.last_position = position;
    }

    // ---- Son ------------------------------------------------------------

    pub fn enable_audio(&mut self, rate: u32) {
        self.machine.enable_audio(rate);
        self.has_audio = true;
    }

    /// Son produit depuis le dernier appel, ou `None` s'il doit se taire.
    pub fn take_sound(&mut self) -> Option<Vec<f32>> {
        if !self.has_audio {
            return None;
        }
        let mut sound = Vec::new();
        let mut chunk = [0i16; 2048];
        loop {
            let count = self.machine.read_audio(&mut chunk);
            if count == 0 {
                break;
            }
            sound.extend_from_slice(&chunk[..count]);
        }
        if !self.settings.sound || !self.power || self.is_paused() || self.is_fast() {
            return None;
        }
        // L'oreille entend les écarts de volume de façon logarithmique.
        let level = f32::from(self.settings.volume) / f32::from(MAX_LEVEL);
        let gain = level * level * 1.5 / 32768.0;
        Some(sound.into_iter().map(|s| f32::from(s) * gain).collect())
    }

    // ---- Commandes ------------------------------------------------------

    pub fn perform(&mut self, action: Action) {
        // Les réglages s'essaient sans quitter l'aide. Le reste la ferme.
        let keeps_help = matches!(
            action,
            Action::Help
                | Action::Color
                | Action::TapeSpeed
                | Action::CpuSpeed
                | Action::Sound
                | Action::Effect
                | Action::Zoom
        );
        if !keeps_help && self.help.take().is_some() {
            // Ce qui était sous l'aide revient, sans être refermé aussitôt.
            let list = action == Action::Cassettes && self.list.is_some();
            if list || self.board.is_some() {
                return;
            }
        }
        match action {
            Action::Help => self.toggle_help(),
            Action::Roms if self.board.is_some() => self.board = None,
            Action::Roms => self.open_board(),
            Action::RomFolder => {
                self.request = Some(Request::OpenFolder(self.folders.roms.clone()));
            }
            // La page des ROM cache les autres commandes.
            _ if self.board.is_some() => {}
            Action::Power | Action::Reset if !self.has_roms() => self.open_board(),
            Action::Power if self.power => self.power_off(),
            Action::Power => self.power_on(),
            Action::Cassettes if self.list.is_some() => self.list = None,
            Action::Cassettes => self.open_list(),
            Action::Load => self.load(),
            Action::Rewind => self.machine.rewind_tape(),
            Action::Zoom => self.zoom = !self.zoom,
            Action::Reset if self.power => self.restart(),
            Action::Reset => {}
            Action::Color => self.change(|s| s.green = !s.green),
            Action::TapeSpeed => self.change(|s| s.fast_tape = !s.fast_tape),
            Action::CpuSpeed => self.change(|s| s.fast_cpu = !s.fast_cpu),
            Action::Sound => self.change(|s| s.sound = !s.sound),
            Action::Effect => self.change(|s| s.effect = !s.effect),
        }
    }

    fn toggle_help(&mut self) {
        self.keys.release_all(&mut self.machine);
        self.help = match self.help {
            Some(_) => None,
            None => Some(Help::new(&self.folders)),
        };
    }

    // ---- ROM ------------------------------------------------------------

    pub fn has_roms(&self) -> bool {
        self.roms.complete().is_some()
    }

    fn open_board(&mut self) {
        self.keys.release_all(&mut self.machine);
        self.list = None;
        self.board = Some(String::new());
    }

    /// Relit le dossier : l'utilisateur peut y avoir déposé les fichiers.
    fn read_rom_folder(&mut self) {
        self.roms = Roms::load(&self.folders.roms);
        self.fit_roms();
    }

    /// Met les ROM dans la machine, si elles y sont toutes.
    fn fit_roms(&mut self) {
        if let Some((a, b)) = self.roms.complete() {
            self.machine.load_rom(&a.data, 0);
            self.machine.load_rom(&b.data, ROM_A_SIZE);
            self.keywords = Keywords::from_rom(|addr| self.machine.peek(addr));
        }
    }

    /// Installe les ROM trouvées dans ces fichiers, chacune à sa place.
    pub fn add_rom_files(&mut self, files: &[PathBuf]) {
        let mut note = String::new();
        for file in files {
            let found = match roms::read(file) {
                Ok(found) => found,
                Err(error) => {
                    note = format!("{} : {}", file_name(file), reason(&error));
                    continue;
                }
            };
            if found.is_empty() {
                note = format!("{} N'EST PAS UNE ROM LEVEL II.", file_name(file));
            }
            for rom in found {
                if self.power {
                    self.power_off();
                }
                if let Err(error) = roms::save(&self.folders.roms, &rom) {
                    note = format!("COPIE IMPOSSIBLE : {}", reason(&error));
                }
                self.roms.install(rom);
            }
        }
        self.fit_roms();
        self.board = Some(note);
    }

    /// Fichier glissé sur la fenêtre.
    pub fn drop_file(&mut self, path: &Path) {
        self.help = None;
        if self.board.is_some() {
            self.add_rom_files(&[path.into()]);
        } else {
            self.insert_file(path);
        }
    }

    pub fn take_request(&mut self) -> Option<Request> {
        self.request.take()
    }

    /// La fenêtre retrouve le clavier, peut-être après une visite du dossier.
    pub fn focus_gained(&mut self) {
        if self.board.is_some() && !self.has_roms() {
            self.read_rom_folder();
        }
    }

    pub(crate) fn board(&self) -> Option<Look> {
        let note = self.board.as_ref().filter(|_| self.board_shown());
        note.map(|note| Look {
            a: self.roms.a.as_ref().map(|rom| rom.verified),
            b: self.roms.b.as_ref().map(|rom| rom.verified),
            note: note.clone(),
            folder: self.folders.roms.display().to_string(),
            green: self.settings.green,
        })
    }

    fn power_on(&mut self) {
        self.power = true;
        self.warm = 0.0;
        self.budget = 0.0;
        self.restart();
    }

    fn power_off(&mut self) {
        self.power = false;
        self.list = None;
        self.restart();
    }

    /// Démarrage à froid, bande rembobinée.
    fn restart(&mut self) {
        self.record = None;
        self.loading = None;
        self.play = false;
        self.keys.release_all(&mut self.machine);
        self.machine.reset();
        self.machine.rewind_tape();
        self.machine.set_tape_stopped(false);
    }

    fn open_list(&mut self) {
        self.keys.release_all(&mut self.machine);
        let folder = self.folders.cassettes.display().to_string();
        self.list = Some(List::new(scan(&self.folders.cassettes), folder));
    }

    fn choose_selected(&mut self) {
        let program = self.list.as_ref().and_then(List::selected).cloned();
        if let Some(program) = program {
            self.list = None;
            if !self.has_roms() {
                self.open_board();
                return;
            }
            self.insert(&program);
        }
    }

    pub fn insert_file(&mut self, path: &Path) {
        if !self.has_roms() {
            self.open_board(); // la conversion des programmes lit la ROM
            return;
        }
        self.list = None;
        self.insert(&Program::new(path));
    }

    fn insert(&mut self, program: &Program) {
        self.eject();
        match Cassette::load(program, &self.keywords) {
            Ok(cassette) => {
                self.place(cassette);
            }
            Err(error) => {
                self.say(&format!("{} : {}", program.display_name(), reason(&error)));
            }
        }
    }

    fn place(&mut self, cassette: Cassette) {
        self.cassette = Some(Inserted {
            command: cassette.load_command(),
            label: cassette.label,
            kind: cassette.kind,
        });
        self.machine.insert_tape(cassette.data);
        self.last_position = 0;
    }

    /// Touche REC : la cassette en place est retirée, jamais effacée.
    fn start_recording(&mut self) {
        if !self.power {
            self.say("ALLUMER D'ABORD LA MACHINE");
        } else if self.record.is_none() {
            self.list = None;
            self.eject();
            self.record = Some(Recording::default());
        }
    }

    fn eject(&mut self) {
        self.stop();
        self.cassette = None;
        self.machine.eject_tape();
    }

    fn stop(&mut self) {
        if self
            .record
            .take()
            .is_some_and(|record| record.file.is_none())
        {
            self.say("RIEN N'A ETE ENREGISTRE");
        }
        self.play = false;
        self.loading = None;
        self.machine.set_tape_stopped(true);
    }

    /// Touche PLAY : reprend la lecture en cours, ou charge et lance.
    fn load(&mut self) {
        if !self.has_roms() {
            self.open_board();
            return;
        }
        self.list = None;
        if self.record.is_some() {
            self.stop();
        }
        let Some(cassette) = &self.cassette else {
            self.open_list();
            return;
        };
        if self.loading.is_some() {
            return;
        }
        let (kind, command) = (cassette.kind.clone(), cassette.command.clone());
        if let Kind::Saved(game) = &kind {
            // C'est au jeu de la lire. PLAY la reprend du début, sauf en marche.
            if !self.machine.tape_running() {
                self.machine.rewind_tape();
            }
            if !self.power || at_ready(&self.machine) {
                self.say(&format!("CHARGER D'ABORD LE JEU : {game}"));
                return;
            }
        }
        self.machine.set_tape_stopped(false);
        self.play = true;
        if self.power && self.machine.tape_motor() {
            return; // la ROM attend déjà la bande
        }
        if self.machine.tape_position() >= self.machine.tape_length() {
            self.machine.rewind_tape();
        }
        if self.power && matches!(kind, Kind::Unknown | Kind::Saved(_)) {
            return; // des données : c'est au programme de les demander
        }
        if !self.power {
            self.power_on();
        } else if !at_ready(&self.machine) {
            // Un programme tourne : il serait remplacé de toute façon.
            self.restart();
        }
        self.play = true;
        self.loading = Some(Loading::new(&self.machine, kind, command));
    }

    fn change(&mut self, edit: impl FnOnce(&mut Settings)) {
        edit(&mut self.settings);
        if let Some(path) = &self.settings_file {
            if self.settings.save(path).is_err() {
                self.say("REGLAGES NON ENREGISTRES");
            }
        }
    }

    fn turn_knob(&mut self, button: Button, up: bool) {
        let step = |level: u8, lowest: u8| {
            let next = if up {
                level + 1
            } else {
                level.saturating_sub(1)
            };
            next.clamp(lowest, MAX_LEVEL)
        };
        let gauge = |name: &str, level: u8| {
            let bar = |block: char, count: u8| block.to_string().repeat(count.into());
            format!(
                "{name} {}{}",
                bar(FULL_BLOCK, level),
                bar(MIDDLE_BLOCK, MAX_LEVEL - level)
            )
        };
        match button {
            Button::Brightness => {
                self.change(|s| s.brightness = step(s.brightness, 1));
                self.say(&gauge("LUMINOSITE", self.settings.brightness));
            }
            Button::Volume => {
                self.change(|s| s.volume = step(s.volume, 0));
                self.say(&gauge("VOLUME", self.settings.volume));
            }
            Button::Color => self.change(|s| s.green = !s.green),
            _ => {}
        }
    }

    fn say(&mut self, text: &str) {
        self.message = Some((text.into(), self.time + MESSAGE_TIME));
    }

    // ---- Clavier --------------------------------------------------------

    pub fn key_down(&mut self, id: PhysicalKey, key: PcKey) {
        let action = match key {
            PcKey::Function(1) => Some(Action::Help),
            PcKey::Function(2) => Some(Action::Cassettes),
            PcKey::Function(3) => Some(Action::Load),
            PcKey::Function(4) => Some(Action::TapeSpeed),
            PcKey::Function(5) => Some(Action::Rewind),
            PcKey::Function(6) => Some(Action::Sound),
            PcKey::Function(7) => Some(Action::Effect),
            PcKey::Function(8) if self.board_shown() => Some(Action::RomFolder),
            PcKey::Function(8) => Some(Action::CpuSpeed),
            PcKey::Function(9) => Some(Action::Roms),
            PcKey::Function(10) => Some(Action::Color),
            PcKey::Function(11) => Some(Action::Zoom),
            PcKey::Function(12) => Some(Action::Reset),
            _ => None,
        };
        if let Some(action) = action {
            self.perform(action);
        } else if let Some(help) = &mut self.help {
            match key {
                PcKey::Up | PcKey::Left | PcKey::PageUp => help.move_by(-1),
                PcKey::Down | PcKey::Right | PcKey::PageDown => help.move_by(1),
                PcKey::Enter => help.enter(),
                PcKey::Escape if !help.back() => self.help = None,
                _ => {}
            }
        } else if self.board.is_some() {
            if matches!(key, PcKey::Enter | PcKey::Escape) {
                self.board = None;
            }
        } else if let Some(list) = &mut self.list {
            match key {
                PcKey::Up => list.move_by(-1),
                PcKey::Down => list.move_by(1),
                PcKey::PageUp => list.page(-1),
                PcKey::PageDown => list.page(1),
                PcKey::Escape => self.list = None,
                PcKey::Enter => self.choose_selected(),
                _ => {}
            }
        } else if self.power {
            self.keys.press(&mut self.machine, id, key);
        } else if key == PcKey::Enter {
            self.perform(Action::Power);
        }
    }

    pub fn key_up(&mut self, id: PhysicalKey) {
        self.keys.release(&mut self.machine, id);
    }

    /// La fenêtre n'a plus le clavier ni la souris.
    pub fn focus_lost(&mut self) {
        self.keys.release_all(&mut self.machine);
        self.pressed = None;
    }

    // ---- Souris ---------------------------------------------------------

    pub fn mouse_down(&mut self, view: &View, x: f32, y: f32, mouse: MouseButton) {
        if view.band.contains(x, y) {
            let (u, v) = (
                (x - view.band.x) / view.band.w,
                (y - view.band.y) / view.band.h,
            );
            let action = Band::action_at(&self.menu(), u, v);
            if let Some(action) = action.filter(|_| mouse == MouseButton::Left) {
                self.perform(action);
            }
            return;
        }
        if !view.picture.contains(x, y) {
            return;
        }
        let (x, y) = view.to_image(x, y);
        if self.board_shown() {
            if board::socket_at(x, y).is_some() && mouse == MouseButton::Left {
                self.request = Some(Request::ChooseRoms);
            }
        } else if let Some(button) = button_at(x, y) {
            self.press_button(button, mouse);
        } else if GLASS.contains(x, y) && mouse == MouseButton::Left {
            self.click_screen(y);
        }
    }

    fn click_screen(&mut self, y: f32) {
        let row = ((y - SCREEN.y) / SCREEN.h * SCREEN_H as f32 / CHAR_H as f32).floor();
        if let Some(help) = &mut self.help {
            if row >= 0.0 && !help.click(row as usize) {
                self.help = None;
            }
            self.last_click = f64::NEG_INFINITY;
        } else if let Some(list) = &mut self.list {
            if row >= 0.0 && list.select_row(row as usize) {
                self.choose_selected();
            }
            // Le clic suivant ne doit pas compter comme un double-clic.
            self.last_click = f64::NEG_INFINITY;
        } else if self.time - self.last_click < DOUBLE_CLICK {
            self.zoom = !self.zoom;
            self.last_click = f64::NEG_INFINITY;
        } else {
            self.last_click = self.time;
        }
    }

    fn press_button(&mut self, button: Button, mouse: MouseButton) {
        let left = mouse == MouseButton::Left;
        if matches!(button, Button::Brightness | Button::Color | Button::Volume) {
            self.turn_knob(button, left);
            return;
        }
        if !left {
            return;
        }
        if self.help.take().is_some() && self.board.is_some() {
            return; // retour à la page des ROM
        }
        self.pressed = Some(button);
        match button {
            Button::Power => self.perform(Action::Power),
            Button::Play => self.load(),
            Button::Rewind => self.perform(Action::Rewind),
            Button::Stop => self.stop(),
            Button::Eject => {
                self.eject();
                self.open_list();
            }
            Button::Record => self.start_recording(),
            Button::Forward => self.forward = 0.0,
            Button::Brightness | Button::Color | Button::Volume => {}
        }
    }

    pub fn mouse_up(&mut self) {
        self.pressed = None;
    }

    /// Molette : vers le haut si `up` est vrai.
    pub fn wheel(&mut self, view: &View, x: f32, y: f32, up: bool) {
        if self.board_shown() {
            return;
        }
        let step = if up { -1 } else { 1 };
        if let Some(help) = &mut self.help {
            help.move_by(step);
        } else if let Some(list) = &mut self.list {
            list.move_by(step);
        } else if view.picture.contains(x, y) {
            let (x, y) = view.to_image(x, y);
            if let Some(button @ (Button::Brightness | Button::Volume)) = button_at(x, y) {
                self.turn_knob(button, up);
            }
        }
    }

    // ---- Affichage ------------------------------------------------------

    /// Écran de l'aide ou de la liste, à la place de celui de la machine.
    fn overlay(&self) -> Option<[u8; VIDEO_SIZE]> {
        let help = self.help.as_ref().map(Help::screen);
        help.or_else(|| self.list.as_ref().map(List::screen))
    }

    pub(crate) fn light(&self) -> Light {
        let mut pixels = vec![0; SCREEN_W * SCREEN_H];
        let mut warm = 1.0;
        if let Some(screen) = self.overlay() {
            video::render(&screen, false, &mut pixels);
        } else if self.power {
            self.machine.render(&mut pixels);
            warm = (self.warm / WARM_UP).min(1.0);
        }
        let level = f32::from(self.settings.brightness) / f32::from(MAX_LEVEL);
        Light {
            pixels,
            green: self.settings.green,
            effect: self.settings.effect,
            brightness: (0.25 + 0.75 * level) * warm as f32,
        }
    }

    pub(crate) fn controls(&self) -> Controls {
        let mut pressed: Vec<Button> = self.pressed.into_iter().collect();
        if self.play || self.record.is_some() {
            pressed.push(Button::Play);
        }
        if self.record.is_some() {
            pressed.push(Button::Record);
        }
        Controls {
            power: self.power,
            pressed,
            cassette: self.cassette.is_some() || self.record.is_some(),
            reel_angle: self.reel_angle as f32,
        }
    }

    pub fn band(&self) -> Band {
        let page = if self.board_shown() {
            Some(("LES ROM DU TRS-80".into(), ""))
        } else if self.help.is_some() {
            let message = self.message.as_ref().map(|(text, _)| (text.clone(), ""));
            Some(message.unwrap_or(("AIDE".into(), "F1 POUR FERMER")))
        } else {
            None
        };
        if let Some((title, detail)) = page {
            return Band {
                title,
                detail: detail.into(),
                progress: None,
                state: "",
                green: self.settings.green,
                menu: self.menu(),
            };
        }
        let (title, detail) = match (&self.message, &self.cassette) {
            (Some((message, _)), _) => (message.clone(), String::new()),
            (None, None) if !self.has_roms() => {
                ("IL MANQUE LES ROM".into(), "CLIQUER SUR POWER".into())
            }
            (None, None) if !self.power && self.list.is_none() => (
                "LUMITRAM 80".into(),
                "CLIQUER SUR POWER OU TAPER ENTER".into(),
            ),
            (None, None) if self.record.is_some() => {
                let advice = if at_ready(&self.machine) {
                    "TAPER CSAVE\"A\" ET ENTER"
                } else {
                    "PRETE A ENREGISTRER"
                };
                ("CASSETTE VIERGE".into(), advice.into())
            }
            (None, None) => ("PAS DE CASSETTE".into(), String::new()),
            (None, Some(cassette)) => (cassette.label.clone(), self.advice(cassette)),
        };
        let length = self.machine.tape_length();
        let state = if !self.power {
            "ETEINT"
        } else if self.list.is_some() {
            "PAUSE"
        } else if self.record.is_some() {
            if self.tape_running() {
                "ENREG."
            } else {
                "PRET"
            }
        } else if self.machine.tape_running() {
            "LECTURE"
        } else if length > 0 && self.machine.tape_position() >= length {
            "FIN"
        } else {
            "ARRET"
        };
        Band {
            title,
            detail,
            progress: (length > 0).then(|| {
                // Arrondi : le bandeau n'est redessiné que si la barre bouge.
                let part = self.machine.tape_position() as f32 / length as f32;
                (part * 100.0).round() / 100.0
            }),
            state,
            green: self.settings.green,
            menu: self.menu(),
        }
    }

    fn advice(&self, cassette: &Inserted) -> String {
        match &cassette.kind {
            // PLAY ne sert qu'une fois la lecture demandée au jeu.
            Kind::Saved(game) if !self.machine.tape_motor() => format!("PARTIE: {game}"),
            _ if self.loading.is_none() && self.machine.tape_position() == 0 => {
                "APPUYER SUR PLAY".into()
            }
            _ if self.machine.tape_running() && !self.settings.fast_tape => {
                let left = self.machine.tape_length() - self.machine.tape_position();
                let seconds = left / BITS_PER_SECOND;
                format!("RESTE {}:{:02}", seconds / 60, seconds % 60)
            }
            Kind::Basic(_) => "BASIC".into(),
            Kind::System(name) => format!("SYSTEM: {name}"),
            Kind::Saved(game) => format!("PARTIE: {game}"),
            Kind::Unknown => "DONNEES".into(),
        }
    }

    fn menu(&self) -> Vec<MenuItem> {
        let item = |key, label, lit, action| MenuItem {
            key,
            label,
            lit,
            action,
        };
        if self.help.is_some() && self.board.is_some() {
            return vec![item("F1", "RETOUR AUX ROM", true, Action::Help)];
        }
        if self.board.is_some() {
            return vec![
                item("F1", "AIDE", true, Action::Help),
                item("F8", "OUVRIR LE DOSSIER DES ROM", true, Action::RomFolder),
                item("F9", "RETOUR A LA MACHINE", true, Action::Roms),
            ];
        }
        let s = &self.settings;
        let color = if s.green { "VERT" } else { "BLANC" };
        let tape = if s.fast_tape {
            "K7 RAPIDE"
        } else {
            "K7 REELLE"
        };
        // Un programme peut aussi demander la vitesse, le temps d'un calcul.
        // L'espace final évite de décaler la suite du bandeau à ce moment-là.
        let cpu = if s.fast_cpu || self.machine.wants_speed() {
            "Z80 RAPIDE "
        } else {
            "Z80 1.77MHZ"
        };
        vec![
            item("F1", "AIDE", true, Action::Help),
            item("F2", "CASSETTES", true, Action::Cassettes),
            item("F3", "CHARGER", true, Action::Load),
            item("F4", tape, true, Action::TapeSpeed),
            item("F5", "REW", true, Action::Rewind),
            item("F6", "SON", s.sound, Action::Sound),
            item("F7", "EFFET", s.effect, Action::Effect),
            item("F8", cpu, true, Action::CpuSpeed),
            item("F9", "ROM", true, Action::Roms),
            item("F10", color, true, Action::Color),
            item("F11", "ZOOM", true, Action::Zoom),
            item("F12", "RESET", true, Action::Reset),
        ]
    }

    /// Texte de l'écran affiché, pour les essais.
    pub fn screen_text(&self) -> String {
        let video = self.overlay().unwrap_or(*self.machine.video());
        let lines = video.chunks(COLS).map(|line| {
            let text: String = line
                .iter()
                .map(|code| match code {
                    0x80 => ' ',
                    0x81.. => '#',
                    0x00..=0x1F => char::from(code + 0x40),
                    _ => char::from(*code),
                })
                .collect();
            text.trim_end().to_string() + "\n"
        });
        lines.collect()
    }
}

/// Message d'erreur sans le numéro que Windows ajoute en anglais.
fn reason(error: &impl ToString) -> String {
    let error = error.to_string();
    error.split(" (os error").next().unwrap_or_default().into()
}

fn file_name(path: &Path) -> String {
    let name = path.file_name().unwrap_or_default();
    name.to_string_lossy().into_owned()
}
