// RepoMap — Codebase treemap with live coding agents hopping across files,
// bottom-up diff fills, sweeping write sheen, dashed read outlines, blinking orange conflict alerts,
// agent isolation pills, responsive width sensing, keyboard navigation, and floating bidirectional inspector.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/repo_map.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("repo-map")

namespace kui_repo_map;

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

// --- Constants & Capacity Limits ---

const DEFAULT_MAP_W: f32 = 756.0;
const DEFAULT_MAP_H: f32 = 340.0;
const FOLDER_GAP: f32 = 4.0;
const TILE_GAP: f32 = 3.0;
const FOLDER_HEAD_H: f32 = 20.0;
const TIP_W: f32 = 264.0;
const TAU_F32: f32 = 6.28318530718;

const MAX_FILES: i64 = 48;
const MAX_EDITS_PER_FILE: i64 = 12;
const MAX_AGENTS: i64 = 16;
const MAX_FOLDERS: i64 = 32;
const MAX_HOP_TIMESTAMPS: i64 = 64;
const MAX_EVENTS: i64 = 32;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:repo_map:slot0",  "demo:repo_map:slot1",
    "demo:repo_map:slot2",  "demo:repo_map:slot3",
    "demo:repo_map:slot4",  "demo:repo_map:slot5",
    "demo:repo_map:slot6",  "demo:repo_map:slot7",
    "demo:repo_map:slot8",  "demo:repo_map:slot9",
    "demo:repo_map:slot10", "demo:repo_map:slot11",
    "demo:repo_map:slot12", "demo:repo_map:slot13",
    "demo:repo_map:slot14", "demo:repo_map:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in repo_map.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn eid_idx(base: u64, prefix: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(base, prefix), idx)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "repo-map" })
}

fn treemap_eid(base: u64) -> u64 { eid_key(base, "treemap") }
fn step_eid(base: u64) -> u64 { eid_key(base, "hop-step") }
fn load_repo_eid(base: u64) -> u64 { eid_key(base, "load-repo") }
fn conflict_cnt_eid(base: u64) -> u64 { eid_key(base, "conflict-cnt") }
fn changed_cnt_eid(base: u64) -> u64 { eid_key(base, "changed-cnt") }
fn rm_tip_x_eid(base: u64) -> u64 { eid_key(base, "rm-tip-x") }
fn rm_tip_pop_eid(base: u64) -> u64 { eid_key(base, "rm-tip-pop") }
fn rm_tip_vtx_eid(base: u64) -> u64 { eid_key(base, "rm-tip-vtx") }
fn rm_tip_loc_eid(base: u64) -> u64 { eid_key(base, "rm-tip-loc") }
fn rm_tip_hit_eid(base: u64) -> u64 { eid_key(base, "rm-tip-hit") }

fn ag_pill_eid(base: u64, agent_id: const u8[:]) -> u64 { eid_pair(base, "ag-pill", agent_id) }
fn ag_pop_eid(base: u64, agent_id: const u8[:]) -> u64 { eid_pair(base, "ag-pop", agent_id) }
fn ag_cnt_eid(base: u64, agent_id: const u8[:]) -> u64 { eid_pair(base, "ag-cnt", agent_id) }
fn pinx_eid(base: u64, agent_id: const u8[:]) -> u64 { eid_pair(base, "pinx", agent_id) }
fn piny_eid(base: u64, agent_id: const u8[:]) -> u64 { eid_pair(base, "piny", agent_id) }
fn pinop_eid(base: u64, agent_id: const u8[:]) -> u64 { eid_pair(base, "pinop", agent_id) }

fn rm_fop_eid(base: u64, f_idx: i64) -> u64 { eid_idx(base, "rm-fop", f_idx) }
fn tile_eid(base: u64, fi: i64) -> u64 { eid_idx(base, "tile", fi) }
fn rm_top_eid(base: u64, fi: i64) -> u64 { eid_idx(base, "rm-top", fi) }
fn rm_thot_eid(base: u64, fi: i64) -> u64 { eid_idx(base, "rm-thot", fi) }
fn tchk_eid(base: u64, fi: i64) -> u64 { eid_idx(base, "tchk", fi) }
fn tadd_eid(base: u64, fi: i64) -> u64 { eid_idx(base, "tadd", fi) }
fn tdel_eid(base: u64, fi: i64) -> u64 { eid_idx(base, "tdel", fi) }
fn tloc_eid(base: u64, fi: i64) -> u64 { eid_idx(base, "tloc", fi) }
fn rm_ed_chk_eid(base: u64, ed_i: i64, agent_id: const u8[:]) -> u64 {
    kui_ui::eid_child(eid_idx(base, "rm-ed-chk", ed_i), agent_id)
}
fn rm_ed_add_eid(base: u64, ed_i: i64) -> u64 { eid_idx(base, "rm-ed-add", ed_i) }
fn rm_ed_del_eid(base: u64, ed_i: i64) -> u64 { eid_idx(base, "rm-ed-del", ed_i) }

// --- UTF-8 Safe Bounded Buffers, Strings, Shadow & Math Helpers ---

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

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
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

fn pro_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types & Fluent Builders (1:1 Rust Parity) ---

// Current activity mode of a `RepoAgent` on its target file.
enum RepoAction {
    Edit,
    Read,
}

// Historical or committed line-change attribution on a `RepoFile`.
struct RepoEdit {
    agent_id: u8[..48] = [],
    added: i64 = 0,
    removed: i64 = 0,
}

fn edit_new(agent_id: const u8[:], added: i64, removed: i64) -> RepoEdit {
    RepoEdit {
        agent_id: buf48(agent_id),
        added: max(0, added),
        removed: max(0, removed),
    }
}

fn new(agent_id: const u8[:], added: i64, removed: i64) -> RepoEdit {
    edit_new(agent_id, added, removed)
}

// One repository file tile rendered inside `RepoMap`.
struct RepoFile {
    path: u8[..128] = [],
    lines: i64 = 10,
    edits: RepoEdit[..12] = [],
}

fn file_new(path: const u8[:], lines: i64) -> RepoFile {
    RepoFile {
        path: buf128(path),
        lines: max(10, lines),
        ..
    }
}

fn new(path: const u8[:], lines: i64) -> RepoFile {
    file_new(path, lines)
}

fn with_edit(file: RepoFile, agent_id: const u8[:], added: i64, removed: i64) -> RepoFile {
    var out = file;
    if out.edits.len < MAX_EDITS_PER_FILE {
        let ed = edit_new(agent_id, added, removed);
        let next_len = out.edits.len + 1;
        out.edits.resize(next_len, RepoEdit {});
        out.edits[next_len - 1] = ed;
    }
    out
}

fn with_edits(file: RepoFile, edits: const RepoEdit[:]) -> RepoFile {
    var out = file;
    let count = min(edits.len, MAX_EDITS_PER_FILE);
    out.edits.resize(count, RepoEdit {});
    var idx: i64 = 0;
    while idx < count {
        out.edits[idx] = edits[idx];
        idx += 1;
    }
    out
}

fn file_basename(file: const RepoFile&) -> u8[..128] {
    var last_slash: i64 = -1;
    var idx: i64 = 0;
    while idx < file.path.len {
        if file.path[idx] == '/' {
            last_slash = idx;
        }
        idx += 1;
    }
    if last_slash >= 0 && last_slash + 1 <= file.path.len {
        return buf128(file.path[(last_slash + 1)..file.path.len]);
    }
    file.path
}

fn file_folder_key(file: const RepoFile&, depth: i64) -> u8[..128] {
    var slash_cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < file.path.len {
        if file.path[idx] == '/' {
            slash_cnt += 1;
        }
        idx += 1;
    }
    if slash_cnt == 0 {
        return buf128("/");
    }
    let take_n = min(slash_cnt, max(1, depth));
    var seen: i64 = 0;
    var cut: i64 = 0;
    var pos: i64 = 0;
    while pos < file.path.len {
        if file.path[pos] == '/' {
            seen += 1;
            if seen == take_n {
                cut = pos;
                break;
            }
        }
        pos += 1;
    }
    buf128(file.path[0..cut])
}

// One coding agent working inside `RepoMap`.
struct RepoAgent {
    id: u8[..48] = [],
    name: u8[..64] = [],
    has_name_zh: bool = false,
    name_zh: u8[..64] = [],
    color_idx: i64 = 0,
    has_file: bool = false,
    file: u8[..128] = [],
    action: RepoAction = RepoAction.Edit,
    has_task: bool = false,
    task: u8[..128] = [],
    has_task_zh: bool = false,
    task_zh: u8[..128] = [],
}

fn agent_new(id: const u8[:], name: const u8[:]) -> RepoAgent {
    RepoAgent {
        id: buf48(id),
        name: buf64(name),
        color_idx: 0,
        action: RepoAction.Edit,
        ..
    }
}

fn new(id: const u8[:], name: const u8[:]) -> RepoAgent {
    agent_new(id, name)
}

fn with_name_zh(ag: RepoAgent, name_zh: const u8[:]) -> RepoAgent {
    var out = ag;
    out.name_zh = buf64(name_zh);
    out.has_name_zh = name_zh.len > 0;
    out
}

fn with_color_idx(ag: RepoAgent, color_idx: i64) -> RepoAgent {
    var out = ag;
    out.color_idx = color_idx;
    out
}

fn with_target(ag: RepoAgent, file: const u8[:], action: RepoAction) -> RepoAgent {
    var out = ag;
    out.has_file = file.len > 0;
    out.file = buf128(file);
    out.action = action;
    out
}

fn with_task(ag: RepoAgent, task: const u8[:]) -> RepoAgent {
    var out = ag;
    out.has_task = task.len > 0;
    out.task = buf128(task);
    out
}

