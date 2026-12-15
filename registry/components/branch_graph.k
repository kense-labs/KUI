// BranchGraph — Interactive Git history and merge-strategy previews.
// Direct pure-K port of upstream KUI `registry/src/components/branch_graph.rs`
// and `apps/story/src/extra_story/branch_graph.rs`.

namespace kui_branch_graph;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.path;
import engine.draw;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

const ROW: f32 = 44.0;
const PAD: f32 = 6.0;
const AUTOPLAY_SECONDS: f32 = 4.0;
const PI_F32: f32 = 3.1415927;
const AVATAR_ANGLE_RAD: f32 = 2.1816616; // 125 degrees

enum BranchStrategy {
    Open,
    Merge,
    Rebase,
    Squash,
}

fn strategy_idx(s: BranchStrategy) -> i64 {
    match s {
        .Open => 0,
        .Merge => 1,
        .Rebase => 2,
        .Squash => 3,
    }
}

fn strategy_from_idx(i: i64) -> BranchStrategy {
    if i == 1 { return BranchStrategy.Merge; }
    if i == 2 { return BranchStrategy.Rebase; }
    if i == 3 { return BranchStrategy.Squash; }
    BranchStrategy.Open
}

fn strategy_duration(s: BranchStrategy) -> f32 {
    match s {
        .Open => 0.64,
        .Merge => 0.60,
        .Rebase => 0.94,
        .Squash => 0.68,
    }
}

fn strategy_name(zh: bool, s: BranchStrategy) -> const u8[:] {
    match s {
        .Open => if zh { "合并前" } else { "Before" },
        .Merge => if zh { "合并" } else { "Merge" },
        .Rebase => if zh { "变基" } else { "Rebase" },
        .Squash => if zh { "压缩" } else { "Squash" },
    }
}

struct BranchAuthor {
    name: u8[..64] = [],
}

struct BranchCommit {
    id: u8[..48] = [],
    hash: u8[..16] = [],
    message: u8[..160] = [],
    has_body: bool = false,
    body: u8[..192] = [],
    branch: u8[..48] = [],
    parent_count: i64 = 0,
    parent0: u8[..48] = [],
    parent1: u8[..48] = [],
    parent2: u8[..48] = [],
    parent3: u8[..48] = [],
    author: BranchAuthor = BranchAuthor {},
    date: u8[..48] = [],
    has_additions: bool = false,
    additions: u32 = 0,
    has_deletions: bool = false,
    deletions: u32 = 0,
    has_files: bool = false,
    files: u32 = 0,
}

struct BranchLane {
    name: u8[..48] = [],
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

struct BranchPullRequest {
    number: u32 = 482,
    title: u8[..128] = [],
    branch: u8[..48] = [],
}

struct BranchGraphOptions {
    commits: BranchCommit[..64] = [],
    branches: BranchLane[..16] = [],
    pull_request: BranchPullRequest = BranchPullRequest {},
    has_strategy: bool = false,
    strategy: BranchStrategy = BranchStrategy.Open,
    default_strategy: BranchStrategy = BranchStrategy.Open,
    strategies: BranchStrategy[..4] = [],
    has_title: bool = false,
    title: u8[..128] = [],
    autoplay: bool = true,
    speed: f32 = 1.0,
    paused: bool = false,
    has_accent: bool = false,
    accent: kgpui::Hsla = kgpui::Hsla { .. },
    has_label: bool = false,
    label: u8[..192] = [],
}

struct BranchStrategyChange {
    strategy: BranchStrategy = BranchStrategy.Open,
}

struct BranchTag {
    name: u8[..48] = [],
    tip_id: u8[..48] = [],
}

struct History {
    rows: BranchCommit[..64] = [],
    tags: BranchTag[..16] = [],
}

struct GraphData {
    layouts: History[4] = [History {}, History {}, History {}, History {}],
    lanes: BranchLane[..16] = [],
    ahead: i64 = 0,
    behind: i64 = 0,
}

struct Pose {
    row: BranchCommit = BranchCommit {},
    y: f32 = 0.0,
    lane: f32 = 0.0,
    alpha: f32 = 1.0,
    lift: f32 = 0.0,
}

struct Edge {
    parent: u8[..48] = [],
    child: u8[..48] = [],
    secondary: bool = false,
    alpha: f32 = 1.0,
}

struct Frame {
    rows: Pose[..96] = [],
    edges: Edge[..128] = [],
    height: f32 = 0.0,
    entrance: bool = false,
}

struct Flight {
    active: bool = false,
    from: Frame = Frame {},
    to: Frame = Frame {},
    time: f32 = 0.0,
    duration: f32 = 0.64,
    target: BranchStrategy = BranchStrategy.Open,
    entrance: bool = false,
    last_secs: f64 = -1.0,
}

struct BranchGraph {
    id_str: const u8[:] = "branch-graph",
    options: BranchGraphOptions = BranchGraphOptions {},
    data: GraphData = GraphData {},
    strategy: BranchStrategy = BranchStrategy.Open,
    frames: Frame[4] = [Frame {}, Frame {}, Frame {}, Frame {}],
    flight: Flight = Flight {},
    autoplay_stopped: bool = false,
    hovering: bool = false,
    has_hovered: bool = false,
    hovered: u8[..48] = [],
    has_pinned: bool = false,
    pinned: u8[..48] = [],
    has_keyboard: bool = false,
    keyboard: u8[..48] = [],
    has_announcement: bool = false,
    announcement: u8[..256] = [],
    remaining: f32 = AUTOPLAY_SECONDS,
    last_auto_secs: f64 = -1.0,
    was_list_focused: bool = false,
    visible: bool = true,
    width: f32 = 0.0,
    highlight: kui_ui::Slide = kui_ui::Slide {},
    highlight_initialized: bool = false,
    has_change_event: bool = false,
    change_event: BranchStrategyChange = BranchStrategyChange {},
}

// --- Fixed-capacity string helpers ---

fn buf16_set(dst: u8[..16]&, s: const u8[:]) {
    dst.clear();
    var i: i64 = 0;
    while i < s.len && dst.len < 16 { dst.push(s[i]); i += 1; }
}

fn buf48_set(dst: u8[..48]&, s: const u8[:]) {
    dst.clear();
    var i: i64 = 0;
    while i < s.len && dst.len < 48 { dst.push(s[i]); i += 1; }
}

fn buf64_set(dst: u8[..64]&, s: const u8[:]) {
    dst.clear();
    var i: i64 = 0;
    while i < s.len && dst.len < 64 { dst.push(s[i]); i += 1; }
}

fn buf128_set(dst: u8[..128]&, s: const u8[:]) {
    dst.clear();
    var i: i64 = 0;
    while i < s.len && dst.len < 128 { dst.push(s[i]); i += 1; }
}

fn buf160_set(dst: u8[..160]&, s: const u8[:]) {
    dst.clear();
    var i: i64 = 0;
    while i < s.len && dst.len < 160 { dst.push(s[i]); i += 1; }
}

fn buf192_set(dst: u8[..192]&, s: const u8[:]) {
    dst.clear();
    var i: i64 = 0;
    while i < s.len && dst.len < 192 { dst.push(s[i]); i += 1; }
}

fn append_s48(dst: u8[..48]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && dst.len < 48 { dst.push(s[i]); i += 1; }
}

fn append_s160(dst: u8[..160]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && dst.len < 160 { dst.push(s[i]); i += 1; }
}

fn append_s256(dst: u8[..256]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && dst.len < 256 { dst.push(s[i]); i += 1; }
}

fn append_u32_48(dst: u8[..48]&, v: u32) {
    var tmp: u8[..32] = [];
    format(tmp, v as i64);
    append_s48(dst, tmp);
}

fn append_u32_160(dst: u8[..160]&, v: u32) {
    var tmp: u8[..32] = [];
    format(tmp, v as i64);
    append_s160(dst, tmp);
}

fn append_i64_256(dst: u8[..256]&, v: i64) {
    var tmp: u8[..32] = [];
    format(tmp, v);
    append_s256(dst, tmp);
}

fn str_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i] != b[i] { return false; }
        i += 1;
    }
    true
}

fn starts_with(s: const u8[:], prefix: const u8[:]) -> bool {
    if s.len < prefix.len { return false; }
    var i: i64 = 0;
    while i < prefix.len {
        if s[i] != prefix[i] { return false; }
        i += 1;
    }
    true
}

fn is_finite_f32(v: f32) -> bool {
    v == v && v > -1.0e30 && v < 1.0e30
}

fn clamp01(v: f32) -> f32 {
    if v < 0.0 { return 0.0; }
    if v > 1.0 { return 1.0; }
    v
}

// Exact FNV-1a 32-bit digest matching Rust `digest(parts)`.
fn digest_step(h_in: u64, part: const u8[:]) -> u64 {
    var h = h_in;
    var i: i64 = 0;
    while i < part.len {
        h = ((h ^ (part[i])) * 16777619) & 0xFFFFFFFF;
        i += 1;
    }
    h = ((h ^ 0) * 16777619) & 0xFFFFFFFF;
    h
}

fn digest1(a: const u8[:]) -> u32 {
    var h: u64 = 0x811c9dc5;
    h = digest_step(h, a);
    h as u32
}

fn digest3(a: const u8[:], b: const u8[:], c: const u8[:]) -> u32 {
    var h: u64 = 0x811c9dc5;
    h = digest_step(h, a);
    h = digest_step(h, b);
    h = digest_step(h, c);
    h as u32
}

fn digest4(a: const u8[:], b: const u8[:], c: const u8[:], d: const u8[:]) -> u32 {
    var h: u64 = 0x811c9dc5;
    h = digest_step(h, a);
    h = digest_step(h, b);
    h = digest_step(h, c);
    h = digest_step(h, d);
    h as u32
}

fn hex_nibble(n: u32) -> u8 {
    let v = (n & 15) as u8;
    if v < 10 { return '0' + v; }
    'a' + (v - 10)
}

