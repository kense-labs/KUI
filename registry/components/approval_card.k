// ApprovalCard — Agent tool-call approval card with risk badge, pausing countdown ring,
// inline subject editor, and spring-folded resolved morph.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/approval_card.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs (L997-1007)

namespace kui_approval_card;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.editor;
import primitives.clipboard;
import components.pro_chrome;

// --- Constants & SVG Artwork (1:1 with approval_card.rs L25-27) ---

const MAX_RECIPIENTS: i64 = 16;
const MAX_DETAILS: i64 = 16;
const MAX_EVENTS: i64 = 16;

const SPARK_BOT_SVG: const u8[:] = "<path d=\"M12 3.5 13.9 9l5.6 1.9-5.6 1.9L12 18.5l-1.9-5.7-5.6-1.9L10.1 9 12 3.5Z\" fill=\"currentColor\"></path>";
const MAIL_STROKE_SVG: const u8[:] = "<path d=\"M4 6.5h16v11H4z\" stroke=\"currentColor\" stroke-width=\"1.7\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"></path><path d=\"m4.5 7 7.5 6 7.5-6\" stroke=\"currentColor\" stroke-width=\"1.7\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"></path>";
const RESOLVED_CROSS_SVG: const u8[:] = "<path d=\"M4.8 4.8 11.2 11.2M11.2 4.8 4.8 11.2\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" fill=\"none\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:approval_card:slot0",  "demo:approval_card:slot1",
    "demo:approval_card:slot2",  "demo:approval_card:slot3",
    "demo:approval_card:slot4",  "demo:approval_card:slot5",
    "demo:approval_card:slot6",  "demo:approval_card:slot7",
    "demo:approval_card:slot8",  "demo:approval_card:slot9",
    "demo:approval_card:slot10", "demo:approval_card:slot11",
    "demo:approval_card:slot12", "demo:approval_card:slot13",
    "demo:approval_card:slot14", "demo:approval_card:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in approval_card.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn card_base_eid(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id.len > 0 { id } else { "approval-card" })
}

fn shell_measure_eid(base: u64) -> u64 { eid_key(base, "shell-measure") }
fn outer_shell_eid(base: u64) -> u64 { eid_key(base, "outer-shell") }
fn inner_card_eid(base: u64) -> u64 { eid_key(base, "inner-card") }
fn always_chk_eid(base: u64) -> u64 { eid_key(base, "always-chk") }
fn always_chk_draw_eid(base: u64) -> u64 { eid_key(base, "always-chk-draw") }
fn always_hov_eid(base: u64) -> u64 { eid_key(base, "always-hov") }
fn edit_btn_eid(base: u64) -> u64 { eid_key(base, "edit-btn") }
fn edit_swap_lbl_eid(base: u64) -> u64 { eid_key(base, "edit-swap-lbl") }
fn subject_editor_eid(base: u64) -> u64 { eid_key(base, "subject-editor") }
fn deny_btn_eid(base: u64) -> u64 { eid_key(base, "deny-btn") }
fn approve_btn_eid(base: u64) -> u64 { eid_key(base, "approve-btn") }
fn reset_btn_eid(base: u64) -> u64 { eid_key(base, "reset-btn") }
fn resolved_chk_eid(base: u64) -> u64 { eid_key(base, "resolved-chk") }
fn res_status_lbl_eid(base: u64) -> u64 { eid_key(base, "res-status-lbl") }
fn pending_fold_eid(base: u64) -> u64 { eid_key(base, "pending-fold") }
fn pending_fold_phase_eid(base: u64) -> u64 { eid_key(base, "pending-fold-phase") }
fn resolved_fold_eid(base: u64) -> u64 { eid_key(base, "resolved-fold") }
fn resolved_fold_phase_eid(base: u64) -> u64 { eid_key(base, "resolved-fold-phase") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "toast-banner") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "loading-shell") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty-shell") }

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

fn trim_slice(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = src.len;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn approval_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types & Enums (1:1 with approval_card.rs) ---

enum ApprovalRisk {
    Low,
    Medium,
    High,
}

enum ApprovalStatus {
    Pending,
    Approved,
    Denied,
}

enum ApprovalDenyReason {
    User,
    Timeout,
}

enum ApprovalActionsPlacement {
    Tray,
    Card,
}

struct ApprovalDetail {
    label: u8[..64] = [],
    value: u8[..256] = [],
}

fn detail_new(label: const u8[:], value: const u8[:]) -> ApprovalDetail {
    ApprovalDetail {
        label: buf64(label),
        value: buf256(value),
    }
}

fn new(label: const u8[:], value: const u8[:]) -> ApprovalDetail {
    detail_new(label, value)
}

struct RecipientEntry {
    name: u8[..64] = [],
}

enum ApprovalCardEvent {
    Approved {
        always: bool,
        has_edited_subject: bool,
        edited_subject: u8[..256],
    },
    Denied {
        reason: ApprovalDenyReason,
    },
    Expired,
    AlwaysAllowChanged {
        always: bool,
    },
    EditToggled {
        editing: bool,
    },
    Reset,
}

fn risk_full_label(ui: const kui_ui::Ui&, risk: ApprovalRisk) -> const u8[:] {
    match risk {
        Low => kui::tr(ui, "Low risk", "低风险"),
        Medium => kui::tr(ui, "Medium risk", "中风险"),
        High => kui::tr(ui, "High risk", "高风险"),
    }
}

fn risk_short_label(ui: const kui_ui::Ui&, risk: ApprovalRisk) -> const u8[:] {
    match risk {
        Low => kui::tr(ui, "Low", "低风险"),
        Medium => kui::tr(ui, "Medium", "中风险"),
        High => kui::tr(ui, "High", "高风险"),
    }
}

fn format_mm_ss(total_secs: i64) -> u8[..16] {
    let clamped = if total_secs < 0 { 0 } else { total_secs };
    let mins = clamped / 60;
    let secs = clamped % 60;
    var out: u8[..16] = [];
    out.append(str(mins, ":", if secs < 10 { "0" } else { "" }, secs));
    out
}

fn default_recipients_list() -> RecipientEntry[..16] {
    var out: RecipientEntry[..16] = [];
    out.push(RecipientEntry { name: buf64("Mia") });
    out.push(RecipientEntry { name: buf64("Jonas") });
    out.push(RecipientEntry { name: buf64("Sara") });
    out.push(RecipientEntry { name: buf64("Alex") });
    out
}

fn default_details_list() -> ApprovalDetail[..16] {
    var out: ApprovalDetail[..16] = [];
    out.push(detail_new("Subject", "What's new in October"));
    out.push(detail_new("Send", "Today, 9:00 AM"));
    out
}

// --- Primary Component State ---

struct ApprovalCard {
    id_buf: u8[..64] = [],

    has_prompt: bool = true,
    prompt: u8[..256] = [],

    has_tray_label: bool = false,
    tray_label: u8[..128] = [],

    title: u8[..128] = [],

    has_description: bool = true,
    description: u8[..160] = [],

    has_risk: bool = true,
    risk: ApprovalRisk = ApprovalRisk.Medium,

    has_icon: bool = false,
    icon: kui::ProIcon = kui::ProIcon.Mail,

    recipients: RecipientEntry[..16] = [],
    extra_recipients: i64 = 38,

    details: ApprovalDetail[..16] = [],

    allow_always: bool = true,
    always_checked: bool = false,
    shortcuts: bool = true,

    editable: bool = false,
    editing: bool = false,
    has_edited_subject: bool = false,
    edited_subject: u8[..256] = [],
    subject_editor_init: bool = false,
    subject_editor: kui::Editor = kui::Editor { id: 0, .. },

    placement: ApprovalActionsPlacement = ApprovalActionsPlacement.Tray,
    status: ApprovalStatus = ApprovalStatus.Pending,
    has_deny_reason: bool = false,
    deny_reason: ApprovalDenyReason = ApprovalDenyReason.User,

    has_expires_in: bool = true,
    expires_in: i64 = 45,
    accumulated_secs: f32 = 0.0,
    last_tick_secs: f64 = -1.0,
    card_hovered: bool = false,

    resolved_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    loading_started_secs: f64 = -1.0,
    measured_width: f32 = 420.0,

    toast_kind: i64 = 0, // 0=none, 1=approved, 2=approved_always
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},

    loading: bool = false,
    empty: bool = false,

    event_log: ApprovalCardEvent[..16] = [],
}

