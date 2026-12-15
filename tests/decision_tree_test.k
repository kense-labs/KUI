// Comprehensive parity tests for KUI `decision-tree` (DecisionTree):
//   1. Direct port of Rust unit test `decision_tree_selects_branch_custom_path_and_advances`
//   2. Real inline `kui::Editor` + `kui::input_line` `"Other…"` custom path typing, Return/Confirm submit, empty rejection & Escape cancel
//   3. `DecisionTreeRisk.Low` omitting risk badge, custom decisions persistence (NEVER overwritten by defaults), `with_title`, `with_allow_other(false)`
//   4. `so.pick` default sub-option selection (NOT blind `sub_idx = 0`) & confirmed `"branch → sub_option"` summary + typed events
//   5. Multiple flagged consequences: hover, click isolation (doesn't pick parent sub-option), orange bottom border, `"f"` cycling ALL flags & `Escape`
//   6. Full keyboard shortcuts (`1`–`5`, `Right`/`j`, `Left`/`k`, `f`, `Return`, `Space`, `Escape`) & focus rings
//   7. Desktop (`1280x760`) real bounds-measured `root -> branch` + `branch -> leaf` connectors, `rest_quiet = 0.56` dimming, blue glow on Agent's pick,
//      hover across primary/sub/Other, overlapping `20px`/`ml(-3)` app cluster, and embeddable shell (NO full-viewport backdrop)
//   8. Responsive `< 640px` stacked mobile layout (`390x760`) with `border_l_2` vertical spine and zero horizontal overflow
//   9. Reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`) hiding pulse dot + stopping idle RAF, plus auto-expiring toast (`2.60s`)
//  10. Loading skeletons, Empty state (`ProIcon.GitBranch`, `"No branching decisions waiting"`), All-resolved Replay, Dark theme, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`), and `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.decision_tree;

fn dt_frame(
    st: kui_decision_tree::DecisionTree&,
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
    let el = kui_decision_tree::demo(ui);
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

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.MouseMove,
            x: b.origin.x + b.size.width * 0.5,
            y: b.origin.y + b.size.height * 0.5,
            ..
        },
        "",
    );
}

fn move_away(ui: kui_ui::Ui&) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 1.0, y: 1.0, .. }, "");
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. },
        key_name,
    );
}

fn type_ascii(ui: kui_ui::Ui&, text: const u8[:]) {
    var idx: i64 = 0;
    while idx < text.len {
        ui.push_event_key(
            kui_ui::UiEvent {
                kind: kui_ui::UiEventKind.TextInput,
                codepoint: text[idx],
                ..
            },
            "",
        );
        idx += 1;
    }
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn count_connector_canvas_verts(ui: const kui_ui::Ui&) -> i64, f32, f32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris && nd.layout_bounds.size.width > 100.0 {
            return nd.tri_count as i64, nd.layout_bounds.size.width, nd.layout_bounds.size.height;
        }
        idx += 1;
    }
    return 0, 0.0, 0.0;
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

// 1. Direct port of Rust `decision_tree_selects_branch_custom_path_and_advances`
fn test_rust_unit_decision_tree_selects_branch_custom_path_and_advances() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var t = kui_decision_tree::new("test-decision-tree");
    assert(t.remaining_count() == 3);

    t.choose_branch(0, 0);
    assert(t.confirmed.active);
    assert(t.confirmed.summary == "Roll back to #481 → Post on the status page");
    t.advance_after_confirm();
    assert(t.remaining_count() == 2);

    t.submit_custom("Pause billing webhooks for 15m");
    assert(t.confirmed.active);
    assert(t.confirmed.summary == "Pause billing webhooks for 15m");
    t.advance_after_confirm();
    assert(t.remaining_count() == 1);

    t.reset();
    assert(t.remaining_count() == 3);

    // Verify full typed event payloads
    let evs = t.drain_events();
    assert(evs.len == 3);
    let ok0 = match evs[0] {
        Chosen c => {
            let ch_ok = match c.choice {
                Branch b => b.branch_index == 0 && b.label == "Roll back to #481" && b.has_sub_label && b.sub_label == "Post on the status page",
                _ => false,
            };
            c.decision_id == "incident" && ch_ok
        },
        _ => false,
    };
    let ok1 = match evs[1] {
        Chosen c => {
            let ch_ok = match c.choice {
                Custom cu => cu.instruction == "Pause billing webhooks for 15m",
                _ => false,
            };
            c.decision_id == "dupes" && ch_ok
        },
        _ => false,
    };
    let ok2 = match evs[2] {
        Reset => true,
        _ => false,
    };
    assert(ok0 && ok1 && ok2);
    assert(t.events().len == 0);

    // Verify Rust-style builders
    var effs: kui_decision_tree::BranchConsequence[..3] = [];
    effs.push(kui_decision_tree::consequence_plain("+2 replicas"));
    var brs: kui_decision_tree::DecisionBranch[..4] = [];
    brs.push(
        kui_decision_tree::branch_new("Yes")
            .with_pick(true)
            .with_effects(effs),
    );
    let dec = kui_decision_tree::decision_new("d1", "Ops", "Scale up?")
        .with_risk(kui_decision_tree::DecisionTreeRisk.Medium)
        .with_branches(brs);
    assert(dec.branches.len == 1);
    assert(dec.model == "Opus 5.5");
    assert(dec.risk == kui_decision_tree::DecisionTreeRisk.Medium);
}

