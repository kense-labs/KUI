// RichTextEditor — Edit styled blocks directly; editable surface, Markdown and escaped HTML share one document.
// Source-to-source pure-K translation of KUI registry/src/components/rich_text_editor.rs and apps/story/src/family_story/forms.rs.

namespace kui_rich_text_editor;

import std;
import math;
import kgpui;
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
import primitives.family;
import primitives.form_chrome;
import primitives.clipboard;
import primitives.editor;
import primitives.glyph;

enum Mark {
    Bold,
    Italic,
    Code,
    Strike,
}

enum Kind {
    Paragraph,
    H1,
    H2,
    H3,
    List,
    Order,
    Quote,
    Code,
}

struct Inline {
    flags: u8 = 0,
    link: u8[..96] = [],
}

struct LinkUrl {
    url: u8[..96] = [],
}

struct Block {
    kind: Kind = Kind.Paragraph,
    depth: i64 = 0,
    text: u8[..512] = [],
    char_flags: u8[..512] = [],
    char_link: i16[..512] = [], // 0 = no link, 1..=16 -> links[id - 1]
    links: LinkUrl[..16] = [],
}

struct RichDocument {
    markdown: u8[..4096] = [],
    html: u8[..8192] = [],
    text: u8[..4096] = [],
    word_count: i64 = 0,
    empty: bool = true,
}

struct Snapshot {
    markdown: u8[..1024] = [],
    active: i64 = 0,
    sel_start: i64 = 0,
    sel_end: i64 = 0,
}

struct RichTextEditor {
    id_str: const u8[:],
    label: const u8[:] = "",
    blocks: Block[..32] = [],
    active: i64 = 0,
    sel_start: i64 = 0,
    sel_end: i64 = 0,
    typing_has: bool = false,
    typing: Inline = Inline {},
    html_mode: bool = false,
    slash_open: bool = false,
    slash_active: i64 = 0,
    last_slash_kinds: Kind[..8] = [],
    link_open: bool = false,
    link_ed: kui::Editor = kui::Editor { id: 0, .. },
    line_ed: kui::Editor = kui::Editor { id: 0, .. },
    toolbar: kui::FormReveal = kui::FormReveal {},
    switch_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    slash_reveal: kui::FormReveal = kui::FormReveal {},
    history: Snapshot[..64] = [],
    redo_stack: Snapshot[..64] = [],
    notice: const u8[:] = "",
    doc: RichDocument = RichDocument {},
    seeded_zh: bool = false,
}

fn mark_flag(m: Mark) -> u8 {
    match m {
        Bold => 1,
        Italic => 2,
        Code => 4,
        Strike => 8,
    }
}

fn kind_prefix(k: Kind) -> const u8[:] {
    match k {
        H1 => "# ",
        H2 => "## ",
        H3 => "### ",
        List => "- ",
        Order => "1. ",
        Quote => "> ",
        _ => "",
    }
}

fn kind_tag(k: Kind) -> const u8[:] {
    match k {
        H1 => "h1",
        H2 => "h2",
        H3 => "h3",
        List => "li",
        Order => "li",
        Quote => "blockquote",
        Code => "pre",
        Paragraph => "p",
    }
}

fn kind_size(k: Kind) -> f32 {
    match k {
        H1 => 22.0,
        H2 => 18.0,
        H3 => 16.0,
        _ => 14.0,
    }
}

fn kind_is_list(k: Kind) -> bool {
    k == Kind.List || k == Kind.Order
}

fn kind_is_heading(k: Kind) -> bool {
    k == Kind.H1 || k == Kind.H2 || k == Kind.H3
}

fn kind_at(i: i64) -> Kind {
    match i {
        0 => Kind.Paragraph,
        1 => Kind.H1,
        2 => Kind.H2,
        3 => Kind.H3,
        4 => Kind.List,
        5 => Kind.Order,
        6 => Kind.Quote,
        _ => Kind.Code,
    }
}

fn kind_name_en(k: Kind) -> const u8[:] {
    match k {
        Paragraph => "Paragraph",
        H1 => "Heading 1",
        H2 => "Heading 2",
        H3 => "Heading 3",
        List => "Bullet list",
        Order => "Numbered list",
        Quote => "Quote",
        Code => "Code block",
    }
}

fn kind_name_zh(k: Kind) -> const u8[:] {
    match k {
        Paragraph => "正文",
        H1 => "一级标题",
        H2 => "二级标题",
        H3 => "三级标题",
        List => "无序列表",
        Order => "有序列表",
        Quote => "引用",
        Code => "代码块",
    }
}