fn push_event(card: ApprovalCard&, ev: ApprovalCardEvent) {
    if card.event_log.len < MAX_EVENTS {
        card.event_log.push(ev);
    }
}

// Create an ApprovalCard preloaded with the October campaign newsletter approval scene.
fn new(id: const u8[:] = "approval-card") -> ApprovalCard {
    let base = card_base_eid(id);
    ApprovalCard {
        id_buf: buf64(id),
        has_prompt: true,
        prompt: buf256("I drafted the October newsletter. Ready to send?"),
        has_tray_label: false,
        tray_label: [],
        title: buf128("Send campaign email"),
        has_description: true,
        description: buf160("October product update · Newsletter"),
        has_risk: true,
        risk: ApprovalRisk.Medium,
        has_icon: false,
        icon: kui::ProIcon.Mail,
        recipients: default_recipients_list(),
        extra_recipients: 38,
        details: default_details_list(),
        allow_always: true,
        always_checked: false,
        shortcuts: true,
        editable: false,
        editing: false,
        has_edited_subject: false,
        edited_subject: [],
        subject_editor_init: false,
        subject_editor: kui::Editor {
            id: subject_editor_eid(base),
            mode: kui::InputMode.Single,
            ..
        },
        placement: ApprovalActionsPlacement.Tray,
        status: ApprovalStatus.Pending,
        has_deny_reason: false,
        deny_reason: ApprovalDenyReason.User,
        has_expires_in: true,
        expires_in: 45,
        accumulated_secs: 0.0,
        last_tick_secs: -1.0,
        card_hovered: false,
        resolved_clock: kui_ui::phase_clock_new(),
        loading_started_secs: -1.0,
        measured_width: 420.0,
        toast_kind: 0,
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        event_log: [],
    }
}

// Legacy helper retained for source compatibility.
fn populate_default_card(card: ApprovalCard&, id: const u8[:], _ui: const kui_ui::Ui&) {
    card = new(id);
}

// --- Fluent Builders (1:1 Rust Parity) ---

fn with_prompt(card: ApprovalCard, prompt: const u8[:]) -> ApprovalCard {
    var out = card;
    out.has_prompt = prompt.len > 0;
    out.prompt = buf256(prompt);
    out
}

fn without_prompt(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.has_prompt = false;
    out.prompt.resize(0);
    out
}

fn with_label(card: ApprovalCard, label: const u8[:]) -> ApprovalCard {
    var out = card;
    out.has_tray_label = label.len > 0;
    out.tray_label = buf128(label);
    out
}

fn without_label(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.has_tray_label = false;
    out.tray_label.resize(0);
    out
}

fn with_title(card: ApprovalCard, title: const u8[:]) -> ApprovalCard {
    var out = card;
    out.title = buf128(title);
    out
}

fn with_description(card: ApprovalCard, description: const u8[:]) -> ApprovalCard {
    var out = card;
    out.has_description = description.len > 0;
    out.description = buf160(description);
    out
}

fn without_description(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.has_description = false;
    out.description.resize(0);
    out
}

fn with_risk(card: ApprovalCard, risk: ApprovalRisk) -> ApprovalCard {
    var out = card;
    out.has_risk = true;
    out.risk = risk;
    out
}

fn without_risk(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.has_risk = false;
    out
}

fn with_icon(card: ApprovalCard, icon: kui::ProIcon) -> ApprovalCard {
    var out = card;
    out.has_icon = true;
    out.icon = icon;
    out
}

fn without_icon(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.has_icon = false;
    out
}

fn with_recipients(card: ApprovalCard, names: const (const u8[:])[:], extra_count: i64 = 0) -> ApprovalCard {
    var out = card;
    out.recipients.resize(0);
    var idx: i64 = 0;
    while idx < names.len && out.recipients.len < MAX_RECIPIENTS {
        out.recipients.push(RecipientEntry { name: buf64(names[idx]) });
        idx += 1;
    }
    out.extra_recipients = if extra_count < 0 { 0 } else { extra_count };
    out
}

fn without_recipients(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.recipients.resize(0);
    out.extra_recipients = 0;
    out
}

fn with_details(card: ApprovalCard, items: const ApprovalDetail[:]) -> ApprovalCard {
    var out = card;
    out.details.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.details.len < MAX_DETAILS {
        out.details.push(items[idx]);
        idx += 1;
    }
    out.subject_editor_init = false;
    out
}

fn without_details(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.details.resize(0);
    out.subject_editor_init = false;
    out
}

fn with_allow_always(card: ApprovalCard, allow_always: bool) -> ApprovalCard {
    var out = card;
    out.allow_always = allow_always;
    out
}

fn with_expires_in(card: ApprovalCard, seconds: i64) -> ApprovalCard {
    var out = card;
    if seconds <= 0 {
        out.has_expires_in = false;
        out.expires_in = 0;
    } else {
        out.has_expires_in = true;
        out.expires_in = seconds;
    }
    out.accumulated_secs = 0.0;
    out.last_tick_secs = -1.0;
    out
}

fn without_expires_in(card: ApprovalCard) -> ApprovalCard {
    var out = card;
    out.has_expires_in = false;
    out.expires_in = 0;
    out.accumulated_secs = 0.0;
    out.last_tick_secs = -1.0;
    out
}

fn with_shortcuts(card: ApprovalCard, shortcuts: bool) -> ApprovalCard {
    var out = card;
    out.shortcuts = shortcuts;
    out
}

fn with_editable(card: ApprovalCard, editable: bool) -> ApprovalCard {
    var out = card;
    out.editable = editable;
    out
}

fn with_actions_placement(card: ApprovalCard, placement: ApprovalActionsPlacement) -> ApprovalCard {
    var out = card;
    out.placement = placement;
    out
}

fn with_status(card: ApprovalCard, status: ApprovalStatus) -> ApprovalCard {
    var out = card;
    out.status = status;
    out
}

fn with_loading(card: ApprovalCard, loading: bool) -> ApprovalCard {
    var out = card;
    out.loading = loading;
    out
}

fn with_empty(card: ApprovalCard, empty: bool) -> ApprovalCard {
    var out = card;
    out.empty = empty;
    out
}

// --- Getters & Mutators (1:1 Rust Parity) ---

fn id(card: const ApprovalCard&) -> const u8[:] {
    card.id_buf
}

