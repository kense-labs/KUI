namespace kui;
import kgpui;
struct TaskString { start: i64, end: i64 }
// Rust str::trim uses the Unicode White_Space property.
fn task_whitespace(c: u32) -> bool {
    (c >= 9 && c <= 13) || c == 32 || c == 0x85 || c == 0xa0 || c == 0x1680 ||
            (c >= 0x2000 && c <= 0x200a) || c == 0x2028 || c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000
}
fn task_trim(value: const u8[:]) -> const u8[:] {
    var i = 0;
    var start = 0;
    var end = 0;
    while i < value.len {
        let c, n = kgpui::utf8_decode(value, i);
        if !task_whitespace(c) {
            if end == 0 { start = i; }
            end = i + n;
        }
        i += n;
    }
    value[start..end]
}
