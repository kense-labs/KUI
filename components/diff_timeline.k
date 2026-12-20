// DiffTimeline — Pull-request edit-by-edit timeline with dual overlaid diff curves,
// per-file segmented diff bars, pointer scrubbing, keyboard stepping, and floating diff preview.
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of upstream KUI:
//   - registry/src/components/diff_timeline.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("diff-timeline", L1140-1150)

namespace kui_diff_timeline;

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

// --- Constants & Capacity Limits (1:1 with diff_timeline.rs L23-25) ---

const CHART_H: f32 = 156.0;
const SCALE_W: f32 = 40.0;
const FILE_ROW_H: f32 = 30.0;

const MAX_EDITS: i64 = 48;
const MAX_DIFF_LINES: i64 = 12;
const MAX_EVENTS: i64 = 24;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:diff_timeline:slot0",  "demo:diff_timeline:slot1",
    "demo:diff_timeline:slot2",  "demo:diff_timeline:slot3",
    "demo:diff_timeline:slot4",  "demo:diff_timeline:slot5",
    "demo:diff_timeline:slot6",  "demo:diff_timeline:slot7",
    "demo:diff_timeline:slot8",  "demo:diff_timeline:slot9",
    "demo:diff_timeline:slot10", "demo:diff_timeline:slot11",
    "demo:diff_timeline:slot12", "demo:diff_timeline:slot13",
    "demo:diff_timeline:slot14", "demo:diff_timeline:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in diff_timeline.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "diff-timeline" })
}

