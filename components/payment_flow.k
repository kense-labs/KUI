// PaymentFlow — Animated illustration of card authorization, network routing, settlement & merchant payout.
// Direct pure-K port of upstream KUI `registry/src/components/payment_flow.rs`
// and `apps/story/src/extra_story/payment_flow.rs`.

namespace kui_payment_flow;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.path;
import engine.draw;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.currency;
import primitives.family;
import primitives.glyph;

// Upstream timing constants (seconds in a 15.3s cycle).
const CYCLE_SECS: f64 = 15.3;
const AUTH_START: f32 = 1.56;
const AUTH_END: f32 = 7.86;
const SETTLEMENT_T: f32 = 9.36;
const FEE_T: f32 = 11.71;
const PAYOUT_T: f32 = 13.4;

enum PaymentFlowStop {
    Terminal,
    Processor,
    Network,
    Issuer,
    Merchant,
}

fn stop_index(s: PaymentFlowStop) -> i64 {
    match s {
        Terminal => 0,
        Processor => 1,
        Network => 2,
        Issuer => 3,
        Merchant => 4,
    }
}

enum Chip {
    None,
    Amount,
    Approval,
    Settlement,
}

struct PaymentFlowNode {
    label: const u8[:] = "",
    meta: const u8[:] = "",
    detail: const u8[:] = "",
    has_icon: bool = false,
    icon: kui::Glyph = kui::Glyph.Check,
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

struct PaymentFlowLabels {
    authorization: const u8[:] = "",
    settlement: const u8[:] = "",
    settlement_time: const u8[:] = "",
    approved: const u8[:] = "",
}

struct PaymentFlowOptions {
    nodes: PaymentFlowNode[5] = [
        PaymentFlowNode {},
        PaymentFlowNode {},
        PaymentFlowNode {},
        PaymentFlowNode {},
        PaymentFlowNode {},
    ],
    amount: f64 = 42.5,
    fee: f64 = 1.53,
    balance: f64 = 1284.1,
    currency: const u8[:] = "USD",
    locale: const u8[:] = "en-US",
    authorization_ms: i64 = 1340,
    hide_steps: bool = false,
    speed: f32 = 1.0,
    paused: bool = false,
    has_accent: bool = false,
    accent: kgpui::Hsla = kgpui::Hsla { .. },
    label: const u8[:] = "",
    labels: PaymentFlowLabels = PaymentFlowLabels {},
}

fn with_node(opts: PaymentFlowOptions, stop: PaymentFlowStop, node: PaymentFlowNode) -> PaymentFlowOptions {
    var out = opts;
    out.nodes[stop_index(stop)] = node;
    out
}

struct Frame {
    cycle: f64,
    time: f32,
}

struct Coordinate {
    x: f32 = 0.0,
    y: f32 = 0.0,
}

struct Card {
    x: f32 = 0.0,
    y: f32 = 0.0,
    width: f32 = 0.0,
    height: f32 = 0.0,
}

struct Route {
    xs: f32[..24] = [],
    ys: f32[..24] = [],
    ds: f32[..24] = [],
    length: f32 = 0.0,
}

struct Layout {
    width: f32 = 761.0,
    height: f32 = 187.0,
    vertical: bool = false,
    cards: Card[5] = [Card {}, Card {}, Card {}, Card {}, Card {}],
    auth: Route = Route {},
    settle: Route = Route {},
    network_d: f32 = 0.0,
    processor_d: f32 = 0.0,
    stub0: Route = Route {},
    stub1: Route = Route {},
}

struct PaymentFlow {
    id_str: const u8[:],
    options: PaymentFlowOptions,
    visible: bool = true,
    elapsed: f64 = 0.0,
    hovered: i64 = -1,
    pace: kui_ui::Slide = kui_ui::Slide {},
    has_last: bool = false,
    last_secs: f64 = 0.0,
    last_rate: f32 = 1.0,
    caption: const u8[:] = "",
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn playback_speed(v: f32) -> f32 {
    if is_finite(v) && v >= 0.0 { return v; }
    if is_finite(v) { return 0.0; }
    1.0
}

fn new_with_options(id: const u8[:], opts: PaymentFlowOptions) -> PaymentFlow {
    let init_pace: f32 = if opts.paused { 0.0 } else { playback_speed(opts.speed) };
    PaymentFlow {
        id_str: id,
        options: opts,
        visible: true,
        elapsed: 0.0,
        hovered: -1,
        pace: kui_ui::slide_new(init_pace),
        has_last: false,
        last_secs: 0.0,
        last_rate: init_pace,
        caption: "",
    }
}

fn new(id: const u8[:]) -> PaymentFlow {
    new_with_options(id, PaymentFlowOptions {})
}

fn with_options(id: const u8[:], opts: PaymentFlowOptions) -> PaymentFlow {
    new_with_options(id, opts)
}

fn with_id(pf: PaymentFlow, id: const u8[:]) -> PaymentFlow {
    PaymentFlow { id_str: id, ..pf }
}

fn with_caption(pf: PaymentFlow, caption: const u8[:]) -> PaymentFlow {
    PaymentFlow { caption: caption, ..pf }
}

fn set_visible(pf: PaymentFlow&, visible: bool) {
    if pf.visible != visible {
        pf.visible = visible;
        pf.has_last = false;
    }
}

fn retarget_pace(pf: PaymentFlow&, reduced: bool) {
    let sp = playback_speed(pf.options.speed);
    let tgt: f32 = if pf.options.paused {
        0.0
    } else if pf.hovered >= 0 {
        sp * 0.65
    } else {
        sp
    };
    pf.pace.set(tgt, reduced);
}

fn set_speed(pf: PaymentFlow&, speed: f32, reduced: bool = false) {
    pf.options.speed = playback_speed(speed);
    retarget_pace(pf, reduced);
}

fn set_paused(pf: PaymentFlow&, paused: bool, reduced: bool = false) {
    pf.options.paused = paused;
    retarget_pace(pf, reduced);
}

fn clamp01(v: f32) -> f32 {
    if v < 0.0 { return 0.0; }
    if v > 1.0 { return 1.0; }
    v
}

fn frame_at(elapsed: f64) -> Frame {
    let cyc = floor(elapsed / CYCLE_SECS);
    var rem = elapsed - cyc * CYCLE_SECS;
    if rem < 0.0 { rem += CYCLE_SECS; }
    Frame { cycle: cyc, time: rem as f32 }
}

fn frame_between(fr: Frame, start: f32, end: f32) -> f32 {
    if end <= start { return 0.0; }
    clamp01((fr.time - start) / (end - start))
}

fn frame_motion(fr: Frame, start: f32, end: f32) -> f32 {
    let t = frame_between(fr, start, end);
    t * t * (3.0 - 2.0 * t)
}

fn frame_balance(fr: Frame, initial: f64, net: f64) -> f64 {
    let m: f64 = frame_motion(fr, PAYOUT_T, 14.82);
    initial + (fr.cycle + m) * net
}

fn frame_chip_kind(fr: Frame) -> Chip {
    let t = fr.time;
    if t >= AUTH_START && t < 4.72 { return Chip.Amount; }
    if t >= 5.60 && t < 7.86 { return Chip.Approval; }
    if t >= SETTLEMENT_T && t < PAYOUT_T { return Chip.Settlement; }
    Chip.None
}

fn frame_chip_progress(fr: Frame) -> f32 {
    let t = fr.time;
    if t >= AUTH_START && t < 4.72 {
        return (frame_motion(fr, AUTH_START, 2.60)
            + frame_motion(fr, 2.63, 3.85)
            + frame_motion(fr, 3.86, 4.72)) / 3.0;
    }
    if t >= 5.60 && t < 7.86 {
        return 1.0 - frame_motion(fr, 5.60, 7.86);
    }
    0.0
}

fn coord_lerp(a: Coordinate, b: Coordinate, t: f32) -> Coordinate {
    Coordinate { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t }
}

fn coord_dist(a: Coordinate, b: Coordinate) -> f32 {
    let dx = a.x - b.x;
    let dy = a.y - b.y;
    sqrt(dx * dx + dy * dy)
}

fn card_center(c: Card) -> Coordinate {
    Coordinate { x: c.x + c.width * 0.5, y: c.y + c.height * 0.5 }
}

fn route_push(r: Route&, pt: Coordinate) {
    if r.xs.len >= 24 { return; }
    if r.xs.len > 0 {
        let last = Coordinate { x: r.xs[r.xs.len - 1], y: r.ys[r.ys.len - 1] };
        r.length = r.length + coord_dist(last, pt);
    }
    r.xs.push(pt.x);
    r.ys.push(pt.y);
    r.ds.push(r.length);
}

fn route_at(r: const Route&, dist_in: f32) -> Coordinate {
    if r.xs.len == 0 { return Coordinate {}; }
    let dist = kui_ui::clampf(dist_in, 0.0, r.length);
    var idx: i64 = 1;
    while idx < r.ds.len - 1 && r.ds[idx] < dist {
        idx += 1;
    }
    if idx >= r.ds.len { idx = r.ds.len - 1; }
    if idx <= 0 { return Coordinate { x: r.xs[0], y: r.ys[0] }; }
    let da = r.ds[idx - 1];
    let db = r.ds[idx];
    let a = Coordinate { x: r.xs[idx - 1], y: r.ys[idx - 1] };
    let b = Coordinate { x: r.xs[idx], y: r.ys[idx] };
    let t: f32 = if db > da { (dist - da) / (db - da) } else { 0.0 };
    coord_lerp(a, b, t)
}

fn route_paint(r: const Route&, dl: kui_ui::DrawList&, from_d: f32, to_d: f32, color: kgpui::Hsla) {
    if to_d <= from_d + 0.01 { return; }
    var pb = kui_ui::PathBuilder { .. };
    let p_start = route_at(r, from_d);
    pb.move_to(kgpui::Point { x: p_start.x, y: p_start.y });
    var i: i64 = 0;
    while i < r.ds.len {
        if r.ds[i] > from_d && r.ds[i] < to_d {
            pb.line_to(kgpui::Point { x: r.xs[i], y: r.ys[i] });
        }
        i += 1;
    }
    let p_end = route_at(r, to_d);
    pb.line_to(kgpui::Point { x: p_end.x, y: p_end.y });
    pb.stroke_into(dl, 1.25, color, true);
}

// Exact Rust Layout::new(width) supporting both horizontal (>= 700) and vertical (< 700) layouts
fn layout_new(width: f32) -> Layout {
    let vertical = width < 700.0;
    let height: f32 = if vertical { 391.0 } else { 187.0 };
    var cards: Card[5] = [Card {}, Card {}, Card {}, Card {}, Card {}];
    if vertical {
        let left_w = round(width * 0.46);
        let right_w = round(width * 0.51);
        var i: i64 = 0;
        while i < 4 {
            cards[i] = Card { x: 1.0, y: 10.0 + (i) * 108.0, width: left_w, height: 56.0 };
            i += 1;
        }
        cards[4] = Card { x: width - right_w - 1.0, y: 10.0, width: right_w, height: 56.0 };
    } else {
        let cw = kui_ui::clampf(round(width * 0.194), 138.0, 148.0);
        let stride = (width - cw - 2.0) / 3.0;
        var i: i64 = 0;
        while i < 4 {
            cards[i] = Card { x: 1.0 + (i) * stride, y: 10.0, width: cw, height: 60.0 };
            i += 1;
        }
        cards[4] = Card { x: 1.0, y: 126.0, width: cw, height: 60.0 };
    }

    let terminal = card_center(cards[0]);
    let processor = card_center(cards[1]);
    let network = card_center(cards[2]);
    let issuer = card_center(cards[3]);
    let merchant = card_center(cards[4]);

    var auth = Route {};
    route_push(auth, terminal);
    route_push(auth, processor);
    route_push(auth, network);
    route_push(auth, issuer);

    let entry = if vertical { Coordinate { x: merchant.x - 18.0, y: issuer.y } } else { Coordinate { x: issuer.x, y: merchant.y - 18.0 } };
    let corner = if vertical { Coordinate { x: merchant.x, y: issuer.y } } else { Coordinate { x: issuer.x, y: merchant.y } };
    let exit_p = if vertical { Coordinate { x: merchant.x, y: issuer.y - 18.0 } } else { Coordinate { x: issuer.x - 18.0, y: merchant.y } };
    let net_pt = if vertical { Coordinate { x: merchant.x, y: network.y } } else { Coordinate { x: network.x, y: merchant.y } };
    let fee_pt = if vertical { Coordinate { x: merchant.x, y: processor.y } } else { Coordinate { x: processor.x, y: merchant.y } };

    var settle = Route {};
    route_push(settle, issuer);
    route_push(settle, entry);
    var k: i64 = 1;
    while k <= 12 {
        let t = (k as f32) / 12.0;
        let q1 = coord_lerp(entry, corner, t);
        let q2 = coord_lerp(corner, exit_p, t);
        route_push(settle, coord_lerp(q1, q2, t));
        k += 1;
    }
    route_push(settle, net_pt);
    route_push(settle, fee_pt);
    route_push(settle, merchant);

    let sn = settle.ds.len;
    let net_d = if sn >= 3 { settle.ds[sn - 3] } else { 0.0 };
    let proc_d = if sn >= 2 { settle.ds[sn - 2] } else { 0.0 };

    var stub0 = Route {};
    var stub1 = Route {};
    if vertical {
        route_push(stub0, Coordinate { x: cards[1].x + cards[1].width, y: processor.y });
        route_push(stub0, Coordinate { x: merchant.x - 4.0, y: processor.y });
        route_push(stub1, Coordinate { x: cards[2].x + cards[2].width, y: network.y });
        route_push(stub1, Coordinate { x: merchant.x - 4.0, y: network.y });
    } else {
        route_push(stub0, Coordinate { x: processor.x, y: cards[1].y + cards[1].height });
        route_push(stub0, Coordinate { x: processor.x, y: merchant.y - 4.0 });
        route_push(stub1, Coordinate { x: network.x, y: cards[2].y + cards[2].height });
        route_push(stub1, Coordinate { x: network.x, y: merchant.y - 4.0 });
    }

    Layout {
        width: width,
        height: height,
        vertical: vertical,
        cards: cards,
        auth: auth,
        settle: settle,
        network_d: net_d,
        processor_d: proc_d,
        stub0: stub0,
        stub1: stub1,
    }
}

fn settlement_position(lay: const Layout&, fr: Frame) -> f32 {
    lay.network_d * frame_motion(fr, SETTLEMENT_T, 10.71)
        + (lay.processor_d - lay.network_d) * frame_motion(fr, 10.98, 11.77)
        + (lay.settle.length - lay.processor_d) * frame_motion(fr, 12.16, PAYOUT_T)
}

fn pill_clearance_alpha(center: Coordinate, pill_w: f32, pill_h: f32, cards: const Card[5]) -> f32 {
    let half_w = pill_w * 0.5;
    let half_h = pill_h * 0.5;
    var min_dist: f32 = 1e20;
    var i: i64 = 0;
    while i < 5 {
        let card = cards[i];
        let dx: f32 = if center.x < card.x {
            card.x - (center.x + half_w)
        } else if center.x > card.x + card.width {
            (center.x - half_w) - (card.x + card.width)
        } else {
            -min(half_w, min(center.x - card.x, card.x + card.width - center.x))
        };
        let dy: f32 = if center.y < card.y {
            card.y - (center.y + half_h)
        } else if center.y > card.y + card.height {
            (center.y - half_h) - (card.y + card.height)
        } else {
            -min(half_h, min(center.y - card.y, card.y + card.height - center.y))
        };
        let dist: f32 = if dx > 0.0 && dy > 0.0 {
            sqrt(dx * dx + dy * dy)
        } else {
            max(dx, dy)
        };
        if dist < min_dist { min_dist = dist; }
        i += 1;
    }
    clamp01((min_dist - 4.0) / 10.0)
}

fn amount_gap_placement(fr: Frame, pill_w: f32, lay: const Layout&) -> Coordinate, f32, bool {
    let t = fr.time;
    var hop: i64 = -1;
    var leg_t: f32 = 0.0;
    if t >= AUTH_START && t < 2.60 {
        hop = 0; leg_t = frame_between(fr, AUTH_START, 2.60);
    } else if t >= 2.63 && t < 3.85 {
        hop = 1; leg_t = frame_between(fr, 2.63, 3.85);
    } else if t >= 3.86 && t < 4.72 {
        hop = 2; leg_t = frame_between(fr, 3.86, 4.72);
    } else {
        return Coordinate {}, 0.0, false;
    }
    let a = lay.cards[hop];
    let b = lay.cards[hop + 1];
    let env = clamp01(leg_t * 5.0) * clamp01((1.0 - leg_t) * 5.0);
    if lay.vertical {
        let gap_top = a.y + a.height;
        let gap_bot = b.y;
        let safe_drift = kui_ui::clampf((gap_bot - gap_top - 20.0) * 0.5 - 4.0, 0.0, 5.0);
        let pos = Coordinate {
            x: card_center(a).x,
            y: (gap_top + gap_bot) * 0.5 + (leg_t * 2.0 - 1.0) * safe_drift,
        };
        return pos, env, true;
    }
    let gap_left = a.x + a.width;
    let gap_right = b.x;
    let gap_w = gap_right - gap_left;
    if pill_w + 8.0 <= gap_w {
        let safe_drift = kui_ui::clampf((gap_w - pill_w) * 0.5 - 4.0, 0.0, 5.0);
        let pos = Coordinate {
            x: (gap_left + gap_right) * 0.5 + (leg_t * 2.0 - 1.0) * safe_drift,
            y: card_center(a).y,
        };
        return pos, env, true;
    }
    let pos = Coordinate {
        x: (gap_left + gap_right) * 0.5,
        y: a.y + a.height + 16.0,
    };
    return pos, env, true;
}

fn approval_placement(fr: Frame, progress: f32, pill_w: f32, lay: const Layout&) -> Coordinate, f32 {
    let u = frame_between(fr, 5.60, 7.86);
    let env = clamp01(u * 6.0) * clamp01((1.0 - u) * 6.0);
    if lay.vertical {
        let scaled = kui_ui::clampf(1.0 - u, 0.0, 0.9999) * 3.0;
        let hop = min(2, floor(scaled) as i64);
        let local = 1.0 - (scaled - floor(scaled));
        let hop_env = clamp01(local * 4.5) * clamp01((1.0 - local) * 4.5);
        let a = lay.cards[hop];
        let b = lay.cards[hop + 1];
        let mid_y = (a.y + a.height + b.y) * 0.5;
        return Coordinate { x: card_center(a).x, y: mid_y }, hop_env;
    }
    let raw = route_at(lay.auth, lay.auth.length * progress);
    let lo = pill_w * 0.5 + 2.0;
    let hi = max(lo, lay.width - pill_w * 0.5 - 2.0);
    let x = kui_ui::clampf(raw.x, lo, hi);
    let lane_y = lay.cards[0].y + lay.cards[0].height + 16.0;
    return Coordinate { x: x, y: lane_y }, env;
}

fn chip_width(label: const u8[:], approval: bool) -> f32 {
    kui::label_advance(label, 11.0) + (if approval { 26.0 } else { 12.0 })
}

fn is_active_stage(i: i64, t: f32) -> bool {
    if i == 0 { return (t >= 0.60 && t < 2.11) || (t >= 7.10 && t < 8.35); }
    if i == 1 { return (t >= 2.11 && t < 3.32) || (t >= 11.10 && t < 12.35); }
    if i == 2 { return (t >= 3.32 && t < 4.56) || (t >= 10.20 && t < 11.10); }
    if i == 3 { return (t >= 4.56 && t < 6.48) || (t >= SETTLEMENT_T && t < 10.20); }
    if i == 4 { return t >= 12.35 && t < 14.95; }
    false
}

fn fmt_secs2(secs: f64) -> u8[>..] {
    var buf: u8[>..] = [];
    let h = round(max(0.0, secs) * 100.0) as i64;
    let whole = h / 100;
    let frac = h % 100;
    format(buf, whole, ".", frac / 10, frac % 10, " s");
    buf
}

fn default_stop_label(ui: const kui_ui::Ui&, i: i64) -> const u8[:] {
    if i == 0 { return kui::tr(ui, "Checkout", "结账"); }
    if i == 1 { return "Stripe"; }
    if i == 2 { return "Mastercard"; }
    if i == 3 { return kui::tr(ui, "Bank", "银行"); }
    kui::tr(ui, "Your balance", "你的余额")
}

fn default_stop_meta(ui: const kui_ui::Ui&, i: i64) -> const u8[:] {
    if i == 0 { return kui::tr(ui, "Tap to pay", "感应付款"); }
    if i == 1 { return kui::tr(ui, "Processor", "支付处理商"); }
    if i == 2 { return kui::tr(ui, "Card network", "卡组织"); }
    kui::tr(ui, "Card issuer", "发卡行")
}

fn default_stop_detail(ui: const kui_ui::Ui&, i: i64) -> const u8[:] {
    if i == 0 { return kui::tr(ui, "Customer taps their card", "顾客感应银行卡"); }
    if i == 1 { return kui::tr(ui, "Checks the payment for risk", "检查付款风险"); }
    if i == 2 { return kui::tr(ui, "Routes to the issuing bank", "将请求转发给发卡行"); }
    if i == 3 { return kui::tr(ui, "Approves and settles the payment", "授权并结算付款"); }
    kui::tr(ui, "Receives the net amount", "收到扣费后的金额")
}

fn default_mark_el(ui: kui_ui::Ui&, i: i64, color: kgpui::Hsla, custom_color: bool) -> kui_ui::El {
    if i == 0 {
        var dl = kui_ui::DrawList { .. };
        var p1 = kui_ui::PathBuilder { .. };
        p1.move_to(kgpui::Point { x: 3.0, y: 6.0 });
        p1.line_to(kgpui::Point { x: 3.7, y: 8.0 });
        p1.line_to(kgpui::Point { x: 3.0, y: 10.0 });
        p1.stroke_into(dl, 1.1, color, true);

        var p2 = kui_ui::PathBuilder { .. };
        p2.move_to(kgpui::Point { x: 5.4, y: 4.7 });
        p2.line_to(kgpui::Point { x: 6.6, y: 8.0 });
        p2.line_to(kgpui::Point { x: 5.4, y: 11.3 });
        p2.stroke_into(dl, 1.1, color, true);

        var p3 = kui_ui::PathBuilder { .. };
        p3.move_to(kgpui::Point { x: 7.8, y: 3.4 });
        p3.line_to(kgpui::Point { x: 9.4, y: 8.0 });
        p3.line_to(kgpui::Point { x: 7.8, y: 12.6 });
        p3.stroke_into(dl, 1.1, color, true);

        var p4 = kui_ui::PathBuilder { .. };
        p4.move_to(kgpui::Point { x: 10.2, y: 2.0 });
        p4.line_to(kgpui::Point { x: 12.2, y: 8.0 });
        p4.line_to(kgpui::Point { x: 10.2, y: 14.0 });
        p4.stroke_into(dl, 1.1, color, true);
        return kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices);
    }
    if i == 1 {
        // Stripe "S" 20px Bold (respecting custom_color)
        return kui_ui::div(ui)
            .size(16.0)
            .flex_row().items_center().justify_center()
            .child(
                kui_ui::text_el(ui, "S")
                    .text_size(20.0)
                    .font_bold()
                    .text_color(if custom_color { color } else { kui_ui::rgb(0x7770ff) }),
            );
    }
    if i == 2 {
        var dl = kui_ui::DrawList { .. };
        var c1 = kui_ui::PathBuilder { .. };
        c1.add_circle(5.0, 8.0, 5.0, 20);
        c1.fill_into(dl, if custom_color { color } else { kui_ui::rgb(0xeb001b) });
        var c2 = kui_ui::PathBuilder { .. };
        c2.add_circle(11.0, 8.0, 5.0, 20);
        c2.fill_into(dl, if custom_color { color.opacity(0.72) } else { kui_ui::rgb(0xffa000) });
        return kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices);
    }
    if i == 3 {
        var dl = kui_ui::DrawList { .. };
        var roof = kui_ui::PathBuilder { .. };
        roof.move_to(kgpui::Point { x: 1.7, y: 5.7 });
        roof.line_to(kgpui::Point { x: 8.0, y: 2.4 });
        roof.line_to(kgpui::Point { x: 14.3, y: 5.7 });
        roof.close();
        roof.stroke_into(dl, 1.1, color, true);
        var k: i64 = 0;
        while k < 4 {
            let cx = 3.5 + (k as f32) * 3.0;
            var col = kui_ui::PathBuilder { .. };
            col.move_to(kgpui::Point { x: cx, y: 7.0 });
            col.line_to(kgpui::Point { x: cx, y: 12.0 });
            col.stroke_into(dl, 1.1, color, true);
            k += 1;
        }
        var base = kui_ui::PathBuilder { .. };
        base.move_to(kgpui::Point { x: 1.7, y: 13.5 });
        base.line_to(kgpui::Point { x: 14.3, y: 13.5 });
        base.stroke_into(dl, 1.1, color, true);
        return kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices);
    }
    // Storefront with exact wavy scallop awning matching Rust lines 748-765
    var dl = kui_ui::DrawList { .. };
    var awn = kui_ui::PathBuilder { .. };
    awn.move_to(kgpui::Point { x: 2.0, y: 6.0 });
    awn.line_to(kgpui::Point { x: 4.0, y: 2.5 });
    awn.line_to(kgpui::Point { x: 12.0, y: 2.5 });
    awn.line_to(kgpui::Point { x: 14.0, y: 6.0 });
    awn.line_to(kgpui::Point { x: 13.0, y: 8.0 });
    awn.line_to(kgpui::Point { x: 11.0, y: 8.0 });
    awn.line_to(kgpui::Point { x: 9.5, y: 7.0 });
    awn.line_to(kgpui::Point { x: 8.0, y: 8.0 });
    awn.line_to(kgpui::Point { x: 6.5, y: 7.0 });
    awn.line_to(kgpui::Point { x: 5.0, y: 8.0 });
    awn.line_to(kgpui::Point { x: 3.0, y: 8.0 });
    awn.close();
    awn.stroke_into(dl, 1.1, color, true);

    var wall = kui_ui::PathBuilder { .. };
    wall.move_to(kgpui::Point { x: 3.0, y: 8.0 });
    wall.line_to(kgpui::Point { x: 3.0, y: 13.5 });
    wall.line_to(kgpui::Point { x: 13.0, y: 13.5 });
    wall.line_to(kgpui::Point { x: 13.0, y: 8.0 });
    wall.stroke_into(dl, 1.1, color, true);

    var door = kui_ui::PathBuilder { .. };
    door.move_to(kgpui::Point { x: 6.5, y: 13.5 });
    door.line_to(kgpui::Point { x: 6.5, y: 10.0 });
    door.line_to(kgpui::Point { x: 9.5, y: 10.0 });
    door.line_to(kgpui::Point { x: 9.5, y: 13.5 });
    door.stroke_into(dl, 1.1, color, true);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

