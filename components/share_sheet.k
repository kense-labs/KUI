// ShareSheet — A share button that morphs into an access & recipient picker with clipboard copy.
// Source-to-source pure-K port of upstream KUI:
//   - registry/src/components/share_sheet.rs
//   - apps/story/src/extra_story/share_sheet.rs

namespace kui_share_sheet;

import std;
import math;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.clipboard;

let PANEL_WIDTH: f32 = 384.0;
let SENT_WIDTH: f32 = 304.0;
let TRIGGER_HEIGHT: f32 = 36.0;
let FACE_SECONDS: f32 = 0.18;
let FLIGHT_SECONDS: f32 = 0.32;
let SEND_DELAY_SECS: f64 = 0.78;
let CHANNEL_DELAY_SECS: f64 = 0.68;

struct SharePerson {
    id: const u8[:],
    name: const u8[:],
    has_accent: bool = false,
    accent_from: u32 = 0,
    accent_to: u32 = 0,
}

fn share_person_new(id: const u8[:], name: const u8[:]) -> SharePerson {
    SharePerson { id: id, name: name, has_accent: false, accent_from: 0, accent_to: 0 }
}

fn share_person_accent(id: const u8[:], name: const u8[:], from_hex: u32, to_hex: u32) -> SharePerson {
    SharePerson { id: id, name: name, has_accent: true, accent_from: from_hex, accent_to: to_hex }
}

enum ShareSheetIconKind {
    None,
    Glyph,
}

struct ShareSheetIcon {
    kind: ShareSheetIconKind = ShareSheetIconKind.None,
    glyph: kui::Glyph = kui::Glyph.Link,
}

struct ShareSheetAccess {
    value: const u8[:],
    label: const u8[:],
    description: const u8[:],
    icon: ShareSheetIcon = ShareSheetIcon {},
}

fn share_access(value: const u8[:], label: const u8[:], description: const u8[:], g: kui::Glyph) -> ShareSheetAccess {
    ShareSheetAccess {
        value: value,
        label: label,
        description: description,
        icon: ShareSheetIcon { kind: ShareSheetIconKind.Glyph, glyph: g },
    }
}

struct ShareChannel {
    id: const u8[:],
    label: const u8[:],
    icon: ShareSheetIcon = ShareSheetIcon {},
    done_label: const u8[:] = "",
}

fn share_channel(id: const u8[:], label: const u8[:], g: kui::Glyph, done_label: const u8[:]) -> ShareChannel {
    ShareChannel {
        id: id,
        label: label,
        icon: ShareSheetIcon { kind: ShareSheetIconKind.Glyph, glyph: g },
        done_label: done_label,
    }
}

enum ShareSheetAlign {
    Start,
    End,
    Center,
}

struct ShareSubmission {
    people_count: i64 = 0,
    first_idx: i64 = 0,
    access_index: i64 = 0,
}

enum Surface {
    Trigger,
    Panel,
    Sent,
}

enum Feedback {
    Idle,
    Pending,
    Done,
    Failed,
}

struct Flight {
    active: bool = false,
    person: i64 = 0,
    from_x: f32 = 0.0,
    from_y: f32 = 0.0,
    from_w: f32 = 0.0,
    from_h: f32 = 0.0,
    to_chip: bool = true,
    started: f64 = 0.0,
}

struct ShareSheet {
    id: const u8[:] = "share-sheet",
    title: const u8[:] = "",
    link: const u8[:] = "",
    label: const u8[:] = "",
    align: ShareSheetAlign = ShareSheetAlign.End,
    sheet_on_phones: bool = true,
    width: f32 = 384.0,

    // Interactive state
    surface: i64 = 0, // 0 = Trigger, 1 = Panel, 2 = Sent
    leaving: i64 = 0,
    access_index: i64 = 0,
    access_open: bool = false,
    access_active: i64 = 0,

    // Ordered recipient selection (up to 8)
    selected_order: i64[8] = [0, 0, 0, 0, 0, 0, 0, 0],
    selected_len: i64 = 0,

    // Copy & channel feedback (0=Idle, 1=Pending, 2=Done, 3=Failed)
    copy_feedback: i64 = 0,
    channel_feedback: i64[4] = [0, 0, 0, 0],
    channel_started: f64[4] = [0.0, 0.0, 0.0, 0.0],

    // Send delivery & error state
    sending: bool = false,
    manual_send: bool = false,
    send_requests: i64 = 0,
    send_started: f64 = 0.0,
    has_send_error: bool = false,
    send_error_text: u8[..96] = [],
    fail_mode: bool = false,
    sent_active: bool = false,
    sent_first_idx: i64 = 0,
    sent_count: i64 = 0,
    sent_access_idx: i64 = 0,
    last_copied_access: u8[..32] = [],
    copy_count: i64 = 0,
    status_text: u8[..128] = [],

    // Clocks & motion
    face_started: f64 = -10.0,
    shake_started: f64 = -10.0,
    count_started: f64 = -10.0,
    pending_started: f64 = 0.0,
    previous_count: i64 = 0,
    geom_w: f32 = 0.0,
    geom_h: f32 = 0.0,
    geom_corner: f32 = 18.0,
    geom_init: bool = false,
    phone_open: kui_ui::Slide = kui_ui::Slide {},
    phone_open_init: bool = false,
    dragging_sheet: bool = false,
    drag_start_y: f32 = 0.0,
    drag_y: f32 = 0.0,
    drag_snap: kui_ui::Slide = kui_ui::Slide {},
    initialized: bool = false,
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn set_s32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn set_s96(dst: u8[..96]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 96); while i < n { dst.push(s[i]); i += 1; } }
fn set_s128(dst: u8[..128]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 128); while i < n { dst.push(s[i]); i += 1; } }

fn complete_send(st: ShareSheet&, ok: bool, err_msg: const u8[:], now: f64, ui: kui_ui::Ui&) {
    if !st.sending { return; }
    st.sending = false;
    let base = kui_ui::eid_hash(st.id);
    if !ok {
        st.has_send_error = true;
        set_s96(st.send_error_text, err_msg);
        return;
    }
    st.has_send_error = false;
    st.send_error_text.resize(0);
    st.sent_active = true;
    st.sent_count = st.selected_len;
    st.sent_first_idx = if st.selected_len > 0 { st.selected_order[0] } else { 0 };
    st.sent_access_idx = st.access_index;
    if st.surface == 1 {
        change_surface(st, 2, now);
        ui.set_focus(kui_ui::eid_child(base, "share-done"), true);
    }
}

fn given_name_into(name: const u8[:], out: u8[>..]&) {
    var end: i64 = name.len;
    for i in 0..name.len {
        if name[i] == 32 || name[i] == 9 {
            end = i;
            break;
        }
    }
    if end > 0 {
        out.append(name[0..end]);
    }
}

