// Comprehensive parity tests for KUI `diff-timeline` (DiffTimeline):
//   1. Direct ports of Rust unit tests:
//      - `scale_stays_constant_and_files_aggregate_only_up_to_elapsed`
//      - `diff_timeline_steps_edits_and_replays`
//   2. Pointer chart scrubbing (`chart-main`), floating X-axis scrubber time pill, & leave-to-clear
//   3. Hover-to-inspect on edit bar pieces (`epiece`), click-to-toggle without hover re-open,
//      file row hover spotlight dimming + sliding `file-wash-y` + floating `258px` diff popover
//      (left/right anchor, `0xffffff` light bg, `border_l_2`, zero card height jump on inspect & Replay)
//   4. Vertical linear gradient vertices on chart area fills (`top_alpha -> 0.0`) & proportional typography
//      (mono ONLY on diff code snippet lines)
//   5. Keyboard stepping on `chart-main` (`Left`, `Right`, `Home`, `End`, `Escape`, `Return`, `Space`)
//      & ARIA roles/focus rings (`Role.Group`, `Role.List`, `Role.Button`, `tab_index(0)`)
//   6. Reduced-motion Replay immediate completion (both `ui.reduced_motion` and `kui::disabled_motion()`)
//      & 0 idle RAF (`ui.needs_redraw == false`) once playback finishes
//   7. Custom arbitrary & unsorted >8 edits (12 unsorted edits across 9 files, >4 diff snippet lines,
//      non-contiguous `inspected_edit >= vis_count` validity, `with_agent`/`with_context`/`with_max_rows`)
//   8. Desktop (`1280x760`) & narrow mobile (`390x760`) responsive chart/bars with zero horizontal overflow
//   9. Loading skeletons, Empty state (`ProIcon.Code`, `"No pull request edits"`), Dark theme,
//      EN/ZH localization (`ui.chinese` + `kui::set_ui_language`), & session-isolated `demo(ui)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.diff_timeline;

