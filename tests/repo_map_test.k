// Comprehensive parity tests for KUI `repo-map` (RepoMap):
//   1. Direct 1:1 port of Rust test `detects_concurrent_edit_conflict_and_resolves_when_agent_moves`
//   2. Multi-edit `RepoFile` (`with_edit`, `with_edits`), custom files/agents, `with_depth(1..3)`,
//      `with_title`/`with_branch`/`with_height`/`with_isolated_agent`, and narrow-tile radius fix
//   3. Generic `step_simulation` >= 4 steps matching Rust `routes[i % 3]`, committing new edits on
//      EVERY hop, and per-file `hop_timestamps` (NOT single global `hop_time`)
//   4. Hover & click floating bidirectional 264px popover (`.overlay()`, flips above/below tile,
//      `shadow_lg`, dark `0x26262a`, monospace file path, ZERO layout height jump)
//   5. Agent hover preview, click isolation, folder & folder-label dimming (`rm-fop`), settled-edit
//      `pro_check_draw` checkmark (`w >= 104`), `agent_avatar` accent/pulse, and ARIA (`Role.Group`,
//      `aria_toggled` via `.checked()`, `focus_ring`)
//   6. Full keyboard navigation (`Left`/`Right`/`Up`/`Down`/`Home`/`End`/`Escape`)
//   7. `loading` skeleton & `empty` state + `"Load acme/web repo"` CTA
//   8. Reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`), Dark/Light themes, and
//      EN/ZH localization (`ui.chinese` & `kui::UiLanguage.Chinese`)
//   9. Responsive desktop (`1280x760`) & mobile (`390x760`, padded & unpadded) with ZERO overflow
//  10. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) & `render_repo_map(ui, id_name)`

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.repo_map;

fn rm_frame(
    m: kui_repo_map::RepoMap&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
    pad_x: f32 = 0.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = m.render(ui);
    var root = kui_ui::div(ui).w_full().min_h(h).flex_col();
    if pad_x > 0.0 {
        root = root.px_pad(pad_x);
    }
    root = root.child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn rm_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_repo_map::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    hover_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn click_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn move_away(ui: kui_ui::Ui&) {
    hover_at(ui, 1.0, 1.0);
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

fn find_overlay_node(ui: const kui_ui::Ui&) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].style.overlay_layer { return idx as i32; }
        idx += 1;
    }
    -1
}

fn str_contains(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if hay.len < needle.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if hay[i + j] != needle[j] {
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

fn ui_has_text(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if str_contains(ui.node_str(nd.data_offset, nd.data_len), needle) { return true; }
        }
        idx += 1;
    }
    false
}

fn ui_has_exact_text(ui: const kui_ui::Ui&, exact: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if ui.node_str(nd.data_offset, nd.data_len) == exact { return true; }
        }
        idx += 1;
    }
    false
}

fn find_exact_text_node(ui: const kui_ui::Ui&, exact: const u8[:]) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if ui.node_str(nd.data_offset, nd.data_len) == exact { return idx as i32; }
        }
        idx += 1;
    }
    -1
}

fn effective_opacity_of_node(ui: const kui_ui::Ui&, start_idx: i32) -> f32 {
    var cur = start_idx;
    var op: f32 = 1.0;
    while cur >= 0 {
        op *= ui.nodes[cur].style.opacity;
        cur = ui.nodes[cur].parent;
    }
    op
}

fn count_subtree_canvases(ui: const kui_ui::Ui&, root_idx: i32) -> i64 {
    if root_idx < 0 { return 0; }
    var stack: i32[..256] = [];
    stack.resize(1, 0);
    stack[0] = root_idx;
    var cnt: i64 = 0;
    while stack.len > 0 {
        let top = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        if ui.nodes[top].payload == kui_ui::NodePayloadKind.CustomTris {
            cnt += 1;
        }
        var c = ui.nodes[top].first_child;
        while c >= 0 {
            if stack.len < 256 {
                let n = stack.len + 1;
                stack.resize(n, 0);
                stack[n - 1] = c;
            }
            c = ui.nodes[c].next_sibling;
        }
    }
    cnt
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

// 1. Direct 1:1 port of Rust test `detects_concurrent_edit_conflict_and_resolves_when_agent_moves`
fn test_rust_unit_detects_concurrent_edit_conflict_and_resolves_when_agent_moves() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var m = kui_repo_map::new("test-rpm");
    assert(m.files().len == 23);
    assert(m.agents().len == 4);
    assert(m.changed_file_count() == 8);

    let c0 = m.conflict_files();
    assert(c0.len == 1);
    assert(c0[0] == "src/lib/session.ts");

    // Moving UI agent away resolves the conflict and commits an edit on `src/lib/session.ts`
    m.move_agent("ui", "src/components/Header.tsx", kui_repo_map::RepoAction.Edit);
    assert(m.conflict_files().len == 0);
    assert(m.files()[12].edits.len == 1);
    assert(m.files()[12].edits[0].agent_id == "ui");
    assert(m.files()[12].edits[0].added == 24);
    assert(m.files()[12].edits[0].removed == 5);
    assert(m.changed_file_count() == 9);

    // Isolating Auth agent toggles cleanly and emits `AgentIsolated`
    m.toggle_isolate_agent("auth");
    assert(m.has_isolated_agent);
    assert(m.isolated_agent == "auth");
    m.toggle_isolate_agent("auth");
    assert(!m.has_isolated_agent);

    let evs = m.drain_events();
    assert(evs.len == 2);
    let first_ok = match evs[0] {
        AgentIsolated d => d.has_agent_id && d.agent_id == "auth",
        _ => false,
    };
    let second_ok = match evs[1] {
        AgentIsolated d => !d.has_agent_id,
        _ => false,
    };
    assert(first_ok);
    assert(second_ok);
    assert(m.events().len == 0);
}

