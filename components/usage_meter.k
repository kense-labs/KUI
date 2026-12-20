// Quota visualization with independently addressable segments.
// Direct pure-K port of upstream KUI `registry/src/components/usage_meter.rs`
// and `apps/story/src/family_story/insights.rs` ("usage-meter").

namespace kui_usage_meter;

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

fn fmt_1dp(v: f32) -> u8[>..] {
    var out: u8[>..] = [];
    var a = v;
    if a < 0.0 {
        out.append("-");
        a = -a;
    }
    let tenths: i64 = (a * 10.0 + 0.5) as i64;
    format(out, tenths / 10, ".", tenths % 10);
    return out;
}

struct Allocation {
    label: u8[..96] = [],
    amount: f32 = 0.0,
    color: kgpui::Hsla = kgpui::Hsla { .. },
}

fn allocation(label: const u8[:], amount: f32, color: kgpui::Hsla) -> Allocation {
    var lbl: u8[..96] = [];
    let n = min(label.len, 96);
    if n > 0 { lbl.append(label[0..n]); }
    return Allocation {
        label: lbl,
        amount: max(0.0, amount),
        color: color,
    };
}

struct UsageMeter {
    id: u8[..96],
    label: u8[..128],
    unit: u8[..32],
    capacity: f32,
    parts: Allocation[>..],
}

fn new(id: const u8[:], label: const u8[:], unit: const u8[:], capacity: f32, parts: const Allocation[:]) -> UsageMeter {
    var mid: u8[..96] = [];
    let n0 = min(id.len, 96);
    if n0 > 0 { mid.append(id[0..n0]); }
    var mlbl: u8[..128] = [];
    let n1 = min(label.len, 128);
    if n1 > 0 { mlbl.append(label[0..n1]); }
    var mu: u8[..32] = [];
    let n2 = min(unit.len, 32);
    if n2 > 0 { mu.append(unit[0..n2]); }
    var dst: Allocation[>..] = [];
    dst.resize(parts.len, Allocation {});
    var i: i64 = 0;
    while i < parts.len {
        dst[i] = parts[i];
        i += 1;
    }
    return UsageMeter {
        id: mid,
        label: mlbl,
        unit: mu,
        capacity: max(0.0, capacity),
        parts: dst,
    };
}

fn set_usage(m: UsageMeter&, ui: kui_ui::Ui&, capacity: f32, parts: const Allocation[:]) {
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    m.capacity = max(0.0, capacity);
    m.parts.resize(parts.len, Allocation {});
    var i: i64 = 0;
    while i < parts.len {
        m.parts[i] = parts[i];
        i += 1;
    }
    let root_eid = kui_ui::eid_hash(m.id);
    {
        let st .= ui.state_of(root_eid);
        st.initialized = true;
        st.int_val = -1; // Rust set_usage clears selected = None
        st.primary_slide.duration(m.capacity, 0.4, reduced);
        st.bool_val = true;
    }
    var j: i64 = 0;
    while j < m.parts.len {
        let seid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "seg-slide"), j);
        let sst .= ui.state_of(seid);
        if !sst.initialized {
            sst.initialized = true;
            sst.primary_slide = kui_ui::slide_new(0.0);
        }
        sst.primary_slide.duration(m.parts[j].amount, 0.4, reduced);
        j += 1;
    }
    ui.request_animation_frame();
}