fn card_eid(base: u64) -> u64 { eid_key(base, "dt-card") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "dt-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "dt-empty") }
fn done_chk_eid(base: u64) -> u64 { eid_key(base, "dt-done-chk") }
fn tot_add_eid(base: u64) -> u64 { eid_key(base, "tot-add") }
fn tot_del_eid(base: u64) -> u64 { eid_key(base, "tot-del") }
fn tot_net_eid(base: u64) -> u64 { eid_key(base, "tot-net") }
fn scrub_a_eid(base: u64) -> u64 { eid_key(base, "dt-scrub-a") }
fn scrub_pill_eid(base: u64) -> u64 { eid_key(base, "dt-scrub-pill") }
fn diff_tip_eid(base: u64) -> u64 { eid_key(base, "diff-tip") }
fn diff_tip_card_eid(base: u64) -> u64 { eid_key(base, "diff-tip-card") }
fn chart_main_eid(base: u64) -> u64 { eid_key(base, "chart-main") }
fn chart_plot_eid(base: u64) -> u64 { eid_key(base, "chart-plot") }
fn file_wash_y_eid(base: u64) -> u64 { eid_key(base, "file-wash-y") }
fn fany_hov_eid(base: u64) -> u64 { eid_key(base, "fany-hov") }
fn files_scroll_eid(base: u64) -> u64 { eid_key(base, "files-scroll") }
fn replay_btn_eid(base: u64) -> u64 { eid_key(base, "replay-btn") }

fn fspot_eid(base: u64, fname: const u8[:]) -> u64 {
    eid_key(base, str("fspot-", fname))
}

fn fbar_eid(base: u64, fname: const u8[:]) -> u64 {
    eid_key(base, str("fbar-", fname))
}

fn fadd_eid(base: u64, fname: const u8[:]) -> u64 {
    eid_key(base, str("fadd-", fname))
}

fn fdel_eid(base: u64, fname: const u8[:]) -> u64 {
    eid_key(base, str("fdel-", fname))
}

fn frow_eid(base: u64, fname: const u8[:]) -> u64 {
    eid_key(base, str("frow-", fname))
}

fn epiece_eid(base: u64, fname: const u8[:], edit_idx: i64) -> u64 {
    eid_key(base, str("epiece-", fname, "-", edit_idx))
}

// --- UTF-8 Safe Bounded Buffer, String, & Key Helpers ---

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

fn ends_with_ci(src: const u8[:], suf: const u8[:]) -> bool {
    if src.len < suf.len { return false; }
    let off = src.len - suf.len;
    var idx: i64 = 0;
    while idx < suf.len {
        var ca = src[off + idx];
        var cb = suf[idx];
        if ca >= 'A' && ca <= 'Z' { ca += 32; }
        if cb >= 'A' && cb <= 'Z' { cb += 32; }
        if ca != cb { return false; }
        idx += 1;
    }
    true
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn pt_in_bounds(b: kui_ui::Bounds, x: f32, y: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && x >= b.origin.x
        && x <= b.origin.x + b.size.width
        && y >= b.origin.y
        && y <= b.origin.y + b.size.height
}

fn border_l_2(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.border_widths.left = 2.0;
    el
}

fn dt_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn key_is_left(kn: const u8[:]) -> bool { kn == "Left" || kn == "ArrowLeft" || kn == "left" || kn == "arrowleft" }
fn key_is_right(kn: const u8[:]) -> bool { kn == "Right" || kn == "ArrowRight" || kn == "right" || kn == "arrowright" }
fn key_is_home(kn: const u8[:]) -> bool { kn == "Home" || kn == "home" }
fn key_is_end(kn: const u8[:]) -> bool { kn == "End" || kn == "end" }
fn key_is_escape(kn: const u8[:]) -> bool { kn == "Escape" || kn == "escape" }
fn key_is_return(kn: const u8[:]) -> bool { kn == "Return" || kn == "Enter" || kn == "return" || kn == "enter" }
fn key_is_space(kn: const u8[:]) -> bool { kn == "Space" || kn == " " || kn == "space" }

// --- Public Data Model & Builders (1:1 Rust Parity) ---

// Kind of a single line inside a `DiffSnippetLine`.
enum DiffLineKind {
    Context,
    Add,
    Remove,
}

// One line in an edit's monospace diff preview card.
struct DiffSnippetLine {
    kind: DiffLineKind = DiffLineKind.Context,
    code: u8[..128] = [],
}

fn snippet_line(kind: DiffLineKind, code: const u8[:]) -> DiffSnippetLine {
    DiffSnippetLine {
        kind: kind,
        code: buf128(code),
    }
}

fn snippet_context(code: const u8[:]) -> DiffSnippetLine {
    snippet_line(DiffLineKind.Context, code)
}

fn snippet_add(code: const u8[:]) -> DiffSnippetLine {
    snippet_line(DiffLineKind.Add, code)
}

fn snippet_remove(code: const u8[:]) -> DiffSnippetLine {
    snippet_line(DiffLineKind.Remove, code)
}

// Rust-named aliases (`DiffSnippetLine::context`, `::add`, `::remove`).
fn context(code: const u8[:]) -> DiffSnippetLine { snippet_context(code) }
fn add(code: const u8[:]) -> DiffSnippetLine { snippet_add(code) }
fn remove(code: const u8[:]) -> DiffSnippetLine { snippet_remove(code) }

// One atomic file edit performed by the agent at `at_secs` into the run.
struct DiffEdit {
    at_secs: i64 = 0,
    file: u8[..96] = [],
    added: i64 = 0,
    removed: i64 = 0,
    has_note: bool = false,
    note: u8[..128] = [],
    has_note_zh: bool = false,
    note_zh: u8[..128] = [],
    diff: DiffSnippetLine[..12] = [],
}

// Create a `DiffEdit` at `at_secs` for `file` with `added` and `removed` line counts.
fn edit_new(at_secs: i64, file: const u8[:], added: i64, removed: i64) -> DiffEdit {
    DiffEdit {
        at_secs: max(0, at_secs),
        file: buf96(file),
        added: max(0, added),
        removed: max(0, removed),
        has_note: false,
        note: [],
        has_note_zh: false,
        note_zh: [],
        diff: [],
    }
}

// Overloaded constructor matching Rust `DiffEdit::new`.
fn new(at_secs: i64, file: const u8[:], added: i64, removed: i64) -> DiffEdit {
    edit_new(at_secs, file, added, removed)
}

// Attach a short human-readable note to this edit.
fn with_note(ed: DiffEdit, note: const u8[:]) -> DiffEdit {
    var out = ed;
    out.has_note = note.len > 0;
    out.note = buf128(note);
    out
}

// Attach a localized Chinese note.
fn with_note_zh(ed: DiffEdit, zh: const u8[:]) -> DiffEdit {
    var out = ed;
    out.has_note_zh = zh.len > 0;
    out.note_zh = buf128(zh);
    out
}

// Attach monospace diff lines previewed on hover or keyboard focus.
fn with_diff(ed: DiffEdit, lines: const DiffSnippetLine[:]) -> DiffEdit {
    var out = ed;
    out.diff.resize(0);
    var idx: i64 = 0;
    while idx < lines.len && out.diff.len < MAX_DIFF_LINES {
        out.diff.push(lines[idx]);
        idx += 1;
    }
    out
}

// Append one diff snippet line to an edit.
fn push_diff(ed: DiffEdit, line: DiffSnippetLine) -> DiffEdit {
    var out = ed;
    if out.diff.len < MAX_DIFF_LINES {
        out.diff.push(line);
    }
    out
}

// Agent identity shown in the `DiffTimeline` header.
struct DiffTimelineAgent {
    id: u8[..48] = [],
    name: u8[..64] = [],
}

fn agent_new(id: const u8[:], name: const u8[:]) -> DiffTimelineAgent {
    DiffTimelineAgent {
        id: buf48(id),
        name: buf64(name),
    }
}

// Overloaded constructor matching Rust `DiffTimelineAgent::new`.
fn new(id: const u8[:], name: const u8[:]) -> DiffTimelineAgent {
    agent_new(id, name)
}

// Typed events emitted by `DiffTimeline` (1:1 Rust `DiffTimelineEvent`).
enum DiffTimelineEvent {
    InspectEdit { has_index: bool, index: i64 },
    ReplayStarted,
}

// Aggregated per-file row (`first-touched` order).
struct AggregatedFileRow {
    file: u8[..96] = [],
    added: i64 = 0,
    removed: i64 = 0,
    edit_indices: i64[..48] = [],
}

struct SeriesPt {
    t: f32 = 0.0,
    v: f32 = 0.0,
}

// --- Pure Helper Functions (1:1 Rust Parity) ---

// Aggregate visible edits (`at_secs <= elapsed_secs`) into ordered per-file rows (first-touched order).
fn aggregate_visible_files(edits: const DiffEdit[:], elapsed_secs: f32) -> AggregatedFileRow[>..] {
    var rows: AggregatedFileRow[>..] = [];
    var idx: i64 = 0;
    while idx < edits.len {
        let ed = edits[idx];
        if ed.at_secs <= elapsed_secs + 0.001 {
            var found: i64 = -1;
            var ri: i64 = 0;
            while ri < rows.len {
                if bytes_eq(rows[ri].file, ed.file) {
                    found = ri;
                    break;
                }
                ri += 1;
            }
            if found >= 0 {
                rows[found].added += ed.added;
                rows[found].removed += ed.removed;
                if rows[found].edit_indices.len < MAX_EDITS {
                    rows[found].edit_indices.push(idx);
                }
            } else {
                var eidx: i64[..48] = [];
                eidx.push(idx);
                rows.push(AggregatedFileRow {
                    file: ed.file,
                    added: ed.added,
                    removed: ed.removed,
                    edit_indices: eidx,
                });
            }
        }
        idx += 1;
    }
    rows
}

// Compute a clean ceiling (`50`, `100`, `200`, `400`, etc.) for the Y-axis from ALL edits so the scale never jumps.
fn compute_y_scale_max(edits: const DiffEdit[:]) -> i64 {
    var total_add: i64 = 0;
    var total_del: i64 = 0;
    var idx: i64 = 0;
    while idx < edits.len {
        total_add += edits[idx].added;
        total_del += edits[idx].removed;
        idx += 1;
    }
    var peak = max(total_add, total_del);
    if peak < 20 { peak = 20; }
    if peak <= 50 { return 50; }
    if peak <= 100 { return 100; }
    if peak <= 200 { return 200; }
    if peak <= 400 { return 400; }
    ((peak + 199) / 200) * 200
}

// Compute peak per-file total churn (`added + removed`) across ALL edits regardless of elapsed time.
fn compute_max_file_churn(edits: const DiffEdit[:]) -> i64 {
    var files: u8[..96][>..] = [];
    var churns: i64[>..] = [];
    var idx: i64 = 0;
    while idx < edits.len {
        let ed = edits[idx];
        var found: i64 = -1;
        var fi: i64 = 0;
        while fi < files.len {
            if bytes_eq(files[fi], ed.file) {
                found = fi;
                break;
            }
            fi += 1;
        }
        let delta = ed.added + ed.removed;
        if found >= 0 {
            churns[found] += delta;
        } else {
            files.push(ed.file);
            churns.push(delta);
        }
        idx += 1;
    }
    var best: i64 = 1;
    var ci: i64 = 0;
    while ci < churns.len {
        if churns[ci] > best { best = churns[ci]; }
        ci += 1;
    }
    best
}

fn split_dir_and_file(path: const u8[:]) -> const u8[:], const u8[:] {
    var slash: i64 = -1;
    var idx: i64 = 0;
    while idx < path.len {
        if path[idx] == '/' { slash = idx; }
        idx += 1;
    }
    if slash >= 0 {
        return path[0..(slash + 1)], path[(slash + 1)..path.len];
    }
    return "", path;
}

fn format_mm_ss(secs: i64) -> u8[..16] {
    let clamped = if secs < 0 { 0 } else { secs };
    let mins = clamped / 60;
    let rem = clamped % 60;
    var out: u8[..16] = [];
    if rem < 10 {
        format(out, mins, ":0", rem);
    } else {
        format(out, mins, ":", rem);
    }
    out
}

// Infer deterministic avatar seed from agent id + name (exact match diff_timeline.rs L220-251).
fn diff_avatar_seed(id: const u8[:], name: const u8[:]) -> const u8[:] {
    if contains_ci(id, "claude") || contains_ci(name, "claude")
        || contains_ci(id, "opus") || contains_ci(name, "opus")
        || contains_ci(id, "sonnet") || contains_ci(name, "sonnet")
        || contains_ci(id, "haiku") || contains_ci(name, "haiku")
        || contains_ci(id, "frontend") || contains_ci(name, "frontend")
        || contains_ci(id, "design") || contains_ci(name, "design")
    {
        return "claude";
    }
    if contains_ci(id, "gemini") || contains_ci(name, "gemini") { return "gemini"; }
    if contains_ci(id, "deepseek") || contains_ci(name, "deepseek") { return "deepseek"; }
    if contains_ci(id, "mistral") || contains_ci(name, "mistral")
        || contains_ci(id, "codestral") || contains_ci(name, "codestral")
    {
        return "mistral";
    }
    if contains_ci(id, "qwen") || contains_ci(name, "qwen") { return "qwen"; }
    if contains_ci(id, "llama") || contains_ci(name, "llama") { return "llama"; }
    if contains_ci(id, "grok") || contains_ci(name, "grok") { return "grok"; }
    if contains_ci(id, "gpt") || contains_ci(name, "gpt")
        || contains_ci(id, "openai") || contains_ci(name, "openai")
        || contains_ci(id, "codex") || contains_ci(name, "codex")
        || contains_ci(id, "coder") || contains_ci(name, "coder")
    {
        return "gpt";
    }
    "claude"
}

fn file_icon_kind(path: const u8[:]) -> kui::ProIcon {
    if ends_with_ci(path, ".svg") || ends_with_ci(path, ".png") || ends_with_ci(path, ".webp") {
        return kui::ProIcon.Sparkles;
    }
    if ends_with_ci(path, ".json") || ends_with_ci(path, ".sql") || ends_with_ci(path, ".csv") {
        return kui::ProIcon.Database;
    }
    if path.len > 0 && path[path.len - 1] == '/' {
        return kui::ProIcon.Folder;
    }
    kui::ProIcon.Code
}

fn file_icon_color(path: const u8[:], p: kui::ProPalette) -> kgpui::Hsla {
    if ends_with_ci(path, ".svg") || ends_with_ci(path, ".png") || ends_with_ci(path, ".webp") {
        return p.pink;
    }
    if ends_with_ci(path, ".json") || ends_with_ci(path, ".sql") || ends_with_ci(path, ".csv") {
        return p.green;
    }
    if path.len > 0 && path[path.len - 1] == '/' {
        return p.amber;
    }
    p.blue
}

// Default 7 pull-request edits across 6 files (1:1 Rust diff_timeline.rs L266-325).
fn default_pr_edits() -> DiffEdit[>..] {
    var out: DiffEdit[>..] = [];

    let d0: DiffSnippetLine[3] = [
        snippet_remove("  <span className=\"badge\">New</span>"),
        snippet_add("  <BillingBadge savePct={20} annual={annual} />"),
        snippet_context("  <h1 className=\"hero-title\">{heading}</h1>"),
    ];
    out.push(
        edit_new(18, "components/hero-banner.tsx", 52, 8)
            .with_note("Replace static callout with annual savings pill")
            .with_note_zh("将静态提示替换为年付折扣胶囊")
            .with_diff(d0),
    );

    let d1: DiffSnippetLine[3] = [
        snippet_remove("export const PRO_PRICE = \"price_monthly\";"),
        snippet_add("export const TIER_PRICES: Record<PlanId, CycleMap> = {"),
        snippet_add("  pro: { monthly: 29, annual: 24 },"),
    ];
    out.push(
        edit_new(46, "lib/billing/tiers.ts", 64, 18)
            .with_note("Normalize monthly & annual Stripe price IDs")
            .with_note_zh("统一月付与年付 Stripe 价格标识结构")
            .with_diff(d1),
    );

    let d2: DiffSnippetLine[3] = [
        snippet_context("export function PricingTable({ cycle }: Props) {"),
        snippet_remove("  return <LegacyPlanList plans={PLANS} />;"),
        snippet_add("  return <TierGrid plans={PLANS} seats={seats} />;"),
    ];
    out.push(
        edit_new(78, "components/pricing-table.tsx", 88, 24)
            .with_note("Build 3-column comparison grid with seat slider")
            .with_note_zh("构建三列套餐对比矩阵与席位滑杆")
            .with_diff(d2),
    );

    let d3: DiffSnippetLine[3] = [
        snippet_remove(".plan-col { float: left; width: 33.3%; }"),
        snippet_add(".tier-grid { display: grid; gap: 16px; }"),
        snippet_add(".tier-card { grid-row: span 4; subgrid: rows; }"),
    ];
    out.push(
        edit_new(112, "styles/pricing.css", 46, 31)
            .with_note("Drop legacy float rules for CSS subgrid")
            .with_note_zh("移除旧版浮动布局并迁移至 CSS subgrid")
            .with_diff(d3),
    );

    let d4: DiffSnippetLine[3] = [
        snippet_add("<svg viewBox=\"0 0 16 16\" fill=\"none\">"),
        snippet_add("  <path d=\"M8 1.5L13.5 4v4.2c0 3.4-2.4 5.6-5.5 6.3\" />"),
        snippet_add("</svg>"),
    ];
    out.push(
        edit_new(142, "public/icons/enterprise-shield.svg", 24, 0)
            .with_note("Add crisp 16x16 SOC2 shield vector")
            .with_note_zh("新增 16x16 SOC2 安全盾牌矢量图标")
            .with_diff(d4),
    );

    let d5: DiffSnippetLine[3] = [
        snippet_remove("  const onToggle = () => setAnnual(!annual);"),
        snippet_add("  const onKey = useRovingCycle(annual, setAnnual);"),
        snippet_add("  <BillingToggle onKeyDown={onKey} value={annual} />"),
    ];
    out.push(
        edit_new(168, "components/pricing-table.tsx", 56, 19)
            .with_note("Wire keyboard roving focus across billing toggle")
            .with_note_zh("为计费周期切换接入键盘方向键焦点漫游")
            .with_diff(d5),
    );

    let d6: DiffSnippetLine[3] = [
        snippet_context("test(\"annual toggle updates seat total\", () => {"),
        snippet_add("  expect(calcAnnualTotal(5, \"pro\")).toBe(1440);"),
        snippet_add("});"),
    ];
    out.push(
        edit_new(196, "tests/pricing-table.spec.ts", 54, 12)
            .with_note("Cover proration math and annual toggle snapshots")
            .with_note_zh("补充按比例计费与年付切换快照测试")
            .with_diff(d6),
    );

    out
}

// Collect indices of all edits with `at_secs <= elapsed_secs`, stable-sorted chronologically by `at_secs`.
fn collect_visible_edit_indices(edits: const DiffEdit[:], elapsed_secs: f32) -> i64[>..] {
    var out: i64[>..] = [];
    var idx: i64 = 0;
    while idx < edits.len {
        if edits[idx].at_secs <= elapsed_secs + 0.001 {
            out.push(idx);
        }
        idx += 1;
    }
    // Stable insertion sort by `at_secs` ascending so unsorted caller edits plot & step chronologically.
    var si: i64 = 1;
    while si < out.len {
        let key_idx = out[si];
        let key_at = edits[key_idx].at_secs;
        var pos = si;
        while pos > 0 && edits[out[pos - 1]].at_secs > key_at {
            out[pos] = out[pos - 1];
            pos -= 1;
        }
        out[pos] = key_idx;
        si += 1;
    }
    out
}

// Build dynamic cumulative (+added, -removed, net) series without fixed-cap truncation.
fn build_cumulative_series(
    edits: const DiffEdit[:],
    vis_sorted: const i64[:],
    elapsed_secs: f32,
    add_pts: SeriesPt[>..]&,
    del_pts: SeriesPt[>..]&,
    net_pts: SeriesPt[>..]&,
) {
    add_pts.resize(0);
    del_pts.resize(0);
    net_pts.resize(0);
    add_pts.push(SeriesPt { t: 0.0, v: 0.0 });
    del_pts.push(SeriesPt { t: 0.0, v: 0.0 });
    net_pts.push(SeriesPt { t: 0.0, v: 0.0 });

    var cum_add: f32 = 0.0;
    var cum_del: f32 = 0.0;
    var vi: i64 = 0;
    while vi < vis_sorted.len {
        let ed = edits[vis_sorted[vi]];
        let t: f32 = ed.at_secs;
        let last_t = add_pts[add_pts.len - 1].t;
        let pre_t = max(last_t, t - 6.0);
        if pre_t > last_t + 0.5 {
            add_pts.push(SeriesPt { t: pre_t, v: cum_add });
            del_pts.push(SeriesPt { t: pre_t, v: cum_del });
            net_pts.push(SeriesPt { t: pre_t, v: max(0.0, cum_add - cum_del) });
        }
        cum_add += ed.added;
        cum_del += ed.removed;
        add_pts.push(SeriesPt { t: t, v: cum_add });
        del_pts.push(SeriesPt { t: t, v: cum_del });
        net_pts.push(SeriesPt { t: t, v: max(0.0, cum_add - cum_del) });
        vi += 1;
    }

    let last_t_end = add_pts[add_pts.len - 1].t;
    if elapsed_secs > last_t_end + 0.2 {
        add_pts.push(SeriesPt { t: elapsed_secs, v: cum_add });
        del_pts.push(SeriesPt { t: elapsed_secs, v: cum_del });
        net_pts.push(SeriesPt { t: elapsed_secs, v: max(0.0, cum_add - cum_del) });
    }
}

// --- Stateful DiffTimeline Component (1:1 Rust Parity) ---

struct DiffTimeline {
    id_buf: u8[..48] = [],
    agent: DiffTimelineAgent = DiffTimelineAgent {},
    has_context: bool = true,
    context: u8[..64] = [],
    edits: DiffEdit[..48] = [],
    duration_secs: i64 = 240,
    base_elapsed_secs: f32 = 204.0,
    live: bool = true,
    max_rows: i64 = 7,
    has_inspected: bool = false,
    inspected_edit: i64 = -1,
    has_last_inspected: bool = false,
    last_inspected_edit: i64 = -1,
    has_hovered_file: bool = false,
    hovered_file: u8[..96] = [],
    scrub_slide: kui_ui::Slide = kui_ui::Slide {},
    has_scrub_hover_x: bool = false,
    scrub_hover_x: f32 = 0.0,
    pointer_scrubbing_chart: bool = false,
    pointer_hovered_piece: i64 = -1,
    chart_bounds: kui_ui::Bounds = kui_ui::Bounds {},
    started_at: f64 = 0.0,
    replay_from_zero: bool = false,
    loading: bool = false,
    empty: bool = false,
    last_vp_w: f32 = 0.0,
    last_chart_w: f32 = 0.0,
    last_scrub_x: f32 = 0.0,
    last_scrub_alpha: f32 = 0.0,
    last_wash_y: f32 = 0.0,
    event_log: DiffTimelineEvent[..24] = [],
}

type State = DiffTimeline;

fn id_str(dt: const DiffTimeline&) -> const u8[:] {
    if dt.id_buf.len > 0 { return dt.id_buf; }
    "diff-timeline"
}

fn emit_event(dt: DiffTimeline&, ev: DiffTimelineEvent) {
    if dt.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < dt.event_log.len {
            dt.event_log[idx - 1] = dt.event_log[idx];
            idx += 1;
        }
        dt.event_log[dt.event_log.len - 1] = ev;
        return;
    }
    dt.event_log.push(ev);
}

fn copy_edits_into(dst: DiffEdit[..48]&, src: const DiffEdit[:]) {
    dst.resize(0);
    var idx: i64 = 0;
    while idx < src.len && dst.len < MAX_EDITS {
        dst.push(src[idx]);
        idx += 1;
    }
}

// Create a `DiffTimeline` for `"Frontend agent · PR #214"` with 7 edits across 6 files.
fn new(id: const u8[:] = "diff-timeline") -> DiffTimeline {
    var out = DiffTimeline {
        id_buf: buf48(id),
        agent: agent_new("frontend", "Frontend agent"),
        has_context: true,
        context: buf64("PR #214"),
        edits: [],
        duration_secs: 240,
        base_elapsed_secs: 204.0,
        live: true,
        max_rows: 7,
        has_inspected: false,
        inspected_edit: -1,
        has_last_inspected: false,
        last_inspected_edit: -1,
        has_hovered_file: false,
        hovered_file: [],
        scrub_slide: kui_ui::slide_snappy(0.0),
        has_scrub_hover_x: false,
        scrub_hover_x: 0.0,
        pointer_scrubbing_chart: false,
        pointer_hovered_piece: -1,
        chart_bounds: kui_ui::Bounds {},
        started_at: kui_ui::now_secs(),
        replay_from_zero: false,
        loading: false,
        empty: false,
        last_vp_w: 0.0,
        last_chart_w: 0.0,
        last_scrub_x: 0.0,
        last_scrub_alpha: 0.0,
        last_wash_y: 0.0,
        event_log: [],
    };
    let defaults = default_pr_edits();
    copy_edits_into(out.edits, defaults);
    out
}

// Set the agent identity (`id` seeds the avatar mark).
fn with_agent(dt: DiffTimeline, agent: DiffTimelineAgent) -> DiffTimeline {
    var out = dt;
    out.agent = agent;
    out
}

// Set or clear (`""`) the quiet context string after the agent name (`"PR #214"`).
fn with_context(dt: DiffTimeline, ctx: const u8[:]) -> DiffTimeline {
    var out = dt;
    out.has_context = ctx.len > 0;
    out.context = buf64(ctx);
    out
}

// Clear the header context string (`None`).
fn without_context(dt: DiffTimeline) -> DiffTimeline {
    var out = dt;
    out.has_context = false;
    out.context.resize(0);
    out
}

// Supply file edits (`at_secs`, `file`, `added`, `removed`, `diff`).
fn with_edits(dt: DiffTimeline, edits: const DiffEdit[:]) -> DiffTimeline {
    var out = dt;
    copy_edits_into(out.edits, edits);
    var last_at: i64 = 60;
    if out.edits.len > 0 {
        last_at = 0;
        var idx: i64 = 0;
        while idx < out.edits.len {
            if out.edits[idx].at_secs > last_at {
                last_at = out.edits[idx].at_secs;
            }
            idx += 1;
        }
    }
    let mins = max(1, (last_at + 59) / 60);
    out.duration_secs = mins * 60;
    out.base_elapsed_secs = last_at;
    out.has_inspected = false;
    out.inspected_edit = -1;
    out.has_last_inspected = false;
    out.last_inspected_edit = -1;
    out
}

// Set the current elapsed run time in seconds (edits beyond `elapsed` stay hidden).
fn with_elapsed(dt: DiffTimeline, elapsed_secs: f32) -> DiffTimeline {
    var out = dt;
    out.base_elapsed_secs = max(0.0, elapsed_secs);
    out.replay_from_zero = false;
    out
}

// Set the total X-axis duration in seconds (`240` = `4:00`).
fn with_duration(dt: DiffTimeline, duration_secs: i64) -> DiffTimeline {
    var out = dt;
    out.duration_secs = max(30, duration_secs);
    out
}

// Enable or disable live mode (twinkling agent mark, breathing curve tips, and live status line).
fn with_live(dt: DiffTimeline, live: bool) -> DiffTimeline {
    var out = dt;
    out.live = live;
    out
}

// Cap visible file rows before vertical scrolling (`7` by default, clamped `>= 2`).
fn with_max_rows(dt: DiffTimeline, max_rows: i64) -> DiffTimeline {
    var out = dt;
    out.max_rows = max(2, max_rows);
    out
}

// Render skeleton placeholder bars.
fn with_loading(dt: DiffTimeline, loading: bool) -> DiffTimeline {
    var out = dt;
    out.loading = loading;
    out
}

// Force the empty state view.
fn with_empty(dt: DiffTimeline, empty: bool) -> DiffTimeline {
    var out = dt;
    out.empty = empty;
    out
}

// Current effective elapsed seconds into the run.
// Under reduced motion, Replay completes immediately to the settled end state (`dur`)
// instead of freezing at `0:00` with 0 edits.
fn current_elapsed_secs(dt: const DiffTimeline&, reduced: bool) -> f32 {
    let dur = max(1, dt.duration_secs) as f32;
    let wall = max(0.0, (kui_ui::now_secs() - dt.started_at) as f32);
    if dt.replay_from_zero {
        if reduced { return dur; }
        return min(dur, wall * 36.0);
    }
    if dt.live && !reduced {
        return min(dur, dt.base_elapsed_secs + wall * 1.5);
    }
    min(dur, dt.base_elapsed_secs)
}

// Select an edit index for diff inspection (`edit_idx < 0` clears).
fn set_inspected_edit(dt: DiffTimeline&, edit_idx: i64, rm: bool = false) {
    let has_next = edit_idx >= 0 && edit_idx < dt.edits.len;
    let next_idx: i64 = if has_next { edit_idx } else { -1 };
    if dt.has_inspected != has_next || dt.inspected_edit != next_idx {
        dt.has_inspected = has_next;
        dt.inspected_edit = next_idx;
        if has_next {
            dt.has_last_inspected = true;
            dt.last_inspected_edit = next_idx;
            if !dt.has_scrub_hover_x {
                if dt.scrub_slide.omega < 1.0 {
                    dt.scrub_slide = kui_ui::slide_snappy(0.0);
                }
                let dur_f = max(1, dt.duration_secs) as f32;
                let target_x = kui_ui::clamp01(dt.edits[next_idx].at_secs / dur_f);
                dt.scrub_slide.set(target_x, rm);
            }
        }
        emit_event(dt, DiffTimelineEvent.InspectEdit { has_index: has_next, index: next_idx });
    }
}

fn clear_inspected_edit(dt: DiffTimeline&, rm: bool = false) {
    set_inspected_edit(dt, -1, rm);
}

// Restart animated playback of the edit timeline from `0:00`.
fn replay(dt: DiffTimeline&) {
    dt.replay_from_zero = true;
    dt.live = true;
    dt.has_inspected = false;
    dt.inspected_edit = -1;
    dt.has_scrub_hover_x = false;
    dt.pointer_scrubbing_chart = false;
    dt.pointer_hovered_piece = -1;
    dt.started_at = kui_ui::now_secs();
    emit_event(dt, DiffTimelineEvent.ReplayStarted);
}

fn events(dt: const DiffTimeline&) -> const DiffTimelineEvent[:] {
    dt.event_log
}

fn drain_events(dt: DiffTimeline&) -> DiffTimelineEvent[..24] {
    var out: DiffTimelineEvent[..24] = [];
    var idx: i64 = 0;
    while idx < dt.event_log.len {
        out.push(dt.event_log[idx]);
        idx += 1;
    }
    dt.event_log.resize(0);
    out
}

fn edits(dt: const DiffTimeline&) -> const DiffEdit[:] {
    dt.edits
}

fn inspected_edit_index(dt: const DiffTimeline&) -> i64 {
    if dt.has_inspected { dt.inspected_edit } else { -1 }
}

// --- Shared Visual Helpers (`pro_rolling_value`, `dt_tactile`, Chart Vector Painting) ---

fn render_rolling_int(
    ui: kui_ui::Ui&,
    eid: u64,
    value: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let safe_val = max(0.0, shown);
    let whole: i64 = floor(safe_val + 0.5) as i64;
    var buf: u8[..40] = [];
    format(buf, prefix, whole, suffix);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

// 1:1 port of Rust `pro_tactile`: `Slide::snappy` hover & press blend + `0.20s` selected slide + `top(0.5 * down)`.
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
    force_hover: bool,
    full_w: bool,
    content: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let is_hov = force_hover || ui.is_hovered(eid);
    let is_down = ui.control_pressed(eid);
    let hov = kui::pro_snappy(ui, eid_key(eid, "tact-hov"), is_hov);
    let down = kui::pro_snappy(ui, eid_key(eid, "tact-prs"), is_down);
    let sel_t = kui::pro_spring_f32(ui, eid_key(eid, "tact-sel"), if selected { 1.0 } else { 0.0 }, 0.20);

    let bg_mix = max(hov, sel_t * 0.65);
    let bd_mix = max(hov, sel_t);
    let bg_c = kui::pro_mix_color(rest_bg, hover_bg, bg_mix);
    let bd_c = kui::pro_mix_color(rest_border, hover_border, bd_mix);

    var inner = kui_ui::div(ui)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * down })
        .child(content);
    if full_w {
        inner = inner.w_full();
    }

    var box = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(selected)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .bg(bg_c)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(inner);
    if full_w {
        box = box.w_full();
    }
    if bd_c.a > 0.001 {
        box = box.border_1().border_color(bd_c);
    }
    box
}

