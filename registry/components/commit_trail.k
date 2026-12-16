// CommitTrail — Git commit feed on a vertical blue trail with agent pixel marks,
// live "Committing" shimmer + upward rail spark, backtick-parsed file/branch ref chips
// with dark header hover tooltips, semantic change-kind pills, release tags, foldable
// S-curved PathBuilder merge wires, floating branch switcher popover, and expandable
// commit detail drawers (for both top-level and merged sub-commits) with real clipboard
// hash copy and 1.8s check/label expiry.
//
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of upstream KUI:
//   - registry/src/components/commit_trail.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1053-1061)

namespace kui_commit_trail;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import primitives.clipboard;
import components.pro_chrome;

// --- Layout, Timing, & Capacity Constants (1:1 with commit_trail.rs) ---

const ROW_H: f32 = 32.0;
const SUB_ROW_H: f32 = 24.0;
const MAIN_RAIL_X: f32 = 17.0;
const SUB_RAIL_X: f32 = 29.0;
const LOOP_SECS: f32 = 2.40;
const COPY_EXPIRE_SECS: f32 = 1.80;
const COPY_RAF_SECS: f32 = 1.85;
const TAU_F: f32 = 6.2831853;
const HALF_PI_F: f32 = 1.5707963;
const QUARTER_PI_F: f32 = 0.7853982;

const MAX_COMMITS: i64 = 24;
const MAX_SUB_COMMITS: i64 = 48;
const MAX_MERGED_PER_COMMIT: i64 = 12;
const MAX_BRANCHES: i64 = 16;
const MAX_REFS: i64 = 24;
const MAX_EXPANDED_MERGES: i64 = 24;
const MAX_TOKENS: i64 = 16;
const MAX_EVENTS: i64 = 16;

// --- SVG Artwork Constants (1:1 with commit_trail.rs L32-34) ---

const REF_FILE_SVG: const u8[:] = "<path d=\"M8 7L16 7M8 11L12 11M13 21.5V18C13 16.3431 14.3431 15 16 15H19.5M20 13.5V9C20 5.68629 18.3137 3 14 3H10C5.68629 3 4 5.68629 4 9V15C4 18.3137 5.68629 21 10 21H13.5\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
const REF_BRANCH_SVG: const u8[:] = "<path d=\"M7 19H13C16.5 19 19 17.5 19 13V10M5 7V17\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\"></path><circle cx=\"5\" cy=\"5\" r=\"2.2\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><circle cx=\"19\" cy=\"5\" r=\"2.2\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><circle cx=\"5\" cy=\"19\" r=\"2.2\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:commit_trail:slot0",  "demo:commit_trail:slot1",
    "demo:commit_trail:slot2",  "demo:commit_trail:slot3",
    "demo:commit_trail:slot4",  "demo:commit_trail:slot5",
    "demo:commit_trail:slot6",  "demo:commit_trail:slot7",
    "demo:commit_trail:slot8",  "demo:commit_trail:slot9",
    "demo:commit_trail:slot10", "demo:commit_trail:slot11",
    "demo:commit_trail:slot12", "demo:commit_trail:slot13",
    "demo:commit_trail:slot14", "demo:commit_trail:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in commit_trail.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn card_eid(base: u64) -> u64 { eid_key(base, "cmt-card") }
fn header_eid(base: u64) -> u64 { eid_key(base, "cmt-hdr") }
fn branch_btn_eid(base: u64) -> u64 { eid_key(base, "branch-btn") }
fn branch_btn_hov_eid(base: u64) -> u64 { eid_key(base, "branch-btn-hov") }
fn branch_btn_prs_eid(base: u64) -> u64 { eid_key(base, "branch-btn-prs") }
fn branch_lbl_swap_eid(base: u64) -> u64 { eid_key(base, "branch-lbl-swap") }
fn landed_cnt_eid(base: u64) -> u64 { eid_key(base, "landed-cnt") }
fn ref_tip_eid(base: u64) -> u64 { eid_key(base, "ref-tip") }
fn cmt_list_eid(base: u64) -> u64 { eid_key(base, "cmt-list") }
fn scroll_vp_eid(base: u64) -> u64 { eid_key(base, "scroll-vp") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "cmt-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "cmt-empty") }
fn branch_menu_phase_eid(base: u64) -> u64 { eid_key(base, "branch-menu") }
fn branch_popup_eid(base: u64) -> u64 { eid_key(base, "cmt-branch-popup") }

fn branch_opt_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("br-opt-", bi))
}

fn branch_opt_hov_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("br-opt-hov-", bi))
}

fn branch_opt_prs_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("br-opt-prs-", bi))
}

fn branch_chk_eid(base: u64, bi: i64) -> u64 {
    eid_key(base, str("br-chk-", bi))
}

fn cmt_row_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("cmt-row-", cid))
}

fn cmt_chk_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("cmt-chk-", cid))
}

fn cmt_shim_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("cmt-shim-", cid))
}

fn sub_row_eid(base: u64, scid: const u8[:]) -> u64 {
    eid_key(base, str("sub-cmt-", scid))
}

fn ref_chip_eid(base: u64, row_key: const u8[:], tok_idx: i64, name: const u8[:]) -> u64 {
    eid_key(base, str("ref-", row_key, "-", tok_idx, "-", name))
}

fn cmt_det_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("cmt-det-", cid))
}

fn cmt_det_phase_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("cmt-det-phase-", cid))
}

fn copy_hash_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("copy-hash-", cid))
}

fn copy_chk_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("copy-chk-", cid))
}

fn copy_lbl_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("copy-lbl-", cid))
}

fn det_files_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("det-files-", cid))
}

fn det_add_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("det-add-", cid))
}

fn det_rem_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("det-rem-", cid))
}

fn mrg_fold_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("mrg-fold-", cid))
}

fn mrg_fold_phase_eid(base: u64, cid: const u8[:]) -> u64 {
    eid_key(base, str("mrg-fold-phase-", cid))
}

// --- UTF-8 Safe Bounded Buffer, String, & Key Helpers ---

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

fn buf224(src: const u8[:]) -> u8[..224] {
    var out: u8[..224] = [];
    let n = utf8_clip(src, 224);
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

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let lim = hay.len - needle.len;
    var idx: i64 = 0;
    while idx <= lim {
        var matched = true;
        var j: i64 = 0;
        while j < needle.len {
            var ca = hay[idx + j];
            var cb = needle[j];
            if ca >= 'A' && ca <= 'Z' { ca += 32; }
            if cb >= 'A' && cb <= 'Z' { cb += 32; }
            if ca != cb {
                matched = false;
                break;
            }
            j += 1;
        }
        if matched { return true; }
        idx += 1;
    }
    false
}

fn contains_byte(hay: const u8[:], ch: u8) -> bool {
    var idx: i64 = 0;
    while idx < hay.len {
        if hay[idx] == ch { return true; }
        idx += 1;
    }
    false
}

fn find_byte_from(hay: const u8[:], start: i64, ch: u8) -> i64 {
    var idx = start;
    while idx < hay.len {
        if hay[idx] == ch { return idx; }
        idx += 1;
    }
    -1
}

fn short_hash_buf(src: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var pos: i64 = 0;
    var cnt: i64 = 0;
    while pos < src.len && cnt < 8 {
        let _, nxt = kui_ui::utf8_next(src, pos);
        if out.len + (nxt - pos) <= 16 {
            out.append(src[pos..nxt]);
        }
        pos = nxt;
        cnt += 1;
    }
    out
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn pt_in_bounds(b: kui_ui::Bounds, x: f32, y: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && x >= b.origin.x
        && x <= b.origin.x + b.size.width
        && y >= b.origin.y
        && y <= b.origin.y + b.size.height
}

fn key_is_escape(kn: const u8[:]) -> bool { kn == "Escape" || kn == "escape" }
fn key_is_return(kn: const u8[:]) -> bool { kn == "Return" || kn == "Enter" || kn == "return" || kn == "enter" }
fn key_is_space(kn: const u8[:]) -> bool { kn == "Space" || kn == " " || kn == "space" }
fn key_is_up(kn: const u8[:]) -> bool { kn == "Up" || kn == "ArrowUp" || kn == "up" }
fn key_is_down(kn: const u8[:]) -> bool { kn == "Down" || kn == "ArrowDown" || kn == "down" }

// --- Public Data Model & Builders (1:1 Rust Parity) ---

// Semantic commit change category rendered as a soft tinted pill before the timestamp.
enum CommitKind {
    None,
    Feat,
    Fix,
    Refactor,
    Test,
    Perf,
    Docs,
    Chore,
    Release,
    Merge,
}

fn kind_label(ui: const kui_ui::Ui&, k: CommitKind) -> const u8[:] {
    match k {
        Feat => kui::tr(ui, "Feature", "功能"),
        Fix => kui::tr(ui, "Fix", "修复"),
        Refactor => kui::tr(ui, "Refactor", "重构"),
        Test => kui::tr(ui, "Tests", "测试"),
        Perf => kui::tr(ui, "Perf", "性能"),
        Docs => kui::tr(ui, "Docs", "文档"),
        Chore => kui::tr(ui, "Chore", "杂项"),
        Release => kui::tr(ui, "Release", "发布"),
        Merge => kui::tr(ui, "Merge", "合并"),
        None => "",
    }
}

fn kind_color(k: CommitKind, dark: bool) -> kgpui::Hsla {
    match k {
        Feat => if dark { kui_ui::rgb(0x3ccb7f) } else { kui_ui::rgb(0x12a150) },
        Fix => if dark { kui_ui::rgb(0xffa04d) } else { kui_ui::rgb(0xe8730c) },
        Refactor => if dark { kui_ui::rgb(0xa78bfa) } else { kui_ui::rgb(0x7c4dff) },
        Test => if dark { kui_ui::rgb(0xe3b341) } else { kui_ui::rgb(0xb8860b) },
        Perf => if dark { kui_ui::rgb(0x2dd4bf) } else { kui_ui::rgb(0x0e9f8e) },
        Docs => if dark { kui_ui::rgb(0x5aa9ff) } else { kui_ui::rgb(0x0a84ff) },
        Chore => if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.58) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.52) },
        Release => if dark { kui_ui::rgb(0xf472b6) } else { kui_ui::rgb(0xe0388f) },
        Merge => if dark { kui_ui::rgb(0x9b9bff) } else { kui_ui::rgb(0x5b5bd6) },
        None => if dark { kgpui::hsla(0.0, 0.0, 1.0, 0.58) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.52) },
    }
}

// Commit author or co-author (person initials avatar or autonomous agent pixel mark / provider mark).
struct CommitAuthor {
    name: u8[..48] = [],
    agent: bool = false,
    has_color_hex: bool = false,
    color_hex: u32 = 0,
}

fn author_person(name: const u8[:]) -> CommitAuthor {
    CommitAuthor {
        name: buf48(name),
        agent: false,
        has_color_hex: false,
        color_hex: 0,
    }
}

fn person(name: const u8[:]) -> CommitAuthor {
    author_person(name)
}

fn author_agent(name: const u8[:]) -> CommitAuthor {
    CommitAuthor {
        name: buf48(name),
        agent: true,
        has_color_hex: false,
        color_hex: 0,
    }
}

fn agent(name: const u8[:]) -> CommitAuthor {
    author_agent(name)
}

fn with_color_hex(au: CommitAuthor, hex: u32) -> CommitAuthor {
    var out = au;
    out.has_color_hex = true;
    out.color_hex = hex;
    out
}

