// AiWorkflow — Host-driven workflow builder & runner with brand marks,
// animated rail connector & traveling pulse dot, branching paths with keyboard nav,
// multiline step outputs with reveal motion, searchable floating catalog, and scenarios.
// Exact 1:1 pure-K port of KUI registry/src/components/ai_workflow.rs
// and apps/story/src/extra_story/ai_workflow.rs.

namespace kui_ai_workflow;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.editor;
import primitives.brand_mark;

enum WorkflowKind {
    Trigger,
    Ai,
    Branch,
    Action,
}

enum WorkflowStatus {
    Idle,
    Running,
    Done,
    Failed,
    Skipped,
}

struct WorkflowStep {
    id: u8[..48] = [],
    title: u8[..96] = [],
    app: u8[..48] = [],
    detail: u8[..128] = [],
    kind: WorkflowKind = WorkflowKind.Action,
    has_path: bool = false,
    path: u8[..48] = [],
    status: WorkflowStatus = WorkflowStatus.Idle,
    has_output: bool = false,
    output: u8[..384] = [],
    has_error: bool = false,
    error: u8[..160] = [],
    has_duration: bool = false,
    duration_ms: i64 = 0,
}

struct WorkflowPath {
    id: u8[..48] = [],
    label: u8[..64] = [],
}

struct WorkflowResult {
    output: u8[..384] = [],
    has_duration: bool = false,
    duration_ms: i64 = 0,
    has_path: bool = false,
    path: u8[..48] = [],
}

enum WorkflowEventKind {
    None,
    RunStep,
    Cancel,
    Changed,
    Completed,
}

struct WorkflowEvent {
    kind: WorkflowEventKind = WorkflowEventKind.None,
    request_id: u64 = 0,
    step_id: u8[..48] = [],
    attempt: i64 = 0,
    success: bool = false,
}

struct AiWorkflow {
    title: u8[..96] = [],
    description: u8[..160] = [],
    steps: WorkflowStep[..24] = [],
    paths: WorkflowPath[..12] = [],
    catalog: WorkflowStep[..24] = [],
    has_selected_path: bool = false,
    selected_path: u8[..48] = [],
    running: bool = false,
    has_pending: bool = false,
    pending_id: u64 = 0,
    pending_idx: i64 = -1,
    serial: u64 = 0,
    attempt: i64 = 0,
    menu_open: bool = false,
    simulated: bool = false,
    visible: bool = true,
    rail: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    result: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    latest_result: i64 = -1,
    result_height: f32 = 0.0,
    completed: bool = false,
    loading: bool = false,
    query_editor: kui::Editor = kui::Editor { .. },
    menu_index: i64 = 0,
    last_event: WorkflowEvent = WorkflowEvent {},
    // Demo-only driver state
    demo_zh: bool = false,
    demo_scenario: i64 = 0,
    demo_failed_once: bool = false,
    demo_req_id: u64 = 0,
    demo_req_at: f64 = 0.0,
    demo_req_dur_ms: i64 = 350,
}

fn cpy48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 96);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 128);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 160);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy384(dst: u8[..384]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 384);
    while i < n { dst.push(s[i]); i += 1; }
}

fn clone_steps(src: const WorkflowStep[:]) -> WorkflowStep[..24] {
    var out: WorkflowStep[..24] = [];
    let n = min(src.len, 24);
    out.resize(n, WorkflowStep { .. });
    var i: i64 = 0;
    while i < n { out[i] = src[i]; i += 1; }
    out
}

fn clone_paths(src: const WorkflowPath[:]) -> WorkflowPath[..12] {
    var out: WorkflowPath[..12] = [];
    let n = min(src.len, 12);
    out.resize(n, WorkflowPath { .. });
    var i: i64 = 0;
    while i < n { out[i] = src[i]; i += 1; }
    out
}

fn workflow_step_new(id: const u8[:], title: const u8[:], app: const u8[:], kind: WorkflowKind) -> WorkflowStep {
    var s = WorkflowStep { kind: kind, status: WorkflowStatus.Idle, .. };
    cpy48(s.id, id);
    cpy96(s.title, title);
    cpy48(s.app, app);
    s
}

fn with_detail(s: WorkflowStep, detail: const u8[:]) -> WorkflowStep {
    var out = s;
    cpy128(out.detail, detail);
    out
}

fn with_path(s: WorkflowStep, path: const u8[:]) -> WorkflowStep {
    var out = s;
    out.has_path = path.len > 0;
    cpy48(out.path, path);
    out
}

fn workflow_path_new(id: const u8[:], label: const u8[:]) -> WorkflowPath {
    var wp = WorkflowPath { .. };
    cpy48(wp.id, id);
    cpy64(wp.label, label);
    wp
}

fn workflow_result_new(output: const u8[:]) -> WorkflowResult {
    var res = WorkflowResult { .. };
    cpy384(res.output, output);
    res
}

fn with_duration(res: WorkflowResult, ms: i64) -> WorkflowResult {
    WorkflowResult { has_duration: true, duration_ms: max(0, ms), ..res }
}

fn with_result_path(res: WorkflowResult, path: const u8[:]) -> WorkflowResult {
    var out = res;
    out.has_path = path.len > 0;
    cpy48(out.path, path);
    out
}

fn new(title: const u8[:], description: const u8[:], steps: const WorkflowStep[:], paths: const WorkflowPath[:]) -> AiWorkflow {
    var st = AiWorkflow {
        visible: true,
        query_editor: kui::editor_new("wf-catalog-search", kui::InputMode.Combobox, ""),
        ..
    };
    cpy96(st.title, title);
    cpy160(st.description, description);
    st.steps = clone_steps(steps);
    st.paths = clone_paths(paths);
    if st.paths.len > 0 {
        st.has_selected_path = true;
        cpy48(st.selected_path, st.paths[0].id);
    }
    st
}

fn with_catalog(st: AiWorkflow, catalog: const WorkflowStep[:]) -> AiWorkflow {
    var out = st;
    out.catalog = clone_steps(catalog);
    out
}

fn with_simulated(st: AiWorkflow, simulated: bool) -> AiWorkflow {
    AiWorkflow { simulated: simulated, ..st }
}

fn set_visible(st: AiWorkflow&, visible: bool) {
    st.visible = visible;
}

fn step_is_active(st: const AiWorkflow&, s: const WorkflowStep&) -> bool {
    !s.has_path || (st.has_selected_path && s.path == st.selected_path)
}

