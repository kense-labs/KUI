// Sequential navigation with controlled advancement and revisitable completed steps.
// Direct pure-K port of upstream KUI `registry/src/components/stepper.rs`
// and `apps/story/src/family_story/insights.rs` ("stepper").

namespace kui_stepper;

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
import primitives.editor;

let MARKER: f32 = 28.0;
let HIT: f32 = 32.0;
let HALO: f32 = 4.0;
let LINE: f32 = 2.0;
let VERTICAL_GAP: f32 = 24.0;
let VERTICAL_CLEARANCE: f32 = 6.0;
let HORIZONTAL_CLEARANCE: f32 = 8.0;

enum StepEvent {
    None,
    Changed,
    Finished,
}

struct ChangingEntry {
    text: u8[..192] = [],
    opacity: f32 = 1.0,
    offset: f32 = 0.0,
}

struct ChangingText {
    current: u8[..192] = [],
    previous: ChangingEntry[..6] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    direction: f32 = 1.0,
}

fn ct_new(value: const u8[:]) -> ChangingText {
    var cur: u8[..192] = [];
    let n = min(value.len, 192);
    if n > 0 { cur.append(value[0..n]); }
    ChangingText {
        current: cur,
        previous: [],
        clock: kui_ui::phase_clock_new(),
        direction: 1.0,
    }
}

fn ct_set(ct: ChangingText&, target: const u8[:], direction: f32, rm: bool) {
    let n = min(target.len, 192);
    if ct.current == target[0..n] { return; }
    let age = ct.clock.age(rm);
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);
    var kept: ChangingEntry[..6] = [];
    var idx: i64 = 0;
    while idx < ct.previous.len {
        var entry = ct.previous[idx];
        entry.opacity = entry.opacity * (1.0 - exit);
        entry.offset = entry.offset - 0.3 * ct.direction * exit;
        if entry.opacity > 0.01 && kept.len < 5 {
            kept.push(entry);
        }
        idx += 1;
    }
    if !rm && enter > 0.01 && kept.len < 6 {
        var old_entry = ChangingEntry {
            text: [],
            opacity: enter,
            offset: 0.3 * ct.direction * (1.0 - enter),
        };
        old_entry.text.append(ct.current);
        kept.push(old_entry);
    }
    ct.previous = kept;
    ct.current.resize(0);
    if n > 0 { ct.current.append(target[0..n]); }
    ct.direction = if direction < 0.0 { -1.0 } else { 1.0 };
    ct.clock.restart(rm);
}

fn ct_render(ct: ChangingText&, ui: kui_ui::Ui&, em: f32, col: kgpui::Hsla, rm: bool) -> kui_ui::El {
    let age, active = ct.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);

    var body = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .relative()
                .top(em * 0.3 * ct.direction * (1.0 - enter))
                .opacity(enter)
                .child(kui_ui::text_el(ui, ct.current).text_size(em).text_color(col))
        );
    if exit < 1.0 && ct.previous.len > 0 {
        var idx: i64 = 0;
        while idx < ct.previous.len {
            let prev = ct.previous[idx];
            body = body.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(em * (prev.offset - 0.3 * ct.direction * exit))
                    .opacity(prev.opacity * (1.0 - exit))
                    .child(kui_ui::text_el(ui, prev.text).text_size(em).text_color(col))
            );
            idx += 1;
        }
    }
    body
}

struct Step {
    label: u8[..96] = [],
    description: u8[..192] = [],
}

fn step(label: const u8[:], description: const u8[:]) -> Step {
    var l: u8[..96] = [];
    let ln = min(label.len, 96);
    if ln > 0 { l.append(label[0..ln]); }
    var d: u8[..192] = [];
    let dn = min(description.len, 192);
    if dn > 0 { d.append(description[0..dn]); }
    return Step { label: l, description: d };
}

