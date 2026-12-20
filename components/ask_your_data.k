// AskYourData — Host-driven question-to-SQL workflow with syntax-colored SQL drawer,
// GPU vector Bars / Lines / Table switcher, interactive readout, pagination, and AI insight.
// Source-to-source pure-K port of upstream KUI `registry/src/components/ask_your_data.rs`
// and `apps/story/src/extra_story/inputs.rs` ("ask-your-data").

namespace kui_ask_your_data;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.path;
import engine.draw;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.clipboard;
import primitives.field;
import primitives.editor;
import components.input;

struct AskCat {
    text: u8[..48] = [],
}

struct AskSuggestion {
    text: u8[..160] = [],
}

struct AskDataSeries {
    name: u8[..64] = [],
    values: f64[..256] = [],
}

struct AskDataResult {
    title: u8[..128] = [],
    categories: AskCat[..256] = [],
    series: AskDataSeries[..4] = [],
    row_count: i64 = 0,
    duration_ms: u64 = 0,
    insight: u8[..512] = [],
}

enum AskDataStatus {
    Idle,
    WritingSql,
    RunningQuery,
    Ready,
    Stopped,
    Failed,
}

enum AskDataView {
    Bars,
    Lines,
    Table,
}

enum AskDataLegend {
    Auto,
    Sum,
    Last,
    None,
}

enum AskValueFormat {
    Default,
    CurrencyK,
    Percent1,
}

struct AskDataPresentation {
    has_subtitle: bool = false,
    subtitle: u8[..160] = [],
    has_category_label: bool = false,
    category_label: u8[..48] = [],
    has_view: bool = false,
    view: AskDataView = AskDataView.Bars,
    legend: AskDataLegend = AskDataLegend.Auto,
    format: AskValueFormat = AskValueFormat.Default,
}

enum AskDataEvent {
    None,
    GenerateSql,
    RunQuery,
    Cancelled,
}

struct SqlChunk {
    start: i64 = 0,
    end: i64 = 0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn cpy48(dst: u8[..48]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 48); if n > 0 { dst.append(src[0..n]); } }
fn cpy64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }
fn cpy128(dst: u8[..128]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 128); if n > 0 { dst.append(src[0..n]); } }
fn cpy160(dst: u8[..160]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 160); if n > 0 { dst.append(src[0..n]); } }
fn cpy256(dst: u8[..256]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 256); if n > 0 { dst.append(src[0..n]); } }
fn cpy512(dst: u8[..512]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 512); if n > 0 { dst.append(src[0..n]); } }
fn cpy2048(dst: u8[..2048]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 2048); if n > 0 { dst.append(src[0..n]); } }

fn cat_new(text: const u8[:]) -> AskCat {
    var c = AskCat {};
    cpy48(c.text, text);
    c
}

fn suggestion_new(text: const u8[:]) -> AskSuggestion {
    var sg = AskSuggestion {};
    cpy160(sg.text, text);
    sg
}

fn series_new(name: const u8[:], values: const f64[:]) -> AskDataSeries {
    var s = AskDataSeries {};
    cpy64(s.name, name);
    let n = min(values.len, 256);
    s.values.resize(n, 0.0);
    var i: i64 = 0;
    while i < n {
        s.values[i] = values[i];
        i += 1;
    }
    s
}

fn result_new(title: const u8[:], categories: const AskCat[:], series: const AskDataSeries[:]) -> AskDataResult {
    var r = AskDataResult {};
    cpy128(r.title, title);
    let cn = min(categories.len, 256);
    r.categories.resize(cn, AskCat {});
    var i: i64 = 0;
    while i < cn {
        r.categories[i] = categories[i];
        i += 1;
    }
    let sn = min(series.len, 4);
    if sn > 0 {
        r.series.resize(sn, AskDataSeries {});
        var j: i64 = 0;
        while j < sn {
            r.series[j] = series[j];
            j += 1;
        }
    }
    r
}

fn with_meta(r: AskDataResult, row_count: i64, duration_ms: u64) -> AskDataResult {
    var out = r;
    out.row_count = row_count;
    out.duration_ms = duration_ms;
    out
}

fn with_insight(r: AskDataResult, insight: const u8[:]) -> AskDataResult {
    var out = r;
    cpy512(out.insight, insight);
    out
}

fn presentation_default() -> AskDataPresentation {
    AskDataPresentation {}
}

fn with_subtitle(pr: AskDataPresentation, subtitle: const u8[:]) -> AskDataPresentation {
    var out = pr;
    out.has_subtitle = subtitle.len > 0;
    cpy160(out.subtitle, subtitle);
    out
}

fn with_category_label(pr: AskDataPresentation, label: const u8[:]) -> AskDataPresentation {
    var out = pr;
    out.has_category_label = label.len > 0;
    cpy48(out.category_label, label);
    out
}

fn with_view(pr: AskDataPresentation, v: AskDataView) -> AskDataPresentation {
    var out = pr;
    out.has_view = true;
    out.view = v;
    out
}

fn with_legend(pr: AskDataPresentation, legend: AskDataLegend) -> AskDataPresentation {
    var out = pr;
    out.legend = legend;
    out
}