fn stop(st: AiWorkflow&) {
    st.running = false;
    if st.has_pending {
        let req_id = st.pending_id;
        let idx = st.pending_idx;
        st.has_pending = false;
        st.pending_idx = -1;
        if idx >= 0 && idx < st.steps.len {
            st.steps[idx].status = WorkflowStatus.Idle;
        }
        st.last_event = WorkflowEvent {
            kind: WorkflowEventKind.Cancel,
            request_id: req_id,
            ..
        };
    }
}

fn set_loading(st: AiWorkflow&, loading: bool) {
    if loading != st.loading {
        if loading {
            stop(st);
            st.menu_open = false;
        }
        st.loading = loading;
    }
}

fn set_steps(st: AiWorkflow&, steps: const WorkflowStep[:]) {
    stop(st);
    st.steps = clone_steps(steps);
    st.completed = false;
    st.latest_result = -1;
    if st.paths.len > 0 {
        st.has_selected_path = true;
        cpy48(st.selected_path, st.paths[0].id);
    } else {
        st.has_selected_path = false;
        st.selected_path.resize(0);
    }
    st.menu_open = false;
}

fn wf_advance(st: AiWorkflow&, rm: bool) {
    if !st.running || st.has_pending { return; }
    var next: i64 = -1;
    var i: i64 = 0;
    while i < st.steps.len {
        if step_is_active(st, st.steps[i]) && st.steps[i].status == WorkflowStatus.Idle {
            next = i;
            break;
        }
        i += 1;
    }
    if next < 0 {
        st.running = false;
        i = 0;
        while i < st.steps.len {
            if st.steps[i].status == WorkflowStatus.Idle {
                st.steps[i].status = WorkflowStatus.Skipped;
            }
            i += 1;
        }
        st.completed = true;
        st.last_event = WorkflowEvent {
            kind: WorkflowEventKind.Completed,
            success: true,
            ..
        };
        return;
    }
    st.serial += 1;
    st.has_pending = true;
    st.pending_id = st.serial;
    st.pending_idx = next;
    st.rail.restart(rm);
    st.steps[next].status = WorkflowStatus.Running;
    var ev = WorkflowEvent {
        kind: WorkflowEventKind.RunStep,
        request_id: st.serial,
        attempt: st.attempt + 1,
        ..
    };
    cpy48(ev.step_id, st.steps[next].id);
    st.last_event = ev;
}

fn start(st: AiWorkflow&, rm: bool = false) {
    if st.running || st.steps.len == 0 || st.loading { return; }
    st.menu_open = false;
    var i: i64 = 0;
    while i < st.steps.len {
        st.steps[i].status = WorkflowStatus.Idle;
        st.steps[i].has_output = false;
        st.steps[i].output.resize(0);
        st.steps[i].has_error = false;
        st.steps[i].error.resize(0);
        st.steps[i].has_duration = false;
        st.steps[i].duration_ms = 0;
        i += 1;
    }
    st.running = true;
    st.completed = false;
    st.latest_result = -1;
    st.attempt = 0;
    st.has_pending = false;
    st.pending_idx = -1;
    wf_advance(st, rm);
}

fn wf_fail(st: AiWorkflow&, index: i64, error: const u8[:]) {
    st.running = false;
    if index >= 0 && index < st.steps.len {
        st.steps[index].status = WorkflowStatus.Failed;
        st.steps[index].has_error = true;
        cpy160(st.steps[index].error, error);
    }
    st.last_event = WorkflowEvent {
        kind: WorkflowEventKind.Completed,
        success: false,
        ..
    };
}

fn resolve_ok(st: AiWorkflow&, id: u64, res: const WorkflowResult&, zh: bool = false, rm: bool = false) -> bool {
    if !st.has_pending || st.pending_id != id { return false; }
    let index = st.pending_idx;
    st.has_pending = false;
    st.pending_idx = -1;
    if index < 0 || index >= st.steps.len { return false; }

    if st.steps[index].kind == WorkflowKind.Branch {
        var valid = false;
        if res.has_path {
            var pi: i64 = 0;
            while pi < st.paths.len {
                if st.paths[pi].id == res.path { valid = true; break; }
                pi += 1;
            }
        }
        if !valid {
            wf_fail(st, index, if zh { "工作流分支无效" } else { "Unknown workflow path" });
            return true;
        }
        st.has_selected_path = true;
        cpy48(st.selected_path, res.path);
    }

    st.steps[index].status = WorkflowStatus.Done;
    st.steps[index].has_output = res.output.len > 0;
    cpy384(st.steps[index].output, res.output);
    st.steps[index].has_duration = res.has_duration;
    st.steps[index].duration_ms = res.duration_ms;
    st.steps[index].has_error = false;
    st.steps[index].error.resize(0);
    st.latest_result = index;
    st.result_height = 0.0;
    st.result.restart(rm);
    st.attempt = 0;
    wf_advance(st, rm);
    true
}

fn resolve_err(st: AiWorkflow&, id: u64, error: const u8[:]) -> bool {
    if !st.has_pending || st.pending_id != id { return false; }
    let index = st.pending_idx;
    st.has_pending = false;
    st.pending_idx = -1;
    wf_fail(st, index, error);
    true
}

fn retry(st: AiWorkflow&, rm: bool = false) {
    if st.running { return; }
    var i: i64 = 0;
    while i < st.steps.len {
        if st.steps[i].status == WorkflowStatus.Failed {
            if st.steps[i].has_path {
                st.has_selected_path = true;
                cpy48(st.selected_path, st.steps[i].path);
            }
            st.steps[i].status = WorkflowStatus.Idle;
            st.steps[i].has_error = false;
            st.steps[i].error.resize(0);
            st.attempt += 1;
            st.running = true;
            wf_advance(st, rm);
            return;
        }
        i += 1;
    }
}

fn remove_step(st: AiWorkflow&, index: i64) {
    if st.running || index < 0 || index >= st.steps.len { return; }
    if st.steps[index].kind == WorkflowKind.Trigger { return; }
    st.latest_result = -1;
    st.completed = false;
    let was_branch = st.steps[index].kind == WorkflowKind.Branch;
    var next: WorkflowStep[>..] = [];
    var i: i64 = 0;
    while i < st.steps.len {
        if i != index {
            if !was_branch || !st.steps[i].has_path {
                next.push(st.steps[i]);
            }
        }
        i += 1;
    }
    st.steps.resize(next.len, WorkflowStep { .. });
    i = 0;
    while i < next.len { st.steps[i] = next[i]; i += 1; }
    st.last_event = WorkflowEvent { kind: WorkflowEventKind.Changed, .. };
}

