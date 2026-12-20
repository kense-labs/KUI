// PermissionRequest — Granular agent scope request card with 3 risk tiers, expandable impact
// previews, sliding duration scope selector, tactile Allow/Deny controls, folded status row with
// live draining timer bar and one-click Revoke, keyboard shortcuts, and floating auto-expiring toast.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/permission_request.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("permission-request")

namespace kui_permission_request;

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
import components.pro_chrome;

// --- Constants & SVG Artwork (1:1 with permission_request.rs L26-29) ---

const MAX_PREVIEW_ITEMS: i64 = 16;
const MAX_SCOPES: i64 = 3;
const MAX_EVENTS: i64 = 32;

const CIRCLE_CROSS_SVG: const u8[:] = "<circle cx=\"12\" cy=\"12\" r=\"10\" stroke=\"currentColor\" stroke-width=\"1.5\"></circle><path d=\"m8.8 8.8 6.4 6.4M15.2 8.8l-6.4 6.4\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-width=\"1.5\"></path>";
const WARN_MINI_SVG: const u8[:] = "<path d=\"M13.92 21H10.08C5.44 21 3.13 21 2.28 19.49C1.42 17.99 2.61 15.99 4.98 12L6.9 8.75C9.18 4.92 10.31 3 12 3C13.69 3 14.82 4.92 17.1 8.75L19.02 12C21.39 15.99 22.58 17.99 21.72 19.49C20.87 21 18.56 21 13.92 21Z\" stroke=\"currentColor\" stroke-width=\"1.65\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path><path d=\"M12 9V13\" stroke=\"currentColor\" stroke-width=\"1.65\" stroke-linecap=\"round\"></path><circle cx=\"12\" cy=\"16.7\" r=\"1\" fill=\"currentColor\"></circle>";
const DANGER_MINI_SVG: const u8[:] = "<path d=\"M5.92 5.92C8.16 3.68 9.28 2.56 10.59 2.2C11.51 1.93 12.49 1.93 13.41 2.2C14.72 2.56 15.84 3.68 18.08 5.92C20.32 8.16 21.44 9.28 21.8 10.59C22.07 11.51 22.07 12.49 21.8 13.41C21.44 14.72 20.32 15.84 18.08 18.08C15.84 20.32 14.72 21.44 13.41 21.8C12.49 22.07 11.51 22.07 10.59 21.8C9.28 21.44 8.16 20.32 5.92 18.08C3.68 15.84 2.56 14.72 2.2 13.41C1.93 12.49 1.93 11.51 2.2 10.59C2.56 9.28 3.68 8.16 5.92 5.92Z\" stroke=\"currentColor\" stroke-width=\"1.65\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path><path d=\"M12 8V12.2\" stroke=\"currentColor\" stroke-width=\"1.65\" stroke-linecap=\"round\"></path><circle cx=\"12\" cy=\"15.8\" r=\"1\" fill=\"currentColor\"></circle>";
const ENTER_MINI_SVG: const u8[:] = "<path d=\"M19 5V11C19 12.6569 17.6569 14 16 14H5M5 14L9 10M5 14L9 18\" stroke=\"currentColor\" stroke-width=\"2.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";

const DEFAULT_ACTION: const u8[:] = "push to main";
const DEFAULT_REASON: const u8[:] = "The fix for the flaky checkout test passed review and all checks.";
const DEFAULT_PREVIEW_TITLE: const u8[:] = "What will happen";
const DEFAULT_DEPLOY_LABEL: const u8[:] = "Deploys to production after the merge";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:permission_request:slot0",  "demo:permission_request:slot1",
    "demo:permission_request:slot2",  "demo:permission_request:slot3",
    "demo:permission_request:slot4",  "demo:permission_request:slot5",
    "demo:permission_request:slot6",  "demo:permission_request:slot7",
    "demo:permission_request:slot8",  "demo:permission_request:slot9",
    "demo:permission_request:slot10", "demo:permission_request:slot11",
    "demo:permission_request:slot12", "demo:permission_request:slot13",
    "demo:permission_request:slot14", "demo:permission_request:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in permission_request.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn req_base_eid(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id.len > 0 { id } else { "permission-request" })
}

fn card_wrap_eid(base: u64) -> u64 { eid_key(base, "pr-card-wrap") }
fn card_shell_eid(base: u64) -> u64 { eid_key(base, "pr-card-shell") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "pr-loading-shell") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "pr-empty-shell") }
fn reason_eid(base: u64) -> u64 { eid_key(base, "pr-reason-box") }
fn ask_fold_eid(base: u64) -> u64 { eid_key(base, "pr-ask-fold") }
fn ask_fold_phase_eid(base: u64) -> u64 { eid_key(base, "pr-ask-fold-phase") }
fn res_fold_eid(base: u64) -> u64 { eid_key(base, "pr-res-fold") }
fn res_fold_phase_eid(base: u64) -> u64 { eid_key(base, "pr-res-fold-phase") }
fn extra_fold_eid(base: u64) -> u64 { eid_key(base, "pr-extra-fold") }
fn extra_fold_phase_eid(base: u64) -> u64 { eid_key(base, "pr-extra-fold-phase") }
fn more_btn_eid(base: u64) -> u64 { eid_key(base, "pr-more-btn") }
fn scope_strip_eid(base: u64) -> u64 { eid_key(base, "pr-scope-strip") }
fn scope_hint_eid(base: u64) -> u64 { eid_key(base, "pr-scope-hint") }
fn deny_btn_eid(base: u64) -> u64 { eid_key(base, "pr-deny-btn") }
fn allow_btn_eid(base: u64) -> u64 { eid_key(base, "pr-allow-btn") }
fn allow_lbl_eid(base: u64) -> u64 { eid_key(base, "pr-allow-lbl") }
fn revoke_btn_eid(base: u64) -> u64 { eid_key(base, "pr-revoke-btn") }
fn settled_chk_eid(base: u64) -> u64 { eid_key(base, "pr-settled-chk") }
fn drain_track_eid(base: u64) -> u64 { eid_key(base, "pr-drain-track") }
fn drain_fill_eid(base: u64) -> u64 { eid_key(base, "pr-drain-fill") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "pr-toast-banner") }

fn scope_pill_eid(base: u64, sc: PermissionScope) -> u64 {
    match sc {
        Once => eid_key(base, "scope-once"),
        Timed => eid_key(base, "scope-timed"),
        Always => eid_key(base, "scope-always"),
    }
}

fn prev_item_eid(base: u64, idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "pr-item"), idx)
}

fn prev_item_fold_eid(base: u64, idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "pr-item-fold"), idx)
}

fn prev_item_fold_phase_eid(base: u64, idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "pr-item-fold-phase"), idx)
}

// --- UTF-8 Safe Bounded Buffer & Utility Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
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

