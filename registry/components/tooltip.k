// Tooltip — A compact description exposed by hover, keyboard focus, or touch/click.
// Exact 1:1 pure-K port of KUI registry/src/components/tooltip.rs,
// primitives/nav.rs (Hint, Fade, HintWarmth), and apps/story/src/family_story/navigation.rs.

namespace kui_tooltip;

import std;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.flyout;
import primitives.glyph;

struct Hint {
    id_str: const u8[:],
    name: const u8[:],
    text: const u8[:],
    marker: kui::Glyph = kui::Glyph.HelpCircle,
    pinned: bool = false,
    open: bool = false,
    over: bool = false,
    over_panel: bool = false,
    focused: bool = false,
    instant: bool = false,
    pending_active: bool = false,
    pending_open: bool = false,
    pending_at: f64 = 0.0,
    fade_from: f32 = 0.0,
    fade_to: f32 = 0.0,
    fade_start: f64 = -1.0,
    fade_secs: f32 = 0.15,
    presence: kui_ui::Slide = kui_ui::Slide {},
    presence_init: bool = false,
    measured_w: f32 = 0.0,
    measured_h: f32 = 0.0,
}

struct Tooltip {
    hint: Hint,
}

fn new(id: const u8[:], name: const u8[:], text: const u8[:]) -> Tooltip {
    Tooltip {
        hint: Hint {
            id_str: id,
            name: name,
            text: text,
            marker: kui::Glyph.HelpCircle,
            pinned: false,
            open: false,
            presence: kui_ui::slide_new(0.0),
            presence_init: true,
            ..
        },
    }
}

fn fade_sample(h: const Hint&, now: f64) -> f32, bool {
    if h.fade_start < 0.0 {
        return h.fade_to, false;
    }
    let dt = max(0.0, (now - h.fade_start) as f32);
    let t = min(1.0, dt / max(0.001, h.fade_secs));
    let v = h.fade_from + (h.fade_to - h.fade_from) * t;
    return kui_ui::clamp01(v), t < 1.0;
}

fn fade_set(h: Hint&, visible: bool, seconds: f32, now: f64) {
    let to: f32 = if visible { 1.0 } else { 0.0 };
    if to == h.fade_to && h.fade_start >= 0.0 {
        return;
    }
    let cur, _ = fade_sample(h, now);
    if cur == to {
        h.fade_from = to;
        h.fade_to = to;
        h.fade_start = -1.0;
        return;
    }
    h.fade_from = cur;
    h.fade_to = to;
    h.fade_start = now;
    h.fade_secs = max(0.001, seconds);
}

fn hint_show(h: Hint&, ui: kui_ui::Ui&, open: bool, rm: bool, now: f64) {
    h.pending_active = false;
    if h.open == open {
        h.pinned = open;
        return;
    }
    h.open = open;
    h.pinned = open;
    // Update per-Ui warmth clock (300ms warmth window matching nav.rs HintWarmth)
    let warmth_id = kui_ui::eid_hash("kui:hint-warmth:tooltip");
    {
        let ws .= ui.state_of(warmth_id);
        ws.initialized = true;
        ws.float_val = now as f32;
    }
    let fade_dur: f32 = if rm { 0.09 } else if open { 0.15 } else { 0.09 };
    fade_set(h, open, fade_dur, now);
    if !h.presence_init {
        h.presence_init = true;
        h.presence.reset(if open { 0.0 } else { 1.0 });
    }
    h.presence.duration(if open { 1.0 } else { 0.0 }, if open { 0.15 } else { 0.10 }, rm);
    ui.request_animation_frame();
}

fn hint_schedule(h: Hint&, ui: kui_ui::Ui&, open: bool, delay_ms: f64, rm: bool, now: f64) {
    if delay_ms <= 0.0 {
        hint_show(h, ui, open, rm, now);
        return;
    }
    h.pending_active = true;
    h.pending_open = open;
    h.pending_at = now + delay_ms / 1000.0;
    ui.request_animation_frame();
}

fn fit_w(vw: f32, ideal: f32) -> f32 {
    max(1.0, min(vw - 24.0, ideal))
}

