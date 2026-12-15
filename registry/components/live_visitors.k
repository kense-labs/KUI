// LiveVisitors — Realtime visitor counter with rolling odometer, Natural Earth dot-matrix world map,
// live ink pings, floating city callout, SVG country flags, top pages, and conversion feed.
// Source-to-source pure-K port of KUI `registry/src/components/live_visitors.rs` & `extra_story/live_visitors.rs`.

namespace kui_live_visitors;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.phone_flags;
import primitives.presentation;

let STEP_H: f32 = 36.0;
let ROW_H: f32 = 32.0;
let PING_SECS: f32 = 0.90;
let EXPIRE_SECS: f32 = 0.40;
let CITY_SECS: f64 = 2.0;
let ROW_SECS: f32 = 0.28;

enum LiveConnection {
    Live,
    Connecting,
    Reconnecting,
}

enum LivePingKind {
    Arrival,
    Event,
}

struct LiveLocation {
    lat: f32 = 0.0,
    lon: f32 = 0.0,
}

struct LivePage {
    path: u8[..48] = [],
    visitors: i64 = 0,
}

struct LiveVisitorPing {
    id: i64 = 0,
    lat: f32 = 0.0,
    lon: f32 = 0.0,
    city_idx: i64 = -1,
    kind: LivePingKind = LivePingKind.Arrival,
    born_at: f64 = 0.0,
}

struct LiveVisitorEvent {
    id: i64 = 0,
    upgraded: bool = false,
    label_en: u8[..48] = [],
    label_zh: u8[..48] = [],
    city_en: u8[..32] = [],
    city_zh: u8[..32] = [],
    iso: u8[..4] = [],
    lat: f32 = 0.0,
    lon: f32 = 0.0,
    city_idx: i64 = -1,
    age_secs: i64 = 0,
}

struct LiveVisitorsSnapshot {
    count: i64 = 128,
    pages: LivePage[..8] = [],
    pings: LiveVisitorPing[..16] = [],
    events: LiveVisitorEvent[..8] = [],
}

struct LiveVisitorsPaused {
    paused: bool = false,
}

enum Status {
    Live,
    Paused,
    Connecting,
    Reconnecting,
}

struct CityInfo {
    en: const u8[:],
    zh: const u8[:],
    iso: const u8[:],
    lat: f32,
    lon: f32,
}

fn city_info(i: i64) -> CityInfo {
    let idx = ((i % 12) + 12) % 12;
    if idx == 0 { return CityInfo { en: "Berlin", zh: "柏林", iso: "DE", lat: 52.52, lon: 13.405 }; }
    if idx == 1 { return CityInfo { en: "San Francisco", zh: "旧金山", iso: "US", lat: 37.77, lon: -122.42 }; }
    if idx == 2 { return CityInfo { en: "Tokyo", zh: "东京", iso: "JP", lat: 35.68, lon: 139.69 }; }
    if idx == 3 { return CityInfo { en: "London", zh: "伦敦", iso: "GB", lat: 51.51, lon: -0.13 }; }
    if idx == 4 { return CityInfo { en: "Amsterdam", zh: "阿姆斯特丹", iso: "NL", lat: 52.37, lon: 4.9 }; }
    if idx == 5 { return CityInfo { en: "São Paulo", zh: "圣保罗", iso: "BR", lat: -23.55, lon: -46.63 }; }
    if idx == 6 { return CityInfo { en: "Stockholm", zh: "斯德哥尔摩", iso: "SE", lat: 59.33, lon: 18.07 }; }
    if idx == 7 { return CityInfo { en: "New York", zh: "纽约", iso: "US", lat: 40.71, lon: -74.01 }; }
    if idx == 8 { return CityInfo { en: "Paris", zh: "巴黎", iso: "FR", lat: 48.86, lon: 2.35 }; }
    if idx == 9 { return CityInfo { en: "Austin", zh: "奥斯汀", iso: "US", lat: 30.27, lon: -97.74 }; }
    if idx == 10 { return CityInfo { en: "Zürich", zh: "苏黎世", iso: "CH", lat: 47.38, lon: 8.54 }; }
    CityInfo { en: "Bengaluru", zh: "班加罗尔", iso: "IN", lat: 12.97, lon: 77.59 }
}

