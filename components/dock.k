// Dock — Controlled tool dock with gliding selection highlight, integrated shouldered
// group tray, animated comment badge, floating shortcut tooltip, and interactive canvas board.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/dock.rs
// and apps/story/src/extra_story/dock.rs.

namespace kui_dock;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import engine.text;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.presentation;
import components.animated_counter;

let SLOT: f32 = 40.0;
let STEP: f32 = 44.0;
let PAD_PX: f32 = 6.0;
let BAR: f32 = 52.0;
let TRAY: f32 = 48.0;
let MEMBER: f32 = 36.0;
let MEMBER_STEP: f32 = 40.0;
let DRAG_SLOP: f32 = 6.0;

enum DockIcon {
    Pointer,
    Hand,
    Rectangle,
    Ellipse,
    Triangle,
    Star,
    Text,
    Note,
    Comment,
    Glyph,
}

struct DockMember {
    id: u8[..32] = [],
    label: u8[..48] = [],
    icon: DockIcon = DockIcon.Rectangle,
    glyph: kui::Glyph = kui::Glyph.Comment,
    shortcut: u8[..12] = [],
}

struct DockItem {
    id: u8[..32] = [],
    label: u8[..48] = [],
    icon: DockIcon = DockIcon.Pointer,
    glyph: kui::Glyph = kui::Glyph.Comment,
    shortcut: u8[..12] = [],
    badge: i64 = 0,
    members: DockMember[..6] = [],
    shown: i64 = 0,
    member_count: i64 = 0,
}

struct DockSelected {
    id: u8[..32] = [],
}

struct DockReordered {
    id: u8[..32] = [],
    index: i64 = 0,
}

enum TargetKind {
    None,
    Slot,
    Member,
}

struct Target {
    kind: TargetKind = TargetKind.None,
    slot: i64 = 0,
    member: i64 = 0,
}

struct Drag {
    active: bool = false,
    slot: i64 = 0,
    to: i64 = 0,
    moving: bool = false,
    cancelled: bool = false,
    consumed: bool = false,
    start_x: f32 = 0.0,
    start_y: f32 = 0.0,
    dx: f32 = 0.0,
}

struct Dock {
    id_str: u8[..48] = [],
    label: u8[..48] = [],
    value: u8[..32] = [],
    controlled: bool = false,
    reorderable: bool = true,
    items: DockItem[..12] = [],
    roving: i64 = 0,
    open_slot: i64 = -1,
    retained_slot: i64 = -1,
    shape_shown: i64 = 0,
    comment_badge: i64 = 2,
    drag: Drag = Drag {},
    // Tooltip delay & cached label for smooth fade-out
    hover_kind: TargetKind = TargetKind.None,
    hover_idx: i64 = -1,
    hover_since: f64 = 0.0,
    warm_until: f64 = 0.0,
    tip_lbl: u8[..48] = [],
    tip_sc: u8[..12] = [],
    tip_w: f32 = 64.0,
    tip_y: f32 = -38.0,
    // Controlled events
    last_selected: DockSelected = DockSelected {},
    selected_count: i64 = 0,
    last_reordered: DockReordered = DockReordered {},
    reordered_count: i64 = 0,
    focus_moved_id: u8[..32] = [],
    badge_roll: kui::RollingNumber = kui::RollingNumber {},
    badge_roll_init: bool = false,
}

fn s12(dst: u8[..12]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 12); while i < n { dst.push(s[i]); i += 1; } }
fn s32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn s48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 48); while i < n { dst.push(s[i]); i += 1; } }

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn dock_member(id: const u8[:], label: const u8[:], icon: DockIcon, shortcut: const u8[:] = "", g: kui::Glyph = kui::Glyph.Comment) -> DockMember {
    var m = DockMember { icon: icon, glyph: g };
    s32(m.id, id);
    s48(m.label, label);
    s12(m.shortcut, shortcut);
    m
}

fn dock_item(id: const u8[:], label: const u8[:], icon: DockIcon, shortcut: const u8[:] = "", badge: i64 = 0, member_count: i64 = 0, g: kui::Glyph = kui::Glyph.Comment) -> DockItem {
    var it = DockItem { icon: icon, glyph: g, badge: badge, member_count: member_count };
    s32(it.id, id);
    s48(it.label, label);
    s12(it.shortcut, shortcut);
    it
}

fn dock_new(id: const u8[:] = "dock-toolbar", label: const u8[:] = "Tools", value: const u8[:] = "move") -> Dock {
    var d = Dock { reorderable: true };
    s48(d.id_str, id);
    s48(d.label, label);
    s32(d.value, value);
    d
}

fn default_board_items(ui: const kui_ui::Ui&, comment_badge: i64, shape_shown: i64 = 0) -> DockItem[..12] {
    var items: DockItem[..12] = [];
    items.resize(6, DockItem {});
    items[0] = dock_item("move", kui::tr(ui, "Move", "移动"), DockIcon.Pointer, "V");
    items[1] = dock_item("hand", kui::tr(ui, "Hand", "抓手"), DockIcon.Hand, "H");
    var shapes = dock_item("shapes", kui::tr(ui, "Shapes", "形状"), DockIcon.Rectangle, "R", 0, 4);
    shapes.members.push(dock_member("rectangle", kui::tr(ui, "Rectangle", "矩形"), DockIcon.Rectangle, "R"));
    shapes.members.push(dock_member("ellipse", kui::tr(ui, "Ellipse", "椭圆"), DockIcon.Ellipse, "O"));
    shapes.members.push(dock_member("triangle", kui::tr(ui, "Triangle", "三角形"), DockIcon.Triangle, ""));
    shapes.members.push(dock_member("star", kui::tr(ui, "Star", "星形"), DockIcon.Star, ""));
    shapes.shown = max(0, min(3, shape_shown));
    items[2] = shapes;
    items[3] = dock_item("text", kui::tr(ui, "Text", "文本"), DockIcon.Text, "T");
    items[4] = dock_item("note", kui::tr(ui, "Sticky note", "便签"), DockIcon.Note, "N");
    items[5] = dock_item("comment", kui::tr(ui, "Comment", "评论"), DockIcon.Comment, "C", comment_badge);
    items
}

fn set_value(dock: Dock&, val: const u8[:]) {
    s32(dock.value, val);
    // Sync group shown member if val matches a group member
    var i: i64 = 0;
    while i < dock.items.len {
        var j: i64 = 0;
        while j < dock.items[i].members.len {
            if dock.items[i].members[j].id == val {
                dock.items[i].shown = j;
                dock.shape_shown = j;
                dock.open_slot = -1;
                return;
            }
            j += 1;
        }
        i += 1;
    }
}

fn set_items(dock: Dock&, next: const DockItem[:], ui: kui_ui::Ui&) {
    let base = kui_ui::eid_hash(if dock.id_str.len > 0 { dock.id_str } else { "dock-toolbar" });
    let n = min(next.len, 12);
    var updated: DockItem[..12] = [];
    updated.resize(n, DockItem {});
    var i: i64 = 0;
    while i < n {
        var it = next[i];
        // Reconcile shown member index by ID
        var old_i: i64 = 0;
        while old_i < dock.items.len {
            if dock.items[old_i].id == it.id && it.members.len > 0 {
                it.shown = max(0, min(it.members.len - 1, dock.items[old_i].shown));
                break;
            }
            old_i += 1;
        }
        updated[i] = it;
        if dock.focus_moved_id.len > 0 && it.id == dock.focus_moved_id {
            dock.roving = i;
            ui.set_focus(kui_ui::eid_child(base, str("slot-", it.id)), true);
        }
        i += 1;
    }
    dock.items.resize(n, DockItem {});
    var k: i64 = 0;
    while k < n { dock.items[k] = updated[k]; k += 1; }
    dock.focus_moved_id.resize(0);
    if dock.items.len > 0 {
        dock.roving = max(0, min(dock.items.len - 1, dock.roving));
    }
}

