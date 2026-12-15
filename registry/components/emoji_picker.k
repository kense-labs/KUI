// SymbolPicker (EmojiPicker) — Reusable searchable symbol/emoji picker with full 1,870-entry
// catalog, virtualized scrolling, dynamic columns, skin-tone variants, Shift multi-pick,
// recents tracking, FormReveal above-trigger overlay, keyboard grid navigation, and chat demo.
// Exact 1:1 port of KUI `registry/src/components/emoji_picker.rs` & `family_story/forms.rs`.

namespace kui_emoji_picker;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.editor;
import primitives.form_chrome;
import primitives.emoji_catalog;

struct Symbol {
    text: const u8[:],
    glyph: const u8[:] = "",
    name: const u8[:] = "",
    name_en: const u8[:] = "",
    name_zh: const u8[:] = "",
    category: i32 = 0,
    tones: const u8[:] = "",
    has_glyph_icon: bool = false,
    icon_glyph: kui::Glyph = kui::Glyph.SmilePlus,
}

fn symbol_new(text: const u8[:], name: const u8[:], category: i32 = 0) -> Symbol {
    Symbol {
        text: text,
        glyph: text,
        name: name,
        name_en: name,
        name_zh: name,
        category: category,
        tones: "",
        has_glyph_icon: false,
        icon_glyph: kui::Glyph.SmilePlus,
    }
}

struct SymbolPicked {
    text: u8[..32] = [],
    name: u8[..96] = [],
    picked: bool = false,
    keep_open: bool = false,
}

struct SymbolPreferences {
    tone: i64 = 0,
    recents: u8[..32][..24] = [],
}

struct GroupDef {
    en: const u8[:],
    zh: const u8[:],
    icon: kui::Glyph,
    catalog_group: i32,
}

struct ToneDef {
    en: const u8[:],
    zh: const u8[:],
    color_hex: u32,
    hand: const u8[:],
}

struct SymbolPicker {
    id_str: const u8[:],
    open: bool = false,
    custom_mode: bool = false,
    allow_tones: bool = true,
    prefs: SymbolPreferences = SymbolPreferences {},
    cat: i64 = 0,
    tone_open: bool = false,
    active_idx: i64 = 0,
    hovered_idx: i64 = -1,
    search_ed: kui::Editor = kui::Editor { id: 0, .. },
    reveal: kui::FormReveal = kui::FormReveal {},
    cat_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    cat_init: bool = false,
    tone_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    preview_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    preview_last: u8[..32] = [],
    pressed_idx: i64 = -1,
    press_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    custom_items: Symbol[..256] = [],
}

fn standard(id_str: const u8[:] = "kui-emoji-picker") -> SymbolPicker {
    let base = kui_ui::eid_hash(id_str);
    var sed = kui::editor_new(str(id_str, "-search"), kui::InputMode.Search, "Search emoji");
    sed.id = kui_ui::eid_child(base, "search");
    SymbolPicker {
        id_str: id_str,
        open: false,
        custom_mode: false,
        allow_tones: true,
        prefs: SymbolPreferences { tone: 0, recents: [] },
        cat: 0,
        tone_open: false,
        active_idx: 0,
        hovered_idx: -1,
        search_ed: sed,
        reveal: kui::with_above(kui::form_reveal_new(false, kui_ui::eid_child(base, "popup"))),
        cat_slide: kui_ui::slide_snappy(0.0),
        cat_init: false,
        tone_slide: kui_ui::slide_snappy(0.0),
        preview_clock: kui_ui::phase_clock_new(),
        preview_last: [],
        pressed_idx: -1,
        press_slide: kui_ui::slide_snappy(0.0),
        custom_items: [],
    }
}

fn new(id_str: const u8[:], items: const Symbol[:]) -> SymbolPicker {
    var sp = standard(id_str);
    sp.custom_mode = true;
    sp.allow_tones = false;
    let n = min(items.len, 256);
    var i: i64 = 0;
    while i < n {
        var sym = items[i];
        if sym.text.len == 0 && sym.glyph.len > 0 { sym.text = sym.glyph; }
        if sym.glyph.len == 0 && sym.text.len > 0 { sym.glyph = sym.text; }
        if sym.name_en.len == 0 && sym.name.len > 0 { sym.name_en = sym.name; }
        if sym.name_zh.len == 0 && sym.name.len > 0 { sym.name_zh = sym.name; }
        sp.custom_items.push(sym);
        i += 1;
    }
    sp
}

fn with_tones(sp: SymbolPicker, enable: bool = true) -> SymbolPicker {
    SymbolPicker { allow_tones: enable, ..sp }
}

fn with_preferences(sp: SymbolPicker, prefs: SymbolPreferences) -> SymbolPicker {
    SymbolPicker { prefs: prefs, ..sp }
}

fn picker_trigger_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "open")
}

fn picker_search_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "search")
}

fn picker_grid_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "grid")
}

fn picker_cell_id(id_str: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "ecell"), idx)
}

fn picker_tone_btn_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "tones")
}

fn picker_tone_opt_id(id_str: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "tone"), idx)
}

fn picker_tab_id(id_str: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "tab"), idx)
}

