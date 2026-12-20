// Comprehensive parity tests for KUI `conflict-radar` (ConflictRadar):
//   1. Direct port of Rust `line_range_overlap_distinguishes_conflicts_from_disjoint_edits` + `split_dir_file` + `radar_avatar_seed` + `RadarEdit` normalization
//   2. Direct port of Rust `resolving_all_conflicts_enables_merge_branches` + full builders & `drain_events` payloads
//   3. Arbitrary custom datasets: 4-agent 3-conflict (including 3-way single-file overlap) + 0-conflict zero-overlap banner
//   4. `Running` agent status blocking `can_merge()` + `"Waiting for N agents"` header badge + pulse animation
//   5. Column KPI hover popover (Ready/Running, model, 3 rolling counters) & cell tooltip hover (Conflict/Kept/Discarded/Changed, `L.. · N ln`) + spotlight dimming (`0.38`/`0.48`)
//   6. Desktop (`1280x760`) & mobile (`390x760`) responsive layout, card chrome (`max_w 580`, `rounded 10`, `0x1c1c1f`/`0xffffff`, shadow, zebra striping, bold-only-on-overlap), & zero overflow
//   7. Animations (`request_animation_frame`, connector pulse `sin(elapsed/1.5)`, `pro_spring_f32` `32<->12` & `card_op 0.56`, `pro_pill_indicator`, `pro_view_transition`, `pro_check_draw`, `pro_rolling_value`) & `reduced_motion` (`ui.reduced_motion` + `kui::disabled_motion()`)
//   8. Keyboard navigation (`Up`, `Down`, `Left`, `Right`, `Return`, `Space`, `Escape`) & ARIA roles (`Table`, `Row`, `ColumnHeader`, `Cell`, `RadioGroup`, `RadioButton`, `Button`)
//   9. Loading skeleton (`pro_skeleton_bar` x4), empty state + `"Load parallel branches"` CTA, Dark theme, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`), & `demo()` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.conflict_radar;

