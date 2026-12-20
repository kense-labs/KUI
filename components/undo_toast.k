// UndoToast — Deferred batch removal with arbitrary item counts, countdown ring, Cmd/Ctrl+Z undo,
// optional collection portraits or unread dots, and explicit host commit acknowledgement protocol.
// Source-to-source pure-K port of KUI registry/src/components/undo_toast.rs & extra_story/inputs.rs.

namespace kui_undo_toast;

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
import primitives.portraits;

enum RemovalKind {
    Archive,
    Delete,
}

enum UndoToastEventKind {
    None,
    CommitRequested,
    Undone,
}

struct UndoEntry {
    key: u8[..48] = [],
    kind: RemovalKind = RemovalKind.Archive,
    original_index: i64 = 0,
    committed: bool = false,
}

struct UndoItem {
    key: const u8[:],
    sender: const u8[:],
    title: const u8[:],
    description: const u8[:],
    meta: const u8[:],
    unread: bool = false,
}

fn item(
    key: const u8[:],
    sender: const u8[:],
    title: const u8[:],
    description: const u8[:],
    meta: const u8[:],
    unread: bool = false,
) -> UndoItem {
    UndoItem {
        key: key,
        sender: sender,
        title: title,
        description: description,
        meta: meta,
        unread: unread,
    }
}

fn make_key48(s: const u8[:]) -> u8[..48] {
    var b: u8[..48] = [];
    let n = min(s.len, 48);
    if n > 0 { b.append(s[0..n]); }
    b
}

struct UndoToast {
    id_str: const u8[:],
    label: const u8[:],
    use_avatars: bool = false,
    duration_secs: f32 = 6.0,
    waiting: bool = false,
    batch: u64 = 0,
    error_flag: bool = false,
    restored_count: i64 = 0,
    remaining_s: f64 = 6.0,
    restored_rem_s: f64 = 0.0,
    last_tick_s: f64 = -1.0,
    show_dur: f32 = 0.42,
    last_event: UndoToastEventKind = UndoToastEventKind.None,
    last_event_batch: u64 = 0,
    entries: UndoEntry[>..] = [],
}

fn new(id: const u8[:] = "undo-toast", label: const u8[:] = "Inbox") -> UndoToast {
    UndoToast {
        id_str: id,
        label: label,
        use_avatars: false,
        duration_secs: 6.0,
        waiting: false,
        batch: 0,
        error_flag: false,
        restored_count: 0,
        remaining_s: 6.0,
        restored_rem_s: 0.0,
        last_tick_s: -1.0,
        show_dur: 0.42,
        last_event: UndoToastEventKind.None,
        last_event_batch: 0,
        entries: [],
    }
}

fn clone_undo_toast(u: const UndoToast&) -> UndoToast {
    var out = UndoToast {
        id_str: u.id_str,
        label: u.label,
        use_avatars: u.use_avatars,
        duration_secs: u.duration_secs,
        waiting: u.waiting,
        batch: u.batch,
        error_flag: u.error_flag,
        restored_count: u.restored_count,
        remaining_s: u.remaining_s,
        restored_rem_s: u.restored_rem_s,
        last_tick_s: u.last_tick_s,
        show_dur: u.show_dur,
        last_event: u.last_event,
        last_event_batch: u.last_event_batch,
        entries: [],
    };
    out.entries.resize(u.entries.len, UndoEntry {});
    var i: i64 = 0;
    while i < u.entries.len {
        out.entries[i] = u.entries[i];
        i += 1;
    }
    out
}

fn with_duration(u: UndoToast, secs: f32) -> UndoToast {
    let d = max(0.1, secs);
    var out = clone_undo_toast(u);
    out.duration_secs = d;
    out.remaining_s = d;
    out
}

fn with_avatars(u: UndoToast, enabled: bool) -> UndoToast {
    var out = clone_undo_toast(u);
    out.use_avatars = enabled;
    out
}

fn is_pending_key(u: const UndoToast&, key: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < u.entries.len {
        if !u.entries[i].committed && u.entries[i].key[0..u.entries[i].key.len] == key { return true; }
        i += 1;
    }
    false
}

