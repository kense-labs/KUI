// Avatar — Square portrait cropped to a circle with a readable initials fallback and live presence dot.
// Source-to-source pure-K port of KUI registry/src/components/avatar.rs & family_story/insights.rs.

namespace kui_avatar;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;

enum AvatarStatus {
    None,
    Online,
    Offline,
}

struct Person {
    name: const u8[:],
    has_gradient: bool = false,
    grad_a: u32 = 0x7c53b1,
    grad_b: u32 = 0xe26094,
    grad_c: u32 = 0xffc46a,
    has_raster: bool = false,
    raster_w: i32 = 0,
    raster_h: i32 = 0,
    raster_pixels: const u8[:] = "",
}

fn person_new(name: const u8[:]) -> Person {
    Person {
        name: name,
        has_gradient: false,
        grad_a: 0x7c53b1,
        grad_b: 0xe26094,
        grad_c: 0xffc46a,
        has_raster: false,
        raster_w: 0,
        raster_h: 0,
        raster_pixels: "",
    }
}

fn person_with_art(name: const u8[:], a: u32, b: u32, c: u32) -> Person {
    Person {
        name: name,
        has_gradient: true,
        grad_a: a,
        grad_b: b,
        grad_c: c,
        has_raster: false,
        raster_w: 0,
        raster_h: 0,
        raster_pixels: "",
    }
}

fn person_with_raster(name: const u8[:], w: i32, h: i32, pixels: const u8[:]) -> Person {
    Person {
        name: name,
        has_gradient: false,
        grad_a: 0x7c53b1,
        grad_b: 0xe26094,
        grad_c: 0xffc46a,
        has_raster: true,
        raster_w: w,
        raster_h: h,
        raster_pixels: pixels,
    }
}

// Exact Rust avatar.rs:72-77: first UTF-8 scalar of first 2 whitespace-separated words preserving case.
fn initials_of(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var i: i64 = 0;
    var words: i64 = 0;
    while i < name.len && words < 2 {
        while i < name.len && (name[i] == ' ' || name[i] == '\t' || name[i] == '\n' || name[i] == '\r') {
            i += 1;
        }
        if i >= name.len { break; }
        let _, end = kui_ui::utf8_next(name, i);
        let seg_len = end - i;
        if out.len + seg_len <= 16 {
            out.append(name[i..end]);
        }
        words += 1;
        while i < name.len && !(name[i] == ' ' || name[i] == '\t' || name[i] == '\n' || name[i] == '\r') {
            i += 1;
        }
    }
    out
}

struct Avatar {
    person: Person,
    size_px: f32 = 36.0,
    status: AvatarStatus = AvatarStatus.None,
    status_motion: kui_ui::Slide = kui_ui::Slide {},
    status_color: kui_ui::Slide = kui_ui::Slide {},
    arrival: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    motion_init: bool = false,
}

fn new(person: Person, size_px: f32 = 36.0) -> Avatar {
    Avatar {
        person: person,
        size_px: max(16.0, size_px),
        status: AvatarStatus.None,
        status_motion: kui_ui::slide_new(0.0),
        status_color: kui_ui::slide_new(0.0),
        arrival: kui_ui::phase_clock_new(),
        motion_init: true,
    }
}

fn with_status(av: Avatar, st: AvatarStatus) -> Avatar {
    let show: f32 = if st != AvatarStatus.None { 1.0 } else { 0.0 };
    let online: f32 = if st == AvatarStatus.Online { 1.0 } else { 0.0 };
    Avatar {
        status: st,
        status_motion: kui_ui::slide_new(show),
        status_color: kui_ui::slide_new(online),
        motion_init: true,
        ..av
    }
}

fn set_status(av: Avatar&, st: AvatarStatus, rm: bool = false) {
    if !av.motion_init {
        av.status_motion.reset(if av.status != AvatarStatus.None { 1.0 } else { 0.0 });
        av.status_color.reset(if av.status == AvatarStatus.Online { 1.0 } else { 0.0 });
        av.motion_init = true;
    }
    if av.status == st { return; }
    av.status = st;
    if st != AvatarStatus.None {
        av.status_color.duration(if st == AvatarStatus.Online { 1.0 } else { 0.0 }, 0.26, rm);
    }
    av.status_motion.duration(if st != AvatarStatus.None { 1.0 } else { 0.0 }, 0.26, rm);
}

// Render circular portrait with initials fallback underneath artwork/image (matching avatar.rs:71-102).
fn portrait(ui: kui_ui::Ui&, person: Person, size_px: f32, id_suffix: const u8[:] = "") -> kui_ui::El {
    let p = kui::paint_get();
    let initials = initials_of(person.name);
    let sz = max(16.0, size_px);

    var face = kui_ui::div(ui)
        .role(kgpui::Role.Image)
        .aria_label(person.name)
        .relative().flex_none()
        .size(sz).rounded_full().overflow_hidden()
        .bg(p.hover)
        .flex_row().items_center().justify_center()
        .child(
            kui_ui::text_el(ui, initials)
                .text_size(sz * 0.35).text_color(p.ink).whitespace_nowrap()
        );

    if id_suffix.len > 0 {
        face = face.id(str("av:", person.name, ":", id_suffix));
    } else if person.name.len > 0 {
        face = face.id(person.name);
    }

    if person.has_raster && person.raster_w > 0 && person.raster_h > 0 {
        face = face.child(
            kui_ui::div(ui).absolute().inset_0().rounded_full().overflow_hidden()
                .child(kui_ui::raster_el(ui, sz, sz, person.raster_w, person.raster_h, person.raster_pixels))
        );
    } else if person.has_gradient {
        let start_c = kui_ui::rgb(person.grad_a);
        let mid_c = kui_ui::rgb(person.grad_b);
        let end_c = kui_ui::rgb(person.grad_c);
        face = face.child(
            kui_ui::div(ui).absolute().inset_0().rounded_full()
                .bg_gradient(start_c, end_c, 0.85)
                .child(
                    kui_ui::div(ui).absolute().inset_0().rounded_full()
                        .bg_gradient(mid_c.opacity(0.45), end_c.opacity(0.35), 2.1)
                )
        );
    }
    face
}

