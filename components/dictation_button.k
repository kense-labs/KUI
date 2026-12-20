// DictationButton — Expandable voice dictation pill with Idle -> Requesting -> Listening
// (16-bar audio level meter & provisional transcript) -> Transcribing -> ConfirmInsert -> Error lifecycle.
// Direct pure-K port of upstream KUI `registry/src/components/dictation_button.rs`
// and `apps/story/src/extra_story/speech.rs` ("dictation-button").

namespace kui_dictation_button;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.path;
import engine.draw;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum DictationPhase {
    Idle,
    Requesting,
    Listening,
    Transcribing,
    ConfirmInsert,
    Error,
}

enum InsertionTarget {
    Original,
    Current,
}

enum DictationEvent {
    None,
    Start,
    Cancel,
    Finalize,
    InsertOriginal,
    InsertCurrent,
    Retry,
}

struct DictationButton {
    id_str: const u8[:] = "dictation-button",
    phase: DictationPhase = DictationPhase.Idle,
    interim_en: const u8[:] = "",
    interim_zh: const u8[:] = "",
    final_en: const u8[:] = "",
    final_zh: const u8[:] = "",
    error_en: const u8[:] = "",
    error_zh: const u8[:] = "",
    elapsed_secs: i64 = 0,
    level: f32 = 0.0,
    anchor_changed: bool = false,
    session_id: i64 = 0,
    session_active: bool = false,
    pending: bool = false,
    awaiting_final: bool = false,
    insertion_id: i64 = 0,
    insertion_pending: bool = false,
    last_event: DictationEvent = DictationEvent.None,
    last_insert_text: const u8[:] = "",
    last_insert_target: InsertionTarget = InsertionTarget.Original,
}

fn new(id: const u8[:] = "dictation-button") -> DictationButton {
    DictationButton {
        id_str: id,
        phase: DictationPhase.Idle,
        interim_en: "",
        interim_zh: "",
        final_en: "",
        final_zh: "",
        error_en: "",
        error_zh: "",
        elapsed_secs: 0,
        level: 0.0,
        anchor_changed: false,
        session_id: 0,
        session_active: false,
        pending: false,
        awaiting_final: false,
        insertion_id: 0,
        insertion_pending: false,
        last_event: DictationEvent.None,
        last_insert_text: "",
        last_insert_target: InsertionTarget.Original,
    }
}

// Pure guards matching Rust dictation_button unit tests
fn current_session(active: bool, cur_id: i64, id: i64) -> bool {
    active && cur_id == id
}

fn current_insertion(
    sess_active: bool,
    cur_sess: i64,
    sess: i64,
    ins_pending: bool,
    cur_ins: i64,
    ins: i64,
) -> bool {
    sess_active && cur_sess == sess && ins_pending && cur_ins == ins
}

fn final_is_pending(ph: DictationPhase, awaiting_final: bool, sess_active: bool) -> bool {
    ph == DictationPhase.Transcribing && awaiting_final && sess_active
}

fn phase_to_i64(ph: DictationPhase) -> i64 {
    match ph {
        .Idle => 0,
        .Requesting => 1,
        .Listening => 2,
        .Transcribing => 3,
        .ConfirmInsert => 4,
        .Error => 5,
    }
}

fn phase_from_i64(i: i64) -> DictationPhase {
    if i == 1 { return DictationPhase.Requesting; }
    if i == 2 { return DictationPhase.Listening; }
    if i == 3 { return DictationPhase.Transcribing; }
    if i == 4 { return DictationPhase.ConfirmInsert; }
    if i == 5 { return DictationPhase.Error; }
    DictationPhase.Idle
}

fn set_phase(db: DictationButton&, ph: DictationPhase) {
    db.phase = ph;
    db.session_active = ph != DictationPhase.Idle;
    if ph == DictationPhase.Idle {
        db.pending = false;
        db.awaiting_final = false;
        db.insertion_pending = false;
        db.anchor_changed = false;
    }
}

fn set_transcript(db: DictationButton&, final_en: const u8[:], interim_en: const u8[:], final_zh: const u8[:] = "", interim_zh: const u8[:] = "") {
    db.final_en = final_en;
    db.interim_en = interim_en;
    db.final_zh = if final_zh.len > 0 { final_zh } else { final_en };
    db.interim_zh = if interim_zh.len > 0 { interim_zh } else { interim_en };
}

