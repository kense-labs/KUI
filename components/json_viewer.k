// JsonViewer — Browse a typed JSON tree, parse arbitrary JSON, find matching rows with
// substring highlights, paginate large arrays (50/page), smooth BranchRows folding,
// full keyboard navigation & shortcuts, and pretty-printed value / JS-path clipboard copy.
// Pure-K port of KUI registry/src/components/json_viewer.rs + family_story/navigation.rs.

namespace kui_json_viewer;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.editor;
import primitives.family;
import primitives.glyph;
import primitives.clipboard;

const ROW_H: f32 = 30.0;
const PAGE_SIZE: i64 = 50;

struct JsonCopied {
    pointer: u8[..128] = [],
    success: bool = true,
    fired: bool = false,
}

enum Kind {
    Object,
    Array,
    String,
    Number,
    Boolean,
    Null,
}

fn kind_is_branch(k: Kind) -> bool {
    match k {
        Object => true,
        Array => true,
        _ => false,
    }
}

fn kind_name(k: Kind) -> const u8[:] {
    match k {
        Object => "object",
        Array => "array",
        String => "string",
        Number => "number",
        Boolean => "boolean",
        Null => "null",
    }
}

struct StrSpan {
    off: i64 = 0,
    len: i64 = 0,
}

struct Node {
    key: StrSpan = StrSpan {},
    path: StrSpan = StrSpan {},
    pointer: StrSpan = StrSpan {},
    value: StrSpan = StrSpan {},
    raw_value: StrSpan = StrSpan {},
    kind: Kind = Kind.Null,
    parent: i64 = -1,
    position: i64 = 0,
    depth: i64 = 0,
    first_child: i64 = -1,
    last_child: i64 = -1,
    next_sibling: i64 = -1,
    child_count: i64 = 0,
}

struct Row {
    is_more: bool = false,
    node_id: i64 = 0,
}

struct Fade {
    from: f32 = 1.0,
    to: f32 = 1.0,
    start: f64 = -1.0,
    seconds: f32 = 0.16,
}

struct BranchSlot {
    row: Row = Row {},
    slide: kui_ui::Slide = kui_ui::Slide {},
    fade: Fade = Fade {},
}

struct RenderedRow {
    row: Row = Row {},
    height: f32 = 1.0,
    opacity: f32 = 1.0,
    live: bool = true,
}

root struct JsonViewer {
    id_str: const u8[:] = "json-viewer",
    str_pool: u8[>..] = [],
    nodes: Node[>..] = [],
    open: bool[>..] = [],
    pages: i64[>..] = [],
    search_pages: i64[>..] = [],
    search_closed: bool[>..] = [],
    chevrons: kui_ui::Slide[>..] = [],
    query: kui::Editor = kui::Editor { id: 0, .. },
    needle: u8[..128] = [],
    matches: i64[>..] = [],
    match_index: i64 = 0,
    selected: Row = Row {},
    hovered_node: i64 = -1,
    visible: Row[>..] = [],
    slots: BranchSlot[>..] = [],
    mounted: bool = false,
    scroll_y: f32 = 0.0,
    flight_active: bool = false,
    flight_slide: kui_ui::Slide = kui_ui::Slide {},
    flight_target: f32 = 0.0,
    marker: kui_ui::Slide = kui_ui::Slide {},
    has_marker: bool = false,
    copied_id: i64 = -1,
    copied_path: bool = false,
    copied_ok: bool = true,
    copied_until: f64 = 0.0,
    copy_generation: u64 = 0,
    last_copied: JsonCopied = JsonCopied {},
    max_height: f32 = 420.0,
}

fn pool_intern(jv: JsonViewer&, s: const u8[:]) -> StrSpan {
    let off = jv.str_pool.len;
    if s.len > 0 { jv.str_pool.append(s); }
    StrSpan { off: off, len: s.len }
}

fn pool_get(jv: const JsonViewer&, sp: StrSpan) -> const u8[:] {
    if sp.len <= 0 || sp.off < 0 || sp.off + sp.len > jv.str_pool.len { return ""; }
    jv.str_pool[sp.off..(sp.off + sp.len)]
}

fn selected_pointer(jv: const JsonViewer&) -> const u8[:] {
    let id = jv.selected.node_id;
    if id < 0 || id >= jv.nodes.len { return ""; }
    pool_get(jv, jv.nodes[id].pointer)
}

fn selected_path(jv: const JsonViewer&) -> const u8[:] {
    let id = jv.selected.node_id;
    if id < 0 || id >= jv.nodes.len { return ""; }
    pool_get(jv, jv.nodes[id].path)
}

fn with_max_height(jv: JsonViewer&, h: f32) {
    if h >= ROW_H {
        jv.max_height = h;
    } else if h > 0.0 {
        jv.max_height = ROW_H;
    }
}

fn fade_at(f: Fade, now: f64) -> f32 {
    if f.start < 0.0 { return 1.0; }
    let elapsed = (now - f.start) as f32;
    if elapsed <= 0.0 { return 0.0; }
    min(1.0, elapsed / max(0.001, f.seconds))
}

fn fade_sample(f: Fade, now: f64) -> f32 {
    let t = kui_ui::standard_ease(fade_at(f, now));
    f.from + (f.to - f.from) * t
}

fn fade_set(f: Fade&, visible: bool, seconds: f32, now: f64) {
    let to: f32 = if visible { 1.0 } else { 0.0 };
    if to == f.to { return; }
    f.from = fade_sample(f, now);
    f.to = to;
    f.start = now;
    f.seconds = max(0.001, seconds);
}

fn to_lower_cp(cp: u32) -> u32 {
    if cp >= 65 && cp <= 90 { return cp + 32; }
    if cp >= 0x00C0 && cp <= 0x00D6 { return cp + 32; }
    if cp >= 0x00D8 && cp <= 0x00DE { return cp + 32; }
    cp
}

fn append_utf8_dyn(out: u8[>..]&, cp: u32) {
    if cp < 0x80 {
        out.push(cp as u8);
    } else if cp < 0x800 {
        out.push((0xC0 | (cp >> 6)) as u8);
        out.push((0x80 | (cp & 0x3F)) as u8);
    } else if cp < 0x10000 {
        out.push((0xE0 | (cp >> 12)) as u8);
        out.push((0x80 | ((cp >> 6) & 0x3F)) as u8);
        out.push((0x80 | (cp & 0x3F)) as u8);
    } else {
        out.push((0xF0 | (cp >> 18)) as u8);
        out.push((0x80 | ((cp >> 12) & 0x3F)) as u8);
        out.push((0x80 | ((cp >> 6) & 0x3F)) as u8);
        out.push((0x80 | (cp & 0x3F)) as u8);
    }
}

fn trim_lower_utf8(s: const u8[:]) -> u8[>..] {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    var out: u8[>..] = [];
    var pos = lo;
    while pos < hi {
        let cp, nxt = kui_ui::utf8_next(s, pos);
        pos = if nxt > pos { nxt } else { pos + 1 };
        append_utf8_dyn(out, to_lower_cp(cp));
    }
    out
}

