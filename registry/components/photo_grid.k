// PhotoGrid — Scrollable square photo album with animated density levels (5/3/2),
// favorites, roving keyboard navigation, shared-element viewer, swipe/pull-to-dismiss,
// and centered filmstrip scrubber.
// Source-to-source pure-K port of KUI `components/photo_grid.rs` and `extra_story/photo_grid.rs`.

namespace kui_photo_grid;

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
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;

let PHOTO_COUNT: i64 = 16;
let GAP: f32 = 3.0;
let HEADER_H: f32 = 60.0;
let PANEL_H: f32 = 380.0;
let MIN_HEIGHT: f32 = 320.0;
let COMPACT_WIDTH: f32 = 480.0;

struct GridPhoto {
    id: const u8[:] = "",
    title: const u8[:] = "",
    detail: const u8[:] = "",
    ratio: f32 = 1.0,
    scene_idx: i64 = 0,
}

struct State {
    id_str: const u8[:] = "kui-photo-grid",
    title: const u8[:] = "",
    columns: i64 = 3,
    active: i64 = -1,
    focused: i64 = 0,
    height: f32 = 380.0,
    show_hint: bool = true,
    photos: GridPhoto[>..] = [],
}

fn new(id: const u8[:] = "kui-photo-grid") -> State {
    State {
        id_str: id,
        title: "",
        columns: 3,
        active: -1,
        focused: 0,
        height: PANEL_H,
        show_hint: true,
        photos: [],
    }
}

fn fill_r(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rect(x, y, w, h);
    pb.fill_into(dl, col);
}

fn fill_rr(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, r: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rounded_rect(x, y, w, h, r, r);
    pb.fill_into(dl, col);
}

fn bit_for(idx: i64) -> i64 {
    if idx < 0 || idx >= 60 { return 0; }
    1 << idx
}

fn photo_title(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "A quiet room", "安静的房间"); }
    if idx == 1 { return kui::tr(ui, "Light through the dome", "穹顶上的天光"); }
    if idx == 2 { return kui::tr(ui, "The drawing room", "会客厅"); }
    if idx == 3 { return kui::tr(ui, "The Nantucket kitchen", "楠塔基特的厨房"); }
    if idx == 4 { return kui::tr(ui, "A quiet aisle", "静谧的过道"); }
    if idx == 5 { return kui::tr(ui, "Inside the synagogue", "会堂内部"); }
    if idx == 6 { return kui::tr(ui, "Glazed teabowl", "釉色茶碗"); }
    if idx == 7 { return kui::tr(ui, "The Blue Marble", "蓝色弹珠"); }
    if idx == 8 { return kui::tr(ui, "Lunar orbit", "月球轨道"); }
    if idx == 9 { return kui::tr(ui, "Apollo 17", "阿波罗十七号"); }
    if idx == 10 { return kui::tr(ui, "Preparing for flight", "飞行准备"); }
    if idx == 11 { return kui::tr(ui, "On the lunar surface", "月球表面"); }
    if idx == 12 { return kui::tr(ui, "Apollo mission photograph", "登月任务照片"); }
    if idx == 13 { return kui::tr(ui, "The lunar field", "月面考察"); }
    if idx == 14 { return kui::tr(ui, "Across the Moon", "横越月面"); }
    kui::tr(ui, "A lunar panorama", "月面全景")
}

fn photo_detail(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx < 7 { return kui::tr(ui, "Museum collection", "馆藏精选"); }
    kui::tr(ui, "Apollo archive", "阿波罗档案")
}

fn photo_ratio(idx: i64) -> f32 {
    if idx == 0 { return 338.0 / 460.0; }
    if idx == 1 { return 354.0 / 460.0; }
    if idx == 2 { return 460.0 / 366.0; }
    if idx == 3 { return 460.0 / 313.0; }
    if idx == 4 { return 398.0 / 460.0; }
    if idx == 5 { return 460.0 / 376.0; }
    if idx == 6 { return 460.0 / 322.0; }
    if idx == 7 { return 415.0 / 520.0; }
    if idx == 8 { return 427.0 / 520.0; }
    if idx == 9 { return 516.0 / 520.0; }
    if idx == 10 { return 435.0 / 520.0; }
    if idx == 11 { return 532.0 / 520.0; }
    if idx == 15 { return 660.0 / 122.0; }
    1.0
}

fn st_count(st: const State&) -> i64 {
    if st.photos.len > 0 { return st.photos.len; }
    PHOTO_COUNT
}

fn st_photo_title(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if st.photos.len > 0 && idx >= 0 && idx < st.photos.len {
        return st.photos[idx].title;
    }
    photo_title(ui, idx)
}

fn st_photo_detail(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if st.photos.len > 0 && idx >= 0 && idx < st.photos.len {
        return st.photos[idx].detail;
    }
    photo_detail(ui, idx)
}

fn st_photo_ratio(st: const State&, idx: i64) -> f32 {
    if st.photos.len > 0 && idx >= 0 && idx < st.photos.len {
        return max(0.2, st.photos[idx].ratio);
    }
    photo_ratio(idx)
}

fn st_photo_scene(st: const State&, idx: i64) -> i64 {
    if st.photos.len > 0 && idx >= 0 && idx < st.photos.len {
        return st.photos[idx].scene_idx;
    }
    idx
}

