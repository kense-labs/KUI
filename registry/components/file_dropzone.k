// FileDropzone — Local attachments with per-attempt tickets, bounded validation, dashed dropzone, and animated row reveal.
// Source-to-source pure-K translation of KUI registry/src/components/file_dropzone.rs and apps/story/src/family_story/forms.rs.

namespace kui_file_dropzone;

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
import primitives.form_chrome;
import primitives.form_files;
import primitives.glyph;

enum UploadState {
    Uploading,
    Uploaded,
    Failed,
}

enum FileEventKind {
    None,
    Upload,
    Removed,
}

struct OwnedFile {
    name: u8[..96] = [],
    mime: u8[..48] = [],
    bytes: i64 = 0,
}

fn own_file(f: kui::PickedFile) -> OwnedFile {
    var n: u8[..96] = [];
    let nl = min(96, f.name.len);
    if nl > 0 { n.append(f.name[0..nl]); }
    var m: u8[..48] = [];
    let ml = min(48, f.mime.len);
    if ml > 0 { m.append(f.mime[0..ml]); }
    OwnedFile { name: n, mime: m, bytes: f.bytes }
}

struct FileEvent {
    kind: FileEventKind = FileEventKind.None,
    ticket: i64 = 0,
    file: OwnedFile = OwnedFile {},
}

struct FileRow {
    file: OwnedFile = OwnedFile {},
    state: UploadState = UploadState.Uploaded,
    fail_msg: u8[..96] = [],
    ticket: i64 = 0,
    progress_val: f32 = 1.0,
    progress: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    reveal: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
}

struct DepartingRow {
    index: i64 = 0,
    row: FileRow = FileRow {},
}

struct ExtEntry {
    s: u8[..16] = [],
}

struct FileDropzone {
    id_str: const u8[:],
    label: const u8[:] = "",
    description: const u8[:] = "",
    max_bytes: i64 = 10485760,
    max_count: i64 = 8,
    sequence: i64 = 0,
    accept: ExtEntry[..16] = [],
    rows: FileRow[..32] = [],
    departing: DepartingRow[..16] = [],
    hover_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    drag_active: bool = false,
    error_code: i64 = 0, // 0 none, 1 limit, 2 too large, 3 bad type
    error_file: u8[..96] = [],
    last_event: FileEvent = FileEvent {},
}

fn dropzone_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "dropzone")
}

fn retry_id(id: const u8[:], ticket: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "retry"), ticket)
}

fn remove_id(id: const u8[:], ticket: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "remove"), ticket)
}

fn new(id: const u8[:], label: const u8[:], max_bytes: i64, max_count: i64) -> FileDropzone {
    FileDropzone {
        id_str: id,
        label: label,
        description: "",
        max_bytes: max_bytes,
        max_count: max_count,
        sequence: 0,
        accept: [],
        rows: [],
        departing: [],
        hover_slide: kui_ui::slide_snappy(0.0),
        drag_active: false,
        error_code: 0,
        error_file: [],
        last_event: FileEvent {},
    }
}

fn with_description(fd: FileDropzone, desc: const u8[:]) -> FileDropzone {
    FileDropzone { description: desc, ..fd }
}

fn with_extensions(fd: FileDropzone, exts: const (const u8[:])[:]) -> FileDropzone {
    var out = fd;
    out.accept.resize(0);
    var i: i64 = 0;
    while i < exts.len && out.accept.len < 16 {
        let e = exts[i];
        let trimmed = if e.len > 0 && e[0] == '.' { e[1..e.len] } else { e };
        var ent = ExtEntry {};
        let n = min(16, trimmed.len);
        if n > 0 { ent.s.append(trimmed[0..n]); }
        out.accept.push(ent);
        i += 1;
    }
    out
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn eq_ci(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if lower_ascii(a[i]) != lower_ascii(b[i]) { return false; }
        i += 1;
    }
    true
}

fn ends_with_ext(name: const u8[:], ext: const u8[:]) -> bool {
    if ext.len > name.len { return false; }
    eq_ci(name[(name.len - ext.len)..name.len], ext)
}

fn file_ext(name: const u8[:]) -> const u8[:] {
    var i = name.len - 1;
    while i >= 0 {
        if name[i] == '.' { return name[(i + 1)..name.len]; }
        i -= 1;
    }
    ""
}

