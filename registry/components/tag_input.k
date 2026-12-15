// TagInput — Token entry with UTF-8-safe clipping, real input_line, 2D FLIP reflow & scale
// animation, and explicit two-step Backspace removal.
// Exact 1:1 port of KUI registry/src/components/tag_input.rs & apps/story/src/family_story/forms.rs.

namespace kui_tag_input;

import std;
import math;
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
import primitives.editor;
import primitives.form_chrome;
import primitives.glyph;

struct ChipMotion {
    label: u8[..64] = [],
    presence: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    pos_x: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    pos_y: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    pos_init: bool = false,
    chip_w: f32 = 40.0,
    present: bool = true,
}

struct TagsChanged {
    count: i64 = 0,
    changed: bool = false,
}

struct TagInput {
    id_str: const u8[:],
    label: const u8[:] = "",
    values: u8[..64][..64] = [],
    draft: kui::Editor = kui::Editor { id: 0, .. },
    armed: bool = false,
    error: const u8[:] = "",
    max_tags: i64 = 20,
    visible: ChipMotion[..64] = [],
}

fn copy_utf8_capped(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var n = min(s.len, 64);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { dst.append(s[0..n]); }
}

fn chip_width_for(label: const u8[:]) -> f32 {
    ceil(kui::label_advance(label, 14.0)) + 8.0 + 1.0 + 23.0 + 2.0
}

fn chip_motion_new(s: const u8[:], present: bool) -> ChipMotion {
    var cm = ChipMotion {
        presence: kui_ui::slide_snappy(if present { 1.0 } else { 0.0 }),
        pos_x: kui_ui::slide_snappy(0.0),
        pos_y: kui_ui::slide_snappy(0.0),
        pos_init: false,
        chip_w: 40.0,
        present: present,
        ..
    };
    copy_utf8_capped(cm.label, s);
    cm.chip_w = chip_width_for(cm.label);
    cm
}

fn eq_ignore_ascii_case(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        var ca = a[i];
        var cb = b[i];
        if ca >= 'A' && ca <= 'Z' { ca += 32; }
        if cb >= 'A' && cb <= 'Z' { cb += 32; }
        if ca != cb { return false; }
        i += 1;
    }
    true
}

fn has_tag_ci(ti: const TagInput&, s: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < ti.values.len {
        if eq_ignore_ascii_case(ti.values[i], s) { return true; }
        i += 1;
    }
    false
}

fn find_tag_exact(ti: const TagInput&, s: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < ti.values.len {
        if ti.values[i] == s { return i; }
        i += 1;
    }
    -1
}

fn new(id_str: const u8[:], label: const u8[:]) -> TagInput {
    TagInput {
        id_str: id_str,
        label: label,
        values: [],
        draft: kui::editor_new(str(id_str, "-draft"), kui::InputMode.Single, "Add a tag…"),
        armed: false,
        error: "",
        max_tags: 20,
        visible: [],
    }
}

fn tags(ti: const TagInput&) -> u8[..64][>..] {
    var out: u8[..64][>..] = [];
    var i: i64 = 0;
    while i < ti.values.len {
        out.push(ti.values[i]);
        i += 1;
    }
    out
}

fn tag_at(ti: const TagInput&, idx: i64) -> const u8[:] {
    if idx < 0 || idx >= ti.values.len { return ""; }
    ti.values[idx]
}

fn push_tag_raw(ti: TagInput&, s: const u8[:], animate: bool = false) {
    if ti.values.len >= ti.max_tags { return; }
    var buf: u8[..64] = [];
    copy_utf8_capped(buf, s);
    if buf.len == 0 { return; }
    ti.values.push(buf);
    var found = false;
    var i: i64 = 0;
    while i < ti.visible.len {
        if ti.visible[i].label == buf {
            ti.visible[i].present = true;
            found = true;
            break;
        }
        i += 1;
    }
    if !found && ti.visible.len < 64 {
        ti.visible.push(chip_motion_new(buf, !animate));
    }
}

