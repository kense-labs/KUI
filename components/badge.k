// Badge — Small semantic labels, optional status mark, and animated content changes.
// Source-to-source pure-K port of KUI registry/src/components/badge.rs & family_story/insights.rs.

namespace kui_badge;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum BadgeTone {
    Neutral,
    Info,
    Success,
    Warning,
    Danger,
}

struct ChangingEntry {
    text: u8[..128] = [],
    opacity: f32 = 1.0,
    offset: f32 = 0.0,
}

struct ChangingText {
    current: u8[..128] = [],
    previous: ChangingEntry[..6] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    direction: f32 = 1.0,
}

fn ct_new(value: const u8[:]) -> ChangingText {
    var cur: u8[..128] = [];
    let n = min(value.len, 128);
    if n > 0 { cur.append(value[0..n]); }
    ChangingText {
        current: cur,
        previous: [],
        clock: kui_ui::phase_clock_new(),
        direction: 1.0,
    }
}

fn ct_set(ct: ChangingText&, target: const u8[:], direction: f32, rm: bool) {
    let n = min(target.len, 128);
    if ct.current == target[0..n] { return; }
    let age = ct.clock.age(rm);
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);
    var kept: ChangingEntry[..6] = [];
    var idx: i64 = 0;
    while idx < ct.previous.len {
        var entry = ct.previous[idx];
        entry.opacity = entry.opacity * (1.0 - exit);
        entry.offset = entry.offset - 0.3 * ct.direction * exit;
        if entry.opacity > 0.01 && kept.len < 5 {
            kept.push(entry);
        }
        idx += 1;
    }
    if !rm && enter > 0.01 && kept.len < 6 {
        var old_entry = ChangingEntry {
            text: [],
            opacity: enter,
            offset: 0.3 * ct.direction * (1.0 - enter),
        };
        old_entry.text.append(ct.current);
        kept.push(old_entry);
    }
    ct.previous = kept;
    ct.current.resize(0);
    if n > 0 { ct.current.append(target[0..n]); }
    ct.direction = if direction < 0.0 { -1.0 } else { 1.0 };
    ct.clock.restart(rm);
}

fn ct_render(ct: ChangingText&, ui: kui_ui::Ui&, em: f32, col: kgpui::Hsla, rm: bool) -> kui_ui::El {
    let age, active = ct.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);

    var body = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .relative()
                .top(em * 0.3 * ct.direction * (1.0 - enter))
                .opacity(enter)
                .child(
                    kui_ui::text_el(ui, ct.current)
                        .text_size(em).font_medium().text_color(col).whitespace_nowrap()
                )
        );
    if exit < 1.0 && ct.previous.len > 0 {
        var idx: i64 = 0;
        while idx < ct.previous.len {
            let prev = ct.previous[idx];
            body = body.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(em * (prev.offset - 0.3 * ct.direction * exit))
                    .opacity(prev.opacity * (1.0 - exit))
                    .child(
                        kui_ui::text_el(ui, prev.text)
                            .text_size(em).font_medium().text_color(col).whitespace_nowrap()
                    )
            );
            idx += 1;
        }
    }
    body
}

