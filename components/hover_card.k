// PreviewCard (HoverCard) — Hoverable and click/focus-accessible identity preview card
// with Hint warmth window, 500ms/80ms open delay, 140ms/120ms close grace period,
// reduced-motion opacity fade, imperative Escape dismissal, and viewport-flipped overlay.
// Source-to-source pure-K port of KUI registry/src/components/hover_card.rs,
// primitives/nav.rs (Hint / Fade), and apps/story/src/family_story/navigation.rs.

namespace kui_hover_card;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.flyout;

// Global warmth timestamp for hover cards (300ms window matching Rust HintWarmth).
var g_card_warmth_at: f64 = -10.0;

struct Fade {
    from: f32 = 0.0,
    to: f32 = 0.0,
    start: f64 = -1.0,
    seconds: f32 = 0.16,
}

fn fade_at(f: Fade, now: f64) -> f32 {
    if f.start < 0.0 { return 1.0; }
    let elapsed = (now - f.start) as f32;
    if elapsed <= 0.0 { return 0.0; }
    min(1.0, elapsed / max(0.001, f.seconds))
}

fn fade_sample(f: Fade, now: f64) -> f32 {
    let t = fade_at(f, now);
    f.from + (f.to - f.from) * t
}

fn fade_set(f: Fade&, visible: bool, seconds: f32, now: f64) {
    let to: f32 = if visible { 1.0 } else { 0.0 };
    if to == f.to { return; }
    f.from = fade_sample(f, now);
    f.to = to;
    f.start = now;
    f.seconds = max(0.001, seconds);
}

struct Hint {
    id_str: const u8[:] = "hover-card",
    name: const u8[:] = "Jasmine Brooks",
    badge: const u8[:] = "JB",
    open: bool = false,
    over: bool = false,
    over_panel: bool = false,
    focused: bool = false,
    instant: bool = false,
    sched_active: bool = false,
    sched_open: bool = false,
    sched_at: f64 = 0.0,
    presence: kui_ui::Slide = kui_ui::Slide {},
    fade: Fade = Fade {},
    measured_h: f32 = 115.0,
}

struct PreviewCard {
    hint: Hint = Hint {},
    role_text: const u8[:] = "Product designer · Design systems",
    bio_text: const u8[:] = "Working on the next generation of workspace tools.",
}

fn new(
    id: const u8[:] = "hover-card",
    name: const u8[:] = "Jasmine Brooks",
    badge: const u8[:] = "JB",
    role_text: const u8[:] = "Product designer · Design systems",
    bio_text: const u8[:] = "Working on the next generation of workspace tools.",
) -> PreviewCard {
    PreviewCard {
        hint: Hint {
            id_str: id,
            name: name,
            badge: badge,
            presence: kui_ui::slide_new(0.0),
            ..
        },
        role_text: role_text,
        bio_text: bio_text,
    }
}

fn hint_schedule(h: Hint&, open: bool, delay_secs: f64, now: f64) {
    h.sched_active = true;
    h.sched_open = open;
    h.sched_at = now + delay_secs;
}

fn hint_show(h: Hint&, open: bool, now: f64, rm: bool) {
    h.sched_active = false;
    if h.open != open {
        h.open = open;
        g_card_warmth_at = now;
        let fade_secs: f32 = if rm {
            0.09
        } else if open {
            0.16
        } else {
            0.12
        };
        fade_set(h.fade, open, fade_secs, now);
        h.presence.duration(
            if open { 1.0 } else { 0.0 },
            if open { 0.15 } else { 0.10 },
            rm,
        );
    }
}

fn is_open(pc: const PreviewCard&) -> bool {
    pc.hint.open
}

