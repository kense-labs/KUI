// Batch 11A Rust-vs-K Parity Test Suite (12 components):
// data_grid, lightbox_gallery, alert, skeleton, badge, avatar,
// usage_meter, onboarding_checklist, stepper, avatar_group, timeline, metric_card.
// Tests desktop + mobile (320px/390px) + Dark ZH (both ui.chinese & UiLanguage.Chinese),
// dual reduced-motion (ui.reduced_motion & kui::disabled_motion), mid-frame animations,
// and real pointer/keyboard/editor interactions.

import std;
import math;
import kgpui;
import kui;
import kui.components.data_grid;
import kui.components.lightbox_gallery;
import kui.components.alert;
import kui.components.skeleton;
import kui.components.badge;
import kui.components.avatar;
import kui.components.usage_meter;
import kui.components.onboarding_checklist;
import kui.components.stepper;
import kui.components.avatar_group;
import kui.components.timeline;
import kui.components.metric_card;

fn init_fresh(ui: kui_ui::Ui&, w: f32 = 800.0, h: f32 = 600.0) {
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = false;
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = false;
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);
}

fn dispatch_demo(comp_id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if comp_id == "data-grid" { return kui_data_grid::demo(ui), true; }
    if comp_id == "lightbox-gallery" { return kui_lightbox_gallery::demo(ui), true; }
    if comp_id == "alert" { return kui_alert::demo(ui), true; }
    if comp_id == "skeleton" { return kui_skeleton::demo(ui), true; }
    if comp_id == "badge" { return kui_badge::demo(ui), true; }
    if comp_id == "avatar" { return kui_avatar::demo(ui), true; }
    if comp_id == "usage-meter" { return kui_usage_meter::demo(ui), true; }
    if comp_id == "onboarding-checklist" { return kui_onboarding_checklist::demo(ui), true; }
    if comp_id == "stepper" { return kui_stepper::demo(ui), true; }
    if comp_id == "avatar-group" { return kui_avatar_group::demo(ui), true; }
    if comp_id == "timeline" { return kui_timeline::demo(ui), true; }
    if comp_id == "metric-card" { return kui_metric_card::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn render_demo_frame(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, comp_id: const u8[:], w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 {
        kui_ui::dispatch_events(ui);
    }
    ui.begin_frame(w, h, 1.0);
    let el, ok = dispatch_demo(comp_id, ui);
    assert(ok);
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
}

fn test_all_12_responsive_desktop_mobile_and_dark_zh() {
    let ids: (const u8[:])[12] = [
        "data-grid",
        "lightbox-gallery",
        "alert",
        "skeleton",
        "badge",
        "avatar",
        "usage-meter",
        "onboarding-checklist",
        "stepper",
        "avatar-group",
        "timeline",
        "metric-card",
    ];

    // 1. Desktop 800x600 Light EN
    var i: i64 = 0;
    while i < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 800.0, 600.0);
        render_demo_frame(ui, dl, ids[i], 800.0, 600.0);
        assert(dl.ops.len > 0);
        let root_b = ui.nodes[ui.root_node].layout_bounds;
        assert(root_b.size.width > 0.0 && root_b.size.width <= 800.5);
        i += 1;
    }

    // 2. Narrow mobile 320x570 & 390x640 Light EN (no horizontal overflow)
    var m: i64 = 0;
    while m < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 320.0, 570.0);
        render_demo_frame(ui, dl, ids[m], 320.0, 570.0);
        assert(dl.ops.len > 0);
        let rb320 = ui.nodes[ui.root_node].layout_bounds;
        assert(rb320.size.width <= 320.5);

        render_demo_frame(ui, dl, ids[m], 390.0, 640.0);
        assert(dl.ops.len > 0);
        let rb390 = ui.nodes[ui.root_node].layout_bounds;
        assert(rb390.size.width <= 390.5);
        m += 1;
    }

    // 3. Dark + Chinese via ui.chinese AND via kui::set_ui_language(Chinese)
    var z: i64 = 0;
    while z < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 800.0, 600.0);
        kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
        kui::sync_theme_to_ui(ui);
        ui.chinese = true;
        render_demo_frame(ui, dl, ids[z], 800.0, 600.0);
        assert(dl.ops.len > 0);

        ui.chinese = false;
        kui::set_ui_language(kui::UiLanguage.Chinese);
        render_demo_frame(ui, dl, ids[z], 800.0, 600.0);
        assert(dl.ops.len > 0);
        kui::set_ui_language(kui::UiLanguage.English);
        z += 1;
    }
}

