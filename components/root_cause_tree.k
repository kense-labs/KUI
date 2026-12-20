// RootCauseTree — Fault-tree diagnostic explorer stepping through hypotheses, ruling branches out
// onto dashed rails, lighting the confirmed OR/AND causal chain with animated upward pulses,
// connected-branch hover spotlight, responsive narrow indented list, and monospace evidence panel.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/root_cause_tree.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("root-cause-tree")

namespace kui_root_cause_tree;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.brand_mark;
import primitives.pro_icons;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const MAX_TREE_W: f32 = 720.0;
const NARROW_BREAKPOINT: f32 = 580.0;
const CARD_H: f32 = 84.0;
const LEVEL_GAP: f32 = 44.0;
const LEAF_GAP_X: f32 = 12.0;
const TAU_F32: f32 = 6.28318530718;
const FRAC_PI_2_F32: f32 = 1.57079632679;

const MAX_NODES: i64 = 24;
const MAX_DESCENDANTS: i64 = 23;
const MAX_FILES: i64 = 6;
const MAX_EVENTS: i64 = 32;

let FAULT_TREE_MARK_SVG: const u8[:] = "<path d=\"M12 7.8v3.4M6 15.8v-2.9h12v2.9\" stroke=\"currentColor\" stroke-width=\"1.9\" stroke-linecap=\"round\" stroke-linejoin=\"round\" opacity=\"0.5\"/><rect x=\"8.1\" y=\"2.4\" width=\"7.8\" height=\"5.4\" rx=\"1.8\" fill=\"currentColor\"/><circle cx=\"6\" cy=\"18.6\" r=\"2.8\" fill=\"currentColor\"/><circle cx=\"18\" cy=\"18.6\" r=\"2.8\" fill=\"currentColor\"/>";
let FILE_CHIP_SVG: const u8[:] = "<path d=\"M4.8 3.8c0-1.1.9-2 2-2h6.8l5.6 5.6v12.8c0 1.1-.9 2-2 2H6.8c-1.1 0-2-.9-2-2Z\" fill=\"currentColor\" opacity=\"0.45\"/><path d=\"M13.6 1.8v3.8c0 1 .8 1.8 1.8 1.8h3.8Z\" fill=\"currentColor\"/>";
let HOLLOW_RING_SVG: const u8[:] = "<circle cx=\"12\" cy=\"12\" r=\"7\" stroke=\"currentColor\" stroke-width=\"2.4\"/>";
let RULED_OUT_SVG: const u8[:] = "<circle cx=\"12\" cy=\"12\" r=\"8\" stroke=\"currentColor\" stroke-width=\"2\"/><path d=\"M8.5 12h7\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\"/>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:root_cause_tree:slot0",  "demo:root_cause_tree:slot1",
    "demo:root_cause_tree:slot2",  "demo:root_cause_tree:slot3",
    "demo:root_cause_tree:slot4",  "demo:root_cause_tree:slot5",
    "demo:root_cause_tree:slot6",  "demo:root_cause_tree:slot7",
    "demo:root_cause_tree:slot8",  "demo:root_cause_tree:slot9",
    "demo:root_cause_tree:slot10", "demo:root_cause_tree:slot11",
    "demo:root_cause_tree:slot12", "demo:root_cause_tree:slot13",
    "demo:root_cause_tree:slot14", "demo:root_cause_tree:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in root_cause_tree.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "root-cause-tree" })
}

fn restore_rct_eid(base: u64) -> u64 { eid_key(base, "restore-rct") }
fn hdr_chk_eid(base: u64) -> u64 { eid_key(base, "rc-hdr-chk") }
fn hyp_cnt_eid(base: u64) -> u64 { eid_key(base, "rc-hyp-cnt") }
fn ruled_cnt_eid(base: u64) -> u64 { eid_key(base, "rc-ruled-cnt") }
fn ev_vtx_eid(base: u64) -> u64 { eid_key(base, "ev-vtx") }
fn ev_panel_eid(base: u64) -> u64 { eid_key(base, "ev-panel") }
fn ev_st_lbl_eid(base: u64) -> u64 { eid_key(base, "ev-st-lbl") }
fn ev_fold_eid(base: u64) -> u64 { eid_key(base, "ev-code-fold") }
fn ev_fold_phase_eid(base: u64) -> u64 { eid_key(base, "ev-code-fold-p") }
fn step_btn_eid(base: u64) -> u64 { eid_key(base, "rc-step") }
fn live_btn_eid(base: u64) -> u64 { eid_key(base, "rc-live") }
fn retry_btn_eid(base: u64) -> u64 { eid_key(base, "rc-retry") }
fn fix_btn_eid(base: u64) -> u64 { eid_key(base, "rc-fix") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "rc-toast") }

fn rcnode_eid(base: u64, nid: const u8[:]) -> u64 { eid_pair(base, "rcnode", nid) }
fn rc_op_eid(base: u64, nid: const u8[:]) -> u64 { eid_pair(base, "rc-op", nid) }
fn rc_gt_eid(base: u64, nid: const u8[:]) -> u64 { eid_pair(base, "rc-gt", nid) }
fn rc_shim_eid(base: u64, nid: const u8[:]) -> u64 { eid_pair(base, "rcshim", nid) }
fn rc_fnd_eid(base: u64, nid: const u8[:]) -> u64 { eid_pair(base, "rc-fnd", nid) }
fn rc_leaf_chk_eid(base: u64, nid: const u8[:]) -> u64 { eid_pair(base, "rc-leaf-chk", nid) }
fn rc_chk_eid(base: u64, nid: const u8[:]) -> u64 { eid_pair(base, "rc-chk", nid) }

fn rc_lk_eid(base: u64, pid: const u8[:], cid: const u8[:]) -> u64 {
    kui_ui::eid_child(eid_pair(base, "rc-lk", pid), cid)
}

fn rc_lks_eid(base: u64, pid: const u8[:], cid: const u8[:]) -> u64 {
    kui_ui::eid_child(eid_pair(base, "rc-lks", pid), cid)
}

