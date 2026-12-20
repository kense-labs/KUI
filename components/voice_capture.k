// VoiceCapture — Dictation panel with a quiet waveform well, ticking timer, shortcut caps, and under-glow.
// Source-to-source pure-K translation of upstream `registry/src/components/voice_capture.rs`.

namespace kui_voice_capture;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import components.pro_chrome;

let ICON_OPTION_SVG: const u8[:] = "<svg viewBox=\"0 0 24 24\" xmlns=\"http://www.w3.org/2000/svg\" fill=\"none\"><path d=\"M4 7h4.5l5 10H20M14.5 7H20\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></svg>";

// Default 68-bar speech rhythm profile (`<= 3` represents quiet breath pauses).
let DEFAULT_VOICE_PROFILE: u8[68] = [
    3, 6, 2, 10, 5, 13, 2, 2, 2, 5, 8, 11, 6, 16, 10, 5, 2, 2, 3, 2, 8, 14, 19, 13, 8, 18, 11, 5,
    2, 2, 2, 6, 10, 6, 13, 8, 3, 2, 2, 2, 2, 5, 11, 16, 21, 14, 10, 6, 11, 8, 3, 2, 2, 5, 8, 5, 2,
    2, 6, 13, 10, 16, 11, 6, 3, 2, 2, 2,
];

