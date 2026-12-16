// DecisionTree — Interactive branching decision tree with real bounds-measured
// PathBuilder connectors (`root -> branch` and `branch -> leaf`), animated signal
// pulses, resting quiet dimming, Agent's pick blue glow, nested sub-choices,
// interactive flagged risk spans & spring popover notes, inline Editor `"Other…"`
// custom path, responsive `< 640px` stacked spine layout, loading/empty states,
// full keyboard navigation, ARIA semantics, and auto-expiring toast feedback.
//
// 1:1 source-accurate pure-K port of upstream KUI:
//   - registry/src/components/decision_tree.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1118-1128)

namespace kui_decision_tree;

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
import primitives.pro_icons;
import primitives.brand_mark;
import primitives.clipboard;
import primitives.editor;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const MAX_DECISIONS: i64 = 5;
const MAX_BRANCHES: i64 = 4;
const MAX_EFFECTS: i64 = 3;
const MAX_SUB_OPTIONS: i64 = 3;
const MAX_APPS: i64 = 3;
const MAX_EVENTS: i64 = 24;
const MAX_FLAGS_PER_DEC: i64 = 16;

let TREE_MARK_SVG: const u8[:] = "<circle cx=\"3.5\" cy=\"8\" r=\"2\" stroke=\"currentColor\" stroke-width=\"1.4\"></circle><circle cx=\"12.5\" cy=\"3.5\" r=\"2\" stroke=\"currentColor\" stroke-width=\"1.4\"></circle><circle cx=\"12.5\" cy=\"12.5\" r=\"2\" stroke=\"currentColor\" stroke-width=\"1.4\"></circle><path d=\"M5.5 8H7.5C8.3 8 8.5 7.6 8.5 6.8V5C8.5 4 9 3.5 10 3.5H10.5M8.5 8.2V11C8.5 12 9 12.5 10 12.5H10.5\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-width=\"1.4\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:decision_tree:slot0",  "demo:decision_tree:slot1",
    "demo:decision_tree:slot2",  "demo:decision_tree:slot3",
    "demo:decision_tree:slot4",  "demo:decision_tree:slot5",
    "demo:decision_tree:slot6",  "demo:decision_tree:slot7",
    "demo:decision_tree:slot8",  "demo:decision_tree:slot9",
    "demo:decision_tree:slot10", "demo:decision_tree:slot11",
    "demo:decision_tree:slot12", "demo:decision_tree:slot13",
    "demo:decision_tree:slot14", "demo:decision_tree:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in decision_tree.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "decision-tree" })
}

fn width_wrap_eid(base: u64) -> u64 { eid_key(base, "dt-width-wrap") }
fn stage_eid(base: u64) -> u64 { eid_key(base, "dt-stage") }
fn root_card_eid(base: u64) -> u64 { eid_key(base, "dt-root-card") }
fn risk_pill_eid(base: u64) -> u64 { eid_key(base, "dt-risk-pill") }
fn branches_col_eid(base: u64) -> u64 { eid_key(base, "dt-branches-col") }
fn prev_btn_eid(base: u64) -> u64 { eid_key(base, "dt-prev") }
fn next_btn_eid(base: u64) -> u64 { eid_key(base, "dt-next") }
fn advance_btn_eid(base: u64) -> u64 { eid_key(base, "dt-advance") }
fn other_adv_btn_eid(base: u64) -> u64 { eid_key(base, "dt-other-adv") }
fn replay_btn_eid(base: u64) -> u64 { eid_key(base, "dt-replay-all") }
fn all_chk_eid(base: u64) -> u64 { eid_key(base, "dt-all-chk") }
fn other_btn_eid(base: u64) -> u64 { eid_key(base, "dt-other-btn") }
fn other_box_eid(base: u64) -> u64 { eid_key(base, "dt-other-box") }
fn other_editor_eid(base: u64) -> u64 { eid_key(base, "dt-other-editor") }
fn other_confirm_eid(base: u64) -> u64 { eid_key(base, "dt-other-confirm") }
fn other_vtx_eid(base: u64) -> u64 { eid_key(base, "dt-other-vtx") }
fn other_conf_vtx_eid(base: u64) -> u64 { eid_key(base, "dt-other-conf-vtx") }
fn other_chk_eid(base: u64) -> u64 { eid_key(base, "dt-chk-other") }
fn flag_pop_eid(base: u64) -> u64 { eid_key(base, "dt-flag-pop") }
fn flag_banner_eid(base: u64) -> u64 { eid_key(base, "dt-flag-banner") }
fn step_tx_eid(base: u64) -> u64 { eid_key(base, "tree-step") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "dt-toast") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "dt-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "dt-empty") }

fn branch_row_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("dt-row-", bi))
}

fn branch_btn_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("dt-br-", bi))
}

fn leaf_box_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("dt-lf-", bi))
}

fn sub_btn_eid(base: u64, bi: i64, si: i64) -> u64 {
    eid_key(base, str("dt-sub-", bi, "-", si))
}

fn conf_vtx_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("dt-conf-vtx-", bi))
}

fn conf_chk_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("dt-chk-conf-", bi))
}

fn flag_span_eid(base: u64, key_suffix: const u8[:]) -> u64 {
    eid_key(base, str("flag-", key_suffix))
}

fn row_op_eid(base: u64, dec_id: const u8[:], ri: i64) -> u64 {
    eid_key(base, str("dt-row-op-", dec_id, "-", ri))
}

fn row_ht_eid(base: u64, dec_id: const u8[:], ri: i64) -> u64 {
    eid_key(base, str("dt-row-ht-", dec_id, "-", ri))
}

// --- UTF-8 Safe Bounded Buffers, String & Style Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf16(src: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    let n = utf8_clip(src, 16);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf32(src: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let n = utf8_clip(src, 32);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf40(src: const u8[:]) -> u8[..40] {
    var out: u8[..40] = [];
    let n = utf8_clip(src, 40);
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

