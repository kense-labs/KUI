//! Bilingual KWork official product site (`/kwork/`) and download hub (`/kwork/download/`).
//!
//! Designed with pure Kense monochrome studio restraint: serene negative space, hairline
//! architecture, immediate live GPUI workbench, and subtle physics-driven interactive motion.

use crate::{company, controls::button, esc};

pub const CSS: &str = include_str!("../kwork/kwork.css");

/// Centralized GitHub Release metadata for `kense-labs/kwork`.
/// Baked statically at build time and dynamically hydrated in `website/client/src/kwork.rs`.
pub const RELEASE_TAG: &str = "v0.1.0";
pub const RELEASE_VERSION: &str = "0.1.0";
pub const RELEASE_URL: &str = "https://github.com/kense-labs/kwork/releases/tag/v0.1.0";
pub const RELEASES_INDEX_URL: &str = "https://github.com/kense-labs/kwork/releases";
pub const MAC_ARM64_URL: &str =
    "https://github.com/kense-labs/kwork/releases/download/v0.1.0/Kwork-0.1.0-macOS-arm64.dmg";
pub const MAC_ARM64_FILE: &str = "Kwork-0.1.0-macOS-arm64.dmg";
pub const MAC_ARM64_SIZE: &str = "132 MB · .dmg";
pub const MAC_ARM64_SHA256: &str =
    "ab88837dca54a3dd17d70f97b43a21624a8caf39ebbb7e2ec41f7cd8648141a0";
pub const WIN_X64_URL: &str = "https://github.com/kense-labs/kwork/releases/download/v0.1.0-windows-preview.1/KWork_0.1.0_x64-OneClick-UIFix-setup.exe";
pub const LINUX_RELEASE_URL: &str = "https://github.com/kense-labs/kwork/releases";

const KAR_INSTALL_CMD: &str =
    "cargo install --locked --git https://github.com/kense-labs/Kar.git --bin kar";
const KWORK_SOURCE_CMD: &str = "git clone https://github.com/kense-labs/kwork.git\ncd kwork\ncargo run --locked -p kar_desktop -- --workspace .";
const KAR_HEADLESS_CMD: &str =
    "kar chat --workspace . \"/goal refactor scheduler & run cargo test\"\nkar chat watch";
const MACOS_UNQUARANTINE_CMD: &str = "xattr -dr com.apple.quarantine /Applications/Kwork.app";
const LINUX_APPIMAGE_CMD: &str = "chmod +x Kwork-*.AppImage && ./Kwork-*.AppImage";
const SHA256_CHECK_CMD: &str = "shasum -a 256 ~/Downloads/Kwork-0.1.0-macOS-arm64.dmg";

fn tr<'a>(en: bool, zh: &'a str, english: &'a str) -> &'a str {
    if en { english } else { zh }
}

fn path(en: bool) -> &'static str {
    if en { "/en" } else { "" }
}

fn icon(name: &str, size: u8) -> String {
    let paths = match name {
        "download" => r#"<path d="M12 3v12m0 0-4.5-4.5M12 15l4.5-4.5M4 19h16"/>"#,
        "copy" => {
            r#"<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/>"#
        }
        "check" => r#"<path d="M5 12.5 9.5 17 19 7.5"/>"#,
        "terminal" => r#"<path d="M4 17 10 11 4 5M12 19h8"/>"#,
        "shield" => r#"<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>"#,
        "back" => r#"<path d="M19 12H5m6-7-7 7 7 7"/>"#,
        _ => r#"<path d="M5 12h14M13 5l7 7-7 7"/>"#,
    };
    format!(
        r#"<span class="kense-icon kense-icon-{name}" aria-hidden="true"><svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">{paths}</svg></span>"#
    )
}

fn os_svg(os: &str, size: u8) -> String {
    match os {
        "macos" => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M16.365 12.71c-.022-2.31 1.886-3.423 1.972-3.477-1.074-1.57-2.744-1.786-3.338-1.81-1.42-.144-2.773.837-3.494.837-.72 0-1.835-.816-3.016-.794-1.551.023-2.982.902-3.78 2.288-1.613 2.797-.412 6.94 1.158 9.21.768 1.11 1.682 2.357 2.882 2.313 1.157-.046 1.594-.748 2.993-.748 1.398 0 1.792.748 3.015.725 1.246-.023 2.034-1.132 2.798-2.246.883-1.29 1.247-2.54 1.269-2.605-.028-.012-2.436-.935-2.459-3.693ZM14.07 5.915c.636-.77 1.065-1.84.948-2.915-.917.037-2.027.611-2.685 1.381-.589.682-1.105 1.773-.966 2.823 1.023.08 2.067-.52 2.703-1.289Z"/></svg>"#
        ),
        "windows" => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M3 4.5 11.1 3.4v7.9H3V4.5Zm9.1-1.25L21 2v9.3h-8.9V3.25ZM3 12.7h8.1v7.9L3 19.5v-6.8Zm9.1 0H21V22l-8.9-1.25V12.7Z"/></svg>"#
        ),
        _ => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3c-2.6 0-4.4 2-4.4 5.1 0 1.9-.9 3.7-2 5.4-1 1.6-1.4 3.2-.6 4.5.8 1.3 2.4 1.5 3.8 1 .9-.3 2-.5 3.2-.5s2.3.2 3.2.5c1.4.5 3 .3 3.8-1 .8-1.3.4-2.9-.6-4.5-1.1-1.7-2-3.5-2-5.4C16.4 5 14.6 3 12 3Z"/><circle cx="10.4" cy="7.6" r=".8" fill="currentColor" stroke="none"/><circle cx="13.6" cy="7.6" r=".8" fill="currentColor" stroke="none"/><path d="M10.4 10.3c.9.6 2.3.6 3.2 0"/></svg>"#
        ),
    }
}

