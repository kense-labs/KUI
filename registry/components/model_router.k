// ModelRouter — LLM gateway traffic-splitting diagram with spring-width ribbons,
// blended cost readout, interactive fallback model pickers, and versioned policy deploy.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of:
//   - KUI registry/src/components/model_router.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("model-router")

namespace kui_model_router;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const MAX_MODELS: i64 = 16;
const MAX_STRATEGIES: i64 = 12;
const MAX_EVENTS: i64 = 32;
const PI_F: f32 = 3.1415927;
const ROW_PITCH: f32 = 30.0;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:model_router:slot0",  "demo:model_router:slot1",
    "demo:model_router:slot2",  "demo:model_router:slot3",
    "demo:model_router:slot4",  "demo:model_router:slot5",
    "demo:model_router:slot6",  "demo:model_router:slot7",
    "demo:model_router:slot8",  "demo:model_router:slot9",
    "demo:model_router:slot10", "demo:model_router:slot11",
    "demo:model_router:slot12", "demo:model_router:slot13",
    "demo:model_router:slot14", "demo:model_router:slot15",
];

// --- ElementId Helpers (1:1 with `pro_eid(&self.id, ...)` in model_router.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn router_base_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "model-router" })
}

fn card_frame_eid(base: u64) -> u64 { eid_key(base, "mr-card") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "mr-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "mr-empty") }
fn restore_mr_eid(base: u64) -> u64 { eid_key(base, "restore-mr") }
fn cost_delta_eid(base: u64) -> u64 { eid_key(base, "cost-delta") }
fn blended_cost_eid(base: u64) -> u64 { eid_key(base, "blended-cost") }
fn strat_tabs_eid(base: u64) -> u64 { eid_key(base, "strat-tabs") }
fn flow_stage_eid(base: u64) -> u64 { eid_key(base, "flow-stage") }
fn routes_tbl_eid(base: u64) -> u64 { eid_key(base, "routes-tbl") }
fn r_head_eid(base: u64) -> u64 { eid_key(base, "r-head") }
fn fb_bar_eid(base: u64) -> u64 { eid_key(base, "fb-bar") }
fn fb_sw_eid(base: u64) -> u64 { eid_key(base, "fb-sw") }
fn fb_on_op_eid(base: u64) -> u64 { eid_key(base, "fb-on-op") }
fn pick_from_eid(base: u64) -> u64 { eid_key(base, "pick-from") }
fn pick_to_eid(base: u64) -> u64 { eid_key(base, "pick-to") }
fn fb_menu_eid(base: u64) -> u64 { eid_key(base, "fb-menu") }
fn fb_menu_pres_eid(base: u64) -> u64 { eid_key(base, "fb-menu-pres") }
fn mr_footer_eid(base: u64) -> u64 { eid_key(base, "mr-footer") }
fn revert_btn_eid(base: u64) -> u64 { eid_key(base, "revert-btn") }
fn deploy_btn_eid(base: u64) -> u64 { eid_key(base, "deploy-btn") }
fn deploy_disabled_eid(base: u64) -> u64 { eid_key(base, "deploy-disabled") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "mr-toast") }

fn stab_eid(base: u64, sid: const u8[:]) -> u64 {
    eid_key(base, str("stab-", sid))
}

fn band_sp_eid(base: u64, idx: i64) -> u64 {
    eid_key(base, str("band-sp-", idx))
}

fn m_fade_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("m-fade-", mid))
}

fn m_hov_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("m-hov-", mid))
}

fn flbl_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("flbl-", mid))
}

fn rrow_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("rrow-", mid))
}

fn sbar_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("sbar-", mid))
}

fn spct_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("spct-", mid))
}

fn rp95_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("rp95-", mid))
}

fn rcost_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("rcost-", mid))
}

fn fb_opt_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("fb-opt-", mid))
}

fn fb_chk_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("fb-chk-", mid))
}

// --- UTF-8 Safe Bounded Buffer, Formatting & Helper Utilities ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf32(src: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let n = utf8_clip(src, 32);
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

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
        idx += 1;
    }
    true
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn el_items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

fn mr_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

fn key_is_left(kn: const u8[:]) -> bool {
    kn == "Left" || kn == "ArrowLeft" || kn == "left" || kn == "arrowleft"
}

fn key_is_right(kn: const u8[:]) -> bool {
    kn == "Right" || kn == "ArrowRight" || kn == "right" || kn == "arrowright"
}

fn key_is_activate(kn: const u8[:]) -> bool {
    kn == "Return" || kn == "Enter" || kn == "return" || kn == "enter"
        || kn == "Space" || kn == "space" || kn == " "
}

fn format_usd4(val: f64) -> u8[..24] {
    let neg = val < 0.0;
    let mag = if neg { -val } else { val };
    let scaled = round(mag * 10000.0) as i64;
    let whole = scaled / 10000;
    let rem = scaled % 10000;
    let d1 = rem / 1000;
    let d2 = (rem / 100) % 10;
    let d3 = (rem / 10) % 10;
    let d4 = rem % 10;
    var out: u8[..24] = [];
    if neg {
        format(out, "-$", whole, ".", d1, d2, d3, d4);
    } else {
        format(out, "$", whole, ".", d1, d2, d3, d4);
    }
    out
}

fn format_secs2(val: f64) -> u8[..20] {
    let mag = if val < 0.0 { 0.0 } else { val };
    let scaled = round(mag * 100.0) as i64;
    let whole = scaled / 100;
    let rem = scaled % 100;
    let d1 = rem / 10;
    let d2 = rem % 10;
    var out: u8[..20] = [];
    format(out, whole, ".", d1, d2, " s");
    out
}

fn format_pct0(val: f64) -> u8[..16] {
    let mag = if val < 0.0 { 0.0 } else { val };
    let rounded = round(mag) as i64;
    var out: u8[..16] = [];
    format(out, rounded, "%");
    out
}

fn format_delta_badge(sign: const u8[:], abs_pct: f64, suffix: const u8[:]) -> u8[..32] {
    let mag = if abs_pct < 0.0 { 0.0 } else { abs_pct };
    let rounded = round(mag) as i64;
    var out: u8[..32] = [];
    format(out, sign, rounded, suffix);
    out
}

fn localize_label(src: const u8[:], zh: bool) -> const u8[:] {
    if !zh { return src; }
    if bytes_eq(src, "Model router") { return "模型流量路由器"; }
    if bytes_eq(src, "Cost") { return "成本优先"; }
    if bytes_eq(src, "Balanced") { return "均衡"; }
    if bytes_eq(src, "Quality") { return "质量优先"; }
    src
}

// --- Public Data Types, Constructors & Builders (1:1 with model_router.rs L65-188) ---

// Candidate LLM target in `ModelRouter`.
struct RouterModel {
    id: u8[..48] = [],
    name: u8[..64] = [],
    provider: u8[..48] = [],
    brand: u8[..32] = [],
    p95_secs: f32 = 0.0,
    cost_per_1k: f64 = 0.0,
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::transparent_black(),
}

fn model_new(
    id: const u8[:],
    name: const u8[:],
    provider: const u8[:],
    brand: const u8[:],
    p95_secs: f32,
    cost_per_1k: f64,
) -> RouterModel {
    RouterModel {
        id: buf48(id),
        name: buf64(name),
        provider: buf48(provider),
        brand: buf32(brand),
        p95_secs: p95_secs,
        cost_per_1k: cost_per_1k,
        has_color: false,
        color: kgpui::transparent_black(),
    }
}

fn new(
    id: const u8[:],
    name: const u8[:],
    provider: const u8[:],
    brand: const u8[:],
    p95_secs: f32,
    cost_per_1k: f64,
) -> RouterModel {
    model_new(id, name, provider, brand, p95_secs, cost_per_1k)
}

fn make_model(
    id: const u8[:],
    name: const u8[:],
    provider: const u8[:],
    brand: const u8[:],
    p95_secs: f32,
    cost_per_1k: f64,
) -> RouterModel {
    model_new(id, name, provider, brand, p95_secs, cost_per_1k)
}

fn with_color(model: RouterModel, col: kgpui::Hsla) -> RouterModel {
    var out = model;
    out.has_color = true;
    out.color = col;
    out
}

fn model_with_color(model: RouterModel, col: kgpui::Hsla) -> RouterModel {
    with_color(model, col)
}

// Single `(model_id, weight)` share entry in `RouterStrategy`.
struct RouterShare {
    model_id: u8[..48] = [],
    weight: f32 = 0.0,
}

fn share_new(model_id: const u8[:], weight: f32) -> RouterShare {
    RouterShare {
        model_id: buf48(model_id),
        weight: weight,
    }
}

// Traffic-splitting preset strategy in `ModelRouter` (arbitrary weights normalized to 100%).
struct RouterStrategy {
    id: u8[..48] = [],
    label: u8[..48] = [],
    shares: RouterShare[..16] = [],
}

fn strategy_new(
    id: const u8[:],
    label: const u8[:],
    shares_in: const RouterShare[:],
) -> RouterStrategy {
    var out_shares: RouterShare[..16] = [];
    var idx: i64 = 0;
    while idx < shares_in.len && out_shares.len < MAX_MODELS {
        out_shares.push(shares_in[idx]);
        idx += 1;
    }
    RouterStrategy {
        id: buf48(id),
        label: buf48(label),
        shares: out_shares,
    }
}

fn new(
    id: const u8[:],
    label: const u8[:],
    shares_in: const RouterShare[:],
) -> RouterStrategy {
    strategy_new(id, label, shares_in)
}