fn with_format(pr: AskDataPresentation, fmt: AskValueFormat) -> AskDataPresentation {
    var out = pr;
    out.format = fmt;
    out
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_rm(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn loc(zh: bool, en: const u8[:], cn: const u8[:]) -> const u8[:] {
    if zh { cn } else { en }
}

fn is_ws(b: u8) -> bool {
    b == 32 || b == 9 || b == 10 || b == 13
}

fn trim_slice(s: const u8[:]) -> const u8[:] {
    var a: i64 = 0;
    while a < s.len && is_ws(s[a]) { a += 1; }
    var b: i64 = s.len;
    while b > a && is_ws(s[b - 1]) { b -= 1; }
    s[a..b]
}

fn set_text_if_changed(f: kui::Field&, text: const u8[:]) {
    if f.value() != text {
        f.set_value(text);
    }
}

fn eid_ci(p: u64, name: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(p, name), i)
}

fn append_u64_commas(out: u8[..48]&, mag: u64) {
    var raw: u8[..24] = [];
    format(raw, mag);
    var i: i64 = 0;
    while i < raw.len {
        if i > 0 && ((raw.len - i) % 3) == 0 {
            if out.len < 48 { out.push(','); }
        }
        if out.len < 48 { out.push(raw[i]); }
        i += 1;
    }
}

fn format_number(value: f64) -> u8[..48] {
    var out: u8[..48] = [];
    if !is_finite(value) {
        out.append("—");
        return out;
    }
    let rounded = round(value);
    if abs(rounded - value) < 0.005 {
        let neg = value < 0.0 && rounded != 0.0;
        if neg { out.push('-'); }
        let mag = abs(rounded) as u64;
        append_u64_commas(out, mag);
        return out;
    }
    let cents_f = round(abs(value) * 100.0);
    let cents = cents_f as u64;
    if value < 0.0 && cents > 0 { out.push('-'); }
    let whole = cents / 100;
    let frac = cents % 100;
    var wb: u8[..24] = [];
    format(wb, whole);
    out.append(wb);
    out.push('.');
    out.push('0' + ((frac / 10) as u8));
    out.push('0' + ((frac % 10) as u8));
    out
}

fn format_value(fmt: AskValueFormat, value: f64) -> u8[..48] {
    var out: u8[..48] = [];
    if !is_finite(value) {
        out.append("—");
        return out;
    }
    if fmt == AskValueFormat.CurrencyK {
        let rounded = round(value);
        if value < 0.0 && rounded != 0.0 { out.push('-'); }
        out.push('$');
        var wb: u8[..24] = [];
        format(wb, abs(rounded) as u64);
        out.append(wb);
        out.push('k');
        return out;
    }
    if fmt == AskValueFormat.Percent1 {
        let tenths = round(abs(value) * 10.0) as u64;
        if value < 0.0 && tenths > 0 { out.push('-'); }
        let whole = tenths / 10;
        let frac = tenths % 10;
        var wb: u8[..24] = [];
        format(wb, whole);
        out.append(wb);
        out.push('.');
        out.push('0' + (frac as u8));
        out.push('%');
        return out;
    }
    format_number(value)
}

fn total_at(result: const AskDataResult&, index: i64) -> f64 {
    var sum: f64 = 0.0;
    var j: i64 = 0;
    while j < result.series.len {
        if index >= 0 && index < result.series[j].values.len {
            let v = result.series[j].values[index];
            if is_finite(v) { sum += v; }
        }
        j += 1;
    }
    sum
}

fn append512(dst: u8[..512]&, src: const u8[:]) {
    let rem = 512 - dst.len;
    let n = min(src.len, rem);
    if n > 0 { dst.append(src[0..n]); }
}

fn chart_readout(result: const AskDataResult&, index: i64, pr: const AskDataPresentation&, has_total: bool, total_label: const u8[:]) -> u8[..512] {
    var text: u8[..512] = [];
    if index >= 0 && index < result.categories.len {
        append512(text, result.categories[index].text);
    }
    var j: i64 = 0;
    while j < result.series.len {
        if index >= 0 && index < result.series[j].values.len {
            let v = result.series[j].values[index];
            if is_finite(v) {
                append512(text, " · ");
                append512(text, result.series[j].name);
                append512(text, ": ");
                let fv = format_value(pr.format, v);
                append512(text, fv);
            }
        }
        j += 1;
    }
    if has_total {
        append512(text, " · ");
        append512(text, total_label);
        append512(text, ": ");
        let tv = format_value(pr.format, total_at(result, index));
        append512(text, tv);
    }
    text
}

struct AskYourData {
    id_str: const u8[:] = "ask-your-data",
    question: kui_input::Input = kui_input::Input {},
    composing: bool = false,
    source: u8[..64] = [],
    dialect: u8[..64] = [],
    suggestions: AskSuggestion[..6] = [],
    run_question: u8[..256] = [],
    sql: u8[..2048] = [],
    sql_chunks: SqlChunk[..16] = [],
    status: AskDataStatus = AskDataStatus.Idle,
    active: u64 = 0,
    sequence: u64 = 0,
    scanned: i64 = 0,
    scanned_roll: kui_ui::Slide = kui_ui::Slide {},
    has_total: bool = false,
    total: i64 = 0,
    has_result: bool = false,
    result: AskDataResult = AskDataResult {},
    presentation: AskDataPresentation = AskDataPresentation {},
    error: u8[..256] = [],
    sql_open: bool = false,
    has_sql_pref: bool = false,
    sql_preference: bool = false,
    keep_sql_open: bool = false,
    sql_reveal: kui_ui::Slide = kui_ui::Slide {},
    reserved_sql_lines: i64 = 0,
    view: AskDataView = AskDataView.Bars,
    shown_view: AskDataView = AskDataView.Bars,
    view_fade: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    view_fade_from: f32 = 1.0,
    stacked: bool = true,
    selected: i64 = 0,
    inspecting: bool = false,
    page: i64 = 0,
    hovered_row: i64 = -1,
    plot: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    busy_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    copied_state: i32 = 0, // 0 none, 1 ok, -1 fail
    copied_at: f64 = -1.0,
    last_event: AskDataEvent = AskDataEvent.None,
    last_req_id: u64 = 0,
    last_req_text: u8[..2048] = [],
    last_cancelled: u64 = 0,
}

fn new(source: const u8[:], zh: bool = false) -> AskYourData {
    var q = kui_input::new("ask-data-question", loc(zh, "Ask a question", "输入问题"))
        .with_placeholder(loc(zh, "Ask a question about your data", "输入想查询的问题"));
    var d = AskYourData {
        id_str: "ask-your-data",
        question: q,
        composing: false,
        source: [],
        dialect: [],
        suggestions: [],
        run_question: [],
        sql: [],
        sql_chunks: [],
        status: AskDataStatus.Idle,
        active: 0,
        sequence: 0,
        scanned: 0,
        scanned_roll: kui_ui::slide_new(0.0),
        has_total: false,
        total: 0,
        has_result: false,
        result: AskDataResult {},
        presentation: AskDataPresentation {},
        error: [],
        sql_open: false,
        has_sql_pref: false,
        sql_preference: false,
        keep_sql_open: false,
        sql_reveal: kui_ui::slide_new(0.0),
        reserved_sql_lines: 0,
        view: AskDataView.Bars,
        shown_view: AskDataView.Bars,
        view_fade: kui_ui::PhaseClock {},
        view_fade_from: 1.0,
        stacked: true,
        selected: 0,
        inspecting: false,
        page: 0,
        hovered_row: -1,
        plot: kui_ui::PhaseClock {},
        busy_clock: kui_ui::PhaseClock {},
        copied_state: 0,
        copied_at: -1.0,
        last_event: AskDataEvent.None,
        last_req_id: 0,
        last_req_text: [],
        last_cancelled: 0,
    };
    cpy64(d.source, source);
    d
}

fn with_id(s: AskYourData, id_str: const u8[:]) -> AskYourData {
    var out = s;
    out.id_str = id_str;
    out
}

fn with_dialect(s: AskYourData, dialect: const u8[:]) -> AskYourData {
    var out = s;
    cpy64(out.dialect, dialect);
    out
}

fn with_suggestions(s: AskYourData, items: const AskSuggestion[:]) -> AskYourData {
    var out = s;
    let n = min(items.len, 6);
    out.suggestions.resize(n, AskSuggestion {});
    var i: i64 = 0;
    while i < n {
        out.suggestions[i] = items[i];
        i += 1;
    }
    out
}

fn with_keep_sql_open(s: AskYourData, keep_open: bool) -> AskYourData {
    var out = s;
    out.keep_sql_open = keep_open;
    out
}

fn set_stacked(s: AskYourData&, stacked: bool) {
    s.stacked = stacked;
}

fn status(s: const AskYourData&) -> AskDataStatus { s.status }
fn active_request(s: const AskYourData&) -> u64 { s.active }
fn sql(s: const AskYourData&) -> const u8[:] { s.sql }
fn question_value(s: const AskYourData&) -> const u8[:] { s.question.value() }

fn next_id(s: AskYourData&) -> u64 {
    s.sequence += 1;
    if s.sequence == 0 { s.sequence = 1; }
    s.sequence
}

fn clear_event(s: AskYourData&) {
    s.last_event = AskDataEvent.None;
    s.last_cancelled = 0;
}

fn cancel_active(s: AskYourData&) {
    if s.active != 0 {
        s.last_cancelled = s.active;
        s.last_event = AskDataEvent.Cancelled;
        s.active = 0;
    }
}

fn set_sql_open(s: AskYourData&, open: bool, rm: bool) {
    s.sql_open = open;
    s.sql_reveal.duration(if open { 1.0 } else { 0.0 }, 0.30, rm);
}

fn invalidate_result(s: AskYourData&) {
    let was_active = s.active != 0;
    cancel_active(s);
    s.status = if was_active { AskDataStatus.Stopped } else { AskDataStatus.Idle };
    s.run_question.resize(0);
    s.sql.resize(0);
    s.sql_chunks.resize(0);
    s.has_result = false;
    s.error.resize(0);
    s.scanned = 0;
    s.scanned_roll.reset(0.0);
    s.has_total = false;
    s.total = 0;
    s.sql_open = false;
    s.sql_reveal.reset(0.0);
    s.reserved_sql_lines = 0;
    s.copied_state = 0;
    s.copied_at = -1.0;
    s.selected = 0;
    s.page = 0;
    s.plot = kui_ui::PhaseClock {};
}

fn set_question_value(s: AskYourData&, text: const u8[:]) {
    let changed = s.question.value() != text;
    set_text_if_changed(s.question.field, text);
    if changed && text != s.run_question {
        invalidate_result(s);
    }
}

fn set_question_composing(s: AskYourData&, composing: bool, text: const u8[:]) {
    s.composing = composing;
    set_text_if_changed(s.question.field, text);
}

fn run(s: AskYourData&, zh: bool = false, rm: bool = false) -> bool {
    if s.composing { return false; }
    let raw = s.question.value();
    let trimmed = trim_slice(raw);
    if trimmed.len == 0 {
        s.status = AskDataStatus.Failed;
        cpy256(s.error, loc(zh, "Enter a question first", "请先输入问题"));
        return false;
    }
    s.question.set_error("");
    cancel_active(s);
    let id = next_id(s);
    s.active = id;
    cpy256(s.run_question, raw);
    s.sql.resize(0);
    s.sql_chunks.resize(0);
    s.status = AskDataStatus.WritingSql;
    s.busy_clock.restart(rm);
    s.error.resize(0);
    s.scanned = 0;
    s.scanned_roll.reset(0.0);
    s.has_total = false;
    s.total = 0;
    s.has_result = false;
    s.reserved_sql_lines = 0;
    let open_now = if s.has_sql_pref { s.sql_preference } else { true };
    set_sql_open(s, open_now, rm);
    s.copied_state = 0;
    s.copied_at = -1.0;
    s.selected = 0;
    s.inspecting = false;
    s.page = 0;
    s.plot = kui_ui::PhaseClock {};
    s.last_req_id = id;
    cpy2048(s.last_req_text, trimmed);
    s.last_event = AskDataEvent.GenerateSql;
    true
}

fn reserve_sql_lines(s: AskYourData&, id: u64, lines: i64) -> bool {
    if s.active == 0 || s.active != id || s.status != AskDataStatus.WritingSql { return false; }
    s.reserved_sql_lines = max(0, lines);
    true
}

fn prune_sql_chunks(s: AskYourData&, rm: bool) {
    if rm {
        s.sql_chunks.resize(0);
        return;
    }
    var kept: SqlChunk[..16] = [];
    var i: i64 = 0;
    while i < s.sql_chunks.len {
        let age = s.sql_chunks[i].clock.age(rm);
        if age < 0.14 && kept.len < 16 {
            kept.push(s.sql_chunks[i]);
        }
        i += 1;
    }
    s.sql_chunks.resize(kept.len, SqlChunk {});
    var j: i64 = 0;
    while j < kept.len {
        s.sql_chunks[j] = kept[j];
        j += 1;
    }
}

fn append_sql(s: AskYourData&, id: u64, chunk: const u8[:], rm: bool = false) -> bool {
    if s.active == 0 || s.active != id || s.status != AskDataStatus.WritingSql { return false; }
    let start = s.sql.len;
    let space = 2048 - s.sql.len;
    let n = min(chunk.len, space);
    if n > 0 { s.sql.append(chunk[0..n]); }
    if n > 0 && !rm {
        prune_sql_chunks(s, false);
        var ck = kui_ui::PhaseClock {};
        ck.restart(false);
        if s.sql_chunks.len < 16 {
            s.sql_chunks.push(SqlChunk { start: start, end: s.sql.len, clock: ck });
        } else {
            s.sql_chunks[15] = SqlChunk { start: start, end: s.sql.len, clock: ck };
        }
    }
    true
}

fn finish_sql(s: AskYourData&, id: u64, zh: bool = false, rm: bool = false) -> bool {
    if s.active == 0 || s.active != id || s.status != AskDataStatus.WritingSql { return false; }
    s.active = 0;
    if trim_slice(s.sql).len == 0 {
        s.status = AskDataStatus.Failed;
        cpy256(s.error, loc(zh, "No SQL was returned.", "没有收到查询语句。"));
        return true;
    }
    let next = next_id(s);
    s.active = next;
    s.status = AskDataStatus.RunningQuery;
    let open_now = if s.has_sql_pref { s.sql_preference } else { s.keep_sql_open };
    set_sql_open(s, open_now, rm);
    s.last_req_id = next;
    cpy2048(s.last_req_text, s.sql);
    s.last_event = AskDataEvent.RunQuery;
    true
}

fn progress(s: AskYourData&, id: u64, scanned: i64, has_total: bool, total: i64, rm: bool = false) -> bool {
    if s.active == 0 || s.active != id || s.status != AskDataStatus.RunningQuery { return false; }
    s.scanned = max(0, scanned);
    s.scanned_roll.duration(s.scanned, 0.16, rm);
    s.has_total = has_total;
    s.total = max(0, total);
    true
}

fn finish_query_presented(s: AskYourData&, id: u64, result: AskDataResult, pr: AskDataPresentation, rm: bool = false) -> bool {
    if s.active == 0 || s.active != id || s.status != AskDataStatus.RunningQuery { return false; }
    s.active = 0;
    if pr.has_view { s.view = pr.view; }
    s.shown_view = s.view;
    s.view_fade = kui_ui::PhaseClock {};
    s.view_fade_from = 1.0;
    s.presentation = pr;
    s.result = result;
    s.has_result = true;
    s.status = AskDataStatus.Ready;
    s.selected = 0;
    s.page = 0;
    s.plot.restart(rm);
    true
}

fn finish_query(s: AskYourData&, id: u64, result: AskDataResult, rm: bool = false) -> bool {
    finish_query_presented(s, id, result, presentation_default(), rm)
}

fn toggle_sql(s: AskYourData&, rm: bool = false) {
    if s.sql.len > 0 {
        set_sql_open(s, !s.sql_open, rm);
        s.has_sql_pref = true;
        s.sql_preference = s.sql_open;
    }
}

fn view_opacity(s: const AskYourData&, elapsed: f32) -> f32 {
    if s.shown_view != s.view {
        s.view_fade_from * (1.0 - kui_ui::clamp01(elapsed / 0.10))
    } else {
        let vis = kui_ui::clamp01(elapsed / 0.16);
        s.view_fade_from + (1.0 - s.view_fade_from) * vis
    }
}

fn select_view(s: AskYourData&, view: AskDataView, rm: bool = false) {
    if s.view != view {
        s.view_fade_from = view_opacity(s, s.view_fade.age(rm));
        s.view = view;
        if rm { s.shown_view = view; }
        s.view_fade.restart(rm);
        s.inspecting = false;
    }
}

fn fail(s: AskYourData&, id: u64, message: const u8[:]) -> bool {
    if s.active == 0 || s.active != id { return false; }
    s.active = 0;
    s.status = AskDataStatus.Failed;
    cpy256(s.error, message);
    true
}

fn stop(s: AskYourData&) {
    if s.active != 0 {
        cancel_active(s);
        s.status = AskDataStatus.Stopped;
    }
}

fn view_by_index(idx: i64) -> AskDataView {
    match idx {
        1 => AskDataView.Lines,
        2 => AskDataView.Table,
        _ => AskDataView.Bars,
    }
}

fn series_palette(dark: bool, j: i64) -> kgpui::Hsla {
    if dark {
        return match j % 4 {
            0 => kui_ui::rgb(0x53a9ef),
            1 => kui_ui::rgb(0xb783e7),
            2 => kui_ui::rgb(0xf0ad46),
            _ => kui_ui::rgb(0x35c2a7),
        };
    }
    match j % 4 {
        0 => kui_ui::rgb(0x197ac2),
        1 => kui_ui::rgb(0x7027a7),
        2 => kui_ui::rgb(0xe69414),
        _ => kui_ui::rgb(0x099786),
    }
}

fn database_mark(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let cx: f32 = 8.0;
    let cy: f32 = 8.0;
    let tau: f32 = 6.2831853;

    var pb = kui_ui::PathBuilder { .. };
    var i: i64 = 0;
    while i <= 24 {
        let a = i * tau / 24.0;
        let pt = kgpui::Point { x: cx + 5.5 * cos(a), y: cy - 4.0 + 2.1 * sin(a) };
        if i == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        i += 1;
    }
    pb.stroke_into(dl, 1.2, ink, true);

    var r: i64 = 0;
    while r < 2 {
        let ry: f32 = if r == 0 { 0.0 } else { 4.0 };
        var arc = kui_ui::PathBuilder { .. };
        var k: i64 = 0;
        while k <= 12 {
            let a = k * tau / 24.0;
            let pt = kgpui::Point { x: cx + 5.5 * cos(a), y: cy + ry + 2.1 * sin(a) };
            if k == 0 { arc.move_to(pt); } else { arc.line_to(pt); }
            k += 1;
        }
        arc.stroke_into(dl, 1.2, ink, true);
        r += 1;
    }

    var s1 = kui_ui::PathBuilder { .. };
    s1.move_to(kgpui::Point { x: cx - 5.5, y: cy - 4.0 });
    s1.line_to(kgpui::Point { x: cx - 5.5, y: cy + 4.0 });
    s1.stroke_into(dl, 1.2, ink, true);

    var s2 = kui_ui::PathBuilder { .. };
    s2.move_to(kgpui::Point { x: cx + 5.5, y: cy - 4.0 });
    s2.line_to(kgpui::Point { x: cx + 5.5, y: cy + 4.0 });
    s2.stroke_into(dl, 1.2, ink, true);

    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices).flex_none()
}

