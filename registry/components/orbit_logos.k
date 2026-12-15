// OrbitLogos — Two counter-rotating concentric orbits with smooth hover deceleration,
// angular parking, category filter pill glide, shared-surface morphing detail card,
// keyboard navigation, and async connection tickets.
// Source-to-source pure-K port of KUI `components/orbit_logos.rs` and `extra_story/orbit_logos.rs`.

namespace kui_orbit_logos;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;

let LOGO_COUNT: i64 = 14;
let INNER_COUNT: i64 = 5;
let OUTER_COUNT: i64 = 9;
let PERIOD_INNER: f32 = 64.0;
let PERIOD_OUTER: f32 = -88.0;
let SIDE_BY_SIDE: f32 = 760.0;
let PANEL_WIDTH: f32 = 320.0;
let STAGE_MAX: f32 = 460.0;

enum ConnectionState {
    Disconnected,
    Pending,
    Connected,
    Failed,
}

struct OrbitLogo {
    id: const u8[:] = "",
    name: const u8[:] = "",
    cat_idx: i64 = 0,
    description: const u8[:] = "",
    connected: bool = false,
    docs: const u8[:] = "",
    mark_idx: i64 = 0,
}

struct State {
    id_str: const u8[:] = "kui-orbit-logos",
    label: const u8[:] = "Integrations",
    selected: i64 = -1,
    active: i64 = 0,
    filter: i64 = -1,
    paused: bool = false,
    speed: f32 = 1.0,
    host_connections: bool = false,
    logos: OrbitLogo[>..] = [],
}

fn new(id: const u8[:] = "kui-orbit-logos") -> State {
    State {
        id_str: id,
        label: "Integrations",
        selected: -1,
        active: 0,
        filter: -1,
        paused: false,
        speed: 1.0,
        host_connections: false,
        logos: [],
    }
}

fn bit_for(idx: i64) -> i64 {
    if idx < 0 || idx >= 60 { return 0; }
    1 << idx
}

// Exact port of Rust nearest_turn(current, target)
fn nearest_turn(current: f32, target: f32) -> f32 {
    let pi: f32 = 3.14159265;
    let tau: f32 = 6.2831853;
    var diff = target - current + pi;
    diff = diff - floor(diff / tau) * tau;
    current + diff - pi
}

fn cat_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "All", "全部"); }
    if idx == 1 { return kui::tr(ui, "Payments", "支付"); }
    if idx == 2 { return kui::tr(ui, "Dev", "开发"); }
    if idx == 3 { return kui::tr(ui, "Comms", "沟通"); }
    if idx == 4 { return kui::tr(ui, "Design", "设计"); }
    kui::tr(ui, "Storage", "存储")
}

fn logo_name(idx: i64) -> const u8[:] {
    if idx == 0 { return "Stripe"; }
    if idx == 1 { return "GitHub"; }
    if idx == 2 { return "Slack"; }
    if idx == 3 { return "Figma"; }
    if idx == 4 { return "Google Drive"; }
    if idx == 5 { return "Linear"; }
    if idx == 6 { return "Shopify"; }
    if idx == 7 { return "Discord"; }
    if idx == 8 { return "Vercel"; }
    if idx == 9 { return "Dropbox"; }
    if idx == 10 { return "Framer"; }
    if idx == 11 { return "Cloudflare"; }
    if idx == 12 { return "Loom"; }
    "Supabase"
}

fn logo_cat(idx: i64) -> i64 {
    if idx == 0 || idx == 6 { return 0; } // Payments
    if idx == 1 || idx == 5 || idx == 8 || idx == 11 { return 1; } // Dev
    if idx == 2 || idx == 7 || idx == 12 { return 2; } // Comms
    if idx == 3 || idx == 10 { return 3; } // Design
    4 // Storage
}

fn logo_desc(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Starts trials and bills usage from your plans", "启动试用并按套餐用量计费"); }
    if idx == 1 { return kui::tr(ui, "Syncs your issues and links pull requests", "同步议题与拉取请求"); }
    if idx == 2 { return kui::tr(ui, "Posts deploy alerts to your channels", "将部署提醒发送到你的频道"); }
    if idx == 3 { return kui::tr(ui, "Brings design files into your workspace", "将设计文件带入工作区"); }
    if idx == 4 { return kui::tr(ui, "Keeps shared documents in sync", "保持共享文档同步"); }
    if idx == 5 { return kui::tr(ui, "Turns requests into tracked issues", "将请求转为可跟踪的议题"); }
    if idx == 6 { return kui::tr(ui, "Syncs products and orders from your store", "同步商店的商品与订单"); }
    if idx == 7 { return kui::tr(ui, "Notifies your community about releases", "向社区推送发布通知"); }
    if idx == 8 { return kui::tr(ui, "Comments preview links on builds", "在构建中附上预览链接"); }
    if idx == 9 { return kui::tr(ui, "Shares exported files with your team", "与团队共享导出的文件"); }
    if idx == 10 { return kui::tr(ui, "Connects your published sites", "连接已发布的网站"); }
    if idx == 11 { return kui::tr(ui, "Tracks deployments and domain changes", "跟踪部署与域名变更"); }
    if idx == 12 { return kui::tr(ui, "Attaches video walkthroughs to updates", "给进度更新附上视频讲解"); }
    kui::tr(ui, "Connects your database and storage", "连接数据库与对象存储")
}

fn st_count(st: const State&) -> i64 {
    if st.logos.len > 0 { return st.logos.len; }
    LOGO_COUNT
}

fn st_inner_count(count: i64) -> i64 {
    max(1, (count * 5 + 13) / 14)
}

fn st_logo_name(st: const State&, idx: i64) -> const u8[:] {
    if st.logos.len > 0 && idx >= 0 && idx < st.logos.len { return st.logos[idx].name; }
    logo_name(idx)
}

fn st_logo_cat(st: const State&, idx: i64) -> i64 {
    if st.logos.len > 0 && idx >= 0 && idx < st.logos.len { return st.logos[idx].cat_idx; }
    logo_cat(idx)
}

fn st_logo_desc(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if st.logos.len > 0 && idx >= 0 && idx < st.logos.len { return st.logos[idx].description; }
    logo_desc(ui, idx)
}