// 2. Real inline `kui::Editor` + `kui::input_line` `"Other…"` custom path typing, Return/Confirm submit & Escape cancel
fn test_real_editor_other_custom_path_typing_submit_and_escape() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_decision_tree::new("dt-editor");
    let base = kui_decision_tree::root_eid("dt-editor");
    dt_frame(st, ui, dl, 1280.0, 760.0);

    // Click `"Other…"` button -> opens inline editor and focuses it
    click_eid(ui, kui_decision_tree::other_btn_eid(base));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.other_open);
    assert(st.other_focused);
    assert(ui.is_focused(kui_decision_tree::other_editor_eid(base)));

    // Verify `other_box` widens to `248px` on desktop
    let ob = ui.bounds_of(kui_decision_tree::other_box_eid(base));
    assert(abs(ob.size.width - 248.0) < 2.0);
    assert(kui_ui::drawlist_has_text(dl, "↵ / ⌘↵"));
    assert(kui_ui::drawlist_has_text(dl, "Confirm"));

    // Clicking Confirm with empty text MUST NOT submit an empty custom path!
    click_eid(ui, kui_decision_tree::other_confirm_eid(base));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.confirmed.active);
    assert(st.other_open);

    // Re-focus editor, type real text, verify rendered in DrawList, then press Escape to cancel
    ui.set_focus(kui_decision_tree::other_editor_eid(base), true);
    type_ascii(ui, "Canary to 5%");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.other_editor.value == "Canary to 5%");
    assert(kui_ui::drawlist_has_text(dl, "Canary to 5%"));

    press_key(ui, "Escape");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.other_open);
    assert(!st.confirmed.active);
    assert(ui.is_focused(base));

    // Re-open via digit shortcut `"4"`, clear previous draft via Ctrl+A, type new instruction, submit via Return!
    press_key(ui, "4");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.other_open);
    assert(st.other_focused);
    assert(st.other_editor.value == "Canary to 5%"); // did NOT leak '4' into editor!

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, ctrl: true, .. }, "a");
    type_ascii(ui, "Route checkout to backup gateway");
    press_key(ui, "Return");
    dt_frame(st, ui, dl, 1280.0, 760.0);

    assert(!st.other_open);
    assert(st.confirmed.active);
    assert(st.confirmed.branch_idx == 3);
    assert(st.confirmed.summary == "Route checkout to backup gateway");
    assert(st.other_editor.value.len == 0);
    assert(kui_ui::drawlist_has_text(dl, "Route checkout to backup gateway"));
    assert(kui_ui::drawlist_has_text(dl, "Got it — adapting plan to your custom instruction."));

    // Frame 2 measures confirmed Other leaf bounds and draws BOTH `root -> other` AND `other -> leaf` connectors!
    dt_frame(st, ui, dl, 1280.0, 760.0);
    let other_lf_b = ui.bounds_of(kui_decision_tree::leaf_box_eid(base, 3));
    assert(other_lf_b.size.width > 120.0 && other_lf_b.size.height > 40.0);
    let other_conn_verts, _, _ = count_connector_canvas_verts(ui);
    assert(other_conn_verts > 1100);

    let evs = st.drain_events();
    assert(evs.len == 1);
    let custom_ok = match evs[0] {
        Chosen c => {
            let ch_ok = match c.choice {
                Custom cu => cu.instruction == "Route checkout to backup gateway",
                _ => false,
            };
            c.decision_id == "incident" && ch_ok
        },
        _ => false,
    };
    assert(custom_ok);

    // Advance via `dt-other-adv` button -> moves to decision 1 (`dupes`)
    click_eid(ui, kui_decision_tree::other_adv_btn_eid(base));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.remaining_count() == 2);
    assert(!st.confirmed.active);

    // Now test submitting via `"Confirm"` button click!
    click_eid(ui, kui_decision_tree::other_btn_eid(base));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    type_ascii(ui, "Credit account balance instead");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_decision_tree::other_confirm_eid(base));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.confirmed.active);
    assert(st.confirmed.summary == "Credit account balance instead");
    assert(kui_ui::drawlist_has_text(dl, "Credit account balance instead"));
}