fn buf128(src: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = utf8_clip(src, 128);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf160(src: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let n = utf8_clip(src, 160);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn border_l_2(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.border_widths.left = 2.0;
    el
}

fn permission_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn key_is_left(kn: const u8[:]) -> bool {
    kn == "Left" || kn == "ArrowLeft" || kn == "left" || kn == "arrowleft"
}

fn key_is_right(kn: const u8[:]) -> bool {
    kn == "Right" || kn == "ArrowRight" || kn == "right" || kn == "arrowright"
}

fn key_is_return(kn: const u8[:]) -> bool {
    kn == "Return" || kn == "Enter" || kn == "return" || kn == "enter"
}

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

fn key_is_space(kn: const u8[:]) -> bool {
    kn == "Space" || kn == "space" || kn == " "
}

// --- Public Data Types & Enums (1:1 with permission_request.rs L31-186) ---

// Risk classification of a `PermissionRequest`.
enum PermissionRisk {
    // Low-impact scope (no warning tag shown).
    Safe,
    // Sensitive external or branch mutation (`Risky` amber tag).
    Risky,
    // Irreversible or high-blast-radius operation (`Destructive` red tag; omits `Always` scope and turns `Allow` red).
    Destructive,
}

// Duration scope offered when granting a `PermissionRequest`.
enum PermissionScope {
    // Authorize only this single pending invocation.
    Once,
    // Authorize for a bounded duration (defaults to `60` minutes).
    Timed,
    // Authorize permanently until explicitly revoked (disallowed for `PermissionRisk.Destructive`).
    Always,
}

fn scope_key(sc: PermissionScope) -> const u8[:] {
    match sc {
        Once => "once",
        Timed => "timed",
        Always => "always",
    }
}

fn scope_pill_label(ui: const kui_ui::Ui&, sc: PermissionScope, duration_mins: i64) -> u8[..48] {
    let zh = is_zh(ui);
    match sc {
        Once => buf48(if zh { "仅此次" } else { "Once" }),
        Timed => {
            if duration_mins == 60 {
                buf48(if zh { "1 小时" } else { "1 hour" })
            } else if zh {
                buf48(str(duration_mins, " 分钟"))
            } else {
                buf48(str(duration_mins, " min"))
            }
        },
        Always => buf48(if zh { "始终允许" } else { "Always" }),
    }
}

fn scope_button_label(ui: const kui_ui::Ui&, sc: PermissionScope, duration_mins: i64) -> u8[..64] {
    let zh = is_zh(ui);
    match sc {
        Once => buf64(if zh { "允许一次" } else { "Allow once" }),
        Timed => {
            if duration_mins == 60 {
                buf64(if zh { "允许 1 小时" } else { "Allow for 1 hour" })
            } else if zh {
                buf64(str("允许 ", duration_mins, " 分钟"))
            } else {
                buf64(str("Allow for ", duration_mins, " min"))
            }
        },
        Always => buf64(if zh { "始终允许" } else { "Always allow" }),
    }
}

fn scope_hint_label(ui: const kui_ui::Ui&, sc: PermissionScope, duration_mins: i64) -> u8[..128] {
    let zh = is_zh(ui);
    match sc {
        Once => buf128(if zh {
            "仅对本次请求生效，下次仍将询问。"
        } else {
            "Applies to this single action only."
        }),
        Timed => {
            if zh {
                buf128(str("授权将在 ", duration_mins, " 分钟后自动到期，期间可随时撤销。"))
            } else {
                buf128(str("Expires automatically in ", duration_mins, " minutes — revocable anytime."))
            }
        },
        Always => buf128(if zh {
            "后续运行自动放行，直到你手动撤销。"
        } else {
            "Saved for future runs until you revoke it."
        }),
    }
}

// Concrete impact preview row inside `PermissionRequest`.
struct PermissionPreviewItem {
    id: u8[..48] = [],
    label: u8[..160] = [],
    has_meta: bool = false,
    meta: u8[..64] = [],
    icon: kui::ProIcon = kui::ProIcon.Code,
}

fn preview_item(id: const u8[:], label: const u8[:]) -> PermissionPreviewItem {
    PermissionPreviewItem {
        id: buf48(id),
        label: buf160(label),
        has_meta: false,
        meta: [],
        icon: kui::ProIcon.Code,
    }
}

// 2-argument constructor mirroring `PermissionPreviewItem::new(id, label)`.
fn new(id: const u8[:], label: const u8[:]) -> PermissionPreviewItem {
    preview_item(id, label)
}

fn with_meta(item: PermissionPreviewItem, meta: const u8[:]) -> PermissionPreviewItem {
    var out = item;
    out.has_meta = meta.len > 0;
    out.meta = buf64(meta);
    out
}

fn with_icon(item: PermissionPreviewItem, icon: kui::ProIcon) -> PermissionPreviewItem {
    var out = item;
    out.icon = icon;
    out
}

// Recorded grant or denial state of `PermissionRequest`.
struct PermissionDecision {
    allowed: bool = false,
    scope: PermissionScope = PermissionScope.Timed,
    expired: bool = false,
}

// Events emitted by `PermissionRequest`.
enum PermissionRequestEvent {
    ScopeChanged {
        scope: PermissionScope,
    },
    DecisionChanged {
        has_decision: bool,
        decision: PermissionDecision,
    },
    PreviewExpanded {
        expanded: bool,
    },
}

fn default_preview_items() -> PermissionPreviewItem[..16] {
    var out: PermissionPreviewItem[..16] = [];
    out.push(
        preview_item("cart", "src/checkout/cart.ts")
            .with_meta("+12 −4")
            .with_icon(kui::ProIcon.Code),
    );
    out.push(
        preview_item("spec", "tests/checkout.spec.ts")
            .with_meta("+28 −2")
            .with_icon(kui::ProIcon.Code),
    );
    out.push(
        preview_item("deploy", DEFAULT_DEPLOY_LABEL)
            .with_meta("us-east-1")
            .with_icon(kui::ProIcon.Bolt),
    );
    out
}

fn default_scopes_list() -> PermissionScope[..3] {
    var out: PermissionScope[..3] = [];
    out.push(PermissionScope.Once);
    out.push(PermissionScope.Timed);
    out.push(PermissionScope.Always);
    out
}

// Format remaining timed-grant countdown into clean tabular text (1:1 with `format_remaining_grant`).
fn format_remaining_grant(rem_secs: i64, zh: bool = false) -> u8[..48] {
    let clamped = if rem_secs < 0 { 0 } else { rem_secs };
    let mins = clamped / 60;
    let secs = clamped % 60;
    var out: u8[..48] = [];
    if mins > 0 {
        if zh {
            out.append(str("剩余 ", mins, " 分 ", if secs < 10 { "0" } else { "" }, secs, " 秒"));
        } else {
            out.append(str(mins, " min ", if secs < 10 { "0" } else { "" }, secs, "s left"));
        }
    } else if zh {
        out.append(str("剩余 ", secs, " 秒"));
    } else {
        out.append(str(secs, "s left"));
    }
    out
}

// --- Primary Component State (1:1 with permission_request.rs L388-617) ---

struct PermissionRequest {
    id_buf: u8[..64] = [],
    agent_name: u8[..64] = [],
    has_agent_model: bool = true,
    agent_model: u8[..64] = [],
    action: u8[..128] = [],
    target: u8[..96] = [],
    tool_app: u8[..48] = [],
    risk: PermissionRisk = PermissionRisk.Risky,
    reason: u8[..256] = [],
    preview_title: u8[..96] = [],
    preview: PermissionPreviewItem[..16] = [],
    preview_limit: i64 = 3,
    preview_expanded: bool = false,
    expanded_mask: u64 = 0,
    scopes: PermissionScope[..3] = [],
    scope: PermissionScope = PermissionScope.Timed,
    duration_mins: i64 = 60,
    has_decision: bool = false,
    decision: PermissionDecision = PermissionDecision {},
    has_granted_at: bool = false,
    granted_at_secs: f64 = 0.0,
    settled_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    boot_at_secs: f64 = -1.0,
    measured_width: f32 = 400.0,
    has_toast: bool = false,
    toast_scope: PermissionScope = PermissionScope.Timed,
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    event_log: PermissionRequestEvent[..32] = [],
}

fn push_event(req: PermissionRequest&, ev: PermissionRequestEvent) {
    if req.event_log.len < MAX_EVENTS {
        req.event_log.push(ev);
    }
}

// Create a `PermissionRequest` preloaded with `Coder wants to push to main` on `acme/web` (`github`).
fn new(id: const u8[:] = "permission-request") -> PermissionRequest {
    PermissionRequest {
        id_buf: buf64(id),
        agent_name: buf64("Coder"),
        has_agent_model: true,
        agent_model: buf64("GPT-6 Sol"),
        action: buf128(DEFAULT_ACTION),
        target: buf96("acme/web"),
        tool_app: buf48("github"),
        risk: PermissionRisk.Risky,
        reason: buf256(DEFAULT_REASON),
        preview_title: buf96(DEFAULT_PREVIEW_TITLE),
        preview: default_preview_items(),
        preview_limit: 3,
        preview_expanded: false,
        expanded_mask: 0,
        scopes: default_scopes_list(),
        scope: PermissionScope.Timed,
        duration_mins: 60,
        has_decision: false,
        decision: PermissionDecision {},
        has_granted_at: false,
        granted_at_secs: 0.0,
        settled_clock: kui_ui::phase_clock_new(),
        boot_at_secs: -1.0,
        measured_width: 400.0,
        has_toast: false,
        toast_scope: PermissionScope.Timed,
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        event_log: [],
    }
}

// --- Fluent Builders (1:1 Rust Parity) ---

fn with_agent(req: PermissionRequest, name: const u8[:], model: const u8[:] = "") -> PermissionRequest {
    var out = req;
    out.agent_name = buf64(name);
    out.has_agent_model = model.len > 0;
    out.agent_model = buf64(model);
    out
}

fn with_action(req: PermissionRequest, action: const u8[:]) -> PermissionRequest {
    var out = req;
    out.action = buf128(action);
    out
}

fn with_target(req: PermissionRequest, target: const u8[:], tool_app: const u8[:]) -> PermissionRequest {
    var out = req;
    out.target = buf96(target);
    out.tool_app = buf48(tool_app);
    out
}

fn with_risk(req: PermissionRequest, risk: PermissionRisk) -> PermissionRequest {
    var out = req;
    out.risk = risk;
    if risk == PermissionRisk.Destructive && out.scope == PermissionScope.Always {
        out.scope = PermissionScope.Once;
    }
    out
}

fn with_reason(req: PermissionRequest, reason: const u8[:]) -> PermissionRequest {
    var out = req;
    out.reason = buf256(reason);
    out
}

fn with_preview_title(req: PermissionRequest, title: const u8[:]) -> PermissionRequest {
    var out = req;
    out.preview_title = buf96(title);
    out
}

fn with_preview(req: PermissionRequest, items: const PermissionPreviewItem[:]) -> PermissionRequest {
    var out = req;
    out.preview.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.preview.len < MAX_PREVIEW_ITEMS {
        out.preview.push(items[idx]);
        idx += 1;
    }
    out.expanded_mask = 0;
    out.preview_expanded = false;
    out
}

fn with_preview_limit(req: PermissionRequest, limit: i64) -> PermissionRequest {
    var out = req;
    out.preview_limit = if limit < 1 { 1 } else { limit };
    out
}

fn with_scope(req: PermissionRequest, sc: PermissionScope) -> PermissionRequest {
    var out = req;
    if out.risk == PermissionRisk.Destructive && sc == PermissionScope.Always {
        out.scope = PermissionScope.Once;
    } else {
        out.scope = sc;
    }
    out
}

fn with_duration_mins(req: PermissionRequest, minutes: i64) -> PermissionRequest {
    var out = req;
    out.duration_mins = if minutes < 1 { 1 } else { minutes };
    out
}

fn with_decision(req: PermissionRequest, dec: PermissionDecision) -> PermissionRequest {
    var out = req;
    out.has_decision = true;
    out.decision = dec;
    if dec.allowed && !dec.expired {
        out.has_granted_at = true;
        out.granted_at_secs = kui_ui::now_secs();
    } else {
        out.has_granted_at = false;
        out.granted_at_secs = 0.0;
    }
    out
}

fn without_decision(req: PermissionRequest) -> PermissionRequest {
    var out = req;
    out.has_decision = false;
    out.decision = PermissionDecision {};
    out.has_granted_at = false;
    out.granted_at_secs = 0.0;
    out
}

fn with_loading(req: PermissionRequest, loading: bool) -> PermissionRequest {
    var out = req;
    out.loading = loading;
    out
}

fn with_empty(req: PermissionRequest, empty: bool) -> PermissionRequest {
    var out = req;
    out.empty = empty;
    out
}

// --- Getters & Mutators (1:1 Rust Parity) ---

fn id(req: const PermissionRequest&) -> const u8[:] {
    req.id_buf
}

fn scope(req: const PermissionRequest&) -> PermissionScope {
    req.scope
}

fn decision(req: const PermissionRequest&) -> PermissionDecision, bool {
    return req.decision, req.has_decision;
}

fn has_decision(req: const PermissionRequest&) -> bool {
    req.has_decision
}

fn is_loading(req: const PermissionRequest&) -> bool {
    req.loading
}

fn set_loading(req: PermissionRequest&, loading: bool) {
    req.loading = loading;
}

fn is_empty(req: const PermissionRequest&) -> bool {
    req.empty
}

fn set_empty(req: PermissionRequest&, empty: bool) {
    req.empty = empty;
}

fn is_preview_expanded(req: const PermissionRequest&) -> bool {
    req.preview_expanded
}

fn is_item_expanded(req: const PermissionRequest&, idx: i64) -> bool {
    if idx < 0 || idx >= req.preview.len || idx >= 63 {
        return false;
    }
    let bit: u64 = (1 as u64) << (idx as u64);
    (req.expanded_mask & bit) != 0
}

fn available_scopes(req: const PermissionRequest&) -> PermissionScope[..3] {
    var out: PermissionScope[..3] = [];
    var idx: i64 = 0;
    while idx < req.scopes.len {
        let sc = req.scopes[idx];
        let blocked = req.risk == PermissionRisk.Destructive && sc == PermissionScope.Always;
        if !blocked && out.len < MAX_SCOPES {
            out.push(sc);
        }
        idx += 1;
    }
    out
}

// Select a `PermissionScope` (`Always` is ignored when `PermissionRisk.Destructive`).
fn set_scope(req: PermissionRequest&, sc: PermissionScope) {
    if req.risk == PermissionRisk.Destructive && sc == PermissionScope.Always {
        return;
    }
    if req.scope != sc {
        req.scope = sc;
        push_event(req, PermissionRequestEvent.ScopeChanged { scope: sc });
    }
}

// Grant the requested scope and fold into the status line.
fn allow(req: PermissionRequest&, rm: bool = false) {
    let eff_scope = if req.risk == PermissionRisk.Destructive && req.scope == PermissionScope.Always {
        PermissionScope.Once
    } else {
        req.scope
    };
    let dec = PermissionDecision {
        allowed: true,
        scope: eff_scope,
        expired: false,
    };
    let now = kui_ui::now_secs();
    req.has_decision = true;
    req.decision = dec;
    req.has_granted_at = true;
    req.granted_at_secs = now;
    req.settled_clock.restart(rm || kui::disabled_motion());
    req.has_toast = true;
    req.toast_scope = eff_scope;
    req.toast_timer = kui::ProToastTimer {
        started: now,
        paused: 0.0,
        hover_start: -1.0,
    };
    push_event(
        req,
        PermissionRequestEvent.DecisionChanged {
            has_decision: true,
            decision: dec,
        },
    );
}

// Deny the permission request and fold into the denied status line.
fn deny(req: PermissionRequest&, rm: bool = false) {
    let _ = rm;
    let dec = PermissionDecision {
        allowed: false,
        scope: req.scope,
        expired: false,
    };
    req.has_decision = true;
    req.decision = dec;
    req.has_granted_at = false;
    req.has_toast = false;
    req.toast_timer = kui::ProToastTimer {};
    push_event(
        req,
        PermissionRequestEvent.DecisionChanged {
            has_decision: true,
            decision: dec,
        },
    );
}

// Revoke an active grant (or clear a denial) and unfold back to the request card.
fn revoke(req: PermissionRequest&) {
    if req.has_decision {
        req.has_decision = false;
        req.decision = PermissionDecision {};
        req.has_granted_at = false;
        req.granted_at_secs = 0.0;
        req.has_toast = false;
        req.toast_timer = kui::ProToastTimer {};
        push_event(
            req,
            PermissionRequestEvent.DecisionChanged {
                has_decision: false,
                decision: PermissionDecision {},
            },
        );
    }
}

fn toggle_preview_expanded(req: PermissionRequest&) {
    req.preview_expanded = !req.preview_expanded;
    push_event(req, PermissionRequestEvent.PreviewExpanded { expanded: req.preview_expanded });
}

fn toggle_item_expanded(req: PermissionRequest&, idx: i64) {
    if idx < 0 || idx >= req.preview.len || idx >= 63 {
        return;
    }
    let bit: u64 = (1 as u64) << (idx as u64);
    if (req.expanded_mask & bit) != 0 {
        req.expanded_mask = req.expanded_mask - bit;
    } else {
        req.expanded_mask = req.expanded_mask + bit;
    }
}

fn events(req: const PermissionRequest&) -> const PermissionRequestEvent[:] {
    req.event_log
}

fn drain_events(req: PermissionRequest&) -> PermissionRequestEvent[..32] {
    var out: PermissionRequestEvent[..32] = [];
    var idx: i64 = 0;
    while idx < req.event_log.len {
        out.push(req.event_log[idx]);
        idx += 1;
    }
    req.event_log.resize(0);
    out
}

// --- Focus & Keyboard Helpers ---

fn focused_preview_index(ui: const kui_ui::Ui&, base: u64, count: i64) -> i64 {
    let foc = ui.focused_eid;
    if foc == 0 { return -1; }
    var idx: i64 = 0;
    while idx < count {
        if foc == prev_item_eid(base, idx) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn focused_scope_match(ui: const kui_ui::Ui&, base: u64, avail: const PermissionScope[:]) -> PermissionScope, bool {
    let foc = ui.focused_eid;
    if foc == 0 { return PermissionScope.Once, false; }
    var idx: i64 = 0;
    while idx < avail.len {
        if foc == scope_pill_eid(base, avail[idx]) {
            return avail[idx], true;
        }
        idx += 1;
    }
    return PermissionScope.Once, false;
}

fn is_req_focused(ui: const kui_ui::Ui&, base: u64, preview_count: i64, avail: const PermissionScope[:]) -> bool {
    let foc = ui.focused_eid;
    if foc == 0 { return false; }
    if foc == base
        || foc == deny_btn_eid(base)
        || foc == allow_btn_eid(base)
        || foc == revoke_btn_eid(base)
        || foc == more_btn_eid(base)
        || foc == scope_strip_eid(base)
    {
        return true;
    }
    if focused_preview_index(ui, base, preview_count) >= 0 {
        return true;
    }
    let _, sc_foc = focused_scope_match(ui, base, avail);
    sc_foc
}

fn find_scope_pos(avail: const PermissionScope[:], target: PermissionScope) -> i64 {
    var idx: i64 = 0;
    while idx < avail.len {
        if avail[idx] == target { return idx; }
        idx += 1;
    }
    0
}

fn handle_interactions(req: PermissionRequest&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    let avail = available_scopes(req);

    // 1. Click / keyboard-activated button events on scope pills, preview items, more, deny, allow, revoke
    if !req.has_decision {
        var si: i64 = 0;
        while si < avail.len {
            let sc_val = avail[si];
            if ui.was_clicked(scope_pill_eid(base, sc_val)) {
                req.set_scope(sc_val);
                return;
            }
            si += 1;
        }

        var pi: i64 = 0;
        while pi < req.preview.len {
            if ui.was_clicked(prev_item_eid(base, pi)) {
                req.toggle_item_expanded(pi);
                return;
            }
            pi += 1;
        }

        if req.preview.len > req.preview_limit && ui.was_clicked(more_btn_eid(base)) {
            req.toggle_preview_expanded();
            return;
        }

        if ui.was_clicked(deny_btn_eid(base)) {
            req.deny(rm);
            return;
        }
        if ui.was_clicked(allow_btn_eid(base)) {
            req.allow(rm);
            return;
        }
    } else {
        if ui.was_clicked(revoke_btn_eid(base)) {
            req.revoke();
            return;
        }
    }

    // 2. Focus-scoped keyboard shortcuts (matching Rust on_key_down + visual [Esc]/[↵] keycaps + Space preview)
    if !is_req_focused(ui, base, req.preview.len, avail) {
        return;
    }

    let foc = ui.focused_eid;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if !req.has_decision {
                if key_is_left(kn) {
                    if avail.len > 0 {
                        let cur_pos = find_scope_pos(avail, req.scope);
                        let next_pos = if cur_pos > 0 { cur_pos - 1 } else { 0 };
                        req.set_scope(avail[next_pos]);
                    }
                } else if key_is_right(kn) {
                    if avail.len > 0 {
                        let cur_pos = find_scope_pos(avail, req.scope);
                        let last_pos = avail.len - 1;
                        let next_pos = if cur_pos < last_pos { cur_pos + 1 } else { last_pos };
                        req.set_scope(avail[next_pos]);
                    }
                } else if key_is_escape(kn) {
                    req.deny(rm);
                    return;
                } else if key_is_return(kn) {
                    if foc == deny_btn_eid(base) {
                        req.deny(rm);
                        return;
                    }
                    let f_pi = focused_preview_index(ui, base, req.preview.len);
                    if f_pi >= 0 {
                        req.toggle_item_expanded(f_pi);
                    } else if foc == more_btn_eid(base) && req.preview.len > req.preview_limit {
                        req.toggle_preview_expanded();
                    } else {
                        req.allow(rm);
                        return;
                    }
                } else if key_is_space(kn) {
                    let f_pi = focused_preview_index(ui, base, req.preview.len);
                    let f_sc, is_sc_foc = focused_scope_match(ui, base, avail);
                    if f_pi >= 0 {
                        req.toggle_item_expanded(f_pi);
                    } else if foc == more_btn_eid(base) && req.preview.len > req.preview_limit {
                        req.toggle_preview_expanded();
                    } else if foc == deny_btn_eid(base) {
                        req.deny(rm);
                        return;
                    } else if foc == allow_btn_eid(base) {
                        req.allow(rm);
                        return;
                    } else if is_sc_foc {
                        req.set_scope(f_sc);
                    } else if req.preview.len > req.preview_limit {
                        req.toggle_preview_expanded();
                    } else if req.preview.len > 0 {
                        req.toggle_item_expanded(0);
                    }
                }
            } else {
                // Resolved state: Return / Space on focused Revoke button reopens the request.
                if foc == revoke_btn_eid(base) && (key_is_return(kn) || key_is_space(kn)) {
                    req.revoke();
                    return;
                }
            }
        }
        ev_i += 1;
    }
}

// --- Tactile Button & Row Primitives (1:1 with PrTactileBtn & pro_tactile in permission_request.rs) ---

struct PrTactileBtn {
    eid: u64 = 0,
    aria: const u8[:] = "",
    flex_fill: bool = false,
    height: f32 = 30.0,
    pad_l: f32 = 12.0,
    pad_r: f32 = 12.0,
    radius: f32 = 7.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    fg: kgpui::Hsla = kgpui::Hsla { .. },
    border: kgpui::Hsla = kgpui::Hsla { .. },
    elevated: bool = true,
    font_size: f32 = 13.0,
}

fn render_tactile_btn(
    ui: kui_ui::Ui&,
    cfg: PrTactileBtn,
    content: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(cfg.eid, "pr-tbtn-hov"), ui.is_hovered(cfg.eid));
    let down = kui::pro_snappy(ui, eid_key(cfg.eid, "pr-tbtn-prs"), ui.control_pressed(cfg.eid));

    let face_bg = kui::pro_mix_color(cfg.rest_bg, cfg.hover_bg, hov);
    let b = ui.bounds_of(cfg.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 80.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { cfg.height };
    let ix = clamp(bw * 0.022 * down, 0.0, 2.0);
    let iy = clamp(bh * 0.042 * down, 0.0, 1.3);

    var face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(cfg.radius);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }
    if cfg.border.a > 0.001 {
        face = face.border_1().border_color(cfg.border);
    }
    if !p.dark && cfg.elevated && hov > 0.02 && down < 0.7 {
        let sh_a = 0.045 * hov * (1.0 - down);
        face = face.shadow(kui_ui::box_shadow(kgpui::black().opacity(sh_a), kui_ui::point(0.0, 1.0), 2.0, 0.0));
    }

    var btn = kui_ui::div(ui)
        .id_u64(cfg.eid)
        .role(kgpui::Role.Button)
        .aria_label(cfg.aria)
        .tab_index(0)
        .relative()
        .h(cfg.height)
        .pl(cfg.pad_l)
        .pr(cfg.pad_r)
        .rounded(cfg.radius)
        .flex_row()
        .items_center()
        .justify_center()
        .text_size(cfg.font_size)
        .font_medium()
        .text_color(cfg.fg)
        .whitespace_nowrap()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(0.5 * down)
                .flex_row()
                .items_center()
                .justify_center()
                .gap(7.0)
                .child(content),
        );

    if cfg.flex_fill {
        btn = btn.flex_1();
    } else {
        btn = btn.flex_none();
    }
    btn
}

