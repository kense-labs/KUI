// SocialProofToast — Pausable, hover/focus-expandable notification stack with 4th overflow slot,
// pinned & inline layouts, remaining-interval timer preservation, and Escape focus management.
// Source-to-source pure-K port of KUI `registry/src/components/social_proof_toast.rs` & `extra_story/social_proof_toast.rs`.

namespace kui_social_proof_toast;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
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

let CARD_H: f32 = 64.0;
let PEEK: f32 = 10.0;
let GAP_Y: f32 = 8.0;
let LEAVE_SECS: f32 = 0.16;

enum SocialProofVerification {
    None,
    Verified,
    Label,
}

enum SocialProofPosition {
    Inline,
    BottomLeft,
    BottomRight,
    TopLeft,
    TopRight,
}

struct SocialProofEvent {
    id: u8[..24] = [],
    name_en: u8[..32] = [],
    name_zh: u8[..32] = [],
    action_en: u8[..64] = [],
    action_zh: u8[..64] = [],
    meta_en: u8[..48] = [],
    meta_zh: u8[..48] = [],
    time_text_en: u8[..24] = [],
    time_text_zh: u8[..24] = [],
    minutes_ago: i64 = 2,
    verified: SocialProofVerification = SocialProofVerification.None,
    verify_label_en: u8[..24] = [],
    verify_label_zh: u8[..24] = [],
    has_accent: bool = false,
    accent_a: u32 = 0,
    accent_b: u32 = 0,
}

struct ToastSlot {
    serial: u64 = 0,
    event_idx: i64 = 0,
    depth: kui_ui::Slide = kui_ui::Slide {},
    travel: kui_ui::Slide = kui_ui::Slide {},
    reveal: kui_ui::Slide = kui_ui::Slide {},
}

struct LeavingToast {
    serial: u64 = 0,
    event_idx: i64 = 0,
    top_y: f32 = 0.0,
    scale: f32 = 1.0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

struct SocialProofOptions {
    id: u8[..48] = [],
    max_visible: i64 = 3,
    prefill: i64 = 0,
    position: SocialProofPosition = SocialProofPosition.Inline,
    expand_on_hover: bool = true,
    looping: bool = true,
    limit: i64 = 0, // 0 = unlimited
    interval: f64 = 4.0,
    initial_delay: f64 = 0.8,
    paused: bool = false,
    touch_input: bool = false,
}

struct SocialProofToast {
    initialized: bool = false,
    options: SocialProofOptions = SocialProofOptions {},
    events: SocialProofEvent[..32] = [],
    slots: ToastSlot[..8] = [],
    leaving: LeavingToast[..8] = [],
    cursor: i64 = 0,
    serial: u64 = 0,
    shown: i64 = 0,
    visible: bool = true,
    timer_active: bool = false,
    next_due_at: f64 = 0.0,
    remaining_secs: f64 = 0.8,
    hovered: bool = false,
    focused_inside: bool = false,
    hovered_slot: u64 = 0,
    expanded: kui_ui::Slide = kui_ui::Slide {},
    expanded_pinned: bool = false,
    shown_events: i64 = 0,
    dismissed_count: i64 = 0,
    last_dismissed_id: u8[..24] = [],
    selected_count: i64 = 0,
    last_selected_id: u8[..24] = [],
    status_text: u8[..128] = [],
}

fn set_u8_24(dst: u8[..24]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 24); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 48); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 64); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_128(dst: u8[..128]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 128); while i < n { dst.push(s[i]); i += 1; } }

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    if name.len == 0 { out.push('N'); return out; }
    var i: i64 = 0;
    var count: i64 = 0;
    var take_next = true;
    while i < name.len && count < 2 {
        let cp, nxt = kui_ui::utf8_next(name, i);
        let is_sep = cp == 32 || cp == 45 || cp == 46 || cp == 95 || cp == 0x00B7;
        if is_sep {
            take_next = true;
        } else if take_next {
            let chunk_len = nxt - i;
            if out.len + chunk_len <= 16 {
                if chunk_len == 1 && name[i] >= 'a' && name[i] <= 'z' {
                    out.push(name[i] - 32);
                } else {
                    var k = i;
                    while k < nxt { out.push(name[k]); k += 1; }
                }
                count += 1;
                take_next = false;
                if cp >= 0x4E00 && cp <= 0x9FFF { break; }
            }
        }
        i = nxt;
    }
    if out.len == 0 { out.push('N'); }
    out
}

