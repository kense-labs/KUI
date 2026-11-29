//! Original-grade KUI & KarWorkbench spring physics, sliding selection indicators,
//! tactile pressable surfaces, popover menus, streaming replies, and toast notices.

#![allow(dead_code)]

use std::rc::Rc;

use gpui::{prelude::*, *};
use kui::{
    components::pro_chrome::{pro_ease, pro_eid, pro_mix_color, pro_presence},
    primitives::{
        family::{PhaseClock, Slide, disabled_motion},
        glyph::{self, Glyph, morph_mark},
        pro_icons::{ProIcon, pro_icon},
    },
};
use unicode_segmentation::UnicodeSegmentation;

#[allow(unused_imports)]
pub(super) use kui::components::pro_chrome::{
    ProSelectionSensor, pro_fold, pro_mark_selected, pro_modal_appear, pro_pill_indicator,
    pro_popover_presence, pro_progress_ring, pro_selection_sensor, pro_spring_bar, pro_spring_f32,
    pro_switch, pro_trend_canvas, pro_underline_indicator, pro_view_transition,
    pro_view_transition_fill,
};

type ClickFn = Rc<dyn Fn(&ClickEvent, &mut Window, &mut App)>;

struct TactileAnim {
    hover: Slide,
    press: Slide,
    lit: Slide,
}

/// Pressable surface with KUI `Slide::snappy` hover wash, canvas-inset press physics,
/// micro-shadow lift/collapse, smooth lit transitions, and optional hover tooltip.
#[derive(IntoElement)]
pub(super) struct Tactile {
    id: ElementId,
    selector: Option<SharedString>,
    style: StyleRefinement,
    children: Vec<AnyElement>,
    rest: Hsla,
    hover: Hsla,
    lit_fill: Hsla,
    outline: Option<(Hsla, Hsla)>,
    elevated: bool,
    lit: bool,
    radius: f32,
    face_inset: f32,
    disabled: bool,
    ink: Option<(Hsla, Hsla)>,
    on_click: Option<ClickFn>,
    tip: Option<SharedString>,
    dark: bool,
}

impl Tactile {
    /// Quiet ghost control: transparent at rest, smooth spring wash on hover.
    pub fn ghost(id: impl Into<ElementId>, hover: Hsla, lit_fill: Hsla, dark: bool) -> Self {
        Self {
            id: id.into(),
            selector: None,
            style: StyleRefinement::default(),
            children: Vec::new(),
            rest: transparent_black(),
            hover,
            lit_fill,
            outline: None,
            elevated: false,
            lit: false,
            radius: 7.,
            face_inset: 0.,
            disabled: false,
            ink: None,
            on_click: None,
            tip: None,
            dark,
        }
    }

    /// Soft tinted chip/button with subtle hover elevation and tactile press inset.
    pub fn soft(id: impl Into<ElementId>, rest: Hsla, ink: Hsla, dark: bool) -> Self {
        Self {
            rest,
            hover: pro_mix_color(rest, ink, 0.085),
            lit_fill: pro_mix_color(rest, ink, 0.13),
            elevated: true,
            ink: Some((ink, ink)),
            ..Self::ghost(id, transparent_black(), transparent_black(), dark)
        }
    }

    /// Solid primary action button with micro-shadow lift & press collapse.
    pub fn primary(id: impl Into<ElementId>, fill: Hsla, on_fill: Hsla, dark: bool) -> Self {
        let target = if dark { black() } else { white() };
        Self {
            rest: fill,
            hover: pro_mix_color(fill, target, 0.12),
            lit_fill: fill,
            elevated: true,
            ink: Some((on_fill, on_fill)),
            ..Self::ghost(id, transparent_black(), fill, dark)
        }
    }

    /// Outlined interactive card/button whose border & elevation respond to hover and press.
    pub fn outlined_card(
        id: impl Into<ElementId>,
        rest: Hsla,
        hover: Hsla,
        rest_border: Hsla,
        hover_border: Hsla,
        dark: bool,
    ) -> Self {
        Self {
            rest,
            hover,
            lit_fill: hover,
            outline: Some((rest_border, hover_border)),
            elevated: true,
            radius: 10.,
            ..Self::ghost(id, hover, hover, dark)
        }
    }

    pub fn selector(mut self, sel: impl Into<SharedString>) -> Self {
        self.selector = Some(sel.into());
        self
    }