// 2. Multi-edit `RepoFile`, custom files/agents, `with_depth`, deduplication & radius math
fn test_multi_edit_repo_file_custom_depth_and_radius() {
    kui_ui::set_test_clock(true, 120.0);
    defer kui_ui::set_test_clock(false);

    var multi_edits: kui_repo_map::RepoEdit[..4] = [];
    multi_edits.resize(2, kui_repo_map::RepoEdit {});
    multi_edits[0] = kui_repo_map::edit_new("alpha", 30, 8);
    multi_edits[1] = kui_repo_map::edit_new("beta", 12, 4);

    var custom_files: kui_repo_map::RepoFile[..6] = [];
    custom_files.resize(5, kui_repo_map::RepoFile {});
    custom_files[0] = kui_repo_map::file_new("src/app/login/page.tsx", 240).with_edits(multi_edits);
    // Duplicate path must be deduplicated in `with_files`
    custom_files[1] = kui_repo_map::file_new("src/app/login/page.tsx", 999);
    custom_files[2] = kui_repo_map::file_new("src/lib/core/engine.ts", 200)
        .with_edit("alpha", 15, 2)
        .with_edit("beta", 10, 3);
    custom_files[3] = kui_repo_map::file_new("src/lib/core/tiny.ts", 12);
    custom_files[4] = kui_repo_map::file_new("README.md", 80);

    var custom_agents: kui_repo_map::RepoAgent[..4] = [];
    custom_agents.resize(2, kui_repo_map::RepoAgent {});
    custom_agents[0] = kui_repo_map::agent_new("alpha", "Alpha bot")
        .with_name_zh("阿尔法")
        .with_color_idx(0)
        .with_target("src/lib/core/tiny.ts", kui_repo_map::RepoAction.Read)
        .with_task("Auditing helper");
    custom_agents[1] = kui_repo_map::agent_new("beta", "Beta bot")
        .with_color_idx(3)
        .with_target("README.md", kui_repo_map::RepoAction.Edit)
        .with_task("Updating docs");

    var m1 = kui_repo_map::new("custom-d1")
        .with_title("corp/monorepo")
        .with_branch("main")
        .with_files(custom_files)
        .with_agents(custom_agents)
        .with_depth(1)
        .with_height(300.0);

    // Deduplicated 5 -> 4 files
    assert(m1.files().len == 4);
    assert(m1.files()[0].edits.len == 2);
    assert(m1.files()[1].edits.len == 2);

    // Depth 1 groups all `src/...` files into single `"src"` folder + `"/"` for README.md
    let lay1 = kui_repo_map::compute_repo_layout(m1.files(), 1, 756.0, 300.0);
    assert(lay1.folders.len == 2);
    assert(lay1.folders[0].name == "src");
    assert(lay1.folders[1].name == "/");

    // Depth 3 splits `src/app/login` and `src/lib/core` cleanly
    let lay3 = kui_repo_map::compute_repo_layout(m1.files(), 3, 756.0, 300.0);
    assert(lay3.folders.len == 3);
    assert(lay3.folders[0].name == "src/app/login");
    assert(lay3.folders[1].name == "src/lib/core");
    assert(lay3.folders[2].name == "/");

    // Render and inspect multi-edit tile totals (+42 −12) AND floating inspector showing BOTH edit rows!
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var m3 = m1.with_depth(3);
    rm_frame(m3, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "corp/monorepo"));
    assert(ui_has_text(ui, "main"));
    assert(ui_has_text(ui, "src/app/login"));
    assert(ui_has_text(ui, "src/lib/core"));
    assert(ui_has_exact_text(ui, "+42"));
    assert(ui_has_exact_text(ui, "−12"));

    // Click tile 0 (`src/app/login/page.tsx`) -> popover lists BOTH `Alpha bot` (+30 −8) and `Beta bot` (+12 −4)
    let base3 = kui_repo_map::root_eid("custom-d1");
    click_eid(ui, kui_repo_map::tile_eid(base3, 0));
    rm_frame(m3, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "src/app/login/page.tsx"));
    assert(ui_has_exact_text(ui, "+30"));
    assert(ui_has_exact_text(ui, "−8"));
    assert(ui_has_exact_text(ui, "+12"));
    assert(ui_has_exact_text(ui, "−4"));

    // Verify tile radius bug fix: when a tile has small width & height, corner radius <= min(w*0.25, h*0.25)
    var small_tile_idx = find_node_by_eid(ui, kui_repo_map::tile_eid(base3, 2));
    assert(small_tile_idx >= 0);
    let sb = ui.nodes[small_tile_idx].layout_bounds.size;
    let sr = ui.nodes[small_tile_idx].style.corners.top_left;
    let expected_rad = min(6.0, min(sb.width * 0.25, sb.height * 0.25));
    assert(abs(sr - expected_rad) < 0.05);
}