// Flat stored commit record (used for both top-level entries and merged sub-commits).
struct TrailCommitLeaf {
    id: u8[..48] = [],
    message: u8[..160] = [],
    has_message_zh: bool = false,
    message_zh: u8[..160] = [],
    author: CommitAuthor = CommitAuthor {},
    has_co_author: bool = false,
    co_author: CommitAuthor = CommitAuthor {},
    time: u8[..24] = [],
    has_full_date: bool = false,
    full_date: u8[..48] = [],
    has_tag: bool = false,
    tag: u8[..32] = [],
    has_kind: bool = false,
    kind: CommitKind = CommitKind.None,
    has_files: bool = false,
    files: u32 = 0,
    has_added: bool = false,
    added: u32 = 0,
    has_removed: bool = false,
    removed: u32 = 0,
    has_body: bool = false,
    body: u8[..224] = [],
    pending: bool = false,
    sub_start: i64 = 0,
    sub_count: i64 = 0,
}

// Public commit builder type (1:1 Rust `TrailCommit`), supporting optional `tag`,
// backtick-parsed `message` / `message_zh`, stats, body, pending flag, and merged commits.
struct TrailCommit {
    id: u8[..48] = [],
    message: u8[..160] = [],
    has_message_zh: bool = false,
    message_zh: u8[..160] = [],
    author: CommitAuthor = CommitAuthor {},
    has_co_author: bool = false,
    co_author: CommitAuthor = CommitAuthor {},
    time: u8[..24] = [],
    has_full_date: bool = false,
    full_date: u8[..48] = [],
    has_tag: bool = false,
    tag: u8[..32] = [],
    has_kind: bool = false,
    kind: CommitKind = CommitKind.None,
    has_files: bool = false,
    files: u32 = 0,
    has_added: bool = false,
    added: u32 = 0,
    has_removed: bool = false,
    removed: u32 = 0,
    has_body: bool = false,
    body: u8[..224] = [],
    commits: TrailCommitLeaf[..12] = [],
    pending: bool = false,
}

fn commit_to_leaf(cmt: const TrailCommit&) -> TrailCommitLeaf {
    TrailCommitLeaf {
        id: cmt.id,
        message: cmt.message,
        has_message_zh: cmt.has_message_zh,
        message_zh: cmt.message_zh,
        author: cmt.author,
        has_co_author: cmt.has_co_author,
        co_author: cmt.co_author,
        time: cmt.time,
        has_full_date: cmt.has_full_date,
        full_date: cmt.full_date,
        has_tag: cmt.has_tag,
        tag: cmt.tag,
        has_kind: cmt.has_kind,
        kind: cmt.kind,
        has_files: cmt.has_files,
        files: cmt.files,
        has_added: cmt.has_added,
        added: cmt.added,
        has_removed: cmt.has_removed,
        removed: cmt.removed,
        has_body: cmt.has_body,
        body: cmt.body,
        pending: cmt.pending,
        sub_start: 0,
        sub_count: 0,
    }
}

fn commit_new(
    cid: const u8[:],
    message: const u8[:],
    author: CommitAuthor,
) -> TrailCommit {
    TrailCommit {
        id: buf48(cid),
        message: buf160(message),
        has_message_zh: false,
        message_zh: [],
        author: author,
        has_co_author: false,
        co_author: CommitAuthor {},
        time: buf24("now"),
        has_full_date: false,
        full_date: [],
        has_tag: false,
        tag: [],
        has_kind: false,
        kind: CommitKind.None,
        has_files: false,
        files: 0,
        has_added: false,
        added: 0,
        has_removed: false,
        removed: 0,
        has_body: false,
        body: [],
        commits: [],
        pending: false,
    }
}

fn new(
    cid: const u8[:],
    message: const u8[:],
    author: CommitAuthor,
) -> TrailCommit {
    commit_new(cid, message, author)
}

fn with_message_zh(cmt: TrailCommit, zh: const u8[:]) -> TrailCommit {
    var out = cmt;
    out.has_message_zh = true;
    out.message_zh = buf160(zh);
    out
}

fn with_co_author(cmt: TrailCommit, co: CommitAuthor) -> TrailCommit {
    var out = cmt;
    out.has_co_author = true;
    out.co_author = co;
    out
}

fn with_time(cmt: TrailCommit, time: const u8[:]) -> TrailCommit {
    var out = cmt;
    out.time = buf24(time);
    out
}

fn with_full_date(cmt: TrailCommit, date: const u8[:]) -> TrailCommit {
    var out = cmt;
    out.has_full_date = true;
    out.full_date = buf48(date);
    out
}

fn with_tag(cmt: TrailCommit, tag: const u8[:]) -> TrailCommit {
    var out = cmt;
    out.has_tag = tag.len > 0;
    out.tag = buf32(tag);
    out
}

fn with_kind(cmt: TrailCommit, kind: CommitKind) -> TrailCommit {
    var out = cmt;
    out.has_kind = kind != CommitKind.None;
    out.kind = kind;
    out
}

fn with_stats(cmt: TrailCommit, files: u32, added: u32, removed: u32) -> TrailCommit {
    var out = cmt;
    out.has_files = true;
    out.files = files;
    out.has_added = true;
    out.added = added;
    out.has_removed = true;
    out.removed = removed;
    out
}

fn with_body(cmt: TrailCommit, body: const u8[:]) -> TrailCommit {
    var out = cmt;
    out.has_body = body.len > 0;
    out.body = buf224(body);
    out
}

fn with_merged_commits(cmt: TrailCommit, subs: const TrailCommit[:]) -> TrailCommit {
    var out = cmt;
    out.commits.resize(0);
    var idx: i64 = 0;
    while idx < subs.len && out.commits.len < MAX_MERGED_PER_COMMIT {
        out.commits.push(commit_to_leaf(subs[idx]));
        idx += 1;
    }
    out
}

fn with_pending(cmt: TrailCommit, pending: bool) -> TrailCommit {
    var out = cmt;
    out.pending = pending;
    out
}

fn leaf_display_message(ui: const kui_ui::Ui&, cmt: const TrailCommitLeaf&) -> const u8[:] {
    if cmt.has_message_zh && cmt.message_zh.len > 0 {
        return kui::tr(ui, cmt.message, cmt.message_zh);
    }
    cmt.message
}

// --- Backtick Message Parser (1:1 with commit_trail.rs L259-293) ---

enum MessageToken {
    Text { text: u8[..160] },
    RefChip { name: u8[..64], is_file: bool },
}

fn parse_message_tokens(msg: const u8[:]) -> MessageToken[..16] {
    var out: MessageToken[..16] = [];
    var pos: i64 = 0;
    while pos < msg.len && out.len < MAX_TOKENS {
        let open = find_byte_from(msg, pos, '`');
        if open < 0 {
            out.push(MessageToken.Text { text: buf160(msg[pos..msg.len]) });
            return out;
        }
        if open > pos {
            out.push(MessageToken.Text { text: buf160(msg[pos..open]) });
            if out.len >= MAX_TOKENS { return out; }
        }
        let close = find_byte_from(msg, open + 1, '`');
        if close >= 0 {
            let tok = msg[(open + 1)..close];
            if tok.len > 0 {
                let is_file = contains_byte(tok, '.');
                out.push(MessageToken.RefChip {
                    name: buf64(tok),
                    is_file: is_file,
                });
            }
            pos = close + 1;
        } else {
            out.push(MessageToken.Text { text: buf160(msg[open..msg.len]) });
            return out;
        }
    }
    out
}

// --- Typed Events (1:1 with commit_trail.rs L296-309) ---

enum CommitTrailEvent {
    BranchChanged { branch: u8[..64] },
    OpenCommitChanged { has_commit: bool, commit_id: u8[..48] },
    ToggleMerge { commit_id: u8[..48], expanded: bool },
    CopiedHash { hash: u8[..48] },
}

// --- Ref Tooltip Entry & Internal Key Records ---

struct CommitRefEntry {
    name: u8[..64] = [],
    detail: u8[..128] = [],
}

fn ref_entry(name: const u8[:], detail: const u8[:]) -> CommitRefEntry {
    CommitRefEntry {
        name: buf64(name),
        detail: buf128(detail),
    }
}

struct BranchName {
    name: u8[..64] = [],
}

struct CommitIdKey {
    id: u8[..48] = [],
}

fn id_set_contains(items: const CommitIdKey[:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) { return true; }
        idx += 1;
    }
    false
}

fn id_set_insert(items: CommitIdKey[..24]&, target: const u8[:]) {
    if id_set_contains(items, target) { return; }
    if items.len < MAX_EXPANDED_MERGES {
        items.push(CommitIdKey { id: buf48(target) });
    }
}

fn id_set_remove(items: CommitIdKey[..24]&, target: const u8[:]) {
    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos < 0 { return; }
    var shift = pos;
    while shift + 1 < items.len {
        items[shift] = items[shift + 1];
        shift += 1;
    }
    items.resize(items.len - 1);
}

fn lookup_ref_detail(refs: const CommitRefEntry[:], name: const u8[:]) -> const u8[:], bool {
    var idx: i64 = 0;
    while idx < refs.len {
        if bytes_eq(refs[idx].name, name) {
            return refs[idx].detail, true;
        }
        idx += 1;
    }
    return "", false;
}

// --- Default Presets (1:1 with commit_trail.rs L356-519) ---

fn default_main_commits() -> TrailCommit[..8] {
    let claude = author_agent("Claude");
    var out: TrailCommit[..8] = [];

    out.push(
        commit_new("f9c81a20", "Retry failed webhooks in `queue.ts`", claude)
            .with_message_zh("在 `queue.ts` 中重试失败的 Webhook")
            .with_pending(true),
    );

    out.push(
        commit_new("a41c7e2b", "Bump version in `package.json`", author_person("Mara Lind"))
            .with_message_zh("在 `package.json` 中升级版本号")
            .with_kind(CommitKind.Release)
            .with_time("26m")
            .with_full_date("Today, 14:34 UTC")
            .with_stats(2, 14, 4)
            .with_body("Prepare 3.1 release artifacts and update lockfile metadata."),
    );

    var inv_subs: TrailCommit[..4] = [];
    inv_subs.push(
        commit_new("d7a90c4e", "Render line items as a PDF table", claude)
            .with_message_zh("将账单明细渲染为 PDF 表格")
            .with_time("41m")
            .with_full_date("Today, 14:19 UTC")
            .with_stats(4, 286, 22),
    );
    inv_subs.push(
        commit_new("53f1b8a0", "Embed fonts in invoice exports", author_person("Tomás Reyes"))
            .with_message_zh("在发票导出文件中内嵌字体")
            .with_co_author(claude)
            .with_time("43m")
            .with_full_date("Today, 14:17 UTC")
            .with_stats(2, 94, 8),
    );
    inv_subs.push(
        commit_new("8c4e12d9", "Add the PDF route in `routes.ts`", claude)
            .with_message_zh("在 `routes.ts` 中新增 PDF 导出路由")
            .with_time("46m")
            .with_full_date("Today, 14:14 UTC")
            .with_stats(3, 68, 5),
    );
    out.push(
        commit_new("9be20f11", "Merge `invoice-pdf` into `main`", author_person("Tomás Reyes"))
            .with_message_zh("将 `invoice-pdf` 合并至 `main`")
            .with_time("38m")
            .with_full_date("Today, 14:22 UTC")
            .with_merged_commits(inv_subs),
    );

    out.push(
        commit_new("e02c6d97", "Fix rounding in `proration.ts`", author_person("Kai Brandt"))
            .with_message_zh("修复 `proration.ts` 中的按比例计费舍入误差")
            .with_co_author(claude)
            .with_kind(CommitKind.Fix)
            .with_time("44m")
            .with_full_date("Today, 14:16 UTC")
            .with_stats(2, 18, 9)
            .with_body("Switch mid-cycle seat proration to banker's rounding."),
    );

    var tax_subs: TrailCommit[..4] = [];
    tax_subs.push(
        commit_new("7a11e02c", "Sync EU VAT rate table", claude)
            .with_message_zh("同步欧盟增值税税率表")
            .with_kind(CommitKind.Feat)
            .with_time("51m")
            .with_stats(2, 112, 19),
    );
    tax_subs.push(
        commit_new("19c4b08e", "Add VAT regression tests", author_person("Yuki Sato"))
            .with_message_zh("新增增值税计算回归测试")
            .with_kind(CommitKind.Test)
            .with_time("55m")
            .with_stats(1, 64, 0),
    );
    out.push(
        commit_new("3b7d91f4", "Merge `tax-rates` into `main`", author_person("Yuki Sato"))
            .with_message_zh("将 `tax-rates` 合并至 `main`")
            .with_time("48m")
            .with_full_date("Today, 14:12 UTC")
            .with_merged_commits(tax_subs),
    );
    out
}