fn render_photo_scene(ui: kui_ui::Ui&, idx: i64, w: f32, h: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let k = idx % 16;

    if k == 0 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.72, kui_ui::rgb(0xdfd5c6));
        fill_r(dl, pb, 0.0, h * 0.72, w, h * 0.28, kui_ui::rgb(0xa48563));
        fill_rr(dl, pb, w * 0.56, h * 0.16, w * 0.28, h * 0.44, w * 0.14, kui_ui::rgb(0xfaf0dc));
        fill_rr(dl, pb, w * 0.14, h * 0.64, w * 0.46, h * 0.08, 2.0, kui_ui::rgb(0x7c593c));
    } else if k == 1 {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0x3a322b));
        fill_rr(dl, pb, w * 0.06, -h * 0.06, w * 0.88, h * 0.56, w * 0.44, kui_ui::rgb(0x6d5c4c));
        fill_rr(dl, pb, w * 0.37, h * 0.07, w * 0.26, h * 0.10, w * 0.08, kui_ui::rgb(0xf8ecd2));
        pb.reset();
        pb.move_to(kgpui::Point { x: w * 0.39, y: h * 0.16 });
        pb.line_to(kgpui::Point { x: w * 0.61, y: h * 0.16 });
        pb.line_to(kgpui::Point { x: w * 0.86, y: h * 0.86 });
        pb.line_to(kgpui::Point { x: w * 0.52, y: h * 0.86 });
        pb.close();
        pb.fill_into(dl, kui_ui::rgba(0xffe9bc46));
        fill_r(dl, pb, 0.0, h * 0.74, w, h * 0.26, kui_ui::rgb(0xc4b198));
    } else if k == 2 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.70, kui_ui::rgb(0x556257));
        fill_r(dl, pb, 0.0, h * 0.70, w, h * 0.30, kui_ui::rgb(0x7c593c));
        fill_r(dl, pb, w * 0.30, h * 0.44, w * 0.40, h * 0.26, kui_ui::rgb(0xe2d9ce));
        fill_r(dl, pb, w * 0.38, h * 0.52, w * 0.24, h * 0.18, kui_ui::rgb(0x282320));
        fill_rr(dl, pb, w * 0.36, h * 0.14, w * 0.28, h * 0.28, w * 0.14, kui_ui::rgb(0xc8a462));
        fill_rr(dl, pb, w * 0.12, h * 0.76, w * 0.76, h * 0.18, 3.0, kui_ui::rgb(0x9b4f3d));
    } else if k == 3 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.68, kui_ui::rgb(0xd4cbbd));
        fill_r(dl, pb, 0.0, h * 0.68, w, h * 0.32, kui_ui::rgb(0x886a4c));
        fill_r(dl, pb, w * 0.10, h * 0.18, w * 0.26, h * 0.34, kui_ui::rgb(0xf4efe4));
        fill_r(dl, pb, w * 0.46, h * 0.46, w * 0.44, h * 0.22, kui_ui::rgb(0x5a6e6a));
        fill_r(dl, pb, w * 0.44, h * 0.43, w * 0.48, h * 0.04, kui_ui::rgb(0xb48a5a));
        fill_rr(dl, pb, w * 0.18, h * 0.62, w * 0.24, h * 0.16, 4.0, kui_ui::rgb(0x9a6d43));
    } else if k == 4 {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0x2c2b30));
        fill_r(dl, pb, w * 0.18, h * 0.08, w * 0.64, h * 0.66, kui_ui::rgb(0x494750));
        fill_rr(dl, pb, w * 0.37, h * 0.16, w * 0.26, h * 0.26, w * 0.13, kui_ui::rgb(0xd8a86a));
        fill_rr(dl, pb, w * 0.42, h * 0.21, w * 0.16, h * 0.16, w * 0.08, kui_ui::rgb(0x7099c4));
        fill_r(dl, pb, 0.0, h * 0.74, w, h * 0.26, kui_ui::rgb(0x857f76));
    } else if k == 5 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.72, kui_ui::rgb(0xc8baa5));
        fill_r(dl, pb, 0.0, h * 0.72, w, h * 0.28, kui_ui::rgb(0x765940));
        fill_rr(dl, pb, w * 0.22, h * 0.14, w * 0.56, h * 0.50, w * 0.28, kui_ui::rgb(0x8f765b));
        fill_rr(dl, pb, w * 0.32, h * 0.26, w * 0.36, h * 0.36, w * 0.18, kui_ui::rgb(0xf4e3be));
        fill_r(dl, pb, w * 0.10, h * 0.66, w * 0.80, h * 0.08, kui_ui::rgb(0x5b422d));
    } else if k == 6 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.70, kui_ui::rgb(0x252423));
        fill_r(dl, pb, 0.0, h * 0.70, w, h * 0.30, kui_ui::rgb(0x3a3632));
        fill_rr(dl, pb, w * 0.24, h * 0.34, w * 0.52, h * 0.42, w * 0.20, kui_ui::rgb(0x526b62));
        fill_rr(dl, pb, w * 0.26, h * 0.34, w * 0.48, h * 0.14, w * 0.10, kui_ui::rgb(0x8ba89c));
        fill_r(dl, pb, w * 0.36, h * 0.74, w * 0.28, h * 0.06, kui_ui::rgb(0x4b3b2f));
    } else if k == 7 {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0x090c12));
        let d = min(w, h) * 0.72;
        let ox = (w - d) * 0.5;
        let oy = (h - d) * 0.5;
        fill_rr(dl, pb, ox, oy, d, d, d * 0.5, kui_ui::rgb(0x24569e));
        fill_rr(dl, pb, ox + d * 0.16, oy + d * 0.18, d * 0.42, d * 0.36, d * 0.16, kui_ui::rgb(0xb89668));
        fill_rr(dl, pb, ox + d * 0.26, oy + d * 0.66, d * 0.48, d * 0.22, d * 0.11, kui_ui::rgb(0xeaf2f8));
        fill_rr(dl, pb, ox + d * 0.12, oy + d * 0.44, d * 0.66, d * 0.14, d * 0.07, kui_ui::rgba(0xffffff88));
    } else if k == 8 {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0x080a0f));
        fill_rr(dl, pb, -w * 0.12, h * 0.46, w * 1.24, h * 0.85, w * 0.60, kui_ui::rgb(0x9a9894));
        fill_rr(dl, pb, w * 0.26, h * 0.62, w * 0.16, w * 0.12, w * 0.06, kui_ui::rgb(0x767470));
        fill_rr(dl, pb, w * 0.58, h * 0.70, w * 0.22, w * 0.14, w * 0.07, kui_ui::rgb(0x7c7a75));
        fill_rr(dl, pb, w * 0.64, h * 0.18, w * 0.14, w * 0.14, w * 0.07, kui_ui::rgb(0x4b82c8));
    } else if k == 9 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.68, kui_ui::rgb(0x0b0d12));
        fill_r(dl, pb, 0.0, h * 0.68, w, h * 0.32, kui_ui::rgb(0x8c8a85));
        fill_rr(dl, pb, w * 0.34, h * 0.32, w * 0.32, h * 0.24, 6.0, kui_ui::rgb(0xcfa146));
        fill_rr(dl, pb, w * 0.38, h * 0.20, w * 0.24, h * 0.16, 8.0, kui_ui::rgb(0xc6c8cc));
        fill_r(dl, pb, w * 0.28, h * 0.54, 3.0, h * 0.20, kui_ui::rgb(0xbeb8aa));
        fill_r(dl, pb, w * 0.69, h * 0.54, 3.0, h * 0.20, kui_ui::rgb(0xbeb8aa));
    } else if k == 10 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.76, kui_ui::rgb(0x2d4a72));
        fill_r(dl, pb, 0.0, h * 0.76, w, h * 0.24, kui_ui::rgb(0x3b423c));
        fill_r(dl, pb, w * 0.45, h * 0.14, w * 0.10, h * 0.62, kui_ui::rgb(0xf0f2f4));
        fill_r(dl, pb, w * 0.45, h * 0.30, w * 0.10, h * 0.08, kui_ui::rgb(0x1f2226));
        fill_r(dl, pb, w * 0.45, h * 0.56, w * 0.10, h * 0.06, kui_ui::rgb(0x1f2226));
        fill_r(dl, pb, w * 0.32, h * 0.20, w * 0.09, h * 0.56, kui_ui::rgb(0xb54b38));
    } else if k == 11 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.58, kui_ui::rgb(0x0c0e13));
        fill_r(dl, pb, 0.0, h * 0.58, w, h * 0.42, kui_ui::rgb(0x9a9791));
        fill_rr(dl, pb, w * 0.38, h * 0.26, w * 0.24, h * 0.22, w * 0.11, kui_ui::rgb(0xeaeae6));
        fill_rr(dl, pb, w * 0.42, h * 0.31, w * 0.16, h * 0.11, w * 0.05, kui_ui::rgb(0xc8993e));
        fill_rr(dl, pb, w * 0.34, h * 0.46, w * 0.32, h * 0.30, 8.0, kui_ui::rgb(0xe2e2dd));
    } else if k == 12 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.56, kui_ui::rgb(0x0a0c10));
        fill_r(dl, pb, 0.0, h * 0.56, w, h * 0.44, kui_ui::rgb(0x94918c));
        fill_r(dl, pb, w * 0.42, h * 0.24, 3.0, h * 0.50, kui_ui::rgb(0xd4d6d8));
        fill_r(dl, pb, w * 0.45, h * 0.26, w * 0.28, h * 0.18, kui_ui::rgb(0xc24844));
        fill_r(dl, pb, w * 0.45, h * 0.26, w * 0.12, h * 0.10, kui_ui::rgb(0x2a4578));
    } else if k == 13 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.46, kui_ui::rgb(0x090b0f));
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: h * 0.52 });
        pb.line_to(kgpui::Point { x: w * 0.38, y: h * 0.34 });
        pb.line_to(kgpui::Point { x: w, y: h * 0.48 });
        pb.line_to(kgpui::Point { x: w, y: h });
        pb.line_to(kgpui::Point { x: 0.0, y: h });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0x888580));
        fill_rr(dl, pb, w * 0.54, h * 0.52, w * 0.32, h * 0.26, 10.0, kui_ui::rgb(0xb4b1aa));
        fill_rr(dl, pb, w * 0.58, h * 0.56, w * 0.16, h * 0.18, 6.0, kui_ui::rgb(0x585652));
    } else if k == 14 {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0x080a0e));
        let d = min(w, h) * 0.74;
        let ox = (w - d) * 0.5;
        let oy = (h - d) * 0.5;
        fill_rr(dl, pb, ox, oy, d, d, d * 0.5, kui_ui::rgb(0xc7c4be));
        fill_rr(dl, pb, ox + d * 0.18, oy + d * 0.24, d * 0.34, d * 0.28, d * 0.14, kui_ui::rgb(0x888682));
        fill_rr(dl, pb, ox + d * 0.46, oy + d * 0.48, d * 0.30, d * 0.26, d * 0.12, kui_ui::rgb(0x74726e));
        fill_rr(dl, pb, ox + d * 0.54, oy + d * 0.20, d * 0.16, d * 0.16, d * 0.08, kui_ui::rgb(0x9e9c96));
    } else {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.44, kui_ui::rgb(0x0a0c11));
        fill_r(dl, pb, 0.0, h * 0.44, w, h * 0.56, kui_ui::rgb(0x9b9892));
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: h * 0.44 });
        pb.line_to(kgpui::Point { x: w * 0.28, y: h * 0.32 });
        pb.line_to(kgpui::Point { x: w * 0.62, y: h * 0.40 });
        pb.line_to(kgpui::Point { x: w * 0.85, y: h * 0.30 });
        pb.line_to(kgpui::Point { x: w, y: h * 0.42 });
        pb.line_to(kgpui::Point { x: w, y: h * 0.52 });
        pb.line_to(kgpui::Point { x: 0.0, y: h * 0.52 });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0x7a7772));
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render_heart_icon(ui: kui_ui::Ui&, size: f32, col: kgpui::Hsla, filled: bool) -> kui_ui::El {
    let frag: const u8[:] = if filled {
        "<path d=\"M12 20.4C12 20.4 3.5 14.8 3.5 8.8C3.5 5.9 5.7 3.8 8.3 3.8C10 3.8 11.4 4.7 12 6C12.6 4.7 14 3.8 15.7 3.8C18.3 3.8 20.5 5.9 20.5 8.8C20.5 14.8 12 20.4 12 20.4Z\" fill=\"currentColor\"/>"
    } else {
        "<path d=\"M12 20.4C12 20.4 3.5 14.8 3.5 8.8C3.5 5.9 5.7 3.8 8.3 3.8C10 3.8 11.4 4.7 12 6C12.6 4.7 14 3.8 15.7 3.8C18.3 3.8 20.5 5.9 20.5 8.8C20.5 14.8 12 20.4 12 20.4Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linejoin=\"round\"/>"
    };
    kui_ui::svg_el(ui, frag, size, 24.0, col)
}

