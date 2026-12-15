// Comprehensive parity tests for KUI `permission-request` (PermissionRequest):
//   1. Direct port of Rust `format_remaining_grant_renders_clean_tabular_text` (EN + ZH)
//   2. Direct port of Rust `permission_request_grants_revokes_and_blocks_destructive_always` + events
//   3. All 3 risk tiers (`Safe`, `Risky`, `Destructive`): badges, blocking `Always` in API & UI, red Allow
//   4. Custom builders (`with_agent`, `with_duration_mins`, `with_preview`, `with_preview_limit`,
//      `"{N} more"` / `"Show less"` `pro_fold`, custom snippets, empty preview, `with_decision`)
//   5. Monospace `.font_mono()` verification on preview diff metas (`+12`, `−4`, `us-east-1`)
//      & expanded diff snippet lines, `border_l_2()` on reason, & card shadow
//   6. Real keyboard shortcuts (`Left`/`Right` skipping blocked `Always` on `Destructive`, `Return`,
//      `Escape`, `Space` preview toggle) + ARIA (`Role.Dialog`, `Role.RadioButton`/`aria_toggled`)
//      + sliding `pro_pill_indicator` + focus isolation
//   7. Responsive layout at desktop (`1280x760`), mobile (`390x760`), & narrow (`320x760`, `cw < 340`:
//      hides `Esc`, stretches buttons `flex_1()`, reason `ml(56) -> ml(16)`, responsive draining bar)
//   8. Animations (`pro_fold` ask/resolved & item snippets, live timed countdown + auto-expiry,
//      floating `.overlay()` auto-expiring toast with zero card shift, & reduced motion)
//   9. Loading skeletons, empty state, dark mode, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`),
//      compatibility overloads, & session-isolated `demo(ui)` across `preview_slot` 0 & 1.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.permission_request;

fn req_frame(
    req: kui_permission_request::PermissionRequest&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = req.render(ui);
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
    let el = kui_permission_request::demo(ui);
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            ..
        },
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

fn find_text_cmd_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return idx; }
        idx += 1;
    }
    -1
}

fn has_text_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    find_text_cmd_exact(dl, needle) >= 0
}

fn has_red_quad_in_bounds(dl: const kui_ui::DrawList&, area: kui_ui::Bounds) -> bool {
    let cx = area.origin.x + area.size.width * 0.5;
    let cy = area.origin.y + area.size.height * 0.5;
    var idx: i64 = 0;
    while idx < dl.quads.len {
        let q = dl.quads[idx];
        let in_x = cx >= q.rect.origin.x && cx <= q.rect.origin.x + q.rect.size.width;
        let in_y = cy >= q.rect.origin.y && cy <= q.rect.origin.y + q.rect.size.height;
        // Red hue sits near 0.0 / 1.0 (h <= 0.06 || h >= 0.94) with high saturation & solid alpha
        let is_red = (q.fill.h <= 0.06 || q.fill.h >= 0.94) && q.fill.s > 0.60 && q.fill.a > 0.80;
        if in_x && in_y && is_red {
            return true;
        }
        idx += 1;
    }
    false
}

// 1. Direct port of Rust unit test `format_remaining_grant_renders_clean_tabular_text`
fn test_format_remaining_grant_renders_clean_tabular_text() {
    assert(kui_permission_request::format_remaining_grant(3598, false) == "59 min 58s left");
    assert(kui_permission_request::format_remaining_grant(42, false) == "42s left");
    // Default `zh = false` overload + leading zero padding + zero/negative clamping + Chinese
    assert(kui_permission_request::format_remaining_grant(3598) == "59 min 58s left");
    assert(kui_permission_request::format_remaining_grant(65, false) == "1 min 05s left");
    assert(kui_permission_request::format_remaining_grant(0, false) == "0s left");
    assert(kui_permission_request::format_remaining_grant(-12, false) == "0s left");
    assert(kui_permission_request::format_remaining_grant(3598, true) == "剩余 59 分 58 秒");
    assert(kui_permission_request::format_remaining_grant(65, true) == "剩余 1 分 05 秒");
    assert(kui_permission_request::format_remaining_grant(42, true) == "剩余 42 秒");
}