fn initials_into(name: const u8[:], out: u8[>..]&) {
    var take_next = true;
    var count: i64 = 0;
    var i: i64 = 0;
    while i < name.len && count < 2 {
        let cp, nxt = kui_ui::utf8_next(name, i);
        if cp == 32 || cp == 9 || cp == 45 || cp == 0x00B7 {
            take_next = true;
        } else if take_next {
            var k = i;
            while k < nxt { out.push(name[k]); k += 1; }
            count += 1;
            take_next = false;
            if cp >= 0x4E00 && cp <= 0x9FFF { break; }
        }
        i = nxt;
    }
}

fn strip_scheme(link: const u8[:]) -> const u8[:] {
    if link.len >= 8 && link[0] == 104 && link[1] == 116 && link[2] == 116 && link[3] == 112
        && link[4] == 115 && link[5] == 58 && link[6] == 47 && link[7] == 47 {
        return link[8..link.len];
    }
    if link.len >= 7 && link[0] == 104 && link[1] == 116 && link[2] == 116 && link[3] == 112
        && link[4] == 58 && link[5] == 47 && link[6] == 47 {
        return link[7..link.len];
    }
    link
}

fn is_selected(st: const ShareSheet&, idx: i64) -> bool {
    for k in 0..st.selected_len {
        if st.selected_order[k] == idx { return true; }
    }
    false
}

fn toggle_person_state(st: ShareSheet&, idx: i64, now: f64) {
    if st.surface != 1 || st.sending { return; }
    st.previous_count = st.selected_len;
    st.count_started = now;
    st.has_send_error = false;
    var found: i64 = -1;
    for k in 0..st.selected_len {
        if st.selected_order[k] == idx {
            found = k;
            break;
        }
    }
    if found >= 0 {
        for k in found..(st.selected_len - 1) {
            st.selected_order[k] = st.selected_order[k + 1];
        }
        st.selected_len -= 1;
    } else if st.selected_len < 8 {
        st.selected_order[st.selected_len] = idx;
        st.selected_len += 1;
    }
}

fn change_surface(st: ShareSheet&, next: i64, now: f64) {
    if st.surface == next { return; }
    st.leaving = st.surface;
    st.surface = next;
    st.face_started = now;
    st.drag_y = 0.0;
    st.access_open = false;
}

fn status_label_into(state: i64, idle: const u8[:], done: const u8[:], ui: const kui_ui::Ui&, out: u8[>..]&) {
    if state == 1 {
        out.append(kui::tr(ui, "Working…", "处理中…"));
    } else if state == 2 {
        out.append(done);
    } else if state == 3 {
        out.append(kui::tr(ui, "Failed", "失败"));
    } else {
        out.append(idle);
    }
}

fn sent_title_into(first_name: const u8[:], total_people: i64, ui: const kui_ui::Ui&, out: u8[>..]&) {
    let remaining = max(0, total_people - 1);
    if is_zh(ui) {
        out.append("已发送给 ");
        out.append(first_name);
        if remaining > 0 {
            out.append(" 等 ");
            out.append(str(total_people));
            out.append(" 人");
        }
    } else {
        out.append("Sent to ");
        out.append(first_name);
        if remaining > 0 {
            out.append(" + ");
            out.append(str(remaining));
        }
    }
}

// Exact upstream 16x16 share icon (share_sheet.rs lines 845-869).
fn share_icon(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(4.0, 6.0));
    pb.line_to(kui_ui::point(2.5, 6.0));
    pb.line_to(kui_ui::point(2.5, 14.0));
    pb.line_to(kui_ui::point(13.5, 14.0));
    pb.line_to(kui_ui::point(13.5, 6.0));
    pb.line_to(kui_ui::point(12.0, 6.0));
    pb.stroke_into(dl, 1.3, ink, true);

    pb.reset();
    pb.move_to(kui_ui::point(8.0, 10.0));
    pb.line_to(kui_ui::point(8.0, 2.0));
    pb.stroke_into(dl, 1.3, ink, true);

    pb.reset();
    pb.move_to(kui_ui::point(4.9, 5.1));
    pb.line_to(kui_ui::point(8.0, 2.0));
    pb.line_to(kui_ui::point(11.1, 5.1));
    pb.stroke_into(dl, 1.3, ink, true);

    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices).flex_none()
}

// Smooth 135-degree diagonal gradient avatar matching upstream GPUI linear_gradient(135., rgb(from), rgb(to)).
fn avatar_el(ui: kui_ui::Ui&, person: const SharePerson&, size_px: f32, p: kui::Paint) -> kui_ui::El {
    if person.has_accent {
        let c0 = kui_ui::rgb(person.accent_from);
        let c1 = kui_ui::rgb(person.accent_to);
        return kui_ui::div(ui)
            .relative()
            .size(size_px)
            .flex_none()
            .rounded_full()
            .overflow_hidden()
            .bg_gradient(c0, c1, 2.3561945);
    }

    var init_buf: u8[>..] = [];
    initials_into(person.name, init_buf);
    kui_ui::div(ui)
        .relative()
        .size(size_px)
        .flex_none()
        .rounded_full()
        .bg(p.tray)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, init_buf).text_size(size_px * 0.38).text_color(p.ink))
}

fn sheet_icon_el(ui: kui_ui::Ui&, icon: ShareSheetIcon, side: f32, ink: kgpui::Hsla) -> kui_ui::El {
    if icon.kind == ShareSheetIconKind.Glyph {
        return kui::glyph_icon(ui, icon.glyph, side, ink);
    }
    kui_ui::div(ui).size(side).flex_none()
}

fn pending_el(ui: kui_ui::Ui&, started: f64, now: f64, ink: kgpui::Hsla) -> kui_ui::El {
    let period: f32 = if is_reduced(ui) { 2.2 } else { 0.84 };
    let elapsed = max(0.0, (now - started) as f32);
    let phase = (elapsed / period) - floor(elapsed / period);
    ui.request_animation_frame();
    kui::glyph_spinner(ui, 14.0, phase, ink)
}

fn panel_height_calc(st: const ShareSheet&, access_len: i64, channels_len: i64, people_len: i64, phone: bool) -> f32 {
    var height: f32 = 449.0;
    if phone { height += 18.0; }
    if access_len == 0 { height -= 52.0; }
    if channels_len == 0 { height -= 52.0; }
    if people_len == 0 { height -= 93.0; }
    if st.access_open { height += access_len * 55.0 + 1.0; }
    if st.has_send_error { height += 24.0; }
    height
}