fn branch_commits_preset(branch: const u8[:]) -> TrailCommit[..8] {
    let claude = author_agent("Claude");
    if bytes_eq(branch, "invoice-pdf") {
        var out: TrailCommit[..8] = [];
        out.push(
            commit_new("d7a90c4e", "Render line items as a PDF table", claude)
                .with_message_zh("将账单明细渲染为 PDF 表格")
                .with_kind(CommitKind.Feat)
                .with_time("41m")
                .with_stats(4, 286, 22),
        );
        out.push(
            commit_new("53f1b8a0", "Embed fonts in invoice exports", author_person("Tomás Reyes"))
                .with_message_zh("在发票导出文件中内嵌字体")
                .with_co_author(claude)
                .with_kind(CommitKind.Perf)
                .with_time("43m")
                .with_stats(2, 94, 8),
        );
        out.push(
            commit_new("8c4e12d9", "Add the PDF route in `routes.ts`", claude)
                .with_message_zh("在 `routes.ts` 中新增 PDF 导出路由")
                .with_kind(CommitKind.Feat)
                .with_time("46m")
                .with_stats(3, 68, 5),
        );
        return out;
    }
    if bytes_eq(branch, "tax-rates") {
        var out: TrailCommit[..8] = [];
        out.push(
            commit_new("7a11e02c", "Sync EU VAT rate table", claude)
                .with_message_zh("同步欧盟增值税税率表")
                .with_kind(CommitKind.Feat)
                .with_time("51m")
                .with_stats(2, 112, 19),
        );
        out.push(
            commit_new("19c4b08e", "Add VAT regression tests", author_person("Yuki Sato"))
                .with_message_zh("新增增值税计算回归测试")
                .with_kind(CommitKind.Test)
                .with_time("55m")
                .with_stats(1, 64, 0),
        );
        return out;
    }
    default_main_commits()
}

fn default_refs() -> CommitRefEntry[..24] {
    var refs: CommitRefEntry[..24] = [];
    refs.push(ref_entry("queue.ts", "src/webhooks/queue.ts"));
    refs.push(ref_entry("package.json", "Workspace root manifest · v3.1.0"));
    refs.push(ref_entry("invoice-pdf", "3 commits · merged by Tomás Reyes"));
    refs.push(ref_entry("main", "Default production branch"));
    refs.push(ref_entry("routes.ts", "src/api/invoices/routes.ts"));
    refs.push(ref_entry("proration.ts", "src/billing/proration.ts"));
    refs.push(ref_entry("tax-rates", "2 commits · merged by Yuki Sato"));
    refs
}

// --- Primary Component State ---

struct CommitTrail {
    id_buf: u8[..48] = [],
    branches: BranchName[..16] = [],
    active_branch: u8[..64] = [],
    custom_commits: bool = false,
    top_commits: TrailCommitLeaf[..24] = [],
    sub_commits: TrailCommitLeaf[..48] = [],
    refs: CommitRefEntry[..24] = [],
    has_open_commit: bool = false,
    open_commit_id: u8[..48] = [],
    expanded_merges: CommitIdKey[..24] = [],
    branch_menu_open: bool = false,
    has_hovered_row: bool = false,
    hovered_row: u8[..48] = [],
    has_pressed_row: bool = false,
    pressed_row: u8[..48] = [],
    has_hovered_ref: bool = false,
    hovered_ref_name: u8[..64] = [],
    hovered_ref_detail: u8[..128] = [],
    hovered_ref_is_file: bool = false,
    has_copied_hash: bool = false,
    copied_hash: u8[..48] = [],
    copied_at: f64 = -100.0,
    copy_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    has_more: bool = true,
    has_max_height: bool = false,
    max_height: f32 = 0.0,
    started_at: f64 = -1.0,
    loading: bool = false,
    empty: bool = false,
    event_log: CommitTrailEvent[..16] = [],
}

fn unpack_commits_into(ct: CommitTrail&, commits: const TrailCommit[:]) {
    ct.top_commits.resize(0);
    ct.sub_commits.resize(0);
    var idx: i64 = 0;
    while idx < commits.len && ct.top_commits.len < MAX_COMMITS {
        var top = commit_to_leaf(commits[idx]);
        let start = ct.sub_commits.len;
        var si: i64 = 0;
        while si < commits[idx].commits.len && ct.sub_commits.len < MAX_SUB_COMMITS {
            ct.sub_commits.push(commits[idx].commits[si]);
            si += 1;
        }
        top.sub_start = start;
        top.sub_count = ct.sub_commits.len - start;
        ct.top_commits.push(top);
        idx += 1;
    }
}

fn new(id: const u8[:] = "commit-trail") -> CommitTrail {
    var ct = CommitTrail {
        id_buf: buf48(id),
        branches: [],
        active_branch: buf64("main"),
        custom_commits: false,
        top_commits: [],
        sub_commits: [],
        refs: default_refs(),
        has_open_commit: false,
        open_commit_id: [],
        expanded_merges: [],
        branch_menu_open: false,
        has_hovered_row: false,
        hovered_row: [],
        has_pressed_row: false,
        pressed_row: [],
        has_hovered_ref: false,
        hovered_ref_name: [],
        hovered_ref_detail: [],
        hovered_ref_is_file: false,
        has_copied_hash: false,
        copied_hash: [],
        copied_at: -100.0,
        copy_clock: kui_ui::phase_clock_new(),
        has_more: true,
        has_max_height: false,
        max_height: 0.0,
        started_at: kui_ui::now_secs(),
        loading: false,
        empty: false,
        event_log: [],
    };
    ct.branches.push(BranchName { name: buf64("main") });
    ct.branches.push(BranchName { name: buf64("invoice-pdf") });
    ct.branches.push(BranchName { name: buf64("tax-rates") });
    let def_commits = default_main_commits();
    unpack_commits_into(ct, def_commits);
    id_set_insert(ct.expanded_merges, "9be20f11");
    ct
}

// --- Builders (1:1 with commit_trail.rs L596-672) ---

fn with_commits(ct: CommitTrail, commits: const TrailCommit[:]) -> CommitTrail {
    var out = ct;
    unpack_commits_into(out, commits);
    out.custom_commits = true;
    out
}

fn with_branches(ct: CommitTrail, branches: const (const u8[:])[:]) -> CommitTrail {
    var out = ct;
    out.branches.resize(0);
    var idx: i64 = 0;
    while idx < branches.len && out.branches.len < MAX_BRANCHES {
        out.branches.push(BranchName { name: buf64(branches[idx]) });
        idx += 1;
    }
    if out.branches.len > 0 {
        out.active_branch = out.branches[0].name;
    }
    out
}

fn with_branch(ct: CommitTrail, branch: const u8[:]) -> CommitTrail {
    var out = ct;
    if !out.custom_commits {
        let preset = branch_commits_preset(branch);
        unpack_commits_into(out, preset);
    }
    out.active_branch = buf64(branch);
    out
}

fn with_open_commit(ct: CommitTrail, commit_id: const u8[:]) -> CommitTrail {
    var out = ct;
    if commit_id.len > 0 {
        out.has_open_commit = true;
        out.open_commit_id = buf48(commit_id);
    } else {
        out.has_open_commit = false;
        out.open_commit_id.resize(0);
    }
    out
}

fn with_expanded_merges(ct: CommitTrail, ids: const (const u8[:])[:]) -> CommitTrail {
    var out = ct;
    out.expanded_merges.resize(0);
    var idx: i64 = 0;
    while idx < ids.len {
        id_set_insert(out.expanded_merges, ids[idx]);
        idx += 1;
    }
    out
}

fn with_refs(ct: CommitTrail, refs: const CommitRefEntry[:]) -> CommitTrail {
    var out = ct;
    out.refs.resize(0);
    var idx: i64 = 0;
    while idx < refs.len && out.refs.len < MAX_REFS {
        out.refs.push(refs[idx]);
        idx += 1;
    }
    out
}

fn with_ref(ct: CommitTrail, name: const u8[:], detail: const u8[:]) -> CommitTrail {
    var out = ct;
    var idx: i64 = 0;
    while idx < out.refs.len {
        if bytes_eq(out.refs[idx].name, name) {
            out.refs[idx].detail = buf128(detail);
            return out;
        }
        idx += 1;
    }
    if out.refs.len < MAX_REFS {
        out.refs.push(ref_entry(name, detail));
    }
    out
}

fn with_has_more(ct: CommitTrail, has_more: bool) -> CommitTrail {
    var out = ct;
    out.has_more = has_more;
    out
}

fn with_max_height(ct: CommitTrail, max_height: f32) -> CommitTrail {
    var out = ct;
    out.has_max_height = max_height > 0.0;
    out.max_height = max_height;
    out
}

fn with_loading(ct: CommitTrail, loading: bool) -> CommitTrail {
    var out = ct;
    out.loading = loading;
    out
}

fn with_empty(ct: CommitTrail, empty: bool) -> CommitTrail {
    var out = ct;
    out.empty = empty;
    out
}

// --- Queries, Getters, Events, & Mutators (1:1 with commit_trail.rs L673-722) ---

fn id(ct: const CommitTrail&) -> const u8[:] {
    ct.id_buf
}

fn active_branch(ct: const CommitTrail&) -> const u8[:] {
    ct.active_branch
}

fn branch_count(ct: const CommitTrail&) -> i64 {
    ct.branches.len
}

fn commit_count(ct: const CommitTrail&) -> i64 {
    ct.top_commits.len
}

fn top_commit(ct: const CommitTrail&, idx: i64) -> const TrailCommitLeaf& {
    ct.top_commits[idx]
}

fn merged_count(ct: const CommitTrail&, top_idx: i64) -> i64 {
    if top_idx < 0 || top_idx >= ct.top_commits.len { return 0; }
    ct.top_commits[top_idx].sub_count
}

fn merged_commit(ct: const CommitTrail&, top_idx: i64, sub_idx: i64) -> const TrailCommitLeaf& {
    let base_sub = ct.top_commits[top_idx].sub_start;
    ct.sub_commits[base_sub + sub_idx]
}

fn open_commit_id(ct: const CommitTrail&) -> const u8[:], bool {
    return ct.open_commit_id, ct.has_open_commit;
}

fn is_merge_expanded(ct: const CommitTrail&, commit_id: const u8[:]) -> bool {
    id_set_contains(ct.expanded_merges, commit_id)
}

fn is_branch_menu_open(ct: const CommitTrail&) -> bool {
    ct.branch_menu_open
}

fn hovered_ref_info(ct: const CommitTrail&) -> const u8[:], const u8[:], bool, bool {
    return ct.hovered_ref_name, ct.hovered_ref_detail, ct.hovered_ref_is_file, ct.has_hovered_ref;
}

fn copied_hash_active(ct: const CommitTrail&, now: f64) -> const u8[:], bool {
    if !ct.has_copied_hash { return "", false; }
    let age = now - ct.copied_at;
    if age >= 0.0 && age < COPY_EXPIRE_SECS {
        return ct.copied_hash, true;
    }
    return "", false;
}

fn is_loading(ct: const CommitTrail&) -> bool { ct.loading }
fn is_empty(ct: const CommitTrail&) -> bool { ct.empty }