// 2. Direct port of Rust GPUI test `permission_request_grants_revokes_and_blocks_destructive_always`
fn test_permission_request_grants_revokes_and_blocks_destructive_always() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var req = kui_permission_request::new("test-permission-request");
    assert(req.id() == "test-permission-request");
    assert(req.scope() == kui_permission_request::PermissionScope.Timed);
    let _, has_d0 = req.decision();
    assert(!has_d0);

    req.allow();
    let d1, has_d1 = req.decision();
    assert(has_d1 && d1.allowed && d1.scope == kui_permission_request::PermissionScope.Timed && !d1.expired);

    req.revoke();
    let _, has_d2 = req.decision();
    assert(!has_d2);

    req.set_scope(kui_permission_request::PermissionScope.Always);
    assert(req.scope() == kui_permission_request::PermissionScope.Always);

    // Check emitted event stream: DecisionChanged(Some), DecisionChanged(None), ScopeChanged(Always)
    assert(req.events().len == 3);
    let evs = req.drain_events();
    assert(evs.len == 3);
    assert(req.events().len == 0);
    assert(match evs[0] { DecisionChanged dc => dc.has_decision && dc.decision.allowed && dc.decision.scope == kui_permission_request::PermissionScope.Timed, _ => false });
    assert(match evs[1] { DecisionChanged dc => !dc.has_decision, _ => false });
    assert(match evs[2] { ScopeChanged sc => sc.scope == kui_permission_request::PermissionScope.Always, _ => false });

    // Destructive blocks `Always` in constructor (`with_scope`), `with_risk`, AND `set_scope`!
    var destructive = kui_permission_request::new("test-destructive")
        .with_risk(kui_permission_request::PermissionRisk.Destructive)
        .with_scope(kui_permission_request::PermissionScope.Always);
    assert(destructive.scope() == kui_permission_request::PermissionScope.Once);
    destructive.set_scope(kui_permission_request::PermissionScope.Always);
    assert(destructive.scope() == kui_permission_request::PermissionScope.Once);
    assert(destructive.events().len == 0); // Ignored no-op emits nothing

    // Setting `Always` first and then `with_risk(Destructive)` also clamps down to `Once`
    var escalated = kui_permission_request::new("test-escalated")
        .with_scope(kui_permission_request::PermissionScope.Always)
        .with_risk(kui_permission_request::PermissionRisk.Destructive);
    assert(escalated.scope() == kui_permission_request::PermissionScope.Once);
    let avail = escalated.available_scopes();
    assert(avail.len == 2);
    assert(avail[0] == kui_permission_request::PermissionScope.Once);
    assert(avail[1] == kui_permission_request::PermissionScope.Timed);
}

