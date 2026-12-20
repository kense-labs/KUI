// SankeyFlow: staged proportional flow ribbons with tracing, particle stream, and period switcher.
// Source-to-source pure-K translation of upstream `registry/src/components/sankey_flow.rs`
// and `apps/story/src/extra_story/charts.rs`.

namespace kui_sankey_flow;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;

const F32_MAX_F64: f64 = 3.4028234663852886e38;

struct FlowNode {
    id: const u8[:],
    label: const u8[:],
    column: i64 = -1, // -1 = auto topological column, >= 0 = explicit column
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

fn node_new(id: const u8[:], label: const u8[:], color: kgpui::Hsla) -> FlowNode {
    FlowNode { id: id, label: label, column: -1, color: color }
}

fn with_column(n: FlowNode, col: i64) -> FlowNode {
    FlowNode { column: col, ..n }
}

struct FlowLink {
    source: i64 = -1, // optional node index (>=0) for legacy callers
    target: i64 = -1,
    source_id: const u8[:] = "", // string node ID matching upstream Rust FlowLink
    target_id: const u8[:] = "",
    value: f32 = 0.0,
}

fn link_new(source_id: const u8[:], target_id: const u8[:], value: f32) -> FlowLink {
    FlowLink { source: -1, target: -1, source_id: source_id, target_id: target_id, value: value }
}

struct FlowInspect {
    node: u8[..64] = [],
    source: u8[..64] = [],
    target: u8[..64] = [],
    value: f32 = 0.0,
    total_share: f32 = 0.0,
    emitted: bool = false,
}

struct FlowPeriodChange {
    index: i64 = 0,
    emitted: bool = false,
}

struct FlowParticlesChange {
    enabled: bool = true,
    emitted: bool = false,
}

struct Bar {
    x: f32 = 0.0,
    y: f32 = 0.0,
    w: f32 = 0.0,
    h: f32 = 0.0,
}

struct Band {
    source: i64 = 0,
    target: i64 = 0,
    source_y: f32 = 0.0,
    target_y: f32 = 0.0,
    thickness: f32 = 0.0,
}

struct Layout {
    bars: Bar[..64] = [],
    bands: Band[..256] = [],
    columns: i64[..64] = [],
    values: f64[..64] = [],
    total: f64 = 0.0,
    vertical: bool = false,
}

struct SankeyFlow {
    id: const u8[:],
    title: const u8[:],
    description: const u8[:] = "",
    unit: const u8[:],
    total_label: const u8[:],
    empty_label: const u8[:] = "",
    plot_height: f32 = 340.0,
    period: i64,         // 0 = Q2, 1 = Q3
    particles: bool,
    particles_controlled: bool = false,
    particle_toggle: bool = true,
    visible: bool = true,
    focus_kind: i64,     // 0 = none, 1 = node, 2 = link
    focus_idx: i64,
    pinned: bool,
    last_inspect: FlowInspect = FlowInspect {},
    last_period_change: FlowPeriodChange = FlowPeriodChange {},
    last_particles_change: FlowParticlesChange = FlowParticlesChange {},
}

fn new(
    id: const u8[:],
    title: const u8[:],
    unit: const u8[:] = "",
    total_label: const u8[:] = "",
) -> SankeyFlow {
    SankeyFlow {
        id: id,
        title: title,
        description: "",
        unit: unit,
        total_label: total_label,
        empty_label: "",
        plot_height: 340.0,
        period: 1,
        particles: true,
        particles_controlled: false,
        particle_toggle: true,
        visible: true,
        focus_kind: 0,
        focus_idx: -1,
        pinned: false,
        last_inspect: FlowInspect {},
        last_period_change: FlowPeriodChange {},
        last_particles_change: FlowParticlesChange {},
    }
}

fn with_description(sf: SankeyFlow, desc: const u8[:]) -> SankeyFlow {
    SankeyFlow { description: desc, ..sf }
}

fn with_unit(sf: SankeyFlow, unit: const u8[:]) -> SankeyFlow {
    SankeyFlow { unit: unit, ..sf }
}

fn with_total_label(sf: SankeyFlow, label: const u8[:]) -> SankeyFlow {
    SankeyFlow { total_label: label, ..sf }
}

fn with_height(sf: SankeyFlow, height: f32) -> SankeyFlow {
    if !is_finite(height) || height <= 0.0 { return sf; }
    SankeyFlow { plot_height: height, ..sf }
}

fn with_empty_label(sf: SankeyFlow, label: const u8[:]) -> SankeyFlow {
    SankeyFlow { empty_label: label, ..sf }
}

fn with_particles(sf: SankeyFlow, enabled: bool) -> SankeyFlow {
    SankeyFlow { particles: enabled, particles_controlled: false, ..sf }
}

fn with_controlled_particles(sf: SankeyFlow, enabled: bool) -> SankeyFlow {
    SankeyFlow { particles: enabled, particles_controlled: true, ..sf }
}

fn with_particle_toggle(sf: SankeyFlow, visible: bool) -> SankeyFlow {
    SankeyFlow { particle_toggle: visible, ..sf }
}

fn set_visible(sf: SankeyFlow&, visible: bool) {
    sf.visible = visible;
}

fn set_particles(sf: SankeyFlow&, on: bool) {
    sf.particles = on;
}

fn set_period(sf: SankeyFlow&, index: i64, period_count: i64) {
    if index >= 0 && index < period_count && sf.period != index {
        sf.period = index;
        sf.focus_kind = 0;
        sf.focus_idx = -1;
        sf.pinned = false;
        sf.last_period_change = FlowPeriodChange { index: index, emitted: true };
    }
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn mix_f32(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

fn fract_f32(v: f32) -> f32 {
    v - floor(v)
}

// --- Exact OKLab color mixing from upstream `components/color_math.rs` ---

fn srgb_to_linear(c: f32) -> f32 {
    if c <= 0.04045 { return c / 12.92; }
    pow((c + 0.055) / 1.055, 2.4 as f32)
}

fn linear_to_srgb(c: f32) -> f32 {
    if c <= 0.0031308 { return 12.92 * c; }
    1.055 * pow(c, (1.0 / 2.4) as f32) - 0.055
}

fn cbrt_f32(x: f32) -> f32 {
    if x > 0.0 { return pow(x, (1.0 / 3.0) as f32); }
    if x < 0.0 { return -pow(-x, (1.0 / 3.0) as f32); }
    0.0
}

fn to_oklab(color: kgpui::Hsla) -> f32, f32, f32 {
    let rg = kui_ui::to_rgba(color);
    let r = srgb_to_linear(rg.r);
    let g = srgb_to_linear(rg.g);
    let b = srgb_to_linear(rg.b);
    let l = cbrt_f32(0.4122215 * r + 0.5363325 * g + 0.05144599 * b);
    let m = cbrt_f32(0.2119035 * r + 0.6806995 * g + 0.107397 * b);
    let s = cbrt_f32(0.0883025 * r + 0.2817188 * g + 0.6299787 * b);
    return 0.2104543 * l + 0.7936178 * m - 0.004072047 * s,
        1.9779985 * l - 2.428592 * m + 0.4505937 * s,
        0.02590404 * l + 0.7827718 * m - 0.8086758 * s;
}

fn from_oklab(lightness: f32, a: f32, b: f32) -> kgpui::Hsla {
    let l_ = lightness + 0.3963378 * a + 0.2158038 * b;
    let m_ = lightness - 0.1055613 * a - 0.06385417 * b;
    let s_ = lightness - 0.08948352 * a - 1.291486 * b;
    let l = l_ * l_ * l_;
    let m = m_ * m_ * m_;
    let s = s_ * s_ * s_;
    let r = linear_to_srgb(kui_ui::clamp01(4.076742 * l - 3.307712 * m + 0.2309699 * s));
    let g = linear_to_srgb(kui_ui::clamp01(-1.268438 * l + 2.609756 * m - 0.3413994 * s));
    let bl = linear_to_srgb(kui_ui::clamp01(-0.004196086 * l - 0.7034186 * m + 1.707615 * s));
    kgpui::QuadColor { r: r, g: g, b: bl, a: 1.0 }.to_hsla()
}

fn oklab_mix(bg: kgpui::Hsla, fg: kgpui::Hsla, t: f32) -> kgpui::Hsla {
    let bl, ba, bb = to_oklab(bg);
    let fl, fa, fb = to_oklab(fg);
    from_oklab(bl + (fl - bl) * t, ba + (fa - ba) * t, bb + (fb - bb) * t)
}

fn format_scientific_1e(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    if !is_finite(v) || v == 0.0 {
        out.append("0.0e0");
        return out;
    }
    if v < 0.0 { out.push('-'); }
    var mag = abs(v);
    var exp_i: i64 = 0;
    while mag >= 10.0 && exp_i < 310 {
        mag /= 10.0;
        exp_i += 1;
    }
    while mag > 0.0 && mag < 1.0 && exp_i > -310 {
        mag *= 10.0;
        exp_i -= 1;
    }
    var scaled = round(mag * 10.0) as i64;
    if scaled >= 100 {
        scaled = scaled / 10;
        exp_i += 1;
    }
    format(out, scaled / 10, ".", scaled % 10, "e", exp_i);
    out
}

fn format_thousands(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    if !is_finite(v) {
        out.append("0");
        return out;
    }
    let neg = v < -0.5;
    let mag_f = round(abs(v));
    if mag_f >= 9007199254740992.0 {
        return format_scientific_1e(v);
    }
    let digits = str(mag_f as i64);
    if neg { out.push('-'); }
    var i: i64 = 0;
    while i < digits.len {
        if i > 0 && ((digits.len - i) % 3) == 0 {
            out.push(',');
        }
        out.push(digits[i]);
        i += 1;
    }
    out
}

fn format_node_value(v: f64) -> u8[>..] {
    if v >= 1000000000.0 {
        return format_scientific_1e(v);
    }
    format_thousands(v)
}

fn curve_y(a: f32, b: f32, major_frac: f32) -> f32 {
    var t = major_frac;
    var iter: i64 = 0;
    while iter < 3 {
        let u = t - 0.5;
        let x = 0.5 + u * (0.75 + u * u);
        t -= (x - major_frac) / (0.75 + 3.0 * u * u);
        iter += 1;
    }
    let eased = t * t * (3.0 - 2.0 * t);
    mix_f32(a, b, eased)
}

fn fraction_f64(val: f64, total: f64) -> f32 {
    if total > 0.0 && is_finite(val) && is_finite(total) {
        return kui_ui::clamp01((val / total) as f32);
    }
    0.0
}

fn find_node_by_id(nodes: const FlowNode[:], id: const u8[:]) -> i64 {
    if id.len == 0 { return -1; }
    var i: i64 = 0;
    while i < nodes.len {
        if nodes[i].id == id { return i; }
        i += 1;
    }
    -1
}

fn resolve_link_endpoints(nodes: const FlowNode[:], link: FlowLink) -> i64, i64 {
    if !is_finite(link.value) || link.value <= 0.0 { return -1, -1; }
    let a = if link.source_id.len > 0 {
        find_node_by_id(nodes, link.source_id)
    } else if link.source >= 0 && link.source < nodes.len {
        link.source
    } else {
        -1
    };
    let b = if link.target_id.len > 0 {
        find_node_by_id(nodes, link.target_id)
    } else if link.target >= 0 && link.target < nodes.len {
        link.target
    } else {
        -1
    };
    return a, b;
}

// Exact Rust Layout::build using f64 totals & n-pass topological column assignment
fn build_layout(
    nodes: const FlowNode[:],
    links: const FlowLink[:],
    width: f32,
    height: f32,
) -> Layout {
    let n = nodes.len;
    let m = links.len;
    let vertical = width < 420.0;
    let major = if vertical { height } else { width };
    let minor = if vertical { width } else { height };

    var cols: i64[>..] = [];
    var i: i64 = 0;
    while i < n {
        let raw_c = if nodes[i].column >= 0 { nodes[i].column } else { 0 };
        let capped = if n > 0 { min(raw_c, n - 1) } else { 0 };
        cols.push(capped);
        i += 1;
    }

    var pair_a: i64[>..] = [];
    var pair_b: i64[>..] = [];
    i = 0;
    while i < m {
        let a, b = resolve_link_endpoints(nodes, links[i]);
        pair_a.push(a);
        pair_b.push(b);
        i += 1;
    }

    var pass: i64 = 0;
    while pass < n {
        var changed = false;
        var li: i64 = 0;
        while li < m {
            let a = pair_a[li];
            let b = pair_b[li];
            if a >= 0 && b >= 0 && nodes[b].column < 0 && cols[b] <= cols[a] && cols[a] + 1 < n {
                cols[b] = cols[a] + 1;
                changed = true;
            }
            li += 1;
        }
        if !changed { break; }
        pass += 1;
    }

    var max_col: i64 = 0;
    i = 0;
    while i < n {
        if cols[i] > max_col { max_col = cols[i]; }
        i += 1;
    }
    let col_count = max_col + 1;

    var incoming: f64[>..] = [];
    var outgoing: f64[>..] = [];
    i = 0;
    while i < n {
        incoming.push(0.0);
        outgoing.push(0.0);
        i += 1;
    }

    i = 0;
    while i < m {
        let a = pair_a[i];
        let b = pair_b[i];
        if a >= 0 && b >= 0 && cols[b] > cols[a] {
            let lv = links[i].value as f64;
            outgoing[a] = outgoing[a] + lv;
            incoming[b] = incoming[b] + lv;
        }
        i += 1;
    }

    var values: f64[>..] = [];
    var col_totals: f64[>..] = [];
    var col_counts: i64[>..] = [];
    var c: i64 = 0;
    while c < col_count {
        col_totals.push(0.0);
        col_counts.push(0);
        c += 1;
    }

    var total: f64 = 0.0;
    i = 0;
    while i < n {
        let nv = max(incoming[i], outgoing[i]);
        values.push(nv);
        col_totals[cols[i]] = col_totals[cols[i]] + nv;
        col_counts[cols[i]] = col_counts[cols[i]] + 1;
        if cols[i] == 0 { total += nv; }
        i += 1;
    }

    var has_scale = false;
    var scale: f64 = 0.0;
    c = 0;
    while c < col_count {
        if col_totals[c] > 0.0 && is_finite(col_totals[c]) {
            let gap_count = if col_counts[c] > 0 { col_counts[c] - 1 } else { 0 };
            let avail = max(1.0, minor - 4.0 - (gap_count) * 14.0) as f64;
            let s = avail / col_totals[c];
            if is_finite(s) && (!has_scale || s < scale) {
                scale = s;
                has_scale = true;
            }
        }
        c += 1;
    }
    if !has_scale { scale = 0.0; }

    var col_offset: f32[>..] = [];
    c = 0;
    while c < col_count {
        let gap_count = if col_counts[c] > 0 { col_counts[c] - 1 } else { 0 };
        let content = ((col_totals[c] * scale) as f32) + 14.0 * (gap_count);
        col_offset.push(max(0.0, minor - content));
        c += 1;
    }

    var bars: Bar[>..] = [];
    var src_y: f32[>..] = [];
    var dst_y: f32[>..] = [];
    let usable = max(1.0, if vertical { major - 50.0 } else { major - 110.0 });
    i = 0;
    while i < n {
        let col = cols[i];
        let pos: f32 = if col_count <= 1 {
            (major - 10.0) * 0.5
        } else {
            (col) * usable / ((col_count - 1))
        };
        let bh = (values[i] * scale) as f32;
        let by = col_offset[col];
        bars.push(Bar { x: pos, y: by, w: 10.0, h: bh });
        src_y.push(by);
        dst_y.push(by);
        col_offset[col] = by + bh + 14.0;
        i += 1;
    }

    var bands: Band[>..] = [];
    i = 0;
    while i < m {
        let a = pair_a[i];
        let b = pair_b[i];
        if a >= 0 && b >= 0 && cols[b] > cols[a] {
            let th = ((links[i].value) * scale) as f32;
            bands.push(Band {
                source: a,
                target: b,
                source_y: src_y[a],
                target_y: dst_y[b],
                thickness: th,
            });
            src_y[a] = src_y[a] + th;
            dst_y[b] = dst_y[b] + th;
        } else {
            bands.push(Band {});
        }
        i += 1;
    }

    var out_bars: Bar[..64] = [];
    i = 0;
    while i < bars.len && i < 64 { out_bars.push(bars[i]); i += 1; }
    var out_bands: Band[..256] = [];
    i = 0;
    while i < bands.len && i < 256 { out_bands.push(bands[i]); i += 1; }
    var out_cols: i64[..64] = [];
    i = 0;
    while i < cols.len && i < 64 { out_cols.push(cols[i]); i += 1; }
    var out_vals: f64[..64] = [];
    i = 0;
    while i < values.len && i < 64 { out_vals.push(values[i]); i += 1; }

    Layout {
        bars: out_bars,
        bands: out_bands,
        columns: out_cols,
        values: out_vals,
        total: total,
        vertical: vertical,
    }
}

fn upright_label_bounds(
    bar_y: f32,
    bar_h: f32,
    plot_width: f32,
    text_width: f32,
    previous_end: f32,
) -> f32, f32 {
    let right = min(bar_y + bar_h + 8.0, plot_width + 8.0);
    let left: f32 = if right >= plot_width + 7.99 {
        min(bar_y, max(right - text_width, previous_end + 6.0))
    } else {
        bar_y
    };
    return left, max(left, right);
}

fn layout_edge_node(layout: const Layout&, last: bool) -> i64 {
    var best: i64 = -1;
    var best_col: i64 = if last { -1 } else { 1000000 };
    var i: i64 = 0;
    while i < layout.bars.len {
        if layout.bars[i].h > 0.0 {
            let col = layout.columns[i];
            if last {
                if best < 0 || col > best_col || (col == best_col && i > best) {
                    best = i;
                    best_col = col;
                }
            } else {
                if best < 0 || col < best_col || (col == best_col && i < best) {
                    best = i;
                    best_col = col;
                }
            }
        }
        i += 1;
    }
    best
}

fn layout_key_node(layout: const Layout&, index: i64, key: const u8[:]) -> i64 {
    if index < 0 || index >= layout.bars.len { return -1; }
    let col = layout.columns[index];
    let within_prev = if layout.vertical { "Left" } else { "Up" };
    let within_next = if layout.vertical { "Right" } else { "Down" };
    let cross_prev = if layout.vertical { "Up" } else { "Left" };
    let cross_next = if layout.vertical { "Down" } else { "Right" };

    if key == within_prev {
        var found = index;
        var i: i64 = index - 1;
        while i >= 0 {
            if layout.bars[i].h > 0.0 && layout.columns[i] == col {
                found = i;
                break;
            }
            i -= 1;
        }
        return found;
    }
    if key == within_next {
        var found = index;
        var i: i64 = index + 1;
        while i < layout.bars.len {
            if layout.bars[i].h > 0.0 && layout.columns[i] == col {
                found = i;
                break;
            }
            i += 1;
        }
        return found;
    }
    if key != cross_prev && key != cross_next { return -1; }

    let current = layout.bars[index].y + layout.bars[index].h * 0.5;
    var best: i64 = -1;
    var best_cdiff: i64 = 1000000;
    var best_ydiff: f32 = 1e20;
    var i: i64 = 0;
    while i < layout.bars.len {
        if layout.bars[i].h > 0.0 {
            let c = layout.columns[i];
            let ok = if key == cross_prev { c < col } else { c > col };
            if ok {
                let cdiff = abs(c - col);
                let center = layout.bars[i].y + layout.bars[i].h * 0.5;
                let ydiff = abs(center - current);
                if best < 0 || cdiff < best_cdiff || (cdiff == best_cdiff && ydiff < best_ydiff) {
                    best = i;
                    best_cdiff = cdiff;
                    best_ydiff = ydiff;
                }
            }
        }
        i += 1;
    }
    best
}

// Connected proportional flow trace (exact f64 port of Rust connected())
fn connected_shares(
    layout: const Layout&,
    links: const FlowLink[:],
    focus_kind: i64,
    focus_idx: i64,
) -> f32[>..], f32[>..] {
    let n = layout.bars.len;
    let m = layout.bands.len;
    var node_tr: f32[>..] = [];
    var link_tr: f32[>..] = [];
    var i: i64 = 0;
    while i < n { node_tr.push(0.0); i += 1; }
    i = 0;
    while i < m { link_tr.push(0.0); i += 1; }
    if focus_kind == 0 || focus_idx < 0 {
        return node_tr, link_tr;
    }

    var incoming: f64[>..] = [];
    var outgoing: f64[>..] = [];
    var up_tr: f64[>..] = [];
    var dn_tr: f64[>..] = [];
    i = 0;
    while i < n {
        incoming.push(0.0);
        outgoing.push(0.0);
        up_tr.push(0.0);
        dn_tr.push(0.0);
        i += 1;
    }
    i = 0;
    while i < m {
        let bd = layout.bands[i];
        if bd.thickness > 0.0 {
            let lv = links[i].value as f64;
            incoming[bd.target] = incoming[bd.target] + lv;
            outgoing[bd.source] = outgoing[bd.source] + lv;
        }
        i += 1;
    }

    if focus_kind == 1 && focus_idx < n {
        up_tr[focus_idx] = incoming[focus_idx];
        dn_tr[focus_idx] = outgoing[focus_idx];
    } else if focus_kind == 2 && focus_idx < m && layout.bands[focus_idx].thickness > 0.0 {
        let bd = layout.bands[focus_idx];
        link_tr[focus_idx] = 1.0;
        let lv = links[focus_idx].value as f64;
        up_tr[bd.source] = lv;
        dn_tr[bd.target] = lv;
    }

    var max_col: i64 = 0;
    i = 0;
    while i < n {
        if layout.columns[i] > max_col { max_col = layout.columns[i]; }
        i += 1;
    }

    var col_k = max_col;
    while col_k >= 0 {
        var li: i64 = 0;
        while li < m {
            let bd = layout.bands[li];
            if bd.thickness > 0.0 && layout.columns[bd.target] == col_k && incoming[bd.target] > 0.0 {
                let sh_f = max(0.0, min(1.0, up_tr[bd.target] / incoming[bd.target]));
                let sh = sh_f as f32;
                if sh > link_tr[li] { link_tr[li] = sh; }
                up_tr[bd.source] = up_tr[bd.source] + (links[li].value) * sh_f;
            }
            li += 1;
        }
        col_k -= 1;
    }
    col_k = 0;
    while col_k <= max_col {
        var li: i64 = 0;
        while li < m {
            let bd = layout.bands[li];
            if bd.thickness > 0.0 && layout.columns[bd.source] == col_k && outgoing[bd.source] > 0.0 {
                let sh_f = max(0.0, min(1.0, dn_tr[bd.source] / outgoing[bd.source]));
                let sh = sh_f as f32;
                if sh > link_tr[li] { link_tr[li] = sh; }
                dn_tr[bd.target] = dn_tr[bd.target] + (links[li].value) * sh_f;
            }
            li += 1;
        }
        col_k += 1;
    }

    i = 0;
    while i < n {
        node_tr[i] = fraction_f64(max(up_tr[i], dn_tr[i]), max(incoming[i], outgoing[i]));
        i += 1;
    }
    return node_tr, link_tr;
}

fn hit_test_layout(layout: const Layout&, local_x: f32, local_y: f32) -> i64, i64 {
    let major = if layout.vertical { local_y } else { local_x };
    let minor = if layout.vertical { local_x } else { local_y };
    var i: i64 = 0;
    while i < layout.bars.len {
        let b = layout.bars[i];
        if b.h > 0.0 && major >= b.x - 8.0 && major <= b.x + b.w + 8.0 && minor >= b.y && minor <= b.y + b.h {
            return 1, i;
        }
        i += 1;
    }
    i = layout.bands.len - 1;
    while i >= 0 {
        let bd = layout.bands[i];
        if bd.thickness > 0.0 {
            let sx0 = layout.bars[bd.source].x + layout.bars[bd.source].w;
            let sx1 = layout.bars[bd.target].x;
            if major >= sx0 && major <= sx1 && sx1 > sx0 {
                let frac = (major - sx0) / (sx1 - sx0);
                let top_y = curve_y(bd.source_y, bd.target_y, frac);
                if minor >= top_y && minor <= top_y + bd.thickness {
                    return 2, i;
                }
            }
        }
        i -= 1;
    }
    return 0, -1;
}

fn chart_pt(major: f32, minor: f32, vertical: bool) -> kgpui::Point {
    if vertical {
        return kgpui::Point { x: minor, y: major };
    }
    kgpui::Point { x: major, y: minor }
}

fn emit_cubic_ribbon(
    pb: kui_ui::PathBuilder&,
    dl: kui_ui::DrawList&,
    start: f32,
    sy: f32,
    end: f32,
    ty: f32,
    thickness: f32,
    vertical: bool,
    col: kgpui::Hsla,
) {
    let steps: i64 = 18;
    pb.reset();
    pb.move_to(chart_pt(start, sy, vertical));
    var s: i64 = 1;
    while s <= steps {
        let t = (s as f32) / (steps);
        let maj = mix_f32(start, end, t);
        let min_v = curve_y(sy, ty, t);
        pb.line_to(chart_pt(maj, min_v, vertical));
        s += 1;
    }
    s = steps;
    while s >= 0 {
        let t = (s as f32) / (steps);
        let maj = mix_f32(start, end, t);
        let min_v = curve_y(sy, ty, t) + thickness;
        pb.line_to(chart_pt(maj, min_v, vertical));
        s -= 1;
    }
    pb.close();
    pb.fill_into(dl, col);
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid)
        && (ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" "));
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn render_sankey(
    sf: SankeyFlow&,
    ui: kui_ui::Ui&,
    nodes: const FlowNode[:],
    links: const FlowLink[:],
    col_headers: const (const u8[:])[:],
    periods: const (const u8[:])[:],
    period_details: const (const u8[:])[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let dark = p.panel.l < 0.5;
    let rm = is_reduced(ui);
    let zh = is_zh(ui);
    let base = kui_ui::eid_hash(sf.id);
    let graph_id = kui_ui::eid_child(base, "sankey-flow");
    let flow_btn_id = kui_ui::eid_child(base, "flow-particles");
    let anim_id = kui_ui::eid_child(base, "anim");
    let dim_id = kui_ui::eid_child(base, "dim");
    let tip_id = kui_ui::eid_child(base, "tip");
    let phase_id = kui_ui::eid_child(base, "phase");
    let focus_trk_id = kui_ui::eid_child(base, "focus-trk");

    sf.last_inspect.emitted = false;
    sf.last_period_change.emitted = false;
    sf.last_particles_change.emitted = false;

    // Handle period pills inside render_sankey (click + Return/Space)
    var pi: i64 = 0;
    while pi < periods.len {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "flow-period"), pi);
        if key_activates(ui, pid) && sf.period != pi {
            set_period(sf, pi, periods.len);
        }
        pi += 1;
    }

    // Handle Flow toggle (click + Return/Space)
    if key_activates(ui, flow_btn_id) {
        let next_en = !sf.particles;
        if !sf.particles_controlled {
            sf.particles = next_en;
        }
        sf.last_particles_change = FlowParticlesChange { enabled: next_en, emitted: true };
    }

    let grect = ui.bounds_of(graph_id);
    let card_pad: f32 = if ui.viewport_w < 420.0 { 16.0 } else { 24.0 };
    let fallback_w = min(706.0 - card_pad * 2.0, max(220.0, ui.viewport_w - card_pad * 2.0 - 16.0));
    let plot_w: f32 = if grect.size.width > 10.0 { grect.size.width } else { fallback_w };
    let plot_h: f32 = if plot_w < 420.0 { max(sf.plot_height, 480.0) } else { sf.plot_height };
    let on_screen = sf.visible && (grect.size.width <= 0.0 || intersects_viewport(grect, ui.viewport_w, ui.viewport_h));

    let layout = build_layout(nodes, links, plot_w, plot_h);
    let n = nodes.len;
    let m = links.len;

    // Layout morph transition slide (0.4s first reveal, 0.42s data swap)
    var layout_prog: f32 = 1.0;
    var any_anim = false;
    {
        let ast .= ui.state_of(anim_id);
        let sig_hash = (sf.period) * 100000.0 + (layout.total as f32);
        if !ast.initialized {
            ast.initialized = true;
            ast.float_val = sig_hash;
            ast.primary_slide = kui_ui::slide_new(1.0);
        } else if abs(ast.float_val - sig_hash) > 0.01 {
            ast.float_val = sig_hash;
            ast.primary_slide.reset(if rm { 1.0 } else { 0.0 });
            ast.primary_slide.duration(1.0, 0.42, rm);
        }
        let pv, mov = ast.primary_slide.value(rm);
        layout_prog = if on_screen { kui_ui::clamp01(pv) } else { 1.0 };
        if mov && on_screen { any_anim = true; }
    }

    // Track focus entry/blur & keyboard navigation on #sankey-flow
    let graph_focused = ui.is_focused(graph_id);
    var was_focused = false;
    {
        let ft .= ui.state_of(focus_trk_id);
        was_focused = ft.bool_val;
        ft.bool_val = graph_focused;
    }

    var ptr_x: f32 = 0.0;
    var ptr_y: f32 = 0.0;
    var has_ptr = false;
    let is_hov = ui.is_hovered(graph_id);
    let was_clk = ui.was_clicked_pointer(graph_id);
    let prev_fk = sf.focus_kind;
    let prev_fi = sf.focus_idx;

    if graph_focused && !was_focused && sf.focus_kind == 0 && !is_hov {
        let first_n = layout_edge_node(layout, false);
        if first_n >= 0 {
            sf.focus_kind = 1;
            sf.focus_idx = first_n;
        }
    }
    if !graph_focused && was_focused && !is_hov && !sf.pinned {
        sf.focus_kind = 0;
        sf.focus_idx = -1;
    }

    // Keyboard navigation on #sankey-flow
    if graph_focused {
        var k_hit = false;
        var next_n: i64 = -2; // -2 = unhandled, -1 = clear, >=0 = node
        if ui.key_pressed_named("Escape") {
            k_hit = true;
            next_n = -1;
        } else if ui.key_pressed_named("Home") {
            k_hit = true;
            next_n = layout_edge_node(layout, false);
        } else if ui.key_pressed_named("End") {
            k_hit = true;
            next_n = layout_edge_node(layout, true);
        } else {
            var dir_k: const u8[:] = "";
            if ui.key_pressed_named("Left") { dir_k = "Left"; }
            else if ui.key_pressed_named("Right") { dir_k = "Right"; }
            else if ui.key_pressed_named("Up") { dir_k = "Up"; }
            else if ui.key_pressed_named("Down") { dir_k = "Down"; }
            if dir_k.len > 0 {
                k_hit = true;
                let first_n = layout_edge_node(layout, false);
                if first_n >= 0 {
                    if sf.focus_kind == 1 && sf.focus_idx >= 0 && sf.focus_idx < n {
                        let moved = layout_key_node(layout, sf.focus_idx, dir_k);
                        next_n = if moved >= 0 { moved } else { sf.focus_idx };
                    } else {
                        next_n = first_n;
                    }
                }
            }
        }
        if k_hit {
            sf.pinned = false;
            if next_n >= 0 {
                sf.focus_kind = 1;
                sf.focus_idx = next_n;
            } else {
                sf.focus_kind = 0;
                sf.focus_idx = -1;
            }
        }
    }

    // Pointer hover & click hit-testing
    if grect.size.width > 10.0 && (is_hov || was_clk) {
        ptr_x = ui.mouse_pos.x - grect.origin.x;
        ptr_y = ui.mouse_pos.y - grect.origin.y;
        has_ptr = true;
        let hit_kind, hit_idx = hit_test_layout(layout, ptr_x, ptr_y);
        if was_clk {
            // Desktop click focuses without pinning (matches Rust: pinned = touch && next.is_some())
            sf.pinned = false;
            sf.focus_kind = hit_kind;
            sf.focus_idx = hit_idx;
        } else if !sf.pinned {
            sf.focus_kind = hit_kind;
            sf.focus_idx = hit_idx;
        }
    } else if !sf.pinned && !graph_focused {
        sf.focus_kind = 0;
        sf.focus_idx = -1;
    }

    // Emit FlowInspect when focus changes to a non-empty target
    if (sf.focus_kind != prev_fk || sf.focus_idx != prev_fi) && sf.focus_kind != 0 && sf.focus_idx >= 0 {
        var ins = FlowInspect { emitted: true, .. };
        if sf.focus_kind == 1 && sf.focus_idx < n {
            let nid = nodes[sf.focus_idx].id;
            let take = min(nid.len, 64);
            if take > 0 { ins.node.append(nid[0..take]); }
            let v = layout.values[sf.focus_idx];
            ins.value = (if v > F32_MAX_F64 { F32_MAX_F64 } else { v }) as f32;
            ins.total_share = fraction_f64(v, layout.total);
        } else if sf.focus_kind == 2 && sf.focus_idx < m {
            let bd = layout.bands[sf.focus_idx];
            let sid_s = nodes[bd.source].id;
            let tid_s = nodes[bd.target].id;
            let ts = min(sid_s.len, 64);
            let tt = min(tid_s.len, 64);
            if ts > 0 { ins.source.append(sid_s[0..ts]); }
            if tt > 0 { ins.target.append(tid_s[0..tt]); }
            ins.value = links[sf.focus_idx].value;
            ins.total_share = fraction_f64(links[sf.focus_idx].value, layout.total);
        }
        sf.last_inspect = ins;
    }

    let has_focus = sf.focus_kind != 0 && sf.focus_idx >= 0;
    let target_node_tr, target_link_tr = connected_shares(layout, links, sf.focus_kind, sf.focus_idx);

    // Snappy Slide springs for dim, node_trace[], trace[], and persistent trace_source while draining
    var dim: f32 = 0.0;
    var trace_src_idx: i64 = -1;
    {
        let ds .= ui.state_of(dim_id);
        if !ds.initialized {
            ds.initialized = true;
            ds.int_val = -1;
            ds.primary_slide = kui_ui::slide_snappy(0.0);
        }
        if has_focus {
            var src_cand: i64 = -1;
            if sf.focus_kind == 1 && sf.focus_idx < n {
                src_cand = sf.focus_idx;
            } else if sf.focus_kind == 2 && sf.focus_idx < m {
                src_cand = layout.bands[sf.focus_idx].source;
            }
            if src_cand >= 0 && src_cand < n && layout.columns[src_cand] == 0 {
                ds.int_val = src_cand;
            } else {
                ds.int_val = -1;
            }
        }
        trace_src_idx = ds.int_val;
        ds.primary_slide.set(if has_focus { 1.0 } else { 0.0 }, rm);
        let dv, dmov = ds.primary_slide.value(rm);
        dim = kui_ui::clamp01(dv);
        if dmov && on_screen { any_anim = true; }
    }

    var node_tr: f32[>..] = [];
    var ni: i64 = 0;
    while ni < n {
        let ntid = kui_ui::eid_index(kui_ui::eid_child(base, "ntr"), ni);
        var nv: f32 = 0.0;
        {
            let ns .= ui.state_of(ntid);
            if !ns.initialized {
                ns.initialized = true;
                ns.primary_slide = kui_ui::slide_snappy(0.0);
            }
            ns.primary_slide.set(target_node_tr[ni], rm);
            let sv, smov = ns.primary_slide.value(rm);
            nv = kui_ui::clamp01(sv);
            if smov && on_screen { any_anim = true; }
        }
        node_tr.push(nv);
        ni += 1;
    }

    var link_tr: f32[>..] = [];
    var li: i64 = 0;
    while li < m {
        let ltid = kui_ui::eid_index(kui_ui::eid_child(base, "ltr"), li);
        var lv: f32 = 0.0;
        {
            let ls .= ui.state_of(ltid);
            if !ls.initialized {
                ls.initialized = true;
                ls.primary_slide = kui_ui::slide_snappy(0.0);
            }
            ls.primary_slide.set(target_link_tr[li], rm);
            let sv, smov = ls.primary_slide.value(rm);
            lv = kui_ui::clamp01(sv);
            if smov && on_screen { any_anim = true; }
        }
        link_tr.push(lv);
        li += 1;
    }

    let trace_color = if trace_src_idx >= 0 && trace_src_idx < n {
        nodes[trace_src_idx].color
    } else {
        oklab_mix(p.panel, p.ink, 0.785)
    };

    // Particle stream clock (clamped dt <= 0.1) + request_animation_frame when moving!
    var has_drawable_bands = false;
    li = 0;
    while li < m {
        if layout.bands[li].thickness > 0.0 {
            has_drawable_bands = true;
            break;
        }
        li += 1;
    }
    let moving = on_screen && sf.particles && !rm && has_drawable_bands;
    var phase: f32 = 0.0;
    let now = kui_ui::now_secs();
    {
        let ps .= ui.state_of(phase_id);
        if !ps.initialized {
            ps.initialized = true;
            ps.float_val = 0.0;
            ps.clock.start_secs = now;
            if moving { any_anim = true; }
        } else if moving {
            let dt = kui_ui::clampf((now - ps.clock.start_secs) as f32, 0.0, 0.1);
            ps.float_val = ps.float_val + dt;
            ps.clock.start_secs = now;
            any_anim = true;
        } else {
            ps.clock.start_secs = now;
        }
        phase = ps.float_val;
    }

    // Emit vector geometry into local DrawList
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // 1. Ribbons & flow particles
    li = 0;
    while li < m {
        let bd = layout.bands[li];
        let eff_th = bd.thickness * layout_prog;
        if eff_th > 0.001 {
            let ba = layout.bars[bd.source];
            let bz = layout.bars[bd.target];
            let x0 = ba.x + ba.w;
            let x1 = bz.x;
            let y0 = bd.source_y + (bd.thickness - eff_th) * 0.5;
            let y1 = bd.target_y + (bd.thickness - eff_th) * 0.5;
            let scol = nodes[bd.source].color;

            let base_fill = if layout.columns[bd.source] == 0 {
                scol.opacity(mix_f32(if dark { 0.28 } else { 0.22 }, 0.08, dim))
            } else {
                p.ink.opacity(mix_f32(if dark { 0.13 } else { 0.09 }, 0.05, dim))
            };
            emit_cubic_ribbon(pb, dl, x0, y0, x1, y1, eff_th, layout.vertical, base_fill);

            let tr_w = eff_th * link_tr[li];
            if tr_w > 0.001 {
                emit_cubic_ribbon(pb, dl, x0, y0, x1, y1, tr_w, layout.vertical, trace_color.opacity(if dark { 0.42 } else { 0.34 }));
            }

            if moving && (!has_focus || tr_w > 0.001) {
                let pcount = max(1, min(34, ceil(eff_th / 8.0) as i64));
                let pcol = if has_focus { trace_color } else { scol };
                var pj: i64 = 0;
                while pj < pcount {
                    let pt = fract_f32(phase * 40.0 / max(1.0, x1 - x0) + (pj as f32) / (pcount) + (li) * 0.137);
                    let maj = mix_f32(x0, x1, pt);
                    let lane = 0.2 + 0.6 * fract_f32((pj) * 0.618);
                    let min_v = curve_y(y0, y1, pt) + eff_th * lane;
                    let cpt = chart_pt(maj, min_v, layout.vertical);
                    pb.reset();
                    pb.add_circle(cpt.x, cpt.y, 1.1, 8);
                    pb.fill_into(dl, pcol.opacity(0.8));
                    pj += 1;
                }
            }
        }
        li += 1;
    }

    // 2. Node bars + OKLab fill + 1px outline + traced height overlays
    ni = 0;
    while ni < n {
        let br = layout.bars[ni];
        let eff_h = br.h * layout_prog;
        if eff_h > 0.001 {
            let eff_y = br.y + (br.h - eff_h) * 0.5;
            let rad_b = min(2.5, min(br.w * 0.5, eff_h * 0.5));
            let is_s = layout.columns[ni] == 0;
            let base_col = if is_s {
                oklab_mix(p.panel, nodes[ni].color, mix_f32(1.0, 0.4, dim))
            } else {
                oklab_mix(p.panel, p.ink, mix_f32(0.72, 0.28, dim))
            };
            let outline_col = if dark {
                kgpui::hsla(0.0, 0.0, 1.0, (if is_s { 0.16 } else { 0.14 }) * mix_f32(1.0, 0.5, dim))
            } else {
                kgpui::black().opacity(0.06 * mix_f32(1.0, 0.5, dim))
            };

            let rx = if layout.vertical { eff_y } else { br.x };
            let ry = if layout.vertical { br.x } else { eff_y };
            let rw = if layout.vertical { eff_h } else { br.w };
            let rh = if layout.vertical { br.w } else { eff_h };

            pb.reset();
            pb.add_rounded_rect(rx, ry, rw, rh, rad_b, rad_b);
            pb.fill_into(dl, base_col);
            pb.stroke_into(dl, 1.0, outline_col, false);

            let tr_h = eff_h * node_tr[ni];
            if tr_h > 0.001 {
                let tr_rad = min(2.5, min(br.w * 0.5, tr_h * 0.5));
                let tw = if layout.vertical { tr_h } else { br.w };
                let th = if layout.vertical { br.w } else { tr_h };
                pb.reset();
                pb.add_rounded_rect(rx, ry, tw, th, tr_rad, tr_rad);
                pb.fill_into(dl, trace_color);
            }
        }
        ni += 1;
    }

    // Build tooltip copy for both floating card and figure aria_label
    var tip_title = str("");
    var tip_val = str("");
    var tip_note = str("");
    var has_tip = false;
    var anc_x: f32 = plot_w * 0.5;
    var anc_y: f32 = plot_h * 0.4;
    let total_lbl: const u8[:] = if sf.total_label.len > 0 { sf.total_label } else { kui::tr(ui, "the total", "总量") };

    if has_focus {
        if sf.focus_kind == 1 && sf.focus_idx < n {
            let idx_n = sf.focus_idx;
            let nv = layout.values[idx_n];
            let sh = round(fraction_f64(nv, layout.total) * 100.0) as i64;
            tip_title = str(nodes[idx_n].label);
            tip_val = str(format_thousands(nv), sf.unit);
            tip_note = if zh {
                str("占", total_lbl, "的 ", sh, "%")
            } else {
                str(sh, "% of ", total_lbl)
            };
            let b = layout.bars[idx_n];
            let maj = b.x + b.w * 0.5;
            let min_v = b.y + b.h * 0.5;
            anc_x = if layout.vertical { min_v } else { maj };
            anc_y = if layout.vertical { maj } else { min_v };
            has_tip = true;
        } else if sf.focus_kind == 2 && sf.focus_idx < m {
            let idx_l = sf.focus_idx;
            let bd = layout.bands[idx_l];
            let lv = links[idx_l].value as f64;
            let s_lbl = nodes[bd.source].label;
            let t_lbl = nodes[bd.target].label;
            let f_sh = round(fraction_f64(lv, layout.values[bd.source]) * 100.0) as i64;
            let t_sh = round(fraction_f64(lv, layout.values[bd.target]) * 100.0) as i64;
            tip_title = if zh { str(s_lbl, " → ", t_lbl) } else { str(s_lbl, " to ", t_lbl) };
            tip_val = str(format_thousands(lv), sf.unit);
            tip_note = if zh {
                str("占", s_lbl, "的 ", f_sh, "%，占", t_lbl, "的 ", t_sh, "%")
            } else {
                str(f_sh, "% of ", s_lbl, ", ", t_sh, "% of ", t_lbl)
            };
            has_tip = true;
        }
    }

    let details_aria = if has_tip {
        str(tip_title, ". ", tip_val, ". ", tip_note)
    } else {
        str(kui::tr(ui, "Hover or tap a flow to inspect", "悬停或点击查看流向"))
    };

    var graph = kui_ui::div(ui)
        .id_u64(graph_id)
        .role(kgpui::Role.Figure)
        .aria_label(str(
            sf.title,
            ". ",
            kui::tr(ui, "Use arrow keys to inspect nodes; escape clears selection", "使用方向键查看节点，Esc 清除选择"),
            ". ",
            details_aria,
        ))
        .tab_index(0)
        .relative()
        .w_full()
        .h(plot_h)
        .mt(-8.0)
        .cursor_pointer()
        .child(kui_ui::canvas_el(ui, plot_w, plot_h, dl.vertices));

    // Crisp node labels (horizontal side labels OR upright below-bar labels with overlap avoidance)
    if !layout.vertical {
        var i: i64 = 0;
        while i < n {
            let br = layout.bars[i];
            if br.h > 0.0 {
                let short_bar = br.h < 28.0;
                let val_s = format_node_value(layout.values[i]);
                let name_w = kui_ui::measure_text_width(nodes[i].label, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
                let val_sz: f32 = if short_bar { 12.0 } else { 14.0 };
                let val_w = kui_ui::measure_text_width(val_s, val_sz, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
                let widest = if short_bar { name_w + 6.0 + val_w } else { max(name_w, val_w) };
                let half_h: f32 = if short_bar { 7.2 } else { 16.1 };
                let ly = max(0.0, min(max(0.0, plot_h - 32.0), br.y + br.h * 0.5 - half_h));
                let lx = min(br.x + br.w + 7.0, max(4.0, plot_w - widest - 4.0));
                if short_bar {
                    graph = graph.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(lx)
                            .top(ly)
                            .flex_row()
                            .items_center()
                            .gap(6.0)
                            .child(kui_ui::text_el(ui, nodes[i].label).text_size(12.0).line_height(14.4).text_color(p.secondary).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, val_s).text_size(12.0).line_height(14.4).font_medium().text_color(p.ink).whitespace_nowrap()),
                    );
                } else {
                    graph = graph.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(lx)
                            .top(ly)
                            .flex_col()
                            .gap(1.0)
                            .child(kui_ui::text_el(ui, nodes[i].label).text_size(12.0).line_height(14.4).text_color(p.secondary).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, val_s).text_size(14.0).line_height(16.8).font_medium().text_color(p.ink).whitespace_nowrap()),
                    );
                }
            }
            i += 1;
        }
    } else {
        var label_ends: f32[>..] = [];
        var ci: i64 = 0;
        while ci < n + 4 {
            label_ends.push(0.0);
            ci += 1;
        }
        var i: i64 = 0;
        while i < n {
            let br = layout.bars[i];
            if br.h > 0.0 {
                let stg = layout.columns[i];
                let val_s = format_node_value(layout.values[i]);
                let nw = kui_ui::measure_text_width(nodes[i].label, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
                let vw = kui_ui::measure_text_width(val_s, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
                let text_w = ceil(max(nw, vw)) + 1.0;
                let prev_end = if stg >= 0 && stg < label_ends.len { label_ends[stg] } else { 0.0 };
                let left_x, right_x = upright_label_bounds(br.y, br.h, plot_w, text_w, prev_end);
                if stg >= 0 && stg < label_ends.len {
                    label_ends[stg] = min(right_x, left_x + text_w);
                }
                graph = graph.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(left_x)
                        .top(br.x + br.w + 6.0)
                        .w(max(1.0, right_x - left_x))
                        .flex_col()
                        .gap(1.0)
                        .child(kui_ui::text_el(ui, nodes[i].label).text_size(12.0).line_height(14.4).text_color(p.secondary).truncate())
                        .child(kui_ui::text_el(ui, val_s).text_size(14.0).line_height(16.8).font_medium().text_color(p.ink).truncate()),
                );
            }
            i += 1;
        }
    }

    // Floating inspection tooltip with Slide smoothing + measured width clamp
    if has_tip {
        if has_ptr {
            anc_x = ptr_x;
            anc_y = ptr_y;
        }
        let est_w = max(
            kui_ui::measure_text_width(tip_title, 12.0),
            max(kui_ui::measure_text_width(tip_val, 16.0), kui_ui::measure_text_width(tip_note, 12.0)),
        ) + 26.0;
        let tip_w = min(plot_w, max(120.0, est_w));
        let tip_h: f32 = 82.4;
        let tgt_l = kui_ui::clampf(
            if anc_x + 14.0 + tip_w > plot_w { anc_x - 14.0 - tip_w } else { anc_x + 14.0 },
            0.0,
            max(0.0, plot_w - tip_w),
        );
        let tgt_t = kui_ui::clampf(anc_y - 14.0 - tip_h, 0.0, max(0.0, plot_h - tip_h));

        var tx = tgt_l;
        var ty = tgt_t;
        {
            let ts .= ui.state_of(tip_id);
            if !ts.initialized {
                ts.initialized = true;
                ts.primary_slide = kui_ui::slide_new(tgt_l);
                ts.secondary_slide = kui_ui::slide_new(tgt_t);
            } else {
                ts.primary_slide.set(tgt_l, rm);
                ts.secondary_slide.set(tgt_t, rm);
            }
            let vx, mx = ts.primary_slide.value(rm);
            let vy, my = ts.secondary_slide.value(rm);
            tx = kui_ui::clampf(vx, 0.0, max(0.0, plot_w - tip_w));
            ty = kui_ui::clampf(vy, 0.0, max(0.0, plot_h - tip_h));
            if (mx || my) && on_screen { any_anim = true; }
        }

        graph = graph.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "flow-tooltip"))
                .absolute()
                .left(tx)
                .top(ty)
                .max_w(plot_w)
                .px_pad(12.0)
                .py_pad(10.0)
                .flex_col()
                .gap(2.0)
                .rounded(rad)
                .bg(p.stage)
                .border_1()
                .border_color(p.line)
                .shadow_lg()
                .child(kui_ui::text_el(ui, tip_title).text_size(12.0).line_height(16.8).text_color(p.secondary).truncate())
                .child(kui_ui::text_el(ui, tip_val).text_size(16.0).line_height(20.8).font_medium().text_color(p.ink).truncate())
                .child(kui_ui::text_el(ui, tip_note).text_size(12.0).line_height(16.8).text_color(p.faint).truncate()),
        );
    }

    // Empty state overlay
    if layout.total <= 0.0 {
        let emp_lbl: const u8[:] = if sf.empty_label.len > 0 {
            sf.empty_label
        } else {
            kui::tr(ui, "No flows yet", "暂无流向")
        };
        graph = graph.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, emp_lbl).text_size(12.0).line_height(17.0).text_color(p.secondary)),
        );
    }

    if any_anim {
        ui.request_animation_frame();
    }

    // Header title + meta + optional description + period switcher pills (h=36, 14px)
    let detail_s = if sf.period >= 0 && sf.period < period_details.len {
        period_details[sf.period]
    } else {
        ""
    };
    let meta_s = if detail_s.len > 0 {
        str(format_thousands(layout.total), " ", total_lbl, ", ", detail_s)
    } else {
        str(format_thousands(layout.total), " ", total_lbl)
    };

    var title_col = kui_ui::div(ui)
        .flex_col()
        .gap(2.0)
        .child(kui_ui::text_el(ui, sf.title).text_size(16.0).line_height(17.6).font_medium().text_color(p.ink).whitespace_nowrap())
        .child(kui_ui::text_el(ui, meta_s).text_size(14.0).line_height(19.6).text_color(p.secondary).whitespace_nowrap());
    if sf.description.len > 0 {
        title_col = title_col.child(
            kui_ui::text_el(ui, sf.description).text_size(12.0).line_height(17.0).text_color(p.secondary),
        );
    }

    var header_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(title_col);

    if periods.len > 0 {
        let track_bg = if dark { p.tray } else { p.stage };
        let active_bdr = if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { p.line.opacity(0.85) };
        var period_bar = kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(2.0)
            .p(3.0)
            .rounded_full()
            .bg(track_bg)
            .border_1()
            .border_color(p.line);
        pi = 0;
        while pi < periods.len {
            let pid = kui_ui::eid_index(kui_ui::eid_child(base, "flow-period"), pi);
            let sel = sf.period == pi;
            var pill = kui_ui::div(ui)
                .id_u64(pid)
                .role(kgpui::Role.Button)
                .aria_label(periods[pi])
                .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .h(36.0)
                .px_pad(12.0)
                .rounded_full()
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer();
            if sel {
                pill = pill.bg(p.panel).border_1().border_color(active_bdr).shadow_sm();
            } else {
                pill = pill.hover_bg(p.hover.opacity(0.5));
            }
            pill = pill.child(
                kui_ui::text_el(ui, periods[pi])
                    .text_size(14.0)
                    .font_medium()
                    .text_color(if sel { p.ink } else { p.secondary })
                    .whitespace_nowrap(),
            );
            period_bar = period_bar.child(pill);
            pi += 1;
        }
        header_row = header_row.child(period_bar);
    }

    // Accessible flow data table (#flow-data)
    var sr_table = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "flow-data"))
        .absolute()
        .size(1.0)
        .overflow_hidden()
        .role(kgpui::Role.Table)
        .aria_label(kui::tr(ui, "Flow data", "流向数据"));
    li = 0;
    while li < m {
        let bd = layout.bands[li];
        if bd.thickness > 0.0 {
            let s_lbl = nodes[bd.source].label;
            let t_lbl = nodes[bd.target].label;
            let lv = links[li].value as f64;
            let sh10 = round(fraction_f64(lv, layout.values[bd.source]) * 1000.0) as i64;
            let row_txt = str(s_lbl, " → ", t_lbl, " · ", format_thousands(lv), sf.unit, " · ", sh10 / 10, ".", sh10 % 10, "%");
            sr_table = sr_table.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "flow-data-row"), li))
                    .role(kgpui::Role.Row)
                    .aria_label(row_txt),
            );
        }
        li += 1;
    }

    var card = kui_ui::div(ui)
        .relative()
        .w_full()
        .max_w(706.0)
        .py_pad(24.0)
        .px_pad(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(20.0)
        .child(header_row);

    // Column headers (hidden in upright/narrow mode width < 420)
    if !layout.vertical && col_headers.len > 0 {
        let col_usable = max(1.0, plot_w - 110.0);
        var col_row = kui_ui::div(ui).relative().w_full().h(20.0).mt(2.0);
        var c: i64 = 0;
        while c < col_headers.len {
            let cx: f32 = if col_headers.len <= 1 {
                0.0
            } else {
                (c) * col_usable / ((col_headers.len - 1))
            };
            col_row = col_row.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(cx)
                    .top(0.0)
                    .child(kui_ui::text_el(ui, col_headers[c]).text_size(12.0).line_height(20.0).text_color(p.faint).whitespace_nowrap()),
            );
            c += 1;
        }
        card = card.child(col_row);
    }

    card = card.child(graph);

    // Bottom-right Flow particle toggle (hidden when !particle_toggle || rm || layout.total <= 0)
    if sf.particle_toggle && !rm && layout.total > 0.0 {
        let dot_col = if sf.particles { p.ink } else { p.secondary };
        let track_bg = if dark { p.tray } else { p.stage };
        let flow_bg = if sf.particles { track_bg } else { p.panel };
        let flow_toggle = kui_ui::div(ui)
            .w_full()
            .mt(-8.0)
            .flex_row()
            .justify_end()
            .child(
                kui_ui::div(ui)
                    .id_u64(flow_btn_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Flow", "流动"))
                    .aria_toggled(if sf.particles { kgpui::Toggled.True } else { kgpui::Toggled.False })
                    .tab_index(0)
                    .h(32.0)
                    .pl(10.0)
                    .pr(12.0)
                    .rounded_full()
                    .bg(flow_bg)
                    .hover_bg(p.hover)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .cursor_pointer()
                    .child(
                        kui_ui::div(ui)
                            .flex_row()
                            .items_center()
                            .gap(1.0)
                            .child(kui_ui::div(ui).w(4.0).h(3.0).rounded(1.0).bg(dot_col))
                            .child(kui_ui::div(ui).w(4.0).h(3.0).rounded(1.0).bg(dot_col))
                            .child(kui_ui::div(ui).w(4.0).h(3.0).rounded(1.0).bg(dot_col)),
                    )
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Flow", "流动"))
                            .text_size(14.0)
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    ),
            );
        card = card.child(flow_toggle);
    }

    card.child(sr_table)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:sankey-flow");

    var sf = new(
        "sankey-flow-demo",
        kui::tr(ui, "Signup journey", "注册旅程"),
        kui::tr(ui, " people", "人"),
        kui::tr(ui, "signups", "注册"),
    );
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            sf.period = r.int_val & 1;
            sf.particles = r.bool_val;
            sf.focus_kind = (r.int_val >> 1) & 3;
            sf.focus_idx = ((r.int_val >> 3) & 31) - 1;
            sf.pinned = ((r.int_val >> 8) & 1) != 0;
        }
    }

    let nodes: FlowNode[10] = [
        node_new("organic", kui::tr(ui, "Organic", "自然流量"), kui_ui::rgb(0x55adff)).with_column(0),
        node_new("paid", kui::tr(ui, "Paid", "付费"), kui_ui::rgb(0x9c37be)).with_column(0),
        node_new("referral", kui::tr(ui, "Referral", "引荐"), kui_ui::rgb(0xe76e00)).with_column(0),
        node_new("active", kui::tr(ui, "Activated", "已激活"), kui_ui::rgb(0xa8acb4)).with_column(1),
        node_new("inactive", kui::tr(ui, "Not activated", "未激活"), kui_ui::rgb(0x858b95)).with_column(1),
        node_new("free", kui::tr(ui, "Free", "免费"), kui_ui::rgb(0xa8acb4)).with_column(2),
        node_new("pro", kui::tr(ui, "Pro", "专业版"), kui_ui::rgb(0xa8acb4)).with_column(2),
        node_new("team", kui::tr(ui, "Team", "团队版"), kui_ui::rgb(0xa8acb4)).with_column(2),
        node_new("retained", kui::tr(ui, "Retained", "留存"), kui_ui::rgb(0xa8acb4)).with_column(3),
        node_new("churned", kui::tr(ui, "Churned", "流失"), kui_ui::rgb(0x858b95)).with_column(3),
    ];

    let q3 = sf.period != 0;
    let links: FlowLink[15] = [
        link_new("organic", "active", if q3 { 3380.0 } else { 2860.0 }),
        link_new("organic", "inactive", if q3 { 1820.0 } else { 1740.0 }),
        link_new("paid", "active", if q3 { 1990.0 } else { 1420.0 }),
        link_new("paid", "inactive", if q3 { 1910.0 } else { 2080.0 }),
        link_new("referral", "active", if q3 { 1640.0 } else { 1120.0 }),
        link_new("referral", "inactive", if q3 { 460.0 } else { 380.0 }),
        link_new("active", "free", if q3 { 3860.0 } else { 3310.0 }),
        link_new("active", "pro", if q3 { 2310.0 } else { 1560.0 }),
        link_new("active", "team", if q3 { 840.0 } else { 530.0 }),
        link_new("free", "retained", if q3 { 2120.0 } else { 1690.0 }),
        link_new("free", "churned", if q3 { 1740.0 } else { 1620.0 }),
        link_new("pro", "retained", if q3 { 1960.0 } else { 1240.0 }),
        link_new("pro", "churned", if q3 { 350.0 } else { 320.0 }),
        link_new("team", "retained", if q3 { 790.0 } else { 480.0 }),
        link_new("team", "churned", if q3 { 50.0 } else { 50.0 }),
    ];

    let col_headers: (const u8[:])[4] = [
        kui::tr(ui, "Source", "来源"),
        kui::tr(ui, "Activation", "激活"),
        kui::tr(ui, "Plan", "方案"),
        kui::tr(ui, "90 days", "90 天"),
    ];
    let periods: (const u8[:])[2] = ["Q2", "Q3"];
    let period_details: (const u8[:])[2] = [
        kui::tr(ui, "Apr to Jun 2026", "2026 年 4 至 6 月"),
        kui::tr(ui, "Jul to Sep 2026", "2026 年 7 至 9 月"),
    ];

    let el = render_sankey(sf, ui, nodes, links, col_headers, periods, period_details);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = sf.particles;
        let pin_bit: i64 = if sf.pinned { 1 } else { 0 };
        r.int_val = (sf.period & 1)
            | ((sf.focus_kind & 3) << 1)
            | (((sf.focus_idx + 1) & 31) << 3)
            | (pin_bit << 8);
    }
    el
}