fn agent_svg(kind: &str, size: u8) -> String {
    match kind {
        "aster" => crate::brand_marks::emblem("kwork", size),
        "claude" => format!(
            r##"<svg width="{size}" height="{size}" viewBox="0 0 26 28" fill="none" aria-hidden="true"><path d="M5.073 17.719 9.991 14.961l.081-.241-.081-.135h-.243l-.824-.05-2.81-.075-2.432-.1-2.364-.126-.595-.125L.169 13.37l.054-.364.5-.338.716.063 1.58.113 2.378.163 1.716.1 2.554.263h.405l.054-.163-.135-.1-.108-.1-2.459-1.667-2.662-1.755-1.391-1.016-.743-.513-.378-.477-.162-1.053.675-.752.919.063.23.062.932.715 1.986 1.542 2.594 1.905.378.313.152-.102.024-.073-.176-.288-1.405-2.545-1.5-2.595-.675-1.078-.176-.639c-.068-.268-.108-.49-.108-.765l.77-1.053.432-.138 1.041.138.432.376.649 1.479 1.04 2.319 1.621 3.159.473.94.257.865.094.263h.162v-.15l.135-1.78.243-2.181.243-2.808.082-.79.391-.952.784-.514.608.288.5.715-.068.463-.297 1.931-.581 3.021-.378 2.03h.216l.257-.263 1.027-1.354 1.715-2.156.757-.852.892-.94.567-.451h1.081l.784 1.178-.352 1.216-1.108 1.404-.918 1.191-1.318 1.765-.817 1.419.073.117.197-.017 2.972-.639 1.608-.289 1.919-.325.864.401.095.413-.338.84-2.054.502-2.405.489-3.581.843-.04.032.047.069 1.615.146.689.038h1.689l3.148.238.824.539.487.664-.081.514-1.27.64-1.703-.402-3.985-.952-1.365-.339h-.189v.113l1.135 1.116 2.094 1.88 2.608 2.432.135.602-.338.476-.351-.05-2.297-1.73-.892-.777-1.999-1.692h-.136v.175l.46.677 2.445 3.673.122 1.128-.176.364-.635.225-.689-.125-1.446-2.018-1.472-2.256-1.189-2.031-.144.091-.707 7.556-.325.388-.756.289-.635-.477-.338-.777.338-1.542.405-2.005.324-1.592.298-1.981.181-.661-.016-.045-.145.025-1.493 2.048-2.27 3.071-1.797 1.918-.432.175-.743-.388.067-.69.419-.614 2.486-3.159 1.5-1.968.966-1.13-.009-.163-.053-.005-6.606 4.306-1.175.151-.514-.477.068-.777.243-.251 1.986-1.366Z" fill="#D97757"/></svg>"##
        ),
        "codex" => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M22.282 9.821a5.985 5.985 0 0 0-.516-4.91 6.046 6.046 0 0 0-6.51-2.9A6.065 6.065 0 0 0 4.981 4.18a5.985 5.985 0 0 0-3.998 2.9 6.046 6.046 0 0 0 .743 7.097 5.98 5.98 0 0 0 .51 4.911 6.051 6.051 0 0 0 6.515 2.9A5.985 5.985 0 0 0 13.26 24a6.056 6.056 0 0 0 5.772-4.206 5.99 5.99 0 0 0 3.997-2.9 6.056 6.056 0 0 0-.747-7.073zM13.26 22.43a4.476 4.476 0 0 1-2.876-1.04l.141-.081 4.779-2.758a.795.795 0 0 0 .392-.681v-6.737l2.02 1.168a.071.071 0 0 1 .038.052v5.583a4.504 4.504 0 0 1-4.494 4.494zM3.6 18.304a4.47 4.47 0 0 1-.535-3.014l.142.085 4.783 2.759a.771.771 0 0 0 .78 0l5.843-3.369v2.332a.08.08 0 0 1-.033.062L9.74 19.95a4.5 4.5 0 0 1-6.14-1.646zM2.34 7.896a4.485 4.485 0 0 1 2.366-1.973V11.6a.766.766 0 0 0 .388.676l5.815 3.355-2.02 1.168a.076.076 0 0 1-.071 0l-4.83-2.786A4.504 4.504 0 0 1 2.34 7.872zm16.597 3.855-5.833-3.387L15.119 7.2a.076.076 0 0 1 .071 0l4.83 2.791a4.494 4.494 0 0 1-.676 8.105v-5.678a.79.79 0 0 0-.407-.667zm2.01-3.023-.141-.085-4.774-2.782a.776.776 0 0 0-.785 0L9.409 9.23V6.897a.066.066 0 0 1 .028-.061l4.83-2.787a4.5 4.5 0 0 1 6.68 4.66zm-12.64 4.135-2.02-1.164a.08.08 0 0 1-.038-.057V6.075a4.5 4.5 0 0 1 7.375-3.453l-.142.08L8.704 5.46a.795.795 0 0 0-.393.681zm1.097-2.365 2.602-1.5 2.607 1.5v2.999l-2.597 1.5-2.607-1.5z"/></svg>"#
        ),
        "antigravity" => format!(
            r##"<svg width="{size}" height="{size}" viewBox="12 16 88 84" fill="none" aria-hidden="true"><path d="M89.7 93.7c4.66 3.5 11.66 1.16 5.25-5.25C75.7 69.78 79.78 18.45 55.87 18.45c-23.92 0-19.84 51.33-39.09 70-7 7 .58 8.75 5.25 5.25 18.08-12.25 16.92-33.83 33.84-33.83 16.91 0 15.75 21.58 33.83 33.83Z" fill="#3186FF"/><path d="M55.87 18.45c-15.4 0-18.8 25.1-27.1 46.8 9.2-8.4 17.6-13.9 27.1-13.9 9.5 0 17.9 5.5 27.1 13.9-8.3-21.7-11.7-46.8-27.1-46.8Z" fill="#60A5FA" fill-opacity="0.52"/></svg>"##
        ),
        "opencode" => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 240 300" fill="none" aria-hidden="true"><path d="M180 240H60V120H180V240Z" fill="currentColor" fill-opacity="0.24"/><path d="M180 60H60V240H180V60ZM240 300H0V0H240V300Z" fill="currentColor"/></svg>"#
        ),
        "cursor" => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 466.73 532.09" fill="currentColor" aria-hidden="true"><path d="M457.43 125.94 244.42 2.96c-6.84-3.95-15.28-3.95-22.12 0L9.3 125.94C3.55 129.26 0 135.4 0 142.05v247.99c0 6.65 3.55 12.79 9.3 16.11l213.01 122.98c6.84 3.95 15.28 3.95 22.12 0l213.01-122.98c5.75-3.32 9.3-9.46 9.3-16.11V142.05c0-6.65-3.55-12.79-9.3-16.11ZM444.05 151.99 238.42 508.15c-1.39 2.4-5.06 1.42-5.06-1.36V273.58c0-4.66-2.49-8.97-6.53-11.31L24.87 145.67c-2.4-1.39-1.42-5.06 1.36-5.06h411.26c5.84 0 9.49 6.33 6.57 11.39Z"/></svg>"#
        ),
        "deepseek" => format!(
            r##"<svg width="{size}" height="{size}" viewBox="0 -2 29 29" fill="#4D6BFE" aria-hidden="true"><path d="M26.517 3.395c-.282-.138-.403.125-.568.258-.057.044-.104.1-.152.152-.412.44-.894.73-1.523.695-.92-.052-1.706.237-2.4.941-.148-.868-.639-1.386-1.385-1.718-.39-.173-.785-.346-1.059-.721-.191-.268-.243-.565-.339-.859-.06-.177-.121-.358-.325-.389-.222-.034-.308.151-.395.307-.347.634-.482 1.334-.469 2.042.03 1.594.703 2.863 2.04 3.765.152.104.191.207.143.359-.091.31-.2.613-.295.924-.061.198-.152.242-.364.155-.734-.306-1.368-.76-1.928-1.308-.95-.92-1.81-1.934-2.882-2.729-.252-.186-.504-.358-.764-.523-1.094-1.062.143-1.934.43-2.038.3-.108.104-.479-.864-.475-.968.004-1.853.329-2.982.76-.165.065-.339.113-.516.152-1.025-.194-2.088-.238-3.199-.112-2.092.233-3.763 1.222-4.991 2.91C.254 7.972-.093 10.278.332 12.682c.446 2.535 1.74 4.633 3.728 6.274 2.061 1.7 4.436 2.535 7.145 2.375 1.645-.095 3.476-.315 5.542-2.064.521.26 1.068.363 1.975.44 1.398.122 2.695-.245 2.36-1.208-2.391-1.114-1.867-.661-2.344-1.028 1.215-1.437 3.071-3.993 3.644-7.472.056-.384.128-.925.12-1.236-.005-.19.039-.264.255-.286.6-.069 1.181-.233 1.715-.526 1.55-.847 2.175-2.237 2.322-3.904.022-.254-.004-.518-.274-.652Zm-13.503 15c-2.318-1.823-3.442-2.422-3.906-2.397-.434.026-.356.523-.26.847.1.32.23.54.412.82.126.186.213.462-.126.67-.746.462-2.044-.155-2.105-.186-1.51-.89-2.773-2.064-3.663-3.67-.86-1.545-1.359-3.204-1.441-4.974-.022-.427.104-.578.53-.656.56-.103 1.137-.125 1.696-.043 2.366.346 4.38 1.403 6.068 3.079.964.954 1.693 2.094 2.444 3.208.798 1.183 1.657 2.31 2.752 3.234.386.324.694.57.99.751-.89.1-2.375.121-3.391-.682Z"/></svg>"##
        ),
        "kimi" => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M19.514 7.342c.197.52.3 1.071.302 1.627 0 3.525-3.818 5.728-6.87 3.965-1.417-.818-2.289-2.329-2.289-3.965 0-3.323 3.428-5.538 6.458-4.176A10.61 10.61 0 0 0 10.655 2.612C4.772 2.614.005 7.381 0 13.265c.002 5.883 4.772 10.653 10.655 10.655 5.883-.004 10.651-4.773 10.655-10.655.002-2.11-.623-4.17-1.796-5.923ZM14.841 4.666c0 3.525 3.816 5.729 6.868 3.966A4.655 4.655 0 0 0 24 4.666C24 1.14 20.184-1.061 17.13.699A4.656 4.656 0 0 0 14.841 4.666Z"/></svg>"#
        ),
        _ => format!(
            r#"<svg width="{size}" height="{size}" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true"><path d="m.584 14.925.249-.262c1.172-1.233 2.335-2.455 1.625-4.182-.95-2.311-.397-5.019 1.363-6.78C5.65 1.87 8.343 1.41 10.593 2.336c.498.185.931.449 1.27.694l-1.879.869C8.235 3.164 6.231 3.664 5.008 4.888c-1.654 1.655-1.988 4.524-.05 6.378L-.335 16c.269-.37.589-.724.919-1.075Zm13.455-12.637L16.332 0l-.124.172c-1.742 2.402-2.593 3.577-1.91 6.516.466 1.996-.037 4.215-1.663 5.842-2.049 2.053-5.329 2.51-8.03.662l1.883-.873c1.724.678 3.61.38 4.966-.976 1.355-1.357 1.66-3.334.978-4.978-.13-.312-.518-.39-.79-.19L6.102 10.27l7.937-7.982Z"/></svg>"#
        ),
    }
}

fn copy_mark(glyph: &str) -> String {
    format!(
        r#"<span class="kense-copy-mark">{}{}</span>"#,
        icon(glyph, 14),
        icon("check", 14)
    )
}