struct Badge {
    label_str: const u8[:],
    tone: BadgeTone = BadgeTone.Neutral,
    prior_tone: BadgeTone = BadgeTone.Neutral,
    glyph: kui::Glyph = kui::Glyph.Check,
    has_icon: bool = false,
    id_str: const u8[:] = "",
    label_ct: ChangingText = ChangingText {},
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn new(label: const u8[:], tone: BadgeTone = BadgeTone.Neutral) -> Badge {
    Badge {
        label_str: label,
        tone: tone,
        prior_tone: tone,
        glyph: kui::Glyph.Check,
        has_icon: false,
        id_str: "",
        label_ct: ct_new(label),
        clock: kui_ui::phase_clock_new(),
    }
}

fn with_icon(b: Badge, g: kui::Glyph) -> Badge {
    Badge { glyph: g, has_icon: true, ..b }
}

fn with_id(b: Badge, id_str: const u8[:]) -> Badge {
    Badge { id_str: id_str, ..b }
}

fn set(b: Badge&, label: const u8[:], tone: BadgeTone, rm: bool = false) {
    b.label_ct.ct_set(label, 1.0, rm);
    b.label_str = label;
    b.prior_tone = b.tone;
    b.tone = tone;
    b.clock.restart(rm);
}

fn tone_color(p: kui::Paint, tone: BadgeTone) -> kgpui::Hsla {
    match tone {
        Neutral => p.secondary,
        Info => kui_ui::rgb(0x658fc9),
        Success => p.success,
        Warning => kui_ui::rgb(0xbe9145),
        Danger => p.danger,
    }
}

fn render(b: Badge, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let c = tone_color(p, b.tone);

    var el = kui_ui::div(ui)
        .role(kgpui::Role.Status)
        .flex_none()
        .h(24.0).px_pad(8.0)
        .rounded(r)
        .bg(p.panel.blend(c.opacity(0.12)))
        .flex_row().items_center().justify_center().gap(4.0);
    if b.id_str.len > 0 {
        el = el.id(b.id_str);
    }
    if b.has_icon {
        el = el.child(kui::glyph_icon(ui, b.glyph, 14.0, c));
    }
    el.child(
        kui_ui::text_el(ui, b.label_str)
            .text_size(12.0).font_medium().text_color(c).whitespace_nowrap()
    )
}

fn render_stateful(b: Badge&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let age, active = b.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let f = kui_ui::ease(kui_ui::clamp01(age / 0.24));
    let c = tone_color(p, b.prior_tone).blend(tone_color(p, b.tone).opacity(f));

    var el = kui_ui::div(ui)
        .id(if b.id_str.len > 0 { b.id_str } else { "badge-status" })
        .role(kgpui::Role.Status)
        .flex_none()
        .h(24.0).px_pad(8.0)
        .rounded(r)
        .bg(p.panel.blend(c.opacity(0.12)))
        .flex_row().items_center().justify_center().gap(4.0);
    if b.has_icon {
        el = el.child(kui::glyph_icon(ui, b.glyph, 14.0, c));
    }
    el.child(b.label_ct.ct_render(ui, 12.0, c, rm))
}

fn render_animated(
    ui: kui_ui::Ui&,
    id_str: const u8[:],
    label: const u8[:],
    tone: BadgeTone,
    prior_tone: BadgeTone,
    glyph: kui::Glyph,
    has_icon: bool,
    t_blend: f32,
    prev_label: const u8[:] = "",
    age: f32 = 0.24,
) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let c0 = tone_color(p, prior_tone);
    let c1 = tone_color(p, tone);
    let c = c0.blend(c1.opacity(kui_ui::clamp01(t_blend)));

    var el = kui_ui::div(ui)
        .id(id_str)
        .role(kgpui::Role.Status)
        .flex_none()
        .h(24.0).px_pad(8.0)
        .rounded(r)
        .bg(p.panel.blend(c.opacity(0.12)))
        .flex_row().items_center().justify_center().gap(4.0);
    if has_icon {
        el = el.child(kui::glyph_icon(ui, glyph, 14.0, c));
    }