// 3. `DecisionTreeRisk.Low` omits risk badge, custom decisions persist across renders, `with_title` & `with_allow_other(false)`
fn test_low_risk_omits_badge_and_custom_decisions_persist() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var custom_decs: kui_decision_tree::TreeDecision[..5] = [];
    var b_low: kui_decision_tree::DecisionBranch[..4] = [];
    b_low.push(
        kui_decision_tree::branch_new("Keep current font")
            .with_pick(true)
            .with_effect(kui_decision_tree::consequence_plain("Zero layout shift")),
    );
    b_low.push(
        kui_decision_tree::branch_new("Try Inter Variable")
            .with_effect(kui_decision_tree::consequence_plain("+18KB woff2 bundle")),
    );
    custom_decs.push(
        kui_decision_tree::decision_new("low-d", "Design agent", "Switch body font?")
            .with_model("Haiku 4.5")
            .with_risk(kui_decision_tree::DecisionTreeRisk.Low)
            .with_branches(b_low),
    );
    custom_decs.push(
        kui_decision_tree::decision_new("med-d", "Ops agent", "Warm cache?")
            .with_risk(kui_decision_tree::DecisionTreeRisk.Medium)
            .with_branch(kui_decision_tree::branch_new("Yes").with_effect(kui_decision_tree::consequence_plain("Fast"))),
    );

    var st = kui_decision_tree::new("dt-low")
        .with_title("Release gates")
        .with_decisions(custom_decs)
        .with_allow_other(false);
    let base = kui_decision_tree::root_eid("dt-low");

    dt_frame(st, ui, dl, 1280.0, 760.0);
    dt_frame(st, ui, dl, 1280.0, 760.0);

    // Custom title & decision MUST persist across frames (NEVER overwritten with defaults!)
    assert(st.remaining_count() == 2);
    assert(kui_ui::drawlist_has_text(dl, "Release gates"));
    assert(kui_ui::drawlist_has_text(dl, "Switch body font?"));
    assert(!kui_ui::drawlist_has_text(dl, "Checkout errors jumped"));

    // `DecisionTreeRisk.Low` MUST omit risk badge completely (NOT render "Medium risk"!)
    assert(find_node_by_eid(ui, kui_decision_tree::risk_pill_eid(base)) < 0);
    assert(!kui_ui::drawlist_has_text(dl, "Medium risk"));
    assert(!kui_ui::drawlist_has_text(dl, "High risk"));

    // `with_allow_other(false)` hides `"Other…"` row and footer hint shows `1–2`
    assert(find_node_by_eid(ui, kui_decision_tree::other_btn_eid(base)) < 0);
    assert(!kui_ui::drawlist_has_text(dl, "Other…"));
    assert(kui_ui::drawlist_has_text(dl, "1–2"));

    // Step to decision 1 -> `Medium` renders `"Medium risk"` badge!
    click_eid(ui, kui_decision_tree::next_btn_eid(base));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_tree::risk_pill_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Medium risk"));
    assert(!kui_ui::drawlist_has_text(dl, "High risk"));

    // Resolve and reset -> restores caller's custom 2 decisions (NOT default 3!)
    st.choose_branch(0, -1);
    st.advance_after_confirm();
    assert(st.remaining_count() == 1);
    st.reset();
    assert(st.remaining_count() == 2);
    assert(st.decisions[0].id == "low-d");
}