fn render(m: const UsageMeter&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;

    let root_eid = kui_ui::eid_hash(m.id);

    var selected: i64 = -1;
    var registered = false;
    var cap_shown: f32 = m.capacity;
    {
        let st .= ui.state_of(root_eid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = -1;
            st.primary_slide = kui_ui::slide_new(m.capacity);
            st.bool_val = false;
        }
        selected = st.int_val;
        registered = st.bool_val;
    }

    var idx: i64 = 0;
    while idx < m.parts.len {
        let ceid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "alloc"), idx);
        if ui.was_clicked(ceid) {
            selected = if selected == idx { -1 } else { idx };
        }
        idx += 1;
    }
    let free_eid = kui_ui::eid_child(root_eid, "available-quota");
    if ui.was_clicked(free_eid) {
        let free_idx = m.parts.len;
        selected = if selected == free_idx { -1 } else { free_idx };
    }

    {
        let st .= ui.state_of(root_eid);
        st.int_val = selected;
        st.bool_val = true;
        if abs(st.primary_slide.to - m.capacity) > 0.001 {
            st.primary_slide.duration(m.capacity, 0.4, reduced);
        }
        let cv, c_act = st.primary_slide.value(reduced);
        cap_shown = cv;
        if c_act { ui.request_animation_frame(); }
    }

    var shown: f32[>..] = [];
    var sum: f32 = 0.0;
    var target_sum: f32 = 0.0;
    var i: i64 = 0;
    while i < m.parts.len {
        let amt = m.parts[i].amount;
        target_sum = target_sum + amt;
        let seid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "seg-slide"), i);
        var val: f32 = amt;
        {
            let st .= ui.state_of(seid);
            if !st.initialized {
                st.initialized = true;
                st.primary_slide = kui_ui::slide_new(0.0);
                if registered {
                    st.primary_slide.duration(amt, 0.4, reduced);
                } else {
                    st.primary_slide.delayed(amt, 0.58, i * 0.07, reduced);
                }
            } else if abs(st.primary_slide.to - amt) > 0.001 {
                st.primary_slide.duration(amt, 0.4, reduced);
            }
            let sv, s_act = st.primary_slide.value(reduced);
            val = max(0.0, sv);
            if s_act { ui.request_animation_frame(); }
        }
        shown.push(val);
        sum = sum + val;
        i += 1;
    }

    let total = max(max(sum, cap_shown), 0.0001);
    let free = cap_shown - sum;

    var free_caption: u8[>..] = [];
    format(
        free_caption,
        fmt_1dp(abs(free)),
        " ",
        m.unit,
        " ",
        if free >= 0.0 { kui::tr(ui, "free", "可用") } else { kui::tr(ui, "over quota", "超出配额") },
    );

    var summary_caption: u8[>..] = [];
    format(summary_caption, fmt_1dp(sum), " / ", fmt_1dp(cap_shown), " ", m.unit);

    var meter_aria: u8[>..] = [];
    format(meter_aria, fmt_1dp(target_sum), " / ", fmt_1dp(m.capacity), " ", m.unit);

    var meter_bar = kui_ui::div(ui)
        .id(m.id)
        .role(kgpui::Role.Meter)
        .aria_numeric_value(target_sum)
        .aria_min_numeric_value(0.0)
        .aria_max_numeric_value(m.capacity)
        .aria_label(meter_aria)
        .w_full()
        .h(14.0)
        .rounded(r_surf)
        .bg(p.line)
        .overflow_hidden()
        .flex_row();

    var si: i64 = 0;
    while si < m.parts.len {
        let frac = kui_ui::clamp01(shown[si] / total);
        let seg_op: f32 = if selected < 0 || selected == si { 1.0 } else { 0.45 };
        meter_bar = meter_bar.child(
            kui_ui::div(ui)
                .h_full()
                .w_pct(frac)
                .bg(m.parts[si].color)
                .opacity(seg_op)
        );
        si += 1;
    }

    var legend = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0);

    var li: i64 = 0;
    while li < m.parts.len {
        let ceid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "alloc"), li);
        var chip_txt: u8[>..] = [];
        format(chip_txt, m.parts[li].label, "  ", fmt_1dp(shown[li]));
        var chip = kui_ui::div(ui)
            .id_u64(ceid)
            .role(kgpui::Role.Button)
            .aria_label(chip_txt)
            .tab_index(0)
            .flex_none()
            .h(34.0)
            .px_pad(12.0)
            .rounded(r_surf)
            .bg(p.panel)
            .hover_bg(p.hover)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .gap(8.0)
            .child(
                kui_ui::text_el(ui, chip_txt)
                    .text_size(12.0)
                    .line_height(19.6)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap()
            )
            .child(kui_ui::div(ui).flex_none().size(7.0).rounded_full().bg(m.parts[li].color));
        if ui.control_pressed(ceid) {
            chip = chip.opacity(0.74);
        }
        legend = legend.child(chip);
        li += 1;
    }

    if free > 0.0 {
        var free_txt: u8[>..] = [];
        format(free_txt, kui::tr(ui, "Free", "可用"), "  ", fmt_1dp(free));
        var free_chip = kui_ui::div(ui)
            .id_u64(free_eid)
            .role(kgpui::Role.Button)
            .aria_label(free_txt)
            .tab_index(0)
            .flex_none()
            .h(34.0)
            .px_pad(12.0)
            .rounded(r_surf)
            .bg(p.panel)
            .hover_bg(p.hover)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .gap(8.0)
            .child(
                kui_ui::text_el(ui, free_txt)
                    .text_size(12.0)
                    .line_height(19.6)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap()
            );
        if ui.control_pressed(free_eid) {
            free_chip = free_chip.opacity(0.74);
        }
        legend = legend.child(free_chip);
    }

    return kui_ui::div(ui)
        .w_full()
        .max_w(496.0)
        .p(16.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, m.label)
                        .text_size(15.0)
                        .line_height(20.0)
                        .font_semibold()
                        .text_color(p.ink)
                )
                .child(
                    kui_ui::text_el(ui, free_caption)
                        .flex_none()
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap()
                )
        )
        .child(
            kui_ui::text_el(ui, summary_caption)
                .text_size(22.0)
                .text_color(p.ink)
        )
        .child(meter_bar)
        .child(legend);
}