fn is_committed_key(u: const UndoToast&, key: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < u.entries.len {
        if u.entries[i].committed && u.entries[i].key[0..u.entries[i].key.len] == key { return true; }
        i += 1;
    }
    false
}

fn pending_count(u: const UndoToast&) -> i64 {
    var n: i64 = 0;
    var i: i64 = 0;
    while i < u.entries.len {
        if !u.entries[i].committed { n += 1; }
        i += 1;
    }
    n
}

fn is_depleted(u: const UndoToast&) -> bool {
    u.entries.len > 0
}

fn refill(u: UndoToast&) {
    u.waiting = false;
    u.error_flag = false;
    u.restored_count = 0;
    u.restored_rem_s = 0.0;
    u.entries.resize(0);
    u.show_dur = 0.18;
}

fn remove(u: UndoToast&, items: const UndoItem[:], key: const u8[:], kind: RemovalKind) {
    if u.waiting || u.is_pending_key(key) || u.is_committed_key(key) { return; }
    var idx: i64 = -1;
    var i: i64 = 0;
    while i < items.len {
        if items[i].key == key { idx = i; break; }
        i += 1;
    }
    if idx < 0 { return; }
    u.entries.push(UndoEntry { key: make_key48(key), kind: kind, original_index: idx, committed: false });
    u.error_flag = false;
    u.restored_count = 0;
    u.restored_rem_s = 0.0;
    u.remaining_s = u.duration_secs;
    u.last_tick_s = kui_ui::now_secs();
    u.show_dur = 0.42;
}

fn drop_pending(u: UndoToast&) -> i64 {
    var write_i: i64 = 0;
    var dropped: i64 = 0;
    var i: i64 = 0;
    while i < u.entries.len {
        if u.entries[i].committed {
            if write_i != i { u.entries[write_i] = u.entries[i]; }
            write_i += 1;
        } else {
            dropped += 1;
        }
        i += 1;
    }
    u.entries.resize(write_i);
    dropped
}

fn undo(u: UndoToast&) {
    let pcount = u.pending_count();
    if u.waiting || pcount == 0 { return; }
    u.restored_count = u.drop_pending();
    u.error_flag = false;
    u.restored_rem_s = 1.8;
    u.last_tick_s = kui_ui::now_secs();
    u.show_dur = 0.18;
    u.last_event = UndoToastEventKind.Undone;
}

fn commit(u: UndoToast&) {
    if u.waiting || u.pending_count() == 0 { return; }
    u.waiting = true;
    u.batch += 1;
    u.last_event = UndoToastEventKind.CommitRequested;
    u.last_event_batch = u.batch;
}

// Explicit host acknowledgement: stale batches ignored; failure restores every original row in order.
fn resolve_commit(u: UndoToast&, batch: u64, success: bool) {
    if !u.waiting || batch != u.batch { return; }
    u.waiting = false;
    if success {
        var i: i64 = 0;
        while i < u.entries.len {
            if !u.entries[i].committed {
                u.entries[i].committed = true;
            }
            i += 1;
        }
        u.error_flag = false;
        u.show_dur = 0.18;
    } else {
        u.drop_pending();
        u.error_flag = true;
        u.show_dur = 0.20;
    }
}

