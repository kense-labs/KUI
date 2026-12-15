// Comprehensive parity tests for KUI `root-cause-tree` (RootCauseTree):
//   1. Direct 1:1 port of Rust unit test `root_cause_tree_evaluates_and_or_gates_and_steps_to_confirmation`
//   2. Critical initial state parity (`demo_step == 0`, `Investigating`, `Stripe errors` focused,
//      `CARD_H == 84.0`, Stripe/GitHub real artwork, `+ 1` badge, ARIA `Role.Group`/`Role.Status`/`focus_ring`)
//   3. Generic recursive/arena OR/AND fault-tree evaluator & layout on arbitrary custom trees
//   4. Multi-file chips (`coupon`, `cart-drops`), complete 4-line diff on `sent-amount` (with `, currency: "usd"`),
//      monospace `FontFamily.Mono` on file chips/source/diff lines with wrapping (NOT `.truncate()`), and `pro_fold`
//   5. Ruled-out node `0.55` icon-box opacity, muted fallback icons, and `0.58` resting card opacity
//   6. Connected-branch hover spotlight (`hovered_id`, `collect_cause_chain_mask`, `rc-op`/`rc-lk`/`rc-lks`/`rc-gt`),
//      clicking selected node keeps selection, and `Escape` clears selection
//   7. Step / Auto / Pause / Fix it / Retry from here / Reset interactions, auto-advance hold timing,
//      and overlay `pro_timed_toast` (zero layout height push, expires cleanly under `rm`)
//   8. `loading` skeleton & `empty` state + interactive `"Load sample diagnosis"` CTA
//   9. Responsive desktop (`1280x760`, `max_w <= 720`, 2D tree) & mobile (`390x760 < 580`, narrow indented list,
//      padded & unpadded, ZERO horizontal overflow), Dark/Light shadows, and EN/ZH copy (`12 项中 4 项失败`, `+ 1`)
//  10. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) & backwards-compatible `render_root_cause_tree`

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.root_cause_tree;

fn rct_frame(
    m: kui_root_cause_tree::RootCauseTree&,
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

fn rct_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_root_cause_tree::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn rct_compat_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    id_name: const u8[:],
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_root_cause_tree::render_root_cause_tree(ui, id_name);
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

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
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

fn find_text_node_containing(ui: const kui_ui::Ui&, needle: const u8[:]) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if str_contains(ui.node_str(nd.data_offset, nd.data_len), needle) { return idx as i32; }
        }
        idx += 1;
    }
    -1
}