fn reorder_items_inplace(dock: Dock&, from_idx: i64, to_idx: i64) {
    let n = dock.items.len;
    if from_idx < 0 || from_idx >= n || to_idx < 0 || to_idx >= n || from_idx == to_idx { return; }
    let moved = dock.items[from_idx];
    if from_idx < to_idx {
        var i = from_idx;
        while i < to_idx { dock.items[i] = dock.items[i + 1]; i += 1; }
    } else {
        var i = from_idx;
        while i > to_idx { dock.items[i] = dock.items[i - 1]; i -= 1; }
    }
    dock.items[to_idx] = moved;
    dock.roving = to_idx;
}

fn add_polyline(pb: kui_ui::PathBuilder&, xs: const f32[:], ys: const f32[:], scale: f32, closed: bool) {
    if xs.len == 0 { return; }
    pb.move_to(kui_ui::point(xs[0] * scale, ys[0] * scale));
    for i in 1..xs.len {
        pb.line_to(kui_ui::point(xs[i] * scale, ys[i] * scale));
    }
    if closed { pb.close(); }
}

enum BoardShape {
    Rectangle,
    Ellipse,
    Triangle,
    Star,
}

fn draw_dock_icon_el(ui: kui_ui::Ui&, icon: DockIcon, sz: f32, color: kgpui::Hsla, g: kui::Glyph = kui::Glyph.Comment) -> kui_ui::El {
    if icon == DockIcon.Comment {
        return kui::glyph_icon(ui, kui::Glyph.Comment, sz, color);
    }
    if icon == DockIcon.Glyph {
        return kui::glyph_icon(ui, g, sz, color);
    }
    let sc = sz / 24.0;
    let sw = max(1.2, 1.75 * sc);
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    match icon {
        Pointer => {
            let xs: f32[4] = [3.0, 20.0, 13.0, 10.0];
            let ys: f32[4] = [3.0, 10.0, 13.0, 20.0];
            add_polyline(pb, xs, ys, sc, true);
        },
        Hand => {
            pb.move_to(kui_ui::point(7.0 * sc, 13.0 * sc));
            let fx: f32[4] = [7.0, 10.0, 13.0, 16.0];
            let ft: f32[4] = [6.0, 3.0, 4.0, 7.0];
            for k in 0..4 {
                let x = fx[k];
                let top_y = ft[k];
                pb.line_to(kui_ui::point(x * sc, (top_y + 1.5) * sc));
                pb.quad_to(kui_ui::point(x * sc, top_y * sc), kui_ui::point((x + 1.5) * sc, top_y * sc));
                pb.quad_to(kui_ui::point((x + 3.0) * sc, top_y * sc), kui_ui::point((x + 3.0) * sc, (top_y + 1.5) * sc));
                pb.line_to(kui_ui::point((x + 3.0) * sc, 12.0 * sc));
            }
            pb.line_to(kui_ui::point(19.0 * sc, 15.0 * sc));
            pb.cubic_to(kui_ui::point(19.0 * sc, 22.0 * sc), kui_ui::point(12.0 * sc, 23.0 * sc), kui_ui::point(8.0 * sc, 20.0 * sc));
            pb.line_to(kui_ui::point(4.0 * sc, 16.0 * sc));
            pb.cubic_to(kui_ui::point(1.0 * sc, 13.0 * sc), kui_ui::point(5.0 * sc, 11.0 * sc), kui_ui::point(7.0 * sc, 13.0 * sc));
            pb.close();
        },
        Rectangle => {
            pb.move_to(kui_ui::point(5.0 * sc, 3.0 * sc));
            pb.line_to(kui_ui::point(19.0 * sc, 3.0 * sc));
            pb.quad_to(kui_ui::point(21.0 * sc, 3.0 * sc), kui_ui::point(21.0 * sc, 5.0 * sc));
            pb.line_to(kui_ui::point(21.0 * sc, 19.0 * sc));
            pb.quad_to(kui_ui::point(21.0 * sc, 21.0 * sc), kui_ui::point(19.0 * sc, 21.0 * sc));
            pb.line_to(kui_ui::point(5.0 * sc, 21.0 * sc));
            pb.quad_to(kui_ui::point(3.0 * sc, 21.0 * sc), kui_ui::point(3.0 * sc, 19.0 * sc));
            pb.line_to(kui_ui::point(3.0 * sc, 5.0 * sc));
            pb.quad_to(kui_ui::point(3.0 * sc, 3.0 * sc), kui_ui::point(5.0 * sc, 3.0 * sc));
            pb.close();
        },
        Ellipse => {
            pb.add_circle(12.0 * sc, 12.0 * sc, 9.0 * sc, 24);
        },
        Triangle => {
            let xs: f32[3] = [12.0, 21.5, 2.5];
            let ys: f32[3] = [3.0, 20.0, 20.0];
            add_polyline(pb, xs, ys, sc, true);
        },
        Star => {
            var xs: f32[>..] = [];
            var ys: f32[>..] = [];
            for i in 0..10 {
                let ang = (PI as f32) * (i / 5.0 - 0.5);
                let rr: f32 = if (i % 2) == 0 { 10.0 } else { 4.4 };
                xs.push(12.0 + rr * cos(ang));
                ys.push(12.0 + rr * sin(ang));
            }
            add_polyline(pb, xs, ys, sc, true);
        },
        Text => {
            let xs1: f32[4] = [5.0, 5.0, 19.0, 19.0];
            let ys1: f32[4] = [7.0, 4.0, 4.0, 7.0];
            add_polyline(pb, xs1, ys1, sc, false);
            pb.move_to(kui_ui::point(12.0 * sc, 4.0 * sc));
            pb.line_to(kui_ui::point(12.0 * sc, 20.0 * sc));
            pb.move_to(kui_ui::point(8.0 * sc, 20.0 * sc));
            pb.line_to(kui_ui::point(16.0 * sc, 20.0 * sc));
        },
        Note => {
            let xs1: f32[5] = [3.0, 14.0, 21.0, 21.0, 3.0];
            let ys1: f32[5] = [4.0, 4.0, 11.0, 20.0, 20.0];
            add_polyline(pb, xs1, ys1, sc, true);
            let xs2: f32[3] = [14.0, 14.0, 21.0];
            let ys2: f32[3] = [4.0, 11.0, 11.0];
            add_polyline(pb, xs2, ys2, sc, false);
        },
        Comment => {},
        Glyph => {},
    }
    pb.stroke_into(dl, sw, color, true);
    kui_ui::canvas_el(ui, sz, sz, dl.vertices)
}

