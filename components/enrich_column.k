// EnrichColumn — Host-driven concurrent enrichment queue for an editable table column with real Input & Textarea editors.
// Source-to-source pure-K port of KUI `registry/src/components/enrich_column.rs` & `extra_story/inputs.rs`.

namespace kui_enrich_column;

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
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.field;
import primitives.editor;
import primitives.brand_mark;
import components.input;
import components.textarea;

enum EnrichStatus {
    Idle,
    Queued,
    Running,
    Done,
    Failed,
    Review,
}

enum EnrichEvent {
    None,
    Requested,
    Cancelled,
    Changed,
    OpenSource,
}

struct EnrichRow {
    id: u8[..48] = [],
    name: u8[..64] = [],
    domain: u8[..64] = [],
}

struct EnrichSource {
    label: u8[..64] = [],
    href: u8[..128] = [],
}

struct EnrichResult {
    value: u8[..256] = [],
    has_source: bool = false,
    source: EnrichSource = EnrichSource {},
}

fn c48(dst: u8[..48]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 48); if n > 0 { dst.append(src[0..n]); } }
fn c64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }
fn c128(dst: u8[..128]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 128); if n > 0 { dst.append(src[0..n]); } }
fn c256(dst: u8[..256]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 256); if n > 0 { dst.append(src[0..n]); } }
fn c512(dst: u8[..512]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 512); if n > 0 { dst.append(src[0..n]); } }

fn row_new(id: const u8[:], name: const u8[:]) -> EnrichRow {
    var r = EnrichRow {};
    c48(r.id, id);
    c64(r.name, name);
    r
}

fn with_domain(r: EnrichRow, domain: const u8[:]) -> EnrichRow {
    var out = r;
    c64(out.domain, domain);
    out
}

fn source_new(label: const u8[:], href: const u8[:]) -> EnrichSource {
    var s = EnrichSource {};
    c64(s.label, label);
    c128(s.href, href);
    s
}

fn result_new(val: const u8[:]) -> EnrichResult {
    var r = EnrichResult {};
    c256(r.value, val);
    r
}

fn with_source(r: EnrichResult, src: EnrichSource) -> EnrichResult {
    EnrichResult { has_source: true, source: src, ..r }
}

fn row_eq(a: const EnrichRow&, b: const EnrichRow&) -> bool {
    a.id == b.id && a.name == b.name && a.domain == b.domain
}

fn set_text_if_changed(f: kui::Field&, text: const u8[:]) {
    if f.value() != text { f.set_value(text); }
}

fn brand_for_company(name: const u8[:]) -> kui::BrandMark, bool {
    if name == "Linear" { return kui::BrandMark.Linear, true; }
    if name == "Vercel" { return kui::BrandMark.Vercel, true; }
    if name == "Notion" { return kui::BrandMark.Notion, true; }
    if name == "Figma" { return kui::BrandMark.Figma, true; }
    if name == "Stripe" { return kui::BrandMark.Stripe, true; }
    if name == "Supabase" { return kui::BrandMark.Supabase, true; }
    if name == "Retool" { return kui::BrandMark.Retool, true; }
    return kui::BrandMark.Kense, false;
}

