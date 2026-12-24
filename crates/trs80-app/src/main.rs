//! Fenêtre, clavier, souris et son du PC.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::process::Command;
use std::rc::Rc;
use std::sync::mpsc::{self, Receiver, TryRecvError};
use std::thread;
use std::time::{Duration, Instant};

use softbuffer::{Context, Surface};
use trs80_app::app::{App, Folders, MouseButton, PcKey, Request};
use trs80_app::layout::View;
use trs80_app::painter::Painter;
use trs80_app::sound::Speaker;
use winit::application::ApplicationHandler;
use winit::dpi::{PhysicalPosition, PhysicalSize};
use winit::event::{ElementState, KeyEvent, MouseScrollDelta, WindowEvent};
use winit::event_loop::{ActiveEventLoop, ControlFlow, EventLoop};
use winit::keyboard::{Key, NamedKey};
use winit::platform::windows::IconExtWindows;
use winit::window::{Icon, Window, WindowId};

const FRAME: Duration = Duration::from_nanos(1_000_000_000 / 60);
/// Temps de calcul par image laissé à la lecture rapide.
const TURBO: Duration = Duration::from_millis(11);

struct Display {
    window: Rc<Window>,
    surface: Surface<Rc<Window>, Rc<Window>>,
}

struct Program {
    app: App,
    painter: Painter,
    display: Option<Display>,
    speaker: Option<Speaker>,
    mouse: (f32, f32),
    last: Instant,
    /// Heure prévue de la prochaine image.
    next: Instant,
    /// Choix de fichiers en cours, dans un autre fil.
    dialog: Option<Receiver<Vec<PathBuf>>>,
    error: Option<String>,
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let (file, folders) = arguments()?;
    let mut app = App::new(folders, settings_file());
    if let Some(file) = file {
        app.insert_file(&file);
    }
    let mut program = Program {
        app,
        painter: Painter::default(),
        display: None,
        speaker: None,
        mouse: (0.0, 0.0),
        last: Instant::now(),
        next: Instant::now(),
        dialog: None,
        error: None,
    };
    EventLoop::new()?.run_app(&mut program)?;
    program.error.map_or(Ok(()), |error| Err(error.into()))
}

/// Heure de l'image suivante. Elle ne dépend pas du retard de celle-ci : ajouté
/// à chaque fois, il ferait 58,7 images par seconde au lieu de 60. Après une
/// longue interruption, les images perdues ne sont pas rattrapées.
fn next_frame(planned: Instant, now: Instant) -> Instant {
    let next = planned + FRAME;
    if next > now {
        next
    } else {
        now + FRAME
    }
}

/// `trs80 [FICHIER] [--tape-dir DOSSIER] [--rom-dir DOSSIER]`
fn arguments() -> Result<(Option<PathBuf>, Folders), String> {
    let mut file = None;
    let base = data_folder();
    let mut folders = Folders {
        cassettes: base.join("Cassettes"),
        roms: base.join("ROM"),
    };
    let mut args = std::env::args_os().skip(1);
    while let Some(arg) = args.next() {
        let folder = match arg.to_str() {
            Some("--tape-dir") => &mut folders.cassettes,
            Some("--rom-dir") => &mut folders.roms,
            _ => {
                file = Some(arg.into());
                continue;
            }
        };
        *folder = args.next().ok_or("Dossier manquant après l'option")?.into();
    }
    Ok((file, folders))
}

/// Dossier du programme s'il contient `Cassettes`, pour une clé USB par
/// exemple, sinon `TRS-80` dans les documents.
fn data_folder() -> PathBuf {
    let program = std::env::current_exe().unwrap_or_default();
    if program.with_file_name("Cassettes").is_dir() {
        return program.with_file_name("");
    }
    dirs::document_dir().unwrap_or_default().join("TRS-80")
}

fn settings_file() -> Option<PathBuf> {
    let base = std::env::var_os("APPDATA")?;
    Some(PathBuf::from(base).join("TRS80").join("reglages.ini"))
}