fn buf80(src: const u8[:]) -> u8[..80] {
    var out: u8[..80] = [];
    let n = utf8_clip(src, 80);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf96(src: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let n = utf8_clip(src, 96);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf128(src: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = utf8_clip(src, 128);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn trim_ascii_ws(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    while lo < src.len && (src[lo] == ' ' || src[lo] == '\t' || src[lo] == '\n' || src[lo] == '\r') {
        lo += 1;
    }
    var hi = src.len;
    while hi > lo && (src[hi - 1] == ' ' || src[hi - 1] == '\t' || src[hi - 1] == '\n' || src[hi - 1] == '\r') {
        hi -= 1;
    }
    src[lo..hi]
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], cn: const u8[:]) -> const u8[:] {
    if zh { return cn; }
    en
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn el_border_l(el: kui_ui::El, w: f32) -> kui_ui::El {
    el.ui.nodes[el.idx].style.border_widths.left = w;
    el
}

fn el_self_start(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_self = kui_ui::Align.Start;
    el.ui.nodes[el.idx].style.has_align_self = true;
    el
}

fn dt_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn dt_pick_glow_shadow(p: kui::ProPalette) -> kgpui::BoxShadow {
    kui_ui::box_shadow(
        p.blue.opacity(if p.dark { 0.20 } else { 0.14 }),
        kui_ui::point(0.0, 0.0),
        14.0,
        0.0,
    )
}

// --- Public Data Types, Constructors & Builders (1:1 Rust Parity) ---

// Risk badge tier displayed above the root question card in `DecisionTree`.
enum DecisionTreeRisk {
    Low,
    Medium,
    High,
}

// Consequence line with optional flagged warning span and explanatory tooltip note.
struct BranchConsequence {
    text: u8[..96] = [],
    flagged: u8[..48] = [],
    has_flagged: bool = false,
    flag_note: u8[..128] = [],
    has_flag_note: bool = false,
    flag_source: u8[..32] = [],
    has_flag_source: bool = false,
}

// Create a plain consequence line (`BranchConsequence::plain`).
fn consequence_plain(text: const u8[:]) -> BranchConsequence {
    BranchConsequence {
        text: buf96(text),
        flagged: [],
        has_flagged: false,
        flag_note: [],
        has_flag_note: false,
        flag_source: [],
        has_flag_source: false,
    }
}

// Compatibility alias for `consequence_plain`.
fn cons_plain(text: const u8[:]) -> BranchConsequence {
    consequence_plain(text)
}

// Create a consequence line containing an amber-flagged warning span and explanation note (`BranchConsequence::flagged`).
fn consequence_flagged(prefix: const u8[:], flagged: const u8[:], note: const u8[:]) -> BranchConsequence {
    BranchConsequence {
        text: buf96(prefix),
        flagged: buf48(flagged),
        has_flagged: flagged.len > 0,
        flag_note: buf128(note),
        has_flag_note: note.len > 0,
        flag_source: [],
        has_flag_source: false,
    }
}

// Attach a source badge to a flagged consequence note (`BranchConsequence::with_source`).
fn with_source(cons: BranchConsequence, source: const u8[:]) -> BranchConsequence {
    var out = cons;
    out.flag_source = buf32(source);
    out.has_flag_source = source.len > 0;
    out
}

// Compatibility 4-arg flagged constructor with inline source.
fn cons_flagged(prefix: const u8[:], flagged: const u8[:], note: const u8[:], source: const u8[:]) -> BranchConsequence {
    let base_c = consequence_flagged(prefix, flagged, note);
    if source.len > 0 { return with_source(base_c, source); }
    base_c
}

// Nested follow-up sub-choice hanging off a primary `DecisionBranch`.
struct DecisionSubOption {
    label: u8[..48] = [],
    pick: bool = false,
    effect: BranchConsequence = BranchConsequence {},
    apps: u8[..16][..3] = [],
}

// Construct a `DecisionSubOption` (`DecisionSubOption::new`).
fn sub_option_new(label: const u8[:], effect: BranchConsequence) -> DecisionSubOption {
    DecisionSubOption {
        label: buf48(label),
        pick: false,
        effect: effect,
        apps: [],
    }
}

// Mark this sub-option as the agent's recommended sub-path (`DecisionSubOption::with_pick`).
fn with_pick(so: DecisionSubOption, pick: bool) -> DecisionSubOption {
    var out = so;
    out.pick = pick;
    out
}

// Attach app logos to a `DecisionSubOption` (`DecisionSubOption::with_apps`).
fn with_apps(so: DecisionSubOption, apps: const u8[:][:]) -> DecisionSubOption {
    var out = so;
    out.apps.resize(0);
    var idx: i64 = 0;
    while idx < apps.len && out.apps.len < MAX_APPS {
        if apps[idx].len > 0 {
            out.apps.push(buf16(apps[idx]));
        }
        idx += 1;
    }
    out
}

// Attach a single app logo to a `DecisionSubOption`.
fn with_app(so: DecisionSubOption, app: const u8[:]) -> DecisionSubOption {
    var out = so;
    if app.len > 0 && out.apps.len < MAX_APPS {
        out.apps.push(buf16(app));
    }
    out
}

// Compatibility helper for constructing a `DecisionSubOption` in one call.
fn sub_new(label: const u8[:], pick: bool, effect: BranchConsequence, a0: const u8[:], a1: const u8[:]) -> DecisionSubOption {
    var out = sub_option_new(label, effect).with_pick(pick);
    if a0.len > 0 { out = out.with_app(a0); }
    if a1.len > 0 { out = out.with_app(a1); }
    out
}

// Primary option branch in a `TreeDecision`.
struct DecisionBranch {
    label: u8[..48] = [],
    pick: bool = false,
    effects: BranchConsequence[..3] = [],
    sub_question: u8[..64] = [],
    has_sub: bool = false,
    sub_options: DecisionSubOption[..3] = [],
    apps: u8[..16][..3] = [],
}

// Construct a `DecisionBranch` with `label` (`DecisionBranch::new`).
fn branch_new(label: const u8[:]) -> DecisionBranch {
    DecisionBranch {
        label: buf48(label),
        pick: false,
        effects: [],
        sub_question: [],
        has_sub: false,
        sub_options: [],
        apps: [],
    }
}

// Mark this branch as `"Agent's pick"` (`DecisionBranch::with_pick`).
fn with_pick(br: DecisionBranch, pick: bool) -> DecisionBranch {
    var out = br;
    out.pick = pick;
    out
}

// Attach leaf consequence lines (`DecisionBranch::with_effects`).
fn with_effects(br: DecisionBranch, effects: const BranchConsequence[:]) -> DecisionBranch {
    var out = br;
    out.effects.resize(0);
    var idx: i64 = 0;
    while idx < effects.len && out.effects.len < MAX_EFFECTS {
        out.effects.push(effects[idx]);
        idx += 1;
    }
    out
}

// Append one consequence line to a `DecisionBranch`.
fn with_effect(br: DecisionBranch, effect: BranchConsequence) -> DecisionBranch {
    var out = br;
    if out.effects.len < MAX_EFFECTS {
        out.effects.push(effect);
    }
    out
}

// Attach a nested follow-up question and sub-choices (`DecisionBranch::with_sub_choices`).
fn with_sub_choices(br: DecisionBranch, question: const u8[:], sub_options: const DecisionSubOption[:]) -> DecisionBranch {
    var out = br;
    out.sub_question = buf64(question);
    out.has_sub = true;
    out.sub_options.resize(0);
    var idx: i64 = 0;
    while idx < sub_options.len && out.sub_options.len < MAX_SUB_OPTIONS {
        out.sub_options.push(sub_options[idx]);
        idx += 1;
    }
    out
}

// Attach app brand logos to the leaf card (`DecisionBranch::with_apps`).
fn with_apps(br: DecisionBranch, apps: const u8[:][:]) -> DecisionBranch {
    var out = br;
    out.apps.resize(0);
    var idx: i64 = 0;
    while idx < apps.len && out.apps.len < MAX_APPS {
        if apps[idx].len > 0 {
            out.apps.push(buf16(apps[idx]));
        }
        idx += 1;
    }
    out
}

// Append a single app brand logo to the leaf card.
fn with_app(br: DecisionBranch, app: const u8[:]) -> DecisionBranch {
    var out = br;
    if app.len > 0 && out.apps.len < MAX_APPS {
        out.apps.push(buf16(app));
    }
    out
}

// Compatibility helper for plain leaf branches.
fn branch_plain(
    label: const u8[:],
    pick: bool,
    e0: BranchConsequence,
    has_e1: bool,
    e1: BranchConsequence,
    a0: const u8[:],
    a1: const u8[:],
) -> DecisionBranch {
    var out = branch_new(label).with_pick(pick).with_effect(e0);
    if has_e1 { out = out.with_effect(e1); }
    if a0.len > 0 { out = out.with_app(a0); }
    if a1.len > 0 { out = out.with_app(a1); }
    out
}

// Compatibility helper for nested sub-option branches.
fn branch_with_subs(
    label: const u8[:],
    pick: bool,
    sub_q: const u8[:],
    s0: DecisionSubOption,
    s1: DecisionSubOption,
) -> DecisionBranch {
    var subs: DecisionSubOption[..3] = [];
    subs.push(s0);
    subs.push(s1);
    branch_new(label).with_pick(pick).with_sub_choices(sub_q, subs)
}

// Single branching decision scenario queued in `DecisionTree`.
struct TreeDecision {
    id: u8[..32] = [],
    agent: u8[..40] = [],
    model: u8[..32] = [],
    risk: DecisionTreeRisk = DecisionTreeRisk.High,
    question: u8[..128] = [],
    context: u8[..128] = [],
    has_context: bool = false,
    branches: DecisionBranch[..4] = [],
}

// Construct a `TreeDecision` (`TreeDecision::new`, defaults: model `"Opus 5.5"`, risk `High`, no context).
fn decision_new(id: const u8[:], agent: const u8[:], question: const u8[:]) -> TreeDecision {
    TreeDecision {
        id: buf32(id),
        agent: buf40(agent),
        model: buf32("Opus 5.5"),
        risk: DecisionTreeRisk.High,
        question: buf128(question),
        context: [],
        has_context: false,
        branches: [],
    }
}

// Set the model subtitle under the agent name (`TreeDecision::with_model`).
fn with_model(dec: TreeDecision, model: const u8[:]) -> TreeDecision {
    var out = dec;
    out.model = buf32(model);
    out
}

// Set the `DecisionTreeRisk` tier (`TreeDecision::with_risk`).
fn with_risk(dec: TreeDecision, risk: DecisionTreeRisk) -> TreeDecision {
    var out = dec;
    out.risk = risk;
    out
}

// Set the supporting context line below the root question (`TreeDecision::with_context`).
fn with_context(dec: TreeDecision, context: const u8[:]) -> TreeDecision {
    var out = dec;
    out.context = buf128(context);
    out.has_context = context.len > 0;
    out
}

// Supply the selectable `DecisionBranch` options (`TreeDecision::with_branches`).
fn with_branches(dec: TreeDecision, branches: const DecisionBranch[:]) -> TreeDecision {
    var out = dec;
    out.branches.resize(0);
    var idx: i64 = 0;
    while idx < branches.len && out.branches.len < MAX_BRANCHES {
        out.branches.push(branches[idx]);
        idx += 1;
    }
    out
}

// Append one selectable `DecisionBranch`.
fn with_branch(dec: TreeDecision, branch: DecisionBranch) -> TreeDecision {
    var out = dec;
    if out.branches.len < MAX_BRANCHES {
        out.branches.push(branch);
    }
    out
}

// Choice confirmed by the user on a `TreeDecision` (exact Rust payloads).
enum TreeChoice {
    Branch {
        branch_index: i64,
        label: u8[..48],
        has_sub_label: bool,
        sub_label: u8[..48],
    },
    Custom {
        instruction: u8[..256],
    },
}

// Events emitted by `DecisionTree` (exact Rust payloads).
enum DecisionTreeEvent {
    Chosen {
        decision_id: u8[..32],
        choice: TreeChoice,
    },
    ActiveDecisionChanged {
        index: i64,
    },
    FlagNoteShown {
        has_note: bool,
        note: u8[..128],
    },
    Reset,
}

// Default 3 operational & architectural branching scenarios (word-for-word Rust parity).
fn default_tree_decisions() -> TreeDecision[..5] {
    var list: TreeDecision[..5] = [];

    // 0: Incident agent
    var b0: DecisionBranch[..4] = [];
    var s0_0: DecisionSubOption[..3] = [];
    let apps_vs: (const u8[:])[2] = ["vercel", "slack"];
    let apps_gs: (const u8[:])[2] = ["github", "slack"];
    s0_0.push(
        sub_option_new("Post on the status page", consequence_plain("Restores checkout in ~90s · $0 extra cost"))
            .with_pick(true)
            .with_apps(apps_vs),
    );
    s0_0.push(
        sub_option_new("Only tell the team", consequence_plain("Posts revert summary to #incidents · ~45s"))
            .with_apps(apps_gs),
    );
    b0.push(branch_new("Roll back to #481").with_pick(true).with_sub_choices("Tell customers about it?", s0_0));

    var s0_1: DecisionSubOption[..3] = [];
    let apps_gh: (const u8[:])[1] = ["github"];
    s0_1.push(
        sub_option_new(
            "Ship right away",
            consequence_flagged(
                "Deploys in 2m · ",
                "skips 14m CI suite",
                "Deploy #482 also bypassed staging load checks before errors spiked.",
            )
            .with_source("ci/deploy-482"),
        )
        .with_apps(apps_gh),
    );
    s0_1.push(
        sub_option_new("After the tests", consequence_plain("14m wait · ~$750 orders exposed"))
            .with_apps(apps_gh),
    );
    b0.push(branch_new("Ship a hotfix").with_sub_choices("Wait for the test run?", s0_1));

    var eff0_2: BranchConsequence[..3] = [];
    eff0_2.push(consequence_plain("Disables new Stripe Elements · instant"));
    eff0_2.push(consequence_plain("Keeps #482 live for non-checkout routes"));
    let apps_st: (const u8[:])[1] = ["stripe"];
    b0.push(branch_new("Turn the flag off").with_effects(eff0_2).with_apps(apps_st));

    list.push(
        decision_new(
            "incident",
            "Incident agent",
            "Checkout errors jumped to 18% after deploy #482 – what should I do?",
        )
        .with_model("Opus 5.5")
        .with_risk(DecisionTreeRisk.High)
        .with_context("2,140 errors in 12 minutes · about $3.2k in orders an hour at risk.")
        .with_branches(b0),
    );

    // 1: Billing agent
    var b1: DecisionBranch[..4] = [];
    var eff1_0: BranchConsequence[..3] = [];
    eff1_0.push(consequence_plain("Cancels 3 subscriptions · reversible"));
    eff1_0.push(consequence_plain("Sends 3 confirmation emails"));
    let apps_sg: (const u8[:])[2] = ["stripe", "gmail"];
    b1.push(branch_new("Cancel the newer ones").with_pick(true).with_effects(eff1_0).with_apps(apps_sg));

    var eff1_1: BranchConsequence[..3] = [];
    eff1_1.push(
        consequence_flagged(
            "Refunds ",
            "$147 · not reversible",
            "One charge is two cycles old and Stripe processing fees are not returned.",
        )
        .with_source("stripe/ch_3Q9k"),
    );
    b1.push(branch_new("Refund the newer ones").with_effects(eff1_1).with_apps(apps_st));

    var eff1_2: BranchConsequence[..3] = [];
    eff1_2.push(consequence_plain("Sends 3 emails · waits ~24h for answers"));
    let apps_gm: (const u8[:])[1] = ["gmail"];
    b1.push(branch_new("Ask the customers").with_effects(eff1_2).with_apps(apps_gm));

    list.push(
        decision_new(
            "dupes",
            "Billing agent",
            "3 customers have two active subscriptions – how should I proceed?",
        )
        .with_model("Sonnet 5.5")
        .with_risk(DecisionTreeRisk.High)
        .with_context("All three signed up twice during the checkout outage.")
        .with_branches(b1),
    );

    // 2: Infra agent
    var b2: DecisionBranch[..4] = [];
    var eff2_0: BranchConsequence[..3] = [];
    eff2_0.push(consequence_plain("Zero stale keys · +$14 egress · 6m warm-up"));
    b2.push(branch_new("Shadow-replay live reads").with_pick(true).with_effects(eff2_0));

    var eff2_1: BranchConsequence[..3] = [];
    eff2_1.push(
        consequence_flagged(
            "Ready in 45s · ",
            "up to 4m stale carts",
            "22 open checkouts in EU could see outdated cart totals.",
        )
        .with_source("redis/eu-central-1"),
    );
    b2.push(branch_new("Snapshot from us-east-1").with_effects(eff2_1));

    var eff2_2: BranchConsequence[..3] = [];
    eff2_2.push(consequence_plain("Caps p99 at 180ms · queues background webhooks"));
    b2.push(branch_new("Throttle EU traffic 30%").with_effects(eff2_2));

    list.push(
        decision_new(
            "cache",
            "Infra agent",
            "EU read latency hit 420ms – how should I warm the Frankfurt cache?",
        )
        .with_model("GPT-6 Sol")
        .with_risk(DecisionTreeRisk.Medium)
        .with_context("18,400 active sessions routed through eu-central-1.")
        .with_branches(b2),
    );

    list
}

// --- Internal & Component State ---

struct ConfirmedState {
    active: bool = false,
    branch_idx: i64 = -1,
    sub_idx: i64 = -1,
    summary: u8[..256] = [],
    agent_reply: u8[..128] = [],
}

struct FlagNoteData {
    active: bool = false,
    note: u8[..128] = [],
    has_source: bool = false,
    source: u8[..32] = [],
}

struct CollectedFlag {
    eid: u64 = 0,
    branch_idx: i64 = -1,
    note: u8[..128] = [],
    has_source: bool = false,
    source: u8[..32] = [],
}

struct DecisionTree {
    id_str: u8[..48] = [],
    title: u8[..80] = [],
    decisions: TreeDecision[..5] = [],
    initial_decisions: TreeDecision[..5] = [],
    cursor: i64 = 0,
    hovered_branch: i64 = -1,
    other_open: bool = false,
    other_editor: kui::Editor = kui::Editor { id: 0, .. },
    other_editor_ready: bool = false,
    other_focused: bool = false,
    active_flag_note: FlagNoteData = FlagNoteData {},
    last_flag_note: FlagNoteData = FlagNoteData {},
    active_flag_idx: i64 = -1,
    hovered_flag_eid: u64 = 0,
    flag_pinned: bool = false,
    confirmed: ConfirmedState = ConfirmedState {},
    allow_other: bool = true,
    boot_secs: f64 = 0.0,
    step_serial: i64 = 0,
    measured_width: f32 = 780.0,
    has_toast: bool = false,
    toast_msg: u8[..256] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    event_log: DecisionTreeEvent[..24] = [],
}

fn push_event(st: DecisionTree&, ev: DecisionTreeEvent) {
    if st.event_log.len >= MAX_EVENTS {
        var idx: i64 = 0;
        while idx + 1 < st.event_log.len {
            st.event_log[idx] = st.event_log[idx + 1];
            idx += 1;
        }
        st.event_log.resize(MAX_EVENTS - 1);
    }
    st.event_log.push(ev);
}

fn trigger_toast(st: DecisionTree&, msg: const u8[:]) {
    st.has_toast = true;
    st.toast_msg = buf256(msg);
    st.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn copy_decisions_into(dst: TreeDecision[..5]&, src: const TreeDecision[:]) {
    let n = min(src.len, MAX_DECISIONS);
    dst.resize(n, TreeDecision {});
    var idx: i64 = 0;
    while idx < n {
        dst[idx] = src[idx];
        idx += 1;
    }
}

fn init_decision_tree(st: DecisionTree&, id: const u8[:]) {
    let initial = default_tree_decisions();
    st.id_str = buf48(if id.len > 0 { id } else { "decision-tree" });
    st.title = buf80("Decisions");
    copy_decisions_into(st.decisions, initial);
    copy_decisions_into(st.initial_decisions, initial);
    st.cursor = 0;
    st.hovered_branch = -1;
    st.other_open = false;
    st.other_editor = kui::Editor { id: 0, .. };
    st.other_editor_ready = false;
    st.other_focused = false;
    st.active_flag_note = FlagNoteData {};
    st.last_flag_note = FlagNoteData {};
    st.active_flag_idx = -1;
    st.hovered_flag_eid = 0;
    st.flag_pinned = false;
    st.confirmed = ConfirmedState {};
    st.allow_other = true;
    st.boot_secs = kui_ui::now_secs();
    st.step_serial = 0;
    st.measured_width = 780.0;
    st.has_toast = false;
    st.toast_msg.resize(0);
    st.toast_timer = kui::ProToastTimer {};
    st.loading = false;
    st.empty = false;
    st.event_log.resize(0);
}

// Create a `DecisionTree` preloaded with 3 operational & architectural branching scenarios.
fn new(id: const u8[:] = "decision-tree") -> DecisionTree {
    var st = DecisionTree {};
    init_decision_tree(st, id);
    st
}

// Override the top bar heading (defaults to `"Decisions"`).
fn with_title(st: DecisionTree, title: const u8[:]) -> DecisionTree {
    var out = st;
    out.title = buf80(title);
    out
}

// Supply custom `TreeDecision` items (persisted across renders and restored by `reset`).
fn with_decisions(st: DecisionTree, decisions: const TreeDecision[:]) -> DecisionTree {
    var out = st;
    copy_decisions_into(out.initial_decisions, decisions);
    copy_decisions_into(out.decisions, decisions);
    out.cursor = 0;
    out.confirmed = ConfirmedState {};
    out.hovered_branch = -1;
    out.active_flag_note = FlagNoteData {};
    out.last_flag_note = FlagNoteData {};
    out.active_flag_idx = -1;
    out.flag_pinned = false;
    out.other_open = false;
    out
}

// Show or hide the `"Other…"` custom instruction branch.
fn with_allow_other(st: DecisionTree, allow_other: bool) -> DecisionTree {
    var out = st;
    out.allow_other = allow_other;
    out
}

// Toggle skeleton loading state.
fn with_loading(st: DecisionTree, loading: bool) -> DecisionTree {
    var out = st;
    out.loading = loading;
    out
}

// Toggle empty state.
fn with_empty(st: DecisionTree, empty: bool) -> DecisionTree {
    var out = st;
    out.empty = empty;
    out
}

// Number of open decisions remaining in the queue.
fn remaining_count(st: const DecisionTree&) -> i64 {
    st.decisions.len
}

// Peek queued events without draining.
fn events(st: const DecisionTree&) -> const DecisionTreeEvent[:] {
    st.event_log
}

// Drain and return all queued `DecisionTreeEvent` items.
fn drain_events(st: DecisionTree&) -> DecisionTreeEvent[..24] {
    var out: DecisionTreeEvent[..24] = [];
    var idx: i64 = 0;
    while idx < st.event_log.len {
        out.push(st.event_log[idx]);
        idx += 1;
    }
    st.event_log.resize(0);
    out
}

fn find_default_sub_index(subs: const DecisionSubOption[:], explicit_sub: i64) -> i64 {
    if subs.len == 0 { return -1; }
    if explicit_sub >= 0 && explicit_sub < subs.len {
        return explicit_sub;
    }
    var idx: i64 = 0;
    while idx < subs.len {
        if subs[idx].pick { return idx; }
        idx += 1;
    }
    0
}

fn choose_branch_inner(st: DecisionTree&, branch_idx: i64, sub_idx: i64, zh: bool) {
    if st.decisions.len == 0 { return; }
    let cur = min(max(0, st.cursor), st.decisions.len - 1);
    let dec .= st.decisions[cur];
    if branch_idx < 0 || branch_idx >= dec.branches.len { return; }

    let br_label = dec.branches[branch_idx].label;
    let picked_si = find_default_sub_index(dec.branches[branch_idx].sub_options, sub_idx);
    let has_sub_lbl = picked_si >= 0 && picked_si < dec.branches[branch_idx].sub_options.len;
    var sub_lbl: u8[..48] = [];
    if has_sub_lbl {
        sub_lbl = dec.branches[branch_idx].sub_options[picked_si].label;
    }

    var summary: u8[..256] = [];
    if has_sub_lbl {
        summary = buf256(str(br_label, " → ", sub_lbl));
    } else {
        summary = buf256(br_label);
    }

    let reply = buf128(tr_zh(
        zh,
        "Approved · executing selected path now",
        "已确认路径 · 智能体正在沿所选分支执行",
    ));
    let dec_id = dec.id;

    st.other_open = false;
    st.other_focused = false;
    st.active_flag_note = FlagNoteData {};
    st.active_flag_idx = -1;
    st.flag_pinned = false;
    st.confirmed = ConfirmedState {
        active: true,
        branch_idx: branch_idx,
        sub_idx: picked_si,
        summary: summary,
        agent_reply: reply,
    };
    trigger_toast(st, summary);
    push_event(st, DecisionTreeEvent.Chosen {
        decision_id: dec_id,
        choice: TreeChoice.Branch {
            branch_index: branch_idx,
            label: br_label,
            has_sub_label: has_sub_lbl,
            sub_label: sub_lbl,
        },
    });
}

// Choose branch `branch_idx` (and optional `sub_idx >= 0`, or `< 0` to auto-select `so.pick` / first sub-option).
fn choose_branch(st: DecisionTree&, branch_idx: i64, sub_idx: i64 = -1) {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    choose_branch_inner(st, branch_idx, sub_idx, zh);
}

fn choose_branch(st: DecisionTree&, branch_idx: i64, sub_idx: i64, ui: const kui_ui::Ui&) {
    choose_branch_inner(st, branch_idx, sub_idx, is_zh(ui));
}

fn submit_custom_inner(st: DecisionTree&, instruction: const u8[:], zh: bool) {
    if st.decisions.len == 0 { return; }
    let cur = min(max(0, st.cursor), st.decisions.len - 1);
    let dec .= st.decisions[cur];
    let other_idx = min(dec.branches.len, MAX_BRANCHES);
    let dec_id = dec.id;
    let inst_buf = buf256(instruction);
    let reply = buf128(tr_zh(
        zh,
        "Got it — adapting plan to your custom instruction.",
        "收到——正在按你的自定义指令调整执行路径。",
    ));

    st.other_open = false;
    st.other_focused = false;
    st.active_flag_note = FlagNoteData {};
    st.active_flag_idx = -1;
    st.flag_pinned = false;
    st.confirmed = ConfirmedState {
        active: true,
        branch_idx: other_idx,
        sub_idx: -1,
        summary: inst_buf,
        agent_reply: reply,
    };
    trigger_toast(st, tr_zh(zh, "Custom path sent to agent", "已发送自定义路径指令"));
    push_event(st, DecisionTreeEvent.Chosen {
        decision_id: dec_id,
        choice: TreeChoice.Custom {
            instruction: inst_buf,
        },
    });
}

// Submit a custom path instruction on the `"Other…"` branch.
fn submit_custom(st: DecisionTree&, instruction: const u8[:]) {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    submit_custom_inner(st, instruction, zh);
}

fn submit_custom(st: DecisionTree&, instruction: const u8[:], ui: const kui_ui::Ui&) {
    submit_custom_inner(st, instruction, is_zh(ui));
}

// Dismiss the confirmed outcome and advance to the next open `TreeDecision`.
fn advance_after_confirm(st: DecisionTree&) {
    if !st.confirmed.active || st.decisions.len == 0 { return; }
    st.confirmed = ConfirmedState {};
    let idx = min(max(0, st.cursor), st.decisions.len - 1);
    var shift = idx;
    while shift + 1 < st.decisions.len {
        st.decisions[shift] = st.decisions[shift + 1];
        shift += 1;
    }
    st.decisions.resize(st.decisions.len - 1);
    if st.cursor >= st.decisions.len && st.decisions.len > 0 {
        st.cursor = st.decisions.len - 1;
    }
    st.hovered_branch = -1;
    st.active_flag_note = FlagNoteData {};
    st.active_flag_idx = -1;
    st.hovered_flag_eid = 0;
    st.flag_pinned = false;
    st.other_open = false;
    st.other_focused = false;
    st.step_serial += 1;
}

// Reset all initial branching scenarios back into the queue.
fn reset(st: DecisionTree&) {
    var empty_conf = ConfirmedState {};
    var empty_note = FlagNoteData {};
    copy_decisions_into(st.decisions, st.initial_decisions);
    st.cursor = 0;
    st.confirmed = empty_conf;
    st.other_open = false;
    st.other_focused = false;
    st.hovered_branch = -1;
    st.active_flag_note = empty_note;
    st.active_flag_idx = -1;
    st.hovered_flag_eid = 0;
    st.flag_pinned = false;
    st.step_serial += 1;
    push_event(st, DecisionTreeEvent.Reset);
}

// Step active decision forward/backward in header pager (wrapping cleanly).
fn step_decision(st: DecisionTree&, delta: i64) {
    let len = st.decisions.len;
    if len <= 1 { return; }
    let cur = min(max(0, st.cursor), len - 1);
    let next = ((cur + delta) % len + len) % len;
    if next != st.cursor {
        st.cursor = next;
        st.confirmed = ConfirmedState {};
        st.other_open = false;
        st.other_focused = false;
        st.hovered_branch = -1;
        st.active_flag_note = FlagNoteData {};
        st.active_flag_idx = -1;
        st.hovered_flag_eid = 0;
        st.flag_pinned = false;
        st.step_serial += if delta >= 0 { 1 } else { -1 };
        push_event(st, DecisionTreeEvent.ActiveDecisionChanged { index: next });
    }
}

// Collect ALL flagged consequence notes on `branches` (both direct effects and nested sub-options).
fn collect_decision_flags(
    base: u64,
    branches: const DecisionBranch[:],
    out: CollectedFlag[..16]&,
) {
    out.resize(0);
    let b_len = min(branches.len, MAX_BRANCHES);
    var bi: i64 = 0;
    while bi < b_len {
        var ei: i64 = 0;
        while ei < branches[bi].effects.len {
            let eff = branches[bi].effects[ei];
            if eff.has_flag_note && eff.flag_note.len > 0 && out.len < MAX_FLAGS_PER_DEC {
                out.push(CollectedFlag {
                    eid: flag_span_eid(base, str("e-", bi, "-", ei)),
                    branch_idx: bi,
                    note: eff.flag_note,
                    has_source: eff.has_flag_source,
                    source: eff.flag_source,
                });
            }
            ei += 1;
        }
        if branches[bi].has_sub {
            var si: i64 = 0;
            while si < branches[bi].sub_options.len {
                let eff = branches[bi].sub_options[si].effect;
                if eff.has_flag_note && eff.flag_note.len > 0 && out.len < MAX_FLAGS_PER_DEC {
                    out.push(CollectedFlag {
                        eid: flag_span_eid(base, str("s-", bi, "-", si)),
                        branch_idx: bi,
                        note: eff.flag_note,
                        has_source: eff.has_flag_source,
                        source: eff.flag_source,
                    });
                }
                si += 1;
            }
        }
        bi += 1;
    }
}

// Cycle through all flagged consequence notes on the active decision, then dismiss.
fn cycle_flag_note(st: DecisionTree&, base: u64) {
    if st.decisions.len == 0 { return; }
    let cur = min(max(0, st.cursor), st.decisions.len - 1);
    var flags: CollectedFlag[..16] = [];
    collect_decision_flags(base, st.decisions[cur].branches, flags);
    if flags.len == 0 {
        if st.active_flag_note.active {
            st.active_flag_note = FlagNoteData {};
            st.active_flag_idx = -1;
            st.flag_pinned = false;
            push_event(st, DecisionTreeEvent.FlagNoteShown { has_note: false, note: [] });
        }
        return;
    }
    if st.active_flag_note.active {
        let next_idx = st.active_flag_idx + 1;
        if st.active_flag_idx >= 0 && next_idx < flags.len {
            let chosen = flags[next_idx];
            let pair = FlagNoteData {
                active: true,
                note: chosen.note,
                has_source: chosen.has_source,
                source: chosen.source,
            };
            st.active_flag_note = pair;
            st.last_flag_note = pair;
            st.active_flag_idx = next_idx;
            st.flag_pinned = true;
            push_event(st, DecisionTreeEvent.FlagNoteShown { has_note: true, note: chosen.note });
            return;
        }
        st.active_flag_note = FlagNoteData {};
        st.active_flag_idx = -1;
        st.flag_pinned = false;
        push_event(st, DecisionTreeEvent.FlagNoteShown { has_note: false, note: [] });
        return;
    }
    let first = flags[0];
    let pair = FlagNoteData {
        active: true,
        note: first.note,
        has_source: first.has_source,
        source: first.source,
    };
    st.active_flag_note = pair;
    st.last_flag_note = pair;
    st.active_flag_idx = 0;
    st.flag_pinned = true;
    push_event(st, DecisionTreeEvent.FlagNoteShown { has_note: true, note: first.note });
}

fn ensure_other_editor(st: DecisionTree&, base: u64) {
    let target_id = other_editor_eid(base);
    if !st.other_editor_ready || st.other_editor.id != target_id {
        st.other_editor = kui::Editor {
            id: target_id,
            mode: kui::InputMode.Single,
            placeholder: "Write your own path for the agent…",
            ..
        };
        st.other_editor_ready = true;
    }
}

// --- Connector Canvas (Exact Horizontal-First Rounded S-Bend + Pulse, Rust `pro_connector_pulse`) ---

fn dt_connector_pulse(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    progress: f32,
    stroke_w: f32,
) {
    var path = kui_ui::PathBuilder { .. };
    let xm = (x0 + x1) * 0.5;
    let dy = y1 - y0;
    let dx1 = xm - x0;
    let dx2 = x1 - xm;
    let rad = max(0.0, min(radius, min(abs(dy) * 0.5, min(abs(dx1), abs(dx2)))));

    if rad < 1.0 || abs(dy) < 1.0 {
        let steps: i64 = 40;
        var si: i64 = 0;
        while si <= steps {
            let frac = (si as f32) / steps;
            let px_v = x0 + (x1 - x0) * frac;
            let py_v = y0 + dy * frac;
            if si == 0 {
                path.move_to(kui_ui::point(px_v, py_v));
            } else {
                path.line_to(kui_ui::point(px_v, py_v));
            }
            si += 1;
        }
    } else {
        let sy: f32 = if dy >= 0.0 { 1.0 } else { -1.0 };
        let sx1: f32 = if dx1 >= 0.0 { 1.0 } else { -1.0 };
        let sx2: f32 = if dx2 >= 0.0 { 1.0 } else { -1.0 };

        let ax = x0;
        let ay = y0;
        let bx = xm - sx1 * rad;
        let by = y0;
        let c1x = xm;
        let c1y = y0;
        let dx_p = xm;
        let dy_p = y0 + sy * rad;
        let ex_p = xm;
        let ey_p = y1 - sy * rad;
        let c2x = xm;
        let c2y = y1;
        let fx = xm + sx2 * rad;
        let fy = y1;

        path.move_to(kui_ui::point(ax, ay));
        path.line_to(kui_ui::point(bx, by));

        var k1: i64 = 1;
        while k1 <= 8 {
            let u = (k1 as f32) / 8.0;
            let inv = 1.0 - u;
            let qx = inv * inv * bx + 2.0 * inv * u * c1x + u * u * dx_p;
            let qy = inv * inv * by + 2.0 * inv * u * c1y + u * u * dy_p;
            path.line_to(kui_ui::point(qx, qy));
            k1 += 1;
        }

        var k2: i64 = 1;
        while k2 <= 10 {
            let u = (k2 as f32) / 10.0;
            path.line_to(kui_ui::point(xm, dy_p + (ey_p - dy_p) * u));
            k2 += 1;
        }

        var k3: i64 = 1;
        while k3 <= 8 {
            let u = (k3 as f32) / 8.0;
            let inv = 1.0 - u;
            let qx = inv * inv * ex_p + 2.0 * inv * u * c2x + u * u * fx;
            let qy = inv * inv * ey_p + 2.0 * inv * u * c2y + u * u * fy;
            path.line_to(kui_ui::point(qx, qy));
            k3 += 1;
        }

        path.line_to(kui_ui::point(x1, y1));
    }

    if path.pts.len < 2 { return; }
    path.stroke_into(dl, stroke_w, base_color, false);

    if has_pulse {
        let prog = kui_ui::clamp01(progress);
        let seg_count = path.pts.len - 1;
        let total = seg_count as f32;
        let head = prog * total;
        let span = max(3.0, total * 0.24);
        var seg = kui_ui::PathBuilder { .. };
        var idx: i64 = 0;
        while idx < seg_count {
            let mid = (idx as f32) + 0.5;
            let dist = abs(mid - head);
            if dist <= span {
                let falloff = kui_ui::clamp01(1.0 - dist / span);
                let alpha = falloff * falloff;
                seg.reset();
                seg.move_to(path.pts[idx]);
                seg.line_to(path.pts[idx + 1]);
                seg.stroke_into(dl, stroke_w + 0.6 * alpha, pulse_color.opacity(alpha), false);
            }
            idx += 1;
        }
    }
}

fn build_connector_layer(
    ui: kui_ui::Ui&,
    base: u64,
    total_rows: i64,
    branch_len: i64,
    pick_idx: i64,
    conf_idx: i64,
    other_open: bool,
    has_pulse: bool,
    pulse_prog: f32,
    row_vis: const f32[:],
    row_hm: const f32[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    let stage_b = ui.bounds_of(stage_eid(base));
    let root_b = ui.bounds_of(root_card_eid(base));
    var dl = kui_ui::DrawList { .. };
    var missing = stage_b.size.width < 1.0 || stage_b.size.height < 1.0 || root_b.size.width < 1.0;

    let link_idle = p.ink.opacity(0.16);
    let link_pick = p.blue.opacity(0.46);
    let link_hot = p.ink.opacity(0.46);
    let link_pick_hot = p.blue.opacity(0.82);
    let ok_color = p.green;
    let blue_pulse = p.blue;

    if !missing {
        let sx = stage_b.origin.x;
        let sy = stage_b.origin.y;
        let root_x = (root_b.origin.x + root_b.size.width) - sx;
        let root_y = (root_b.origin.y + root_b.size.height * 0.5) - sy;
        let count = min(total_rows, min(row_vis.len, row_hm.len));
        var ri: i64 = 0;
        while ri < count {
            let br_target = if ri < branch_len {
                branch_btn_eid(base, ri)
            } else if other_open {
                other_box_eid(base)
            } else {
                other_btn_eid(base)
            };
            let br_b = ui.bounds_of(br_target);
            if br_b.size.width < 1.0 || br_b.size.height < 1.0 {
                missing = true;
                ri += 1;
                continue;
            }
            let br_in_x = br_b.origin.x - sx;
            let br_in_y = (br_b.origin.y + br_b.size.height * 0.5) - sy;
            let vis = row_vis[ri];
            let hm = row_hm[ri];
            let is_pick = pick_idx == ri;
            let is_chosen = conf_idx == ri;

            var stroke_c = link_idle;
            var p_col = blue_pulse;
            var show_p = false;
            var sw: f32 = 1.05;

            if is_chosen {
                stroke_c = ok_color.opacity(0.78);
                p_col = ok_color;
                show_p = has_pulse;
                sw = 1.65;
            } else {
                let base_c = if is_pick {
                    kui::pro_mix_color(link_pick, link_pick_hot, hm)
                } else {
                    kui::pro_mix_color(link_idle, link_hot, hm)
                };
                let eff_a = kui_ui::clampf(base_c.a * vis, 0.04, 0.92);
                stroke_c = base_c.opacity(eff_a);
                p_col = blue_pulse;
                show_p = has_pulse && vis > 0.55 && (is_pick || hm > 0.35);
                sw = if is_pick { 1.35 + 0.25 * hm } else { 1.05 + 0.40 * hm };
            }

            // 1. Root -> Branch connector
            dt_connector_pulse(
                dl,
                root_x,
                root_y,
                br_in_x,
                br_in_y,
                8.0,
                stroke_c,
                p_col,
                show_p,
                pulse_prog,
                sw,
            );

            // 2. Branch -> Leaf connector (for all regular branches + confirmed Other path)
            let expect_leaf = ri < branch_len || is_chosen;
            if expect_leaf {
                let lf_b = ui.bounds_of(leaf_box_eid(base, ri));
                if lf_b.size.width >= 1.0 && lf_b.size.height >= 1.0 {
                    let br_out_x = (br_b.origin.x + br_b.size.width) - sx;
                    let br_out_y = br_in_y;
                    let lf_in_x = lf_b.origin.x - sx;
                    let lf_in_y = (lf_b.origin.y + lf_b.size.height * 0.5) - sy;
                    dt_connector_pulse(
                        dl,
                        br_out_x,
                        br_out_y,
                        lf_in_x,
                        lf_in_y,
                        8.0,
                        stroke_c,
                        p_col,
                        show_p,
                        pulse_prog,
                        sw,
                    );
                } else {
                    missing = true;
                }
            }

            ri += 1;
        }
    }

    if missing && total_rows > 0 {
        ui.request_animation_frame();
    }

    kui_ui::canvas_el(
        ui,
        max(1.0, stage_b.size.width),
        max(1.0, stage_b.size.height),
        dl.vertices,
    )
    .absolute()
    .top(0.0)
    .left(0.0)
}

// --- Shared Tactile Chrome Helpers (Matching Rust `pro_tactile`, `pro_btn`, `pro_icon_btn`) ---

fn dt_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    selected: bool,
    inner: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let sel_t = kui::pro_phase(ui, eid_key(eid, "sel"), selected, 0.20, 0.20);

    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let bdr_c = kui::pro_mix_color(rest_border, hover_border, max(hov, sel_t * 0.65));

    let b = ui.bounds_of(eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 192.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { 44.0 };
    let ix = clamp(bw * 0.015 * down, 0.0, 2.0);
    let iy = clamp(bh * 0.030 * down, 0.0, 1.4);

    var face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(radius);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }
    if bdr_c.a > 0.001 {
        face = face.border_1().border_color(bdr_c);
    }

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .selected(selected)
        .relative()
        .w_full()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(0.5 * down)
                .w_full()
                .child(inner),
        )
}

fn dt_pro_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    small: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let h_px: f32 = if small { 28.0 } else { 32.0 };
    let pad_x: f32 = if small { 9.0 } else { 12.0 };
    let fs: f32 = if small { 12.5 } else { 13.0 };
    let isz: f32 = if small { 13.0 } else { 14.0 };

    let hov = kui::pro_snappy(ui, eid_key(eid, "bhov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "bprs"), ui.control_pressed(eid));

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
    let fg_rest = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let fg_c = if style_kind == kui::ProBtnStyle.Ghost {
        kui::pro_mix_color(fg_rest, p.ink, hov * 0.85)
    } else {
        fg_rest
    };
    let bc = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };
    let face_bg = kui::pro_mix_color(bg_rest, bg_hov, hov);

    let b = ui.bounds_of(eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 88.0 };
    let ix = clamp(bw * 0.022 * down, 0.0, 2.2);
    let iy = clamp(h_px * 0.042 * down, 0.0, 1.4);

    var face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(7.0);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }
    if bc.a > 0.001 {
        face = face.border_1().border_color(bc);
    }

    var row = kui_ui::div(ui)
        .relative()
        .top(0.5 * down)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        row = row.child(kui::pro_icon(ui, icon, isz * (1.0 - 0.05 * down), fg_c));
    }
    row = row.child(kui::pro_swap_label(ui, eid_key(eid, "lbl"), label, fs, fg_c, true));

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .relative()
        .flex_none()
        .h(h_px)
        .px_pad(pad_x)
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(row)
}

fn dt_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "ihov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "iprs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov);
    let fg = kui::pro_mix_color(p.muted, p.ink, hov * 0.75);
    let icon_px = clamp(round(side * 0.56), 12.0, 16.0) * (1.0 - 0.10 * down);
    let inset = 1.3 * down;

    var face = kui_ui::div(ui)
        .absolute()
        .left(inset)
        .right(inset)
        .top(inset)
        .bottom(inset)
        .rounded(7.0);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .size(side)
        .flex_none()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(kui::pro_icon(ui, icon, icon_px, fg))
}

