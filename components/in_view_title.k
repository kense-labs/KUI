// InViewTitle — Reveal a section heading once it becomes substantially visible.
// Source-to-source pure-K port of KUI registry/src/components/in_view_title.rs
// and apps/story/src/extra_story/media.rs.

namespace kui_in_view_title;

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

enum TitleEntrance {
    Rise,
    Fade,
    Words,
    Lines,
    Blur,
}

struct PartSpan {
    start_byte: i64 = 0,
    end_byte: i64 = 0,
}

struct InViewTitle {
    id_str: const u8[:] = "in-view-title",
    text: const u8[:] = "",
    once: bool = true,
    entered: bool = false,
    visible: bool = false,
    entrance: TitleEntrance = TitleEntrance.Blur,
    heading_level: i32 = 2,
    host_visible: bool = true,
    settled: bool = false,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    font_px: f32 = 20.0,
    line_px: f32 = 28.0,
    weight: kui_ui::FontWeight = kui_ui::FontWeight.Medium,
}

fn new(text: const u8[:], id: const u8[:] = "in-view-title") -> InViewTitle {
    InViewTitle {
        id_str: id,
        text: text,
        once: true,
        entered: false,
        visible: false,
        entrance: TitleEntrance.Blur,
        heading_level: 2,
        host_visible: true,
        settled: false,
        clock: kui_ui::phase_clock_new(),
        font_px: 20.0,
        line_px: 28.0,
        weight: kui_ui::FontWeight.Medium,
    }
}

fn with_once(st: InViewTitle, once: bool) -> InViewTitle {
    InViewTitle { once: once, ..st }
}

fn with_entrance(st: InViewTitle, entrance: TitleEntrance) -> InViewTitle {
    InViewTitle { entrance: entrance, ..st }
}

fn with_heading_level(st: InViewTitle, level: i32) -> InViewTitle {
    var clamped = level;
    if clamped < 1 { clamped = 1; }
    if clamped > 6 { clamped = 6; }
    InViewTitle { heading_level: clamped, ..st }
}

fn with_typography(
    st: InViewTitle,
    font_px: f32,
    line_px: f32,
    weight: kui_ui::FontWeight = kui_ui::FontWeight.Medium,
) -> InViewTitle {
    InViewTitle {
        font_px: max(1.0, font_px),
        line_px: max(1.0, line_px),
        weight: weight,
        ..st
    }
}

fn set_host_visible(st: InViewTitle&, vis: bool) {
    st.host_visible = vis;
}

fn replay(st: InViewTitle&, reduced: bool) {
    st.visible = true;
    st.entered = true;
    st.settled = false;
    st.clock.restart(reduced);
}

fn set_visible(st: InViewTitle&, vis: bool, reduced: bool) {
    if vis == st.visible { return; }
    st.visible = vis;
    if vis {
        st.entered = true;
        st.settled = false;
        st.clock.restart(reduced);
    } else if !st.once {
        st.settled = false;
        st.clock.restart(reduced);
    }
}

// Reveals after 45% of heading height enters viewport and recognizes titles already scrolled past.
fn visibility(top_y: f32, height: f32, viewport_h: f32) -> bool, bool {
    let h = max(1.0, height);
    let shown = max(0.0, min(top_y + h, viewport_h) - max(top_y, 0.0));
    return shown / h >= 0.45, top_y + h <= 0.0;
}

// Source reveal(): move uses ease-enter for `settle` seconds, opacity uses ease-standard for `settle * 0.56`.
// Hiding is one 0.18s standard fade with no stagger.
fn tracks(age: f32, delay: f32, settle: f32, hiding: bool) -> f32, f32 {
    if hiding {
        let gone = kui_ui::standard_ease(kui_ui::clamp01(age / 0.18));
        return 1.0 - gone, 1.0 - gone;
    }
    let local = age - delay;
    let rise = kui_ui::ease(kui_ui::clamp01(local / settle));
    let fade = kui_ui::standard_ease(kui_ui::clamp01(local / (settle * 0.56)));
    return rise, fade;
}

fn split_parts(text: const u8[:], entrance: TitleEntrance) -> PartSpan[>..] {
    var out: PartSpan[>..] = [];
    if entrance == TitleEntrance.Words || entrance == TitleEntrance.Blur {
        var i: i64 = 0;
        while i < text.len {
            while i < text.len && text[i] == ' ' { i += 1; }
            if i >= text.len { break; }
            let s = i;
            while i < text.len && text[i] != ' ' { i += 1; }
            out.push(PartSpan { start_byte: s, end_byte: i });
        }
    } else if entrance == TitleEntrance.Lines {
        var i: i64 = 0;
        while i < text.len {
            let s = i;
            while i < text.len && text[i] != '\n' { i += 1; }
            if i > s { out.push(PartSpan { start_byte: s, end_byte: i }); }
            if i < text.len && text[i] == '\n' { i += 1; }
        }
    } else {
        if text.len > 0 { out.push(PartSpan { start_byte: 0, end_byte: text.len }); }
    }
    out
}

