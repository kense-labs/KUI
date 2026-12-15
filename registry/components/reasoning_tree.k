// ReasoningTree — Interactive Tree-of-Thoughts beam search visualizer with smooth S-curve
// connectors, narrow chamfered tree connectors, adjustable beam width (1..3), ARIA Tree keyboard nav,
// stage replay/step playback, and collapsible branches.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/reasoning_tree.rs
// and apps/story/src/extra_story/reasoning_tree.rs.

namespace kui_reasoning_tree;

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
import primitives.glyph;
import primitives.brand_mark;
import components.pro_chrome;

struct Thought {
    id: u8[..24] = [],
    label_en: u8[..64] = [],
    label_zh: u8[..64] = [],
    detail_en: u8[..80] = [],
    detail_zh: u8[..80] = [],
    has_score: bool = true,
    score: f32 = 0.5,
    parent_tpl: i64 = -1,
}

enum ReasoningTreeEvent {
    None,
    Answer,
    BeamWidth,
    Retry,
}

struct Node {
    thought_idx: i64 = 0,
    parent: i64 = -1,
    depth: i64 = 0,
    score: f32 = 0.5,
    kept: bool = false,
}

root struct ReasoningTree {
    initialized: bool = false,
    question_text: u8[..160] = [],
    model: u8[..48] = [],
    has_error: bool = false,
    error_text: u8[..160] = [],
    visible: bool = true,
    thoughts: Thought[>..] = [],
    nodes: Node[>..] = [],
    collapsed: bool[>..] = [],
    stage_count: i64 = 0,
    answer_idx: i64 = -1,
    stage: i64 = 0,
    beam: i64 = 2,
    seed: u64 = 7,
    playing: bool = false,
    progress: f32 = 0.0,
    has_last_frame: bool = false,
    last_frame_secs: f64 = 0.0,
    selected: i64 = 0,
    stage_motion: kui_ui::Slide[3] = [kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {}],
    last_event: ReasoningTreeEvent = ReasoningTreeEvent.None,
    event_beam: i64 = 2,
    event_answer_id: u8[..24] = [],
}

fn set_u8_24(dst: u8[..24]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 24);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_80(dst: u8[..80]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 80);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 160);
    while i < n { dst.push(s[i]); i += 1; }
}

// Deterministic FNV-1a fallback when a Thought has no explicit score: (30 + hash % 70) / 100.0
fn score_for(id: const u8[:], seed: u64) -> f32 {
    var h: u64 = 14695981039346656037 ^ seed;
    var i: i64 = 0;
    while i < id.len {
        h = (h ^ id[i]) * 1099511628211;
        i += 1;
    }
    (30 + (h % 70)) / 100.0
}

fn is_thought_collapsed(st: const ReasoningTree&, thought_idx: i64) -> bool {
    if thought_idx < 0 || thought_idx >= st.collapsed.len { return false; }
    st.collapsed[thought_idx]
}

fn set_thought_collapsed(st: ReasoningTree&, thought_idx: i64, val: bool) {
    if thought_idx < 0 || thought_idx >= st.collapsed.len { return; }
    st.collapsed[thought_idx] = val;
}

fn toggle_thought_collapsed(st: ReasoningTree&, thought_idx: i64) {
    if thought_idx < 0 || thought_idx >= st.collapsed.len { return; }
    st.collapsed[thought_idx] = !st.collapsed[thought_idx];
}

fn make_thought(id: const u8[:], en: const u8[:], zh: const u8[:], score: f32, parent_tpl: i64) -> Thought {
    var t = Thought { has_score: true, score: kui_ui::clampf(score, 0.0, 0.99), parent_tpl: parent_tpl, .. };
    set_u8_24(t.id, id);
    set_u8_64(t.label_en, en);
    set_u8_64(t.label_zh, zh);
    t
}

fn make_thought_unscored(id: const u8[:], en: const u8[:], zh: const u8[:], parent_tpl: i64) -> Thought {
    var t = Thought { has_score: false, score: 0.5, parent_tpl: parent_tpl, .. };
    set_u8_24(t.id, id);
    set_u8_64(t.label_en, en);
    set_u8_64(t.label_zh, zh);
    t
}