fn status(card: const ApprovalCard&) -> ApprovalStatus {
    card.status
}

fn deny_reason(card: const ApprovalCard&) -> ApprovalDenyReason, bool {
    return card.deny_reason, card.has_deny_reason;
}

fn is_always_allowed(card: const ApprovalCard&) -> bool {
    card.always_checked
}

fn is_editing(card: const ApprovalCard&) -> bool {
    card.editing
}

fn edited_subject(card: const ApprovalCard&) -> const u8[:], bool {
    return card.edited_subject, card.has_edited_subject;
}

fn set_loading(card: ApprovalCard&, loading: bool) {
    card.loading = loading;
}

fn is_loading(card: const ApprovalCard&) -> bool {
    card.loading
}

fn set_empty(card: ApprovalCard&, empty: bool) {
    card.empty = empty;
}

fn is_empty(card: const ApprovalCard&) -> bool {
    card.empty
}

fn remaining_seconds(card: const ApprovalCard&) -> i64, bool {
    if !card.has_expires_in || card.expires_in <= 0 {
        return 0, false;
    }
    let total = card.expires_in as f32;
    let rem_f = max(0.0, total - card.accumulated_secs);
    let rem = ceil(rem_f as f64) as i64;
    return rem, true;
}

fn events(card: const ApprovalCard&) -> const ApprovalCardEvent[:] {
    card.event_log
}

fn drain_events(card: ApprovalCard&) -> ApprovalCardEvent[..16] {
    var out: ApprovalCardEvent[..16] = [];
    var idx: i64 = 0;
    while idx < card.event_log.len {
        out.push(card.event_log[idx]);
        idx += 1;
    }
    card.event_log.resize(0);
    out
}

fn commit_subject_from_editor(card: ApprovalCard&) {
    let trimmed = trim_slice(card.subject_editor.value);
    if trimmed.len > 0 {
        let saved = buf256(trimmed);
        card.has_edited_subject = true;
        card.edited_subject = saved;
        if card.details.len > 0 {
            card.details[0].value = saved;
        }
    }
}

fn ensure_subject_editor(card: ApprovalCard&, base: u64) {
    let ed_eid = subject_editor_eid(base);
    card.subject_editor.id = ed_eid;
    card.subject_editor.mode = kui::InputMode.Single;
    if !card.subject_editor_init {
        if card.details.len > 0 {
            kui::set_text(card.subject_editor, card.details[0].value);
        } else {
            kui::set_text(card.subject_editor, "");
        }
        card.subject_editor_init = true;
    }
}

fn approve(card: ApprovalCard&, rm: bool = false) {
    if card.status != ApprovalStatus.Pending {
        return;
    }
    if card.editing && card.subject_editor_init {
        commit_subject_from_editor(card);
    }
    card.editing = false;
    card.status = ApprovalStatus.Approved;
    card.has_deny_reason = false;
    card.last_tick_secs = -1.0;
    card.resolved_clock.restart(rm || kui::disabled_motion());
    card.toast_kind = if card.always_checked { 2 } else { 1 };
    card.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
    push_event(
        card,
        ApprovalCardEvent.Approved {
            always: card.always_checked,
            has_edited_subject: card.has_edited_subject,
            edited_subject: card.edited_subject,
        },
    );
}

fn deny(card: ApprovalCard&, reason: ApprovalDenyReason, rm: bool = false) {
    if card.status != ApprovalStatus.Pending {
        return;
    }
    card.editing = false;
    card.status = ApprovalStatus.Denied;
    card.has_deny_reason = true;
    card.deny_reason = reason;
    card.last_tick_secs = -1.0;
    card.resolved_clock.restart(rm || kui::disabled_motion());
    if reason == ApprovalDenyReason.Timeout {
        push_event(card, ApprovalCardEvent.Expired);
    }
    push_event(card, ApprovalCardEvent.Denied { reason: reason });
}

fn reset(card: ApprovalCard&) {
    card.status = ApprovalStatus.Pending;
    card.has_deny_reason = false;
    card.accumulated_secs = 0.0;
    card.last_tick_secs = -1.0;
    card.editing = false;
    card.toast_kind = 0;
    card.toast_timer = kui::ProToastTimer {};
    push_event(card, ApprovalCardEvent.Reset);
}

fn toggle_always(card: ApprovalCard&) {
    if card.status != ApprovalStatus.Pending {
        return;
    }
    card.always_checked = !card.always_checked;
    push_event(card, ApprovalCardEvent.AlwaysAllowChanged { always: card.always_checked });
}

// --- Focus, Hover, Keyboard, & Countdown Helpers ---

fn is_card_hovered(ui: const kui_ui::Ui&, base: u64) -> bool {
    let h = ui.hovered_eid;
    if h == 0 { return false; }
    h == base
        || h == shell_measure_eid(base)
        || h == outer_shell_eid(base)
        || h == inner_card_eid(base)
        || h == always_chk_eid(base)
        || h == edit_btn_eid(base)
        || h == deny_btn_eid(base)
        || h == approve_btn_eid(base)
        || h == reset_btn_eid(base)
        || h == subject_editor_eid(base)
}

fn is_card_focused(ui: const kui_ui::Ui&, base: u64) -> bool {
    let f = ui.focused_eid;
    if f == 0 { return false; }
    f == base
        || f == always_chk_eid(base)
        || f == edit_btn_eid(base)
        || f == deny_btn_eid(base)
        || f == approve_btn_eid(base)
        || f == reset_btn_eid(base)
        || f == subject_editor_eid(base)
}

fn scan_keydown(ui: const kui_ui::Ui&, target: const u8[:]) -> bool, bool {
    var matched = false;
    var has_mod = false;
    var idx: i64 = 0;
    while idx < ui.events.len {
        let ev = ui.events[idx];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            if ui.event_key_name(ev) == target {
                matched = true;
                if ev.meta || ev.ctrl { has_mod = true; }
            }
        }
        idx += 1;
    }
    return matched, has_mod;
}

fn key_activate_on(ui: const kui_ui::Ui&, target_eid: u64) -> bool {
    if !ui.is_focused(target_eid) { return false; }
    let ret, ret_mod = scan_keydown(ui, "Return");
    let sp1, _ = scan_keydown(ui, "Space");
    let sp2, _ = scan_keydown(ui, " ");
    (ret && !ret_mod) || sp1 || sp2
}

fn tick_countdown(card: ApprovalCard&, paused: bool, ui: kui_ui::Ui&, rm: bool) -> bool, i64, f32 {
    if !card.has_expires_in || card.expires_in <= 0 {
        return false, 0, 0.0;
    }
    if card.status != ApprovalStatus.Pending {
        card.last_tick_secs = -1.0;
        return false, 0, 0.0;
    }
    let total = card.expires_in as f32;
    let now = kui_ui::now_secs();
    if paused {
        card.last_tick_secs = now;
    } else {
        if card.last_tick_secs >= 0.0 && now >= card.last_tick_secs {
            let raw_dt = (now - card.last_tick_secs) as f32;
            let dt = if kui_ui::test_clock_enabled {
                max(0.0, raw_dt)
            } else {
                clamp(raw_dt, 0.0, 0.5)
            };
            card.accumulated_secs = min(total, card.accumulated_secs + dt);
        }
        card.last_tick_secs = now;
        if card.accumulated_secs >= total {
            card.deny(ApprovalDenyReason.Timeout, rm);
            return false, 0, 0.0;
        }
        ui.request_animation_frame();
    }
    let rem_secs = max(0.0, total - card.accumulated_secs);
    let ratio = kui_ui::clamp01(rem_secs / total);
    let rem_i = ceil(rem_secs as f64) as i64;
    return true, rem_i, ratio;
}

