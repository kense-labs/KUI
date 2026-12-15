// Disclosure / modal / overlay surface open-close state, animated presence, focus trap, and anchored placement.
// Exact 1:1 port of KUI registry/src/primitives/disclosure.rs.

namespace kui;

import std;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import foundation.init;
import .control;
import .family;
import .glyph;
import .flyout;

enum SurfaceEvent {
    None,
    Opened,
    Closed,
    Confirmed,
}

struct DisclosureSurface {
    open: bool = false,
    progress: kui_ui::Slide = kui_ui::Slide {},
    measured_height: f32 = 0.0,
    last_above: bool = false,
}

fn disclosure_new(initial_open: bool = false) -> DisclosureSurface {
    let v: f32 = if initial_open { 1.0 } else { 0.0 };
    DisclosureSurface {
        open: initial_open,
        progress: kui_ui::slide_new(v),
        measured_height: 0.0,
        last_above: false,
    }
}

fn set_open(s: DisclosureSurface&, open: bool, reduced_motion: bool) -> SurfaceEvent {
    if s.open == open { return SurfaceEvent.None; }
    s.open = open;
    s.progress.duration(
        if open { 1.0 } else { 0.0 },
        if open { 0.32 } else { 0.16 },
        reduced_motion,
    );
    if open { SurfaceEvent.Opened } else { SurfaceEvent.Closed }
}

fn toggle_open(s: DisclosureSurface&, reduced_motion: bool) -> SurfaceEvent {
    s.set_open(!s.open, reduced_motion)
}

fn factor(s: DisclosureSurface&, reduced_motion: bool) -> f32, bool {
    let v, active = s.progress.value(reduced_motion);
    return kui_ui::clamp01(v), active;
}

fn is_visible(s: DisclosureSurface&, reduced_motion: bool) -> bool {
    let v, _ = s.factor(reduced_motion);
    s.open || v >= 0.002
}

struct DisclosureConfig {
    id: const u8[:] = "surface",
    label: const u8[:] = "",
    title: const u8[:] = "",
    description: const u8[:] = "",
    confirm: const u8[:] = "",
    cancel: const u8[:] = "",
    has_glyph: bool = false,
    glyph: Glyph = Glyph.HelpCircle,
    modal: bool = false,
    body_idx: i32 = -1,
}

fn disclosure_config(
    id: const u8[:],
    label: const u8[:],
    title: const u8[:],
    modal: bool = false,
) -> DisclosureConfig {
    DisclosureConfig {
        id: id,
        label: label,
        title: title,
        description: "",
        confirm: "",
        cancel: "",
        has_glyph: false,
        glyph: Glyph.HelpCircle,
        modal: modal,
        body_idx: -1,
    }
}

fn with_icon(cfg: DisclosureConfig, g: Glyph) -> DisclosureConfig {
    DisclosureConfig { has_glyph: true, glyph: g, ..cfg }
}

fn with_description(cfg: DisclosureConfig, desc: const u8[:]) -> DisclosureConfig {
    DisclosureConfig { description: desc, ..cfg }
}

fn with_confirm(cfg: DisclosureConfig, label: const u8[:]) -> DisclosureConfig {
    DisclosureConfig { confirm: label, ..cfg }
}

fn with_cancel(cfg: DisclosureConfig, label: const u8[:]) -> DisclosureConfig {
    DisclosureConfig { cancel: label, ..cfg }
}

fn with_body(cfg: DisclosureConfig, body: kui_ui::El) -> DisclosureConfig {
    DisclosureConfig { body_idx: body.idx, ..cfg }
}

fn disclosure_trigger_id(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(id)
}

fn disclosure_panel_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "surface-panel")
}

fn disclosure_dismiss_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "dismiss")
}

fn disclosure_cancel_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "cancel")
}

fn disclosure_accept_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "accept")
}

fn disclosure_backdrop_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "backdrop")
}