fn render_access_row(ui: kui_ui::Ui&, level: const ShareSheetAccess&, selected: bool, p: kui::Paint, pr_extra: f32) -> kui_ui::El {
    var row = kui_ui::div(ui)
        .w_full()
        .h(52.0)
        .flex_row()
        .items_center()
        .gap(10.0)
        .pl(12.0)
        .pr(12.0 + pr_extra);

    if level.icon.kind == ShareSheetIconKind.Glyph {
        row = row.child(sheet_icon_el(ui, level.icon, 16.0, p.secondary));
    }
    row = row.child(
        kui_ui::div(ui)
            .flex_1()
            .min_w(0.0)
            .flex_col()
            .gap(1.0)
            .child(kui_ui::text_el(ui, level.label).text_size(14.0).text_color(p.ink).truncate())
            .child(kui_ui::text_el(ui, level.description).text_size(12.0).text_color(p.secondary).truncate())
    );
    if selected {
        row = row.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.ink));
    }
    row
}

fn render_panel_face(
    st: const ShareSheet&,
    ui: kui_ui::Ui&,
    base: u64,
    people: const SharePerson[:],
    access: const ShareSheetAccess[:],
    channels: const ShareChannel[:],
    phone: bool,
    now: f64,
    p: kui::Paint,
    radius: f32,
) -> kui_ui::El {
    var title_buf: u8[>..] = [];
    title_buf.append(kui::tr(ui, "Share", "分享"));
    title_buf.append(" “");
    title_buf.append(st.title);
    title_buf.append("”");

    let close_lbl = kui::tr(ui, "Close", "关闭");
    let send_to_lbl = kui::tr(ui, "Send to", "发送给");

    // Header row
    let close_eid = kui_ui::eid_child(base, "share-close");
    let header = kui_ui::div(ui)
        .h(36.0)
        .pl(8.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, title_buf)
                .flex_1()
                .min_w(0.0)
                .truncate()
                .text_size(16.0)
                .font_medium()
                .text_color(p.ink)
        )
        .child(
            kui_ui::div(ui)
                .id_u64(close_eid)
                .role(kgpui::Role.Button)
                .aria_label(close_lbl)
                .tab_index(0)
                .size(32.0)
                .flex_none()
                .rounded(16.0)
                .flex_row()
                .items_center()
                .justify_center()
                .hover_bg(p.hover)
                .cursor_pointer()
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.secondary))
        );

    // Link row
    let copy_eid = kui_ui::eid_child(base, "share-copy");
    var copy_word: u8[>..] = [];
    status_label_into(
        st.copy_feedback,
        kui::tr(ui, "Copy", "复制"),
        kui::tr(ui, "Copied", "已复制"),
        ui,
        copy_word,
    );
    var copy_btn = kui_ui::div(ui)
        .id_u64(copy_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Copy link", "复制链接"))
        .tab_index(0)
        .h(34.0)
        .px_pad(10.0)
        .flex_none()
        .rounded(17.0)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(6.0)
        .cursor_pointer();
    if st.copy_feedback == 1 {
        copy_btn = copy_btn.child(pending_el(ui, st.pending_started, now, p.ink));
    } else if st.copy_feedback == 2 {
        copy_btn = copy_btn.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.ink));
    } else {
        copy_btn = copy_btn.child(kui::glyph_icon(ui, kui::Glyph.Copy, 14.0, p.ink));
    }
    copy_btn = copy_btn.child(
        kui_ui::text_el(ui, copy_word).text_size(14.0).text_color(p.ink).whitespace_nowrap()
    );

    let clean_link = strip_scheme(st.link);
    let link_row = kui_ui::div(ui)
        .h(48.0)
        .w_full()
        .flex_row()
        .items_center()
        .gap(9.0)
        .pl(12.0)
        .pr(6.0)
        .child(kui::glyph_icon(ui, kui::Glyph.Link, 16.0, p.secondary))
        .child(
            kui_ui::text_el(ui, clean_link)
                .flex_1()
                .min_w(0.0)
                .truncate()
                .text_size(14.0)
                .text_color(p.secondary)
        )
        .child(copy_btn);

    // Access selector + inline ListBox
    var access_sec = kui_ui::div(ui).w_full().flex_col();
    if access.len > 0 {
        let cur_idx = max(0, min(access.len - 1, st.access_index));
        let acc_trig_eid = kui_ui::eid_child(base, "share-access-trigger");
        var acc_aria: u8[>..] = [];
        acc_aria.append(access[cur_idx].label);
        acc_aria.append(" ");
        acc_aria.append(access[cur_idx].description);

        let chev = if st.access_open { kui::Glyph.Up } else { kui::Glyph.Down };
        let toggle = kui_ui::div(ui)
            .id_u64(acc_trig_eid)
            .role(kgpui::Role.Button)
            .aria_label(acc_aria)
            .expanded(st.access_open)
            .tab_index(0)
            .relative()
            .w_full()
            .rounded(radius)
            .hover_bg(p.hover)
            .cursor_pointer()
            .child(render_access_row(ui, access[cur_idx], false, p, 22.0))
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .right(12.0)
                    .top(19.0)
                    .child(kui::glyph_icon(ui, chev, 14.0, p.secondary))
            );
        access_sec = access_sec.child(toggle);

        if st.access_open {
            var opt_list = kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "share-access-list"))
                .role(kgpui::Role.ListBox)
                .aria_label(kui::tr(ui, "Who can open the link", "谁可以打开链接"))
                .w_full()
                .px_pad(6.0)
                .pb(4.0)
                .flex_col()
                .gap(3.0);
            for i in 0..access.len {
                let chosen = i == cur_idx;
                let opt_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-access-option"), i);
                var opt_aria: u8[>..] = [];
                opt_aria.append(access[i].label);
                opt_aria.append(" ");
                opt_aria.append(access[i].description);

                var opt_row = render_access_row(ui, access[i], chosen, p, 0.0)
                    .id_u64(opt_eid)
                    .role(kgpui::Role.ListBoxOption)
                    .aria_label(opt_aria)
                    .selected(chosen)
                    .tab_index(if st.access_active == i { 0 } else { -1 })
                    .rounded(radius)
                    .hover_bg(p.hover)
                    .cursor_pointer();
                if chosen {
                    opt_row = opt_row.bg(p.tray);
                }
                opt_list = opt_list.child(opt_row);
            }
            access_sec = access_sec.child(opt_list);
        }
    }

    let link_card = kui_ui::div(ui)
        .w_full()
        .mt(12.0)
        .rounded(radius)
        .bg(p.panel.blend(p.ink.opacity(0.025)))
        .flex_col()
        .child(link_row)
        .child(access_sec);

    var panel = kui_ui::div(ui)
        .w_full()
        .p(8.0)
        .flex_col()
        .child(header)
        .child(link_card);

    // Channels row
    if channels.len > 0 {
        var ch_row = kui_ui::div(ui).w_full().mt(12.0).flex_row().gap(6.0);
        for i in 0..channels.len {
            let cstate = if i < 4 { st.channel_feedback[i] } else { 0 };
            let done_txt = if channels[i].done_label.len > 0 {
                channels[i].done_label
            } else {
                kui::tr(ui, "Done", "完成")
            };
            var lbl_buf: u8[>..] = [];
            status_label_into(cstate, channels[i].label, done_txt, ui, lbl_buf);

            let ch_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-channel"), i);
            var ch_btn = kui_ui::div(ui)
                .id_u64(ch_eid)
                .role(kgpui::Role.Button)
                .aria_label(lbl_buf)
                .tab_index(0)
                .flex_1()
                .min_w(0.0)
                .h(40.0)
                .px_pad(8.0)
                .rounded(20.0)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .justify_center()
                .gap(6.0)
                .cursor_pointer();
            if cstate == 1 {
                ch_btn = ch_btn.child(pending_el(ui, st.channel_started[i], now, p.secondary));
            } else if cstate == 2 {
                ch_btn = ch_btn.child(kui::glyph_icon(ui, kui::Glyph.Check, 15.0, p.secondary));
            } else {
                if channels[i].icon.kind == ShareSheetIconKind.Glyph {
                    ch_btn = ch_btn.child(sheet_icon_el(ui, channels[i].icon, 15.0, p.secondary));
                }
            }
            ch_btn = ch_btn.child(
                kui_ui::text_el(ui, lbl_buf).text_size(14.0).text_color(p.ink).truncate().whitespace_nowrap()
            );
            ch_row = ch_row.child(ch_btn);
        }
        panel = panel.child(ch_row);
    }

    // Damped horizontal shake when sending without recipients (disabled in reduced motion)
    let rm = is_reduced(ui);
    let shake_age = (now - st.shake_started) as f32;
    var shake_off: f32 = 0.0;
    if !rm && shake_age >= 0.0 && shake_age < 0.34 {
        ui.request_animation_frame();
        let sh = shake_age / 0.34;
        let rem = 1.0 - sh;
        shake_off = sin(sh * 4.0 * TAU) * rem * rem * 8.0;
    }

    // Chips row (horizontally scrollable)
    var chips = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "share-chips"))
        .role(kgpui::Role.Group)
        .aria_label(send_to_lbl)
        .w_full()
        .h(32.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .overflow_x_scroll();

    if st.selected_len == 0 {
        chips = chips.child(
            kui_ui::text_el(ui, kui::tr(ui, "Pick people below", "从下方选择收件人"))
                .text_size(14.0)
                .text_color(p.faint)
                .truncate()
        );
    } else {
        for k in 0..st.selected_len {
            let pi = st.selected_order[k];
            if pi >= 0 && pi < people.len {
                var gname: u8[>..] = [];
                given_name_into(people[pi].name, gname);
                var rem_aria: u8[>..] = [];
                if is_zh(ui) {
                    rem_aria.append("移除 ");
                    rem_aria.append(people[pi].name);
                } else {
                    rem_aria.append("Remove ");
                    rem_aria.append(people[pi].name);
                }
                let rem_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-remove"), pi);
                chips = chips.child(
                    kui_ui::div(ui)
                        .h(32.0)
                        .flex_none()
                        .px_pad(4.0)
                        .rounded_full()
                        .bg(p.panel.blend(p.ink.opacity(0.08)))
                        .flex_row()
                        .items_center()
                        .gap(5.0)
                        .child(avatar_el(ui, people[pi], 24.0, p))
                        .child(
                            kui_ui::text_el(ui, gname)
                                .text_size(13.0)
                                .text_color(p.ink)
                                .whitespace_nowrap()
                        )
                        .child(
                            kui_ui::div(ui)
                                .id_u64(rem_eid)
                                .role(kgpui::Role.Button)
                                .aria_label(rem_aria)
                                .tab_index(0)
                                .size(24.0)
                                .flex_none()
                                .rounded(12.0)
                                .hover_bg(p.hover)
                                .flex_row()
                                .items_center()
                                .justify_center()
                                .cursor_pointer()
                                .child(kui::glyph_icon(ui, kui::Glyph.Close, 12.0, p.secondary))
                        )
                );
            }
        }
    }

    var recipients = kui_ui::div(ui)
        .w_full()
        .mt(16.0)
        .border_t_1()
        .border_color(p.line)
        .pt(15.0)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .relative()
                .left(shake_off)
                .w_full()
                .px_pad(8.0)
                .flex_col()
                .child(kui_ui::text_el(ui, send_to_lbl).text_size(12.0).text_color(p.faint))
                .child(kui_ui::div(ui).w_full().mt(4.0).child(chips))
        );

    // Recent people row
    if people.len > 0 {
        var p_row = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "share-recent"))
            .role(kgpui::Role.Group)
            .aria_label(kui::tr(ui, "Recent people", "最近联系人"))
            .w_full()
            .h(77.0)
            .mt(16.0)
            .overflow_x_scroll()
            .flex_row()
            .gap(4.0);
        for i in 0..people.len {
            let sel = is_selected(st, i);
            let person_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-person"), i);
            var gname: u8[>..] = [];
            given_name_into(people[i].name, gname);

            var ring = kui_ui::div(ui)
                .relative()
                .size(46.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .rounded_full()
                .border_1()
                .border_color(if sel { p.secondary } else { kgpui::transparent_black() })
                .child(avatar_el(ui, people[i], 40.0, p));

            if sel {
                ring = ring.child(
                    kui_ui::div(ui)
                        .absolute()
                        .right(-1.0)
                        .bottom(-2.0)
                        .size(18.0)
                        .rounded_full()
                        .border_2()
                        .border_color(p.panel)
                        .bg(p.ink)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::glyph_icon(ui, kui::Glyph.Check, 11.0, p.panel))
                );
            }

            p_row = p_row.child(
                kui_ui::div(ui)
                    .id_u64(person_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(people[i].name)
                    .checked(sel)
                    .tab_index(0)
                    .h_full()
                    .flex_1()
                    .min_w(47.0)
                    .flex_col()
                    .items_center()
                    .justify_center()
                    .gap(5.0)
                    .rounded(radius)
                    .hover_bg(p.hover)
                    .cursor_pointer()
                    .child(ring)
                    .child(
                        kui_ui::text_el(ui, gname)
                            .text_size(12.0)
                            .text_color(p.secondary)
                            .truncate()
                            .whitespace_nowrap()
                    )
            );
        }
        recipients = recipients.child(p_row);
    }

    // Inline error row
    if st.has_send_error {
        let err_lbl: const u8[:] = if st.send_error_text.len > 0 {
            st.send_error_text
        } else {
            kui::tr(ui, "Couldn’t send. Try again.", "发送失败，请重试。")
        };
        recipients = recipients.child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(8.0)
                .mt(8.0)
                .h(16.0)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Alert, 13.0, p.danger))
                .child(
                    kui_ui::text_el(ui, err_lbl)
                        .text_size(12.0)
                        .text_color(p.danger)
                        .truncate()
                )
        );
    }

    // Send CTA with animated rolling count digit
    let send_eid = kui_ui::eid_child(base, "share-send");
    let n = st.selected_len;
    let cta_h: f32 = if phone { 48.0 } else { 44.0 };
    let cta_r: f32 = if phone { 24.0 } else { 22.0 };
    let contrast = if n == 0 { p.faint } else { p.inverse };

    var send_aria: u8[>..] = [];
    var send_btn = kui_ui::div(ui)
        .id_u64(send_eid)
        .role(kgpui::Role.Button)
        .tab_index(0)
        .w_full()
        .h(cta_h)
        .mt(12.0)
        .rounded(cta_r)
        .bg(if n == 0 { p.panel.blend(p.ink.opacity(0.08)) } else { p.bright })
        .flex_row()
        .items_center()
        .justify_center()
        .gap(8.0)
        .cursor_pointer();

    if st.sending {
        let word = kui::tr(ui, "Sending", "发送中");
        send_aria.append(word);
        send_btn = send_btn
            .aria_label(send_aria)
            .child(pending_el(ui, st.pending_started, now, p.inverse))
            .child(kui_ui::text_el(ui, word).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap());
    } else if n == 0 {
        let word = kui::tr(ui, "Send", "发送");
        send_aria.append(word);
        send_btn = send_btn
            .aria_label(send_aria)
            .child(kui_ui::text_el(ui, word).text_size(14.0).font_medium().text_color(contrast).whitespace_nowrap());
    } else {
        let zh_now = is_zh(ui);
        let prefix = if zh_now { "发送给 " } else { "Send to " };
        let suffix = if zh_now { " 人" } else if n == 1 { " person" } else { " people" };
        var cur_s: u8[>..] = [];
        cur_s.append(str(n));
        var prev_s: u8[>..] = [];
        prev_s.append(str(st.previous_count));

        send_aria.append(prefix);
        send_aria.append(cur_s);
        send_aria.append(suffix);

        let count_age = (now - st.count_started) as f32;
        var prog: f32 = 1.0;
        if !rm && count_age >= 0.0 && count_age < 0.22 {
            ui.request_animation_frame();
            prog = kui_ui::ease(count_age / 0.22);
        }
        let dir: f32 = if n > st.previous_count { 1.0 } else { -1.0 };
        let cw = kui_ui::measure_text_width(cur_s, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
        let pw = kui_ui::measure_text_width(prev_s, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
        let digit_w = max(10.0, max(cw, pw));

        var digit_box = kui_ui::div(ui)
            .relative()
            .w(digit_w)
            .h(20.0)
            .overflow_hidden();
        if prog < 0.99 && st.previous_count > 0 {
            digit_box = digit_box.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(-dir * prog * 20.0)
                    .left(0.0)
                    .w(digit_w)
                    .h(20.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .opacity(1.0 - prog)
                    .child(kui_ui::text_el(ui, prev_s).text_size(14.0).font_medium().text_color(contrast))
            );
        }
        digit_box = digit_box.child(
            kui_ui::div(ui)
                .absolute()
                .top(dir * (1.0 - prog) * 20.0)
                .left(0.0)
                .w(digit_w)
                .h(20.0)
                .flex_row()
                .items_center()
                .justify_center()
                .opacity(prog)
                .child(kui_ui::text_el(ui, cur_s).text_size(14.0).font_medium().text_color(contrast))
        );

        send_btn = send_btn
            .aria_label(send_aria)
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, prefix).text_size(14.0).font_medium().text_color(contrast).whitespace_nowrap())
                    .child(digit_box)
                    .child(kui_ui::text_el(ui, suffix).text_size(14.0).font_medium().text_color(contrast).whitespace_nowrap())
            );
    }

    panel.child(recipients.child(send_btn))
}