fn kind_label(ui: const kui_ui::Ui&, k: Kind) -> const u8[:] {
    kui::tr(ui, kind_name_en(k), kind_name_zh(k))
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let lim = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < lim {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if lower_ascii(hay[i + j]) != lower_ascii(needle[j]) { ok = false; break; }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn find_substr(hay: const u8[:], needle: const u8[:]) -> i64 {
    if needle.len == 0 { return 0; }
    if needle.len > hay.len { return -1; }
    let lim = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < lim {
        if hay[i..(i + needle.len)] == needle { return i; }
        i += 1;
    }
    -1
}

fn safe_url(raw: const u8[:]) -> u8[..96], bool {
    var lo: i64 = 0;
    var hi = raw.len;
    while lo < hi && (raw[lo] == ' ' || raw[lo] == '\t' || raw[lo] == '\n' || raw[lo] == '\r') { lo += 1; }
    while hi > lo && (raw[hi - 1] == ' ' || raw[hi - 1] == '\t' || raw[hi - 1] == '\n' || raw[hi - 1] == '\r') { hi -= 1; }
    var out: u8[..96] = [];
    if hi <= lo { return out, false; }
    let u = raw[lo..hi];
    var has_dot = false;
    var has_colon = false;
    var i: i64 = 0;
    while i < u.len {
        let b = u[i];
        if b < 32 || b == 127 || b == ' ' || b == '\\' { return out, false; }
        if b == '.' { has_dot = true; }
        if b == ':' { has_colon = true; }
        i += 1;
    }
    if starts_with(u, "//") { return out, false; }
    if starts_with(u, "https://") || starts_with(u, "http://") || starts_with(u, "mailto:")
        || starts_with(u, "#") || starts_with(u, "/") || starts_with(u, "./") || starts_with(u, "../")
    {
        let n = min(96, u.len);
        out.append(u[0..n]);
        return out, true;
    }
    if !has_colon && has_dot {
        out.append("https://");
        let n = min(96 - out.len, u.len);
        out.append(u[0..n]);
        return out, true;
    }
    return out, false;
}

fn block_intern_link(b: Block&, url: const u8[:]) -> i16 {
    if url.len == 0 { return 0; }
    var i: i64 = 0;
    while i < b.links.len {
        if b.links[i].url == url { return (i + 1) as i16; }
        i += 1;
    }
    if b.links.len >= 16 { return 0; }
    var lu = LinkUrl {};
    let n = min(96, url.len);
    if n > 0 { lu.url.append(url[0..n]); }
    b.links.push(lu);
    b.links.len as i16
}

fn block_link_url(b: const Block&, lid: i16) -> const u8[:] {
    if lid <= 0 { return ""; }
    let idx = (lid as i64) - 1;
    if idx < 0 || idx >= b.links.len { return ""; }
    b.links[idx].url
}

fn block_append_styled(b: Block&, s: const u8[:], flags: u8, url: const u8[:]) {
    let lid = block_intern_link(b, url);
    var off: i64 = 0;
    while off < s.len && b.char_flags.len < 512 {
        let _, nxt = kui_ui::utf8_next(s, off);
        let step = max(off + 1, nxt);
        if b.text.len + (step - off) > 512 { break; }
        b.text.append(s[off..step]);
        b.char_flags.push(flags);
        b.char_link.push(lid);
        off = step;
    }
}

recursive fn parse_inline(raw: const u8[:], flags: u8, url: const u8[:], out: Block&) {
    var pos: i64 = 0;
    while pos < raw.len {
        let rem = raw[pos..raw.len];
        if rem[0] == '[' {
            let tail_i = find_substr(rem[1..rem.len], "](");
            if tail_i >= 0 {
                let name = rem[1..(1 + tail_i)];
                let after = rem[(1 + tail_i + 2)..rem.len];
                let close_i = find_substr(after, ")");
                if close_i >= 0 {
                    let u_raw = after[0..close_i];
                    let valid_u, ok = safe_url(u_raw);
                    if ok {
                        parse_inline(name, flags, valid_u, out);
                        pos += 1 + tail_i + 2 + close_i + 1;
                        continue;
                    }
                }
            }
        }
        var matched = false;
        let delims: const u8[:][4] = ["**", "~~", "_", "`"];
        let dmarks: Mark[4] = [Mark.Bold, Mark.Strike, Mark.Italic, Mark.Code];
        var di: i64 = 0;
        while di < 4 {
            let m = delims[di];
            if rem.len > m.len && rem[0..m.len] == m {
                let rest = rem[m.len..rem.len];
                let end_i = find_substr(rest, m);
                if end_i > 0 {
                    let content = rest[0..end_i];
                    let next_flags: u8 = flags | mark_flag(dmarks[di]);
                    if dmarks[di] == Mark.Code {
                        block_append_styled(out, content, next_flags, url);
                    } else {
                        parse_inline(content, next_flags, url, out);
                    }
                    pos += m.len + end_i + m.len;
                    matched = true;
                    break;
                }
            }
            di += 1;
        }
        if matched { continue; }
        let _, nxt = kui_ui::utf8_next(raw, pos);
        let step = max(pos + 1, nxt);
        block_append_styled(out, raw[pos..step], flags, url);
        pos = step;
    }
}

fn parse_doc(md: const u8[:]) -> Block[..32] {
    var blocks: Block[..32] = [];
    var in_code = false;
    var code_buf: u8[..512] = [];
    var start: i64 = 0;
    var pos: i64 = 0;
    while pos <= md.len {
        let at_end = pos == md.len;
        let is_nl = !at_end && md[pos] == '\n';
        if at_end || is_nl {
            var line_end = pos;
            if line_end > start && md[line_end - 1] == '\r' { line_end -= 1; }
            let line = md[start..line_end];
            var lead: i64 = 0;
            while lead < line.len && (line[lead] == ' ' || line[lead] == '\t') { lead += 1; }
            let trimmed_start = line[lead..line.len];

            if starts_with(trimmed_start, "```") {
                if in_code {
                    var b = Block { kind: Kind.Code, .. };
                    var ce = code_buf.len;
                    while ce > 0 && code_buf[ce - 1] == '\n' { ce -= 1; }
                    block_append_styled(b, code_buf[0..ce], 0, "");
                    if blocks.len < 32 {
                        let bi = blocks.len;
                        blocks.resize(bi + 1, Block {});
                        blocks[bi] = b;
                    }
                    code_buf.resize(0);
                    in_code = false;
                } else {
                    code_buf.resize(0);
                    in_code = true;
                }
            } else if in_code {
                let room = min(512 - code_buf.len, line.len);
                if room > 0 { code_buf.append(line[0..room]); }
                if code_buf.len < 512 { code_buf.push('\n'); }
            } else {
                var all_ws = true;
                var wi: i64 = 0;
                while wi < line.len {
                    let ch = line[wi];
                    if ch != ' ' && ch != '\t' && ch != '\r' { all_ws = false; break; }
                    wi += 1;
                }
                if !all_ws {
                    var b = Block {};
                    var body = line;
                    let check_kinds: Kind[6] = [Kind.H3, Kind.H2, Kind.H1, Kind.List, Kind.Order, Kind.Quote];
                    var ki: i64 = 0;
                    while ki < 6 {
                        let k = check_kinds[ki];
                        let pref = kind_prefix(k);
                        if starts_with(trimmed_start, pref) {
                            b.kind = k;
                            b.depth = min(4, lead / 2);
                            body = trimmed_start[pref.len..trimmed_start.len];
                            break;
                        }
                        ki += 1;
                    }
                    parse_inline(body, 0, "", b);
                    if blocks.len < 32 {
                        let bi = blocks.len;
                        blocks.resize(bi + 1, Block {});
                        blocks[bi] = b;
                    }
                }
            }
            start = pos + 1;
        }
        pos += 1;
    }
    if in_code {
        var b = Block { kind: Kind.Code, .. };
        var ce = code_buf.len;
        while ce > 0 && code_buf[ce - 1] == '\n' { ce -= 1; }
        block_append_styled(b, code_buf[0..ce], 0, "");
        if blocks.len < 32 {
            let bi = blocks.len;
            blocks.resize(bi + 1, Block {});
            blocks[bi] = b;
        }
    }
    if blocks.len == 0 {
        blocks.resize(1, Block {});
    }
    blocks
}

fn char_index_for_byte(text: const u8[:], byte_pos: i64) -> i64 {
    let lim = clamp(byte_pos, 0, text.len);
    var count: i64 = 0;
    var off: i64 = 0;
    while off < lim {
        let _, nxt = kui_ui::utf8_next(text, off);
        count += 1;
        off = max(off + 1, nxt);
    }
    count
}

fn byte_for_char_index(text: const u8[:], target_char: i64) -> i64 {
    var count: i64 = 0;
    var off: i64 = 0;
    while off < text.len && count < target_char {
        let _, nxt = kui_ui::utf8_next(text, off);
        count += 1;
        off = max(off + 1, nxt);
    }
    off
}

fn block_splice(b: Block&, new_text: const u8[:], typing_has: bool, typing: Inline) {
    // Collect UTF-8 scalar spans for old and new text.
    var old_s: i64[..512] = [];
    var old_e: i64[..512] = [];
    var oi: i64 = 0;
    while oi < b.text.len && old_s.len < 512 {
        let _, nxt = kui_ui::utf8_next(b.text, oi);
        let step = max(oi + 1, nxt);
        old_s.push(oi);
        old_e.push(step);
        oi = step;
    }
    var new_s: i64[..512] = [];
    var new_e: i64[..512] = [];
    var ni: i64 = 0;
    while ni < new_text.len && new_s.len < 512 {
        let _, nxt = kui_ui::utf8_next(new_text, ni);
        let step = max(ni + 1, nxt);
        new_s.push(ni);
        new_e.push(step);
        ni = step;
    }

    var pre: i64 = 0;
    while pre < old_s.len && pre < new_s.len {
        if b.text[old_s[pre]..old_e[pre]] != new_text[new_s[pre]..new_e[pre]] { break; }
        pre += 1;
    }
    var post: i64 = 0;
    while post < (old_s.len - pre) && post < (new_s.len - pre) {
        let oidx = old_s.len - 1 - post;
        let nidx = new_s.len - 1 - post;
        if b.text[old_s[oidx]..old_e[oidx]] != new_text[new_s[nidx]..new_e[nidx]] { break; }
        post += 1;
    }

    var ins_flags: u8 = 0;
    var ins_link: i16 = 0;
    if typing_has {
        ins_flags = typing.flags;
        ins_link = block_intern_link(b, typing.link);
    } else if pre > 0 && (pre - 1) < b.char_flags.len {
        ins_flags = b.char_flags[pre - 1];
        ins_link = b.char_link[pre - 1];
    }

    var next_flags: u8[..512] = [];
    var next_link: i16[..512] = [];
    var ci: i64 = 0;
    while ci < pre && ci < b.char_flags.len {
        next_flags.push(b.char_flags[ci]);
        next_link.push(b.char_link[ci]);
        ci += 1;
    }
    let mid_n = max(0, new_s.len - pre - post);
    var mi: i64 = 0;
    while mi < mid_n && next_flags.len < 512 {
        next_flags.push(ins_flags);
        next_link.push(ins_link);
        mi += 1;
    }
    let old_tail_start = old_s.len - post;
    var ti: i64 = 0;
    while ti < post && next_flags.len < 512 {
        let oidx = old_tail_start + ti;
        if oidx >= 0 && oidx < b.char_flags.len {
            next_flags.push(b.char_flags[oidx]);
            next_link.push(b.char_link[oidx]);
        } else {
            next_flags.push(0);
            next_link.push(0);
        }
        ti += 1;
    }

    b.text.resize(0);
    var n_copy = min(512, new_text.len);
    while n_copy > 0 && n_copy < new_text.len && (new_text[n_copy] & 0xc0) == 0x80 { n_copy -= 1; }
    if n_copy > 0 { b.text.append(new_text[0..n_copy]); }
    b.char_flags = next_flags;
    b.char_link = next_link;
}

fn append_cap4096(dst: u8[..4096]&, s: const u8[:]) {
    let n = min(s.len, 4096 - dst.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn push_cap4096(dst: u8[..4096]&, b: u8) {
    if dst.len < 4096 { dst.push(b); }
}

fn append_cap8192(dst: u8[..8192]&, s: const u8[:]) {
    let n = min(s.len, 8192 - dst.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn push_cap8192(dst: u8[..8192]&, b: u8) {
    if dst.len < 8192 { dst.push(b); }
}

fn append_html_escaped(dst: u8[..8192]&, s: const u8[:], br_newlines: bool) {
    var i: i64 = 0;
    while i < s.len {
        let b = s[i];
        if b == '&' { append_cap8192(dst, "&amp;"); }
        else if b == '<' { append_cap8192(dst, "&lt;"); }
        else if b == '>' { append_cap8192(dst, "&gt;"); }
        else if b == '"' { append_cap8192(dst, "&quot;"); }
        else if br_newlines && b == '\n' { append_cap8192(dst, "<br>"); }
        else { push_cap8192(dst, b); }
        i += 1;
    }
}

fn block_serialize_body(b: const Block&, md_out: u8[..4096]&, html_out: u8[..8192]&) {
    var cs: i64[..512] = [];
    var ce: i64[..512] = [];
    var off: i64 = 0;
    while off < b.text.len && cs.len < 512 {
        let _, nxt = kui_ui::utf8_next(b.text, off);
        let step = max(off + 1, nxt);
        cs.push(off);
        ce.push(step);
        off = step;
    }
    var i: i64 = 0;
    while i < cs.len {
        let fl: u8 = if i < b.char_flags.len { b.char_flags[i] } else { 0 };
        let lk: i16 = if i < b.char_link.len { b.char_link[i] } else { 0 };
        var j = i + 1;
        while j < cs.len {
            let fl2: u8 = if j < b.char_flags.len { b.char_flags[j] } else { 0 };
            let lk2: i16 = if j < b.char_link.len { b.char_link[j] } else { 0 };
            if fl2 != fl || lk2 != lk { break; }
            j += 1;
        }
        let seg = b.text[cs[i]..ce[j - 1]];
        let url = block_link_url(b, lk);

        // Exact Rust nesting order (inside -> outside): Code(4), Italic(2), Bold(1), Strike(8), Link
        // So outer opening order is: Link, Strike(8), Bold(1), Italic(2), Code(4)
        if url.len > 0 { push_cap4096(md_out, '['); }
        if (fl & 8) != 0 { append_cap4096(md_out, "~~"); }
        if (fl & 1) != 0 { append_cap4096(md_out, "**"); }
        if (fl & 2) != 0 { push_cap4096(md_out, '_'); }
        if (fl & 4) != 0 { push_cap4096(md_out, '`'); }
        append_cap4096(md_out, seg);
        if (fl & 4) != 0 { push_cap4096(md_out, '`'); }
        if (fl & 2) != 0 { push_cap4096(md_out, '_'); }
        if (fl & 1) != 0 { append_cap4096(md_out, "**"); }
        if (fl & 8) != 0 { append_cap4096(md_out, "~~"); }
        if url.len > 0 {
            append_cap4096(md_out, "](");
            append_cap4096(md_out, url);
            push_cap4096(md_out, ')');
        }

        if url.len > 0 {
            append_cap8192(html_out, "<a href=\"");
            append_html_escaped(html_out, url, false);
            append_cap8192(html_out, "\">");
        }
        if (fl & 8) != 0 { append_cap8192(html_out, "<s>"); }
        if (fl & 1) != 0 { append_cap8192(html_out, "<strong>"); }
        if (fl & 2) != 0 { append_cap8192(html_out, "<em>"); }
        if (fl & 4) != 0 { append_cap8192(html_out, "<code>"); }
        append_html_escaped(html_out, seg, true);
        if (fl & 4) != 0 { append_cap8192(html_out, "</code>"); }
        if (fl & 2) != 0 { append_cap8192(html_out, "</em>"); }
        if (fl & 1) != 0 { append_cap8192(html_out, "</strong>"); }
        if (fl & 8) != 0 { append_cap8192(html_out, "</s>"); }
        if url.len > 0 { append_cap8192(html_out, "</a>"); }

        i = j;
    }
}

fn document_from_blocks(blocks: const Block[:]) -> RichDocument {
    var doc = RichDocument {};
    var list_open: i64 = 0; // 0 none, 1 ul, 2 ol
    var words: i64 = 0;

    var i: i64 = 0;
    while i < blocks.len {
        let b = blocks[i];
        var in_word = false;
        var ci: i64 = 0;
        while ci < b.text.len {
            let ch = b.text[ci];
            let sp = ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r';
            if sp { in_word = false; }
            else if !in_word { in_word = true; words += 1; }
            ci += 1;
        }

        let next_list: i64 = if b.kind == Kind.List { 1 } else if b.kind == Kind.Order { 2 } else { 0 };
        if next_list != list_open {
            if list_open == 1 { append_cap8192(doc.html, "</ul>"); }
            else if list_open == 2 { append_cap8192(doc.html, "</ol>"); }
            if next_list == 1 { append_cap8192(doc.html, "<ul>"); }
            else if next_list == 2 { append_cap8192(doc.html, "<ol>"); }
            list_open = next_list;
        }

        if i > 0 {
            if kind_is_list(b.kind) && blocks[i - 1].kind == b.kind {
                push_cap4096(doc.markdown, '\n');
            } else {
                append_cap4096(doc.markdown, "\n\n");
            }
            push_cap4096(doc.text, '\n');
        }
        append_cap4096(doc.text, b.text);

        if b.kind == Kind.Code {
            append_cap4096(doc.markdown, "```\n");
            append_cap4096(doc.markdown, b.text);
            append_cap4096(doc.markdown, "\n```");
            append_cap8192(doc.html, "<pre><code>");
            append_html_escaped(doc.html, b.text, false);
            append_cap8192(doc.html, "</code></pre>");
        } else {
            if kind_is_list(b.kind) {
                var di: i64 = 0;
                while di < b.depth {
                    append_cap4096(doc.markdown, "  ");
                    di += 1;
                }
            }
            append_cap4096(doc.markdown, kind_prefix(b.kind));
            let tag = kind_tag(b.kind);
            push_cap8192(doc.html, '<');
            append_cap8192(doc.html, tag);
            push_cap8192(doc.html, '>');
            block_serialize_body(b, doc.markdown, doc.html);
            append_cap8192(doc.html, "</");
            append_cap8192(doc.html, tag);
            push_cap8192(doc.html, '>');
        }
        i += 1;
    }
    if list_open == 1 { append_cap8192(doc.html, "</ul>"); }
    else if list_open == 2 { append_cap8192(doc.html, "</ol>"); }

    doc.word_count = words;
    doc.empty = words == 0;
    doc
}

fn from_markdown(md: const u8[:]) -> RichDocument {
    let blocks = parse_doc(md);
    document_from_blocks(blocks)
}

fn blocks_equal(a: const Block[:], b: const Block[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i].kind != b[i].kind || a[i].depth != b[i].depth || a[i].text != b[i].text { return false; }
        if a[i].char_flags != b[i].char_flags || a[i].char_link != b[i].char_link { return false; }
        i += 1;
    }
    true
}

fn copy_blocks(src: const Block[:]) -> Block[..32] {
    var out: Block[..32] = [];
    let n = min(src.len, 32);
    out.resize(n, Block {});
    var i: i64 = 0;
    while i < n {
        out[i] = src[i];
        i += 1;
    }
    out
}

fn rebuild_document(ed: RichTextEditor&) {
    ed.doc = document_from_blocks(ed.blocks);
}

fn document(ed: const RichTextEditor&) -> const RichDocument& {
    ed.doc
}

fn make_snapshot(ed: const RichTextEditor&) -> Snapshot {
    let d = document_from_blocks(ed.blocks);
    var md: u8[..1024] = [];
    let n = min(d.markdown.len, 1024);
    if n > 0 { md.append(d.markdown[0..n]); }
    Snapshot {
        markdown: md,
        active: ed.active,
        sel_start: ed.sel_start,
        sel_end: ed.sel_end,
    }
}

fn push_snapshot(ed: RichTextEditor&) {
    let snap = make_snapshot(ed);
    if ed.history.len > 0 && ed.history[ed.history.len - 1].markdown == snap.markdown {
        ed.redo_stack.resize(0);
        return;
    }
    if ed.history.len >= 64 {
        var i: i64 = 0;
        while i < 63 {
            ed.history[i] = ed.history[i + 1];
            i += 1;
        }
        ed.history[63] = snap;
    } else {
        let idx = ed.history.len;
        ed.history.resize(idx + 1, Snapshot {});
        ed.history[idx] = snap;
    }
    ed.redo_stack.resize(0);
}

fn sync_line_editor(ed: RichTextEditor&) {
    if ed.active >= 0 && ed.active < ed.blocks.len {
        ed.line_ed.set_text(ed.blocks[ed.active].text);
        ed.line_ed.cursor = clamp(ed.sel_end, 0, ed.line_ed.value.len);
        ed.line_ed.select_all = ed.sel_start == 0 && ed.sel_end > 0 && ed.sel_end == ed.line_ed.value.len;
    }
}

fn perform_undo(ed: RichTextEditor&, redo: bool) {
    if !redo {
        if ed.history.len == 0 { return; }
        let cur = make_snapshot(ed);
        if ed.redo_stack.len >= 64 {
            var ri: i64 = 0;
            while ri < 63 { ed.redo_stack[ri] = ed.redo_stack[ri + 1]; ri += 1; }
            ed.redo_stack[63] = cur;
        } else {
            let ridx = ed.redo_stack.len;
            ed.redo_stack.resize(ridx + 1, Snapshot {});
            ed.redo_stack[ridx] = cur;
        }
        let snap = ed.history[ed.history.len - 1];
        ed.history.resize(ed.history.len - 1);
        ed.blocks = parse_doc(snap.markdown);
        ed.active = clamp(snap.active, 0, max(0, ed.blocks.len - 1));
        ed.sel_start = clamp(snap.sel_start, 0, ed.blocks[ed.active].text.len);
        ed.sel_end = clamp(snap.sel_end, ed.sel_start, ed.blocks[ed.active].text.len);
    } else {
        if ed.redo_stack.len == 0 { return; }
        let cur = make_snapshot(ed);
        if ed.history.len >= 64 {
            var hi: i64 = 0;
            while hi < 63 { ed.history[hi] = ed.history[hi + 1]; hi += 1; }
            ed.history[63] = cur;
        } else {
            let hidx = ed.history.len;
            ed.history.resize(hidx + 1, Snapshot {});
            ed.history[hidx] = cur;
        }
        let snap = ed.redo_stack[ed.redo_stack.len - 1];
        ed.redo_stack.resize(ed.redo_stack.len - 1);
        ed.blocks = parse_doc(snap.markdown);
        ed.active = clamp(snap.active, 0, max(0, ed.blocks.len - 1));
        ed.sel_start = clamp(snap.sel_start, 0, ed.blocks[ed.active].text.len);
        ed.sel_end = clamp(snap.sel_end, ed.sel_start, ed.blocks[ed.active].text.len);
    }
    ed.typing_has = false;
    ed.slash_open = false;
    ed.link_open = false;
    ed.sync_line_editor();
    ed.rebuild_document();
}

fn slash_term(ed: const RichTextEditor&) -> u8[..64], bool {
    var out: u8[..64] = [];
    if ed.active < 0 || ed.active >= ed.blocks.len { return out, false; }
    if ed.sel_start != ed.sel_end { return out, false; }
    let txt = ed.blocks[ed.active].text;
    let end_b = clamp(ed.sel_end, 0, txt.len);
    let before = txt[0..end_b];
    var slash_pos: i64 = -1;
    var i = before.len - 1;
    while i >= 0 {
        if before[i] == '/' { slash_pos = i; break; }
        if before[i] == ' ' || before[i] == '\t' || before[i] == '\n' { break; }
        i -= 1;
    }
    if slash_pos < 0 { return out, false; }
    if slash_pos > 0 {
        let prev = before[slash_pos - 1];
        if prev != ' ' && prev != '\t' && prev != '\n' { return out, false; }
    }
    let term = before[(slash_pos + 1)..before.len];
    let n = min(64, term.len);
    if n > 0 { out.append(term[0..n]); }
    return out, true;
}

fn filter_slash_kinds(term: const u8[:]) -> Kind[..8] {
    var out: Kind[..8] = [];
    var j: i64 = 0;
    while j < 8 {
        let k = kind_at(j);
        if contains_ci(kind_name_en(k), term) || contains_ci(kind_name_zh(k), term) {
            out.push(k);
        }
        j += 1;
    }
    out
}

fn set_block_type(ed: RichTextEditor&, k: Kind, auto_prefix: bool) {
    if ed.active < 0 || ed.active >= ed.blocks.len { return; }
    ed.push_snapshot();
    let term, has_term = ed.slash_term();
    let b .= ed.blocks[ed.active];
    if auto_prefix {
        b.text.resize(0);
        b.char_flags.resize(0);
        b.char_link.resize(0);
        ed.sel_start = 0;
        ed.sel_end = 0;
    } else if has_term {
        let rm_len = term.len + 1;
        let start_b = max(0, ed.sel_end - rm_len);
        let c_start = char_index_for_byte(b.text, start_b);
        let c_end = char_index_for_byte(b.text, ed.sel_end);
        var nt: u8[..512] = [];
        nt.append(b.text[0..start_b]);
        nt.append(b.text[ed.sel_end..b.text.len]);
        var nf: u8[..512] = [];
        var nl: i16[..512] = [];
        var ci: i64 = 0;
        while ci < b.char_flags.len {
            if ci < c_start || ci >= c_end {
                nf.push(b.char_flags[ci]);
                nl.push(b.char_link[ci]);
            }
            ci += 1;
        }
        b.text = nt;
        b.char_flags = nf;
        b.char_link = nl;
        ed.sel_start = start_b;
        ed.sel_end = start_b;
    }
    b.kind = k;
    ed.slash_open = false;
    ed.sync_line_editor();
    ed.rebuild_document();
}

fn apply_mark(ed: RichTextEditor&, m: Mark) {
    if ed.active < 0 || ed.active >= ed.blocks.len { return; }
    ed.push_snapshot();
    let flag = mark_flag(m);
    let b .= ed.blocks[ed.active];
    let c0 = char_index_for_byte(b.text, ed.sel_start);
    let c1 = char_index_for_byte(b.text, ed.sel_end);
    if c0 >= c1 {
        var next_t = Inline {};
        if ed.typing_has {
            next_t = ed.typing;
        } else if c0 > 0 && (c0 - 1) < b.char_flags.len {
            next_t.flags = b.char_flags[c0 - 1];
            let lu = block_link_url(b, b.char_link[c0 - 1]);
            if lu.len > 0 { next_t.link.append(lu); }
        }
        next_t.flags ^= flag;
        ed.typing = next_t;
        ed.typing_has = true;
    } else {
        var all_on = true;
        var ci = c0;
        while ci < c1 && ci < b.char_flags.len {
            if (b.char_flags[ci] & flag) == 0 { all_on = false; break; }
            ci += 1;
        }
        var ci2 = c0;
        while ci2 < c1 && ci2 < b.char_flags.len {
            if all_on { b.char_flags[ci2] &= (255 - flag); }
            else { b.char_flags[ci2] |= flag; }
            ci2 += 1;
        }
    }
    ed.rebuild_document();
}

fn split_active_block(ed: RichTextEditor&) {
    if ed.active < 0 || ed.active >= ed.blocks.len { return; }
    let idx = ed.active;
    if ed.blocks[idx].text.len == 0 && ed.blocks[idx].kind != Kind.Paragraph {
        ed.set_block_type(Kind.Paragraph, false);
        return;
    }
    ed.push_snapshot();
    let cur_k = ed.blocks[idx].kind;
    let cur_depth = ed.blocks[idx].depth;
    let next_k = if kind_is_list(cur_k) || cur_k == Kind.Quote { cur_k } else { Kind.Paragraph };
    let b0 = clamp(ed.sel_start, 0, ed.blocks[idx].text.len);
    let b1 = clamp(ed.sel_end, b0, ed.blocks[idx].text.len);
    let c0 = char_index_for_byte(ed.blocks[idx].text, b0);
    let c1 = char_index_for_byte(ed.blocks[idx].text, b1);

    var nb = Block { kind: next_k, depth: cur_depth, .. };
    if b1 < ed.blocks[idx].text.len {
        nb.text.append(ed.blocks[idx].text[b1..ed.blocks[idx].text.len]);
    }
    var ci = c1;
    while ci < ed.blocks[idx].char_flags.len {
        let u = block_link_url(ed.blocks[idx], ed.blocks[idx].char_link[ci]);
        let lid = block_intern_link(nb, u);
        nb.char_flags.push(ed.blocks[idx].char_flags[ci]);
        nb.char_link.push(lid);
        ci += 1;
    }

    ed.blocks[idx].text.resize(b0);
    ed.blocks[idx].char_flags.resize(min(c0, ed.blocks[idx].char_flags.len));
    ed.blocks[idx].char_link.resize(min(c0, ed.blocks[idx].char_link.len));

    let old_len = ed.blocks.len;
    ed.blocks.resize(old_len + 1, Block {});
    var k = old_len;
    while k > idx + 1 {
        ed.blocks[k] = ed.blocks[k - 1];
        k -= 1;
    }
    ed.blocks[idx + 1] = nb;
    ed.active = idx + 1;
    ed.sel_start = 0;
    ed.sel_end = 0;
    ed.slash_open = false;
    ed.sync_line_editor();
    ed.rebuild_document();
}

fn join_active_block(ed: RichTextEditor&) {
    if ed.active < 0 || ed.active >= ed.blocks.len { return; }
    let idx = ed.active;
    if ed.blocks[idx].kind != Kind.Paragraph {
        ed.set_block_type(Kind.Paragraph, false);
        return;
    }
    if idx == 0 { return; }
    ed.push_snapshot();
    let old_b = ed.blocks[idx];
    let prev .= ed.blocks[idx - 1];
    let join_at = prev.text.len;
    let room = min(512 - prev.text.len, old_b.text.len);
    if room > 0 { prev.text.append(old_b.text[0..room]); }
    var ci: i64 = 0;
    while ci < old_b.char_flags.len && prev.char_flags.len < 512 {
        let u = block_link_url(old_b, old_b.char_link[ci]);
        let lid = block_intern_link(prev, u);
        prev.char_flags.push(old_b.char_flags[ci]);
        prev.char_link.push(lid);
        ci += 1;
    }
    var k = idx;
    while k + 1 < ed.blocks.len {
        ed.blocks[k] = ed.blocks[k + 1];
        k += 1;
    }
    ed.blocks.resize(ed.blocks.len - 1);
    ed.active = idx - 1;
    ed.sel_start = join_at;
    ed.sel_end = join_at;
    ed.sync_line_editor();
    ed.rebuild_document();
}

fn open_link_bar(ed: RichTextEditor&, ui: kui_ui::Ui&) {
    if ed.active < 0 || ed.active >= ed.blocks.len { return; }
    let b = ed.blocks[ed.active];
    var c0 = char_index_for_byte(b.text, ed.sel_start);
    var c1 = char_index_for_byte(b.text, ed.sel_end);
    if c0 >= c1 && b.char_link.len > 0 {
        let ci = max(0, min(b.char_link.len - 1, c0 - 1));
        let lid = b.char_link[ci];
        if lid == 0 { return; }
        c0 = ci;
        c1 = ci + 1;
        while c0 > 0 && b.char_link[c0 - 1] == lid { c0 -= 1; }
        while c1 < b.char_link.len && b.char_link[c1] == lid { c1 += 1; }
        ed.sel_start = byte_for_char_index(b.text, c0);
        ed.sel_end = byte_for_char_index(b.text, c1);
    }
    if c0 >= c1 || c0 >= b.char_link.len { return; }
    let cur_url = block_link_url(b, b.char_link[c0]);
    ed.link_open = true;
    ed.link_ed.set_text(cur_url);
    ed.link_ed.select_all = cur_url.len > 0;
    ui.set_focus(ed.link_ed.id, false);
    ui.request_animation_frame();
}

fn close_link_bar(ed: RichTextEditor&, ui: kui_ui::Ui&) {
    if ed.link_open {
        ed.link_open = false;
        ui.set_focus(ed.line_ed.id, false);
        ui.request_animation_frame();
    }
}

fn new(id: const u8[:], label: const u8[:], markdown: const u8[:]) -> RichTextEditor {
    let base = kui_ui::eid_hash(id);
    let blks = parse_doc(markdown);
    var ed = RichTextEditor {
        id_str: id,
        label: label,
        blocks: blks,
        active: 0,
        sel_start: 0,
        sel_end: 0,
        typing_has: false,
        typing: Inline {},
        html_mode: false,
        slash_open: false,
        slash_active: 0,
        last_slash_kinds: [],
        link_open: false,
        link_ed: kui::editor_new(str(id, "-link-ed"), kui::InputMode.Single, "https://"),
        line_ed: kui::editor_new(str(id, "-line-ed"), kui::InputMode.InlineMulti, "Type / for blocks"),
        toolbar: kui::form_reveal_new(false, kui_ui::eid_child(base, "toolbar")).with_above(),
        switch_slide: kui_ui::slide_snappy(0.0),
        slash_reveal: kui::form_reveal_new(false, kui_ui::eid_child(base, "slash")),
        history: [],
        redo_stack: [],
        notice: "",
        doc: RichDocument {},
        seeded_zh: false,
    };
    ed.sync_line_editor();
    ed.rebuild_document();
    ed
}

fn block_row_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "blk-row"), idx)
}

fn source_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "source")
}