fn radar_frame(
    cr: kui_conflict_radar::ConflictRadar&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = cr.render(ui);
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
    let el = kui_conflict_radar::demo(ui);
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

fn hsla_close(a: kgpui::Hsla, b: kgpui::Hsla) -> bool {
    let ra = kui_ui::to_rgba(a);
    let rb = kui_ui::to_rgba(b);
    abs(ra.r - rb.r) < 0.02 && abs(ra.g - rb.g) < 0.02 && abs(ra.b - rb.b) < 0.02 && abs(ra.a - rb.a) < 0.02
}

// 1. Direct port of Rust `line_range_overlap_distinguishes_conflicts_from_disjoint_edits` + helpers
fn test_rust_unit_line_range_overlap_distinguishes_conflicts_from_disjoint_edits() {
    var agents: kui_conflict_radar::RadarAgent[..4] = [];
    agents.push(kui_conflict_radar::agent_new("a", "A"));
    agents.push(kui_conflict_radar::agent_new("b", "B"));
    agents.push(kui_conflict_radar::agent_new("c", "C"));

    var disjoint: kui_conflict_radar::RadarEdit[..2] = [];
    disjoint.push(kui_conflict_radar::edit_new("a", 10, 30));
    disjoint.push(kui_conflict_radar::edit_new("c", 80, 110));
    let disjoint_cols = kui_conflict_radar::overlapping_agent_columns(agents, disjoint);
    assert(disjoint_cols.len == 0);

    var overlapping: kui_conflict_radar::RadarEdit[..2] = [];
    overlapping.push(kui_conflict_radar::edit_new("a", 42, 78));
    overlapping.push(kui_conflict_radar::edit_new("b", 54, 92));
    let overlap_cols = kui_conflict_radar::overlapping_agent_columns(agents, overlapping);
    assert(overlap_cols.len == 2);
    assert(overlap_cols[0] == 0 && overlap_cols[1] == 1);

    // Reversed line range normalizes lo..=hi and boundary touching (30 == 30) overlaps
    let rev = kui_conflict_radar::edit_new("c", 95, 30).with_active(true);
    assert(rev.line_start == 30 && rev.line_end == 95 && rev.active);
    var touching: kui_conflict_radar::RadarEdit[..2] = [];
    touching.push(kui_conflict_radar::edit_new("a", 10, 30));
    touching.push(rev);
    let touch_cols = kui_conflict_radar::overlapping_agent_columns(agents, touching);
    assert(touch_cols.len == 2 && touch_cols[0] == 0 && touch_cols[1] == 2);

    // Same-agent multiple edits must NOT self-conflict
    var same_ag: kui_conflict_radar::RadarEdit[..2] = [];
    same_ag.push(kui_conflict_radar::edit_new("b", 10, 40));
    same_ag.push(kui_conflict_radar::edit_new("b", 20, 50));
    assert(kui_conflict_radar::overlapping_agent_columns(agents, same_ag).len == 0);

    // Unsorted edit order still returns sorted column indices [0, 1, 2]
    var three_way: kui_conflict_radar::RadarEdit[..3] = [];
    three_way.push(kui_conflict_radar::edit_new("c", 40, 60));
    three_way.push(kui_conflict_radar::edit_new("a", 35, 45));
    three_way.push(kui_conflict_radar::edit_new("b", 44, 55));
    let tri_cols = kui_conflict_radar::overlapping_agent_columns(agents, three_way);
    assert(tri_cols.len == 3 && tri_cols[0] == 0 && tri_cols[1] == 1 && tri_cols[2] == 2);

    // `split_dir_file` parity
    let d0, f0 = kui_conflict_radar::split_dir_file("src/checkout/payment.ts");
    assert(d0 == "src/checkout/" && f0 == "payment.ts");
    let d1, f1 = kui_conflict_radar::split_dir_file("package.json");
    assert(d1 == "" && f1 == "package.json");
    let d2, f2 = kui_conflict_radar::split_dir_file("/root.k");
    assert(d2 == "/" && f2 == "root.k");

    // `radar_avatar_seed` parity
    let ag_claude = kui_conflict_radar::agent_new("x", "Worker").with_model("Claude Sonnet 4");
    let ag_gem = kui_conflict_radar::agent_new("x", "Worker").with_model("Gemini 3.8");
    let ag_ds = kui_conflict_radar::agent_new("x", "Worker").with_model("DeepSeek-R2");
    let ag_mis = kui_conflict_radar::agent_new("x", "Worker").with_model("Codestral");
    let ag_qwen = kui_conflict_radar::agent_new("x", "Worker").with_model("Qwen3-Coder");
    let ag_llama = kui_conflict_radar::agent_new("x", "Worker").with_model("Llama 4");
    let ag_grok = kui_conflict_radar::agent_new("x", "Worker").with_model("Grok 4");
    let ag_gpt = kui_conflict_radar::agent_new("x", "Worker").with_model("GPT-6 Sol");
    let ag_fb_claude = kui_conflict_radar::agent_new("checkout", "Flow");
    let ag_fb_gem = kui_conflict_radar::agent_new("retries", "Backoff");
    let ag_fb_gpt = kui_conflict_radar::agent_new("billing", "Billing");
    assert(kui_conflict_radar::radar_avatar_seed(ag_claude) == "claude");
    assert(kui_conflict_radar::radar_avatar_seed(ag_gem) == "gemini");
    assert(kui_conflict_radar::radar_avatar_seed(ag_ds) == "deepseek");
    assert(kui_conflict_radar::radar_avatar_seed(ag_mis) == "mistral");
    assert(kui_conflict_radar::radar_avatar_seed(ag_qwen) == "qwen");
    assert(kui_conflict_radar::radar_avatar_seed(ag_llama) == "llama");
    assert(kui_conflict_radar::radar_avatar_seed(ag_grok) == "grok");
    assert(kui_conflict_radar::radar_avatar_seed(ag_gpt) == "gpt");
    assert(kui_conflict_radar::radar_avatar_seed(ag_fb_claude) == "claude");
    assert(kui_conflict_radar::radar_avatar_seed(ag_fb_gem) == "gemini");
    assert(kui_conflict_radar::radar_avatar_seed(ag_fb_gpt) == "gpt");
}

// 2. Direct port of Rust `resolving_all_conflicts_enables_merge_branches` + events + `with_resolved`
fn test_rust_unit_resolving_all_conflicts_enables_merge_branches() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var cr = kui_conflict_radar::new("test-conflict-radar");
    assert(cr.id() == "test-conflict-radar");
    assert(cr.unresolved_conflict_count() == 2);
    assert(!cr.can_merge());
    let sp0, has_sp0 = cr.selected_path();
    assert(has_sp0 && sp0 == "src/checkout/payment.ts");

    // Clean or unknown file cannot be resolved
    assert(!cr.resolve_conflict("src/checkout/receipt.tsx", "checkout"));
    assert(!cr.resolve_conflict("does/not/exist.ts", "checkout"));

    // Resolve first conflict -> auto-focuses next unresolved conflict (`src/lib/stripe.ts`)
    assert(cr.resolve_conflict("src/checkout/payment.ts", "stripe"));
    assert(cr.unresolved_conflict_count() == 1);
    assert(!cr.can_merge());
    let sp1, has_sp1 = cr.selected_path();
    assert(has_sp1 && sp1 == "src/lib/stripe.ts");

    // Resolve second conflict -> enables merge
    assert(cr.resolve_conflict("src/lib/stripe.ts", "retries"));
    assert(cr.unresolved_conflict_count() == 0);
    assert(cr.can_merge());
    assert(cr.resolved().len == 2);
    let r_pay, ok_pay = cr.resolved_for("src/checkout/payment.ts");
    let r_str, ok_str = cr.resolved_for("src/lib/stripe.ts");
    assert(ok_pay && r_pay == "stripe");
    assert(ok_str && r_str == "retries");

    // Merge branches -> disables duplicate merge
    assert(cr.merge_branches());
    assert(cr.is_merged());
    assert(!cr.can_merge());
    assert(!cr.merge_branches());

    // Reset resolutions restores initial unresolved state
    cr.reset_resolutions();
    assert(!cr.is_merged());
    assert(cr.resolved().len == 0);
    assert(cr.unresolved_conflict_count() == 2);
    let sp_reset, has_sp_reset = cr.selected_path();
    assert(has_sp_reset && sp_reset == "src/checkout/payment.ts");

    // Verify drained events match exact sequence and payloads
    let evs = cr.drain_events();
    assert(evs.len == 4);
    let ok0 = match evs[0] { Resolved r => r.path == "src/checkout/payment.ts" && r.agent_id == "stripe", _ => false };
    let ok1 = match evs[1] { Resolved r => r.path == "src/lib/stripe.ts" && r.agent_id == "retries", _ => false };
    let ok2 = match evs[2] { MergeBranches m => m.resolutions.len == 2, _ => false };
    let ok3 = match evs[3] { Reset => true, _ => false };
    assert(ok0 && ok1 && ok2 && ok3);
    assert(cr.events().len == 0);

    // Pre-seeded `with_resolved`
    var pre: kui_conflict_radar::RadarResolution[..2] = [];
    pre.push(kui_conflict_radar::resolution_new("src/checkout/payment.ts", "checkout"));
    pre.push(kui_conflict_radar::resolution_new("src/lib/stripe.ts", "stripe"));
    var seeded = kui_conflict_radar::new("preseeded").with_resolved(pre);
    assert(seeded.unresolved_conflict_count() == 0);
    assert(seeded.can_merge());
}

