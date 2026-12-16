// WalletStack — Layered card wallet with continuous resting/fanned/opened geometry,
// procedural Metal/Black/Glass/Color card finishes, pointer specular light & 3D tilt,
// mouse & touch vertical drag gestures, multi-currency/locale formatting,
// rolling balance counter, and staggered transaction activity rows.
// Source-to-source pure-K port of KUI registry/src/components/wallet_stack.rs
// and apps/story/src/extra_story/wallet_stack.rs.

namespace kui_wallet_stack;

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

let CARD_BASE_W: f32 = 296.0;
let CARD_ASPECT: f32 = 53.98 / 85.6;
let MARGIN: f32 = 12.0;
let CARD_FAN: f32 = 0.24;
let OPEN_SCALE: f32 = 0.88;
let SHADOW_GUTTER: f32 = 76.0;
let TEX_CARD_W: i32 = 192;
let TEX_CARD_H: i32 = 121;
let TEX_LIGHT_SZ: i32 = 64;
let MAX_CARD_TXNS: i64 = 8;

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_chinese(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn t_loc(ui: const kui_ui::Ui&, en: const u8[:], zh: const u8[:]) -> const u8[:] {
    if is_chinese(ui) { return zh; }
    en
}

enum WalletVariant {
    Metal,
    Black,
    Glass,
    Color,
}

enum WalletFinish {
    Paper,
    Graphite,
    Clay,
    Photo,
}

fn finish_to_variant(f: WalletFinish) -> WalletVariant {
    match f {
        Paper => WalletVariant.Metal,
        Graphite => WalletVariant.Black,
        Clay => WalletVariant.Color,
        Photo => WalletVariant.Glass,
    }
}

enum WalletNetwork {
    Fictional,
    Hidden,
    Label,
    Svg,
}

enum CardTexture {
    Metal,
    Black,
    Glass,
    Color,
    Light,
}

fn variant_texture(v: WalletVariant) -> CardTexture {
    match v {
        Metal => CardTexture.Metal,
        Black => CardTexture.Black,
        Glass => CardTexture.Glass,
        Color => CardTexture.Color,
    }
}

// Separate procedural RGBA8 texture caches matching Rust TextureAsset (Black never populates Light).
var tex_metal_cache: u8[>..] = [];
var tex_black_cache: u8[>..] = [];
var tex_glass_cache: u8[>..] = [];
var tex_color_cache: u8[>..] = [];
var tex_light_cache: u8[>..] = [];

fn clamp_u8(v: f32) -> u8 {
    let r = round(v);
    if r <= 0.0 { return 0; }
    if r >= 255.0 { return 255; }
    r as u8
}

fn build_texture(kind: CardTexture, dst: u8[>..]& ) {
    if dst.len > 0 { return; }
    let tw = if kind == CardTexture.Light { TEX_LIGHT_SZ } else { TEX_CARD_W };
    let th = if kind == CardTexture.Light { TEX_LIGHT_SZ } else { TEX_CARD_H };
    let total = (tw as i64) * th * 4;
    dst.resize(total, 0);
    var py: i32 = 0;
    while py < th {
        let v = py / max(1.0, (th - 1) as f32);
        var px: i32 = 0;
        while px < tw {
            let u = px / max(1.0, (tw - 1) as f32);
            let ux = px as u32;
            let uy = py as u32;
            let hash = ((ux * 374761393) ^ (uy * 668265263)) * 2246822519;
            let grain = (((hash >> 24) & 255) as f32) / 255.0 - 0.5;
            var rr: f32 = 0.0;
            var gg: f32 = 0.0;
            var bb: f32 = 0.0;
            var aa: f32 = 255.0;
            match kind {
                Light => {
                    let dx = (u - 0.5) * 2.0;
                    let dy = (v - 0.5) * 2.0;
                    let d = sqrt(dx * dx + dy * dy);
                    let fall = max(0.0, 1.0 - d * 2.2);
                    rr = 255.0;
                    gg = 255.0;
                    bb = 255.0;
                    aa = 92.0 * fall * fall;
                },
                Metal => {
                    let x = u - 0.58;
                    let y = (v - 0.46) * 0.86;
                    let d = sqrt(x * x + y * y);
                    let ang = atan2(y, x);
                    let cone = cos(3.0 * ang + 0.68) * (0.42 + 0.58 * exp(-2.2 * d));
                    let brushed = 0.8 * sin(v * 337.4) + 0.4 * sin(v * 852.1) + 2.2 * grain;
                    let lum = 225.0 + 17.0 * cone + 13.0 * exp(-9.0 * d) + 6.0 * (1.0 - v) + brushed;
                    rr = lum;
                    gg = lum + 1.0;
                    bb = lum + 3.0;
                    aa = 255.0;
                },
                Black => {
                    let x = u - 0.72;
                    let y = (v - 0.57) * 0.84;
                    let theta = atan2(y, x);
                    let d = sqrt(x * x + y * y);
                    let wave = 0.5 + 0.5 * cos(d * 198.0 + 2.8 * sin(theta * 13.0 + d * 31.0));
                    let w2 = wave * wave;
                    let w4 = w2 * w2;
                    let ridge = w4 * w4 * wave;
                    let beam = 10.0 * max(0.0, 1.0 - 0.68 * u - 0.74 * v);
                    let lum = 17.0 + 12.0 * ridge + beam + 3.0 * grain;
                    rr = lum;
                    gg = lum + 6.0;
                    bb = lum + 11.0;
                    aa = 255.0;
                },
                Glass => {
                    let upper = 47.0 * max(0.0, 1.0 - 0.72 * u - 1.1 * v);
                    let uv = u * v;
                    let lower = 25.0 * uv * uv;
                    let frost = 7.0 * grain;
                    rr = 40.0 + upper + lower + frost;
                    gg = 104.0 + upper - 10.0 * v + frost;
                    bb = 98.0 + upper + 0.5 * lower + frost;
                    aa = 244.0;
                },
                Color => {
                    let light_v = 75.0 * max(0.0, 1.0 - u * 0.85 - v * 0.6) + grain * 6.0;
                    rr = 231.0;
                    gg = 255.0;
                    bb = 243.0;
                    aa = max(0.0, light_v);
                },
            }
            let idx = ((py as i64) * tw + px) * 4;
            dst[idx] = clamp_u8(rr);
            dst[idx + 1] = clamp_u8(gg);
            dst[idx + 2] = clamp_u8(bb);
            dst[idx + 3] = clamp_u8(aa);
            px += 1;
        }
        py += 1;
    }
}

fn ensure_texture(kind: CardTexture) {
    match kind {
        Metal => build_texture(CardTexture.Metal, tex_metal_cache),
        Black => build_texture(CardTexture.Black, tex_black_cache),
        Glass => build_texture(CardTexture.Glass, tex_glass_cache),
        Color => build_texture(CardTexture.Color, tex_color_cache),
        Light => build_texture(CardTexture.Light, tex_light_cache),
    }
}

fn reset_texture_caches() {
    tex_metal_cache.resize(0, 0);
    tex_black_cache.resize(0, 0);
    tex_glass_cache.resize(0, 0);
    tex_color_cache.resize(0, 0);
    tex_light_cache.resize(0, 0);
}

fn has_texture_cached(kind: CardTexture) -> bool {
    match kind {
        Metal => tex_metal_cache.len > 0,
        Black => tex_black_cache.len > 0,
        Glass => tex_glass_cache.len > 0,
        Color => tex_color_cache.len > 0,
        Light => tex_light_cache.len > 0,
    }
}

fn render_texture_el(ui: kui_ui::Ui&, kind: CardTexture, w_px: f32, h_px: f32) -> kui_ui::El {
    ensure_texture(kind);
    match kind {
        Metal => kui_ui::raster_el(ui, w_px, h_px, TEX_CARD_W, TEX_CARD_H, tex_metal_cache),
        Black => kui_ui::raster_el(ui, w_px, h_px, TEX_CARD_W, TEX_CARD_H, tex_black_cache),
        Glass => kui_ui::raster_el(ui, w_px, h_px, TEX_CARD_W, TEX_CARD_H, tex_glass_cache),
        Color => kui_ui::raster_el(ui, w_px, h_px, TEX_CARD_W, TEX_CARD_H, tex_color_cache),
        Light => kui_ui::raster_el(ui, w_px, h_px, TEX_LIGHT_SZ, TEX_LIGHT_SZ, tex_light_cache),
    }
}

fn ws_s16(dst: u8[..16]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 16); while i < n { dst.push(s[i]); i += 1; } }
fn ws_s32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn ws_s64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 64); while i < n { dst.push(s[i]); i += 1; } }