fn strategy_empty(id: const u8[:], label: const u8[:]) -> RouterStrategy {
    RouterStrategy {
        id: buf48(id),
        label: buf48(label),
        shares: [],
    }
}

fn with_share(strat: RouterStrategy, model_id: const u8[:], weight: f32) -> RouterStrategy {
    var out = strat;
    var idx: i64 = 0;
    while idx < out.shares.len {
        if bytes_eq(out.shares[idx].model_id, model_id) {
            out.shares[idx].weight = weight;
            return out;
        }
        idx += 1;
    }
    if out.shares.len < MAX_MODELS {
        out.shares.push(share_new(model_id, weight));
    }
    out
}

// Automatic retry rule when a primary routed model errors out.
struct RouterFallbackRule {
    enabled: bool = true,
    from_model: u8[..48] = [],
    to_model: u8[..48] = [],
}

fn fallback_rule_new(
    enabled: bool,
    from_model: const u8[:],
    to_model: const u8[:],
) -> RouterFallbackRule {
    RouterFallbackRule {
        enabled: enabled,
        from_model: buf48(from_model),
        to_model: buf48(to_model),
    }
}

fn new(
    enabled: bool,
    from_model: const u8[:],
    to_model: const u8[:],
) -> RouterFallbackRule {
    fallback_rule_new(enabled, from_model, to_model)
}

fn fallback_rule_eq(lhs: const RouterFallbackRule&, rhs: const RouterFallbackRule&) -> bool {
    lhs.enabled == rhs.enabled
        && bytes_eq(lhs.from_model, rhs.from_model)
        && bytes_eq(lhs.to_model, rhs.to_model)
}

// Complete deployable routing policy snapshot.
struct RouterPolicy {
    strategy_id: u8[..48] = [],
    fallback: RouterFallbackRule = RouterFallbackRule {},
}

fn policy_new(strategy_id: const u8[:], fallback: RouterFallbackRule) -> RouterPolicy {
    RouterPolicy {
        strategy_id: buf48(strategy_id),
        fallback: fallback,
    }
}

fn new(strategy_id: const u8[:], fallback: RouterFallbackRule) -> RouterPolicy {
    policy_new(strategy_id, fallback)
}

fn policy_eq(lhs: const RouterPolicy&, rhs: const RouterPolicy&) -> bool {
    bytes_eq(lhs.strategy_id, rhs.strategy_id) && fallback_rule_eq(lhs.fallback, rhs.fallback)
}

enum OpenPicker {
    None,
    From,
    To,
}

// Typed events emitted by `ModelRouter`.
enum ModelRouterEvent {
    PolicyEdited {
        policy: RouterPolicy,
    },
    Reverted {
        policy: RouterPolicy,
    },
    Deployed {
        version: u32,
        policy: RouterPolicy,
    },
}

// Default 4 models & 3 strategies (exact 1:1 with model_router.rs L190-234).
fn default_models() -> RouterModel[..16] {
    var out: RouterModel[..16] = [];
    out.push(model_new("opus", "Claude Opus 5.5", "Anthropic", "claude", 2.16, 0.0126));
    out.push(model_new("gpt", "GPT-5.5", "OpenAI", "gpt", 1.34, 0.0048));
    out.push(model_new("flash", "Gemini 3 Flash", "Google", "gemini", 0.64, 0.0007));
    out.push(model_new("grok", "Grok 5 Fast", "xAI", "grok", 1.09, 0.0019));
    out
}

fn default_strategies() -> RouterStrategy[..12] {
    var out: RouterStrategy[..12] = [];
    out.push(
        strategy_empty("cost", "Cost")
            .with_share("opus", 4.0)
            .with_share("gpt", 18.0)
            .with_share("flash", 58.0)
            .with_share("grok", 20.0),
    );
    out.push(
        strategy_empty("balanced", "Balanced")
            .with_share("opus", 16.0)
            .with_share("gpt", 46.0)
            .with_share("flash", 26.0)
            .with_share("grok", 12.0),
    );
    out.push(
        strategy_empty("quality", "Quality")
            .with_share("opus", 58.0)
            .with_share("gpt", 28.0)
            .with_share("flash", 8.0)
            .with_share("grok", 6.0),
    );
    out
}

fn model_route_color(idx: i64, model: const RouterModel&, p: kui::ProPalette) -> kgpui::Hsla {
    if model.has_color {
        return model.color;
    }
    let rem = idx % 4;
    if rem == 0 { return p.red; }
    if rem == 1 { return p.amber; }
    if rem == 2 { return p.green; }
    p.blue
}

// --- ModelRouter Component State & Public API (1:1 with model_router.rs L269-543) ---

struct ModelRouter {
    id_buf: u8[..48] = [],
    title: u8[..64] = [],
    environment: u8[..48] = [],
    version_num: u32 = 14,
    models_list: RouterModel[..16] = [],
    strategies_list: RouterStrategy[..12] = [],
    live_policy: RouterPolicy = RouterPolicy {},
    draft_policy: RouterPolicy = RouterPolicy {},
    has_hovered_model: bool = false,
    hovered_model: u8[..48] = [],
    open_picker: OpenPicker = OpenPicker.None,
    last_picker: OpenPicker = OpenPicker.None,
    boot_secs: f64 = -1.0,
    measured_width: f32 = 460.0,
    last_viewport_w: f32 = 0.0,
    has_toast: bool = false,
    toast_msg: u8[..96] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    events_buf: ModelRouterEvent[..32] = [],
}

