// SpeechPlayer — AI read-aloud controller with model attribution mark, zero-shift
// word-synced highlight, continuous scrubbing seek bar, speed cycle (1x / 1.5x / 2x),
// and keyboard-accessible voice selector menu.
// Direct pure-K port of upstream KUI `registry/src/components/speech_player.rs`
// and `apps/story/src/extra_story/speech.rs` ("speech-player").

namespace kui_speech_player;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;

enum SpeechPhase {
    Idle,
    Preparing,
    Playing,
    Paused,
    Finished,
    Error,
}

enum SpeechEvent {
    None,
    Start,
    Pause,
    Resume,
    Retry,
    Stop,
    Seek,
    Speed,
    Voice,
}

struct SpeechVoice {
    id: const u8[:] = "",
    label_en: const u8[:] = "",
    label_zh: const u8[:] = "",
}

struct SpeechPlayer {
    id_str: const u8[:] = "speech-player",
    label_en: const u8[:] = "Sample read aloud",
    label_zh: const u8[:] = "样例朗读",
    model: const u8[:] = "",
    show_transport: bool = false,
    phase: SpeechPhase = SpeechPhase.Idle,
    position: f32 = 0.0,
    duration: f32 = 0.0,
    speed: f32 = 1.0,
    voice_idx: i64 = 0,
    voice_menu: bool = false,
    fail_next: bool = false,
    pending: bool = false,
    session_id: i64 = 0,
    operation_id: i64 = 0,
    error_en: const u8[:] = "Sample speech request failed. Try again.",
    error_zh: const u8[:] = "样例朗读请求失败，请重试。",
    last_event: SpeechEvent = SpeechEvent.None,
    last_seek: f32 = 0.0,
    last_speed: f32 = 1.0,
}

fn new(id: const u8[:] = "speech-player") -> SpeechPlayer {
    SpeechPlayer {
        id_str: id,
        label_en: "Sample read aloud",
        label_zh: "样例朗读",
        model: "",
        show_transport: false,
        phase: SpeechPhase.Idle,
        position: 0.0,
        duration: 0.0,
        speed: 1.0,
        voice_idx: 0,
        voice_menu: false,
        fail_next: false,
        pending: false,
        session_id: 0,
        operation_id: 0,
        error_en: "Sample speech request failed. Try again.",
        error_zh: "样例朗读请求失败，请重试。",
        last_event: SpeechEvent.None,
        last_seek: 0.0,
        last_speed: 1.0,
    }
}

// Pure guards matching Rust speech_player unit tests
fn blocked_by_pending(pending: bool, ev: SpeechEvent) -> bool {
    pending && ev != SpeechEvent.Stop
}

fn is_live_session(active: bool, cur_sess: i64, sess: i64) -> bool {
    active && cur_sess == sess
}

fn seek_at(bounds_x: f32, bounds_w: f32, x: f32, duration: f32) -> f32 {
    if duration <= 0.0 { return 0.0; }
    let ratio = kui_ui::clamp01((x - bounds_x) / max(1.0, bounds_w));
    ratio * duration
}

fn is_current_operation(active: bool, cur_sess: i64, sess: i64, cur_op: i64, op: i64) -> bool {
    active && cur_sess == sess && cur_op == op
}

fn phase_to_i64(ph: SpeechPhase) -> i64 {
    match ph {
        .Idle => 0,
        .Preparing => 1,
        .Playing => 2,
        .Paused => 3,
        .Finished => 4,
        .Error => 5,
    }
}

fn phase_from_i64(i: i64) -> SpeechPhase {
    if i == 1 { return SpeechPhase.Preparing; }
    if i == 2 { return SpeechPhase.Playing; }
    if i == 3 { return SpeechPhase.Paused; }
    if i == 4 { return SpeechPhase.Finished; }
    if i == 5 { return SpeechPhase.Error; }
    SpeechPhase.Idle
}

fn clamp01(v: f32) -> f32 {
    kui_ui::clamp01(v)
}

