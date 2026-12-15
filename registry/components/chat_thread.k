// ChatThread — Read a conversation and append a new message in sequence.
// Direct pure-K port of upstream KUI `registry/src/components/chat_thread.rs`
// and `apps/story/src/family_story/operations.rs` ("chat-thread").

namespace kui_chat_thread;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.editor;
import primitives.ops_surface;

struct Message {
    author: u8[..48] = [],
    time: u8[..32] = [],
    text: u8[..256] = [],
    own: bool = false,
    attachment: u8[..96] = [],
    reactions: i64 = 0,
}

enum ChatEventKind {
    None,
    Send,
    Attach,
    Download,
    React,
}

struct ChatEvent {
    kind: ChatEventKind = ChatEventKind.None,
    idx: i64 = -1,
    text: u8[..256] = [],
}

struct ChatThread {
    id_str: const u8[:],
    topic: u8[..96] = [],
    messages: Message[..64] = [],
    online: bool = true,
    typing: u8[..96] = [],
    previous_len: i64 = 0,
    composer: kui::Editor = kui::Editor { id: 0, .. },
}

fn msg(author: const u8[:], time: const u8[:], text: const u8[:], own: bool, attachment: const u8[:], reactions: i64) -> Message {
    var a: u8[..48] = [];
    let na = min(48, author.len);
    if na > 0 { a.append(author[0..na]); }
    var tm: u8[..32] = [];
    let ntm = min(32, time.len);
    if ntm > 0 { tm.append(time[0..ntm]); }
    var tx: u8[..256] = [];
    let ntx = min(256, text.len);
    if ntx > 0 { tx.append(text[0..ntx]); }
    var at: u8[..96] = [];
    let nat = min(96, attachment.len);
    if nat > 0 { at.append(attachment[0..nat]); }
    Message { author: a, time: tm, text: tx, own: own, attachment: at, reactions: reactions }
}

fn trim_ws(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    s[lo..hi]
}

fn is_blank(raw: const u8[:]) -> bool {
    trim_ws(raw).len == 0
}

fn presence_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "presence") }
fn attach_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "attach") }
fn send_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "send") }
fn like_id(id: const u8[:], idx: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "like"), idx) }
fn file_id(id: const u8[:], idx: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "file"), idx) }

fn new(id: const u8[:], topic: const u8[:], messages: const Message[:]) -> ChatThread {
    var top: u8[..96] = [];
    let nt = min(96, topic.len);
    if nt > 0 { top.append(topic[0..nt]); }
    var list: Message[..64] = [];
    let nm = min(messages.len, 64);
    list.resize(nm, Message {});
    var i: i64 = 0;
    while i < nm {
        list[i] = messages[i];
        i += 1;
    }
    ChatThread {
        id_str: id,
        topic: top,
        messages: list,
        online: true,
        typing: [],
        previous_len: messages.len,
        composer: kui::editor_new(str(id, "-composer"), kui::InputMode.Single, "Write a message…"),
    }
}

fn add_message(ct: ChatThread&, m: Message) {
    if ct.messages.len >= 64 { return; }
    let idx = ct.messages.len;
    ct.messages.resize(idx + 1, Message {});
    ct.messages[idx] = m;
}

fn set_typing(ct: ChatThread&, s: const u8[:]) {
    ct.typing.resize(0);
    let n = min(96, s.len);
    if n > 0 { ct.typing.append(s[0..n]); }
}

fn build_participants(messages: const Message[:]) -> u8[>..] {
    var seen_idx: i64[..32] = [];
    var out: u8[>..] = [];
    var i: i64 = 0;
    while i < messages.len {
        if !messages[i].own && messages[i].author.len > 0 {
            var dup = false;
            var j: i64 = 0;
            while j < seen_idx.len {
                if messages[seen_idx[j]].author == messages[i].author { dup = true; break; }
                j += 1;
            }
            if !dup && seen_idx.len < 32 {
                if seen_idx.len > 0 { out.append(", "); }
                out.append(messages[i].author);
                seen_idx.push(i);
            }
        }
        i += 1;
    }
    out
}

fn render_icon_btn(ui: kui_ui::Ui&, eid: u64, label: const u8[:], g: kui::Glyph, p: kui::Paint) -> kui_ui::El {
    kui::ops_action(ui, eid, label, false)
        .size(30.0)
        .child(kui::glyph_icon(ui, g, 16.0, p.secondary))
}