// Single seamless dock + integrated shouldered group tray surface (exact port of dock.rs draw_surface)
fn build_surface_canvas(
    ui: kui_ui::Ui&,
    bar_w: f32,
    tray_x: f32,
    tray_w: f32,
    rise: f32,
    radius_in: f32,
    p: kui::Paint,
) -> kui_ui::El {
    let total_h = TRAY + BAR;
    let w = max(1.0, bar_w - 1.0);
    let r = min(radius_in, w * 0.5);
    let ox: f32 = 0.5;
    let oy: f32 = TRAY + 0.5;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    pb.move_to(kui_ui::point(ox + r, oy));
    if rise > 0.1 && tray_w > 2.0 {
        let left_x = kui_ui::clampf(tray_x, r, max(r, w - r - 2.0));
        let right_x = kui_ui::clampf(tray_x + tray_w, left_x + 1.0, max(left_x + 1.0, w - r));
        let tr = min(radius_in, min(rise * 0.5, (right_x - left_x) * 0.25));
        let shoulder = max(0.0, min(tr, min(left_x - radius_in, w - radius_in - right_x)));

        pb.line_to(kui_ui::point(ox + left_x - shoulder, oy));
        pb.quad_to(kui_ui::point(ox + left_x, oy), kui_ui::point(ox + left_x, oy - shoulder));
        pb.line_to(kui_ui::point(ox + left_x, oy - rise + tr));
        pb.quad_to(kui_ui::point(ox + left_x, oy - rise), kui_ui::point(ox + left_x + tr, oy - rise));
        pb.line_to(kui_ui::point(ox + right_x - tr, oy - rise));
        pb.quad_to(kui_ui::point(ox + right_x, oy - rise), kui_ui::point(ox + right_x, oy - rise + tr));
        pb.line_to(kui_ui::point(ox + right_x, oy - shoulder));
        pb.quad_to(kui_ui::point(ox + right_x, oy), kui_ui::point(ox + right_x + shoulder, oy));
    }
    pb.line_to(kui_ui::point(ox + w - r, oy));
    pb.quad_to(kui_ui::point(ox + w, oy), kui_ui::point(ox + w, oy + r));
    pb.line_to(kui_ui::point(ox + w, oy + BAR - 1.0 - r));
    pb.quad_to(kui_ui::point(ox + w, oy + BAR - 1.0), kui_ui::point(ox + w - r, oy + BAR - 1.0));
    pb.line_to(kui_ui::point(ox + r, oy + BAR - 1.0));
    pb.quad_to(kui_ui::point(ox, oy + BAR - 1.0), kui_ui::point(ox, oy + BAR - 1.0 - r));
    pb.line_to(kui_ui::point(ox, oy + r));
    pb.quad_to(kui_ui::point(ox, oy), kui_ui::point(ox + r, oy));
    pb.close();

    let fill_col = p.panel.blend(p.stage.opacity(0.45));
    pb.fill_into(dl, fill_col);
    pb.stroke_into(dl, 1.0, p.ink.opacity(0.12), true);

    kui_ui::canvas_el(ui, bar_w, total_h, dl.vertices)
}

// Render stylized board shapes (exact colors & geometry from extra_story/dock.rs BoardShape::paint)
fn render_board_shape(ui: kui_ui::Ui&, shape: BoardShape, dark: bool, radius: f32) -> kui_ui::El {
    let outline_hex: u32 = match shape {
        Rectangle => 0x2f8adc,
        Ellipse => 0x23ac74,
        Triangle => 0xe48233,
        Star => 0xdca81c,
    };
    let fill_hex: u32 = match shape {
        Rectangle => if dark { 0x22303f } else { 0xd3e6f9 },
        Ellipse => if dark { 0x23362c } else { 0xd6eddf },
        Triangle => if dark { 0x412f23 } else { 0xfce4d5 },
        Star => if dark { 0x3e3523 } else { 0xf8ecd5 },
    };
    let outline = kui_ui::rgb(outline_hex);
    let fill_c = kui_ui::rgb(fill_hex);

    if shape == BoardShape.Rectangle {
        return kui_ui::div(ui)
            .w(96.0).h(64.0).rounded(radius)
            .bg(fill_c).border(1.5).border_color(outline);
    }
    if shape == BoardShape.Ellipse {
        return kui_ui::div(ui)
            .w(76.0).h(76.0).rounded_full()
            .bg(fill_c).border(1.5).border_color(outline);
    }

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if shape == BoardShape.Triangle {
        pb.move_to(kui_ui::point(42.0, 4.0));
        pb.line_to(kui_ui::point(80.0, 70.0));
        pb.line_to(kui_ui::point(4.0, 70.0));
        pb.close();
        pb.fill_into(dl, fill_c);
        pb.stroke_into(dl, 1.5, outline, true);
        return kui_ui::canvas_el(ui, 84.0, 74.0, dl.vertices);
    }
    // Star
    for i in 0..10 {
        let ang = (PI as f32) * (i / 5.0 - 0.5);
        let rr: f32 = if (i % 2) == 0 { 36.0 } else { 18.0 };
        let px = 40.0 + rr * cos(ang);
        let py = 40.0 + rr * sin(ang);
        if i == 0 { pb.move_to(kui_ui::point(px, py)); } else { pb.line_to(kui_ui::point(px, py)); }
    }
    pb.close();
    pb.fill_into(dl, fill_c);
    pb.stroke_into(dl, 1.5, outline, true);
    kui_ui::canvas_el(ui, 80.0, 77.0, dl.vertices)
}

// Vector scenic artwork for the two photography cards on the board (Lake Crescent & Atlantic coast)
fn build_photo_art(ui: kui_ui::Ui&, is_lake: bool, w: f32, h: f32, radius: f32, dark: bool) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    if is_lake {
        // Lake Crescent, morning — misty teal/slate dawn mountains reflected in calm water
        pb.add_rect(0.0, 0.0, w, h * 0.58);
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x2e4352 } else { 0x9bb7c7 }));
        pb.reset();
        pb.add_rect(0.0, h * 0.58, w, h * 0.42);
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x1c2b36 } else { 0x5c7f94 }));
        // Distant misty ridge
        pb.reset();
        pb.move_to(kui_ui::point(0.0, h * 0.58));
        pb.line_to(kui_ui::point(w * 0.28, h * 0.34));
        pb.line_to(kui_ui::point(w * 0.58, h * 0.48));
        pb.line_to(kui_ui::point(w * 0.84, h * 0.28));
        pb.line_to(kui_ui::point(w, h * 0.42));
        pb.line_to(kui_ui::point(w, h * 0.58));
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x263947 } else { 0x6f90a3 }));
        // Foreground pine headland
        pb.reset();
        pb.move_to(kui_ui::point(0.0, h * 0.60));
        pb.line_to(kui_ui::point(w * 0.45, h * 0.45));
        pb.line_to(kui_ui::point(w * 0.72, h * 0.60));
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x1a2a33 } else { 0x456375 }));
        // Morning sun disc
        pb.reset();
        pb.add_circle(w * 0.68, h * 0.22, 10.0, 20);
        pb.fill_into(dl, kui_ui::rgb(0xf4e4c1).opacity(0.85));
        // Soft water shimmer lines
        for row_i in 0..4 {
            pb.reset();
            let ry = h * 0.66 + row_i * 9.0;
            let rw = max(16.0, w * (0.42 - row_i * 0.06));
            pb.add_rect(w * 0.52 - rw * 0.3, ry, rw, 2.0);
            pb.fill_into(dl, kui_ui::rgb(0xe8eef2).opacity(0.28));
        }
    } else {
        // Atlantic coast, dusk — warm amber-violet horizon and ocean swell
        pb.add_rect(0.0, 0.0, w, h * 0.44);
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x3b354d } else { 0x9b8fa8 }));
        pb.reset();
        pb.add_rect(0.0, h * 0.36, w, h * 0.24);
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x70514a } else { 0xdba98d }));
        pb.reset();
        pb.add_rect(0.0, h * 0.58, w, h * 0.42);
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x222c3b } else { 0x526b82 }));
        // Coastal headland silhouette
        pb.reset();
        pb.move_to(kui_ui::point(0.0, h * 0.58));
        pb.line_to(kui_ui::point(w * 0.36, h * 0.48));
        pb.line_to(kui_ui::point(w * 0.52, h * 0.58));
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(if dark { 0x1c212c } else { 0x3f4756 }));
        // Warm sunset reflection
        for row_i in 0..4 {
            pb.reset();
            let ry = h * 0.64 + row_i * 8.0;
            let rw = max(18.0, w * (0.50 - row_i * 0.08));
            pb.add_rect(w * 0.66 - rw * 0.5, ry, rw, 2.2);
            pb.fill_into(dl, kui_ui::rgb(0xf5c89e).opacity(0.38));
        }
    }

    kui_ui::div(ui)
        .w(w).h(h).rounded(radius).overflow_hidden()
        .child(kui_ui::canvas_el(ui, w, h, dl.vertices))
}