// 3. `step_simulation` >= 4 steps: Rust `routes[i % 3]` parity, edits on EVERY hop, per-file `hop_timestamps`
fn test_step_simulation_4_steps_routes_and_per_file_hop_timestamps() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var m = kui_repo_map::new("sim-steps");
    let ts_session_0, ok_s0 = kui_repo_map::get_hop_timestamp(m, "src/lib/session.ts");
    assert(ok_s0 && abs(ts_session_0 - 200.0) < 0.001);

    // Step 1 (t=205s): auth -> db.ts (Edit), ui -> Header.tsx (Edit), test -> auth.md (Read), docs (route 3%3=0!) -> db.ts (Edit)!
    kui_ui::advance_test_clock(5.0);
    m.step_simulation();
    assert(m.hop_tick == 1);
    assert(m.agents()[0].file == "src/lib/db.ts");
    assert(m.agents()[1].file == "src/components/Header.tsx");
    assert(m.agents()[2].file == "docs/auth.md");
    assert(m.agents()[2].action == kui_repo_map::RepoAction.Read);
    assert(m.agents()[3].file == "src/lib/db.ts");
    assert(m.agents()[3].action == kui_repo_map::RepoAction.Edit);
    // Conflict moved to `src/lib/db.ts` (auth + docs both editing!)
    let c1 = m.conflict_files();
    assert(c1.len == 1 && c1[0] == "src/lib/db.ts");
    // Both auth & ui committed edits on `src/lib/session.ts` (2 edits!)
    assert(m.files()[12].edits.len == 2);
    // Per-file hop timestamp: `db.ts` updated to 205.0, while untouched `session.ts` kept 200.0!
    let ts_db_1, ok_db1 = kui_repo_map::get_hop_timestamp(m, "src/lib/db.ts");
    let ts_session_1, _ = kui_repo_map::get_hop_timestamp(m, "src/lib/session.ts");
    assert(ok_db1 && abs(ts_db_1 - 205.0) < 0.001);
    assert(abs(ts_session_1 - 200.0) < 0.001);

    // Step 2 (t=210s): auth & docs -> route.ts (committing auth & docs onto db.ts), ui -> Dialog.tsx (committing ui onto Header.tsx)
    kui_ui::advance_test_clock(5.0);
    m.step_simulation();
    assert(m.files()[14].edits.len == 2); // db.ts: auth + docs
    assert(m.files()[6].edits.len == 1);  // Header.tsx: ui

    // Step 3 (t=215s): auth & docs -> utils.ts (Read, committing auth & docs onto route.ts), ui -> settings/page.tsx (committing onto Dialog.tsx), test -> db.ts (committing onto login.spec.ts)
    kui_ui::advance_test_clock(5.0);
    m.step_simulation();
    assert(m.files()[4].edits.len == 2);  // src/app/api/auth/route.ts: auth + docs
    assert(m.files()[9].edits.len == 1);  // src/components/Dialog.tsx: ui
    assert(m.files()[18].edits.len == 1); // tests/login.spec.ts: test

    // Step 4 (t=220s): ui -> session.ts (committing onto settings/page.tsx), test -> session.test.ts (committing 3rd edit onto db.ts!)
    kui_ui::advance_test_clock(5.0);
    m.step_simulation();
    assert(m.files()[3].edits.len == 1);  // src/app/settings/page.tsx: ui (proves >= 4 steps STILL commit new edits!)
    assert(m.files()[14].edits.len == 3); // src/lib/db.ts: auth + docs + test!

    // Step 5 via UI button click!
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;
    let base = kui_repo_map::root_eid("sim-steps");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_repo_map::step_eid(base));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.hop_tick == 5);
    let evs = m.drain_events();
    assert(evs.len == 5);
    let last_step = match evs[4] { AgentsStepped => true, _ => false };
    assert(last_step);
}