fn dt_frame(
    st: kui_diff_timeline::DiffTimeline&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = st.render(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_diff_timeline::demo(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn move_to(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    move_to(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn move_away(ui: kui_ui::Ui&) {
    move_to(ui, 2.0, 2.0);
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, key_name);
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -2.5);
            assert(right_edge <= viewport_w + 2.5);
        }
        idx += 1;
    }
}

fn count_mono_texts(dl: const kui_ui::DrawList&) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < dl.texts.len {
        if dl.texts[idx].family == kui_ui::FontFamily.Mono {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

fn has_vertical_gradient_vertices(dl: const kui_ui::DrawList&) -> bool {
    // True vertical linear gradient area fills emit triangles where two vertices have positive
    // translucent alpha (0.05..0.30) and the baseline vertex has alpha == 0.0.
    var has_grad_tri = false;
    var vi: i64 = 0;
    while vi + 2 < dl.vertices.len {
        let a0 = dl.vertices[vi].a;
        let a1 = dl.vertices[vi + 1].a;
        let a2 = dl.vertices[vi + 2].a;
        let has_zero = a0 <= 0.0001 || a1 <= 0.0001 || a2 <= 0.0001;
        let has_soft = (a0 > 0.02 && a0 < 0.30) || (a1 > 0.02 && a1 < 0.30) || (a2 > 0.02 && a2 < 0.30);
        if has_zero && has_soft {
            has_grad_tri = true;
            break;
        }
        vi += 3;
    }
    has_grad_tri
}

// 1. Direct port of Rust `scale_stays_constant_and_files_aggregate_only_up_to_elapsed` + pure helpers
fn test_rust_unit_scale_and_aggregation() {
    let edits = kui_diff_timeline::default_pr_edits();
    assert(edits.len == 7);

    // Total added across all 7 default edits = 384 -> scale ceiling = 400
    assert(kui_diff_timeline::compute_y_scale_max(edits) == 400);

    let early = kui_diff_timeline::aggregate_visible_files(edits, 80.0);
    assert(early.len == 3);
    assert(early[0].file == "components/hero-banner.tsx");
    assert(early[2].file == "components/pricing-table.tsx");
    assert(early[2].added == 88);

    // At 180s, second edit to `components/pricing-table.tsx` merges into the existing row
    let later = kui_diff_timeline::aggregate_visible_files(edits, 180.0);
    assert(later.len == 5);
    assert(later[2].added == 88 + 56);
    assert(later[2].removed == 24 + 19);
    assert(later[2].edit_indices.len == 2);
    assert(later[2].edit_indices[0] == 2);
    assert(later[2].edit_indices[1] == 5);

    // Ceiling tiers: 50 / 100 / 200 / 400 / 600
    var e50: kui_diff_timeline::DiffEdit[..1] = [];
    e50.push(kui_diff_timeline::edit_new(10, "a.rs", 12, 3));
    assert(kui_diff_timeline::compute_y_scale_max(e50) == 50);

    var e100: kui_diff_timeline::DiffEdit[..1] = [];
    e100.push(kui_diff_timeline::edit_new(10, "a.rs", 75, 10));
    assert(kui_diff_timeline::compute_y_scale_max(e100) == 100);

    var e200: kui_diff_timeline::DiffEdit[..1] = [];
    e200.push(kui_diff_timeline::edit_new(10, "a.rs", 180, 10));
    assert(kui_diff_timeline::compute_y_scale_max(e200) == 200);

    var e600: kui_diff_timeline::DiffEdit[..1] = [];
    e600.push(kui_diff_timeline::edit_new(10, "a.rs", 450, 10));
    assert(kui_diff_timeline::compute_y_scale_max(e600) == 600);

    // Avatar seed inference (`diff_avatar_seed`)
    assert(kui_diff_timeline::diff_avatar_seed("frontend", "Frontend agent") == "claude");
    assert(kui_diff_timeline::diff_avatar_seed("gem", "Gemini 3 Pro") == "gemini");
    assert(kui_diff_timeline::diff_avatar_seed("ds", "DeepSeek V3") == "deepseek");
    assert(kui_diff_timeline::diff_avatar_seed("m1", "Codestral") == "mistral");
    assert(kui_diff_timeline::diff_avatar_seed("q1", "Qwen Coder") == "qwen");
    assert(kui_diff_timeline::diff_avatar_seed("l1", "Llama 4") == "llama");
    assert(kui_diff_timeline::diff_avatar_seed("g1", "Grok 3") == "grok");
    assert(kui_diff_timeline::diff_avatar_seed("coder", "Backend bot") == "gpt");
    assert(kui_diff_timeline::diff_avatar_seed("misc", "Custom helper") == "claude");

    // Path splitting & mm:ss formatting
    let d1, f1 = kui_diff_timeline::split_dir_and_file("components/pricing-table.tsx");
    assert(d1 == "components/" && f1 == "pricing-table.tsx");
    let d2, f2 = kui_diff_timeline::split_dir_and_file("README.md");
    assert(d2 == "" && f2 == "README.md");
    assert(kui_diff_timeline::format_mm_ss(0) == "0:00");
    assert(kui_diff_timeline::format_mm_ss(65) == "1:05");
    assert(kui_diff_timeline::format_mm_ss(240) == "4:00");

    // File icon mapping
    let p = kui::pro_palette();
    assert(kui_diff_timeline::file_icon_kind("logo.SVG") == kui::ProIcon.Sparkles);
    assert(kui_diff_timeline::file_icon_kind("schema.sql") == kui::ProIcon.Database);
    assert(kui_diff_timeline::file_icon_kind("src/") == kui::ProIcon.Folder);
    assert(kui_diff_timeline::file_icon_kind("app.tsx") == kui::ProIcon.Code);
    assert(kui_diff_timeline::file_icon_color("logo.svg", p).h == p.pink.h);
}

// 2. Direct port of Rust `diff_timeline_steps_edits_and_replays` + typed event payloads
fn test_rust_unit_steps_edits_and_replays() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var custom_edits: kui_diff_timeline::DiffEdit[..2] = [];
    custom_edits.push(kui_diff_timeline::edit_new(30, "src/a.ts", 40, 5));
    custom_edits.push(kui_diff_timeline::edit_new(90, "src/b.ts", 22, 10));

    var dt = kui_diff_timeline::new("test-diff-timeline").with_edits(custom_edits);
    assert(dt.duration_secs == 120);
    assert(abs(dt.base_elapsed_secs - 90.0) < 0.01);

    dt.set_inspected_edit(1);
    assert(dt.has_inspected && dt.inspected_edit == 1);

    dt.replay();
    assert(dt.replay_from_zero);
    assert(dt.live);
    assert(!dt.has_inspected && dt.inspected_edit == -1);

    let evs = dt.drain_events();
    assert(evs.len == 2);
    let ok0 = match evs[0] {
        InspectEdit ie => ie.has_index && ie.index == 1,
        _ => false,
    };
    let ok1 = match evs[1] {
        ReplayStarted => true,
        _ => false,
    };
    assert(ok0 && ok1);
    assert(dt.events().len == 0);
}

// 3. Pointer chart scrubbing, floating scrubber time pill, & leave-to-clear
fn test_pointer_chart_scrubbing_and_floating_pill() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var dt = kui_diff_timeline::new("scrub-test").with_live(false).with_elapsed(240.0);
    let base = kui_diff_timeline::root_eid("scrub-test");

    // Frame 1: measure layout bounds
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    let card_h_rest = ui.bounds_of(kui_diff_timeline::card_eid(base)).size.height;
    let plot_b = ui.bounds_of(kui_diff_timeline::chart_plot_eid(base));
    assert(plot_b.size.width > 480.0);
    assert(abs(plot_b.size.height - 156.0) < 0.5);
    assert(!dt.has_inspected);
    assert(find_node_by_eid(ui, kui_diff_timeline::scrub_pill_eid(base)) < 0);

    // Move pointer to ~32.5% along chart (`78s / 240s` -> edit 2 `components/pricing-table.tsx` at 1:18)
    let x_early = plot_b.origin.x + plot_b.size.width * (78.0 / 240.0);
    let y_mid = plot_b.origin.y + plot_b.size.height * 0.5;
    move_to(ui, x_early, y_mid);
    dt_frame(dt, ui, dl, 1280.0, 760.0);

    assert(dt.has_inspected && dt.inspected_edit == 2);
    assert(find_node_by_eid(ui, kui_diff_timeline::scrub_pill_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "1:18"));
    assert(kui_ui::drawlist_has_text(dl, "Build 3-column comparison grid with seat slider"));
    assert(kui_ui::drawlist_has_text(dl, "TierGrid"));

    // Floating `258px` popover anchored LEFT (`78/240 = 0.325 <= 0.56`) & card height MUST NOT jump!
    let tip_b_left = ui.bounds_of(kui_diff_timeline::diff_tip_card_eid(base));
    assert(abs(tip_b_left.size.width - 258.0) < 1.0);
    assert(abs(tip_b_left.origin.x - (plot_b.origin.x + 6.0)) < 2.0);
    let card_h_open = ui.bounds_of(kui_diff_timeline::card_eid(base)).size.height;
    assert(abs(card_h_open - card_h_rest) < 0.5);

    // Scrub to right side (`196s / 240s = 0.816 > 0.56` -> edit 6 `tests/pricing-table.spec.ts` at 3:16)
    let x_late = plot_b.origin.x + plot_b.size.width * (196.0 / 240.0);
    move_to(ui, x_late, y_mid);
    dt_frame(dt, ui, dl, 1280.0, 760.0);

    assert(dt.has_inspected && dt.inspected_edit == 6);
    assert(kui_ui::drawlist_has_text(dl, "3:16"));
    assert(kui_ui::drawlist_has_text(dl, "Cover proration math and annual toggle snapshots"));

    // Popover flips to RIGHT anchor (`right(6)`)!
    let tip_b_right = ui.bounds_of(kui_diff_timeline::diff_tip_card_eid(base));
    assert(abs(tip_b_right.size.width - 258.0) < 1.0);
    let expected_right = plot_b.origin.x + plot_b.size.width - 6.0;
    assert(abs((tip_b_right.origin.x + tip_b_right.size.width) - expected_right) < 2.0);

    // Move pointer out of chart -> clears inspection, hides scrubber pill & popover
    move_away(ui);
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(!dt.has_inspected);
    assert(find_node_by_eid(ui, kui_diff_timeline::scrub_pill_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_diff_timeline::diff_tip_card_eid(base)) < 0);
}

// 4. Edit piece hover-to-inspect, click-toggle, file row hover spotlight dimming, wash slide, popover chrome, & gradients
fn test_piece_hover_row_spotlight_popover_and_gradients() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var dt = kui_diff_timeline::new("piece-test").with_live(false).with_elapsed(240.0);
    let base = kui_diff_timeline::root_eid("piece-test");

    // Initial render: NO mono text outside diff snippet popover!
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(count_mono_texts(dl) == 0);
    assert(has_vertical_gradient_vertices(dl));

    // Hover edit piece #5 (second edit on `components/pricing-table.tsx`, row 2)
    let ep5 = kui_diff_timeline::epiece_eid(base, "components/pricing-table.tsx", 5);
    let ep2 = kui_diff_timeline::epiece_eid(base, "components/pricing-table.tsx", 2);
    let ep5_idx = find_node_by_eid(ui, ep5);
    assert(ep5_idx >= 0);
    // Segmented bar height = 6px with NO border
    assert(abs(ui.nodes[ep5_idx].layout_bounds.size.height - 6.0) < 0.5);
    assert(ui.nodes[ep5_idx].style.border_widths.top == 0.0);

    hover_eid(ui, ep5);
    dt_frame(dt, ui, dl, 1280.0, 760.0);

    assert(dt.has_inspected && dt.inspected_edit == 5);
    assert(dt.has_hovered_file && dt.hovered_file == "components/pricing-table.tsx");
    // Wash moved to row 2 (`2 * 30 = 60.0`)
    assert(abs(dt.last_wash_y - 60.0) < 0.5);

    // Sibling edit piece #2 on same active file is dimmed to 0.32 while #5 is 1.0
    let ep2_ni = find_node_by_eid(ui, ep2);
    let ep5_ni = find_node_by_eid(ui, ep5);
    assert(abs(ui.nodes[ep2_ni].style.opacity - 0.32) < 0.02);
    assert(abs(ui.nodes[ep5_ni].style.opacity - 1.0) < 0.02);

    // Other non-hovered file row is spotlight-dimmed (`1.0 - 0.56 = 0.44`)
    let r0_ni = find_node_by_eid(ui, kui_diff_timeline::frow_eid(base, "components/hero-banner.tsx"));
    let r2_ni = find_node_by_eid(ui, kui_diff_timeline::frow_eid(base, "components/pricing-table.tsx"));
    assert(r0_ni >= 0 && r2_ni >= 0);
    assert(abs(ui.nodes[r0_ni].style.opacity - 0.44) < 0.03);
    assert(abs(ui.nodes[r2_ni].style.opacity - 1.0) < 0.03);

    // Popover light bg == 0xffffff, `border_l_2` on Added/Removed stats, mono text ONLY inside diff snippet
    let tip_ni = find_node_by_eid(ui, kui_diff_timeline::diff_tip_card_eid(base));
    assert(tip_ni >= 0);
    let tip_rgb = kgpui::color_channels(ui.nodes[tip_ni].style.bg);
    assert(tip_rgb.r > 0.99 && tip_rgb.g > 0.99 && tip_rgb.b > 0.99);
    // 3 diff lines -> 3 sign chars + 3 code lines = 6 mono text cmds
    assert(count_mono_texts(dl) == 6);
    var found_border_l_2 = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        if abs(ui.nodes[ni].style.border_widths.left - 2.0) < 0.05 {
            found_border_l_2 = true;
            break;
        }
        ni += 1;
    }
    assert(found_border_l_2);

    // Clicking the currently-hovered epiece #5 toggles inspection OFF and stays OFF even while still hovered!
    click_eid(ui, ep5);
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(!dt.has_inspected);
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(!dt.has_inspected);

    // Clicking a file row label (outside edit pieces) inspects that file's latest edit & moves wash!
    let r0_eid = kui_diff_timeline::frow_eid(base, "components/hero-banner.tsx");
    let r0_b = ui.bounds_of(r0_eid);
    click_at(ui, r0_b.origin.x + 28.0, r0_b.origin.y + r0_b.size.height * 0.5);
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.has_inspected && dt.inspected_edit == 0);
    assert(abs(dt.last_wash_y - 0.0) < 0.5);
    assert(kui_ui::drawlist_has_text(dl, "Replace static callout with annual savings pill"));
}