struct EnrichCell {
    row: EnrichRow = EnrichRow {},
    input: kui_input::Input = kui_input::Input {},
    status: EnrichStatus = EnrichStatus.Idle,
    request: u64 = 0,
    error: u8[..256] = [],
    has_source: bool = false,
    source: EnrichSource = EnrichSource {},
    before: u8[..256] = [],
    has_before_source: bool = false,
    before_source: EnrichSource = EnrichSource {},
    filled: u8[..256] = [],
    has_filled: bool = false,
    pending: EnrichResult = EnrichResult {},
    has_pending: bool = false,
    composing: bool = false,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

struct EnrichColumn {
    id_str: const u8[:] = "enrich-column",
    title: u8[..64] = [],
    prompt: kui_textarea::Textarea = kui_textarea::Textarea {},
    prompt_composing: bool = false,
    cells: EnrichCell[..8] = [],
    concurrency: i64 = 2,
    request_seq: u64 = 0,
    batch_prompt: u8[..512] = [],
    editor_open: bool = false,
    hovered_row: i64 = -1,
    editor_height: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    last_event: EnrichEvent = EnrichEvent.None,
    last_cancelled: u64 = 0,
    last_open_row: u8[..48] = [],
    last_open_source: EnrichSource = EnrichSource {},
}

fn new(title: const u8[:], rows: const EnrichRow[:], prompt_txt: const u8[:], zh: bool = false) -> EnrichColumn {
    var col = EnrichColumn {
        id_str: "enrich-column",
        title: [],
        prompt: kui_textarea::new("enrich-prompt", if zh { "处理指令" } else { "Instruction" }),
        prompt_composing: false,
        cells: [],
        concurrency: 2,
        request_seq: 0,
        batch_prompt: [],
        editor_open: false,
        hovered_row: -1,
        editor_height: kui_ui::slide_snappy(0.0),
        last_event: EnrichEvent.None,
        last_cancelled: 0,
        last_open_row: [],
        last_open_source: EnrichSource {},
    };
    c64(col.title, title);
    col.prompt.set_value(prompt_txt);
    var i: i64 = 0;
    while i < rows.len && col.cells.len < 8 {
        let r = rows[i];
        var dup = false;
        var j: i64 = 0;
        while j < col.cells.len {
            if col.cells[j].row.id == r.id { dup = true; break; }
            j += 1;
        }
        if !dup {
            var inp = kui_input::new("", "");
            inp.field.id = kui_ui::eid_hash(r.id);
            var c = EnrichCell {
                row: r,
                input: inp,
                status: EnrichStatus.Idle,
                request: 0,
                error: [],
                has_source: false,
                source: EnrichSource {},
                before: [],
                has_before_source: false,
                before_source: EnrichSource {},
                filled: [],
                has_filled: false,
                pending: EnrichResult {},
                has_pending: false,
                composing: false,
                clock: kui_ui::phase_clock_new(),
            };
            col.cells.push(c);
        }
        i += 1;
    }
    col
}

fn with_id(s: EnrichColumn, id: const u8[:]) -> EnrichColumn {
    EnrichColumn { id_str: id, ..s }
}

fn with_concurrency(s: EnrichColumn, count: i64) -> EnrichColumn {
    EnrichColumn { concurrency: max(1, min(8, count)), ..s }
}

fn find_row(s: const EnrichColumn&, id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < s.cells.len {
        if s.cells[i].row.id == id { return i; }
        i += 1;
    }
    -1
}

fn status(s: const EnrichColumn&, id: const u8[:]) -> EnrichStatus, bool {
    let idx = find_row(s, id);
    if idx < 0 { return EnrichStatus.Idle, false; }
    return s.cells[idx].status, true;
}

fn active_request(s: const EnrichColumn&, id: const u8[:]) -> u64 {
    let idx = find_row(s, id);
    if idx < 0 { return 0; }
    s.cells[idx].request
}

fn field_value(s: const EnrichColumn&, id: const u8[:]) -> const u8[:] {
    let idx = find_row(s, id);
    if idx < 0 { return ""; }
    s.cells[idx].input.value()
}

fn prompt_value(s: const EnrichColumn&) -> const u8[:] { s.prompt.value() }

fn prompt_ready(s: const EnrichColumn&) -> bool {
    !s.prompt_composing && trim(s.prompt.value()).len > 0
}

fn stop(s: EnrichColumn&, rm: bool = false) {
    let eff_rm = rm || kui::disabled_motion();
    var i: i64 = 0;
    while i < s.cells.len {
        if s.cells[i].request != 0 {
            s.last_cancelled = s.cells[i].request;
            s.last_event = EnrichEvent.Cancelled;
            s.cells[i].request = 0;
        }
        if s.cells[i].status == EnrichStatus.Queued || s.cells[i].status == EnrichStatus.Running {
            s.cells[i].status = EnrichStatus.Idle;
            s.cells[i].clock.restart(eff_rm);
        }
        i += 1;
    }
}

fn pump(s: EnrichColumn&, rm: bool = false) {
    let eff_rm = rm || kui::disabled_motion();
    if !prompt_ready(s) || s.prompt.value() != s.batch_prompt {
        stop(s, eff_rm);
        return;
    }
    var running_n: i64 = 0;
    var ri: i64 = 0;
    while ri < s.cells.len {
        if s.cells[ri].status == EnrichStatus.Running { running_n += 1; }
        ri += 1;
    }
    var slots = max(0, s.concurrency - running_n);
    var i: i64 = 0;
    while i < s.cells.len && slots > 0 {
        if s.cells[i].status == EnrichStatus.Queued {
            s.request_seq += 1;
            if s.request_seq == 0 { s.request_seq = 1; }
            s.cells[i].request = s.request_seq;
            s.cells[i].status = EnrichStatus.Running;
            s.cells[i].clock.restart(eff_rm);
            slots -= 1;
            s.last_event = EnrichEvent.Requested;
        }
        i += 1;
    }
}

fn enqueue(s: EnrichColumn&, idx: i64, rm: bool) {
    c256(s.cells[idx].before, s.cells[idx].input.value());
    s.cells[idx].has_before_source = s.cells[idx].has_source;
    s.cells[idx].before_source = s.cells[idx].source;
    s.cells[idx].has_pending = false;
    s.cells[idx].error.resize(0);
    s.cells[idx].status = EnrichStatus.Queued;
    s.cells[idx].clock.restart(rm || kui::disabled_motion());
}

fn set_prompt_value(s: EnrichColumn&, text: const u8[:], rm: bool = false) {
    set_text_if_changed(s.prompt.field, text);
    if s.prompt.value() != s.batch_prompt {
        var any_active = false;
        var i: i64 = 0;
        while i < s.cells.len {
            if s.cells[i].status == EnrichStatus.Running || s.cells[i].status == EnrichStatus.Queued {
                any_active = true;
                break;
            }
            i += 1;
        }
        if any_active { stop(s, rm); }
    }
}

fn set_prompt_composing(s: EnrichColumn&, composing: bool, text: const u8[:]) {
    s.prompt_composing = composing;
    if text.len > 0 || !composing {
        set_text_if_changed(s.prompt.field, text);
    }
}

fn on_cell_manual_edit(s: EnrichColumn&, idx: i64, rm: bool) {
    if idx < 0 || idx >= s.cells.len { return; }
    if s.cells[idx].request != 0 {
        s.last_cancelled = s.cells[idx].request;
        s.last_event = EnrichEvent.Cancelled;
        s.cells[idx].request = 0;
    }
    s.cells[idx].status = if s.cells[idx].has_pending { EnrichStatus.Review } else { EnrichStatus.Idle };
    s.cells[idx].has_filled = false;
    s.cells[idx].filled.resize(0);
    s.cells[idx].has_source = false;
    pump(s, rm);
}

fn set_field_value(s: EnrichColumn&, id: const u8[:], text: const u8[:], rm: bool = false) {
    let idx = find_row(s, id);
    if idx < 0 { return; }
    if s.cells[idx].input.value() != text {
        s.cells[idx].input.set_value(text);
        on_cell_manual_edit(s, idx, rm);
    }
}

fn set_field_composing(s: EnrichColumn&, id: const u8[:], composing: bool, text: const u8[:], rm: bool = false) {
    let idx = find_row(s, id);
    if idx < 0 { return; }
    s.cells[idx].composing = composing;
    if text.len > 0 || !composing {
        if s.cells[idx].input.value() != text {
            s.cells[idx].input.set_value(text);
            on_cell_manual_edit(s, idx, rm);
        }
    }
}

fn set_row(s: EnrichColumn&, row: EnrichRow, rm: bool = false) -> bool {
    let idx = find_row(s, row.id);
    if idx < 0 { return false; }
    if row_eq(s.cells[idx].row, row) { return true; }
    if s.cells[idx].request != 0 {
        s.last_cancelled = s.cells[idx].request;
        s.last_event = EnrichEvent.Cancelled;
        s.cells[idx].request = 0;
    }
    s.cells[idx].status = EnrichStatus.Idle;
    s.cells[idx].row = row;
    s.cells[idx].has_pending = false;
    s.cells[idx].has_filled = false;
    s.cells[idx].filled.resize(0);
    s.cells[idx].has_source = false;
    pump(s, rm);
    true
}

fn set_cell(s: EnrichColumn&, id: const u8[:], res: EnrichResult, focused: bool = false, rm: bool = false) -> bool {
    let idx = find_row(s, id);
    if idx < 0 || s.cells[idx].composing || focused { return false; }
    if s.cells[idx].request != 0 {
        s.last_cancelled = s.cells[idx].request;
        s.last_event = EnrichEvent.Cancelled;
        s.cells[idx].request = 0;
    }
    s.cells[idx].has_filled = false;
    s.cells[idx].filled.resize(0);
    s.cells[idx].has_source = res.has_source;
    s.cells[idx].source = res.source;
    s.cells[idx].has_pending = false;
    s.cells[idx].status = EnrichStatus.Done;
    set_text_if_changed(s.cells[idx].input.field, res.value);
    pump(s, rm);
    true
}

fn run_all(s: EnrichColumn&, rm: bool = false) -> bool {
    if !prompt_ready(s) { return false; }
    stop(s, rm);
    c512(s.batch_prompt, s.prompt.value());
    var i: i64 = 0;
    while i < s.cells.len {
        enqueue(s, i, rm);
        i += 1;
    }
    pump(s, rm);
    true
}

fn run_row(s: EnrichColumn&, id: const u8[:], rm: bool = false) -> bool {
    if !prompt_ready(s) { return false; }
    let idx = find_row(s, id);
    if idx < 0 { return false; }
    let cur_p = s.prompt.value();
    if s.batch_prompt != cur_p {
        stop(s, rm);
        c512(s.batch_prompt, cur_p);
    }
    if s.cells[idx].status == EnrichStatus.Queued || s.cells[idx].status == EnrichStatus.Running {
        return false;
    }
    enqueue(s, idx, rm);
    pump(s, rm);
    true
}

fn write_result(s: EnrichColumn&, idx: i64, res: EnrichResult) {
    c256(s.cells[idx].filled, res.value);
    s.cells[idx].has_filled = true;
    s.cells[idx].has_source = res.has_source;
    s.cells[idx].source = res.source;
    s.cells[idx].has_pending = false;
    s.cells[idx].status = EnrichStatus.Done;
    set_text_if_changed(s.cells[idx].input.field, res.value);
    s.last_event = EnrichEvent.Changed;
}

fn finish(s: EnrichColumn&, request: u64, res: EnrichResult, focused: bool = false, rm: bool = false) -> bool {
    if request == 0 { return false; }
    var idx: i64 = -1;
    var i: i64 = 0;
    while i < s.cells.len {
        if s.cells[i].request == request { idx = i; break; }
        i += 1;
    }
    if idx < 0 { return false; }
    if !prompt_ready(s) || s.prompt.value() != s.batch_prompt {
        stop(s, rm);
        return false;
    }
    s.cells[idx].request = 0;
    if s.cells[idx].composing || focused || s.cells[idx].input.value() != s.cells[idx].before {
        s.cells[idx].pending = res;
        s.cells[idx].has_pending = true;
        s.cells[idx].status = EnrichStatus.Review;
    } else {
        write_result(s, idx, res);
    }
    s.cells[idx].clock.restart(rm || kui::disabled_motion());
    pump(s, rm);
    true
}

fn fail(s: EnrichColumn&, request: u64, err_msg: const u8[:], rm: bool = false) -> bool {
    if request == 0 { return false; }
    var idx: i64 = -1;
    var i: i64 = 0;
    while i < s.cells.len {
        if s.cells[i].request == request { idx = i; break; }
        i += 1;
    }
    if idx < 0 { return false; }
    if !prompt_ready(s) || s.prompt.value() != s.batch_prompt {
        stop(s, rm);
        return false;
    }
    s.cells[idx].request = 0;
    c256(s.cells[idx].error, err_msg);
    s.cells[idx].status = EnrichStatus.Failed;
    s.cells[idx].clock.restart(rm || kui::disabled_motion());
    pump(s, rm);
    true
}

fn review(s: EnrichColumn&, id: const u8[:], accept: bool, rm: bool = false) -> bool {
    let idx = find_row(s, id);
    if idx < 0 || s.cells[idx].composing || !s.cells[idx].has_pending { return false; }
    let res = s.cells[idx].pending;
    s.cells[idx].has_pending = false;
    if accept {
        write_result(s, idx, res);
    } else {
        s.cells[idx].status = EnrichStatus.Idle;
    }
    s.cells[idx].clock.restart(rm || kui::disabled_motion());
    true
}

fn undo(s: EnrichColumn&, rm: bool = false) {
    stop(s, rm);
    var i: i64 = 0;
    while i < s.cells.len {
        if !s.cells[i].composing {
            if s.cells[i].has_filled && s.cells[i].filled == s.cells[i].input.value() {
                set_text_if_changed(s.cells[i].input.field, s.cells[i].before);
                s.cells[i].has_source = s.cells[i].has_before_source;
                s.cells[i].source = s.cells[i].before_source;
            }
            s.cells[i].has_filled = false;
            s.cells[i].filled.resize(0);
            s.cells[i].has_pending = false;
            s.cells[i].status = EnrichStatus.Idle;
        }
        i += 1;
    }
}

fn render(s: EnrichColumn&, ui: kui_ui::Ui&) -> kui_ui::El, EnrichEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    s.last_event = EnrichEvent.None;

