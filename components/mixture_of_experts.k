// MixtureOfExperts — Sparse expert routing diagram with live probability bars,
// multi-row responsive expert grid, S-curve packets, load balance bar, and full keyboard nav.
// Exact 1:1 pure-K port of KUI registry/src/components/mixture_of_experts.rs
// and apps/story/src/extra_story/mixture_of_experts.rs.

namespace kui_mixture_of_experts;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

struct MoeExpert {
    id: u8[..48] = [],
    name: u8[..48] = [],
    handles: u8[..96] = [],
}

struct MoeToken {
    text: u8[..48] = [],
    scores: f32[..32] = [],
}

struct MoeChoice {
    expert: i64 = 0,
    weight: f32 = 0.0,
    dropped: bool = false,
}

struct MoeRoute {
    token: i64 = 0,
    choices: MoeChoice[..8] = [],
}

enum MoeEventKind {
    None,
    Route,
    TopKChanged,
    PlaybackChanged,
}

struct MoeEvent {
    kind: MoeEventKind = MoeEventKind.None,
    top_k: i64 = 0,
    paused: bool = false,
    route_token: i64 = -1,
}

enum Pin {
    None,
    Token,
    Expert,
}

struct MixtureOfExperts {
    experts: MoeExpert[..16] = [],
    tokens: MoeToken[..32] = [],
    routes: MoeRoute[..32] = [],
    loads: i64[..16] = [],
    has_capacity: bool = false,
    capacity: i64 = 0,
    top_k: i64 = 2,
    capacity_factor: f32 = 1.0,
    index: i64 = 0,
    elapsed: f32 = 0.0,
    last_frame_secs: f64 = 0.0,
    has_last_frame: bool = false,
    visible: bool = true,
    paused: bool = false,
    hovered: bool = false,
    pin_kind: Pin = Pin.None,
    pin_index: i64 = 0,
    simulated: bool = false,
    has_total_parameters: bool = false,
    total_parameters: f64 = 0.0,
    shared_parameters: f64 = 0.0,
    expert_parameters: f64 = 0.0,
    last_event: MoeEvent = MoeEvent {},
    demo_zh: bool = false,
}

fn cpy48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 96);
    while i < n { dst.push(s[i]); i += 1; }
}

fn moe_expert_new(id: const u8[:], name: const u8[:], handles: const u8[:]) -> MoeExpert {
    var ex = MoeExpert {};
    cpy48(ex.id, id);
    cpy48(ex.name, name);
    cpy96(ex.handles, handles);
    ex
}

fn moe_token_new(text: const u8[:], scores: const f32[:]) -> MoeToken {
    var tok = MoeToken {};
    cpy48(tok.text, text);
    tok.scores.resize(scores.len, 0.0);
    var i: i64 = 0;
    while i < scores.len { tok.scores[i] = scores[i]; i += 1; }
    tok
}

fn clone_experts(src: const MoeExpert[:]) -> MoeExpert[..16] {
    var out: MoeExpert[..16] = [];
    let n = min(src.len, 16);
    out.resize(n, MoeExpert {});
    var i: i64 = 0;
    while i < n { out[i] = src[i]; i += 1; }
    out
}

fn clone_tokens(src: const MoeToken[:]) -> MoeToken[..32] {
    var out: MoeToken[..32] = [];
    let n = min(src.len, 32);
    out.resize(n, MoeToken {});
    var i: i64 = 0;
    while i < n {
        out[i].text = src[i].text;
        let sn = min(src[i].scores.len, 32);
        out[i].scores.resize(sn, 0.0);
        var j: i64 = 0;
        while j < sn {
            out[i].scores[j] = src[i].scores[j];
            j += 1;
        }
        i += 1;
    }
    out
}