fn with_task_zh(ag: RepoAgent, task_zh: const u8[:]) -> RepoAgent {
    var out = ag;
    out.has_task_zh = task_zh.len > 0;
    out.task_zh = buf128(task_zh);
    out
}

fn agent_display_name(ag: const RepoAgent&, zh: bool) -> u8[..64] {
    if zh && ag.has_name_zh {
        return ag.name_zh;
    }
    ag.name
}

fn agent_display_task(ag: const RepoAgent&, zh: bool) -> u8[..128], bool {
    if !ag.has_task {
        var empty_t: u8[..128] = [];
        return empty_t, false;
    }
    if zh && ag.has_task_zh {
        return ag.task_zh, true;
    }
    return ag.task, true;
}

fn repo_agent_brand_seed(ag: const RepoAgent&) -> u8[..48] {
    if bytes_eq(ag.id, "auth") { return buf48("claude"); }
    if bytes_eq(ag.id, "ui") { return buf48("gpt"); }
    if bytes_eq(ag.id, "test") { return buf48("gemini"); }
    if bytes_eq(ag.id, "docs") { return buf48("deepseek"); }
    ag.id
}

fn agent_accent(color_idx: i64, p: kui::ProPalette) -> kgpui::Hsla {
    let slot = ((color_idx % 5) + 5) % 5;
    if slot == 0 { return p.purple; }
    if slot == 1 { return p.cyan; }
    if slot == 2 { return p.green; }
    if slot == 3 { return p.pink; }
    p.teal
}

// --- Treemap Geometry & Layout (1:1 Rust `layout_treemap` & `compute_repo_layout`) ---

struct RectF {
    x: f32 = 0.0,
    y: f32 = 0.0,
    w: f32 = 0.0,
    h: f32 = 0.0,
}

recursive fn layout_treemap_range(
    weights: const f32[:],
    start: i64,
    end: i64,
    rect: RectF,
    gap: f32,
    out: RectF[:],
) {
    let n = end - start;
    if n <= 0 { return; }
    if n == 1 || rect.w <= 2.0 || rect.h <= 2.0 {
        var fill_i = start;
        while fill_i < end {
            out[fill_i] = rect;
            fill_i += 1;
        }
        return;
    }

    var total: f32 = 0.0;
    var sum_i = start;
    while sum_i < end {
        let w = if weights[sum_i] > 1.0 { weights[sum_i] } else { 1.0 };
        total += w;
        sum_i += 1;
    }

    let half = total * 0.5;
    var acc: f32 = 0.0;
    var split = start + 1;
    var best_diff: f32 = 1000000000.0;
    var sp_i = start;
    while sp_i < end - 1 {
        let w = if weights[sp_i] > 1.0 { weights[sp_i] } else { 1.0 };
        acc += w;
        let diff = abs(acc - half);
        if diff < best_diff {
            best_diff = diff;
            split = sp_i + 1;
        }
        sp_i += 1;
    }

    var left_sum: f32 = 0.0;
    var ls_i = start;
    while ls_i < split {
        let w = if weights[ls_i] > 1.0 { weights[ls_i] } else { 1.0 };
        left_sum += w;
        ls_i += 1;
    }

    let denom = if total > 1.0 { total } else { 1.0 };
    let ratio = kui_ui::clampf(left_sum / denom, 0.14, 0.86);

    let usable_w = max(2.0, rect.w - gap);
    let min_child_w = min(usable_w * ratio, usable_w * (1.0 - ratio));
    let split_horiz = rect.w >= rect.h * 1.08 && !(min_child_w < 84.0 && rect.h >= 72.0);

    var r_a = rect;
    var r_b = rect;
    if split_horiz {
        let w_a = usable_w * ratio;
        let w_b = max(1.0, usable_w - w_a);
        r_a = RectF { x: rect.x, y: rect.y, w: w_a, h: rect.h };
        r_b = RectF { x: rect.x + w_a + gap, y: rect.y, w: w_b, h: rect.h };
    } else {
        let usable_h = max(2.0, rect.h - gap);
        let h_a = usable_h * ratio;
        let h_b = max(1.0, usable_h - h_a);
        r_a = RectF { x: rect.x, y: rect.y, w: rect.w, h: h_a };
        r_b = RectF { x: rect.x, y: rect.y + h_a + gap, w: rect.w, h: h_b };
    }

    layout_treemap_range(weights, start, split, r_a, gap, out);
    layout_treemap_range(weights, split, end, r_b, gap, out);
}

struct FolderLayout {
    name: u8[..128] = [],
    rect: RectF = RectF {},
    file_indices: i64[..48] = [],
}

struct ComputedMap {
    folders: FolderLayout[..32] = [],
    tile_rects: RectF[..48] = [],
}