fn render_tactile_row(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    expanded: bool,
    hover_bg: kgpui::Hsla,
    face_content: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "tact-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "tact-prs"), ui.control_pressed(eid));
    let bg_amt = if expanded { max(0.85, hov) } else { hov };
    let fill_c = kui::pro_mix_color(kgpui::transparent_black(), hover_bg, bg_amt);

    let b = ui.bounds_of(eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 320.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { 30.0 };
    let ix = clamp(bw * 0.008 * down, 0.0, 1.5);
    let iy = clamp(bh * 0.032 * down, 0.0, 1.0);

    var bg_face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(6.0);
    if fill_c.a > 0.001 {
        bg_face = bg_face.bg(fill_c);
    }

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .expanded(expanded)
        .tab_index(0)
        .relative()
        .w_full()
        .min_w_0()
        .rounded(6.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(bg_face)
        .child(kui_ui::div(ui).relative().w_full().min_w_0().top(0.4 * down).child(face_content))
}

// --- Monospace Diff Meta & Snippet Builders (1:1 with permission_request.rs L804-980) ---

fn split_diff_meta(meta: const u8[:]) -> const u8[:], const u8[:], bool {
    var pos: i64 = 0;
    while pos < meta.len && is_ascii_ws(meta[pos]) { pos += 1; }
    let t0_start = pos;
    while pos < meta.len && !is_ascii_ws(meta[pos]) { pos += 1; }
    let t0_end = pos;
    while pos < meta.len && is_ascii_ws(meta[pos]) { pos += 1; }
    let t1_start = pos;
    while pos < meta.len && !is_ascii_ws(meta[pos]) { pos += 1; }
    let t1_end = pos;
    while pos < meta.len && is_ascii_ws(meta[pos]) { pos += 1; }

    if pos != meta.len || t0_end <= t0_start || t1_end <= t1_start {
        return "", "", false;
    }
    let tok0 = meta[t0_start..t0_end];
    let tok1 = meta[t1_start..t1_end];
    let starts_plus = tok0[0] == '+';
    let starts_ascii_minus = tok1[0] == '-';
    let starts_unicode_minus = tok1.len >= 3 && tok1[0] == 0xe2 && tok1[1] == 0x88 && tok1[2] == 0x92;
    if starts_plus && (starts_ascii_minus || starts_unicode_minus) {
        return tok0, tok1, true;
    }
    return "", "", false;
}

fn build_mono_snippet_line(
    ui: kui_ui::Ui&,
    col: kgpui::Hsla,
    sigil: const u8[:],
    line_txt: const u8[:],
) -> kui_ui::El {
    kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(
            kui_ui::text_el(ui, sigil)
                .font_mono()
                .text_size(10.5)
                .line_height(15.0)
                .text_color(col)
                .w(8.0)
                .flex_none(),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, line_txt)
                        .font_mono()
                        .text_size(10.5)
                        .line_height(15.0)
                        .text_color(col)
                        .truncate(),
                ),
        )
}

