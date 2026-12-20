// CommentThread — Read, reply to and resolve a discussion in context.
// Direct 1:1 pure-K port of upstream KUI `registry/src/components/comment_thread.rs`
// and `apps/story/src/family_story/operations.rs` ("comment-thread").

namespace kui_comment_thread;

import std;
import math;
import kgpui;
import engine.color;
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

struct Comment {
    key: i64 = 0,
    parent: i64 = 0, // 0 = top-level
    author: u8[..64] = [],
    text: u8[..256] = [],
    age: u8[..32] = [],
    likes: i64 = 0,
    mine: bool = false,
}

fn make_comment(
    key: i64,
    parent: i64,
    author: const u8[:],
    text: const u8[:],
    age: const u8[:],
    likes: i64,
    mine: bool,
) -> Comment {
    var a: u8[..64] = [];
    a.append(author[0..min(author.len, 64)]);
    var t: u8[..256] = [];
    t.append(text[0..min(text.len, 256)]);
    var ag: u8[..32] = [];
    ag.append(age[0..min(age.len, 32)]);
    Comment { key: key, parent: parent, author: a, text: t, age: ag, likes: likes, mine: mine }
}

enum CommentEventKind {
    None,
    Post,
    Edit,
    Delete,
    Like,
    Resolve,
}

struct CommentEvent {
    kind: CommentEventKind = CommentEventKind.None,
    key: i64 = 0,
    parent: i64 = 0,
    resolved: bool = false,
    body: u8[..256] = [],
}

struct ReplyFold {
    key: i64 = 0,
    open_prev: bool = true,
    slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    height: f32 = 74.0,
}

struct CommentThread {
    id_str: const u8[:] = "comment-thread",
    subject: u8[..128] = [],
    comments: Comment[..64] = [],
    resolved: bool = false,
    reply_key: i64 = 0,
    editing_key: i64 = 0,
    hidden: i64[..64] = [],
    folds: ReplyFold[..64] = [],
    draft: kui::Editor = kui::Editor { id: 0, .. },
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr(ui: const kui_ui::Ui&, en: const u8[:], zh: const u8[:]) -> const u8[:] {
    if is_zh(ui) { zh } else { en }
}

fn new(id: const u8[:], subject: const u8[:], comments: const Comment[:]) -> CommentThread {
    var subj: u8[..128] = [];
    subj.append(subject[0..min(subject.len, 128)]);
    var draft_name: u8[..96] = [];
    draft_name.append(id[0..min(id.len, 80)]);
    draft_name.append(":draft");
    var ct = CommentThread {
        id_str: id,
        subject: subj,
        resolved: false,
        reply_key: 0,
        editing_key: 0,
        draft: kui::editor_new(draft_name, kui::InputMode.Single, "Write a comment…"),
        ..
    };
    let nc = min(comments.len, 64);
    ct.comments.resize(nc, Comment {});
    var i: i64 = 0;
    while i < nc {
        ct.comments[i] = comments[i];
        i += 1;
    }
    ct
}

fn trim_slice(raw: const u8[:]) -> const u8[:] {
    var s: i64 = 0;
    while s < raw.len && (raw[s] == 32 || raw[s] == 9 || raw[s] == 10 || raw[s] == 13) { s += 1; }
    var e = raw.len;
    while e > s && (raw[e - 1] == 32 || raw[e - 1] == 9 || raw[e - 1] == 10 || raw[e - 1] == 13) { e -= 1; }
    raw[s..e]
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var count: i64 = 0;
    var in_word = false;
    var i: i64 = 0;
    while i < name.len && count < 2 {
        let b = name[i];
        let ws = b == 32 || b == 9 || b == 10 || b == 13;
        if ws {
            in_word = false;
            i += 1;
        } else {
            var clen: i64 = 1;
            if b >= 0xF0 { clen = 4; }
            else if b >= 0xE0 { clen = 3; }
            else if b >= 0xC0 { clen = 2; }
            if i + clen > name.len { clen = name.len - i; }
            if !in_word {
                in_word = true;
                if out.len + clen <= 16 {
                    out.append(name[i..i + clen]);
                }
                count += 1;
            }
            i += clen;
        }
    }
    out
}

fn avatar_pill(ui: kui_ui::Ui&, author: const u8[:], idx: i64) -> kui_ui::El {
    let p = kui::paint_get();
    let hues: u32[5] = [0x8a65ac, 0x327982, 0xab6b49, 0x5f71a1, 0x997536];
    let col = kui_ui::rgb(hues[((idx % 5) + 5) % 5]);
    kui_ui::div(ui)
        .flex_none()
        .size(28.0)
        .rounded_full()
        .bg(col.opacity(0.18))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, utf8_initials(author)).text_size(10.0).text_color(p.ink))
}