fn find_folder_slot(folders: const FolderLayout[:], key: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < folders.len {
        if bytes_eq(folders[idx].name, key) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn compute_repo_layout(files: const RepoFile[:], depth: i64, map_w: f32, map_h: f32) -> ComputedMap {
    var result = ComputedMap {};
    let n_files = min(files.len, MAX_FILES);
    result.tile_rects.resize(n_files, RectF {});

    var fi: i64 = 0;
    while fi < n_files {
        let key = file_folder_key(files[fi], depth);
        var slot = find_folder_slot(result.folders, key);
        if slot < 0 && result.folders.len < MAX_FOLDERS {
            slot = result.folders.len;
            result.folders.resize(slot + 1, FolderLayout {});
            result.folders[slot] = FolderLayout { name: key, .. };
        }
        if slot >= 0 && result.folders[slot].file_indices.len < MAX_FILES {
            let next_k = result.folders[slot].file_indices.len + 1;
            result.folders[slot].file_indices.resize(next_k, 0);
            result.folders[slot].file_indices[next_k - 1] = fi;
        }
        fi += 1;
    }

    let n_folders = result.folders.len;
    if n_folders == 0 {
        return result;
    }

    var folder_weights: f32[..32] = [];
    folder_weights.resize(n_folders, 0.0);
    var g: i64 = 0;
    while g < n_folders {
        var fsum: f32 = 0.0;
        var k: i64 = 0;
        while k < result.folders[g].file_indices.len {
            let idx_f = result.folders[g].file_indices[k];
            fsum += files[idx_f].lines;
            k += 1;
        }
        folder_weights[g] = max(20.0, fsum);
        g += 1;
    }

    var folder_rects: RectF[..32] = [];
    folder_rects.resize(n_folders, RectF {});
    let outer = RectF {
        x: 4.0,
        y: 4.0,
        w: max(40.0, map_w - 8.0),
        h: max(40.0, map_h - 8.0),
    };
    layout_treemap_range(folder_weights, 0, n_folders, outer, FOLDER_GAP, folder_rects);

    var fg: i64 = 0;
    while fg < n_folders {
        let f_rect = folder_rects[fg];
        result.folders[fg].rect = f_rect;
        let sub_n = result.folders[fg].file_indices.len;
        if sub_n > 0 {
            var f_weights: f32[..48] = [];
            f_weights.resize(sub_n, 0.0);
            var sk: i64 = 0;
            while sk < sub_n {
                let idx_f = result.folders[fg].file_indices[sk];
                f_weights[sk] = files[idx_f].lines;
                sk += 1;
            }
            var sub_rects: RectF[..48] = [];
            sub_rects.resize(sub_n, RectF {});
            let inner = RectF {
                x: f_rect.x + 3.5,
                y: f_rect.y + FOLDER_HEAD_H,
                w: max(8.0, f_rect.w - 7.0),
                h: max(8.0, f_rect.h - FOLDER_HEAD_H - 3.5),
            };
            layout_treemap_range(f_weights, 0, sub_n, inner, TILE_GAP, sub_rects);
            var rk: i64 = 0;
            while rk < sub_n {
                let idx_f = result.folders[fg].file_indices[rk];
                result.tile_rects[idx_f] = sub_rects[rk];
                rk += 1;
            }
        }
        fg += 1;
    }

    result
}

// --- Typed Events (1:1 Rust `RepoMapEvent`) ---

enum RepoMapEvent {
    AgentIsolated { has_agent_id: bool, agent_id: u8[..48] },
    FileSelected { has_path: bool, path: u8[..128] },
    AgentsStepped,
}

// Per-file hop timestamp entry (1:1 Rust `HashMap<SharedString, Instant>`).
struct HopTimestamp {
    path: u8[..128] = [],
    at_secs: f64 = 0.0,
}

// --- Default Repository Data (1:1 Rust `default_repo_files` & `default_repo_agents`) ---

fn default_repo_files() -> RepoFile[..48] {
    var list: RepoFile[..48] = [];
    list.resize(23, RepoFile {});
    // src/app
    list[0]  = file_new("src/app/layout.tsx", 140);
    list[1]  = file_new("src/app/page.tsx", 220);
    list[2]  = file_new("src/app/login/page.tsx", 180).with_edit("ui", 19, 7);
    list[3]  = file_new("src/app/settings/page.tsx", 260);
    list[4]  = file_new("src/app/api/auth/route.ts", 120);
    // src/components
    list[5]  = file_new("src/components/LoginForm.tsx", 210).with_edit("ui", 36, 14);
    list[6]  = file_new("src/components/Header.tsx", 150);
    list[7]  = file_new("src/components/Sidebar.tsx", 190);
    list[8]  = file_new("src/components/Button.tsx", 90);
    list[9]  = file_new("src/components/Dialog.tsx", 170);
    list[10] = file_new("src/components/Toast.tsx", 80).with_edit("ui", 12, 0);
    // src/lib
    list[11] = file_new("src/lib/auth.ts", 320).with_edit("auth", 64, 12);
    list[12] = file_new("src/lib/session.ts", 240);
    list[13] = file_new("src/lib/api.ts", 280).with_edit("auth", 28, 6);
    list[14] = file_new("src/lib/db.ts", 160);
    list[15] = file_new("src/lib/utils.ts", 110);
    // tests
    list[16] = file_new("tests/auth.test.ts", 230).with_edit("test", 58, 3);
    list[17] = file_new("tests/session.test.ts", 150);
    list[18] = file_new("tests/login.spec.ts", 170);
    // docs
    list[19] = file_new("docs/auth.md", 130);
    list[20] = file_new("docs/setup.md", 90);
    // root
    list[21] = file_new("package.json", 70);
    list[22] = file_new("README.md", 110);
    list
}

fn default_repo_agents() -> RepoAgent[..16] {
    var list: RepoAgent[..16] = [];
    list.resize(4, RepoAgent {});
    list[0] = agent_new("auth", "Auth agent")
        .with_name_zh("鉴权智能体")
        .with_color_idx(0)
        .with_target("src/lib/session.ts", RepoAction.Edit)
        .with_task("Adding refresh token rotation")
        .with_task_zh("实现刷新令牌轮换机制");
    list[1] = agent_new("ui", "UI agent")
        .with_name_zh("界面智能体")
        .with_color_idx(1)
        .with_target("src/lib/session.ts", RepoAction.Edit)
        .with_task("Reading session expiry hook")
        .with_task_zh("接入会话过期提醒钩子");
    list[2] = agent_new("test", "Test agent")
        .with_name_zh("测试智能体")
        .with_color_idx(2)
        .with_target("tests/session.test.ts", RepoAction.Edit)
        .with_task("Writing session renewal assertions")
        .with_task_zh("编写会话续期集成断言");
    list[3] = agent_new("docs", "Docs agent")
        .with_name_zh("文档智能体")
        .with_color_idx(4)
        .with_target("docs/auth.md", RepoAction.Read)
        .with_task("Checking OAuth token spec")
        .with_task_zh("核对 OAuth 令牌规范文档");
    list
}

// --- Stateful `RepoMap` Component (1:1 Rust Parity) ---

struct RepoMap {
    id: u8[..48] = [],
    title: u8[..64] = [],
    branch: u8[..64] = [],
    files: RepoFile[..48] = [],
    agents: RepoAgent[..16] = [],
    depth: i64 = 2,
    map_height: f32 = DEFAULT_MAP_H,
    has_isolated_agent: bool = false,
    isolated_agent: u8[..48] = [],
    has_hovered_agent: bool = false,
    hovered_agent: u8[..48] = [],
    has_hovered_file: bool = false,
    hovered_file: i64 = -1,
    has_focused_file: bool = false,
    focused_file: i64 = -1,
    has_last_tip_idx: bool = false,
    last_tip_idx: i64 = -1,
    hover_dismissed_eid: u64 = 0,
    measured_width: f32 = DEFAULT_MAP_W,
    hop_timestamps: HopTimestamp[..64] = [],
    hop_tick: i64 = 0,
    started_at_secs: f64 = 0.0,
    loading: bool = false,
    empty: bool = false,
    events: RepoMapEvent[..32] = [],
}

fn push_event(m: RepoMap&, ev: RepoMapEvent) {
    if m.events.len < MAX_EVENTS {
        let next_n = m.events.len + 1;
        m.events.resize(next_n, RepoMapEvent.AgentsStepped);
        m.events[next_n - 1] = ev;
    }
}

fn set_hop_timestamp(m: RepoMap&, path: const u8[:], at_secs: f64) {
    var idx: i64 = 0;
    while idx < m.hop_timestamps.len {
        if bytes_eq(m.hop_timestamps[idx].path, path) {
            m.hop_timestamps[idx].at_secs = at_secs;
            return;
        }
        idx += 1;
    }
    if m.hop_timestamps.len < MAX_HOP_TIMESTAMPS {
        let next_n = m.hop_timestamps.len + 1;
        m.hop_timestamps.resize(next_n, HopTimestamp {});
        m.hop_timestamps[next_n - 1] = HopTimestamp { path: buf128(path), at_secs: at_secs };
    }
}

fn get_hop_timestamp(m: const RepoMap&, path: const u8[:]) -> f64, bool {
    var idx: i64 = 0;
    while idx < m.hop_timestamps.len {
        if bytes_eq(m.hop_timestamps[idx].path, path) {
            return m.hop_timestamps[idx].at_secs, true;
        }
        idx += 1;
    }
    return 0.0, false;
}

fn seed_agent_hop_timestamps(m: RepoMap&, at_secs: f64) {
    var idx: i64 = 0;
    while idx < m.agents.len {
        if m.agents[idx].has_file {
            set_hop_timestamp(m, m.agents[idx].file, at_secs);
        }
        idx += 1;
    }
}

fn map_new(id_str: const u8[:]) -> RepoMap {
    let now = kui_ui::now_secs();
    var m = RepoMap {
        id: buf48(if id_str.len > 0 { id_str } else { "repo-map" }),
        title: buf64("acme/web"),
        branch: buf64("feat/token-refresh"),
        files: default_repo_files(),
        agents: default_repo_agents(),
        depth: 2,
        map_height: DEFAULT_MAP_H,
        measured_width: DEFAULT_MAP_W,
        started_at_secs: now,
        ..
    };
    seed_agent_hop_timestamps(m, now);
    m
}

fn new(id_str: const u8[:]) -> RepoMap {
    map_new(id_str)
}

fn with_title(m: RepoMap, title: const u8[:]) -> RepoMap {
    var out = m;
    out.title = buf64(title);
    out
}

fn with_branch(m: RepoMap, branch: const u8[:]) -> RepoMap {
    var out = m;
    out.branch = buf64(branch);
    out
}

fn with_files(m: RepoMap, files_in: const RepoFile[:]) -> RepoMap {
    var out = m;
    out.files.resize(0);
    var src_i: i64 = 0;
    while src_i < files_in.len && out.files.len < MAX_FILES {
        let cand_path = files_in[src_i].path;
        var dup = false;
        var check_i: i64 = 0;
        while check_i < out.files.len {
            if bytes_eq(out.files[check_i].path, cand_path) {
                dup = true;
                break;
            }
            check_i += 1;
        }
        if !dup {
            let next_n = out.files.len + 1;
            out.files.resize(next_n, RepoFile {});
            out.files[next_n - 1] = files_in[src_i];
        }
        src_i += 1;
    }
    out.has_focused_file = false;
    out.focused_file = -1;
    out.has_hovered_file = false;
    out.hovered_file = -1;
    out.has_last_tip_idx = false;
    out.last_tip_idx = -1;
    out
}

fn with_agents(m: RepoMap, agents_in: const RepoAgent[:]) -> RepoMap {
    var out = m;
    let count = min(agents_in.len, MAX_AGENTS);
    out.agents.resize(count, RepoAgent {});
    var idx: i64 = 0;
    while idx < count {
        out.agents[idx] = agents_in[idx];
        idx += 1;
    }
    seed_agent_hop_timestamps(out, kui_ui::now_secs());
    out
}

fn with_depth(m: RepoMap, depth: i64) -> RepoMap {
    var out = m;
    out.depth = max(1, depth);
    out
}

fn with_height(m: RepoMap, height: f32) -> RepoMap {
    var out = m;
    out.map_height = max(220.0, height);
    out
}

fn with_isolated_agent(m: RepoMap, agent_id: const u8[:]) -> RepoMap {
    var out = m;
    if agent_id.len > 0 {
        out.has_isolated_agent = true;
        out.isolated_agent = buf48(agent_id);
    } else {
        out.has_isolated_agent = false;
        out.isolated_agent.resize(0);
    }
    out
}

fn with_isolated_agent(m: RepoMap, has_id: bool, agent_id: const u8[:]) -> RepoMap {
    var out = m;
    if has_id && agent_id.len > 0 {
        out.has_isolated_agent = true;
        out.isolated_agent = buf48(agent_id);
    } else {
        out.has_isolated_agent = false;
        out.isolated_agent.resize(0);
    }
    out
}

fn with_loading(m: RepoMap, loading: bool) -> RepoMap {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: RepoMap, empty: bool) -> RepoMap {
    var out = m;
    out.empty = empty;
    if empty {
        out.files.resize(0);
    }
    out
}

fn files(m: const RepoMap&) -> const RepoFile[:] {
    m.files
}

fn agents(m: const RepoMap&) -> const RepoAgent[:] {
    m.agents
}

fn events(m: const RepoMap&) -> const RepoMapEvent[:] {
    m.events
}

fn drain_events(m: RepoMap&) -> RepoMapEvent[..32] {
    var out: RepoMapEvent[..32] = [];
    let count = m.events.len;
    out.resize(count, RepoMapEvent.AgentsStepped);
    var idx: i64 = 0;
    while idx < count {
        out[idx] = m.events[idx];
        idx += 1;
    }
    m.events.resize(0);
    out
}

fn find_file_index(files_s: const RepoFile[:], path: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < files_s.len {
        if bytes_eq(files_s[idx].path, path) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_agent_index(agents_s: const RepoAgent[:], agent_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < agents_s.len {
        if bytes_eq(agents_s[idx].id, agent_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn file_has_edit_from(file: const RepoFile&, agent_id: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < file.edits.len {
        if bytes_eq(file.edits[idx].agent_id, agent_id) {
            return true;
        }
        idx += 1;
    }
    false
}

fn agent_touched_file(m: const RepoMap&, agent_id: const u8[:], file: const RepoFile&) -> bool {
    if file_has_edit_from(file, agent_id) {
        return true;
    }
    var idx: i64 = 0;
    while idx < m.agents.len {
        let ag .= m.agents[idx];
        if bytes_eq(ag.id, agent_id) && ag.has_file && bytes_eq(ag.file, file.path) {
            return true;
        }
        idx += 1;
    }
    false
}

// Return file paths currently edited simultaneously by `>= 2` agents (blinking orange conflicts).
fn conflict_files(m: const RepoMap&) -> u8[..128][..48] {
    var out: u8[..128][..48] = [];
    var fi: i64 = 0;
    while fi < m.files.len {
        var ed_cnt: i64 = 0;
        var ai: i64 = 0;
        while ai < m.agents.len {
            let ag .= m.agents[ai];
            if ag.action == RepoAction.Edit && ag.has_file && bytes_eq(ag.file, m.files[fi].path) {
                ed_cnt += 1;
            }
            ai += 1;
        }
        if ed_cnt >= 2 && out.len < MAX_FILES {
            let next_n = out.len + 1;
            out.resize(next_n, buf128(""));
            out[next_n - 1] = m.files[fi].path;
        }
        fi += 1;
    }
    out
}

// Count files that have either historical edits or an active editing agent.
fn changed_file_count(m: const RepoMap&) -> i64 {
    var count: i64 = 0;
    var fi: i64 = 0;
    while fi < m.files.len {
        var changed = m.files[fi].edits.len > 0;
        if !changed {
            var ai: i64 = 0;
            while ai < m.agents.len {
                let ag .= m.agents[ai];
                if ag.action == RepoAction.Edit && ag.has_file && bytes_eq(ag.file, m.files[fi].path) {
                    changed = true;
                    break;
                }
                ai += 1;
            }
        }
        if changed { count += 1; }
        fi += 1;
    }
    count
}

// Toggle isolation of `agent_id`'s touched files and emit `RepoMapEvent.AgentIsolated`.
fn toggle_isolate_agent(m: RepoMap&, agent_id: const u8[:]) {
    if m.has_isolated_agent && bytes_eq(m.isolated_agent, agent_id) {
        m.has_isolated_agent = false;
        m.isolated_agent.resize(0);
    } else {
        let ag_i = find_agent_index(m.agents, agent_id);
        if ag_i >= 0 {
            m.has_isolated_agent = true;
            m.isolated_agent = m.agents[ag_i].id;
        } else {
            m.has_isolated_agent = false;
            m.isolated_agent.resize(0);
        }
    }
    push_event(m, RepoMapEvent.AgentIsolated {
        has_agent_id: m.has_isolated_agent,
        agent_id: m.isolated_agent,
    });
}

// Move `agent_id` onto `target_path` with `action`, recording a commit edit on the file it left.
fn move_agent(m: RepoMap&, agent_id: const u8[:], target_path: const u8[:], action: RepoAction) {
    let ag_i = find_agent_index(m.agents, agent_id);
    if ag_i >= 0 {
        let was_editing = m.agents[ag_i].action == RepoAction.Edit && m.agents[ag_i].has_file;
        let prev_path = m.agents[ag_i].file;
        if was_editing && !bytes_eq(prev_path, target_path) {
            let pf_i = find_file_index(m.files, prev_path);
            if pf_i >= 0 && !file_has_edit_from(m.files[pf_i], agent_id) && m.files[pf_i].edits.len < MAX_EDITS_PER_FILE {
                let next_ed = m.files[pf_i].edits.len + 1;
                m.files[pf_i].edits.resize(next_ed, RepoEdit {});
                m.files[pf_i].edits[next_ed - 1] = edit_new(agent_id, 24, 5);
            }
        }
        m.agents[ag_i].has_file = target_path.len > 0;
        m.agents[ag_i].file = buf128(target_path);
        m.agents[ag_i].action = action;
    }
    set_hop_timestamp(m, target_path, kui_ui::now_secs());
}

fn sim_route_step(route_idx: i64, step_idx: i64) -> const u8[:], RepoAction {
    let r = ((route_idx % 3) + 3) % 3;
    let s = ((step_idx % 4) + 4) % 4;
    if r == 0 {
        if s == 0 { return "src/lib/session.ts", RepoAction.Edit; }
        if s == 1 { return "src/lib/db.ts", RepoAction.Edit; }
        if s == 2 { return "src/app/api/auth/route.ts", RepoAction.Edit; }
        return "src/lib/utils.ts", RepoAction.Read;
    }
    if r == 1 {
        if s == 0 { return "src/lib/session.ts", RepoAction.Edit; }
        if s == 1 { return "src/components/Header.tsx", RepoAction.Edit; }
        if s == 2 { return "src/components/Dialog.tsx", RepoAction.Edit; }
        return "src/app/settings/page.tsx", RepoAction.Edit;
    }
    if s == 0 { return "tests/session.test.ts", RepoAction.Edit; }
    if s == 1 { return "docs/auth.md", RepoAction.Read; }
    if s == 2 { return "tests/login.spec.ts", RepoAction.Edit; }
    return "src/lib/db.ts", RepoAction.Edit;
}

// Advance agents one step across the repository using `routes[idx % 3]` (1:1 Rust `step_simulation`).
fn step_simulation(m: RepoMap&) {
    if m.files.len == 0 || m.agents.len == 0 {
        return;
    }
    m.hop_tick += 1;
    let n_ag = m.agents.len;
    var agent_ids: u8[..48][..16] = [];
    agent_ids.resize(n_ag, buf48(""));
    var snap_i: i64 = 0;
    while snap_i < n_ag {
        agent_ids[snap_i] = m.agents[snap_i].id;
        snap_i += 1;
    }
    var idx: i64 = 0;
    while idx < n_ag {
        let target_path, act = sim_route_step(idx % 3, m.hop_tick % 4);
        if find_file_index(m.files, target_path) >= 0 {
            move_agent(m, agent_ids[idx], target_path, act);
        }
        idx += 1;
    }
    push_event(m, RepoMapEvent.AgentsStepped);
}

// --- Rendering Helpers (Rolling Numbers, Dashed Perimeter, Tactile Buttons) ---

fn rolling_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    var rounded: i64 = floor(shown + 0.5) as i64;
    if rounded < 0 && value >= 0 { rounded = 0; }
    var buf: u8[..64] = [];
    if prefix.len > 0 { buf.append(prefix); }
    format(buf, rounded);
    if suffix.len > 0 { buf.append(suffix); }
    var txt = kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { txt = txt.font_medium(); }
    txt
}

fn draw_dashed_perimeter_local(dl: kui_ui::DrawList&, w: f32, h: f32, col: kgpui::Hsla) {
    let x0: f32 = 1.0;
    let y0: f32 = 1.0;
    let x1 = max(x0, w - 1.0);
    let y1 = max(y0, h - 1.0);
    var x = x0;
    while x < x1 {
        let ex = min(x + 4.0, x1);
        var top_s = kui_ui::PathBuilder { .. };
        top_s.move_to(kui_ui::point(x, y0));
        top_s.line_to(kui_ui::point(ex, y0));
        top_s.stroke_into(dl, 1.2, col, false);

        var bot_s = kui_ui::PathBuilder { .. };
        bot_s.move_to(kui_ui::point(x, y1));
        bot_s.line_to(kui_ui::point(ex, y1));
        bot_s.stroke_into(dl, 1.2, col, false);
        x += 7.5;
    }
    var y = y0;
    while y < y1 {
        let ey = min(y + 4.0, y1);
        var l_s = kui_ui::PathBuilder { .. };
        l_s.move_to(kui_ui::point(x0, y));
        l_s.line_to(kui_ui::point(x0, ey));
        l_s.stroke_into(dl, 1.2, col, false);

        var r_s = kui_ui::PathBuilder { .. };
        r_s.move_to(kui_ui::point(x1, y));
        r_s.line_to(kui_ui::point(x1, ey));
        r_s.stroke_into(dl, 1.2, col, false);
        y += 7.5;
    }
}

fn build_step_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let bg_c = kui::pro_mix_color(p.card, p.chip_hover, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.5, 1.0 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.0, 0.7 * down) };

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .relative()
        .h(28.0)
        .px_pad(9.0)
        .rounded(7.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(iy)
                .left(ix)
                .right(ix)
                .bottom(iy)
                .rounded(max(2.0, 7.0 - iy * 0.4))
                .bg(bg_c)
                .border_1()
                .border_color(p.line_strong),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .top(if rm { 0.0 } else { 0.4 * down })
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::pro_icon(ui, kui::ProIcon.Play, 13.0, p.ink))
                .child(
                    kui_ui::text_el(ui, label)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        )
}

fn build_empty_state(
    ui: kui_ui::Ui&,
    base: u64,
    panel_bg: kgpui::Hsla,
    panel_border: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let cta_eid = load_repo_eid(base);
    let cta_lbl = kui::tr(ui, "Load acme/web repo", "加载 acme/web 示例");
    let hov = kui::pro_snappy(ui, eid_key(cta_eid, "hov"), ui.is_hovered(cta_eid));
    let down = kui::pro_snappy(ui, eid_key(cta_eid, "prs"), ui.control_pressed(cta_eid));
    let ix: f32 = if rm { 0.0 } else { min(1.5, 1.0 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.0, 0.7 * down) };

    let cta_btn = kui_ui::div(ui)
        .id_u64(cta_eid)
        .role(kgpui::Role.Button)
        .aria_label(cta_lbl)
        .tab_index(0)
        .relative()
        .mt(4.0)
        .h(30.0)
        .px_pad(12.0)
        .rounded(7.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(iy)
                .left(ix)
                .right(ix)
                .bottom(iy)
                .rounded(max(2.0, 7.0 - iy * 0.4))
                .bg(kui::pro_mix_color(p.card, p.chip_hover, hov))
                .border_1()
                .border_color(p.line_strong),
        )
        .child(
            kui_ui::text_el(ui, cta_lbl)
                .relative()
                .top(if rm { 0.0 } else { 0.4 * down })
                .text_size(12.5)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(DEFAULT_MAP_W)
                .rounded(10.0)
                .bg(panel_bg)
                .border_1()
                .border_color(panel_border)
                .shadow(pro_card_shadow(p.dark))
                .p(28.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(10.0)
                .child(
                    kui_ui::div(ui)
                        .size(40.0)
                        .rounded(10.0)
                        .bg(p.subtle)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_icon(ui, kui::ProIcon.ProjectFolder, 20.0, p.muted)),
                )
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(ui, "No repository files indexed", "暂无代码仓文件映射"),
                    )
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
                            "Provide repository file LOC and active agents to visualize codebase activity.",
                            "传入仓库文件行数与活跃智能体位置，即可可视化并发编辑版图与潜在冲突。",
                        ),
                    )
                    .text_size(13.0)
                    .text_color(p.muted)
                    .text_center(),
                )
                .child(cta_btn),
        )
}