// Natural Earth 1:110m dot-matrix world map (36 rows x 100 columns): hi (bits 64..99), lo (bits 0..63).
fn land_row_hi_exact(y: i64) -> u64 {
    let hi: u64[36] = [
        0x000000000, 0x000000000, 0x00001fc02, 0x23fffffa0, 0xfffffffff, 0x77fffffff,
        0x041ffffff, 0x061ffffff, 0x003ffffff, 0x000fffffe, 0x0003ffffe, 0x00027fffe,
        0x00047ffff, 0x0000fffff, 0x00007fffc, 0x00001f7e7, 0x00008f1c3, 0x00000e080,
        0x00000a080, 0x000040000, 0x000266000, 0x0010a4000, 0x00f008000, 0x008180000,
        0x002c00000, 0x807f00000, 0x00ffc0000, 0x01ffc0000, 0x01ffc0000, 0x00f040000,
        0x806000000, 0x004000000, 0x100000000, 0x000000000, 0x000000000, 0x000000000,
    ];
    hi[y]
}

fn land_row_lo_exact(y: i64) -> u64 {
    let lo: u64[36] = [
        0x00000ffefe000000, 0x01401fffdc000000, 0x00000ffc01038000, 0x03000ff87cbe43e0,
        0xefe038f963fffff7, 0xff780030b0fffff0, 0xfe610001e0ffe040, 0xfff28003f7ffc000,
        0xfffc00047fffc000, 0xebfc0000ffff0000, 0x4bb780003fff8000, 0xff2300001fff0000,
        0xf01f00000ffe0000, 0xffff800005f80000, 0xffffc00008700000, 0xefffe00004600000,
        0xdfffc00093c00000, 0xffffe00006000000, 0xffffc001e4000000, 0xfffb8003e0000000,
        0x7fe0000ff0000000, 0x1fe0003ff0000000, 0x1fe000fff8000000, 0x1fc000fff0000000,
        0x9fe0007fe0000000, 0xcfe0007fc0000000, 0x4fc0007f80000000, 0x07c0001fc0000000,
        0x0780000fc0000000, 0x00800007c0000000, 0x00000003c0000000, 0x00000000e0000000,
        0x0000000060000000, 0x0000000060000000, 0x0000000040000000, 0x0000000000000000,
    ];
    lo[y]
}

fn land_bit(y: i64, x: i64) -> bool {
    if x < 64 {
        let mask: u64 = 1 << (x as u64);
        return (land_row_lo_exact(y) & mask) != 0;
    }
    let mask: u64 = 1 << ((x - 64) as u64);
    (land_row_hi_exact(y) & mask) != 0
}

struct RowAnim {
    key: u8[..48] = [],
    offset: kui_ui::Slide = kui_ui::Slide {},
    bar: kui_ui::Slide = kui_ui::Slide {},
    visitors: i64 = 0,
}

struct CityCallout {
    active: bool = false,
    city_en: u8[..32] = [],
    city_zh: u8[..32] = [],
    iso: u8[..4] = [],
    lat: f32 = 0.0,
    lon: f32 = 0.0,
    started_at: f64 = 0.0,
    event_id: i64 = -9999,
}

struct LiveVisitors {
    initialized: bool = false,
    id: u8[..48] = [],
    simulate: bool = true,
    displaying_sample: bool = true,
    hide_pause: bool = false,
    page_limit: i64 = 4,
    event_limit: i64 = 4,
    paused: bool = false,
    pause_events: i64 = 0,
    connection: LiveConnection = LiveConnection.Live,
    step: i64 = 0,
    started_at: f64 = 0.0,
    last_tick_at: f64 = 0.0,
    snapshot: LiveVisitorsSnapshot = LiveVisitorsSnapshot {},
    has_pending: bool = false,
    pending: LiveVisitorsSnapshot = LiveVisitorsSnapshot {},
    pending_is_host: bool = false,
    count_roll: kui::RollingNumber = kui::RollingNumber {},
    page_rows: RowAnim[..8] = [],
    callout: CityCallout = CityCallout {},
}

fn set_u8_4(dst: u8[..4]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 4); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 48); while i < n { dst.push(s[i]); i += 1; } }

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn make_page(path: const u8[:], visitors: i64) -> LivePage {
    var pg = LivePage { visitors: visitors };
    set_u8_48(pg.path, path);
    pg
}