// 5. Keyboard stepping (`Left`, `Right`, `Home`, `End`, `Escape`, `Return`, `Space`) & ARIA roles
fn test_keyboard_stepping_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var dt = kui_diff_timeline::new("kbd-test").with_live(false).with_elapsed(240.0);
    let base = kui_diff_timeline::root_eid("kbd-test");
    let cm_eid = kui_diff_timeline::chart_main_eid(base);

    dt_frame(dt, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles & tab stops
    let cm_ni = find_node_by_eid(ui, cm_eid);
    let fs_ni = find_node_by_eid(ui, kui_diff_timeline::files_scroll_eid(base));
    let rp_ni = find_node_by_eid(ui, kui_diff_timeline::replay_btn_eid(base));
    assert(cm_ni >= 0 && fs_ni >= 0 && rp_ni >= 0);
    assert(ui.nodes[cm_ni].style.role == kgpui::Role.Group && ui.nodes[cm_ni].style.tab_index == 0);
    assert(ui.nodes[cm_ni].style.has_focus_ring);
    assert(ui.nodes[fs_ni].style.role == kgpui::Role.List);
    assert(ui.nodes[rp_ni].style.role == kgpui::Role.Button && ui.nodes[rp_ni].style.tab_index == 0);

    // Focus chart-main and step via keyboard
    ui.set_focus(cm_eid, true);

    // Right from None -> 0
    press_key(ui, "Right");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.has_inspected && dt.inspected_edit == 0);

    // Right -> 1
    press_key(ui, "Right");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.inspected_edit == 1);

    // End -> 6 (last edit)
    press_key(ui, "End");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.inspected_edit == 6);

    // Left -> 5
    press_key(ui, "Left");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.inspected_edit == 5);

    // Home -> 0
    press_key(ui, "Home");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.inspected_edit == 0);

    // Escape -> None
    press_key(ui, "Escape");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(!dt.has_inspected);

    // Left from None -> last (6)
    press_key(ui, "Left");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.inspected_edit == 6);

    // Return toggles off -> None, Space toggles on -> 0
    press_key(ui, "Return");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(!dt.has_inspected);

    press_key(ui, "Space");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.has_inspected && dt.inspected_edit == 0);
}