fn find_model_idx_in(models: const RouterModel[:], mid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < models.len {
        if bytes_eq(models[idx].id, mid) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_strategy_idx_in(strategies: const RouterStrategy[:], sid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < strategies.len {
        if bytes_eq(strategies[idx].id, sid) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn sanitize_fallback_rule(rule: RouterFallbackRule&, models: const RouterModel[:]) {
    if models.len < 2 {
        return;
    }
    if find_model_idx_in(models, rule.from_model) < 0 {
        rule.from_model = models[0].id;
    }
    if find_model_idx_in(models, rule.to_model) < 0
        || bytes_eq(rule.to_model, rule.from_model)
    {
        if !bytes_eq(models[1].id, rule.from_model) {
            rule.to_model = models[1].id;
        } else {
            rule.to_model = models[0].id;
        }
    }
}

fn sanitize_fallback(mr: ModelRouter&) {
    sanitize_fallback_rule(mr.draft_policy.fallback, mr.models_list);
}

fn push_event(mr: ModelRouter&, evt: ModelRouterEvent) {
    if mr.events_buf.len < MAX_EVENTS {
        mr.events_buf.push(evt);
    }
}

// Create a `ModelRouter` preloaded with 4 models, Cost/Balanced/Quality presets, and Policy v14 live on `chat-prod`.
fn new(id_str: const u8[:] = "model-router") -> ModelRouter {
    let resolved: const u8[:] = if id_str.len > 0 { id_str } else { "model-router" };
    let initial_policy = policy_new("balanced", fallback_rule_new(true, "opus", "gpt"));
    ModelRouter {
        id_buf: buf48(resolved),
        title: buf64("Model router"),
        environment: buf48("chat-prod"),
        version_num: 14,
        models_list: default_models(),
        strategies_list: default_strategies(),
        live_policy: initial_policy,
        draft_policy: initial_policy,
        has_hovered_model: false,
        hovered_model: [],
        open_picker: OpenPicker.None,
        last_picker: OpenPicker.None,
        boot_secs: kui_ui::now_secs(),
        measured_width: 460.0,
        last_viewport_w: 0.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        events_buf: [],
    }
}

fn with_title(mr: ModelRouter, title_in: const u8[:]) -> ModelRouter {
    var out = mr;
    out.title = buf64(title_in);
    out
}

fn with_environment(mr: ModelRouter, env_in: const u8[:]) -> ModelRouter {
    var out = mr;
    out.environment = buf48(env_in);
    out
}

fn with_version(mr: ModelRouter, ver: u32) -> ModelRouter {
    var out = mr;
    out.version_num = ver;
    out
}

fn with_models(mr: ModelRouter, models_in: const RouterModel[:]) -> ModelRouter {
    var out = mr;
    var next_models: RouterModel[..16] = [];
    var idx: i64 = 0;
    while idx < models_in.len && next_models.len < MAX_MODELS {
        next_models.push(models_in[idx]);
        idx += 1;
    }
    out.models_list = next_models;
    let was_clean = policy_eq(out.draft_policy, out.live_policy);
    sanitize_fallback_rule(out.draft_policy.fallback, out.models_list);
    if was_clean {
        sanitize_fallback_rule(out.live_policy.fallback, out.models_list);
    }
    out
}

fn with_strategies(mr: ModelRouter, strategies_in: const RouterStrategy[:]) -> ModelRouter {
    var out = mr;
    var next_strats: RouterStrategy[..12] = [];
    var idx: i64 = 0;
    while idx < strategies_in.len && next_strats.len < MAX_STRATEGIES {
        next_strats.push(strategies_in[idx]);
        idx += 1;
    }
    if next_strats.len > 0 && find_strategy_idx_in(next_strats, out.live_policy.strategy_id) < 0 {
        out.live_policy.strategy_id = next_strats[0].id;
        out.draft_policy.strategy_id = next_strats[0].id;
    }
    out.strategies_list = next_strats;
    out
}

fn with_live_policy(mr: ModelRouter, policy: RouterPolicy) -> ModelRouter {
    var out = mr;
    out.live_policy = policy;
    out.draft_policy = policy;
    sanitize_fallback_rule(out.draft_policy.fallback, out.models_list);
    sanitize_fallback_rule(out.live_policy.fallback, out.models_list);
    out
}

fn with_loading(mr: ModelRouter, loading_val: bool) -> ModelRouter {
    var out = mr;
    out.loading = loading_val;
    out
}

fn with_empty(mr: ModelRouter, empty_val: bool) -> ModelRouter {
    var out = mr;
    out.empty = empty_val;
    out
}

// Getters
fn id(mr: const ModelRouter&) -> const u8[:] { mr.id_buf }
fn title(mr: const ModelRouter&) -> const u8[:] { mr.title }
fn environment(mr: const ModelRouter&) -> const u8[:] { mr.environment }
fn version(mr: const ModelRouter&) -> u32 { mr.version_num }
fn models(mr: const ModelRouter&) -> const RouterModel[:] { mr.models_list }
fn strategies(mr: const ModelRouter&) -> const RouterStrategy[:] { mr.strategies_list }
fn events(mr: const ModelRouter&) -> const ModelRouterEvent[:] { mr.events_buf }

fn drain_events(mr: ModelRouter&) -> ModelRouterEvent[..32] {
    var out: ModelRouterEvent[..32] = [];
    var idx: i64 = 0;
    while idx < mr.events_buf.len {
        out.push(mr.events_buf[idx]);
        idx += 1;
    }
    mr.events_buf = [];
    out
}

fn has_unsaved_changes(mr: const ModelRouter&) -> bool {
    !policy_eq(mr.draft_policy, mr.live_policy)
}

// Compute normalized `0.0..=100.0` shares for each model under `strategy_id` (exact Rust L390-418).
fn normalized_shares_for(
    models: const RouterModel[:],
    strategies: const RouterStrategy[:],
    strategy_id: const u8[:],
) -> f32[..16] {
    var out: f32[..16] = [];
    if models.len == 0 {
        return out;
    }
    var strat_idx = find_strategy_idx_in(strategies, strategy_id);
    if strat_idx < 0 && strategies.len > 0 {
        strat_idx = 0;
    }

    var raw: f32[..16] = [];
    var sum: f32 = 0.0;
    var mi: i64 = 0;
    while mi < models.len {
        var weight: f32 = 1.0;
        if strat_idx >= 0 {
            let st_shares = strategies[strat_idx].shares;
            var si: i64 = 0;
            while si < st_shares.len {
                if bytes_eq(st_shares[si].model_id, models[mi].id) {
                    weight = st_shares[si].weight;
                    break;
                }
                si += 1;
            }
        }
        let clamped = max(0.0, weight);
        raw.push(clamped);
        sum += clamped;
        mi += 1;
    }

    if sum <= 0.00001 {
        let even = 100.0 / (models.len as f32);
        var j: i64 = 0;
        while j < models.len {
            out.push(even);
            j += 1;
        }
    } else {
        var j: i64 = 0;
        while j < raw.len {
            out.push((raw[j] / sum) * 100.0);
            j += 1;
        }
    }
    out
}

fn normalized_shares(mr: const ModelRouter&, strategy_id: const u8[:]) -> f32[..16] {
    normalized_shares_for(mr.models_list, mr.strategies_list, strategy_id)
}

// Compute blended USD cost per 1K tokens for `strategy_id` in `f64` (exact Rust L421-428).
fn blended_cost_for(mr: const ModelRouter&, strategy_id: const u8[:]) -> f64 {
    let shares = normalized_shares_for(mr.models_list, mr.strategies_list, strategy_id);
    var total: f64 = 0.0;
    var idx: i64 = 0;
    while idx < mr.models_list.len && idx < shares.len {
        total += mr.models_list[idx].cost_per_1k * ((shares[idx] as f64) / 100.0);
        idx += 1;
    }
    total
}

// Mutators (exact Rust L431-511)
fn select_strategy(mr: ModelRouter&, strategy_id: const u8[:]) -> bool {
    if !bytes_eq(mr.draft_policy.strategy_id, strategy_id)
        && find_strategy_idx_in(mr.strategies_list, strategy_id) >= 0
    {
        mr.draft_policy.strategy_id = buf48(strategy_id);
        mr.open_picker = OpenPicker.None;
        push_event(mr, ModelRouterEvent.PolicyEdited { policy: mr.draft_policy });
        return true;
    }
    false
}

fn set_fallback_enabled(mr: ModelRouter&, enabled_val: bool) -> bool {
    if mr.draft_policy.fallback.enabled != enabled_val {
        mr.draft_policy.fallback.enabled = enabled_val;
        mr.open_picker = OpenPicker.None;
        push_event(mr, ModelRouterEvent.PolicyEdited { policy: mr.draft_policy });
        return true;
    }
    false
}

// Pick source (`from_model`) and/or target (`to_model`) fallback model (pass `""` for None).
// Automatically swaps if the newly picked side matches the opposite side.
fn set_fallback_models(
    mr: ModelRouter&,
    from_model: const u8[:],
    to_model: const u8[:],
) {
    let prev_from = mr.draft_policy.fallback.from_model;
    let prev_to = mr.draft_policy.fallback.to_model;
    if from_model.len > 0 {
        if bytes_eq(from_model, prev_to) {
            mr.draft_policy.fallback.to_model = prev_from;
        }
        mr.draft_policy.fallback.from_model = buf48(from_model);
    }
    if to_model.len > 0 {
        if bytes_eq(to_model, mr.draft_policy.fallback.from_model) {
            mr.draft_policy.fallback.from_model = prev_to;
        }
        mr.draft_policy.fallback.to_model = buf48(to_model);
    }
    mr.open_picker = OpenPicker.None;
    push_event(mr, ModelRouterEvent.PolicyEdited { policy: mr.draft_policy });
}

fn revert(mr: ModelRouter&) -> bool {
    if has_unsaved_changes(mr) {
        mr.draft_policy = mr.live_policy;
        mr.open_picker = OpenPicker.None;
        push_event(mr, ModelRouterEvent.Reverted { policy: mr.live_policy });
        return true;
    }
    false
}

fn deploy_with_lang(mr: ModelRouter&, zh: bool) -> bool {
    if !has_unsaved_changes(mr) {
        return false;
    }
    mr.version_num += 1;
    mr.live_policy = mr.draft_policy;
    mr.open_picker = OpenPicker.None;
    var msg: u8[..96] = [];
    if zh {
        format(msg, "已发布策略 v", mr.version_num, " 至 ", mr.environment);
    } else {
        format(msg, "Deployed Policy v", mr.version_num, " to ", mr.environment);
    }
    mr.has_toast = true;
    mr.toast_msg = msg;
    mr.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
    push_event(
        mr,
        ModelRouterEvent.Deployed {
            version: mr.version_num,
            policy: mr.live_policy,
        },
    );
    true
}

fn deploy(mr: ModelRouter&) -> bool {
    deploy_with_lang(mr, kui::ui_language() == kui::UiLanguage.Chinese)
}

// --- Bare Brand Artwork & Scoped Capsule Switch Helpers ---

// Matches Rust `pro_app_artwork(&m.brand, side, cx).unwrap_or_else(|| pro_icon(Sparkles, fallback, p.ink))`
// (bare vector artwork, NOT a bordered tile!).
fn render_bare_artwork(
    ui: kui_ui::Ui&,
    brand: const u8[:],
    side: f32,
    fallback_side: f32,
    ink: kgpui::Hsla,
) -> kui_ui::El {
    let art = kui::pro_app_artwork(brand);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, ink);
    }
    let bm, has_bm = kui::infer_app_brand(brand);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, ink);
    }
    kui::pro_icon(ui, kui::ProIcon.Sparkles, fallback_side, ink)
}

// Instance-scoped 34x20 capsule switch (exact pro_switch visuals & motion, keyed by `eid` not global string!).
fn render_scoped_switch(
    ui: kui_ui::Ui&,
    eid: u64,
    checked: bool,
    aria: const u8[:],
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let pos = kui::pro_phase(ui, kui_ui::eid_child(eid, "position"), checked, 0.28, 0.28);
    let tint = kui::pro_phase(ui, kui_ui::eid_child(eid, "tint"), checked, 0.22, 0.22);
    let hov = kui::pro_snappy(ui, kui_ui::eid_child(eid, "hover"), ui.is_hovered(eid));
    let pressed = ui.control_pressed(eid) && ui.is_hovered(eid);
    let extra = if rm {
        0.0
    } else {
        3.5 * kui::pro_snappy(ui, kui_ui::eid_child(eid, "stretch"), pressed)
    };
    let off_track = if p.dark { kui_ui::rgb(0x3a3a3f) } else { kui_ui::rgb(0xe2e2e2) };
    let off_hover = kui::pro_mix_color(off_track, p.ink, 0.08 * hov);
    let track_bg = kui::pro_mix_color(off_hover, p.primary, tint);
    let thumb_bg = kui::pro_mix_color(kgpui::white(), p.on_primary, tint);
    let thumb_x = 2.0 + pos * (14.0 - extra);

    let thumb = kui_ui::div(ui)
        .absolute()
        .left(thumb_x)
        .top(2.0)
        .w(16.0 + extra)
        .h(16.0)
        .rounded_full()
        .bg(thumb_bg)
        .when(!p.dark) { it.shadow_sm() };

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Switch)
        .aria_label(aria)
        .tab_index(0)
        .checked(checked)
        .relative()
        .flex_none()
        .w(34.0)
        .h(20.0)
        .rounded_full()
        .bg(track_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(thumb)
}

// --- Route Curve Sampling & Ribbon Canvas (1:1 with model_router.rs L26-63, L918-1040) ---