fn copy_sym_text(dst: u8[..32]&, s: const u8[:]) {
    dst.resize(0);
    var n = min(s.len, 32);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_sym_name(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    var n = min(s.len, 96);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { dst.append(s[0..n]); }
}

fn record_recent(prefs: SymbolPreferences&, glyph: const u8[:]) {
    var buf: u8[..32] = [];
    copy_sym_text(buf, glyph);
    if buf.len == 0 { return; }
    var next: u8[..32][..24] = [];
    next.push(buf);
    var i: i64 = 0;
    while i < prefs.recents.len && next.len < 24 {
        if prefs.recents[i] != buf {
            next.push(prefs.recents[i]);
        }
        i += 1;
    }
    prefs.recents = next;
}

fn symbol_display_glyph(sym: Symbol, tone: i64, allow_tones: bool) -> const u8[:] {
    let base_g = if sym.text.len > 0 { sym.text } else { sym.glyph };
    if !allow_tones || tone <= 0 || tone > 5 { return base_g; }
    if sym.tones.len > 0 {
        let e = kui::EmojiEntry {
            group: sym.category,
            glyph: base_g,
            name_en: sym.name_en,
            name_zh: sym.name_zh,
            keywords: "",
            tones: sym.tones,
        };
        return kui::emoji_with_tone(e, tone);
    }
    kui::emoji_apply_tone_to_glyph(base_g, tone)
}

fn symbol_display_name(sym: Symbol, zh: bool) -> const u8[:] {
    if zh {
        if sym.name_zh.len > 0 { return sym.name_zh; }
        if sym.name.len > 0 { return sym.name; }
        return sym.name_en;
    }
    if sym.name_en.len > 0 { return sym.name_en; }
    if sym.name.len > 0 { return sym.name; }
    sym.name_zh
}

fn popular_symbols() -> Symbol[18] {
    [
        Symbol { text: "👍", glyph: "👍", name_en: "Thumbs up", name_zh: "赞", category: 1 },
        Symbol { text: "❤️", glyph: "❤️", name_en: "Red heart", name_zh: "红心", category: 0 },
        Symbol { text: "😂", glyph: "😂", name_en: "Face with tears of joy", name_zh: "笑哭", category: 0 },
        Symbol { text: "🎉", glyph: "🎉", name_en: "Party popper", name_zh: "拉炮", category: 5 },
        Symbol { text: "🙏", glyph: "🙏", name_en: "Folded hands", name_zh: "双手合十", category: 1 },
        Symbol { text: "🔥", glyph: "🔥", name_en: "Fire", name_zh: "火焰", category: 2 },
        Symbol { text: "😊", glyph: "😊", name_en: "Smiling face", name_zh: "微笑", category: 0 },
        Symbol { text: "👀", glyph: "👀", name_en: "Eyes", name_zh: "双眼", category: 1 },
        Symbol { text: "✅", glyph: "✅", name_en: "Check mark button", name_zh: "勾选按钮", category: 7 },
        Symbol { text: "🙌", glyph: "🙌", name_en: "Raising hands", name_zh: "举双手", category: 1 },
        Symbol { text: "💯", glyph: "💯", name_en: "Hundred points", name_zh: "满分", category: 0 },
        Symbol { text: "😍", glyph: "😍", name_en: "Heart eyes", name_zh: "花痴", category: 0 },
        Symbol { text: "🤔", glyph: "🤔", name_en: "Thinking face", name_zh: "思考", category: 0 },
        Symbol { text: "👏", glyph: "👏", name_en: "Clapping hands", name_zh: "鼓掌", category: 1 },
        Symbol { text: "🚀", glyph: "🚀", name_en: "Rocket", name_zh: "火箭", category: 4 },
        Symbol { text: "😅", glyph: "😅", name_en: "Sweat smile", name_zh: "苦笑", category: 0 },
        Symbol { text: "🥳", glyph: "🥳", name_en: "Partying face", name_zh: "派对脸", category: 0 },
        Symbol { text: "👋", glyph: "👋", name_en: "Wave", name_zh: "挥手", category: 1 },
    ]
}

fn collect_grid_items(sp: const SymbolPicker&, groups: const GroupDef[:], query: const u8[:]) -> Symbol[>..] {
    let q = kui::emoji_trim_query(query);
    var out: Symbol[>..] = [];
    if sp.custom_mode {
        if q.len == 0 {
            out.resize(sp.custom_items.len, Symbol { text: "" });
            var i: i64 = 0;
            while i < sp.custom_items.len {
                out[i] = sp.custom_items[i];
                i += 1;
            }
            return out;
        }
        // 3-tier ranked case-insensitive search over full custom host dataset
        var t0: Symbol[>..] = [];
        var t1: Symbol[>..] = [];
        var t2: Symbol[>..] = [];
        var i: i64 = 0;
        while i < sp.custom_items.len {
            let sym = sp.custom_items[i];
            let en = if sym.name_en.len > 0 { sym.name_en } else { sym.name };
            let zh = if sym.name_zh.len > 0 { sym.name_zh } else { sym.name };
            if sym.text == q || kui::emoji_starts_with_ci(en, q) || kui::emoji_starts_with_ci(zh, q) {
                t0.push(sym);
            } else if kui::emoji_word_starts_with_ci(en, q) {
                t1.push(sym);
            } else if kui::emoji_contains_ci(en, q) || kui::emoji_contains_ci(zh, q) {
                t2.push(sym);
            }
            i += 1;
        }
        var k: i64 = 0;
        while k < t0.len { out.push(t0[k]); k += 1; }
        k = 0;
        while k < t1.len { out.push(t1[k]); k += 1; }
        k = 0;
        while k < t2.len { out.push(t2[k]); k += 1; }
        return out;
    }

    if q.len > 0 {
        let hits = kui::search_emojis(q, -1, 0);
        out.resize(hits.len, Symbol { text: "" });
        var i: i64 = 0;
        while i < hits.len {
            let h = hits[i];
            out[i] = Symbol {
                text: h.glyph,
                glyph: h.glyph,
                name: h.name_en,
                name_en: h.name_en,
                name_zh: h.name_zh,
                category: h.group,
                tones: h.tones,
            };
            i += 1;
        }
        return out;
    }

    if sp.cat == 0 {
        if sp.prefs.recents.len > 0 {
            var ri: i64 = 0;
            while ri < sp.prefs.recents.len {
                let entry, ok = kui::emoji_find_by_glyph(sp.prefs.recents[ri]);
                if ok {
                    out.push(Symbol {
                        text: entry.glyph,
                        glyph: entry.glyph,
                        name: entry.name_en,
                        name_en: entry.name_en,
                        name_zh: entry.name_zh,
                        category: entry.group,
                        tones: entry.tones,
                    });
                }
                ri += 1;
            }
            if out.len > 0 { return out; }
        }
        let pop = popular_symbols();
        out.resize(18, Symbol { text: "" });
        var pi: i64 = 0;
        while pi < 18 {
            out[pi] = pop[pi];
            pi += 1;
        }
        return out;
    }

    let c_idx = max(1, min(9, sp.cat));
    let hits = kui::search_emojis("", groups[c_idx].catalog_group, 0);
    out.resize(hits.len, Symbol { text: "" });
    var i: i64 = 0;
    while i < hits.len {
        let h = hits[i];
        out[i] = Symbol {
            text: h.glyph,
            glyph: h.glyph,
            name: h.name_en,
            name_en: h.name_en,
            name_zh: h.name_zh,
            category: h.group,
            tones: h.tones,
        };
        i += 1;
    }
    out
}

fn has_shift_in_events(ui: const kui_ui::Ui&) -> bool {
    var i: i64 = 0;
    while i < ui.events.len {
        if ui.events[i].shift { return true; }
        i += 1;
    }
    false
}

// Render trigger button AND floating FormReveal popup (returns trigger_el, popup_el, picked_event).
fn render_parts(
    sp: SymbolPicker&,
    ui: kui_ui::Ui&,
    parent_origin: kgpui::Point = kgpui::Point { x: -1000000.0, y: -1000000.0 },
) -> kui_ui::El, kui_ui::El, SymbolPicked {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let base = kui_ui::eid_hash(sp.id_str);
    let trig_id = kui_ui::eid_child(base, "open");
    let search_id = kui_ui::eid_child(base, "search");
    let grid_id = kui_ui::eid_child(base, "grid");
    let tone_btn_id = kui_ui::eid_child(base, "tones");

    if sp.search_ed.id == 0 {
        sp.search_ed = kui::editor_new(str(sp.id_str, "-search"), kui::InputMode.Search, "Search emoji");
        sp.search_ed.id = search_id;
    }
    if sp.reveal.panel_id == 0 {
        sp.reveal = kui::with_above(kui::form_reveal_new(sp.open, kui_ui::eid_child(base, "popup")));
    }
    sp.reveal.prefer_above(true);
    sp.reveal.bind_anchor(trig_id);
    sp.search_ed.placeholder = kui::tr(ui, "Search emoji", "搜索表情");

    let groups: GroupDef[10] = [
        GroupDef { en: "Popular", zh: "热门", icon: kui::Glyph.Clock, catalog_group: -1 },
        GroupDef { en: "Smileys and emotion", zh: "表情与情感", icon: kui::Glyph.SmilePlus, catalog_group: 0 },
        GroupDef { en: "People and body", zh: "人物与身体", icon: kui::Glyph.User, catalog_group: 1 },
        GroupDef { en: "Animals and nature", zh: "动物与自然", icon: kui::Glyph.Sun, catalog_group: 2 },
        GroupDef { en: "Food and drink", zh: "食物与饮品", icon: kui::Glyph.Heart, catalog_group: 3 },
        GroupDef { en: "Travel and places", zh: "旅行与地点", icon: kui::Glyph.Rocket, catalog_group: 4 },
        GroupDef { en: "Activities", zh: "活动", icon: kui::Glyph.Celebrate, catalog_group: 5 },
        GroupDef { en: "Objects", zh: "物品", icon: kui::Glyph.Bulb, catalog_group: 6 },
        GroupDef { en: "Symbols", zh: "符号", icon: kui::Glyph.HelpCircle, catalog_group: 7 },
        GroupDef { en: "Flags", zh: "旗帜", icon: kui::Glyph.Globe, catalog_group: 8 },
    ];

    let tones: ToneDef[6] = [
        ToneDef { en: "Default tone", zh: "默认肤色", color_hex: 0xedba4c, hand: "✋" },
        ToneDef { en: "Light", zh: "浅色", color_hex: 0xf2d7bf, hand: "✋🏻" },
        ToneDef { en: "Medium-light", zh: "较浅", color_hex: 0xdec3a6, hand: "✋🏼" },
        ToneDef { en: "Medium", zh: "中等", color_hex: 0xbd9275, hand: "✋🏽" },
        ToneDef { en: "Medium-dark", zh: "较深", color_hex: 0x936848, hand: "✋🏾" },
        ToneDef { en: "Dark", zh: "深色", color_hex: 0x654631, hand: "✋🏿" },
    ];

    let avail_w = max(120.0, ui.viewport_w - 16.0);
    let pop_w: f32 = min(352.0, avail_w);
    let cols: i64 = max(3, floor((pop_w - 18.0) / 36.0) as i64);

    var picked = SymbolPicked {};
    let was_open = sp.open;

    // 1. Trigger toggle & outside-click dismiss
    if ui.was_clicked(trig_id) {
        sp.open = !sp.open;
        sp.tone_open = false;
        if sp.open {
            sp.cat_init = false;
            sp.active_idx = 0;
            ui.set_focus(sp.search_ed.id, ui.click_from_keyboard);
        }
    } else if sp.open {
        let tb = ui.bounds_of(trig_id);
        let pb = ui.bounds_of(sp.reveal.panel_id);
        let has_b = (tb.size.width > 0.0 || tb.size.height > 0.0) || (pb.size.width > 0.0 || pb.size.height > 0.0);
        if has_b && ui.mouse_down_outside2(tb, pb) {
            sp.open = false;
            sp.tone_open = false;
        }
    }

    // 2. Tone bar & category tab interactions when open
    if sp.open {
        if sp.allow_tones {
            if sp.tone_open {
                var ti: i64 = 0;
                while ti < 6 {
                    let tid = kui_ui::eid_index(kui_ui::eid_child(base, "tone"), ti);
                    if ui.was_clicked(tid) {
                        sp.prefs.tone = ti;
                        sp.tone_open = false;
                        break;
                    }
                    ti += 1;
                }
            } else if ui.was_clicked(tone_btn_id) {
                sp.tone_open = true;
            }
        }

        if !sp.custom_mode {
            var gi: i64 = 0;
            while gi < 10 {
                let gid = kui_ui::eid_index(kui_ui::eid_child(base, "tab"), gi);
                if ui.was_clicked(gid) {
                    sp.cat = gi;
                    sp.active_idx = 0;
                    sp.search_ed.set_text("");
                    let gs .= ui.state_of(grid_id);
                    gs.scroll_y = 0.0;
                    break;
                }
                gi += 1;
            }
        }
    }

    // 3. Escape handling (tone bar -> clear search query -> close picker & refocus trigger)
    var esc_handled = false;
    if sp.open && ui.key_pressed_named("Escape") {
        esc_handled = true;
        if sp.tone_open {
            sp.tone_open = false;
        } else if sp.search_ed.text_value().len > 0 {
            sp.search_ed.set_text("");
            sp.active_idx = 0;
        } else {
            sp.open = false;
            ui.set_focus(trig_id, true);
        }
    }

    // 4. Tone-bar keyboard navigation when open
    var tone_key_handled = false;
    if sp.open && sp.tone_open && !esc_handled {
        if ui.key_pressed_named("Left") {
            sp.prefs.tone = (sp.prefs.tone + 5) % 6;
            tone_key_handled = true;
        } else if ui.key_pressed_named("Right") {
            sp.prefs.tone = (sp.prefs.tone + 1) % 6;
            tone_key_handled = true;
        } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") {
            sp.tone_open = false;
            tone_key_handled = true;
        }
    }

    // 5. Type-to-search from grid focus & Search editor input (NEVER per-frame set_text!)
    if sp.open && !esc_handled && !tone_key_handled {
        if ui.is_focused(grid_id) {
            var has_text = false;
            var ei: i64 = 0;
            while ei < ui.events.len {
                if ui.events[ei].kind == kui_ui::UiEventKind.TextInput { has_text = true; break; }
                ei += 1;
            }
            if has_text {
                ui.set_focus(sp.search_ed.id, true);
            }
        }
        let sed_ev = sp.search_ed.handle_input(ui);
        if sed_ev == kui::EditEvent.Changed {
            sp.active_idx = 0;
            let gs .= ui.state_of(grid_id);
            gs.scroll_y = 0.0;
        }
    }

    let query = sp.search_ed.text_value();
    let trimmed_q = kui::emoji_trim_query(query);
    let querying = trimmed_q.len > 0;
    let grid_items = collect_grid_items(sp, groups, query);
    if grid_items.len == 0 {
        sp.active_idx = 0;
    } else if sp.active_idx >= grid_items.len {
        sp.active_idx = grid_items.len - 1;
    } else if sp.active_idx < 0 {
        sp.active_idx = 0;
    }

    let shift_held = has_shift_in_events(ui);

    // 6. Keyboard grid navigation & Enter/Space/Shift+Enter pick
    var pick_idx: i64 = -1;
    var pick_from_key = false;
    if sp.open && !esc_handled && !tone_key_handled && grid_items.len > 0 {
        let on_grid = ui.is_focused(grid_id);
        let on_search = ui.is_focused(sp.search_ed.id);
        if on_grid || on_search {
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(ev);
                    if k == "Down" {
                        if on_search {
                            ui.set_focus(grid_id, true);
                        } else {
                            sp.active_idx = min(grid_items.len - 1, sp.active_idx + cols);
                        }
                    } else if k == "Up" {
                        if on_grid {
                            if sp.active_idx < cols {
                                ui.set_focus(sp.search_ed.id, true);
                            } else {
                                sp.active_idx -= cols;
                            }
                        }
                    } else if on_grid && k == "Left" {
                        sp.active_idx = max(0, sp.active_idx - 1);
                    } else if on_grid && k == "Right" {
                        sp.active_idx = min(grid_items.len - 1, sp.active_idx + 1);
                    } else if on_grid && k == "Home" {
                        sp.active_idx = 0;
                    } else if on_grid && k == "End" {
                        sp.active_idx = grid_items.len - 1;
                    } else if k == "Return" || k == "Enter" || (on_grid && (k == "Space" || k == " ")) {
                        pick_idx = sp.active_idx;
                        pick_from_key = true;
                        break;
                    }
                }
                ei += 1;
            }
        }
        // Keep active row scrolled into view
        let active_row = sp.active_idx / cols;
        let row_top: f32 = active_row * 36.0;
        let row_bot: f32 = row_top + 36.0;
        let gs .= ui.state_of(grid_id);
        if row_top < gs.scroll_y { gs.scroll_y = row_top; }
        else if row_bot > gs.scroll_y + 216.0 { gs.scroll_y = row_bot - 216.0; }
    }

    // 7. Pointer hover/press/click on visible grid cells
    sp.hovered_idx = -1;
    var cur_pressed: i64 = -1;
    let total_rows = if grid_items.len == 0 { 0 } else { (grid_items.len + cols - 1) / cols };
    let scroll_y = max(0.0, ui.state_of(grid_id).scroll_y);
    let first_row = max(0, (floor(scroll_y / 36.0) as i64) - 2);
    let last_row = min(total_rows, first_row + 12);
    let vis_start = first_row * cols;
    let vis_end = min(grid_items.len, last_row * cols);

    if sp.open && was_open {
        var vi = vis_start;
        while vi < vis_end {
            let cid = kui_ui::eid_index(kui_ui::eid_child(base, "ecell"), vi);
            if ui.is_hovered(cid) { sp.hovered_idx = vi; }
            if ui.is_pressed(cid) { cur_pressed = vi; }
            if ui.was_clicked(cid) {
                pick_idx = vi;
                break;
            }
            vi += 1;
        }
    }

    if pick_idx >= 0 && pick_idx < grid_items.len {
        let sym = grid_items[pick_idx];
        let toned = symbol_display_glyph(sym, sp.prefs.tone, sp.allow_tones);
        let sname = symbol_display_name(sym, zh);
        copy_sym_text(picked.text, toned);
        copy_sym_name(picked.name, sname);
        picked.picked = true;
        picked.keep_open = shift_held;
        if !sp.custom_mode {
            record_recent(sp.prefs, sym.text);
        }
        if !shift_held {
            sp.open = false;
            sp.tone_open = false;
            if pick_from_key { ui.set_focus(trig_id, true); }
        }
    }

    // 8. Springs & animations (honors disabled_motion() || ui.reduced_motion)
    let pop_t = sp.reveal.sample(ui, sp.open, 0.26, 0.14);

    let tab_w: f32 = (pop_w - 18.0) / 10.0;
    let marker_w: f32 = min(18.0, max(6.0, tab_w - 6.0));
    let target_mx: f32 = tab_w * sp.cat + (tab_w - marker_w) * 0.5;
    if !sp.cat_init {
        sp.cat_slide.reset(target_mx);
        sp.cat_init = true;
    } else {
        sp.cat_slide.duration(target_mx, 0.30, rm);
    }
    let disp_mx, cat_moving = sp.cat_slide.value(rm);

    sp.tone_slide.duration(if sp.tone_open { 1.0 } else { 0.0 }, 0.24, rm);
    let tone_t_raw, tone_moving = sp.tone_slide.value(rm);
    let tone_t = kui_ui::clamp01(tone_t_raw);

    if cur_pressed >= 0 {
        sp.pressed_idx = cur_pressed;
        sp.press_slide.duration(1.0, 0.12, rm);
    } else {
        sp.press_slide.duration(0.0, 0.22, rm);
    }
    let press_v, press_moving = sp.press_slide.value(rm);
    let press_zoom = kui_ui::clamp01(press_v);
    if press_zoom <= 0.001 && cur_pressed < 0 { sp.pressed_idx = -1; }

    let preview_idx = if sp.hovered_idx >= 0 { sp.hovered_idx } else if sp.active_idx < grid_items.len { sp.active_idx } else { -1 };
    if preview_idx >= 0 && preview_idx < grid_items.len {
        let pg = symbol_display_glyph(grid_items[preview_idx], sp.prefs.tone, sp.allow_tones);
        if sp.preview_last != pg {
            copy_sym_text(sp.preview_last, pg);
            sp.preview_clock.restart(rm);
        }
    }
    let prev_elapsed, prev_active = sp.preview_clock.time(0.24, rm);
    let prev_scale: f32 = 0.80 + 0.20 * kui_ui::ease(prev_elapsed / 0.24);

    if cat_moving || tone_moving || press_moving || prev_active {
        ui.request_animation_frame();
    }

    // 9. Trigger button (36x36, 16px Glyph.SmilePlus in p.secondary)
    let trigger_btn = kui::face(ui, "", kui::tr(ui, "Choose emoji", "选择表情"), 36.0, r, kui::Tone.Clear)
        .id_u64(trig_id)
        .expanded(sp.open)
        .w(36.0)
        .bg(if sp.open { p.hover } else { kgpui::transparent_black() })
        .hover_bg(p.hover)
        .child(kui::glyph_icon(ui, kui::Glyph.SmilePlus, 16.0, p.secondary));

    // 10. Floating FormReveal popup above trigger
    var popup_el = kui_ui::div(ui);
    if sp.open || pop_t > 0.0 {
        var tone_bar = kui_ui::div(ui)
            .flex_none()
            .h(32.0)
            .w(28.0 + 128.0 * tone_t)
            .overflow_hidden()
            .flex_row()
            .items_center()
            .justify_end()
            .gap(0.0);
        if sp.allow_tones {
            if sp.tone_open || tone_t > 0.15 {
                var ti: i64 = 0;
                while ti < 6 {
                    let tid = kui_ui::eid_index(kui_ui::eid_child(base, "tone"), ti);
                    var dot = kui_ui::div(ui)
                        .size(17.0)
                        .rounded_full()
                        .bg(kui_ui::rgb(tones[ti].color_hex));
                    if ti == sp.prefs.tone { dot = dot.border_2().border_color(p.ink); }
                    tone_bar = tone_bar.child(
                        kui_ui::div(ui)
                            .id_u64(tid)
                            .role(kgpui::Role.Button)
                            .aria_label(kui::tr(ui, tones[ti].en, tones[ti].zh))
                            .tab_index(0)
                            .size(26.0)
                            .flex_none()
                            .rounded(r)
                            .hover_bg(p.hover)
                            .cursor_pointer()
                            .focus_ring(p.focus)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(dot)
                    );
                    ti += 1;
                }
            } else {
                tone_bar = tone_bar.child(
                    kui_ui::div(ui)
                        .id_u64(tone_btn_id)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Skin tone", "肤色"))
                        .tab_index(0)
                        .size(28.0)
                        .flex_none()
                        .rounded(r)
                        .hover_bg(p.hover)
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui_ui::text_el(ui, tones[max(0, min(5, sp.prefs.tone))].hand).text_size(17.0))
                );
            }
        }

        let search_input = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .h(32.0)
            .px_pad(8.0)
            .rounded(r)
            .bg(p.stage)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(kui::glyph_icon(ui, kui::Glyph.Search, 15.0, p.faint))
            .child(
                kui::input_line(
                    ui,
                    sp.search_ed,
                    sp.search_ed.placeholder,
                    14.0,
                    32.0,
                    p.ink,
                    p.faint,
                    p.focus.opacity(0.22),
                ).aria_label(sp.search_ed.placeholder)
            );

        var search_row = kui::form_row(ui, 6.0)
            .w_full()
            .child(search_input);
        if sp.allow_tones {
            search_row = search_row.child(tone_bar);
        }

        let section_lbl = if querying {
            kui::tr(ui, "Search results", "搜索结果")
        } else if sp.custom_mode {
            kui::tr(ui, "Symbols", "符号")
        } else if sp.cat == 0 && sp.prefs.recents.len > 0 {
            kui::tr(ui, "Recently used", "最近使用")
        } else {
            kui::tr(ui, groups[max(0, min(9, sp.cat))].en, groups[max(0, min(9, sp.cat))].zh)
        };

        var grid_scroll = kui_ui::div(ui)
            .id_u64(grid_id)
            .role(kgpui::Role.Grid)
            .aria_label(section_lbl)
            .tab_index(0)
            .w_full()
            .h(216.0)
            .overflow_y_scroll()
            .flex_col()
            .gap(0.0);

        if grid_items.len == 0 {
            grid_scroll = grid_scroll.child(
                kui_ui::div(ui)
                    .w_full()
                    .h(120.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "No matching emoji", "没有匹配表情")).text_size(13.0).text_color(p.faint))
            );
        } else {
            if first_row > 0 {
                grid_scroll = grid_scroll.child(kui_ui::div(ui).w_full().h(first_row * 36.0).flex_none());
            }
            let cell_w: f32 = (pop_w - 18.0) / cols;
            var r_i = first_row;
            while r_i < last_row {
                var row = kui_ui::div(ui).w_full().h(36.0).flex_none().flex_row().items_center();
                var c_i: i64 = 0;
                while c_i < cols {
                    let idx = r_i * cols + c_i;
                    if idx >= grid_items.len { break; }
                    let sym = grid_items[idx];
                    let cid = kui_ui::eid_index(kui_ui::eid_child(base, "ecell"), idx);
                    let disp_g = symbol_display_glyph(sym, sp.prefs.tone, sp.allow_tones);
                    let sym_name = symbol_display_name(sym, zh);
                    let is_act = idx == sp.active_idx && ui.is_focus_visible(grid_id);
                    let g_sz: f32 = if idx == sp.pressed_idx { 22.0 - 2.5 * press_zoom } else { 22.0 };
                    var cell = kui_ui::div(ui)
                        .id_u64(cid)
                        .role(kgpui::Role.GridCell)
                        .aria_label(sym_name)
                        .selected(idx == sp.active_idx)
                        .w(cell_w)
                        .h(36.0)
                        .flex_none()
                        .rounded(r)
                        .hover_bg(p.hover)
                        .cursor_pointer()
                        .flex_row()
                        .items_center()
                        .justify_center();
                    if is_act { cell = cell.bg(p.hover).border_1().border_color(p.faint); }
                    if sym.has_glyph_icon {
                        cell = cell.child(kui::glyph_icon(ui, sym.icon_glyph, g_sz - 4.0, p.ink));
                    } else {
                        cell = cell.child(kui_ui::text_el(ui, disp_g).text_size(g_sz));
                    }
                    row = row.child(cell);
                    c_i += 1;
                }
                grid_scroll = grid_scroll.child(row);
                r_i += 1;
            }
            if last_row < total_rows {
                grid_scroll = grid_scroll.child(kui_ui::div(ui).w_full().h((total_rows - last_row) * 36.0).flex_none());
            }
        }

        let grid_section = kui::form_col(ui, 4.0)
            .w_full()
            .child(kui_ui::text_el(ui, section_lbl).text_size(12.0).font_medium().text_color(p.faint))
            .child(grid_scroll);

        var footer = kui_ui::div(ui)
            .w_full()
            .h(36.0)
            .pt(4.0)
            .border_t_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .gap(8.0);
        if preview_idx >= 0 && preview_idx < grid_items.len {
            let sym = grid_items[preview_idx];
            let disp_g = symbol_display_glyph(sym, sp.prefs.tone, sp.allow_tones);
            footer = footer
                .child(kui_ui::text_el(ui, disp_g).text_size(20.0 * prev_scale))
                .child(kui_ui::text_el(ui, symbol_display_name(sym, zh)).text_size(12.0).text_color(p.secondary).truncate());
        } else {
            footer = footer
                .child(kui_ui::text_el(ui, "👋").text_size(16.0).opacity(0.5))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Pick an emoji", "选择一个表情")).text_size(12.0).text_color(p.faint));
        }

        var palette = kui::form_panel(ui)
            .role(kgpui::Role.Dialog)
            .aria_label(kui::tr(ui, "Emoji picker", "表情选择器"))
            .w_full()
            .shadow_lg()
            .gap(6.0)
            .child(search_row);

        if !sp.custom_mode {
            var tabs = kui_ui::div(ui)
                .relative()
                .w_full()
                .h(36.0)
                .flex_row()
                .items_center();
            var gi: i64 = 0;
            while gi < 10 {
                let gid = kui_ui::eid_index(kui_ui::eid_child(base, "tab"), gi);
                let is_sel = !querying && gi == sp.cat;
                tabs = tabs.child(
                    kui_ui::div(ui)
                        .id_u64(gid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, groups[gi].en, groups[gi].zh))
                        .selected(is_sel)
                        .tab_index(0)
                        .w(tab_w)
                        .h(36.0)
                        .flex_none()
                        .rounded(r)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .hover_bg(p.hover)
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui::glyph_icon(ui, groups[gi].icon, 16.0, if is_sel { p.ink } else { p.faint }))
                );
                gi += 1;
            }
            if !querying {
                tabs = tabs.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(disp_mx)
                        .bottom(0.0)
                        .w(marker_w)
                        .h(2.0)
                        .bg(p.ink)
                );
            }
            palette = palette.child(tabs);
        }

        palette = palette
            .child(grid_section)
            .child(footer);

        popup_el = kui::form_reveal_popup(sp.reveal, ui, palette, pop_t, sp.open, pop_w, 344.0, 6.0, parent_origin);
    }

    return trigger_btn, popup_el, picked;
}

