// AgentTree — Hierarchical orchestrator and sub-agent tree with rolled-up branch costs and folding.
// 1:1 source-level, layout, motion, and interaction pure-K port of upstream KUI:
//   - registry/src/components/agent_tree.rs
//   - apps/story/src/extra_story/affect_pro.rs

namespace kui_agent_tree;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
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
import components.pro_chrome;

const MAX_TOOLS: i64 = 8;
const MAX_DESCENDANTS: i64 = 31;
const MAX_NODES: i64 = 48;
const MAX_COLLAPSED: i64 = 32;
const MAX_EVENT_COLLAPSED: i64 = 16;
const MAX_EVENTS: i64 = 16;

let SPIN_ARC_SVG: const u8[:] = "<circle cx=\"12\" cy=\"12\" r=\"8.5\" fill=\"none\" stroke=\"currentColor\" stroke-opacity=\"0.25\" stroke-width=\"2.5\"/><path d=\"M12 3.5A8.5 8.5 0 0 1 20.5 12\" fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-width=\"2.5\"/>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:agent_tree:slot0",  "demo:agent_tree:slot1",
    "demo:agent_tree:slot2",  "demo:agent_tree:slot3",
    "demo:agent_tree:slot4",  "demo:agent_tree:slot5",
    "demo:agent_tree:slot6",  "demo:agent_tree:slot7",
    "demo:agent_tree:slot8",  "demo:agent_tree:slot9",
    "demo:agent_tree:slot10", "demo:agent_tree:slot11",
    "demo:agent_tree:slot12", "demo:agent_tree:slot13",
    "demo:agent_tree:slot14", "demo:agent_tree:slot15",
];

// --- Deterministic ElementId Helpers ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn tree_stage_eid(base: u64) -> u64 { eid_key(base, "tree-stage") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "tree-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "tree-empty") }
fn step_spend_btn_eid(base: u64) -> u64 { eid_key(base, "step-spend-btn") }
fn hdr_tot_agents_eid(base: u64) -> u64 { eid_key(base, "tree-tot-agents") }
fn hdr_run_cnt_eid(base: u64) -> u64 { eid_key(base, "tree-run-cnt") }
fn hdr_total_cost_eid(base: u64) -> u64 { eid_key(base, "tree-total-cost") }
fn hdr_wait_btn_eid(base: u64) -> u64 { eid_key(base, "hdr-wait-btn") }
fn hdr_fail_btn_eid(base: u64) -> u64 { eid_key(base, "hdr-fail-btn") }
fn hdr_pop_eid(base: u64) -> u64 { eid_key(base, "hdr-pop") }
fn hdr_pop_pres_eid(base: u64) -> u64 { eid_key(base, "hdr-pop-pres") }
fn root_fold_phase_eid(base: u64) -> u64 { eid_key(base, "root-children-fold-ph") }
fn root_fold_box_eid(base: u64) -> u64 { eid_key(base, "root-children-fold") }
fn tmodal_scrim_eid(base: u64) -> u64 { eid_key(base, "tmodal-scrim") }
fn tmodal_pres_eid(base: u64) -> u64 { eid_key(base, "tmodal-pres") }
fn tmodal_vtx_eid(base: u64) -> u64 { eid_key(base, "tmodal-vtx") }
fn tmodal_dialog_eid(base: u64) -> u64 { eid_key(base, "tnode-dialog") }
fn tmodal_close_eid(base: u64) -> u64 { eid_key(base, "close-tmodal") }
fn tmodal_fold_eid(base: u64) -> u64 { eid_key(base, "modal-fold-toggle") }
fn tmodal_rej_eid(base: u64) -> u64 { eid_key(base, "tmodal-rej") }
fn tmodal_app_eid(base: u64) -> u64 { eid_key(base, "tmodal-app") }
fn tmodal_dis_eid(base: u64) -> u64 { eid_key(base, "tmodal-dis") }
fn tmodal_ret_eid(base: u64) -> u64 { eid_key(base, "tmodal-ret") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "tree-toast") }
fn sr_tree_eid(base: u64) -> u64 { eid_key(base, "sr-tree") }

fn node_card_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("tnode-", nid)) }
fn node_op_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("tnode-op-", nid)) }
fn node_fold_btn_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("fold-btn-", nid)) }
fn node_folded_line_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("folded-line-", nid)) }
fn node_folded_cost_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("folded-cost-", nid)) }
fn node_cost_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("tcost-", nid)) }
fn node_chk_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("tchk-", nid)) }
fn node_status_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("tst-", nid)) }
fn sub_fold_phase_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("l1-sub-fold-ph-", nid)) }
fn sub_fold_box_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("l1-sub-fold-", nid)) }
fn edge_vis_eid(base: u64, from_id: const u8[:], to_id: const u8[:]) -> u64 {
    eid_key(base, str("te-vis-", from_id, "-", to_id))
}
fn edge_spot_eid(base: u64, from_id: const u8[:], to_id: const u8[:]) -> u64 {
    eid_key(base, str("te-spt-", from_id, "-", to_id))
}
fn hpop_rej_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("hpop-rej-", nid)) }
fn hpop_app_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("hpop-app-", nid)) }
fn hpop_dis_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("hpop-dis-", nid)) }
fn hpop_ret_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("hpop-ret-", nid)) }
fn tmodal_own_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("tmd-own-", nid)) }
fn tmodal_br_eid(base: u64, nid: const u8[:]) -> u64 { eid_key(base, str("tmd-br-", nid)) }

// --- UTF-8 Buffer, String & Key Helpers ---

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