// --- UTF-8 Safe Bounded Buffers, Strings, Shadow & Math Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf24(src: const u8[:]) -> u8[..24] {
    var out: u8[..24] = [];
    let n = utf8_clip(src, 24);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf48(src: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    let n = utf8_clip(src, 48);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf64(src: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = utf8_clip(src, 64);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf96(src: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let n = utf8_clip(src, 96);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf224(src: const u8[:]) -> u8[..224] {
    var out: u8[..224] = [];
    let n = utf8_clip(src, 224);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf384(src: const u8[:]) -> u8[..384] {
    var out: u8[..384] = [];
    let n = utf8_clip(src, 384);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
        idx += 1;
    }
    true
}

fn ascii_lower_buf(src: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let lim = min(src.len, 32);
    var idx: i64 = 0;
    while idx < lim {
        let ch = src[idx];
        out.push(if ch >= 'A' && ch <= 'Z' { ch + 32 } else { ch });
        idx += 1;
    }
    out
}

fn ascii_upper_buf(src: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let lim = min(src.len, 32);
    var idx: i64 = 0;
    while idx < lim {
        let ch = src[idx];
        out.push(if ch >= 'a' && ch <= 'z' { ch - 32 } else { ch });
        idx += 1;
    }
    out
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn rct_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn rct_shadow_xs() -> kgpui::BoxShadow {
    kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 1.0), 2.5, 0.0)
}

fn basename_slice(path: const u8[:]) -> const u8[:] {
    var last_slash: i64 = -1;
    var idx: i64 = 0;
    while idx < path.len {
        if path[idx] == '/' {
            last_slash = idx;
        }
        idx += 1;
    }
    if last_slash >= 0 && last_slash + 1 <= path.len {
        return path[(last_slash + 1)..path.len];
    }
    path
}

fn localize_str(ui: const kui_ui::Ui&, s: const u8[:]) -> const u8[:] {
    let zh = is_zh(ui);
    if !zh { return s; }
    if s == "Root cause" { return "根因诊断树"; }
    if s == "Checkout tests failing" { return "结账测试套件失败"; }
    if s == "4 of 12" { return "12 项中 4 项失败"; }
    if s == "Coupon ignored" { return "优惠券未生效"; }
    if s == "Sent as amount" { return "折扣误传为固定金额"; }
    if s == "Cart drops it" { return "重算总价覆盖折扣"; }
    if s == "Stripe errors" { return "Stripe 接口报错"; }
    if s == "Stale fixtures" { return "测试夹具过期"; }
    s
}

// --- Public Data Model, Builders & Events (1:1 Rust Parity) ---

// Combinator gate linking a parent cause to its child hypotheses.
enum CauseGate {
    Or,
    And,
}

// Diagnostic verification state of a `CauseNode`.
enum CauseStatus {
    Open,
    Checking,
    RuledOut,
    Confirmed,
}

fn status_code(st: CauseStatus) -> i64 {
    match st {
        Open => 0,
        Checking => 1,
        RuledOut => 2,
        Confirmed => 3,
    }
}

// Monospace proof artifact attached to a `CauseNode`.
struct CauseEvidence {
    kind: u8[..24] = [],
    has_source: bool = false,
    source: u8[..96] = [],
    content: u8[..384] = [],
}

fn cause_evidence_new(kind: const u8[:], content: const u8[:]) -> CauseEvidence {
    CauseEvidence {
        kind: buf24(kind),
        has_source: false,
        source: [],
        content: buf384(content),
    }
}

fn evidence_new(kind: const u8[:], content: const u8[:]) -> CauseEvidence {
    cause_evidence_new(kind, content)
}

fn with_source(ev: CauseEvidence, source: const u8[:]) -> CauseEvidence {
    var out = ev;
    out.has_source = true;
    out.source = buf96(source);
    out
}

// Flat node record stored inside `CauseNode.descendants` and `RootCauseTree` arenas.
struct CauseNodeRecord {
    id: u8[..48] = [],
    title: u8[..96] = [],
    has_detail: bool = false,
    detail: u8[..48] = [],
    icon_key: u8[..24] = [],
    files: u8[..96][..6] = [],
    gate: CauseGate = CauseGate.Or,
    status: CauseStatus = CauseStatus.Open,
    verdict: u8[..224] = [],
    has_evidence: bool = false,
    evidence: CauseEvidence = CauseEvidence {},
    parent_idx: i64 = -1,
}

// Hierarchical node in the fault tree of `RootCauseTree` (supports arbitrary depth & branching).
struct CauseNode {
    id: u8[..48] = [],
    title: u8[..96] = [],
    has_detail: bool = false,
    detail: u8[..48] = [],
    icon_key: u8[..24] = [],
    files: u8[..96][..6] = [],
    gate: CauseGate = CauseGate.Or,
    status: CauseStatus = CauseStatus.Open,
    verdict: u8[..224] = [],
    has_evidence: bool = false,
    evidence: CauseEvidence = CauseEvidence {},
    descendants: CauseNodeRecord[..23] = [],
}

fn cause_node_new(id: const u8[:], title: const u8[:]) -> CauseNode {
    CauseNode {
        id: buf48(id),
        title: buf96(title),
        has_detail: false,
        detail: [],
        icon_key: buf24("code"),
        files: [],
        gate: CauseGate.Or,
        status: CauseStatus.Open,
        verdict: [],
        has_evidence: false,
        evidence: CauseEvidence {},
        descendants: [],
    }
}

fn node_new(id: const u8[:], title: const u8[:]) -> CauseNode {
    cause_node_new(id, title)
}

fn with_detail(node: CauseNode, detail: const u8[:]) -> CauseNode {
    var out = node;
    out.has_detail = true;
    out.detail = buf48(detail);
    out
}

fn with_icon(node: CauseNode, icon_key: const u8[:]) -> CauseNode {
    var out = node;
    out.icon_key = buf24(icon_key);
    out
}

fn with_file(node: CauseNode, path: const u8[:]) -> CauseNode {
    var out = node;
    if path.len > 0 && out.files.len < MAX_FILES {
        let next_len = out.files.len + 1;
        out.files.resize(next_len, []);
        out.files[next_len - 1] = buf96(path);
    }
    out
}

fn with_files(node: CauseNode, files: const u8[:][:]) -> CauseNode {
    var out = node;
    out.files.resize(0);
    var idx: i64 = 0;
    while idx < files.len && out.files.len < MAX_FILES {
        if files[idx].len > 0 {
            let next_len = out.files.len + 1;
            out.files.resize(next_len, []);
            out.files[next_len - 1] = buf96(files[idx]);
        }
        idx += 1;
    }
    out
}

fn with_gate(node: CauseNode, gate: CauseGate) -> CauseNode {
    var out = node;
    out.gate = gate;
    out
}

fn with_status(node: CauseNode, status: CauseStatus) -> CauseNode {
    var out = node;
    out.status = status;
    out
}

fn with_verdict(node: CauseNode, verdict: const u8[:]) -> CauseNode {
    var out = node;
    out.verdict = buf224(verdict);
    out
}

fn with_evidence(node: CauseNode, ev: CauseEvidence) -> CauseNode {
    var out = node;
    out.has_evidence = true;
    out.evidence = ev;
    out
}

fn cause_node_to_record(node: const CauseNode&, parent_idx: i64) -> CauseNodeRecord {
    CauseNodeRecord {
        id: node.id,
        title: node.title,
        has_detail: node.has_detail,
        detail: node.detail,
        icon_key: node.icon_key,
        files: node.files,
        gate: node.gate,
        status: node.status,
        verdict: node.verdict,
        has_evidence: node.has_evidence,
        evidence: node.evidence,
        parent_idx: parent_idx,
    }
}

fn append_cause_child_into(out: CauseNode&, kid: const CauseNode&) {
    if out.descendants.len >= MAX_DESCENDANTS { return; }
    let kid_slot = out.descendants.len;
    let first_len = kid_slot + 1;
    out.descendants.resize(first_len, CauseNodeRecord {});
    out.descendants[kid_slot] = cause_node_to_record(kid, -1);
    var di: i64 = 0;
    while di < kid.descendants.len && out.descendants.len < MAX_DESCENDANTS {
        var dn = kid.descendants[di];
        dn.parent_idx = if dn.parent_idx < 0 { kid_slot } else { kid_slot + 1 + dn.parent_idx };
        let next_len = out.descendants.len + 1;
        out.descendants.resize(next_len, CauseNodeRecord {});
        out.descendants[next_len - 1] = dn;
        di += 1;
    }
}

fn with_child(node: CauseNode, kid: CauseNode) -> CauseNode {
    var out = node;
    append_cause_child_into(out, kid);
    out
}

fn with_children(node: CauseNode, kids: const CauseNode[:]) -> CauseNode {
    var out = node;
    out.descendants.resize(0);
    var ki: i64 = 0;
    while ki < kids.len {
        let kid = kids[ki];
        append_cause_child_into(out, kid);
        ki += 1;
    }
    out
}

fn unpack_cause_tree(root: const CauseNode&) -> CauseNodeRecord[..24] {
    var out: CauseNodeRecord[..24] = [];
    out.resize(1, CauseNodeRecord {});
    out[0] = cause_node_to_record(root, -1);
    var di: i64 = 0;
    while di < root.descendants.len && out.len < MAX_NODES {
        var dn = root.descendants[di];
        dn.parent_idx = if dn.parent_idx < 0 { 0 } else { dn.parent_idx + 1 };
        let next_len = out.len + 1;
        out.resize(next_len, CauseNodeRecord {});
        out[next_len - 1] = dn;
        di += 1;
    }
    out
}

fn pack_cause_tree(nodes: const CauseNodeRecord[:]) -> CauseNode {
    if nodes.len == 0 {
        return cause_node_new("failure", "Failure");
    }
    let r .= nodes[0];
    var out = CauseNode {
        id: r.id,
        title: r.title,
        has_detail: r.has_detail,
        detail: r.detail,
        icon_key: r.icon_key,
        files: r.files,
        gate: r.gate,
        status: r.status,
        verdict: r.verdict,
        has_evidence: r.has_evidence,
        evidence: r.evidence,
        descendants: [],
    };
    var idx: i64 = 1;
    while idx < nodes.len && out.descendants.len < MAX_DESCENDANTS {
        var dn = nodes[idx];
        dn.parent_idx = if dn.parent_idx <= 0 { -1 } else { dn.parent_idx - 1 };
        let next_len = out.descendants.len + 1;
        out.descendants.resize(next_len, CauseNodeRecord {});
        out.descendants[next_len - 1] = dn;
        idx += 1;
    }
    out
}

// Remediation action triggered from a confirmed root cause in `RootCauseTree`.
enum RootCauseAction {
    Fix,
    Retry,
}

// Typed events emitted by `RootCauseTree`.
enum RootCauseTreeEvent {
    NodeSelected { node_id: u8[..48] },
    InvestigationStep { step: i64 },
    ActionTriggered { cause_id: u8[..48], action: RootCauseAction },
    Reset,
}

// --- Default Checkout Fault-Tree Template & Step Walkthrough (1:1 Rust L320-433) ---

fn default_failure_template() -> CauseNode {
    let sent_amount = cause_node_new("sent-amount", "Sent as amount")
        .with_icon("code")
        .with_file("src/checkout/coupon.ts")
        .with_verdict("20% promo code was passed as amount_off: 20 instead of percent_off: 20.")
        .with_evidence(
            cause_evidence_new(
                "Diff",
                "- return { amount_off: promo.rate, currency: \"usd\" };\n+ return promo.kind === \"percent\"\n+   ? { percent_off: promo.rate }\n+   : { amount_off: promo.rate, currency: \"usd\" };",
            )
            .with_source("src/checkout/coupon.ts:42"),
        );

    let cart_drops = cause_node_new("cart-drops", "Cart drops it")
        .with_icon("database")
        .with_file("src/cart/total.ts")
        .with_file("src/cart/session.ts")
        .with_verdict("recomputeTotal() ran after applyCoupon() and reset state.payable back to raw subtotal.")
        .with_evidence(
            cause_evidence_new(
                "Diff",
                "- state.payable = sumLineItems(state.items);\n+ state.payable = applyActiveCoupon(sumLineItems(state.items), state.coupon);",
            )
            .with_source("src/cart/total.ts:19"),
        );

    let coupon = cause_node_new("coupon", "Coupon ignored")
        .with_icon("stripe")
        .with_file("src/checkout/coupon.ts")
        .with_file("src/cart/total.ts")
        .with_gate(CauseGate.And)
        .with_verdict("Both defects combined: coupon percent was mapped to amount_off AND cart recomputation discarded the discount.")
        .with_child(sent_amount)
        .with_child(cart_drops);

    let stripe_err = cause_node_new("stripe-err", "Stripe errors")
        .with_icon("stripe")
        .with_file("logs/stripe.log")
        .with_verdict("Every Stripe test-mode call returned 200 OK in under 190ms.")
        .with_evidence(
            cause_evidence_new(
                "Log",
                "POST /v1/checkout/sessions -> 200 OK (164ms)\nPOST /v1/coupons -> 200 OK (118ms)",
            )
            .with_source("logs/stripe.log"),
        );

    let stale_fix = cause_node_new("stale-fix", "Stale fixtures")
        .with_icon("github")
        .with_file("tests/fixtures/prices.json")
        .with_verdict("Fixture SHA matches staging price catalog; no schema drift.")
        .with_evidence(
            cause_evidence_new(
                "Tool call",
                "$ git diff HEAD~3 -- tests/fixtures/prices.json\n(0 lines changed)",
            )
            .with_source("tests/fixtures/prices.json"),
        );

    cause_node_new("failure", "Checkout tests failing")
        .with_detail("4 of 12")
        .with_icon("terminal")
        .with_file("tests/checkout.test.ts")
        .with_gate(CauseGate.Or)
        .with_verdict("4 percentage-coupon assertions failed because discounted totals were serialized as cents and overwritten by cart recomputation.")
        .with_evidence(
            cause_evidence_new(
                "Log",
                "FAIL tests/checkout.test.ts > applies 20% annual promo code\nExpected: 7680\nReceived: 9600",
            )
            .with_source("tests/checkout.test.ts:84"),
        )
        .with_child(coupon)
        .with_child(stripe_err)
        .with_child(stale_fix)
}

fn find_node_idx(nodes: const CauseNodeRecord[:], target_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < nodes.len {
        if bytes_eq(nodes[idx].id, target_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

// Apply progressive investigation step `0..=4` onto the default checkout fault tree.
fn apply_demo_step_arena(nodes: CauseNodeRecord[..24]&, step: i64) {
    let i_coupon = find_node_idx(nodes, "coupon");
    let i_sent = find_node_idx(nodes, "sent-amount");
    let i_cart = find_node_idx(nodes, "cart-drops");
    let i_stripe = find_node_idx(nodes, "stripe-err");
    let i_stale = find_node_idx(nodes, "stale-fix");
    if nodes.len == 0 || i_coupon < 0 || i_sent < 0 || i_cart < 0 || i_stripe < 0 || i_stale < 0 {
        return;
    }
    if step == 0 {
        nodes[i_stripe].status = CauseStatus.Checking;
    } else if step == 1 {
        nodes[i_stripe].status = CauseStatus.RuledOut;
        nodes[i_stale].status = CauseStatus.Checking;
    } else if step == 2 {
        nodes[i_stripe].status = CauseStatus.RuledOut;
        nodes[i_stale].status = CauseStatus.RuledOut;
        nodes[i_coupon].status = CauseStatus.Checking;
        nodes[i_sent].status = CauseStatus.Checking;
    } else if step == 3 {
        nodes[i_stripe].status = CauseStatus.RuledOut;
        nodes[i_stale].status = CauseStatus.RuledOut;
        nodes[i_coupon].status = CauseStatus.Checking;
        nodes[i_sent].status = CauseStatus.Confirmed;
        nodes[i_cart].status = CauseStatus.Checking;
    } else {
        nodes[i_stripe].status = CauseStatus.RuledOut;
        nodes[i_stale].status = CauseStatus.RuledOut;
        nodes[i_sent].status = CauseStatus.Confirmed;
        nodes[i_cart].status = CauseStatus.Confirmed;
        nodes[i_coupon].status = CauseStatus.Confirmed;
        nodes[0].status = CauseStatus.Confirmed;
    }
}

// --- Generic Recursive Arena OR/AND Fault-Tree Evaluator & Layout Engine ---

fn has_any_child(nodes: const CauseNodeRecord[:], idx: i64) -> bool {
    var ci: i64 = 0;
    while ci < nodes.len {
        if nodes[ci].parent_idx == idx {
            return true;
        }
        ci += 1;
    }
    false
}

recursive fn evaluate_causal_path(nodes: const CauseNodeRecord[:], idx: i64) -> bool {
    if idx < 0 || idx >= nodes.len { return false; }
    var child_cnt: i64 = 0;
    var any_ok = false;
    var all_ok = true;
    var ci: i64 = 0;
    while ci < nodes.len {
        if nodes[ci].parent_idx == idx {
            child_cnt += 1;
            let ok = evaluate_causal_path(nodes, ci);
            if ok {
                any_ok = true;
            } else {
                all_ok = false;
            }
        }
        ci += 1;
    }
    if child_cnt == 0 {
        return nodes[idx].status == CauseStatus.Confirmed;
    }
    match nodes[idx].gate {
        Or => any_ok,
        And => all_ok,
    }
}

fn count_hypotheses(nodes: const CauseNodeRecord[:]) -> i64, i64, bool {
    var total: i64 = 0;
    var ruled: i64 = 0;
    var checking = false;
    var idx: i64 = 1;
    while idx < nodes.len {
        total += 1;
        if nodes[idx].status == CauseStatus.RuledOut {
            ruled += 1;
        }
        if nodes[idx].status == CauseStatus.Checking {
            checking = true;
        }
        idx += 1;
    }
    return total, ruled, checking;
}

recursive fn walk_leaf_status(nodes: const CauseNodeRecord[:], idx: i64, target: CauseStatus) -> i64 {
    var ci: i64 = 0;
    while ci < nodes.len {
        if nodes[ci].parent_idx == idx {
            let found = walk_leaf_status(nodes, ci, target);
            if found >= 0 {
                return found;
            }
        }
        ci += 1;
    }
    if !has_any_child(nodes, idx) && nodes[idx].status == target {
        return idx;
    }
    -1
}

fn find_active_focus_idx(nodes: const CauseNodeRecord[:]) -> i64 {
    if nodes.len == 0 { return -1; }
    let chk = walk_leaf_status(nodes, 0, CauseStatus.Checking);
    if chk >= 0 { return chk; }
    let cnf = walk_leaf_status(nodes, 0, CauseStatus.Confirmed);
    if cnf >= 0 { return cnf; }
    0
}

fn is_ancestor_or_self(nodes: const CauseNodeRecord[:], anc: i64, node_idx: i64) -> bool {
    var cur = node_idx;
    var hops: i64 = 0;
    while cur >= 0 && cur < nodes.len && hops < MAX_NODES {
        if cur == anc { return true; }
        cur = nodes[cur].parent_idx;
        hops += 1;
    }
    false
}

fn collect_cause_chain_mask(nodes: const CauseNodeRecord[:], target_idx: i64) -> bool[24] {
    var mask: bool[24] = [false; 24];
    if target_idx < 0 || target_idx >= nodes.len { return mask; }
    var idx: i64 = 0;
    while idx < nodes.len && idx < MAX_NODES {
        if is_ancestor_or_self(nodes, idx, target_idx) || is_ancestor_or_self(nodes, target_idx, idx) {
            mask[idx] = true;
        }
        idx += 1;
    }
    mask
}

recursive fn leaf_weight(nodes: const CauseNodeRecord[:], idx: i64) -> i64 {
    if idx < 0 || idx >= nodes.len { return 1; }
    var child_cnt: i64 = 0;
    var sum: i64 = 0;
    var ci: i64 = 0;
    while ci < nodes.len {
        if nodes[ci].parent_idx == idx {
            child_cnt += 1;
            sum += leaf_weight(nodes, ci);
        }
        ci += 1;
    }
    if child_cnt == 0 { 1 } else { max(1, sum) }
}

struct PlacedNode {
    node_idx: i64 = 0,
    is_top_failure: bool = false,
    on_causal_path: bool = false,
    depth: i64 = 0,
    x: f32 = 0.0,
    y: f32 = 0.0,
    w: f32 = 0.0,
    h: f32 = CARD_H,
}

struct PlacedLink {
    parent_idx: i64 = 0,
    child_idx: i64 = 0,
    px0: f32 = 0.0,
    py0: f32 = 0.0,
    px1: f32 = 0.0,
    py1: f32 = 0.0,
    status: CauseStatus = CauseStatus.Open,
    on_causal_path: bool = false,
}

struct PlacedGate {
    node_idx: i64 = 0,
    gate: CauseGate = CauseGate.Or,
    x: f32 = 0.0,
    y: f32 = 0.0,
    on_causal_path: bool = false,
}

struct FaultTreeLayout {
    nodes: PlacedNode[..24] = [],
    links: PlacedLink[..24] = [],
    gates: PlacedGate[..24] = [],
    max_y: f32 = CARD_H,
}

struct ChildPlacement {
    child_idx: i64 = 0,
    ccx: f32 = 0.0,
    ccy: f32 = 0.0,
    status: CauseStatus = CauseStatus.Open,
    ch_causal: bool = false,
}

recursive fn place_fault_subtree(
    nodes: const CauseNodeRecord[:],
    idx: i64,
    depth: i64,
    leaf_cursor: i64&,
    start_x: f32,
    hyp_w: f32,
    root_w: f32,
    parent_causal: bool,
    out: FaultTreeLayout&,
) -> f32, f32, bool {
    let own_causal = parent_causal && evaluate_causal_path(nodes, idx);
    let w = if depth == 0 { root_w } else { hyp_w };
    let y = depth * (CARD_H + LEVEL_GAP);
    if y + CARD_H > out.max_y {
        out.max_y = y + CARD_H;
    }

    var child_indices: i64[..24] = [];
    var ci: i64 = 0;
    while ci < nodes.len {
        if nodes[ci].parent_idx == idx {
            let next_len = child_indices.len + 1;
            child_indices.resize(next_len, 0);
            child_indices[next_len - 1] = ci;
        }
        ci += 1;
    }

    var cx_center: f32 = 0.0;
    if child_indices.len == 0 {
        let slot = leaf_cursor as f32;
        leaf_cursor += 1;
        cx_center = start_x + slot * (hyp_w + LEAF_GAP_X) + hyp_w * 0.5;
    } else {
        var child_centers: ChildPlacement[..24] = [];
        var ki: i64 = 0;
        while ki < child_indices.len {
            let cidx = child_indices[ki];
            let ccx, ccy, ch_causal = place_fault_subtree(
                nodes,
                cidx,
                depth + 1,
                leaf_cursor,
                start_x,
                hyp_w,
                root_w,
                own_causal,
                out,
            );
            let nl = child_centers.len + 1;
            child_centers.resize(nl, ChildPlacement {});
            child_centers[nl - 1] = ChildPlacement {
                child_idx: cidx,
                ccx: ccx,
                ccy: ccy,
                status: nodes[cidx].status,
                ch_causal: ch_causal,
            };
            ki += 1;
        }
        let first_x = child_centers[0].ccx;
        let last_x = child_centers[child_centers.len - 1].ccx;
        let my_cx = (first_x + last_x) * 0.5;
        let p_bot_y = y + CARD_H;

        var li: i64 = 0;
        while li < child_centers.len && out.links.len < MAX_NODES {
            let cp = child_centers[li];
            let nl = out.links.len + 1;
            out.links.resize(nl, PlacedLink {});
            out.links[nl - 1] = PlacedLink {
                parent_idx: idx,
                child_idx: cp.child_idx,
                px0: my_cx,
                py0: p_bot_y,
                px1: cp.ccx,
                py1: cp.ccy,
                status: cp.status,
                on_causal_path: own_causal && cp.ch_causal,
            };
            li += 1;
        }

        if child_indices.len > 1 && out.gates.len < MAX_NODES {
            let nl = out.gates.len + 1;
            out.gates.resize(nl, PlacedGate {});
            out.gates[nl - 1] = PlacedGate {
                node_idx: idx,
                gate: nodes[idx].gate,
                x: my_cx,
                y: y + CARD_H + LEVEL_GAP * 0.5,
                on_causal_path: own_causal,
            };
        }
        cx_center = my_cx;
    }

    if out.nodes.len < MAX_NODES {
        let nl = out.nodes.len + 1;
        out.nodes.resize(nl, PlacedNode {});
        out.nodes[nl - 1] = PlacedNode {
            node_idx: idx,
            is_top_failure: depth == 0,
            on_causal_path: own_causal,
            depth: depth,
            x: cx_center - w * 0.5,
            y: y,
            w: w,
            h: CARD_H,
        };
    }
    return cx_center, y, own_causal;
}

fn layout_fault_tree(nodes: const CauseNodeRecord[:], stage_w: f32) -> FaultTreeLayout {
    var out = FaultTreeLayout { max_y: CARD_H, .. };
    if nodes.len == 0 {
        return out;
    }
    let total_leaves = max(1, leaf_weight(nodes, 0)) as f32;
    let hyp_w = kui_ui::clampf((stage_w - LEAF_GAP_X * (total_leaves - 1.0)) / total_leaves, 132.0, 172.0);
    let root_w = min(212.0, stage_w);
    let total_span_w = total_leaves * hyp_w + max(0.0, total_leaves - 1.0) * LEAF_GAP_X;
    let start_x = max(0.0, (stage_w - total_span_w) * 0.5);

    let root_causal = evaluate_causal_path(nodes, 0);
    var cursor: i64 = 0;
    let _, _, _ = place_fault_subtree(
        nodes,
        0,
        0,
        cursor,
        start_x,
        hyp_w,
        root_w,
        root_causal,
        out,
    );
    out
}

// --- RootCauseTree Component State & Full Reusable Rust API ---

struct RootCauseTree {
    id: u8[..64] = [],
    title: u8[..96] = [],
    has_custom_failure: bool = false,
    custom_nodes: CauseNodeRecord[..24] = [],
    demo_step: i64 = 0,
    step_started: f64 = 0.0,
    live: bool = true,
    has_selected: bool = false,
    selected_id: u8[..48] = [],
    has_hovered: bool = false,
    hovered_id: u8[..48] = [],
    has_last_evidence: bool = false,
    last_evidence: CauseEvidence = CauseEvidence {},
    boot_at: f64 = 0.0,
    clock_initialized: bool = false,
    measured_width: f32 = 680.0,
    last_viewport_w: f32 = 0.0,
    has_toast: bool = false,
    toast_action: RootCauseAction = RootCauseAction.Fix,
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    events: RootCauseTreeEvent[..32] = [],
}

fn tree_new(id: const u8[:]) -> RootCauseTree {
    let now = kui_ui::now_secs();
    RootCauseTree {
        id: buf64(if id.len > 0 { id } else { "root-cause-tree" }),
        title: buf96("Root cause"),
        has_custom_failure: false,
        custom_nodes: [],
        demo_step: 0,
        step_started: now,
        live: true,
        has_selected: false,
        selected_id: [],
        has_hovered: false,
        hovered_id: [],
        has_last_evidence: false,
        last_evidence: CauseEvidence {},
        boot_at: now,
        clock_initialized: true,
        measured_width: 680.0,
        last_viewport_w: 0.0,
        has_toast: false,
        toast_action: RootCauseAction.Fix,
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        events: [],
    }
}

fn new(id: const u8[:]) -> RootCauseTree {
    tree_new(id)
}

fn with_title(m: RootCauseTree, title: const u8[:]) -> RootCauseTree {
    var out = m;
    out.title = buf96(title);
    out
}

fn with_failure(m: RootCauseTree, failure: CauseNode) -> RootCauseTree {
    var out = m;
    out.has_custom_failure = true;
    out.custom_nodes = unpack_cause_tree(failure);
    out.live = false;
    out
}

fn with_demo_step(m: RootCauseTree, step: i64) -> RootCauseTree {
    var out = m;
    out.demo_step = max(0, min(4, step));
    out
}

fn with_live(m: RootCauseTree, live: bool) -> RootCauseTree {
    var out = m;
    out.live = live;
    out.step_started = kui_ui::now_secs();
    out.clock_initialized = true;
    out
}

fn with_loading(m: RootCauseTree, loading: bool) -> RootCauseTree {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: RootCauseTree, empty: bool) -> RootCauseTree {
    var out = m;
    out.empty = empty;
    out
}

fn push_event(m: RootCauseTree&, ev: RootCauseTreeEvent) {
    if m.events.len >= MAX_EVENTS {
        var idx: i64 = 0;
        while idx + 1 < m.events.len {
            m.events[idx] = m.events[idx + 1];
            idx += 1;
        }
        m.events[m.events.len - 1] = ev;
        return;
    }
    let next_len = m.events.len + 1;
    m.events.resize(next_len, RootCauseTreeEvent.Reset);
    m.events[next_len - 1] = ev;
}

fn drain_events(m: RootCauseTree&) -> RootCauseTreeEvent[..32] {
    let out = m.events;
    m.events.resize(0);
    out
}

fn current_nodes(m: const RootCauseTree&) -> CauseNodeRecord[..24] {
    if m.has_custom_failure {
        return m.custom_nodes;
    }
    let tmpl = default_failure_template();
    var nodes = unpack_cause_tree(tmpl);
    apply_demo_step_arena(nodes, m.demo_step);
    nodes
}

fn current_failure(m: const RootCauseTree&) -> CauseNode {
    let nodes = current_nodes(m);
    pack_cause_tree(nodes)
}

fn is_root_cause_confirmed(m: const RootCauseTree&) -> bool {
    let nodes = current_nodes(m);
    if nodes.len == 0 { return false; }
    evaluate_causal_path(nodes, 0)
}

fn select_node(m: RootCauseTree&, id: const u8[:]) {
    if id.len == 0 {
        m.has_selected = false;
        m.selected_id.resize(0);
        return;
    }
    m.has_selected = true;
    m.selected_id = buf48(id);
    push_event(m, RootCauseTreeEvent.NodeSelected { node_id: buf48(id) });
}

fn clear_selection(m: RootCauseTree&) {
    select_node(m, "");
}

fn step_investigation(m: RootCauseTree&) {
    m.has_custom_failure = false;
    m.demo_step = (m.demo_step + 1) % 5;
    m.step_started = kui_ui::now_secs();
    m.clock_initialized = true;
    push_event(m, RootCauseTreeEvent.InvestigationStep { step: m.demo_step });
}

fn reset(m: RootCauseTree&) {
    m.demo_step = 0;
    m.has_selected = false;
    m.selected_id.resize(0);
    m.step_started = kui_ui::now_secs();
    m.clock_initialized = true;
    push_event(m, RootCauseTreeEvent.Reset);
}

fn trigger_action(m: RootCauseTree&, cause_id: const u8[:], action: RootCauseAction) {
    let now = kui_ui::now_secs();
    m.has_toast = true;
    m.toast_action = action;
    m.toast_timer = kui::ProToastTimer { started: now, paused: 0.0, hover_start: -1.0 };
    push_event(
        m,
        RootCauseTreeEvent.ActionTriggered {
            cause_id: buf48(cause_id),
            action: action,
        },
    );
}

// --- Brand / App Artwork & Icon Resolver (1:1 Rust `node_icon`) ---

fn resolve_brand_exact(lower: const u8[:]) -> kui::BrandMark, bool {
    if lower == "github" { return kui::BrandMark.GitHub, true; }
    if lower == "linear" { return kui::BrandMark.Linear, true; }
    if lower == "postgres" || lower == "postgresql" { return kui::BrandMark.Postgres, true; }
    if lower == "meet" || lower == "google meet" { return kui::BrandMark.Meet, true; }
    if lower == "zoom" { return kui::BrandMark.Zoom, true; }
    if lower == "notion" { return kui::BrandMark.Notion, true; }
    if lower == "vercel" { return kui::BrandMark.Vercel, true; }
    if lower == "supabase" { return kui::BrandMark.Supabase, true; }
    if lower == "raycast" { return kui::BrandMark.Raycast, true; }
    if lower == "jira" { return kui::BrandMark.Jira, true; }
    if lower == "aws" { return kui::BrandMark.Aws, true; }
    if lower == "retool" { return kui::BrandMark.Retool, true; }
    if lower == "intercom" { return kui::BrandMark.Intercom, true; }
    if lower == "zendesk" { return kui::BrandMark.Zendesk, true; }
    if lower == "claude" || lower == "anthropic" { return kui::BrandMark.Claude, true; }
    if lower == "openai" { return kui::BrandMark.OpenAi, true; }
    if lower == "gemini" { return kui::BrandMark.Gemini, true; }
    if lower == "mistral" { return kui::BrandMark.Mistral, true; }
    if lower == "deepseek" { return kui::BrandMark.DeepSeek, true; }
    if lower == "meta" { return kui::BrandMark.Meta, true; }
    if lower == "qwen" { return kui::BrandMark.Qwen, true; }
    if lower == "xai" || lower == "grok" { return kui::BrandMark.XAi, true; }
    if lower == "kense" { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn node_icon(ui: kui_ui::Ui&, key: const u8[:], side: f32, muted: bool, p: kui::ProPalette) -> kui_ui::El {
    let lower = ascii_lower_buf(key);
    if !muted {
        let art = kui::pro_app_artwork(key);
        if art.len > 0 {
            return kui_ui::svg_el(ui, art, side, 24.0, p.ink);
        }
        let bm, has_bm = resolve_brand_exact(lower);
        if has_bm {
            return kui::brand_mark_el(ui, bm, side, p.ink);
        }
    }
    let col = if muted { p.muted } else { p.ink };
    let ic = if lower == "terminal" || lower == "test" {
        kui::ProIcon.Terminal
    } else if lower == "database" || lower == "db" {
        kui::ProIcon.Database
    } else if lower == "stripe" {
        kui::ProIcon.CreditCard
    } else if lower == "github" {
        kui::ProIcon.GitBranch
    } else {
        kui::ProIcon.Code
    };
    kui::pro_icon(ui, ic, side, col)
}

// --- Custom Vector Canvas Helpers (`spinning_dot`, dashed rails, rounded `pro_connector_pulse`) ---

fn spinning_dot_el(
    ui: kui_ui::Ui&,
    side: f32,
    stroke: f32,
    color: kgpui::Hsla,
    elapsed_s: f32,
    spin: bool,
) -> kui_ui::El {
    let angle: f32 = if spin {
        (elapsed_s / 0.85) * TAU_F32
    } else {
        -FRAC_PI_2_F32
    };
    var dl = kui_ui::DrawList { .. };
    let c = side * 0.5;
    let r = (side - stroke) * 0.5;
    if r > 1.0 {
        var ring = kui_ui::PathBuilder { .. };
        ring.add_circle(c, c, r, 20);
        ring.stroke_into(dl, stroke, color.opacity(0.25), true);
        var arc = kui_ui::PathBuilder { .. };
        arc.add_arc(c, c, r, angle, angle + FRAC_PI_2_F32, 8);
        arc.stroke_into(dl, stroke, color, false);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices).flex_none()
}

fn paint_dashed_tree_link(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    color: kgpui::Hsla,
) {
    let ym = (y0 + y1) * 0.5;
    let ax_arr: f32[3] = [x0, x0, x1];
    let ay_arr: f32[3] = [y0, ym, ym];
    let bx_arr: f32[3] = [x0, x1, x1];
    let by_arr: f32[3] = [ym, ym, y1];
    var si: i64 = 0;
    while si < 3 {
        let ax = ax_arr[si];
        let ay = ay_arr[si];
        let bx = bx_arr[si];
        let by = by_arr[si];
        let dx = bx - ax;
        let dy = by - ay;
        let len = sqrt((dx * dx + dy * dy) as f64) as f32;
        if len >= 1.5 {
            let step: f32 = 6.5;
            let count = ceil((len / step) as f64) as i64;
            var di: i64 = 0;
            while di < count {
                let t0 = (di * step) / len;
                let t1 = min(1.0, (di * step + 2.8) / len);
                if t1 > t0 {
                    var pb = kui_ui::PathBuilder { .. };
                    pb.move_to(kui_ui::point(ax + dx * t0, ay + dy * t0));
                    pb.line_to(kui_ui::point(ax + dx * t1, ay + dy * t1));
                    pb.stroke_into(dl, 1.5, color, false);
                }
                di += 1;
            }
        }
        si += 1;
    }
}

// Exact 1:1 port of Rust `pro_connector_pulse` (`vertical_first = true`, rounded corners `r = 8.0`,
// trailing comet with caller-specified `pulse_color`). Delegates un-pulsed rails to `kui::pro_connector_pulse`.
fn paint_connector_pulse(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    prog_in: f32,
    stroke_w: f32,
) {
    if !has_pulse {
        kui::pro_connector_pulse(dl, x0, y0, x1, y1, -1.0, base_color, radius, stroke_w);
        return;
    }
    var pts: kgpui::Point[..64] = [];
    let ym = (y0 + y1) * 0.5;
    let dx = x1 - x0;
    let dy1 = ym - y0;
    let dy2 = y1 - ym;
    let r = max(0.0, min(radius, min(abs(dx) * 0.5, min(abs(dy1), abs(dy2)))));
    if r < 1.0 || abs(dx) < 1.0 {
        let steps: i64 = 40;
        var si: i64 = 0;
        while si <= steps {
            let t: f32 = (si as f32) / steps;
            let nl = pts.len + 1;
            pts.resize(nl, kgpui::Point { x: 0.0, y: 0.0 });
            pts[nl - 1] = kui_ui::point(x0 + dx * t, y0 + (y1 - y0) * t);
            si += 1;
        }
    } else {
        let sx: f32 = if dx >= 0.0 { 1.0 } else { -1.0 };
        let sy1: f32 = if dy1 >= 0.0 { 1.0 } else { -1.0 };
        let sy2: f32 = if dy2 >= 0.0 { 1.0 } else { -1.0 };
        let bx = x0;
        let by = ym - sy1 * r;
        let c1x = x0;
        let c1y = ym;
        let dxp = x0 + sx * r;
        let dyp = ym;
        let exp = x1 - sx * r;
        let eyp = ym;
        let c2x = x1;
        let c2y = ym;
        let fx = x1;
        let fy = ym + sy2 * r;

        pts.resize(2, kgpui::Point { x: 0.0, y: 0.0 });
        pts[0] = kui_ui::point(x0, y0);
        pts[1] = kui_ui::point(bx, by);
        var k1: i64 = 1;
        while k1 <= 8 {
            let u: f32 = k1 / 8.0;
            let inv = 1.0 - u;
            let nl = pts.len + 1;
            pts.resize(nl, kgpui::Point { x: 0.0, y: 0.0 });
            pts[nl - 1] = kui_ui::point(
                inv * inv * bx + 2.0 * inv * u * c1x + u * u * dxp,
                inv * inv * by + 2.0 * inv * u * c1y + u * u * dyp,
            );
            k1 += 1;
        }
        var k2: i64 = 1;
        while k2 <= 10 {
            let u: f32 = k2 / 10.0;
            let nl = pts.len + 1;
            pts.resize(nl, kgpui::Point { x: 0.0, y: 0.0 });
            pts[nl - 1] = kui_ui::point(dxp + (exp - dxp) * u, ym);
            k2 += 1;
        }
        var k3: i64 = 1;
        while k3 <= 8 {
            let u: f32 = k3 / 8.0;
            let inv = 1.0 - u;
            let nl = pts.len + 1;
            pts.resize(nl, kgpui::Point { x: 0.0, y: 0.0 });
            pts[nl - 1] = kui_ui::point(
                inv * inv * exp + 2.0 * inv * u * c2x + u * u * fx,
                inv * inv * eyp + 2.0 * inv * u * c2y + u * u * fy,
            );
            k3 += 1;
        }
        let nl = pts.len + 1;
        pts.resize(nl, kgpui::Point { x: 0.0, y: 0.0 });
        pts[nl - 1] = kui_ui::point(x1, y1);
    }

    if pts.len < 2 { return; }
    var base_pb = kui_ui::PathBuilder { .. };
    base_pb.move_to(pts[0]);
    var bi: i64 = 1;
    while bi < pts.len {
        base_pb.line_to(pts[bi]);
        bi += 1;
    }
    base_pb.stroke_into(dl, stroke_w, base_color, false);

    let prog = kui_ui::clamp01(prog_in);
    let total = (pts.len - 1) as f32;
    let head = prog * total;
    let span = max(3.0, total * 0.24);
    var seg = kui_ui::PathBuilder { .. };
    var pi: i64 = 0;
    while pi + 1 < pts.len {
        let mid = pi + 0.5;
        let dist = abs(mid - head);
        if dist <= span {
            let falloff = kui_ui::clamp01(1.0 - dist / span);
            let alpha = falloff * falloff;
            seg.reset();
            seg.move_to(pts[pi]);
            seg.line_to(pts[pi + 1]);
            seg.stroke_into(dl, stroke_w + 0.6 * alpha, pulse_color.opacity(alpha), false);
        }
        pi += 1;
    }
}

// --- Rolling Integer, Tactile Card & Compact Pro Button Helpers ---

fn rct_rolling_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let rounded = round(shown) as i64;
    var buf: u8[..48] = [];
    if prefix.len > 0 { buf.append(prefix); }
    format(buf, rounded);
    if suffix.len > 0 { buf.append(suffix); }
    var el = kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { el = el.font_medium(); }
    el
}

fn rct_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    selected: bool,
    full_width: bool,
    card_w: f32,
    card_h: f32,
    content: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let sel_t = kui::pro_spring_f32(ui, eid_key(eid, "sel"), if selected { 1.0 } else { 0.0 }, 0.20);
    let bg_mix = max(hov, sel_t * 0.65);
    let bdr_mix = max(hov, sel_t);
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, bg_mix);
    let face_bdr = kui::pro_mix_color(rest_border, hover_border, bdr_mix);
    let ix: f32 = if rm { 0.0 } else { min(1.8, max(0.0, card_w * 0.012 * down)) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, max(0.0, card_h * 0.024 * down)) };

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(selected)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);
    if full_width {
        wrap = wrap.w_full();
    } else {
        wrap = wrap.w(card_w).h(card_h).flex_none();
    }

    if face_bg.a > 0.001 || face_bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(max(2.0, radius - iy * 0.35))
            .bg(face_bg);
        if face_bdr.a > 0.001 {
            face = face.border_1().border_color(face_bdr);
        }
        wrap = wrap.child(face);
    }

    var body = kui_ui::div(ui)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * down })
        .w_full()
        .child(content);
    if !full_width {
        body = body.h_full();
    }
    wrap.child(body)
}

