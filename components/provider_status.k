// ProviderStatus — AI provider health monitor with 30-day interactive uptime bars,
// expandable incident timelines, refresh check with error retention & recovery, and brand marks.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/provider_status.rs
// and apps/story/src/extra_story/provider.rs.

namespace kui_provider_status;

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
import primitives.brand_mark;
import components.pro_chrome;

enum ProviderHealth {
    Operational,
    Degraded,
    Outage,
    Unknown,
}

struct ProviderDay {
    date: u8[..16] = [],
    health: ProviderHealth = ProviderHealth.Operational,
    has_uptime: bool = false,
    uptime: f32 = 100.0,
    note: u8[..64] = [],
}

struct ProviderIncidentUpdate {
    stage_en: u8[..32] = [],
    stage_zh: u8[..32] = [],
    time: u8[..24] = [],
    message_en: u8[..160] = [],
    message_zh: u8[..160] = [],
}

struct ProviderIncident {
    title_en: u8[..96] = [],
    title_zh: u8[..96] = [],
    update_count: i64 = 0,
    updates: ProviderIncidentUpdate[4] = [ProviderIncidentUpdate { .. }; 4],
    has_link: bool = false,
    link: u8[..96] = [],
}

struct ProviderStatusItem {
    id: u8[..32] = [],
    name: u8[..48] = [],
    detail: u8[..64] = [],
    health: ProviderHealth = ProviderHealth.Operational,
    has_latency: bool = false,
    latency_ms: f32 = 0.0,
    has_uptime: bool = false,
    uptime: f32 = 100.0,
    day_count: i64 = 0,
    days: ProviderDay[30] = [ProviderDay { .. }; 30],
    has_incident: bool = false,
    incident: ProviderIncident = ProviderIncident { .. },
}

enum ProviderStatusEvent {
    None,
    Refresh,
    Expanded,
    OpenIncident,
}

struct HealthCounts {
    total: i64 = 0,
    outage: i64 = 0,
    degraded: i64 = 0,
    unknown: i64 = 0,
}

root struct ProviderStatus {
    initialized: bool = false,
    title: u8[..96] = [],
    footnote_text: u8[..128] = [],
    error_text: u8[..160] = [],
    providers: ProviderStatusItem[>..] = [],
    expanded_idx: i64 = -1,
    animated_idx: i64 = -1,
    selected_provider_idx: i64 = -1,
    selected_day_idx: i64 = -1,
    checking: bool = false,
    request_serial: u64 = 0,
    active_request: u64 = 0,
    has_active_request: bool = false,
    refresh_enabled: bool = true,
    has_remaining_seconds: bool = false,
    remaining_seconds: i64 = 0,
    has_error: bool = false,
    simulated_failed_once: bool = false,
    healthy_mode: bool = false,
    expansion: kui_ui::Slide = kui_ui::Slide {},
    last_event: ProviderStatusEvent = ProviderStatusEvent.None,
    event_id: u8[..64] = [],
}

fn set_u8_16(dst: u8[..16]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 16);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_24(dst: u8[..24]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 24);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_32(dst: u8[..32]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 32);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 48);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 64);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 96);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 128);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 160);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn is_current_request(has_active: bool, active: u64, request: u64) -> bool {
    has_active && active == request
}

fn health_counts(providers: const ProviderStatusItem[:]) -> HealthCounts {
    var counts = HealthCounts { total: providers.len, .. };
    var i: i64 = 0;
    while i < providers.len {
        match providers[i].health {
            Outage => { counts.outage += 1; },
            Degraded => { counts.degraded += 1; },
            Unknown => { counts.unknown += 1; },
            Operational => {},
        }
        i += 1;
    }
    counts
}

fn init_status(st: ProviderStatus&, title: const u8[:]) {
    st.initialized = true;
    st.title.resize(0);
    set_u8_96(st.title, title);
    st.footnote_text.resize(0);
    st.error_text.resize(0);
    st.providers.resize(0);
    st.expanded_idx = -1;
    st.animated_idx = -1;
    st.selected_provider_idx = -1;
    st.selected_day_idx = -1;
    st.checking = false;
    st.request_serial = 0;
    st.active_request = 0;
    st.has_active_request = false;
    st.refresh_enabled = true;
    st.has_remaining_seconds = false;
    st.remaining_seconds = 0;
    st.has_error = false;
    st.simulated_failed_once = false;
    st.healthy_mode = false;
    st.expansion = kui_ui::slide_new(0.0);
    st.last_event = ProviderStatusEvent.None;
    st.event_id.resize(0);
}