    pub fn radius(mut self, r: f32) -> Self {
        self.radius = r;
        self
    }

    pub fn face_inset(mut self, inset: f32) -> Self {
        self.face_inset = inset;
        self
    }

    pub fn fills(mut self, rest: Hsla, hover: Hsla) -> Self {
        self.rest = rest;
        self.hover = hover;
        self
    }

    pub fn outlined(mut self, rest_border: Hsla, hover_border: Hsla) -> Self {
        self.outline = Some((rest_border, hover_border));
        self
    }

    pub fn elevated(mut self, enabled: bool) -> Self {
        self.elevated = enabled;
        self
    }

    pub fn lit(mut self, lit: bool) -> Self {
        self.lit = lit;
        self
    }

    pub fn lit_fill(mut self, fill: Hsla) -> Self {
        self.lit_fill = fill;
        self
    }

    pub fn ink(mut self, rest: Hsla, hover: Hsla) -> Self {
        self.ink = Some((rest, hover));
        self
    }

    pub fn disabled(mut self, disabled: bool) -> Self {
        self.disabled = disabled;
        self
    }

    pub fn tip(mut self, tip: impl Into<SharedString>) -> Self {
        self.tip = Some(tip.into());
        self
    }

    pub fn on_press<V: 'static>(
        mut self,
        cx: &Context<V>,
        f: impl Fn(&mut V, &mut Window, &mut Context<V>) + 'static,
    ) -> Self {
        self.on_click = Some(Rc::new(
            cx.listener(move |view, _: &ClickEvent, window, cx| f(view, window, cx)),
        ));
        self
    }
}

impl Styled for Tactile {
    fn style(&mut self) -> &mut StyleRefinement {
        &mut self.style
    }
}

impl ParentElement for Tactile {
    fn extend(&mut self, elements: impl IntoIterator<Item = AnyElement>) {
        self.children.extend(elements);
    }
}