fn render_confirmation_face(
    st: const ShareSheet&,
    ui: kui_ui::Ui&,
    base: u64,
    people: const SharePerson[:],
    access: const ShareSheetAccess[:],
    p: kui::Paint,
) -> kui_ui::El {
    let fi = max(0, min(max(0, people.len - 1), st.sent_first_idx));
    var title_buf: u8[>..] = [];
    if people.len > 0 {
        sent_title_into(people[fi].name, max(1, st.sent_count), ui, title_buf);
    }

    var details_buf: u8[>..] = [];
    if access.len > 0 {
        let ai = max(0, min(access.len - 1, st.sent_access_idx));
        details_buf.append(access[ai].label);
        if access[ai].description.len > 0 {
            details_buf.append(" · ");
            details_buf.append(access[ai].description);
        }
    }

    var av_wrap = kui_ui::div(ui).relative().size(44.0).flex_none();
    if people.len > 0 {
        av_wrap = avatar_el(ui, people[fi], 44.0, p);
    }
    av_wrap = av_wrap.child(
        kui_ui::div(ui)
            .absolute()
            .right(-7.0)
            .bottom(-6.0)
            .size(25.0)
            .rounded_full()
            .border_2()
            .border_color(p.panel)
            .bg(p.success)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.panel))
    );

    let undo_eid = kui_ui::eid_child(base, "share-undo");
    let done_eid = kui_ui::eid_child(base, "share-done");
    let undo_lbl = kui::tr(ui, "Undo", "撤销");
    let done_lbl = kui::tr(ui, "Done", "完成");

    kui_ui::div(ui)
        .w_full()
        .p(16.0)
        .flex_col()
        .items_center()
        .child(av_wrap)
        .child(
            kui_ui::text_el(ui, title_buf)
                .mt(14.0)
                .text_size(16.0)
                .text_color(p.ink)
                .truncate()
        )
        .child(
            kui_ui::text_el(ui, details_buf)
                .mt(4.0)
                .text_size(12.0)
                .text_color(p.secondary)
                .truncate()
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .mt(18.0)
                .flex_row()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(undo_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(undo_lbl)
                        .tab_index(0)
                        .flex_1()
                        .h(40.0)
                        .rounded(20.0)
                        .bg(p.panel)
                        .border_1()
                        .border_color(p.line)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, undo_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(done_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(done_lbl)
                        .tab_index(0)
                        .flex_1()
                        .h(40.0)
                        .rounded(20.0)
                        .bg(p.bright)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, done_lbl).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap())
                )
        )
}