fn build_row_top(
    ui: kui_ui::Ui&,
    base: u64,
    title: const u8[:],
    branch: const u8[:],
    conflict_n: i64,
    changed_n: i64,
    total_n: i64,
    map_w: f32,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let left_group = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0)
        .child(kui::pro_icon(ui, kui::ProIcon.Folder, 15.0, p.blue))
        .child(
            kui_ui::text_el(ui, title)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .h(20.0)
                .px_pad(7.0)
                .rounded(6.0)
                .bg(p.chip)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui::pro_icon(ui, kui::ProIcon.GitBranch, 11.5, p.muted))
                .child(
                    kui_ui::text_el(ui, branch)
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );

    let narrow_header = map_w < 500.0;
    var right_group = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(10.0);
    if narrow_header {
        right_group = right_group.w_full().justify_end();
    } else {
        right_group = right_group.flex_none();
    }

    if conflict_n > 0 {
        let c_suf = if zh {
            " 处冲突"
        } else if conflict_n == 1 {
            " conflict"
        } else {
            " conflicts"
        };
        right_group = right_group.child(
            kui_ui::div(ui)
                .h(20.0)
                .px_pad(7.0)
                .rounded(6.0)
                .bg(p.amber_soft)
                .flex_none()
                .flex_row()
                .items_center()
                .child(rolling_int_el(
                    ui,
                    conflict_cnt_eid(base),
                    conflict_n,
                    "",
                    c_suf,
                    11.5,
                    true,
                    p.amber_ink,
                )),
        );
    }

    var chg_suf: u8[..48] = [];
    if zh {
        format(chg_suf, "/ ", total_n, " 个文件已变更");
    } else {
        format(chg_suf, "of ", total_n, " files changed");
    }
    right_group = right_group.child(
        kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(3.0)
            .child(rolling_int_el(
                ui,
                changed_cnt_eid(base),
                changed_n,
                "",
                "",
                12.0,
                true,
                p.ink,
            ))
            .child(
                kui_ui::text_el(ui, chg_suf)
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            ),
    );

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(left_group)
        .child(right_group)
}