fn render_mosaic_icon(ui: kui_ui::Ui&, cols: i64, col: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let n = if cols < 2 { 2 } else if cols > 5 { 5 } else { cols };
    let gap: f32 = 1.5;
    let side = (16.0 - (n - 1) * gap) / n;
    var row_i: i64 = 0;
    while row_i < n {
        var col_i: i64 = 0;
        while col_i < n {
            fill_r(dl, pb, col_i * (side + gap), row_i * (side + gap), side, side, col);
            col_i += 1;
        }
        row_i += 1;
    }
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

fn render_dir_icon(ui: kui_ui::Ui&, back: bool, arrow: bool, col: kgpui::Hsla) -> kui_ui::El {
    let frag: const u8[:] = if back && arrow {
        "<path d=\"M15 12H5m0 0 4-4m-4 4 4 4\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>"
    } else if back {
        "<path d=\"M12 6 7 12l5 6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>"
    } else {
        "<path d=\"M8 6l5 6-5 6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>"
    };
    kui_ui::svg_el(ui, frag, 16.0, 20.0, col)
}

fn level_for(idx: i64) -> i64 {
    if idx == 0 { return 5; }
    if idx == 1 { return 3; }
    2
}

fn level_index(cols: i64) -> i64 {
    if cols >= 5 { return 0; }
    if cols >= 3 { return 1; }
    2
}

fn cell_rect(panel_w: f32, cols: i64, idx: i64) -> f32, f32, f32 {
    let c = max(1, cols);
    let side = max(1.0, (panel_w - GAP * (c + 1)) / c);
    let pitch = side + GAP;
    let r = idx / c;
    let col = idx % c;
    return GAP + pitch * col, pitch * r, side;
}

fn fit_rect(room_w: f32, room_h: f32, ratio: f32) -> f32, f32, f32, f32 {
    let r = max(0.1, ratio);
    var fw = room_w;
    var fh = fw / r;
    if fh > room_h {
        fh = room_h;
        fw = fh * r;
    }
    if fw > room_w { fw = room_w; }
    let fx = (room_w - fw) * 0.5;
    let fy = (room_h - fh) * 0.5;
    return fx, fy, fw, fh;
}

fn thumb_width_for(ratio: f32, thumb_h: f32) -> f32 {
    kui_ui::clampf(thumb_h * ratio, 22.0, 60.0)
}

fn ctrl_wheel_dy(ui: const kui_ui::Ui&) -> f32 {
    var total: f32 = 0.0;
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.MouseWheel && ev.ctrl {
            total += ev.dy;
        }
        i += 1;
    }
    total
}