fn sparkle_mark(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var p1 = kui_ui::PathBuilder { .. };
    p1.move_to(kgpui::Point { x: 5.0, y: 3.0 });
    p1.line_to(kgpui::Point { x: 6.1, y: 6.0 });
    p1.line_to(kgpui::Point { x: 9.0, y: 7.2 });
    p1.line_to(kgpui::Point { x: 6.1, y: 8.4 });
    p1.line_to(kgpui::Point { x: 5.0, y: 11.5 });
    p1.line_to(kgpui::Point { x: 3.8, y: 8.4 });
    p1.line_to(kgpui::Point { x: 1.0, y: 7.2 });
    p1.line_to(kgpui::Point { x: 3.8, y: 6.0 });
    p1.line_to(kgpui::Point { x: 5.0, y: 3.0 });
    p1.stroke_into(dl, 1.1, ink, true);

    var p2 = kui_ui::PathBuilder { .. };
    p2.move_to(kgpui::Point { x: 10.9, y: 1.5 });
    p2.line_to(kgpui::Point { x: 10.9, y: 5.8 });
    p2.stroke_into(dl, 1.1, ink, true);

    var p3 = kui_ui::PathBuilder { .. };
    p3.move_to(kgpui::Point { x: 8.8, y: 3.6 });
    p3.line_to(kgpui::Point { x: 13.0, y: 3.6 });
    p3.stroke_into(dl, 1.1, ink, true);

    kui_ui::canvas_el(ui, 14.0, 14.0, dl.vertices).flex_none()
}