fn build_dots_grid(ui: kui_ui::Ui&, w: f32, h: f32, dot_color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var y: f32 = 12.0;
    while y < h {
        var x: f32 = 12.0;
        while x < w {
            pb.reset();
            pb.add_rect(x, y, 2.0, 2.0);
            pb.fill_into(dl, dot_color);
            x += 22.0;
        }
        y += 22.0;
    }
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn active_slot_for_value(dock: const Dock&) -> i64 {
    var i: i64 = 0;
    while i < dock.items.len {
        if dock.items[i].id == dock.value { return i; }
        var j: i64 = 0;
        while j < dock.items[i].members.len {
            if dock.items[i].members[j].id == dock.value { return i; }
            j += 1;
        }
        i += 1;
    }
    0
}

fn request_select(dock: Dock&, id: const u8[:]) -> bool {
    s32(dock.last_selected.id, id);
    dock.selected_count += 1;
    if !dock.controlled {
        set_value(dock, id);
    }
    true
}

fn request_reorder(dock: Dock&, from_idx: i64, to_idx: i64, ui: kui_ui::Ui&, keep_focus: bool) -> bool {
    if !dock.reorderable || from_idx == to_idx || from_idx < 0 || from_idx >= dock.items.len || to_idx < 0 || to_idx >= dock.items.len {
        return false;
    }
    let moved_id = dock.items[from_idx].id;
    s32(dock.last_reordered.id, moved_id);
    dock.last_reordered.index = to_idx;
    dock.reordered_count += 1;
    if keep_focus { s32(dock.focus_moved_id, moved_id); }
    if !dock.controlled {
        reorder_items_inplace(dock, from_idx, to_idx);
        if keep_focus {
            let base = kui_ui::eid_hash(if dock.id_str.len > 0 { dock.id_str } else { "dock-toolbar" });
            ui.set_focus(kui_ui::eid_child(base, str("slot-", moved_id)), true);
        }
    }
    true
}

fn render_dock(dock: Dock&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = is_reduced(ui);
    let now = kui_ui::now_secs();
    let rtl = ui.rtl || kui::ui_direction() == kui::UiDirection.Rtl;
    let id_str: const u8[:] = if dock.id_str.len > 0 { dock.id_str } else { "dock-toolbar" };
    let base = kui_ui::eid_hash(id_str);
    let sel_eid = kui_ui::eid_child(base, "sel-slide");
    let tray_eid = kui_ui::eid_child(base, "tray-slide");
    let tip_eid = kui_ui::eid_child(base, "tip-slide");
    let tray_box_eid = kui_ui::eid_child(base, "dock-tray");
    var changed = false;

    if dock.items.len == 0 {
        dock.items = default_board_items(ui, dock.comment_badge, dock.shape_shown);
        if dock.value.len == 0 { s32(dock.value, "move"); }
    }
    let n = dock.items.len;
    if n == 0 { return kui_ui::div(ui).id_u64(base), false; }
    dock.roving = max(0, min(n - 1, dock.roving));

    // Outside-click closes open group tray
    if dock.open_slot >= 0 && ui.mouse_down_outside2(ui.bounds_of(base), ui.bounds_of(tray_box_eid)) {
        dock.open_slot = -1;
    }

    // Pointer / touch drag-to-reorder on slots (DRAG_SLOP = 6px)
    if dock.reorderable {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
                dock.drag.consumed = false;
                var si: i64 = 0;
                while si < n {
                    let seid = kui_ui::eid_child(base, str("slot-", dock.items[si].id));
                    let sb = ui.bounds_of(seid);
                    if sb.size.width > 0.0 && sb.contains(kui_ui::point(ev.x, ev.y)) {
                        dock.drag = Drag {
                            active: true,
                            slot: si,
                            to: si,
                            moving: false,
                            cancelled: false,
                            consumed: false,
                            start_x: ev.x,
                            start_y: ev.y,
                            dx: 0.0,
                        };
                        break;
                    }
                    si += 1;
                }
            } else if ev.kind == kui_ui::UiEventKind.MouseMove && dock.drag.active && !dock.drag.cancelled {
                let dx = ev.x - dock.drag.start_x;
                let dy = ev.y - dock.drag.start_y;
                if !dock.drag.moving {
                    if abs(dy) >= DRAG_SLOP && abs(dy) > abs(dx) {
                        dock.drag.cancelled = true;
                        dock.drag.active = false;
                    } else if abs(dx) >= DRAG_SLOP {
                        dock.drag.moving = true;
                        dock.open_slot = -1;
                    }
                }
                if dock.drag.moving {
                    dock.drag.dx = dx;
                    let dir_dx = if rtl { -dx } else { dx };
                    let delta_slots = round(dir_dx / STEP) as i64;
                    dock.drag.to = max(0, min(n - 1, dock.drag.slot + delta_slots));
                }
            } else if ev.kind == kui_ui::UiEventKind.MouseUp && dock.drag.active {
                let was_moving = dock.drag.moving;
                let from_i = dock.drag.slot;
                let to_i = dock.drag.to;
                dock.drag.active = false;
                dock.drag.moving = false;
                dock.drag.dx = 0.0;
                if was_moving {
                    dock.drag.consumed = true;
                    if from_i != to_i && request_reorder(dock, from_i, to_i, ui, false) {
                        changed = true;
                    }
                }
            }
            ev_i += 1;
        }
    }

    // Keyboard navigation on toolbar slots (Left/Right/Home/End roving, Alt+Left/Right reorder, Up open tray, Return/Space choose)
    let key_prev = if rtl { "Right" } else { "Left" };
    let key_next = if rtl { "Left" } else { "Right" };
    var alt_pressed = false;
    var k_ev_i: i64 = 0;
    while k_ev_i < ui.events.len {
        if ui.events[k_ev_i].kind == kui_ui::UiEventKind.KeyDown && ui.events[k_ev_i].alt {
            alt_pressed = true;
        }
        k_ev_i += 1;
    }

    var focused_slot: i64 = -1;
    var si_f: i64 = 0;
    while si_f < n {
        if ui.is_focused(kui_ui::eid_child(base, str("slot-", dock.items[si_f].id))) {
            focused_slot = si_f;
            dock.roving = si_f;
            break;
        }
        si_f += 1;
    }

    if focused_slot >= 0 {
        let cur_it = dock.items[focused_slot];
        if alt_pressed && ui.key_pressed_named(key_next) {
            if focused_slot + 1 < n && request_reorder(dock, focused_slot, focused_slot + 1, ui, true) {
                changed = true;
            }
        } else if alt_pressed && ui.key_pressed_named(key_prev) {
            if focused_slot > 0 && request_reorder(dock, focused_slot, focused_slot - 1, ui, true) {
                changed = true;
            }
        } else if ui.key_pressed_named(key_next) {
            let nxt = (focused_slot + 1) % n;
            dock.roving = nxt;
            ui.set_focus(kui_ui::eid_child(base, str("slot-", dock.items[nxt].id)), true);
        } else if ui.key_pressed_named(key_prev) {
            let nxt = (focused_slot + n - 1) % n;
            dock.roving = nxt;
            ui.set_focus(kui_ui::eid_child(base, str("slot-", dock.items[nxt].id)), true);
        } else if ui.key_pressed_named("Home") {
            dock.roving = 0;
            ui.set_focus(kui_ui::eid_child(base, str("slot-", dock.items[0].id)), true);
        } else if ui.key_pressed_named("End") {
            dock.roving = n - 1;
            ui.set_focus(kui_ui::eid_child(base, str("slot-", dock.items[n - 1].id)), true);
        } else if ui.key_pressed_named("Up") && cur_it.members.len > 0 {
            dock.open_slot = focused_slot;
            dock.retained_slot = focused_slot;
            let sh = max(0, min(cur_it.members.len - 1, cur_it.shown));
            ui.set_focus(kui_ui::eid_child(base, str("member-", cur_it.members[sh].id)), true);
        } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
            if cur_it.members.len > 0 {
                let sh = max(0, min(cur_it.members.len - 1, cur_it.shown));
                if request_select(dock, cur_it.members[sh].id) { changed = true; }
                dock.open_slot = if dock.open_slot == focused_slot { -1 } else { focused_slot };
                if dock.open_slot >= 0 {
                    dock.retained_slot = focused_slot;
                    ui.set_focus(kui_ui::eid_child(base, str("member-", cur_it.members[sh].id)), true);
                }
            } else {
                dock.open_slot = -1;
                if request_select(dock, cur_it.id) { changed = true; }
            }
        } else if ui.key_pressed_named("Escape") && dock.open_slot >= 0 {
            dock.open_slot = -1;
        }
    }

    // Keyboard navigation inside open group tray
    if dock.open_slot >= 0 && dock.open_slot < n && dock.items[dock.open_slot].members.len > 0 {
        let os = dock.open_slot;
        let mlen = dock.items[os].members.len;
        let slot_eid = kui_ui::eid_child(base, str("slot-", dock.items[os].id));
        var foc_m: i64 = -1;
        var mj: i64 = 0;
        while mj < mlen {
            if ui.is_focused(kui_ui::eid_child(base, str("member-", dock.items[os].members[mj].id))) {
                foc_m = mj;
                break;
            }
            mj += 1;
        }
        if ui.key_pressed_named("Escape") || (foc_m >= 0 && ui.key_pressed_named("Down")) {
            dock.open_slot = -1;
            ui.set_focus(slot_eid, true);
        } else if foc_m >= 0 {
            if ui.key_pressed_named(key_next) {
                let nxt = (foc_m + 1) % mlen;
                ui.set_focus(kui_ui::eid_child(base, str("member-", dock.items[os].members[nxt].id)), true);
            } else if ui.key_pressed_named(key_prev) {
                let nxt = (foc_m + mlen - 1) % mlen;
                ui.set_focus(kui_ui::eid_child(base, str("member-", dock.items[os].members[nxt].id)), true);
            } else if ui.key_pressed_named("Home") {
                ui.set_focus(kui_ui::eid_child(base, str("member-", dock.items[os].members[0].id)), true);
            } else if ui.key_pressed_named("End") {
                ui.set_focus(kui_ui::eid_child(base, str("member-", dock.items[os].members[mlen - 1].id)), true);
            } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
                let picked_id = dock.items[os].members[foc_m].id;
                dock.open_slot = -1;
                if request_select(dock, picked_id) { changed = true; }
                ui.set_focus(slot_eid, true);
            }
        }
    }

    // Process slot & tray member pointer clicks (suppressed when drag consumed!)
    var ci: i64 = 0;
    while ci < n {
        let seid = kui_ui::eid_child(base, str("slot-", dock.items[ci].id));
        if ui.was_clicked(seid) && !dock.drag.consumed {
            dock.roving = ci;
            if dock.items[ci].members.len > 0 {
                if dock.open_slot == ci {
                    dock.open_slot = -1;
                } else {
                    dock.open_slot = ci;
                    dock.retained_slot = ci;
                }
                let sh = max(0, min(dock.items[ci].members.len - 1, dock.items[ci].shown));
                if request_select(dock, dock.items[ci].members[sh].id) { changed = true; }
            } else {
                dock.open_slot = -1;
                if request_select(dock, dock.items[ci].id) { changed = true; }
            }
        }
        ci += 1;
    }
    if dock.open_slot >= 0 && dock.open_slot < n {
        let os = dock.open_slot;
        var mj: i64 = 0;
        while mj < dock.items[os].members.len {
            let meid = kui_ui::eid_child(base, str("member-", dock.items[os].members[mj].id));
            if ui.was_clicked(meid) {
                let picked_id = dock.items[os].members[mj].id;
                dock.open_slot = -1;
                if request_select(dock, picked_id) { changed = true; }
                ui.set_focus(kui_ui::eid_child(base, str("slot-", dock.items[os].id)), false);
                break;
            }
            mj += 1;
        }
    }
    dock.drag.consumed = false;

    let active_slot = active_slot_for_value(dock);
    let natural_width = (n - 1) * STEP + SLOT + 2.0 * PAD_PX; // 272px for 6 slots
    let bar_width = natural_width;

    // Sample gliding selection slide (0.25s)
    let sel_target = PAD_PX + active_slot * STEP;
    var sel_x: f32 = sel_target;
    var anim_active = false;
    {
        let st .= ui.state_of(sel_eid);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide.reset(sel_target);
        } else {
            st.primary_slide.duration(sel_target, 0.25, rm);
        }
        let sv, sa = st.primary_slide.value(rm);
        sel_x = sv;
        if sa { anim_active = true; }
    }

    // Sample tray rise & tray horizontal center springs (0.27s open / 0.19s close)
    let tray_open = dock.open_slot >= 0 && dock.open_slot < n && dock.items[dock.open_slot].members.len > 0;
    let tray_slot = if tray_open { dock.open_slot }
        else if dock.retained_slot >= 0 && dock.retained_slot < n && dock.items[dock.retained_slot].members.len > 0 { dock.retained_slot }
        else { -1 };
    let tray_mcnt = if tray_slot >= 0 { dock.items[tray_slot].members.len } else { 0 };
    let tray_w = if tray_mcnt > 0 { min(bar_width, 2.0 * PAD_PX + MEMBER + MEMBER_STEP * (tray_mcnt - 1)) } else { 0.0 };
    let tray_target_x = if tray_slot >= 0 {
        kui_ui::clampf(PAD_PX + tray_slot * STEP + SLOT * 0.5 - tray_w * 0.5, 0.0, max(0.0, bar_width - tray_w))
    } else { 0.0 };

    var tray_amount: f32 = if tray_open { 1.0 } else { 0.0 };
    var tray_left: f32 = tray_target_x;
    {
        let tst .= ui.state_of(tray_eid);
        if !tst.initialized {
            tst.initialized = true;
            tst.primary_slide.reset(tray_amount);
            tst.secondary_slide.reset(tray_target_x);
        } else {
            tst.primary_slide.duration(if tray_open { 1.0 } else { 0.0 }, if tray_open { 0.27 } else { 0.19 }, rm);
            tst.secondary_slide.duration(tray_target_x, 0.22, rm);
        }
        let tv, ta = tst.primary_slide.value(rm);
        let tx, txa = tst.secondary_slide.value(rm);
        tray_amount = kui_ui::clamp01(tv);
        tray_left = tx;
        if ta || txa { anim_active = true; }
    }
    let tray_top = TRAY * tray_amount;

    // Detect hovered or keyboard-focused slot/member for floating tooltip (with 180ms hover delay + 350ms warmth)
    var hover_kind = TargetKind.None;
    var hover_idx: i64 = -1;
    var from_kb = false;
    var hi: i64 = 0;
    while hi < n {
        let seid = kui_ui::eid_child(base, str("slot-", dock.items[hi].id));
        if ui.is_hovered(seid) { hover_kind = TargetKind.Slot; hover_idx = hi; }
        else if ui.is_focus_visible(seid) && hover_kind == TargetKind.None { hover_kind = TargetKind.Slot; hover_idx = hi; from_kb = true; }
        hi += 1;
    }
    if tray_open && tray_slot >= 0 {
        var hj: i64 = 0;
        while hj < dock.items[tray_slot].members.len {
            let meid = kui_ui::eid_child(base, str("member-", dock.items[tray_slot].members[hj].id));
            if ui.is_hovered(meid) { hover_kind = TargetKind.Member; hover_idx = hj; from_kb = false; }
            else if ui.is_focus_visible(meid) && hover_kind == TargetKind.None { hover_kind = TargetKind.Member; hover_idx = hj; from_kb = true; }
            hj += 1;
        }
    }
    if hover_kind != dock.hover_kind || hover_idx != dock.hover_idx {
        if hover_kind != TargetKind.None && dock.hover_kind == TargetKind.None {
            dock.hover_since = now;
        }
        if hover_kind == TargetKind.None && dock.hover_kind != TargetKind.None {
            dock.warm_until = now + 0.35;
        }
        dock.hover_kind = hover_kind;
        dock.hover_idx = hover_idx;
    }
    let tip_ready = hover_kind != TargetKind.None && !dock.drag.moving
        && (from_kb || now <= dock.warm_until || (now - dock.hover_since) >= 0.18 || rm);
    if hover_kind != TargetKind.None && !tip_ready { anim_active = true; }

    // Build sliding selection pill + tool buttons
    let tint = p.bright.opacity(0.13);
    var track = kui_ui::div(ui)
        .relative()
        .w(natural_width)
        .h(BAR)
        .flex_none()
        .child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "dock-selection"))
                .absolute()
                .left(sel_x)
                .top(PAD_PX)
                .size(SLOT)
                .rounded(radius)
                .bg(tint)
        );

    let sel_suffix = kui::tr(ui, ", selected", "，已选中");
    var bi: i64 = 0;
    while bi < n {
        let item = dock.items[bi];
        let is_sel = active_slot == bi;
        let is_group = item.members.len > 0;
        let sh_m = if is_group { max(0, min(item.members.len - 1, item.shown)) } else { 0 };
        let disp_icon = if is_group { item.members[sh_m].icon } else { item.icon };
        let disp_glyph = if is_group { item.members[sh_m].glyph } else { item.glyph };
        let disp_sc: const u8[:] = if is_group { item.members[sh_m].shortcut } else { item.shortcut };
        let seid = kui_ui::eid_child(base, str("slot-", item.id));

        // Drag displacement offset
        var disp_idx = bi;
        if dock.drag.moving {
            if bi == dock.drag.slot { disp_idx = bi; }
            else if dock.drag.slot < dock.drag.to && bi > dock.drag.slot && bi <= dock.drag.to { disp_idx = bi - 1; }
            else if dock.drag.slot > dock.drag.to && bi >= dock.drag.to && bi < dock.drag.slot { disp_idx = bi + 1; }
        }
        let target_x = PAD_PX + disp_idx * STEP + (if dock.drag.moving && bi == dock.drag.slot { dock.drag.dx } else { 0.0 });
        let drag_lift: f32 = if dock.drag.moving && bi == dock.drag.slot && !rm { -4.0 } else { 0.0 };
        let slot_x = target_x;
        let icon_color = if is_sel { p.ink } else { p.secondary };

        var aria_name: u8[>..] = [];
        aria_name.append(item.label);
        if is_group {
            aria_name.append(": ");
            aria_name.append(item.members[sh_m].label);
        }
        if disp_sc.len > 0 {
            aria_name.append(", ");
            aria_name.append(disp_sc);
        }
        if item.badge > 0 {
            aria_name.append(", ");
            aria_name.append(str(item.badge));
        }
        if is_group && is_sel { aria_name.append(sel_suffix); }

        var btn = kui_ui::div(ui)
            .id_u64(seid)
            .role(kgpui::Role.Button)
            .aria_label(aria_name)
            .selected(is_sel)
            .tab_index(if dock.roving == bi { 0 } else { -1 })
            .absolute()
            .left(slot_x)
            .top(PAD_PX + drag_lift)
            .size(SLOT)
            .flex_row()
            .items_center()
            .justify_center()
            .rounded(radius)
            .hover_bg(p.hover.opacity(0.4))
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(draw_dock_icon_el(ui, disp_icon, 20.0, icon_color, disp_glyph));

        if is_group {
            btn = btn.expanded(tray_open && dock.open_slot == bi).child(
                kui_ui::div(ui)
                    .absolute()
                    .right(5.0)
                    .bottom(5.0)
                    .child(kui::glyph_icon(ui, kui::Glyph.Down, 9.0, p.faint))
            );
        }
        if item.badge > 0 {
            if !dock.badge_roll_init {
                dock.badge_roll = kui::rolling_number_new(item.badge, false);
                dock.badge_roll_init = true;
            }
            dock.badge_roll.update(item.badge, rm);
            btn = btn.child(
                kui_ui::div(ui)
                    .absolute()
                    .right(2.0)
                    .top(3.0)
                    .min_w(16.0)
                    .h(16.0)
                    .px_pad(4.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .rounded_full()
                    .bg(kui_ui::rgb(0xe86587))
                    .child(dock.badge_roll.render(ui, 10.0, kgpui::white()).font_semibold())
            );
        }
        track = track.child(btn);
        bi += 1;
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Toolbar)
        .aria_label(if dock.label.len > 0 { dock.label } else { kui::tr(ui, "Tools", "工具") })
        .relative()
        .w(bar_width)
        .h(BAR)
        .flex_none()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(-TRAY)
                .w(bar_width)
                .h(TRAY + BAR)
                .child(build_surface_canvas(ui, bar_width, tray_left, tray_w, tray_top, radius, p))
        )
        .child(kui_ui::div(ui).id("dock-scroll").w_full().h(BAR).overflow_x_scroll().child(track));

    // Integrated rising shape group tray with staggered reveal
    if tray_amount > 0.01 && tray_slot >= 0 {
        let group_it = dock.items[tray_slot];
        var tray_row = kui_ui::div(ui)
            .id_u64(tray_box_eid)
            .role(kgpui::Role.Group)
            .aria_label(group_it.label)
            .absolute()
            .left(tray_left)
            .top(-tray_top)
            .w(tray_w)
            .h(tray_top)
            .overflow_hidden()
            .flex_row()
            .items_end()
            .pb(PAD_PX)
            .px_pad(PAD_PX)
            .gap(4.0);

        var mj: i64 = 0;
        while mj < group_it.members.len {
            let m = group_it.members[mj];
            let meid = kui_ui::eid_child(base, str("member-", m.id));
            let is_m_sel = group_it.shown == mj;
            let stag = if rm { 1.0 } else { kui_ui::clamp01((tray_amount - mj * 0.06) / 0.72) };
            var m_aria: u8[>..] = [];
            m_aria.append(m.label);
            if m.shortcut.len > 0 { m_aria.append(", "); m_aria.append(m.shortcut); }
            var mbtn = kui_ui::div(ui)
                .id_u64(meid)
                .role(kgpui::Role.Button)
                .aria_label(m_aria)
                .selected(is_m_sel)
                .tab_index(0)
                .size(MEMBER)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .rounded(radius)
                .opacity(stag)
                .hover_bg(p.hover.opacity(0.4))
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(draw_dock_icon_el(ui, m.icon, 19.0, p.ink, m.glyph));
            if is_m_sel {
                mbtn = mbtn.bg(p.hover.opacity(0.65));
            }
            tray_row = tray_row.child(mbtn);
            mj += 1;
        }
        root = root.child(tray_row);
    }

    // Floating spring tooltip above hovered/focused tool or member (preserves last label for smooth fade-out!)
    var tip_center: f32 = bar_width * 0.5;
    if tip_ready {
        if hover_kind == TargetKind.Slot && hover_idx >= 0 && hover_idx < n {
            let it = dock.items[hover_idx];
            if it.members.len > 0 {
                let sh_m = max(0, min(it.members.len - 1, it.shown));
                s48(dock.tip_lbl, it.members[sh_m].label);
                s12(dock.tip_sc, it.members[sh_m].shortcut);
            } else {
                s48(dock.tip_lbl, it.label);
                s12(dock.tip_sc, it.shortcut);
            }
            tip_center = PAD_PX + hover_idx * STEP + SLOT * 0.5;
            dock.tip_y = -38.0;
        } else if hover_kind == TargetKind.Member && tray_slot >= 0 && hover_idx >= 0 && hover_idx < dock.items[tray_slot].members.len {
            let it = dock.items[tray_slot].members[hover_idx];
            s48(dock.tip_lbl, it.label);
            s12(dock.tip_sc, it.shortcut);
            tip_center = tray_left + PAD_PX + MEMBER * 0.5 + hover_idx * MEMBER_STEP;
            dock.tip_y = -38.0 - tray_top;
        }
        let lw = ceil(kui_ui::measure_text_width(dock.tip_lbl, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular));
        let sw_extra: f32 = if dock.tip_sc.len > 0 { ceil(kui_ui::measure_text_width(dock.tip_sc, 10.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular)) + 16.0 } else { 0.0 };
        dock.tip_w = min(bar_width, lw + 22.0 + sw_extra);
    }
    let tip_left_target = kui_ui::clampf(tip_center - dock.tip_w * 0.5, 0.0, max(0.0, bar_width - dock.tip_w));
    var tip_alpha: f32 = 0.0;
    var tip_x: f32 = tip_left_target;
    {
        let tst .= ui.state_of(tip_eid);
        if !tst.initialized {
            tst.initialized = true;
            tst.primary_slide.reset(0.0);
            tst.secondary_slide.reset(tip_left_target);
        } else {
            tst.primary_slide.duration(if tip_ready { 1.0 } else { 0.0 }, if tip_ready { 0.14 } else { 0.12 }, rm);
            if tip_ready {
                tst.secondary_slide.duration(tip_left_target, 0.22, rm);
            }
        }
        let a, aa = tst.primary_slide.value(rm);
        let x, xa = tst.secondary_slide.value(rm);
        tip_alpha = kui_ui::clamp01(a);
        tip_x = x;
        if aa || xa { anim_active = true; }
    }
    if tip_alpha > 0.01 && dock.tip_lbl.len > 0 {
        var tip = kui_ui::div(ui)
            .absolute()
            .left(tip_x)
            .top(dock.tip_y)
            .w(dock.tip_w)
            .h(28.0)
            .px_pad(10.0)
            .flex_row()
            .items_center()
            .justify_center()
            .gap(6.0)
            .rounded(radius)
            .bg(p.bright)
            .opacity(tip_alpha)
            .overflow_hidden()
            .child(kui_ui::text_el(ui, dock.tip_lbl).text_size(12.0).text_color(p.inverse).whitespace_nowrap());
        if dock.tip_sc.len > 0 {
            tip = tip.child(
                kui_ui::div(ui)
                    .flex_none()
                    .px_pad(4.0)
                    .py_pad(1.0)
                    .rounded(4.0)
                    .bg(p.inverse.opacity(0.14))
                    .child(kui_ui::text_el(ui, dock.tip_sc).text_size(10.0).text_color(p.inverse).whitespace_nowrap())
            );
        }
        root = root.child(tip);
    }

    if anim_active { ui.request_animation_frame(); }
    return root, changed;
}