fn render_block_runs(
    ui: kui_ui::Ui&,
    b: const Block&,
    sz: f32,
    p: kui::Paint,
    placeholder: const u8[:],
    is_active: bool,
    focused: bool,
    sel_start: i64,
    sel_end: i64,
    cursor: i64,
    editor_id: u64,
) -> kui_ui::El {
    let line_h = sz + 7.0;
    let caret_op: f32 = if is_active && focused {
        kui::editor_caret_opacity(ui, editor_id, cursor, b.text.len)
    } else {
        0.0
    };
    if b.text.len == 0 {
        var empty_row = kui_ui::div(ui).relative().w_full().min_h(line_h).flex_row().items_center();
        if is_active && focused {
            empty_row = empty_row.child(
                kui_ui::div(ui).absolute().left(0.0).top((line_h - sz - 2.0) * 0.5).w(1.2).h(sz + 2.0).bg(p.ink).opacity(caret_op)
            );
        }
        return empty_row.child(
            kui_ui::text_el(ui, placeholder)
                .relative()
                .left(if is_active && focused { 3.0 } else { 0.0 })
                .text_size(sz)
                .line_height(line_h)
                .text_color(p.faint)
        );
    }

    var wrap = kui_ui::div(ui).relative().w_full().min_w_0().min_h(line_h).flex_row().flex_wrap().items_center();
    if is_active && focused && sel_start == 0 && sel_end >= b.text.len {
        wrap = wrap.child(kui_ui::div(ui).absolute().inset_0().rounded(3.0).bg(p.hover));
    }

    var cs: i64[..512] = [];
    var ce: i64[..512] = [];
    var off: i64 = 0;
    while off < b.text.len && cs.len < 512 {
        let _, nxt = kui_ui::utf8_next(b.text, off);
        let step = max(off + 1, nxt);
        cs.push(off);
        ce.push(step);
        off = step;
    }

    var i: i64 = 0;
    while i < cs.len {
        let fl: u8 = if i < b.char_flags.len { b.char_flags[i] } else { 0 };
        let lk: i16 = if i < b.char_link.len { b.char_link[i] } else { 0 };
        let in_sel = is_active && focused && sel_start < sel_end && cs[i] >= sel_start && ce[i] <= sel_end;
        var j = i + 1;
        while j < cs.len {
            let fl2: u8 = if j < b.char_flags.len { b.char_flags[j] } else { 0 };
            let lk2: i16 = if j < b.char_link.len { b.char_link[j] } else { 0 };
            let in_sel2 = is_active && focused && sel_start < sel_end && cs[j] >= sel_start && ce[j] <= sel_end;
            if fl2 != fl || lk2 != lk || in_sel2 != in_sel { break; }
            j += 1;
        }
        let seg = b.text[cs[i]..ce[j - 1]];
        var t = kui_ui::text_el(ui, seg).text_size(sz).line_height(line_h).text_color(p.ink);
        if kind_is_heading(b.kind) || (fl & 1) != 0 { t = t.font_semibold(); }
        let has_code = (fl & 4) != 0 || b.kind == Kind.Code;
        let has_strike = (fl & 8) != 0;
        let has_link = lk > 0;
        var span = kui_ui::div(ui).relative().flex_row().items_center().child(t);
        if in_sel && !(sel_start == 0 && sel_end >= b.text.len) {
            span = span.bg(p.hover).rounded(2.0);
        } else if has_code && b.kind != Kind.Code {
            span = span.bg(p.ink.opacity(0.09)).px_pad(2.0).rounded(3.0);
        }
        if has_link {
            span = span.border_b_1().border_color(p.ink);
        }
        if has_strike {
            span = span.child(kui_ui::div(ui).absolute().left(0.0).right(0.0).top(line_h * 0.5).h(1.0).bg(p.ink));
        }
        wrap = wrap.child(span);
        i = j;
    }

    if is_active && focused && sel_start == sel_end {
        let cur = clamp(cursor, 0, b.text.len);
        let cx = kui_ui::measure_text_width(b.text[0..cur], sz);
        wrap = wrap.child(
            kui_ui::div(ui).absolute().left(cx).top((line_h - sz - 2.0) * 0.5).w(1.2).h(sz + 2.0).bg(p.ink).opacity(caret_op)
        );
    }
    wrap
}