fn set_footnote(st: ProviderStatus&, text: const u8[:]) {
    set_u8_128(st.footnote_text, text);
}

fn set_refresh_enabled(st: ProviderStatus&, on: bool) {
    st.refresh_enabled = on;
}

fn set_remaining_seconds(st: ProviderStatus&, has_val: bool, secs: i64) {
    st.has_remaining_seconds = has_val;
    st.remaining_seconds = max(0, secs);
}

fn with_open_incident(st: ProviderStatus&, provider_id: const u8[:]) {
    var i: i64 = 0;
    while i < st.providers.len {
        if st.providers[i].id == provider_id && st.providers[i].has_incident {
            st.expanded_idx = i;
            st.animated_idx = i;
            st.expansion.reset(1.0);
            return;
        }
        i += 1;
    }
}

fn current_request(st: const ProviderStatus&) -> u64, bool {
    return st.active_request, st.has_active_request;
}

fn begin_refresh(st: ProviderStatus&) -> u64 {
    st.request_serial += 1;
    st.active_request = st.request_serial;
    st.has_active_request = true;
    st.checking = true;
    st.last_event = ProviderStatusEvent.Refresh;
    st.active_request
}

fn set_providers(st: ProviderStatus&, items: const ProviderStatusItem[:]) {
    st.providers.resize(items.len, ProviderStatusItem { .. });
    var i: i64 = 0;
    while i < items.len {
        st.providers[i] = items[i];
        i += 1;
    }
    st.checking = false;
    st.has_active_request = false;
    st.has_error = false;
    st.error_text.resize(0);
    if st.expanded_idx >= st.providers.len || (st.expanded_idx >= 0 && !st.providers[st.expanded_idx].has_incident) {
        st.expanded_idx = -1;
        st.animated_idx = -1;
        st.expansion.reset(0.0);
    }
}

fn set_providers_for(st: ProviderStatus&, request: u64, items: const ProviderStatusItem[:]) -> bool {
    if !is_current_request(st.has_active_request, st.active_request, request) {
        return false;
    }
    set_providers(st, items);
    true
}

fn set_error(st: ProviderStatus&, message: const u8[:]) {
    st.checking = false;
    st.has_active_request = false;
    st.has_error = message.len > 0;
    set_u8_160(st.error_text, message);
}

fn set_error_for(st: ProviderStatus&, request: u64, message: const u8[:]) -> bool {
    if !is_current_request(st.has_active_request, st.active_request, request) {
        return false;
    }
    set_error(st, message);
    true
}

fn status_label(ui: const kui_ui::Ui&, health: ProviderHealth) -> const u8[:] {
    match health {
        Operational => kui::tr(ui, "Operational", "正常"),
        Degraded => kui::tr(ui, "Degraded", "降级"),
        Outage => kui::tr(ui, "Outage", "故障"),
        Unknown => kui::tr(ui, "No data", "暂无数据"),
    }
}

fn status_color(health: ProviderHealth, p: kui::Paint) -> kgpui::Hsla {
    match health {
        Operational => p.success,
        Degraded => kui_ui::rgb(0xe2a93b),
        Outage => p.danger,
        Unknown => p.faint,
    }
}

fn format_2dec(val: f32) -> u8[..24] {
    let scaled = (val * 100.0 + 0.5) as i64;
    let whole = scaled / 100;
    let frac = scaled % 100;
    var out: u8[..24] = [];
    let s = if frac < 10 { str(whole, ".0", frac) } else { str(whole, ".", frac) };
    let n = min(s.len, 24);
    var i: i64 = 0;
    while i < n { out.push(s[i]); i += 1; }
    out
}