fn mouse_down_pos_in(ui: const kui_ui::Ui&, b: kui_ui::Bounds) -> f32, f32, bool {
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && b.contains(kui_ui::point(ev.x, ev.y)) {
            return ev.x, ev.y, true;
        }
        i += 1;
    }
    return 0.0, 0.0, false;
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let count = st_count(st);

    let sid = kui_ui::eid_hash(st.id_str);
    let scroll_eid = kui_ui::eid_child(sid, "scroll");
    let back_eid = kui_ui::eid_child(sid, "back");
    let fav_eid = kui_ui::eid_child(sid, "fav");
    let prev_eid = kui_ui::eid_child(sid, "prev");
    let next_eid = kui_ui::eid_child(sid, "next");
    let strip_eid = kui_ui::eid_child(sid, "strip-slider");
    let swipe_eid = kui_ui::eid_child(sid, "swipe");
    let anim2_eid = kui_ui::eid_child(sid, "anim2");
    let pull_eid = kui_ui::eid_child(sid, "pull");
    let reflow_eid = kui_ui::eid_child(sid, "reflow");
    let dens_base = kui_ui::eid_child(sid, "dens");
    let tile_base = kui_ui::eid_child(sid, "tile");
    let strip_base = kui_ui::eid_child(sid, "strip");

    let panel_h = max(MIN_HEIGHT, st.height);
    let panel_w = min(522.0, max(240.0, ui.viewport_w - 32.0));
    let compact = panel_w < COMPACT_WIDTH;

    var columns: i64 = st.columns;
    var prev_columns: i64 = st.columns;
    var active: i64 = st.active;
    var closing = false;
    var prev_active: i64 = -1;
    var page_dir: f32 = 0.0;
    var focused_cell: i64 = st.focused;
    var fav_mask: i64 = 0;

    // Read persistent state
    {
        let r .= ui.state_of(sid);
        if !r.initialized {
            r.initialized = true;
            r.int_val = st.columns;
            r.float_val = st.active;
            r.float_val2 = bit_for(2) + bit_for(14);
            r.bool_val = false; // closing flag
            r.primary_slide = kui_ui::slide_new(if st.active >= 0 { 1.0 } else { 0.0 });
            r.secondary_slide = kui_ui::slide_new(1.0); // page slide
            r.hover_slide = kui_ui::slide_new(1.0); // heart pop slide
        }
        columns = r.int_val;
        active = r.float_val as i64;
        fav_mask = r.float_val2 as i64;
        closing = r.bool_val;
    }
    {
        let a2 .= ui.state_of(anim2_eid);
        if !a2.initialized {
            a2.initialized = true;
            a2.int_val = -1; // previous photo index
            a2.float_val = 0.0; // page dir
            a2.float_val2 = st.focused; // focused cell
        }
        prev_active = a2.int_val;
        page_dir = a2.float_val;
        focused_cell = a2.float_val2 as i64;
    }
    {
        let rf .= ui.state_of(reflow_eid);
        if !rf.initialized {
            rf.initialized = true;
            rf.int_val = columns; // old columns for reflow lerp
            rf.primary_slide = kui_ui::slide_new(1.0); // density slide
            rf.float_val = 0.0; // wheel accumulator
        }
        prev_columns = rf.int_val;
    }
    {
        let pl .= ui.state_of(pull_eid);
        if !pl.initialized {
            pl.initialized = true;
            pl.int_val = 0; // drag target: 0=none, 1=viewer, 2=strip
            pl.primary_slide = kui_ui::slide_new(0.0); // drag_x
            pl.secondary_slide = kui_ui::slide_new(0.0); // drag_y
        }
    }

    // Collect clicks
    var req_cols: i64 = -1;
    var li: i64 = 0;
    while li < 3 {
        if ui.was_clicked(kui_ui::eid_index(dens_base, li)) {
            req_cols = level_for(li);
        }
        li += 1;
    }

    var clicked_tile: i64 = -1;
    var clicked_strip: i64 = -1;
    var pi: i64 = 0;
    while pi < count {
        if ui.was_clicked(kui_ui::eid_index(tile_base, pi)) { clicked_tile = pi; }
        if ui.was_clicked(kui_ui::eid_index(strip_base, pi)) { clicked_strip = pi; }
        pi += 1;
    }

    let clicked_back = ui.was_clicked(back_eid);
    let clicked_fav = ui.was_clicked(fav_eid);
    let clicked_prev = ui.was_clicked(prev_eid);
    let clicked_next = ui.was_clicked(next_eid);

    // Ctrl+wheel density zoom when viewer closed
    if active < 0 {
        let cw = ctrl_wheel_dy(ui);
        if abs(cw) > 0.01 {
            let rf .= ui.state_of(reflow_eid);
            rf.float_val += cw;
            if abs(rf.float_val) >= 34.0 {
                let cur_li = level_index(columns);
                let next_li = if rf.float_val > 0.0 { min(2, cur_li + 1) } else { max(0, cur_li - 1) };
                req_cols = level_for(next_li);
                rf.float_val = 0.0;
            }
        }
    }

    var req_open: i64 = clicked_tile;
    var req_close = false;
    var req_show: i64 = clicked_strip;
    var req_toggle_fav = clicked_fav;
    var pending_focus_eid: u64 = 0;

    if active >= 0 && !closing {
        // Viewer keyboard navigation (native K key names!)
        if clicked_back || ui.key_pressed_named("Escape") {
            req_close = true;
        } else if clicked_prev || ui.key_pressed_named("Left") {
            if active > 0 { req_show = active - 1; }
        } else if clicked_next || ui.key_pressed_named("Right") {
            if active + 1 < count { req_show = active + 1; }
        } else if ui.key_pressed_named("Home") {
            req_show = 0;
        } else if ui.key_pressed_named("End") {
            req_show = count - 1;
        } else if ui.key_pressed_named("Tab") {
            // Focus trap inside viewer dialog
            var ring: u64[>..] = [];
            ring.push(back_eid);
            ring.push(fav_eid);
            if !compact && active > 0 { ring.push(prev_eid); }
            if !compact && active + 1 < count { ring.push(next_eid); }
            ring.push(strip_eid);
            var cur_p: i64 = -1;
            var ri: i64 = 0;
            while ri < ring.len {
                if ui.is_focused(ring[ri]) { cur_p = ri; break; }
                ri += 1;
            }
            let next_p = if cur_p < 0 { 0 } else { (cur_p + 1) % ring.len };
            pending_focus_eid = ring[next_p];
        }

        // Viewer swipe & pull-to-dismiss + filmstrip drag scrub
        let swipe_b = ui.bounds_of(swipe_eid);
        let strip_b = ui.bounds_of(strip_eid);
        let st_mx, _, st_hit = mouse_down_pos_in(ui, strip_b);
        let sw_mx, sw_my, sw_hit = mouse_down_pos_in(ui, swipe_b);
        let pl .= ui.state_of(pull_eid);
        if pl.int_val == 0 {
            if st_hit {
                pl.int_val = 2; // Strip
                pl.float_val = st_mx;
                pl.float_val2 = active;
            } else if sw_hit {
                pl.int_val = 1; // Viewer
                pl.float_val = sw_mx;
                pl.float_val2 = sw_my;
            }
        }
        if pl.int_val == 1 {
            var released = !ui.mouse_down_left;
            var ei: i64 = 0;
            while ei < ui.events.len {
                let uev = ui.events[ei];
                if uev.kind == kui_ui::UiEventKind.MouseMove {
                    let dx = uev.x - pl.float_val;
                    let dy = max(0.0, uev.y - pl.float_val2);
                    pl.primary_slide.reset(dx);
                    pl.secondary_slide.reset(dy);
                } else if uev.kind == kui_ui::UiEventKind.MouseUp {
                    released = true;
                }
                ei += 1;
            }
            if released {
                let dx, _ = pl.primary_slide.value(rm);
                let dy, _ = pl.secondary_slide.value(rm);
                pl.int_val = 0;
                if dy > 85.0 {
                    req_close = true;
                    pl.primary_slide.reset(0.0);
                    pl.secondary_slide.reset(0.0);
                } else if abs(dx) > 44.0 && abs(dx) >= abs(dy) {
                    if dx < 0.0 && active + 1 < count {
                        req_show = active + 1;
                    } else if dx > 0.0 && active > 0 {
                        req_show = active - 1;
                    }
                    pl.primary_slide.reset(0.0);
                    pl.secondary_slide.reset(0.0);
                } else {
                    pl.primary_slide.duration(0.0, 0.28, rm);
                    pl.secondary_slide.duration(0.0, 0.28, rm);
                }
            }
        } else if pl.int_val == 2 {
            var released = !ui.mouse_down_left;
            let strip_pitch: f32 = if compact { 20.0 } else { 25.0 };
            var ei: i64 = 0;
            while ei < ui.events.len {
                let uev = ui.events[ei];
                if uev.kind == kui_ui::UiEventKind.MouseMove {
                    let dx = uev.x - pl.float_val;
                    let target_f = pl.float_val2 - dx / strip_pitch;
                    let target_i = kui_ui::clampf(round(target_f), 0.0, count - 1) as i64;
                    if target_i != active { req_show = target_i; }
                } else if uev.kind == kui_ui::UiEventKind.MouseUp {
                    released = true;
                }
                ei += 1;
            }
            if released { pl.int_val = 0; }
        }
    } else if active < 0 {
        // Grid keyboard navigation
        var grid_focused_idx: i64 = -1;
        pi = 0;
        while pi < count {
            if ui.is_focused(kui_ui::eid_index(tile_base, pi)) {
                grid_focused_idx = pi;
                break;
            }
            pi += 1;
        }
        if grid_focused_idx >= 0 {
            focused_cell = grid_focused_idx;
            var next_f: i64 = -1;
            if ui.key_pressed_named("Left") { next_f = max(0, grid_focused_idx - 1); }
            else if ui.key_pressed_named("Right") { next_f = min(count - 1, grid_focused_idx + 1); }
            else if ui.key_pressed_named("Up") { next_f = max(0, grid_focused_idx - columns); }
            else if ui.key_pressed_named("Down") { next_f = min(count - 1, grid_focused_idx + columns); }
            else if ui.key_pressed_named("PageUp") { next_f = max(0, grid_focused_idx - 3 * columns); }
            else if ui.key_pressed_named("PageDown") { next_f = min(count - 1, grid_focused_idx + 3 * columns); }
            else if ui.key_pressed_named("Home") { next_f = 0; }
            else if ui.key_pressed_named("End") { next_f = count - 1; }
            else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
                req_open = grid_focused_idx;
            } else if ui.key_pressed_named("+") || ui.key_pressed_named("=") {
                let ci = level_index(columns);
                req_cols = level_for(min(2, ci + 1));
            } else if ui.key_pressed_named("-") {
                let ci = level_index(columns);
                req_cols = level_for(max(0, ci - 1));
            }
            if next_f >= 0 && next_f != grid_focused_idx {
                focused_cell = next_f;
                pending_focus_eid = kui_ui::eid_index(tile_base, next_f);
                // Keep focused cell scrolled into view
                let _, cy, cside = cell_rect(panel_w, columns, next_f);
                let sst .= ui.state_of(scroll_eid);
                let grid_h = max(1.0, panel_h - HEADER_H);
                if cy < sst.scroll_y {
                    sst.scroll_y = cy;
                } else if cy + cside > sst.scroll_y + grid_h {
                    sst.scroll_y = cy + cside - grid_h;
                }
            }
        }
    }

    // Apply transitions
    var viewer_t: f32 = 0.0;
    var page_t: f32 = 1.0;
    var heart_pop: f32 = 1.0;
    var density_t: f32 = 1.0;
    var drag_x: f32 = 0.0;
    var drag_y: f32 = 0.0;
    var needs_raf = false;

    if req_cols > 0 && req_cols != columns {
        let rf .= ui.state_of(reflow_eid);
        rf.int_val = columns;
        rf.primary_slide.reset(0.0);
        rf.primary_slide.duration(1.0, 0.33, rm);
        prev_columns = columns;
        columns = req_cols;
        let r .= ui.state_of(sid);
        r.int_val = columns;
    }

    var a2_prev_set = false;
    var a2_prev_val: i64 = -1;
    var a2_dir_val: f32 = 0.0;
    var a2_clear_prev = false;
    {
        let r .= ui.state_of(sid);

        if req_open >= 0 && req_open < count && (active < 0 || closing) {
            r.float_val = req_open;
            r.bool_val = false;
            active = req_open;
            closing = false;
            focused_cell = req_open;
            a2_prev_set = true;
            a2_prev_val = -1;
            a2_dir_val = 0.0;
            r.primary_slide.duration(1.0, if rm { 0.15 } else { 0.36 }, false);
            if rm { r.primary_slide.reset(1.0); }
            r.secondary_slide.reset(1.0);
            pending_focus_eid = back_eid;
        } else if req_close && active >= 0 && !closing {
            r.bool_val = true;
            closing = true;
            focused_cell = active;
            if rm {
                r.primary_slide.reset(0.0);
                r.float_val = -1.0;
                r.bool_val = false;
                active = -1;
                closing = false;
            } else {
                r.primary_slide.duration(0.0, 0.30, false);
            }
            pending_focus_eid = kui_ui::eid_index(tile_base, focused_cell);
        } else if req_show >= 0 && req_show < count && active >= 0 && !closing && req_show != active {
            a2_prev_set = true;
            a2_prev_val = active;
            a2_dir_val = if req_show > active { 1.0 } else { -1.0 };
            r.float_val = req_show;
            active = req_show;
            focused_cell = req_show;
            r.secondary_slide.reset(0.0);
            r.secondary_slide.duration(1.0, if rm { 0.15 } else { 0.30 }, rm);
        }

        if req_toggle_fav && active >= 0 && !closing {
            let mask_i = r.float_val2 as i64;
            let bit = bit_for(active);
            if (mask_i & bit) != 0 {
                r.float_val2 = mask_i - bit;
            } else {
                r.float_val2 = mask_i + bit;
                r.hover_slide.reset(0.0);
                r.hover_slide.duration(1.0, 0.28, rm);
            }
        }

        let vt, va = r.primary_slide.value(rm);
        viewer_t = kui_ui::clamp01(vt);
        if r.bool_val && viewer_t <= 0.001 {
            r.float_val = -1.0;
            r.bool_val = false;
            active = -1;
            closing = false;
        }
        let pt, pa = r.secondary_slide.value(rm);
        page_t = kui_ui::clamp01(pt);
        if page_t >= 0.999 {
            a2_clear_prev = true;
        }
        let ht, ha = r.hover_slide.value(rm);
        heart_pop = kui_ui::clamp01(ht);

        columns = r.int_val;
        active = r.float_val as i64;
        fav_mask = r.float_val2 as i64;
        if va || pa || ha { needs_raf = true; }
    }
    {
        let a2 .= ui.state_of(anim2_eid);
        if a2_prev_set {
            a2.int_val = a2_prev_val;
            a2.float_val = a2_dir_val;
        }
        if a2_clear_prev {
            a2.int_val = -1;
        }
        a2.float_val2 = focused_cell;
        prev_active = a2.int_val;
        page_dir = a2.float_val;
    }

    {
        let rf .= ui.state_of(reflow_eid);
        let dt, da = rf.primary_slide.value(rm);
        density_t = kui_ui::clamp01(dt);
        if da { needs_raf = true; }
    }
    {
        let pl .= ui.state_of(pull_eid);
        let dx, dxa = pl.primary_slide.value(rm);
        let dy, dya = pl.secondary_slide.value(rm);
        drag_x = if rm { 0.0 } else { dx };
        drag_y = if rm { 0.0 } else { max(0.0, dy) };
        if dxa || dya { needs_raf = true; }
    }

    if pending_focus_eid != 0 {
        ui.set_focus(pending_focus_eid, true);
    }
    if needs_raf {
        ui.request_animation_frame();
    }

    st.columns = columns;
    st.active = active;
    st.focused = focused_cell;

    var fav_count: i64 = 0;
    var fi: i64 = 0;
    while fi < count {
        if (fav_mask & bit_for(fi)) != 0 { fav_count += 1; }
        fi += 1;
    }

    // Header
    var cnt_buf: u8[>..] = [];
    format(cnt_buf, count, " ", kui::tr(ui, "photos", "张照片"));
    var meta_row = kui_ui::div(ui)
        .flex()
        .items_center()
        .gap(6.0)
        .child(kui_ui::div(ui).text_size(12.0).text_color(p.secondary).child(kui_ui::text_el(ui, cnt_buf)));
    if fav_count > 0 {
        var fbuf: u8[>..] = [];
        format(fbuf, fav_count);
        meta_row = meta_row.child(
            kui_ui::div(ui)
                .flex()
                .items_center()
                .gap(4.0)
                .pl(4.0)
                .child(render_heart_icon(ui, 16.0, p.secondary, true))
                .child(kui_ui::div(ui).text_size(12.0).text_color(p.secondary).child(kui_ui::text_el(ui, fbuf))),
        );
    }

    var density_pill = kui_ui::div(ui)
        .flex_none()
        .p(3.0)
        .gap(2.0)
        .rounded_full()
        .bg(p.hover)
        .flex()
        .items_center();

    var dli: i64 = 0;
    while dli < 3 {
        let n = level_for(dli);
        let is_act = columns == n;
        let deid = kui_ui::eid_index(dens_base, dli);
        var dlbl: u8[>..] = [];
        format(dlbl, n, " ", kui::tr(ui, "photos per row", "张/行"));
        density_pill = density_pill.child(
            kui_ui::div(ui)
                .id_u64(deid)
                .role(kgpui::Role.Button)
                .aria_label(dlbl)
                .aria_toggled(if is_act { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .focus_ring(p.focus)
                .w(if compact { 30.0 } else { 38.0 })
                .h(30.0)
                .rounded_full()
                .bg(if is_act || ui.is_hovered(deid) { p.panel } else { kgpui::transparent_black() })
                .flex()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(render_mosaic_icon(ui, n, if is_act { p.ink } else { p.secondary })),
        );
        dli += 1;
    }

    let album_title = if st.title.len > 0 { st.title } else { kui::tr(ui, "Light and distance", "光与远方") };
    let header = kui_ui::div(ui)
        .w(panel_w)
        .h(HEADER_H)
        .px_pad(if compact { 10.0 } else { 12.0 })
        .flex()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex()
                .flex_col()
                .gap(2.0)
                .child(
                    kui_ui::div(ui)
                        .text_size(16.0)
                        .font_medium()
                        .text_color(p.ink)
                        .truncate()
                        .child(kui_ui::text_el(ui, album_title)),
                )
                .child(meta_row),
        )
        .child(density_pill);

    // Scrollable grid of ALL tiles with animated density reflow interpolation
    let grid_h = max(1.0, panel_h - HEADER_H);
    let side_cur = max(1.0, (panel_w - GAP * (columns + 1)) / columns);
    let pitch_cur = side_cur + GAP;
    let total_rows = (count + columns - 1) / columns;
    let content_h = max(grid_h, total_rows * pitch_cur + GAP);
    let tile_r = min(6.0, r_surf);

    var tiles_inner = kui_ui::div(ui)
        .relative()
        .w(panel_w)
        .h(content_h);

    var ti: i64 = 0;
    while ti < count {
        let tx_to, ty_to, s_to = cell_rect(panel_w, columns, ti);
        var tx = tx_to;
        var ty = ty_to;
        var side = s_to;
        if density_t < 0.999 && prev_columns != columns && !rm {
            let tx_from, ty_from, s_from = cell_rect(panel_w, prev_columns, ti);
            tx = tx_from + (tx_to - tx_from) * density_t;
            ty = ty_from + (ty_to - ty_from) * density_t;
            side = s_from + (s_to - s_from) * density_t;
        }
        let is_fav = (fav_mask & bit_for(ti)) != 0;
        let teid = kui_ui::eid_index(tile_base, ti);
        let ttl = st_photo_title(st, ui, ti);
        var aria_buf: u8[>..] = [];
        if is_fav {
            format(aria_buf, ttl, kui::tr(ui, ", favorite", "，已收藏"));
        } else {
            format(aria_buf, ttl);
        }
        var cell = kui_ui::div(ui)
            .id_u64(teid)
            .role(kgpui::Role.Button)
            .aria_label(aria_buf)
            .tab_index(if ti == focused_cell { 0 } else { -1 })
            .focus_ring(p.focus)
            .absolute()
            .left(tx)
            .top(ty)
            .size(side)
            .rounded(tile_r)
            .overflow_hidden()
            .cursor_pointer()
            .child(render_photo_scene(ui, st_photo_scene(st, ti), side, side));

        if is_fav {
            cell = cell.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(6.0)
                    .bottom(5.0)
                    .child(render_heart_icon(ui, 14.0, kui_ui::rgb(0xffffff), true)),
            );
        }
        tiles_inner = tiles_inner.child(cell);
        ti += 1;
    }

    var list_aria: u8[>..] = [];
    format(list_aria, album_title, ", ", count, " ", kui::tr(ui, "photos", "张照片"));
    let tiles_scroll = kui_ui::div(ui)
        .id_u64(scroll_eid)
        .role(kgpui::Role.List)
        .aria_label(list_aria)
        .w(panel_w)
        .h(grid_h)
        .overflow_y_scroll()
        .child(tiles_inner);

    var panel = kui_ui::div(ui)
        .relative()
        .w(panel_w)
        .h(panel_h)
        .rounded(r_surf)
        .bg(p.panel)
        .overflow_hidden()
        .flex()
        .flex_col()
        .child(header)
        .child(tiles_scroll);

    // Viewer overlay (shared-element morph, paging, swipe/pull-to-dismiss, centered filmstrip)
    if active >= 0 && active < count {
        let cur_title = st_photo_title(st, ui, active);
        let cur_detail = st_photo_detail(st, ui, active);
        let cur_ratio = st_photo_ratio(st, active);
        let is_fav = (fav_mask & bit_for(active)) != 0;
        var pos_buf: u8[>..] = [];
        if cur_detail.len > 0 {
            format(pos_buf, cur_detail, " · ", active + 1, " / ", count);
        } else {
            format(pos_buf, active + 1, " / ", count);
        }

        let top_bar_h: f32 = if compact { 64.0 } else { 72.0 };
        let strip_h: f32 = if compact { 60.0 } else { 64.0 };
        let side_btn: f32 = if compact { 36.0 } else { 40.0 };
        let room_w = max(1.0, panel_w);
        let room_h = max(1.0, panel_h - top_bar_h - 76.0);
        let fx0, fy0, fw0, fh0 = fit_rect(room_w, room_h, cur_ratio);
        var tgt_x = fx0;
        var tgt_y = top_bar_h + fy0;
        var tgt_w = fw0;
        var tgt_h = fh0;

        // Pull-down scale & offset
        let pull_scale = 1.0 - min(0.24, drag_y / 420.0);
        tgt_x += tgt_w * (1.0 - pull_scale) * 0.5 + drag_x;
        tgt_y += tgt_h * (1.0 - pull_scale) * 0.5 + drag_y * 0.75;
        tgt_w *= pull_scale;
        tgt_h *= pull_scale;
        if !rm {
            tgt_x += panel_w * page_dir * (1.0 - page_t);
        }

        // Origin tile rect for shared-element morph
        let ox_raw, oy_raw, os_raw = cell_rect(panel_w, columns, active);
        let scroll_off_y = ui.state_of(scroll_eid).scroll_y;
        let orig_x = ox_raw;
        let orig_y = HEADER_H + oy_raw - scroll_off_y;

        let bx = if rm { tgt_x } else { orig_x + (tgt_x - orig_x) * viewer_t };
        let by = if rm { tgt_y } else { orig_y + (tgt_y - orig_y) * viewer_t };
        let bw = if rm { tgt_w } else { os_raw + (tgt_w - os_raw) * viewer_t };
        let bh = if rm { tgt_h } else { os_raw + (tgt_h - os_raw) * viewer_t };

        let dim = if rm { viewer_t } else { viewer_t * (1.0 - min(0.65, drag_y / 300.0)) };

        var viewer = kui_ui::div(ui)
            .overlay()
            .role(kgpui::Role.Dialog)
            .aria_label(kui::tr(ui, "Photo viewer", "照片查看器"))
            .absolute()
            .inset_0()
            .rounded(r_surf)
            .bg(p.panel.opacity(dim))
            .overflow_hidden();

        // Outgoing photo during paging transition
        if prev_active >= 0 && prev_active < count && page_t < 0.999 {
            let pfx, pfy, pfw, pfh = fit_rect(room_w, room_h, st_photo_ratio(st, prev_active));
            let old_x = if rm { pfx } else { pfx - panel_w * page_dir * page_t };
            let old_op = if rm { 1.0 - page_t } else { 1.0 };
            viewer = viewer.child(
                kui_ui::div(ui)
                    .absolute().left(old_x).top(top_bar_h + pfy).w(pfw).h(pfh)
                    .rounded(r_surf).overflow_hidden().opacity(old_op)
                    .child(render_photo_scene(ui, st_photo_scene(st, prev_active), pfw, pfh))
            );
        }

        // Main active photo
        viewer = viewer.child(
            kui_ui::div(ui)
                .absolute().left(bx).top(by).w(max(1.0, bw)).h(max(1.0, bh))
                .rounded(r_surf).overflow_hidden()
                .opacity(if rm { viewer_t * page_t } else { 1.0 })
                .child(render_photo_scene(ui, st_photo_scene(st, active), max(1.0, bw), max(1.0, bh)))
        );

        // Swipe / pull gesture zone
        viewer = viewer.child(
            kui_ui::div(ui)
                .id_u64(swipe_eid)
                .absolute().left(0.0).right(0.0).top(top_bar_h).h(room_h)
        );

        // Top bar (back, title/status, favorite)
        let back_btn = kui_ui::div(ui)
            .id_u64(back_eid)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, "Back to all photos", "返回所有照片"))
            .tab_index(0)
            .focus_ring(p.focus)
            .size(side_btn)
            .rounded_full()
            .border_1()
            .border_color(p.line)
            .bg(if ui.is_hovered(back_eid) { p.hover } else { p.panel })
            .flex().items_center().justify_center().flex_none().cursor_pointer()
            .child(render_dir_icon(ui, true, true, p.ink));

        let fav_btn = kui_ui::div(ui)
            .id_u64(fav_eid)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, "Favorite", "收藏"))
            .aria_toggled(if is_fav { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .focus_ring(p.focus)
            .size(side_btn)
            .rounded_full()
            .border_1()
            .border_color(p.line)
            .bg(if ui.is_hovered(fav_eid) { p.hover } else { p.panel })
            .flex().items_center().justify_center().flex_none().cursor_pointer()
            .child(
                kui_ui::div(ui).opacity(0.7 + 0.3 * heart_pop)
                    .child(render_heart_icon(ui, 16.0, if is_fav { p.danger } else { p.ink }, is_fav))
            );

        viewer = viewer.child(
            kui_ui::div(ui)
                .absolute().top(10.0).left(10.0).right(10.0)
                .flex().items_center().justify_between().gap(8.0)
                .opacity(viewer_t)
                .child(back_btn)
                .child(
                    kui_ui::div(ui)
                        .flex_1().min_w_0().flex().flex_col().items_center()
                        .child(kui_ui::div(ui).w_full().truncate().text_size(14.0).text_color(p.ink).child(kui_ui::text_el(ui, cur_title)))
                        .child(
                            kui_ui::div(ui).role(kgpui::Role.Status).w_full().truncate().text_size(12.0).text_color(p.secondary)
                                .child(kui_ui::text_el(ui, pos_buf))
                        )
                )
                .child(fav_btn)
        );

        // Prev / Next buttons hidden in compact mode
        if !compact {
            let prev_en = active > 0;
            let next_en = active + 1 < count;
            viewer = viewer
                .child(
                    kui_ui::div(ui)
                        .id_u64(prev_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Previous photo", "上一张照片"))
                        .tab_index(if prev_en { 0 } else { -1 })
                        .focus_ring(p.focus)
                        .absolute().left(12.0).top(top_bar_h + (room_h - side_btn) * 0.5)
                        .size(side_btn).rounded_full().border_1().border_color(p.line)
                        .bg(p.panel.opacity(0.86))
                        .opacity(if prev_en { viewer_t } else { viewer_t * 0.28 })
                        .flex().items_center().justify_center()
                        .cursor_pointer()
                        .child(render_dir_icon(ui, true, false, p.ink))
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(next_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Next photo", "下一张照片"))
                        .tab_index(if next_en { 0 } else { -1 })
                        .focus_ring(p.focus)
                        .absolute().right(12.0).top(top_bar_h + (room_h - side_btn) * 0.5)
                        .size(side_btn).rounded_full().border_1().border_color(p.line)
                        .bg(p.panel.opacity(0.86))
                        .opacity(if next_en { viewer_t } else { viewer_t * 0.28 })
                        .flex().items_center().justify_center()
                        .cursor_pointer()
                        .child(render_dir_icon(ui, false, false, p.ink))
                );
        }

        // Centered filmstrip matching Rust geometry
        let thumb_h: f32 = if compact { 36.0 } else { 40.0 };
        let strip_pitch: f32 = if compact { 20.0 } else { 25.0 };
        let collapsed_w = strip_pitch - 3.0;
        let first_s = max(0, active - 12);
        let last_s = min(count, active + 13);
        let strip_page = if rm { 1.0 } else { page_t };

        var from_center: f32 = 0.0;
        var si_c: i64 = first_s;
        while si_c < active {
            let emph: f32 = if prev_active == si_c { 1.0 - strip_page } else { 0.0 };
            let tw = collapsed_w + (thumb_width_for(st_photo_ratio(st, si_c), thumb_h) - collapsed_w) * emph;
            from_center += tw + GAP;
            si_c += 1;
        }
        let active_tw = collapsed_w + (thumb_width_for(st_photo_ratio(st, active), thumb_h) - collapsed_w) * strip_page;
        let travel: f32 = if prev_active >= 0 {
            kui_ui::clampf(strip_pitch * (active - prev_active), -panel_w, panel_w) * (1.0 - strip_page)
        } else {
            0.0
        };

        var strip_val: u8[>..] = [];
        if ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese {
            format(strip_val, cur_title, "，第 ", active + 1, " 张，共 ", count, " 张");
        } else {
            format(strip_val, cur_title, ", ", active + 1, " of ", count);
        }

        var strip_track = kui_ui::div(ui)
            .absolute()
            .top(8.0)
            .left(panel_w * 0.5 - from_center - active_tw * 0.5 + travel)
            .flex_row()
            .gap(GAP);

        var sti: i64 = first_s;
        while sti < last_s {
            let is_cur = sti == active;
            let emph: f32 = if is_cur { strip_page } else if prev_active == sti { 1.0 - strip_page } else { 0.0 };
            let tw = collapsed_w + (thumb_width_for(st_photo_ratio(st, sti), thumb_h) - collapsed_w) * emph;
            let seid = kui_ui::eid_index(strip_base, sti);
            var th_el = kui_ui::div(ui)
                .id_u64(seid)
                .role(kgpui::Role.Button)
                .aria_label(st_photo_title(st, ui, sti))
                .w(tw)
                .h(thumb_h)
                .flex_none()
                .relative()
                .rounded(4.0)
                .overflow_hidden()
                .cursor_pointer()
                .opacity(if is_cur || ui.is_hovered(seid) { 1.0 } else { 0.53 })
                .child(render_photo_scene(ui, st_photo_scene(st, sti), tw, thumb_h));
            if is_cur {
                th_el = th_el.child(
                    kui_ui::div(ui).absolute().inset_0().rounded(4.0).border_1().border_color(p.bright)
                );
            }
            strip_track = strip_track.child(th_el);
            sti += 1;
        }

        let strip_slider = kui_ui::div(ui)
            .id_u64(strip_eid)
            .role(kgpui::Role.Slider)
            .aria_label(kui::tr(ui, "Photos", "照片胶片条"))
            .aria_value(strip_val)
            .aria_numeric_value(active + 1)
            .aria_min_numeric_value(1.0)
            .aria_max_numeric_value(count)
            .aria_numeric_value_step(1.0)
            .tab_index(0)
            .focus_ring(p.focus)
            .absolute().bottom(0.0).left(0.0).w_full().h(strip_h)
            .overflow_hidden()
            .opacity(viewer_t)
            .child(strip_track);

        viewer = viewer.child(strip_slider);
        panel = panel.child(viewer);
    }

    var wrap_col = kui_ui::div(ui)
        .w(panel_w)
        .flex()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(panel);

    if st.show_hint {
        let hint_text = if active >= 0 {
            kui::tr(ui, "Swipe or scrub the filmstrip between photos. Drag down to return.", "滑动照片或拖动胶片条切换，下拉即可返回。")
        } else {
            kui::tr(ui, "Pinch, or hold Control and scroll, to zoom. Tap a photo to open it.", "捏合或按住 Control 滚动以缩放，点按照片查看。")
        };
        wrap_col = wrap_col.child(
            kui_ui::div(ui).text_size(13.0).text_color(p.secondary).text_center().child(kui_ui::text_el(ui, hint_text))
        );
    }

    kui_ui::div(ui)
        .w_full()
        .px_pad(16.0).py_pad(20.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex()
        .justify_center()
        .child(wrap_col)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    var st = new("kui-photo-grid-demo");
    render(st, ui)
}
