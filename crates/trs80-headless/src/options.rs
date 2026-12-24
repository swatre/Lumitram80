//! Options de la ligne de commande.

use std::ffi::OsString;
use std::path::PathBuf;
use std::str::FromStr;

pub const USAGE: &str = "\
Options :
  --rom-a FICHIER     ROM A (roms/rom_a_L2_v13.bin)
  --rom-b FICHIER     ROM B, ou \"\" pour s'en passer (roms/rom_b_L2_v13.bin)
  --ram KO            mémoire, 48 au plus (48)
  --tape FICHIER      programme .cas .bas .cmd .dsk .dmk ou .zip,
                      ou \"archive.zip|nom\"
  --type TEXTE        texte à taper ; \\n = ENTER, \\w = attendre 1 s
  --type-delay S      début de la frappe (3)
  --seconds S         durée émulée (10)
  --wav FICHIER       enregistre le son
  --bench             affiche la vitesse";

#[derive(Debug, PartialEq)]
pub struct Options {
    pub rom_a: PathBuf,
    pub rom_b: Option<PathBuf>,
    pub ram_kb: usize,
    pub tape: Option<PathBuf>,
    pub text: String,
    pub type_delay: f64,
    pub seconds: f64,
    pub wav: Option<PathBuf>,
    pub bench: bool,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            rom_a: "roms/rom_a_L2_v13.bin".into(),
            rom_b: Some("roms/rom_b_L2_v13.bin".into()),
            ram_kb: 48,
            tape: None,
            text: String::new(),
            type_delay: 3.0,
            seconds: 10.0,
            wav: None,
            bench: false,
        }
    }
}

impl Options {
    pub fn parse(args: impl IntoIterator<Item = OsString>) -> Result<Self, String> {
        let mut options = Self::default();
        let mut args = args.into_iter();
        while let Some(arg) = args.next() {
            let name = arg.to_string_lossy().into_owned();
            if name == "--bench" {
                options.bench = true;
                continue;
            }
            let mut value = || args.next().ok_or(format!("Valeur manquante après {name}"));
            match name.as_str() {
                "--rom-a" => options.rom_a = value()?.into(),
                "--rom-b" => options.rom_b = Some(value()?.into()).filter(|p| *p != PathBuf::new()),
                "--ram" => options.ram_kb = number(&name, &value()?)?,
                "--tape" => options.tape = Some(value()?.into()),
                "--type" => {
                    options.text = value()?
                        .into_string()
                        .map_err(|_| format!("Texte illisible après {name}"))?;
                }
                "--type-delay" => options.type_delay = duration(&name, &value()?)?,
                "--seconds" => options.seconds = duration(&name, &value()?)?,
                "--wav" => options.wav = Some(value()?.into()),
                _ => return Err(format!("Option inconnue : {name}")),
            }
        }
        Ok(options)
    }
}

fn number<T: FromStr>(name: &str, value: &OsString) -> Result<T, String> {
    value
        .to_str()
        .and_then(|v| v.parse().ok())
        .ok_or(format!("Nombre attendu après {name}"))
}

fn duration(name: &str, value: &OsString) -> Result<f64, String> {
    let seconds: f64 = number(name, value)?;
    if seconds.is_finite() && seconds >= 0.0 {
        Ok(seconds)
    } else {
        Err(format!("Durée invalide après {name}"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(args: &[&str]) -> Result<Options, String> {
        Options::parse(args.iter().map(OsString::from))
    }

    #[test]
    fn reads_values() {
        let options =
            parse(&["--ram", "16", "--rom-b", "", "--seconds", "2.5", "--bench"]).unwrap();
        assert_eq!(options.ram_kb, 16);
        assert_eq!(options.rom_b, None);
        assert_eq!(options.seconds, 2.5);
        assert!(options.bench);
        assert_eq!(parse(&[]).unwrap(), Options::default());
    }

    #[test]
    fn rejects_mistakes() {
        for args in [
            &["--ram"][..],
            &["--ram", "x"],
            &["--ram", "-1"],
            &["--seconds", "nan"],
            &["--seconds", "-1"],
            &["--nimporte", "1"],
        ] {
            assert!(parse(args).is_err(), "{args:?}");
        }
    }
}
