namespace font;
import ui;

// Nuklear uses ascent minus descent for height. CSS uses unitsPerEm.
// LatinMedium.ttf hhea = (1984, -494), head.unitsPerEm = 2048.
fn create() -> ui::Context {
    ui::create_from_memory(data(), 14.0 * (1984 + 494) / 2048)
}

fn data() -> const u8[:] { embed_file("../apps/story/assets/LatinMedium.ttf") }