struct Pt2 {
    x: f32 = 0.0,
    y: f32 = 0.0,
}

// Exact 35-point (34-segment) horizontal-stem -> cubic S-bend -> horizontal-run curve.
fn sample_route_curve(
    x0: f32,
    y0: f32,
    x_elbow: f32,
    x_join: f32,
    x1: f32,
    y1: f32,
) -> Pt2[..40] {
    var pts: Pt2[..40] = [];
    // Horizontal stem from gateway (7 points, 6 segments)
    var s0: i64 = 0;
    while s0 <= 6 {
        let u = (s0 as f32) / 6.0;
        pts.push(Pt2 { x: x0 + (x_elbow - x0) * u, y: y0 });
        s0 += 1;
    }
    // Smooth cubic S-bend from (x_elbow, y0) to (x_join, y1) (20 segments)
    let span = x_join - x_elbow;
    let c1x = x_elbow + span * 0.55;
    let c2x = x_elbow + span * 0.45;
    var s1: i64 = 1;
    while s1 <= 20 {
        let t = (s1 as f32) / 20.0;
        let inv = 1.0 - t;
        let bx = inv * inv * inv * x_elbow
            + 3.0 * inv * inv * t * c1x
            + 3.0 * inv * t * t * c2x
            + t * t * t * x_join;
        let by = inv * inv * inv * y0
            + 3.0 * inv * inv * t * y0
            + 3.0 * inv * t * t * y1
            + t * t * t * y1;
        pts.push(Pt2 { x: bx, y: by });
        s1 += 1;
    }
    // Horizontal run into model endpoint (8 segments)
    var s2: i64 = 1;
    while s2 <= 8 {
        let u = (s2 as f32) / 8.0;
        pts.push(Pt2 { x: x_join + (x1 - x_join) * u, y: y1 });
        s2 += 1;
    }
    pts
}

fn push_polyline_to_path(pb: kui_ui::PathBuilder&, pts: const Pt2[:]) {
    pb.reset();
    var k: i64 = 0;
    while k < pts.len {
        let pt = kui_ui::point(pts[k].x, pts[k].y);
        if k == 0 {
            pb.move_to(pt);
        } else {
            pb.line_to(pt);
        }
        k += 1;
    }
}

fn build_ribbon_canvas(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    sp_shares: const f32[:],
    fades: const f32[:],
    hovs: const f32[:],
    route_cols: const kgpui::Hsla[:],
    flow_w: f32,
    flow_h: f32,
    label_col_w: f32,
    card_bg: kgpui::Hsla,
    elapsed_s: f32,
    rm: bool,
) -> kui_ui::El {
    let end_x = max(90.0, flow_w - label_col_w - 10.0);
    let start_x: f32 = 6.0;
    let elbow_x = max(28.0, end_x * 0.27);
    let join_x = max(elbow_x + 24.0, end_x * 0.56);
    let mid_y = flow_h * 0.5;
    let count = sp_shares.len;
    let span_rows: f32 = if count > 1 { count - 1 } else { 0.0 };
    let top0 = mid_y - (span_rows * ROW_PITCH) * 0.5;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    var idx: i64 = 0;
    while idx < count {
        let y1 = top0 + idx * ROW_PITCH;
        let share = max(0.0, sp_shares[idx]);
        let col = if idx < route_cols.len { route_cols[idx] } else { p.blue };
        let fade = if idx < fades.len { fades[idx] } else { 1.0 };
        let hov = if idx < hovs.len { hovs[idx] } else { 0.0 };

        let pts = sample_route_curve(start_x, mid_y, elbow_x, join_x, end_x, y1);
        let raw_bw = 2.2 + share * 0.22 + 1.2 * hov;
        let band_w = clamp(raw_bw, 2.2, 17.5);

        // 1) Outer soft share-proportional ribbon band
        push_polyline_to_path(pb, pts);
        pb.stroke_into(dl, band_w, col.opacity((0.16 + 0.08 * hov) * fade), false);

        // 2) Crisp centerline with soft AA feather underlay (`line_aa` + `line`)
        push_polyline_to_path(pb, pts);
        pb.stroke_into(dl, 2.6 + 0.55 * hov, col.opacity((0.14 + 0.10 * hov) * fade), false);
        push_polyline_to_path(pb, pts);
        pb.stroke_into(dl, 1.25 + 0.55 * hov, col.opacity((0.42 + 0.28 * hov) * fade), false);

        // 3) Traveling streaks of light scaled to share %
        if !rm && share > 1.0 && pts.len >= 2 {
            let speed: f32 = 0.55 + (share / 100.0) * 0.65;
            let n_streaks: i64 = if share >= 35.0 { 2 } else { 1 };
            let total_segs = (pts.len - 1) as f32;
            var s_idx: i64 = 0;
            while s_idx < n_streaks {
                let raw_phase = elapsed_s * speed + idx * 0.23 + s_idx * 0.5;
                let phase = frac_f32(raw_phase);
                let head = phase * total_segs;
                let span_s: f32 = 6.5;
                let env = kui_ui::clamp01(sin(phase * PI_F));
                var k: i64 = 0;
                while k < pts.len - 1 {
                    let mid = (k as f32) + 0.5;
                    let dist = abs(mid - head);
                    if dist <= span_s {
                        let fall = kui_ui::clamp01(1.0 - dist / span_s);
                        let alpha = fall * fall * env * fade;
                        pb.reset();
                        pb.move_to(kui_ui::point(pts[k].x, pts[k].y));
                        pb.line_to(kui_ui::point(pts[k + 1].x, pts[k + 1].y));
                        pb.stroke_into(dl, 2.4, col.opacity(0.88 * alpha), false);
                    }
                    k += 1;
                }
                s_idx += 1;
            }
        }

        // 4) Solid endpoint dot
        pb.reset();
        pb.add_circle(end_x, y1, 3.5, 14);
        pb.fill_into(dl, col.opacity(fade));
        pb.reset();
        pb.add_circle(end_x, y1, 3.5, 14);
        pb.stroke_into(dl, 1.5, card_bg, true);

        idx += 1;
    }

    // Gateway origin hollow port on left
    pb.reset();
    pb.add_circle(start_x, mid_y, 4.0, 14);
    pb.fill_into(dl, card_bg);
    pb.reset();
    pb.add_circle(start_x, mid_y, 4.0, 14);
    pb.stroke_into(dl, 1.5, p.muted, true);

    kui_ui::canvas_el(ui, flow_w, flow_h, dl.vertices)
}

// --- Focus Detection, Clicks, Hover & Keyboard Dispatch (1:1 with model_router.rs) ---

fn is_router_focused(mr: const ModelRouter&, ui: const kui_ui::Ui&, base: u64) -> bool {
    let f = ui.focused_eid;
    if f == 0 { return false; }
    if f == base || f == card_frame_eid(base)
        || f == strat_tabs_eid(base)
        || f == fb_sw_eid(base)
        || f == pick_from_eid(base) || f == pick_to_eid(base)
        || f == fb_menu_eid(base)
        || f == revert_btn_eid(base) || f == deploy_btn_eid(base)
        || f == restore_mr_eid(base)
    {
        return true;
    }
    var si: i64 = 0;
    while si < mr.strategies_list.len {
        if f == stab_eid(base, mr.strategies_list[si].id) { return true; }
        si += 1;
    }
    var mi: i64 = 0;
    while mi < mr.models_list.len {
        if f == fb_opt_eid(base, mr.models_list[mi].id)
            || f == rrow_eid(base, mr.models_list[mi].id)
            || f == flbl_eid(base, mr.models_list[mi].id)
        {
            return true;
        }
        mi += 1;
    }
    false
}

fn is_strategy_tab_focused(mr: const ModelRouter&, ui: const kui_ui::Ui&, base: u64) -> bool {
    let f = ui.focused_eid;
    if f == 0 { return false; }
    var si: i64 = 0;
    while si < mr.strategies_list.len {
        if f == stab_eid(base, mr.strategies_list[si].id) { return true; }
        si += 1;
    }
    false
}

fn cycle_strategy(mr: ModelRouter&, ui: kui_ui::Ui&, base: u64, delta: i64) {
    let n = mr.strategies_list.len;
    if n <= 0 { return; }
    let cur = find_strategy_idx_in(mr.strategies_list, mr.draft_policy.strategy_id);
    if cur < 0 { return; }
    let next_idx = (cur + n + delta) % n;
    let next_id = mr.strategies_list[next_idx].id;
    let was_tab = is_strategy_tab_focused(mr, ui, base);
    if select_strategy(mr, next_id) {
        if was_tab {
            ui.set_focus(stab_eid(base, next_id), true);
        }
        ui.request_animation_frame();
    }
}