fn buf180(src: const u8[:]) -> u8[..180] {
    var out: u8[..180] = [];
    let n = utf8_clip(src, 180);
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

fn bytes_lt(lhs: const u8[:], rhs: const u8[:]) -> bool {
    let lim = min(lhs.len, rhs.len);
    var idx: i64 = 0;
    while idx < lim {
        if lhs[idx] != rhs[idx] { return lhs[idx] < rhs[idx]; }
        idx += 1;
    }
    lhs.len < rhs.len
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

fn key_is_escape(kn: const u8[:]) -> bool { kn == "Escape" || kn == "escape" }
fn key_is_return(kn: const u8[:]) -> bool { kn == "Return" || kn == "Enter" || kn == "return" || kn == "enter" }
fn key_is_space(kn: const u8[:]) -> bool { kn == "Space" || kn == " " || kn == "space" }
fn key_is_up(kn: const u8[:]) -> bool { kn == "Up" || kn == "ArrowUp" || kn == "up" }
fn key_is_down(kn: const u8[:]) -> bool { kn == "Down" || kn == "ArrowDown" || kn == "down" }
fn key_is_left(kn: const u8[:]) -> bool { kn == "Left" || kn == "ArrowLeft" || kn == "left" }
fn key_is_right(kn: const u8[:]) -> bool { kn == "Right" || kn == "ArrowRight" || kn == "right" }
fn key_is_home(kn: const u8[:]) -> bool { kn == "Home" || kn == "home" }
fn key_is_end(kn: const u8[:]) -> bool { kn == "End" || kn == "end" }

fn tr_zh(zh: bool, en: const u8[:], zh_s: const u8[:]) -> const u8[:] {
    if zh { zh_s } else { en }
}

// --- Public Data Model & Events (1:1 Rust Parity) ---

enum TreeStatus {
    Queued,
    Running,
    Waiting,
    Done,
    Failed,
    Stopped,
}

fn tree_status_label(ui: const kui_ui::Ui&, st: TreeStatus) -> const u8[:] {
    match st {
        Queued => kui::tr(ui, "Queued", "排队中"),
        Running => kui::tr(ui, "Running", "运行中"),
        Waiting => kui::tr(ui, "Needs you", "待确认"),
        Done => kui::tr(ui, "Done", "已完成"),
        Failed => kui::tr(ui, "Failed", "失败"),
        Stopped => kui::tr(ui, "Stopped", "已停止"),
    }
}

fn tree_status_is_muted(st: TreeStatus) -> bool {
    st == TreeStatus.Queued || st == TreeStatus.Stopped
}

enum TreeResolveAction {
    Approve,
    Reject,
    Retry,
    Dismiss,
}

enum AgentTreeEvent {
    Selected { agent_id: u8[..48] },
    CollapsedChanged { collapsed: u8[..48][..16] },
    Resolved { agent_id: u8[..48], action: TreeResolveAction },
}

enum HeaderFilterPopover {
    None,
    Waiting,
    Failed,
}

// Flat node record stored inside `TreeAgent.descendants` and `AgentTree.nodes`.
struct TreeAgentNode {
    id: u8[..48] = [],
    name: u8[..64] = [],
    model: u8[..48] = [],
    task: u8[..160] = [],
    status: TreeStatus = TreeStatus.Running,
    tools: u8[..24][..8] = [],
    cost: f64 = 0.08,
    elapsed_secs: i64 = 45,
    has_ask: bool = false,
    ask: u8[..180] = [],
    has_error: bool = false,
    error: u8[..180] = [],
    parent_idx: i64 = -1,
}

// Hierarchical orchestrator / sub-agent node builder (1:1 Rust `TreeAgent`).
struct TreeAgent {
    id: u8[..48] = [],
    name: u8[..64] = [],
    model: u8[..48] = [],
    task: u8[..160] = [],
    status: TreeStatus = TreeStatus.Running,
    tools: u8[..24][..8] = [],
    cost: f64 = 0.08,
    elapsed_secs: i64 = 45,
    has_ask: bool = false,
    ask: u8[..180] = [],
    has_error: bool = false,
    error: u8[..180] = [],
    descendants: TreeAgentNode[..31] = [],
}

fn sanitize_cost(cost: f64) -> f64 {
    if is_finite(cost) && cost >= 0.0 { return cost; }
    0.0
}

fn tree_agent_new(
    id: const u8[:],
    name: const u8[:],
    task: const u8[:],
    status: TreeStatus = TreeStatus.Running,
) -> TreeAgent {
    TreeAgent {
        id: buf48(id),
        name: buf64(name),
        model: [],
        task: buf160(task),
        status: status,
        tools: [],
        cost: 0.08,
        elapsed_secs: 45,
        has_ask: false,
        ask: [],
        has_error: false,
        error: [],
        descendants: [],
    }
}

fn with_model(ag: TreeAgent, model: const u8[:]) -> TreeAgent {
    var out = ag;
    out.model = buf48(model);
    out
}

fn with_tools(ag: TreeAgent, tools: const u8[:][:]) -> TreeAgent {
    var out = ag;
    out.tools.resize(0);
    var idx: i64 = 0;
    while idx < tools.len && out.tools.len < MAX_TOOLS {
        if tools[idx].len > 0 {
            out.tools.push(buf24(tools[idx]));
        }
        idx += 1;
    }
    out
}

fn with_tool(ag: TreeAgent, tool: const u8[:]) -> TreeAgent {
    var out = ag;
    if tool.len > 0 && out.tools.len < MAX_TOOLS {
        out.tools.push(buf24(tool));
    }
    out
}

fn with_usage(ag: TreeAgent, cost: f64, elapsed_secs: i64) -> TreeAgent {
    var out = ag;
    out.cost = sanitize_cost(cost);
    out.elapsed_secs = max(0, elapsed_secs);
    out
}

fn with_ask(ag: TreeAgent, ask: const u8[:]) -> TreeAgent {
    var out = ag;
    out.has_ask = true;
    out.ask = buf180(ask);
    out
}

fn with_error(ag: TreeAgent, err: const u8[:]) -> TreeAgent {
    var out = ag;
    out.has_error = true;
    out.error = buf180(err);
    out
}

fn agent_to_node(ag: const TreeAgent&, parent_idx: i64) -> TreeAgentNode {
    TreeAgentNode {
        id: ag.id,
        name: ag.name,
        model: ag.model,
        task: ag.task,
        status: ag.status,
        tools: ag.tools,
        cost: sanitize_cost(ag.cost),
        elapsed_secs: max(0, ag.elapsed_secs),
        has_ask: ag.has_ask,
        ask: ag.ask,
        has_error: ag.has_error,
        error: ag.error,
        parent_idx: parent_idx,
    }
}

fn append_child_into(out: TreeAgent&, kid: const TreeAgent&) {
    if out.descendants.len >= MAX_DESCENDANTS { return; }
    let kid_slot = out.descendants.len;
    out.descendants.push(agent_to_node(kid, -1));
    var di: i64 = 0;
    while di < kid.descendants.len && out.descendants.len < MAX_DESCENDANTS {
        var dn = kid.descendants[di];
        dn.parent_idx = if dn.parent_idx < 0 { kid_slot } else { kid_slot + 1 + dn.parent_idx };
        out.descendants.push(dn);
        di += 1;
    }
}

fn with_child(ag: TreeAgent, kid: TreeAgent) -> TreeAgent {
    var out = ag;
    append_child_into(out, kid);
    out
}

fn with_children(ag: TreeAgent, kids: const TreeAgent[:]) -> TreeAgent {
    var out = ag;
    out.descendants.resize(0);
    var ki: i64 = 0;
    while ki < kids.len {
        append_child_into(out, kids[ki]);
        ki += 1;
    }
    out
}

// --- Tree Topology, Cost Rollup, Avatar Seed & Formatting Helpers ---

fn unpack_tree_agent(root: const TreeAgent&) -> TreeAgentNode[>..] {
    var out: TreeAgentNode[>..] = [];
    out.push(agent_to_node(root, -1));
    var di: i64 = 0;
    while di < root.descendants.len {
        var dn = root.descendants[di];
        dn.parent_idx = if dn.parent_idx < 0 { 0 } else { dn.parent_idx + 1 };
        out.push(dn);
        di += 1;
    }
    out
}

fn count_tree_all(root: const TreeAgent&) -> i64 {
    1 + root.descendants.len
}

fn find_node_by_id(nodes: const TreeAgentNode[:], target: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < nodes.len {
        if bytes_eq(nodes[idx].id, target) { return idx; }
        idx += 1;
    }
    -1
}

fn is_descendant_of(nodes: const TreeAgentNode[:], anc: i64, idx: i64) -> bool {
    if anc < 0 || anc >= nodes.len || idx < 0 || idx >= nodes.len || anc == idx {
        return false;
    }
    var cur = nodes[idx].parent_idx;
    var hops: i64 = 0;
    while cur >= 0 && cur < nodes.len && hops <= nodes.len {
        if cur == anc { return true; }
        cur = nodes[cur].parent_idx;
        hops += 1;
    }
    false
}

fn rollup_cost_at(nodes: const TreeAgentNode[:], idx: i64) -> f64 {
    if idx < 0 || idx >= nodes.len { return 0.0; }
    var sum = sanitize_cost(nodes[idx].cost);
    var ni: i64 = 0;
    while ni < nodes.len {
        if ni != idx && is_descendant_of(nodes, idx, ni) {
            sum += sanitize_cost(nodes[ni].cost);
        }
        ni += 1;
    }
    sum
}

fn rollup_cost(root: const TreeAgent&) -> f64 {
    let nodes = unpack_tree_agent(root);
    rollup_cost_at(nodes, 0)
}

fn rollup_cost_of(root: const TreeAgent&, target_id: const u8[:]) -> f64 {
    let nodes = unpack_tree_agent(root);
    let idx = find_node_by_id(nodes, target_id);
    if idx < 0 { return 0.0; }
    rollup_cost_at(nodes, idx)
}

fn direct_child_count(nodes: const TreeAgentNode[:], idx: i64) -> i64 {
    var cnt: i64 = 0;
    var ni: i64 = 0;
    while ni < nodes.len {
        if nodes[ni].parent_idx == idx { cnt += 1; }
        ni += 1;
    }
    cnt
}

fn descendant_count(nodes: const TreeAgentNode[:], idx: i64) -> i64 {
    var cnt: i64 = 0;
    var ni: i64 = 0;
    while ni < nodes.len {
        if ni != idx && is_descendant_of(nodes, idx, ni) { cnt += 1; }
        ni += 1;
    }
    cnt
}

fn is_in_focus_chain(nodes: const TreeAgentNode[:], focus_idx: i64, idx: i64) -> bool {
    if focus_idx < 0 || focus_idx >= nodes.len { return true; }
    if focus_idx == idx { return true; }
    is_descendant_of(nodes, focus_idx, idx) || is_descendant_of(nodes, idx, focus_idx)
}

fn tree_avatar_seed(model: const u8[:], name: const u8[:] = "", aid: const u8[:] = "") -> const u8[:] {
    if contains_ci(model, "opus")
        || contains_ci(model, "sonnet")
        || contains_ci(model, "haiku")
        || contains_ci(model, "claude")
        || contains_ci(model, "anthropic")
    {
        return "claude";
    }
    if contains_ci(model, "gemini") { return "gemini"; }
    if contains_ci(model, "deepseek") { return "deepseek"; }
    if contains_ci(model, "mistral") || contains_ci(model, "codestral") { return "mistral"; }
    if contains_ci(model, "qwen") { return "qwen"; }
    if contains_ci(model, "llama") { return "llama"; }
    if contains_ci(model, "grok") { return "grok"; }
    if contains_ci(model, "gpt") || contains_ci(model, "openai") || contains_ci(model, "codex") {
        return "gpt";
    }
    if contains_ci(name, "orchestrat") || contains_ci(aid, "orchestrat")
        || contains_ci(name, "research") || contains_ci(aid, "research")
        || contains_ci(name, "writer") || contains_ci(aid, "writer")
        || contains_ci(name, "scrape") || contains_ci(aid, "scrape")
        || contains_ci(name, "lead") || contains_ci(aid, "lead")
    {
        return "claude";
    }
    if contains_ci(name, "analyst") || contains_ci(aid, "analyst")
        || contains_ci(name, "review") || contains_ci(aid, "review")
        || contains_ci(name, "audit") || contains_ci(aid, "audit")
    {
        return "gemini";
    }
    "gpt"
}

fn format_elapsed(secs_in: i64) -> u8[..24] {
    var out: u8[..24] = [];
    let secs = max(0, secs_in);
    if secs >= 3600 {
        let h = secs / 3600;
        let m = (secs % 3600) / 60;
        out.append(str(h, "h "));
        if m < 10 { out.push('0'); }
        out.append(str(m, "m"));
    } else if secs >= 60 {
        let m = secs / 60;
        let s = secs % 60;
        out.append(str(m, "m "));
        if s < 10 { out.push('0'); }
        out.append(str(s, "s"));
    } else {
        out.append(str(secs, "s"));
    }
    out
}

fn format_usd(amount: f64) -> u8[..24] {
    var out: u8[..24] = [];
    let safe = sanitize_cost(amount);
    let cents = floor(safe * 100.0 + 0.5) as i64;
    let dollars = cents / 100;
    let rem = cents % 100;
    out.append(str("$", dollars, "."));
    if rem < 10 { out.push('0'); }
    out.append(str(rem));
    out
}

fn tr_tree_name_zh(zh: bool, nid: const u8[:], fallback: const u8[:]) -> const u8[:] {
    if nid == "orchestrator" { return tr_zh(zh, "Orchestrator", "主控编排器"); }
    if nid == "researcher" { return tr_zh(zh, "Researcher", "竞品调研员"); }
    if nid == "scraper" { return tr_zh(zh, "Scraper", "网页抓取器"); }
    if nid == "analyst" { return tr_zh(zh, "Analyst", "数据分析师"); }
    if nid == "writer" { return tr_zh(zh, "Writer", "文案撰写员"); }
    if nid == "coder" { return tr_zh(zh, "Coder", "前端编码员"); }
    if nid == "checkout-sub" { return tr_zh(zh, "Stripe verifier", "支付校验器"); }
    fallback
}

fn tr_tree_name(ui: const kui_ui::Ui&, nid: const u8[:], fallback: const u8[:]) -> const u8[:] {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    tr_tree_name_zh(zh, nid, fallback)
}

fn tr_tree_task(ui: const kui_ui::Ui&, en: const u8[:]) -> const u8[:] {
    if en == "Launch the new pricing page by Friday" {
        return kui::tr(ui, "Launch the new pricing page by Friday", "周五前完成新版定价页上线");
    }
    if en == "Compare the pricing of five competitors" {
        return kui::tr(ui, "Compare the pricing of five competitors", "对比五家竞品的定价档位");
    }
    if en == "Scrape public pricing tables & annual tiers" {
        return kui::tr(ui, "Scrape public pricing tables & annual tiers", "抓取公开定价表与年付折扣");
    }
    if en == "Synthesize seat-tier elasticity table" {
        return kui::tr(ui, "Synthesize seat-tier elasticity table", "整理席位阶梯价格对比矩阵");
    }
    if en == "Write the copy for the three plans" {
        return kui::tr(ui, "Write the copy for the three plans", "撰写三档套餐标题与权益文案");
    }
    if en == "Build the page and wire up checkout" {
        return kui::tr(ui, "Build the page and wire up checkout", "开发定价页面并接入结账流程");
    }
    if en == "Verify Stripe webhook & annual coupon IDs" {
        return kui::tr(ui, "Verify Stripe webhook & annual coupon IDs", "校验 Stripe 回调与年付优惠码");
    }
    en
}

fn tr_tree_ask(ui: const kui_ui::Ui&, en: const u8[:]) -> const u8[:] {
    if en == "Approve enterprise SLA guarantee line (\"99.99% uptime backed by service credits\") before publishing?" {
        return kui::tr(
            ui,
            "Approve enterprise SLA guarantee line (\"99.99% uptime backed by service credits\") before publishing?",
            "发布前是否批准企业版 SLA 承诺文案（“99.99% 可用性及服务积分赔付保障”）？",
        );
    }
    en
}

// Default 7-node pricing launch orchestration tree (exact Rust `default_tree_root`, $0.89 total).
fn default_tree_root() -> TreeAgent {
    let scraper = tree_agent_new(
        "scraper",
        "Scraper",
        "Scrape public pricing tables & annual tiers",
        TreeStatus.Done,
    )
    .with_model("Haiku 4.5")
    .with_tool("GitHub")
    .with_usage(0.09, 48);

    let analyst = tree_agent_new(
        "analyst",
        "Analyst",
        "Synthesize seat-tier elasticity table",
        TreeStatus.Running,
    )
    .with_model("Gemini 3.8 Pro")
    .with_tool("Notion")
    .with_usage(0.11, 64);

    let researcher = tree_agent_new(
        "researcher",
        "Researcher",
        "Compare the pricing of five competitors",
        TreeStatus.Running,
    )
    .with_model("Sonnet 5.5")
    .with_tool("Notion")
    .with_tool("HubSpot")
    .with_usage(0.12, 92)
    .with_child(scraper)
    .with_child(analyst);

    let writer = tree_agent_new(
        "writer",
        "Writer",
        "Write the copy for the three plans",
        TreeStatus.Waiting,
    )
    .with_model("Opus 5.5")
    .with_tool("Notion")
    .with_tool("Figma")
    .with_usage(0.16, 78)
    .with_ask("Approve enterprise SLA guarantee line (\"99.99% uptime backed by service credits\") before publishing?");

    let checkout_sub = tree_agent_new(
        "checkout-sub",
        "Stripe verifier",
        "Verify Stripe webhook & annual coupon IDs",
        TreeStatus.Running,
    )
    .with_model("Sonnet 5.5")
    .with_tool("Stripe")
    .with_usage(0.08, 39);

    let coder = tree_agent_new(
        "coder",
        "Coder",
        "Build the page and wire up checkout",
        TreeStatus.Running,
    )
    .with_model("GPT-6 Sol")
    .with_tool("GitHub")
    .with_tool("Figma")
    .with_tool("Stripe")
    .with_usage(0.19, 86)
    .with_child(checkout_sub);

    tree_agent_new(
        "orchestrator",
        "Orchestrator",
        "Launch the new pricing page by Friday",
        TreeStatus.Running,
    )
    .with_model("Opus 5.5")
    .with_tool("Slack")
    .with_tool("Notion")
    .with_tool("GitHub")
    .with_usage(0.14, 105)
    .with_child(researcher)
    .with_child(writer)
    .with_child(coder)
}

// --- AgentTree State Struct & Full Rust Public API ---

struct AgentTree {
    id_buf: u8[..64] = [],
    has_title: bool = false,
    title_buf: u8[..80] = [],
    has_root: bool = false,
    nodes: TreeAgentNode[..48] = [],
    custom_data: bool = false,
    collapsed: u8[..48][..32] = [],
    has_hovered: bool = false,
    hovered_id: u8[..48] = [],
    has_selected: bool = false,
    selected_id: u8[..48] = [],
    has_last_selected: bool = false,
    last_selected_id: u8[..48] = [],
    header_pop: HeaderFilterPopover = HeaderFilterPopover.None,
    last_header_pop: HeaderFilterPopover = HeaderFilterPopover.None,
    focused_card_idx: i64 = 0,
    spawn_counter: i64 = 0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    boot: f64 = 0.0,
    measured_width: f32 = 780.0,
    last_vp_w: f32 = 0.0,
    event_log: AgentTreeEvent[..16] = [],
}

fn id_str(t: const AgentTree&) -> const u8[:] {
    if t.id_buf.len > 0 { return t.id_buf; }
    "agent-tree"
}

fn id_list_contains(list: const u8[..48][:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < list.len {
        if bytes_eq(list[idx], target) { return true; }
        idx += 1;
    }
    false
}

fn push_event(t: AgentTree&, ev: AgentTreeEvent) {
    if t.event_log.len >= MAX_EVENTS {
        var idx: i64 = 0;
        while idx + 1 < t.event_log.len {
            t.event_log[idx] = t.event_log[idx + 1];
            idx += 1;
        }
        t.event_log.resize(MAX_EVENTS - 1);
    }
    t.event_log.push(ev);
}

fn show_toast(t: AgentTree&, msg: const u8[:]) {
    t.has_toast = true;
    t.toast_msg = buf128(msg);
    t.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn load_root_into(t: AgentTree&, root: const TreeAgent&) {
    t.nodes.resize(0);
    let unpacked = unpack_tree_agent(root);
    var ni: i64 = 0;
    while ni < unpacked.len && t.nodes.len < MAX_NODES {
        t.nodes.push(unpacked[ni]);
        ni += 1;
    }
    t.has_root = t.nodes.len > 0;
}

fn init_agent_tree(t: AgentTree&, id: const u8[:]) {
    t = AgentTree {
        id_buf: buf64(id),
        boot: kui_ui::now_secs(),
        measured_width: 780.0,
        ..
    };
    let root = default_tree_root();
    load_root_into(t, root);
}

fn new(id: const u8[:] = "agent-tree") -> AgentTree {
    var t = AgentTree {};
    init_agent_tree(t, id);
    t
}

fn with_title(t: AgentTree, title: const u8[:]) -> AgentTree {
    var out = t;
    out.has_title = true;
    out.title_buf = buf80(title);
    out
}

fn with_root(t: AgentTree, root: TreeAgent) -> AgentTree {
    var out = t;
    load_root_into(out, root);
    out.custom_data = true;
    out
}

fn without_root(t: AgentTree) -> AgentTree {
    var out = t;
    out.nodes.resize(0);
    out.has_root = false;
    out.custom_data = true;
    out
}

fn with_default_collapsed(t: AgentTree, ids: const u8[:][:]) -> AgentTree {
    var out = t;
    out.collapsed.resize(0);
    var idx: i64 = 0;
    while idx < ids.len && out.collapsed.len < MAX_COLLAPSED {
        let item = buf48(ids[idx]);
        if item.len > 0 && !id_list_contains(out.collapsed, item) {
            out.collapsed.push(item);
        }
        idx += 1;
    }
    out
}

fn with_loading(t: AgentTree, loading: bool) -> AgentTree {
    var out = t;
    out.loading = loading;
    out
}

fn with_empty(t: AgentTree, empty: bool) -> AgentTree {
    var out = t;
    out.empty = empty;
    out
}

fn total_cost(t: const AgentTree&) -> f64 {
    if !t.has_root || t.nodes.len == 0 { return 0.0; }
    rollup_cost_at(t.nodes, 0)
}

fn node_count(t: const AgentTree&) -> i64 {
    if !t.has_root { return 0; }
    t.nodes.len
}

fn find_agent(t: const AgentTree&, agent_id: const u8[:]) -> i64 {
    if !t.has_root { return -1; }
    find_node_by_id(t.nodes, agent_id)
}

fn selected_agent_id(t: const AgentTree&) -> const u8[:] {
    if t.has_selected { return t.selected_id; }
    ""
}

fn is_branch_collapsed(t: const AgentTree&, branch_id: const u8[:]) -> bool {
    id_list_contains(t.collapsed, branch_id)
}

fn sort_event_ids(items: u8[..48][..16]&) {
    var i: i64 = 1;
    while i < items.len {
        let key = items[i];
        var j = i - 1;
        while j >= 0 && bytes_lt(key, items[j]) {
            items[j + 1] = items[j];
            j -= 1;
        }
        items[j + 1] = key;
        i += 1;
    }
}

fn toggle_branch(t: AgentTree&, branch_id: const u8[:]) {
    let bid = buf48(branch_id);
    if bid.len == 0 { return; }
    var found: i64 = -1;
    var idx: i64 = 0;
    while idx < t.collapsed.len {
        if bytes_eq(t.collapsed[idx], bid) {
            found = idx;
            break;
        }
        idx += 1;
    }
    if found >= 0 {
        var shift = found;
        while shift + 1 < t.collapsed.len {
            t.collapsed[shift] = t.collapsed[shift + 1];
            shift += 1;
        }
        t.collapsed.resize(t.collapsed.len - 1);
    } else if t.collapsed.len < MAX_COLLAPSED {
        t.collapsed.push(bid);
    }
    var sorted: u8[..48][..16] = [];
    var ci: i64 = 0;
    while ci < t.collapsed.len && sorted.len < MAX_EVENT_COLLAPSED {
        sorted.push(t.collapsed[ci]);
        ci += 1;
    }
    sort_event_ids(sorted);
    push_event(t, AgentTreeEvent.CollapsedChanged { collapsed: sorted });
}

fn resolve_agent_inner(t: AgentTree&, agent_id: const u8[:], action: TreeResolveAction, zh: bool) {
    let target = buf48(agent_id);
    var disp_name = buf64(target);
    let nidx = find_agent(t, target);
    if nidx >= 0 {
        if t.custom_data {
            disp_name = t.nodes[nidx].name;
        } else {
            disp_name = buf64(tr_tree_name_zh(zh, t.nodes[nidx].id, t.nodes[nidx].name));
        }
        match action {
            Approve => {
                t.nodes[nidx].status = TreeStatus.Running;
                t.nodes[nidx].has_ask = false;
                t.nodes[nidx].ask.resize(0);
                t.nodes[nidx].cost = sanitize_cost(t.nodes[nidx].cost) + 0.06;
            },
            Reject => {
                t.nodes[nidx].status = TreeStatus.Stopped;
                t.nodes[nidx].has_ask = false;
                t.nodes[nidx].ask.resize(0);
            },
            Retry => {
                t.nodes[nidx].status = TreeStatus.Running;
                t.nodes[nidx].has_error = false;
                t.nodes[nidx].error.resize(0);
                t.nodes[nidx].cost = sanitize_cost(t.nodes[nidx].cost) + 0.05;
            },
            Dismiss => {
                t.nodes[nidx].status = TreeStatus.Stopped;
                t.nodes[nidx].has_error = false;
                t.nodes[nidx].error.resize(0);
            },
        }
    }
    t.header_pop = HeaderFilterPopover.None;
    t.has_selected = false;
    t.selected_id.resize(0);

    let verb: const u8[:] = match action {
        Approve => tr_zh(zh, "Approved", "已批准"),
        Reject => tr_zh(zh, "Rejected", "已拒绝"),
        Retry => tr_zh(zh, "Retrying", "正在重试"),
        Dismiss => tr_zh(zh, "Dismissed", "已忽略"),
    };
    show_toast(t, str(verb, " ", disp_name));
    push_event(t, AgentTreeEvent.Resolved {
        agent_id: target,
        action: action,
    });
}

fn resolve_agent(t: AgentTree&, agent_id: const u8[:], action: TreeResolveAction) {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    resolve_agent_inner(t, agent_id, action, zh);
}

fn resolve_agent(t: AgentTree&, agent_id: const u8[:], action: TreeResolveAction, ui: const kui_ui::Ui&) {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    resolve_agent_inner(t, agent_id, action, zh);
}

fn add_step_spend(t: AgentTree&) {
    t.spawn_counter += 1;
    if !t.has_root || t.nodes.len == 0 { return; }
    if (t.spawn_counter % 2) == 1 {
        let sc_idx = find_node_by_id(t.nodes, "scraper");
        if sc_idx >= 0 {
            t.nodes[sc_idx].cost = sanitize_cost(t.nodes[sc_idx].cost) + 0.07;
        } else {
            t.nodes[0].cost = sanitize_cost(t.nodes[0].cost) + 0.07;
        }
    } else {
        let cd_idx = find_node_by_id(t.nodes, "coder");
        if cd_idx >= 0 {
            let kids = direct_child_count(t.nodes, cd_idx);
            if kids < 3 && t.nodes.len < MAX_NODES {
                var sub_tools: u8[..24][..8] = [];
                sub_tools.push(buf24("GitHub"));
                t.nodes.push(TreeAgentNode {
                    id: buf48(str("sub-test-", t.spawn_counter)),
                    name: buf64("Test verifier"),
                    model: buf48("Haiku 4.5"),
                    task: buf160("Verify responsive checkout layout"),
                    status: TreeStatus.Running,
                    tools: sub_tools,
                    cost: 0.09,
                    elapsed_secs: 12,
                    has_ask: false,
                    ask: [],
                    has_error: false,
                    error: [],
                    parent_idx: cd_idx,
                });
            } else {
                t.nodes[cd_idx].cost = sanitize_cost(t.nodes[cd_idx].cost) + 0.08;
            }
        }
    }
}

fn set_loading(t: AgentTree&, loading: bool) {
    t.loading = loading;
}

fn is_loading(t: const AgentTree&) -> bool {
    t.loading
}

fn set_empty(t: AgentTree&, empty: bool) {
    t.empty = empty;
}

fn is_empty(t: const AgentTree&) -> bool {
    t.empty || !t.has_root || t.nodes.len == 0
}

fn events(t: const AgentTree&) -> const AgentTreeEvent[:] {
    t.event_log
}

fn clear_events(t: AgentTree&) {
    t.event_log.resize(0);
}

fn drain_events(t: AgentTree&) -> AgentTreeEvent[>..] {
    var out: AgentTreeEvent[>..] = [];
    var idx: i64 = 0;
    while idx < t.event_log.len {
        out.push(t.event_log[idx]);
        idx += 1;
    }
    t.event_log.resize(0);
    out
}

// --- Visual, Shadow, Tactile, Rolling & Connector Primitives ---

fn pro_card_shadow_token(dark: bool) -> kgpui::BoxShadow {
    if dark {
        return kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0);
    }
    kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
}

fn build_tactile_box(
    ui: kui_ui::Ui&,
    eid: u64,
    role_v: kgpui::Role,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    selected: bool,
    stretch_inner: bool,
    content: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let prs = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let sel_t = kui::pro_phase(ui, eid_key(eid, "sel"), selected, 0.20, 0.20);
    let bg_c = kui::pro_mix_color(rest_bg, hover_bg, max(hov, sel_t * 0.65));
    let bdr_c = kui::pro_mix_color(rest_border, hover_border, max(hov, sel_t));
    let dy: f32 = if rm { 0.0 } else { 0.5 * prs };

    var inner = kui_ui::div(ui).relative().top(dy).flex_col().child(content);
    if stretch_inner {
        inner = inner.w_full();
    }

    var box_el = kui_ui::div(ui)
        .id_u64(eid)
        .role(role_v)
        .aria_label(aria)
        .selected(selected)
        .tab_index(0)
        .rounded(radius)
        .bg(bg_c)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_col()
        .child(inner);
    if bdr_c.a > 0.001 {
        box_el = box_el.border_1().border_color(bdr_c);
    }
    box_el
}

fn build_pro_action_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let prs = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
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
    let bc = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };
    let face_bg = kui::pro_mix_color(bg_rest, bg_hov, hov);
    let dy: f32 = if rm { 0.0 } else { 0.75 * prs };

    var inner = kui_ui::div(ui)
        .relative()
        .top(dy)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        inner = inner.child(kui::pro_icon(ui, icon, 13.0, fg_rest).flex_none());
    }
    inner = inner.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg_rest)
            .whitespace_nowrap()
    );

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .h(28.0)
        .px_pad(9.0)
        .rounded(7.0)
        .bg(face_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .child(inner);
    if bc.a > 0.001 {
        btn = btn.border_1().border_color(bc);
    }
    btn
}