impl Program {
    fn open_window(&mut self, events: &ActiveEventLoop) -> Result<(), Box<dyn std::error::Error>> {
        let monitor = events
            .primary_monitor()
            .or_else(|| events.available_monitors().next());
        let (area, corner, density) = monitor.map_or(
            (
                PhysicalSize::new(1366, 768),
                PhysicalPosition::new(0, 0),
                1.0,
            ),
            |m| (m.size(), m.position(), m.scale_factor()),
        );
        let [x, y, width, height] = View::first_window(area.width, area.height, density as f32);
        // Première ressource du programme, posée par build.rs.
        let icon = Icon::from_resource(1, None)?;
        let attributes = Window::default_attributes()
            .with_title("Lumitram 80")
            .with_window_icon(Some(icon))
            .with_min_inner_size(PhysicalSize::new(480, 344))
            .with_inner_size(PhysicalSize::new(width, height))
            .with_position(PhysicalPosition::new(
                corner.x + x as i32,
                corner.y + y as i32,
            ));
        let window = Rc::new(events.create_window(attributes)?);
        let context = Context::new(Rc::clone(&window))?;
        let surface = Surface::new(&context, Rc::clone(&window))?;
        self.display = Some(Display { window, surface });

        self.speaker = Speaker::open();
        if let Some(speaker) = &self.speaker {
            self.app.enable_audio(speaker.rate());
        }
        self.last = Instant::now();
        Ok(())
    }

    fn view(&self) -> Option<View> {
        let size = self.display.as_ref()?.window.inner_size();
        // Taille nulle : fenêtre réduite.
        (size.width > 0 && size.height > 0).then(|| {
            View::new(
                size.width as usize,
                size.height as usize,
                self.app.is_zoomed(),
            )
        })
    }

    fn present(&mut self) -> Result<(), softbuffer::SoftBufferError> {
        let (Some(view), Some(display)) = (self.view(), self.display.as_mut()) else {
            return Ok(());
        };
        self.painter.paint(&self.app, view);
        let size = |v: usize| NonZeroU32::new(v as u32).unwrap_or(NonZeroU32::MIN);
        display
            .surface
            .resize(size(view.width), size(view.height))?;
        let mut buffer = display.surface.buffer_mut()?;
        buffer.copy_from_slice(self.painter.frame());
        buffer.present()
    }

    fn serve(&mut self, request: Request) {
        match request {
            Request::ChooseRoms if self.dialog.is_none() => self.choose_roms(),
            Request::ChooseRoms => {}
            Request::OpenFolder(folder) => {
                // Un échec laisse l'autre moyen : cliquer sur un support.
                let _ = std::fs::create_dir_all(&folder);
                let _ = Command::new("explorer").arg(folder).spawn();
            }
        }
    }

    /// Seule fenêtre de Windows du programme. Dans un autre fil, pour que la
    /// page reste dessinée pendant ce temps.
    fn choose_roms(&mut self) {
        let mut dialog = rfd::FileDialog::new()
            .set_title("Choisir les ROM du TRS-80 (une ou deux)")
            .add_filter("ROM", &["bin", "rom"])
            .add_filter("Tous les fichiers", &["*"]);
        if let Some(display) = &self.display {
            dialog = dialog.set_parent(&*display.window);
        }
        let (sender, receiver) = mpsc::channel();
        thread::spawn(move || sender.send(dialog.pick_files().unwrap_or_default()));
        self.dialog = Some(receiver);
    }

    fn poll_dialog(&mut self) {
        let Some(dialog) = &self.dialog else {
            return;
        };
        match dialog.try_recv() {
            Ok(files) if files.is_empty() => {}
            Ok(files) => self.app.add_rom_files(&files),
            Err(TryRecvError::Empty) => return,
            Err(TryRecvError::Disconnected) => {}
        }
        self.dialog = None;
    }

    fn keyboard(&mut self, event: &KeyEvent) {
        if event.state == ElementState::Released {
            self.app.key_up(event.physical_key);
        } else if let Some(key) = meaning(event) {
            // La répétition de Windows ne sert qu'à parcourir la liste ou l'aide.
            let arrow = matches!(
                key,
                PcKey::Up | PcKey::Down | PcKey::PageUp | PcKey::PageDown
            );
            if !event.repeat || arrow && (self.app.list_open() || self.app.help_open()) {
                self.app.key_down(event.physical_key, key);
            }
        }
    }
}

