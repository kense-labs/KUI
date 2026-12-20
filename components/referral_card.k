// ReferralCard — Referral program with copyable link, RFC3986 share buttons, inline email chip composer,
// rolling funnel metrics, milestone segments, and scrollable funnel list.
// Source-to-source pure-K port of KUI `registry/src/components/referral_card.rs` & `extra_story/referral_card.rs`.

namespace kui_referral_card;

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
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.currency;
import primitives.family;
import primitives.glyph;
import primitives.editor;
import primitives.clipboard;

let NARROW_BP: f32 = 470.0;
let COUNT_TIME: f32 = 0.60;
let LABEL_IN: f32 = 0.16;
let LABEL_OUT: f32 = 0.10;
let ROW_HEIGHT: f32 = 52.0;

enum ReferralStage {
    Invited,
    SignedUp,
    Earned,
}

struct Referral {
    id: u8[..24] = [],
    name_en: u8[..32] = [],
    name_zh: u8[..32] = [],
    has_name: bool = false,
    email: u8[..254] = [],
    stage: ReferralStage = ReferralStage.Invited,
    invited_at: u8[..32] = [],
    date_en: u8[..16] = [],
    date_zh: u8[..16] = [],
    has_accent: bool = false,
    accent_a: u32 = 0,
    accent_b: u32 = 0,
    enter_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    entering: bool = false,
    prev_stage: ReferralStage = ReferralStage.Invited,
    stage_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    stage_changed: bool = false,
}

struct ReferralMilestone {
    goal: i64 = 5,
    reward_en: u8[..48] = [],
    reward_zh: u8[..48] = [],
    detail_en: u8[..64] = [],
    detail_zh: u8[..64] = [],
}

struct ReferralCardOptions {
    id: u8[..48] = [],
    title_en: u8[..64] = [],
    title_zh: u8[..64] = [],
    desc_en: u8[..160] = [],
    desc_zh: u8[..160] = [],
    link: u8[..128] = [],
    share_message_en: u8[..160] = [],
    share_message_zh: u8[..160] = [],
    reward: i64 = 20,
    currency: u8[..8] = [],
    milestone: ReferralMilestone = ReferralMilestone {},
    max_invites: i64 = 10,
    simulate: bool = true,
}

enum ReferralShareChannel {
    X,
    LinkedIn,
    Email,
}

enum CopyState {
    Ready,
    Writing,
    Copied,
    Failed,
}

struct EmailChip {
    addr: u8[..254] = [],
}

struct CounterAnim {
    from: f64 = 0.0,
    target: i64 = 0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn counter_new(v: i64) -> CounterAnim {
    CounterAnim { from: v, target: v, clock: kui_ui::phase_clock_new() }
}

fn counter_sample(c: const CounterAnim&, age: f32) -> f64 {
    c.from + (c.target - c.from) * kui_ui::ease(age / COUNT_TIME)
}

fn counter_set(c: CounterAnim&, v: i64, reduced: bool) {
    if c.target != v {
        if reduced {
            c.from = v;
        } else {
            c.from = counter_sample(c, c.clock.age(false));
        }
        c.target = v;
        c.clock.restart(reduced);
    }
}

struct SimFollowup {
    id: u8[..24] = [],
    started_at: f64 = 0.0,
    step: i64 = 0,
}

struct ReferralCard {
    initialized: bool = false,
    options: ReferralCardOptions = ReferralCardOptions {},
    data: Referral[..32] = [],
    editor: kui::Editor = kui::Editor { id: 0, .. },
    draft_len: i64 = 0,
    chips: EmailChip[..16] = [],
    draft_error_en: u8[..128] = [],
    draft_error_zh: u8[..128] = [],
    has_draft_error: bool = false,
    hint_en: u8[..128] = [],
    hint_zh: u8[..128] = [],
    has_hint: bool = false,
    hint_until: f64 = 0.0,
    hint_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    copy: CopyState = CopyState.Ready,
    copy_prev: CopyState = CopyState.Ready,
    copy_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    copy_until: f64 = 0.0,
    pending_send: bool = false,
    manual_invite: bool = false,
    invite_cancelled: bool = false,
    invite_requests: i64 = 0,
    pending_emails: EmailChip[..16] = [],
    send_started_at: f64 = 0.0,
    next_id: i64 = 1,
    invited_counter: CounterAnim = CounterAnim {},
    signed_counter: CounterAnim = CounterAnim {},
    earned_counter: CounterAnim = CounterAnim {},
    progress: kui_ui::Slide = kui_ui::Slide {},
    success: kui_ui::Slide = kui_ui::Slide {},
    milestone_fired: bool = false,
    milestone_fires: i64 = 0,
    scenario_started_at: f64 = 0.0,
    scenario_step: i64 = 0,
    followups: SimFollowup[..16] = [],
    last_copied: u8[..128] = [],
    copy_count: i64 = 0,
    last_share_url: u8[..256] = [],
    share_count: i64 = 0,
    status_text: u8[..128] = [],
}

fn set_u8_8(dst: u8[..8]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 8); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_16(dst: u8[..16]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 16); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_24(dst: u8[..24]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 24); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 48); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 64); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_128(dst: u8[..128]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 128); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_160(dst: u8[..160]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 160); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_254(dst: u8[..254]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 254); while i < n { dst.push(s[i]); i += 1; } }
fn set_u8_256(dst: u8[..256]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 256); while i < n { dst.push(s[i]); i += 1; } }

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn ascii_lower(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn eq_ignore_ascii_case(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if ascii_lower(a[i]) != ascii_lower(b[i]) { return false; }
        i += 1;
    }
    true
}

fn hex_nibble(n: u8) -> u8 {
    if n < 10 { return 48 + n; }
    65 + (n - 10)
}

fn percent_encode(out: u8[>..]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len {
        let b = s[i];
        let is_unreserved = (b >= 'A' && b <= 'Z') || (b >= 'a' && b <= 'z') || (b >= '0' && b <= '9')
            || b == '-' || b == '_' || b == '.' || b == '~';
        if is_unreserved {
            out.push(b);
        } else {
            out.push('%');
            out.push(hex_nibble((b >> 4) & 0x0F));
            out.push(hex_nibble(b & 0x0F));
        }
        i += 1;
    }
}

// Encodes a share destination without opening it (RFC3986 percent-encoding).
fn referral_share_url(channel: ReferralShareChannel, link: const u8[:], message: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var body: u8[>..] = [];
    if message.len == 0 {
        body.append(link);
    } else {
        body.append(message);
        body.append("\n\n");
        body.append(link);
    }
    match channel {
        .X => {
            out.append("https://twitter.com/intent/tweet?text=");
            percent_encode(out, message);
            out.append("&url=");
            percent_encode(out, link);
        },
        .LinkedIn => {
            out.append("https://www.linkedin.com/sharing/share-offsite/?url=");
            percent_encode(out, link);
        },
        .Email => {
            var subj_end: i64 = 0;
            while subj_end < message.len && message[subj_end] != '\n' && message[subj_end] != '\r' {
                subj_end += 1;
            }
            out.append("mailto:?subject=");
            percent_encode(out, message[0..subj_end]);
            out.append("&body=");
            percent_encode(out, body);
        },
    }
    out
}