fn test_alert_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    // Rust test: resolved_alert_removes_the_recovery_action + ChangingText mid-frame
    var al = kui_alert::new("a1", "Sync paused", "Saved locally.", kui_alert::Severity.Warning)
        .with_action("Reconnect");
    ui.begin_frame(600.0, 200.0, 1.0);
    let el0, cl0 = al.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(!cl0);
    assert(kui_ui::drawlist_has_text(dl, "Sync paused"));
    assert(kui_ui::drawlist_has_text(dl, "Reconnect"));

    assert(kui_ui::click_eid(ui, kui_alert::action_eid(al)));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 200.0, 1.0);
    let el1, cl1 = al.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(cl1);

    al.replace(kui_alert::new("a1", "Synced", "All changes uploaded.", kui_alert::Severity.Success), false);
    kui_ui::advance_test_clock(0.08);
    ui.begin_frame(600.0, 200.0, 1.0);
    let el2, _ = al.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Synced"));
    assert(!kui_ui::drawlist_has_text(dl, "Reconnect"));
    assert(ui.needs_redraw); // mid-frame animation active

    // Dual reduced motion snaps immediately
    ui.reduced_motion = true;
    al.replace(kui_alert::new("a1", "Paused again", "Offline.", kui_alert::Severity.Warning), true);
    ui.begin_frame(600.0, 200.0, 1.0);
    let el3, _ = al.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Paused again"));

    // Demo immediate click flip (starts ChangingText + schedules animation frame; visible mid-frame)
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    init_fresh(ui2);
    render_demo_frame(ui2, dl2, "alert", 600.0, 240.0);
    assert(kui_ui::drawlist_has_text(dl2, "Reconnect"));
    let demo_act = kui_ui::eid_child(kui_ui::eid_hash("alert-demo"), "action");
    assert(kui_ui::click_eid(ui2, demo_act));
    render_demo_frame(ui2, dl2, "alert", 600.0, 240.0);
    assert(ui2.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl2, "Pause sync"));
    kui_ui::advance_test_clock(0.10);
    render_demo_frame(ui2, dl2, "alert", 600.0, 240.0);
    assert(kui_ui::drawlist_has_text(dl2, "All changes synced"));
}

fn test_skeleton_parity() {
    // Exact cubic-bezier(0.65,0,0.35,1) + Hermite in_out sanity
    let mid = kui_skeleton::in_out(0.5);
    assert(abs(mid - 0.5) < 0.01);
    assert(kui_skeleton::in_out(0.0) == 0.0);
    assert(kui_skeleton::in_out(1.0) == 1.0);

    // Role.Status + reduced-motion async timer MUST still finish after 1.65s!
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    ui.reduced_motion = true;

    render_demo_frame(ui, dl, "skeleton", 480.0, 240.0);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Status) >= 1);
    assert(kui_ui::drawlist_has_text(dl, "Loading project summary"));
    assert(ui.needs_redraw); // timer still schedules frames under reduced motion!

    kui_ui::advance_test_clock(1.70);
    render_demo_frame(ui, dl, "skeleton", 480.0, 240.0);
    assert(kui_ui::drawlist_has_text(dl, "Quarterly launch"));
    assert(kui_ui::drawlist_has_text(dl, "Project summary loaded"));

    // Click Reload restarts skeleton
    assert(kui_ui::click_id(ui, "skeleton-demo-reload"));
    render_demo_frame(ui, dl, "skeleton", 480.0, 240.0);
    assert(kui_ui::drawlist_has_text(dl, "Loading project summary"));
}