fn is_allowed_ext(fd: const FileDropzone&, name: const u8[:]) -> bool {
    if fd.accept.len == 0 { return true; }
    let ext = file_ext(name);
    var i: i64 = 0;
    while i < fd.accept.len {
        if eq_ci(fd.accept[i].s, ext) { return true; }
        i += 1;
    }
    false
}

fn copy_small(dst: u8[..96]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(96, src.len);
    if n > 0 { dst.append(src[0..n]); }
}

fn seed(fd: FileDropzone&, file: kui::PickedFile, state: UploadState, fail_msg: const u8[:] = "") {
    fd.sequence += 1;
    var row = FileRow {
        file: own_file(file),
        state: state,
        ticket: fd.sequence,
        progress_val: if state == UploadState.Uploaded { 1.0 } else { 0.0 },
        progress: kui_ui::slide_snappy(1.0),
        reveal: kui_ui::slide_snappy(1.0),
        ..
    };
    copy_small(row.fail_msg, fail_msg);
    if fd.rows.len < 32 {
        let idx = fd.rows.len;
        fd.rows.resize(idx + 1, FileRow {});
        fd.rows[idx] = row;
    }
}

fn enqueue(fd: FileDropzone&, files: const kui::PickedFile[:]) -> i64 {
    fd.error_code = 0;
    fd.error_file.resize(0);
    var added: i64 = 0;
    var i: i64 = 0;
    while i < files.len {
        let f = files[i];
        if fd.rows.len >= fd.max_count {
            fd.error_code = 1;
            break;
        }
        if f.bytes > fd.max_bytes {
            fd.error_code = 2;
            copy_small(fd.error_file, f.name);
            i += 1;
            continue;
        }
        if !is_allowed_ext(fd, f.name) {
            fd.error_code = 3;
            i += 1;
            continue;
        }
        fd.sequence += 1;
        let of = own_file(f);
        let row = FileRow {
            file: of,
            state: UploadState.Uploading,
            ticket: fd.sequence,
            progress_val: 0.0,
            progress: kui_ui::slide_snappy(0.0),
            reveal: kui_ui::slide_snappy(0.0),
            ..
        };
        if fd.rows.len < 32 {
            let idx = fd.rows.len;
            fd.rows.resize(idx + 1, FileRow {});
            fd.rows[idx] = row;
        }
        fd.last_event = FileEvent { kind: FileEventKind.Upload, ticket: fd.sequence, file: of };
        added += 1;
        i += 1;
    }
    added
}

fn rows(fd: const FileDropzone&) -> const FileRow[:] {
    fd.rows
}

fn report(
    fd: FileDropzone&,
    ticket: i64,
    state: UploadState,
    progress_val: f32 = 0.0,
    fail_msg: const u8[:] = "",
    rm: bool = false,
) -> bool {
    var i: i64 = 0;
    while i < fd.rows.len {
        if fd.rows[i].ticket == ticket && fd.rows[i].state == UploadState.Uploading {
            let v = match state {
                Uploading => kui_ui::clamp01(progress_val),
                Uploaded => 1.0,
                Failed => 0.0,
            };
            fd.rows[i].progress_val = v;
            fd.rows[i].progress.duration(v, 0.20, rm);
            fd.rows[i].state = state;
            copy_small(fd.rows[i].fail_msg, fail_msg);
            return true;
        }
        i += 1;
    }
    false
}

fn set_drag_over(fd: FileDropzone&, on: bool, rm: bool) {
    fd.drag_active = on;
    fd.hover_slide.duration(if on { 1.0 } else { 0.0 }, 0.26, rm);
}

fn format_mb(bytes: i64) -> u8[..24] {
    var out: u8[..24] = [];
    let tenths = (bytes * 10 + 500000) / 1000000;
    format(out, tenths / 10, ".", tenths % 10, " MB");
    out
}