struct StepEntry {
    step: Step = Step {},
    rail: kui_ui::Slide = kui_ui::Slide {},
    ring: kui_ui::Slide = kui_ui::Slide {},
}

struct Stepper {
    id: u8[..96],
    initial: i64,
    current: i64,
    furthest: i64,
    error_idx: i64,
    finished: bool,
    vertical: bool,
    compact: bool,
    message: ChangingText,
    entries: StepEntry[>..],
}

fn new(id: const u8[:], steps: const Step[:], initial: i64 = 0) -> Stepper {
    var sid: u8[..96] = [];
    let sn = min(id.len, 96);
    if sn > 0 { sid.append(id[0..sn]); }
    var init_i = initial;
    if steps.len > 0 && init_i >= steps.len {
        init_i = steps.len - 1;
    }
    if init_i < 0 { init_i = 0; }
    var entries: StepEntry[>..] = [];
    entries.resize(steps.len, StepEntry {});
    var k: i64 = 0;
    while k < steps.len {
        entries[k] = StepEntry {
            step: steps[k],
            rail: kui_ui::slide_new(if k < init_i { 1.0 } else { 0.0 }),
            ring: kui_ui::slide_new(if k == init_i { 1.0 } else { 0.0 }),
        };
        k += 1;
    }
    let init_msg: const u8[:] = if init_i < entries.len { entries[init_i].step.description } else { "" };
    return Stepper {
        id: sid,
        initial: init_i,
        current: init_i,
        furthest: init_i,
        error_idx: -1,
        finished: false,
        vertical: false,
        compact: false,
        message: ct_new(init_msg),
        entries: entries,
    };
}

fn with_compact(s: Stepper, compact: bool) -> Stepper {
    return Stepper {
        id: s.id,
        initial: s.initial,
        current: s.current,
        furthest: s.furthest,
        error_idx: s.error_idx,
        finished: s.finished,
        vertical: s.vertical,
        compact: compact,
        message: s.message,
        entries: copy(s.entries),
    };
}

fn with_vertical(s: Stepper, vertical: bool) -> Stepper {
    return Stepper {
        id: s.id,
        initial: s.initial,
        current: s.current,
        furthest: s.furthest,
        error_idx: s.error_idx,
        finished: s.finished,
        vertical: vertical,
        compact: s.compact,
        message: s.message,
        entries: copy(s.entries),
    };
}

fn set_vertical(s: Stepper&, vertical: bool) {
    s.vertical = vertical;
}

fn select(s: Stepper&, target: i64, rm: bool = false) -> bool {
    let n = s.entries.len;
    if target < 0 || target >= n || target == s.current { return false; }
    let dir: f32 = if target < s.current { -1.0 } else { 1.0 };
    let prev = s.current;
    var k: i64 = 0;
    while k < n {
        let dist: i64 = min(4, abs(k - prev));
        s.entries[k].rail.delayed(if k < target { 1.0 } else { 0.0 }, 0.4, 0.035 * dist, rm);
        s.entries[k].ring.duration(if k == target { 1.0 } else { 0.0 }, 0.26, rm);
        k += 1;
    }
    s.error_idx = -1;
    s.message.ct_set(s.entries[target].step.description, dir, rm);
    s.current = target;
    if target > s.furthest { s.furthest = target; }
    true
}

fn set_validation_error(s: Stepper&, msg: const u8[:], rm: bool = false) {
    s.error_idx = s.current;
    s.message.ct_set(msg, 1.0, rm);
}

// Unicode-friendly slugify: ASCII alphanumeric lowered, non-ASCII UTF-8 bytes kept as word chars.
fn slugify(raw: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var need_dash = false;
    var i: i64 = 0;
    while i < raw.len {
        let b = raw[i];
        let is_lower = b >= 97 && b <= 122;
        let is_upper = b >= 65 && b <= 90;
        let is_digit = b >= 48 && b <= 57;
        let is_utf8 = b >= 128;
        if is_lower || is_upper || is_digit || is_utf8 {
            if need_dash && out.len > 0 {
                out.append("-");
            }
            need_dash = false;
            var ch: u8 = b;
            if is_upper { ch = b + 32; }
            out.push(ch);
        } else {
            need_dash = true;
        }
        i += 1;
    }
    if out.len == 0 {
        out.append("your-workspace");
    }
    return out;
}