// --- Loop-Bearing Extracted Sub-Builders (libtcc -O2 safe dynamic slices) ---

fn render_app_cluster(
    ui: kui_ui::Ui&,
    apps: const u8[..16][:],
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    if apps.len == 0 {
        return kui_ui::div(ui), false;
    }
    var row = kui_ui::div(ui).flex_none().flex_row().items_center();
    let count = min(apps.len, MAX_APPS);
    var shown: i64 = 0;
    var idx: i64 = 0;
    while idx < count {
        let app_key = apps[idx];
        let artwork = kui::pro_app_artwork(app_key);
        let bm, has_bm = kui::infer_app_brand(app_key);
        if artwork.len > 0 || has_bm {
            let mark = if artwork.len > 0 {
                kui_ui::svg_el(ui, artwork, 12.0, 24.0, p.ink)
            } else {
                kui::brand_mark_el(ui, bm, 12.0, p.ink)
            };
            var tile = kui_ui::div(ui)
                .size(20.0)
                .flex_none()
                .rounded(6.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line_strong)
                .flex_row()
                .items_center()
                .justify_center()
                .child(mark);
            if shown > 0 {
                tile = tile.ml(-3.0);
            }
            row = row.child(tile);
            shown += 1;
        }
        idx += 1;
    }
    return row, shown > 0;
}