fn make_sample_event(id: i64, upgraded: bool, cidx: i64, age_s: i64) -> LiveVisitorEvent {
    let ci = city_info(cidx);
    var ev = LiveVisitorEvent {
        id: id,
        upgraded: upgraded,
        lat: ci.lat,
        lon: ci.lon,
        city_idx: cidx,
        age_secs: age_s,
    };
    if upgraded {
        set_u8_48(ev.label_en, "Upgraded to Pro");
        set_u8_48(ev.label_zh, "已升级到专业版");
    } else {
        set_u8_48(ev.label_en, "Signed up");
        set_u8_48(ev.label_zh, "已注册");
    }
    set_u8_32(ev.city_en, ci.en);
    set_u8_32(ev.city_zh, ci.zh);
    set_u8_4(ev.iso, ci.iso);
    ev
}

fn build_snapshot(step: i64, now: f64) -> LiveVisitorsSnapshot {
    var snap = LiveVisitorsSnapshot {};
    let drift = sin(step * 0.28) * 13.0 + sin(step * 0.09) * 9.0;
    snap.count = round(128.0 + drift) as i64;

    let bases: f64[5] = [31.0, 24.0, 19.0, 12.0, 8.0];
    let paths: (const u8[:])[5] = ["/pricing", "/docs/quickstart", "/", "/changelog", "/blog/realtime-analytics"];
    var i: i64 = 0;
    while i < 5 {
        let delta = sin(step * (0.12 + i * 0.025)) * (3.0 + i)
            + sin(step * (0.22 + i * 0.08)) * (1.0 + i);
        let vis = max(1, round(bases[i] + delta) as i64);
        snap.pages.push(make_page(paths[i], vis));
        i += 1;
    }
    // Sort pages descending by visitors
    var a: i64 = 0;
    while a < snap.pages.len {
        var b = a + 1;
        while b < snap.pages.len {
            if snap.pages[b].visitors > snap.pages[a].visitors {
                let tmp = snap.pages[a];
                snap.pages[a] = snap.pages[b];
                snap.pages[b] = tmp;
            }
            b += 1;
        }
        a += 1;
    }

    // 12 active pings across cities
    let start_n = max(0, step - 11);
    var n = start_n;
    while n <= step {
        let cidx = ((n * 7) + (n / 7)) % 12;
        let ci = city_info(cidx);
        let kind = if (n % 4) == 0 { LivePingKind.Event } else { LivePingKind.Arrival };
        let age_sec = ((step - n) as f64) * 0.6;
        snap.pings.push(LiveVisitorPing { id: n, lat: ci.lat, lon: ci.lon, city_idx: cidx, kind: kind, born_at: now - age_sec });
        n += 1;
    }
    var fill = step;
    while fill < 12 && snap.pings.len < 12 {
        let ci = city_info(fill % 12);
        snap.pings.push(LiveVisitorPing { id: -(fill + 1), lat: ci.lat, lon: ci.lon, city_idx: fill % 12, kind: LivePingKind.Arrival, born_at: now - 3.0 });
        fill += 1;
    }

    // 4 recent conversion events
    let round_n = step / 4;
    let first_r = max(0, round_n - 3);
    var r = round_n;
    while r >= first_r && snap.events.len < 4 {
        let cidx = ((r * 7) + (r / 9)) % 12;
        let age_s = max(0, ((step - r * 4) * 6) / 10);
        snap.events.push(make_sample_event(r, (r % 3) == 1, cidx, age_s));
        if r == 0 { break; }
        r -= 1;
    }
    let init_delays: i64[3] = [16, 38, 60];
    var ii: i64 = 0;
    while ii < 3 && snap.events.len < 4 {
        snap.events.push(make_sample_event(-(ii + 1), ii == 0, ii + 1, init_delays[ii]));
        ii += 1;
    }
    snap
}

fn sync_page_rows(st: LiveVisitors&, reduced: bool) {
    let lim = min(st.page_limit, st.snapshot.pages.len);
    let top_v = if lim > 0 { max(1, st.snapshot.pages[0].visitors) } else { 1 };
    var next_rows: RowAnim[..8] = [];
    var i: i64 = 0;
    while i < lim {
        let pg = st.snapshot.pages[i];
        let target_y = i * STEP_H;
        let target_bar = kui_ui::clamp01((pg.visitors as f32) / top_v);
        var row = RowAnim { key: pg.path, visitors: pg.visitors };
        var found = false;
        var j: i64 = 0;
        while j < st.page_rows.len {
            if st.page_rows[j].key == pg.path {
                row.offset = st.page_rows[j].offset;
                row.bar = st.page_rows[j].bar;
                row.offset.duration(target_y, ROW_SECS, reduced);
                row.bar.duration(target_bar, ROW_SECS, reduced);
                found = true;
                break;
            }
            j += 1;
        }
        if !found {
            row.offset.reset(target_y);
            row.bar.reset(target_bar);
        }
        next_rows.push(row);
        i += 1;
    }
    st.page_rows = next_rows;
}