fn demo_command_btn(
    ui: kui_ui::Ui&,
    id: const u8[:],
    label: const u8[:],
    primary: bool,
    p: kui::Paint,
    r_surf: f32,
) -> kui_ui::El {
    let eid = kui_ui::eid_hash(id);
    let prim_bg, prim_fg = kui::tone_colors(p, kui::Tone.Primary);
    var btn = kui_ui::div(ui)
        .id(id)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .flex_none()
        .h(34.0)
        .px_pad(12.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(if primary { prim_bg } else { p.panel })
        .hover_bg(if primary { kui::primary_hover(p, 0.12) } else { p.hover })
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, label)
                .text_size(13.0)
                .line_height(19.6)
                .font_medium()
                .text_color(if primary { prim_fg } else { p.ink })
                .whitespace_nowrap()
        );
    if ui.control_pressed(eid) {
        btn = btn.opacity(0.74);
    }
    btn
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let state_eid = kui_ui::eid_hash("usage-meter-demo-state");

    var add_gb: f32 = 0.0;
    var cap_gb: f32 = 15.0;
    {
        let st .= ui.state_of(state_eid);
        if !st.initialized {
            st.initialized = true;
            st.float_val = 0.0;
            st.float_val2 = 15.0;
        }
        add_gb = st.float_val;
        cap_gb = st.float_val2;
    }

    let b0_id = "usage-demo-add";
    let b1_id = "usage-demo-reset";
    let b2_id = "usage-demo-cap15";
    let b3_id = "usage-demo-cap50";
    let b0_eid = kui_ui::eid_hash(b0_id);
    let b1_eid = kui_ui::eid_hash(b1_id);
    let b2_eid = kui_ui::eid_hash(b2_id);
    let b3_eid = kui_ui::eid_hash(b3_id);

    var changed = false;
    if ui.was_clicked(b0_eid) { add_gb = add_gb + 1.2; changed = true; }
    if ui.was_clicked(b1_eid) { add_gb = 0.0; changed = true; }
    if ui.was_clicked(b2_eid) { cap_gb = 15.0; changed = true; }
    if ui.was_clicked(b3_eid) { cap_gb = 50.0; changed = true; }

    {
        let st .= ui.state_of(state_eid);
        st.float_val = add_gb;
        st.float_val2 = cap_gb;
    }

    var parts: Allocation[>..] = [];
    parts.push(allocation(kui::tr(ui, "Documents", "文档"), 4.2 + add_gb, kui_ui::rgb(0x454545)));
    parts.push(allocation(kui::tr(ui, "Photos", "照片"), 5.1, kui_ui::rgb(0x848484)));
    parts.push(allocation(kui::tr(ui, "Backups", "备份"), 3.1, kui_ui::rgb(0xacacac)));

    var meter = new("usage_meter-meter", kui::tr(ui, "Storage", "存储空间"), "GB", cap_gb, parts);
    if changed {
        meter.set_usage(ui, cap_gb, parts);
    }
    let card = render(meter, ui);

    let toolbar = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .justify_center()
        .gap(4.0)
        .child(demo_command_btn(ui, b0_id, kui::tr(ui, "Add files", "添加文件"), true, p, r_surf))
        .child(demo_command_btn(ui, b1_id, kui::tr(ui, "Reset", "重置"), false, p, r_surf))
        .child(demo_command_btn(ui, b2_id, "15 GB", false, p, r_surf))
        .child(demo_command_btn(ui, b3_id, "50 GB", false, p, r_surf));

    return kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(card)
        .child(toolbar);
}
