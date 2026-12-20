// VoiceRecorder — Conversational voice-note thread with 6-phase recording state machine
// (Idle, Requesting, Recording, Review, Sending, Error), live waveform, seek slider, and retry.
// Source-to-source pure-K port of KUI `components/voice_recorder.rs` and `extra_story/audio.rs`.

namespace kui_voice_recorder;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum RecorderPhase {
    Idle,
    Requesting,
    Recording,
    Review,
    Sending,
    Error,
}

enum RecorderOperation {
    Start,
    Stop,
    Send,
}

enum RecorderEventKind {
    None,
    Start,
    Stop,
    Play,
    Seek,
    Send,
    Discard,
    Retry,
    PlayMessage,
}

struct VoiceMessage {
    id: const u8[:] = "",
    author: const u8[:] = "",
    meta: const u8[:] = "",
    duration: f32 = 6.0,
    outgoing: bool = false,
    bar_cnt: i64 = 24,
    bar_phase: f32 = 1.0,
}

struct State {
    id_str: const u8[:] = "kui-voice-recorder",
    contact_name: const u8[:] = "Megan Brooks",
    contact_subtitle: const u8[:] = "",
    phase: RecorderPhase = RecorderPhase.Idle,
    playing_message: i64 = -1,
    session_id: i64 = 0,
    request_id: i64 = 0,
    failed_op: RecorderOperation = RecorderOperation.Send,
    error_text: const u8[:] = "",
    host_controlled: bool = false,
    last_event: RecorderEventKind = RecorderEventKind.None,
    messages: VoiceMessage[>..] = [],
}

fn new(id: const u8[:] = "kui-voice-recorder") -> State {
    State {
        id_str: id,
        contact_name: "Megan Brooks",
        contact_subtitle: "",
        phase: RecorderPhase.Idle,
        playing_message: -1,
        session_id: 0,
        request_id: 0,
        failed_op: RecorderOperation.Send,
        error_text: "",
        host_controlled: false,
        last_event: RecorderEventKind.None,
        messages: [],
    }
}

fn phase_to_i64(ph: RecorderPhase) -> i64 {
    match ph {
        Idle => 0,
        Requesting => 1,
        Recording => 2,
        Review => 3,
        Sending => 4,
        Error => 5,
    }
}

fn phase_from_i64(v: i64) -> RecorderPhase {
    if v == 1 { return RecorderPhase.Requesting; }
    if v == 2 { return RecorderPhase.Recording; }
    if v == 3 { return RecorderPhase.Review; }
    if v == 4 { return RecorderPhase.Sending; }
    if v == 5 { return RecorderPhase.Error; }
    RecorderPhase.Idle
}

fn phase_height(ph: RecorderPhase) -> f32 {
    match ph {
        Review => 136.0,
        Sending => 118.0,
        Error => 164.0,
        _ => 60.0,
    }
}

// Pure helpers matching Rust voice_recorder unit tests
fn newest_peaks(peaks: const f32[:]) -> f32[>..] {
    var out: f32[>..] = [];
    let start: i64 = if peaks.len > 1000 { peaks.len - 1000 } else { 0 };
    var i: i64 = start;
    while i < peaks.len {
        out.push(peaks[i]);
        i += 1;
    }
    out
}

fn insert_unique(msgs: VoiceMessage[>..]&, m: VoiceMessage) -> bool {
    var i: i64 = 0;
    while i < msgs.len {
        if msgs[i].id == m.id { return false; }
        i += 1;
    }
    let n = msgs.len;
    msgs.resize(n + 1, VoiceMessage {});
    msgs[n] = m;
    true
}

fn remap_playing(old: const VoiceMessage[:], playing: i64, next: const VoiceMessage[:]) -> i64 {
    if playing < 0 || playing >= old.len { return -1; }
    let target_id = old[playing].id;
    var i: i64 = 0;
    while i < next.len {
        if next[i].id == target_id { return i; }
        i += 1;
    }
    -1
}