fn st_logo_mark(st: const State&, idx: i64) -> i64 {
    if st.logos.len > 0 && idx >= 0 && idx < st.logos.len { return st.logos[idx].mark_idx; }
    idx
}

fn render_logo_mark(ui: kui_ui::Ui&, idx: i64, sz: f32, p: kui::Paint) -> kui_ui::El {
    let k = idx % 14;
    if k == 0 { return kui::brand_mark_el(ui, kui::BrandMark.Stripe, sz, kui_ui::rgb(0x635bff)); }
    if k == 1 { return kui::brand_mark_el(ui, kui::BrandMark.GitHub, sz, p.ink); }
    if k == 2 { return kui::brand_mark_el(ui, kui::BrandMark.Slack, sz, kui_ui::rgb(0xe01e5a)); }
    if k == 3 { return kui::brand_mark_el(ui, kui::BrandMark.Figma, sz, kui_ui::rgb(0xa259ff)); }
    if k == 4 { return kui::brand_mark_el(ui, kui::BrandMark.Drive, sz, kui_ui::rgb(0x0f9d58)); }
    if k == 5 { return kui::brand_mark_el(ui, kui::BrandMark.Linear, sz, kui_ui::rgb(0x5e6ad2)); }
    if k == 6 {
        let frag: const u8[:] = "<path d=\"M16.8 6.4c-.1-.5-.5-.8-1-.8h-1.1c-.4-1.6-1.5-2.6-2.8-2.6-1.3 0-2.4 1-2.8 2.6H8c-.5 0-.9.3-1 .8L5.4 19c-.1.7.4 1.3 1.1 1.3h11c.7 0 1.2-.6 1.1-1.3l-1.8-12.6zM11.9 4.6c.6 0 1.1.5 1.3 1h-2.6c.2-.5.7-1 1.3-1z\" fill=\"currentColor\"/>";
        return kui_ui::svg_el(ui, frag, sz, 24.0, kui_ui::rgb(0x95bf47));
    }
    if k == 7 {
        let frag: const u8[:] = "<path d=\"M18.9 5.3a15.3 15.3 0 0 0-3.8-1.2l-.5 1a14 14 0 0 0-5.2 0l-.5-1a15.3 15.3 0 0 0-3.8 1.2C2.7 8.9 2 12.4 2.3 15.8a15.5 15.5 0 0 0 4.7 2.4l1-1.6a10 10 0 0 1-1.6-.8l.4-.3a11 11 0 0 0 10.4 0l.4.3c-.5.3-1 .6-1.6.8l1 1.6a15.5 15.5 0 0 0 4.7-2.4c.4-4-.7-7.4-2.8-10.5zM9 13.7c-.9 0-1.6-.8-1.6-1.8S8.1 10 9 10s1.7.8 1.6 1.9c0 1-.7 1.8-1.6 1.8zm6 0c-.9 0-1.6-.8-1.6-1.8S14.1 10 15 10s1.7.8 1.6 1.9c0 1-.7 1.8-1.6 1.8z\" fill=\"currentColor\"/>";
        return kui_ui::svg_el(ui, frag, sz, 24.0, kui_ui::rgb(0x5865f2));
    }
    if k == 8 { return kui::brand_mark_el(ui, kui::BrandMark.Vercel, sz, p.ink); }
    if k == 9 {
        let frag: const u8[:] = "<path d=\"M7.5 4 2 7.5 7.5 11 12 7.5 7.5 4zm9 0L12 7.5 16.5 11 22 7.5 16.5 4zM2 14.5 7.5 18l4.5-3.5L7.5 11 2 14.5zm14.5-3.5L12 14.5 16.5 18 22 14.5 16.5 11zm-9 8.2L12 22l4.5-2.8L12 16.4l-4.5 2.8z\" fill=\"currentColor\"/>";
        return kui_ui::svg_el(ui, frag, sz, 24.0, kui_ui::rgb(0x0061ff));
    }
    if k == 10 {
        let frag: const u8[:] = "<path d=\"M5 3h14v6h-7L5 3zm0 6h7l7 6H5V9zm0 6h7v6l-7-6z\" fill=\"currentColor\"/>";
        return kui_ui::svg_el(ui, frag, sz, 24.0, p.ink);
    }
    if k == 11 {
        let frag: const u8[:] = "<path d=\"M17.5 17.5H6.8a3.8 3.8 0 0 1-.4-7.6A5.2 5.2 0 0 1 16.3 9a3.5 3.5 0 0 1 1.2 8.5z\" fill=\"currentColor\"/>";
        return kui_ui::svg_el(ui, frag, sz, 24.0, kui_ui::rgb(0xf38020));
    }
    if k == 12 {
        let frag: const u8[:] = "<path d=\"M12 3v5m0 8v5M3 12h5m8 0h5M5.6 5.6l3.5 3.5m5.8 5.8 3.5 3.5m0-12.8-3.5 3.5m-5.8 5.8-3.5 3.5\" stroke=\"currentColor\" stroke-width=\"2.2\" stroke-linecap=\"round\"/><circle cx=\"12\" cy=\"12\" r=\"2.4\" fill=\"currentColor\"/>";
        return kui_ui::svg_el(ui, frag, sz, 24.0, kui_ui::rgb(0x625df5));
    }
    kui::brand_mark_el(ui, kui::BrandMark.Supabase, sz, kui_ui::rgb(0x3ecf8e))
}

fn slot_ring_n(idx: i64, count: i64) -> i64 {
    if idx < st_inner_count(count) { 0 } else { 1 }
}

fn slot_ring(idx: i64) -> i64 {
    slot_ring_n(idx, LOGO_COUNT)
}

fn slot_base_angle_n(idx: i64, count: i64) -> f32 {
    let tau: f32 = 6.2831853;
    let inner = st_inner_count(count);
    let outer = max(1, count - inner);
    if idx < inner {
        return -0.36 + tau * idx / inner;
    }
    -0.40 + tau * (idx - inner) / outer
}

fn slot_base_angle(idx: i64) -> f32 {
    slot_base_angle_n(idx, LOGO_COUNT)
}

