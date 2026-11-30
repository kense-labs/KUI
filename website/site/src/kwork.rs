//! Bilingual KWork product landing page (`/kwork/`) and all-platforms download page (`/kwork/download/`).

use crate::{company, controls::button, esc};

pub const CSS: &str = include_str!("../kwork/kwork.css");

/// Centralized GitHub Release metadata for `kense-labs/kwork`.
/// Updated statically at build time and dynamically hydrated in `website/client/src/kwork.rs`.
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
        "external" => r#"<path d="M7 17 17 7M7 7h10v10"/>"#,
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
        "直接下载内置 Aster 智能体与 Whisper 离线语音模型的 KWork 桌面安装包",
        "Download KWork desktop with bundled Aster agent and offline Whisper dictation",
    );
    format!(
        r#"<a{id_attr} class="kwork-download-btn interactive" href="{mac_url}" data-kwork-os-primary data-kwork-dl="macos-arm64" data-href-macos="{mac_url}" data-href-windows="{win_url}" data-href-linux="{lin_url}" data-label-macos="{lbl_mac}" data-label-windows="{lbl_win}" data-label-linux="{lbl_lin}" data-meta-macos="{meta_mac}" data-meta-windows="{meta_win}" data-meta-linux="{meta_lin}" data-kense-hint="{hint}">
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

fn guide_widget(en: bool) -> String {
    let prefix = path(en);
    let open = tr(en, "打开 KWork 向导", "Open KWork guide");
    let close = tr(en, "收起 KWork 向导", "Close KWork guide");
    let name = tr(en, "KWork 向导", "KWork guide");
    let items = [
        (
            format!("{prefix}/kwork/download/"),
            "download",
            tr(en, "下载桌面安装包", "Download Desktop App"),
            "macOS · Win",
        ),
        (
            format!("{prefix}/kwork/#live"),
            "terminal",
            tr(en, "在线体验 GPUI 工作台", "Live GPUI Workbench"),
            "WASM",
        ),
        (
            format!("{prefix}/kwork/#harnesses"),
            "layers",
            tr(en, "查看支持的编程智能体", "Supported Agents"),
            "12+ CLI",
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

fn floating_agent_marks() -> String {
    let tiles = [
        ("aster", "Aster", "tl-1"),
        ("claude", "Claude Code", "tl-2"),
        ("codex", "Codex", "bl-1"),
        ("opencode", "OpenCode", "bl-2"),
        ("antigravity", "Antigravity", "tr-1"),
        ("cursor", "Cursor", "tr-2"),
        ("deepseek", "DeepSeek", "br-1"),
        ("kimi", "Kimi", "br-2"),
    ];
    let mut out = String::from(r#"<div class="kwork-float-field" aria-hidden="true">"#);
    for (idx, (id, label, pos)) in tiles.into_iter().enumerate() {
        out.push_str(&format!(
            r#"<div class="kwork-float-mark kwork-float-mark--{pos}" style="--float-delay:{}ms" title="{label}">{}</div>"#,
            idx * 340,
            agent_svg(id, 22),
        ));
    }
    out.push_str("</div>");
    out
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
    <div class="kwork-grid-mask"></div>
    <div class="kwork-light-field">
      <img src="/assets/cover-refraction.webp" alt="" width="1200" height="640" draggable="false">
      <canvas data-kwork-ribbon width="600" height="320" hidden></canvas>
    </div>
  </div>
  {floats}
  <div class="kense-shell kwork-hero-inner">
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
      <span>{h1_line1}</span>
      <span class="kwork-hero-accent">{h1_line2}</span>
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
        h1_line1 = tr(en, "面向编程智能体的", "The native desktop"),
        h1_line2 = tr(en, "原生桌面工作台", "for coding agents."),
        lead = tr(
            en,
            "用 Rust、GPUI 与 KUI 原生构建，无 Electron 内存负担。直接复用本机 Claude Code、Codex、Antigravity 与 OpenCode 订阅，把多智能体空间看板、同屏 Git Diff 审查、离线 Whisper 语音听写与原生 Office 套件装进同一个轻量窗口。",
            "Built natively in Rust with GPUI and KUI—zero Electron bloat. Bring your existing Claude Code, Codex, Antigravity, and OpenCode subscriptions together with Agent Space kanban, side-by-side Git diffs, offline Whisper dictation, and embedded Office docs."
        ),
        primary_dl = primary_os_download_button(en, prefix, r#" id="kwork-hero-download""#),
        all_dl_text = tr(en, "全部平台与 CLI", "All platforms & CLI"),
        all_dl_hint = tr(
            en,
            "查看 macOS、Windows、Linux 安装包与源码构建指南",
            "View macOS, Windows, Linux installers and CLI setup"
        ),
        arrow_act = icon("arrow", 16),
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
            "直接下载 macOS Apple Silicon (.dmg) 安装镜像",
            "Direct download for macOS Apple Silicon (.dmg)"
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
            "查看当前发布构建的 SHA-256 摘要校验文件",
            "Inspect SHA256SUMS.txt for release verification"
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

    let workbench = format!(
        r##"<section class="kwork-section kwork-section--tight" id="live" aria-labelledby="kwork-live-title">
  <div class="kense-shell">
    <div class="kwork-live-card kense-reveal" data-kwork-live-stage>
      <div class="kwork-live-chrome">
        <div class="kwork-window-dots" aria-hidden="true"><i></i><i></i><i></i></div>
        <div class="kwork-live-title-group">
          <span class="kwork-live-kicker" id="kwork-live-title">{live_title}</span>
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
      <div class="kwork-live-pillars">
        <div class="kwork-pillar">
          <strong>{p1_h}</strong>
          <p>{p1_p}</p>
        </div>
        <div class="kwork-pillar">
          <strong>{p2_h}</strong>
          <p>{p2_p}</p>
        </div>
        <div class="kwork-pillar">
          <strong>{p3_h}</strong>
          <p>{p3_p}</p>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        live_title = tr(
            en,
            "真实 GPUI 桌面工作台 · 可直接在窗口内点击交互",
            "Live Rust + GPUI Workbench · Click directly inside the window"
        ),
        live_sub = tr(
            en,
            "同一套 KUI + GPUI 源码编译为原生桌面端与浏览器 WebAssembly",
            "Compiled from the exact same KUI + GPUI Rust source as the native desktop app"
        ),
        live_badge = tr(en, "120fps GPUI 实时渲染", "Live GPUI WebAssembly"),
        gpui_aria = tr(
            en,
            "KWork 实时 GPUI 工作台演示",
            "KWork live GPUI workbench demo"
        ),
        p1_h = tr(
            en,
            "零 Electron，瞬时冷启动",
            "Zero Electron, instant cold start"
        ),
        p1_p = tr(
            en,
            "纯 Rust + GPUI 硬件加速渲染，多工作区常驻仅占极低内存，面板拖拽分屏丝滑跟手。",
            "Hardware-accelerated Rust + GPUI rendering keeps memory tiny across dozens of open project threads."
        ),
        p2_h = tr(
            en,
            "开箱内置 Aster 与 Whisper",
            "Bundled Aster & offline Whisper"
        ),
        p2_p = tr(
            en,
            "安装包内含主力智能体 Aster 与多语言 Whisper Base 量化语音模型，装好打开就能写代码与语音输入。",
            "Ships with the built-in Aster coding agent and a quantized multilingual Whisper Base speech model."
        ),
        p3_h = tr(en, "与 Kense 全栈无缝衔接", "Connected to the Kense stack"),
        p3_p = tr(
            en,
            "既可直连公有云模型 API，也可一键指向自建 KStack /v1 算力池或在 KBox 沙箱中安全执行。",
            "Connects cleanly to cloud APIs, self-hosted KStack /v1 GPU clusters, and isolated KSandbox boundaries."
        ),
    );

    let agents = [
        (
            "aster",
            "Aster",
            tr(en, "内置主力智能体", "Built-in default"),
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
            r#"<article class="kwork-agent-card">
  <div class="kwork-agent-top">
    <span class="kwork-agent-mark">{mark}</span>
    <span class="kwork-agent-role">{role}</span>
  </div>
  <h3>{name}</h3>
  <code class="kwork-agent-cmd">{cmd}</code>
</article>"#,
            mark = agent_svg(id, 24),
        ));
    }

    let harnesses = format!(
        r##"<section class="kwork-section" id="harnesses" aria-labelledby="kwork-harnesses-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-section-head kense-reveal">
      <p class="kwork-eyebrow">01 / MULTI-AGENT HARNESS</p>
      <h2 id="kwork-harnesses-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kwork-agent-grid kense-reveal">{agent_cards}</div>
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
            "自带现有订阅，一个窗口统一调度主力编程智能体",
            "Bring your own subscription. Run every major coding agent in one place."
        ),
        desc = tr(
            en,
            "不转售 API Key，不设额外额度墙。KWork 底层由 Kar 控制面驱动，直接复用你本机已登录的智能体 CLI 或私有 /v1 端点，支持多工作区并发运行。",
            "No resold API keys and no artificial markups. Powered by the Kar control plane, KWork reuses your existing local CLI logins and /v1 endpoints across every workspace."
        ),
        pr1_h = tr(
            en,
            "零中间抽成，直连原厂订阅",
            "Zero key resale or quota caps"
        ),
        pr1_p = tr(
            en,
            "已经开通了 Claude Pro/Max、ChatGPT Plus/Pro 或企业私有 KStack 网关？登录一次即可直接在 KWork 会话中调用。",
            "Already paying for Claude Pro/Max, ChatGPT Plus/Pro, or running a self-hosted KStack gateway? Use it directly with zero middleman fees."
        ),
        pr2_h = tr(
            en,
            "发送前预查模型额度窗口",
            "Upfront rate-limit & quota checks"
        ),
        pr2_p = tr(
            en,
            "自动查询账号 5 小时与 7 天滑动窗口余量（AccountUsage），在长任务跑到一半撞上限流前提前提醒切换。",
            "Inspects 5-hour and 7-day rolling quota windows before dispatching heavy turns so long tasks never stall mid-flight."
        ),
        pr3_h = tr(
            en,
            "/goal 持久执行与中途接力",
            "/goal autonomy & mid-thread handoff"
        ),
        pr3_p = tr(
            en,
            "支持先用 /plan 只读规划再一键执行、用 /goal 持续跑通编译与测试闭环，或在同一对话中途无缝切换模型继续推进。",
            "Draft a read-only /plan before touching files, run /goal loops until tests pass, or switch models mid-thread without losing context."
        ),
    );

    let workflow = format!(
        r##"<section class="kwork-section" id="workflow" aria-labelledby="kwork-workflow-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-split kense-reveal">
      <div class="kwork-diff-card" aria-label="{diff_aria}">
        <div class="kwork-diff-header">
          <div class="kwork-diff-branch">
            {ico_git}
            <strong>feat/reading-ceil</strong>
            <span>worktree · clean</span>
          </div>
          <div class="kwork-diff-stats">
            <span class="add">+13</span>
            <span class="del">-1</span>
            <span class="kwork-diff-draft">{draft_lbl}</span>
          </div>
        </div>
        <div class="kwork-diff-plan-bar">
          <span class="kwork-plan-tag">/plan</span>
          <span class="kwork-plan-text">{plan_summary}</span>
          <span class="kwork-plan-cta">{plan_btn}</span>
        </div>
        <div class="kwork-diff-file">
          <span>src/reading_time.rs</span>
          <small>1 hunk · cargo test passed</small>
        </div>
        <pre class="kwork-diff-code"><code><span class="ln"> 4</span>  pub fn minutes(words: usize) -&gt; usize &#123;
<span class="del-line"><span class="ln"> 5</span>-     words / WORDS_PER_MINUTE</span>
<span class="add-line"><span class="ln"> 5</span>+     words.div_ceil(WORDS_PER_MINUTE).max(1)</span>
<span class="ln"> 6</span>  &#125;
<span class="add-line"><span class="ln"> 8</span>+ #[test]</span>
<span class="add-line"><span class="ln"> 9</span>+ fn counts_partial_minutes() &#123;</span>
<span class="add-line"><span class="ln">10</span>+     assert_eq!(minutes(0), 1);</span>
<span class="add-line"><span class="ln">11</span>+     assert_eq!(minutes(221), 2);</span>
<span class="add-line"><span class="ln">12</span>+ &#125;</span></code></pre>
      </div>
      <div class="kwork-split-copy">
        <p class="kwork-eyebrow">02 / GIT DIFF &amp; WORKTREES</p>
        <h2 id="kwork-workflow-title">{wf_title}</h2>
        <p class="kwork-split-lead">{wf_lead}</p>
        <ul class="kwork-feature-list">
          <li><strong>{b1_h}</strong><span>{b1_p}</span></li>
          <li><strong>{b2_h}</strong><span>{b2_p}</span></li>
          <li><strong>{b3_h}</strong><span>{b3_p}</span></li>
          <li><strong>{b4_h}</strong><span>{b4_p}</span></li>
        </ul>
      </div>
    </div>
  </div>
</section>"##,
        diff_aria = tr(
            en,
            "同屏 Git Diff 与计划审阅示例",
            "Side-by-side Git diff and plan review card"
        ),
        ico_git = icon("git", 15),
        draft_lbl = tr(en, "起草审查", "Draft review"),
        plan_summary = tr(
            en,
            "只读勘察已完成：向上取整阅读时长并补充边界测试",
            "Read-only plan verified: ceil reading minutes + add unit tests"
        ),
        plan_btn = tr(en, "实施计划", "Implement plan"),
        wf_title = tr(
            en,
            "对话旁同屏审代码，Worktree 隔离分支互不打扰",
            "Review diffs beside the conversation. Isolate risky turns in Git worktrees."
        ),
        wf_lead = tr(
            en,
            "不用在终端、编辑器与浏览器之间来回切窗口。点击智能体回复中的任意改动文件名，右侧立即展开逐行 Diff 与测试状态。",
            "Stop alt-tabbing to piece together what an agent changed. Click any modified path in a turn to inspect unified diffs, approve sensitive commands, or request targeted edits."
        ),
        b1_h = tr(
            en,
            "先 /plan 只读规划，确认后再动手：",
            "Plan read-only, implement in one click:"
        ),
        b1_p = tr(
            en,
            "在只读沙箱中勘察代码库并输出结构化方案，点击「实施计划」再正式写入文件。",
            "Explore the codebase safely in /plan mode, then click Implement plan when ready."
        ),
        b2_h = tr(
            en,
            "一键分叉独立 Git Worktree：",
            "One-click Git worktree forks:"
        ),
        b2_p = tr(
            en,
            "多方案并行尝试时各自拥有独立工作树目录，主分支始终保持干净。",
            "Fork any conversation turn into a linked Git worktree so parallel experiments never collide."
        ),
        b3_h = tr(en, "行级批注与「起草审查」：", "Line-level Draft review:"),
        b3_p = tr(
            en,
            "点选变更行即可自动组装结构化审查提示词塞回输入框，指哪改哪。",
            "Turn diff hunks into a structured review prompt in the composer without copy-pasting file paths."
        ),
        b4_h = tr(en, "敏感工具单次授权确认：", "Single-use tool approvals:"),
        b4_p = tr(
            en,
            "涉及越界写入、外网请求或破坏性命令时即时弹窗确认，权责清晰。",
            "Destructive commands and external network calls pause for explicit single-use confirmation."
        ),
    );

    let office = format!(
        r##"<section class="kwork-section" id="office" aria-labelledby="kwork-office-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-section-head kense-reveal">
      <p class="kwork-eyebrow">03 / NATIVE OFFICE &amp; OFFLINE VOICE</p>
      <h2 id="kwork-office-title">{title}</h2>
      <p>{desc}</p>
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
            <strong>{sl_h}</strong>
            <p>{sl_p}</p>
          </div>
        </div>
      </div>
    </div>
    <div class="kwork-companion-grid kense-reveal">
      <article class="kwork-companion-card">
        <div class="kwork-companion-icon">{ico_mic}</div>
        <h3>{v_h}</h3>
        <p>{v_p}</p>
      </article>
      <article class="kwork-companion-card">
        <div class="kwork-companion-icon">{ico_term}</div>
        <h3>{t_h}</h3>
        <p>{t_p}</p>
      </article>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "不止于代码：原生内嵌表格、文档、幻灯片与离线语音听写",
            "More than code: native spreadsheets, docs, slides, and offline voice."
        ),
        desc = tr(
            en,
            "写技术方案、算成本报表、改汇报幻灯片无需切出工作台。KWork 内嵌纯 Rust 原生办公套件 Kantor 与 Office MCP，让智能体与你在同一份 .xlsx / .docx / .pptx 上实时协同。",
            "Inspect spreadsheets, specs, and slide decks right beside your code. KWork embeds the native Rust Kantor Office suite and Office MCP so agents read and update real .xlsx, .docx, and .pptx files losslessly."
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
        ico_mic = icon("mic", 18),
        v_h = tr(
            en,
            "内置多语言 Whisper 离线语音听写",
            "100% Offline Whisper Voice Dictation"
        ),
        v_p = tr(
            en,
            "安装包自带 Rust CPU 推理引擎与量化版 Whisper Base 模型（whisper-base-Q8_0）。点击输入框麦克风即可离线中英混说、自动识别语种，录音数据从不离开本机。",
            "Bundles a pure-Rust CPU speech engine and quantized multilingual Whisper Base model inside the app. Click the mic to dictate offline in English or Mandarin with zero cloud uploads."
        ),
        ico_term = icon("terminal", 18),
        t_h = tr(
            en,
            "智能体空间（Agent Space）与 kar CLI 协同",
            "Agent Space Kanban & Live kar CLI Sync"
        ),
        t_p = tr(
            en,
            "内置 KUI 六列任务看板、团队规范沉淀、扫码移动端协同与群机器人 Webhook；同时与终端 kar chat watch / resume 实时共享本地会话日志。",
            "Includes a native KUI 6-column Agent Space kanban, team workflows, QR mobile pairing, and webhook bots—while sharing local session journals live with kar chat watch."
        ),
    );

    let open_source = format!(
        r##"<section class="kwork-section" id="open-source" aria-labelledby="kwork-oss-title" data-guide-anchor>
  <div class="kense-shell">
    <div class="kwork-oss-grid kense-reveal">
      <div class="kwork-oss-copy">
        <p class="kwork-eyebrow">04 / OPEN SOURCE · RUST + GPUI</p>
        <h2 id="kwork-oss-title">{title}</h2>
        <p>{desc}</p>
        <div class="kwork-oss-links">
          <a class="kense-pill kense-pill--outline" href="https://github.com/kense-labs/kwork" target="_blank" rel="noreferrer">{gh_kwork}</a>
          <a class="kense-pill kense-pill--ghost" href="https://github.com/kense-labs/Kar" target="_blank" rel="noreferrer">{gh_kar}</a>
        </div>
      </div>
      <div class="kwork-terminal-card">
        <div class="kwork-terminal-head">
          <div class="kwork-window-dots" aria-hidden="true"><i></i><i></i><i></i></div>
          <span>zsh — kense-labs/kwork</span>
          {copy_build}
        </div>
        <pre class="kwork-terminal-body"><code><span class="prompt">$</span> git clone https://github.com/kense-labs/kwork.git
<span class="prompt">$</span> cd kwork
<span class="prompt">$</span> cargo run --locked -p kar_desktop -- --workspace .

<span class="comment"># {term_comment}</span>
<span class="prompt">$</span> cargo install --locked --git https://github.com/kense-labs/Kar.git --bin kar</code></pre>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "代码完全公开，想改哪里直接 Fork",
            "Open source in Rust. Inspect it, extend it, or fork it."
        ),
        desc = tr(
            en,
            "KWork 桌面端（kense-labs/kwork）与底层多智能体控制面 Kar（kense-labs/Kar）均在 GitHub 开源，界面控件与 KUI 组件库同源。你可以直接下载打包好的客户端，也可以随时从源码编译自己的定制工作台。",
            "Both the KWork desktop workbench (kense-labs/kwork) and the Kar multi-agent runtime (kense-labs/Kar) are open source on GitHub, built on KUI. Run an official release binary or compile from Cargo in minutes."
        ),
        gh_kwork = company::svg::action_content(tr(en, "浏览 kwork 仓库", "kense-labs/kwork")),
        gh_kar = tr(en, "Kar 运行时仓库 ↗", "Kar runtime repo ↗"),
        copy_build = button(
            &format!(
                r#"class="kwork-terminal-copy" data-copy="{}" data-kind="command" data-spring-copy data-kense-hint="{}" aria-label="{}""#,
                esc(KWORK_SOURCE_CMD),
                esc(tr(
                    en,
                    "复制源码克隆与运行命令",
                    "Copy clone & cargo run commands"
                )),
                esc(tr(en, "复制构建命令", "Copy build commands")),
            ),
            &format!(
                "{}<span>{}</span>",
                copy_mark("copy"),
                tr(en, "复制", "Copy")
            ),
        ),
        term_comment = tr(
            en,
            "或者只安装轻量的 kar 命令行控制面",
            "Or install the standalone kar CLI control plane"
        ),
    );

    let closing_dl = format!(
        r##"<section class="kwork-section kwork-closing" id="download" aria-labelledby="kwork-closing-title">
  <div class="kense-shell">
    <div class="kwork-closing-card kense-reveal">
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
</section>"##,
        emblem = crate::brand_marks::emblem("kwork", 44),
        title = tr(
            en,
            "给你的编程智能体换上一张真正的原生工作台",
            "Your agents deserve better than a bare terminal."
        ),
        desc = tr(
            en,
            "免费下载 KWork v0.1.0，开箱自带 Aster 智能体、智能体空间看板、Whisper 离线语音与原生 Office 套件。",
            "Download KWork v0.1.0 free—ships with built-in Aster, Agent Space kanban, offline Whisper dictation, and embedded Office editors."
        ),
        primary_dl = primary_os_download_button(en, prefix, ""),
        all_platforms = tr(en, "查看全部系统安装包", "All platforms & checksums"),
        arrow = icon("arrow", 16),
        tag = RELEASE_TAG,
        dmg_file = MAC_ARM64_FILE,
        rel_index = RELEASES_INDEX_URL,
    );

    format!(
        r#"<main class="kwork-page" id="top">{hero}{workbench}{harnesses}{workflow}{office}{open_source}{closing_dl}{popover}{guide}</main>"#,
        popover = company::product_popover(en),
        guide = guide_widget(en),
    )
}

/// Renders the dedicated all-platforms download page (`/kwork/download/` and `/en/kwork/download/`).
pub fn download_page(en: bool) -> String {
    let prefix = path(en);

    let header = format!(
        r##"<section class="kwork-dl-hero" aria-labelledby="kwork-dl-title">
  <div class="kense-shell">
    <a class="kwork-back-link" href="{prefix}/kwork/">{ico_back}<span>{back_lbl}</span></a>
    <div class="kwork-dl-head">
      <div>
        <h1 id="kwork-dl-title">{title}</h1>
        <p class="kwork-dl-lead">{lead}</p>
      </div>
      <div class="kwork-dl-release-box">
        <span class="kwork-dl-release-label">{cur_lbl}</span>
        <a class="kwork-dl-release-tag" href="{rel_url}" target="_blank" rel="noreferrer" data-kwork-dl="release">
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
    <div class="kwork-dl-grid">
      <article class="kwork-os-card" id="macos" data-kwork-os-card="macos">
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
      </article>

      <article class="kwork-os-card" id="windows" data-kwork-os-card="windows">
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
      </article>

      <article class="kwork-os-card" id="linux" data-kwork-os-card="linux">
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
            "原生 Metal 硬件加速 DMG 镜像，内含 Kwork.app、Aster 智能体与离线多语言 Whisper Base 语音引擎。打开镜像后将应用拖入「应用程序」即可。",
            "Native Metal-accelerated disk image bundling Kwork.app, the Aster coding agent, and the offline multilingual Whisper Base engine. Drag to Applications to install."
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