fn test_badge_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    // Stateful Badge::set with ChangingText mid-frame
    var b = kui_badge::new("In review", kui_badge::BadgeTone.Info).with_icon(kui::Glyph.Clock);
    ui.begin_frame(400.0, 120.0, 1.0);
    let e0 = b.render_stateful(ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "In review"));

    b.set("Approved", kui_badge::BadgeTone.Success, false);
    kui_ui::advance_test_clock(0.08);
    ui.begin_frame(400.0, 120.0, 1.0);
    let e1 = b.render_stateful(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Approved"));
    assert(ui.needs_redraw);

    // Demo Approve review toggles label while keeping Glyph.Clock
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    init_fresh(ui2);
    render_demo_frame(ui2, dl2, "badge", 600.0, 320.0);
    assert(kui_ui::drawlist_has_text(dl2, "In review"));
    assert(kui_ui::drawlist_has_text(dl2, "Approve review"));
    let btn_id = kui_ui::eid_child(kui_ui::eid_hash("demo:badge"), "toggle-review");
    assert(kui_ui::click_eid(ui2, btn_id));
    render_demo_frame(ui2, dl2, "badge", 600.0, 320.0);
    assert(ui2.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl2, "Reopen review"));
    kui_ui::advance_test_clock(0.10);
    render_demo_frame(ui2, dl2, "badge", 600.0, 320.0);
    assert(kui_ui::drawlist_has_text(dl2, "Approved"));
}

fn test_avatar_parity() {
    // Initials preserve case and take first 2 whitespace-separated words
    assert(kui_avatar::initials_of("Emma Collins") == "EC");
    assert(kui_avatar::initials_of("ari singh third") == "as");
    assert(kui_avatar::initials_of("  Single  ") == "S");

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    var av = kui_avatar::new(kui_avatar::person_new("Emma Collins"), 36.0);
    av.set_status(kui_avatar::AvatarStatus.Online, false);
    kui_ui::advance_test_clock(0.08);
    ui.begin_frame(200.0, 100.0, 1.0);
    let e0 = av.render_stateful(ui, "t1");
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "EC"));
    assert(ui.needs_redraw); // animating status dot

    // Reduced motion snaps status dot
    ui.reduced_motion = true;
    av.set_status(kui_avatar::AvatarStatus.Offline, true);
    ui.begin_frame(200.0, 100.0, 1.0);
    let e1 = av.render_stateful(ui, "t1");
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
    // Exact Rust dot_size = 36 * 0.24 = 8.64 when settled
    var found_dot = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let b = ui.nodes[ni].layout_bounds;
        if abs(b.size.width - 8.64) < 0.2 && abs(b.size.height - 8.64) < 0.2 {
            found_dot = true;
            break;
        }
        ni += 1;
    }
    assert(found_dot);
}

fn test_usage_meter_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    render_demo_frame(ui, dl, "usage-meter", 600.0, 320.0);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Meter) == 1);
    let meter_idx = kui_ui::find_node_by_id(ui, "usage_meter-meter");
    assert(meter_idx >= 0);
    assert(ui.nodes[meter_idx].style.has_aria_numeric);
    assert(abs(ui.nodes[meter_idx].style.aria_max - 15.0) < 0.01);

    // Click first legend chip to select it, then click "50 GB" which triggers set_usage and clears selection
    let alloc0 = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("usage_meter-meter"), "alloc"), 0);
    assert(kui_ui::click_eid(ui, alloc0));
    render_demo_frame(ui, dl, "usage-meter", 600.0, 320.0);
    assert(ui.state_of(kui_ui::eid_hash("usage_meter-meter")).int_val == 0);

    assert(kui_ui::click_id(ui, "usage-demo-cap50"));
    render_demo_frame(ui, dl, "usage-meter", 600.0, 320.0);
    assert(ui.state_of(kui_ui::eid_hash("usage_meter-meter")).int_val == -1); // cleared by set_usage!
    let meter_idx2 = kui_ui::find_node_by_id(ui, "usage_meter-meter");
    assert(abs(ui.nodes[meter_idx2].style.aria_max - 50.0) < 0.01);

    // Over quota test under reduced motion
    ui.reduced_motion = true;
    assert(kui_ui::click_id(ui, "usage-demo-cap15"));
    render_demo_frame(ui, dl, "usage-meter", 600.0, 320.0);
    for _ in 0..3 {
        assert(kui_ui::click_id(ui, "usage-demo-add"));
        render_demo_frame(ui, dl, "usage-meter", 600.0, 320.0);
    }
    assert(kui_ui::drawlist_has_text(dl, "over quota"));
}