// 4. `so.pick` default sub-option selection (NOT blind `sub_idx = 0`) & confirmed `"branch → sub"` summary
fn test_sub_option_pick_default_and_confirmed_summary() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var subs: kui_decision_tree::DecisionSubOption[..3] = [];
    subs.push(
        kui_decision_tree::sub_option_new("Full rollout", kui_decision_tree::consequence_plain("100% traffic immediately"))
            .with_pick(false),
    );
    subs.push(
        kui_decision_tree::sub_option_new("Canary 5% first", kui_decision_tree::consequence_plain("Safer gradual ramp"))
            .with_pick(true),
    );
    var decs: kui_decision_tree::TreeDecision[..5] = [];
    decs.push(
        kui_decision_tree::decision_new("rollout", "Release agent", "How should I roll out v2.4?")
            .with_branch(
                kui_decision_tree::branch_new("Deploy canary")
                    .with_pick(true)
                    .with_sub_choices("Pick rollout speed", subs),
            ),
    );

    var st = kui_decision_tree::new("dt-sub-pick").with_decisions(decs);
    let base = kui_decision_tree::root_eid("dt-sub-pick");
    dt_frame(st, ui, dl, 1280.0, 760.0);

    // Click primary branch 0 button -> MUST select `so.pick` (index 1: `"Canary 5% first"`), NOT index 0!
    click_eid(ui, kui_decision_tree::branch_btn_eid(base, 0));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.confirmed.active);
    assert(st.confirmed.branch_idx == 0);
    assert(st.confirmed.sub_idx == 1);
    assert(st.confirmed.summary == "Deploy canary → Canary 5% first");
    assert(kui_ui::drawlist_has_text(dl, "Deploy canary → Canary 5% first"));

    let evs = st.drain_events();
    assert(evs.len == 1);
    let picked_ok = match evs[0] {
        Chosen c => match c.choice {
            Branch b => b.branch_index == 0 && b.has_sub_label && b.sub_label == "Canary 5% first",
            _ => false,
        },
        _ => false,
    };
    assert(picked_ok);

    // Reset and click explicit sub-option 0 -> selects index 0 (`"Full rollout"`)
    st.reset();
    let _ = st.drain_events();
    dt_frame(st, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_decision_tree::sub_btn_eid(base, 0, 0));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.confirmed.active);
    assert(st.confirmed.sub_idx == 0);
    assert(st.confirmed.summary == "Deploy canary → Full rollout");
    assert(kui_ui::drawlist_has_text(dl, "Deploy canary → Full rollout"));
}

// 5. Multiple flagged consequences: hover, click isolation, orange border, `"f"` cycling ALL flags & Escape
fn test_multiple_flagged_consequences_and_f_keycap() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var decs: kui_decision_tree::TreeDecision[..5] = [];
    var subs1: kui_decision_tree::DecisionSubOption[..3] = [];
    subs1.push(
        kui_decision_tree::sub_option_new(
            "Force drop",
            kui_decision_tree::consequence_flagged("Drops ", "2 legacy tables", "Backup snapshot is 6h old.")
                .with_source("db/mig-88"),
        ),
    );
    decs.push(
        kui_decision_tree::decision_new("multi-flag", "DBA agent", "Run schema migration?")
            .with_branch(
                kui_decision_tree::branch_new("Online alter")
                    .with_pick(true)
                    .with_effect(
                        kui_decision_tree::consequence_flagged("Locks ", "orders for 40s", "Peak checkout window starts in 15m.")
                            .with_source("pg/locks"),
                    ),
            )
            .with_branch(
                kui_decision_tree::branch_new("Drop legacy")
                    .with_sub_choices("Confirm drop?", subs1),
            ),
    );

    var st = kui_decision_tree::new("dt-flags").with_decisions(decs);
    let base = kui_decision_tree::root_eid("dt-flags");
    dt_frame(st, ui, dl, 1280.0, 760.0);

    let f0_eid = kui_decision_tree::flag_span_eid(base, "e-0-0");
    let f1_eid = kui_decision_tree::flag_span_eid(base, "s-1-0");
    let f0_nd = find_node_by_eid(ui, f0_eid);
    let f1_nd = find_node_by_eid(ui, f1_eid);
    assert(f0_nd >= 0 && f1_nd >= 0);
    // Both flagged spans are interactive buttons with orange bottom border!
    assert(ui.nodes[f0_nd].style.role == kgpui::Role.Button);
    assert(ui.nodes[f0_nd].style.border_widths.bottom == 1.0);
    assert(ui.nodes[f1_nd].style.role == kgpui::Role.Button);
    assert(ui.nodes[f1_nd].style.border_widths.bottom == 1.0);
    // Footer has `"F"` keycap (NO invented `"dt-flag-toggle"` button!)
    assert(kui_ui::drawlist_has_text(dl, "F"));

    // Hover flag 0 -> shows flag 0 note & source; move away -> hides it
    hover_eid(ui, f0_eid);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.active_flag_note.active);
    assert(st.active_flag_note.note == "Peak checkout window starts in 15m.");
    assert(st.active_flag_note.source == "pg/locks");
    assert(kui_ui::drawlist_has_text(dl, "AGENT RISK NOTE"));
    assert(kui_ui::drawlist_has_text(dl, "Peak checkout window starts in 15m."));
    assert(kui_ui::drawlist_has_text(dl, "pg/locks"));

    move_away(ui);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.active_flag_note.active);

    // Click flag 1 (inside sub-option of branch 1) -> pins flag 1 note AND does NOT confirm branch 1!
    click_eid(ui, f1_eid);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.confirmed.active);
    assert(st.active_flag_note.active);
    assert(st.active_flag_note.note == "Backup snapshot is 6h old.");
    assert(st.active_flag_note.source == "db/mig-88");
    assert(st.hovered_branch == 1);

    // Move mouse away -> pinned note stays visible!
    move_away(ui);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.active_flag_note.active);
    assert(kui_ui::drawlist_has_text(dl, "Backup snapshot is 6h old."));

    // Focus tree and press Escape -> dismisses pinned note
    ui.set_focus(base, true);
    press_key(ui, "Escape");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.active_flag_note.active);
    let _ = st.drain_events();

    // Press `"f"` 3 times -> cycles flag 0 -> flag 1 -> closed!
    press_key(ui, "f");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.active_flag_note.active && st.active_flag_note.note == "Peak checkout window starts in 15m.");

    press_key(ui, "f");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.active_flag_note.active && st.active_flag_note.note == "Backup snapshot is 6h old.");

    press_key(ui, "f");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.active_flag_note.active);

    let fevs = st.drain_events();
    assert(fevs.len == 3);
    let f_ok0 = match fevs[0] { FlagNoteShown fn0 => fn0.has_note && fn0.note == "Peak checkout window starts in 15m.", _ => false };
    let f_ok1 = match fevs[1] { FlagNoteShown fn1 => fn1.has_note && fn1.note == "Backup snapshot is 6h old.", _ => false };
    let f_ok2 = match fevs[2] { FlagNoteShown fn2 => !fn2.has_note, _ => false };
    assert(f_ok0 && f_ok1 && f_ok2);
}

