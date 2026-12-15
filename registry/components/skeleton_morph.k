// Measured skeleton blocks that resolve in place into host-provided content.
// Direct pure-K port of upstream KUI `registry/src/components/skeleton_morph.rs`
// and `apps/story/src/extra_story/skeleton_morph.rs`.

namespace kui_skeleton_morph;

import std;
import math;
import kgpui;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

let STAGGER: f32 = 0.04;
let BLOCK_SECONDS: f32 = 0.34;
let REDUCED_SECONDS: f32 = 0.13;
let DEG2RAD: f32 = 0.0174532925;

enum MorphRadius {
    Theme,
    Fixed,
    Circle,
}

fn critical_progress(age: f32, dur: f32) -> f32 {
    if age >= dur { return 1.0; }
    let x = max(0.0, age / max(0.0001, dur)) * 7.5;
    1.0 - (1.0 + x) * exp(-x)
}

struct MorphBlock {
    id: const u8[:] = "block",
    width: f32 = 0.0,
    full_w: bool = true,
    height: f32 = 0.0,
    has_height: bool = false,
    radius: MorphRadius = MorphRadius.Theme,
    fixed_radius: f32 = 0.0,
    lines: i64 = 0,
    line_height: f32 = 20.0,
    role: kgpui::Role = kgpui::Role.Group,
    has_role: bool = false,
    flex_1: bool = false,
}

fn block_new(id: const u8[:]) -> MorphBlock {
    MorphBlock { id: id, .. }
}

fn with_width(b: MorphBlock, w: f32) -> MorphBlock {
    MorphBlock { width: max(0.0, w), full_w: false, ..b }
}

fn with_height(b: MorphBlock, h: f32) -> MorphBlock {
    MorphBlock { height: max(0.0, h), has_height: true, ..b }
}

fn with_radius(b: MorphBlock, r: MorphRadius, fixed_px: f32 = 0.0) -> MorphBlock {
    MorphBlock { radius: r, fixed_radius: max(0.0, fixed_px), ..b }
}

fn with_lines(b: MorphBlock, lines: i64) -> MorphBlock {
    MorphBlock { lines: max(1, lines), ..b }
}

fn with_line_height(b: MorphBlock, lh: f32) -> MorphBlock {
    if !is_finite(lh) || lh <= 0.0 { return b; }
    MorphBlock { line_height: lh, ..b }
}

fn with_role(b: MorphBlock, role: kgpui::Role) -> MorphBlock {
    MorphBlock { role: role, has_role: true, ..b }
}

fn with_flex_1(b: MorphBlock) -> MorphBlock {
    MorphBlock { flex_1: true, ..b }
}

fn placeholder_height(b: const MorphBlock&) -> f32 {
    if b.has_height { return b.height; }
    if b.lines > 0 { return b.line_height * b.lines; }
    12.0
}

struct SkeletonMorph {
    id: const u8[:] = "skeleton-morph",
    loading: bool = true,
    stagger: f32 = STAGGER,
    loading_label: const u8[:] = "",
    role: kgpui::Role = kgpui::Role.Group,
    visible: bool = true,
    padding: f32 = 0.0,
    changed_secs: f64 = 0.0,
    reveal_secs: f64 = 0.0,
    has_reveal: bool = false,
    target_height: f32 = 0.0,
    has_target_height: bool = false,
    height_slide: kui_ui::Slide = kui_ui::Slide {},
    epoch: i64 = 0,
}

fn new(id: const u8[:], loading: bool = true) -> SkeletonMorph {
    let now = kui_ui::now_secs();
    SkeletonMorph {
        id: id,
        loading: loading,
        stagger: STAGGER,
        loading_label: "",
        role: kgpui::Role.Group,
        visible: true,
        padding: 0.0,
        changed_secs: now,
        reveal_secs: 0.0,
        has_reveal: false,
        target_height: 0.0,
        has_target_height: false,
        height_slide: kui_ui::slide_new(0.0),
        epoch: 0,
    }
}