// 6. Reduced-motion Replay completion + live Replay stable card height + 0 idle RAF once settled
fn test_replay_reduced_motion_and_zero_idle_raf() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    // Part A: Reduced motion (`ui.reduced_motion = true`): Replay MUST complete immediately (NEVER frozen at 0:00!)
    ui.reduced_motion = true;
    var dt = kui_diff_timeline::new("rm-replay");
    let base = kui_diff_timeline::root_eid("rm-replay");

    dt_frame(dt, ui, dl, 1280.0, 760.0);
    let h_before = ui.bounds_of(kui_diff_timeline::card_eid(base)).size.height;
    assert(kui_ui::drawlist_has_text(dl, "across 6 files"));

    click_eid(ui, kui_diff_timeline::replay_btn_eid(base));
    dt_frame(dt, ui, dl, 1280.0, 760.0);

    assert(!dt.replay_from_zero);
    assert(abs(dt.base_elapsed_secs - 240.0) < 0.05);
    assert(kui_ui::drawlist_has_text(dl, "Completed at 3:16"));
    assert(kui_ui::drawlist_has_text(dl, "across 6 files"));
    assert(!kui_ui::drawlist_has_text(dl, "Waiting for the first edit"));
    // 0 idle RAF under reduced motion!
    assert(!ui.needs_redraw);

    // Also verify `kui::disabled_motion()` (global motion disable) settles Replay identically
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    var dt_dm = kui_diff_timeline::new("dm-replay").with_elapsed(50.0);
    let dm_base = kui_diff_timeline::root_eid("dm-replay");
    dt_frame(dt_dm, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_diff_timeline::replay_btn_eid(dm_base));
    dt_frame(dt_dm, ui, dl, 1280.0, 760.0);
    assert(!dt_dm.replay_from_zero);
    assert(kui_ui::drawlist_has_text(dl, "Completed at 3:16"));
    assert(!ui.needs_redraw);
    kui::theme_global_mut().reduced_motion = false;

    // Part B: Normal motion Replay: starts at 0:00 (RAF active, stable card height!), then finishes -> 0 idle RAF!
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    kui::init(ui2);
    ui2.reduced_motion = false;
    var dt2 = kui_diff_timeline::new("live-replay");
    let base2 = kui_diff_timeline::root_eid("live-replay");

    dt_frame(dt2, ui2, dl2, 1280.0, 760.0);
    let h_settled = ui2.bounds_of(kui_diff_timeline::card_eid(base2)).size.height;
    assert(abs(h_settled - h_before) < 2.0);
    assert(kui_ui::drawlist_has_text(dl2, "Editing"));
    assert(kui_ui::drawlist_has_text(dl2, "pricing-table.spec.ts"));
    assert(ui2.needs_redraw); // live at 204s < 240s -> animating

    click_eid(ui2, kui_diff_timeline::replay_btn_eid(base2));
    dt_frame(dt2, ui2, dl2, 1280.0, 760.0);
    assert(dt2.replay_from_zero);
    assert(kui_ui::drawlist_has_text(dl2, "Waiting for the first edit"));
    assert(ui2.needs_redraw);
    // Card height NEVER jumps at 0 visible files during Replay!
    let h_zero_edits = ui2.bounds_of(kui_diff_timeline::card_eid(base2)).size.height;
    assert(abs(h_zero_edits - h_settled) < 0.5);

    // Advance test clock past full replay (7s * 36 = 252s >= 240s) + spring settle time (2s)
    kui_ui::advance_test_clock(7.0);
    dt_frame(dt2, ui2, dl2, 1280.0, 760.0);
    assert(!dt2.replay_from_zero);
    assert(kui_ui::drawlist_has_text(dl2, "Completed at 3:16"));

    kui_ui::advance_test_clock(2.5);
    dt_frame(dt2, ui2, dl2, 1280.0, 760.0);
    dt_frame(dt2, ui2, dl2, 1280.0, 760.0);
    // 0 idle RAF once playback + springs + check-draw have finished!
    assert(!ui2.needs_redraw);
}