fn render_with_body(pc: PreviewCard&, ui: kui_ui::Ui&, body: kui_ui::El) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(pc.hint.id_str);
    let trig_id = kui_ui::eid_child(base, "hint");
    let panel_id = kui_ui::eid_child(base, "hint-panel");
    let origin_id = kui_ui::eid_child(base, "hint-origin");

    let trig_b = ui.bounds_of(trig_id);
    let panel_b = ui.bounds_of(panel_id);
    if panel_b.size.height > 1.0 {
        pc.hint.measured_h = panel_b.size.height;
    }

    // Check scheduled open/close timer
    if pc.hint.sched_active {
        if now >= pc.hint.sched_at {
            let target_open = pc.hint.sched_open;
            hint_show(pc.hint, target_open, now, rm);
        } else {
            ui.request_animation_frame();
        }
    }

    // Track hover transitions on trigger and floating card (with 500ms/80ms open & 140ms/120ms close grace)
    let cur_fade = kui_ui::clamp01(fade_sample(pc.hint.fade, now));
    let visible_now = pc.hint.open || cur_fade > 0.001;
    let over_trig = ui.is_hovered(trig_id);
    let over_pan = visible_now && (ui.is_hovered(panel_id) || (panel_b.size.width > 1.0 && panel_b.contains(ui.mouse_pos)));

    if over_trig != pc.hint.over {
        pc.hint.over = over_trig;
        if over_trig {
            let warm = g_card_warmth_at >= 0.0 && (now - g_card_warmth_at) < 0.30;
            pc.hint.instant = warm;
            let delay: f64 = if warm { 0.080 } else { 0.500 };
            hint_schedule(pc.hint, true, delay, now);
            ui.request_animation_frame();
        } else if !over_pan {
            hint_schedule(pc.hint, false, 0.140, now);
            ui.request_animation_frame();
        }
    }

    if over_pan != pc.hint.over_panel {
        pc.hint.over_panel = over_pan;
        if over_pan {
            hint_show(pc.hint, true, now, rm);
        } else if !over_trig {
            hint_schedule(pc.hint, false, 0.120, now);
            ui.request_animation_frame();
        }
    }

    // Keyboard focus transition opens immediately, blur closes when pointer is outside
    let kb_focused = ui.is_focus_visible(trig_id);
    if kb_focused != pc.hint.focused {
        pc.hint.focused = kb_focused;
        if kb_focused || (!over_trig && !over_pan) {
            hint_show(pc.hint, kb_focused, now, rm);
        }
    }

    // Click toggles immediately
    if ui.was_clicked(trig_id) {
        hint_show(pc.hint, !pc.hint.open, now, rm);
    }

    // Escape dismisses immediately even while hovered or focused!
    if pc.hint.open && ui.key_pressed_named("Escape") {
        hint_show(pc.hint, false, now, rm);
    } else if pc.hint.open && panel_b.size.width > 1.0 && ui.mouse_down_outside2(trig_b, panel_b) {
        hint_show(pc.hint, false, now, rm);
    }

    // Sample Fade (still runs 0.09s under reduced motion!) and Presence slide (snaps on warm or rm)
    let fade_t = fade_at(pc.hint.fade, now);
    if fade_t < 1.0 { ui.request_animation_frame(); }
    let opacity = kui_ui::clamp01(fade_sample(pc.hint.fade, now));

    let a: f32 = if pc.hint.instant || rm {
        1.0
    } else {
        let p_raw, p_act = pc.hint.presence.value(rm);
        if p_act { ui.request_animation_frame(); }
        kui_ui::clamp01(p_raw)
    };

    var trigger = kui_ui::div(ui)
        .id_u64(trig_id)
        .role(kgpui::Role.Button)
        .aria_label(pc.hint.name)
        .expanded(pc.hint.open)
        .tab_index(0)
        .h(36.0)
        .px_pad(10.0)
        .flex_none()
        .rounded(r)
        .bg(p.panel)
        .hover_bg(p.hover)
        .active_bg(p.line)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(6.0)
        .cursor_pointer()
        .focus_ring(p.focus);
    if pc.hint.badge.len > 0 {
        trigger = trigger.child(kui_ui::text_el(ui, pc.hint.badge).text_size(13.0).text_color(p.ink).whitespace_nowrap());
    }
    trigger = trigger.child(kui_ui::text_el(ui, pc.hint.name).text_size(13.0).text_color(p.ink).whitespace_nowrap());

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .flex_col()
        .items_center()
        .child(trigger);

    if pc.hint.open || opacity > 0.001 {
        let vw = ui.viewport_w;
        let vh = ui.viewport_h;
        let card_max_w = max(1.0, min(280.0, vw - 24.0));
        let gap_y = 6.0 + (1.0 - a) * 3.0;
        let est_h = max(115.0, pc.hint.measured_h);
        let anchor_pt, above = kui::place_anchor_box(trig_b, vw, vh, est_h, gap_y, 8.0);

        let root_b = ui.bounds_of(base);
        var ox: f32 = 0.0;
        var oy: f32 = 0.0;
        let ost = ui.states.get(origin_id);
        if ost != null {
            ox = ost.bounds.origin.x;
            oy = ost.bounds.origin.y;
        } else if root_b.size.width > 0.0 || root_b.size.height > 0.0 {
            ox = root_b.origin.x;
            oy = root_b.origin.y;
        } else if trig_b.size.width > 0.0 || trig_b.size.height > 0.0 {
            ox = trig_b.origin.x;
            oy = trig_b.origin.y;
        }

        let px_x = min(max(8.0, anchor_pt.x), max(8.0, vw - 8.0 - card_max_w));
        var card = kui_ui::div(ui)
            .id_u64(panel_id)
            .role(kgpui::Role.Group)
            .aria_label(pc.hint.name)
            .overlay()
            .absolute()
            .left(px_x - ox)
            .max_w(card_max_w)
            .w(card_max_w)
            .p(16.0)
            .rounded(r)
            .bg(p.panel)
            .text_color(p.ink)
            .border_1()
            .border_color(p.line)
            .shadow_md()
            .opacity(opacity)
            .flex_col()
            .child(body);
        if above {
            card = card.bottom(oy - anchor_pt.y);
        } else {
            card = card.top(anchor_pt.y - oy);
        }
        ui.nodes[card.idx].style.stop_propagation = true;

        let origin_wrap = kui_ui::div(ui)
            .id_u64(origin_id)
            .absolute()
            .left(0.0)
            .top(0.0)
            .size(0.0)
            .child(card);
        root = root.child(origin_wrap);
    }

    root
}