fn subtree_has_svg_containing(ui: const kui_ui::Ui&, root_idx: i32, needle: const u8[:]) -> bool {
    if root_idx < 0 { return false; }
    var stack: i32[..256] = [];
    stack.resize(1, 0);
    stack[0] = root_idx;
    while stack.len > 0 {
        let top = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[top];
        if nd.payload == kui_ui::NodePayloadKind.Svg && nd.data_len > 0 {
            if str_contains(ui.node_str(nd.data_offset, nd.data_len), needle) {
                return true;
            }
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 {
                let n = stack.len + 1;
                stack.resize(n, 0);
                stack[n - 1] = ch;
            }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    false
}

fn subtree_has_opacity_near(ui: const kui_ui::Ui&, root_idx: i32, target_op: f32) -> bool {
    if root_idx < 0 { return false; }
    var stack: i32[..256] = [];
    stack.resize(1, 0);
    stack[0] = root_idx;
    while stack.len > 0 {
        let top = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        if abs(ui.nodes[top].style.opacity - target_op) < 0.02 {
            return true;
        }
        var ch = ui.nodes[top].first_child;
        while ch >= 0 {
            if stack.len < 256 {
                let n = stack.len + 1;
                stack.resize(n, 0);
                stack[n - 1] = ch;
            }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    false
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

// 1. Direct 1:1 port of Rust unit test `root_cause_tree_evaluates_and_or_gates_and_steps_to_confirmation`
fn test_rust_unit_evaluates_and_or_gates_and_steps_to_confirmation() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var rct = kui_root_cause_tree::new("test-root-cause-tree");
    assert(rct.demo_step == 0);
    assert(rct.live);
    assert(!rct.is_root_cause_confirmed());

    // Advance 4 steps (0 -> 1 -> 2 -> 3 -> 4) so both AND children confirm!
    var step_i: i64 = 0;
    while step_i < 4 {
        rct.step_investigation();
        step_i += 1;
    }
    assert(rct.demo_step == 4);
    assert(rct.is_root_cause_confirmed());

    rct.trigger_action("sent-amount", kui_root_cause_tree::RootCauseAction.Fix);
    rct.reset();
    assert(rct.demo_step == 0);
    assert(!rct.is_root_cause_confirmed());

    // Verify emitted event sequence: 4 InvestigationStep + 1 ActionTriggered + 1 Reset
    let evs = rct.drain_events();
    assert(evs.len == 6);
    let step4_ok = match evs[3] {
        InvestigationStep d => d.step == 4,
        _ => false,
    };
    let act_ok = match evs[4] {
        ActionTriggered d => d.cause_id == "sent-amount" && d.action == kui_root_cause_tree::RootCauseAction.Fix,
        _ => false,
    };
    let rst_ok = match evs[5] {
        Reset => true,
        _ => false,
    };
    assert(step4_ok);
    assert(act_ok);
    assert(rst_ok);

    // Verify AND gate requires ALL children before lighting causal path
    let partial_and = kui_root_cause_tree::cause_node_new("top", "Failure")
        .with_gate(kui_root_cause_tree::CauseGate.And)
        .with_child(kui_root_cause_tree::cause_node_new("c1", "A").with_status(kui_root_cause_tree::CauseStatus.Confirmed))
        .with_child(kui_root_cause_tree::cause_node_new("c2", "B").with_status(kui_root_cause_tree::CauseStatus.RuledOut));
    let custom = kui_root_cause_tree::new("custom-rct").with_failure(partial_and);
    assert(!custom.is_root_cause_confirmed());
    assert(!custom.live);
}

// 2. Critical initial state parity (demo_step == 0, Stripe & GitHub artwork, CARD_H == 84, ARIA)
fn test_initial_demo_step_zero_visual_and_state_parity() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var rct = kui_root_cause_tree::new("rct-init");
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    rct_frame(rct, ui, dl, 1280.0, 760.0);

    // Must start at step 0 (Investigating, NOT confirmed step 4!)
    assert(rct.demo_step == 0);
    assert(!rct.is_root_cause_confirmed());
    assert(ui_has_exact_text(ui, "Root cause"));
    assert(ui_has_exact_text(ui, "Investigating"));
    assert(!ui_has_exact_text(ui, "Root cause found"));
    assert(ui_has_text(ui, "5 hypotheses"));
    assert(ui_has_text(ui, "0 ruled out"));
    assert(ui_has_exact_text(ui, "4 of 12"));
    assert(ui_has_exact_text(ui, "OR"));
    assert(ui_has_exact_text(ui, "AND"));
    assert(ui_has_exact_text(ui, "+ 1"));

    // Bottom evidence panel automatically follows Checking leaf `stripe-err`
    assert(ui_has_exact_text(ui, "Checking this hypothesis now…"));
    assert(ui_has_exact_text(ui, "logs/stripe.log"));
    assert(ui_has_exact_text(ui, "LOG"));
    assert(ui_has_text(ui, "POST /v1/checkout/sessions -> 200 OK (164ms)"));

    // Verify CARD_H == 84.0 on desktop hypothesis cards
    let base = kui_root_cause_tree::root_eid("rct-init");
    let fail_b = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "failure"));
    let coup_b = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "coupon"));
    let strp_b = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "stripe-err"));
    let stal_b = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "stale-fix"));
    assert(abs(fail_b.size.height - 84.0) < 0.5);
    assert(abs(coup_b.size.height - 84.0) < 0.5);
    assert(abs(strp_b.size.height - 84.0) < 0.5);
    assert(abs(stal_b.size.height - 84.0) < 0.5);

    // Real Stripe `#635BFF` artwork on `coupon` & `stripe-err`, and GitHub Octocat on `stale-fix`!
    let coup_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "coupon"));
    let strp_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "stripe-err"));
    let stal_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "stale-fix"));
    assert(subtree_has_svg_containing(ui, coup_idx, "#635BFF"));
    assert(subtree_has_svg_containing(ui, strp_idx, "#635BFF"));
    assert(subtree_has_svg_containing(ui, stal_idx, "<title>Github</title>"));

    // ARIA roles & focus_ring check
    let root_idx = find_node_by_eid(ui, base);
    let ev_idx = find_node_by_eid(ui, kui_root_cause_tree::ev_panel_eid(base));
    assert(root_idx >= 0);
    assert(ev_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Group);
    assert(ui.nodes[root_idx].aria_len > 0);
    assert(ui.nodes[ev_idx].style.role == kgpui::Role.Status);
    assert(ui.nodes[coup_idx].style.has_focus_ring);
    assert(ui.nodes[coup_idx].style.role == kgpui::Role.Button);
}