fn is_ascii_alnum(b: u8) -> bool {
    (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 95
}

fn is_ascii_digit(b: u8) -> bool {
    b >= 48 && b <= 57
}

fn eq_upper(word: const u8[:], target: const u8[:]) -> bool {
    if word.len != target.len { return false; }
    var i: i64 = 0;
    while i < word.len {
        var c = word[i];
        if c >= 97 && c <= 122 { c -= 32; }
        if c != target[i] { return false; }
        i += 1;
    }
    true
}

fn sql_word_kind(word: const u8[:]) -> i64 {
    if word.len == 0 { return 0; }
    if eq_upper(word, "SELECT") || eq_upper(word, "AS") || eq_upper(word, "FROM")
        || eq_upper(word, "WHERE") || eq_upper(word, "AND") || eq_upper(word, "BY")
        || eq_upper(word, "GROUP") || eq_upper(word, "ORDER") || eq_upper(word, "JOIN")
        || eq_upper(word, "ON") || eq_upper(word, "DATE")
    {
        return 1; // keyword
    }
    if eq_upper(word, "COUNT") || eq_upper(word, "SUM") || eq_upper(word, "AVG")
        || eq_upper(word, "DATE_TRUNC")
    {
        return 2; // function
    }
    if is_ascii_digit(word[0]) { return 3; } // number literal
    0
}

fn chunk_fade_for(s: const AskYourData&, byte_pos: i64, rm: bool) -> f32 {
    if rm { return 0.0; }
    var i: i64 = 0;
    while i < s.sql_chunks.len {
        let ch = s.sql_chunks[i];
        if byte_pos >= ch.start && byte_pos < ch.end {
            return kui_ui::clamp01(1.0 - ch.clock.age(rm) / 0.14);
        }
        i += 1;
    }
    0.0
}

fn render_sql_line(ui: kui_ui::Ui&, s: const AskYourData&, line: const u8[:], origin: i64, p: kui::Paint, dark: bool, rm: bool) -> kui_ui::El {
    let kw_col = kui_ui::rgb(if dark { 0xcb9cf0 } else { 0x7950a4 });
    let lit_col = kui_ui::rgb(if dark { 0x86d6b9 } else { 0x237b65 });
    let fn_col = kui_ui::rgb(if dark { 0x88bafa } else { 0x387ba9 });

    var row = kui_ui::div(ui).flex_row().items_center().flex_none();
    var pos: i64 = 0;
    while pos < line.len {
        if pos + 1 < line.len && line[pos] == '-' && line[pos + 1] == '-' {
            let fade = chunk_fade_for(s, origin + pos, rm);
            row = row.child(
                kui_ui::text_el(ui, line[pos..line.len])
                    .font_mono().text_size(12.0).line_height(19.0).whitespace_nowrap()
                    .text_color(p.faint.opacity(1.0 - fade))
            );
            break;
        }
        if line[pos] == 39 { // '\''
            var end = pos + 1;
            while end < line.len {
                let c = line[end];
                end += 1;
                if c == 39 { break; }
            }
            let fade = chunk_fade_for(s, origin + pos, rm);
            row = row.child(
                kui_ui::text_el(ui, line[pos..end])
                    .font_mono().text_size(12.0).line_height(19.0).whitespace_nowrap()
                    .text_color(lit_col.opacity(1.0 - fade))
            );
            pos = end;
            continue;
        }
        if is_ascii_alnum(line[pos]) {
            var end = pos + 1;
            while end < line.len && is_ascii_alnum(line[end]) { end += 1; }
            let kind = sql_word_kind(line[pos..end]);
            let col = if kind == 1 { kw_col }
                else if kind == 2 { fn_col }
                else if kind == 3 { lit_col }
                else { p.ink };
            let fade = chunk_fade_for(s, origin + pos, rm);
            row = row.child(
                kui_ui::text_el(ui, line[pos..end])
                    .font_mono().text_size(12.0).line_height(19.0).whitespace_nowrap()
                    .text_color(col.opacity(1.0 - fade))
            );
            pos = end;
            continue;
        }
        var end = pos + 1;
        while end < line.len && !is_ascii_alnum(line[end]) && line[end] != 39
            && !(end + 1 < line.len && line[end] == '-' && line[end + 1] == '-')
        {
            end += 1;
        }
        let fade = chunk_fade_for(s, origin + pos, rm);
        row = row.child(
            kui_ui::text_el(ui, line[pos..end])
                .font_mono().text_size(12.0).line_height(19.0).whitespace_nowrap()
                .text_color(p.ink.opacity(1.0 - fade))
        );
        pos = end;
    }
    row
}

fn count_words(text: const u8[:]) -> i64 {
    var count: i64 = 0;
    var in_word = false;
    var i: i64 = 0;
    while i < text.len {
        let ws = is_ws(text[i]);
        if !ws && !in_word {
            count += 1;
            in_word = true;
        } else if ws {
            in_word = false;
        }
        i += 1;
    }
    count
}

fn insight_visible_prefix(text: const u8[:], visible_words: i64) -> const u8[:] {
    if visible_words <= 0 { return ""; }
    var count: i64 = 0;
    var in_word = false;
    var i: i64 = 0;
    while i < text.len {
        let ws = is_ws(text[i]);
        if !ws && !in_word {
            if count == visible_words {
                return text[0..i];
            }
            count += 1;
            in_word = true;
        } else if ws {
            in_word = false;
        }
        i += 1;
    }
    text
}

fn fill_bar_path(dl: kui_ui::DrawList&, x: f32, y: f32, w: f32, h: f32, top_r: f32, bot_r: f32, color: kgpui::Hsla) {
    if w <= 0.1 || h <= 0.1 { return; }
    let tr = min(top_r, min(w * 0.5, h * 0.5));
    let br = min(bot_r, min(w * 0.5, h * 0.5));
    if tr <= 0.05 && br <= 0.05 {
        var pb = kui_ui::PathBuilder { .. };
        pb.move_to(kgpui::Point { x: x, y: y });
        pb.line_to(kgpui::Point { x: x + w, y: y });
        pb.line_to(kgpui::Point { x: x + w, y: y + h });
        pb.line_to(kgpui::Point { x: x, y: y + h });
        pb.close();
        pb.fill_into(dl, color);
        return;
    }
    var pb = kui_ui::PathBuilder { .. };
    let k: f32 = 0.55228475;
    pb.move_to(kgpui::Point { x: x + tr, y: y });
    pb.line_to(kgpui::Point { x: x + w - tr, y: y });
    if tr > 0.05 {
        pb.cubic_to(
            kgpui::Point { x: x + w - tr * (1.0 - k), y: y },
            kgpui::Point { x: x + w, y: y + tr * (1.0 - k) },
            kgpui::Point { x: x + w, y: y + tr },
        );
    }
    pb.line_to(kgpui::Point { x: x + w, y: y + h - br });
    if br > 0.05 {
        pb.cubic_to(
            kgpui::Point { x: x + w, y: y + h - br * (1.0 - k) },
            kgpui::Point { x: x + w - br * (1.0 - k), y: y + h },
            kgpui::Point { x: x + w - br, y: y + h },
        );
    }
    pb.line_to(kgpui::Point { x: x + br, y: y + h });
    if br > 0.05 {
        pb.cubic_to(
            kgpui::Point { x: x + br * (1.0 - k), y: y + h },
            kgpui::Point { x: x, y: y + h - br * (1.0 - k) },
            kgpui::Point { x: x, y: y + h - br },
        );
    }
    pb.line_to(kgpui::Point { x: x, y: y + tr });
    if tr > 0.05 {
        pb.cubic_to(
            kgpui::Point { x: x, y: y + tr * (1.0 - k) },
            kgpui::Point { x: x + tr * (1.0 - k), y: y },
            kgpui::Point { x: x + tr, y: y },
        );
    }
    pb.close();
    pb.fill_into(dl, color);
}

fn choose_chart_x(s: AskYourData&, x: f32, bounds: kui_ui::Bounds) {
    if !s.has_result { return; }
    let offset = s.page * 120;
    let count = min(120, max(0, s.result.categories.len - offset));
    if count <= 0 || bounds.size.width <= 0.0 { return; }
    let plot_w = max(1.0, bounds.size.width - 34.0);
    let f = kui_ui::clampf((x - bounds.origin.x - 34.0) / plot_w, 0.0, 0.9999);
    let next = min(count - 1, max(0, (f * count) as i64));
    s.selected = next;
    s.inspecting = true;
}

fn render_chart_canvas(s: const AskYourData&, ui: kui_ui::Ui&, chart_w: f32, age: f32, dark: bool) -> kui_ui::El {
    let p = kui::paint_get();
    let offset = s.page * 120;
    let count = min(120, max(0, s.result.categories.len - offset));
    let total_h: f32 = 216.0;
    let width = max(1.0, chart_w - 34.0);
    let height: f32 = total_h - 27.0;
    let plot_left: f32 = 34.0;
    let plot_bottom: f32 = height;

    var layer = kui_ui::div(ui).relative().w_full().h(total_h);
    if count <= 0 { return layer; }

    var low: f64 = 0.0;
    var high: f64 = 0.0;
    var ci: i64 = 0;
    while ci < count {
        if s.shown_view == AskDataView.Bars && s.stacked {
            var pos_sum: f64 = 0.0;
            var neg_sum: f64 = 0.0;
            var sj: i64 = 0;
            while sj < s.result.series.len {
                if offset + ci < s.result.series[sj].values.len {
                    let v = s.result.series[sj].values[offset + ci];
                    if is_finite(v) {
                        if v >= 0.0 { pos_sum += v; } else { neg_sum += v; }
                    }
                }
                sj += 1;
            }
            if neg_sum < low { low = neg_sum; }
            if pos_sum > high { high = pos_sum; }
        } else {
            var sj: i64 = 0;
            while sj < s.result.series.len {
                if offset + ci < s.result.series[sj].values.len {
                    let v = s.result.series[sj].values[offset + ci];
                    if is_finite(v) {
                        if v < low { low = v; }
                        if v > high { high = v; }
                    }
                }
                sj += 1;
            }
        }
        ci += 1;
    }

    if !is_finite(high - low) { return layer; }
    if abs(high - low) < 1e-12 {
        high = 1.0;
        low = 0.0;
    }

    let raw_step = (high - low) / 3.0;
    let step_scale = floor(log10(raw_step));
    let unit = max(1e-10, pow(10.0, step_scale));
    var step = unit * 10.0;
    let mults: f64[4] = [1.0, 2.0, 5.0, 10.0];
    var mi: i64 = 0;
    while mi < 4 {
        if mults[mi] * unit >= raw_step {
            step = mults[mi] * unit;
            break;
        }
        mi += 1;
    }
    let max_tick = ceil(high / step) * step;
    let min_tick = floor(low / step) * step;
    let span = max(step, max_tick - min_tick);
    let pitch = width / count;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // Y gridlines + labels
    let tick_count = min(8, max(0, round((max_tick - min_tick) / step) as i64));
    var ti: i64 = 0;
    while ti <= tick_count {
        let val = min_tick + ti * step;
        let row_y = plot_bottom - (((val - min_tick) / span) as f32) * height;
        fill_bar_path(dl, plot_left, row_y, width, 1.0, 0.0, 0.0, p.line.opacity(0.65));
        let lbl = format_value(s.presentation.format, val);
        let lw = kui_ui::measure_text_width(lbl, 10.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        layer = layer.child(
            kui_ui::text_el(ui, lbl)
                .absolute()
                .left(max(0.0, plot_left - 6.0 - lw))
                .top(row_y - 7.0)
                .text_size(10.0)
                .line_height(14.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        );
        ti += 1;
    }

    // Highlighted vertical inspection line
    if s.inspecting && s.selected >= 0 && s.selected < count {
        let gx = plot_left + (s.selected + 0.5) * pitch;
        fill_bar_path(dl, gx, 0.0, 1.0, height, 0.0, 0.0, p.faint.opacity(0.35));
    }

    // Bars or Lines geometry
    if s.shown_view == AskDataView.Bars {
        let stagger = min(0.016, 0.18 / (max(1, count) as f32));
        var bi: i64 = 0;
        while bi < count {
            var pos_acc: f64 = 0.0;
            var neg_acc: f64 = 0.0;
            let grow = if age > 100.0 { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01((age - bi * stagger) / 0.32)) };
            var last_pos: i64 = -1;
            var last_neg: i64 = -1;
            var sj0: i64 = 0;
            while sj0 < s.result.series.len {
                if offset + bi < s.result.series[sj0].values.len {
                    let v0 = s.result.series[sj0].values[offset + bi];
                    if is_finite(v0) {
                        if v0 > 0.0 { last_pos = sj0; }
                        else if v0 < 0.0 { last_neg = sj0; }
                    }
                }
                sj0 += 1;
            }
            var sj: i64 = 0;
            while sj < s.result.series.len {
                var raw_v: f64 = 0.0;
                if offset + bi < s.result.series[sj].values.len {
                    let vv = s.result.series[sj].values[offset + bi];
                    if is_finite(vv) { raw_v = vv; }
                }
                let v = raw_v * grow;
                var a: f64 = 0.0;
                var z: f64 = v;
                if s.stacked {
                    if v >= 0.0 {
                        a = pos_acc;
                        pos_acc += v;
                        z = pos_acc;
                    } else {
                        a = neg_acc;
                        neg_acc += v;
                        z = neg_acc;
                    }
                }
                let ya = plot_bottom - (((a - min_tick) / span) as f32) * height;
                let yz = plot_bottom - (((z - min_tick) / span) as f32) * height;
                let bh = abs(ya - yz);
                if bh > 0.1 {
                    let group = pitch * 0.68;
                    let col_w = if s.stacked { group } else { group / max(1, s.result.series.len) };
                    let start_x = plot_left + bi * pitch + pitch * 0.16 + (if s.stacked { 0.0 } else { sj * col_w });
                    let is_cap = !s.stacked || (if v >= 0.0 { sj == last_pos } else { sj == last_neg });
                    let cap_r = if is_cap { min(3.0, bh * 0.5) } else { 0.0 };
                    let inset: f32 = if s.stacked { 0.0 } else { 0.6 };
                    let seam: f32 = if a == 0.0 { 0.0 } else { min(0.85, bh / 3.0) };
                    let top_y = min(ya, yz) + (if v < 0.0 { seam } else { 0.0 });
                    let draw_w = max(0.5, col_w - inset * 2.0);
                    let draw_h = max(0.1, bh - seam);
                    fill_bar_path(
                        dl,
                        start_x + inset,
                        top_y,
                        draw_w,
                        draw_h,
                        if v >= 0.0 { cap_r } else { 0.0 },
                        if v < 0.0 { cap_r } else { 0.0 },
                        series_palette(dark, sj),
                    );
                }
                sj += 1;
            }
            bi += 1;
        }
    } else {
        let drawn = if age > 100.0 { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01(age / 0.46)) };
        let end_idx = max(0, count - 1) * drawn;
        var sj: i64 = 0;
        while sj < s.result.series.len {
            pb.reset();
            var has_prev = false;
            var prev_x: f32 = 0.0;
            var prev_y: f32 = 0.0;
            var segs: i64 = 0;
            var li: i64 = 0;
            while li < count {
                if li > ceil(end_idx) { break; }
                var finite_ok = false;
                var vv: f64 = 0.0;
                if offset + li < s.result.series[sj].values.len {
                    vv = s.result.series[sj].values[offset + li];
                    finite_ok = is_finite(vv);
                }
                if finite_ok {
                    let px_x = plot_left + (li + 0.5) * pitch;
                    let py_y = plot_bottom - (((vv - min_tick) / span) as f32) * height;
                    if has_prev {
                        let prog = kui_ui::clamp01(end_idx - (li - 1));
                        pb.line_to(kgpui::Point {
                            x: prev_x + (px_x - prev_x) * prog,
                            y: prev_y + (py_y - prev_y) * prog,
                        });
                        segs += 1;
                    } else {
                        pb.move_to(kgpui::Point { x: px_x, y: py_y });
                    }
                    prev_x = px_x;
                    prev_y = py_y;
                    has_prev = true;
                } else {
                    has_prev = false;
                }
                li += 1;
            }
            if segs > 0 {
                pb.stroke_into(dl, 2.0, series_palette(dark, sj), true);
            }
            sj += 1;
        }
    }

    // X-axis labels
    let every = max(1, ceil(46.0 / max(1.0, pitch)) as i64);
    var xi: i64 = 0;
    while xi < count {
        let lbl = s.result.categories[offset + xi].text;
        let lw = kui_ui::measure_text_width(lbl, 10.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let cx = plot_left + (xi + 0.5) * pitch;
        layer = layer.child(
            kui_ui::text_el(ui, lbl)
                .absolute()
                .left(cx - lw * 0.5)
                .top(plot_bottom + 5.0)
                .text_size(10.0)
                .line_height(14.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        );
        xi += every;
    }

    layer.child(kui_ui::canvas_el(ui, chart_w, total_h, dl.vertices).absolute().left(0.0).top(0.0))
}

fn render(s: AskYourData&, ui: kui_ui::Ui&) -> kui_ui::El, AskDataEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let zh = is_zh(ui);
    let rm = is_rm(ui);
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let sid = kui_ui::eid_hash(s.id_str);
    let now = kui_ui::now_secs();
    clear_event(s);

    // Keep question input localized
    s.question.field.label = loc(zh, "Ask a question", "输入问题");
    s.question.field.placeholder = loc(zh, "Ask a question about your data", "输入想查询的问题");

    // Reset copy feedback after 1800ms
    if s.copied_state != 0 && s.copied_at >= 0.0 {
        if now - s.copied_at >= 1.8 {
            s.copied_state = 0;
            s.copied_at = -1.0;
        } else {
            ui.request_animation_frame();
        }
    }

    let action_id = kui_ui::eid_child(sid, "ask-data-action");
    let sql_btn_id = kui_ui::eid_child(sid, "ask-data-sql");
    let copy_id = kui_ui::eid_child(sid, "ask-data-copy");
    let chev_id = kui_ui::eid_child(sid, "ask-data-sql-chevron");
    let retry_id = kui_ui::eid_child(sid, "ask-data-retry");
    let chart_id = kui_ui::eid_child(sid, "ask-data-chart");
    let prev_id = kui_ui::eid_child(sid, "ask-data-previous");
    let next_id = kui_ui::eid_child(sid, "ask-data-next");

    // 1. Handle Escape while question editor is focused -> stop active request
    let q_editor_id = kui_ui::eid_child(s.question.field.id, "editor");
    if ui.is_focused(q_editor_id) && s.active != 0 {
        var ke: i64 = 0;
        while ke < ui.events.len {
            let ev = ui.events[ke];
            if !ev.cancelled && ev.kind == kui_ui::UiEventKind.KeyDown && ui.event_key_name(ev) == "Escape" {
                stop(s);
                ui.events[ke].cancelled = true;
                break;
            }
            ke += 1;
        }
    }

    // 2. Run real question Field editor (borderless inline in 44px bar)
    let card_bounds = ui.bounds_of(sid);
    let est_card_w = if card_bounds.size.width > 64.0 { card_bounds.size.width } else { min(522.0, max(240.0, ui.viewport_w - 24.0)) };
    let q_avail = max(80.0, est_card_w - 108.0);
    var q_ed = kgpui::Editor { .. };
    var q_layout = kgpui::TextLayout { .. };
    let q_ev = s.question.field.field_edit(ui, q_ed, q_layout, q_avail);
    if q_ev == kui::FieldEvent.Submitted {
        if s.active != 0 {
            stop(s);
        } else {
            run(s, zh, rm);
        }
    } else if q_ev == kui::FieldEvent.Changed {
        if s.question.value() != s.run_question {
            invalidate_result(s);
        }
    }
    let q_text_el = s.question.field.field_text(ui, q_ed, q_layout, q_avail, rm);

    // 3. Handle button clicks
    if ui.was_clicked(action_id) {
        if s.active != 0 {
            stop(s);
        } else {
            run(s, zh, rm);
        }
    }
    if ui.was_clicked(sql_btn_id) || ui.was_clicked(chev_id) {
        toggle_sql(s, rm);
    }
    if ui.was_clicked(copy_id) && s.sql.len > 0 {
        let ok = kui::clipboard_write(ui, s.sql);
        s.copied_state = if ok { 1 } else { -1 };
        s.copied_at = now;
        ui.request_animation_frame();
    }
    if ui.was_clicked(retry_id) {
        if run(s, zh, rm) {
            ui.set_focus(action_id, true);
        }
    }

    // 4. Suggestion clicks (when no result and not busy)
    if !s.has_result && s.active == 0 {
        var si: i64 = 0;
        while si < s.suggestions.len {
            let sg_id = eid_ci(sid, "ask-data-suggestion", si);
            if ui.was_clicked(sg_id) {
                set_question_value(s, s.suggestions[si].text);
                if run(s, zh, rm) {
                    ui.set_focus(action_id, false);
                }
            }
            si += 1;
        }
    }

    // 5. View switcher clicks & keyboard navigation
    if s.has_result {
        var vi: i64 = 0;
        while vi < 3 {
            let vid = eid_ci(sid, "ask-data-view", vi);
            if ui.was_clicked(vid) {
                select_view(s, view_by_index(vi), rm);
            } else if ui.is_focused(vid) {
                var ke: i64 = 0;
                while ke < ui.events.len {
                    let ev = ui.events[ke];
                    if !ev.cancelled && ev.kind == kui_ui::UiEventKind.KeyDown {
                        let key = ui.event_key_name(ev);
                        var next_v: i64 = -1;
                        if key == "Left" { next_v = (vi + 2) % 3; }
                        else if key == "Right" { next_v = (vi + 1) % 3; }
                        else if key == "Home" { next_v = 0; }
                        else if key == "End" { next_v = 2; }
                        else if key == "Return" || key == "Enter" || key == "Space" { next_v = vi; }
                        if next_v >= 0 {
                            select_view(s, view_by_index(next_v), rm);
                            ui.set_focus(eid_ci(sid, "ask-data-view", next_v), true);
                            ui.events[ke].cancelled = true;
                            break;
                        }
                    }
                    ke += 1;
                }
            }
            vi += 1;
        }

        // Pagination
        let last_page = if s.result.categories.len > 0 { (s.result.categories.len - 1) / 120 } else { 0 };
        if s.page > last_page { s.page = last_page; }
        if ui.was_clicked(prev_id) && s.page > 0 {
            s.page -= 1;
            s.selected = 0;
        }
        if ui.was_clicked(next_id) && s.page < last_page {
            s.page += 1;
            s.selected = 0;
        }

        // Chart interaction (hover, click/drag, keyboard)
        let chart_bounds = ui.bounds_of(chart_id);
        let offset = s.page * 120;
        let count = min(120, max(0, s.result.categories.len - offset));
        if s.shown_view != AskDataView.Table && count > 0 {
            let over_chart = chart_bounds.size.width > 0.0 && chart_bounds.contains(ui.mouse_pos);
            var ev_i: i64 = 0;
            while ev_i < ui.events.len {
                let ev = ui.events[ev_i];
                if !ev.cancelled {
                    let pt = kui_ui::point(ev.x, ev.y);
                    if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && chart_bounds.contains(pt) {
                        ui.set_focus(chart_id, false);
                        choose_chart_x(s, ev.x, chart_bounds);
                    } else if ev.kind == kui_ui::UiEventKind.MouseMove && chart_bounds.contains(pt) {
                        choose_chart_x(s, ev.x, chart_bounds);
                    }
                }
                ev_i += 1;
            }
            if !over_chart && !ui.is_focused(chart_id) && s.inspecting {
                if ui.has_mouse_move() { s.inspecting = false; }
            }
            if ui.is_focused(chart_id) {
                var ke: i64 = 0;
                while ke < ui.events.len {
                    let ev = ui.events[ke];
                    if !ev.cancelled && ev.kind == kui_ui::UiEventKind.KeyDown {
                        let key = ui.event_key_name(ev);
                        if key == "Escape" {
                            s.inspecting = false;
                            ui.events[ke].cancelled = true;
                            break;
                        } else if key == "Left" {
                            s.selected = max(0, s.selected - 1);
                            s.inspecting = true;
                            ui.events[ke].cancelled = true;
                            break;
                        } else if key == "Right" {
                            s.selected = min(count - 1, s.selected + 1);
                            s.inspecting = true;
                            ui.events[ke].cancelled = true;
                            break;
                        } else if key == "Home" {
                            s.selected = 0;
                            s.inspecting = true;
                            ui.events[ke].cancelled = true;
                            break;
                        } else if key == "End" {
                            s.selected = count - 1;
                            s.inspecting = true;
                            ui.events[ke].cancelled = true;
                            break;
                        }
                    }
                    ke += 1;
                }
            }
        }
    }

    // 6. Clocks & status text
    let state_lbl = match s.status {
        Idle => loc(zh, "Ready", "准备就绪"),
        WritingSql => loc(zh, "Writing SQL", "正在生成查询"),
        RunningQuery => loc(zh, "Running query", "正在查询"),
        Ready => loc(zh, "Result ready", "结果已就绪"),
        Stopped => loc(zh, "Stopped", "已停止"),
        Failed => loc(zh, "Failed", "失败"),
    };
    let busy = s.active != 0;
    var busy_age: f32 = 0.0;
    if busy && !rm {
        ui.request_animation_frame();
        busy_age = s.busy_clock.age(rm);
    }
    let roll_val, roll_active = s.scanned_roll.value(rm);
    if roll_active { ui.request_animation_frame(); }
    let scanned_disp: i64 = if rm { s.scanned } else { max(0, round(roll_val) as i64) };

    // Live region text
    var live_buf: u8[..512] = [];
    if s.has_result {
        append512(live_buf, s.result.title);
        append512(live_buf, " · ");
        let rn = format_number(s.result.row_count);
        append512(live_buf, rn);
        append512(live_buf, " ");
        append512(live_buf, loc(zh, "rows", "行"));
        append512(live_buf, " · ");
        var dbuf: u8[..24] = [];
        format(dbuf, s.result.duration_ms);
        append512(live_buf, dbuf);
        append512(live_buf, "ms. ");
        append512(live_buf, s.result.insight);
    } else {
        append512(live_buf, s.source);
        append512(live_buf, " · ");
        append512(live_buf, state_lbl);
    }

    // 7. Action button (Ask / Stop)
    let action_lbl = if busy { loc(zh, "Stop", "停止") } else { loc(zh, "Ask", "查询") };
    var action_btn = kui::face(ui, "ask-data-action", action_lbl, 32.0, rad, kui::Tone.Primary)
        .id_u64(action_id)
        .size(32.0)
        .hover_bg(kui::primary_hover(p, 0.12));
    if busy {
        action_btn = action_btn.child(kui_ui::div(ui).size(10.0).rounded(2.0).bg(p.inverse));
    } else {
        action_btn = action_btn.child(kui::glyph_icon(ui, kui::Glyph.ArrowUp, 16.0, p.inverse));
    }

    // 8. Root card + question bar
    let q_focused = s.question.field.editor.focused;
    var root = kui_ui::div(ui)
        .id_u64(sid)
        .role(kgpui::Role.Group)
        .aria_label(loc(zh, "Ask your data", "数据问答"))
        .w_full()
        .max_w(522.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .p(12.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(kui_ui::eid_child(s.question.field.id, "shell"))
                        .h(44.0)
                        .flex_row()
                        .items_center()
                        .gap(10.0)
                        .pl(12.0)
                        .pr(5.0)
                        .rounded(rad)
                        .border_1()
                        .border_color(if ui.is_focus_visible(kui_ui::eid_child(s.question.field.id, "editor")) { p.focus } else { p.line })
                        .child(database_mark(ui, p.secondary))
                        .child(kui_ui::div(ui).h(20.0).w(1.0).flex_none().bg(p.line))
                        .child(kui_ui::div(ui).h_full().min_w_0().flex_1().flex_row().items_center().child(q_text_el))
                        .child(action_btn)
                )
        )
        .child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(sid, "ask-data-status"))
                .role(kgpui::Role.Status)
                .absolute()
                .size(1.0)
                .overflow_hidden()
                .child(kui_ui::text_el(ui, live_buf))
        );

    // 9. Generated SQL header bar
    var detail_buf: u8[..96] = [];
    if s.has_result {
        let rn = format_number(s.result.row_count);
        detail_buf.append(rn);
        detail_buf.append(" ");
        let rl = loc(zh, "rows", "行");
        let rem = min(rl.len, 96 - detail_buf.len);
        if rem > 0 { detail_buf.append(rl[0..rem]); }
    } else {
        let rem = min(s.source.len, 96);
        if rem > 0 { detail_buf.append(s.source[0..rem]); }
    }

    var query_aria: u8[..256] = [];
    query_aria.append(loc(zh, "Generated SQL", "生成的查询"));
    query_aria.append(", ");
    let dial_src: const u8[:] = if s.dialect.len > 0 { s.dialect } else { s.source };
    let drem = min(dial_src.len, 256 - query_aria.len);
    if drem > 0 { query_aria.append(dial_src[0..drem]); }
    if query_aria.len + 3 < 256 { query_aria.append(" · "); }
    let det_rem = min(detail_buf.len, 256 - query_aria.len);
    if det_rem > 0 { query_aria.append(detail_buf[0..det_rem]); }

    var query_btn = kui::face(ui, "ask-data-sql", query_aria, 36.0, rad, kui::Tone.Clear)
        .id_u64(sql_btn_id)
        .flex_1()
        .min_w_0()
        .gap(9.0)
        .justify_start()
        .hover_bg(p.hover)
        .expanded(s.sql_open && s.sql.len > 0)
        .tab_index(if s.sql.len > 0 { 0 } else { -1 });
    if s.dialect.len > 0 {
        let brand, has_brand = kui::infer_app_brand(s.dialect);
        if has_brand {
            query_btn = query_btn.child(kui::brand_mark_el(ui, brand, 16.0, p.ink));
        }
    }
    query_btn = query_btn
        .child(
            kui_ui::text_el(ui, loc(zh, "Generated SQL", "生成的查询"))
                .flex_none()
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        )
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .flex_1()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, detail_buf)
                        .text_size(14.0)
                        .text_color(p.faint)
                        .whitespace_nowrap()
                )
        );

    let copy_lbl = if s.copied_state == 1 { loc(zh, "Copied", "已复制") }
        else if s.copied_state == -1 { loc(zh, "Copy failed", "复制失败") }
        else { loc(zh, "Copy SQL", "复制查询") };
    let copy_glyph = if s.copied_state == 1 { kui::Glyph.Check }
        else if s.copied_state == -1 { kui::Glyph.Alert }
        else { kui::Glyph.Copy };
    let copy_btn = kui::face(ui, "ask-data-copy", copy_lbl, 30.0, rad, kui::Tone.Clear)
        .id_u64(copy_id)
        .size(30.0)
        .tab_index(if s.sql.len > 0 { 0 } else { -1 })
        .opacity(if s.sql.len == 0 { 0.4 } else { 1.0 })
        .hover_bg(p.hover)
        .child(kui::glyph_icon(ui, copy_glyph, 16.0, p.secondary));

    let chev_btn = kui::face(ui, "ask-data-sql-chevron", loc(zh, "Toggle SQL", "展开或收起查询"), 28.0, rad, kui::Tone.Clear)
        .id_u64(chev_id)
        .size(28.0)
        .tab_index(-1)
        .hover_bg(p.hover)
        .child(kui::glyph_icon(
            ui,
            if s.sql_open && s.sql.len > 0 { kui::Glyph.Up } else { kui::Glyph.Down },
            14.0,
            p.secondary,
        ));

    var sql_header = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(3.0)
        .px_pad(12.0)
        .h(48.0)
        .border_t_1()
        .border_color(p.line)
        .child(query_btn);

    if s.status != AskDataStatus.Idle {
        if busy && !rm {
            sql_header = sql_header.child(kui::glyph_spinner(ui, 14.0, busy_age, p.faint));
        } else if busy {
            sql_header = sql_header.child(kui::glyph_icon(ui, kui::Glyph.Clock, 14.0, p.faint));
        } else if s.status == AskDataStatus.Ready {
            sql_header = sql_header.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.success));
        } else if s.status == AskDataStatus.Stopped {
            sql_header = sql_header.child(kui::glyph_icon(ui, kui::Glyph.Pause, 14.0, p.secondary));
        } else {
            sql_header = sql_header.child(kui::glyph_icon(ui, kui::Glyph.Alert, 14.0, p.danger));
        }
    }
    sql_header = sql_header.child(copy_btn).child(chev_btn);
    root = root.child(sql_header);

    // 10. Animated SQL code drawer
    let sql_frac_raw, sql_moving = s.sql_reveal.value(rm);
    if sql_moving { ui.request_animation_frame(); }
    let sql_frac = kui_ui::clamp01(sql_frac_raw);
    if sql_frac > 0.001 {
        prune_sql_chunks(s, rm);
        if s.sql_chunks.len > 0 && !busy && !rm {
            ui.request_animation_frame();
        }
        var sql_lines = kui_ui::div(ui)
            .px_pad(9.0)
            .py_pad(10.0)
            .flex_col();
        var line_idx: i64 = 0;
        var pos: i64 = 0;
        while true {
            var next_nl = pos;
            while next_nl < s.sql.len && s.sql[next_nl] != 10 { next_nl += 1; }
            var ln_buf: u8[..16] = [];
            format(ln_buf, line_idx + 1);
            sql_lines = sql_lines.child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(10.0)
                    .h(19.0)
                    .flex_none()
                    .child(
                        kui_ui::div(ui)
                            .w(22.0)
                            .flex_none()
                            .flex_row()
                            .justify_end()
                            .child(
                                kui_ui::text_el(ui, ln_buf)
                                    .font_mono().text_size(12.0).line_height(19.0).text_color(p.faint)
                            )
                    )
                    .child(render_sql_line(ui, s, s.sql[pos..next_nl], pos, p, dark, rm))
            );
            line_idx += 1;
            if next_nl >= s.sql.len { break; }
            pos = next_nl + 1;
        }
        let line_count = max(line_idx, s.reserved_sql_lines);
        let box_h = min(288.0, 22.0 + 19.0 * (line_count as f32));
        root = root.child(
            kui_ui::div(ui)
                .h((box_h + 12.0) * sql_frac)
                .overflow_hidden()
                .child(
                    kui_ui::div(ui)
                        .relative()
                        .ml(12.0).mr(12.0)
                        .h(box_h)
                        .overflow_hidden()
                        .rounded(rad)
                        .bg(p.stage)
                        .border_1()
                        .border_color(p.line)
                        .child(
                            kui_ui::div(ui)
                                .id_u64(kui_ui::eid_child(sid, "ask-data-sql-scroll"))
                                .w_full()
                                .h_full()
                                .overflow_x_scroll()
                                .overflow_y_scroll()
                                .child(sql_lines)
                        )
                )
        );
    }

    // 11. Error banner
    if s.status == AskDataStatus.Failed {
        let retry_lbl = loc(zh, "Try again", "重试");
        root = root.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(sid, "ask-data-error"))
                .role(kgpui::Role.Alert)
                .ml(16.0).mr(16.0)
                .mt(8.0).mb(8.0)
                .px_pad(12.0)
                .py_pad(10.0)
                .rounded(rad)
                .border_1()
                .border_color(p.danger.opacity(0.28))
                .bg(p.danger.opacity(0.05))
                .flex_row()
                .items_center()
                .flex_wrap()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, s.error)
                        .text_size(13.0)
                        .line_height(20.0)
                        .text_color(p.danger)
                )
                .child(
                    kui::face(ui, "ask-data-retry", retry_lbl, 28.0, rad, kui::Tone.Clear)
                        .id_u64(retry_id)
                        .px_pad(8.0)
                        .hover_bg(p.hover)
                        .child(kui_ui::text_el(ui, retry_lbl).text_size(13.0).font_medium().text_color(p.ink))
                )
        );
    }

    // 12. No result yet -> Loading skeleton or Empty suggestions
    if !s.has_result {
        if busy {
            var sub_buf: u8[..96] = [];
            if s.status == AskDataStatus.WritingSql {
                sub_buf.append(loc(zh, "Reading the schema", "正在读取数据库结构"));
            } else {
                let sn = format_number(scanned_disp);
                sub_buf.append(sn);
                if s.has_total {
                    sub_buf.append(" / ");
                    var tb: u8[..24] = [];
                    format(tb, s.total);
                    sub_buf.append(tb);
                    sub_buf.append(" ");
                    let rl = loc(zh, "rows", "行");
                    let rem = min(rl.len, 96 - sub_buf.len);
                    if rem > 0 { sub_buf.append(rl[0..rem]); }
                } else {
                    sub_buf.append(" ");
                    let rl = loc(zh, "rows scanned", "行已扫描");
                    let rem = min(rl.len, 96 - sub_buf.len);
                    if rem > 0 { sub_buf.append(rl[0..rem]); }
                }
            }
            let skel_h: f32[12] = [0.40, 0.54, 0.48, 0.62, 0.44, 0.67, 0.72, 0.63, 0.81, 0.71, 0.90, 0.84];
            var skel_bars = kui_ui::div(ui)
                .h(216.0)
                .pt(22.0)
                .pl(26.0)
                .flex_row()
                .items_end()
                .gap(6.0)
                .border_b_1()
                .border_color(p.line);
            var si2: i64 = 0;
            while si2 < 12 {
                let op: f32 = if rm { 1.0 } else { 0.67 + 0.33 * cos(busy_age * 2.4 - si2 * 0.22) };
                skel_bars = skel_bars.child(
                    kui_ui::div(ui)
                        .flex_1()
                        .h(194.0 * skel_h[si2])
                        .rounded(4.0)
                        .bg(p.stage.opacity(op))
                );
                si2 += 1;
            }
            root = root.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(sid, "ask-data-chart-loading"))
                    .aria_label(loc(zh, "Chart pending", "等待图表"))
                    .border_t_1()
                    .border_color(p.line)
                    .px_pad(16.0)
                    .pt(14.0)
                    .pb(24.0)
                    .flex_col()
                    .gap(15.0)
                    .child(
                        kui_ui::div(ui)
                            .flex_row()
                            .items_center()
                            .gap(8.0)
                            .child(if rm {
                                kui::glyph_icon(ui, kui::Glyph.Clock, 15.0, p.secondary)
                            } else {
                                kui::glyph_spinner(ui, 15.0, busy_age, p.secondary)
                            })
                            .child(
                                kui_ui::div(ui)
                                    .flex_col()
                                    .child(kui_ui::text_el(ui, state_lbl).text_size(14.0).text_color(p.ink))
                                    .child(kui_ui::text_el(ui, sub_buf).text_size(12.0).text_color(p.faint))
                            )
                    )
                    .child(skel_bars)
                    .child(kui_ui::div(ui).h(7.0).w_pct(0.65).bg(p.stage).rounded(4.0))
            );
        }
        if !busy && s.suggestions.len > 0 {
            var hint_buf: u8[..160] = [];
            if zh {
                hint_buf.append("根据 ");
                let r1 = min(s.source.len, 160 - hint_buf.len);
                if r1 > 0 { hint_buf.append(s.source[0..r1]); }
                let tail = " 的只读查询绘制答案。";
                let r2 = min(tail.len, 160 - hint_buf.len);
                if r2 > 0 { hint_buf.append(tail[0..r2]); }
            } else {
                hint_buf.append("Answers use a read-only query on ");
                let r1 = min(s.source.len, 160 - hint_buf.len);
                if r1 > 0 { hint_buf.append(s.source[0..r1]); }
                if hint_buf.len < 160 { hint_buf.push('.'); }
            }
            var sg_col = kui_ui::div(ui)
                .px_pad(12.0)
                .py_pad(16.0)
                .flex_col()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, loc(zh, "Ask in plain words", "用自然语言提问"))
                        .text_size(14.0)
                        .font_medium()
                        .text_color(p.ink)
                )
                .child(
                    kui_ui::text_el(ui, hint_buf)
                        .text_size(13.0)
                        .text_color(p.secondary)
                );
            var sg_i: i64 = 0;
            while sg_i < s.suggestions.len {
                let q_txt = s.suggestions[sg_i].text;
                sg_col = sg_col.child(
                    kui::face(ui, "ask-data-suggestion", q_txt, 32.0, rad, kui::Tone.Surface)
                        .id_u64(eid_ci(sid, "ask-data-suggestion", sg_i))
                        .w_full()
                        .min_w_0()
                        .justify_start()
                        .px_pad(8.0)
                        .border_1()
                        .border_color(p.line)
                        .hover_bg(p.hover)
                        .child(
                            kui_ui::div(ui)
                                .min_w_0()
                                .flex_1()
                                .overflow_hidden()
                                .child(kui_ui::text_el(ui, q_txt).text_size(13.0).text_color(p.ink).whitespace_nowrap())
                        )
                );
                sg_i += 1;
            }
            root = root.child(sg_col);
        }
        return root, s.last_event;
    }

    // 13. Result ready: view fade, header, view switch, legend, chart/table, pagination, insight
    let vf_elapsed = s.view_fade.age(rm);
    if s.shown_view != s.view && (vf_elapsed >= 0.10 || rm) {
        s.shown_view = s.view;
        s.view_fade_from = 0.0;
        s.view_fade.restart(rm);
    }
    var view_alpha: f32 = 1.0;
    if !rm {
        let el_now = s.view_fade.age(rm);
        let dur: f32 = if s.shown_view == s.view { 0.16 } else { 0.10 };
        if el_now < dur { ui.request_animation_frame(); }
        view_alpha = view_opacity(s, el_now);
    }

    // View segmented switch
    var switch_el = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .gap(2.0)
        .p(3.0)
        .rounded(rad)
        .bg(p.stage)
        .border_1()
        .border_color(p.line.opacity(0.5));
    var vi2: i64 = 0;
    while vi2 < 3 {
        let v_opt = view_by_index(vi2);
        let active = s.view == v_opt;
        let v_lbl = match vi2 {
            1 => loc(zh, "Line", "折线图"),
            2 => loc(zh, "Table", "表格"),
            _ => loc(zh, "Bar", "柱状图"),
        };
        var tab_btn = kui::face(ui, "ask-data-view", v_lbl, 34.0, min(rad, 4.0), kui::Tone.Clear)
            .id_u64(eid_ci(sid, "ask-data-view", vi2))
            .px_pad(12.0)
            .border_1()
            .border_color(if active { p.line.opacity(0.65) } else { kgpui::transparent_black() })
            .aria_toggled(if active { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .child(
                kui_ui::text_el(ui, v_lbl)
                    .text_size(14.0)
                    .line_height(20.0)
                    .text_color(if active { p.ink } else { p.secondary })
            );
        if active {
            tab_btn = tab_btn.bg(p.panel);
        } else {
            tab_btn = tab_btn.hover_bg(p.tray.opacity(0.7));
        }
        switch_el = switch_el.child(tab_btn);
        vi2 += 1;
    }

    // Subtitle
    var sub_text: u8[..160] = [];
    if s.presentation.has_subtitle {
        cpy160(sub_text, s.presentation.subtitle);
    } else if s.result.categories.len > 0 {
        let first_c = s.result.categories[0].text;
        let last_c = s.result.categories[s.result.categories.len - 1].text;
        let r1 = min(first_c.len, 160);
        if r1 > 0 { sub_text.append(first_c[0..r1]); }
        if sub_text.len + 5 < 160 { sub_text.append(" – "); }
        let r2 = min(last_c.len, 160 - sub_text.len);
        if r2 > 0 { sub_text.append(last_c[0..r2]); }
        if sub_text.len + 4 < 160 { sub_text.append(" · "); }
        var rcb: u8[..24] = [];
        format(rcb, s.result.row_count);
        let r3 = min(rcb.len, 160 - sub_text.len);
        if r3 > 0 { sub_text.append(rcb[0..r3]); }
        if sub_text.len + 1 < 160 { sub_text.push(' '); }
        let rl = loc(zh, "rows", "行");
        let r4 = min(rl.len, 160 - sub_text.len);
        if r4 > 0 { sub_text.append(rl[0..r4]); }
    }

    var title_col = kui_ui::div(ui)
        .flex_col()
        .min_w_0()
        .child(
            kui_ui::text_el(ui, s.result.title)
                .text_size(14.0)
                .line_height(20.0)
                .font_medium()
                .text_color(p.ink)
        );
    if sub_text.len > 0 {
        title_col = title_col.child(
            kui_ui::text_el(ui, sub_text)
                .text_size(13.0)
                .line_height(20.0)
                .text_color(p.faint)
        );
    }

    root = root.child(
        kui_ui::div(ui)
            .flex_col()
            .px_pad(12.0)
            .pt(16.0)
            .border_t_1()
            .border_color(p.line)
            .gap(12.0)
            .child(title_col)
            .child(switch_el)
    );

    // Legend
    let last_page = if s.result.categories.len > 0 { (s.result.categories.len - 1) / 120 } else { 0 };
    if s.page > last_page { s.page = last_page; }
    let offset = s.page * 120;
    let count = min(120, max(0, s.result.categories.len - offset));
    if count > 0 && s.selected >= count { s.selected = count - 1; }
    if count == 0 { s.selected = 0; }

    var legend_el = kui_ui::div(ui)
        .px_pad(12.0)
        .pt(12.0)
        .pb(10.0)
        .flex_row()
        .flex_wrap()
        .gap_x(16.0)
        .gap_y(4.0);
    var lj: i64 = 0;
    while lj < s.result.series.len {
        var has_lval = false;
        var lval: f64 = 0.0;
        if (s.presentation.legend == AskDataLegend.Auto && s.stacked) || s.presentation.legend == AskDataLegend.Sum {
            var acc: f64 = 0.0;
            var k: i64 = 0;
            while k < s.result.series[lj].values.len {
                let v = s.result.series[lj].values[k];
                if is_finite(v) { acc += v; }
                k += 1;
            }
            lval = acc;
            has_lval = true;
        } else if s.presentation.legend == AskDataLegend.Last {
            var k: i64 = s.result.series[lj].values.len - 1;
            while k >= 0 {
                let v = s.result.series[lj].values[k];
                if is_finite(v) {
                    lval = v;
                    has_lval = true;
                    break;
                }
                k -= 1;
            }
        }
        var item = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(kui_ui::div(ui).size(8.0).rounded(2.5).bg(series_palette(dark, lj)))
            .child(
                kui_ui::text_el(ui, s.result.series[lj].name)
                    .text_size(12.0)
                    .line_height(16.0)
                    .text_color(p.secondary)
            );
        if has_lval {
            let fv = format_value(s.presentation.format, lval);
            item = item.child(
                kui_ui::text_el(ui, fv)
                    .text_size(12.0)
                    .line_height(16.0)
                    .text_color(p.ink)
            );
        }
        legend_el = legend_el.child(item);
        lj += 1;
    }
    root = root.child(legend_el);

    // Visual (Table or Chart)
    var visual = kui_ui::div(ui).w_full().flex_col().opacity(view_alpha);
    if s.shown_view == AskDataView.Table {
        let min_tw = max(320.0, 80.0 + (s.result.series.len as f32) * 80.0 + (if s.stacked { 80.0 } else { 0.0 }));
        let cat_head: const u8[:] = if s.presentation.has_category_label {
            s.presentation.category_label
        } else {
            loc(zh, "Category", "分类")
        };
        var tbl = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(sid, "ask-data-table"))
            .role(kgpui::Role.Table)
            .aria_label(s.result.title)
            .flex_col()
            .min_w(min_tw);

        var hdr = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(sid, "ask-data-head"))
            .role(kgpui::Role.Row)
            .flex_row()
            .border_b_1()
            .border_color(p.line)
            .child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(sid, "ask-data-category-head"))
                    .role(kgpui::Role.ColumnHeader)
                    .h(32.0)
                    .px_pad(12.0)
                    .w(80.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, cat_head).text_size(13.0).line_height(20.0).text_color(p.faint))
            );
        var hj: i64 = 0;
        while hj < s.result.series.len {
            hdr = hdr.child(
                kui_ui::div(ui)
                    .id_u64(eid_ci(sid, "ask-data-series-head", hj))
                    .role(kgpui::Role.ColumnHeader)
                    .h(32.0)
                    .px_pad(12.0)
                    .min_w(80.0)
                    .flex_1()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .child(kui_ui::text_el(ui, s.result.series[hj].name).text_size(13.0).line_height(20.0).text_color(p.faint))
            );
            hj += 1;
        }
        if s.stacked {
            hdr = hdr.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(sid, "ask-data-total-head"))
                    .role(kgpui::Role.ColumnHeader)
                    .h(32.0)
                    .px_pad(12.0)
                    .min_w(80.0)
                    .flex_1()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .child(kui_ui::text_el(ui, loc(zh, "Total", "合计")).text_size(13.0).line_height(20.0).text_color(p.faint))
            );
        }
        tbl = tbl.child(hdr);

        var ri: i64 = 0;
        while ri < count {
            let row_id = eid_ci(sid, "ask-data-row", ri);
            let hovered = ui.is_hovered(row_id);
            if hovered { s.hovered_row = ri; }
            var row_el = kui_ui::div(ui)
                .id_u64(row_id)
                .role(kgpui::Role.Row)
                .flex_row()
                .border_b_1()
                .border_color(p.line)
                .bg(if hovered { p.tray.opacity(0.6) } else { kgpui::transparent_black() })
                .hover_bg(p.tray.opacity(0.6))
                .child(
                    kui_ui::div(ui)
                        .id_u64(eid_ci(sid, "ask-data-row-head", ri))
                        .role(kgpui::Role.RowHeader)
                        .h(32.0)
                        .px_pad(12.0)
                        .w(80.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(kui_ui::text_el(ui, s.result.categories[offset + ri].text).text_size(13.0).line_height(20.0).text_color(p.secondary))
                );
            var cj: i64 = 0;
            while cj < s.result.series.len {
                var cbuf: u8[..48] = [];
                if offset + ri < s.result.series[cj].values.len && is_finite(s.result.series[cj].values[offset + ri]) {
                    cbuf = format_value(s.presentation.format, s.result.series[cj].values[offset + ri]);
                } else {
                    cbuf.append("—");
                }
                row_el = row_el.child(
                    kui_ui::div(ui)
                        .id_u64(eid_ci(sid, "ask-data-cell", ri * max(1, s.result.series.len) + cj))
                        .role(kgpui::Role.Cell)
                        .h(32.0)
                        .px_pad(12.0)
                        .min_w(80.0)
                        .flex_1()
                        .flex_row()
                        .items_center()
                        .justify_end()
                        .child(kui_ui::text_el(ui, cbuf).text_size(13.0).line_height(20.0).text_color(p.ink))
                );
                cj += 1;
            }
            if s.stacked {
                let tbuf = format_value(s.presentation.format, total_at(s.result, offset + ri));
                row_el = row_el.child(
                    kui_ui::div(ui)
                        .id_u64(eid_ci(sid, "ask-data-total", ri))
                        .role(kgpui::Role.Cell)
                        .h(32.0)
                        .px_pad(12.0)
                        .min_w(80.0)
                        .flex_1()
                        .flex_row()
                        .items_center()
                        .justify_end()
                        .child(kui_ui::text_el(ui, tbuf).text_size(13.0).line_height(20.0).font_medium().text_color(p.ink))
                );
            }
            tbl = tbl.child(row_el);
            ri += 1;
        }

        visual = visual.child(
            kui_ui::div(ui)
                .relative()
                .h(216.0)
                .ml(12.0).mr(12.0)
                .rounded(rad)
                .overflow_hidden()
                .border_1()
                .border_color(p.line)
                .child(
                    kui_ui::div(ui)
                        .id_u64(kui_ui::eid_child(sid, "ask-data-table-scroll"))
                        .w_full()
                        .h_full()
                        .overflow_x_scroll()
                        .overflow_y_scroll()
                        .child(tbl)
                )
        );
    } else {
        var plot_age: f32 = 999.0;
        if !rm {
            plot_age = s.plot.age(rm);
            let end_t: f32 = if s.shown_view == AskDataView.Lines {
                0.46
            } else {
                let n = max(1, count) as f32;
                let step_t = min(0.016, 0.18 / n);
                0.32 + step_t * max(0, count - 1)
            };
            if plot_age < end_t { ui.request_animation_frame(); }
        }
        let cb = ui.bounds_of(chart_id);
        let chart_w = if cb.size.width > 40.0 { cb.size.width } else { max(120.0, est_card_w - 26.0) };

        var readout: u8[..512] = [];
        if count == 0 {
            append512(readout, loc(zh, "No data", "暂无数据"));
        } else {
            readout = chart_readout(s.result, offset + s.selected, s.presentation, s.stacked, loc(zh, "Total", "合计"));
        }

        var chart_box = kui_ui::div(ui)
            .id_u64(chart_id)
            .role(kgpui::Role.Group)
            .aria_label(s.result.title)
            .aria_value(readout)
            .tab_index(0)
            .focus_ring(p.focus)
            .h(216.0)
            .ml(12.0).mr(12.0)
            .relative()
            .child(render_chart_canvas(s, ui, chart_w, plot_age, dark));

        if s.inspecting && count > 0 {
            let pos_frac = (s.selected + 0.5) / (count as f32);
            var tip = kui_ui::div(ui)
                .absolute()
                .top(10.0)
                .max_w(chart_w * 0.7)
                .px_pad(10.0)
                .py_pad(7.0)
                .rounded(rad)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .child(kui_ui::text_el(ui, readout).text_size(12.0).text_color(p.ink));
            if pos_frac < 0.5 {
                tip = tip.right(6.0);
            } else {
                tip = tip.left(34.0);
            }
            chart_box = chart_box.child(tip);
        }

        visual = visual
            .child(chart_box)
            .child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(sid, "ask-data-readout"))
                    .absolute()
                    .size(1.0)
                    .overflow_hidden()
                    .role(kgpui::Role.Status)
                    .child(kui_ui::text_el(ui, readout).text_size(12.0).text_color(p.secondary))
            );
    }
    root = root.child(visual);

    // Pagination bar
    if last_page > 0 {
        var pg_buf: u8[..96] = [];
        pg_buf.append(loc(zh, "Showing", "显示"));
        pg_buf.push(' ');
        var b1: u8[..16] = []; format(b1, offset + 1); pg_buf.append(b1);
        pg_buf.append("–");
        var b2: u8[..16] = []; format(b2, offset + count); pg_buf.append(b2);
        pg_buf.append(" / ");
        var b3: u8[..16] = []; format(b3, s.result.categories.len); pg_buf.append(b3);

        var pages = kui_ui::div(ui)
            .px_pad(12.0)
            .pt(8.0)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(6.0)
            .child(kui_ui::text_el(ui, pg_buf).text_size(12.0).text_color(p.secondary));
        if s.page > 0 {
            let pl = loc(zh, "Previous", "上一页");
            pages = pages.child(
                kui::face(ui, "ask-data-previous", pl, 32.0, rad, kui::Tone.Clear)
                    .id_u64(prev_id)
                    .px_pad(8.0)
                    .hover_bg(p.hover)
                    .child(kui_ui::text_el(ui, pl).text_size(13.0).font_medium().text_color(p.ink))
            );
        }
        if s.page < last_page {
            let nl = loc(zh, "Next", "下一页");
            pages = pages.child(
                kui::face(ui, "ask-data-next", nl, 32.0, rad, kui::Tone.Clear)
                    .id_u64(next_id)
                    .px_pad(8.0)
                    .hover_bg(p.hover)
                    .child(kui_ui::text_el(ui, nl).text_size(13.0).font_medium().text_color(p.ink))
            );
        }
        root = root.child(pages);
    }

    // AI insight with progressive word reveal
    if s.result.insight.len > 0 {
        let words = count_words(s.result.insight);
        let steps = (words + 3) / 4;
        let end_t: f32 = 0.20 + steps * 0.034;
        let age_t, age_active = s.plot.time(end_t, rm);
        if age_active { ui.request_animation_frame(); }
        let shown_text: const u8[:] = if rm || age_t >= end_t {
            s.result.insight
        } else {
            let elapsed = max(0.0, age_t - 0.20);
            let vis_words = ((elapsed / 0.034) as i64) * 4;
            insight_visible_prefix(s.result.insight, vis_words)
        };
        root = root.child(
            kui_ui::div(ui)
                .min_h(40.0)
                .mt(8.0)
                .px_pad(12.0)
                .flex_row()
                .items_start()
                .gap(8.0)
                .child(kui_ui::div(ui).flex_none().mt(3.0).child(sparkle_mark(ui, p.secondary)))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(
                            kui_ui::text_el(ui, shown_text)
                                .text_size(13.0)
                                .line_height(20.0)
                                .text_color(p.secondary)
                        )
                )
        );
    }

    return root.pb(12.0), s.last_event;
}