fn render(pc: PreviewCard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let avatar_col = kui_ui::rgb(0x547260);
    let body = kui_ui::div(ui)
        .flex_col()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .size(26.0)
                .flex_none()
                .rounded_full()
                .bg(avatar_col)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, pc.hint.badge).text_size(10.0).text_color(kgpui::white()).whitespace_nowrap())
        )
        .child(kui_ui::text_el(ui, pc.hint.name).text_size(15.0).text_color(p.ink))
        .child(kui_ui::text_el(ui, pc.role_text).text_size(13.0).text_color(p.secondary))
        .child(kui_ui::text_el(ui, pc.bio_text).text_size(13.0).line_height(18.46).text_color(p.ink));
    render_with_body(pc, ui, body)
}

var g_pc: PreviewCard = PreviewCard {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let role_s = kui::tr(ui, "Product designer · Design systems", "产品设计师 · 设计系统");
    let bio_s = kui::tr(ui, "Working on the next generation of workspace tools.", "正在设计下一代工作区工具。");
    if ui.begin_demo("demo:hover-card", true) {
        g_pc = new("preview-jasmine", "Jasmine Brooks", "JB", role_s, bio_s);
    }
    g_pc.role_text = role_s;
    g_pc.bio_text = bio_s;

    let card_el = g_pc.render(ui);
    kui_ui::div(ui)
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(card_el)
}