fn make_ev(
    id: const u8[:], n_en: const u8[:], n_zh: const u8[:],
    a_en: const u8[:], a_zh: const u8[:],
    m_en: const u8[:], m_zh: const u8[:],
    mins: i64, ver: bool, has_acc: bool, ca: u32, cb: u32,
) -> SocialProofEvent {
    var ev = SocialProofEvent {
        minutes_ago: mins,
        verified: if ver { SocialProofVerification.Verified } else { SocialProofVerification.None },
        has_accent: has_acc,
        accent_a: ca,
        accent_b: cb,
    };
    set_u8_24(ev.id, id);
    set_u8_32(ev.name_en, n_en); set_u8_32(ev.name_zh, n_zh);
    set_u8_64(ev.action_en, a_en); set_u8_64(ev.action_zh, a_zh);
    set_u8_48(ev.meta_en, m_en); set_u8_48(ev.meta_zh, m_zh);
    ev
}

fn can_advance_more(st: const SocialProofToast&) -> bool {
    if st.events.len == 0 { return false; }
    if st.options.limit > 0 && st.shown >= st.options.limit { return false; }
    if !st.options.looping && st.cursor >= st.events.len { return false; }
    true
}

fn timer_running(st: const SocialProofToast&) -> bool {
    st.timer_active && !st.options.paused && st.visible && !st.hovered && !st.focused_inside && can_advance_more(st)
}

fn sync_timer_state(st: SocialProofToast&, should_run: bool, now: f64) {
    if !can_advance_more(st) {
        st.timer_active = false;
        st.remaining_secs = 0.0;
        return;
    }
    if should_run {
        if !st.timer_active {
            st.timer_active = true;
            st.next_due_at = now + max(0.0, st.remaining_secs);
        }
    } else {
        if st.timer_active {
            st.remaining_secs = max(0.0, st.next_due_at - now);
            st.timer_active = false;
        }
    }
}

fn retarget_slots(st: SocialProofToast&, reduced: bool) {
    var i: i64 = 0;
    while i < st.slots.len {
        st.slots[i].depth.duration(i, 0.24, reduced);
        let vis_content = i == 0 || st.hovered || st.expanded_pinned || st.focused_inside;
        st.slots[i].reveal.duration(if vis_content { 1.0 } else { 0.0 }, 0.16, reduced);
        i += 1;
    }
}

fn set_paused(st: SocialProofToast&, paused: bool, now: f64) {
    if st.options.paused == paused { return; }
    if paused {
        if st.timer_active {
            st.remaining_secs = max(0.0, st.next_due_at - now);
            st.timer_active = false;
        }
        st.options.paused = true;
    } else {
        st.options.paused = false;
        let run = !st.options.paused && st.visible && !st.hovered && !st.focused_inside;
        sync_timer_state(st, run, now);
    }
}

fn set_visible(st: SocialProofToast&, visible: bool, now: f64) {
    if st.visible == visible { return; }
    if !visible {
        if st.timer_active {
            st.remaining_secs = max(0.0, st.next_due_at - now);
            st.timer_active = false;
        }
        st.visible = false;
    } else {
        st.visible = true;
        let run = !st.options.paused && st.visible && !st.hovered && !st.focused_inside;
        sync_timer_state(st, run, now);
    }
}