fn copy_cmd_btn(en: bool, cmd: &str, caption: &str, class: &str) -> String {
    let aria = format!("{} · {cmd}", tr(en, "复制命令", "Copy command"));
    button(
        &format!(
            r#"class="{class}" data-copy="{}" data-kind="command" data-spring-copy aria-label="{}""#,
            esc(cmd),
            esc(&aria),
        ),
        &format!("<code>{}</code>{}", esc(caption), copy_mark("copy")),
    )
}

/// Primary OS-aware download CTA with monochrome anodized-platinum WebGL silk sheen (`[data-kwork-heat]`).
fn primary_os_download_button(en: bool, prefix: &str, id_attr: &str) -> String {
    let win_fallback = format!("{prefix}/kwork/download/#windows");
    let linux_fallback = format!("{prefix}/kwork/download/#linux");
    let lbl_mac = tr(en, "下载 macOS 客户端", "Download for macOS");
    let lbl_win = tr(en, "下载 Windows 客户端", "Download for Windows");
    let lbl_lin = tr(en, "下载 Linux 客户端", "Download for Linux");
    let meta_mac = "Apple Silicon · 132 MB .dmg";
    let meta_win = "Windows 10/11 · x64";
    let meta_lin = "x86_64 & ARM64";
    format!(
        r#"<a{id_attr} class="kwork-download-btn interactive" href="{mac_url}" data-kwork-heat data-kwork-os-primary data-kwork-dl="macos-arm64" data-href-macos="{mac_url}" data-href-windows="{win_url}" data-href-linux="{lin_url}" data-label-macos="{lbl_mac}" data-label-windows="{lbl_win}" data-label-linux="{lbl_lin}" data-meta-macos="{meta_mac}" data-meta-windows="{meta_win}" data-meta-linux="{meta_lin}">
  <canvas class="kwork-heat-canvas" aria-hidden="true"></canvas>
  <span class="kwork-dl-os-icons" aria-hidden="true">
    <span class="kwork-dl-os" data-os-icon="macos">{ico_mac}</span>
    <span class="kwork-dl-os" data-os-icon="windows" hidden>{ico_win}</span>
    <span class="kwork-dl-os" data-os-icon="linux" hidden>{ico_lin}</span>
  </span>
  <span class="kwork-dl-copy">
    <strong class="kwork-dl-label" data-kwork-os-label>{lbl_mac}</strong>
    <span class="kwork-dl-meta" data-kwork-os-meta>{meta_mac}</span>
  </span>
  <span class="kwork-dl-arrow" aria-hidden="true">{ico_dl}</span>
</a>"#,
        mac_url = MAC_ARM64_URL,
        win_url = win_fallback,
        lin_url = linux_fallback,
        ico_mac = os_svg("macos", 19),
        ico_win = os_svg("windows", 17),
        ico_lin = os_svg("linux", 18),
        ico_dl = icon("download", 17),
    )
}

/// Pure typographic 3D vertical spring-physics reel inside the Hero headline (`[data-kwork-reel]`).
/// Zero outer border boxes or colored badges—pure ink typography rolling smoothly on the baseline.
fn hero_capability_reel(en: bool) -> String {
    let slots = [
        (0, tr(en, "多智能体并行编排", "parallel multi-agent loops")),
        (1, tr(en, "同屏 Git Diff 审查", "side-by-side Git diffs")),
        (2, tr(en, "离线 Whisper 语音", "offline Whisper dictation")),
        (3, tr(en, "原生 Office 协同", "native Office documents")),
    ];
    let mut items = String::new();
    for (idx, text) in slots {
        let init_style = if idx == 0 {
            "opacity:1;transform:translate3d(0,0%,0) scale(1) rotateX(0deg)"
        } else {
            "opacity:0;transform:translate3d(0,105%,0) scale(0.92) rotateX(-14deg)"
        };
        items.push_str(&format!(
            r#"<span class="kwork-reel-ticket" data-kwork-slot="{idx}" style="{init_style}">{text}</span>"#
        ));
    }
    let aria = tr(en, "切换 KWork 核心能力", "Cycle KWork capabilities");
    format!(
        r#"<button type="button" class="kwork-reel" data-kwork-reel aria-label="{aria}"><span class="kwork-reel-aperture">{items}</span></button>"#
    )
}

