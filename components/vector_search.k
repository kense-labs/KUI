// VectorSearch — Host-supplied search results presented on an illustrative two-dimensional plane.
// Direct pure-K port of upstream KUI `registry/src/components/vector_search.rs`
// and `apps/story/src/extra_story/charts.rs` ("vector-search").

namespace kui_vector_search;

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

const DURATION: f32 = 18.0;

struct VectorDocument {
    id: u8[..48] = [],
    title: u8[..96] = [],
    topic: u8[..48] = [],
    source: u8[..64] = [],
    x: f32 = 0.0,
    y: f32 = 0.0,
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

struct VectorLink {
    a: u8[..48] = [],
    b: u8[..48] = [],
}

struct VectorMatch {
    document: u8[..48] = [],
    score: f32 = 0.0,
}

enum VectorSearchStatus {
    Waiting,
    Searching,
    Ready,
    Failed,
}

struct VectorSearchSnapshot {
    query: u8[..160] = [],
    query_x: f32 = 0.0,
    query_y: f32 = 0.0,
    dimensions: i64 = 1536,
    documents: VectorDocument[..64] = [],
    links: VectorLink[..128] = [],
    matches: VectorMatch[..32] = [],
    status: VectorSearchStatus = VectorSearchStatus.Ready,
    message: u8[..160] = [],
}

struct VectorStageChanged {
    stage: i64 = 0,
}

struct VectorPlaybackChanged {
    paused: bool = false,
}

struct VectorSearch {
    id_str: const u8[:] = "vector-search",
    snapshot: VectorSearchSnapshot = VectorSearchSnapshot {},
    elapsed: f32 = 0.0,
    last_secs: f64 = -1.0,
    paused: bool = false,
    visible: bool = true,
    selected: i64 = -1,
    plane_w: f32 = 0.0,
    has_stage_event: bool = false,
    stage_event: VectorStageChanged = VectorStageChanged {},
    has_playback_event: bool = false,
    playback_event: VectorPlaybackChanged = VectorPlaybackChanged {},
}

fn is_finite_f32(v: f32) -> bool {
    v == v && v > -1.0e30 && v < 1.0e30
}

fn coordinate(value: f32) -> f32 {
    if !is_finite_f32(value) { return 0.0; }
    if value < -1.0 { return -1.0; }
    if value > 1.0 { return 1.0; }
    value
}

fn clamp01(v: f32) -> f32 {
    if v < 0.0 { return 0.0; }
    if v > 1.0 { return 1.0; }
    v
}

fn vs_s48(s: const u8[:]) -> u8[..48] {
    var b: u8[..48] = [];
    let tk = min(s.len, 48);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn vs_s64(s: const u8[:]) -> u8[..64] {
    var b: u8[..64] = [];
    let tk = min(s.len, 64);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn vs_s96(s: const u8[:]) -> u8[..96] {
    var b: u8[..96] = [];
    let tk = min(s.len, 96);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn vs_s160(s: const u8[:]) -> u8[..160] {
    var b: u8[..160] = [];
    let tk = min(s.len, 160);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn doc_new(
    id: const u8[:],
    title: const u8[:],
    topic: const u8[:],
    x: f32,
    y: f32,
    color: kgpui::Hsla,
) -> VectorDocument {
    VectorDocument {
        id: vs_s48(id),
        title: vs_s96(title),
        topic: vs_s48(topic),
        source: [],
        x: x,
        y: y,
        color: color,
    }
}

fn doc_with_source(d: VectorDocument&, src: const u8[:]) {
    d.source = vs_s64(src);
}

fn match_new(document: const u8[:], score: f32) -> VectorMatch {
    VectorMatch { document: vs_s48(document), score: score }
}

fn link_new(a: const u8[:], b: const u8[:]) -> VectorLink {
    VectorLink { a: vs_s48(a), b: vs_s48(b) }
}

fn copy_docs(src: const VectorDocument[:]) -> VectorDocument[..64] {
    var dst: VectorDocument[..64] = [];
    var i: i64 = 0;
    while i < src.len && i < 64 {
        dst.push(src[i]);
        i += 1;
    }
    dst
}

fn copy_links(src: const VectorLink[:]) -> VectorLink[..128] {
    var dst: VectorLink[..128] = [];
    var i: i64 = 0;
    while i < src.len && i < 128 {
        dst.push(src[i]);
        i += 1;
    }
    dst
}

fn copy_matches(src: const VectorMatch[:]) -> VectorMatch[..32] {
    var dst: VectorMatch[..32] = [];
    var i: i64 = 0;
    while i < src.len && i < 32 {
        dst.push(src[i]);
        i += 1;
    }
    dst
}

fn snapshot_new(
    query: const u8[:],
    documents: const VectorDocument[:],
    matches: const VectorMatch[:],
) -> VectorSearchSnapshot {
    VectorSearchSnapshot {
        query: vs_s160(query),
        query_x: 0.0,
        query_y: 0.0,
        dimensions: 1536,
        documents: copy_docs(documents),
        links: [],
        matches: copy_matches(matches),
        status: VectorSearchStatus.Ready,
        message: [],
    }
}

fn snapshot_with_message(s: VectorSearchSnapshot&, msg: const u8[:]) {
    s.message = vs_s160(msg);
}

fn new_with_snapshot(snapshot: VectorSearchSnapshot, id_str: const u8[:] = "vector-search") -> VectorSearch {
    VectorSearch {
        id_str: id_str,
        snapshot: snapshot,
        elapsed: 0.0,
        last_secs: -1.0,
        paused: false,
        visible: true,
        selected: -1,
        plane_w: 0.0,
        has_stage_event: false,
        stage_event: VectorStageChanged {},
        has_playback_event: false,
        playback_event: VectorPlaybackChanged {},
    }
}

fn new(id_str: const u8[:]) -> VectorSearch {
    new_with_snapshot(VectorSearchSnapshot {}, id_str)
}

fn set_snapshot(vs: VectorSearch&, snapshot: VectorSearchSnapshot) {
    vs.snapshot = snapshot;
    vs.elapsed = 0.0;
    vs.selected = -1;
    vs.last_secs = -1.0;
}

fn set_visible(vs: VectorSearch&, visible: bool) {
    if vs.visible != visible {
        vs.visible = visible;
        vs.last_secs = -1.0;
    }
}

fn set_paused(vs: VectorSearch&, paused: bool) {
    if vs.paused != paused {
        vs.paused = paused;
        vs.last_secs = -1.0;
        vs.has_playback_event = true;
        vs.playback_event = VectorPlaybackChanged { paused: paused };
    }
}

fn set_stage(vs: VectorSearch&, raw_stage: i64) {
    var stage = raw_stage;
    if stage < 0 { stage = 0; }
    if stage > 3 { stage = 3; }
    vs.elapsed = ((stage) + 0.75) * DURATION / 4.0;
    vs.selected = stage;
    set_paused(vs, true);
    vs.has_stage_event = true;
    vs.stage_event = VectorStageChanged { stage: stage };
}

fn take_stage_event(vs: VectorSearch&) -> bool, VectorStageChanged {
    let had = vs.has_stage_event;
    let ev = vs.stage_event;
    vs.has_stage_event = false;
    return had, ev;
}

fn take_playback_event(vs: VectorSearch&) -> bool, VectorPlaybackChanged {
    let had = vs.has_playback_event;
    let ev = vs.playback_event;
    vs.has_playback_event = false;
    return had, ev;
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

fn find_doc_idx(docs: const VectorDocument[:], id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < docs.len {
        if str_eq(docs[i].id, id) { return i; }
        i += 1;
    }
    -1
}

fn append_str128(buf: u8[..128]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && buf.len < 128 {
        buf.push(s[i]);
        i += 1;
    }
}

fn append_str256(buf: u8[..256]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && buf.len < 256 {
        buf.push(s[i]);
        i += 1;
    }
}

fn append_int128(buf: u8[..128]&, v: i64) {
    var tmp: u8[..32] = [];
    format(tmp, v);
    append_str128(buf, tmp);
}

fn append_int256(buf: u8[..256]&, v: i64) {
    var tmp: u8[..32] = [];
    format(tmp, v);
    append_str256(buf, tmp);
}

fn fmt_score(v: f32) -> u8[..24] {
    var b: u8[..24] = [];
    if !is_finite_f32(v) {
        let dash = "—";
        var i: i64 = 0;
        while i < dash.len { b.push(dash[i]); i += 1; }
        return b;
    }
    var neg = false;
    var av = v;
    if av < 0.0 {
        neg = true;
        av = -av;
    }
    let hundredths = floor((av * 100.0) + 0.5) as i64;
    let whole = hundredths / 100;
    let frac = hundredths - whole * 100;
    if neg && hundredths > 0 { b.push('-'); }
    var wb: u8[..24] = [];
    format(wb, whole);
    var i: i64 = 0;
    while i < wb.len && b.len < 20 {
        b.push(wb[i]);
        i += 1;
    }
    b.push('.');
    let d1 = frac / 10;
    let d2 = frac - d1 * 10;
    b.push('0' + (d1 as u8));
    b.push('0' + (d2 as u8));
    b
}

fn eid_ci(p: u64, name: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(p, name), i)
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

fn stage_label(zh: bool, i: i64) -> const u8[:] {
    match i {
        0 => if zh { "嵌入" } else { "Embed" },
        1 => if zh { "索引" } else { "Index" },
        2 => if zh { "查询" } else { "Query" },
        _ => if zh { "排序" } else { "Rank" },
    }
}

fn stage_hint_text(zh: bool, i: i64) -> const u8[:] {
    match i {
        0 => if zh { "每个文档在投影空间中对应一个点。" } else { "Each document becomes a point in the projected space." },
        1 => if zh { "索引连接相关的文档向量。" } else { "The index links related document vectors." },
        2 => if zh { "查询进入与文档相同的空间。" } else { "The query enters the same space as the documents." },
        _ => if zh { "宿主提供最相近的文档及其评分。" } else { "The host supplies the nearest documents and their scores." },
    }
}

fn status_label(zh: bool, st: VectorSearchStatus) -> const u8[:] {
    match st {
        .Waiting => if zh { "等待" } else { "Waiting" },
        .Searching => if zh { "检索中" } else { "Searching" },
        .Ready => if zh { "已完成" } else { "Ready" },
        .Failed => if zh { "失败" } else { "Failed" },
    }
}

fn iso_x(w: f32, x: f32, y: f32) -> f32 {
    w * (0.5 + (x - y) * 0.24)
}

fn iso_y(h: f32, x: f32, y: f32) -> f32 {
    h * (0.48 + (x + y) * 0.215)
}

fn draw_circle(dl: kui_ui::DrawList&, cx: f32, cy: f32, r: f32, col: kgpui::Hsla) {
    var pb = kui_ui::PathBuilder { .. };
    pb.add_circle(cx, cy, r, 20);
    pb.fill_into(dl, col);
}

fn draw_line(dl: kui_ui::DrawList&, x0: f32, y0: f32, x1: f32, y1: f32, w: f32, col: kgpui::Hsla) {
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kgpui::Point { x: x0, y: y0 });
    pb.line_to(kgpui::Point { x: x1, y: y1 });
    pb.stroke_into(dl, w, col, true);
}

fn plane_canvas(
    ui: kui_ui::Ui&,
    w: f32,
    h: f32,
    stage: i64,
    embedded: i64,
    ready: bool,
    snap: const VectorSearchSnapshot&,
    p: kui::Paint,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };

    // Drop slab shadow plane (+7px Y)
    var shadow = kui_ui::PathBuilder { .. };
    shadow.move_to(kgpui::Point { x: iso_x(w, -1.0, -1.0), y: iso_y(h, -1.0, -1.0) + 7.0 });
    shadow.line_to(kgpui::Point { x: iso_x(w, 1.0, -1.0), y: iso_y(h, 1.0, -1.0) + 7.0 });
    shadow.line_to(kgpui::Point { x: iso_x(w, 1.0, 1.0), y: iso_y(h, 1.0, 1.0) + 7.0 });
    shadow.line_to(kgpui::Point { x: iso_x(w, -1.0, 1.0), y: iso_y(h, -1.0, 1.0) + 7.0 });
    shadow.close();
    shadow.fill_into(dl, p.line);

    // Main plane surface
    var plane = kui_ui::PathBuilder { .. };
    plane.move_to(kgpui::Point { x: iso_x(w, -1.0, -1.0), y: iso_y(h, -1.0, -1.0) });
    plane.line_to(kgpui::Point { x: iso_x(w, 1.0, -1.0), y: iso_y(h, 1.0, -1.0) });
    plane.line_to(kgpui::Point { x: iso_x(w, 1.0, 1.0), y: iso_y(h, 1.0, 1.0) });
    plane.line_to(kgpui::Point { x: iso_x(w, -1.0, 1.0), y: iso_y(h, -1.0, 1.0) });
    plane.close();
    plane.fill_into(dl, p.panel);

    // 8x8 isometric grid (0.8px, p.line @ 0.7)
    var gi: i64 = 0;
    while gi <= 8 {
        let v = (gi as f32) * 0.25 - 1.0;
        draw_line(dl, iso_x(w, v, -1.0), iso_y(h, v, -1.0), iso_x(w, v, 1.0), iso_y(h, v, 1.0), 0.8, p.line.opacity(0.70));
        draw_line(dl, iso_x(w, -1.0, v), iso_y(h, -1.0, v), iso_x(w, 1.0, v), iso_y(h, 1.0, v), 0.8, p.line.opacity(0.70));
        gi += 1;
    }

    let qx = iso_x(w, coordinate(snap.query_x), coordinate(snap.query_y));
    let qy = iso_y(h, coordinate(snap.query_x), coordinate(snap.query_y));

    // HNSW index links (stage >= 1, 1.0px p.line)
    if stage >= 1 {
        var li: i64 = 0;
        while li < snap.links.len {
            let ai = find_doc_idx(snap.documents, snap.links[li].a);
            let bi = find_doc_idx(snap.documents, snap.links[li].b);
            if ai >= 0 && bi >= 0 {
                let da = snap.documents[ai];
                let db = snap.documents[bi];
                let ax = coordinate(da.x);
                let ay = coordinate(da.y);
                let bx = coordinate(db.x);
                let by = coordinate(db.y);
                draw_line(dl, iso_x(w, ax, ay), iso_y(h, ax, ay), iso_x(w, bx, by), iso_y(h, bx, by), 1.0, p.line);
            }
            li += 1;
        }
    }

    // Embedded document points (r = 4.0)
    let emb_c = if embedded > snap.documents.len { snap.documents.len } else if embedded < 0 { 0 } else { embedded };
    var di: i64 = 0;
    while di < emb_c {
        let doc = snap.documents[di];
        let dx = coordinate(doc.x);
        let dy = coordinate(doc.y);
        draw_circle(dl, iso_x(w, dx, dy), iso_y(h, dx, dy), 4.0, doc.color);
        di += 1;
    }

    // Query vector point (r = 6.0, no outer halo) at stage >= 2
    if stage >= 2 {
        draw_circle(dl, qx, qy, 6.0, p.bright);
    }

    // Ranked match rays & halos at stage >= 3 && ready
    if stage >= 3 && ready {
        var mi: i64 = 0;
        while mi < snap.matches.len {
            let idx = find_doc_idx(snap.documents, snap.matches[mi].document);
            if idx >= 0 {
                let doc = snap.documents[idx];
                let dx = coordinate(doc.x);
                let dy = coordinate(doc.y);
                let mx = iso_x(w, dx, dy);
                let my = iso_y(h, dx, dy);
                draw_line(dl, qx, qy, mx, my, 1.5, p.bright.opacity(0.50));
                draw_circle(dl, mx, my, 11.0, p.bright.opacity(0.16));
                draw_circle(dl, mx, my, 4.0, doc.color);
            }
            mi += 1;
        }
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render(vs: VectorSearch&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let compact = ui.viewport_w < 470.0;
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let root_id = kui_ui::eid_hash(vs.id_str);
    let play_id = kui_ui::eid_child(root_id, "vector-play");
    let stages_id = kui_ui::eid_child(root_id, "vector-search-stages");
    let plane_id = kui_ui::eid_child(root_id, "vector-search-plane");

    // Measure responsive plane width from previous layout bounds or viewport.
    let prev_b = ui.bounds_of(plane_id);
    var plane_w: f32 = vs.plane_w;
    if prev_b.size.width > 1.0 {
        plane_w = prev_b.size.width;
    } else if plane_w <= 1.0 {
        let h_pad: f32 = if compact { 16.0 } else { 32.0 };
        plane_w = min(554.0, ui.viewport_w) - h_pad;
    }
    if plane_w < 160.0 { plane_w = 160.0; }
    vs.plane_w = plane_w;
    let plane_h: f32 = if compact { 210.0 } else { 350.0 };

    // Handle play/pause and stage selection clicks + keyboard activation.
    if key_activates(ui, play_id) {
        set_paused(vs, !vs.paused);
    }

    var stage_focused = ui.is_focused(stages_id);
    var si: i64 = 0;
    while si < 4 {
        let sid = eid_ci(root_id, "vector-stage", si);
        if key_activates(ui, sid) {
            set_stage(vs, si);
        }
        if ui.is_focused(sid) {
            stage_focused = true;
        }
        si += 1;
    }

    if stage_focused {
        let cur_i = if vs.selected >= 0 { vs.selected } else { min(3, floor(clamp01(vs.elapsed / DURATION) * 4.0) as i64) };
        var nav_next: i64 = -1;
        if ui.key_pressed_named("Left") { nav_next = if cur_i > 0 { cur_i - 1 } else { 0 }; }
        else if ui.key_pressed_named("Right") { nav_next = if cur_i < 3 { cur_i + 1 } else { 3 }; }
        else if ui.key_pressed_named("Home") { nav_next = 0; }
        else if ui.key_pressed_named("End") { nav_next = 3; }
        if nav_next >= 0 {
            set_stage(vs, nav_next);
        }
    }

    // Advance playback clock.
    let now = kui_ui::now_secs();
    let playing = vs.visible && !vs.paused && !reduced;
    if playing {
        if vs.last_secs < 0.0 {
            vs.last_secs = now;
        } else {
            let raw_dt = now - vs.last_secs;
            vs.last_secs = now;
            if raw_dt > 0.0 {
                let dt = if raw_dt > 0.10 { 0.10 } else { raw_dt };
                var next_e = vs.elapsed + (dt as f32);
                while next_e >= DURATION { next_e -= DURATION; }
                vs.elapsed = next_e;
            }
        }
        vs.selected = -1;
        ui.request_animation_frame();
    } else {
        vs.last_secs = now;
    }

    let t: f32 = if reduced && vs.selected < 0 {
        1.0
    } else {
        clamp01(vs.elapsed / DURATION)
    };
    let stage: i64 = if vs.selected >= 0 {
        vs.selected
    } else {
        min(3, floor(t * 4.0) as i64)
    };
    let ready = vs.snapshot.status == VectorSearchStatus.Ready;
    let doc_count = vs.snapshot.documents.len;
    let embedded: i64 = if stage == 0 {
        let c = ceil((t * 4.0 * (doc_count)) as f64) as i64;
        if c > doc_count { doc_count } else if c < 0 { 0 } else { c }
    } else {
        doc_count
    };

    // Accessible description for plane.
    var desc_buf: u8[..256] = [];
    append_str256(desc_buf, if zh { "向量检索示意" } else { "Illustrative vector search" });
    append_str256(desc_buf, ". ");
    append_str256(desc_buf, if zh { "查询" } else { "Query" });
    append_str256(desc_buf, ": ");
    append_str256(desc_buf, vs.snapshot.query);
    append_str256(desc_buf, ". ");
    append_str256(desc_buf, if zh { "文档" } else { "Documents" });
    append_str256(desc_buf, ": ");
    append_int256(desc_buf, doc_count);
    append_str256(desc_buf, ". ");
    append_str256(desc_buf, if zh { "结果" } else { "Results" });
    append_str256(desc_buf, ": ");
    append_int256(desc_buf, vs.snapshot.matches.len);
    append_str256(desc_buf, ".");

    // Play/pause button (32x32 Tone::Surface).
    let play_btn = face_u64(
        ui,
        play_id,
        if vs.paused { if zh { "播放" } else { "Play" } } else { if zh { "暂停" } else { "Pause" } },
        32.0,
        16.0,
        kui::Tone.Surface,
    )
        .w(32.0).h(32.0).flex_none().p(0.0).rounded(999.0)
        .border_1().border_color(p.line)
        .aria_toggled(if vs.paused { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .child(kui::glyph_icon(ui, if vs.paused { kui::Glyph.Play } else { kui::Glyph.Pause }, 16.0, p.secondary));

    // 4-stage scrubber group.
    var steps_row = kui_ui::div(ui)
        .id_u64(stages_id)
        .role(kgpui::Role.Group)
        .tab_index(0)
        .aria_label(if zh { "检索阶段" } else { "Search stages" })
        .flex().flex_1().min_w(0.0).gap(6.0);

    var st_i: i64 = 0;
    while st_i < 4 {
        let current = st_i == stage;
        let sid = eid_ci(root_id, "vector-stage", st_i);
        var aria_s: u8[..128] = [];
        append_int128(aria_s, st_i + 1);
        append_str128(aria_s, " ");
        append_str128(aria_s, stage_label(zh, st_i));

        let step_el = face_u64(ui, sid, aria_s, 40.0, 0.0, kui::Tone.Clear)
            .flex_1().min_w(0.0).h(40.0)
            .flex().flex_col().justify_center().gap(6.0)
            .text_size(12.0).line_height(15.6)
            .text_color(if current { p.ink } else { p.faint })
            .aria_toggled(if current { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .child(kui_ui::div(ui).whitespace_nowrap().truncate().text(stage_label(zh, st_i)))
            .child(
                kui_ui::div(ui)
                    .w_full().h(2.0).rounded(999.0)
                    .bg(if current { p.faint } else { p.line })
                    .overflow_hidden()
                    .child(
                        kui_ui::div(ui)
                            .h_full()
                            .w_pct(if st_i <= stage { 1.0 } else { 0.0 })
                            .rounded(999.0)
                            .bg(p.bright)
                    )
            );
        steps_row = steps_row.child(step_el);
        st_i += 1;
    }

    // Isometric plane.
    let plane = kui_ui::div(ui)
        .id_u64(plane_id)
        .role(kgpui::Role.Image)
        .aria_label(desc_buf)
        .w_full().min_w(0.0).h(plane_h)
        .child(plane_canvas(ui, plane_w, plane_h, stage, embedded, ready, vs.snapshot, p));

    // Metrics strip (border_t_1 + border_b_1, 3 equal columns).
    var m0_val: u8[..128] = [];
    append_int128(m0_val, embedded);
    append_str128(m0_val, "/");
    append_int128(m0_val, doc_count);

    var m1_val: u8[..128] = [];
    append_int128(m1_val, if stage >= 1 { vs.snapshot.links.len } else { 0 });

    var m2_val: u8[..128] = [];
    append_int128(m2_val, if stage == 3 && ready { vs.snapshot.matches.len } else { 0 });

    let metrics_row = kui_ui::div(ui)
        .w_full().flex().gap(0.0)
        .border_t_1().border_b_1().border_color(p.line)
        .child(
            kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(0.0).py_pad(8.0).px_pad(10.0)
                .child(kui_ui::div(ui).text_size(12.0).line_height(16.0).text_color(p.faint).text(if zh { "已嵌入" } else { "Embedded" }))
                .child(kui_ui::div(ui).text_size(16.0).line_height(22.0).font_medium().text_color(p.ink).text(m0_val))
        )
        .child(
            kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(0.0).py_pad(8.0).px_pad(10.0)
                .border_l_1().border_color(p.line)
                .child(kui_ui::div(ui).text_size(12.0).line_height(16.0).text_color(p.faint).text(if zh { "连接" } else { "Links" }))
                .child(kui_ui::div(ui).text_size(16.0).line_height(22.0).font_medium().text_color(p.ink).text(m1_val))
        )
        .child(
            kui_ui::div(ui).flex_1().min_w(0.0).flex().flex_col().gap(0.0).py_pad(8.0).px_pad(10.0)
                .border_l_1().border_color(p.line)
                .child(kui_ui::div(ui).text_size(12.0).line_height(16.0).text_color(p.faint).text(if zh { "匹配" } else { "Matches" }))
                .child(kui_ui::div(ui).text_size(16.0).line_height(22.0).font_medium().text_color(p.ink).text(m2_val))
        );

    // Projection sample (up to 16 documents, bipolar signed bar chart).
    var dims_buf: u8[..128] = [];
    append_int128(dims_buf, vs.snapshot.dimensions);
    append_str128(dims_buf, " ");
    append_str128(dims_buf, if zh { "维" } else { "dimensions" });

    var sample_title: const u8[:] = vs.snapshot.query;
    if stage < 2 && doc_count > 0 {
        let prev_idx = if embedded > 0 { embedded - 1 } else { 0 };
        if prev_idx < doc_count {
            sample_title = vs.snapshot.documents[prev_idx].title;
        }
    }

    var bars_row = kui_ui::div(ui)
        .relative().w_full().h(26.0).flex().gap(3.0)
        .child(
            kui_ui::div(ui)
                .absolute().left(0.0).right(0.0).top(12.0).h(1.0)
                .bg(p.line)
        );

    let sample_n = if doc_count > 16 { 16 } else { doc_count };
    var bi: i64 = 0;
    while bi < sample_n {
        let doc = vs.snapshot.documents[bi];
        let val = if (bi % 2) == 0 { coordinate(doc.x) } else { coordinate(doc.y) };
        let bh = max(1.0, abs(val) * 12.0);
        let btop: f32 = if val < 0.0 { 13.0 } else { 13.0 - bh };
        let bar_col = if stage > 0 || bi < embedded { doc.color } else { p.line };
        bars_row = bars_row.child(
            kui_ui::div(ui).relative().flex_1().h_full().min_w(0.0)
                .child(
                    kui_ui::div(ui)
                        .absolute().left(0.0).right(0.0)
                        .top(btop).h(bh)
                        .rounded(1.0)
                        .bg(bar_col)
                )
        );
        bi += 1;
    }

    let proj_section = kui_ui::div(ui)
        .w_full().flex().flex_col().gap(4.0)
        .child(
            kui_ui::div(ui).w_full().flex().justify_between().flex_wrap().gap(6.0)
                .child(kui_ui::div(ui).text_size(12.0).line_height(16.0).text_color(p.faint).text(if zh { "投影样例" } else { "Projection sample" }))
                .child(kui_ui::div(ui).text_size(12.0).line_height(16.0).text_color(p.faint).text(dims_buf))
        )
        .child(
            kui_ui::div(ui)
                .text_size(14.0).line_height(20.0).font_medium().text_color(p.ink)
                .text(sample_title)
        )
        .child(bars_row);

    // Nearest documents list / status hint.
    var results_col = kui_ui::div(ui)
        .w_full().flex().flex_col().gap(6.0)
        .child(
            kui_ui::div(ui)
                .text_size(12.0).line_height(20.0).text_color(p.faint)
                .text(if zh { "相关文档" } else { "Nearest documents" })
        );

    if stage >= 3 && ready {
        var mi: i64 = 0;
        while mi < vs.snapshot.matches.len {
            let m = vs.snapshot.matches[mi];
            let idx = find_doc_idx(vs.snapshot.documents, m.document);
            if idx >= 0 {
                let doc = vs.snapshot.documents[idx];
                let score_s = fmt_score(m.score);
                let bar_w: f32 = if is_finite_f32(m.score) { clamp01(m.score) } else { 0.0 };
                var rank_s: u8[..128] = [];
                append_int128(rank_s, mi + 1);
                let score_col = kui_ui::mix_color(p.ink, p.bright, 0.70);

                results_col = results_col.child(
                    kui_ui::div(ui)
                        .w_full().flex().flex_col().gap(6.0)
                        .child(
                            kui_ui::div(ui).w_full().flex().items_center().gap(8.0)
                                .child(
                                    kui_ui::div(ui)
                                        .w(12.0).flex_none()
                                        .text_size(12.0).text_color(p.faint)
                                        .text(rank_s)
                                )
                                .child(
                                    kui_ui::div(ui)
                                        .flex_1().min_w(0.0)
                                        .text_size(14.0).line_height(20.0).font_medium()
                                        .text_color(p.ink).truncate()
                                        .text(doc.title)
                                )
                                .child(
                                    kui_ui::div(ui)
                                        .text_size(12.0).font_medium()
                                        .text_color(score_col)
                                        .whitespace_nowrap()
                                        .text(score_s)
                                )
                        )
                        .child(
                            kui_ui::div(ui)
                                .w_full().h(3.0).rounded(999.0).bg(p.line).overflow_hidden()
                                .child(
                                    kui_ui::div(ui)
                                        .h_full().w_pct(bar_w).rounded(999.0).bg(p.bright)
                                )
                        )
                );
            }
            mi += 1;
        }
    } else {
        results_col = results_col.child(
            kui_ui::div(ui)
                .text_size(12.0).line_height(16.0).text_color(p.faint)
                .text(status_label(zh, vs.snapshot.status))
        );
    }

    // Borderless root container matching upstream (`max_w(554)`, `gap(16/24)`, `px(8/16)`, `py(32)`).
    var root = kui_ui::div(ui)
        .id_u64(root_id)
        .role(kgpui::Role.Group)
        .aria_label(if zh { "向量检索示意" } else { "Vector search illustration" })
        .w_full().max_w(554.0).min_w(0.0)
        .px_pad(if compact { 8.0 } else { 16.0 })
        .py_pad(32.0)
        .flex().flex_col().gap(if compact { 16.0 } else { 24.0 })
        .text_color(p.ink)
        .child(
            kui_ui::div(ui).w_full().flex().items_center().gap(8.0)
                .child(play_btn)
                .child(steps_row)
        )
        .child(plane)
        .child(
            kui_ui::div(ui)
                .text_size(14.0).line_height(20.0).text_color(p.secondary)
                .text(stage_hint_text(zh, stage))
        )
        .child(metrics_row)
        .child(proj_section)
        .child(
            kui_ui::div(ui)
                .w_full().pt(12.0).border_t_1().border_color(p.line)
                .child(results_col)
        );

    if vs.snapshot.message.len > 0 {
        root = root.child(
            kui_ui::div(ui)
                .text_size(12.0).line_height(16.0).text_color(p.faint)
                .text(vs.snapshot.message)
        );
    }

    root
}

fn demo_snapshot(zh: bool) -> VectorSearchSnapshot {
    let billing_c = kui_ui::rgb(0xe0a46b);
    let access_c = kui_ui::rgb(0x9b84d6);
    let deploy_c = kui_ui::rgb(0x62b5d0);

    var docs: VectorDocument[..64] = [];
    docs.push(doc_new("bill-1", if zh { "退款" } else { "Refund a charge" }, if zh { "计费" } else { "Billing" }, -0.75, -0.45, billing_c));
    docs.push(doc_new("bill-2", if zh { "更新卡片" } else { "Update a card" }, if zh { "计费" } else { "Billing" }, -0.48, -0.62, billing_c));
    docs.push(doc_new("bill-3", if zh { "下载发票" } else { "Download invoices" }, if zh { "计费" } else { "Billing" }, -0.55, -0.25, billing_c));
    docs.push(doc_new("access-1", if zh { "轮换 API 密钥" } else { "Rotate an API key" }, if zh { "权限" } else { "Access" }, 0.05, 0.10, access_c));
    docs.push(doc_new("access-2", if zh { "设置令牌范围" } else { "Scope API tokens" }, if zh { "权限" } else { "Access" }, 0.30, 0.18, access_c));
    docs.push(doc_new("access-3", if zh { "撤销会话" } else { "Revoke a session" }, if zh { "权限" } else { "Access" }, 0.12, 0.42, access_c));
    docs.push(doc_new("deploy-1", if zh { "回滚部署" } else { "Roll back a deploy" }, if zh { "部署" } else { "Deploy" }, 0.58, -0.64, deploy_c));
    docs.push(doc_new("deploy-2", if zh { "预览环境" } else { "Preview environments" }, if zh { "部署" } else { "Deploy" }, 0.80, -0.34, deploy_c));
    docs.push(doc_new("deploy-3", if zh { "添加域名" } else { "Add a domain" }, if zh { "部署" } else { "Deploy" }, 0.46, -0.28, deploy_c));

    var links: VectorLink[..128] = [];
    links.push(link_new("bill-1", "bill-2"));
    links.push(link_new("bill-2", "bill-3"));
    links.push(link_new("access-1", "access-2"));
    links.push(link_new("access-2", "access-3"));
    links.push(link_new("deploy-1", "deploy-2"));
    links.push(link_new("deploy-2", "deploy-3"));

    var matches: VectorMatch[..32] = [];
    matches.push(match_new("access-1", 0.94));
    matches.push(match_new("access-2", 0.91));
    matches.push(match_new("access-3", 0.88));

    VectorSearchSnapshot {
        query: vs_s160(if zh { "如何在不中断服务的情况下轮换 API 密钥？" } else { "How do I rotate an API key without downtime?" }),
        query_x: 0.0,
        query_y: 0.30,
        dimensions: 1536,
        documents: docs,
        links: links,
        matches: matches,
        status: VectorSearchStatus.Ready,
        message: [],
    }
}

var demo_vs: VectorSearch = VectorSearch {};
var demo_init: bool = false;
var demo_zh: bool = false;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if !demo_init {
        demo_init = true;
        demo_zh = zh;
        demo_vs = new_with_snapshot(demo_snapshot(zh), "vector-search");
    } else if demo_zh != zh {
        demo_zh = zh;
        demo_vs.snapshot = demo_snapshot(zh);
    }
    kui_ui::div(ui)
        .w_full().min_w(0.0)
        .flex().justify_center()
        .child(render(demo_vs, ui))
}