fn render_consequence_line(
    ui: kui_ui::Ui&,
    base: u64,
    eff: const BranchConsequence&,
    key_suffix: const u8[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    if eff.has_flagged && eff.flagged.len > 0 {
        let flag_bg = p.amber.opacity(if p.dark { 0.18 } else { 0.16 });
        let flag_fg = p.amber_ink;
        let f_eid = flag_span_eid(base, key_suffix);
        var line = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(3.0);
        if eff.text.len > 0 {
            line = line.child(
                kui_ui::text_el(ui, eff.text)
                    .text_size(12.0)
                    .line_height(18.0)
                    .text_color(p.text),
            );
        }
        line = line.child(
            kui_ui::div(ui)
                .id_u64(f_eid)
                .role(kgpui::Role.Button)
                .aria_label(eff.flagged)
                .tab_index(0)
                .px_pad(5.0)
                .rounded(4.0)
                .bg(flag_bg)
                .border_b_1()
                .border_color(p.orange.opacity(0.6))
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, eff.flagged)
                        .text_size(12.0)
                        .line_height(18.0)
                        .font_medium()
                        .text_color(flag_fg)
                        .whitespace_nowrap(),
                ),
        );
        return line;
    }
    kui_ui::text_el(ui, eff.text)
        .flex_1()
        .min_w_0()
        .text_size(12.0)
        .line_height(18.0)
        .text_color(p.text)
}