// 3. Generic recursive/arena OR/AND fault-tree evaluator & layout on arbitrary custom trees
fn test_custom_arbitrary_or_and_trees() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    // 4-level custom tree: Root(OR) -> [BranchA(AND -> [Leaf1(Confirmed), SubOr(OR -> [G1(RuledOut), G2(Confirmed)])]), BranchB(Open)]
    let sub_or = kui_root_cause_tree::cause_node_new("sub-or", "Token expiry")
        .with_gate(kui_root_cause_tree::CauseGate.Or)
        .with_child(kui_root_cause_tree::cause_node_new("g1", "Clock skew").with_status(kui_root_cause_tree::CauseStatus.RuledOut))
        .with_child(
            kui_root_cause_tree::cause_node_new("g2", "TTL zero")
                .with_status(kui_root_cause_tree::CauseStatus.Confirmed)
                .with_file("auth/ttl.rs")
                .with_verdict("Default TTL was set to 0s in staging env.")
                .with_evidence(
                    kui_root_cause_tree::cause_evidence_new("Diff", "- ttl: 0\n+ ttl: 3600")
                        .with_source("auth/ttl.rs:12"),
                ),
        );
    let branch_a = kui_root_cause_tree::cause_node_new("branch-a", "Auth pipeline")
        .with_gate(kui_root_cause_tree::CauseGate.And)
        .with_child(kui_root_cause_tree::cause_node_new("leaf1", "Key loaded").with_status(kui_root_cause_tree::CauseStatus.Confirmed))
        .with_child(sub_or);
    let branch_b = kui_root_cause_tree::cause_node_new("branch-b", "DNS blip")
        .with_status(kui_root_cause_tree::CauseStatus.Open);
    let custom_root = kui_root_cause_tree::cause_node_new("api-500", "API 500 spike")
        .with_detail("18 of 40")
        .with_gate(kui_root_cause_tree::CauseGate.Or)
        .with_child(branch_a)
        .with_child(branch_b);

    var rct = kui_root_cause_tree::new("custom-4lvl")
        .with_title("Incident #42")
        .with_failure(custom_root);
    assert(rct.is_root_cause_confirmed());
    let f = rct.current_failure();
    assert(f.id == "api-500");
    assert(f.descendants.len == 6);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    rct_frame(rct, ui, dl, 1280.0, 760.0);

    assert(ui_has_exact_text(ui, "Incident #42"));
    assert(ui_has_exact_text(ui, "API 500 spike"));
    assert(ui_has_exact_text(ui, "TTL zero"));
    assert(ui_has_exact_text(ui, "Root cause found"));
    // Demo Step/Auto buttons are hidden for custom trees!
    let base = kui_root_cause_tree::root_eid("custom-4lvl");
    assert(find_node_by_eid(ui, kui_root_cause_tree::step_btn_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_root_cause_tree::live_btn_eid(base)) < 0);
    // All 6 custom cards laid out at 4 depths (max_y = 3*(84+44)+84 = 468)
    let g2_b = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "g2"));
    let root_b = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "api-500"));
    assert(g2_b.origin.y > root_b.origin.y + 300.0);

    // Single-child tree should NOT render any OR/AND gate badge
    let single_child_tree = kui_root_cause_tree::node_new("r0", "Single root")
        .with_files(["pkg/a.ts", "pkg/b.ts", "pkg/c.ts"])
        .with_children([
            kui_root_cause_tree::node_new("c0", "Only child")
                .with_status(kui_root_cause_tree::CauseStatus.Confirmed)
                .with_evidence(kui_root_cause_tree::evidence_new("Log", "ok")),
        ]);
    var rct_single = kui_root_cause_tree::new("custom-1ch").with_failure(single_child_tree);
    assert(rct_single.is_root_cause_confirmed());
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    rct_frame(rct_single, ui2, dl2, 1280.0, 760.0);
    assert(!ui_has_exact_text(ui2, "OR"));
    assert(!ui_has_exact_text(ui2, "AND"));
    assert(ui_has_exact_text(ui2, "+ 2"));
    // Clicking root exposes all 3 files in the evidence panel
    let base1 = kui_root_cause_tree::root_eid("custom-1ch");
    click_eid(ui2, kui_root_cause_tree::rcnode_eid(base1, "r0"));
    rct_frame(rct_single, ui2, dl2, 1280.0, 760.0);
    assert(ui_has_exact_text(ui2, "pkg/a.ts"));
    assert(ui_has_exact_text(ui2, "pkg/b.ts"));
    assert(ui_has_exact_text(ui2, "pkg/c.ts"));
}

