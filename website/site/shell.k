// Bilingual Kense, KUI, and KGame site navigation and appearance controls.
// Kense main site (https://kense-labs.github.io/) keeps only the landing page and
// navigation to each product's own site; KUI and its docs live at https://kense-labs.github.io/KUI/.

namespace kui_site;

import std;
import kui_catalog.catalog;
import .util;
import .controls;
import .brand_marks;

enum SiteKind {
    Company,
    Kui,
    Kgame,
    Store,
}

struct PalettePreset {
    id: const u8[:],
    en: const u8[:],
    zh: const u8[:],
    light: u32,
    dark: u32,
}

fn palette_presets() -> PalettePreset[6] {
    [
        PalettePreset { id: "neutral", en: "Neutral", zh: "中性", light: 0x000000, dark: 0xffffff },
        PalettePreset { id: "blue", en: "Blue", zh: "蓝色", light: 0x245bc4, dark: 0x8bb4ff },
        PalettePreset { id: "violet", en: "Violet", zh: "紫色", light: 0x7142b6, dark: 0xbc9cff },
        PalettePreset { id: "teal", en: "Teal", zh: "青色", light: 0x08776d, dark: 0x68d4c4 },
        PalettePreset { id: "rose", en: "Rose", zh: "玫瑰色", light: 0xb93c67, dark: 0xff94b3 },
        PalettePreset { id: "amber", en: "Amber", zh: "琥珀色", light: 0x955a08, dark: 0xf4be69 },
    ]
}

fn shell_path(en: bool) -> const u8[:] {
    if en { "/en" } else { "" }
}

fn kui_site_base() -> const u8[:] {
    "/KUI"
}

fn kui_lang_prefix(en: bool) -> const u8[:] {
    if en { "/KUI/en" } else { "/KUI" }
}

fn kui_abs_prefix(en: bool) -> const u8[:] {
    if en { "https://kense-labs.github.io/KUI/en" } else { "https://kense-labs.github.io/KUI" }
}

fn site_base_for(kind: SiteKind) -> const u8[:] {
    if kind == SiteKind.Kui { return kui_site_base(); }
    ""
}

fn shell_icon(name: const u8[:], size: i64) -> u8[>..] {
    var p: const u8[:] = "<path d=\"m6 9 6 6 6-6\"/>";
    if name == "sun" {
        p = "<circle cx=\"12\" cy=\"12\" r=\"4\"/><path d=\"M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41\"/>";
    } else if name == "moon" {
        p = "<path d=\"M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401\"/>";
    } else if name == "palette" {
        p = "<path d=\"M12 3a9 9 0 1 0 0 18h.9a2.2 2.2 0 0 0 1.6-3.7 1.55 1.55 0 0 1 1.1-2.65h1.5A4 4 0 0 0 21 10.55C20.65 6.25 16.65 3 12 3Z\"/><g fill=\"currentColor\" stroke=\"none\"><circle cx=\"7.6\" cy=\"11\" r=\"1.2\"/><circle cx=\"10.7\" cy=\"7.8\" r=\"1.2\"/><circle cx=\"15.1\" cy=\"8.2\" r=\"1.2\"/></g>";
    } else if name == "check" {
        p = "<path d=\"M5 12.5 9.5 17 19 7.5\"/>";
    } else if name == "back" {
        p = "<path d=\"M5 12h14M13 5l7 7-7 7\"/>";
    } else if name == "up" {
        p = "<path d=\"M12 19V5M5 12l7-7 7 7\"/>";
    } else if name == "download" {
        p = "<path d=\"M12 3v12m0 0-4.5-4.5M12 15l4.5-4.5M4 19h16\"/>";
    } else if name == "github" {
        p = "<path d=\"M15 22v-4a4.8 4.8 0 0 0-1-3.2c3.2-.4 6.5-1.6 6.5-7a5.4 5.4 0 0 0-1.5-3.8 5 5 0 0 0-.1-3.8s-1.2-.4-4 1.5a13.4 13.4 0 0 0-7 0C4.3-.2 3.1.2 3.1.2a5 5 0 0 0-.1 3.8A5.4 5.4 0 0 0 1.5 8c0 5.4 3.3 6.6 6.5 7a4.8 4.8 0 0 0-1 3.2v4\"/><path d=\"M9 18c-4.5 1.5-4.5-2.1-6-2.5\"/>";
    }
    str(
        "<svg width=\"", size, "\" height=\"", size,
        "\" aria-hidden=\"true\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.75\" stroke-linecap=\"round\" stroke-linejoin=\"round\">",
        p, "</svg>"
    )
}