fn meaning(event: &KeyEvent) -> Option<PcKey> {
    let key = match &event.logical_key {
        Key::Named(named) => match named {
            NamedKey::Enter => PcKey::Enter,
            NamedKey::Escape => PcKey::Escape,
            NamedKey::Home => PcKey::Home,
            NamedKey::Backspace => PcKey::Backspace,
            NamedKey::ArrowLeft => PcKey::Left,
            NamedKey::ArrowRight => PcKey::Right,
            NamedKey::ArrowUp => PcKey::Up,
            NamedKey::ArrowDown => PcKey::Down,
            NamedKey::PageUp => PcKey::PageUp,
            NamedKey::PageDown => PcKey::PageDown,
            NamedKey::Shift => PcKey::Shift,
            NamedKey::Space => PcKey::Char(' '),
            NamedKey::F1 => PcKey::Function(1),
            NamedKey::F2 => PcKey::Function(2),
            NamedKey::F3 => PcKey::Function(3),
            NamedKey::F4 => PcKey::Function(4),
            NamedKey::F5 => PcKey::Function(5),
            NamedKey::F6 => PcKey::Function(6),
            NamedKey::F7 => PcKey::Function(7),
            NamedKey::F8 => PcKey::Function(8),
            NamedKey::F9 => PcKey::Function(9),
            NamedKey::F10 => PcKey::Function(10),
            NamedKey::F11 => PcKey::Function(11),
            NamedKey::F12 => PcKey::Function(12),
            _ => return None,
        },
        // L'accent circonflexe attend une lettre sous Windows, pas ici.
        Key::Dead(accent) => PcKey::Char((*accent)?),
        Key::Character(text) => {
            let text = event.text.as_ref().unwrap_or(text);
            PcKey::Char(text.chars().last().filter(|c| !c.is_control())?)
        }
        Key::Unidentified(_) => return None,
    };
    Some(key)
}

impl ApplicationHandler for Program {
    fn resumed(&mut self, events: &ActiveEventLoop) {
        if self.display.is_none() {
            if let Err(error) = self.open_window(events) {
                self.error = Some(format!("Fenêtre impossible à ouvrir : {error}"));
                events.exit();
            }
        }
    }

    fn window_event(&mut self, events: &ActiveEventLoop, _: WindowId, event: WindowEvent) {
        let (x, y) = self.mouse;
        match event {
            WindowEvent::CloseRequested => events.exit(),
            WindowEvent::RedrawRequested => {
                if let Err(error) = self.present() {
                    self.error = Some(format!("Affichage impossible : {error}"));
                    events.exit();
                }
            }
            WindowEvent::KeyboardInput {
                event,
                is_synthetic: false,
                ..
            } => self.keyboard(&event),
            WindowEvent::Focused(false) => self.app.focus_lost(),
            WindowEvent::Focused(true) => self.app.focus_gained(),
            WindowEvent::DroppedFile(path) => self.app.drop_file(&path),
            WindowEvent::CursorMoved { position, .. } => {
                self.mouse = (position.x as f32, position.y as f32);
            }
            WindowEvent::MouseInput {
                state: ElementState::Released,
                ..
            } => self.app.mouse_up(),
            WindowEvent::MouseInput { button, .. } => {
                let button = match button {
                    winit::event::MouseButton::Left => MouseButton::Left,
                    winit::event::MouseButton::Right => MouseButton::Right,
                    _ => return,
                };
                if let Some(view) = self.view() {
                    self.app.mouse_down(&view, x, y, button);
                }
            }
            WindowEvent::MouseWheel { delta, .. } => {
                let amount = match delta {
                    MouseScrollDelta::LineDelta(_, lines) => lines,
                    MouseScrollDelta::PixelDelta(pixels) => pixels.y as f32,
                };
                if let Some(view) = self.view().filter(|_| amount != 0.0) {
                    self.app.wheel(&view, x, y, amount > 0.0);
                }
            }
            _ => {}
        }
    }

    fn about_to_wait(&mut self, events: &ActiveEventLoop) {
        let now = Instant::now();
        if now >= self.next {
            let elapsed = now - self.last;
            self.last = now;
            self.next = next_frame(self.next, now);
            self.poll_dialog();
            if let Some(request) = self.app.take_request() {
                self.serve(request);
            }
            self.app.advance(elapsed.as_secs_f64(), TURBO);
            let sound = self.app.take_sound();
            if let Some(speaker) = &self.speaker {
                speaker.play(sound.as_deref());
            }
            if let (Some(view), Some(display)) = (self.view(), &self.display) {
                if self.painter.paint(&self.app, view) {
                    display.window.request_redraw();
                }
            }
        }
        events.set_control_flow(ControlFlow::WaitUntil(self.next));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn late_frames_do_not_slow_the_rhythm() {
        let start = Instant::now();
        let late = Duration::from_micros(400);
        let mut next = start;
        for _ in 0..600 {
            next = next_frame(next, next + late);
        }
        assert_eq!(next, start + FRAME * 600);

        // Fenêtre bloquée une seconde : le rythme repart, sans rafale.
        let now = next + Duration::from_secs(1);
        assert_eq!(next_frame(next, now), now + FRAME);
    }
}