fn with_tags(ti: TagInput, items: const (const u8[:])[:]) -> TagInput {
    var out = ti;
    var i: i64 = 0;
    while i < items.len {
        out.push_tag_raw(items[i], false);
        i += 1;
    }
    out
}

// Keep `ti.error` intact until the next `add()` (matches Rust tag_input.rs).
fn remove_at(ti: TagInput&, idx: i64) -> bool {
    if idx < 0 || idx >= ti.values.len { return false; }
    var i = idx;
    while i < ti.values.len - 1 {
        ti.values[i] = ti.values[i + 1];
        i += 1;
    }
    ti.values.resize(ti.values.len - 1);
    ti.armed = false;
    true
}

fn add_from_draft(ti: TagInput&, ui: const kui_ui::Ui&) -> bool {
    let raw = ti.draft.text_value();
    var changed = false;
    ti.error = "";
    var start: i64 = 0;
    var i: i64 = 0;
    while i <= raw.len {
        let is_ascii_comma = i < raw.len && raw[i] == ',';
        let is_cjk_comma = i + 2 < raw.len && raw[i] == 0xEF && raw[i + 1] == 0xBC && raw[i + 2] == 0x8C;
        if i == raw.len || is_ascii_comma || is_cjk_comma {
            var lo = start;
            var hi = i;
            while lo < hi && (raw[lo] == ' ' || raw[lo] == '\t') { lo += 1; }
            while hi > lo && (raw[hi - 1] == ' ' || raw[hi - 1] == '\t') { hi -= 1; }
            if hi > lo {
                let seg = raw[lo..hi];
                if ti.has_tag_ci(seg) {
                    ti.error = kui::tr(ui, "Tag already exists", "标签已存在");
                } else if ti.values.len >= ti.max_tags {
                    ti.error = kui::tr(ui, "Tag limit reached", "已达到标签上限");
                    break;
                } else {
                    ti.push_tag_raw(seg, true);
                    changed = true;
                }
            }
            if is_cjk_comma {
                i += 3;
                start = i;
            } else {
                i += 1;
                start = i;
            }
        } else {
            i += 1;
        }
    }
    if changed {
        ti.draft.set_text("");
    }
    changed
}

fn ends_with_comma(s: const u8[:]) -> bool {
    if s.len >= 1 && s[s.len - 1] == ',' { return true; }
    if s.len >= 3 && s[s.len - 3] == 0xEF && s[s.len - 2] == 0xBC && s[s.len - 1] == 0x8C { return true; }
    false
}

fn chip_face(
    ui: kui_ui::Ui&,
    label: const u8[:],
    rm_id: u64,
    rm_aria: const u8[:],
    armed_last: bool,
    p: kui::Paint,
    r: f32,
) -> kui_ui::El {
    let chip_bg = if armed_last { p.bright } else { p.hover };
    let chip_fg = if armed_last { p.inverse } else { p.ink };
    let close_col = if armed_last { p.inverse } else { p.secondary };
    kui_ui::div(ui)
        .w_full()
        .h_full()
        .pl(8.0)
        .pr(2.0)
        .gap(1.0)
        .rounded(r)
        .bg(chip_bg)
        .flex_row()
        .items_center()
        .child(
            kui_ui::text_el(ui, label)
                .text_size(14.0)
                .text_color(chip_fg)
                .whitespace_nowrap()
        )
        .child(
            kui_ui::div(ui)
                .id_u64(rm_id)
                .role(kgpui::Role.Button)
                .aria_label(rm_aria)
                .tab_index(0)
                .size(23.0)
                .rounded(r)
                .hover_bg(if armed_last { p.bright } else { p.hover })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, close_col))
        )
}