fn shell_mark(site_base: const u8[:]) -> u8[>..] {
    str(
        "<span class=\"logo-swap mark\" aria-hidden=\"true\"><img class=\"light\" src=\"",
        site_base, "/assets/mark-light.png\" width=\"22\" height=\"22\" alt=\"\"><img class=\"dark\" src=\"",
        site_base, "/assets/mark-dark.png\" width=\"22\" height=\"22\" alt=\"\"></span>"
    )
}

fn custom_editor(en: bool) -> u8[>..] {
    let custom = tr(en, "Custom color", "自定义颜色");
    let field = tr(en, "Color field", "颜色面板");
    let sat = tr(en, "Saturation", "饱和度");
    let val = tr(en, "Brightness", "亮度");
    let hue = tr(en, "Hue", "色相");
    let help = tr(
        en,
        "Left and Right adjust saturation. Up and Down adjust brightness. Hold Shift for steps of 10%.",
        "左右键调整饱和度，上下键调整亮度。按住 Shift 每次调整 10%。"
    );
    let back = ctrl_button(
        str("class=\"back\" data-custom-back aria-label=\"", tr(en, "Back to colors", "返回主题色"), "\""),
        shell_icon("back", 16)
    );
    let hex = ctrl_text("id=\"custom-accent-hex\" data-hex-input autocomplete=\"off\" autocapitalize=\"off\" spellcheck=\"false\" aria-describedby=\"custom-accent-error\" placeholder=\"#3366CC\"");
    let err = tr(en, "Enter 3 or 6 hexadecimal digits.", "请输入 3 或 6 位十六进制色值。");
    let cancel = ctrl_button("class=\"cancel\" data-custom-cancel", tr(en, "Cancel", "取消"));
    let apply = ctrl_button("class=\"apply\" data-custom-apply", tr(en, "Apply", "应用"));

    var out: u8[>..] = [];
    out.append("<div class=\"editor\" data-custom-accent-editor id=\"site-custom-accent\" role=\"dialog\" aria-labelledby=\"custom-accent-heading\" hidden>\n");
    out.append(str("<div class=\"heading\">", back, "<span id=\"custom-accent-heading\">", custom, "</span></div>\n"));
    out.append(str("<div class=\"sv\" data-sv-surface role=\"group\" aria-label=\"", field, "\"><span class=\"marker\" aria-hidden=\"true\"></span>\n"));
    out.append(str("<input type=\"range\" class=\"sr-only\" data-saturation aria-label=\"", sat, "\" aria-describedby=\"custom-sv-help\" min=\"0\" max=\"100\">\n"));
    out.append(str("<input type=\"range\" class=\"sr-only\" data-brightness aria-label=\"", val, "\" aria-describedby=\"custom-sv-help\" min=\"0\" max=\"100\"></div>\n"));
    out.append(str("<span class=\"sr-only\" id=\"custom-sv-help\">", help, "</span>\n"));
    out.append(str("<div class=\"values\" aria-hidden=\"true\"><span>", sat, " <span data-saturation-text></span></span><span>", val, " <span data-brightness-text></span></span></div>\n"));
    out.append(str("<label class=\"hue-label\" for=\"custom-accent-hue\">", hue, " <span data-hue-text></span></label>\n"));
    out.append("<input class=\"hue\" type=\"range\" id=\"custom-accent-hue\" data-hue min=\"0\" max=\"360\" step=\"1\">\n");
    out.append("<label class=\"hex-label\" for=\"custom-accent-hex\">HEX</label>\n");
    out.append(str("<div class=\"hex-row\"><span class=\"sample\" aria-hidden=\"true\"></span>", hex, "</div>\n"));
    out.append(str("<span class=\"error\" id=\"custom-accent-error\" role=\"status\" data-hex-error hidden>", err, "</span>\n"));
    out.append(str("<div class=\"commands\">", cancel, apply, "</div></div>"));
    out
}