fn render(ct: ChatThread&, ui: kui_ui::Ui&) -> kui_ui::El, ChatEvent {
    let p = kui::paint_get();
    let r_md = kui::theme_global().tokens.radius.md;
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let root_eid = kui_ui::eid_hash(ct.id_str);
    let pres_eid = presence_id(ct.id_str);
    let att_eid = attach_id(ct.id_str);
    let snd_eid = send_id(ct.id_str);
    let log_eid = kui_ui::eid_child(root_eid, "messages");

    if ct.composer.id == 0 {
        ct.composer = kui::editor_new(str(ct.id_str, "-composer"), kui::InputMode.Single, "Write a message…");
    }
    ct.composer.placeholder = kui::tr(ui, "Write a message…", "输入消息…");

    var ev = ChatEvent {};

    if ui.was_clicked(pres_eid) {
        ct.online = !ct.online;
    }

    // Handle composer input cleanly (embedded Editor retains cursor & selection!)
    let ed_ev = ct.composer.handle_input(ui);
    let submitted = ed_ev == kui::EditEvent.Submitted;
    if ui.was_clicked(snd_eid) || submitted {
        let trimmed = trim_ws(ct.composer.text_value());
        if ct.online && trimmed.len > 0 {
            ev.kind = ChatEventKind.Send;
            let n = min(256, trimmed.len);
            ev.text.append(trimmed[0..n]);
            ct.composer.set_text("");
        }
    } else if ui.was_clicked(att_eid) {
        // Rust allows Attach even while offline (only send() checks online).
        ev.kind = ChatEventKind.Attach;
    }

    // Check reaction & download clicks
    var mi: i64 = 0;
    while mi < ct.messages.len {
        if ev.kind == ChatEventKind.None && ui.was_clicked(like_id(ct.id_str, mi)) {
            ev.kind = ChatEventKind.React;
            ev.idx = mi;
        }
        if ev.kind == ChatEventKind.None && ct.messages[mi].attachment.len > 0 && ui.was_clicked(file_id(ct.id_str, mi)) {
            ev.kind = ChatEventKind.Download;
            ev.idx = mi;
        }
        mi += 1;
    }

    // Auto-scroll to bottom when new own message arrives
    if ct.messages.len != ct.previous_len {
        let last_own = ct.messages.len > 0 && ct.messages[ct.messages.len - 1].own;
        let lst .= ui.state_of(log_eid);
        if last_own {
            lst.scroll_y = max(0.0, (ct.messages.len as f32) * 110.0);
        }
        ct.previous_len = ct.messages.len;
    }

    let panel_inner_w = max(140.0, min(522.0, max(1.0, ui.viewport_w - 16.0)) - 32.0);
    let bubble_max_w = max(120.0, panel_inner_w * 0.90);

    var log_el = kui_ui::div(ui)
        .id_u64(log_eid)
        .w_full()
        .max_h(300.0)
        .overflow_y_scroll()
        .flex_col()
        .gap(12.0);

    var i: i64 = 0;
    while i < ct.messages.len {
        let m = ct.messages[i];
        let same_author = i > 0 && ct.messages[i - 1].author == m.author;

        // Arrival animation (160ms fade + 4px rise, once per mounted message index)
        let arr_id = kui_ui::eid_index(kui_ui::eid_child(root_eid, "message-arrived"), i);
        var arr_t: f32 = 1.0;
        if !rm {
            let ast .= ui.state_of(arr_id);
            if !ast.initialized {
                ast.initialized = true;
                ast.clock.restart(false);
            }
            let elapsed, active = ast.clock.time(0.16, false);
            arr_t = kui_ui::clamp01(elapsed / 0.16);
            if active { ui.request_animation_frame(); }
        }

        var bubble_col = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(3.0)
            .relative()
            .top(4.0 * (1.0 - arr_t))
            .opacity(arr_t);
        if m.own {
            bubble_col = bubble_col.items_end();
        } else {
            bubble_col = bubble_col.items_start();
        }

        if !same_author {
            bubble_col = bubble_col.child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(kui::ops_title(ui, m.author))
                    .child(kui::ops_note(ui, m.time))
            );
        }

        bubble_col = bubble_col.child(
            kui_ui::div(ui)
                .max_w(bubble_max_w)
                .py_pad(7.0)
                .px_pad(10.0)
                .rounded(r_md)
                .bg(if m.own { p.bright } else { p.stage })
                .child(
                    kui_ui::text_el(ui, m.text)
                        .text_size(14.0)
                        .line_height(20.0)
                        .text_color(if m.own { p.inverse } else { p.ink })
                )
        );

        if m.attachment.len > 0 {
            let feid = file_id(ct.id_str, i);
            bubble_col = bubble_col.child(kui::ops_text_action(ui, feid, m.attachment, false));
        }

        let leid = like_id(ct.id_str, i);
        let cnt_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "reaction-count"), i);
        var cnt_s: u8[..24] = [];
        format(cnt_s, m.reactions);
        let like_btn = kui::ops_action(ui, leid, str("♡  ", cnt_s), false)
            .h(28.0)
            .px_pad(8.0)
            .gap(8.0)
            .child(kui::glyph_icon(ui, kui::Glyph.Heart, 13.0, p.secondary))
            .child(kui::ops_swap_label(ui, cnt_eid, cnt_s, 14.0, p.ink, 20.0));
        bubble_col = bubble_col.child(like_btn);

        log_el = log_el.child(bubble_col);
        i += 1;
    }

    let names = build_participants(ct.messages);
    let pres_lbl = if ct.online { kui::tr(ui, "Go offline", "离线") } else { kui::tr(ui, "Go online", "上线") };
    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(0.0)
                .child(kui::ops_title(ui, ct.topic))
                .child(kui::ops_note(ui, names))
        )
        .child(kui::ops_text_action(ui, pres_eid, pres_lbl, false));

    let comp_line = kui::input_line(
        ui,
        ct.composer,
        ct.composer.placeholder,
        14.0,
        34.0,
        p.ink,
        p.faint,
        p.hover,
    );
    let input_box = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .h(36.0)
        .px_pad(8.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_row()
        .items_center()
        .child(comp_line);

    let composer = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(render_icon_btn(ui, att_eid, kui::tr(ui, "Attach file", "附加文件"), kui::Glyph.Plus, p))
        .child(input_box)
        .child(render_icon_btn(ui, snd_eid, kui::tr(ui, "Send", "发送"), kui::Glyph.Send, p));

    var panel = kui_ui::div(ui)
        .id_u64(root_eid)
        .w_full()
        .max_w(522.0)
        .p(16.0)
        .rounded(r_md)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(12.0)
        .child(header)
        .child(kui::ops_divider(ui))
        .child(log_el);

    if ct.typing.len > 0 {
        panel = panel.child(kui::ops_note(ui, ct.typing));
    }

    panel = panel
        .child(kui::ops_divider(ui))
        .child(composer);

    return panel, ev;
}

