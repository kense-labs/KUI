// StretchRefresh — A scrollable feed with a resisted pull gesture and asynchronous refresh.
// Direct pure-K port of upstream KUI `registry/src/components/stretch_refresh.rs`
// and `apps/story/src/extra_story/stretch_refresh.rs`.

namespace kui_stretch_refresh;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

let DEFAULT_THRESHOLD: f32 = 72.0;
let WHEEL_RELEASE: f32 = 0.14;

enum StretchPhase {
    Idle,
    Pulling,
    Refreshing,
    Result,
    ResultClosing,
}

fn phase_to_i64(ph: StretchPhase) -> i64 {
    match ph {
        Idle => 0,
        Pulling => 1,
        Refreshing => 2,
        Result => 3,
        ResultClosing => 4,
    }
}

fn phase_from_i64(v: i64) -> StretchPhase {
    if v == 1 { return StretchPhase.Pulling; }
    if v == 2 { return StretchPhase.Refreshing; }
    if v == 3 { return StretchPhase.Result; }
    if v == 4 { return StretchPhase.ResultClosing; }
    StretchPhase.Idle
}

fn resisted(raw: f32, threshold: f32) -> f32 {
    let cap = threshold * 1.8;
    let r = max(0.0, raw);
    cap * (1.0 - exp(-r * 0.70 / cap))
}

fn paint_refresh_mark(ui: kui_ui::Ui&, ink: kgpui::Hsla, turns: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx: f32 = 9.0;
    let cy: f32 = 9.0;
    let ang_rot = turns * 6.2831853;
    let sn = sin(ang_rot);
    let cs = cos(ang_rot);

    pb.reset();
    var i: i64 = 0;
    while i < 33 {
        let deg: f32 = 12.0 + i * (310.0 / 32.0);
        let rad = deg * 0.017453292;
        let x0 = 5.7 * cos(rad);
        let y0 = 5.7 * sin(rad);
        let pt = kgpui::Point { x: cx + x0 * cs - y0 * sn, y: cy + x0 * sn + y0 * cs };
        if i == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        i += 1;
    }
    let rx = 5.7 * cs - (-3.1) * sn;
    let ry = 5.7 * sn + (-3.1) * cs;
    pb.line_to(kgpui::Point { x: cx + rx, y: cy + ry });
    pb.stroke_into(dl, 1.45, ink, false);

    // Arrowhead
    pb.reset();
    let a0x = 1.8 * cs - (-3.1) * sn;
    let a0y = 1.8 * sn + (-3.1) * cs;
    let a2x = 5.7 * cs - (-7.0) * sn;
    let a2y = 5.7 * sn + (-7.0) * cs;
    pb.move_to(kgpui::Point { x: cx + a0x, y: cy + a0y });
    pb.line_to(kgpui::Point { x: cx + rx, y: cy + ry });
    pb.line_to(kgpui::Point { x: cx + a2x, y: cy + a2y });
    pb.stroke_into(dl, 1.45, ink, false);

    kui_ui::canvas_el(ui, 18.0, 18.0, dl.vertices)
}

struct FeedRow {
    key: const u8[:] = "",
    is_symbol: bool = false,
    c0: u32 = 0x819de5,
    c1: u32 = 0xf5b97c,
    c2: u32 = 0xa5d984,
    glyph: kui::Glyph = kui::Glyph.Check,
    name_en: const u8[:] = "",
    name_zh: const u8[:] = "",
    verb_en: const u8[:] = "",
    verb_zh: const u8[:] = "",
    subj_en: const u8[:] = "",
    subj_zh: const u8[:] = "",
    meta_en: const u8[:] = "",
    meta_zh: const u8[:] = "",
    quote_en: const u8[:] = "",
    quote_zh: const u8[:] = "",
    has_photo: bool = false,
    fresh: bool = false,
}

struct StretchRefresh {
    id_str: const u8[:] = "stretch-refresh",
    title_en: const u8[:] = "Workspace activity",
    title_zh: const u8[:] = "工作区动态",
    subtitle_en: const u8[:] = "Updated 14 min ago",
    subtitle_zh: const u8[:] = "14 分钟前更新",
    threshold: f32 = 72.0,
    done_label_en: const u8[:] = "Up to date",
    done_label_zh: const u8[:] = "已是最新",
    error_label_en: const u8[:] = "Offline, try again",
    error_label_zh: const u8[:] = "离线，请重试",
    refresh_label_en: const u8[:] = "Refresh",
    refresh_label_zh: const u8[:] = "刷新",
    phase: StretchPhase = StretchPhase.Idle,
    failed: bool = false,
    host_controlled: bool = false,
    refresh_calls: i64 = 0,
    has_fresh: bool = false,
    got_new_last: bool = false,
    items: FeedRow[>..] = [],
}