fn update_interactions(card: ApprovalCard&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    let eid_chk = always_chk_eid(base);
    let eid_edit = edit_btn_eid(base);
    let eid_ed = subject_editor_eid(base);
    let eid_deny = deny_btn_eid(base);
    let eid_ok = approve_btn_eid(base);
    let eid_reset = reset_btn_eid(base);

    let was_editing = card.editing;
    var handled_key = false;

    if card.status == ApprovalStatus.Pending {
        // 1. Active inline subject Editor processes text/keys first when editing.
        if was_editing {
            ensure_subject_editor(card, base);
            let edit_ev = kui::edit_input(card.subject_editor, ui);
            match edit_ev {
                Submitted => {
                    commit_subject_from_editor(card);
                    card.editing = false;
                    ui.set_focus(base, true);
                    push_event(card, ApprovalCardEvent.EditToggled { editing: false });
                    handled_key = true;
                },
                Cancelled => {
                    if card.details.len > 0 {
                        kui::set_text(card.subject_editor, card.details[0].value);
                    } else {
                        kui::set_text(card.subject_editor, "");
                    }
                    card.editing = false;
                    ui.set_focus(base, true);
                    push_event(card, ApprovalCardEvent.EditToggled { editing: false });
                    handled_key = true;
                },
                Changed => {
                    handled_key = true;
                },
                None => {},
            }
        }

        // 1b. Explicit `⌘↵` / `Ctrl+Return` chord approves immediately when any non-editor card element is focused.
        let ret_down, ret_mod = scan_keydown(ui, "Return");
        if !was_editing && ret_down && ret_mod && is_card_focused(ui, base) {
            card.approve(rm);
            return;
        }

        // 2. Checkbox click or Space/Return activation.
        if card.allow_always {
            let chk_act = ui.was_clicked(eid_chk) || (!was_editing && key_activate_on(ui, eid_chk));
            if chk_act {
                card.toggle_always();
                handled_key = true;
            }
        }

        // 3. Edit / Done toggle button (when editable).
        if card.editable {
            let edit_act = ui.was_clicked(eid_edit) || (!was_editing && key_activate_on(ui, eid_edit));
            if edit_act {
                if was_editing {
                    commit_subject_from_editor(card);
                    card.editing = false;
                    ui.set_focus(base, true);
                    push_event(card, ApprovalCardEvent.EditToggled { editing: false });
                } else {
                    card.editing = true;
                    ensure_subject_editor(card, base);
                    if card.details.len > 0 {
                        kui::set_text(card.subject_editor, card.details[0].value);
                    }
                    ui.set_focus(eid_ed, true);
                    push_event(card, ApprovalCardEvent.EditToggled { editing: true });
                }
                handled_key = true;
            }
        }

        // 4. Deny button click or focused activation.
        if card.status == ApprovalStatus.Pending {
            let deny_act = ui.was_clicked(eid_deny) || (!was_editing && key_activate_on(ui, eid_deny));
            if deny_act {
                card.deny(ApprovalDenyReason.User, rm);
                handled_key = true;
            }
        }

        // 5. Approve button click or focused activation.
        if card.status == ApprovalStatus.Pending {
            let ok_act = ui.was_clicked(eid_ok) || (!was_editing && key_activate_on(ui, eid_ok));
            if ok_act {
                card.approve(rm);
                handled_key = true;
            }
        }

        // 6. Focus-scoped card-level keyboard shortcuts (`Return` / `⌘↵` approve, `Escape` deny).
        if card.status == ApprovalStatus.Pending && !card.editing && !handled_key && is_card_focused(ui, base) {
            let ret_down, ret_mod = scan_keydown(ui, "Return");
            let esc_down, _ = scan_keydown(ui, "Escape");
            if ret_down && (ret_mod || ui.focused_eid == base) {
                card.approve(rm);
            } else if esc_down {
                card.deny(ApprovalDenyReason.User, rm);
            }
        }
    } else {
        // Resolved state: Undo / Reset button click or focused activation.
        let reset_act = ui.was_clicked(eid_reset) || key_activate_on(ui, eid_reset);
        if reset_act {
            card.reset();
        }
    }
}

// --- Vector & Tactile Control Sub-Components (1:1 with approval_card.rs L153-401) ---

struct CountdownRing {
    remaining_ratio: f32 = 1.0,
    side: f32 = 13.5,
    stroke: f32 = 1.75,
    fg: kgpui::Hsla = kgpui::Hsla { .. },
    track: kgpui::Hsla = kgpui::Hsla { .. },
}

fn render_countdown_ring(ui: kui_ui::Ui&, ring: CountdownRing) -> kui_ui::El {
    let ratio = kui_ui::clamp01(ring.remaining_ratio);
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = ring.side * 0.5;
    let cy = ring.side * 0.5;
    let rad = max(1.0, (ring.side - ring.stroke) * 0.5);
    pb.add_circle(cx, cy, rad, 48);
    pb.stroke_into(dl, ring.stroke, ring.track, true);
    if ratio > 0.005 {
        pb.reset();
        let a0 = -(PI as f32) * 0.5;
        let arc_segs = max(3, ceil((48.0 * ratio) as f64) as i64);
        pb.add_arc(cx, cy, rad, a0, a0 + ratio * TAU, arc_segs);
        pb.stroke_into(dl, ring.stroke, ring.fg, true);
    }
    kui_ui::canvas_el(ui, ring.side, ring.side, dl.vertices)
}

struct ApcTactileBtn {
    eid: u64 = 0,
    aria: const u8[:] = "",
    height: f32 = 32.0,
    pad_l: f32 = 11.0,
    pad_r: f32 = 11.0,
    radius: f32 = 9.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    rest_fg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_fg: kgpui::Hsla = kgpui::Hsla { .. },
    border: kgpui::Hsla = kgpui::Hsla { .. },
    elevated: bool = false,
    flex_fill: bool = false,
    gap: f32 = 6.0,
    font_size: f32 = 12.5,
}