// 4. Floating 264px bidirectional popover (hover & click, flips above/below, monospace path, ZERO layout jump)
fn test_hover_and_click_floating_popover_bidirectional_zero_layout_jump() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var m = kui_repo_map::new("pop-test");
    let base = kui_repo_map::root_eid("pop-test");
    rm_frame(m, ui, dl, 1280.0, 760.0);

    let root_h_closed = ui.bounds_of(base).size.height;
    assert(root_h_closed > 340.0);
    assert(find_overlay_node(ui) < 0);

    // Find a top tile (`r.y < 110.0`, e.g., tile 0 `src/app/layout.tsx`) and a bottom tile (`r.y >= 110.0`)
    let lay = kui_repo_map::compute_repo_layout(m.files(), m.depth, 756.0, 340.0);
    var top_fi: i64 = -1;
    var bot_fi: i64 = -1;
    var fi: i64 = 0;
    while fi < lay.tile_rects.len {
        let tr = lay.tile_rects[fi];
        if top_fi < 0 && tr.y < 100.0 && tr.w > 40.0 && tr.h > 20.0 { top_fi = fi; }
        if bot_fi < 0 && tr.y >= 160.0 && tr.w > 40.0 && tr.h > 20.0 { bot_fi = fi; }
        fi += 1;
    }
    assert(top_fi >= 0 && bot_fi >= 0);

    // Hover top tile -> floating overlay popover appears BELOW tile with width 264px, monospace path, ZERO layout jump!
    hover_eid(ui, kui_repo_map::tile_eid(base, top_fi));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(abs(ui.bounds_of(base).size.height - root_h_closed) < 0.5);
    let ov_top = find_overlay_node(ui);
    assert(ov_top >= 0);
    let pop_b_top = ui.nodes[ov_top].layout_bounds;
    let tile_b_top = ui.bounds_of(kui_repo_map::tile_eid(base, top_fi));
    assert(abs(pop_b_top.size.width - 264.0) < 1.5);
    assert(pop_b_top.origin.y >= tile_b_top.origin.y + tile_b_top.size.height + 4.0);
    let path_nd = find_exact_text_node(ui, m.files()[top_fi].path);
    assert(path_nd >= 0);
    assert(ui.nodes[path_nd].style.font_family == kui_ui::FontFamily.Mono);

    // Hover bottom tile -> floating overlay popover flips ABOVE tile, ZERO layout jump!
    hover_eid(ui, kui_repo_map::tile_eid(base, bot_fi));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(abs(ui.bounds_of(base).size.height - root_h_closed) < 0.5);
    let ov_bot = find_overlay_node(ui);
    assert(ov_bot >= 0);
    let pop_b_bot = ui.nodes[ov_bot].layout_bounds;
    let tile_b_bot = ui.bounds_of(kui_repo_map::tile_eid(base, bot_fi));
    assert(pop_b_bot.origin.y + pop_b_bot.size.height <= tile_b_bot.origin.y - 2.0);
    assert(ui_has_exact_text(ui, m.files()[bot_fi].path));

    // Move away -> hover popover closes
    move_away(ui);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(find_overlay_node(ui) < 0);

    // Click conflict tile (`src/lib/session.ts`, index 12) -> pins inspector with conflict warning + BOTH agents!
    click_eid(ui, kui_repo_map::tile_eid(base, 12));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    move_away(ui);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(find_overlay_node(ui) >= 0);
    assert(ui_has_exact_text(ui, "src/lib/session.ts"));
    assert(ui_has_text(ui, "Write conflict"));
    assert(ui_has_text(ui, "Auth agent: editing"));
    assert(ui_has_text(ui, "UI agent: editing"));
    assert(abs(ui.bounds_of(base).size.height - root_h_closed) < 0.5);

    // Clicking same tile again unpins popover
    click_eid(ui, kui_repo_map::tile_eid(base, 12));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    move_away(ui);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(find_overlay_node(ui) < 0);
}