fn render_share_sheet(
    st: ShareSheet&,
    ui: kui_ui::Ui&,
    people: const SharePerson[:],
    access: const ShareSheetAccess[:],
    channels: const ShareChannel[:],
    stage_w: f32,
    stage_h: f32,
) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id);
    let now = kui_ui::now_secs();
    let phone = st.sheet_on_phones && ui.viewport_w <= 520.0;

    let rm = is_reduced(ui);

    // Complete pending async timers (Send + Channels) — always ticks even in reduced motion
    if st.sending && !st.manual_send {
        if (now - st.send_started) >= SEND_DELAY_SECS {
            complete_send(st, !st.fail_mode, "", now, ui);
        } else {
            ui.request_animation_frame();
        }
    } else if st.sending {
        ui.request_animation_frame();
    }
    for i in 0..min(4, channels.len) {
        if st.channel_feedback[i] == 1 {
            if (now - st.channel_started[i]) >= CHANNEL_DELAY_SECS {
                st.channel_feedback[i] = 2;
            } else {
                ui.request_animation_frame();
            }
        }
    }

    // Handle clicks, focus & keyboard
    let trig_eid = kui_ui::eid_child(base, "share-trigger");
    let close_eid = kui_ui::eid_child(base, "share-close");
    let copy_eid = kui_ui::eid_child(base, "share-copy");
    let send_eid = kui_ui::eid_child(base, "share-send");
    let undo_eid = kui_ui::eid_child(base, "share-undo");
    let done_eid = kui_ui::eid_child(base, "share-done");
    let acc_trig_eid = kui_ui::eid_child(base, "share-access-trigger");
    let backdrop_eid = kui_ui::eid_child(base, "share-backdrop");
    let grabber_eid = kui_ui::eid_child(base, "share-grabber");

    let trig_act = ui.was_clicked(trig_eid)
        || (ui.is_focused(trig_eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
    if trig_act && st.surface == 0 {
        if st.copy_feedback != 1 { st.copy_feedback = 0; }
        change_surface(st, 1, now);
        ui.set_focus(copy_eid, true);
    }
    let close_act = ui.was_clicked(close_eid) || ui.was_clicked(done_eid) || ui.was_clicked(backdrop_eid)
        || ((ui.is_focused(close_eid) || ui.is_focused(done_eid)) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
    if close_act && st.surface != 0 {
        change_surface(st, 0, now);
        ui.set_focus(trig_eid, true);
    }
    let undo_act = ui.was_clicked(undo_eid)
        || (ui.is_focused(undo_eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
    if undo_act && st.surface == 2 {
        change_surface(st, 1, now);
        ui.set_focus(send_eid, true);
    }
    let copy_act = ui.was_clicked(copy_eid)
        || (ui.is_focused(copy_eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
    if copy_act && st.surface == 1 {
        let fb = kui::copy_feedback(ui, copy_eid, st.link, true);
        if fb > 0 {
            st.copy_feedback = 2;
            st.copy_count += 1;
            if access.len > 0 {
                let ai = max(0, min(access.len - 1, st.access_index));
                set_s32(st.last_copied_access, access[ai].value);
            }
            set_s128(st.status_text, kui::tr(ui, "Link copied", "已复制链接"));
        } else if fb == 0 {
            st.copy_feedback = 1;
        } else {
            st.copy_feedback = 3;
        }
    } else if st.copy_feedback == 1 {
        let fb = kui::copy_feedback(ui, copy_eid, st.link, false);
        if fb > 0 {
            st.copy_feedback = 2;
            st.copy_count += 1;
            if access.len > 0 {
                let ai = max(0, min(access.len - 1, st.access_index));
                set_s32(st.last_copied_access, access[ai].value);
            }
        } else if fb < 0 {
            st.copy_feedback = 3;
        }
    }
    let acc_act = ui.was_clicked(acc_trig_eid)
        || (ui.is_focused(acc_trig_eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
    if acc_act && st.surface == 1 && !st.sending {
        st.access_open = !st.access_open;
        if st.access_open {
            st.access_active = st.access_index;
            ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "share-access-option"), st.access_active), true);
        }
    }
    let has_opt_key = st.access_open && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")
        || ui.key_pressed_named("Up") || ui.key_pressed_named("Down")
        || ui.key_pressed_named("Left") || ui.key_pressed_named("Right")
        || ui.key_pressed_named("Home") || ui.key_pressed_named("End"));
    if !has_opt_key {
        for i in 0..access.len {
            let opt_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-access-option"), i);
            if ui.was_clicked(opt_eid) && !st.sending {
                st.access_index = i;
                if st.copy_feedback != 1 { st.copy_feedback = 0; }
                st.access_open = false;
                ui.set_focus(acc_trig_eid, true);
            }
        }
    }
    for i in 0..min(4, channels.len) {
        let ch_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-channel"), i);
        if ui.was_clicked(ch_eid) && st.surface == 1 && st.channel_feedback[i] != 1 {
            st.channel_feedback[i] = 1;
            st.channel_started[i] = now;
            st.pending_started = now;
            ui.request_animation_frame();
        }
    }
    for i in 0..people.len {
        let p_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-person"), i);
        let r_eid = kui_ui::eid_index(kui_ui::eid_child(base, "share-remove"), i);
        if ui.was_clicked(p_eid) || ui.was_clicked(r_eid) {
            toggle_person_state(st, i, now);
        }
    }
    let send_act = ui.was_clicked(send_eid)
        || (ui.is_focused(send_eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
    if send_act && st.surface == 1 && !st.sending {
        if st.selected_len == 0 {
            st.shake_started = now;
            if !rm { ui.request_animation_frame(); }
        } else {
            st.sending = true;
            st.send_requests += 1;
            st.send_started = now;
            st.pending_started = now;
            st.has_send_error = false;
            st.send_error_text.resize(0);
            ui.request_animation_frame();
        }
    }

    // Phone grabber drag-to-dismiss (>=72px closes and restores trigger focus; <72px snaps back)
    if phone && st.surface != 0 {
        let gb = ui.bounds_of(grabber_eid);
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.MouseDown && gb.size.width > 0.0 && gb.contains(kui_ui::point(ev.x, ev.y)) {
                st.dragging_sheet = true;
                st.drag_start_y = ev.y - st.drag_y;
            } else if ev.kind == kui_ui::UiEventKind.MouseMove && st.dragging_sheet {
                st.drag_y = max(0.0, ev.y - st.drag_start_y);
                st.drag_snap.reset(st.drag_y);
            } else if ev.kind == kui_ui::UiEventKind.MouseUp && st.dragging_sheet {
                st.dragging_sheet = false;
                if st.drag_y >= 72.0 {
                    st.drag_y = 0.0;
                    st.drag_snap.reset(0.0);
                    change_surface(st, 0, now);
                    ui.set_focus(trig_eid, true);
                } else {
                    st.drag_snap.reset(st.drag_y);
                    st.drag_snap.duration(0.0, 0.27, rm);
                    st.drag_y = 0.0;
                }
            }
            ev_i += 1;
        }
    }

    // Keyboard shortcuts when open (using native K key names!)
    if st.surface != 0 {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if k == "Escape" {
                    if st.access_open {
                        st.access_open = false;
                        ui.set_focus(acc_trig_eid, true);
                    } else {
                        change_surface(st, 0, now);
                        ui.set_focus(trig_eid, true);
                    }
                } else if st.access_open && access.len > 0 {
                    if k == "Up" || k == "Left" {
                        st.access_active = (st.access_active + access.len - 1) % access.len;
                        ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "share-access-option"), st.access_active), true);
                    } else if k == "Down" || k == "Right" {
                        st.access_active = (st.access_active + 1) % access.len;
                        ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "share-access-option"), st.access_active), true);
                    } else if k == "Home" {
                        st.access_active = 0;
                        ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "share-access-option"), 0), true);
                    } else if k == "End" {
                        st.access_active = access.len - 1;
                        ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "share-access-option"), st.access_active), true);
                    } else if k == "Return" || k == "Space" {
                        st.access_index = st.access_active;
                        if st.copy_feedback != 1 { st.copy_feedback = 0; }
                        st.access_open = false;
                        ui.set_focus(acc_trig_eid, true);
                    }
                }
            }
            ev_i += 1;
        }
    }

    // Compute dimensions & animated morph geometry
    let trig_title = if st.label.len > 0 { st.label } else { kui::tr(ui, "Share", "分享") };
    let tw_meas = kui_ui::measure_text_width(trig_title, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
    let trigger_w = min(ceil(tw_meas + 55.0), max(1.0, stage_w - 16.0));
    let avail_w = max(1.0, stage_w - (if phone { 16.0 } else { 32.0 }));
    let panel_w = min(st.width, avail_w);
    let sent_w = min(SENT_WIDTH, avail_w);
    let avail_h = max(1.0, stage_h - 16.0);
    let raw_panel_h = panel_height_calc(st, access.len, channels.len, people.len, phone);
    let panel_h = min(raw_panel_h, avail_h);
    let sent_h = min(if phone { 206.0 } else { 192.0 }, avail_h);

    let target_w = if st.surface == 0 { trigger_w } else if st.surface == 1 { panel_w } else { sent_w };
    let target_h = if st.surface == 0 { TRIGGER_HEIGHT } else if st.surface == 1 { panel_h } else { sent_h };
    let open = st.surface != 0;
    let target_corner = if open { radius } else { TRIGGER_HEIGHT * 0.5 };

    let w_sid = kui_ui::eid_child(base, "share-anim-w");
    let h_sid = kui_ui::eid_child(base, "share-anim-h");
    let r_sid = kui_ui::eid_child(base, "share-anim-r");
    var anim_w = target_w;
    var anim_h = target_h;
    var anim_r = target_corner;
    var any_anim = false;
    {
        let ws .= ui.state_of(w_sid);
        if !ws.initialized {
            ws.primary_slide.reset(target_w);
            ws.initialized = true;
        } else {
            ws.primary_slide.duration(target_w, 0.36, rm);
        }
        let v, a = ws.primary_slide.value(rm);
        anim_w = v;
        if a { any_anim = true; }
    }
    {
        let hs .= ui.state_of(h_sid);
        if !hs.initialized {
            hs.primary_slide.reset(target_h);
            hs.initialized = true;
        } else {
            hs.primary_slide.duration(target_h, 0.36, rm);
        }
        let v, a = hs.primary_slide.value(rm);
        anim_h = v;
        if a { any_anim = true; }
    }
    {
        let rs .= ui.state_of(r_sid);
        if !rs.initialized {
            rs.primary_slide.reset(target_corner);
            rs.initialized = true;
        } else {
            rs.primary_slide.duration(target_corner, 0.36, rm);
        }
        let v, a = rs.primary_slide.value(rm);
        anim_r = v;
        if a { any_anim = true; }
    }
    if any_anim { ui.request_animation_frame(); }

    if !st.phone_open_init {
        st.phone_open.reset(if open { 1.0 } else { 0.0 });
        st.phone_open_init = true;
    } else {
        st.phone_open.duration(if open { 1.0 } else { 0.0 }, 0.36, rm);
    }
    let phone_reveal, phone_act = st.phone_open.value(rm);
    let snap_dy, snap_act = st.drag_snap.value(rm);
    if phone_act || snap_act { ui.request_animation_frame(); }
    let eff_drag_y = if st.dragging_sheet { st.drag_y } else { snap_dy };

    let age = if rm { FACE_SECONDS } else { max(0.0, (now - st.face_started) as f32) };
    if !rm && age < FACE_SECONDS { ui.request_animation_frame(); }
    let mix = if rm { 1.0 } else { kui_ui::ease(kui_ui::clamp01(age / FACE_SECONDS)) };
    let animating_closed = !open && !rm && (abs(anim_w - trigger_w) > 0.5 || age < FACE_SECONDS);

    // Trigger pill (centered in stage)
    let trigger_el = kui_ui::div(ui)
        .id_u64(trig_eid)
        .role(kgpui::Role.Button)
        .aria_label(trig_title)
        .expanded(open)
        .tab_index(if open { -1 } else { 0 })
        .w(trigger_w)
        .h(TRIGGER_HEIGHT)
        .rounded(TRIGGER_HEIGHT * 0.5)
        .bg(p.bright)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(8.0)
        .cursor_pointer()
        .opacity(if open && !phone { 0.0 } else if animating_closed && !phone { mix } else { 1.0 })
        .child(share_icon(ui, p.inverse))
        .child(kui_ui::text_el(ui, trig_title).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap());

    let status_el = kui_ui::div(ui).id("share-status").role(kgpui::Role.Status)
        .aria_label(st.status_text).w(0.0).h(0.0).overflow_hidden();

    var stage = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .w_full()
        .h(stage_h)
        .flex_row()
        .items_center()
        .justify_center()
        .child(trigger_el)
        .child(status_el);

    if !open && !animating_closed {
        return stage;
    }

    // Optional dim scrim on phone bottom-sheet or transparent click-out on desktop
    if open {
        var scrim = kui_ui::div(ui)
            .id_u64(backdrop_eid)
            .absolute()
            .inset_0();
        if phone {
            scrim = scrim.bg(kgpui::black().opacity(0.54 * kui_ui::clamp01(phone_reveal)));
        }
        stage = stage.child(scrim);
    }

    // Morphing dialog shell
    let shell_bg = if phone {
        p.panel
    } else if !open {
        p.panel.blend(p.bright.opacity(mix))
    } else if st.leaving == 0 {
        p.bright.blend(p.panel.opacity(mix))
    } else {
        p.panel
    };

    let dark = p.panel.l < 0.5;
    let shell_shadow = kui_ui::box_shadow(
        kgpui::black().opacity(if dark { 0.28 } else { 0.14 }),
        kui_ui::point(0.0, 14.0),
        30.0,
        0.0,
    );

    let left_pos = if phone {
        max(8.0, (stage_w - anim_w) * 0.5)
    } else {
        match st.align {
            Start => max(8.0, (stage_w - trigger_w) * 0.5),
            End => kui_ui::clampf((stage_w + trigger_w) * 0.5 - anim_w, 8.0, max(8.0, stage_w - anim_w - 8.0)),
            Center => kui_ui::clampf((stage_w - anim_w) * 0.5, 8.0, max(8.0, stage_w - anim_w - 8.0)),
        }
    };
    let top_pos = if phone {
        let base_top = max(8.0, stage_h - anim_h - 8.0);
        base_top + (1.0 - kui_ui::clamp01(phone_reveal)) * (anim_h + 24.0) + eff_drag_y
    } else {
        kui_ui::clampf((stage_h - anim_h) * 0.5, 8.0, max(8.0, stage_h - anim_h - 8.0))
    };

    var dialog_aria: u8[>..] = [];
    dialog_aria.append(kui::tr(ui, "Share", "分享"));
    dialog_aria.append(" ");
    dialog_aria.append(st.title);

    var shell = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "share-shell"))
        .role(kgpui::Role.Dialog)
        .aria_label(dialog_aria)
        .absolute()
        .left(left_pos)
        .top(top_pos)
        .w(anim_w)
        .h(anim_h)
        .rounded(if phone { radius } else { anim_r })
        .bg(shell_bg)
        .border_1()
        .border_color(p.line)
        .shadow(shell_shadow)
        .overflow_hidden()
        .flex_col();

    if !open && !phone {
        shell = shell.opacity(1.0 - mix);
    }

    if phone {
        shell = shell.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "share-grabber"))
                .w_full()
                .h(14.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::div(ui).w(36.0).h(4.0).rounded_full().bg(p.faint))
        );
    }

    if open {
        let coverage = min(anim_w / max(1.0, target_w), anim_h / max(1.0, target_h));
        let incoming = if st.leaving == st.surface {
            1.0
        } else if !phone && st.leaving == 0 && age < 0.35 {
            min(mix, kui_ui::ease(kui_ui::clamp01((coverage - 0.68) / 0.32)))
        } else {
            mix
        };
        let face_el = if st.surface == 1 {
            render_panel_face(st, ui, base, people, access, channels, phone, now, p, radius)
        } else {
            render_confirmation_face(st, ui, base, people, access, p)
        };
        shell = shell.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "share-body"))
                .w_full()
                .flex_1()
                .min_h(0.0)
                .overflow_y_scroll()
                .opacity(incoming)
                .child(face_el)
        );
    }

    stage.child(shell)
}