// 6. Full keyboard shortcuts (`1`–`5`, `Right`/`j`, `Left`/`k`, `Return`, `Space`, `Escape`) & focus rings
fn test_keyboard_shortcuts_and_focus_rings() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_decision_tree::new("dt-kbd");
    let base = kui_decision_tree::root_eid("dt-kbd");
    dt_frame(st, ui, dl, 1280.0, 760.0);

    // Verify ARIA & focus rings on root and branch buttons
    let root_nd = find_node_by_eid(ui, base);
    let br0_nd = find_node_by_eid(ui, kui_decision_tree::branch_btn_eid(base, 0));
    assert(root_nd >= 0 && br0_nd >= 0);
    assert(ui.nodes[root_nd].style.role == kgpui::Role.Group);
    assert(ui.nodes[root_nd].style.has_focus_ring);
    assert(ui.nodes[br0_nd].style.has_focus_ring);

    ui.set_focus(base, true);
    // `Right` / `j` steps forward; `Left` / `k` steps backward (wrapping)
    press_key(ui, "Right");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.cursor == 1);

    press_key(ui, "j");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.cursor == 2);

    press_key(ui, "k");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.cursor == 1);

    press_key(ui, "Left");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.cursor == 0);

    // Digit `"2"` confirms branch 1 (`Ship a hotfix`)
    press_key(ui, "2");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.confirmed.active && st.confirmed.branch_idx == 1);
    assert(st.confirmed.summary == "Ship a hotfix → Ship right away");

    // `Right` while confirmed advances to next decision!
    press_key(ui, "Right");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.remaining_count() == 2);
    assert(!st.confirmed.active);

    // `Return` on focused `base` chooses Agent's pick (`Cancel the newer ones`)
    press_key(ui, "Return");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.confirmed.active && st.confirmed.branch_idx == 0);
    assert(st.confirmed.summary == "Cancel the newer ones");

    // `Space` while confirmed advances to next decision!
    press_key(ui, "Space");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.remaining_count() == 1);
    assert(!st.confirmed.active);

    // Focus branch 2 button (`Throttle EU traffic 30%`) and press `Return` -> selects branch 2,
    // then focus `"Done"` button and press `Space` -> resolves final decision!
    ui.set_focus(kui_decision_tree::branch_btn_eid(base, 2), true);
    press_key(ui, "Return");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.confirmed.active && st.confirmed.branch_idx == 2);
    assert(st.confirmed.summary == "Throttle EU traffic 30%");

    ui.set_focus(kui_decision_tree::advance_btn_eid(base), true);
    press_key(ui, "Space");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.remaining_count() == 0);

    // Test digit `"5"` on a 4-branch decision + `allow_other = true` -> opens `"Other…"` editor!
    var dec4: kui_decision_tree::TreeDecision[..5] = [];
    dec4.push(
        kui_decision_tree::decision_new("d4", "Router", "Pick 1 of 4")
            .with_branch(kui_decision_tree::branch_new("A").with_effect(kui_decision_tree::consequence_plain("ea")))
            .with_branch(kui_decision_tree::branch_new("B").with_effect(kui_decision_tree::consequence_plain("eb")))
            .with_branch(kui_decision_tree::branch_new("C").with_effect(kui_decision_tree::consequence_plain("ec")))
            .with_branch(kui_decision_tree::branch_new("D").with_effect(kui_decision_tree::consequence_plain("ed"))),
    );
    var st4 = kui_decision_tree::new("dt-kbd5").with_decisions(dec4);
    let base4 = kui_decision_tree::root_eid("dt-kbd5");
    dt_frame(st4, ui, dl, 1280.0, 760.0);
    ui.set_focus(base4, true);
    press_key(ui, "5");
    dt_frame(st4, ui, dl, 1280.0, 760.0);
    assert(st4.other_open && st4.other_focused);
}