// 3. Arbitrary 4-agent / 3-conflict (including 3-way single-file overlap) + 0-conflict custom datasets
fn test_arbitrary_four_agent_three_conflict_and_zero_conflict_datasets() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    // 4 custom agents
    var agents4: kui_conflict_radar::RadarAgent[..4] = [];
    agents4.push(kui_conflict_radar::agent_new("alpha", "Alpha").with_model("Claude Opus · feat/alpha").with_color(kui_ui::rgb(0xd97757)));
    agents4.push(kui_conflict_radar::agent_new("beta", "Beta").with_model("GPT-6 · feat/beta").with_color(kui_ui::rgb(0x0190fe)));
    agents4.push(kui_conflict_radar::agent_new("gamma", "Gamma").with_model("Gemini 3.8 · feat/gamma").with_color(kui_ui::rgb(0xa651f0)));
    agents4.push(kui_conflict_radar::agent_new("delta", "Delta").with_model("DeepSeek-R2 · feat/delta").with_color(kui_ui::rgb(0x13b3a0)));

    // 4 custom files with 3 conflicts:
    // - core/router.k: 3-way overlap (alpha, beta, delta)
    // - core/cache.k: clean disjoint
    // - api/auth.k: 2-way overlap (beta, gamma)
    // - api/quota.k: 2-way overlap (gamma, delta)
    var files4: kui_conflict_radar::RadarFile[..4] = [];

    var e_router: kui_conflict_radar::RadarEdit[..3] = [];
    e_router.push(kui_conflict_radar::edit_new("alpha", 10, 45).with_summary("Radix trie dispatch table."));
    e_router.push(kui_conflict_radar::edit_new("beta", 30, 70).with_summary("Static perfect hash lookup."));
    e_router.push(kui_conflict_radar::edit_new("delta", 40, 80).with_summary("Compiled DFA matcher."));
    files4.push(kui_conflict_radar::file_new("core/router.k", e_router));

    var e_cache: kui_conflict_radar::RadarEdit[..2] = [];
    e_cache.push(kui_conflict_radar::edit_new("alpha", 1, 20));
    e_cache.push(kui_conflict_radar::edit_new("delta", 90, 120));
    files4.push(kui_conflict_radar::file_new("core/cache.k", e_cache));

    var e_auth: kui_conflict_radar::RadarEdit[..2] = [];
    e_auth.push(kui_conflict_radar::edit_new("beta", 15, 35).with_summary("Ed25519 bearer tokens."));
    e_auth.push(kui_conflict_radar::edit_new("gamma", 25, 55).with_summary("Rotating HMAC cookies."));
    files4.push(kui_conflict_radar::file_new("api/auth.k", e_auth));

    var e_quota: kui_conflict_radar::RadarEdit[..2] = [];
    e_quota.push(kui_conflict_radar::edit_new("gamma", 5, 25).with_summary("Token bucket per org."));
    e_quota.push(kui_conflict_radar::edit_new("delta", 20, 40).with_summary("Sliding window counter."));
    files4.push(kui_conflict_radar::file_new("api/quota.k", e_quota));

    var cr = kui_conflict_radar::new("four-agent-radar")
        .with_title("Release train")
        .with_agents(agents4)
        .with_files(files4);

    assert(cr.unresolved_conflict_count() == 3);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let base = kui_conflict_radar::root_eid("four-agent-radar");

    // Must render custom title, all 4 agents, all 3 conflict tabs (NOT hardcoded payment.ts/stripe.ts!)
    assert(kui_ui::drawlist_has_text(dl, "Release train"));
    assert(kui_ui::drawlist_has_text(dl, "3 conflicts left"));
    assert(kui_ui::drawlist_has_text(dl, "Alpha"));
    assert(kui_ui::drawlist_has_text(dl, "Beta"));
    assert(kui_ui::drawlist_has_text(dl, "Gamma"));
    assert(kui_ui::drawlist_has_text(dl, "Delta"));
    assert(kui_ui::drawlist_has_text(dl, "router.k"));
    assert(kui_ui::drawlist_has_text(dl, "auth.k"));
    assert(kui_ui::drawlist_has_text(dl, "quota.k"));
    assert(!kui_ui::drawlist_has_text(dl, "payment.ts"));
    assert(kui_ui::drawlist_has_text(dl, "Radix trie dispatch table."));
    assert(kui_ui::drawlist_has_text(dl, "Static perfect hash lookup."));
    assert(kui_ui::drawlist_has_text(dl, "Compiled DFA matcher."));
    assert_no_horizontal_overflow(ui, 1280.0);

    // Click Delta's way card on 3-way conflict `core/router.k` -> auto-advances to `api/auth.k`
    click_eid(ui, kui_conflict_radar::way_card_eid(base, "core/router.k", "delta"));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.unresolved_conflict_count() == 2);
    let sel_a, ok_a = cr.selected_path();
    assert(ok_a && sel_a == "api/auth.k");
    assert(kui_ui::drawlist_has_text(dl, "Ed25519 bearer tokens."));

    // Click `quota.k` conflict tab directly -> switches picker to `api/quota.k`
    click_eid(ui, kui_conflict_radar::ctab_eid(base, "api/quota.k"));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let sel_q, ok_q = cr.selected_path();
    assert(ok_q && sel_q == "api/quota.k");
    assert(kui_ui::drawlist_has_text(dl, "Sliding window counter."));

    // Resolve `api/quota.k` with `gamma` -> auto-advances back to remaining unresolved `api/auth.k`
    click_eid(ui, kui_conflict_radar::way_card_eid(base, "api/quota.k", "gamma"));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.unresolved_conflict_count() == 1);
    let sel_b, ok_b = cr.selected_path();
    assert(ok_b && sel_b == "api/auth.k");

    // Resolve `api/auth.k` with `beta` -> enables Merge branches button
    click_eid(ui, kui_conflict_radar::way_card_eid(base, "api/auth.k", "beta"));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.unresolved_conflict_count() == 0);
    assert(cr.can_merge());
    assert(kui_ui::drawlist_has_text(dl, "Merge branches"));

    // Click Merge branches -> shows Merged + Reset
    click_eid(ui, kui_conflict_radar::merge_btn_eid(base));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.is_merged());
    assert(kui_ui::drawlist_has_text(dl, "Merged"));
    assert(kui_ui::drawlist_has_text(dl, "Reset"));

    // Click Reset -> triggers rolling count back to 3 conflicts left
    click_eid(ui, kui_conflict_radar::reset_btn_eid(base));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(!cr.is_merged());
    assert(cr.unresolved_conflict_count() == 3);
    kui_ui::advance_test_clock(0.35);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "3 conflicts left"));

    // Zero-conflict custom dataset -> zero-overlap banner + Merge branches ready immediately
    var clean_files: kui_conflict_radar::RadarFile[..2] = [];
    var ce0: kui_conflict_radar::RadarEdit[..2] = [];
    ce0.push(kui_conflict_radar::edit_new("alpha", 1, 15));
    ce0.push(kui_conflict_radar::edit_new("beta", 40, 60));
    clean_files.push(kui_conflict_radar::file_new("src/clean_a.k", ce0));
    var ce1: kui_conflict_radar::RadarEdit[..1] = [];
    ce1.push(kui_conflict_radar::edit_new("gamma", 10, 22));
    clean_files.push(kui_conflict_radar::file_new("src/clean_b.k", ce1));

    var zero_cr = kui_conflict_radar::new("zero-conflict")
        .with_agents(agents4)
        .with_files(clean_files);
    assert(zero_cr.unresolved_conflict_count() == 0);
    assert(zero_cr.can_merge());
    radar_frame(zero_cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Watching parallel branches — zero overlapping edits."));
    assert(kui_ui::drawlist_has_text(dl, "Merge branches"));
}