// 4. Multi-file chips, complete 4-line diff on `sent-amount`, monospace font with wrapping (NOT truncate)
fn test_multi_file_chips_full_diff_and_monospace_wrapping() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var rct = kui_root_cause_tree::new("rct-files").with_demo_step(4).with_live(false);
    let base = kui_root_cause_tree::root_eid("rct-files");

    // Step 4 defaults to inspecting `sent-amount`: verify FULL 4-line diff including `, currency: "usd"`!
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "- return { amount_off: promo.rate, currency: \"usd\" };"));
    assert(ui_has_text(ui, "+ return promo.kind === \"percent\""));
    assert(ui_has_text(ui, "+   ? { percent_off: promo.rate }"));
    assert(ui_has_text(ui, "+   : { amount_off: promo.rate, currency: \"usd\" };"));

    // Verify monospace font & wrapping (NO `.truncate()`) on file chip, source, and diff line
    let diff_idx = find_text_node_containing(ui, ": { amount_off: promo.rate, currency: \"usd\" };");
    let src_idx = find_text_node_containing(ui, "src/checkout/coupon.ts:42");
    let chip_idx = find_text_node_containing(ui, "src/checkout/coupon.ts");
    assert(diff_idx >= 0 && src_idx >= 0 && chip_idx >= 0);
    assert(ui.nodes[diff_idx].style.font_family == kui_ui::FontFamily.Mono);
    assert(!ui.nodes[diff_idx].style.truncate);
    assert(!ui.nodes[diff_idx].style.whitespace_nowrap);
    assert(ui.nodes[src_idx].style.font_family == kui_ui::FontFamily.Mono);
    assert(ui.nodes[chip_idx].style.font_family == kui_ui::FontFamily.Mono);

    // Click `coupon` -> must show BOTH `src/checkout/coupon.ts` AND `src/cart/total.ts`!
    click_eid(ui, kui_root_cause_tree::rcnode_eid(base, "coupon"));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "src/checkout/coupon.ts"));
    assert(ui_has_exact_text(ui, "src/cart/total.ts"));

    // Click `cart-drops` -> must show BOTH `src/cart/total.ts` AND `src/cart/session.ts` + diff!
    click_eid(ui, kui_root_cause_tree::rcnode_eid(base, "cart-drops"));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "src/cart/total.ts"));
    assert(ui_has_exact_text(ui, "src/cart/session.ts"));
    assert(ui_has_text(ui, "applyActiveCoupon(sumLineItems(state.items), state.coupon)"));
}

