import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;
import os;

fn main() {
    let argv = args();
    var data: u8[>..] = [];
    assert(argv.len == 2 && read_file(argv[1], data));
    let face, valid = kgpui::truetype(data);
    assert(valid);
    var run = kgpui::GlyphRun { .. };
    loop {
        var line: u8[>..] = [];
        if !read_line(line) { break; }
        assert(face.shape_latin(line, run));
        print(run.glyphs.len);
        for g in run.glyphs { print(g.id, " ", g.start, " ", g.advance, " ", g.dx, " ", g.dy); }
    }
}
