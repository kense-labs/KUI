// Alert — Persistent inline feedback with animated severity transition, ChangingText, and optional recovery action.
// Source-to-source pure-K port of KUI registry/src/components/alert.rs & family_story/insights.rs.

namespace kui_alert;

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

enum Severity {
    Info,
    Success,
    Warning,
    Error,
}

struct AlertAction {}

struct ChangingEntry {
    text: u8[..256] = [],
    opacity: f32 = 1.0,
    offset: f32 = 0.0,
}

struct ChangingText {
    current: u8[..256] = [],
    previous: ChangingEntry[..8] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    direction: f32 = 1.0,
}

fn ct_new(value: const u8[:]) -> ChangingText {
    var cur: u8[..256] = [];
    let n = min(value.len, 256);
    if n > 0 { cur.append(value[0..n]); }
    ChangingText {
        current: cur,
        previous: [],
        clock: kui_ui::phase_clock_new(),
        direction: 1.0,
    }
}

fn ct_set(ct: ChangingText&, target: const u8[:], direction: f32, rm: bool) {
    let n = min(target.len, 256);
    if ct.current == target[0..n] { return; }
    let age = ct.clock.age(rm);
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);
    var kept: ChangingEntry[..8] = [];
    var idx: i64 = 0;
    while idx < ct.previous.len {
        var entry = ct.previous[idx];
        entry.opacity = entry.opacity * (1.0 - exit);
        entry.offset = entry.offset - 0.3 * ct.direction * exit;
        if entry.opacity > 0.01 && kept.len < 7 {
            kept.push(entry);
        }
        idx += 1;
    }
    if !rm && enter > 0.01 && kept.len < 8 {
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

fn ct_render(
    ct: ChangingText&,
    ui: kui_ui::Ui&,
    em: f32,
    lh: f32,
    col: kgpui::Hsla,
    semibold: bool,
    rm: bool,
) -> kui_ui::El {
    let age, active = ct.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);

    var cur_el = kui_ui::text_el(ui, ct.current)
        .text_size(em)
        .line_height(lh)
        .text_color(col);
    if semibold { cur_el = cur_el.font_semibold(); }

    var body = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .relative()
                .top(em * 0.3 * ct.direction * (1.0 - enter))
                .opacity(enter)
                .child(cur_el)
        );
    if exit < 1.0 && ct.previous.len > 0 {
        var idx: i64 = 0;
        while idx < ct.previous.len {
            let prev = ct.previous[idx];
            var prev_el = kui_ui::text_el(ui, prev.text)
                .text_size(em)
                .line_height(lh)
                .text_color(col);
            if semibold { prev_el = prev_el.font_semibold(); }
            body = body.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(em * (prev.offset - 0.3 * ct.direction * exit))
                    .opacity(prev.opacity * (1.0 - exit))
                    .child(prev_el)
            );
            idx += 1;
        }
    }
    body
}

struct Alert {
    id_str: const u8[:],
    title: const u8[:],
    body: const u8[:],
    severity: Severity,
    action: const u8[:] = "",
    previous_tone: Severity = Severity.Info,
    title_ct: ChangingText = ChangingText {},
    body_ct: ChangingText = ChangingText {},
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    stateful: bool = false,
}

fn new(id: const u8[:], title: const u8[:], body: const u8[:], severity: Severity) -> Alert {
    Alert {
        id_str: id,
        title: title,
        body: body,
        severity: severity,
        action: "",
        previous_tone: severity,
        title_ct: ct_new(title),
        body_ct: ct_new(body),
        clock: kui_ui::phase_clock_new(),
        stateful: true,
    }
}

fn with_action(a: Alert, label: const u8[:]) -> Alert {
    Alert { action: label, ..a }
}

fn replace(a: Alert&, next: Alert, rm: bool = false) {
    a.title_ct.ct_set(next.title, 1.0, rm);
    a.body_ct.ct_set(next.body, 1.0, rm);
    a.title = next.title;
    a.body = next.body;
    a.previous_tone = a.severity;
    a.severity = next.severity;
    a.action = next.action;
    a.clock.restart(rm);
    a.stateful = true;
}

fn action_eid(a: const Alert&) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(a.id_str), "action")
}

fn severity_code(s: Severity) -> i64 {
    match s {
        Info => 0,
        Success => 1,
        Warning => 2,
        Error => 3,
    }
}