fn recompute(st: MixtureOfExperts&) {
    let n = st.experts.len;
    if n == 0 || !is_finite(st.capacity_factor) {
        st.has_capacity = false;
        st.capacity = 0;
    } else {
        st.has_capacity = true;
        let raw = ((st.tokens.len as f32) * st.top_k / n) * st.capacity_factor;
        st.capacity = ceil(raw) as i64;
    }
    st.loads.resize(n, 0);
    var i: i64 = 0;
    while i < n { st.loads[i] = 0; i += 1; }
    st.routes.resize(st.tokens.len, MoeRoute {});

    var ti: i64 = 0;
    while ti < st.tokens.len {
        var top0_idx: i64 = -1;
        var top0_val: f32 = -1.0;
        var top1_idx: i64 = -1;
        var top1_val: f32 = -1.0;

        var ei: i64 = 0;
        while ei < n {
            if ei < st.tokens[ti].scores.len {
                let v = st.tokens[ti].scores[ei];
                if is_finite(v) && v > 0.0 {
                    // Strict `>` breaks ties deterministically in favor of lower expert index
                    if top0_idx < 0 || v > top0_val {
                        top1_idx = top0_idx;
                        top1_val = top0_val;
                        top0_idx = ei;
                        top0_val = v;
                    } else if top1_idx < 0 || v > top1_val {
                        top1_idx = ei;
                        top1_val = v;
                    }
                }
            }
            ei += 1;
        }

        var chosen_idx: i64[..2] = [];
        var chosen_val: f32[..2] = [];
        let lim = min(st.top_k, n);
        if top0_idx >= 0 && lim >= 1 {
            chosen_idx.push(top0_idx);
            chosen_val.push(top0_val);
        }
        if top1_idx >= 0 && lim >= 2 {
            chosen_idx.push(top1_idx);
            chosen_val.push(top1_val);
        }

        var sum: f64 = 0.0;
        var ci: i64 = 0;
        while ci < chosen_val.len { sum += chosen_val[ci]; ci += 1; }

        var route = MoeRoute { token: ti, .. };
        route.choices.resize(chosen_idx.len, MoeChoice {});
        ci = 0;
        while ci < chosen_idx.len {
            let ex = chosen_idx[ci];
            let dropped = st.has_capacity && st.loads[ex] >= st.capacity;
            if !dropped { st.loads[ex] += 1; }
            let w: f32 = if sum > 0.0 { (chosen_val[ci] / sum) as f32 } else { 0.0 };
            route.choices[ci] = MoeChoice { expert: ex, weight: w, dropped: dropped };
            ci += 1;
        }
        st.routes[ti] = route;
        ti += 1;
    }
}

fn new(experts: const MoeExpert[:], tokens: const MoeToken[:]) -> MixtureOfExperts {
    var st = MixtureOfExperts {
        top_k: 2,
        capacity_factor: 1.0,
        visible: true,
        ..
    };
    st.experts = clone_experts(experts);
    st.tokens = clone_tokens(tokens);
    recompute(st);
    st
}

fn with_simulated(st: MixtureOfExperts, simulated: bool) -> MixtureOfExperts {
    MixtureOfExperts { simulated: simulated, ..st }
}

fn with_parameters(st: MixtureOfExperts, total: f64, shared: f64, per_expert: f64) -> MixtureOfExperts {
    if is_finite(total) && total >= 0.0
        && is_finite(shared) && shared >= 0.0
        && is_finite(per_expert) && per_expert >= 0.0 {
        return MixtureOfExperts {
            has_total_parameters: true,
            total_parameters: total,
            shared_parameters: shared,
            expert_parameters: per_expert,
            ..st
        };
    }
    st
}

fn with_capacity_factor(st: MixtureOfExperts, factor: f32) -> MixtureOfExperts {
    var out = st;
    if is_nan(factor) || factor < 0.0 {
        out.capacity_factor = 1.0;
    } else {
        out.capacity_factor = factor;
    }
    recompute(out);
    out
}

fn set_data(st: MixtureOfExperts&, experts: const MoeExpert[:], tokens: const MoeToken[:]) {
    st.experts = clone_experts(experts);
    st.tokens = clone_tokens(tokens);
    st.pin_kind = Pin.None;
    st.index = 0;
    st.elapsed = 0.0;
    st.has_last_frame = false;
    recompute(st);
}

fn set_visible(st: MixtureOfExperts&, visible: bool) {
    if st.visible != visible {
        st.visible = visible;
        st.has_last_frame = false;
    }
}

fn set_paused(st: MixtureOfExperts&, paused: bool) {
    if st.paused != paused {
        st.paused = paused;
        st.has_last_frame = false;
        st.last_event = MoeEvent { kind: MoeEventKind.PlaybackChanged, paused: paused, .. };
    }
}

fn set_top_k(st: MixtureOfExperts&, k: i64) {
    let clamped = max(1, min(2, k));
    if st.top_k != clamped {
        st.top_k = clamped;
        st.pin_kind = Pin.None;
        st.index = 0;
        st.elapsed = 0.0;
        st.has_last_frame = false;
        recompute(st);
        st.last_event = MoeEvent { kind: MoeEventKind.TopKChanged, top_k: clamped, .. };
    }
}

fn tile_mark(ex: const MoeExpert&) -> u8[..16] {
    var out: u8[..16] = [];
    if ex.id == "code" { out.append("</>"); return out; }
    if ex.id == "numbers" { out.append("#"); return out; }
    if ex.id == "punctuation" { out.append("“ ”"); return out; }
    if ex.id == "names" { out.append("Aa"); return out; }
    if ex.id == "grammar" { out.append("¶"); return out; }
    if ex.id == "verbs" { out.append("↗"); return out; }
    if ex.id == "dates" { out.append("01"); return out; }
    if ex.id == "symbols" { out.append("Σ"); return out; }
    if ex.name.len > 0 {
        let _, nxt = kui_ui::utf8_next(ex.name, 0);
        var i: i64 = 0;
        let lim = min(nxt, 16);
        while i < lim { out.push(ex.name[i]); i += 1; }
        return out;
    }
    out.append("?");
    out
}