fn ops_rect_badge(ui: kui_ui::Ui&, label: const u8[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    kui_ui::div(ui)
        .flex_none()
        .px_pad(6.0)
        .rounded(r)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .child(kui_ui::text_el(ui, label).text_size(11.0).text_color(p.ink).whitespace_nowrap())
}

fn is_hidden(ct: const CommentThread&, parent_key: i64) -> bool {
    var i: i64 = 0;
    while i < ct.hidden.len {
        if ct.hidden[i] == parent_key { return true; }
        i += 1;
    }
    false
}

fn toggle_hidden(ct: CommentThread&, parent_key: i64) {
    var i: i64 = 0;
    while i < ct.hidden.len {
        if ct.hidden[i] == parent_key {
            var j = i;
            while j + 1 < ct.hidden.len {
                ct.hidden[j] = ct.hidden[j + 1];
                j += 1;
            }
            ct.hidden.resize(ct.hidden.len - 1, 0);
            return;
        }
        i += 1;
    }
    if ct.hidden.len < 64 {
        let idx = ct.hidden.len;
        ct.hidden.resize(idx + 1, 0);
        ct.hidden[idx] = parent_key;
    }
}

fn fold_slot(ct: CommentThread&, key: i64, open_init: bool) -> i64 {
    var i: i64 = 0;
    while i < ct.folds.len {
        if ct.folds[i].key == key { return i; }
        i += 1;
    }
    if ct.folds.len >= 64 { return 63; }
    let idx = ct.folds.len;
    ct.folds.resize(idx + 1, ReplyFold {});
    var f = ReplyFold { key: key, open_prev: open_init, height: 74.0, .. };
    f.slide.reset(if open_init { 1.0 } else { 0.0 });
    ct.folds[idx] = f;
    idx
}

fn apply_event(ct: CommentThread&, ev: const CommentEvent&, ui: const kui_ui::Ui&, default_author: const u8[:] = "Emma") {
    match ev.kind {
        Post => {
            var max_k: i64 = 0;
            var i: i64 = 0;
            while i < ct.comments.len {
                if ct.comments[i].key > max_k { max_k = ct.comments[i].key; }
                i += 1;
            }
            if ct.comments.len < 64 {
                let idx = ct.comments.len;
                ct.comments.resize(idx + 1, Comment {});
                ct.comments[idx] = make_comment(max_k + 1, ev.parent, default_author, ev.body, tr(ui, "Now", "刚刚"), 0, true);
            }
        },
        Edit => {
            var i: i64 = 0;
            while i < ct.comments.len {
                if ct.comments[i].key == ev.key && ct.comments[i].mine {
                    ct.comments[i].text.resize(0);
                    ct.comments[i].text.append(ev.body);
                    break;
                }
                i += 1;
            }
        },
        Delete => {
            var kept: i64 = 0;
            var i: i64 = 0;
            while i < ct.comments.len {
                if ct.comments[i].key != ev.key && ct.comments[i].parent != ev.key {
                    if kept != i { ct.comments[kept] = ct.comments[i]; }
                    kept += 1;
                }
                i += 1;
            }
            ct.comments.resize(kept, Comment {});
        },
        Like => {
            var i: i64 = 0;
            while i < ct.comments.len {
                if ct.comments[i].key == ev.key {
                    ct.comments[i].likes += 1;
                    break;
                }
                i += 1;
            }
        },
        Resolve => {},
        None => {},
    }
}

fn resolve_btn_id(id_str: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id_str), "resolve") }
fn cancel_btn_id(id_str: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id_str), "cancel") }
fn send_btn_id(id_str: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id_str), "send") }
fn like_btn_id(id_str: const u8[:], key: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "like"), key) }
fn reply_btn_id(id_str: const u8[:], key: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "reply"), key) }
fn replies_btn_id(id_str: const u8[:], key: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "replies"), key) }
fn edit_btn_id(id_str: const u8[:], key: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "edit"), key) }
fn delete_btn_id(id_str: const u8[:], key: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "delete"), key) }
fn fold_shell_id(id_str: const u8[:], key: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "fold-shell"), key) }

