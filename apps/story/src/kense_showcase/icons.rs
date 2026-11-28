//! Verbatim vector icons, brand marks, and surface textures from KStack, KStudio, KWork, and K.

use gpui::{prelude::*, *};
use kui::primitives::pro_icons::{ProIcon, pro_app_artwork, pro_icon};

// Verbatim from KWrok `ui_primitives.rs` & KStudio `assets/icons/*.svg`
const SVG_FILE_DIFF: &str = r#"<rect width="18" height="18" x="3" y="3" rx="3" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 7.2v5.2m-2.6-2.6h5.2m-5.2 6.2h5.2" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>"#;
const SVG_HANDOFF: &str = r#"<path d="M4 9H17.5L14 5.5" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.9"/><path d="M20 15H6.5L10 18.5" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.9"/>"#;
const SVG_GAUGE: &str = r#"<path d="m12 14 4-4" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/><path d="M3.34 19a10 10 0 1 1 17.32 0" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>"#;
const SVG_BOX: &str = r#"<path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="m3.3 7 8.7 5 8.7-5M12 22V12" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>"#;
const SVG_WORKFLOW: &str = r#"<rect width="7" height="7" x="3" y="3" rx="1.8" fill="none" stroke="currentColor" stroke-width="1.85"/><path d="M6.5 10v4.5a2 2 0 0 0 2 2H13" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/><rect width="7" height="7" x="13" y="13" rx="1.8" fill="none" stroke="currentColor" stroke-width="1.85"/>"#;
const SVG_SERVER: &str = r#"<rect width="20" height="8" x="2" y="2" rx="2" fill="none" stroke="currentColor" stroke-width="1.8"/><rect width="20" height="8" x="2" y="14" rx="2" fill="none" stroke="currentColor" stroke-width="1.8"/><circle cx="6" cy="6" r="1" fill="currentColor"/><circle cx="6" cy="18" r="1" fill="currentColor"/>"#;
const SVG_MONITOR: &str = r#"<rect width="20" height="14" x="2" y="3" rx="2" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M8 21h8m-4-4v4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>"#;
const SVG_LAPTOP: &str = r#"<path d="M18 5a2 2 0 0 1 2 2v8.5l1.2 2.2a1 1 0 0 1-.9 1.3H3.7a1 1 0 0 1-.9-1.3L4 15.5V7a2 2 0 0 1 2-2Z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/><path d="M4 15.8h16" fill="none" stroke="currentColor" stroke-width="1.8"/>"#;
const SVG_POWER: &str = r#"<path d="M12 2v10" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/><path d="M18.4 6.6a9 9 0 1 1-12.77.04" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>"#;
const SVG_CLOUD: &str = r#"<path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>"#;
const SVG_FLASK: &str = r#"<path d="M10 2v7.31L4.72 18.55A2 2 0 0 0 6.46 21.5h11.08a2 2 0 0 0 1.74-2.95L14 9.31V2" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.5 2h7M7 15h10" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>"#;
const SVG_GPU: &str = r#"<rect x="2" y="6" width="20" height="12" rx="2" fill="none" stroke="currentColor" stroke-width="1.8"/><circle cx="8" cy="12" r="2.5" fill="none" stroke="currentColor" stroke-width="1.7"/><circle cx="15.5" cy="12" r="2.5" fill="none" stroke="currentColor" stroke-width="1.7"/><path d="M6 18v3m4-3v3" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>"#;
const SVG_LOGOUT: &str = r#"<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/><path d="m16 17 5-5-5-5M21 12H9" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>"#;
const SVG_SPINNER: &str = r#"<path d="M21 12a9 9 0 1 1-6.219-8.56" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"/>"#;
const SVG_HEART_MON: &str = r#"<path d="M19.5 12.57 12 20l-7.5-7.43A5 5 0 1 1 12 6a5 5 0 1 1 7.5 6.57Z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>"#;
const SVG_SHEET_GRID: &str = r#"<rect x="3" y="4" width="18" height="16" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M3 9.5H21M9.5 9.5V20" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>"#;