recursive fn disclosure_collect_tab_stops(ui: const kui_ui::Ui&, idx: i32, out: u64[..64]&) {
    if idx < 0 || idx >= (ui.nodes.len as i32) || out.len >= 64 { return; }
    let node = ui.nodes[idx];
    if node.style.display == kui_ui::Display.None { return; }
    if node.eid != 0 && node.style.tab_index >= 0 && !node.style.disabled {
        out.push(node.eid);
    }
    var c = node.first_child;
    while c >= 0 {
        disclosure_collect_tab_stops(ui, c, out);
        c = ui.nodes[c].next_sibling;
    }
}

fn disclosure_command(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    primary: bool,
    modal: bool,
    interactive: bool,
    p: Paint,
    r: f32,
) -> kui_ui::El {
    let tone = if primary { Tone.Primary } else { Tone.Surface };
    var btn = face(ui, "", label, 36.0, r, tone)
        .px_pad(12.0)
        .text_size(13.0)
        .hover_bg(if primary { primary_hover(p, 0.16) } else { p.hover });
    if interactive {
        btn = btn.id_u64(eid);
    } else {
        btn = btn.tab_index(-1);
    }
    if !modal {
        btn = btn.flex_1();
    }
    if !primary {
        btn = btn.border_1().border_color(p.line);
    }
    btn.text(label)
}