fn fmt_preview_hash(h: u32) -> u8[..16] {
    let masked = h & 0x0FFFFFFF;
    var out: u8[..16] = [];
    out.push(hex_nibble(masked >> 24));
    out.push(hex_nibble(masked >> 20));
    out.push(hex_nibble(masked >> 16));
    out.push(hex_nibble(masked >> 12));
    out.push(hex_nibble(masked >> 8));
    out.push(hex_nibble(masked >> 4));
    out.push(hex_nibble(masked));
    out
}

fn preview_hash3(a: const u8[:], b: const u8[:], c: const u8[:]) -> u8[..16] {
    fmt_preview_hash(digest3(a, b, c))
}

fn preview_hash4(a: const u8[:], b: const u8[:], c: const u8[:], d: const u8[:]) -> u8[..16] {
    fmt_preview_hash(digest4(a, b, c, d))
}

// --- Constructors & helpers ---

fn lane_new(name: const u8[:]) -> BranchLane {
    var l = BranchLane {};
    buf48_set(l.name, name);
    l
}

fn author_new(name: const u8[:]) -> BranchAuthor {
    var a = BranchAuthor {};
    buf64_set(a.name, name);
    a
}

fn commit_parent(c: const BranchCommit&, idx: i64) -> const u8[:] {
    if idx == 0 { return c.parent0; }
    if idx == 1 { return c.parent1; }
    if idx == 2 { return c.parent2; }
    if idx == 3 { return c.parent3; }
    ""
}

fn commit_set_parents1(c: BranchCommit&, p0: const u8[:]) {
    c.parent_count = 1;
    buf48_set(c.parent0, p0);
    c.parent1.clear();
    c.parent2.clear();
    c.parent3.clear();
}

fn commit_set_parents2(c: BranchCommit&, p0: const u8[:], p1: const u8[:]) {
    c.parent_count = 2;
    buf48_set(c.parent0, p0);
    buf48_set(c.parent1, p1);
    c.parent2.clear();
    c.parent3.clear();
}

fn commit_make(
    id: const u8[:],
    hash: const u8[:],
    message: const u8[:],
    body: const u8[:],
    has_body: bool,
    branch: const u8[:],
    p0: const u8[:],
    p1: const u8[:],
    author: const u8[:],
    date: const u8[:],
    additions: u32,
    deletions: u32,
    files: u32,
) -> BranchCommit {
    var c = BranchCommit {};
    buf48_set(c.id, id);
    buf16_set(c.hash, hash);
    buf160_set(c.message, message);
    c.has_body = has_body;
    if has_body { buf192_set(c.body, body); }
    buf48_set(c.branch, branch);
    var pc: i64 = 0;
    if p0.len > 0 { buf48_set(c.parent0, p0); pc = 1; }
    if p1.len > 0 { buf48_set(c.parent1, p1); pc = 2; }
    c.parent_count = pc;
    c.author = author_new(author);
    buf48_set(c.date, date);
    c.has_additions = true;
    c.additions = additions;
    c.has_deletions = true;
    c.deletions = deletions;
    c.has_files = true;
    c.files = files;
    c
}

fn push_commit(dst: BranchCommit[..64]&, item: BranchCommit) {
    if dst.len < 64 { dst.push(item); }
}

fn prepend_commit(dst: BranchCommit[..64]&, item: BranchCommit) {
    if dst.len >= 64 { return; }
    let n = dst.len;
    dst.push(item);
    var i = n;
    while i > 0 {
        dst[i] = dst[i - 1];
        i -= 1;
    }
    dst[0] = item;
}

fn push_lane(dst: BranchLane[..16]&, item: BranchLane) {
    if dst.len < 16 { dst.push(item); }
}

fn push_tag(dst: BranchTag[..16]&, item: BranchTag) {
    if dst.len < 16 { dst.push(item); }
}

fn push_pose(dst: Pose[..96]&, item: Pose) {
    if dst.len < 96 { dst.push(item); }
}

fn push_edge(dst: Edge[..128]&, item: Edge) {
    if dst.len < 128 { dst.push(item); }
}

fn clone_history(src: const History&) -> History {
    var h = History {};
    var i: i64 = 0;
    while i < src.rows.len {
        push_commit(h.rows, src.rows[i]);
        i += 1;
    }
    i = 0;
    while i < src.tags.len {
        push_tag(h.tags, src.tags[i]);
        i += 1;
    }
    h
}

fn clone_frame(src: const Frame&) -> Frame {
    var f = Frame { height: src.height, entrance: src.entrance };
    var i: i64 = 0;
    while i < src.rows.len {
        push_pose(f.rows, src.rows[i]);
        i += 1;
    }
    i = 0;
    while i < src.edges.len {
        push_edge(f.edges, src.edges[i]);
        i += 1;
    }
    f
}

fn example_commits(zh: bool) -> BranchCommit[..64] {
    var list: BranchCommit[..64] = [];
    list.push(commit_make(
        "f3", "9f2c1ab",
        if zh { "为回访顾客保留付款卡" } else { "Save cards for returning customers" },
        if zh { "在首次下单时保存顾客编号，以便下次结账显示已存的付款卡。" } else { "Keeps a customer reference on the first order so saved cards appear next time." },
        true, "feat/checkout", "f2", "", "Chloe Nguyen",
        if zh { "2 小时前" } else { "2 hours ago" }, 184, 32, 6,
    ));
    list.push(commit_make(
        "m4", "4e81d07",
        if zh { "升级结账 SDK 至 4.2" } else { "Bump stripe-js to 4.2" },
        if zh { "更新结账 SDK 和依赖锁定文件。" } else { "Updates the checkout SDK and refreshes the lockfile." },
        true, "main", "m3", "", "Daniel Kim",
        if zh { "5 小时前" } else { "5 hours ago" }, 12, 12, 2,
    ));
    list.push(commit_make(
        "f2", "c7a3e52",
        if zh { "添加 Apple Pay 按钮" } else { "Add Apple Pay button" },
        if zh { "浏览器支持时显示 Apple Pay，否则回到银行卡表单。" } else { "Shows Apple Pay where supported and falls back to the card form." },
        true, "feat/checkout", "f1", "", "Chloe Nguyen",
        if zh { "昨天" } else { "Yesterday" }, 96, 8, 4,
    ));
    list.push(commit_make(
        "m3", "2d9b6f4",
        if zh { "合并金额取整修复" } else { "Merge branch fix/rounding" },
        if zh { "把税费取整修复纳入结账流程。" } else { "Brings the tax calculation fix into checkout." },
        true, "main", "m2", "x1", "Sofia Ramirez",
        if zh { "昨天" } else { "Yesterday" }, 18, 6, 3,
    ));
    list.push(commit_make(
        "x1", "a15e3c9",
        if zh { "逐条计算税费后取整" } else { "Round tax per line item" },
        if zh { "先对每个商品行的税费取整，再汇总订单金额。" } else { "Rounds each line before calculating the order total." },
        true, "fix/rounding", "m2", "", "Sofia Ramirez",
        if zh { "2 天前" } else { "2 days ago" }, 18, 6, 3,
    ));
    list.push(commit_make(
        "f1", "6b04d8e",
        if zh { "将支付移到独立步骤" } else { "Move payment into its own step" },
        if zh { "将支付方式选择与订单确认分开。" } else { "Separates payment selection from order review." },
        true, "feat/checkout", "m2", "", "Chloe Nguyen",
        if zh { "2 天前" } else { "2 days ago" }, 241, 117, 9,
    ));
    list.push(commit_make(
        "m2", "e3c72a0",
        if zh { "新增订单摘要" } else { "Add order summary" },
        if zh { "付款前显示小计、配送费和税费。" } else { "Shows the subtotal, delivery cost and tax before paying." },
        true, "main", "m1", "", "Marcus Johnson",
        if zh { "3 天前" } else { "3 days ago" }, 132, 14, 5,
    ));
    list.push(commit_make(
        "m1", "0f5d9b3",
        if zh { "发布结账流程初版" } else { "Ship checkout v1" },
        if zh { "接通第一版完整结账流程。" } else { "Adds the first complete checkout flow." },
        true, "main", "", "", "Marcus Johnson",
        if zh { "4 天前" } else { "4 days ago" }, 410, 0, 12,
    ));
    list
}

fn options_default(zh: bool = false) -> BranchGraphOptions {
    var opts = BranchGraphOptions {};
    opts.commits = example_commits(zh);
    opts.branches.push(lane_new("main"));
    opts.branches.push(lane_new("feat/checkout"));
    opts.branches.push(lane_new("fix/rounding"));
    opts.pull_request.number = 482;
    buf128_set(opts.pull_request.title, if zh { "结账流程改版" } else { "Checkout redesign" });
    buf48_set(opts.pull_request.branch, "feat/checkout");
    opts.default_strategy = BranchStrategy.Open;
    opts.strategies.push(BranchStrategy.Open);
    opts.strategies.push(BranchStrategy.Merge);
    opts.strategies.push(BranchStrategy.Rebase);
    opts.strategies.push(BranchStrategy.Squash);
    opts.autoplay = true;
    opts.speed = 1.0;
    opts.paused = false;
    opts
}

// --- Dynamic Git DAG Engine (`GraphData`) ---

fn history_find_row(h: const History&, id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < h.rows.len {
        if str_eq(h.rows[i].id, id) { return i; }
        i += 1;
    }
    -1
}

fn history_find_tip(h: const History&, lane: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < h.rows.len {
        if str_eq(h.rows[i].branch, lane) { return i; }
        i += 1;
    }
    -1
}

fn history_retag(h: History&, lane_name: const u8[:], tip_id: const u8[:]) {
    var kept: BranchTag[..16] = [];
    var i: i64 = 0;
    while i < h.tags.len {
        if !str_eq(h.tags[i].name, lane_name) {
            push_tag(kept, h.tags[i]);
        }
        i += 1;
    }
    var nt = BranchTag {};
    buf48_set(nt.name, lane_name);
    buf48_set(nt.tip_id, tip_id);
    push_tag(kept, nt);
    h.tags = kept;
}