// Verbatim from KWrok `assets/icons/agents/codex.svg`
const SVG_CODEX: &str = r#"<path fill="currentColor" d="M22.282 9.821a5.985 5.985 0 0 0-.516-4.91 6.046 6.046 0 0 0-6.51-2.9A6.065 6.065 0 0 0 4.981 4.18a5.985 5.985 0 0 0-3.998 2.9 6.046 6.046 0 0 0 .743 7.097 5.98 5.98 0 0 0 .51 4.911 6.051 6.051 0 0 0 6.515 2.9A5.985 5.985 0 0 0 13.26 24a6.056 6.056 0 0 0 5.772-4.206 5.99 5.99 0 0 0 3.997-2.9 6.056 6.056 0 0 0-.747-7.073zM13.26 22.43a4.476 4.476 0 0 1-2.876-1.04l.141-.081 4.779-2.758a.795.795 0 0 0 .392-.681v-6.737l2.02 1.168a.071.071 0 0 1 .038.052v5.583a4.504 4.504 0 0 1-4.494 4.494zM3.6 18.304a4.47 4.47 0 0 1-.535-3.014l.142.085 4.783 2.759a.771.771 0 0 0 .78 0l5.843-3.369v2.332a.08.08 0 0 1-.033.062L9.74 19.95a4.5 4.5 0 0 1-6.14-1.646zM2.34 7.896a4.485 4.485 0 0 1 2.366-1.973V11.6a.766.766 0 0 0 .388.676l5.815 3.355-2.02 1.168a.076.076 0 0 1-.071 0l-4.83-2.786A4.504 4.504 0 0 1 2.34 7.872zm16.597 3.855l-5.833-3.387L15.119 7.2a.076.076 0 0 1 .071 0l4.83 2.791a4.494 4.494 0 0 1-.676 8.105v-5.678a.79.79 0 0 0-.407-.667zm2.01-3.023l-.141-.085-4.774-2.782a.776.776 0 0 0-.785 0L9.409 9.23V6.897a.066.066 0 0 1 .028-.061l4.83-2.787a4.5 4.5 0 0 1 6.68 4.66zm-12.64 4.135l-2.02-1.164a.08.08 0 0 1-.038-.057V6.075a4.5 4.5 0 0 1 7.375-3.453l-.142.08L8.704 5.46a.795.795 0 0 0-.393.681zm1.097-2.365l2.602-1.5 2.607 1.5v2.999l-2.597 1.5-2.607-1.5z"/>"#;

// Verbatim from KWrok `assets/icons/agents/claude.svg`
const SVG_CLAUDE: &str = r#"<path fill="currentColor" d="M5.07306 17.7192L9.99106 14.9614L10.0721 14.7199L9.99106 14.5854H9.74786L8.92369 14.5352L6.11341 14.46L3.68143 14.3597L1.31701 14.2344L0.722529 14.109L0.168579 13.3694L0.222623 13.0059L0.722529 12.6675L1.43861 12.7301L3.0194 12.8429L5.39733 13.0059L7.11322 13.1062L9.66679 13.3694H10.0721L10.1262 13.2065L9.99106 13.1062L9.88297 13.0059L7.42397 11.3387L4.76231 9.58378L3.37068 8.56843L2.62758 8.05448L2.24927 7.57814L2.08714 6.52518L2.76269 5.77306L3.68143 5.83574L3.91112 5.89842L4.84338 6.61293L6.82949 8.15476L9.4236 10.0601L9.80191 10.3735L9.95424 10.2707L9.97755 10.198L9.80191 9.9097L8.39676 7.36504L6.89705 4.77024L6.2215 3.69221L6.04585 3.05291C5.97781 2.78463 5.93777 2.56267 5.93777 2.28826L6.70789 1.2353L7.14024 1.09741L8.18059 1.2353L8.61294 1.61136L9.26147 3.09052L10.3018 5.40954L11.9231 8.56843L12.396 9.50857L12.6527 10.3735L12.7473 10.6367H12.9094V10.4863L13.0445 8.70631L13.2877 6.52518L13.5309 3.71728L13.612 2.92756L14.0038 1.97488L14.7875 1.46093L15.3954 1.74925L15.8954 2.46376L15.8278 2.92756L15.5306 4.85799L14.9496 7.87899L14.5713 9.9097H14.7875L15.0442 9.64646L16.071 8.29265L17.7869 6.13659L18.5435 5.28419L19.4352 4.34404L20.0027 3.89277H21.0836L21.8672 5.07109L21.5159 6.28701L20.408 7.69096L19.4893 8.88181L18.172 10.6467L17.3545 12.0658L17.4278 12.1828L17.6248 12.166L20.5972 11.5267L22.205 11.2384L24.1235 10.9125L24.9882 11.3136L25.0828 11.7273L24.745 12.5672L22.6914 13.0686L20.2864 13.5575L16.7051 14.4005L16.6655 14.4324L16.7123 14.5018L18.3273 14.648L19.0164 14.6856H20.7053L23.8533 14.9238L24.6775 15.4628L25.1639 16.1272L25.0828 16.6411L23.8128 17.2804L22.1104 16.8793L18.1247 15.9266L16.7601 15.5882H16.5709V15.701L17.7058 16.8166L19.8 18.6969L22.4076 21.1288L22.5428 21.7304L22.205 22.2068L21.8537 22.1566L19.5568 20.4268L18.6651 19.6496L16.6655 17.9573H16.5304V18.1328L16.9897 18.8097L19.4352 22.4826L19.5568 23.6107L19.3812 23.9743L18.7462 24.1999L18.0571 24.0745L16.6114 22.0564L15.1387 19.8L13.9498 17.7693L13.8062 17.86L13.0986 25.4158L12.7743 25.8044L12.0177 26.0927L11.3827 25.6164L11.0449 24.8392L11.3827 23.2974L11.788 21.2917L12.1123 19.6997L12.4095 17.7192L12.5911 17.0575L12.575 17.0133L12.43 17.0376L10.9368 19.0855L8.66698 22.1566L6.87002 24.0745L6.43767 24.25L5.69457 23.8614L5.76212 23.172L6.18096 22.5578L8.66698 19.3989L10.1667 17.4309L11.1333 16.3012L11.1239 16.1378L11.0705 16.1332L4.46507 20.4393L3.28961 20.5897L2.7762 20.1134L2.84375 19.3362L3.08695 19.0855L5.07306 17.7192Z"/>"#;