fn render_tactile_btn(
    ui: kui_ui::Ui&,
    cfg: ApcTactileBtn,
    inner: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El, kgpui::Hsla {
    let hov = kui::pro_snappy(ui, kui_ui::eid_child(cfg.eid, "apc-hov"), ui.is_hovered(cfg.eid));
    let down = kui::pro_snappy(ui, kui_ui::eid_child(cfg.eid, "apc-prs"), ui.control_pressed(cfg.eid));

    let face_bg = kui::pro_mix_color(cfg.rest_bg, cfg.hover_bg, hov);
    let fg = kui::pro_mix_color(cfg.rest_fg, cfg.hover_fg, hov);

    let b = ui.bounds_of(cfg.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 72.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { cfg.height };
    let ix = clamp(bw * 0.022 * down, 0.0, 2.0);
    let iy = clamp(bh * 0.042 * down, 0.0, 1.4);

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
        .text_color(fg)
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
                .gap(cfg.gap)
                .child(inner),
        );

    if cfg.flex_fill {
        btn = btn.flex_1();
    } else {
        btn = btn.flex_none();
    }
    return btn, fg;
}

// --- Loop-Bearing Extracted Builders (libtcc -O2 safe dynamic slices) ---

fn join_recipient_names(recipients: const RecipientEntry[:], limit: i64) -> u8[..256] {
    var out: u8[..256] = [];
    let count = min(recipients.len, limit);
    var idx: i64 = 0;
    while idx < count {
        if idx > 0 {
            if out.len + 2 <= 256 { out.append(", "); }
        }
        let nm = recipients[idx].name;
        let rem = 256 - out.len;
        if rem > 0 {
            let take = utf8_clip(nm, rem);
            if take > 0 { out.append(nm[0..take]); }
        }
        idx += 1;
    }
    out
}

fn build_recipients_row(
    ui: kui_ui::Ui&,
    recipients: const RecipientEntry[:],
    extra_recipients: i64,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var avatars = kui_ui::div(ui).flex_row().items_center().flex_none();
    let vis_count = min(recipients.len, 4);
    var idx: i64 = 0;
    while idx < vis_count {
        var wrap = kui_ui::div(ui)
            .rounded_full()
            .p(1.5)
            .bg(card_bg)
            .child(kui::pro_person_avatar(ui, recipients[idx].name, 22.0));
        if idx > 0 {
            wrap = wrap.ml(-6.0);
        }
        avatars = avatars.child(wrap);
        idx += 1;
    }

    let names_joined = join_recipient_names(recipients, 4);
    var names_row = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(6.0)
        .overflow_hidden()
        .child(
            kui_ui::text_el(ui, names_joined)
                .flex_shrink(1.0)
                .min_w_0()
                .text_size(13.0)
                .text_color(p.ink)
                .truncate(),
        );

    if extra_recipients > 0 {
        let more_txt = if is_zh(ui) {
            str("+", extra_recipients, " 人")
        } else {
            str("+", extra_recipients, " more")
        };
        names_row = names_row.child(
            kui_ui::text_el(ui, more_txt)
                .flex_none()
                .text_size(12.5)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(avatars)
        .child(names_row)
}

fn localize_detail_label(ui: const kui_ui::Ui&, raw: const u8[:]) -> const u8[:] {
    if raw == "Subject" { return kui::tr(ui, "Subject", "主题"); }
    if raw == "Send" { return kui::tr(ui, "Send", "发送时间"); }
    if raw == "To" { return kui::tr(ui, "To", "收件人"); }
    raw
}

fn localize_detail_value(ui: const kui_ui::Ui&, raw: const u8[:]) -> const u8[:] {
    if raw == "What's new in October" {
        return kui::tr(ui, "What's new in October", "十月功能更新速览");
    }
    if raw == "Today, 9:00 AM" {
        return kui::tr(ui, "Today, 9:00 AM", "今天 09:00");
    }
    raw
}

fn build_details_col(
    ui: kui_ui::Ui&,
    details: const ApprovalDetail[:],
    editing: bool,
    editor: const kui::Editor&,
    ultra_narrow: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui).w_full().min_w_0().flex_col().gap(5.0);
    let row_gap: f32 = if ultra_narrow { 12.0 } else { 16.0 };
    let lbl_w: f32 = if ultra_narrow { 52.0 } else { 60.0 };
    var idx: i64 = 0;
    while idx < details.len {
        let lbl_txt = localize_detail_label(ui, details[idx].label);
        let val_txt = localize_detail_value(ui, details[idx].value);

        let value_cell = if idx == 0 && editing {
            let ph = kui::tr(ui, "Edit subject line…", "编辑邮件主题…");
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .h(26.0)
                .px_pad(8.0)
                .py_pad(3.0)
                .rounded(6.0)
                .bg(p.subtle)
                .border_1()
                .border_color(p.focus)
                .flex_row()
                .items_center()
                .child(kui::input_line(
                    ui,
                    editor,
                    ph,
                    12.5,
                    20.0,
                    p.ink,
                    p.muted,
                    p.blue.opacity(0.22),
                ))
        } else {
            kui_ui::text_el(ui, val_txt)
                .flex_1()
                .min_w_0()
                .text_size(13.0)
                .line_height(18.5)
                .text_color(p.ink)
                .truncate()
        };

        col = col.child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(row_gap)
                .child(
                    kui_ui::div(ui)
                        .w(lbl_w)
                        .flex_none()
                        .child(
                            kui_ui::text_el(ui, lbl_txt)
                                .text_size(12.5)
                                .line_height(18.5)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                )
                .child(value_cell),
        );
        idx += 1;
    }
    col
}

// --- Loading & Empty States (1:1 with approval_card.rs L803-847) ---

fn render_loading_state(card: ApprovalCard&, ui: kui_ui::Ui&, base: u64, rm: bool, p: kui::ProPalette) -> kui_ui::El {
    let now = kui_ui::now_secs();
    if card.loading_started_secs < 0.0 || now < card.loading_started_secs {
        card.loading_started_secs = now;
    }
    let phase: f32 = if rm {
        0.5
    } else {
        ui.request_animation_frame();
        frac_f32(((now - card.loading_started_secs) as f32) * 0.5)
    };
    let est_w = min(420.0, max(160.0, ui.viewport_w - 32.0));
    let bar_max = max(80.0, est_w - 34.0);
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .py_pad(28.0)
        .px_pad(16.0)
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .max_w(420.0)
                .min_w_0()
                .p(16.0)
                .rounded(16.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .flex_col()
                .gap(12.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(200.0, bar_max), 16.0, 5.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(280.0, bar_max), 13.0, 5.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(340.0, bar_max), 48.0, 8.0, phase)),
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
                    kui::ProIcon.Shield,
                    kui::tr(ui, "No pending approvals", "暂无待审批动作"),
                    kui::tr(
                        ui,
                        "Tool calls requiring confirmation will appear here before execution.",
                        "需要人工确认的工具调用将在执行前显示于此。",
                    ),
                )),
        )
}

// --- Footer & Resolved Row Builders ---

fn build_footer_left(
    card: const ApprovalCard&,
    ui: kui_ui::Ui&,
    base: u64,
    has_countdown: bool,
    rem_secs: i64,
    paused: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var left = kui_ui::div(ui).flex_row().items_center().gap(8.0);
    if card.allow_always {
        let eid_chk = always_chk_eid(base);
        let always_hov = kui::pro_snappy(ui, always_hov_eid(base), ui.is_hovered(eid_chk));
        let always_lbl = kui::tr(ui, "Always allow this action", "始终允许执行此操作");
        let label_ink = kui::pro_mix_color(p.muted, p.ink, always_hov);
        let chk_el = kui_ui::div(ui)
            .id_u64(eid_chk)
            .role(kgpui::Role.CheckBox)
            .aria_label(always_lbl)
            .checked(card.always_checked)
            .tab_index(0)
            .rounded(5.0)
            .flex_row()
            .items_center()
            .gap(7.0)
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui::pro_check_draw(
                ui,
                always_chk_draw_eid(base),
                card.always_checked,
                15.0,
                true,
                p.primary,
            ))
            .child(
                kui_ui::text_el(ui, always_lbl)
                    .text_size(12.5)
                    .line_height(17.5)
                    .text_color(label_ink)
                    .whitespace_nowrap(),
            );
        left = left.child(chk_el);
    } else if has_countdown {
        let is_low = rem_secs <= 10;
        let timer_fg = if is_low { p.amber_ink } else { p.muted };
        let mm_ss = format_mm_ss(rem_secs);
        let text_str = if paused {
            if is_zh(ui) {
                str("已暂停 · ", mm_ss)
            } else {
                str("Paused · ", mm_ss)
            }
        } else if is_zh(ui) {
            str(mm_ss, " 后过期")
        } else {
            str("Expires in ", mm_ss)
        };
        let timer_icon = if paused { kui::ProIcon.Pause } else { kui::ProIcon.Clock };
        left = left.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(4.5)
                .child(kui::pro_icon(ui, timer_icon, 12.5, timer_fg))
                .child(
                    kui_ui::text_el(ui, text_str)
                        .text_size(12.0)
                        .text_color(timer_fg)
                        .whitespace_nowrap(),
                ),
        );
    }
    left
}