fn history_tag_count(h: const History&, id: const u8[:]) -> i64 {
    var cnt: i64 = 0;
    var i: i64 = 0;
    while i < h.tags.len {
        if str_eq(h.tags[i].tip_id, id) { cnt += 1; }
        i += 1;
    }
    cnt
}

fn compute_ancestors(h: const History&, tip_idx: i64) -> bool[>..] {
    let n = h.rows.len;
    var visited: bool[>..] = [];
    visited.resize(n, false);
    if tip_idx < 0 || tip_idx >= n { return visited; }
    var stack: i64[>..] = [];
    stack.push(tip_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1, 0);
        if cur >= 0 && cur < n && !visited[cur] {
            visited[cur] = true;
            var pi: i64 = 0;
            while pi < h.rows[cur].parent_count {
                let p_idx = history_find_row(h, commit_parent(h.rows[cur], pi));
                if p_idx >= 0 && !visited[p_idx] {
                    stack.push(p_idx);
                }
                pi += 1;
            }
        }
    }
    visited
}

fn sat_add_u32(a: u32, b: u32) -> u32 {
    let s = (a as u64) + (b);
    if s > 4294967295 { return 4294967295; }
    s as u32
}

fn data_lane_index(lanes: const BranchLane[:], name: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < lanes.len {
        if str_eq(lanes[i].name, name) { return i; }
        i += 1;
    }
    0
}

fn has_lane(lanes: const BranchLane[:], name: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < lanes.len {
        if str_eq(lanes[i].name, name) { return true; }
        i += 1;
    }
    false
}

fn graph_data_new(options: const BranchGraphOptions&) -> GraphData {
    var lanes: BranchLane[..16] = [];
    var i: i64 = 0;
    while i < options.branches.len {
        if !has_lane(lanes, options.branches[i].name) {
            push_lane(lanes, options.branches[i]);
        }
        i += 1;
    }
    if lanes.len == 0 {
        var has_main = false;
        i = 0;
        while i < options.commits.len {
            if str_eq(options.commits[i].branch, "main") { has_main = true; }
            i += 1;
        }
        if has_main {
            push_lane(lanes, lane_new("main"));
        }
    }
    i = 0;
    while i < options.commits.len {
        if !has_lane(lanes, options.commits[i].branch) {
            push_lane(lanes, lane_new(options.commits[i].branch));
        }
        i += 1;
    }

    var open = History {};
    i = 0;
    while i < options.commits.len {
        if history_find_row(open, options.commits[i].id) < 0 {
            push_commit(open.rows, options.commits[i]);
        }
        i += 1;
    }

    // Merged side-lane tips (referenced as parent index >= 1) carry no branch tag.
    var merged: bool[>..] = [];
    merged.resize(open.rows.len, false);
    i = 0;
    while i < open.rows.len {
        var pi: i64 = 1;
        while pi < open.rows[i].parent_count {
            let pidx = history_find_row(open, commit_parent(open.rows[i], pi));
            if pidx >= 0 { merged[pidx] = true; }
            pi += 1;
        }
        i += 1;
    }

    i = 0;
    while i < lanes.len {
        let tidx = history_find_tip(open, lanes[i].name);
        if tidx >= 0 && !merged[tidx] {
            var tg = BranchTag {};
            buf48_set(tg.name, lanes[i].name);
            buf48_set(tg.tip_id, open.rows[tidx].id);
            push_tag(open.tags, tg);
        }
        i += 1;
    }

    var data = GraphData {};
    data.lanes = lanes;
    data.layouts[0] = clone_history(open);
    data.layouts[1] = clone_history(open);
    data.layouts[2] = clone_history(open);
    data.layouts[3] = clone_history(open);
    data.ahead = 0;
    data.behind = 0;

    if data.lanes.len == 0 { return data; }
    let base = data.lanes[0].name;
    let pr = options.pull_request;
    if str_eq(pr.branch, base) { return data; }

    let base_tip_idx = history_find_tip(open, base);
    let feat_tip_idx = history_find_tip(open, pr.branch);
    if base_tip_idx < 0 || feat_tip_idx < 0 { return data; }

    let base_hist = compute_ancestors(open, base_tip_idx);
    let feat_hist = compute_ancestors(open, feat_tip_idx);

    var is_feature: bool[>..] = [];
    is_feature.resize(open.rows.len, false);
    var feat_indices: i64[>..] = [];
    var behind_cnt: i64 = 0;
    i = 0;
    while i < open.rows.len {
        if str_eq(open.rows[i].branch, pr.branch) && feat_hist[i] && !base_hist[i] {
            is_feature[i] = true;
            feat_indices.push(i);
        }
        if base_hist[i] && !feat_hist[i] {
            behind_cnt += 1;
        }
        i += 1;
    }
    data.ahead = feat_indices.len;
    data.behind = behind_cnt;
    if feat_indices.len == 0 { return data; }

    // Aggregate additions/deletions/files with saturating_add.
    var any_add = false;
    var sum_add: u32 = 0;
    var any_del = false;
    var sum_del: u32 = 0;
    var any_files = false;
    var sum_files: u32 = 0;
    i = 0;
    while i < feat_indices.len {
        let r = open.rows[feat_indices[i]];
        if r.has_additions { any_add = true; sum_add = sat_add_u32(sum_add, r.additions); }
        if r.has_deletions { any_del = true; sum_del = sat_add_u32(sum_del, r.deletions); }
        if r.has_files { any_files = true; sum_files = sat_add_u32(sum_files, r.files); }
        i += 1;
    }

    let base_tip = open.rows[base_tip_idx];
    let feat_tip = open.rows[feat_tip_idx];
    var num_buf: u8[..48] = [];
    append_u32_48(num_buf, pr.number);

    // Build Merge (idx 1) and Squash (idx 3) layouts.
    var s_pass: i64 = 0;
    while s_pass < 2 {
        let squash = s_pass == 1;
        let kind: const u8[:] = if squash { "squash" } else { "merge" };
        var pid: u8[..48] = [];
        append_s48(pid, "preview-");
        append_s48(pid, kind);
        append_s48(pid, "-");
        append_s48(pid, num_buf);
        while history_find_row(open, pid) >= 0 && pid.len < 48 {
            pid.push('_');
        }

        var synthetic = BranchCommit {};
        synthetic.id = pid;
        synthetic.hash = preview_hash4(kind, num_buf, base_tip.hash, feat_tip.hash);
        if squash {
            append_s160(synthetic.message, pr.title);
            append_s160(synthetic.message, " (#");
            append_u32_160(synthetic.message, pr.number);
            append_s160(synthetic.message, ")");
        } else {
            append_s160(synthetic.message, "Merge pull request #");
            append_u32_160(synthetic.message, pr.number);
            append_s160(synthetic.message, " from ");
            append_s160(synthetic.message, pr.branch);
        }
        synthetic.has_body = false;
        synthetic.branch = base;
        if squash {
            commit_set_parents1(synthetic, base_tip.id);
        } else {
            commit_set_parents2(synthetic, base_tip.id, feat_tip.id);
        }
        synthetic.author = feat_tip.author;
        buf48_set(synthetic.date, "Just now");
        synthetic.has_additions = any_add;
        synthetic.additions = sum_add;
        synthetic.has_deletions = any_del;
        synthetic.deletions = sum_del;
        synthetic.has_files = any_files;
        synthetic.files = sum_files;

        var target = clone_history(open);
        if squash {
            var kept_rows: BranchCommit[..64] = [];
            var ri: i64 = 0;
            while ri < open.rows.len {
                if !is_feature[ri] { push_commit(kept_rows, open.rows[ri]); }
                ri += 1;
            }
            target.rows = kept_rows;

            var kept_tags: BranchTag[..16] = [];
            var ti: i64 = 0;
            while ti < open.tags.len {
                let row_i = history_find_row(open, open.tags[ti].tip_id);
                if row_i < 0 || !is_feature[row_i] {
                    push_tag(kept_tags, open.tags[ti]);
                }
                ti += 1;
            }
            target.tags = kept_tags;
        }
        prepend_commit(target.rows, synthetic);
        history_retag(target, base, pid);
        data.layouts[if squash { 3 } else { 1 }] = target;
        s_pass += 1;
    }

    // Build Rebase (idx 2) layout.
    var reb = clone_history(open);
    var kept_reb: BranchCommit[..64] = [];
    i = 0;
    while i < open.rows.len {
        if !is_feature[i] { push_commit(kept_reb, open.rows[i]); }
        i += 1;
    }
    reb.rows = kept_reb;

    var cur_parent = base_tip.id;
    var cur_parent_hash = base_tip.hash;
    var fi = feat_indices.len - 1;
    while fi >= 0 {
        var row = open.rows[feat_indices[fi]];
        row.hash = preview_hash3("rebase", row.hash, cur_parent_hash);
        row.branch = base;
        commit_set_parents1(row, cur_parent);
        cur_parent = row.id;
        cur_parent_hash = row.hash;
        prepend_commit(reb.rows, row);
        fi -= 1;
    }
    history_retag(reb, base, cur_parent);
    history_retag(reb, pr.branch, cur_parent);
    data.layouts[2] = reb;

    data
}

fn data_height(data: const GraphData&, s: BranchStrategy) -> f32 {
    let n_open = data.layouts[0].rows.len;
    let n_cur = data.layouts[strategy_idx(s)].rows.len;
    let rows = max(1, max(n_open, n_cur));
    (rows) * ROW + 2.0 * PAD
}