fn render(u: UndoToast&, ui: kui_ui::Ui&, items: const UndoItem[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let base = kui_ui::eid_hash(u.id_str);
    let notice_id = kui_ui::eid_child(base, "notice");
    let undo_btn_id = kui_ui::eid_child(base, "undo");

    u.last_event = UndoToastEventKind.None;

    // Cmd/Ctrl+Z global undo shortcut while pending removals exist
    if !u.waiting && u.pending_count() > 0 {
        var ki: i64 = 0;
        while ki < ui.events.len {
            let kev = ui.events[ki];
            if kev.kind == kui_ui::UiEventKind.KeyDown && (kev.meta || kev.ctrl) && !kev.shift {
                let k = ui.event_key_name(kev);
                if k == "z" || k == "Z" {
                    u.undo();
                    break;
                }
            }
            ki += 1;
        }
    }

    // Row archive / delete button clicks
    if !u.waiting {
        var i: i64 = 0;
        while i < items.len {
            let it = items[i];
            if !u.is_committed_key(it.key) && !u.is_pending_key(it.key) {
                let arch_id = kui_ui::eid_child(base, str("arch:", it.key));
                let del_id = kui_ui::eid_child(base, str("del:", it.key));
                if ui.was_clicked(arch_id) {
                    u.remove(items, it.key, RemovalKind.Archive);
                } else if ui.was_clicked(del_id) {
                    u.remove(items, it.key, RemovalKind.Delete);
                }
            }
            i += 1;
        }
    }

    if !u.waiting && u.pending_count() > 0 && ui.was_clicked(undo_btn_id) {
        u.undo();
    }

    let now_s = kui_ui::now_secs();
    if u.last_tick_s < 0.0 { u.last_tick_s = now_s; }
    let dt = max(0.0, now_s - u.last_tick_s);
    u.last_tick_s = now_s;

    let notice_hovered = ui.is_hovered(notice_id) || ui.is_hovered(undo_btn_id);
    let notice_focused = ui.is_focused(notice_id) || ui.is_focused(undo_btn_id);
    let notice_paused = notice_hovered || notice_focused;

    var timer_anim = false;
    if !u.waiting && u.pending_count() > 0 {
        if !notice_paused {
            u.remaining_s = max(0.0, u.remaining_s - dt);
            if u.remaining_s <= 0.0 {
                u.commit();
            } else {
                timer_anim = true;
            }
        }
    } else if u.restored_count > 0 && !u.waiting {
        u.restored_rem_s = max(0.0, u.restored_rem_s - dt);
        if u.restored_rem_s <= 0.0 {
            u.restored_count = 0;
            u.show_dur = 0.18;
        } else {
            timer_anim = true;
        }
    }

    var show_t: f32 = 0.0;
    var motion_anim = false;
    {
        let st .= ui.state_of(base);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide.reset(0.0);
        }
        let want_notice = u.pending_count() > 0 || u.waiting || u.restored_count > 0 || u.error_flag;
        st.primary_slide.duration(if want_notice { 1.0 } else { 0.0 }, if want_notice { u.show_dur } else { 0.18 }, rm);
        let sv, sa = st.primary_slide.value(rm);
        show_t = kui_ui::clamp01(sv);
        if sa { motion_anim = true; }
    }
    // Countdown & restored auto-dismiss MUST still run under reduced motion!
    if timer_anim || (motion_anim && !rm) { ui.request_animation_frame(); }

    let archive_lbl = kui::tr(ui, "Archive", "归档");
    let delete_lbl = kui::tr(ui, "Delete", "删除");
    let show_actions = ui.viewport_w < 440.0 || ui.focus_visible;

    var rows = kui_ui::div(ui)
        .w_full().flex_col()
        .rounded(r).border_1().border_color(p.line).bg(p.panel)
        .overflow_hidden();

    var any_visible = false;
    var i: i64 = 0;
    while i < items.len {
        let it = items[i];
        let hidden = u.is_committed_key(it.key) || u.is_pending_key(it.key);
        let row_id = kui_ui::eid_child(base, str("row:", it.key));
        var amount: f32 = if hidden { 0.0 } else { 1.0 };
        var row_anim = false;
        {
            let rs .= ui.state_of(row_id);
            if !rs.initialized {
                rs.initialized = true;
                rs.primary_slide = kui_ui::slide_snappy(amount);
            }
            rs.primary_slide.duration(if hidden { 0.0 } else { 1.0 }, 0.40, rm);
            let rv, ra = rs.primary_slide.value(rm);
            amount = kui_ui::clamp01(rv);
            row_anim = ra;
        }
        if row_anim && !rm { ui.request_animation_frame(); }
        if amount <= 0.001 {
            i += 1;
            continue;
        }

        any_visible = true;
        let arch_id = kui_ui::eid_child(base, str("arch:", it.key));
        let del_id = kui_ui::eid_child(base, str("del:", it.key));
        let row_active = ui.is_hovered(row_id) || ui.is_hovered(arch_id) || ui.is_hovered(del_id)
            || ui.is_focused(arch_id) || ui.is_focused(del_id);
        let reveal_btns = show_actions || row_active;

        var title_line = kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0).min_w(0.0);
        if it.sender.len > 0 {
            title_line = title_line.child(
                kui_ui::text_el(ui, it.sender)
                    .text_size(14.0).font_medium().text_color(p.ink)
                    .max_w(min(200.0, max(90.0, ui.viewport_w * 0.42))).truncate()
            );
        }
        var subj = kui_ui::text_el(ui, it.title)
            .text_size(14.0)
            .text_color(if it.sender.len == 0 { p.ink } else { p.secondary })
            .whitespace_nowrap();
        if it.sender.len == 0 || it.unread {
            subj = subj.font_medium();
        }
        title_line = title_line.child(
            kui_ui::div(ui).flex_1().min_w(0.0).overflow_hidden().child(subj)
        );

        var content = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(1.0).child(title_line);
        if it.description.len > 0 {
            content = content.child(
                kui_ui::div(ui).w_full().overflow_hidden().child(
                    kui_ui::text_el(ui, it.description).text_size(12.0).text_color(p.secondary).whitespace_nowrap()
                )
            );
        }

        // Fixed 68x34 right cell so hovering never causes layout shift!
        var right_cell = kui_ui::div(ui).relative().flex_none().w(68.0).h(34.0);
        if it.meta.len > 0 && !reveal_btns {
            right_cell = right_cell.child(
                kui_ui::div(ui).absolute().inset_0().flex_row().items_center().justify_end()
                    .child(kui_ui::text_el(ui, it.meta).text_size(12.0).text_color(p.faint).whitespace_nowrap())
            );
        }
        right_cell = right_cell.child(
            kui_ui::div(ui)
                .absolute().inset_0()
                .flex_row().items_center().justify_end().gap(4.0)
                .opacity(if reveal_btns { 1.0 } else { 0.0 })
                .child(
                    kui_ui::div(ui)
                        .id_u64(arch_id)
                        .role(kgpui::Role.Button)
                        .aria_label(archive_lbl)
                        .tab_index(0)
                        .size(32.0).rounded_full()
                        .hover_bg(p.ink.opacity(0.07))
                        .flex_row().items_center().justify_center()
                        .cursor_pointer().focus_ring(p.focus)
                        .child(kui::glyph_icon(ui, kui::Glyph.Archive, 15.0, p.secondary))
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(del_id)
                        .role(kgpui::Role.Button)
                        .aria_label(delete_lbl)
                        .tab_index(0)
                        .size(32.0).rounded_full()
                        .hover_bg(p.ink.opacity(0.07))
                        .flex_row().items_center().justify_center()
                        .cursor_pointer().focus_ring(p.focus)
                        .child(kui::glyph_icon(ui, kui::Glyph.Trash, 15.0, p.secondary))
                )
        );

        var row_el = kui_ui::div(ui)
            .id_u64(row_id)
            .w_full().h(60.0 * amount).overflow_hidden().opacity(amount)
            .px_pad(12.0).hover_bg(p.tray)
            .flex_row().items_center().gap(12.0);
        if u.use_avatars {
            row_el = row_el.child(kui::collection_portrait(ui, i, 32.0));
        } else if it.unread {
            row_el = row_el.child(kui_ui::div(ui).size(6.0).flex_none().rounded_full().bg(p.bright));
        }
        row_el = row_el.child(content).child(right_cell);
        rows = rows.child(row_el);
        i += 1;
    }

    if !any_visible {
        rows = rows.child(
            kui_ui::div(ui)
                .w_full().min_h(120.0)
                .flex_row().items_center().justify_center().gap(8.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Check, 18.0, p.success))
                .child(kui_ui::text_el(ui, kui::tr(ui, "All caught up", "已全部处理")).text_size(14.0).text_color(p.secondary))
        );
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.List)
        .aria_label(u.label)
        .w_full().max_w(760.0).flex_col()
        .child(rows);

    if show_t > 0.01 {
        let count = u.pending_count();
        var all_delete = count > 0;
        var pi: i64 = 0;
        while pi < u.entries.len {
            if !u.entries[pi].committed && u.entries[pi].kind != RemovalKind.Delete { all_delete = false; break; }
            pi += 1;
        }
        let secs_ceil = max(1, ceil(u.remaining_s) as i64);

        let notice_txt: u8[>..] = if u.waiting {
            str(kui::tr(ui, "Completing…", "正在完成…"))
        } else if u.error_flag {
            str(kui::tr(ui, "Could not complete the action; items restored.", "操作失败，项目已恢复。"))
        } else if u.restored_count > 0 {
            str(u.restored_count, " ", kui::tr(ui, "restored", "项已恢复"))
        } else if is_zh {
            str(count, " 条会话 ", if all_delete { "已删除" } else { "已归档" }, " · ", secs_ceil, "s")
        } else {
            str(
                count,
                if count == 1 { " conversation " } else { " conversations " },
                if all_delete { "deleted" } else { "archived" },
                " · ",
                secs_ceil,
                "s",
            )
        };

        var left = kui_ui::div(ui).flex_1().min_w(0.0).flex_row().items_center().gap(12.0);
        if u.waiting {
            left = left.child(kui::glyph_spinner(ui, 16.0, if rm { 0.25 } else { ((now_s * 1.4) as f32) }, p.secondary));
        } else if u.restored_count > 0 {
            left = left.child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.success));
        } else if !u.error_flag && count > 0 {
            let ring_frac = kui_ui::clamp01((u.remaining_s as f32) / max(0.1, u.duration_secs));
            left = left.child(kui::glyph_countdown_ring(ui, 24.0, ring_frac, p.bright.opacity(0.22), p.bright));
        }
        left = left.child(kui_ui::text_el(ui, notice_txt).text_size(14.0).text_color(p.ink));

        var toast = kui_ui::div(ui)
            .id_u64(notice_id)
            .role(kgpui::Role.Status)
            .mt(12.0).w_full().max_w(372.0).min_h(54.0)
            .py_pad(8.0).pl(12.0).pr(8.0)
            .rounded(r).border_1().border_color(p.line).bg(p.panel).shadow_lg()
            .opacity(show_t)
            .flex_row().items_center().justify_between().gap(12.0)
            .child(left);

        if !u.waiting && !u.error_flag && count > 0 {
            let undo_lbl = kui::tr(ui, "Undo", "撤销");
            toast = toast.child(
                kui_ui::div(ui)
                    .id_u64(undo_btn_id)
                    .role(kgpui::Role.Button)
                    .aria_label(undo_lbl)
                    .tab_index(0)
                    .flex_none().h(36.0).pl(14.0).pr(12.0).rounded(r)
                    .bg(p.tray).hover_bg(p.tray.blend(p.ink.opacity(0.09)))
                    .flex_row().items_center().gap(8.0)
                    .cursor_pointer().focus_ring(p.focus)
                    .child(kui_ui::text_el(ui, undo_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                    .child(kui_ui::text_el(ui, "⌘Z").text_size(12.0).text_color(p.faint).whitespace_nowrap())
            );
        }
        root = root.child(toast);
    }

    root
}

