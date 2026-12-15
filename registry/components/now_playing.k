// NowPlaying — Compact mini-player expanding smoothly into a full playback surface with waveform scrubber.
// Source-to-source pure-K port of KUI `components/now_playing.rs` and `extra_story/audio.rs`.

namespace kui_now_playing;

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

let TRACK_COUNT: i64 = 2;

struct Track {
    id: const u8[:] = "",
    title: const u8[:] = "",
    artist: const u8[:] = "",
    duration: f32 = 180.0,
    art_idx: i64 = 0,
}

enum PlayerEventKind {
    None,
    Play,
    Track,
    Seek,
    Expanded,
}

struct State {
    id_str: const u8[:] = "kui-now-playing",
    label: const u8[:] = "Sample player",
    index: i64 = 0,
    playing: bool = false,
    expanded: bool = false,
    position: f32 = 0.0,
    host_controlled: bool = false,
    use_custom_tracks: bool = false,
    last_event: PlayerEventKind = PlayerEventKind.None,
    last_seek: f32 = 0.0,
    tracks: Track[>..] = [],
}

fn new(id: const u8[:] = "kui-now-playing") -> State {
    State {
        id_str: id,
        label: "Sample player",
        index: 0,
        playing: false,
        expanded: false,
        position: 0.0,
        host_controlled: false,
        use_custom_tracks: false,
        last_event: PlayerEventKind.None,
        last_seek: 0.0,
        tracks: [],
    }
}

fn safe_duration(d: f32) -> f32 {
    if d != d || d < 0.0 { return 0.0; }
    d
}

fn st_track_count(st: const State&) -> i64 {
    if st.use_custom_tracks { return st.tracks.len; }
    TRACK_COUNT
}

fn track_title(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 1 { return kui::tr(ui, "Quiet room", "安静的房间"); }
    kui::tr(ui, "Morning light", "晨光")
}

fn track_duration(idx: i64) -> f32 {
    if idx == 1 { return 185.0; }
    212.0
}

fn st_track_title(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if st.use_custom_tracks && idx >= 0 && idx < st.tracks.len { return st.tracks[idx].title; }
    track_title(ui, idx)
}

fn st_track_artist(st: const State&, idx: i64) -> const u8[:] {
    if st.use_custom_tracks && idx >= 0 && idx < st.tracks.len { return st.tracks[idx].artist; }
    "Kense"
}

fn st_track_duration(st: const State&, idx: i64) -> f32 {
    if st.use_custom_tracks && idx >= 0 && idx < st.tracks.len { return safe_duration(st.tracks[idx].duration); }
    track_duration(idx)
}

fn st_track_art(st: const State&, idx: i64) -> i64 {
    if st.use_custom_tracks && idx >= 0 && idx < st.tracks.len { return st.tracks[idx].art_idx; }
    idx
}

fn set_playing(st: State&, playing: bool) {
    st.host_controlled = true;
    st.playing = playing;
}

fn set_position(st: State&, pos: f32) {
    st.host_controlled = true;
    if pos != pos { st.position = 0.0; return; }
    let dur = st_track_duration(st, st.index);
    st.position = kui_ui::clampf(pos, 0.0, max(0.0, dur));
}

fn set_index(st: State&, idx: i64) {
    st.host_controlled = true;
    let cnt = st_track_count(st);
    if cnt > 0 {
        st.index = max(0, min(idx, cnt - 1));
        st.position = 0.0;
    }
}

fn set_expanded(st: State&, exp: bool) {
    st.host_controlled = true;
    st.expanded = exp;
}