// 7. Desktop (`1280x760`) geometry, real bounds-measured connectors (`root->branch` & `branch->leaf`),
//    resting quiet dimming (`0.56`), blue glow shadow on Agent's pick, hover on primary/sub/Other, overlapping app cluster
fn test_desktop_connectors_dimming_glow_hover_and_app_cluster() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 60.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_decision_tree::new("dt-desk");
    let base = kui_decision_tree::root_eid("dt-desk");
    // Frame 1 lays out and measures bounds; Frame 2 paints connectors from real measured bounds!
    dt_frame(st, ui, dl, 1280.0, 760.0);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Embeddable container: NO full-viewport `p.page` backdrop!
    let root_nd = find_node_by_eid(ui, base);
    assert(root_nd >= 0 && ui.nodes[root_nd].style.bg.a < 0.001);

    // Exact Rust desktop geometry: max_w 800, root card 208, primary branch 192
    let wrap_b = ui.bounds_of(kui_decision_tree::width_wrap_eid(base));
    let root_b = ui.bounds_of(kui_decision_tree::root_card_eid(base));
    let br0_b = ui.bounds_of(kui_decision_tree::branch_btn_eid(base, 0));
    let lf0_b = ui.bounds_of(kui_decision_tree::leaf_box_eid(base, 0));
    assert(abs(wrap_b.size.width - 800.0) < 2.0);
    assert(abs(root_b.size.width - 208.0) < 2.0);
    assert(abs(br0_b.size.width - 192.0) < 2.0);
    assert(lf0_b.size.width > 120.0);
    // Gaps: `30px` between root & branch, `26px` between branch & leaf!
    assert(abs(br0_b.origin.x - (root_b.origin.x + root_b.size.width) - 30.0) < 2.5);
    assert(abs(lf0_b.origin.x - (br0_b.origin.x + br0_b.size.width) - 26.0) < 2.5);

    // Real bounds-measured connector canvas covers full stage (NOT synthetic 28x290!) and draws BOTH root->branch & branch->leaf!
    let stage_b = ui.bounds_of(kui_decision_tree::stage_eid(base));
    let verts_rm, cw, ch = count_connector_canvas_verts(ui);
    assert(abs(cw - stage_b.size.width) < 2.0);
    assert(abs(ch - stage_b.size.height) < 2.0);
    // 4 root->branch + 3 branch->leaf = 7 curves (each curve >= ~26 segments * 6 verts = 156 verts -> > 1000 verts!)
    assert(verts_rm > 900);

    // Resting quiet dimming: branch 0 (`pick`) = 1.0, non-pick branches 1, 2, Other = 0.56!
    let r0_nd = find_node_by_eid(ui, kui_decision_tree::branch_row_eid(base, 0));
    let r1_nd = find_node_by_eid(ui, kui_decision_tree::branch_row_eid(base, 1));
    let r2_nd = find_node_by_eid(ui, kui_decision_tree::branch_row_eid(base, 2));
    let r3_nd = find_node_by_eid(ui, kui_decision_tree::branch_row_eid(base, 3));
    assert(r0_nd >= 0 && r1_nd >= 0 && r2_nd >= 0 && r3_nd >= 0);
    assert(abs(ui.nodes[r0_nd].style.opacity - 1.0) < 0.01);
    assert(abs(ui.nodes[r1_nd].style.opacity - 0.56) < 0.02);
    assert(abs(ui.nodes[r2_nd].style.opacity - 0.56) < 0.02);
    assert(abs(ui.nodes[r3_nd].style.opacity - 0.56) < 0.02);

    // Blue glow shadow (`blur == 14.0`) present on `"Agent's pick"` branch!
    var has_blue_glow = false;
    var si: i64 = 0;
    while si < dl.shadows.len {
        if abs(dl.shadows[si].shadow.blur_radius - 14.0) < 0.5 {
            has_blue_glow = true;
            break;
        }
        si += 1;
    }
    assert(has_blue_glow);

    // Overlapping app cluster: size `20px`, second tile has `ml(-3.0)`!
    var has_overlap_tile = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if abs(nd.layout_bounds.size.width - 20.0) < 0.5
            && abs(nd.layout_bounds.size.height - 20.0) < 0.5
            && abs(nd.style.margin.left - (-3.0)) < 0.5
        {
            has_overlap_tile = true;
            break;
        }
        ni += 1;
    }
    assert(has_overlap_tile);

    // Hover detection on: (a) primary branch 1, (b) sub-option `(1, 1)`, AND (c) `"Other…"` row!
    hover_eid(ui, kui_decision_tree::branch_btn_eid(base, 1));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.hovered_branch == 1);
    let r0_dim = find_node_by_eid(ui, kui_decision_tree::branch_row_eid(base, 0));
    let r1_hot = find_node_by_eid(ui, kui_decision_tree::branch_row_eid(base, 1));
    assert(abs(ui.nodes[r0_dim].style.opacity - 0.34) < 0.02);
    assert(abs(ui.nodes[r1_hot].style.opacity - 1.0) < 0.01);

    hover_eid(ui, kui_decision_tree::sub_btn_eid(base, 1, 1));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.hovered_branch == 1);

    hover_eid(ui, kui_decision_tree::other_btn_eid(base));
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.hovered_branch == 3);
    let r3_hot = find_node_by_eid(ui, kui_decision_tree::branch_row_eid(base, 3));
    assert(abs(ui.nodes[r3_hot].style.opacity - 1.0) < 0.01);
}