// 5. Ruled-out node `0.55` icon-box opacity, muted fallback icon, and `0.58` resting card opacity
fn test_ruled_out_icon_opacity_and_muted_fallback() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var rct = kui_root_cause_tree::new("rct-ruled").with_demo_step(2).with_live(false);
    let base = kui_root_cause_tree::root_eid("rct-ruled");

    rct_frame(rct, ui, dl, 1280.0, 760.0);

    let strp_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "stripe-err"));
    let stal_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "stale-fix"));
    assert(strp_idx >= 0 && stal_idx >= 0);

    // Resting card opacity for non-selected RuledOut is 0.58
    assert(abs(ui.nodes[strp_idx].style.opacity - 0.58) < 0.02);
    assert(abs(ui.nodes[stal_idx].style.opacity - 0.58) < 0.02);

    // Icon box inside ruled-out card has opacity 0.55
    assert(subtree_has_opacity_near(ui, strp_idx, 0.55));
    assert(subtree_has_opacity_near(ui, stal_idx, 0.55));

    // Ruled-out `stripe-err` & `stale-fix` switch from colorful brand artwork to muted fallback icons!
    assert(!subtree_has_svg_containing(ui, strp_idx, "#635BFF"));
    assert(!subtree_has_svg_containing(ui, stal_idx, "<title>Github</title>"));
}

// 6. Connected-branch hover spotlight, clicking selected node keeps selection, and Escape clears selection
fn test_hover_spotlight_connected_chain_and_escape_clear() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var rct = kui_root_cause_tree::new("rct-spot").with_demo_step(4).with_live(false);
    let base = kui_root_cause_tree::root_eid("rct-spot");

    rct_frame(rct, ui, dl, 1280.0, 760.0);

    // Hover `sent-amount`: chain = {failure, coupon, sent-amount} -> 1.0; off-chain `cart-drops` -> 0.34, `stripe-err` (ruled out) -> 0.28!
    hover_eid(ui, kui_root_cause_tree::rcnode_eid(base, "sent-amount"));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.has_hovered && rct.hovered_id == "sent-amount");

    let fail_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "failure"));
    let coup_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "coupon"));
    let sent_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "sent-amount"));
    let cart_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "cart-drops"));
    let strp_idx = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "stripe-err"));
    assert(abs(ui.nodes[fail_idx].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[coup_idx].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[sent_idx].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[cart_idx].style.opacity - 0.34) < 0.02);
    assert(abs(ui.nodes[strp_idx].style.opacity - 0.28) < 0.02);

    // Move away clears hover spotlight
    move_away(ui);
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(!rct.has_hovered);
    let cart_idx2 = find_node_by_eid(ui, kui_root_cause_tree::rcnode_eid(base, "cart-drops"));
    assert(abs(ui.nodes[cart_idx2].style.opacity - 1.0) < 0.02);

    // Clicking `stale-fix` selects it; clicking `stale-fix` AGAIN keeps it selected (does NOT toggle off!)
    click_eid(ui, kui_root_cause_tree::rcnode_eid(base, "stale-fix"));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.has_selected && rct.selected_id == "stale-fix");

    click_eid(ui, kui_root_cause_tree::rcnode_eid(base, "stale-fix"));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.has_selected && rct.selected_id == "stale-fix");

    // Pressing Escape clears selection back to active auto-focus (`sent-amount` at step 4)
    move_away(ui);
    press_key(ui, "Escape");
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(!rct.has_selected);
    assert(ui_has_text(ui, "20% promo code was passed as amount_off: 20"));
}