fn fmt_mmss(buf: u8[..16]&, secs_f: f32) {
    let s = floor(max(0.0, secs_f)) as i64;
    let m = s / 60;
    let r = s - m * 60;
    if m >= 10 { buf.push('0' + ((m / 10) % 10) as u8); }
    buf.push('0' + (m % 10) as u8);
    buf.push(':');
    buf.push('0' + ((r / 10) % 10) as u8);
    buf.push('0' + (r % 10) as u8);
}

fn voice_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 1 { return kui::tr(ui, "Leo", "小乐"); }
    kui::tr(ui, "Ava", "小安")
}

fn speed_label(speed_idx: i64) -> const u8[:] {
    if speed_idx == 1 { return "1.5×"; }
    if speed_idx == 2 { return "2×"; }
    "1×"
}

fn speed_value(speed_idx: i64) -> f32 {
    if speed_idx == 1 { return 1.5; }
    if speed_idx == 2 { return 2.0; }
    1.0
}

fn en_word_at(i: i64) -> const u8[:] {
    if i == 0 { return "Your"; }
    if i == 1 { return "flight"; }
    if i == 2 { return "to"; }
    if i == 3 { return "Lisbon"; }
    if i == 4 { return "leaves"; }
    if i == 5 { return "Thursday"; }
    if i == 6 { return "at"; }
    if i == 7 { return "7:40"; }
    if i == 8 { return "from"; }
    if i == 9 { return "Zurich,"; }
    if i == 10 { return "gate"; }
    if i == 11 { return "A54."; }
    if i == 12 { return "Check-in"; }
    if i == 13 { return "closes"; }
    if i == 14 { return "40"; }
    if i == 15 { return "minutes"; }
    if i == 16 { return "before"; }
    if i == 17 { return "departure,"; }
    if i == 18 { return "so"; }
    if i == 19 { return "plan"; }
    if i == 20 { return "to"; }
    if i == 21 { return "reach"; }
    if i == 22 { return "the"; }
    if i == 23 { return "airport"; }
    if i == 24 { return "by"; }
    if i == 25 { return "6:15."; }
    if i == 26 { return "Lisbon"; }
    if i == 27 { return "looks"; }
    if i == 28 { return "warm,"; }
    if i == 29 { return "with"; }
    if i == 30 { return "a"; }
    if i == 31 { return "light"; }
    if i == 32 { return "breeze"; }
    if i == 33 { return "off"; }
    if i == 34 { return "the"; }
    if i == 35 { return "river."; }
    if i == 36 { return "Your"; }
    if i == 37 { return "hotel"; }
    if i == 38 { return "holds"; }
    if i == 39 { return "the"; }
    if i == 40 { return "room"; }
    if i == 41 { return "until"; }
    "midnight."
}

fn zh_chunk_at(i: i64) -> const u8[:] {
    if i == 0 { return "您飞往"; }
    if i == 1 { return "里斯本的"; }
    if i == 2 { return "航班将于"; }
    if i == 3 { return "周四 7:40 "; }
    if i == 4 { return "从苏黎世"; }
    if i == 5 { return "起飞，"; }
    if i == 6 { return "登机口 A54。"; }
    if i == 7 { return "值机在"; }
    if i == 8 { return "起飞前"; }
    if i == 9 { return "40 分钟"; }
    if i == 10 { return "结束，"; }
    if i == 11 { return "建议 6:15 "; }
    if i == 12 { return "到机场。"; }
    if i == 13 { return "里斯本"; }
    if i == 14 { return "天气温暖，"; }
    if i == 15 { return "河边有"; }
    if i == 16 { return "微风。"; }
    if i == 17 { return "酒店将为您"; }
    if i == 18 { return "保留房间"; }
    "至午夜。"
}