// 8. Responsive `< 640px` stacked mobile layout (`390x760`) with `border_l_2` vertical spine & zero horizontal overflow
fn test_responsive_stacked_mobile_390x760() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 70.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_decision_tree::new("dt-mob");
    let base = kui_decision_tree::root_eid("dt-mob");
    dt_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Stage switches to Column flex, NO connector canvas, branches_col has `border_l_2` + `pl(16)`!
    let stage_nd = find_node_by_eid(ui, kui_decision_tree::stage_eid(base));
    let bcol_nd = find_node_by_eid(ui, kui_decision_tree::branches_col_eid(base));
    assert(stage_nd >= 0 && bcol_nd >= 0);
    assert(ui.nodes[stage_nd].style.flex_dir == kui_ui::FlexDir.Column);
    assert(abs(ui.nodes[bcol_nd].style.border_widths.left - 2.0) < 0.1);
    assert(abs(ui.nodes[bcol_nd].style.padding.left - 16.0) < 0.1);
    let mob_verts, _, _ = count_connector_canvas_verts(ui);
    assert(mob_verts == 0);
    // Header hides `3 waiting for you` on stacked mobile to avoid crowding
    assert(!kui_ui::drawlist_has_text(dl, "3 waiting for you"));

    // Open `"Other…"` editor at 390px -> still zero horizontal overflow!
    click_eid(ui, kui_decision_tree::other_btn_eid(base));
    dt_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Open flag note at 390px -> still zero horizontal overflow!
    ui.set_focus(base, true);
    press_key(ui, "Escape");
    dt_frame(st, ui, dl, 390.0, 760.0);
    press_key(ui, "f");
    dt_frame(st, ui, dl, 390.0, 760.0);
    assert(st.active_flag_note.active);
    assert_no_horizontal_overflow(ui, 390.0);

    // Confirm branch 0 at 390px -> still zero horizontal overflow!
    press_key(ui, "1");
    dt_frame(st, ui, dl, 390.0, 760.0);
    assert(st.confirmed.active);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 9. Reduced motion (`ui.reduced_motion` & `disabled_motion`) hides pulse dot + stops idle RAF, & auto-expiring toast
