import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;
import os;
import base64;
fn main() {
    var count = 0;
    var failed = 0;
    var units:  kgpui::BidiUnit[>..<] = [];
    var levels: i64[>..<]             = [];
    var order:  i64[>..<]             = [];
    loop {
        var line: u8[>..] = [];
        if !read_line(line) { break; }
        var data: u8[>..] = [];
        assert(base64::decode(data, line));
        units.clear();
        levels.clear();
        let n = data[1] as i64;
        var at = 3 + n + data[2];
        while at < data.len {
            let cp, size = kgpui::utf8_decode(data, at);
            units.push(kgpui::bidi_unit(cp, units.len));
            at += size;
        }
        assert(units.len == n);
        for mode in 3 {
            if (data[0] & (1 << mode)) == 0 { continue; }
            count++;
            let base = kgpui::bidi_levels(units, mode);
            kgpui::reset_line(units, base);
            levels.clear();
            var bad = false;
            for i in n {
                let v = units[i].level;
                levels.push(v);
                if v + 1 != data[3 + i] {
                    if !bad && failed < 12 { print("case ", count, " at ", i, " got ", v, " expected ", (data[3 + i] as i64) - 1); }
                    bad = true;
                }
            }
            kgpui::bidi_order(levels, order);
            if order.len != data[2] { bad = true; }
            else { for i in order.len { if order[i] != data[3 + n + i] { bad = true; } } }
            if bad { failed++; }
        }
    }
    print(count, " Unicode 17 bidi level and visual order cases, ", failed, " failures");
    assert(count == 861948 && failed == 0);
}