// 4. `Running` agent status blocks `can_merge()` & renders `"Waiting for N agents"`
fn test_running_agent_blocks_merge_and_shows_waiting_badge() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);

    var ags: kui_conflict_radar::RadarAgent[..3] = [];
    ags.push(kui_conflict_radar::agent_new("checkout", "Checkout").with_model("Claude Sonnet").with_status(kui_conflict_radar::RadarAgentStatus.Running));
    ags.push(kui_conflict_radar::agent_new("stripe", "Stripe v2").with_model("GPT-6 Sol").with_status(kui_conflict_radar::RadarAgentStatus.Done));
    ags.push(kui_conflict_radar::agent_new("retries", "Retries").with_model("Gemini 3.8").with_status(kui_conflict_radar::RadarAgentStatus.Running));

    var pre: kui_conflict_radar::RadarResolution[..2] = [];
    pre.push(kui_conflict_radar::resolution_new("src/checkout/payment.ts", "stripe"));
    pre.push(kui_conflict_radar::resolution_new("src/lib/stripe.ts", "retries"));

    var cr = kui_conflict_radar::new("running-radar")
        .with_agents(ags)
        .with_resolved(pre);

    // Even with 0 unresolved conflicts, 2 running agents block merge!
    assert(cr.unresolved_conflict_count() == 0);
    assert(!cr.can_merge());
    assert(!cr.merge_branches());

    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Waiting for 2 agents"));
    assert(!kui_ui::drawlist_has_text(dl, "Merge branches"));
    // Running agents schedule animation frames for avatar pulse
    assert(ui.needs_redraw);

    // Hover running agent column -> KPI popover shows "Running" pill!
    let base = kui_conflict_radar::root_eid("running-radar");
    hover_eid(ui, kui_conflict_radar::head_col_eid(base, 0));
    kui_ui::advance_test_clock(0.25);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Running"));

    // Chinese locale check for waiting badge & popover status
    kui::set_ui_language(kui::UiLanguage.Chinese);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "等待 2 个分支完成"));
    assert(kui_ui::drawlist_has_text(dl, "编写中"));
    kui::set_ui_language(kui::UiLanguage.English);
}

