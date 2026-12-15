// Complete KUI bilingual Unicode emoji catalog (1,870 entries, exact verbatim dataset from KUI-ref).
// Embedded directly via embed_file so search & picker run with zero runtime file I/O.
// Supports column 6 skin-tone variants (305 tone-variant sets) and case-insensitive 4-tier ranked search (ASCII + Chinese).

namespace kui;

import std;

let EMOJI_CATALOG_TSV: const u8[:] = embed_file("emoji_catalog.tsv");

struct EmojiEntry {
    group: i32,
    glyph: const u8[:],
    name_en: const u8[:],
    name_zh: const u8[:],
    keywords: const u8[:],
    tones: const u8[:] = "",
}

fn emoji_count() -> i64 {
    var n: i64 = 0;
    var i: i64 = 0;
    while i < EMOJI_CATALOG_TSV.len {
        if EMOJI_CATALOG_TSV[i] == '\n' { n += 1; }
        i += 1;
    }
    n
}

fn emoji_lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn emoji_starts_with_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i < needle.len {
        if emoji_lower_ascii(hay[i]) != emoji_lower_ascii(needle[i]) { return false; }
        i += 1;
    }
    true
}

fn emoji_word_starts_with_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var at_word = true;
    var i: i64 = 0;
    while i < hay.len {
        let b = hay[i];
        if b == ' ' || b == '_' || b == '-' || b == ',' {
            at_word = true;
        } else if at_word {
            at_word = false;
            if i + needle.len <= hay.len && emoji_starts_with_ci(hay[i..hay.len], needle) {
                return true;
            }
        }
        i += 1;
    }
    false
}