fn format_latency(has_val: bool, val: f32) -> u8[..24] {
    var out: u8[..24] = [];
    if !has_val || val < 0.0 {
        let dash = "—";
        var i: i64 = 0;
        while i < dash.len { out.push(dash[i]); i += 1; }
        return out;
    }
    if val >= 1000.0 {
        let dec = format_2dec(val / 1000.0);
        let s = str(dec, " s");
        let n = min(s.len, 24);
        var i: i64 = 0;
        while i < n { out.push(s[i]); i += 1; }
        return out;
    }
    let ms = (val + 0.5) as i64;
    let s = str(ms, " ms");
    let n = min(s.len, 24);
    var i: i64 = 0;
    while i < n { out.push(s[i]); i += 1; }
    out
}

fn format_pct(has_val: bool, val: f32) -> u8[..24] {
    var out: u8[..24] = [];
    if !has_val {
        let dash = "—";
        var i: i64 = 0;
        while i < dash.len { out.push(dash[i]); i += 1; }
        return out;
    }
    let dec = format_2dec(kui_ui::clampf(val, 0.0, 100.0));
    let s = str(dec, "%");
    let n = min(s.len, 24);
    var i: i64 = 0;
    while i < n { out.push(s[i]); i += 1; }
    out
}

fn provider_brand(name: const u8[:]) -> kui::BrandMark, bool {
    let bm, ok = kui::infer_app_brand(name);
    if ok { return bm, true; }
    if kui::contains_ci(name, "bedrock") || kui::contains_ci(name, "amazon") {
        return kui::BrandMark.Aws, true;
    }
    return kui::BrandMark.Kense, false;
}

fn build_sample_items(healthy: bool) -> ProviderStatusItem[>..] {
    var out: ProviderStatusItem[>..] = [];
    out.resize(6, ProviderStatusItem { .. });
    let ids: (const u8[:])[6] = ["anthropic", "openai", "gemini", "mistral", "xai", "bedrock"];
    let names: (const u8[:])[6] = ["Anthropic", "OpenAI", "Google Gemini", "Mistral AI", "xAI", "Amazon Bedrock"];
    let latencies: f32[6] = [412.0, 2140.0, 1380.0, 367.0, 448.0, 543.0];
    let uptimes: f32[6] = [99.96, 99.61, 99.93, 99.81, 99.98, 99.97];

    var i: i64 = 0;
    while i < 6 {
        var health = ProviderHealth.Operational;
        if !healthy {
            if i == 1 {
                health = ProviderHealth.Outage;
            } else if i == 2 {
                health = ProviderHealth.Degraded;
            }
        }
        var item = ProviderStatusItem {
            health: health,
            has_latency: true,
            latency_ms: latencies[i],
            has_uptime: true,
            uptime: uptimes[i],
            day_count: 30,
            ..
        };
        set_u8_32(item.id, ids[i]);
        set_u8_48(item.name, names[i]);

        var d: i64 = 0;
        while d < 30 {
            let day_num = d + 1;
            var dh = ProviderHealth.Operational;
            if day_num == 30 && i > 0 {
                dh = health;
            } else if day_num == 4 + i * 3 {
                dh = ProviderHealth.Degraded;
            }
            let date_s = if day_num < 10 { str("2026-10-0", day_num) } else { str("2026-10-", day_num) };
            set_u8_16(item.days[d].date, date_s);
            item.days[d].health = dh;
            item.days[d].has_uptime = true;
            item.days[d].uptime = if dh == ProviderHealth.Operational { 100.0 } else { 97.2 };
            d += 1;
        }

        if i == 1 && !healthy {
            item.has_incident = true;
            set_u8_96(item.incident.title_en, "Elevated model error rates");
            set_u8_96(item.incident.title_zh, "模型错误率上升");
            item.incident.update_count = 1;
            set_u8_32(item.incident.updates[0].stage_en, "Investigating");
            set_u8_32(item.incident.updates[0].stage_zh, "调查中");
            set_u8_24(item.incident.updates[0].time, "14:02 UTC");
            set_u8_160(item.incident.updates[0].message_en, "The Responses endpoint is returning elevated 5xx errors.");
            set_u8_160(item.incident.updates[0].message_zh, "Responses 接口的 5xx 错误率升高。");
        }
        out[i] = item;
        i += 1;
    }
    out
}