fn render_status_dot(ui: kui_ui::Ui&, sz: f32, status: f32, color: f32, p: kui::Paint) -> kui_ui::El {
    let dot_sz = sz * 0.24 * (0.6 + status * 0.4);
    kui_ui::div(ui)
        .absolute().right(0.0).bottom(0.0)
        .size(dot_sz).rounded_full()
        .border_1().border_color(p.stage)
        .opacity(status)
        .bg(p.secondary)
        .child(
            kui_ui::div(ui)
                .size_full().rounded_full()
                .bg(p.success.opacity(color))
        )
}

fn render_stateful(av: Avatar&, ui: kui_ui::Ui&, id_suffix: const u8[:] = "") -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let sz = max(16.0, av.size_px);
    if !av.motion_init {
        av.status_motion.reset(if av.status != AvatarStatus.None { 1.0 } else { 0.0 });
        av.status_color.reset(if av.status == AvatarStatus.Online { 1.0 } else { 0.0 });
        av.motion_init = true;
    }
    let st_raw, st_act = av.status_motion.value(rm);
    let col_raw, col_act = av.status_color.value(rm);
    let _, arr_act = av.arrival.time(0.24, rm);
    if st_act || col_act || arr_act { ui.request_animation_frame(); }
    let status = kui_ui::clamp01(st_raw);
    let color = kui_ui::clamp01(col_raw);

    var root = kui_ui::div(ui)
        .relative().flex_none().size(sz)
        .child(portrait(ui, av.person, sz, id_suffix));
    if status > 0.001 {
        root = root.child(render_status_dot(ui, sz, status, color, p));
    }
    root
}

fn render(av: Avatar, ui: kui_ui::Ui&, id_suffix: const u8[:] = "") -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let sz = max(16.0, av.size_px);
    var status: f32 = if av.status != AvatarStatus.None { 1.0 } else { 0.0 };
    var color: f32 = if av.status == AvatarStatus.Online { 1.0 } else { 0.0 };

    if av.motion_init {
        var sm = av.status_motion;
        var sc = av.status_color;
        let sv, sact = sm.value(rm);
        let cv, cact = sc.value(rm);
        if sact || cact { ui.request_animation_frame(); }
        status = kui_ui::clamp01(sv);
        color = kui_ui::clamp01(cv);
    }

    var root = kui_ui::div(ui)
        .relative().flex_none().size(sz)
        .child(portrait(ui, av.person, sz, id_suffix));

    if status > 0.001 {
        root = root.child(render_status_dot(ui, sz, status, color, p));
    }
    root
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();

    // Exact upstream 3-portrait showcase from family_story/insights.rs lines 233-253, 669-688
    let emma = person_with_art("Emma Collins", 0x7c53b1, 0xe26094, 0xffc46a);
    let marcus = person_with_art("Marcus Johnson", 0x62b39c, 0x65d1c2, 0xf281ba);
    let ava = person_with_art("Ava Mitchell", 0xfa9d6b, 0xe8c956, 0xb8d686);

    let av0 = new(emma, 28.0).with_status(AvatarStatus.Online).render(ui, "sm");
    let av1 = new(marcus, 36.0).with_status(AvatarStatus.Offline).render(ui, "md");
    let av2 = new(ava, 48.0).render(ui, "lg");

    let col_w = min(132.0, max(1.0, ui.viewport_w - 24.0));
    let c0 = kui_ui::div(ui).w(col_w).flex_col().items_center().gap(4.0)
        .child(av0)
        .child(kui_ui::text_el(ui, "Emma Collins").text_size(13.0).line_height(20.0).font_semibold().text_color(p.ink).whitespace_nowrap())
        .child(kui_ui::text_el(ui, kui::tr(ui, "Small", "小")).text_size(12.0).line_height(17.0).text_color(p.secondary).whitespace_nowrap());

    let c1 = kui_ui::div(ui).w(col_w).flex_col().items_center().gap(4.0)
        .child(av1)
        .child(kui_ui::text_el(ui, "Marcus Johnson").text_size(13.0).line_height(20.0).font_semibold().text_color(p.ink).whitespace_nowrap())
        .child(kui_ui::text_el(ui, kui::tr(ui, "Medium", "中")).text_size(12.0).line_height(17.0).text_color(p.secondary).whitespace_nowrap());

    let c2 = kui_ui::div(ui).w(col_w).flex_col().items_center().gap(4.0)
        .child(av2)
        .child(kui_ui::text_el(ui, "Ava Mitchell").text_size(13.0).line_height(20.0).font_semibold().text_color(p.ink).whitespace_nowrap())
        .child(kui_ui::text_el(ui, kui::tr(ui, "Large", "大")).text_size(12.0).line_height(17.0).text_color(p.secondary).whitespace_nowrap());

    kui_ui::div(ui)
        .w_full()
        .flex_row().flex_wrap().items_center().justify_center().gap(8.0)
        .child(c0).child(c1).child(c2)
}