fn test_onboarding_checklist_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    ui.reduced_motion = true;

    // Exact Rust demo descriptions
    render_demo_frame(ui, dl, "onboarding-checklist", 520.0, 500.0);
    assert(kui_ui::drawlist_has_text(dl, "Send invitations to your teammates."));
    assert(kui_ui::drawlist_has_text(dl, "1/4 complete"));
    assert(kui_ui::drawlist_has_text(dl, "1 completed"));

    // Completing task 0 waits 720ms even under reduced motion before archiving
    let root_eid = kui_ui::eid_hash("onboarding-checklist-demo");
    let cmp0 = kui_ui::eid_index(kui_ui::eid_child(root_eid, "complete"), 0);
    assert(kui_ui::click_eid(ui, cmp0));
    render_demo_frame(ui, dl, "onboarding-checklist", 520.0, 500.0);
    assert(kui_ui::drawlist_has_text(dl, "2/4 complete"));
    assert(kui_ui::drawlist_has_text(dl, "1 completed")); // NOT archived yet before 720ms!

    kui_ui::advance_test_clock(0.75);
    render_demo_frame(ui, dl, "onboarding-checklist", 520.0, 500.0);
    assert(kui_ui::drawlist_has_text(dl, "2 completed")); // archived after 720ms!

    // Expand archive & hide/show body
    let arch_btn = kui_ui::eid_child(root_eid, "completed");
    assert(kui_ui::click_eid(ui, arch_btn));
    render_demo_frame(ui, dl, "onboarding-checklist", 520.0, 500.0);
    assert(kui_ui::drawlist_has_text(dl, "Create a workspace"));

    let fold_btn = kui_ui::eid_child(root_eid, "fold");
    assert(kui_ui::click_eid(ui, fold_btn));
    render_demo_frame(ui, dl, "onboarding-checklist", 520.0, 500.0);
    assert(kui_ui::drawlist_has_text(dl, "Show"));
}

fn test_stepper_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    // 1. Validation keeps step 1, displays error, and focuses workspace editor
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "Workspace name"));
    assert(kui_ui::click_id(ui, "step-next"));
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    assert(ui.focused_eid == kui_ui::eid_hash("wizard-field-1"));
    kui_ui::advance_test_clock(0.10);
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "Enter a workspace name"));

    // 2. Type into workspace editor -> slug updates, click Continue -> advances SAME frame (no 1-frame stale lag!)
    kui_ui::type_text(ui, "Northwind Studio");
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "meridian.example/northwind-studio"));

    assert(kui_ui::click_id(ui, "step-next"));
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "Team email"));

    // Advance to Review and Finish -> "Workspace ready"
    assert(kui_ui::click_id(ui, "step-next"));
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "Finish"));
    assert(kui_ui::click_id(ui, "step-next"));
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "Workspace ready"));

    // 3. Switch to Vertical & check exact Rust geometry invariants (step-fill-0, step-hit-0, step-rail-0, step-body, step-actions)
    assert(kui_ui::click_id(ui, "stepper-opt-vert"));
    kui_ui::advance_test_clock(1.0);
    render_demo_frame(ui, dl, "stepper", 628.0, 480.0);
    let hit0 = ui.bounds_of(kui_ui::eid_hash("step-hit-0"));
    let face0 = ui.bounds_of(kui_ui::eid_hash("step-face-0"));
    let fill0 = ui.bounds_of(kui_ui::eid_hash("step-fill-0"));
    let body_b = ui.bounds_of(kui_ui::eid_hash("step-body"));
    let act_b = ui.bounds_of(kui_ui::eid_hash("step-actions"));
    assert(abs(fill0.size.width - 28.0) < 0.6 && abs(fill0.size.height - 28.0) < 0.6);
    assert(abs(kui_ui::center(hit0).x - kui_ui::center(face0).x) <= 0.6);
    assert(abs(kui_ui::center(hit0).y - kui_ui::center(face0).y) <= 0.6);
    assert(abs(body_b.origin.x - act_b.origin.x) <= 0.6);
    assert(abs((body_b.origin.x - face0.right()) - 20.0) <= 1.0);
}