// 7. Custom arbitrary & UNSORTED >8 edits (12 unsorted edits, 9 files, >4 diff lines, non-contiguous inspected_edit)
fn test_custom_unsorted_many_edits_and_builders() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // Build 6 diff snippet lines (> old `[..4]` cap!)
    let big_diff: kui_diff_timeline::DiffSnippetLine[6] = [
        kui_diff_timeline::context("fn compute() {"),
        kui_diff_timeline::remove("  old_a();"),
        kui_diff_timeline::remove("  old_b();"),
        kui_diff_timeline::add("  new_a();"),
        kui_diff_timeline::add("  new_b();"),
        kui_diff_timeline::add("  new_c();"),
    ];

    // 12 UNSORTED edits (> old `[..8]` cap!) across 9 distinct files
    var edits: kui_diff_timeline::DiffEdit[>..] = [];
    edits.push(kui_diff_timeline::edit_new(220, "src/f9.ts", 20, 4));
    edits.push(kui_diff_timeline::edit_new(10, "src/f1.ts", 15, 2));
    edits.push(kui_diff_timeline::edit_new(180, "src/f8.ts", 30, 5));
    edits.push(kui_diff_timeline::edit_new(25, "src/f2.ts", 18, 6));
    edits.push(kui_diff_timeline::edit_new(150, "src/f7.ts", 22, 8));
    edits.push(kui_diff_timeline::edit_new(40, "src/f3.ts", 25, 3));
    edits.push(kui_diff_timeline::edit_new(120, "src/f6.ts", 14, 9));
    edits.push(kui_diff_timeline::edit_new(55, "src/f4.ts", 16, 4));
    edits.push(kui_diff_timeline::edit_new(95, "src/f5.ts", 19, 1));
    edits.push(
        kui_diff_timeline::edit_new(30, "src/f1.ts", 28, 7)
            .with_note("Six-line diff preview test")
            .with_diff(big_diff),
    );
    edits.push(kui_diff_timeline::edit_new(70, "src/f2.ts", 12, 3));
    edits.push(kui_diff_timeline::edit_new(15, "src/f1.ts", 10, 1));

    var dt = kui_diff_timeline::new("unsorted-many")
        .with_agent(kui_diff_timeline::agent_new("gemini-ops", "Gemini Release Bot"))
        .with_context("PR #999")
        .with_edits(edits)
        .with_elapsed(50.0)
        .with_duration(240)
        .with_live(false)
        .with_max_rows(5);

    assert(dt.edits().len == 12);
    // At elapsed=50s, visible edits are indices: 1 (10s), 11 (15s), 3 (25s), 9 (30s), 5 (40s) -> 5 edits!
    // Index 9 >= vis_count (5), yet edit #9 IS visible (`at_secs == 30 <= 50`)!
    dt.set_inspected_edit(9, true);

    let base = kui_diff_timeline::root_eid("unsorted-many");
    dt_frame(dt, ui, dl, 1280.0, 760.0);

    // Must NOT drop inspected_edit=9 just because 9 >= 5!
    assert(dt.has_inspected && dt.inspected_edit == 9);
    assert(kui_ui::drawlist_has_text(dl, "Gemini Release Bot"));
    assert(kui_ui::drawlist_has_text(dl, "PR #999"));
    assert(kui_ui::drawlist_has_text(dl, "Six-line diff preview test"));
    assert(kui_ui::drawlist_has_text(dl, "new_c();")); // 6th diff line rendered (not truncated at 4!)

    // Advance elapsed to full 240s -> all 9 files visible, `files-scroll` overflows (`9 > max_rows 5`)
    dt = dt.with_elapsed(240.0);
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "across 9 files"));
    let fs_ni = find_node_by_eid(ui, kui_diff_timeline::files_scroll_eid(base));
    assert(fs_ni >= 0);
    assert(ui.nodes[fs_ni].style.overflow_y == kui_ui::Overflow.Scroll);

    // Keyboard Home/End steps chronologically on unsorted edits: earliest is idx 1 (10s), latest is idx 0 (220s)!
    let cm_eid = kui_diff_timeline::chart_main_eid(base);
    ui.set_focus(cm_eid, true);
    press_key(ui, "Home");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.inspected_edit == 1);
    press_key(ui, "End");
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(dt.inspected_edit == 0);

    // `without_context` hides context string
    dt = dt.without_context();
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "PR #999"));
}

