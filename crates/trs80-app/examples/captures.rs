//! Fabrique les images du README, sans fenêtre et sans programme protégé.
//! `cargo run --release -p trs80-app --example captures -- ROMS SORTIE`, puis
//! `python docs/images/convertir.py SORTIE`.

use std::error::Error;
use std::fs::{self, File};
use std::io::BufWriter;
use std::path::{Path, PathBuf};
use std::time::Duration;

use trs80_app::app::{Action, App, Folders, PcKey};
use trs80_app::layout::View;
use trs80_app::painter::Painter;
use winit::keyboard::{KeyCode, PhysicalKey};

const FRAME: f64 = 1.0 / 60.0;
const LISTING: &str = "10 PRINT \"JE PENSE A UN NOMBRE DE 1 A 100\"\n\
    20 N=RND(100)\n\
    30 INPUT \"TON ESSAI\";E\n\
    40 IF E<N PRINT \"PLUS GRAND\" : GOTO 30\n\
    50 IF E>N PRINT \"PLUS PETIT\" : GOTO 30\n\
    60 PRINT \"GAGNE !\"\n";
const DRAWING: &str = "10 CLS\n20 FOR X=0 TO 127\n30 SET(X,23-18*SIN(X/10))\n\
    40 SET(X,23-18*COS(X/10))\n50 NEXT X\n60 GOTO 60\n";

struct Studio {
    app: App,
    output: PathBuf,
}

fn main() -> Result<(), Box<dyn Error>> {
    let mut args = std::env::args_os().skip(1).map(PathBuf::from);
    let (Some(roms), Some(output)) = (args.next(), args.next()) else {
        return Err("Usage : captures DOSSIER_ROM DOSSIER_SORTIE".into());
    };
    fs::create_dir_all(&output)?;
    let large = View::new(1386, 994, false);
    let zoom = View::new(960, 760, true);
    let studio = |roms: &Path| Studio {
        app: App::new(
            Folders {
                cassettes: PathBuf::new(),
                roms: roms.into(),
            },
            None,
        ),
        output: output.clone(),
    };

    let mut game = studio(&roms);
    game.load("nuee/nuee.cas");
    game.press(PcKey::Char(' '), KeyCode::Space, 0.5);
    game.run(2.0);
    game.app
        .key_down(PhysicalKey::Code(KeyCode::Space), PcKey::Char(' '));
    // 8 secondes de jeu, 15 images par seconde.
    for step in 0..120 {
        let (code, key) = if step / 20 % 2 == 0 {
            (KeyCode::ArrowLeft, PcKey::Left)
        } else {
            (KeyCode::ArrowRight, PcKey::Right)
        };
        if step % 20 == 0 {
            game.app.key_up(PhysicalKey::Code(KeyCode::ArrowLeft));
            game.app.key_up(PhysicalKey::Code(KeyCode::ArrowRight));
            game.app.key_down(PhysicalKey::Code(code), key);
        }
        game.run(4.0 * FRAME);
        game.capture(&format!("jeu_{step:03}"), View::new(720, 560, true))?;
        if step == 45 {
            game.capture("accueil", large)?;
        }
    }

    // Les autres jeux, joués par leur démonstration, qui commence après
    // 2 minutes. Quatre à la fois, pour ne pas y passer trois minutes.
    // Cassette, nom des images, attente en secondes, images, pas de chacune.
    let demos = [
        ("cale/cale.cas", "cale", 145.0, 180, 4.0),
        ("frotte/frotte.cas", "frotte", 145.0, 180, 4.0),
        ("grisou/grisou.cas", "grisou", 154.5, 180, 4.0),
        ("monte/monte.cas", "monte", 132.0, 180, 4.0),
        ("meche/meche.cas", "meche", 140.0, 180, 4.0),
        ("oubli/oubli.cas", "oubli", 134.0, 180, 4.0),
        ("verre/verre.cas", "verre", 152.0, 180, 4.0),
        ("tac/tac.cas", "tac", 150.0, 180, 4.0),
        ("loup/loup.cas", "loup", 159.0, 180, 4.0),
        ("phare/phare.cas", "phare", 135.0, 140, 24.0),
        ("vaches/vaches.cas", "vaches", 155.0, 220, 4.0),
        ("chef/chef.cas", "chef", 150.0, 220, 4.0),
        ("lacets/lacets.cas", "lacets", 140.0, 220, 4.0),
        ("echecs/rang.cas", "rang", 150.0, 60, 20.0),
    ];
    for group in demos.chunks(4) {
        std::thread::scope(|scope| {
            for &(tape, name, wait, count, frames) in group {
                let (studio, roms) = (&studio, &roms);
                scope.spawn(move || {
                    let mut demo = studio(roms);
                    demo.load(tape);
                    demo.run(wait);
                    for step in 0..count {
                        demo.run(frames * FRAME);
                        demo.capture(&format!("{name}_{step:03}"), View::new(720, 560, true))
                            .expect("image non écrite");
                    }
                });
            }
        });
    }

    let mut basic = studio(&roms);
    basic.start();
    basic.write(LISTING);
    basic.write("RUN\n50\n");
    basic.run(1.0);
    basic.capture("basic", large)?;

    let mut drawing = studio(&roms);
    drawing.app.perform(Action::Color);
    drawing.start();
    drawing.write(DRAWING);
    drawing.write("RUN\n");
    drawing.run(12.0);
    drawing.capture("dessin", zoom)?;

    drawing.app.perform(Action::Help);
    drawing.run(0.2);
    drawing.capture("aide", zoom)?;

    // Dossier imaginaire : rien n'y est lu ni écrit. Sans ROM, la carte mère
    // s'affiche d'elle-même.
    let mut board = studio(Path::new("C:/Users/Vous/Documents/TRS-80/ROM"));
    board.run(0.2);
    if board.app.has_roms() {
        return Err("La carte mère devait être vide.".into());
    }
    board.capture("carte", large)
}