enum VoicePhase {
    Recording,
    Paused,
    Transcribing,
    Done,
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

// ── Upstream Speech Rhythm & Timer Math ──────────────────────────────────────

fn format_voice_timer(seconds_in: i64) -> u8[..16] {
    let seconds = max(0, seconds_in);
    let mins = seconds / 60;
    let secs = seconds % 60;
    var out: u8[..16] = [];
    if mins == 0 {
        out.push('0');
    } else {
        var rev: u8[..10] = [];
        var m = mins;
        while m > 0 {
            rev.push(('0' + (m % 10)) as u8);
            m = m / 10;
        }
        var i = rev.len - 1;
        while i >= 0 {
            out.push(rev[i]);
            i -= 1;
        }
    }
    out.push(':');
    out.push(('0' + (secs / 10)) as u8);
    out.push(('0' + (secs % 10)) as u8);
    out
}

fn bar_harmonic(elapsed_ms: f32, idx: i64) -> f32 {
    let period = (640 + ((idx * 53) % 5) * 110) as f32;
    let shifted = elapsed_ms + idx * 70.0;
    let n = (shifted - floor(shifted / period) * period) / period;
    let tau = TAU as f32;
    let raw = 0.66 + 0.36 * sin(tau * n) + 0.12 * sin(2.0 * tau * n + 1.0);
    max(0.30, min(1.10, raw))
}

fn bar_height_px(weight: u8, idx: i64, moving: bool, elapsed_ms: f32, loudness: f32) -> f32 {
    let min_dot: f32 = 2.0;
    if weight <= 3 { return min_dot; }
    let wave = if moving { bar_harmonic(elapsed_ms, idx) } else { bar_harmonic(0.0, idx) };
    let gain = max(0.0, min(2.0, loudness));
    if gain <= 0.02 { return min_dot; }
    let raw = weight * 1.6 * wave * gain;
    let rounded = max(min_dot, round(raw));
    let ri = rounded as i64;
    let parity_adj = if ((ri - 2) % 2) != 0 { rounded + 1.0 } else { rounded };
    max(min_dot, min(62.0, parity_adj))
}

// ── Upstream Vector Panel & Waveform Well ────────────────────────────────────

let VC_PANEL_TEX_W: i32 = 234;
let VC_PANEL_TEX_H: i32 = 66;
var vc_panel_tex: u8[61776] = [0; 61776];

let VC_WELL_TEX_W: i32 = 228;
let VC_WELL_TEX_H: i32 = 44;
var vc_well_tex: u8[40128] = [0; 40128];

fn vc_clamp_u8(v: f32) -> u8 {
    let c = kui_ui::clamp01(v) * 255.0 + 0.5;
    if c <= 0.0 { return 0; }
    if c >= 255.0 { return 255; }
    c as u8
}

fn vc_left_rrect_sdf(x: f32, y: f32, h: f32, r: f32) -> f32 {
    let hy = max(0.0, h * 0.5 - r);
    let ax = r - x;
    let ay = abs(y - h * 0.5) - hy;
    if ax > 0.0 && ay > 0.0 {
        sqrt(ax * ax + ay * ay) - r
    } else {
        max(ax, ay) - r
    }
}

fn render_fading_panel_canvas(
    ui: kui_ui::Ui&,
    bw: f32,
    bh: f32,
    panel_bg: kgpui::Hsla,
    border_col: kgpui::Hsla,
    shadow_col: kgpui::Hsla,
) -> kui_ui::El {
    let r = min(20.0, bh * 0.5);
    let fade_w = max(1.0, min(132.0, bw * 0.34));
    let solid_w = max(r + 12.0, bw - fade_w);
    let out_h = bh + 6.0;
    let aa = max(1.0, max(bw / (VC_PANEL_TEX_W as f32), out_h / (VC_PANEL_TEX_H as f32))) * 0.95;

    let bg_rgba = kui_ui::to_rgba(panel_bg);
    let bd_rgba = kui_ui::to_rgba(border_col);
    let sh_rgba = kui_ui::to_rgba(shadow_col);

    var py: i32 = 0;
    while py < VC_PANEL_TEX_H {
        let y = (py + 0.5) * (out_h / (VC_PANEL_TEX_H as f32));
        var px: i32 = 0;
        while px < VC_PANEL_TEX_W {
            let x = (px + 0.5) * (bw / (VC_PANEL_TEX_W as f32));
            let idx = ((py as i64) * (VC_PANEL_TEX_W as i64) + (px as i64)) * 4;
            let fade: f32 = if x <= solid_w {
                1.0
            } else {
                let u = kui_ui::clamp01((x - solid_w) / fade_w);
                (1.0 - u) * (1.0 - u)
            };
            if fade <= 0.002 {
                vc_panel_tex[idx] = 0;
                vc_panel_tex[idx + 1] = 0;
                vc_panel_tex[idx + 2] = 0;
                vc_panel_tex[idx + 3] = 0;
                px += 1;
                continue;
            }

            // Soft drop shadow shifted slightly down
            let sh_sd = vc_left_rrect_sdf(x - 1.0, y - 3.5, bh, r);
            let sh_fall = kui_ui::clamp01(1.0 - max(0.0, sh_sd) / 5.5);
            let sa0 = sh_rgba.a * sh_fall * sh_fall;
            var pr = sh_rgba.r * sa0;
            var pg = sh_rgba.g * sa0;
            var pb_c = sh_rgba.b * sa0;
            var pa = sa0;

            // Main rounded-left panel body
            let sd = vc_left_rrect_sdf(x, y, bh, r);
            let body_cov = kui_ui::clamp01(0.5 - sd / aa);
            let sa1 = bg_rgba.a * body_cov;
            if sa1 > 0.0005 {
                let inv1 = 1.0 - sa1;
                pr = bg_rgba.r * sa1 + pr * inv1;
                pg = bg_rgba.g * sa1 + pg * inv1;
                pb_c = bg_rgba.b * sa1 + pb_c * inv1;
                pa = sa1 + pa * inv1;
            }

            // Crisp 1px anti-aliased border on left/top/bottom edge
            let bdr_cov = kui_ui::clamp01(1.0 - abs(sd + 0.55) / max(0.75, aa * 0.78)) * body_cov;
            let sa2 = bd_rgba.a * bdr_cov;
            if sa2 > 0.0005 {
                let inv2 = 1.0 - sa2;
                pr = bd_rgba.r * sa2 + pr * inv2;
                pg = bd_rgba.g * sa2 + pg * inv2;
                pb_c = bd_rgba.b * sa2 + pb_c * inv2;
                pa = sa2 + pa * inv2;
            }

            let out_a = pa * fade;
            if out_a <= 0.002 {
                vc_panel_tex[idx] = 0;
                vc_panel_tex[idx + 1] = 0;
                vc_panel_tex[idx + 2] = 0;
                vc_panel_tex[idx + 3] = 0;
            } else {
                let inv_pa = 1.0 / max(0.0001, pa);
                vc_panel_tex[idx] = vc_clamp_u8(pr * inv_pa);
                vc_panel_tex[idx + 1] = vc_clamp_u8(pg * inv_pa);
                vc_panel_tex[idx + 2] = vc_clamp_u8(pb_c * inv_pa);
                vc_panel_tex[idx + 3] = vc_clamp_u8(out_a);
            }
            px += 1;
        }
        py += 1;
    }

    kui_ui::raster_el(ui, bw, out_h, VC_PANEL_TEX_W, VC_PANEL_TEX_H, vc_panel_tex)
}

fn render_well_canvas(
    ui: kui_ui::Ui&,
    bw: f32,
    bh: f32,
    well_bg: kgpui::Hsla,
    bar_tint: kgpui::Hsla,
    moving: bool,
    active_ms: f32,
    loudness: f32,
    custom_bars: const u8[:],
) -> kui_ui::El {
    let r = min(14.0, bh * 0.5);
    let fade_w = max(1.0, min(126.0, bw * 0.34));
    let solid_w = max(r + 8.0, bw - fade_w);
    let aa = max(1.0, max(bw / (VC_WELL_TEX_W as f32), bh / (VC_WELL_TEX_H as f32))) * 0.95;
    let wb_rgba = kui_ui::to_rgba(well_bg);

    var py: i32 = 0;
    while py < VC_WELL_TEX_H {
        let y = (py + 0.5) * (bh / (VC_WELL_TEX_H as f32));
        var px: i32 = 0;
        while px < VC_WELL_TEX_W {
            let x = (px + 0.5) * (bw / (VC_WELL_TEX_W as f32));
            let idx = ((py as i64) * (VC_WELL_TEX_W as i64) + (px as i64)) * 4;
            let fade: f32 = if x <= solid_w {
                1.0
            } else {
                let u = kui_ui::clamp01((x - solid_w) / fade_w);
                (1.0 - u) * (1.0 - u)
            };
            let sd = vc_left_rrect_sdf(x, y, bh, r);
            let cov = kui_ui::clamp01(0.5 - sd / aa);
            let out_a = wb_rgba.a * cov * fade;
            if out_a <= 0.002 {
                vc_well_tex[idx] = 0;
                vc_well_tex[idx + 1] = 0;
                vc_well_tex[idx + 2] = 0;
                vc_well_tex[idx + 3] = 0;
            } else {
                vc_well_tex[idx] = vc_clamp_u8(wb_rgba.r);
                vc_well_tex[idx + 1] = vc_clamp_u8(wb_rgba.g);
                vc_well_tex[idx + 2] = vc_clamp_u8(wb_rgba.b);
                vc_well_tex[idx + 3] = vc_clamp_u8(out_a);
            }
            px += 1;
        }
        py += 1;
    }

    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };

    let bar_w: f32 = 2.0;
    let pitch: f32 = 5.0;
    let start_x: f32 = 20.0;
    let bar_count: i64 = if custom_bars.len > 0 { custom_bars.len } else { 68 };
    var idx: i64 = 0;
    while idx < bar_count {
        let bx = start_x + idx * pitch;
        if bx + bar_w > bw - 6.0 { break; }
        let right_fade = if bx <= solid_w {
            1.0
        } else {
            let u = kui_ui::clamp01((bx - solid_w) / fade_w);
            (1.0 - u) * (1.0 - u)
        };
        if right_fade <= 0.02 {
            idx += 1;
            continue;
        }
        let weight = if custom_bars.len > 0 { custom_bars[idx] } else { DEFAULT_VOICE_PROFILE[idx % 68] };
        let h = min(bh - 12.0, bar_height_px(weight, idx, moving, active_ms, loudness));
        let by = round((bh - h) * 0.5);
        pb.reset();
        pb.add_rounded_rect(bx, by, bar_w, h, 1.0, 1.0);
        pb.fill_into(dl, bar_tint.opacity(bar_tint.a * right_fade));
        idx += 1;
    }

    kui_ui::div(ui)
        .relative()
        .w(bw)
        .h(bh)
        .flex_none()
        .child(kui_ui::raster_el(ui, bw, bh, VC_WELL_TEX_W, VC_WELL_TEX_H, vc_well_tex).absolute().left(0.0).top(0.0))
        .child(kui_ui::canvas_dl_el(ui, bw, bh, dl).absolute().left(0.0).top(0.0))
}

fn render_kbd_cap(ui: kui_ui::Ui&, label: const u8[:], is_opt: bool, bg: kgpui::Hsla, fg: kgpui::Hsla) -> kui_ui::El {
    var cap = kui_ui::div(ui)
        .min_w(16.0)
        .h(16.0)
        .px_pad(4.5)
        .rounded(4.0)
        .bg(bg)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center();
    if is_opt {
        cap = cap.child(kui_ui::svg_el(ui, ICON_OPTION_SVG, 10.5, 24.0, fg));
    } else {
        cap = cap.child(
            kui_ui::text_el(ui, label)
                .text_size(10.5)
                .line_height(12.0)
                .font_medium()
                .text_color(fg)
                .whitespace_nowrap()
        );
    }
    cap
}

// ── VoiceCapture State & Builders ────────────────────────────────────────────