// Verbatim from `klang/vscode/fileicons/klang-dark-icon.svg`
const SVG_KLANG_MARK: &str =
    r#"<path fill="currentColor" d="M6 4H12V28H6ZM13 16L23 4H30L20 16L30 28H22Z"/>"#;

// Verbatim from KStudio `assets/icons/agent-github.svg`
const SVG_GITHUB: &str = r#"<path fill="currentColor" d="M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12"/>"#;

// KStack faceted mark (`kstack-wordmark.svg`: geometric K body + 3 stacked cobalt bars)
const SVG_KSTACK_BODY: &str = r#"<path fill="currentColor" d="M8 22L22 8V31L31 22L35 27L24 37H38L58 58H39L22 41V50L10 58C8.8 58.6 8 57.8 8 56.5ZM29 16L35 12L42.5 22L38 26ZM41.5 15L47.5 12L51.5 17.5L46 21.5ZM51 9.8L55 10.5L58 8L53.5 13.5Z"/>"#;
const SVG_KSTACK_ACCENT: &str = r#"<path fill="currentColor" d="M25 9.5C26.2 8.2 27.6 8 29.5 8H32L35 12L29 16ZM37.5 8H44.5L47.5 12L41.5 15ZM49.5 8H57.5L55 10.5L51 9.8Z"/>"#;

fn svg_sym(
    key: &'static str,
    view_box: &'static str,
    inner: &'static str,
    side: f32,
    color: Hsla,
) -> AnyElement {
    let doc = format!(
        r#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view_box}" fill="none">{inner}</svg>"#
    );
    let bytes: std::sync::Arc<[u8]> = doc.into_bytes().into();
    let cache_path: SharedString = format!("kense-showcase/{key}.svg").into();
    canvas(
        |_, _, _| (),
        move |bounds, (), window, cx| {
            if f32::from(bounds.size.width) <= 0. || f32::from(bounds.size.height) <= 0. {
                return;
            }
            let _ = window.paint_svg(
                bounds,
                cache_path.clone(),
                Some(bytes.as_ref()),
                TransformationMatrix::default(),
                color,
                cx,
            );
        },
    )
    .size(px(side))
    .flex_none()
    .into_any_element()
}

pub(super) fn p_icon(icon: ProIcon, side: f32, color: impl Into<Hsla>) -> AnyElement {
    pro_icon(icon, side, color.into())
}

pub(super) fn file_diff_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("file-diff", "0 0 24 24", SVG_FILE_DIFF, side, color.into())
}

pub(super) fn handoff_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("handoff", "0 0 24 24", SVG_HANDOFF, side, color.into())
}

pub(super) fn gauge_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("gauge", "0 0 24 24", SVG_GAUGE, side, color.into())
}

pub(super) fn box_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("box", "0 0 24 24", SVG_BOX, side, color.into())
}

pub(super) fn workflow_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("workflow", "0 0 24 24", SVG_WORKFLOW, side, color.into())
}

pub(super) fn server_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("server", "0 0 24 24", SVG_SERVER, side, color.into())
}

pub(super) fn monitor_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("monitor", "0 0 24 24", SVG_MONITOR, side, color.into())
}

pub(super) fn laptop_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("laptop", "0 0 24 24", SVG_LAPTOP, side, color.into())
}

pub(super) fn power_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("power", "0 0 24 24", SVG_POWER, side, color.into())
}

pub(super) fn cloud_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("cloud", "0 0 24 24", SVG_CLOUD, side, color.into())
}