fn render_row_el(
    ui: kui_ui::Ui&,
    id_str: const u8[:],
    row: FileRow&,
    rm: bool,
    p: kui::Paint,
    r: f32,
) -> kui_ui::El, bool {
    let t_raw, rev_active = row.reveal.value(rm);
    let t = kui_ui::clamp01(t_raw);
    let failed = row.state == UploadState.Failed;
    let uploading = row.state == UploadState.Uploading;

    let mb_txt = format_mb(row.file.bytes);
    var meta: u8[>..] = [];
    meta.append(mb_txt);
    meta.append(" · ");
    if row.state == UploadState.Uploaded {
        meta.append(kui::tr(ui, "Uploaded", "已上传"));
    } else if failed {
        meta.append(kui::tr(ui, "Failed", "失败"));
        if row.fail_msg.len > 0 {
            meta.append(": ");
            meta.append(row.fail_msg);
        }
    } else {
        let pct = (row.progress_val * 100.0) as i64;
        format(meta, pct, "%");
    }

    let icon_g = if ends_with_ext(row.file.name, ".mov") { kui::Glyph.Play } else { kui::Glyph.FileText };
    let r_id = retry_id(id_str, row.ticket);
    let rm_id = remove_id(id_str, row.ticket);

    var item = kui::form_row(ui, 8.0)
        .w_full()
        .px_pad(8.0)
        .py_pad(6.0)
        .min_h(52.0)
        .rounded(r)
        .border_1()
        .bg(p.panel)
        .border_color(if failed { p.danger.opacity(0.44) } else { p.line })
        .child(
            kui_ui::div(ui)
                .size(34.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::glyph_icon(ui, icon_g, 18.0, p.secondary))
        )
        .child(
            kui::form_col(ui, 0.0)
                .flex_1()
                .min_w_0()
                .child(kui_ui::text_el(ui, row.file.name).text_size(14.0).line_height(20.0).text_color(p.ink).truncate())
                .child(kui::form_hint(ui, meta).when(failed) { it.text_color(p.danger) }.truncate())
        );

    if failed {
        item = item.child(
            kui::form_button(ui, r_id, kui::tr(ui, "Retry", "重试"))
                .border_1()
                .border_color(p.line)
        );
    }

    item = item.child(kui::form_glyph(ui, rm_id, kui::tr(ui, "Remove file", "移除文件"), kui::Glyph.Close));

    var wrap = kui_ui::div(ui)
        .w_full()
        .h(52.0 * t)
        .overflow_hidden()
        .child(item.relative().top(-22.0 * (1.0 - t)).opacity(t));

    var need_anim = rev_active;
    if uploading {
        let pv, pa = row.progress.value(rm);
        if pa { need_anim = true; }
        let bar = kui_ui::div(ui)
            .w_full()
            .h(3.0)
            .rounded_full()
            .bg(p.line)
            .overflow_hidden()
            .child(kui_ui::div(ui).w_pct(kui_ui::clamp01(pv)).h_full().bg(p.bright));
        wrap = kui::form_col(ui, 4.0).w_full().child(wrap).child(bar);
    }
    return wrap, need_anim;
}