fn paint_tip_dot(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    cx: f32,
    cy: f32,
    radius: f32,
    fill_c: kgpui::Hsla,
    ring_c: kgpui::Hsla,
    ring_w: f32,
) {
    if radius <= 0.3 { return; }
    pb.reset();
    pb.add_circle(cx, cy, radius, 20);
    pb.fill_into(dl, fill_c);
    if ring_w > 0.1 && ring_c.a > 0.001 {
        pb.reset();
        pb.add_circle(cx, cy, radius, 20);
        pb.stroke_into(dl, ring_w, ring_c, true);
    }
}

// Paint vertical linear gradient (`180deg`, `top_a` at top of curve -> `0.0` at baseline `bot_y`) via per-vertex alpha.
fn paint_series_gradient_and_stroke(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    pts: const SeriesPt[:],
    cw: f32,
    ch: f32,
    dur_f: f32,
    y_max_f: f32,
    color: kgpui::Hsla,
    fill_top_alpha: f32,
) {
    if pts.len < 2 { return; }

    var xs: f32[>..] = [];
    var ys: f32[>..] = [];
    var min_y: f32 = ch;
    var idx: i64 = 0;
    while idx < pts.len {
        let ux = kui_ui::clamp01(pts[idx].t / dur_f);
        let uy = 1.0 - kui_ui::clamp01(pts[idx].v / y_max_f);
        let px = ux * cw;
        let py = uy * ch;
        xs.push(px);
        ys.push(py);
        if py < min_y { min_y = py; }
        idx += 1;
    }

    if fill_top_alpha > 0.001 {
        let y_span = max(1.0, ch - min_y);
        let ch_col = kgpui::color_channels(color);
        let start_v = dl.begin_tris();
        var seg: i64 = 0;
        while seg + 1 < xs.len {
            let x0 = xs[seg];
            let y0 = ys[seg];
            let x1 = xs[seg + 1];
            let y1 = ys[seg + 1];
            let a0 = fill_top_alpha * (1.0 - kui_ui::clamp01((y0 - min_y) / y_span));
            let a1 = fill_top_alpha * (1.0 - kui_ui::clamp01((y1 - min_y) / y_span));

            // Triangle 1: (x0, y0) -> (x1, y1) -> (x1, ch)
            dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0, r: ch_col.r, g: ch_col.g, b: ch_col.b, a: a0 });
            dl.vertices.push(kui_ui::PathVertex { x: x1, y: y1, r: ch_col.r, g: ch_col.g, b: ch_col.b, a: a1 });
            dl.vertices.push(kui_ui::PathVertex { x: x1, y: ch, r: ch_col.r, g: ch_col.g, b: ch_col.b, a: 0.0 });

            // Triangle 2: (x0, y0) -> (x1, ch) -> (x0, ch)
            dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0, r: ch_col.r, g: ch_col.g, b: ch_col.b, a: a0 });
            dl.vertices.push(kui_ui::PathVertex { x: x1, y: ch, r: ch_col.r, g: ch_col.g, b: ch_col.b, a: 0.0 });
            dl.vertices.push(kui_ui::PathVertex { x: x0, y: ch, r: ch_col.r, g: ch_col.g, b: ch_col.b, a: 0.0 });
            seg += 1;
        }
        dl.end_tris(start_v);
    }

    pb.reset();
    var li: i64 = 0;
    while li < xs.len {
        if li == 0 {
            pb.move_to(kui_ui::point(xs[li], ys[li]));
        } else {
            pb.line_to(kui_ui::point(xs[li], ys[li]));
        }
        li += 1;
    }
    pb.stroke_into(dl, 1.65, color, false);
}