fn add_catalog_step(st: AiWorkflow&, cat_idx: i64) {
    if st.running || cat_idx < 0 || cat_idx >= st.catalog.len { return; }
    var step = st.catalog[cat_idx];
    let is_trig = step.kind == WorkflowKind.Trigger;
    let is_empty = st.steps.len == 0;
    if is_trig != is_empty { return; }
    st.serial += 1;
    let new_id = str(step.id, "-", st.serial);
    cpy48(step.id, new_id);
    var has_branch = false;
    var i: i64 = 0;
    while i < st.steps.len {
        if st.steps[i].kind == WorkflowKind.Branch { has_branch = true; break; }
        i += 1;
    }
    if has_branch && st.has_selected_path {
        step.has_path = true;
        cpy48(step.path, st.selected_path);
    }
    st.steps.push(step);
    st.completed = false;
    st.menu_open = false;
    st.last_event = WorkflowEvent { kind: WorkflowEventKind.Changed, .. };
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    let lim = hay.len - needle.len;
    while i <= lim {
        var matched = true;
        var j: i64 = 0;
        while j < needle.len {
            var a = hay[i + j];
            var b = needle[j];
            if a >= 'A' && a <= 'Z' { a += 32; }
            if b >= 'A' && b <= 'Z' { b += 32; }
            if a != b { matched = false; break; }
            j += 1;
        }
        if matched { return true; }
        i += 1;
    }
    false
}

fn trim_ascii(s: const u8[:]) -> const u8[:] {
    var a: i64 = 0;
    var b = s.len;
    while a < b && (s[a] == ' ' || s[a] == 9 || s[a] == 10 || s[a] == 13) { a += 1; }
    while b > a && (s[b - 1] == ' ' || s[b - 1] == 9 || s[b - 1] == 10 || s[b - 1] == 13) { b -= 1; }
    s[a..b]
}

fn catalog_choices(st: const AiWorkflow&, empty_only: bool) -> i64[>..] {
    var out: i64[>..] = [];
    let q = if empty_only { "" } else { trim_ascii(st.query_editor.text_value()) };
    var i: i64 = 0;
    while i < st.catalog.len {
        let step = st.catalog[i];
        let available = if empty_only {
            step.kind == WorkflowKind.Trigger
        } else {
            (step.kind == WorkflowKind.Trigger) == (st.steps.len == 0)
        };
        if available {
            if q.len == 0
                || contains_ci(step.title, q)
                || contains_ci(step.app, q)
                || contains_ci(step.detail, q) {
                out.push(i);
            }
        }
        i += 1;
    }
    out
}