fn data_frame(data: const GraphData&, s: BranchStrategy) -> Frame {
    let si = strategy_idx(s);
    var f = Frame { height: data_height(data, s), entrance: false };
    let n = data.layouts[si].rows.len;
    var i: i64 = 0;
    while i < n {
        let r = data.layouts[si].rows[i];
        push_pose(f.rows, Pose {
            row: r,
            y: PAD + ROW * ((i) + 0.5),
            lane: data_lane_index(data.lanes, r.branch),
            alpha: 1.0,
            lift: 0.0,
        });
        i += 1;
    }
    i = 0;
    while i < n {
        let r = data.layouts[si].rows[i];
        var pi: i64 = 0;
        while pi < r.parent_count {
            let pid = commit_parent(r, pi);
            if history_find_row(data.layouts[si], pid) >= 0 && !str_eq(pid, r.id) {
                var ed = Edge { secondary: pi > 0, alpha: 1.0 };
                buf48_set(ed.parent, pid);
                ed.child = r.id;
                push_edge(f.edges, ed);
            }
            pi += 1;
        }
        i += 1;
    }
    f
}

// --- Flight Morph Engine ---

fn edge_same(a: const Edge&, b: const Edge&) -> bool {
    a.secondary == b.secondary && str_eq(a.parent, b.parent) && str_eq(a.child, b.child)
}

fn find_pose_idx(rows: const Pose[:], id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < rows.len {
        if str_eq(rows[i].row.id, id) { return i; }
        i += 1;
    }
    -1
}

fn find_edge_idx(edges: const Edge[:], target: const Edge&) -> i64 {
    var i: i64 = 0;
    while i < edges.len {
        if edge_same(edges[i], target) { return i; }
        i += 1;
    }
    -1
}

fn sample_flight(fl: const Flight&) -> Frame {
    let t = clamp01(fl.time / max(0.001, fl.duration));
    let blend = kui_ui::standard_ease(t);
    var out = Frame {
        height: max(fl.from.height, fl.to.height),
        entrance: fl.entrance,
    };

    // Locate squash seed if present in `from`.
    var seed_idx: i64 = -1;
    var i: i64 = 0;
    while i < fl.from.rows.len {
        if starts_with(fl.from.rows[i].row.id, "preview-squash") {
            seed_idx = i;
            break;
        }
        i += 1;
    }

    let to_n = fl.to.rows.len;
    i = 0;
    while i < to_n {
        let end = fl.to.rows[i];
        let prior_idx = find_pose_idx(fl.from.rows, end.row.id);
        let has_prior = prior_idx >= 0;
        var start = end;
        if has_prior {
            start = fl.from.rows[prior_idx];
        } else {
            start.alpha = 0.0;
            start.lift = 0.0;
            if seed_idx >= 0 {
                start.y = fl.from.rows[seed_idx].y;
                start.lane = fl.from.rows[seed_idx].lane;
            } else {
                start.y = end.y - 9.0;
                start.lane = end.lane;
            }
        }
        let rewritten = has_prior && !str_eq(start.row.hash, end.row.hash);
        let rebasing = fl.target == BranchStrategy.Rebase && rewritten;
        let mix: f32 = if fl.entrance {
            let delay = (((to_n - 1 - i) as f32) / (max(1, to_n))) * 0.76;
            kui_ui::standard_ease(clamp01((t - delay) / 0.24))
        } else if rebasing {
            let delay = min(0.37, (i as f32) * 0.075);
            kui_ui::standard_ease(clamp01((t - delay) / (0.90 - delay)))
        } else if !has_prior && (fl.target == BranchStrategy.Merge || fl.target == BranchStrategy.Squash) {
            kui_ui::standard_ease(clamp01((t - 0.26) / 0.74))
        } else {
            blend
        };

        var p = Pose {
            row: if rewritten && mix < 0.70 { start.row } else { end.row },
            y: start.y + (end.y - start.y) * mix,
            lane: start.lane + (end.lane - start.lane) * mix,
            alpha: start.alpha + (end.alpha - start.alpha) * mix,
            lift: start.lift * (1.0 - mix) + (if rebasing { sin(PI_F32 * mix) * 14.0 } else { 0.0 }),
        };
        push_pose(out.rows, p);
        i += 1;
    }

    // Exiting rows present only in `from`.
    i = 0;
    while i < fl.from.rows.len {
        let start = fl.from.rows[i];
        if find_pose_idx(fl.to.rows, start.row.id) < 0 {
            let squash = fl.target == BranchStrategy.Squash;
            let ty: f32 = if squash { PAD + ROW * 0.5 } else { start.y - 8.0 };
            var p = start;
            p.y = start.y + (ty - start.y) * blend;
            p.lane = if squash { start.lane * (1.0 - blend) } else { start.lane };
            p.alpha = start.alpha * (1.0 - blend);
            p.lift = start.lift * (1.0 - blend) + (if squash { sin(PI_F32 * blend) * 10.0 } else { 0.0 });
            push_pose(out.rows, p);
        }
        i += 1;
    }

    // Edges entering/persisting.
    i = 0;
    while i < fl.to.edges.len {
        let end = fl.to.edges[i];
        let pidx = find_edge_idx(fl.from.edges, end);
        let a0: f32 = if pidx >= 0 { fl.from.edges[pidx].alpha } else { 0.0 };
        var ed = end;
        ed.alpha = a0 + (end.alpha - a0) * blend;
        push_edge(out.edges, ed);
        i += 1;
    }

    // Edges exiting.
    i = 0;
    while i < fl.from.edges.len {
        let start = fl.from.edges[i];
        if find_edge_idx(fl.to.edges, start) < 0 {
            var ed = start;
            ed.alpha = start.alpha * (1.0 - blend);
            push_edge(out.edges, ed);
        }
        i += 1;
    }

    out
}

fn current_frame(bg: const BranchGraph&) -> Frame {
    if bg.flight.active {
        return sample_flight(bg.flight);
    }
    clone_frame(bg.frames[strategy_idx(bg.strategy)])
}

fn transition(bg: BranchGraph&, next: BranchStrategy) {
    if next == bg.strategy { return; }
    let from = current_frame(bg);
    bg.strategy = next;
    bg.flight = Flight {
        active: true,
        from: from,
        to: clone_frame(bg.frames[strategy_idx(next)]),
        time: 0.0,
        duration: strategy_duration(next),
        target: next,
        entrance: false,
        last_secs: -1.0,
    };
    let h = bg.data.layouts[strategy_idx(next)];
    if bg.has_hovered && history_find_row(h, bg.hovered) < 0 { bg.has_hovered = false; bg.hovered.clear(); }
    if bg.has_pinned && history_find_row(h, bg.pinned) < 0 { bg.has_pinned = false; bg.pinned.clear(); }
    if bg.has_keyboard && history_find_row(h, bg.keyboard) < 0 { bg.has_keyboard = false; bg.keyboard.clear(); }
    bg.remaining = AUTOPLAY_SECONDS;
}

fn summary_text(bg: const BranchGraph&, s: BranchStrategy, zh: bool) -> u8[..256] {
    let base: const u8[:] = if bg.data.lanes.len > 0 { bg.data.lanes[0].name } else { "main" };
    let a = bg.data.ahead;
    let b = bg.data.behind;
    var out: u8[..256] = [];
    match s {
        .Open => {
            if zh {
                append_s256(out, bg.options.pull_request.branch);
                append_s256(out, " 比 ");
                append_s256(out, base);
                append_s256(out, " 领先 ");
                append_i64_256(out, a);
                append_s256(out, " 次提交，落后 ");
                append_i64_256(out, b);
                append_s256(out, " 次。");
            } else {
                append_s256(out, bg.options.pull_request.branch);
                append_s256(out, " is ");
                append_i64_256(out, a);
                append_s256(out, " commits ahead of ");
                append_s256(out, base);
                append_s256(out, " and ");
                append_i64_256(out, b);
                append_s256(out, " behind.");
            }
        },
        .Merge => {
            if zh {
                append_i64_256(out, a);
                append_s256(out, " 次提交经合并纳入 ");
                append_s256(out, base);
                append_s256(out, "，两条历史都保留。");
            } else {
                append_s256(out, "A merge commit brings ");
                append_i64_256(out, a);
                append_s256(out, " commits into ");
                append_s256(out, base);
                append_s256(out, " and keeps both lines of history.");
            }
        },
        .Rebase => {
            if zh {
                append_i64_256(out, a);
                append_s256(out, " 次提交在 ");
                append_s256(out, base);
                append_s256(out, " 上重新应用，并生成新哈希。");
            } else {
                append_i64_256(out, a);
                append_s256(out, " commits replayed on top of ");
                append_s256(out, base);
                append_s256(out, " with new hashes.");
            }
        },
        .Squash => {
            if zh {
                append_i64_256(out, a);
                append_s256(out, " 次提交在 ");
                append_s256(out, base);
                append_s256(out, " 上压缩为一次提交。");
            } else {
                append_i64_256(out, a);
                append_s256(out, " commits squashed into one commit on ");
                append_s256(out, base);
                append_s256(out, ".");
            }
        },
    }
    out
}

fn interact(bg: BranchGraph&) {
    bg.autoplay_stopped = true;
}

fn choose(bg: BranchGraph&, next: BranchStrategy, zh: bool = false) {
    interact(bg);
    if next != bg.strategy {
        if !bg.options.has_strategy {
            transition(bg, next);
        }
        bg.announcement = summary_text(bg, next, zh);
        bg.has_announcement = true;
        bg.has_change_event = true;
        bg.change_event = BranchStrategyChange { strategy: next };
    }
}

fn set_strategy(bg: BranchGraph&, strategy: BranchStrategy) {
    bg.options.has_strategy = true;
    bg.options.strategy = strategy;
    transition(bg, strategy);
}

fn set_paused(bg: BranchGraph&, paused: bool) {
    bg.options.paused = paused;
}

fn set_visible(bg: BranchGraph&, visible: bool) {
    bg.visible = visible;
}

fn close_detail(bg: BranchGraph&) {
    bg.has_hovered = false;
    bg.hovered.clear();
    bg.has_pinned = false;
    bg.pinned.clear();
    bg.has_keyboard = false;
    bg.keyboard.clear();
}

fn take_strategy_change(bg: BranchGraph&) -> bool, BranchStrategyChange {
    let had = bg.has_change_event;
    let ev = bg.change_event;
    bg.has_change_event = false;
    return had, ev;
}