// 3. All 3 risk tiers (`Safe`, `Risky`, `Destructive`) in UI
fn test_all_three_risk_tiers_ui() {
    kui_ui::set_test_clock(true, 150.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // A) Safe: no Risky/Destructive badge, all 3 scopes rendered
    var safe_req = kui_permission_request::new("safe-req")
        .with_risk(kui_permission_request::PermissionRisk.Safe);
    let safe_base = kui_permission_request::req_base_eid("safe-req");
    req_frame(safe_req, ui, dl);
    assert(!has_text_exact(dl, "Risky"));
    assert(!has_text_exact(dl, "Destructive"));
    assert(find_node_by_eid(ui, kui_permission_request::scope_pill_eid(safe_base, kui_permission_request::PermissionScope.Once)) >= 0);
    assert(find_node_by_eid(ui, kui_permission_request::scope_pill_eid(safe_base, kui_permission_request::PermissionScope.Timed)) >= 0);
    assert(find_node_by_eid(ui, kui_permission_request::scope_pill_eid(safe_base, kui_permission_request::PermissionScope.Always)) >= 0);

    // B) Risky (default): amber "Risky" badge + 3 scopes
    var risky_req = kui_permission_request::new("risky-req");
    req_frame(risky_req, ui, dl);
    assert(has_text_exact(dl, "Risky"));
    assert(!has_text_exact(dl, "Destructive"));

    // C) Destructive: red "Destructive" badge, `Always` pill OMITTED, Allow button painted RED!
    var dest_req = kui_permission_request::new("dest-req")
        .with_action("drop staging database")
        .with_risk(kui_permission_request::PermissionRisk.Destructive)
        .with_scope(kui_permission_request::PermissionScope.Always);
    let dest_base = kui_permission_request::req_base_eid("dest-req");
    req_frame(dest_req, ui, dl);
    assert(has_text_exact(dl, "Destructive"));
    assert(!has_text_exact(dl, "Risky"));
    assert(find_node_by_eid(ui, kui_permission_request::scope_pill_eid(dest_base, kui_permission_request::PermissionScope.Once)) >= 0);
    assert(find_node_by_eid(ui, kui_permission_request::scope_pill_eid(dest_base, kui_permission_request::PermissionScope.Timed)) >= 0);
    assert(find_node_by_eid(ui, kui_permission_request::scope_pill_eid(dest_base, kui_permission_request::PermissionScope.Always)) < 0);
    assert(!has_text_exact(dl, "Always"));
    assert(has_text_exact(dl, "Allow once"));

    let allow_b = ui.bounds_of(kui_permission_request::allow_btn_eid(dest_base));
    assert(has_red_quad_in_bounds(dl, allow_b));
}

// 4. Custom duration_mins, custom agent/target/action, preview_limit + `"{N} more"` / `"Show less"` fold, & empty preview
fn test_custom_builders_duration_and_preview_limit_fold() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var custom_items: kui_permission_request::PermissionPreviewItem[..5] = [];
    custom_items.push(kui_permission_request::new("p1", "infra/vpc.tf").with_meta("+18 -6").with_icon(kui::ProIcon.Code));
    custom_items.push(kui_permission_request::new("p2", "infra/db.tf").with_meta("$140.00").with_icon(kui::ProIcon.Bolt));
    custom_items.push(kui_permission_request::new("p3", "infra/iam.tf").with_meta("eu-west-1").with_icon(kui::ProIcon.Shield));
    custom_items.push(kui_permission_request::new("p4", "infra/dns.tf").with_icon(kui::ProIcon.Globe));
    custom_items.push(kui_permission_request::new("p5", "infra/cdn.tf").with_meta("+4 -0").with_icon(kui::ProIcon.Code));

    var req = kui_permission_request::new("custom-req")
        .with_agent("Deployer", "Claude Sonnet 4")
        .with_action("apply terraform plan")
        .with_target("prod-eu", "aws")
        .with_reason("Approved change ticket CHG-4421.")
        .with_preview_title("Planned changes")
        .with_preview(custom_items)
        .with_preview_limit(2)
        .with_duration_mins(15)
        .with_scope(kui_permission_request::PermissionScope.Timed);

    let base = kui_permission_request::req_base_eid("custom-req");
    req_frame(req, ui, dl);

    assert(has_text_exact(dl, "Deployer"));
    assert(has_text_exact(dl, "apply terraform plan"));
    assert(has_text_exact(dl, "prod-eu · Claude Sonnet 4"));
    assert(has_text_exact(dl, "Approved change ticket CHG-4421."));
    assert(has_text_exact(dl, "Planned changes"));
    assert(has_text_exact(dl, "5"));
    assert(has_text_exact(dl, "15 min"));
    assert(has_text_exact(dl, "Allow for 15 min"));
    assert(has_text_exact(dl, "Expires automatically in 15 minutes — revocable anytime."));

    // Only first 2 items visible; 3 hidden behind `"3 more"`
    assert(has_text_exact(dl, "infra/vpc.tf"));
    assert(has_text_exact(dl, "infra/db.tf"));
    assert(!has_text_exact(dl, "infra/iam.tf"));
    assert(has_text_exact(dl, "3 more"));

    // Click `"3 more"` -> expands all 5, switches button to `"Show less"`, emits `PreviewExpanded(true)`
    click_eid(ui, kui_permission_request::more_btn_eid(base));
    req_frame(req, ui, dl);
    assert(req.is_preview_expanded());
    assert(has_text_exact(dl, "infra/iam.tf"));
    assert(has_text_exact(dl, "infra/dns.tf"));
    assert(has_text_exact(dl, "infra/cdn.tf"));
    assert(has_text_exact(dl, "Show less"));
    let evs1 = req.drain_events();
    assert(evs1.len == 1);
    assert(match evs1[0] { PreviewExpanded pe => pe.expanded, _ => false });

    // Click item p4 (no meta) -> expands generic fallback snippet `"infra/dns.tf · impact verified"` in MONOSPACE!
    click_eid(ui, kui_permission_request::prev_item_eid(base, 3));
    req_frame(req, ui, dl);
    assert(req.is_item_expanded(3));
    let fb_idx = find_text_cmd_exact(dl, "infra/dns.tf · impact verified");
    assert(fb_idx >= 0);
    assert(dl.texts[fb_idx].family == kui_ui::FontFamily.Mono);

    // Click `"Show less"` -> collapses overflow & emits `PreviewExpanded(false)`
    click_eid(ui, kui_permission_request::more_btn_eid(base));
    req_frame(req, ui, dl);
    assert(!req.is_preview_expanded());
    assert(!has_text_exact(dl, "infra/iam.tf"));
    assert(has_text_exact(dl, "3 more"));

    // `Space` key on dialog root toggles overflow preview fold when `preview.len > preview_limit`!
    ui.set_focus(base, true);
    press_key(ui, "Space");
    req_frame(req, ui, dl);
    assert(req.is_preview_expanded());
    assert(has_text_exact(dl, "Show less"));
    press_key(ui, "Space");
    req_frame(req, ui, dl);
    assert(!req.is_preview_expanded());
    assert(has_text_exact(dl, "3 more"));

    // Grant with custom 15-min duration -> status row shows `"Allowed for 15 min"` & `"15 min 00s left · prod-eu"`
    req.allow(true);
    req_frame(req, ui, dl);
    assert(has_text_exact(dl, "Allowed for 15 min"));
    assert(has_text_exact(dl, "15 min 00s left · prod-eu"));

    // Agent without model + empty preview list hides preview section & omits `" · "`
    var empty_prev: kui_permission_request::PermissionPreviewItem[..1] = [];
    var minimal = kui_permission_request::new("minimal-req")
        .with_agent("Bot", "")
        .with_target("workspace/docs", "notion")
        .with_preview(empty_prev);
    req_frame(minimal, ui, dl);
    assert(has_text_exact(dl, "workspace/docs"));
    assert(!has_text_exact(dl, "What will happen"));

    // `with_decision` starts resolved immediately
    var pre_decided = kui_permission_request::new("predec-req")
        .with_decision(kui_permission_request::PermissionDecision {
            allowed: true,
            scope: kui_permission_request::PermissionScope.Once,
            expired: false,
        });
    req_frame(pre_decided, ui, dl);
    assert(has_text_exact(dl, "Allowed once"));
    assert(has_text_exact(dl, "Single request grant · acme/web"));
    assert(has_text_exact(dl, "Revoke"));
}