fn build_rolling_text(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    decimals: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let safe_v: f64 = if is_finite(value) { value } else { 0.0 };
    let shown, dy = kui::pro_rolling_value(ui, eid, safe_v);
    var txt: u8[..64] = [];
    if prefix.len > 0 { txt.append(prefix); }
    if decimals <= 0 {
        let iv = floor(shown + 0.5) as i64;
        txt.append(str(iv));
    } else {
        let cents = floor(max(0.0, shown) * 100.0 + 0.5) as i64;
        let whole = cents / 100;
        let rem = cents % 100;
        txt.append(str(whole, "."));
        if rem < 10 { txt.push('0'); }
        txt.append(str(rem));
    }
    if suffix.len > 0 { txt.append(suffix); }
    var el = kui_ui::text_el(ui, txt)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { el = el.font_medium(); }
    el
}

fn build_active_spinner(ui: kui_ui::Ui&, elapsed_ms: f32, color: kgpui::Hsla, rm: bool) -> kui_ui::El {
    if rm {
        return kui_ui::svg_el(ui, SPIN_ARC_SVG, 11.5, 24.0, color).flex_none();
    }
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx: f32 = 5.75;
    let cy: f32 = 5.75;
    let r: f32 = 4.08;
    pb.add_circle(cx, cy, r, 16);
    pb.stroke_into(dl, 1.25, color.opacity(0.25), false);
    pb.reset();
    let frac = (elapsed_ms / 900.0) - floor(elapsed_ms / 900.0);
    let a0 = -((PI * 0.5) as f32) + frac * TAU;
    pb.add_arc(cx, cy, r, a0, a0 + ((PI * 0.5) as f32), 10);
    pb.stroke_into(dl, 1.35, color, false);
    kui_ui::canvas_el(ui, 11.5, 11.5, dl.vertices).flex_none()
}