fn new_with_options(raw_opts: BranchGraphOptions, id: const u8[:] = "branch-graph") -> BranchGraph {
    var opts = raw_opts;
    // Deduplicate strategies preserving order.
    var dedup: BranchStrategy[..4] = [];
    var i: i64 = 0;
    while i < opts.strategies.len {
        let st = opts.strategies[i];
        var exists = false;
        var j: i64 = 0;
        while j < dedup.len {
            if dedup[j] == st { exists = true; break; }
            j += 1;
        }
        if !exists { dedup.push(st); }
        i += 1;
    }
    opts.strategies = dedup;

    if !is_finite_f32(opts.speed) {
        opts.speed = 1.0;
    } else if opts.speed < 0.0 {
        opts.speed = 0.0;
    } else if opts.speed > 32.0 {
        opts.speed = 32.0;
    }

    let init_strategy = if opts.has_strategy { opts.strategy } else { opts.default_strategy };
    let data = graph_data_new(opts);
    var frames: Frame[4] = [
        data_frame(data, BranchStrategy.Open),
        data_frame(data, BranchStrategy.Merge),
        data_frame(data, BranchStrategy.Rebase),
        data_frame(data, BranchStrategy.Squash),
    ];
    let to = clone_frame(frames[strategy_idx(init_strategy)]);
    var from = clone_frame(to);
    i = 0;
    while i < from.rows.len {
        from.rows[i].alpha = 0.0;
        i += 1;
    }

    BranchGraph {
        id_str: id,
        options: opts,
        data: data,
        strategy: init_strategy,
        frames: frames,
        flight: Flight {
            active: true,
            from: from,
            to: to,
            time: 0.0,
            duration: 0.86,
            target: init_strategy,
            entrance: true,
            last_secs: -1.0,
        },
        autoplay_stopped: false,
        hovering: false,
        has_hovered: false,
        has_pinned: false,
        has_keyboard: false,
        has_announcement: false,
        remaining: AUTOPLAY_SECONDS,
        last_auto_secs: -1.0,
        was_list_focused: false,
        visible: true,
        width: 0.0,
        highlight: kui_ui::slide_snappy(0.0),
        highlight_initialized: false,
        has_change_event: false,
    }
}

fn new(id: const u8[:]) -> BranchGraph {
    new_with_options(options_default(false), id)
}

// --- Geometry & Drawing ---

fn lane_x(lane: f32, inset: f32, lanes: i64) -> f32 {
    let spacing: f32 = if lanes > 3 {
        let s = (inset - 34.0) / ((lanes - 1));
        if s < 0.0 { 0.0 } else if s > 18.0 { 18.0 } else { s }
    } else {
        18.0
    };
    22.0 + lane * spacing
}

struct EdgeCurvePts {
    sx: f32,
    sy: f32,
    c1x: f32,
    c1y: f32,
    c2x: f32,
    c2y: f32,
    ex: f32,
    ey: f32,
}

fn edge_curve(ax: f32, ay: f32, zx: f32, zy: f32, secondary: bool) -> EdgeCurvePts {
    let delta = zy - ay;
    let dx = abs(zx - ax);
    let span = min(abs(delta), 13.2 + dx * (11.44 / 18.0));
    let rise: f32 = if delta < 0.0 { -span } else { span };
    let sy: f32 = if secondary { zy - rise } else { ay };
    let ey: f32 = if secondary { zy } else { ay + rise };
    EdgeCurvePts {
        sx: ax,
        sy: sy,
        c1x: ax,
        c1y: sy + rise * 0.56,
        c2x: zx,
        c2y: ey - rise * 0.56,
        ex: zx,
        ey: ey,
    }
}

fn draw_dot(dl: kui_ui::DrawList&, cx: f32, cy: f32, r: f32, col: kgpui::Hsla) {
    var pb = kui_ui::PathBuilder { .. };
    pb.add_circle(cx, cy, r, 16);
    pb.fill_into(dl, col);
}

fn series_rgb(idx: i64) -> u32 {
    let m = idx % 6;
    if m == 0 { return 0x8f7ad4; }
    if m == 1 { return 0x5ea6c7; }
    if m == 2 { return 0xd99b63; }
    if m == 3 { return 0x62b487; }
    if m == 4 { return 0xd47a8e; }
    0x9fa862
}

fn lane_fallback_rgb(dark: bool, idx: i64) -> u32 {
    if idx == 0 { return if dark { 0x55adff } else { 0x1f7dcf }; }
    if idx == 1 { return if dark { 0x9c37be } else { 0x7128a5 }; }
    if idx == 2 { return if dark { 0x00a861 } else { 0x009e84 }; }
    series_rgb(idx)
}

fn tint_pose(lane_colors: const kgpui::Hsla[:], raw_lane: f32) -> kgpui::Hsla {
    let lane = if raw_lane < 0.0 { 0.0 } else { raw_lane };
    let low = floor(lane) as i64;
    let first = if low >= 0 && low < lane_colors.len {
        lane_colors[low]
    } else {
        kui_ui::rgb(series_rgb(0))
    };
    if low + 1 < lane_colors.len {
        let frac = lane - (low);
        return kui_ui::mix_color(first, lane_colors[low + 1], frac);
    }
    first
}