// ---- Demo host (extra_story/inputs.rs "ask-your-data") ----

struct AskDemo {
    view: AskYourData = AskYourData {},
    sample: i64 = 0, // 0=Signups, 1=Revenue, 2=Churn
    fail_next: bool = false,
    stage: i64 = 0, // 0=idle, 1=writing_sql, 2=running_query
    req_id: u64 = 0,
    started_at: f64 = -1.0,
    sql_sent_lines: i64 = 0,
}

var demo_slots: AskDemo[>..] = [];

fn demo_question(zh: bool, s: i64) -> const u8[:] {
    match s {
        1 => loc(zh, "Monthly recurring revenue by region in 2026", "2026 年各地区每月经常性收入"),
        2 => loc(zh, "Monthly churn rate by plan since May", "五月以来各套餐的每月流失率"),
        _ => loc(zh, "Weekly signups by plan since August", "八月以来每周各套餐的注册量"),
    }
}

fn demo_sql_count(s: i64) -> i64 {
    match s { 1 => 10, 2 => 11, _ => 12 }
}

fn demo_sql_line(s: i64, line: i64) -> const u8[:] {
    if s == 1 {
        return match line {
            0 => "-- Monthly recurring revenue by region",
            1 => "SELECT",
            2 => "  date_trunc('month', recorded_at)::date AS month,",
            3 => "  region,",
            4 => "  sum(monthly_amount) AS recurring_revenue",
            5 => "FROM sample_revenue",
            6 => "WHERE recorded_at >= DATE '2026-01-01'",
            7 => "  AND recorded_at < DATE '2026-10-01'",
            8 => "GROUP BY month, region",
            _ => "ORDER BY month, region;",
        };
    }
    if s == 2 {
        return match line {
            0 => "-- Monthly churn rate by plan",
            1 => "SELECT",
            2 => "  date_trunc('month', recorded_at)::date AS month,",
            3 => "  plan,",
            4 => "  avg(churn_pct) AS churn_rate",
            5 => "FROM sample_churn",
            6 => "WHERE recorded_at >= DATE '2026-05-01'",
            7 => "  AND recorded_at < DATE '2026-10-01'",
            8 => "  AND plan IN ('Pro', 'Team', 'Enterprise')",
            9 => "GROUP BY month, plan",
            _ => "ORDER BY month, plan;",
        };
    }
    match line {
        0 => "-- Weekly signups for completed weeks",
        1 => "SELECT",
        2 => "  date_trunc('week', u.created_at)::date AS week,",
        3 => "  p.name AS plan,",
        4 => "  count(*) AS signups",
        5 => "FROM sample_users u",
        6 => "JOIN sample_subscriptions s ON u.id = s.user_id",
        7 => "JOIN sample_plans p ON p.id = s.plan_id",
        8 => "WHERE u.created_at >= DATE '2026-08-03'",
        9 => "  AND u.created_at < DATE '2026-10-26'",
        10 => "GROUP BY week, plan",
        _ => "ORDER BY week, plan;",
    }
}