fn build_pager_dots(ui: kui_ui::Ui&, open_len: i64, cur_idx: i64, p: kui::ProPalette) -> kui_ui::El {
    var dots = kui_ui::div(ui).flex_row().items_center().gap(4.0);
    var di: i64 = 0;
    while di < open_len {
        let act = di == cur_idx;
        dots = dots.child(
            kui_ui::div(ui)
                .size(if act { 6.0 } else { 5.0 })
                .rounded(1.5)
                .bg(if act { p.ink } else { p.line_strong }),
        );
        di += 1;
    }
    dots
}

fn build_sub_options_list(
    ui: kui_ui::Ui&,
    base: u64,
    bi: i64,
    sub_options: const DecisionSubOption[:],
    card_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let pick_tag = kui::tr(ui, "Agent's pick", "智能体推荐");
    var sub_list = kui_ui::div(ui).w_full().flex_col().gap(4.5);
    var si: i64 = 0;
    while si < sub_options.len {
        let so .= sub_options[si];
        var snbuf: u8[..4] = [];
        format(snbuf, si + 1);

        var sub_hdr = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(6.5)
            .child(
                kui_ui::div(ui)
                    .size(15.0)
                    .flex_none()
                    .rounded(4.0)
                    .bg(fill_bg)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, snbuf)
                            .text_size(10.0)
                            .font_medium()
                            .text_color(p.muted),
                    ),
            )
            .child(
                kui_ui::text_el(ui, so.label)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.ink),
            );
        if so.pick {
            sub_hdr = sub_hdr.child(
                kui_ui::text_el(ui, pick_tag)
                    .text_size(11.0)
                    .text_color(p.blue)
                    .whitespace_nowrap(),
            );
        }

        let eff_el = render_consequence_line(ui, base, so.effect, str("s-", bi, "-", si), p);
        let apps_el, has_apps = render_app_cluster(ui, so.apps, card_bg, p);
        var eff_row = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(eff_el);
        if has_apps {
            eff_row = eff_row.child(apps_el);
        }

        let inner = kui_ui::div(ui)
            .w_full()
            .px_pad(10.0)
            .py_pad(5.5)
            .flex_col()
            .gap(1.5)
            .child(sub_hdr)
            .child(eff_row);

        let sub_card = dt_tactile(
            ui,
            sub_btn_eid(base, bi, si),
            so.label,
            8.0,
            card_bg,
            kui::pro_mix_color(card_bg, p.hover, 0.70),
            if so.pick { p.blue.opacity(0.42) } else { p.line },
            if so.pick { p.blue } else { p.line_strong },
            false,
            inner,
            p,
        )
        .shadow(dt_card_shadow(p.dark));

        sub_list = sub_list.child(sub_card);
        si += 1;
    }
    sub_list
}

fn build_effects_lines(
    ui: kui_ui::Ui&,
    base: u64,
    bi: i64,
    effects: const BranchConsequence[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    var lines = kui_ui::div(ui).flex_1().min_w_0().flex_col().gap(1.5);
    var ei: i64 = 0;
    while ei < effects.len {
        lines = lines.child(render_consequence_line(ui, base, effects[ei], str("e-", bi, "-", ei), p));
        ei += 1;
    }
    lines
}

fn build_confirmed_card(
    ui: kui_ui::Ui&,
    vtx_eid: u64,
    chk_eid: u64,
    adv_eid: u64,
    step_serial: i64,
    summary: const u8[:],
    agent_reply: const u8[:],
    open_len: i64,
    card_bg: kgpui::Hsla,
    is_other: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let next_lbl = if open_len > 1 {
        kui::tr(ui, "Next decision →", "下一项决策 →")
    } else {
        kui::tr(ui, "Done", "完成")
    };
    let adv_btn = dt_pro_btn(
        ui,
        adv_eid,
        next_lbl,
        false,
        kui::ProIcon.Check,
        kui::ProBtnStyle.Primary,
        true,
        p,
    );
    var card = kui_ui::div(ui)
        .w_full()
        .px_pad(12.0)
        .py_pad(9.0)
        .rounded(8.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.green.opacity(0.5))
        .flex_col()
        .gap(if is_other { 4.0 } else { 5.0 })
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui::pro_check_draw(ui, chk_eid, true, 14.0, false, p.green))
                .child(
                    kui_ui::text_el(ui, summary)
                        .flex_1()
                        .min_w_0()
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.green_ink),
                ),
        )
        .child(
            kui_ui::text_el(ui, agent_reply)
                .w_full()
                .text_size(12.0)
                .text_color(p.text),
        )
        .child(el_self_start(kui_ui::div(ui).mt(2.0).child(adv_btn)));

    if !is_other {
        card = card.shadow(dt_card_shadow(p.dark));
    }

    kui::pro_view_transition(ui, vtx_eid, step_serial * 4 + 1, card)
}