fn paint_tree_elbow(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    color: kgpui::Hsla,
    stroke_w: f32,
) {
    let dy = y1 - y0;
    let dx = x1 - x0;
    let r = max(0.0, min(radius, min(abs(dy) * 0.5, abs(dx) * 0.5)));
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(x0, y0));
    if r < 1.0 {
        pb.line_to(kui_ui::point(x0, y1));
        pb.line_to(kui_ui::point(x1, y1));
    } else {
        let sy: f32 = if dy >= 0.0 { 1.0 } else { -1.0 };
        let sx: f32 = if dx >= 0.0 { 1.0 } else { -1.0 };
        let bx = x0;
        let by = y1 - sy * r;
        let cx = x0;
        let cy = y1;
        let dx_p = x0 + sx * r;
        let dy_p = y1;
        pb.line_to(kui_ui::point(bx, by));
        var k: i64 = 1;
        while k <= 6 {
            let u = (k as f32) / 6.0;
            let inv = 1.0 - u;
            pb.line_to(kui_ui::point(
                inv * inv * bx + 2.0 * inv * u * cx + u * u * dx_p,
                inv * inv * by + 2.0 * inv * u * cy + u * u * dy_p,
            ));
            k += 1;
        }
        pb.line_to(kui_ui::point(x1, y1));
    }
    pb.stroke_into(dl, stroke_w, color, false);
}

fn paint_ring_dot(
    dl: kui_ui::DrawList&,
    cx: f32,
    cy: f32,
    r: f32,
    fill_color: kgpui::Hsla,
    stroke_color: kgpui::Hsla,
    stroke_w: f32,
) {
    let outer = r + stroke_w * 0.5;
    let inner = max(1.0, outer - stroke_w);
    var pb = kui_ui::PathBuilder { .. };
    pb.add_circle(cx, cy, outer, 14);
    pb.fill_into(dl, stroke_color);
    pb.reset();
    pb.add_circle(cx, cy, inner, 12);
    pb.fill_into(dl, fill_color);
}

// --- Loop-Safe Extracted UI Builders (libtcc -O2 Safe) ---

struct EdgeSpec {
    from_idx: i64,
    to_idx: i64,
    s_bend: bool,
    muted: bool,
    vis: f32,
    spot: f32,
}

struct AnchorDot {
    x: f32,
    y: f32,
}

fn has_anchor_near(anchors: const AnchorDot[:], x: f32, y: f32) -> bool {
    var idx: i64 = 0;
    while idx < anchors.len {
        if abs(anchors[idx].x - x) < 1.0 && abs(anchors[idx].y - y) < 1.0 {
            return true;
        }
        idx += 1;
    }
    false
}