fn expert_position(index: i64, count: i64, columns: i64, center: f32, height: f32) -> f32, f32 {
    let row = index / columns;
    let rem = max(0, count - row * columns);
    let in_row = max(1, min(rem, columns));
    let x_frac = ((index % columns) as f32) / in_row + 0.5 / in_row;
    let y_frac = (center + row * 52.0) / height;
    return x_frac, y_frac;
}

fn curve_point(ax: f32, ay: f32, bx: f32, by: f32, t_raw: f32) -> kgpui::Point {
    let t = kui_ui::clamp01(t_raw);
    let eased = t * t * (3.0 - 2.0 * t);
    kui_ui::point(ax + (bx - ax) * eased, ay + (by - ay) * t)
}

fn paint_curve(dl: kui_ui::DrawList&, ax: f32, ay: f32, bx: f32, by: f32, col: kgpui::Hsla) {
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(ax, ay));
    var i: i64 = 1;
    while i <= 24 {
        let pt = curve_point(ax, ay, bx, by, i / 24.0);
        pb.line_to(pt);
        i += 1;
    }
    pb.stroke_into(dl, 1.0, col, true);
}

fn paint_packet(dl: kui_ui::DrawList&, pos: kgpui::Point, col: kgpui::Hsla) {
    var core = kui_ui::PathBuilder { .. };
    core.add_circle(pos.x, pos.y, 3.0, 16);
    core.fill_into(dl, col);
}

fn find_choice_rank(route: const MoeRoute&, expert_idx: i64) -> i64 {
    var r: i64 = 0;
    while r < route.choices.len {
        if route.choices[r].expert == expert_idx { return r; }
        r += 1;
    }
    -1
}

fn fmt_one_dec(v: f64) -> u8[..20] {
    var out: u8[..20] = [];
    let tenths = round(v * 10.0) as i64;
    let whole = tenths / 10;
    let frac = abs(tenths % 10);
    let s = str(whole, ".", frac);
    var i: i64 = 0;
    while i < min(s.len, 20) { out.push(s[i]); i += 1; }
    out
}

fn fmt_int_pct(w: f32) -> u8[..12] {
    var out: u8[..12] = [];
    let pct = round(w * 100.0) as i64;
    let s = str(pct, "%");
    var i: i64 = 0;
    while i < min(s.len, 12) { out.push(s[i]); i += 1; }
    out
}