struct WalletTransaction {
    id: u8[..32] = [],
    merchant: u8[..64] = [],
    detail: u8[..64] = [],
    amount: f64 = 0.0,
    glyph: kui::Glyph = kui::Glyph.Card,
    has_avatar: bool = false,
    av_c0: u32 = 0,
    av_c1: u32 = 0,
    av_c2: u32 = 0,
}

fn make_transaction(
    id: const u8[:],
    merchant: const u8[:],
    detail: const u8[:],
    amount: f64,
    glyph: kui::Glyph = kui::Glyph.Card,
) -> WalletTransaction {
    var tx = WalletTransaction {
        amount: amount,
        glyph: glyph,
        has_avatar: false,
        av_c0: 0,
        av_c1: 0,
        av_c2: 0,
    };
    ws_s32(tx.id, id);
    ws_s64(tx.merchant, merchant);
    ws_s64(tx.detail, detail);
    tx
}

fn make_avatar_transaction(
    id: const u8[:],
    merchant: const u8[:],
    detail: const u8[:],
    amount: f64,
    c0: u32,
    c1: u32,
    c2: u32,
) -> WalletTransaction {
    var tx = make_transaction(id, merchant, detail, amount, kui::Glyph.User);
    tx.has_avatar = true;
    tx.av_c0 = c0;
    tx.av_c1 = c1;
    tx.av_c2 = c2;
    tx
}

struct WalletStackCard {
    id: u8[..32] = [],
    issuer: u8[..64] = [],
    product: u8[..64] = [],
    last_four_bytes: u8[4] = [48, 48, 48, 48],
    last_four_len: i64 = 0,
    holder: u8[..64] = [],
    variant: WalletVariant = WalletVariant.Metal,
    has_tint: bool = false,
    tint_hex: u32 = 0x03513a,
    expires: u8[..16] = [],
    network: WalletNetwork = WalletNetwork.Fictional,
    network_label: u8[..32] = [],
    network_svg: u8[..64] = [],
    has_image: bool = false,
    image_c0: u32 = 0,
    image_c1: u32 = 0,
    balance: f64 = 0.0,
    balance_label: u8[..64] = [],
    transactions: WalletTransaction[8] = [
        WalletTransaction {}, WalletTransaction {}, WalletTransaction {}, WalletTransaction {},
        WalletTransaction {}, WalletTransaction {}, WalletTransaction {}, WalletTransaction {},
    ],
    tx_count: i64 = 0,
}

fn sanitize_last_four(raw: const u8[:]) -> u8[4], i64 {
    var digits: u8[>..] = [];
    var i: i64 = 0;
    while i < raw.len {
        let ch = raw[i];
        if ch >= '0' && ch <= '9' {
            digits.push(ch);
        }
        i += 1;
    }
    var out: u8[4] = [0, 0, 0, 0];
    let start = if digits.len > 4 { digits.len - 4 } else { 0 };
    let count = digits.len - start;
    var j: i64 = 0;
    while j < count && j < 4 {
        out[j] = digits[start + j];
        j += 1;
    }
    return out, count;
}

fn card_last_four_str(card: const WalletStackCard&) -> u8[>..] {
    var out: u8[>..] = [];
    var i: i64 = 0;
    while i < card.last_four_len && i < 4 {
        out.push(card.last_four_bytes[i]);
        i += 1;
    }
    out
}

fn make_card(
    id: const u8[:],
    issuer: const u8[:],
    product: const u8[:],
    last_four: const u8[:],
    holder: const u8[:],
    balance: f64,
    balance_label: const u8[:],
) -> WalletStackCard {
    let lf, lf_len = sanitize_last_four(last_four);
    var c = WalletStackCard {
        last_four_bytes: lf,
        last_four_len: lf_len,
        balance: balance,
        ..
    };
    ws_s32(c.id, id);
    ws_s64(c.issuer, issuer);
    ws_s64(c.product, product);
    ws_s64(c.holder, holder);
    ws_s64(c.balance_label, balance_label);
    c
}

fn card_with_variant(c: WalletStackCard, v: WalletVariant) -> WalletStackCard {
    var out = c;
    out.variant = v;
    out
}

fn card_with_finish(c: WalletStackCard, f: WalletFinish) -> WalletStackCard {
    card_with_variant(c, finish_to_variant(f))
}

fn card_with_tint(c: WalletStackCard, hex: u32) -> WalletStackCard {
    var out = c;
    out.has_tint = true;
    out.tint_hex = hex;
    out
}

fn card_with_expiration(c: WalletStackCard, exp_str: const u8[:]) -> WalletStackCard {
    var out = c;
    ws_s16(out.expires, exp_str);
    out
}

fn card_with_network(c: WalletStackCard, net: WalletNetwork, lbl: const u8[:] = "", svg: const u8[:] = "") -> WalletStackCard {
    var out = c;
    out.network = net;
    ws_s32(out.network_label, lbl);
    ws_s64(out.network_svg, svg);
    out
}

fn card_with_image(c: WalletStackCard, c0: u32, c1: u32) -> WalletStackCard {
    var out = c;
    out.has_image = true;
    out.image_c0 = c0;
    out.image_c1 = c1;
    out
}

fn card_push_txn(c: WalletStackCard&, tx: WalletTransaction) {
    if c.tx_count >= MAX_CARD_TXNS { return; }
    c.transactions[c.tx_count] = tx;
    c.tx_count += 1;
}

struct WalletStackSelected {
    has_card: bool = false,
    card_id: u8[..32] = [],
    issuer: u8[..64] = [],
}

struct Pose {
    top: f32,
    scale: f32,
}

fn mix_pose(a: Pose, b: Pose, t: f32) -> Pose {
    Pose {
        top: a.top + (b.top - a.top) * t,
        scale: a.scale + (b.scale - a.scale) * t,
    }
}

fn card_pose(i: i64, position: f32, open: f32, fan: f32, h: f32, stage: f32, count: i64) -> Pose {
    let max_idx = max(0, count - 1) as f32;
    let clamped = kui_ui::clampf(position, 0.0, max_idx);
    let d = i - clamped;
    let pocket = stage - 29.6;
    let front = Pose {
        top: h * (0.60 + CARD_FAN * fan),
        scale: 1.0,
    };
    let closed = if d >= 0.0 {
        Pose {
            top: front.top - h * (0.074 + 0.16 * fan) * d,
            scale: max(0.60, 1.0 - 0.05 * d),
        }
    } else {
        let depth = -d;
        mix_pose(
            front,
            Pose {
                top: pocket + 7.0 * max(0.0, depth - 1.0),
                scale: min(0.96, 0.90 + 0.02 * max(0.0, depth - 1.0)),
            },
            min(1.0, depth),
        )
    };
    let weight = max(0.0, 1.0 - abs(d));
    let tail_i = min(4, max(0, count - (i + 1))) as f32;
    let tail_s = min(3, max(0, count - (i + 1))) as f32;
    let tucked = Pose {
        top: pocket + tail_i * 6.0,
        scale: min(0.96, 0.90 + tail_s * 0.02),
    };
    let lifted = Pose {
        top: MARGIN,
        scale: OPEN_SCALE,
    };
    var pose = mix_pose(closed, mix_pose(tucked, lifted, weight), open);
    pose.top += (position - clamped) * max(40.0, pocket - front.top) * (1.0 - open);
    pose
}

fn resist(val: f32, max_val: f32) -> f32 {
    let edge = kui_ui::clampf(val, 0.0, max_val);
    let over = val - edge;
    edge + over / (2.8 + abs(over) * 2.0)
}

// Multi-currency / locale amount formatter matching Rust `format_amount`.
fn ascii_upper_buf(s: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var i: i64 = 0;
    while i < s.len {
        var ch = s[i];
        if ch >= 'a' && ch <= 'z' { ch = ch - 32; }
        out.push(ch);
        i += 1;
    }
    out
}

fn locale_lang_buf(locale: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var i: i64 = 0;
    while i < locale.len {
        var ch = locale[i];
        if ch == '-' || ch == '_' { break; }
        if ch >= 'A' && ch <= 'Z' { ch = ch + 32; }
        out.push(ch);
        i += 1;
    }
    if out.len == 0 {
        out.append("en");
    }
    out
}

fn bytes_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i] != b[i] { return false; }
        i += 1;
    }
    true
}