fn render(fd: FileDropzone&, ui: kui_ui::Ui&) -> kui_ui::El, FileEvent {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(fd.id_str);
    let drop_id = dropzone_id(fd.id_str);

    var ev = FileEvent {};

    // Handle Retry and Remove clicks on active rows
    var remove_idx: i64 = -1;
    var i: i64 = 0;
    while i < fd.rows.len {
        let ticket = fd.rows[i].ticket;
        if fd.rows[i].state == UploadState.Failed && ui.was_clicked(retry_id(fd.id_str, ticket)) {
            fd.sequence += 1;
            fd.rows[i].ticket = fd.sequence;
            fd.rows[i].state = UploadState.Uploading;
            fd.rows[i].progress_val = 0.0;
            fd.rows[i].progress.reset(0.0);
            fd.rows[i].fail_msg.resize(0);
            ev = FileEvent { kind: FileEventKind.Upload, ticket: fd.sequence, file: fd.rows[i].file };
            ui.request_animation_frame();
        }
        if ui.was_clicked(remove_id(fd.id_str, ticket)) {
            remove_idx = i;
        }
        i += 1;
    }
    if remove_idx >= 0 {
        var dep_row = fd.rows[remove_idx];
        dep_row.reveal.duration(0.0, 0.40, rm);
        ev = FileEvent { kind: FileEventKind.Removed, ticket: dep_row.ticket, file: dep_row.file };
        if !rm {
            let di = fd.departing.len;
            fd.departing.resize(di + 1, DepartingRow {});
            fd.departing[di] = DepartingRow { index: remove_idx, row: dep_row };
        }
        var j = remove_idx;
        while j + 1 < fd.rows.len {
            fd.rows[j] = fd.rows[j + 1];
            j += 1;
        }
        fd.rows.resize(fd.rows.len - 1);
        ui.request_animation_frame();
    }

    // Prune settled departing rows
    var keep: i64 = 0;
    var di: i64 = 0;
    while di < fd.departing.len {
        let rv, _ = fd.departing[di].row.reveal.value(rm);
        if rv > 0.001 {
            if keep != di { fd.departing[keep] = fd.departing[di]; }
            keep += 1;
        }
        di += 1;
    }
    fd.departing.resize(keep);

    // Animate entering rows toward 1.0
    var ri: i64 = 0;
    while ri < fd.rows.len {
        fd.rows[ri].reveal.duration(1.0, 0.40, rm);
        ri += 1;
    }

    let hover_v, hover_active = fd.hover_slide.value(rm);
    if hover_active { ui.request_animation_frame(); }
    let hover = kui_ui::clamp01(hover_v);

    // Stacked 3-card file icon lifting on drag-over
    var stack = kui_ui::div(ui).relative().w(56.0).h(44.0).flex_none();
    var si: i64 = 0;
    while si < 3 {
        let left_px: f32 = si * 7.0;
        let top_px: f32 = (if si == 1 { 0.0 } else { 4.0 }) - 6.0 * hover;
        var card = kui_ui::div(ui)
            .absolute()
            .left(left_px)
            .top(top_px)
            .w(30.0)
            .h(35.0)
            .rounded(r)
            .border_1()
            .border_color(p.line)
            .bg(p.panel)
            .shadow_sm()
            .flex_row()
            .items_center()
            .justify_center();
        if si == 2 {
            card = card.child(kui::glyph_icon(ui, kui::Glyph.Up, 16.0, p.secondary));
        }
        stack = stack.child(card);
        si += 1;
    }

    var drop_body = kui::form_col(ui, 8.0)
        .w_full()
        .min_h(165.0)
        .px_pad(16.0)
        .items_center()
        .justify_center()
        .child(stack)
        .child(kui_ui::text_el(ui, fd.label).text_size(14.0).line_height(20.0).text_color(p.ink))
        .child(
            kui::form_hint(ui, kui::tr(ui, "Drop, paste, or choose files from your device", "拖放、粘贴或点击选择设备上的文件"))
                .text_center()
        );
    if fd.description.len > 0 {
        drop_body = drop_body.child(kui::form_hint(ui, fd.description).text_center());
    }

    let target = kui_ui::div(ui)
        .id_u64(drop_id)
        .role(kgpui::Role.Button)
        .aria_label(fd.label)
        .tab_index(0)
        .w_full()
        .rounded(r)
        .border_1()
        .border_dashed()
        .border_color(p.faint.blend(p.bright.opacity(hover)))
        .bg(p.panel.blend(p.hover.opacity(hover)))
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(drop_body);

    var result = kui::form_section(ui, 538.0)
        .id_u64(base)
        .child(target);

    // Interleave active and departing rows in order
    var r_idx: i64 = 0;
    while r_idx <= fd.rows.len {
        var dj: i64 = 0;
        while dj < fd.departing.len {
            let target_pos = min(fd.departing[dj].index, fd.rows.len);
            if target_pos == r_idx {
                let dep_el, dep_anim = render_row_el(ui, fd.id_str, fd.departing[dj].row, rm, p, r);
                if dep_anim { ui.request_animation_frame(); }
                result = result.child(dep_el);
            }
            dj += 1;
        }
        if r_idx < fd.rows.len {
            let row_el, row_anim = render_row_el(ui, fd.id_str, fd.rows[r_idx], rm, p, r);
            if row_anim { ui.request_animation_frame(); }
            result = result.child(row_el);
        }
        r_idx += 1;
    }

    if fd.error_code != 0 {
        let err_txt: u8[>..] = if fd.error_code == 1 {
            kui::tr(ui, "File limit reached", "文件数量已达上限")
        } else if fd.error_code == 2 {
            str(fd.error_file, ": ", kui::tr(ui, "file too large", "文件过大"))
        } else {
            kui::tr(ui, "File type is not allowed", "不支持此文件类型")
        };
        result = result.child(kui::form_hint(ui, err_txt).text_color(p.danger));
    }

    fd.last_event = ev;
    return result, ev;
}