fn render(ti: TagInput&, ui: kui_ui::Ui&) -> kui_ui::El, TagsChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ti.id_str);
    let line_id = kui_ui::eid_child(base, "line");
    if ti.draft.id == 0 {
        ti.draft.id = kui_ui::eid_hash(str(ti.id_str, "-draft"));
    }
    ti.draft.placeholder = kui::tr(ui, "Add a tag…", "添加标签…");

    var changed = false;

    // Two-step Backspace removal when draft is empty
    let draft_focused = ui.is_focused(ti.draft.id);
    if draft_focused && ti.draft.text_value().len == 0 && ti.values.len > 0 && ui.key_pressed_named("Backspace") {
        if ti.armed {
            if ti.remove_at(ti.values.len - 1) { changed = true; }
        } else {
            ti.armed = true;
        }
    } else {
        let ev = ti.draft.handle_input(ui);
        if ev == kui::EditEvent.Submitted {
            if ti.add_from_draft(ui) { changed = true; }
            ti.armed = false;
        } else if ev == kui::EditEvent.Changed {
            if ends_with_comma(ti.draft.text_value()) {
                if ti.add_from_draft(ui) { changed = true; }
            }
            ti.armed = false;
        } else if ev == kui::EditEvent.Blurred {
            ti.armed = false;
        }
    }

    // Check remove clicks on chips
    var ridx: i64 = 0;
    while ridx < ti.visible.len {
        let rm_id = kui_ui::eid_child(base, str("rm-", ti.visible[ridx].label));
        if ui.was_clicked(rm_id) {
            let pos = ti.find_tag_exact(ti.visible[ridx].label);
            if pos >= 0 && ti.remove_at(pos) { changed = true; }
        }
        ridx += 1;
    }

    // Measure 2D FLIP slots from previous frame and step presence + (x, y) springs over 0.40s
    let line_b = ui.bounds_of(line_id);
    let line_ready = line_b.size.width > 0.0 && line_b.size.height > 0.0;

    var anim = false;
    var keep: ChipMotion[..64] = [];
    var vidx: i64 = 0;
    while vidx < ti.visible.len {
        var cm = ti.visible[vidx];
        let is_present = ti.find_tag_exact(cm.label) >= 0;
        cm.present = is_present;
        cm.chip_w = chip_width_for(cm.label);
        cm.presence.duration(if is_present { 1.0 } else { 0.0 }, 0.40, rm);
        let pv, pa = cm.presence.value(rm);
        if pa { anim = true; }

        if is_present && line_ready {
            let slot_id = kui_ui::eid_child(base, str("slot-", cm.label));
            let sb = ui.bounds_of(slot_id);
            if sb.size.width > 0.0 {
                let tx = sb.origin.x - line_b.origin.x;
                let ty = sb.origin.y - line_b.origin.y;
                if !cm.pos_init {
                    cm.pos_x.reset(tx);
                    cm.pos_y.reset(ty);
                    cm.pos_init = true;
                } else {
                    cm.pos_x.duration(tx, 0.40, rm);
                    cm.pos_y.duration(ty, 0.40, rm);
                }
            }
        }
        if cm.pos_init {
            let _, xa = cm.pos_x.value(rm);
            let _, ya = cm.pos_y.value(rm);
            if xa || ya { anim = true; }
        }

        if (is_present || pv > 0.001) && keep.len < 64 {
            keep.push(cm);
        }
        vidx += 1;
    }
    ti.visible = keep;
    if anim { ui.request_animation_frame(); }

    let rm_prefix = kui::tr(ui, "Remove", "移除");

    var line = kui_ui::div(ui)
        .id_u64(line_id)
        .relative()
        .w_full()
        .min_h(44.0)
        .p(5.0)
        .gap(4.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center();

    // 1. Place flex-wrap placeholder slots in tag order (present tags only).
    // Before a chip's slot has been measured (frame 1), mount its face inside the slot
    // so initial layout is pixel-exact immediately without stacking at (0, 0).
    var ti_i: i64 = 0;
    while ti_i < ti.values.len {
        let lbl = ti.values[ti_i];
        let slot_id = kui_ui::eid_child(base, str("slot-", lbl));
        var vis_i: i64 = -1;
        var vi: i64 = 0;
        while vi < ti.visible.len {
            if ti.visible[vi].label == lbl { vis_i = vi; break; }
            vi += 1;
        }
        let cw = if vis_i >= 0 { ti.visible[vis_i].chip_w } else { chip_width_for(lbl) };
        var slot = kui_ui::div(ui)
            .id_u64(slot_id)
            .flex_none()
            .w(cw)
            .h(24.0);
        if vis_i >= 0 && !ti.visible[vis_i].pos_init {
            let pv, _ = ti.visible[vis_i].presence.value(rm);
            let amount = kui_ui::clamp01(pv);
            let is_armed_last = ti.armed && ti_i == ti.values.len - 1;
            let rm_id = kui_ui::eid_child(base, str("rm-", lbl));
            let rm_aria = str(rm_prefix, " ", lbl);
            slot = slot.opacity(amount).child(chip_face(ui, lbl, rm_id, rm_aria, is_armed_last, p, r));
        }
        line = line.child(slot);
        ti_i += 1;
    }

    // 2. Real inline Editor (`input_line`) for draft entry
    let draft_wrap = kui_ui::div(ui)
        .min_w(80.0)
        .h(30.0)
        .flex_1()
        .px_pad(4.0)
        .flex_row()
        .items_center()
        .child(
            kui::input_line(
                ui,
                ti.draft,
                ti.draft.placeholder,
                14.0,
                30.0,
                p.ink,
                p.faint,
                p.focus.opacity(0.22),
            ).aria_label(ti.label)
        );
    line = line.child(draft_wrap);

    // 3. Absolute 2D FLIP animated chip overlay for all measured chips (including exiting ones!)
    var oi: i64 = 0;
    while oi < ti.visible.len {
        let cm = ti.visible[oi];
        if cm.pos_init {
            let pv, _ = ti.visible[oi].presence.value(rm);
            let amount = kui_ui::clamp01(pv);
            let cx, _ = ti.visible[oi].pos_x.value(rm);
            let cy, _ = ti.visible[oi].pos_y.value(rm);
            let scale = 0.9 + 0.1 * amount;
            let sw = cm.chip_w * scale;
            let sh = 24.0 * scale;
            let ox = cx + (cm.chip_w - sw) * 0.5;
            let oy = cy + (24.0 - sh) * 0.5;
            let pos = ti.find_tag_exact(cm.label);
            let is_armed_last = ti.armed && pos >= 0 && pos == ti.values.len - 1;
            let rm_id = kui_ui::eid_child(base, str("rm-", cm.label));
            let rm_aria = str(rm_prefix, " ", cm.label);
            let chip_box = kui_ui::div(ui)
                .absolute()
                .left(ox)
                .top(oy)
                .w(sw)
                .h(sh)
                .overflow_hidden()
                .opacity(amount)
                .child(chip_face(ui, cm.label, rm_id, rm_aria, is_armed_last, p, r));
            line = line.child(chip_box);
        }
        oi += 1;
    }

    let hint_txt = if ti.error.len > 0 {
        ti.error
    } else {
        kui::tr(
            ui,
            "Enter adds a tag. Backspace twice removes the last tag.",
            "回车添加标签，连按两次退格删除最后一个标签。",
        )
    };

    let root = kui::form_section(ui, 420.0)
        .id_u64(base)
        .child(
            kui_ui::text_el(ui, ti.label)
                .text_size(14.0).line_height(20.0)
                .text_color(p.ink)
        )
        .child(line)
        .child(kui::form_hint(ui, hint_txt));

    return root, TagsChanged { count: ti.values.len, changed: changed };
}

var tag_input_demos: TagInput[24] = [TagInput { id_str: "tag-input", .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = max(0, min(23, ui.preview_slot));
    let g_tag_input .= tag_input_demos[slot];

    if ui.begin_demo("demo:tag_input:session") {
        g_tag_input = new("tag-input", "Project tags");
        g_tag_input.push_tag_raw("release", false);
        g_tag_input.push_tag_raw("web", false);
    }
    g_tag_input.label = kui::tr(ui, "Project tags", "项目标签");
    let el, _ = g_tag_input.render(ui);
    el
}