fn render(tt: Tooltip&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();

    let base = kui_ui::eid_hash(tt.hint.id_str);
    let trig_id = kui_ui::eid_child(base, "hint");
    let panel_id = kui_ui::eid_child(base, "hint-panel");
    let origin_id = kui_ui::eid_child(base, "origin");
    let warmth_id = kui_ui::eid_hash("kui:hint-warmth:tooltip");

    if !tt.hint.presence_init {
        tt.hint.presence_init = true;
        let init_v: f32 = if tt.hint.open || tt.hint.pinned { 1.0 } else { 0.0 };
        tt.hint.open = tt.hint.open || tt.hint.pinned;
        tt.hint.presence.reset(init_v);
        tt.hint.fade_from = init_v;
        tt.hint.fade_to = init_v;
        tt.hint.fade_start = -1.0;
    }

    let trig_b = ui.bounds_of(trig_id);
    let panel_b = ui.bounds_of(panel_id);
    if panel_b.size.width > 1.0 { tt.hint.measured_w = panel_b.size.width; }
    if panel_b.size.height > 1.0 { tt.hint.measured_h = panel_b.size.height; }

    // 1. Fire any due scheduled open/close timer
    if tt.hint.pending_active {
        if now >= tt.hint.pending_at {
            let target = tt.hint.pending_open;
            hint_show(tt.hint, ui, target, rm, now);
        } else {
            ui.request_animation_frame();
        }
    }

    // 2. Hover edge transitions on trigger and tooltip panel (250ms cold delay, 0ms warm <300ms, 120ms panel leave grace)
    let over_now = ui.is_hovered(trig_id);
    let over_panel_now = (tt.hint.open || tt.hint.fade_to > 0.01) && (ui.is_hovered(panel_id) || (panel_b.size.width > 1.0 && panel_b.contains(ui.mouse_pos)));

    if over_now != tt.hint.over {
        tt.hint.over = over_now;
        if over_now {
            var is_warm = false;
            {
                let ws = ui.states.get(warmth_id);
                if ws != null && ws.initialized {
                    let elapsed = now - ws.float_val;
                    if elapsed >= 0.0 && elapsed < 0.300 {
                        is_warm = true;
                    }
                }
            }
            tt.hint.instant = is_warm;
            hint_schedule(tt.hint, ui, true, if is_warm { 0.0 } else { 250.0 }, rm, now);
        } else if !over_panel_now {
            hint_schedule(tt.hint, ui, false, 0.0, rm, now);
        }
    }

    if over_panel_now != tt.hint.over_panel {
        tt.hint.over_panel = over_panel_now;
        if over_panel_now {
            hint_schedule(tt.hint, ui, true, 0.0, rm, now);
        } else if !over_now {
            hint_schedule(tt.hint, ui, false, 120.0, rm, now);
        }
    }

    // 3. Keyboard focus-visible opens immediately; losing keyboard focus closes if not hovered
    let kb_focus = ui.is_focus_visible(trig_id);
    if kb_focus != tt.hint.focused {
        tt.hint.focused = kb_focus;
        if kb_focus || (!over_now && !over_panel_now) {
            tt.hint.instant = false;
            hint_show(tt.hint, ui, kb_focus, rm, now);
        }
    }

    // 4. Click toggles open even while hovered; Escape or outside click always dismisses
    if ui.was_clicked(trig_id) {
        tt.hint.instant = false;
        hint_show(tt.hint, ui, !tt.hint.open, rm, now);
    } else if tt.hint.open && ui.key_pressed_named("Escape") {
        hint_show(tt.hint, ui, false, rm, now);
    } else if tt.hint.open && trig_b.size.width > 0.0 && ui.mouse_down_outside2(trig_b, panel_b) {
        hint_show(tt.hint, ui, false, rm, now);
    }

    // 5. Sample presence spring (disabled when instant or rm) & opacity Fade (runs under rm too!)
    let pres_raw, pres_active = tt.hint.presence.value(rm);
    let a: f32 = if tt.hint.instant || rm { 1.0 } else { kui_ui::clamp01(pres_raw) };
    let opacity, fade_active = fade_sample(tt.hint, now);
    if (!tt.hint.instant && !rm && pres_active) || fade_active {
        ui.request_animation_frame();
    }

    let trigger = kui_ui::div(ui)
        .id_u64(trig_id)
        .role(kgpui::Role.Button)
        .aria_label(tt.hint.name)
        .tab_index(0)
        .size(32.0)
        .p(0.0)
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
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::glyph_icon(ui, tt.hint.marker, 16.0, p.secondary));

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .flex_col()
        .items_center()
        .child(trigger);

    if tt.hint.open || opacity > 0.001 {
        let max_tip_w = fit_w(ui.viewport_w, 245.0);
        let text_w = kui_ui::measure_text_width(tt.hint.text, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let est_w = if tt.hint.measured_w > 1.0 {
            min(max_tip_w, tt.hint.measured_w)
        } else {
            min(max_tip_w, max(40.0, text_w + 20.0))
        };
        let inner_w = max(1.0, est_w - 20.0);
        let est_lines = max(1.0, ceil(text_w / inner_w));
        let est_h = if tt.hint.measured_h > 1.0 {
            tt.hint.measured_h
        } else {
            est_lines * 17.04 + 20.0
        };

        let gap_y = 6.0 + (1.0 - a) * 3.0;
        let anchor_b = if trig_b.size.width > 0.0 {
            trig_b
        } else {
            kui_ui::bounds(ui.viewport_w * 0.5 - 16.0, ui.viewport_h * 0.5 - 16.0, 32.0, 32.0)
        };
        let pt, _ = kui::place_flyout_with_side(
            anchor_b,
            est_w,
            est_h,
            ui.viewport_w,
            ui.viewport_h,
            kui::FlyoutSide.Top,
            kui::FlyoutAlign.Center,
            gap_y,
            8.0,
        );

        var ox: f32 = 0.0;
        var oy: f32 = 0.0;
        let ost = ui.states.get(origin_id);
        if ost != null {
            ox = ost.bounds.origin.x;
            oy = ost.bounds.origin.y;
        } else if trig_b.size.width > 0.0 || trig_b.size.height > 0.0 {
            ox = trig_b.origin.x;
            oy = trig_b.origin.y;
        }

        let bubble = kui_ui::div(ui)
            .id_u64(panel_id)
            .role(kgpui::Role.Status)
            .aria_label(tt.hint.text)
            .max_w(max_tip_w)
            .p(9.0)
            .rounded(r)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_md()
            .opacity(opacity)
            .child(
                kui_ui::text_el(ui, tt.hint.text)
                    .text_size(12.0)
                    .line_height(17.04)
                    .text_color(p.ink)
            );
        ui.nodes[bubble.idx].style.stop_propagation = true;

        let floating = bubble
            .overlay()
            .absolute()
            .left(pt.x - ox)
            .top(pt.y - oy);

        let origin_wrap = kui_ui::div(ui)
            .id_u64(origin_id)
            .absolute()
            .left(0.0)
            .top(0.0)
            .size(0.0)
            .child(floating);

        root = root.child(origin_wrap);
    }

    root
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

var demo_previews: Tooltip[16] = [
    Tooltip { hint: Hint { id_str: "visibility-tip", name: "", text: "" } };
    16
];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:tooltip:0", "demo:tooltip:1", "demo:tooltip:2", "demo:tooltip:3",
    "demo:tooltip:4", "demo:tooltip:5", "demo:tooltip:6", "demo:tooltip:7",
    "demo:tooltip:8", "demo:tooltip:9", "demo:tooltip:10", "demo:tooltip:11",
    "demo:tooltip:12", "demo:tooltip:13", "demo:tooltip:14", "demo:tooltip:15",
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let tt .= demo_previews[slot];
    if ui.begin_demo(DEMO_KEYS[slot]) {
        tt = new(
            "visibility-tip",
            kui::tr(ui, "Project visibility information", "项目可见性说明"),
            kui::tr(ui, "Only workspace members can view this project.", "只有工作区成员能查看此项目。"),
        );
    }
    tt.hint.name = kui::tr(ui, "Project visibility information", "项目可见性说明");
    tt.hint.text = kui::tr(ui, "Only workspace members can view this project.", "只有工作区成员能查看此项目。");

    let tip_el = tt.render(ui);

    kui_ui::div(ui)
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(tip_el)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Hover or focus the icon", "悬停或聚焦图标"))
                .text_size(12.0)
                .line_height(17.04)
                .text_color(p.secondary)
                .whitespace_nowrap()
        )
}