fn build_chart_canvas(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    edits: const DiffEdit[:],
    vis_sorted: const i64[:],
    elapsed_s: f32,
    dur_f: f32,
    y_max_f: f32,
    cw: f32,
    is_live_now: bool,
    has_hovered_file: bool,
    hovered_file: const u8[:],
    has_inspected_x: bool,
    inspected_x_frac: f32,
    scrub_x_frac: f32,
    scrub_alpha: f32,
    glow_phase: f32,
    card_bg: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El {
    let ch: f32 = CHART_H;
    var add_pts: SeriesPt[>..] = [];
    var del_pts: SeriesPt[>..] = [];
    var net_pts: SeriesPt[>..] = [];
    build_cumulative_series(edits, vis_sorted, elapsed_s, add_pts, del_pts, net_pts);

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    if cw > 4.0 && ch > 4.0 {
        let grid_c = p.line;
        let base_c = p.line_strong;
        let net_c = p.faint;
        let add_c = p.green;
        let del_c = p.red;

        // 1. Horizontal dashed gridlines (`0..4`) + solid baseline at bottom
        var g: i64 = 0;
        while g < 4 {
            let gy = (g / 4.0) * ch;
            var dx: f32 = 0.0;
            while dx < cw {
                let x1 = min(cw, dx + 2.2);
                pb.reset();
                pb.move_to(kui_ui::point(dx, gy));
                pb.line_to(kui_ui::point(x1, gy));
                pb.stroke_into(dl, 1.0, grid_c, false);
                dx += 6.0;
            }
            g += 1;
        }
        pb.reset();
        pb.move_to(kui_ui::point(0.0, ch));
        pb.line_to(kui_ui::point(cw, ch));
        pb.stroke_into(dl, 1.0, base_c, false);

        // 2. Vertical dashed "now" cursor while live
        let now_frac = kui_ui::clamp01(elapsed_s / dur_f);
        if is_live_now && now_frac > 0.01 && now_frac < 0.995 {
            let nx = now_frac * cw;
            var dy: f32 = 0.0;
            while dy < ch {
                let y1 = min(ch, dy + 2.0);
                pb.reset();
                pb.move_to(kui_ui::point(nx, dy));
                pb.line_to(kui_ui::point(nx, y1));
                pb.stroke_into(dl, 1.0, base_c, false);
                dy += 5.0;
            }
        }

        // 3. Removed curve + vertical gradient wash (`0.18` dark / `0.14` light -> `0.0`)
        paint_series_gradient_and_stroke(
            dl, pb, del_pts, cw, ch, dur_f, y_max_f, del_c,
            if p.dark { 0.18 } else { 0.14 },
        );

        // 4. Added curve + vertical gradient wash (`0.22` dark / `0.19` light -> `0.0`)
        paint_series_gradient_and_stroke(
            dl, pb, add_pts, cw, ch, dur_f, y_max_f, add_c,
            if p.dark { 0.22 } else { 0.19 },
        );

        // 5. Dashed Net delta curve (`1.1px`)
        if net_pts.len >= 2 {
            var ni: i64 = 0;
            while ni + 1 < net_pts.len {
                let x0 = kui_ui::clamp01(net_pts[ni].t / dur_f) * cw;
                let y0 = (1.0 - kui_ui::clamp01(net_pts[ni].v / y_max_f)) * ch;
                let x1 = kui_ui::clamp01(net_pts[ni + 1].t / dur_f) * cw;
                let y1 = (1.0 - kui_ui::clamp01(net_pts[ni + 1].v / y_max_f)) * ch;
                let seg_dx = x1 - x0;
                let seg_dy = y1 - y0;
                let seg_len = sqrt((seg_dx * seg_dx + seg_dy * seg_dy) as f64) as f32;
                let steps: i64 = max(1, ceil((seg_len / 6.0) as f64) as i64);
                let steps_f = steps as f32;
                var k: i64 = 0;
                while k < steps {
                    let u0 = k / steps_f;
                    let u1 = min(1.0, (k + 0.5) / steps_f);
                    pb.reset();
                    pb.move_to(kui_ui::point(x0 + seg_dx * u0, y0 + seg_dy * u0));
                    pb.line_to(kui_ui::point(x0 + seg_dx * u1, y0 + seg_dy * u1));
                    pb.stroke_into(dl, 1.1, net_c, false);
                    k += 1;
                }
                ni += 1;
            }
        }

        // 6. Vertical inspection hairline & baseline dot when hovering/scrubbing an edit
        if scrub_alpha > 0.01 {
            let gx = kui_ui::clamp01(scrub_x_frac) * cw;
            pb.reset();
            pb.move_to(kui_ui::point(gx, 0.0));
            pb.line_to(kui_ui::point(gx, ch));
            pb.stroke_into(dl, 1.15, base_c.opacity(scrub_alpha), false);
            if has_inspected_x {
                let ex = kui_ui::clamp01(inspected_x_frac) * cw;
                paint_tip_dot(
                    dl, pb, ex, ch, 3.2,
                    p.ink.opacity(scrub_alpha),
                    card_bg.opacity(scrub_alpha),
                    1.5,
                );
            }
        }

        // 7. Baseline edit pins for a hovered file row
        if has_hovered_file && hovered_file.len > 0 {
            var hi: i64 = 0;
            while hi < vis_sorted.len {
                let ed = edits[vis_sorted[hi]];
                if bytes_eq(ed.file, hovered_file) {
                    let fx = kui_ui::clamp01(ed.at_secs / dur_f) * cw;
                    let pin_c = if ed.added >= ed.removed { add_c } else { del_c };
                    paint_tip_dot(dl, pb, fx, ch, 2.8, pin_c, card_bg, 1.8);
                }
                hi += 1;
            }
        }

        // 8. End dots (+ breathing glow rings while live)
        if net_pts.len > 0 {
            let last_n = net_pts[net_pts.len - 1];
            let nlx = kui_ui::clamp01(last_n.t / dur_f) * cw;
            let nly = (1.0 - kui_ui::clamp01(last_n.v / y_max_f)) * ch;
            paint_tip_dot(dl, pb, nlx, nly, 2.5, net_c, card_bg, 1.4);
        }
        if del_pts.len > 0 {
            let last_d = del_pts[del_pts.len - 1];
            let dlx = kui_ui::clamp01(last_d.t / dur_f) * cw;
            let dly = (1.0 - kui_ui::clamp01(last_d.v / y_max_f)) * ch;
            if is_live_now && !rm {
                let gp = frac_f32(glow_phase + 0.25);
                let gr = 3.0 + 6.5 * kui::pro_ease(gp);
                paint_tip_dot(
                    dl, pb, dlx, dly, gr,
                    del_c.opacity((1.0 - gp) * 0.30),
                    kgpui::transparent_black(),
                    0.0,
                );
            }
            paint_tip_dot(dl, pb, dlx, dly, 3.2, del_c, card_bg, 1.6);
        }
        if add_pts.len > 0 {
            let last_a = add_pts[add_pts.len - 1];
            let alx = kui_ui::clamp01(last_a.t / dur_f) * cw;
            let aly = (1.0 - kui_ui::clamp01(last_a.v / y_max_f)) * ch;
            if is_live_now && !rm {
                let gr = 3.0 + 6.5 * kui::pro_ease(glow_phase);
                paint_tip_dot(
                    dl, pb, alx, aly, gr,
                    add_c.opacity((1.0 - glow_phase) * 0.32),
                    kgpui::transparent_black(),
                    0.0,
                );
            }
            paint_tip_dot(dl, pb, alx, aly, 3.2, add_c, card_bg, 1.6);
        }
    }

    kui_ui::canvas_el(ui, cw, ch, dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

// --- Loop-Bearing Section Builders (dynamic slices + `while` for libtcc -O2 safety) ---

fn build_y_scale(ui: kui_ui::Ui&, p: kui::ProPalette, y_max: i64) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .w(SCALE_W)
        .h(CHART_H)
        .relative()
        .flex_none();
    var step: i64 = 0;
    while step <= 4 {
        let val = (y_max * (4 - step)) / 4;
        let top_px = (step / 4.0) * CHART_H - 8.0;
        var vb: u8[..16] = [];
        format(vb, val);
        col = col.child(
            kui_ui::div(ui)
                .absolute()
                .right(10.0)
                .top(top_px)
                .child(
                    kui_ui::text_el(ui, vb)
                        .text_size(11.0)
                        .line_height(16.0)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                ),
        );
        step += 1;
    }
    col
}

fn build_x_axis(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    duration_secs: i64,
    cw: f32,
    scrub_x_frac: f32,
    scrub_alpha: f32,
) -> kui_ui::El {
    var axis = kui_ui::div(ui)
        .w_full()
        .h(24.0)
        .relative()
        .flex_row()
        .items_center()
        .justify_between();
    var step: i64 = 0;
    while step <= 4 {
        let secs = (duration_secs * step) / 4;
        let lbl = format_mm_ss(secs);
        axis = axis.child(
            kui_ui::text_el(ui, lbl)
                .text_size(11.0)
                .line_height(16.0)
                .text_color(p.faint)
                .whitespace_nowrap(),
        );
        step += 1;
    }

    if scrub_alpha > 0.02 {
        let dur_f = max(1, duration_secs) as f32;
        let scrub_secs = min(duration_secs, max(0, round((scrub_x_frac * dur_f) as f64) as i64));
        let pill_txt = format_mm_ss(scrub_secs);
        let clamped_f = kui_ui::clampf(scrub_x_frac, 0.05, 0.95);
        let pill_left = kui_ui::clampf(clamped_f * cw - 18.0, 0.0, max(0.0, cw - 38.0));
        axis = axis.child(
            kui_ui::div(ui)
                .id_u64(scrub_pill_eid(base))
                .absolute()
                .left(pill_left)
                .top(3.0)
                .h(17.0)
                .px_pad(5.5)
                .rounded(4.0)
                .bg(p.chip)
                .border_1()
                .border_color(p.line_strong)
                .opacity(scrub_alpha)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, pill_txt)
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );
    }

    axis
}

fn append_diff_snippet_lines(
    box_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    lines: const DiffSnippetLine[:],
) -> kui_ui::El {
    var box = box_in;
    var idx: i64 = 0;
    while idx < lines.len {
        let dl = lines[idx];
        let row_bg = match dl.kind {
            Add => p.green_soft,
            Remove => p.red_soft,
            Context => kgpui::transparent_black(),
        };
        let sign: const u8[:] = match dl.kind {
            Add => "+",
            Remove => "−",
            Context => " ",
        };
        let sign_c = match dl.kind {
            Add => p.green_ink,
            Remove => p.red_ink,
            Context => p.faint,
        };
        let code_c = match dl.kind {
            Context => p.muted,
            _ => p.ink,
        };
        box = box.child(
            kui_ui::div(ui)
                .w_full()
                .pr(8.0)
                .bg(row_bg)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::div(ui)
                        .w(18.0)
                        .flex_none()
                        .flex_row()
                        .justify_center()
                        .child(
                            kui_ui::text_el(ui, sign)
                                .font_mono()
                                .text_size(10.5)
                                .line_height(17.0)
                                .text_color(sign_c)
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, dl.code)
                                .font_mono()
                                .text_size(10.5)
                                .line_height(17.0)
                                .text_color(code_c)
                                .truncate(),
                        ),
                ),
        );
        idx += 1;
    }
    box
}