fn rct_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let bg_rest = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let bg_hov = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        Secondary => p.chip_hover,
        Ghost => p.hover,
        Danger => p.red.opacity(0.22),
        Subtle => p.hover,
    };
    let fg_c = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let bdr_c = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };
    let face_bg = kui::pro_mix_color(bg_rest, bg_hov, hov);
    let ix: f32 = if rm { 0.0 } else { 1.0 * down };
    let iy: f32 = if rm { 0.0 } else { 0.8 * down };

    var inner = kui_ui::div(ui)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * down })
        .h(28.0)
        .px_pad(9.0)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        inner = inner.child(kui::pro_icon(ui, icon, 13.0, fg_c));
    }
    inner = inner.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg_c)
            .whitespace_nowrap(),
    );

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .h(28.0)
        .flex_none()
        .relative()
        .rounded(7.0)
        .cursor_pointer()
        .focus_ring(p.focus);
    if face_bg.a > 0.001 || bdr_c.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(7.0)
            .bg(face_bg);
        if bdr_c.a > 0.001 {
            face = face.border_1().border_color(bdr_c);
        }
        wrap = wrap.child(face);
    }
    wrap.child(inner)
}

// --- Section Builders (Loading, Empty, Header, Hypothesis Card, Evidence Panel) ---