fn build_links_canvas(
    ui: kui_ui::Ui&,
    stage_bounds: kui_ui::Bounds,
    edges: const EdgeSpec[:],
    card_eids: const u64[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var anchors: AnchorDot[>..] = [];
    var missing = stage_bounds.size.width < 1.0 || stage_bounds.size.height < 1.0;

    let link_blue = if p.dark { p.blue.opacity(0.76) } else { kui_ui::rgb(0x83c7fe) };
    let link_muted = p.line_strong;
    let pulse_blue = p.blue;

    if !missing {
        let sx = stage_bounds.origin.x;
        let sy = stage_bounds.origin.y;
        var idx: i64 = 0;
        while idx < edges.len {
            let ed = edges[idx];
            let b0 = ui.bounds_of(card_eids[ed.from_idx]);
            let b1 = ui.bounds_of(card_eids[ed.to_idx]);
            if b0.size.width < 1.0 || b1.size.width < 1.0 {
                missing = true;
                idx += 1;
                continue;
            }
            let base_c = if ed.muted { link_muted } else { link_blue };
            let col = kui::pro_mix_color(base_c.opacity(ed.vis), pulse_blue.opacity(0.92), ed.spot * 0.55);
            let sw = 1.5 + 0.45 * ed.spot;
            if ed.s_bend {
                let x0 = (b0.origin.x + b0.size.width * 0.5) - sx;
                let y0 = (b0.origin.y + b0.size.height) - sy;
                let x1 = (b1.origin.x + b1.size.width * 0.5) - sx;
                let y1 = b1.origin.y - sy;
                kui::pro_connector_pulse(dl, x0, y0, x1, y1, -1.0, col, 8.0, sw);
                if !has_anchor_near(anchors, x0, y0) {
                    anchors.push(AnchorDot { x: x0, y: y0 });
                }
            } else {
                let x0 = (b0.origin.x + 16.0) - sx;
                let y0 = (b0.origin.y + b0.size.height) - sy;
                let x1 = b1.origin.x - sx;
                let y1 = (b1.origin.y + b1.size.height * 0.5) - sy;
                paint_tree_elbow(dl, x0, y0, x1, y1, 5.5, col, sw);
                if !has_anchor_near(anchors, x0, y0) {
                    anchors.push(AnchorDot { x: x0, y: y0 });
                }
            }
            idx += 1;
        }

        var ai: i64 = 0;
        while ai < anchors.len {
            paint_ring_dot(dl, anchors[ai].x, anchors[ai].y, 3.25, p.card, link_blue, 1.5);
            ai += 1;
        }
    }

    if missing && edges.len > 0 {
        ui.request_animation_frame();
    }

    kui_ui::canvas_el(ui, max(1.0, stage_bounds.size.width), max(1.0, stage_bounds.size.height), dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

fn build_tools_strip(ui: kui_ui::Ui&, tools: const u8[..24][:]) -> kui_ui::El {
    let shown = min(3, tools.len);
    var strip = kui_ui::div(ui).flex_none().mt(1.0).flex_row().items_center();
    var idx: i64 = 0;
    while idx < shown {
        var tile = kui_ui::div(ui).flex_none().child(kui::pro_app_tile(ui, tools[idx], 16.0));
        if idx > 0 { tile = tile.ml(-4.0); }
        strip = strip.child(tile);
        idx += 1;
    }
    strip
}

fn build_tree_status_pill(
    ui: kui_ui::Ui&,
    base: u64,
    nid: const u8[:],
    st: TreeStatus,
    elapsed_ms: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let bg_c = match st {
        Running => p.accent_soft,
        Waiting => p.amber_soft,
        Done => p.green_soft,
        Failed => p.red_soft,
        _ => p.chip,
    };
    let fg_c = match st {
        Running => p.blue,
        Waiting => p.amber_ink,
        Done => p.green_ink,
        Failed => p.red_ink,
        _ => p.muted,
    };
    var pill = kui_ui::div(ui)
        .h(18.0)
        .px_pad(6.0)
        .flex_none()
        .rounded(4.0)
        .bg(bg_c)
        .flex_row()
        .items_center()
        .gap(4.0);
    if st == TreeStatus.Running {
        pill = pill.child(build_active_spinner(ui, elapsed_ms, fg_c, rm));
    } else if st == TreeStatus.Done {
        pill = pill.child(kui::pro_check_draw(ui, node_chk_eid(base, nid), true, 11.5, false, p.green));
    } else if st == TreeStatus.Waiting {
        pill = pill.child(kui::pro_icon(ui, kui::ProIcon.Clock, 11.0, fg_c).flex_none());
    } else if st == TreeStatus.Failed {
        pill = pill.child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 11.0, fg_c).flex_none());
    }
    pill.child(kui::pro_swap_label(ui, node_status_eid(base, nid), tree_status_label(ui, st), 11.0, fg_c, true))
}

fn build_node_card(
    ui: kui_ui::Ui&,
    base: u64,
    nodes: const TreeAgentNode[:],
    collapsed: const u8[..48][:],
    idx: i64,
    full_width: bool,
    dimmed: bool,
    is_sel: bool,
    custom_data: bool,
    live_secs: i64,
    elapsed_ms: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let node = nodes[idx];
    let nid: const u8[:] = node.id;
    let has_children = direct_child_count(nodes, idx) > 0;
    let is_folded = id_list_contains(collapsed, nid);
    let desc_count = descendant_count(nodes, idx);
    let branch_total = rollup_cost_at(nodes, idx);
    let own_spend = sanitize_cost(node.cost);
    let elapsed = if node.status == TreeStatus.Running {
        node.elapsed_secs + live_secs
    } else {
        node.elapsed_secs
    };

    let target_op: f32 = if dimmed {
        0.32
    } else if tree_status_is_muted(node.status) {
        0.60
    } else {
        1.0
    };
    let card_op = kui_ui::clamp01(kui::pro_spring_f32(ui, node_op_eid(base, nid), target_op, 0.22));

    let disp_name: const u8[:] = if custom_data { node.name } else { tr_tree_name(ui, nid, node.name) };
    let disp_task: const u8[:] = if custom_data { node.task } else { tr_tree_task(ui, node.task) };

    let avatar_ink = if node.status == TreeStatus.Waiting {
        p.amber
    } else if node.status == TreeStatus.Failed {
        p.red
    } else {
        p.blue
    };
    let avatar_el = kui::agent_avatar(
        ui,
        tree_avatar_seed(node.model, node.name, nid),
        22.0,
        avatar_ink,
        node.status == TreeStatus.Running,
    );
    let status_pill = build_tree_status_pill(ui, base, nid, node.status, elapsed_ms, p, rm);

    var name_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .child(
            kui_ui::text_el(ui, disp_name)
                .text_size(13.0)
                .line_height(16.0)
                .font_medium()
                .text_color(p.strong)
                .truncate()
        );
    if node.model.len > 0 {
        name_col = name_col.child(
            kui_ui::text_el(ui, node.model)
                .text_size(11.0)
                .line_height(14.0)
                .text_color(p.muted)
                .truncate()
        );
    }

    var task_row = kui_ui::div(ui)
        .w_full()
        .min_h(32.0)
        .flex_row()
        .items_start()
        .gap(6.0)
        .min_w_0();
    if node.tools.len > 0 {
        task_row = task_row.child(build_tools_strip(ui, node.tools));
    }
    task_row = task_row.child(
        kui_ui::text_el(ui, disp_task)
            .flex_1()
            .min_w_0()
            .text_size(12.0)
            .line_height(16.0)
            .text_color(p.text)
    );

    var cost_row = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(3.0)
        .child(build_rolling_text(ui, node_cost_eid(base, nid), branch_total, 2, "$", "", 11.0, true, p.ink));
    if has_children {
        cost_row = cost_row.child(
            kui_ui::text_el(ui, str("(", format_usd(own_spend), ")"))
                .text_size(10.5)
                .text_color(p.faint)
                .whitespace_nowrap()
        );
    }
    cost_row = cost_row.child(
        kui_ui::text_el(ui, str("· ", format_elapsed(elapsed)))
            .text_size(11.0)
            .text_color(p.muted)
            .truncate()
    );

    var foot_row = kui_ui::div(ui)
        .w_full()
        .h(20.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(4.0)
        .child(cost_row);

    if has_children {
        let fold_aria = if is_folded {
            buf128(str(kui::tr(ui, "Show", "展开"), " ", desc_count, " ", disp_name))
        } else {
            buf128(str(kui::tr(ui, "Fold sub-agents of", "折叠子智能体："), " ", disp_name))
        };
        let fold_btn = kui_ui::div(ui)
            .id_u64(node_fold_btn_eid(base, nid))
            .role(kgpui::Role.Button)
            .aria_label(fold_aria)
            .expanded(!is_folded)
            .tab_index(0)
            .h(20.0)
            .pl(6.0)
            .pr(4.0)
            .rounded(5.0)
            .bg(if is_folded { p.chip } else { kgpui::transparent_black() })
            .hover_bg(p.chip_hover)
            .focus_ring(p.focus)
            .cursor_pointer()
            .flex_none()
            .flex_row()
            .items_center()
            .gap(2.0)
            .child(
                kui_ui::text_el(ui, str(desc_count))
                    .text_size(11.0)
                    .font_medium()
                    .text_color(p.muted)
                    .whitespace_nowrap()
            )
            .child(kui::pro_icon(
                ui,
                if is_folded { kui::ProIcon.ChevronRight } else { kui::ProIcon.ChevronDown },
                12.0,
                p.muted,
            ).flex_none());
        foot_row = foot_row.child(fold_btn);
    }

    let card_inner = kui_ui::div(ui)
        .w_full()
        .relative()
        .p(10.0)
        .pb(8.0)
        .flex_col()
        .gap(6.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .min_w_0()
                .child(avatar_el)
                .child(name_col)
                .child(status_pill)
        )
        .child(task_row)
        .child(foot_row);

    let aria_card = buf128(str(disp_name, ": ", tree_status_label(ui, node.status)));
    var card = build_tactile_box(
        ui,
        node_card_eid(base, nid),
        kgpui::Role.TreeItem,
        aria_card,
        8.0,
        p.card,
        kui::pro_mix_color(p.card, p.hover, 0.72),
        p.line,
        p.line_strong,
        is_sel,
        true,
        card_inner,
        p,
        rm,
    )
    .shadow(pro_card_shadow_token(p.dark))
    .opacity(card_op);

    if full_width {
        card = card.w_full();
    } else {
        card = card.w(220.0).flex_none();
    }

    if has_children && is_folded {
        var sub_cost: f64 = 0.0;
        var sub_run: i64 = 0;
        var sub_wait: i64 = 0;
        var ni: i64 = 0;
        while ni < nodes.len {
            if ni != idx && is_descendant_of(nodes, idx, ni) {
                sub_cost += sanitize_cost(nodes[ni].cost);
                if nodes[ni].status == TreeStatus.Running { sub_run += 1; }
                if nodes[ni].status == TreeStatus.Waiting { sub_wait += 1; }
            }
            ni += 1;
        }
        var sum_txt: u8[..80] = [];
        if sub_wait > 0 {
            sum_txt.append(str(
                desc_count, " ", kui::tr(ui, "folded", "个已折叠"),
                " · ", sub_wait, " ", kui::tr(ui, "needs you", "待确认"),
            ));
        } else if sub_run > 0 {
            sum_txt.append(str(
                desc_count, " ", kui::tr(ui, "folded", "个已折叠"),
                " · ", sub_run, " ", kui::tr(ui, "running", "运行中"),
            ));
        } else {
            sum_txt.append(str(desc_count, " ", kui::tr(ui, "sub-agents folded", "个子智能体已折叠")));
        }

        let summary_inner = kui_ui::div(ui)
            .w_full()
            .h(26.0)
            .px_pad(9.0)
            .flex_row()
            .items_center()
            .justify_between()
            .gap(6.0)
            .child(
                kui_ui::text_el(ui, sum_txt)
                    .flex_1()
                    .min_w_0()
                    .text_size(11.0)
                    .text_color(p.muted)
                    .truncate()
            )
            .child(build_rolling_text(
                ui,
                node_folded_cost_eid(base, nid),
                sub_cost,
                2,
                "$",
                "",
                11.0,
                true,
                p.ink,
            ));

        var summary_line = build_tactile_box(
            ui,
            node_folded_line_eid(base, nid),
            kgpui::Role.Button,
            kui::tr(ui, "Unfold branch", "展开已折叠分支"),
            6.0,
            p.chip,
            p.chip_hover,
            p.line,
            p.line_strong,
            false,
            true,
            summary_inner,
            p,
            rm,
        )
        .opacity(card_op);

        var wrap = kui_ui::div(ui).flex_col().gap(5.0);
        if full_width {
            summary_line = summary_line.w_full();
            wrap = wrap.w_full();
        } else {
            summary_line = summary_line.w(220.0).flex_none();
            wrap = wrap.w(220.0).flex_none();
        }
        return wrap.child(card).child(summary_line);
    }

    card
}

recursive fn max_visible_subdepth(
    nodes: const TreeAgentNode[:],
    collapsed: const u8[..48][:],
    parent_idx: i64,
    depth: i64,
) -> i64 {
    if depth > 12 { return 0; }
    if id_list_contains(collapsed, nodes[parent_idx].id) { return 0; }
    var best: i64 = 0;
    var ni: i64 = 0;
    while ni < nodes.len {
        if nodes[ni].parent_idx == parent_idx {
            let d = 1 + max_visible_subdepth(nodes, collapsed, ni, depth + 1);
            if d > best { best = d; }
        }
        ni += 1;
    }
    best
}

recursive fn build_sub_children_fold(
    ui: kui_ui::Ui&,
    base: u64,
    nodes: const TreeAgentNode[:],
    collapsed: const u8[..48][:],
    parent_idx: i64,
    wide: bool,
    focus_idx: i64,
    selected_idx: i64,
    custom_data: bool,
    live_secs: i64,
    elapsed_ms: f32,
    depth: i64,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El, bool {
    if depth > 12 || direct_child_count(nodes, parent_idx) == 0 {
        return kui_ui::div(ui), false;
    }
    let pid: const u8[:] = nodes[parent_idx].id;
    let is_folded = id_list_contains(collapsed, pid);
    let open = !is_folded;
    let fold_amt = kui::pro_phase(ui, sub_fold_phase_eid(base, pid), open, 0.24, 0.24);
    if !open && fold_amt <= 0.002 {
        return kui_ui::div(ui), false;
    }

    let indent: f32 = if depth <= 2 { 30.0 } else if wide { 24.0 } else { 20.0 };
    var kids_col = kui_ui::div(ui).pl(indent).pt(12.0).flex_col().gap(12.0);
    if !wide { kids_col = kids_col.w_full(); }

    var ni: i64 = 0;
    while ni < nodes.len {
        if nodes[ni].parent_idx == parent_idx {
            let dimmed = !is_in_focus_chain(nodes, focus_idx, ni);
            let card = build_node_card(
                ui, base, nodes, collapsed, ni, !wide, dimmed,
                selected_idx == ni, custom_data, live_secs, elapsed_ms, p, rm,
            );
            let sub_el, has_sub = build_sub_children_fold(
                ui, base, nodes, collapsed, ni, wide, focus_idx,
                selected_idx, custom_data, live_secs, elapsed_ms, depth + 1, p, rm,
            );
            if has_sub {
                var branch_wrap = kui_ui::div(ui).flex_col().child(card).child(sub_el);
                if !wide { branch_wrap = branch_wrap.w_full(); }
                kids_col = kids_col.child(branch_wrap);
            } else {
                kids_col = kids_col.child(card);
            }
        }
        ni += 1;
    }

    let folded = kui::pro_fold(ui, sub_fold_box_eid(base, pid), fold_amt, 220.0, kids_col);
    return folded, true;
}

fn build_l1_columns(
    ui: kui_ui::Ui&,
    base: u64,
    nodes: const TreeAgentNode[:],
    collapsed: const u8[..48][:],
    l1_indices: const i64[:],
    wide: bool,
    focus_idx: i64,
    selected_idx: i64,
    custom_data: bool,
    live_secs: i64,
    elapsed_ms: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    var row = kui_ui::div(ui).w_full();
    if wide {
        row = row.mt(38.0).flex_row().items_start().justify_center().gap(10.0);
    } else {
        row = row.mt(12.0).pl(28.0).flex_col().gap(12.0);
    }

    var idx: i64 = 0;
    while idx < l1_indices.len {
        let l1_i = l1_indices[idx];
        let dimmed = !is_in_focus_chain(nodes, focus_idx, l1_i);
        let l1_card = build_node_card(
            ui, base, nodes, collapsed, l1_i, !wide, dimmed,
            selected_idx == l1_i, custom_data, live_secs, elapsed_ms, p, rm,
        );
        let sub_el, has_sub = build_sub_children_fold(
            ui, base, nodes, collapsed, l1_i, wide, focus_idx,
            selected_idx, custom_data, live_secs, elapsed_ms, 2, p, rm,
        );
        let sub_d = max_visible_subdepth(nodes, collapsed, l1_i, 0);
        let col_w: f32 = if sub_d <= 0 {
            220.0
        } else {
            250.0 + (sub_d - 1) * 24.0
        };

        var col = kui_ui::div(ui).flex_col().child(l1_card);
        if wide {
            col = col.w(col_w).flex_none();
        } else {
            col = col.w_full();
        }
        if has_sub {
            col = col.child(sub_el);
        }
        row = row.child(col);
        idx += 1;
    }
    row
}

recursive fn collect_visible_edges(
    ui: kui_ui::Ui&,
    base: u64,
    nodes: const TreeAgentNode[:],
    collapsed: const u8[..48][:],
    parent_idx: i64,
    wide: bool,
    focus_idx: i64,
    edges_out: EdgeSpec[>..]&,
    depth: i64,
) {
    if depth > 12 || parent_idx < 0 || parent_idx >= nodes.len { return; }
    if id_list_contains(collapsed, nodes[parent_idx].id) { return; }
    var ni: i64 = 0;
    while ni < nodes.len {
        if nodes[ni].parent_idx == parent_idx {
            let in_chain = is_in_focus_chain(nodes, focus_idx, parent_idx)
                && is_in_focus_chain(nodes, focus_idx, ni);
            let is_spot = focus_idx >= 0 && in_chain;
            let vis = kui_ui::clamp01(kui::pro_spring_f32(
                ui,
                edge_vis_eid(base, nodes[parent_idx].id, nodes[ni].id),
                if in_chain { 1.0 } else { 0.22 },
                0.22,
            ));
            let spot = kui_ui::clamp01(kui::pro_spring_f32(
                ui,
                edge_spot_eid(base, nodes[parent_idx].id, nodes[ni].id),
                if is_spot { 1.0 } else { 0.0 },
                0.22,
            ));
            edges_out.push(EdgeSpec {
                from_idx: parent_idx,
                to_idx: ni,
                s_bend: parent_idx == 0 && wide,
                muted: tree_status_is_muted(nodes[ni].status),
                vis: vis,
                spot: spot,
            });
            collect_visible_edges(ui, base, nodes, collapsed, ni, wide, focus_idx, edges_out, depth + 1);
        }
        ni += 1;
    }
}

recursive fn collect_visible_preorder(
    nodes: const TreeAgentNode[:],
    collapsed: const u8[..48][:],
    parent_idx: i64,
    out: i64[>..]&,
    depth: i64,
) {
    if depth > 12 || parent_idx < 0 || parent_idx >= nodes.len { return; }
    if id_list_contains(collapsed, nodes[parent_idx].id) { return; }
    var ni: i64 = 0;
    while ni < nodes.len {
        if nodes[ni].parent_idx == parent_idx {
            out.push(ni);
            collect_visible_preorder(nodes, collapsed, ni, out, depth + 1);
        }
        ni += 1;
    }
}

fn build_header_popover(
    ui: kui_ui::Ui&,
    base: u64,
    nodes: const TreeAgentNode[:],
    item_indices: const i64[:],
    kind: HeaderFilterPopover,
    custom_data: bool,
    container_w: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    var pop = kui_ui::div(ui)
        .id_u64(hdr_pop_eid(base))
        .role(kgpui::Role.Dialog)
        .aria_label(if kind == HeaderFilterPopover.Waiting {
            kui::tr(ui, "Needs you", "待确认")
        } else {
            kui::tr(ui, "Failed", "失败")
        })
        .w(308.0)
        .max_w(max(220.0, container_w - 24.0))
        .p(8.0)
        .rounded(10.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(8.0);

    var ii: i64 = 0;
    while ii < item_indices.len {
        let item = nodes[item_indices[ii]];
        let nid: const u8[:] = item.id;
        let disp_name: const u8[:] = if custom_data { item.name } else { tr_tree_name(ui, nid, item.name) };
        let detail: const u8[:] = if item.has_ask && item.ask.len > 0 {
            if custom_data { item.ask } else { tr_tree_ask(ui, item.ask) }
        } else if item.has_error && item.error.len > 0 {
            item.error
        } else {
            if custom_data { item.task } else { tr_tree_task(ui, item.task) }
        };

        let actions = if kind == HeaderFilterPopover.Waiting {
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_end()
                .gap(6.0)
                .child(build_pro_action_btn(
                    ui,
                    hpop_rej_eid(base, nid),
                    kui::tr(ui, "Reject", "拒绝"),
                    false,
                    kui::ProIcon.Close,
                    kui::ProBtnStyle.Secondary,
                    p,
                    rm,
                ))
                .child(build_pro_action_btn(
                    ui,
                    hpop_app_eid(base, nid),
                    kui::tr(ui, "Approve", "批准"),
                    true,
                    kui::ProIcon.Check,
                    kui::ProBtnStyle.Primary,
                    p,
                    rm,
                ))
        } else {
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_end()
                .gap(6.0)
                .child(build_pro_action_btn(
                    ui,
                    hpop_dis_eid(base, nid),
                    kui::tr(ui, "Dismiss", "忽略"),
                    false,
                    kui::ProIcon.Close,
                    kui::ProBtnStyle.Secondary,
                    p,
                    rm,
                ))
                .child(build_pro_action_btn(
                    ui,
                    hpop_ret_eid(base, nid),
                    kui::tr(ui, "Retry", "重试"),
                    true,
                    kui::ProIcon.Refresh,
                    kui::ProBtnStyle.Primary,
                    p,
                    rm,
                ))
        };

        pop = pop.child(
            kui_ui::div(ui)
                .w_full()
                .p(6.0)
                .rounded(7.0)
                .bg(p.subtle)
                .flex_col()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, disp_name)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.strong)
                )
                .child(
                    kui_ui::text_el(ui, detail)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.text)
                )
                .child(actions)
        );
        ii += 1;
    }
    pop
}