// Floating `258px` diff preview popover anchored top-left or top-right over the chart (`pro_phase` presence).
fn build_diff_popover(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    ed: DiffEdit,
    open: bool,
    dur_f: f32,
    cw: f32,
) -> kui_ui::El, bool {
    let amt = kui::pro_phase(ui, diff_tip_eid(base), open, 0.20, 0.15);
    if !open && amt <= 0.003 {
        return kui_ui::div(ui).hidden(), false;
    }
    let pop_bg = if p.dark { kui_ui::rgb(0x222226) } else { kui_ui::rgb(0xffffff) };
    let zh = is_zh(ui);
    let dir_p, file_p = split_dir_and_file(ed.file);
    let ts_str = format_mm_ss(ed.at_secs);

    var add_str: u8[..16] = [];
    format(add_str, "+", ed.added);
    var del_str: u8[..16] = [];
    format(del_str, "−", ed.removed);

    let add_stat = border_l_2(
        kui_ui::div(ui)
            .pl(7.0)
            .border_color(p.green)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Added", "新增"))
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::text_el(ui, add_str)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(p.green_ink)
                    .whitespace_nowrap(),
            ),
    );

    let del_stat = border_l_2(
        kui_ui::div(ui)
            .pl(7.0)
            .border_color(p.red)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Removed", "删除"))
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::text_el(ui, del_str)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(p.red_ink)
                    .whitespace_nowrap(),
            ),
    );

    let tip_w = min(258.0, max(180.0, cw - 12.0));
    var card = kui_ui::div(ui)
        .id_u64(diff_tip_card_eid(base))
        .w(tip_w)
        .p(9.0)
        .rounded(10.0)
        .bg(pop_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_md()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, dir_p)
                                .text_size(12.0)
                                .font_medium()
                                .text_color(p.faint)
                                .truncate(),
                        )
                        .child(
                            kui_ui::text_el(ui, file_p)
                                .text_size(12.0)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap()
                                .flex_none(),
                        ),
                )
                .child(
                    kui_ui::text_el(ui, ts_str)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap()
                        .flex_none(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .mt(6.0)
                .pt(6.0)
                .border_t_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(add_stat)
                .child(del_stat),
        );

    var show_note = false;
    var note_buf: u8[..128] = [];
    if ed.has_note && ed.has_note_zh {
        show_note = true;
        note_buf = if zh { ed.note_zh } else { ed.note };
    } else if ed.has_note {
        show_note = true;
        note_buf = ed.note;
    } else if ed.has_note_zh && zh {
        show_note = true;
        note_buf = ed.note_zh;
    }
    if show_note && note_buf.len > 0 {
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .mt(6.0)
                .child(
                    kui_ui::text_el(ui, note_buf)
                        .w_full()
                        .text_size(11.5)
                        .line_height(16.0)
                        .text_color(p.muted),
                ),
        );
    }

    if ed.diff.len > 0 {
        let diff_box_base = kui_ui::div(ui)
            .w_full()
            .mt(7.0)
            .rounded(5.0)
            .bg(p.hover)
            .border_1()
            .border_color(p.line)
            .overflow_hidden()
            .flex_col();
        let diff_box = append_diff_snippet_lines(diff_box_base, ui, p, ed.diff);
        card = card.child(diff_box);
    }

    let dy = 5.0 * (1.0 - amt);
    let vis_op = if open && amt < 0.02 { 0.02 } else { amt };
    let align_right = (ed.at_secs / dur_f) > 0.56;
    var layer = kui_ui::div(ui)
        .absolute()
        .overlay()
        .top(-8.0 + dy)
        .opacity(vis_op)
        .child(card);
    if align_right {
        layer = layer.right(6.0);
    } else {
        layer = layer.left(6.0);
    }
    return layer, true;
}

