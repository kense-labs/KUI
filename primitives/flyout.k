// Flyout anchor positioning & viewport collision flipping for popovers, menus, and tooltips.
// Exact 1:1 port of KUI registry/src/primitives/flyout.rs.

namespace kui;

import std;
import engine.geom;

enum FlyoutSide {
    Bottom,
    Top,
    Right,
    Left,
}

enum FlyoutAlign {
    Start,
    Center,
    End,
}

fn place_flyout_with_side(
    anchor: kui_ui::Bounds,
    content_w: f32,
    content_h: f32,
    viewport_w: f32,
    viewport_h: f32,
    side: FlyoutSide = FlyoutSide.Bottom,
    align: FlyoutAlign = FlyoutAlign.Start,
    offset: f32 = 6.0,
    margin: f32 = 8.0,
) -> kgpui::Point, FlyoutSide {
    var x = anchor.origin.x;
    var y = anchor.bottom() + offset;
    var chosen = side;

    match side {
        Bottom => {
            y = anchor.bottom() + offset;
            if y + content_h > viewport_h - margin
                && (anchor.origin.y - offset - content_h >= margin || anchor.origin.y > viewport_h - anchor.bottom())
            {
                y = anchor.origin.y - offset - content_h;
                chosen = FlyoutSide.Top;
            }
        },
        Top => {
            y = anchor.origin.y - offset - content_h;
            if y < margin
                && (anchor.bottom() + offset + content_h <= viewport_h - margin || viewport_h - anchor.bottom() > anchor.origin.y)
            {
                y = anchor.bottom() + offset;
                chosen = FlyoutSide.Bottom;
            }
        },
        Right => {
            x = anchor.right() + offset;
            y = anchor.origin.y;
            if x + content_w > viewport_w - margin
                && (anchor.origin.x - offset - content_w >= margin || anchor.origin.x > viewport_w - anchor.right())
            {
                x = anchor.origin.x - offset - content_w;
                chosen = FlyoutSide.Left;
            }
        },
        Left => {
            x = anchor.origin.x - offset - content_w;
            y = anchor.origin.y;
            if x < margin
                && (anchor.right() + offset + content_w <= viewport_w - margin || viewport_w - anchor.right() > anchor.origin.x)
            {
                x = anchor.right() + offset;
                chosen = FlyoutSide.Right;
            }
        },
    }

    if chosen == FlyoutSide.Bottom || chosen == FlyoutSide.Top {
        match align {
            Start => { x = anchor.origin.x; },
            Center => { x = anchor.origin.x + (anchor.size.width - content_w) * 0.5; },
            End => { x = anchor.right() - content_w; },
        }
    } else {
        match align {
            Start => { y = anchor.origin.y; },
            Center => { y = anchor.origin.y + (anchor.size.height - content_h) * 0.5; },
            End => { y = anchor.bottom() - content_h; },
        }
    }

    x = min(max(margin, x), max(margin, viewport_w - margin - content_w));
    y = min(max(margin, y), max(margin, viewport_h - margin - content_h));
    return kui_ui::point(x, y), chosen;
}

fn place_flyout(
    anchor: kui_ui::Bounds,
    content_w: f32,
    content_h: f32,
    viewport_w: f32,
    viewport_h: f32,
    side: FlyoutSide = FlyoutSide.Bottom,
    align: FlyoutAlign = FlyoutAlign.Start,
    offset: f32 = 6.0,
    margin: f32 = 8.0,
) -> kgpui::Point {
    let pt, _ = place_flyout_with_side(
        anchor,
        content_w,
        content_h,
        viewport_w,
        viewport_h,
        side,
        align,
        offset,
        margin,
    );
    pt
}

// Prefer below the trigger. Flip above when it leaves more room (matching Rust TriggerBounds::place).
// Returns (anchor_edge_point, above): when `above` is true, y is `anchor.top() - gap` (Anchor::BottomLeft);
// when `above` is false, y is `anchor.bottom() + gap` (Anchor::TopLeft).
fn place_anchor_box(
    anchor: kui_ui::Bounds,
    viewport_w: f32,
    viewport_h: f32,
    est_h: f32,
    gap: f32 = 6.0,
    margin: f32 = 10.0,
) -> kgpui::Point, bool {
    let x = min(max(margin, anchor.origin.x), max(margin, viewport_w - margin));
    if anchor.bottom() + gap + est_h > viewport_h - margin && anchor.origin.y > viewport_h - anchor.bottom() {
        return kui_ui::point(x, anchor.origin.y - gap), true;
    }
    return kui_ui::point(x, anchor.bottom() + gap), false;
}