fn contains_ci(hay: const u8[:], needle_lower: const u8[:]) -> bool {
    if needle_lower.len == 0 { return true; }
    let hay_l = trim_lower_utf8(hay);
    if hay_l.len < needle_lower.len { return false; }
    var i: i64 = 0;
    let lim = hay_l.len - needle_lower.len + 1;
    while i < lim {
        var ok = true;
        var j: i64 = 0;
        while j < needle_lower.len {
            if hay_l[i + j] != needle_lower[j] {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn append_json_escaped(out: u8[>..]&, s: const u8[:]) {
    out.push('"');
    var i: i64 = 0;
    while i < s.len {
        let c = s[i];
        if c == '"' { out.append("\\\""); }
        else if c == '\\' { out.append("\\\\"); }
        else if c == '\n' { out.append("\\n"); }
        else if c == '\r' { out.append("\\r"); }
        else if c == '\t' { out.append("\\t"); }
        else if c < 0x20 { out.append(" "); }
        else { out.push(c); }
        i += 1;
    }
    out.push('"');
}

fn is_js_ident(s: const u8[:]) -> bool {
    if s.len == 0 { return false; }
    let c0 = s[0];
    let ok0 = c0 == '_' || c0 == '$' || (c0 >= 'a' && c0 <= 'z') || (c0 >= 'A' && c0 <= 'Z');
    if !ok0 { return false; }
    var i: i64 = 1;
    while i < s.len {
        let c = s[i];
        let ok = c == '_' || c == '$' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
        if !ok { return false; }
        i += 1;
    }
    true
}

fn make_child_path(parent_path: const u8[:], key: const u8[:], is_array: bool) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(parent_path);
    if is_array {
        out.push('[');
        out.append(key);
        out.push(']');
        return out;
    }
    if is_js_ident(key) {
        out.push('.');
        out.append(key);
        return out;
    }
    out.push('[');
    append_json_escaped(out, key);
    out.push(']');
    out
}

fn make_pointer(parent_ptr: const u8[:], key: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(parent_ptr);
    out.push('/');
    var i: i64 = 0;
    while i < key.len {
        let c = key[i];
        if c == '~' { out.append("~0"); }
        else if c == '/' { out.append("~1"); }
        else { out.push(c); }
        i += 1;
    }
    out
}

fn add_node(
    jv: JsonViewer&,
    parent: i64,
    key: const u8[:],
    kind: Kind,
    display_val: const u8[:],
    raw_val: const u8[:],
) -> i64 {
    let id = jv.nodes.len;
    var depth: i64 = 0;
    var pos: i64 = 0;
    var path_buf: u8[>..] = [];
    var ptr_buf: u8[>..] = [];

    if parent < 0 {
        path_buf.append(key);
    } else {
        depth = jv.nodes[parent].depth + 1;
        pos = jv.nodes[parent].child_count;
        let p_is_arr = jv.nodes[parent].kind == Kind.Array;
        let p_path = pool_get(jv, jv.nodes[parent].path);
        let p_ptr = pool_get(jv, jv.nodes[parent].pointer);
        path_buf = make_child_path(p_path, key, p_is_arr);
        ptr_buf = make_pointer(p_ptr, key);
    }

    let key_sp = pool_intern(jv, key);
    let path_sp = pool_intern(jv, path_buf[..]);
    let ptr_sp = pool_intern(jv, ptr_buf[..]);
    let val_sp = pool_intern(jv, display_val);
    let raw_sp = pool_intern(jv, raw_val);

    jv.nodes.push(Node {
        key: key_sp,
        path: path_sp,
        pointer: ptr_sp,
        value: val_sp,
        raw_value: raw_sp,
        kind: kind,
        parent: parent,
        position: pos,
        depth: depth,
        first_child: -1,
        last_child: -1,
        next_sibling: -1,
        child_count: 0,
    });
    jv.open.push(id == 0);
    jv.pages.push(PAGE_SIZE);
    jv.search_pages.push(0);
    jv.search_closed.push(false);
    jv.chevrons.push(kui_ui::slide_new(if id == 0 { 1.0 } else { 0.0 }));

    if parent >= 0 {
        if jv.nodes[parent].first_child < 0 {
            jv.nodes[parent].first_child = id;
            jv.nodes[parent].last_child = id;
        } else {
            let prev = jv.nodes[parent].last_child;
            jv.nodes[prev].next_sibling = id;
            jv.nodes[parent].last_child = id;
        }
        jv.nodes[parent].child_count += 1;
    }
    id
}

// Recompute object/array preview labels like `{ a, b, c, … }` or `[…]` after parsing children
fn refresh_branch_preview(jv: JsonViewer&, id: i64) {
    let nd = jv.nodes[id];
    if nd.kind == Kind.Array {
        let preview: const u8[:] = if nd.child_count == 0 { "[]" } else { "[…]" };
        jv.nodes[id].value = pool_intern(jv, preview);
    } else if nd.kind == Kind.Object {
        if nd.child_count == 0 {
            jv.nodes[id].value = pool_intern(jv, "{}");
        } else {
            var buf: u8[>..] = [];
            buf.append("{ ");
            var cur = nd.first_child;
            var taken: i64 = 0;
            while cur >= 0 && taken < 3 {
                if taken > 0 { buf.append(", "); }
                buf.append(pool_get(jv, jv.nodes[cur].key));
                cur = jv.nodes[cur].next_sibling;
                taken += 1;
            }
            if nd.child_count > 3 {
                buf.append(", …");
            }
            buf.append(" }");
            jv.nodes[id].value = pool_intern(jv, buf[..]);
        }
    }
}

// Recursive pretty-printer matching serde_json::to_string_pretty for copying objects/arrays.
recursive fn serialize_pretty(jv: const JsonViewer&, id: i64, indent: i64, out: u8[>..]&) {
    if id < 0 || id >= jv.nodes.len { return; }
    let nd = jv.nodes[id];
    match nd.kind {
        Object => {
            if nd.child_count == 0 {
                out.append("{}");
                return;
            }
            out.append("{\n");
            var cur = nd.first_child;
            var first = true;
            while cur >= 0 {
                if !first { out.append(",\n"); }
                first = false;
                var sp: i64 = 0;
                while sp < indent + 2 { out.push(' '); sp += 1; }
                append_json_escaped(out, pool_get(jv, jv.nodes[cur].key));
                out.append(": ");
                serialize_pretty(jv, cur, indent + 2, out);
                cur = jv.nodes[cur].next_sibling;
            }
            out.push('\n');
            var sp2: i64 = 0;
            while sp2 < indent { out.push(' '); sp2 += 1; }
            out.push('}');
        },
        Array => {
            if nd.child_count == 0 {
                out.append("[]");
                return;
            }
            out.append("[\n");
            var cur = nd.first_child;
            var first = true;
            while cur >= 0 {
                if !first { out.append(",\n"); }
                first = false;
                var sp: i64 = 0;
                while sp < indent + 2 { out.push(' '); sp += 1; }
                serialize_pretty(jv, cur, indent + 2, out);
                cur = jv.nodes[cur].next_sibling;
            }
            out.push('\n');
            var sp2: i64 = 0;
            while sp2 < indent { out.push(' '); sp2 += 1; }
            out.push(']');
        },
        String => {
            append_json_escaped(out, pool_get(jv, nd.raw_value));
        },
        _ => {
            out.append(pool_get(jv, nd.raw_value));
        },
    }
}

// Self-contained RFC 8259 JSON parser indexing directly into JsonViewer arena
struct JsonParser {
    pos: i64 = 0,
}

fn skip_ws(src: const u8[:], p: JsonParser&) {
    while p.pos < src.len {
        let c = src[p.pos];
        if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
            p.pos += 1;
        } else {
            break;
        }
    }
}

fn hex_val(c: u8) -> u32, bool {
    if c >= '0' && c <= '9' { return (c - '0') as u32, true; }
    if c >= 'a' && c <= 'f' { return (c - 'a' + 10) as u32, true; }
    if c >= 'A' && c <= 'F' { return (c - 'A' + 10) as u32, true; }
    return 0, false;
}

fn parse_string_raw(src: const u8[:], p: JsonParser&) -> u8[>..], bool {
    var out: u8[>..] = [];
    if p.pos >= src.len || src[p.pos] != '"' { return out, false; }
    p.pos += 1;
    while p.pos < src.len {
        let c = src[p.pos];
        p.pos += 1;
        if c == '"' { return out, true; }
        if c == '\\' && p.pos < src.len {
            let esc = src[p.pos];
            p.pos += 1;
            if esc == '"' { out.push('"'); }
            else if esc == '\\' { out.push('\\'); }
            else if esc == '/' { out.push('/'); }
            else if esc == 'b' { out.push(8); }
            else if esc == 'f' { out.push(12); }
            else if esc == 'n' { out.push('\n'); }
            else if esc == 'r' { out.push('\r'); }
            else if esc == 't' { out.push('\t'); }
            else if esc == 'u' && p.pos + 4 <= src.len {
                let h0, ok0 = hex_val(src[p.pos]);
                let h1, ok1 = hex_val(src[p.pos + 1]);
                let h2, ok2 = hex_val(src[p.pos + 2]);
                let h3, ok3 = hex_val(src[p.pos + 3]);
                if ok0 && ok1 && ok2 && ok3 {
                    let cp = (h0 << 12) | (h1 << 8) | (h2 << 4) | h3;
                    append_utf8_dyn(out, cp);
                    p.pos += 4;
                }
            } else {
                out.push(esc);
            }
        } else {
            out.push(c);
        }
    }
    return out, false;
}

recursive fn parse_value_into(jv: JsonViewer&, src: const u8[:], p: JsonParser&, parent: i64, key_sp: StrSpan) -> bool {
    skip_ws(src, p);
    if p.pos >= src.len { return false; }
    let c = src[p.pos];
    if c == '{' {
        p.pos += 1;
        let obj_id = add_node(jv, parent, pool_get(jv, key_sp), Kind.Object, "{}", "{}");
        skip_ws(src, p);
        if p.pos < src.len && src[p.pos] == '}' {
            p.pos += 1;
            refresh_branch_preview(jv, obj_id);
            return true;
        }
        while p.pos < src.len {
            skip_ws(src, p);
            var child_key_sp = StrSpan {};
            var kok = false;
            {
                let kbuf, ok_s = parse_string_raw(src, p);
                kok = ok_s;
                if kok { child_key_sp = pool_intern(jv, kbuf[..]); }
            }
            if !kok { return false; }
            skip_ws(src, p);
            if p.pos >= src.len || src[p.pos] != ':' { return false; }
            p.pos += 1;
            if !parse_value_into(jv, src, p, obj_id, child_key_sp) { return false; }
            skip_ws(src, p);
            if p.pos < src.len && src[p.pos] == ',' {
                p.pos += 1;
            } else if p.pos < src.len && src[p.pos] == '}' {
                p.pos += 1;
                break;
            } else {
                return false;
            }
        }
        refresh_branch_preview(jv, obj_id);
        return true;
    } else if c == '[' {
        p.pos += 1;
        let arr_id = add_node(jv, parent, pool_get(jv, key_sp), Kind.Array, "[]", "[]");
        skip_ws(src, p);
        if p.pos < src.len && src[p.pos] == ']' {
            p.pos += 1;
            refresh_branch_preview(jv, arr_id);
            return true;
        }
        var idx: i64 = 0;
        while p.pos < src.len {
            var idx_sp = StrSpan {};
            {
                let idx_s = str(idx);
                idx_sp = pool_intern(jv, idx_s[..]);
            }
            if !parse_value_into(jv, src, p, arr_id, idx_sp) { return false; }
            idx += 1;
            skip_ws(src, p);
            if p.pos < src.len && src[p.pos] == ',' {
                p.pos += 1;
            } else if p.pos < src.len && src[p.pos] == ']' {
                p.pos += 1;
                break;
            } else {
                return false;
            }
        }
        refresh_branch_preview(jv, arr_id);
        return true;
    } else if c == '"' {
        let sbuf, sok = parse_string_raw(src, p);
        if !sok { return false; }
        var disp: u8[>..] = [];
        append_json_escaped(disp, sbuf[..]);
        let _ = add_node(jv, parent, pool_get(jv, key_sp), Kind.String, disp[..], sbuf[..]);
        return true;
    } else if c == 't' && p.pos + 4 <= src.len && src[p.pos..(p.pos + 4)] == "true" {
        p.pos += 4;
        let _ = add_node(jv, parent, pool_get(jv, key_sp), Kind.Boolean, "true", "true");
        return true;
    } else if c == 'f' && p.pos + 5 <= src.len && src[p.pos..(p.pos + 5)] == "false" {
        p.pos += 5;
        let _ = add_node(jv, parent, pool_get(jv, key_sp), Kind.Boolean, "false", "false");
        return true;
    } else if c == 'n' && p.pos + 4 <= src.len && src[p.pos..(p.pos + 4)] == "null" {
        p.pos += 4;
        let _ = add_node(jv, parent, pool_get(jv, key_sp), Kind.Null, "null", "null");
        return true;
    } else if c == '-' || (c >= '0' && c <= '9') {
        let start = p.pos;
        if src[p.pos] == '-' { p.pos += 1; }
        while p.pos < src.len && src[p.pos] >= '0' && src[p.pos] <= '9' { p.pos += 1; }
        if p.pos < src.len && src[p.pos] == '.' {
            p.pos += 1;
            while p.pos < src.len && src[p.pos] >= '0' && src[p.pos] <= '9' { p.pos += 1; }
        }
        if p.pos < src.len && (src[p.pos] == 'e' || src[p.pos] == 'E') {
            p.pos += 1;
            if p.pos < src.len && (src[p.pos] == '+' || src[p.pos] == '-') { p.pos += 1; }
            while p.pos < src.len && src[p.pos] >= '0' && src[p.pos] <= '9' { p.pos += 1; }
        }
        let num_s = src[start..p.pos];
        let _ = add_node(jv, parent, pool_get(jv, key_sp), Kind.Number, num_s, num_s);
        return true;
    }
    false
}

fn reset_viewer_state(jv: JsonViewer&, id: const u8[:]) {
    jv.id_str = id;
    jv.str_pool.resize(0);
    jv.nodes.resize(0);
    jv.open.resize(0);
    jv.pages.resize(0);
    jv.search_pages.resize(0);
    jv.search_closed.resize(0);
    jv.chevrons.resize(0);
    let base = kui_ui::eid_hash(id);
    jv.query = kui::editor_new(id, kui::InputMode.Search, "Search keys and values");
    jv.query.id = kui_ui::eid_child(base, "search-input");
    jv.needle.resize(0);
    jv.matches.resize(0);
    jv.match_index = 0;
    jv.selected = Row { is_more: false, node_id: 0 };
    jv.hovered_node = -1;
    jv.visible.resize(0);
    jv.slots.resize(0);
    jv.mounted = false;
    jv.scroll_y = 0.0;
    jv.flight_active = false;
    jv.flight_slide.reset(0.0);
    jv.flight_target = 0.0;
    jv.marker.reset(0.0);
    jv.has_marker = false;
    jv.copied_id = -1;
    jv.copied_path = false;
    jv.copied_ok = true;
    jv.copied_until = 0.0;
    jv.copy_generation = 0;
    jv.last_copied = JsonCopied {};
    jv.max_height = 420.0;
}

fn is_open(jv: const JsonViewer&, id: i64) -> bool {
    if id < 0 || id >= jv.nodes.len { return false; }
    !jv.search_closed[id] && (jv.open[id] || jv.search_pages[id] > 0)
}

fn node_limit(jv: const JsonViewer&, id: i64) -> i64 {
    max(jv.pages[id], jv.search_pages[id])
}

fn row_eq(a: Row, b: Row) -> bool {
    a.is_more == b.is_more && a.node_id == b.node_id
}

fn nth_child(jv: const JsonViewer&, parent_id: i64, idx: i64) -> i64 {
    var cur = jv.nodes[parent_id].first_child;
    var k: i64 = 0;
    while cur >= 0 && k < idx {
        cur = jv.nodes[cur].next_sibling;
        k += 1;
    }
    cur
}

fn rebuild(jv: JsonViewer&) {
    jv.visible.resize(0);
    if jv.nodes.len == 0 { return; }
    var stack: Row[>..] = [];
    stack.push(Row { is_more: false, node_id: 0 });
    while stack.len > 0 {
        let r = stack[stack.len - 1];
        stack.pop();
        jv.visible.push(r);
        if !r.is_more && is_open(jv, r.node_id) {
            let cnt = jv.nodes[r.node_id].child_count;
            let lim = min(node_limit(jv, r.node_id), cnt);
            if lim < cnt {
                stack.push(Row { is_more: true, node_id: r.node_id });
            }
            var tmp_c: i64[>..] = [];
            var cur = jv.nodes[r.node_id].first_child;
            var k: i64 = 0;
            while cur >= 0 && k < lim {
                tmp_c.push(cur);
                cur = jv.nodes[cur].next_sibling;
                k += 1;
            }
            var j = tmp_c.len - 1;
            while j >= 0 {
                stack.push(Row { is_more: false, node_id: tmp_c[j] });
                j -= 1;
            }
        }
    }
    // Keep selected visible
    var found = false;
    var i: i64 = 0;
    while i < jv.visible.len {
        if row_eq(jv.visible[i], jv.selected) { found = true; break; }
        i += 1;
    }
    while !found && jv.visible.len > 0 {
        if jv.selected.is_more {
            jv.selected = Row { is_more: false, node_id: jv.selected.node_id };
        } else {
            let par = jv.nodes[jv.selected.node_id].parent;
            jv.selected = Row { is_more: false, node_id: if par >= 0 { par } else { 0 } };
        }
        jv.has_marker = false;
        var si: i64 = 0;
        while si < jv.visible.len {
            if row_eq(jv.visible[si], jv.selected) { found = true; break; }
            si += 1;
        }
        if jv.selected.node_id == 0 && !jv.selected.is_more { break; }
    }
}

fn load_json(jv: JsonViewer&, id: const u8[:], title: const u8[:], json_src: const u8[:]) -> bool {
    reset_viewer_state(jv, id);
    var parser = JsonParser { pos: 0 };
    let title_sp = pool_intern(jv, title);
    let ok = parse_value_into(jv, json_src, parser, -1, title_sp);
    if !ok || jv.nodes.len == 0 {
        let _ = add_node(jv, -1, title, Kind.Null, "null", "null");
    }
    rebuild(jv);
    ok
}

fn pad4(n: i64) -> u8[..8] {
    var out: u8[..8] = [];
    if n < 10 { out.append("000"); }
    else if n < 100 { out.append("00"); }
    else if n < 1000 { out.append("0"); }
    out.append(str(n));
    out
}

fn pad2(n: i64) -> u8[..4] {
    var out: u8[..4] = [];
    if n < 10 { out.append("0"); }
    out.append(str(n));
    out
}

fn init_demo_order(jv: JsonViewer&, id: const u8[:] = "json-viewer") {
    reset_viewer_state(jv, id);
    let root = add_node(jv, -1, "order", Kind.Object, "{ amount_total, currency, customer, … }", "{}");
    let _ = add_node(jv, root, "id", Kind.String, "\"ord_8Kd2Q7\"", "ord_8Kd2Q7");
    let _ = add_node(jv, root, "status", Kind.String, "\"paid\"", "paid");
    let _ = add_node(jv, root, "currency", Kind.String, "\"usd\"", "usd");
    let _ = add_node(jv, root, "amount_total", Kind.Number, "48600", "48600");

    let cust = add_node(jv, root, "customer", Kind.Object, "{ address, email, id, … }", "{}");
    let _ = add_node(jv, cust, "id", Kind.String, "\"cus_70\"", "cus_70");
    let _ = add_node(jv, cust, "name", Kind.String, "\"Sam Reyes\"", "Sam Reyes");
    let _ = add_node(jv, cust, "email", Kind.String, "\"sam@example.com\"", "sam@example.com");
    let addr = add_node(jv, cust, "address", Kind.Object, "{ city, country }", "{}");
    let _ = add_node(jv, addr, "city", Kind.String, "\"Seattle\"", "Seattle");
    let _ = add_node(jv, addr, "country", Kind.String, "\"US\"", "US");
    let _ = add_node(jv, cust, "language", Kind.String, "\"en\"", "en");

    let items = add_node(jv, root, "items", Kind.Array, "[…]", "[]");
    let skus: (const u8[:])[3] = ["linen", "stone", "oak"];
    let qtys: (const u8[:])[3] = ["2", "1", "3"];
    var ii: i64 = 0;
    while ii < 3 {
        let idx_s = str(ii);
        let item_n = add_node(jv, items, idx_s[..], Kind.Object, "{ sku, quantity }", "{}");
        let sku_q = str("\"", skus[ii], "\"");
        let _ = add_node(jv, item_n, "sku", Kind.String, sku_q[..], skus[ii]);
        let _ = add_node(jv, item_n, "quantity", Kind.Number, qtys[ii], qtys[ii]);
        refresh_branch_preview(jv, item_n);
        ii += 1;
    }

    let ship = add_node(jv, root, "shipping", Kind.Object, "{ carrier, service, tracking, … }", "{}");
    let _ = add_node(jv, ship, "carrier", Kind.String, "\"Ground\"", "Ground");
    let _ = add_node(jv, ship, "service", Kind.String, "\"tracked\"", "tracked");
    let _ = add_node(jv, ship, "tracking", Kind.String, "\"0004472\"", "0004472");
    let _ = add_node(jv, ship, "delivered", Kind.Boolean, "true", "true");

    let _ = add_node(jv, root, "discount", Kind.Null, "null", "null");

    let meta = add_node(jv, root, "metadata", Kind.Object, "{ campaign id, gift wrap }", "{}");
    let _ = add_node(jv, meta, "campaign id", Kind.String, "\"spring\"", "spring");
    let _ = add_node(jv, meta, "gift wrap", Kind.Boolean, "false", "false");

    let events = add_node(jv, root, "events", Kind.Array, "[…]", "[]");
    let ev_types: (const u8[:])[3] = ["order_read", "cart_updated", "email_opened"];
    let agents: (const u8[:])[3] = ["Desktop", "Mobile", "Tablet"];
    var ei: i64 = 0;
    while ei < 180 {
        let idx_s = str(ei);
        let ev_n = add_node(jv, events, idx_s[..], Kind.Object, "{ id, type, at, … }", "{}");
        let eid_raw = str("evt_", pad4(ei));
        let eid_q = str("\"", eid_raw[..], "\"");
        let _ = add_node(jv, ev_n, "id", Kind.String, eid_q[..], eid_raw[..]);
        let et_raw = if ei % 5 == 3 { "payment_authorized" } else { ev_types[ei % 3] };
        let et_q = str("\"", et_raw, "\"");
        let _ = add_node(jv, ev_n, "type", Kind.String, et_q[..], et_raw);
        let hh = pad2((ei / 6) % 24);
        let mm = pad2((ei * 7) % 60);
        let at_raw = str("2026-09-14T", hh[..], ":", mm[..], ":00Z");
        let at_q = str("\"", at_raw[..], "\"");
        let _ = add_node(jv, ev_n, "at", Kind.String, at_q[..], at_raw[..]);
        let ag_raw = agents[ei % 3];
        let ag_q = str("\"", ag_raw, "\"");
        let _ = add_node(jv, ev_n, "agent", Kind.String, ag_q[..], ag_raw);
        if ei == 131 {
            let _ = add_node(
                jv,
                ev_n,
                "note",
                Kind.String,
                "\"Refund requested for a damaged item\"",
                "Refund requested for a damaged item",
            );
        }
        ei += 1;
    }
    refresh_branch_preview(jv, root);
    refresh_branch_preview(jv, cust);
    refresh_branch_preview(jv, addr);
    refresh_branch_preview(jv, ship);
    refresh_branch_preview(jv, meta);
    rebuild(jv);
}

fn init_viewer(jv: JsonViewer&, id: const u8[:] = "json-viewer") {
    init_demo_order(jv, id);
}

fn reveal(jv: JsonViewer&, ui: kui_ui::Ui&, center: bool, rm: bool) {
    var pos: i64 = -1;
    var i: i64 = 0;
    while i < jv.visible.len {
        if row_eq(jv.visible[i], jv.selected) { pos = i; break; }
        i += 1;
    }
    if pos < 0 { return; }
    let view = max(ROW_H, jv.max_height);
    let current = jv.scroll_y;
    let top = 6.0 + ROW_H * pos;
    var target = current;
    if center {
        target = top - (view - ROW_H) * 0.5;
    } else if top < current + 4.0 {
        target = top - 4.0;
    } else if top + ROW_H > current + view - 4.0 {
        target = top + ROW_H + 4.0 - view;
    }
    let max_off = max(0.0, 12.0 + ROW_H * jv.visible.len - view);
    target = kui_ui::clampf(target, 0.0, max_off);

    if rm {
        jv.scroll_y = target;
        jv.flight_active = false;
        jv.flight_slide.reset(target);
        jv.flight_target = target;
    } else {
        if !jv.flight_active {
            jv.flight_slide.reset(current);
        }
        jv.flight_slide.duration(target, 0.24, false);
        jv.flight_target = target;
        jv.flight_active = true;
        ui.request_animation_frame();
    }
}

fn run_search(jv: JsonViewer&, ui: kui_ui::Ui&, rm: bool) {
    let q = trim_lower_utf8(jv.query.text_value());
    let qlim = min(q.len, 128);
    if jv.needle[..] == q[0..qlim] { return; }
    jv.needle.resize(0);
    if qlim > 0 { jv.needle.append(q[0..qlim]); }

    var ni: i64 = 0;
    while ni < jv.nodes.len {
        jv.search_pages[ni] = 0;
        jv.search_closed[ni] = false;
        ni += 1;
    }
    jv.matches.resize(0);
    jv.match_index = 0;

    if jv.needle.len > 0 {
        var i: i64 = 0;
        while i < jv.nodes.len {
            let nd = jv.nodes[i];
            let p_is_arr = nd.parent >= 0 && jv.nodes[nd.parent].kind == Kind.Array;
            let key_hit = nd.parent >= 0 && !p_is_arr && contains_ci(pool_get(jv, nd.key), jv.needle[..]);
            let val_hit = !kind_is_branch(nd.kind) && contains_ci(pool_get(jv, nd.raw_value), jv.needle[..]);
            if key_hit || val_hit {
                jv.matches.push(i);
                var cur = i;
                while jv.nodes[cur].parent >= 0 {
                    let par = jv.nodes[cur].parent;
                    let req = jv.nodes[cur].position + 1;
                    if req > jv.search_pages[par] {
                        jv.search_pages[par] = req;
                    }
                    cur = par;
                }
                if jv.matches.len >= 2000 { break; }
            }
            i += 1;
        }
    }
    rebuild(jv);
    if jv.matches.len > 0 {
        jv.selected = Row { is_more: false, node_id: jv.matches[0] };
    }
    reveal(jv, ui, jv.matches.len > 0, rm);
}

fn next_match(jv: JsonViewer&, ui: kui_ui::Ui&, step: i64, rm: bool) {
    let n = jv.matches.len;
    if n == 0 { return; }
    var idx = (jv.match_index + step) % n;
    if idx < 0 { idx += n; }
    jv.match_index = idx;
    let id = jv.matches[idx];
    var par = jv.nodes[id].parent;
    while par >= 0 {
        jv.search_closed[par] = false;
        par = jv.nodes[par].parent;
    }
    rebuild(jv);
    jv.selected = Row { is_more: false, node_id: id };
    reveal(jv, ui, true, rm);
}

fn activate_row(jv: JsonViewer&, ui: kui_ui::Ui&, r: Row, rm: bool) {
    jv.selected = r;
    let id = r.node_id;
    if r.is_more {
        let start = node_limit(jv, id);
        let first = nth_child(jv, id, start);
        if first < 0 { return; }
        jv.pages[id] = start + PAGE_SIZE;
        jv.selected = Row { is_more: false, node_id: first };
    } else if kind_is_branch(jv.nodes[id].kind) {
        if is_open(jv, id) {
            jv.open[id] = false;
            if jv.search_pages[id] > 0 {
                jv.search_closed[id] = true;
            }
        } else {
            jv.search_closed[id] = false;
            jv.open[id] = true;
        }
    }
    rebuild(jv);
    reveal(jv, ui, false, rm);
}

fn expand_all(jv: JsonViewer&, ui: kui_ui::Ui&, open_flag: bool, rm: bool) {
    var i: i64 = 0;
    while i < jv.nodes.len {
        jv.search_closed[i] = false;
        jv.open[i] = false;
        i += 1;
    }
    if open_flag {
        var j: i64 = 0;
        while j < jv.nodes.len {
            if kind_is_branch(jv.nodes[j].kind) {
                jv.open[j] = true;
            }
            j += 1;
        }
    } else {
        if jv.nodes.len > 0 { jv.open[0] = true; }
        var j: i64 = 0;
        while j < jv.nodes.len {
            jv.pages[j] = PAGE_SIZE;
            if j != 0 && jv.search_pages[j] > 0 {
                jv.search_closed[j] = true;
            }
            j += 1;
        }
        jv.selected = Row { is_more: false, node_id: 0 };
        jv.flight_active = false;
        jv.scroll_y = 0.0;
    }
    rebuild(jv);
    reveal(jv, ui, false, rm);
}

fn copy_node(jv: JsonViewer&, ui: kui_ui::Ui&, id: i64, path_only: bool) {
    if id < 0 || id >= jv.nodes.len { return; }
    let nd = jv.nodes[id];
    var ok = false;
    if path_only {
        ok = kui::clipboard_write(ui, pool_get(jv, nd.path));
    } else if nd.kind == Kind.String {
        ok = kui::clipboard_write(ui, pool_get(jv, nd.raw_value));
    } else if kind_is_branch(nd.kind) {
        var pretty: u8[>..] = [];
        serialize_pretty(jv, id, 0, pretty);
        ok = kui::clipboard_write(ui, pretty[..]);
    } else {
        ok = kui::clipboard_write(ui, pool_get(jv, nd.raw_value));
    }
    jv.copy_generation += 1;
    jv.copied_id = id;
    jv.copied_path = path_only;
    jv.copied_ok = ok;
    jv.copied_until = kui_ui::now_secs() + 1.4;
    jv.last_copied = JsonCopied { success: ok, fired: true, .. };
    let ptr = pool_get(jv, nd.pointer);
    let plim = min(ptr.len, 128);
    if plim > 0 { jv.last_copied.pointer.append(ptr[0..plim]); }
    ui.request_animation_frame();
}

// BranchRows::smooth_height() matching Rust primitives/nav.rs:373-456
fn sync_branch_rows(jv: JsonViewer&, ui: kui_ui::Ui&, still: bool, now: f64) -> RenderedRow[>..] {
    var out: RenderedRow[>..] = [];
    let n_vis = jv.visible.len;
    if !jv.mounted || max(n_vis, jv.slots.len) > 400 || still {
        jv.mounted = true;
        jv.slots.resize(0);
        var i: i64 = 0;
        while i < n_vis {
            jv.slots.push(BranchSlot {
                row: jv.visible[i],
                slide: kui_ui::slide_new(1.0),
                fade: Fade { from: 1.0, to: 1.0, start: -1.0, seconds: 0.16 },
            });
            out.push(RenderedRow { row: jv.visible[i], height: 1.0, opacity: 1.0, live: true });
            i += 1;
        }
        return out;
    }

    var live_has: bool[>..] = [];
    var live_slides: kui_ui::Slide[>..] = [];
    var live_fades: Fade[>..] = [];
    live_has.resize(n_vis, false);
    live_slides.resize(n_vis, kui_ui::slide_new(0.0));
    live_fades.resize(n_vis, Fade { from: 0.0, to: 0.0, start: -1.0, seconds: 0.16 });

    var dep_slots: BranchSlot[>..] = [];
    var dep_anchors: i64[>..] = [];
    var anchor = n_vis;

    var si: i64 = jv.slots.len - 1;
    while si >= 0 {
        var old = jv.slots[si];
        var found: i64 = -1;
        var vi: i64 = 0;
        while vi < n_vis {
            if row_eq(jv.visible[vi], old.row) {
                found = vi;
                break;
            }
            vi += 1;
        }
        if found >= 0 {
            anchor = found;
            live_has[found] = true;
            live_slides[found] = old.slide;
            live_fades[found] = old.fade;
        } else {
            old.slide.duration(0.0, 0.40, false);
            let h, active = old.slide.value(false);
            if active { ui.request_animation_frame(); }
            if h > 0.001 {
                dep_slots.push(old);
                dep_anchors.push(anchor);
            }
        }
        si -= 1;
    }

    var next_slots: BranchSlot[>..] = [];
    var bucket: i64 = 0;
    while bucket <= n_vis {
        var di: i64 = dep_slots.len - 1;
        while di >= 0 {
            if dep_anchors[di] == bucket {
                var ds = dep_slots[di];
                let dh, dact = ds.slide.value(false);
                if dact { ui.request_animation_frame(); }
                fade_set(ds.fade, false, 0.16, now);
                if fade_at(ds.fade, now) < 1.0 { ui.request_animation_frame(); }
                let dop = kui_ui::clamp01(fade_sample(ds.fade, now));
                out.push(RenderedRow { row: ds.row, height: kui_ui::clamp01(dh), opacity: dop, live: false });
                next_slots.push(ds);
            }
            di -= 1;
        }
        if bucket < n_vis {
            var sl = if live_has[bucket] { live_slides[bucket] } else { kui_ui::slide_new(0.0) };
            var fd = if live_has[bucket] { live_fades[bucket] } else { Fade { from: 0.0, to: 0.0, start: -1.0, seconds: 0.16 } };
            sl.duration(1.0, 0.40, false);
            let lh, lact = sl.value(false);
            if lact { ui.request_animation_frame(); }
            fade_set(fd, true, 0.16, now);
            if fade_at(fd, now) < 1.0 { ui.request_animation_frame(); }
            let lop = kui_ui::clamp01(fade_sample(fd, now));
            out.push(RenderedRow { row: jv.visible[bucket], height: kui_ui::clamp01(lh), opacity: lop, live: true });
            next_slots.push(BranchSlot { row: jv.visible[bucket], slide: sl, fade: fd });
        }
        bucket += 1;
    }

    jv.slots.resize(next_slots.len, BranchSlot {});
    var ci: i64 = 0;
    while ci < next_slots.len {
        jv.slots[ci] = next_slots[ci];
        ci += 1;
    }
    out
}

// Render code text with inline substring match highlights matching Rust `JsonViewer::code`.
fn render_code_highlighted(
    ui: kui_ui::Ui&,
    text: const u8[:],
    needle_lower: const u8[:],
    color: kgpui::Hsla,
    has_mark: bool,
    mark_bg: kgpui::Hsla,
    sz: f32,
) -> kui_ui::El {
    if !has_mark || needle_lower.len == 0 || text.len < needle_lower.len {
        return kui_ui::text_el(ui, text)
            .min_w_0()
            .truncate()
            .font_mono()
            .text_size(sz)
            .line_height(19.0)
            .text_color(color)
            .whitespace_nowrap();
    }
    // Find ASCII/Latin case-folded match spans mapped to original byte boundaries
    var row_el = kui_ui::div(ui)
        .min_w_0()
        .overflow_hidden()
        .flex_row()
        .items_center();

    var cursor: i64 = 0;
    var scan: i64 = 0;
    var any_hit = false;
    while scan + needle_lower.len <= text.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle_lower.len {
            let b = text[scan + j];
            let lb: u8 = if b >= 'A' && b <= 'Z' { b + 32 } else { b };
            if lb != needle_lower[j] {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok {
            any_hit = true;
            if scan > cursor {
                row_el = row_el.child(
                    kui_ui::text_el(ui, text[cursor..scan])
                        .flex_none()
                        .font_mono()
                        .text_size(sz)
                        .line_height(19.0)
                        .text_color(color)
                        .whitespace_nowrap()
                );
            }
            row_el = row_el.child(
                kui_ui::div(ui)
                    .flex_none()
                    .rounded(2.0)
                    .bg(mark_bg)
                    .child(
                        kui_ui::text_el(ui, text[scan..(scan + needle_lower.len)])
                            .font_mono()
                            .text_size(sz)
                            .line_height(19.0)
                            .text_color(color)
                            .whitespace_nowrap()
                    )
            );
            scan += needle_lower.len;
            cursor = scan;
        } else {
            scan += 1;
        }
    }
    if !any_hit {
        return kui_ui::text_el(ui, text)
            .min_w_0()
            .truncate()
            .font_mono()
            .text_size(sz)
            .line_height(19.0)
            .text_color(color)
            .whitespace_nowrap();
    }
    if cursor < text.len {
        row_el = row_el.child(
            kui_ui::text_el(ui, text[cursor..text.len])
                .min_w_0()
                .truncate()
                .font_mono()
                .text_size(sz)
                .line_height(19.0)
                .text_color(color)
                .whitespace_nowrap()
        );
    }
    row_el
}

fn count_label_str(ui: const kui_ui::Ui&, nd: Node) -> u8[..48] {
    var out: u8[..48] = [];
    out.append(str(nd.child_count));
    out.append(" ");
    if nd.kind == Kind.Array {
        out.append(kui::tr(ui, if nd.child_count == 1 { "item" } else { "items" }, "项"));
    } else {
        out.append(kui::tr(ui, if nd.child_count == 1 { "key" } else { "keys" }, "个键"));
    }
    out
}

fn handle_tree_keys(jv: JsonViewer&, ui: kui_ui::Ui&, tree_id: u64, rm: bool) {
    if ui.is_focused(jv.query.id) { return; }
    if !ui.is_focused(tree_id) { return; }
    if jv.visible.len == 0 { return; }

    var pos: i64 = 0;
    var vi: i64 = 0;
    while vi < jv.visible.len {
        if row_eq(jv.visible[vi], jv.selected) { pos = vi; break; }
        vi += 1;
    }
    let cur_row = jv.visible[pos];
    let id = cur_row.node_id;

    // Check shortcuts: `/`, Ctrl/Cmd+C, Ctrl/Cmd+Shift+C
    var ei: i64 = 0;
    while ei < ui.events.len {
        let ev = ui.events[ei];
        if ev.kind == kui_ui::UiEventKind.TextInput && ev.codepoint == '/' {
            ui.set_focus(jv.query.id, true);
            return;
        }
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if kn == "/" {
                ui.set_focus(jv.query.id, true);
                return;
            }
            if (ev.ctrl || ev.meta) && (kn == "c" || kn == "C") {
                if !cur_row.is_more {
                    copy_node(jv, ui, id, ev.shift);
                }
                return;
            }
        }
        ei += 1;
    }

    var changed = false;
    var next_row = cur_row;

    if ui.key_pressed_named("Up") {
        let p2 = max(0, pos - 1);
        next_row = jv.visible[p2];
        changed = true;
    } else if ui.key_pressed_named("Down") {
        if pos + 1 < jv.visible.len {
            next_row = jv.visible[pos + 1];
            changed = true;
        }
    } else if ui.key_pressed_named("Home") {
        next_row = jv.visible[0];
        changed = true;
    } else if ui.key_pressed_named("End") {
        next_row = jv.visible[jv.visible.len - 1];
        changed = true;
    } else if ui.key_pressed_named("Right") {
        if !cur_row.is_more && kind_is_branch(jv.nodes[id].kind) {
            if is_open(jv, id) {
                let fc = jv.nodes[id].first_child;
                if fc >= 0 {
                    next_row = Row { is_more: false, node_id: fc };
                    changed = true;
                }
            } else {
                activate_row(jv, ui, cur_row, rm);
                return;
            }
        }
    } else if ui.key_pressed_named("Left") {
        if !cur_row.is_more && kind_is_branch(jv.nodes[id].kind) && is_open(jv, id) {
            activate_row(jv, ui, cur_row, rm);
            return;
        } else if cur_row.is_more {
            next_row = Row { is_more: false, node_id: id };
            changed = true;
        } else {
            let par = jv.nodes[id].parent;
            if par >= 0 {
                next_row = Row { is_more: false, node_id: par };
                changed = true;
            }
        }
    } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ") {
        activate_row(jv, ui, cur_row, rm);
        return;
    }

    if changed {
        jv.selected = next_row;
        reveal(jv, ui, false, rm);
    }
}

fn render_copy_btn(
    jv: const JsonViewer&,
    ui: kui_ui::Ui&,
    eid: u64,
    id: i64,
    path_only: bool,
    footer: bool,
    now: f64,
    p: kui::Paint,
    r: f32,
) -> kui_ui::El {
    let is_copied = now < jv.copied_until && jv.copied_id == id && jv.copied_path == path_only;
    let lbl: const u8[:] = if is_copied {
        if jv.copied_ok { kui::tr(ui, "Copied", "已复制") } else { kui::tr(ui, "Copy failed", "复制失败") }
    } else if path_only {
        kui::tr(ui, "Copy path", "复制路径")
    } else {
        kui::tr(ui, "Copy value", "复制值")
    };
    let g = if is_copied {
        if jv.copied_ok { kui::Glyph.Check } else { kui::Glyph.Alert }
    } else if path_only && !footer {
        kui::Glyph.Link
    } else {
        kui::Glyph.Copy
    };
    let col = if is_copied {
        if jv.copied_ok { p.success } else { p.danger }
    } else {
        p.secondary
    };
    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(lbl)
        .tab_index(if footer { 0 } else { -1 })
        .size(if footer { 30.0 } else { 26.0 })
        .flex_none()
        .rounded(r)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .hover_bg(p.hover)
        .active_bg(p.line)
        .focus_ring(p.focus)
        .child(kui::glyph_icon(ui, g, 14.0, col))
}

fn render(jv: JsonViewer&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let t = kui::theme_global().tokens.colors;
    let r = kui::surface_radius();
    let still = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(jv.id_str);
    let tree_id = kui_ui::eid_child(base, "json-tree");
    let search_wrap_id = kui_ui::eid_child(base, "search-wrap");
    let prev_m_id = kui_ui::eid_child(base, "prev-match");
    let next_m_id = kui_ui::eid_child(base, "next-match");
    let exp_id = kui_ui::eid_child(base, "expand-all");
    let col_id = kui_ui::eid_child(base, "collapse-all");
    let fcopy_id = kui_ui::eid_child(base, "copy-current");
    jv.last_copied.fired = false;

    // Reset copy receipt once expired; request RAF while visible
    if jv.copied_id >= 0 {
        if now >= jv.copied_until {
            jv.copied_id = -1;
        } else {
            ui.request_animation_frame();
        }
    }

    // Search container click focuses search editor
    let search_b = ui.bounds_of(search_wrap_id);
    let prev_b = ui.bounds_of(prev_m_id);
    let next_b = ui.bounds_of(next_m_id);
    if ui.was_clicked(search_wrap_id) || (search_b.size.width > 1.0 && ui.mouse_down_in(search_b) && !ui.mouse_down_in(prev_b) && !ui.mouse_down_in(next_b)) {
        ui.set_focus(jv.query.id, false);
    }

    // Capture search-focused shortcuts (`Down` -> tree, `Shift+Return` -> prev match) BEFORE editor input
    var search_handled_special = false;
    if ui.is_focused(jv.query.id) {
        if ui.key_pressed_named("Down") {
            ui.set_focus(tree_id, true);
            reveal(jv, ui, false, still);
            search_handled_special = true;
        } else {
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown && ev.shift {
                    let kn = ui.event_key_name(ev);
                    if kn == "Return" || kn == "Enter" {
                        next_match(jv, ui, -1, still);
                        search_handled_special = true;
                        break;
                    }
                }
                ei += 1;
            }
        }
    }

    if !search_handled_special {
        let q_ev = jv.query.handle_input(ui);
        match q_ev {
            Changed => { run_search(jv, ui, still); },
            Submitted => { next_match(jv, ui, 1, still); },
            Cancelled => {
                jv.query.set_text("");
                run_search(jv, ui, still);
            },
            _ => {},
        }
    }

    // Toolbar buttons (Prev/Next re-focus search editor)
    if ui.was_clicked(prev_m_id) && jv.matches.len > 0 {
        next_match(jv, ui, -1, still);
        ui.set_focus(jv.query.id, ui.click_from_keyboard);
    }
    if ui.was_clicked(next_m_id) && jv.matches.len > 0 {
        next_match(jv, ui, 1, still);
        ui.set_focus(jv.query.id, ui.click_from_keyboard);
    }
    if ui.was_clicked(exp_id) {
        expand_all(jv, ui, true, still);
    }
    if ui.was_clicked(col_id) {
        expand_all(jv, ui, false, still);
    }

    // Footer copy path
    if ui.was_clicked(fcopy_id) && !jv.selected.is_more {
        copy_node(jv, ui, jv.selected.node_id, true);
    }

    // Inline row clicks & copy actions on live visible rows
    var vi_c: i64 = 0;
    while vi_c < jv.visible.len {
        let vr = jv.visible[vi_c];
        let rid = if vr.is_more {
            kui_ui::eid_index(kui_ui::eid_child(base, "more"), vr.node_id)
        } else {
            kui_ui::eid_index(kui_ui::eid_child(base, "node"), vr.node_id)
        };
        let cv_id = kui_ui::eid_index(kui_ui::eid_child(base, "copy-val"), vr.node_id);
        let cp_id = kui_ui::eid_index(kui_ui::eid_child(base, "copy-path"), vr.node_id);
        if !vr.is_more && ui.was_clicked(cv_id) {
            copy_node(jv, ui, vr.node_id, false);
            break;
        } else if !vr.is_more && ui.was_clicked(cp_id) {
            copy_node(jv, ui, vr.node_id, true);
            break;
        } else if ui.was_clicked(rid) {
            ui.set_focus(tree_id, ui.click_from_keyboard);
            activate_row(jv, ui, vr, still);
            break;
        }
        vi_c += 1;
    }

    // Mouse wheel scroll ANYWHERE inside tree bounds (even when hovering child rows!)
    let tree_b = ui.bounds_of(tree_id);
    let wheel = ui.wheel_delta_y();
    if abs(wheel) > 0.01 && (ui.is_hovered(tree_id) || (tree_b.size.width > 1.0 && tree_b.contains(ui.mouse_pos))) {
        jv.flight_active = false;
        jv.scroll_y = max(0.0, jv.scroll_y - wheel * 32.0);
    }

    // Keyboard navigation when tree is focused (skip on the same frame search handed off `Down`!)
    if !search_handled_special {
        handle_tree_keys(jv, ui, tree_id, still);
    }

    // Advance smooth scroll flight if active
    if jv.flight_active {
        let fy, f_act = jv.flight_slide.value(still);
        jv.scroll_y = fy;
        if f_act { ui.request_animation_frame(); }
        if !f_act || abs(fy - jv.flight_target) < 0.05 {
            jv.scroll_y = jv.flight_target;
            jv.flight_active = false;
        }
    }

    // Sync BranchRows::smooth_height()
    let rows = sync_branch_rows(jv, ui, still, now);

    // Compute full fractional extent and clamp scroll BEFORE virtualizing (never empty on collapse!)
    var extent: f32 = 12.0;
    var ei_ext: i64 = 0;
    while ei_ext < rows.len {
        extent += ROW_H * rows[ei_ext].height;
        ei_ext += 1;
    }
    let max_off = max(0.0, extent - jv.max_height);
    let offset = kui_ui::clampf(jv.scroll_y, 0.0, max_off);
    jv.scroll_y = offset;
    let tree_h = min(extent, jv.max_height);

    // Exact Rust viewport breakpoints
    let fit_w: f32 = max(1.0, min(522.0, ui.viewport_w - 24.0));
    let narrow = ui.viewport_w <= 420.0;
    let exp_btn_sz: f32 = if ui.viewport_w < 360.0 { 28.0 } else { 34.0 };

    // Track hovered node for hover-reveal copy buttons
    jv.hovered_node = -1;
    var hi: i64 = 0;
    while hi < rows.len {
        if rows[hi].live && !rows[hi].row.is_more {
            let nid = rows[hi].row.node_id;
            let rid = kui_ui::eid_index(kui_ui::eid_child(base, "node"), nid);
            let rb = ui.bounds_of(rid);
            if ui.is_hovered(rid) || (rb.size.width > 1.0 && rb.contains(ui.mouse_pos)) {
                jv.hovered_node = nid;
                break;
            }
        }
        hi += 1;
    }

    // === Toolbar ===
    let ph_txt = kui::tr(ui, "Search keys and values", "搜索键和值");
    let search_line = kui::input_line(
        ui,
        jv.query,
        ph_txt,
        13.0,
        32.0,
        p.ink,
        p.faint,
        p.focus.opacity(0.22),
    ).aria_label(kui::tr(ui, "Search JSON", "搜索 JSON"));

    var search_box = kui_ui::div(ui)
        .id_u64(search_wrap_id)
        .flex_1()
        .min_w_0()
        .h(34.0)
        .gap(4.0)
        .pl(10.0)
        .pr(4.0)
        .rounded(r)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .cursor_text()
        .child(kui::glyph_icon(ui, kui::Glyph.Search, 15.0, p.faint))
        .child(kui_ui::div(ui).flex_1().min_w_0().h_full().flex_row().items_center().child(search_line));

    if jv.needle.len > 0 {
        let total = jv.matches.len;
        let cnt_txt = if total == 0 { str("0/0") } else { str(jv.match_index + 1, "/", total) };
        let no_m = total == 0;
        search_box = search_box
            .child(kui_ui::text_el(ui, cnt_txt[..]).text_size(12.0).text_color(p.secondary).flex_none().whitespace_nowrap())
            .child(
                kui_ui::div(ui)
                    .id_u64(prev_m_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Previous match", "上一个匹配"))
                    .tab_index(if no_m { -1 } else { 0 })
                    .size(26.0)
                    .flex_none()
                    .rounded(r)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .opacity(if no_m { 0.4 } else { 1.0 })
                    .cursor_pointer()
                    .hover_bg(p.hover)
                    .active_bg(p.line)
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Up, 14.0, p.secondary))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(next_m_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Next match", "下一个匹配"))
                    .tab_index(if no_m { -1 } else { 0 })
                    .size(26.0)
                    .flex_none()
                    .rounded(r)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .opacity(if no_m { 0.4 } else { 1.0 })
                    .cursor_pointer()
                    .hover_bg(p.hover)
                    .active_bg(p.line)
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Down, 14.0, p.secondary))
            );
    }

    let toolbar = kui_ui::div(ui)
        .w_full()
        .p(6.0)
        .gap(2.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(search_box)
        .child(kui_ui::div(ui).ml(4.0).mr(4.0).w(1.0).h(18.0).flex_none().bg(p.line))
        .child(
            kui_ui::div(ui)
                .id_u64(exp_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Expand all", "全部展开"))
                .tab_index(0)
                .size(exp_btn_sz)
                .flex_none()
                .rounded(r)
                .flex_col()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .hover_bg(p.hover)
                .active_bg(p.line)
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Up, 11.0, p.secondary))
                .child(kui::glyph_icon(ui, kui::Glyph.Down, 11.0, p.secondary))
        )
        .child(
            kui_ui::div(ui)
                .id_u64(col_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Collapse all", "全部收起"))
                .tab_index(0)
                .size(exp_btn_sz)
                .flex_none()
                .rounded(r)
                .flex_col()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .hover_bg(p.hover)
                .active_bg(p.line)
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Down, 11.0, p.secondary))
                .child(kui::glyph_icon(ui, kui::Glyph.Up, 11.0, p.secondary))
        );

    // === Tree body with floating selection marker & virtualized pixel window ===
    var list_inner = kui_ui::div(ui)
        .relative()
        .top(-offset)
        .w_full()
        .p(6.0)
        .flex_col();

    // Floating selection marker pill (`p.stage`, 0.24s Slide)
    var sel_y: f32 = 0.0;
    var found_sel = false;
    var my_i: i64 = 0;
    while my_i < rows.len {
        if rows[my_i].live && row_eq(rows[my_i].row, jv.selected) {
            found_sel = true;
            break;
        }
        sel_y += ROW_H * rows[my_i].height;
        my_i += 1;
    }
    if found_sel {
        if !jv.has_marker || still {
            jv.marker.reset(sel_y);
            jv.has_marker = true;
        } else {
            jv.marker.duration(sel_y, 0.24, still);
        }
        let mk_val, mk_act = jv.marker.value(still);
        if mk_act { ui.request_animation_frame(); }
        list_inner = list_inner.child(
            kui_ui::div(ui)
                .absolute()
                .left(6.0)
                .right(6.0)
                .top(7.0 + mk_val)
                .h(ROW_H - 2.0)
                .rounded(r)
                .bg(p.stage)
        );
    }

    let win_first = offset - 3.0 * ROW_H;
    let win_end = offset + jv.max_height + 3.0 * ROW_H;
    var top_acc: f32 = 0.0;
    var before: f32 = 0.0;
    var after: f32 = 0.0;
    let indent_step: f32 = if narrow { 12.0 } else { 16.0 };
    let key_max_w: f32 = max(40.0, fit_w * (if narrow { 0.40 } else { 0.45 }));
    let active_match_id: i64 = if jv.matches.len > 0 && jv.match_index < jv.matches.len {
        jv.matches[jv.match_index]
    } else {
        -1
    };

    var r_idx: i64 = 0;
    while r_idx < rows.len {
        let rr = rows[r_idx];
        let rh = ROW_H * rr.height;
        if top_acc + rh < win_first {
            before += rh;
        } else if top_acc > win_end {
            after += rh;
        } else {
            if before > 0.0 {
                list_inner = list_inner.child(kui_ui::div(ui).h(before).flex_none());
                before = 0.0;
            }
            let vr = rr.row;
            let nid = vr.node_id;
            let nd = jv.nodes[nid];
            let is_sel = row_eq(vr, jv.selected);
            let is_hov = !vr.is_more && jv.hovered_node == nid;
            let depth = min(18, nd.depth + (if vr.is_more { 1 } else { 0 }));
            let pl_px: f32 = 4.0 + indent_step * depth;
            let rid = if vr.is_more {
                kui_ui::eid_index(kui_ui::eid_child(base, "more"), nid)
            } else {
                kui_ui::eid_index(kui_ui::eid_child(base, "node"), nid)
            };
            let aria_lbl = if vr.is_more {
                str(kui::tr(ui, "Show more", "显示更多"))
            } else {
                str(pool_get(jv, nd.path), ": ", pool_get(jv, nd.value))
            };

            var line = kui_ui::div(ui)
                .role(kgpui::Role.TreeItem)
                .aria_label(aria_lbl[..])
                .selected(is_sel)
                .aria_active_descendant(is_sel)
                .tab_index(-1)
                .relative()
                .w_full()
                .h(ROW_H - 2.0)
                .flex_none()
                .pl(pl_px)
                .pr(6.0)
                .gap(6.0)
                .rounded(r)
                .flex_row()
                .items_center()
                .cursor_pointer();
            if rr.live {
                line = line.id_u64(rid);
            }
            if !is_sel {
                line = line.hover_bg(p.hover.opacity(0.65));
            }

            if vr.is_more {
                let hidden = max(0, nd.child_count - node_limit(jv, nid));
                let batch = min(PAGE_SIZE, hidden);
                let cap = if ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese {
                    str("再显示 ", batch, " 项")
                } else {
                    str("Show ", batch, " more")
                };
                let hid_txt = str(hidden, " ", kui::tr(ui, "hidden", "项未显示"));
                line = line
                    .child(kui_ui::div(ui).w(14.0).flex_none())
                    .child(kui_ui::text_el(ui, cap[..]).text_size(13.0).text_color(p.ink).whitespace_nowrap())
                    .child(kui_ui::text_el(ui, hid_txt[..]).text_size(12.0).text_color(p.faint).whitespace_nowrap());
            } else {
                let branch = kind_is_branch(nd.kind);
                let opened = is_open(jv, nid);
                if branch {
                    line = line.expanded(opened);
                    let target_c: f32 = if opened { 1.0 } else { 0.0 };
                    jv.chevrons[nid].duration(target_c, 0.22, still);
                    let cv, c_act = jv.chevrons[nid].value(still);
                    if c_act { ui.request_animation_frame(); }
                    let ang: f32 = (cv - 1.0) * 1.5707963;
                    line = line.child(
                        kui_ui::div(ui)
                            .size(14.0)
                            .flex_none()
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(kui::glyph_chevron_rotated(ui, 14.0, if is_sel { p.ink } else { p.faint }, ang))
                    );
                } else {
                    line = line.child(kui_ui::div(ui).size(14.0).flex_none());
                }

                let has_mark = jv.needle.len > 0;
                let mark_bg = t.warning.opacity(if active_match_id == nid { 0.48 } else { 0.22 });
                let p_is_arr = nd.parent >= 0 && jv.nodes[nd.parent].kind == Kind.Array;
                let key_col = if p_is_arr { p.faint } else { p.ink };

                var contents = kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .flex_row()
                    .items_center()
                    .gap(5.0)
                    .child(
                        kui_ui::div(ui)
                            .max_w(key_max_w)
                            .flex_shrink_0()
                            .overflow_hidden()
                            .child(render_code_highlighted(
                                ui,
                                pool_get(jv, nd.key),
                                jv.needle[..],
                                key_col,
                                has_mark && !p_is_arr,
                                mark_bg,
                                13.0,
                            ))
                    );

                if nd.parent >= 0 || !branch {
                    contents = contents.child(
                        kui_ui::text_el(ui, ":")
                            .ml(-4.0)
                            .flex_none()
                            .font_mono()
                            .text_size(13.0)
                            .line_height(19.0)
                            .text_color(p.faint)
                            .whitespace_nowrap()
                    );
                }

                if !branch || !opened {
                    let val_col = match nd.kind {
                        String => p.success,
                        Number => t.accent,
                        Boolean => t.warning,
                        _ => p.faint,
                    };
                    contents = contents.child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .overflow_hidden()
                            .child(render_code_highlighted(
                                ui,
                                pool_get(jv, nd.value),
                                jv.needle[..],
                                val_col,
                                has_mark && !branch,
                                mark_bg,
                                13.0,
                            ))
                    );
                }
                if branch {
                    let clbl = count_label_str(ui, nd);
                    contents = contents.child(
                        kui_ui::text_el(ui, clbl[..])
                            .flex_none()
                            .text_size(12.0)
                            .text_color(p.faint)
                            .whitespace_nowrap()
                    );
                }

                line = line.child(contents);

                if rr.live && (is_sel || is_hov) {
                    let cv_id = kui_ui::eid_index(kui_ui::eid_child(base, "copy-val"), nid);
                    let cp_id = kui_ui::eid_index(kui_ui::eid_child(base, "copy-path"), nid);
                    line = line.child(
                        kui_ui::div(ui)
                            .flex_none()
                            .flex_row()
                            .items_center()
                            .child(render_copy_btn(jv, ui, cv_id, nid, false, false, now, p, r))
                            .child(render_copy_btn(jv, ui, cp_id, nid, true, false, now, p, r))
                    );
                }
            }

            list_inner = list_inner.child(
                kui_ui::div(ui)
                    .h(rh)
                    .w_full()
                    .flex_none()
                    .overflow_hidden()
                    .pt(1.0)
                    .opacity(rr.opacity)
                    .child(line)
            );
        }
        top_acc += rh;
        r_idx += 1;
    }

    if before + after > 0.0 {
        list_inner = list_inner.child(kui_ui::div(ui).h(before + after).flex_none());
    }

    let list = kui_ui::div(ui)
        .id_u64(tree_id)
        .role(kgpui::Role.Tree)
        .aria_label(kui::tr(ui, "JSON tree", "JSON 树"))
        .tab_index(0)
        .relative()
        .w_full()
        .h(tree_h)
        .max_h(jv.max_height)
        .overflow_hidden()
        .flex_col()
        .focus_ring(p.focus)
        .child(list_inner);

    // === Footer ===
    let sel_id = jv.selected.node_id;
    let sel_nd = jv.nodes[sel_id];
    let is_page = jv.selected.is_more;
    var detail_buf: u8[..64] = [];
    if is_page {
        detail_buf.append(kui::tr(ui, "page", "分页"));
    } else if kind_is_branch(sel_nd.kind) {
        detail_buf.append(kind_name(sel_nd.kind));
        detail_buf.append(", ");
        let cl = count_label_str(ui, sel_nd);
        detail_buf.append(cl[..]);
    } else {
        detail_buf.append(kind_name(sel_nd.kind));
    }

    var footer = kui_ui::div(ui)
        .w_full()
        .gap(10.0)
        .pl(14.0)
        .pr(6.0)
        .py_pad(6.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(
                    kui_ui::text_el(ui, pool_get(jv, sel_nd.path))
                        .font_mono()
                        .text_size(12.0)
                        .line_height(19.0)
                        .text_color(p.secondary)
                        .truncate()
                )
        );
    if !narrow {
        footer = footer.child(
            kui_ui::text_el(ui, detail_buf[..])
                .flex_none()
                .text_size(12.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        );
    }
    if !is_page {
        footer = footer.child(render_copy_btn(jv, ui, fcopy_id, sel_id, true, true, now, p, r));
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w(fit_w)
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(toolbar)
        .child(list)
        .child(footer)
}

var g_jv: JsonViewer = JsonViewer {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    if ui.begin_demo("demo:json-viewer") {
        init_demo_order(g_jv, "demo-json-viewer");
    }
    let fit_w: f32 = max(1.0, min(522.0, ui.viewport_w - 24.0));
    let card = render(g_jv, ui);

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .w(fit_w)
                .px_pad(4.0)
                .gap(8.0)
                .flex_row()
                .items_center()
                .child(kui_ui::text_el(ui, "GET").text_size(12.0).font_semibold().text_color(p.ink).whitespace_nowrap())
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(
                            kui_ui::text_el(ui, "/v1/orders/ord_8Kd2Q7")
                                .text_size(12.0)
                                .font_mono()
                                .text_color(p.secondary)
                                .truncate()
                        )
                )
                .child(kui_ui::div(ui).size(5.0).rounded_full().bg(p.success).flex_none())
                .child(kui_ui::text_el(ui, "200").text_size(12.0).text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, "84 ms").text_size(12.0).text_color(p.faint).whitespace_nowrap())
        )
        .child(card)
        .child(
            kui_ui::div(ui)
                .w(fit_w)
                .px_pad(4.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Try searching for refund, then use the arrow keys",
                            "试试搜索 refund，然后用方向键浏览",
                        ),
                    )
                        .text_size(12.0)
                        .text_color(p.secondary)
                )
        )
}