fn run_beam_search(st: ReasoningTree&) {
    st.nodes.resize(0);
    st.collapsed.resize(st.thoughts.len, false);
    var ci: i64 = 0;
    while ci < st.collapsed.len { st.collapsed[ci] = false; ci += 1; }
    st.stage_count = 0;
    st.answer_idx = -1;

    var cand_tpl: i64[>..] = [];
    var cand_par: i64[>..] = [];
    var i: i64 = 0;
    while i < st.thoughts.len {
        if st.thoughts[i].parent_tpl < 0 {
            cand_tpl.push(i);
            cand_par.push(-1);
        }
        i += 1;
    }

    var last_stage_start: i64 = 0;
    var last_stage_end: i64 = 0;
    var best: i64 = -1;

    var depth: i64 = 0;
    while depth < 3 {
        if cand_tpl.len == 0 { break; }
        var indices: i64[>..] = [];
        last_stage_start = st.nodes.len;
        var c: i64 = 0;
        while c < cand_tpl.len {
            let ti = cand_tpl[c];
            let idx = st.nodes.len;
            indices.push(idx);
            let sc = if st.thoughts[ti].has_score {
                kui_ui::clampf(st.thoughts[ti].score, 0.0, 0.99)
            } else {
                score_for(st.thoughts[ti].id, st.seed)
            };
            st.nodes.push(Node {
                thought_idx: ti,
                parent: cand_par[c],
                depth: depth,
                score: sc,
                kept: false,
            });
            c += 1;
        }
        last_stage_end = st.nodes.len;
        st.stage_count += 1;

        // Sort indices by score descending (tie-break by index ascending)
        var a: i64 = 0;
        while a < indices.len {
            var b = a + 1;
            while b < indices.len {
                let sa = st.nodes[indices[a]].score;
                let sb = st.nodes[indices[b]].score;
                if sb > sa || (sb == sa && indices[b] < indices[a]) {
                    let tmp = indices[a];
                    indices[a] = indices[b];
                    indices[b] = tmp;
                }
                b += 1;
            }
            a += 1;
        }

        let keep_n = min(indices.len, max(1, min(3, st.beam)));
        var k: i64 = 0;
        while k < keep_n {
            st.nodes[indices[k]].kept = true;
            k += 1;
        }
        if keep_n > 0 { best = indices[0]; }

        cand_tpl.resize(0);
        cand_par.resize(0);
        k = 0;
        while k < keep_n {
            let surv_node = indices[k];
            let surv_tpl = st.nodes[surv_node].thought_idx;
            var ti: i64 = 0;
            while ti < st.thoughts.len {
                if st.thoughts[ti].parent_tpl == surv_tpl {
                    cand_tpl.push(ti);
                    cand_par.push(surv_node);
                }
                ti += 1;
            }
            k += 1;
        }
        depth += 1;
    }

    if st.stage_count > 0 && best >= 0 {
        var li = last_stage_start;
        while li < last_stage_end {
            st.nodes[li].kept = (li == best);
            li += 1;
        }
    }
    st.answer_idx = best;
    st.stage = st.stage_count;
    st.playing = false;
    st.progress = 0.0;
    st.has_last_frame = false;
    st.selected = 0;
    var mi: i64 = 0;
    while mi < 3 {
        st.stage_motion[mi].reset(1.0);
        mi += 1;
    }
}

fn init_tree_custom(st: ReasoningTree&, question: const u8[:], thoughts: const Thought[:]) {
    st.initialized = true;
    st.model.resize(0);
    st.question_text.resize(0);
    set_u8_160(st.question_text, question);
    st.thoughts.resize(thoughts.len, Thought { .. });
    var i: i64 = 0;
    while i < thoughts.len {
        st.thoughts[i] = thoughts[i];
        i += 1;
    }
    st.beam = 2;
    st.seed = 7;
    st.stage = 0;
    st.stage_count = 0;
    st.playing = false;
    st.visible = true;
    st.has_error = false;
    st.error_text.resize(0);
    st.has_last_frame = false;
    st.progress = 0.0;
    st.selected = 0;
    st.last_event = ReasoningTreeEvent.None;
    st.event_answer_id.resize(0);
    st.event_beam = 2;
    var mi: i64 = 0;
    while mi < 3 { st.stage_motion[mi] = kui_ui::slide_new(1.0); mi += 1; }
    run_beam_search(st);
}

fn set_model(st: ReasoningTree&, model: const u8[:]) { set_u8_48(st.model, model); }
fn set_question(st: ReasoningTree&, q: const u8[:]) { set_u8_160(st.question_text, q); }
fn set_visible(st: ReasoningTree&, vis: bool) { st.visible = vis; }