    let base = kui_ui::eid_hash(s.id_str);
    let toggle_id = kui_ui::eid_child(base, "editor-toggle");
    let stop_id = kui_ui::eid_child(base, "stop");
    let all_id = kui_ui::eid_child(base, "all");
    let undo_id = kui_ui::eid_child(base, "undo");

    // Animate prompt drawer height with proper reduced-motion check & animation frame request
    s.editor_height.duration(if s.editor_open { 1.0 } else { 0.0 }, 0.24, rm);
    let editor_h_raw, ed_moving = s.editor_height.value(rm);
    if ed_moving { ui.request_animation_frame(); }
    let editor_h = kui_ui::clamp01(editor_h_raw);

    // Handle footer button clicks
    if ui.was_clicked(toggle_id) { s.editor_open = !s.editor_open; }
    var running_any = false;
    var chk_i: i64 = 0;
    while chk_i < s.cells.len {
        if s.cells[chk_i].status == EnrichStatus.Running || s.cells[chk_i].status == EnrichStatus.Queued {
            running_any = true;
            break;
        }
        chk_i += 1;
    }
    if running_any {
        if ui.was_clicked(stop_id) { stop(s, rm); }
    } else {
        if ui.was_clicked(all_id) { let _ = run_all(s, rm); }
    }
    if ui.was_clicked(undo_id) { undo(s, rm); }