fn build_agent_strip(
    ui: kui_ui::Ui&,
    m: const RepoMap&,
    base: u64,
    map_w: f32,
    panel_border: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    let pill_card_bg = if p.dark { kui_ui::rgb(0x232327) } else { p.card };
    let all_active = !m.has_isolated_agent;

    var filter_pills = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(6.0);

    var est_pills_w: f32 = 0.0;
    var ai: i64 = 0;
    while ai < m.agents.len {
        let ag .= m.agents[ai];
        let ac = agent_accent(ag.color_idx, p);
        let brand_seed = repo_agent_brand_seed(ag);
        let disp_name = agent_display_name(ag, zh);

        var touched_cnt: i64 = 0;
        var fi: i64 = 0;
        while fi < m.files.len {
            if agent_touched_file(m, ag.id, m.files[fi]) {
                touched_cnt += 1;
            }
            fi += 1;
        }

        let pressed = m.has_isolated_agent && bytes_eq(m.isolated_agent, ag.id);
        let dimmed = m.has_isolated_agent && !pressed;
        let pill_op = kui::pro_spring_f32(ui, ag_pop_eid(base, ag.id), if dimmed { 0.50 } else { 1.0 }, 0.20);
        let peid = ag_pill_eid(base, ag.id);
        let is_hov = ui.is_hovered(peid);

        var aria_buf: u8[..96] = [];
        aria_buf.append(disp_name);
        format(aria_buf, " (", touched_cnt, ")");

        let pill_bg = if pressed {
            kui::pro_mix_color(pill_card_bg, ac, if p.dark { 0.16 } else { 0.10 })
        } else {
            pill_card_bg
        };
        let pill_bdr = if pressed {
            ac.opacity(0.55)
        } else if is_hov {
            p.line_strong
        } else {
            panel_border
        };

        let pill = kui_ui::div(ui)
            .id_u64(peid)
            .role(kgpui::Role.Button)
            .aria_label(aria_buf)
            .checked(pressed)
            .tab_index(0)
            .relative()
            .h(27.0)
            .pl(6.0)
            .pr(7.0)
            .rounded(7.5)
            .bg(pill_bg)
            .border_1()
            .border_color(pill_bdr)
            .opacity(pill_op)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(kui::agent_avatar(
                ui,
                brand_seed,
                16.0,
                ac,
                ag.has_file && ag.action == RepoAction.Edit,
            ))
            .child(
                kui_ui::text_el(ui, disp_name)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(if pressed || all_active { p.ink } else { p.text })
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::div(ui)
                    .min_w(18.0)
                    .h(17.0)
                    .px_pad(5.0)
                    .rounded(4.0)
                    .bg(p.chip)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(rolling_int_el(
                        ui,
                        ag_cnt_eid(base, ag.id),
                        touched_cnt,
                        "",
                        "",
                        11.0,
                        true,
                        p.text,
                    )),
            );

        filter_pills = filter_pills.child(pill);
        est_pills_w += 68.0 + disp_name.len * 6.5;
        ai += 1;
    }

    let step_btn = build_step_btn(
        ui,
        step_eid(base),
        kui::tr(ui, "Step agents", "推进跳转"),
        p,
        rm,
    );

    let wrap_step = est_pills_w + 132.0 > map_w;
    var step_wrap = kui_ui::div(ui).flex_row().items_center().justify_end();
    if wrap_step {
        step_wrap = step_wrap.w_full();
    } else {
        step_wrap = step_wrap.flex_none();
    }
    step_wrap = step_wrap.child(step_btn);

    kui_ui::div(ui)
        .w_full()
        .mt(8.0)
        .mb(10.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(filter_pills)
        .child(step_wrap)
}

fn build_file_tile(
    ui: kui_ui::Ui&,
    m: const RepoMap&,
    base: u64,
    fi: i64,
    r: RectF,
    has_spot: bool,
    spot_id: const u8[:],
    active_tip_idx: i64,
    now: f64,
    elapsed_s: f32,
    file_base_bg: kgpui::Hsla,
    file_base_edge: kgpui::Hsla,
    add_c: kgpui::Hsla,
    del_c: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    let file .= m.files[fi];
    var ed_cnt: i64 = 0;
    var active_editor: i64 = -1;
    var active_reader: i64 = -1;
    var ai: i64 = 0;
    while ai < m.agents.len {
        let ag .= m.agents[ai];
        if ag.has_file && bytes_eq(ag.file, file.path) {
            if ag.action == RepoAction.Edit {
                ed_cnt += 1;
                if active_editor < 0 { active_editor = ai; }
            } else {
                if active_reader < 0 { active_reader = ai; }
            }
        }
        ai += 1;
    }

    let is_conflict = ed_cnt >= 2;
    var last_edit_agent: i64 = -1;
    if file.edits.len > 0 {
        last_edit_agent = find_agent_index(m.agents, file.edits[file.edits.len - 1].agent_id);
    }

    let is_inspected = active_tip_idx == fi;
    var target_tile_op: f32 = 1.0;
    if has_spot {
        target_tile_op = if agent_touched_file(m, spot_id, file) { 1.0 } else { 0.30 };
    } else if m.has_focused_file {
        target_tile_op = if is_inspected { 1.0 } else { 0.58 };
    }

    let tile_op = kui::pro_spring_f32(ui, rm_top_eid(base, fi), target_tile_op, 0.20);
    let hot_t = kui::pro_spring_f32(ui, rm_thot_eid(base, fi), if is_inspected { 1.0 } else { 0.0 }, 0.18);

    // Per-file bottom-up fill progress (min clamp 0.08, 0.78s ease)
    var fill_prog: f32 = 1.0;
    if active_editor >= 0 && !rm {
        let ts, has_ts = get_hop_timestamp(m, file.path);
        if has_ts {
            let age = max(0.0, (now - ts) as f32);
            fill_prog = kui::pro_ease(kui_ui::clampf(age / 0.78, 0.08, 1.0));
        }
    }

    let conflict_blink: f32 = if is_conflict && !rm {
        0.5 + 0.5 * (sin(((elapsed_s / 1.45) * TAU_F32) as f64) as f32)
    } else {
        1.0
    };

    let tint_agent = if active_editor >= 0 { active_editor } else { last_edit_agent };
    let has_tint = tint_agent >= 0;
    let tint_col = if has_tint { agent_accent(m.agents[tint_agent].color_idx, p) } else { p.green };
    let has_read = active_reader >= 0;
    let read_col = if has_read { agent_accent(m.agents[active_reader].color_idx, p) } else { p.teal };

    let is_editing = active_editor >= 0 && !is_conflict;
    let is_settled_edit = file.edits.len > 0 && !is_conflict && active_editor < 0;
    let sheen_phase = frac_f32((elapsed_s + fi * 0.19) / 2.2);

    // Exact corner radius: min(6.0, min(r.w * 0.25, r.h * 0.25))
    let tile_rad = min(6.0, min(r.w * 0.25, r.h * 0.25));

    let base_bg = if is_conflict {
        kui::pro_mix_color(file_base_bg, p.orange.opacity(if p.dark { 0.28 } else { 0.22 }), conflict_blink)
    } else {
        file_base_bg
    };
    let rest_edge = if is_conflict {
        p.orange.opacity(0.75)
    } else if has_tint {
        tint_col.opacity(if is_editing { 0.52 } else { 0.28 })
    } else {
        file_base_edge
    };
    let edge_c = kui::pro_mix_color(rest_edge, p.focus, hot_t);
    let border_w: f32 = if hot_t > 0.05 {
        1.0 + 0.5 * hot_t
    } else if has_read && !has_tint {
        0.0
    } else {
        1.0
    };

    let teid = tile_eid(base, fi);
    let hov_t = kui::pro_snappy(ui, eid_key(teid, "hov"), ui.is_hovered(teid));
    let prs_t = kui::pro_snappy(ui, eid_key(teid, "prs"), ui.control_pressed(teid));
    let sel_active = m.has_focused_file && m.focused_file == fi;
    let tact_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, max(hov_t, if sel_active { 0.65 } else { 0.0 }));
    let ix: f32 = if rm { 0.0 } else { kui_ui::clampf(r.w * 0.012 * prs_t, 0.0, 1.8) };
    let iy: f32 = if rm { 0.0 } else { kui_ui::clampf(r.h * 0.024 * prs_t, 0.0, 1.3) };

    var tile_inner = kui_ui::div(ui)
        .w(r.w)
        .h(r.h)
        .relative()
        .rounded(tile_rad)
        .bg(base_bg)
        .overflow_hidden();

    // Bottom-up agent color fill
    if !is_conflict && has_tint {
        let fh = kui_ui::clampf(r.h * fill_prog, 0.0, r.h);
        if fh > 0.5 {
            let alpha: f32 = if is_editing {
                if p.dark { 0.22 } else { 0.16 }
            } else if p.dark {
                0.14
            } else {
                0.11
            };
            let fill_rad = min(tile_rad, min(r.w * 0.25, fh * 0.5));
            tile_inner = tile_inner.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .bottom(0.0)
                    .w(r.w)
                    .h(fh)
                    .rounded(fill_rad)
                    .bg(tint_col.opacity(alpha)),
            );
        }
    }

    // Sweeping sheen while actively edited
    if is_editing && !rm {
        let band = kui_ui::clampf(r.w * 0.45, 14.0, 56.0);
        let bx = -band + sheen_phase * (r.w + band * 1.4);
        let cl_l = max(0.0, bx);
        let cl_r = min(r.w, bx + band);
        if cl_r > cl_l + 1.0 {
            let sw = cl_r - cl_l;
            let sh_rad = min(tile_rad, min(sw * 0.5, r.h * 0.25));
            tile_inner = tile_inner.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(cl_l)
                    .top(0.0)
                    .w(sw)
                    .h(r.h)
                    .rounded(sh_rad)
                    .bg(kgpui::hsla(0.0, 0.0, 1.0, if p.dark { 0.08 } else { 0.28 })),
            );
        }
    }

    // Tactile hover/selected sheen overlay (matches `pro_tactile`)
    if tact_bg.a > 0.001 {
        tile_inner = tile_inner.child(
            kui_ui::div(ui)
                .absolute()
                .top(iy)
                .left(ix)
                .right(ix)
                .bottom(iy)
                .rounded(max(1.0, tile_rad - iy * 0.3))
                .bg(tact_bg),
        );
    }

    // Crisp tile border quad (painted above fills so border stays sharp)
    if border_w > 0.01 {
        tile_inner = tile_inner.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .rounded(tile_rad)
                .border(border_w)
                .border_color(edge_c),
        );
    }

    // Dashed perimeter for Read-only agent inspection
    if has_read && !is_conflict {
        var dash_dl = kui_ui::DrawList { .. };
        draw_dashed_perimeter_local(dash_dl, r.w, r.h, read_col.opacity(0.68));
        tile_inner = tile_inner.child(
            kui_ui::canvas_el(ui, r.w, r.h, dash_dl.vertices)
                .absolute()
                .top(0.0)
                .left(0.0),
        );
    }

    // Sum total added/removed across ALL edits on this file
    var total_added: i64 = 0;
    var total_removed: i64 = 0;
    var ed_i: i64 = 0;
    while ed_i < file.edits.len {
        total_added += file.edits[ed_i].added;
        total_removed += file.edits[ed_i].removed;
        ed_i += 1;
    }

    let show_name = r.w >= 42.0 && r.h >= 22.0;
    let show_sub = r.w >= 54.0 && r.h >= 38.0;
    let tight_tile = r.w < 92.0;
    let name_fg = if is_conflict { p.amber_ink } else { p.ink };

    if show_name {
        let base_name = file_basename(file);
        var name_row = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .child(
                        kui_ui::text_el(ui, base_name)
                            .text_size(if tight_tile { 10.5 } else { 11.5 })
                            .line_height(15.0)
                            .font_medium()
                            .text_color(name_fg)
                            .truncate(),
                    ),
            );

        if is_settled_edit && r.w >= 104.0 {
            name_row = name_row.child(kui::pro_check_draw(
                ui,
                tchk_eid(base, fi),
                true,
                12.0,
                false,
                if has_tint { tint_col } else { p.green },
            ));
        }

        var content_col = kui_ui::div(ui)
            .relative()
            .w_full()
            .px_pad(if tight_tile { 5.0 } else { 7.0 })
            .pt(5.0)
            .flex_col()
            .gap(1.0)
            .child(name_row);

        if show_sub {
            if is_conflict {
                content_col = content_col.child(
                    kui_ui::text_el(ui, kui::tr(ui, "Conflict", "编辑冲突"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.amber_ink)
                        .whitespace_nowrap(),
                );
            } else if total_added > 0 || total_removed > 0 {
                content_col = content_col.child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(5.0)
                        .child(rolling_int_el(ui, tadd_eid(base, fi), total_added, "+", "", 11.0, true, add_c))
                        .child(rolling_int_el(ui, tdel_eid(base, fi), total_removed, "−", "", 11.0, true, del_c)),
                );
            } else {
                content_col = content_col.child(rolling_int_el(
                    ui,
                    tloc_eid(base, fi),
                    file.lines,
                    "",
                    if zh { " 行" } else { " lines" },
                    if tight_tile { 10.5 } else { 11.0 },
                    false,
                    p.muted,
                ));
            }
        }

        tile_inner = tile_inner.child(content_col);
    }

    var aria_tile: u8[..160] = [];
    aria_tile.append(file.path);
    format(aria_tile, ", ", file.lines, " lines");

    let tile_btn = kui_ui::div(ui)
        .id_u64(teid)
        .role(kgpui::Role.Button)
        .aria_label(aria_tile)
        .selected(sel_active)
        .tab_index(0)
        .w(r.w)
        .h(r.h)
        .rounded(tile_rad)
        .opacity(tile_op)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(tile_inner);

    kui_ui::div(ui)
        .absolute()
        .left(r.x)
        .top(r.y)
        .child(tile_btn)
}