// 7. Step / Auto / Pause / Action / Reset + auto-advance + toast expiry under reduced motion
fn test_step_auto_pause_action_reset_and_toast_expiry_under_rm() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    kui::theme_global_mut().reduced_motion = false;

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var rct = kui_root_cause_tree::new("rct-flow");
    let base = kui_root_cause_tree::root_eid("rct-flow");

    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.demo_step == 0 && rct.live);

    // Auto-advance after 2.15s -> step 1
    kui_ui::set_test_clock(true, 202.2);
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.demo_step == 1);

    // Click `Pause` -> stops live auto-advance
    click_eid(ui, kui_root_cause_tree::live_btn_eid(base));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(!rct.live);
    assert(ui_has_exact_text(ui, "Auto"));

    kui_ui::set_test_clock(true, 210.0);
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.demo_step == 1);

    // Click `Step check` 3 times -> reaches confirmed step 4 with Fix it / Retry from here
    click_eid(ui, kui_root_cause_tree::step_btn_eid(base));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.demo_step == 2);
    click_eid(ui, kui_root_cause_tree::step_btn_eid(base));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.demo_step == 3);
    click_eid(ui, kui_root_cause_tree::step_btn_eid(base));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.demo_step == 4);
    assert(rct.is_root_cause_confirmed());
    assert(ui_has_exact_text(ui, "Fix it"));
    assert(ui_has_exact_text(ui, "Retry from here"));

    // Enable reduced motion (`ui.reduced_motion = true`) and trigger `Fix it` toast
    ui.reduced_motion = true;
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    let h_before = ui.bounds_of(base).size.height;

    click_eid(ui, kui_root_cause_tree::fix_btn_eid(base));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.has_toast);
    assert(ui_has_exact_text(ui, "Queued patch for root cause"));
    // Overlay toast causes ZERO layout height push!
    let h_with_toast = ui.bounds_of(base).size.height;
    assert(abs(h_with_toast - h_before) < 1.0);
    let t_idx = find_node_by_eid(ui, kui_root_cause_tree::toast_eid(base));
    assert(t_idx >= 0 && ui.nodes[t_idx].style.overlay_layer);
    assert(ui.needs_redraw);

    // Advance 2.7s under reduced motion -> toast MUST expire cleanly (not stuck forever!)
    move_away(ui);
    kui_ui::set_test_clock(true, 212.8);
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(!rct.has_toast);
    assert(!ui_has_exact_text(ui, "Queued patch for root cause"));

    // Click `Retry from here` -> shows Retry toast & expires cleanly under `disabled_motion` too
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    click_eid(ui, kui_root_cause_tree::retry_btn_eid(base));
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(rct.has_toast);
    assert(ui_has_exact_text(ui, "Re-running verification from node"));
    move_away(ui);
    kui_ui::set_test_clock(true, 216.0);
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(!rct.has_toast);
}

// 8. Loading skeleton & empty state + interactive CTA
fn test_loading_skeleton_and_empty_state_with_cta() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var rct_load = kui_root_cause_tree::new("rct-load").with_loading(true);
    let base_l = kui_root_cause_tree::root_eid("rct-load");

    // Desktop & mobile loading skeleton: busy == true and zero horizontal overflow
    rct_frame(rct_load, ui, dl, 1280.0, 760.0);
    let load_idx = find_node_by_eid(ui, base_l);
    assert(load_idx >= 0 && ui.nodes[load_idx].style.busy);
    assert_no_horizontal_overflow(ui, 1280.0);

    rct_frame(rct_load, ui, dl, 390.0, 760.0, 16.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state + interactive `"Load sample diagnosis"` CTA
    var ui_e = kui_ui::Ui { .. };
    var dl_e = kui_ui::DrawList { .. };
    var rct_empty = kui_root_cause_tree::new("rct-empty").with_empty(true);
    let base_e = kui_root_cause_tree::root_eid("rct-empty");
    rct_frame(rct_empty, ui_e, dl_e, 1280.0, 760.0);
    assert(ui_has_exact_text(ui_e, "No failed run to diagnose"));
    assert(ui_has_exact_text(ui_e, "Load sample diagnosis"));

    click_eid(ui_e, kui_root_cause_tree::restore_rct_eid(base_e));
    rct_frame(rct_empty, ui_e, dl_e, 1280.0, 760.0);
    assert(!rct_empty.empty);
    assert(rct_empty.demo_step == 0);
    assert(ui_has_exact_text(ui_e, "Checkout tests failing"));
}

