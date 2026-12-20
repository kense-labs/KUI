// Accordion — Collapsible sections with measured-height spring animation (Fold),
// single-open or multiple-open mode, continuous chevron rotation, and full Up/Down/Home/End keyboard nav.
// Exact 1:1 pure-K port of KUI registry/src/components/accordion.rs
// and apps/story/src/family_story/navigation.rs.

namespace kui_accordion;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

struct AccordionItem {
    title: const u8[:],
    body: const u8[:],
}

struct AccordionChanged {
    index: i64 = -1,
    expanded: bool = false,
}

struct Accordion {
    id_str: const u8[:],
    open_idx: i64 = 0, // -1 = none open
    multiple: bool = false,
    open_mask: u64 = 1,
}

fn new(id: const u8[:] = "accordion", initial: i64 = 0) -> Accordion {
    let mask: u64 = if initial >= 0 && initial < 63 { (1 << (initial as u64)) } else { 0 };
    Accordion {
        id_str: id,
        open_idx: initial,
        multiple: false,
        open_mask: mask,
    }
}

fn multiple(acc: Accordion, allow: bool) -> Accordion {
    var out = acc;
    out.multiple = allow;
    out
}

fn fit_w(vw: f32, ideal: f32) -> f32 {
    max(1.0, min(vw - 24.0, ideal))
}

fn render(acc: Accordion&, ui: kui_ui::Ui&, items: const AccordionItem[:]) -> kui_ui::El, AccordionChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(acc.id_str);
    let head_ns = kui_ui::eid_child(base, "heading");
    let fold_ns = kui_ui::eid_child(base, "fold");
    let body_ns = kui_ui::eid_child(base, "body");

    var ev = AccordionChanged {};
    var anim_active = false;

    // 1. Handle clicks and Up/Down/Home/End focus navigation (break immediately on focus move!)
    let n = items.len;
    var i: i64 = 0;
    while i < n {
        let hid = kui_ui::eid_index(head_ns, i);
        if ui.was_clicked(hid) {
            if acc.multiple {
                if i < 63 {
                    let bit: u64 = 1 << (i as u64);
                    acc.open_mask ^= bit;
                    ev = AccordionChanged { index: i, expanded: (acc.open_mask & bit) != 0 };
                }
            } else {
                if acc.open_idx == i {
                    acc.open_idx = -1;
                    ev = AccordionChanged { index: i, expanded: false };
                } else {
                    acc.open_idx = i;
                    ev = AccordionChanged { index: i, expanded: true };
                }
            }
            break;
        }
        i += 1;
    }

    if n > 1 {
        var ki: i64 = 0;
        while ki < n {
            let hid = kui_ui::eid_index(head_ns, ki);
            if ui.is_focused(hid) {
                var target: i64 = -1;
                if ui.key_pressed_named("Down") {
                    target = (ki + 1) % n;
                } else if ui.key_pressed_named("Up") {
                    target = (ki + n - 1) % n;
                } else if ui.key_pressed_named("Home") {
                    target = 0;
                } else if ui.key_pressed_named("End") {
                    target = n - 1;
                }
                if target >= 0 {
                    ui.set_focus(kui_ui::eid_index(head_ns, target), true);
                    break;
                }
            }
            ki += 1;
        }
    }

    // 2. Outer column without card chrome (matches Rust `column().w(fit(w, 460.))`)
    let w_cap = fit_w(ui.viewport_w, 460.0);
    var col = kui_ui::div(ui)
        .id_u64(base)
        .w(w_cap)
        .min_w(0.0)
        .flex_col();

    var ri: i64 = 0;
    while ri < n {
        let item = items[ri];
        let hid = kui_ui::eid_index(head_ns, ri);
        let fid = kui_ui::eid_index(fold_ns, ri);
        let bid = kui_ui::eid_index(body_ns, ri);
        let is_open = if acc.multiple {
            ri < 63 && ((acc.open_mask >> (ri as u64)) & 1) != 0
        } else {
            acc.open_idx == ri
        };

        var frac: f32 = if is_open { 1.0 } else { 0.0 };
        var saved_h: f32 = 70.0;
        let measured_b = ui.bounds_of(bid);
        {
            let fs .= ui.state_of(fid);
            if !fs.initialized {
                fs.initialized = true;
                fs.primary_slide.reset(frac);
                fs.float_val = 70.0;
            }
            if measured_b.size.height > 1.0 {
                fs.float_val = measured_b.size.height;
            }
            saved_h = max(1.0, fs.float_val);
            fs.primary_slide.duration(if is_open { 1.0 } else { 0.0 }, 0.22, rm);
            let f_raw, fa = fs.primary_slide.value(rm);
            frac = kui_ui::clamp01(f_raw);
            if fa { anim_active = true; }
        }

        let hdr = kui_ui::div(ui)
            .id_u64(hid)
            .role(kgpui::Role.Button)
            .aria_label(item.title)
            .expanded(is_open)
            .tab_index(0)
            .w_full()
            .h(50.0)
            .px_pad(16.0)
            .rounded(r)
            .hover_bg(p.hover)
            .active_bg(p.line)
            .flex_row()
            .items_center()
            .justify_between()
            .gap(12.0)
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui_ui::text_el(ui, item.title).text_size(13.0).text_color(p.ink).flex_1().min_w(0.0))
            .child(kui::glyph_chevron_rotated(ui, 16.0, p.secondary, frac * PI));

        col = col.child(hdr);

        if is_open || frac > 0.001 {
            let inner = kui_ui::div(ui)
                .id_u64(bid)
                .w_full()
                .flex_col()
                .flex_none()
                .relative()
                .top(-6.0 * (1.0 - frac))
                .opacity(frac)
                .px_pad(16.0)
                .pb(16.0)
                .child(kui_ui::text_el(ui, item.body).text_size(14.0).line_height(19.88).text_color(p.secondary));

            var fold_box = kui_ui::div(ui)
                .w_full()
                .flex_col()
                .flex_none()
                .child(inner);
            // Drop fixed height & overflow clip once fully open so intrinsic height is preserved!
            if frac < 0.999 {
                fold_box = fold_box.h(saved_h * frac).overflow_hidden();
            }
            col = col.child(fold_box);
        }

        if ri + 1 < n {
            col = col.child(kui_ui::div(ui).w_full().h(1.0).bg(p.line));
        }
        ri += 1;
    }

    if anim_active { ui.request_animation_frame(); }
    return col, ev;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:accordion");
    let items: AccordionItem[2] = [
        AccordionItem {
            title: kui::tr(ui, "What is included?", "包含哪些内容？"),
            body: kui::tr(
                ui,
                "Keyboard-accessible controls, responsive layouts, and animation that follows your motion preference.",
                "包含支持键盘操作的控件、自适应布局，以及遵循系统减少动效设置的动画。"
            ),
        },
        AccordionItem {
            title: kui::tr(ui, "Can I use this in a product?", "可以在产品中使用吗？"),
            body: kui::tr(
                ui,
                "Install the component in your workspace and connect it to your own data.",
                "将组件安装到工作区，再连接自己的业务数据。"
            ),
        },
    ];

    var acc = new("faq-accordion", 0);
    {
        let rs .= ui.state_of(sid);
        if rs.initialized {
            acc.open_idx = rs.int_val - 1;
        } else {
            rs.initialized = true;
            rs.int_val = 1; // index 0 initially expanded
        }
    }

    let el, _ = acc.render(ui, items);
    {
        let rs .= ui.state_of(sid);
        rs.int_val = acc.open_idx + 1;
    }
    el
}