fn build_actions_row(
    card: const ApprovalCard&,
    ui: kui_ui::Ui&,
    base: u64,
    compact_buttons: bool,
    show_kbd: bool,
    has_countdown: bool,
    rem_secs: i64,
    rem_ratio: f32,
    quiet_hover: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let kbd_quiet_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.08)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.055)
    };
    let kbd_primary_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 0.0, 0.12)
    } else {
        kgpui::hsla(0.0, 0.0, 1.0, 0.16)
    };
    let kbd_primary_fg = p.on_primary.opacity(0.76);

    var actions_row = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .justify_end()
        .gap(4.0);
    if compact_buttons {
        actions_row = actions_row.w_full();
    }

    if card.editable {
        let edit_lbl = if card.editing {
            kui::tr(ui, "Done", "完成")
        } else {
            kui::tr(ui, "Edit", "编辑")
        };
        let edit_content = kui::pro_swap_label(
            ui,
            edit_swap_lbl_eid(base),
            edit_lbl,
            12.5,
            p.ink,
            true,
        );
        let edit_btn, _ = render_tactile_btn(
            ui,
            ApcTactileBtn {
                eid: edit_btn_eid(base),
                aria: edit_lbl,
                height: 32.0,
                pad_l: 10.0,
                pad_r: 10.0,
                radius: 9.0,
                rest_bg: kgpui::transparent_black(),
                hover_bg: quiet_hover,
                rest_fg: p.text,
                hover_fg: p.ink,
                border: kgpui::transparent_black(),
                elevated: false,
                flex_fill: false,
                gap: 5.0,
                font_size: 12.5,
            },
            edit_content,
            p,
        );
        actions_row = actions_row.child(edit_btn);
    }

    // Deny button
    let deny_lbl = kui::tr(ui, "Deny", "拒绝");
    let deny_eid = deny_btn_eid(base);
    let deny_hov = kui::pro_snappy(ui, kui_ui::eid_child(deny_eid, "apc-hov-lbl"), ui.is_hovered(deny_eid));
    let deny_fg = kui::pro_mix_color(p.text, p.strong, deny_hov);
    var deny_inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(6.5)
        .child(
            kui_ui::text_el(ui, deny_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(deny_fg)
                .whitespace_nowrap(),
        );
    if show_kbd {
        deny_inner = deny_inner.child(
            kui_ui::div(ui)
                .h(19.0)
                .px_pad(5.0)
                .rounded(5.0)
                .bg(kbd_quiet_bg)
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, "Esc")
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }
    let deny_btn, _ = render_tactile_btn(
        ui,
        ApcTactileBtn {
            eid: deny_eid,
            aria: deny_lbl,
            height: 32.0,
            pad_l: 11.0,
            pad_r: if show_kbd { 7.5 } else { 11.0 },
            radius: 9.0,
            rest_bg: kgpui::transparent_black(),
            hover_bg: quiet_hover,
            rest_fg: p.text,
            hover_fg: p.strong,
            border: kgpui::transparent_black(),
            elevated: false,
            flex_fill: compact_buttons,
            gap: 6.5,
            font_size: 12.5,
        },
        deny_inner,
        p,
    );
    actions_row = actions_row.child(deny_btn);

    // Approve button
    let approve_lbl = kui::tr(ui, "Approve", "批准");
    var approve_inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::text_el(ui, approve_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(p.on_primary)
                .whitespace_nowrap(),
        );
    if has_countdown {
        let ring_fg = if rem_secs <= 10 {
            p.amber
        } else {
            p.on_primary.opacity(0.90)
        };
        approve_inner = approve_inner.child(render_countdown_ring(
            ui,
            CountdownRing {
                remaining_ratio: rem_ratio,
                side: 13.5,
                stroke: 1.75,
                fg: ring_fg,
                track: p.on_primary.opacity(0.22),
            },
        ));
    } else if show_kbd {
        approve_inner = approve_inner.child(
            kui_ui::div(ui)
                .h(19.0)
                .px_pad(5.0)
                .rounded(5.0)
                .bg(kbd_primary_bg)
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, "⌘↵")
                        .text_size(10.5)
                        .font_medium()
                        .text_color(kbd_primary_fg)
                        .whitespace_nowrap(),
                ),
        );
    }
    let approve_btn, _ = render_tactile_btn(
        ui,
        ApcTactileBtn {
            eid: approve_btn_eid(base),
            aria: approve_lbl,
            height: 32.0,
            pad_l: 13.0,
            pad_r: if has_countdown || show_kbd { 10.5 } else { 13.0 },
            radius: 9.0,
            rest_bg: p.primary,
            hover_bg: kui::pro_mix_color(p.primary, p.on_primary, 0.12),
            rest_fg: p.on_primary,
            hover_fg: p.on_primary,
            border: kgpui::transparent_black(),
            elevated: true,
            flex_fill: compact_buttons,
            gap: 7.0,
            font_size: 12.5,
        },
        approve_inner,
        p,
    );
    actions_row.child(approve_btn)
}