fn slide_get(s: kui_ui::Slide&, ui: kui_ui::Ui&, reduced: bool) -> f32 {
    let v, act = s.value(reduced);
    if act { ui.request_animation_frame(); }
    v
}

struct VoiceCapture {
    id: u64 = 0,
    playing: bool = true,
    paused: bool = false,
    start_seconds: i64 = 14,
    loudness: f32 = 1.0,
    custom_bars: u8[..128] = [],
    loading: bool = false,
    empty: bool = false,
    confirmed_at: f64 = -10.0,
    boost_at: f64 = -10.0,
    amp_slide: kui_ui::Slide = kui_ui::Slide {},
    boost_slide: kui_ui::Slide = kui_ui::Slide {},
    state_slide: kui_ui::Slide = kui_ui::Slide {},
    started_at: f64 = 0.0,
    accumulated_ms: f64 = 0.0,
    segment_started_at: f64 = 0.0,
    event_paused: bool = false,
    event_confirmed: bool = false,
    event_cancelled: bool = false,
    event_elapsed_seconds: i64 = 0,
}

fn new(id: const u8[:] = "voice-capture") -> VoiceCapture {
    let now = kui_ui::now_secs();
    VoiceCapture {
        id: kui_ui::eid_hash(id),
        amp_slide: kui_ui::slide_new(1.0),
        boost_slide: kui_ui::slide_snappy(0.0),
        state_slide: kui_ui::slide_snappy(0.0),
        started_at: now,
        segment_started_at: now,
        ..
    }
}

fn with_playing(st: VoiceCapture, on: bool) -> VoiceCapture {
    var out = st; out.playing = on; out
}
fn with_start_seconds(st: VoiceCapture, secs: i64) -> VoiceCapture {
    var out = st; out.start_seconds = max(0, secs); out
}
fn with_loudness(st: VoiceCapture, l: f32) -> VoiceCapture {
    var out = st;
    out.loudness = kui_ui::clampf(l, 0.0, 2.0);
    out.amp_slide.reset(out.loudness);
    out
}
fn with_bars(st: VoiceCapture, bars: const u8[:]) -> VoiceCapture {
    var out = st;
    let n = min(128, bars.len);
    out.custom_bars.resize(n, 0);
    var i: i64 = 0;
    while i < n { out.custom_bars[i] = bars[i]; i += 1; }
    out
}
fn with_loading(st: VoiceCapture, on: bool) -> VoiceCapture {
    var out = st; out.loading = on; out
}
fn with_empty(st: VoiceCapture, on: bool) -> VoiceCapture {
    var out = st; out.empty = on; out
}
fn set_loudness(st: VoiceCapture&, l: f32) {
    st.loudness = kui_ui::clampf(l, 0.0, 2.0);
}
fn is_paused(st: const VoiceCapture&) -> bool { st.paused }

fn current_seconds(st: const VoiceCapture&, ui: const kui_ui::Ui&) -> i64 {
    let reduced = is_reduced(ui);
    var active_ms: f32 = 0.0;
    if st.playing && !reduced {
        if st.paused {
            active_ms = st.accumulated_ms as f32;
        } else {
            active_ms = (st.accumulated_ms + max(0.0, (kui_ui::now_secs() - st.segment_started_at) * 1000.0)) as f32;
        }
    }
    st.start_seconds + (floor(active_ms / 1000.0) as i64)
}

fn pulse_waveform(st: VoiceCapture&, now: f64, reduced: bool) {
    // Rust parity: pulsing waveform while paused unpauses dictation!
    if st.paused {
        st.paused = false;
        st.confirmed_at = -10.0;
        st.segment_started_at = now;
    }
    if reduced { return; }
    st.boost_at = now;
    // Exact Rust boost peak: 0.09s peak (at 80ms > 0.6), held 180ms, decayed 0.38s
    st.boost_slide.duration(1.0, 0.09, false);
}

fn toggle_pause(st: VoiceCapture&, now: f64, reduced: bool = false) {
    if st.paused {
        st.paused = false;
        st.confirmed_at = -10.0;
        st.segment_started_at = now;
        pulse_waveform(st, now, reduced);
    } else {
        st.accumulated_ms += max(0.0, (now - st.segment_started_at) * 1000.0);
        st.paused = true;
        st.confirmed_at = -10.0;
    }
    st.event_paused = true;
}

fn confirm_voice(st: VoiceCapture&, now: f64, elapsed_secs: i64 = 0) {
    // Rust parity: confirm preserves `st.paused` and does NOT mutate `accumulated_ms`!
    st.confirmed_at = now;
    st.event_confirmed = true;
    st.event_elapsed_seconds = elapsed_secs;
}