fn count_landed_slice(commits: const TrailCommitLeaf[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < commits.len {
        if !commits[idx].pending {
            total += 1 + commits[idx].sub_count;
        }
        idx += 1;
    }
    total
}

// Count all landed (`!pending`) commits, including commits brought in by merges.
fn landed_commit_count(ct: const CommitTrail&) -> i64 {
    count_landed_slice(ct.top_commits)
}

fn emit_event(ct: CommitTrail&, ev: CommitTrailEvent) {
    if ct.event_log.len < MAX_EVENTS {
        ct.event_log.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < ct.event_log.len {
            ct.event_log[idx - 1] = ct.event_log[idx];
            idx += 1;
        }
        ct.event_log[ct.event_log.len - 1] = ev;
    }
}

fn events(ct: const CommitTrail&) -> const CommitTrailEvent[:] {
    ct.event_log
}

fn clear_events(ct: CommitTrail&) {
    ct.event_log.resize(0);
}

fn drain_events(ct: CommitTrail&) -> CommitTrailEvent[..16] {
    let out = ct.event_log;
    ct.event_log.resize(0);
    out
}

fn select_branch(ct: CommitTrail&, branch: const u8[:]) {
    ct.active_branch = buf64(branch);
    ct.branch_menu_open = false;
    ct.has_open_commit = false;
    ct.open_commit_id.resize(0);
    if !ct.custom_commits {
        let preset = branch_commits_preset(branch);
        unpack_commits_into(ct, preset);
    }
    ct.emit_event(CommitTrailEvent.BranchChanged { branch: ct.active_branch });
}

fn activate_commit(ct: CommitTrail&, commit_id: const u8[:], is_merge: bool) {
    if is_merge {
        var expanded = false;
        if id_set_contains(ct.expanded_merges, commit_id) {
            id_set_remove(ct.expanded_merges, commit_id);
            expanded = false;
        } else {
            id_set_insert(ct.expanded_merges, commit_id);
            expanded = true;
        }
        ct.emit_event(CommitTrailEvent.ToggleMerge {
            commit_id: buf48(commit_id),
            expanded: expanded,
        });
    } else {
        if ct.has_open_commit && bytes_eq(ct.open_commit_id, commit_id) {
            ct.has_open_commit = false;
            ct.open_commit_id.resize(0);
        } else {
            ct.has_open_commit = true;
            ct.open_commit_id = buf48(commit_id);
        }
        ct.emit_event(CommitTrailEvent.OpenCommitChanged {
            has_commit: ct.has_open_commit,
            commit_id: ct.open_commit_id,
        });
    }
}

fn trigger_copy_hash(ct: CommitTrail&, ui: kui_ui::Ui&, hash: const u8[:], now: f64, rm: bool) {
    let _ = kui::clipboard_write(ui, hash);
    ct.has_copied_hash = true;
    ct.copied_hash = buf48(hash);
    ct.copied_at = now;
    ct.copy_clock.restart(rm);
    ct.emit_event(CommitTrailEvent.CopiedHash { hash: ct.copied_hash });
}

// --- Geometry, Shadow, Avatar, & Vector Canvas Helpers ---

fn trail_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// Sample the exact 43-point merge side S-curve wire (`commit_trail.rs` L313-354).
fn sample_merge_wire(x_main: f32, x_sub: f32, total_h: f32) -> kgpui::Point[..48] {
    var pts: kgpui::Point[..48] = [];
    let y0: f32 = -8.0;
    let y_in: f32 = 6.0;
    let y_out_start: f32 = max(total_h - 6.0, y_in + 2.0);
    let y_out_end: f32 = total_h + 8.0;

    var i: i64 = 0;
    while i <= 14 {
        let u = (i as f32) / 14.0;
        let inv = 1.0 - u;
        let px_x = inv * inv * inv * x_main
            + 3.0 * inv * inv * u * x_main
            + 3.0 * inv * u * u * x_sub
            + u * u * u * x_sub;
        let py_y = inv * inv * inv * y0
            + 3.0 * inv * inv * u * (y0 + 8.0)
            + 3.0 * inv * u * u * (y_in - 8.0)
            + u * u * u * y_in;
        pts.push(kui_ui::point(px_x, py_y));
        i += 1;
    }
    var j: i64 = 1;
    while j <= 14 {
        let u = (j as f32) / 14.0;
        pts.push(kui_ui::point(x_sub, y_in + (y_out_start - y_in) * u));
        j += 1;
    }
    var k: i64 = 1;
    while k <= 14 {
        let u = (k as f32) / 14.0;
        let inv = 1.0 - u;
        let px_x = inv * inv * inv * x_sub
            + 3.0 * inv * inv * u * x_sub
            + 3.0 * inv * u * u * x_main
            + u * u * u * x_main;
        let py_y = inv * inv * inv * y_out_start
            + 3.0 * inv * inv * u * (y_out_start + 8.0)
            + 3.0 * inv * u * u * (y_out_end - 8.0)
            + u * u * u * y_out_end;
        pts.push(kui_ui::point(px_x, py_y));
        k += 1;
    }
    pts
}

fn stroke_polyline_into(
    dl: kui_ui::DrawList&,
    pts: const kgpui::Point[:],
    stroke_w: f32,
    color: kgpui::Hsla,
    round_caps: bool,
) {
    if pts.len < 2 { return; }
    var pb = kui_ui::PathBuilder { .. };
    var idx: i64 = 0;
    while idx < pts.len {
        if idx == 0 {
            pb.move_to(pts[idx]);
        } else {
            pb.line_to(pts[idx]);
        }
        idx += 1;
    }
    pb.stroke_into(dl, stroke_w, color, round_caps);
}

fn paint_merge_wire_canvas(
    ui: kui_ui::Ui&,
    total_h: f32,
    accent: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let pts = sample_merge_wire(MAIN_RAIL_X, SUB_RAIL_X, total_h);
    stroke_polyline_into(dl, pts, 1.55, accent, true);
    kui_ui::canvas_el(ui, 40.0, max(16.0, total_h), dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

fn paint_pending_marker_canvas(
    ui: kui_ui::Ui&,
    spin_angle: f32,
    loop_phase: f32,
    show_spark: bool,
    accent: kgpui::Hsla,
    wash: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let cx: f32 = 8.0;
    let cy: f32 = 8.0;
    let r: f32 = 6.25;

    var track = kui_ui::PathBuilder { .. };
    var ti: i64 = 0;
    while ti <= 28 {
        let a = (ti / 28.0) * TAU_F;
        let pt = kui_ui::point(cx + cos(a) * r, cy + sin(a) * r);
        if ti == 0 { track.move_to(pt); } else { track.line_to(pt); }
        ti += 1;
    }
    track.stroke_into(dl, 1.55, wash, true);

    let sweep: f32 = TAU_F * 0.30;
    var arc = kui_ui::PathBuilder { .. };
    var ai: i64 = 0;
    while ai <= 12 {
        let a = spin_angle + (ai / 12.0) * sweep;
        let pt = kui_ui::point(cx + cos(a) * r, cy + sin(a) * r);
        if ai == 0 { arc.move_to(pt); } else { arc.line_to(pt); }
        ai += 1;
    }
    arc.stroke_into(dl, 1.65, accent, true);

    if show_spark && loop_phase >= 0.56 && loop_phase <= 0.92 {
        let rt = (loop_phase - 0.56) / 0.36;
        let rr = 6.25 + 4.5 * kui::pro_ease(rt);
        let alpha = (1.0 - rt) * 0.55;
        var ring = kui_ui::PathBuilder { .. };
        var ri: i64 = 0;
        while ri <= 20 {
            let a = (ri / 20.0) * TAU_F;
            let pt = kui_ui::point(cx + cos(a) * rr, cy + sin(a) * rr);
            if ri == 0 { ring.move_to(pt); } else { ring.line_to(pt); }
            ri += 1;
        }
        ring.stroke_into(dl, 1.35, accent.opacity(alpha), true);
    }

    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices).flex_none()
}

// Upward fading spark running along vertical rail below pending head (`commit_trail.rs` L1726-1770).
fn paint_pending_upward_spark_canvas(
    ui: kui_ui::Ui&,
    loop_phase: f32,
    accent: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let x = MAIN_RAIL_X;
    let y_bottom = ROW_H + 8.0;
    let y_top = ROW_H - 8.0;
    let segs: i64 = 16;
    let segs_f = segs as f32;
    let u_head = kui::pro_ease(kui_ui::clamp01(loop_phase / 0.62)) * segs_f;
    let tail: f32 = 7.0;

    var i: i64 = 0;
    while i < segs {
        let t0 = i / segs_f;
        let t1 = (i + 1) / segs_f;
        let pos = (i as f32) + 0.5;
        let behind = u_head - pos;
        if behind >= -0.8 && behind <= tail {
            var alpha: f32 = 0.0;
            if behind < 0.0 {
                alpha = kui_ui::clamp01(1.0 + behind / 0.8);
            } else {
                let f = kui_ui::clamp01(1.0 - behind / tail);
                alpha = f * f;
            }
            if alpha > 0.01 {
                var seg = kui_ui::PathBuilder { .. };
                seg.move_to(kui_ui::point(x, y_bottom + (y_top - y_bottom) * t0));
                seg.line_to(kui_ui::point(x, y_bottom + (y_top - y_bottom) * t1));
                seg.stroke_into(dl, 1.65, accent.opacity(alpha), true);
            }
        }
        i += 1;
    }

    kui_ui::canvas_el(ui, 36.0, ROW_H, dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

// 12-step quadratic fading continuation tail below oldest commit (`commit_trail.rs` L1771-1797).
fn paint_has_more_fade_canvas(
    ui: kui_ui::Ui&,
    accent: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let x = MAIN_RAIL_X;
    let y0 = ROW_H - 8.0;
    let y1 = ROW_H + 14.0;
    let steps: i64 = 12;
    let steps_f = steps as f32;

    var i: i64 = 0;
    while i < steps {
        let u0 = i / steps_f;
        let u1 = (i + 1) / steps_f;
        let fade = (1.0 - u0) * (1.0 - u0);
        var seg = kui_ui::PathBuilder { .. };
        seg.move_to(kui_ui::point(x, y0 + (y1 - y0) * u0));
        seg.line_to(kui_ui::point(x, y0 + (y1 - y0) * u1));
        seg.stroke_into(dl, 1.5, accent.opacity(fade), true);
        i += 1;
    }

    kui_ui::canvas_el(ui, 36.0, ROW_H, dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

// Resolve agent avatar seed from author name (`commit_trail.rs` L724-754).
// If author provides a custom `color_hex` and name doesn't match a built-in AI provider,
// passes `name` through so `agent_avatar` draws the tinted deterministic 3x3 pixel grid.
fn commit_agent_avatar_seed(name: const u8[:], has_color_hex: bool) -> const u8[:] {
    if contains_ci(name, "claude")
        || contains_ci(name, "opus")
        || contains_ci(name, "sonnet")
        || contains_ci(name, "haiku")
        || contains_ci(name, "anthropic")
    {
        return "claude";
    }
    if contains_ci(name, "gemini") { return "gemini"; }
    if contains_ci(name, "deepseek") { return "deepseek"; }
    if contains_ci(name, "mistral") || contains_ci(name, "codestral") { return "mistral"; }
    if contains_ci(name, "qwen") { return "qwen"; }
    if contains_ci(name, "llama") { return "llama"; }
    if contains_ci(name, "grok") { return "grok"; }
    if contains_ci(name, "gpt")
        || contains_ci(name, "openai")
        || contains_ci(name, "codex")
        || contains_ci(name, "coder")
    {
        return "gpt";
    }
    if has_color_hex && name.len > 0 { return name; }
    "claude"
}

fn render_author_inline(
    ui: kui_ui::Ui&,
    au: const CommitAuthor&,
    default_agent_c: kgpui::Hsla,
    text_c: kgpui::Hsla,
) -> kui_ui::El {
    let avatar = if au.agent {
        let tint = if au.has_color_hex { kui_ui::rgb(au.color_hex) } else { default_agent_c };
        let seed = commit_agent_avatar_seed(au.name, au.has_color_hex);
        kui::agent_avatar(ui, seed, 18.0, tint, false)
    } else {
        kui::pro_person_avatar(ui, au.name, 18.0, false, kui::ProPresence.Hidden)
    };
    kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(avatar)
        .child(
            kui_ui::text_el(ui, au.name)
                .text_size(12.0)
                .line_height(16.0)
                .text_color(text_c)
                .whitespace_nowrap(),
        )
}

fn build_rolling_count(
    ui: kui_ui::Ui&,
    eid: u64,
    val: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown_f, dy = kui::pro_rolling_value(ui, eid, val);
    let shown_i: i64 = floor(shown_f + 0.5) as i64;
    var txt_buf: u8[..48] = [];
    if prefix.len > 0 { txt_buf.append(prefix); }
    txt_buf.append(str(shown_i));
    if suffix.len > 0 { txt_buf.append(suffix); }
    var lbl = kui_ui::text_el(ui, txt_buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .line_height(16.0)
        .text_color(color)
        .whitespace_nowrap();
    if medium { lbl = lbl.font_medium(); }
    lbl
}

// --- Pre-Render Interaction, Hover Tooltip, & Keyboard Dispatch ---

fn any_commit_pending(commits: const TrailCommitLeaf[:]) -> bool {
    var idx: i64 = 0;
    while idx < commits.len {
        if commits[idx].pending { return true; }
        idx += 1;
    }
    false
}

fn scan_row_ref_tokens(
    ct: CommitTrail&,
    ui: const kui_ui::Ui&,
    base: u64,
    row_key: const u8[:],
    tokens: const MessageToken[:],
    interactive: bool,
) -> bool {
    var clicked_any = false;
    var t_idx: i64 = 0;
    while t_idx < tokens.len {
        match tokens[t_idx] {
            RefChip chip => {
                let reid = ref_chip_eid(base, row_key, t_idx, chip.name);
                if ui.is_hovered(reid) {
                    let detail, found = lookup_ref_detail(ct.refs, chip.name);
                    ct.has_hovered_ref = true;
                    ct.hovered_ref_name = chip.name;
                    if found {
                        ct.hovered_ref_detail = buf128(detail);
                    } else if chip.is_file {
                        ct.hovered_ref_detail = buf128(kui::tr(ui, "Source file", "源码文件"));
                    } else {
                        ct.hovered_ref_detail = buf128(kui::tr(ui, "Git branch", "Git 分支"));
                    }
                    ct.hovered_ref_is_file = chip.is_file;
                    ct.has_hovered_row = true;
                    ct.hovered_row = buf48(row_key);
                }
                if interactive && ui.control_pressed(reid) {
                    ct.has_pressed_row = true;
                    ct.pressed_row = buf48(row_key);
                }
                if interactive && ui.was_clicked(reid) {
                    clicked_any = true;
                }
            },
            Text _ => {},
        }
        t_idx += 1;
    }
    clicked_any
}

fn find_active_branch_idx(branches: const BranchName[:], active: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < branches.len {
        if bytes_eq(branches[idx].name, active) { return idx; }
        idx += 1;
    }
    0
}

fn collect_visible_row_eids(
    top_commits: const TrailCommitLeaf[:],
    sub_commits: const TrailCommitLeaf[:],
    expanded_merges: const CommitIdKey[:],
    base: u64,
) -> u64[..72] {
    var out: u64[..72] = [];
    var idx: i64 = 0;
    while idx < top_commits.len {
        let top .= top_commits[idx];
        if !top.pending && out.len < 72 {
            out.push(cmt_row_eid(base, top.id));
        }
        if top.sub_count > 0 && id_set_contains(expanded_merges, top.id) {
            var si: i64 = 0;
            while si < top.sub_count && out.len < 72 {
                let sidx = top.sub_start + si;
                if sidx >= 0 && sidx < sub_commits.len {
                    out.push(sub_row_eid(base, sub_commits[sidx].id));
                }
                si += 1;
            }
        }
        idx += 1;
    }
    out
}

fn find_focused_eid_index(eids: const u64[:], focused: u64) -> i64 {
    if focused == 0 { return -1; }
    var idx: i64 = 0;
    while idx < eids.len {
        if eids[idx] == focused { return idx; }
        idx += 1;
    }
    -1
}

fn handle_branch_menu_interactions(
    ct: CommitTrail&,
    ui: kui_ui::Ui&,
    base: u64,
    key_act: bool,
    esc_pressed: bool,
    up_pressed: bool,
    down_pressed: bool,
) -> bool {
    let br_btn = branch_btn_eid(base);
    let can_switch = ct.branches.len >= 2;

    if can_switch && (ui.was_clicked(br_btn) || (key_act && ui.is_focused(br_btn))) {
        ct.branch_menu_open = !ct.branch_menu_open;
        if ct.branch_menu_open && ct.branches.len > 0 {
            let act_i = find_active_branch_idx(ct.branches, ct.active_branch);
            ui.set_focus(branch_opt_eid(base, act_i), ui.focus_visible);
        }
        return true;
    }

    if !ct.branch_menu_open {
        return false;
    }

    // Escape closes branch popover and restores focus to trigger button
    if esc_pressed {
        ct.branch_menu_open = false;
        ui.set_focus(br_btn, true);
        return true;
    }

    // Up / Down arrow cycling through branch options
    if (up_pressed || down_pressed) && ct.branches.len > 0 {
        var cur: i64 = -1;
        var bi: i64 = 0;
        while bi < ct.branches.len {
            if ui.is_focused(branch_opt_eid(base, bi)) {
                cur = bi;
                break;
            }
            bi += 1;
        }
        if cur < 0 {
            cur = find_active_branch_idx(ct.branches, ct.active_branch);
        }
        let next_bi: i64 = if down_pressed {
            (cur + 1) % ct.branches.len
        } else {
            (cur + ct.branches.len - 1) % ct.branches.len
        };
        ui.set_focus(branch_opt_eid(base, next_bi), true);
        return true;
    }

    // Branch option click / keyboard activation
    var bi: i64 = 0;
    while bi < ct.branches.len {
        let opt_eid = branch_opt_eid(base, bi);
        if ui.was_clicked(opt_eid) || (key_act && ui.is_focused(opt_eid)) {
            let chosen = ct.branches[bi].name;
            ct.select_branch(chosen);
            ui.set_focus(br_btn, ui.focus_visible);
            return true;
        }
        bi += 1;
    }

    // Click-outside dismissal (pointer click outside both popup & trigger button)
    var outside_click = false;
    if ui.clicked_eid != 0 {
        if ui.clicked_eid != br_btn && ui.clicked_eid != branch_popup_eid(base) {
            outside_click = true;
        }
    } else {
        let pop_b = ui.bounds_of(branch_popup_eid(base));
        let btn_b = ui.bounds_of(br_btn);
        if pop_b.size.width > 0.5 {
            var mi: i64 = 0;
            while mi < ui.events.len {
                let mev = ui.events[mi];
                if mev.kind == kui_ui::UiEventKind.MouseDown {
                    if !pt_in_bounds(pop_b, mev.x, mev.y) && !pt_in_bounds(btn_b, mev.x, mev.y) {
                        outside_click = true;
                        break;
                    }
                }
                mi += 1;
            }
        }
    }
    if outside_click {
        ct.branch_menu_open = false;
        return true;
    }

    false
}

fn update_interactions(
    ct: CommitTrail&,
    ui: kui_ui::Ui&,
    base: u64,
    now: f64,
    rm: bool,
) {
    // Expire clipboard feedback after 1.8s
    if ct.has_copied_hash {
        let age = now - ct.copied_at;
        if age >= COPY_EXPIRE_SECS || age < 0.0 {
            ct.has_copied_hash = false;
            ct.copied_hash.resize(0);
        }
    }

    var key_act = false;
    var esc_pressed = false;
    var up_pressed = false;
    var down_pressed = false;
    var ki: i64 = 0;
    while ki < ui.events.len {
        let ev = ui.events[ki];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if key_is_return(kn) || key_is_space(kn) { key_act = true; }
            if key_is_escape(kn) { esc_pressed = true; }
            if key_is_up(kn) { up_pressed = true; }
            if key_is_down(kn) { down_pressed = true; }
        }
        ki += 1;
    }

    // 1. Branch switcher button & floating menu popover (works even when list is empty!)
    let menu_consumed = handle_branch_menu_interactions(
        ct, ui, base, key_act, esc_pressed, up_pressed, down_pressed,
    );
    if menu_consumed {
        return;
    }

    if ct.loading || ct.empty || ct.top_commits.len == 0 {
        ct.has_hovered_row = false;
        ct.hovered_row.resize(0);
        ct.has_pressed_row = false;
        ct.pressed_row.resize(0);
        ct.has_hovered_ref = false;
        ct.hovered_ref_name.resize(0);
        ct.hovered_ref_detail.resize(0);
        return;
    }

    // 2. Copy hash button inside currently open detail drawer (top-level or merged sub-commit)
    if ct.has_open_commit && ct.open_commit_id.len > 0 {
        let open_cid = ct.open_commit_id;
        let cp_eid = copy_hash_eid(base, open_cid);
        if ui.was_clicked(cp_eid) || (key_act && ui.is_focused(cp_eid)) {
            trigger_copy_hash(ct, ui, open_cid, now, rm);
            return;
        }
    }

    // 3. Scan hover, press, ref chip hover tooltips, and row activations
    ct.has_hovered_row = false;
    ct.hovered_row.resize(0);
    ct.has_pressed_row = false;
    ct.pressed_row.resize(0);
    ct.has_hovered_ref = false;
    ct.hovered_ref_name.resize(0);
    ct.hovered_ref_detail.resize(0);

    var activated = false;
    var idx: i64 = 0;
    while idx < ct.top_commits.len {
        let cmt = ct.top_commits[idx];
        let cid = cmt.id;
        let interactive = !cmt.pending;
        let is_merge = cmt.sub_count > 0;
        let r_eid = cmt_row_eid(base, cid);

        if ui.is_hovered(r_eid) {
            ct.has_hovered_row = true;
            ct.hovered_row = cid;
        }
        if interactive && ui.control_pressed(r_eid) {
            ct.has_pressed_row = true;
            ct.pressed_row = cid;
        }

        // Check ref chips inside this top-level commit message
        let msg_str = leaf_display_message(ui, cmt);
        let toks = parse_message_tokens(msg_str);
        let chip_clicked = scan_row_ref_tokens(ct, ui, base, cid, toks, interactive);

        if !activated && interactive {
            let row_hit = ui.was_clicked(r_eid) || chip_clicked || (key_act && ui.is_focused(r_eid));
            if row_hit {
                ct.activate_commit(cid, is_merge);
                activated = true;
            }
        }

        // Check merged sub-commits if this merge is expanded
        if is_merge && id_set_contains(ct.expanded_merges, cid) {
            var si: i64 = 0;
            while si < cmt.sub_count {
                let sidx = cmt.sub_start + si;
                if sidx >= 0 && sidx < ct.sub_commits.len {
                    let sub = ct.sub_commits[sidx];
                    let scid = sub.id;
                    let sr_eid = sub_row_eid(base, scid);

                    if ui.is_hovered(sr_eid) {
                        ct.has_hovered_row = true;
                        ct.hovered_row = scid;
                    }
                    if ui.control_pressed(sr_eid) {
                        ct.has_pressed_row = true;
                        ct.pressed_row = scid;
                    }

                    let sub_msg = leaf_display_message(ui, sub);
                    let sub_toks = parse_message_tokens(sub_msg);
                    let sub_chip_clicked = scan_row_ref_tokens(ct, ui, base, scid, sub_toks, true);

                    if !activated {
                        let sub_hit = ui.was_clicked(sr_eid)
                            || sub_chip_clicked
                            || (key_act && ui.is_focused(sr_eid));
                        if sub_hit {
                            ct.activate_commit(scid, false);
                            activated = true;
                        }
                    }
                }
                si += 1;
            }
        }

        idx += 1;
    }

    // 4. Escape dismisses open commit detail, or collapses a focused open merge
    if !activated && esc_pressed {
        if ct.has_open_commit {
            ct.has_open_commit = false;
            ct.open_commit_id.resize(0);
            ct.emit_event(CommitTrailEvent.OpenCommitChanged {
                has_commit: false,
                commit_id: [],
            });
            return;
        }
        var mi: i64 = 0;
        while mi < ct.top_commits.len {
            let mcid = ct.top_commits[mi].id;
            if ct.top_commits[mi].sub_count > 0
                && ui.is_focused(cmt_row_eid(base, mcid))
                && id_set_contains(ct.expanded_merges, mcid)
            {
                id_set_remove(ct.expanded_merges, mcid);
                ct.emit_event(CommitTrailEvent.ToggleMerge {
                    commit_id: mcid,
                    expanded: false,
                });
                return;
            }
            mi += 1;
        }
    }

    // 5. Up / Down arrow keyboard navigation across visible interactive commit rows
    if !activated && (up_pressed || down_pressed) {
        let vis_eids = collect_visible_row_eids(ct.top_commits, ct.sub_commits, ct.expanded_merges, base);
        if vis_eids.len > 0 {
            let cur = find_focused_eid_index(vis_eids, ui.focused_eid);
            let next_i: i64 = if cur < 0 {
                if down_pressed { 0 } else { vis_eids.len - 1 }
            } else if down_pressed {
                (cur + 1) % vis_eids.len
            } else {
                (cur + vis_eids.len - 1) % vis_eids.len
            };
            ui.set_focus(vis_eids[next_i], true);
        }
    }
}

// --- Message Token Renderer (libtcc -O2 safe slice loop) ---

fn render_message_tokens_slice(
    ui: kui_ui::Ui&,
    base: u64,
    row_key: const u8[:],
    tokens: const MessageToken[:],
    msg_color: kgpui::Hsla,
    is_sub: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let fs: f32 = if is_sub { 12.0 } else { 13.0 };
    let lh: f32 = if is_sub { 16.0 } else { 20.0 };
    let chip_fs: f32 = if is_sub { 10.5 } else { 11.0 };
    let chip_h: f32 = if is_sub { 17.0 } else { 19.0 };
    let chip_border = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.08)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.06)
    };

    var line = kui_ui::div(ui)
        .min_w_0()
        .flex_shrink(1.0)
        .overflow_hidden()
        .flex_row()
        .items_center()
        .gap(3.0);

    var t_idx: i64 = 0;
    while t_idx < tokens.len {
        match tokens[t_idx] {
            Text seg => {
                line = line.child(
                    kui_ui::text_el(ui, seg.text)
                        .text_size(fs)
                        .line_height(lh)
                        .text_color(msg_color)
                        .whitespace_nowrap(),
                );
            },
            RefChip chip => {
                let reid = ref_chip_eid(base, row_key, t_idx, chip.name);
                let is_hov = ui.is_hovered(reid);
                let icon_svg = if chip.is_file { REF_FILE_SVG } else { REF_BRANCH_SVG };
                line = line.child(
                    kui_ui::div(ui)
                        .id_u64(reid)
                        .h(chip_h)
                        .pl(4.0)
                        .pr(5.0)
                        .flex_none()
                        .rounded(5.0)
                        .bg(if is_hov { p.chip_hover } else { p.hover })
                        .hover_bg(p.chip_hover)
                        .border_1()
                        .border_color(chip_border)
                        .flex_row()
                        .items_center()
                        .gap(3.0)
                        .child(kui_ui::svg_el(ui, icon_svg, 11.0, 24.0, p.faint))
                        .child(
                            kui_ui::text_el(ui, chip.name)
                                .font_mono()
                                .text_size(chip_fs)
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        ),
                );
            },
        }
        t_idx += 1;
    }
    line
}

// --- Expandable Commit Detail Drawer (Top-Level & Merged Sub-Commits) ---

fn render_commit_detail(
    ui: kui_ui::Ui&,
    base: u64,
    ct: const CommitTrail&,
    commit: const TrailCommitLeaf&,
    nested: bool,
    has_rail_below: bool,
    rail_color: kgpui::Hsla,
    now: f64,
    copy_drawn: bool,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    let cid = commit.id;
    let is_open = ct.has_open_commit && bytes_eq(ct.open_commit_id, cid);
    let fold_amt = kui::pro_phase(ui, cmt_det_phase_eid(base, cid), is_open, 0.24, 0.20);
    if !is_open && fold_amt <= 0.003 {
        return kui_ui::div(ui), false;
    }

    let est_h: f32 = if commit.has_body && commit.body.len > 0 { 82.0 } else { 58.0 };
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let copied_id, copy_live = copied_hash_active(ct, now);
    let is_copied = copy_live && bytes_eq(copied_id, cid);

    let default_agent_c = if p.dark {
        kui_ui::rgba(0x4d8dffd9)
    } else {
        kui_ui::rgba(0x0060e2c7)
    };
    let green_c = if p.dark { kui_ui::rgb(0x3ccb7f) } else { kui_ui::rgb(0x12a150) };
    let red_c = if p.dark { kui_ui::rgb(0xff6b5f) } else { kui_ui::rgb(0xf04438) };

    // Line 1: author [with co-author] · full_date
    var line1 = kui_ui::div(ui)
        .w_full()
        .h(24.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(render_author_inline(ui, commit.author, default_agent_c, p.text));

    if commit.has_co_author {
        line1 = line1
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "with", "协同"))
                    .text_size(12.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            )
            .child(render_author_inline(ui, commit.co_author, default_agent_c, p.text));
    }

    let date_txt: const u8[:] = if commit.has_full_date && commit.full_date.len > 0 {
        commit.full_date
    } else {
        commit.time
    };
    line1 = line1
        .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint))
        .child(
            kui_ui::text_el(ui, date_txt)
                .min_w_0()
                .flex_shrink(1.0)
                .truncate()
                .text_size(12.0)
                .text_color(p.muted),
        );

    // Line 2: mono short hash + real clipboard Copy button (with 1.8s pro_check_draw / "Copied" swap) + files + +added / −removed
    let short_hash = short_hash_buf(cid);
    let cp_eid = copy_hash_eid(base, cid);

    var copy_btn = kui_ui::div(ui)
        .id_u64(cp_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Copy commit hash", "复制提交哈希"))
        .tab_index(0)
        .h(22.0)
        .min_w(22.0)
        .px_pad(if is_copied { 5.0 } else { 4.0 })
        .rounded(5.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(4.0)
        .cursor_pointer()
        .hover_bg(p.hover)
        .focus_ring(p.focus);

    if is_copied {
        copy_btn = copy_btn
            .child(kui::pro_check_draw(ui, copy_chk_eid(base, cid), copy_drawn, 12.5, false, green_c))
            .child(kui::pro_swap_label(
                ui,
                copy_lbl_eid(base, cid),
                kui::tr(ui, "Copied", "已复制"),
                11.0,
                green_c,
                true,
            ));
    } else {
        copy_btn = copy_btn.child(kui::pro_icon(ui, kui::ProIcon.Copy, 12.5, p.faint));
    }

    var line2 = kui_ui::div(ui)
        .w_full()
        .h(22.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(
            kui_ui::text_el(ui, short_hash)
                .font_mono()
                .text_size(12.0)
                .text_color(p.text)
                .whitespace_nowrap(),
        )
        .child(copy_btn);

    if commit.has_files {
        let files_suffix: const u8[:] = if is_zh {
            " 个文件"
        } else if commit.files == 1 {
            " file"
        } else {
            " files"
        };
        line2 = line2
            .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint))
            .child(build_rolling_count(
                ui,
                det_files_eid(base, cid),
                commit.files,
                "",
                files_suffix,
                12.0,
                false,
                p.muted,
            ));
    }

    if commit.has_added || commit.has_removed {
        let a_val: i64 = if commit.has_added { commit.added } else { 0 };
        let r_val: i64 = if commit.has_removed { commit.removed } else { 0 };
        line2 = line2.child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(5.0)
                .ml(2.0)
                .child(build_rolling_count(
                    ui,
                    det_add_eid(base, cid),
                    a_val,
                    "+",
                    "",
                    12.0,
                    true,
                    green_c,
                ))
                .child(build_rolling_count(
                    ui,
                    det_rem_eid(base, cid),
                    r_val,
                    "−",
                    "",
                    12.0,
                    true,
                    red_c,
                )),
        );
    }

    var det_box = kui_ui::div(ui)
        .w_full()
        .relative()
        .pl(if nested { 46.0 } else { 40.0 })
        .pr(10.0)
        .pt(2.0)
        .pb(9.0)
        .flex_col()
        .gap(2.0);

    // Continuous vertical rail inside expanded detail drawer when commits or tail follow
    if has_rail_below && !nested {
        det_box = det_box.child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .bottom(0.0)
                .left(MAIN_RAIL_X - 0.75)
                .w(1.5)
                .bg(rail_color),
        );
    }

    det_box = det_box.child(line1).child(line2);

    if commit.has_body && commit.body.len > 0 {
        det_box = det_box.child(
            kui_ui::div(ui)
                .mt(3.0)
                .w_full()
                .child(
                    kui_ui::text_el(ui, commit.body)
                        .text_size(12.0)
                        .line_height(18.0)
                        .text_color(p.text),
                ),
        );
    }

    return kui::pro_fold(ui, cmt_det_eid(base, cid), fold_amt, est_h, det_box), true;
}