// 5. Column KPI hover popover, cell tooltip hover (Conflict/Kept/Discarded/Changed), & spotlight dimming
fn test_column_kpi_popover_cell_tooltips_and_spotlight_dimming() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);

    var cr = kui_conflict_radar::new("hover-radar");
    let base = kui_conflict_radar::root_eid("hover-radar");
    radar_frame(cr, ui, dl, 1280.0, 760.0);

    // Initially no popover text visible
    assert(!kui_ui::drawlist_has_text(dl, "Claude Sonnet · feat/checkout"));
    assert(!kui_ui::drawlist_has_text(dl, "Ready"));

    // Hover column 0 (`Checkout`) -> KPI popover appears + other cols dim to 0.48 + untouched rows dim to 0.38
    hover_eid(ui, kui_conflict_radar::head_col_eid(base, 0));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.30);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.hovered_agent_col == 0);
    assert(kui_ui::drawlist_has_text(dl, "Claude Sonnet · feat/checkout"));
    assert(kui_ui::drawlist_has_text(dl, "Ready"));
    assert(kui_ui::drawlist_has_text(dl, "files"));
    assert(kui_ui::drawlist_has_text(dl, "open"));
    assert(kui_ui::drawlist_has_text(dl, "kept"));

    // Moving onto the KPI popover itself must keep the column hover open.
    hover_eid(ui, kui_conflict_radar::hcol_pop_hit_eid(base, 0));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.hovered_agent_col == 0);
    assert(kui_ui::drawlist_has_text(dl, "Claude Sonnet · feat/checkout"));

    // Leave the popover so the next cell hover is not covered by the open panel.
    move_away(ui);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    hover_eid(ui, kui_conflict_radar::head_col_eid(base, 0));
    radar_frame(cr, ui, dl, 1280.0, 760.0);

    // Verify spotlight spring targets settled: col 0 = 1.0, col 1 = 0.48, row 0 (touched) = 1.0, row 2 (stripe.ts, untouched by checkout) = 0.38
    let hcol0_op = kui::pro_spring_f32(ui, kui_conflict_radar::hcol_op_eid(base, 0), 1.0, 0.20);
    let hcol1_op = kui::pro_spring_f32(ui, kui_conflict_radar::hcol_op_eid(base, 1), 0.48, 0.20);
    let row0_op = kui::pro_spring_f32(ui, kui_conflict_radar::row_op_eid(base, 0), 1.0, 0.20);
    let row2_op = kui::pro_spring_f32(ui, kui_conflict_radar::row_op_eid(base, 2), 0.38, 0.20);
    assert(abs(hcol0_op - 1.0) < 0.02);
    assert(abs(hcol1_op - 0.48) < 0.02);
    assert(abs(row0_op - 1.0) < 0.02);
    assert(abs(row2_op - 0.38) < 0.02);

    // Close the KPI popover so it cannot cover the conflict cell.
    move_away(ui);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.20);
    radar_frame(cr, ui, dl, 1280.0, 760.0);

    // Hover conflict cell (row 0 `payment.ts`, col 0 `checkout`) -> Conflict tooltip + L42–78 · 37 ln
    hover_eid(ui, kui_conflict_radar::cell_eid(base, 0, 0));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.30);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.hovered_cell_row == 0 && cr.hovered_cell_col == 0);
    assert(kui_ui::drawlist_has_text(dl, "L42–78 ·"));
    assert(kui_ui::drawlist_has_text(dl, "37 ln"));
    assert(kui_ui::drawlist_has_text(dl, "Conflict"));

    // Moving onto the cell tooltip itself must keep the inspection open.
    hover_eid(ui, kui_conflict_radar::cell_pop_hit_eid(base, 0, 0));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.hovered_cell_row == 0 && cr.hovered_cell_col == 0);
    assert(kui_ui::drawlist_has_text(dl, "Conflict"));

    // Hover disjoint clean edit cell (row 3 `tests/checkout.spec.ts`, col 0 `checkout`) -> Changed tooltip + L10–38 · 29 ln
    hover_eid(ui, kui_conflict_radar::cell_eid(base, 3, 0));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.30);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "L10–38 ·"));
    assert(kui_ui::drawlist_has_text(dl, "29 ln"));
    assert(kui_ui::drawlist_has_text(dl, "Changed"));

    // Hover unedited cell (row 1 `receipt.tsx`, col 2 `retries`) -> no cell tooltip text
    hover_eid(ui, kui_conflict_radar::cell_eid(base, 1, 2));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.30);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, " ln"));

    // Resolve `payment.ts` -> pick `stripe`:
    //   col 1 (`stripe`) shows "Kept" tooltip & bar_w = 32
    //   col 0 (`checkout`) shows "Discarded" tooltip & bar_w springs down to 12!
    assert(cr.resolve_conflict("src/checkout/payment.ts", "stripe"));
    // Clicking a cell in row 0 (`payment.ts`) selects `src/checkout/payment.ts` again
    click_eid(ui, kui_conflict_radar::cell_eid(base, 0, 1));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let sp_cell, ok_cell = cr.selected_path();
    assert(ok_cell && sp_cell == "src/checkout/payment.ts");

    // Hover col 1 (`stripe`) header -> KPI popover reflects updated counts (3 files, 1 open, 1 kept)
    hover_eid(ui, kui_conflict_radar::head_col_eid(base, 1));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "GPT-6 Sol · feat/stripe-v2"));
    assert(kui_ui::drawlist_has_text(dl, "kept"));

    move_away(ui);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.20);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    hover_eid(ui, kui_conflict_radar::cell_eid(base, 0, 1));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "L54–92 ·"));
    assert(kui_ui::drawlist_has_text(dl, "39 ln"));
    assert(kui_ui::drawlist_has_text(dl, "Kept"));

    hover_eid(ui, kui_conflict_radar::cell_eid(base, 0, 0));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Discarded"));
    let discarded_bw = kui::pro_spring_f32(ui, kui_conflict_radar::cell_bw_eid(base, 0, 0), 12.0, 0.24);
    let kept_bw = kui::pro_spring_f32(ui, kui_conflict_radar::cell_bw_eid(base, 0, 1), 32.0, 0.24);
    assert(abs(discarded_bw - 12.0) < 0.2);
    assert(abs(kept_bw - 32.0) < 0.2);

    // Move away -> clears hover & closes popovers after exit animation
    move_away(ui);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.hovered_agent_col == -1 && cr.hovered_cell_row == -1);
    assert(!kui_ui::drawlist_has_text(dl, "Discarded"));
}