fn append_branch_rows(
    col_in: kui_ui::El,
    ui: kui_ui::Ui&,
    base: u64,
    branches: const DecisionBranch[:],
    row_vis: const f32[:],
    conf: const ConfirmedState&,
    hovered_branch: i64,
    open_len: i64,
    step_serial: i64,
    stacked: bool,
    card_bg: kgpui::Hsla,
    leaf_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = col_in;
    let pick_tag = kui::tr(ui, "Agent's pick", "智能体推荐");
    let b_len = min(branches.len, MAX_BRANCHES);
    let conf_idx = if conf.active { conf.branch_idx } else { -1 };

    var bi: i64 = 0;
    while bi < b_len {
        let br .= branches[bi];
        let is_chosen = conf.active && conf.branch_idx == bi;
        let row_op = if bi < row_vis.len { row_vis[bi] } else { 1.0 };
        let is_hot = hovered_branch == bi || is_chosen;

        let br_border = if is_chosen {
            p.green
        } else if br.pick {
            p.blue.opacity(if is_hot { 0.72 } else { 0.48 })
        } else if is_hot {
            p.line_strong
        } else {
            p.line
        };
        let br_hov_border = if is_chosen {
            p.green
        } else if br.pick {
            p.blue.opacity(0.80)
        } else {
            p.line_strong
        };

        var nbuf: u8[..4] = [];
        format(nbuf, bi + 1);

        var lbl_col = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .gap(1.5)
            .child(
                kui_ui::text_el(ui, br.label)
                    .text_size(13.0)
                    .font_medium()
                    .line_height(17.0)
                    .text_color(p.ink),
            );
        if br.pick {
            lbl_col = lbl_col.child(
                kui_ui::text_el(ui, pick_tag)
                    .text_size(11.0)
                    .text_color(p.blue),
            );
        }

        let btn_inner = kui_ui::div(ui)
            .w_full()
            .px_pad(11.0)
            .py_pad(8.0)
            .flex_row()
            .items_start()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .size(17.0)
                    .mt(0.5)
                    .flex_none()
                    .rounded(4.5)
                    .bg(fill_bg)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, nbuf)
                            .text_size(10.5)
                            .font_medium()
                            .text_color(p.muted),
                    ),
            )
            .child(lbl_col);

        var tact_btn = dt_tactile(
            ui,
            branch_btn_eid(base, bi),
            br.label,
            8.0,
            card_bg,
            kui::pro_mix_color(card_bg, p.hover, 0.70),
            br_border,
            br_hov_border,
            is_chosen,
            btn_inner,
            p,
        );
        if br.pick && conf_idx < 0 {
            tact_btn = tact_btn.shadow(dt_pick_glow_shadow(p));
        } else {
            tact_btn = tact_btn.shadow(dt_card_shadow(p.dark));
        }

        var opt_wrap = kui_ui::div(ui)
            .rounded(8.0)
            .child(tact_btn);
        if br.pick && conf_idx < 0 {
            opt_wrap = opt_wrap.shadow(dt_card_shadow(p.dark));
        }
        if stacked {
            opt_wrap = opt_wrap.w_full();
        } else {
            opt_wrap = opt_wrap.w(192.0).flex_none();
        }

        // Right-hand Leaf / Sub-choices / Confirmed Outcome Card
        let right_node = if is_chosen {
            build_confirmed_card(
                ui,
                conf_vtx_eid(base, bi),
                conf_chk_eid(base, bi),
                advance_btn_eid(base),
                step_serial,
                conf.summary,
                conf.agent_reply,
                open_len,
                card_bg,
                false,
                p,
            )
        } else if br.has_sub {
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .items_start()
                .gap(5.0)
                .child(
                    kui_ui::div(ui)
                        .px_pad(2.0)
                        .child(
                            kui_ui::text_el(ui, br.sub_question)
                                .text_size(12.0)
                                .font_medium()
                                .text_color(p.text),
                        ),
                )
                .child(build_sub_options_list(ui, base, bi, br.sub_options, card_bg, fill_bg, p))
        } else {
            let lines = build_effects_lines(ui, base, bi, br.effects, p);
            let apps_el, has_apps = render_app_cluster(ui, br.apps, card_bg, p);
            var leaf = kui_ui::div(ui)
                .w_full()
                .px_pad(11.0)
                .py_pad(6.5)
                .rounded(8.0)
                .bg(leaf_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(lines);
            if has_apps {
                leaf = leaf.child(apps_el);
            }
            leaf
        };

        var leaf_wrap = kui_ui::div(ui)
            .id_u64(leaf_box_eid(base, bi))
            .min_w_0()
            .child(right_node);
        if stacked {
            leaf_wrap = leaf_wrap.w_full().pl(14.0);
        } else {
            leaf_wrap = leaf_wrap.flex_1();
        }

        var row = kui_ui::div(ui)
            .id_u64(branch_row_eid(base, bi))
            .w_full()
            .opacity(row_op)
            .child(opt_wrap)
            .child(leaf_wrap);
        if stacked {
            row = row.flex_col().items_start().gap(8.0);
        } else {
            row = row.flex_row().items_center().gap(26.0);
        }

        col = col.child(row);
        bi += 1;
    }
    col
}

// --- Focus, Pointer Hover & Keyboard Interaction Processing ---

fn is_tree_focused(
    ui: const kui_ui::Ui&,
    base: u64,
    branches: const DecisionBranch[:],
    flags: const CollectedFlag[:],
) -> bool {
    let f = ui.focused_eid;
    if f == 0 { return false; }
    if f == base
        || f == width_wrap_eid(base)
        || f == stage_eid(base)
        || f == root_card_eid(base)
        || f == branches_col_eid(base)
        || f == prev_btn_eid(base)
        || f == next_btn_eid(base)
        || f == advance_btn_eid(base)
        || f == other_adv_btn_eid(base)
        || f == replay_btn_eid(base)
        || f == other_btn_eid(base)
        || f == other_box_eid(base)
        || f == other_confirm_eid(base)
    {
        return true;
    }
    let b_len = min(branches.len, MAX_BRANCHES);
    var bi: i64 = 0;
    while bi < b_len {
        if f == branch_row_eid(base, bi)
            || f == branch_btn_eid(base, bi)
            || f == leaf_box_eid(base, bi)
        {
            return true;
        }
        if branches[bi].has_sub {
            var si: i64 = 0;
            while si < branches[bi].sub_options.len {
                if f == sub_btn_eid(base, bi, si) { return true; }
                si += 1;
            }
        }
        bi += 1;
    }
    if f == leaf_box_eid(base, b_len) { return true; }
    var fi: i64 = 0;
    while fi < flags.len {
        if f == flags[fi].eid { return true; }
        fi += 1;
    }
    false
}

fn scan_hovered_branch_and_flag(
    ui: const kui_ui::Ui&,
    base: u64,
    branches: const DecisionBranch[:],
    flags: const CollectedFlag[:],
    allow_other: bool,
    other_open: bool,
) -> i64, i64 {
    let b_len = min(branches.len, MAX_BRANCHES);
    var hov_br: i64 = -1;
    var hov_flag_idx: i64 = -1;

    var fi: i64 = 0;
    while fi < flags.len {
        if ui.is_hovered(flags[fi].eid) {
            hov_flag_idx = fi;
            hov_br = flags[fi].branch_idx;
            break;
        }
        fi += 1;
    }

    if hov_br < 0 {
        var bi: i64 = 0;
        while bi < b_len {
            if ui.is_hovered(branch_btn_eid(base, bi)) {
                hov_br = bi;
                break;
            }
            if branches[bi].has_sub {
                var si: i64 = 0;
                while si < branches[bi].sub_options.len {
                    if ui.is_hovered(sub_btn_eid(base, bi, si)) {
                        hov_br = bi;
                        break;
                    }
                    si += 1;
                }
                if hov_br >= 0 { break; }
            }
            bi += 1;
        }
    }

    if hov_br < 0 && allow_other && !other_open && ui.is_hovered(other_btn_eid(base)) {
        hov_br = b_len;
    }

    return hov_br, hov_flag_idx;
}

fn scan_branch_clicks(
    ui: const kui_ui::Ui&,
    base: u64,
    branches: const DecisionBranch[:],
) -> i64, i64 {
    let b_len = min(branches.len, MAX_BRANCHES);
    var bi: i64 = 0;
    while bi < b_len {
        if ui.was_clicked(branch_btn_eid(base, bi)) {
            return bi, -1;
        }
        if branches[bi].has_sub {
            var si: i64 = 0;
            while si < branches[bi].sub_options.len {
                if ui.was_clicked(sub_btn_eid(base, bi, si)) {
                    return bi, si;
                }
                si += 1;
            }
        }
        bi += 1;
    }
    return -1, -1;
}

fn scan_flag_click(ui: const kui_ui::Ui&, flags: const CollectedFlag[:]) -> i64 {
    var fi: i64 = 0;
    while fi < flags.len {
        if ui.was_clicked(flags[fi].eid) {
            return fi;
        }
        fi += 1;
    }
    -1
}

fn find_pick_index(branches: const DecisionBranch[:]) -> i64 {
    let b_len = min(branches.len, MAX_BRANCHES);
    var bi: i64 = 0;
    while bi < b_len {
        if branches[bi].pick { return bi; }
        bi += 1;
    }
    -1
}

fn handle_interactions(st: DecisionTree&, ui: kui_ui::Ui&, base: u64) {
    if st.loading || st.empty { return; }

    let zh = is_zh(ui);
    let was_other_open = st.other_open;
    if st.other_open {
        ensure_other_editor(st, base);
    }

    // 1. Replay button when all decisions are resolved
    if st.decisions.len == 0 {
        if ui.was_clicked(replay_btn_eid(base)) {
            st.reset();
        }
        return;
    }

    let cur = min(max(0, st.cursor), st.decisions.len - 1);
    let b_len = min(st.decisions[cur].branches.len, MAX_BRANCHES);
    var flags: CollectedFlag[..16] = [];
    collect_decision_flags(base, st.decisions[cur].branches, flags);

    var handled_key = false;
    var editor_was_focused = was_other_open && st.other_editor_ready && ui.is_focused(st.other_editor.id);

    // 2. Process real inline `kui::Editor` input when `"Other…"` editor was already open & focused
    if editor_was_focused {
        let ed_ev = kui::edit_input(st.other_editor, ui, false, true);
        match ed_ev {
            Submitted => {
                let raw_copy = st.other_editor.value;
                let trimmed = trim_ascii_ws(raw_copy);
                if trimmed.len > 0 {
                    let inst = buf256(trimmed);
                    kui::set_text(st.other_editor, "");
                    submit_custom_inner(st, inst, zh);
                    ui.set_focus(base, true);
                }
                handled_key = true;
            },
            Cancelled => {
                st.other_open = false;
                st.other_focused = false;
                ui.set_focus(base, true);
                handled_key = true;
            },
            Changed => {
                handled_key = true;
            },
            _ => {},
        }
    }

    // 3. Header pager Prev / Next clicks
    if st.decisions.len > 1 {
        if ui.was_clicked(prev_btn_eid(base)) {
            st.step_decision(-1);
            return;
        }
        if ui.was_clicked(next_btn_eid(base)) {
            st.step_decision(1);
            return;
        }
    }

    // 4. Advance after confirm button clicks (primary or Other)
    if st.confirmed.active && (ui.was_clicked(advance_btn_eid(base)) || ui.was_clicked(other_adv_btn_eid(base))) {
        st.advance_after_confirm();
        return;
    }

    // 5. `"Other…"` Confirm button click (works even after focus moved from editor to button!)
    if st.other_open && ui.was_clicked(other_confirm_eid(base)) {
        ensure_other_editor(st, base);
        let raw_copy = st.other_editor.value;
        let trimmed = trim_ascii_ws(raw_copy);
        if trimmed.len > 0 {
            let inst = buf256(trimmed);
            kui::set_text(st.other_editor, "");
            submit_custom_inner(st, inst, zh);
            ui.set_focus(base, true);
        }
        return;
    }

    // 6. Flagged warning span clicks (isolated from parent sub-option click!)
    let clicked_flag = scan_flag_click(ui, flags);
    if clicked_flag >= 0 {
        let cf = flags[clicked_flag];
        let pair = FlagNoteData {
            active: true,
            note: cf.note,
            has_source: cf.has_source,
            source: cf.source,
        };
        st.active_flag_note = pair;
        st.last_flag_note = pair;
        st.active_flag_idx = clicked_flag;
        if ui.is_hovered(cf.eid) {
            st.hovered_flag_eid = cf.eid;
        }
        st.flag_pinned = true;
        push_event(st, DecisionTreeEvent.FlagNoteShown { has_note: true, note: cf.note });
        handled_key = true;
    } else {
        // 7. Primary branch & nested sub-option clicks
        let clk_bi, clk_si = scan_branch_clicks(ui, base, st.decisions[cur].branches);
        if clk_bi >= 0 {
            choose_branch_inner(st, clk_bi, clk_si, zh);
            handled_key = true;
        } else if st.allow_other && !st.other_open && ui.was_clicked(other_btn_eid(base)) {
            st.other_open = true;
            ensure_other_editor(st, base);
            ui.set_focus(st.other_editor.id, true);
            st.other_focused = true;
            handled_key = true;
        }
    }

    // 8. Refresh pointer hover state (primary branches, sub-options, flagged spans, `"Other…"`)
    if st.decisions.len > 0 {
        let cur_after = min(max(0, st.cursor), st.decisions.len - 1);
        let hov_br, hov_fi = scan_hovered_branch_and_flag(
            ui,
            base,
            st.decisions[cur_after].branches,
            flags,
            st.allow_other,
            st.other_open,
        );
        st.hovered_branch = hov_br;
        if hov_fi >= 0 {
            let hf = flags[hov_fi];
            if st.hovered_flag_eid != hf.eid {
                st.hovered_flag_eid = hf.eid;
                if clicked_flag < 0 {
                    let pair = FlagNoteData {
                        active: true,
                        note: hf.note,
                        has_source: hf.has_source,
                        source: hf.source,
                    };
                    st.active_flag_note = pair;
                    st.last_flag_note = pair;
                    st.active_flag_idx = hov_fi;
                    st.flag_pinned = false;
                }
            }
        } else if st.hovered_flag_eid != 0 {
            st.hovered_flag_eid = 0;
            if !st.flag_pinned {
                st.active_flag_note = FlagNoteData {};
                st.active_flag_idx = -1;
            }
        }
    }

    // 9. Update `other_focused` mirror
    st.other_focused = st.other_open && st.other_editor_ready && ui.is_focused(st.other_editor.id);

    // 10. Tree-level keyboard shortcuts (`1`–`5`, `Right`/`j`, `Left`/`k`, `f`, `Return`/`Space`, `Escape`)
    if st.other_focused || handled_key || st.decisions.len == 0 {
        return;
    }
    let focused_in_tree = is_tree_focused(ui, base, st.decisions[cur].branches, flags);
    if !focused_in_tree {
        return;
    }

    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown && !ev.ctrl && !ev.meta && !ev.alt {
            let k = ui.event_key_name(ev);
            var digit: i64 = 0;
            if k == "1" { digit = 1; }
            else if k == "2" { digit = 2; }
            else if k == "3" { digit = 3; }
            else if k == "4" { digit = 4; }
            else if k == "5" { digit = 5; }

            if digit > 0 {
                if digit <= b_len {
                    choose_branch_inner(st, digit - 1, -1, zh);
                } else if digit == b_len + 1 && st.allow_other {
                    st.other_open = true;
                    ensure_other_editor(st, base);
                    ui.set_focus(st.other_editor.id, true);
                    st.other_focused = true;
                }
                return;
            }

            if k == "Right" || k == "ArrowRight" || k == "right" || k == "j" || k == "J" {
                if st.confirmed.active {
                    st.advance_after_confirm();
                } else {
                    st.step_decision(1);
                }
                return;
            }
            if k == "Left" || k == "ArrowLeft" || k == "left" || k == "k" || k == "K" {
                st.step_decision(-1);
                return;
            }
            if k == "f" || k == "F" {
                cycle_flag_note(st, base);
                return;
            }
            if k == "Escape" || k == "escape" {
                st.other_open = false;
                st.other_focused = false;
                st.active_flag_note = FlagNoteData {};
                st.active_flag_idx = -1;
                st.flag_pinned = false;
                return;
            }
            if (k == "Return" || k == "Enter" || k == "Space" || k == " ")
                && ui.is_focused(base)
                && (ui.clicked_eid == 0 || ui.clicked_eid == base)
            {
                if st.confirmed.active {
                    st.advance_after_confirm();
                } else {
                    let pick_i = find_pick_index(st.decisions[cur].branches);
                    let target_bi = if pick_i >= 0 { pick_i } else { 0 };
                    choose_branch_inner(st, target_bi, -1, zh);
                }
                return;
            }
        }
        ev_i += 1;
    }
}