fn demo_build_result(zh: bool, s: i64) -> AskDataResult, AskDataPresentation, bool {
    if s == 1 {
        let cats: AskCat[9] = [
            cat_new(loc(zh, "Jan", "一月")), cat_new(loc(zh, "Feb", "二月")), cat_new(loc(zh, "Mar", "三月")),
            cat_new(loc(zh, "Apr", "四月")), cat_new(loc(zh, "May", "五月")), cat_new(loc(zh, "Jun", "六月")),
            cat_new(loc(zh, "Jul", "七月")), cat_new(loc(zh, "Aug", "八月")), cat_new(loc(zh, "Sep", "九月")),
        ];
        let na: f64[9] = [182.0, 189.0, 197.0, 204.0, 215.0, 223.0, 236.0, 244.0, 258.0];
        let eu: f64[9] = [96.0, 101.0, 104.0, 111.0, 117.0, 124.0, 129.0, 138.0, 146.0];
        let ap: f64[9] = [31.0, 34.0, 38.0, 41.0, 47.0, 52.0, 58.0, 63.0, 71.0];
        let ser: AskDataSeries[3] = [
            series_new(loc(zh, "North America", "北美"), na[..]),
            series_new(loc(zh, "Europe", "欧洲"), eu[..]),
            series_new(loc(zh, "Asia Pacific", "亚太"), ap[..]),
        ];
        let r = result_new(loc(zh, "Monthly recurring revenue by region", "各地区每月经常性收入"), cats[..], ser[..])
            .with_meta(27, 386)
            .with_insight(loc(
                zh,
                "Asia Pacific grew from $31k to $71k. September MRR was $475k, 54% above January.",
                "亚太收入由 3.1 万美元增至 7.1 万美元。九月经常性收入为 47.5 万美元，较一月增长 54%。",
            ));
        let pr = presentation_default()
            .with_subtitle(loc(zh, "Jan to Sep 2026 · monthly revenue", "2026 年 1 至 9 月 · 月度收入"))
            .with_category_label(loc(zh, "Month", "月"))
            .with_view(AskDataView.Lines)
            .with_legend(AskDataLegend.Last)
            .with_format(AskValueFormat.CurrencyK);
        return r, pr, true;
    }
    if s == 2 {
        let cats: AskCat[5] = [
            cat_new(loc(zh, "May", "五月")), cat_new(loc(zh, "Jun", "六月")), cat_new(loc(zh, "Jul", "七月")),
            cat_new(loc(zh, "Aug", "八月")), cat_new(loc(zh, "Sep", "九月")),
        ];
        let s0: f64[5] = [4.8, 4.6, 4.9, 4.2, 3.9];
        let s1: f64[5] = [3.1, 2.9, 2.7, 2.6, 2.3];
        let s2: f64[5] = [1.2, 0.9, 1.1, 0.8, 0.7];
        let ser: AskDataSeries[3] = [
            series_new("Pro", s0[..]),
            series_new(loc(zh, "Team", "团队"), s1[..]),
            series_new(loc(zh, "Enterprise", "企业"), s2[..]),
        ];
        let r = result_new(loc(zh, "Monthly churn rate by plan", "各套餐每月流失率"), cats[..], ser[..])
            .with_meta(15, 172)
            .with_insight(loc(
                zh,
                "Churn fell across all paid plans. In September Pro reached 3.9% and Team reached 2.3%.",
                "付费套餐的流失率均下降。九月 Pro 降至 3.9%，团队套餐降至 2.3%。",
            ));
        let pr = presentation_default()
            .with_subtitle(loc(zh, "May to Sep 2026 · paid plans", "2026 年 5 至 9 月 · 付费套餐"))
            .with_category_label(loc(zh, "Month", "月"))
            .with_view(AskDataView.Bars)
            .with_legend(AskDataLegend.Auto)
            .with_format(AskValueFormat.Percent1);
        return r, pr, false;
    }
    let cats: AskCat[12] = [
        cat_new(loc(zh, "Aug 3", "8月3日")), cat_new(loc(zh, "Aug 10", "8月10日")), cat_new(loc(zh, "Aug 17", "8月17日")),
        cat_new(loc(zh, "Aug 24", "8月24日")), cat_new(loc(zh, "Aug 31", "8月31日")), cat_new(loc(zh, "Sep 7", "9月7日")),
        cat_new(loc(zh, "Sep 14", "9月14日")), cat_new(loc(zh, "Sep 21", "9月21日")), cat_new(loc(zh, "Sep 28", "9月28日")),
        cat_new(loc(zh, "Oct 5", "10月5日")), cat_new(loc(zh, "Oct 12", "10月12日")), cat_new(loc(zh, "Oct 19", "10月19日")),
    ];
    let f0: f64[12] = [58.0, 61.0, 55.0, 63.0, 45.0, 60.0, 64.0, 59.0, 62.0, 57.0, 61.0, 56.0];
    let f1: f64[12] = [24.0, 26.0, 27.0, 29.0, 25.0, 31.0, 33.0, 34.0, 36.0, 35.0, 38.0, 40.0];
    let f2: f64[12] = [9.0, 10.0, 11.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 17.0, 18.0, 19.0];
    let f3: f64[12] = [2.0, 2.0, 3.0, 2.0, 3.0, 3.0, 4.0, 3.0, 4.0, 4.0, 5.0, 5.0];
    let ser: AskDataSeries[4] = [
        series_new(loc(zh, "Free", "免费"), f0[..]),
        series_new("Pro", f1[..]),
        series_new(loc(zh, "Team", "团队"), f2[..]),
        series_new(loc(zh, "Enterprise", "企业"), f3[..]),
    ];
    let r = result_new(loc(zh, "Weekly signups by plan", "每周各套餐的注册量"), cats[..], ser[..])
        .with_meta(48, 214)
        .with_insight(loc(
            zh,
            "Pro grew 67%, from 24 to 40 weekly signups, and Team more than doubled. Free hovered near 60 except for a dip around Labor Day.",
            "Pro 每周注册量从 24 增至 40，增长 67%，团队套餐则增加了一倍多。免费套餐保持在 60 左右，劳动节前后一度回落。",
        ));
    let pr = presentation_default()
        .with_subtitle(loc(zh, "Aug 3 to Oct 25 · 1,284 signups", "8月3日至10月25日 · 1,284 次注册"))
        .with_category_label(loc(zh, "Week", "周"))
        .with_view(AskDataView.Bars)
        .with_legend(AskDataLegend.Auto)
        .with_format(AskValueFormat.Default);
    return r, pr, true;
}