// Compute parking offset targets for ring 0 and ring 1 matching Rust OrbitLogos::park
fn park_offsets(
    st: const State&,
    selected: i64,
    filter: i64,
    wide: bool,
    phase0: f32,
    phase1: f32,
    cur_off0: f32,
    cur_off1: f32,
) -> f32, bool, f32, bool {
    let count = st_count(st);
    let inner = st_inner_count(count);
    let pi: f32 = 3.14159265;
    let dir: f32 = if wide { 0.0 } else { pi * 0.5 };

    var tgt0 = cur_off0;
    var set0 = false;
    var tgt1 = cur_off1;
    var set1 = false;

    // Ring 0
    if selected >= 0 && slot_ring_n(selected, count) == 1 {
        // Outer logo selected: park inner logos half a step off the connector line!
        let half_step = pi / inner;
        let first_a = slot_base_angle_n(0, count) + phase0;
        let sl = round((dir - first_a - cur_off0 - half_step) / (2.0 * half_step));
        let raw = dir - first_a - half_step - sl * 2.0 * half_step;
        tgt0 = nearest_turn(cur_off0, raw);
        set0 = true;
    } else {
        var choice0: i64 = -1;
        if selected >= 0 && slot_ring_n(selected, count) == 0 {
            choice0 = selected;
        } else if filter >= 0 {
            var k: i64 = 0;
            while k < inner {
                if st_logo_cat(st, k) == filter { choice0 = k; break; }
                k += 1;
            }
        }
        if choice0 >= 0 {
            let raw = dir - slot_base_angle_n(choice0, count) - phase0;
            tgt0 = nearest_turn(cur_off0, raw);
            set0 = true;
        }
    }

    // Ring 1
    var choice1: i64 = -1;
    if selected >= 0 && slot_ring_n(selected, count) == 1 {
        choice1 = selected;
    } else if filter >= 0 {
        var k: i64 = inner;
        while k < count {
            if st_logo_cat(st, k) == filter { choice1 = k; break; }
            k += 1;
        }
    }
    if choice1 >= 0 {
        let raw = dir - slot_base_angle_n(choice1, count) - phase1;
        tgt1 = nearest_turn(cur_off1, raw);
        set1 = true;
    }

    return tgt0, set0, tgt1, set1;
}