// --- Loading & Empty Views (1:1 Rust `decision_tree.rs` L856-894) ---

fn render_loading_state(ui: kui_ui::Ui&, base: u64, elapsed_secs: f32, rm: bool) -> kui_ui::El {
    let phase = frac_f32(elapsed_secs * 0.5);
    if !rm {
        ui.request_animation_frame();
    }
    let p = kui::pro_palette();
    let pulse: f32 = if rm {
        0.55
    } else {
        (0.42 + 0.26 * abs(sin((phase as f64) * TAU))) as f32
    };
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(24.0)
        .px_pad(16.0)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .max_w(780.0)
                .flex_col()
                .gap(16.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .max_w(240.0)
                        .h(18.0)
                        .rounded(5.0)
                        .bg(p.chip_hover.opacity(pulse)),
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .max_w(760.0)
                        .h(320.0)
                        .rounded(12.0)
                        .bg(p.chip_hover.opacity(pulse)),
                ),
        )
}

fn render_empty_state(ui: kui_ui::Ui&, base: u64) -> kui_ui::El {
    let p = kui::pro_palette();
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .child(
            kui_ui::div(ui)
                .id_u64(empty_eid(base))
                .w_full()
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
                        .child(kui::pro_icon(ui, kui::ProIcon.GitBranch, 18.0, p.muted)),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "No branching decisions waiting", "暂无待拍板的分支决策"))
                        .text_size(14.0)
                        .font_medium()
                        .text_color(p.ink),
                )
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "When an agent reaches a fork with trade-offs, its branching options and consequences appear here.",
                            "当智能体遇到存在利弊权衡的岔路时，各分支路径与后果将在此展开。",
                        ),
                    )
                    .max_w(320.0)
                    .text_size(13.0)
                    .line_height(19.0)
                    .text_color(p.muted)
                    .text_center(),
                ),
        )
}

// --- Main Render (1:1 Rust `impl Render for DecisionTree`) ---