fn code_to_severity(c: i64) -> Severity {
    if c == 1 { return Severity.Success; }
    if c == 2 { return Severity.Warning; }
    if c == 3 { return Severity.Error; }
    Severity.Info
}

fn severity_color(s: Severity, p: kui::Paint) -> kgpui::Hsla {
    match s {
        Success => p.success,
        Error => p.danger,
        Warning => kui_ui::rgb(0xc49343),
        Info => p.secondary,
    }
}

fn severity_glyph(s: Severity) -> kui::Glyph {
    match s {
        Success => kui::Glyph.Check,
        _ => kui::Glyph.Alert,
    }
}

fn render_retained_ct(
    ui: kui_ui::Ui&,
    key: u64,
    text: const u8[:],
    em: f32,
    lh: f32,
    col: kgpui::Hsla,
    semibold: bool,
    rm: bool,
) -> kui_ui::El {
    let prev_key = kui_ui::eid_child(key, "prev");
    var old_buf: u8[..256] = [];
    var has_old = false;
    var age: f32 = 0.24;
    var active = false;

    let stored = ui.read_text_state(key, text);
    if stored != text {
        ui.write_text_state(prev_key, stored);
        ui.write_text_state(key, text);
        let st .= ui.state_of(key);
        st.initialized = true;
        st.bool_val = !rm;
        st.clock.restart(rm);
    }
    {
        let st .= ui.state_of(key);
        if !st.initialized {
            st.initialized = true;
            st.bool_val = false;
            st.clock.stop();
        }
        if st.bool_val {
            let t, run = st.clock.time(0.24, rm);
            age = t;
            active = run;
            if !run { st.bool_val = false; }
            has_old = true;
        }
    }
    if active { ui.request_animation_frame(); }
    if has_old {
        let ptxt = ui.read_text_state(prev_key, "");
        if ptxt.len > 0 { old_buf.append(ptxt); } else { has_old = false; }
    }

    let enter = if has_old { kui_ui::ease(age / 0.24) } else { 1.0 };
    let exit = if has_old { kui_ui::standard_ease(age / 0.16) } else { 1.0 };

    var cur_el = kui_ui::text_el(ui, text).text_size(em).line_height(lh).text_color(col);
    if semibold { cur_el = cur_el.font_semibold(); }

    var box = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .relative()
                .top(em * 0.3 * (1.0 - enter))
                .opacity(enter)
                .child(cur_el)
        );
    if has_old && exit < 1.0 {
        var prev_el = kui_ui::text_el(ui, old_buf).text_size(em).line_height(lh).text_color(col);
        if semibold { prev_el = prev_el.font_semibold(); }
        box = box.child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(em * (-0.3 * exit))
                .opacity(1.0 - exit)
                .child(prev_el)
        );
    }
    box
}