fn build_stat_col_el(ui: kui_ui::Ui&, label: const u8[:], value_el: kui_ui::El, p: kui::ProPalette) -> kui_ui::El {
    kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, label)
                .text_size(11.0)
                .text_color(p.muted)
                .whitespace_nowrap()
        )
        .child(value_el)
}

fn build_node_modal(
    ui: kui_ui::Ui&,
    base: u64,
    nodes: const TreeAgentNode[:],
    collapsed: const u8[..48][:],
    idx: i64,
    is_open: bool,
    custom_data: bool,
    live_secs: i64,
    container_w: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El, bool {
    let amt = kui::pro_phase(ui, tmodal_pres_eid(base), is_open, 0.20, 0.16);
    if !is_open && amt <= 0.003 {
        return kui_ui::div(ui), false;
    }

    let node = nodes[idx];
    let nid: const u8[:] = node.id;
    let disp_name: const u8[:] = if custom_data { node.name } else { tr_tree_name(ui, nid, node.name) };
    let disp_task: const u8[:] = if custom_data { node.task } else { tr_tree_task(ui, node.task) };
    let branch_total = rollup_cost_at(nodes, idx);
    let desc_count = descendant_count(nodes, idx);
    let elapsed = if node.status == TreeStatus.Running {
        node.elapsed_secs + live_secs
    } else {
        node.elapsed_secs
    };

    let close_btn = build_tactile_box(
        ui,
        tmodal_close_eid(base),
        kgpui::Role.Button,
        kui::tr(ui, "Close details", "关闭详情"),
        6.0,
        kgpui::transparent_black(),
        p.hover,
        kgpui::transparent_black(),
        kgpui::transparent_black(),
        false,
        false,
        kui_ui::div(ui)
            .size(24.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_icon(ui, kui::ProIcon.Close, 13.0, p.muted)),
        p,
        rm,
    )
    .size(24.0)
    .flex_none();

    var name_col = kui_ui::div(ui)
        .flex_col()
        .min_w_0()
        .flex_1()
        .child(
            kui_ui::text_el(ui, disp_name)
                .text_size(13.5)
                .font_medium()
                .text_color(p.strong)
                .truncate()
        );
    if node.model.len > 0 {
        name_col = name_col.child(
            kui_ui::text_el(ui, node.model)
                .text_size(11.5)
                .text_color(p.muted)
                .truncate()
        );
    }

    let dialog_w = min(330.0, max(240.0, container_w - 32.0));
    var dialog = kui_ui::div(ui)
        .id_u64(tmodal_dialog_eid(base))
        .role(kgpui::Role.Dialog)
        .aria_label(disp_name)
        .w(dialog_w)
        .max_w(dialog_w)
        .rounded(10.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .p(12.0)
        .flex_col()
        .gap(10.0)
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
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(kui::agent_avatar(ui, tree_avatar_seed(node.model, node.name, nid), 24.0, p.blue, false))
                        .child(name_col)
                )
                .child(close_btn)
        )
        .child(
            kui_ui::text_el(ui, disp_task)
                .text_size(12.5)
                .line_height(18.0)
                .text_color(p.text)
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .py_pad(8.0)
                .border_t_1()
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(build_stat_col_el(
                    ui,
                    kui::tr(ui, "Own cost", "自身花费"),
                    build_rolling_text(ui, tmodal_own_eid(base, nid), node.cost, 2, "$", "", 12.5, true, p.ink),
                    p,
                ))
                .child(build_stat_col_el(
                    ui,
                    kui::tr(ui, "Branch total", "分支总计"),
                    build_rolling_text(ui, tmodal_br_eid(base, nid), branch_total, 2, "$", "", 12.5, true, p.ink),
                    p,
                ))
                .child(build_stat_col_el(
                    ui,
                    kui::tr(ui, "Elapsed", "耗时"),
                    kui_ui::text_el(ui, format_elapsed(elapsed))
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .truncate(),
                    p,
                ))
        );

    if desc_count > 0 {
        let folded = id_list_contains(collapsed, nid);
        dialog = dialog.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, str(desc_count, " ", kui::tr(ui, "sub-agents in branch", "个分支子智能体")))
                        .text_size(12.0)
                        .text_color(p.muted)
                )
                .child(build_pro_action_btn(
                    ui,
                    tmodal_fold_eid(base),
                    if folded { kui::tr(ui, "Unfold branch", "展开分支") } else { kui::tr(ui, "Fold branch", "折叠分支") },
                    false,
                    kui::ProIcon.ChevronDown,
                    kui::ProBtnStyle.Secondary,
                    p,
                    rm,
                ))
        );
    }

    if node.status == TreeStatus.Waiting && node.has_ask && node.ask.len > 0 {
        let ask_txt: const u8[:] = if custom_data { node.ask } else { tr_tree_ask(ui, node.ask) };
        dialog = dialog
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .p(8.0)
                    .rounded(7.0)
                    .bg(p.amber_soft)
                    .child(
                        kui_ui::text_el(ui, ask_txt)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(p.amber_ink)
                    )
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .justify_end()
                    .gap(6.0)
                    .child(build_pro_action_btn(
                        ui,
                        tmodal_rej_eid(base),
                        kui::tr(ui, "Reject", "拒绝"),
                        false,
                        kui::ProIcon.Close,
                        kui::ProBtnStyle.Secondary,
                        p,
                        rm,
                    ))
                    .child(build_pro_action_btn(
                        ui,
                        tmodal_app_eid(base),
                        kui::tr(ui, "Approve", "批准"),
                        true,
                        kui::ProIcon.Check,
                        kui::ProBtnStyle.Primary,
                        p,
                        rm,
                    ))
            );
    }

    if node.status == TreeStatus.Failed && node.has_error && node.error.len > 0 {
        dialog = dialog
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .p(8.0)
                    .rounded(7.0)
                    .bg(p.red_soft)
                    .child(
                        kui_ui::text_el(ui, node.error)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(p.red_ink)
                    )
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .justify_end()
                    .gap(6.0)
                    .child(build_pro_action_btn(
                        ui,
                        tmodal_dis_eid(base),
                        kui::tr(ui, "Dismiss", "忽略"),
                        false,
                        kui::ProIcon.Close,
                        kui::ProBtnStyle.Secondary,
                        p,
                        rm,
                    ))
                    .child(build_pro_action_btn(
                        ui,
                        tmodal_ret_eid(base),
                        kui::tr(ui, "Retry", "重试"),
                        true,
                        kui::ProIcon.Refresh,
                        kui::ProBtnStyle.Primary,
                        p,
                        rm,
                    ))
            );
    }

    let vtx_key = kui_ui::eid_hash(nid) as i64;
    let vtx = kui::pro_view_transition(ui, tmodal_vtx_eid(base), vtx_key, dialog);
    let scrim_a: f32 = (if p.dark { 0.48 } else { 0.22 }) * amt;
    let scrim = kui_ui::div(ui)
        .id_u64(tmodal_scrim_eid(base))
        .absolute()
        .inset_0()
        .overlay()
        .bg(kgpui::hsla(0.0, 0.0, 0.0, scrim_a))
        .flex_row()
        .items_center()
        .justify_center()
        .p(16.0)
        .child(
            kui_ui::div(ui)
                .w(dialog_w)
                .relative()
                .top(8.0 * (1.0 - amt))
                .opacity(amt)
                .child(vtx)
        );
    return scrim, true;
}

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    elapsed_ms: f32,
    container_w: f32,
    rm: bool,
) -> kui_ui::El {
    let raw = elapsed_ms / 1200.0;
    let phase: f32 = if rm { 0.3 } else { raw - floor(raw) };
    if !rm { ui.request_animation_frame(); }
    let card_w = min(220.0, max(160.0, container_w - 32.0));

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(kui::tr(ui, "Loading agent tree", "正在加载智能体层级树"))
        .busy(true)
        .w_full()
        .p(16.0)
        .flex_col()
        .gap(20.0)
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .flex_row()
                .flex_wrap()
                .justify_between()
                .gap(8.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(140.0, card_w), 18.0, 5.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(190.0, card_w), 16.0, 5.0, phase))
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_center()
                .child(kui::pro_skeleton_bar_shimmer(ui, card_w, 108.0, 8.0, phase))
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .justify_center()
                .gap(12.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, card_w, 108.0, 8.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, card_w, 108.0, 8.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, card_w, 108.0, 8.0, phase))
        )
}

fn build_empty_view(ui: kui_ui::Ui&, base: u64) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(kui::tr(ui, "No agent run active", "暂无运行中的智能体树"))
        .w_full()
        .child(
            kui_ui::div(ui)
                .id_u64(empty_eid(base))
                .w_full()
                .child(kui::pro_empty_state(
                    ui,
                    kui::ProIcon.GitBranch,
                    kui::tr(ui, "No agent run active", "暂无运行中的智能体树"),
                    kui::tr(
                        ui,
                        "Start an orchestrator run to trace delegated sub-agents and rolled-up branch costs.",
                        "启动主控编排任务后，即可按分支追踪子智能体耗时与汇总花费。",
                    ),
                ))
        )
}

// --- Pre-Render Interaction & Keyboard Dispatch (Zero 1-Frame Lag) ---

fn pt_in_bounds(b: kui_ui::Bounds, x: f32, y: f32) -> bool {
    b.size.width > 0.5
        && b.size.height > 0.5
        && x >= b.origin.x
        && x <= b.origin.x + b.size.width
        && y >= b.origin.y
        && y <= b.origin.y + b.size.height
}