fn with_stagger(sm: SkeletonMorph, stagger: f32) -> SkeletonMorph {
    if !is_finite(stagger) || stagger < 0.0 { return sm; }
    SkeletonMorph { stagger: stagger, ..sm }
}

fn with_loading_label(sm: SkeletonMorph, label: const u8[:]) -> SkeletonMorph {
    SkeletonMorph { loading_label: label, ..sm }
}

fn with_card_role(sm: SkeletonMorph, role: kgpui::Role) -> SkeletonMorph {
    SkeletonMorph { role: role, ..sm }
}

fn with_padding(sm: SkeletonMorph, padding: f32) -> SkeletonMorph {
    SkeletonMorph { padding: max(0.0, padding), ..sm }
}

fn with_visibility(sm: SkeletonMorph, visible: bool) -> SkeletonMorph {
    SkeletonMorph { visible: visible, ..sm }
}

fn is_loading(sm: const SkeletonMorph&) -> bool {
    sm.loading
}

fn set_loading(sm: SkeletonMorph&, loading: bool) {
    if sm.loading == loading { return; }
    let now = kui_ui::now_secs();
    sm.loading = loading;
    sm.changed_secs = now;
    if loading {
        sm.has_reveal = false;
        sm.has_target_height = false;
        sm.target_height = 0.0;
        sm.epoch += 1;
    } else {
        sm.has_reveal = true;
        sm.reveal_secs = now;
    }
}

struct MorphCtx {
    root_eid: u64 = 0,
    epoch: i64 = 0,
    loading: bool = true,
    has_reveal: bool = false,
    reveal_age: f32 = 0.0,
    pulse: f32 = 1.0,
    stagger: f32 = STAGGER,
    reduced: bool = false,
    ink: kgpui::Hsla = kgpui::Hsla {},
    radius: f32 = 6.0,
    index: i64 = 0,
    running: bool = false,
}

fn begin_layout(sm: SkeletonMorph&, ui: kui_ui::Ui&) -> MorphCtx {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    var pulse: f32 = 1.0;
    if sm.loading && !reduced {
        let age = max(0.0, (now - sm.changed_secs) as f32);
        let cyc = (age / 2.8) - floor(age / 2.8);
        let fade = (1.0 - cos(cyc * 6.2831853)) * 0.5;
        pulse = 1.0 - 0.45 * fade * fade;
    }
    let reveal_age = if sm.has_reveal { max(0.0, (now - sm.reveal_secs) as f32) } else { 10.0 };
    MorphCtx {
        root_eid: kui_ui::eid_hash(sm.id),
        epoch: sm.epoch,
        loading: sm.loading,
        has_reveal: sm.has_reveal,
        reveal_age: reveal_age,
        pulse: pulse,
        stagger: sm.stagger,
        reduced: reduced,
        ink: p.line,
        radius: r_surf,
        index: 0,
        running: false,
    }
}

fn next_is_skeleton(ctx: const MorphCtx&) -> bool {
    let delay: f32 = if ctx.reduced { 0.0 } else { ctx.stagger * ctx.index };
    let elapsed: f32 = if ctx.has_reveal { ctx.reveal_age - delay } else { 10.0 };
    let waiting = ctx.has_reveal && elapsed < 0.0;
    ctx.loading || waiting
}