    // Handle per-row interactions (edit empty cell, run/retry, accept/keep, open source)
    var ri: i64 = 0;
    while ri < s.cells.len {
        let edit_id = kui_ui::eid_index(kui_ui::eid_child(base, "edit"), ri);
        let run_id = kui_ui::eid_index(kui_ui::eid_child(base, "run"), ri);
        let acc_id = kui_ui::eid_index(kui_ui::eid_child(base, "accept"), ri);
        let keep_id = kui_ui::eid_index(kui_ui::eid_child(base, "keep"), ri);
        let src_id = kui_ui::eid_index(kui_ui::eid_child(base, "source"), ri);
        let row_id = kui_ui::eid_index(kui_ui::eid_child(base, "row"), ri);

        if ui.is_hovered(row_id) || ui.bounds_of(row_id).contains(ui.mouse_pos) {
            s.hovered_row = ri;
        } else if s.hovered_row == ri {
            s.hovered_row = -1;
        }
        if ui.was_clicked(edit_id) {
            ui.set_focus(kui_ui::eid_child(s.cells[ri].input.field.id, "editor"), ui.click_from_keyboard);
        }
        if ui.was_clicked(run_id) {
            let _ = run_row(s, s.cells[ri].row.id, rm);
        }
        if ui.was_clicked(acc_id) {
            let _ = review(s, s.cells[ri].row.id, true, rm);
        }
        if ui.was_clicked(keep_id) {
            let _ = review(s, s.cells[ri].row.id, false, rm);
        }
        if s.cells[ri].has_source && ui.was_clicked(src_id) {
            c48(s.last_open_row, s.cells[ri].row.id);
            s.last_open_source = s.cells[ri].source;
            s.last_event = EnrichEvent.OpenSource;
        }
        ri += 1;
    }

