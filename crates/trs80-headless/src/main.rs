//! Fait tourner l'émulateur sans fenêtre et affiche l'écran en texte :
//!   trs80-headless --type "\n\w\w\w\wPRINT 1+1\n" --seconds 10

use std::fs;
use std::process::ExitCode;

use trs80_core::CLOCK_HZ;
use trs80_headless::options::{Options, USAGE};
use trs80_headless::{emulate, wav_file};

fn main() -> ExitCode {
    let options = match Options::parse(std::env::args_os().skip(1)) {
        Ok(options) => options,
        Err(message) => {
            eprintln!("{message}\n\n{USAGE}");
            return ExitCode::from(2);
        }
    };
    match run(&options) {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("{message}");
            ExitCode::FAILURE
        }
    }
}

fn run(options: &Options) -> Result<(), String> {
    let outcome = emulate(options)?;
    print!("{}", outcome.screen);
    if let Some(path) = &options.wav {
        fs::write(path, wav_file(&outcome.sound))
            .map_err(|e| format!("Écriture impossible de {} : {e}", path.display()))?;
    }
    if options.bench {
        println!(
            "{:.1} MHz émulés, {:.0} fois la vitesse réelle",
            outcome.speed / 1e6,
            outcome.speed / f64::from(CLOCK_HZ)
        );
    }
    Ok(())
}