fn build_resolved_row(
    card: ApprovalCard&,
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    quiet_hover: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let pop_age, pop_moving = card.resolved_clock.time(0.32, rm);
    if pop_moving {
        ui.request_animation_frame();
    }
    let pop_t: f32 = if rm {
        1.0
    } else {
        kui::pro_ease(kui_ui::clamp01(pop_age / 0.32))
    };
    let is_approved = card.status == ApprovalStatus.Approved;
    let is_timeout = card.has_deny_reason && card.deny_reason == ApprovalDenyReason.Timeout;
    let resolved_chk_on = is_approved && (rm || card.resolved_clock.age(rm) > 0.012);

    let mark_bg = if is_approved {
        p.green_soft
    } else if is_timeout {
        p.amber_soft
    } else {
        p.chip
    };
    let mark_fg = if is_approved {
        p.green_ink
    } else if is_timeout {
        p.amber_ink
    } else {
        p.muted
    };

    let status_word = if is_approved {
        if card.always_checked {
            kui::tr(ui, "Approved · Always", "已批准 · 始终允许")
        } else {
            kui::tr(ui, "Approved", "已批准")
        }
    } else if is_timeout {
        kui::tr(ui, "Expired", "已超时")
    } else {
        kui::tr(ui, "Denied", "已拒绝")
    };

    let mark_el = if is_approved {
        kui::pro_check_draw(ui, resolved_chk_eid(base), resolved_chk_on, 22.0, false, p.green)
    } else {
        kui_ui::div(ui)
            .size(22.0)
            .flex_none()
            .rounded_full()
            .bg(mark_bg)
            .opacity(0.35 + 0.65 * pop_t)
            .flex_row()
            .items_center()
            .justify_center()
            .child(if is_timeout {
                kui::pro_icon(ui, kui::ProIcon.Clock, 13.0, mark_fg)
            } else {
                kui_ui::svg_el(ui, RESOLVED_CROSS_SVG, 12.0, 16.0, mark_fg)
            })
    };

    let undo_lbl = kui::tr(ui, "Undo", "撤销");
    let reset_eid = reset_btn_eid(base);
    let undo_hov = kui::pro_snappy(ui, kui_ui::eid_child(reset_eid, "apc-hov-lbl"), ui.is_hovered(reset_eid));
    let undo_fg = kui::pro_mix_color(p.text, p.ink, undo_hov);
    let undo_inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(kui::pro_icon(ui, kui::ProIcon.Undo, 12.0, p.muted))
        .child(
            kui_ui::text_el(ui, undo_lbl)
                .text_size(12.0)
                .font_medium()
                .text_color(undo_fg)
                .whitespace_nowrap(),
        );
    let undo_btn, _ = render_tactile_btn(
        ui,
        ApcTactileBtn {
            eid: reset_eid,
            aria: undo_lbl,
            height: 26.0,
            pad_l: 8.0,
            pad_r: 8.0,
            radius: 6.0,
            rest_bg: kgpui::transparent_black(),
            hover_bg: quiet_hover,
            rest_fg: p.text,
            hover_fg: p.ink,
            border: kgpui::transparent_black(),
            elevated: false,
            flex_fill: false,
            gap: 4.0,
            font_size: 12.0,
        },
        undo_inner,
        p,
    );

    kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .min_h(48.0)
        .px_pad(14.0)
        .py_pad(10.0)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(mark_el)
        .child(
            kui_ui::text_el(ui, title_str)
                .flex_1()
                .min_w_0()
                .text_size(13.5)
                .font_medium()
                .text_color(p.ink)
                .truncate(),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .child(kui::pro_swap_label(
                    ui,
                    res_status_lbl_eid(base),
                    status_word,
                    12.5,
                    p.muted,
                    false,
                )),
        )
        .child(undo_btn)
}

// --- Main Render Entry Points ---