fn format_currency_compact(amount: i64, currency_code: const u8[:], zh: bool) -> u8[>..] {
    let code: const u8[:] = if currency_code.len > 0 { currency_code } else { "USD" };
    let locale: const u8[:] = if zh && code == "CNY" { "zh-CN" } else { "en-US" };
    var s = kui::format_money(amount, code, locale);
    // Strip trailing ".00" or ",00"
    if s.len >= 3 {
        let n = s.len;
        if (s[n - 3] == '.' || s[n - 3] == ',') && s[n - 2] == '0' && s[n - 1] == '0' {
            s.resize(n - 3);
        }
    }
    s
}

// Parse ISO/RFC3339 date prefix YYYY-MM-DD into localized short date.
fn format_iso_date(iso: const u8[:], zh: bool) -> u8[>..] {
    var out: u8[>..] = [];
    if iso.len < 10 || iso[4] != '-' || iso[7] != '-' {
        out.append(iso);
        return out;
    }
    let m1 = (iso[5] as i64) - 48;
    let m2 = (iso[6] as i64) - 48;
    let d1 = (iso[8] as i64) - 48;
    let d2 = (iso[9] as i64) - 48;
    if m1 < 0 || m1 > 9 || m2 < 0 || m2 > 9 || d1 < 0 || d1 > 9 || d2 < 0 || d2 > 9 {
        out.append(iso);
        return out;
    }
    let mo = m1 * 10 + m2;
    let dy = d1 * 10 + d2;
    if zh {
        format(out, mo, "月", dy, "日");
        return out;
    }
    let mnames: (const u8[:])[12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    if mo >= 1 && mo <= 12 {
        format(out, mnames[mo - 1], " ", dy);
    } else {
        out.append(iso);
    }
    out
}

// UTF-8 safe 2-word initials (never slices mid-codepoint).
fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    if name.len == 0 {
        out.push('?');
        return out;
    }
    var i: i64 = 0;
    var count: i64 = 0;
    var take_next = true;
    while i < name.len && count < 2 {
        let cp, nxt = kui_ui::utf8_next(name, i);
        let is_sep = cp == 32 || cp == 45 || cp == 46 || cp == 95 || cp == 64 || cp == 0x00B7;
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
                // For CJK/non-ASCII single glyph names, one character looks clean if no separator follows
                if cp >= 0x4E00 && cp <= 0x9FFF { break; }
            }
        }
        i = nxt;
    }
    if out.len == 0 { out.push('?'); }
    out
}

// Split link into (prefix_with_slash, code) stripping http(s):// scheme.
fn split_display_link(link: const u8[:]) -> const u8[:], const u8[:] {
    var start: i64 = 0;
    if starts_with(link, "https://") { start = 8; }
    else if starts_with(link, "http://") { start = 7; }
    let stripped = link[start..link.len];
    var slash: i64 = -1;
    var i: i64 = stripped.len - 1;
    while i >= 0 {
        if stripped[i] == '/' { slash = i; break; }
        i -= 1;
    }
    if slash >= 0 && slash + 1 < stripped.len {
        return stripped[0..(slash + 1)], stripped[(slash + 1)..stripped.len];
    }
    return "", stripped;
}

fn make_ref(
    id: const u8[:], n_en: const u8[:], n_zh: const u8[:], email: const u8[:],
    d_en: const u8[:], d_zh: const u8[:], stage: ReferralStage,
    has_acc: bool, ca: u32, cb: u32,
) -> Referral {
    var r = Referral { has_name: n_en.len > 0 || n_zh.len > 0, stage: stage, prev_stage: stage, has_accent: has_acc, accent_a: ca, accent_b: cb };
    set_u8_24(r.id, id);
    set_u8_32(r.name_en, n_en);
    set_u8_32(r.name_zh, n_zh);
    set_u8_254(r.email, email);
    set_u8_16(r.date_en, d_en);
    set_u8_16(r.date_zh, d_zh);
    r
}

fn referral_new(id: const u8[:], email: const u8[:], stage: ReferralStage, invited_at: const u8[:]) -> Referral {
    var r = Referral { has_name: false, stage: stage, prev_stage: stage };
    set_u8_24(r.id, id);
    set_u8_254(r.email, email);
    set_u8_32(r.invited_at, invited_at);
    r
}

fn count_paid(st: const ReferralCard&) -> i64 {
    var c: i64 = 0;
    var i: i64 = 0;
    while i < st.data.len {
        if st.data[i].stage == ReferralStage.Earned { c += 1; }
        i += 1;
    }
    c
}

fn count_signed_up(st: const ReferralCard&) -> i64 {
    var c: i64 = 0;
    var i: i64 = 0;
    while i < st.data.len {
        if st.data[i].stage == ReferralStage.SignedUp || st.data[i].stage == ReferralStage.Earned { c += 1; }
        i += 1;
    }
    c
}

fn sync_counters(st: ReferralCard&, reduced: bool) {
    let inv = st.data.len;
    let sig = count_signed_up(st);
    let paid = count_paid(st);
    let earned = paid * st.options.reward;
    counter_set(st.invited_counter, inv, reduced);
    counter_set(st.signed_counter, sig, reduced);
    counter_set(st.earned_counter, earned, reduced);
    let goal = max(1, st.options.milestone.goal);
    st.progress.duration(paid, 0.24, reduced);
    st.success.duration(if paid >= goal { 1.0 } else { 0.0 }, 0.24, reduced);
    if paid >= goal && !st.milestone_fired {
        st.milestone_fired = true;
        st.milestone_fires += 1;
    }
}

fn default_options() -> ReferralCardOptions {
    var ms = ReferralMilestone { goal: 5 };
    set_u8_48(ms.reward_en, "3 months free");
    set_u8_48(ms.reward_zh, "三个月免费使用");
    set_u8_64(ms.detail_en, "Applied to your next invoice");
    set_u8_64(ms.detail_zh, "在下一张账单抵扣");
    var opt = ReferralCardOptions { reward: 20, milestone: ms, max_invites: 10, simulate: true };
    set_u8_48(opt.id, "referral-card");
    set_u8_128(opt.link, "https://northwind.app/r/emma20");
    set_u8_8(opt.currency, "USD");
    opt
}

fn new_card(options: ReferralCardOptions, referrals: const Referral[:]) -> ReferralCard {
    var st = ReferralCard {
        initialized: true,
        options: options,
        editor: kui::editor_new("referral-email-editor", kui::InputMode.Single, "Invite by email"),
    };
    if st.options.id.len == 0 { set_u8_48(st.options.id, "referral-card"); }
    if st.options.link.len == 0 { set_u8_128(st.options.link, "https://northwind.app/r/emma20"); }
    if st.options.currency.len == 0 { set_u8_8(st.options.currency, "USD"); }
    if st.options.max_invites <= 0 { st.options.max_invites = 10; }
    let ref_n = min(referrals.len, 32);
    st.data.resize(ref_n, Referral {});
    var i: i64 = 0;
    while i < ref_n {
        st.data[i] = referrals[i];
        i += 1;
    }
    let inv = st.data.len;
    let sig = count_signed_up(st);
    let paid = count_paid(st);
    st.invited_counter = counter_new(inv);
    st.signed_counter = counter_new(sig);
    st.earned_counter = counter_new(paid * st.options.reward);
    st.progress.reset(paid);
    let goal = max(1, st.options.milestone.goal);
    st.success.reset(if paid >= goal { 1.0 } else { 0.0 });
    st.milestone_fired = paid >= goal;
    st.scenario_started_at = kui_ui::now_secs();
    st
}