fn build_floating_inspector(
    ui: kui_ui::Ui&,
    m: const RepoMap&,
    base: u64,
    fi: i64,
    r: RectF,
    map_w: f32,
    map_h: f32,
    tip_amt: f32,
    add_c: kgpui::Hsla,
    del_c: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let file .= m.files[fi];
    let tip_w = min(TIP_W, max(200.0, map_w - 16.0));
    let cx_tile = r.x + r.w * 0.5;
    let target_left = kui_ui::clampf(cx_tile - tip_w * 0.5, 8.0, max(8.0, map_w - tip_w - 8.0));
    let place_below = r.y < 110.0;
    let left_px = kui::pro_spring_f32(ui, rm_tip_x_eid(base), target_left, 0.22);

    let tip_bg = if p.dark { kui_ui::rgb(0x26262a) } else { p.card };

    var card = kui_ui::div(ui)
        .id_u64(rm_tip_hit_eid(base))
        .w(tip_w)
        .px_pad(12.0)
        .py_pad(10.0)
        .rounded(10.0)
        .bg(tip_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(5.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, file.path)
                                .font_mono()
                                .text_size(11.5)
                                .font_medium()
                                .text_color(p.strong)
                                .truncate(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .child(rolling_int_el(
                            ui,
                            rm_tip_loc_eid(base),
                            file.lines,
                            "",
                            " LOC",
                            11.0,
                            false,
                            p.muted,
                        )),
                ),
        );

    // Active agents currently positioned on this file
    var editors_n: i64 = 0;
    var ai: i64 = 0;
    while ai < m.agents.len {
        let ag .= m.agents[ai];
        if ag.has_file && bytes_eq(ag.file, file.path) {
            if ag.action == RepoAction.Edit {
                editors_n += 1;
            }
            let ac = agent_accent(ag.color_idx, p);
            let ag_name = agent_display_name(ag, zh);
            let mode_lbl = match ag.action {
                Edit => kui::tr(ui, "editing", "正在编辑"),
                Read => kui::tr(ui, "reading", "正在读取"),
            };
            let task_txt, has_t = agent_display_task(ag, zh);
            var desc: u8[..224] = [];
            desc.append(ag_name);
            desc.append(": ");
            desc.append(mode_lbl);
            if has_t {
                desc.append(" · ");
                desc.append(task_txt);
            }
            card = card.child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(6.0)
                    .child(kui_ui::div(ui).size(6.0).rounded_full().bg(ac).flex_none())
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .overflow_hidden()
                            .child(
                                kui_ui::text_el(ui, desc)
                                    .text_size(11.5)
                                    .text_color(p.ink)
                                    .truncate(),
                            ),
                    ),
            );
        }
        ai += 1;
    }

    // Committed edit history rows (all edits on this file)
    var ed_i: i64 = 0;
    while ed_i < file.edits.len {
        let ed .= file.edits[ed_i];
        let ag_idx = find_agent_index(m.agents, ed.agent_id);
        var who_buf: u8[..64] = [];
        if ag_idx >= 0 {
            who_buf = agent_display_name(m.agents[ag_idx], zh);
        } else {
            who_buf = buf64(ed.agent_id);
        }
        card = card.child(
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
                        .gap(5.0)
                        .child(kui::pro_check_draw(
                            ui,
                            rm_ed_chk_eid(base, ed_i, ed.agent_id),
                            true,
                            12.0,
                            false,
                            p.green,
                        ))
                        .child(
                            kui_ui::text_el(ui, who_buf)
                                .text_size(11.5)
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(5.0)
                        .child(rolling_int_el(ui, rm_ed_add_eid(base, ed_i), ed.added, "+", "", 11.5, true, add_c))
                        .child(rolling_int_el(ui, rm_ed_del_eid(base, ed_i), ed.removed, "−", "", 11.5, true, del_c)),
                ),
        );
        ed_i += 1;
    }

    if editors_n >= 2 {
        card = card.child(
            kui_ui::div(ui)
                .pt(2.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Write conflict — two agents editing this file simultaneously",
                            "并发写入冲突 — 两个智能体正同时修改此文件",
                        ),
                    )
                    .text_size(11.5)
                    .font_medium()
                    .text_color(p.amber_ink),
                ),
        );
    }

    let vtx = kui::pro_view_transition(ui, rm_tip_vtx_eid(base), fi, card);
    let dy = 5.0 * (1.0 - tip_amt);

    var pop_wrap = kui_ui::div(ui)
        .absolute()
        .overlay()
        .left(left_px)
        .opacity(tip_amt);
    if place_below {
        pop_wrap = pop_wrap.top(min(map_h - 32.0, r.y + r.h + 8.0) + dy);
    } else {
        pop_wrap = pop_wrap.bottom(map_h - r.y + 8.0 - dy);
    }
    pop_wrap.child(vtx)
}