fn set_thoughts(st: ReasoningTree&, thoughts: const Thought[:]) {
    st.thoughts.resize(thoughts.len, Thought { .. });
    var i: i64 = 0;
    while i < thoughts.len {
        st.thoughts[i] = thoughts[i];
        i += 1;
    }
    st.has_error = false;
    st.error_text.resize(0);
    run_beam_search(st);
}

fn set_error(st: ReasoningTree&, message: const u8[:]) {
    st.has_error = message.len > 0;
    set_u8_160(st.error_text, message);
    st.playing = false;
    st.has_last_frame = false;
}

fn set_beam_width(st: ReasoningTree&, width: i64) {
    let bw = max(1, min(3, width));
    if st.beam != bw {
        st.beam = bw;
        run_beam_search(st);
        st.event_beam = bw;
        st.last_event = ReasoningTreeEvent.BeamWidth;
    }
}

fn set_playing(st: ReasoningTree&, playing: bool) {
    if st.has_error || st.stage_count == 0 || st.stage >= st.stage_count {
        st.playing = false;
        return;
    }
    st.playing = playing;
    st.has_last_frame = false;
}

recursive fn tree_visit(idx: i64, nodes: const Node[:], rows: f32[>..]&, cursor: f32&) -> f32 {
    var children: i64[..16] = [];
    var i: i64 = 0;
    while i < nodes.len {
        if nodes[i].parent == idx && children.len < 16 { children.push(i); }
        i += 1;
    }
    var y: f32 = 0.0;
    if children.len == 0 {
        y = cursor;
        cursor += 1.0;
    } else {
        let first = tree_visit(children[0], nodes, rows, cursor);
        var last = first;
        var c: i64 = 1;
        while c < children.len {
            last = tree_visit(children[c], nodes, rows, cursor);
            c += 1;
        }
        y = (first + last) * 0.5;
    }
    rows[idx] = y;
    y
}

fn compute_tree_rows(nodes: const Node[:], rows: f32[>..]&) -> f32 {
    rows.resize(nodes.len, 0.0);
    var i: i64 = 0;
    while i < rows.len { rows[i] = 0.0; i += 1; }
    var cursor: f32 = 0.0;
    i = 0;
    while i < nodes.len {
        if nodes[i].parent < 0 {
            let _ = tree_visit(i, nodes, rows, cursor);
        }
        i += 1;
    }
    max(1.0, cursor)
}

recursive fn collect_visible(st: const ReasoningTree&, parent: i64, out: i64[>..]&) {
    var i: i64 = 0;
    while i < st.nodes.len {
        let n = st.nodes[i];
        if n.parent == parent && n.depth < st.stage {
            out.push(i);
            if !is_thought_collapsed(st, n.thought_idx) {
                collect_visible(st, i, out);
            }
        }
        i += 1;
    }
}

fn format_score(v: f32) -> u8[..12] {
    let sc = ((kui_ui::clamp01(v) * 100.0) + 0.5) as i64;
    let whole = sc / 100;
    let frac = sc % 100;
    var out: u8[..12] = [];
    let s = if frac < 10 { str(whole, ".0", frac) } else { str(whole, ".", frac) };
    var i: i64 = 0;
    while i < min(s.len, 12) { out.push(s[i]); i += 1; }
    out
}

fn chevron_right_svg() -> const u8[:] {
    // Glyph::Down rotated -90deg around (12, 12)
    "<path d=\"M9 6 L15 12 L9 18\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>"
}

fn build_demo_thoughts() -> Thought[>..] {
    var out: Thought[>..] = [];
    out.resize(7, Thought { .. });
    out[0] = make_thought("small", "Cut scope to core", "保留核心范围", 0.82, -1);
    out[1] = make_thought("scope", "Reduce scope", "缩小范围", 0.72, 0);
    out[2] = make_thought("flags", "Use a feature flag", "使用功能开关", 0.93, 0);
    out[3] = make_thought("ship", "Ship the core on Friday", "周五发布核心功能", 0.96, 2);
    out[4] = make_thought("staff", "Add two engineers", "增加两名工程师", 0.38, -1);
    out[5] = make_thought("delay", "Flag risky features", "标记高风险功能", 0.74, -1);
    out[6] = make_thought("review", "Review dependencies", "检查依赖", 0.81, 5);
    out
}

fn init_tree(st: ReasoningTree&) {
    if st.initialized { return; }
    let ths = build_demo_thoughts();
    init_tree_custom(st, "Which release plan ships by Friday?", ths);
    set_model(st, "Claude Opus 5.5");
}