fn update_interactions(mr: ModelRouter&, ui: kui_ui::Ui&, base: u64, zh: bool) {
    // 1. Live hover detection on route table rows & ribbon model labels
    var found_hov: i64 = -1;
    var hi: i64 = 0;
    while hi < mr.models_list.len {
        let mid = mr.models_list[hi].id;
        if ui.is_hovered(rrow_eid(base, mid)) || ui.is_hovered(flbl_eid(base, mid)) {
            found_hov = hi;
            break;
        }
        hi += 1;
    }
    if found_hov >= 0 {
        mr.has_hovered_model = true;
        mr.hovered_model = mr.models_list[found_hov].id;
    } else {
        mr.has_hovered_model = false;
        mr.hovered_model = [];
    }

    // 2. Track whether a left click happened this frame (for outside-click popover close)
    var saw_left_release = false;
    var ei: i64 = 0;
    while ei < ui.events.len {
        let ev = ui.events[ei];
        if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
            saw_left_release = true;
        }
        ei += 1;
    }

    let was_picker_open = mr.open_picker != OpenPicker.None;
    var handled_click = false;

    // 3. Fallback picker option clicks (overlay priority above rows/triggers)
    if was_picker_open {
        var oi: i64 = 0;
        while oi < mr.models_list.len {
            let mid = mr.models_list[oi].id;
            if ui.was_clicked(fb_opt_eid(base, mid)) {
                match mr.open_picker {
                    From => { set_fallback_models(mr, mid, ""); },
                    To => { set_fallback_models(mr, "", mid); },
                    None => {},
                }
                ui.request_animation_frame();
                handled_click = true;
                break;
            }
            oi += 1;
        }
    }

    // 4. Fallback From / To trigger buttons
    if !handled_click && ui.was_clicked(pick_from_eid(base)) {
        if mr.open_picker == OpenPicker.From {
            mr.open_picker = OpenPicker.None;
        } else {
            mr.last_picker = OpenPicker.From;
            mr.open_picker = OpenPicker.From;
        }
        ui.request_animation_frame();
        handled_click = true;
    } else if !handled_click && ui.was_clicked(pick_to_eid(base)) {
        if mr.open_picker == OpenPicker.To {
            mr.open_picker = OpenPicker.None;
        } else {
            mr.last_picker = OpenPicker.To;
            mr.open_picker = OpenPicker.To;
        }
        ui.request_animation_frame();
        handled_click = true;
    }

    // 5. Fallback enable/disable switch
    if !handled_click && ui.was_clicked(fb_sw_eid(base)) {
        let _ = set_fallback_enabled(mr, !mr.draft_policy.fallback.enabled);
        ui.request_animation_frame();
        handled_click = true;
    }

    // 6. Strategy preset tab clicks
    if !handled_click {
        var si: i64 = 0;
        while si < mr.strategies_list.len {
            let sid = mr.strategies_list[si].id;
            if ui.was_clicked(stab_eid(base, sid)) {
                let _ = select_strategy(mr, sid);
                ui.request_animation_frame();
                handled_click = true;
                break;
            }
            si += 1;
        }
    }

    // 7. Footer Revert & Deploy buttons
    if !handled_click && ui.was_clicked(revert_btn_eid(base)) {
        if revert(mr) {
            ui.request_animation_frame();
        }
        handled_click = true;
    } else if !handled_click && ui.was_clicked(deploy_btn_eid(base)) {
        if deploy_with_lang(mr, zh) {
            ui.request_animation_frame();
        }
        handled_click = true;
    }

    // 8. Click-outside closes open fallback picker (ignoring clicks on popover menu body itself)
    if !handled_click && was_picker_open && mr.open_picker != OpenPicker.None {
        let hit_menu = ui.clicked_eid == fb_menu_eid(base);
        if !hit_menu && (saw_left_release || ui.clicked_eid != 0) {
            mr.open_picker = OpenPicker.None;
            ui.request_animation_frame();
        }
    }

    // 9. Keyboard handlers (`Escape` closes picker, `Left`/`Right` cycle strategies,
    //    plus lowercase `return`/`space` activation fallback if dispatch didn't already click)
    let focused_here = is_router_focused(mr, ui, base);
    var ki: i64 = 0;
    while ki < ui.events.len {
        let ev = ui.events[ki];
        if ev.kind == kui_ui::UiEventKind.KeyDown && !ev.meta && !ev.ctrl && !ev.alt {
            let kn = ui.event_key_name(ev);
            if key_is_escape(kn) && mr.open_picker != OpenPicker.None {
                mr.open_picker = OpenPicker.None;
                ui.request_animation_frame();
            } else if key_is_left(kn) && mr.open_picker == OpenPicker.None && focused_here {
                cycle_strategy(mr, ui, base, -1);
            } else if key_is_right(kn) && mr.open_picker == OpenPicker.None && focused_here {
                cycle_strategy(mr, ui, base, 1);
            } else if !handled_click && ui.clicked_eid == 0 && key_is_activate(kn) && focused_here {
                let f = ui.focused_eid;
                if f == fb_sw_eid(base) {
                    let _ = set_fallback_enabled(mr, !mr.draft_policy.fallback.enabled);
                    ui.request_animation_frame();
                } else if f == pick_from_eid(base) {
                    mr.open_picker = if mr.open_picker == OpenPicker.From { OpenPicker.None } else { OpenPicker.From };
                    if mr.open_picker != OpenPicker.None { mr.last_picker = mr.open_picker; }
                    ui.request_animation_frame();
                } else if f == pick_to_eid(base) {
                    mr.open_picker = if mr.open_picker == OpenPicker.To { OpenPicker.None } else { OpenPicker.To };
                    if mr.open_picker != OpenPicker.None { mr.last_picker = mr.open_picker; }
                    ui.request_animation_frame();
                } else if f == revert_btn_eid(base) {
                    let _ = revert(mr);
                    ui.request_animation_frame();
                } else if f == deploy_btn_eid(base) {
                    let _ = deploy_with_lang(mr, zh);
                    ui.request_animation_frame();
                } else {
                    var s_i: i64 = 0;
                    while s_i < mr.strategies_list.len {
                        let sid = mr.strategies_list[s_i].id;
                        if f == stab_eid(base, sid) {
                            let _ = select_strategy(mr, sid);
                            ui.request_animation_frame();
                            break;
                        }
                        s_i += 1;
                    }
                    if mr.open_picker != OpenPicker.None {
                        var m_i: i64 = 0;
                        while m_i < mr.models_list.len {
                            let mid = mr.models_list[m_i].id;
                            if f == fb_opt_eid(base, mid) {
                                match mr.open_picker {
                                    From => { set_fallback_models(mr, mid, ""); },
                                    To => { set_fallback_models(mr, "", mid); },
                                    None => {},
                                }
                                ui.request_animation_frame();
                                break;
                            }
                            m_i += 1;
                        }
                    }
                }
            }
        }
        ki += 1;
    }
}

// --- Extracted Loop-Bearing UI Builders (`libtcc -O2` Safe, Dynamic Slices) ---

fn build_strategy_tabs(
    ui: kui_ui::Ui&,
    base: u64,
    strategies: const RouterStrategy[:],
    active_sid: const u8[:],
    fill_bg: kgpui::Hsla,
    strat_pill_bg: kgpui::Hsla,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let tabs_surface = strat_tabs_eid(base);
    var active_eid: u64 = 0;
    var ai: i64 = 0;
    while ai < strategies.len {
        if bytes_eq(strategies[ai].id, active_sid) {
            active_eid = stab_eid(base, strategies[ai].id);
            break;
        }
        ai += 1;
    }
    if active_eid == 0 && strategies.len > 0 {
        active_eid = stab_eid(base, strategies[0].id);
    }

    var strip = kui_ui::div(ui)
        .id_u64(tabs_surface)
        .role(kgpui::Role.TabList)
        .relative()
        .p(2.0)
        .rounded(8.0)
        .bg(fill_bg)
        .border_1()
        .border_color(p.line)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(2.0);

    if active_eid != 0 {
        strip = strip.child(kui::pro_pill_indicator(
            ui,
            tabs_surface,
            active_eid,
            6.0,
            strat_pill_bg,
            p.line,
            !p.dark,
        ));
    }

    var si: i64 = 0;
    while si < strategies.len {
        let strat_id = strategies[si].id;
        let active = bytes_eq(strat_id, active_sid);
        let tab_id = stab_eid(base, strat_id);
        let hovered = ui.is_hovered(tab_id);
        let lbl = localize_label(strategies[si].label, zh);
        let fg_col = if active || hovered { p.strong } else { p.text };

        strip = strip.child(
            kui_ui::div(ui)
                .id_u64(tab_id)
                .role(kgpui::Role.RadioButton)
                .aria_label(lbl)
                .selected(active)
                .tab_index(if active { 0 } else { -1 })
                .relative()
                .h(26.0)
                .px_pad(10.0)
                .rounded(6.0)
                .focus_ring(p.focus)
                .cursor_pointer()
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(fg_col)
                        .whitespace_nowrap(),
                ),
        );
        si += 1;
    }

    strip
}

fn append_flow_labels(
    stage_in: kui_ui::El,
    ui: kui_ui::Ui&,
    base: u64,
    models: const RouterModel[:],
    fades: const f32[:],
    flow_h: f32,
    label_col_w: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    var stage = stage_in;
    let span_rows: f32 = if models.len > 1 { models.len - 1 } else { 0.0 };
    let top0 = flow_h * 0.5 - (span_rows * ROW_PITCH) * 0.5;
    var idx: i64 = 0;
    while idx < models.len {
        let y1 = top0 + idx * ROW_PITCH;
        let fade = if idx < fades.len { fades[idx] } else { 1.0 };
        let mid = models[idx].id;
        stage = stage.child(
            kui_ui::div(ui)
                .id_u64(flbl_eid(base, mid))
                .absolute()
                .right(0.0)
                .top(y1 - 11.0)
                .w(label_col_w)
                .h(22.0)
                .cursor_pointer()
                .opacity(fade)
                .flex_row()
                .items_center()
                .gap(7.0)
                .child(render_bare_artwork(ui, models[idx].brand, 14.0, 13.0, p.ink))
                .child(
                    kui_ui::text_el(ui, models[idx].name)
                        .flex_1()
                        .min_w_0()
                        .truncate()
                        .text_size(12.5)
                        .text_color(p.ink),
                ),
        );
        idx += 1;
    }
    stage
}