fn format_amount(val: f64, code_in: const u8[:], locale: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    // NaN / Inf check
    if val != val || val > 1e300 || val < -1e300 {
        out.append("—");
        return out;
    }
    let code = ascii_upper_buf(code_in);
    let lang = locale_lang_buf(locale);

    var precision: i64 = 2;
    if bytes_eq(code, "JPY") || bytes_eq(code, "KRW") || bytes_eq(code, "VND")
        || bytes_eq(code, "CLP") || bytes_eq(code, "XAF") || bytes_eq(code, "XOF")
        || bytes_eq(code, "XPF")
    {
        precision = 0;
    } else if bytes_eq(code, "BHD") || bytes_eq(code, "KWD") || bytes_eq(code, "OMR")
        || bytes_eq(code, "JOD") || bytes_eq(code, "TND")
    {
        precision = 3;
    }

    var group_sep: const u8[:] = ",";
    var dec_sep: const u8[:] = ".";
    var after = false;
    if bytes_eq(lang, "de") || bytes_eq(lang, "es") || bytes_eq(lang, "it")
        || bytes_eq(lang, "pt") || bytes_eq(lang, "nl")
    {
        group_sep = ".";
        dec_sep = ",";
        after = !bytes_eq(lang, "pt");
    } else if bytes_eq(lang, "fr") || bytes_eq(lang, "ru") || bytes_eq(lang, "sv")
        || bytes_eq(lang, "pl")
    {
        group_sep = "\xe2\x80\xaf";
        dec_sep = ",";
        after = true;
    }

    let scale_pow: f64 = if precision == 0 { 1.0 } else if precision == 3 { 1000.0 } else { 100.0 };
    let scale_i: i64 = if precision == 0 { 1 } else if precision == 3 { 1000 } else { 100 };
    let total_units = round(abs(val) * scale_pow) as i64;
    let whole = total_units / scale_i;
    let frac = total_units % scale_i;

    var wbuf: u8[>..] = [];
    format(wbuf, whole);

    let is_hi = bytes_eq(lang, "hi");
    var grouped: u8[>..] = [];
    var wi: i64 = 0;
    while wi < wbuf.len {
        let tail = wbuf.len - wi;
        let grp_sz: i64 = if is_hi && tail > 3 { 2 } else { 3 };
        let rem = if grp_sz == 2 { tail - 3 } else { tail };
        if wi > 0 && (rem % grp_sz) == 0 {
            grouped.append(group_sep);
        }
        grouped.push(wbuf[wi]);
        wi += 1;
    }

    if precision > 0 {
        grouped.append(dec_sep);
        if precision == 3 {
            if frac < 100 { grouped.push('0'); }
            if frac < 10 { grouped.push('0'); }
        } else {
            if frac < 10 { grouped.push('0'); }
        }
        format(grouped, frac);
    }

    var sym: u8[>..] = [];
    var sym_is_code = false;
    if bytes_eq(code, "USD") {
        if bytes_eq(lang, "en") { sym.append("$"); } else { sym.append("US$"); }
    } else if bytes_eq(code, "EUR") {
        sym.append("€");
    } else if bytes_eq(code, "GBP") {
        sym.append("£");
    } else if bytes_eq(code, "JPY") {
        sym.append("¥");
    } else if bytes_eq(code, "CNY") {
        sym.append("CN¥");
    } else if bytes_eq(code, "CAD") {
        sym.append("CA$");
    } else if bytes_eq(code, "AUD") {
        sym.append("A$");
    } else if bytes_eq(code, "INR") {
        sym.append("₹");
    } else if bytes_eq(code, "KRW") {
        sym.append("₩");
    } else if bytes_eq(code, "BRL") {
        sym.append("R$");
    } else {
        sym.append(code);
        sym_is_code = true;
    }

    if val < 0.0 {
        out.append("−");
    }
    if after {
        out.append(grouped);
        out.push(0xc2);
        out.push(0xa0);
        out.append(sym);
    } else if sym_is_code {
        out.append(sym);
        out.push(0xc2);
        out.push(0xa0);
        out.append(grouped);
    } else {
        out.append(sym);
        out.append(grouped);
    }
    out
}

fn format_txn_amount(val: f64, code: const u8[:], locale: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    if val > 0.0 {
        out.push('+');
    }
    let formatted = format_amount(val, code, locale);
    out.append(formatted);
    out
}

// Rotated Glyph.Arrow (PI radians = left arrow) for the Back ("All cards") pill.
fn render_back_arrow(ui: kui_ui::Ui&, side: f32, color: kgpui::Hsla) -> kui_ui::El {
    let sc = side / 16.0;
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kgpui::Point { x: 13.0 * sc, y: 8.0 * sc });
    pb.line_to(kgpui::Point { x: 3.5 * sc, y: 8.0 * sc });
    pb.move_to(kgpui::Point { x: 7.5 * sc, y: 4.0 * sc });
    pb.line_to(kgpui::Point { x: 3.5 * sc, y: 8.0 * sc });
    pb.line_to(kgpui::Point { x: 7.5 * sc, y: 12.0 * sc });
    pb.stroke_into(dl, max(1.1, 1.45 * sc), color, true);
    kui_ui::canvas_dl_el(ui, side, side, dl)
}

// Vector chrome over card finish: chip traces, contactless bezier waves, masked dots, orbit mark, border.
fn render_card_chrome(
    ui: kui_ui::Ui&,
    card: const WalletStackCard&,
    w_px: f32,
    h_px: f32,
    radius: f32,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    let s = w_px / CARD_BASE_W;
    let gold = card.variant == WalletVariant.Metal;
    let ink = kui_ui::rgb(if gold { 0x202224 } else { 0xe9f3f3 });
    let chip_edge = kui_ui::rgb(if gold { 0x876037 } else { 0x69737e });

    // Chip outer border & circuit traces
    let tw = max(0.55, 0.65 * s);
    pb.reset();
    pb.add_rounded_rect(25.2 * s, 63.6 * s, 40.2 * s, 30.6 * s, 5.0 * s, 5.0 * s);
    pb.stroke_into(dl, max(0.5, 0.55 * s), chip_edge, true);

    let trace_col = chip_edge.opacity(0.70);
    pb.reset();
    pb.move_to(kgpui::Point { x: 25.4 * s, y: 72.8 * s }); pb.line_to(kgpui::Point { x: 35.0 * s, y: 72.8 * s }); pb.line_to(kgpui::Point { x: 38.2 * s, y: 76.4 * s });
    pb.move_to(kgpui::Point { x: 25.4 * s, y: 85.4 * s }); pb.line_to(kgpui::Point { x: 35.0 * s, y: 85.4 * s }); pb.line_to(kgpui::Point { x: 38.2 * s, y: 81.8 * s });
    pb.move_to(kgpui::Point { x: 65.1 * s, y: 72.8 * s }); pb.line_to(kgpui::Point { x: 54.7 * s, y: 72.8 * s }); pb.line_to(kgpui::Point { x: 51.5 * s, y: 76.4 * s });
    pb.move_to(kgpui::Point { x: 65.1 * s, y: 85.4 * s }); pb.line_to(kgpui::Point { x: 54.7 * s, y: 85.4 * s }); pb.line_to(kgpui::Point { x: 51.5 * s, y: 81.8 * s });
    pb.move_to(kgpui::Point { x: 44.8 * s, y: 64.0 * s }); pb.line_to(kgpui::Point { x: 44.8 * s, y: 69.0 * s });
    pb.move_to(kgpui::Point { x: 44.8 * s, y: 89.0 * s }); pb.line_to(kgpui::Point { x: 44.8 * s, y: 93.8 * s });
    pb.stroke_into(dl, tw, trace_col, true);

    // Contactless wave quadratic bezier curves matching Rust `paint_contact` (`r * 1.18`)
    let radii: f32[4] = [3.0, 6.0, 9.0, 12.0];
    let ang: f32 = 0.63;
    let sa = sin(ang);
    let ca = cos(ang);
    var ri: i64 = 0;
    while ri < 4 {
        let r = radii[ri];
        pb.reset();
        pb.move_to(kgpui::Point { x: (78.0 + r * ca) * s, y: (79.0 - r * sa) * s });
        pb.quad_to(
            kgpui::Point { x: (78.0 + r * 1.18) * s, y: 79.0 * s },
            kgpui::Point { x: (78.0 + r * ca) * s, y: (79.0 + r * sa) * s },
        );
        pb.stroke_into(dl, max(0.8, 1.05 * s), ink.opacity(0.70), true);
        ri += 1;
    }

    // 3 groups of 4 masked card number dots at (21.8 + g*24 + d*3.55, 118.7)
    var g: i64 = 0;
    while g < 3 {
        var d: i64 = 0;
        while d < 4 {
            let dx = (21.8 + g * 24.0 + d * 3.55) * s;
            pb.reset();
            pb.add_circle(dx + 1.3 * s, 120.0 * s, 1.3 * s, 8);
            pb.fill_into(dl, ink.opacity(0.83));
            d += 1;
        }
        g += 1;
    }

    // Fictional "orbit" network ring + slash `(245.5, 153 -> 248, 151)`
    if card.network == WalletNetwork.Fictional {
        pb.reset();
        pb.add_arc(241.0 * s, 159.5 * s, 5.7 * s, -0.7, 4.7, 16);
        pb.move_to(kgpui::Point { x: 245.5 * s, y: 153.0 * s });
        pb.line_to(kgpui::Point { x: 248.0 * s, y: 151.0 * s });
        pb.stroke_into(dl, max(1.4, 2.0 * s), ink, true);
    }

    // Crisp rim outline (`white 0.27` on Metal, `0.15` on dark cards)
    pb.reset();
    pb.add_rounded_rect(0.5, 0.5, max(1.0, w_px - 1.0), max(1.0, h_px - 1.0), radius, radius);
    pb.stroke_into(dl, 1.0, kgpui::white().opacity(if gold { 0.27 } else { 0.15 }), true);

    kui_ui::canvas_dl_el(ui, w_px, h_px, dl)
}