fn build_loading_skeleton(
    ui: kui_ui::Ui&,
    base: u64,
    stage_w: f32,
    elapsed_s: f32,
) -> kui_ui::El {
    let phase = frac_f32(elapsed_s * 0.9);
    let avail_w = min(MAX_TREE_W, max(240.0, stage_w));
    let mid_w = min(160.0, max(64.0, (avail_w - 28.0) / 3.0));
    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Root cause", "根因诊断树"))
        .busy(true)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(MAX_TREE_W)
                .flex_col()
                .gap(16.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(200.0, avail_w), 18.0, 6.0, phase))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .justify_center()
                        .child(kui::pro_skeleton_bar_shimmer(ui, min(204.0, avail_w), 84.0, 10.0, phase + 0.1)),
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .justify_center()
                        .gap(14.0)
                        .child(kui::pro_skeleton_bar_shimmer(ui, mid_w, 84.0, 10.0, phase + 0.2))
                        .child(kui::pro_skeleton_bar_shimmer(ui, mid_w, 84.0, 10.0, phase + 0.3))
                        .child(kui::pro_skeleton_bar_shimmer(ui, mid_w, 84.0, 10.0, phase + 0.4)),
                )
                .child(
                    kui::pro_skeleton_bar_shimmer(ui, min(660.0, avail_w), 96.0, 12.0, phase + 0.5)
                        .w_full(),
                ),
        )
}

