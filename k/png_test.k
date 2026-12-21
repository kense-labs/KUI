import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import std;
import os;
import base64;

fn main() {
    var empty: u8[>..<] = [];
    let compressed = [120 as u8, 156, 3, 0, 0, 0, 0, 1];
    assert(kgpui::inflate_zlib(compressed, empty));
    loop {
        var line: u8[>..] = [];
        if !read_line(line) { break; }
        var data: u8[>..] = [];
        assert(base64::decode(data, line));
        var pixels: u8[>..<] = [17];
        let w, h, ok = kgpui::decode_png(pixels, data);
        if ok { print(w, " ", h, " ", browser::encode(pixels)); }
        else {
            assert(w == 0 && h == 0 && pixels.len == 1 && pixels[0] == 17);
            print("-");
        }
    }
}