// 9. Desktop (1280x760) + Mobile (390x760 < 580 narrow list), Dark/Light, and ZH localization
fn test_desktop_mobile_narrow_responsive_and_zh_dark() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    defer kui::theme_global_mut().set_mode(kui::ThemeMode.Light);

    var ui = kui_ui::Ui { .. };
    ui.dark_mode = true;
    var dl = kui_ui::DrawList { .. };
    var rct = kui_root_cause_tree::new("rct-resp");
    let base = kui_root_cause_tree::root_eid("rct-resp");

    // Desktop 1280x760: 2D fault tree layout (`OR` & `AND` gates, max_w <= 720, zero overflow)
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "OR"));
    assert(ui_has_exact_text(ui, "AND"));
    let ev_b = ui.bounds_of(kui_root_cause_tree::ev_panel_eid(base));
    assert(ev_b.size.width <= 720.5);
    let ev_idx = find_node_by_eid(ui, kui_root_cause_tree::ev_panel_eid(base));
    assert(ui.nodes[ev_idx].style.has_shadow);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Mobile 390x760 (unpadded & padded): switches cleanly to `narrow < 580` indented list!
    rct_frame(rct, ui, dl, 390.0, 760.0, 0.0);
    rct_frame(rct, ui, dl, 390.0, 760.0, 0.0);
    assert(!ui_has_exact_text(ui, "OR"));
    assert(!ui_has_exact_text(ui, "AND"));
    let fail_mb = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "failure"));
    let coup_mb = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "coupon"));
    let strp_mb = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "stripe-err"));
    let sent_mb = ui.bounds_of(kui_root_cause_tree::rcnode_eid(base, "sent-amount"));
    // Progressive indentation: depth 0 < depth 1 (+16) < depth 2 (+32), stacked vertically!
    assert(abs((coup_mb.origin.x - fail_mb.origin.x) - 16.0) < 1.5);
    assert(abs((sent_mb.origin.x - fail_mb.origin.x) - 32.0) < 1.5);
    assert(coup_mb.origin.y > fail_mb.origin.y + 60.0);
    assert(strp_mb.origin.y > coup_mb.origin.y + 60.0);
    assert(sent_mb.origin.y > strp_mb.origin.y + 60.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Mobile 390x760 padded (px_pad 16) at step 4 (long diff lines must wrap, ZERO overflow!)
    rct.demo_step = 4;
    rct_frame(rct, ui, dl, 390.0, 760.0, 16.0);
    rct_frame(rct, ui, dl, 390.0, 760.0, 16.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Verify animated causal connector pulse emits trailing comet vertices when motion is enabled vs reduced
    kui_ui::set_test_clock(true, 100.5);
    var ui_anim = kui_ui::Ui { .. };
    var dl_anim = kui_ui::DrawList { .. };
    var rct_anim = kui_root_cause_tree::new("rct-pulse").with_demo_step(4).with_live(false);
    rct_frame(rct_anim, ui_anim, dl_anim, 1280.0, 760.0);
    let verts_with_comet = ui_anim.custom_verts.len;

    var ui_rm = kui_ui::Ui { .. };
    ui_rm.reduced_motion = true;
    var dl_rm = kui_ui::DrawList { .. };
    var rct_rm = kui_root_cause_tree::new("rct-pulse-rm").with_demo_step(4).with_live(false);
    rct_frame(rct_rm, ui_rm, dl_rm, 1280.0, 760.0);
    let verts_no_comet = ui_rm.custom_verts.len;
    assert(verts_with_comet > verts_no_comet);

    // Verify embedded narrow container (500px inside 1280px viewport) switches to narrow indented list via measured_width!
    var ui_emb = kui_ui::Ui { .. };
    var dl_emb = kui_ui::DrawList { .. };
    var rct_emb = kui_root_cause_tree::new("rct-emb").with_live(false);
    var f_i: i64 = 0;
    while f_i < 2 {
        ui_emb.begin_frame(1280.0, 760.0);
        let el_emb = kui_root_cause_tree::render(ui_emb, rct_emb);
        let wrap_emb = kui_ui::div(ui_emb).w_full().min_h(760.0).flex_col()
            .child(kui_ui::div(ui_emb).w(500.0).flex_col().child(el_emb));
        kui_ui::finish_frame(ui_emb, dl_emb, wrap_emb.idx);
        ui_emb.clear_events();
        f_i += 1;
    }
    assert(!ui_has_exact_text(ui_emb, "OR"));
    assert(!ui_has_exact_text(ui_emb, "AND"));

    // Chinese localization via `ui.chinese = true` AND `kui::UiLanguage.Chinese` (`12 项中 4 项失败`, `根因诊断树`, `已定位根因`, `5 项假设 · `, `已排除 2 项`)
    // Advance clock > 0.28s so `pro_rolling_value` settles from 0 -> 2!
    kui_ui::set_test_clock(true, 100.4);
    ui.chinese = true;
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "根因诊断树"));
    assert(ui_has_exact_text(ui, "12 项中 4 项失败"));
    ui.chinese = false;

    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    rct_frame(rct, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "根因诊断树"));
    assert(ui_has_exact_text(ui, "结账测试套件失败"));
    assert(ui_has_exact_text(ui, "12 项中 4 项失败"));
    assert(ui_has_exact_text(ui, "已定位根因"));
    assert(ui_has_text(ui, "5 项假设"));
    assert(ui_has_text(ui, "已排除 2 项"));
    assert(ui_has_exact_text(ui, "自动修复"));
    assert(ui_has_exact_text(ui, "从此处重试"));
}