fn render(sp: SpeechPlayer&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let root_id = kui_ui::eid_hash(sp.id_str);
    let aux_id = kui_ui::eid_child(root_id, "aux");
    let seek_id = kui_ui::eid_child(root_id, "seek");
    let flow_id = kui_ui::eid_child(root_id, "wflow");
    let mark_id = kui_ui::eid_child(root_id, "wmark");
    let prep_id = kui_ui::eid_child(root_id, "prep");
    let play_id = kui_ui::eid_child(root_id, "play");
    let speed_id = kui_ui::eid_child(root_id, "speed");
    let voice_id = kui_ui::eid_child(root_id, "voice");
    let stop_id = kui_ui::eid_child(root_id, "stop");
    let read_id = kui_ui::eid_child(root_id, "read");
    let menu_id = kui_ui::eid_child(root_id, "vmenu");
    let now = kui_ui::now_secs();

    var ph_i = phase_to_i64(sp.phase);
    var pos = sp.position;
    var dur = sp.duration;
    var menu_open = sp.voice_menu;
    var speed_idx: i64 = 0;
    var voice_idx = sp.voice_idx;
    var fail_next = sp.fail_next;
    var menu_idx: i64 = 0;
    var show_bar = sp.show_transport;
    var exp_t: f32 = if show_bar || ph_i != 0 { 1.0 } else { 0.0 };
    var needs_raf = false;
    var pending_focus_eid: u64 = 0;
    sp.last_event = SpeechEvent.None;

    {
        let aux .= ui.state_of(aux_id);
        if !aux.initialized {
            aux.initialized = true;
            aux.int_val = 0;
            aux.bool_val = sp.fail_next;
            aux.float_val = if sp.show_transport { 1.0 } else { 0.0 };
            aux.float_val2 = 0.0; // menu_idx
            aux.primary_slide = kui_ui::slide_new(if sp.show_transport || ph_i != 0 { 1.0 } else { 0.0 });
        }
        speed_idx = aux.int_val % 8;
        voice_idx = aux.int_val / 8;
        fail_next = aux.bool_val;
        show_bar = aux.float_val > 0.5;
        menu_idx = aux.float_val2 as i64;
    }
    let cur_speed = speed_value(speed_idx);
    let eff_dur = if dur > 0.0 { dur } else { 22.0 };

    // Preparing timer (260ms) + playback clock tick
    var prep_age: f32 = 9999.0;
    {
        let pr .= ui.state_of(prep_id);
        prep_age = pr.clock.age(false);
    }
    var stop_prep_clock = false;
    var clear_fail_next = false;
    {
        let st .= ui.state_of(root_id);
        if !st.initialized {
            st.initialized = true;
            st.int_val = ph_i;
            st.float_val = sp.position;
            st.bool_val = false;
            st.clock.start_secs = now;
        } else {
            ph_i = st.int_val;
            menu_open = st.bool_val;
            let dt = now - st.clock.start_secs;
            st.clock.start_secs = now;

            if ph_i == 1 {
                // Preparing phase (260ms -> Playing or Error)
                if prep_age >= 0.26 {
                    stop_prep_clock = true;
                    if fail_next {
                        st.int_val = 5; // Error
                        ph_i = 5;
                        fail_next = false;
                        clear_fail_next = true;
                    } else {
                        st.int_val = 2; // Playing
                        ph_i = 2;
                    }
                } else {
                    needs_raf = true;
                }
            } else if ph_i == 2 {
                if dt > 0.0 {
                    let capped = if dt > 0.15 { 0.15 } else { dt };
                    var np = st.float_val + (capped * cur_speed) as f32;
                    if np >= eff_dur {
                        np = eff_dur;
                        st.int_val = 4; // Finished
                        ph_i = 4;
                    }
                    st.float_val = np;
                }
                // Always request animation frames while playing so clock & highlight advance!
                needs_raf = true;
            }
            pos = st.float_val;
        }
    }
    if stop_prep_clock {
        let pr .= ui.state_of(prep_id);
        pr.clock.stop();
    }
    if clear_fail_next {
        let aux .= ui.state_of(aux_id);
        aux.bool_val = false;
    }

    // Read continuous seek drag state
    let seek_b = ui.bounds_of(seek_id);
    let seek_hover = ui.is_hovered(seek_id);
    var seek_dragging = false;
    var seek_preview: f32 = -1.0;
    var committed_seek: f32 = -1.0;
    {
        let sk .= ui.state_of(seek_id);
        if !sk.bool_val && ph_i != 1 && ui.mouse_down_in(seek_b) && seek_b.size.width > 1.0 {
            sk.bool_val = true;
            sk.float_val = seek_at(seek_b.origin.x, seek_b.size.width, ui.mouse_pos.x, eff_dur);
        }
        if sk.bool_val {
            seek_dragging = true;
            var released = !ui.mouse_down_left;
            var ei: i64 = 0;
            while ei < ui.events.len {
                let uev = ui.events[ei];
                if uev.kind == kui_ui::UiEventKind.MouseMove && seek_b.size.width > 1.0 {
                    sk.float_val = seek_at(seek_b.origin.x, seek_b.size.width, uev.x, eff_dur);
                } else if uev.kind == kui_ui::UiEventKind.MouseUp {
                    released = true;
                }
                ei += 1;
            }
            seek_preview = sk.float_val;
            if released {
                sk.bool_val = false;
                seek_dragging = false;
                committed_seek = sk.float_val;
            }
        }
    }

    let key_act = ui.key_pressed_named("Return") || ui.key_pressed_named("Space");
    let read_clicked = ui.was_clicked(read_id) || (key_act && ui.is_focused(read_id));
    let play_clicked = ui.was_clicked(play_id) || (key_act && ui.is_focused(play_id));
    let speed_clicked = ui.was_clicked(speed_id) || (key_act && ui.is_focused(speed_id));
    let voice_clicked = ui.was_clicked(voice_id) || (key_act && ui.is_focused(voice_id));
    let stop_clicked = ui.was_clicked(stop_id) || (key_act && ui.is_focused(stop_id));

    // Seek slider keyboard nav (Left -5s, Right +5s, Home 0, End duration)
    if ui.is_focused(seek_id) && ph_i != 1 {
        if ui.key_pressed_named("Left") { committed_seek = max(0.0, pos - 5.0); }
        else if ui.key_pressed_named("Right") { committed_seek = min(eff_dur, pos + 5.0); }
        else if ui.key_pressed_named("Home") { committed_seek = 0.0; }
        else if ui.key_pressed_named("End") { committed_seek = eff_dur; }
    }

    // Voice menu keyboard nav (Up/Down/Return/Space/Escape)
    var clicked_voice_opt: i64 = -1;
    var vi_k: i64 = 0;
    while vi_k < 2 {
        let oid = kui_ui::eid_index(kui_ui::eid_child(root_id, "vopt"), vi_k);
        if ui.was_clicked(oid) { clicked_voice_opt = vi_k; }
        vi_k += 1;
    }
    var close_menu_esc = false;
    if menu_open {
        if ui.key_pressed_named("Escape") {
            close_menu_esc = true;
            pending_focus_eid = voice_id;
        } else if ui.key_pressed_named("Down") {
            menu_idx = (menu_idx + 1) % 2;
            pending_focus_eid = kui_ui::eid_index(kui_ui::eid_child(root_id, "vopt"), menu_idx);
        } else if ui.key_pressed_named("Up") {
            menu_idx = (menu_idx + 1) % 2;
            pending_focus_eid = kui_ui::eid_index(kui_ui::eid_child(root_id, "vopt"), menu_idx);
        } else if key_act {
            let opt0 = kui_ui::eid_index(kui_ui::eid_child(root_id, "vopt"), 0);
            let opt1 = kui_ui::eid_index(kui_ui::eid_child(root_id, "vopt"), 1);
            if ui.is_focused(opt0) { clicked_voice_opt = 0; pending_focus_eid = voice_id; }
            else if ui.is_focused(opt1) { clicked_voice_opt = 1; pending_focus_eid = voice_id; }
            else if ui.is_focused(menu_id) { clicked_voice_opt = menu_idx; pending_focus_eid = voice_id; }
        }
    }

    // Word clicks
    let word_cnt: i64 = if zh { 20 } else { 43 };
    var clicked_word: i64 = -1;
    var wi: i64 = 0;
    while wi < word_cnt {
        let wid = kui_ui::eid_index(kui_ui::eid_child(root_id, "word"), wi);
        if ui.was_clicked(wid) { clicked_word = wi; }
        wi += 1;
    }

    // Apply interactions
    var next_ph = ph_i;
    var next_pos = pos;
    var next_menu = menu_open;
    var next_speed = speed_idx;
    var next_voice = voice_idx;
    var next_show = show_bar;
    let is_pending = ph_i == 1;

    if stop_clicked {
        // Stop is ALWAYS allowed even while Preparing!
        next_ph = 0;
        next_pos = 0.0;
        next_menu = false;
        sp.last_event = SpeechEvent.Stop;
        let pr .= ui.state_of(prep_id);
        pr.clock.stop();
    } else if !is_pending {
        if read_clicked || play_clicked {
            next_show = true;
            if ph_i == 2 {
                next_ph = 3; // Pause
                sp.last_event = SpeechEvent.Pause;
            } else if ph_i == 3 {
                next_ph = 2; // Resume
                sp.last_event = SpeechEvent.Resume;
                needs_raf = true;
            } else {
                // Start / Retry -> Preparing (260ms) -> Playing or Error
                if ph_i == 4 || pos >= eff_dur - 0.1 { next_pos = 0.0; }
                next_ph = 1; // Preparing
                sp.last_event = if ph_i == 5 { SpeechEvent.Retry } else { SpeechEvent.Start };
                let pr .= ui.state_of(prep_id);
                pr.clock.restart(false);
                needs_raf = true;
            }
        }
        if speed_clicked {
            next_speed = (speed_idx + 1) % 3;
            sp.last_event = SpeechEvent.Speed;
            sp.last_speed = speed_value(next_speed);
        }
        if voice_clicked {
            next_menu = !menu_open;
            if next_menu {
                menu_idx = voice_idx;
                pending_focus_eid = kui_ui::eid_index(kui_ui::eid_child(root_id, "vopt"), menu_idx);
            }
        }
        if close_menu_esc {
            next_menu = false;
        }
        if clicked_voice_opt >= 0 {
            next_voice = clicked_voice_opt;
            next_menu = false;
            sp.last_event = SpeechEvent.Voice;
        }
        if committed_seek >= 0.0 {
            next_pos = committed_seek;
            if next_ph == 0 || next_ph == 4 { next_ph = 2; }
            sp.last_event = SpeechEvent.Seek;
            sp.last_seek = committed_seek;
            next_show = true;
        }
        if clicked_word >= 0 {
            let wpos = ((clicked_word as f32) / word_cnt) * eff_dur;
            next_pos = wpos;
            if next_ph == 0 || next_ph == 4 { next_ph = 2; }
            sp.last_event = SpeechEvent.Seek;
            sp.last_seek = wpos;
            next_show = true;
        }
    }

    // Persist state & sample transport reveal slide
    {
        let st .= ui.state_of(root_id);
        st.int_val = next_ph;
        st.float_val = next_pos;
        st.bool_val = next_menu;
        st.clock.start_secs = now;
    }
    {
        let aux .= ui.state_of(aux_id);
        aux.int_val = next_speed + 8 * next_voice;
        aux.float_val = if next_show { 1.0 } else { 0.0 };
        aux.float_val2 = menu_idx;
        let want_exp: f32 = if next_show || next_ph != 0 { 1.0 } else { 0.0 };
        aux.primary_slide.duration(want_exp, 0.22, rm);
        let ev, ea = aux.primary_slide.value(rm);
        exp_t = kui_ui::clamp01(ev);
        if ea { needs_raf = true; }
    }

    ph_i = next_ph;
    pos = next_pos;
    menu_open = next_menu;
    speed_idx = next_speed;
    voice_idx = next_voice;
    show_bar = next_show;

    sp.phase = phase_from_i64(ph_i);
    sp.position = pos;
    sp.duration = eff_dur;
    sp.speed = speed_value(speed_idx);
    sp.voice_idx = voice_idx;
    sp.voice_menu = menu_open;
    sp.show_transport = show_bar;
    sp.pending = ph_i == 1;

    let shown_pos = if seek_preview >= 0.0 { seek_preview } else { pos };
    let ratio = if eff_dur > 0.0 { clamp01(shown_pos / eff_dur) } else { 0.0 };
    let active_word = min(word_cnt - 1, max(0, floor(ratio * word_cnt) as i64));
    let show_hl = ph_i == 2 || ph_i == 3 || ph_i == 4;

    // Gliding word highlight pill behind words (zero layout shift!)
    let flow_b = ui.bounds_of(flow_id);
    let active_wid = kui_ui::eid_index(kui_ui::eid_child(root_id, "word"), active_word);
    let word_b = ui.bounds_of(active_wid);
    var mark_x: f32 = 0.0;
    var mark_y: f32 = 0.0;
    var mark_w: f32 = 0.0;
    var mark_h: f32 = 0.0;
    var has_mark = false;
    if show_hl && flow_b.size.width > 1.0 && word_b.size.width > 1.0 {
        let tx = word_b.origin.x - flow_b.origin.x;
        let ty = word_b.origin.y - flow_b.origin.y;
        let tw = word_b.size.width;
        let th = word_b.size.height;
        let mk .= ui.state_of(mark_id);
        let dur_m = kui_ui::clampf(0.15 / sp.speed, 0.05, 0.30);
        if !mk.initialized || abs(mk.float_val - ty) > 0.5 {
            mk.initialized = true;
            mk.float_val = ty;
            mk.float_val2 = th;
            mk.primary_slide.reset(tx);
            mk.secondary_slide.reset(tw);
        } else {
            mk.primary_slide.duration(tx, dur_m, rm);
            mk.secondary_slide.duration(tw, dur_m, rm);
            mk.float_val = ty;
            mk.float_val2 = th;
        }
        let mx, mxa = mk.primary_slide.value(rm);
        let mw, mwa = mk.secondary_slide.value(rm);
        mark_x = mx;
        mark_y = ty;
        mark_w = mw;
        mark_h = th;
        has_mark = true;
        if mxa || mwa { needs_raf = true; }
    }

    if pending_focus_eid != 0 {
        ui.set_focus(pending_focus_eid, true);
    }
    if needs_raf {
        ui.request_animation_frame();
    }

    // Build word flow (uniform padding & weight -> ZERO reflow jitter!)
    var words_flow = kui_ui::div(ui)
        .id_u64(flow_id)
        .relative()
        .w_full().flex().flex_wrap().items_center().gap(2.0);
    if has_mark {
        words_flow = words_flow.child(
            kui_ui::div(ui)
                .absolute()
                .left(mark_x).top(mark_y).w(mark_w).h(mark_h)
                .rounded(7.0)
                .bg(p.bright.opacity(0.18))
        );
    }
    var i: i64 = 0;
    while i < word_cnt {
        let wid = kui_ui::eid_index(kui_ui::eid_child(root_id, "word"), i);
        let is_cur = show_hl && i == active_word;
        let is_hov = ui.is_hovered(wid);
        let tok: const u8[:] = if zh { zh_chunk_at(i) } else { en_word_at(i) };
        let fg_col = if is_cur || is_hov { p.ink } else { p.secondary };
        var wel = kui_ui::div(ui)
            .id_u64(wid)
            .cursor_pointer()
            .px_pad(2.0)
            .rounded(7.0)
            .text_size(14.0).line_height(26.0)
            .text_color(fg_col)
            .text(tok);
        if is_cur && !has_mark {
            wel = wel.bg(p.bright.opacity(0.18));
        }
        words_flow = words_flow.child(wel);
        i += 1;
    }

    // Card header (only when model is non-empty, matching Rust)
    let card_w = min(522.0, max(240.0, ui.viewport_w - 24.0));
    var card = kui_ui::div(ui)
        .id_u64(root_id)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, sp.label_en, sp.label_zh))
        .w(card_w).max_w(522.0)
        .pt(16.0).px_pad(16.0).pb(12.0)
        .rounded(r).border_1().border_color(p.line).bg(p.panel)
        .flex().flex_col().gap(12.0);

    if sp.model.len > 0 {
        let bm, _ = kui::infer_app_brand(sp.model);
        card = card.child(
            kui_ui::div(ui)
                .w_full().flex().items_center().gap(8.0)
                .child(kui::brand_mark_el(ui, bm, 16.0, p.secondary))
                .child(kui_ui::div(ui).text_size(14.0).font_medium().text_color(p.ink).text(sp.model))
        );
    }

    card = card.child(words_flow);

    if ph_i == 5 {
        card = card.child(
            kui_ui::div(ui)
                .role(kgpui::Role.Alert)
                .text_size(12.5).text_color(p.danger)
                .text(kui::tr(ui, sp.error_en, sp.error_zh))
        );
    }

    // Compact "Read aloud" button when Idle && !show_transport, else full transport bar
    if ph_i == 0 && !show_bar {
        let read_lbl = kui::tr(ui, "Read aloud", "朗读");
        card = card.child(
            kui_ui::div(ui).w_full().flex().items_center()
                .child(
                    kui_ui::div(ui)
                        .id_u64(read_id)
                        .role(kgpui::Role.Button)
                        .aria_label(read_lbl)
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .h(32.0).px_pad(10.0).rounded(r).hover_bg(p.tray)
                        .flex().items_center().gap(6.0).cursor_pointer()
                        .text_size(13.5).font_medium().text_color(p.ink)
                        .child(kui::glyph_icon(ui, kui::Glyph.Play, 14.0, p.ink))
                        .child(kui_ui::text_el(ui, read_lbl))
                )
        );
    } else {
        var mmss_buf: u8[..16] = [];
        fmt_mmss(mmss_buf, shown_pos);
        var pct_buf: u8[>..] = [];
        format(pct_buf, round(ratio * 100.0) as i64, "%");

        let is_prep = ph_i == 1;
        let play_lbl = if is_prep {
            kui::tr(ui, "Preparing…", "准备中…")
        } else if ph_i == 2 {
            kui::tr(ui, "Pause", "暂停")
        } else {
            kui::tr(ui, "Play", "播放")
        };

        let track_h: f32 = if seek_hover || seek_dragging { 6.0 } else { 4.0 };
        var seek_track = kui_ui::div(ui)
            .relative()
            .w_full()
            .h(track_h)
            .rounded(2.0)
            .bg(p.ink.opacity(0.12))
            .child(
                kui_ui::div(ui)
                    .w_pct(ratio)
                    .h_full()
                    .rounded(2.0)
                    .bg(p.bright)
            );
        if seek_hover || seek_dragging {
            let thumb_left = max(0.0, seek_b.size.width * ratio - 6.0);
            seek_track = seek_track.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(-3.0)
                    .left(thumb_left)
                    .size(12.0)
                    .rounded_full()
                    .bg(p.bright)
                    .border_2()
                    .border_color(p.panel)
            );
        }

        let transport = kui_ui::div(ui)
            .w_full().min_h(32.0).flex().items_center().gap(2.0)
            .opacity(0.8 + 0.2 * exp_t)
            .child(
                kui_ui::div(ui)
                    .id_u64(play_id)
                    .role(kgpui::Role.Button)
                    .aria_label(play_lbl)
                    .disabled(is_prep)
                    .tab_index(if is_prep { -1 } else { 0 })
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .size(32.0).flex_none().rounded_full()
                    .bg(p.bright).hover_bg(kui::primary_hover(p, 0.12))
                    .opacity(if is_prep { 0.50 } else { 1.0 })
                    .flex().items_center().justify_center()
                    .child(kui::glyph_icon(
                        ui,
                        if ph_i == 2 { kui::Glyph.Pause } else { kui::Glyph.Play },
                        15.0,
                        p.inverse,
                    ))
            )
            .child(
                kui_ui::div(ui)
                    .min_w(29.0).ml(10.0).flex_none()
                    .text_size(12.0).line_height(16.0).text_color(p.faint)
                    .text(mmss_buf)
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(seek_id)
                    .role(kgpui::Role.Slider)
                    .aria_label(kui::tr(ui, "Speech progress", "朗读进度"))
                    .aria_value(pct_buf)
                    .aria_numeric_value(shown_pos)
                    .aria_min_numeric_value(0.0)
                    .aria_max_numeric_value(eff_dur)
                    .aria_numeric_value_step(5.0)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .relative().flex_1().min_w(40.0).h(24.0).ml(6.0).mr(6.0).rounded(6.0)
                    .flex().items_center().cursor_pointer()
                    .child(seek_track)
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(speed_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Playback speed", "播放速度"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .min_w(36.0).h(32.0).px_pad(6.0).flex_none()
                    .rounded(r).hover_bg(p.tray)
                    .flex().items_center().justify_center()
                    .text_size(12.0).font_mono().font_medium().text_color(p.secondary)
                    .text(speed_label(speed_idx))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(voice_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Voice", "人声"))
                    .expanded(menu_open)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .h(32.0).px_pad(8.0).flex_none()
                    .rounded(r)
                    .bg(if menu_open { p.tray } else { kgpui::transparent_black() })
                    .hover_bg(p.tray)
                    .flex().items_center().justify_center().gap(4.0)
                    .text_size(13.0).whitespace_nowrap()
                    .text_color(if menu_open { p.ink } else { p.secondary })
                    .text(voice_label(ui, voice_idx))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(stop_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Stop", "停止"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .size(32.0).flex_none().rounded(r)
                    .hover_bg(p.tray)
                    .flex().items_center().justify_center()
                    .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.secondary))
            );

        card = card.child(transport);
    }

    if menu_open {
        var menu = kui_ui::div(ui)
            .id_u64(menu_id)
            .role(kgpui::Role.Menu)
            .aria_label(kui::tr(ui, "Choose voice", "选择人声"))
            .w(min(220.0, card_w - 32.0)).p(6.0).rounded(r)
            .border_1().border_color(p.line).bg(p.panel).shadow_sm()
            .flex().flex_col().gap(2.0);
        var vi: i64 = 0;
        while vi < 2 {
            let oid = kui_ui::eid_index(kui_ui::eid_child(root_id, "vopt"), vi);
            let is_sel = vi == voice_idx;
            let is_hi = vi == menu_idx || ui.is_hovered(oid);
            var opt = kui_ui::div(ui)
                .id_u64(oid)
                .role(kgpui::Role.MenuItemRadio)
                .aria_label(voice_label(ui, vi))
                .aria_toggled(if is_sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .focus_ring(p.focus)
                .cursor_pointer()
                .w_full().px_pad(10.0).py_pad(7.0).rounded(r)
                .bg(if is_hi { p.tray } else { kgpui::transparent_black() })
                .flex().items_center().justify_between()
                .child(
                    kui_ui::div(ui)
                        .text_size(14.0).line_height(20.0).font_medium().text_color(p.ink)
                        .text(voice_label(ui, vi))
                );
            if is_sel {
                opt = opt.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.bright));
            }
            menu = menu.child(opt);
            vi += 1;
        }
        card = card.child(menu);
    }

    card
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let root_id = kui_ui::eid_hash("speech_player_demo");
    let aux_id = kui_ui::eid_child(root_id, "aux");
    let fail_btn_id = kui_ui::eid_child(root_id, "fail_next_btn");

    var sp = new("speech_player_demo");
    sp.model = "Claude Sonnet 5.5";
    sp.show_transport = true;
    sp.phase = SpeechPhase.Playing;
    sp.position = 4.8;
    sp.duration = 22.0;

    let card = render(sp, ui);

    let fail_clicked = ui.was_clicked(fail_btn_id);
    var fail_on = false;
    {
        let aux .= ui.state_of(aux_id);
        if fail_clicked {
            aux.bool_val = !aux.bool_val;
        }
        fail_on = aux.bool_val;
    }

    let fail_toggle = kui_ui::div(ui)
        .id_u64(fail_btn_id)
        .role(kgpui::Role.CheckBox)
        .checked(fail_on)
        .aria_label(kui::tr(ui, "Fail the next speech request", "模拟下次朗读失败"))
        .tab_index(0)
        .focus_ring(p.focus)
        .cursor_pointer()
        .h(32.0).px_pad(12.0).rounded(r)
        .border_1().border_color(if fail_on { p.danger.opacity(0.45) } else { p.line })
        .bg(if fail_on { kui_ui::mix_color(p.panel, p.danger, 0.08) } else { p.panel })
        .flex().items_center().gap(8.0)
        .text_size(12.5).text_color(if fail_on { p.ink } else { p.secondary })
        .child(kui_ui::div(ui).text(if fail_on { "☑" } else { "☐" }))
        .child(kui_ui::div(ui).whitespace_nowrap().text(kui::tr(ui, "Fail the next speech request", "模拟下次朗读失败")));

    kui_ui::div(ui)
        .w_full().bg(p.stage).py_pad(20.0).px_pad(12.0)
        .flex().flex_col().items_center().justify_center().gap(14.0)
        .child(card)
        .child(fail_toggle)
}