fn chip_face(
    ui: kui_ui::Ui&,
    label: const u8[:],
    center: Coordinate,
    op: f32,
    ink: kgpui::Hsla,
    p: kui::Paint,
    rad: f32,
    approval: bool,
) -> kui_ui::El {
    let w = chip_width(label, approval);
    var box_el = kui_ui::div(ui)
        .absolute()
        .left(center.x - w * 0.5)
        .top(center.y - 10.0)
        .w(w)
        .h(20.0)
        .rounded(rad)
        .border_1()
        .border_color(ink.opacity(if approval { 0.45 } else { 0.28 }))
        .bg(p.panel.blend(ink.opacity(if approval { 0.12 } else { 0.05 })))
        .opacity(op)
        .flex_row()
        .gap(4.0)
        .items_center()
        .justify_center();
    if approval {
        box_el = box_el.child(kui::glyph_icon(ui, kui::Glyph.Check, 12.0, ink));
    }
    box_el.child(
        kui_ui::text_el(ui, label)
            .min_w(0.0)
            .truncate()
            .text_size(11.0)
            .line_height(16.0)
            .text_color(if approval { ink } else { p.ink })
            .whitespace_nowrap(),
    )
}

fn step_row(
    ui: kui_ui::Ui&,
    title: const u8[:],
    metric: const u8[:],
    progress: f32,
    p: kui::Paint,
    ink: kgpui::Hsla,
) -> kui_ui::El {
    let pct = clamp01(progress);
    kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .min_h(30.0)
        .h(30.0)
        .relative()
        .flex_row()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, title)
                .min_w(0.0)
                .truncate()
                .text_size(14.0)
                .line_height(18.0)
                .text_color(p.ink)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::text_el(ui, metric)
                .flex_none()
                .text_size(12.0)
                .line_height(18.0)
                .text_color(p.faint)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .bottom(0.0)
                .left(0.0)
                .right(0.0)
                .h(2.0)
                .rounded_full()
                .overflow_hidden()
                .bg(p.line)
                .child(kui_ui::div(ui).w_pct(pct).h_full().rounded_full().bg(ink)),
        )
}