fn render_placeholder_sized(
    ui: kui_ui::Ui&,
    w_px: f32,
    full_w: bool,
    h_px: f32,
    lines: i64,
    rad_kind: MorphRadius,
    fixed_rad: f32,
    theme_rad: f32,
    ink: kgpui::Hsla,
) -> kui_ui::El {
    let count: i64 = max(1, lines);
    let row_h = max(1.0, h_px / count);
    let bar_h = if lines > 0 { row_h * 0.6 } else { row_h };
    let base_rad = match rad_kind {
        Theme => theme_rad,
        Fixed => max(0.0, fixed_rad),
        Circle => bar_h * 0.5,
    };

    var box = kui_ui::div(ui)
        .h(h_px)
        .flex_col()
        .justify_around();
    if full_w {
        box = box.w_full();
    } else {
        box = box.w(w_px);
    }

    var i: i64 = 0;
    while i < count {
        let is_last_multi = count > 1 && i + 1 == count;
        let eff_w = if full_w {
            if is_last_multi { max(bar_h, w_px * 0.62) } else { max(bar_h, w_px) }
        } else {
            if is_last_multi { w_px * 0.62 } else { w_px }
        };
        let rad = if full_w && w_px <= 0.0 {
            min(base_rad, bar_h * 0.5)
        } else {
            min(base_rad, min(eff_w * 0.5, bar_h * 0.5))
        };
        var bar = kui_ui::div(ui)
            .h(bar_h)
            .rounded(rad)
            .bg(ink);
        if is_last_multi {
            bar = bar.w_pct(0.62);
        } else {
            bar = bar.w_full();
        }
        box = box.child(bar);
        i += 1;
    }
    box
}

fn render_placeholder(
    ui: kui_ui::Ui&,
    w_px: f32,
    full_w: bool,
    h_px: f32,
    lines: i64,
    rad_kind: MorphRadius,
    fixed_rad: f32,
    theme_rad: f32,
    ink: kgpui::Hsla,
) -> kui_ui::El {
    render_placeholder_sized(ui, w_px, full_w, h_px, lines, rad_kind, fixed_rad, theme_rad, ink)
}

// Placeholder-only step when `next_is_skeleton(ctx)` is true (host skips building actual content).
fn block_placeholder(ctx: MorphCtx&, ui: kui_ui::Ui&, blk: MorphBlock) -> kui_ui::El {
    let idx = ctx.index;
    ctx.index = ctx.index + 1;
    let delay: f32 = if ctx.reduced { 0.0 } else { ctx.stagger * idx };
    let elapsed: f32 = if ctx.has_reveal { ctx.reveal_age - delay } else { 10.0 };
    let waiting = ctx.has_reveal && elapsed < 0.0;
    if waiting { ctx.running = true; }

    let h_px = placeholder_height(blk);
    let blk_eid = kui_ui::eid_child(ctx.root_eid, blk.id);
    let measured = ui.bounds_of(blk_eid).size;
    {
        let bs .= ui.state_of(blk_eid);
        if measured.width > 0.5 && measured.height > 0.5 {
            bs.float_val = measured.width;
            bs.float_val2 = measured.height;
            bs.int_val = ctx.epoch;
            bs.bool_val = true;
        } else if bs.int_val != ctx.epoch {
            bs.float_val = if blk.full_w { 0.0 } else { blk.width };
            bs.float_val2 = h_px;
            bs.int_val = ctx.epoch;
            bs.bool_val = !blk.full_w;
        }
    }

    let eff_w = if blk.full_w { measured.width } else { blk.width };
    let skel = render_placeholder_sized(
        ui, eff_w, blk.full_w, h_px, blk.lines, blk.radius, blk.fixed_radius, ctx.radius,
        ctx.ink.opacity(ctx.pulse),
    );
    var wrap = kui_ui::div(ui)
        .id_u64(blk_eid)
        .relative()
        .min_w_0()
        .flex_none();
    if blk.flex_1 { wrap = wrap.flex_1(); }
    if blk.full_w { wrap = wrap.w_full(); } else { wrap = wrap.w(blk.width); }
    wrap.h(h_px).child(skel)
}