fn build_item_snippet(
    ui: kui_ui::Ui&,
    item: const PermissionPreviewItem&,
    wash_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var snippet = kui_ui::div(ui)
        .ml(26.0)
        .mr(4.0)
        .mb(4.0)
        .px_pad(8.0)
        .py_pad(5.0)
        .rounded(6.0)
        .bg(wash_bg)
        .border_1()
        .border_color(p.line_soft)
        .flex_col()
        .gap(2.0);

    if item.id == "cart" {
        snippet = snippet
            .child(build_mono_snippet_line(ui, p.red_ink, "−", "if (cart.isLocked) return null;"))
            .child(build_mono_snippet_line(
                ui,
                p.green_ink,
                "+",
                "await cart.acquireCheckoutLease({ timeoutMs: 1200 });",
            ));
    } else if item.id == "spec" {
        snippet = snippet
            .child(build_mono_snippet_line(
                ui,
                p.green_ink,
                "+",
                "test('retries transient 409 checkout lock', async () => {",
            ))
            .child(build_mono_snippet_line(
                ui,
                p.green_ink,
                "+",
                "  await expect(submitOrder(cart)).resolves.toBeOk();",
            ));
    } else if item.id == "deploy" {
        let deploy_detail = kui::tr(
            ui,
            "pipeline: web-prod · region: us-east-1 · auto-rollback: on",
            "流水线: web-prod · 区域: us-east-1 · 自动回滚: 已开启",
        );
        snippet = snippet.child(build_mono_snippet_line(ui, p.text, "·", deploy_detail));
    } else {
        var fallback: u8[..256] = [];
        let meta_or_default: const u8[:] = if item.has_meta && item.meta.len > 0 {
            item.meta
        } else {
            "impact verified"
        };
        let n1 = utf8_clip(item.label, 160);
        if n1 > 0 { fallback.append(item.label[0..n1]); }
        fallback.append(" · ");
        let rem = 256 - fallback.len;
        let n2 = utf8_clip(meta_or_default, rem);
        if n2 > 0 { fallback.append(meta_or_default[0..n2]); }
        snippet = snippet.child(build_mono_snippet_line(ui, p.muted, "·", fallback));
    }
    snippet
}