fn build_routes_table(
    ui: kui_ui::Ui&,
    base: u64,
    models: const RouterModel[:],
    shares: const f32[:],
    fades: const f32[:],
    hovs: const f32[:],
    route_cols: const kgpui::Hsla[:],
    has_hov_model: bool,
    hov_model_id: const u8[:],
    compact: bool,
    fill_bg: kgpui::Hsla,
    track_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var head = kui_ui::div(ui)
        .id_u64(r_head_eid(base))
        .role(kgpui::Role.Row)
        .w_full()
        .h(28.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Routes", "路由分布"))
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w(80.0)
                .flex_none()
                .flex_row()
                .justify_end()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Share", "流量占比"))
                        .text_size(11.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );

    if !compact {
        head = head.child(
            kui_ui::div(ui)
                .w(52.0)
                .flex_none()
                .flex_row()
                .justify_end()
                .child(
                    kui_ui::text_el(ui, "p95")
                        .text_size(11.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }

    head = head.child(
        kui_ui::div(ui)
            .w(66.0)
            .flex_none()
            .flex_row()
            .justify_end()
            .child(
                kui_ui::text_el(ui, "$ / 1K")
                    .text_size(11.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            ),
    );

    var table = kui_ui::div(ui)
        .id_u64(routes_tbl_eid(base))
        .role(kgpui::Role.Table)
        .w_full()
        .flex_col()
        .child(head);

    var idx: i64 = 0;
    while idx < models.len {
        let mid = models[idx].id;
        let pct = if idx < shares.len { shares[idx] } else { 0.0 };
        let col = if idx < route_cols.len { route_cols[idx] } else { p.blue };
        let fade = if idx < fades.len { fades[idx] } else { 1.0 };
        let hov_amt = if idx < hovs.len { hovs[idx] } else { 0.0 };
        let is_hov = has_hov_model && bytes_eq(hov_model_id, mid);

        let pct_shown, pct_dy = kui::pro_rolling_value(ui, spct_eid(base, mid), pct);
        let cost_shown, cost_dy = kui::pro_rolling_value(ui, rcost_eid(base, mid), models[idx].cost_per_1k);

        var name_col = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_row()
            .items_center()
            .gap(7.0)
            .child(kui_ui::div(ui).size(7.0).rounded_full().bg(col).flex_none())
            .child(render_bare_artwork(ui, models[idx].brand, 14.0, 13.0, p.ink))
            .child(
                kui_ui::text_el(ui, models[idx].name)
                    .truncate()
                    .text_size(13.0)
                    .text_color(p.ink),
            );

        if is_hov && !compact && models[idx].provider.len > 0 {
            name_col = name_col.child(
                kui_ui::text_el(ui, models[idx].provider)
                    .text_size(11.5)
                    .text_color(p.muted)
                    .whitespace_nowrap()
                    .flex_none(),
            );
        }

        let share_col = kui_ui::div(ui)
            .w(80.0)
            .flex_none()
            .flex_row()
            .items_center()
            .justify_end()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .w(28.0)
                    .flex_none()
                    .child(kui::pro_spring_bar_keyed(
                        ui,
                        sbar_eid(base, mid),
                        pct / 100.0,
                        col,
                        track_bg,
                        4.0,
                        2.0,
                    )),
            )
            .child(
                kui_ui::div(ui)
                    .w(32.0)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, format_pct0(pct_shown))
                            .relative()
                            .top(pct_dy)
                            .text_size(12.0)
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    ),
            );

        var row = kui_ui::div(ui)
            .id_u64(rrow_eid(base, mid))
            .role(kgpui::Role.Row)
            .h(32.0)
            .px_pad(4.0)
            .ml(-4.0)
            .mr(-4.0)
            .rounded(6.0)
            .bg(fill_bg.opacity(fill_bg.a * hov_amt))
            .opacity(fade)
            .flex_row()
            .items_center()
            .child(name_col)
            .child(share_col);

        if !compact {
            let p95_shown, p95_dy = kui::pro_rolling_value(ui, rp95_eid(base, mid), models[idx].p95_secs);
            row = row.child(
                kui_ui::div(ui)
                    .w(52.0)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, format_secs2(p95_shown))
                            .relative()
                            .top(p95_dy)
                            .text_size(12.0)
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    ),
            );
        }

        row = row.child(
            kui_ui::div(ui)
                .w(66.0)
                .flex_none()
                .flex_row()
                .justify_end()
                .child(
                    kui_ui::text_el(ui, format_usd4(cost_shown))
                        .relative()
                        .top(cost_dy)
                        .text_size(12.0)
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );

        table = table.child(row);
        idx += 1;
    }

    table
}

fn build_picker_button(
    ui: kui_ui::Ui&,
    eid: u64,
    model: const RouterModel&,
    aria_prefix: const u8[:],
    is_open: bool,
    ultra_narrow: bool,
    card_bg: kgpui::Hsla,
    sel_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var aria_buf: u8[..96] = [];
    format(aria_buf, aria_prefix, ": ", model.name);

    let bdr_col = if is_open { p.focus } else { p.line_strong };
    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria_buf)
        .expanded(is_open)
        .tab_index(0)
        .cursor_pointer()
        .h(26.0)
        .px_pad(7.0)
        .rounded(7.0)
        .bg(card_bg)
        .hover_bg(sel_bg)
        .border_1()
        .border_color(bdr_col)
        .focus_ring(p.focus)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(render_bare_artwork(ui, model.brand, 13.5, 12.0, p.ink));

    if !ultra_narrow {
        btn = btn.child(
            kui_ui::text_el(ui, model.name)
                .max_w(108.0)
                .truncate()
                .text_size(12.0)
                .text_color(p.ink),
        );
    }

    btn.child(kui::pro_icon(ui, kui::ProIcon.ChevronDown, 11.0, p.muted))
}

fn build_picker_popover_menu(
    ui: kui_ui::Ui&,
    base: u64,
    models: const RouterModel[:],
    cur_model_id: const u8[:],
    sel_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let menu_bg = if p.dark { kui_ui::rgb(0x232326) } else { kui_ui::rgb(0xffffff) };
    var list = kui_ui::div(ui)
        .id_u64(fb_menu_eid(base))
        .role(kgpui::Role.ListBox)
        .aria_label(kui::tr(ui, "Select fallback model", "选择回退模型"))
        .w(196.0)
        .p(4.0)
        .rounded(9.0)
        .bg(menu_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(2.0);

    var idx: i64 = 0;
    while idx < models.len {
        let mid = models[idx].id;
        let sel = bytes_eq(mid, cur_model_id);
        var opt = kui_ui::div(ui)
            .id_u64(fb_opt_eid(base, mid))
            .role(kgpui::Role.ListBoxOption)
            .aria_label(models[idx].name)
            .selected(sel)
            .tab_index(0)
            .cursor_pointer()
            .w_full()
            .h(28.0)
            .px_pad(8.0)
            .rounded(6.0)
            .bg(if sel { sel_bg } else { kgpui::transparent_black() })
            .hover_bg(sel_bg)
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .gap(7.0)
            .child(render_bare_artwork(ui, models[idx].brand, 13.5, 12.0, p.ink))
            .child(
                kui_ui::text_el(ui, models[idx].name)
                    .flex_1()
                    .min_w_0()
                    .truncate()
                    .text_size(12.0)
                    .text_color(p.ink),
            );

        if sel {
            opt = opt.child(kui::pro_check_draw(ui, fb_chk_eid(base, mid), true, 13.0, false, p.ink));
        }

        list = list.child(opt);
        idx += 1;
    }

    list
}

fn build_fallback_section(
    mr: ModelRouter&,
    ui: kui_ui::Ui&,
    base: u64,
    ultra_narrow: bool,
    card_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    sel_bg: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let fb_on = mr.draft_policy.fallback.enabled;
    let from_i_raw = find_model_idx_in(mr.models_list, mr.draft_policy.fallback.from_model);
    let to_i_raw = find_model_idx_in(mr.models_list, mr.draft_policy.fallback.to_model);
    let from_i = if from_i_raw >= 0 { from_i_raw } else { 0 };
    let to_i = if to_i_raw >= 0 { to_i_raw } else { 1 };

    let fb_controls_op = kui::pro_spring_f32(
        ui,
        fb_on_op_eid(base),
        if fb_on { 1.0 } else { 0.42 },
        0.20,
    );

    let sw_el = render_scoped_switch(
        ui,
        fb_sw_eid(base),
        fb_on,
        kui::tr(ui, "Fallback", "启用失败回退"),
        rm,
        p,
    );

    let pick_from_el = build_picker_button(
        ui,
        pick_from_eid(base),
        mr.models_list[from_i],
        kui::tr(ui, "If this model fails", "若此模型失败"),
        mr.open_picker == OpenPicker.From,
        ultra_narrow,
        card_bg,
        sel_bg,
        p,
    );

    let pick_to_el = build_picker_button(
        ui,
        pick_to_eid(base),
        mr.models_list[to_i],
        kui::tr(ui, "Retry on", "重试于"),
        mr.open_picker == OpenPicker.To,
        ultra_narrow,
        card_bg,
        sel_bg,
        p,
    );

    let fallback_bar = kui_ui::div(ui)
        .id_u64(fb_bar_eid(base))
        .relative()
        .w_full()
        .min_h(42.0)
        .px_pad(10.0)
        .py_pad(7.0)
        .rounded(10.0)
        .bg(fill_bg)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(sw_el)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Fallback", "自动回退"))
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .opacity(fb_controls_op)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(pick_from_el)
                .child(kui::pro_icon(ui, kui::ProIcon.ArrowRight, 13.0, p.muted))
                .child(pick_to_el),
        );

    // Floating 196px `Role.ListBox` popover anchored ABOVE the fallback bar via 0px anchor + `.overlay()` (zero layout jump!)
    let picker_open = mr.open_picker != OpenPicker.None;
    let picker_which = if picker_open { mr.open_picker } else { mr.last_picker };
    let pop_amt = kui::pro_phase(ui, fb_menu_pres_eid(base), picker_open, 0.20, 0.15);

    var wrap = kui_ui::div(ui).w_full().flex_col();
    if picker_which != OpenPicker.None && (picker_open || pop_amt > 0.002) {
        let cur_id: const u8[:] = match picker_which {
            From => mr.draft_policy.fallback.from_model,
            To => mr.draft_policy.fallback.to_model,
            None => "",
        };
        let menu_el = build_picker_popover_menu(ui, base, mr.models_list, cur_id, sel_bg, p);
        let dy = 5.0 * (1.0 - pop_amt);
        let vis_op = if picker_open && pop_amt < 0.02 { 0.02 } else { pop_amt };

        let floating = kui_ui::div(ui)
            .absolute()
            .overlay()
            .z_index(20)
            .right(0.0)
            .bottom(6.0)
            .child(
                kui_ui::div(ui)
                    .relative()
                    .top(dy)
                    .opacity(vis_op)
                    .child(menu_el),
            );
        wrap = wrap.child(kui_ui::div(ui).relative().w_full().h(0.0).child(floating));
    }

    wrap.child(fallback_bar)
}