fn set_level(db: DictationButton&, lvl: f32) {
    if lvl != lvl { db.level = 0.0; return; }
    db.level = kui_ui::clamp01(lvl);
}

fn set_error(db: DictationButton&, err_en: const u8[:], err_zh: const u8[:] = "") {
    db.error_en = err_en;
    db.error_zh = if err_zh.len > 0 { err_zh } else { err_en };
    db.phase = DictationPhase.Error;
    db.pending = false;
    db.awaiting_final = false;
    db.insertion_pending = false;
}

fn fmt_mmss(buf: u8[..16]&, secs: i64) {
    let s = max(0, secs);
    let mins = s / 60;
    let rem = s - mins * 60;
    if mins >= 10 { buf.push('0' + ((mins / 10) % 10) as u8); }
    buf.push('0' + (mins % 10) as u8);
    buf.push(':');
    buf.push('0' + ((rem / 10) % 10) as u8);
    buf.push('0' + (rem % 10) as u8);
}

fn level_meter_canvas(ui: kui_ui::Ui&, level: f32, elapsed_secs: i64, now: f64, rm: bool, color: kgpui::Hsla) -> kui_ui::El {
    // 16 rounded audio level bars matching Rust dictation_button.rs L497-499
    let w: f32 = 82.0;
    let h: f32 = 20.0;
    var dl = kui_ui::DrawList { .. };
    let phase_arg: f32 = if rm {
        elapsed_secs * 0.85
    } else {
        elapsed_secs * 0.85 + ((now as f32) * 2.4)
    };
    let eff_lvl = if level < 0.28 { 0.28 } else { kui_ui::clamp01(level) };
    var i: i64 = 0;
    while i < 16 {
        let fi = i as f32;
        let wave = abs(sin(fi * 1.37 + phase_arg)) * 0.65 + abs(cos(fi * 0.73)) * 0.35;
        let raw_h = 4.0 + wave * eff_lvl * 15.0;
        let bar_h = kui_ui::clampf(raw_h, 4.0, 19.0);
        let bx = 1.0 + fi * 5.0;
        let by = (h - bar_h) * 0.5;
        var pb = kui_ui::PathBuilder { .. };
        pb.add_rounded_rect(bx, by, 2.5, bar_h, 1.25, 1.25);
        pb.fill_into(dl, color);
        i += 1;
    }
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn trim_leading_space(s: const u8[:]) -> const u8[:] {
    var start: i64 = 0;
    while start < s.len && s[start] == ' ' {
        start += 1;
    }
    s[start..s.len]
}

fn render(db: DictationButton&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let root_id = kui_ui::eid_hash(db.id_str);
    let now = kui_ui::now_secs();

    let ph_i = phase_to_i64(db.phase);
    let target_w: f32 = if ph_i == 0 { 36.0 } else { 224.0 };
    var pill_w = target_w;
    var needs_raf = false;
    {
        let st .= ui.state_of(root_id);
        if !st.initialized {
            st.initialized = true;
            st.int_val = ph_i;
            st.primary_slide = kui_ui::slide_new(target_w);
        } else if st.int_val != ph_i {
            st.int_val = ph_i;
            st.primary_slide.duration(target_w, 0.24, rm);
        }
        let pos, active_s = st.primary_slide.value(rm);
        pill_w = pos;
        if active_s { needs_raf = true; }
    }
    if ph_i == 2 && !rm {
        needs_raf = true;
    }
    if needs_raf {
        ui.request_animation_frame();
    }

    db.last_event = DictationEvent.None;

    let start_id = kui_ui::eid_child(root_id, "start");
    let cancel_id = kui_ui::eid_child(root_id, "cancel");
    let fin_id = kui_ui::eid_child(root_id, "finalize");
    let orig_id = kui_ui::eid_child(root_id, "orig");
    let curr_id = kui_ui::eid_child(root_id, "curr");
    let retry_id = kui_ui::eid_child(root_id, "retry");

    let key_act = ui.key_pressed_named("Return") || ui.key_pressed_named("Space");
    // Escape cancels any non-Idle dictation phase!
    if ph_i != 0 && ui.key_pressed_named("Escape") {
        db.last_event = DictationEvent.Cancel;
    }

    var root = kui_ui::div(ui)
        .id_u64(root_id)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Dictation", "语音听写"))
        .flex().flex_col().gap(8.0).items_start();

    // Provisional transcript line (settled in p.ink + interim in p.secondary) in Listening / Transcribing / ConfirmInsert
    if ph_i == 2 || ph_i == 3 || ph_i == 4 {
        let settled_txt: const u8[:] = kui::tr(ui, db.final_en, db.final_zh);
        let interim_raw: const u8[:] = kui::tr(ui, db.interim_en, db.interim_zh);
        let interim_txt: const u8[:] = trim_leading_space(interim_raw);
        if settled_txt.len > 0 || interim_txt.len > 0 {
            var tr_row = kui_ui::div(ui)
                .flex().flex_wrap().items_center().gap(4.0)
                .text_size(13.0).line_height(19.0);
            if settled_txt.len > 0 {
                tr_row = tr_row.child(kui_ui::div(ui).text_color(p.ink).text(settled_txt));
            }
            if interim_txt.len > 0 {
                tr_row = tr_row.child(kui_ui::div(ui).text_color(p.secondary).text(interim_txt));
            }
            root = root.child(tr_row);
        }
    }

    if ph_i == 4 {
        root = root.child(
            kui_ui::div(ui)
                .text_size(12.0).line_height(17.0).text_color(p.secondary)
                .text(kui::tr(
                    ui,
                    "Insertion position changed. Choose where to insert.",
                    "插入位置已改变，请选择插入位置。",
                ))
        );
    }

    let err_txt = kui::tr(ui, db.error_en, db.error_zh);
    if (ph_i == 5 || ph_i == 4) && err_txt.len > 0 {
        root = root.child(
            kui_ui::div(ui)
                .role(kgpui::Role.Alert)
                .text_size(12.0).line_height(17.0).text_color(p.danger)
                .text(err_txt)
        );
    }

    var pill = kui_ui::div(ui)
        .w(pill_w).h(36.0).flex_none()
        .flex().items_center().justify_between()
        .overflow_hidden();

    if ph_i == 0 {
        if db.last_event == DictationEvent.None && (ui.was_clicked(start_id) || (key_act && ui.is_focused(start_id))) {
            db.last_event = DictationEvent.Start;
        }
        pill = pill.rounded_full().child(
            kui_ui::div(ui)
                .id_u64(start_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Start dictation", "开始听写"))
                .tab_index(0)
                .focus_ring(p.focus)
                .cursor_pointer()
                .w(36.0).h(36.0).flex_none().rounded_full()
                .bg(p.tray).hover_bg(p.hover).border_1().border_color(p.line)
                .flex().items_center().justify_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Mic, 16.0, p.ink))
        );
    } else if ph_i == 2 {
        if db.last_event == DictationEvent.None {
            if ui.was_clicked(cancel_id) || (key_act && ui.is_focused(cancel_id)) {
                db.last_event = DictationEvent.Cancel;
            } else if ui.was_clicked(fin_id) || (key_act && ui.is_focused(fin_id)) {
                db.last_event = DictationEvent.Finalize;
            }
        }
        var mmss: u8[..16] = [];
        fmt_mmss(mmss, db.elapsed_secs);
        pill = pill
            .rounded_full().bg(p.tray).border_1().border_color(p.line)
            .px_pad(4.0).gap(6.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(cancel_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Cancel dictation", "取消听写"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .w(28.0).h(28.0).flex_none().rounded_full()
                    .hover_bg(p.hover)
                    .flex().items_center().justify_center()
                    .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.secondary))
            )
            .child(level_meter_canvas(ui, db.level, db.elapsed_secs, now, rm, p.ink.opacity(0.84)))
            .child(
                kui_ui::div(ui)
                    .w(34.0).flex_none().text_center()
                    .text_size(12.0).font_mono().text_color(p.secondary)
                    .text(mmss)
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(fin_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Insert transcript", "插入听写文本"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .w(28.0).h(28.0).flex_none().rounded_full()
                    .bg(p.bright).hover_bg(kui::primary_hover(p, 0.12))
                    .flex().items_center().justify_center()
                    .child(kui::glyph_icon(ui, kui::Glyph.Check, 15.0, p.inverse))
            );
    } else if ph_i == 4 {
        if db.last_event == DictationEvent.None {
            if ui.was_clicked(orig_id) || (key_act && ui.is_focused(orig_id)) {
                db.last_event = DictationEvent.InsertOriginal;
                db.last_insert_target = InsertionTarget.Original;
            } else if ui.was_clicked(curr_id) || (key_act && ui.is_focused(curr_id)) {
                db.last_event = DictationEvent.InsertCurrent;
                db.last_insert_target = InsertionTarget.Current;
            }
        }
        pill = pill
            .rounded(r).bg(p.tray).border_1().border_color(p.line)
            .px_pad(3.0).gap(4.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(orig_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Insert at original position", "在原位置插入"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .flex_1().h(30.0).px_pad(8.0).rounded(r)
                    .hover_bg(p.hover)
                    .flex().items_center().justify_center()
                    .text_size(14.0).whitespace_nowrap().text_color(p.ink)
                    .text(kui::tr(ui, "Original", "原位置"))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(curr_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Insert at current position", "在当前位置插入"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .flex_1().h(30.0).px_pad(8.0).rounded(r)
                    .bg(p.bright).hover_bg(kui::primary_hover(p, 0.12))
                    .flex().items_center().justify_center()
                    .text_size(14.0).font_medium().whitespace_nowrap().text_color(p.inverse)
                    .text(kui::tr(ui, "Current", "当前位置"))
            );
    } else if ph_i == 5 {
        if db.last_event == DictationEvent.None && (ui.was_clicked(retry_id) || (key_act && ui.is_focused(retry_id))) {
            db.last_event = DictationEvent.Retry;
        }
        pill = pill
            .rounded(r).bg(p.tray).border_1().border_color(p.line)
            .child(
                kui_ui::div(ui)
                    .id_u64(retry_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Try again", "重试"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .w_full().h(36.0).px_pad(14.0).hover_bg(p.hover)
                    .flex().items_center().justify_center().gap(6.0)
                    .text_size(14.0).line_height(20.0).font_medium().text_color(p.ink)
                    .text(kui::tr(ui, "Try again", "重试"))
            );
    } else {
        let wait_lbl: const u8[:] = if ph_i == 1 {
            kui::tr(ui, "Starting…", "正在启动…")
        } else {
            kui::tr(ui, "Inserting…", "正在插入…")
        };
        pill = pill
            .rounded_full().bg(p.tray).border_1().border_color(p.line)
            .px_pad(12.0)
            .child(kui_ui::div(ui).text_size(14.0).text_color(p.secondary).text(wait_lbl));
    }

    root.child(pill)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let demo_id = kui_ui::eid_hash("dictation_demo_host");
    let mode_id = kui_ui::eid_child(demo_id, "draft_mode");
    let draft_id = kui_ui::eid_child(demo_id, "draft_text");
    let now = kui_ui::now_secs();
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    var ph_i: i64 = 2;
    var mic_blocked = false;
    var elapsed_s: i64 = 4;
    var anchor_changed = false;
    var cleared = false;

    let init_draft = kui::tr(ui, "Hi Priya — thanks for sending the notes.", "你好 Priya，感谢发来纪要。");
    {
        let st .= ui.state_of(demo_id);
        if !st.initialized {
            st.initialized = true;
            st.int_val = 2; // Story starts in Listening matching extra_story/speech.rs
            st.bool_val = false;
            st.clock.start_secs = now - 4.0;
            ui.write_text_state(draft_id, init_draft);
        }
        ph_i = st.int_val;
        mic_blocked = st.bool_val;
        if ph_i == 2 {
            let dt = floor(now - st.clock.start_secs) as i64;
            elapsed_s = 4 + (max(0, dt) % 56);
        }
    }
    {
        let ms .= ui.state_of(mode_id);
        if !ms.initialized {
            ms.initialized = true;
            ms.int_val = 0; // cleared flag
            ms.bool_val = false; // anchor_changed
        }
        cleared = ms.int_val != 0;
        anchor_changed = ms.bool_val;
    }

    var db = new("dictation_btn_demo");
    db.phase = phase_from_i64(ph_i);
    db.final_en = "A thoughtful interface";
    db.interim_en = " feels natural.";
    db.final_zh = "让界面更好用";
    db.interim_zh = "，自然顺手。";
    db.error_en = if ph_i == 5 { "Microphone is blocked in this sample." } else { "" };
    db.error_zh = if ph_i == 5 { "此样例中的麦克风权限已禁用。" } else { "" };
    db.elapsed_secs = elapsed_s;
    db.level = 0.68;
    db.anchor_changed = anchor_changed;
    db.session_active = ph_i != 0;

    let btn_el = render(db, ui);

    let move_id = kui_ui::eid_child(demo_id, "move_caret");
    let clear_id = kui_ui::eid_child(demo_id, "clear_draft");
    let allow_id = kui_ui::eid_child(demo_id, "mic_allow");
    let block_id = kui_ui::eid_child(demo_id, "mic_block");

    let move_clicked = ui.was_clicked(move_id);
    let clear_clicked = ui.was_clicked(clear_id);
    let allow_clicked = ui.was_clicked(allow_id);
    let block_clicked = ui.was_clicked(block_id);

    var next_ph = ph_i;
    var next_blocked = mic_blocked;
    var next_anchor = anchor_changed;
    var next_cleared = cleared;
    var reset_clock = false;

    if allow_clicked { next_blocked = false; }
    if block_clicked { next_blocked = true; }
    if move_clicked && ph_i == 2 { next_anchor = true; }
    if clear_clicked && ph_i == 0 {
        next_cleared = true;
        ui.write_text_state(draft_id, "");
    }

    let snippet = kui::tr(ui, "A thoughtful interface feels natural.", "让界面更好用，自然顺手。");
    let cur_draft = ui.read_text_state(draft_id, init_draft);

    match db.last_event {
        .Start => {
            if next_blocked { next_ph = 5; }
            else { next_ph = 2; next_anchor = false; reset_clock = true; }
        },
        .Retry => {
            if next_blocked { next_ph = 5; }
            else { next_ph = 2; next_anchor = false; reset_clock = true; }
        },
        .Cancel => {
            next_ph = 0;
            next_anchor = false;
        },
        .Finalize => {
            if next_anchor {
                next_ph = 4;
            } else {
                next_ph = 0;
                var next_buf: u8[>..] = [];
                if cur_draft.len > 0 && !next_cleared {
                    if zh { format(next_buf, cur_draft, snippet); }
                    else { format(next_buf, cur_draft, " ", snippet); }
                } else {
                    format(next_buf, snippet);
                }
                ui.write_text_state(draft_id, next_buf);
                next_cleared = false;
            }
        },
        .InsertOriginal => {
            next_ph = 0;
            next_anchor = false;
            var next_buf: u8[>..] = [];
            if cur_draft.len > 0 && !next_cleared {
                if zh { format(next_buf, cur_draft, snippet); }
                else { format(next_buf, cur_draft, " ", snippet); }
            } else {
                format(next_buf, snippet);
            }
            ui.write_text_state(draft_id, next_buf);
            next_cleared = false;
        },
        .InsertCurrent => {
            next_ph = 0;
            next_anchor = false;
            var next_buf: u8[>..] = [];
            if cur_draft.len > 0 && !next_cleared {
                if zh { format(next_buf, snippet, cur_draft); }
                else { format(next_buf, snippet, " ", cur_draft); }
            } else {
                format(next_buf, snippet);
            }
            ui.write_text_state(draft_id, next_buf);
            next_cleared = false;
        },
        .None => {},
    }

    {
        let st .= ui.state_of(demo_id);
        st.int_val = next_ph;
        st.bool_val = next_blocked;
        if reset_clock { st.clock.start_secs = now - 4.0; }
    }
    {
        let ms .= ui.state_of(mode_id);
        ms.int_val = if next_cleared { 1 } else { 0 };
        ms.bool_val = next_anchor;
    }

    let listening = ph_i == 2;
    let shortcut_hint: const u8[:] = if listening {
        kui::tr(ui, "Esc to cancel · ✓ to insert", "Esc 取消 · ✓ 插入")
    } else {
        kui::tr(ui, "Click mic to dictate", "点击麦克风开始听写")
    };

    let shown_draft_buf = ui.read_text_state(draft_id, init_draft);
    let is_placeholder = next_cleared || shown_draft_buf.len == 0;
    let placeholder_txt = kui::tr(ui, "Draft a reply to Priya", "起草给 Priya 的回复");

    let card_w = min(540.0, max(240.0, ui.viewport_w - 24.0));
    let card = kui_ui::div(ui)
        .w(card_w).max_w(540.0).p(16.0)
        .rounded(r).border_1().border_color(p.line).bg(p.panel)
        .flex().flex_col().gap(12.0)
        .child(
            kui_ui::div(ui)
                .w_full().pb(10.0).border_b_1().border_color(p.line)
                .flex().flex_wrap().items_center().justify_between().gap(8.0)
                .child(
                    kui_ui::div(ui).flex().items_center().gap(6.0)
                        .child(kui_ui::div(ui).text_size(13.0).text_color(p.faint).text(kui::tr(ui, "To", "收件人")))
                        .child(
                            kui_ui::div(ui)
                                .px_pad(8.0).py_pad(2.0).rounded_full().bg(p.tray)
                                .text_size(12.0).font_medium().text_color(p.ink)
                                .text("Priya Nair")
                        )
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none().whitespace_nowrap()
                        .text_size(12.0).text_color(p.faint)
                        .text(shortcut_hint)
                )
        )
        .child(
            kui_ui::div(ui)
                .w_full().min_h(46.0).px_pad(2.0)
                .text_size(14.0).line_height(21.0)
                .text_color(if is_placeholder { p.secondary } else { p.ink })
                .text(if is_placeholder { placeholder_txt } else { shown_draft_buf })
        )
        .child(
            kui_ui::div(ui)
                .w_full().pt(10.0).border_t_1().border_color(p.line)
                .flex().flex_wrap().items_end().justify_between().gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(move_id)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Move insertion position", "移动插入位置"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .cursor_pointer()
                        .h(32.0).px_pad(10.0).flex_none()
                        .flex().items_center().justify_center().gap(5.0)
                        .rounded(r)
                        .bg(if anchor_changed { p.hover } else { kgpui::transparent_black() })
                        .hover_bg(p.hover)
                        .text_size(12.5).whitespace_nowrap()
                        .text_color(if anchor_changed { p.ink } else { p.secondary })
                        .text(kui::tr(ui, "Move insertion position", "移动插入位置"))
                )
                .child(
                    kui_ui::div(ui).flex().items_end().gap(6.0)
                        .child(btn_el)
                        .child(
                            kui_ui::div(ui)
                                .id_u64(clear_id)
                                .role(kgpui::Role.Button)
                                .aria_label(kui::tr(ui, "Clear draft", "清空草稿"))
                                .tab_index(0)
                                .focus_ring(p.focus)
                                .cursor_pointer()
                                .w(32.0).h(32.0).flex_none().rounded(r)
                                .hover_bg(p.hover)
                                .flex().items_center().justify_center()
                                .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.secondary))
                        )
                )
        );

    let mic_toggle = kui_ui::div(ui)
        .role(kgpui::Role.RadioGroup)
        .aria_label(kui::tr(ui, "Microphone permission", "麦克风权限"))
        .flex().items_center().gap(4.0).p(3.0)
        .rounded_full().bg(p.panel).border_1().border_color(p.line)
        .child(
            kui_ui::div(ui)
                .id_u64(allow_id).role(kgpui::Role.RadioButton).checked(!mic_blocked).tab_index(0).focus_ring(p.focus).cursor_pointer()
                .aria_label(kui::tr(ui, "Mic allowed", "麦克风可用"))
                .h(30.0).px_pad(12.0).rounded_full().flex_none()
                .flex().items_center().justify_center()
                .bg(if !mic_blocked { p.tray } else { kgpui::transparent_black() })
                .text_size(12.5).whitespace_nowrap()
                .text_color(if !mic_blocked { p.ink } else { p.secondary })
                .text(kui::tr(ui, "Mic allowed", "麦克风可用"))
        )
        .child(
            kui_ui::div(ui)
                .id_u64(block_id).role(kgpui::Role.RadioButton).checked(mic_blocked).tab_index(0).focus_ring(p.focus).cursor_pointer()
                .aria_label(kui::tr(ui, "Mic blocked", "麦克风禁用"))
                .h(30.0).px_pad(12.0).rounded_full().flex_none()
                .flex().items_center().justify_center()
                .bg(if mic_blocked { p.tray } else { kgpui::transparent_black() })
                .text_size(12.5).whitespace_nowrap()
                .text_color(if mic_blocked { p.ink } else { p.secondary })
                .text(kui::tr(ui, "Mic blocked", "麦克风禁用"))
        );

    kui_ui::div(ui)
        .w_full().min_h(480.0).bg(p.stage).py_pad(20.0).px_pad(12.0)
        .flex().flex_col().items_center().justify_center().gap(14.0)
        .child(card)
        .child(mic_toggle)
}
