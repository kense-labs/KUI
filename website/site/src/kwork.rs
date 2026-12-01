//! Bilingual KWork flagship product site (`/kwork/`) and download hub (`/kwork/download/`).
//!
//! Combines Kense & KUI's pure monochrome studio architecture with kinetic spring reels,
//! WebGL volumetric light shaders, a live 4-stage autonomous software factory showcase,
//! proximity border-spotlights, 3D perspective bento plinths, and live GPUI WebAssembly.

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
        "layers" => r#"<path d="m12 2 10 5-10 5L2 7l10-5Zm10 10-10 5-10-5m20 5-10 5-10-5"/>"#,
        "box" => {
            r#"<path d="m11 21-8-4.5v-9L11 3l8 4.5v9L11 21z"/><path d="M11 12 3 7.5M11 12l8-4.5M11 12v9"/>"#
        }
        "mic" => {
            r#"<rect x="9" y="2" width="6" height="11" rx="3"/><path d="M5 10a7 7 0 0 0 14 0M12 17v4m-4 0h8"/>"#
        }
        "git" => {
            r#"<circle cx="6" cy="6" r="3"/><circle cx="18" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><path d="M6 9v6m12-6a6 6 0 0 1-6 6H6"/>"#
        }
        "shield" => r#"<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>"#,
        "spark" => {
            r#"<path d="M12 2.5 14.5 9.5 21.5 12l-7 2.5L12 21.5 9.5 14.5 2.5 12l7-2.5L12 2.5Z"/>"#
        }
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
        icon(glyph, 15),
        icon("check", 15)
    )
}

fn copy_cmd_btn(en: bool, cmd: &str, caption: &str, hint: &str, class: &str) -> String {
    let aria = format!("{} · {cmd}", tr(en, "复制命令", "Copy command"));
    button(
        &format!(
            r#"class="{class}" data-copy="{}" data-kind="command" data-spring-copy data-kense-hint="{}" aria-label="{}""#,
            esc(cmd),
            esc(hint),
            esc(&aria),
        ),
        &format!("<code>{}</code>{}", esc(caption), copy_mark("terminal")),
    )
}

/// Primary OS-aware download CTA with an embedded WebGL FBM silk-caustic shader (`[data-kwork-heat]`).
fn primary_os_download_button(en: bool, prefix: &str, id_attr: &str) -> String {
    let win_fallback = format!("{prefix}/kwork/download/#windows");
    let linux_fallback = format!("{prefix}/kwork/download/#linux");
    let lbl_mac = tr(en, "下载 macOS 客户端", "Download for macOS");
    let lbl_win = tr(en, "下载 Windows 客户端", "Download for Windows");
    let lbl_lin = tr(en, "下载 Linux 客户端", "Download for Linux");
    let meta_mac = tr(
        en,
        "Apple Silicon · 132 MB .dmg",
        "Apple Silicon · 132 MB .dmg",
    );
    let meta_win = tr(en, "Windows 10/11 · x64", "Windows 10/11 · x64");
    let meta_lin = tr(en, "x86_64 & ARM64", "x86_64 & ARM64");
    let hint = tr(
        en,
        "直接下载内置 Aster 智能体、六列空间看板与 Whisper 离线语音的 KWork v0.1.0 安装包",
        "Download KWork v0.1.0 desktop with bundled Aster agent, Agent Space kanban & offline Whisper",
    );
    format!(
        r#"<a{id_attr} class="kwork-download-btn interactive" href="{mac_url}" data-kwork-heat data-kwork-os-primary data-kwork-dl="macos-arm64" data-href-macos="{mac_url}" data-href-windows="{win_url}" data-href-linux="{lin_url}" data-label-macos="{lbl_mac}" data-label-windows="{lbl_win}" data-label-linux="{lbl_lin}" data-meta-macos="{meta_mac}" data-meta-windows="{meta_win}" data-meta-linux="{meta_lin}" data-kense-hint="{hint}">
  <canvas class="kwork-heat-canvas" aria-hidden="true"></canvas>
  <span class="kwork-dl-rim" aria-hidden="true"></span>
  <span class="kwork-dl-os-icons" aria-hidden="true">
    <span class="kwork-dl-os" data-os-icon="macos">{ico_mac}</span>
    <span class="kwork-dl-os" data-os-icon="windows" hidden>{ico_win}</span>
    <span class="kwork-dl-os" data-os-icon="linux" hidden>{ico_lin}</span>
  </span>
  <span class="kwork-dl-copy">
    <strong class="kwork-dl-label" data-kwork-os-label>{lbl_mac}</strong>
    <span class="kwork-dl-meta" data-kwork-os-meta>{meta_mac}</span>
  </span>
  <span class="kwork-dl-tray" aria-hidden="true">{ico_dl}</span>
</a>"#,
        mac_url = MAC_ARM64_URL,
        win_url = win_fallback,
        lin_url = linux_fallback,
        ico_mac = os_svg("macos", 20),
        ico_win = os_svg("windows", 18),
        ico_lin = os_svg("linux", 19),
        ico_dl = icon("download", 18),
    )
}

/// Reversible 3D spring-physics capability reel inside the Hero headline (`[data-kwork-reel]`).
fn hero_capability_reel(en: bool) -> String {
    let slots = [
        (
            0,
            tr(en, "多智能体编排", "multi-agent loops"),
            "amber",
            icon("spark", 18),
        ),
        (
            1,
            tr(en, "同屏 Git 审查", "side-by-side diffs"),
            "emerald",
            icon("git", 18),
        ),
        (
            2,
            tr(en, "离线语音听写", "offline dictation"),
            "cobalt",
            icon("mic", 18),
        ),
        (
            3,
            tr(en, "原生办公套件", "native Office docs"),
            "platinum",
            icon("layers", 18),
        ),
    ];
    let mut items = String::new();
    for (idx, text, tone, glyph) in slots {
        let init_style = if idx == 0 {
            "opacity:1;transform:translate3d(0,0%,0) scale(1) rotateX(0deg)"
        } else {
            "opacity:0;transform:translate3d(0,105%,0) scale(0.89) rotateX(-14deg)"
        };
        items.push_str(&format!(
            r#"<span class="kwork-reel-ticket kwork-reel-ticket--{tone}" data-kwork-slot="{idx}" style="{init_style}"><span class="kwork-reel-glyph">{glyph}</span><span>{text}</span></span>"#
        ));
    }
    let hint = tr(
        en,
        "点击切换 KWork 核心能力模块",
        "Click to cycle KWork core capabilities",
    );
    format!(
        r#"<button type="button" class="kwork-reel" data-kwork-reel data-kense-hint="{hint}" aria-label="{hint}"><span class="kwork-reel-aperture">{items}</span></button>"#
    )
}

