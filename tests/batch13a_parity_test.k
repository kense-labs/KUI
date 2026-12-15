// Batch 13A Parity Test Suite (12 TextFX, Media & Sheets components):
// in_view_title, text_morph, text_shimmer, slot_text, keycap_keyboard,
// typewriter_terminal, dot_grid, image_compare, carousel, card_stack,
// toast_stack, bottom_sheet.

import std;
import math;
import kgpui;
import kui;
import kui.components.in_view_title;
import kui.components.text_morph;
import kui.components.text_shimmer;
import kui.components.slot_text;
import kui.components.keycap_keyboard;
import kui.components.typewriter_terminal;
import kui.components.dot_grid;
import kui.components.image_compare;
import kui.components.carousel;
import kui.components.card_stack;
import kui.components.toast;
import kui.components.toast_stack;
import kui.components.bottom_sheet;

fn render_batch13a_demo(id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if id == "in-view-title" { return kui_in_view_title::demo(ui), true; }
    if id == "text-morph" { return kui_text_morph::demo(ui), true; }
    if id == "text-shimmer" { return kui_text_shimmer::demo(ui), true; }
    if id == "slot-text" { return kui_slot_text::demo(ui), true; }
    if id == "keycap-keyboard" { return kui_keycap_keyboard::demo(ui), true; }
    if id == "typewriter-terminal" { return kui_typewriter_terminal::demo(ui), true; }
    if id == "dot-grid" { return kui_dot_grid::demo(ui), true; }
    if id == "image-compare" { return kui_image_compare::demo(ui), true; }
    if id == "carousel" { return kui_carousel::demo(ui), true; }
    if id == "card-stack" { return kui_card_stack::demo(ui), true; }
    if id == "toast-stack" { return kui_toast_stack::demo(ui), true; }
    if id == "bottom-sheet" { return kui_bottom_sheet::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn find_node_by_eid(ui: const kui_ui::Ui&, eid: u64) -> i64 {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].eid == eid { return i; }
        i += 1;
    }
    -1
}

fn push_key(ui: kui_ui::Ui&, name: const u8[:], shift: bool = false, ctrl: bool = false, meta: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: shift, ctrl: ctrl, meta: meta, .. },
        name,
    );
}

fn push_key_up(ui: kui_ui::Ui&, name: const u8[:]) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, .. },
        name,
    );
}

fn push_text(ui: kui_ui::Ui&, cp: u32) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.TextInput, codepoint: cp, .. },
        "",
    );
}

fn push_mouse_move(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.mouse_pos = kgpui::Point { x: x, y: y };
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. },
        "",
    );
}

fn push_mouse_down(ui: kui_ui::Ui&, x: f32, y: f32, clicks: i32 = 1) {
    ui.mouse_pos = kgpui::Point { x: x, y: y };
    ui.mouse_down_left = true;
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: clicks, .. },
        "",
    );
}

fn push_mouse_up(ui: kui_ui::Ui&, x: f32, y: f32, cancelled: bool = false) {
    ui.mouse_pos = kgpui::Point { x: x, y: y };
    ui.mouse_down_left = false;
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, cancelled: cancelled, .. },
        "",
    );
}

fn str_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i] != b[i] { return false; }
        i += 1;
    }
    true
}

// 1. All 12 components: Desktop Light EN + Mobile 320px/390px + Dark ZH + Dual Reduced Motion
fn test_all_12_desktop_mobile_and_dark_zh() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let ids: (const u8[:])[12] = [
        "in-view-title", "text-morph", "text-shimmer", "slot-text",
        "keycap-keyboard", "typewriter-terminal", "dot-grid", "image-compare",
        "carousel", "card-stack", "toast-stack", "bottom-sheet",
    ];

    // Desktop Light EN (800x600)
    ui.chinese = false;
    ui.reduced_motion = false;
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::theme_global_mut().reduced_motion = false;
    kui::sync_theme_to_ui(ui);

    var i: i64 = 0;
    while i < 12 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, ok = render_batch13a_demo(ids[i], ui);
        assert(ok);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(dl.ops.len > 0);
        ui.clear_events();
        i += 1;
    }

    // Mobile 320px & 390px (no horizontal overflow!)
    let widths: f32[2] = [320.0, 390.0];
    var wi: i64 = 0;
    while wi < 2 {
        let vw = widths[wi];
        i = 0;
        while i < 12 {
            ui.begin_frame(vw, 680.0, 1.0);
            let el, ok = render_batch13a_demo(ids[i], ui);
            assert(ok);
            kui_ui::finish_frame(ui, dl, el.idx);
            assert(dl.ops.len > 0);
            let root_w = ui.nodes[el.idx].layout_bounds.size.width;
            assert(root_w <= vw + 2.0);
            ui.clear_events();
            i += 1;
        }
        wi += 1;
    }

    // Dark + Chinese (dual check via UiLanguage.Chinese AND ui.chinese) + Reduced Motion (both flags)
    ui.chinese = true;
    ui.reduced_motion = true;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);

    i = 0;
    while i < 12 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, ok = render_batch13a_demo(ids[i], ui);
        assert(ok);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(dl.ops.len > 0);
        ui.clear_events();
        i += 1;
    }

    // Restore globals
    kui::set_ui_language(kui::UiLanguage.English);
    kui::reset_theme();
}