fn retry_phase(op: RecorderOperation) -> RecorderPhase {
    match op {
        Start => RecorderPhase.Requesting,
        Stop => RecorderPhase.Recording,
        Send => RecorderPhase.Sending,
    }
}

fn is_live_session(active: bool, cur_sess: i64, sess: i64) -> bool {
    active && cur_sess == sess
}

fn is_current_request(active: bool, cur_req: i64, req: i64) -> bool {
    active && cur_req == req
}

fn can_append_confirmation(sess_live: bool, req_cur: bool, cur_req: i64, req: i64, ph: RecorderPhase) -> bool {
    sess_live && req_cur && cur_req == req && ph == RecorderPhase.Sending
}

fn set_phase(st: State&, ph: RecorderPhase) {
    st.host_controlled = true;
    st.phase = ph;
}

fn format_mmss(secs: f32) -> u8[>..] {
    var out: u8[>..] = [];
    let v = if secs < 0.0 { 0 } else { secs as i64 };
    let m = v / 60;
    let rem = v % 60;
    if rem < 10 {
        format(out, m, ":0", rem);
    } else {
        format(out, m, ":", rem);
    }
    out
}

fn fill_r(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rect(x, y, w, h);
    pb.fill_into(dl, col);
}

fn fill_rr(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, r: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rounded_rect(x, y, w, h, r, r);
    pb.fill_into(dl, col);
}

fn render_contact_portrait(ui: kui_ui::Ui&, sz: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    fill_rr(dl, pb, 0.0, 0.0, sz, sz, sz * 0.5, kui_ui::rgb(0xdfcbb8));
    fill_rr(dl, pb, sz * 0.22, sz * 0.16, sz * 0.56, sz * 0.56, sz * 0.26, kui_ui::rgb(0x523728));
    fill_rr(dl, pb, sz * 0.14, sz * 0.68, sz * 0.72, sz * 0.42, sz * 0.24, kui_ui::rgb(0x3f5b52));
    fill_r(dl, pb, sz * 0.42, sz * 0.56, sz * 0.16, sz * 0.18, kui_ui::rgb(0xe8bc9c));
    fill_rr(dl, pb, sz * 0.30, sz * 0.24, sz * 0.40, sz * 0.42, sz * 0.20, kui_ui::rgb(0xf0c7a8));
    fill_rr(dl, pb, sz * 0.28, sz * 0.18, sz * 0.44, sz * 0.16, sz * 0.08, kui_ui::rgb(0x5a3d2c));
    fill_rr(dl, pb, sz * 0.39, sz * 0.43, sz * 0.05, sz * 0.05, sz * 0.025, kui_ui::rgb(0x2a201b));
    fill_rr(dl, pb, sz * 0.56, sz * 0.43, sz * 0.05, sz * 0.05, sz * 0.025, kui_ui::rgb(0x2a201b));
    fill_rr(dl, pb, sz * 0.44, sz * 0.54, sz * 0.12, sz * 0.03, sz * 0.015, kui_ui::rgb(0xb86f5c));
    kui_ui::canvas_el(ui, sz, sz, dl.vertices)
}