fn demo_infer_sample(q: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i + 4 <= q.len {
        let b0 = q[i]; let b1 = q[i + 1]; let b2 = q[i + 2];
        if (b0 == 'r' || b0 == 'R') && (b1 == 'e' || b1 == 'E') && (b2 == 'v' || b2 == 'V') { return 1; }
        if (b0 == 'c' || b0 == 'C') && (b1 == 'h' || b1 == 'H') && (b2 == 'u' || b2 == 'U') { return 2; }
        i += 1;
    }
    var j: i64 = 0;
    while j + 6 <= q.len {
        if q[j..j + 6] == "收入" { return 1; }
        if q[j..j + 6] == "流失" { return 2; }
        j += 1;
    }
    0
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = is_zh(ui);
    let rm = is_rm(ui);
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let _slot_idx = ui.preview_slot;
    while demo_slots.len <= _slot_idx { demo_slots.push(AskDemo {}); }
    let st .= demo_slots[_slot_idx];

    if ui.begin_demo("demo:ask-your-data", true) {
        let sugs: AskSuggestion[3] = [
            suggestion_new(demo_question(zh, 0)),
            suggestion_new(demo_question(zh, 1)),
            suggestion_new(demo_question(zh, 2)),
        ];
        var v = new("analytics", zh)
            .with_id("ask-your-data-demo")
            .with_dialect("PostgreSQL")
            .with_suggestions(sugs[..]);
        set_question_value(v, demo_question(zh, 0));
        // Complete initial sample ready state
        let _ = run(v, zh, true);
        let gen_id = v.active_request();
        let nlines = demo_sql_count(0);
        let _ = reserve_sql_lines(v, gen_id, nlines);
        var li: i64 = 0;
        while li < nlines {
            if li > 0 { let _ = append_sql(v, gen_id, "\n", true); }
            let _ = append_sql(v, gen_id, demo_sql_line(0, li), true);
            li += 1;
        }
        let _ = finish_sql(v, gen_id, zh, true);
        let qid = v.active_request();
        let res, pr, stacked = demo_build_result(zh, 0);
        set_stacked(v, stacked);
        let _ = finish_query_presented(v, qid, res, pr, true);
        v.sql_open = false;
        v.sql_reveal.reset(0.0);
        st = AskDemo {
            view: v,
            sample: 0,
            fail_next: false,
            stage: 0,
            req_id: 0,
            started_at: -1.0,
            sql_sent_lines: 0,
        };
    }

    let fail_id = kui_ui::eid_hash("ask-example-fail");
    if ui.was_clicked(fail_id) {
        st.fail_next = !st.fail_next;
    }

    // Sample buttons
    let now = kui_ui::now_secs();
    var si: i64 = 0;
    while si < 3 {
        let sbtn = kui_ui::eid_index(kui_ui::eid_hash("ask-sample-btn"), si);
        if ui.was_clicked(sbtn) {
            st.sample = si;
            set_question_value(st.view, demo_question(zh, si));
            if run(st.view, zh, rm) {
                st.stage = 1;
                st.req_id = st.view.active_request();
                st.started_at = now;
                st.sql_sent_lines = 0;
                let _ = reserve_sql_lines(st.view, st.req_id, demo_sql_count(si));
                ui.request_animation_frame();
            }
        }
        si += 1;
    }

    // Advance host pipeline simulation
    if st.stage == 1 && st.view.active_request() == st.req_id {
        let elapsed = now - st.started_at;
        let total_lines = demo_sql_count(st.sample);
        let want: i64 = if rm { total_lines } else { min(total_lines, ((elapsed / 0.055) as i64) + 1) };
        while st.sql_sent_lines < want {
            if st.sql_sent_lines > 0 { let _ = append_sql(st.view, st.req_id, "\n", rm); }
            let _ = append_sql(st.view, st.req_id, demo_sql_line(st.sample, st.sql_sent_lines), rm);
            st.sql_sent_lines += 1;
        }
        if rm || st.sql_sent_lines >= total_lines {
            let _ = finish_sql(st.view, st.req_id, zh, rm);
            st.stage = 2;
            st.req_id = st.view.active_request();
            st.started_at = now;
        }
        ui.request_animation_frame();
    } else if st.stage == 2 && st.view.active_request() == st.req_id {
        let elapsed = now - st.started_at;
        if st.fail_next && (rm || elapsed >= 0.35) {
            st.fail_next = false;
            let _ = fail(st.view, st.req_id, loc(zh, "Sample query timed out. Try again.", "样例查询超时，请重试。"));
            st.stage = 0;
            st.req_id = 0;
        } else if rm || elapsed >= 0.52 {
            let res, pr, stacked = demo_build_result(zh, st.sample);
            set_stacked(st.view, stacked);
            let _ = finish_query_presented(st.view, st.req_id, res, pr, rm);
            st.stage = 0;
            st.req_id = 0;
        } else {
            let scanned_now = min(1284, max(120, ((elapsed / 0.52) * 1284.0) as i64));
            let _ = progress(st.view, st.req_id, scanned_now, true, 1284, rm);
            ui.request_animation_frame();
        }
    } else if st.stage != 0 {
        st.stage = 0;
        st.req_id = 0;
    }

    let card, ev = render(st.view, ui);
    if ev == AskDataEvent.GenerateSql {
        st.sample = demo_infer_sample(st.view.last_req_text);
        st.stage = 1;
        st.req_id = st.view.last_req_id;
        st.started_at = now;
        st.sql_sent_lines = 0;
        let _ = reserve_sql_lines(st.view, st.req_id, demo_sql_count(st.sample));
        ui.request_animation_frame();
    } else if ev == AskDataEvent.Cancelled {
        st.stage = 0;
        st.req_id = 0;
    }

    var sample_bar = kui_ui::div(ui).flex_row().flex_wrap().gap(6.0);
    var sj: i64 = 0;
    while sj < 3 {
        let lbl = match sj {
            1 => loc(zh, "Revenue", "收入"),
            2 => loc(zh, "Churn", "流失率"),
            _ => loc(zh, "Signups", "注册量"),
        };
        let active = st.sample == sj;
        sample_bar = sample_bar.child(
            kui::face(ui, "ask-sample-btn", lbl, 28.0, rad, if active { kui::Tone.Surface } else { kui::Tone.Clear })
                .id_u64(kui_ui::eid_index(kui_ui::eid_hash("ask-sample-btn"), sj))
                .px_pad(10.0)
                .border_1()
                .border_color(if active { p.line } else { kgpui::transparent_black() })
                .hover_bg(p.hover)
                .child(kui_ui::text_el(ui, lbl).text_size(12.0).text_color(if active { p.ink } else { p.secondary }))
        );
        sj += 1;
    }

    let fail_lbl = if st.fail_next {
        loc(zh, "Next query will fail", "下次查询将失败")
    } else {
        loc(zh, "Simulate a failed query", "模拟一次查询失败")
    };

    kui_ui::div(ui)
        .w_full()
        .max_w(522.0)
        .flex_col()
        .gap(10.0)
        .child(card)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(sample_bar)
                .child(
                    kui::face(ui, "ask-example-fail", fail_lbl, 28.0, rad, kui::Tone.Clear)
                        .id_u64(fail_id)
                        .px_pad(6.0)
                        .hover_bg(p.hover)
                        .child(
                            kui_ui::text_el(ui, fail_lbl)
                                .text_size(12.0)
                                .text_color(if st.fail_next { p.danger } else { p.secondary })
                        )
                )
        )
}