/// Section 02: Clean Monochrome 4-Stage Interactive Workflow Theater (`#workflow`).
fn workflow_section(en: bool) -> String {
    let tabs = [
        (
            "plan",
            "01",
            tr(en, "只读架构规划", "Read-only /plan"),
            tr(
                en,
                "先扫描依赖图并生成可审查方案，确认后再写入文件",
                "Map dependencies inside a read-only boundary before editing files",
            ),
        ),
        (
            "swarm",
            "02",
            tr(en, "多智能体并行", "Parallel subagents"),
            tr(
                en,
                "主控 Aster 并发调度 Claude、Codex 与 Antigravity",
                "Dispatch Aster, Claude Code, Codex, and Antigravity concurrently",
            ),
        ),
        (
            "diff",
            "03",
            tr(en, "Worktree Diff 与测试", "Worktree diff & tests"),
            tr(
                en,
                "独立分支逐行对比变更，自动运行测试套件验证",
                "Inspect unified Git diffs in an isolated worktree with live cargo test",
            ),
        ),
        (
            "space",
            "04",
            tr(en, "离线语音与空间看板", "Offline voice & kanban"),
            tr(
                en,
                "内置 Whisper 本地听写直达草稿，任务跨列自动流转",
                "Dictate offline via Whisper Base and track agent cards across columns",
            ),
        ),
    ];

    let mut nav_html = String::new();
    for (idx, (id, num, title, desc)) in tabs.iter().enumerate() {
        let active = if idx == 0 { " is-active" } else { "" };
        let selected = if idx == 0 { "true" } else { "false" };
        let tab_idx = if idx == 0 { "0" } else { "-1" };
        nav_html.push_str(&format!(
            r#"<button type="button" class="kwork-stage-btn{active}" role="tab" aria-selected="{selected}" tabindex="{tab_idx}" aria-controls="kwork-stage-{id}" data-kwork-stage-btn="{id}">
  <div class="kwork-stage-btn-top">
    <span class="kwork-stage-num">{num}</span>
    <strong>{title}</strong>
  </div>
  <p>{desc}</p>
  <span class="kwork-stage-bar" aria-hidden="true"><i data-kwork-stage-fill="{id}"></i></span>
</button>"#
        ));
    }

    let mut wave_bars = String::new();
    for i in 0..44 {
        let h = 22 + ((i * 41 + (i % 5) * 13) % 74);
        wave_bars.push_str(&format!(
            r#"<i style="--bar-h:{h}%;--bar-d:{}ms"></i>"#,
            (i % 11) * 65
        ));
    }

    format!(
        r##"<section class="kwork-section" id="workflow" aria-labelledby="kwork-workflow-title">
  <div class="kense-shell">
    <div class="kwork-section-head kense-reveal">
      <p class="kwork-eyebrow">WORKFLOW</p>
      <h2 id="kwork-workflow-title">{title}</h2>
      <p>{desc}</p>
    </div>

    <div class="kwork-theater kense-reveal" data-kwork-factory data-active-stage="plan">
      <div class="kwork-stage-rail" role="tablist" aria-label="{rail_aria}">
        {nav_html}
      </div>

      <div class="kwork-stage-viewport">
        <!-- Stage 01 -->
        <div class="kwork-stage-scene is-active" role="tabpanel" id="kwork-stage-plan" data-kwork-stage-panel="plan">
          <div class="kwork-scene-head">
            <span class="kwork-scene-label">/plan · read-only</span>
            <span class="kwork-scene-meta">kar_desktop · dependency graph</span>
          </div>
          <p class="kwork-scene-quote">{p1_prompt}</p>
          <svg class="kwork-plan-graph" viewBox="0 0 600 144" fill="none" aria-hidden="true">
            <path class="kwork-wire-base" d="M126 72H224M352 72C378 72 384 32 414 32M352 72C378 72 384 112 414 112"/>
            <path class="kwork-wire-pulse" d="M126 72H224" pathLength="1"/>
            <path class="kwork-wire-pulse kwork-wire-pulse--d1" d="M352 72C378 72 384 32 414 32" pathLength="1"/>
            <path class="kwork-wire-pulse kwork-wire-pulse--d2" d="M352 72C378 72 384 112 414 112" pathLength="1"/>
            <g class="kwork-node">
              <rect x="12" y="48" width="114" height="48" rx="8"/>
              <text x="69" y="69" text-anchor="middle" class="kwork-svg-title">workspace</text>
              <text x="69" y="84" text-anchor="middle" class="kwork-svg-sub">14 crates</text>
            </g>
            <g class="kwork-node kwork-node--focus">
              <rect x="224" y="44" width="128" height="56" rx="8"/>
              <text x="288" y="68" text-anchor="middle" class="kwork-svg-title">scheduler.rs</text>
              <text x="288" y="84" text-anchor="middle" class="kwork-svg-sub">cycle guard</text>
            </g>
            <g class="kwork-node">
              <rect x="414" y="10" width="174" height="44" rx="8"/>
              <text x="501" y="29" text-anchor="middle" class="kwork-svg-title">kanban_board.rs</text>
              <text x="501" y="44" text-anchor="middle" class="kwork-svg-sub">state sync</text>
            </g>
            <g class="kwork-node">
              <rect x="414" y="90" width="174" height="44" rx="8"/>
              <text x="501" y="109" text-anchor="middle" class="kwork-svg-title">tests/rbac_e2e.rs</text>
              <text x="501" y="124" text-anchor="middle" class="kwork-svg-sub">+18 assertions</text>
            </g>
          </svg>
          <div class="kwork-plan-list">
            <div class="kwork-plan-row"><span class="kwork-dot-ok"></span><span>{p1_s1}</span><code>0.4s</code></div>
            <div class="kwork-plan-row"><span class="kwork-dot-ok"></span><span>{p1_s2}</span><code>0.8s</code></div>
            <div class="kwork-plan-row"><span class="kwork-dot-live"></span><span>{p1_s3}</span><span class="kwork-scene-action">{p1_cta} →</span></div>
          </div>
        </div>

        <!-- Stage 02 -->
        <div class="kwork-stage-scene" role="tabpanel" id="kwork-stage-swarm" data-kwork-stage-panel="swarm" hidden>
          <div class="kwork-scene-head">
            <span class="kwork-scene-label">Kar control plane · 4 agents</span>
            <span class="kwork-scene-meta">5h Quota 86% · BYO login</span>
          </div>
          <div class="kwork-swarm-layout">
            <div class="kwork-swarm-hub">
              <span class="kwork-swarm-ring" aria-hidden="true"></span>
              <span class="kwork-swarm-mark">{ico_aster}</span>
              <strong>Aster</strong>
              <small>{p2_hub}</small>
            </div>
            <svg class="kwork-swarm-wires" viewBox="0 0 96 200" fill="none" aria-hidden="true">
              <path class="kwork-wire-base" d="M2 100C42 100 44 30 94 30M2 100H94M2 100C42 100 44 170 94 170"/>
              <path class="kwork-wire-pulse" d="M2 100C42 100 44 30 94 30" pathLength="1"/>
              <path class="kwork-wire-pulse kwork-wire-pulse--d1" d="M2 100H94" pathLength="1"/>
              <path class="kwork-wire-pulse kwork-wire-pulse--d2" d="M2 100C42 100 44 170 94 170" pathLength="1"/>
            </svg>
            <div class="kwork-swarm-rows">
              <div class="kwork-worker-row">
                <div class="kwork-worker-top">{ico_claude}<strong>Claude Code</strong><span>streaming</span></div>
                <p>{p2_w1}</p>
                <div class="kwork-meter"><i style="--w-fill:88%"></i></div>
              </div>
              <div class="kwork-worker-row">
                <div class="kwork-worker-top">{ico_codex}<strong>OpenAI Codex</strong><span>verifying</span></div>
                <p>{p2_w2}</p>
                <div class="kwork-meter"><i style="--w-fill:74%"></i></div>
              </div>
              <div class="kwork-worker-row">
                <div class="kwork-worker-top">{ico_ag}<strong>Antigravity</strong><span>ready</span></div>
                <p>{p2_w3}</p>
                <div class="kwork-meter"><i style="--w-fill:94%"></i></div>
              </div>
            </div>
          </div>
        </div>

        <!-- Stage 03 -->
        <div class="kwork-stage-scene" role="tabpanel" id="kwork-stage-diff" data-kwork-stage-panel="diff" hidden>
          <div class="kwork-scene-head">
            <span class="kwork-scene-label">git worktree · feat/agent-space</span>
            <span class="kwork-scene-meta kwork-test-meta">cargo test · <strong data-kwork-test-count>166</strong> passed</span>
          </div>
          <div class="kwork-diff-meta">
            <code>crates/kar_desktop/src/space/board.rs</code>
            <span class="kwork-diff-delta"><b class="plus">+18</b> <b class="minus">-3</b></span>
          </div>
          <div class="kwork-diff-stream">
            <div class="kwork-dline"><span>41</span><code>pub fn delete_task_and_unblock(&amp;mut self, id: TaskId) &#123;</code></div>
            <div class="kwork-dline kwork-dline--del"><span>42</span><code>-   self.tasks.remove(&amp;id);</code></div>
            <div class="kwork-dline kwork-dline--add"><span>42</span><code>+   self.tasks.remove(&amp;id);</code></div>
            <div class="kwork-dline kwork-dline--add"><span>43</span><code>+   self.clear_downstream_blockers(id);</code></div>
            <div class="kwork-dline kwork-dline--add"><span>44</span><code>+   self.sync_inline_editor_focus();</code></div>
            <div class="kwork-dline"><span>45</span><code>&#125;</code></div>
          </div>
          <div class="kwork-diff-foot">
            <span>{p3_note}</span>
            <span class="kwork-scene-action">{p3_chip}</span>
          </div>
        </div>

        <!-- Stage 04 -->
        <div class="kwork-stage-scene" role="tabpanel" id="kwork-stage-space" data-kwork-stage-panel="space" hidden>
          <div class="kwork-scene-head">
            <span class="kwork-scene-label">Whisper Base Q8_0 · offline</span>
            <span class="kwork-scene-meta">0 ms cloud upload</span>
          </div>
          <div class="kwork-voice-area">
            <div class="kwork-waveform" aria-hidden="true">{wave_bars}</div>
            <p class="kwork-voice-transcript">“{p4_transcript}”</p>
          </div>
          <div class="kwork-kanban-mini" aria-hidden="true">
            <div class="kwork-kb-col">
              <span class="kwork-kb-head">IN PROGRESS</span>
              <div class="kwork-kb-card"><span>RBAC Matrix</span><small>Codex</small></div>
              <div class="kwork-kb-card kwork-kb-card--gliding"><span>Webhook E2E</span><small>Aster</small></div>
            </div>
            <div class="kwork-kb-col">
              <span class="kwork-kb-head">REVIEW</span>
              <div class="kwork-kb-slot-ghost"></div>
              <div class="kwork-kb-card"><span>Kantor .xlsx</span><small>Claude</small></div>
            </div>
            <div class="kwork-kb-col">
              <span class="kwork-kb-head">DONE</span>
              <div class="kwork-kb-card"><span>v0.1.0 DMG</span><small>166 ✓</small></div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "从规划、并行改码到测试审查，在一个窗口闭环",
            "Plan, parallelize, verify diffs, and ship in one window."
        ),
        desc = tr(
            en,
            "悬停暂停、点击切换每个环节。所有步骤均运行在你本机的目录与独立 Git Worktree 之中。",
            "Hover to pause or click any stage. Every step runs natively inside your local repository and isolated Git worktrees."
        ),
        rail_aria = tr(en, "KWork 四阶段工作流", "KWork four-stage workflow"),
        p1_prompt = tr(
            en,
            "“重构看板循环依赖防护，删除阻塞任务时自动解除下游锁定，并补齐端到端测试。”",
            "“Guard against circular task dependencies, auto-unblock downstream cards on delete, and add E2E tests.”"
        ),
        p1_s1 = tr(
            en,
            "扫描工作区有向无环图（DAG）与下游阻塞索引",
            "Indexed workspace task DAG and blocker edges"
        ),
        p1_s2 = tr(
            en,
            "定位 3 处状态流转入口并生成零破坏变更方案",
            "Mapped 3 state transitions in read-only plan"
        ),
        p1_s3 = tr(
            en,
            "方案就绪 · 等待一键确认执行",
            "Plan verified · ready to execute"
        ),
        p1_cta = tr(en, "实施计划", "Implement plan"),
        ico_aster = agent_svg("aster", 24),
        p2_hub = tr(en, "共享上下文", "Shared context"),
        ico_claude = agent_svg("claude", 16),
        ico_codex = agent_svg("codex", 16),
        ico_ag = agent_svg("antigravity", 16),
        p2_w1 = tr(
            en,
            "重构六列看板拖拽与内联标题同步",
            "Refining 6-column kanban drag & inline edit sync"
        ),
        p2_w2 = tr(
            en,
            "运行循环依赖与 RBAC 权限矩阵测试",
            "Running cycle-guard & RBAC adversarial tests"
        ),
        p2_w3 = tr(
            en,
            "同步移动端扫码配对与群机器人通知",
            "Syncing mobile QR pairing & group webhooks"
        ),
        p3_note = tr(
            en,
            "独立 Git Worktree 验证通过，主分支零污染",
            "Verified in isolated worktree without touching main"
        ),
        p3_chip = tr(en, "起草审查", "Draft review"),
        p4_transcript = tr(
            en,
            "把 Webhook E2E 卡片移到 Review，顺便更新发布说明里的 SHA-256 校验值。",
            "Move Webhook E2E into Review and update the release notes SHA-256 digest."
        ),
    )
}