fn populate_samples(st: ProviderStatus&, healthy: bool) {
    st.healthy_mode = healthy;
    let items = build_sample_items(healthy);
    set_providers(st, items);
}

fn init_provider_status(st: ProviderStatus&) {
    if st.initialized { return; }
    st.initialized = true;
    populate_samples(st, false);
    with_open_incident(st, "openai");
    st.refresh_enabled = true;
}

fn toggle_incident(st: ProviderStatus&, idx: i64, rm: bool) {
    if st.expanded_idx == idx {
        st.expanded_idx = -1;
        st.expansion.duration(0.0, 0.24, rm);
        st.event_id.resize(0);
    } else {
        if st.animated_idx != idx {
            st.expansion.reset(0.0);
        }
        st.animated_idx = idx;
        st.expanded_idx = idx;
        st.expansion.duration(1.0, 0.24, rm);
        if idx >= 0 && idx < st.providers.len {
            set_u8_64(st.event_id, st.providers[idx].id);
        }
    }
    st.last_event = ProviderStatusEvent.Expanded;
}

// Host-agnostic refresh trigger: initiates a pending request and emits ProviderStatusEvent.Refresh.
fn trigger_refresh(st: ProviderStatus&) {
    if st.checking { return; }
    let _ = begin_refresh(st);
}

fn build_summary(ui: const kui_ui::Ui&, counts: HealthCounts) -> u8[..128] {
    var out: u8[..128] = [];
    if counts.total == 0 || counts.unknown == counts.total {
        set_u8_128(out, kui::tr(ui, "No provider data", "暂无服务状态数据"));
        return out;
    }
    if counts.outage == 0 && counts.degraded == 0 && counts.unknown == 0 {
        set_u8_128(out, kui::tr(ui, "All systems operational", "所有服务正常"));
        return out;
    }
    var parts: i64 = 0;
    if counts.outage > 0 {
        let s = str(counts.outage, " ", kui::tr(ui, "outage", "故障"));
        var i: i64 = 0;
        while i < s.len && out.len < 128 { out.push(s[i]); i += 1; }
        parts += 1;
    }
    if counts.degraded > 0 {
        let sep: const u8[:] = if parts > 0 { " · " } else { "" };
        let s = str(sep, counts.degraded, " ", kui::tr(ui, "degraded", "降级"));
        var i: i64 = 0;
        while i < s.len && out.len < 128 { out.push(s[i]); i += 1; }
        parts += 1;
    }
    if counts.unknown > 0 {
        let sep: const u8[:] = if parts > 0 { " · " } else { "" };
        let s = str(sep, counts.unknown, " ", kui::tr(ui, "unknown", "状态未知"));
        var i: i64 = 0;
        while i < s.len && out.len < 128 { out.push(s[i]); i += 1; }
        parts += 1;
    }
    let operational = counts.total - counts.outage - counts.degraded - counts.unknown;
    if operational > 0 {
        let sep: const u8[:] = if parts > 0 { " · " } else { "" };
        let s = str(sep, operational, " ", kui::tr(ui, "operational", "正常"));
        var i: i64 = 0;
        while i < s.len && out.len < 128 { out.push(s[i]); i += 1; }
    }
    out
}