fn new(id: const u8[:] = "stretch-refresh") -> StretchRefresh {
    StretchRefresh {
        id_str: id,
        title_en: "Workspace activity",
        title_zh: "工作区动态",
        subtitle_en: "Updated 14 min ago",
        subtitle_zh: "14 分钟前更新",
        threshold: DEFAULT_THRESHOLD,
        done_label_en: "Up to date",
        done_label_zh: "已是最新",
        error_label_en: "Offline, try again",
        error_label_zh: "离线，请重试",
        refresh_label_en: "Refresh",
        refresh_label_zh: "刷新",
        phase: StretchPhase.Idle,
        failed: false,
        host_controlled: false,
        refresh_calls: 0,
        has_fresh: false,
        got_new_last: false,
        items: [],
    }
}

fn is_refreshing(sr: const StretchRefresh&) -> bool {
    sr.phase == StretchPhase.Refreshing
}

fn trigger_refresh(sr: StretchRefresh&, ui: kui_ui::Ui&) -> bool {
    let root_eid = kui_ui::eid_hash(sr.id_str);
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let st .= ui.state_of(root_eid);
    if st.int_val == 2 { return false; } // coalesce in-flight refresh!
    st.int_val = 2;
    st.float_val = 0.0;
    st.clock.restart(false);
    st.primary_slide.duration(sr.threshold + 32.0, 0.29, reduced);
    sr.phase = StretchPhase.Refreshing;
    sr.refresh_calls += 1;
    true
}

fn finish_result(sr: StretchRefresh&, ui: kui_ui::Ui&, failed: bool, added_new: bool) {
    let root_eid = kui_ui::eid_hash(sr.id_str);
    let aux_eid = kui_ui::eid_child(root_eid, "aux");
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    var has_fresh_now = false;
    {
        let st .= ui.state_of(root_eid);
        st.int_val = 3;
        st.clock.restart(false);
        st.primary_slide.duration(52.0, 0.26, reduced);
        if added_new {
            st.bool_val = true;
            st.secondary_slide.reset(0.0);
            st.secondary_slide.duration(1.0, 0.39, reduced);
        }
        has_fresh_now = st.bool_val;
    }
    {
        let ax .= ui.state_of(aux_eid);
        ax.bool_val = failed;
        ax.int_val = if added_new { 1 } else { 0 };
    }
    sr.phase = StretchPhase.Result;
    sr.failed = failed;
    sr.has_fresh = has_fresh_now;
    sr.got_new_last = added_new;
}

fn paint_feed_row(ui: kui_ui::Ui&, r: FeedRow, p: kui::Paint, r_surf: f32) -> kui_ui::El {
    var badge = kui_ui::div(ui)
        .flex_none()
        .size(32.0)
        .rounded_full()
        .overflow_hidden()
        .relative()
        .flex_row()
        .items_center()
        .justify_center();

    if !r.is_symbol {
        // 3-stop layered avatar gradient matching Rust (c0 -> c1 + layered 38 deg c2 wash)
        badge = badge
            .bg_gradient(kui_ui::rgb(r.c0), kui_ui::rgb(r.c1), 2.41)
            .child(
                kui_ui::div(ui)
                    .absolute().inset_0()
                    .bg_gradient(kui_ui::rgb(r.c2).opacity(0.45), kgpui::transparent_black(), 0.66)
            );
    } else {
        let sym_col = kui_ui::rgb(r.c0);
        if r.glyph == kui::Glyph.FileText {
            badge = badge.child(kui::glyph_icon(ui, r.glyph, 17.0, p.secondary));
        } else {
            badge = badge.child(
                kui_ui::div(ui)
                    .size(17.0)
                    .rounded_full()
                    .border_1()
                    .border_color(sym_col)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::glyph_icon(ui, r.glyph, 11.0, sym_col))
            );
        }
    }

    // Headline 14px/20px with verb highlighted in p.secondary
    let headline_row = kui_ui::div(ui)
        .flex_row().flex_wrap().items_center()
        .text_size(14.0).line_height(20.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, r.name_en, r.name_zh)).font_medium().text_color(p.ink))
        .child(kui_ui::text_el(ui, kui::tr(ui, r.verb_en, r.verb_zh)).text_color(p.secondary))
        .child(kui_ui::text_el(ui, kui::tr(ui, r.subj_en, r.subj_zh)).font_medium().text_color(p.ink));

    var content = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_col()
        .gap(3.0)
        .child(headline_row);

    let q_txt = kui::tr(ui, r.quote_en, r.quote_zh);
    if q_txt.len > 0 {
        // Plain 14px/20px p.secondary quote (NO left border!)
        content = content.child(
            kui_ui::text_el(ui, q_txt)
                .text_size(14.0).line_height(20.0)
                .text_color(p.secondary)
        );
    }
    if r.has_photo {
        // Full-width h(190) Role.Image artwork
        content = content.child(
            kui_ui::div(ui)
                .role(kgpui::Role.Image)
                .aria_label(kui::tr(ui, "Spring lookbook artwork", "春季图集画作"))
                .mt(6.0)
                .w_full()
                .h(190.0)
                .rounded(r_surf)
                .border_1()
                .border_color(p.line)
                .bg_gradient(kui_ui::rgb(0x819de5), kui_ui::rgb(0xf5b97c), 0.7)
        );
    }

    content = content.child(
        kui_ui::text_el(ui, kui::tr(ui, r.meta_en, r.meta_zh))
            .text_size(12.0)
            .text_color(p.faint)
    );

    var row_el = kui_ui::div(ui)
        .role(kgpui::Role.ListItem)
        .w_full()
        .py_pad(12.0)
        .border_b_1()
        .border_color(p.line.opacity(0.72))
        .flex_row()
        .items_start()
        .gap(12.0)
        .child(badge)
        .child(content);

    if r.fresh {
        row_el = row_el.child(
            kui_ui::div(ui)
                .mt(7.0)
                .size(8.0)
                .flex_none()
                .rounded_full()
                .bg(p.secondary)
        );
    }
    row_el
}