struct DemoChatSlot {
    ct: ChatThread = ChatThread { id_str: "chat-thread", .. },
    reacted_mask: u64 = 0,
    info: u8[..96] = [],
}

var preview_states: DemoChatSlot[24] = [DemoChatSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let ds .= preview_states[slot];

    var dk: u8[..48] = [];
    format(dk, "demo:chat_thread:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        let seed_msgs: Message[3] = [
            msg(
                "Maya",
                "16:12",
                kui::tr(ui, "Yesterday’s export stopped at 10,000 rows. Is that expected?", "昨天的导出在一万行时停止了，这是预期的吗？"),
                false,
                "",
                0,
            ),
            msg(
                kui::tr(ui, "You", "你"),
                "16:20",
                kui::tr(ui, "I’ll check the export job with our backend team.", "我来和后端一起检查导出任务。"),
                true,
                "",
                0,
            ),
            msg(
                "Daniel",
                "09:18",
                kui::tr(ui, "Fixed. The export now streams every row.", "已修复，现在会流式导出所有记录。"),
                false,
                "export-check.csv",
                2,
            ),
        ];
        ds.ct = new("chat-thread", kui::tr(ui, "CSV export limit", "CSV 导出上限"), seed_msgs);
        ds.reacted_mask = 0;
        ds.info.resize(0);
    }

    let panel, ev = ds.ct.render(ui);
    if ev.kind == ChatEventKind.Send {
        ds.ct.add_message(msg(kui::tr(ui, "You", "你"), kui::tr(ui, "Now", "刚刚"), ev.text, true, "", 0));
    } else if ev.kind == ChatEventKind.Attach {
        ds.ct.add_message(msg(
            kui::tr(ui, "You", "你"),
            kui::tr(ui, "Now", "刚刚"),
            kui::tr(ui, "Attached the sample export.", "已添加样例导出。"),
            true,
            "revenue-sample.csv",
            0,
        ));
    } else if ev.kind == ChatEventKind.React && ev.idx >= 0 && ev.idx < ds.ct.messages.len {
        let bit: u64 = 1 << ((ev.idx & 63) as u64);
        if (ds.reacted_mask & bit) != 0 {
            ds.reacted_mask &= (0xffffffffffffffff - bit);
            ds.ct.messages[ev.idx].reactions = max(0, ds.ct.messages[ev.idx].reactions - 1);
        } else {
            ds.reacted_mask |= bit;
            ds.ct.messages[ev.idx].reactions += 1;
        }
    } else if ev.kind == ChatEventKind.Download && ev.idx >= 0 && ev.idx < ds.ct.messages.len {
        ds.info.resize(0);
        let att = ds.ct.messages[ev.idx].attachment;
        let n = min(96, att.len);
        if n > 0 { ds.info.append(att[0..n]); }
    }

    var wrap = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(8.0)
        .child(panel);
    if ds.info.len > 0 {
        wrap = wrap.child(kui::ops_note(ui, ds.info));
    }
    wrap
}