fn render_inner(ct: CommentThread&, ui: kui_ui::Ui&, auto_apply: bool) -> kui_ui::El, CommentEvent {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let r_surf = kui::surface_radius();
    let radius_md = kui::theme_global().tokens.radius.md;

    let root_eid = kui_ui::eid_hash(ct.id_str);
    let thread_eid = kui_ui::eid_child(root_eid, "thread");
    let resolve_eid = resolve_btn_id(ct.id_str);
    let cancel_eid = cancel_btn_id(ct.id_str);
    let send_eid = send_btn_id(ct.id_str);
    let inner_base = kui_ui::eid_child(root_eid, "comment-inner");

    var emitted = CommentEvent {};

    // 1. Handle interactions BEFORE rendering header & list (zero 1-frame state lag).
    if ui.was_clicked(resolve_eid) {
        ct.resolved = !ct.resolved;
        emitted = CommentEvent { kind: CommentEventKind.Resolve, resolved: ct.resolved, .. };
    }
    if ui.was_clicked(cancel_eid) {
        ct.reply_key = 0;
        ct.editing_key = 0;
        kui::set_text(ct.draft, "");
    }

    var ci: i64 = 0;
    while ci < ct.comments.len {
        let k = ct.comments[ci].key;
        let mine = ct.comments[ci].mine;
        if ui.was_clicked(like_btn_id(ct.id_str, k)) {
            emitted = CommentEvent { kind: CommentEventKind.Like, key: k, .. };
        }
        if !ct.resolved && ui.was_clicked(reply_btn_id(ct.id_str, k)) {
            ct.editing_key = 0;
            ct.reply_key = k;
            ui.set_focus(ct.draft.id, false);
        }
        if ui.was_clicked(replies_btn_id(ct.id_str, k)) {
            toggle_hidden(ct, k);
        }
        if mine && !ct.resolved && ui.was_clicked(edit_btn_id(ct.id_str, k)) {
            ct.editing_key = k;
            ct.reply_key = 0;
            kui::set_text(ct.draft, ct.comments[ci].text);
            ui.set_focus(ct.draft.id, false);
        }
        if mine && !ct.resolved && ui.was_clicked(delete_btn_id(ct.id_str, k)) {
            if ct.editing_key == k { ct.editing_key = 0; }
            if ct.reply_key == k { ct.reply_key = 0; }
            emitted = CommentEvent { kind: CommentEventKind.Delete, key: k, .. };
        }
        ci += 1;
    }

    // 2. Process composer input (preserving cursor & selection cleanly across frames!)
    let ph = tr(ui, "Write a comment…", "写一条评论…");
    ct.draft.placeholder = ph;
    var ed_ev = kui::EditEvent.None;
    if !ct.resolved {
        ed_ev = kui::edit_input(ct.draft, ui);
    }
    let submitted = match ed_ev { Submitted => true, _ => false };
    if !ct.resolved && (ui.was_clicked(send_eid) || submitted) {
        let trimmed = trim_slice(kui::text_value(ct.draft));
        if trimmed.len > 0 {
            var body_buf: u8[..256] = [];
            body_buf.append(trimmed[0..min(trimmed.len, 256)]);
            if ct.editing_key > 0 {
                let ek = ct.editing_key;
                ct.editing_key = 0;
                emitted = CommentEvent { kind: CommentEventKind.Edit, key: ek, body: body_buf, .. };
            } else {
                let pk = ct.reply_key;
                ct.reply_key = 0;
                emitted = CommentEvent { kind: CommentEventKind.Post, parent: pk, body: body_buf, .. };
            }
            kui::set_text(ct.draft, "");
        }
    }

    if emitted.kind != CommentEventKind.None {
        if auto_apply {
            apply_event(ct, emitted, ui);
        } else {
            ui.request_animation_frame();
        }
    }

    // 3. Build thread list with smooth ReplyFold (unclips overflow_hidden once settled!)
    var list_el = kui_ui::div(ui)
        .id_u64(thread_eid)
        .w_full()
        .min_w(0.0)
        .max_h(380.0)
        .overflow_y_scroll()
        .flex_col()
        .gap(8.0);

    var i: i64 = 0;
    while i < ct.comments.len {
        let c = ct.comments[i];
        let k = c.key;
        let is_open = c.parent == 0 || !is_hidden(ct, c.parent);
        let fidx = fold_slot(ct, k, is_open);
        let target: f32 = if is_open { 1.0 } else { 0.0 };
        if ct.folds[fidx].open_prev != is_open {
            ct.folds[fidx].open_prev = is_open;
            ct.folds[fidx].slide.duration(target, 0.24, rm);
        }
        let amt_raw, moving = ct.folds[fidx].slide.value(rm);
        let amt = kui_ui::clamp01(amt_raw);
        if moving { ui.request_animation_frame(); }

        let inner_id = kui_ui::eid_index(inner_base, k);
        let mh = ui.bounds_of(inner_id).size.height;
        if mh > 0.5 { ct.folds[fidx].height = mh; }
        let fold_h = ct.folds[fidx].height;

        if !is_open && amt <= 0.001 {
            i += 1;
            continue;
        }

        var has_replies = false;
        var j: i64 = 0;
        while j < ct.comments.len {
            if ct.comments[j].parent == k {
                has_replies = true;
                break;
            }
            j += 1;
        }
        let replies_hidden = is_hidden(ct, k);

        var like_txt: u8[..32] = [];
        format(like_txt, "♡ ", c.likes);

        var acts = kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(8.0)
            .child(kui::ops_text_action(ui, like_btn_id(ct.id_str, k), like_txt, false));

        if !ct.resolved {
            acts = acts.child(kui::ops_text_action(ui, reply_btn_id(ct.id_str, k), tr(ui, "Reply", "回复"), false));
        }

        if has_replies {
            let tog_lbl = if replies_hidden {
                tr(ui, "Show replies", "展开回复")
            } else {
                tr(ui, "Hide replies", "收起回复")
            };
            acts = acts.child(kui::ops_text_action(ui, replies_btn_id(ct.id_str, k), tog_lbl, false));
        }

        if c.mine && !ct.resolved {
            acts = acts
                .child(
                    kui::ops_action(ui, edit_btn_id(ct.id_str, k), tr(ui, "Edit", "编辑"), false)
                        .size(30.0)
                        .child(kui::glyph_icon(ui, kui::Glyph.Edit, 16.0, p.secondary))
                )
                .child(
                    kui::ops_action(ui, delete_btn_id(ct.id_str, k), tr(ui, "Delete", "删除"), false)
                        .size(30.0)
                        .child(kui::glyph_icon(ui, kui::Glyph.Trash, 16.0, p.secondary))
                );
        }

        var row_col = kui_ui::div(ui)
            .w_full()
            .min_w(0.0)
            .flex_col()
            .gap(3.0);
        if c.parent > 0 {
            row_col = row_col.pl(8.0).border_l_1().border_color(p.line);
        }
        row_col = row_col
            .child(
                kui_ui::div(ui)
                    .min_w(0.0)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(avatar_pill(ui, c.author, i))
                    .child(kui::ops_title(ui, c.author))
                    .child(kui::ops_note(ui, c.age))
            )
            .child(kui_ui::text_el(ui, c.text).min_w(0.0).text_size(14.0).line_height(20.0).text_color(p.ink))
            .child(acts);

        let wrapped_row = kui_ui::div(ui)
            .id_u64(inner_id)
            .w_full()
            .min_w(0.0)
            .when(c.parent > 0) { it.pl(22.0) }
            .child(row_col);

        let shell = kui_ui::div(ui)
            .id_u64(fold_shell_id(ct.id_str, k))
            .mt(-8.0 * (1.0 - amt))
            .w_full()
            .flex_none()
            .when(amt < 0.999) { it.h(fold_h * amt).overflow_hidden() }
            .opacity(amt)
            .child(wrapped_row);

        list_el = list_el.child(shell);
        i += 1;
    }

    var cnt_str: u8[..24] = [];
    format(cnt_str, ct.comments.len);
    let res_lbl = if ct.resolved { tr(ui, "Reopen", "重新打开") } else { tr(ui, "Resolve", "标为已解决") };

    let header = kui_ui::div(ui)
        .w_full()
        .min_w(0.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui::ops_title(ui, ct.subject).flex_1())
        .child(ops_rect_badge(ui, cnt_str))
        .child(kui::ops_text_action(ui, resolve_eid, res_lbl, false));

    var panel = kui_ui::div(ui)
        .id_u64(root_eid)
        .w_full()
        .max_w(522.0)
        .p(16.0)
        .rounded(radius_md)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(12.0)
        .child(header)
        .child(kui::ops_divider(ui))
        .child(list_el);

    if !ct.resolved {
        if ct.reply_key > 0 || ct.editing_key > 0 {
            panel = panel.child(
                kui_ui::div(ui).flex_row().items_center()
                    .child(kui::ops_text_action(ui, cancel_eid, tr(ui, "Cancel reply or edit", "取消回复或编辑"), false))
            );
        }
        let ed_el = kui::input_line(
            ui,
            ct.draft,
            ph,
            14.0,
            20.0,
            p.ink,
            p.secondary,
            p.focus.opacity(0.25),
        );
        let input_box = kui_ui::div(ui)
            .flex_1()
            .min_w(0.0)
            .h(36.0)
            .px_pad(8.0)
            .rounded(r_surf)
            .border_1()
            .border_color(p.line)
            .bg(p.panel)
            .flex_row()
            .items_center()
            .child(ed_el);
        panel = panel.child(
            kui_ui::div(ui)
                .w_full()
                .min_w(0.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(input_box)
                .child(kui::ops_text_action(ui, send_eid, tr(ui, "Send", "发送"), true))
        );
    }

    return panel, emitted;
}

fn render(ct: CommentThread&, ui: kui_ui::Ui&) -> kui_ui::El, CommentEvent {
    render_inner(ct, ui, false)
}

// ---------------------------------------------------------------------------
// Story / Showcase Demo (matches KUI apps/story/src/family_story/operations.rs)
// ---------------------------------------------------------------------------

var preview_states: CommentThread[24] = [CommentThread {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    var dk: u8[..48] = [];
    format(dk, "demo:comment_thread:s", slot);
    let reset = kui_ui::begin_demo(ui, dk, true);
    let ct .= preview_states[slot];
    if reset {
        var init_comments: Comment[>..] = [];
        init_comments.resize(4, Comment {});
        init_comments[0] = make_comment(
            1, 0, "Jasmine",
            tr(ui, "Can the headline fit on one line on mobile?", "标题能在移动端放进一行吗？"),
            "1h", 2, false,
        );
        init_comments[1] = make_comment(
            2, 1, "Emma",
            tr(ui, "Yes. The shorter version is in the draft.", "可以，草稿里已有较短的版本。"),
            "1h", 0, true,
        );
        init_comments[2] = make_comment(
            3, 1, "Marcus",
            tr(ui, "That reads better at small sizes.", "这个在小尺寸下更易读。"),
            "1h", 0, false,
        );
        init_comments[3] = make_comment(
            4, 0, "Daniel",
            tr(ui, "I’ll update the social image after approval.", "批准后我会更新分享图片。"),
            "1h", 0, false,
        );
        ct = new("comment-thread", tr(ui, "Hero headline", "首页标题"), init_comments);
    }

    let panel, _ = render_inner(ct, ui, true);
    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(panel)
}