impl RenderOnce for Tactile {
    fn render(self, window: &mut Window, cx: &mut App) -> impl IntoElement {
        let lit_target = f32::from(self.lit);
        let anim = window.use_keyed_state(pro_eid(&self.id, "tactile"), cx, |_, _| TactileAnim {
            hover: Slide::snappy(0.),
            press: Slide::snappy(0.),
            lit: Slide::snappy(lit_target),
        });
        let (hov, down, lit) = anim.update(cx, |a, cx| {
            a.lit.set(lit_target, cx);
            (
                a.hover.get(window, cx).clamp(0., 1.),
                a.press.get(window, cx).clamp(0., 1.),
                a.lit.get(window, cx).clamp(0., 1.),
            )
        });

        let disabled = self.disabled;
        let base = pro_mix_color(self.rest, self.lit_fill, lit);
        let face = if disabled {
            base
        } else {
            pro_mix_color(base, self.hover, hov * (1. - 0.50 * lit))
        };
        let radius = self.radius;
        let face_inset = self.face_inset;
        let down = if disabled_motion(cx) { 0. } else { down };
        let dark = self.dark;
        let outline_pair = self.outline;
        let elevated = self.elevated && !disabled;

        let paint_face = canvas(
            |_, _, _| (),
            move |bounds, _, window, _| {
                let face_bounds = bounds.inset(px(face_inset));
                let bw = f32::from(face_bounds.size.width);
                let bh = f32::from(face_bounds.size.height);
                if bw <= 1. || bh <= 1. {
                    return;
                }
                let ix = (bw * 0.018 * down).clamp(0., 1.8);
                let iy = (bh * 0.036 * down).clamp(0., 1.2);
                let rect = Bounds::new(
                    point(face_bounds.origin.x + px(ix), face_bounds.origin.y + px(iy)),
                    size(px((bw - 2. * ix).max(1.)), px((bh - 2. * iy).max(1.))),
                );
                let r = px(radius)
                    .min(rect.size.width / 2.)
                    .min(rect.size.height / 2.);
                if elevated && down < 0.92 {
                    let base_a = if dark { 0.14 } else { 0.03 };
                    let lift_a = if dark { 0.14 } else { 0.048 };
                    let sh_alpha = (base_a + lift_a * hov) * (1. - down);
                    if sh_alpha > 0.004 {
                        let sh_rect = Bounds::new(
                            point(rect.origin.x, rect.origin.y + px(1.0 + 0.6 * hov)),
                            rect.size,
                        );
                        window
                            .paint_quad(fill(sh_rect, hsla(0., 0., 0., sh_alpha)).corner_radii(r));
                    }
                }
                if face.a > 0.001 {
                    window.paint_quad(fill(rect, face).corner_radii(r));
                }
                if let Some((b_rest, b_hov)) = outline_pair {
                    let b_col = if disabled {
                        b_rest
                    } else {
                        pro_mix_color(b_rest, b_hov, hov.max(lit))
                    };
                    if b_col.a > 0.001 {
                        window.paint_quad(
                            outline(rect, b_col, BorderStyle::default()).corner_radii(r),
                        );
                    }
                }
            },
        )
        .absolute()
        .inset_0();

        let mut root = div()
            .id(self.id)
            .relative()
            .flex()
            .items_center()
            .rounded(px(radius));
        if let Some(sel) = self.selector {
            root = root.debug_selector(move || sel.to_string());
        }
        root.style().refine(&self.style);

        let show_tip = !disabled && !self.lit && hov > 0.86 && down < 0.08;
        let tip_text = self.tip;
        let on_click = self.on_click;

        root.when_some(self.ink, |d, (rest, hovered)| {
            d.text_color(if disabled {
                rest
            } else {
                pro_mix_color(rest, hovered, hov.max(lit))
            })
        })
        .when(disabled, |d| d.opacity(0.48))
        .when(!disabled, |d| {
            d.cursor_pointer()
                .on_hover({
                    let anim = anim.clone();
                    move |inside, win, cx| {
                        anim.update(cx, |a, cx| {
                            a.hover.set(f32::from(*inside), cx);
                            if !*inside {
                                a.press.set(0., cx);
                            }
                            cx.notify();
                        });
                        win.refresh();
                    }
                })
                .on_mouse_down(MouseButton::Left, {
                    let anim = anim.clone();
                    move |_, win, cx| {
                        anim.update(cx, |a, cx| {
                            a.press.set(1., cx);
                            cx.notify();
                        });
                        win.refresh();
                    }
                })
                .on_mouse_up(MouseButton::Left, {
                    let anim = anim.clone();
                    move |_, win, cx| {
                        anim.update(cx, |a, cx| {
                            a.press.set(0., cx);
                            cx.notify();
                        });
                        win.refresh();
                    }
                })
                .on_mouse_up_out(MouseButton::Left, {
                    let anim = anim.clone();
                    move |_, win, cx| {
                        anim.update(cx, |a, cx| {
                            a.press.set(0., cx);
                            cx.notify();
                        });
                        win.refresh();
                    }
                })
                .when_some(on_click, |d, f| {
                    d.on_click(move |ev, win, cx| f(ev, win, cx))
                })
        })
        .when(show_tip, |d| {
            d.when_some(tip_text, |d, text| {
                let pill = div()
                    .px(px(7.5))
                    .py(px(3.))
                    .rounded(px(6.))
                    .bg(if dark { rgb(0x27272a) } else { rgb(0x18181b) })
                    .border_1()
                    .border_color(hsla(0., 0., 1., 0.14))
                    .text_size(px(11.))
                    .line_height(px(15.))
                    .text_color(rgb(0xfafafa))
                    .whitespace_nowrap()
                    .child(text);
                d.child(
                    div().absolute().size_0().top_0().left_0().child(
                        deferred(
                            anchored()
                                .anchor(Anchor::BottomLeft)
                                .offset(point(px(0.), px(-5.)))
                                .snap_to_window_with_margin(Edges::all(px(8.)))
                                .child(pill),
                        )
                        .with_priority(5),
                    ),
                )
            })
        })
        .child(paint_face)
        .children(self.children)
    }
}

// ── Bending Vertical Pane Divider (`KarWorkbench::folded_grip`) ─────────────

#[derive(IntoElement)]
struct PaneSash {
    id: ElementId,
    inward_right: bool,
    line_color: Hsla,
    grip_color: Hsla,
    tip: SharedString,
    on_click: ClickFn,
}