fn disclosure_surface_render(
    s: DisclosureSurface&,
    ui: kui_ui::Ui&,
    cfg: DisclosureConfig,
) -> kui_ui::El, SurfaceEvent {
    let p = paint_get();
    let r = theme_global().tokens.radius.md;
    let rm = disabled_motion() || ui.reduced_motion;

    let base = kui_ui::eid_hash(cfg.id);
    let trig_id = base;
    let panel_id = kui_ui::eid_child(base, "surface-panel");
    let dismiss_id = kui_ui::eid_child(base, "dismiss");
    let cancel_id = kui_ui::eid_child(base, "cancel");
    let accept_id = kui_ui::eid_child(base, "accept");
    let backdrop_id = kui_ui::eid_child(base, "backdrop");
    let origin_id = kui_ui::eid_child(base, "origin");
    let closing_id = kui_ui::eid_child(base, "closing");

    let trig_b = ui.bounds_of(trig_id);
    let panel_b = ui.bounds_of(panel_id);
    if panel_b.size.height > 1.0 {
        s.measured_height = panel_b.size.height;
    }

    var ev = SurfaceEvent.None;
    let kb_act = ui.click_from_keyboard;

    if s.open {
        var outside_down = false;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let item = ui.events[ei];
            if item.kind == kui_ui::UiEventKind.MouseDown {
                let pt = kui_ui::point(item.x, item.y);
                if !trig_b.contains(pt) && !panel_b.contains(pt) {
                    outside_down = true;
                }
            }
            ei += 1;
        }

        if ui.key_pressed_named("Escape") {
            let _ = s.set_open(false, rm);
            ui.set_focus(trig_id, true);
            ev = SurfaceEvent.Closed;
        } else if cfg.confirm.len > 0 && ui.was_clicked(accept_id) {
            let _ = s.set_open(false, rm);
            ui.set_focus(trig_id, kb_act);
            ev = SurfaceEvent.Confirmed;
        } else if cfg.cancel.len > 0 && ui.was_clicked(cancel_id) {
            let _ = s.set_open(false, rm);
            ui.set_focus(trig_id, kb_act);
            ev = SurfaceEvent.Closed;
        } else if cfg.modal && ui.was_clicked(dismiss_id) {
            let _ = s.set_open(false, rm);
            ui.set_focus(trig_id, kb_act);
            ev = SurfaceEvent.Closed;
        } else if cfg.modal && ui.was_clicked(backdrop_id) {
            let _ = s.set_open(false, rm);
            ui.set_focus(trig_id, false);
            ev = SurfaceEvent.Closed;
        } else if !cfg.modal && outside_down {
            let _ = s.set_open(false, rm);
            ui.set_focus(trig_id, false);
            ev = SurfaceEvent.Closed;
        } else if ui.was_clicked(trig_id) {
            let _ = s.set_open(false, rm);
            ui.set_focus(trig_id, kb_act);
            ev = SurfaceEvent.Closed;
        }
    } else if ui.was_clicked(trig_id) {
        let _ = s.set_open(true, rm);
        if cfg.modal {
            ui.set_focus(dismiss_id, kb_act);
        } else {
            ui.set_focus(panel_id, kb_act);
        }
        ev = SurfaceEvent.Opened;
    }

    // Modal Tab / Shift+Tab focus trap across [dismiss, ...body..., cancel, accept].
    if s.open && cfg.modal && ui.key_pressed_named("Tab") && ui.events_dispatched {
        var trap: u64[..64] = [];
        trap.push(dismiss_id);
        if cfg.body_idx >= 0 {
            disclosure_collect_tab_stops(ui, cfg.body_idx, trap);
        }
        if cfg.cancel.len > 0 && trap.len < 64 { trap.push(cancel_id); }
        if cfg.confirm.len > 0 && trap.len < 64 { trap.push(accept_id); }

        var shift = false;
        var ti: i64 = 0;
        while ti < ui.events.len {
            let item = ui.events[ti];
            if item.kind == kui_ui::UiEventKind.KeyDown && ui.event_key_name(item) == "Tab" {
                shift = item.shift;
            }
            ti += 1;
        }

        var in_trap = false;
        var fi: i64 = 0;
        while fi < trap.len {
            if ui.focused_eid == trap[fi] {
                in_trap = true;
                break;
            }
            fi += 1;
        }
        if !in_trap && trap.len > 0 {
            let dest = if shift { trap[trap.len - 1] } else { trap[0] };
            ui.set_focus(dest, true);
        }
    }

    var trig = face(
        ui,
        "",
        cfg.label,
        34.0,
        r,
        if cfg.modal { Tone.Primary } else { Tone.Surface },
    )
        .id_u64(trig_id)
        .text_size(13.0)
        .tab_index(if s.open && cfg.modal { -1 } else { 0 })
        .relative()
        .px_pad(12.0)
        .border_1()
        .border_color(p.line)
        .expanded(s.open)
        .hover_bg(if cfg.modal { primary_hover(p, 0.12) } else { p.hover });
    if cfg.has_glyph {
        trig = trig.child(glyph_icon(ui, cfg.glyph, 16.0, p.secondary));
    }
    if cfg.label.len > 0 {
        trig = trig.text(cfg.label);
    }

    var root = kui_ui::div(ui).relative().flex_row().child(trig);

    let a, anim_active = s.factor(rm);
    if anim_active { ui.request_animation_frame(); }
    if !s.open && a < 0.002 {
        return root, ev;
    }

    let vw = ui.viewport_w;
    let vh = ui.viewport_h;
    let base_w = max(
        1.0,
        min(
            vw - (if cfg.modal { 32.0 } else { 20.0 }),
            if cfg.modal { 440.0 } else { 256.0 },
        ),
    );
    let shift = 1.0 - a;
    let panel_w = base_w * (1.0 - shift * (if cfg.modal { 0.04 } else { 0.03 }));

    var copy = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, cfg.title)
                .font_medium()
                .text_size(if cfg.modal { 18.0 } else { 14.0 })
                .text_color(p.ink)
        );
    if cfg.description.len > 0 {
        copy = copy.child(
            kui_ui::text_el(ui, cfg.description)
                .text_color(p.secondary)
                .text_size(if cfg.modal { 14.0 } else { 13.0 })
                .line_height(if cfg.modal { 21.0 } else { 18.0 })
        );
    }

    var header = kui_ui::div(ui)
        .flex_row()
        .items_start()
        .gap(12.0)
        .child(copy);
    if cfg.modal {
        let close_name = tr(ui, "Close", "关闭");
        var dismiss_btn = face(ui, "", close_name, 32.0, r, Tone.Surface)
            .w(32.0)
            .border_1()
            .border_color(p.line)
            .hover_bg(p.hover)
            .child(glyph_icon(ui, Glyph.Close, 16.0, p.secondary));
        if s.open {
            dismiss_btn = dismiss_btn.id_u64(dismiss_id);
        } else {
            dismiss_btn = dismiss_btn.tab_index(-1);
        }
        header = header
            .p_6()
            .border_b_1()
            .border_color(p.line)
            .child(dismiss_btn);
    }

    var content = kui_ui::div(ui).flex_col().gap(8.0);
    if cfg.modal { content = content.p_6(); }
    if cfg.body_idx >= 0 {
        content = content.child(kui_ui::El { idx: cfg.body_idx, ui: ui });
    }
    if cfg.cancel.len > 0 || cfg.confirm.len > 0 {
        var action_row = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .flex_wrap()
            .gap(8.0);
        if cfg.modal { action_row = action_row.justify_end(); }
        if cfg.cancel.len > 0 {
            action_row = action_row.child(disclosure_command(ui, cancel_id, cfg.cancel, false, cfg.modal, s.open, p, r));
        }
        if cfg.confirm.len > 0 {
            action_row = action_row.child(disclosure_command(ui, accept_id, cfg.confirm, true, cfg.modal, s.open, p, r));
        }
        content = content.child(action_row);
    }

    var panel = kui_ui::div(ui)
        .id_u64(panel_id)
        .role(kgpui::Role.Dialog)
        .aria_label(cfg.title)
        .tab_index(-1)
        .overflow_y_scroll()
        .w(panel_w)
        .max_h(max(32.0, vh - 32.0))
        .flex_col()
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .shadow_lg()
        .opacity(a)
        .child(header)
        .child(content);
    if !cfg.modal {
        panel = panel.p_4().gap_3();
    }
    if !s.open {
        panel = panel.child(kui_ui::div(ui).id_u64(closing_id).absolute().inset_0());
    }
    ui.nodes[panel.idx].style.stop_propagation = true;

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

    let layer = if cfg.modal {
        var shade = kui_ui::div(ui)
            .absolute()
            .overlay()
            .left(-ox)
            .top(-oy)
            .w(vw)
            .h(vh)
            .flex_row()
            .justify_center()
            .items_center()
            .pt(16.0 * shift)
            .bg(kgpui::black().opacity(0.46 * a))
            .child(panel);
        if s.open {
            shade = shade.id_u64(backdrop_id);
        }
        shade
    } else {
        let est_h = max(120.0, s.measured_height);
        let anchor_pt, above = place_anchor_box(trig_b, vw, vh, est_h, 6.0, 10.0);
        s.last_above = above;
        let sign: f32 = if !above { -1.0 } else { 1.0 };
        let px_x = min(max(10.0, anchor_pt.x), max(10.0, vw - 10.0 - panel_w));
        var pop = panel.absolute().overlay().left(px_x - ox);
        if above {
            let anchor_y = min(vh - 10.0, anchor_pt.y + sign * 5.0 * shift);
            pop = pop
                .max_h(max(32.0, min(vh - 32.0, anchor_y - 10.0)))
                .bottom(oy - anchor_y);
        } else {
            let py = min(max(10.0, anchor_pt.y + sign * 5.0 * shift), max(10.0, vh - 10.0 - min(est_h, vh - 32.0)));
            pop = pop.top(py - oy);
        }
        pop
    };

    let origin_wrap = kui_ui::div(ui)
        .id_u64(origin_id)
        .absolute()
        .left(0.0)
        .top(0.0)
        .size(0.0)
        .child(layer);
    return root.child(origin_wrap), ev;
}