fn tree_step(st: ReasoningTree&, rm: bool) {
    if st.has_error || st.stage >= st.stage_count { return; }
    if st.stage < 3 {
        st.stage_motion[st.stage].duration(1.0, 0.48, rm);
    }
    st.stage += 1;
    st.progress = 0.0;
    if st.stage >= st.stage_count {
        st.playing = false;
        if st.answer_idx >= 0 && st.answer_idx < st.nodes.len {
            let ti = st.nodes[st.answer_idx].thought_idx;
            set_u8_24(st.event_answer_id, st.thoughts[ti].id);
        }
        st.event_beam = st.beam;
        st.last_event = ReasoningTreeEvent.Answer;
    }
}

fn tree_restart(st: ReasoningTree&) {
    st.stage = 0;
    st.playing = false;
    st.progress = 0.0;
    st.has_last_frame = false;
    st.selected = 0;
    var ci: i64 = 0;
    while ci < st.collapsed.len { st.collapsed[ci] = false; ci += 1; }
    var mi: i64 = 0;
    while mi < 3 { st.stage_motion[mi].reset(0.0); mi += 1; }
}

fn node_has_children(st: const ReasoningTree&, idx: i64) -> bool {
    var k: i64 = 0;
    while k < st.nodes.len {
        if st.nodes[k].parent == idx && st.nodes[k].depth < st.stage { return true; }
        k += 1;
    }
    false
}