fn render_single_preview_item(
    ui: kui_ui::Ui&,
    base: u64,
    abs_idx: i64,
    item: const PermissionPreviewItem&,
    item_open: bool,
    wash_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let lbl: const u8[:] = if item.label == DEFAULT_DEPLOY_LABEL {
        kui::tr(ui, DEFAULT_DEPLOY_LABEL, "合并后自动触发生产环境部署")
    } else {
        item.label
    };

    var row_face = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .min_h(30.0)
        .px_pad(6.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui::pro_icon(ui, item.icon, 14.5, p.muted))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(12.5)
                        .text_color(p.ink)
                        .truncate(),
                ),
        );

    if item.has_meta && item.meta.len > 0 {
        let tok0, tok1, is_diff = split_diff_meta(item.meta);
        if is_diff {
            row_face = row_face.child(
                kui_ui::div(ui)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(5.0)
                    .child(
                        kui_ui::text_el(ui, tok0)
                            .font_mono()
                            .text_size(11.5)
                            .text_color(p.green_ink)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::text_el(ui, tok1)
                            .font_mono()
                            .text_size(11.5)
                            .text_color(p.red_ink)
                            .whitespace_nowrap(),
                    ),
            );
        } else {
            row_face = row_face.child(
                kui_ui::text_el(ui, item.meta)
                    .font_mono()
                    .text_size(11.5)
                    .text_color(p.muted)
                    .whitespace_nowrap()
                    .flex_none(),
            );
        }
    }

    row_face = row_face.child(kui::pro_icon(
        ui,
        if item_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
        11.5,
        p.faint,
    ));

    let row_btn = render_tactile_row(
        ui,
        prev_item_eid(base, abs_idx),
        lbl,
        item_open,
        wash_bg,
        row_face,
        p,
    );

    let fold_amt = kui::pro_phase(ui, prev_item_fold_phase_eid(base, abs_idx), item_open, 0.24, 0.24);
    var wrap = kui_ui::div(ui).w_full().min_w_0().flex_col().child(row_btn);
    if item_open || fold_amt > 0.002 {
        let snippet = build_item_snippet(ui, item, wash_bg, p);
        wrap = wrap.child(kui::pro_fold(
            ui,
            prev_item_fold_eid(base, abs_idx),
            fold_amt,
            44.0,
            snippet,
        ));
    }
    wrap
}

// --- Loop-Bearing Extracted Builders (libtcc -O2 safe dynamic slices) ---

fn build_preview_slice_col(
    ui: kui_ui::Ui&,
    base: u64,
    items: const PermissionPreviewItem[:],
    start_idx: i64,
    end_idx: i64,
    expanded_mask: u64,
    wash_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui).w_full().min_w_0().flex_col();
    var idx = start_idx;
    while idx < end_idx && idx < items.len {
        let bit: u64 = if idx < 63 { (1 as u64) << (idx as u64) } else { 0 };
        let item_open = (expanded_mask & bit) != 0;
        col = col.child(render_single_preview_item(ui, base, idx, items[idx], item_open, wash_bg, p));
        idx += 1;
    }
    col
}

fn build_scope_strip(
    ui: kui_ui::Ui&,
    base: u64,
    avail: const PermissionScope[:],
    cur_scope: PermissionScope,
    duration_mins: i64,
    card_bg: kgpui::Hsla,
    sunken_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let strip_id = scope_strip_eid(base);
    let sel_id = scope_pill_eid(base, cur_scope);
    var strip = kui_ui::div(ui)
        .id_u64(strip_id)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Permission scope", "授权范围"))
        .relative()
        .w_full()
        .min_w_0()
        .p(2.5)
        .rounded(8.0)
        .bg(sunken_bg)
        .border_1()
        .border_color(p.line_soft)
        .flex_row()
        .items_center()
        .gap(2.0)
        .child(kui::pro_pill_indicator(
            ui,
            strip_id,
            sel_id,
            6.0,
            card_bg,
            p.line_strong,
            true,
        ));

    var idx: i64 = 0;
    while idx < avail.len {
        let sc_val = avail[idx];
        let selected = sc_val == cur_scope;
        let sc_eid = scope_pill_eid(base, sc_val);
        let lbl = scope_pill_label(ui, sc_val, duration_mins);
        let is_hov = ui.is_hovered(sc_eid);
        let text_c = if selected {
            p.strong
        } else if is_hov {
            p.ink
        } else {
            p.text
        };
        let pill = kui_ui::div(ui)
            .id_u64(sc_eid)
            .role(kgpui::Role.RadioButton)
            .aria_label(lbl)
            .checked(selected)
            .tab_index(if selected { 0 } else { -1 })
            .relative()
            .flex_1()
            .min_w_0()
            .h(26.0)
            .px_pad(6.0)
            .rounded(6.0)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::text_el(ui, lbl)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(text_c)
                    .whitespace_nowrap(),
            );
        strip = strip.child(pill);
        idx += 1;
    }
    strip
}