fn set_referrals(st: ReferralCard&, next: const Referral[:], reduced: bool = false) {
    // Preserve stage transition & detect newly added rows
    var updated: Referral[>..] = [];
    updated.resize(next.len, Referral {});
    var i: i64 = 0;
    while i < next.len {
        var r = next[i];
        var found = false;
        var j: i64 = 0;
        while j < st.data.len {
            if st.data[j].id == r.id {
                found = true;
                if st.data[j].stage != r.stage {
                    r.prev_stage = st.data[j].stage;
                    r.stage_clock.restart(reduced);
                    r.stage_changed = true;
                } else {
                    r.prev_stage = st.data[j].prev_stage;
                    r.stage_clock = st.data[j].stage_clock;
                    r.stage_changed = st.data[j].stage_changed;
                }
                break;
            }
            j += 1;
        }
        if !found && st.data.len > 0 {
            r.entering = !reduced;
            r.enter_clock.restart(reduced);
        }
        updated[i] = r;
        i += 1;
    }
    let up_n = min(updated.len, 32);
    st.data.resize(up_n, Referral {});
    var k: i64 = 0;
    while k < up_n {
        st.data[k] = updated[k];
        k += 1;
    }
    sync_counters(st, reduced);
}

fn set_stage_by_id(st: ReferralCard&, id: const u8[:], stage: ReferralStage, reduced: bool) {
    var i: i64 = 0;
    while i < st.data.len {
        if st.data[i].id == id {
            let cur_ord: i64 = match st.data[i].stage { .Invited => 0, .SignedUp => 1, .Earned => 2 };
            let nxt_ord: i64 = match stage { .Invited => 0, .SignedUp => 1, .Earned => 2 };
            if cur_ord < nxt_ord {
                st.data[i].prev_stage = st.data[i].stage;
                st.data[i].stage = stage;
                st.data[i].stage_clock.restart(reduced);
                st.data[i].stage_changed = true;
                sync_counters(st, reduced);
            }
            return;
        }
        i += 1;
    }
}

fn reset_sample(st: ReferralCard&, now: f64) {
    st.initialized = true;
    var opt = default_options();
    set_u8_128(opt.link, "https://example.com/r/kense20");
    st.options = opt;

    st.data.resize(6, Referral {});
    st.data[0] = make_ref("riley", "Riley Morgan", "莱利·摩根", "riley@example.com", "Oct 26", "10月26日", ReferralStage.Invited, true, 0x58e7a4, 0xf666a5);
    st.data[1] = make_ref("avery", "Avery Tran", "艾弗里·陈", "avery@example.com", "Oct 23", "10月23日", ReferralStage.SignedUp, true, 0xadf45e, 0x7569d6);
    st.data[2] = make_ref("morgan", "Morgan Lee", "摩根·李", "morgan@example.com", "Oct 21", "10月21日", ReferralStage.Invited, false, 0, 0);
    st.data[3] = make_ref("noah", "Noah Kim", "诺亚·金", "noah@example.com", "Oct 17", "10月17日", ReferralStage.Earned, true, 0x98dad0, 0x48d8da);
    st.data[4] = make_ref("jules", "Jules Chen", "朱尔斯·陈", "jules@example.com", "Oct 12", "10月12日", ReferralStage.Earned, true, 0x98e4ab, 0xe781db);
    st.data[5] = make_ref("remy", "Remy Park", "雷米·朴", "remy@example.com", "Oct 6", "10月6日", ReferralStage.Earned, true, 0x83a8e5, 0xf1a374);

    st.editor = kui::editor_new("referral-email-editor", kui::InputMode.Single, "Invite by email");
    st.draft_len = 0;
    st.chips.resize(0);
    st.pending_emails.resize(0);
    st.followups.resize(0);
    st.has_draft_error = false;
    st.has_hint = false;
    st.copy = CopyState.Ready;
    st.copy_prev = CopyState.Ready;
    st.pending_send = false;
    st.invite_cancelled = false;
    st.milestone_fired = false;
    st.milestone_fires = 0;
    let earned = count_paid(st);
    st.invited_counter = counter_new(st.data.len);
    st.signed_counter = counter_new(count_signed_up(st));
    st.earned_counter = counter_new(earned * st.options.reward);
    st.progress.reset(earned);
    st.success.reset(if earned >= st.options.milestone.goal { 1.0 } else { 0.0 });
    st.scenario_started_at = now;
    st.scenario_step = 0;
}

fn replay(st: ReferralCard&, now: f64) {
    reset_sample(st, now);
}

fn valid_email(s: const u8[:]) -> bool {
    if s.len < 5 || s.len > 254 { return false; }
    var at_pos: i64 = -1;
    var i: i64 = 0;
    while i < s.len {
        let c = s[i];
        if c <= 32 || c >= 127 { return false; }
        if c == '@' {
            if at_pos >= 0 { return false; }
            at_pos = i;
        }
        i += 1;
    }
    if at_pos <= 0 || at_pos >= s.len - 3 { return false; }
    let local = s[0..at_pos];
    let domain = s[(at_pos + 1)..s.len];
    if local[0] == '.' || local[local.len - 1] == '.' { return false; }
    if domain[0] == '.' || domain[domain.len - 1] == '.' || domain[0] == '-' || domain[domain.len - 1] == '-' { return false; }
    var prev_dot = false;
    var j: i64 = 0;
    while j < local.len {
        if local[j] == '.' {
            if prev_dot { return false; }
            prev_dot = true;
        } else { prev_dot = false; }
        j += 1;
    }
    var dot_count: i64 = 0;
    var last_dot: i64 = -1;
    prev_dot = false;
    j = 0;
    while j < domain.len {
        let c = domain[j];
        if c == '.' {
            if prev_dot { return false; }
            prev_dot = true;
            dot_count += 1;
            last_dot = j;
        } else {
            prev_dot = false;
            let ok_c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-';
            if !ok_c { return false; }
        }
        j += 1;
    }
    if dot_count == 0 { return false; }
    let tld_len = domain.len - last_dot - 1;
    tld_len >= 2
}

fn is_separator_cp(cp: u32) -> bool {
    cp == 32 || cp == 9 || cp == 10 || cp == 13 || cp == 44 || cp == 59 || cp == 0xFF0C || cp == 0xFF1B
}

fn has_separator(s: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < s.len {
        let cp, nxt = kui_ui::utf8_next(s, i);
        if is_separator_cp(cp) { return true; }
        i = nxt;
    }
    false
}