// --- Merged Sub-Commits Builder (libtcc -O2 safe slice loop) ---

fn build_merge_sub_col(
    ui: kui_ui::Ui&,
    base: u64,
    ct: const CommitTrail&,
    parent_cid: const u8[:],
    subs: const TrailCommitLeaf[:],
    any_detail_open: bool,
    now: f64,
    copy_drawn: bool,
    rm: bool,
    accent: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    // Compute wire height dynamically from measured fold bounds or exact open-detail estimate
    var est_bh: f32 = 14.0 + subs.len * SUB_ROW_H;
    var sub_det_est: f32 = 0.0;
    var scan_i: i64 = 0;
    while scan_i < subs.len {
        let scid = subs[scan_i].id;
        let is_sopen = ct.has_open_commit && bytes_eq(ct.open_commit_id, scid);
        let det_st = ui.states.get(cmt_det_phase_eid(base, scid));
        if is_sopen || det_st != null {
            let det_meas = ui.bounds_of(cmt_det_eid(base, scid)).size.height;
            let raw_est: f32 = if subs[scan_i].has_body && subs[scan_i].body.len > 0 { 82.0 } else { 58.0 };
            if is_sopen {
                sub_det_est += if det_meas > 1.0 { det_meas } else { raw_est };
            }
        }
        scan_i += 1;
    }
    let measured_h = ui.bounds_of(mrg_fold_eid(base, parent_cid)).size.height;
    let wire_h: f32 = if measured_h > 1.0 && abs(measured_h - (est_bh + sub_det_est)) < 24.0 {
        measured_h
    } else {
        est_bh + sub_det_est
    };

    let wire = paint_merge_wire_canvas(ui, wire_h, accent);

    var container = kui_ui::div(ui)
        .w_full()
        .relative()
        .pt(2.0)
        .pb(12.0)
        .flex_col()
        .child(wire);

    var si: i64 = 0;
    while si < subs.len {
        let sub .= subs[si];
        let scid = sub.id;
        let sub_open = ct.has_open_commit && bytes_eq(ct.open_commit_id, scid);
        let sub_hov = ct.has_hovered_row && bytes_eq(ct.hovered_row, scid);
        let sub_pressed = ct.has_pressed_row && bytes_eq(ct.pressed_row, scid);
        let sub_dim = any_detail_open && !sub_open;
        let sub_msg_c = if sub_open { p.ink } else { p.muted };
        let sub_msg_str = leaf_display_message(ui, sub);
        let sub_toks = parse_message_tokens(sub_msg_str);
        let sub_tokens_el = render_message_tokens_slice(ui, base, scid, sub_toks, sub_msg_c, true, p);

        var trail_meta = kui_ui::div(ui)
            .pl(8.0)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(8.0);

        if sub.has_kind && sub.kind != CommitKind.None {
            let kc = kind_color(sub.kind, p.dark);
            trail_meta = trail_meta.child(
                kui_ui::div(ui)
                    .h(18.0)
                    .px_pad(6.0)
                    .flex_none()
                    .rounded(5.0)
                    .bg(kc.opacity(0.13))
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kind_label(ui, sub.kind))
                            .text_size(10.5)
                            .font_medium()
                            .text_color(kc)
                            .whitespace_nowrap(),
                    ),
            );
        }

        trail_meta = trail_meta.child(
            kui_ui::div(ui)
                .w(30.0)
                .flex_none()
                .flex_row()
                .justify_end()
                .child(
                    kui_ui::text_el(ui, sub.time)
                        .text_size(11.0)
                        .line_height(16.0)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                ),
        );

        let sub_row = kui_ui::div(ui)
            .id_u64(sub_row_eid(base, scid))
            .role(kgpui::Role.Button)
            .aria_label(str(sub_msg_str, " – ", sub.author.name))
            .tab_index(0)
            .expanded(sub_open)
            .w_full()
            .h(SUB_ROW_H)
            .pl(SUB_RAIL_X - 2.5)
            .pr(8.0)
            .rounded(5.0)
            .relative()
            .top(if sub_pressed && !rm { 0.5 } else { 0.0 })
            .flex_row()
            .items_center()
            .gap(14.0)
            .cursor_pointer()
            .bg(if sub_pressed {
                p.chip
            } else if sub_hov || sub_open {
                p.hover
            } else {
                kgpui::transparent_black()
            })
            .focus_ring(p.focus)
            .child(kui_ui::div(ui).size(5.0).flex_none().rounded_full().bg(accent))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .opacity(if sub_dim { 0.42 } else { 1.0 })
                    .flex_row()
                    .items_center()
                    .child(sub_tokens_el)
                    .child(kui_ui::div(ui).flex_1().min_w_0())
                    .child(trail_meta),
            );

        var sub_wrap = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .child(sub_row);

        let sub_det_el, show_sub_det = render_commit_detail(
            ui, base, ct, sub, true, false, accent, now, copy_drawn, p,
        );
        if show_sub_det {
            sub_wrap = sub_wrap.child(sub_det_el);
        }

        container = container.child(sub_wrap);
        si += 1;
    }

    container
}