// --- Loading & Empty States (1:1 with permission_request.rs L623-667) ---

fn render_loading_state(
    req: PermissionRequest&,
    ui: kui_ui::Ui&,
    base: u64,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let now = kui_ui::now_secs();
    if req.boot_at_secs < 0.0 || now < req.boot_at_secs {
        req.boot_at_secs = now;
    }
    let phase: f32 = if rm {
        0.5
    } else {
        ui.request_animation_frame();
        frac_f32(((now - req.boot_at_secs) as f32) * 0.5)
    };
    let est_w = min(400.0, max(160.0, ui.viewport_w - 32.0));
    let bar_max = max(80.0, est_w - 34.0);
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
                .max_w(400.0)
                .min_w_0()
                .p(16.0)
                .rounded(10.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .flex_col()
                .gap(12.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(220.0, bar_max), 16.0, 5.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(340.0, bar_max), 32.0, 6.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(360.0, bar_max), 72.0, 8.0, phase)),
        )
}

fn render_empty_state(ui: kui_ui::Ui&, base: u64) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .child(
            kui_ui::div(ui)
                .id_u64(empty_eid(base))
                .w_full()
                .child(kui::pro_empty_state(
                    ui,
                    kui::ProIcon.KeyLock,
                    kui::tr(ui, "No pending permission requests", "暂无待授权权限请求"),
                    kui::tr(
                        ui,
                        "Granular scope requests appear here when an agent encounters a restricted capability.",
                        "当智能体尝试调用尚未获批的细粒度权限时，授权卡片将显示于此。",
                    ),
                )),
        )
}

// --- Section Builders ---

fn build_risk_tag(ui: kui_ui::Ui&, risk: PermissionRisk, p: kui::ProPalette) -> kui_ui::El, bool {
    match risk {
        Safe => { return kui_ui::div(ui), false; },
        Risky => {
            let tag = kui_ui::div(ui)
                .h(18.0)
                .pl(4.5)
                .pr(6.0)
                .mt(1.0)
                .flex_none()
                .rounded(4.0)
                .bg(p.amber_soft)
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(kui_ui::svg_el(ui, WARN_MINI_SVG, 11.5, 24.0, p.amber_ink))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Risky", "有风险"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.amber_ink)
                        .whitespace_nowrap(),
                );
            return tag, true;
        },
        Destructive => {
            let tag = kui_ui::div(ui)
                .h(18.0)
                .pl(4.5)
                .pr(6.0)
                .mt(1.0)
                .flex_none()
                .rounded(4.0)
                .bg(p.red_soft)
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(kui_ui::svg_el(ui, DANGER_MINI_SVG, 11.5, 24.0, p.red_ink))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Destructive", "破坏性"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.red_ink)
                        .whitespace_nowrap(),
                );
            return tag, true;
        },
    }
}

fn build_ask_tree(
    req: const PermissionRequest&,
    ui: kui_ui::Ui&,
    base: u64,
    narrow: bool,
    action_loc: const u8[:],
    reason_loc: const u8[:],
    card_bg: kgpui::Hsla,
    sunken_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    wash_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    // 1. Header with busy agent_avatar(p.blue, working=true), flex_wrap action row, target row, & risk tag
    var avatar_seed: u8[..128] = [];
    avatar_seed.append(req.agent_name);
    avatar_seed.append(" ");
    if req.has_agent_model && req.agent_model.len > 0 {
        let n_m = utf8_clip(req.agent_model, 128 - avatar_seed.len);
        if n_m > 0 { avatar_seed.append(req.agent_model[0..n_m]); }
    } else {
        avatar_seed.append("gpt");
    }

    var target_line: u8[..160] = [];
    target_line.append(req.target);
    if req.has_agent_model && req.agent_model.len > 0 {
        target_line.append(" · ");
        let n_t = utf8_clip(req.agent_model, 160 - target_line.len);
        if n_t > 0 { target_line.append(req.agent_model[0..n_t]); }
    }

    var header = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .pt(16.0)
        .pl(16.0)
        .pr(14.0)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(kui::agent_avatar(ui, avatar_seed, 30.0, p.blue, true))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(2.5)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .min_w_0()
                        .flex_row()
                        .flex_wrap()
                        .items_center()
                        .gap(4.0)
                        .child(
                            kui_ui::text_el(ui, req.agent_name)
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.strong)
                                .whitespace_nowrap(),
                        )
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "wants to", "请求执行"))
                                .text_size(13.0)
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        )
                        .child(
                            kui_ui::text_el(ui, action_loc)
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.strong),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .min_w_0()
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .child(kui::pro_app_tile(ui, req.tool_app, 16.0))
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .overflow_hidden()
                                .child(
                                    kui_ui::text_el(ui, target_line)
                                        .text_size(12.0)
                                        .text_color(p.muted)
                                        .truncate(),
                                ),
                        ),
                ),
        );

    let risk_tag, has_risk_tag = build_risk_tag(ui, req.risk, p);
    if has_risk_tag {
        header = header.child(risk_tag);
    }

    // 2. Reason callout (`border_l_2()`, responsive `ml(56) -> ml(16)`)
    let reason_box = border_l_2(
        kui_ui::div(ui)
            .id_u64(reason_eid(base))
            .mt(12.0)
            .ml(if narrow { 16.0 } else { 56.0 })
            .mr(16.0)
            .pl(10.0)
            .border_color(fill_bg)
            .child(
                kui_ui::text_el(ui, reason_loc)
                    .text_size(12.0)
                    .line_height(18.0)
                    .text_color(p.text),
            ),
    );

    var ask_tree = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_col()
        .child(header)
        .child(reason_box);

    // 3. Preview impact list (omitted when `preview.len == 0`, folds overflow via `preview_limit`)
    if req.preview.len > 0 {
        let total_prev = req.preview.len;
        let vis_count = min(total_prev, req.preview_limit);
        let extra_cnt = total_prev - vis_count;

        let prev_title_str: const u8[:] = if req.preview_title == DEFAULT_PREVIEW_TITLE {
            kui::tr(ui, DEFAULT_PREVIEW_TITLE, "即将产生的变更影响")
        } else {
            req.preview_title
        };

        let vis_list = build_preview_slice_col(
            ui,
            base,
            req.preview,
            0,
            vis_count,
            req.expanded_mask,
            wash_bg,
            p,
        );

        var sunken_box = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .p(4.0)
            .rounded(8.0)
            .bg(sunken_bg)
            .border_1()
            .border_color(p.line_soft)
            .flex_col()
            .child(vis_list);

        if extra_cnt > 0 {
            let extra_amt = kui::pro_phase(ui, extra_fold_phase_eid(base), req.preview_expanded, 0.24, 0.24);
            if req.preview_expanded || extra_amt > 0.002 {
                let extra_list = build_preview_slice_col(
                    ui,
                    base,
                    req.preview,
                    vis_count,
                    total_prev,
                    req.expanded_mask,
                    wash_bg,
                    p,
                );
                sunken_box = sunken_box.child(kui::pro_fold(
                    ui,
                    extra_fold_eid(base),
                    extra_amt,
                    extra_cnt * 30.0,
                    extra_list,
                ));
            }
        }

        let cnt_txt = buf48(str(total_prev));
        var prev_sec = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .mt(14.0)
            .pt(12.0)
            .pb(6.0)
            .px_pad(16.0)
            .border_t_1()
            .border_color(p.line)
            .flex_col()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .px_pad(2.0)
                    .flex_row()
                    .items_center()
                    .gap(6.0)
                    .child(
                        kui_ui::text_el(ui, prev_title_str)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::div(ui)
                            .min_w(16.0)
                            .h(16.0)
                            .px_pad(4.5)
                            .rounded(4.0)
                            .bg(p.logo_tile)
                            .border_1()
                            .border_color(p.line)
                            .flex_none()
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(
                                kui_ui::text_el(ui, cnt_txt)
                                    .text_size(10.0)
                                    .font_medium()
                                    .text_color(p.text),
                            ),
                    ),
            )
            .child(sunken_box);

        if extra_cnt > 0 {
            let zh = is_zh(ui);
            let more_txt = if req.preview_expanded {
                buf48(if zh { "收起" } else { "Show less" })
            } else if zh {
                buf48(str("还有 ", extra_cnt, " 项影响"))
            } else {
                buf48(str(extra_cnt, " more"))
            };
            let more_btn = render_tactile_btn(
                ui,
                PrTactileBtn {
                    eid: more_btn_eid(base),
                    aria: more_txt,
                    flex_fill: false,
                    height: 26.0,
                    pad_l: 9.0,
                    pad_r: 9.0,
                    radius: 6.0,
                    rest_bg: kgpui::transparent_black(),
                    hover_bg: p.hover,
                    fg: p.text,
                    border: kgpui::transparent_black(),
                    elevated: false,
                    font_size: 12.0,
                },
                kui_ui::text_el(ui, more_txt)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(p.text)
                    .whitespace_nowrap(),
                p,
            );
            prev_sec = prev_sec.child(
                kui_ui::div(ui).ml(4.0).flex_row().justify_start().child(more_btn),
            );
        }

        ask_tree = ask_tree.child(prev_sec);
    }

    // 4. Footer: sliding scope strip, animated scope hint, tactile Deny & Allow buttons
    let avail = available_scopes(req);
    let scope_hint = scope_hint_label(ui, req.scope, req.duration_mins);
    let deny_lbl = kui::tr(ui, "Deny", "拒绝");
    let allow_lbl = scope_button_label(ui, req.scope, req.duration_mins);

    let is_destructive = req.risk == PermissionRisk.Destructive;
    let primary_bg = if is_destructive { p.red } else { p.primary };
    let primary_fg = if is_destructive { kui_ui::rgb(0xffffff) } else { p.on_primary };

    var deny_inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::text_el(ui, deny_lbl)
                .text_size(13.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    if !narrow {
        deny_inner = deny_inner.child(
            kui_ui::div(ui)
                .h(18.0)
                .px_pad(4.5)
                .rounded(4.0)
                .bg(fill_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, "Esc")
                        .text_size(10.0)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }

    var allow_inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(kui::pro_swap_label(
            ui,
            allow_lbl_eid(base),
            allow_lbl,
            13.0,
            primary_fg,
            true,
        ));
    if !narrow {
        allow_inner = allow_inner.child(
            kui_ui::div(ui)
                .h(18.0)
                .px_pad(4.5)
                .rounded(4.0)
                .bg(primary_fg.opacity(0.16))
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::svg_el(ui, ENTER_MINI_SVG, 11.0, 24.0, primary_fg.opacity(0.84))),
        );
    }

    let deny_btn = render_tactile_btn(
        ui,
        PrTactileBtn {
            eid: deny_btn_eid(base),
            aria: deny_lbl,
            flex_fill: narrow,
            height: 30.0,
            pad_l: 12.0,
            pad_r: if narrow { 12.0 } else { 8.0 },
            radius: 7.0,
            rest_bg: card_bg,
            hover_bg: wash_bg,
            fg: p.ink,
            border: p.line_strong,
            elevated: true,
            font_size: 13.0,
        },
        deny_inner,
        p,
    );

    let allow_btn = render_tactile_btn(
        ui,
        PrTactileBtn {
            eid: allow_btn_eid(base),
            aria: allow_lbl,
            flex_fill: narrow,
            height: 30.0,
            pad_l: 12.0,
            pad_r: if narrow { 12.0 } else { 8.0 },
            radius: 7.0,
            rest_bg: primary_bg,
            hover_bg: kui::pro_mix_color(primary_bg, primary_fg, 0.12),
            fg: primary_fg,
            border: kgpui::transparent_black(),
            elevated: true,
            font_size: 13.0,
        },
        allow_inner,
        p,
    );

    var footer = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .mt(if req.preview.len == 0 { 14.0 } else { 6.0 })
        .pt(13.0)
        .pb(16.0)
        .px_pad(16.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .gap(10.0);

    if avail.len > 1 {
        footer = footer.child(build_scope_strip(
            ui,
            base,
            avail,
            req.scope,
            req.duration_mins,
            card_bg,
            sunken_bg,
            p,
        ));
    }

    footer = footer
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .overflow_hidden()
                .child(kui::pro_swap_label(
                    ui,
                    scope_hint_eid(base),
                    scope_hint,
                    11.0,
                    p.muted,
                    false,
                )),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .justify_end()
                .gap(8.0)
                .child(deny_btn)
                .child(allow_btn),
        );

    ask_tree.child(footer)
}