fn build_empty_state(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Root cause", "根因诊断树"))
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(MAX_TREE_W)
                .rounded(12.0)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .py_pad(48.0)
                .px_pad(24.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(10.0)
                .child(
                    kui_ui::div(ui)
                        .size(40.0)
                        .rounded(10.0)
                        .bg(p.chip)
                        .border_1()
                        .border_color(p.line)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 18.0, p.muted)),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "No failed run to diagnose", "暂无需要诊断的失败运行"))
                        .text_size(14.0)
                        .font_medium()
                        .text_color(p.ink),
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .max_w(320.0)
                        .child(
                            kui_ui::text_el(
                                ui,
                                kui::tr(
                                    ui,
                                    "Pass a failure symptom and candidate hypotheses to trace the causal chain.",
                                    "传入顶层故障现象与候选假设树即可自动追踪根因链路。",
                                ),
                            )
                            .w_full()
                            .text_size(13.0)
                            .line_height(19.0)
                            .text_color(p.muted)
                            .text_center(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .pt(4.0)
                        .child(rct_btn(
                            ui,
                            restore_rct_eid(base),
                            kui::tr(ui, "Load sample diagnosis", "加载示例故障树"),
                            false,
                            kui::ProIcon.Refresh,
                            kui::ProBtnStyle.Secondary,
                            p,
                            rm,
                        )),
                ),
        )
}