fn render(st: ProviderStatus&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash("provider-status");
    st.last_event = ProviderStatusEvent.None;

    let own_w = ui.bounds_of(base).size.width;
    let effective_w = if own_w > 1.0 { own_w } else { min(ui.viewport_w - 32.0, 522.0) };
    let compact = effective_w < 560.0;

    // Handle refresh click
    let refresh_id = kui_ui::eid_hash("provider-refresh");
    if st.refresh_enabled && ui.was_clicked(refresh_id) {
        trigger_refresh(st);
    }

    // Handle incident toggle, day clicks, pointer scrub, and keyboard navigation ("Left"/"Right"/"Home"/"End"/"Escape")
    var pi: i64 = 0;
    while pi < st.providers.len {
        let inc_id = kui_ui::eid_index(base, 100 + pi);
        if st.providers[pi].has_incident && ui.was_clicked(inc_id) {
            toggle_incident(st, pi, rm);
        }
        let bar_id = kui_ui::eid_index(base, 200 + pi);
        let cnt = st.providers[pi].day_count;
        if cnt > 0 {
            if ui.is_focused(bar_id) {
                let cur = if st.selected_provider_idx == pi && st.selected_day_idx >= 0 { st.selected_day_idx } else { cnt - 1 };
                if ui.key_pressed_named("Left") {
                    st.selected_provider_idx = pi;
                    st.selected_day_idx = max(0, cur - 1);
                } else if ui.key_pressed_named("Right") {
                    st.selected_provider_idx = pi;
                    st.selected_day_idx = min(cnt - 1, cur + 1);
                } else if ui.key_pressed_named("Home") {
                    st.selected_provider_idx = pi;
                    st.selected_day_idx = 0;
                } else if ui.key_pressed_named("End") {
                    st.selected_provider_idx = pi;
                    st.selected_day_idx = cnt - 1;
                } else if ui.key_pressed_named("Escape") {
                    st.selected_provider_idx = -1;
                    st.selected_day_idx = -1;
                }
            }
            // Horizontal pointer/touch scrub across the 30-day uptime bar
            if ui.mouse_down_left && (ui.dragging_eid == bar_id || ui.is_hovered(bar_id)) {
                let bb = ui.bounds_of(bar_id);
                if bb.size.width > 1.0 {
                    let frac = kui_ui::clamp01((ui.mouse_pos.x - bb.origin.x) / bb.size.width);
                    let day_idx = min(cnt - 1, max(0, floor(frac * cnt) as i64));
                    st.selected_provider_idx = pi;
                    st.selected_day_idx = day_idx;
                }
            }
            var d: i64 = 0;
            while d < cnt {
                let day_id = kui_ui::eid_index(base, 1000 + pi * 40 + d);
                if ui.was_clicked(day_id) {
                    st.selected_provider_idx = pi;
                    st.selected_day_idx = d;
                    ui.set_focus(bar_id, false);
                }
                d += 1;
            }
        }
        pi += 1;
    }

    let raw_exp, exp_anim = st.expansion.value(rm);
    if exp_anim { ui.request_animation_frame(); }
    let expansion = kui_ui::clamp01(raw_exp);

    let title_str = if st.title.len > 0 { st.title } else { kui::tr(ui, "AI providers", "AI 服务状态") };
    let counts = health_counts(st.providers);
    let summary = build_summary(ui, counts);

    var header = kui_ui::div(ui)
        .w_full()
        .px_pad(4.0)
        .pt(4.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(2.0)
                .child(kui_ui::text_el(ui, title_str).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink))
                .child(kui_ui::text_el(ui, summary).text_size(13.0).line_height(20.0).text_color(p.secondary))
        );

    if st.refresh_enabled {
        var refresh_aria: u8[..64] = [];
        if st.checking {
            set_u8_64(refresh_aria, kui::tr(ui, "Checking…", "检查中…"));
        } else if st.has_remaining_seconds {
            let s = str(kui::tr(ui, "Refresh in", "刷新倒计时"), " ", st.remaining_seconds, "s");
            set_u8_64(refresh_aria, s);
        } else if st.has_error {
            set_u8_64(refresh_aria, kui::tr(ui, "Retry", "重试"));
        } else {
            set_u8_64(refresh_aria, kui::tr(ui, "Refresh", "刷新"));
        }
        var tools = kui_ui::div(ui).flex_none().flex_row().items_center().gap(8.0);
        if st.has_remaining_seconds && !st.checking {
            let cd = str(kui::tr(ui, "Refresh in", "刷新倒计时"), " ", st.remaining_seconds, "s");
            tools = tools.child(kui_ui::text_el(ui, cd).text_size(12.0).text_color(p.faint).whitespace_nowrap());
        }
        tools = tools.child(
            kui_ui::div(ui)
                .id_u64(refresh_id)
                .role(kgpui::Role.Button)
                .aria_label(refresh_aria)
                .tab_index(0)
                .size(32.0)
                .flex_none()
                .rounded_full()
                .bg(kgpui::transparent_black())
                .hover_bg(p.tray)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Redo, 16.0, p.secondary))
        );
        header = header.child(tools);
    }

    var root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .w_full()
        .max_w(760.0)
        .p(8.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(10.0)
        .child(header);

    if st.has_error {
        let err_msg = if st.error_text.len > 0 {
            st.error_text
        } else {
            kui::tr(ui, "Simulated check failed. Previous results retained.", "模拟检查失败，已保留上次结果。")
        };
        root_el = root_el.child(
            kui_ui::div(ui)
                .id("provider-status-error")
                .role(kgpui::Role.Alert)
                .px_pad(12.0)
                .child(kui_ui::text_el(ui, err_msg).text_size(12.0).text_color(p.danger))
        );
    }

    pi = 0;
    while pi < st.providers.len {
        let prov = st.providers[pi];
        let is_open = st.expanded_idx == pi;
        let sel_day: i64 = if st.selected_provider_idx == pi { st.selected_day_idx } else { -1 };
        let bar_id = kui_ui::eid_index(base, 200 + pi);
        let inc_id = kui_ui::eid_index(base, 100 + pi);

        var spoken_day: u8[..96] = [];
        if sel_day >= 0 && sel_day < prov.day_count {
            let sd = prov.days[sel_day];
            let dup = format_pct(sd.has_uptime, sd.uptime);
            let s = str(sd.date, " · ", status_label(ui, sd.health), " · ", dup);
            set_u8_96(spoken_day, s);
        } else {
            set_u8_96(spoken_day, status_label(ui, prov.health));
        }

        // 30-day uptime bar
        var bar = kui_ui::div(ui)
            .id_u64(bar_id)
            .role(kgpui::Role.Slider)
            .aria_label(str(prov.name, " · ", kui::tr(ui, "30 day uptime, use arrow keys", "30 日可用性，使用方向键")))
            .aria_value(spoken_day)
            .tab_index(0)
            .focus_ring(p.focus)
            .w_full()
            .h(if compact { 20.0 } else { 24.0 })
            .flex_row()
            .items_center()
            .gap(2.0);
        var d: i64 = 0;
        while d < prov.day_count {
            let day = prov.days[d];
            let col = status_color(day.health, p);
            let day_id = kui_ui::eid_index(base, 1000 + pi * 40 + d);
            let is_sel = sel_day == d;
            bar = bar.child(
                kui_ui::div(ui)
                    .id_u64(day_id)
                    .flex_1()
                    .min_w(2.0)
                    .h(if is_sel { 18.0 } else { 14.0 })
                    .rounded(2.0)
                    .bg(col)
                    .cursor_pointer()
            );
            d += 1;
        }

        let lat_str = format_latency(prov.has_latency, prov.latency_ms);
        let pct_str = format_pct(prov.has_uptime, prov.uptime);
        let st_col = status_color(prov.health, p);
        let st_text = str("● ", status_label(ui, prov.health));

        var info = kui_ui::div(ui)
            .flex_1()
            .min_w(if compact { 80.0 } else { 100.0 })
            .flex_col()
            .child(kui_ui::text_el(ui, prov.name).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink).whitespace_nowrap());
        if prov.detail.len > 0 {
            info = info.child(kui_ui::text_el(ui, prov.detail).text_size(12.0).line_height(16.0).text_color(p.faint));
        }

        let bm, has_bm = provider_brand(prov.name);
        var main_part = kui_ui::div(ui)
            .id_u64(inc_id)
            .flex_1()
            .min_w_0()
            .flex_row()
            .items_center()
            .gap(12.0);
        if has_bm {
            main_part = main_part.child(kui::brand_mark_el(ui, bm, 20.0, p.ink));
        }
        main_part = main_part.child(info);
        if !compact {
            main_part = main_part.child(
                kui_ui::text_el(ui, st_text)
                    .text_size(13.0)
                    .line_height(20.0)
                    .text_color(st_col)
                    .whitespace_nowrap()
            );
        }
        if prov.has_incident {
            let inc_aria = str(
                prov.name, " · ", status_label(ui, prov.health), " · ",
                if is_open { kui::tr(ui, "Collapse incident", "收起事件") } else { kui::tr(ui, "Expand incident", "展开事件") },
            );
            main_part = main_part
                .role(kgpui::Role.Button)
                .aria_label(inc_aria)
                .expanded(is_open)
                .tab_index(0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, if is_open { kui::Glyph.Up } else { kui::Glyph.Down }, 14.0, p.faint));
        }

        var row = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .gap(12.0)
            .min_h(if compact { 36.0 } else { 56.0 })
            .px_pad(12.0)
            .rounded(6.0);
        if prov.has_incident {
            row = row.hover_bg(p.panel.blend(p.tray.opacity(0.55)));
        }
        row = row.child(main_part);
        if !compact {
            row = row
                .child(
                    kui_ui::div(ui)
                        .w(64.0)
                        .flex_none()
                        .flex_row()
                        .justify_start()
                        .child(kui_ui::text_el(ui, lat_str).text_size(13.0).text_color(p.secondary).whitespace_nowrap())
                )
                .child(kui_ui::div(ui).w(150.0).flex_none().child(bar))
                .child(
                    kui_ui::div(ui)
                        .w(52.0)
                        .flex_none()
                        .flex_row()
                        .justify_start()
                        .child(kui_ui::text_el(ui, pct_str).text_size(13.0).text_color(p.secondary).whitespace_nowrap())
                );
        }

        var group = kui_ui::div(ui)
            .w_full()
            .border_t_1()
            .border_color(p.line)
            .pt(12.0)
            .flex_col()
            .gap(8.0)
            .child(row);

        if compact {
            group = group
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .justify_between()
                        .pl(44.0)
                        .pr(12.0)
                        .child(kui_ui::text_el(ui, st_text).text_size(13.0).text_color(st_col).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, lat_str).text_size(13.0).text_color(p.secondary).whitespace_nowrap())
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .pl(44.0)
                        .pr(12.0)
                        .child(kui_ui::div(ui).flex_1().min_w_0().child(bar))
                        .child(kui_ui::text_el(ui, pct_str).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
                );
        }

        if sel_day >= 0 && sel_day < prov.day_count {
            let day = prov.days[sel_day];
            let dup = format_pct(day.has_uptime, day.uptime);
            let detail_line = if day.note.len > 0 {
                str(day.date, " · ", status_label(ui, day.health), " · ", dup, "  ", day.note)
            } else {
                str(day.date, " · ", status_label(ui, day.health), " · ", dup)
            };
            group = group.child(
                kui_ui::div(ui)
                    .px_pad(12.0)
                    .child(kui_ui::text_el(ui, detail_line).text_size(12.0).text_color(p.secondary))
            );
        }

        if prov.has_incident && st.animated_idx == pi && (is_open || expansion > 0.01) {
            let inc = prov.incident;
            let inc_title = kui::tr(ui, inc.title_en, inc.title_zh);
            let panel_inner_id = kui_ui::eid_index(base, 400 + pi);
            var inc_panel = kui_ui::div(ui)
                .id_u64(panel_inner_id)
                .w_full()
                .pl(40.0)
                .pr(12.0)
                .pb(16.0)
                .flex_col()
                .gap(8.0)
                .child(kui_ui::text_el(ui, inc_title).text_size(12.0).text_color(p.ink));

            var u: i64 = 0;
            while u < inc.update_count {
                let upd = inc.updates[u];
                let stg = kui::tr(ui, upd.stage_en, upd.stage_zh);
                let msg = kui::tr(ui, upd.message_en, upd.message_zh);
                inc_panel = inc_panel.child(
                    kui_ui::div(ui)
                        .relative()
                        .w_full()
                        .pl(20.0)
                        .flex_col()
                        .gap(3.0)
                        .child(
                            kui_ui::div(ui)
                                .absolute()
                                .top(7.0)
                                .left(0.0)
                                .size(7.0)
                                .rounded_full()
                                .bg(p.line)
                        )
                        .child(kui_ui::text_el(ui, str(stg, " · ", upd.time)).text_size(12.0).text_color(p.ink))
                        .child(kui_ui::text_el(ui, msg).text_size(12.0).text_color(p.secondary))
                );
                u += 1;
            }

            if inc.has_link {
                let link_lbl = kui::tr(ui, "Open status page", "打开状态页");
                let link_id = kui_ui::eid_index(base, 300 + pi);
                if ui.was_clicked(link_id) {
                    st.last_event = ProviderStatusEvent.OpenIncident;
                    set_u8_64(st.event_id, inc.link[0..min(inc.link.len, 64)]);
                }
                inc_panel = inc_panel.child(
                    kui_ui::div(ui)
                        .id_u64(link_id)
                        .role(kgpui::Role.Button)
                        .aria_label(link_lbl)
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .h(28.0)
                        .px_pad(8.0)
                        .rounded(8.0)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, link_lbl).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
                );
            }

            let measured_h = ui.bounds_of(panel_inner_id).size.height;
            var clip_box = kui_ui::div(ui)
                .w_full()
                .overflow_hidden()
                .child(inc_panel);
            if expansion < 0.999 {
                let target_h = if measured_h > 1.0 { measured_h } else { 120.0 };
                clip_box = clip_box.h(target_h * expansion);
            }
            group = group.child(clip_box);
        }

        root_el = root_el.child(group);
        pi += 1;
    }

    if st.footnote_text.len > 0 {
        root_el = root_el.child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(12.0)
                .py_pad(6.0)
                .child(kui_ui::text_el(ui, st.footnote_text).text_size(12.0).line_height(16.0).text_color(p.secondary))
        );
    }

    root_el
}