fn push_slot_front(st: SocialProofToast&, ev_idx: i64, reduced: bool, animate_in: bool) {
    let cap = max(1, st.options.max_visible) + 1;
    let ev_id = st.events[ev_idx].id;

    // If duplicate event ID is already in slots, move existing slot to front
    var existing_idx: i64 = -1;
    var i: i64 = 0;
    while i < st.slots.len {
        if st.events[st.slots[i].event_idx].id == ev_id {
            existing_idx = i;
            break;
        }
        i += 1;
    }

    var next_slots: ToastSlot[>..] = [];
    if existing_idx >= 0 {
        let moved = st.slots[existing_idx];
        next_slots.resize(st.slots.len, ToastSlot {});
        next_slots[0] = moved;
        var dst: i64 = 1;
        var src: i64 = 0;
        while src < st.slots.len {
            if src != existing_idx {
                next_slots[dst] = st.slots[src];
                dst += 1;
            }
            src += 1;
        }
    } else {
        st.serial += 1;
        var fresh = ToastSlot { serial: st.serial, event_idx: ev_idx };
        fresh.depth.reset(0.0);
        fresh.reveal.reset(1.0);
        if animate_in && !reduced {
            fresh.travel.reset(16.0);
            fresh.travel.duration(0.0, 0.24, false);
        } else {
            fresh.travel.reset(0.0);
        }
        let keep = min(st.slots.len, cap - 1);
        next_slots.resize(keep + 1, ToastSlot {});
        next_slots[0] = fresh;
        var k: i64 = 0;
        while k < keep {
            next_slots[k + 1] = st.slots[k];
            k += 1;
        }
    }

    let ns_n = min(next_slots.len, 8);
    st.slots.resize(ns_n, ToastSlot {});
    var j: i64 = 0;
    while j < ns_n {
        st.slots[j] = next_slots[j];
        j += 1;
    }
    retarget_slots(st, reduced);
    set_u8_128(st.status_text, str(st.events[ev_idx].name_en, " ", st.events[ev_idx].action_en));
}

fn advance_next(st: SocialProofToast&, now: f64, reduced: bool) -> bool {
    if !can_advance_more(st) {
        st.timer_active = false;
        return false;
    }
    if st.cursor >= st.events.len {
        if !st.options.looping {
            st.timer_active = false;
            return false;
        }
        st.cursor = 0;
    }
    let idx = st.cursor;
    st.cursor += 1;
    st.shown += 1;
    st.shown_events += 1;
    push_slot_front(st, idx, reduced, true);

    if can_advance_more(st) {
        st.remaining_secs = max(0.05, st.options.interval);
        if !st.options.paused && st.visible && !st.hovered && !st.focused_inside {
            st.timer_active = true;
            st.next_due_at = now + st.remaining_secs;
        } else {
            st.timer_active = false;
        }
    } else {
        st.timer_active = false;
        st.remaining_secs = 0.0;
    }
    true
}

fn dismiss_slot(st: SocialProofToast&, serial: u64, reduced: bool, top_y: f32 = 0.0, sc: f32 = 1.0) -> bool {
    var found: i64 = -1;
    var i: i64 = 0;
    while i < st.slots.len {
        if st.slots[i].serial == serial { found = i; break; }
        i += 1;
    }
    if found < 0 { return false; }

    let rem_slot = st.slots[found];
    st.dismissed_count += 1;
    if rem_slot.event_idx >= 0 && rem_slot.event_idx < st.events.len {
        set_u8_24(st.last_dismissed_id, st.events[rem_slot.event_idx].id);
    }
    if !reduced {
        var lv = LeavingToast {
            serial: rem_slot.serial,
            event_idx: rem_slot.event_idx,
            top_y: top_y,
            scale: sc,
            clock: kui_ui::phase_clock_new(),
        };
        lv.clock.restart(false);
        let lidx = st.leaving.len;
        if lidx < 8 {
            st.leaving.resize(lidx + 1, LeavingToast {});
            st.leaving[lidx] = lv;
        }
    }

    var k = found;
    while k + 1 < st.slots.len {
        st.slots[k] = st.slots[k + 1];
        k += 1;
    }
    st.slots.resize(st.slots.len - 1);
    retarget_slots(st, reduced);
    true
}

