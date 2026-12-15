// Popover — An anchored, non-modal contextual surface delegating to KUI's DisclosureSurface primitive.
// Exact 1:1 pure-K port of KUI registry/src/components/popover.rs,
// primitives/disclosure.rs, primitives/flyout.rs, and apps/story/src/family_story/workspace.rs.

namespace kui_popover;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.disclosure;

struct PopoverStyle {}

enum SurfaceEvent {
    None,
    Opened,
    Closed,
    Confirmed,
}

fn map_surface_event(ev: kui::SurfaceEvent) -> SurfaceEvent {
    match ev {
        Opened => SurfaceEvent.Opened,
        Closed => SurfaceEvent.Closed,
        Confirmed => SurfaceEvent.Confirmed,
        _ => SurfaceEvent.None,
    }
}

struct Popover {
    id_str: const u8[:],
    trigger_label: const u8[:],
    title: const u8[:],
    description: const u8[:] = "",
    body_text: const u8[:] = "",
    cancel_label: const u8[:] = "",
    confirm_label: const u8[:] = "",
    has_icon: bool = false,
    icon_glyph: kui::Glyph = kui::Glyph.HelpCircle,
    open: bool = false,
    surface: kui::DisclosureSurface = kui::DisclosureSurface {},
}

fn trigger_id(id: const u8[:]) -> u64 { kui::disclosure_trigger_id(id) }
fn panel_id(id: const u8[:]) -> u64 { kui::disclosure_panel_id(id) }
fn cancel_id(id: const u8[:]) -> u64 { kui::disclosure_cancel_id(id) }
fn accept_id(id: const u8[:]) -> u64 { kui::disclosure_accept_id(id) }

fn new(
    id: const u8[:] = "why",
    trigger_label: const u8[:] = "Why this status?",
    title: const u8[:] = "Ready for review",
) -> Popover {
    Popover {
        id_str: id,
        trigger_label: trigger_label,
        title: title,
        description: "",
        body_text: "",
        cancel_label: "",
        confirm_label: "",
        has_icon: false,
        icon_glyph: kui::Glyph.HelpCircle,
        open: false,
        surface: kui::disclosure_new(false),
    }
}

fn with_icon(pop: Popover, g: kui::Glyph) -> Popover {
    Popover { has_icon: true, icon_glyph: g, ..pop }
}

fn with_description(pop: Popover, desc: const u8[:]) -> Popover {
    Popover { description: desc, ..pop }
}

fn with_body_text(pop: Popover, body: const u8[:]) -> Popover {
    Popover { body_text: body, ..pop }
}

fn with_cancel(pop: Popover, label: const u8[:]) -> Popover {
    Popover { cancel_label: label, ..pop }
}

fn with_confirm(pop: Popover, label: const u8[:]) -> Popover {
    Popover { confirm_label: label, ..pop }
}

fn is_open(pop: const Popover&) -> bool {
    pop.surface.open
}

fn set_open(pop: Popover&, open: bool, rm: bool = false) {
    let eff_rm = rm || kui::disabled_motion();
    let _ = pop.surface.set_open(open, eff_rm);
    pop.open = pop.surface.open;
}

fn build_config(pop: const Popover&) -> kui::DisclosureConfig {
    var cfg = kui::disclosure_config(pop.id_str, pop.trigger_label, pop.title, false);
    if pop.has_icon {
        cfg = cfg.with_icon(pop.icon_glyph);
    }
    if pop.description.len > 0 {
        cfg = cfg.with_description(pop.description);
    }
    if pop.cancel_label.len > 0 {
        cfg = cfg.with_cancel(pop.cancel_label);
    }
    if pop.confirm_label.len > 0 {
        cfg = cfg.with_confirm(pop.confirm_label);
    }
    cfg
}

fn render_with_body(pop: Popover&, ui: kui_ui::Ui&, body: kui_ui::El) -> kui_ui::El, SurfaceEvent {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if pop.open != pop.surface.open {
        let _ = pop.surface.set_open(pop.open, rm);
    }
    var cfg = build_config(pop);
    if body.idx >= 0 {
        cfg = cfg.with_body(body);
    }
    let el, raw_ev = kui::disclosure_surface_render(pop.surface, ui, cfg);
    pop.open = pop.surface.open;
    return el, map_surface_event(raw_ev);
}

fn render(pop: Popover&, ui: kui_ui::Ui&) -> kui_ui::El, SurfaceEvent {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if pop.open != pop.surface.open {
        let _ = pop.surface.set_open(pop.open, rm);
    }
    var cfg = build_config(pop);
    if pop.body_text.len > 0 {
        let p = kui::paint_get();
        let body_el = kui_ui::text_el(ui, pop.body_text)
            .text_size(13.0)
            .line_height(18.0)
            .text_color(p.ink);
        cfg = cfg.with_body(body_el);
    }
    let el, raw_ev = kui::disclosure_surface_render(pop.surface, ui, cfg);
    pop.open = pop.surface.open;
    return el, map_surface_event(raw_ev);
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let sid = kui_ui::eid_hash("demo:popover");

    var pop = new(
        "why",
        kui::tr(ui, "Why this status?", "为什么是这个状态？"),
        kui::tr(ui, "Ready for review", "可供评审"),
    )
    .with_icon(kui::Glyph.HelpCircle)
    .with_description(kui::tr(
        ui,
        "All required checks passed. Invite a teammate when you want a second pair of eyes.",
        "所有必需检查均已通过。可以邀请队友一起审阅。",
    ))
    .with_cancel(kui::tr(ui, "Got it", "知道了"));

    {
        let rs .= ui.state_of(sid);
        if rs.initialized {
            pop.surface.open = rs.bool_val;
            pop.open = rs.bool_val;
            pop.surface.progress = rs.primary_slide;
            pop.surface.measured_height = rs.float_val;
            pop.surface.last_above = (rs.int_val & 1) != 0;
        }
    }

    let pop_el, _ = pop.render(ui);

    {
        let rs .= ui.state_of(sid);
        rs.initialized = true;
        rs.bool_val = pop.surface.open;
        rs.primary_slide = pop.surface.progress;
        rs.float_val = pop.surface.measured_height;
        rs.int_val = if pop.surface.last_above { 1 } else { 0 };
    }

    kui_ui::div(ui)
        .flex_col()
        .items_center()
        .gap_3()
        .child(pop_el)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Anchored context stays close to its trigger", "在按钮旁查看状态说明"))
                .text_size(12.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        )
}