fn render(pf: PaymentFlow&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let accent = if pf.options.has_accent { pf.options.accent } else { p.bright };
    let reduced = is_reduced(ui);
    let root_id = kui_ui::eid_hash(pf.id_str);
    let fig_id = kui_ui::eid_child(root_id, "payment-flow-figure");
    let now = kui_ui::now_secs();

    // Hover check across the 5 stop cards -> eases pace to 0.65x
    var next_hov: i64 = -1;
    var hi: i64 = 0;
    while hi < 5 {
        let nid = kui_ui::eid_index(kui_ui::eid_child(root_id, "payment-node"), hi);
        if ui.is_hovered(nid) { next_hov = hi; break; }
        hi += 1;
    }
    if next_hov != pf.hovered {
        pf.hovered = next_hov;
        retarget_pace(pf, reduced);
    }

    // Advance live f64 clock with pace Slide & trapezoidal integration (request_animation_frame!)
    var frame = Frame { cycle: 0.0, time: 0.0 };
    if reduced {
        pf.has_last = false;
        frame = Frame { cycle: floor(pf.elapsed / CYCLE_SECS), time: 12.65 };
    } else if !pf.visible {
        pf.has_last = false;
        frame = frame_at(pf.elapsed);
    } else {
        let rate_raw, changing = pf.pace.value(false);
        let rate = max(0.0, rate_raw);
        if pf.has_last {
            let dt = kui_ui::clampf((now - pf.last_secs) as f32, 0.0, 0.10) as f64;
            pf.elapsed = pf.elapsed + dt * (((pf.last_rate + rate) * 0.5));
        }
        if rate > 0.0 || changing {
            pf.has_last = true;
            pf.last_secs = now;
            pf.last_rate = rate;
            ui.request_animation_frame();
        } else {
            pf.has_last = false;
        }
        frame = frame_at(pf.elapsed);
    }

    let t = frame.time;
    let net_amount = pf.options.amount - pf.options.fee;
    let live_bal = frame_balance(frame, pf.options.balance, net_amount);
    let amt_buf = kui::format_money(pf.options.amount, pf.options.currency, pf.options.locale);
    let fee_val_buf = kui::format_money(pf.options.fee, pf.options.currency, pf.options.locale);
    let net_buf = kui::format_money(net_amount, pf.options.currency, pf.options.locale);
    let bal_buf = kui::format_money(live_bal, pf.options.currency, pf.options.locale);
    let fee_status = str(kui::tr(ui, "Fee", "手续费"), " ", fee_val_buf);

    let fig_b = ui.bounds_of(fig_id);
    let width: f32 = if fig_b.size.width > 1.0 {
        kui_ui::clampf(fig_b.size.width, 1.0, 761.0)
    } else {
        kui_ui::clampf(ui.viewport_w - 24.0, 1.0, 761.0)
    };
    let lay = layout_new(width);

    // Paint rails, dashed stubs, and active progress overlays (all 1.25px, no extra tip dot)
    var dl = kui_ui::DrawList { .. };
    let base_col = p.faint.opacity(if pf.hovered >= 0 { 0.63 } else { 0.35 });
    route_paint(lay.auth, dl, 0.0, lay.auth.length, base_col);
    route_paint(lay.settle, dl, 0.0, lay.settle.length, base_col);

    // Dashed stubs
    var si: i64 = 0;
    while si < 2 {
        let st_r = if si == 0 { lay.stub0 } else { lay.stub1 };
        var d_pos: f32 = 0.0;
        while d_pos < st_r.length {
            let a = route_at(st_r, d_pos);
            let b = route_at(st_r, min(st_r.length, d_pos + 2.0));
            var dash = kui_ui::PathBuilder { .. };
            dash.move_to(kgpui::Point { x: a.x, y: a.y });
            dash.line_to(kgpui::Point { x: b.x, y: b.y });
            dash.stroke_into(dl, 1.25, base_col, false);
            d_pos += 6.0;
        }
        si += 1;
    }

    let chip_kind = frame_chip_kind(frame);
    let chip_prog = frame_chip_progress(frame);
    if t < SETTLEMENT_T {
        let amt_frac = match chip_kind {
            Amount => chip_prog,
            _ => frame_between(frame, 4.70, 4.72),
        };
        route_paint(lay.auth, dl, 0.0, lay.auth.length * amt_frac, accent.opacity(0.68));
        let back_frac = match chip_kind {
            Approval => chip_prog,
            _ => 1.0 - frame_between(frame, 7.84, 7.86),
        };
        route_paint(lay.auth, dl, lay.auth.length * back_frac, lay.auth.length, p.success.opacity(0.73));
    }
    let settle_pos = settlement_position(lay, frame);
    route_paint(lay.settle, dl, 0.0, settle_pos, accent.opacity(0.70));

    var graph = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(lay.height)
        .flex_none()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(0.0)
                .child(kui_ui::canvas_el(ui, lay.width, lay.height, dl.vertices)),
        );

    // Floating chips (Amount / Approval / Settlement smooth crossfade with pill_clearance_alpha)
    match chip_kind {
        Amount => {
            let pw = chip_width(amt_buf, false);
            let pos, alpha, ok = amount_gap_placement(frame, pw, lay);
            if ok && alpha > 0.01 {
                graph = graph.child(chip_face(ui, amt_buf, pos, alpha, accent, p, rad, false));
            }
        },
        Approval => {
            let ok_lbl: const u8[:] = if pf.options.labels.approved.len > 0 {
                pf.options.labels.approved
            } else {
                kui::tr(ui, "Approved", "已授权")
            };
            let pw = chip_width(ok_lbl, true);
            let pos, alpha = approval_placement(frame, chip_prog, pw, lay);
            if alpha > 0.01 {
                graph = graph.child(chip_face(ui, ok_lbl, pos, alpha, p.success, p, rad, true));
            }
        },
        Settlement => {
            let center = route_at(lay.settle, settle_pos);
            let crossfade = frame_motion(frame, 11.92, 12.10);
            let amt_w = chip_width(amt_buf, false);
            let net_w = chip_width(net_buf, false);
            let clear_a = pill_clearance_alpha(center, amt_w, 20.0, lay.cards);
            let clear_n = pill_clearance_alpha(center, net_w, 20.0, lay.cards);
            if crossfade < 1.0 && clear_a > 0.01 {
                graph = graph.child(chip_face(ui, amt_buf, center, (1.0 - crossfade) * clear_a, accent, p, rad, false));
            }
            if crossfade > 0.0 && clear_n > 0.01 {
                graph = graph.child(chip_face(ui, net_buf, center, crossfade * clear_n, accent, p, rad, false));
            }
        },
        None => {},
    }

    // 5 stop cards
    var stop_lbls: (const u8[:])[5] = ["", "", "", "", ""];
    var i: i64 = 0;
    while i < 5 {
        let card = lay.cards[i];
        let node = pf.options.nodes[i];
        let lbl: const u8[:] = if node.label.len > 0 { node.label } else { default_stop_label(ui, i) };
        stop_lbls[i] = lbl;
        let mark_col = if node.has_color { node.color } else { p.secondary };
        let active_stage = is_active_stage(i, t);
        let over = pf.hovered == i;

        var st_success = false;
        var st_active = false;
        var status_buf: u8[..128] = [];
        if i == 0 {
            if t >= 7.72 { status_buf.append(kui::tr(ui, "Approved", "已授权")); st_success = true; st_active = true; }
            else if t >= 1.76 { status_buf.append(kui::tr(ui, "Authorizing", "正在授权")); st_active = true; }
            else if t >= 0.92 { status_buf.append(kui::tr(ui, "Card tapped", "已感应卡片")); st_active = true; }
            else {
                let dm = if node.meta.len > 0 { node.meta } else { default_stop_meta(ui, 0) };
                status_buf.append(dm[0..min(dm.len, 128)]);
            }
        } else if i == 1 {
            if t >= FEE_T { status_buf.append(fee_status[0..min(fee_status.len, 128)]); st_active = true; }
            else if t >= 2.76 { status_buf.append(kui::tr(ui, "Risk checked", "风控已通过")); st_active = true; }
            else if t >= 2.11 { status_buf.append(kui::tr(ui, "Checking risk", "正在检查风险")); st_active = true; }
            else {
                let dm = if node.meta.len > 0 { node.meta } else { default_stop_meta(ui, 1) };
                status_buf.append(dm[0..min(dm.len, 128)]);
            }
        } else if i == 2 {
            if t >= 11.02 { status_buf.append(kui::tr(ui, "Cleared", "已清算")); st_success = true; st_active = true; }
            else if t >= 10.44 { status_buf.append(kui::tr(ui, "Clearing", "正在清算")); st_active = true; }
            else if t >= 3.97 { status_buf.append(kui::tr(ui, "Routed to bank", "已路由到银行")); st_active = true; }
            else if t >= 3.32 { status_buf.append(kui::tr(ui, "Routing", "正在路由")); st_active = true; }
            else {
                let dm = if node.meta.len > 0 { node.meta } else { default_stop_meta(ui, 2) };
                status_buf.append(dm[0..min(dm.len, 128)]);
            }
        } else if i == 3 {
            if t >= 9.83 { status_buf.append(kui::tr(ui, "Settled", "已结算")); st_success = true; st_active = true; }
            else if t >= SETTLEMENT_T { status_buf.append(kui::tr(ui, "Settling", "正在结算")); st_active = true; }
            else if t >= 6.48 { status_buf.append(kui::tr(ui, "Funds held", "资金已冻结")); st_success = true; st_active = true; }
            else if t >= 5.60 { status_buf.append(kui::tr(ui, "Approved", "已授权")); st_success = true; st_active = true; }
            else if t >= 4.56 { status_buf.append(kui::tr(ui, "Checking funds", "正在检查资金")); st_active = true; }
            else {
                let dm = if node.meta.len > 0 { node.meta } else { default_stop_meta(ui, 3) };
                status_buf.append(dm[0..min(dm.len, 128)]);
            }
        } else {
            status_buf.append(bal_buf[0..min(bal_buf.len, 128)]);
            st_success = t >= PAYOUT_T;
            st_active = st_success;
        }
        let status_txt: const u8[:] = status_buf;

        let bdr_col = if over || active_stage {
            accent.opacity(0.92)
        } else if st_success {
            p.success.opacity(0.58)
        } else {
            p.line
        };
        let bg_col = if over {
            p.panel.blend(accent.opacity(0.065))
        } else if active_stage {
            p.panel.blend(accent.opacity(0.038))
        } else {
            p.panel
        };
        let dot_col = if st_success {
            p.success
        } else if active_stage {
            accent
        } else if st_active {
            p.secondary
        } else {
            p.faint.opacity(0.5)
        };
        let txt_col = if st_success {
            p.success
        } else if active_stage {
            p.ink
        } else if st_active {
            p.secondary
        } else {
            p.faint
        };

        let nid = kui_ui::eid_index(kui_ui::eid_child(root_id, "payment-node"), i);
        let mark_el = if node.has_icon {
            kui::glyph_icon(ui, node.icon, 16.0, mark_col)
        } else {
            default_mark_el(ui, i, mark_col, node.has_color)
        };
        let card_pad: f32 = if card.width >= 134.0 { 9.0 } else { 8.0 };

        var card_el = kui_ui::div(ui)
            .id_u64(nid)
            .absolute()
            .left(card.x)
            .top(card.y)
            .w(card.width)
            .h(card.height)
            .px_pad(card_pad)
            .flex_row()
            .items_center()
            .gap(if card.width >= 134.0 { 7.0 } else { 6.0 })
            .rounded(rad)
            .border_1()
            .border_color(bdr_col)
            .bg(bg_col);
        if active_stage || over { card_el = card_el.shadow_sm(); }

        card_el = card_el
            .child(kui_ui::div(ui).flex_none().size(16.0).child(mark_el))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w(0.0)
                    .flex_col()
                    .child(
                        kui_ui::text_el(ui, lbl)
                            .min_w(0.0)
                            .truncate()
                            .text_size(14.0)
                            .line_height(18.0)
                            .font_weight(if active_stage { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::div(ui)
                            .min_w(0.0)
                            .flex_row()
                            .items_center()
                            .gap(5.0)
                            .child(kui_ui::div(ui).size(6.0).flex_none().rounded_full().bg(dot_col))
                            .child(
                                kui_ui::text_el(ui, status_txt)
                                    .min_w(0.0)
                                    .truncate()
                                    .text_size(12.0)
                                    .line_height(16.0)
                                    .text_color(txt_col)
                                    .whitespace_nowrap(),
                            ),
                    ),
            );
        graph = graph.child(card_el);
        i += 1;
    }

    // Hover detail tooltip (dynamic width, top = card.y - 24)
    if pf.hovered >= 0 && pf.hovered < 5 {
        let sc = lay.cards[pf.hovered];
        let node = pf.options.nodes[pf.hovered];
        let det_txt: const u8[:] = if node.detail.len > 0 { node.detail } else { default_stop_detail(ui, pf.hovered) };
        let tip_w = min(width, kui::label_advance(det_txt, 11.0) + 16.0);
        let tip_x = kui_ui::clampf(card_center(sc).x - tip_w * 0.5, 0.0, max(0.0, lay.width - tip_w));
        graph = graph.child(
            kui_ui::div(ui)
                .absolute()
                .left(tip_x)
                .top(sc.y - 24.0)
                .w(tip_w)
                .h(20.0)
                .px_pad(7.0)
                .rounded(rad)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, det_txt).truncate().text_size(11.0).line_height(18.0).text_color(p.secondary).whitespace_nowrap()),
        );
    }

    let fig_aria = if pf.options.label.len > 0 {
        str(pf.options.label)
    } else {
        str(
            kui::tr(ui, "Simulated payment", "模拟付款"),
            " ",
            amt_buf,
            " → ",
            stop_lbls[0],
            " → ",
            stop_lbls[1],
            " → ",
            stop_lbls[2],
            " → ",
            stop_lbls[3],
            ". ",
            kui::tr(ui, "Approved", "授权通过"),
            " ",
            fee_val_buf,
            " ",
            net_buf,
            " → ",
            stop_lbls[4],
            ".",
        )
    };

    var figure = kui_ui::div(ui)
        .id_u64(fig_id)
        .role(kgpui::Role.Image)
        .aria_label(fig_aria)
        .w_full()
        .flex_none()
        .flex_col()
        .gap(24.0)
        .child(graph);

    if !pf.options.hide_steps {
        let auth_prog = frame_between(frame, AUTH_START, AUTH_END);
        let auth_elapsed_s = round((auth_prog as f64) * (pf.options.authorization_ms)) / 1000.0;
        let auth_sec_buf = fmt_secs2(auth_elapsed_s);
        let auth_lbl: const u8[:] = if pf.options.labels.authorization.len > 0 {
            pf.options.labels.authorization
        } else {
            kui::tr(ui, "Authorization", "授权")
        };
        let settle_lbl: const u8[:] = if pf.options.labels.settlement.len > 0 {
            pf.options.labels.settlement
        } else {
            kui::tr(ui, "Settlement", "结算")
        };
        let settle_time_lbl: const u8[:] = if pf.options.labels.settlement_time.len > 0 {
            pf.options.labels.settlement_time
        } else {
            kui::tr(ui, "Next business day", "下一个工作日")
        };

        var steps_wrap = kui_ui::div(ui).w_full();
        if width < 420.0 {
            steps_wrap = steps_wrap.flex_col().gap(16.0);
        } else {
            steps_wrap = steps_wrap.flex_row().gap(24.0);
        }
        steps_wrap = steps_wrap
            .child(step_row(ui, auth_lbl, auth_sec_buf, auth_prog, p, p.secondary))
            .child(step_row(ui, settle_lbl, settle_time_lbl, frame_between(frame, SETTLEMENT_T, PAYOUT_T), p, accent));
        figure = figure.child(steps_wrap);
    }

    var root = kui_ui::div(ui)
        .id_u64(root_id)
        .w_full()
        .max_w(761.0)
        .min_w(0.0)
        .flex_col()
        .gap(12.0)
        .child(figure);

    if pf.caption.len > 0 {
        root = root.child(kui_ui::text_el(ui, pf.caption).text_size(12.0).text_color(p.secondary));
    }
    root
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:payment_flow");
    var pf = new("payment_flow_demo");
    {
        let st .= ui.state_of(sid);
        if st.initialized {
            pf.elapsed = st.clock2.start_secs;
            pf.last_secs = st.clock.start_secs;
            pf.has_last = st.bool_val;
            pf.last_rate = st.float_val;
            pf.hovered = st.int_val;
            pf.pace = st.primary_slide;
        }
    }
    let inner = render(pf, ui);
    {
        let st .= ui.state_of(sid);
        st.initialized = true;
        st.clock2.start_secs = pf.elapsed;
        st.clock.start_secs = pf.last_secs;
        st.bool_val = pf.has_last;
        st.float_val = pf.last_rate;
        st.int_val = pf.hovered;
        st.primary_slide = pf.pace;
    }
    kui_ui::div(ui)
        .w_full()
        .py_pad(16.0)
        .px_pad(12.0)
        .flex_row()
        .items_center()
        .justify_center()
        .child(inner)
}