// Resolve step when `!next_is_skeleton(ctx)` — host builds `actual` only once revealed.
fn block_resolve(ctx: MorphCtx&, ui: kui_ui::Ui&, blk: MorphBlock, actual: kui_ui::El) -> kui_ui::El {
    let idx = ctx.index;
    ctx.index = ctx.index + 1;
    let delay: f32 = if ctx.reduced { 0.0 } else { ctx.stagger * idx };
    let elapsed: f32 = if ctx.has_reveal { ctx.reveal_age - delay } else { 10.0 };

    let vis_dur: f32 = if ctx.reduced { REDUCED_SECONDS } else { 0.16 };
    let u = kui_ui::clamp01(elapsed / vis_dur);
    let visible: f32 = if ctx.has_reveal { 1.0 - (1.0 - u) * (1.0 - u) } else { 1.0 };

    let blk_eid = kui_ui::eid_child(ctx.root_eid, blk.id);
    var outer = kui_ui::div(ui)
        .id_u64(blk_eid)
        .relative()
        .min_w_0()
        .flex_none()
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .opacity(visible)
                .child(actual)
        );
    if blk.flex_1 { outer = outer.flex_1(); }
    if blk.full_w { outer = outer.w_full(); }
    if blk.has_role { outer = outer.role(blk.role); }

    let morph_dur: f32 = if ctx.reduced { REDUCED_SECONDS } else { BLOCK_SECONDS };
    if ctx.has_reveal && elapsed < morph_dur {
        ctx.running = true;
        let faded = if ctx.reduced { visible } else { critical_progress(elapsed, 0.29) };
        let geom_t = if ctx.reduced { 1.0 } else { critical_progress(elapsed, BLOCK_SECONDS) };

        let cur_bounds = ui.bounds_of(blk_eid).size;
        var from_w = if blk.full_w { cur_bounds.width } else { blk.width };
        var from_h = placeholder_height(blk);
        {
            let bs .= ui.state_of(blk_eid);
            if bs.bool_val && bs.int_val == ctx.epoch && bs.float_val > 0.5 && bs.float_val2 > 0.5 {
                from_w = bs.float_val;
                from_h = bs.float_val2;
            }
        }
        let to_w = if cur_bounds.width > 0.5 { cur_bounds.width } else { from_w };
        let to_h = if cur_bounds.height > 0.5 { cur_bounds.height } else { from_h };
        let morphed_w = from_w + (to_w - from_w) * geom_t;
        let morphed_h = from_h + (to_h - from_h) * geom_t;
        let use_full = morphed_w <= 0.5 && blk.full_w;

        let overlay = render_placeholder_sized(
            ui, max(1.0, morphed_w), use_full, max(1.0, morphed_h),
            blk.lines, blk.radius, blk.fixed_radius, ctx.radius,
            ctx.ink.opacity(max(0.0, 1.0 - faded)),
        );
        outer = outer.child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .left(0.0)
                .child(overlay)
        );
    }
    outer
}

// Backwards-compatible eager helper.
fn morph_block(
    ctx: MorphCtx&,
    ui: kui_ui::Ui&,
    w_px: f32,
    full_w: bool,
    h_px: f32,
    lines: i64,
    rad_kind: MorphRadius,
    fixed_rad: f32,
    actual: kui_ui::El,
) -> kui_ui::El {
    let blk = MorphBlock {
        id: "blk",
        width: w_px,
        full_w: full_w,
        height: h_px,
        has_height: true,
        radius: rad_kind,
        fixed_radius: fixed_rad,
        lines: lines,
        line_height: if lines > 0 { h_px / lines } else { 20.0 },
        role: kgpui::Role.Group,
        has_role: false,
        flex_1: false,
    };
    if next_is_skeleton(ctx) {
        return block_placeholder(ctx, ui, blk);
    }
    block_resolve(ctx, ui, blk, actual)
}