// --- Header, Floating Branch Popover, Loading, & Empty Builders ---

fn build_header(
    ui: kui_ui::Ui&,
    base: u64,
    ct: const CommitTrail&,
    landed_count: i64,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let count_suffix: const u8[:] = if is_zh {
        " 次提交"
    } else if landed_count == 1 {
        " commit"
    } else {
        " commits"
    };

    let can_switch_branch = ct.branches.len >= 2;
    let menu_open = ct.branch_menu_open;
    let br_btn_id = branch_btn_eid(base);

    let branch_ctrl = if can_switch_branch {
        let hov_t = kui::pro_snappy(ui, branch_btn_hov_eid(base), ui.is_hovered(br_btn_id));
        let prs_t = kui::pro_snappy(ui, branch_btn_prs_eid(base), ui.control_pressed(br_btn_id));
        let rest_bg = if menu_open { p.chip } else { kgpui::transparent_black() };
        let bg_c = kui::pro_mix_color(rest_bg, p.hover, hov_t);
        let br_aria = buf128(str(kui::tr(ui, "Switch branch", "切换分支"), ": ", ct.active_branch));

        kui_ui::div(ui)
            .id_u64(br_btn_id)
            .role(kgpui::Role.Button)
            .aria_label(br_aria)
            .tab_index(0)
            .expanded(menu_open)
            .selected(menu_open)
            .ml(-4.0)
            .flex_none()
            .h(24.0)
            .px_pad(5.0)
            .rounded(6.0)
            .relative()
            .top(if rm { 0.0 } else { 0.5 * prs_t })
            .bg(bg_c)
            .flex_row()
            .items_center()
            .gap(4.0)
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui::pro_swap_label(
                ui,
                branch_lbl_swap_eid(base),
                ct.active_branch,
                13.0,
                p.strong,
                true,
            ))
            .child(kui::pro_icon(
                ui,
                if menu_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                12.0,
                p.faint,
            ))
    } else {
        kui_ui::text_el(ui, ct.active_branch)
            .text_size(13.0)
            .font_medium()
            .text_color(p.strong)
            .whitespace_nowrap()
    };

    var hdr = kui_ui::div(ui)
        .id_u64(header_eid(base))
        .w_full()
        .h(36.0)
        .px_pad(8.0)
        .relative()
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_row()
                .items_center()
                .child(branch_ctrl),
        );

    // Dark header hover tooltip pill when hovering any backtick ref chip!
    if ct.has_hovered_ref && ct.hovered_ref_name.len > 0 {
        let tip_bg = if p.dark { kui_ui::rgb(0x323236) } else { kui_ui::rgb(0x18181b) };
        let tip_svg = if ct.hovered_ref_is_file { REF_FILE_SVG } else { REF_BRANCH_SVG };
        hdr = hdr.child(
            kui_ui::div(ui)
                .id_u64(ref_tip_eid(base))
                .h(22.0)
                .min_w_0()
                .flex_shrink(1.0)
                .px_pad(7.0)
                .rounded(6.0)
                .bg(tip_bg)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui_ui::svg_el(ui, tip_svg, 11.0, 24.0, kgpui::hsla(0.0, 0.0, 1.0, 0.62)))
                .child(
                    kui_ui::text_el(ui, ct.hovered_ref_name)
                        .font_mono()
                        .text_size(11.0)
                        .font_medium()
                        .text_color(kui_ui::rgb(0xffffff))
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, ct.hovered_ref_detail)
                        .min_w_0()
                        .flex_shrink(1.0)
                        .truncate()
                        .max_w(170.0)
                        .text_size(11.0)
                        .text_color(kgpui::hsla(0.0, 0.0, 1.0, 0.65)),
                ),
        );
    }

    hdr.child(
        kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .child(build_rolling_count(
                ui,
                landed_cnt_eid(base),
                landed_count,
                "",
                count_suffix,
                12.0,
                false,
                p.muted,
            )),
    )
}