struct DemoUploadTimer {
    ticket: i64 = 0,
    started_at: f64 = 0.0,
}

struct DemoSlot {
    fd: FileDropzone = FileDropzone { id_str: "file-dropzone", .. },
    sample_cursor: i64 = 0,
    timers: DemoUploadTimer[..12] = [],
}

var preview_states: DemoSlot[24] = [DemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let ds .= preview_states[slot];

    var dk: u8[..48] = [];
    format(dk, "demo:file_dropzone:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        let exts: (const u8[:])[7] = ["pdf", "png", "jpg", "jpeg", "webp", "mov", "mp4"];
        ds.fd = new(
            "file-dropzone",
            kui::tr(ui, "Add launch assets", "添加发布素材"),
            10 * 1024 * 1024,
            8,
        )
            .with_extensions(exts)
            .with_description(kui::tr(ui, "PDF, images or video up to 10 MB.", "PDF、图片或视频，最大 10 MB。"));
        ds.fd.seed(kui::PickedFile { name: "lounge-chair-hero.jpg", mime: "image/jpeg", bytes: 1800000 }, UploadState.Uploaded);
        ds.fd.seed(kui::PickedFile { name: "brand-guidelines.pdf", mime: "application/pdf", bytes: 2400000 }, UploadState.Uploaded);
        ds.fd.seed(
            kui::PickedFile { name: "launch-video.mov", mime: "video/quicktime", bytes: 8600000 },
            UploadState.Failed,
            kui::tr(ui, "Connection lost", "连接中断"),
        );
        ds.sample_cursor = 0;
        ds.timers.resize(0);
    }
    ds.fd.label = kui::tr(ui, "Add launch assets", "添加发布素材");
    ds.fd.description = kui::tr(ui, "PDF, images or video up to 10 MB.", "PDF、图片或视频，最大 10 MB。");

    // Demo-only simulated upload progression (5 * 140ms = 0.70s)
    var keep: i64 = 0;
    var ti: i64 = 0;
    while ti < ds.timers.len {
        let t = ds.timers[ti];
        let elapsed = now - t.started_at;
        let frac = if rm { 1.0 } else { kui_ui::clamp01((elapsed / 0.70) as f32) };
        if frac >= 1.0 {
            let _ = ds.fd.report(t.ticket, UploadState.Uploaded, 1.0, "", rm);
        } else {
            let _ = ds.fd.report(t.ticket, UploadState.Uploading, frac, "", rm);
            ui.request_animation_frame();
            if keep != ti { ds.timers[keep] = t; }
            keep += 1;
        }
        ti += 1;
    }
    ds.timers.resize(keep);

    // Demo click on dropzone simulates choosing a file
    if ui.was_clicked(dropzone_id(ds.fd.id_str)) {
        let pick = ds.sample_cursor % 4;
        ds.sample_cursor += 1;
        let sample = if pick == 0 {
            kui::PickedFile { name: "press-kit-cover.png", mime: "image/png", bytes: 1400000 }
        } else if pick == 1 {
            kui::PickedFile { name: "release-notes.pdf", mime: "application/pdf", bytes: 620000 }
        } else if pick == 2 {
            kui::PickedFile { name: "demo-walkthrough.mp4", mime: "video/mp4", bytes: 4900000 }
        } else {
            kui::PickedFile { name: "studio-hero-2x.webp", mime: "image/webp", bytes: 1100000 }
        };
        let batch: kui::PickedFile[1] = [sample];
        if ds.fd.enqueue(batch) > 0 && ds.timers.len < 12 {
            ds.timers.push(DemoUploadTimer { ticket: ds.fd.last_event.ticket, started_at: now });
            ui.request_animation_frame();
        }
    }

    let el, ev = ds.fd.render(ui);
    if ev.kind == FileEventKind.Upload && ds.timers.len < 12 {
        ds.timers.push(DemoUploadTimer { ticket: ev.ticket, started_at: now });
        ui.request_animation_frame();
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .child(el)
}