impl RenderOnce for PaneSash {
    fn render(self, w: &mut Window, cx: &mut App) -> impl IntoElement {
        let st = w.use_keyed_state(pro_eid(&self.id, "sash"), cx, |_, _| Slide::snappy(0.));
        let hov = st.update(cx, |s, cx| s.get(w, cx).clamp(0., 1.));
        let inward = if self.inward_right { 1. } else { -1. };
        let line_c = pro_mix_color(self.line_color, self.grip_color, hov * 0.45);
        let grip_c = self.grip_color.opacity(hov * 0.85);
        let on_click = self.on_click;

        div()
            .id(self.id)
            .w(px(9.))
            .mx(px(-4.))
            .h_full()
            .flex_none()
            .relative()
            .cursor_col_resize()
            .flex()
            .items_center()
            .justify_center()
            .on_hover({
                let st = st.clone();
                move |inside, win, cx| {
                    st.update(cx, |s, cx| {
                        s.set(f32::from(*inside), cx);
                        cx.notify();
                    });
                    win.refresh();
                }
            })
            .on_click(move |ev, win, cx| (on_click)(ev, win, cx))
            .child(div().w(px(1.)).h_full().bg(line_c))
            .when(hov > 0.02, |d| {
                d.child(
                    canvas(
                        |_, _, _| (),
                        move |bounds, _, window, _| {
                            let center = bounds.center();
                            let bend = px(inward * (1. + 4.5 * hov));
                            let half_h = px(8. - 1.4 * hov);
                            let end_x = center.x - bend * 0.5;
                            let top = point(end_x, center.y - half_h);
                            let tip = point(end_x + bend, center.y);
                            let bottom = point(end_x, center.y + half_h);
                            let mut stroke = PathBuilder::stroke(px(2.2));
                            stroke.move_to(top);
                            stroke.line_to(tip);
                            stroke.line_to(bottom);
                            if let Ok(path) = stroke.build() {
                                window.paint_path(path, grip_c);
                            }
                        },
                    )
                    .absolute()
                    .w(px(14.))
                    .h(px(24.)),
                )
            })
    }
}

pub(super) fn pane_sash<V: 'static>(
    id: impl Into<ElementId>,
    inward_right: bool,
    line_color: Hsla,
    grip_color: Hsla,
    tip: impl Into<SharedString>,
    cx: &Context<V>,
    on_toggle: impl Fn(&mut V, &mut Window, &mut Context<V>) + 'static,
) -> AnyElement {
    PaneSash {
        id: id.into(),
        inward_right,
        line_color,
        grip_color,
        tip: tip.into(),
        on_click: Rc::new(cx.listener(move |v, _: &ClickEvent, w, cx| on_toggle(v, w, cx))),
    }
    .into_any_element()
}

// ── Floating Spring Popover Menu (`KarWorkbench::menu_popup`) ───────────────

#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) enum MenuCorner {
    BelowStart,
    BelowEnd,
    AboveStart,
    AboveEnd,
}

type DismissFn = Rc<dyn Fn(&mut Window, &mut App)>;