fn append_edit_pieces(
    seg_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    fname: const u8[:],
    edits: const DiffEdit[:],
    edit_indices: const i64[:],
    has_inspected: bool,
    inspected_edit: i64,
    is_this_on: bool,
) -> kui_ui::El {
    var seg = seg_in;
    var pi: i64 = 0;
    while pi < edit_indices.len {
        let e_idx = edit_indices[pi];
        let ed = edits[e_idx];
        let ed_total = max(1, ed.added + ed.removed) as f32;
        let add_share = kui_ui::clamp01(ed.added / ed_total);
        let del_share = kui_ui::clamp01(ed.removed / ed_total);
        let is_inspected = has_inspected && inspected_edit == e_idx;
        let dim_piece = has_inspected && is_this_on && !is_inspected;

        var piece = kui_ui::div(ui)
            .id_u64(epiece_eid(base, fname, e_idx))
            .flex_1()
            .min_w(4.0)
            .h_full()
            .rounded(2.0)
            .overflow_hidden()
            .opacity(if dim_piece { 0.32 } else { 1.0 })
            .flex_row()
            .cursor_pointer();
        if add_share > 0.001 {
            piece = piece.child(
                kui_ui::div(ui)
                    .h_full()
                    .flex_grow(add_share)
                    .bg(p.green.opacity(0.82)),
            );
        }
        if del_share > 0.001 {
            piece = piece.child(
                kui_ui::div(ui)
                    .h_full()
                    .flex_grow(del_share)
                    .bg(p.red.opacity(0.82)),
            );
        }
        seg = seg.child(piece);
        pi += 1;
    }
    seg
}

fn append_file_rows(
    list_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    edits: const DiffEdit[:],
    file_rows: const AggregatedFileRow[:],
    max_file_churn: i64,
    has_active_file: bool,
    active_file_name: const u8[:],
    has_hovered_file: bool,
    hovered_file: const u8[:],
    any_file_hovered: f32,
    has_inspected: bool,
    inspected_edit: i64,
    file_col_w: f32,
    rm: bool,
) -> kui_ui::El {
    var list = list_in;
    let max_churn_f = max(1, max_file_churn) as f32;
    var fi: i64 = 0;
    while fi < file_rows.len {
        let frow = file_rows[fi];
        let glyph_icon = file_icon_kind(frow.file);
        let glyph_color = file_icon_color(frow.file, p);
        let dir_str, base_str = split_dir_and_file(frow.file);

        let is_this_on = has_active_file && bytes_eq(active_file_name, frow.file);
        let is_this_hov = has_hovered_file && bytes_eq(hovered_file, frow.file);
        let row_spot = kui::pro_spring_f32(
            ui,
            fspot_eid(base, frow.file),
            if is_this_on { 1.0 } else { 0.0 },
            0.20,
        );
        let row_opacity = 1.0 - any_file_hovered * (1.0 - row_spot) * 0.56;

        let file_churn = max(1, frow.added + frow.removed);
        let target_bar_ratio = kui_ui::clampf(file_churn / max_churn_f, 0.06, 1.0);
        let bar_ratio = kui::pro_spring_f32(
            ui,
            fbar_eid(base, frow.file),
            target_bar_ratio,
            0.38,
        );

        let seg_base = kui_ui::div(ui)
            .w_pct(bar_ratio)
            .min_w(8.0)
            .h(6.0)
            .flex_row()
            .items_center()
            .gap(2.0);
        let seg_bar = append_edit_pieces(
            seg_base,
            ui,
            p,
            base,
            frow.file,
            edits,
            frow.edit_indices,
            has_inspected,
            inspected_edit,
            is_this_on,
        );

        let row_inner = kui_ui::div(ui)
            .w_full()
            .h(FILE_ROW_H)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(kui::pro_icon(ui, glyph_icon, 14.0, glyph_color))
            .child(
                kui_ui::div(ui)
                    .w(file_col_w)
                    .flex_none()
                    .min_w_0()
                    .overflow_hidden()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, dir_str)
                            .text_size(12.5)
                            .line_height(18.0)
                            .text_color(p.faint)
                            .truncate(),
                    )
                    .child(
                        kui_ui::text_el(ui, base_str)
                            .text_size(12.5)
                            .line_height(18.0)
                            .text_color(p.ink)
                            .whitespace_nowrap()
                            .flex_none(),
                    ),
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_row()
                    .items_center()
                    .child(seg_bar),
            )
            .child(
                kui_ui::div(ui)
                    .w(76.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .gap(6.0)
                    .child(render_rolling_int(
                        ui,
                        fadd_eid(base, frow.file),
                        frow.added,
                        "+",
                        "",
                        12.0,
                        kui_ui::FontWeight.Medium,
                        if frow.added == 0 { p.faint } else { p.green_ink },
                    ))
                    .child(render_rolling_int(
                        ui,
                        fdel_eid(base, frow.file),
                        frow.removed,
                        "−",
                        "",
                        12.0,
                        kui_ui::FontWeight.Medium,
                        if frow.removed == 0 { p.faint } else { p.red_ink },
                    )),
            );

        let tact = dt_tactile(
            ui,
            frow_eid(base, frow.file),
            frow.file,
            7.0,
            kgpui::transparent_black(),
            p.hover.opacity(0.65),
            kgpui::transparent_black(),
            p.line.opacity(0.6),
            is_this_on,
            is_this_hov,
            true,
            row_inner,
            p,
            rm,
        )
            .h(FILE_ROW_H)
            .opacity(row_opacity);

        list = list.child(tact);
        fi += 1;
    }
    list
}

// --- Header, Footer, Loading, and Empty Builders ---

fn build_header(
    dt: const DiffTimeline&,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    agent_mark_c: kgpui::Hsla,
    is_live_now: bool,
    latest_edit_idx: i64,
    total_added: i64,
    total_removed: i64,
    files_count: i64,
    narrow: bool,
) -> kui_ui::El {
    let zh = is_zh(ui);

    var status_el = kui_ui::div(ui).flex_row().items_center().gap(4.0).min_w_0().overflow_hidden();
    if latest_edit_idx >= 0 && latest_edit_idx < dt.edits.len {
        let latest_ed = dt.edits[latest_edit_idx];
        let dir_part, base_part = split_dir_and_file(latest_ed.file);
        if is_live_now {
            status_el = status_el
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Editing", "正在编辑"))
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .whitespace_nowrap()
                        .flex_none(),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, dir_part)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.faint)
                                .truncate(),
                        )
                        .child(
                            kui_ui::text_el(ui, base_part)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.ink)
                                .whitespace_nowrap()
                                .flex_none(),
                        ),
                );
        } else {
            let done_ts = format_mm_ss(latest_ed.at_secs);
            var done_txt: u8[..48] = [];
            format(done_txt, kui::tr(ui, "Completed at", "完成于"), " ", done_ts);
            status_el = kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::pro_check_draw(ui, done_chk_eid(base), true, 12.5, false, p.green))
                .child(
                    kui_ui::text_el(ui, done_txt)
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                );
        }
    } else {
        status_el = status_el.child(
            kui_ui::text_el(ui, kui::tr(ui, "Waiting for the first edit…", "等待首次代码修改…"))
                .text_size(12.0)
                .line_height(16.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    }

    let agent_name: const u8[:] = if bytes_eq(dt.agent.name, "Frontend agent") {
        kui::tr(ui, "Frontend agent", "前端智能体")
    } else if dt.agent.name.len > 0 {
        dt.agent.name
    } else {
        kui::tr(ui, "Frontend agent", "前端智能体")
    };

    var name_row = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .overflow_hidden()
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(
            kui_ui::text_el(ui, agent_name)
                .text_size(13.0)
                .line_height(18.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
                .flex_none(),
        );
    if dt.has_context && dt.context.len > 0 {
        var ctx_buf: u8[..72] = [];
        format(ctx_buf, "· ", dt.context);
        name_row = name_row.child(
            kui_ui::text_el(ui, ctx_buf)
                .text_size(13.0)
                .line_height(18.0)
                .text_color(p.muted)
                .truncate(),
        );
    }

    var across_txt: u8[..40] = [];
    if zh {
        format(across_txt, "涉及 ", files_count, " 个文件");
    } else if files_count == 1 {
        across_txt.append("across 1 file");
    } else {
        format(across_txt, "across ", files_count, " files");
    }

    let totals_row = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(
            kui_ui::div(ui)
                .h(20.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(p.green_soft)
                .flex_none()
                .flex_row()
                .items_center()
                .child(render_rolling_int(
                    ui,
                    tot_add_eid(base),
                    total_added,
                    "+",
                    "",
                    12.0,
                    kui_ui::FontWeight.Medium,
                    p.green_ink,
                )),
        )
        .child(
            kui_ui::div(ui)
                .h(20.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(p.red_soft)
                .flex_none()
                .flex_row()
                .items_center()
                .child(render_rolling_int(
                    ui,
                    tot_del_eid(base),
                    total_removed,
                    "−",
                    "",
                    12.0,
                    kui_ui::FontWeight.Medium,
                    p.red_ink,
                )),
        )
        .child(
            kui_ui::div(ui)
                .ml(2.0)
                .child(
                    kui_ui::text_el(ui, across_txt)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );

    let seed = diff_avatar_seed(dt.agent.id, dt.agent.name);
    let identity = kui_ui::div(ui)
        .flex_1()
        .min_w(if narrow { 160.0 } else { 0.0 })
        .overflow_hidden()
        .flex_col()
        .child(name_row)
        .child(status_el);

    kui_ui::div(ui)
        .w_full()
        .pt(14.0)
        .px_pad(16.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(10.0)
        .child(kui::agent_avatar(ui, seed, 24.0, agent_mark_c, is_live_now))
        .child(identity)
        .child(totals_row)
}

fn build_footer(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    net_delta: i64,
    rm: bool,
) -> kui_ui::El {
    let net_abs = if net_delta < 0 { -net_delta } else { net_delta };
    let net_sign: const u8[:] = if net_delta >= 0 { "+" } else { "−" };

    let legend = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(16.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::div(ui).w(12.0).h(2.0).rounded(1.0).bg(p.green))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Added", "新增"))
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::div(ui).w(12.0).h(2.0).rounded(1.0).bg(p.red))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Removed", "删除"))
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::div(ui).w(12.0).h(1.0).border_t_1().border_color(p.faint))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Net", "净增"))
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(render_rolling_int(
                    ui,
                    tot_net_eid(base),
                    net_abs,
                    net_sign,
                    "",
                    12.0,
                    kui_ui::FontWeight.Medium,
                    p.ink,
                )),
        );

    let replay_inner = kui_ui::div(ui)
        .h(22.0)
        .px_pad(8.0)
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(kui::pro_icon(ui, kui::ProIcon.Refresh, 11.5, p.muted))
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Replay", "重放"))
                .text_size(11.5)
                .line_height(16.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );

    let replay_btn = dt_tactile(
        ui,
        replay_btn_eid(base),
        kui::tr(ui, "Replay edit timeline", "重播修改时间线"),
        6.0,
        kgpui::transparent_black(),
        p.hover,
        kgpui::transparent_black(),
        p.line,
        false,
        false,
        false,
        replay_inner,
        p,
        rm,
    )
        .flex_none();

    kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .pt(6.0)
        .pb(14.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(legend)
        .child(replay_btn)
}

fn build_empty_body(ui: kui_ui::Ui&, p: kui::ProPalette, base: u64) -> kui_ui::El {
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
                .child(kui::pro_icon(ui, kui::ProIcon.Code, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No pull request edits", "暂无代码修改记录"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
                .text_center(),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(320.0)
                .flex_row()
                .justify_center()
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Line additions, removals, and per-file diff bars appear here as edits land.",
                            "智能体修改文件时，增删行数曲线与单文件进度条将实时呈现。",
                        ),
                    )
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.muted)
                        .text_center(),
                ),
        )
}

// --- Interaction Dispatch (Pointer Scrubbing, Edit Piece Hover/Click, File Row Hover/Click, Keyboard) ---

fn find_pos_in_slice(items: const i64[:], target: i64) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx] == target { return idx; }
        idx += 1;
    }
    -1
}