// 5. Monospace font on diff metas & snippet lines, `border_l_2()` on reason, & card shadow
fn test_monospace_diff_meta_snippets_border_l_2_and_shadow() {
    kui_ui::set_test_clock(true, 250.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var req = kui_permission_request::new("mono-req");
    let base = kui_permission_request::req_base_eid("mono-req");
    req_frame(req, ui, dl);

    // Card shadow rendered
    assert(dl.shadows.len > 0);

    // Reason box has exact `border_l_2()` (`border_widths.left == 2.0`)
    let r_node = find_node_by_eid(ui, kui_permission_request::reason_eid(base));
    assert(r_node >= 0);
    assert(abs(ui.nodes[r_node].style.border_widths.left - 2.0) < 0.01);

    // Preview diff metas (`+12`, `−4`, `+28`, `−2`, `us-east-1`) MUST all use `FontFamily.Mono`!
    let idx_p12 = find_text_cmd_exact(dl, "+12");
    let idx_m4 = find_text_cmd_exact(dl, "−4");
    let idx_p28 = find_text_cmd_exact(dl, "+28");
    let idx_m2 = find_text_cmd_exact(dl, "−2");
    let idx_reg = find_text_cmd_exact(dl, "us-east-1");
    assert(idx_p12 >= 0 && dl.texts[idx_p12].family == kui_ui::FontFamily.Mono);
    assert(idx_m4 >= 0 && dl.texts[idx_m4].family == kui_ui::FontFamily.Mono);
    assert(idx_p28 >= 0 && dl.texts[idx_p28].family == kui_ui::FontFamily.Mono);
    assert(idx_m2 >= 0 && dl.texts[idx_m2].family == kui_ui::FontFamily.Mono);
    assert(idx_reg >= 0 && dl.texts[idx_reg].family == kui_ui::FontFamily.Mono);

    // Expand all 3 default items and verify expanded diff snippet lines all use `FontFamily.Mono`!
    click_eid(ui, kui_permission_request::prev_item_eid(base, 0));
    req_frame(req, ui, dl);
    click_eid(ui, kui_permission_request::prev_item_eid(base, 1));
    req_frame(req, ui, dl);
    click_eid(ui, kui_permission_request::prev_item_eid(base, 2));
    req_frame(req, ui, dl);

    let s0_a = find_text_cmd_exact(dl, "if (cart.isLocked) return null;");
    let s0_b = find_text_cmd_exact(dl, "await cart.acquireCheckoutLease({ timeoutMs: 1200 });");
    let s1_a = find_text_cmd_exact(dl, "test('retries transient 409 checkout lock', async () => {");
    let s2_a = find_text_cmd_exact(dl, "pipeline: web-prod · region: us-east-1 · auto-rollback: on");
    assert(s0_a >= 0 && dl.texts[s0_a].family == kui_ui::FontFamily.Mono);
    assert(s0_b >= 0 && dl.texts[s0_b].family == kui_ui::FontFamily.Mono);
    assert(s1_a >= 0 && dl.texts[s1_a].family == kui_ui::FontFamily.Mono);
    assert(s2_a >= 0 && dl.texts[s2_a].family == kui_ui::FontFamily.Mono);
}

// 6. Real keyboard shortcuts (`Left`/`Right`/`Return`/`Escape`/`Space`), ARIA, & focus isolation
fn test_keyboard_shortcuts_aria_and_focus_isolation() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var req = kui_permission_request::new("kbd-req");
    let base = kui_permission_request::req_base_eid("kbd-req");
    req_frame(req, ui, dl);
    req_frame(req, ui, dl); // settle pill indicator bounds

    // ARIA checks: Dialog root + RadioButton scope pills with `aria_toggled` (`has_checked`/`checked`)
    let root_n = find_node_by_eid(ui, base);
    assert(root_n >= 0);
    assert(ui.nodes[root_n].style.role == kgpui::Role.Dialog);
    let dlg_aria = ui.node_str(ui.nodes[root_n].aria_offset, ui.nodes[root_n].aria_len);
    assert(dlg_aria == "Coder wants to push to main");

    let sc_once_n = find_node_by_eid(ui, kui_permission_request::scope_pill_eid(base, kui_permission_request::PermissionScope.Once));
    let sc_timed_n = find_node_by_eid(ui, kui_permission_request::scope_pill_eid(base, kui_permission_request::PermissionScope.Timed));
    let sc_always_n = find_node_by_eid(ui, kui_permission_request::scope_pill_eid(base, kui_permission_request::PermissionScope.Always));
    assert(sc_once_n >= 0 && sc_timed_n >= 0 && sc_always_n >= 0);
    assert(ui.nodes[sc_timed_n].style.role == kgpui::Role.RadioButton);
    assert(ui.nodes[sc_timed_n].style.has_checked && ui.nodes[sc_timed_n].style.checked);
    assert(ui.nodes[sc_once_n].style.has_checked && !ui.nodes[sc_once_n].style.checked);
    assert(ui.nodes[sc_timed_n].style.tab_index == 0);
    assert(ui.nodes[sc_once_n].style.tab_index == -1);

    // Focus isolation: unfocused keys MUST NOT mutate state
    ui.set_focus(0, false);
    press_key(ui, "Left");
    press_key(ui, "Return");
    press_key(ui, "Escape");
    req_frame(req, ui, dl);
    assert(req.scope() == kui_permission_request::PermissionScope.Timed);
    assert(!req.has_decision());

    // Focus dialog root: `Left` -> Once, `Right` -> Timed, `Right` -> Always
    ui.set_focus(base, true);
    press_key(ui, "Left");
    req_frame(req, ui, dl);
    assert(req.scope() == kui_permission_request::PermissionScope.Once);
    assert(has_text_exact(dl, "Allow once"));

    press_key(ui, "Right");
    req_frame(req, ui, dl);
    assert(req.scope() == kui_permission_request::PermissionScope.Timed);

    press_key(ui, "Right");
    req_frame(req, ui, dl);
    assert(req.scope() == kui_permission_request::PermissionScope.Always);
    assert(has_text_exact(dl, "Always allow"));

    // `Space` toggles preview snippet when dialog root is focused
    assert(!req.is_item_expanded(0));
    press_key(ui, "Space");
    req_frame(req, ui, dl);
    assert(req.is_item_expanded(0));
    assert(has_text_exact(dl, "if (cart.isLocked) return null;"));
    press_key(ui, "Space");
    req_frame(req, ui, dl);
    assert(!req.is_item_expanded(0));

    // `Space` when focused on a specific preview item toggles THAT item
    ui.set_focus(kui_permission_request::prev_item_eid(base, 1), true);
    press_key(ui, "Space");
    req_frame(req, ui, dl);
    assert(req.is_item_expanded(1));

    // `Return` on dialog root allows with current scope (`Always`)
    ui.set_focus(base, true);
    press_key(ui, "Return");
    req_frame(req, ui, dl);
    let d_all, has_all = req.decision();
    assert(has_all && d_all.allowed && d_all.scope == kui_permission_request::PermissionScope.Always);
    assert(has_text_exact(dl, "Always allowed"));

    // While resolved, `Left`/`Escape` on dialog root are ignored
    press_key(ui, "Left");
    press_key(ui, "Escape");
    req_frame(req, ui, dl);
    let d_still, has_still = req.decision();
    assert(has_still && d_still.allowed && d_still.scope == kui_permission_request::PermissionScope.Always);

    // Focused `Revoke` button + `Return` reopens request!
    ui.set_focus(kui_permission_request::revoke_btn_eid(base), true);
    press_key(ui, "Return");
    req_frame(req, ui, dl);
    assert(!req.has_decision());

    // `Escape` denies request -> shows `"Denied"`, `"Blocked · acme/web"`, `"Change"`
    ui.set_focus(base, true);
    press_key(ui, "Escape");
    req_frame(req, ui, dl);
    let d_den, has_den = req.decision();
    assert(has_den && !d_den.allowed && !d_den.expired);
    assert(has_text_exact(dl, "Denied"));
    assert(has_text_exact(dl, "Blocked · acme/web"));
    assert(has_text_exact(dl, "Change"));

    // Click `"Change"` reopens request
    click_eid(ui, kui_permission_request::revoke_btn_eid(base));
    req_frame(req, ui, dl);
    assert(!req.has_decision());

    // Destructive keyboard navigation: `Right` stops at `Timed` and NEVER reaches blocked `Always`!
    var dest = kui_permission_request::new("kbd-dest")
        .with_risk(kui_permission_request::PermissionRisk.Destructive)
        .with_scope(kui_permission_request::PermissionScope.Once);
    let d_base = kui_permission_request::req_base_eid("kbd-dest");
    req_frame(dest, ui, dl);
    ui.set_focus(d_base, true);
    press_key(ui, "Right");
    req_frame(dest, ui, dl);
    assert(dest.scope() == kui_permission_request::PermissionScope.Timed);
    press_key(ui, "Right");
    req_frame(dest, ui, dl);
    assert(dest.scope() == kui_permission_request::PermissionScope.Timed);
}