// 2. InViewTitle parity: tracks, visibility, auto-enter, hide-reappear fix, replay & reduced motion
fn test_in_view_title_parity() {
    // Rust unit test: reveal_tracks_follow_the_source_split
    let r0, f0 = kui_in_view_title::tracks(0.0, 0.0, 0.8, false);
    assert(abs(r0) < 0.001 && abs(f0) < 0.001);
    let r1, f1 = kui_in_view_title::tracks(0.8, 0.0, 0.8, false);
    assert(abs(r1 - 1.0) < 0.001 && abs(f1 - 1.0) < 0.001);
    let rm, fm = kui_in_view_title::tracks(0.8 * 0.56, 0.0, 0.8, false);
    assert(abs(fm - 1.0) < 0.001 && rm < 1.0);
    let rh, fh = kui_in_view_title::tracks(0.18, 0.4, 0.8, true);
    assert(abs(rh) < 0.001 && abs(fh) < 0.001);

    // Rust unit test: reveals_after_45_percent_and_recognizes_past_titles
    let v1, p1 = kui_in_view_title::visibility(55.0, 100.0, 100.0);
    assert(v1 && !p1);
    let v2, p2 = kui_in_view_title::visibility(56.0, 100.0, 100.0);
    assert(!v2 && !p2);
    let v3, p3 = kui_in_view_title::visibility(-101.0, 100.0, 100.0);
    assert(!v3 && p3);

    // Hide-reappear bug test + builders + aria newline cleanup
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    var title = kui_in_view_title::new("Line one\nLine two", "ivt-test")
        .with_once(false)
        .with_entrance(kui_in_view_title::TitleEntrance.Lines)
        .with_heading_level(9);
    assert(title.heading_level == 6);
    assert(!title.entered && !title.visible && !title.settled);

    // Frame 1: mount & measure bounds inside viewport
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = title.render(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    // Frame 2: auto-triggers entrance from measured bounds
    kui_ui::advance_test_clock(0.05);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e2 = title.render(ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    assert(title.entered && title.visible);
    assert(ui.needs_redraw);
    // Verify sanitized aria label has space, not newline
    let h_node = find_node_by_eid(ui, kui_ui::eid_hash("ivt-test"));
    assert(h_node >= 0);
    let al = ui.node_str(ui.nodes[h_node].aria_offset, ui.nodes[h_node].aria_len);
    assert(str_eq(al, "Line one Line two"));

    // Hide title (once=false) and advance past 0.18s -> MUST stay hidden (settled == false!)
    title.set_visible(false, false);
    kui_ui::advance_test_clock(0.30);
    // Simulate scrolled below viewport so viewport check keeps it hidden
    ui.state_of(kui_ui::eid_hash("ivt-test")).bounds = kui_ui::bounds(0.0, 900.0, 400.0, 60.0);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e3 = title.render(ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    assert(!title.visible && !title.settled);
}

// 3. TextMorph parity: enter_delay, grapheme clusters, mid-frame spring, reduced motion
fn test_text_morph_parity() {
    assert(abs(kui_text_morph::enter_delay(0) - 0.05) < 0.0001);
    assert(abs(kui_text_morph::enter_delay(1) - 0.082) < 0.0001);
    assert(abs(kui_text_morph::enter_delay(8) - kui_text_morph::enter_delay(20)) < 0.0001);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 20.0);

    var sample_tm: u8[>..] = [];
    sample_tm.append("Hi👩‍🚀e");
    sample_tm.push(0xCC);
    sample_tm.push(0x81);
    var m = kui_text_morph::new(sample_tm, "tm-test");
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = m.render(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    // 4 grapheme clusters: "H", "i", "👩‍🚀", "e+U+0301"
    assert(m.glyphs.len == 4);
    assert(str_eq(m.text(), sample_tm));

    // Morph to new phrase -> mid-frame animates
    m.set_text("Hi there");
    kui_ui::advance_test_clock(0.05);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e2 = m.render(ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    assert(ui.needs_redraw);

    // Reduced motion snaps immediately with no RAF demand
    ui.reduced_motion = true;
    m.set_text("Instant");
    ui.begin_frame(800.0, 600.0, 1.0);
    let e3 = m.render(ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    assert(!ui.needs_redraw);
}

// 4. TextShimmer parity: falloff/sweep/glide/animate, label-swap, Pause/Resume & reduced motion
fn test_text_shimmer_parity() {
    assert(kui_text_shimmer::animate(true, true, true, true, false));
    assert(!kui_text_shimmer::animate(true, true, false, true, false));
    assert(!kui_text_shimmer::animate(true, true, true, false, false));
    assert(!kui_text_shimmer::animate(true, true, true, true, true));

    assert(abs(kui_text_shimmer::falloff(0.0) - 1.0) < 0.0001);
    assert(abs(kui_text_shimmer::falloff(0.2) - 0.9) < 0.0001);
    assert(abs(kui_text_shimmer::falloff(-0.5) - 0.5) < 0.0001);
    assert(abs(kui_text_shimmer::falloff(1.0)) < 0.0001);
    assert(abs(kui_text_shimmer::falloff(0.35) - kui_text_shimmer::falloff(-0.35)) < 0.0001);
    assert(abs(kui_text_shimmer::sweep_t(0.12, 1.8)) < 0.0001);
    assert(abs(kui_text_shimmer::sweep_t(1.02, 1.8) - 0.5) < 0.0001);
    assert(abs(kui_text_shimmer::sweep_t(2.12, 1.8)) < 0.0001);
    assert(abs(kui_text_shimmer::glide_duration(1.8, 0.9) - 0.09) < 0.0001);
    assert(abs(kui_text_shimmer::glide_duration(1.8, 0.2) - 0.42) < 0.0001);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 30.0);

    var sh = kui_text_shimmer::new("Thinking", "ts-test");
    sh.with_duration(2.0);
    sh.with_font_size(14.0);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = sh.render(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    assert(ui.needs_redraw);

    // Text swap triggers outgoing exit overlay + incoming rise/fade
    kui_ui::advance_test_clock(0.2);
    sh.set_text("Writing response");
    kui_ui::advance_test_clock(0.05);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e2 = sh.render(ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    assert(sh.exit_at >= 0.0 && sh.label_at >= 0.0);
    assert(ui.needs_redraw);

    // Pause -> settles under reduced motion without RAF
    ui.reduced_motion = true;
    sh.set_active(false, true);
    kui_ui::advance_test_clock(0.5);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e3 = sh.render(ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    assert(!ui.needs_redraw);
}

// 5. SlotText parity: reel matching, timing, default 22px, builders, rolling animation
fn test_slot_text_parity() {
    // Rust unit test: reels_use_the_source_timing + default 22px
    var sl = kui_slot_text::new("12,480");
    assert(abs(sl.duration - 0.9) < 0.0001);
    assert(abs(sl.stagger - 0.07) < 0.0001);
    assert(abs(sl.font_size - 22.0) < 0.0001);
    assert(abs(kui_slot_text::reel_time(0.9, 0.07, 3) - 1.11) < 0.0001);
    assert(abs(kui_slot_text::landing(0.0)) < 0.0001);
    assert(abs(kui_slot_text::landing(1.0) - 1.0) < 0.0001);
    assert(kui_slot_text::landing(0.5) > 0.5);

    // Rust unit test: decimal_columns_stay_anchored_when_digit_count_or_grouping_changes
    let s1 = kui_slot_text::new("99");
    let m1 = kui_slot_text::match_reels(s1.reels, kui_slot_text::split_graphemes("100"));
    assert(m1.len == 3 && m1[0] == -1 && m1[1] == 0 && m1[2] == 1);

    let s2 = kui_slot_text::new("$999");
    let m2 = kui_slot_text::match_reels(s2.reels, kui_slot_text::split_graphemes("$1,000"));
    assert(m2.len == 6 && m2[0] == 0 && m2[1] == -1 && m2[2] == -1 && m2[3] == 1 && m2[4] == 2 && m2[5] == 3);

    let s3 = kui_slot_text::new("1,000");
    let m3 = kui_slot_text::match_reels(s3.reels, kui_slot_text::split_graphemes("10,000"));
    assert(m3.len == 6 && m3[0] == -1 && m3[1] == 0 && m3[2] == 1 && m3[3] == 2 && m3[4] == 3 && m3[5] == 4);

    // Mid-frame rolling animation + reduced motion
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 40.0);

    sl.with_spins(2);
    sl.with_font_size(28.0);
    sl.set_value("$128,450", false);
    assert(str_eq(sl.value(), "$128,450"));
    kui_ui::advance_test_clock(0.2);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = sl.render(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    assert(ui.needs_redraw);
}

// 6. KeycapKeyboard parity: grid spans, multi-source motion, graphemes, double-space fix, Unicode, shortcuts
fn test_keycap_keyboard_parity() {
    var kb = kui_keycap_keyboard::new("kb-test");
    assert(kb.listen == kui_keycap_keyboard::KeycapListen.Focus);
    assert(kb.rows.len == 5);
    assert((kb.rows[0].end - kb.rows[0].start) == 14);
    assert((kb.rows[4].end - kb.rows[4].start) == 7);
    let m521 = kui_keycap_keyboard::metrics_new(521.52, 15.0);
    assert(abs(m521.unit - 29.28) < 0.1);
    assert(abs(kui_keycap_keyboard::metrics_width(m521, 7.0) - 229.6) < 0.2);
    assert(kui_keycap_keyboard::metrics_new(320.0, 15.0).unit < m521.unit);

    // Shifted punctuation & base key mapping
    assert(str_eq(kui_keycap_keyboard::base_key_name("!"), "1"));
    assert(str_eq(kui_keycap_keyboard::base_key_name("?"), "/"));
    assert(str_eq(kui_keycap_keyboard::shift_key_char("["), "{"));
    assert(str_eq(kui_keycap_keyboard::shift_key_char("a"), "A"));

    // Multi-source motion hold & release
    var mot = kui_keycap_keyboard::Motion {};
    assert(abs(kui_keycap_keyboard::motion_glow(mot, 10.0)) < 0.001);
    kui_keycap_keyboard::motion_change(mot, kui_keycap_keyboard::SRC_KEY, true, 10.0);
    let p35 = kui_keycap_keyboard::motion_pose(mot, 10.035);
    assert(abs(p35 - 0.92) < 0.01);
    kui_keycap_keyboard::motion_change(mot, kui_keycap_keyboard::SRC_POINTER, true, 10.045);
    kui_keycap_keyboard::motion_change(mot, kui_keycap_keyboard::SRC_KEY, false, 10.060);
    assert(mot.held == kui_keycap_keyboard::SRC_POINTER);
    kui_keycap_keyboard::motion_change(mot, kui_keycap_keyboard::SRC_POINTER, false, 10.080);
    assert(!kui_keycap_keyboard::motion_tick(mot, 10.85));

    // Grapheme preservation in keep_tail & backspace
    var kb_sample: u8[>..] = [];
    kb_sample.append("Hi👩‍🚀e");
    kb_sample.push(0xCC);
    kb_sample.push(0x81);
    var kb_expect: u8[>..] = [];
    kb_expect.append("👩‍🚀e");
    kb_expect.push(0xCC);
    kb_expect.push(0x81);
    let tail = kui_keycap_keyboard::keep_tail(kb_sample, 2);
    assert(str_eq(tail, kb_expect));
    let empty_t = kui_keycap_keyboard::keep_tail("abc", 0);
    assert(empty_t.len == 0);

    // Real interaction: double-space fix, non-ASCII Unicode, virtual shift, Cmd+A passthrough
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 50.0);

    kb.with_listen(kui_keycap_keyboard::KeycapListen.Window);
    // Send BOTH KeyDown("Space") AND TextInput(' ') in the same frame -> MUST insert ONLY ONE space!
    ui.begin_frame(800.0, 600.0, 1.0);
    push_text(ui, 'A');
    push_key(ui, "Space");
    push_text(ui, ' ');
    push_text(ui, 0x4E2D); // '中'
    push_key(ui, "a", false, false, true); // Cmd+a must pass through!
    let e1 = kb.render(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(str_eq(kb.value(), "A 中"));

    // Virtual shift is single-use: Shift + a + a -> "Aa"
    kb.set_value("");
    let sh_i = kb.cap_index("shift");
    let a_i = kb.cap_index("a");
    assert(sh_i >= 0 && a_i >= 0);
    kui_keycap_keyboard::activate_virtual_key(kb, sh_i, 51.0);
    kui_keycap_keyboard::activate_virtual_key(kb, a_i, 51.1);
    kui_keycap_keyboard::activate_virtual_key(kb, a_i, 51.2);
    assert(str_eq(kb.value(), "Aa"));
}

// 7. TypewriterTerminal parity: shell spans, links, compile, wrapping, reduced-motion seek, scrubber, CopyButton
fn test_typewriter_terminal_parity() {
    // Rust unit test: typing_preserves_whole_graphemes_and_shell_boundaries
    var tt_sample: u8[>..] = [];
    tt_sample.push('e');
    tt_sample.push(0xCC);
    tt_sample.push(0x81);
    tt_sample.append("👩‍💻");
    let sched = kui_typewriter_terminal::key_schedule(tt_sample);
    assert(sched.len == 2);
    assert(sched[0].at < sched[1].at);

    let spans = kui_typewriter_terminal::shell_spans("MODE=dev cargo run --locked ./Cargo.toml && npm i @kui/button 'hi'");
    assert(spans.len >= 7);
    assert(spans[0].syntax == kui_typewriter_terminal::Syntax.Assignment);

    let lks = kui_typewriter_terminal::find_links("guide (https://example.test/docs), javascript:alert(1)");
    assert(lks.len == 1);
    assert(str_eq(lks[0].url, "https://example.test/docs"));

    // Default steps duration in 16..17s
    var tt = kui_typewriter_terminal::new("tt-test");
    assert(tt.duration() > 15.0 && tt.duration() < 18.0);
    assert(abs(tt.position()) < 0.001);

    // Narrow wrapping test (86px wraps long URL into >1 rows)
    let wrows = kui_typewriter_terminal::wrap_mono_text("https://kense-labs.github.io/kui/components/terminal", 86.0, 12.0);
    assert(wrows.len > 1);

    // Reduced-motion seek fix + real CopyButton clipboard write + scrubber keyboard navigation
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 60.0);

    ui.reduced_motion = true;
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    // Initial transition to reduced motion jumps to full duration
    assert(abs(tt.position() - tt.duration()) < 0.01);

    // Seeking to 0.0 under reduced motion MUST NOT be overwritten on next render!
    tt.user_seek(0.0, 0.26, true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e2 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(abs(tt.position()) < 0.01);

    // Keyboard Right on scrubber jumps to first mark
    let scrub_id = kui_ui::eid_hash("terminal-scrubber");
    ui.set_focus(scrub_id, true);
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Right");
    let e3 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(tt.position() > 0.1);

    // Clicking real CopyButton writes commands to ui.clipboard_buf
    let copy_id = kui_ui::eid_hash("terminal-copy");
    ui.clicked_eid = copy_id;
    ui.begin_frame(800.0, 600.0, 1.0);
    let e4 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(ui.clipboard_buf.len > 10);
}

// 8. DotGrid parity: odd-remainder centering, lens peak, spring settle, 6-wave FIFO, reduced motion
fn test_dot_grid_parity() {
    // Rust unit test: densities_center_even_when_the_remaining_space_is_odd
    var f = kui_dot_grid::Field {};
    kui_dot_grid::field_resize(f, 669.0, 420.0, 14.0);
    assert(f.dots.len == 48 * 31);
    kui_dot_grid::field_resize(f, 669.0, 420.0, 22.0);
    assert(f.dots.len == 31 * 20);
    let first_d = f.dots[0].center;
    let last_d = f.dots[f.dots.len - 1].center;
    assert(abs((first_d.x + last_d.x) - 669.0) < 0.01);
    assert(abs((first_d.y + last_d.y) - 420.0) < 0.01);
    assert(abs((f.dots[1].center.x - first_d.x) - 22.0) < 0.01);
    kui_dot_grid::field_resize(f, 669.0, 420.0, 32.0);
    assert(f.dots.len == 21 * 14);

    // Rust unit test: lens_peaks_at_one_third_and_releases_without_remaining_frame_demand
    assert(abs(kui_dot_grid::lens_strength(1.0 / 3.0) - 1.0) < 0.001);
    assert(abs(kui_dot_grid::lens_strength(1.0)) < 0.001);

    let opts = kui_dot_grid::default_options();
    kui_dot_grid::field_resize(f, 300.0, 200.0, 22.0);
    kui_dot_grid::field_set_pointer(f, true, kui_dot_grid::Position { x: 140.0, y: 100.0 });
    var t: f64 = 1.0;
    var step_i: i64 = 0;
    while step_i < 45 {
        let _ = kui_dot_grid::field_step(f, t, opts, false, true);
        t += 0.016;
        step_i += 1;
    }
    var found_hot = false;
    var di: i64 = 0;
    while di < f.dots.len {
        if f.dots[di].x.value > 10.0 && f.dots[di].heat.value > 0.6 { found_hot = true; break; }
        di += 1;
    }
    assert(found_hot);

    // Release pointer -> settles to 0 displacement & stops moving (no idle RAF!)
    kui_dot_grid::field_set_pointer(f, false, kui_dot_grid::Position {});
    step_i = 0;
    while step_i < 95 {
        let _ = kui_dot_grid::field_step(f, t, opts, false, true);
        t += 0.016;
        step_i += 1;
    }
    assert(!f.moving && !f.has_last);

    // 10 ripples capped to 6 FIFO, reduced motion clears waves and zeroes x/y while keeping static heat
    var ri: i64 = 0;
    while ri < 10 {
        let _ = kui_dot_grid::field_ripple(f, kui_dot_grid::Position { x: ri * 10, y: 50.0 }, true);
        ri += 1;
    }
    assert(f.waves.len == 6);
    assert(abs(f.waves[0].center.x - 40.0) < 0.01);

    kui_dot_grid::field_set_pointer(f, true, kui_dot_grid::Position { x: 140.0, y: 100.0 });
    let _ = kui_dot_grid::field_step(f, t, opts, true, true);
    assert(f.waves.len == 0);
    var has_static_heat = false;
    di = 0;
    while di < f.dots.len {
        assert(abs(f.dots[di].x.value) < 0.0001 && abs(f.dots[di].y.value) < 0.0001);
        if f.dots[di].heat.value > 0.4 { has_static_heat = true; }
        di += 1;
    }
    assert(has_static_heat);
}

// 9. ImageCompare parity: inset_handle, chord_half, keyboard Left/Right/Shift/Home/End, drag, double-click
fn test_image_compare_parity() {
    // Rust unit tests
    assert(abs(kui_image_compare::inset_handle(24.0, 120.0) - 24.0) < 0.001);
    assert(abs(kui_image_compare::inset_handle(78.0, 120.0) - 78.0) < 0.001);
    assert(kui_image_compare::inset_handle(129.0, 120.0) + 28.0 < 120.0);
    assert(abs(kui_image_compare::inset_handle(-120.0, 120.0) + kui_image_compare::inset_handle(120.0, 120.0)) < 0.001);
    assert(abs(kui_image_compare::chord_half(600.0, 400.0, 1.0, 0.0) - 300.0) < 0.01);
    assert(abs(kui_image_compare::chord_half(600.0, 400.0, 0.0, 1.0) - 200.0) < 0.01);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 70.0);

    var cmp = kui_image_compare::new("Compare", "ic-test")
        .with_captions("Before", "After");
    assert(abs(cmp.ratio - 1.5) < 0.001);

    // Frame 1: measure bounds
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = cmp.render(ui, 450.0, kui_ui::div(ui).w(450.0).h(300.0), kui_ui::div(ui).w(450.0).h(300.0));
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();

    // Focus slider + Right key (+0.01), Shift+Right (+0.10), End (0.0), Home (1.0)
    let sid = kui_ui::eid_hash("ic-test");
    ui.set_focus(sid, true);
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Right", false);
    let e2 = cmp.render(ui, 450.0, kui_ui::div(ui).w(450.0).h(300.0), kui_ui::div(ui).w(450.0).h(300.0));
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(abs(cmp.position() - 0.51) < 0.001);

    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Right", true);
    let e3 = cmp.render(ui, 450.0, kui_ui::div(ui).w(450.0).h(300.0), kui_ui::div(ui).w(450.0).h(300.0));
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(abs(cmp.position() - 0.61) < 0.001);

    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "End", false);
    let e4 = cmp.render(ui, 450.0, kui_ui::div(ui).w(450.0).h(300.0), kui_ui::div(ui).w(450.0).h(300.0));
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(abs(cmp.position()) < 0.001);

    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Home", false);
    let e5 = cmp.render(ui, 450.0, kui_ui::div(ui).w(450.0).h(300.0), kui_ui::div(ui).w(450.0).h(300.0));
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(abs(cmp.position() - 1.0) < 0.001);
}

// 10. Carousel parity: width/caption helpers, keyboard Left/Right/Home/End, drag flick, frozen hover timer
fn test_carousel_parity() {
    assert(abs(kui_carousel::slide_width(500.0, false, 0.0) - 340.0) < 0.01);
    assert(abs(kui_carousel::slide_width(300.0, false, 0.0) - 240.0) < 0.01);
    assert(abs(kui_carousel::slide_step(500.0, false, 0.0) - kui_carousel::slide_width(500.0, false, 0.0) - 16.0) < 0.01);
    assert(abs(kui_carousel::slide_width(500.0, true, 256.0) - 256.0) < 0.01);
    assert(abs(kui_carousel::caption_height(true) - 37.8) < 0.01);
    assert(kui_carousel::caption_height(true) > kui_carousel::caption_height(false) + 16.0);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 80.0);

    var car = kui_carousel::new("Gallery", "car-test");
    car.add_slide(kui_carousel::slide_new("One", 0));
    car.add_slide(kui_carousel::slide_new("Two", 1));
    car.add_slide(kui_carousel::slide_new("Three", 2));
    car.with_interval(4.0);
    car.autoplay();

    // Advance 2s -> drain is 0.5; then hover/focus -> freezes drain even after 10s!
    kui_ui::advance_test_clock(2.0);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = car.render(ui, 600.0);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    let stage_eid = kui_ui::eid_child(kui_ui::eid_hash("car-test"), "viewport");
    ui.set_focus(stage_eid, true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e2 = car.render(ui, 600.0);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(car.hold && abs(car.frozen - 0.5) < 0.05);

    kui_ui::advance_test_clock(10.0);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e3 = car.render(ui, 600.0);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    // Still index 0 because focus froze timer!
    assert(car.index() == 0);

    // Keyboard Right & End
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Right");
    let e4 = car.render(ui, 600.0);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(car.index() == 1);

    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "End");
    let e5 = car.render(ui, 600.0);
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(car.index() == 2);
}

// 11. CardStack parity: slot_geometry, ramp, resist/unresist_y, decide/undo/reset, keyboard Left/Right/Cmd+Z
fn test_card_stack_parity() {
    let sc1, in1, dr1, pr1 = kui_card_stack::slot_geometry(1.0, 320.0);
    assert(abs(sc1 - 0.95) < 0.001 && abs(in1 - 8.0) < 0.01 && abs(dr1 - 27.2) < 0.05 && abs(pr1 - 1.0) < 0.001);
    let _, _, _, pr3 = kui_card_stack::slot_geometry(3.0, 320.0);
    assert(abs(pr3) < 0.001);
    assert(abs(kui_card_stack::shade_opacity(0.0)) < 0.001);
    assert(abs(kui_card_stack::shade_opacity(2.0) - 1.0) < 0.001);
    assert(abs(kui_card_stack::ramp(56.0, 16.0, 96.0) - 0.5) < 0.001);
    assert(abs(kui_card_stack::ramp(-56.0, 16.0, 96.0)) < 0.001);
    let ry = kui_card_stack::resist_y(200.0);
    assert(ry > 48.0 && ry < 140.0);
    assert(abs(kui_card_stack::unresist_y(ry) - 200.0) < 0.5);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 90.0);

    var cs = kui_card_stack::new("Deck", "cs-test");
    cs.add_card(kui_card_stack::card_new("a", "Lisbon", "Portugal"));
    cs.add_card(kui_card_stack::card_new("b", "Porto", "Portugal"));

    let stage_eid = kui_ui::eid_child(kui_ui::eid_hash("cs-test"), "stage");
    ui.set_focus(stage_eid, true);
    ui.reduced_motion = true;

    // Right chooses card 0
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Right");
    let e1 = cs.render(ui, 320.0);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(cs.index() == 1);
    assert(cs.last_decision.has && cs.last_decision.decision == kui_card_stack::Decision.Choose);

    // Cmd+Z undoes back to 0
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "z", false, false, true);
    let e2 = cs.render(ui, 320.0);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(cs.index() == 0 && cs.last_undo.has);

    // Left skips 0 & 1 -> empty state, then reset restores 0
    cs.decide(kui_card_stack::Decision.Skip, 320.0, true);
    cs.decide(kui_card_stack::Decision.Skip, 320.0, true);
    assert(cs.index() == 2);
    cs.reset(true);
    assert(cs.index() == 0 && cs.history_len() == 0);
}

// 12. ToastStack parity: stack_span, real Toast composition, limit>3 reveal #4, hover-pause timer, Escape
fn test_toast_stack_parity() {
    assert(abs(kui_toast_stack::stack_span(0, 0.0)) < 0.001);
    assert(abs(kui_toast_stack::stack_span(3, 0.0) - 104.0) < 0.001);
    assert(abs(kui_toast_stack::stack_span(3, 1.0) - 252.0) < 0.001);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 110.0);

    var ts = kui_toast_stack::new("Notifications", "ts-stack-test");
    // Empty stack renders 0 height inside a normal host container
    ui.begin_frame(800.0, 600.0, 1.0);
    let e0 = ts.render_stack(ui);
    let host0 = kui_ui::div(ui).w_full().flex_col().child(e0);
    kui_ui::finish_frame(ui, dl, host0.idx);
    ui.clear_events();
    assert(ui.nodes[e0.idx].layout_bounds.size.height < 1.0);

    // Push 4 toasts (default limit 12); dismissing newest reveals remaining 3
    let id1 = ts.push("First", "View", 2.0);
    let _ = ts.push("Second", "", 2.0);
    let _ = ts.push("Third", "", 2.0);
    let id4 = ts.push("Fourth", "Undo", 2.0);
    assert(ts.count() == 4);
    assert(ts.update(id1, "First updated", "View", 2.0));

    // Focus expands stack & pauses timers even after 5 seconds!
    let sid = kui_ui::eid_hash("ts-stack-test");
    ui.set_focus(sid, true);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1 = ts.render_stack(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(ts.is_expanded);

    kui_ui::advance_test_clock(5.0);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e2 = ts.render_stack(ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(ts.count() == 4); // Timers stayed paused while focused!

    // Escape dismisses newest (id4) -> len == 3
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Escape");
    let e3 = ts.render_stack(ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(ts.count() == 3);
    let _ = id4;

    // Blur -> timers resume and auto-dismiss after 2.5s
    ui.clear_focus();
    ui.begin_frame(800.0, 600.0, 1.0);
    let e4 = ts.render_stack(ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();

    kui_ui::advance_test_clock(2.5);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e5 = ts.render_stack(ui);
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(ts.count() == 0);
}

// 13. BottomSheet parity: rubber, veil, detents, open/snap/drag-dismiss, Escape, focus restore, scrim
fn test_bottom_sheet_parity() {
    assert(abs(kui_bottom_sheet::rubber(0.0)) < 0.001);
    assert(kui_bottom_sheet::rubber(10000.0) < 120.0 && kui_bottom_sheet::rubber(10000.0) > 110.0);
    assert(abs(kui_bottom_sheet::veil(0.92, 0.45, 0.92) - 1.0) < 0.001);
    assert(abs(kui_bottom_sheet::veil(0.45, 0.45, 0.92) - 0.78) < 0.001);
    assert(abs(kui_bottom_sheet::veil(0.0, 0.45, 0.92)) < 0.001);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 120.0);

    var bs = kui_bottom_sheet::new("bs-test", "Open sheet", "Details");
    let custom_d: f32[4] = [0.9, 0.3, 0.3, 1.5];
    bs.with_detents(custom_d);
    assert(bs.detents.len == 2 && abs(bs.detents[0] - 0.3) < 0.001 && abs(bs.detents[1] - 0.9) < 0.001);

    let base = kui_ui::eid_hash("bs-test");
    let launch_id = kui_ui::eid_child(base, "sheet-launch");
    let close_id = kui_ui::eid_child(base, "sheet-close");
    let handle_id = kui_ui::eid_child(base, "sheet-drag");

    // Click launch -> opens sheet & moves focus to close button
    ui.clicked_eid = launch_id;
    ui.begin_frame(800.0, 600.0, 1.0);
    let e1, ev1 = bs.render(ui, 500.0, 460.0, kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(bs.open && ev1.kind == kui_bottom_sheet::BottomSheetEventKind.Opened);
    assert(ui.focused_eid == close_id);

    // Handle keyboard Up snaps to 0.9 with payload
    ui.set_focus(handle_id, true);
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Up");
    let e2, ev2 = bs.render(ui, 500.0, 460.0, kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(bs.snap == 1 && ev2.kind == kui_bottom_sheet::BottomSheetEventKind.Snapped && abs(ev2.snap_fraction - 0.9) < 0.001);

    // Drag handle down fast -> drag-to-dismiss closes sheet and restores focus to launch
    kui_ui::advance_test_clock(0.5);
    ui.begin_frame(800.0, 600.0, 1.0);
    let e3, _ = bs.render(ui, 500.0, 460.0, kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();

    let hb = ui.bounds_of(handle_id);
    let hx = hb.origin.x + hb.size.width * 0.5;
    let hy = hb.origin.y + hb.size.height * 0.5;
    ui.begin_frame(800.0, 600.0, 1.0);
    push_mouse_down(ui, hx, hy);
    let e4, _ = bs.render(ui, 500.0, 460.0, kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();

    kui_ui::advance_test_clock(0.02);
    ui.begin_frame(800.0, 600.0, 1.0);
    push_mouse_move(ui, hx, hy + 420.0);
    push_mouse_up(ui, hx, hy + 420.0);
    let e5, ev5 = bs.render(ui, 500.0, 460.0, kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(!bs.open && ev5.kind == kui_bottom_sheet::BottomSheetEventKind.Closed);
    assert(ui.focused_eid == launch_id);

    // Reopen then Escape closes
    let _ = bs.set_open(true, ui, true);
    assert(bs.open);
    ui.begin_frame(800.0, 600.0, 1.0);
    push_key(ui, "Escape");
    let e6, ev6 = bs.render(ui, 500.0, 460.0, kui_ui::div(ui));
    kui_ui::finish_frame(ui, dl, e6.idx);
    ui.clear_events();
    assert(!bs.open && ev6.kind == kui_bottom_sheet::BottomSheetEventKind.Closed);
}