fn render(st: MixtureOfExperts&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark || ui.dark_mode;
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let count = st.tokens.len;
    let expert_count = st.experts.len;
    let stage_id = kui_ui::eid_hash("moe-stage");
    let play_id = kui_ui::eid_hash("moe-play");
    let tok_base = kui_ui::eid_hash("moe-token");
    let exp_base = kui_ui::eid_hash("moe-expert");
    let k1_id = kui_ui::eid_hash("moe-k-1");
    let k2_id = kui_ui::eid_hash("moe-k-2");

    st.last_event = MoeEvent {};

    // Top 1 / Top 2 click & keyboard handling
    if ui.was_clicked(k1_id) { set_top_k(st, 1); }
    if ui.was_clicked(k2_id) { set_top_k(st, 2); }
    if ui.is_focused(k1_id) || ui.is_focused(k2_id) {
        if ui.key_pressed_named("Left") || ui.key_pressed_named("Home") {
            set_top_k(st, 1);
            ui.set_focus(k1_id);
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("End") {
            set_top_k(st, 2);
            ui.set_focus(k2_id);
        } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
            set_top_k(st, if ui.is_focused(k1_id) { 1 } else { 2 });
        }
    }

    if ui.was_clicked(play_id) {
        set_paused(st, !st.paused);
    }

    // Token & expert clicks and full keyboard navigation (also tracks focus-within!)
    var focus_within = false;
    var ti: i64 = 0;
    while ti < count {
        let tid = kui_ui::eid_index(tok_base, ti);
        if ui.was_clicked(tid) {
            if st.pin_kind == Pin.Token && st.pin_index == ti {
                st.pin_kind = Pin.None;
            } else {
                st.pin_kind = Pin.Token;
                st.pin_index = ti;
            }
            st.has_last_frame = false;
        }
        if ui.is_focused(tid) {
            focus_within = true;
            if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
                if st.pin_kind == Pin.Token && st.pin_index == ti { st.pin_kind = Pin.None; }
                else { st.pin_kind = Pin.Token; st.pin_index = ti; }
                st.has_last_frame = false;
            } else if ui.key_pressed_named("Escape") {
                st.pin_kind = Pin.None;
                st.has_last_frame = false;
            } else {
                var nxt: i64 = -1;
                if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") { nxt = (ti + count - 1) % count; }
                else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") { nxt = (ti + 1) % count; }
                else if ui.key_pressed_named("Home") { nxt = 0; }
                else if ui.key_pressed_named("End") { nxt = count - 1; }
                if nxt >= 0 {
                    st.pin_kind = Pin.Token;
                    st.pin_index = nxt;
                    st.has_last_frame = false;
                    ui.set_focus(kui_ui::eid_index(tok_base, nxt));
                    break;
                }
            }
        }
        ti += 1;
    }

    var ei: i64 = 0;
    while ei < expert_count {
        let exid = kui_ui::eid_index(exp_base, ei);
        if ui.was_clicked(exid) {
            if st.pin_kind == Pin.Expert && st.pin_index == ei {
                st.pin_kind = Pin.None;
            } else {
                st.pin_kind = Pin.Expert;
                st.pin_index = ei;
            }
            st.has_last_frame = false;
        }
        if ui.is_focused(exid) {
            focus_within = true;
            if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
                if st.pin_kind == Pin.Expert && st.pin_index == ei { st.pin_kind = Pin.None; }
                else { st.pin_kind = Pin.Expert; st.pin_index = ei; }
                st.has_last_frame = false;
            } else if ui.key_pressed_named("Escape") {
                st.pin_kind = Pin.None;
                st.has_last_frame = false;
            } else {
                var nxt: i64 = -1;
                if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") { nxt = (ei + expert_count - 1) % expert_count; }
                else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") { nxt = (ei + 1) % expert_count; }
                else if ui.key_pressed_named("Home") { nxt = 0; }
                else if ui.key_pressed_named("End") { nxt = expert_count - 1; }
                if nxt >= 0 {
                    st.pin_kind = Pin.Expert;
                    st.pin_index = nxt;
                    st.has_last_frame = false;
                    ui.set_focus(kui_ui::eid_index(exp_base, nxt));
                    break;
                }
            }
        }
        ei += 1;
    }

    // Update hover state BEFORE evaluating playing (no 1-frame lag)
    st.hovered = ui.is_hovered(stage_id);
    let playing = st.visible && !st.paused && !st.hovered && !focus_within && st.pin_kind == Pin.None && !reduced && count > 0;
    let now = kui_ui::now_secs();
    let cycle: f32 = 2.2;
    if playing {
        if !st.has_last_frame {
            st.has_last_frame = true;
            st.last_frame_secs = now;
        }
        let dt = min(0.1, max(0.0, now - st.last_frame_secs)) as f32;
        st.last_frame_secs = now;
        st.elapsed += dt;
        if st.elapsed >= cycle {
            st.elapsed -= cycle;
            st.index = (st.index + 1) % count;
            st.last_event = MoeEvent { kind: MoeEventKind.Route, route_token: st.index, .. };
        }
        ui.request_animation_frame();
    } else {
        st.last_frame_secs = now;
        st.has_last_frame = true;
    }

    let cur_idx = if st.pin_kind == Pin.Token && count > 0 {
        min(st.pin_index, count - 1)
    } else if count > 0 {
        min(st.index, count - 1)
    } else { 0 };

    let phase = if reduced { 1.0 } else { kui_ui::clamp01(st.elapsed / cycle) };
    let gate: f32 = 0.5 / cycle;
    let expert_at: f32 = 1.16 / cycle;
    let out_at: f32 = 1.86 / cycle;

    let rank0_col = if dark { kui_ui::rgb(0x60a5fa) } else { kui_ui::rgb(0x2379b9) };
    let rank1_col = if dark { kui_ui::rgb(0xb995ed) } else { kui_ui::rgb(0x7839a5) };

    var shown_loads: i64[>..] = [];
    shown_loads.resize(expert_count, 0);
    let shown_count = if reduced && st.pin_kind == Pin.None {
        st.routes.len
    } else {
        min(st.routes.len, cur_idx + (if phase >= out_at || st.pin_kind != Pin.None { 1 } else { 0 }))
    };
    var ri: i64 = 0;
    while ri < shown_count {
        var ci: i64 = 0;
        while ci < st.routes[ri].choices.len {
            let ch = st.routes[ri].choices[ci];
            if !ch.dropped && ch.expert >= 0 && ch.expert < shown_loads.len {
                shown_loads[ch.expert] += 1;
            }
            ci += 1;
        }
        ri += 1;
    }

    // Header: Top 1 / Top 2 mode switcher (Tone::Surface) + active params (only if has_total_parameters) + Play/Pause
    var modes = kui_ui::div(ui).role(kgpui::Role.Group).flex_row().items_center().gap(4.0).flex_none();
    var k: i64 = 1;
    while k <= 2 {
        let active_k = st.top_k == k;
        let kid = if k == 1 { k1_id } else { k2_id };
        let klbl = str(kui::tr(ui, "Top ", "前 "), k);
        modes = modes.child(
            kui_ui::div(ui)
                .id_u64(kid)
                .role(kgpui::Role.Button)
                .aria_label(klbl)
                .selected(active_k)
                .tab_index(0)
                .h(32.0)
                .px_pad(10.0)
                .rounded(rad)
                .bg(if active_k { p.bright } else { p.panel })
                .hover_bg(if active_k { kui::primary_hover(p, 0.12) } else { p.hover })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, klbl).text_size(14.0).font_medium().text_color(if active_k { p.inverse } else { p.ink }).whitespace_nowrap())
        );
        k += 1;
    }

    let play_lbl = if st.paused { kui::tr(ui, "Play", "播放") } else { kui::tr(ui, "Pause", "暂停") };
    let play_btn = kui_ui::div(ui)
        .id_u64(play_id)
        .role(kgpui::Role.Button)
        .aria_label(play_lbl)
        .selected(st.paused)
        .tab_index(0)
        .size(32.0)
        .rounded(rad)
        .bg(p.panel)
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::glyph_icon(ui, if st.paused { kui::Glyph.Play } else { kui::Glyph.Pause }, 14.0, p.ink));

    var hdr_right = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(10.0);
    if st.has_total_parameters {
        let active_params = st.shared_parameters + st.top_k * st.expert_parameters;
        let active_str = str(
            fmt_one_dec(active_params), "B / ", fmt_one_dec(st.total_parameters), "B ",
            kui::tr(ui, "active", "激活"),
        );
        hdr_right = hdr_right.child(kui_ui::text_el(ui, active_str).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
    }
    hdr_right = hdr_right.child(play_btn);

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(modes)
        .child(hdr_right);

    // Multi-row responsive stage layout matching Rust
    let compact_pad = ui.viewport_w < 552.0;
    let card_pad: f32 = if compact_pad { 16.0 } else { 24.0 };
    let measured_sw = ui.bounds_of(stage_id).size.width;
    let width = if measured_sw > 40.0 {
        measured_sw
    } else {
        max(180.0, min(619.0, ui.viewport_w - card_pad * 2.0 - 32.0))
    };
    let columns = max(1, min(8, floor(width / 55.0) as i64));
    let rows = (max(1, expert_count) + columns - 1) / columns;
    let score_height = (rows as f32) * 60.0 + 10.0;
    let expert_center = 80.0 + score_height;
    let stage_height = expert_center + rows * 52.0 + 29.0;

    let input_y = 21.0;
    let router_y = 49.0;
    let output_y = stage_height - 18.0;

    let has_route = cur_idx < st.routes.len;
    let cur_route = if has_route { st.routes[cur_idx] } else { MoeRoute {} };
    let has_tok = cur_idx < count;
    let tok_text: const u8[:] = if has_tok { st.tokens[cur_idx].text } else { "—" };

    // Canvas: 1px S-curves + 6x6 solid packet dots
    var dl = kui_ui::DrawList { .. };
    let cx = width * 0.5;
    paint_curve(dl, cx, input_y, cx, router_y, p.line);

    ei = 0;
    while ei < expert_count {
        let xf, yf = expert_position(ei, expert_count, columns, expert_center, stage_height);
        let ex = width * xf;
        let ey = stage_height * yf;
        let rnk = if has_route { find_choice_rank(cur_route, ei) } else { -1 };
        var col = p.line;
        if rnk >= 0 {
            let ch = cur_route.choices[rnk];
            if ch.dropped { col = p.danger.opacity(0.70); }
            else { col = (if rnk == 0 { rank0_col } else { rank1_col }).opacity(0.78); }
        }
        paint_curve(dl, cx, router_y, ex, ey, col);
        paint_curve(dl, ex, ey, cx, output_y, col.opacity(if rnk >= 0 { 0.80 } else { 0.45 }));
        ei += 1;
    }

    if !reduced && phase < out_at && has_route {
        if phase < gate {
            paint_packet(dl, curve_point(cx, input_y, cx, router_y, phase / gate), p.bright);
        } else {
            var rnk: i64 = 0;
            while rnk < cur_route.choices.len {
                let ch = cur_route.choices[rnk];
                if !ch.dropped && ch.expert >= 0 && ch.expert < expert_count {
                    let xf, yf = expert_position(ch.expert, expert_count, columns, expert_center, stage_height);
                    let ex = width * xf;
                    let ey = stage_height * yf;
                    let pkt_col = if rnk == 0 { rank0_col } else { rank1_col };
                    let pos = if phase < expert_at {
                        curve_point(cx, router_y, ex, ey, (phase - gate) / (expert_at - gate))
                    } else {
                        curve_point(ex, ey, cx, output_y, (phase - expert_at) / (out_at - expert_at))
                    };
                    paint_packet(dl, pos, pkt_col);
                }
                rnk += 1;
            }
        }
    }

    var stage = kui_ui::div(ui)
        .id_u64(stage_id)
        .relative()
        .w_full()
        .h(stage_height)
        .child(kui_ui::canvas_el(ui, width, stage_height, dl.vertices));

    // Input & Output labels + pill boxes
    let out_tok_text: const u8[:] = if phase >= out_at { tok_text } else { "—" };
    stage = stage
        .child(kui_ui::div(ui).absolute().left(0.0).top(input_y - 8.0).child(kui_ui::text_el(ui, kui::tr(ui, "Input", "输入")).text_size(12.0).text_color(p.secondary)))
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(cx - 45.0)
                .top(input_y - 14.0)
                .w(90.0)
                .h(28.0)
                .rounded(rad)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, tok_text).text_size(14.0).text_color(p.ink).truncate())
        )
        .child(kui_ui::div(ui).absolute().left(0.0).top(output_y - 8.0).child(kui_ui::text_el(ui, kui::tr(ui, "Output", "输出")).text_size(12.0).text_color(p.secondary)))
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(cx - 45.0)
                .top(output_y - 14.0)
                .w(90.0)
                .h(28.0)
                .rounded(rad)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, out_tok_text).text_size(14.0).text_color(p.ink).truncate())
        );

    // Probability bars box (chunked into rows matching columns!)
    var score_total: f64 = 0.0;
    if has_tok {
        ei = 0;
        while ei < expert_count && ei < st.tokens[cur_idx].scores.len {
            let v = st.tokens[cur_idx].scores[ei];
            if is_finite(v) && v > 0.0 { score_total += v; }
            ei += 1;
        }
    }

    var scores_box = kui_ui::div(ui)
        .absolute()
        .left(0.0)
        .right(0.0)
        .top(49.0)
        .h(score_height)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.stage)
        .py_pad(4.0)
        .flex_col();

    var row_i: i64 = 0;
    while row_i < rows {
        var srow = kui_ui::div(ui).w_full().h(60.0).flex_row().gap(0.0);
        let start_i = row_i * columns;
        let end_i = min(expert_count, start_i + columns);
        var idx = start_i;
        while idx < end_i {
            var raw_sc: f32 = 0.0;
            if has_tok && idx < st.tokens[cur_idx].scores.len {
                let sv = st.tokens[cur_idx].scores[idx];
                if is_finite(sv) && sv > 0.0 { raw_sc = sv; }
            }
            let weight: f32 = if score_total > 0.0 { (raw_sc / score_total) as f32 } else { 0.0 };
            let rnk = if has_route { find_choice_rank(cur_route, idx) } else { -1 };
            let bcol = if rnk >= 0 { if rnk == 0 { rank0_col } else { rank1_col } } else { p.faint };
            let pct_str = fmt_int_pct(weight);
            var bar_track = kui_ui::div(ui).relative().h(34.0).w(4.0).rounded_full().bg(p.line);
            if weight > 0.0 {
                bar_track = bar_track.child(
                    kui_ui::div(ui).absolute().bottom(0.0).w_full().h_pct(kui_ui::clamp01(weight)).rounded_full().bg(bcol)
                );
            }
            srow = srow.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_index(kui_ui::eid_hash("expert-probability"), idx))
                    .aria_label(str(st.experts[idx].name, " ", pct_str))
                    .flex_1()
                    .min_w(0.0)
                    .flex_col()
                    .items_center()
                    .gap(3.0)
                    .child(kui_ui::text_el(ui, pct_str).text_size(11.0).text_color(if rnk >= 0 { p.ink } else { p.secondary }).whitespace_nowrap())
                    .child(bar_track)
            );
            idx += 1;
        }
        scores_box = scores_box.child(srow);
        row_i += 1;
    }
    stage = stage.child(scores_box);

    // Expert tiles positioned in multi-row grid
    ei = 0;
    while ei < expert_count {
        let ex = st.experts[ei];
        let rnk = if has_route { find_choice_rank(cur_route, ei) } else { -1 };
        let sel = rnk >= 0;
        let dropped = sel && cur_route.choices[rnk].dropped;
        let w_val: f32 = if sel { cur_route.choices[rnk].weight } else { 0.0 };
        let rcol = if sel { if rnk == 0 { rank0_col } else { rank1_col } } else { p.line };
        let pinned = st.pin_kind == Pin.Expert && st.pin_index == ei;

        let choice_txt = if rnk == 0 { kui::tr(ui, "First", "首选") }
            else if rnk > 0 { kui::tr(ui, "Second", "次选") }
            else { kui::tr(ui, "Not selected", "未选") };
        let cap = str(
            ex.name, " · ", choice_txt, " · ", shown_loads[ei], " ", kui::tr(ui, "routes", "条路由"),
            if dropped { kui::tr(ui, " · full", " · 已满") } else { "" },
        );

        let xf, yf = expert_position(ei, expert_count, columns, expert_center, stage_height);
        let row = ei / columns;
        let in_row = max(1, min(max(0, expert_count - row * columns), columns));
        let tile_w = max(20.0, min(100.0, width / in_row - 6.0));
        let tx = width * xf - tile_w * 0.5;
        let ty = stage_height * yf - 23.0;

        let border_col = if dropped {
            p.line.blend(p.danger.opacity(0.55))
        } else if pinned || sel {
            rcol
        } else {
            p.line
        };
        let fill_col = if dropped {
            p.danger.opacity(0.70)
        } else if sel {
            rcol.opacity(0.70)
        } else {
            p.secondary.opacity(0.55)
        };
        let mark = tile_mark(ex);

        var tile = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(exp_base, ei))
            .role(kgpui::Role.Button)
            .aria_label(cap)
            .selected(pinned)
            .tab_index(0)
            .absolute()
            .left(tx)
            .top(ty)
            .w(tile_w)
            .h(46.0)
            .px_pad(6.0)
            .rounded(rad)
            .border_1()
            .border_color(border_col)
            .when(dropped) { it.border_dashed() }
            .bg(if pinned { p.tray } else { p.panel })
            .hover_bg(p.hover)
            .flex_col()
            .items_center()
            .justify_center()
            .gap(2.0)
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui_ui::text_el(ui, mark).text_size(12.0).line_height(16.0).text_color(p.ink).whitespace_nowrap())
            .child(
                kui_ui::div(ui).w_full().h(2.0).rounded_full().bg(p.faint.opacity(0.28)).overflow_hidden()
                    .child(kui_ui::div(ui).h_full().w_pct(kui_ui::clamp01(w_val)).rounded_full().bg(fill_col))
            )
            .child(kui_ui::text_el(ui, str(shown_loads[ei])).text_size(11.0).line_height(15.0).text_color(p.secondary));
        stage = stage.child(tile);
        ei += 1;
    }

    // Load balance bar (uses w_pct so it never overflows)
    var total_load: i64 = 0;
    ei = 0;
    while ei < expert_count { total_load += shown_loads[ei]; ei += 1; }
    var bal_bar = kui_ui::div(ui).w_full().h(6.0).flex_row().gap(2.0).rounded_full().bg(p.stage).overflow_hidden();
    if total_load > 0 {
        ei = 0;
        while ei < expert_count {
            if shown_loads[ei] > 0 {
                let frac = (shown_loads[ei] as f32) / total_load;
                let c = if (ei % 2) == 0 { rank0_col.opacity(0.75) } else { rank1_col.opacity(0.75) };
                bal_bar = bal_bar.child(kui_ui::div(ui).h_full().w_pct(frac).rounded_full().bg(c));
            }
            ei += 1;
        }
    }

    // Route description line
    var route_desc: u8[..160] = [];
    if st.pin_kind == Pin.Expert && st.pin_index < expert_count {
        let ex = st.experts[st.pin_index];
        let s = str(ex.name, " — ", ex.handles, " · ", shown_loads[st.pin_index], " ", kui::tr(ui, "routes", "条路由"));
        var i: i64 = 0;
        while i < min(s.len, 160) { route_desc.push(s[i]); i += 1; }
    } else if has_tok && has_route {
        let t_txt = st.tokens[cur_idx].text;
        var s_buf: u8[..160] = [];
        s_buf.append(t_txt);
        s_buf.append(" → ");
        var ci: i64 = 0;
        while ci < cur_route.choices.len {
            let ch = cur_route.choices[ci];
            if ci > 0 { s_buf.append(" + "); }
            if ch.expert >= 0 && ch.expert < expert_count {
                s_buf.append(st.experts[ch.expert].name);
                s_buf.append(" ");
                s_buf.append(fmt_int_pct(ch.weight));
                if ch.dropped { s_buf.append(kui::tr(ui, " (full)", "（已满）")); }
            }
            ci += 1;
        }
        route_desc = s_buf;
    } else {
        let s = kui::tr(ui, "No tokens", "暂无 token");
        var i: i64 = 0;
        while i < min(s.len, 160) { route_desc.push(s[i]); i += 1; }
    }

    // Token strip (14px, pt 16, hover styling, full ARIA)
    var token_strip = kui_ui::div(ui)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Tokens", "Token"))
        .w_full()
        .pt(16.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .gap(6.0);
    ti = 0;
    while ti < count {
        let tok = st.tokens[ti];
        let is_cur = ti == cur_idx;
        let is_pinned = st.pin_kind == Pin.Token && st.pin_index == ti;
        let sel_border = p.faint.blend(p.ink.opacity(0.40));
        token_strip = token_strip.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(tok_base, ti))
                .role(kgpui::Role.Button)
                .aria_label(tok.text)
                .selected(is_pinned)
                .tab_index(0)
                .px_pad(8.0)
                .py_pad(3.0)
                .rounded(6.0)
                .border_1()
                .border_color(if is_pinned || is_cur { sel_border } else { p.line })
                .bg(if is_pinned { p.tray } else if is_cur { p.stage } else { p.panel })
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, tok.text).text_size(14.0).text_color(if is_cur || is_pinned { p.ink } else { p.secondary }).whitespace_nowrap())
        );
        ti += 1;
    }

    var card = kui_ui::div(ui)
        .id("mixture-of-experts")
        .role(kgpui::Role.Group)
        .w_full()
        .max_w(680.0)
        .p(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(16.0)
        .child(header)
        .child(stage)
        .child(
            kui_ui::div(ui).w_full().flex_col().gap(6.0)
                .child(
                    kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().justify_between().gap(8.0)
                        .child(kui_ui::text_el(ui, route_desc).text_size(12.0).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, str(kui::tr(ui, "Load balance", "负载均衡"), " · ", shown_count, "/", count)).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
                )
                .child(bal_bar)
        )
        .child(token_strip);

    if st.simulated {
        card = card.child(
            kui_ui::text_el(ui, kui::tr(ui, "Illustrative routing scores · not live model weights", "示意路由分数 · 非真实模型权重")).text_size(12.0).text_color(p.secondary)
        );
    }

    card
}