fn format_time(secs: f32) -> u8[>..] {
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

fn render_cover_art(ui: kui_ui::Ui&, track_idx: i64, w: f32, h: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if (track_idx % 2) == 0 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.72, kui_ui::rgb(0xdfd5c6));
        fill_r(dl, pb, 0.0, h * 0.72, w, h * 0.28, kui_ui::rgb(0xa48563));
        fill_rr(dl, pb, w * 0.55, h * 0.14, w * 0.28, h * 0.46, w * 0.14, kui_ui::rgb(0xfcf2df));
        fill_r(dl, pb, w * 0.55, h * 0.38, w * 0.28, h * 0.22, kui_ui::rgb(0xfcf2df));
        pb.reset();
        pb.move_to(kgpui::Point { x: w * 0.55, y: h * 0.60 });
        pb.line_to(kgpui::Point { x: w * 0.83, y: h * 0.60 });
        pb.line_to(kgpui::Point { x: w * 0.46, y: h });
        pb.line_to(kgpui::Point { x: w * 0.10, y: h });
        pb.close();
        pb.fill_into(dl, kui_ui::rgba(0xfff4d452));
        fill_rr(dl, pb, w * 0.14, h * 0.63, w * 0.44, h * 0.07, 2.0, kui_ui::rgb(0x7c593c));
        fill_rr(dl, pb, w * 0.22, h * 0.50, w * 0.10, h * 0.13, 6.0, kui_ui::rgb(0xcabfae));
    } else {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.70, kui_ui::rgb(0x4b5752));
        fill_r(dl, pb, 0.0, h * 0.70, w, h * 0.30, kui_ui::rgb(0x6d523a));
        fill_rr(dl, pb, w * 0.22, h * 0.16, w * 0.56, h * 0.56, w * 0.28, kui_ui::rgba(0xffe1b028));
        fill_rr(dl, pb, w * 0.36, h * 0.26, w * 0.28, h * 0.26, w * 0.14, kui_ui::rgb(0xf8efe0));
        fill_rr(dl, pb, w * 0.40, h * 0.52, w * 0.20, h * 0.18, 4.0, kui_ui::rgb(0xb8aa98));
    }
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let count = st_track_count(st);

    let width = min(336.0, max(240.0, ui.viewport_w - 32.0));
    if count == 0 {
        return kui_ui::div(ui)
            .w_full().px_pad(16.0).py_pad(20.0).bg(p.stage)
            .flex().items_center().justify_center()
            .child(
                kui_ui::div(ui)
                    .w(width).h(64.0).rounded(r_surf).border_1().border_color(p.line).bg(p.panel).shadow_lg()
            );
    }

    let sid = kui_ui::eid_hash(st.id_str);
    let expand_eid = kui_ui::eid_child(sid, "expand");
    let play_mini_eid = kui_ui::eid_child(sid, "play-mini");
    let next_mini_eid = kui_ui::eid_child(sid, "next-mini");
    let collapse_eid = kui_ui::eid_child(sid, "collapse");
    let seek_eid = kui_ui::eid_child(sid, "seek");
    let prev_eid = kui_ui::eid_child(sid, "prev");
    let play_lg_eid = kui_ui::eid_child(sid, "play-lg");
    let next_lg_eid = kui_ui::eid_child(sid, "next-lg");

    let key_act = ui.key_pressed_named("Return") || ui.key_pressed_named("Space");
    let clicked_expand = ui.was_clicked(expand_eid) || (key_act && ui.is_focused(expand_eid));
    let clicked_collapse = ui.was_clicked(collapse_eid) || (key_act && ui.is_focused(collapse_eid)) || ui.key_pressed_named("Escape");
    let clicked_play = ui.was_clicked(play_mini_eid) || ui.was_clicked(play_lg_eid)
        || (key_act && (ui.is_focused(play_mini_eid) || ui.is_focused(play_lg_eid)));
    let clicked_next = ui.was_clicked(next_mini_eid) || ui.was_clicked(next_lg_eid)
        || (key_act && (ui.is_focused(next_mini_eid) || ui.is_focused(next_lg_eid)));
    let clicked_prev = ui.was_clicked(prev_eid) || (key_act && ui.is_focused(prev_eid));
    let clicked_seek = ui.was_clicked(seek_eid);
    let sb = ui.bounds_of(seek_eid);

    var idx: i64 = st.index;
    var playing = st.playing;
    var expanded = st.expanded;
    var position: f32 = st.position;
    var expand_t: f32 = if expanded { 1.0 } else { 0.0 };
    var needs_raf = false;
    st.last_event = PlayerEventKind.None;

    {
        let r .= ui.state_of(sid);
        if !r.initialized {
            r.initialized = true;
            r.int_val = st.index;
            r.bool_val = st.playing;
            r.scroll_x = if st.expanded { 1.0 } else { 0.0 };
            r.float_val = st.position;
            r.float_val2 = kui_ui::now_secs() as f32;
            r.primary_slide = kui_ui::slide_new(if st.expanded { 1.0 } else { 0.0 });
        }

        if st.host_controlled {
            r.int_val = max(0, min(st.index, count - 1));
            r.bool_val = st.playing;
            r.scroll_x = if st.expanded { 1.0 } else { 0.0 };
            r.float_val = st.position;
        }

        let now_f = kui_ui::now_secs() as f32;
        let dt = kui_ui::clampf(now_f - r.float_val2, 0.0, 0.1);
        r.float_val2 = now_f;

        if clicked_play {
            st.last_event = PlayerEventKind.Play;
            if !st.host_controlled { r.bool_val = !r.bool_val; }
        }
        if clicked_expand && r.scroll_x < 0.5 {
            st.last_event = PlayerEventKind.Expanded;
            r.scroll_x = 1.0;
            r.primary_slide.duration(1.0, 0.40, rm);
        } else if clicked_collapse && r.scroll_x > 0.5 {
            st.last_event = PlayerEventKind.Expanded;
            r.scroll_x = 0.0;
            r.primary_slide.duration(0.0, 0.40, rm);
        } else {
            r.primary_slide.duration(if r.scroll_x > 0.5 { 1.0 } else { 0.0 }, 0.40, rm);
        }

        if clicked_next {
            st.last_event = PlayerEventKind.Track;
            if !st.host_controlled {
                r.int_val = (r.int_val + 1) % count;
                r.float_val = 0.0;
            }
        } else if clicked_prev {
            st.last_event = PlayerEventKind.Track;
            if !st.host_controlled {
                if r.float_val > 3.0 {
                    r.float_val = 0.0;
                } else {
                    r.int_val = (r.int_val + count - 1) % count;
                    r.float_val = 0.0;
                }
            }
        }

        let dur = st_track_duration(st, r.int_val);
        // Seek click / drag
        let seek_drag = ui.mouse_down_left && ui.mouse_down_in(sb);
        if (clicked_seek || seek_drag) && sb.size.width > 1.0 {
            let frac = kui_ui::clamp01((ui.mouse_pos.x - sb.origin.x) / sb.size.width);
            let target_pos = frac * dur;
            st.last_event = PlayerEventKind.Seek;
            st.last_seek = target_pos;
            if !st.host_controlled { r.float_val = target_pos; }
        }

        // Seek keyboard nav: Left/Down -5s, Right/Up +5s, PageUp +30s, PageDown -30s, Home 0, End dur
        if ui.is_focused(seek_eid) {
            var next_pos: f32 = -1.0;
            if ui.key_pressed_named("Left") || ui.key_pressed_named("Down") { next_pos = r.float_val - 5.0; }
            else if ui.key_pressed_named("Right") || ui.key_pressed_named("Up") { next_pos = r.float_val + 5.0; }
            else if ui.key_pressed_named("PageUp") { next_pos = r.float_val + 30.0; }
            else if ui.key_pressed_named("PageDown") { next_pos = r.float_val - 30.0; }
            else if ui.key_pressed_named("Home") { next_pos = 0.0; }
            else if ui.key_pressed_named("End") { next_pos = dur; }
            if next_pos >= -0.5 {
                let clamped = kui_ui::clampf(next_pos, 0.0, dur);
                st.last_event = PlayerEventKind.Seek;
                st.last_seek = clamped;
                if !st.host_controlled { r.float_val = clamped; }
            }
        }

        if !st.host_controlled && r.bool_val {
            r.float_val += dt;
            if dur > 0.0 && r.float_val >= dur {
                r.int_val = (r.int_val + 1) % count;
                r.float_val = 0.0;
            }
            needs_raf = true;
        }

        let et, ea = r.primary_slide.value(rm);
        expand_t = kui_ui::clamp01(et);
        if ea { needs_raf = true; }

        idx = r.int_val;
        playing = r.bool_val;
        expanded = r.scroll_x > 0.5;
        position = r.float_val;
    }

    if needs_raf {
        ui.request_animation_frame();
    }

    st.index = idx;
    st.playing = playing;
    st.expanded = expanded;
    st.position = position;

    let t_title = st_track_title(st, ui, idx);
    let t_artist = st_track_artist(st, idx);
    let t_dur = st_track_duration(st, idx);
    let t_art = st_track_art(st, idx);
    let ratio = if t_dur > 0.0 { kui_ui::clamp01(position / t_dur) } else { 0.0 };
    let inner_w = max(1.0, width - (10.0 + 2.0 * expand_t) * 2.0);
    let card_h = 64.0 + 398.0 * expand_t;

    var card = kui_ui::div(ui)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, st.label, "样例播放器"))
        .relative()
        .w(width)
        .h(card_h)
        .pt(10.0 + 2.0 * expand_t)
        .px_pad(10.0 + 2.0 * expand_t)
        .pb(10.0 + 4.0 * expand_t)
        .overflow_hidden()
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .shadow_lg()
        .flex()
        .flex_col()
        .gap(12.0);

    if !expanded {
        // Static level bars matching Rust ([0.7, 1.0, 0.55] playing / [0.3, 0.6, 0.42] paused)
        let b0: f32 = if playing { 0.70 } else { 0.30 };
        let b1: f32 = if playing { 1.00 } else { 0.60 };
        let b2: f32 = if playing { 0.55 } else { 0.42 };

        let levels = kui_ui::div(ui)
            .h(14.0)
            .mr(4.0)
            .flex()
            .items_end()
            .gap(2.0)
            .flex_none()
            .opacity(if playing { 1.0 } else { 0.55 })
            .child(kui_ui::div(ui).w(3.0).h(14.0 * b0).rounded(1.0).bg(p.ink))
            .child(kui_ui::div(ui).w(3.0).h(14.0 * b1).rounded(1.0).bg(p.ink))
            .child(kui_ui::div(ui).w(3.0).h(14.0 * b2).rounded(1.0).bg(p.ink));

        let play_sz = 40.0 + 12.0 * expand_t;
        let mini = kui_ui::div(ui)
            .w_full()
            .flex()
            .items_center()
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .size(44.0)
                    .flex_none()
                    .rounded(r_surf)
                    .overflow_hidden()
                    .child(render_cover_art(ui, t_art, 44.0, 44.0)),
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(expand_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Expand player", "展开播放器"))
                    .expanded(expanded)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .flex_1()
                    .min_w_0()
                    .h(44.0)
                    .px_pad(2.0)
                    .flex()
                    .flex_col()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui_ui::div(ui).truncate().text_size(14.0).line_height(20.0).font_medium().text_color(p.ink).child(kui_ui::text_el(ui, t_title)))
                    .child(kui_ui::div(ui).truncate().text_size(12.0).line_height(17.0).text_color(p.secondary).child(kui_ui::text_el(ui, t_artist))),
            )
            .child(levels)
            .child(
                kui_ui::div(ui)
                    .id_u64(play_mini_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(if playing { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Play", "播放") })
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .size(play_sz)
                    .flex_none()
                    .rounded_full()
                    .bg(if ui.is_hovered(play_mini_eid) { p.hover } else { p.tray })
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui::glyph_icon(ui, if playing { kui::Glyph.Pause } else { kui::Glyph.Play }, 16.0, p.ink)),
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(next_mini_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Next track", "下一首"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .size(34.0)
                    .flex_none()
                    .rounded_full()
                    .bg(if ui.is_hovered(next_mini_eid) { p.tray } else { kgpui::transparent_black() })
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui::glyph_icon(ui, kui::Glyph.Play, 14.0, p.ink))
                    .child(kui_ui::div(ui).w(1.5).h(11.0).rounded_full().bg(p.ink)),
            );

        // Bottom progress bar with transparent track (matching Rust)
        let bar_w = max(1.0, width - 36.0);
        card = card.child(mini).child(
            kui_ui::div(ui)
                .absolute()
                .bottom(0.0)
                .left(18.0)
                .w(bar_w)
                .h(2.0)
                .child(kui_ui::div(ui).h(2.0).w(bar_w * ratio).rounded(1.0).bg(p.ink)),
        );
    }

    // Keep expanded body mounted while expand_t > 0.001 (smooth collapse!)
    if expand_t > 0.001 {
        var wf_dl = kui_ui::DrawList { .. };
        var wf_pb = kui_ui::PathBuilder { .. };
        let bars: i64 = 54;
        let wf_h: f32 = 36.0;
        let pitch = inner_w / bars;
        let bw = kui_ui::clampf(pitch - 2.0, 2.0, 5.0);
        var bi: i64 = 0;
        while bi < bars {
            let phase: f32 = bi * 1.7;
            let bh = kui_ui::clampf((abs(sin(phase)) * 0.65 + 0.25) * wf_h, 3.0, wf_h);
            let filled = ((bi as f32) / bars) <= ratio;
            let col = if filled { p.ink } else { p.ink.opacity(0.16) };
            fill_rr(wf_dl, wf_pb, bi * pitch, (wf_h - bh) * 0.5, bw, bh, 1.5, col);
            bi += 1;
        }

        let cover_box = kui_ui::div(ui)
            .relative()
            .w(inner_w)
            .h(192.0)
            .overflow_hidden()
            .child(render_cover_art(ui, t_art, inner_w, 192.0))
            .child(
                kui_ui::div(ui)
                    .id_u64(collapse_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Collapse", "收起"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .absolute()
                    .top(10.0)
                    .right(10.0)
                    .size(34.0)
                    .rounded_full()
                    .bg(kgpui::black().opacity(if ui.is_hovered(collapse_eid) { 0.56 } else { 0.42 }))
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui::glyph_icon(ui, kui::Glyph.Down, 16.0, kgpui::white())),
            );

        let pos_buf = format_time(position);
        let dur_buf = format_time(t_dur);
        var seek_val: u8[>..] = [];
        format(seek_val, pos_buf, " / ", dur_buf);

        let seek_row = kui_ui::div(ui)
            .id_u64(seek_eid)
            .role(kgpui::Role.Slider)
            .aria_label(kui::tr(ui, "Playback position", "播放进度"))
            .aria_value(seek_val)
            .aria_numeric_value(position)
            .aria_min_numeric_value(0.0)
            .aria_max_numeric_value(t_dur)
            .aria_numeric_value_step(5.0)
            .tab_index(0)
            .focus_ring(p.focus)
            .w(inner_w)
            .h(36.0)
            .cursor_pointer()
            .child(kui_ui::canvas_el(ui, inner_w, wf_h, wf_dl.vertices));

        let transport = kui_ui::div(ui)
            .w(inner_w)
            .flex()
            .justify_center()
            .items_center()
            .gap(28.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(prev_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Previous", "上一首"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .size(44.0)
                    .rounded_full()
                    .bg(if ui.is_hovered(prev_eid) { p.tray } else { kgpui::transparent_black() })
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .text_size(14.0)
                    .text_color(p.ink)
                    .child(kui_ui::text_el(ui, "‹")),
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(play_lg_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(if playing { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Play", "播放") })
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .size(52.0)
                    .rounded_full()
                    .bg(p.ink)
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui::glyph_icon(ui, if playing { kui::Glyph.Pause } else { kui::Glyph.Play }, 18.0, p.inverse)),
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(next_lg_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Next", "下一首"))
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .size(44.0)
                    .rounded_full()
                    .bg(if ui.is_hovered(next_lg_eid) { p.tray } else { kgpui::transparent_black() })
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .text_size(14.0)
                    .text_color(p.ink)
                    .child(kui_ui::text_el(ui, "›")),
            );

        let exp_body = kui_ui::div(ui)
            .w(inner_w)
            .flex()
            .flex_col()
            .gap(12.0)
            .child(cover_box)
            .child(
                kui_ui::div(ui)
                    .min_h(46.0)
                    .px_pad(4.0)
                    .min_w_0()
                    .truncate()
                    .text_size(18.0)
                    .line_height(25.0)
                    .font_medium()
                    .text_color(p.ink)
                    .child(kui_ui::text_el(ui, t_title)),
            )
            .child(
                kui_ui::div(ui)
                    .px_pad(4.0)
                    .min_w_0()
                    .truncate()
                    .text_size(14.0)
                    .line_height(20.0)
                    .text_color(p.secondary)
                    .child(kui_ui::text_el(ui, t_artist)),
            )
            .child(seek_row)
            .child(
                kui_ui::div(ui)
                    .w(inner_w)
                    .flex()
                    .justify_between()
                    .text_size(12.0)
                    .line_height(17.0)
                    .text_color(p.faint)
                    .child(kui_ui::text_el(ui, pos_buf))
                    .child(kui_ui::text_el(ui, dur_buf)),
            )
            .child(transport);

        card = card.child(exp_body);
    }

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
    var st = new("kui-now-playing-demo");
    st.playing = true;
    st.position = 42.0;
    render(st, ui)
}