fn render(a: Alert&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let base = kui_ui::eid_hash(a.id_str);
    let card_id = kui_ui::eid_child(base, "alert");
    let act_id = kui_ui::eid_child(base, "action");
    let action_clicked = a.action.len > 0 && ui.was_clicked(act_id);

    let cur_code = severity_code(a.severity);
    var prev_code = severity_code(a.previous_tone);
    var enter_t: f32 = 1.0;
    var leave_t: f32 = 0.0;
    var anim = false;

    if a.stateful && a.clock.start_secs >= 0.0 {
        let age, running = a.clock.time(0.32, rm);
        if prev_code != cur_code {
            enter_t = kui_ui::ease(age / 0.26);
            leave_t = 1.0 - kui_ui::ease(age / 0.16);
        }
        anim = running;
        // Keep retained state synchronized for subsequent stateless renders if any.
        let st .= ui.state_of(base);
        st.initialized = true;
        st.int_val = cur_code | (prev_code << 4);
    } else {
        let st .= ui.state_of(base);
        if !st.initialized {
            st.initialized = true;
            st.int_val = cur_code | (cur_code << 4);
            st.clock.stop();
            prev_code = cur_code;
        } else {
            let stored_cur = st.int_val & 7;
            if stored_cur != cur_code {
                prev_code = stored_cur;
                st.int_val = cur_code | (prev_code << 4);
                st.clock.restart(rm);
            } else {
                prev_code = (st.int_val >> 4) & 7;
            }
        }
        if prev_code != cur_code {
            let age, running = st.clock.time(0.32, rm);
            enter_t = kui_ui::ease(age / 0.26);
            leave_t = 1.0 - kui_ui::ease(age / 0.16);
            anim = running;
        }
    }
    if anim { ui.request_animation_frame(); }

    let prev_sev = code_to_severity(prev_code);
    let cur_col = severity_color(a.severity, p);
    let prev_col = severity_color(prev_sev, p);

    let icon_sz_in: f32 = 18.0 * (0.6 + 0.4 * enter_t);
    var icon_box = kui_ui::div(ui)
        .relative().flex_none().size(18.0)
        .flex_row().items_center().justify_center()
        .child(kui::glyph_icon(ui, severity_glyph(a.severity), icon_sz_in, cur_col.opacity(enter_t)));

    if enter_t < 1.0 && leave_t > 0.0 {
        let icon_sz_out: f32 = 18.0 * (0.6 + 0.4 * leave_t);
        icon_box = icon_box.child(
            kui_ui::div(ui)
                .absolute().inset_0()
                .flex_row().items_center().justify_center()
                .child(kui::glyph_icon(ui, severity_glyph(prev_sev), icon_sz_out, prev_col.opacity(leave_t)))
        );
    }

    let use_own_ct = a.stateful && (a.title_ct.clock.start_secs >= 0.0 || a.body_ct.clock.start_secs >= 0.0);
    let title_el = if use_own_ct {
        a.title_ct.ct_render(ui, 15.0, 20.0, p.ink, true, rm)
    } else {
        render_retained_ct(ui, kui_ui::eid_child(base, "title"), a.title, 15.0, 20.0, p.ink, true, rm)
    };
    let body_el = if use_own_ct {
        a.body_ct.ct_render(ui, 12.0, 17.0, p.secondary, false, rm)
    } else {
        render_retained_ct(ui, kui_ui::eid_child(base, "body"), a.body, 12.0, 17.0, p.secondary, false, rm)
    };

    let card = kui_ui::div(ui)
        .id_u64(card_id)
        .role(kgpui::Role.Alert)
        .w_full().max_w(520.0)
        .p(16.0).rounded(r)
        .bg(p.panel).border_1().border_color(p.line)
        .flex_row().items_start().gap(12.0)
        .child(icon_box)
        .child(
            kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(4.0)
                .child(title_el)
                .child(body_el)
        );

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full().max_w(520.0)
        .flex_col().items_start().gap(12.0)
        .child(card);

    if a.action.len > 0 {
        var btn = kui_ui::div(ui)
            .id_u64(act_id)
            .role(kgpui::Role.Button)
            .aria_label(a.action)
            .tab_index(0)
            .h(34.0).px_pad(12.0).rounded(r)
            .bg(p.panel).hover_bg(p.hover)
            .border_1().border_color(p.line)
            .flex_row().items_center().justify_center()
            .cursor_pointer().focus_ring(p.focus)
            .child(kui_ui::text_el(ui, a.action).text_size(14.0).line_height(19.6).font_medium().text_color(p.ink).whitespace_nowrap());
        if ui.control_pressed(act_id) {
            btn = btn.opacity(0.74);
        }
        root = root.child(btn);
    }

    return root, action_clicked;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:alert");
    let act_id = kui_ui::eid_child(kui_ui::eid_hash("alert-demo"), "action");
    var online = false;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            online = r.bool_val;
        } else {
            r.initialized = true;
            r.bool_val = false;
        }
        if ui.was_clicked(act_id) {
            online = !online;
            r.bool_val = online;
            ui.request_animation_frame();
        }
    }

    let title_txt: const u8[:] = if online {
        kui::tr(ui, "All changes synced", "所有更改已同步")
    } else {
        kui::tr(ui, "Sync paused", "同步已暂停")
    };
    let body_txt: const u8[:] = if online {
        kui::tr(
            ui,
            "Your 3 changes were uploaded to the shared workspace just now.",
            "3 项更改刚刚已上传到共享工作区。",
        )
    } else {
        kui::tr(
            ui,
            "3 changes are saved on this device. Reconnect to upload them.",
            "有 3 项更改保存在此设备。重新连接后即可上传。",
        )
    };
    let action_txt: const u8[:] = if online {
        kui::tr(ui, "Pause sync", "暂停同步")
    } else {
        kui::tr(ui, "Reconnect", "重新连接")
    };
    let sev = if online { Severity.Success } else { Severity.Warning };

    var alert = new("alert-demo", title_txt, body_txt, sev).with_action(action_txt);
    let el, _ = alert.render(ui);
    el
}