fn process_row_and_piece_interactions(
    dt: DiffTimeline&,
    ui: kui_ui::Ui&,
    base: u64,
    file_rows: const AggregatedFileRow[:],
    rm: bool,
) {
    var next_hov_file_found = false;
    var next_hov_file: u8[..96] = [];
    var cur_hov_piece: i64 = -1;

    let fs_bounds = ui.bounds_of(files_scroll_eid(base));
    let in_files_scroll = fs_bounds.size.width <= 1.0 || pt_in_bounds(fs_bounds, ui.mouse_pos.x, ui.mouse_pos.y);

    var fi: i64 = 0;
    while fi < file_rows.len {
        let frow = file_rows[fi];
        let fr_eid = frow_eid(base, frow.file);
        let fr_bounds = ui.bounds_of(fr_eid);
        var row_is_hov = ui.is_hovered(fr_eid) || (in_files_scroll && pt_in_bounds(fr_bounds, ui.mouse_pos.x, ui.mouse_pos.y));

        // Check per-edit bar pieces (`epiece-{fname}-{e_idx}`)
        var pi: i64 = 0;
        while pi < frow.edit_indices.len {
            let e_idx = frow.edit_indices[pi];
            let ep_eid = epiece_eid(base, frow.file, e_idx);
            if ui.is_hovered(ep_eid) {
                cur_hov_piece = e_idx;
                row_is_hov = true;
            }
            if ui.was_clicked(ep_eid) {
                dt.has_scrub_hover_x = false;
                let next_idx: i64 = if dt.has_inspected && dt.inspected_edit == e_idx { -1 } else { e_idx };
                dt.set_inspected_edit(next_idx, rm);
                // Keep pointer_hovered_piece aligned so stationary hover doesn't immediately re-open toggled-off piece.
                dt.pointer_hovered_piece = e_idx;
            }
            pi += 1;
        }

        if row_is_hov && !next_hov_file_found {
            next_hov_file_found = true;
            next_hov_file = frow.file;
        }

        // Clicking row (outside an edit piece) inspects the last edit for that file (Rust L1563 & L1648).
        if ui.was_clicked(fr_eid) && frow.edit_indices.len > 0 {
            dt.has_scrub_hover_x = false;
            let last_ei = frow.edit_indices[frow.edit_indices.len - 1];
            dt.set_inspected_edit(last_ei, rm);
        }

        fi += 1;
    }

    // Hover-to-inspect on edit bar pieces (rising edge matches GPUI `on_hover(inside == true)`).
    if cur_hov_piece >= 0 && cur_hov_piece != dt.pointer_hovered_piece {
        dt.has_scrub_hover_x = false;
        dt.set_inspected_edit(cur_hov_piece, rm);
    }
    dt.pointer_hovered_piece = cur_hov_piece;

    dt.has_hovered_file = next_hov_file_found;
    if next_hov_file_found {
        dt.hovered_file = next_hov_file;
    } else {
        dt.hovered_file.resize(0);
    }
}

fn process_chart_scrub_and_keyboard(
    dt: DiffTimeline&,
    ui: kui_ui::Ui&,
    base: u64,
    dur_f: f32,
    vis_sorted: const i64[:],
    rm: bool,
) {
    let cm_eid = chart_main_eid(base);
    let cp_eid = chart_plot_eid(base);
    let cm_bounds = ui.bounds_of(cm_eid);
    let cp_bounds = ui.bounds_of(cp_eid);
    if cp_bounds.size.width > 1.0 && cp_bounds.size.height > 1.0 {
        dt.chart_bounds = cp_bounds;
    }

    // Clicking chart focuses `chart-main` for keyboard stepping.
    if ui.was_clicked(cm_eid) || ui.was_clicked(cp_eid) {
        ui.set_focus(cm_eid, false);
    }

    // Pointer scrubbing across `chart-main` (exact match Rust L1323-1352).
    let inside_chart = pt_in_bounds(cm_bounds, ui.mouse_pos.x, ui.mouse_pos.y);
    let moved = ui.has_mouse_move();
    if inside_chart {
        if (moved || !dt.pointer_scrubbing_chart) && vis_sorted.len > 0 && dt.chart_bounds.size.width > 1.0 {
            let bw = max(1.0, dt.chart_bounds.size.width);
            let rel_x = kui_ui::clamp01((ui.mouse_pos.x - dt.chart_bounds.origin.x) / bw);
            dt.has_scrub_hover_x = true;
            dt.scrub_hover_x = rel_x;
            if dt.scrub_slide.omega < 1.0 {
                dt.scrub_slide = kui_ui::slide_snappy(rel_x);
            }
            dt.scrub_slide.set(rel_x, rm);

            let hover_sec = rel_x * dur_f;
            var best_idx = vis_sorted[0];
            var best_dist = abs(dt.edits[best_idx].at_secs - hover_sec);
            var vi: i64 = 1;
            while vi < vis_sorted.len {
                let cand = vis_sorted[vi];
                let d = abs(dt.edits[cand].at_secs - hover_sec);
                if d < best_dist {
                    best_dist = d;
                    best_idx = cand;
                }
                vi += 1;
            }
            dt.set_inspected_edit(best_idx, rm);
        }
        dt.pointer_scrubbing_chart = true;
    } else if dt.pointer_scrubbing_chart {
        dt.pointer_scrubbing_chart = false;
        dt.has_scrub_hover_x = false;
        if dt.has_inspected {
            dt.set_inspected_edit(-1, rm);
        }
    }

    // Keyboard stepping when `chart-main` is focused (`Left`, `Right`, `Home`, `End`, `Escape`, `Return`, `Space`).
    if ui.is_focused(cm_eid) && vis_sorted.len > 0 {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let kn = ui.event_key_name(ev);
                let cur_pos = if dt.has_inspected { find_pos_in_slice(vis_sorted, dt.inspected_edit) } else { -1 };
                if key_is_left(kn) {
                    dt.has_scrub_hover_x = false;
                    let next_pos = if cur_pos >= 0 { max(0, cur_pos - 1) } else { vis_sorted.len - 1 };
                    dt.set_inspected_edit(vis_sorted[next_pos], rm);
                } else if key_is_right(kn) {
                    dt.has_scrub_hover_x = false;
                    let next_pos = if cur_pos >= 0 { min(vis_sorted.len - 1, cur_pos + 1) } else { 0 };
                    dt.set_inspected_edit(vis_sorted[next_pos], rm);
                } else if key_is_home(kn) {
                    dt.has_scrub_hover_x = false;
                    dt.set_inspected_edit(vis_sorted[0], rm);
                } else if key_is_end(kn) {
                    dt.has_scrub_hover_x = false;
                    dt.set_inspected_edit(vis_sorted[vis_sorted.len - 1], rm);
                } else if key_is_escape(kn) {
                    dt.has_scrub_hover_x = false;
                    dt.set_inspected_edit(-1, rm);
                } else if key_is_return(kn) || key_is_space(kn) {
                    dt.has_scrub_hover_x = false;
                    if dt.has_inspected {
                        dt.set_inspected_edit(-1, rm);
                    } else {
                        dt.set_inspected_edit(vis_sorted[0], rm);
                    }
                }
            }
            ev_i += 1;
        }
    }
}

// --- Main Render Entry Point ---