    let tbl_w = min(760.0, max(240.0, ui.viewport_w - 32.0));
    let cell_w = max(120.0, tbl_w * 0.56);

    // Build rows
    var rows_el = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "rows"))
        .role(kgpui::Role.RowGroup)
        .flex_col()
        .w_full();

    var i: i64 = 0;
    while i < s.cells.len {
        let age, clk_act = s.cells[i].clock.time(0.16, rm);
        if clk_act || (s.cells[i].status == EnrichStatus.Running && !rm) {
            ui.request_animation_frame();
        }
        let fade = kui_ui::ease(age / 0.16);
        let st_txt: const u8[:] = match s.cells[i].status {
            Idle => if zh { "待处理" } else { "Ready" },
            Queued => if zh { "排队中" } else { "Queued" },
            Running => if zh { "处理中…" } else { "Working…" },
            Done => if zh { "已完成" } else { "Done" },
            Failed => if zh { "失败" } else { "Failed" },
            Review => if zh { "待确认" } else { "Review" },
        };

        let ed_id = kui_ui::eid_child(s.cells[i].input.field.id, "editor");
        let editing = ui.is_focused(ed_id);
        let has_val = s.cells[i].input.value().len > 0;

        var val_col = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "cell"), i))
            .role(kgpui::Role.Cell)
            .min_w_0()
            .flex_1()
            .flex_col()
            .gap(4.0);

        if editing || has_val {
            // Render real Input control (compact inline-style wrapper)
            s.cells[i].input.field.label = s.cells[i].row.name;
            let inp_el, inp_ev = s.cells[i].input.field.render_control(ui, cell_w);
            if inp_ev == kui::FieldEvent.Changed {
                on_cell_manual_edit(s, i, rm);
            }
            val_col = val_col.child(inp_el);
        } else {
            let edit_id = kui_ui::eid_index(kui_ui::eid_child(base, "edit"), i);
            val_col = val_col.child(
                kui_ui::div(ui)
                    .id_u64(edit_id)
                    .role(kgpui::Role.Button)
                    .aria_label(s.cells[i].row.name)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .min_w_0()
                    .min_h(30.0)
                    .flex_row()
                    .items_center()
                    .cursor_pointer()
                    .opacity(fade)
                    .child(
                        kui_ui::text_el(ui, st_txt)
                            .text_size(12.0)
                            .text_color(if s.cells[i].status == EnrichStatus.Failed { p.danger } else { p.secondary }),
                    ),
            );
        }

        if has_val && s.cells[i].status != EnrichStatus.Done && s.cells[i].status != EnrichStatus.Idle {
            val_col = val_col.child(
                kui_ui::text_el(ui, st_txt)
                    .text_size(12.0)
                    .text_color(p.secondary)
                    .opacity(fade),
            );
        }
        if s.cells[i].status == EnrichStatus.Failed && s.cells[i].error.len > 0 {
            val_col = val_col.child(
                kui_ui::text_el(ui, s.cells[i].error)
                    .text_size(12.0)
                    .text_color(p.danger),
            );
        }
        if s.cells[i].has_pending {
            var sug_txt: u8[>..] = [];
            format(sug_txt, if zh { "建议值" } else { "Suggested" }, ": ", s.cells[i].pending.value);
            let acc_lbl = if zh { "使用建议" } else { "Use suggestion" };
            let keep_lbl = if zh { "保留当前值" } else { "Keep mine" };
            val_col = val_col
                .child(kui_ui::text_el(ui, sug_txt).text_size(12.0).text_color(p.ink))
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .flex_wrap()
                        .gap(6.0)
                        .child(
                            kui::face(ui, "", acc_lbl, 32.0, rad, kui::Tone.Clear)
                                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "accept"), i))
                                .px_pad(8.0)
                                .hover_bg(p.hover)
                                .text(acc_lbl),
                        )
                        .child(
                            kui::face(ui, "", keep_lbl, 32.0, rad, kui::Tone.Clear)
                                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "keep"), i))
                                .px_pad(8.0)
                                .hover_bg(p.hover)
                                .text(keep_lbl),
                        ),
                );
        }
        if s.cells[i].has_source {
            var src_txt: u8[>..] = [];
            format(src_txt, s.cells[i].source.label, " ↗");
            val_col = val_col.child(
                kui::face(ui, "", if zh { "打开来源" } else { "Open source" }, 32.0, rad, kui::Tone.Clear)
                    .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "source"), i))
                    .justify_start()
                    .max_w(168.0)
                    .px_pad(4.0)
                    .py_pad(4.0)
                    .gap(4.0)
                    .hover_bg(p.tray)
                    .child(kui_ui::text_el(ui, src_txt).text_size(12.0).line_height(16.0).text_color(p.secondary).truncate()),
            );
        }

        let row_bg = if s.cells[i].status == EnrichStatus.Running {
            p.bright.opacity(0.05)
        } else if s.cells[i].status == EnrichStatus.Failed {
            p.danger.opacity(0.04)
        } else if s.hovered_row == i {
            p.hover.opacity(0.32)
        } else {
            kgpui::transparent_black()
        };

        let bm, has_bm = brand_for_company(s.cells[i].row.name);
        var name_hdr = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "name"), i))
            .role(kgpui::Role.RowHeader)
            .w_pct(0.30)
            .min_w_0()
            .flex_none()
            .flex_col()
            .border_r_1()
            .border_color(p.line)
            .pr(8.0)
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .when(has_bm) { it.child(kui::brand_mark_el(ui, bm, 16.0, p.ink)) }
                    .child(kui_ui::text_el(ui, s.cells[i].row.name).min_w_0().text_size(14.0).line_height(17.0).font_medium().text_color(p.ink).truncate()),
            );
        if s.cells[i].row.domain.len > 0 {
            name_hdr = name_hdr.child(
                kui_ui::text_el(ui, s.cells[i].row.domain).text_size(12.0).line_height(14.0).text_color(p.secondary).truncate(),
            );
        }

        var row_el = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "row"), i))
            .role(kgpui::Role.Row)
            .w_full()
            .min_h(45.0)
            .flex_row()
            .items_center()
            .gap(12.0)
            .px_pad(12.0)
            .py_pad(6.0)
            .border_t_1()
            .border_color(p.line)
            .bg(row_bg)
            .child(name_hdr)
            .child(val_col);

        if s.cells[i].status != EnrichStatus.Running && s.cells[i].status != EnrichStatus.Queued {
            let btn_lbl = if s.cells[i].status == EnrichStatus.Failed {
                if zh { "重试" } else { "Retry" }
            } else {
                if zh { "运行" } else { "Run" }
            };
            var aria_lbl: u8[>..] = [];
            format(aria_lbl, btn_lbl, " ", s.cells[i].row.name);
            row_el = row_el.child(
                kui::face(ui, "", aria_lbl, 32.0, rad, kui::Tone.Surface)
                    .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "run"), i))
                    .px_pad(8.0)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.tray)
                    .text(btn_lbl),
            );
        }

        rows_el = rows_el.child(row_el);
        i += 1;
    }

    // Header + animated prompt drawer
    let header = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "header"))
        .role(kgpui::Role.Row)
        .w_full()
        .min_h(60.0)
        .px_pad(12.0)
        .py_pad(6.0)
        .flex_row()
        .items_center()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "title"))
                .role(kgpui::Role.ColumnHeader)
                .w_pct(0.30)
                .flex_none()
                .min_w_0()
                .pr(8.0)
                .border_r_1()
                .border_color(p.line)
                .child(kui_ui::text_el(ui, s.title).text_size(12.0).text_color(p.secondary).truncate()),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "result-header"))
                .role(kgpui::Role.ColumnHeader)
                .min_w_0()
                .flex_1()
                .flex_col()
                .child(kui_ui::text_el(ui, if zh { "补全结果" } else { "Enrichment" }).text_size(14.0).text_color(p.ink))
                .child(kui_ui::text_el(ui, s.prompt.value()).text_size(12.0).text_color(p.secondary).truncate()),
        );

    let toggle_lbl = if s.editor_open {
        if zh { "关闭编辑" } else { "Close editor" }
    } else {
        if zh { "编辑指令" } else { "Edit instruction" }
    };
    var actions = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .gap(8.0)
        .child(
            kui::face(ui, "", toggle_lbl, 32.0, rad, kui::Tone.Clear)
                .id_u64(toggle_id)
                .px_pad(8.0)
                .hover_bg(p.hover)
                .text(toggle_lbl),
        );
    if running_any {
        let lbl = if zh { "停止" } else { "Stop" };
        actions = actions.child(
            kui::face(ui, "", lbl, 32.0, rad, kui::Tone.Surface)
                .id_u64(stop_id)
                .px_pad(8.0)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .text(lbl),
        );
    } else {
        let lbl = if zh { "全部运行" } else { "Run all" };
        actions = actions.child(
            kui::face(ui, "", lbl, 32.0, rad, kui::Tone.Primary)
                .id_u64(all_id)
                .px_pad(8.0)
                .text(lbl),
        );
    }
    let undo_lbl = if zh { "撤销" } else { "Undo" };
    actions = actions.child(
        kui::face(ui, "", if zh { "撤销填写" } else { "Undo fill" }, 32.0, rad, kui::Tone.Clear)
            .id_u64(undo_id)
            .px_pad(8.0)
            .hover_bg(p.hover)
            .text(undo_lbl),
    );

    var table = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Table)
        .aria_label(s.title)
        .w_full()
        .max_w(760.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .child(header);

    if editor_h > 0.001 {
        s.prompt.field.label = if zh { "处理指令" } else { "Instruction" };
        let pr_el, pr_ev = s.prompt.field.render_control(ui, max(120.0, tbl_w - 40.0));
        if pr_ev == kui::FieldEvent.Changed && s.prompt.value() != s.batch_prompt && running_any {
            stop(s, rm);
        }
        table = table.child(
            kui_ui::div(ui)
                .w_full()
                .h(152.0 * editor_h)
                .px_pad(20.0)
                .pb(16.0)
                .overflow_hidden()
                .child(pr_el),
        );
    }

    table = table
        .child(rows_el)
        .child(kui_ui::div(ui).w_full().border_t_1().border_color(p.line).p(8.0).child(actions));

    return table, s.last_event;
}