fn commit_snapshot(st: LiveVisitors&, snap: LiveVisitorsSnapshot, now: f64, reduced: bool, from_host: bool) {
    let prev_top_ev = if st.snapshot.events.len > 0 { st.snapshot.events[0].id } else { -9999 };
    st.snapshot = snap;
    if from_host {
        st.simulate = false;
        st.displaying_sample = false;
    }
    st.count_roll.update(st.snapshot.count, reduced);
    sync_page_rows(st, reduced);
    if st.snapshot.events.len > 0 && st.snapshot.events[0].id != prev_top_ev {
        let top = st.snapshot.events[0];
        st.callout = CityCallout {
            active: true,
            city_en: top.city_en,
            city_zh: top.city_zh,
            iso: top.iso,
            lat: top.lat,
            lon: top.lon,
            started_at: now,
            event_id: top.id,
        };
    } else if from_host && st.snapshot.events.len == 0 {
        st.callout.active = false;
    }
}

fn new_visitors(id: const u8[:] = "live-visitors") -> LiveVisitors {
    let now = kui_ui::now_secs();
    var st = LiveVisitors {
        initialized: true,
        simulate: true,
        displaying_sample: true,
        page_limit: 4,
        event_limit: 4,
        connection: LiveConnection.Live,
        started_at: now,
        last_tick_at: now,
        count_roll: kui::rolling_number_new(128.0, false),
    };
    set_u8_48(st.id, id);
    let snap = build_snapshot(0, now);
    commit_snapshot(st, snap, now, true, false);
    st
}

fn set_snapshot(st: LiveVisitors&, snap: LiveVisitorsSnapshot, now: f64, reduced: bool = false) {
    if !st.initialized {
        st.initialized = true;
        st.started_at = now;
        st.last_tick_at = now;
        st.count_roll = kui::rolling_number_new(snap.count, false);
    }
    if st.paused || st.connection != LiveConnection.Live {
        st.pending = snap;
        st.has_pending = true;
        st.pending_is_host = true;
        return;
    }
    st.has_pending = false;
    commit_snapshot(st, snap, now, reduced, true);
}

fn set_connection(st: LiveVisitors&, conn: LiveConnection, now: f64, reduced: bool = false) {
    st.connection = conn;
    if conn == LiveConnection.Live && !st.paused && st.has_pending {
        let p_snap = st.pending;
        let is_host = st.pending_is_host;
        st.has_pending = false;
        commit_snapshot(st, p_snap, now, reduced, is_host);
    }
}

fn set_paused(st: LiveVisitors&, paused: bool, now: f64, reduced: bool = false) {
    if st.paused == paused { return; }
    st.paused = paused;
    st.pause_events += 1;
    st.last_tick_at = now;
    if !paused && st.connection == LiveConnection.Live && st.has_pending {
        let p_snap = st.pending;
        let is_host = st.pending_is_host;
        st.has_pending = false;
        commit_snapshot(st, p_snap, now, reduced, is_host);
    }
}

fn is_paused(st: const LiveVisitors&) -> bool {
    st.paused
}

fn loc_xy(lat: f32, lon: f32, w: f32, h: f32) -> f32, f32 {
    let nx = (lon + 180.0) / 360.0;
    let ny = kui_ui::clamp01((84.0 - lat) / 144.0);
    return nx * w, ny * h;
}

fn format_age(ui: const kui_ui::Ui&, secs: i64) -> u8[..16] {
    let zh = is_zh(ui);
    var out: u8[..16] = [];
    let s = if secs < 3 {
        str(kui::tr(ui, "now", "刚刚"))
    } else if secs < 60 {
        if zh { str(secs, "秒") } else { str(secs, "s") }
    } else if secs < 3600 {
        let m = secs / 60;
        if zh { str(m, "分") } else { str(m, "m") }
    } else if secs < 86400 {
        let h = secs / 3600;
        if zh { str(h, "时") } else { str(h, "h") }
    } else {
        let d = secs / 86400;
        if zh { str(d, "天") } else { str(d, "d") }
    };
    var i: i64 = 0;
    let n = min(s.len, 16);
    while i < n { out.push(s[i]); i += 1; }
    out
}