// ---------------------------------------------------------------------------
// Story Demo (exact port of apps/story/src/extra_story/share_sheet.rs)
// ---------------------------------------------------------------------------

var preview_states: ShareSheet[24] = [ShareSheet {}; 24];

fn init_demo_sheet() -> ShareSheet {
    ShareSheet {
        id: "share-sheet-demo",
        title: "Release plan",
        link: "https://example.com/docs/release-plan",
        align: ShareSheetAlign.Center,
        sheet_on_phones: true,
        width: PANEL_WIDTH,
        surface: 0,
        leaving: 0,
        access_index: 1,
        selected_len: 0,
        initialized: true,
    }
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let st .= preview_states[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:share_sheet:session") || !st.initialized {
        st = init_demo_sheet();
    }

    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let base = kui_ui::eid_hash("share-sheet-story");
    st.title = kui::tr(ui, "Release plan", "发布计划");

    let people: SharePerson[5] = [
        share_person_accent("riley", kui::tr(ui, "Riley Morgan", "莱利"), 0x9167e7, 0x54cdbc),
        share_person_accent("avery", kui::tr(ui, "Avery Tran", "艾弗里"), 0x50dfaf, 0xee68a2),
        share_person_accent("morgan", kui::tr(ui, "Morgan Lee", "摩根"), 0x86edac, 0xd481df),
        share_person_accent("noah", kui::tr(ui, "Noah Kim", "诺亚"), 0x89d3ce, 0x6bdce5),
        share_person_accent("jules", kui::tr(ui, "Jules Chen", "朱尔斯"), 0xa1df49, 0x8266d4),
    ];

    let access: ShareSheetAccess[3] = [
        share_access(
            "invited",
            kui::tr(ui, "Only people invited", "仅受邀成员"),
            kui::tr(ui, "Nobody else can open it", "其他人无法打开"),
            kui::Glyph.Lock,
        ),
        share_access(
            "team",
            kui::tr(ui, "Anyone at Northbank", "北岸团队成员"),
            kui::tr(ui, "Can view and comment", "可查看和评论"),
            kui::Glyph.User,
        ),
        share_access(
            "link",
            kui::tr(ui, "Anyone with the link", "知道链接的任何人"),
            kui::tr(ui, "Can view", "可查看"),
            kui::Glyph.Globe,
        ),
    ];

    let channels: ShareChannel[3] = [
        share_channel("email", kui::tr(ui, "Email", "邮件"), kui::Glyph.Comment, kui::tr(ui, "Sent", "已发送")),
        share_channel("slack", "Slack", kui::Glyph.Comment, kui::tr(ui, "Posted", "已发布")),
        share_channel("x", "X", kui::Glyph.Close, kui::tr(ui, "Posted", "已发布")),
    ];

    // Mode toggles: "Send works" / "Send fails"
    let mode_ok_eid = kui_ui::eid_child(base, "share-demo-mode-0");
    let mode_fail_eid = kui_ui::eid_child(base, "share-demo-mode-1");
    if ui.was_clicked(mode_ok_eid) { st.fail_mode = false; }
    if ui.was_clicked(mode_fail_eid) { st.fail_mode = true; }

    let ok_lbl = kui::tr(ui, "Send works", "发送成功");
    let fail_lbl = kui::tr(ui, "Send fails", "发送失败");

    var ok_btn = kui_ui::div(ui)
        .id_u64(mode_ok_eid)
        .role(kgpui::Role.Button)
        .aria_label(ok_lbl)
        .checked(!st.fail_mode)
        .tab_index(0)
        .h(32.0)
        .px_pad(10.0)
        .rounded(radius)
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .child(kui_ui::text_el(ui, ok_lbl).text_size(13.0).text_color(p.ink).whitespace_nowrap());
    if !st.fail_mode {
        ok_btn = ok_btn.bg(p.hover);
    }

    var fail_btn = kui_ui::div(ui)
        .id_u64(mode_fail_eid)
        .role(kgpui::Role.Button)
        .aria_label(fail_lbl)
        .checked(st.fail_mode)
        .tab_index(0)
        .h(32.0)
        .px_pad(10.0)
        .rounded(radius)
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .child(kui_ui::text_el(ui, fail_lbl).text_size(13.0).text_color(p.ink).whitespace_nowrap());
    if st.fail_mode {
        fail_btn = fail_btn.bg(p.hover);
    }

    let choices = kui_ui::div(ui)
        .h(60.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(4.0)
        .child(ok_btn)
        .child(fail_btn);

    let phone = ui.viewport_w <= 520.0;
    let stage_w = if phone { ui.viewport_w } else { max(320.0, ui.viewport_w - 32.0) };
    let desired_h: f32 = if phone { min(600.0, max(360.0, ui.viewport_h - 60.0)) } else { 600.0 };
    let stage_h = min(desired_h, max(360.0, ui.viewport_h - 60.0));

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(render_share_sheet(st, ui, people, access, channels, stage_w, stage_h))
        .child(choices)
}