struct EnrichDemoSlot {
    col: EnrichColumn = EnrichColumn {},
    req_seen: u64[8] = [0, 0, 0, 0, 0, 0, 0, 0],
    req_start: f64[8] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    failed_once: bool = false,
}

var demo_slots: EnrichDemoSlot[>..] = [];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let _slot_idx = ui.preview_slot;
    while demo_slots.len <= _slot_idx { demo_slots.push(EnrichDemoSlot {}); }
    let slot .= demo_slots[_slot_idx];

    if ui.begin_demo("demo:enrich-column", true) {
        let rows: EnrichRow[5] = [
            with_domain(row_new("linear", "Linear"), "linear.app"),
            with_domain(row_new("vercel", "Vercel"), "vercel.com"),
            with_domain(row_new("notion", "Notion"), "notion.so"),
            with_domain(row_new("figma", "Figma"), "figma.com"),
            with_domain(row_new("stripe", "Stripe"), "stripe.com"),
        ];
        slot.col = with_concurrency(
            with_id(
                new(
                    if zh { "客户" } else { "Accounts" },
                    rows,
                    if zh { "用一句话总结主要产品定位与目标团队。" } else { "Summarize primary product focus and target team in one line." },
                    zh,
                ),
                "enrich-column",
            ),
            2,
        );
        var k: i64 = 0;
        while k < 8 { slot.req_seen[k] = 0; slot.req_start[k] = 0.0; k += 1; }
        slot.failed_once = false;
    }

    // Drive simulated enrichment queue (0.50s per running cell, requesting animation frames!)
    let now = kui_ui::now_secs();
    let answers: (const u8[:])[5] = if zh {
        [
            "面向研发团队的问题追踪与迭代规划平台",
            "面向前端与全栈团队的云端部署与预览平台",
            "融合文档、知识库与项目管理的协作工作区",
            "支持实时多人协作的界面设计与原型工具",
            "面向互联网企业的支付与计费基础设施",
        ]
    } else {
        [
            "Issue tracking and cycle planning for software teams",
            "Frontend cloud and preview deployments for web teams",
            "Connected docs, wikis, and projects workspace",
            "Collaborative interface design and prototyping tool",
            "Online payments and billing infrastructure for platforms",
        ]
    };
    let srcs: (const u8[:])[5] = ["linear.app", "vercel.com", "notion.so", "figma.com", "stripe.com"];

    var ci: i64 = 0;
    while ci < slot.col.cells.len {
        let req = slot.col.cells[ci].request;
        if req != 0 {
            if slot.req_seen[ci] != req {
                slot.req_seen[ci] = req;
                slot.req_start[ci] = now;
            }
            if now - slot.req_start[ci] >= 0.50 {
                let ed_id = kui_ui::eid_child(slot.col.cells[ci].input.field.id, "editor");
                if ci == 2 && !slot.failed_once {
                    slot.failed_once = true;
                    let _ = slot.col.fail(req, if zh { "来源站点请求超时" } else { "Source lookup timed out" }, rm);
                } else {
                    let res = with_source(result_new(answers[ci]), source_new(srcs[ci], str("https://", srcs[ci])));
                    let _ = slot.col.finish(req, res, ui.is_focused(ed_id), rm);
                }
            } else {
                ui.request_animation_frame();
            }
        }
        ci += 1;
    }

    let tbl_el, _ = slot.col.render(ui);
    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(tbl_el)
}