fn is_blank(raw: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < raw.len {
        let b = raw[i];
        if b != 32 && b != 9 && b != 10 && b != 13 {
            return false;
        }
        i += 1;
    }
    return true;
}

fn hit_id_str(i: i64) -> u8[>..] { str("step-hit-", i) }
fn face_id_str(i: i64) -> u8[>..] { str("step-face-", i) }
fn fill_id_str(i: i64) -> u8[>..] { str("step-fill-", i) }
fn ring_id_str(i: i64) -> u8[>..] { str("step-ring-", i) }
fn rail_id_str(i: i64) -> u8[>..] { str("step-rail-", i) }

// Handle step navigation input before rendering step content so body switches in the SAME frame.
fn handle_navigation(
    s: Stepper&,
    ui: kui_ui::Ui&,
    validation_error: const u8[:],
) -> StepEvent, bool {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let n = s.entries.len;
    if n == 0 { return StepEvent.None, false; }

    let back_eid = kui_ui::eid_hash("step-back");
    let next_eid = kui_ui::eid_hash("step-next");

    var i: i64 = 0;
    while i < n {
        if i <= s.furthest {
            let hid = kui_ui::eid_hash(hit_id_str(i));
            if ui.was_clicked(hid) {
                if s.select(i, rm) {
                    ui.request_animation_frame();
                    return StepEvent.Changed, false;
                }
            }
        }
        i += 1;
    }
    if s.current > 0 && ui.was_clicked(back_eid) {
        if s.select(s.current - 1, rm) {
            ui.request_animation_frame();
            return StepEvent.Changed, false;
        }
    }
    if ui.was_clicked(next_eid) {
        if validation_error.len > 0 {
            s.set_validation_error(validation_error, rm);
            ui.request_animation_frame();
            return StepEvent.None, true;
        }
        if s.current + 1 < n {
            if s.select(s.current + 1, rm) {
                ui.request_animation_frame();
                return StepEvent.Changed, false;
            }
        } else {
            s.finished = true;
            s.error_idx = -1;
            ui.request_animation_frame();
            return StepEvent.Finished, false;
        }
    }
    return StepEvent.None, false;
}

