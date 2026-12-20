// EmptyState — Reusable actionable empty view with animated icon/copy replacement,
// smooth copy height slide, and EmptyAction emission.
// Exact 1:1 pure-K port of KUI registry/src/components/empty_state.rs
// and apps/story/src/family_story/workspace.rs.

namespace kui_empty_state;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf96(src: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let n = utf8_clip(src, 96);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf128(src: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = utf8_clip(src, 128);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
    if n > 0 { out.append(src[0..n]); }
    out
}

struct EmptyContent {
    title: u8[..128] = [],
    description: u8[..256] = [],
    glyph: kui::Glyph = kui::Glyph.ClosedFolder,
    action: u8[..96] = [],
    has_action: bool = false,
    secondary_action: bool = false,
}

fn content(title: const u8[:], description: const u8[:]) -> EmptyContent {
    EmptyContent {
        title: buf128(title),
        description: buf256(description),
        glyph: kui::Glyph.ClosedFolder,
        action: [],
        has_action: false,
        secondary_action: false,
    }
}

fn empty_content(
    title: const u8[:],
    description: const u8[:],
    glyph: kui::Glyph = kui::Glyph.ClosedFolder,
    action: const u8[:] = "",
    secondary_action: bool = false,
) -> EmptyContent {
    EmptyContent {
        title: buf128(title),
        description: buf256(description),
        glyph: glyph,
        action: buf96(action),
        has_action: action.len > 0,
        secondary_action: secondary_action,
    }
}

fn with_icon(c: EmptyContent, g: kui::Glyph) -> EmptyContent {
    var out = c;
    out.glyph = g;
    out
}

fn with_action(c: EmptyContent, label: const u8[:]) -> EmptyContent {
    var out = c;
    out.action = buf96(label);
    out.has_action = label.len > 0;
    out.secondary_action = false;
    out
}

fn with_secondary_action(c: EmptyContent, label: const u8[:]) -> EmptyContent {
    var out = c;
    out.action = buf96(label);
    out.has_action = label.len > 0;
    out.secondary_action = true;
    out
}

fn content_eq(a: const EmptyContent&, b: const EmptyContent&) -> bool {
    a.title[..] == b.title[..]
        && a.description[..] == b.description[..]
        && a.glyph == b.glyph
        && a.action[..] == b.action[..]
        && a.has_action == b.has_action
        && a.secondary_action == b.secondary_action
}

enum EmptyAction {
    None,
    Triggered,
}

struct EmptyState {
    id_str: const u8[:],
    content: EmptyContent = EmptyContent {},
    previous: EmptyContent = EmptyContent {},
    has_previous: bool = false,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    height: kui_ui::Slide = kui_ui::Slide {},
    measured: f32 = 0.0,
}

fn action_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "empty-action")
}

fn copy_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "empty-copy")
}

fn new(id: const u8[:], initial: EmptyContent) -> EmptyState {
    EmptyState {
        id_str: id,
        content: initial,
        previous: EmptyContent {},
        has_previous: false,
        clock: kui_ui::phase_clock_new(),
        height: kui_ui::slide_new(0.0),
        measured: 0.0,
    }
}

fn set_content(es: EmptyState&, next: EmptyContent, rm: bool = false) {
    if content_eq(es.content, next) { return; }
    es.previous = es.content;
    es.has_previous = true;
    es.content = next;
    if es.measured > 1.0 {
        es.height.reset(es.measured);
    }
    es.clock.restart(rm || kui::disabled_motion());
}

fn render_copy(ui: kui_ui::Ui&, c: const EmptyContent&, p: kui::Paint) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .flex_col()
        .items_center()
        .w_full()
        .child(
            kui_ui::text_el(ui, c.title)
                .text_size(16.0)
                .font_medium()
                .text_center()
                .text_color(p.ink)
        );
    if c.description.len > 0 {
        col = col.child(
            kui_ui::div(ui)
                .mt(8.0)
                .max_w(288.0)
                .w_full()
                .flex_col()
                .items_center()
                .child(
                    kui_ui::text_el(ui, c.description)
                        .text_size(14.0)
                        .line_height(20.0)
                        .text_center()
                        .text_color(p.secondary)
                )
        );
    }
    col
}

