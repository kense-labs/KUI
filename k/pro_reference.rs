// Test-only alpha reference for the same 48px documents passed to GPUI.
use resvg::{tiny_skia, usvg};
use std::io::{self, BufRead, Write};

fn main() -> io::Result<()> {
    let options = usvg::Options::default();
    let mut output = io::stdout().lock();
    for doc in io::stdin().lock().lines() {
        let tree = usvg::Tree::from_str(&doc?, &options).expect("valid ProIcon SVG");
        let mut pixels = tiny_skia::Pixmap::new(48, 48).unwrap();
        let size = tree.size();
        let scale = tiny_skia::Transform::from_scale(48. / size.width(), 48. / size.height());
        resvg::render(&tree, scale, &mut pixels.as_mut());
        output.write_all(
            &pixels
                .pixels()
                .iter()
                .map(|p| p.alpha())
                .collect::<Vec<_>>(),
        )?;
    }
    brand_pixels(std::env::args().nth(1).unwrap())
}

mod kense_mark;
type Hsla = u32;
fn rgb(value: u32) -> Hsla {
    value
}
include!("artwork.rs");

fn brand_pixels(path: String) -> io::Result<()> {
    let mut out = io::BufWriter::new(std::fs::File::create(path)?);
    for dark in [false, true] {
        for &mark in ALL {
            let mut pixels = if matches!(mark, Mark::Kense) {
                tiny_skia::Pixmap::decode_png(if dark {
                    kense_mark::DARK
                } else {
                    kense_mark::LIGHT
                })
                .unwrap()
            } else {
                let doc = svg(mark).replace("currentColor", "#000000");
                let tree = usvg::Tree::from_str(&doc, &usvg::Options::default()).unwrap();
                let mut map = tiny_skia::Pixmap::new(48, 48).unwrap();
                let size = tree.size();
                resvg::render(
                    &tree,
                    tiny_skia::Transform::from_scale(48. / size.width(), 48. / size.height()),
                    &mut map.as_mut(),
                );
                map
            };
            if let Some(color) = single_color_tint(mark, dark) {
                for pixel in pixels.data_mut().chunks_exact_mut(4) {
                    for (c, shift) in [16, 8, 0].into_iter().enumerate() {
                        pixel[c] =
                            ((((color >> shift) & 255) * u32::from(pixel[3]) + 127) / 255) as u8;
                    }
                }
            }
            out.write_all(pixels.data())?;
        }
    }
    out.flush()
}
