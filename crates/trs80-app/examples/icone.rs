//! Recrée `assets/trs80.ico` depuis la photo : le moniteur, avec l'invite du
//! BASIC à l'écran. `cargo run -p trs80-app --example icone`

use std::error::Error;
use std::fs;
use std::io::BufReader;
use std::path::Path;

use trs80_core::video::{glyph, CHAR_H, CHAR_W};

/// Moniteur dans la photo.
const LEFT: usize = 144;
const TOP: usize = 16;
const WIDTH: usize = 966;
const HEIGHT: usize = 671;
const CORNER: f32 = 34.0;
/// Coin de l'invite et taille de ses points, dans le moniteur.
const TEXT: (usize, usize) = (190, 60);
const DOT: (usize, usize) = (36, 40);
const GREEN: [u8; 3] = [51, 255, 102];
const SIZES: [usize; 7] = [256, 128, 64, 48, 32, 24, 16];

type Color = [f32; 4];

fn main() -> Result<(), Box<dyn Error>> {
    let assets = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets");
    let source = square(&assets.join("accueil.png"))?;
    let images: Vec<Vec<u8>> = SIZES
        .iter()
        .map(|&size| encode(&reduce(&source, size), size))
        .collect::<Result<_, _>>()?;

    let mut file = vec![0, 0, 1, 0, SIZES.len() as u8, 0];
    let mut offset = file.len() + 16 * SIZES.len();
    for (size, image) in SIZES.iter().zip(&images) {
        // 256 s'écrit 0.
        file.extend([*size as u8, *size as u8, 0, 0, 1, 0, 32, 0]);
        file.extend((image.len() as u32).to_le_bytes());
        file.extend((offset as u32).to_le_bytes());
        offset += image.len();
    }
    file.extend(images.concat());
    fs::write(assets.join("trs80.ico"), file)?;
    Ok(())
}

/// Moniteur centré dans un carré transparent de côté `WIDTH`.
fn square(photo: &Path) -> Result<Vec<Color>, Box<dyn Error>> {
    let mut reader = png::Decoder::new(BufReader::new(fs::File::open(photo)?)).read_info()?;
    let mut data = vec![0; reader.output_buffer_size().ok_or("image trop grande")?];
    let info = reader.next_frame(&mut data)?;
    let channels = info.color_type.samples();
    let margin = (WIDTH - HEIGHT) / 2;
    let mut out = vec![[0.0; 4]; WIDTH * WIDTH];
    for y in 0..HEIGHT {
        for x in (0..WIDTH).filter(|&x| in_rounded_box(x as f32, y as f32)) {
            let index = ((TOP + y) * info.width as usize + LEFT + x) * channels;
            let mut color = [data[index], data[index + 1], data[index + 2]];
            if lit(x, y) {
                color = GREEN;
            }
            let [r, g, b] = color.map(f32::from);
            out[(margin + y) * WIDTH + x] = [r, g, b, 1.0];
        }
    }
    Ok(out)
}

fn in_rounded_box(x: f32, y: f32) -> bool {
    let beyond = |v: f32, size: usize| (CORNER - v).max(v - (size as f32 - 1.0 - CORNER)).max(0.0);
    beyond(x, WIDTH).hypot(beyond(y, HEIGHT)) <= CORNER
}

/// Points allumés de `>_`.
fn lit(x: usize, y: usize) -> bool {
    let (Some(x), Some(y)) = (x.checked_sub(TEXT.0), y.checked_sub(TEXT.1)) else {
        return false;
    };
    let (column, row) = (x / DOT.0, y / DOT.1);
    let Some(code) = b">_".get(column / CHAR_W) else {
        return false;
    };
    row < CHAR_H && glyph(*code)[row] >> (CHAR_W - 1 - column % CHAR_W) & 1 != 0
}

/// Moyenne des points recouverts, transparence comprise.
fn reduce(source: &[Color], size: usize) -> Vec<[u8; 4]> {
    let range = |i: usize| i * WIDTH / size..(i + 1) * WIDTH / size;
    let mut out = Vec::with_capacity(size * size);
    for row in 0..size {
        for column in 0..size {
            let mut sum = [0.0; 4];
            for y in range(row) {
                for x in range(column) {
                    let color = source[y * WIDTH + x];
                    sum.iter_mut().zip(color).for_each(|(s, c)| *s += c);
                }
            }
            let opaque = sum[3].max(1.0);
            let area = (range(row).len() * range(column).len()) as f32;
            let [r, g, b, a] = sum;
            out.push([r / opaque, g / opaque, b / opaque, a / area * 255.0].map(|v| v as u8));
        }
    }
    out
}

/// PNG en 256, sinon image Windows classique, que tous les outils lisent.
fn encode(pixels: &[[u8; 4]], size: usize) -> Result<Vec<u8>, png::EncodingError> {
    let mut out = Vec::new();
    if size == 256 {
        let mut encoder = png::Encoder::new(&mut out, 256, 256);
        encoder.set_color(png::ColorType::Rgba);
        encoder.set_compression(png::Compression::High);
        encoder
            .write_header()?
            .write_image_data(pixels.as_flattened())?;
        return Ok(out);
    }
    // Hauteur double : l'image, puis un masque laissé à zéro.
    for value in [
        40,
        size as u32,
        size as u32 * 2,
        32 << 16 | 1,
        0,
        0,
        0,
        0,
        0,
        0,
    ] {
        out.extend(value.to_le_bytes());
    }
    for row in pixels.chunks(size).rev() {
        out.extend(row.iter().flat_map(|[r, g, b, a]| [*b, *g, *r, *a]));
    }
    out.resize(out.len() + size.div_ceil(32) * 4 * size, 0);
    Ok(out)
}