var preview_states: MixtureOfExperts[24] = [MixtureOfExperts { .. }; 24];

fn make_demo_token_pair(text: const u8[:], first: i64, second: i64) -> MoeToken {
    var sc: f32[8] = [0.02; 8];
    if first >= 0 && first < 8 { sc[first] = 0.67; }
    if second >= 0 && second < 8 { sc[second] = 0.21; }
    moe_token_new(text, sc)
}

fn build_demo_moe(ui: const kui_ui::Ui&, is_zh: bool) -> MixtureOfExperts {
    var experts: MoeExpert[>..] = [];
    experts.push(moe_expert_new("code", kui::tr(ui, "Code", "代码"), kui::tr(ui, "Identifiers and syntax", "标识符与语法")));
    experts.push(moe_expert_new("numbers", kui::tr(ui, "Numbers", "数字"), kui::tr(ui, "Quantities and operators", "数量与运算符")));
    experts.push(moe_expert_new("punctuation", kui::tr(ui, "Punctuation", "标点"), kui::tr(ui, "Punctuation and delimiters", "标点与分隔符")));
    experts.push(moe_expert_new("names", kui::tr(ui, "Names", "名称"), kui::tr(ui, "Names and entities", "名称与实体")));
    experts.push(moe_expert_new("grammar", kui::tr(ui, "Grammar", "语法"), kui::tr(ui, "Sentence structure", "句子结构")));
    experts.push(moe_expert_new("verbs", kui::tr(ui, "Verbs", "动词"), kui::tr(ui, "Actions and verbs", "动作与动词")));
    experts.push(moe_expert_new("dates", kui::tr(ui, "Dates", "日期"), kui::tr(ui, "Dates and times", "日期与时间")));
    experts.push(moe_expert_new("symbols", kui::tr(ui, "Symbols", "符号"), kui::tr(ui, "Operators and symbols", "运算符与符号")));

    var tokens: MoeToken[>..] = [];
    let maya_sc: f32[8] = [0.04, 0.07, 0.06, 0.46, 0.08, 0.21, 0.03, 0.05];
    tokens.push(moe_token_new("Maya", maya_sc));
    tokens.push(make_demo_token_pair(" paid", 5, 4));
    tokens.push(make_demo_token_pair(" $", 7, 1));
    tokens.push(make_demo_token_pair("1", 1, 7));
    tokens.push(make_demo_token_pair(",", 2, 1));
    tokens.push(make_demo_token_pair("240", 1, 7));
    tokens.push(make_demo_token_pair(" on", 4, 6));
    tokens.push(make_demo_token_pair(" Oct", 6, 3));
    tokens.push(make_demo_token_pair(" 21", 6, 1));
    tokens.push(make_demo_token_pair(",", 2, 4));
    tokens.push(make_demo_token_pair(" then", 4, 5));
    tokens.push(make_demo_token_pair(" ran", 5, 4));
    tokens.push(make_demo_token_pair(" npm", 0, 3));
    tokens.push(make_demo_token_pair(" test", 0, 5));
    tokens.push(make_demo_token_pair(".", 2, 4));

    var st = new(experts, tokens)
        .with_parameters(671.0, 5.0, 16.0)
        .with_capacity_factor(1.0)
        .with_simulated(false);
    st.demo_zh = is_zh;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if kui_ui::begin_demo(ui, "demo:mixture_of_experts:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_moe(ui, is_zh);
    }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let card = render(g_demo, ui);
    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 16.0 })
        .rounded(rad)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(card)
}