fn render_stateful(
    s: Stepper&,
    ui: kui_ui::Ui&,
    has_content: bool,
    content_el: kui_ui::El,
) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let n = s.entries.len;
    if n == 0 {
        return kui_ui::div(ui);
    }

    let back_eid = kui_ui::eid_hash("step-back");
    let next_eid = kui_ui::eid_hash("step-next");
    let current = s.current;
    let furthest = s.furthest;
    let error_idx = s.error_idx;

    let vertical = s.vertical;
    let sidebar = vertical && s.compact;
    var rail = if vertical {
        var c = kui_ui::div(ui).flex_col().items_start();
        if sidebar { c = c.flex_none().w(MARKER); }
        c
    } else {
        kui_ui::div(ui).w_full().flex_row().items_center()
    };

    var i: i64 = 0;
    while i < n {
        let fv, f_act = s.entries[i].rail.value(reduced);
        let rv, r_act = s.entries[i].ring.value(reduced);
        if f_act || r_act { ui.request_animation_frame(); }
        let filled = kui_ui::clamp01(fv);
        let active_ring = kui_ui::clamp01(rv);

        let is_err = error_idx == i;
        let ink = if is_err { p.danger } else { p.ink };
        let base_disc_color = p.panel.blend(ink.opacity(filled));
        let hid_s = hit_id_str(i);
        let hit_eid = kui_ui::eid_hash(hid_s);
        let disc_color = if filled > 0.001 && ui.is_hovered(hit_eid) {
            base_disc_color.blend(p.panel.opacity(0.15))
        } else {
            base_disc_color
        };
        let ring_size = (MARKER + 2.0 * HALO) * (0.6 + 0.4 * active_ring);
        let bdr_w = 1.0 + active_ring * 0.5;
        let bdr_col = p.line.blend(ink.opacity(max(filled, active_ring)));

        var num_txt: u8[>..] = [];
        if is_err {
            num_txt.append("!");
        } else {
            format(num_txt, i + 1);
        }

        var disc = kui_ui::div(ui)
            .id(fill_id_str(i))
            .relative()
            .flex_none()
            .size(MARKER)
            .rounded_full()
            .border(bdr_w)
            .border_color(bdr_col)
            .bg(disc_color)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, num_txt)
                    .text_size(12.0)
                    .text_color(ink)
                    .opacity(1.0 - filled)
            );
        if filled > 0.001 {
            let chk_sz = 14.0 * (0.6 + filled * 0.4);
            disc = disc.child(
                kui_ui::div(ui)
                    .absolute()
                    .inset_0()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::glyph_reveal(ui, kui::Glyph.Check, chk_sz, p.neutral_inverse.opacity(filled), filled))
            );
        }

        var face = kui_ui::div(ui)
            .id(face_id_str(i))
            .relative()
            .flex_none()
            .size(MARKER);
        if active_ring > 0.001 {
            let halo_bg = if is_err {
                p.danger.opacity(0.16 * active_ring)
            } else {
                p.hover.opacity(active_ring)
            };
            face = face.child(
                kui_ui::div(ui)
                    .id(ring_id_str(i))
                    .absolute()
                    .left((MARKER - ring_size) * 0.5)
                    .top((MARKER - ring_size) * 0.5)
                    .size(ring_size)
                    .rounded_full()
                    .bg(halo_bg)
            );
        }
        face = face.child(disc);

        var marker = kui_ui::div(ui)
            .relative()
            .flex_none()
            .size(MARKER);
        if i <= furthest {
            marker = marker.child(
                kui_ui::div(ui)
                    .id(hid_s)
                    .role(kgpui::Role.Button)
                    .aria_label(s.entries[i].step.label)
                    .selected(i == current)
                    .tab_index(0)
                    .absolute()
                    .left((MARKER - HIT) * 0.5)
                    .top((MARKER - HIT) * 0.5)
                    .size(HIT)
                    .rounded_full()
                    .bg(kgpui::transparent_black())
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(face)
            );
        } else {
            marker = marker.child(face);
        }

        let has_next = i + 1 < n;
        if vertical {
            var item_row = kui_ui::div(ui)
                .w_full()
                .relative()
                .flex_row()
                .items_start()
                .gap(12.0)
                .child(marker);
            if !sidebar {
                item_row = item_row.child(
                    kui_ui::text_el(ui, s.entries[i].step.label)
                        .flex_1()
                        .min_w(0.0)
                        .pt(4.0)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                );
            }
            if has_next {
                item_row = item_row.pb(VERTICAL_GAP).child(
                    kui_ui::div(ui)
                        .id(rail_id_str(i))
                        .absolute()
                        .left((MARKER - LINE) * 0.5)
                        .top(MARKER + VERTICAL_CLEARANCE)
                        .bottom(VERTICAL_CLEARANCE)
                        .w(LINE)
                        .bg(p.line)
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .h_pct(filled)
                                .bg(p.ink)
                        )
                );
            }
            rail = rail.child(item_row);
        } else {
            rail = rail.child(marker);
            if has_next {
                rail = rail.child(
                    kui_ui::div(ui)
                        .id(rail_id_str(i))
                        .ml(HORIZONTAL_CLEARANCE)
                        .mr(HORIZONTAL_CLEARANCE)
                        .flex_1()
                        .h(LINE)
                        .bg(p.line)
                        .child(
                            kui_ui::div(ui)
                                .h_full()
                                .w_pct(filled)
                                .bg(p.ink)
                        )
                );
            }
        }
        i += 1;
    }

    let show_caption = !sidebar || !has_content;
    let has_err = error_idx >= 0;

    var body = kui_ui::div(ui)
        .id("step-body")
        .w_full()
        .flex_col()
        .gap(4.0);
    if show_caption {
        body = body.child(
            kui_ui::text_el(ui, s.entries[current].step.label)
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink)
        );
    }
    if show_caption || has_err {
        body = body.child(
            s.message.ct_render(ui, 13.0, if has_err { p.danger } else { p.secondary }, reduced)
        );
    }
    if has_content {
        var wrap = kui_ui::div(ui).w_full();
        if show_caption { wrap = wrap.mt(12.0); }
        body = body.child(wrap.child(content_el));
    }

    let next_lbl = if current + 1 == n {
        kui::tr(ui, "Finish", "完成")
    } else {
        kui::tr(ui, "Continue", "继续")
    };
    let prim_bg, prim_fg = kui::tone_colors(p, kui::Tone.Primary);
    var next_btn = kui_ui::div(ui)
        .id("step-next")
        .role(kgpui::Role.Button)
        .aria_label(next_lbl)
        .tab_index(0)
        .flex_none()
        .h(44.0)
        .px_pad(16.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(prim_bg)
        .hover_bg(kui::primary_hover(p, 0.12))
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, next_lbl)
                .text_size(14.0)
                .line_height(19.6)
                .font_medium()
                .text_color(prim_fg)
                .whitespace_nowrap()
        );
    if ui.control_pressed(next_eid) { next_btn = next_btn.opacity(0.74); }

    var actions = kui_ui::div(ui)
        .id("step-actions")
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .border_t_1()
        .border_color(p.line)
        .pt(16.0);
    if current > 0 {
        let back_lbl = kui::tr(ui, "Back", "上一步");
        var back_btn = kui_ui::div(ui)
            .id("step-back")
            .role(kgpui::Role.Button)
            .aria_label(back_lbl)
            .tab_index(0)
            .flex_none()
            .h(44.0)
            .px_pad(16.0)
            .rounded(r_surf)
            .border_1()
            .border_color(p.line)
            .bg(p.panel)
            .hover_bg(p.hover)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, back_lbl)
                    .text_size(14.0)
                    .line_height(19.6)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap()
            );
        if ui.control_pressed(back_eid) { back_btn = back_btn.opacity(0.74); }
        actions = actions.child(back_btn);
    }
    actions = actions.child(next_btn);

    var root = kui_ui::div(ui)
        .id(s.id)
        .w_full()
        .max_w(470.0)
        .flex_col()
        .gap(16.0);
    if sidebar {
        root = root.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_stretch()
                .gap(20.0)
                .child(rail)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .justify_between()
                        .gap(16.0)
                        .child(body)
                        .child(actions)
                )
        );
    } else {
        root = root.child(rail).child(body).child(actions);
    }
    root
}