fn render(dt: DiffTimeline&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let base = root_eid(dt.id_str());
    let dur_f = max(1, dt.duration_secs) as f32;

    if dt.scrub_slide.omega < 1.0 {
        dt.scrub_slide = kui_ui::slide_snappy(0.0);
    }

    // 1. Handle Replay button click first so playback state updates on the same frame.
    if !dt.loading && !dt.empty && dt.edits.len > 0 && ui.was_clicked(replay_btn_eid(base)) {
        dt.replay();
    }

    // 2. Compute current elapsed seconds & settle Replay when complete (or immediately under reduced motion).
    var elapsed_s = dt.current_elapsed_secs(rm);
    if dt.replay_from_zero && elapsed_s >= dur_f - 0.05 {
        dt.replay_from_zero = false;
        dt.base_elapsed_secs = dur_f;
        elapsed_s = dur_f;
    }

    // Only request RAF while actually advancing live/replaying or shimmering loading (0 idle RAF once settled!).
    let still_animating = (dt.live || dt.replay_from_zero) && elapsed_s < dur_f - 0.05 && !rm;
    if still_animating || (dt.loading && !rm) {
        ui.request_animation_frame();
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let card_border = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.065) };
    let agent_mark_c = if p.dark {
        kui_ui::rgb(0x4d8dff).opacity(217.0 / 255.0)
    } else {
        kui_ui::rgb(0x0060e2).opacity(199.0 / 255.0)
    };

    let wall_ms = max(0.0, (kui_ui::now_secs() - dt.started_at) as f32 * 1000.0);
    let is_live_now = dt.live && elapsed_s < dur_f - 0.05;

    // 3. Measure responsive card width without forcing overflow.
    let vp_changed = abs(dt.last_vp_w - ui.viewport_w) > 0.5;
    dt.last_vp_w = ui.viewport_w;
    let est_card_w = min(580.0, max(240.0, ui.viewport_w));
    let card_bounds = ui.bounds_of(card_eid(base));
    let card_w = if !vp_changed && card_bounds.size.width > 40.0 {
        min(580.0, card_bounds.size.width)
    } else {
        est_card_w
    };
    let narrow = card_w < 460.0;

    // 4. Aggregate visible edits & per-file rows.
    let vis_sorted = collect_visible_edit_indices(dt.edits, elapsed_s);
    let file_rows = aggregate_visible_files(dt.edits, elapsed_s);

    // 5. Process pointer/keyboard interactions on normal state.
    if !dt.loading && !dt.empty && dt.edits.len > 0 {
        process_row_and_piece_interactions(dt, ui, base, file_rows, rm);
        process_chart_scrub_and_keyboard(dt, ui, base, dur_f, vis_sorted, rm);
    }

    var total_added: i64 = 0;
    var total_removed: i64 = 0;
    var r_idx: i64 = 0;
    while r_idx < file_rows.len {
        total_added += file_rows[r_idx].added;
        total_removed += file_rows[r_idx].removed;
        r_idx += 1;
    }
    let net_delta = total_added - total_removed;
    let latest_edit_idx: i64 = if vis_sorted.len > 0 { vis_sorted[vis_sorted.len - 1] } else { -1 };

    let header = build_header(
        dt, ui, p, base, agent_mark_c, is_live_now,
        latest_edit_idx, total_added, total_removed, file_rows.len, narrow,
    );

    // 6. Loading skeleton state (Rust L757-799)
    if dt.loading {
        let phase: f32 = if rm { 0.5 } else { frac_f32(wall_ms / 1100.0) };
        let avail_skel = max(120.0, card_w - 34.0);
        let w_chart = min(540.0, avail_skel);
        let w_r0 = min(520.0, avail_skel * (520.0 / 540.0));
        let w_r1 = min(480.0, avail_skel * (480.0 / 540.0));
        let w_r2 = min(500.0, avail_skel * (500.0 / 540.0));

        let loading_card = kui_ui::div(ui)
            .id_u64(card_eid(base))
            .w_full()
            .max_w(580.0)
            .rounded(10.0)
            .bg(card_bg)
            .border_1()
            .border_color(card_border)
            .shadow(dt_card_shadow(p.dark))
            .flex_col()
            .gap(14.0)
            .pb(16.0)
            .child(header)
            .child(
                kui_ui::div(ui)
                    .id_u64(loading_eid(base))
                    .busy(true)
                    .w_full()
                    .px_pad(16.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, w_chart, 150.0, 8.0, phase)),
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .px_pad(16.0)
                    .flex_col()
                    .gap(6.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, w_r0, 22.0, 6.0, phase + 0.1))
                    .child(kui::pro_skeleton_bar_shimmer(ui, w_r1, 22.0, 6.0, phase + 0.2))
                    .child(kui::pro_skeleton_bar_shimmer(ui, w_r2, 22.0, 6.0, phase + 0.3)),
            );

        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(loading_card);
    }

    // 7. Empty state (Rust L801-833)
    if dt.empty || dt.edits.len == 0 {
        var empty_card = kui_ui::div(ui)
            .id_u64(card_eid(base))
            .w_full()
            .max_w(580.0)
            .rounded(10.0)
            .bg(card_bg)
            .border_1()
            .border_color(card_border)
            .flex_col()
            .child(header)
            .child(build_empty_body(ui, p, base));
        if !p.dark {
            empty_card = empty_card.shadow_sm();
        }
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(empty_card);
    }

    // 8. Responsive chart width (`cw`) derived from measured plot bounds (NEVER hardcoded 508px!)
    let est_cw = max(80.0, card_w - 2.0 - SCALE_W - 16.0);
    let measured_plot = ui.bounds_of(chart_plot_eid(base));
    let cw = if !vp_changed && measured_plot.size.width > 4.0 {
        min(measured_plot.size.width, est_cw + 1.0)
    } else {
        est_cw
    };
    dt.last_chart_w = cw;

    // 9. Determine valid visible inspected edit (NEVER compares index against `vis_count`!).
    let inspected_valid = dt.has_inspected
        && dt.inspected_edit >= 0
        && dt.inspected_edit < dt.edits.len
        && dt.edits[dt.inspected_edit].at_secs <= elapsed_s + 0.001;
    let inspected_x_frac: f32 = if inspected_valid {
        kui_ui::clamp01(dt.edits[dt.inspected_edit].at_secs / dur_f)
    } else {
        0.0
    };

    let scrub_raw, scrub_moving = dt.scrub_slide.value(rm);
    if scrub_moving {
        ui.request_animation_frame();
    }
    let scrub_x_frac = kui_ui::clamp01(scrub_raw);
    let scrub_alpha = kui::pro_spring_f32(
        ui,
        scrub_a_eid(base),
        if inspected_valid || dt.has_scrub_hover_x { 1.0 } else { 0.0 },
        0.16,
    );
    dt.last_scrub_x = scrub_x_frac;
    dt.last_scrub_alpha = scrub_alpha;

    let y_max = compute_y_scale_max(dt.edits);
    let y_max_f = y_max as f32;
    let glow_phase: f32 = if rm { 0.0 } else { frac_f32(wall_ms / 1600.0) };

    let y_scale_col = build_y_scale(ui, p, y_max);
    let chart_canvas = build_chart_canvas(
        ui, p, dt.edits, vis_sorted, elapsed_s, dur_f, y_max_f, cw,
        is_live_now, dt.has_hovered_file, dt.hovered_file,
        inspected_valid, inspected_x_frac, scrub_x_frac, scrub_alpha,
        glow_phase, card_bg, rm,
    );
    let chart_plot = kui_ui::div(ui)
        .id_u64(chart_plot_eid(base))
        .w_full()
        .h(CHART_H)
        .relative()
        .child(chart_canvas);

    let x_axis = build_x_axis(ui, p, base, dt.duration_secs, cw, scrub_x_frac, scrub_alpha);

    var chart_main = kui_ui::div(ui)
        .id_u64(chart_main_eid(base))
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(
            ui,
            "Lines added and removed over time; use Left and Right arrow keys to step through edits",
            "随时间累加的增删代码行数曲线；使用左右方向键逐步检视每次修改",
        ))
        .tab_index(0)
        .flex_1()
        .min_w_0()
        .relative()
        .rounded(4.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_col()
        .child(chart_plot)
        .child(x_axis);

    // 10. Floating `258px` diff preview popover (`.overlay()`, `pro_phase` presence, zero layout shift!)
    var pop_edit_idx: i64 = -1;
    if inspected_valid {
        pop_edit_idx = dt.inspected_edit;
        dt.has_last_inspected = true;
        dt.last_inspected_edit = pop_edit_idx;
    } else if dt.has_last_inspected && dt.last_inspected_edit >= 0 && dt.last_inspected_edit < dt.edits.len {
        pop_edit_idx = dt.last_inspected_edit;
    }
    if pop_edit_idx >= 0 {
        let tip_el, tip_vis = build_diff_popover(
            ui, p, base, dt.edits[pop_edit_idx], inspected_valid, dur_f, cw,
        );
        if tip_vis {
            chart_main = chart_main.child(tip_el);
        }
    } else {
        let _ = kui::pro_phase(ui, diff_tip_eid(base), false, 0.20, 0.15);
    }

    let chart_body = kui_ui::div(ui)
        .w_full()
        .pt(22.0)
        .pr(16.0)
        .pb(6.0)
        .flex_row()
        .items_start()
        .child(y_scale_col)
        .child(chart_main);

    // 11. Per-file diff bars with sliding wash (`file-wash-y`), spotlight dimming, and stable `min_h`
    let max_file_churn = compute_max_file_churn(dt.edits);

    var has_active_file = false;
    var active_file_name: u8[..96] = [];
    if inspected_valid {
        has_active_file = true;
        active_file_name = dt.edits[dt.inspected_edit].file;
    } else if dt.has_hovered_file && dt.hovered_file.len > 0 {
        has_active_file = true;
        active_file_name = dt.hovered_file;
    } else if is_live_now && latest_edit_idx >= 0 && latest_edit_idx < dt.edits.len {
        has_active_file = true;
        active_file_name = dt.edits[latest_edit_idx].file;
    }

    var active_row_idx: i64 = -1;
    if has_active_file {
        var ai: i64 = 0;
        while ai < file_rows.len {
            if bytes_eq(file_rows[ai].file, active_file_name) {
                active_row_idx = ai;
                break;
            }
            ai += 1;
        }
    }

    let wash_target = (if active_row_idx >= 0 { active_row_idx } else { 0 }) * FILE_ROW_H;
    let wash_y = kui::pro_spring_f32(ui, file_wash_y_eid(base), wash_target, 0.28);
    dt.last_wash_y = wash_y;

    let any_file_hovered = kui::pro_spring_f32(
        ui,
        fany_hov_eid(base),
        if dt.has_hovered_file { 1.0 } else { 0.0 },
        0.20,
    );

    var files_list = kui_ui::div(ui)
        .w_full()
        .relative()
        .flex_col();
    if active_row_idx >= 0 {
        files_list = files_list.child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .top(wash_y)
                .h(FILE_ROW_H)
                .rounded(7.0)
                .bg(p.hover),
        );
    }

    let file_col_w = min(196.0, max(120.0, card_w * 0.40));
    files_list = append_file_rows(
        files_list,
        ui,
        p,
        base,
        dt.edits,
        file_rows,
        max_file_churn,
        has_active_file,
        active_file_name,
        dt.has_hovered_file,
        dt.hovered_file,
        any_file_hovered,
        inspected_valid,
        dt.inspected_edit,
        file_col_w,
        rm,
    );

    let min_rows_h = min(dt.edits.len, dt.max_rows) * FILE_ROW_H;
    let max_rows_h = dt.max_rows * FILE_ROW_H;
    var files_scroll = kui_ui::div(ui)
        .id_u64(files_scroll_eid(base))
        .role(kgpui::Role.List)
        .aria_label(kui::tr(ui, "Modified files", "已修改文件列表"))
        .w_full()
        .min_h(min_rows_h)
        .max_h(max_rows_h)
        .child(files_list);
    if file_rows.len > dt.max_rows {
        files_scroll = files_scroll.overflow_y_scroll();
    }

    let files_wrap = kui_ui::div(ui)
        .w_full()
        .px_pad(8.0)
        .pt(2.0)
        .pb(8.0)
        .child(files_scroll);

    // 12. Footer legend + tactile Replay button
    let footer = build_footer(ui, p, base, net_delta, rm);

    var card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(580.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .flex_col()
        .child(header)
        .child(chart_body)
        .child(files_wrap)
        .child(footer);
    if !p.dark {
        card = card.shadow_sm();
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

// Argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, dt: DiffTimeline&) -> kui_ui::El {
    render(dt, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: DiffTimeline[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("diff-timeline"); }
    var out: u8[..48] = [];
    format(out, "diff-timeline-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(DiffTimeline {}); }
    let dt .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        dt = new(sid);
    }
    dt.render(ui)
}