enum DragAxis {
    Pending,
    Vertical,
    Horizontal,
}

struct WalletDrag {
    active: bool = false,
    start_x: f32 = 0.0,
    start_y: f32 = 0.0,
    start_value: f32 = 0.0,
    value: f32 = 0.0,
    open: bool = false,
    front: i64 = 0,
    step: f32 = 120.0,
    start_secs: f64 = 0.0,
    last_time: f32 = 0.0,
    last_y: f32 = 0.0,
    speed: f32 = 0.0,
    axis: DragAxis = DragAxis.Pending,
    touch: bool = false,
    has_tap: bool = false,
    tap: i64 = 0,
}

let MAX_WALLET_CARDS: i64 = 16;
let MAX_WALLET_HISTORY: i64 = 64;

struct State {
    id_str: const u8[:] = "wallet-demo",
    label: const u8[:] = "",
    currency: const u8[:] = "USD",
    locale: const u8[:] = "en-US",
    max_width: f32 = CARD_BASE_W,
    cards: WalletStackCard[16] = [
        WalletStackCard {}, WalletStackCard {}, WalletStackCard {}, WalletStackCard {},
        WalletStackCard {}, WalletStackCard {}, WalletStackCard {}, WalletStackCard {},
        WalletStackCard {}, WalletStackCard {}, WalletStackCard {}, WalletStackCard {},
        WalletStackCard {}, WalletStackCard {}, WalletStackCard {}, WalletStackCard {},
    ],
    card_count: i64 = 0,
    front: i64 = 0,
    opened: bool = false,
    position: kui_ui::Slide = kui_ui::Slide {},
    open_slide: kui_ui::Slide = kui_ui::Slide {},
    fan: kui_ui::Slide = kui_ui::Slide {},
    hover: kui_ui::Slide = kui_ui::Slide {},
    highlight: i64 = -1,
    light_x: kui_ui::Slide = kui_ui::Slide {},
    light_y: kui_ui::Slide = kui_ui::Slide {},
    device_light: bool = false,
    mouse_inside: bool = false,
    touch_mode: bool = false,
    drag: WalletDrag = WalletDrag {},
    suppress_click: bool = false,
    amount_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    detail_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    announcement: u8[..128] = [],
    history: WalletStackSelected[64] = [
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
        WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {}, WalletStackSelected {},
    ],
    history_count: i64 = 0,
    initialized: bool = false,
}

fn new(id: const u8[:] = "wallet-demo") -> State {
    State {
        id_str: id,
        label: "",
        currency: "USD",
        locale: "en-US",
        max_width: CARD_BASE_W,
        card_count: 0,
        front: 0,
        opened: false,
        position: kui_ui::slide_new(0.0),
        open_slide: kui_ui::slide_new(0.0),
        fan: kui_ui::slide_snappy(0.0),
        hover: kui_ui::slide_snappy(0.0),
        highlight: -1,
        light_x: kui_ui::slide_snappy(0.0),
        light_y: kui_ui::slide_snappy(0.0),
        device_light: false,
        mouse_inside: false,
        touch_mode: false,
        drag: WalletDrag {},
        suppress_click: false,
        amount_clock: kui_ui::phase_clock_new(),
        detail_clock: kui_ui::phase_clock_new(),
        announcement: [],
        history_count: 0,
        initialized: false,
        ..
    }
}

fn set_cards(st: State&, src: const WalletStackCard[:]) {
    let n = min(src.len, MAX_WALLET_CARDS);
    var i: i64 = 0;
    while i < n {
        st.cards[i] = src[i];
        i += 1;
    }
    st.card_count = n;
    if st.front >= n {
        st.front = max(0, n - 1);
    }
    if n == 0 {
        st.opened = false;
    }
}

fn new_with_cards(id: const u8[:], cards: const WalletStackCard[:]) -> State {
    var st = new(id);
    st.set_cards(cards);
    st
}

fn with_label(st: State&, lbl: const u8[:]) { st.label = lbl; }
fn with_currency(st: State&, code: const u8[:]) { st.currency = code; }
fn with_locale(st: State&, loc: const u8[:]) { st.locale = loc; }
fn with_width(st: State&, w: f32) { st.max_width = max(120.0, w); }

fn front_card_id(st: const State&) -> const u8[:] {
    if st.front >= 0 && st.front < st.card_count {
        return st.cards[st.front].id;
    }
    ""
}

fn selected_card_id(st: const State&) -> const u8[:] {
    if st.opened && st.front >= 0 && st.front < st.card_count {
        return st.cards[st.front].id;
    }
    ""
}

fn set_device_light(st: State&, active: bool, tx: f32, ty: f32, reduced: bool) {
    st.device_light = active;
    let cx = if active && tx == tx { kui_ui::clampf(tx, -1.0, 1.0) } else { 0.0 };
    let cy = if active && ty == ty { kui_ui::clampf(ty, -1.0, 1.0) } else { 0.0 };
    st.light_x.set(cx, reduced);
    st.light_y.set(cy, reduced);
}

fn root_eid(st: const State&) -> u64 { kui_ui::eid_hash(st.id_str) }
fn stage_eid(st: const State&) -> u64 { kui_ui::eid_child(root_eid(st), "wallet-stage") }
fn back_eid(st: const State&) -> u64 { kui_ui::eid_child(root_eid(st), "wallet-back") }
fn card_eid(st: const State&, idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(root_eid(st), "wallet-card"), idx)
}

fn focus_front(st: const State&, ui: kui_ui::Ui&) {
    if st.front >= 0 && st.front < st.card_count {
        ui.set_focus(card_eid(st, st.front));
    }
}

fn push_ann(dst: u8[..128]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && dst.len < 128 {
        dst.push(s[i]);
        i += 1;
    }
}

fn select_card(st: State&, idx: i64, open_next: bool, do_focus: bool, reduced: bool, ui: kui_ui::Ui&) {
    if st.card_count == 0 { return; }
    let last = st.card_count - 1;
    let clamped = if idx < 0 { 0 } else if idx > last { last } else { idx };
    let moved = clamped != st.front;
    let changed = open_next != st.opened;
    st.front = clamped;
    st.opened = open_next;
    st.position.duration(clamped, 0.40, reduced);
    st.open_slide.duration(if open_next { 1.0 } else { 0.0 }, 0.40, reduced);
    st.fan.duration(if !open_next && st.mouse_inside && !st.touch_mode { 1.0 } else { 0.0 }, 0.32, reduced);
    if open_next && (moved || changed) {
        st.amount_clock.restart(reduced);
        st.detail_clock.restart(reduced);
    }
    if do_focus {
        ui.set_focus(card_eid(st, clamped));
    }
    if moved || changed {
        let heading = st.cards[clamped].issuer;
        st.announcement.resize(0);
        var tmp: u8[>..] = [];
        if is_chinese(ui) {
            tmp.append(heading);
            tmp.append("，第 ");
            format(tmp, clamped + 1);
            tmp.append(" 张，共 ");
            format(tmp, st.card_count);
            tmp.append(" 张");
        } else {
            tmp.append(heading);
            tmp.append(", ");
            format(tmp, clamped + 1);
            tmp.append(" of ");
            format(tmp, st.card_count);
        }
        push_ann(st.announcement, tmp);
    }
    if (changed || (open_next && moved)) && st.history_count < MAX_WALLET_HISTORY {
        var ev = WalletStackSelected { has_card: open_next };
        if open_next {
            ws_s32(ev.card_id, st.cards[clamped].id);
            ws_s64(ev.issuer, st.cards[clamped].issuer);
        }
        st.history[st.history_count] = ev;
        st.history_count += 1;
    }
    ui.request_animation_frame();
}

fn toggle_card(st: State&, idx: i64, reduced: bool, ui: kui_ui::Ui&) {
    let next_open = !st.opened || idx != st.front;
    select_card(st, idx, next_open, true, reduced, ui);
}