fn render(card: ApprovalCard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let base = card_base_eid(card.id_buf);

    if card.loading {
        return render_loading_state(card, ui, base, rm, p);
    }

    if card.empty {
        return render_empty_state(ui, base);
    }

    // 1. Interactions (editor input, checkbox, edit toggle, deny, approve, reset, focus-scoped keys)
    update_interactions(card, ui, base, rm);

    if card.editing {
        ensure_subject_editor(card, base);
    }

    // 2. Hover / focus pause detection & real accumulating countdown tick
    card.card_hovered = is_card_hovered(ui, base);
    let card_focused = is_card_focused(ui, base);
    let paused = card.card_hovered || card_focused;
    let has_countdown, rem_secs, rem_ratio = tick_countdown(card, paused, ui, rm);

    // 3. Responsive container width measurement (never forces overflow on narrow viewports)
    let measured = ui.bounds_of(shell_measure_eid(base)).size.width;
    let est_w = min(420.0, max(160.0, ui.viewport_w - 32.0));
    let cw = if measured > 20.0 { measured } else { est_w };
    card.measured_width = cw;
    let compact_buttons = cw < 400.0;
    let ultra_narrow = cw < 340.0;
    let show_kbd = card.shortcuts && !compact_buttons;

    // 4. Tray & surface tokens (1:1 with approval_card.rs L858-878)
    let tray_bg = if p.dark { kui_ui::rgb(0x121215) } else { kui_ui::rgb(0xf0f0f2) };
    let card_bg = if p.dark { kui_ui::rgb(0x19191c) } else { kui_ui::rgb(0xffffff) };
    let card_border = p.line;
    let icon_tile_bg = if p.dark { kui_ui::rgb(0x202024) } else { kui_ui::rgb(0xfafafa) };
    let quiet_hover = if p.dark { kui_ui::rgb(0x232327) } else { kui_ui::rgb(0xe4e4e7) };

    let is_pending = card.status == ApprovalStatus.Pending;

    // 5. Localized title / description (preserves custom caller text verbatim)
    let title_str = if card.title == "Send campaign email" {
        kui::tr(ui, "Send campaign email", "发送营销活动邮件")
    } else {
        card.title
    };
    let desc_str = if card.description == "October product update · Newsletter" {
        kui::tr(ui, "October product update · Newsletter", "十月产品更新 · 订阅通讯")
    } else {
        card.description
    };

    // 6. Pending inner card & footer (built when pending or still folding out)
    let pending_amt = kui::pro_phase(ui, pending_fold_phase_eid(base), is_pending, 0.24, 0.24);
    let resolved_amt = kui::pro_phase(ui, resolved_fold_phase_eid(base), !is_pending, 0.24, 0.24);

    var outer_shell = if card.placement == ApprovalActionsPlacement.Tray {
        kui_ui::div(ui)
            .id_u64(outer_shell_eid(base))
            .w_full()
            .min_w_0()
            .p(4.0)
            .rounded(18.0)
            .bg(tray_bg)
            .border_1()
            .border_color(p.line_soft)
            .flex_col()
    } else {
        kui_ui::div(ui)
            .id_u64(outer_shell_eid(base))
            .w_full()
            .min_w_0()
            .rounded(14.0)
            .flex_col()
    };

    if is_pending || pending_amt > 0.002 {
        let header_icon = if card.has_icon {
            kui::pro_icon(ui, card.icon, 15.5, p.ink)
        } else {
            kui_ui::svg_el(ui, MAIL_STROKE_SVG, 15.5, 24.0, p.ink)
        };

        var title_col = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .gap(1.0)
            .child(
                kui_ui::text_el(ui, title_str)
                    .text_size(13.5)
                    .font_semibold()
                    .line_height(19.0)
                    .text_color(p.strong)
                    .truncate(),
            );
        if card.has_description && card.description.len > 0 {
            title_col = title_col.child(
                kui_ui::text_el(ui, desc_str)
                    .text_size(12.5)
                    .line_height(17.5)
                    .text_color(p.muted)
                    .truncate(),
            );
        }

        var header_row = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_row()
            .items_start()
            .gap(if ultra_narrow { 10.0 } else { 11.0 })
            .child(
                kui_ui::div(ui)
                    .size(32.0)
                    .flex_none()
                    .rounded(8.0)
                    .bg(icon_tile_bg)
                    .border_1()
                    .border_color(card_border)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(header_icon),
            )
            .child(title_col);

        if card.has_risk {
            let r_bg = match card.risk {
                Low => if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kui_ui::rgb(0xf2f2f3) },
                Medium => if p.dark { kgpui::hsla(46.0 / 360.0, 0.75, 0.60, 0.14) } else { kui_ui::rgb(0xfbf5e2) },
                High => if p.dark { kgpui::hsla(4.0 / 360.0, 1.0, 0.69, 0.14) } else { kui_ui::rgb(0xfdedeb) },
            };
            let r_fg = match card.risk {
                Low => if p.dark { kui_ui::rgb(0xa1a1a6) } else { kui_ui::rgb(0x6b6b70) },
                Medium => if p.dark { kui_ui::rgb(0xe6c24d) } else { kui_ui::rgb(0x8f6c00) },
                High => if p.dark { kui_ui::rgb(0xff8a7a) } else { kui_ui::rgb(0xc4320a) },
            };
            let r_lbl = if ultra_narrow {
                risk_short_label(ui, card.risk)
            } else {
                risk_full_label(ui, card.risk)
            };
            header_row = header_row.child(
                kui_ui::div(ui)
                    .h(22.0)
                    .px_pad(7.5)
                    .mt(1.0)
                    .flex_none()
                    .rounded(6.0)
                    .bg(r_bg)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, r_lbl)
                            .text_size(11.5)
                            .font_medium()
                            .text_color(r_fg)
                            .whitespace_nowrap(),
                    ),
            );
        }

        var inner_card = kui_ui::div(ui)
            .id_u64(inner_card_eid(base))
            .w_full()
            .min_w_0()
            .p(if ultra_narrow { 14.0 } else { 15.0 })
            .rounded(14.0)
            .bg(card_bg)
            .border_1()
            .border_color(card_border)
            .shadow(approval_card_shadow(p.dark))
            .flex_col()
            .child(header_row);

        let has_preview = card.recipients.len > 0 || card.details.len > 0;
        if has_preview {
            var preview_box = kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .mt(13.0)
                .pt(13.0)
                .border_t_1()
                .border_color(card_border)
                .flex_col()
                .gap(10.0);
            if card.recipients.len > 0 {
                preview_box = preview_box.child(build_recipients_row(
                    ui,
                    card.recipients,
                    card.extra_recipients,
                    card_bg,
                    p,
                ));
            }
            if card.details.len > 0 {
                preview_box = preview_box.child(build_details_col(
                    ui,
                    card.details,
                    card.editing,
                    card.subject_editor,
                    ultra_narrow,
                    p,
                ));
            }
            inner_card = inner_card.child(preview_box);
        }

        let footer_left = build_footer_left(card, ui, base, has_countdown, rem_secs, paused, p);
        let actions_row = build_actions_row(
            card,
            ui,
            base,
            compact_buttons,
            show_kbd,
            has_countdown,
            rem_secs,
            rem_ratio,
            quiet_hover,
            p,
        );

        if card.placement == ApprovalActionsPlacement.Card {
            inner_card = inner_card.child(
                kui_ui::div(ui)
                    .w_full()
                    .min_w_0()
                    .mt(14.0)
                    .pt(12.0)
                    .border_t_1()
                    .border_color(card_border)
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .justify_between()
                    .gap(8.0)
                    .child(footer_left)
                    .child(actions_row),
            );
        }

        var pending_tree = kui_ui::div(ui).w_full().min_w_0().flex_col();
        if card.has_tray_label && card.tray_label.len > 0 {
            pending_tree = pending_tree.child(
                kui_ui::div(ui)
                    .w_full()
                    .min_w_0()
                    .px_pad(8.0)
                    .pt(5.0)
                    .pb(4.0)
                    .child(
                        kui_ui::text_el(ui, card.tray_label)
                            .text_size(12.0)
                            .text_color(p.muted)
                            .truncate(),
                    ),
            );
        }
        pending_tree = pending_tree.child(inner_card);

        if card.placement == ApprovalActionsPlacement.Tray {
            let tray_footer = kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .min_h(42.0)
                .pl(if compact_buttons { 6.0 } else { 10.0 })
                .pr(2.0)
                .pt(6.0)
                .pb(2.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(footer_left)
                .child(actions_row);
            pending_tree = pending_tree.child(tray_footer);
        }

        outer_shell = outer_shell.child(kui::pro_fold(
            ui,
            pending_fold_eid(base),
            pending_amt,
            228.0,
            pending_tree,
        ));
    }

    // 7. Resolved compact row morph (built when resolved or still folding out)
    if !is_pending || resolved_amt > 0.002 {
        let resolved_row = build_resolved_row(card, ui, base, title_str, quiet_hover, rm, p);
        let resolved_content = if card.placement == ApprovalActionsPlacement.Card {
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .rounded(14.0)
                .bg(card_bg)
                .border_1()
                .border_color(card_border)
                .shadow(approval_card_shadow(p.dark))
                .child(resolved_row)
        } else {
            resolved_row
        };
        outer_shell = outer_shell.child(kui::pro_fold(
            ui,
            resolved_fold_eid(base),
            resolved_amt,
            48.0,
            resolved_content,
        ));
    }

    // 8. Column holding optional leading chat prompt bubble + outer shell (`max_w 420`)
    var col = kui_ui::div(ui)
        .id_u64(shell_measure_eid(base))
        .w_full()
        .max_w(420.0)
        .min_w_0()
        .flex_col()
        .gap(11.0);

    if card.has_prompt && card.prompt.len > 0 {
        let prompt_localized = if card.prompt == "I drafted the October newsletter. Ready to send?" {
            kui::tr(
                ui,
                "I drafted the October newsletter. Ready to send?",
                "我已经起草好十月产品通讯，现在可以发送吗？",
            )
        } else {
            card.prompt
        };
        let bot_bg = if p.dark { kui_ui::rgb(0xededef) } else { kui_ui::rgb(0x171717) };
        let bot_fg = if p.dark { kui_ui::rgb(0x18181b) } else { kui_ui::rgb(0xffffff) };
        let bubble_bg = if p.dark { kui_ui::rgb(0x232327) } else { kui_ui::rgb(0xf1f1f3) };
        let prompt_el = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_row()
            .items_center()
            .gap(9.0)
            .child(
                kui_ui::div(ui)
                    .size(24.0)
                    .flex_none()
                    .rounded_full()
                    .bg(bot_bg)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui_ui::svg_el(ui, SPARK_BOT_SVG, 12.0, 24.0, bot_fg)),
            )
            .child(
                kui_ui::div(ui)
                    .flex_shrink(1.0)
                    .min_w_0()
                    .px_pad(13.0)
                    .py_pad(6.5)
                    .rounded(16.0)
                    .bg(bubble_bg)
                    .border_1()
                    .border_color(p.line_soft)
                    .child(
                        kui_ui::text_el(ui, prompt_localized)
                            .text_size(13.0)
                            .line_height(18.5)
                            .text_color(p.ink),
                    ),
            );
        col = col.child(prompt_el);
    }

    col = col.child(outer_shell);

    // 9. Root group wrapper (no forced bg(p.page) or h_full(); matching approval_card.rs L1722-1776)
    var root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .tab_index(0)
        .relative()
        .w_full()
        .min_w_0()
        .py_pad(24.0)
        .px_pad(16.0)
        .rounded(16.0)
        .flex_col()
        .items_center()
        .justify_center()
        .border_1()
        .border_color(kgpui::transparent_black())
        .focus_ring(p.focus)
        .child(col);

    if card.toast_kind != 0 {
        let t_msg = if card.toast_kind == 2 {
            kui::tr(ui, "Approved & always allowed", "已批准并设为始终允许")
        } else {
            kui::tr(ui, "Approved campaign email", "已批准发送邮件")
        };
        root_el = root_el.child(kui::pro_timed_toast(ui, toast_eid(base), card.toast_timer, t_msg));
    }

    root_el
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, card: ApprovalCard&) -> kui_ui::El {
    render(card, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ApprovalCard[16] = [ApprovalCard {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("approval-card"); }
    buf48(str("approval-card-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let card .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        card = new(sid);
    }
    card.render(ui)
}