// --- Main Render Entry Point (`RepoMap::render`) ---

fn render(m: RepoMap&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = root_eid(m.id);
    let eid_treemap = treemap_eid(base);
    let now = kui_ui::now_secs();
    if m.started_at_secs <= 0.0 {
        m.started_at_secs = now;
    }
    let elapsed_s: f32 = max(0.0, (now - m.started_at_secs) as f32);

    let panel_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { p.panel };
    let panel_border = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.09) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.06) };

    // 1. Responsive width measurement sensor (adapts cleanly to desktop & mobile, zero overflow)
    let treemap_b = ui.bounds_of(eid_treemap);
    let vp_cap = if ui.viewport_w > 80.0 {
        min(DEFAULT_MAP_W, ui.viewport_w)
    } else {
        DEFAULT_MAP_W
    };
    let next_w: f32 = if treemap_b.size.width > 80.0 {
        min(treemap_b.size.width, vp_cap)
    } else if ui.viewport_w > 80.0 && ui.viewport_w < DEFAULT_MAP_W {
        max(220.0, ui.viewport_w - 32.0)
    } else {
        DEFAULT_MAP_W
    };
    if abs(next_w - m.measured_width) > 1.5 {
        m.measured_width = next_w;
        ui.request_animation_frame();
    }
    let map_w = max(80.0, m.measured_width);

    // 2. Loading skeleton state
    if m.loading {
        if !rm {
            ui.request_animation_frame();
        }
        let phase = frac_f32(elapsed_s / 1.4);
        return kui_ui::div(ui)
            .id_u64(base)
            .busy(true)
            .w_full()
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .max_w(DEFAULT_MAP_W)
                    .flex_col()
                    .gap(12.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(260.0, map_w), 20.0, 5.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(340.0, map_w), 26.0, 7.0, phase + 0.1))
                    .child(kui::pro_skeleton_bar_shimmer(ui, map_w, m.map_height, 10.0, phase + 0.2)),
            );
    }

    // 3. Empty state + interactive "Load acme/web repo" CTA
    if m.empty || m.files.len == 0 {
        if ui.was_clicked(load_repo_eid(base)) {
            m.empty = false;
            m.files = default_repo_files();
            m.agents = default_repo_agents();
            seed_agent_hop_timestamps(m, now);
            ui.request_animation_frame();
        } else {
            return build_empty_state(ui, base, panel_bg, panel_border, p, rm);
        }
    }

    // 4. Process pointer clicks, hover previews, and keyboard navigation
    var handled_click = false;

    if ui.was_clicked(step_eid(base)) {
        handled_click = true;
        step_simulation(m);
    }

    if !handled_click {
        var pi: i64 = 0;
        while pi < m.agents.len {
            if ui.was_clicked(ag_pill_eid(base, m.agents[pi].id)) {
                handled_click = true;
                let aid = m.agents[pi].id;
                toggle_isolate_agent(m, aid);
                break;
            }
            pi += 1;
        }
    }

    if !handled_click {
        var ti: i64 = 0;
        while ti < m.files.len {
            if ui.was_clicked(tile_eid(base, ti)) {
                handled_click = true;
                if m.has_focused_file && m.focused_file == ti {
                    m.has_focused_file = false;
                    m.focused_file = -1;
                    push_event(m, RepoMapEvent.FileSelected { has_path: false, path: [] });
                } else {
                    m.has_focused_file = true;
                    m.focused_file = ti;
                    push_event(m, RepoMapEvent.FileSelected { has_path: true, path: m.files[ti].path });
                }
                break;
            }
            ti += 1;
        }
    }

    // Real hover preview sync (agent pills & file tiles)
    if ui.hovered_eid != m.hover_dismissed_eid {
        m.hover_dismissed_eid = 0;
    }

    var hov_ag_i: i64 = -1;
    var hai: i64 = 0;
    while hai < m.agents.len {
        if ui.is_hovered(ag_pill_eid(base, m.agents[hai].id)) {
            hov_ag_i = hai;
            break;
        }
        hai += 1;
    }
    if hov_ag_i >= 0 {
        m.has_hovered_agent = true;
        m.hovered_agent = m.agents[hov_ag_i].id;
    } else {
        m.has_hovered_agent = false;
        m.hovered_agent.resize(0);
    }

    var hov_file_i: i64 = -1;
    var hfi: i64 = 0;
    while hfi < m.files.len {
        let teid = tile_eid(base, hfi);
        if teid != m.hover_dismissed_eid && ui.is_hovered(teid) {
            hov_file_i = hfi;
            break;
        }
        hfi += 1;
    }
    if hov_file_i < 0 && m.has_last_tip_idx && m.last_tip_idx >= 0 && m.last_tip_idx < m.files.len {
        let tip_id = rm_tip_hit_eid(base);
        let tip_b = ui.bounds_of(tip_id);
        if ui.is_hovered(tip_id) || (tip_b.size.width > 1.0 && tip_b.contains(ui.mouse_pos)) {
            hov_file_i = m.last_tip_idx;
        }
    }
    if hov_file_i >= 0 {
        m.has_hovered_file = true;
        m.hovered_file = hov_file_i;
    } else {
        m.has_hovered_file = false;
        m.hovered_file = -1;
    }

    // Keyboard navigation on treemap (`Left`/`Right`/`Up`/`Down`/`Home`/`End`/`Escape`)
    var foc_tile: i64 = -1;
    var fti: i64 = 0;
    while fti < m.files.len {
        if ui.is_focused(tile_eid(base, fti)) {
            foc_tile = fti;
            break;
        }
        fti += 1;
    }
    var ctrl_focused = ui.is_focused(step_eid(base));
    if !ctrl_focused {
        var cai: i64 = 0;
        while cai < m.agents.len {
            if ui.is_focused(ag_pill_eid(base, m.agents[cai].id)) {
                ctrl_focused = true;
                break;
            }
            cai += 1;
        }
    }
    let treemap_active = ui.is_focused(eid_treemap)
        || foc_tile >= 0
        || ui.is_focused(base)
        || (!ctrl_focused && ui.focused_eid == 0);

    let key_prev = ui.key_pressed_named("Left")
        || ui.key_pressed_named("ArrowLeft")
        || ui.key_pressed_named("left")
        || ui.key_pressed_named("arrowleft")
        || ui.key_pressed_named("Up")
        || ui.key_pressed_named("ArrowUp")
        || ui.key_pressed_named("up")
        || ui.key_pressed_named("arrowup");
    let key_next = ui.key_pressed_named("Right")
        || ui.key_pressed_named("ArrowRight")
        || ui.key_pressed_named("right")
        || ui.key_pressed_named("arrowright")
        || ui.key_pressed_named("Down")
        || ui.key_pressed_named("ArrowDown")
        || ui.key_pressed_named("down")
        || ui.key_pressed_named("arrowdown");
    let key_home = ui.key_pressed_named("Home") || ui.key_pressed_named("home");
    let key_end = ui.key_pressed_named("End") || ui.key_pressed_named("end");
    let key_esc = ui.key_pressed_named("Escape") || ui.key_pressed_named("escape");

    let n_files = m.files.len;
    if !handled_click && n_files > 0 {
        let cur: i64 = if m.has_focused_file && m.focused_file >= 0 && m.focused_file < n_files {
            m.focused_file
        } else {
            0
        };
        if treemap_active && key_prev {
            let next_i = max(0, cur - 1);
            m.has_focused_file = true;
            m.focused_file = next_i;
            push_event(m, RepoMapEvent.FileSelected { has_path: true, path: m.files[next_i].path });
            ui.set_focus(tile_eid(base, next_i), true);
        } else if treemap_active && key_next {
            let next_i = min(n_files - 1, cur + 1);
            m.has_focused_file = true;
            m.focused_file = next_i;
            push_event(m, RepoMapEvent.FileSelected { has_path: true, path: m.files[next_i].path });
            ui.set_focus(tile_eid(base, next_i), true);
        } else if treemap_active && key_home {
            m.has_focused_file = true;
            m.focused_file = 0;
            ui.set_focus(tile_eid(base, 0), true);
        } else if treemap_active && key_end {
            m.has_focused_file = true;
            m.focused_file = n_files - 1;
            ui.set_focus(tile_eid(base, n_files - 1), true);
        } else if key_esc && (treemap_active || m.has_focused_file || m.has_hovered_file || m.has_isolated_agent) {
            m.has_focused_file = false;
            m.focused_file = -1;
            m.has_hovered_file = false;
            m.hovered_file = -1;
            m.hover_dismissed_eid = ui.hovered_eid;
            if m.has_isolated_agent {
                m.has_isolated_agent = false;
                m.isolated_agent.resize(0);
                push_event(m, RepoMapEvent.AgentIsolated { has_agent_id: false, agent_id: [] });
            }
            if treemap_active {
                ui.clear_focus();
            }
        }
    }

    // 5. Request live RAF when active agents exist and motion is enabled
    let has_live = !rm && m.agents.len > 0;
    if has_live {
        ui.request_animation_frame();
    }

    // 6. Summary metrics & header rows
    let conflicts = conflict_files(m);
    let conflict_n = conflicts.len;
    let changed_n = changed_file_count(m);
    let total_n = m.files.len;

    let row_top = build_row_top(ui, base, m.title, m.branch, conflict_n, changed_n, total_n, map_w, p, zh);
    let agent_strip = build_agent_strip(ui, m, base, map_w, panel_border, p, zh, rm);

    // 7. Compute treemap layout for current responsive `map_w` x `map_height`
    let map_h = m.map_height;
    let layout = compute_repo_layout(m.files, m.depth, map_w, map_h);

    let folder_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.026) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.022) };
    let file_base_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.05) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.035) };
    let file_base_edge = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.075) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.065) };
    let add_c = if p.dark { kui_ui::rgb(0x6fd398) } else { kui_ui::rgb(0x0b7d3e) };
    let del_c = if p.dark { kui_ui::rgb(0xff8a7a) } else { kui_ui::rgb(0xc4320a) };

    var has_spot = false;
    var spot_id: u8[..48] = [];
    if m.has_hovered_agent {
        has_spot = true;
        spot_id = m.hovered_agent;
    } else if m.has_isolated_agent {
        has_spot = true;
        spot_id = m.isolated_agent;
    }

    var map_area = kui_ui::div(ui)
        .id_u64(eid_treemap)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(
            ui,
            "Repository treemap — arrow keys inspect files, Esc clears",
            "代码仓树图 — 方向键巡检文件，Esc 关闭详情",
        ))
        .tab_index(0)
        .relative()
        .w_full()
        .h(map_h)
        .rounded(12.0)
        .bg(panel_bg)
        .border_1()
        .border_color(panel_border)
        .shadow(pro_card_shadow(p.dark))
        .focus_ring(p.focus)
        .overflow_hidden();

    // Layer 1: Folder group boxes (with smooth `rm-fop` opacity dimming BOTH container & folder label!)
    var f_idx: i64 = 0;
    while f_idx < layout.folders.len {
        let folder .= layout.folders[f_idx];
        var folder_lit = true;
        if has_spot {
            folder_lit = false;
            var fk: i64 = 0;
            while fk < folder.file_indices.len {
                let idx_f = folder.file_indices[fk];
                if agent_touched_file(m, spot_id, m.files[idx_f]) {
                    folder_lit = true;
                    break;
                }
                fk += 1;
            }
        }
        let folder_op = kui::pro_spring_f32(ui, rm_fop_eid(base, f_idx), if folder_lit { 1.0 } else { 0.34 }, 0.22);
        map_area = map_area.child(
            kui_ui::div(ui)
                .absolute()
                .left(folder.rect.x)
                .top(folder.rect.y)
                .w(folder.rect.w)
                .h(folder.rect.h)
                .rounded(8.0)
                .bg(folder_bg)
                .opacity(folder_op)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .min_w_0()
                        .px_pad(7.0)
                        .pt(2.5)
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, folder.name)
                                .text_size(11.0)
                                .font_medium()
                                .text_color(p.muted)
                                .truncate(),
                        ),
                ),
        );
        f_idx += 1;
    }

    // Layer 2: Individual interactive file tiles
    let active_tip_idx: i64 = if m.has_hovered_file && m.hovered_file >= 0 && m.hovered_file < m.files.len {
        m.hovered_file
    } else if m.has_focused_file && m.focused_file >= 0 && m.focused_file < m.files.len {
        m.focused_file
    } else {
        -1
    };
    if active_tip_idx >= 0 {
        m.has_last_tip_idx = true;
        m.last_tip_idx = active_tip_idx;
    }

    var fi: i64 = 0;
    while fi < m.files.len {
        let r = layout.tile_rects[fi];
        if r.w >= 6.0 && r.h >= 6.0 {
            let tile_el = build_file_tile(
                ui, m, base, fi, r,
                has_spot, spot_id, active_tip_idx,
                now, elapsed_s,
                file_base_bg, file_base_edge, add_c, del_c,
                p, zh, rm,
            );
            map_area = map_area.child(tile_el);
        }
        fi += 1;
    }

    // Layer 3: Smoothly hopping Agent Avatar Pins (`0.44s` X/Y springs & `0.20s` spotlight opacity)
    var slot_per_file: i64[48] = [0; 48];
    var pin_i: i64 = 0;
    while pin_i < m.agents.len {
        let ag .= m.agents[pin_i];
        if ag.has_file {
            let target_fi = find_file_index(m.files, ag.file);
            if target_fi >= 0 && target_fi < layout.tile_rects.len {
                let r = layout.tile_rects[target_fi];
                if r.w >= 16.0 && r.h >= 16.0 {
                    let slot = slot_per_file[target_fi];
                    slot_per_file[target_fi] = slot + 1;

                    let target_x = max(r.x + 2.0, min(r.x + r.w - 24.0, r.x + 6.0 + slot * 24.0));
                    let target_y = max(r.y + 4.0, r.y + r.h - 26.0);

                    let pin_x = kui::pro_spring_f32(ui, pinx_eid(base, ag.id), target_x, 0.44);
                    let pin_y = kui::pro_spring_f32(ui, piny_eid(base, ag.id), target_y, 0.44);
                    let pin_dimmed = has_spot && !bytes_eq(spot_id, ag.id);
                    let pin_op = kui::pro_spring_f32(
                        ui,
                        pinop_eid(base, ag.id),
                        if pin_dimmed { 0.32 } else { 1.0 },
                        0.20,
                    );
                    let ac = agent_accent(ag.color_idx, p);

                    map_area = map_area.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(pin_x)
                            .top(pin_y)
                            .opacity(pin_op)
                            .child(kui::agent_avatar(
                                ui,
                                repo_agent_brand_seed(ag),
                                22.0,
                                ac,
                                ag.action == RepoAction.Edit,
                            )),
                    );
                }
            }
        }
        pin_i += 1;
    }

    // Layer 4: Floating Bidirectional File Hover / Focus Inspector Popover (`pro_popover_presence` + `pro_view_transition` + `.overlay()`)
    let tip_open = active_tip_idx >= 0 && active_tip_idx < m.files.len;
    let display_tip_idx: i64 = if tip_open {
        active_tip_idx
    } else if m.has_last_tip_idx && m.last_tip_idx >= 0 && m.last_tip_idx < m.files.len {
        m.last_tip_idx
    } else {
        -1
    };
    let tip_amt = kui::pro_phase(ui, rm_tip_pop_eid(base), tip_open, 0.20, 0.15);

    var map_with_tip = kui_ui::div(ui)
        .relative()
        .w_full()
        .child(map_area);

    if display_tip_idx >= 0 && (tip_open || tip_amt > 0.005) && display_tip_idx < layout.tile_rects.len {
        let tip_el = build_floating_inspector(
            ui, m, base, display_tip_idx,
            layout.tile_rects[display_tip_idx],
            map_w, map_h, tip_amt,
            add_c, del_c, p, zh,
        );
        map_with_tip = map_with_tip.child(tip_el);
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(DEFAULT_MAP_W)
                .flex_col()
                .child(row_top)
                .child(agent_strip)
                .child(map_with_tip),
        )
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, m: RepoMap&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: RepoMap[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("repo-map"); }
    var out: u8[..48] = [];
    format(out, "repo-map-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(RepoMap {}); }
    let inst .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = map_new(sid);
    }
    inst.render(ui)
}

// Backwards-compatible functional entry point.
fn render_repo_map(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(RepoMap {}); }
    let inst .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, id_name) {
        inst = map_new(id_name);
    }
    inst.render(ui)
}