// 7. Desktop (`1280x760`), mobile (`390x760`), & narrow (`320x760`) responsive layout & draining bar width
fn test_responsive_layout_and_draining_bar_widths() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var req = kui_permission_request::new("resp-req").with_duration_mins(2);
    let base = kui_permission_request::req_base_eid("resp-req");

    // A) Desktop 1280x760: max_w(416), `Esc` visible, reason ml(56)
    req_frame(req, ui, dl, 1280.0, 760.0);
    req_frame(req, ui, dl, 1280.0, 760.0);
    let card_desk = ui.bounds_of(kui_permission_request::card_wrap_eid(base));
    let reason_desk = ui.bounds_of(kui_permission_request::reason_eid(base));
    assert(card_desk.size.width > 390.0 && card_desk.size.width <= 416.5);
    assert(has_text_exact(dl, "Esc"));
    assert((reason_desk.origin.x - card_desk.origin.x) > 48.0); // ml(56)

    // B) Mobile 390x760: card fits within 390px (zero horizontal overflow)
    req_frame(req, ui, dl, 390.0, 760.0);
    req_frame(req, ui, dl, 390.0, 760.0);
    let card_mob = ui.bounds_of(kui_permission_request::card_wrap_eid(base));
    assert(card_mob.size.width > 340.0 && card_mob.size.width <= 358.5);
    assert(card_mob.origin.x >= -0.5 && card_mob.origin.x + card_mob.size.width <= 390.5);

    // C) Narrow 320x760 (`cw = 288 < 340` -> `narrow = true`):
    //    hides `Esc`, stretches Deny & Allow (`flex_1()`), collapses reason `ml(56) -> ml(16)`, zero overflow!
    req_frame(req, ui, dl, 320.0, 760.0);
    req_frame(req, ui, dl, 320.0, 760.0);
    let card_nar = ui.bounds_of(kui_permission_request::card_wrap_eid(base));
    let reason_nar = ui.bounds_of(kui_permission_request::reason_eid(base));
    let deny_nar = ui.bounds_of(kui_permission_request::deny_btn_eid(base));
    let allow_nar = ui.bounds_of(kui_permission_request::allow_btn_eid(base));
    assert(card_nar.size.width <= 288.5);
    assert(card_nar.origin.x >= -0.5 && card_nar.origin.x + card_nar.size.width <= 320.5);
    assert(!has_text_exact(dl, "Esc"));
    assert((reason_nar.origin.x - card_nar.origin.x) < 24.0); // ml(16)
    assert(abs(deny_nar.size.width - allow_nar.size.width) < 4.0); // both flex_1()
    assert(allow_nar.origin.x + allow_nar.size.width <= 320.5);

    // D) Responsive draining bar width at 50% elapsed across 1280px, 390px, and 320px (NEVER hardcoded 416px!)
    req.allow(true);
    kui_ui::advance_test_clock(60.0); // 60s of 120s -> 50% remaining!

    req_frame(req, ui, dl, 1280.0, 760.0);
    let trk_1280 = ui.bounds_of(kui_permission_request::drain_track_eid(base));
    let fil_1280 = ui.bounds_of(kui_permission_request::drain_fill_eid(base));
    assert(trk_1280.size.width > 400.0 && trk_1280.size.width <= 416.5);
    assert(abs(fil_1280.size.width - trk_1280.size.width * 0.5) < 2.0);

    req_frame(req, ui, dl, 390.0, 760.0);
    let trk_390 = ui.bounds_of(kui_permission_request::drain_track_eid(base));
    let fil_390 = ui.bounds_of(kui_permission_request::drain_fill_eid(base));
    assert(trk_390.size.width <= 358.5);
    assert(trk_390.origin.x + trk_390.size.width <= 390.5);
    assert(abs(fil_390.size.width - trk_390.size.width * 0.5) < 2.0);

    req_frame(req, ui, dl, 320.0, 760.0);
    let trk_320 = ui.bounds_of(kui_permission_request::drain_track_eid(base));
    let fil_320 = ui.bounds_of(kui_permission_request::drain_fill_eid(base));
    assert(trk_320.size.width <= 288.5);
    assert(trk_320.origin.x + trk_320.size.width <= 320.5);
    assert(abs(fil_320.size.width - trk_320.size.width * 0.5) < 2.0);
}