fn test_avatar_group_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    render_demo_frame(ui, dl, "avatar-group", 480.0, 320.0);
    let base = kui_ui::eid_hash("avatar-group");
    let stack_id = kui_ui::eid_child(base, "member-stack");
    let roster_btn = kui_ui::eid_child(base, "roster");
    let stack_b0 = ui.bounds_of(stack_id);
    assert(kui_ui::drawlist_has_text(dl, "+1"));

    // Hovering first avatar shows tooltip absolutely with ZERO layout shift
    let slot0 = kui_ui::eid_child(stack_id, "Emma Collins");
    assert(kui_ui::hover_eid(ui, slot0));
    render_demo_frame(ui, dl, "avatar-group", 480.0, 320.0);
    kui_ui::advance_test_clock(0.30);
    render_demo_frame(ui, dl, "avatar-group", 480.0, 320.0);
    let stack_b1 = ui.bounds_of(stack_id);
    assert(abs(stack_b1.origin.y - stack_b0.origin.y) < 0.5);
    assert(kui_ui::drawlist_has_text(dl, "Emma Collins"));

    // Open roster, then click minus -> roster closes & count can reach 0
    assert(kui_ui::click_eid(ui, roster_btn));
    render_demo_frame(ui, dl, "avatar-group", 480.0, 320.0);
    kui_ui::advance_test_clock(0.5);
    render_demo_frame(ui, dl, "avatar-group", 480.0, 320.0);
    assert(kui_ui::drawlist_has_text(dl, "Sofia Ramirez"));

    let sid = kui_ui::eid_hash("demo:avatar-group");
    let minus_id = kui_ui::eid_child(sid, "minus");
    for _ in 0..5 {
        assert(kui_ui::click_eid(ui, minus_id));
        render_demo_frame(ui, dl, "avatar-group", 480.0, 320.0);
        kui_ui::advance_test_clock(0.6);
        render_demo_frame(ui, dl, "avatar-group", 480.0, 320.0);
    }
    assert(ui.state_of(sid).int_val == 0); // allowed down to 0!
}

fn test_timeline_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    render_demo_frame(ui, dl, "timeline", 600.0, 480.0);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Feed) == 1);
    assert(kui_ui::drawlist_has_text(dl, "Emma merged the checkout redesign"));

    // Click item 0 to disclose detail "PR #482"
    let item0 = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("timeline-scroll"), "item"), 0);
    assert(kui_ui::click_eid(ui, item0));
    render_demo_frame(ui, dl, "timeline", 600.0, 480.0);
    kui_ui::advance_test_clock(0.5);
    render_demo_frame(ui, dl, "timeline", 600.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "PR #482"));

    // Click "Add update" to prepend dynamically
    assert(kui_ui::click_id(ui, "timeline-add-update"));
    render_demo_frame(ui, dl, "timeline", 600.0, 480.0);
    kui_ui::advance_test_clock(0.5);
    render_demo_frame(ui, dl, "timeline", 600.0, 480.0);
    assert(kui_ui::drawlist_has_text(dl, "Project update 1"));
    assert(kui_ui::drawlist_has_text(dl, "Now"));
}

fn test_metric_card_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    // Reusable MetricCard + RollingNumber + negative value sign
    var mc = kui_metric_card::metric_card_new("Net churn", -42.0, -3.5, "Previous 7 days");
    ui.reduced_motion = true;
    ui.begin_frame(400.0, 220.0, 1.0);
    let e0 = mc.render_card(ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Net churn"));
    assert(kui_ui::drawlist_has_text(dl, "−"));
    assert(kui_ui::drawlist_has_text(dl, "-3.5%"));

    // Demo switching 7D -> 30D -> 90D
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    init_fresh(ui2);
    render_demo_frame(ui2, dl2, "metric-card", 480.0, 320.0);
    assert(kui_ui::drawlist_has_text(dl2, "Weekly active users"));
    assert(kui_ui::drawlist_has_text(dl2, "+18.4%"));

    let opt2 = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("metric-card"), "demo-option"), 2);
    assert(kui_ui::click_eid(ui2, opt2));
    render_demo_frame(ui2, dl2, "metric-card", 480.0, 320.0);
    assert(ui2.needs_redraw);
    kui_ui::advance_test_clock(0.10);
    render_demo_frame(ui2, dl2, "metric-card", 480.0, 320.0);
    assert(ui2.needs_redraw); // mid-frame RollingNumber + ChangingText active
    assert(kui_ui::drawlist_has_text(dl2, "-2.6%"));
    assert(kui_ui::drawlist_has_text(dl2, "Previous 90 days"));
}