fn wf_brand_mark(app: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..48] = [];
    var i: i64 = 0;
    while i < app.len && lower.len < 48 {
        let b = app[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "gmail" { return kui::BrandMark.Gmail, true; }
    if lower == "slack" { return kui::BrandMark.Slack, true; }
    if lower == "linear" { return kui::BrandMark.Linear, true; }
    if lower == "notion" { return kui::BrandMark.Notion, true; }
    if lower == "kense" { return kui::BrandMark.Kense, true; }
    if lower == "claude" || (lower.len >= 7 && lower[0..7] == "claude ") { return kui::BrandMark.Claude, true; }
    if lower == "openai" || (lower.len >= 4 && lower[0..4] == "gpt-") { return kui::BrandMark.OpenAi, true; }
    return kui::BrandMark.Kense, false;
}

fn app_mark_fallback(s: const WorkflowStep&) -> kui::Glyph, kgpui::Hsla {
    if s.app == "Gmail" { return kui::Glyph.Comment, kui_ui::rgb(0xd25046); }
    if s.app == "Slack" { return kui::Glyph.Comment, kui_ui::rgb(0x9966b1); }
    if s.app == "Linear" { return kui::Glyph.Slash, kui_ui::rgb(0x7774cb); }
    match s.kind {
        Trigger => { return kui::Glyph.Comment, kui_ui::rgb(0xb96043); },
        Ai => { return kui::Glyph.Bulb, kui_ui::rgb(0x8e69bd); },
        Branch => { return kui::Glyph.Down, kui_ui::rgb(0x318a80); },
        Action => { return kui::Glyph.Arrow, kui_ui::rgb(0x5d80b9); },
    }
}

fn kind_label(ui: const kui_ui::Ui&, k: WorkflowKind) -> const u8[:] {
    match k {
        Trigger => kui::tr(ui, "Trigger", "触发器"),
        Ai => kui::tr(ui, "AI step", "AI 步骤"),
        Branch => kui::tr(ui, "Branch", "分支"),
        Action => kui::tr(ui, "Action", "操作"),
    }
}

fn status_label(ui: const kui_ui::Ui&, s: WorkflowStatus) -> const u8[:] {
    match s {
        Idle => kui::tr(ui, "Ready", "待执行"),
        Running => kui::tr(ui, "Running", "运行中"),
        Done => kui::tr(ui, "Done", "完成"),
        Failed => kui::tr(ui, "Failed", "失败"),
        Skipped => kui::tr(ui, "Skipped", "已跳过"),
    }
}

fn format_elapsed(ms: i64) -> u8[..16] {
    var out: u8[..16] = [];
    let s = if ms < 1000 {
        str(ms, "ms")
    } else {
        let d = (ms + 50) / 100;
        str(d / 10, ".", d % 10, "s")
    };
    var i: i64 = 0;
    while i < min(s.len, 16) { out.push(s[i]); i += 1; }
    out
}

fn render_catalog_view(
    st: const AiWorkflow&,
    ui: kui_ui::Ui&,
    empty_mode: bool,
    p: kui::Paint,
    r: f32,
) -> kui_ui::El {
    let opt_base = kui_ui::eid_hash("workflow-option");
    let indices = catalog_choices(st, empty_mode);
    var box = kui_ui::div(ui)
        .w_full()
        .gap(3.0)
        .p(6.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col();

    if !empty_mode {
        let ph = kui::tr(ui, "Search steps…", "搜索步骤…");
        box = box.child(
            kui_ui::div(ui)
                .w_full()
                .h(34.0)
                .px_pad(7.0)
                .gap(8.0)
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .child(kui_ui::div(ui).size(14.0).flex_none().child(kui::glyph_icon(ui, kui::Glyph.Search, 14.0, p.faint)))
                .child(
                    kui::input_line(
                        ui,
                        st.query_editor,
                        ph,
                        13.0,
                        30.0,
                        p.ink,
                        p.faint,
                        p.bright.opacity(0.18),
                    )
                )
        );
    }

    if indices.len == 0 {
        box = box.child(
            kui_ui::div(ui).px_pad(8.0).py_pad(4.0).child(
                kui_ui::text_el(ui, kui::tr(ui, "No matching steps", "没有匹配的步骤")).text_size(12.0).text_color(p.secondary)
            )
        );
    }

    var row_i: i64 = 0;
    while row_i < indices.len {
        let cat_idx = indices[row_i];
        let step = st.catalog[cat_idx];
        let bm, has_bm = wf_brand_mark(step.app);
        let fb_gl, fb_col = app_mark_fallback(step);
        let icon_el = if has_bm {
            kui::brand_mark_el(ui, bm, 16.0, p.ink)
        } else {
            kui::glyph_icon(ui, fb_gl, 16.0, fb_col)
        };
        let active_opt = !empty_mode && st.menu_index == row_i;
        box = box.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(opt_base, cat_idx))
                .role(kgpui::Role.Button)
                .aria_label(step.title)
                .tab_index(0)
                .w_full()
                .h(34.0)
                .px_pad(8.0)
                .rounded(5.0)
                .bg(if active_opt { p.hover } else { kgpui::transparent_black() })
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .gap(8.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::div(ui).size(16.0).flex_none().flex_row().items_center().justify_center().child(icon_el))
                .child(kui_ui::text_el(ui, step.title).flex_1().min_w(0.0).text_size(13.0).text_color(p.ink).truncate())
                .child(kui_ui::text_el(ui, kind_label(ui, step.kind)).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        );
        row_i += 1;
    }
    box
}

fn render(st: AiWorkflow&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let motion = st.visible && !rm;

    let run_id = kui_ui::eid_hash("workflow-run");
    let add_id = kui_ui::eid_hash("workflow-add");
    let retry_id = kui_ui::eid_hash("workflow-retry");
    let path_base = kui_ui::eid_hash("workflow-path");
    let rem_base = kui_ui::eid_hash("workflow-remove");
    let opt_base = kui_ui::eid_hash("workflow-option");
    let res_inner_id = kui_ui::eid_hash("workflow-latest-res");

    st.last_event = WorkflowEvent {};

    // Process Combobox search editor input when catalog menu is open
    if st.menu_open {
        let ev = st.query_editor.handle_input(ui);
        let choices = catalog_choices(st, false);
        if ev == kui::EditEvent.Changed {
            st.menu_index = 0;
        } else if ev == kui::EditEvent.NavigateDown {
            if choices.len > 0 { st.menu_index = (st.menu_index + 1) % choices.len; }
        } else if ev == kui::EditEvent.NavigateUp {
            if choices.len > 0 { st.menu_index = (st.menu_index + choices.len - 1) % choices.len; }
        } else if ev == kui::EditEvent.Submitted {
            if choices.len > 0 {
                let idx = min(st.menu_index, choices.len - 1);
                add_catalog_step(st, choices[idx]);
                ui.set_focus(add_id);
            }
        } else if ev == kui::EditEvent.Cancelled {
            st.menu_open = false;
            ui.set_focus(add_id);
        } else if ui.key_pressed_named("Escape") {
            st.menu_open = false;
            ui.set_focus(add_id);
        }
    }

    // Handle Run/Stop, Retry, Add menu toggle
    let run_disabled = st.steps.len == 0 || st.loading;
    if ui.was_clicked(run_id) && !run_disabled {
        if st.running { stop(st); } else { start(st, rm); }
    }
    if ui.was_clicked(retry_id) && !st.running {
        retry(st, rm);
    }
    if ui.was_clicked(add_id) && !st.running && !st.loading {
        if st.menu_open {
            st.menu_open = false;
            ui.set_focus(add_id);
        } else {
            st.query_editor.set_text("");
            st.menu_index = 0;
            st.menu_open = true;
            ui.set_focus(st.query_editor.id);
        }
    }

    // Branch path clicks & roving keyboard navigation
    if !st.running && st.paths.len > 0 {
        var pi: i64 = 0;
        while pi < st.paths.len {
            let pid = kui_ui::eid_index(path_base, pi);
            if ui.was_clicked(pid) {
                st.has_selected_path = true;
                cpy48(st.selected_path, st.paths[pi].id);
            }
            if ui.is_focused(pid) {
                var next_pi: i64 = -1;
                if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
                    next_pi = (pi + st.paths.len - 1) % st.paths.len;
                } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
                    next_pi = (pi + 1) % st.paths.len;
                } else if ui.key_pressed_named("Home") {
                    next_pi = 0;
                } else if ui.key_pressed_named("End") {
                    next_pi = st.paths.len - 1;
                } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
                    next_pi = pi;
                }
                if next_pi >= 0 {
                    st.has_selected_path = true;
                    cpy48(st.selected_path, st.paths[next_pi].id);
                    ui.set_focus(kui_ui::eid_index(path_base, next_pi));
                    break;
                }
            }
            pi += 1;
        }
    }

    // Step remove button clicks
    if !st.running {
        var si: i64 = 0;
        while si < st.steps.len {
            let rid = kui_ui::eid_child(rem_base, st.steps[si].id);
            if ui.was_clicked(rid) {
                remove_step(st, si);
                break;
            }
            si += 1;
        }
    }

    // Catalog option clicks (works both in floating popover and empty trigger chooser)
    if !st.running && (st.menu_open || (!st.loading && st.steps.len == 0)) {
        var ci: i64 = 0;
        while ci < st.catalog.len {
            if ui.was_clicked(kui_ui::eid_index(opt_base, ci)) {
                let was_open = st.menu_open;
                add_catalog_step(st, ci);
                if was_open { ui.set_focus(add_id); }
                break;
            }
            ci += 1;
        }
    }

    // Measure latest result height for reveal animation
    let measured_rh = ui.bounds_of(res_inner_id).size.height;
    if measured_rh > 0.0 && abs(measured_rh - st.result_height) > 0.5 {
        st.result_height = measured_rh;
    }

    // Rail pulse & result reveal clocks
    var pulse: f32 = 1.0;
    if st.running && motion {
        let rt, r_anim = st.rail.time(0.24, rm);
        if r_anim { ui.request_animation_frame(); }
        pulse = kui_ui::clamp01(rt / 0.24);
    }
    var reveal: f32 = 1.0;
    if motion && st.latest_result >= 0 {
        let et, e_anim = st.result.time(0.24, rm);
        if e_anim { ui.request_animation_frame(); }
        reveal = kui_ui::ease(kui_ui::clamp01(et / 0.24));
    }

    let compact = ui.viewport_w < 510.0;
    let row_h: f32 = if compact { 44.0 } else { 35.0 };

    // Collect active step indices
    var active_idxs: i64[>..] = [];
    var idx: i64 = 0;
    while idx < st.steps.len {
        if step_is_active(st, st.steps[idx]) {
            active_idxs.push(idx);
        }
        idx += 1;
    }

    // Render step list
    var list = kui_ui::div(ui)
        .id("workflow-steps")
        .role(kgpui::Role.List)
        .w_full()
        .px_pad(8.0)
        .py_pad(7.0)
        .flex_col();

    var ai: i64 = 0;
    while ai < active_idxs.len {
        let si = active_idxs[ai];
        let step = st.steps[si];
        let status_txt = status_label(ui, step.status);
        let bm, has_bm = wf_brand_mark(step.app);
        let fb_gl, fb_col = app_mark_fallback(step);
        let app_icon = if has_bm {
            kui::brand_mark_el(ui, bm, 16.0, p.ink)
        } else {
            kui::glyph_icon(ui, fb_gl, 16.0, fb_col)
        };

        var entry = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(kui_ui::eid_hash("workflow-entry"), step.id))
            .role(kgpui::Role.ListItem)
            .aria_label(str(step.title, " · ", step.app, " · ", status_txt))
            .relative()
            .w_full()
            .flex_col();

        // Connector rail to next active step with fill + 5px traveling pulse dot
        if ai + 1 < active_idxs.len {
            let next_st = st.steps[active_idxs[ai + 1]].status;
            let receiving = next_st == WorkflowStatus.Running;
            let fill: f32 = if receiving { pulse } else if next_st == WorkflowStatus.Done { 1.0 } else { 0.0 };
            var rail = kui_ui::div(ui)
                .absolute()
                .left(16.5)
                .top(row_h * 0.5)
                .bottom(-row_h * 0.5)
                .w(1.0)
                .bg(p.line)
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(0.0)
                        .top(0.0)
                        .w_full()
                        .h_pct(fill)
                        .bg(p.faint.opacity(0.74))
                );
            if receiving && motion && pulse < 1.0 {
                rail = rail.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(-2.0)
                        .top(pulse * row_h)
                        .mt(-2.0)
                        .size(5.0)
                        .rounded_full()
                        .bg(p.bright)
                );
            }
            entry = entry.child(rail);
        }

        // Title + detail (stacked on compact < 510px)
        var label_el = kui_ui::div(ui).flex_1().min_w(0.0);
        if compact {
            label_el = label_el.flex_col()
                .child(kui_ui::text_el(ui, step.title).text_size(13.0).font_medium().text_color(p.ink).truncate());
            if step.detail.len > 0 {
                label_el = label_el.child(kui_ui::text_el(ui, step.detail).text_size(11.0).text_color(p.faint).truncate());
            }
        } else {
            label_el = label_el.flex_row().items_center().gap(7.0)
                .child(kui_ui::text_el(ui, step.title).flex_none().text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap());
            if step.detail.len > 0 {
                label_el = label_el.child(kui_ui::text_el(ui, step.detail).min_w(0.0).text_size(11.0).text_color(p.faint).truncate());
            }
        }

        // Status node (Done/Failed/Running) — Failed text uses p.secondary, Alert icon p.danger
        var status_node = kui_ui::div(ui)
            .w(if compact { 57.0 } else { 70.0 })
            .flex_none()
            .flex_row()
            .items_center()
            .justify_end()
            .gap(4.0);
        match step.status {
            Done => {
                let dtxt: u8[..16] = if step.has_duration { format_elapsed(step.duration_ms) } else { [] };
                status_node = status_node
                    .child(kui::glyph_icon(ui, kui::Glyph.Check, 12.0, p.success))
                    .child(kui_ui::text_el(ui, if dtxt.len > 0 { dtxt } else { status_txt }).text_size(11.0).text_color(p.secondary).whitespace_nowrap());
            },
            Failed => {
                status_node = status_node
                    .child(kui::glyph_icon(ui, kui::Glyph.Alert, 12.0, p.danger))
                    .child(kui_ui::text_el(ui, status_txt).text_size(11.0).text_color(p.secondary).whitespace_nowrap());
            },
            Running => {
                status_node = status_node
                    .child(kui_ui::div(ui).size(5.0).rounded_full().bg(p.bright))
                    .child(kui_ui::text_el(ui, status_txt).text_size(11.0).text_color(p.secondary).whitespace_nowrap());
            },
            _ => {},
        }

        var rem_slot = kui_ui::div(ui).size(20.0).flex_none();
        if !st.running && step.kind != WorkflowKind.Trigger {
            rem_slot = rem_slot.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(rem_base, step.id))
                    .role(kgpui::Role.Button)
                    .aria_label(str(kui::tr(ui, "Remove", "移除"), " ", step.title))
                    .tab_index(0)
                    .size(20.0)
                    .rounded(4.0)
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Close, 11.0, p.faint))
            );
        }

        entry = entry.child(
            kui_ui::div(ui)
                .w_full()
                .h(row_h)
                .px_pad(8.0)
                .gap(10.0)
                .rounded(r)
                .hover_bg(p.hover.opacity(0.32))
                .flex_row()
                .items_center()
                .child(
                    kui_ui::div(ui)
                        .relative()
                        .size(18.0)
                        .flex_none()
                        .rounded(4.0)
                        .bg(p.panel)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(app_icon)
                )
                .child(label_el)
                .child(status_node)
                .child(rem_slot)
        );

        // Multiline step output with reveal animation for latest result
        if step.has_output && step.output.len > 0 {
            let animating = st.latest_result == si && reveal < 1.0;
            var content = kui_ui::div(ui)
                .when(st.latest_result == si) { it.id_u64(res_inner_id) }
                .w_full()
                .flex_none()
                .pt(2.0)
                .pb(10.0)
                .gap(2.0)
                .flex_col();
            var lstart: i64 = 0;
            var lno: i64 = 0;
            var k: i64 = 0;
            while k <= step.output.len {
                if k == step.output.len || step.output[k] == 10 {
                    let line = step.output[lstart..k];
                    if line.len > 0 {
                        var t = kui_ui::text_el(ui, line)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(if lno == 0 { p.ink } else { p.secondary });
                        if lno == 0 { t = t.font_medium(); }
                        content = content.child(t);
                    }
                    lno += 1;
                    lstart = k + 1;
                }
                k += 1;
            }
            var res_wrap = kui_ui::div(ui).ml(36.0).mr(8.0).flex_col();
            if animating {
                res_wrap = res_wrap.opacity(reveal).overflow_hidden();
                if st.result_height > 0.0 {
                    res_wrap = res_wrap.max_h(st.result_height * reveal);
                }
            }
            entry = entry.child(res_wrap.child(content));
        }

        // Step error row + Tone::Surface Retry button
        if step.has_error && step.error.len > 0 {
            let retry_lbl = kui::tr(ui, "Retry", "重试");
            entry = entry.child(
                kui_ui::div(ui)
                    .ml(36.0)
                    .mr(8.0)
                    .mb(7.0)
                    .gap(6.0)
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, step.error).flex_1().min_w(0.0).text_size(12.0).text_color(p.danger))
                    .child(
                        kui_ui::div(ui)
                            .id_u64(retry_id)
                            .role(kgpui::Role.Button)
                            .aria_label(retry_lbl)
                            .tab_index(0)
                            .h(23.0)
                            .px_pad(8.0)
                            .flex_none()
                            .rounded(5.0)
                            .bg(p.panel)
                            .hover_bg(p.hover)
                            .flex_row()
                            .items_center()
                            .cursor_pointer()
                            .focus_ring(p.focus)
                            .child(kui_ui::text_el(ui, retry_lbl).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
                    )
            );
        }

        // Branch path tabs
        if step.kind == WorkflowKind.Branch && st.paths.len > 0 {
            var tabs = kui_ui::div(ui)
                .role(kgpui::Role.TabList)
                .pl(34.0)
                .pr(8.0)
                .pb(3.0)
                .gap(4.0)
                .flex_row()
                .flex_wrap()
                .items_center();
            var pi: i64 = 0;
            while pi < st.paths.len {
                let wp = st.paths[pi];
                let sel = st.has_selected_path && st.selected_path == wp.id;
                tabs = tabs.child(
                    kui_ui::div(ui)
                        .id_u64(kui_ui::eid_index(path_base, pi))
                        .role(kgpui::Role.Tab)
                        .aria_label(wp.label)
                        .selected(sel)
                        .tab_index(if st.running { -1 } else if sel { 0 } else { -1 })
                        .h(23.0)
                        .px_pad(7.0)
                        .flex_none()
                        .rounded(5.0)
                        .bg(if sel { p.hover } else { kgpui::transparent_black() })
                        .when(!st.running) { it.hover_bg(p.hover).cursor_pointer().focus_ring(p.focus) }
                        .flex_row()
                        .items_center()
                        .child(kui_ui::text_el(ui, wp.label).text_size(11.0).font_medium().text_color(p.ink).whitespace_nowrap())
                );
                pi += 1;
            }
            entry = entry.child(tabs);
        }

        list = list.child(entry);
        ai += 1;
    }

    // Header Run / Stop / Run again button
    let run_lbl = if st.running { kui::tr(ui, "Stop", "停止") }
        else if st.completed { kui::tr(ui, "Run again", "重新运行") }
        else { kui::tr(ui, "Test run", "测试运行") };
    let run_gl = if st.running { kui::Glyph.Pause }
        else if st.completed { kui::Glyph.Redo }
        else { kui::Glyph.Play };

    let run_btn = kui_ui::div(ui)
        .id_u64(run_id)
        .role(kgpui::Role.Button)
        .aria_label(run_lbl)
        .tab_index(if run_disabled { -1 } else { 0 })
        .h(28.0)
        .px_pad(9.0)
        .gap(5.0)
        .flex_none()
        .rounded(6.0)
        .bg(p.bright)
        .opacity(if run_disabled { 0.42 } else { 1.0 })
        .when(!run_disabled) { it.hover_bg(kui::primary_hover(p, 0.12)).cursor_pointer().focus_ring(p.focus) }
        .flex_row()
        .items_center()
        .child(kui::glyph_icon(ui, run_gl, 12.0, p.inverse))
        .child(kui_ui::text_el(ui, run_lbl).text_size(12.0).font_medium().text_color(p.inverse).whitespace_nowrap());

    // Footer status text & Add button
    var total_ms: i64 = 0;
    var any_failed = false;
    ai = 0;
    while ai < active_idxs.len {
        let s = st.steps[active_idxs[ai]];
        if s.has_duration { total_ms += s.duration_ms; }
        if s.status == WorkflowStatus.Failed { any_failed = true; }
        ai += 1;
    }
    let tot_fmt = format_elapsed(total_ms);
    let foot_txt = if st.completed {
        str(kui::tr(ui, "Run complete", "运行完成"), " · ", tot_fmt)
    } else if st.running {
        str(kui::tr(ui, "Test run in progress", "正在测试运行"))
    } else if any_failed {
        str(kui::tr(ui, "Run failed", "运行失败"))
    } else if st.simulated {
        str(kui::tr(ui, "Simulated run", "模拟运行"))
    } else {
        str(active_idxs.len, " ", kui::tr(ui, "steps", "个步骤"))
    };

    var has_branch = false;
    idx = 0;
    while idx < st.steps.len {
        if st.steps[idx].kind == WorkflowKind.Branch { has_branch = true; break; }
        idx += 1;
    }
    var active_path_lbl: u8[..64] = [];
    if st.has_selected_path {
        var pi: i64 = 0;
        while pi < st.paths.len {
            if st.paths[pi].id == st.selected_path {
                cpy64(active_path_lbl, st.paths[pi].label);
                break;
            }
            pi += 1;
        }
    }
    let add_lbl = if has_branch && active_path_lbl.len > 0 {
        str(kui::tr(ui, "Add to", "添加到"), " ", active_path_lbl)
    } else {
        str(kui::tr(ui, "Add step", "添加步骤"))
    };

    let ready = !st.loading && st.steps.len > 0;
    var card = kui_ui::div(ui)
        .id("ai-workflow")
        .role(kgpui::Role.Group)
        .w_full()
        .max_w(640.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_h(55.0)
                .gap(8.0)
                .py_pad(9.0)
                .pl(16.0)
                .pr(12.0)
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .child(kui_ui::text_el(ui, st.title).text_size(13.0).line_height(19.0).font_medium().text_color(p.ink))
                        .child(kui_ui::text_el(ui, st.description).text_size(11.0).line_height(16.0).text_color(p.secondary))
                )
                .child(run_btn)
        );

    if ready {
        card = card.child(list);
    } else if st.loading {
        let skel_w: f32[5] = [0.52, 0.66, 0.43, 0.59, 0.48];
        var load_col = kui_ui::div(ui)
            .id("workflow-loading")
            .role(kgpui::Role.Status)
            .aria_label(kui::tr(ui, "Loading workflow", "正在加载工作流"))
            .w_full()
            .px_pad(16.0)
            .py_pad(10.0)
            .flex_col();
        var sk: i64 = 0;
        while sk < 5 {
            load_col = load_col.child(
                kui_ui::div(ui)
                    .w_full()
                    .h(row_h)
                    .gap(9.0)
                    .flex_row()
                    .items_center()
                    .child(kui_ui::div(ui).size(16.0).rounded(4.0).bg(p.line))
                    .child(kui_ui::div(ui).w_pct(skel_w[sk]).h(7.0).rounded(3.0).bg(p.line))
            );
            sk += 1;
        }
        card = card.child(load_col);
    } else {
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(16.0)
                .py_pad(12.0)
                .gap(8.0)
                .flex_col()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Choose a trigger", "选择触发器")).text_size(12.0).text_color(p.secondary))
                .child(render_catalog_view(st, ui, true, p, r))
        );
    }

    var footer = kui_ui::div(ui)
        .relative()
        .w_full()
        .min_h(44.0)
        .px_pad(12.0)
        .py_pad(5.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(4.0)
        .child(kui_ui::text_el(ui, foot_txt).text_size(11.0).text_color(p.faint).whitespace_nowrap());

    if ready && st.catalog.len > 0 {
        footer = footer.child(
            kui_ui::div(ui)
                .id_u64(add_id)
                .role(kgpui::Role.Button)
                .aria_label(add_lbl)
                .expanded(st.menu_open)
                .tab_index(if st.running { -1 } else { 0 })
                .h(27.0)
                .px_pad(7.0)
                .gap(4.0)
                .flex_none()
                .rounded(5.0)
                .when(!st.running) { it.hover_bg(p.hover).cursor_pointer().focus_ring(p.focus) }
                .flex_row()
                .items_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Plus, 12.0, p.secondary))
                .child(kui_ui::text_el(ui, add_lbl).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );
    }

    if st.menu_open {
        footer = footer.child(
            kui_ui::div(ui)
                .id("workflow-catalog-popover")
                .absolute()
                .right(8.0)
                .bottom(42.0)
                .w_pct(0.94)
                .max_w(300.0)
                .shadow_md()
                .z_index(40)
                .child(render_catalog_view(st, ui, false, p, r))
        );
    }

    card.child(footer)
}