fn build_branch_menu_rows(
    ui: kui_ui::Ui&,
    base: u64,
    branches: const BranchName[:],
    active_br: const u8[:],
    rm: bool,
    accent: kgpui::Hsla,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var menu = kui_ui::div(ui)
        .id_u64(branch_popup_eid(base))
        .role(kgpui::Role.Menu)
        .aria_label(kui::tr(ui, "Branches", "分支列表"))
        .min_w(184.0)
        .p(4.0)
        .rounded(11.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_md()
        .flex_col()
        .gap(2.0);

    var bi: i64 = 0;
    while bi < branches.len {
        let br = branches[bi].name;
        let selected = bytes_eq(br, active_br);
        let opt_id = branch_opt_eid(base, bi);
        let hov_t = kui::pro_snappy(ui, branch_opt_hov_eid(base, bi), ui.is_hovered(opt_id));
        let prs_t = kui::pro_snappy(ui, branch_opt_prs_eid(base, bi), ui.control_pressed(opt_id));
        let rest_bg = if selected { p.select } else { kgpui::transparent_black() };
        let row_bg = kui::pro_mix_color(rest_bg, p.hover, hov_t);

        menu = menu.child(
            kui_ui::div(ui)
                .id_u64(opt_id)
                .role(kgpui::Role.Button)
                .aria_label(br)
                .selected(selected)
                .tab_index(0)
                .w_full()
                .h(30.0)
                .px_pad(8.0)
                .rounded(6.0)
                .relative()
                .top(if rm { 0.0 } else { 0.5 * prs_t })
                .bg(row_bg)
                .flex_row()
                .items_center()
                .gap(8.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, br)
                        .flex_1()
                        .min_w_0()
                        .truncate()
                        .text_size(13.0)
                        .text_color(p.ink),
                )
                .child(kui::pro_check_draw(
                    ui,
                    branch_chk_eid(base, bi),
                    selected,
                    13.0,
                    false,
                    accent,
                )),
        );
        bi += 1;
    }

    menu
}

fn build_loading_rows(ui: kui_ui::Ui&, base: u64, phase: f32) -> kui_ui::El {
    var skel = kui_ui::div(ui)
        .id_u64(loading_eid(base))
        .w_full()
        .pt(4.0)
        .pb(6.0)
        .flex_col()
        .gap(4.0);

    var i: i64 = 0;
    while i < 4 {
        let fi = i as f32;
        let row_phase = phase + fi * 0.1;
        skel = skel.child(
            kui_ui::div(ui)
                .w_full()
                .h(ROW_H)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, 16.0, 16.0, 8.0, row_phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, 170.0 + fi * 18.0, 12.0, 4.0, row_phase))
                .child(kui_ui::div(ui).flex_1().min_w_0())
                .child(kui::pro_skeleton_bar_shimmer(ui, 34.0, 11.0, 4.0, row_phase)),
        );
        i += 1;
    }
    skel
}

fn build_empty_content(ui: kui_ui::Ui&, base: u64, p: kui::ProPalette) -> kui_ui::El {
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
            kui_ui::text_el(ui, kui::tr(ui, "No commits yet", "暂无提交记录"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Commits by teammates and agents appear along this branch trail.",
                    "团队成员与智能体提交的记录将按时间呈现在此分支轨迹上。",
                ),
            )
                .max_w(320.0)
                .text_size(13.0)
                .line_height(19.0)
                .text_color(p.muted)
                .text_center(),
        )
}

// --- Commit List Builder (libtcc -O2 safe slice loops) ---