fn test_lightbox_gallery_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui, 320.0, 570.0);

    // Narrow 320x570 mounts tile 0 inside viewport
    render_demo_frame(ui, dl, "lightbox-gallery", 320.0, 570.0);
    let base = kui_ui::eid_hash("demo-lightbox-gallery");
    let tile0 = kui_lightbox_gallery::tile_eid(base, 0);
    let tb0 = ui.bounds_of(tile0);
    assert(tb0.size.width > 0.0 && tb0.origin.x >= -1.0 && tb0.origin.x < 320.0);

    // Desktop open -> fullscreen viewport overlay, focus on viewer, native Right/Left/Tab/Escape keys
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    assert(kui_ui::click_eid(ui, tile0));
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    kui_ui::advance_test_clock(0.5);
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    let v_id = kui_lightbox_gallery::viewer_eid(base);
    let vb = ui.bounds_of(v_id);
    assert(abs(vb.size.width - 800.0) < 1.0 && abs(vb.size.height - 600.0) < 1.0);
    assert(kui_ui::drawlist_has_text(dl, "Panorama I"));
    assert(ui.focused_eid == v_id);

    // Native "Right" key steps to photo 1
    kui_ui::press_key(ui, "Right");
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    kui_ui::advance_test_clock(0.5);
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    assert(kui_ui::drawlist_has_text(dl, "Ejecta experiment"));

    // "Tab" traps focus inside viewer controls
    kui_ui::press_key(ui, "Tab");
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    assert(ui.focused_eid == kui_lightbox_gallery::action_eid(base, 0));

    // "Escape" closes and restores focus to tile 1
    kui_ui::press_key(ui, "Escape");
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    kui_ui::advance_test_clock(0.5);
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    assert(ui.focused_eid == kui_lightbox_gallery::tile_eid(base, 1));
    assert(!kui_ui::drawlist_has_text(dl, "NASA · Apollo 17"));

    // Reduced motion still runs Fade over 0.15s
    ui.reduced_motion = true;
    assert(kui_ui::click_eid(ui, tile0));
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    kui_ui::advance_test_clock(0.05);
    render_demo_frame(ui, dl, "lightbox-gallery", 800.0, 600.0);
    assert(ui.needs_redraw); // Fade still animating under reduced motion!
    assert(kui_ui::drawlist_has_text(dl, "Panorama I"));

    // Custom gallery + ratio sanitization + Zoom toggle & pinch_zoom
    let custom_photos: kui_lightbox_gallery::GalleryPhoto[2] = [
        kui_lightbox_gallery::photo_new("Harbor", "Dawn on the coast", 1.5, 0),
        kui_lightbox_gallery::photo_new("Extreme", "Clamped ratio", 99.0, 1),
    ];
    var custom_ex = kui_lightbox_gallery::from_photos("custom-lb", custom_photos);
    assert(abs(custom_ex.photos[0].ratio - 1.5) < 0.01);
    assert(abs(custom_ex.photos[1].ratio - 4.0) < 0.01);
    kui_lightbox_gallery::pinch_zoom(custom_ex, 0.5);
    assert(abs(custom_ex.zoom - 1.5) < 0.01);
    kui_lightbox_gallery::pinch_zoom(custom_ex, -0.5);
    assert(abs(custom_ex.zoom - 1.0) < 0.01);
}