var preview_states: AiWorkflow[>..] = [];

fn build_demo_steps(ui: const kui_ui::Ui&) -> WorkflowStep[..24] {
    var out: WorkflowStep[..24] = [];
    out.push(workflow_step_new("incoming", kui::tr(ui, "Receive request", "收到请求"), "Gmail", WorkflowKind.Trigger)
        .with_detail(kui::tr(ui, "Watch the support inbox", "监听支持收件箱")));
    out.push(workflow_step_new("classify", kui::tr(ui, "Classify request", "分类请求"), "Claude Sonnet 5.5", WorkflowKind.Ai)
        .with_detail(kui::tr(ui, "Identify urgency and topic", "识别紧急程度和主题")));
    out.push(workflow_step_new("route", kui::tr(ui, "Route request", "分流请求"), kui::tr(ui, "Condition", "条件"), WorkflowKind.Branch)
        .with_detail(kui::tr(ui, "Choose a path from the classification", "根据分类选择分支")));
    out.push(workflow_step_new("notify", kui::tr(ui, "Notify the team", "通知团队"), "Slack", WorkflowKind.Action)
        .with_detail(kui::tr(ui, "Send to #support-urgent", "发送到紧急支持频道"))
        .with_path("urgent"));
    out.push(workflow_step_new("task", kui::tr(ui, "Create a task", "创建任务"), "Linear", WorkflowKind.Action)
        .with_detail(kui::tr(ui, "Create in Support", "在支持项目中创建"))
        .with_path("urgent"));
    out.push(workflow_step_new("archive", kui::tr(ui, "Save for review", "保存待审核"), kui::tr(ui, "Inbox", "收件箱"), WorkflowKind.Action)
        .with_path("other"));
    out
}