fn shell_toolbar(en: bool, site_base: const u8[:]) -> u8[>..] {
    let theme_label = tr(en, "Toggle theme", "切换主题");
    let accent = tr(en, "Accent color", "主题色");
    let lang = tr(en, "Language", "语言");
    let check = str("<span class=\"check\" aria-hidden=\"true\">", shell_icon("check", 14), "</span>");

    var options: u8[>..] = [];
    let presets = palette_presets();
    for i in 0..presets.len {
        let p = presets[i];
        let checked = if p.id == "neutral" { "true" } else { "false" };
        let attrs = str("class=\"accent-option\" data-accent-value=\"", p.id, "\" role=\"menuitemradio\" tabindex=\"-1\" aria-checked=\"", checked, "\"");
        let body = str("<span class=\"swatch\" style=\"--swatch:var(--swatch-", p.id, ")\" aria-hidden=\"true\"></span><span>", tr(en, p.en, p.zh), "</span>", check);
        options.append(ctrl_button(attrs, body));
    }
    options.append("<div class=\"accent-divider\" role=\"separator\"></div>");
    options.append(ctrl_button(
        "class=\"accent-option custom-option\" data-accent-value=\"custom\" role=\"menuitemradio\" aria-checked=\"false\" aria-controls=\"site-custom-accent\" aria-haspopup=\"dialog\" tabindex=\"-1\"",
        str("<span class=\"swatch\" data-custom-swatch aria-hidden=\"true\"></span><span>", tr(en, "Custom color", "自定义颜色"), "</span><span class=\"custom-end\" aria-hidden=\"true\">", check, "<span class=\"forward\">", shell_icon("chevron", 13), "</span></span>")
    ));

    let theme_btn = ctrl_button(
        str("class=\"chip\" data-theme-toggle aria-label=\"", theme_label, "\" title=\"", theme_label, "\""),
        str("<span class=\"sun\">", shell_icon("sun", 15), "</span><span class=\"moon\">", shell_icon("moon", 15), "</span>")
    );
    let trigger = ctrl_button(
        str("class=\"chip accent-trigger\" data-accent-trigger aria-label=\"", accent, "\" title=\"", accent, "\" aria-haspopup=\"menu\" aria-expanded=\"false\" aria-controls=\"site-accent-menu\""),
        shell_icon("palette", 17)
    );
    let lang_trigger = ctrl_button(
        str("class=\"lang-trigger\" data-lang-trigger aria-haspopup=\"menu\" aria-controls=\"site-lang-menu\" aria-expanded=\"false\" aria-label=\"", lang, "\" title=\"", lang, "\""),
        str("<span data-lang-label>", tr(en, "English", "中文"), "</span><span class=\"lang-short\" aria-hidden=\"true\">", tr(en, "EN", "中"), "</span><span class=\"chev\" aria-hidden=\"true\"></span>")
    );
    let zh_checked = if !en { "true" } else { "false" };
    let en_checked = if en { "true" } else { "false" };
    let zh_href = str(site_base, "/");
    let en_href = str(site_base, "/en/");

    var out: u8[>..] = [];
    out.append(str("<div class=\"controls\">", theme_btn, "<div class=\"accent-picker\" data-accent-picker>", trigger, "\n"));
    out.append(str("<div class=\"accent-menu\" id=\"site-accent-menu\" data-accent-menu role=\"menu\" aria-label=\"", accent, "\" inert><div class=\"accent-title\" aria-hidden=\"true\">", accent, "</div>", options, "</div>\n"));
    out.append(str(custom_editor(en), "</div><div class=\"lang\" data-lang>", lang_trigger, "\n"));
    out.append(str("<ul class=\"lang-menu\" data-lang-menu id=\"site-lang-menu\" role=\"menu\" aria-label=\"", lang, "\" hidden><li role=\"none\"><a class=\"lang-option\" href=\"", zh_href, "\" data-locale=\"zh\" hreflang=\"zh-CN\" role=\"menuitemradio\" aria-checked=\"", zh_checked, "\" tabindex=\"-1\">中文</a></li><li role=\"none\"><a class=\"lang-option\" href=\"", en_href, "\" data-locale=\"en\" hreflang=\"en\" role=\"menuitemradio\" aria-checked=\"", en_checked, "\" tabindex=\"-1\">English</a></li></ul>\n"));
    out.append("</div></div>");
    out
}