// 6. Desktop (`1280x760`) & mobile (`390x760`) responsive layout, visual tokens, & zero overflow
fn test_desktop_and_mobile_responsive_layout_and_visual_tokens() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);

    var cr = kui_conflict_radar::new("resp-radar");
    let base = kui_conflict_radar::root_eid("resp-radar");

    // Desktop 1280x760 light mode
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    let card_idx = find_node_by_eid(ui, kui_conflict_radar::card_eid(base));
    assert(card_idx >= 0);
    let card_nd .= ui.nodes[card_idx];
    assert(abs(card_nd.layout_bounds.size.width - 580.0) < 1.5);
    assert(abs(card_nd.style.corners.top_left - 10.0) < 0.1);
    assert(card_nd.style.has_shadow);
    assert(hsla_close(card_nd.style.bg, kui_ui::rgb(0xffffff)));

    // Desktop column width is exact 104.0px
    let col0_b = ui.bounds_of(kui_conflict_radar::head_col_eid(base, 0));
    assert(abs(col0_b.size.width - 104.0) < 1.0);

    // Odd-row zebra striping on row 1 (non-selected odd row) vs transparent on row 4 (non-selected even row)
    let r1_idx = find_node_by_eid(ui, kui_conflict_radar::frow_eid(base, 1));
    let r4_idx = find_node_by_eid(ui, kui_conflict_radar::frow_eid(base, 4));
    assert(r1_idx >= 0 && r4_idx >= 0);
    assert(ui.nodes[r1_idx].style.bg.a > 0.005);
    assert(ui.nodes[r4_idx].style.bg.a < 0.001);

    // File name bold (Medium) ONLY on overlapping rows (`payment.ts`, `stripe.ts`), Regular on clean rows (`receipt.tsx`, `package.json`)
    var saw_pay_med = false;
    var saw_rec_reg = false;
    var saw_pkg_reg = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if nd.payload == kui_ui::NodePayloadKind.Text {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if txt == "payment.ts" && nd.style.text_size > 12.0 {
                assert(nd.style.font_weight == kui_ui::FontWeight.Medium);
                saw_pay_med = true;
            }
            if txt == "receipt.tsx" {
                assert(nd.style.font_weight == kui_ui::FontWeight.Regular);
                saw_rec_reg = true;
            }
            if txt == "package.json" {
                assert(nd.style.font_weight == kui_ui::FontWeight.Regular);
                saw_pkg_reg = true;
            }
        }
        ni += 1;
    }
    assert(saw_pay_med && saw_rec_reg && saw_pkg_reg);

    // Dark mode uses explicit 0x1c1c1f card bg + dark shadow
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let dark_card = find_node_by_eid(ui, kui_conflict_radar::card_eid(base));
    assert(dark_card >= 0);
    assert(hsla_close(ui.nodes[dark_card].style.bg, kui_ui::rgb(0x1c1c1f)));
    assert(ui.nodes[dark_card].style.has_shadow);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::sync_theme_to_ui(ui);

    // Narrow mobile 390x760 -> dynamic col_w < 104px, zero horizontal overflow (including while popover open!)
    radar_frame(cr, ui, dl, 390.0, 760.0);
    radar_frame(cr, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let mob_col0_b = ui.bounds_of(kui_conflict_radar::head_col_eid(base, 0));
    assert(mob_col0_b.size.width > 40.0 && mob_col0_b.size.width < 104.0);
    assert(kui_ui::drawlist_has_text(dl, "payment.ts"));

    // Hover column 0 and last column on 390x760 -> popover must stay inside 390px viewport!
    hover_eid(ui, kui_conflict_radar::head_col_eid(base, 0));
    kui_ui::advance_test_clock(0.25);
    radar_frame(cr, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    hover_eid(ui, kui_conflict_radar::head_col_eid(base, 2));
    kui_ui::advance_test_clock(0.25);
    radar_frame(cr, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Mobile 4-agent stress check -> zero overflow!
    var ags4: kui_conflict_radar::RadarAgent[..4] = [];
    ags4.push(kui_conflict_radar::agent_new("a1", "Alpha"));
    ags4.push(kui_conflict_radar::agent_new("a2", "Beta"));
    ags4.push(kui_conflict_radar::agent_new("a3", "Gamma"));
    ags4.push(kui_conflict_radar::agent_new("a4", "Delta"));
    var f4: kui_conflict_radar::RadarFile[..1] = [];
    var e4: kui_conflict_radar::RadarEdit[..3] = [];
    e4.push(kui_conflict_radar::edit_new("a1", 1, 20).with_summary("Approach one."));
    e4.push(kui_conflict_radar::edit_new("a2", 10, 30).with_summary("Approach two."));
    e4.push(kui_conflict_radar::edit_new("a4", 15, 35).with_summary("Approach four."));
    f4.push(kui_conflict_radar::file_new("src/deep/module/index.ts", e4));
    var mob4 = kui_conflict_radar::new("mob4").with_agents(ags4).with_files(f4);
    radar_frame(mob4, ui, dl, 390.0, 760.0);
    radar_frame(mob4, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 7. Animations, springs (`card_op 0.56`, `bar_w 32->12`), `request_animation_frame`, & `reduced_motion`
fn test_animations_springs_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }

    var cr = kui_conflict_radar::new("anim-radar");
    let base = kui_conflict_radar::root_eid("anim-radar");

    // Motion enabled: open conflicts request animation frame for connector pulse
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    let verts_motion = dl.vertices.len;

    // Resolving payment.ts -> switching back to payment.ts dims non-chosen way card to 0.56 via spring
    assert(cr.resolve_conflict("src/checkout/payment.ts", "stripe"));
    let _ = cr.select_file("src/checkout/payment.ts");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let lost_way = find_node_by_eid(ui, kui_conflict_radar::way_card_eid(base, "src/checkout/payment.ts", "checkout"));
    let kept_way = find_node_by_eid(ui, kui_conflict_radar::way_card_eid(base, "src/checkout/payment.ts", "stripe"));
    assert(lost_way >= 0 && kept_way >= 0);
    assert(abs(ui.nodes[lost_way].style.opacity - 0.56) < 0.02);
    assert(abs(ui.nodes[kept_way].style.opacity - 1.0) < 0.02);

    // Resolve all conflicts & settle springs -> RAF stops spinning!
    assert(cr.resolve_conflict("src/lib/stripe.ts", "retries"));
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(1.0);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(1.0);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Reduced motion via `ui.reduced_motion = true`: open conflicts do NOT spin RAF and omit pulse overlay
    var rm_cr = kui_conflict_radar::new("rm-radar-ui");
    let rm_base = kui_conflict_radar::root_eid("rm-radar-ui");
    ui.reduced_motion = true;
    radar_frame(rm_cr, ui, dl, 1280.0, 760.0);
    radar_frame(rm_cr, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    // Fewer connector pulse vertices under reduced motion (pulse glow skipped)
    assert(dl.vertices.len < verts_motion);

    // Under reduced motion, way card opacity & discarded bar width snap immediately on the first frame
    assert(rm_cr.resolve_conflict("src/checkout/payment.ts", "stripe"));
    let _ = rm_cr.select_file("src/checkout/payment.ts");
    radar_frame(rm_cr, ui, dl, 1280.0, 760.0);
    let rm_lost = find_node_by_eid(ui, kui_conflict_radar::way_card_eid(rm_base, "src/checkout/payment.ts", "checkout"));
    assert(rm_lost >= 0);
    assert(abs(ui.nodes[rm_lost].style.opacity - 0.56) < 0.01);
    ui.reduced_motion = false;

    // Reduced motion via global `kui::theme_global_mut().reduced_motion = true` also stops RAF
    kui::theme_global_mut().reduced_motion = true;
    var rm_cr2 = kui_conflict_radar::new("rm-radar-global");
    radar_frame(rm_cr2, ui, dl, 1280.0, 760.0);
    radar_frame(rm_cr2, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
}

// 8. Keyboard navigation (`Up`/`Down`/`Left`/`Right`/`Return`/`Space`/`Escape`) & ARIA roles
fn test_keyboard_navigation_and_aria_roles() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 60.0);
    defer kui_ui::set_test_clock(false);

    var cr = kui_conflict_radar::new("kbd-radar");
    let base = kui_conflict_radar::root_eid("kbd-radar");
    radar_frame(cr, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles & tab_index & focus rings
    let tbl_idx = find_node_by_eid(ui, kui_conflict_radar::matrix_grid_eid(base));
    let hrow_idx = find_node_by_eid(ui, kui_conflict_radar::matrix_head_row_eid(base));
    let hcol_idx = find_node_by_eid(ui, kui_conflict_radar::head_col_eid(base, 0));
    let frow0_idx = find_node_by_eid(ui, kui_conflict_radar::frow_eid(base, 0));
    let cell00_idx = find_node_by_eid(ui, kui_conflict_radar::cell_eid(base, 0, 0));
    let rg_idx = find_node_by_eid(ui, kui_conflict_radar::ways_group_eid(base));
    let rb_idx = find_node_by_eid(ui, kui_conflict_radar::way_card_eid(base, "src/checkout/payment.ts", "checkout"));
    let tab0_idx = find_node_by_eid(ui, kui_conflict_radar::ctab_eid(base, "src/checkout/payment.ts"));

    assert(tbl_idx >= 0 && ui.nodes[tbl_idx].style.role == kgpui::Role.Table);
    assert(hrow_idx >= 0 && ui.nodes[hrow_idx].style.role == kgpui::Role.Row);
    assert(hcol_idx >= 0 && ui.nodes[hcol_idx].style.role == kgpui::Role.ColumnHeader);
    assert(frow0_idx >= 0 && ui.nodes[frow0_idx].style.role == kgpui::Role.Row && ui.nodes[frow0_idx].style.tab_index == 0);
    assert(cell00_idx >= 0 && ui.nodes[cell00_idx].style.role == kgpui::Role.Cell);
    assert(rg_idx >= 0 && ui.nodes[rg_idx].style.role == kgpui::Role.RadioGroup);
    assert(rb_idx >= 0 && ui.nodes[rb_idx].style.role == kgpui::Role.RadioButton && ui.nodes[rb_idx].style.tab_index == 0 && ui.nodes[rb_idx].style.has_focus_ring);
    assert(tab0_idx >= 0 && ui.nodes[tab0_idx].style.role == kgpui::Role.Button && ui.nodes[tab0_idx].style.checked);

    // Down switches selected conflict from payment.ts -> stripe.ts
    press_key(ui, "Down");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let sp_dn, ok_dn = cr.selected_path();
    assert(ok_dn && sp_dn == "src/lib/stripe.ts");

    // Up switches back to payment.ts
    press_key(ui, "Up");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let sp_up, ok_up = cr.selected_path();
    assert(ok_up && sp_up == "src/checkout/payment.ts");

    // Left/Right while focused on a conflict switcher tab cycles conflict tabs
    ui.set_focus(kui_conflict_radar::ctab_eid(base, "src/checkout/payment.ts"), true);
    press_key(ui, "Right");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let sp_tr, ok_tr = cr.selected_path();
    assert(ok_tr && sp_tr == "src/lib/stripe.ts");
    assert(ui.is_focused(kui_conflict_radar::ctab_eid(base, "src/lib/stripe.ts")));
    press_key(ui, "Left");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let sp_tl, ok_tl = cr.selected_path();
    assert(ok_tl && sp_tl == "src/checkout/payment.ts");
    ui.clear_focus();

    // Right moves focus across radio cards (0 -> 1: `stripe`), then Return activates it -> resolves payment.ts!
    press_key(ui, "Right");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_conflict_radar::way_card_eid(base, "src/checkout/payment.ts", "checkout")));

    press_key(ui, "Right");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_conflict_radar::way_card_eid(base, "src/checkout/payment.ts", "stripe")));

    press_key(ui, "Return");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    let r_pay, ok_pay = cr.resolved_for("src/checkout/payment.ts");
    assert(ok_pay && r_pay == "stripe");
    assert(cr.unresolved_conflict_count() == 1);

    // Now on `src/lib/stripe.ts`: Left focuses last way (`retries`), Space activates it -> resolves stripe.ts!
    press_key(ui, "Left");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_conflict_radar::way_card_eid(base, "src/lib/stripe.ts", "retries")));

    press_key(ui, "Space");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.unresolved_conflict_count() == 0);
    assert(cr.can_merge());

    // Focus Merge button & press Return -> merges branches!
    ui.set_focus(kui_conflict_radar::merge_btn_eid(base), true);
    press_key(ui, "Return");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.is_merged());

    // Hover column header then press Escape -> dismisses hover popover & clears focus
    hover_eid(ui, kui_conflict_radar::head_col_eid(base, 0));
    kui_ui::advance_test_clock(0.25);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.hovered_agent_col == 0);

    press_key(ui, "Escape");
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    radar_frame(cr, ui, dl, 1280.0, 760.0);
    assert(cr.hovered_agent_col == -1);
    assert(ui.focused_eid == 0);
    assert(!kui_ui::drawlist_has_text(dl, "Claude Sonnet · feat/checkout"));
}