fn render_message_bars(
    ui: kui_ui::Ui&,
    count: i64,
    max_w: f32,
    phase: f32,
    is_playing: bool,
    play_frac: f32,
    col: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cap_n = min(36, max(8, min(count, (max_w / 5.0) as i64)));
    let w = (cap_n as f32) * 5.0;
    let h: f32 = 22.0;
    var i: i64 = 0;
    while i < cap_n {
        let fi = i as f32;
        let peak = kui_ui::clampf(
            0.1 + 0.66 * abs(sin(fi * 0.27 + phase)) * abs(cos(fi * 0.12)),
            0.12,
            1.0,
        );
        let bh = kui_ui::clampf(peak * h, 3.0, h);
        let alpha: f32 = if is_playing && (fi / cap_n) <= play_frac { 0.88 } else { 0.30 };
        fill_rr(dl, pb, fi * 5.0, (h - bh) * 0.5, 3.0, bh, 1.5, col.opacity(alpha));
        i += 1;
    }
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render_draft_waveform(ui: kui_ui::Ui&, w: f32, live: bool, t: f32, frac: f32, rm: bool, col: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let h: f32 = 28.0;
    let cnt = kui_ui::clampf(w / 5.0, 12.0, 52.0) as i64;
    let draft_peaks: f32[12] = [0.24, 0.42, 0.72, 0.54, 0.84, 0.36, 0.62, 0.48, 0.28, 0.66, 0.52, 0.34];
    var i: i64 = 0;
    while i < cnt {
        let fi = i as f32;
        let amp = if live && !rm {
            kui_ui::clampf(0.18 + 0.74 * abs(sin(fi * 0.45 + t * 5.4) * cos(fi * 0.19 - t * 2.1)), 0.14, 1.0)
        } else {
            draft_peaks[i % 12]
        };
        let bh = kui_ui::clampf(amp * h, 3.0, h);
        let alpha: f32 = if live { 0.28 } else if (fi / cnt) <= frac { 0.85 } else { 0.28 };
        fill_rr(dl, pb, fi * 5.0, (h - bh) * 0.5, 3.0, bh, 1.5, col.opacity(alpha));
        i += 1;
    }
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let sid = kui_ui::eid_hash(st.id_str);
    let rec_eid = kui_ui::eid_child(sid, "rec");
    let stop_eid = kui_ui::eid_child(sid, "stop");
    let discard_eid = kui_ui::eid_child(sid, "discard");
    let send_eid = kui_ui::eid_child(sid, "send");
    let rev_play_eid = kui_ui::eid_child(sid, "rev-play");
    let seek_eid = kui_ui::eid_child(sid, "seek");
    let aux_sid = kui_ui::eid_child(sid, "aux");
    let timer_sid = kui_ui::eid_child(sid, "timer");
    let msg_base = kui_ui::eid_child(sid, "msg");

    var clicked_msg: i64 = -1;
    var mi: i64 = 0;
    while mi < 8 {
        let meid = kui_ui::eid_index(msg_base, mi);
        if ui.was_clicked(meid) || ((ui.key_pressed_named("Return") || ui.key_pressed_named("Space")) && ui.is_focused(meid)) {
            clicked_msg = mi;
        }
        mi += 1;
    }

    let key_act = ui.key_pressed_named("Return") || ui.key_pressed_named("Space");
    let clicked_rec = ui.was_clicked(rec_eid) || (key_act && ui.is_focused(rec_eid));
    let clicked_stop = ui.was_clicked(stop_eid) || (key_act && ui.is_focused(stop_eid));
    let clicked_discard = ui.was_clicked(discard_eid) || (key_act && ui.is_focused(discard_eid)) || ui.key_pressed_named("Escape");
    let clicked_send = ui.was_clicked(send_eid) || (key_act && ui.is_focused(send_eid));
    let clicked_rev_play = ui.was_clicked(rev_play_eid) || (key_act && ui.is_focused(rev_play_eid));
    let clicked_seek = ui.was_clicked(seek_eid);
    let sb = ui.bounds_of(seek_eid);

    var phase_i: i64 = phase_to_i64(st.phase);
    var rec_secs: f32 = 6.0;
    var rev_pos: f32 = 0.0;
    var rev_playing = false;
    var playing_msg: i64 = -1;
    var msg_play_frac: f32 = 0.0;
    var sent_extra: i64 = 0;
    var stage_h: f32 = phase_height(st.phase);
    var live_t: f32 = 0.0;
    var needs_raf = false;
    var pending_focus_eid: u64 = 0;
    st.last_event = RecorderEventKind.None;

    var tm_age: f32 = 9999.0;
    {
        let tm .= ui.state_of(timer_sid);
        tm_age = tm.clock.age(false);
    }
    var tm_action: i64 = 0; // 1=restart, 2=stop

    {
        let r .= ui.state_of(sid);
        if !r.initialized {
            r.initialized = true;
            r.int_val = phase_to_i64(st.phase);
            r.float_val = 6.0;
            r.float_val2 = 0.0;
            r.bool_val = false;
            r.scroll_x = 0.0; // failed-once flag in demo
            r.scroll_y = 0.0; // extra sent count in demo
            r.primary_slide = kui_ui::slide_new(phase_height(st.phase));
        }

        if st.host_controlled {
            let wanted = phase_to_i64(st.phase);
            if r.int_val != wanted {
                r.int_val = wanted;
                r.primary_slide.duration(phase_height(st.phase), 0.42, rm);
                if wanted == 0 { pending_focus_eid = rec_eid; }
                else if wanted == 2 { pending_focus_eid = stop_eid; }
                else if wanted == 3 || wanted == 5 { pending_focus_eid = send_eid; }
            }
            if r.int_val == 0 && clicked_rec { st.last_event = RecorderEventKind.Start; }
            else if r.int_val == 2 && clicked_stop { st.last_event = RecorderEventKind.Stop; }
            else if (r.int_val == 2 || r.int_val == 3 || r.int_val == 5) && clicked_discard { st.last_event = RecorderEventKind.Discard; }
            else if r.int_val == 3 && clicked_send { st.last_event = RecorderEventKind.Send; }
            else if r.int_val == 5 && clicked_send { st.last_event = RecorderEventKind.Retry; }
            else if (r.int_val == 3 || r.int_val == 5) && clicked_rev_play { st.last_event = RecorderEventKind.Play; }
        } else {
            // 6-phase demo state machine: 0=Idle, 1=Requesting, 2=Recording, 3=Review, 4=Sending, 5=Error
            if r.int_val == 0 && clicked_rec {
                st.last_event = RecorderEventKind.Start;
                r.int_val = 1; // Requesting
                r.float_val = 0.0;
                r.float_val2 = 0.0;
                r.bool_val = false;
                r.scroll_x = 0.0;
                tm_action = 1;
                r.primary_slide.duration(60.0, 0.42, rm);
                needs_raf = true;
            } else if r.int_val == 1 {
                // Requesting microphone (180ms -> Recording)
                if clicked_discard {
                    st.last_event = RecorderEventKind.Discard;
                    r.int_val = 0;
                    tm_action = 2;
                    pending_focus_eid = rec_eid;
                } else if tm_age >= 0.18 {
                    r.int_val = 2; // Recording
                    tm_action = 2;
                    r.clock.restart(false);
                    r.primary_slide.duration(60.0, 0.42, rm);
                    pending_focus_eid = stop_eid;
                } else {
                    needs_raf = true;
                }
            } else if r.int_val == 2 {
                // Recording
                let el, _ = r.clock.time(120.0, false);
                r.float_val = el;
                live_t = el;
                if !rm { needs_raf = true; }
                if clicked_stop {
                    st.last_event = RecorderEventKind.Stop;
                    if r.float_val < 1.0 { r.float_val = 6.0; }
                    r.int_val = 3; // Review
                    r.float_val2 = 0.0;
                    r.bool_val = false;
                    r.primary_slide.duration(136.0, 0.42, rm);
                    pending_focus_eid = send_eid;
                } else if clicked_discard {
                    st.last_event = RecorderEventKind.Discard;
                    r.int_val = 0;
                    r.primary_slide.duration(60.0, 0.42, rm);
                    pending_focus_eid = rec_eid;
                }
            } else if r.int_val == 4 {
                // Sending (240ms -> Error first time, Idle + appended message on retry)
                if tm_age >= 0.24 {
                    tm_action = 2;
                    if r.scroll_x < 0.5 {
                        r.scroll_x = 1.0;
                        r.int_val = 5; // Error
                        r.primary_slide.duration(164.0, 0.42, rm);
                        pending_focus_eid = send_eid;
                    } else {
                        if r.scroll_y < 3.0 { r.scroll_y += 1.0; }
                        r.int_val = 0; // Idle
                        r.bool_val = false;
                        r.primary_slide.duration(60.0, 0.42, rm);
                        pending_focus_eid = rec_eid;
                    }
                } else {
                    needs_raf = true;
                }
            } else if r.int_val == 3 || r.int_val == 5 {
                // Review (3) or Error (5)
                if clicked_discard {
                    st.last_event = RecorderEventKind.Discard;
                    r.int_val = 0;
                    r.bool_val = false;
                    r.primary_slide.duration(60.0, 0.42, rm);
                    pending_focus_eid = rec_eid;
                } else if clicked_send {
                    st.last_event = if r.int_val == 5 { RecorderEventKind.Retry } else { RecorderEventKind.Send };
                    r.int_val = 4; // Sending
                    r.bool_val = false;
                    tm_action = 1;
                    r.primary_slide.duration(118.0, 0.42, rm);
                    needs_raf = true;
                } else {
                    if clicked_rev_play {
                        st.last_event = RecorderEventKind.Play;
                        r.bool_val = !r.bool_val;
                        if r.bool_val { r.clock2.restart(false); }
                    }
                    let seek_drag = ui.mouse_down_left && ui.mouse_down_in(sb);
                    if (clicked_seek || seek_drag) && sb.size.width > 1.0 {
                        let frac = kui_ui::clamp01((ui.mouse_pos.x - sb.origin.x) / sb.size.width);
                        r.float_val2 = frac * r.float_val;
                        r.bool_val = false;
                        st.last_event = RecorderEventKind.Seek;
                    }
                    // Seek keyboard nav: Left (-1s), Right (+1s), Home (0), End (seconds)
                    if ui.is_focused(seek_eid) {
                        var next_p: f32 = -1.0;
                        if ui.key_pressed_named("Left") { next_p = r.float_val2 - 1.0; }
                        else if ui.key_pressed_named("Right") { next_p = r.float_val2 + 1.0; }
                        else if ui.key_pressed_named("Home") { next_p = 0.0; }
                        else if ui.key_pressed_named("End") { next_p = r.float_val; }
                        if next_p >= -0.5 {
                            r.float_val2 = kui_ui::clampf(next_p, 0.0, r.float_val);
                            r.bool_val = false;
                            st.last_event = RecorderEventKind.Seek;
                        }
                    }
                    if r.bool_val {
                        let pel, running = r.clock2.time(r.float_val, false);
                        r.float_val2 = kui_ui::clampf(pel, 0.0, r.float_val);
                        if !running {
                            r.bool_val = false;
                            r.float_val2 = 0.0;
                        } else {
                            needs_raf = true;
                        }
                    }
                }
            }
        }

        let sh, sha = r.primary_slide.value(rm);
        stage_h = sh;
        if sha { needs_raf = true; }
        phase_i = r.int_val;
        rec_secs = r.float_val;
        rev_pos = r.float_val2;
        rev_playing = r.bool_val;
        sent_extra = r.scroll_y as i64;
    }
    if tm_action == 1 {
        let tm .= ui.state_of(timer_sid);
        tm.clock.restart(false);
    } else if tm_action == 2 {
        let tm .= ui.state_of(timer_sid);
        tm.clock.stop();
    }

    {
        let ar .= ui.state_of(aux_sid);
        if !ar.initialized {
            ar.initialized = true;
            ar.int_val = -1;
        }
        if clicked_msg >= 0 {
            st.last_event = RecorderEventKind.PlayMessage;
            if ar.int_val == clicked_msg {
                ar.int_val = -1;
            } else {
                ar.int_val = clicked_msg;
                ar.clock.restart(false);
            }
        }
        if ar.int_val >= 0 {
            let dur: f32 = if ar.int_val == 0 { 14.0 } else if ar.int_val == 2 { 9.0 } else { 6.0 };
            let mel, mrun = ar.clock.time(dur, false);
            msg_play_frac = kui_ui::clamp01(mel / dur);
            if !mrun {
                ar.int_val = -1;
                msg_play_frac = 0.0;
            } else {
                needs_raf = true;
            }
        }
        playing_msg = ar.int_val;
    }

    if pending_focus_eid != 0 {
        ui.set_focus(pending_focus_eid, true);
    }
    if needs_raf {
        ui.request_animation_frame();
    }

    st.playing_message = playing_msg;
    st.phase = phase_from_i64(phase_i);

    let card_w = min(416.0, max(240.0, ui.viewport_w - 32.0));
    let subtitle_str = if st.contact_subtitle.len > 0 {
        st.contact_subtitle
    } else {
        kui::tr(ui, "Porch renovation", "门廊翻修")
    };

    let contact_header = kui_ui::div(ui)
        .w_full()
        .pb(12.0)
        .border_b_1()
        .border_color(p.line)
        .flex()
        .items_center()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .size(36.0)
                .flex_none()
                .rounded_full()
                .overflow_hidden()
                .child(render_contact_portrait(ui, 36.0)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex()
                .flex_col()
                .child(kui_ui::div(ui).text_size(14.0).font_medium().text_color(p.ink).truncate().child(kui_ui::text_el(ui, st.contact_name)))
                .child(kui_ui::div(ui).text_size(12.0).text_color(p.faint).truncate().child(kui_ui::text_el(ui, subtitle_str))),
        );

    let total_msgs = if st.messages.len > 0 { st.messages.len } else { 3 + sent_extra };
    let max_bar_w = max(48.0, card_w - 178.0);
    var history = kui_ui::div(ui).w_full().flex().flex_col().gap(12.0);
    var i: i64 = 0;
    while i < total_msgs {
        let outgoing = if st.messages.len > 0 { st.messages[i].outgoing } else { i == 1 || i >= 3 };
        let dur: f32 = if st.messages.len > 0 {
            st.messages[i].duration
        } else if i == 0 { 14.0 } else if i == 2 { 9.0 } else { 6.0 };
        let bar_cnt: i64 = if st.messages.len > 0 {
            st.messages[i].bar_cnt
        } else if i == 0 { 32 } else if i == 1 { 22 } else if i == 2 { 26 } else { 22 };
        let bar_phase = if st.messages.len > 0 { st.messages[i].bar_phase } else { (i + 1) as f32 };
        let meta_txt = if st.messages.len > 0 {
            st.messages[i].meta
        } else if i == 0 {
            kui::tr(ui, "9:38 AM", "上午 9:38")
        } else if i == 1 {
            kui::tr(ui, "9:40 AM", "上午 9:40")
        } else if i == 2 {
            kui::tr(ui, "9:41 AM", "上午 9:41")
        } else {
            kui::tr(ui, "Just now", "刚刚")
        };
        let is_pl = playing_msg == i;
        let meid = kui_ui::eid_index(msg_base, i);
        let bubble_bg = if outgoing { p.ink } else { p.tray };
        let bubble_fg = if outgoing { p.inverse } else { p.ink };
        let btn_bg = if outgoing { p.inverse } else { p.ink };
        let btn_fg = if outgoing { p.ink } else { p.inverse };
        let dur_buf = format_mmss(dur);

        let bubble = kui_ui::div(ui)
            .h(44.0)
            .pl(6.0)
            .pr(14.0)
            .py_pad(6.0)
            .rounded_full()
            .bg(bubble_bg)
            .text_color(bubble_fg)
            .flex()
            .items_center()
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(meid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Play message", "播放语音"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .size(32.0)
                    .flex_none()
                    .rounded_full()
                    .bg(btn_bg)
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui::glyph_icon(ui, if is_pl { kui::Glyph.Pause } else { kui::Glyph.Play }, 14.0, btn_fg)),
            )
            .child(render_message_bars(ui, bar_cnt, max_bar_w, bar_phase, is_pl, msg_play_frac, bubble_fg))
            .child(
                kui_ui::div(ui)
                    .min_w(32.0)
                    .text_size(12.0)
                    .opacity(0.82)
                    .whitespace_nowrap()
                    .child(kui_ui::text_el(ui, dur_buf)),
            );

        var row_wrap = kui_ui::div(ui).w_full().flex().flex_col().gap(4.0);
        if outgoing {
            row_wrap = row_wrap.items_end().child(bubble);
        } else {
            row_wrap = row_wrap
                .relative()
                .pl(39.0)
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(0.0)
                        .top(8.0)
                        .size(28.0)
                        .rounded_full()
                        .overflow_hidden()
                        .child(render_contact_portrait(ui, 28.0)),
                )
                .child(bubble);
        }
        row_wrap = row_wrap.child(
            kui_ui::div(ui)
                .px_pad(6.0)
                .text_size(12.0)
                .line_height(16.0)
                .text_color(p.faint)
                .child(kui_ui::text_el(ui, meta_txt)),
        );
        history = history.child(row_wrap);
        i += 1;
    }

    var composer = kui_ui::div(ui)
        .w_full()
        .h(stage_h)
        .overflow_hidden()
        .border_t_1()
        .border_color(p.line)
        .pt(12.0)
        .flex()
        .flex_col()
        .gap(10.0);

    if phase_i == 0 {
        composer = composer.child(
            kui_ui::div(ui)
                .w_full()
                .h(48.0)
                .flex()
                .items_center()
                .gap(8.0)
                .child(kui_ui::div(ui).flex_1().text_size(14.0).text_color(p.faint).child(kui_ui::text_el(ui, kui::tr(ui, "Tap to record", "点击录音"))))
                .child(
                    kui_ui::div(ui)
                        .id_u64(rec_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Record", "录音"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(48.0)
                        .flex_none()
                        .rounded_full()
                        .bg(p.ink)
                        .flex()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui::glyph_icon(ui, kui::Glyph.Mic, 18.0, p.inverse)),
                ),
        );
    } else if phase_i == 1 {
        // Requesting phase
        composer = composer.child(
            kui_ui::div(ui)
                .w_full()
                .h(48.0)
                .flex()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .text_size(14.0)
                        .text_color(p.secondary)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Requesting microphone…", "正在请求麦克风权限…"))),
                ),
        );
    } else if phase_i == 2 {
        // Recording phase
        let live_wf_w = max(48.0, card_w - 220.0);
        let rec_buf = format_mmss(rec_secs);
        composer = composer.child(
            kui_ui::div(ui)
                .w_full()
                .h(48.0)
                .flex()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(discard_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Discard", "放弃"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(40.0)
                        .flex_none()
                        .rounded_full()
                        .bg(if ui.is_hovered(discard_eid) { p.tray } else { kgpui::transparent_black() })
                        .flex()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui::glyph_icon(ui, kui::Glyph.Trash, 16.0, if ui.is_hovered(discard_eid) { p.danger } else { p.secondary })),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .h(48.0)
                        .pl(14.0)
                        .pr(12.0)
                        .rounded(r_surf)
                        .bg(kui_ui::mix_color(p.tray, p.bright, 0.08))
                        .flex()
                        .items_center()
                        .gap(10.0)
                        .child(kui_ui::div(ui).size(8.0).flex_none().rounded_full().bg(p.danger))
                        .child(kui_ui::div(ui).text_size(14.0).text_color(p.ink).whitespace_nowrap().child(kui_ui::text_el(ui, rec_buf)))
                        .child(render_draft_waveform(ui, live_wf_w, true, live_t, 0.0, rm, p.ink)),
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(stop_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Stop", "停止"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(48.0)
                        .flex_none()
                        .rounded_full()
                        .bg(p.bright)
                        .flex()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui_ui::div(ui).size(14.0).rounded(2.0).bg(p.inverse)),
                ),
        );
    } else {
        // Review (3), Sending (4), Error (5)
        let is_sending = phase_i == 4;
        let is_error = phase_i == 5;
        let frac = if rec_secs > 0.01 { kui_ui::clamp01(rev_pos / rec_secs) } else { 0.0 };
        let rev_wf_w = max(60.0, card_w - 134.0);
        let seek_w = max(80.0, card_w - 28.0);
        let dur_buf = format_mmss(rec_secs);
        var pct_buf: u8[>..] = [];
        format(pct_buf, round(frac * 100.0) as i64, "%");

        composer = composer.child(
            kui_ui::div(ui)
                .w_full()
                .flex()
                .items_center()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(rev_play_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(if rev_playing { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Play", "播放") })
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(32.0)
                        .flex_none()
                        .rounded_full()
                        .bg(p.ink)
                        .flex()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui::glyph_icon(ui, if rev_playing { kui::Glyph.Pause } else { kui::Glyph.Play }, 16.0, p.inverse)),
                )
                .child(render_draft_waveform(ui, rev_wf_w, false, 0.0, frac, rm, p.ink))
                .child(kui_ui::div(ui).text_size(14.0).text_color(p.secondary).whitespace_nowrap().child(kui_ui::text_el(ui, dur_buf))),
        );

        if is_error {
            let err_str = if st.error_text.len > 0 {
                st.error_text
            } else {
                kui::tr(ui, "Sample send failed; your recording is preserved.", "样例发送失败，录音草稿已保留。")
            };
            composer = composer.child(
                kui_ui::div(ui)
                    .role(kgpui::Role.Alert)
                    .text_size(13.0)
                    .text_color(p.ink)
                    .child(kui_ui::text_el(ui, err_str)),
            );
        }

        composer = composer.child(
            kui_ui::div(ui)
                .id_u64(seek_eid)
                .role(kgpui::Role.Slider)
                .aria_label(kui::tr(ui, "Seek", "播放位置"))
                .aria_value(pct_buf)
                .aria_numeric_value(rev_pos)
                .aria_min_numeric_value(0.0)
                .aria_max_numeric_value(rec_secs)
                .aria_numeric_value_step(1.0)
                .tab_index(0)
                .focus_ring(p.focus)
                .w(seek_w)
                .h(20.0)
                .flex()
                .items_center()
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .w(seek_w)
                        .h(4.0)
                        .bg(p.line)
                        .child(kui_ui::div(ui).w(seek_w * frac).h(4.0).bg(p.ink)),
                ),
        );

        var actions = kui_ui::div(ui).w_full().flex().items_center().gap(8.0);
        if !is_sending {
            let send_lbl = if is_error { kui::tr(ui, "Retry", "重试") } else { kui::tr(ui, "Send", "发送") };
            actions = actions
                .child(
                    kui_ui::div(ui)
                        .id_u64(discard_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Discard", "放弃"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(40.0)
                        .rounded_full()
                        .bg(if ui.is_hovered(discard_eid) { p.tray } else { kgpui::transparent_black() })
                        .flex()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui::glyph_icon(ui, kui::Glyph.Trash, 16.0, if ui.is_hovered(discard_eid) { p.danger } else { p.secondary })),
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(send_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(send_lbl)
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(48.0)
                        .rounded_full()
                        .bg(if ui.is_hovered(send_eid) { kui::primary_hover(p, 0.12) } else { p.bright })
                        .flex()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui::glyph_icon(ui, kui::Glyph.Send, 18.0, p.inverse)),
                );
        } else {
            actions = actions.child(
                kui_ui::div(ui).text_size(14.0).text_color(p.secondary)
                    .child(kui_ui::text_el(ui, kui::tr(ui, "Sending…", "正在发送…")))
            );
        }
        composer = composer.child(actions);
    }

    let card = kui_ui::div(ui)
        .role(kgpui::Role.Group)
        .aria_label(st.contact_name)
        .w(card_w)
        .pt(14.0).px_pad(14.0).pb(12.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex()
        .flex_col()
        .gap(12.0)
        .child(contact_header)
        .child(history)
        .child(composer);

    kui_ui::div(ui)
        .w_full()
        .px_pad(16.0).py_pad(20.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex()
        .items_center()
        .justify_center()
        .child(card)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    var st = new("kui-voice-recorder-demo");
    render(st, ui)
}