// 8. `pro_fold` animation, timed countdown + auto-expiry, floating `.overlay()` toast, & reduced motion
fn test_animations_countdown_overlay_toast_and_reduced_motion() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var req = kui_permission_request::new("anim-req").with_duration_mins(1); // 60s grant
    let base = kui_permission_request::req_base_eid("anim-req");

    // Pending card with motion enabled requests live avatar twinkle RAF
    req_frame(req, ui, dl);
    req_frame(req, ui, dl); // settle scope pill indicator measurement
    assert(ui.needs_redraw);
    let card_y_pending = ui.bounds_of(kui_permission_request::card_wrap_eid(base)).origin.y;
    let ask_h_full = ui.bounds_of(kui_permission_request::card_shell_eid(base)).size.height;
    assert(ask_h_full > 250.0);

    // Clicking scope pills switches scope & slides `pro_pill_indicator` smoothly
    click_eid(ui, kui_permission_request::scope_pill_eid(base, kui_permission_request::PermissionScope.Once));
    req_frame(req, ui, dl);
    assert(req.scope() == kui_permission_request::PermissionScope.Once);
    kui_ui::advance_test_clock(0.08);
    req_frame(req, ui, dl);
    assert(ui.needs_redraw);
    click_eid(ui, kui_permission_request::scope_pill_eid(base, kui_permission_request::PermissionScope.Timed));
    kui_ui::advance_test_clock(0.35);
    req_frame(req, ui, dl);
    assert(req.scope() == kui_permission_request::PermissionScope.Timed);

    // Preview item detail snippet `pro_fold` smoothly expands & collapses over `0.24s`
    click_eid(ui, kui_permission_request::prev_item_eid(base, 0));
    req_frame(req, ui, dl);
    assert(req.is_item_expanded(0));
    kui_ui::advance_test_clock(0.08);
    req_frame(req, ui, dl);
    let mid_snip_h = ui.bounds_of(kui_permission_request::card_shell_eid(base)).size.height;
    kui_ui::advance_test_clock(0.30);
    req_frame(req, ui, dl);
    let open_snip_h = ui.bounds_of(kui_permission_request::card_shell_eid(base)).size.height;
    assert(open_snip_h > ask_h_full + 20.0);
    assert(mid_snip_h > ask_h_full && mid_snip_h < open_snip_h);
    click_eid(ui, kui_permission_request::prev_item_eid(base, 0));
    req_frame(req, ui, dl);
    kui_ui::advance_test_clock(0.35);
    req_frame(req, ui, dl);
    assert(!req.is_item_expanded(0));

    // Direct Deny click folds to Denied, then Revoke click restores Pending
    click_eid(ui, kui_permission_request::deny_btn_eid(base));
    req_frame(req, ui, dl);
    kui_ui::advance_test_clock(0.35);
    req_frame(req, ui, dl);
    assert(has_text_exact(dl, "Denied"));
    click_eid(ui, kui_permission_request::revoke_btn_eid(base));
    req_frame(req, ui, dl);
    kui_ui::advance_test_clock(0.35);
    req_frame(req, ui, dl);
    assert(!req.has_decision());

    // Click Allow -> triggers `pro_fold` morph, live timed countdown, AND floating `.overlay()` toast!
    click_eid(ui, kui_permission_request::allow_btn_eid(base));
    req_frame(req, ui, dl);
    assert(ui.needs_redraw);

    // Toast is floating `.overlay()` and does NOT shift card Y!
    let toast_n = find_node_by_eid(ui, kui_permission_request::toast_eid(base));
    assert(toast_n >= 0);
    assert(ui.nodes[toast_n].style.overlay_layer);
    assert(has_text_exact(dl, "Allow for 1 min"));

    // Mid-fold (+0.10s): height is actively transitioning between resolved (~60px) and pending (~326px)
    kui_ui::advance_test_clock(0.10);
    req_frame(req, ui, dl);
    let mid_h = ui.bounds_of(kui_permission_request::card_shell_eid(base)).size.height;
    assert(mid_h > 64.0 && mid_h < ask_h_full - 10.0);

    // Settled fold (+0.40s total, t=500.50): ask folded away, resolved ~58-62px, toast still visible!
    kui_ui::advance_test_clock(0.40);
    req_frame(req, ui, dl);
    let settled_h = ui.bounds_of(kui_permission_request::card_shell_eid(base)).size.height;
    assert(settled_h >= 56.0 && settled_h <= 72.0);
    assert(find_node_by_eid(ui, kui_permission_request::toast_eid(base)) >= 0);
    assert(has_text_exact(dl, "Allowed for 1 min"));

    // After 3.2s elapsed: floating toast auto-expires cleanly without shifting card!
    let card_y_with_toast = ui.bounds_of(kui_permission_request::card_wrap_eid(base)).origin.y;
    kui_ui::advance_test_clock(3.0);
    req_frame(req, ui, dl);
    assert(find_node_by_eid(ui, kui_permission_request::toast_eid(base)) < 0);
    let card_y_no_toast = ui.bounds_of(kui_permission_request::card_wrap_eid(base)).origin.y;
    assert(abs(card_y_with_toast - card_y_no_toast) < 0.5);
    assert(card_y_pending >= 0.0);

    // Timed countdown ticks down cleanly: at +30s total -> `"30s left · acme/web"` (approx 27s left)
    kui_ui::advance_test_clock(26.5); // total elapsed = 30.0s of 60.0s
    req_frame(req, ui, dl);
    assert(has_text_exact(dl, "30s left · acme/web"));

    // Advance past 60s -> auto-expires into `Grant expired` + emits `DecisionChanged(expired=true)`!
    let _ = req.drain_events();
    kui_ui::advance_test_clock(31.0);
    req_frame(req, ui, dl);
    let d_exp, has_exp = req.decision();
    assert(has_exp && !d_exp.allowed && d_exp.expired);
    assert(has_text_exact(dl, "Grant expired"));
    assert(has_text_exact(dl, "Timed window ended · acme/web"));
    assert(has_text_exact(dl, "Ask again"));
    assert(find_node_by_eid(ui, kui_permission_request::drain_track_eid(base)) < 0);
    let exp_evs = req.drain_events();
    assert(exp_evs.len == 1);
    assert(match exp_evs[0] { DecisionChanged dc => dc.has_decision && dc.decision.expired && !dc.decision.allowed, _ => false });

    // Reduced motion via `kui::disabled_motion()`: 0 RAF on settled pending & instant fold snap!
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    var rm_req = kui_permission_request::new("rm-req");
    let rm_base = kui_permission_request::req_base_eid("rm-req");
    req_frame(rm_req, ui, dl);
    req_frame(rm_req, ui, dl); // settle initial pill indicator bounds measurement
    assert(!ui.needs_redraw); // 0 idle RAF under disabled_motion!

    rm_req.deny(true);
    req_frame(rm_req, ui, dl);
    let rm_h = ui.bounds_of(kui_permission_request::card_shell_eid(rm_base)).size.height;
    assert(rm_h >= 56.0 && rm_h <= 72.0); // snapped immediately in 1 frame!
    assert(!ui.needs_redraw);
}