fn pause_icon_el(ui: kui_ui::Ui&, paused: bool, ink: kgpui::Hsla) -> kui_ui::El {
    if paused {
        return kui::glyph_icon(ui, kui::Glyph.Play, 14.0, ink);
    }
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.add_rounded_rect(3.0, 2.5, 3.2, 11.0, 1.0, 1.0);
    pb.stroke_into(dl, 1.35, ink, true);
    pb.reset();
    pb.add_rounded_rect(9.8, 2.5, 3.2, 11.0, 1.0, 1.0);
    pb.stroke_into(dl, 1.35, ink, true);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

fn render(st: LiveVisitors&, ui: kui_ui::Ui&) -> kui_ui::El {
    let now = kui_ui::now_secs();
    let reduced = is_reduced(ui);
    let zh = is_zh(ui);
    if !st.initialized {
        st = new_visitors("live-visitors");
        st.started_at = now;
        st.last_tick_at = now;
    }

    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let ring = kui::theme_global().tokens.colors.focus_outline;
    let card_id_str: const u8[:] = if st.id.len > 0 { st.id } else { "live-visitors" };
    let card_eid = kui_ui::eid_hash(card_id_str);
    let measured_w = ui.bounds_of(card_eid).size.width;
    let card_w = if measured_w > 1.0 { measured_w } else { min(640.0, ui.viewport_w) };
    let compact = (card_w - 2.0) <= 520.0;
    let stack_count = card_w < 360.0;

    // Simulation ticks ALWAYS run even when reduced motion is enabled!
    if st.simulate && !st.paused && st.connection == LiveConnection.Live {
        if now - st.last_tick_at >= 0.60 {
            st.last_tick_at = now;
            st.step += 1;
            let next_snap = build_snapshot(st.step, now);
            commit_snapshot(st, next_snap, now, reduced, false);
        }
        ui.request_animation_frame();
    }

    // Expire city callout after CITY_SECS (ticks even under reduced motion)
    if st.callout.active {
        if now - st.callout.started_at >= CITY_SECS {
            st.callout.active = false;
        } else {
            ui.request_animation_frame();
        }
    }

    // Status calculation (Live / Paused / Connecting / Reconnecting)
    let cur_status = if st.connection == LiveConnection.Connecting {
        Status.Connecting
    } else if st.connection == LiveConnection.Reconnecting {
        Status.Reconnecting
    } else if st.paused {
        Status.Paused
    } else {
        Status.Live
    };

    let dot_col = match cur_status {
        .Live => kui_ui::rgb(0x5ac7a1),
        .Reconnecting => kui_ui::rgb(0xd5992d),
        _ => p.faint,
    };
    let status_lbl = match cur_status {
        .Live => kui::tr(ui, "Live", "实时"),
        .Paused => kui::tr(ui, "Paused", "已暂停"),
        .Connecting => kui::tr(ui, "Connecting", "连接中"),
        .Reconnecting => kui::tr(ui, "Reconnecting", "正在重连"),
    };

    // Pause button: 36x36 borderless transparent, keyboard Return/Space, tooltip, aria_toggled
    let pause_id = kui_ui::eid_hash("live-visitors-pause");
    let pause_act = ui.was_clicked(pause_id)
        || (ui.is_focused(pause_id) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
    if !st.hide_pause && pause_act {
        set_paused(st, !st.paused, now, reduced);
    }
    let pause_tip = if st.paused { kui::tr(ui, "Resume live updates", "恢复实时更新") }
        else { kui::tr(ui, "Pause live updates", "暂停实时更新") };
    if !st.hide_pause && ui.is_hovered(pause_id) {
        ui.has_tooltip = true;
        ui.tooltip_text.resize(0);
        ui.tooltip_text.append(pause_tip);
        let pb_b = ui.bounds_of(pause_id);
        ui.tooltip_pos = kui_ui::point(pb_b.origin.x + pb_b.size.width * 0.5, pb_b.origin.y);
    }

    let pulse_t = if cur_status == Status.Live && !reduced {
        let m = (now - st.started_at) - floor((now - st.started_at) / 1.6) * 1.6;
        (m / 1.6) as f32
    } else { 1.0 };

    var dot_wrap = kui_ui::div(ui).w(10.0).h(10.0).relative().flex().items_center().justify_center().flex_none();
    if pulse_t < 0.99 {
        let sp = pulse_t * 4.5;
        dot_wrap = dot_wrap.child(
            kui_ui::div(ui).absolute().left(1.0 - sp).top(1.0 - sp)
                .w(8.0 + sp * 2.0).h(8.0 + sp * 2.0).rounded(12.0)
                .bg(dot_col.opacity((1.0 - pulse_t) * 0.28))
        );
    }
    dot_wrap = dot_wrap.child(kui_ui::div(ui).w(8.0).h(8.0).rounded(4.0).bg(dot_col));

    var right_bar = kui_ui::div(ui).flex().items_center().gap(8.0).flex_none();
    if st.displaying_sample {
        right_bar = right_bar.child(kui_ui::text_el(ui, kui::tr(ui, "Sample data", "样例数据")).text_size(12.0).text_color(p.faint).whitespace_nowrap());
    }
    if !st.hide_pause {
        right_bar = right_bar.child(
            kui_ui::div(ui).id_u64(pause_id)
                .role(kgpui::Role.Button).aria_label(pause_tip).tab_index(0)
                .aria_toggled(if st.paused { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .w(36.0).h(36.0).rounded(rad)
                .bg(kgpui::transparent_black()).hover_bg(p.hover).focus_ring(ring)
                .flex().items_center().justify_center().cursor_pointer().flex_none()
                .child(pause_icon_el(ui, st.paused, p.secondary))
        );
    }

    let top_bar = kui_ui::div(ui).w_full().flex().items_center().justify_between().gap(8.0)
        .child(
            kui_ui::div(ui).flex().items_center().gap(8.0)
                .child(dot_wrap)
                .child(kui_ui::text_el(ui, status_lbl).text_size(13.0).text_color(p.secondary).whitespace_nowrap())
        )
        .child(right_bar);

    // Rolling odometer count (32px medium with commas) or skeleton when Connecting
    var count_row = kui_ui::div(ui).w_full().min_h(if stack_count { 64.0 } else { 44.0 }).flex();
    if stack_count { count_row = count_row.flex_col().items_start().gap(2.0); }
    else { count_row = count_row.items_end().gap(8.0); }
    if cur_status == Status.Connecting {
        count_row = count_row.child(kui_ui::div(ui).w(84.0).h(34.0).rounded(6.0).bg(p.ink.opacity(0.08)));
    } else {
        st.count_roll.update(st.snapshot.count, reduced);
        count_row = count_row.child(st.count_roll.render(ui, 32.0, p.ink).font_medium());
    }
    count_row = count_row.child(
        kui_ui::div(ui).pb(if stack_count { 0.0 } else { 4.0 })
            .child(kui_ui::text_el(ui, kui::tr(ui, "people on the site now", "人正在访问")).text_size(13.5).text_color(p.secondary))
    );

    let header = kui_ui::div(ui).w_full().px_pad(20.0).pt(18.0).pb(6.0)
        .flex().flex_col().gap(4.0)
        .child(top_bar)
        .child(count_row);

    // Dot-matrix Natural Earth World Map (8-gon circles) + monochrome ink pings + floating City Callout
    let map_w: f32 = min(598.0, max(240.0, card_w - 40.0));
    let map_h: f32 = round(map_w * 0.36);
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let dot_r: f32 = max(0.5, map_w * 0.0016);
    let land_col = p.ink.opacity(0.23);

    var row_y: i64 = 0;
    while row_y < 36 {
        let cy = (row_y + 0.5) * map_h / 36.0;
        var col_x: i64 = 0;
        while col_x < 100 {
            if land_bit(row_y, col_x) {
                let cx = (col_x + 0.5) * map_w / 100.0;
                pb.reset();
                pb.add_circle(cx, cy, dot_r, 8);
                pb.fill_into(dl, land_col);
            }
            col_x += 1;
        }
        row_y += 1;
    }

    // Active visitor pings (BOTH Arrival & Event in p.ink; 900ms ripple, 160ms enter, 400ms exit)
    let scale = min(1.3, max(0.5, map_w / 488.0));
    if cur_status != Status.Connecting {
        var pi: i64 = 0;
        while pi < st.snapshot.pings.len {
            let pg = st.snapshot.pings[pi];
            let px_x, px_y = loc_xy(pg.lat, pg.lon, map_w, map_h);
            let is_ev = pg.kind == LivePingKind.Event;
            let age = max(0.0, (now - pg.born_at) as f32);
            let enter = if reduced { 1.0 } else { kui_ui::ease(kui_ui::clamp01(age / 0.16)) };
            let core_op: f32 = (if is_ev { 0.90 } else { 0.62 }) * enter;
            let core_r = (if is_ev { 3.0 } else { 2.2 }) * scale;
            pb.reset();
            pb.add_circle(px_x, px_y, core_r, 12);
            pb.fill_into(dl, p.ink.opacity(core_op));

            let phase = kui_ui::clamp01(age / PING_SECS);
            if phase < 0.99 && !reduced {
                let spread = core_r + (1.0 - (1.0 - phase) * (1.0 - phase)) * (if is_ev { 12.0 } else { 7.5 }) * scale;
                let rip_op = (if is_ev { 0.63 } else { 0.42 }) * (1.0 - phase);
                pb.reset();
                pb.add_circle(px_x, px_y, spread, 16);
                pb.stroke_into(dl, 1.1, p.ink.opacity(rip_op), true);
            }
            pi += 1;
        }
    }

    var map_canvas = kui_ui::div(ui).relative().w(map_w).h(map_h)
        .child(kui_ui::canvas_el(ui, map_w, map_h, dl.vertices));

    // Floating city callout badge on map for 2000ms
    if st.callout.active && cur_status != Status.Connecting {
        let cx, cy = loc_xy(st.callout.lat, st.callout.lon, map_w, map_h);
        let cname = kui::tr(ui, st.callout.city_en, st.callout.city_zh);
        let c_age = max(0.0, (now - st.callout.started_at) as f32);
        let c_op = if reduced {
            1.0
        } else if c_age < 0.16 {
            kui_ui::ease(c_age / 0.16)
        } else if c_age > (CITY_SECS as f32) - EXPIRE_SECS {
            kui_ui::clamp01(((CITY_SECS as f32) - c_age) / EXPIRE_SECS)
        } else { 1.0 };
        let badge_w = ceil(kui_ui::measure_text_width(cname, 11.5)) + 36.0;
        let bx = kui_ui::clampf(cx - badge_w * 0.5, 4.0, max(4.0, map_w - badge_w - 4.0));
        let by = kui_ui::clampf(cy - 30.0, 4.0, max(4.0, map_h - 28.0));
        map_canvas = map_canvas.child(
            kui_ui::div(ui).id("live-visitors-callout")
                .absolute().left(bx).top(by).h(24.0).px_pad(7.0).rounded(6.0)
                .bg(p.panel).border_1().border_color(p.line).shadow_sm().opacity(c_op)
                .flex().items_center().gap(6.0)
                .child(kui_ui::div(ui).w(16.0).h(12.0).rounded(2.0).overflow_hidden().flex_none()
                    .child(kui::phone_flag_el(ui, st.callout.iso, 16.0)))
                .child(kui_ui::text_el(ui, cname).text_size(11.5).font_medium().text_color(p.ink).whitespace_nowrap())
        );
    }

    let map_sec = kui_ui::div(ui).w_full().px_pad(20.0).py_pad(12.0)
        .flex().justify_center()
        .child(map_canvas);

    // Bottom 2-column split: Top pages + Just now conversions
    let list_h = max(1, st.page_limit) * STEP_H - 4.0;
    var pages_list = kui_ui::div(ui).w_full().h(list_h).relative();
    if cur_status == Status.Connecting {
        var si: i64 = 0;
        while si < st.page_limit {
            pages_list = pages_list.child(
                kui_ui::div(ui).absolute().left(0.0).top(si * STEP_H).w_full().h(ROW_H).rounded(rad)
                    .bg(p.ink.opacity(0.06))
            );
            si += 1;
        }
    } else if st.page_rows.len == 0 {
        pages_list = pages_list.child(
            kui_ui::div(ui).w_full().h(list_h).flex().items_center().justify_center()
                .child(kui_ui::text_el(ui, kui::tr(ui, "No page activity", "暂无页面访问")).text_size(13.0).text_color(p.faint))
        );
    } else {
        var pi: i64 = 0;
        while pi < st.page_rows.len {
            let y_val, y_act = st.page_rows[pi].offset.value(reduced);
            let b_val, b_act = st.page_rows[pi].bar.value(reduced);
            if y_act || b_act { ui.request_animation_frame(); }
            let frac = kui_ui::clamp01(b_val);
            pages_list = pages_list.child(
                kui_ui::div(ui).absolute().left(0.0).top(y_val).w_full().h(ROW_H).px_pad(10.0).rounded(rad)
                    .flex().items_center().justify_between().gap(8.0)
                    .child(
                        kui_ui::div(ui).absolute().left(0.0).top(0.0).h(ROW_H)
                            .w_pct(frac).rounded(rad).bg(p.ink.opacity(0.10))
                    )
                    .child(kui_ui::text_el(ui, st.page_rows[pi].key).text_size(13.0).text_color(p.ink).whitespace_nowrap().truncate())
                    .child(kui_ui::text_el(ui, str(st.page_rows[pi].visitors)).text_size(14.0).line_height(20.0).font_medium().text_color(p.secondary).whitespace_nowrap())
            );
            pi += 1;
        }
    }

    let pages_col = kui_ui::div(ui).id("live-visitors-pages").flex_1().min_w(0.0).flex().flex_col().gap(8.0)
        .child(
            kui_ui::div(ui).w_full().px_pad(10.0).flex().items_center().justify_between().gap(8.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Top pages", "热门页面")).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, kui::tr(ui, "Visitors", "访客")).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        )
        .child(pages_list);

    let ev_list_h = max(1, st.event_limit) * STEP_H - 4.0;
    var events_list = kui_ui::div(ui).w_full().h(ev_list_h).flex().flex_col().gap(4.0);
    if cur_status == Status.Connecting {
        var si: i64 = 0;
        while si < st.event_limit {
            events_list = events_list.child(
                kui_ui::div(ui).w_full().h(ROW_H).rounded(rad).bg(p.ink.opacity(0.06))
            );
            si += 1;
        }
    } else if st.snapshot.events.len == 0 {
        events_list = events_list.child(
            kui_ui::div(ui).w_full().h(ev_list_h).flex().items_center().justify_center()
                .child(kui_ui::text_el(ui, kui::tr(ui, "No recent conversions", "暂无近期转化")).text_size(13.0).text_color(p.faint))
        );
    } else {
        let ev_n = min(st.event_limit, st.snapshot.events.len);
        var ei: i64 = 0;
        while ei < ev_n {
            let ev = st.snapshot.events[ei];
            let ev_lbl = kui::tr(ui, ev.label_en, ev.label_zh);
            let city_nm = kui::tr(ui, ev.city_en, ev.city_zh);
            events_list = events_list.child(
                kui_ui::div(ui).w_full().h(ROW_H).px_pad(10.0).rounded(rad)
                    .flex().items_center().justify_between().gap(8.0)
                    .child(
                        kui_ui::div(ui).flex().items_center().gap(8.0).flex_1().min_w(0.0).overflow_hidden()
                            .child(kui_ui::div(ui).w(16.0).h(12.0).rounded(2.0).overflow_hidden().flex_none()
                                .child(kui::phone_flag_el(ui, ev.iso, 16.0)))
                            .child(kui_ui::text_el(ui, ev_lbl).text_size(12.5).text_color(p.ink).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, city_nm).text_size(12.5).text_color(p.faint).whitespace_nowrap().truncate())
                    )
                    .child(kui_ui::text_el(ui, format_age(ui, ev.age_secs)).text_size(11.5).text_color(p.faint).whitespace_nowrap())
            );
            ei += 1;
        }
    }

    let events_col = kui_ui::div(ui).id("live-visitors-events").flex_1().min_w(0.0).flex().flex_col().gap(8.0)
        .child(
            kui_ui::div(ui).w_full().px_pad(10.0).flex().items_center().justify_between().gap(8.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Just now", "刚刚")).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, kui::tr(ui, "Signups and upgrades", "注册和升级")).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        )
        .child(events_list);

    var body = kui_ui::div(ui).w_full().border_t_1().border_color(p.line)
        .px_pad(10.0).pt(14.0).pb(14.0).flex().gap(18.0);
    if compact { body = body.flex_col(); }
    body = body.child(pages_col).child(events_col);

    kui_ui::div(ui).id_u64(card_eid)
        .w_full().max_w(640.0).rounded(rad).bg(p.panel).border_1().border_color(p.line)
        .flex().flex_col()
        .child(header)
        .child(map_sec)
        .child(body)
}

var preview_states: LiveVisitors[24] = [LiveVisitors {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:live_visitors:session") {
        g_demo = new_visitors("live-visitors");
    }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    kui_ui::div(ui).w_full().flex().flex_col().items_center().p(16.0).bg(p.stage).rounded(rad)
        .child(render(g_demo, ui))
}
