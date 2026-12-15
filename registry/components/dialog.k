// Dialog — A modal decision surface delegating to KUI's DisclosureSurface primitive.
// Exact 1:1 pure-K port of KUI registry/src/components/dialog.rs,
// primitives/disclosure.rs, and apps/story/src/family_story/workspace.rs.

namespace kui_dialog;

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

struct DialogStyle {}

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

struct Dialog {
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
fn dismiss_id(id: const u8[:]) -> u64 { kui::disclosure_dismiss_id(id) }
fn cancel_id(id: const u8[:]) -> u64 { kui::disclosure_cancel_id(id) }
fn accept_id(id: const u8[:]) -> u64 { kui::disclosure_accept_id(id) }
fn backdrop_id(id: const u8[:]) -> u64 { kui::disclosure_backdrop_id(id) }

fn new(
    id: const u8[:] = "review",
    trigger_label: const u8[:] = "Review changes",
    title: const u8[:] = "Publish workspace",
) -> Dialog {
    Dialog {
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

fn with_icon(d: Dialog, g: kui::Glyph) -> Dialog {
    Dialog { has_icon: true, icon_glyph: g, ..d }
}

fn with_description(d: Dialog, desc: const u8[:]) -> Dialog {
    Dialog { description: desc, ..d }
}

fn with_body_text(d: Dialog, body: const u8[:]) -> Dialog {
    Dialog { body_text: body, ..d }
}

fn with_cancel(d: Dialog, label: const u8[:]) -> Dialog {
    Dialog { cancel_label: label, ..d }
}

fn with_confirm(d: Dialog, label: const u8[:]) -> Dialog {
    Dialog { confirm_label: label, ..d }
}

fn is_open(d: const Dialog&) -> bool {
    d.surface.open
}

fn set_open(d: Dialog&, open: bool, rm: bool = false) {
    let eff_rm = rm || kui::disabled_motion();
    let _ = d.surface.set_open(open, eff_rm);
    d.open = d.surface.open;
}

fn build_config(d: const Dialog&) -> kui::DisclosureConfig {
    var cfg = kui::disclosure_config(d.id_str, d.trigger_label, d.title, true);
    if d.has_icon {
        cfg = cfg.with_icon(d.icon_glyph);
    }
    if d.description.len > 0 {
        cfg = cfg.with_description(d.description);
    }
    if d.cancel_label.len > 0 {
        cfg = cfg.with_cancel(d.cancel_label);
    }
    if d.confirm_label.len > 0 {
        cfg = cfg.with_confirm(d.confirm_label);
    }
    cfg
}

fn render_with_body(d: Dialog&, ui: kui_ui::Ui&, body: kui_ui::El) -> kui_ui::El, SurfaceEvent {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if d.open != d.surface.open {
        let _ = d.surface.set_open(d.open, rm);
    }
    var cfg = build_config(d);
    if body.idx >= 0 {
        cfg = cfg.with_body(body);
    }
    let el, raw_ev = kui::disclosure_surface_render(d.surface, ui, cfg);
    d.open = d.surface.open;
    return el, map_surface_event(raw_ev);
}

fn render(d: Dialog&, ui: kui_ui::Ui&) -> kui_ui::El, SurfaceEvent {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if d.open != d.surface.open {
        let _ = d.surface.set_open(d.open, rm);
    }
    var cfg = build_config(d);
    if d.body_text.len > 0 {
        let p = kui::paint_get();
        let body_el = kui_ui::text_el(ui, d.body_text)
            .text_size(14.0)
            .line_height(21.0)
            .text_color(p.ink);
        cfg = cfg.with_body(body_el);
    }
    let el, raw_ev = kui::disclosure_surface_render(d.surface, ui, cfg);
    d.open = d.surface.open;
    return el, map_surface_event(raw_ev);
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let sid = kui_ui::eid_hash("demo:dialog");

    var dlg = new(
        "review",
        kui::tr(ui, "Review changes", "审阅更改"),
        kui::tr(ui, "Publish workspace", "发布工作区"),
    )
    .with_description(kui::tr(ui, "Your team will see these changes immediately.", "团队成员会立即看到这些更改。"))
    .with_body_text(kui::tr(ui, "Three files are ready to publish. You can still revise them later.", "有三个文件待发布，之后仍可继续修改。"))
    .with_cancel(kui::tr(ui, "Keep editing", "继续编辑"))
    .with_confirm(kui::tr(ui, "Publish now", "立即发布"));

    var published = false;
    {
        let rs .= ui.state_of(sid);
        if rs.initialized {
            dlg.surface.open = rs.bool_val;
            dlg.open = rs.bool_val;
            dlg.surface.progress = rs.primary_slide;
            dlg.surface.measured_height = rs.float_val;
            dlg.surface.last_above = (rs.int_val & 1) != 0;
            published = (rs.int_val & 2) != 0;
        }
    }

    let dlg_el, ev = dlg.render(ui);
    if ev == SurfaceEvent.Confirmed {
        published = true;
    }

    {
        let rs .= ui.state_of(sid);
        rs.initialized = true;
        rs.bool_val = dlg.surface.open;
        rs.primary_slide = dlg.surface.progress;
        rs.float_val = dlg.surface.measured_height;
        rs.int_val = (if dlg.surface.last_above { 1 } else { 0 }) | (if published { 2 } else { 0 });
    }

    let notice_txt = if published {
        kui::tr(ui, "Workspace published", "工作区已发布")
    } else {
        kui::tr(ui, "Opens a focused decision surface", "在对话框中确认发布")
    };

    kui_ui::div(ui)
        .flex_col()
        .items_center()
        .gap_3()
        .child(dlg_el)
        .child(
            kui_ui::text_el(ui, notice_txt)
                .text_size(12.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        )
}