/// Renders the KWork official product homepage (`/kwork/` and `/en/kwork/`).
pub fn page(en: bool, gpui_base: &str) -> String {
    let prefix = path(en);
    let locale = if en { "en" } else { "zh" };
    let gpui_src = format!(
        "{}/?story=kense-workbench&amp;lang={locale}",
        esc(gpui_base)
    );

    let hero = format!(
        r##"<section class="kwork-hero" data-kwork-hero aria-labelledby="kwork-hero-title">
  <canvas class="kwork-aurora-canvas" data-kwork-aurora aria-hidden="true"></canvas>
  <div class="kense-shell kwork-hero-inner">
    <a class="kwork-release-link" href="{rel_url}" target="_blank" rel="noreferrer" data-kwork-dl="release">
      <span class="kwork-release-dot" aria-hidden="true"></span>
      <span>KWork <strong data-kwork-release-version>v{rel_ver}</strong> · {rel_note}</span>
      <span aria-hidden="true">↗</span>
    </a>
    <h1 class="kwork-hero-title" id="kwork-hero-title">
      <span>{h1_line1}</span>
      {reel}
    </h1>
    <p class="kwork-hero-lead">{lead}</p>
    <div class="kwork-cta-row">
      {primary_dl}
      <a class="kwork-secondary-btn interactive" href="{prefix}/kwork/download/">
        <span>{all_dl_text}</span>
        {arrow_act}
      </a>
    </div>
    <div class="kwork-hero-meta" role="group" aria-label="{plat_aria}">
      <a href="{mac_url}" data-kwork-dl="macos-arm64">macOS .dmg</a>
      <span>·</span>
      <a href="{prefix}/kwork/download/#windows">Windows</a>
      <span>·</span>
      <a href="{prefix}/kwork/download/#linux">Linux</a>
      <span>·</span>
      <a href="{sha_url}" target="_blank" rel="noreferrer" data-kwork-dl="sha256">SHA-256</a>
      <span>·</span>
      {cli_copy}
    </div>
  </div>
</section>"##,
        rel_url = RELEASE_URL,
        rel_ver = RELEASE_VERSION,
        rel_note = tr(en, "正式发布 · 免费开源", "Official Release · Open Source"),
        h1_line1 = tr(
            en,
            "面向编程智能体的原生工作台",
            "The native desktop for coding agents"
        ),
        reel = hero_capability_reel(en),
        lead = tr(
            en,
            "纯 Rust 与 GPUI 原生打造，零 Electron 负担。直接复用本机 Claude Code、Codex 与 Antigravity 订阅，把对话、同屏 Diff、离线语音与原生 Office 收进一个流畅窗口。",
            "Built in pure Rust with GPUI—zero Electron overhead. Unify your Claude Code, Codex, and Antigravity logins with side-by-side diffs, offline Whisper voice, and native Office."
        ),
        primary_dl = primary_os_download_button(en, prefix, r#" id="kwork-hero-download""#),
        all_dl_text = tr(en, "全部平台与 CLI", "All platforms & CLI"),
        arrow_act = company::svg::action_content(""),
        plat_aria = tr(
            en,
            "平台安装包与命令行安装",
            "Platform installers and CLI install"
        ),
        mac_url = MAC_ARM64_URL,
        sha_url = RELEASE_URL,
        cli_copy = copy_cmd_btn(en, KAR_INSTALL_CMD, "cargo install kar", "kwork-meta-copy"),
    );

    let workbench = format!(
        r##"<section class="kwork-live-section" id="live" aria-label="{gpui_aria}">
  <div class="kense-shell">
    <div class="kwork-live-bezel kense-reveal">
      <div class="kwork-beam-border" aria-hidden="true"></div>
      <div class="kwork-live-card">
        <div class="kwork-live-chrome">
          <div class="kwork-window-dots" aria-hidden="true"><i></i><i></i><i></i></div>
          <span class="kwork-live-title">KWork.app</span>
          <span class="kwork-live-badge"><i aria-hidden="true"></i>{live_badge}</span>
        </div>
        <div class="kwork-live-slot" data-kense-gpui-slot data-active-story="kense-workbench" data-locale="{locale}">
          <div class="kense-gpui-shell kwork-gpui-shell">
            <div class="kense-gpui-poster" aria-hidden="true"></div>
            <iframe allow="clipboard-write" class="rust-story kense-gpui-frame" data-kwork-gpui-frame data-kense-gpui-frame data-story="kense-workbench" data-story-key="kense-workbench" data-lang="{locale}" aria-label="{gpui_aria}" data-src="{gpui_src}"></iframe>
          </div>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        live_badge = tr(en, "GPUI WebAssembly 实时交互", "Live GPUI WebAssembly"),
        gpui_aria = tr(
            en,
            "KWork 实时 GPUI 工作台演示",
            "KWork live GPUI workbench"
        ),
    );

    let workflow = workflow_section(en);

    let agents = [
        (
            "aster",
            "Aster",
            tr(en, "内置主力引擎", "Built-in"),
            "Bundled",
        ),
        ("claude", "Claude Code", "Anthropic", "claude auth login"),
        ("codex", "OpenAI Codex", "OpenAI", "codex login"),
        ("antigravity", "Antigravity", "DeepMind", "Google sign-in"),
        ("opencode", "OpenCode", "v1 / v2", "opencode auth login"),
        ("cursor", "Cursor & Gemini", "CLI", "agent / gemini auth"),
        ("deepseek", "DeepSeek", "ACP", "DEEPSEEK_API_KEY"),
        ("kimi", "Kimi & Grok", "Moonshot · xAI", "kimi / grok login"),
    ];
    let mut agent_cells = String::new();
    for (id, name, role, cmd) in agents {
        agent_cells.push_str(&format!(
            r#"<div class="kwork-agent-cell" data-kwork-spot>
  <div class="kwork-agent-cell-inner">
    <div class="kwork-agent-top">
      <span class="kwork-agent-mark">{mark}</span>
      <span class="kwork-agent-role">{role}</span>
    </div>
    <h3>{name}</h3>
    <code>{cmd}</code>
  </div>
</div>"#,
            mark = agent_svg(id, 20),
        ));
    }

    let ecosystem = format!(
        r##"<section class="kwork-section" id="agents" aria-labelledby="kwork-agents-title">
  <div class="kense-shell">
    <div class="kwork-section-head kense-reveal">
      <p class="kwork-eyebrow">ECOSYSTEM &amp; ARCHITECTURE</p>
      <h2 id="kwork-agents-title">{title}</h2>
      <p>{desc}</p>
    </div>

    <div class="kwork-agent-matrix kense-reveal" data-kwork-spotlight-group>{agent_cells}</div>

    <div class="kwork-pillars-grid kense-reveal" data-kwork-spotlight-group>
      <article class="kwork-pillar-card" data-kwork-tilt data-kwork-spot>
        <div class="kwork-pillar-surface" data-kwork-tilt-surface>
          <div class="kwork-pillar-stat" aria-hidden="true">
            <div class="kwork-mini-gauge"><span>5H WINDOW</span><strong>88%</strong><i style="--g-w:88%"></i></div>
            <div class="kwork-mini-gauge"><span>7D ROLLING</span><strong>92%</strong><i style="--g-w:92%"></i></div>
          </div>
          <h3>{c1_h}</h3>
          <p>{c1_p}</p>
        </div>
      </article>

      <article class="kwork-pillar-card" data-kwork-tilt data-kwork-spot>
        <div class="kwork-pillar-surface" data-kwork-tilt-surface>
          <div class="kwork-pillar-line" aria-hidden="true">
            <span class="kwork-dot-ok"></span>
            <code>Seatbelt · seccomp · AppContainer</code>
          </div>
          <h3>{c2_h}</h3>
          <p>{c2_p}</p>
        </div>
      </article>

      <article class="kwork-pillar-card" data-kwork-tilt data-kwork-spot>
        <div class="kwork-pillar-surface" data-kwork-tilt-surface>
          <div class="kwork-pillar-line" aria-hidden="true">
            <code>QR Mobile Pair · Webhook · kar watch</code>
          </div>
          <h3>{c3_h}</h3>
          <p>{c3_p}</p>
        </div>
      </article>

      <article class="kwork-pillar-card" data-kwork-tilt data-kwork-spot>
        <div class="kwork-pillar-surface" data-kwork-tilt-surface>
          <div class="kwork-pillar-metrics" aria-hidden="true">
            <span><strong>120</strong><small>fps GPU</small></span>
            <span class="kwork-metric-sep">/</span>
            <span><strong>0</strong><small>MB Electron</small></span>
          </div>
          <h3>{c4_h}</h3>
          <p>{c4_p}</p>
        </div>
      </article>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "自带现有订阅，原生性能贯通全链路",
            "Bring your own subscriptions. Native speed end-to-end."
        ),
        desc = tr(
            en,
            "不转售 API Key，不设额外额度墙。由开源 Kar 控制面统一调度你本机已登录的智能体 CLI 与私有 KStack 端点。",
            "Zero key resale or middleman markups. Powered by the open-source Kar control plane over your existing CLI logins and KStack endpoints."
        ),
        c1_h = tr(en, "发送前预查额度窗口", "Upfront quota telemetry"),
        c1_p = tr(
            en,
            "在发起任务前自动读取 5 小时与 7 天滑动窗口余量，避免长任务中途撞上限流，支持会话中途无损切换模型。",
            "Checks 5-hour and 7-day rolling quota windows before dispatching turns, with seamless mid-thread model handoff."
        ),
        c2_h = tr(en, "操作系统级进程沙箱", "OS-level process sandbox"),
        c2_p = tr(
            en,
            "默认限制敏感目录读写与高危子进程执行，需要突破边界时弹出清晰的单次审批卡片。",
            "Confines tool subprocesses via Seatbelt, seccomp, or AppContainer with crisp single-use approval prompts."
        ),
        c3_h = tr(en, "移动端扫码与终端同步", "Mobile pairing & webhooks"),
        c3_p = tr(
            en,
            "支持局域网扫码配对、团队群机器人通知与终端 kar chat watch，离开电脑也能随时审批进度。",
            "Pair your phone via QR, wire group webhooks, or attach from SSH with kar chat watch."
        ),
        c4_h = tr(en, "纯 Rust + KUI + GPUI 架构", "Pure Rust + KUI + GPUI"),
        c4_p = tr(
            en,
            "直接驱动 Metal、DirectX 与 Vulkan 硬件管线，冷启动秒开、多工作区常驻内存远低于 Electron 工具。",
            "Drives Metal, DirectX, and Vulkan directly for instant startup, crisp typography, and minimal memory."
        ),
    );

    let office = format!(
        r##"<section class="kwork-section" id="office" aria-labelledby="kwork-office-title">
  <div class="kense-shell">
    <div class="kwork-office-header kense-reveal">
      <div class="kwork-section-head">
        <p class="kwork-eyebrow">NATIVE OFFICE</p>
        <h2 id="kwork-office-title">{title}</h2>
        <p>{desc}</p>
      </div>
      <div class="kwork-office-tabs" data-kwork-office-tabs role="tablist" aria-label="{tabs_aria}">
        <span class="kwork-office-indicator" aria-hidden="true"></span>
        {tab_sheets}
        {tab_docs}
        {tab_slides}
      </div>
    </div>

    <div class="kwork-office-frame kense-reveal">
      <div class="kwork-office-panel is-active" role="tabpanel" id="kwork-panel-sheets" data-kwork-office-panel="sheets">
        <div class="kwork-office-shot">
          <img class="light" src="/assets/kwork/sheets-light-800.webp" width="800" height="533" loading="lazy" alt="{alt_sheets}">
          <img class="dark" src="/assets/kwork/sheets-dark-800.webp" width="800" height="533" loading="lazy" alt="{alt_sheets}">
        </div>
        <div class="kwork-office-caption">
          <span class="kwork-office-tag">IRONCALC · .XLSX</span>
          <strong>{sh_h}</strong>
          <p>{sh_p}</p>
        </div>
      </div>
      <div class="kwork-office-panel" role="tabpanel" id="kwork-panel-docs" data-kwork-office-panel="docs" hidden>
        <div class="kwork-office-shot">
          <img class="light" src="/assets/kwork/docs-light-800.webp" width="800" height="533" loading="lazy" alt="{alt_docs}">
          <img class="dark" src="/assets/kwork/docs-dark-800.webp" width="800" height="533" loading="lazy" alt="{alt_docs}">
        </div>
        <div class="kwork-office-caption">
          <span class="kwork-office-tag">LOSSLESS OOXML · .DOCX</span>
          <strong>{dc_h}</strong>
          <p>{dc_p}</p>
        </div>
      </div>
      <div class="kwork-office-panel" role="tabpanel" id="kwork-panel-slides" data-kwork-office-panel="slides" hidden>
        <div class="kwork-office-shot">
          <img class="light" src="/assets/kwork/slides-light-800.webp" width="800" height="533" loading="lazy" alt="{alt_slides}">
          <img class="dark" src="/assets/kwork/slides-dark-800.webp" width="800" height="533" loading="lazy" alt="{alt_slides}">
        </div>
        <div class="kwork-office-caption">
          <span class="kwork-office-tag">SLIDE CANVAS · .PPTX</span>
          <strong>{sl_h}</strong>
          <p>{sl_p}</p>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "原生内嵌表格、文档与演示文稿",
            "Native spreadsheets, docs, and slides built right in."
        ),
        desc = tr(
            en,
            "内置纯 Rust 办公引擎 Kantor 与 Office MCP，智能体与你在同一分屏内无损读写 .xlsx、.docx 与 .pptx。",
            "Powered by the native Rust Kantor engine and Office MCP so agents edit real .xlsx, .docx, and .pptx files beside your code."
        ),
        tabs_aria = tr(en, "原生办公文档类型", "Native Office document types"),
        tab_sheets = button(
            r#"class="kwork-office-tab is-active" role="tab" aria-selected="true" aria-controls="kwork-panel-sheets" data-kwork-office-tab="sheets""#,
            tr(en, "表格 Sheets", "Sheets"),
        ),
        tab_docs = button(
            r#"class="kwork-office-tab" role="tab" aria-selected="false" tabindex="-1" aria-controls="kwork-panel-docs" data-kwork-office-tab="docs""#,
            tr(en, "文档 Docs", "Docs"),
        ),
        tab_slides = button(
            r#"class="kwork-office-tab" role="tab" aria-selected="false" tabindex="-1" aria-controls="kwork-panel-slides" data-kwork-office-tab="slides""#,
            tr(en, "演示 Slides", "Slides"),
        ),
        alt_sheets = tr(
            en,
            "KWork 原生电子表格编辑器",
            "KWork native spreadsheet editor"
        ),
        alt_docs = tr(
            en,
            "KWork 原生分页文档编辑器",
            "KWork native document editor"
        ),
        alt_slides = tr(
            en,
            "KWork 原生演示文稿编辑器",
            "KWork native presentation editor"
        ),
        sh_h = tr(
            en,
            "电子表格（.xlsx / .csv / .parquet）",
            "Spreadsheets (.xlsx / .csv / .parquet)"
        ),
        sh_p = tr(
            en,
            "集成 IronCalc 公式引擎与多工作表视图，智能体可直接填充数据、校核公式并保留原有单元格格式。",
            "Built on IronCalc so agents can inspect ranges, compute formulas, and update workbooks without losing styling."
        ),
        dc_h = tr(
            en,
            "分页文档（.docx / PDF 预览）",
            "Paginated Documents (.docx & PDF)"
        ),
        dc_p = tr(
            en,
            "原生解析段落、表格、批注与修订，保存时仅改写变更节点，不破坏原始 Word 复杂排版。",
            "Edits headings, tables, and tracked changes natively while keeping untouched OOXML parts intact."
        ),
        sl_h = tr(
            en,
            "演示文稿（.pptx 画布编辑）",
            "Presentations (.pptx Canvas)"
        ),
        sl_p = tr(
            en,
            "缩略图导航与画布直接编辑，让智能体把仓库代码进展直接整理为清晰的技术汇报页。",
            "Thumbnail rail and live slide canvas—turn engineering milestones straight into crisp presentation decks."
        ),
    );

    let open_source = format!(
        r##"<section class="kwork-section" id="cli" aria-labelledby="kwork-oss-title">
  <div class="kense-shell">
    <div class="kwork-oss-grid kense-reveal">
      <div class="kwork-oss-copy">
        <p class="kwork-eyebrow">OPEN SOURCE &amp; CLI</p>
        <h2 id="kwork-oss-title">{title}</h2>
        <p>{desc}</p>
        <div class="kwork-oss-links">
          <a class="kense-pill kense-pill--outline" href="https://github.com/kense-labs/kwork" target="_blank" rel="noreferrer">{gh_kwork}</a>
          <a class="kense-pill kense-pill--ghost" href="https://github.com/kense-labs/Kar" target="_blank" rel="noreferrer">{gh_kar}</a>
        </div>
      </div>
      <div class="kwork-terminal-card" data-kwork-terminal>
        <div class="kwork-terminal-head">
          <div class="kwork-window-dots" aria-hidden="true"><i></i><i></i><i></i></div>
          <div class="kwork-term-tabs" role="tablist" aria-label="{term_aria}">
            <button type="button" class="kwork-term-tab is-active" role="tab" aria-selected="true" data-kwork-term-tab="cli" data-term-copy="{cmd_kar}">Kar CLI</button>
            <button type="button" class="kwork-term-tab" role="tab" aria-selected="false" data-kwork-term-tab="headless" data-term-copy="{cmd_headless}">Headless</button>
            <button type="button" class="kwork-term-tab" role="tab" aria-selected="false" data-kwork-term-tab="source" data-term-copy="{cmd_src}">Source</button>
          </div>
          {copy_build}
        </div>
        <div class="kwork-term-panes">
          <pre class="kwork-terminal-body is-active" data-kwork-term-pane="cli"><code><span class="comment"># {c_cli}</span>
<span class="prompt">$</span> cargo install --locked --git https://github.com/kense-labs/Kar.git --bin kar

<span class="comment"># {c_run}</span>
<span class="prompt">$</span> kar chat --workspace .<span class="kwork-cursor" aria-hidden="true"></span></code></pre>
          <pre class="kwork-terminal-body" data-kwork-term-pane="headless" hidden><code><span class="comment"># {c_goal}</span>
<span class="prompt">$</span> kar chat --workspace . "/goal refactor scheduler &amp; run cargo test"

<span class="comment"># {c_watch}</span>
<span class="prompt">$</span> kar chat watch<span class="kwork-cursor" aria-hidden="true"></span></code></pre>
          <pre class="kwork-terminal-body" data-kwork-term-pane="source" hidden><code><span class="prompt">$</span> git clone https://github.com/kense-labs/kwork.git
<span class="prompt">$</span> cd kwork
<span class="prompt">$</span> cargo run --locked -p kar_desktop -- --workspace .<span class="kwork-cursor" aria-hidden="true"></span></code></pre>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "桌面端与终端一体两面，全栈 Rust 开源",
            "Desktop GUI and Terminal CLI. 100% open-source Rust."
        ),
        desc = tr(
            en,
            "既可以用原生 GPUI 桌面窗口可视化协作，也能在 SSH 或 CI 中通过 kar 命令行无头执行，两者共享本地会话日志。",
            "Work visually in the native GPUI app or run kar headlessly over SSH and CI—both share the exact same local session journals."
        ),
        gh_kwork = company::svg::action_content("kense-labs/kwork"),
        gh_kar = "kense-labs/Kar ↗",
        term_aria = tr(en, "终端安装与使用模式", "Terminal installation modes"),
        cmd_kar = esc(KAR_INSTALL_CMD),
        cmd_headless = esc(KAR_HEADLESS_CMD),
        cmd_src = esc(KWORK_SOURCE_CMD),
        copy_build = button(
            &format!(
                r#"class="kwork-terminal-copy" data-kwork-term-copy data-copy="{}" data-kind="command" data-spring-copy aria-label="{}""#,
                esc(KAR_INSTALL_CMD),
                esc(tr(en, "复制命令", "Copy command")),
            ),
            &format!(
                "{}<span>{}</span>",
                copy_mark("copy"),
                tr(en, "复制", "Copy")
            ),
        ),
        c_cli = tr(
            en,
            "安装跨平台 kar 命令行工具",
            "Install the cross-platform kar CLI"
        ),
        c_run = tr(
            en,
            "启动与 KWork 实时同步的终端会话",
            "Launch a session synced with KWork.app"
        ),
        c_goal = tr(
            en,
            "运行 /goal 自治闭环任务",
            "Dispatch an autonomous /goal loop"
        ),
        c_watch = tr(
            en,
            "在终端实时追踪桌面端运行流",
            "Stream live turns from your desktop workspace"
        ),
    );

    let closing_dl = format!(
        r##"<section class="kwork-section kwork-closing" id="download" aria-labelledby="kwork-closing-title">
  <div class="kense-shell">
    <div class="kwork-closing-card kense-reveal">
      <canvas class="kwork-dot-field" data-kwork-dots aria-hidden="true"></canvas>
      <div class="kwork-closing-content">
        <div class="kwork-closing-emblem" aria-hidden="true">{emblem}</div>
        <h2 id="kwork-closing-title">{title}</h2>
        <p>{desc}</p>
        <div class="kwork-cta-row">
          {primary_dl}
          <a class="kwork-secondary-btn interactive" href="{prefix}/kwork/download/">
            <span>{all_platforms}</span>
            {arrow}
          </a>
        </div>
        <p class="kwork-closing-meta">
          <span data-kwork-release-tag>{tag}</span> · <span>{dmg_file}</span> · <a href="{rel_index}" target="_blank" rel="noreferrer">GitHub Releases ↗</a>
        </p>
      </div>
    </div>
  </div>
</section>"##,
        emblem = crate::brand_marks::emblem("kwork", 38),
        title = tr(
            en,
            "给你的编程智能体一张真正的原生工作台",
            "Give your coding agents a real native workbench."
        ),
        desc = tr(
            en,
            "免费下载 KWork v0.1.0，开箱内置 Aster 智能体、离线 Whisper 语音与原生 Office 套件。",
            "Download KWork v0.1.0 free—ships with Aster, offline Whisper voice, and native Office editors."
        ),
        primary_dl = primary_os_download_button(en, prefix, ""),
        all_platforms = tr(en, "全部系统与校验值", "All platforms & SHA-256"),
        arrow = company::svg::action_content(""),
        tag = RELEASE_TAG,
        dmg_file = MAC_ARM64_FILE,
        rel_index = RELEASES_INDEX_URL,
    );

    format!(
        r#"<main class="kwork-page" id="top">{hero}{workbench}{workflow}{ecosystem}{office}{open_source}{closing_dl}{popover}</main>"#,
        popover = company::product_popover(en),
    )
}