// --- Loading Skeleton & Empty States (1:1 with model_router.rs L558-624) ---

fn render_loading_state(
    mr: ModelRouter&,
    ui: kui_ui::Ui&,
    base: u64,
    card_w: f32,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let now = kui_ui::now_secs();
    if mr.boot_secs < 0.0 || now < mr.boot_secs {
        mr.boot_secs = now;
    }
    let phase = ((now - mr.boot_secs) as f32) * 0.9;
    if !rm {
        ui.request_animation_frame();
    }
    let bar_max = max(80.0, min(card_w, 500.0) - 38.0);

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .max_w(500.0)
                .p(18.0)
                .rounded(14.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .flex_col()
                .gap(14.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(160.0, bar_max), 20.0, 6.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(240.0, bar_max), 32.0, 6.0, phase + 0.1))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(440.0, bar_max), 136.0, 10.0, phase + 0.2).w_full())
                .child(kui::pro_skeleton_bar_shimmer(ui, min(440.0, bar_max), 128.0, 8.0, phase + 0.3).w_full()),
        )
}

fn render_empty_state(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
) -> kui_ui::El {
    let cta_lbl = kui::tr(ui, "Load sample router", "加载示例路由");
    let cta_btn = kui_ui::div(ui)
        .id_u64(restore_mr_eid(base))
        .role(kgpui::Role.Button)
        .aria_label(cta_lbl)
        .tab_index(0)
        .h(30.0)
        .px_pad(12.0)
        .rounded(7.0)
        .bg(p.primary)
        .hover_bg(kui::pro_mix_color(p.primary, p.on_primary, 0.12))
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, cta_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(p.on_primary)
                .whitespace_nowrap(),
        );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(empty_eid(base))
                .w_full()
                .max_w(500.0)
                .p(28.0)
                .rounded(14.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(10.0)
                .child(
                    kui_ui::div(ui)
                        .size(40.0)
                        .rounded(kui::surface_radius())
                        .bg(p.subtle)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_icon(ui, kui::ProIcon.Sliders, 20.0, p.muted)),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "No models to route to", "暂无可路由模型"))
                        .text_size(14.0)
                        .font_medium()
                        .text_color(p.ink)
                        .text_center(),
                )
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Add candidate models and traffic strategies to configure gateway routing.",
                            "添加候选模型与分流策略后即可预览网关流量分配与混合成本。",
                        ),
                    )
                    .text_size(13.0)
                    .text_color(p.muted)
                    .text_center(),
                )
                .child(cta_btn),
        )
}

// --- Spring Sampling Helpers (Cleanly Extracted for libtcc -O2 Safety) ---

fn sample_spring_shares(
    ui: kui_ui::Ui&,
    base: u64,
    shares: const f32[:],
) -> f32[..16] {
    var out: f32[..16] = [];
    var idx: i64 = 0;
    while idx < shares.len {
        out.push(kui::pro_spring_f32(ui, band_sp_eid(base, idx), shares[idx], 0.38));
        idx += 1;
    }
    out
}

fn sample_model_fades(
    ui: kui_ui::Ui&,
    base: u64,
    models: const RouterModel[:],
    has_hov: bool,
    hov_id: const u8[:],
) -> f32[..16] {
    var out: f32[..16] = [];
    var idx: i64 = 0;
    while idx < models.len {
        let dimmed = has_hov && !bytes_eq(hov_id, models[idx].id);
        let target: f32 = if dimmed { 0.30 } else { 1.0 };
        out.push(kui::pro_spring_f32(ui, m_fade_eid(base, models[idx].id), target, 0.22));
        idx += 1;
    }
    out
}

fn sample_model_hovs(
    ui: kui_ui::Ui&,
    base: u64,
    models: const RouterModel[:],
    has_hov: bool,
    hov_id: const u8[:],
) -> f32[..16] {
    var out: f32[..16] = [];
    var idx: i64 = 0;
    while idx < models.len {
        let is_hov = has_hov && bytes_eq(hov_id, models[idx].id);
        let target: f32 = if is_hov { 1.0 } else { 0.0 };
        out.push(kui::pro_spring_f32(ui, m_hov_eid(base, models[idx].id), target, 0.18));
        idx += 1;
    }
    out
}

fn resolve_route_colors(
    models: const RouterModel[:],
    p: kui::ProPalette,
) -> kgpui::Hsla[..16] {
    var out: kgpui::Hsla[..16] = [];
    var idx: i64 = 0;
    while idx < models.len {
        out.push(model_route_color(idx, models[idx], p));
        idx += 1;
    }
    out
}

// --- Main Render Entry Points (1:1 with model_router.rs L553-1667) ---