// 5. Agent hover preview, click isolation, folder-label dimming, settled-edit checkmark, & ARIA
fn test_agent_isolation_hover_folder_dimming_checkmarks_and_aria() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var m = kui_repo_map::new("iso-test");
    let base = kui_repo_map::root_eid("iso-test");
    rm_frame(m, ui, dl, 1280.0, 760.0);

    // Verify ARIA on treemap & pills
    let tm_idx = find_node_by_eid(ui, kui_repo_map::treemap_eid(base));
    assert(tm_idx >= 0);
    assert(ui.nodes[tm_idx].style.role == kgpui::Role.Group);
    assert(ui.nodes[tm_idx].style.tab_index == 0);
    assert(ui.nodes[tm_idx].style.has_focus_ring);
    assert(ui.nodes[tm_idx].style.has_shadow);

    let auth_pill_idx = find_node_by_eid(ui, kui_repo_map::ag_pill_eid(base, "auth"));
    assert(auth_pill_idx >= 0);
    assert(ui.nodes[auth_pill_idx].style.role == kgpui::Role.Button);
    assert(ui.nodes[auth_pill_idx].style.has_checked);
    assert(!ui.nodes[auth_pill_idx].style.checked);
    assert(ui.nodes[auth_pill_idx].style.has_focus_ring);

    // Verify settled-edit checkmark (`pro_check_draw` canvas) exists on `src/app/login/page.tsx` (tile 2, wide >= 104)
    // and NOT on narrow `src/components/Toast.tsx` (tile 10, width < 104)
    let lay = kui_repo_map::compute_repo_layout(m.files(), m.depth, 756.0, 340.0);
    assert(lay.tile_rects[2].w >= 104.0);
    assert(lay.tile_rects[10].w < 104.0);
    let t2_idx = find_node_by_eid(ui, kui_repo_map::tile_eid(base, 2));
    let t10_idx = find_node_by_eid(ui, kui_repo_map::tile_eid(base, 10));
    assert(count_subtree_canvases(ui, t2_idx) >= 1);
    assert(count_subtree_canvases(ui, t10_idx) == 0);

    // Hovering `docs` pill previews isolation WITHOUT mutating `isolated_agent`!
    hover_eid(ui, kui_repo_map::ag_pill_eid(base, "docs"));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(!m.has_isolated_agent);
    assert(m.has_hovered_agent && m.hovered_agent == "docs");
    // Unrelated folder `"src/app"` (and its label!) dims to ~0.34 while `"docs"` stays 1.0!
    let src_app_lbl = find_exact_text_node(ui, "src/app");
    let docs_lbl = find_exact_text_node(ui, "docs");
    assert(src_app_lbl >= 0 && docs_lbl >= 0);
    assert(effective_opacity_of_node(ui, src_app_lbl) < 0.45);
    assert(effective_opacity_of_node(ui, docs_lbl) > 0.95);

    // Click `auth` pill -> isolates `auth`, sets `checked == true` (`aria_toggled`), dims `"docs"` folder & label!
    click_eid(ui, kui_repo_map::ag_pill_eid(base, "auth"));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    move_away(ui);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.has_isolated_agent && m.isolated_agent == "auth");
    let auth_pill_2 = find_node_by_eid(ui, kui_repo_map::ag_pill_eid(base, "auth"));
    let docs_pill_2 = find_node_by_eid(ui, kui_repo_map::ag_pill_eid(base, "docs"));
    assert(ui.nodes[auth_pill_2].style.checked);
    assert(!ui.nodes[docs_pill_2].style.checked);
    assert(ui.nodes[docs_pill_2].style.opacity < 0.60);

    // Folder label `"docs"` is dimmed (~0.34), `"src/lib"` stays full (1.0), untouched tile dimmed (0.30)!
    let docs_lbl_2 = find_exact_text_node(ui, "docs");
    let lib_lbl_2 = find_exact_text_node(ui, "src/lib");
    assert(effective_opacity_of_node(ui, docs_lbl_2) < 0.45);
    assert(effective_opacity_of_node(ui, lib_lbl_2) > 0.95);
    let t0_idx = find_node_by_eid(ui, kui_repo_map::tile_eid(base, 0));
    let t11_idx = find_node_by_eid(ui, kui_repo_map::tile_eid(base, 11));
    assert(ui.nodes[t0_idx].style.opacity < 0.35);
    assert(ui.nodes[t11_idx].style.opacity > 0.95);
}