impl Studio {
    fn run(&mut self, seconds: f64) {
        for _ in 0..(seconds / FRAME).round() as usize {
            self.app.advance(FRAME, Duration::from_millis(11));
        }
    }

    /// Charge un jeu écrit pour ce projet, jusqu'à son titre.
    fn load(&mut self, tape: &str) {
        let games = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../jeux");
        self.app.perform(Action::TapeSpeed);
        self.app.insert_file(&games.join(tape));
        self.app.perform(Action::Load);
        while self.app.is_loading() {
            self.run(0.1);
        }
        self.app.perform(Action::TapeSpeed);
        self.run(3.0);
    }

    fn press(&mut self, key: PcKey, code: KeyCode, seconds: f64) {
        self.app.key_down(PhysicalKey::Code(code), key);
        self.run(seconds);
        self.app.key_up(PhysicalKey::Code(code));
        self.run(0.12);
    }

    /// Allume et passe la question MEM SIZE?.
    fn start(&mut self) {
        self.app.perform(Action::Power);
        self.run(2.0);
        self.press(PcKey::Enter, KeyCode::Enter, 0.05);
        self.run(3.0);
    }

    fn write(&mut self, text: &str) {
        for c in text.chars() {
            match c {
                '\n' => {
                    self.press(PcKey::Enter, KeyCode::Enter, 0.05);
                    self.run(0.5);
                }
                _ => self.press(PcKey::Char(c), KeyCode::KeyA, 0.04),
            }
        }
    }

    fn capture(&self, name: &str, view: View) -> Result<(), Box<dyn Error>> {
        let mut painter = Painter::default();
        painter.paint(&self.app, view);
        let file = BufWriter::new(File::create(self.output.join(format!("{name}.png")))?);
        let mut encoder = png::Encoder::new(file, view.width as u32, view.height as u32);
        encoder.set_color(png::ColorType::Rgb);
        encoder.set_compression(png::Compression::Fast);
        let data: Vec<u8> = painter
            .frame()
            .iter()
            .flat_map(|p| p.to_be_bytes()[1..].to_vec())
            .collect();
        encoder.write_header()?.write_image_data(&data)?;
        Ok(())
    }
}