fn render(ed: RichTextEditor&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ed.id_str);
    let undo_id = kui_ui::eid_child(base, "undo");
    let redo_id = kui_ui::eid_child(base, "redo");
    let link_btn_id = kui_ui::eid_child(base, "link");
    let apply_link_id = kui_ui::eid_child(base, "apply-link");
    let cancel_link_id = kui_ui::eid_child(base, "cancel-link");
    let md_btn_id = kui_ui::eid_child(base, "format-0");
    let html_btn_id = kui_ui::eid_child(base, "format-1");
    let copy_id = kui_ui::eid_child(base, "copy");
    let src_id = source_id(ed.id_str);

    if ed.toolbar.panel_id == 0 {
        ed.toolbar = kui::form_reveal_new(false, kui_ui::eid_child(base, "toolbar")).with_above();
    }
    if ed.slash_reveal.panel_id == 0 {
        ed.slash_reveal = kui::form_reveal_new(false, kui_ui::eid_child(base, "slash"));
    }

    ed.line_ed.placeholder = kui::tr(ui, "Type / for blocks", "输入 / 选择内容块");
    ed.link_ed.placeholder = "https://";

    // Undo / Redo clicks
    if ui.was_clicked(undo_id) && ed.history.len > 0 { ed.perform_undo(false); }
    if ui.was_clicked(redo_id) && ed.redo_stack.len > 0 { ed.perform_undo(true); }

    // Floating toolbar mark clicks
    let marks: Mark[4] = [Mark.Bold, Mark.Italic, Mark.Strike, Mark.Code];
    var mj: i64 = 0;
    while mj < 4 {
        let mid = kui_ui::eid_index(kui_ui::eid_child(base, "mark"), mj);
        if ui.was_clicked(mid) {
            ed.apply_mark(marks[mj]);
            ui.set_focus(ed.line_ed.id, false);
        }
        mj += 1;
    }

    // Link bar button & input
    if ui.was_clicked(link_btn_id) {
        ed.open_link_bar(ui);
    }
    if ed.link_open {
        let lev = ed.link_ed.handle_input(ui);
        let apply = ui.was_clicked(apply_link_id) || lev == kui::EditEvent.Submitted;
        if apply && ed.active < ed.blocks.len {
            let raw = ed.link_ed.text_value();
            var trimmed_empty = true;
            var ri: i64 = 0;
            while ri < raw.len {
                if raw[ri] != ' ' && raw[ri] != '\t' { trimmed_empty = false; break; }
                ri += 1;
            }
            if trimmed_empty {
                ed.push_snapshot();
                let b .= ed.blocks[ed.active];
                let c0 = char_index_for_byte(b.text, ed.sel_start);
                let c1 = char_index_for_byte(b.text, ed.sel_end);
                var ci = c0;
                while ci < c1 && ci < b.char_link.len { b.char_link[ci] = 0; ci += 1; }
                ed.notice = "";
                ed.close_link_bar(ui);
                ed.rebuild_document();
            } else {
                let valid_url, ok = safe_url(raw);
                if ok {
                    ed.push_snapshot();
                    let b .= ed.blocks[ed.active];
                    let lid = block_intern_link(b, valid_url);
                    let c0 = char_index_for_byte(b.text, ed.sel_start);
                    let c1 = char_index_for_byte(b.text, ed.sel_end);
                    var ci = c0;
                    while ci < c1 && ci < b.char_link.len { b.char_link[ci] = lid; ci += 1; }
                    ed.notice = "";
                    ed.close_link_bar(ui);
                    ed.rebuild_document();
                } else {
                    ed.notice = kui::tr(ui, "Enter a valid web address", "请输入有效网址");
                }
            }
        } else if ui.was_clicked(cancel_link_id) || lev == kui::EditEvent.Cancelled {
            ed.notice = "";
            ed.close_link_bar(ui);
        }
    }

    // Slash menu item clicks
    if ed.slash_open {
        var sj: i64 = 0;
        while sj < ed.last_slash_kinds.len {
            let sid = kui_ui::eid_index(kui_ui::eid_child(base, "block"), sj);
            if ui.was_clicked(sid) {
                ed.set_block_type(ed.last_slash_kinds[sj], false);
                ui.set_focus(ed.line_ed.id, false);
                break;
            }
            sj += 1;
        }
    }

    // Block row click switches active block
    var bi: i64 = 0;
    while bi < ed.blocks.len {
        let rid = block_row_id(ed.id_str, bi);
        if ui.was_clicked(rid) {
            if ed.active != bi {
                ed.active = bi;
                ed.sel_start = ed.blocks[bi].text.len;
                ed.sel_end = ed.blocks[bi].text.len;
                ed.typing_has = false;
                ed.slash_open = false;
                ed.link_open = false;
                ed.sync_line_editor();
            }
            ui.set_focus(ed.line_ed.id, false);
            break;
        }
        bi += 1;
    }

    // Keyboard shortcuts & active line editing
    let line_focused = ui.is_focused(ed.line_ed.id);
    if !ed.link_open && ed.active < ed.blocks.len && line_focused {
        var shortcut_consumed = false;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if ed.slash_open {
                    let term_now, _ = ed.slash_term();
                    let items = filter_slash_kinds(term_now);
                    if k == "Escape" {
                        ed.slash_open = false;
                        shortcut_consumed = true;
                    } else if k == "Down" && items.len > 0 {
                        ed.slash_active = (ed.slash_active + 1) % items.len;
                        shortcut_consumed = true;
                    } else if k == "Up" && items.len > 0 {
                        ed.slash_active = (ed.slash_active + items.len - 1) % items.len;
                        shortcut_consumed = true;
                    } else if (k == "Return" || k == "Enter" || k == "Tab") && items.len > 0 {
                        ed.set_block_type(items[ed.slash_active % items.len], false);
                        shortcut_consumed = true;
                    }
                } else if ev.ctrl || ev.meta {
                    if k == "b" || k == "B" { ed.apply_mark(Mark.Bold); shortcut_consumed = true; }
                    else if k == "i" || k == "I" { ed.apply_mark(Mark.Italic); shortcut_consumed = true; }
                    else if k == "e" || k == "E" { ed.apply_mark(Mark.Code); shortcut_consumed = true; }
                    else if ev.shift && (k == "x" || k == "X") { ed.apply_mark(Mark.Strike); shortcut_consumed = true; }
                    else if k == "k" || k == "K" { ed.open_link_bar(ui); shortcut_consumed = true; }
                    else if k == "z" || k == "Z" { ed.perform_undo(ev.shift); shortcut_consumed = true; }
                    else if k == "y" || k == "Y" { ed.perform_undo(true); shortcut_consumed = true; }
                } else if k == "Backspace" && ed.sel_start == 0 && ed.sel_end == 0 && ed.line_ed.cursor == 0 && !ed.line_ed.select_all {
                    ed.join_active_block();
                    shortcut_consumed = true;
                } else if k == "Tab" && kind_is_list(ed.blocks[ed.active].kind) {
                    ed.push_snapshot();
                    if ev.shift {
                        ed.blocks[ed.active].depth = max(0, ed.blocks[ed.active].depth - 1);
                    } else {
                        ed.blocks[ed.active].depth = min(4, ed.blocks[ed.active].depth + 1);
                    }
                    ed.rebuild_document();
                    shortcut_consumed = true;
                }
            }
            ei += 1;
        }

        if !shortcut_consumed {
            let ev = ed.line_ed.handle_input(ui);
            if ed.line_ed.select_all {
                ed.sel_start = 0;
                ed.sel_end = ed.line_ed.value.len;
            } else {
                ed.sel_start = ed.line_ed.cursor;
                ed.sel_end = ed.line_ed.cursor;
            }
            if ev == kui::EditEvent.Changed {
                let txt = ed.line_ed.text_value();
                if ed.blocks[ed.active].text != txt {
                    ed.push_snapshot();
                    block_splice(ed.blocks[ed.active], txt, ed.typing_has, ed.typing);
                    // Markdown prefix auto-conversion in Paragraph
                    var converted = false;
                    if ed.blocks[ed.active].kind == Kind.Paragraph {
                        let auto_kinds: Kind[6] = [Kind.H1, Kind.H2, Kind.H3, Kind.List, Kind.Order, Kind.Quote];
                        var ai: i64 = 0;
                        while ai < 6 {
                            let ak = auto_kinds[ai];
                            if ed.blocks[ed.active].text == kind_prefix(ak) {
                                ed.set_block_type(ak, true);
                                converted = true;
                                break;
                            }
                            ai += 1;
                        }
                    }
                    if !converted {
                        let _, has_slash = ed.slash_term();
                        ed.slash_open = has_slash;
                        if has_slash { ed.slash_active = 0; }
                        ed.rebuild_document();
                    }
                }
            } else if ev == kui::EditEvent.Submitted {
                ed.split_active_block();
            } else if ev == kui::EditEvent.Cancelled {
                ed.slash_open = false;
                ed.close_link_bar(ui);
            }
        }
    }

    // Export format tabs, Copy, and keyboard scrolling of source box
    if ui.was_clicked(md_btn_id) {
        ed.html_mode = false;
        ui.state_of(src_id).scroll_y = 0.0;
    }
    if ui.was_clicked(html_btn_id) {
        ed.html_mode = true;
        ui.state_of(src_id).scroll_y = 0.0;
    }
    if ui.was_clicked(copy_id) {
        let payload: const u8[:] = if ed.html_mode { ed.doc.html } else { ed.doc.markdown };
        let ok = kui::clipboard_write(ui, payload);
        ed.notice = if ok { kui::tr(ui, "Copied", "已复制") } else { kui::tr(ui, "Copy failed", "复制失败") };
    }
    if ui.is_focused(src_id) {
        let sb = ui.bounds_of(src_id);
        let src_txt: const u8[:] = if ed.html_mode { ed.doc.html } else { ed.doc.markdown };
        let view_h = if sb.size.height > 1.0 { sb.size.height } else { 260.0 };
        let approx_w = max(80.0, (if sb.size.width > 24.0 { sb.size.width } else { 460.0 }) - 24.0);
        let est_lines = max(1.0, ceil(kui_ui::measure_text_width(src_txt, 12.0) / approx_w) + 4.0);
        let max_scroll = max(0.0, est_lines * 19.0 + 20.0 - view_h);
        let page = max(19.0, view_h - 19.0);
        let st .= ui.state_of(src_id);
        if ui.key_pressed_named("Up") { st.scroll_y = clamp(st.scroll_y - 19.0, 0.0, max_scroll); }
        else if ui.key_pressed_named("Down") { st.scroll_y = clamp(st.scroll_y + 19.0, 0.0, max_scroll); }
        else if ui.key_pressed_named("PageUp") { st.scroll_y = clamp(st.scroll_y - page, 0.0, max_scroll); }
        else if ui.key_pressed_named("PageDown") { st.scroll_y = clamp(st.scroll_y + page, 0.0, max_scroll); }
        else if ui.key_pressed_named("Home") { st.scroll_y = 0.0; }
        else if ui.key_pressed_named("End") { st.scroll_y = max_scroll; }
    }

    // Reveal animations for floating toolbar & slash menu
    let active_row_id = block_row_id(ed.id_str, ed.active);
    let show_toolbar = ed.sel_start < ed.sel_end && (ui.is_focused(ed.line_ed.id) || ed.link_open);
    ed.toolbar.bind_anchor(active_row_id);
    ed.slash_reveal.bind_anchor(active_row_id);
    let tb_progress = ed.toolbar.sample(ui, show_toolbar, 0.26, 0.144);
    ed.switch_slide.duration(if ed.link_open { 1.0 } else { 0.0 }, 0.42, rm);
    let side_raw, side_active = ed.switch_slide.value(rm);
    if side_active { ui.request_animation_frame(); }
    let side = kui_ui::clamp01(side_raw);
    let sl_progress = ed.slash_reveal.sample(ui, ed.slash_open, 0.26, 0.144);
    if ed.slash_open {
        let term_now, _ = ed.slash_term();
        ed.last_slash_kinds = filter_slash_kinds(term_now);
    }

    // Header: Undo / Redo + word count (matching Rust rich_text_editor.rs:940-962)
    let can_undo = ed.history.len > 0;
    let can_redo = ed.redo_stack.len > 0;
    var undo_btn = kui::form_glyph(ui, undo_id, kui::tr(ui, "Undo", "撤销"), kui::Glyph.Undo).size(26.0);
    if !can_undo { undo_btn = undo_btn.opacity(0.35).tab_index(-1).cursor(kgpui::CursorStyle.Arrow); }
    var redo_btn = kui::form_glyph(ui, redo_id, kui::tr(ui, "Redo", "重做"), kui::Glyph.Redo).size(26.0);
    if !can_redo { redo_btn = redo_btn.opacity(0.35).tab_index(-1).cursor(kgpui::CursorStyle.Arrow); }

    let head = kui::form_row(ui, 3.0)
        .w_full()
        .child(undo_btn)
        .child(redo_btn)
        .child(kui_ui::div(ui).flex_1())
        .child(kui::form_hint(ui, str(ed.doc.word_count, " ", kui::tr(ui, "words", "词"))));

    let shell_id = kui_ui::eid_child(base, "rich-document");
    var shell = kui::form_panel(ui)
        .id_u64(shell_id)
        .relative()
        .w_full()
        .p(12.0)
        .gap(9.0)
        .child(head);

    let sh_b = ui.bounds_of(shell_id);
    let p_origin = if sh_b.size.width > 0.0 || sh_b.size.height > 0.0 {
        sh_b.origin
    } else {
        kgpui::Point { x: -1000000.0, y: -1000000.0 }
    };

    var order_num: i64 = 0;
    var idx: i64 = 0;
    while idx < ed.blocks.len {
        let b = ed.blocks[idx];
        let rid = block_row_id(ed.id_str, idx);
        let is_active = idx == ed.active;
        let sz = kind_size(b.kind);
        if b.kind == Kind.Order { order_num += 1; } else { order_num = 0; }

        var row_el = kui::form_row(ui, 5.0)
            .id_u64(rid)
            .w_full()
            .min_w_0()
            .items_start()
            .cursor_text();
        if b.kind == Kind.Quote {
            row_el = row_el.border_color(p.line).pl(7.0);
            ui.nodes[row_el.idx].style.border_widths.left = 2.0;
        }
        if b.kind == Kind.Code {
            row_el = row_el.bg(p.hover).p(5.0).rounded(r);
        }
        if b.depth > 0 {
            row_el = row_el.pl(b.depth * 12.0);
        }
        if kind_is_list(b.kind) {
            let marker: u8[>..] = if b.kind == Kind.List { "•" } else { str(order_num, ".") };
            row_el = row_el.child(
                kui_ui::div(ui)
                    .w(16.0)
                    .flex_none()
                    .flex_row()
                    .justify_center()
                    .child(kui_ui::text_el(ui, marker).text_size(14.0).text_color(p.secondary))
            );
        }

        var blk_edit = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .aria_label(str(ed.label, " · ", idx + 1))
            .child(render_block_runs(
                ui, b, sz, p, ed.line_ed.placeholder,
                is_active, ui.is_focused(ed.line_ed.id),
                ed.sel_start, ed.sel_end, ed.line_ed.cursor, ed.line_ed.id,
            ));
        if is_active {
            blk_edit = blk_edit.id_u64(ed.line_ed.id).role(kgpui::Role.MultilineTextInput).tab_index(0);
        }
        row_el = row_el.child(blk_edit);
        shell = shell.child(row_el);

        // Floating formatting / link toolbar above active selection
        if is_active && (show_toolbar || tb_progress > 0.0) {
            var bar = kui_ui::div(ui)
                .relative()
                .rounded(r)
                .bg(p.tray)
                .border_1()
                .border_color(p.line)
                .shadow_md()
                .overflow_hidden();

            if ed.link_open || side > 0.0 {
                let link_line = kui::input_line(ui, ed.link_ed, "https://", 13.0, 28.0, p.ink, p.faint, p.hover)
                    .aria_label(kui::tr(ui, "Link URL", "链接地址"));
                var link_row = kui::form_row(ui, 2.0)
                    .p(3.0)
                    .relative()
                    .left(18.0 * (1.0 - side))
                    .opacity(side)
                    .child(kui_ui::div(ui).h(28.0).min_w(100.0).flex_1().flex_row().items_center().px_pad(6.0).child(link_line))
                    .child(kui::form_button(ui, apply_link_id, kui::tr(ui, "Apply", "应用")))
                    .child(kui::form_glyph(ui, cancel_link_id, kui::tr(ui, "Cancel", "取消"), kui::Glyph.Close));
                if !ed.link_open { link_row = link_row.absolute().top(0.0).w_full(); }
                bar = bar.child(link_row);
            }
            if !ed.link_open || side < 1.0 {
                let mark_syms: const u8[:][4] = ["B", "I", "S", "</>"];
                let mark_en: const u8[:][4] = ["Bold", "Italic", "Strikethrough", "Inline code"];
                let mark_zh: const u8[:][4] = ["粗体", "斜体", "删除线", "行内代码"];
                var marks_row = kui::form_row(ui, 2.0)
                    .p(3.0)
                    .flex_wrap()
                    .relative()
                    .left(-18.0 * side)
                    .opacity(1.0 - side);
                var j: i64 = 0;
                while j < 4 {
                    let mid = kui_ui::eid_index(kui_ui::eid_child(base, "mark"), j);
                    marks_row = marks_row.child(
                        kui::form_button(ui, mid, mark_syms[j])
                            .aria_label(kui::tr(ui, mark_en[j], mark_zh[j]))
                    );
                    j += 1;
                }
                marks_row = marks_row.child(
                    kui::form_glyph(ui, link_btn_id, kui::tr(ui, "Edit link", "编辑链接"), kui::Glyph.Link)
                );
                if ed.link_open { marks_row = marks_row.absolute().top(0.0).w_full(); }
                bar = bar.child(marks_row);
            }

            shell = shell.child(
                kui::form_reveal_popup(ed.toolbar, ui, bar, tb_progress, show_toolbar, 164.0 + 90.0 * side, 38.0, 4.0, p_origin)
            );
        }

        // Floating slash menu popup
        if is_active && (ed.slash_open || sl_progress > 0.0) {
            var smenu = kui::form_panel(ui).shadow_lg();
            if ed.last_slash_kinds.len == 0 {
                smenu = smenu.child(kui::form_hint(ui, kui::tr(ui, "No matching blocks", "没有匹配的内容块")));
            } else {
                var sj: i64 = 0;
                while sj < ed.last_slash_kinds.len {
                    let sk = ed.last_slash_kinds[sj];
                    let sid = kui_ui::eid_index(kui_ui::eid_child(base, "block"), sj);
                    var sb = kui::form_button(ui, sid, kind_label(ui, sk)).w_full().justify_start();
                    if ed.slash_open && sj == (ed.slash_active % ed.last_slash_kinds.len) {
                        sb = sb.bg(p.hover);
                    }
                    smenu = smenu.child(sb);
                    sj += 1;
                }
            }
            shell = shell.child(
                kui::form_reveal_popup(ed.slash_reveal, ui, smenu, sl_progress, ed.slash_open, 230.0, 200.0, 4.0, p_origin)
            );
        }
        idx += 1;
    }

    // Export format bar: Markdown / HTML / Copy (Role.Button, h(32), clear, no Copy icon)
    let fmt_bar = kui::form_row(ui, 3.0)
        .w_full()
        .child(kui::form_button(ui, md_btn_id, "Markdown").when(!ed.html_mode) { it.bg(p.hover) })
        .child(kui::form_button(ui, html_btn_id, "HTML").when(ed.html_mode) { it.bg(p.hover) })
        .child(kui_ui::div(ui).flex_1())
        .child(kui::form_button(ui, copy_id, kui::tr(ui, "Copy", "复制")));

    let src_box = kui_ui::div(ui)
        .id_u64(src_id)
        .role(kgpui::Role.Region)
        .aria_label(if ed.html_mode { "HTML" } else { "Markdown" })
        .tab_index(0)
        .relative()
        .w_full()
        .max_h(260.0)
        .overflow_y_scroll()
        .px_pad(12.0)
        .py_pad(10.0)
        .rounded(r)
        .bg(p.tray)
        .border_1()
        .border_color(if ui.is_focus_visible(src_id) { p.focus } else { kgpui::transparent_black() })
        .focus_ring(p.focus)
        .child(
            kui_ui::text_el(ui, if ed.html_mode { ed.doc.html } else { ed.doc.markdown })
                .text_size(12.0)
                .line_height(19.0)
                .text_color(p.ink)
        );

    let width = clamp(ui.viewport_w - 32.0, 112.0, 500.0);
    var root = kui::form_section(ui, width)
        .id_u64(base)
        .child(shell)
        .child(fmt_bar)
        .child(src_box);
    if ed.notice.len > 0 {
        root = root.child(kui::form_hint(ui, ed.notice));
    }
    root
}

