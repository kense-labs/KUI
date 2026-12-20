// TextReveal — Reveal a sentence as a short sequence of rising words.
// Source-to-source pure-K port of KUI registry/src/components/text_reveal.rs
// and apps/story/src/extra_story/media.rs.

namespace kui_text_reveal;

import std;
import math;
import kgpui;
import engine.color;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;

struct WordSpan {
    line_idx: i64 = 0,
    start_byte: i64 = 0,
    end_byte: i64 = 0,
    has_trailing_space: bool = false,
}

struct TextReveal {
    id_str: const u8[:] = "text-reveal",
    text: const u8[:] = "",
    delay: f32 = 0.0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    heading_level: i32 = 0,
    in_view: bool = true,
    host_visible: bool = true,
    font_px: f32 = 24.0,
    line_px: f32 = 33.6,
    semibold: bool = false,
}

fn new(text: const u8[:], id: const u8[:] = "text-reveal") -> TextReveal {
    var clk = kui_ui::phase_clock_new();
    clk.restart(false);
    TextReveal {
        id_str: id,
        text: text,
        delay: 0.0,
        clock: clk,
        heading_level: 0,
        in_view: true,
        host_visible: true,
        font_px: 24.0,
        line_px: 33.6,
        semibold: false,
    }
}

fn with_delay(tr: TextReveal&, seconds: f32) {
    tr.delay = max(0.0, seconds);
}

fn with_heading_level(tr: TextReveal&, level: i32) {
    if level < 1 { tr.heading_level = 1; }
    else if level > 6 { tr.heading_level = 6; }
    else { tr.heading_level = level; }
}

fn set_visible(tr: TextReveal&, visible: bool) {
    tr.host_visible = visible;
}

fn set_text(tr: TextReveal&, text: const u8[:], reduced: bool = false) {
    let _ = reduced;
    tr.text = text;
    // Always start the clock so reduced motion performs its 0.16s opacity-only fade.
    tr.clock.restart(false);
}

fn replay(tr: TextReveal&, reduced: bool = false) {
    let _ = reduced;
    tr.clock.restart(false);
}

fn push_span(dst: WordSpan[>..]&, item: WordSpan) {
    let n = dst.len;
    dst.resize(n + 1, WordSpan {});
    dst[n] = item;
}

fn split_lines_words(text: const u8[:]) -> WordSpan[>..], i64 {
    var spans: WordSpan[>..] = [];
    var line_idx: i64 = 0;
    var i: i64 = 0;
    while true {
        var line_end = i;
        while line_end < text.len && text[line_end] != '\n' {
            line_end += 1;
        }
        var p = i;
        let first_in_line = spans.len;
        while p < line_end {
            while p < line_end && text[p] == ' ' { p += 1; }
            if p >= line_end { break; }
            let w_start = p;
            while p < line_end && text[p] != ' ' { p += 1; }
            let w_end = p;
            if spans.len > first_in_line {
                spans[spans.len - 1].has_trailing_space = true;
            }
            push_span(spans, WordSpan {
                line_idx: line_idx,
                start_byte: w_start,
                end_byte: w_end,
                has_trailing_space: false,
            });
        }
        line_idx += 1;
        if line_end < text.len && text[line_end] == '\n' {
            i = line_end + 1;
        } else {
            break;
        }
    }
    if line_idx == 0 { line_idx = 1; }
    return spans, line_idx;
}