var g_slot0: ProviderStatus = ProviderStatus { .. };
var g_slot1: ProviderStatus = ProviderStatus { .. };
var g_slot2: ProviderStatus = ProviderStatus { .. };
var g_slot3: ProviderStatus = ProviderStatus { .. };
var g_slot4: ProviderStatus = ProviderStatus { .. };
var g_slot5: ProviderStatus = ProviderStatus { .. };
var g_slot6: ProviderStatus = ProviderStatus { .. };
var g_slot7: ProviderStatus = ProviderStatus { .. };

fn demo_slot_ref(slot: i64) -> ProviderStatus& {
    if slot == 1 { return g_slot1; }
    if slot == 2 { return g_slot2; }
    if slot == 3 { return g_slot3; }
    if slot == 4 { return g_slot4; }
    if slot == 5 { return g_slot5; }
    if slot == 6 { return g_slot6; }
    if slot == 7 { return g_slot7; }
    g_slot0
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let st .= demo_slot_ref(slot_idx);
    let title = kui::tr(ui, "AI providers", "AI 服务状态");
    let foot = kui::tr(ui, "Latency is the median over the last 5 minutes.", "延迟展示最近 5 分钟的中位数。");

    if kui_ui::begin_demo(ui, "provider-status", true) || !st.initialized {
        init_status(st, title);
        set_footnote(st, foot);
        populate_samples(st, false);
        with_open_incident(st, "openai");
        st.simulated_failed_once = false;
    } else {
        set_u8_96(st.title, title);
        set_footnote(st, foot);
    }

    let view = render(st, ui);

    // Host-side simulated refresh handler matching extra_story/provider.rs:
    // First refresh fails (retaining previous data); second recovers to healthy!
    if st.last_event == ProviderStatusEvent.Refresh {
        let req, ok = current_request(st);
        if ok {
            if !st.simulated_failed_once {
                st.simulated_failed_once = true;
                let _ = set_error_for(
                    st,
                    req,
                    kui::tr(ui, "Simulated check failed. Previous results retained.", "模拟检查失败，已保留上次结果。"),
                );
                ui.request_animation_frame();
            } else {
                let items = build_sample_items(true);
                let _ = set_providers_for(st, req, items);
                st.healthy_mode = true;
                ui.request_animation_frame();
            }
        }
    }

    let p = kui::paint_get();
    kui_ui::div(ui)
        .w_full()
        .min_h(840.0)
        .p(16.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex_col()
        .items_center()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(522.0)
                .child(view)
        )
}