fn default_incoming_rows() -> FeedRow[3] {
    [
        FeedRow {
            key: "reply-406", is_symbol: false, c0: 0xb474e0, c1: 0xa5d984, c2: 0x73d2c9, glyph: kui::Glyph.Check,
            name_en: "Eli Moore", name_zh: "伊莱·摩尔",
            verb_en: " replied on ", verb_zh: "回复了",
            subj_en: "Retry failed payments automatically", subj_zh: "自动重试失败付款",
            meta_en: "Checkout · Just now", meta_zh: "结账 · 刚刚",
            quote_en: "“Ready to ship after lunch.”", quote_zh: "“午餐后可以发布。”",
            has_photo: false, fresh: true,
        },
        FeedRow {
            key: "build-2421", is_symbol: true, c0: 0xe777a1, c1: 0xe777a1, c2: 0xe777a1, glyph: kui::Glyph.Close,
            name_en: "Build 2421", name_zh: "构建 2421",
            verb_en: " failed on ", verb_zh: "未通过",
            subj_en: "main", subj_zh: "主分支",
            meta_en: "2 checkout tests · Just now", meta_zh: "2 个结账测试 · 刚刚",
            quote_en: "", quote_zh: "",
            has_photo: false, fresh: true,
        },
        FeedRow {
            key: "search-review", is_symbol: false, c0: 0xd9ed88, c1: 0x73d2c9, c2: 0x819de5, glyph: kui::Glyph.Check,
            name_en: "Ari Flores", name_zh: "阿里·弗洛雷斯",
            verb_en: " requested a review of ", verb_zh: "请求审阅",
            subj_en: "Search filters", subj_zh: "搜索筛选",
            meta_en: "Web app · Just now", meta_zh: "网页应用 · 刚刚",
            quote_en: "", quote_zh: "",
            has_photo: false, fresh: true,
        },
    ]
}