fn finish_layout(sm: SkeletonMorph&, ctx: MorphCtx&, ui: kui_ui::Ui&, content: kui_ui::El) -> kui_ui::El {
    let reduced = ctx.reduced;
    let root_eid = kui_ui::eid_hash(sm.id);
    let clip_eid = kui_ui::eid_child(root_eid, "skeleton-morph-clip");
    let inner_eid = kui_ui::eid_child(root_eid, "skeleton-morph-inner");
    let status_eid = kui_ui::eid_child(root_eid, "skeleton-morph-status");

    let measured_h = ui.bounds_of(inner_eid).size.height;
    let animate = sm.has_reveal && !reduced;
    if measured_h > 0.5 && (!sm.has_target_height || abs(sm.target_height - measured_h) > 0.05) {
        if !sm.has_target_height || !animate {
            sm.height_slide.reset(measured_h);
        } else {
            sm.height_slide.duration(measured_h, BLOCK_SECONDS, reduced);
        }
        sm.target_height = measured_h;
        sm.has_target_height = true;
    }

    var clip_has_h = false;
    var clip_h: f32 = 0.0;
    var moving = false;
    if animate && sm.has_target_height {
        let hv, hm = sm.height_slide.value(reduced);
        clip_has_h = true;
        clip_h = max(0.0, hv);
        moving = hm;
    }

    if sm.has_reveal && !ctx.running && !moving {
        sm.has_reveal = false;
    }
    if sm.visible && ((sm.loading && !reduced) || ctx.running || moving) {
        ui.request_animation_frame();
    }

    var clip = kui_ui::div(ui)
        .id_u64(clip_eid)
        .w_full()
        .flex_col()
        .flex_none()
        .overflow_hidden()
        .child(
            kui_ui::div(ui)
                .id_u64(inner_eid)
                .w_full()
                .flex_none()
                .min_w_0()
                .child(content)
        );
    if clip_has_h {
        clip = clip.h(clip_h);
    }

    var root = kui_ui::div(ui)
        .id(sm.id)
        .role(sm.role)
        .w_full()
        .min_w_0()
        .flex_col();
    if sm.padding > 0.0 {
        root = root.p(sm.padding);
    }
    root = root.child(clip);
    if sm.loading {
        let status_lbl = if sm.loading_label.len > 0 {
            sm.loading_label
        } else {
            kui::tr(ui, "Loading", "正在加载")
        };
        root = root.child(
            kui_ui::div(ui)
                .id_u64(status_eid)
                .role(kgpui::Role.Status)
                .aria_label(status_lbl)
                .size(0.0)
        );
    }
    root
}

fn gradient_avatar_3(ui: kui_ui::Ui&, diam: f32, c0: u32, c1: u32, c2: u32) -> kui_ui::El {
    kui_ui::div(ui)
        .flex_none()
        .size(diam)
        .rounded_full()
        .overflow_hidden()
        .bg_gradient(kui_ui::rgb(c0), kui_ui::rgb(c1).opacity(0.92), 138.0 * DEG2RAD)
        .child(
            kui_ui::div(ui)
                .size_full()
                .rounded_full()
                .bg_gradient(kui_ui::rgb(c2), kui_ui::transparent_black(), 35.0 * DEG2RAD)
        )
}

fn gradient_avatar(ui: kui_ui::Ui&, diam: f32, c0: u32, c1: u32) -> kui_ui::El {
    gradient_avatar_3(ui, diam, c0, c1, c0)
}

struct DemoState {
    inited: bool = false,
    loading: bool = true,
    following: bool = false,
    timer_start: f64 = 0.0,
    profile: SkeletonMorph = SkeletonMorph {},
    payouts: SkeletonMorph = SkeletonMorph {},
}

var demo_slots: DemoState[8] = [DemoState {}; 8];