struct DemoBoardState {
    initialized: bool = false,
    dock: Dock = Dock {},
    pin0_vis: bool = true,
    pin1_vis: bool = true,
    extra_comments: i64 = 0,
    placed_shape: i64 = 0,
    placed_note: bool = false,
    placed_text: bool = false,
    dirty: bool = false,
}

var preview_boards: DemoBoardState[24] = [DemoBoardState {}; 24];

fn init_demo_board(ui: const kui_ui::Ui&) -> DemoBoardState {
    var b = DemoBoardState {
        initialized: true,
        dock: dock_new("dock-toolbar", kui::tr(ui, "Board tools", "画板工具"), "move"),
        pin0_vis: true,
        pin1_vis: true,
    };
    b.dock.items = default_board_items(ui, 2, 0);
    b
}

// Upstream extra_story/dock.rs Board demo:
// Dotted canvas with Lake Crescent & Atlantic coast photos, clickable comment pins,
// shape/note/comment placement, host shortcuts V/H/R/O/T/N/C, Reset board button, and controlled Dock.
fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let sid = kui_ui::eid_hash("demo:dock");
    let pin0_eid = kui_ui::eid_child(sid, "pin-0");
    let pin1_eid = kui_ui::eid_child(sid, "pin-1");
    let reset_eid = kui_ui::eid_child(sid, "reset");
    let scene_eid = kui_ui::eid_child(sid, "scene");

    let b .= preview_boards[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:dock:session", true) || !b.initialized {
        b = init_demo_board(ui);
    }

    // Host keyboard shortcuts (belong in host story, not reusable Dock!)
    if ui.key_pressed_named("v") || ui.key_pressed_named("V") { set_value(b.dock, "move"); b.dirty = true; }
    if ui.key_pressed_named("h") || ui.key_pressed_named("H") { set_value(b.dock, "hand"); b.dirty = true; }
    if ui.key_pressed_named("r") || ui.key_pressed_named("R") { set_value(b.dock, "rectangle"); b.dirty = true; }
    if ui.key_pressed_named("o") || ui.key_pressed_named("O") { set_value(b.dock, "ellipse"); b.dirty = true; }
    if ui.key_pressed_named("t") || ui.key_pressed_named("T") { set_value(b.dock, "text"); b.dirty = true; }
    if ui.key_pressed_named("n") || ui.key_pressed_named("N") { set_value(b.dock, "note"); b.dirty = true; }
    if ui.key_pressed_named("c") || ui.key_pressed_named("C") { set_value(b.dock, "comment"); b.dirty = true; }

    // Handle Reset button click
    if b.dirty && ui.was_clicked(reset_eid) {
        b = init_demo_board(ui);
    }

    // Handle comment pin clicks (resolve pin & decrement comment badge)
    if b.pin0_vis && ui.was_clicked(pin0_eid) { b.pin0_vis = false; b.dirty = true; }
    if b.pin1_vis && ui.was_clicked(pin1_eid) { b.pin1_vis = false; b.dirty = true; }

    // Handle clicking empty board canvas (isolated from toolbar and tray!)
    let dock_base = kui_ui::eid_hash("dock-toolbar");
    let dock_b = ui.bounds_of(dock_base);
    let tray_b = ui.bounds_of(kui_ui::eid_child(dock_base, "dock-tray"));
    let over_dock = (dock_b.size.width > 0.0 && dock_b.contains(ui.mouse_pos))
        || (tray_b.size.width > 0.0 && tray_b.contains(ui.mouse_pos));
    if ui.was_clicked(scene_eid) && !over_dock {
        let v = b.dock.value;
        if v == "rectangle" { b.placed_shape = 1; b.dirty = true; }
        else if v == "ellipse" { b.placed_shape = 2; b.dirty = true; }
        else if v == "triangle" { b.placed_shape = 3; b.dirty = true; }
        else if v == "star" { b.placed_shape = 4; b.dirty = true; }
        else if v == "text" { b.placed_text = true; b.dirty = true; }
        else if v == "note" { b.placed_note = true; b.dirty = true; }
        else if v == "comment" && b.extra_comments < 3 { b.extra_comments += 1; b.dirty = true; }
    }

    // Sync comment badge count into comment slot
    let badge_count = (if b.pin0_vis { 1 } else { 0 }) + (if b.pin1_vis { 1 } else { 0 }) + b.extra_comments;
    var ci: i64 = 0;
    while ci < b.dock.items.len {
        if b.dock.items[ci].id == "comment" { b.dock.items[ci].badge = badge_count; break; }
        ci += 1;
    }

    let prev_val = b.dock.value;
    let dock_el, dock_changed = render_dock(b.dock, ui);
    if dock_changed && b.dock.value != prev_val { b.dirty = true; }

    let pin0_vis = b.pin0_vis;
    let pin1_vis = b.pin1_vis;
    let extra_comments = b.extra_comments;
    let placed_shape = b.placed_shape;
    let placed_note = b.placed_note;
    let placed_text = b.placed_text;
    let dirty = b.dirty;

    // Responsive board geometry matching extra_story/dock.rs
    let board_w = min(522.0, max(288.0, ui.viewport_w - 32.0));
    let board_h = min(446.0, max(360.0, ui.viewport_h - 48.0));
    let compact = board_w < 420.0;

    let photo0_w = board_w * 0.26;
    let photo0_h: f32 = if compact { 128.0 } else { 171.0 };
    let photo1_w = board_w * 0.34;
    let photo1_h: f32 = if compact { 90.0 } else { 120.0 };

    var scene = kui_ui::div(ui)
        .id_u64(scene_eid)
        .relative()
        .size_full()
        .overflow_hidden()
        // Lead photo: Lake Crescent, morning
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(board_w * 0.08)
                .top(53.0)
                .w(photo0_w)
                .flex_col()
                .gap(5.0)
                .child(build_photo_art(ui, true, photo0_w, photo0_h, radius, dark))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Lake Crescent, morning", "清晨的新月湖")).text_size(11.5).text_color(p.secondary))
        )
        // Side photo: Atlantic coast, dusk
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(board_w * 0.56)
                .top(70.0)
                .w(photo1_w)
                .flex_col()
                .gap(5.0)
                .child(build_photo_art(ui, false, photo1_w, photo1_h, radius, dark))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Atlantic coast, dusk", "暮色中的大西洋海岸")).text_size(11.5).text_color(p.secondary))
        );

    // Placed interactive marks on the board
    if placed_shape >= 1 && placed_shape <= 4 {
        let bs = if placed_shape == 1 { BoardShape.Rectangle }
            else if placed_shape == 2 { BoardShape.Ellipse }
            else if placed_shape == 3 { BoardShape.Triangle }
            else { BoardShape.Star };
        scene = scene.child(
            kui_ui::div(ui)
                .absolute()
                .left(board_w * 0.42)
                .top(board_h * 0.50)
                .child(render_board_shape(ui, bs, dark, radius))
        );
    }
    if placed_text {
        scene = scene.child(
            kui_ui::div(ui)
                .absolute()
                .left(board_w * 0.36)
                .top(board_h * 0.34)
                .w(126.0)
                .h(28.0)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .rounded(radius)
                .bg(p.panel.opacity(0.88))
                .border_1()
                .border_color(p.line)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Board text", "画板文字")).text_size(12.5).text_color(p.ink).whitespace_nowrap())
        );
    }
    if placed_note {
        scene = scene.child(
            kui_ui::div(ui)
                .absolute()
                .left(board_w * 0.62)
                .top(board_h * 0.54)
                .size(104.0)
                .p(8.0)
                .rounded(radius)
                .bg(p.panel.blend(kui_ui::rgb(0xd2a755).opacity(0.25)))
                .border_1()
                .border_color(kui_ui::rgb(0xd2a755).opacity(0.35))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Type here…", "输入文字…")).text_size(12.0).text_color(p.ink))
        );
    }

    // Comment Pin 0 (Lead photo)
    if pin0_vis {
        let p0_lbl = kui::tr(ui, "Lead the board with this one?", "把这张放在开头？");
        var pin0 = kui_ui::div(ui)
            .id_u64(pin0_eid)
            .role(kgpui::Role.Button)
            .aria_label(p0_lbl)
            .tab_index(0)
            .absolute()
            .left(board_w * 0.08)
            .top(14.0)
            .h(30.0)
            .px_pad(4.0)
            .flex_row()
            .items_center()
            .gap(6.0)
            .rounded(radius)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_sm()
            .cursor_pointer()
            .child(
                kui_ui::div(ui)
                    .size(22.0)
                    .flex_none()
                    .rounded_full()
                    .bg_gradient(kui_ui::rgb(0xddbd6a), kui_ui::rgb(0x8c77cc), 2.356)
            );
        if !compact {
            pin0 = pin0.child(kui_ui::text_el(ui, p0_lbl).pr(4.0).text_size(12.0).text_color(p.ink).whitespace_nowrap());
        }
        scene = scene.child(pin0);
    }

    // Comment Pin 1 (Side photo)
    if pin1_vis {
        let p1_lbl = kui::tr(ui, "Try a warmer tone", "试试暖一点的色调");
        var pin1 = kui_ui::div(ui)
            .id_u64(pin1_eid)
            .role(kgpui::Role.Button)
            .aria_label(p1_lbl)
            .tab_index(0)
            .absolute()
            .right(board_w * 0.06)
            .top(52.0)
            .h(30.0)
            .px_pad(4.0)
            .flex_row()
            .items_center()
            .gap(6.0)
            .rounded(radius)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_sm()
            .cursor_pointer();
        if !compact {
            pin1 = pin1.child(kui_ui::text_el(ui, p1_lbl).pl(4.0).text_size(12.0).text_color(p.ink).whitespace_nowrap());
        }
        pin1 = pin1.child(
            kui_ui::div(ui)
                .size(22.0)
                .flex_none()
                .rounded_full()
                .bg_gradient(kui_ui::rgb(0xbc6ec7), kui_ui::rgb(0x69c99c), 2.356)
        );
        scene = scene.child(pin1);
    }

    if extra_comments > 0 {
        let nc_lbl = kui::tr(ui, "New comment", "新评论");
        scene = scene.child(
            kui_ui::div(ui)
                .absolute()
                .left(board_w * 0.24)
                .top(board_h * 0.62)
                .h(30.0)
                .px_pad(6.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .rounded(radius)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .shadow_sm()
                .child(kui::glyph_icon(ui, kui::Glyph.Comment, 12.0, p.faint))
                .child(kui_ui::text_el(ui, nc_lbl).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        );
    }

    var board = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(sid, "dock-board"))
        .relative()
        .w(board_w)
        .h(board_h)
        .rounded(radius)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .left(0.0)
                .w(board_w)
                .h(board_h)
                .child(build_dots_grid(ui, board_w, board_h, p.ink.opacity(0.085)))
        )
        .child(scene);

    if dirty {
        let rst_lbl = kui::tr(ui, "Reset board", "重置画板");
        board = board.child(
            kui_ui::div(ui)
                .id_u64(reset_eid)
                .role(kgpui::Role.Button)
                .aria_label(rst_lbl)
                .tab_index(0)
                .absolute()
                .right(12.0)
                .top(12.0)
                .size(32.0)
                .flex_row()
                .items_center()
                .justify_center()
                .rounded(radius)
                .bg(p.panel)
                .hover_bg(p.hover)
                .border_1()
                .border_color(p.line)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Undo, 16.0, p.ink))
        );
    }

    // Centered floating tool dock anchored near bottom of board (bottom: 26px) + hidden #dock-status
    board = board
        .child(
            kui_ui::div(ui)
                .id("dock-status")
                .role(kgpui::Role.Status)
                .aria_label(b.dock.value)
                .w(0.0).h(0.0).overflow_hidden()
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .bottom(26.0)
                .flex_row()
                .justify_center()
                .child(dock_el)
        );

    kui_ui::div(ui)
        .size_full()
        .flex_col()
        .items_center()
        .justify_center()
        .p(16.0)
        .child(board)
}