fn hit_test_card(st: const State&, ui: const kui_ui::Ui&, px: f32, py: f32) -> i64 {
    let pt = kui_ui::point(px, py);
    // Cards are drawn back-to-front (len-1 down to 0), so 0..len checks frontmost first
    var i: i64 = 0;
    while i < st.card_count {
        let b = ui.bounds_of(card_eid(st, i));
        if b.size.width > 0.0 && b.size.height > 0.0 && b.contains(pt) {
            return i;
        }
        i += 1;
    }
    -1
}

fn begin_drag(st: State&, px: f32, py: f32, touch: bool, rm: bool, ui: kui_ui::Ui&) {
    if st.card_count == 0 || st.drag.active { return; }
    var tap_idx: i64 = -1;
    if touch {
        tap_idx = hit_test_card(st, ui, px, py);
        if tap_idx < 0 { return; }
    }
    st.suppress_click = false;
    if touch {
        st.touch_mode = true;
        st.fan.reset(0.0);
        st.hover.reset(0.0);
        if !st.device_light {
            st.light_x.reset(0.0);
            st.light_y.reset(0.0);
        }
    }
    let sb = ui.bounds_of(stage_eid(st));
    let raw_h = if sb.size.height > 221.0 { sb.size.height - 220.0 } else { st.max_width * CARD_ASPECT };
    let h = max(1.0, raw_h);
    let fan_v, _ = st.fan.value(rm);
    let at_rest = h * (0.60 + CARD_FAN * kui_ui::clamp01(fan_v));
    let step = if st.opened {
        max(48.0, at_rest - MARGIN)
    } else {
        max(64.0, h + 220.0 - 29.6 - at_rest)
    };
    let start_val = if st.opened {
        let ov, _ = st.open_slide.value(rm);
        ov
    } else {
        let pv, _ = st.position.value(rm);
        pv
    };
    st.drag = WalletDrag {
        active: true,
        start_x: px,
        start_y: py,
        start_value: start_val,
        value: start_val,
        open: st.opened,
        front: st.front,
        step: step,
        start_secs: kui_ui::now_secs(),
        last_time: 0.0,
        last_y: py,
        speed: 0.0,
        axis: DragAxis.Pending,
        touch: touch,
        has_tap: tap_idx >= 0,
        tap: tap_idx,
    };
    focus_front(st, ui);
    ui.request_animation_frame();
}

fn move_drag(st: State&, px: f32, py: f32, touch: bool, ui: kui_ui::Ui&) {
    if !st.drag.active || st.drag.touch != touch { return; }
    let dx = px - st.drag.start_x;
    let dy = py - st.drag.start_y;
    if st.drag.axis == DragAxis.Pending && max(abs(dx), abs(dy)) >= 5.0 {
        st.drag.axis = if abs(dy) > abs(dx) { DragAxis.Vertical } else { DragAxis.Horizontal };
        st.suppress_click = true;
    }
    if st.drag.axis != DragAxis.Vertical { return; }
    let now_age = max(0.0, (kui_ui::now_secs() - st.drag.start_secs) as f32);
    let dt = now_age - st.drag.last_time;
    if dt > 0.004 && py != st.drag.last_y {
        st.drag.speed = kui_ui::clampf((py - st.drag.last_y) / dt, -2600.0, 2600.0);
        st.drag.last_time = now_age;
        st.drag.last_y = py;
    }
    let target = dy / max(1.0, st.drag.step);
    if st.drag.open {
        st.drag.value = kui_ui::clamp01(st.drag.start_value - target);
    } else {
        let max_idx = max(0, st.card_count - 1) as f32;
        st.drag.value = resist(st.drag.start_value + target, max_idx);
    }
    ui.request_animation_frame();
}

fn finish_drag(st: State&, touch: bool, cancel: bool, rm: bool, ui: kui_ui::Ui&) {
    if !st.drag.active || st.drag.touch != touch { return; }
    let d = st.drag;
    st.drag.active = false;
    st.drag.axis = DragAxis.Pending;
    if d.axis == DragAxis.Vertical {
        let now_age = max(0.0, (kui_ui::now_secs() - d.start_secs) as f32);
        let vel: f32 = if cancel || (now_age - d.last_time) > 0.10 {
            0.0
        } else {
            d.speed / max(1.0, d.step)
        };
        if d.open {
            st.open_slide.reset(d.value);
            let next_open = cancel || (d.value - vel * 0.16 > 0.55);
            select_card(st, d.front, next_open, true, rm, ui);
            st.open_slide.release(if next_open { 1.0 } else { 0.0 }, -vel, 0.40, rm);
        } else {
            let last = max(0, st.card_count - 1);
            let min_t = max(0, d.front - 1);
            let max_t = min(last, d.front + 1);
            var target: i64 = d.front;
            if !cancel {
                let proj = max(0.0, d.value + vel * 0.16);
                target = round(proj) as i64;
                if target < min_t { target = min_t; }
                if target > max_t { target = max_t; }
            }
            st.position.reset(d.value);
            select_card(st, target, false, true, rm, ui);
            st.position.release(target, vel, 0.40, rm);
        }
        st.suppress_click = true;
    } else if !cancel && d.axis == DragAxis.Pending && d.has_tap {
        st.suppress_click = true;
        toggle_card(st, d.tap, rm, ui);
    }
    ui.request_animation_frame();
}

// Public direct-touch helpers mirroring Rust TouchDragEvent phases
fn begin_touch(st: State&, px: f32, py: f32, ui: kui_ui::Ui&) {
    begin_drag(st, px, py, true, is_reduced(ui), ui);
}

fn move_touch(st: State&, px: f32, py: f32, ui: kui_ui::Ui&) {
    move_drag(st, px, py, true, ui);
}