// 9. Loading skeletons, empty state + "Load parallel branches", EN/ZH (`ui.chinese` & `UiLanguage`), & `demo()` isolation
fn test_loading_empty_bilingual_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 70.0);
    defer kui_ui::set_test_clock(false);

    // Loading state renders 4 shimmer skeleton bars and requests RAF
    var load_cr = kui_conflict_radar::new("load-radar").with_loading(true);
    let load_base = kui_conflict_radar::root_eid("load-radar");
    radar_frame(load_cr, ui, dl, 1280.0, 760.0);
    let load_idx = find_node_by_eid(ui, kui_conflict_radar::loading_eid(load_base));
    assert(load_idx >= 0);
    assert(ui.nodes[load_idx].child_count == 4);
    assert(ui.needs_redraw);
    assert(!kui_ui::drawlist_has_text(dl, "payment.ts"));

    // Loading also fits 390x760 with zero overflow
    radar_frame(load_cr, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state + "Load parallel branches" CTA restores defaults
    var empty_cr = kui_conflict_radar::new("empty-radar").with_empty(true);
    let empty_base = kui_conflict_radar::root_eid("empty-radar");
    radar_frame(empty_cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "No parallel branches"));
    assert(kui_ui::drawlist_has_text(dl, "Load parallel branches"));
    assert(find_node_by_eid(ui, kui_conflict_radar::empty_eid(empty_base)) >= 0);

    click_eid(ui, kui_conflict_radar::seed_radar_eid(empty_base));
    radar_frame(empty_cr, ui, dl, 1280.0, 760.0);
    assert(!empty_cr.empty);
    assert(kui_ui::drawlist_has_text(dl, "payment.ts"));
    assert(kui_ui::drawlist_has_text(dl, "2 conflicts left"));

    // Empty agents/files also populate defaults when clicking CTA
    var no_agents: kui_conflict_radar::RadarAgent[..1] = [];
    var no_files: kui_conflict_radar::RadarFile[..1] = [];
    var blank_cr = kui_conflict_radar::new("blank-radar").with_agents(no_agents).with_files(no_files);
    let blank_base = kui_conflict_radar::root_eid("blank-radar");
    radar_frame(blank_cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Load parallel branches"));
    click_eid(ui, kui_conflict_radar::seed_radar_eid(blank_base));
    radar_frame(blank_cr, ui, dl, 1280.0, 760.0);
    assert(blank_cr.agents.len == 3 && blank_cr.files.len == 6);

    // Bilingual ZH via `kui::UiLanguage.Chinese`
    var zh_cr = kui_conflict_radar::new("zh-radar");
    kui::set_ui_language(kui::UiLanguage.Chinese);
    radar_frame(zh_cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "多分支并行冲突雷达"));
    assert(kui_ui::drawlist_has_text(dl, "变更文件"));
    assert(kui_ui::drawlist_has_text(dl, "结账流"));
    assert(kui_ui::drawlist_has_text(dl, "幂等重试"));
    assert(kui_ui::drawlist_has_text(dl, "选择保留的修改方案"));
    assert(kui_ui::drawlist_has_text(dl, "剩余 2 处冲突待解"));

    // `with_title` clears default Chinese title; `with_title_zh` restores localized title
    var custom_t = kui_conflict_radar::new("custom-t").with_title("Custom Radar");
    radar_frame(custom_t, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Custom Radar"));
    var custom_t_zh = custom_t.with_title_zh("自定义雷达");
    radar_frame(custom_t_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "自定义雷达"));

    // Bilingual ZH via `ui.chinese = true` even when global UiLanguage is English
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    radar_frame(zh_cr, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "多分支并行冲突雷达"));
    assert(kui_ui::drawlist_has_text(dl, "结账流"));
    ui.chinese = false;

    // Legacy argument-order compatibility overload `render(ui, cr)`
    var leg_cr = kui_conflict_radar::new("legacy-order");
    ui.begin_frame(1280.0, 760.0);
    let leg_el = kui_conflict_radar::render(ui, leg_cr);
    let leg_root = kui_ui::div(ui).size_full().child(leg_el);
    kui_ui::finish_frame(ui, dl, leg_root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Parallel work"));

    // `demo(ui)` multi-slot isolation
    var ui_a = kui_ui::Ui { .. };
    var dl_a = kui_ui::DrawList { .. };
    kui::init(ui_a);
    ui_a.preview_slot = 0;
    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl_a, "Parallel work"));
    assert(kui_ui::drawlist_has_text(dl_a, "2 conflicts left"));

    let slot0_base = kui_conflict_radar::root_eid("conflict-radar");
    click_eid(ui_a, kui_conflict_radar::way_card_eid(slot0_base, "src/checkout/payment.ts", "stripe"));
    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl_a, "1 conflict left"));

    // Slot 1 stays completely unaffected (still 2 conflicts left)
    var ui_b = kui_ui::Ui { .. };
    var dl_b = kui_ui::DrawList { .. };
    kui::init(ui_b);
    ui_b.preview_slot = 1;
    demo_frame(ui_b, dl_b, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl_b, "2 conflicts left"));
}

fn main() {
    test_rust_unit_line_range_overlap_distinguishes_conflicts_from_disjoint_edits();
    test_rust_unit_resolving_all_conflicts_enables_merge_branches();
    test_arbitrary_four_agent_three_conflict_and_zero_conflict_datasets();
    test_running_agent_blocks_merge_and_shows_waiting_badge();
    test_column_kpi_popover_cell_tooltips_and_spotlight_dimming();
    test_desktop_and_mobile_responsive_layout_and_visual_tokens();
    test_animations_springs_and_reduced_motion();
    test_keyboard_navigation_and_aria_roles();
    test_loading_empty_bilingual_and_demo_isolation();
    print("conflict_radar_test: ALL 9 SUITES PASSED\n");
}