#[allow(clippy::too_many_arguments)]
pub(super) fn showcase_menu<V: 'static>(
    id: impl Into<ElementId>,
    open: bool,
    corner: MenuCorner,
    width: f32,
    dark: bool,
    rows: Vec<AnyElement>,
    cx: &Context<V>,
    on_dismiss: impl Fn(&mut V, &mut Window, &mut Context<V>) + 'static,
) -> AnyElement {
    let id = id.into();
    let surface_id = pro_eid(&id, "menu-surf");
    let dismiss: DismissFn = Rc::new({
        let weak = cx.weak_entity();
        move |w, cx| {
            let _ = weak.update(cx, |v, cx| on_dismiss(v, w, cx));
        }
    });

    pro_presence(id, open, 0.16, 0.12, move |amount| {
        let above = matches!(corner, MenuCorner::AboveStart | MenuCorner::AboveEnd);
        let end = matches!(corner, MenuCorner::BelowEnd | MenuCorner::AboveEnd);
        let anchor = match (above, end) {
            (false, false) => Anchor::TopLeft,
            (false, true) => Anchor::TopRight,
            (true, false) => Anchor::BottomLeft,
            (true, true) => Anchor::BottomRight,
        };
        let travel = 4.5 * (1. - amount);
        let gap = if above { -(6. - travel) } else { 6. - travel };
        let bg: Hsla = if dark {
            rgb(0x1f1f23).into()
        } else {
            rgb(0xffffff).into()
        };
        let border: Hsla = if dark {
            hsla(0., 0., 1., 0.13)
        } else {
            hsla(0., 0., 0., 0.10)
        };
        let shadows = if dark {
            vec![
                BoxShadow::new(px(0.), px(10.), black().opacity(0.48))
                    .blur_radius(px(26.))
                    .spread_radius(px(-4.)),
                BoxShadow::new(px(0.), px(2.), black().opacity(0.32)).blur_radius(px(6.)),
            ]
        } else {
            vec![
                BoxShadow::new(px(0.), px(10.), black().opacity(0.11))
                    .blur_radius(px(26.))
                    .spread_radius(px(-4.)),
                BoxShadow::new(px(0.), px(2.), black().opacity(0.06)).blur_radius(px(6.)),
            ]
        };

        let dismiss_out = dismiss.clone();
        let card = div()
            .id(surface_id)
            .w(px(width))
            .p(px(4.))
            .rounded(px(10.))
            .bg(bg)
            .border_1()
            .border_color(border)
            .shadow(shadows)
            .opacity(amount)
            .flex()
            .flex_col()
            .gap(px(1.))
            .when(open, |d| {
                d.occlude()
                    .on_mouse_down(MouseButton::Left, |_, _, cx| cx.stop_propagation())
                    .on_mouse_down_out(move |_, w, cx| dismiss_out(w, cx))
            })
            .children(rows);

        div()
            .absolute()
            .size_0()
            .map(|d| {
                if above {
                    d.top_0()
                } else {
                    d.top(relative(1.))
                }
            })
            .map(|d| if end { d.right_0() } else { d.left_0() })
            .child(
                deferred(
                    anchored()
                        .anchor(anchor)
                        .offset(point(px(0.), px(gap)))
                        .snap_to_window_with_margin(Edges::all(px(10.)))
                        .child(card),
                )
                .with_priority(4),
            )
            .into_any_element()
    })
}

pub(super) fn menu_option_row<V: 'static>(
    id: impl Into<ElementId>,
    lead: Option<AnyElement>,
    label: impl Into<SharedString>,
    selected: bool,
    dark: bool,
    cx: &Context<V>,
    on_pick: impl Fn(&mut V, &mut Window, &mut Context<V>) + 'static,
) -> AnyElement {
    let hover = if dark {
        hsla(0., 0., 1., 0.08)
    } else {
        hsla(0., 0., 0., 0.05)
    };
    let ink: Hsla = if dark {
        rgb(0xf4f4f5).into()
    } else {
        rgb(0x111113).into()
    };
    Tactile::ghost(id, hover, hover, dark)
        .w_full()
        .h(px(30.))
        .px(px(8.))
        .radius(6.)
        .gap(px(7.))
        .text_size(px(12.))
        .text_color(ink)
        .on_press(cx, on_pick)
        .when_some(lead, |d, el| {
            d.child(
                div()
                    .size(px(15.))
                    .flex_none()
                    .flex()
                    .items_center()
                    .justify_center()
                    .child(el),
            )
        })
        .child(div().flex_1().min_w_0().truncate().child(label.into()))
        .when(selected, |d| d.child(pro_icon(ProIcon::Check, 13., ink)))
        .into_any_element()
}

// ── Top Capsule Toast (`KarWorkbench::ToastState` — WASM-safe via `PhaseClock`) ──

#[derive(Clone, Debug)]
pub(super) struct ToastNotice {
    pub text: SharedString,
    pub warning: bool,
    clock: PhaseClock,
}

impl ToastNotice {
    pub fn show(text: impl Into<SharedString>, warning: bool, cx: &App) -> Self {
        let mut clock = PhaseClock::default();
        clock.restart(cx);
        Self {
            text: text.into(),
            warning,
            clock,
        }
    }
}