pub(super) fn flask_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("flask", "0 0 24 24", SVG_FLASK, side, color.into())
}

pub(super) fn gpu_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("gpu", "0 0 24 24", SVG_GPU, side, color.into())
}

pub(super) fn logout_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("logout", "0 0 24 24", SVG_LOGOUT, side, color.into())
}

pub(super) fn spinner_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("spinner", "0 0 24 24", SVG_SPINNER, side, color.into())
}

pub(super) fn heart_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("heart", "0 0 24 24", SVG_HEART_MON, side, color.into())
}

pub(super) fn sheet_icon(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("sheet", "0 0 24 24", SVG_SHEET_GRID, side, color.into())
}

pub(super) fn codex_mark(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("codex", "0 0 24 24", SVG_CODEX, side, color.into())
}

pub(super) fn codex_app_badge(side: f32) -> Div {
    div()
        .size(px(side))
        .flex_none()
        .rounded(px(4.))
        .bg(rgb(0x4361ee))
        .flex()
        .items_center()
        .justify_center()
        .child(codex_mark(side * 0.68, rgb(0xffffff)))
}

pub(super) fn claude_mark(side: f32) -> AnyElement {
    svg_sym(
        "claude",
        "0 0 26 28",
        SVG_CLAUDE,
        side,
        rgb(0xd97757).into(),
    )
}

pub(super) fn opencode_mark(side: f32, dark: bool) -> Div {
    let fg = if dark { rgb(0xeeeeee) } else { rgb(0x18181b) };
    div()
        .size(px(side))
        .flex_none()
        .rounded(px(2.5))
        .border_2()
        .border_color(fg)
        .flex()
        .items_center()
        .justify_center()
        .child(
            div()
                .w(px(side * 0.42))
                .h(px(side * 0.52))
                .bg(fg.opacity(0.28)),
        )
}

pub(super) fn github_mark(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("github", "0 0 24 24", SVG_GITHUB, side, color.into())
}

pub(super) fn klang_mark(side: f32, color: impl Into<Hsla>) -> AnyElement {
    svg_sym("klang", "0 0 32 32", SVG_KLANG_MARK, side, color.into())
}

/// Faceted KStack mark (`kstack-wordmark.svg`: geometric K + 3 stacked cobalt bars).
pub(super) fn kstack_mark(side: f32, dark: bool) -> AnyElement {
    let body_c: Hsla = if dark {
        rgb(0xf5f5f7).into()
    } else {
        rgb(0x141619).into()
    };
    let acc_c: Hsla = if dark {
        rgb(0x5b76ff).into()
    } else {
        rgb(0x4a67ff).into()
    };
    div()
        .relative()
        .size(px(side))
        .flex_none()
        .child(div().absolute().inset_0().child(svg_sym(
            "kstack-body",
            "0 0 64 64",
            SVG_KSTACK_BODY,
            side,
            body_c,
        )))
        .child(div().absolute().inset_0().child(svg_sym(
            "kstack-accent",
            "0 0 64 64",
            SVG_KSTACK_ACCENT,
            side,
            acc_c,
        )))
        .into_any_element()
}

pub(super) fn kense_prism_mark(side: f32, cx: &App) -> AnyElement {
    pro_app_artwork("kense", side, cx).unwrap_or_else(|| klang_mark(side, rgb(0xffffff)))
}

/// Exact KWrok top-left warm copper-amber sidebar crest (`kwrok-workbench.png`).
pub(super) fn kwork_sidebar_crest(dark: bool) -> Div {
    let glow_a = if dark {
        rgba(0xe07a483b)
    } else {
        rgba(0xfb923c40)
    };
    let glow_b = if dark {
        rgba(0xa6455322)
    } else {
        rgba(0xf43f5e24)
    };
    let side_bg = if dark { rgb(0x1b1b1e) } else { rgb(0xf4f4f5) };

    div()
        .absolute()
        .top(px(-28.))
        .left(px(-20.))
        .w(px(230.))
        .h(px(96.))
        .overflow_hidden()
        .child(
            div()
                .w(px(170.))
                .h(px(74.))
                .rounded_full()
                .bg(linear_gradient(
                    165.,
                    linear_color_stop(glow_a, 0.0),
                    linear_color_stop(side_bg.opacity(0.0), 1.0),
                )),
        )
        .child(
            div()
                .absolute()
                .top(px(6.))
                .left(px(56.))
                .w(px(140.))
                .h(px(64.))
                .rounded_full()
                .bg(linear_gradient(
                    180.,
                    linear_color_stop(glow_b, 0.0),
                    linear_color_stop(side_bg.opacity(0.0), 1.0),
                )),
        )
}