var g_undo_demo: UndoToast = UndoToast { id_str: "undo-toast", label: "Inbox", .. };
var g_demo_fail_next: bool = false;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let sid = kui_ui::eid_hash("demo:undo-toast");
    let refill_id = kui_ui::eid_child(sid, "refill");
    let fail_id = kui_ui::eid_child(sid, "fail-next");

    if ui.begin_demo("demo:undo-toast", false) {
        g_undo_demo = new("undo-toast", "Inbox").with_avatars(true);
        g_demo_fail_next = false;
    }
    g_undo_demo.label = kui::tr(ui, "Inbox", "收件箱");

    if g_undo_demo.is_depleted() && ui.was_clicked(refill_id) {
        g_undo_demo.refill();
    }
    if ui.was_clicked(fail_id) {
        g_demo_fail_next = !g_demo_fail_next;
    }

    let items: UndoItem[6] = [
        item(
            "one",
            "Emma Collins",
            kui::tr(ui, "Design systems deep dive", "设计系统深入探讨"),
            kui::tr(ui, "Shared the slides and recording from Thursday.", "已分享周四的演示文稿与录像。"),
            "2m",
            true,
        ),
        item(
            "two",
            "Marcus Johnson",
            kui::tr(ui, "Q4 roadmap sign-off", "Q4 路线图确认"),
            kui::tr(ui, "Added the timeline for mobile offline sync.", "补充了移动端离线同步的时间表。"),
            "18m",
            true,
        ),
        item(
            "three",
            "Sofia Rossi",
            kui::tr(ui, "Checkout button stalls on Safari", "Safari 结账按钮卡顿"),
            kui::tr(ui, "Reproduced on iOS 17.4, patch is in review.", "已在 iOS 17.4 复现，补丁正在审核。"),
            "1h",
            false,
        ),
        item(
            "four",
            "Daniel Kim",
            kui::tr(ui, "Updated invoice for October", "十月更新账单"),
            kui::tr(ui, "Attached the PDF with the new VAT number.", "已附上包含新税号的 PDF。"),
            "Yesterday",
            false,
        ),
        item(
            "five",
            "Olivia Bennett",
            kui::tr(ui, "Agreement signed", "协议已签署"),
            kui::tr(ui, "Both copies are ready in the project folder.", "两份文件都已放在项目文件夹。"),
            kui::tr(ui, "Sun", "周日"),
            false,
        ),
        item(
            "six",
            "Nathan Cole",
            kui::tr(ui, "Access to the design workspace", "设计工作区权限"),
            kui::tr(ui, "Your read access is ready for the next review.", "下次评审需要的读取权限已开通。"),
            kui::tr(ui, "Sat", "周六"),
            false,
        ),
    ];

    let list_el = g_undo_demo.render(ui, items);
    // Host-side commit acknowledgement protocol (resolves CommitRequested using demo's fail_next toggle)
    if g_undo_demo.last_event == UndoToastEventKind.CommitRequested {
        let should_succeed = !g_demo_fail_next;
        g_demo_fail_next = false;
        g_undo_demo.resolve_commit(g_undo_demo.last_event_batch, should_succeed);
    }

    let depleted = g_undo_demo.is_depleted();

    var header = kui_ui::div(ui)
        .w_full().px_pad(10.0)
        .flex_row().items_center().justify_between().gap(8.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Inbox", "收件箱")).text_size(15.0).font_medium().text_color(p.ink));

    if depleted {
        let refill_lbl = kui::tr(ui, "Refill inbox", "重置收件箱");
        header = header.child(
            kui_ui::div(ui)
                .id_u64(refill_id)
                .role(kgpui::Role.Button)
                .aria_label(refill_lbl)
                .tab_index(0)
                .flex_none().h(30.0).px_pad(8.0).rounded(r).hover_bg(p.hover)
                .flex_row().items_center().gap(5.0)
                .cursor_pointer().focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Undo, 13.0, p.secondary))
                .child(kui_ui::text_el(ui, refill_lbl).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        );
    }

    let fail_lbl: const u8[:] = if g_demo_fail_next {
        kui::tr(ui, "Next commit will fail", "下次提交将失败")
    } else {
        kui::tr(ui, "Simulate a failed commit", "模拟一次提交失败")
    };

    let footer = kui_ui::div(ui)
        .w_full().flex_row().flex_wrap().items_center().justify_between().gap(6.0)
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Archive a few in a row, then undo with the button or ⌘Z",
                    "连续归档几条，然后点击撤销或按 ⌘Z",
                ),
            ).text_size(12.0).text_color(p.faint)
        )
        .child(
            kui_ui::div(ui)
                .id_u64(fail_id)
                .role(kgpui::Role.Button)
                .aria_label(fail_lbl)
                .tab_index(0)
                .cursor_pointer().focus_ring(p.focus)
                .px_pad(6.0).py_pad(2.0).rounded(4.0).hover_bg(p.hover)
                .child(kui_ui::text_el(ui, fail_lbl).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        );

    kui_ui::div(ui)
        .w_full().max_w(554.0).min_h(512.0).p(16.0)
        .rounded(r).border_1().border_color(p.line).bg(p.panel)
        .flex_col().gap(10.0)
        .child(header)
        .child(list_el)
        .child(footer)
}