fn build_demo_catalog(ui: const kui_ui::Ui&) -> WorkflowStep[..24] {
    var out: WorkflowStep[..24] = [];
    out.push(workflow_step_new("incoming", kui::tr(ui, "Receive request", "收到请求"), "Gmail", WorkflowKind.Trigger)
        .with_detail(kui::tr(ui, "Watch the support inbox", "监听支持收件箱")));
    out.push(workflow_step_new("schedule", kui::tr(ui, "On a schedule", "定时触发"), "KUI", WorkflowKind.Trigger));
    out.push(workflow_step_new("webhook", kui::tr(ui, "Receive a webhook", "接收 Webhook"), "HTTP", WorkflowKind.Trigger));
    out.push(workflow_step_new("note", kui::tr(ui, "Add a note", "添加备注"), "Notion", WorkflowKind.Action));
    out.push(workflow_step_new("update", kui::tr(ui, "Update a task", "更新任务"), "Linear", WorkflowKind.Action));
    out.push(workflow_step_new("reply", kui::tr(ui, "Draft a reply", "拟定回复"), "Kense", WorkflowKind.Ai));
    out
}

fn demo_step_dur_ms(id: const u8[:]) -> i64 {
    if id == "incoming" { return 386; }
    if id == "classify" { return 1126; }
    if id == "route" { return 280; }
    if id == "notify" { return 571; }
    if id == "task" { return 746; }
    395
}