fn default_existing_rows() -> FeedRow[7] {
    [
        FeedRow {
            key: "merge-405", is_symbol: false, c0: 0xf8ca55, c1: 0x6e8bd6, c2: 0xe777a1, glyph: kui::Glyph.Check,
            name_en: "Nora Chen", name_zh: "陈诺",
            verb_en: " merged ", verb_zh: "合并了",
            subj_en: "Retry failed payments automatically", subj_zh: "自动重试失败付款",
            meta_en: "Checkout · 14 min ago", meta_zh: "结账 · 14 分钟前",
            quote_en: "", quote_zh: "",
            has_photo: false, fresh: false,
        },
        FeedRow {
            key: "build-2420", is_symbol: true, c0: 0x59cf9d, c1: 0x59cf9d, c2: 0x59cf9d, glyph: kui::Glyph.Check,
            name_en: "Build 2420", name_zh: "构建 2420",
            verb_en: " passed on ", verb_zh: "已通过",
            subj_en: "staging", subj_zh: "预发布环境",
            meta_en: "Deploys · 22 min ago", meta_zh: "部署 · 22 分钟前",
            quote_en: "", quote_zh: "",
            has_photo: false, fresh: false,
        },
        FeedRow {
            key: "roadmap", is_symbol: false, c0: 0xd854c5, c1: 0x66dd9d, c2: 0xf8ca55, glyph: kui::Glyph.Check,
            name_en: "Theo Martin", name_zh: "西奥·马丁",
            verb_en: " commented on ", verb_zh: "评论了",
            subj_en: "Q4 planning notes", subj_zh: "第四季度计划",
            meta_en: "Planning · 38 min ago", meta_zh: "规划 · 38 分钟前",
            quote_en: "“Can we move search up a week? The new filters depend on it.”",
            quote_zh: "“可以把搜索提前一周吗？新的筛选功能依赖它。”",
            has_photo: false, fresh: false,
        },
        FeedRow {
            key: "invoice-2041", is_symbol: true, c0: 0xa7a7a7, c1: 0xa7a7a7, c2: 0xa7a7a7, glyph: kui::Glyph.FileText,
            name_en: "Marlow Supply", name_zh: "玛洛供应",
            verb_en: " paid invoice ", verb_zh: "支付了发票 ",
            subj_en: "INV-2041", subj_zh: "INV-2041",
            meta_en: "$4,720.00 · 1 hr ago", meta_zh: "$4,720.00 · 1 小时前",
            quote_en: "", quote_zh: "",
            has_photo: false, fresh: false,
        },
        FeedRow {
            key: "interior", is_symbol: false, c0: 0x819de5, c1: 0xf5b97c, c2: 0xd854c5, glyph: kui::Glyph.Check,
            name_en: "Maya Park", name_zh: "朴美雅",
            verb_en: " shared an artwork for ", verb_zh: "分享了一幅画到",
            subj_en: "Spring lookbook", subj_zh: "春季图集",
            meta_en: "Brand · 2 hr ago", meta_zh: "品牌 · 2 小时前",
            quote_en: "", quote_zh: "",
            has_photo: true, fresh: false,
        },
        FeedRow {
            key: "calendar", is_symbol: false, c0: 0xb474e0, c1: 0xa5d984, c2: 0x6e8bd6, glyph: kui::Glyph.Check,
            name_en: "Eli Moore", name_zh: "伊莱·摩尔",
            verb_en: " closed ", verb_zh: "关闭了",
            subj_en: "Calendar focus jumps in Safari", subj_zh: "Safari 日历焦点跳动",
            meta_en: "Web app · 3 hr ago", meta_zh: "网页应用 · 3 小时前",
            quote_en: "", quote_zh: "",
            has_photo: false, fresh: false,
        },
        FeedRow {
            key: "notes", is_symbol: false, c0: 0xd9ed88, c1: 0x73d2c9, c2: 0xf8ca55, glyph: kui::Glyph.Check,
            name_en: "Ari Flores", name_zh: "阿里·弗洛雷斯",
            verb_en: " published ", verb_zh: "发布了",
            subj_en: "September release notes", subj_zh: "九月发布说明",
            meta_en: "Docs · Yesterday", meta_zh: "文档 · 昨天",
            quote_en: "", quote_zh: "",
            has_photo: false, fresh: false,
        },
    ]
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

fn render(sr: StretchRefresh&, ui: kui_ui::Ui&, show_reset: bool = false) -> kui_ui::El {
    let p = kui::paint_get();
    let r_md = kui::theme_global().tokens.radius.md;
    let reduced = kui::disabled_motion() || ui.reduced_motion;

    let root_eid = kui_ui::eid_hash(sr.id_str);
    let act_eid = if sr.id_str == "stretch-refresh" {
        kui_ui::eid_hash("stretch-refresh-action")
    } else {
        kui_ui::eid_child(root_eid, "action")
    };
    let vp_eid = if sr.id_str == "stretch-refresh" {
        kui_ui::eid_hash("stretch-refresh-viewport")
    } else {
        kui_ui::eid_child(root_eid, "viewport")
    };
    let reset_eid = if sr.id_str == "stretch-refresh" {
        kui_ui::eid_hash("stretch-refresh-reset")
    } else {
        kui_ui::eid_child(root_eid, "reset")
    };
    let aux_eid = kui_ui::eid_child(root_eid, "aux");
    let wheel_eid = kui_ui::eid_child(root_eid, "wheel");
    let sub_eid = kui_ui::eid_child(root_eid, "sub");
    let drag_eid = kui_ui::eid_child(root_eid, "drag");

    let key_act = ui.key_pressed_named("Return") || ui.key_pressed_named("Space");
    let clicked_refresh = ui.was_clicked(act_eid) || (key_act && ui.is_focused(act_eid));
    let clicked_reset = show_reset && (ui.was_clicked(reset_eid) || (key_act && ui.is_focused(reset_eid)));
    let wheel_dy = ui.wheel_delta_y();
    let vp_b = ui.bounds_of(vp_eid);

    var phase: i64 = 0;
    var has_fresh = false;
    var got_new_last = false;
    var is_failed = false;
    var raw_pull: f32 = 0.0;
    var dist: f32 = 0.0;
    var row_frac: f32 = 1.0;
    var notice_alpha: f32 = 0.0;
    var sub_t: f32 = 1.0;
    var ticker: f32 = 0.0;
    var vp_scroll_y: f32 = 0.0;

    // Read viewport scroll position & apply viewport keyboard scroll (Up/Down/PageUp/PageDown/Home/End)
    {
        let vst .= ui.state_of(vp_eid);
        if ui.is_focused(vp_eid) {
            let vp_h = if vp_b.size.height > 1.0 { vp_b.size.height } else { 327.0 };
            if ui.key_pressed_named("Up") { vst.scroll_y = max(0.0, vst.scroll_y - 30.0); }
            else if ui.key_pressed_named("Down") { vst.scroll_y += 30.0; }
            else if ui.key_pressed_named("PageUp") { vst.scroll_y = max(0.0, vst.scroll_y - vp_h * 0.9); }
            else if ui.key_pressed_named("PageDown") { vst.scroll_y += vp_h * 0.9; }
            else if ui.key_pressed_named("Home") { vst.scroll_y = 0.0; }
            else if ui.key_pressed_named("End") { vst.scroll_y = 2000.0; }
        }
        vp_scroll_y = vst.scroll_y;
    }
    let at_top = vp_scroll_y <= 0.5;

    // Read auxiliary states in separate non-overlapping blocks
    var refresh_calls_f: f32 = 0.0;
    var wh_pull_active = false;
    var wh_idle_age: f32 = 9999.0;
    var wh_cool_age: f32 = 9999.0;
    var dr_active = false;
    var dr_axis: i64 = 0;
    var dr_start_x: f32 = 0.0;
    var dr_start_y: f32 = 0.0;

    {
        let ax .= ui.state_of(aux_eid);
        if !ax.initialized {
            ax.initialized = true;
            ax.bool_val = sr.failed;
            ax.int_val = 0;
            ax.float_val = 0.0;
        }
        is_failed = ax.bool_val;
        got_new_last = ax.int_val != 0;
        refresh_calls_f = ax.float_val;
    }
    {
        let wh .= ui.state_of(wheel_eid);
        wh_pull_active = wh.bool_val;
        wh_idle_age = wh.clock.age(false);
        wh_cool_age = wh.clock2.age(false);
    }
    {
        let dr .= ui.state_of(drag_eid);
        dr_active = dr.bool_val;
        dr_axis = dr.int_val;
        dr_start_x = dr.float_val;
        dr_start_y = dr.float_val2;
    }

    var wh_set_cool = false;
    var wh_restart_idle = false;
    var wh_stop_idle = false;
    var sub_anim_dir: i64 = 0; // 1=old->fresh, 2=fresh->old

    {
        let st .= ui.state_of(root_eid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = phase_to_i64(sr.phase);
            st.bool_val = sr.has_fresh;
            st.float_val = 0.0;
            st.primary_slide = kui_ui::slide_new(0.0);
            st.secondary_slide = kui_ui::slide_new(1.0);
            st.hover_slide = kui_ui::slide_new(0.0);
        }

        phase = st.int_val;
        has_fresh = st.bool_val;
        raw_pull = st.float_val;

        if clicked_reset && has_fresh && phase != 2 {
            has_fresh = false;
            st.bool_val = false;
            got_new_last = false;
            is_failed = false;
            phase = 0;
            st.int_val = 0;
            st.primary_slide.duration(0.0, 0.30, reduced);
            sub_anim_dir = 2;
        }

        if clicked_refresh && phase != 2 {
            phase = 2;
            st.int_val = 2;
            raw_pull = 0.0;
            st.float_val = 0.0;
            is_failed = false;
            refresh_calls_f += 1.0;
            st.clock.restart(false);
            st.primary_slide.duration(sr.threshold + 32.0, 0.29, reduced);
        }

        // Escape cancels an active pull gesture
        if phase == 1 && ui.key_pressed_named("Escape") {
            phase = 0;
            st.int_val = 0;
            raw_pull = 0.0;
            st.float_val = 0.0;
            dr_active = false;
            wh_pull_active = false;
            wh_stop_idle = true;
            st.primary_slide.duration(0.0, 0.36, reduced);
        }

        // Direct pull drag on viewport (ONLY when at_top and vertical delta > 5px)
        if phase != 2 {
            let md_x, md_y, md_hit = mouse_down_pos_in(ui, vp_b);
            if !dr_active && at_top && md_hit {
                dr_active = true;
                dr_axis = 0;
                dr_start_x = md_x;
                dr_start_y = md_y;
            }
            if dr_active {
                var released = !ui.mouse_down_left;
                var ei: i64 = 0;
                while ei < ui.events.len {
                    let uev = ui.events[ei];
                    if uev.kind == kui_ui::UiEventKind.MouseMove {
                        let dx = uev.x - dr_start_x;
                        let dy = uev.y - dr_start_y;
                        if dr_axis == 0 && (abs(dx) > 5.0 || abs(dy) > 5.0) {
                            dr_axis = if dy > 5.0 && abs(dy) > abs(dx) { 1 } else { 2 };
                        }
                        if dr_axis == 1 {
                            phase = 1;
                            st.int_val = 1;
                            raw_pull = max(0.0, dy);
                            st.float_val = raw_pull;
                            st.primary_slide.reset(resisted(raw_pull, sr.threshold));
                        }
                    } else if uev.kind == kui_ui::UiEventKind.MouseUp {
                        released = true;
                    }
                    ei += 1;
                }
                if released {
                    let was_pull = dr_axis == 1;
                    dr_active = false;
                    dr_axis = 0;
                    if was_pull && phase == 1 {
                        if resisted(raw_pull, sr.threshold) >= sr.threshold {
                            phase = 2;
                            st.int_val = 2;
                            raw_pull = 0.0;
                            st.float_val = 0.0;
                            is_failed = false;
                            refresh_calls_f += 1.0;
                            st.clock.restart(false);
                            st.primary_slide.duration(sr.threshold + 32.0, 0.29, reduced);
                        } else {
                            phase = 0;
                            st.int_val = 0;
                            raw_pull = 0.0;
                            st.float_val = 0.0;
                            st.primary_slide.duration(0.0, 0.36, reduced);
                        }
                    }
                }
            } else if ui.is_hovered(vp_eid) && abs(wheel_dy) > 0.1 {
                if !at_top {
                    wh_set_cool = true;
                } else if wheel_dy > 0.0 && wh_cool_age >= WHEEL_RELEASE {
                    phase = 1;
                    st.int_val = 1;
                    raw_pull = max(0.0, raw_pull + wheel_dy);
                    st.float_val = raw_pull;
                    wh_pull_active = true;
                    wh_restart_idle = true;
                    st.primary_slide.reset(resisted(raw_pull, sr.threshold));
                }
            }

            if wh_pull_active && phase == 1 {
                if wh_idle_age >= WHEEL_RELEASE {
                    wh_pull_active = false;
                    wh_stop_idle = true;
                    if resisted(raw_pull, sr.threshold) >= sr.threshold {
                        phase = 2;
                        st.int_val = 2;
                        raw_pull = 0.0;
                        st.float_val = 0.0;
                        is_failed = false;
                        refresh_calls_f += 1.0;
                        st.clock.restart(false);
                        st.primary_slide.duration(sr.threshold + 32.0, 0.29, reduced);
                    } else {
                        phase = 0;
                        st.int_val = 0;
                        raw_pull = 0.0;
                        st.float_val = 0.0;
                        st.primary_slide.duration(0.0, 0.36, reduced);
                    }
                } else {
                    ui.request_animation_frame();
                }
            }
        }

        // Async refresh lifecycle (honors 910ms even under reduced motion!)
        let age = st.clock.age(false);
        if phase == 2 && !sr.host_controlled {
            if age >= 0.91 {
                phase = 3;
                st.int_val = 3;
                if !has_fresh {
                    has_fresh = true;
                    st.bool_val = true;
                    got_new_last = true;
                    st.secondary_slide.reset(0.0);
                    st.secondary_slide.duration(1.0, 0.39, reduced);
                    sub_anim_dir = 1;
                } else {
                    got_new_last = false;
                }
                st.clock.restart(false);
                st.primary_slide.duration(52.0, 0.26, reduced);
            } else {
                ui.request_animation_frame();
            }
        } else if phase == 3 {
            if age >= 1.15 {
                phase = 4;
                st.int_val = 4;
                st.primary_slide.duration(0.0, 0.34, reduced);
            } else {
                ui.request_animation_frame();
            }
        }

        // Reduced-motion notice alpha fade (0.13s)
        let want_notice: f32 = if reduced && (phase == 2 || phase == 3) { 1.0 } else { 0.0 };
        st.hover_slide.duration(want_notice, 0.13, false);
        let na, na_act = st.hover_slide.value(false);
        notice_alpha = kui_ui::clamp01(na);

        let dv, d_act = st.primary_slide.value(reduced);
        let rv, r_act = st.secondary_slide.value(reduced);
        dist = if reduced { 0.0 } else { max(0.0, dv) };
        row_frac = kui_ui::clamp01(rv);

        if phase == 4 && !d_act && (!reduced || notice_alpha <= 0.01) {
            phase = 0;
            st.int_val = 0;
        }
        if d_act || r_act || na_act || phase == 2 || phase == 3 {
            ui.request_animation_frame();
        }
        ticker = if reduced { 0.0 } else { age - floor(age / 2.0) * 2.0 };
    }

    // Write back auxiliary states in separate non-overlapping blocks
    {
        let ax .= ui.state_of(aux_eid);
        ax.bool_val = is_failed;
        ax.int_val = if got_new_last { 1 } else { 0 };
        ax.float_val = refresh_calls_f;
    }
    {
        let wh .= ui.state_of(wheel_eid);
        wh.bool_val = wh_pull_active;
        if wh_set_cool { wh.clock2.restart(false); }
        if wh_restart_idle { wh.clock.restart(false); }
        if wh_stop_idle { wh.clock.stop(); }
    }
    {
        let dr .= ui.state_of(drag_eid);
        dr.bool_val = dr_active;
        dr.int_val = dr_axis;
        dr.float_val = dr_start_x;
        dr.float_val2 = dr_start_y;
    }
    {
        let sb .= ui.state_of(sub_eid);
        if !sb.initialized {
            sb.initialized = true;
            sb.bool_val = has_fresh;
            sb.primary_slide = kui_ui::slide_new(1.0);
        }
        if sub_anim_dir == 1 {
            sb.primary_slide.reset(0.0);
            sb.primary_slide.duration(1.0, 0.25, reduced);
            sb.bool_val = false;
        } else if sub_anim_dir == 2 {
            sb.primary_slide.reset(0.0);
            sb.primary_slide.duration(1.0, 0.25, reduced);
            sb.bool_val = true;
        }
        let sv, s_act = sb.primary_slide.value(reduced);
        sub_t = kui_ui::clamp01(sv);
        if s_act { ui.request_animation_frame(); }
    }
    sr.refresh_calls = refresh_calls_f as i64;

    sr.phase = phase_from_i64(phase);
    sr.has_fresh = has_fresh;
    sr.got_new_last = got_new_last;
    sr.failed = is_failed;

    let busy = phase == 2;
    let is_result = phase == 3 || phase == 4;
    let status_txt: const u8[:] = if busy {
        kui::tr(ui, "Refreshing", "正在刷新")
    } else if is_result {
        if is_failed {
            kui::tr(ui, sr.error_label_en, sr.error_label_zh)
        } else if got_new_last {
            kui::tr(ui, "3 new updates", "3 条新动态")
        } else {
            kui::tr(ui, sr.done_label_en, sr.done_label_zh)
        }
    } else if phase == 1 && resisted(raw_pull, sr.threshold) >= sr.threshold {
        kui::tr(ui, "Release to refresh", "松手刷新")
    } else {
        kui::tr(ui, "Pull to refresh", "下拉刷新")
    };

    let cur_sub_txt = if has_fresh {
        kui::tr(ui, "Updated just now", "刚刚更新")
    } else {
        kui::tr(ui, sr.subtitle_en, sr.subtitle_zh)
    };
    let prev_sub_txt = if has_fresh {
        kui::tr(ui, sr.subtitle_en, sr.subtitle_zh)
    } else {
        kui::tr(ui, "Updated just now", "刚刚更新")
    };

    // Animated subtitle (±7px vertical slide + opacity crossfade over 0.25s)
    var sub_slot = kui_ui::div(ui).relative().h(17.0).overflow_hidden();
    if sub_t < 0.999 && !reduced {
        sub_slot = sub_slot.child(
            kui_ui::div(ui)
                .absolute().left(0.0).top(-7.0 * sub_t).opacity(1.0 - sub_t)
                .child(kui_ui::text_el(ui, prev_sub_txt).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        );
    }
    sub_slot = sub_slot.child(
        kui_ui::div(ui)
            .relative().top(if reduced { 0.0 } else { 7.0 * (1.0 - sub_t) }).opacity(if reduced { 1.0 } else { sub_t })
            .child(kui_ui::text_el(ui, cur_sub_txt).text_size(12.0).text_color(p.faint).whitespace_nowrap())
    );

    var refresh_btn = kui_ui::div(ui)
        .id_u64(act_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, sr.refresh_label_en, sr.refresh_label_zh))
        .aria_description(if busy { kui::tr(ui, "Refreshing", "正在刷新") } else { "" })
        .tab_index(0)
        .focus_ring(p.focus)
        .flex_none()
        .size(36.0)
        .rounded(r_md)
        .border_1()
        .border_color(p.line)
        .bg(if ui.is_hovered(act_eid) { p.hover } else { p.panel })
        .flex_row()
        .items_center()
        .justify_center()
        .child(paint_refresh_mark(ui, p.secondary, if busy { ticker * 1.5 } else { 0.0 }));
    if !busy { refresh_btn = refresh_btn.cursor_pointer(); }

    let header = kui_ui::div(ui)
        .w_full()
        .h(65.0)
        .flex_none()
        .pl(20.0)
        .pr(16.0)
        .bg(p.panel)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(0.0)
                .flex_col()
                .gap(2.0)
                .child(
                    kui_ui::div(ui)
                        .role(kgpui::Role.Heading)
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, sr.title_en, sr.title_zh))
                                .text_size(16.0).font_medium().text_color(p.ink).truncate()
                        )
                )
                .child(sub_slot)
        )
        .child(refresh_btn);

    let progress = kui_ui::clamp01(resisted(raw_pull, sr.threshold) / sr.threshold);
    let reduced_notice = reduced && notice_alpha > 0.01;
    let show_ind = if reduced { reduced_notice } else { dist > 10.0 };
    let ind_op: f32 = if !show_ind { 0.0 } else if reduced { notice_alpha } else { kui_ui::clamp01(dist / 32.0) };

    var indicator = kui_ui::div(ui)
        .absolute()
        .left(0.0)
        .right(0.0)
        .top(0.0)
        .h(if reduced { 34.0 } else { dist })
        .flex_col()
        .items_center()
        .justify_center()
        .gap(5.0)
        .opacity(ind_op);
    if reduced_notice {
        indicator = indicator.bg(p.stage).border_b_1().border_color(p.line);
    }

    if !is_result {
        let part: f32 = if busy { 0.40 } else { progress };
        let cyc = ticker - floor(ticker);
        let left_f: f32 = if busy { (1.0 - abs(2.0 * cyc - 1.0)) * (1.0 - part) } else { (1.0 - part) * 0.5 };
        var bar = kui_ui::div(ui)
            .w(72.0)
            .h(2.0)
            .rounded_full()
            .bg(p.line.blend(p.faint.opacity(0.25)))
            .overflow_hidden()
            .flex_row();
        if left_f > 0.001 {
            bar = bar.child(kui_ui::div(ui).w_pct(left_f).h_full());
        }
        bar = bar.child(kui_ui::div(ui).w_pct(part).h_full().rounded_full().bg(p.secondary));
        indicator = indicator.child(bar);
    }

    let st_ink = if is_result && is_failed { p.danger } else { p.secondary };
    var st_line = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(4.0);
    if is_result {
        let g = if is_failed { kui::Glyph.Alert } else { kui::Glyph.Check };
        st_line = st_line.child(kui::glyph_icon(ui, g, 12.0, st_ink));
    }
    st_line = st_line.child(
        kui_ui::text_el(ui, status_txt)
            .text_size(12.0)
            .text_color(st_ink)
            .whitespace_nowrap()
    );
    indicator = indicator.child(st_line);

    let incoming_rows = default_incoming_rows();
    let existing_rows = default_existing_rows();

    let row_spread: f32 = if phase == 1 { min(1.4, dist / sr.threshold) * 6.0 } else { 0.0 };
    var list_el = kui_ui::div(ui)
        .role(kgpui::Role.List)
        .aria_label(kui::tr(ui, sr.title_en, sr.title_zh))
        .w_full()
        .px_pad(20.0)
        .pt(4.0)
        .pb(12.0)
        .flex_col()
        .gap(row_spread);

    if sr.items.len > 0 {
        var idx_i: i64 = 0;
        while idx_i < sr.items.len {
            let item_el = paint_feed_row(ui, sr.items[idx_i], p, r_md);
            list_el = list_el.child(item_el);
            idx_i += 1;
        }
    } else {
        if has_fresh {
            var i: i64 = 0;
            while i < 3 {
                let item_el = paint_feed_row(ui, incoming_rows[i], p, r_md);
                var wrap = kui_ui::div(ui)
                    .w_full()
                    .relative()
                    .overflow_hidden()
                    .top(-6.0 * (1.0 - row_frac))
                    .opacity(row_frac)
                    .child(item_el);
                if row_frac < 0.995 {
                    let est_h: f32 = if i == 0 { 92.0 } else { 66.0 };
                    wrap = wrap.h(max(1.0, est_h * row_frac));
                }
                list_el = list_el.child(wrap);
                i += 1;
            }
        }
        var j: i64 = 0;
        while j < 7 {
            list_el = list_el.child(paint_feed_row(ui, existing_rows[j], p, r_md));
            j += 1;
        }
    }

    var viewport = kui_ui::div(ui)
        .id_u64(vp_eid)
        .role(kgpui::Role.Region)
        .aria_label(kui::tr(ui, sr.title_en, sr.title_zh))
        .tab_index(0)
        .focus_ring(p.focus)
        .absolute()
        .left(0.0)
        .right(0.0)
        .top(dist)
        .bottom(0.0)
        .bg(p.panel)
        .overflow_y_scroll()
        .cursor_grab()
        .child(list_el);
    if dist > 0.5 {
        viewport = viewport.rounded_tl(r_md).rounded_tr(r_md);
    }

    // CRITICAL REDUCED-MOTION Z-ORDER FIX:
    // Render indicator AFTER viewport (on top) when reduced_notice is true so viewport doesn't cover it!
    var body_wrap = kui_ui::div(ui)
        .relative()
        .w_full()
        .flex_1()
        .min_h(0.0)
        .overflow_hidden();
    if reduced_notice {
        body_wrap = body_wrap.child(viewport).child(indicator);
    } else {
        body_wrap = body_wrap.child(indicator).child(viewport);
    }

    let panel_w = min(376.0, max(240.0, ui.viewport_w - 16.0));
    let panel = kui_ui::div(ui)
        .id_u64(root_eid)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, sr.title_en, sr.title_zh))
        .relative()
        .w(panel_w)
        .max_w(376.0)
        .h(392.0)
        .flex_none()
        .rounded(r_md)
        .border_1()
        .border_color(p.line)
        .bg(p.stage)
        .overflow_hidden()
        .flex_col()
        .child(header)
        .child(body_wrap)
        .child(
            kui_ui::div(ui)
                .id("stretch-refresh-announcement")
                .role(kgpui::Role.Status)
                .aria_label(status_txt)
                .absolute().size(1.0).overflow_hidden()
        );

    var outer = kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .px_pad(8.0)
        .py_pad(20.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(12.0)
        .child(panel);

    if show_reset {
        let reset_lbl = kui::tr(ui, "Reset", "重置");
        var reset_btn = kui_ui::div(ui)
            .id_u64(reset_eid)
            .role(kgpui::Role.Button)
            .aria_label(reset_lbl)
            .disabled(!has_fresh)
            .tab_index(if has_fresh { 0 } else { -1 })
            .focus_ring(p.focus)
            .flex_none()
            .h(34.0)
            .px_pad(12.0)
            .rounded(r_md)
            .border_1()
            .border_color(p.line)
            .bg(if has_fresh && ui.is_hovered(reset_eid) { p.hover } else { kui_ui::transparent_black() })
            .opacity(if has_fresh { 1.0 } else { 0.48 })
            .flex_row()
            .items_center()
            .child(
                kui_ui::text_el(ui, reset_lbl)
                    .text_size(14.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap()
            );
        if has_fresh { reset_btn = reset_btn.cursor_pointer(); }
        outer = outer.child(reset_btn);
    }

    outer
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    var sr = new("stretch-refresh");
    render(sr, ui, true)
}