fn build_header_bar(
    ui: kui_ui::Ui&,
    base: u64,
    title: const u8[:],
    total_hyp: i64,
    ruled_out: i64,
    any_checking: bool,
    root_found: bool,
    elapsed_s: f32,
    brand_bg: kgpui::Hsla,
    brand_fg: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    let hyp_sfx: const u8[:] = if zh { " 项假设 · " } else { " hypotheses · " };
    let ruled_pfx: const u8[:] = if zh { "已排除 " } else { "" };
    let ruled_sfx: const u8[:] = if zh { " 项" } else { " ruled out" };

    var right_cluster = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0);
    if any_checking {
        right_cluster = right_cluster.child(
            kui_ui::div(ui)
                .h(18.0)
                .pl(5.0)
                .pr(6.0)
                .rounded(4.0)
                .bg(brand_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(spinning_dot_el(ui, 9.5, 1.5, brand_fg, elapsed_s, !rm))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Investigating", "正在排查"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(brand_fg)
                        .whitespace_nowrap(),
                ),
        );
    } else if root_found {
        right_cluster = right_cluster.child(
            kui_ui::div(ui)
                .h(18.0)
                .px_pad(6.0)
                .rounded(4.0)
                .bg(brand_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui::pro_check_draw(ui, hdr_chk_eid(base), true, 12.0, false, brand_fg))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Root cause found", "已定位根因"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(brand_fg)
                        .whitespace_nowrap(),
                ),
        );
    }
    right_cluster = right_cluster.child(
        kui_ui::div(ui)
            .flex_row()
            .items_center()
            .flex_none()
            .child(rct_rolling_int_el(
                ui,
                hyp_cnt_eid(base),
                total_hyp,
                "",
                hyp_sfx,
                12.0,
                false,
                p.muted,
            ))
            .child(rct_rolling_int_el(
                ui,
                ruled_cnt_eid(base),
                ruled_out,
                ruled_pfx,
                ruled_sfx,
                12.0,
                false,
                p.muted,
            )),
    );

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(MAX_TREE_W)
                .pb(14.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .flex_none()
                        .child(kui::pro_svg(ui, FAULT_TREE_MARK_SVG, 16.0, 24.0, p.muted))
                        .child(
                            kui_ui::text_el(ui, localize_str(ui, title))
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.strong)
                                .whitespace_nowrap(),
                        ),
                )
                .child(right_cluster),
        )
}