    if prev_label.len > 0 && prev_label != label && age < 0.24 {
        let enter = kui_ui::ease(kui_ui::clamp01(age / 0.24));
        let exit = kui_ui::standard_ease(kui_ui::clamp01(age / 0.16));
        var txt_box = kui_ui::div(ui)
            .relative()
            .child(
                kui_ui::div(ui)
                    .relative()
                    .top(12.0 * 0.3 * (1.0 - enter))
                    .opacity(enter)
                    .child(kui_ui::text_el(ui, label).text_size(12.0).font_medium().text_color(c).whitespace_nowrap())
            );
        if exit < 1.0 {
            txt_box = txt_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(-12.0 * 0.3 * exit)
                    .opacity(1.0 - exit)
                    .child(kui_ui::text_el(ui, prev_label).text_size(12.0).font_medium().text_color(c).whitespace_nowrap())
            );
        }
        return el.child(txt_box);
    }

    el.child(
        kui_ui::text_el(ui, label)
            .text_size(12.0).font_medium().text_color(c).whitespace_nowrap()
    )
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let sid = kui_ui::eid_hash("demo:badge");
    let btn_id = kui_ui::eid_child(sid, "toggle-review");

    var approved = false;
    var age: f32 = 0.24;
    var blend_t: f32 = 1.0;
    {
        let st .= ui.state_of(sid);
        if ui.was_clicked(btn_id) {
            st.bool_val = !st.bool_val;
            st.clock.restart(rm);
            ui.request_animation_frame();
        }
        approved = st.bool_val;
        let t, anim = st.clock.time(0.24, rm);
        age = t;
        blend_t = kui_ui::ease(kui_ui::clamp01(t / 0.24));
        if anim { ui.request_animation_frame(); }
    }

    let row0 = kui_ui::div(ui).flex_row().flex_wrap().items_center().justify_center().gap(8.0)
        .child(new(kui::tr(ui, "Design system", "设计系统"), BadgeTone.Neutral).render(ui))
        .child(new(kui::tr(ui, "Beta", "测试版"), BadgeTone.Info).render(ui))
        .child(new(kui::tr(ui, "Paid", "已付款"), BadgeTone.Success).render(ui))
        .child(new(kui::tr(ui, "Trial ends soon", "试用将结束"), BadgeTone.Warning).render(ui))
        .child(new(kui::tr(ui, "Overdue", "已逾期"), BadgeTone.Danger).render(ui));

    let cur_review_lbl = if approved { kui::tr(ui, "Approved", "已通过") } else { kui::tr(ui, "In review", "审阅中") };
    let prev_review_lbl = if approved { kui::tr(ui, "In review", "审阅中") } else { kui::tr(ui, "Approved", "已通过") };
    // Rust insights.rs calls v.set("Approved", Success) which keeps Glyph::Clock.
    let review_badge = render_animated(
        ui,
        "badge-review-live",
        cur_review_lbl,
        if approved { BadgeTone.Success } else { BadgeTone.Info },
        if approved { BadgeTone.Info } else { BadgeTone.Success },
        kui::Glyph.Clock,
        true,
        blend_t,
        prev_review_lbl,
        age,
    );

    let row1 = kui_ui::div(ui).flex_row().flex_wrap().items_center().justify_center().gap(8.0)
        .child(new(kui::tr(ui, "Draft", "草稿"), BadgeTone.Neutral).with_icon(kui::Glyph.Edit).render(ui))
        .child(review_badge)
        .child(new(kui::tr(ui, "Ready", "就绪"), BadgeTone.Success).with_icon(kui::Glyph.Check).render(ui))
        .child(new(kui::tr(ui, "Needs attention", "需关注"), BadgeTone.Warning).with_icon(kui::Glyph.Alert).render(ui))
        .child(new(kui::tr(ui, "Failed", "失败"), BadgeTone.Danger).with_icon(kui::Glyph.Close).render(ui));

    let row2 = kui_ui::div(ui).flex_row().flex_wrap().items_center().justify_center().gap(8.0)
        .child(new(kui::tr(ui, "Archived", "已归档"), BadgeTone.Neutral).render(ui))
        .child(new(kui::tr(ui, "Syncing", "同步中"), BadgeTone.Info).render(ui))
        .child(new(kui::tr(ui, "Live", "在线"), BadgeTone.Success).render(ui))
        .child(new(kui::tr(ui, "Delayed", "延迟"), BadgeTone.Warning).render(ui))
        .child(new(kui::tr(ui, "Down", "离线"), BadgeTone.Danger).render(ui));

    let row3 = kui_ui::div(ui).flex_row().flex_wrap().items_center().justify_center().gap(8.0)
        .child(new("GET", BadgeTone.Info).render(ui))
        .child(new("POST", BadgeTone.Success).render(ui))
        .child(new("PUT", BadgeTone.Warning).render(ui))
        .child(new("PATCH", BadgeTone.Neutral).render(ui))
        .child(new("DELETE", BadgeTone.Danger).render(ui));

    let btn_lbl = if approved {
        kui::tr(ui, "Reopen review", "重新审阅")
    } else {
        kui::tr(ui, "Approve review", "通过审阅")
    };
    var toggle_btn = kui_ui::div(ui)
        .id_u64(btn_id).role(kgpui::Role.Button).aria_label(btn_lbl).tab_index(0)
        .flex_none().h(34.0).px_pad(12.0).rounded(r)
        .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line)
        .flex_row().items_center().justify_center().cursor_pointer().focus_ring(p.focus)
        .child(kui_ui::text_el(ui, btn_lbl).text_size(14.0).line_height(19.6).font_medium().text_color(p.ink).whitespace_nowrap());
    if ui.control_pressed(btn_id) {
        toggle_btn = toggle_btn.opacity(0.74);
    }

    kui_ui::div(ui)
        .w_full().max_w(540.0)
        .flex_col().items_center().gap(12.0)
        .child(row0)
        .child(row1)
        .child(row2)
        .child(row3)
        .child(toggle_btn)
}