fn new_toast(options: SocialProofOptions, events: const SocialProofEvent[:], now: f64) -> SocialProofToast {
    var st = SocialProofToast {
        initialized: true,
        options: options,
        visible: true,
        remaining_secs: options.initial_delay,
    };
    if st.options.id.len == 0 { set_u8_48(st.options.id, "proof-stack"); }
    if st.options.max_visible <= 0 { st.options.max_visible = 3; }
    if st.options.interval <= 0.0 { st.options.interval = 4.0; }

    let ev_n = min(events.len, 32);
    st.events.resize(ev_n, SocialProofEvent {});
    var i: i64 = 0;
    while i < ev_n {
        st.events[i] = events[i];
        i += 1;
    }

    let pre = min(st.options.prefill, st.events.len);
    var pi: i64 = 0;
    while pi < pre {
        st.cursor = pi + 1;
        st.shown += 1;
        st.shown_events += 1;
        push_slot_front(st, pi, true, false);
        pi += 1;
    }
    // Reset depths cleanly for prefilled stack
    var si: i64 = 0;
    while si < st.slots.len {
        st.slots[si].depth.reset(si);
        st.slots[si].travel.reset(0.0);
        st.slots[si].reveal.reset(if si == 0 { 1.0 } else { 0.0 });
        si += 1;
    }

    st.expanded.reset(0.0);
    if can_advance_more(st) && !st.options.paused && st.visible {
        st.timer_active = true;
        st.next_due_at = now + max(0.0, st.options.initial_delay);
    }
    st
}

fn visible_count(st: const SocialProofToast&) -> i64 {
    min(st.slots.len, max(1, st.options.max_visible))
}

fn reset_demo(st: SocialProofToast&, now: f64) {
    var opt = SocialProofOptions {
        max_visible: 3,
        prefill: 2,
        position: SocialProofPosition.Inline,
        expand_on_hover: true,
        looping: false,
        limit: 8,
        interval: 4.0,
        initial_delay: 0.8,
        paused: false,
    };
    set_u8_48(opt.id, "proof-stack");
    var evs: SocialProofEvent[>..] = [];
    evs.resize(8, SocialProofEvent {});
    evs[0] = make_ev("alba", "Alba", "阿尔芭", "started a Pro trial", "开始试用专业版", "Lisbon", "里斯本", 2, false, true, 0x67e8b2, 0xf86b9e);
    evs[1] = make_ev("northbank", "Northbank", "北岸", "upgraded to Business", "升级到商业版", "48 seats", "48 个席位", 4, true, false, 0, 0);
    evs[2] = make_ev("ari", "Ari", "阿里", "joined the waitlist", "加入等候名单", "Toronto", "多伦多", 8, false, true, 0x70d6e6, 0xa987f4);
    evs[3] = make_ev("avery", "Avery", "艾弗里", "booked a product demo", "预约产品演示", "Melbourne", "墨尔本", 14, false, true, 0xaaf16a, 0x8769db);
    evs[4] = make_ev("riley", "Riley", "莱利", "started a Pro trial", "开始试用专业版", "Dublin", "都柏林", 21, false, true, 0xf39078, 0x79e6a4);
    evs[5] = make_ev("fieldwork", "Fieldwork", "原野", "upgraded to Business", "升级到商业版", "32 seats", "32 个席位", 26, true, false, 0, 0);
    evs[6] = make_ev("morgan", "Morgan", "摩根", "invited 6 teammates", "邀请了 6 位队友", "Buenos Aires", "布宜诺斯艾利斯", 30, false, true, 0xea74a3, 0x8adc76);
    evs[7] = make_ev("parcel", "Parcel", "邮包", "renewed Enterprise", "续订企业版", "Annual plan", "年度计划", 34, true, false, 0, 0);
    st = new_toast(opt, evs, now);
}

fn format_proof_time(ui: const kui_ui::Ui&, ev: const SocialProofEvent&) -> u8[>..] {
    let zh = is_zh(ui);
    var out: u8[>..] = [];
    if zh && ev.time_text_zh.len > 0 { out.append(ev.time_text_zh); return out; }
    if !zh && ev.time_text_en.len > 0 { out.append(ev.time_text_en); return out; }
    let m = ev.minutes_ago;
    if m <= 0 {
        out.append(if zh { "刚刚" } else { "Just now" });
    } else if m < 60 {
        if zh { format(out, m, " 分钟前"); } else { format(out, m, " min ago"); }
    } else if m < 1440 {
        let h = m / 60;
        if zh { format(out, h, " 小时前"); } else { format(out, h, "h ago"); }
    } else {
        let d = m / 1440;
        if zh { format(out, d, " 天前"); } else { format(out, d, "d ago"); }
    }
    out
}