fn render(st: ReasoningTree&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash("reasoning-tree");
    let tree_id = kui_ui::eid_hash("thought-tree");
    st.last_event = ReasoningTreeEvent.None;

    let play_id = kui_ui::eid_hash("tree-play");
    let step_id = kui_ui::eid_hash("tree-step");
    let restart_id = kui_ui::eid_hash("tree-restart");
    let retry_id = kui_ui::eid_hash("tree-retry");

    if ui.was_clicked(retry_id) && st.has_error {
        st.last_event = ReasoningTreeEvent.Retry;
    }
    if ui.was_clicked(play_id) && !st.has_error && st.stage < st.stage_count {
        set_playing(st, !st.playing);
    }
    if ui.was_clicked(step_id) && !st.has_error && st.stage < st.stage_count {
        st.playing = false;
        tree_step(st, rm);
    }
    if ui.was_clicked(restart_id) {
        tree_restart(st);
    }
    var bw: i64 = 1;
    while bw <= 3 {
        let b_id = kui_ui::eid_index(base, 80 + bw);
        if ui.was_clicked(b_id) {
            set_beam_width(st, bw);
        }
        bw += 1;
    }

    // Advance playback timer (gated on visibility)
    if st.playing && st.visible && !st.has_error {
        let now = kui_ui::now_secs();
        if st.has_last_frame {
            var dt = (now - st.last_frame_secs) as f32;
            if dt < 0.0 { dt = 0.0; }
            if dt > 0.1 { dt = 0.1; }
            st.progress += dt / 1.4;
        }
        st.last_frame_secs = now;
        st.has_last_frame = true;
        if st.progress >= 1.0 {
            tree_step(st, rm);
        }
        if st.playing {
            ui.request_animation_frame();
        }
    } else {
        st.has_last_frame = false;
    }

    let measured_w = ui.bounds_of(base).size.width;
    let card_w = if measured_w > 1.0 { measured_w } else { min(760.0, max(260.0, ui.viewport_w - 28.0)) };
    let graph_w = max(200.0, card_w - 42.0);
    let wide = card_w >= 520.0;

    // Collect visible nodes and process clicks + full ARIA Role::Tree keyboard nav
    var visible: i64[>..] = [];
    collect_visible(st, -1, visible);
    if visible.len > 0 && st.selected >= visible.len { st.selected = visible.len - 1; }
    if st.selected < 0 { st.selected = 0; }

    var tree_focused = ui.is_focused(tree_id);
    var pos: i64 = 0;
    while pos < visible.len {
        let idx = visible[pos];
        let nid = kui_ui::eid_index(base, 200 + idx);
        if ui.is_focused(nid) { tree_focused = true; }
        if ui.was_clicked(nid) {
            st.selected = pos;
            if node_has_children(st, idx) {
                toggle_thought_collapsed(st, st.nodes[idx].thought_idx);
            }
            ui.set_focus(tree_id, false);
        }
        pos += 1;
    }

    if tree_focused && visible.len > 0 && st.selected >= 0 && st.selected < visible.len {
        let sel_idx = visible[st.selected];
        let sel_node = st.nodes[sel_idx];
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if k == "Home" {
                    st.selected = 0;
                } else if k == "End" {
                    st.selected = visible.len - 1;
                } else if k == "Up" {
                    if wide {
                        var found: i64 = -1;
                        var p2 = st.selected - 1;
                        while p2 >= 0 {
                            if st.nodes[visible[p2]].depth == sel_node.depth { found = p2; break; }
                            p2 -= 1;
                        }
                        if found >= 0 { st.selected = found; }
                        else if st.selected > 0 { st.selected -= 1; }
                    } else if st.selected > 0 {
                        st.selected -= 1;
                    }
                } else if k == "Down" {
                    if wide {
                        var found: i64 = -1;
                        var p2 = st.selected + 1;
                        while p2 < visible.len {
                            if st.nodes[visible[p2]].depth == sel_node.depth { found = p2; break; }
                            p2 += 1;
                        }
                        if found >= 0 { st.selected = found; }
                        else if st.selected + 1 < visible.len { st.selected += 1; }
                    } else if st.selected + 1 < visible.len {
                        st.selected += 1;
                    }
                } else if k == "Left" {
                    let has_ch = node_has_children(st, sel_idx);
                    let folded = is_thought_collapsed(st, sel_node.thought_idx);
                    if has_ch && !folded {
                        set_thought_collapsed(st, sel_node.thought_idx, true);
                    } else if sel_node.parent >= 0 {
                        var p2: i64 = 0;
                        while p2 < visible.len {
                            if visible[p2] == sel_node.parent { st.selected = p2; break; }
                            p2 += 1;
                        }
                    }
                } else if k == "Right" {
                    let has_ch = node_has_children(st, sel_idx);
                    let folded = is_thought_collapsed(st, sel_node.thought_idx);
                    if has_ch && folded {
                        set_thought_collapsed(st, sel_node.thought_idx, false);
                    } else if has_ch {
                        var p2: i64 = 0;
                        while p2 < visible.len {
                            if st.nodes[visible[p2]].parent == sel_idx { st.selected = p2; break; }
                            p2 += 1;
                        }
                    }
                } else if k == "Return" || k == "Space" {
                    if node_has_children(st, sel_idx) {
                        toggle_thought_collapsed(st, sel_node.thought_idx);
                    }
                }
            }
            ev_i += 1;
        }
    }

    // Re-collect visible in case collapse changed
    visible.resize(0);
    collect_visible(st, -1, visible);
    if visible.len > 0 && st.selected >= visible.len { st.selected = visible.len - 1; }

    var anims: f32[3] = [1.0, 1.0, 1.0];
    var mi: i64 = 0;
    while mi < 3 {
        let v, active = st.stage_motion[mi].value(rm);
        if active { ui.request_animation_frame(); }
        anims[mi] = kui_ui::clamp01(v);
        mi += 1;
    }

    let completed = st.stage_count > 0 && st.stage >= st.stage_count;
    let gap_x = kui_ui::clampf(max(12.0, (graph_w - 330.0) * 0.08), 12.0, 24.0);
    let node_w = kui_ui::clampf((graph_w - gap_x * 2.0) / 3.0, 108.0, 224.0);
    let col_step = node_w + gap_x;

    var rows_pos: f32[>..] = [];
    let total_rows = compute_tree_rows(st.nodes, rows_pos);

    // Dynamic answer path flags (no 28-bit cap!)
    var on_answer_path: bool[>..] = [];
    on_answer_path.resize(st.nodes.len, false);
    if completed && st.answer_idx >= 0 && st.answer_idx < st.nodes.len {
        var cur = st.answer_idx;
        var depth_steps: i64 = 0;
        while cur >= 0 && cur < st.nodes.len && depth_steps < 16 {
            on_answer_path[cur] = true;
            cur = st.nodes[cur].parent;
            depth_steps += 1;
        }
    }

    // Build tree canvas + node cards
    var tree_el = kui_ui::div(ui)
        .id_u64(tree_id)
        .role(kgpui::Role.Tree)
        .aria_label(kui::tr(ui, "Thought candidates", "候选思路"))
        .tab_index(0)
        .focus_ring(p.focus)
        .w_full()
        .relative();

    if wide {
        let gh = total_rows * 56.0 + 12.0;
        var dl = kui_ui::DrawList { .. };
        var pb = kui_ui::PathBuilder { .. };
        var vi: i64 = 0;
        while vi < visible.len {
            let idx = visible[vi];
            let node = st.nodes[idx];
            if node.parent >= 0 {
                var par_vis = false;
                var vj: i64 = 0;
                while vj < visible.len {
                    if visible[vj] == node.parent { par_vis = true; break; }
                    vj += 1;
                }
                if par_vis {
                    let par = st.nodes[node.parent];
                    let x0 = par.depth * col_step + node_w;
                    let y0 = rows_pos[node.parent] * 56.0 + 22.0;
                    let x1 = node.depth * col_step;
                    let y1 = rows_pos[idx] * 56.0 + 22.0;
                    let op = anims[min(2, node.depth)];
                    let on_ans = on_answer_path[node.parent] && on_answer_path[idx];
                    pb.reset();
                    pb.move_to(kui_ui::point(x0, y0));
                    var step: i64 = 1;
                    while step <= 20 {
                        let t = (step as f32) / 20.0;
                        let k = t * t * (3.0 - 2.0 * t);
                        pb.line_to(kui_ui::point(x0 + (x1 - x0) * t, y0 + (y1 - y0) * k));
                        step += 1;
                    }
                    let edge_col = if on_ans { p.bright.opacity(op * 0.78) } else { p.secondary.opacity(op * 0.48) };
                    pb.stroke_into(dl, if on_ans { 1.5 } else { 1.25 }, edge_col, true);
                }
            }
            vi += 1;
        }
        tree_el = tree_el.h(gh).child(kui_ui::canvas_el(ui, graph_w, gh, dl.vertices));
    } else {
        // Narrow mode: chamfered L-shaped vertical tree connectors + scroll bounds
        let narrow_h = max(50.0, (visible.len as f32) * 50.0);
        let min_h_val = min(st.nodes.len, 9) * 48.0;
        var dl = kui_ui::DrawList { .. };
        var pb = kui_ui::PathBuilder { .. };
        var vi: i64 = 0;
        while vi < visible.len {
            let idx = visible[vi];
            let node = st.nodes[idx];
            if node.parent >= 0 {
                var par_row: i64 = -1;
                var vj: i64 = 0;
                while vj < visible.len {
                    if visible[vj] == node.parent { par_row = vj; break; }
                    vj += 1;
                }
                if par_row >= 0 {
                    let par = st.nodes[node.parent];
                    let x = (par.depth as f32) * 16.0 + 9.0;
                    let y_start = (par_row as f32) * 50.0 + 44.0;
                    let y_end = (vi as f32) * 50.0 + 22.0;
                    let op = anims[min(2, node.depth)];
                    let on_ans = on_answer_path[node.parent] && on_answer_path[idx];
                    pb.reset();
                    pb.move_to(kui_ui::point(x, y_start));
                    pb.line_to(kui_ui::point(x, max(y_start, y_end - 4.0)));
                    pb.line_to(kui_ui::point(x + 4.0, y_end));
                    pb.line_to(kui_ui::point(x + 7.0, y_end));
                    let edge_col = if on_ans { p.bright.opacity(op * 0.55) } else { p.secondary.opacity(op * 0.55) };
                    pb.stroke_into(dl, 1.25, edge_col, true);
                }
            }
            vi += 1;
        }
        tree_el = tree_el
            .flex_col()
            .gap(6.0)
            .min_h(min_h_val)
            .max_h(492.0)
            .overflow_y_scroll()
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(0.0)
                    .left(0.0)
                    .child(kui_ui::canvas_el(ui, graph_w, narrow_h, dl.vertices))
            );
    }

    pos = 0;
    while pos < visible.len {
        let idx = visible[pos];
        let node = st.nodes[idx];
        let th = st.thoughts[node.thought_idx];
        let has_ch = node_has_children(st, idx);
        let folded = is_thought_collapsed(st, node.thought_idx);
        let is_ans = completed && st.answer_idx == idx;
        let on_ans = on_answer_path[idx];
        let na = anims[min(2, node.depth)];
        let lbl = kui::tr(ui, th.label_en, th.label_zh);
        let det = kui::tr(ui, th.detail_en, th.detail_zh);
        let sc_str = format_score(node.score * na);
        let nid = kui_ui::eid_index(base, 200 + idx);

        let state_str = if is_ans {
            kui::tr(ui, "Answer", "结果")
        } else if node.kept {
            kui::tr(ui, "Kept", "保留")
        } else {
            kui::tr(ui, "Pruned", "已剪枝")
        };
        let pct_i = (node.score * 100.0 + 0.5) as i64;
        let aria_full = if det.len > 0 {
            str(lbl, " · ", state_str, " · ", pct_i, "% · ", det)
        } else {
            str(lbl, " · ", state_str, " · ", pct_i, "%")
        };

        let lead_icon = if is_ans {
            kui::glyph_icon(ui, kui::Glyph.Check, 12.0, p.success)
        } else if has_ch {
            if folded {
                kui_ui::svg_el(ui, chevron_right_svg(), 12.0, 24.0, p.secondary)
            } else {
                kui::glyph_icon(ui, kui::Glyph.Down, 12.0, p.secondary)
            }
        } else {
            kui_ui::div(ui)
                .size(12.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::div(ui).size(3.5).rounded_full().bg(p.faint))
        };

        let bar_fill = kui_ui::clamp01(node.score * na);
        var score_bar = kui_ui::div(ui)
            .h(3.0)
            .flex_none()
            .rounded_full()
            .bg(p.line)
            .overflow_hidden()
            .child(kui_ui::div(ui).h_full().w_pct(bar_fill).rounded_full().bg(if node.kept { p.bright } else { p.secondary }));
        if wide {
            score_bar = score_bar.w(24.0);
        } else {
            score_bar = score_bar.absolute().left(8.0).right(8.0).bottom(5.0);
        }

        var entry = kui_ui::div(ui)
            .id_u64(nid)
            .role(kgpui::Role.TreeItem)
            .aria_label(aria_full)
            .tab_index(-1)
            .selected(pos == st.selected)
            .aria_active_descendant(pos == st.selected)
            .relative()
            .h(44.0)
            .flex_none()
            .rounded(radius)
            .border_1()
            .border_color(if on_ans { p.bright.opacity(0.55) } else { p.line })
            .bg(if pos == st.selected { p.hover } else { p.panel })
            .opacity(na * (if node.kept { 1.0 } else { 0.55 }))
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .cursor_pointer()
            .child(lead_icon)
            .child(kui_ui::text_el(ui, lbl).flex_1().min_w_0().text_size(12.0).text_color(p.ink).truncate())
            .child(kui_ui::text_el(ui, sc_str).w(30.0).flex_none().text_right().text_size(11.0).text_color(p.secondary).whitespace_nowrap())
            .child(score_bar);
        if has_ch {
            entry = entry.expanded(!folded);
        }
        if wide {
            entry = entry
                .absolute()
                .left(node.depth * col_step)
                .top(rows_pos[idx] * 56.0)
                .w(node_w);
        } else {
            entry = entry.ml((node.depth + 1) * 16.0);
        }
        tree_el = tree_el.child(entry);
        pos += 1;
    }

    // Header
    let status_txt = if st.has_error {
        kui::tr(ui, "Error", "出错")
    } else if completed {
        kui::tr(ui, "Answer ready", "结果已就绪")
    } else if st.playing {
        kui::tr(ui, "Searching", "搜索中")
    } else {
        kui::tr(ui, "Paused", "已暂停")
    };
    let bm, has_bm = kui::infer_app_brand(st.model);
    var hdr_left = kui_ui::div(ui).flex_row().items_center().gap(8.0);
    if has_bm {
        hdr_left = hdr_left.child(kui::brand_mark_el(ui, bm, 16.0, p.ink));
    }
    if st.model.len > 0 {
        hdr_left = hdr_left.child(kui_ui::text_el(ui, st.model).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());
    }
    hdr_left = hdr_left.child(kui_ui::text_el(ui, kui::tr(ui, "Tree of thoughts", "推理树")).text_size(13.0).text_color(p.secondary).whitespace_nowrap());

    let question = if st.question_text.len > 0 {
        st.question_text
    } else {
        kui::tr(ui, "Which release plan ships by Friday?", "哪套方案能在周五前发布？")
    };

    var root_card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Reasoning tree", "推理树"))
        .w_full()
        .max_w(760.0)
        .p(20.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(20.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(hdr_left)
                .child(kui_ui::text_el(ui, status_txt).text_size(12.0).text_color(if st.has_error { p.danger } else { p.secondary }).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(12.0)
                .py_pad(10.0)
                .rounded(radius)
                .border_1()
                .border_color(p.line)
                .bg(p.tray)
                .child(kui_ui::text_el(ui, question).text_size(13.0).text_color(p.ink))
        );

    if st.has_error {
        let retry_lbl = kui::tr(ui, "Retry", "重试");
        root_card = root_card.child(
            kui_ui::div(ui)
                .id("tree-error")
                .role(kgpui::Role.Alert)
                .w_full()
                .p(12.0)
                .rounded(radius)
                .border_1()
                .border_color(p.danger.opacity(0.4))
                .flex_row()
                .items_center()
                .justify_between()
                .gap(12.0)
                .child(kui_ui::text_el(ui, st.error_text).flex_1().min_w_0().text_size(13.0).text_color(p.danger))
                .child(
                    kui::face(ui, "tree-retry", retry_lbl, 32.0, radius, kui::Tone.Surface)
                        .px_pad(12.0)
                        .border_1()
                        .border_color(p.line)
                        .text(retry_lbl)
                )
        );
    }

    root_card = root_card.child(tree_el);

    if st.stage_count == 0 {
        return root_card.child(
            kui_ui::text_el(ui, kui::tr(ui, "No candidates", "没有候选思路"))
                .text_size(12.0)
                .text_color(p.secondary)
        );
    }

    // Controls footer
    var controls = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0)
        .border_t_1()
        .border_color(p.line)
        .pt(12.0);

    if !completed && !st.has_error {
        let play_lbl = if st.playing { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Play", "播放") };
        controls = controls
            .child(
                kui_ui::div(ui)
                    .id_u64(play_id)
                    .role(kgpui::Role.Button)
                    .aria_label(play_lbl)
                    .tab_index(0)
                    .size(32.0)
                    .flex_none()
                    .rounded(8.0)
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, if st.playing { kui::Glyph.Pause } else { kui::Glyph.Play }, 14.0, p.ink))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(step_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Next step", "下一步"))
                    .tab_index(0)
                    .size(32.0)
                    .flex_none()
                    .rounded(8.0)
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Arrow, 14.0, p.ink))
            );
    }

    controls = controls
        .child(
            kui_ui::div(ui)
                .id_u64(restart_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Restart", "重新开始"))
                .tab_index(0)
                .size(32.0)
                .flex_none()
                .rounded(8.0)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Undo, 14.0, p.ink))
        );

    if rm {
        controls = controls.child(
            kui_ui::text_el(ui, kui::tr(ui, "Reduced motion", "减少动效"))
                .text_size(12.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        );
    }

    controls = controls
        .child(kui_ui::div(ui).flex_1())
        .child(kui_ui::text_el(ui, kui::tr(ui, "Beam width", "束宽")).text_size(12.0).text_color(p.secondary).whitespace_nowrap());

    bw = 1;
    while bw <= 3 {
        let sel = st.beam == bw;
        let b_id = kui_ui::eid_index(base, 80 + bw);
        let blbl = str(bw);
        controls = controls.child(
            kui_ui::div(ui)
                .id_u64(b_id)
                .role(kgpui::Role.Button)
                .aria_label(blbl)
                .tab_index(0)
                .selected(sel)
                .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .h(32.0)
                .px_pad(8.0)
                .flex_none()
                .rounded(8.0)
                .bg(if sel { p.bright } else { p.panel })
                .hover_bg(if sel { kui::primary_hover(p, 0.12) } else { p.hover })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, blbl).text_size(14.0).font_medium().text_color(if sel { p.inverse } else { p.ink }).whitespace_nowrap())
        );
        bw += 1;
    }

    root_card.child(controls)
}