fn draw_graph_canvas(
    ui: kui_ui::Ui&,
    w: f32,
    h: f32,
    frame: const Frame&,
    lane_colors: const kgpui::Hsla[:],
    has_sel: bool,
    sel_id: const u8[:],
    surface: kgpui::Hsla,
    inset: f32,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let lanes_n = lane_colors.len;

    var has_sel_lane = false;
    var sel_lane_r: f32 = 0.0;
    if has_sel {
        let si = find_pose_idx(frame.rows, sel_id);
        if si >= 0 {
            has_sel_lane = true;
            sel_lane_r = floor(frame.rows[si].lane + 0.5);
        }
    }

    // 1. Draw curved edges.
    var ei: i64 = 0;
    while ei < frame.edges.len {
        let ed = frame.edges[ei];
        let ci = find_pose_idx(frame.rows, ed.child);
        let pi = find_pose_idx(frame.rows, ed.parent);
        if ci >= 0 && pi >= 0 {
            let child = frame.rows[ci];
            let parent = frame.rows[pi];
            let lane_pose = if ed.secondary { parent } else { child };
            let reveal: f32 = if frame.entrance { clamp01(child.alpha * 1.12 + 0.12) } else { 1.0 };
            let op_base: f32 = if frame.entrance { parent.alpha } else { min(parent.alpha, child.alpha) };
            let lane_r = floor(lane_pose.lane + 0.5);
            let dim_f: f32 = if !has_sel_lane || lane_r == sel_lane_r { 1.0 } else { 0.34 };
            let alpha = op_base * ed.alpha * dim_f;
            if alpha >= 0.015 {
                let ax = lane_x(parent.lane, inset, lanes_n);
                let ay = parent.y - parent.lift;
                let zx = lane_x(child.lane, inset, lanes_n);
                let zy = child.y - child.lift;
                let cv = edge_curve(ax, ay, zx, zy, ed.secondary);
                var pb = kui_ui::PathBuilder { .. };
                pb.move_to(kgpui::Point { x: ax, y: ay });
                if abs(ax - zx) < 0.01 {
                    pb.line_to(kgpui::Point { x: ax + (zx - ax) * reveal, y: ay + (zy - ay) * reveal });
                } else if reveal >= 1.0 {
                    pb.line_to(kgpui::Point { x: cv.sx, y: cv.sy });
                    pb.cubic_to(
                        kgpui::Point { x: cv.c1x, y: cv.c1y },
                        kgpui::Point { x: cv.c2x, y: cv.c2y },
                        kgpui::Point { x: cv.ex, y: cv.ey },
                    );
                    pb.line_to(kgpui::Point { x: zx, y: zy });
                } else {
                    let up_to = ceil((reveal * 24.0) as f64) as i64;
                    let span = max(0.01, abs(zy - ay));
                    let prefix = abs(cv.sy - ay) / span;
                    let curve = abs(cv.ey - cv.sy) / span;
                    var si_step: i64 = 1;
                    while si_step <= up_to {
                        let tt = min(reveal, (si_step) / 24.0);
                        var vx: f32 = ax;
                        var vy: f32 = ay;
                        if tt < prefix && prefix > 0.0001 {
                            let f = tt / prefix;
                            vx = ax + (cv.sx - ax) * f;
                            vy = ay + (cv.sy - ay) * f;
                        } else if tt < prefix + curve && curve > 0.0001 {
                            let f = (tt - prefix) / curve;
                            let u = 1.0 - f;
                            vx = u * u * u * cv.sx + 3.0 * u * u * f * cv.c1x + 3.0 * u * f * f * cv.c2x + f * f * f * cv.ex;
                            vy = u * u * u * cv.sy + 3.0 * u * u * f * cv.c1y + 3.0 * u * f * f * cv.c2y + f * f * f * cv.ey;
                        } else {
                            let rem = max(0.0001, 1.0 - prefix - curve);
                            let f = clamp01((tt - prefix - curve) / rem);
                            vx = cv.ex + (zx - cv.ex) * f;
                            vy = cv.ey + (zy - cv.ey) * f;
                        }
                        pb.line_to(kgpui::Point { x: vx, y: vy });
                        si_step += 1;
                    }
                }
                pb.stroke_into(dl, 2.0, tint_pose(lane_colors, lane_pose.lane).opacity(alpha), true);
            }
        }
        ei += 1;
    }

    // 2. Draw commit nodes (halo 10 @ 0.17, mask 8, dot 5, merge hole 3.2).
    var ri: i64 = 0;
    while ri < frame.rows.len {
        let p = frame.rows[ri];
        if p.alpha > 0.025 {
            let cx = lane_x(p.lane, inset, lanes_n);
            let cy = p.y - p.lift;
            let lane_r = floor(p.lane + 0.5);
            let dim_f: f32 = if !has_sel_lane || lane_r == sel_lane_r { 1.0 } else { 0.34 };
            let col = tint_pose(lane_colors, p.lane).opacity(p.alpha * dim_f);
            let focused = has_sel && str_eq(sel_id, p.row.id);
            if focused || p.lift > 0.5 {
                draw_dot(dl, cx, cy, 10.0, col.opacity(0.17));
            }
            draw_dot(dl, cx, cy, 8.0, surface.opacity(p.alpha));
            draw_dot(dl, cx, cy, 5.0, col);
            if p.row.parent_count > 1 {
                draw_dot(dl, cx, cy, 3.2, surface.opacity(p.alpha));
            }
        }
        ri += 1;
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn branch_mark(ui: kui_ui::Ui&, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kgpui::Point { x: 14.0 * 0.28, y: 14.0 * 0.76 });
    pb.line_to(kgpui::Point { x: 14.0 * 0.28, y: 14.0 * 0.16 });
    pb.stroke_into(dl, 1.0, color, true);

    var pb2 = kui_ui::PathBuilder { .. };
    pb2.move_to(kgpui::Point { x: 14.0 * 0.28, y: 14.0 * 0.59 });
    pb2.quad_to(
        kgpui::Point { x: 14.0 * 0.30, y: 14.0 * 0.35 },
        kgpui::Point { x: 14.0 * 0.72, y: 14.0 * 0.30 },
    );
    pb2.stroke_into(dl, 1.0, color, true);

    draw_dot(dl, 14.0 * 0.28, 14.0 * 0.76, 2.1, color);
    draw_dot(dl, 14.0 * 0.72, 14.0 * 0.30, 2.1, color);
    kui_ui::canvas_el(ui, 14.0, 14.0, dl.vertices)
}

fn avatar(ui: kui_ui::Ui&, author_name: const u8[:], diameter: f32) -> kui_ui::El {
    let idx = (digest1(author_name) as i64) % 6;
    let a = kui_ui::rgb(series_rgb(idx));
    let b = kui_ui::rgb(series_rgb((idx + 3) % 6));
    kui_ui::div(ui)
        .w(diameter).h(diameter).flex_none()
        .rounded(999.0).overflow_hidden()
        .bg_gradient(a, b, AVATAR_ANGLE_RAD)
}

fn fmt_date(row: const BranchCommit&, zh: bool) -> u8[..48] {
    var out: u8[..48] = [];
    if starts_with(row.id, "preview-") && str_eq(row.date, "Just now") {
        buf48_set(out, if zh { "刚刚" } else { "Just now" });
        return out;
    }
    out = row.date;
    out
}

fn fmt_commit_message(row: const BranchCommit&, zh: bool) -> u8[..160] {
    var out: u8[..160] = [];
    if zh && starts_with(row.id, "preview-merge-") && starts_with(row.message, "Merge pull request #") {
        // Parse "Merge pull request #<number> from <branch>"
        let pref_len: i64 = 20;
        let marker = " from ";
        var m_pos: i64 = -1;
        var i = pref_len;
        while i + marker.len <= row.message.len {
            var matched = true;
            var j: i64 = 0;
            while j < marker.len {
                if row.message[i + j] != marker[j] { matched = false; break; }
                j += 1;
            }
            if matched { m_pos = i; break; }
            i += 1;
        }
        if m_pos > pref_len {
            append_s160(out, "合并来自 ");
            var bi = m_pos + marker.len;
            while bi < row.message.len && out.len < 160 { out.push(row.message[bi]); bi += 1; }
            append_s160(out, " 的请求 #");
            var ni = pref_len;
            while ni < m_pos && out.len < 160 { out.push(row.message[ni]); ni += 1; }
            return out;
        }
    }
    out = row.message;
    out
}

fn face_u64(ui: kui_ui::Ui&, eid: u64, name: const u8[:], height: f32, r: f32, t: kui::Tone) -> kui_ui::El {
    let p = kui::paint_get();
    let bg, fg = kui::tone_colors(p, t);
    let ring = kui::theme_global().tokens.colors.focus_outline;
    kui_ui::div(ui)
        .id_u64(eid)
        .aria_label(name)
        .role(kgpui::Role.Button)
        .tab_index(0)
        .h(height)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(8.0)
        .rounded(r)
        .bg(bg)
        .text_color(fg)
        .text_size(14.0)
        .line_height(19.6)
        .font_medium()
        .whitespace_nowrap()
        .cursor_pointer()
        .focus_ring(ring)
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid) && (
        ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ")
    );
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn render_stats(ui: kui_ui::Ui&, row: const BranchCommit&, p: kui::Paint, zh: bool) -> kui_ui::El {
    var line = kui_ui::div(ui)
        .w_full().flex().items_center().flex_wrap().gap(7.0)
        .text_size(11.0).text_color(p.secondary)
        .child(kui::glyph_icon(ui, kui::Glyph.Link, 12.0, p.faint))
        .child(kui_ui::div(ui).text(row.hash));

    if row.has_additions {
        var ab: u8[..48] = [];
        ab.push('+');
        append_u32_48(ab, row.additions);
        line = line.child(kui_ui::div(ui).text_color(p.success).text(ab));
    }
    if row.has_deletions {
        var db: u8[..48] = [];
        append_s48(db, "−");
        append_u32_48(db, row.deletions);
        line = line.child(kui_ui::div(ui).text_color(p.danger).text(db));
    }
    if row.has_additions && row.has_deletions && sat_add_u32(row.additions, row.deletions) > 0 {
        let total = (row.additions as f64) + (row.deletions);
        let green = floor(((row.additions) / total) * 5.0 + 0.5) as i64;
        var sq = kui_ui::div(ui).flex().gap(2.0);
        var si: i64 = 0;
        while si < 5 {
            sq = sq.child(
                kui_ui::div(ui).w(6.0).h(6.0).rounded(1.0)
                    .bg(if si < green { p.success } else { p.danger })
            );
            si += 1;
        }
        line = line.child(sq);
    }
    if row.has_files {
        var fb: u8[..48] = [];
        append_u32_48(fb, row.files);
        append_s48(fb, " ");
        append_s48(fb, if zh { "个文件" } else { "files" });
        line = line
            .child(kui_ui::div(ui).flex_1().min_w(10.0))
            .child(kui_ui::div(ui).whitespace_nowrap().text(fb));
    }
    line
}

fn render_detail(
    ui: kui_ui::Ui&,
    pose: const Pose&,
    width: f32,
    height: f32,
    inset: f32,
    p: kui::Paint,
    radius: f32,
    zh: bool,
) -> kui_ui::El {
    let row = pose.row;
    let w = max(80.0, min(336.0, width - 16.0));
    let left = min(inset - 6.0, max(4.0, width - w - 8.0));
    let top: f32 = if pose.y + 184.0 < height {
        pose.y + 18.0
    } else {
        max(4.0, pose.y - 174.0)
    };
    let msg = fmt_commit_message(row, zh);
    let dt = fmt_date(row, zh);

    var card = kui_ui::div(ui)
        .absolute().left(left).top(top).w(w).max_h(172.0)
        .flex().flex_col().gap(6.0).p(12.0)
        .overflow_hidden().rounded(radius)
        .border_1().border_color(p.line)
        .bg(p.panel).shadow_lg()
        .text_size(13.0).line_height(17.0).text_color(p.ink)
        .child(kui_ui::div(ui).font_medium().text(msg));

    if row.has_body && row.body.len > 0 {
        card = card.child(
            kui_ui::div(ui)
                .max_h(53.0).overflow_hidden().text_color(p.secondary)
                .text(row.body)
        );
    }

    card = card
        .child(
            kui_ui::div(ui)
                .w_full().flex().items_center().gap(5.0)
                .text_size(11.0).text_color(p.secondary)
                .child(avatar(ui, row.author.name, 16.0))
                .child(kui_ui::div(ui).min_w(0.0).truncate().text(row.author.name))
                .child(kui_ui::div(ui).text("·"))
                .child(kui_ui::div(ui).min_w(0.0).truncate().text(dt))
        )
        .child(
            kui_ui::div(ui)
                .w_full().pt(6.0).border_t_1().border_color(p.line)
                .child(render_stats(ui, row, p, zh))
        );

    card
}

fn render(bg: BranchGraph&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let theme = kui::theme_global();
    let radius = theme.tokens.radius.md;
    let dark = theme.mode == kui::ThemeMode.Dark;
    let theme_accent = theme.accent.for_mode(theme.mode);
    let reduced = kui::disabled_motion() || ui.reduced_motion || bg.options.speed == 0.0;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();

    let root_id = kui_ui::eid_hash(bg.id_str);
    let board_id = kui_ui::eid_child(root_id, "branch-commits");

    // Track hover on root for autoplay pause.
    bg.hovering = ui.is_hovered(root_id);

    // Measure width from previous frame bounds or viewport.
    let prev_board = ui.bounds_of(board_id);
    var width: f32 = bg.width;
    if prev_board.size.width > 1.0 {
        width = prev_board.size.width + 18.0;
    } else if width <= 1.0 {
        width = max(180.0, min(760.0, ui.viewport_w));
    }
    bg.width = width;
    let narrow = width < 560.0;

    // Handle strategy RadioGroup clicks & keyboard (Left/Up/Right/Down/Home/End).
    let strat_n = bg.options.strategies.len;
    if strat_n > 1 {
        var si: i64 = 0;
        while si < strat_n {
            let sid = kui_ui::eid_index(kui_ui::eid_child(root_id, "branch-strategy"), si);
            let st_val = bg.options.strategies[si];
            if key_activates(ui, sid) {
                choose(bg, st_val, zh);
            }
            if ui.is_focused(sid) {
                var nav: i64 = -1;
                if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
                    nav = (si + strat_n - 1) % strat_n;
                } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
                    nav = (si + 1) % strat_n;
                } else if ui.key_pressed_named("Home") {
                    nav = 0;
                } else if ui.key_pressed_named("End") {
                    nav = strat_n - 1;
                }
                if nav >= 0 {
                    let next_s = bg.options.strategies[nav];
                    choose(bg, next_s, zh);
                    let target_sid = kui_ui::eid_index(kui_ui::eid_child(root_id, "branch-strategy"), nav);
                    ui.set_focus(target_sid, true);
                    break;
                }
            }
            si += 1;
        }
    }

    // Handle commit board blur, click-outside, keyboard navigation, hover & clicks.
    let list_focused = ui.is_focused(board_id);
    if bg.was_list_focused && !list_focused {
        bg.has_keyboard = false;
        bg.keyboard.clear();
    }
    bg.was_list_focused = list_focused;

    if prev_board.size.width > 1.0 && ui.mouse_down_outside(prev_board) {
        close_detail(bg);
    }

    let cur_hist = bg.data.layouts[strategy_idx(bg.strategy)];
    if list_focused && cur_hist.rows.len > 0 {
        let n_rows = cur_hist.rows.len;
        let cur_ki: i64 = if bg.has_keyboard { history_find_row(cur_hist, bg.keyboard) } else { -1 };
        var next_ki: i64 = -1;
        if ui.key_pressed_named("Up") {
            interact(bg);
            next_ki = if cur_ki < 0 { n_rows - 1 } else if cur_ki > 0 { cur_ki - 1 } else { 0 };
        } else if ui.key_pressed_named("Down") {
            interact(bg);
            next_ki = if cur_ki < 0 { 0 } else if cur_ki + 1 < n_rows { cur_ki + 1 } else { n_rows - 1 };
        } else if ui.key_pressed_named("Home") {
            interact(bg);
            next_ki = 0;
        } else if ui.key_pressed_named("End") {
            interact(bg);
            next_ki = n_rows - 1;
        } else if ui.key_pressed_named("Escape") {
            interact(bg);
            close_detail(bg);
        }
        if next_ki >= 0 {
            bg.keyboard = cur_hist.rows[next_ki].id;
            bg.has_keyboard = true;
            bg.has_pinned = false;
            bg.pinned.clear();
            bg.has_hovered = false;
            bg.hovered.clear();
        }
    }

    // Check hover & click on commit rows from previous frame.
    var any_row_hov = false;
    var rci: i64 = 0;
    while rci < cur_hist.rows.len {
        let rid = kui_ui::eid_child(kui_ui::eid_child(root_id, "branch-commit"), cur_hist.rows[rci].id);
        if ui.is_hovered(rid) {
            any_row_hov = true;
            bg.hovered = cur_hist.rows[rci].id;
            bg.has_hovered = true;
        }
        if ui.was_clicked(rid) {
            interact(bg);
            // Toggle pin on click (supports touch/mouse inspection & matches keyboard focus).
            if bg.has_pinned && str_eq(bg.pinned, cur_hist.rows[rci].id) {
                bg.has_pinned = false;
                bg.pinned.clear();
            } else {
                bg.pinned = cur_hist.rows[rci].id;
                bg.has_pinned = true;
            }
            bg.has_keyboard = false;
            bg.keyboard.clear();
            ui.set_focus(board_id, false);
        }
        rci += 1;
    }
    if !any_row_hov {
        bg.has_hovered = false;
        bg.hovered.clear();
    }

    // Advance Flight animation.
    let visible = bg.visible;
    if bg.flight.active {
        if reduced {
            bg.flight.active = false;
        } else if visible {
            if bg.flight.last_secs < 0.0 {
                bg.flight.last_secs = now;
            } else {
                let raw_dt = now - bg.flight.last_secs;
                bg.flight.last_secs = now;
                if raw_dt > 0.0 {
                    let dt = if raw_dt > 0.10 { 0.10 } else { raw_dt };
                    bg.flight.time += (dt as f32) * bg.options.speed;
                }
            }
            if bg.flight.time >= bg.flight.duration {
                bg.flight.active = false;
            } else {
                ui.request_animation_frame();
            }
        } else {
            bg.flight.last_secs = -1.0;
        }
    }

    // Autoplay cycle: [Open, Rebase, Merge, Squash] every 4.0s.
    let auto_ready = visible
        && !reduced
        && bg.options.autoplay
        && !bg.options.paused
        && !bg.options.has_strategy
        && !bg.autoplay_stopped
        && !bg.hovering
        && bg.options.speed > 0.0
        && bg.options.strategies.len > 1
        && !bg.flight.active
        && bg.options.commits.len > 0;
    if auto_ready {
        if bg.last_auto_secs < 0.0 {
            bg.last_auto_secs = now;
        } else {
            let raw_dt = now - bg.last_auto_secs;
            bg.last_auto_secs = now;
            if raw_dt > 0.0 {
                let dt = if raw_dt > 0.10 { 0.10 } else { raw_dt };
                bg.remaining -= (dt as f32) * bg.options.speed;
                if bg.remaining <= 0.0 {
                    let cycle: BranchStrategy[4] = [
                        BranchStrategy.Open,
                        BranchStrategy.Rebase,
                        BranchStrategy.Merge,
                        BranchStrategy.Squash,
                    ];
                    var cidx: i64 = 0;
                    var k: i64 = 0;
                    while k < 4 {
                        if cycle[k] == bg.strategy { cidx = k; break; }
                        k += 1;
                    }
                    var off: i64 = 1;
                    while off < 4 {
                        let cand = cycle[(cidx + off) % 4];
                        var allowed = false;
                        var si2: i64 = 0;
                        while si2 < bg.options.strategies.len {
                            if bg.options.strategies[si2] == cand { allowed = true; break; }
                            si2 += 1;
                        }
                        if allowed {
                            transition(bg, cand);
                            break;
                        }
                        off += 1;
                    }
                }
            }
        }
        ui.request_animation_frame();
    } else {
        bg.last_auto_secs = -1.0;
    }

    // Sample current frame & selected commit.
    let frame = current_frame(bg);
    var has_sel = false;
    var sel_id: u8[..48] = [];
    if bg.has_pinned { has_sel = true; sel_id = bg.pinned; }
    else if bg.has_keyboard { has_sel = true; sel_id = bg.keyboard; }
    else if bg.has_hovered { has_sel = true; sel_id = bg.hovered; }

    let sel_pose_idx: i64 = if has_sel { find_pose_idx(frame.rows, sel_id) } else { -1 };

    let lanes_n = bg.data.lanes.len;
    let extra_lanes = if lanes_n > 1 { lanes_n - 1 } else { 0 };
    let inset = min(
        max(68.0, width * 0.37),
        max(if narrow { 68.0 } else { 80.0 }, 26.0 + 18.0 * (extra_lanes as f32)),
    );

    // Resolve lane colors.
    var lane_colors: kgpui::Hsla[>..] = [];
    lane_colors.resize(lanes_n, p.bright);
    var lci: i64 = 0;
    while lci < lanes_n {
        let fallback = kui_ui::rgb(lane_fallback_rgb(dark, lci));
        let base_c = if lci == 0 && theme_accent.a > 0.01 { theme_accent } else { fallback };
        if bg.data.lanes[lci].has_color {
            lane_colors[lci] = bg.data.lanes[lci].color;
        } else if lci == 0 && bg.options.has_accent {
            lane_colors[lci] = bg.options.accent;
        } else {
            lane_colors[lci] = base_c;
        }
        lci += 1;
    }
    let accent = if lane_colors.len > 0 { lane_colors[0] } else { p.bright };

    // --- Header + Segmented Strategy Switcher ---
    var sel_strat_idx: i64 = -1;
    var si3: i64 = 0;
    while si3 < bg.options.strategies.len {
        if bg.options.strategies[si3] == bg.strategy { sel_strat_idx = si3; break; }
        si3 += 1;
    }
    let focus_strat_idx: i64 = if sel_strat_idx >= 0 { sel_strat_idx } else { 0 };

    if !bg.highlight_initialized || reduced {
        bg.highlight.reset(focus_strat_idx);
        bg.highlight_initialized = true;
    } else {
        bg.highlight.set(focus_strat_idx, false);
    }
    let hl_val, hl_active = bg.highlight.value(reduced);
    if hl_active { ui.request_animation_frame(); }

    let available: f32 = if narrow { max(96.0, width - 32.0) } else { 284.0 };
    let btn_w = (available - 6.0) / (max(1, bg.options.strategies.len));

    var pr_num_s: u8[..48] = [];
    pr_num_s.push('#');
    append_u32_48(pr_num_s, bg.options.pull_request.number);

    let heading_txt: const u8[:] = if bg.options.has_title { bg.options.title } else { bg.options.pull_request.title };

    var header = kui_ui::div(ui)
        .min_h(46.0).w_full().px_pad(7.0).gap(8.0).flex();
    if narrow {
        header = header.flex_col().items_start();
    } else {
        header = header.items_center().justify_between();
    }

    if heading_txt.len > 0 {
        header = header.child(
            kui_ui::div(ui)
                .flex().items_center().gap(8.0).min_w(0.0)
                .child(branch_mark(ui, p.secondary))
                .child(
                    kui_ui::div(ui)
                        .min_w(0.0).truncate()
                        .text_size(16.0).font_medium().text_color(p.ink)
                        .text(heading_txt)
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none().text_size(13.0).text_color(p.secondary)
                        .text(pr_num_s)
                )
        );
    }

    if bg.options.strategies.len > 1 {
        var switcher = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(root_id, "branch-strategies"))
            .role(kgpui::Role.RadioGroup)
            .aria_label(if zh { "合并策略预览" } else { "Merge strategy preview" })
            .relative().flex().w(available).h(38.0).flex_none()
            .p(3.0).rounded(radius).bg(p.stage);

        if sel_strat_idx >= 0 {
            switcher = switcher.child(
                kui_ui::div(ui)
                    .absolute().top(3.0).left(3.0 + hl_val * btn_w)
                    .w(btn_w).h(32.0).rounded(radius)
                    .bg(p.panel).border_1().border_color(p.line)
            );
        }

        var bi: i64 = 0;
        while bi < bg.options.strategies.len {
            let st_item = bg.options.strategies[bi];
            let sid = kui_ui::eid_index(kui_ui::eid_child(root_id, "branch-strategy"), bi);
            let is_cur = sel_strat_idx == bi;
            let sname = strategy_name(zh, st_item);
            let btn = face_u64(ui, sid, sname, 32.0, radius, kui::Tone.Clear)
                .role(kgpui::Role.RadioButton)
                .tab_index(if bi == focus_strat_idx { 0 } else { -1 })
                .checked(is_cur)
                .w(btn_w).h(32.0)
                .text_size(13.0).font_weight(kui_ui::FontWeight.Regular)
                .text_color(if is_cur { p.ink } else { p.secondary })
                .child(kui_ui::div(ui).whitespace_nowrap().truncate().text(sname));
            switcher = switcher.child(btn);
            bi += 1;
        }
        header = header.child(switcher);
    }

    // --- Commit Board (`Role.ListBox`) ---
    let cur_layout = bg.data.layouts[strategy_idx(bg.strategy)];
    let description = summary_text(bg, bg.strategy, zh);
    var list_aria: u8[..256] = [];
    append_s256(list_aria, if zh { "提交，从新到旧。" } else { "Commits, newest first." });
    append_s256(list_aria, " ");
    append_s256(list_aria, description);

    let list_w = max(120.0, width - 18.0);

    var board = kui_ui::div(ui)
        .id_u64(board_id)
        .role(kgpui::Role.ListBox)
        .aria_label(list_aria)
        .tab_index(if cur_layout.rows.len > 0 { 0 } else { -1 })
        .relative().w_full().h(frame.height).flex_none()
        .rounded(radius).border_1()
        .border_color(if ui.is_focus_visible(board_id) { p.focus } else { p.line })
        .overflow_hidden();

    var pi_row: i64 = 0;
    while pi_row < frame.rows.len {
        let pose = frame.rows[pi_row];
        let interactive = history_find_row(cur_layout, pose.row.id) >= 0;
        if pose.alpha > 0.012 || interactive {
            let row = pose.row;
            let is_active = has_sel && str_eq(sel_id, row.id);
            let dim_f: f32 = if sel_pose_idx >= 0 && abs(frame.rows[sel_pose_idx].lane - pose.lane) >= 0.5 {
                0.48
            } else {
                1.0
            };
            let left_in: f32 = if pose.lift > 0.5 { inset + pose.lift * 0.6 } else { inset };
            let row_bg = if is_active {
                p.hover
            } else {
                p.panel.opacity(clamp01(pose.lift / 14.0))
            };

            // Collect tags for this commit in current layout.
            let tag_cnt = history_tag_count(cur_layout, row.id);
            let stacked_tags = width < 400.0 && tag_cnt > 0;

            var msg_line = kui_ui::div(ui)
                .flex().items_center().min_w(0.0).gap(7.0);
            if row.parent_count > 1 {
                msg_line = msg_line.child(branch_mark(ui, p.secondary));
            }
            let cmsg = fmt_commit_message(row, zh);
            msg_line = msg_line.child(kui_ui::div(ui).min_w(0.0).truncate().text(cmsg));

            var msg_box = kui_ui::div(ui).flex_1().min_w(0.0).flex();
            if stacked_tags {
                msg_box = msg_box.flex_col().items_start().gap(0.0);
            } else {
                msg_box = msg_box.items_center().gap(7.0);
            }
            msg_box = msg_box.child(msg_line);

            if tag_cnt > 0 {
                var tags_row = kui_ui::div(ui)
                    .flex().items_center().gap(5.0).min_w(0.0);
                var ti: i64 = 0;
                while ti < cur_layout.tags.len {
                    if str_eq(cur_layout.tags[ti].tip_id, row.id) {
                        let tname = cur_layout.tags[ti].name;
                        let li_col = data_lane_index(bg.data.lanes, tname);
                        let ink = if li_col >= 0 && li_col < lane_colors.len { lane_colors[li_col] } else { accent };
                        tags_row = tags_row.child(
                            kui_ui::div(ui)
                                .max_w(if narrow { 106.0 } else { 124.0 }).min_w(0.0)
                                .px_pad(5.0).rounded(4.0)
                                .flex().items_center().gap(4.0)
                                .bg(ink.opacity(0.12))
                                .text_size(11.0).line_height(16.0).text_color(p.ink)
                                .child(kui_ui::div(ui).w(5.0).h(5.0).rounded(999.0).flex_none().bg(ink))
                                .child(kui_ui::div(ui).min_w(0.0).truncate().text(tname))
                        );
                    }
                    ti += 1;
                }
                msg_box = msg_box.child(tags_row);
            }

            var body = kui_ui::div(ui)
                .absolute()
                .top(pose.y - pose.lift - ROW * 0.5)
                .left(4.0).right(4.0).h(ROW)
                .pl(left_in - 4.0).pr(12.0)
                .flex().items_center().gap(12.0).min_w(0.0)
                .rounded(radius).bg(row_bg)
                .opacity(pose.alpha * dim_f)
                .text_size(14.0).line_height(20.0).text_color(p.ink)
                .child(msg_box);

            if width >= 560.0 {
                body = body.child(avatar(ui, row.author.name, 20.0));
            }
            if width >= 400.0 {
                let hash_col = kui_ui::mix_color(p.secondary, accent, clamp01(pose.lift / 22.0));
                body = body.child(
                    kui_ui::div(ui)
                        .w(64.0).flex_none().min_w(0.0).truncate()
                        .text_size(12.0).text_color(hash_col)
                        .text(row.hash)
                );
            }
            if width >= 720.0 {
                let dt_s = fmt_date(row, zh);
                body = body.child(
                    kui_ui::div(ui)
                        .w(88.0).flex_none().min_w(0.0).truncate()
                        .text_right().text_size(12.0).text_color(p.secondary)
                        .text(dt_s)
                );
            }

            if interactive {
                let rid = kui_ui::eid_child(kui_ui::eid_child(root_id, "branch-commit"), row.id);
                let kb_act = bg.has_keyboard && str_eq(bg.keyboard, row.id);
                var aria_c: u8[..256] = [];
                append_s256(aria_c, cmsg);
                append_s256(aria_c, ". ");
                append_s256(aria_c, row.hash);
                append_s256(aria_c, " · ");
                append_s256(aria_c, row.author.name);
                append_s256(aria_c, " · ");
                let dt_a = fmt_date(row, zh);
                append_s256(aria_c, dt_a);

                body = body
                    .id_u64(rid)
                    .role(kgpui::Role.ListBoxOption)
                    .aria_label(aria_c)
                    .selected(is_active)
                    .aria_active_descendant(kb_act)
                    .cursor_pointer();
            }

            board = board.child(body);
        }
        pi_row += 1;
    }

    // Graph canvas overlay (edges + commit dots).
    board = board.child(
        kui_ui::div(ui).absolute().left(0.0).top(0.0).w_full().h_full()
            .child(draw_graph_canvas(ui, list_w, frame.height, frame, lane_colors, has_sel, sel_id, p.panel, inset))
    );

    if sel_pose_idx >= 0 {
        board = board.child(render_detail(ui, frame.rows[sel_pose_idx], list_w, frame.height, inset, p, radius, zh));
    }

    if cur_layout.rows.len == 0 {
        board = board.child(
            kui_ui::div(ui)
                .w_full().h_full().flex().items_center().justify_center()
                .text_color(p.secondary)
                .text(if zh { "暂无提交" } else { "No commits to show" })
        );
    }

    // Root Region ARIA label.
    var region_label: u8[..256] = [];
    if bg.options.has_label {
        append_s256(region_label, bg.options.label);
    } else {
        append_s256(region_label, bg.options.pull_request.title);
        append_s256(region_label, " · ");
        append_s256(region_label, if zh { "提交图" } else { "Commit graph" });
        append_s256(region_label, " · ");
        var li_n: i64 = 0;
        while li_n < bg.data.lanes.len {
            if li_n > 0 { append_s256(region_label, ", "); }
            append_s256(region_label, bg.data.lanes[li_n].name);
            li_n += 1;
        }
    }

    var root = kui_ui::div(ui)
        .id_u64(root_id)
        .role(kgpui::Role.Region)
        .aria_label(region_label)
        .w_full().max_w(760.0).min_w(0.0)
        .p(8.0)
        .flex().flex_col().gap(8.0)
        .rounded(radius).border_1().border_color(p.line).bg(p.panel)
        .child(header)
        .child(board)
        .child(
            kui_ui::div(ui)
                .min_h(32.0).px_pad(7.0)
                .flex().items_center()
                .text_size(13.0).line_height(18.0).text_color(p.secondary)
                .child(kui_ui::div(ui).w_full().min_w(0.0).text(description))
        );

    if bg.has_announcement {
        root = root.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(root_id, "branch-announcement"))
                .absolute().w(1.0).h(1.0).overflow_hidden().opacity(0.0)
                .role(kgpui::Role.Status)
                .aria_label(bg.announcement)
        );
    }

    root
}

var demo_bg: BranchGraph = BranchGraph {};
var demo_init: bool = false;
var demo_zh: bool = false;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if !demo_init || demo_zh != zh {
        let prev_strat = if demo_init { demo_bg.strategy } else { BranchStrategy.Open };
        demo_init = true;
        demo_zh = zh;
        var opts = options_default(zh);
        opts.default_strategy = prev_strat;
        demo_bg = new_with_options(opts, "branch-graph");
    }
    let stage_h: f32 = if ui.viewport_w < 400.0 { 648.0 } else { 612.0 };
    kui_ui::div(ui)
        .w_full().min_w(0.0).min_h(stage_h)
        .px_pad(8.0).py_pad(22.0)
        .flex().justify_center().items_start()
        .child(
            kui_ui::div(ui).w_full().min_w(0.0).max_w(552.0)
                .child(render(demo_bg, ui))
        )
}