fn render_view(es: EmptyState&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let root_id = kui_ui::eid_hash(es.id_str);
    let action_eid = kui_ui::eid_child(root_id, "empty-action");
    let live_copy_eid = kui_ui::eid_child(root_id, "empty-copy");

    let obs_h = ui.bounds_of(live_copy_eid).size.height;
    if obs_h > 1.0 {
        es.measured = obs_h;
    }

    let age, clock_anim = es.clock.time(0.6, rm);
    var anim = clock_anim;

    let f = if es.has_previous { kui_ui::ease(min(1.0, age / 0.24)) } else { 1.0 };
    let out = if es.has_previous { 1.0 - kui_ui::ease(min(1.0, age / 0.16)) } else { 0.0 };
    let glyph_changed = es.has_previous && es.previous.glyph != es.content.glyph;

    // Framed 48x48 icon badge with cross-fading / scaling glyphs.
    var badge = kui_ui::div(ui)
        .relative()
        .flex_none()
        .size(48.0)
        .rounded(radius)
        .flex_row()
        .items_center()
        .justify_center()
        .border_1()
        .border_color(p.line)
        .bg(p.stage);

    if glyph_changed && out > 0.0 {
        badge = badge.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .flex_row()
                .items_center()
                .justify_center()
                .opacity(out)
                .child(kui::glyph_icon(ui, es.previous.glyph, 24.0 * (0.6 + 0.4 * out), p.secondary))
        );
    }
    let g = if glyph_changed { f } else { 1.0 };
    badge = badge.child(
        kui_ui::div(ui)
            .opacity(g)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::glyph_icon(ui, es.content.glyph, 24.0 * (0.6 + 0.4 * g), p.secondary))
    );

    // Animated copy container with smooth height slide so action button glides without jumping.
    var copy = kui_ui::div(ui)
        .relative()
        .mt(20.0)
        .w_full()
        .flex_col()
        .items_center();

    if es.has_previous && es.measured > 1.0 && age < 0.6 {
        es.height.duration(es.measured, 0.3, rm);
        let h_val, h_active = es.height.value(rm);
        if h_active { anim = true; }
        if h_val > 1.0 {
            copy = copy.h(h_val).overflow_hidden();
        }
    }

    if es.has_previous && out > 0.0 {
        copy = copy.child(
            kui_ui::div(ui)
                .absolute()
                .w_full()
                .top(-4.0 * (1.0 - out))
                .opacity(out)
                .child(render_copy(ui, es.previous, p))
        );
    }
    copy = copy.child(
        kui_ui::div(ui)
            .id_u64(live_copy_eid)
            .flex_none()
            .w_full()
            .relative()
            .top(4.0 * (1.0 - f))
            .opacity(f)
            .child(render_copy(ui, es.content, p))
    );

    if anim { ui.request_animation_frame(); }

    var root = kui_ui::div(ui)
        .id_u64(root_id)
        .role(kgpui::Role.Region)
        .aria_label(es.content.title)
        .w_full()
        .px_pad(20.0)
        .flex_col()
        .items_center()
        .child(badge)
        .child(copy);

    if es.content.has_action {
        let tone = if es.content.secondary_action { kui::Tone.Surface } else { kui::Tone.Primary };
        var btn = kui::face(ui, "", es.content.action, 36.0, radius, tone)
            .id_u64(action_eid)
            .mt(20.0)
            .px_pad(14.0)
            .hover_bg(if es.content.secondary_action { p.hover } else { p.bright.opacity(0.86) })
            .child(
                kui_ui::text_el(ui, es.content.action)
                    .text_size(14.0)
                    .font_medium()
                    .whitespace_nowrap()
            );
        if es.content.secondary_action {
            btn = btn.border_1().border_color(p.line);
        }
        root = root.child(btn);
    }

    root
}

fn render(es: EmptyState&, ui: kui_ui::Ui&) -> kui_ui::El, EmptyAction {
    let root_id = kui_ui::eid_hash(es.id_str);
    let action_eid = kui_ui::eid_child(root_id, "empty-action");
    let ev = if es.content.has_action && ui.was_clicked(action_eid) {
        EmptyAction.Triggered
    } else {
        EmptyAction.None
    };
    return render_view(es, ui), ev;
}

// --- Story Demo (Exact 1:1 Port of apps/story/src/family_story/workspace.rs) ---

fn story_content(ui: const kui_ui::Ui&, saved: bool) -> EmptyContent {
    if saved {
        return content(
            kui::tr(ui, "View created", "视图已创建"),
            kui::tr(
                ui,
                "Launch review is saved with your current filters.",
                "发布评审已保存当前筛选条件。",
            ),
        )
        .with_icon(kui::Glyph.FolderCheck)
        .with_secondary_action(kui::tr(ui, "Undo", "撤销"));
    }
    content(
        kui::tr(ui, "No saved views", "还没有保存的视图"),
        kui::tr(
            ui,
            "Create a view to keep your favorite filters close at hand.",
            "创建视图，随时使用常用的筛选条件。",
        ),
    )
    .with_icon(kui::Glyph.ClosedFolder)
    .with_action(kui::tr(ui, "Create view", "创建视图"))
}

struct DemoSlot {
    state: EmptyState = EmptyState { id_str: "saved-views", .. },
    saved: bool = false,
    lang_zh: bool = false,
}

var demo_slots: DemoSlot[24] = [DemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let sid = kui_ui::eid_hash("demo:empty_state");
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let slot .= demo_slots[slot_idx];

    var need_init = false;
    {
        let rs .= ui.state_of(sid);
        if !rs.initialized {
            rs.initialized = true;
            need_init = true;
        }
    }

    if need_init {
        slot.saved = false;
        slot.lang_zh = is_zh;
        slot.state = new("saved-views", story_content(ui, false));
    } else if slot.lang_zh != is_zh {
        slot.lang_zh = is_zh;
        slot.state.content = story_content(ui, slot.saved);
        slot.state.has_previous = false;
    }

    var el, ev = slot.state.render(ui);
    if ev == EmptyAction.Triggered {
        slot.saved = !slot.saved;
        slot.state.set_content(story_content(ui, slot.saved), rm);
        el = render_view(slot.state, ui);
    }

    let w_cap = min(266.0, max(1.0, ui.viewport_w - 32.0));
    kui_ui::div(ui)
        .w(w_cap)
        .max_w(266.0)
        .flex_col()
        .items_center()
        .child(el)
}