/// Renders the dedicated all-platforms download page (`/kwork/download/` and `/en/kwork/download/`).
pub fn download_page(en: bool) -> String {
    let prefix = path(en);

    let header = format!(
        r##"<section class="kwork-dl-hero" aria-labelledby="kwork-dl-title">
  <canvas class="kwork-aurora-canvas kwork-aurora-canvas--compact" data-kwork-aurora aria-hidden="true"></canvas>
  <div class="kense-shell kwork-dl-hero-inner">
    <a class="kwork-back-link" href="{prefix}/kwork/">{ico_back}<span>{back_lbl}</span></a>
    <div class="kwork-dl-head">
      <div>
        <h1 id="kwork-dl-title">{title}</h1>
        <p class="kwork-dl-lead">{lead}</p>
      </div>
      <div class="kwork-dl-release-box">
        <span class="kwork-dl-release-label">{cur_lbl}</span>
        <a class="kwork-dl-release-tag" href="{rel_url}" target="_blank" rel="noreferrer" data-kwork-dl="release">
          <span class="kwork-release-dot" aria-hidden="true"></span>
          <code data-kwork-release-tag>{rel_tag}</code>
          <span aria-hidden="true">↗</span>
        </a>
        <div class="kwork-dl-release-links">
          <a href="{rel_url}" target="_blank" rel="noreferrer" data-kwork-dl="sha256">{rel_notes} ↗</a>
          <span>·</span>
          <a href="{rel_index}" target="_blank" rel="noreferrer">{all_rel} ↗</a>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        ico_back = icon("back", 15),
        back_lbl = tr(en, "返回 KWork 概览", "Back to KWork"),
        title = tr(en, "下载 KWork", "Download KWork"),
        lead = tr(
            en,
            "适用于 macOS、Windows 与 Linux 的纯 Rust + GPUI 原生桌面安装包，以及跨平台 Kar 命令行工具。",
            "Native Rust + GPUI desktop builds for macOS, Windows, and Linux, plus the cross-platform Kar CLI."
        ),
        cur_lbl = tr(en, "最新正式版本", "Latest release"),
        rel_url = RELEASE_URL,
        rel_tag = RELEASE_TAG,
        rel_notes = tr(en, "更新日志与校验值", "Release notes & SHA-256"),
        rel_index = RELEASES_INDEX_URL,
        all_rel = tr(en, "全部版本", "All releases"),
    );

    let cards = format!(
        r##"<section class="kwork-dl-section" aria-label="{os_aria}">
  <div class="kense-shell">
    <div class="kwork-dl-grid" data-kwork-spotlight-group>
      <article class="kwork-os-card" id="macos" data-kwork-os-card="macos" data-kwork-spot>
        <div class="kwork-spot-inner kwork-os-card-body">
          <div class="kwork-os-card-head">
            <span class="kwork-os-glyph">{ico_mac}</span>
            <div class="kwork-os-titles">
              <h2>macOS</h2>
              <span>macOS 13+ · Apple Silicon &amp; Intel</span>
            </div>
            <span class="kwork-os-rec-badge" data-kwork-rec-badge>{rec_lbl}</span>
          </div>
          <p class="kwork-os-desc">{mac_desc}</p>
          <div class="kwork-os-actions">
            <a class="kwork-os-primary-btn interactive" href="{mac_url}" data-kwork-dl="macos-arm64">
              <span>{mac_btn}</span>
              <small data-kwork-dl-size="macos-arm64">{mac_size}</small>
              {ico_dl}
            </a>
            <a class="kwork-os-sub-link" href="{rel_index}" target="_blank" rel="noreferrer" data-kwork-dl="macos-x64">
              <span>{mac_intel}</span>
              <span aria-hidden="true">↗</span>
            </a>
          </div>
          <div class="kwork-os-foot">
            <span class="kwork-os-foot-label">{mac_tip}</span>
            {unquarantine_btn}
          </div>
        </div>
      </article>

      <article class="kwork-os-card" id="windows" data-kwork-os-card="windows" data-kwork-spot>
        <div class="kwork-spot-inner kwork-os-card-body">
          <div class="kwork-os-card-head">
            <span class="kwork-os-glyph">{ico_win}</span>
            <div class="kwork-os-titles">
              <h2>Windows</h2>
              <span>Windows 10 / 11 · x64</span>
            </div>
            <span class="kwork-os-rec-badge" data-kwork-rec-badge>{rec_lbl}</span>
          </div>
          <p class="kwork-os-desc">{win_desc}</p>
          <div class="kwork-os-actions">
            <a class="kwork-os-primary-btn interactive" href="{win_url}" data-kwork-dl="windows-x64">
              <span>{win_btn}</span>
              <small>.exe · x64</small>
              {ico_dl}
            </a>
            <a class="kwork-os-sub-link" href="{rel_index}" target="_blank" rel="noreferrer">
              <span>{win_all}</span>
              <span aria-hidden="true">↗</span>
            </a>
          </div>
          <div class="kwork-os-foot">
            <span class="kwork-os-foot-label">{win_tip}</span>
          </div>
        </div>
      </article>

      <article class="kwork-os-card" id="linux" data-kwork-os-card="linux" data-kwork-spot>
        <div class="kwork-spot-inner kwork-os-card-body">
          <div class="kwork-os-card-head">
            <span class="kwork-os-glyph">{ico_lin}</span>
            <div class="kwork-os-titles">
              <h2>Linux</h2>
              <span>Ubuntu 22.04+ · Debian 12+ · Fedora · Arch</span>
            </div>
            <span class="kwork-os-rec-badge" data-kwork-rec-badge>{rec_lbl}</span>
          </div>
          <p class="kwork-os-desc">{lin_desc}</p>
          <div class="kwork-os-actions">
            <a class="kwork-os-primary-btn interactive" href="{lin_url}" target="_blank" rel="noreferrer" data-kwork-dl="linux">
              <span>{lin_btn}</span>
              <small>x86_64 / ARM64</small>
              {ico_dl}
            </a>
            <a class="kwork-os-sub-link" href="https://github.com/kense-labs/kwork" target="_blank" rel="noreferrer">
              <span>{lin_src}</span>
              <span aria-hidden="true">↗</span>
            </a>
          </div>
          <div class="kwork-os-foot">
            <span class="kwork-os-foot-label">{lin_tip}</span>
            {appimage_btn}
          </div>
        </div>
      </article>
    </div>

    <div class="kwork-dl-cli-grid" id="cli">
      <article class="kwork-cli-card">
        <div class="kwork-cli-card-head">
          {ico_term}
          <div>
            <h2>{cli_h}</h2>
            <p>{cli_p}</p>
          </div>
        </div>
        {kar_cmd_btn}
      </article>
      <article class="kwork-cli-card">
        <div class="kwork-cli-card-head">
          {ico_shield}
          <div>
            <h2>{verify_h}</h2>
            <p>{verify_p} <code data-kwork-sha256>{mac_sha}</code></p>
          </div>
        </div>
        {sha_cmd_btn}
      </article>
    </div>
  </div>
</section>"##,
        os_aria = tr(en, "各操作系统安装包", "Operating system downloads"),
        ico_mac = os_svg("macos", 24),
        ico_win = os_svg("windows", 22),
        ico_lin = os_svg("linux", 23),
        ico_dl = icon("download", 16),
        rec_lbl = tr(en, "当前系统", "Your OS"),
        mac_desc = tr(
            en,
            "原生 Metal 硬件加速 DMG 镜像，内含 Kwork.app、Aster 智能体、六列空间看板与离线多语言 Whisper Base 语音引擎。",
            "Native Metal-accelerated disk image bundling Kwork.app, Aster, Agent Space kanban, and offline Whisper Base voice."
        ),
        mac_url = MAC_ARM64_URL,
        mac_btn = tr(en, "下载 Apple Silicon 版", "Download Apple Silicon"),
        mac_size = MAC_ARM64_SIZE,
        rel_index = RELEASES_INDEX_URL,
        mac_intel = tr(
            en,
            "Intel (x64) 与全部 macOS 资产",
            "Intel (x64) & all macOS assets"
        ),
        mac_tip = tr(
            en,
            "首次打开如遇本地签名提示可运行：",
            "If macOS Gatekeeper prompts on ad-hoc builds:"
        ),
        unquarantine_btn = copy_cmd_btn(
            en,
            MACOS_UNQUARANTINE_CMD,
            MACOS_UNQUARANTINE_CMD,
            "kwork-inline-cmd",
        ),
        win_desc = tr(
            en,
            "基于 GPUI DirectX 后端的原生 Windows 安装程序，支持本机 PowerShell / Git Worktree 与 SSH 远端接入。",
            "Native GPUI DirectX installer for Windows 10 and 11 with local PowerShell, Git worktrees, and remote SSH workspaces."
        ),
        win_url = WIN_X64_URL,
        win_btn = tr(en, "下载 Windows 安装程序", "Download Windows Setup"),
        win_all = tr(en, "全部 Windows 预览构建", "All Windows preview assets"),
        win_tip = tr(
            en,
            "首次启动如遇 SmartScreen 提示，点击「更多信息 → 仍要运行」即可。",
            "On unsigned preview builds, choose More info → Run anyway on first launch."
        ),
        lin_desc = tr(
            en,
            "支持 Wayland 与 X11（Vulkan 硬件加速），glibc 2.34+ 可直接运行 AppImage 或使用 Cargo 源码编译。",
            "Native Wayland and X11 Vulkan rendering for glibc 2.34+. Run the portable AppImage or compile with Cargo."
        ),
        lin_url = LINUX_RELEASE_URL,
        lin_btn = tr(en, "前往获取 Linux 构建", "Get Linux Builds"),
        lin_src = tr(en, "Linux 源码编译说明", "Build from source on Linux"),
        lin_tip = tr(
            en,
            "赋予 AppImage 执行权限后即可启动：",
            "Make downloaded AppImages executable:"
        ),
        appimage_btn = copy_cmd_btn(
            en,
            LINUX_APPIMAGE_CMD,
            LINUX_APPIMAGE_CMD,
            "kwork-inline-cmd",
        ),
        ico_term = icon("terminal", 18),
        cli_h = tr(en, "终端安装 Kar CLI", "Install Kar CLI via Cargo"),
        cli_p = tr(
            en,
            "与 KWork 桌面端共享本地会话日志，支持 kar chat 与 kar chat watch。",
            "Shares local session journals with KWork desktop for headless runs and kar chat watch."
        ),
        kar_cmd_btn = copy_cmd_btn(en, KAR_INSTALL_CMD, KAR_INSTALL_CMD, "kwork-inline-cmd"),
        ico_shield = icon("shield", 18),
        verify_h = tr(en, "核对安装包 SHA-256", "Verify Release SHA-256"),
        verify_p = tr(
            en,
            "Kwork-0.1.0-macOS-arm64.dmg 校验值：",
            "Official SHA-256 for Kwork-0.1.0-macOS-arm64.dmg:"
        ),
        mac_sha = MAC_ARM64_SHA256,
        sha_cmd_btn = copy_cmd_btn(en, SHA256_CHECK_CMD, SHA256_CHECK_CMD, "kwork-inline-cmd"),
    );

    format!(
        r#"<main class="kwork-page kwork-page--download" id="top">{header}{cards}{popover}</main>"#,
        popover = company::product_popover(en),
    )
}