fn commit_draft(st: ReferralCard&) -> bool {
    if st.pending_send { return false; }
    let raw_slice = kui::text_value(st.editor);
    if raw_slice.len == 0 { return true; }
    var raw: u8[>..] = [];
    raw.append(raw_slice);

    var remainder: u8[>..] = [];
    var has_err = false;
    var err_en: u8[..128] = [];
    var err_zh: u8[..128] = [];
    let max_inv = max(1, st.options.max_invites);

    var pos: i64 = 0;
    while pos < raw.len {
        // Skip separators
        while pos < raw.len {
            let cp, nxt = kui_ui::utf8_next(raw, pos);
            if !is_separator_cp(cp) { break; }
            pos = nxt;
        }
        if pos >= raw.len { break; }
        let tok_start = pos;
        while pos < raw.len {
            let cp, nxt = kui_ui::utf8_next(raw, pos);
            if is_separator_cp(cp) { break; }
            pos = nxt;
        }
        let addr = raw[tok_start..pos];
        if addr.len == 0 { continue; }
        if !valid_email(addr) {
            if remainder.len > 0 { remainder.push(' '); }
            remainder.append(addr);
            has_err = true;
            set_u8_128(err_en, str(addr, " is not a full email address"));
            set_u8_128(err_zh, str(addr, " 不是完整的邮箱地址"));
        } else {
            var dup = false;
            var ci: i64 = 0;
            while ci < st.chips.len {
                if eq_ignore_ascii_case(st.chips[ci].addr, addr) { dup = true; break; }
                ci += 1;
            }
            if !dup {
                if st.chips.len >= max_inv {
                    if remainder.len > 0 { remainder.push(' '); }
                    remainder.append(addr);
                    has_err = true;
                    set_u8_128(err_en, str("You can send up to ", max_inv, " invites at a time"));
                    set_u8_128(err_zh, str("每次最多邀请 ", max_inv, " 人"));
                } else {
                    var ch = EmailChip {};
                    set_u8_254(ch.addr, addr);
                    let idx = st.chips.len;
                    if idx < 16 {
                        st.chips.resize(idx + 1, EmailChip {});
                        st.chips[idx] = ch;
                    }
                }
            }
        }
    }

    st.has_draft_error = has_err;
    if has_err {
        st.draft_error_en = err_en;
        st.draft_error_zh = err_zh;
    } else {
        st.draft_error_en.resize(0);
        st.draft_error_zh.resize(0);
    }
    st.draft_len = remainder.len;
    kui::set_text(st.editor, remainder);
    !has_err
}

fn begin_send(st: ReferralCard&, now: f64) -> bool {
    if st.pending_send || !commit_draft(st) || st.chips.len == 0 { return false; }
    st.pending_send = true;
    st.invite_cancelled = false;
    st.invite_requests += 1;
    st.send_started_at = now;
    st.has_hint = false;
    st.editor.read_only = true;
    let pn = min(st.chips.len, 16);
    st.pending_emails.resize(pn, EmailChip {});
    var i: i64 = 0;
    while i < pn {
        st.pending_emails[i] = st.chips[i];
        i += 1;
    }
    true
}

fn cancel_invite(st: ReferralCard&) {
    if !st.pending_send { return; }
    st.pending_send = false;
    st.invite_cancelled = true;
    st.editor.read_only = false;
    st.pending_emails.resize(0);
}

fn finish_invite(st: ReferralCard&, ok: bool, err_msg: const u8[:], now: f64, reduced: bool, simulated: bool) {
    if !st.pending_send { return; }
    st.pending_send = false;
    st.editor.read_only = false;
    if !ok {
        if err_msg.len > 0 {
            set_u8_128(st.draft_error_en, err_msg);
            set_u8_128(st.draft_error_zh, err_msg);
        } else {
            set_u8_128(st.draft_error_en, "Could not send the invites. Try again.");
            set_u8_128(st.draft_error_zh, "邀请发送失败，请重试。");
        }
        st.has_draft_error = true;
        st.pending_emails.resize(0);
        return;
    }
    st.has_draft_error = false;
    let sent_n = st.pending_emails.len;
    var first_id: u8[..24] = [];
    var added: Referral[>..] = [];
    var ci: i64 = 0;
    while ci < st.pending_emails.len {
        let em = st.pending_emails[ci].addr;
        var exists = false;
        var di: i64 = 0;
        while di < st.data.len {
            if eq_ignore_ascii_case(st.data[di].email, em) { exists = true; break; }
            di += 1;
        }
        if !exists {
            st.next_id += 1;
            let nid = str("invite-", st.next_id);
            if first_id.len == 0 { set_u8_24(first_id, nid); }
            var r = make_ref(nid, "", "", em, "just now", "刚刚", ReferralStage.Invited, false, 0, 0);
            r.entering = !reduced;
            r.enter_clock.restart(reduced);
            let aidx = added.len;
            added.resize(aidx + 1, Referral {});
            added[aidx] = r;
        }
        ci += 1;
    }
    let total = min(added.len + st.data.len, 32);
    var combined: Referral[>..] = [];
    combined.resize(total, Referral {});
    var ai: i64 = 0;
    while ai < added.len && ai < total { combined[ai] = added[ai]; ai += 1; }
    var oi: i64 = 0;
    while oi < st.data.len && (added.len + oi) < total { combined[added.len + oi] = st.data[oi]; oi += 1; }
    st.data.resize(total, Referral {});
    var mi: i64 = 0;
    while mi < total { st.data[mi] = combined[mi]; mi += 1; }

    st.chips.resize(0);
    st.pending_emails.resize(0);
    sync_counters(st, reduced);

    if simulated {
        set_u8_128(st.hint_en, str("Sent ", sent_n, if sent_n == 1 { " invite" } else { " invites" }, ". Simulated, nothing was sent."));
        set_u8_128(st.hint_zh, str("已模拟发送 ", sent_n, " 封邀请。"));
    } else {
        set_u8_128(st.hint_en, str("Sent ", sent_n, if sent_n == 1 { " invite." } else { " invites." }));
        set_u8_128(st.hint_zh, str("已发送 ", sent_n, " 封邀请。"));
    }
    st.has_hint = true;
    st.hint_until = now + 4.6;
    st.hint_clock.restart(reduced);
    set_u8_128(st.status_text, st.hint_en);

    if simulated && st.options.simulate && first_id.len > 0 {
        let fidx = st.followups.len;
        if fidx < 16 {
            st.followups.resize(fidx + 1, SimFollowup {});
            st.followups[fidx] = SimFollowup { id: first_id, started_at: now, step: 0 };
        }
    }
}

fn paint_x_icon(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(3.0, 2.0));
    pb.line_to(kui_ui::point(12.0, 14.0));
    pb.line_to(kui_ui::point(15.0, 14.0));
    pb.line_to(kui_ui::point(6.0, 2.0));
    pb.close();
    pb.stroke_into(dl, 1.25, ink, true);
    pb.reset();
    pb.move_to(kui_ui::point(14.0, 2.0));
    pb.line_to(kui_ui::point(9.5, 7.0));
    pb.stroke_into(dl, 1.25, ink, true);
    pb.reset();
    pb.move_to(kui_ui::point(7.1, 9.5));
    pb.line_to(kui_ui::point(2.5, 14.0));
    pb.stroke_into(dl, 1.25, ink, true);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

fn paint_envelope(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(1.5, 3.0));
    pb.line_to(kui_ui::point(14.5, 3.0));
    pb.line_to(kui_ui::point(14.5, 13.0));
    pb.line_to(kui_ui::point(1.5, 13.0));
    pb.close();
    pb.stroke_into(dl, 1.2, ink, true);
    pb.reset();
    pb.move_to(kui_ui::point(2.0, 4.0));
    pb.line_to(kui_ui::point(8.0, 8.7));
    pb.line_to(kui_ui::point(14.0, 4.0));
    pb.stroke_into(dl, 1.2, ink, true);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