fn render(st: SocialProofToast&, ui: kui_ui::Ui&) -> kui_ui::El {
    let now = kui_ui::now_secs();
    let reduced = is_reduced(ui);
    if !st.initialized { reset_demo(st, now); }

    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let ring = kui::theme_global().tokens.colors.focus_outline;
    let dark = ui.dark_mode;
    let stack_id_str: const u8[:] = if st.options.id.len > 0 { st.options.id } else { "proof-stack" };
    let stack_id = kui_ui::eid_hash(stack_id_str);

    // Track hover & focus inside stack
    let stack_b = ui.bounds_of(stack_id);
    let over_stack = ui.is_hovered(stack_id) || (stack_b.size.width > 0.0 && stack_b.contains(ui.mouse_pos));
    var foc_in = ui.is_focused(stack_id);
    var focused_slot_idx: i64 = -1;
    var hov_slot: u64 = 0;
    let vis_n_pre = visible_count(st);
    var fi: i64 = 0;
    while fi < vis_n_pre {
        let s = st.slots[fi];
        let dis_id = kui_ui::eid_hash(str("proof-dismiss-", s.serial));
        let card_id = kui_ui::eid_hash(str("proof-card-", s.serial));
        if ui.is_focused(dis_id) || ui.is_focused(card_id) {
            foc_in = true;
            focused_slot_idx = fi;
        }
        let cb = ui.bounds_of(card_id);
        if ui.is_hovered(card_id) || ui.is_hovered(dis_id) || (cb.size.width > 0.0 && cb.contains(ui.mouse_pos)) {
            hov_slot = s.serial;
        }
        fi += 1;
    }
    st.hovered_slot = hov_slot;

    let want_expand = st.expanded_pinned || (st.options.expand_on_hover && (over_stack || foc_in));
    if over_stack != st.hovered || foc_in != st.focused_inside {
        st.hovered = over_stack;
        st.focused_inside = foc_in;
        st.expanded.duration(if want_expand { 1.0 } else { 0.0 }, 0.24, reduced);
        retarget_slots(st, reduced);
    }

    // Preserve remaining interval on hover/focus/pause/visibility changes
    let should_run = !st.options.paused && st.visible && !st.hovered && !st.focused_inside && can_advance_more(st);
    sync_timer_state(st, should_run, now);

    // Timer ALWAYS advances even under reduced motion!
    if st.timer_active {
        if now >= st.next_due_at {
            let _ = advance_next(st, now, reduced);
        }
        if st.timer_active {
            ui.request_animation_frame();
        }
    }

    // Handle Escape key (dismiss focused or front card and transfer focus cleanly)
    var pending_dismiss_serial: u64 = 0;
    var escape_dismiss = false;
    if (foc_in || st.hovered) && st.slots.len > 0 && ui.key_pressed_named("Escape") {
        let target_i = if focused_slot_idx >= 0 { focused_slot_idx } else { 0 };
        pending_dismiss_serial = st.slots[target_i].serial;
        escape_dismiss = true;
    }

    // Check clicks BEFORE rendering cards (fixes break-skips-render bug!)
    var ci: i64 = 0;
    while ci < visible_count(st) {
        let slot = st.slots[ci];
        let dis_id = kui_ui::eid_hash(str("proof-dismiss-", slot.serial));
        let card_id = kui_ui::eid_hash(str("proof-card-", slot.serial));
        let dis_act = ui.was_clicked(dis_id)
            || (ui.is_focused(dis_id) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
        if dis_act && pending_dismiss_serial == 0 {
            pending_dismiss_serial = slot.serial;
            escape_dismiss = ui.is_focused(dis_id);
        } else if ui.was_clicked(card_id) {
            st.selected_count += 1;
            set_u8_24(st.last_selected_id, st.events[slot.event_idx].id);
        }
        ci += 1;
    }

    if pending_dismiss_serial != 0 {
        let _ = dismiss_slot(st, pending_dismiss_serial, reduced, 0.0, 1.0);
        if escape_dismiss {
            if st.slots.len > 0 {
                ui.set_focus(kui_ui::eid_hash(str("proof-dismiss-", st.slots[0].serial)), true);
            } else {
                ui.set_focus(stack_id, true);
            }
        }
    }

    // Clean up expired leaving toasts
    if st.leaving.len > 0 {
        var kept: LeavingToast[>..] = [];
        var li: i64 = 0;
        while li < st.leaving.len {
            let _, l_act = st.leaving[li].clock.time(LEAVE_SECS, reduced);
            if l_act {
                let kidx = kept.len;
                kept.resize(kidx + 1, LeavingToast {});
                kept[kidx] = st.leaving[li];
                ui.request_animation_frame();
            }
            li += 1;
        }
        let kn = min(kept.len, 8);
        st.leaving.resize(kn, LeavingToast {});
        var ki: i64 = 0;
        while ki < kn { st.leaving[ki] = kept[ki]; ki += 1; }
    }

    let fan_val, fan_act = st.expanded.value(reduced);
    if fan_act { ui.request_animation_frame(); }
    let fan = kui_ui::clamp01(fan_val);

    let vis_n = visible_count(st);
    let base_span = CARD_H + PEEK * max(0, max(1, st.options.max_visible) - 1);
    let open_span = CARD_H + (CARD_H + GAP_Y) * max(0, vis_n - 1);
    let span = if vis_n == 0 { 0.0 } else { base_span + (max(base_span, open_span) - base_span) * fan };

    // Responsive phone width: <480px -> viewport_w - 32 (16px gutter), >=480px -> 360px (24px gutter)
    let phone = ui.viewport_w < 480.0;
    let gutter: f32 = if phone { 16.0 } else { 24.0 };
    let deck_w: f32 = if phone { max(120.0, ui.viewport_w - 32.0) } else { 360.0 };
    let is_top_pos = st.options.position == SocialProofPosition.TopLeft || st.options.position == SocialProofPosition.TopRight;
    let card_shadow = kui_ui::box_shadow(
        kgpui::black().opacity(if dark { 0.42 } else { 0.12 }),
        kui_ui::point(0.0, 8.0),
        24.0,
        -4.0,
    );

    var stack = kui_ui::div(ui).id_u64(stack_id).w(deck_w).h(max(CARD_H, span)).relative();

    // Render departing toasts fading out
    var li: i64 = 0;
    while li < st.leaving.len {
        let lv = st.leaving[li];
        let age = lv.clock.age(reduced);
        let t = kui_ui::ease(kui_ui::clamp01(age / LEAVE_SECS));
        let op = max(0.0, 1.0 - t);
        let sc = lv.scale * (1.0 - 0.035 * t);
        let inset_px = deck_w * (1.0 - sc) * 0.5;
        stack = stack.child(
            kui_ui::div(ui).absolute().left(inset_px).top(lv.top_y).w(deck_w - inset_px * 2.0).h(CARD_H * sc)
                .rounded(rad * sc).bg(p.panel).border_1().border_color(p.line).opacity(op)
        );
        li += 1;
    }

    // Render rear-to-front so index 0 sits cleanly on top
    var idx = vis_n - 1;
    while idx >= 0 {
        let d_val, d_act = st.slots[idx].depth.value(reduced);
        let t_val, t_act = st.slots[idx].travel.value(reduced);
        let r_val, r_act = st.slots[idx].reveal.value(reduced);
        if d_act || t_act || r_act { ui.request_animation_frame(); }

        let slot = st.slots[idx];
        let closed = 1.0 - fan;
        let recess = max(0.0, d_val) * closed;
        let sc = max(0.35, 1.0 - 0.05 * recess);
        let offset = d_val * (PEEK * closed + (CARD_H + GAP_Y) * fan);
        let top_y = if is_top_pos {
            offset - t_val
        } else {
            max(CARD_H, span) - CARD_H - offset + t_val
        };
        let inset_px = deck_w * (1.0 - sc) * 0.5;
        let w_px = deck_w - inset_px * 2.0;
        let h_px = CARD_H * sc;
        let content_op = if idx == 0 { 1.0 } else { kui_ui::clamp01(max(r_val, fan)) };
        let show_content = content_op > 0.01;

        let ev = st.events[slot.event_idx];
        let lift: f32 = if dark { 0.02 + 0.045 * min(2.2, recess) } else { 0.0 };
        let bg_col = p.panel.blend(p.ink.opacity(lift));
        let bdr_col = if dark { kui_ui::hsla(0.0, 0.0, 1.0, if recess > 0.05 { 0.10 } else { 0.12 }) } else { p.line };

        let dis_id = kui_ui::eid_hash(str("proof-dismiss-", slot.serial));
        let card_id = kui_ui::eid_hash(str("proof-card-", slot.serial));
        let show_close = st.options.touch_input || st.hovered_slot == slot.serial || ui.is_focused(dis_id) || ui.is_focused(card_id);

        var card = kui_ui::div(ui).id_u64(card_id).absolute().left(inset_px).top(top_y).w(w_px).h(h_px)
            .pl(13.0 * sc).pr(43.0 * sc)
            .rounded(rad * sc).bg(bg_col).border_1().border_color(bdr_col).shadow(card_shadow)
            .flex().items_center().gap(10.0).cursor_pointer();

        if show_content {
            let name_txt = kui::tr(ui, ev.name_en, ev.name_zh);
            let act_txt = kui::tr(ui, ev.action_en, ev.action_zh);
            let meta_txt = kui::tr(ui, ev.meta_en, ev.meta_zh);
            let time_txt = format_proof_time(ui, ev);

            var av = kui_ui::div(ui).w(36.0 * sc).h(36.0 * sc).rounded(18.0 * sc)
                .flex().items_center().justify_center().flex_none().opacity(content_op);
            if ev.has_accent {
                av = av.bg_gradient(kui_ui::rgb(ev.accent_a), kui_ui::rgb(ev.accent_b), 2.37);
            } else {
                let init_s = utf8_initials(name_txt);
                av = av.bg(p.stage).border_1().border_color(p.line)
                    .child(kui_ui::text_el(ui, init_s).text_size(13.0 * sc).font_medium().text_color(p.ink).whitespace_nowrap());
            }

            var meta_row = kui_ui::div(ui).flex().items_center().gap(5.0).overflow_hidden()
                .child(kui_ui::text_el(ui, str(meta_txt, " · ", time_txt)).text_size(12.0 * sc).text_color(p.faint).whitespace_nowrap().truncate());
            if ev.verified != SocialProofVerification.None {
                let ver_txt: const u8[:] = if ev.verified == SocialProofVerification.Label {
                    kui::tr(ui, ev.verify_label_en, ev.verify_label_zh)
                } else {
                    kui::tr(ui, "Verified", "已验证")
                };
                meta_row = meta_row
                    .child(kui_ui::text_el(ui, "·").text_size(12.0 * sc).text_color(p.faint).whitespace_nowrap())
                    .child(
                        kui_ui::div(ui).flex().items_center().gap(3.0).flex_none()
                            .child(
                                kui_ui::div(ui).w(12.0 * sc).h(12.0 * sc).rounded(6.0 * sc)
                                    .border_1().border_color(p.secondary)
                                    .flex().items_center().justify_center().flex_none()
                                    .child(kui::glyph_icon(ui, kui::Glyph.Check, 8.0 * sc, p.secondary))
                            )
                            .child(kui_ui::text_el(ui, ver_txt).text_size(12.0 * sc).text_color(p.secondary).whitespace_nowrap())
                    );
            }

            card = card
                .child(av)
                .child(
                    kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(2.0).opacity(content_op)
                        .child(
                            kui_ui::div(ui).flex().items_center().gap(4.0).overflow_hidden()
                                .child(kui_ui::text_el(ui, name_txt).text_size(14.0 * sc).font_medium().text_color(p.ink).whitespace_nowrap())
                                .child(kui_ui::text_el(ui, act_txt).text_size(14.0 * sc).text_color(p.secondary).whitespace_nowrap().truncate())
                        )
                        .child(meta_row)
                )
                .child(
                    kui_ui::div(ui).id_u64(dis_id)
                        .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Dismiss notification", "关闭通知")).tab_index(0)
                        .absolute().right(12.0).top((h_px - 24.0) * 0.5)
                        .w(24.0).h(24.0).rounded(12.0).hover_bg(p.hover).focus_ring(ring)
                        .opacity(if show_close { content_op } else { 0.0 })
                        .flex().items_center().justify_center().cursor_pointer()
                        .child(kui::glyph_icon(ui, kui::Glyph.Close, 12.0, p.secondary))
                );
        }

        stack = stack.child(card);
        idx -= 1;
    }

    let status_el = kui_ui::div(ui).id("proof-status").role(kgpui::Role.Status)
        .aria_label(st.status_text).w(0.0).h(0.0).overflow_hidden();

    match st.options.position {
        .Inline => {
            // Fixed base_span height wrapper; stack anchors bottom_0 left_0 and fans upward without layout shift
            kui_ui::div(ui).relative().w(deck_w).h(base_span)
                .child(stack.absolute().bottom(0.0).left(0.0))
                .child(status_el)
        },
        .TopLeft => {
            kui_ui::div(ui).absolute().top(gutter).left(gutter).child(stack).child(status_el)
        },
        .TopRight => {
            kui_ui::div(ui).absolute().top(gutter).left(max(gutter, ui.viewport_w - gutter - deck_w)).child(stack).child(status_el)
        },
        .BottomLeft => {
            kui_ui::div(ui).absolute().bottom(gutter).left(gutter).child(stack).child(status_el)
        },
        .BottomRight => {
            kui_ui::div(ui).absolute().bottom(gutter).left(max(gutter, ui.viewport_w - gutter - deck_w)).child(stack).child(status_el)
        },
    }
}

var preview_states: SocialProofToast[24] = [SocialProofToast {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let st .= preview_states[ui.preview_slot];
    let now = kui_ui::now_secs();
    let reduced = is_reduced(ui);
    if kui_ui::begin_demo(ui, "demo:social_proof_toast:session") {
        reset_demo(st, now);
    }

    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let fan_id = kui_ui::eid_hash("proof-fan");
    let next_id = kui_ui::eid_hash("proof-next");
    let rep_id = kui_ui::eid_hash("proof-replay");
    if ui.was_clicked(fan_id) {
        st.expanded_pinned = !st.expanded_pinned;
        st.expanded.duration(if st.expanded_pinned || st.hovered { 1.0 } else { 0.0 }, 0.24, reduced);
        retarget_slots(st, reduced);
    }
    if ui.was_clicked(next_id) { let _ = advance_next(st, now, reduced); }
    if ui.was_clicked(rep_id) { reset_demo(st, now); }

    let toast_el = render(st, ui);
    let controls = kui_ui::div(ui).flex().items_center().gap(6.0).flex_wrap()
        .child(
            kui_ui::div(ui).id_u64(fan_id).h(28.0).px_pad(10.0).rounded(rad)
                .bg(if st.expanded_pinned { p.bright } else { p.panel }).border_1().border_color(if st.expanded_pinned { p.bright } else { p.line })
                .flex().items_center().cursor_pointer().flex_none()
                .child(kui_ui::text_el(ui, if st.expanded_pinned { kui::tr(ui, "Collapse stack", "收起堆叠") } else { kui::tr(ui, "Expand stack", "展开堆叠") }).text_size(12.0).text_color(if st.expanded_pinned { p.inverse } else { p.secondary }).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).id_u64(next_id).h(28.0).px_pad(10.0).rounded(rad)
                .bg(p.panel).border_1().border_color(p.line)
                .flex().items_center().cursor_pointer().flex_none()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Next event", "下一条")).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).id_u64(rep_id).h(28.0).px_pad(10.0).rounded(rad)
                .bg(p.panel).border_1().border_color(p.line)
                .flex().items_center().cursor_pointer().flex_none()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Replay", "重播")).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        );

    kui_ui::div(ui).w_full().min_h(260.0).flex().flex_col().items_center().justify_end().gap(16.0)
        .p(16.0).bg(p.stage).rounded(rad)
        .child(toast_el)
        .child(controls)
}