fn build_resolved_row(
    req: PermissionRequest&,
    ui: kui_ui::Ui&,
    base: u64,
    action_loc: const u8[:],
    has_timed_rem: bool,
    rem_secs: i64,
    drain_ratio: f32,
    wash_bg: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let dec_val = if req.has_decision {
        req.decision
    } else {
        PermissionDecision {
            allowed: true,
            scope: PermissionScope.Timed,
            expired: false,
        }
    };
    let zh = is_zh(ui);
    let dur_mins = req.duration_mins;
    let total_grant_secs = dur_mins * 60;

    let settled_age, settled_moving = req.settled_clock.time(0.28, rm);
    if settled_moving {
        ui.request_animation_frame();
    }
    let settled_chk_on = dec_val.allowed && (rm || settled_age > 0.012);

    var head_lead: u8[..64] = [];
    var note_line: u8[..160] = [];
    var ghost_lbl: const u8[:] = "";

    let icon_el = if dec_val.allowed {
        match dec_val.scope {
            Once => {
                head_lead = buf64(if zh { "已允许一次" } else { "Allowed once" });
                note_line.append(if zh { "仅本次调用有效 · " } else { "Single request grant · " });
                let rem_n = utf8_clip(req.target, 160 - note_line.len);
                if rem_n > 0 { note_line.append(req.target[0..rem_n]); }
            },
            Timed => {
                if dur_mins == 60 {
                    head_lead = buf64(if zh { "已允许 1 小时" } else { "Allowed for 1 hour" });
                } else if zh {
                    head_lead = buf64(str("已允许 ", dur_mins, " 分钟"));
                } else {
                    head_lead = buf64(str("Allowed for ", dur_mins, " min"));
                }
                let rem_s = if has_timed_rem { rem_secs } else { total_grant_secs };
                note_line.append(format_remaining_grant(rem_s, zh));
                note_line.append(" · ");
                let rem_n = utf8_clip(req.target, 160 - note_line.len);
                if rem_n > 0 { note_line.append(req.target[0..rem_n]); }
            },
            Always => {
                head_lead = buf64(if zh { "已设为始终允许" } else { "Always allowed" });
                note_line.append(if zh { "长期生效，可随时撤销 · " } else { "Active until revoked · " });
                let rem_n = utf8_clip(req.target, 160 - note_line.len);
                if rem_n > 0 { note_line.append(req.target[0..rem_n]); }
            },
        }
        ghost_lbl = kui::tr(ui, "Revoke", "撤销");
        kui::pro_check_draw(ui, settled_chk_eid(base), settled_chk_on, 18.0, false, p.green)
    } else if dec_val.expired {
        head_lead = buf64(if zh { "限时授权已到期" } else { "Grant expired" });
        note_line.append(if zh { "授权窗口已结束 · " } else { "Timed window ended · " });
        let rem_n = utf8_clip(req.target, 160 - note_line.len);
        if rem_n > 0 { note_line.append(req.target[0..rem_n]); }
        ghost_lbl = kui::tr(ui, "Ask again", "重新授权");
        kui::pro_icon(ui, kui::ProIcon.Clock, 17.0, p.muted)
    } else {
        head_lead = buf64(if zh { "已拒绝权限" } else { "Denied" });
        note_line.append(if zh { "已拦截 · " } else { "Blocked · " });
        let rem_n = utf8_clip(req.target, 160 - note_line.len);
        if rem_n > 0 { note_line.append(req.target[0..rem_n]); }
        ghost_lbl = kui::tr(ui, "Change", "更改决定");
        kui_ui::svg_el(ui, CIRCLE_CROSS_SVG, 17.5, 24.0, p.red_ink)
    };

    var action_dot: u8[..136] = [];
    action_dot.append("· ");
    let ad_n = utf8_clip(action_loc, 136 - action_dot.len);
    if ad_n > 0 { action_dot.append(action_loc[0..ad_n]); }

    let revoke_btn = render_tactile_btn(
        ui,
        PrTactileBtn {
            eid: revoke_btn_eid(base),
            aria: ghost_lbl,
            flex_fill: false,
            height: 26.0,
            pad_l: 9.0,
            pad_r: 9.0,
            radius: 6.0,
            rest_bg: kgpui::transparent_black(),
            hover_bg: p.hover,
            fg: p.text,
            border: kgpui::transparent_black(),
            elevated: false,
            font_size: 12.0,
        },
        kui_ui::text_el(ui, ghost_lbl)
            .text_size(12.0)
            .font_medium()
            .text_color(p.text)
            .whitespace_nowrap(),
        p,
    );

    var res_row = kui_ui::div(ui)
        .relative()
        .w_full()
        .min_w_0()
        .min_h(58.0)
        .pl(16.0)
        .pr(10.0)
        .py_pad(10.0)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(icon_el)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(1.5)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .min_w_0()
                        .flex_row()
                        .items_center()
                        .gap(5.0)
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, head_lead)
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.strong)
                                .whitespace_nowrap()
                                .flex_none(),
                        )
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .overflow_hidden()
                                .child(
                                    kui_ui::text_el(ui, action_dot)
                                        .text_size(13.0)
                                        .text_color(p.muted)
                                        .truncate(),
                                ),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, note_line)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                ),
        )
        .child(revoke_btn);

    // Responsive draining bar (percentage width of the card, NEVER hardcoded 416px canvas!)
    if has_timed_rem {
        res_row = res_row.child(
            kui_ui::div(ui)
                .id_u64(drain_track_eid(base))
                .absolute()
                .left(0.0)
                .right(0.0)
                .bottom(0.0)
                .h(2.0)
                .bg(wash_bg)
                .child(
                    kui_ui::div(ui)
                        .id_u64(drain_fill_eid(base))
                        .h_full()
                        .w_pct(kui_ui::clamp01(drain_ratio))
                        .bg(p.green.opacity(0.82)),
                ),
        );
    }
    res_row
}