fn render(st: DecisionTree&, ui: kui_ui::Ui&) -> kui_ui::El {
    let base = root_eid(st.id_str);
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();

    if st.boot_secs <= 0.0 {
        st.boot_secs = kui_ui::now_secs();
    }
    let elapsed_secs = max(0.0, (kui_ui::now_secs() - st.boot_secs) as f32);

    // Process pointer clicks, hovers, inline Editor, and keyboard shortcuts first.
    handle_interactions(st, ui, base);

    if st.loading {
        return render_loading_state(ui, base, elapsed_secs, rm);
    }

    if st.empty {
        return render_empty_state(ui, base);
    }

    // Measure responsive width cleanly (works on frame 1 at 390px mobile AND dynamic resize).
    let avail_w = max(0.0, min(800.0, ui.viewport_w - 32.0));
    let measured = ui.bounds_of(width_wrap_eid(base)).size.width;
    let cw: f32 = if measured > 20.0 && measured <= ui.viewport_w + 1.0 {
        measured
    } else if avail_w > 20.0 {
        avail_w
    } else {
        st.measured_width
    };
    if abs(cw - st.measured_width) > 1.0 {
        st.measured_width = cw;
        ui.request_animation_frame();
    }
    let stacked = cw < 640.0;

    if !rm && st.decisions.len > 0 {
        ui.request_animation_frame();
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let leaf_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.025) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.018) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.08) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.06) };

    let open_len = st.decisions.len;
    let cur_idx = if open_len == 0 { 0 } else { min(max(0, st.cursor), open_len - 1) };

    // 1. Top Header Bar (Rust L927-1033)
    let title_str: const u8[:] = if st.title == "Decisions" {
        kui::tr(ui, "Decisions", "智能体决策树")
    } else {
        st.title
    };
    var wait_buf: u8[..48] = [];
    if open_len == 0 {
        wait_buf.append(kui::tr(ui, "All clear", "已全部处理"));
    } else if is_zh(ui) {
        format(wait_buf, open_len, " 项等待你决策");
    } else {
        format(wait_buf, open_len, " waiting for you");
    }

    var header_bar = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .size(16.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_svg(ui, TREE_MARK_SVG, 16.0, 16.0, p.blue)),
        )
        .child(
            kui_ui::text_el(ui, title_str)
                .flex_none()
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        );

    if !stacked {
        header_bar = header_bar.child(
            kui_ui::text_el(ui, wait_buf)
                .flex_1()
                .min_w_0()
                .text_size(12.0)
                .text_color(p.muted)
                .truncate(),
        );
    } else {
        header_bar = header_bar.child(kui_ui::div(ui).flex_1());
    }

    if open_len > 1 {
        var pg_buf: u8[..24] = [];
        format(pg_buf, cur_idx + 1, " of ", open_len);
        header_bar = header_bar.child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(build_pager_dots(ui, open_len, cur_idx, p))
                .child(
                    kui_ui::text_el(ui, pg_buf)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(2.0)
                        .child(dt_icon_btn(
                            ui,
                            prev_btn_eid(base),
                            kui::tr(ui, "Previous decision", "上一项决策"),
                            kui::ProIcon.ChevronLeft,
                            22.0,
                            p,
                        ))
                        .child(dt_icon_btn(
                            ui,
                            next_btn_eid(base),
                            kui::tr(ui, "Next decision", "下一项决策"),
                            kui::ProIcon.ChevronRight,
                            22.0,
                            p,
                        )),
                ),
        );
    }

    // 2. Main Tree Stage or All-Resolved Celebration View
    let tree_stage = if open_len > 0 {
        let dec .= st.decisions[cur_idx];
        let branch_len = min(dec.branches.len, MAX_BRANCHES);
        let total_rows = if st.allow_other { branch_len + 1 } else { branch_len };
        let pick_idx = find_pick_index(dec.branches);
        let conf_idx = if st.confirmed.active { st.confirmed.branch_idx } else { -1 };
        let hot_idx = if conf_idx >= 0 {
            conf_idx
        } else if st.hovered_branch >= 0 {
            st.hovered_branch
        } else if st.other_open {
            branch_len
        } else {
            -1
        };

        let has_pulse = !rm;
        let pulse_prog = if has_pulse { frac_f32(elapsed_secs / 1.9) } else { 0.0 };

        // Per-row spring opacity (`row_dim = 0.34`, `rest_quiet = 0.56`, `1.0`) & hotness (`hm`)
        var row_vis: f32[5] = [1.0, 1.0, 1.0, 1.0, 1.0];
        var row_hm: f32[5] = [0.0, 0.0, 0.0, 0.0, 0.0];
        let weight_count = min(total_rows, 5);
        var ri: i64 = 0;
        while ri < weight_count {
            let row_dim = (conf_idx >= 0 && conf_idx != ri)
                || (conf_idx < 0 && hot_idx >= 0 && hot_idx != ri);
            let rest_quiet = conf_idx < 0 && hot_idx < 0 && pick_idx >= 0 && pick_idx != ri;
            let row_hot = hot_idx == ri;
            let target_op: f32 = if row_dim {
                0.34
            } else if rest_quiet {
                0.56
            } else {
                1.0
            };
            row_vis[ri] = kui_ui::clamp01(kui::pro_spring_f32(
                ui,
                row_op_eid(base, dec.id, ri),
                target_op,
                0.22,
            ));
            row_hm[ri] = kui_ui::clamp01(kui::pro_spring_f32(
                ui,
                row_ht_eid(base, dec.id, ri),
                if row_hot { 1.0 } else { 0.0 },
                0.22,
            ));
            ri += 1;
        }

        // Left Root Question Card (Risk pill OMITTED on `DecisionTreeRisk.Low`!)
        var root_col = kui_ui::div(ui)
            .flex_col()
            .items_start()
            .gap(6.0);
        if stacked {
            root_col = root_col.w_full();
        } else {
            root_col = root_col.w(208.0).flex_none();
        }

        match dec.risk {
            Low => {},
            Medium => {
                root_col = root_col.child(
                    kui_ui::div(ui)
                        .id_u64(risk_pill_eid(base))
                        .h(20.0)
                        .px_pad(7.0)
                        .rounded(5.0)
                        .bg(p.amber_soft)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Medium risk", "中风险"))
                                .text_size(11.5)
                                .font_medium()
                                .text_color(p.amber_ink)
                                .whitespace_nowrap(),
                        ),
                );
            },
            High => {
                root_col = root_col.child(
                    kui_ui::div(ui)
                        .id_u64(risk_pill_eid(base))
                        .h(20.0)
                        .px_pad(7.0)
                        .rounded(5.0)
                        .bg(p.red_soft)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "High risk", "高风险"))
                                .text_size(11.5)
                                .font_medium()
                                .text_color(p.red_ink)
                                .whitespace_nowrap(),
                        ),
                );
            },
        }

        let agent_seed = str(dec.agent, " ", dec.model);
        var root_card = kui_ui::div(ui)
            .id_u64(root_card_eid(base))
            .w_full()
            .p(13.0)
            .rounded(9.0)
            .bg(card_bg)
            .border_1()
            .border_color(p.line_strong)
            .shadow(dt_card_shadow(p.dark))
            .flex_col()
            .gap(9.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(9.0)
                    .child(kui::agent_avatar(ui, agent_seed, 28.0, p.orange, !st.confirmed.active))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .flex_col()
                            .child(
                                kui_ui::text_el(ui, dec.agent)
                                    .text_size(13.0)
                                    .font_medium()
                                    .text_color(p.ink)
                                    .truncate(),
                            )
                            .child(
                                kui_ui::text_el(ui, dec.model)
                                    .text_size(11.5)
                                    .text_color(p.muted)
                                    .truncate(),
                            ),
                    ),
            )
            .child(
                kui_ui::text_el(ui, dec.question)
                    .w_full()
                    .text_size(13.5)
                    .font_medium()
                    .line_height(20.0)
                    .text_color(p.strong),
            );
        if dec.has_context && dec.context.len > 0 {
            root_card = root_card.child(
                kui_ui::text_el(ui, dec.context)
                    .w_full()
                    .text_size(12.0)
                    .line_height(17.0)
                    .text_color(p.muted),
            );
        }
        root_col = root_col.child(root_card);

        // Right Branches Column (vertical `border_l_2` spine when stacked `< 640px`)
        var branches_col = kui_ui::div(ui)
            .id_u64(branches_col_eid(base))
            .min_w_0()
            .flex_col()
            .gap(9.0);
        if stacked {
            branches_col = el_border_l(branches_col.w_full().pl(16.0), 2.0).border_color(p.line_strong);
        } else {
            branches_col = branches_col.flex_1();
        }

        branches_col = append_branch_rows(
            branches_col,
            ui,
            base,
            dec.branches,
            row_vis,
            st.confirmed,
            st.hovered_branch,
            open_len,
            st.step_serial,
            stacked,
            card_bg,
            leaf_bg,
            fill_bg,
            p,
        );

        // Branch N+1: `"Other…"` custom instruction branch with real `kui::Editor` + `kui::input_line`
        if st.allow_other {
            let oi = branch_len;
            let other_chosen = st.confirmed.active && st.confirmed.branch_idx == oi;
            let other_op = if oi < 5 { row_vis[oi] } else { 1.0 };
            let other_lbl = kui::tr(ui, "Other…", "其他路径…");

            let other_left_body = if st.other_open {
                ensure_other_editor(st, base);
                let ph = kui::tr(ui, "Write your own path for the agent…", "输入自定义执行路径或指令…");
                let confirm_btn = dt_pro_btn(
                    ui,
                    other_confirm_eid(base),
                    kui::tr(ui, "Confirm", "确认发送"),
                    true,
                    kui::ProIcon.Check,
                    kui::ProBtnStyle.Primary,
                    true,
                    p,
                );
                kui_ui::div(ui)
                    .id_u64(other_box_eid(base))
                    .w_full()
                    .p(9.0)
                    .rounded(8.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(p.focus)
                    .flex_col()
                    .gap(6.0)
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .h(42.0)
                            .flex_row()
                            .items_center()
                            .child(kui::input_line(
                                ui,
                                st.other_editor,
                                ph,
                                12.5,
                                38.0,
                                p.ink,
                                p.muted,
                                p.blue.opacity(0.22),
                            )),
                    )
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .items_center()
                            .justify_between()
                            .child(
                                kui_ui::text_el(ui, "↵ / ⌘↵")
                                    .text_size(11.0)
                                    .text_color(p.muted)
                                    .whitespace_nowrap(),
                            )
                            .child(confirm_btn),
                    )
            } else {
                var onbuf: u8[..4] = [];
                format(onbuf, oi + 1);
                let inner_other = kui_ui::div(ui)
                    .w_full()
                    .h(36.0)
                    .px_pad(12.0)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui)
                            .size(17.0)
                            .flex_none()
                            .rounded(4.5)
                            .bg(fill_bg)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(
                                kui_ui::text_el(ui, onbuf)
                                    .text_size(10.5)
                                    .font_medium()
                                    .text_color(p.muted),
                            ),
                    )
                    .child(
                        kui_ui::text_el(ui, other_lbl)
                            .text_size(13.0)
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    );
                dt_tactile(
                    ui,
                    other_btn_eid(base),
                    other_lbl,
                    8.0,
                    kgpui::transparent_black(),
                    card_bg,
                    if other_chosen { p.green } else { p.line_strong },
                    if other_chosen { p.green } else { p.blue },
                    other_chosen,
                    inner_other,
                    p,
                )
            };

            let other_left = kui::pro_view_transition(
                ui,
                other_vtx_eid(base),
                if st.other_open { 1 } else { 0 },
                other_left_body,
            );

            var other_left_wrap = kui_ui::div(ui).child(other_left);
            if stacked {
                other_left_wrap = other_left_wrap.w_full();
            } else {
                other_left_wrap = other_left_wrap
                    .w(if st.other_open { 248.0 } else { 192.0 })
                    .flex_none();
            }

            var other_row = kui_ui::div(ui)
                .id_u64(branch_row_eid(base, oi))
                .w_full()
                .opacity(other_op)
                .child(other_left_wrap);
            if stacked {
                other_row = other_row.flex_col().items_start().gap(8.0);
            } else {
                other_row = other_row.flex_row().items_center().gap(26.0);
            }

            if other_chosen {
                let conf_card = build_confirmed_card(
                    ui,
                    other_conf_vtx_eid(base),
                    other_chk_eid(base),
                    other_adv_btn_eid(base),
                    st.step_serial,
                    st.confirmed.summary,
                    st.confirmed.agent_reply,
                    open_len,
                    card_bg,
                    true,
                    p,
                );
                var other_right_wrap = kui_ui::div(ui)
                    .id_u64(leaf_box_eid(base, oi))
                    .min_w_0()
                    .child(conf_card);
                if stacked {
                    other_right_wrap = other_right_wrap.w_full().pl(14.0);
                } else {
                    other_right_wrap = other_right_wrap.flex_1();
                }
                other_row = other_row.child(other_right_wrap);
            }

            branches_col = branches_col.child(other_row);
        }

        // Flagged Note Callout Banner with bidirectional spring presence (`0.20s` open / `0.15s` close)
        let flag_open = st.active_flag_note.active;
        let flag_data = if flag_open { st.active_flag_note } else { st.last_flag_note };
        let flag_amt = kui::pro_phase(ui, flag_pop_eid(base), flag_open, 0.20, 0.15);
        let show_flag_banner = flag_data.note.len > 0 && (flag_open || flag_amt > 0.003);

        // Footer Keyboard Hint Bar (Exact Rust: `Pick a branch [1–N] · Flag note [F] · Next [← →]`)
        var rng_buf: u8[..12] = [];
        format(rng_buf, "1–", total_rows);

        var hints_left = kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(5.0)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Pick a branch", "按数字键选分支"))
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::div(ui)
                    .px_pad(5.0)
                    .h(16.0)
                    .rounded(4.0)
                    .bg(fill_bg)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, rng_buf)
                            .text_size(10.5)
                            .font_medium()
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    ),
            )
            .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.muted))
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Flag note", "查看风险注解"))
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::div(ui)
                    .px_pad(5.0)
                    .h(16.0)
                    .rounded(4.0)
                    .bg(fill_bg)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, "F")
                            .text_size(10.5)
                            .font_medium()
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    ),
            );

        if open_len > 1 {
            hints_left = hints_left
                .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.muted))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Next", "切换"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .px_pad(5.0)
                        .h(16.0)
                        .rounded(4.0)
                        .bg(fill_bg)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, "← →")
                                .text_size(10.5)
                                .font_medium()
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        ),
                );
        }

        var hint_bar = kui_ui::div(ui)
            .w_full()
            .pt(8.0)
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(10.0)
            .child(hints_left);

        if show_flag_banner {
            var banner = kui_ui::div(ui)
                .id_u64(flag_banner_eid(base))
                .w_full()
                .max_w(420.0)
                .p(10.0)
                .rounded(9.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.amber.opacity(0.45))
                .shadow_md()
                .flex_col()
                .gap(4.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(5.0)
                        .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 12.0, p.amber_ink))
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "AGENT RISK NOTE", "智能体风险注解"))
                                .text_size(10.5)
                                .font_medium()
                                .text_color(p.amber_ink)
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::text_el(ui, flag_data.note)
                        .w_full()
                        .text_size(12.5)
                        .line_height(18.0)
                        .text_color(p.ink),
                );
            if flag_data.has_source && flag_data.source.len > 0 {
                banner = banner.child(el_self_start(
                    kui_ui::div(ui)
                        .px_pad(6.0)
                        .py_pad(1.0)
                        .rounded(4.0)
                        .bg(fill_bg)
                        .child(
                            kui_ui::text_el(ui, flag_data.source)
                                .font_mono()
                                .text_size(11.0)
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        ),
                ));
            }
            hint_bar = hint_bar.child(
                kui_ui::div(ui)
                    .relative()
                    .w_full()
                    .max_w(420.0)
                    .top(5.0 * (1.0 - flag_amt))
                    .opacity(flag_amt)
                    .child(banner),
            );
        }

        // Compose stage with real bounds-measured connector canvas painted behind nodes (wide mode)
        var stage = kui_ui::div(ui)
            .id_u64(stage_eid(base))
            .relative()
            .w_full()
            .py_pad(6.0);
        if stacked {
            stage = stage.flex_col().items_start().gap(16.0);
        } else {
            let conn_layer = build_connector_layer(
                ui,
                base,
                total_rows,
                branch_len,
                pick_idx,
                conf_idx,
                st.other_open,
                has_pulse,
                pulse_prog,
                row_vis,
                row_hm,
                p,
            );
            stage = stage.flex_row().items_center().gap(30.0).child(conn_layer);
        }
        stage = stage.child(root_col).child(branches_col);

        kui::pro_step_transition(
            ui,
            step_tx_eid(base),
            st.step_serial,
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .gap(10.0)
                .child(stage)
                .child(hint_bar),
        )
    } else {
        // All-Resolved Celebration View (Rust L1962-2014)
        let replay_btn = dt_pro_btn(
            ui,
            replay_btn_eid(base),
            kui::tr(ui, "Replay 3 decisions", "重新体验 3 组决策树"),
            true,
            kui::ProIcon.Refresh,
            kui::ProBtnStyle.Secondary,
            false,
            p,
        );
        kui_ui::div(ui)
            .w_full()
            .py_pad(44.0)
            .flex_col()
            .items_center()
            .justify_center()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .size(42.0)
                    .rounded(10.0)
                    .bg(p.green_soft)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_check_draw(ui, all_chk_eid(base), true, 22.0, true, p.green)),
            )
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "All branching decisions resolved", "所有分支决策均已拍板"))
                    .text_size(15.0)
                    .font_medium()
                    .text_color(p.strong)
                    .text_center(),
            )
            .child(
                kui_ui::text_el(
                    ui,
                    kui::tr(
                        ui,
                        "Incident, Billing, and Infra agents are executing your chosen paths.",
                        "故障处理、账单与基础设施智能体正沿你选定的分支执行。",
                    ),
                )
                .text_size(13.0)
                .text_color(p.muted)
                .text_center(),
            )
            .child(kui_ui::div(ui).mt(6.0).child(replay_btn))
    };

    // 3. Outer Embeddable Container (NO full-viewport backdrop! Matches Rust L2025-2118)
    let a11y_label = kui::tr(ui, "Interactive agent branching decision tree", "交互式智能体分支决策树");
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(a11y_label)
        .tab_index(0)
        .relative()
        .w_full()
        .py_pad(14.0)
        .px_pad(16.0)
        .flex_col()
        .items_center()
        .border_1()
        .border_color(kgpui::transparent_black())
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .id_u64(width_wrap_eid(base))
                .w_full()
                .max_w(800.0)
                .flex_col()
                .gap(10.0)
                .child(header_bar)
                .child(tree_stage),
        );

    if st.has_toast && st.toast_msg.len > 0 {
        let now = kui_ui::now_secs();
        let hover_t = ui.is_hovered(toast_eid(base));
        let age = if hover_t && st.toast_timer.hover_start >= 0.0 {
            st.toast_timer.hover_start - st.toast_timer.started - st.toast_timer.paused
        } else {
            now - st.toast_timer.started - st.toast_timer.paused
        };
        if age >= 2.60 && !hover_t {
            st.has_toast = false;
        } else {
            root = root.child(kui::pro_timed_toast(ui, toast_eid(base), st.toast_timer, st.toast_msg));
        }
    }

    root
}

// Argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, st: DecisionTree&) -> kui_ui::El {
    render(st, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: DecisionTree[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("decision-tree"); }
    buf48(str("decision-tree-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(DecisionTree {}); }
    let st .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        init_decision_tree(st, sid);
    }
    st.render(ui)
}