// 6. Full keyboard navigation (`Left`/`Right`/`Up`/`Down`/`Home`/`End`/`Escape`)
fn test_keyboard_navigation_arrows_home_end_escape() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var m = kui_repo_map::new("kbd-test");
    let base = kui_repo_map::root_eid("kbd-test");
    rm_frame(m, ui, dl, 1280.0, 760.0);

    // Focus treemap and press Right -> selects file 1 (`src/app/page.tsx`)
    ui.set_focus(kui_repo_map::treemap_eid(base), true);
    press_key(ui, "ArrowRight");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.has_focused_file && m.focused_file == 1);
    assert(find_overlay_node(ui) >= 0);
    assert(ui_has_exact_text(ui, "src/app/page.tsx"));

    // Down -> file 2
    press_key(ui, "ArrowDown");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.focused_file == 2);

    // Left -> file 1
    press_key(ui, "ArrowLeft");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.focused_file == 1);

    // Up -> file 0
    press_key(ui, "ArrowUp");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.focused_file == 0);

    // End -> file 22 (`README.md`)
    press_key(ui, "End");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.focused_file == 22);
    assert(ui_has_exact_text(ui, "README.md"));

    // Home -> file 0 (`src/app/layout.tsx`)
    press_key(ui, "Home");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.focused_file == 0);
    assert(ui_has_exact_text(ui, "src/app/layout.tsx"));

    // Isolate agent + hover tile 5 + press Escape -> clears focus, hover, AND isolation!
    m.toggle_isolate_agent("ui");
    let _ = m.drain_events();
    hover_eid(ui, kui_repo_map::tile_eid(base, 5));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.has_hovered_file && m.hovered_file == 5);

    press_key(ui, "Escape");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(!m.has_focused_file);
    assert(!m.has_hovered_file);
    assert(!m.has_isolated_agent);
    assert(find_overlay_node(ui) < 0);
    let esc_evs = m.drain_events();
    assert(esc_evs.len == 1);
    let iso_cleared = match esc_evs[0] {
        AgentIsolated d => !d.has_agent_id,
        _ => false,
    };
    assert(iso_cleared);

    // Even on the very next frame with mouse still parked on tile 5, popover stays dismissed!
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(find_overlay_node(ui) < 0);
}

// 7. Loading skeleton & empty state + "Load acme/web repo" CTA
fn test_loading_empty_and_load_cta() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    // Loading state
    var m_load = kui_repo_map::new("load-rm").with_loading(true);
    let load_base = kui_repo_map::root_eid("load-rm");
    rm_frame(m_load, ui, dl, 1280.0, 760.0);
    let load_nd = find_node_by_eid(ui, load_base);
    assert(load_nd >= 0 && ui.nodes[load_nd].style.busy);
    assert(!ui.needs_redraw); // Reduced motion -> no RAF loop

    // Empty state + Load CTA
    var m_empty = kui_repo_map::new("empty-rm").with_empty(true);
    let empty_base = kui_repo_map::root_eid("empty-rm");
    assert(m_empty.files().len == 0);
    rm_frame(m_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "No repository files indexed"));
    assert(ui_has_text(ui, "Load acme/web repo"));

    click_eid(ui, kui_repo_map::load_repo_eid(empty_base));
    rm_frame(m_empty, ui, dl, 1280.0, 760.0);
    assert(!m_empty.empty);
    assert(m_empty.files().len == 23);
    assert(m_empty.agents().len == 4);
    assert(ui_has_text(ui, "acme/web"));
    assert(ui_has_text(ui, "Step agents"));
}

// 8. Reduced motion, Dark theme (`0x26262a` popover), and EN/ZH localization
fn test_reduced_motion_dark_theme_and_zh_localization() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    // Save & restore global theme / language
    let orig_mode = kui::theme_global().mode;
    let orig_rm = kui::theme_global().reduced_motion;
    let orig_lang = kui::ui_language();
    defer {
        kui::theme_global_mut().set_mode(orig_mode);
        kui::theme_global_mut().reduced_motion = orig_rm;
        kui::set_ui_language(orig_lang);
    }

    // Reduced motion via `kui::theme_global_mut().reduced_motion = true` (with `ui.reduced_motion = false`)
    kui::theme_global_mut().reduced_motion = true;
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var m = kui_repo_map::new("rm-check");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Dark theme + ZH via `kui::UiLanguage.Chinese`
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    ui.dark_mode = true;
    ui.reduced_motion = true;
    let base = kui_repo_map::root_eid("rm-check");
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "1 处冲突"));
    assert(ui_has_text(ui, "/ 23 个文件已变更"));
    assert(ui_has_text(ui, "鉴权智能体"));
    assert(ui_has_text(ui, "界面智能体"));
    assert(ui_has_text(ui, "推进跳转"));
    assert(ui_has_text(ui, "编辑冲突"));

    // Click conflict tile in dark ZH -> verify dark `0x26262a` popover + ZH conflict warning!
    click_eid(ui, kui_repo_map::tile_eid(base, 12));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "并发写入冲突"));
    let ov_idx = find_overlay_node(ui);
    assert(ov_idx >= 0);
    // Walk down from overlay wrapper -> vtx wrapper -> card node with shadow_lg
    let vtx_idx = ui.nodes[ov_idx].first_child;
    assert(vtx_idx >= 0);
    let card_idx = ui.nodes[vtx_idx].first_child;
    assert(card_idx >= 0);
    assert(ui.nodes[card_idx].style.has_shadow);
    let dark_tip_c = kui_ui::rgb(0x26262a);
    assert(abs(ui.nodes[card_idx].style.bg.l - dark_tip_c.l) < 0.02);

    // Live motion check (`reduced_motion = false`): requests RAF when agents active
    kui::theme_global_mut().reduced_motion = false;
    ui.reduced_motion = false;
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
}