// Backwards-compatible wrapper for callers constructing a Stepper per frame.
fn render_with_content(
    s_in: Stepper&,
    ui: kui_ui::Ui&,
    has_content: bool,
    content_el: kui_ui::El,
    validation_error: const u8[:],
) -> kui_ui::El, i64, bool {
    let ev, _ = s_in.handle_navigation(ui, validation_error);
    let el = s_in.render_stateful(ui, has_content, content_el);
    return el, s_in.current, ev == StepEvent.Finished;
}

var g_demo_stepper: Stepper = Stepper {
    id: [],
    initial: 1,
    current: 1,
    furthest: 1,
    error_idx: -1,
    finished: false,
    vertical: false,
    compact: true,
    message: ChangingText {},
    entries: [],
};
var g_demo_ed0: kui::Editor = kui::Editor { id: 0, .. };
var g_demo_ed1: kui::Editor = kui::Editor { id: 0, .. };
var g_demo_ed2: kui::Editor = kui::Editor { id: 0, .. };
var g_demo_owner: i64 = -1;

fn make_demo_steps(ui: const kui_ui::Ui&) -> Step[>..] {
    var steps: Step[>..] = [];
    steps.push(step(kui::tr(ui, "Profile", "个人资料"), kui::tr(ui, "Your name and photo", "姓名和照片")));
    steps.push(step(kui::tr(ui, "Workspace", "工作区"), kui::tr(ui, "Name and web address", "名称和网址")));
    steps.push(step(kui::tr(ui, "Team", "团队"), kui::tr(ui, "Invite collaborators", "邀请协作者")));
    steps.push(step(kui::tr(ui, "Review", "审阅"), kui::tr(ui, "Confirm and finish", "确认并完成")));
    steps
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let demo_eid = kui_ui::eid_hash("stepper-demo-state");
    let h_id = "stepper-opt-horiz";
    let v_id = "stepper-opt-vert";
    let h_eid = kui_ui::eid_hash(h_id);
    let v_eid = kui_ui::eid_hash(v_id);

    var is_vert = false;
    var note_done = false;
    var need_init = false;
    var lang_changed = false;
    {
        let st .= ui.state_of(demo_eid);
        if !st.initialized || g_demo_owner != ui.kg_session_id {
            st.initialized = true;
            st.bool_val = false;
            st.int_val = 0;
            need_init = true;
        }
        is_vert = st.bool_val;
        note_done = (st.int_val & 1) != 0;
        let prev_zh = (st.int_val & 2) != 0;
        if !need_init && prev_zh != zh {
            lang_changed = true;
        }
    }

    if need_init {
        g_demo_stepper = with_compact(new("stepper-wizard", make_demo_steps(ui), 1), true);
        g_demo_ed0 = kui::editor_new("wizard-field-0", kui::InputMode.Single, "");
        kui::set_text(g_demo_ed0, "Emma");
        g_demo_ed1 = kui::editor_new("wizard-field-1", kui::InputMode.Single, "Northwind Studio");
        kui::set_text(g_demo_ed1, "");
        g_demo_ed2 = kui::editor_new("wizard-field-2", kui::InputMode.Single, "");
        kui::set_text(g_demo_ed2, "studio@example.com");
        g_demo_owner = ui.kg_session_id;
    } else if lang_changed {
        let localized = make_demo_steps(ui);
        var si: i64 = 0;
        while si < localized.len && si < g_demo_stepper.entries.len {
            g_demo_stepper.entries[si].step = localized[si];
            si += 1;
        }
        if g_demo_stepper.error_idx < 0 && g_demo_stepper.current < g_demo_stepper.entries.len {
            g_demo_stepper.message.current.resize(0);
            g_demo_stepper.message.current.append(g_demo_stepper.entries[g_demo_stepper.current].step.description);
        }
    }

    if ui.was_clicked(h_eid) { is_vert = false; }
    if ui.was_clicked(v_eid) { is_vert = true; }
    g_demo_stepper.set_vertical(is_vert);

    // Pre-validate step 1 before handling navigation so transitions render the NEW step on the same frame.
    var val_err: u8[>..] = [];
    if g_demo_stepper.current == 1 && is_blank(kui::text_value(g_demo_ed1)) {
        val_err.append(kui::tr(ui, "Enter a workspace name", "请输入工作区名称"));
    }

    let step_ev, val_failed = g_demo_stepper.handle_navigation(ui, val_err);
    if val_failed && g_demo_stepper.current == 1 {
        // Exact Rust insights.rs:823 focus-on-validation-error
        ui.set_focus(g_demo_ed1.id, true);
    }
    if step_ev == StepEvent.Finished {
        note_done = true;
    }

    var has_content = false;
    var content_el = kui_ui::div(ui);
    let cur = g_demo_stepper.current;
    if cur == 0 {
        has_content = true;
        let ed_el, _ = kui::render_editor(g_demo_ed0, ui);
        content_el = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(6.0)
            .child(kui_ui::text_el(ui, kui::tr(ui, "Profile name", "姓名")).text_size(12.0).line_height(17.0).font_medium().text_color(p.secondary))
            .child(ed_el);
    } else if cur == 1 {
        has_content = true;
        let ed_el, _ = kui::render_editor(g_demo_ed1, ui);
        let latest = kui::text_value(g_demo_ed1);
        var url_hint: u8[>..] = [];
        format(url_hint, "meridian.example/", slugify(latest));
        content_el = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(6.0)
            .child(kui_ui::text_el(ui, kui::tr(ui, "Workspace name", "工作区名称")).text_size(12.0).line_height(17.0).font_medium().text_color(p.secondary))
            .child(ed_el)
            .child(kui_ui::text_el(ui, url_hint).text_size(12.0).line_height(17.0).text_color(p.secondary));
    } else if cur == 2 {
        has_content = true;
        let ed_el, _ = kui::render_editor(g_demo_ed2, ui);
        content_el = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(6.0)
            .child(kui_ui::text_el(ui, kui::tr(ui, "Team email", "团队邮箱")).text_size(12.0).line_height(17.0).font_medium().text_color(p.secondary))
            .child(ed_el);
    }

    let stp_el = g_demo_stepper.render_stateful(ui, has_content, content_el);

    {
        let st .= ui.state_of(demo_eid);
        st.bool_val = is_vert;
        st.int_val = (if note_done { 1 } else { 0 }) | (if zh { 2 } else { 0 });
    }

    let h_lbl = kui::tr(ui, "Horizontal", "横向");
    var h_btn = kui_ui::div(ui)
        .id(h_id)
        .role(kgpui::Role.Button)
        .aria_label(h_lbl)
        .selected(!is_vert)
        .tab_index(0)
        .flex_none()
        .h(34.0)
        .px_pad(12.0)
        .rounded(r_surf)
        .bg(if !is_vert { p.panel } else { kgpui::transparent_black() })
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, h_lbl)
                .text_size(13.0)
                .line_height(19.6)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );
    if ui.control_pressed(h_eid) { h_btn = h_btn.opacity(0.74); }

    let v_lbl = kui::tr(ui, "Vertical", "纵向");
    var v_btn = kui_ui::div(ui)
        .id(v_id)
        .role(kgpui::Role.Button)
        .aria_label(v_lbl)
        .selected(is_vert)
        .tab_index(0)
        .flex_none()
        .h(34.0)
        .px_pad(12.0)
        .rounded(r_surf)
        .bg(if is_vert { p.panel } else { kgpui::transparent_black() })
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, v_lbl)
                .text_size(13.0)
                .line_height(19.6)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );
    if ui.control_pressed(v_eid) { v_btn = v_btn.opacity(0.74); }

    let seg = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(4.0)
        .p(3.0)
        .rounded(r_surf)
        .bg(p.tray)
        .child(h_btn)
        .child(v_btn);

    let hdr = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(4.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Set up your workspace", "设置工作区"))
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink)
        )
        .child(seg);

    let frame_el = kui_ui::div(ui)
        .w_full()
        .max_w(520.0)
        .p(16.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(16.0)
        .child(hdr)
        .child(stp_el);

    var outer = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(frame_el);

    // Exact Rust insights.rs:339-341: "Workspace ready" rendered as hint outside the frame.
    if note_done {
        outer = outer.child(
            kui_ui::text_el(ui, kui::tr(ui, "Workspace ready", "工作区已就绪"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary)
        );
    }

    return outer;
}