fn floating_agent_marks() -> String {
    let tiles = [
        ("aster", "Aster", "tl-1", "-1.0", "-0.8"),
        ("claude", "Claude Code", "tl-2", "-0.7", "0.5"),
        ("codex", "Codex", "bl-1", "-0.9", "0.9"),
        ("opencode", "OpenCode", "bl-2", "-0.6", "-0.5"),
        ("antigravity", "Antigravity", "tr-1", "1.0", "-0.8"),
        ("cursor", "Cursor", "tr-2", "0.75", "0.55"),
        ("deepseek", "DeepSeek", "br-1", "0.95", "0.85"),
        ("kimi", "Kimi", "br-2", "0.65", "-0.6"),
    ];
    let mut out = String::from(r#"<div class="kwork-float-field" aria-hidden="true">"#);
    for (idx, (id, label, pos, dx, dy)) in tiles.into_iter().enumerate() {
        out.push_str(&format!(
            r#"<div class="kwork-float-mark kwork-float-mark--{pos}" data-kwork-magnet data-depth-x="{dx}" data-depth-y="{dy}" style="--float-delay:{}ms" title="{label}"><span class="kwork-float-inner">{}</span></div>"#,
            idx * 380,
            agent_svg(id, 22),
        ));
    }
    out.push_str("</div>");
    out
}

/// Section 01: Living 4-Stage Autonomous Software Factory (`#factory`).
/// Inspired by `grok.com/product/build` — auto-advancing, scrubbed, live-animated agent workflow theater.
fn factory_section(en: bool) -> String {
    let tabs = [
        (
            "plan",
            "01",
            tr(en, "/plan 只读架构勘察", "/plan Read-Only Scan"),
            tr(
                en,
                "先在只读边界内扫描调用链、生成可验证方案，确认后再改代码",
                "Scan dependency graphs inside a read-only boundary before touching files",
            ),
        ),
        (
            "swarm",
            "02",
            tr(en, "多智能体并行分派", "Parallel Subagents"),
            tr(
                en,
                "主控 Aster 同时唤醒 Claude、Codex 与 DeepSeek 并行推进子任务",
                "Orchestrate Aster, Claude Code, Codex, and DeepSeek concurrently",
            ),
        ),
        (
            "diff",
            "03",
            tr(en, "Worktree 同屏审查", "Worktree Diff & Tests"),
            tr(
                en,
                "独立 Git Worktree 逐行流式对比，166 项自动化测试实时回归",
                "Stream unified Git diffs in an isolated worktree with live cargo test verification",
            ),
        ),
        (
            "space",
            "04",
            tr(en, "六列看板与离线语音", "Kanban & Offline Voice"),
            tr(
                en,
                "内置 Whisper 离线中英听写直达草稿，AI 与人工任务在六列看板自动流转",
                "Dictate offline via Whisper Base and flow tasks across the 6-column Agent Space",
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

    // Waveform bars for Stage 4
    let mut wave_bars = String::new();
    for i in 0..44 {
        let h = 20 + ((i * 41 + (i % 5) * 13) % 76);
        wave_bars.push_str(&format!(
            r#"<i style="--bar-h:{h}%;--bar-d:{}ms"></i>"#,
            (i % 11) * 65
        ));
    }

    format!(
        r##"<section class="kwork-section kwork-factory-section" id="factory" aria-labelledby="kwork-factory-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-section-head kwork-section-head--split kense-reveal">
      <div>
        <p class="kwork-eyebrow">01 / AUTONOMOUS SOFTWARE FACTORY</p>
        <h2 id="kwork-factory-title">{title}</h2>
      </div>
      <p class="kwork-head-aside">{desc}</p>
    </div>

    <div class="kwork-factory-theater kense-reveal" data-kwork-factory data-active-stage="plan">
      <span class="kwork-crosshair kwork-crosshair--tl" aria-hidden="true"></span>
      <span class="kwork-crosshair kwork-crosshair--tr" aria-hidden="true"></span>
      <span class="kwork-crosshair kwork-crosshair--bl" aria-hidden="true"></span>
      <span class="kwork-crosshair kwork-crosshair--br" aria-hidden="true"></span>

      <div class="kwork-stage-rail" role="tablist" aria-label="{rail_aria}">
        {nav_html}
      </div>

      <div class="kwork-stage-viewport">
        <!-- Stage 01: /plan Architecture Scan -->
        <div class="kwork-stage-scene is-active" role="tabpanel" id="kwork-stage-plan" data-kwork-stage-panel="plan">
          <div class="kwork-scene-chrome">
            <span class="kwork-scene-pill kwork-scene-pill--amber">/plan · READ-ONLY SANDBOX</span>
            <span class="kwork-scene-mono">kar_desktop · AST &amp; dependency graph</span>
          </div>
          <div class="kwork-plan-canvas">
            <div class="kwork-plan-prompt">
              <span class="kwork-prompt-chip">USER</span>
              <p class="kwork-stream-line">{p1_prompt}</p>
            </div>
            <svg class="kwork-plan-graph" viewBox="0 0 620 156" fill="none" aria-hidden="true">
              <path class="kwork-wire-base" d="M96 78H238M382 78H516M310 78C340 78 344 34 382 34M310 78C340 78 344 122 382 122"/>
              <path class="kwork-wire-pulse" d="M96 78H238" pathLength="1"/>
              <path class="kwork-wire-pulse kwork-wire-pulse--d1" d="M310 78C340 78 344 34 382 34" pathLength="1"/>
              <path class="kwork-wire-pulse kwork-wire-pulse--d2" d="M310 78C340 78 344 122 382 122" pathLength="1"/>
              <g class="kwork-node kwork-node--1">
                <rect x="16" y="54" width="110" height="48" rx="8"/>
                <text x="71" y="75" text-anchor="middle" class="kwork-svg-title">workspace</text>
                <text x="71" y="91" text-anchor="middle" class="kwork-svg-sub">14 crates</text>
              </g>
              <g class="kwork-node kwork-node--2">
                <rect x="218" y="50" width="128" height="56" rx="8"/>
                <text x="282" y="74" text-anchor="middle" class="kwork-svg-title">scheduler.rs</text>
                <text x="282" y="92" text-anchor="middle" class="kwork-svg-sub">cycle guard</text>
              </g>
              <g class="kwork-node kwork-node--3">
                <rect x="382" y="12" width="198" height="44" rx="8"/>
                <text x="481" y="31" text-anchor="middle" class="kwork-svg-title">kanban_board.rs</text>
                <text x="481" y="46" text-anchor="middle" class="kwork-svg-sub">6-column state sync</text>
              </g>
              <g class="kwork-node kwork-node--4">
                <rect x="382" y="100" width="198" height="44" rx="8"/>
                <text x="481" y="119" text-anchor="middle" class="kwork-svg-title">tests/rbac_e2e.rs</text>
                <text x="481" y="134" text-anchor="middle" class="kwork-svg-sub">+18 assertions</text>
              </g>
            </svg>
            <div class="kwork-plan-steps">
              <div class="kwork-step-row kwork-step-row--1"><span class="kwork-step-check">✓</span><span>{p1_s1}</span><code>0.4s</code></div>
              <div class="kwork-step-row kwork-step-row--2"><span class="kwork-step-check">✓</span><span>{p1_s2}</span><code>0.8s</code></div>
              <div class="kwork-step-row kwork-step-row--3"><span class="kwork-step-dot"></span><span>{p1_s3}</span><span class="kwork-implement-badge">{p1_cta} →</span></div>
            </div>
          </div>
        </div>

        <!-- Stage 02: Parallel Subagents Fan-Out -->
        <div class="kwork-stage-scene" role="tabpanel" id="kwork-stage-swarm" data-kwork-stage-panel="swarm" hidden>
          <div class="kwork-scene-chrome">
            <span class="kwork-scene-pill kwork-scene-pill--emerald">KAR CONTROL PLANE · 4 AGENTS LIVE</span>
            <span class="kwork-scene-mono">5h Quota: 86% · Zero token markup</span>
          </div>
          <div class="kwork-swarm-canvas">
            <div class="kwork-swarm-hub">
              <span class="kwork-swarm-core-ring" aria-hidden="true"></span>
              <span class="kwork-swarm-emblem">{ico_aster}</span>
              <strong>Aster Coordinator</strong>
              <small>{p2_hub}</small>
            </div>
            <svg class="kwork-swarm-wires" viewBox="0 0 120 220" fill="none" aria-hidden="true">
              <path class="kwork-wire-base" d="M4 110C54 110 56 34 116 34M4 110H116M4 110C54 110 56 186 116 186"/>
              <path class="kwork-wire-pulse" d="M4 110C54 110 56 34 116 34" pathLength="1"/>
              <path class="kwork-wire-pulse kwork-wire-pulse--d1" d="M4 110H116" pathLength="1"/>
              <path class="kwork-wire-pulse kwork-wire-pulse--d2" d="M4 110C54 110 56 186 116 186" pathLength="1"/>
            </svg>
            <div class="kwork-swarm-workers">
              <div class="kwork-worker-card kwork-worker-card--1">
                <div class="kwork-worker-head">{ico_claude}<strong>Claude Code</strong><span class="kwork-worker-state">streaming</span></div>
                <p>{p2_w1}</p>
                <div class="kwork-worker-meter"><i style="--w-fill:88%"></i></div>
              </div>
              <div class="kwork-worker-card kwork-worker-card--2">
                <div class="kwork-worker-head">{ico_codex}<strong>OpenAI Codex</strong><span class="kwork-worker-state">verifying</span></div>
                <p>{p2_w2}</p>
                <div class="kwork-worker-meter"><i style="--w-fill:74%"></i></div>
              </div>
              <div class="kwork-worker-card kwork-worker-card--3">
                <div class="kwork-worker-head">{ico_ag}<strong>Antigravity</strong><span class="kwork-worker-state">ready</span></div>
                <p>{p2_w3}</p>
                <div class="kwork-worker-meter"><i style="--w-fill:94%"></i></div>
              </div>
            </div>
          </div>
        </div>

        <!-- Stage 03: Isolated Git Worktree & Live Diff -->
        <div class="kwork-stage-scene" role="tabpanel" id="kwork-stage-diff" data-kwork-stage-panel="diff" hidden>
          <div class="kwork-scene-chrome">
            <span class="kwork-scene-pill">git worktree · feat/agent-space-v1</span>
            <span class="kwork-scene-mono kwork-test-badge">cargo test · <strong data-kwork-test-count>166</strong> passed</span>
          </div>
          <div class="kwork-live-diff-box">
            <div class="kwork-live-diff-head">
              <code>crates/kar_desktop/src/space/board.rs</code>
              <span class="kwork-diff-delta"><b class="plus">+18</b> <b class="minus">-3</b></span>
            </div>
            <div class="kwork-diff-stream">
              <div class="kwork-dline"><span>41</span><code>pub fn delete_task_and_unblock(&amp;mut self, id: TaskId) &#123;</code></div>
              <div class="kwork-dline kwork-dline--del"><span>42</span><code>-   self.tasks.remove(&amp;id);</code></div>
              <div class="kwork-dline kwork-dline--add kwork-dline--s1"><span>42</span><code>+   self.tasks.remove(&amp;id);</code></div>
              <div class="kwork-dline kwork-dline--add kwork-dline--s2"><span>43</span><code>+   self.clear_downstream_blockers(id);</code></div>
              <div class="kwork-dline kwork-dline--add kwork-dline--s3"><span>44</span><code>+   self.sync_inline_editor_focus();</code></div>
              <div class="kwork-dline"><span>45</span><code>&#125;</code></div>
            </div>
            <div class="kwork-diff-footer-bar">
              <span>{p3_note}</span>
              <span class="kwork-draft-chip">{p3_chip}</span>
            </div>
          </div>
        </div>

        <!-- Stage 04: Offline Whisper Voice + 6-Column Agent Space Kanban -->
        <div class="kwork-stage-scene" role="tabpanel" id="kwork-stage-space" data-kwork-stage-panel="space" hidden>
          <div class="kwork-scene-chrome">
            <span class="kwork-scene-pill kwork-scene-pill--cobalt">WHISPER BASE Q8_0 · OFFLINE CPU</span>
            <span class="kwork-scene-mono">Agent Space · 6-Column Flow</span>
          </div>
          <div class="kwork-space-canvas">
            <div class="kwork-voice-pod">
              <div class="kwork-voice-top">
                <span class="kwork-rec-dot" aria-hidden="true"></span>
                <strong>{p4_voice_lbl}</strong>
                <code>0 ms cloud upload</code>
              </div>
              <div class="kwork-waveform" aria-hidden="true">{wave_bars}</div>
              <p class="kwork-voice-transcript">“{p4_transcript}”</p>
            </div>
            <div class="kwork-kanban-mini" aria-hidden="true">
              <div class="kwork-kb-col">
                <span class="kwork-kb-head">IN PROGRESS · 2</span>
                <div class="kwork-kb-card kwork-kb-card--static"><span>RBAC Matrix</span><small>Codex</small></div>
                <div class="kwork-kb-card kwork-kb-card--gliding"><span>Webhook E2E</span><small>Aster · AI</small></div>
              </div>
              <div class="kwork-kb-col">
                <span class="kwork-kb-head">REVIEW · 1</span>
                <div class="kwork-kb-slot-ghost"></div>
                <div class="kwork-kb-card kwork-kb-card--static"><span>Kantor .xlsx</span><small>Claude</small></div>
              </div>
              <div class="kwork-kb-col">
                <span class="kwork-kb-head">DONE · 14</span>
                <div class="kwork-kb-card kwork-kb-card--done"><span>v0.1.0 DMG ✓</span><small>166 tests</small></div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "看着智能体规划、并发改码、过测试，全程尽在掌控",
            "Watch agents plan, parallelize, verify diffs, and ship—live."
        ),
        desc = tr(
            en,
            "悬停或点击任意阶段自由检视。从只读规划、多智能体并发接力、独立 Worktree 回归验证，到离线语音派单与六列看板流转，在一个原生窗口内闭环。",
            "Hover to pause or click any stage. From read-only /plan graphs and parallel subagent dispatch to isolated Git worktrees, offline voice, and 6-column kanban flow."
        ),
        rail_aria = tr(
            en,
            "智能体软件工厂四阶段演示",
            "Four-stage autonomous build workflow"
        ),
        p1_prompt = tr(
            en,
            "重构任务看板循环依赖防护，删除阻塞任务时自动解除下游卡片锁定，并补齐端到端测试。",
            "Guard against circular task dependencies, auto-unblock downstream cards on delete, and add E2E tests."
        ),
        p1_s1 = tr(
            en,
            "扫描工作区有向无环图（DAG）与下游阻塞索引",
            "Indexed workspace task DAG and downstream blocker edges"
        ),
        p1_s2 = tr(
            en,
            "定位 3 处状态流转入口并生成零破坏变更方案",
            "Mapped 3 state transitions and verified read-only edit plan"
        ),
        p1_s3 = tr(
            en,
            "方案就绪 · 等待一键确认执行",
            "Plan verified · ready to execute"
        ),
        p1_cta = tr(en, "实施计划", "Implement plan"),
        ico_aster = agent_svg("aster", 28),
        p2_hub = tr(
            en,
            "统一上下文 · 自动额度路由",
            "Shared context · quota-aware"
        ),
        ico_claude = agent_svg("claude", 18),
        ico_codex = agent_svg("codex", 18),
        ico_ag = agent_svg("antigravity", 18),
        p2_w1 = tr(
            en,
            "重构 KUI 六列看板拖拽与内联标题同步",
            "Refining 6-column KUI kanban drag & inline edit sync"
        ),
        p2_w2 = tr(
            en,
            "编写循环依赖与 RBAC 权限矩阵对抗测试",
            "Running cycle-guard & RBAC matrix adversarial tests"
        ),
        p2_w3 = tr(
            en,
            "同步移动端扫码配对与群机器人 Webhook 通知",
            "Syncing mobile QR pairing & group webhook notifications"
        ),
        p3_note = tr(
            en,
            "独立 Git Worktree 沙箱验证通过，主分支零污染",
            "Verified in isolated Git worktree without touching main"
        ),
        p3_chip = tr(en, "起草审查 · Draft review", "Draft review"),
        p4_voice_lbl = tr(
            en,
            "本地麦克风离线听写 · 中英自动识别",
            "Offline Whisper Dictation · Auto Lang"
        ),
        p4_transcript = tr(
            en,
            "把 Webhook E2E 卡片移到 Review，顺便更新发布说明里的 SHA-256 校验值。",
            "Move Webhook E2E into Review and update the release notes SHA-256 digest."
        ),
    )
}

/// Section 04: 3D-Tilt & Proximity-Spotlight Bento Grid (`#bento`) with live vector miniatures.
fn bento_section(en: bool) -> String {
    format!(
        r##"<section class="kwork-section" id="bento" aria-labelledby="kwork-bento-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-section-head kense-reveal">
      <p class="kwork-eyebrow">04 / ARCHITECTURAL PRECISION</p>
      <h2 id="kwork-bento-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kwork-bento-grid kense-reveal" data-kwork-spotlight-group>
      <article class="kwork-bento-card kwork-bento-card--wide" data-kwork-tilt data-kwork-spot>
        <div class="kwork-bento-surface" data-kwork-tilt-surface>
          <div class="kwork-bento-visual kwork-bento-visual--quota" aria-hidden="true">
            <div class="kwork-gauge-row">
              <div class="kwork-gauge-pill"><span>5H WINDOW</span><strong>88%</strong><i style="--g-w:88%"></i></div>
              <div class="kwork-gauge-pill"><span>7D ROLLING</span><strong>92%</strong><i style="--g-w:92%"></i></div>
            </div>
            <div class="kwork-route-ticker">
              <span class="dot"></span><code>AccountUsage · preflight passed → dispatching turn</code>
            </div>
          </div>
          <h3>{c1_h}</h3>
          <p>{c1_p}</p>
        </div>
      </article>

      <article class="kwork-bento-card" data-kwork-tilt data-kwork-spot>
        <div class="kwork-bento-surface" data-kwork-tilt-surface>
          <div class="kwork-bento-visual kwork-bento-visual--sandbox" aria-hidden="true">
            <svg viewBox="0 0 240 88" fill="none">
              <rect x="14" y="14" width="212" height="60" rx="10" stroke="currentColor" stroke-opacity="0.16" stroke-dasharray="4 4"/>
              <rect x="28" y="26" width="184" height="36" rx="7" fill="currentColor" fill-opacity="0.05" stroke="currentColor" stroke-opacity="0.28"/>
              <circle cx="48" cy="44" r="5" class="kwork-pulse-dot"/>
              <text x="64" y="48" class="kwork-svg-mono">Seatbelt · KSandbox</text>
            </svg>
          </div>
          <h3>{c2_h}</h3>
          <p>{c2_p}</p>
        </div>
      </article>

      <article class="kwork-bento-card" data-kwork-tilt data-kwork-spot>
        <div class="kwork-bento-surface" data-kwork-tilt-surface>
          <div class="kwork-bento-visual kwork-bento-visual--qr" aria-hidden="true">
            <div class="kwork-omni-pills">
              <span>QR Mobile Pair</span>
              <span>Webhook Bot</span>
              <span>kar chat watch</span>
            </div>
          </div>
          <h3>{c3_h}</h3>
          <p>{c3_p}</p>
        </div>
      </article>

      <article class="kwork-bento-card kwork-bento-card--wide-end" data-kwork-tilt data-kwork-spot>
        <div class="kwork-bento-surface" data-kwork-tilt-surface>
          <div class="kwork-bento-visual kwork-bento-visual--gpui" aria-hidden="true">
            <div class="kwork-fps-strip">
              <div class="kwork-fps-metric"><strong>120<span>fps</span></strong><small>Metal / DirectX / Vulkan</small></div>
              <div class="kwork-fps-bars"><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i></div>
              <div class="kwork-fps-metric"><strong>0<span>MB</span></strong><small>Chromium / Electron</small></div>
            </div>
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
            "把每一处高频工程细节打磨成直觉",
            "Engineered down to the last micro-interaction."
        ),
        desc = tr(
            en,
            "从发送前额度预查、操作系统级进程沙箱、扫码跨端协同，到 120fps 纯 Rust 硬件加速渲染——没有臃肿套壳，只有跟手的原生质感。",
            "Upfront quota telemetry, OS-level subprocess sandboxing, mobile QR & webhook sync, and 120fps native GPU rendering without a single byte of Electron."
        ),
        c1_h = tr(
            en,
            "发送前预查模型限流窗口",
            "Upfront Quota & Rate-Limit Telemetry"
        ),
        c1_p = tr(
            en,
            "在派发重型任务前自动读取 5 小时与 7 天滑动额度窗口（AccountUsage），余量告急时提前提示平滑切换智能体。",
            "Reads 5-hour and 7-day rolling AccountUsage windows before dispatching heavy loops so autonomous runs never stall mid-patch."
        ),
        c2_h = tr(
            en,
            "默认沙箱隔离与单次授权",
            "OS Sandbox & Single-Use Approvals"
        ),
        c2_p = tr(
            en,
            "结合 Seatbelt / seccomp / AppContainer 隔离敏感目录，涉及高危命令或外部网络时即时弹出显式审批。",
            "Confines tool subprocesses via Seatbelt, seccomp, or AppContainer while surfacing crisp single-use approval prompts."
        ),
        c3_h = tr(
            en,
            "扫码移动协同与群机器人",
            "Mobile Pairing, Webhooks & TUI"
        ),
        c3_p = tr(
            en,
            "内置 Axum 扫码配对与群机器人 Webhook 通道，离开工位也能在手机或终端 kar chat watch 随时审批与接续。",
            "Pair your phone via QR, wire team webhooks, or run kar chat watch in any SSH session to stay attached anywhere."
        ),
        c4_h = tr(
            en,
            "纯正 Rust + KUI + GPUI 120fps 架构",
            "Pure Rust + KUI + GPUI at 120fps"
        ),
        c4_p = tr(
            en,
            "与 KUI 组件库同源构建，直接调用 Metal、DirectX 与 Vulkan 渲染管线，常驻内存远低于传统 Web 套壳工具。",
            "Built on KUI over Metal, DirectX, and Vulkan—instant cold starts, razor-sharp typography, and minimal RAM across workspaces."
        ),
    )
}

fn guide_widget(en: bool) -> String {
    let prefix = path(en);
    let open = tr(en, "打开 KWork 向导", "Open KWork guide");
    let close = tr(en, "收起 KWork 向导", "Close KWork guide");
    let name = tr(en, "KWork 向导", "KWork guide");
    let items = [
        (
            format!("{prefix}/kwork/download/"),
            "download",
            tr(en, "下载 KWork v0.1.0", "Download KWork v0.1.0"),
            "132 MB",
        ),
        (
            format!("{prefix}/kwork/#factory"),
            "spark",
            tr(en, "观看四阶段自治流水线", "4-Stage Agent Factory"),
            "Live",
        ),
        (
            format!("{prefix}/kwork/#live"),
            "terminal",
            tr(en, "交互体验 GPUI 工作台", "Interactive GPUI Demo"),
            "WASM",
        ),
        (
            format!("{prefix}/kwork/#office"),
            "box",
            tr(en, "原生 Office 与离线语音", "Native Office & Voice"),
            "Kantor",
        ),
        (
            format!("{prefix}/"),
            "arrow",
            tr(en, "返回 Kense 官网首页", "Back to Kense"),
            "Kense",
        ),
    ];

    let mut links = String::new();
    for (idx, (href, glyph, label, tag)) in items.iter().enumerate() {
        links.push_str(&format!(
            r#"<a href="{href}" style="--choice-delay:{}ms"><span class="kense-choice-bracket" aria-hidden="true">&gt;</span>{}<span class="kense-choice-text">{label}</span><span class="kense-choice-tag">{tag}</span></a>"#,
            65 + idx * 24,
            icon(glyph, 15),
        ));
    }

    let trigger = button(
        &format!(
            r#"class="kense-guide-trigger" aria-expanded="false" aria-controls="kense-guide-choices" aria-label="{open}" data-open-label="{open}" data-close-label="{close}""#
        ),
        &format!(
            r#"<span class="kense-guide-gaze" aria-hidden="true"><span class="kense-guide-eyes"><i></i><i></i></span></span><span class="kense-guide-name" aria-hidden="true">{name}</span><svg class="kense-guide-cross" width="15" height="15" viewBox="0 0 16 16" fill="none" aria-hidden="true"><path d="m4 4 8 8m0-8-8 8" stroke="currentColor" stroke-width="1.45" stroke-linecap="round"/></svg>"#
        ),
    );

    let speech_copy = button(
        r#"class="kense-guide-copy" hidden data-kind="command" data-spring-copy"#,
        &format!(
            "{}<span>{}</span>",
            copy_mark("copy"),
            tr(en, "复制命令", "Copy")
        ),
    );

    format!(
        r#"<canvas class="kense-guide-trail" data-guide-trail aria-hidden="true"></canvas>
<div class="kense-guide" id="kense-guide" data-copy-cmd-msg="{msg_cmd}" data-copy-prompt-msg="{msg_prompt}">
  <div class="kense-guide-shell">
    <svg class="kense-guide-ink" aria-hidden="true" focusable="false">
      <rect width="100%" height="100%" rx="10" fill="currentColor"/>
      <rect class="kense-guide-rim" x="0.5" y="0.5" width="calc(100% - 1px)" height="calc(100% - 1px)" rx="9.5" fill="none"/>
      <svg x="49%" y="100%" width="1" height="1" overflow="visible">
        <path class="kense-guide-tail" fill="currentColor" d="M-7-1H10v1H9q-1.3 0-2.4 1.1l-11 10.4q-2.1 1.9-1.7-1.3l1.2-8.8Q-4.7 0-6.3 0H-7Z"/>
      </svg>
    </svg>
    {trigger}
    <div class="kense-guide-speech" hidden><strong class="kense-speech-title"></strong><p class="kense-speech-body" hidden></p>{speech_copy}</div>
    <nav class="kense-guide-choices" id="kense-guide-choices" aria-label="{name}" hidden>{links}</nav>
  </div>
</div>"#,
        msg_cmd = tr(
            en,
            "命令已复制 · 可直接粘贴到终端运行",
            "Command copied · ready in terminal"
        ),
        msg_prompt = tr(
            en,
            "已复制 · 直接粘贴给你的编程 Agent",
            "Copied · paste directly into your coding agent"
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
  <div class="kwork-optics" data-kwork-optics aria-hidden="true">
    <canvas class="kwork-aurora-canvas" data-kwork-aurora></canvas>
    <div class="kwork-grid-mask"></div>
    <div class="kwork-light-field">
      <img src="/assets/cover-refraction.webp" alt="" width="1200" height="640" draggable="false">
      <canvas data-kwork-ribbon width="600" height="320" hidden></canvas>
    </div>
  </div>
  {floats}
  <div class="kense-shell kwork-hero-inner">
    <div class="kwork-hero-frame">
      <span class="kwork-crosshair kwork-crosshair--tl" aria-hidden="true"></span>
      <span class="kwork-crosshair kwork-crosshair--tr" aria-hidden="true"></span>
      <div class="kwork-hero-top-row">
        <a class="kwork-release-pill" href="{rel_url}" target="_blank" rel="noreferrer" data-kwork-dl="release" data-kense-hint="{rel_hint}">
          <span class="kwork-release-dot" aria-hidden="true"></span>
          <span>KWork <strong data-kwork-release-version>v{rel_ver}</strong></span>
          <span class="kwork-release-sep" aria-hidden="true">·</span>
          <span>{rel_note}</span>
          <span class="kwork-release-ext" aria-hidden="true">↗</span>
        </a>
      </div>
      <h1 class="kwork-hero-title" id="kwork-hero-title">
        <span class="kwork-hero-line1">{h1_line1}</span>
        <span class="kwork-hero-line2"><span>{h1_prefix}</span>{reel}</span>
      </h1>
      <p class="kwork-hero-lead">{lead}</p>
      <div class="kwork-cta-cluster">
        <div class="kwork-cta-buttons">
          {primary_dl}
          <a class="kwork-secondary-btn interactive" href="{prefix}/kwork/download/" data-kense-hint="{all_dl_hint}">
            <span>{all_dl_text}</span>
            {arrow_act}
          </a>
          <div class="kense-guide-home kwork-guide-home" data-kense-guide-home aria-hidden="true"></div>
        </div>
        <div class="kwork-platform-strip" role="group" aria-label="{plat_aria}">
          <div class="kwork-platform-links">
            <a class="kwork-plat-chip" href="{mac_url}" data-kwork-dl="macos-arm64" data-kense-hint="{mac_hint}">{ico_mac}<span>macOS</span><small>.dmg</small></a>
            <a class="kwork-plat-chip" href="{prefix}/kwork/download/#windows" data-kense-hint="{win_hint}">{ico_win}<span>Windows</span><small>x64</small></a>
            <a class="kwork-plat-chip" href="{prefix}/kwork/download/#linux" data-kense-hint="{lin_hint}">{ico_lin}<span>Linux</span><small>AppImage</small></a>
            <a class="kwork-plat-chip kwork-plat-chip--muted" href="{sha_url}" target="_blank" rel="noreferrer" data-kwork-dl="sha256" data-kense-hint="{sha_hint}"><span>SHA-256</span></a>
          </div>
          {cli_copy}
        </div>
      </div>
    </div>
  </div>
</section>"##,
        floats = floating_agent_marks(),
        rel_url = RELEASE_URL,
        rel_ver = RELEASE_VERSION,
        rel_note = tr(
            en,
            "正式发布 · Rust + GPUI 原生桌面",
            "Official Release · Rust + GPUI Desktop"
        ),
        rel_hint = tr(
            en,
            "查看 KWork v0.1.0 发布说明：智能体空间看板、多智能体协同与安装包校验值",
            "View KWork v0.1.0 release notes: Agent Space kanban, workflows & SHA-256 digest"
        ),
        h1_line1 = tr(
            en,
            "面向编程智能体的原生工作台",
            "The native desktop built for"
        ),
        h1_prefix = tr(en, "一站贯通", "autonomous"),
        reel = hero_capability_reel(en),
        lead = tr(
            en,
            "用纯 Rust、GPUI 与 KUI 原生打造，零 Electron 负担。直接复用本机 Claude Code、Codex、Antigravity 与 OpenCode 订阅，将多智能体并发协作、六列空间看板、同屏 Git Diff、离线 Whisper 语音与原生 Office 融为一炉。",
            "Crafted in pure Rust with GPUI and KUI—zero Electron overhead. Unify your Claude Code, Codex, Antigravity, and OpenCode subscriptions with Agent Space kanban, side-by-side Git diffs, offline Whisper dictation, and native Office."
        ),
        primary_dl = primary_os_download_button(en, prefix, r#" id="kwork-hero-download""#),
        all_dl_text = tr(en, "全部平台与 CLI", "All platforms & CLI"),
        all_dl_hint = tr(
            en,
            "查看 macOS、Windows、Linux 安装包与源码构建指南",
            "View macOS, Windows, Linux installers and CLI setup"
        ),
        arrow_act = company::svg::action_content(""),
        plat_aria = tr(
            en,
            "支持的操作系统与命令行安装",
            "Supported platforms and CLI install"
        ),
        mac_url = MAC_ARM64_URL,
        sha_url = RELEASE_URL,
        ico_mac = os_svg("macos", 14),
        ico_win = os_svg("windows", 13),
        ico_lin = os_svg("linux", 14),
        mac_hint = tr(
            en,
            "直接下载 Kwork-0.1.0-macOS-arm64.dmg (132 MB)",
            "Direct download: Kwork-0.1.0-macOS-arm64.dmg (132 MB)"
        ),
        win_hint = tr(
            en,
            "前往下载 Windows 10/11 (x64) 安装程序",
            "View Windows 10/11 (x64) installer"
        ),
        lin_hint = tr(
            en,
            "查看 Linux AppImage 与源码构建方式",
            "View Linux AppImage & source build instructions"
        ),
        sha_hint = tr(
            en,
            "查看 Kwork v0.1.0 官方 SHA-256 校验值",
            "Inspect official SHA-256 checksum for Kwork v0.1.0"
        ),
        cli_copy = copy_cmd_btn(
            en,
            KAR_INSTALL_CMD,
            "cargo install --git …/Kar.git --bin kar",
            tr(
                en,
                "点击复制：安装 Kar 命令行工具（与 KWork 共享会话日志）",
                "Click to copy: install the Kar CLI (shares chat logs with KWork)"
            ),
            "kwork-cli-pill",
        ),
    );

    let factory = factory_section(en);

    let workbench = format!(
        r##"<section class="kwork-section" id="live" aria-labelledby="kwork-live-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-section-head kwork-section-head--split kense-reveal">
      <div>
        <p class="kwork-eyebrow">02 / LIVE 120FPS GPUI WORKBENCH</p>
        <h2 id="kwork-live-title">{sec_h}</h2>
      </div>
      <p class="kwork-head-aside">{sec_p}</p>
    </div>
    <div class="kwork-live-bezel kense-reveal" data-kwork-live-stage>
      <div class="kwork-beam-border" aria-hidden="true"></div>
      <div class="kwork-live-card">
        <div class="kwork-live-chrome">
          <div class="kwork-window-dots" aria-hidden="true"><i></i><i></i><i></i></div>
          <div class="kwork-live-title-group">
            <span class="kwork-live-kicker">{live_title}</span>
            <span class="kwork-live-sub">{live_sub}</span>
          </div>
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
        sec_h = tr(
            en,
            "不是录屏动画，直接在浏览器里点按真实 GPUI 窗口",
            "Not a video mock. Interact with the real GPUI app right here."
        ),
        sec_p = tr(
            en,
            "下方窗口由与桌面安装包完全同源的 Rust + KUI + GPUI 代码编译为 WebAssembly 实时渲染。直接点击左侧目录、切换会话或查看右侧 Diff。",
            "Compiled to WebAssembly from the exact same Rust + KUI + GPUI codebase as Kwork.app. Click threads, inspect Git diffs, and test controls live."
        ),
        live_title = tr(
            en,
            "KWork.app — 原生三栏工作台",
            "KWork.app — Native Three-Pane Workbench"
        ),
        live_sub = tr(
            en,
            "会话流 · 离线听写 · 行级 Git Diff",
            "Threads · Offline Dictation · Unified Diff"
        ),
        live_badge = tr(en, "GPUI WebAssembly 实时运行", "Live GPUI WebAssembly"),
        gpui_aria = tr(
            en,
            "KWork 实时 GPUI 工作台演示",
            "KWork live GPUI workbench demo"
        ),
    );

    let agents = [
        (
            "aster",
            "Aster",
            tr(en, "内置主力引擎", "Built-in engine"),
            "Bundled in KWork.app",
        ),
        ("claude", "Claude Code", "Anthropic", "claude auth login"),
        ("codex", "OpenAI Codex", "OpenAI", "codex login"),
        (
            "antigravity",
            "Antigravity",
            "Google DeepMind",
            "Google sign-in",
        ),
        (
            "opencode",
            "OpenCode",
            tr(en, "开源双协议 v1 / v2", "Open Source v1 / v2"),
            "opencode auth login",
        ),
        (
            "cursor",
            "Cursor & Gemini CLI",
            tr(en, "本机 CLI 适配器", "Local CLI adapters"),
            "agent / gemini auth",
        ),
        ("deepseek", "DeepSeek", "ACP · dsh-acp", "DEEPSEEK_API_KEY"),
        ("kimi", "Kimi & Grok", "Moonshot · xAI", "kimi / grok login"),
    ];
    let mut agent_cards = String::new();
    for (id, name, role, cmd) in agents {
        agent_cards.push_str(&format!(
            r#"<article class="kwork-agent-card" data-kwork-spot>
  <div class="kwork-spot-inner">
    <div class="kwork-agent-top">
      <span class="kwork-agent-mark">{mark}</span>
      <span class="kwork-agent-role">{role}</span>
    </div>
    <h3>{name}</h3>
    <code class="kwork-agent-cmd">{cmd}</code>
  </div>
</article>"#,
            mark = agent_svg(id, 24),
        ));
    }

    let harnesses = format!(
        r##"<section class="kwork-section" id="harnesses" aria-labelledby="kwork-harnesses-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-section-head kense-reveal">
      <p class="kwork-eyebrow">03 / BRING YOUR OWN SUBSCRIPTION</p>
      <h2 id="kwork-harnesses-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kwork-agent-grid kense-reveal" data-kwork-spotlight-group>{agent_cards}</div>
    <div class="kwork-proof-grid kense-reveal">
      <div class="kwork-proof-item">
        <h3>{pr1_h}</h3>
        <p>{pr1_p}</p>
      </div>
      <div class="kwork-proof-item">
        <h3>{pr2_h}</h3>
        <p>{pr2_p}</p>
      </div>
      <div class="kwork-proof-item">
        <h3>{pr3_h}</h3>
        <p>{pr3_p}</p>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "自带现有订阅，一个窗口调度全部主力编程智能体",
            "Bring your own subscription. Every major coding agent in one window."
        ),
        desc = tr(
            en,
            "不转售 API Key，不设额外额度墙。KWork 底层由 Kar 控制面驱动，直接复用你本机已登录的智能体 CLI 或自建 KStack /v1 端点。",
            "No resold API keys and zero middleman markups. Powered by the Kar control plane, KWork reuses your local CLI logins and self-hosted KStack /v1 endpoints."
        ),
        pr1_h = tr(
            en,
            "零中间抽成，直连原厂订阅",
            "Zero key resale or quota caps"
        ),
        pr1_p = tr(
            en,
            "已经开通了 Claude Pro/Max、ChatGPT Plus/Pro 或企业私有 KStack 网关？登录一次即可直接在 KWork 会话中调用。",
            "Already paying for Claude Pro/Max, ChatGPT Plus/Pro, or running a self-hosted KStack gateway? Use it directly with zero markup."
        ),
        pr2_h = tr(
            en,
            "中途切换模型与子任务委派",
            "Mid-thread handoff & subagents"
        ),
        pr2_p = tr(
            en,
            "无需重开对话重新喂上下文。同一个会话中途可随时切换更强推理模型，或将多阶段流程拆给不同专长助手自动创建运行时会话。",
            "Switch models mid-conversation or route multi-stage workflow steps to specialized subagents with full thread context intact."
        ),
        pr3_h = tr(
            en,
            "团队规范沉淀与 RBAC 协同",
            "Team conventions & RBAC workflows"
        ),
        pr3_p = tr(
            en,
            "自动遵守仓库 AGENTS.md 约定，内置团队流程模板、成员权限矩阵与通知通道，让多人与多智能体在统一规范下交付。",
            "Honors repository AGENTS.md rules natively while enforcing team workflow templates, RBAC permissions, and completion alerts."
        ),
    );

    let bento = bento_section(en);

    let office = format!(
        r##"<section class="kwork-section" id="office" aria-labelledby="kwork-office-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-section-head kwork-section-head--split kense-reveal">
      <div>
        <p class="kwork-eyebrow">05 / EMBEDDED NATIVE OFFICE</p>
        <h2 id="kwork-office-title">{title}</h2>
      </div>
      <p class="kwork-head-aside">{desc}</p>
    </div>
    <div class="kwork-office-showcase kense-reveal">
      <div class="kwork-office-bar">
        <div class="kwork-office-tabs" data-kwork-office-tabs role="tablist" aria-label="{tabs_aria}">
          <span class="kwork-office-indicator" aria-hidden="true"></span>
          {tab_sheets}
          {tab_docs}
          {tab_slides}
        </div>
        <span class="kwork-office-meta">{office_meta}</span>
      </div>
      <div class="kwork-office-stage">
        <div class="kwork-office-panel is-active" role="tabpanel" id="kwork-panel-sheets" data-kwork-office-panel="sheets">
          <div class="kwork-office-shot">
            <img class="light" src="/assets/kwork/sheets-light-800.webp" width="800" height="533" loading="lazy" alt="{alt_sheets}">
            <img class="dark" src="/assets/kwork/sheets-dark-800.webp" width="800" height="533" loading="lazy" alt="{alt_sheets}">
          </div>
          <div class="kwork-office-caption">
            <span class="kwork-office-tag">IRONCALC ENGINE</span>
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
            <span class="kwork-office-tag">LOSSLESS OOXML</span>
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
            <span class="kwork-office-tag">LIVE SLIDE CANVAS</span>
            <strong>{sl_h}</strong>
            <p>{sl_p}</p>
          </div>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "不止于写代码：原生内嵌表格、文档与演示文稿",
            "Beyond code: native spreadsheets, docs, and slide decks."
        ),
        desc = tr(
            en,
            "KWork 内嵌纯 Rust 原生办公套件 Kantor 与 Office MCP。智能体与你在同一个分屏内读写 .xlsx、.docx 与 .pptx，完整保留原始复杂排版。",
            "KWork embeds the native Rust Kantor Office suite and Office MCP so agents read and update real .xlsx, .docx, and .pptx files beside your code."
        ),
        tabs_aria = tr(en, "内嵌原生办公文档类型", "Embedded native Office editors"),
        tab_sheets = button(
            r#"class="kwork-office-tab is-active" role="tab" aria-selected="true" aria-controls="kwork-panel-sheets" data-kwork-office-tab="sheets""#,
            tr(en, "表格 Sheets · .xlsx", "Sheets · .xlsx"),
        ),
        tab_docs = button(
            r#"class="kwork-office-tab" role="tab" aria-selected="false" tabindex="-1" aria-controls="kwork-panel-docs" data-kwork-office-tab="docs""#,
            tr(en, "文档 Docs · .docx", "Docs · .docx"),
        ),
        tab_slides = button(
            r#"class="kwork-office-tab" role="tab" aria-selected="false" tabindex="-1" aria-controls="kwork-panel-slides" data-kwork-office-tab="slides""#,
            tr(en, "演示 Slides · .pptx", "Slides · .pptx"),
        ),
        office_meta = tr(
            en,
            "IronCalc 公式引擎 · OOXML 无损往返 · 内置 Office MCP",
            "IronCalc formulas · Lossless OOXML · Built-in Office MCP"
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
            "内置 IronCalc 公式计算与多工作表标签，智能体可通过 Office MCP 直接填充数据、校验公式并保留原始单元格样式。",
            "Powered by the IronCalc formula engine so agents can query ranges, update formulas, and preserve workbook formatting."
        ),
        dc_h = tr(
            en,
            "分页排版文档（.docx / PDF 预览）",
            "Paginated Documents (.docx & PDF)"
        ),
        dc_p = tr(
            en,
            "原生解析段落样式、表格、批注与修订记录，保存时仅改写变动节点，绝不破坏外部 Word 复杂版式。",
            "Edits headings, tables, and tracked changes natively while preserving untouched OOXML parts byte-for-byte."
        ),
        sl_h = tr(
            en,
            "演示文稿（.pptx 画布编辑）",
            "Presentations (.pptx Slide Canvas)"
        ),
        sl_p = tr(
            en,
            "缩略图导航与画布对象直接编辑，智能体可根据仓库代码进展自动生成或更新架构汇报页。",
            "Slide navigator and live canvas editing—let your coding agent turn repository milestones straight into clean decks."
        ),
    );

    let open_source = format!(
        r##"<section class="kwork-section" id="open-source" aria-labelledby="kwork-oss-title">
  <div class="kense-shell">
    <div class="kwork-oss-grid kense-reveal">
      <div class="kwork-oss-copy">
        <p class="kwork-eyebrow">06 / TERMINAL TUI &amp; OPEN SOURCE</p>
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
            <button type="button" class="kwork-term-tab" role="tab" aria-selected="false" data-kwork-term-tab="headless" data-term-copy="{cmd_headless}">Headless &amp; Watch</button>
            <button type="button" class="kwork-term-tab" role="tab" aria-selected="false" data-kwork-term-tab="source" data-term-copy="{cmd_src}">Build Source</button>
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
            "桌面端与终端一体两面，全栈 Rust 源码开放",
            "Desktop GUI + Terminal CLI. 100% open-source Rust."
        ),
        desc = tr(
            en,
            "既可以打开原生 GPUI 桌面窗口享受多栏可视化工作台，也可以在 SSH 或 CI 流水线中运行 kar 命令行无头执行；两者实时共享本地会话日志，随时自由 Fork 定制。",
            "Work visually in the 120fps GPUI desktop app or run kar headlessly in SSH and CI pipelines—both share the exact same local journals and open-source Rust crates."
        ),
        gh_kwork = company::svg::action_content(tr(en, "浏览 kwork 仓库", "kense-labs/kwork")),
        gh_kar = tr(en, "Kar 运行时仓库 ↗", "Kar runtime repo ↗"),
        term_aria = tr(
            en,
            "终端安装与使用模式",
            "Terminal CLI and source build commands"
        ),
        cmd_kar = esc(KAR_INSTALL_CMD),
        cmd_headless = esc(KAR_HEADLESS_CMD),
        cmd_src = esc(KWORK_SOURCE_CMD),
        copy_build = button(
            &format!(
                r#"class="kwork-terminal-copy" data-kwork-term-copy data-copy="{}" data-kind="command" data-spring-copy data-kense-hint="{}" aria-label="{}""#,
                esc(KAR_INSTALL_CMD),
                esc(tr(
                    en,
                    "复制当前终端面板命令",
                    "Copy active terminal command"
                )),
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
            "一键编译安装跨平台 kar 命令行工具",
            "Install the cross-platform kar CLI"
        ),
        c_run = tr(
            en,
            "在当前目录启动交互式会话（与 KWork 桌面端实时同步）",
            "Launch interactive session synced with KWork.app"
        ),
        c_goal = tr(
            en,
            "发起 /goal 自治闭环任务",
            "Dispatch an autonomous /goal loop"
        ),
        c_watch = tr(
            en,
            "在终端实时流式观察桌面窗口正在运行的任务",
            "Stream live turns from your desktop workspace"
        ),
    );

    let closing_dl = format!(
        r##"<section class="kwork-section kwork-closing" id="download" aria-labelledby="kwork-closing-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-closing-card kense-reveal">
      <canvas class="kwork-dot-field" data-kwork-dots aria-hidden="true"></canvas>
      <span class="kwork-crosshair kwork-crosshair--tl" aria-hidden="true"></span>
      <span class="kwork-crosshair kwork-crosshair--tr" aria-hidden="true"></span>
      <span class="kwork-crosshair kwork-crosshair--bl" aria-hidden="true"></span>
      <span class="kwork-crosshair kwork-crosshair--br" aria-hidden="true"></span>
      <div class="kwork-closing-content">
        <div class="kwork-closing-emblem" aria-hidden="true">{emblem}</div>
        <h2 id="kwork-closing-title">{title}</h2>
        <p>{desc}</p>
        <div class="kwork-cta-buttons kwork-cta-buttons--center">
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
        emblem = crate::brand_marks::emblem("kwork", 46),
        title = tr(
            en,
            "给你的编程智能体换上一张真正的原生工作台",
            "Your agents deserve better than a bare terminal."
        ),
        desc = tr(
            en,
            "免费下载 KWork v0.1.0，开箱内置 Aster 智能体、六列空间看板、Whisper 离线语音与原生 Office 套件。",
            "Download KWork v0.1.0 free—ships with built-in Aster, Agent Space kanban, offline Whisper dictation, and embedded Office editors."
        ),
        primary_dl = primary_os_download_button(en, prefix, ""),
        all_platforms = tr(en, "查看全部系统安装包", "All platforms & checksums"),
        arrow = company::svg::action_content(""),
        tag = RELEASE_TAG,
        dmg_file = MAC_ARM64_FILE,
        rel_index = RELEASES_INDEX_URL,
    );

    format!(
        r#"<main class="kwork-page" id="top">{hero}{factory}{workbench}{harnesses}{bento}{office}{open_source}{closing_dl}{popover}{guide}</main>"#,
        popover = company::product_popover(en),
        guide = guide_widget(en),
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
        back_lbl = tr(en, "返回 KWork 产品概览", "Back to KWork overview"),
        title = tr(en, "下载 KWork", "Download KWork"),
        lead = tr(
            en,
            "适用于 macOS、Windows 与 Linux 的 Rust + GPUI 原生桌面安装包，以及跨平台 Kar 命令行工具。",
            "Native Rust + GPUI desktop builds for macOS, Windows, and Linux, plus the cross-platform Kar CLI."
        ),
        cur_lbl = tr(en, "最新正式版本", "Latest release"),
        rel_url = RELEASE_URL,
        rel_tag = RELEASE_TAG,
        rel_notes = tr(en, "更新日志与校验值", "Release notes & SHA-256"),
        rel_index = RELEASES_INDEX_URL,
        all_rel = tr(en, "全部历史版本", "All releases"),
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
              <span>macOS 13 Ventura+ · Apple Silicon &amp; Intel</span>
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
        ico_mac = os_svg("macos", 26),
        ico_win = os_svg("windows", 24),
        ico_lin = os_svg("linux", 25),
        ico_dl = icon("download", 16),
        rec_lbl = tr(en, "当前系统", "Your OS"),
        mac_desc = tr(
            en,
            "原生 Metal 硬件加速 DMG 镜像，内含 Kwork.app、Aster 智能体、六列空间看板与离线多语言 Whisper Base 语音引擎。打开镜像后将应用拖入「应用程序」即可。",
            "Native Metal-accelerated disk image bundling Kwork.app, the Aster coding agent, Agent Space kanban, and the offline multilingual Whisper Base engine."
        ),
        mac_url = MAC_ARM64_URL,
        mac_btn = tr(en, "下载 Apple Silicon 版", "Download Apple Silicon"),
        mac_size = MAC_ARM64_SIZE,
        rel_index = RELEASES_INDEX_URL,
        mac_intel = tr(
            en,
            "查看 Intel (x64) 构建与发布资产",
            "Intel (x64) & all macOS assets"
        ),
        mac_tip = tr(
            en,
            "预览版使用本地签名，首次打开如遇拦截可运行：",
            "Preview builds are ad-hoc signed; if Gatekeeper prompts:"
        ),
        unquarantine_btn = copy_cmd_btn(
            en,
            MACOS_UNQUARANTINE_CMD,
            MACOS_UNQUARANTINE_CMD,
            tr(
                en,
                "复制 macOS 解除隔离属性命令",
                "Copy xattr quarantine removal command"
            ),
            "kwork-inline-cmd",
        ),
        win_desc = tr(
            en,
            "基于 GPUI DirectX 后端的原生 Windows 安装程序，支持本机 PowerShell / Git Worktree 会话及 SSH 远端机器接入。",
            "Native GPUI DirectX installer for Windows 10 and 11 with local PowerShell, Git worktrees, and remote SSH agent workspaces."
        ),
        win_url = WIN_X64_URL,
        win_btn = tr(en, "下载 Windows 安装程序", "Download Windows Setup"),
        win_all = tr(
            en,
            "查看全部 Windows 预览构建",
            "All Windows preview assets"
        ),
        win_tip = tr(
            en,
            "首次启动未签名预览版时，在 SmartScreen 点击「更多信息 → 仍要运行」即可。",
            "On unsigned preview builds, choose More info → Run anyway on first launch."
        ),
        lin_desc = tr(
            en,
            "支持 Wayland 与 X11（Vulkan 硬件加速渲染），glibc 2.34+ 发行版可直接运行 AppImage 或使用 Cargo 从源码构建。",
            "Native Wayland and X11 Vulkan rendering for glibc 2.34+ desktops. Run the portable AppImage or compile directly with Cargo."
        ),
        lin_url = LINUX_RELEASE_URL,
        lin_btn = tr(en, "前往获取 Linux 构建", "Get Linux Builds"),
        lin_src = tr(en, "查看 Linux 源码编译说明", "Build from source on Linux"),
        lin_tip = tr(
            en,
            "下载 AppImage 后赋予执行权限即可直接运行：",
            "Make downloaded AppImages executable and launch:"
        ),
        appimage_btn = copy_cmd_btn(
            en,
            LINUX_APPIMAGE_CMD,
            LINUX_APPIMAGE_CMD,
            tr(en, "复制 AppImage 启动命令", "Copy AppImage launch command"),
            "kwork-inline-cmd",
        ),
        ico_term = icon("terminal", 18),
        cli_h = tr(
            en,
            "终端安装 Kar CLI 控制面",
            "Install the Kar CLI via Cargo"
        ),
        cli_p = tr(
            en,
            "与 KWork 桌面端共用本地会话日志，支持 kar chat、kar chat watch 与多智能体任务编排。",
            "Shares local session journals with KWork desktop for headless runs, kar chat watch, and worktree automation."
        ),
        kar_cmd_btn = copy_cmd_btn(
            en,
            KAR_INSTALL_CMD,
            KAR_INSTALL_CMD,
            tr(en, "复制 Kar CLI 安装命令", "Copy Kar CLI install command"),
            "kwork-inline-cmd kwork-inline-cmd--full",
        ),
        ico_shield = icon("shield", 18),
        verify_h = tr(
            en,
            "核对安装包 SHA-256 校验值",
            "Verify Release SHA-256 Checksum"
        ),
        verify_p = tr(
            en,
            "Kwork-0.1.0-macOS-arm64.dmg 官方 SHA-256：",
            "Official SHA-256 for Kwork-0.1.0-macOS-arm64.dmg:"
        ),
        mac_sha = MAC_ARM64_SHA256,
        sha_cmd_btn = copy_cmd_btn(
            en,
            SHA256_CHECK_CMD,
            SHA256_CHECK_CMD,
            tr(
                en,
                "复制 SHA-256 校验命令",
                "Copy SHA-256 verification command"
            ),
            "kwork-inline-cmd kwork-inline-cmd--full",
        ),
    );

    format!(
        r#"<main class="kwork-page kwork-page--download" id="top">{header}{cards}{popover}</main>"#,
        popover = company::product_popover(en),
    )
}