var g_slot0: ReasoningTree = ReasoningTree { .. };
var g_slot1: ReasoningTree = ReasoningTree { .. };
var g_slot2: ReasoningTree = ReasoningTree { .. };
var g_slot3: ReasoningTree = ReasoningTree { .. };
var g_slot4: ReasoningTree = ReasoningTree { .. };
var g_slot5: ReasoningTree = ReasoningTree { .. };
var g_slot6: ReasoningTree = ReasoningTree { .. };
var g_slot7: ReasoningTree = ReasoningTree { .. };

fn demo_slot_ref(slot: i64) -> ReasoningTree& {
    if slot == 1 { return g_slot1; }
    if slot == 2 { return g_slot2; }
    if slot == 3 { return g_slot3; }
    if slot == 4 { return g_slot4; }
    if slot == 5 { return g_slot5; }
    if slot == 6 { return g_slot6; }
    if slot == 7 { return g_slot7; }
    g_slot0
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let st .= demo_slot_ref(slot_idx);
    if kui_ui::begin_demo(ui, "reasoning-tree", true) || !st.initialized {
        st.initialized = false;
        init_tree(st);
    }
    set_question(st, kui::tr(ui, "Which release plan ships by Friday?", "哪套方案能在周五前发布？"));

    let p = kui::paint_get();
    kui_ui::div(ui)
        .w_full()
        .min_h(460.0)
        .p(14.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(render(st, ui))
}