fn cancel_voice(st: VoiceCapture&, now: f64, reduced: bool = false) {
    // Rust parity: cancel resets to live recording (`paused = false`) & decays boost over 0.16s!
    st.paused = false;
    st.confirmed_at = -10.0;
    st.accumulated_ms = 0.0;
    st.segment_started_at = now;
    st.boost_at = -10.0;
    st.boost_slide.duration(0.0, 0.16, reduced);
    st.event_cancelled = true;
}

fn render_voice_capture(st: VoiceCapture&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let dark = p.dark;
    let reduced = is_reduced(ui);
    let _zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    let total_elapsed_s = max(0.0, (now - st.started_at) as f32);
    st.event_paused = false;
    st.event_confirmed = false;
    st.event_cancelled = false;

    if st.loading {
        let phase = if reduced { 0.0 } else {
            let f = (now as f32) / 1.4;
            ui.request_animation_frame();
            f - floor(f)
        };
        let sk_w = min(380.0, max(260.0, ui.viewport_w - 32.0));
        return kui_ui::div(ui)
            .id_u64(st.id)
            .w_full()
            .min_h(160.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 124.0, 20.0, phase));
    }

    if st.empty {
        return kui_ui::div(ui)
            .id_u64(st.id)
            .w_full()
            .min_h(160.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_empty_state(
                ui,
                kui::ProIcon.Mic,
                kui::tr(ui, "Microphone idle", "麦克风待机"),
                kui::tr(ui, "Start dictation to capture live audio.", "开始语音输入以实时捕捉波形。"),
            ));
    }

    let well_id = kui_ui::eid_child(st.id, "well-pulse");
    let rec_id = kui_ui::eid_child(st.id, "rec-toggle");
    let done_id = kui_ui::eid_child(st.id, "done-btn");
    let cancel_id = kui_ui::eid_child(st.id, "cancel-btn");

    var pre_active_ms: f32 = 0.0;
    if st.playing && !reduced {
        if st.paused {
            pre_active_ms = st.accumulated_ms as f32;
        } else {
            pre_active_ms = (st.accumulated_ms + max(0.0, (now - st.segment_started_at) * 1000.0)) as f32;
        }
    }
    let pre_secs = st.start_seconds + (floor(pre_active_ms / 1000.0) as i64);

    // 1. Handle interactions (clicks + focus-guarded native K keyboard shortcuts including Alt+Space!)
    var btn_clicked = false;
    if ui.was_clicked(rec_id) && !ui.click_from_keyboard {
        toggle_pause(st, now, reduced);
        ui.request_animation_frame();
        btn_clicked = true;
    } else if ui.was_clicked(done_id) && !ui.click_from_keyboard {
        confirm_voice(st, now, pre_secs);
        ui.request_animation_frame();
        btn_clicked = true;
    } else if ui.was_clicked(cancel_id) && !ui.click_from_keyboard {
        cancel_voice(st, now, reduced);
        ui.request_animation_frame();
        btn_clicked = true;
    } else if ui.was_clicked(well_id) && !ui.click_from_keyboard {
        pulse_waveform(st, now, reduced);
        ui.request_animation_frame();
        btn_clicked = true;
    }

    let focused_any = ui.is_focused(st.id) || ui.is_focused(well_id) || ui.is_focused(rec_id) || ui.is_focused(done_id) || ui.is_focused(cancel_id);
    if !btn_clicked && focused_any {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let kn = ui.event_key_name(ev);
                if kn == "Escape" {
                    cancel_voice(st, now, reduced);
                    ui.request_animation_frame();
                } else if kn == "Return" || (kn == "Space" && ev.alt) {
                    confirm_voice(st, now, pre_secs);
                    ui.request_animation_frame();
                } else if kn == "Space" {
                    toggle_pause(st, now, reduced);
                    ui.request_animation_frame();
                } else if kn == "Up" || kn == "b" || kn == "B" {
                    pulse_waveform(st, now, reduced);
                    ui.request_animation_frame();
                }
            }
            ev_i += 1;
        }
    }

    // Decay waveform click-boost cleanly after 180ms hold over 0.38s (matches Rust test #3!)
    if st.boost_at >= 0.0 {
        let boost_age = (now - st.boost_at) as f32;
        if boost_age >= 0.18 {
            st.boost_slide.duration(0.0, 0.38, reduced);
            st.boost_at = -10.0;
        } else {
            ui.request_animation_frame();
        }
    }

    // 2. Smoothly sequence `Recording` / `Paused` / `Transcribing` (`0..0.38s`) / `Done` (`0.38..1.55s`)
    var voice_phase = if st.paused { VoicePhase.Paused } else { VoicePhase.Recording };
    if st.confirmed_at >= 0.0 {
        let age = max(0.0, (now - st.confirmed_at) as f32);
        if reduced {
            if age < 1.0 { voice_phase = VoicePhase.Done; } else { st.confirmed_at = -10.0; }
        } else if age < 0.38 {
            voice_phase = VoicePhase.Transcribing;
        } else if age < 1.55 {
            voice_phase = VoicePhase.Done;
        } else {
            st.confirmed_at = -10.0;
        }
    }

    let is_rec_or_trans = match voice_phase {
        Recording => true,
        Transcribing => true,
        Paused => false,
        Done => false,
    };
    let moving = st.playing && !reduced && is_rec_or_trans;
    if moving || (!reduced && st.confirmed_at >= 0.0) {
        ui.request_animation_frame();
    }

    let target_amp: f32 = match voice_phase {
        Recording => st.loudness,
        Paused => 0.22,
        Transcribing => 0.44,
        Done => 0.10,
    };
    let target_state_val: f32 = match voice_phase {
        Recording => 0.0,
        Paused => 0.33,
        Transcribing => 0.66,
        Done => 1.0,
    };
    if abs(st.amp_slide.to - target_amp) > 0.002 { st.amp_slide.duration(target_amp, 0.24, reduced); }
    if abs(st.state_slide.to - target_state_val) > 0.002 { st.state_slide.duration(target_state_val, 0.24, reduced); }
    let sprung_amp = slide_get(st.amp_slide, ui, reduced);
    let boost_t = kui_ui::clamp01(slide_get(st.boost_slide, ui, reduced));
    let state_t = kui_ui::clamp01(slide_get(st.state_slide, ui, reduced));
    let eff_loudness = max(0.0, min(2.0, sprung_amp + 0.68 * boost_t));

    var active_ms: f32 = 0.0;
    if st.playing && !reduced {
        if st.paused {
            active_ms = st.accumulated_ms as f32;
        } else {
            active_ms = (st.accumulated_ms + max(0.0, (now - st.segment_started_at) * 1000.0)) as f32;
        }
    }
    let shown_secs = st.start_seconds + floor(active_ms / 1000.0) as i64;
    let timer_buf = format_voice_timer(shown_secs);

    // 3. Exact upstream palette
    let panel_bg = if dark { kui_ui::rgb(0x161618) } else { kui_ui::rgb(0xffffff) };
    let border_col = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.08) };
    let shadow_col = if dark { kgpui::hsla(0.0, 0.0, 0.0, 0.44) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.055) };
    let well_bg = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.035) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.03) };
    let bar_col = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.80) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.72) };
    let ink_col = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.86) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.82) };
    let muted_col = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.40) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.40) };
    let key_bg = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.06) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.045) };
    let sep_col = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.08) };
    let rec_red = kui_ui::rgb(0xe5484d);
    let purple_c = kui_ui::rgb(0x8b5cf6);

    let bar_tint = match voice_phase {
        Transcribing => kui::pro_mix_color(bar_col, purple_c, 0.48),
        Done => kui::pro_mix_color(bar_col, p.green, 0.55),
        Recording => kui::pro_mix_color(bar_col, kui_ui::rgb(0xa855f7), boost_t * 0.28),
        Paused => kui::pro_mix_color(bar_col, kui_ui::rgb(0xa855f7), boost_t * 0.28),
    };

    // 4. Breathing / morphing indicator (uses animated pro_check_draw on Done!)
    let rec_hovered = ui.is_hovered(rec_id);
    var dot_alpha: f32 = 1.0;
    match voice_phase {
        Paused => { dot_alpha = 0.88; },
        Transcribing => {
            dot_alpha = 0.65 + 0.35 * cos((total_elapsed_s / 0.55) * TAU);
        },
        Done => { dot_alpha = 1.0; },
        Recording => {
            if moving {
                dot_alpha = 0.675 + 0.325 * cos((total_elapsed_s / 1.6) * TAU);
            }
        },
    }
    let dot_color = match voice_phase {
        Paused => p.amber,
        Transcribing => purple_c,
        Done => p.green,
        Recording => rec_red,
    };

    var rec_indicator = kui_ui::div(ui);
    match voice_phase {
        Done => {
            rec_indicator = kui::pro_check_draw(ui, kui_ui::eid_child(st.id, "done-chk"), true, 12.0, false, p.green);
        },
        Paused => {
            rec_indicator = kui::pro_icon(ui, kui::ProIcon.Play, 10.0, dot_color);
        },
        Transcribing => {
            rec_indicator = kui_ui::div(ui).size(6.5).rounded_full().bg(dot_color.opacity(dot_alpha));
        },
        Recording => {
            if rec_hovered {
                rec_indicator = kui::pro_icon(ui, kui::ProIcon.Pause, 10.0, rec_red);
            } else {
                rec_indicator = kui_ui::div(ui).size(6.0).rounded_full().bg(dot_color.opacity(dot_alpha));
            }
        },
    }

    let rec_aria = if st.paused { kui::tr(ui, "Resume dictation", "继续听写") } else { kui::tr(ui, "Pause dictation", "暂停听写") };
    let rec_bg = if rec_hovered { p.hover } else { kgpui::transparent_black() };
    let rec_btn = kui_ui::div(ui)
        .id_u64(rec_id)
        .role(kgpui::Role.Button)
        .aria_label(rec_aria)
        .tab_index(0)
        .focus_ring(p.focus)
        .cursor_pointer()
        .flex_none()
        .ml(-4.0)
        .min_w(46.0)
        .h(24.0)
        .px_pad(5.0)
        .rounded(6.0)
        .bg(rec_bg)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(
            kui_ui::div(ui)
                .w(12.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(rec_indicator)
        )
        .child(
            kui_ui::text_el(ui, timer_buf)
                .text_size(12.0)
                .line_height(16.0)
                .font_medium()
                .text_color(ink_col)
                .whitespace_nowrap()
        );

    var done_label: const u8[:] = kui::tr(ui, "Done", "完成");
    var done_color = ink_col;
    match voice_phase {
        Transcribing => {
            done_label = kui::tr(ui, "Transcribing…", "转写中…");
            done_color = purple_c;
        },
        Done => {
            done_label = kui::tr(ui, "Saved", "已保存");
            done_color = p.green;
        },
        Recording => {},
        Paused => {},
    }

    let done_hov = ui.is_hovered(done_id);
    let compact = ui.viewport_w < 370.0;
    var done_btn = kui_ui::div(ui)
        .id_u64(done_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Done", "完成"))
        .tab_index(0)
        .focus_ring(p.focus)
        .cursor_pointer()
        .flex_none()
        .h(24.0)
        .px_pad(5.0)
        .rounded(6.0)
        .bg(if done_hov { p.hover } else { kgpui::transparent_black() })
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(kui::pro_swap_label(ui, kui_ui::eid_child(st.id, "done-lbl"), done_label, 12.0, done_color, true));
    if !compact {
        done_btn = done_btn
            .child(
                kui_ui::div(ui)
                    .ml(2.0)
                    .flex_none()
                    .child(render_kbd_cap(ui, "⌥", true, key_bg, muted_col))
            )
            .child(render_kbd_cap(ui, "Space", false, key_bg, muted_col));
    }

    let cancel_hov = ui.is_hovered(cancel_id);
    var cancel_btn = kui_ui::div(ui)
        .id_u64(cancel_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Cancel", "取消"))
        .tab_index(0)
        .focus_ring(p.focus)
        .cursor_pointer()
        .flex_none()
        .h(24.0)
        .px_pad(5.0)
        .rounded(6.0)
        .bg(if cancel_hov { p.hover } else { kgpui::transparent_black() })
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Cancel", "取消"))
                .text_size(12.0)
                .line_height(16.0)
                .font_medium()
                .text_color(muted_col)
                .whitespace_nowrap()
        );
    if !compact {
        cancel_btn = cancel_btn.child(
            kui_ui::div(ui)
                .ml(2.0)
                .flex_none()
                .child(render_kbd_cap(ui, "Esc", false, key_bg, muted_col))
        );
    }

    let footer = kui_ui::div(ui)
        .relative()
        .h(36.0)
        .px_pad(10.0)
        .flex_row()
        .items_center()
        .gap(if compact { 8.0 } else { 12.0 })
        .child(rec_btn)
        .child(kui_ui::div(ui).w(1.0).h(12.0).bg(sep_col).flex_none())
        .child(done_btn)
        .child(cancel_btn);

    // Responsive panel width (zero horizontal overflow at 320px/390px mobile!)
    let panel_w: f32 = min(468.0, max(280.0, ui.viewport_w - 24.0));
    let panel_h: f32 = 126.0;
    let well_w: f32 = panel_w - 12.0;
    let well_h: f32 = 80.0;

    let well_interactive = kui_ui::div(ui)
        .id_u64(well_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Voice loudness waveform", "语音音量波形"))
        .tab_index(0)
        .focus_ring(p.focus)
        .cursor_pointer()
        .relative()
        .w(well_w)
        .h(well_h)
        .flex_none()
        .child(render_well_canvas(ui, well_w, well_h, well_bg, bar_tint, moving, active_ms, eff_loudness, st.custom_bars[..]));

    let panel = kui_ui::div(ui)
        .relative()
        .w(panel_w)
        .h(panel_h)
        .pt(6.0)
        .pl(6.0)
        .pr(6.0)
        .pb(2.0)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .child(render_fading_panel_canvas(ui, panel_w, panel_h, panel_bg, border_col, shadow_col))
        )
        .child(well_interactive)
        .child(footer);

    // 5. Drifting blue-purple-pink radial under-glow (`top(114) 376x68` scaled proportionally)
    let drift_x = if moving { 6.0 - 6.0 * cos((total_elapsed_s / 9.0) * PI) } else { 0.0 };
    let base_glow: f32 = if dark { 0.50 } else { 0.68 };
    let glow_opacity = max(0.15, min(0.88, base_glow * (1.0 - 0.35 * state_t) + 0.18 * boost_t));
    let glow_blue = if dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0190fe) };
    let glow_purple = if dark { kui_ui::rgb(0xb98af0) } else { kui_ui::rgb(0xa651f0) };
    let glow_pink = if dark { kui_ui::rgb(0xf06db5) } else { kui_ui::rgb(0xee3e9e) };
    let g_sc = panel_w / 468.0;

    let glow_layer = kui_ui::div(ui)
        .absolute()
        .left(8.0 * g_sc + drift_x)
        .top(114.0)
        .w(376.0 * g_sc)
        .h(68.0)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(4.0)
                .child(kui_ui::radial_glow_el(ui, 180.0 * g_sc, 60.0, glow_blue.opacity(0.56 * glow_opacity)))
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(98.0 * g_sc)
                .top(2.0)
                .child(kui_ui::radial_glow_el(ui, 184.0 * g_sc, 60.0, glow_purple.opacity(0.52 * glow_opacity)))
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(198.0 * g_sc)
                .top(2.0)
                .child(kui_ui::radial_glow_el(ui, 174.0 * g_sc, 58.0, glow_pink.opacity(0.48 * glow_opacity)))
        );

    let stack = kui_ui::div(ui)
        .relative()
        .w(panel_w)
        .pt(20.0)
        .pb(52.0)
        .child(glow_layer)
        .child(panel);

    kui_ui::div(ui)
        .id_u64(st.id)
        .aria_label(kui::tr(ui, "Voice dictation panel", "语音听写面板"))
        .tab_index(0)
        .focus_ring(p.focus)
        .rounded(14.0)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .overflow_hidden()
        .child(stack)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid0 = kui_ui::eid_hash("demo:voice_capture:main");
    let sid1 = kui_ui::eid_hash("demo:voice_capture:time");
    var st = new("voice-capture");
    {
        let r0 .= ui.state_of(sid0);
        if r0.initialized {
            st.playing = (r0.int_val & 1) != 0;
            st.paused = ((r0.int_val >> 1) & 1) != 0;
            st.amp_slide = r0.primary_slide;
            st.boost_slide = r0.secondary_slide;
            st.state_slide = r0.hover_slide;
            st.accumulated_ms = r0.float_val;
            st.confirmed_at = r0.clock.start_secs;
            st.boost_at = r0.clock2.start_secs;
        }
    }
    {
        let r1 .= ui.state_of(sid1);
        if r1.initialized {
            st.started_at = r1.clock.start_secs;
            st.segment_started_at = r1.clock2.start_secs;
        }
    }
    let el = render_voice_capture(st, ui);
    {
        let r0 .= ui.state_of(sid0);
        r0.initialized = true;
        r0.int_val = (if st.playing { 1 } else { 0 }) | (if st.paused { 2 } else { 0 });
        r0.primary_slide = st.amp_slide;
        r0.secondary_slide = st.boost_slide;
        r0.hover_slide = st.state_slide;
        r0.float_val = st.accumulated_ms as f32;
        r0.clock.start_secs = st.confirmed_at;
        r0.clock2.start_secs = st.boost_at;
    }
    {
        let r1 .= ui.state_of(sid1);
        r1.initialized = true;
        r1.clock.start_secs = st.started_at;
        r1.clock2.start_secs = st.segment_started_at;
    }
    el
}