// 10. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) & `render_root_cause_tree`
fn test_demo_session_isolation_and_compat_entry() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var ui0 = kui_ui::Ui { preview_slot: 0, .. };
    var ui1 = kui_ui::Ui { preview_slot: 1, .. };
    var dl = kui_ui::DrawList { .. };

    // Both slots start cleanly at step 0 (`Investigating`)
    rct_demo_frame(ui0, dl, 1280.0, 760.0);
    rct_demo_frame(ui1, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui0, "Investigating"));
    assert(ui_has_exact_text(ui1, "Investigating"));

    // Step slot 0 forward via click -> slot 1 MUST remain isolated at step 0!
    let base0 = kui_root_cause_tree::root_eid("root-cause-tree");
    click_eid(ui0, kui_root_cause_tree::step_btn_eid(base0));
    rct_demo_frame(ui0, dl, 1280.0, 760.0);
    // Advance clock > 0.28s so rolling ruled-out count finishes rolling 0 -> 1
    kui_ui::set_test_clock(true, 300.35);
    rct_demo_frame(ui0, dl, 1280.0, 760.0);
    rct_demo_frame(ui1, dl, 1280.0, 760.0);
    assert(ui_has_text(ui0, "1 ruled out"));
    assert(ui_has_text(ui1, "0 ruled out"));

    // Fresh Ui session on slot 0 resets demo cleanly back to step 0 via `begin_demo`
    var ui0_fresh = kui_ui::Ui { preview_slot: 0, .. };
    rct_demo_frame(ui0_fresh, dl, 1280.0, 760.0);
    assert(ui_has_text(ui0_fresh, "0 ruled out"));

    // Backwards-compatible `render_root_cause_tree(ui, id_name)` works cleanly
    var ui_compat = kui_ui::Ui { preview_slot: 2, .. };
    rct_compat_frame(ui_compat, dl, "custom-compat-id", 1280.0, 760.0);
    assert(ui_has_exact_text(ui_compat, "Checkout tests failing"));
    assert(ui_has_exact_text(ui_compat, "Investigating"));
}