fn demo_step_result(ui: const kui_ui::Ui&, id: const u8[:], dur_ms: i64) -> WorkflowResult {
    if id == "incoming" {
        return workflow_result_new(kui::tr(
            ui,
            "Login blocked after team migration\nNora Chen · support@example.test\nOur teammates cannot sign in since we moved to the new workspace.",
            "团队迁移后无法登录\nNora Chen · support@example.test\n迁入新工作区后，团队成员无法登录。",
        )).with_duration(dur_ms);
    }
    if id == "classify" {
        return workflow_result_new(kui::tr(
            ui,
            "Urgent · Account access · 96% confidence\nMultiple teammates are blocked from entering the workspace.",
            "紧急 · 账户访问 · 置信度 96%\n多名团队成员无法进入工作区。",
        )).with_duration(dur_ms);
    }
    if id == "route" {
        return workflow_result_new("").with_duration(dur_ms).with_result_path("urgent");
    }
    if id == "notify" {
        return workflow_result_new(kui::tr(
            ui,
            "#support-urgent\nLogin is blocked for several teammates. Please check the migration.",
            "#support-urgent\n多名成员无法登录，请检查工作区迁移。",
        )).with_duration(dur_ms);
    }
    if id == "task" {
        return workflow_result_new(kui::tr(
            ui,
            "SUP-241 · Investigate sign-in after migration\nPriority: Urgent · Support",
            "SUP-241 · 调查迁移后的登录问题\n优先级：紧急 · 支持",
        )).with_duration(dur_ms);
    }
    if id == "archive" {
        return workflow_result_new(kui::tr(ui, "Saved for the next support review", "已保存至下一次支持审核")).with_duration(dur_ms);
    }
    workflow_result_new(kui::tr(ui, "Sample action completed", "样例操作已完成")).with_duration(dur_ms)
}