fn test_reduced_motion_hides_pulse_and_toast_auto_expires() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }

    // (a) Motion enabled -> pulse draws extra highlighted segments AND requests animation frames!
    ui.reduced_motion = false;
    var st = kui_decision_tree::new("dt-rm");
    let base = kui_decision_tree::root_eid("dt-rm");
    dt_frame(st, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 100.5);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    let verts_motion, _, _ = count_connector_canvas_verts(ui);
    assert(ui.needs_redraw);

    // (b) `ui.reduced_motion = true` -> pulse hidden (strictly fewer vertices!) AND idle RAF stops!
    ui.reduced_motion = true;
    dt_frame(st, ui, dl, 1280.0, 760.0);
    let verts_reduced, _, _ = count_connector_canvas_verts(ui);
    assert(verts_reduced > 0);
    assert(verts_motion > verts_reduced);
    assert(!ui.needs_redraw);

    // (c) `kui::disabled_motion()` (`theme_global_mut().reduced_motion = true`) with `ui.reduced_motion = false` ALSO hides pulse & stops idle RAF!
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    dt_frame(st, ui, dl, 1280.0, 760.0);
    let verts_disabled, _, _ = count_connector_canvas_verts(ui);
    assert(verts_disabled == verts_reduced);
    assert(!ui.needs_redraw);

    // (d) Toast appears on choice and auto-expires after 2.60s!
    st.choose_branch(0, 0);
    kui_ui::set_test_clock(true, 101.0);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_toast);
    assert(find_node_by_eid(ui, kui_decision_tree::toast_eid(base)) >= 0);

    kui_ui::set_test_clock(true, 104.0);
    dt_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_toast);
    assert(find_node_by_eid(ui, kui_decision_tree::toast_eid(base)) < 0);
}

// 10. Loading skeletons, Empty state, All-resolved Replay, Dark theme, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`), & `demo(ui)` slot isolation
fn test_loading_empty_replay_dark_zh_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);
    defer kui::reset_theme();
    ui.reduced_motion = true;

    // Loading state on desktop & mobile
    var st_load = kui_decision_tree::new("dt-load").with_loading(true);
    let base_l = kui_decision_tree::root_eid("dt-load");
    dt_frame(st_load, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_tree::loading_eid(base_l)) >= 0);
    dt_frame(st_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state EN & ZH
    var st_empty = kui_decision_tree::new("dt-empty").with_empty(true);
    let base_e = kui_decision_tree::root_eid("dt-empty");
    dt_frame(st_empty, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_tree::empty_eid(base_e)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No branching decisions waiting"));

    kui::set_ui_language(kui::UiLanguage.Chinese);
    dt_frame(st_empty, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "暂无待拍板的分支决策"));

    // Global `UiLanguage.Chinese` works even when `ui.chinese == false`!
    ui.chinese = false;
    var st_zh = kui_decision_tree::new("dt-zh");
    dt_frame(st_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "智能体决策树"));
    assert(kui_ui::drawlist_has_text(dl, "3 项等待你决策"));
    assert(kui_ui::drawlist_has_text(dl, "高风险"));
    assert(kui_ui::drawlist_has_text(dl, "智能体推荐"));
    assert(kui_ui::drawlist_has_text(dl, "其他路径…"));
    assert(kui_ui::drawlist_has_text(dl, "按数字键选分支"));
    assert(kui_ui::drawlist_has_text(dl, "查看风险注解"));
    assert(kui_ui::drawlist_has_text(dl, "切换"));

    // Resolve all 3 decisions in Dark mode -> celebration screen + Replay button restores queue!
    kui::set_ui_language(kui::UiLanguage.English);
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    ui.dark_mode = true;
    var st_all = kui_decision_tree::new("dt-all");
    let base_a = kui_decision_tree::root_eid("dt-all");
    st_all.choose_branch(0, 0); st_all.advance_after_confirm();
    st_all.choose_branch(0, -1); st_all.advance_after_confirm();
    st_all.choose_branch(0, -1); st_all.advance_after_confirm();
    assert(st_all.remaining_count() == 0);

    dt_frame(st_all, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "All clear"));
    assert(kui_ui::drawlist_has_text(dl, "All branching decisions resolved"));
    assert(kui_ui::drawlist_has_text(dl, "Replay 3 decisions"));

    click_eid(ui, kui_decision_tree::replay_btn_eid(base_a));
    dt_frame(st_all, ui, dl, 1280.0, 760.0);
    assert(st_all.remaining_count() == 3);
    assert(kui_ui::drawlist_has_text(dl, "3 waiting for you"));

    // `demo(ui)` slot isolation across preview_slot 0 and 1
    var ui0 = kui_ui::Ui { reduced_motion: true, preview_slot: 0, .. };
    var ui1 = kui_ui::Ui { reduced_motion: true, preview_slot: 1, .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui0);
    kui::init(ui1);
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);

    let d0_base = kui_decision_tree::root_eid("decision-tree");
    click_eid(ui0, kui_decision_tree::branch_btn_eid(d0_base, 0));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl0, "Next decision →"));
    assert(!kui_ui::drawlist_has_text(dl1, "Next decision →"));
}