fn build_hypothesis_card(
    ui: kui_ui::Ui&,
    base: u64,
    nodes: const CauseNodeRecord[:],
    pn: PlacedNode,
    active_idx: i64,
    root_found: bool,
    op: f32,
    full_width: bool,
    elapsed_s: f32,
    card_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    path_blue: kgpui::Hsla,
    brand_bg: kgpui::Hsla,
    brand_fg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let nd .= nodes[pn.node_idx];
    let is_sel = pn.node_idx == active_idx;
    let is_ruled = nd.status == CauseStatus.RuledOut;
    let is_checking = nd.status == CauseStatus.Checking;
    let is_leaf_root = !pn.is_top_failure
        && !has_any_child(nodes, pn.node_idx)
        && nd.status == CauseStatus.Confirmed;

    let border_c = if is_sel {
        path_blue.opacity(0.65)
    } else if pn.on_causal_path {
        path_blue.opacity(0.45)
    } else if is_leaf_root {
        p.red.opacity(0.45)
    } else {
        p.line
    };

    let title_str = localize_str(ui, nd.title);
    let extra_files = max(0, nd.files.len - 1);

    // Bottom status row
    var bottom_meta = kui_ui::div(ui)
        .h(18.0)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(5.0);

    if pn.is_top_failure {
        bottom_meta = bottom_meta.child(
            kui_ui::div(ui)
                .h(16.0)
                .px_pad(5.0)
                .rounded(4.0)
                .bg(p.red_soft)
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Failed", "失败"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.red_ink)
                        .whitespace_nowrap(),
                ),
        );
        if nd.has_detail && nd.detail.len > 0 {
            bottom_meta = bottom_meta.child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .child(
                        kui_ui::text_el(ui, localize_str(ui, nd.detail))
                            .text_size(11.0)
                            .text_color(p.muted)
                            .truncate(),
                    ),
            );
        } else {
            bottom_meta = bottom_meta.child(kui_ui::div(ui).flex_1().min_w_0());
        }
        if root_found {
            bottom_meta = bottom_meta.child(
                kui_ui::div(ui)
                    .h(16.0)
                    .px_pad(5.0)
                    .rounded(4.0)
                    .bg(brand_bg)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(3.0)
                    .child(kui::pro_check_draw(ui, rc_fnd_eid(base, nd.id), true, 12.0, false, brand_fg))
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Found", "已定位"))
                            .text_size(10.5)
                            .font_medium()
                            .text_color(brand_fg)
                            .whitespace_nowrap(),
                    ),
            );
        } else {
            bottom_meta = bottom_meta.child(
                kui_ui::text_el(ui, kui::tr(ui, "Investigating", "排查中"))
                    .text_size(11.0)
                    .text_color(p.muted)
                    .whitespace_nowrap()
                    .flex_none(),
            );
        }
    } else if is_leaf_root {
        bottom_meta = bottom_meta
            .child(kui::pro_check_draw(ui, rc_leaf_chk_eid(base, nd.id), true, 12.0, false, p.red_ink))
            .child(
                kui_ui::div(ui)
                    .h(16.0)
                    .px_pad(5.0)
                    .rounded(4.0)
                    .bg(p.red_soft)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Root cause", "根因确认"))
                            .text_size(10.5)
                            .font_medium()
                            .text_color(p.red_ink)
                            .whitespace_nowrap(),
                    ),
            );
    } else {
        match nd.status {
            Checking => {
                bottom_meta = bottom_meta
                    .child(spinning_dot_el(ui, 10.0, 1.5, brand_fg, elapsed_s, !rm))
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Checking", "验证中"))
                            .text_size(11.0)
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    );
            },
            RuledOut => {
                bottom_meta = bottom_meta
                    .child(kui::pro_svg(ui, RULED_OUT_SVG, 10.0, 24.0, p.muted))
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Ruled out", "已排除"))
                            .text_size(11.0)
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    );
            },
            Confirmed => {
                bottom_meta = bottom_meta
                    .child(kui::pro_check_draw(ui, rc_chk_eid(base, nd.id), true, 12.0, false, brand_fg))
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Confirmed", "已证实"))
                            .text_size(11.0)
                            .text_color(brand_fg)
                            .whitespace_nowrap(),
                    );
            },
            Open => {
                bottom_meta = bottom_meta
                    .child(kui::pro_svg(ui, HOLLOW_RING_SVG, 10.0, 24.0, p.faint))
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Not checked", "待验证"))
                            .text_size(11.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    );
            },
        }
    }

    // File row
    var file_row = kui_ui::div(ui)
        .h(18.0)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(4.0);
    if nd.files.len > 0 {
        let fname = basename_slice(nd.files[0]);
        file_row = file_row.child(
            kui_ui::div(ui)
                .h(18.0)
                .pl(5.0)
                .pr(6.0)
                .rounded(5.0)
                .bg(fill_bg)
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui::pro_svg(ui, FILE_CHIP_SVG, 11.0, 24.0, p.muted))
                .child(
                    kui_ui::text_el(ui, fname)
                        .text_size(11.0)
                        .text_color(p.text)
                        .truncate(),
                ),
        );
    }
    if extra_files > 0 {
        var extra_buf: u8[..16] = [];
        format(extra_buf, "+ ", extra_files);
        file_row = file_row.child(
            kui_ui::text_el(ui, extra_buf)
                .flex_none()
                .text_size(11.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    }

    // Header row (18x18 icon tile + title or shimmer title)
    let title_el = if is_checking {
        kui::pro_shimmer_text(ui, rc_shim_eid(base, nd.id), title_str, p.ink, p.strong, 13.0, 18.0)
    } else {
        kui_ui::text_el(ui, title_str)
            .text_size(13.0)
            .line_height(18.0)
            .font_medium()
            .text_color(if is_ruled {
                p.muted
            } else if pn.is_top_failure {
                p.strong
            } else {
                p.ink
            })
            .truncate()
    };

    let head_row = kui_ui::div(ui)
        .h(18.0)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::div(ui)
                .size(18.0)
                .flex_none()
                .rounded(5.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .opacity(if is_ruled { 0.55 } else { 1.0 })
                .flex_row()
                .items_center()
                .justify_center()
                .child(node_icon(ui, nd.icon_key, 11.0, is_ruled, p)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .h(18.0)
                .overflow_hidden()
                .child(title_el),
        );

    var inner = kui_ui::div(ui)
        .p(10.0)
        .pb(9.0)
        .flex_col()
        .justify_between()
        .gap(6.0)
        .child(head_row)
        .child(file_row)
        .child(bottom_meta);
    if full_width {
        inner = inner.w_full();
    } else {
        inner = inner.w(pn.w).h(pn.h);
    }

    let rest_bg = if is_ruled { kgpui::transparent_black() } else { card_bg };
    let hover_bg = if is_ruled {
        p.hover
    } else {
        kui::pro_mix_color(card_bg, path_blue, if p.dark { 0.05 } else { 0.03 })
    };

    var card = rct_tactile(
        ui,
        rcnode_eid(base, nd.id),
        title_str,
        10.0,
        rest_bg,
        hover_bg,
        border_c,
        p.line_strong,
        is_sel,
        full_width,
        pn.w,
        pn.h,
        inner,
        p,
        rm,
    )
    .opacity(op);
    if !is_ruled && !p.dark {
        card = card.shadow(rct_shadow_xs());
    }
    card
}

fn build_evidence_block(
    ui: kui_ui::Ui&,
    ev: const CauseEvidence&,
    well_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El, i64 {
    var lines_box = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_col()
        .gap(1.0);
    var line_cnt: i64 = 0;
    var start: i64 = 0;
    let total = ev.content.len;
    while start <= total {
        var end = start;
        while end < total && ev.content[end] != '\n' {
            end += 1;
        }
        let line = ev.content[start..end];
        if start < total || line_cnt == 0 {
            line_cnt += 1;
            let is_add = line.len > 0 && line[0] == '+';
            let is_del = line.len > 0 && line[0] == '-';
            let l_bg = if is_add {
                p.green_soft
            } else if is_del {
                p.red_soft
            } else {
                kgpui::transparent_black()
            };
            let l_fg = if is_add {
                p.green_ink
            } else if is_del {
                p.red_ink
            } else {
                p.ink
            };
            lines_box = lines_box.child(
                kui_ui::div(ui)
                    .w_full()
                    .min_w_0()
                    .px_pad(6.0)
                    .py_pad(1.0)
                    .rounded(4.0)
                    .bg(l_bg)
                    .child(
                        kui_ui::text_el(ui, line)
                            .w_full()
                            .min_w_0()
                            .font_mono()
                            .text_size(11.5)
                            .line_height(17.0)
                            .text_color(l_fg),
                    ),
            );
        }
        if end >= total { break; }
        start = end + 1;
    }

    let kind_up = ascii_upper_buf(ev.kind);
    var ev_hdr = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .px_pad(4.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(6.0)
        .child(
            kui_ui::text_el(ui, kind_up)
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    if ev.has_source && ev.source.len > 0 {
        ev_hdr = ev_hdr.child(
            kui_ui::text_el(ui, ev.source)
                .font_mono()
                .text_size(10.5)
                .font_medium()
                .text_color(p.faint),
        );
    }

    let ev_box = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .p(8.0)
        .rounded(8.0)
        .bg(well_bg)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(5.0)
        .child(ev_hdr)
        .child(lines_box);
    return ev_box, max(1, line_cnt);
}

fn build_evidence_card(
    ui: kui_ui::Ui&,
    m: RootCauseTree&,
    base: u64,
    nodes: const CauseNodeRecord[:],
    active_idx: i64,
    root_found: bool,
    card_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let idx = if active_idx >= 0 && active_idx < nodes.len { active_idx } else { 0 };
    let insp .= nodes[idx];
    let is_root = idx == 0;
    let is_leaf_root = !is_root && !has_any_child(nodes, idx) && insp.status == CauseStatus.Confirmed;

    let ev_status_txt: const u8[:] = if is_root {
        if root_found {
            kui::tr(ui, "Root cause confirmed", "已确认根因链路")
        } else {
            kui::tr(ui, "Top failure symptom", "顶层故障现象")
        }
    } else if is_leaf_root {
        kui::tr(ui, "Root cause", "已确认根因")
    } else {
        match insp.status {
            Checking => kui::tr(ui, "Checking", "正在验证"),
            RuledOut => kui::tr(ui, "Ruled out", "已排除"),
            Confirmed => kui::tr(ui, "Confirmed", "已证实"),
            Open => kui::tr(ui, "Not checked yet", "尚未验证"),
        }
    };

    let verdict_line: const u8[:] = if insp.status == CauseStatus.Checking {
        kui::tr(ui, "Checking this hypothesis now…", "正在采集日志与代码证据验证该假设…")
    } else if insp.status == CauseStatus.Open && !is_root {
        kui::tr(ui, "Queued for verification.", "排队等待验证。")
    } else {
        insp.verdict
    };

    // Monospace file chips (ALL files on inspected node)
    var file_chips = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(6.0);
    var fi: i64 = 0;
    while fi < insp.files.len {
        file_chips = file_chips.child(
            kui_ui::div(ui)
                .h(20.0)
                .pl(6.0)
                .pr(7.0)
                .rounded(5.0)
                .bg(fill_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::pro_svg(ui, FILE_CHIP_SVG, 11.0, 24.0, p.muted))
                .child(
                    kui_ui::text_el(ui, insp.files[fi])
                        .font_mono()
                        .text_size(11.0)
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );
        fi += 1;
    }

    // Animated `pro_fold` for evidence block (keeps `last_evidence` alive during exit glide)
    let ev_open = insp.status != CauseStatus.Open && insp.has_evidence;
    if ev_open {
        m.has_last_evidence = true;
        m.last_evidence = insp.evidence;
    }
    let has_shown_ev = ev_open || m.has_last_evidence;
    let fold_amt = kui::pro_phase(ui, ev_fold_phase_eid(base), ev_open, 0.24, 0.20);

    let title_str = localize_str(ui, insp.title);

    var panel = kui_ui::div(ui)
        .id_u64(ev_panel_eid(base))
        .role(kgpui::Role.Status)
        .aria_label(title_str)
        .w_full()
        .p(14.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(rct_card_shadow(p.dark))
        .flex_col()
        .gap(9.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .min_w_0()
                        .child(
                            kui_ui::div(ui)
                                .size(20.0)
                                .rounded(5.0)
                                .bg(card_bg)
                                .border_1()
                                .border_color(p.line)
                                .flex_none()
                                .flex_row()
                                .items_center()
                                .justify_center()
                                .child(node_icon(ui, insp.icon_key, 11.5, false, p)),
                        )
                        .child(
                            kui_ui::text_el(ui, title_str)
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.strong),
                        ),
                )
                .child(kui::pro_swap_label(
                    ui,
                    ev_st_lbl_eid(base),
                    ev_status_txt,
                    12.0,
                    if is_leaf_root { p.red_ink } else { p.muted },
                    is_leaf_root,
                )),
        )
        .child(
            kui_ui::text_el(ui, verdict_line)
                .w_full()
                .min_w_0()
                .text_size(12.5)
                .line_height(18.0)
                .text_color(if insp.status == CauseStatus.Checking { p.muted } else { p.text }),
        );

    if insp.files.len > 0 {
        panel = panel.child(file_chips);
    }

    if has_shown_ev && (ev_open || fold_amt > 0.005) {
        let shown_ev = if ev_open { insp.evidence } else { m.last_evidence };
        let ev_box, line_cnt = build_evidence_block(ui, shown_ev, well_bg, p);
        let est_h = 34.0 + line_cnt * 18.0;
        panel = panel.child(kui::pro_fold(ui, ev_fold_eid(base), fold_amt, est_h, ev_box));
    }

    // Bottom action row
    let left_actions = if !m.has_custom_failure {
        kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(6.0)
            .child(rct_btn(
                ui,
                step_btn_eid(base),
                kui::tr(ui, "Step check", "单步验证"),
                true,
                kui::ProIcon.ArrowRight,
                kui::ProBtnStyle.Secondary,
                p,
                rm,
            ))
            .child(rct_btn(
                ui,
                live_btn_eid(base),
                if m.live { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Auto", "自动排查") },
                true,
                if m.live { kui::ProIcon.Pause } else { kui::ProIcon.Play },
                kui::ProBtnStyle.Ghost,
                p,
                rm,
            ))
    } else {
        kui_ui::div(ui)
    };

    var act_row = kui_ui::div(ui)
        .w_full()
        .pt(2.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(left_actions);

    if is_leaf_root {
        act_row = act_row.child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(6.0)
                .child(rct_btn(
                    ui,
                    retry_btn_eid(base),
                    kui::tr(ui, "Retry from here", "从此处重试"),
                    true,
                    kui::ProIcon.Refresh,
                    kui::ProBtnStyle.Secondary,
                    p,
                    rm,
                ))
                .child(rct_btn(
                    ui,
                    fix_btn_eid(base),
                    kui::tr(ui, "Fix it", "自动修复"),
                    true,
                    kui::ProIcon.Sparkles,
                    kui::ProBtnStyle.Primary,
                    p,
                    rm,
                )),
        );
    }

    panel = panel.child(act_row);

    let vtx_key = ((kui_ui::eid_hash(insp.id) & 0x0000FFFFFFFFFFFF) as i64) * 8 + status_code(insp.status);
    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(MAX_TREE_W)
                .flex_col()
                .child(kui::pro_view_transition(ui, ev_vtx_eid(base), vtx_key, panel)),
        )
}

// --- Main Render Entry Point (`RootCauseTree::render`) ---

fn render(m: RootCauseTree&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = root_eid(m.id);
    let now = kui_ui::now_secs();
    if !m.clock_initialized {
        m.clock_initialized = true;
        m.boot_at = now;
        m.step_started = now;
    }
    let elapsed_s: f32 = max(0.0, (now - m.boot_at) as f32);

    // 1. Responsive width measurement sensor (`narrow < 580` switches cleanly to indented list)
    let same_vp = m.last_viewport_w > 0.5 && abs(m.last_viewport_w - ui.viewport_w) < 0.5;
    m.last_viewport_w = ui.viewport_w;
    let meas_w = ui.bounds_of(base).size.width;
    let next_w: f32 = if same_vp && meas_w > 1.0 {
        meas_w
    } else if ui.viewport_w > 1.0 {
        ui.viewport_w
    } else {
        m.measured_width
    };
    if abs(next_w - m.measured_width) > 1.0 {
        m.measured_width = next_w;
        ui.request_animation_frame();
    }
    let stage_w = max(320.0, m.measured_width);
    let narrow = stage_w < NARROW_BREAKPOINT;

    // 2. Loading skeleton state
    if m.loading {
        if !rm {
            ui.request_animation_frame();
        }
        return build_loading_skeleton(ui, base, stage_w, elapsed_s);
    }

    // 3. Empty state + interactive "Load sample diagnosis" CTA
    if m.empty || (m.has_custom_failure && m.custom_nodes.len == 0) {
        if ui.was_clicked(restore_rct_eid(base)) {
            m.empty = false;
            if m.has_custom_failure && m.custom_nodes.len == 0 {
                m.has_custom_failure = false;
            }
            reset(m);
        } else {
            return build_empty_state(ui, base, p, rm);
        }
    }

    // 4. Process pointer clicks & Escape key before deriving frame layout
    let pre_nodes = current_nodes(m);
    let pre_active_idx: i64 = if m.has_selected {
        let f = find_node_idx(pre_nodes, m.selected_id);
        if f >= 0 { f } else { find_active_focus_idx(pre_nodes) }
    } else {
        find_active_focus_idx(pre_nodes)
    };

    var handled_click = false;
    var ni: i64 = 0;
    while ni < pre_nodes.len {
        let nid = pre_nodes[ni].id;
        if ui.was_clicked(rcnode_eid(base, nid)) {
            handled_click = true;
            // Clicking a node (including an already selected node) keeps it selected until Escape / Step / Auto.
            select_node(m, nid);
            break;
        }
        ni += 1;
    }

    if !handled_click && ui.was_clicked(step_btn_eid(base)) {
        handled_click = true;
        m.live = false;
        m.has_selected = false;
        m.selected_id.resize(0);
        step_investigation(m);
    }

    if !handled_click && ui.was_clicked(live_btn_eid(base)) {
        handled_click = true;
        m.live = !m.live;
        m.has_selected = false;
        m.selected_id.resize(0);
        m.step_started = now;
    }

    if !handled_click && ui.was_clicked(retry_btn_eid(base)) {
        handled_click = true;
        let cid: const u8[:] = if pre_active_idx >= 0 && pre_active_idx < pre_nodes.len {
            pre_nodes[pre_active_idx].id
        } else {
            ""
        };
        trigger_action(m, cid, RootCauseAction.Retry);
    }

    if !handled_click && ui.was_clicked(fix_btn_eid(base)) {
        handled_click = true;
        let cid: const u8[:] = if pre_active_idx >= 0 && pre_active_idx < pre_nodes.len {
            pre_nodes[pre_active_idx].id
        } else {
            ""
        };
        trigger_action(m, cid, RootCauseAction.Fix);
    }

    // Escape clears explicit node selection (1:1 Rust L1940-1944)
    if !handled_click && m.has_selected && (ui.key_pressed_named("Escape") || ui.key_pressed_named("escape")) {
        clear_selection(m);
    }

    // 5. Auto-advance demo steps smoothly when live (pausing longer on step 4)
    if m.live && !rm && !m.has_custom_failure && !m.has_selected {
        let hold: f64 = if m.demo_step == 4 { 4.2 } else { 2.1 };
        if now - m.step_started >= hold {
            step_investigation(m);
        }
        ui.request_animation_frame();
    }

    // 6. Resolve current tree, counts, causal evaluation & hover/selection spotlight
    let nodes = current_nodes(m);
    let total_hyp, ruled_out, any_checking = count_hypotheses(nodes);
    let root_found = if nodes.len > 0 { evaluate_causal_path(nodes, 0) } else { false };

    if (any_checking || root_found) && !rm {
        ui.request_animation_frame();
    }

    let has_pulse_clock = !rm;
    let pulse_t = kui_ui::clamp01(frac_f32(elapsed_s / 1.35));

    // Sync real hovered node
    m.has_hovered = false;
    m.hovered_id.resize(0);
    var hi: i64 = 0;
    while hi < nodes.len {
        if ui.is_hovered(rcnode_eid(base, nodes[hi].id)) {
            m.has_hovered = true;
            m.hovered_id = nodes[hi].id;
            break;
        }
        hi += 1;
    }

    let active_idx: i64 = if m.has_selected {
        let f = find_node_idx(nodes, m.selected_id);
        if f >= 0 { f } else { find_active_focus_idx(nodes) }
    } else {
        find_active_focus_idx(nodes)
    };

    let spotlight_idx: i64 = if m.has_hovered {
        find_node_idx(nodes, m.hovered_id)
    } else if m.has_selected {
        find_node_idx(nodes, m.selected_id)
    } else {
        -1
    };
    let has_spotlight = spotlight_idx >= 0;
    let chain_mask = collect_cause_chain_mask(nodes, spotlight_idx);

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.05) };
    let well_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.035) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.025) };
    let rail_col = if p.dark { kui_ui::rgb(0x3a3a3f) } else { kui_ui::rgb(0xd9d9dc) };
    let path_blue = if p.dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0190fe) };
    let brand_bg = if p.dark { kui_ui::rgba(0x0077ff3a) } else { kui_ui::rgba(0x008ff519) };
    let brand_fg = if p.dark { kui_ui::rgb(0x70b8ff) } else { kui_ui::rgb(0x006dcb) };

    // 7. Header bar
    let head_bar = build_header_bar(
        ui,
        base,
        m.title,
        total_hyp,
        ruled_out,
        any_checking,
        root_found,
        elapsed_s,
        brand_bg,
        brand_fg,
        p,
        zh,
        rm,
    );

    // 8. Layout fault tree & compute spotlight springs (`rc-op`, `rc-lk`, `rc-lks`, `rc-gt`)
    let eff_tree_w = min(stage_w, MAX_TREE_W);
    let layout = layout_fault_tree(nodes, eff_tree_w);

    var node_opacities: f32[24] = [1.0; 24];
    var pi: i64 = 0;
    while pi < layout.nodes.len {
        let pn = layout.nodes[pi];
        let nidx = pn.node_idx;
        let is_ruled = nodes[nidx].status == CauseStatus.RuledOut;
        let is_sel = nidx == active_idx;
        let target_op: f32 = if has_spotlight {
            if chain_mask[nidx] {
                1.0
            } else if is_ruled {
                0.28
            } else {
                0.34
            }
        } else if is_ruled && !is_sel {
            0.58
        } else {
            1.0
        };
        node_opacities[nidx] = kui::pro_spring_f32(ui, rc_op_eid(base, nodes[nidx].id), target_op, 0.22);
        pi += 1;
    }

    var link_vis: f32[24] = [1.0; 24];
    var link_spt: f32[24] = [0.0; 24];
    var li: i64 = 0;
    while li < layout.links.len {
        let lk = layout.links[li];
        let on_chain = has_spotlight && chain_mask[lk.parent_idx] && chain_mask[lk.child_idx];
        let target_vis: f32 = if has_spotlight {
            if on_chain { 1.0 } else { 0.28 }
        } else {
            1.0
        };
        let target_spt: f32 = if on_chain { 1.0 } else { 0.0 };
        let pid = nodes[lk.parent_idx].id;
        let cid = nodes[lk.child_idx].id;
        link_vis[li] = kui::pro_spring_f32(ui, rc_lk_eid(base, pid, cid), target_vis, 0.22);
        link_spt[li] = kui::pro_spring_f32(ui, rc_lks_eid(base, pid, cid), target_spt, 0.20);
        li += 1;
    }

    var gate_ops: f32[24] = [1.0; 24];
    var gi: i64 = 0;
    while gi < layout.gates.len {
        let g = layout.gates[gi];
        let target_op: f32 = if has_spotlight {
            if chain_mask[g.node_idx] { 1.0 } else { 0.32 }
        } else {
            1.0
        };
        gate_ops[gi] = kui::pro_spring_f32(ui, rc_gt_eid(base, nodes[g.node_idx].id), target_op, 0.22);
        gi += 1;
    }

    // 9. Build Tree Stage (narrow < 580 indented list vs desktop 2D fault tree canvas + gates + cards)
    let tree_el = if narrow {
        // Sort by (y, x) matching Rust L1507-1508
        var ord: i64[..24] = [];
        ord.resize(layout.nodes.len, 0);
        var oi: i64 = 0;
        while oi < layout.nodes.len {
            ord[oi] = oi;
            oi += 1;
        }
        var si: i64 = 1;
        while si < ord.len {
            let key_idx = ord[si];
            let ky = layout.nodes[key_idx].y;
            let kx = layout.nodes[key_idx].x;
            var sj = si - 1;
            while sj >= 0 {
                let cmp_idx = ord[sj];
                let cy = layout.nodes[cmp_idx].y;
                let cx = layout.nodes[cmp_idx].x;
                if cy > ky || (cy == ky && cx > kx) {
                    ord[sj + 1] = ord[sj];
                    sj -= 1;
                } else {
                    break;
                }
            }
            ord[sj + 1] = key_idx;
            si += 1;
        }

        var list = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(6.0);
        var ri: i64 = 0;
        while ri < ord.len {
            let pn = layout.nodes[ord[ri]];
            let indent: f32 = min(48.0, pn.depth * 16.0);
            list = list.child(
                kui_ui::div(ui)
                    .w_full()
                    .pl(indent)
                    .child(build_hypothesis_card(
                        ui,
                        base,
                        nodes,
                        pn,
                        active_idx,
                        root_found,
                        node_opacities[pn.node_idx],
                        true,
                        elapsed_s,
                        card_bg,
                        fill_bg,
                        path_blue,
                        brand_bg,
                        brand_fg,
                        p,
                        rm,
                    )),
            );
            ri += 1;
        }
        list
    } else {
        var lk_dl = kui_ui::DrawList { .. };
        var ei: i64 = 0;
        while ei < layout.links.len {
            let lk = layout.links[ei];
            let vis = link_vis[ei];
            let spt = link_spt[ei];
            if lk.status == CauseStatus.RuledOut {
                paint_dashed_tree_link(lk_dl, lk.px0, lk.py0, lk.px1, lk.py1, rail_col.opacity(vis));
            } else if lk.on_causal_path {
                // Confirmed causal path pulses upward from confirmed child -> parent!
                paint_connector_pulse(
                    lk_dl,
                    lk.px1,
                    lk.py1,
                    lk.px0,
                    lk.py0,
                    8.0,
                    path_blue.opacity(vis),
                    kui_ui::rgb(0xb9e0ff),
                    has_pulse_clock,
                    pulse_t,
                    1.85 + 0.35 * spt,
                );
            } else {
                let base_c = kui::pro_mix_color(rail_col, path_blue, 0.65 * spt).opacity(vis);
                paint_connector_pulse(
                    lk_dl,
                    lk.px0,
                    lk.py0,
                    lk.px1,
                    lk.py1,
                    8.0,
                    base_c,
                    path_blue.opacity(vis),
                    has_pulse_clock && spt > 0.45,
                    pulse_t,
                    1.5 + 0.35 * spt,
                );
            }
            ei += 1;
        }

        var stage = kui_ui::div(ui)
            .w(eff_tree_w)
            .h(layout.max_y)
            .relative()
            .flex_none()
            .child(
                kui_ui::canvas_el(ui, eff_tree_w, layout.max_y, lk_dl.vertices)
                    .absolute()
                    .inset_0(),
            );

        var g_i: i64 = 0;
        while g_i < layout.gates.len {
            let g = layout.gates[g_i];
            let g_txt: const u8[:] = match g.gate {
                Or => "OR",
                And => "AND",
            };
            let gw: f32 = match g.gate {
                Or => 26.0,
                And => 34.0,
            };
            stage = stage.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(g.x - gw * 0.5)
                    .top(g.y - 8.0)
                    .w(gw)
                    .h(16.0)
                    .rounded(4.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(if g.on_causal_path { path_blue.opacity(0.55) } else { p.line_strong })
                    .opacity(gate_ops[g_i])
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, g_txt)
                            .text_size(9.5)
                            .font_semibold()
                            .text_color(if g.on_causal_path { brand_fg } else { p.muted })
                            .whitespace_nowrap(),
                    ),
            );
            g_i += 1;
        }

        var c_i: i64 = 0;
        while c_i < layout.nodes.len {
            let pn = layout.nodes[c_i];
            stage = stage.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(pn.x)
                    .top(pn.y)
                    .child(build_hypothesis_card(
                        ui,
                        base,
                        nodes,
                        pn,
                        active_idx,
                        root_found,
                        node_opacities[pn.node_idx],
                        false,
                        elapsed_s,
                        card_bg,
                        fill_bg,
                        path_blue,
                        brand_bg,
                        brand_fg,
                        p,
                        rm,
                    )),
            );
            c_i += 1;
        }

        kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .overflow_hidden()
            .flex_row()
            .justify_center()
            .child(stage)
    };

    // 10. Bottom Evidence & Action Inspector Card
    let evidence_card = build_evidence_card(
        ui,
        m,
        base,
        nodes,
        active_idx,
        root_found,
        card_bg,
        fill_bg,
        well_bg,
        p,
        rm,
    );

    // 11. Assemble Root Group + Overlay Timed Toast (`pro_timed_toast`, expires cleanly even under `rm`)
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(localize_str(ui, m.title))
        .w_full()
        .min_w_0()
        .relative()
        .flex_col()
        .gap(16.0)
        .child(head_bar)
        .child(tree_el)
        .child(evidence_card);

    if m.has_toast {
        let toast_msg: const u8[:] = match m.toast_action {
            Fix => kui::tr(ui, "Queued patch for root cause", "已为该根因生成修复补丁任务"),
            Retry => kui::tr(ui, "Re-running verification from node", "正在从该节点重新运行验证"),
        };
        let toast_el = kui::pro_timed_toast(ui, toast_eid(base), m.toast_timer, toast_msg);
        let eff_now = if m.toast_timer.hover_start >= 0.0 {
            m.toast_timer.hover_start
        } else {
            kui_ui::now_secs()
        };
        if (eff_now - m.toast_timer.started - m.toast_timer.paused) >= 2.60 {
            m.has_toast = false;
        } else {
            root = root.child(
                toast_el
                    .overlay()
                    .max_w(max(160.0, min(MAX_TREE_W, stage_w) - 32.0)),
            );
        }
    }

    root
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, m: RootCauseTree&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: RootCauseTree[16] = [RootCauseTree {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("root-cause-tree"); }
    var out: u8[..48] = [];
    format(out, "root-cause-tree-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = tree_new(sid);
    }
    inst.render(ui)
}

// Backwards-compatible functional entry point.
fn render_root_cause_tree(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        inst = tree_new(id_name);
    }
    inst.render(ui)
}