// 9. Responsive Desktop (1280x760) & Mobile (390x760) with ZERO horizontal overflow
fn test_responsive_desktop_and_mobile_zero_overflow() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var m = kui_repo_map::new("resp-rm");
    let base = kui_repo_map::root_eid("resp-rm");

    // Desktop 1280x760
    rm_frame(m, ui, dl, 1280.0, 760.0, 44.0);
    rm_frame(m, ui, dl, 1280.0, 760.0, 44.0);
    assert(abs(m.measured_width - 756.0) < 2.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Mobile 390x760 with 16px stage padding (matching AffectProStage narrow padding!)
    rm_frame(m, ui, dl, 390.0, 760.0, 16.0);
    rm_frame(m, ui, dl, 390.0, 760.0, 16.0);
    assert(m.measured_width <= 360.0 && m.measured_width >= 350.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Also open floating inspector popover on mobile -> still ZERO horizontal overflow!
    click_eid(ui, kui_repo_map::tile_eid(base, 12));
    rm_frame(m, ui, dl, 390.0, 760.0, 16.0);
    assert(find_overlay_node(ui) >= 0);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 10. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) & `render_repo_map`
fn test_demo_session_isolation_and_render_repo_map() {
    kui_ui::set_test_clock(true, 900.0);
    defer kui_ui::set_test_clock(false);

    var ui0 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    ui0.reduced_motion = true;
    ui0.preview_slot = 0;

    var ui1 = kui_ui::Ui { .. };
    var dl1 = kui_ui::DrawList { .. };
    ui1.reduced_motion = true;
    ui1.preview_slot = 1;

    rm_demo_frame(ui0, dl0, 1280.0, 760.0);
    rm_demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(ui_has_text(ui0, "acme/web"));
    assert(ui_has_text(ui1, "acme/web"));

    // Click Step agents in slot 0 -> slot 0 advances, slot 1 stays unaffected!
    let base0 = kui_repo_map::root_eid("repo-map");
    click_eid(ui0, kui_repo_map::step_eid(base0));
    rm_demo_frame(ui0, dl0, 1280.0, 760.0);
    rm_demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(kui_repo_map::previews[0].hop_tick == 1);
    assert(kui_repo_map::previews[1].hop_tick == 0);

    // Fresh `Ui` on slot 0 resets cleanly via `begin_demo`
    var ui0_fresh = kui_ui::Ui { .. };
    var dl0_fresh = kui_ui::DrawList { .. };
    ui0_fresh.reduced_motion = true;
    ui0_fresh.preview_slot = 0;
    rm_demo_frame(ui0_fresh, dl0_fresh, 1280.0, 760.0);
    assert(kui_repo_map::previews[0].hop_tick == 0);

    // Backwards-compatible `render_repo_map(ui, id_name)`
    var ui_leg = kui_ui::Ui { .. };
    var dl_leg = kui_ui::DrawList { .. };
    ui_leg.reduced_motion = true;
    ui_leg.preview_slot = 2;
    ui_leg.begin_frame(1280.0, 760.0);
    let leg_el = kui_repo_map::render_repo_map(ui_leg, "legacy-rm");
    let leg_root = kui_ui::div(ui_leg).w_full().min_h(760.0).flex_col().child(leg_el);
    kui_ui::finish_frame(ui_leg, dl_leg, leg_root.idx);
    assert(ui_has_text(ui_leg, "acme/web"));
    assert(ui_has_text(ui_leg, "feat/token-refresh"));
}

// 11. Live motion verification: `pinx`/`piny` 0.44s glide, `rm-fop`/`rm-top` opacity springs,
//     per-file `fill_prog` bottom-up growth (min clamp 0.08), and `rm-tip-x` / `rm-tip-pop` presence!
fn test_live_motion_springs_and_per_file_fill_progress() {
    kui_ui::set_test_clock(true, 1000.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = false;

    var m = kui_repo_map::new("live-anim");
    let base = kui_repo_map::root_eid("live-anim");

    // Frame 1 at t=1000.0 (initial targets seeded at 1000.0)
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    // Advance 1.0s so initial fills settle to 1.0 (`session.test.ts` settles!)
    kui_ui::advance_test_clock(1.0);
    rm_frame(m, ui, dl, 1280.0, 760.0);

    // Move `ui` agent onto `src/components/Header.tsx` (tile 6) at t=1001.0s
    // `Header.tsx` gets a fresh hop timestamp (1001.0), while `session.test.ts` (tile 17) keeps 1000.0!
    m.move_agent("ui", "src/components/Header.tsx", kui_repo_map::RepoAction.Edit);
    rm_frame(m, ui, dl, 1280.0, 760.0);

    // Check bottom-up fill height on newly hopped `Header.tsx` (tile 6) vs settled `session.test.ts` (tile 17):
    // Tile 6 inner child[0] is bottom-up fill quad (`h < tile_h * 0.40` at age=0s, min clamp 0.08 -> ~0.24*h),
    // while tile 17 inner child[0] is full height (`h == tile_h`)!
    let t6_idx = find_node_by_eid(ui, kui_repo_map::tile_eid(base, 6));
    let t17_idx = find_node_by_eid(ui, kui_repo_map::tile_eid(base, 17));
    assert(t6_idx >= 0 && t17_idx >= 0);
    let t6_inner = ui.nodes[t6_idx].first_child;
    let t17_inner = ui.nodes[t17_idx].first_child;
    let t6_fill = ui.nodes[t6_inner].first_child;
    let t17_fill = ui.nodes[t17_inner].first_child;
    let t6_h = ui.nodes[t6_inner].layout_bounds.size.height;
    let t17_h = ui.nodes[t17_inner].layout_bounds.size.height;
    let t6_fh_0 = ui.nodes[t6_fill].layout_bounds.size.height;
    let t17_fh_0 = ui.nodes[t17_fill].layout_bounds.size.height;
    assert(t6_fh_0 > 1.0 && t6_fh_0 < t6_h * 0.45);
    assert(abs(t17_fh_0 - t17_h) < 1.0);

    // Advance 0.9s -> `Header.tsx` bottom-up fill finishes rising to full tile height!
    kui_ui::advance_test_clock(0.9);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    let t6_idx_2 = find_node_by_eid(ui, kui_repo_map::tile_eid(base, 6));
    let t6_inner_2 = ui.nodes[t6_idx_2].first_child;
    let t6_fill_2 = ui.nodes[t6_inner_2].first_child;
    assert(abs(ui.nodes[t6_fill_2].layout_bounds.size.height - ui.nodes[t6_inner_2].layout_bounds.size.height) < 1.0);

    // Popover presence spring (`rm-tip-pop` enters over 0.20s and exits over 0.15s)
    hover_eid(ui, kui_repo_map::tile_eid(base, 0));
    rm_frame(m, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.08);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    let ov_mid = find_overlay_node(ui);
    assert(ov_mid >= 0);
    let mid_op = ui.nodes[ov_mid].style.opacity;
    assert(mid_op > 0.05 && mid_op < 0.99);

    kui_ui::advance_test_clock(0.30);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    let ov_full = find_overlay_node(ui);
    assert(ov_full >= 0 && ui.nodes[ov_full].style.opacity > 0.98);

    // Move away -> popover stays mounted during 0.15s exit fade, then unmounts cleanly
    move_away(ui);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.06);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    let ov_exit = find_overlay_node(ui);
    assert(ov_exit >= 0 && ui.nodes[ov_exit].style.opacity < 0.95);

    kui_ui::advance_test_clock(0.30);
    rm_frame(m, ui, dl, 1280.0, 760.0);
    assert(find_overlay_node(ui) < 0);
}

fn main() {
    test_rust_unit_detects_concurrent_edit_conflict_and_resolves_when_agent_moves();
    test_multi_edit_repo_file_custom_depth_and_radius();
    test_step_simulation_4_steps_routes_and_per_file_hop_timestamps();
    test_hover_and_click_floating_popover_bidirectional_zero_layout_jump();
    test_agent_isolation_hover_folder_dimming_checkmarks_and_aria();
    test_keyboard_navigation_arrows_home_end_escape();
    test_loading_empty_and_load_cta();
    test_reduced_motion_dark_theme_and_zh_localization();
    test_responsive_desktop_and_mobile_zero_overflow();
    test_demo_session_isolation_and_render_repo_map();
    test_live_motion_springs_and_per_file_fill_progress();
}