fn render(mr: ModelRouter&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let base = router_base_eid(mr.id_buf);

    // Measure card width dynamically (1:1 with Rust L631-634, L1643-1657)
    let had_vp = mr.last_viewport_w > 10.0;
    let vp_changed = ui.viewport_w > 10.0 && abs(ui.viewport_w - mr.last_viewport_w) > 1.0;
    let measured_card = ui.bounds_of(card_frame_eid(base)).size.width;
    let raw_card_w: f32 = if !vp_changed && measured_card > 10.0 {
        if abs(mr.measured_width - measured_card) > 1.0 {
            mr.measured_width = measured_card;
            if !rm { ui.request_animation_frame(); }
        }
        measured_card
    } else if ui.viewport_w > 10.0 {
        mr.last_viewport_w = ui.viewport_w;
        let est = min(492.0, ui.viewport_w);
        mr.measured_width = est;
        if had_vp && vp_changed && !rm { ui.request_animation_frame(); }
        est
    } else {
        mr.measured_width
    };
    let card_w = max(300.0, raw_card_w);

    if mr.loading {
        return render_loading_state(mr, ui, base, card_w, rm, p);
    }

    // Handle Empty-state CTA click before empty gate so clicking restores immediately on the same frame
    if (mr.empty || mr.models_list.len == 0) && ui.was_clicked(restore_mr_eid(base)) {
        mr.empty = false;
        mr.models_list = default_models();
        if mr.strategies_list.len == 0 {
            mr.strategies_list = default_strategies();
        }
        sanitize_fallback_rule(mr.draft_policy.fallback, mr.models_list);
        sanitize_fallback_rule(mr.live_policy.fallback, mr.models_list);
        ui.request_animation_frame();
    }

    if mr.empty || mr.models_list.len == 0 {
        return render_empty_state(ui, base, p);
    }

    // Interactions (hover, clicks, outside-click picker close, keyboard)
    update_interactions(mr, ui, base, zh);

    if mr.boot_secs < 0.0 {
        mr.boot_secs = kui_ui::now_secs();
    }
    let elapsed_s = max(0.0, (kui_ui::now_secs() - mr.boot_secs) as f32);
    if !rm {
        ui.request_animation_frame();
    }

    let compact = card_w < 440.0;
    let ultra_narrow = card_w < 380.0;

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.04) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.03) };
    let sel_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.09) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.06) };
    let track_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.07) };
    let strat_pill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.11) } else { card_bg };

    let shares = normalized_shares(mr, mr.draft_policy.strategy_id);
    let draft_cost = blended_cost_for(mr, mr.draft_policy.strategy_id);
    let live_cost = blended_cost_for(mr, mr.live_policy.strategy_id);
    let pct_delta: f64 = if live_cost > 0.000000001 {
        ((draft_cost - live_cost) / live_cost) * 100.0
    } else {
        0.0
    };
    let dirty = has_unsaved_changes(mr);

    if mr.open_picker != OpenPicker.None {
        mr.last_picker = mr.open_picker;
    }

    // Spring-smoothed ribbon shares and per-model hover spotlight opacities
    let spring_shares = sample_spring_shares(ui, base, shares);
    let model_fades = sample_model_fades(ui, base, mr.models_list, mr.has_hovered_model, mr.hovered_model);
    let model_hovs = sample_model_hovs(ui, base, mr.models_list, mr.has_hovered_model, mr.hovered_model);
    let route_colors = resolve_route_colors(mr.models_list, p);

    // 1. Header Row (1:1 with model_router.rs L718-749)
    let title_txt = localize_label(mr.title, zh);
    let head_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, title_txt)
                .flex_1()
                .min_w_0()
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .truncate(),
        )
        .child(
            kui_ui::div(ui)
                .h(24.0)
                .px_pad(8.0)
                .rounded(6.0)
                .bg(fill_bg)
                .border_1()
                .border_color(p.line)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::div(ui).size(6.0).rounded_full().bg(p.green))
                .child(
                    kui_ui::text_el(ui, mr.environment)
                        .text_size(12.0)
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );

    // 2. Blended Cost + Rolling Delta Badge + Strategy Preset Switcher (1:1 with L751-900)
    let delta_badge = if abs(pct_delta) < 0.5 {
        kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.muted))
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Live policy", "当前线上策略"))
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            )
    } else {
        let cheaper = pct_delta < 0.0;
        let sign: const u8[:] = if pct_delta > 0.0 { "+" } else { "-" };
        let sfx = kui::tr(ui, "% vs live", "% 对比线上");
        let badge_fg = if cheaper { p.green_ink } else { p.red_ink };
        let badge_bg = if cheaper { p.green_soft } else { p.red_soft };
        let rolled_delta, delta_dy = kui::pro_rolling_value(ui, cost_delta_eid(base), abs(pct_delta));
        kui_ui::div(ui)
            .h(19.0)
            .px_pad(6.0)
            .rounded(5.0)
            .bg(badge_bg)
            .flex_none()
            .flex_row()
            .items_center()
            .child(
                kui_ui::text_el(ui, format_delta_badge(sign, rolled_delta, sfx))
                    .relative()
                    .top(delta_dy)
                    .text_size(11.5)
                    .font_medium()
                    .text_color(badge_fg)
                    .whitespace_nowrap(),
            )
    };

    let rolled_cost, cost_dy = kui::pro_rolling_value(ui, blended_cost_eid(base), draft_cost);
    let cost_block = kui_ui::div(ui)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Blended cost", "混合推理成本"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(delta_badge),
        )
        .child(
            el_items_baseline(
                kui_ui::div(ui)
                    .flex_row()
                    .gap(6.0)
                    .child(
                        kui_ui::text_el(ui, format_usd4(rolled_cost))
                            .relative()
                            .top(cost_dy)
                            .text_size(22.0)
                            .font_semibold()
                            .text_color(p.strong)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "/ 1K tokens", "/ 千 Token"))
                            .text_size(12.0)
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    ),
            ),
        );

    let strat_tabs = build_strategy_tabs(
        ui,
        base,
        mr.strategies_list,
        mr.draft_policy.strategy_id,
        fill_bg,
        strat_pill_bg,
        zh,
        p,
    );

    let summary_row = if compact {
        kui_ui::div(ui)
            .w_full()
            .flex_col()
            .items_start()
            .gap(10.0)
            .child(cost_block)
            .child(strat_tabs)
    } else {
        kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_start()
            .justify_between()
            .gap(12.0)
            .child(cost_block)
            .child(strat_tabs)
    };

    // 3. Gateway Traffic-Splitting Ribbon Diagram (1:1 with model_router.rs L902-1084)
    let flow_h = max(96.0, mr.models_list.len * ROW_PITCH + 24.0);
    let label_col_w: f32 = if ultra_narrow { 118.0 } else { 150.0 };
    let measured_flow = ui.bounds_of(flow_stage_eid(base)).size.width;
    let flow_w = if !vp_changed && measured_flow > 10.0 {
        measured_flow
    } else {
        max(220.0, card_w - 38.0)
    };

    let ribbon_canvas = build_ribbon_canvas(
        ui,
        p,
        spring_shares,
        model_fades,
        model_hovs,
        route_colors,
        flow_w,
        flow_h,
        label_col_w,
        card_bg,
        elapsed_s,
        rm,
    );

    var flow_stage = kui_ui::div(ui)
        .id_u64(flow_stage_eid(base))
        .relative()
        .w_full()
        .h(flow_h)
        .child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .child(ribbon_canvas),
        );

    flow_stage = append_flow_labels(
        flow_stage,
        ui,
        base,
        mr.models_list,
        model_fades,
        flow_h,
        label_col_w,
        p,
    );

    // 4. Routes Table (`Role.Table` / `Role.Row`, 1:1 with L1086-1242)
    let routes_table = build_routes_table(
        ui,
        base,
        mr.models_list,
        shares,
        model_fades,
        model_hovs,
        route_colors,
        mr.has_hovered_model,
        mr.hovered_model,
        compact,
        fill_bg,
        track_bg,
        p,
    );

    // 5. Fallback Rule Bar + Floating 196px Popover (when >= 2 models, 1:1 with L1244-1484)
    let has_fallback = mr.models_list.len >= 2;
    let fallback_el = if has_fallback {
        build_fallback_section(mr, ui, base, ultra_narrow, card_bg, fill_bg, sel_bg, rm, p)
    } else {
        kui_ui::div(ui)
    };

    // 6. Footer Status + Revert / Deploy Policy Buttons (1:1 with L1486-1577)
    var foot_status_txt: u8[..96] = [];
    if dirty {
        if zh {
            format(foot_status_txt, "有未发布更改 · 对比 v", mr.version_num);
        } else {
            format(foot_status_txt, "Unsaved changes · Policy v", mr.version_num);
        }
    } else if zh {
        format(foot_status_txt, "策略 v", mr.version_num, " · 已在 ", mr.environment, " 生效");
    } else {
        format(foot_status_txt, "Policy v", mr.version_num, " · Live on ", mr.environment);
    }

    let deploy_lbl = kui::tr(ui, "Deploy policy", "发布策略");
    let deploy_btn = if dirty {
        kui_ui::div(ui)
            .id_u64(deploy_btn_eid(base))
            .role(kgpui::Role.Button)
            .aria_label(deploy_lbl)
            .tab_index(0)
            .h(28.0)
            .px_pad(9.0)
            .rounded(7.0)
            .bg(p.primary)
            .hover_bg(kui::pro_mix_color(p.primary, p.on_primary, 0.12))
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_none()
            .flex_row()
            .items_center()
            .justify_center()
            .gap(5.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Check, 13.0, p.on_primary))
            .child(
                kui_ui::text_el(ui, deploy_lbl)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.on_primary)
                    .whitespace_nowrap(),
            )
    } else {
        kui_ui::div(ui)
            .id_u64(deploy_disabled_eid(base))
            .role(kgpui::Role.Button)
            .aria_label(deploy_lbl)
            .disabled(true)
            .h(28.0)
            .px_pad(10.0)
            .rounded(7.0)
            .bg(fill_bg)
            .border_1()
            .border_color(p.line)
            .opacity(0.55)
            .flex_none()
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, deploy_lbl)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            )
    };

    var foot_actions = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(6.0);

    if dirty {
        let rev_lbl = kui::tr(ui, "Revert", "还原");
        foot_actions = foot_actions.child(
            kui_ui::div(ui)
                .id_u64(revert_btn_eid(base))
                .role(kgpui::Role.Button)
                .aria_label(rev_lbl)
                .tab_index(0)
                .h(28.0)
                .px_pad(9.0)
                .rounded(7.0)
                .bg(kgpui::transparent_black())
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .gap(5.0)
                .child(kui::pro_icon(ui, kui::ProIcon.Undo, 13.0, p.text))
                .child(
                    kui_ui::text_el(ui, rev_lbl)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );
    }
    foot_actions = foot_actions.child(deploy_btn);

    let footer = kui_ui::div(ui)
        .id_u64(mr_footer_eid(base))
        .role(kgpui::Role.Status)
        .w_full()
        .pt(2.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(7.0)
                .min_w_0()
                .child(
                    kui_ui::div(ui)
                        .size(6.0)
                        .rounded_full()
                        .bg(if dirty { p.amber } else { p.green })
                        .flex_none(),
                )
                .child(
                    kui_ui::text_el(ui, foot_status_txt)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
        .child(foot_actions);

    // 7. Card Shell (`max_w 492`, `pt 16 / px 18 / pb 14`, `pro_card_shadow`, NO outer max_h/overflow clip!)
    var card = kui_ui::div(ui)
        .id_u64(card_frame_eid(base))
        .w_full()
        .max_w(492.0)
        .min_w_0()
        .relative()
        .pt(16.0)
        .px_pad(18.0)
        .pb(14.0)
        .rounded(14.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(mr_card_shadow(p.dark))
        .flex_col()
        .gap(12.0)
        .child(head_row)
        .child(summary_row)
        .child(flow_stage)
        .child(routes_table);

    if has_fallback {
        card = card.child(fallback_el);
    }
    card = card.child(footer);

    // Floating auto-expiring Deploy toast (`pro_timed_toast`, zero layout jump!)
    if mr.has_toast && mr.toast_msg.len > 0 {
        card = card.child(
            kui::pro_timed_toast(ui, toast_eid(base), mr.toast_timer, mr.toast_msg)
                .overlay()
                .z_index(28),
        );
    }

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_txt)
        .tab_index(0)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(card)
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, mr: ModelRouter&) -> kui_ui::El {
    render(mr, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ModelRouter[16] = [ModelRouter {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("model-router"); }
    buf48(str("model-router-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let mr .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        mr = new(sid);
    }
    mr.render(ui)
}

// Legacy helper retained for source compatibility.
fn render_model_router(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let mr .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        mr = new(id_name);
    }
    mr.render(ui)
}