fn build_commits_list(
    ui: kui_ui::Ui&,
    base: u64,
    ct: const CommitTrail&,
    top_commits: const TrailCommitLeaf[:],
    sub_commits: const TrailCommitLeaf[:],
    now: f64,
    spin_angle: f32,
    loop_phase: f32,
    copy_drawn: bool,
    rm: bool,
    accent: kgpui::Hsla,
    wash: kgpui::Hsla,
    rail_line: kgpui::Hsla,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let any_detail_open = ct.has_open_commit;
    let n_commits = top_commits.len;

    var list_col = kui_ui::div(ui)
        .id_u64(cmt_list_eid(base))
        .role(kgpui::Role.List)
        .aria_label(str("Commits – ", ct.active_branch))
        .w_full()
        .pt(2.0)
        .flex_col();
    if ct.has_more {
        list_col = list_col.pb(14.0);
    }

    var idx: i64 = 0;
    while idx < n_commits {
        let cmt .= top_commits[idx];
        let cid = cmt.id;
        let is_merge = cmt.sub_count > 0;
        let merge_open = is_merge && id_set_contains(ct.expanded_merges, cid);
        let is_open = ct.has_open_commit && bytes_eq(ct.open_commit_id, cid);
        let has_prev = idx > 0;
        let has_next = idx + 1 < n_commits;
        let prev_merge_open = idx > 0
            && top_commits[idx - 1].sub_count > 0
            && id_set_contains(ct.expanded_merges, top_commits[idx - 1].id);
        let prev_landed = idx > 0 && !top_commits[idx - 1].pending;
        let cur_landed = !cmt.pending;
        let next_landed = idx + 1 < n_commits && !top_commits[idx + 1].pending;

        let top_seg_c = if prev_landed && cur_landed { accent } else { rail_line };
        let bot_seg_c = if cur_landed && next_landed { accent } else { rail_line };

        let is_hovered = ct.has_hovered_row && bytes_eq(ct.hovered_row, cid);
        let is_pressed = ct.has_pressed_row && bytes_eq(ct.pressed_row, cid);
        let dim_other = any_detail_open && !is_open && !cmt.pending;
        let interactive = !cmt.pending;

        // 1. Marker (spinning arc + arrival bloom for pending, tinted circle + pro_check_draw for landed)
        let marker_el = if cmt.pending {
            let show_spark = has_next && next_landed && !rm;
            paint_pending_marker_canvas(ui, spin_angle, loop_phase, show_spark, accent, wash)
        } else {
            kui_ui::div(ui)
                .size(16.0)
                .flex_none()
                .rounded_full()
                .bg(wash)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_check_draw(
                    ui,
                    cmt_chk_eid(base, cid),
                    true,
                    13.5,
                    false,
                    accent,
                ))
        };

        // 2. Message tokens + optional release tag + optional merge chevron
        let msg_color = if cmt.pending || is_open { p.ink } else { p.text };
        let msg_str = leaf_display_message(ui, cmt);
        let toks = parse_message_tokens(msg_str);
        let msg_el = render_message_tokens_slice(ui, base, cid, toks, msg_color, false, p);

        var content_row = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .opacity(if dim_other { 0.42 } else { 1.0 })
            .flex_row()
            .items_center()
            .child(msg_el);

        if cmt.has_tag && cmt.tag.len > 0 {
            content_row = content_row.child(
                kui_ui::div(ui)
                    .h(18.0)
                    .px_pad(6.0)
                    .ml(6.0)
                    .flex_none()
                    .rounded(5.0)
                    .bg(p.hover)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, cmt.tag)
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.text)
                            .whitespace_nowrap(),
                    ),
            );
        }

        if is_merge {
            content_row = content_row.child(
                kui_ui::div(ui)
                    .ml(4.0)
                    .flex_none()
                    .opacity(if is_hovered || merge_open { 0.85 } else { 0.0 })
                    .child(kui::pro_icon(
                        ui,
                        if merge_open { kui::ProIcon.ChevronDown } else { kui::ProIcon.ChevronRight },
                        12.0,
                        p.faint,
                    )),
            );
        }

        // Trailing spacer (replicates CSS `ml_auto`) + semantic kind pill + timestamp / shimmer
        content_row = content_row.child(kui_ui::div(ui).flex_1().min_w_0());

        var right_meta = kui_ui::div(ui)
            .pl(10.0)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(10.0);

        if cmt.has_kind && cmt.kind != CommitKind.None {
            let kc = kind_color(cmt.kind, p.dark);
            right_meta = right_meta.child(
                kui_ui::div(ui)
                    .h(20.0)
                    .px_pad(7.0)
                    .flex_none()
                    .rounded(6.0)
                    .bg(kc.opacity(0.13))
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kind_label(ui, cmt.kind))
                            .text_size(11.0)
                            .font_medium()
                            .text_color(kc)
                            .whitespace_nowrap(),
                    ),
            );
        }

        if cmt.pending {
            right_meta = right_meta.child(
                kui_ui::div(ui)
                    .flex_none()
                    .child(kui::pro_shimmer_text(
                        ui,
                        cmt_shim_eid(base, cid),
                        kui::tr(ui, "Committing", "正在提交"),
                        accent,
                        kui::pro_mix_color(accent, card_bg, 0.65),
                        12.0,
                        16.0,
                    )),
            );
        } else {
            right_meta = right_meta.child(
                kui_ui::div(ui)
                    .w(32.0)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, cmt.time)
                            .text_size(12.0)
                            .line_height(16.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    ),
            );
        }

        content_row = content_row.child(right_meta);

        // 3. Row container (pending rows are Role.ListItem with NO cursor_pointer & NO tab_index)
        var row = kui_ui::div(ui)
            .id_u64(cmt_row_eid(base, cid))
            .role(if interactive { kgpui::Role.Button } else { kgpui::Role.ListItem })
            .aria_label(str(msg_str, " – ", cmt.author.name))
            .w_full()
            .h(ROW_H)
            .px_pad(8.0)
            .rounded(6.0)
            .relative()
            .top(if interactive && is_pressed && !rm { 0.5 } else { 0.0 })
            .flex_row()
            .items_center()
            .bg(if interactive && is_pressed {
                p.chip
            } else if (interactive && is_hovered) || is_open {
                p.hover
            } else {
                kgpui::transparent_black()
            });

        if interactive {
            row = row
                .tab_index(0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .expanded(if is_merge { merge_open } else { is_open });
        }

        // Top rail segment (`top: 0..8`)
        if has_prev && !prev_merge_open {
            row = row.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(0.0)
                    .left(MAIN_RAIL_X - 0.75)
                    .w(1.5)
                    .h((ROW_H - 16.0) * 0.5)
                    .bg(top_seg_c),
            );
        }

        // Bottom rail segment (`bottom: 0..8`) + upward spark on pending head OR 12-step quadratic fade on `has_more`
        if has_next && !merge_open {
            row = row.child(
                kui_ui::div(ui)
                    .absolute()
                    .bottom(0.0)
                    .left(MAIN_RAIL_X - 0.75)
                    .w(1.5)
                    .h((ROW_H - 16.0) * 0.5)
                    .bg(bot_seg_c),
            );
            if cmt.pending && next_landed && !rm {
                row = row.child(paint_pending_upward_spark_canvas(ui, loop_phase, accent));
            }
        } else if !has_next && ct.has_more && !merge_open && cur_landed {
            row = row.child(paint_has_more_fade_canvas(ui, accent));
        }

        row = row
            .child(
                kui_ui::div(ui)
                    .w(18.0)
                    .h(16.0)
                    .mr(14.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(marker_el),
            )
            .child(content_row);

        var item_wrap = kui_ui::div(ui)
            .w_full()
            .relative()
            .flex_col()
            .child(row);

        // 4. Expandable commit detail drawer for non-merge landed commits (maintains vertical rail if `has_rail_below`)
        if !is_merge && !cmt.pending {
            let det_rail_c = if next_landed || ct.has_more { accent } else { rail_line };
            let det_el, show_det = render_commit_detail(
                ui,
                base,
                ct,
                cmt,
                false,
                has_next || ct.has_more,
                det_rail_c,
                now,
                copy_drawn,
                p,
            );
            if show_det {
                item_wrap = item_wrap.child(det_el);
            }
        }

        // 5. Foldable merge side S-curve & brought-in sub-commits (each clickable with full detail drawer!)
        if is_merge {
            let mrg_amt = kui::pro_phase(ui, mrg_fold_phase_eid(base, cid), merge_open, 0.24, 0.20);
            if merge_open || mrg_amt > 0.003 {
                let s_lo = cmt.sub_start;
                let s_hi = min(sub_commits.len, cmt.sub_start + cmt.sub_count);
                let subs_slice = sub_commits[s_lo..s_hi];
                let est_sub_h: f32 = subs_slice.len * SUB_ROW_H + 16.0;
                let sub_col = build_merge_sub_col(
                    ui,
                    base,
                    ct,
                    cid,
                    subs_slice,
                    any_detail_open,
                    now,
                    copy_drawn,
                    rm,
                    accent,
                    p,
                );
                item_wrap = item_wrap.child(kui::pro_fold(
                    ui,
                    mrg_fold_eid(base, cid),
                    mrg_amt,
                    est_sub_h,
                    sub_col,
                ));
            }
        }

        list_col = list_col.child(item_wrap);
        idx += 1;
    }

    list_col
}

// --- Main Render Entry Points ---

fn render(ct: CommitTrail&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    if ct.started_at < 0.0 || now < ct.started_at {
        ct.started_at = now;
    }
    let elapsed_secs = max(0.0, (now - ct.started_at) as f32);
    let base = kui_ui::eid_hash(if ct.id_buf.len > 0 { ct.id_buf } else { "commit-trail" });

    // Pre-render interaction handling (branch menu, copy hash + 1.8s expiry, ref chip tooltips, rows, keyboard)
    update_interactions(ct, ui, base, now, rm);

    let any_pending = !ct.empty && !ct.loading && any_commit_pending(ct.top_commits);
    let copy_age = now - ct.copied_at;
    let copy_active = ct.has_copied_hash && copy_age >= 0.0 && copy_age < COPY_RAF_SECS;
    if ((any_pending || ct.loading) && !rm) || copy_active {
        ui.request_animation_frame();
    }

    let copy_t, copy_moving = ct.copy_clock.time(0.26, rm);
    if copy_moving {
        ui.request_animation_frame();
    }
    let copy_drawn = rm || copy_t > 0.012;

    // Exact Rust palette tokens (`commit_trail.rs` L1123-1147)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let card_border = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.10)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.065)
    };
    let accent = if p.dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0190fe) };
    let wash = if p.dark { accent.opacity(0.18) } else { accent.opacity(0.12) };
    let rail_line = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.12)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.10)
    };

    let landed_count: i64 = if ct.empty { 0 } else { ct.landed_commit_count() };
    let header = build_header(ui, base, ct, landed_count, rm, p);

    var card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(440.0)
        .min_w_0()
        .relative()
        .pt(4.0)
        .px_pad(8.0)
        .pb(10.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(trail_card_shadow(p.dark))
        .flex_col()
        .child(header);

    if ct.loading {
        let phase: f32 = if rm { 0.5 } else { frac_f32(elapsed_secs * 0.9) };
        card = card.child(build_loading_rows(ui, base, phase));
    } else if ct.empty || ct.top_commits.len == 0 {
        card = card.child(build_empty_content(ui, base, p));
    } else {
        let spin_angle: f32 = if rm {
            -QUARTER_PI_F
        } else {
            frac_f32(elapsed_secs / 0.90) * TAU_F - HALF_PI_F
        };
        let loop_phase: f32 = if rm {
            0.0
        } else {
            frac_f32(elapsed_secs / LOOP_SECS)
        };

        let list_col = build_commits_list(
            ui,
            base,
            ct,
            ct.top_commits,
            ct.sub_commits,
            now,
            spin_angle,
            loop_phase,
            copy_drawn,
            rm,
            accent,
            wash,
            rail_line,
            card_bg,
            p,
        );

        if ct.has_max_height && ct.max_height > 0.0 {
            card = card.child(
                kui_ui::div(ui)
                    .id_u64(scroll_vp_eid(base))
                    .w_full()
                    .max_h(ct.max_height)
                    .overflow_y_scroll()
                    .child(list_col),
            );
        } else {
            card = card.child(list_col);
        }
    }

    // Floating branch switcher popover (`pro_phase` 0.20s enter / 0.15s leave + 5px settle + `.overlay()`)
    let pop_amt = kui::pro_phase(ui, branch_menu_phase_eid(base), ct.branch_menu_open, 0.20, 0.15);
    if (ct.branch_menu_open || pop_amt > 0.003) && ct.branches.len >= 2 {
        let menu_box = build_branch_menu_rows(
            ui,
            base,
            ct.branches,
            ct.active_branch,
            rm,
            accent,
            card_bg,
            p,
        );
        card = card.child(
            kui_ui::div(ui)
                .absolute()
                .top(38.0 + 5.0 * (1.0 - pop_amt))
                .left(12.0)
                .overlay()
                .opacity(pop_amt)
                .child(menu_box),
        );
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(card)
}

// Legacy argument-order compatibility overload (`render(ui, ct)`).
fn render(ui: kui_ui::Ui&, ct: CommitTrail&) -> kui_ui::El {
    render(ct, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: CommitTrail[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("commit-trail"); }
    buf48(str("commit-trail-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(CommitTrail {}); }
    let ct .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        ct = new(sid);
    }
    ct.render(ui)
}