// --- Main Render Entry Points (1:1 with permission_request.rs L619-1649) ---

fn render(req: PermissionRequest&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let base = req_base_eid(req.id_buf);

    if req.loading {
        return render_loading_state(req, ui, base, rm, p);
    }
    if req.empty {
        return render_empty_state(ui, base);
    }

    let now = kui_ui::now_secs();
    if req.boot_at_secs < 0.0 || now < req.boot_at_secs {
        req.boot_at_secs = now;
    }

    // 1. Handle clicks & focus-scoped keyboard shortcuts (`Left`/`Right`/`Return`/`Escape`/`Space`)
    handle_interactions(req, ui, base, rm);

    // 2. Tick active timed grant countdown (`duration_mins * 60` seconds)
    let total_grant_secs = max(1, req.duration_mins) * 60;
    var has_timed_rem = false;
    var rem_secs = total_grant_secs;
    var drain_ratio: f32 = 1.0;

    if req.has_decision
        && req.decision.allowed
        && !req.decision.expired
        && req.decision.scope == PermissionScope.Timed
        && req.has_granted_at
    {
        let elapsed = max(0.0, (now - req.granted_at_secs) as f32);
        let total_f = total_grant_secs as f32;
        if elapsed >= total_f {
            let exp = PermissionDecision {
                allowed: false,
                scope: PermissionScope.Timed,
                expired: true,
            };
            req.decision = exp;
            req.has_granted_at = false;
            push_event(
                req,
                PermissionRequestEvent.DecisionChanged {
                    has_decision: true,
                    decision: exp,
                },
            );
        } else {
            let rem_f = max(0.0, total_f - elapsed);
            rem_secs = ceil(rem_f as f64) as i64;
            drain_ratio = kui_ui::clamp01(rem_f / total_f);
            has_timed_rem = true;
            if !rm {
                ui.request_animation_frame();
            }
        }
    }

    // 3. Pending avatar twinkle RAF (1:1 with permission_request.rs L700-702)
    if !req.has_decision && !rm {
        ui.request_animation_frame();
    }

    // 4. Responsive container width measurement (`narrow = cw < 340`)
    let measured = ui.bounds_of(card_wrap_eid(base)).size.width;
    let est_w = min(416.0, max(160.0, ui.viewport_w - 32.0));
    let cw = if measured > 20.0 { measured } else { est_w };
    req.measured_width = cw;
    let narrow = cw < 340.0;

    // 5. Surface tokens (1:1 with permission_request.rs L707-721, L999-1003)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let sunken_bg = if p.dark { kui_ui::rgb(0x161619) } else { kui_ui::rgb(0xf7f7f8) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.08) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.06) };
    let wash_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.04) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.03) };

    let action_loc: const u8[:] = if req.action == DEFAULT_ACTION {
        kui::tr(ui, DEFAULT_ACTION, "推送到 main 主分支")
    } else {
        req.action
    };
    let reason_loc: const u8[:] = if req.reason == DEFAULT_REASON {
        kui::tr(
            ui,
            DEFAULT_REASON,
            "针对结账偶发失败用例的修复已通过代码评审与全部自动化检查。",
        )
    } else {
        req.reason
    };

    // 6. Smooth `pro_fold` morph between Pending Ask (`326px`) and Resolved status row (`58px`)
    let is_pending = !req.has_decision;
    let ask_amt = kui::pro_phase(ui, ask_fold_phase_eid(base), is_pending, 0.24, 0.24);
    let res_amt = kui::pro_phase(ui, res_fold_phase_eid(base), !is_pending, 0.24, 0.24);

    var card_shell = kui_ui::div(ui)
        .id_u64(card_shell_eid(base))
        .w_full()
        .min_w_0()
        .rounded(11.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(permission_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col();

    if is_pending || ask_amt > 0.002 {
        let ask_tree = build_ask_tree(
            req,
            ui,
            base,
            narrow,
            action_loc,
            reason_loc,
            card_bg,
            sunken_bg,
            fill_bg,
            wash_bg,
            p,
        );
        card_shell = card_shell.child(kui::pro_fold(
            ui,
            ask_fold_eid(base),
            ask_amt,
            326.0,
            ask_tree,
        ));
    }

    if !is_pending || res_amt > 0.002 {
        let res_row = build_resolved_row(
            req,
            ui,
            base,
            action_loc,
            has_timed_rem,
            rem_secs,
            drain_ratio,
            wash_bg,
            rm,
            p,
        );
        card_shell = card_shell.child(kui::pro_fold(
            ui,
            res_fold_eid(base),
            res_amt,
            58.0,
            res_row,
        ));
    }

    let card_wrap = kui_ui::div(ui)
        .id_u64(card_wrap_eid(base))
        .w_full()
        .max_w(416.0)
        .min_w_0()
        .flex_col()
        .child(card_shell);

    var a11y_label: u8[..224] = [];
    a11y_label.append(req.agent_name);
    a11y_label.append(" wants to ");
    let a_rem = utf8_clip(req.action, 224 - a11y_label.len);
    if a_rem > 0 { a11y_label.append(req.action[0..a_rem]); }

    var root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Dialog)
        .aria_label(a11y_label)
        .tab_index(0)
        .relative()
        .w_full()
        .min_w_0()
        .py_pad(28.0)
        .px_pad(16.0)
        .flex_col()
        .items_center()
        .justify_center()
        .border_1()
        .border_color(kgpui::transparent_black())
        .rounded(12.0)
        .focus_ring(p.focus)
        .child(card_wrap);

    // 7. Floating `.overlay()` auto-expiring toast (zero layout shift on card!)
    if req.has_toast {
        let toast_lbl = scope_button_label(ui, req.toast_scope, req.duration_mins);
        let t_eid = toast_eid(base);
        let hover_toast = ui.is_hovered(t_eid);
        let eff_age = max(
            0.0,
            ((if hover_toast && req.toast_timer.hover_start >= 0.0 {
                req.toast_timer.hover_start
            } else {
                now
            }) - req.toast_timer.started - req.toast_timer.paused) as f32,
        );
        if eff_age >= 2.60 {
            req.has_toast = false;
        } else {
            root_el = root_el.child(
                kui::pro_timed_toast(ui, t_eid, req.toast_timer, toast_lbl).overlay(),
            );
        }
    }

    root_el
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, req: PermissionRequest&) -> kui_ui::El {
    render(req, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: PermissionRequest[16] = [PermissionRequest {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("permission-request"); }
    buf48(str("permission-request-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let req .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        req = new(sid);
    }
    req.render(ui)
}

// Legacy helper retained for source compatibility.
fn render_permission_request(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let req .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        req = new(id_name);
    }
    req.render(ui)
}