fn test_data_grid_parity() {
    // 1. Rust test: grid_sorts_formatted_amounts_and_text_in_a_consistent_order
    {
        var dg = kui_data_grid::DataGrid { id_str: "sort-test", .. };
        let hdrs: (const u8[:])[1] = ["ARR"];
        kui_data_grid::init_table(dg, "sort-test", "ARR", hdrs);
        let r0: (const u8[:])[1] = ["$12,000"];
        let r1: (const u8[:])[1] = ["Pending"];
        let r2: (const u8[:])[1] = ["$240"];
        let r3: (const u8[:])[1] = ["$960"];
        kui_data_grid::add_row(dg, r0);
        kui_data_grid::add_row(dg, r1);
        kui_data_grid::add_row(dg, r2);
        kui_data_grid::add_row(dg, r3);
        kui_data_grid::sort_by(dg, 0, true);
        let out = kui_data_grid::csv(dg);
        assert(out == "ARR\r\n$240\r\n$960\r\n\"$12,000\"\r\nPending\r\n");
    }

    // 2. Rust test: csv_follows_filtered_sorted_rows_visible_column_order_and_quotes + edit + reset
    {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 800.0, 600.0);

        var dg = kui_data_grid::DataGrid { id_str: "grid", .. };
        let hdrs: (const u8[:])[3] = ["Name", "Seats", "Region"];
        kui_data_grid::init_table(dg, "grid", "Launch List", hdrs);
        let r0: (const u8[:])[3] = ["Zulu, Inc", "2", "EU"];
        let r1: (const u8[:])[3] = ["Alpha \"Co\"", "3", "EU"];
        let r2: (const u8[:])[3] = ["Other", "4", "US"];
        kui_data_grid::add_row(dg, r0);
        kui_data_grid::add_row(dg, r1);
        kui_data_grid::add_row(dg, r2);

        kui::set_text(dg.col_filters[2], "=EU");
        kui_data_grid::rebuild_order(dg, true);
        kui_data_grid::sort_by(dg, 0, true);
        kui_data_grid::toggle_column(dg, 2, true); // hide Region
        kui_data_grid::move_column(dg, 1, true);   // move Seats left
        kui_data_grid::export_grid(dg, true);
        assert(dg.has_export);
        assert(dg.last_export.filename == "launch-list.csv");
        assert(dg.last_export.csv == "Seats,Name\r\n3,\"Alpha \"\"Co\"\"\"\r\n2,\"Zulu, Inc\"\r\n");

        // Edit backing cell (row 0 col 0 in current view = Seats of Alpha "Co") via F2 + type + Return
        ui.begin_frame(800.0, 600.0, 1.0);
        let e0 = kui_data_grid::render(dg, ui);
        kui_ui::finish_frame(ui, dl, e0.idx);
        ui.clear_events();

        ui.set_focus(kui_ui::eid_hash("grid"), true);
        dg.active = kui_data_grid::GridCell { row: 0, col: 0 };
        dg.anchor = dg.active;
        kui_ui::press_key(ui, "F2");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(800.0, 600.0, 1.0);
        let e1 = kui_data_grid::render(dg, ui);
        kui_ui::finish_frame(ui, dl, e1.idx);
        ui.clear_events();

        kui_ui::type_text(ui, "9");
        kui_ui::press_key(ui, "Return");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(800.0, 600.0, 1.0);
        let e2 = kui_data_grid::render(dg, ui);
        kui_ui::finish_frame(ui, dl, e2.idx);
        ui.clear_events();

        let edited_csv = kui_data_grid::csv(dg);
        assert(edited_csv == "Seats,Name\r\n9,\"Alpha \"\"Co\"\"\"\r\n2,\"Zulu, Inc\"\r\n");
        assert(dg.edited_events.len >= 1);

        // Reset restores originals and emits CellEdited
        let before_ev = dg.edited_events.len;
        kui_data_grid::reset(dg, ui);
        assert(dg.edited_events.len == before_ev + 1);
        let reset_csv = kui_data_grid::csv(dg);
        assert(find(reset_csv, "Other,4,US\r\n") >= 0);
        assert(find(reset_csv, "Alpha \"\"Co\"\"\",3,EU\r\n") >= 0);
    }

    // 3. Desktop 522px stage fits first 4 renewal columns unclipped + header/row edge alignment + narrow 320px
    {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 800.0, 600.0);

        render_demo_frame(ui, dl, "data-grid", 800.0, 600.0);
        render_demo_frame(ui, dl, "data-grid", 800.0, 600.0);

        let gutter_b = ui.bounds_of(kui_ui::eid_hash("grid-number-heading"));
        let stage_b = ui.bounds_of(kui_ui::eid_hash("Stage"));
        let row0_num = ui.bounds_of(kui_ui::eid_hash("grid-row-number-0"));
        let cell00 = ui.bounds_of(kui_ui::eid_hash("grid-cell-0-0"));
        let acct_b = ui.bounds_of(kui_ui::eid_hash("Account"));
        assert(stage_b.right() - gutter_b.origin.x <= 520.5);
        assert(abs(gutter_b.origin.x - row0_num.origin.x) <= 1.0);
        assert(abs(acct_b.origin.x - cell00.origin.x) <= 1.0);
        assert(abs(acct_b.size.width - cell00.size.width) <= 1.0);
        assert(kui_ui::drawlist_has_text(dl, "10000 rows"));

        // Narrow 320px hides row count (< 410px) and mounts "Account" inside viewport
        render_demo_frame(ui, dl, "data-grid", 320.0, 570.0);
        assert(!kui_ui::drawlist_has_text(dl, "10000 rows"));
        let acct_narrow = ui.bounds_of(kui_ui::eid_hash("Account"));
        assert(acct_narrow.size.width > 0.0 && acct_narrow.origin.x >= -1.0 && acct_narrow.origin.x < 320.0);

        // Floating Filters & Columns overlay popovers open/close with Escape and restore focus
        render_demo_frame(ui, dl, "data-grid", 800.0, 600.0);
        assert(kui_ui::click_id(ui, "grid-columns"));
        render_demo_frame(ui, dl, "data-grid", 800.0, 600.0);
        let pop_b = ui.bounds_of(kui_ui::eid_hash("grid-panel"));
        assert(pop_b.size.width > 100.0 && pop_b.size.height > 80.0);
        kui_ui::press_key(ui, "Escape");
        render_demo_frame(ui, dl, "data-grid", 800.0, 600.0);
        assert(ui.focused_eid == kui_ui::eid_hash("grid-columns"));
    }

    // 4. Keyboard Shift+Arrow range selection & range Sum + fill-drag copy
    {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 800.0, 600.0);
        var dg = kui_data_grid::DataGrid { id_str: "grid", .. };
        let hdrs: (const u8[:])[2] = ["Name", "Count"];
        kui_data_grid::init_table(dg, "grid", "Range Test", hdrs);
        let r0: (const u8[:])[2] = ["A", "10"];
        let r1: (const u8[:])[2] = ["B", "25"];
        kui_data_grid::add_row(dg, r0);
        kui_data_grid::add_row(dg, r1);
        dg.active = kui_data_grid::GridCell { row: 0, col: 1 };
        dg.anchor = dg.active;

        ui.begin_frame(800.0, 600.0, 1.0);
        let e0 = kui_data_grid::render(dg, ui);
        kui_ui::finish_frame(ui, dl, e0.idx);
        ui.clear_events();

        ui.set_focus(kui_ui::eid_hash("grid"), true);
        kui_ui::press_key(ui, "Down", true); // Shift+Down selects (0,1)..(1,1) -> Count 2, Sum 35
        kui_ui::dispatch_events(ui);
        ui.begin_frame(800.0, 600.0, 1.0);
        let e1 = kui_data_grid::render(dg, ui);
        kui_ui::finish_frame(ui, dl, e1.idx);
        ui.clear_events();
        assert(kui_ui::drawlist_has_text(dl, "Count 2"));
        assert(kui_ui::drawlist_has_text(dl, "Sum 35"));

        // Drag-fill copies anchor ("10") into (1,1) and emits CellEdited
        dg.fill = true;
        dg.dragging = true;
        kui_data_grid::finish_drag(dg, true);
        assert(kui_data_grid::cell_text(dg, 1, 1) == "10");
        assert(dg.edited_events.len == 1);
    }

    // 5. Demo 10,000-row sort & filter (no 500-row cap, no 100-row CSV cap!)
    {
        var dg = kui_data_grid::DataGrid { id_str: "demo10k", .. };
        kui_data_grid::init_grid(dg, "demo10k", false);
        assert(dg.order.len == 10000);
        kui_data_grid::sort_by(dg, 0, true);
        assert(dg.order.len == 10000);
        kui::set_text(dg.search, "Northwind");
        kui_data_grid::rebuild_order(dg, true);
        assert(dg.order.len == 1250);
        let csv_out = kui_data_grid::csv(dg);
        assert(find(csv_out, "Account,Owner,Region,Stage,Seats,ARR,Health,Renews\r\n") == 0);
        // Verify all 1250 rows are exported (no 100-row truncation!)
        var lines: i64 = 0;
        var idx: i64 = 0;
        while idx < csv_out.len {
            if csv_out[idx] == '\n' { lines += 1; }
            idx += 1;
        }
        assert(lines == 1251);
    }
}

// k test discovers and executes all fn test_*() functions automatically.
