// CodeBlock — A labelled source excerpt composing CopyButton for clipboard feedback,
// horizontal scroll, and spring-animated fold disclosure.
// Pure-K port of KUI registry/src/components/code_block.rs + family_story/navigation.rs.

namespace kui_code_block;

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
import components.copy_button;

struct CodeBlock {
    id_str: const u8[:] = "code-block",
    filename: const u8[:] = "button.rs",
    language: const u8[:] = "Rust",
    source: const u8[:] = "Button::new(\"review\")\n    .label(\"Review changes\").secondary()",
    copy: kui_copy_button::CopyButton = kui_copy_button::CopyButton { id_str: "copy", .. },
    max_lines: i64 = 0,
    lines: i64 = 1,
    open: bool = false,
    fold: kui_ui::Slide = kui_ui::Slide {},
}

fn count_lines(s: const u8[:]) -> i64 {
    var n: i64 = 1;
    var i: i64 = 0;
    while i < s.len {
        if s[i] == '\n' { n += 1; }
        i += 1;
    }
    n
}

fn new(
    id: const u8[:] = "code-block",
    filename: const u8[:] = "button.rs",
    language: const u8[:] = "Rust",
    source: const u8[:] = "Button::new(\"review\")\n    .label(\"Review changes\").secondary()",
    max_lines_in: i64 = 0,
) -> CodeBlock {
    CodeBlock {
        id_str: id,
        filename: filename,
        language: language,
        source: source,
        copy: kui_copy_button::new(id, source, "Copy code"),
        max_lines: max_lines_in,
        lines: count_lines(source),
        open: false,
        fold: kui_ui::slide_new(0.0),
    }
}

fn max_lines(cb: CodeBlock, max_l: i64) -> CodeBlock {
    CodeBlock { max_lines: max_l, ..cb }
}

fn render(cb: CodeBlock&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let still = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(cb.id_str);
    let panel_id = kui_ui::eid_child(base, "panel");
    let fold_id = kui_ui::eid_child(base, "toggle-source");
    let source_id = kui_ui::eid_child(base, "source");

    cb.lines = count_lines(cb.source);
    let foldable = cb.max_lines > 0 && cb.max_lines < cb.lines;
    if foldable && ui.was_clicked(fold_id) {
        cb.open = !cb.open;
        cb.fold.duration(if cb.open { 1.0 } else { 0.0 }, 0.32, still);
    }

    let target_fold: f32 = if cb.open { 1.0 } else { 0.0 };
    if cb.fold.to != target_fold {
        cb.fold.duration(target_fold, 0.32, still);
    }
    let a_raw, fold_act = cb.fold.value(still);
    if fold_act { ui.request_animation_frame(); }
    let a = kui_ui::clamp01(a_raw);

    // Delegate clipboard write, receipt animation, failure handling, and 1.9s reset to CopyButton!
    cb.copy.id_str = cb.id_str;
    cb.copy.text = cb.source;
    cb.copy.label_str = kui::tr(ui, "Copy code", "复制代码");
    let copy_el, _ = cb.copy.render_result(ui);

    let fold_lbl = if cb.open {
        kui::tr(ui, "Show less", "收起")
    } else {
        kui::tr(ui, "Show all", "显示全部")
    };

    // Render ALL source lines inside a horizontally scrollable box with spring-animated fold height
    var src_box = kui_ui::div(ui)
        .id_u64(source_id)
        .tab_index(0)
        .w_full()
        .p(16.0)
        .border_t_1()
        .border_color(p.line)
        .bg(p.stage)
        .overflow_x_scroll()
        .flex_col();
    if foldable {
        let vis_lines = cb.max_lines + (cb.lines - cb.max_lines) * a;
        src_box = src_box.h(33.0 + 20.0 * vis_lines);
        ui.nodes[src_box.idx].style.overflow_y = kui_ui::Overflow.Hidden;
    }

    var line_start: i64 = 0;
    var i: i64 = 0;
    while i <= cb.source.len {
        let at_end = i == cb.source.len;
        if at_end || cb.source[i] == '\n' {
            let seg = cb.source[line_start..i];
            src_box = src_box.child(
                kui_ui::text_el(ui, if seg.len == 0 { " " } else { seg })
                    .h(20.0)
                    .flex_none()
                    .text_size(13.0)
                    .line_height(20.0)
                    .font_mono()
                    .text_color(p.ink)
                    .whitespace_nowrap()
            );
            line_start = i + 1;
        }
        i += 1;
    }

    let fit_w: f32 = max(1.0, min(536.0, ui.viewport_w - 24.0));
    var root = kui_ui::div(ui)
        .id_u64(panel_id)
        .w(fit_w)
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .p(12.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .child(kui::glyph_icon(ui, kui::Glyph.FileText, 16.0, p.faint))
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(
                            kui_ui::text_el(ui, cb.filename)
                                .text_size(14.0)
                                .text_color(p.ink)
                                .truncate()
                        )
                )
                .child(
                    kui_ui::text_el(ui, cb.language)
                        .text_size(12.0)
                        .text_color(p.faint)
                        .whitespace_nowrap()
                )
                .child(copy_el)
        )
        .child(src_box);

    if foldable {
        root = root.child(
            kui_ui::div(ui)
                .id_u64(fold_id)
                .role(kgpui::Role.Button)
                .aria_label(fold_lbl)
                .expanded(cb.open)
                .tab_index(0)
                .w_full()
                .h(34.0)
                .px_pad(10.0)
                .rounded(r)
                .flex_row()
                .items_center()
                .justify_center()
                .gap(6.0)
                .cursor_pointer()
                .hover_bg(p.hover)
                .active_bg(p.line)
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, fold_lbl)
                        .text_size(13.0)
                        .text_color(p.ink)
                        .whitespace_nowrap()
                )
                .child(kui::glyph_chevron_rotated(ui, 14.0, p.secondary, a * 3.14159265))
        );
    }

    root
}

var g_cb: CodeBlock = CodeBlock {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    if ui.begin_demo("demo:code-block") {
        g_cb = new(
            "demo-code-block",
            "button.rs",
            "Rust",
            "Button::new(\"review\")\n    .label(\"Review changes\").secondary()",
            0,
        );
    }
    render(g_cb, ui)
}