fn left_arrow_icon(ui: kui_ui::Ui&, sz: f32, col: kgpui::Hsla) -> kui_ui::El {
    let frag: const u8[:] = "<path d=\"M19 12H5m0 0 6-6m-6 6 6 6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.7\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>";
    kui_ui::svg_el(ui, frag, sz, 24.0, col)
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let count = st_count(st);

    let sid = kui_ui::eid_hash(st.id_str);
    let stage_eid = kui_ui::eid_child(sid, "stage");
    let panel_eid = kui_ui::eid_child(sid, "panel");
    let prev_eid = kui_ui::eid_child(sid, "prev");
    let next_eid = kui_ui::eid_child(sid, "next");
    let close_eid = kui_ui::eid_child(sid, "close");
    let connect_eid = kui_ui::eid_child(sid, "connect");
    let docs_eid = kui_ui::eid_child(sid, "docs");
    let conn_sid = kui_ui::eid_child(sid, "conn");
    let pend_sid = kui_ui::eid_child(sid, "pend");
    let off_sid = kui_ui::eid_child(sid, "offs");
    let anim2_sid = kui_ui::eid_child(sid, "anim2");
    let fpill_sid = kui_ui::eid_child(sid, "fpill");
    let cat_base = kui_ui::eid_child(sid, "cat");
    let logo_base = kui_ui::eid_child(sid, "logo");

    let avail_w = min(920.0, max(240.0, ui.viewport_w - 32.0));
    let wide = avail_w >= SIDE_BY_SIDE;
    let side = kui_ui::clampf(if wide { avail_w - PANEL_WIDTH - 16.0 } else { avail_w }, 220.0, STAGE_MAX);
    let panel_w: f32 = if wide { PANEL_WIDTH } else { side };
    let chip_sz = kui_ui::clampf(round(40.0 + (side - 342.0) * 12.0 / 118.0), 32.0, 52.0);
    let core_sz = kui_ui::clampf(round(60.0 + (side - 342.0) * 18.0 / 118.0), 46.0, 78.0);
    let outer_r = max(0.0, side * 0.5 - chip_sz * 0.5 - 2.0);
    let inner_r = outer_r * 0.57;
    let cx = side * 0.5;
    let cy = side * 0.5;

    var clicked_filter: i64 = -2;
    var fi: i64 = 0;
    while fi < 6 {
        if ui.was_clicked(kui_ui::eid_index(cat_base, fi)) { clicked_filter = fi - 1; }
        fi += 1;
    }

    var clicked_logo: i64 = -1;
    var hovered_logo: i64 = -1;
    var focused_logo: i64 = -1;
    var li: i64 = 0;
    while li < count {
        let leid = kui_ui::eid_index(logo_base, li);
        if ui.was_clicked(leid) { clicked_logo = li; }
        if ui.is_hovered(leid) { hovered_logo = li; }
        if ui.is_focused(leid) { focused_logo = li; }
        li += 1;
    }

    let clicked_prev = ui.was_clicked(prev_eid);
    let clicked_next = ui.was_clicked(next_eid);
    let clicked_close = ui.was_clicked(close_eid);
    let esc_pressed = ui.key_pressed_named("Escape");
    let clicked_connect = ui.was_clicked(connect_eid);
    let stage_hovered = ui.is_hovered(stage_eid) || hovered_logo >= 0;

    var selected: i64 = st.selected;
    var closing_idx: i64 = -1;
    var active_idx: i64 = st.active;
    var filter: i64 = st.filter;
    var conn_mask: i64 = 0;
    var fail_mask: i64 = 0;
    var pending_idx: i64 = -1;
    var phase0: f32 = 0.0;
    var phase1: f32 = 0.0;
    var off0: f32 = 0.0;
    var off1: f32 = 0.0;
    var shell_t: f32 = 0.0;
    var content_t: f32 = 1.0;
    var swap_dir: f32 = 0.0;
    var needs_raf = false;
    var pending_focus_eid: u64 = 0;
    var should_park = false;

    // Initialize retained state
    {
        let r .= ui.state_of(sid);
        if !r.initialized {
            r.initialized = true;
            r.int_val = st.selected;
            r.float_val = st.filter;
            r.scroll_x = 0.0;
            r.scroll_y = 0.0;
            r.float_val2 = kui_ui::now_secs() as f32;
            r.primary_slide = kui_ui::slide_new(if st.selected >= 0 { 1.0 } else { 0.0 }); // shell
            r.secondary_slide = kui_ui::slide_new(1.0); // content
            r.hover_slide = kui_ui::slide_new(if st.paused || st.selected >= 0 || st.filter >= 0 { 0.0 } else { 1.0 }); // rate
        }
        selected = r.int_val;
        filter = r.float_val as i64;
        phase0 = r.scroll_x;
        phase1 = r.scroll_y;
    }
    {
        let a2 .= ui.state_of(anim2_sid);
        if !a2.initialized {
            a2.initialized = true;
            a2.int_val = -1; // closing_idx
            a2.float_val = st.active; // active roving idx
            a2.float_val2 = 0.0; // direction
        }
        closing_idx = a2.int_val;
        active_idx = a2.float_val as i64;
        swap_dir = a2.float_val2;
    }
    {
        let os .= ui.state_of(off_sid);
        if !os.initialized {
            os.initialized = true;
            os.primary_slide = kui_ui::slide_new(0.0);
            os.secondary_slide = kui_ui::slide_new(0.0);
        }
        let o0, _ = os.primary_slide.value(rm);
        let o1, _ = os.secondary_slide.value(rm);
        off0 = o0;
        off1 = o1;
    }

    // Handle filter change
    var next_filter = filter;
    if clicked_filter >= -1 && clicked_filter != filter {
        next_filter = clicked_filter;
        filter = next_filter;
        should_park = true;
        if selected >= 0 && filter >= 0 && st_logo_cat(st, selected) != filter {
            closing_idx = selected;
            selected = -1;
            swap_dir = 0.0;
        }
        // Ensure roving active_idx matches filter
        if count > 0 && filter >= 0 && st_logo_cat(st, active_idx) != filter {
            var k: i64 = 0;
            while k < count {
                if st_logo_cat(st, k) == filter { active_idx = k; break; }
                k += 1;
            }
        }
    }

    // Keyboard navigation on logo chips (Left/Right/Up/Down/Home/End/Return/Space)
    var req_select: i64 = -2; // -2=no change, -1=close, >=0=select
    var req_dir: f32 = 0.0;

    if focused_logo >= 0 {
        active_idx = focused_logo;
        var move_step: i64 = 0;
        var jump_home = false;
        var jump_end = false;
        if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") { move_step = 1; }
        else if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") { move_step = -1; }
        else if ui.key_pressed_named("Home") { jump_home = true; }
        else if ui.key_pressed_named("End") { jump_end = true; }
        else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
            if selected == focused_logo {
                req_select = -1;
            } else if filter < 0 || st_logo_cat(st, focused_logo) == filter {
                req_select = focused_logo;
                req_dir = 0.0;
            }
        }

        if move_step != 0 || jump_home || jump_end {
            var cand = active_idx;
            if jump_home {
                cand = 0;
                var tries: i64 = 0;
                while tries < count && filter >= 0 && st_logo_cat(st, cand) != filter {
                    cand = (cand + 1) % count;
                    tries += 1;
                }
            } else if jump_end {
                cand = count - 1;
                var tries: i64 = 0;
                while tries < count && filter >= 0 && st_logo_cat(st, cand) != filter {
                    cand = (cand - 1 + count) % count;
                    tries += 1;
                }
            } else {
                cand = (active_idx + move_step + count) % count;
                var tries: i64 = 0;
                while tries < count && filter >= 0 && st_logo_cat(st, cand) != filter {
                    cand = (cand + move_step + count) % count;
                    tries += 1;
                }
            }
            active_idx = cand;
            pending_focus_eid = kui_ui::eid_index(logo_base, cand);
            if selected >= 0 && cand != selected {
                req_select = cand;
                req_dir = if move_step < 0 || jump_home { -1.0 } else { 1.0 };
            }
        }
    }

    if (clicked_close || esc_pressed) && selected >= 0 {
        req_select = -1;
        pending_focus_eid = kui_ui::eid_index(logo_base, selected);
        active_idx = selected;
    } else if clicked_logo >= 0 {
        let matches = filter < 0 || st_logo_cat(st, clicked_logo) == filter;
        if matches {
            active_idx = clicked_logo;
            pending_focus_eid = kui_ui::eid_index(logo_base, clicked_logo);
            if selected == clicked_logo {
                req_select = -1;
            } else {
                req_select = clicked_logo;
                req_dir = 0.0;
            }
        }
    } else if selected >= 0 && (clicked_prev || clicked_next) {
        let step: i64 = if clicked_next { 1 } else { -1 };
        var cand = (selected + step + count) % count;
        var tries: i64 = 0;
        while tries < count && filter >= 0 && st_logo_cat(st, cand) != filter {
            cand = (cand + step + count) % count;
            tries += 1;
        }
        req_select = cand;
        req_dir = step;
        active_idx = cand;
    }

    // Apply selection transitions, slides, smooth rate & parking
    var new_closing: i64 = closing_idx;
    var new_dir: f32 = swap_dir;
    var park_t0: f32 = off0;
    var park_s0 = false;
    var park_t1: f32 = off1;
    var park_s1 = false;
    {
        let r .= ui.state_of(sid);

        r.float_val = filter;

        if req_select != -2 && req_select != selected {
            let before = selected;
            if req_select < 0 {
                new_closing = before;
                selected = -1;
                r.int_val = -1;
                r.primary_slide.duration(0.0, 0.42, rm);
                new_dir = 0.0;
            } else {
                new_closing = -1;
                selected = req_select;
                r.int_val = req_select;
                r.primary_slide.duration(1.0, 0.42, rm);
                new_dir = req_dir;
                r.secondary_slide.reset(0.0);
                r.secondary_slide.duration(1.0, if before >= 0 { 0.28 } else { 0.42 }, rm);
            }
            should_park = true;
        } else if selected < 0 && r.int_val >= 0 {
            new_closing = r.int_val;
            r.int_val = -1;
            r.primary_slide.duration(0.0, 0.42, rm);
            new_dir = 0.0;
        }

        if should_park {
            let t0, s0, t1, s1 = park_offsets(st, selected, filter, wide, r.scroll_x, r.scroll_y, off0, off1);
            park_t0 = t0;
            park_s0 = s0;
            park_t1 = t1;
            park_s1 = s1;
        }

        // Smooth rotation deceleration / acceleration (0.38s)
        let should_spin = !st.paused && selected < 0 && filter < 0 && !stage_hovered && !rm && st.speed > 0.001;
        r.hover_slide.duration(if should_spin { 1.0 } else { 0.0 }, 0.38, rm);
        let rate_v, rate_a = r.hover_slide.value(rm);

        let now_f = kui_ui::now_secs() as f32;
        let dt = kui_ui::clampf(now_f - r.float_val2, 0.0, 0.05);
        r.float_val2 = now_f;

        if !rm && rate_v > 0.002 && st.speed > 0.001 {
            let tau: f32 = 6.2831853;
            r.scroll_x += dt * rate_v * st.speed * tau / PERIOD_INNER;
            r.scroll_y += dt * rate_v * st.speed * tau / PERIOD_OUTER;
            needs_raf = true;
        }
        if rate_a { needs_raf = true; }

        phase0 = r.scroll_x;
        phase1 = r.scroll_y;
        let sv, sa = r.primary_slide.value(rm);
        let cv, ca = r.secondary_slide.value(rm);
        shell_t = kui_ui::clamp01(sv);
        content_t = kui_ui::clamp01(cv);
        if shell_t <= 0.001 && selected < 0 {
            new_closing = -1;
        }
        if sa || ca { needs_raf = true; }
    }
    {
        let a2 .= ui.state_of(anim2_sid);
        a2.int_val = new_closing;
        a2.float_val = active_idx;
        a2.float_val2 = new_dir;
        closing_idx = a2.int_val;
        swap_dir = a2.float_val2;
    }
    {
        let os .= ui.state_of(off_sid);
        if park_s0 { os.primary_slide.duration(park_t0, 0.42, rm); }
        if park_s1 { os.secondary_slide.duration(park_t1, 0.42, rm); }
        let o0, o0a = os.primary_slide.value(rm);
        let o1, o1a = os.secondary_slide.value(rm);
        off0 = o0;
        off1 = o1;
        if o0a || o1a { needs_raf = true; }
    }

    // Async connection state machine (720ms Pending phase before Connected / Failed)
    var done_pending_target: i64 = -1;
    var start_pending_target: i64 = -1;
    {
        let cr .= ui.state_of(conn_sid);
        if !cr.initialized {
            cr.initialized = true;
            if st.logos.len > 0 {
                var mask: i64 = 0;
                var k: i64 = 0;
                while k < st.logos.len {
                    if st.logos[k].connected { mask |= bit_for(k); }
                    k += 1;
                }
                cr.int_val = mask;
            } else {
                cr.int_val = bit_for(1) + bit_for(2) + bit_for(3) + bit_for(8);
            }
            cr.bool_val = false;
            cr.float_val = 0.0;
        }
        conn_mask = cr.int_val;
        fail_mask = cr.float_val as i64;
    }
    {
        let pr .= ui.state_of(pend_sid);
        if !pr.initialized {
            pr.initialized = true;
            pr.int_val = -1;
            pr.float_val = 0.0;
        }
        if pr.int_val >= 0 && !st.host_connections {
            let age_p = pr.clock.age(false);
            if age_p >= 0.72 {
                done_pending_target = pr.int_val;
                pr.int_val = -1;
                pr.clock.stop();
            } else {
                needs_raf = true;
            }
        }
        if clicked_connect && selected >= 0 {
            let bit = bit_for(selected);
            if (conn_mask & bit) == 0 && pr.int_val != selected {
                pr.int_val = selected;
                pr.float_val += 1.0;
                pr.clock.restart(false);
                start_pending_target = selected;
                needs_raf = true;
            }
        }
        pending_idx = pr.int_val;
    }
    if done_pending_target >= 0 || start_pending_target >= 0 {
        let cr .= ui.state_of(conn_sid);
        if done_pending_target >= 0 {
            let bit = bit_for(done_pending_target);
            var fm = cr.float_val as i64;
            if st.logos.len == 0 && done_pending_target == 5 && !cr.bool_val {
                cr.bool_val = true;
                fm |= bit;
                cr.float_val = fm;
            } else {
                cr.int_val |= bit;
                if (fm & bit) != 0 {
                    fm -= bit;
                    cr.float_val = fm;
                }
            }
        }
        if start_pending_target >= 0 {
            let bit = bit_for(start_pending_target);
            var fm = cr.float_val as i64;
            if (fm & bit) != 0 {
                fm -= bit;
                cr.float_val = fm;
            }
        }
        conn_mask = cr.int_val;
        fail_mask = cr.float_val as i64;
    }

    if pending_focus_eid != 0 {
        ui.set_focus(pending_focus_eid, true);
    }
    if needs_raf {
        ui.request_animation_frame();
    }

    st.selected = selected;
    st.active = active_idx;
    st.filter = filter;

    // Paint orbit rings & connector line
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let ring_col = p.line.opacity(0.52);
    let active_ring: i64 = if selected >= 0 { slot_ring_n(selected, count) } else { -1 };

    pb.add_circle(cx, cy, inner_r, 64);
    pb.stroke_into(dl, 1.0, if active_ring == 0 { kui_ui::mix_color(ring_col, p.bright, 0.25) } else { ring_col });
    pb.reset();
    pb.add_circle(cx, cy, outer_r, 80);
    pb.stroke_into(dl, 1.0, if active_ring == 1 { kui_ui::mix_color(ring_col, p.bright, 0.25) } else { ring_col });

    // Precompute chip centers
    var chip_x: f32[>..] = [];
    var chip_y: f32[>..] = [];
    var ci_p: i64 = 0;
    while ci_p < count {
        let sring = slot_ring_n(ci_p, count);
        let rad = if sring == 0 { inner_r } else { outer_r };
        let ang = slot_base_angle_n(ci_p, count) + (if sring == 0 { phase0 + off0 } else { phase1 + off1 });
        chip_x.push(cx + cos(ang) * rad);
        chip_y.push(cy + sin(ang) * rad);
        ci_p += 1;
    }

    if selected >= 0 && shell_t > 0.01 {
        let sring = slot_ring_n(selected, count);
        let rad = if sring == 0 { inner_r } else { outer_r };
        let ang = slot_base_angle_n(selected, count) + (if sring == 0 { phase0 + off0 } else { phase1 + off1 });
        let ca = cos(ang);
        let sa = sin(ang);
        let r_start = core_sz * 0.5 + 6.0;
        let r_end = rad - chip_sz * 0.55 - 6.0;
        if rad > core_sz * 0.5 + chip_sz * 0.55 + 10.0 && r_end > r_start {
            let x0 = cx + ca * r_start;
            let y0 = cy + sa * r_start;
            let x1 = cx + ca * (r_start + (r_end - r_start) * shell_t);
            let y1 = cy + sa * (r_start + (r_end - r_start) * shell_t);
            pb.reset();
            pb.move_to(kgpui::Point { x: x0, y: y0 });
            pb.line_to(kgpui::Point { x: x1, y: y1 });
            pb.stroke_into(dl, 1.5, p.bright.opacity(shell_t));
        }
    }

    let core_disc = kui_ui::div(ui)
        .absolute()
        .left(cx - core_sz * 0.5)
        .top(cy - core_sz * 0.5)
        .size(core_sz)
        .rounded_full()
        .border_1()
        .border_color(ring_col)
        .bg(p.panel)
        .shadow_sm()
        .flex()
        .items_center()
        .justify_center()
        .child(kui::brand_mark_el(ui, kui::BrandMark.Kense, 24.0, p.ink));

    var stage = kui_ui::div(ui)
        .id_u64(stage_eid)
        .relative()
        .size(side)
        .flex_none()
        .child(kui_ui::div(ui).absolute().top(0.0).left(0.0).size(side).child(kui_ui::canvas_el(ui, side, side, dl.vertices)))
        .child(core_disc);

    // Z-ordered logo chips: pass 0 = normal, pass 1 = hovered/focused, pass 2 = selected
    let mark_px = round(chip_sz * 0.45);
    var z_pass: i64 = 0;
    while z_pass < 3 {
        var idx_i: i64 = 0;
        while idx_i < count {
            let enabled = filter < 0 || st_logo_cat(st, idx_i) == filter;
            let opened = selected == idx_i;
            let lifted = enabled && (hovered_logo == idx_i || focused_logo == idx_i);
            let z_tier: i64 = if opened { 2 } else if lifted { 1 } else { 0 };
            if z_tier == z_pass {
                let px_c = chip_x[idx_i];
                let py_c = chip_y[idx_i];
                let is_conn = (conn_mask & bit_for(idx_i)) != 0;
                let sz_mult: f32 = if opened || lifted { 1.10 } else { 1.0 };
                let sz = chip_sz * sz_mult;
                let leid = kui_ui::eid_index(logo_base, idx_i);
                let lname = st_logo_name(st, idx_i);

                var btn = kui_ui::div(ui)
                    .id_u64(leid)
                    .role(kgpui::Role.Button)
                    .aria_label(lname)
                    .aria_toggled(if opened { kgpui::Toggled.True } else { kgpui::Toggled.False })
                    .tab_index(if enabled && idx_i == active_idx { 0 } else { -1 })
                    .focus_ring(p.focus)
                    .size(sz)
                    .rounded_full()
                    .border_1()
                    .border_color(if opened { p.bright } else { p.line })
                    .bg(p.panel)
                    .shadow_sm()
                    .opacity(if enabled { 1.0 } else { 0.27 })
                    .flex()
                    .items_center()
                    .justify_center()
                    .child(render_logo_mark(ui, st_logo_mark(st, idx_i), mark_px, p));

                if enabled { btn = btn.cursor_pointer(); }
                if is_conn {
                    btn = btn.child(
                        kui_ui::div(ui)
                            .absolute()
                            .right(1.0)
                            .bottom(1.0)
                            .size(9.0)
                            .rounded_full()
                            .border_1()
                            .border_color(p.panel)
                            .bg(p.success),
                    );
                }

                var chip_wrap = kui_ui::div(ui)
                    .absolute()
                    .left(px_c - sz * 0.5)
                    .top(py_c - sz * 0.5)
                    .size(sz)
                    .child(btn);

                if lifted && !opened {
                    let cap_w = max(sz, kui_ui::measure_text_width(lname, 12.0) + 16.0);
                    chip_wrap = chip_wrap.child(
                        kui_ui::div(ui)
                            .absolute()
                            .top(sz + 4.0)
                            .left((sz - cap_w) * 0.5)
                            .w(cap_w)
                            .h(22.0)
                            .rounded(r_surf)
                            .bg(p.bright)
                            .flex()
                            .items_center()
                            .justify_center()
                            .text_size(12.0)
                            .text_color(p.inverse)
                            .whitespace_nowrap()
                            .child(kui_ui::text_el(ui, lname)),
                    );
                }

                stage = stage.child(chip_wrap);
            }
            idx_i += 1;
        }
        z_pass += 1;
    }

    // Horizontal scroll filter strip with gliding p.hover capsule (0.42s)
    var cat_xs: f32[>..] = [];
    var cat_ws: f32[>..] = [];
    var cur_fx: f32 = 2.0;
    var cfi: i64 = 0;
    while cfi < 6 {
        let clbl = cat_label(ui, cfi);
        let cw = max(44.0, kui_ui::measure_text_width(clbl, 13.0) + 24.0);
        cat_xs.push(cur_fx);
        cat_ws.push(cw);
        cur_fx += cw + 4.0;
        cfi += 1;
    }
    let act_cat_idx = max(0, min(filter + 1, 5));
    var pill_x = cat_xs[act_cat_idx];
    var pill_w = cat_ws[act_cat_idx];
    {
        let fp .= ui.state_of(fpill_sid);
        if !fp.initialized {
            fp.initialized = true;
            fp.primary_slide = kui_ui::slide_new(pill_x);
            fp.secondary_slide = kui_ui::slide_new(pill_w);
        }
        fp.primary_slide.duration(pill_x, 0.42, rm);
        fp.secondary_slide.duration(pill_w, 0.42, rm);
        let fx, fxa = fp.primary_slide.value(rm);
        let fw, fwa = fp.secondary_slide.value(rm);
        pill_x = fx;
        pill_w = fw;
        if fxa || fwa { ui.request_animation_frame(); }
    }

    var strip_inner = kui_ui::div(ui)
        .relative()
        .h(36.0)
        .w(cur_fx)
        .flex()
        .items_center()
        .gap(4.0)
        .px_pad(2.0)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(pill_x)
                .top(2.0)
                .w(pill_w)
                .h(32.0)
                .rounded_full()
                .bg(p.hover),
        );

    cfi = 0;
    while cfi < 6 {
        let is_act = filter == (cfi - 1);
        let feid = kui_ui::eid_index(cat_base, cfi);
        let clbl = cat_label(ui, cfi);
        strip_inner = strip_inner.child(
            kui_ui::div(ui)
                .id_u64(feid)
                .role(kgpui::Role.Button)
                .aria_label(clbl)
                .aria_toggled(if is_act { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .focus_ring(p.focus)
                .w(cat_ws[cfi])
                .h(32.0)
                .flex_none()
                .rounded_full()
                .flex()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .text_size(13.0)
                .font_weight(if is_act { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                .text_color(if is_act || ui.is_hovered(feid) { p.ink } else { p.secondary })
                .whitespace_nowrap()
                .child(kui_ui::text_el(ui, clbl)),
        );
        cfi += 1;
    }

    let filter_strip = kui_ui::div(ui)
        .w_full()
        .max_w(avail_w)
        .h(36.0)
        .overflow_x_scroll()
        .flex()
        .justify_center()
        .child(strip_inner);

    // Counts for idle summary
    var total_conn: i64 = 0;
    var shown_count: i64 = 0;
    var shown_conn: i64 = 0;
    var ci_c: i64 = 0;
    while ci_c < count {
        let is_c = (conn_mask & bit_for(ci_c)) != 0;
        if is_c { total_conn += 1; }
        if filter < 0 || st_logo_cat(st, ci_c) == filter {
            shown_count += 1;
            if is_c { shown_conn += 1; }
        }
        ci_c += 1;
    }

    // Side panel: transparent container for idle text + morphing shell for selected card
    var side_panel = kui_ui::div(ui)
        .id_u64(panel_eid)
        .relative()
        .w(panel_w)
        .min_h(200.0)
        .flex_none()
        .flex()
        .flex_col()
        .justify_center();

    let card_idx = if selected >= 0 { selected } else { closing_idx };
    if card_idx >= 0 && card_idx < count && (selected >= 0 || shell_t > 0.001) {
        let stage_b = ui.bounds_of(stage_eid);
        let panel_b = ui.bounds_of(panel_eid);
        let start_sz = chip_sz * 1.10;
        let sx = (stage_b.origin.x - panel_b.origin.x) + chip_x[card_idx] - start_sz * 0.5;
        let sy = (stage_b.origin.y - panel_b.origin.y) + chip_y[card_idx] - start_sz * 0.5;
        let card_h: f32 = 186.0;
        let morph_r = start_sz * 0.5 * (1.0 - shell_t) + r_surf * shell_t;

        // Morphing background card shell
        side_panel = side_panel.child(
            kui_ui::div(ui)
                .absolute()
                .left(if rm { 0.0 } else { sx * (1.0 - shell_t) })
                .top(if rm { 0.0 } else { sy * (1.0 - shell_t) })
                .w(if rm { panel_w } else { start_sz * (1.0 - shell_t) + panel_w * shell_t })
                .h(if rm { card_h } else { start_sz * (1.0 - shell_t) + card_h * shell_t })
                .rounded(if rm { r_surf } else { morph_r })
                .border_1()
                .border_color(ring_col)
                .bg(p.panel)
                .shadow_sm(),
        );

        if selected >= 0 {
            let is_conn = (conn_mask & bit_for(selected)) != 0;
            let is_pend = pending_idx == selected;
            let is_fail = !is_conn && !is_pend && ((fail_mask & bit_for(selected)) != 0);
            let status_txt = if is_conn {
                kui::tr(ui, "Connected", "已连接")
            } else if is_pend {
                kui::tr(ui, "Connecting", "连接中")
            } else if is_fail {
                kui::tr(ui, "Connection failed", "连接失败")
            } else {
                kui::tr(ui, "Not connected", "未连接")
            };
            let status_col = if is_conn { p.success } else if is_fail { p.danger } else { p.secondary };
            let btn_txt = if is_pend {
                kui::tr(ui, "Connecting", "连接中")
            } else if is_fail {
                kui::tr(ui, "Try again", "重试")
            } else {
                kui::tr(ui, "Connect", "连接")
            };

            let alpha_card = if rm {
                1.0
            } else if abs(swap_dir) < 0.01 {
                kui_ui::clamp01((shell_t - 0.20) / 0.80)
            } else {
                content_t
            };
            let slide_x: f32 = if rm { 0.0 } else { swap_dir * 10.0 * (1.0 - content_t) };

            let nav_bar = kui_ui::div(ui)
                .flex()
                .items_center()
                .gap(2.0)
                .flex_none()
                .child(
                    kui_ui::div(ui)
                        .id_u64(prev_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Previous integration", "上一个集成"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(32.0)
                        .rounded(r_surf)
                        .bg(if ui.is_hovered(prev_eid) { p.hover } else { kgpui::transparent_black() })
                        .flex().items_center().justify_center().cursor_pointer()
                        .child(left_arrow_icon(ui, 16.0, p.secondary)),
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(next_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Next integration", "下一个集成"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(32.0)
                        .rounded(r_surf)
                        .bg(if ui.is_hovered(next_eid) { p.hover } else { kgpui::transparent_black() })
                        .flex().items_center().justify_center().cursor_pointer()
                        .child(kui::glyph_icon(ui, kui::Glyph.Arrow, 16.0, p.secondary)),
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(close_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Close", "关闭"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .size(32.0)
                        .rounded(r_surf)
                        .bg(if ui.is_hovered(close_eid) { p.hover } else { kgpui::transparent_black() })
                        .flex().items_center().justify_center().cursor_pointer()
                        .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.secondary)),
                );

            var status_row = kui_ui::div(ui)
                .flex()
                .items_center()
                .gap(6.0)
                .text_size(13.0)
                .text_color(status_col);
            if is_conn {
                status_row = status_row.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, status_col));
            } else if is_pend {
                status_row = status_row.child(kui::glyph_icon(ui, kui::Glyph.Clock, 14.0, status_col));
            } else if is_fail {
                status_row = status_row.child(kui::glyph_icon(ui, kui::Glyph.Alert, 14.0, status_col));
            }
            status_row = status_row.child(kui_ui::text_el(ui, status_txt));

            var actions_row = kui_ui::div(ui)
                .flex()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(docs_eid)
                        .role(kgpui::Role.Link)
                        .aria_label(kui::tr(ui, "Docs", "文档"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .h(32.0)
                        .px_pad(8.0)
                        .rounded(r_surf)
                        .hover_bg(p.hover)
                        .flex().items_center().gap(4.0).cursor_pointer()
                        .text_size(13.0).text_color(p.secondary).whitespace_nowrap()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Docs", "文档")))
                        .child(kui::glyph_icon(ui, kui::Glyph.Link, 13.0, p.secondary)),
                );
            if !is_conn {
                var cbtn = kui_ui::div(ui)
                    .id_u64(connect_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(btn_txt)
                    .disabled(is_pend)
                    .tab_index(if is_pend { -1 } else { 0 })
                    .focus_ring(p.focus)
                    .h(32.0)
                    .px_pad(12.0)
                    .rounded(r_surf)
                    .bg(if ui.is_hovered(connect_eid) && !is_pend { kui::primary_hover(p, 0.12) } else { p.bright })
                    .opacity(if is_pend { 0.55 } else { 1.0 })
                    .flex().items_center().justify_center()
                    .text_size(13.0).font_medium().text_color(p.inverse).whitespace_nowrap()
                    .child(kui_ui::text_el(ui, btn_txt));
                if !is_pend { cbtn = cbtn.cursor_pointer(); }
                actions_row = actions_row.child(cbtn);
            }

            let card_body = kui_ui::div(ui)
                .relative()
                .left(slide_x)
                .w(panel_w)
                .p(16.0)
                .opacity(alpha_card)
                .flex().flex_col().gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .w_full().flex().items_center().justify_between().gap(8.0)
                        .child(
                            kui_ui::div(ui)
                                .flex().items_center().gap(10.0).flex_1().min_w_0()
                                .child(
                                    kui_ui::div(ui).size(40.0).flex_none().flex().items_center().justify_center()
                                        .child(render_logo_mark(ui, st_logo_mark(st, selected), 40.0, p))
                                )
                                .child(
                                    kui_ui::div(ui).flex_1().min_w_0().flex().flex_col()
                                        .child(kui_ui::div(ui).text_size(15.0).font_medium().text_color(p.ink).truncate().child(kui_ui::text_el(ui, st_logo_name(st, selected))))
                                        .child(kui_ui::div(ui).text_size(12.0).text_color(p.secondary).child(kui_ui::text_el(ui, cat_label(ui, st_logo_cat(st, selected) + 1))))
                                )
                        )
                        .child(nav_bar),
                )
                .child(kui_ui::div(ui).text_size(13.5).text_color(p.secondary).child(kui_ui::text_el(ui, st_logo_desc(st, ui, selected))))
                .child(
                    kui_ui::div(ui)
                        .pt(12.0).border_t_1().border_color(p.line)
                        .flex().items_center().justify_between().gap(8.0)
                        .child(status_row)
                        .child(actions_row),
                );
            side_panel = side_panel.child(card_body);
        }
    }

    // Idle text (borderless & transparent, fading by 1 - shell_t)
    if selected < 0 && shell_t < 0.85 {
        let heading = if filter < 0 { kui::tr(ui, st.label, "集成") } else { cat_label(ui, filter + 1) };
        var sub_buf: u8[>..] = [];
        var tot_buf: u8[>..] = [];
        if zh {
            format(sub_buf, shown_count, " 项集成，", shown_conn, " 项已连接");
            format(tot_buf, "共 ", count, " 项集成，已连接 ", total_conn, " 项");
        } else {
            format(sub_buf, shown_count, " integrations, ", shown_conn, " connected");
            format(tot_buf, total_conn, " of ", count, " connected in total");
        }
        side_panel = side_panel.child(
            kui_ui::div(ui)
                .p(16.0).flex().flex_col().items_center().gap(9.0).opacity(1.0 - shell_t)
                .child(
                    kui_ui::div(ui).flex().flex_col().items_center().gap(2.0)
                        .child(kui_ui::div(ui).text_size(16.0).font_medium().text_color(p.ink).child(kui_ui::text_el(ui, heading)))
                        .child(kui_ui::div(ui).text_size(12.5).text_color(p.secondary).child(kui_ui::text_el(ui, sub_buf)))
                )
                .child(
                    kui_ui::div(ui)
                        .text_center().text_size(13.0).text_color(p.secondary)
                        .child(kui_ui::text_el(
                            ui,
                            kui::tr(
                                ui,
                                "Pick a logo to see what it does and connect it. Arrow keys step through them.",
                                "选择标志查看详情或连接。使用方向键可切换。",
                            ),
                        ))
                )
                .child(kui_ui::div(ui).text_size(12.0).text_color(p.faint).child(kui_ui::text_el(ui, tot_buf))),
        );
    }

    var content = kui_ui::div(ui)
        .w_full()
        .flex()
        .items_center()
        .justify_center()
        .pt(12.0)
        .gap(if wide { 16.0 } else { 24.0 })
        .child(stage)
        .child(side_panel);
    if wide { content = content.flex_row(); } else { content = content.flex_col(); }

    var live_msg: u8[>..] = [];
    if selected >= 0 {
        format(live_msg, st_logo_name(st, selected), " · ", st_logo_desc(st, ui, selected));
    } else {
        format(live_msg, cat_label(ui, filter + 1), " · ", shown_count);
    }

    kui_ui::div(ui)
        .relative()
        .w_full()
        .px_pad(16.0).py_pad(20.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex()
        .flex_col()
        .items_center()
        .gap(16.0)
        .child(filter_strip)
        .child(content)
        .child(
            kui_ui::div(ui)
                .id("orbit-status")
                .role(kgpui::Role.Status)
                .aria_label(live_msg)
                .absolute().size(1.0).overflow_hidden()
        )
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    var st = new("kui-orbit-logos-demo");
    render(st, ui)
}