fn end_touch(st: State&, px: f32, py: f32, cancel: bool, ui: kui_ui::Ui&) {
    if !cancel {
        move_drag(st, px, py, true, ui);
    }
    finish_drag(st, true, cancel, is_reduced(ui), ui);
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = is_reduced(ui);
    let zh = is_chinese(ui);
    let radius = kui::surface_radius();
    let r_eid = root_eid(st);
    let s_eid = stage_eid(st);
    let b_eid = back_eid(st);
    let n_cards = st.card_count;

    // Determine whether focus is inside this wallet
    var focused_card: i64 = -1;
    var fi: i64 = 0;
    while fi < n_cards {
        if ui.is_focused(card_eid(st, fi)) {
            focused_card = fi;
        }
        fi += 1;
    }
    let back_focused = ui.is_focused(b_eid);
    let wallet_focused = focused_card >= 0 || back_focused || ui.is_focused(r_eid);

    // Process pointer events for mouse drag, stage hover, and pointer light
    let sb = ui.bounds_of(s_eid);
    let has_sb = sb.size.width > 1.0 && sb.size.height > 1.0;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
            let hit = hit_test_card(st, ui, ev.x, ev.y);
            if hit >= 0 {
                begin_drag(st, ev.x, ev.y, false, rm, ui);
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseMove {
            if has_sb {
                let inside = sb.contains(kui_ui::point(ev.x, ev.y));
                if inside != st.mouse_inside {
                    st.mouse_inside = inside;
                    st.fan.duration(if inside && !st.opened && !st.touch_mode { 1.0 } else { 0.0 }, 0.32, rm);
                    if !inside {
                        st.hover.set(0.0, rm);
                        if !st.device_light {
                            st.light_x.set(0.0, rm);
                            st.light_y.set(0.0, rm);
                        }
                    }
                }
            }
            if st.drag.active && !st.drag.touch {
                move_drag(st, ev.x, ev.y, false, ui);
            } else if !st.drag.active {
                let hit = hit_test_card(st, ui, ev.x, ev.y);
                if hit >= 0 {
                    if st.touch_mode || !st.mouse_inside {
                        st.touch_mode = false;
                        st.mouse_inside = true;
                        st.fan.duration(if !st.opened { 1.0 } else { 0.0 }, 0.32, rm);
                    }
                    st.highlight = hit;
                    st.hover.set(1.0, rm);
                    if !st.device_light && !rm {
                        let cb = ui.bounds_of(card_eid(st, hit));
                        if cb.size.width > 0.0 && cb.size.height > 0.0 {
                            let cx = cb.origin.x + cb.size.width * 0.5;
                            let cy = cb.origin.y + cb.size.height * 0.5;
                            let lx = kui_ui::clampf((ev.x - cx) / (cb.size.width * 0.5), -1.0, 1.0);
                            let ly = kui_ui::clampf((ev.y - cy) / (cb.size.height * 0.5), -1.0, 1.0);
                            st.light_x.set(lx, rm);
                            st.light_y.set(ly, rm);
                        }
                    }
                } else if st.highlight >= 0 {
                    st.hover.set(0.0, rm);
                }
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
            if st.drag.active && !st.drag.touch {
                if !ev.cancelled {
                    move_drag(st, ev.x, ev.y, false, ui);
                }
                finish_drag(st, false, ev.cancelled, rm, ui);
            }
        }
        ev_i += 1;
    }

    // Also sync mouse_inside with current ui.mouse_pos for hover frames without events
    if has_sb && !st.touch_mode {
        let over_now = sb.contains(ui.mouse_pos);
        if over_now != st.mouse_inside {
            st.mouse_inside = over_now;
            st.fan.duration(if over_now && !st.opened { 1.0 } else { 0.0 }, 0.32, rm);
            if !over_now {
                st.hover.set(0.0, rm);
                if !st.device_light {
                    st.light_x.set(0.0, rm);
                    st.light_y.set(0.0, rm);
                }
            }
        }
    }

    // Back ("All cards") click or keyboard activation
    if st.opened && (ui.was_clicked(b_eid) || (back_focused && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")))) {
        select_card(st, st.front, false, true, rm, ui);
        st.suppress_click = true;
    }

    // Native K keyboard navigation when focused in wallet (or when Back is focused)
    if n_cards > 0 && wallet_focused {
        let last = n_cards - 1;
        if ui.key_pressed_named("Escape") && st.opened {
            select_card(st, st.front, false, true, rm, ui);
            st.suppress_click = true;
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
            select_card(st, min(last, st.front + 1), st.opened, true, rm, ui);
            st.suppress_click = true;
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
            select_card(st, max(0, st.front - 1), st.opened, true, rm, ui);
            st.suppress_click = true;
        } else if ui.key_pressed_named("Home") {
            select_card(st, 0, st.opened, true, rm, ui);
            st.suppress_click = true;
        } else if ui.key_pressed_named("End") {
            select_card(st, last, st.opened, true, rm, ui);
            st.suppress_click = true;
        } else if focused_card >= 0 && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")) {
            toggle_card(st, focused_card, rm, ui);
            st.suppress_click = true;
        }
    }

    // Card clicks (respect suppress_click from drag or direct touch)
    var ci: i64 = 0;
    while ci < n_cards {
        let ceid = card_eid(st, ci);
        if ui.was_clicked(ceid) && !st.suppress_click {
            toggle_card(st, ci, rm, ui);
        }
        ci += 1;
    }
    st.suppress_click = false;

    // Sample springs and phase clocks
    let pos_slide_v, pos_act = st.position.value(rm);
    let open_slide_v, open_act = st.open_slide.value(rm);
    let fan_raw, fan_act = st.fan.value(rm);
    let hover_raw, hover_act = st.hover.value(rm);
    let lx_raw, lx_act = st.light_x.value(rm);
    let ly_raw, ly_act = st.light_y.value(rm);
    let amt_age, amt_act = st.amount_clock.time(0.53, rm);
    let det_age, det_act = st.detail_clock.time(0.52, rm);
    if pos_act || open_act || fan_act || hover_act || lx_act || ly_act || amt_act || det_act {
        ui.request_animation_frame();
    }

    let vert_drag = st.drag.active && st.drag.axis == DragAxis.Vertical;
    let pos_val = if vert_drag && !st.drag.open { st.drag.value } else { pos_slide_v };
    let open_t = kui_ui::clamp01(if vert_drag && st.drag.open { st.drag.value } else { open_slide_v });
    let fan_t = kui_ui::clamp01(fan_raw);
    let hover_t = kui_ui::clamp01(hover_raw);
    let light_x = kui_ui::clampf(lx_raw, -1.0, 1.0);
    let light_y = kui_ui::clampf(ly_raw, -1.0, 1.0);

    // Responsive width respecting configured st.max_width (e.g. 256px) and viewport without overflow
    let avail_vp = max(120.0, ui.viewport_w - 24.0);
    let width = if st.max_width <= avail_vp { st.max_width } else { avail_vp };
    let card_h = width * CARD_ASPECT;
    let stage_h = card_h + 220.0;
    let gutter = min(SHADOW_GUTTER, max(0.0, (ui.viewport_w - width) * 0.5));

    // Header row: regular 15px title + counter or borderless Back pill
    let title_str = if st.label.len > 0 { st.label } else { t_loc(ui, "Wallet", "钱包") };
    var header = kui_ui::div(ui)
        .w(width)
        .h(32.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, title_str)
                .text_size(15.0)
                .text_color(p.ink)
                .flex_1()
                .min_w_0()
                .truncate(),
        );

    if st.opened {
        let all_lbl = t_loc(ui, "All cards", "所有卡片");
        let back_hov = ui.is_hovered(b_eid);
        let back_txt_col = if back_hov { p.ink } else { p.secondary };
        header = header.child(
            kui_ui::div(ui)
                .id_u64(b_eid)
                .role(kgpui::Role.Button)
                .aria_label(all_lbl)
                .tab_index(0)
                .focus_ring(p.focus)
                .flex_none()
                .h(28.0)
                .px_pad(8.0)
                .gap(4.0)
                .rounded_full()
                .bg(p.panel)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .child(render_back_arrow(ui, 13.0, p.secondary))
                .child(
                    kui_ui::text_el(ui, all_lbl)
                        .text_size(12.0)
                        .whitespace_nowrap()
                        .text_color(back_txt_col),
                ),
        );
    } else {
        let idx_disp = if n_cards == 0 { 0 } else { st.front + 1 };
        var ctr: u8[>..] = [];
        format(ctr, idx_disp);
        if zh {
            ctr.append(" / ");
        } else {
            ctr.append(" of ");
        }
        format(ctr, n_cards);
        header = header.child(
            kui_ui::text_el(ui, ctr)
                .flex_none()
                .text_size(12.0)
                .whitespace_nowrap()
                .text_color(p.faint),
        );
    }

    // Stage with shadow gutter so card shadows aren't clipped horizontally
    var stage = kui_ui::div(ui)
        .id_u64(s_eid)
        .relative()
        .mt(-2.0)
        .w(width)
        .h(stage_h);

    var stack = kui_ui::div(ui)
        .absolute()
        .top(0.0)
        .bottom(0.0)
        .left(-gutter)
        .right(-gutter)
        .overflow_hidden();

    let approach = abs(st.front - pos_val);
    let reveal = kui_ui::ease(kui_ui::clamp01((open_t - 0.72) / 0.28))
        * (1.0 - kui_ui::ease(kui_ui::clamp01((approach - 0.04) / 0.40)));

    if n_cards > 0 && (st.opened || reveal > 0.01) {
        let active_card = st.cards[st.front];
        let bal_frac = kui_ui::ease(kui_ui::clamp01((amt_age - 0.16) / 0.37));
        let shown_bal = format_amount(active_card.balance * bal_frac, st.currency, st.locale);

        var act_aria: u8[>..] = [];
        act_aria.append(active_card.issuer);
        act_aria.append(" · ");
        act_aria.append(t_loc(ui, "Recent activity", "近期交易"));

        var act_col = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(r_eid, "wallet-activity"))
            .absolute()
            .top(26.0 + card_h * OPEN_SCALE + (1.0 - reveal) * 9.0)
            .left(gutter)
            .right(gutter)
            .opacity(reveal)
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .h(26.0)
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap(8.0)
                    .child(
                        kui_ui::text_el(ui, active_card.balance_label)
                            .text_size(13.0)
                            .line_height(18.0)
                            .text_color(p.secondary)
                            .flex_1()
                            .min_w_0()
                            .truncate(),
                    )
                    .child(
                        kui_ui::text_el(ui, shown_bal)
                            .flex_none()
                            .text_size(20.0)
                            .line_height(26.0)
                            .whitespace_nowrap()
                            .text_color(p.ink),
                    ),
            );
        if st.opened {
            act_col = act_col.role(kgpui::Role.Region).aria_label(act_aria);
        }

        if active_card.tx_count > 0 {
            var tx_list = kui_ui::div(ui)
                .mt(4.0)
                .pt(8.0)
                .border_t_1()
                .border_color(p.line)
                .flex_col();

            let tx_limit = min(3, active_card.tx_count);
            var ti: i64 = 0;
            while ti < tx_limit {
                let tx = active_card.transactions[ti];
                let tp = kui_ui::ease(kui_ui::clamp01((det_age - 0.16 - ti * 0.055) / 0.21));
                var av_el = kui_ui::div(ui)
                    .size(32.0)
                    .flex_none()
                    .rounded_full()
                    .overflow_hidden()
                    .relative()
                    .bg(p.tray)
                    .flex_row()
                    .items_center()
                    .justify_center();
                if tx.has_avatar {
                    av_el = av_el
                        .bg_gradient(kui_ui::rgb(tx.av_c0), kui_ui::rgb(tx.av_c1), 0.78, true);
                    if tx.av_c2 != 0 {
                        av_el = av_el.child(
                            kui_ui::div(ui)
                                .absolute()
                                .left(4.0)
                                .top(4.0)
                                .child(kui_ui::radial_glow_el(ui, 24.0, 24.0, kui_ui::rgb(tx.av_c2).opacity(0.65), true)),
                        );
                    }
                } else {
                    av_el = av_el.child(kui::glyph_icon(ui, tx.glyph, 15.0, p.secondary));
                }

                let amt_str = format_txn_amount(tx.amount, st.currency, st.locale);
                tx_list = tx_list.child(
                    kui_ui::div(ui)
                        .relative()
                        .top((1.0 - tp) * 7.0)
                        .opacity(tp)
                        .h(42.0)
                        .flex_row()
                        .items_center()
                        .gap(9.0)
                        .child(av_el)
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .flex_col()
                                .gap(1.0)
                                .child(
                                    kui_ui::text_el(ui, tx.merchant)
                                        .text_size(13.0)
                                        .line_height(16.0)
                                        .text_color(p.ink)
                                        .truncate(),
                                )
                                .child(
                                    kui_ui::text_el(ui, tx.detail)
                                        .text_size(11.0)
                                        .line_height(14.0)
                                        .text_color(p.faint)
                                        .truncate(),
                                ),
                        )
                        .child(
                            kui_ui::text_el(ui, amt_str)
                                .flex_none()
                                .text_size(13.0)
                                .line_height(16.0)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(if tx.amount > 0.0 { p.success } else { p.ink }),
                        ),
                );
                ti += 1;
            }
            act_col = act_col.child(tx_list);
        }
        stack = stack.child(act_col);
    }

    // Draw cards back-to-front (len-1 down to 0)
    let expiry_lbl = t_loc(ui, "Valid thru", "有效期");
    let ending_lbl = t_loc(ui, "ending in", "尾号");
    let motion = !rm;
    let show_shine = motion && (st.device_light || hover_t > 0.001);

    var rev: i64 = 0;
    while rev < n_cards {
        let i = n_cards - 1 - rev;
        let card = st.cards[i];
        let ceid = card_eid(st, i);
        let is_front = st.front == i;
        let lift: f32 = if motion && st.highlight == i && !vert_drag { hover_t } else { 0.0 };

        var pose = card_pose(i, pos_val, open_t, fan_t, card_h, stage_h, n_cards);
        pose.top -= 8.0 * lift * (1.0 - open_t);
        let cw = width * pose.scale;
        let ch = card_h * pose.scale;

        var tilt_x: f32 = 0.0;
        var tilt_y: f32 = 0.0;
        if is_front && motion && !vert_drag {
            let strength = if st.device_light { 1.0 } else { hover_t };
            tilt_x = light_x * strength;
            tilt_y = light_y * strength;
        }
        let rad_5: f32 = 5.0 * 3.14159265 / 180.0;
        let proj_w = cw * cos(tilt_x * rad_5);
        let proj_h = ch * cos(tilt_y * rad_5);

        let s = proj_w / CARD_BASE_W;
        let gold = card.variant == WalletVariant.Metal;
        let ink = kui_ui::rgb(if gold { 0x202224 } else { 0xe9f3f3 });
        let r_card = radius * min(1.0, s * 1.06);

        let base_col = match card.variant {
            Metal => kui_ui::rgb(0xd9dbdd),
            Black => kui_ui::rgb(0x141a20),
            Glass => kui_ui::rgb(0x254e45).opacity(0.44),
            Color => kui_ui::rgb(if card.has_tint { card.tint_hex } else { 0x03513a }),
        };

        let lf_str = card_last_four_str(card);
        let card_bal = format_amount(card.balance, st.currency, st.locale);
        var accessible: u8[>..] = [];
        accessible.append(card.issuer);
        accessible.append(" · ");
        accessible.append(card.product);
        accessible.append(" · ");
        accessible.append(ending_lbl);
        accessible.push(' ');
        accessible.append(lf_str);
        accessible.append(" · ");
        format(accessible, i + 1);
        accessible.append(" / ");
        format(accessible, n_cards);
        accessible.append(" · ");
        accessible.append(card.balance_label);
        accessible.push(' ');
        accessible.append(card_bal);

        // Dynamic card drop shadow matching Rust `(0, 9*s, black(0.14 + lift*0.10), blur (20+lift*8)*s, spread -4*s)`
        let sh = kui_ui::box_shadow(
            kgpui::black().opacity(0.14 + lift * 0.10),
            kui_ui::point(0.0, 9.0 * s),
            (20.0 + lift * 8.0) * s,
            -4.0 * s,
        );

        // Card interior clip wrapper (clipped to rounded rect while outer card holds drop shadow + focus ring)
        var inner = kui_ui::div(ui)
            .size_full()
            .rounded(r_card)
            .bg(base_col)
            .overflow_hidden()
            .relative();

        // Custom cover image + glaze
        if card.has_image {
            inner = inner
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .inset_0()
                        .bg_gradient(kui_ui::rgb(card.image_c0), kui_ui::rgb(card.image_c1), 0.72, true),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .inset_0()
                        .bg(if gold { kgpui::white().opacity(0.35) } else { kgpui::black().opacity(0.30) }),
                );
        }

        // Procedural surface texture
        if !card.has_image || (card.variant != WalletVariant.Metal && card.variant != WalletVariant.Black) {
            inner = inner.child(
                kui_ui::div(ui)
                    .absolute()
                    .inset_0()
                    .child(render_texture_el(ui, variant_texture(card.variant), proj_w, proj_h)),
            );
        }

        // EMV chip gradient pads (135° outer + 125° inner plate)
        let chip_s = kui_ui::rgb(if gold { 0xf8eac3 } else { 0xf4f6f9 });
        let chip_e = kui_ui::rgb(if gold { 0xab7940 } else { 0x8c949b });
        inner = inner
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(25.2 * s)
                    .top(63.6 * s)
                    .w(40.2 * s)
                    .h(30.6 * s)
                    .rounded(5.0 * s)
                    .bg_gradient(chip_s, chip_e, 2.35619, true),
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(38.0 * s)
                    .top(69.0 * s)
                    .w(13.6 * s)
                    .h(19.8 * s)
                    .rounded(2.5 * s)
                    .bg_gradient(chip_e, chip_s, 2.18166, true),
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .inset_0()
                    .child(render_card_chrome(ui, card, proj_w, proj_h, r_card)),
            );

        // Card text rendered on ALL cards (natural z-order clipping prevents blank transition frames)
        inner = inner
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(20.7 * s)
                    .top(17.8 * s)
                    .w(158.0 * s)
                    .h(25.0 * s)
                    .overflow_hidden()
                    .child(
                        kui_ui::text_el(ui, card.issuer)
                            .text_size(16.0 * s)
                            .line_height(19.5 * s)
                            .font_medium()
                            .whitespace_nowrap()
                            .text_color(ink),
                    ),
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(180.0 * s)
                    .top(21.7 * s)
                    .w(95.3 * s)
                    .h(15.0 * s)
                    .overflow_hidden()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, card.product)
                            .text_size(9.8 * s)
                            .line_height(12.0 * s)
                            .whitespace_nowrap()
                            .text_color(ink.opacity(0.72)),
                    ),
            );

        // Per-digit last-four at `93 + 11.1 * d`
        var di: i64 = 0;
        while di < card.last_four_len && di < 4 {
            var dbuf: u8[1] = [card.last_four_bytes[di]];
            inner = inner.child(
                kui_ui::div(ui)
                    .absolute()
                    .left((93.0 + 11.1 * di) * s)
                    .top(108.4 * s)
                    .w(11.1 * s)
                    .h(27.0 * s)
                    .child(
                        kui_ui::text_el(ui, dbuf)
                            .text_size(16.6 * s)
                            .line_height(20.2 * s)
                            .font_medium()
                            .whitespace_nowrap()
                            .text_color(ink),
                    ),
            );
            di += 1;
        }

        // Holder name
        inner = inner.child(
            kui_ui::div(ui)
                .absolute()
                .left(20.7 * s)
                .top(154.1 * s)
                .w(127.0 * s)
                .h(19.0 * s)
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, card.holder)
                        .text_size(10.4 * s)
                        .line_height(13.0 * s)
                        .whitespace_nowrap()
                        .text_color(ink),
                ),
        );

        // Optional expiry
        if card.expires.len > 0 {
            inner = inner
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(153.9 * s)
                        .top(147.0 * s)
                        .w(65.0 * s)
                        .h(11.0 * s)
                        .child(
                            kui_ui::text_el(ui, expiry_lbl)
                                .text_size(6.6 * s)
                                .line_height(8.2 * s)
                                .whitespace_nowrap()
                                .text_color(ink.opacity(0.66)),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(153.9 * s)
                        .top(154.3 * s)
                        .w(65.0 * s)
                        .h(19.0 * s)
                        .child(
                            kui_ui::text_el(ui, card.expires)
                                .text_size(10.4 * s)
                                .line_height(13.0 * s)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(ink),
                        ),
                );
        }

        // Network mark text / label / svg
        match card.network {
            Fictional => {
                inner = inner.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(251.0 * s)
                        .top(151.5 * s)
                        .w(30.0 * s)
                        .h(18.0 * s)
                        .child(
                            kui_ui::text_el(ui, "orbit")
                                .text_size(12.2 * s)
                                .line_height(15.0 * s)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(ink),
                        ),
                );
            },
            Label => {
                inner = inner.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(216.0 * s)
                        .top(151.8 * s)
                        .w(62.0 * s)
                        .h(19.0 * s)
                        .flex_row()
                        .justify_end()
                        .child(
                            kui_ui::text_el(ui, card.network_label)
                                .text_size(12.4 * s)
                                .line_height(15.0 * s)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(ink),
                        ),
                );
            },
            Svg => {
                if card.network_svg.len > 0 {
                    inner = inner.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(233.0 * s)
                            .top(149.0 * s)
                            .w(43.0 * s)
                            .h(22.0 * s)
                            .flex_row()
                            .items_center()
                            .justify_end()
                            .child(kui_ui::svg_el(ui, card.network_svg, 20.0 * s, 24.0, ink)),
                    );
                }
            },
            Hidden => {},
        }

        // Pointer / device specular shine layer on front card (uses dedicated Light texture)
        if is_front && show_shine {
            let shine_w = proj_w * 2.0;
            let shine_h = proj_h * 2.0;
            let shine_left = proj_w * 0.5 + proj_w * (tilt_x * 0.42) - shine_w * 0.5;
            let shine_top = proj_h * 0.5 + proj_h * (tilt_y * 0.42) - shine_h * 0.5;
            let shine_op = if st.device_light { 1.0 } else { hover_t };
            inner = inner.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(shine_left)
                    .top(shine_top)
                    .w(shine_w)
                    .h(shine_h)
                    .opacity(shine_op)
                    .child(render_texture_el(ui, CardTexture.Light, shine_w, shine_h)),
            );
        }

        let card_el = kui_ui::div(ui)
            .id_u64(ceid)
            .role(kgpui::Role.Button)
            .aria_label(accessible)
            .expanded(st.opened && is_front)
            .tab_index(if is_front { 0 } else { -1 })
            .focus_ring(p.focus)
            .absolute()
            .left(gutter + (width - proj_w) * 0.5 + tilt_x * 2.0)
            .top(pose.top + tilt_y * 2.0)
            .w(proj_w)
            .h(proj_h)
            .rounded(r_card)
            .shadow(sh)
            .cursor_pointer()
            .child(inner);

        stack = stack.child(card_el);
        rev += 1;
    }

    stage = stage.child(stack);

    // Visually-hidden live status region for card selection announcements
    let status_el = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(r_eid, "wallet-announcement"))
        .role(kgpui::Role.Status)
        .aria_label(st.announcement)
        .absolute()
        .w(1.0)
        .h(1.0)
        .overflow_hidden()
        .opacity(0.0);

    kui_ui::div(ui)
        .id_u64(r_eid)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .aria_description(t_loc(ui, "Use arrow keys to browse cards.", "使用方向键浏览卡片。"))
        .relative()
        .w(width)
        .flex_col()
        .items_center()
        .child(header)
        .child(stage)
        .child(status_el)
}