fn make_aria_label(text: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    out.resize(text.len, 0);
    var i: i64 = 0;
    while i < text.len {
        let ch = text[i];
        out[i] = if ch == '\n' { ' ' } else { ch };
        i += 1;
    }
    out
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid) && (
        ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ")
    );
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn render(st: TextReveal&, ui: kui_ui::Ui&) -> kui_ui::El {
    let paint = kui::paint_get();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let root_id = kui_ui::eid_hash(st.id_str);

    // Track viewport intersection from previous layout bounds (mirrors on_children_prepainted).
    let prev_b = ui.bounds_of(root_id);
    if prev_b.size.width > 0.0 || prev_b.size.height > 0.0 {
        st.in_view = prev_b.origin.x < ui.viewport_w
            && prev_b.origin.y < ui.viewport_h
            && prev_b.origin.x + prev_b.size.width > 0.0
            && prev_b.origin.y + prev_b.size.height > 0.0;
    }

    // Ensure mount starts animating if caller constructed struct literal directly.
    if st.clock.start_secs < 0.0 {
        st.clock.restart(false);
    }

    let spans, line_count = split_lines_words(st.text);
    let count = spans.len;
    // Source: step = min(stagger.word 0.04, considered 0.48 / word count).
    let step = min(0.04, 0.48 / (max(1, count) as f32));
    let last: f32 = if count > 0 { (count - 1) } else { 0.0 };
    let last_line: f32 = if line_count > 0 { (line_count - 1) } else { 0.0 };
    let total: f32 = if reduced {
        0.16
    } else {
        st.delay + last * step + last_line * step + 0.76
    };

    var age: f32 = total;
    var animating = false;
    if st.host_visible && st.in_view {
        if reduced {
            let a = st.clock.age(false);
            age = a;
            if a < 0.16 {
                animating = true;
            }
        } else {
            let a = st.clock.age(false);
            if a < total {
                age = a;
                animating = true;
            } else {
                age = total;
                animating = false;
            }
        }
    } else {
        age = min(total, st.clock.age(false));
    }
    if animating {
        ui.request_animation_frame();
    }

    let font_px = st.font_px;
    let line_px = st.line_px;
    let rise_px = 0.62 * font_px;
    let weight = if st.semibold { kui_ui::FontWeight.SemiBold } else { kui_ui::FontWeight.Regular };
    let zero_w = kui_ui::measure_text_width("0", font_px, kui_ui::FontFamily.Sans, weight);
    let column = max(1.0, zero_w * 24.0);
    let space_w = kui_ui::measure_text_width(" ", font_px, kui_ui::FontFamily.Sans, weight);

    let aria_lbl = make_aria_label(st.text);
    var result = kui_ui::div(ui)
        .id_u64(root_id)
        .role(if st.heading_level > 0 { kgpui::Role.Heading } else { kgpui::Role.Paragraph })
        .aria_label(aria_lbl)
        .relative()
        .flex().flex_col()
        .w_full().max_w(column)
        .text_size(font_px)
        .text_color(paint.ink);

    let pad_x = 0.16 * font_px;
    let pad_top = 0.10 * font_px;
    let pad_bottom = 0.24 * font_px;

    var global_idx: i64 = 0;
    var li: i64 = 0;
    while li < line_count {
        var row = kui_ui::div(ui).flex().flex_row().flex_wrap().items_end();
        var si: i64 = 0;
        while si < spans.len {
            let sp = spans[si];
            if sp.line_idx == li {
                let start = st.delay + (global_idx) * step + (li) * step;
                global_idx += 1;

                var rise: f32 = 1.0;
                var fade: f32 = 1.0;
                if reduced {
                    rise = 1.0;
                    fade = kui_ui::standard_ease(kui_ui::clamp01(age / 0.16));
                } else {
                    let local = age - start;
                    rise = kui_ui::ease(kui_ui::clamp01(local / 0.76));
                    fade = kui_ui::standard_ease(kui_ui::clamp01(local / 0.44));
                }

                let word_slice = st.text[sp.start_byte..sp.end_byte];
                let txt = kui_ui::text_el(ui, word_slice)
                    .text_size(font_px)
                    .line_height(line_px)
                    .font_weight(weight)
                    .text_color(paint.ink)
                    .whitespace_nowrap();
                let word_box = kui_ui::div(ui)
                    .pt(pad_top).pb(pad_bottom).pl(pad_x).pr(pad_x)
                    .mt(-pad_top).mb(-pad_bottom).ml(-pad_x).mr(-pad_x)
                    .child(
                        kui_ui::div(ui)
                            .relative()
                            .top(rise_px * (1.0 - rise))
                            .opacity(fade)
                            .child(txt)
                    );
                row = row.child(word_box);
                if sp.has_trailing_space {
                    row = row.child(kui_ui::div(ui).w(space_w).h(1.0).flex_none());
                }
            }
            si += 1;
        }
        result = result.child(row);
        li += 1;
    }
    result
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let sid = kui_ui::eid_hash("demo:text-reveal");
    let replay_id = kui_ui::eid_hash("reveal-replay");

    let copy: const u8[:] = if zh {
        "微小的细节，\n让每一次交互\n都显得深思熟虑。"
    } else {
        "Small details make\nevery interaction\nfeel considered."
    };
    let caption: const u8[:] = if zh {
        "每个词从行间升起，落定之时渐趋清晰。"
    } else {
        "Each word rises out of its line and sharpens as it lands."
    };
    let replay_lbl: const u8[:] = if zh { "重新播放" } else { "Replay" };

    var st = new(copy, "text-reveal");
    st.font_px = 26.0;
    st.line_px = 33.0;
    st.semibold = true;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            st.clock = r.clock;
        }
    }
    if key_activates(ui, replay_id) {
        st.replay(false);
    }

    let reveal_el = st.render(ui);

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.clock = st.clock;
    }

    let replay_btn = kui::face(ui, "reveal-replay", replay_lbl, 32.0, radius, kui::Tone.Surface)
        .px_pad(12.0)
        .border_1()
        .border_color(p.line)
        .hover_bg(p.hover)
        .child(
            kui_ui::text_el(ui, replay_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );

    let card = kui_ui::div(ui)
        .w_full()
        .max_w(480.0)
        .p(28.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex().flex_col()
        .items_start()
        .gap(16.0)
        .child(reveal_el)
        .child(
            kui_ui::text_el(ui, caption)
                .text_size(14.0)
                .line_height(21.0)
                .text_color(p.secondary)
        )
        .child(replay_btn);

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .flex().flex_col()
        .items_center()
        .justify_center()
        .child(card)
}