fn reset_demo_slot(ds: DemoState&, ui: const kui_ui::Ui&) {
    let now = kui_ui::now_secs();
    ds.inited = true;
    ds.loading = true;
    ds.following = false;
    ds.timer_start = now;
    ds.profile = new("skeleton-morph-profile", true)
        .with_loading_label(kui::tr(ui, "Loading profile", "正在加载资料"))
        .with_padding(20.0);
    ds.payouts = new("skeleton-morph-payouts", true)
        .with_loading_label(kui::tr(ui, "Loading recent payouts", "正在加载近期打款"))
        .with_padding(20.0);
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let ds .= demo_slots[slot_idx];

    if kui_ui::begin_demo(ui, "skeleton-morph", true) || !ds.inited {
        reset_demo_slot(ds, ui);
    }
    ds.profile.loading_label = kui::tr(ui, "Loading profile", "正在加载资料");
    ds.payouts.loading_label = kui::tr(ui, "Loading recent payouts", "正在加载近期打款");

    let reload_eid = kui_ui::eid_hash("skeleton-reload");
    let follow_eid = kui_ui::eid_hash("skeleton-morph-follow");

    if ui.was_clicked(follow_eid) {
        ds.following = !ds.following;
    }
    if ui.was_clicked(reload_eid) && !ds.loading {
        ds.loading = true;
        ds.timer_start = kui_ui::now_secs();
        ds.profile.set_loading(true);
        ds.payouts.set_loading(true);
    }

    if ds.loading {
        let elapsed = (kui_ui::now_secs() - ds.timer_start) as f32;
        if elapsed >= 1.42 {
            ds.loading = false;
            ds.profile.set_loading(false);
            ds.payouts.set_loading(false);
        } else {
            // Keep requesting frames even under reduced_motion so the 1.42s timer never deadlocks.
            ui.request_animation_frame();
        }
    }

    // --- Profile card ---
    var ctx1 = begin_layout(ds.profile, ui);

    let b_avatar = block_new("profile-avatar").with_width(52.0).with_height(52.0).with_radius(MorphRadius.Circle);
    let p_avatar = if next_is_skeleton(ctx1) {
        block_placeholder(ctx1, ui, b_avatar)
    } else {
        block_resolve(ctx1, ui, b_avatar, gradient_avatar_3(ui, 52.0, 0x8ee6a3, 0xe35bd5, 0x71c9a6))
    };

    let b_name = block_new("profile-name").with_width(124.0).with_lines(1).with_line_height(20.0);
    let p_name = if next_is_skeleton(ctx1) {
        block_placeholder(ctx1, ui, b_name)
    } else {
        block_resolve(
            ctx1, ui, b_name,
            kui_ui::text_el(ui, kui::tr(ui, "Riley Morgan", "莱利·摩根"))
                .text_size(16.0).line_height(20.0).font_medium().text_color(p.ink),
        )
    };

    let b_role = block_new("profile-role").with_width(164.0).with_lines(1).with_line_height(18.0);
    let p_role = if next_is_skeleton(ctx1) {
        block_placeholder(ctx1, ui, b_role)
    } else {
        block_resolve(
            ctx1, ui, b_role,
            kui_ui::text_el(ui, kui::tr(ui, "Design lead at Northbank", "北岸设计负责人"))
                .text_size(14.0).line_height(18.0).text_color(p.secondary),
        )
    };

    let b_bio = block_new("profile-bio").with_lines(3).with_line_height(20.0);
    let p_bio = if next_is_skeleton(ctx1) {
        block_placeholder(ctx1, ui, b_bio)
    } else {
        block_resolve(
            ctx1, ui, b_bio,
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Designs thoughtful tools for busy teams. Now improving how Northbank plans and shares its work.",
                    "为忙碌的团队设计易用工具，正在改善北岸团队的工作安排和协作体验。",
                ),
            )
            .text_size(14.0).line_height(20.0).text_color(p.secondary),
        )
    };

    let b_stats = block_new("profile-stats").with_width(169.0).with_lines(1).with_line_height(20.0).with_flex_1();
    let p_stats = if next_is_skeleton(ctx1) {
        block_placeholder(ctx1, ui, b_stats)
    } else {
        block_resolve(
            ctx1, ui, b_stats,
            kui_ui::text_el(ui, kui::tr(ui, "2.4k followers · 184 posts", "2.4k 关注者 · 184 条动态"))
                .text_size(14.0).line_height(20.0).text_color(p.secondary),
        )
    };

    let b_action = block_new("profile-action").with_width(90.0).with_height(36.0);
    let p_action = if next_is_skeleton(ctx1) {
        block_placeholder(ctx1, ui, b_action)
    } else {
        let follow_lbl = if ds.following { kui::tr(ui, "Following", "已关注") } else { kui::tr(ui, "Follow", "关注") };
        let tone = if ds.following { kui::Tone.Surface } else { kui::Tone.Primary };
        let prim_bg, _ = kui::tone_colors(p, kui::Tone.Primary);
        let follow_bg = if ds.following {
            if ui.is_hovered(follow_eid) { p.hover } else { p.panel }
        } else {
            if ui.is_hovered(follow_eid) { kui::primary_hover(p, 0.1) } else { prim_bg }
        };
        let btn = kui::face(ui, "skeleton-morph-follow", follow_lbl, 36.0, r_surf, tone)
            .w(90.0)
            .bg(follow_bg)
            .border_1()
            .border_color(if ds.following { p.line } else { kui_ui::transparent_black() })
            .aria_toggled(if ds.following { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .text(follow_lbl);
        block_resolve(ctx1, ui, b_action, btn)
    };

    let profile_body = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(16.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(p_avatar)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .items_start()
                        .gap(2.0)
                        .child(p_name)
                        .child(p_role)
                )
        )
        .child(p_bio)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(10.0)
                .child(p_stats)
                .child(p_action)
        );
    let profile_morph = finish_layout(ds.profile, ctx1, ui, profile_body);

    // --- Payouts card ---
    var ctx2 = begin_layout(ds.payouts, ui);

    let b_ptitle = block_new("payouts-title").with_width(100.0).with_lines(1).with_line_height(20.0).with_role(kgpui::Role.Heading);
    let pay_title = if next_is_skeleton(ctx2) {
        block_placeholder(ctx2, ui, b_ptitle)
    } else {
        block_resolve(
            ctx2, ui, b_ptitle,
            kui_ui::text_el(ui, kui::tr(ui, "Recent payouts", "近期打款"))
                .text_size(14.0).line_height(20.0).font_medium().text_color(p.ink),
        )
    };

    let pay_names_en: (const u8[:])[3] = ["Morgan Lee", "Avery Tran", "Noah Kim"];
    let pay_names_zh: (const u8[:])[3] = ["摩根·李", "艾弗里·陈", "诺亚·金"];
    let pay_notes_en: (const u8[:])[3] = ["Paid today", "Paid Sep 22", "Scheduled Sep 30"];
    let pay_notes_zh: (const u8[:])[3] = ["今天已支付", "9 月 22 日支付", "定于 9 月 30 日"];
    let pay_amts: (const u8[:])[3] = ["$1,240", "$860", "$2,115"];
    let pay_c0: u32[3] = [0x66e4bd, 0xa4dc55, 0x8be1e0];
    let pay_c1: u32[3] = [0xed5f9d, 0xc3dc66, 0x3addd1];
    let pay_c2: u32[3] = [0x68deca, 0x7854d4, 0xe28383];
    let av_ids: (const u8[:])[3] = ["pay-av-0", "pay-av-1", "pay-av-2"];
    let nm_ids: (const u8[:])[3] = ["pay-nm-0", "pay-nm-1", "pay-nm-2"];
    let nt_ids: (const u8[:])[3] = ["pay-nt-0", "pay-nt-1", "pay-nt-2"];
    let am_ids: (const u8[:])[3] = ["pay-am-0", "pay-am-1", "pay-am-2"];

    var pay_rows = kui_ui::div(ui).role(kgpui::Role.List).w_full().flex_col().gap(14.0);
    var pi: i64 = 0;
    while pi < 3 {
        let bav = block_new(av_ids[pi]).with_width(36.0).with_height(36.0).with_radius(MorphRadius.Circle);
        let av = if next_is_skeleton(ctx2) {
            block_placeholder(ctx2, ui, bav)
        } else {
            block_resolve(ctx2, ui, bav, gradient_avatar_3(ui, 36.0, pay_c0[pi], pay_c1[pi], pay_c2[pi]))
        };

        let bnm = block_new(nm_ids[pi]).with_width(104.0).with_lines(1).with_line_height(18.0);
        let nm = if next_is_skeleton(ctx2) {
            block_placeholder(ctx2, ui, bnm)
        } else {
            block_resolve(
                ctx2, ui, bnm,
                kui_ui::text_el(ui, kui::tr(ui, pay_names_en[pi], pay_names_zh[pi]))
                    .text_size(14.0).line_height(18.0).text_color(p.ink),
            )
        };

        let bnt = block_new(nt_ids[pi]).with_width(76.0).with_lines(1).with_line_height(16.0);
        let nt = if next_is_skeleton(ctx2) {
            block_placeholder(ctx2, ui, bnt)
        } else {
            block_resolve(
                ctx2, ui, bnt,
                kui_ui::text_el(ui, kui::tr(ui, pay_notes_en[pi], pay_notes_zh[pi]))
                    .text_size(12.0).line_height(16.0).text_color(p.faint),
            )
        };

        let bam = block_new(am_ids[pi]).with_width(44.0).with_lines(1).with_line_height(18.0);
        let am = if next_is_skeleton(ctx2) {
            block_placeholder(ctx2, ui, bam)
        } else {
            block_resolve(
                ctx2, ui, bam,
                kui_ui::text_el(ui, pay_amts[pi])
                    .text_size(14.0).line_height(18.0).text_color(p.ink).whitespace_nowrap(),
            )
        };

        pay_rows = pay_rows.child(
            kui_ui::div(ui)
                .role(kgpui::Role.ListItem)
                .w_full()
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(av)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .items_start()
                        .gap(2.0)
                        .child(nm)
                        .child(nt)
                )
                .child(am)
        );
        pi += 1;
    }

    let payouts_body = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_start()
        .gap(16.0)
        .child(pay_title)
        .child(pay_rows);
    let payouts_morph = finish_layout(ds.payouts, ctx2, ui, payouts_body);

    let stacked = ui.viewport_w < 608.0;
    var slot1 = kui_ui::div(ui)
        .w_full().max_w(312.0).min_w_0()
        .border_1().border_color(p.line).bg(p.panel).rounded(r_surf).overflow_hidden()
        .child(profile_morph);
    var slot2 = kui_ui::div(ui)
        .w_full().max_w(312.0).min_w_0()
        .border_1().border_color(p.line).bg(p.panel).rounded(r_surf).overflow_hidden()
        .child(payouts_morph);
    if !stacked {
        slot1 = slot1.flex_1();
        slot2 = slot2.flex_1();
    }

    var cards_row = if stacked {
        kui_ui::div(ui).w_full().max_w(640.0).flex_col().items_center().gap(16.0)
    } else {
        kui_ui::div(ui).w_full().max_w(640.0).flex_row().items_start().justify_center().gap(16.0)
    };
    cards_row = cards_row.child(slot1).child(slot2);

    let reload_lbl = kui::tr(ui, "Reload", "重新加载");
    let reload_btn = kui::face(ui, "skeleton-reload", reload_lbl, 36.0, r_surf, kui::Tone.Surface)
        .w(if zh { 112.0 } else { 98.0 })
        .border_1()
        .border_color(p.line)
        .bg(if !ds.loading && ui.is_hovered(reload_eid) { p.hover } else { p.panel })
        .opacity(if ds.loading { 0.44 } else { 1.0 })
        .disabled(ds.loading)
        .child(kui::glyph_icon(ui, kui::Glyph.Redo, 14.0, p.secondary))
        .child(kui_ui::text_el(ui, reload_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());

    kui_ui::div(ui)
        .w_full()
        .px_pad(8.0)
        .py_pad(if stacked { 22.0 } else { 32.0 })
        .min_h(if stacked { 0.0 } else { 500.0 })
        .flex_col()
        .items_center()
        .justify_center()
        .gap(22.0)
        .child(cards_row)
        .child(reload_btn)
}