// --- Story Demo Data & Multi-Slot State ---

fn build_demo_cards(ui: const kui_ui::Ui&) -> WalletStackCard[>..] {
    var list: WalletStackCard[>..] = [];
    list.resize(4, WalletStackCard {});

    var c0 = make_card("debit", "Fieldnote", t_loc(ui, "Everyday debit", "日常借记卡"), "4821", "Jordan Hayes", 3248.60, t_loc(ui, "Available", "可用余额"));
    c0 = card_with_variant(c0, WalletVariant.Metal);
    c0 = card_with_expiration(c0, "09/29");
    card_push_txn(c0, make_avatar_transaction(
        "split", "Ryan Mitchell", t_loc(ui, "Dinner split · Today", "餐费分摊 · 今天"),
        36.50, 0xecee9a, 0x309ba5, 0xf7faec,
    ));
    card_push_txn(c0, make_transaction("groceries", "Greenleaf Market", t_loc(ui, "Groceries · Yesterday", "杂货 · 昨天"), -84.12, kui::Glyph.Bag));
    card_push_txn(c0, make_transaction("payroll", "Brightline Studio", t_loc(ui, "Payroll · Sep 18", "工资 · 9月18日"), 2860.00, kui::Glyph.Download));
    list[0] = c0;

    var c1 = make_card("credit", "Meridian", t_loc(ui, "Reserve credit", "储备信用卡"), "0917", "Jordan Hayes", 1286.44, t_loc(ui, "Spent in September", "9月消费"));
    c1 = card_with_variant(c1, WalletVariant.Black);
    c1 = card_with_expiration(c1, "03/28");
    card_push_txn(c1, make_transaction("dining", "Alder & Pine", t_loc(ui, "Dining · Sep 20", "餐饮 · 9月20日"), -142.80, kui::Glyph.Bag));
    card_push_txn(c1, make_transaction("travel", "Cascade Air", t_loc(ui, "Travel · Sep 17", "旅行 · 9月17日"), -389.00, kui::Glyph.Plane));
    card_push_txn(c1, make_avatar_transaction(
        "tickets", "Emily Parker", t_loc(ui, "Concert tickets · Sep 16", "演出门票 · 9月16日"),
        64.00, 0xb4e672, 0xd13091, 0xffd4eb,
    ));
    list[1] = c1;

    var c2 = make_card("travel", "Tidewater", t_loc(ui, "Transit pass", "交通卡"), "3306", "Jordan Hayes", 42.25, t_loc(ui, "Pass balance", "交通卡余额"));
    c2 = card_with_variant(c2, WalletVariant.Glass);
    c2 = card_with_expiration(c2, "11/27");
    card_push_txn(c2, make_transaction("ferry", "Harbor line", t_loc(ui, "Ferry · Today, 7:52 AM", "渡轮 · 今天 07:52"), -3.25, kui::Glyph.Globe));
    card_push_txn(c2, make_transaction("bike", "Bike share", t_loc(ui, "22 min ride · Yesterday", "骑行 22 分钟 · 昨天"), -2.50, kui::Glyph.Clock));
    card_push_txn(c2, make_transaction("topup", "Auto top up", t_loc(ui, "From Fieldnote · Sep 15", "来自 Fieldnote · 9月15日"), 40.00, kui::Glyph.Plus));
    list[2] = c2;

    var c3 = make_card("coffee", "Common Ground", t_loc(ui, "Coffee club", "咖啡会员卡"), "7730", "Jordan Hayes", 18.40, t_loc(ui, "Prepaid", "预付余额"));
    c3 = card_with_variant(c3, WalletVariant.Color);
    c3 = card_with_tint(c3, 0x00503b);
    c3 = card_with_expiration(c3, "06/28");
    card_push_txn(c3, make_transaction("cortado", "Oat cortado", t_loc(ui, "Pearl Street · Today, 8:10 AM", "珍珠街 · 今天 08:10"), -4.60, kui::Glyph.Bag));
    card_push_txn(c3, make_transaction("bun", "Morning bun", t_loc(ui, "Pearl Street · Yesterday", "珍珠街 · 昨天"), -3.90, kui::Glyph.Bag));
    card_push_txn(c3, make_transaction("reload", "Reload", t_loc(ui, "From Fieldnote · Sep 14", "来自 Fieldnote · 9月14日"), 25.00, kui::Glyph.Plus));
    list[3] = c3;

    list
}

var preview_states: State[8] = [
    State {}, State {}, State {}, State {},
    State {}, State {}, State {}, State {},
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = ui.preview_slot & 7;
    let st .= preview_states[slot];
    if !st.initialized {
        st = new("wallet-demo");
        st.initialized = true;
    }
    st.label = t_loc(ui, "Jordan’s cards", "乔丹的钱包");
    let demo_cards = build_demo_cards(ui);
    st.set_cards(demo_cards);

    kui_ui::div(ui)
        .w_full()
        .h_full()
        .min_h(456.0)
        .px_pad(12.0)
        .flex_col()
        .items_center()
        .justify_center()
        .child(st.render(ui))
}