fn build_demo_workflow(ui: const kui_ui::Ui&, is_zh: bool) -> AiWorkflow {
    var paths: WorkflowPath[>..] = [];
    paths.push(workflow_path_new("urgent", kui::tr(ui, "Urgent", "紧急")));
    paths.push(workflow_path_new("other", kui::tr(ui, "Other", "其他")));
    var st = new(
        kui::tr(ui, "Support triage", "支持工单分流"),
        kui::tr(ui, "Classify incoming requests and route urgent issues.", "分类收到的请求并分流紧急问题。"),
        build_demo_steps(ui),
        paths,
    )
    .with_catalog(build_demo_catalog(ui))
    .with_simulated(true);
    st.demo_zh = is_zh;
    st.demo_scenario = 0;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let _slot_idx = ui.preview_slot;
    while preview_states.len <= _slot_idx { preview_states.push(AiWorkflow { .. }); }
    let g_demo .= preview_states[_slot_idx];
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let scen_base = kui_ui::eid_hash("wf-demo-scen");

    if kui_ui::begin_demo(ui, "demo:ai_workflow:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_workflow(ui, is_zh);
    }

    // Handle demo scenario clicks (0=Passes, 1=Fails, 2=Loading, 3=Empty)
    var sc: i64 = 0;
    while sc < 4 {
        if ui.was_clicked(kui_ui::eid_index(scen_base, sc)) {
            g_demo.demo_scenario = sc;
            g_demo.demo_failed_once = false;
            g_demo.demo_req_id = 0;
            if sc == 2 {
                set_loading(g_demo, true);
            } else if sc == 3 {
                set_loading(g_demo, false);
                var empty_s: WorkflowStep[>..] = [];
                set_steps(g_demo, empty_s);
            } else {
                set_loading(g_demo, false);
                set_steps(g_demo, build_demo_steps(ui));
                start(g_demo, rm);
            }
        }
        sc += 1;
    }

    // Advance simulated pending step
    if g_demo.has_pending {
        if g_demo.demo_req_id != g_demo.pending_id {
            g_demo.demo_req_id = g_demo.pending_id;
            g_demo.demo_req_at = now;
            let pidx = g_demo.pending_idx;
            g_demo.demo_req_dur_ms = if pidx >= 0 && pidx < g_demo.steps.len {
                demo_step_dur_ms(g_demo.steps[pidx].id)
            } else { 350 };
        }
        if now - g_demo.demo_req_at >= g_demo.demo_req_dur_ms / 1000.0 || rm {
            let rid = g_demo.pending_id;
            let pidx = g_demo.pending_idx;
            let step_id = if pidx >= 0 && pidx < g_demo.steps.len { g_demo.steps[pidx].id } else { [] };
            let should_fail = g_demo.demo_scenario == 1 && step_id == "task" && !g_demo.demo_failed_once;
            if should_fail {
                g_demo.demo_failed_once = true;
                let _ = resolve_err(g_demo, rid, kui::tr(ui, "Linear rate limit reached. Retry to continue.", "已达到 Linear 速率限制，请重试。"));
            } else {
                let res = demo_step_result(ui, step_id, g_demo.demo_req_dur_ms);
                let _ = resolve_ok(g_demo, rid, res, is_zh, rm);
            }
            if g_demo.has_pending { ui.request_animation_frame(); }
        } else {
            ui.request_animation_frame();
        }
    }

    let card = render(g_demo, ui);
    if g_demo.has_pending && g_demo.demo_req_id != g_demo.pending_id {
        g_demo.demo_req_id = g_demo.pending_id;
        g_demo.demo_req_at = now;
        let pidx = g_demo.pending_idx;
        g_demo.demo_req_dur_ms = if pidx >= 0 && pidx < g_demo.steps.len {
            demo_step_dur_ms(g_demo.steps[pidx].id)
        } else { 350 };
        ui.request_animation_frame();
    }

    var scen_row = kui_ui::div(ui).flex_row().flex_wrap().justify_center().gap(6.0);
    sc = 0;
    while sc < 4 {
        let lbl = if sc == 0 { kui::tr(ui, "Passes", "通过") }
            else if sc == 1 { kui::tr(ui, "Fails", "失败") }
            else if sc == 2 { kui::tr(ui, "Loading", "加载中") }
            else { kui::tr(ui, "Empty", "空状态") };
        let active = g_demo.demo_scenario == sc;
        scen_row = scen_row.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(scen_base, sc))
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .selected(active)
                .h(30.0)
                .px_pad(11.0)
                .flex_none()
                .rounded(r)
                .bg(if active { p.bright } else { p.panel })
                .border_1()
                .border_color(if active { p.bright } else { p.line })
                .hover_bg(if active { kui::primary_hover(p, 0.12) } else { p.hover })
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, lbl).text_size(12.5).font_medium().text_color(if active { p.inverse } else { p.ink }).whitespace_nowrap())
        );
        sc += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 14.0 })
        .flex_col()
        .items_center()
        .justify_center()
        .gap(12.0)
        .child(scen_row)
        .child(kui_ui::div(ui).w_full().max_w(522.0).child(card))
}