fn company_mega_menus(en: bool, kind: SiteKind) -> u8[>..] {
    let prefix = shell_path(en);
    let kense_home = if kind == SiteKind.Kui {
        if en { "https://kense-labs.github.io/en" } else { "https://kense-labs.github.io" }
    } else {
        prefix
    };
    let kui_home = if kind == SiteKind.Kui { kui_lang_prefix(en) } else { kui_abs_prefix(en) };
    let count = kui_catalog::item_count() - 1;
    let kui_desc = if en {
        str(count, " GPU-native controls & KGPUI v1.1.2 shared across desktop and web")
    } else {
        str(count, " 个桌面 GPU 与浏览器共享源码的 UI 组件及 KGPUI 引擎")
    };
    let comp_label = if en {
        str("Component gallery (", count, ")")
    } else {
        str("实时组件画廊（", count, " 个）")
    };
    let kfik_site = if en { "https://kense-labs.github.io/kfik/" } else { "https://kense-labs.github.io/kfik/README.zh-CN.html" };
    let kstack_site = if en { "https://kense-labs.github.io/kstack-docs/" } else { "https://kense-labs.github.io/kstack-docs/README.zh-CN.html" };
    let kstack_docs = if en { "https://kense-labs.github.io/kstack-docs/docs/index.html" } else { "https://kense-labs.github.io/kstack-docs/docs/zh/index.html" };
    let k3s_site = if en { "https://kense-labs.github.io/k3s/" } else { "https://kense-labs.github.io/k3s/README.zh-CN.html" };
    let klang_site = if en { "https://kense-labs.github.io/klang/" } else { "https://kense-labs.github.io/klang/README.zh-CN.html" };
    let klang_tutorial = if en { "https://kense-labs.github.io/klang/docs/tutorial.html" } else { "https://kense-labs.github.io/klang/docs/zh/tutorial.html" };
    let kact_site = if en { "https://kense-labs.github.io/kact/en/" } else { "https://kense-labs.github.io/kact/" };
    let kboot_site = if en { "https://kense-labs.github.io/kboot/" } else { "https://kense-labs.github.io/kboot/README.zh-CN.html" };
    let ktrade_site = if en { "https://kense-labs.github.io/ktrade/?lang=en" } else { "https://kense-labs.github.io/ktrade/" };

    var out: u8[>..] = [];
    out.append(str("<div class=\"kense-mega-panel\" id=\"kense-mega-products\" data-kense-mega=\"products\" role=\"region\" aria-label=\"", tr(en, "Kense products", "Kense 核心产品"), "\" inert aria-hidden=\"true\">\n"));
    out.append("  <div class=\"kense-mega-grid\">\n");

    // Col 1: Applications
    out.append("    <div class=\"kense-mega-col\" data-mega-col><div class=\"kense-mega-highlight\" aria-hidden=\"true\"></div><div class=\"kense-mega-list\">");
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"https://github.com/kense-labs/kstudio\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry>", brand_mega_logo("kstudio"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KStudio</span><span class=\"kense-mega-desc\">", tr(en, "Unified AI engineering platform combining multi-agent workflows & native IDE", "AI 工程一体化研发平台，融合多智能体编排、原生 IDE 与 OpenVSX"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kstudio/releases\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "Releases & downloads ↗", "发行版与下载 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"https://github.com/kense-labs/kchat\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry>", brand_mega_logo("kchat"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KChat</span><span class=\"kense-mega-desc\">", tr(en, "Native GPU instant messaging client & 4-service DDD platform with binary WS", "原生 GPU 即时通讯桌面客户端与四服务平台，支持二进制 WS、群聊卡片与插件"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kchat/releases\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "Releases & downloads ↗", "发行版与下载 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", kense_home, "/store/\" data-mega-entry>", brand_mega_logo("kstore"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KStore</span><span class=\"kense-mega-desc\">", tr(en, "Curated desktop & agent app store with live try-out and sandboxed verification", "桌面与智能体应用商店，打开即试、离线沙箱与安全校验"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kstore\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "Submit an app on GitHub ↗", "前往 GitHub 提交应用 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", ktrade_site, "\" data-mega-entry>", brand_mega_logo("ktrade"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KTrade</span><span class=\"kense-mega-desc\">", tr(en, "Native GPU financial charting terminal with 78 indicators, Pine scripts & live feeds", "原生 GPU 金融图表终端，78 项指标、79 种画线与 Pine 回测"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/ktrade\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KTrade GitHub ↗", "KTrade 开源仓库 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", kense_home, "/kgame/\" data-mega-entry>", brand_mega_logo("kgame"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KGame</span><span class=\"kense-mega-desc\">", tr(en, "AI game creation & automated playtesting studio powered by KX 3D engine", "AI 游戏创作与自动化试玩工作台，驱动 KX 四平台 3D 引擎"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"", kense_home, "/kgame/download/\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "Download for macOS", "下载 macOS 客户端"), "</span></a><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kx\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KX 3D Engine ↗", "KX 3D 引擎 ↗"), "</span></a></div>"));
    out.append(str("</div><p class=\"kense-mega-label\">", tr(en, "Applications", "产品应用"), "</p></div>\n"));

    // Col 2: Infrastructure
    out.append("    <div class=\"kense-mega-col\" data-mega-col><div class=\"kense-mega-highlight\" aria-hidden=\"true\"></div><div class=\"kense-mega-list\">");
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", kfik_site, "\" data-mega-entry>", brand_mega_logo("kfik"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">Kfik</span><span class=\"kense-mega-desc\">", tr(en, "Full-protocol AI edge gateway: HTTP/1.1/2/3 QUIC, gRPC, WS, MCP & mTLS", "全协议高性能 AI 网关，支持 HTTP/3 QUIC、gRPC、MCP 与 mTLS"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kfik\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "Kfik GitHub ↗", "Kfik 开源仓库 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", kstack_site, "\" data-mega-entry>", brand_mega_logo("kstack"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KStack</span><span class=\"kense-mega-desc\">", tr(en, "Heterogeneous GPU scheduling, 6 inference engines & unified *aaS platform", "异构 GPU 算力调度、6 大推理引擎与统一 *aaS 云平台"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"", kstack_docs, "\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KStack documentation ↗", "KStack 文档总览 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", k3s_site, "\" data-mega-entry>", brand_mega_logo("k3s"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">K3s</span><span class=\"kense-mega-desc\">", tr(en, "Single-binary Kubernetes passing 462/462 CNCF conformance (12.2 MiB RSS)", "单二进制轻量 Kubernetes，100% 通过 462/462 CNCF 一致性认证"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/k3s\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "K3s GitHub & releases ↗", "K3s 源码与发行版 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"https://kense-labs.github.io/krun/\" data-mega-entry>", brand_mega_logo("krun"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KRun</span><span class=\"kense-mega-desc\">", tr(en, "Zero-hypervisor knix Linux sandbox, OCI engine & Kubernetes CRI v1 runtime", "零虚拟化 knix Linux 沙箱、OCI 容器引擎与 K8s CRI v1 运行时"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kfs\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KFS S3 Storage ↗", "KFS 对象存储 ↗"), "</span></a><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kmq\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KMQ Streaming ↗", "KMQ 消息流 ↗"), "</span></a></div>"));
    out.append(str("</div><p class=\"kense-mega-label\">", tr(en, "Infrastructure", "基础设施"), "</p></div>\n"));

    // Col 3: Engineering Foundation
    out.append("    <div class=\"kense-mega-col\" data-mega-col><div class=\"kense-mega-highlight\" aria-hidden=\"true\"></div><div class=\"kense-mega-list\">");
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", klang_site, "\" data-mega-entry>", brand_mega_logo("klang"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">", tr(en, "K Language", "K 语言"), "</span><span class=\"kense-mega-desc\">", tr(en, "Self-hosted systems language with built-in prover & 4-arch native backends", "自举内存安全系统语言，内置定理证明器与 4 架构原生后端"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"", klang_tutorial, "\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "Language docs ↗", "语言文档 ↗"), "</span></a><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://kense-labs.github.io/llm/\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "llm.k Interactive Lab ↗", "llm.k 交互实验室 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", kact_site, "\" data-mega-entry>", brand_mega_logo("kact"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KAct</span><span class=\"kense-mega-desc\">", tr(en, "Native GPU dev workbench, 6-arch + mobile builds & local Actions runner", "原生 GPU 开发编排台、多端跨架构构建与本地 Actions Runner"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kact\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KAct GitHub & releases ↗", "KAct 开源仓库与发行版 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", kboot_site, "\" data-mega-entry>", brand_mega_logo("kboot"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KBoot</span><span class=\"kense-mega-desc\">", tr(en, "4-layer DDD & microservices framework with compile-time decorators & 35 TLA+ specs", "企业级四层 DDD 与微服务框架，编译期装饰器与 35 套 TLA+ 验证"), "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"https://github.com/kense-labs/kboot\" target=\"_blank\" rel=\"noreferrer\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KBoot GitHub ↗", "KBoot 开源仓库 ↗"), "</span></a></div>"));
    out.append(str("<a class=\"kense-mega-item kense-mega-item--has-sub\" href=\"", kui_home, "/\" data-mega-entry>", brand_mega_logo("kui"), "<div class=\"kense-mega-copy\"><span class=\"kense-mega-title\">KUI</span><span class=\"kense-mega-desc\">", kui_desc, "</span></div></a>"));
    out.append(str("<div class=\"kense-mega-sub\"><a class=\"kense-mega-item kense-mega-item--sub\" href=\"", kui_home, "/docs/\" data-mega-entry><span class=\"kense-mega-title\">", tr(en, "KUI & KGPUI docs", "KUI 与 KGPUI 架构文档"), "</span></a><a class=\"kense-mega-item kense-mega-item--sub\" href=\"", kui_home, "/components/button/\" data-mega-entry><span class=\"kense-mega-title\">", comp_label, "</span></a></div>"));
    out.append(str("</div><p class=\"kense-mega-label\">", tr(en, "Engineering Foundation", "工程底座"), "</p></div>\n"));
    out.append("  </div>\n</div>\n");
    out
}

fn shell_header(en: bool, kind: SiteKind, landing: bool) -> u8[>..] {
    let prefix = shell_path(en);
    let site_base = site_base_for(kind);
    let kense_home = if kind == SiteKind.Kui {
        if en { "https://kense-labs.github.io/en" } else { "https://kense-labs.github.io" }
    } else {
        prefix
    };
    let prod_btn = ctrl_button(
        str("class=\"company-nav-trigger\" data-kense-menu-toggle=\"products\" aria-expanded=\"false\" aria-controls=\"kense-mega-products\" data-kense-hint=\"", tr(en, "Kense core products across Applications, Infrastructure, and Engineering Foundation", "产品应用、基础设施与工程底座全栈产品矩阵"), "\""),
        str("<span>", tr(en, "Products", "产品"), "</span>", shell_icon("chevron", 13))
    );
    let menus = company_mega_menus(en, kind);
    let tb = shell_toolbar(en, site_base);
    let nav_aria = tr(en, "Primary navigation", "主导航");
    let mark = shell_mark(site_base);
    let store_cur = if kind == SiteKind.Store { " aria-current=\"page\"" } else { "" };
    let nav_links = str(
        "<nav class=\"nav company-nav\" data-kense-nav-cluster aria-label=\"", nav_aria, "\">", prod_btn,
        "<a class=\"company-nav-link company-nav-keep\" href=\"", kense_home, "/store/\"", store_cur, " data-kense-hint=\"", tr(en, "KStore — Curated desktop and agent applications ready to try or install", "KStore 应用商店 — 精选桌面与智能体应用目录，支持在线体验与一键安装"), "\">", tr(en, "Store", "商店"), "</a>",
        "<a class=\"company-nav-link company-nav-extra\" href=\"", kense_home, "/#capabilities\" data-kense-hint=\"", tr(en, "VRAM sizing, zero-HV isolation, HTTP/3 edge routing, and shared GPU UI", "显存核算、零虚拟化隔离、HTTP/3 边缘路由与跨端渲染"), "\">", tr(en, "Capabilities", "能力"), "</a>",
        "<a class=\"company-nav-link\" href=\"", kense_home, "/#architecture\" data-kense-hint=\"", tr(en, "Kfik gateway linking apps with compute, cluster, sandbox, and storage on K foundation", "Kfik 网关连接桌面应用与算力、集群、沙箱及存储底座"), "\">", tr(en, "Architecture", "架构"), "</a>", menus,
        "</nav>"
    );

    match kind {
        Company => {
            return str(
                "<div class=\"kense-nav-veil\" data-kense-nav-veil aria-hidden=\"true\"></div><header class=\"topbar company\" data-kense-topbar><div class=\"inner\"><div class=\"company-brand-group\"><a class=\"brand\" href=\"", prefix, "/\" aria-label=\"Kense\">", mark, "<span class=\"wordmark\">Kense</span></a>",
                "</div>", nav_links, "<div class=\"actions\">", tb, "<a class=\"cta\" href=\"https://github.com/kense-labs\" target=\"_blank\" rel=\"noreferrer\" aria-label=\"GitHub\">", shell_icon("github", 15), "<span>GitHub</span></a></div></div></header>"
            );
        },
        Store => {
            return str(
                "<div class=\"kense-nav-veil\" data-kense-nav-veil aria-hidden=\"true\"></div><header class=\"topbar company\" data-kense-topbar><div class=\"inner\"><div class=\"company-brand-group\"><a class=\"brand\" href=\"", prefix, "/\" aria-label=\"Kense\">", mark, "<span class=\"wordmark\">Kense</span></a>",
                "</div>", nav_links, "<div class=\"actions\">", tb, "<a class=\"cta\" href=\"https://github.com/kense-labs/kstore\" target=\"_blank\" rel=\"noreferrer\" aria-label=\"GitHub\">", shell_icon("github", 15), "<span>GitHub</span></a></div></div></header>"
            );
        },
        Kgame => {
            return str(
                "<div class=\"kense-nav-veil\" data-kense-nav-veil aria-hidden=\"true\"></div><header class=\"topbar product landing\" data-kense-topbar><div class=\"inner\"><div class=\"company-brand-group\"><div class=\"brand-split\"><a class=\"brand\" href=\"", prefix, "/\" aria-label=\"", tr(en, "Kense home", "返回 Kense 首页"), "\">", mark, "</a><a class=\"brand-product wordmark\" href=\"", prefix, "/kgame/\">KGame</a></div></div>",
                nav_links, "<div class=\"actions\">", tb, "<a class=\"cta\" href=\"https://github.com/kense-labs/kgame\" target=\"_blank\" rel=\"noreferrer\" aria-label=\"GitHub\">", shell_icon("github", 15), "<span>GitHub</span></a></div></div></header>"
            );
        },
        Kui => {
            let cls = if landing { "product landing" } else { "product" };
            let kui_pre = kui_lang_prefix(en);
            return str(
                "<div class=\"kense-nav-veil\" data-kense-nav-veil aria-hidden=\"true\"></div><header class=\"topbar ", cls, "\" data-kense-topbar><div class=\"inner\"><div class=\"company-brand-group\"><div class=\"brand-split\"><a class=\"brand\" href=\"", kense_home, "/\" aria-label=\"", tr(en, "Kense home", "返回 Kense 首页"), "\">", mark, "</a><a class=\"brand-product wordmark\" href=\"", kui_pre, "/\">KUI</a></div></div>",
                nav_links, "<div class=\"actions\">", tb, "<a class=\"cta\" href=\"https://github.com/kense-labs/KUI\" target=\"_blank\" rel=\"noreferrer\" aria-label=\"GitHub\">", shell_icon("github", 15), "<span>GitHub</span></a></div></div></header>"
            );
        },
    }
}

fn shell_footer(en: bool, kind: SiteKind) -> u8[>..] {
    let prefix = shell_path(en);
    let site_base = site_base_for(kind);
    let kense_home = if kind == SiteKind.Kui {
        if en { "https://kense-labs.github.io/en" } else { "https://kense-labs.github.io" }
    } else {
        prefix
    };
    let kui_home = if kind == SiteKind.Kui { kui_lang_prefix(en) } else { kui_abs_prefix(en) };
    let mark = shell_mark(site_base);
    let kfik_site = if en { "https://kense-labs.github.io/kfik/" } else { "https://kense-labs.github.io/kfik/README.zh-CN.html" };
    let kstack_site = if en { "https://kense-labs.github.io/kstack-docs/" } else { "https://kense-labs.github.io/kstack-docs/README.zh-CN.html" };
    let k3s_site = if en { "https://kense-labs.github.io/k3s/" } else { "https://kense-labs.github.io/k3s/README.zh-CN.html" };
    let klang_site = if en { "https://kense-labs.github.io/klang/" } else { "https://kense-labs.github.io/klang/README.zh-CN.html" };
    let kact_site = if en { "https://kense-labs.github.io/kact/en/" } else { "https://kense-labs.github.io/kact/" };
    let kboot_site = if en { "https://kense-labs.github.io/kboot/" } else { "https://kense-labs.github.io/kboot/README.zh-CN.html" };
    let ktrade_site = if en { "https://kense-labs.github.io/ktrade/?lang=en" } else { "https://kense-labs.github.io/ktrade/" };
    str(
        "<footer class=\"footer-company-shell\"><div class=\"footer-closing-card\"><div class=\"footer-company-grid\"><div class=\"footer-company-brand\"><a class=\"footer-company-lockup\" href=\"", kense_home, "/\">", mark, "<span>Kense</span></a><p class=\"footer-company-tagline\">", tr(en, "A vertically integrated software stack—from systems language, frameworks, and GPU UI to gateway, compute, cluster, sandbox, and desktop apps.", "从系统编程语言、服务框架与跨端界面，到网关、算力、集群、沙箱与桌面应用的全栈自研软件生态。"), "</p></div>",
        "<div class=\"footer-company-col\"><h2>", tr(en, "Applications", "产品应用"), "</h2><ul><li><a href=\"", kense_home, "/store/\">KStore</a></li><li><a href=\"https://github.com/kense-labs/kstudio\" target=\"_blank\" rel=\"noreferrer\">KStudio</a></li><li><a href=\"https://github.com/kense-labs/kchat\" target=\"_blank\" rel=\"noreferrer\">KChat</a></li><li><a href=\"", ktrade_site, "\">KTrade</a></li><li><a href=\"", kense_home, "/kgame/\">KGame</a></li><li><a href=\"https://github.com/kense-labs/kx\" target=\"_blank\" rel=\"noreferrer\">KX</a></li><li><a href=\"https://github.com/kense-labs/koffice\" target=\"_blank\" rel=\"noreferrer\">KOffice</a></li></ul></div>",
        "<div class=\"footer-company-col\"><h2>", tr(en, "Infrastructure", "基础设施"), "</h2><ul><li><a href=\"", kfik_site, "\">Kfik</a></li><li><a href=\"", kstack_site, "\">KStack</a></li><li><a href=\"", k3s_site, "\">K3s</a></li><li><a href=\"https://kense-labs.github.io/krun/\">KRun</a></li><li><a href=\"https://github.com/kense-labs/kfs\" target=\"_blank\" rel=\"noreferrer\">KFS</a></li><li><a href=\"https://github.com/kense-labs/kmq\" target=\"_blank\" rel=\"noreferrer\">KMQ</a></li></ul></div>",
        "<div class=\"footer-company-col\"><h2>", tr(en, "Engineering Foundation", "工程底座"), "</h2><ul><li><a href=\"", klang_site, "\">K</a></li><li><a href=\"", kact_site, "\">KAct</a></li><li><a href=\"", kboot_site, "\">KBoot</a></li><li><a href=\"", kui_home, "/\">KUI</a></li><li><a href=\"https://kense-labs.github.io/llm/\">llm.k</a></li><li><a href=\"https://github.com/kense-labs\" target=\"_blank\" rel=\"noreferrer\">GitHub</a></li></ul></div>",
        "</div><div class=\"footer-company-legal\"><span>© Kense</span><a href=\"https://github.com/kense-labs\" target=\"_blank\" rel=\"noreferrer\">github.com/kense-labs</a></div></div></footer>"
    )
}

fn palette_css() -> u8[>..] {
    var css: u8[>..] = [];
    css.append("html[data-theme=\"dark\"],html[data-theme=\"dark\"] body{background:#000;color:#fff;color-scheme:dark}html[data-theme=\"light\"],html[data-theme=\"light\"] body{background:#fff;color:#000;color-scheme:light}[data-preview-screen]:not([data-gpui-painted])>iframe,.live-frame:not([data-gpui-painted])>iframe,.kense-gpui-shell:not([data-gpui-painted])>.kense-gpui-frame{opacity:0.001}");
    let presets = palette_presets();
    for i in 0..presets.len {
        let p = presets[i];
        let wash = if p.id == "neutral" { "0" } else { "16" };
        let lh = format_hex6(p.light);
        let dh = format_hex6(p.dark);
        css.append(str(
            ":root,[data-kui-surface=\"light\"]{--swatch-", p.id, ":#", lh, "}",
            "html[data-theme=\"dark\"],[data-kui-surface=\"dark\"]{--swatch-", p.id, ":#", dh, "}",
            "html[data-accent=\"", p.id, "\"]{--accent-light:#", lh, ";--accent-dark:#", dh, ";--accent-wash:", wash, "%}"
        ));
    }
    css
}

fn shell_wrap(
    body: const u8[:],
    title: const u8[:],
    description: const u8[:],
    canonical: const u8[:],
    en: bool,
    kind: SiteKind,
    appearance_js: const u8[:],
) -> u8[>..] {
    let site_base = site_base_for(kind);
    let kui_landing = kind == SiteKind.Kui && title == "KUI";
    let landing = kui_landing || kind == SiteKind.Kgame;
    let esc_desc = esc(description);
    let esc_canon = esc(canonical);
    let esc_title = esc(title);
    let full_title = if kind != SiteKind.Kui || kui_landing { str(esc_title) } else { str(esc_title, " · KUI") };
    let content = if kui_landing { str("<main class=\"product-landing\">", body, "</main>") } else { str(body) };
    let show_footer = true;
    let back_lbl = tr(en, "Back to top", "返回顶部");
    let back_btn = str(
        "<button type=\"button\" id=\"k-btt-fab\" class=\"k-btt-fab\" data-back-top aria-label=\"", back_lbl, "\" title=\"", back_lbl, "\" aria-hidden=\"true\" tabindex=\"-1\">",
        "<svg class=\"k-btt-ring\" viewBox=\"0 0 40 40\" aria-hidden=\"true\"><circle class=\"k-btt-ring-track\" cx=\"20\" cy=\"20\" r=\"18.5\"/><circle class=\"k-btt-ring-fill\" cx=\"20\" cy=\"20\" r=\"18.5\"/></svg>",
        "<svg class=\"k-btt-arrow\" width=\"16\" height=\"16\" viewBox=\"0 0 16 16\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.65\" stroke-linecap=\"round\" stroke-linejoin=\"round\" aria-hidden=\"true\"><path d=\"M8 12.5V3.5M4 7.5 8 3.5l4 4\"/></svg></button>"
    );
    let llms_href = if kind == SiteKind.Kui { "/KUI/llms.txt" } else { "https://kense-labs.github.io/KUI/llms.txt" };

    var out: u8[>..] = [];
    out.append(str(
        "<!doctype html><html lang=\"", tr(en, "en", "zh-CN"),
        "\" data-theme=\"light\" data-accent=\"neutral\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><meta name=\"kui-base\" content=\"",
        site_base, "\"><title>",
        full_title, "</title><meta name=\"description\" content=\"", esc_desc,
        "\"><link rel=\"canonical\" href=\"", esc_canon,
        "\"><meta name=\"theme-color\" content=\"#ffffff\"><link rel=\"icon\" href=\"", site_base,
        "/favicon.ico\" sizes=\"any\"><link rel=\"icon\" type=\"image/png\" href=\"", site_base,
        "/assets/icon.png\"><link rel=\"llms\" href=\"", llms_href, "\"><style>",
        palette_css(), "</style><script>", appearance_js,
        "</script><!--site-assets--></head><body><div class=\"site-shell\"><a class=\"skip-nav\" href=\"#site-content\">",
        tr(en, "Skip to content", "跳到正文"), "</a>",
        shell_header(en, kind, landing),
        "<div id=\"site-content\" tabindex=\"-1\"></div>",
        content
    ));
    if show_footer { out.append(shell_footer(en, kind)); }
    out.append(str("</div>", back_btn, "</body></html>"));
    out
}