// Standalone reusable render (wraps trigger and floating overlay popup in one relative host).
fn render(sp: SymbolPicker&, ui: kui_ui::Ui&) -> kui_ui::El, SymbolPicked {
    let base = kui_ui::eid_hash(sp.id_str);
    let rb = ui.bounds_of(base);
    let p_origin = if rb.size.width > 0.0 || rb.size.height > 0.0 {
        rb.origin
    } else {
        kgpui::Point { x: -1000000.0, y: -1000000.0 }
    };
    let trig, pop, ev = render_parts(sp, ui, p_origin);
    var host = kui_ui::div(ui).id_u64(base).relative().flex_none().child(trig);
    if sp.open || sp.reveal.alpha > 0.0 {
        host = host.child(pop);
    }
    return host, ev;
}

struct EmojiDemoState {
    picker: SymbolPicker = SymbolPicker { id_str: "kui-emoji-picker", .. },
    composer: kui::Editor = kui::Editor { id: 0, .. },
    sent: u8[..256][..3] = [],
}

var emoji_demos: EmojiDemoState[24] = [EmojiDemoState {}; 24];

fn is_blank_str(s: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < s.len {
        let b = s[i];
        if b != ' ' && b != '\t' && b != '\n' && b != '\r' { return false; }
        i += 1;
    }
    true
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let slot = max(0, min(23, ui.preview_slot));
    let st .= emoji_demos[slot];

    let chat_id = kui_ui::eid_hash("kui-emoji-chat");
    let send_id = kui_ui::eid_child(chat_id, "send");

    if ui.begin_demo("demo:emoji-picker:session", true) {
        st.picker = standard("kui-emoji-picker");
        st.composer = kui::editor_new("kui-emoji-composer", kui::InputMode.Single, kui::tr(ui, "Message", "消息"));
        st.composer.set_text(kui::tr(ui, "Looks great, ship it ", "看起来不错，发布吧 "));
        st.sent.resize(0);
    }
    st.composer.placeholder = kui::tr(ui, "Message", "消息");

    let cb = ui.bounds_of(chat_id);
    let p_origin = if cb.size.width > 0.0 || cb.size.height > 0.0 {
        cb.origin
    } else {
        kgpui::Point { x: -1000000.0, y: -1000000.0 }
    };

    let trigger_btn, popup_el, picked = render_parts(st.picker, ui, p_origin);
    if picked.picked {
        st.composer.insert_text(picked.text);
        if !picked.keep_open {
            ui.set_focus(st.composer.id, false);
        }
    }

    let comp_ev = st.composer.handle_input(ui);
    let draft_empty = is_blank_str(st.composer.text_value());
    if !draft_empty && (ui.was_clicked(send_id) || comp_ev == kui::EditEvent.Submitted) {
        var msg: u8[..256] = [];
        msg.append(st.composer.text_value());
        if st.sent.len >= 3 {
            st.sent[0] = st.sent[1];
            st.sent[1] = st.sent[2];
            st.sent[2] = msg;
        } else {
            st.sent.push(msg);
        }
        st.composer.set_text("");
    }

    let draft_empty_after = is_blank_str(st.composer.text_value());
    let chat_w: f32 = min(478.0, max(1.0, ui.viewport_w - 16.0));

    var chat = kui_ui::div(ui)
        .id_u64(chat_id)
        .relative()
        .w(chat_w)
        .max_w(max(1.0, ui.viewport_w))
        .p(12.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .px_pad(4.0).flex_row().items_start().gap(12.0)
                .child(kui_ui::div(ui).size(28.0).flex_none().rounded_full().bg_gradient(kui_ui::rgb(0xe94da8), kui_ui::rgb(0xa1c783), 0.44))
                .child(
                    kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(2.0)
                        .child(kui_ui::text_el(ui, "Jordan Reyes").text_size(14.0).font_semibold().text_color(p.ink))
                        .child(
                            kui_ui::text_el(
                                ui,
                                kui::tr(
                                    ui,
                                    "Launch checklist is green. Shipping the pricing page at 3pm unless anyone objects.",
                                    "发布清单已完成。如果没有异议，定价页面将在三点上线。",
                                )
                            ).text_size(13.5).line_height(19.0).text_color(p.secondary)
                        )
                )
        )
        .child(
            kui_ui::div(ui)
                .px_pad(4.0).flex_row().items_start().gap(12.0)
                .child(kui_ui::div(ui).size(28.0).flex_none().rounded_full().bg_gradient(kui_ui::rgb(0x9475c9), kui_ui::rgb(0x8fda67), 0.44))
                .child(
                    kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(2.0)
                        .child(kui_ui::text_el(ui, "Chloe Nguyen").text_size(14.0).font_semibold().text_color(p.ink))
                        .child(
                            kui_ui::text_el(
                                ui,
                                kui::tr(ui, "Copy is final and the screenshots are swapped in.", "文案已定稿，截图已更新。")
                            ).text_size(13.5).line_height(19.0).text_color(p.secondary)
                        )
                )
        );

    var si: i64 = 0;
    while si < st.sent.len {
        if st.sent[si].len > 0 {
            chat = chat.child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::div(ui)
                            .px_pad(10.0)
                            .py_pad(5.0)
                            .rounded(r)
                            .bg(p.stage)
                            .child(kui_ui::text_el(ui, st.sent[si]).text_size(13.5).text_color(p.ink))
                    )
            );
        }
        si += 1;
    }

    let send_btn = kui_ui::div(ui)
        .id_u64(send_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Send message", "发送消息"))
        .tab_index(if draft_empty_after { -1 } else { 0 })
        .disabled(draft_empty_after)
        .size(36.0)
        .flex_none()
        .rounded(r)
        .bg(if draft_empty_after { p.stage } else { p.bright })
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::glyph_icon(ui, kui::Glyph.ArrowUp, 16.0, if draft_empty_after { p.faint } else { p.inverse }));

    let comp_box = kui_ui::div(ui)
        .w_full()
        .min_h(34.0)
        .px_pad(6.0)
        .flex_row()
        .items_center()
        .child(
            kui::input_line(
                ui,
                st.composer,
                st.composer.placeholder,
                14.0,
                34.0,
                p.ink,
                p.faint,
                p.focus.opacity(0.22),
            ).aria_label(st.composer.placeholder)
        );

    let composer = kui_ui::div(ui)
        .w_full()
        .p(10.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(8.0)
        .child(comp_box)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(trigger_btn)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Shift picks several", "按住 Shift 可连续选择"))
                        .text_size(12.0)
                        .text_color(p.faint)
                        .flex_1()
                        .min_w_0()
                )
                .child(send_btn)
        );

    chat = chat.child(composer);
    if st.picker.open || st.picker.reveal.alpha > 0.0 {
        chat = chat.child(popup_el);
    }
    chat
}