fn render(st: ReferralCard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let now = kui_ui::now_secs();
    if !st.initialized { reset_sample(st, now); }

    let reduced = is_reduced(ui);
    let zh = is_zh(ui);
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let ring = kui::theme_global().tokens.colors.focus_outline;
    let card_id_str: const u8[:] = if st.options.id.len > 0 { st.options.id } else { "referral-card" };
    let card_eid = kui_ui::eid_hash(card_id_str);
    let measured_w = ui.bounds_of(card_eid).size.width;
    let avail_w = if measured_w > 1.0 { measured_w } else { min(560.0, ui.viewport_w) };
    let narrow = avail_w < NARROW_BP;

    // Auto-advance simulated sample funnel (1000, 1560, 1450ms; halved under reduced motion)
    if st.options.simulate {
        let scale: f64 = if reduced { 0.5 } else { 1.0 };
        let elapsed = now - st.scenario_started_at;
        let t1 = 1.00 * scale;
        let t2 = 2.56 * scale;
        let t3 = 4.01 * scale;
        if st.scenario_step == 0 && elapsed >= t1 {
            st.scenario_step = 1;
            // Find first SignedUp referral and advance to Earned
            var si: i64 = 0;
            while si < st.data.len {
                if st.data[si].stage == ReferralStage.SignedUp {
                    let tid = st.data[si].id;
                    set_stage_by_id(st, tid, ReferralStage.Earned, reduced);
                    break;
                }
                si += 1;
            }
        } else if st.scenario_step == 1 && elapsed >= t2 {
            st.scenario_step = 2;
            var fi: i64 = 0;
            while fi < st.data.len {
                if st.data[fi].stage == ReferralStage.Invited {
                    let tid = st.data[fi].id;
                    set_stage_by_id(st, tid, ReferralStage.SignedUp, reduced);
                    break;
                }
                fi += 1;
            }
        } else if st.scenario_step == 2 && elapsed >= t3 {
            st.scenario_step = 3;
            var fi2: i64 = 0;
            while fi2 < st.data.len {
                if st.data[fi2].stage == ReferralStage.SignedUp {
                    let tid = st.data[fi2].id;
                    set_stage_by_id(st, tid, ReferralStage.Earned, reduced);
                    break;
                }
                fi2 += 1;
            }
        }
        if st.scenario_step < 3 { ui.request_animation_frame(); }

        // Post-send simulated progression (2450ms -> SignedUp, +1700ms -> Earned, halved when reduced)
        var fu_idx: i64 = 0;
        while fu_idx < st.followups.len {
            let dt = now - st.followups[fu_idx].started_at;
            if st.followups[fu_idx].step == 0 && dt >= 2.45 * scale {
                st.followups[fu_idx].step = 1;
                let fid = st.followups[fu_idx].id;
                set_stage_by_id(st, fid, ReferralStage.SignedUp, reduced);
            } else if st.followups[fu_idx].step == 1 && dt >= 4.15 * scale {
                st.followups[fu_idx].step = 2;
                let fid = st.followups[fu_idx].id;
                set_stage_by_id(st, fid, ReferralStage.Earned, reduced);
            }
            if st.followups[fu_idx].step < 2 { ui.request_animation_frame(); }
            fu_idx += 1;
        }
    }

    // Settle simulated pending invite send (900ms) when not host-controlled
    if st.pending_send && !st.manual_invite {
        if now - st.send_started_at >= 0.90 {
            finish_invite(st, true, "", now, reduced, true);
        } else {
            ui.request_animation_frame();
        }
    } else if st.pending_send {
        ui.request_animation_frame();
    }

    // Copy & hint timers (always tick even under reduced motion!)
    if st.copy != CopyState.Ready && st.copy != CopyState.Writing {
        if now >= st.copy_until {
            st.copy_prev = st.copy;
            st.copy = CopyState.Ready;
            st.copy_clock.restart(reduced);
        } else {
            ui.request_animation_frame();
        }
    }
    if st.has_hint {
        if now >= st.hint_until {
            st.has_hint = false;
            st.hint_clock.restart(reduced);
        } else {
            ui.request_animation_frame();
        }
    }

    let prog_val, p_act = st.progress.value(reduced);
    let succ_val, s_act = st.success.value(reduced);
    let inv_age, inv_act = st.invited_counter.clock.time(COUNT_TIME, reduced);
    let sig_age, sig_act = st.signed_counter.clock.time(COUNT_TIME, reduced);
    let ern_age, ern_act = st.earned_counter.clock.time(COUNT_TIME, reduced);
    let copy_age, copy_act = st.copy_clock.time(LABEL_IN, reduced);
    let hint_age, hint_act = st.hint_clock.time(LABEL_IN, reduced);
    if p_act || s_act || inv_act || sig_act || ern_act || copy_act || hint_act {
        ui.request_animation_frame();
    }

    let reward_str = format_currency_compact(st.options.reward, st.options.currency, zh);
    let title_str = if zh {
        if st.options.title_zh.len > 0 { str(st.options.title_zh) } else { str("送 ", reward_str, "，得 ", reward_str) }
    } else {
        if st.options.title_en.len > 0 { str(st.options.title_en) } else { str("Give ", reward_str, ", get ", reward_str) }
    };
    let desc_str = if zh {
        if st.options.desc_zh.len > 0 { str(st.options.desc_zh) }
        else { str("好友首月减免 ", reward_str, "。每位好友订阅后，你也会获得 ", reward_str, " 抵扣额度。") }
    } else {
        if st.options.desc_en.len > 0 { str(st.options.desc_en) }
        else { str("Friends save ", reward_str, " on their first month. Get ", reward_str, " in credit for each friend who subscribes.") }
    };
    let share_msg: const u8[:] = if zh {
        if st.options.share_message_zh.len > 0 { st.options.share_message_zh } else { desc_str }
    } else {
        if st.options.share_message_en.len > 0 { st.options.share_message_en } else { desc_str }
    };

    // Copyable link field (dynamic scheme/code splitting)
    let copy_id = kui_ui::eid_hash("referral-copy");
    let copy_clicked = ui.was_clicked(copy_id);
    let copy_fb = kui::copy_feedback(ui, copy_id, st.options.link, copy_clicked);
    if copy_clicked {
        st.copy_prev = st.copy;
        if ui.clipboard_async {
            st.copy = CopyState.Writing;
        } else if copy_fb > 0 {
            st.copy = CopyState.Copied;
            st.copy_until = now + 1.7;
            set_u8_128(st.last_copied, st.options.link);
            st.copy_count += 1;
            set_u8_128(st.status_text, if zh { "已复制推荐链接" } else { "Referral link copied" });
        } else {
            st.copy = CopyState.Failed;
            st.copy_until = now + 1.7;
        }
        st.copy_clock.restart(reduced);
    } else if st.copy == CopyState.Writing && copy_fb != 0 {
        st.copy_prev = st.copy;
        if copy_fb > 0 {
            st.copy = CopyState.Copied;
            set_u8_128(st.last_copied, st.options.link);
            st.copy_count += 1;
        } else {
            st.copy = CopyState.Failed;
        }
        st.copy_until = now + 1.7;
        st.copy_clock.restart(reduced);
    }

    let copy_lbl = match st.copy {
        .Writing => kui::tr(ui, "Copying", "复制中"),
        .Copied => kui::tr(ui, "Copied", "已复制"),
        .Failed => kui::tr(ui, "Failed", "失败"),
        .Ready => kui::tr(ui, "Copy", "复制"),
    };
    let copy_glyph = match st.copy {
        .Copied => kui::Glyph.Check,
        .Failed => kui::Glyph.Alert,
        _ => kui::Glyph.Copy,
    };
    let copy_alpha = if copy_act { kui_ui::ease(copy_age / LABEL_IN) } else { 1.0 };
    let domain_prefix, code_part = split_display_link(st.options.link);

    let copy_btn = kui_ui::div(ui).id_u64(copy_id)
        .role(kgpui::Role.Button)
        .aria_label(copy_lbl)
        .tab_index(0)
        .h(36.0).w(85.0).rounded(rad)
        .bg(kgpui::transparent_black()).hover_bg(p.hover)
        .focus_ring(ring)
        .flex().items_center().justify_center().gap(5.0).cursor_pointer().flex_none()
        .child(
            if st.copy == CopyState.Writing {
                let sp_period: f32 = if reduced { 2.2 } else { 0.84 };
                kui::glyph_spinner(ui, 15.0, ((now as f32) / sp_period), p.secondary)
            } else {
                kui::glyph_icon(ui, copy_glyph, 15.0, p.secondary)
            }
        )
        .child(
            kui_ui::text_el(ui, copy_lbl).text_size(14.0).font_medium()
                .text_color(p.ink.opacity(copy_alpha)).whitespace_nowrap()
                .top(2.0 * (1.0 - copy_alpha))
        );

    let link_field = kui_ui::div(ui).flex_1().min_w(0.0).h(44.0).pl(16.0).pr(4.0).rounded(rad)
        .border_1().border_color(p.line).bg(p.panel.blend(p.ink.opacity(0.035)))
        .flex().items_center().justify_between().gap(4.0)
        .child(
            kui_ui::div(ui).flex().items_center().flex_1().min_w(0.0).overflow_hidden()
                .when(domain_prefix.len > 0) {
                    it.child(kui_ui::text_el(ui, domain_prefix).text_size(14.0).text_color(p.faint).whitespace_nowrap())
                }
                .child(kui_ui::text_el(ui, code_part).text_size(14.0).text_color(p.ink).whitespace_nowrap().truncate())
        )
        .child(copy_btn);

    let channels: ReferralShareChannel[3] = [ReferralShareChannel.X, ReferralShareChannel.LinkedIn, ReferralShareChannel.Email];
    var share_row = kui_ui::div(ui).flex().items_center().gap(8.0);
    if narrow { share_row = share_row.w_full(); } else { share_row = share_row.flex_none(); }
    for si in 0..3 {
        let sid = kui_ui::eid_hash(str("referral-share-", si));
        let share_aria = if si == 0 { kui::tr(ui, "Share on X", "分享到 X") }
            else if si == 1 { kui::tr(ui, "Share on LinkedIn", "分享到 LinkedIn") }
            else { kui::tr(ui, "Share by email", "通过邮件分享") };
        if ui.was_clicked(sid) {
            let url = referral_share_url(channels[si], st.options.link, share_msg);
            set_u8_256(st.last_share_url, url);
            st.share_count += 1;
            set_u8_128(st.hint_en, "Simulated, nothing was posted.");
            set_u8_128(st.hint_zh, "仅模拟分享，未发布内容。");
            st.has_hint = true;
            st.hint_until = now + 2.6;
            st.hint_clock.restart(reduced);
        }
        if ui.is_hovered(sid) {
            ui.has_tooltip = true;
            ui.tooltip_text.resize(0);
            ui.tooltip_text.append(share_aria);
            let sb = ui.bounds_of(sid);
            ui.tooltip_pos = kui_ui::point(sb.origin.x + sb.size.width * 0.5, sb.origin.y);
        }
        let icon_el = if si == 0 {
            paint_x_icon(ui, p.ink)
        } else if si == 1 {
            kui_ui::div(ui).w(14.0).h(14.0).rounded(1.0).bg(p.ink)
                .flex().items_center().justify_center()
                .child(kui_ui::text_el(ui, "in").text_size(10.0).font_bold().text_color(p.panel).whitespace_nowrap())
        } else {
            paint_envelope(ui, p.ink)
        };
        var sbtn = kui_ui::div(ui).id_u64(sid)
            .role(kgpui::Role.Button)
            .aria_label(share_aria)
            .tab_index(0)
            .h(44.0).rounded(rad)
            .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line)
            .focus_ring(ring)
            .flex().items_center().justify_center().cursor_pointer()
            .child(icon_el);
        if narrow { sbtn = sbtn.flex_1(); } else { sbtn = sbtn.w(44.0).flex_none(); }
        share_row = share_row.child(sbtn);
    }

    var link_bar = kui_ui::div(ui).w_full().flex().gap(8.0);
    if narrow { link_bar = link_bar.flex_col(); } else { link_bar = link_bar.items_center(); }
    link_bar = link_bar.child(link_field).child(share_row);

    // Email invite composer: chips INSIDE single h(44) horizontal scroll track
    st.editor.placeholder = if st.chips.len == 0 { kui::tr(ui, "Invite by email", "通过邮件邀请") } else { "" };
    st.editor.read_only = st.pending_send;
    let ed_focused = ui.is_focused(st.editor.id);

    // Handle Backspace on empty editor (remove last chip) and Tab commit before editor_input
    if ed_focused && !st.pending_send {
        if st.editor.value.len == 0 && st.chips.len > 0 && ui.key_pressed_named("Backspace") {
            st.chips.resize(st.chips.len - 1);
            st.has_draft_error = false;
        } else if st.editor.value.len > 0 && ui.key_pressed_named("Tab") {
            let _ = commit_draft(st);
        }
    }

    let ed_ev = kui::edit_input(st.editor, ui);
    if ed_ev == kui::EditEvent.Changed && !st.pending_send {
        let cur_val = kui::text_value(st.editor);
        let pasted = cur_val.len > st.draft_len + 1 && valid_email(cur_val);
        st.draft_len = cur_val.len;
        if cur_val.len > 0 && (pasted || has_separator(cur_val)) {
            let _ = commit_draft(st);
        }
    } else if ed_ev == kui::EditEvent.Submitted && !st.pending_send {
        if st.editor.value.len == 0 {
            if st.chips.len > 0 { let _ = begin_send(st, now); }
        } else {
            let _ = commit_draft(st);
        }
    }

    let send_id = kui_ui::eid_hash("referral-send");
    if ui.was_clicked(send_id) && !st.pending_send {
        let _ = begin_send(st, now);
    }

    // Chip removal handling
    var rm_idx: i64 = -1;
    var ci: i64 = 0;
    while ci < st.chips.len {
        let rmid = kui_ui::eid_hash(str("referral-rm-", ci));
        if ui.was_clicked(rmid) && !st.pending_send {
            rm_idx = ci;
            break;
        }
        ci += 1;
    }
    if rm_idx >= 0 {
        var k = rm_idx;
        while k + 1 < st.chips.len {
            st.chips[k] = st.chips[k + 1];
            k += 1;
        }
        st.chips.resize(st.chips.len - 1);
        st.has_draft_error = false;
        ui.set_focus(st.editor.id, false);
    }

    let track_border = if st.has_draft_error { p.danger }
        else if ed_focused { p.ink }
        else { p.line };

    var chip_track = kui_ui::div(ui).id("referral-chip-track")
        .flex_1().min_w(0.0).h(44.0).px_pad(6.0).rounded(rad)
        .bg(p.panel).border_1().border_color(track_border)
        .flex().items_center().gap(4.0).overflow_x_scroll();
    var cidx: i64 = 0;
    while cidx < st.chips.len {
        let rmid = kui_ui::eid_hash(str("referral-rm-", cidx));
        let rm_aria = if zh { str("移除 ", st.chips[cidx].addr) } else { str("Remove ", st.chips[cidx].addr) };
        chip_track = chip_track.child(
            kui_ui::div(ui).h(30.0).max_w(220.0).pl(8.0).pr(2.0).rounded(max(4.0, rad - 2.0)).bg(p.hover)
                .flex().items_center().gap(2.0).flex_none()
                .child(kui_ui::text_el(ui, st.chips[cidx].addr).text_size(12.5).text_color(p.ink).whitespace_nowrap().truncate())
                .child(
                    kui_ui::div(ui).id_u64(rmid).role(kgpui::Role.Button).aria_label(rm_aria).tab_index(0)
                        .w(28.0).h(28.0).rounded(4.0).hover_bg(p.line)
                        .flex().items_center().justify_center().cursor_pointer().flex_none()
                        .child(kui::glyph_icon(ui, kui::Glyph.Close, 12.0, p.secondary))
                )
        );
        cidx += 1;
    }
    let ed_min_w: f32 = if st.chips.len == 0 { 108.0 } else if st.editor.value.len == 0 { 46.0 } else { 108.0 };
    let ed_inner = kui_ui::div(ui).id_u64(st.editor.id)
        .role(kgpui::Role.TextInput)
        .aria_label(kui::tr(ui, "Invite by email", "通过邮件邀请"))
        .tab_index(0)
        .flex_1().min_w(ed_min_w).h(38.0).px_pad(6.0)
        .flex().items_center().cursor_text()
        .child(kui::input_line(ui, st.editor, st.editor.placeholder, 14.0, 20.0, p.ink, p.faint, p.accent.for_mode(kui::theme_global().mode).opacity(0.24)));
    chip_track = chip_track.child(ed_inner);

    let sp_period: f32 = if reduced { 2.2 } else { 0.84 };
    var send_btn = kui_ui::div(ui).id_u64(send_id)
        .role(kgpui::Role.Button)
        .aria_label(if st.pending_send { kui::tr(ui, "Sending", "发送中") } else { kui::tr(ui, "Send", "发送") })
        .tab_index(0).busy(st.pending_send)
        .h(44.0).w(84.0).rounded(rad)
        .bg(p.bright).hover_bg(kui::primary_hover(p, 0.12))
        .focus_ring(ring)
        .flex().items_center().justify_center().gap(4.0)
        .cursor(if st.pending_send { kgpui::CursorStyle.Arrow } else { kgpui::CursorStyle.PointingHand })
        .flex_none();
    if st.pending_send {
        send_btn = send_btn.child(kui::glyph_spinner(ui, 14.0, ((now as f32) / sp_period), p.inverse));
    }
    send_btn = send_btn.child(
        kui_ui::text_el(ui, if st.pending_send { kui::tr(ui, "Sending", "发送中") } else { kui::tr(ui, "Send", "发送") })
            .text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap()
    );

    let invite_row = kui_ui::div(ui).w_full().flex().items_center().gap(8.0)
        .child(chip_track)
        .child(send_btn);

    // Fixed-height hint/error slot preventing layout shift
    let hint_alpha = if hint_act { kui_ui::ease(hint_age / LABEL_IN) } else { 1.0 };
    var hint_slot = kui_ui::div(ui).w_full().mt(8.0).min_h(36.0).px_pad(4.0).flex().items_start();
    if st.has_draft_error {
        hint_slot = hint_slot.child(
            kui_ui::div(ui).flex().items_center().gap(5.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Alert, 13.0, p.danger))
                .child(kui_ui::text_el(ui, kui::tr(ui, st.draft_error_en, st.draft_error_zh)).text_size(12.5).text_color(p.danger))
        );
    } else {
        let hint_text: const u8[:] = if st.has_hint {
            kui::tr(ui, st.hint_en, st.hint_zh)
        } else {
            kui::tr(ui, "Press Enter after each address", "每个地址输入后按回车")
        };
        hint_slot = hint_slot.child(
            kui_ui::text_el(ui, hint_text).text_size(12.5).text_color(p.faint.opacity(hint_alpha))
                .top(2.0 * (1.0 - hint_alpha))
        );
    }

    // Rolling metrics row (Invited / Signed up / Earned)
    let invited_disp = round(counter_sample(st.invited_counter, inv_age)) as i64;
    let signed_disp = round(counter_sample(st.signed_counter, sig_age)) as i64;
    let earned_disp = round(counter_sample(st.earned_counter, ern_age)) as i64;
    let paid_n = count_paid(st);
    let earned_fmt = format_currency_compact(earned_disp, st.options.currency, zh);

    let metrics = kui_ui::div(ui).w_full().pt(16.0).border_t_1().border_color(p.line)
        .flex().items_center().gap(16.0)
        .child(
            kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Invited", "已邀请")).text_size(12.0).text_color(p.faint))
                .child(kui_ui::div(ui).h(22.0).flex().items_center()
                    .child(kui_ui::text_el(ui, str(invited_disp)).text_size(18.0).line_height(22.0).text_color(p.ink)))
        )
        .child(
            kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Signed up", "已注册")).text_size(12.0).text_color(p.faint))
                .child(kui_ui::div(ui).h(22.0).flex().items_center()
                    .child(kui_ui::text_el(ui, str(signed_disp)).text_size(18.0).line_height(22.0).text_color(p.ink)))
        )
        .child(
            kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Earned", "已赚取")).text_size(12.0).text_color(p.faint))
                .child(kui_ui::div(ui).h(22.0).flex().items_center()
                    .child(kui_ui::text_el(ui, earned_fmt).text_size(18.0).line_height(22.0).text_color(p.ink)))
        );

    // Milestone progress bar (goal capped at 12 segments, renders detail when unlocked)
    let goal = max(1, st.options.milestone.goal);
    let seg_count = min(goal, 12);
    let shown = min(paid_n, goal);
    let unlocked = paid_n >= goal;
    let rem = max(0, goal - paid_n);
    let rew_txt = kui::tr(ui, st.options.milestone.reward_en, st.options.milestone.reward_zh);
    let det_txt = kui::tr(ui, st.options.milestone.detail_en, st.options.milestone.detail_zh);
    let ms_text = if unlocked {
        if zh { str("已解锁", rew_txt) } else { str(rew_txt, " unlocked") }
    } else if zh {
        str("再有 ", rem, " 位付费推荐即可解锁", rew_txt)
    } else {
        str(rem, " more paid ", if rem == 1 { "referral" } else { "referrals" }, " to unlock ", rew_txt)
    };
    let ms_count = if zh { str(shown, " / ", goal) } else { str(shown, " of ", goal) };
    let seg_col = p.ink.blend(p.success.opacity(kui_ui::clamp01(succ_val)));

    let scaled_prog = (prog_val / goal) * seg_count;
    var track = kui_ui::div(ui).w_full().h(6.0)
        .role(kgpui::Role.ProgressIndicator)
        .aria_label(ms_text)
        .aria_value(ms_count)
        .flex().gap(4.0);
    for si in 0..seg_count {
        let frac = kui_ui::clamp01(scaled_prog - si);
        track = track.child(
            kui_ui::div(ui).flex_1().min_w(0.0).h(6.0).rounded(3.0).bg(p.ink.opacity(0.09)).overflow_hidden()
                .child(kui_ui::div(ui).w_pct(frac).h(6.0).rounded(3.0).bg(seg_col))
        );
    }

    var ms_left = kui_ui::div(ui).flex().items_center().gap(8.0).flex_1().min_w(0.0)
        .child(kui::glyph_icon(ui, if unlocked { kui::Glyph.Check } else { kui::Glyph.Bag }, 16.0, if unlocked { p.success } else { p.secondary }));
    if unlocked && det_txt.len > 0 {
        if narrow {
            ms_left = ms_left.child(
                kui_ui::div(ui).flex().flex_col().gap(1.0).min_w(0.0)
                    .child(kui_ui::text_el(ui, ms_text).text_size(13.5).text_color(p.ink))
                    .child(kui_ui::text_el(ui, det_txt).text_size(12.0).text_color(p.faint))
            );
        } else {
            ms_left = ms_left.child(
                kui_ui::div(ui).flex().items_center().gap(6.0).min_w(0.0).overflow_hidden()
                    .child(kui_ui::text_el(ui, ms_text).text_size(14.0).text_color(p.ink).whitespace_nowrap())
                    .child(kui_ui::text_el(ui, str("· ", det_txt)).text_size(14.0).text_color(p.faint).whitespace_nowrap().truncate())
            );
        }
    } else {
        ms_left = ms_left.child(kui_ui::text_el(ui, ms_text).text_size(14.0).text_color(if unlocked { p.ink } else { p.secondary }));
    }

    let ms_row = kui_ui::div(ui).w_full().min_h(if narrow { 42.0 } else { 22.0 })
        .flex().items_center().justify_between().gap(8.0)
        .child(ms_left)
        .child(kui_ui::text_el(ui, ms_count).text_size(13.0).text_color(p.faint).whitespace_nowrap());

    let milestone_sec = kui_ui::div(ui).w_full().mt(16.0).flex().flex_col().gap(8.0)
        .child(ms_row)
        .child(track);

    // Scrollable referral list (#referral-list, fixed h(182), empty state, UTF-8 safe initials)
    var list = kui_ui::div(ui).id("referral-list").role(kgpui::Role.List)
        .w_full().h(182.0).mt(14.0).overflow_y_scroll().flex().flex_col();
    if st.data.len == 0 {
        list = list.child(
            kui_ui::div(ui).w_full().h(182.0).flex().items_center().justify_center()
                .child(kui_ui::text_el(ui, kui::tr(ui, "No referrals yet", "暂无推荐记录")).text_size(13.5).text_color(p.faint))
        );
    } else {
        var ri: i64 = 0;
        while ri < st.data.len {
            let item = st.data[ri];
            var row_h = ROW_HEIGHT;
            var row_op: f32 = 1.0;
            if item.entering {
                let ea, eact = st.data[ri].enter_clock.time(0.24, reduced);
                if eact {
                    ui.request_animation_frame();
                    let t = kui_ui::ease(ea / 0.24);
                    row_h = ROW_HEIGHT * t;
                    row_op = t;
                } else {
                    st.data[ri].entering = false;
                }
            }
            var st_alpha: f32 = 1.0;
            if item.stage_changed {
                let sa, sact = st.data[ri].stage_clock.time(LABEL_IN, reduced);
                if sact {
                    ui.request_animation_frame();
                    st_alpha = kui_ui::ease(sa / LABEL_IN);
                } else {
                    st.data[ri].stage_changed = false;
                }
            }

            let name_txt: const u8[:] = if item.has_name { kui::tr(ui, item.name_en, item.name_zh) } else { item.email };
            let sub_left: const u8[:] = if item.has_name { item.email } else { kui::tr(ui, "Invited", "已邀请") };
            var sub_date: u8[>..] = [];
            if item.invited_at.len > 0 {
                let fmt_d = format_iso_date(item.invited_at, zh);
                sub_date.append(fmt_d);
            } else {
                sub_date.append(kui::tr(ui, item.date_en, item.date_zh));
            }

            var avatar = kui_ui::div(ui).w(28.0).h(28.0).rounded(14.0).flex_none()
                .flex().items_center().justify_center();
            if item.has_accent {
                avatar = avatar.bg_gradient(kui_ui::rgb(item.accent_a), kui_ui::rgb(item.accent_b), 2.35);
            } else {
                let inits = utf8_initials(name_txt);
                avatar = avatar.bg(p.stage)
                    .child(kui_ui::text_el(ui, inits).text_size(10.0).font_medium().text_color(p.ink).whitespace_nowrap());
            }

            let st_txt = match item.stage {
                .Invited => str(kui::tr(ui, "Invited", "已邀请")),
                .SignedUp => str(kui::tr(ui, "Signed up", "已注册")),
                .Earned => if zh { str("已赚取 ", reward_str) } else { str("Earned ", reward_str) },
            };
            let st_col = match item.stage {
                .Invited => p.faint,
                .SignedUp => p.secondary,
                .Earned => p.ink,
            };
            let st_icon = match item.stage {
                .Invited => paint_envelope(ui, p.faint),
                .SignedUp => kui::glyph_icon(ui, kui::Glyph.User, 14.0, p.secondary),
                .Earned => kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.success),
            };

            list = list.child(
                kui_ui::div(ui).role(kgpui::Role.ListItem)
                    .w_full().h(row_h).overflow_hidden().opacity(row_op)
                    .border_t_1().border_color(p.line)
                    .flex().items_center().gap(12.0)
                    .child(avatar)
                    .child(
                        kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(2.0)
                            .child(kui_ui::text_el(ui, name_txt).text_size(14.0).text_color(p.ink).truncate())
                            .child(kui_ui::text_el(ui, str(sub_left, " · ", sub_date)).text_size(12.0).text_color(p.faint).truncate())
                    )
                    .child(
                        kui_ui::div(ui).flex().items_center().gap(5.0).flex_none().opacity(st_alpha)
                            .child(st_icon)
                            .child(kui_ui::text_el(ui, st_txt).text_size(13.0).text_color(st_col).whitespace_nowrap())
                    )
            );
            ri += 1;
        }
    }

    // Hidden live status announcement
    let status_el = kui_ui::div(ui).id("referral-status").role(kgpui::Role.Status)
        .aria_label(st.status_text).w(0.0).h(0.0).overflow_hidden();

    kui_ui::div(ui).id_u64(card_eid)
        .w_full().max_w(560.0).p(if narrow { 20.0 } else { 24.0 }).rounded(rad)
        .bg(p.panel).border_1().border_color(p.line)
        .flex().flex_col()
        .child(kui_ui::text_el(ui, title_str).text_size(18.0).line_height(20.0).font_medium().text_color(p.ink))
        .child(kui_ui::div(ui).mt(4.0).max_w(430.0).min_h(42.0)
            .child(kui_ui::text_el(ui, desc_str).text_size(14.0).line_height(21.0).text_color(p.secondary)))
        .child(kui_ui::div(ui).mt(18.0).w_full().child(link_bar))
        .child(kui_ui::div(ui).mt(10.0).w_full().child(invite_row))
        .child(hint_slot)
        .child(metrics)
        .child(milestone_sec)
        .child(list)
        .child(status_el)
}

var preview_states: ReferralCard[24] = [ReferralCard {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let st .= preview_states[ui.preview_slot];
    let now = kui_ui::now_secs();
    if kui_ui::begin_demo(ui, "demo:referral_card:session") {
        reset_sample(st, now);
    }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rep_id = kui_ui::eid_hash("referral-replay");
    if ui.was_clicked(rep_id) { reset_sample(st, now); }

    let card = render(st, ui);
    let replay_btn = kui_ui::div(ui).id_u64(rep_id)
        .role(kgpui::Role.Button).aria_label(kui::tr(ui, "Replay", "重播")).tab_index(0)
        .h(32.0).px_pad(12.0).rounded(rad)
        .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line)
        .flex().items_center().gap(6.0).cursor_pointer().flex_none()
        .child(kui::glyph_icon(ui, kui::Glyph.Redo, 14.0, p.secondary))
        .child(kui_ui::text_el(ui, kui::tr(ui, "Replay", "重播")).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap());

    kui_ui::div(ui).w_full().flex().flex_col().items_center().gap(12.0).p(16.0).bg(p.stage).rounded(rad)
        .child(card)
        .child(replay_btn)
}
