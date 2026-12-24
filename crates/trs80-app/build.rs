//! Icône et informations de version de l'exécutable Windows.

fn main() -> std::io::Result<()> {
    const ICON: &str = "../../assets/trs80.ico";
    println!("cargo:rerun-if-changed={ICON}");
    println!("cargo:rerun-if-changed=build.rs");
    if std::env::var_os("CARGO_CFG_WINDOWS").is_some() {
        winresource::WindowsResource::new()
            .set_icon(ICON)
            .set_language(0x040C)
            .set("ProductName", "Lumitram 80")
            .set("FileDescription", "Lumitram 80")
            .set("OriginalFilename", "Lumitram80.exe")
            .compile()?;
    }
    Ok(())
}