// 9. Loading skeletons, empty state, dark mode, EN/ZH (`ui.chinese` & `UiLanguage`), & `demo(ui)` isolation
fn test_loading_empty_dark_i18n_and_demo_slots() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // Loading skeletons (animates when !rm, 0 RAF when rm, fits mobile 320px without overflow)
    var st_req = kui_permission_request::new("st-req").with_loading(true);
    let st_base = kui_permission_request::req_base_eid("st-req");
    assert(st_req.is_loading());
    req_frame(st_req, ui, dl, 320.0, 760.0);
    assert(find_node_by_eid(ui, kui_permission_request::loading_eid(st_base)) >= 0);
    assert(ui.bounds_of(kui_permission_request::loading_eid(st_base)).size.width <= 288.5);
    assert(ui.needs_redraw);

    ui.reduced_motion = true;
    req_frame(st_req, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Empty state: EN + ZH
    st_req.set_loading(false);
    st_req.set_empty(true);
    assert(st_req.is_empty());
    req_frame(st_req, ui, dl);
    assert(find_node_by_eid(ui, kui_permission_request::empty_eid(st_base)) >= 0);
    assert(has_text_exact(dl, "No pending permission requests"));

    ui.chinese = true;
    req_frame(st_req, ui, dl);
    assert(has_text_exact(dl, "暂无待授权权限请求"));
    ui.chinese = false;

    // Dark mode + Chinese via `kui::set_ui_language(kui::UiLanguage.Chinese)`
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = true;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer {
        kui::set_ui_language(kui::UiLanguage.English);
        kui::reset_theme();
    }

    st_req.set_empty(false);
    req_frame(st_req, ui, dl);
    assert(has_text_exact(dl, "请求执行"));
    assert(has_text_exact(dl, "推送到 main 主分支"));
    assert(has_text_exact(dl, "有风险"));
    assert(has_text_exact(dl, "即将产生的变更影响"));
    assert(has_text_exact(dl, "合并后自动触发生产环境部署"));
    assert(has_text_exact(dl, "仅此次"));
    assert(has_text_exact(dl, "1 小时"));
    assert(has_text_exact(dl, "始终允许"));
    assert(has_text_exact(dl, "拒绝"));
    assert(has_text_exact(dl, "允许 1 小时"));

    // Destructive in Chinese renders `"破坏性"`
    var zh_dest = kui_permission_request::new("zh-dest")
        .with_risk(kui_permission_request::PermissionRisk.Destructive);
    req_frame(zh_dest, ui, dl);
    assert(has_text_exact(dl, "破坏性"));

    // Resolved in Chinese
    st_req.allow(true);
    req_frame(st_req, ui, dl);
    assert(has_text_exact(dl, "已允许 1 小时"));
    assert(has_text_exact(dl, "撤销"));

    // Compatibility `render(ui, req)` overload & `render_permission_request(ui, id)`
    kui::set_ui_language(kui::UiLanguage.English);
    kui::reset_theme();
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = true;
    ui.begin_frame(1280.0, 760.0);
    let el_compat = kui_permission_request::render(ui, st_req);
    let root_compat = kui_ui::div(ui).size_full().child(el_compat);
    kui_ui::finish_frame(ui, dl, root_compat.idx);
    ui.clear_events();
    assert(has_text_exact(dl, "Allowed for 1 hour"));

    // Legacy `render_permission_request(ui, id_name)` compatibility helper
    ui.begin_frame(1280.0, 760.0);
    let el_legacy = kui_permission_request::render_permission_request(ui, "legacy-pr-compat");
    let root_legacy = kui_ui::div(ui).size_full().child(el_legacy);
    kui_ui::finish_frame(ui, dl, root_legacy.idx);
    ui.clear_events();
    assert(has_text_exact(dl, "push to main"));

    // Session-isolated `demo(ui)` across `preview_slot` 0 and `preview_slot` 1
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;

    demo_frame(ui0, dl);
    demo_frame(ui1, dl);
    let base0 = kui_permission_request::req_base_eid("permission-request");
    click_eid(ui0, kui_permission_request::allow_btn_eid(base0));
    demo_frame(ui0, dl);
    assert(has_text_exact(dl, "Allowed for 1 hour"));

    // Slot 1 remains completely untouched & pending!
    demo_frame(ui1, dl);
    assert(has_text_exact(dl, "Allow for 1 hour"));
    assert(has_text_exact(dl, "Deny"));
    assert(!has_text_exact(dl, "Allowed for 1 hour"));
}

fn main() {
    test_format_remaining_grant_renders_clean_tabular_text();
    test_permission_request_grants_revokes_and_blocks_destructive_always();
    test_all_three_risk_tiers_ui();
    test_custom_builders_duration_and_preview_limit_fold();
    test_monospace_diff_meta_snippets_border_l_2_and_shadow();
    test_keyboard_shortcuts_aria_and_focus_isolation();
    test_responsive_layout_and_draining_bar_widths();
    test_animations_countdown_overlay_toast_and_reduced_motion();
    test_loading_empty_dark_i18n_and_demo_slots();
    print("permission_request_test: PASS\n");
}