fn emoji_contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let limit = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < limit {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if emoji_lower_ascii(hay[i + j]) != emoji_lower_ascii(needle[j]) {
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

fn emoji_trim_query(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\r' || s[lo] == '\n') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\r' || s[hi - 1] == '\n') { hi -= 1; }
    s[lo..hi]
}

// Parse one TSV line into an EmojiEntry including column 6 skin-tone variants.
fn parse_emoji_line(raw_line: const u8[:]) -> EmojiEntry, bool {
    var line_end = raw_line.len;
    while line_end > 0 && (raw_line[line_end - 1] == '\r' || raw_line[line_end - 1] == '\n') {
        line_end -= 1;
    }
    let line = raw_line[0..line_end];
    if line.len < 4 {
        return EmojiEntry { group: 0, glyph: "", name_en: "", name_zh: "", keywords: "", tones: "" }, false;
    }
    // Split 6 tab-separated columns: group, glyph, en, zh, keywords, tones
    var tabs: i64[5] = [0; 5];
    var tc: i64 = 0;
    var i: i64 = 0;
    while i < line.len {
        if line[i] == '\t' && tc < 5 {
            tabs[tc] = i;
            tc += 1;
        }
        i += 1;
    }
    if tc < 4 {
        return EmojiEntry { group: 0, glyph: "", name_en: "", name_zh: "", keywords: "", tones: "" }, false;
    }
    let grp, ok = parse_int(line[0..tabs[0]]);
    if !ok {
        return EmojiEntry { group: 0, glyph: "", name_en: "", name_zh: "", keywords: "", tones: "" }, false;
    }
    let glyph = line[tabs[0] + 1..tabs[1]];
    let en = line[tabs[1] + 1..tabs[2]];
    let zh = line[tabs[2] + 1..tabs[3]];
    let kw_end = if tc >= 5 { tabs[4] } else { line.len };
    let kw = line[tabs[3] + 1..kw_end];
    var tones: const u8[:] = "";
    if tc >= 5 && tabs[4] + 1 < line.len {
        let raw_t = line[tabs[4] + 1..line.len];
        if raw_t != "-" {
            tones = raw_t;
        }
    }
    return EmojiEntry {
        group: grp as i32,
        glyph: glyph,
        name_en: en,
        name_zh: zh,
        keywords: kw,
        tones: tones,
    }, true;
}

// Apply skin tone index (0 = default, 1..5 = Light .. Dark) to an EmojiEntry's column 6 variants.
fn emoji_with_tone(entry: EmojiEntry, tone: i64) -> const u8[:] {
    if tone <= 0 || tone > 5 || entry.tones.len == 0 || entry.tones == "-" {
        return entry.glyph;
    }
    let target = tone - 1;
    var idx: i64 = 0;
    var start: i64 = 0;
    var i: i64 = 0;
    while i <= entry.tones.len {
        if i == entry.tones.len || entry.tones[i] == ',' {
            if idx == target {
                let seg = entry.tones[start..i];
                if seg.len > 0 { return seg; }
                return entry.glyph;
            }
            idx += 1;
            start = i + 1;
        }
        i += 1;
    }
    entry.glyph
}

// Look up an EmojiEntry by base glyph (or tone variant) from the embedded catalog.
fn emoji_find_by_glyph(glyph: const u8[:]) -> EmojiEntry, bool {
    var pos: i64 = 0;
    let total = EMOJI_CATALOG_TSV.len;
    while pos < total {
        var end = pos;
        while end < total && EMOJI_CATALOG_TSV[end] != '\n' { end += 1; }
        let line = EMOJI_CATALOG_TSV[pos..end];
        pos = end + 1;
        let entry, ok = parse_emoji_line(line);
        if ok {
            if entry.glyph == glyph { return entry, true; }
            if entry.tones.len > 0 && emoji_contains_ci(entry.tones, glyph) {
                var t: i64 = 1;
                while t <= 5 {
                    if emoji_with_tone(entry, t) == glyph { return entry, true; }
                    t += 1;
                }
            }
        }
    }
    return EmojiEntry { group: 0, glyph: glyph, name_en: "", name_zh: "", keywords: "", tones: "" }, false;
}

// Apply tone to a raw emoji glyph string using the embedded catalog's column 6 variants.
fn emoji_apply_tone_to_glyph(glyph: const u8[:], tone: i64) -> const u8[:] {
    if tone <= 0 || tone > 5 { return glyph; }
    let entry, ok = emoji_find_by_glyph(glyph);
    if !ok { return glyph; }
    emoji_with_tone(entry, tone)
}

fn emoji_search_rank(entry: EmojiEntry, q: const u8[:]) -> i64 {
    if entry.glyph == q || emoji_starts_with_ci(entry.name_en, q) || emoji_starts_with_ci(entry.name_zh, q) {
        return 0;
    }
    if emoji_word_starts_with_ci(entry.name_en, q) || emoji_word_starts_with_ci(entry.keywords, q) {
        return 1;
    }
    if emoji_contains_ci(entry.name_en, q) || emoji_contains_ci(entry.name_zh, q) {
        return 2;
    }
    if emoji_contains_ci(entry.keywords, q) {
        return 3;
    }
    -1
}

// Case-insensitive 4-tier ranked search across English name, Chinese name, and bilingual keywords.
// Pass `max_results <= 0` to return all matches without truncation.
fn search_emojis(query: const u8[:], group_filter: i32, max_results: i64) -> EmojiEntry[>..] {
    let q = emoji_trim_query(query);
    let uncapped = max_results <= 0;
    var out: EmojiEntry[>..] = [];
    let total = EMOJI_CATALOG_TSV.len;

    if q.len == 0 {
        var pos: i64 = 0;
        while pos < total && (uncapped || out.len < max_results) {
            var end = pos;
            while end < total && EMOJI_CATALOG_TSV[end] != '\n' { end += 1; }
            let line = EMOJI_CATALOG_TSV[pos..end];
            pos = end + 1;
            let entry, ok = parse_emoji_line(line);
            if !ok { continue; }
            if group_filter >= 0 && entry.group != group_filter { continue; }
            out.push(entry);
        }
        return out;
    }

    var t0: EmojiEntry[>..] = [];
    var t1: EmojiEntry[>..] = [];
    var t2: EmojiEntry[>..] = [];
    var t3: EmojiEntry[>..] = [];
    var pos: i64 = 0;
    while pos < total {
        var end = pos;
        while end < total && EMOJI_CATALOG_TSV[end] != '\n' { end += 1; }
        let line = EMOJI_CATALOG_TSV[pos..end];
        pos = end + 1;
        let entry, ok = parse_emoji_line(line);
        if !ok { continue; }
        if group_filter >= 0 && entry.group != group_filter { continue; }
        let rank = emoji_search_rank(entry, q);
        if rank == 0 { t0.push(entry); }
        else if rank == 1 { t1.push(entry); }
        else if rank == 2 { t2.push(entry); }
        else if rank == 3 { t3.push(entry); }
    }

    var ti: i64 = 0;
    while ti < t0.len && (uncapped || out.len < max_results) { out.push(t0[ti]); ti += 1; }
    ti = 0;
    while ti < t1.len && (uncapped || out.len < max_results) { out.push(t1[ti]); ti += 1; }
    ti = 0;
    while ti < t2.len && (uncapped || out.len < max_results) { out.push(t2[ti]); ti += 1; }
    ti = 0;
    while ti < t3.len && (uncapped || out.len < max_results) { out.push(t3[ti]); ti += 1; }
    return out;
}