fn entrance_from_idx(idx: i64) -> TitleEntrance {
    match idx {
        1 => TitleEntrance.Words,
        2 => TitleEntrance.Lines,
        3 => TitleEntrance.Rise,
        4 => TitleEntrance.Fade,
        _ => TitleEntrance.Blur,
    }
}

fn sanitize_aria_label(text: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var i: i64 = 0;
    while i < text.len {
        let ch = text[i];
        out.push(if ch == '\n' { ' ' } else { ch });
        i += 1;
    }
    out
}

fn render(st: InViewTitle&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let eid = kui_ui::eid_hash(st.id_str);

    // Check measured viewport visibility from previous layout pass (matches on_children_prepainted).
    let b = ui.bounds_of(eid);
    if b.size.height > 0.5 {
        let on_screen, past = visibility(b.origin.y, b.size.height, ui.viewport_h);
        if past && !st.entered {
            st.entered = true;
            st.visible = true;
            st.settled = true;
        } else if !st.once || !st.entered {
            set_visible(st, on_screen, reduced);
        }
    } else if !st.entered && !st.visible && st.host_visible {
        // Schedule follow-up frame once bounds are measured to trigger automatic entrance.
        ui.request_animation_frame();
    }

    let hiding = st.entered && !st.visible && !st.once;
    let parts = split_parts(st.text, st.entrance);
    let count = max(1, parts.len);

    var settle: f32 = 0.80;
    var step: f32 = 0.0;
    match st.entrance {
        Lines => { settle = 0.86; step = 0.08; },
        Words => { settle = 0.80; step = min(0.06, 0.40 / (count as f32)); },
        Blur => { settle = 0.80; step = min(0.06, 0.40 / (count as f32)); },
        Rise => { settle = 0.80; step = 0.0; },
        Fade => { settle = 0.80; step = 0.0; },
    }
    let end: f32 = if hiding {
        0.18
    } else {
        (count - 1) * step + settle
    };

    var age: f32 = end;
    var active = false;
    if reduced || st.settled {
        age = end;
    } else if st.host_visible && (st.visible || hiding) {
        let tv, act = st.clock.time(end, reduced);
        age = tv;
        active = act;
    } else {
        age = 0.0;
    }
    if active {
        ui.request_animation_frame();
    }

    let font_px = st.font_px;
    let line_px = st.line_px;
    let travel: f32 = match st.entrance {
        Blur => 0.2 * font_px,
        Lines => 1.12 * line_px,
        Fade => 0.0,
        Rise => 0.9 * font_px,
        Words => 0.9 * font_px,
    };
    let clip = st.entrance == TitleEntrance.Words || st.entrance == TitleEntrance.Lines || st.entrance == TitleEntrance.Rise;
    let space_w = kui_ui::measure_text_width(" ", font_px, kui_ui::FontFamily.Sans, st.weight);

    var row = kui_ui::div(ui).relative();
    if st.entrance == TitleEntrance.Lines {
        row = row.flex_col().items_start();
    } else {
        row = row.flex_row().flex_wrap();
    }

    let pad_top: f32 = if st.entrance == TitleEntrance.Lines { 0.06 } else { 0.08 };
    let pad_x: f32 = if st.entrance == TitleEntrance.Lines { 0.12 } else { 0.14 };
    let pad_bottom: f32 = if st.entrance == TitleEntrance.Lines { 0.18 } else { 0.20 };

    var idx: i64 = 0;
    while idx < parts.len {
        var rise: f32 = 1.0;
        var fade: f32 = 1.0;
        if !reduced && !st.settled {
            let r_val, f_val = tracks(age, idx * step, settle, hiding);
            rise = r_val;
            fade = f_val;
        }

        let slice = st.text[parts[idx].start_byte..parts[idx].end_byte];
        let txt = kui_ui::text_el(ui, slice)
            .text_size(font_px)
            .line_height(line_px)
            .font_weight(st.weight)
            .text_color(p.ink)
            .whitespace_nowrap();
        let word = kui_ui::div(ui)
            .relative()
            .top(travel * (1.0 - rise))
            .opacity(fade)
            .child(txt);

        if clip {
            row = row.child(
                kui_ui::div(ui)
                    .overflow_hidden()
                    .pt(pad_top * font_px)
                    .px_pad(pad_x * font_px)
                    .pb(pad_bottom * font_px)
                    .mt(-pad_top * font_px)
                    .ml(-pad_x * font_px)
                    .mr(-pad_x * font_px)
                    .mb(-pad_bottom * font_px)
                    .child(word)
            );
        } else {
            row = row.child(word);
        }
        if st.entrance != TitleEntrance.Lines && idx + 1 < parts.len {
            row = row.child(kui_ui::div(ui).w(space_w).h(1.0).flex_none());
        }
        idx += 1;
    }

    let label_clean = sanitize_aria_label(st.text);
    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Heading)
        .aria_label(label_clean)
        .w_full()
        .child(row)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let sid = kui_ui::eid_hash("demo:in-view-title");
    let mode_base = kui_ui::eid_hash("title-mode");
    let replay_id = kui_ui::eid_hash("title-replay");

    var mode_idx: i64 = 0; // 0=Blur, 1=Words, 2=Lines, 3=Rise
    var clock = kui_ui::phase_clock_new();
    var settled = false;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            mode_idx = r.int_val & 3;
            clock = r.clock;
            settled = r.bool_val;
        } else {
            // Replay entrance on initial story mount matching media.rs:133.
            clock.restart(reduced);
            settled = false;
        }
    }

    var mi: i64 = 0;
    while mi < 4 {
        if ui.was_clicked(kui_ui::eid_index(mode_base, mi)) {
            mode_idx = mi;
            settled = false;
            clock.restart(reduced);
        }
        mi += 1;
    }
    if ui.was_clicked(replay_id) {
        settled = false;
        clock.restart(reduced);
    }

    let entrance = entrance_from_idx(mode_idx);
    let copy = if entrance == TitleEntrance.Lines {
        kui::tr(ui, "Make progress\nvisible across teams", "让每一处进展\n在团队间清晰可见")
    } else {
        kui::tr(ui, "Make progress visible", "让每一处进展清晰可见")
    };
    let caption = kui::tr(
        ui,
        "Section headings enter once substantially in view, with word, line, or soft-rise choreography.",
        "章节标题在进入视口后自然浮现，支持逐词、逐行与柔和升起节奏。",
    );
    let replay_lbl = kui::tr(ui, "Replay", "重新播放");

    var title = new(copy, "in-view-title")
        .with_entrance(entrance)
        .with_typography(26.0, 33.0, kui_ui::FontWeight.SemiBold);
    title.entered = true;
    title.visible = true;
    title.clock = clock;
    title.settled = settled;

    let heading_el = title.render(ui);

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = mode_idx;
        r.clock = title.clock;
        r.bool_val = title.settled;
    }

    let mode_names: const u8[:][4] = [
        kui::tr(ui, "Blur", "柔焦"),
        kui::tr(ui, "Words", "逐词"),
        kui::tr(ui, "Lines", "逐行"),
        kui::tr(ui, "Rise", "升起"),
    ];

    var seg = kui_ui::div(ui)
        .p(3.0)
        .rounded(radius)
        .bg(p.tray)
        .flex_row()
        .items_center()
        .gap(2.0);

    var bi: i64 = 0;
    while bi < 4 {
        let sel = bi == mode_idx;
        let mid = kui_ui::eid_index(mode_base, bi);
        var btn = kui_ui::div(ui)
            .id_u64(mid)
            .role(kgpui::Role.Button)
            .aria_label(mode_names[bi])
            .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .selected(sel)
            .h(28.0)
            .px_pad(10.0)
            .flex_none()
            .flex_row()
            .items_center()
            .justify_center()
            .rounded(radius)
            .cursor_pointer()
            .focus_ring(p.focus);
        if sel {
            btn = btn.bg(p.panel);
        } else {
            btn = btn.bg(kgpui::transparent_black());
        }
        btn = btn.child(
            kui_ui::text_el(ui, mode_names[bi])
                .text_size(12.0)
                .font_weight(if sel { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                .text_color(if sel { p.ink } else { p.secondary })
                .whitespace_nowrap()
        );
        seg = seg.child(btn);
        bi += 1;
    }

    let replay_btn = kui::face(ui, "title-replay", replay_lbl, 32.0, radius, kui::Tone.Surface)
        .px_pad(12.0)
        .border_1()
        .border_color(p.line)
        .child(
            kui_ui::text_el(ui, replay_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );

    let controls = kui_ui::div(ui)
        .pt(4.0)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(seg)
        .child(replay_btn);

    let card = kui_ui::div(ui)
        .w_full()
        .max_w(500.0)
        .p(28.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .items_start()
        .gap(14.0)
        .child(heading_el)
        .child(
            kui_ui::text_el(ui, caption)
                .text_size(14.0)
                .line_height(21.0)
                .text_color(p.secondary)
        )
        .child(controls);

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(card)
}