fn handle_pre_render_events(t: AgentTree&, ui: kui_ui::Ui&, base: u64) {
    if t.loading || is_empty(t) { return; }

    // 1. Node inspection modal active
    if t.has_selected {
        let sel_copy = t.selected_id;
        if ui.was_clicked(tmodal_close_eid(base)) || ui.was_clicked(tmodal_scrim_eid(base)) {
            t.has_selected = false;
            t.selected_id.resize(0);
            ui.set_focus(base, false);
            return;
        }
        if ui.was_clicked(tmodal_fold_eid(base)) {
            toggle_branch(t, sel_copy);
            return;
        }
        if ui.was_clicked(tmodal_app_eid(base)) {
            resolve_agent(t, sel_copy, TreeResolveAction.Approve, ui);
            ui.set_focus(base, false);
            return;
        }
        if ui.was_clicked(tmodal_rej_eid(base)) {
            resolve_agent(t, sel_copy, TreeResolveAction.Reject, ui);
            ui.set_focus(base, false);
            return;
        }
        if ui.was_clicked(tmodal_ret_eid(base)) {
            resolve_agent(t, sel_copy, TreeResolveAction.Retry, ui);
            ui.set_focus(base, false);
            return;
        }
        if ui.was_clicked(tmodal_dis_eid(base)) {
            resolve_agent(t, sel_copy, TreeResolveAction.Dismiss, ui);
            ui.set_focus(base, false);
            return;
        }

        // Keyboard while modal open
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let kn = ui.event_key_name(ev);
                if key_is_escape(kn) {
                    t.has_selected = false;
                    t.selected_id.resize(0);
                    ui.set_focus(base, true);
                    return;
                } else if key_is_return(kn) || key_is_space(kn) {
                    if ui.is_focused(tmodal_close_eid(base)) {
                        t.has_selected = false;
                        t.selected_id.resize(0);
                        ui.set_focus(base, true);
                        return;
                    } else if ui.is_focused(tmodal_fold_eid(base)) {
                        toggle_branch(t, sel_copy);
                        return;
                    } else if ui.is_focused(tmodal_app_eid(base)) {
                        resolve_agent(t, sel_copy, TreeResolveAction.Approve, ui);
                        ui.set_focus(base, true);
                        return;
                    } else if ui.is_focused(tmodal_rej_eid(base)) {
                        resolve_agent(t, sel_copy, TreeResolveAction.Reject, ui);
                        ui.set_focus(base, true);
                        return;
                    } else if ui.is_focused(tmodal_ret_eid(base)) {
                        resolve_agent(t, sel_copy, TreeResolveAction.Retry, ui);
                        ui.set_focus(base, true);
                        return;
                    } else if ui.is_focused(tmodal_dis_eid(base)) {
                        resolve_agent(t, sel_copy, TreeResolveAction.Dismiss, ui);
                        ui.set_focus(base, true);
                        return;
                    }
                }
            }
            ei += 1;
        }
        // Blank dialog clicks are intentionally ignored (stop propagation).
        return;
    }

    // 2. Modal closed: header buttons, popover items, fold/unfold controls, and cards
    var click_consumed = false;

    if ui.was_clicked(step_spend_btn_eid(base)) {
        add_step_spend(t);
        click_consumed = true;
    } else if ui.was_clicked(hdr_wait_btn_eid(base)) {
        if t.header_pop == HeaderFilterPopover.Waiting {
            t.header_pop = HeaderFilterPopover.None;
        } else {
            t.header_pop = HeaderFilterPopover.Waiting;
            t.last_header_pop = HeaderFilterPopover.Waiting;
        }
        click_consumed = true;
    } else if ui.was_clicked(hdr_fail_btn_eid(base)) {
        if t.header_pop == HeaderFilterPopover.Failed {
            t.header_pop = HeaderFilterPopover.None;
        } else {
            t.header_pop = HeaderFilterPopover.Failed;
            t.last_header_pop = HeaderFilterPopover.Failed;
        }
        click_consumed = true;
    }

    // Header filter popover item buttons (arbitrary Waiting / Failed nodes)
    if !click_consumed && t.header_pop != HeaderFilterPopover.None {
        var pi: i64 = 0;
        while pi < t.nodes.len {
            let nid = t.nodes[pi].id;
            if t.header_pop == HeaderFilterPopover.Waiting && t.nodes[pi].status == TreeStatus.Waiting {
                if ui.was_clicked(hpop_app_eid(base, nid)) {
                    resolve_agent(t, nid, TreeResolveAction.Approve, ui);
                    click_consumed = true;
                    break;
                } else if ui.was_clicked(hpop_rej_eid(base, nid)) {
                    resolve_agent(t, nid, TreeResolveAction.Reject, ui);
                    click_consumed = true;
                    break;
                }
            } else if t.header_pop == HeaderFilterPopover.Failed && t.nodes[pi].status == TreeStatus.Failed {
                if ui.was_clicked(hpop_ret_eid(base, nid)) {
                    resolve_agent(t, nid, TreeResolveAction.Retry, ui);
                    click_consumed = true;
                    break;
                } else if ui.was_clicked(hpop_dis_eid(base, nid)) {
                    resolve_agent(t, nid, TreeResolveAction.Dismiss, ui);
                    click_consumed = true;
                    break;
                }
            }
            pi += 1;
        }
    }

    // Fold buttons & folded summary lines first (stop propagation so card doesn't open modal)
    if !click_consumed {
        var fi: i64 = 0;
        while fi < t.nodes.len {
            let nid = t.nodes[fi].id;
            if ui.was_clicked(node_fold_btn_eid(base, nid)) || ui.was_clicked(node_folded_line_eid(base, nid)) {
                toggle_branch(t, nid);
                click_consumed = true;
                break;
            }
            fi += 1;
        }
    }

    // Agent card clicks
    if !click_consumed {
        var ci: i64 = 0;
        while ci < t.nodes.len {
            let nid = t.nodes[ci].id;
            if ui.was_clicked(node_card_eid(base, nid)) {
                t.header_pop = HeaderFilterPopover.None;
                t.has_selected = true;
                t.selected_id = nid;
                t.has_last_selected = true;
                t.last_selected_id = nid;
                push_event(t, AgentTreeEvent.Selected { agent_id: nid });
                click_consumed = true;
                break;
            }
            ci += 1;
        }
    }

    // Click-outside close for header filter popover
    if !click_consumed && t.header_pop != HeaderFilterPopover.None {
        var outside_click = false;
        if ui.clicked_eid != 0 {
            if ui.clicked_eid != hdr_pop_eid(base)
                && ui.clicked_eid != hdr_wait_btn_eid(base)
                && ui.clicked_eid != hdr_fail_btn_eid(base)
            {
                outside_click = true;
            }
        } else {
            let pop_b = ui.bounds_of(hdr_pop_eid(base));
            let wb = ui.bounds_of(hdr_wait_btn_eid(base));
            let fb = ui.bounds_of(hdr_fail_btn_eid(base));
            if pop_b.size.width > 0.5 {
                var mi: i64 = 0;
                while mi < ui.events.len {
                    let mev = ui.events[mi];
                    if mev.kind == kui_ui::UiEventKind.MouseDown {
                        if !pt_in_bounds(pop_b, mev.x, mev.y)
                            && !pt_in_bounds(wb, mev.x, mev.y)
                            && !pt_in_bounds(fb, mev.x, mev.y)
                        {
                            outside_click = true;
                            break;
                        }
                    }
                    mi += 1;
                }
            }
        }
        if outside_click {
            t.header_pop = HeaderFilterPopover.None;
        }
    }

    // 3. Keyboard navigation & activation (Escape, Return, Space, Arrows, Home, End)
    var order: i64[>..] = [];
    if t.nodes.len > 0 {
        order.push(0);
        collect_visible_preorder(t.nodes, t.collapsed, 0, order, 0);
    }
    if order.len == 0 { return; }

    var oi: i64 = 0;
    while oi < order.len {
        let nid = t.nodes[order[oi]].id;
        if ui.is_focused(node_card_eid(base, nid)) {
            t.focused_card_idx = oi;
            break;
        }
        oi += 1;
    }

    var ki: i64 = 0;
    while ki < ui.events.len {
        let ev = ui.events[ki];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if key_is_escape(kn) {
                t.header_pop = HeaderFilterPopover.None;
                t.has_selected = false;
                t.selected_id.resize(0);
                ui.set_focus(base, true);
            } else if key_is_right(kn) || key_is_down(kn) {
                t.focused_card_idx = (t.focused_card_idx + 1) % order.len;
                let nid = t.nodes[order[t.focused_card_idx]].id;
                ui.set_focus(node_card_eid(base, nid), true);
            } else if key_is_left(kn) || key_is_up(kn) {
                t.focused_card_idx = if t.focused_card_idx <= 0 { order.len - 1 } else { t.focused_card_idx - 1 };
                let nid = t.nodes[order[t.focused_card_idx]].id;
                ui.set_focus(node_card_eid(base, nid), true);
            } else if key_is_home(kn) {
                t.focused_card_idx = 0;
                let nid = t.nodes[order[0]].id;
                ui.set_focus(node_card_eid(base, nid), true);
            } else if key_is_end(kn) {
                t.focused_card_idx = order.len - 1;
                let nid = t.nodes[order[t.focused_card_idx]].id;
                ui.set_focus(node_card_eid(base, nid), true);
            } else if !click_consumed && (key_is_return(kn) || key_is_space(kn)) {
                var handled = false;
                if ui.is_focused(step_spend_btn_eid(base)) {
                    add_step_spend(t);
                    handled = true;
                } else if ui.is_focused(hdr_wait_btn_eid(base)) {
                    if t.header_pop == HeaderFilterPopover.Waiting {
                        t.header_pop = HeaderFilterPopover.None;
                    } else {
                        t.header_pop = HeaderFilterPopover.Waiting;
                        t.last_header_pop = HeaderFilterPopover.Waiting;
                    }
                    handled = true;
                } else if ui.is_focused(hdr_fail_btn_eid(base)) {
                    if t.header_pop == HeaderFilterPopover.Failed {
                        t.header_pop = HeaderFilterPopover.None;
                    } else {
                        t.header_pop = HeaderFilterPopover.Failed;
                        t.last_header_pop = HeaderFilterPopover.Failed;
                    }
                    handled = true;
                }
                if !handled {
                    var nfi: i64 = 0;
                    while nfi < t.nodes.len {
                        let nid = t.nodes[nfi].id;
                        if ui.is_focused(node_fold_btn_eid(base, nid)) || ui.is_focused(node_folded_line_eid(base, nid)) {
                            toggle_branch(t, nid);
                            handled = true;
                            break;
                        }
                        if t.header_pop == HeaderFilterPopover.Waiting && t.nodes[nfi].status == TreeStatus.Waiting {
                            if ui.is_focused(hpop_app_eid(base, nid)) {
                                resolve_agent(t, nid, TreeResolveAction.Approve, ui);
                                handled = true;
                                break;
                            } else if ui.is_focused(hpop_rej_eid(base, nid)) {
                                resolve_agent(t, nid, TreeResolveAction.Reject, ui);
                                handled = true;
                                break;
                            }
                        } else if t.header_pop == HeaderFilterPopover.Failed && t.nodes[nfi].status == TreeStatus.Failed {
                            if ui.is_focused(hpop_ret_eid(base, nid)) {
                                resolve_agent(t, nid, TreeResolveAction.Retry, ui);
                                handled = true;
                                break;
                            } else if ui.is_focused(hpop_dis_eid(base, nid)) {
                                resolve_agent(t, nid, TreeResolveAction.Dismiss, ui);
                                handled = true;
                                break;
                            }
                        }
                        nfi += 1;
                    }
                }
                if !handled {
                    let fidx = max(0, min(t.focused_card_idx, order.len - 1));
                    let target_nid = t.nodes[order[fidx]].id;
                    t.header_pop = HeaderFilterPopover.None;
                    t.has_selected = true;
                    t.selected_id = target_nid;
                    t.has_last_selected = true;
                    t.last_selected_id = target_nid;
                    push_event(t, AgentTreeEvent.Selected { agent_id: target_nid });
                }
            }
        }
        ki += 1;
    }
}