pub(super) fn render_toast_notice(
    toast: Option<&ToastNotice>,
    dark: bool,
    w: &mut Window,
    cx: &App,
) -> AnyElement {
    let Some(t) = toast else {
        return div().into_any_element();
    };
    let life = if t.warning { 3.6 } else { 2.4 };
    let age = t.clock.age(cx);
    if age >= life {
        return div().into_any_element();
    }
    let _ = t.clock.time(life, w, cx);
    let presence = if disabled_motion(cx) {
        1.
    } else if age < 0.18 {
        pro_ease(age / 0.18)
    } else if age > life - 0.24 {
        1. - pro_ease((age - (life - 0.24)) / 0.24)
    } else {
        1.
    };

    let (icon, tint): (ProIcon, Hsla) = if t.warning {
        (ProIcon::AlertTriangle, rgb(0xf59e0b).into())
    } else {
        (ProIcon::Check, rgb(0x34d399).into())
    };
    let capsule = div()
        .relative()
        .top(px(-6. * (1. - presence)))
        .opacity(presence)
        .max_w(px(420.))
        .h(px(32.))
        .pl(px(10.))
        .pr(px(14.))
        .rounded_full()
        .bg(if dark { rgb(0x27272a) } else { rgb(0x18181b) })
        .border_1()
        .border_color(hsla(0., 0., 1., 0.13))
        .shadow_md()
        .flex()
        .items_center()
        .gap(px(7.))
        .text_size(px(12.))
        .font_weight(FontWeight::MEDIUM)
        .text_color(rgb(0xfafafa))
        .child(pro_icon(icon, 13.5, tint))
        .child(div().min_w_0().truncate().child(t.text.clone()));

    deferred(
        div()
            .absolute()
            .top(px(12.))
            .left_0()
            .right_0()
            .flex()
            .justify_center()
            .px(px(16.))
            .child(capsule),
    )
    .with_priority(5)
    .into_any_element()
}

// ── Live 60fps Token Streamer (`AdaptivePacer` feel, zero idle frames!) ─────

#[derive(Clone, Copy, Debug)]
pub(super) struct StreamClock {
    clock: PhaseClock,
    think_secs: f32,
    chars_per_sec: f32,
}

impl StreamClock {
    pub fn finished() -> Self {
        Self {
            clock: PhaseClock::default(),
            think_secs: 0.,
            chars_per_sec: 120.,
        }
    }

    pub fn start(think_secs: f32, chars_per_sec: f32, cx: &App) -> Self {
        let mut clock = PhaseClock::default();
        clock.restart(cx);
        Self {
            clock,
            think_secs,
            chars_per_sec: chars_per_sec.max(24.),
        }
    }

    /// Returns `(is_thinking, visible_prefix_of_text, is_still_streaming)`.
    /// Once finished, schedules ZERO animation frames!
    pub fn sample<'a>(&self, full: &'a str, w: &mut Window, cx: &App) -> (bool, &'a str, bool) {
        if disabled_motion(cx) {
            return (false, full, false);
        }
        let total_graphemes = full.graphemes(true).count();
        let total_secs = self.think_secs + (total_graphemes as f32 / self.chars_per_sec) + 0.04;
        let age = self.clock.age(cx);
        if age >= total_secs {
            return (false, full, false);
        }
        let _ = self.clock.time(total_secs, w, cx);
        if age < self.think_secs {
            return (true, "", true);
        }
        let stream_age = age - self.think_secs;
        let shown = ((stream_age * self.chars_per_sec).floor() as usize).clamp(1, total_graphemes);
        if shown >= total_graphemes {
            return (false, full, false);
        }
        let byte_end = full
            .grapheme_indices(true)
            .nth(shown)
            .map_or(full.len(), |(idx, _)| idx);
        (false, &full[..byte_end], true)
    }
}

// ── Continuous Spinners, Voice Waveform & Morphing Icons ────────────────────

#[derive(IntoElement)]
struct LiveSpinner {
    id: ElementId,
    active: bool,
    side: f32,
    color: Hsla,
}

impl RenderOnce for LiveSpinner {
    fn render(self, w: &mut Window, cx: &mut App) -> impl IntoElement {
        let st = w.use_keyed_state(pro_eid(&self.id, "spin"), cx, |_, inner_cx| {
            let mut c = PhaseClock::default();
            c.restart(inner_cx);
            c
        });
        let turn = if self.active && !disabled_motion(cx) {
            w.request_animation_frame();
            st.read(cx).age(cx) * 1.25
        } else {
            0.12
        };
        glyph::spinner(turn, self.side, self.color)
    }
}

pub(super) fn live_spinner(
    id: impl Into<ElementId>,
    active: bool,
    side: f32,
    color: Hsla,
) -> AnyElement {
    LiveSpinner {
        id: id.into(),
        active,
        side,
        color,
    }
    .into_any_element()
}