var preview_states: RichTextEditor[>..] = [];

fn demo_markdown(zh: bool) -> const u8[:] {
    if zh {
        return "# 版本说明\n\n2.4 版本将于**周四**发布。选择文本以更改格式，或在空行输入 / 插入内容块。\n\n## 更新内容\n- 流式导出支持_一百万_行\n- 共享视图保留筛选条件\n- 支持在[仪表盘](https://example.com/changelog)评论\n\n> 请将公开说明控制在 120 字以内。";
    }
    "# Release notes\n\nVersion 2.4 ships **Thursday**. Select text to format it, or use / on an empty line for blocks.\n\n## What changed\n- Exports stream up to _one million_ rows\n- Shared views keep their filters\n- Comments on [dashboards](https://example.com/changelog)\n\n> Keep the public note under 120 words."
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23) % 8;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let _slot_idx = slot;
    while preview_states.len <= _slot_idx { preview_states.push(RichTextEditor { id_str: "rich-text-editor", .. }); }
    let g_rte .= preview_states[_slot_idx];
    var dk: u8[..48] = [];
    format(dk, "demo:rich_text_editor:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        g_rte = new("rich-text-editor", kui::tr(ui, "Release notes", "版本说明"), demo_markdown(zh));
        g_rte.seeded_zh = zh;
    }
    g_rte.label = kui::tr(ui, "Release notes", "版本说明");

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .child(g_rte.render(ui))
}