// 8. Responsive desktop (`1280x760`) & narrow mobile (`390x760`) layout with zero overflow
fn test_responsive_desktop_and_mobile_zero_overflow() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var dt = kui_diff_timeline::new("resp-test").with_live(false).with_elapsed(240.0);
    let base = kui_diff_timeline::root_eid("resp-test");

    // Desktop 1280x760
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    dt_frame(dt, ui, dl, 1280.0, 760.0);
    let desk_cw = dt.last_chart_w;
    let desk_card_w = ui.bounds_of(kui_diff_timeline::card_eid(base)).size.width;
    assert(abs(desk_card_w - 580.0) < 1.0);
    assert(desk_cw > 500.0 && desk_cw <= 530.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Narrow mobile 390x760 (normal + inspected popover left + inspected popover right)
    dt_frame(dt, ui, dl, 390.0, 760.0);
    dt_frame(dt, ui, dl, 390.0, 760.0);
    let mob_cw = dt.last_chart_w;
    let mob_card_w = ui.bounds_of(kui_diff_timeline::card_eid(base)).size.width;
    assert(mob_card_w <= 390.5);
    assert(mob_cw < 360.0 && mob_cw > 280.0); // Dynamically shrunk, NEVER stuck at 508px!
    assert_no_horizontal_overflow(ui, 390.0);

    dt.set_inspected_edit(0, true);
    dt_frame(dt, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    dt.set_inspected_edit(6, true);
    dt_frame(dt, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Mobile loading & empty states: zero overflow
    var dt_load = kui_diff_timeline::new("resp-load").with_loading(true);
    dt_frame(dt_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    var dt_empty = kui_diff_timeline::new("resp-empty").with_empty(true);
    dt_frame(dt_empty, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 9. Loading skeletons, Empty state, Dark theme, EN/ZH rendering, & session-isolated `demo(ui)`
fn test_loading_empty_dark_zh_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // Loading state
    var dt_load = kui_diff_timeline::new("load-case").with_loading(true);
    let load_base = kui_diff_timeline::root_eid("load-case");
    dt_frame(dt_load, ui, dl, 1280.0, 760.0);
    let lni = find_node_by_eid(ui, kui_diff_timeline::loading_eid(load_base));
    assert(lni >= 0 && ui.nodes[lni].style.busy);
    assert(!ui.needs_redraw); // 0 RAF under reduced motion

    // Empty state (EN + ZH via `kui::set_ui_language`)
    var dt_empty = kui_diff_timeline::new("empty-case").with_empty(true);
    let empty_base = kui_diff_timeline::root_eid("empty-case");
    dt_frame(dt_empty, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_diff_timeline::empty_eid(empty_base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No pull request edits"));
    assert(kui_ui::drawlist_has_text(dl, "Line additions, removals, and per-file diff bars appear here as edits land."));

    kui::set_ui_language(kui::UiLanguage.Chinese);
    dt_frame(dt_empty, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "暂无代码修改记录"));
    assert(kui_ui::drawlist_has_text(dl, "前端智能体"));

    // Dark theme + Chinese normal card + inspected edit note_zh via `kui::set_ui_language` (NOT just `ui.chinese`!)
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    ui.dark_mode = true;
    var dt_zh = kui_diff_timeline::new("zh-dark").with_live(false).with_elapsed(240.0);
    dt_zh.set_inspected_edit(0, true);
    dt_frame(dt_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "前端智能体"));
    assert(kui_ui::drawlist_has_text(dl, "涉及 6 个文件"));
    assert(kui_ui::drawlist_has_text(dl, "完成于 3:16"));
    assert(kui_ui::drawlist_has_text(dl, "重放"));
    assert(kui_ui::drawlist_has_text(dl, "将静态提示替换为年付折扣胶囊"));
    assert(has_vertical_gradient_vertices(dl));

    kui::set_ui_language(kui::UiLanguage.English);
    kui::reset_theme();

    // Session-isolated `demo(ui)` across preview slots 0 and 1
    var ui_a = kui_ui::Ui { .. };
    var dl_a = kui_ui::DrawList { .. };
    kui::init(ui_a);
    ui_a.reduced_motion = true;
    ui_a.preview_slot = 0;

    var ui_b = kui_ui::Ui { .. };
    var dl_b = kui_ui::DrawList { .. };
    kui::init(ui_b);
    ui_b.reduced_motion = true;
    ui_b.preview_slot = 1;

    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    demo_frame(ui_b, dl_b, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl_a, "Frontend agent"));
    assert(kui_ui::drawlist_has_text(dl_b, "Frontend agent"));

    // Inspect an edit in slot 0 via keyboard -> slot 1 stays unaffected!
    let base_a = kui_diff_timeline::root_eid("diff-timeline");
    let base_b = kui_diff_timeline::root_eid("diff-timeline-1");
    ui_a.set_focus(kui_diff_timeline::chart_main_eid(base_a), true);
    press_key(ui_a, "Right");
    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    demo_frame(ui_b, dl_b, 1280.0, 760.0);

    assert(find_node_by_eid(ui_a, kui_diff_timeline::diff_tip_card_eid(base_a)) >= 0);
    assert(find_node_by_eid(ui_b, kui_diff_timeline::diff_tip_card_eid(base_b)) < 0);
}