#[derive(IntoElement)]
struct VoiceWaveform {
    id: ElementId,
    color: Hsla,
}

impl RenderOnce for VoiceWaveform {
    fn render(self, w: &mut Window, cx: &mut App) -> impl IntoElement {
        let st = w.use_keyed_state(pro_eid(&self.id, "wave"), cx, |_, inner_cx| {
            let mut c = PhaseClock::default();
            c.restart(inner_cx);
            c
        });
        let secs = if disabled_motion(cx) {
            0.5
        } else {
            w.request_animation_frame();
            st.read(cx).age(cx)
        };
        let phases: [f32; 7] = [0.0, 0.85, 1.7, 2.55, 3.4, 4.25, 5.1];
        div().h(px(18.)).flex().items_center().gap(px(2.)).children(
            phases.into_iter().enumerate().map(|(i, ph)| {
                let amp = 0.5 + 0.5 * (secs * 6.8 + ph).sin() * (secs * 2.9 + i as f32).cos();
                let bar_h = (3.5 + 12.5 * amp.clamp(0.08, 1.)).round();
                div().w(px(2.)).h(px(bar_h)).rounded_full().bg(self.color)
            }),
        )
    }
}

pub(super) fn voice_waveform(id: impl Into<ElementId>, color: Hsla) -> AnyElement {
    VoiceWaveform {
        id: id.into(),
        color,
    }
    .into_any_element()
}

struct MorphIconState {
    on: bool,
    slide: Slide,
    clock: PhaseClock,
}

#[derive(IntoElement)]
struct MorphToggleIcon {
    id: ElementId,
    pair: [Glyph; 2],
    on: bool,
    side: f32,
    ink: Hsla,
    surface: Hsla,
}

impl RenderOnce for MorphToggleIcon {
    fn render(self, w: &mut Window, cx: &mut App) -> impl IntoElement {
        let init_on = self.on;
        let st = w.use_keyed_state(pro_eid(&self.id, "micon"), cx, |_, _| MorphIconState {
            on: init_on,
            slide: Slide::snappy(f32::from(init_on)),
            clock: PhaseClock::default(),
        });
        let (t, age) = st.update(cx, |s, cx| {
            if s.on != self.on {
                s.on = self.on;
                s.slide.set(f32::from(self.on), cx);
                s.clock.restart(cx);
            }
            (s.slide.get(w, cx).clamp(0., 1.), s.clock.time(0.60, w, cx))
        });
        morph_mark(
            self.pair,
            t,
            age,
            self.side,
            self.ink,
            self.ink,
            self.surface,
        )
    }
}

#[derive(IntoElement)]
struct ArriveIn {
    id: ElementId,
    delay_secs: f32,
    rise_px: f32,
    child: AnyElement,
}

impl RenderOnce for ArriveIn {
    fn render(self, w: &mut Window, cx: &mut App) -> impl IntoElement {
        let st = w.use_keyed_state(pro_eid(&self.id, "arrive"), cx, |_, inner_cx| {
            let mut c = PhaseClock::default();
            c.restart(inner_cx);
            c
        });
        let span = 0.18;
        let end = self.delay_secs + span;
        let age = st.read(cx).time(end, w, cx);
        let raw = ((age - self.delay_secs) / span).clamp(0., 1.);
        let t = pro_ease(raw);
        div()
            .relative()
            .top(px(self.rise_px * (1. - t)))
            .opacity(t)
            .child(self.child)
    }
}

/// Deterministic `PhaseClock`-driven entrance settle (`pro_ease` `180ms`, zero idle frames once settled).
pub(super) fn arrive(
    element: impl IntoElement,
    id: impl Into<ElementId>,
    delay_ms: u64,
    rise_px: f32,
) -> AnyElement {
    ArriveIn {
        id: id.into(),
        delay_secs: delay_ms as f32 / 1000.,
        rise_px,
        child: element.into_any_element(),
    }
    .into_any_element()
}

pub(super) fn morph_toggle_icon(
    id: impl Into<ElementId>,
    pair: [Glyph; 2],
    on: bool,
    side: f32,
    ink: Hsla,
    surface: Hsla,
) -> AnyElement {
    MorphToggleIcon {
        id: id.into(),
        pair,
        on,
        side,
        ink,
        surface,
    }
    .into_any_element()
}