fn update_hovered_node(t: AgentTree&, ui: const kui_ui::Ui&, base: u64) {
    var idx: i64 = 0;
    while idx < t.nodes.len {
        let nid = t.nodes[idx].id;
        if ui.is_hovered(node_card_eid(base, nid))
            || ui.is_hovered(node_fold_btn_eid(base, nid))
            || ui.is_hovered(node_folded_line_eid(base, nid))
        {
            t.has_hovered = true;
            t.hovered_id = nid;
            return;
        }
        idx += 1;
    }
    t.has_hovered = false;
    t.hovered_id.resize(0);
}

// --- Main Render Entry Points ---

fn render(t: AgentTree&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let base = kui_ui::eid_hash(id_str(t));
    let rm = kui::disabled_motion() || ui.reduced_motion;

    // Measure responsive container width with immediate viewport-change sync
    let measured = ui.bounds_of(base).size.width;
    if abs(ui.viewport_w - t.last_vp_w) > 0.5 {
        t.last_vp_w = ui.viewport_w;
        t.measured_width = if measured > 20.0 && measured <= ui.viewport_w + 1.0 {
            measured
        } else {
            max(200.0, ui.viewport_w)
        };
    } else if measured > 20.0 {
        t.measured_width = measured;
    } else if t.measured_width <= 20.0 {
        t.measured_width = max(200.0, ui.viewport_w);
    }

    let now_s = kui_ui::now_secs();
    let elapsed_f = max(0.0, now_s - t.boot);
    let live_secs = floor(elapsed_f) as i64;
    let elapsed_ms = (elapsed_f * 1000.0) as f32;
    let container_w = t.measured_width;

    // 1. Loading skeleton state
    if t.loading {
        return build_loading_view(ui, base, elapsed_ms, container_w, rm);
    }

    // 2. Empty state
    if is_empty(t) {
        return build_empty_view(ui, base);
    }

    // 3. Pre-render interaction, keyboard & hover sync (zero 1-frame lag)
    handle_pre_render_events(t, ui, base);
    update_hovered_node(t, ui, base);

    // 4. Tree aggregates
    let total_agents = t.nodes.len;
    var running_count: i64 = 0;
    var waiting_indices: i64[>..] = [];
    var failed_indices: i64[>..] = [];
    var l1_indices: i64[>..] = [];
    var ni: i64 = 0;
    while ni < t.nodes.len {
        if t.nodes[ni].status == TreeStatus.Running { running_count += 1; }
        if t.nodes[ni].status == TreeStatus.Waiting { waiting_indices.push(ni); }
        if t.nodes[ni].status == TreeStatus.Failed { failed_indices.push(ni); }
        if ni > 0 && t.nodes[ni].parent_idx == 0 { l1_indices.push(ni); }
        ni += 1;
    }
    let total_cost_v = rollup_cost_at(t.nodes, 0);

    // Request animation frames while any node is Running (live elapsed timer + spinner) and motion is enabled
    if running_count > 0 && !rm {
        ui.request_animation_frame();
    }

    let wide = container_w >= 680.0 && l1_indices.len <= 3;
    let title_str: const u8[:] = if t.has_title {
        t.title_buf
    } else {
        kui::tr(ui, "Agents", "智能体层级树")
    };

    // 5. Header bar
    var hdr_right = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(10.0)
        .child(build_pro_action_btn(
            ui,
            step_spend_btn_eid(base),
            kui::tr(ui, "+ Step spend", "+ 模拟计费"),
            true,
            kui::ProIcon.Coins,
            kui::ProBtnStyle.Secondary,
            p,
            rm,
        ))
        .child(build_rolling_text(
            ui,
            hdr_tot_agents_eid(base),
            total_agents,
            0,
            "",
            str(" ", kui::tr(ui, "agents", "个智能体")),
            12.0,
            false,
            p.muted,
        ));

    if running_count > 0 {
        hdr_right = hdr_right.child(build_rolling_text(
            ui,
            hdr_run_cnt_eid(base),
            running_count,
            0,
            "",
            str(" ", kui::tr(ui, "running", "运行中")),
            12.0,
            false,
            p.blue,
        ));
    }

    if waiting_indices.len > 0 {
        let active = t.header_pop == HeaderFilterPopover.Waiting;
        let lbl = buf64(str(waiting_indices.len, " ", kui::tr(ui, "needs you", "待确认")));
        let wait_btn = build_tactile_box(
            ui,
            hdr_wait_btn_eid(base),
            kgpui::Role.Button,
            lbl,
            5.0,
            p.amber_soft,
            p.amber.opacity(0.24),
            if active { p.amber } else { kgpui::transparent_black() },
            p.amber.opacity(0.55),
            active,
            false,
            kui_ui::div(ui)
                .h(22.0)
                .px_pad(7.0)
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.amber_ink)
                        .whitespace_nowrap()
                )
                .child(kui::pro_icon(
                    ui,
                    if active { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                    11.0,
                    p.amber_ink,
                ).flex_none()),
            p,
            rm,
        )
        .flex_none()
        .expanded(active);
        hdr_right = hdr_right.child(wait_btn);
    }

    if failed_indices.len > 0 {
        let active = t.header_pop == HeaderFilterPopover.Failed;
        let lbl = buf64(str(failed_indices.len, " ", kui::tr(ui, "failed", "已失败")));
        let fail_btn = build_tactile_box(
            ui,
            hdr_fail_btn_eid(base),
            kgpui::Role.Button,
            lbl,
            5.0,
            p.red_soft,
            p.red.opacity(0.24),
            if active { p.red } else { kgpui::transparent_black() },
            p.red.opacity(0.55),
            active,
            false,
            kui_ui::div(ui)
                .h(22.0)
                .px_pad(7.0)
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.red_ink)
                        .whitespace_nowrap()
                )
                .child(kui::pro_icon(
                    ui,
                    if active { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                    11.0,
                    p.red_ink,
                ).flex_none()),
            p,
            rm,
        )
        .flex_none()
        .expanded(active);
        hdr_right = hdr_right.child(fail_btn);
    }

    hdr_right = hdr_right.child(build_rolling_text(
        ui,
        hdr_total_cost_eid(base),
        total_cost_v,
        2,
        "$",
        "",
        12.0,
        true,
        p.ink,
    ));

    let header = kui_ui::div(ui)
        .w_full()
        .mb(16.0)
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
                .child(kui::pro_icon(ui, kui::ProIcon.Sparkles, 14.0, p.blue).flex_none())
                .child(
                    kui_ui::text_el(ui, title_str)
                        .text_size(13.5)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap()
                )
        )
        .child(hdr_right);

    // 6. Connected-path spotlight & edge collection
    let selected_idx = if t.has_selected { find_node_by_id(t.nodes, t.selected_id) } else { -1 };
    let hovered_idx = if t.has_hovered { find_node_by_id(t.nodes, t.hovered_id) } else { -1 };
    let focus_idx = if hovered_idx >= 0 { hovered_idx } else { selected_idx };

    var edges: EdgeSpec[>..] = [];
    collect_visible_edges(ui, base, t.nodes, t.collapsed, 0, wide, focus_idx, edges, 0);

    var card_eids: u64[>..] = [];
    var cei: i64 = 0;
    while cei < t.nodes.len {
        card_eids.push(node_card_eid(base, t.nodes[cei].id));
        cei += 1;
    }

    let stage_id = tree_stage_eid(base);
    let stage_bounds = ui.bounds_of(stage_id);
    let links_canvas = build_links_canvas(ui, stage_bounds, edges, card_eids, p);

    // 7. Root card + folded children stage
    let root_folded = id_list_contains(t.collapsed, t.nodes[0].id);
    let root_dimmed = !is_in_focus_chain(t.nodes, focus_idx, 0);
    let root_card = build_node_card(
        ui, base, t.nodes, t.collapsed, 0, !wide, root_dimmed,
        selected_idx == 0, t.custom_data, live_secs, elapsed_ms, p, rm,
    );

    var root_wrap = kui_ui::div(ui).child(root_card);
    if wide && !root_folded && l1_indices.len > 0 {
        root_wrap = root_wrap.mr(28.0);
    } else if !wide {
        root_wrap = root_wrap.w_full();
    }

    var stage = kui_ui::div(ui)
        .id_u64(stage_id)
        .role(kgpui::Role.Tree)
        .aria_label(title_str)
        .w_full()
        .relative()
        .flex_col();
    if wide { stage = stage.items_center(); }
    stage = stage.child(links_canvas).child(root_wrap);

    if l1_indices.len > 0 {
        let root_open = !root_folded;
        let rf_amt = kui::pro_phase(ui, root_fold_phase_eid(base), root_open, 0.24, 0.24);
        if root_open || rf_amt > 0.002 {
            let l1_el = build_l1_columns(
                ui, base, t.nodes, t.collapsed, l1_indices, wide,
                focus_idx, selected_idx, t.custom_data, live_secs, elapsed_ms, p, rm,
            );
            stage = stage.child(kui::pro_fold(ui, root_fold_box_eid(base), rf_amt, 360.0, l1_el));
        }
    }

    // 8. Transparent root container (matches Rust `w_full().p(12.)`, safe for embedding)
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(title_str)
        .w_full()
        .p(12.0)
        .relative()
        .flex_col()
        .child(header)
        .child(stage);

    // 9. Optional top-right header resolution popover (Waiting or Failed) with spring presence
    let pop_kind = if t.header_pop != HeaderFilterPopover.None { t.header_pop } else { t.last_header_pop };
    if pop_kind != HeaderFilterPopover.None {
        let pop_open = t.header_pop != HeaderFilterPopover.None;
        let pop_amt = kui::pro_phase(ui, hdr_pop_pres_eid(base), pop_open, 0.20, 0.15);
        if pop_open || pop_amt > 0.003 {
            let has_items = if pop_kind == HeaderFilterPopover.Waiting {
                waiting_indices.len > 0
            } else {
                failed_indices.len > 0
            };
            if has_items {
                let pop_box = if pop_kind == HeaderFilterPopover.Waiting {
                    build_header_popover(ui, base, t.nodes, waiting_indices, pop_kind, t.custom_data, container_w, p, rm)
                } else {
                    build_header_popover(ui, base, t.nodes, failed_indices, pop_kind, t.custom_data, container_w, p, rm)
                };
                root = root.child(
                    kui_ui::div(ui)
                        .absolute()
                        .top(42.0 + 5.0 * (1.0 - pop_amt))
                        .right(12.0)
                        .overlay()
                        .opacity(pop_amt)
                        .child(pop_box)
                );
            }
        }
    }

    // 10. Node inspection modal with bidirectional spring presence & view transition
    let modal_target_idx = if selected_idx >= 0 {
        selected_idx
    } else if t.has_last_selected {
        find_node_by_id(t.nodes, t.last_selected_id)
    } else {
        -1
    };
    if modal_target_idx >= 0 {
        let modal_el, show_modal = build_node_modal(
            ui, base, t.nodes, t.collapsed, modal_target_idx, t.has_selected,
            t.custom_data, live_secs, container_w, p, rm,
        );
        if show_modal {
            root = root.child(modal_el);
        }
    }

    // 11. Floating timed toast banner (wall-clock f64, no 3600s wrap bug)
    if t.has_toast && t.toast_msg.len > 0 && t.toast_timer.started >= 0.0 {
        let toast_age = max(0.0, (now_s - t.toast_timer.started - t.toast_timer.paused) as f32);
        if toast_age >= 2.60 {
            t.has_toast = false;
        } else {
            root = root.child(kui::pro_timed_toast(ui, toast_eid(base), t.toast_timer, t.toast_msg).overlay());
        }
    }

    // 12. Screen-reader live status region
    let sr_announce = buf128(str(
        total_agents, " agents, ", running_count, " running, ", format_usd(total_cost_v),
    ));
    root = root.child(
        kui_ui::div(ui)
            .id_u64(sr_tree_eid(base))
            .role(kgpui::Role.Status)
            .aria_label(sr_announce)
            .absolute()
            .size(0.0)
    );

    root
}

fn render(ui: kui_ui::Ui&, t: AgentTree&) -> kui_ui::El {
    render(t, ui)
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo, NO f32 bit-packing!) ---

var previews: AgentTree[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("agent-tree"); }
    buf48(str("agent-tree-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(AgentTree {}); }
    let tree .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        init_agent_tree(tree, sid);
    }
    tree.render(ui)
}
