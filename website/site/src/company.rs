//! Bilingual Kense homepage and product documentation hub.

#[path = "../company/svg.rs"]
pub(crate) mod svg;

use crate::{controls::button, esc};

pub const CSS: &str = include_str!("../company/company.css");

fn tr<'a>(en: bool, zh: &'a str, english: &'a str) -> &'a str {
    if en { english } else { zh }
}

fn path(en: bool) -> &'static str {
    if en { "/en" } else { "" }
}

fn klang_site(en: bool) -> &'static str {
    if en {
        "https://kense-labs.github.io/klang/"
    } else {
        "https://kense-labs.github.io/klang/README.zh-CN.html"
    }
}

fn component_count() -> usize {
    kui_catalog::items()
        .filter(|(id, _, _)| *id != "kui-foundation")
        .count()
}

fn icon(name: &str, size: u8) -> String {
    let paths = match name {
        "copy" => {
            r#"<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/>"#
        }
        "check" => r#"<path d="M5 12.5 9.5 17 19 7.5"/>"#,
        "terminal" => r#"<path d="M4 17 10 11 4 5M12 19h8"/>"#,
        "layers" => r#"<path d="m12 2 10 5-10 5L2 7l10-5Zm10 10-10 5-10-5m20 5-10 5-10-5"/>"#,
        "box" => {
            r#"<path d="m11 21-8-4.5v-9L11 3l8 4.5v9L11 21z"/><path d="M11 12 3 7.5M11 12l8-4.5M11 12v9"/>"#
        }
        "book" => {
            r#"<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>"#
        }
        "shield" => r#"<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>"#,
        "external" => r#"<path d="M7 17 17 7M7 7h10v10"/>"#,
        _ => r#"<path d="M5 12h14M13 5l7 7-7 7"/>"#,
    };
    format!(
        r#"<span class="kense-icon kense-icon-{name}" aria-hidden="true"><svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">{paths}</svg></span>"#
    )
}

fn copy_mark(glyph: &str) -> String {
    format!(
        r#"<span class="kense-copy-mark">{}{}</span>"#,
        icon(glyph, 15),
        icon("check", 15)
    )
}

fn copy_cmd_button(
    en: bool,
    cmd: &str,
    caption: &str,
    hint: &str,
    body: &str,
    class: &str,
) -> String {
    let aria = format!("{} · {cmd}", tr(en, "复制命令", "Copy command"));
    button(
        &format!(
            r#"class="{class}" data-copy="{}" data-kind="command" data-spring-copy data-kense-hint="{}" data-kense-body="{}" aria-label="{}""#,
            esc(cmd),
            esc(hint),
            esc(body),
            esc(&aria),
        ),
        &format!("<code>{}</code>{}", esc(caption), copy_mark("terminal")),
    )
}

/// Interactive floating preview popover shown when hovering/focusing any `[data-product-badge]`.
pub(crate) fn product_popover(en: bool) -> String {
    let prefix = path(en);
    let count = component_count();
    let kui_href = format!("{prefix}/kui/");
    let kstack_href = format!("{prefix}/docs/#kstack");
    let kstudio_href = format!("{prefix}/docs/#kstudio");
    let kwork_href = format!("{prefix}/kwork/");
    let krun_href = format!("{prefix}/docs/#krun");
    let kfik_href = "https://kense-labs.github.io/kfik/";

    let kui_summary = if en {
        format!(
            "One Rust + GPUI codebase compiled to macOS, Windows, Linux desktop and WebAssembly in the browser, with {count} components and page templates."
        )
    } else {
        format!(
            "同一份 Rust + GPUI 源码既跑在 macOS、Windows、Linux 原生桌面，也能编译成 WebAssembly 在浏览器里直接交互，共 {count} 个组件。"
        )
    };
    let kui_m1 = if en {
        format!("{count} components")
    } else {
        format!("{count} 个组件")
    };

    struct Spec<'a> {
        id: &'a str,
        name: &'a str,
        stack: &'a str,
        summary: &'a str,
        metrics: [&'a str; 3],
        cmd: Option<(&'a str, &'a str)>,
        note: &'a str,
        href: &'a str,
        external: bool,
        cta: &'a str,
    }

    let specs = [
        Spec {
            id: "kstack",
            name: "KStack",
            stack: tr(
                en,
                "40 MB · 算力调度与模型服务",
                "40 MB · GPU Scheduler & MaaS",
            ),
            summary: tr(
                en,
                "把自有机房、公有云主机、私有云虚拟机与已有 Kubernetes 集群并入同一个算力池，支持多厂商加速卡混部与一键模型推理部署。",
                "Pools bare-metal servers, cloud instances, and existing Kubernetes clusters across NVIDIA, AMD, Ascend, PPU, Hygon, and Apple Silicon.",
            ),
            metrics: [
                tr(en, "40 MB 控制面", "40 MB binary"),
                tr(en, "392 模型 · 1,235 规格", "392 models"),
                tr(en, "/v1 统一网关", "/v1 gateway"),
            ],
            cmd: None,
            note: tr(en, "核心产品 · 算力与模型", "Core product · Compute & MaaS"),
            href: &kstack_href,
            external: false,
            cta: tr(en, "查看 KStack 介绍", "About KStack"),
        },
        Spec {
            id: "kstudio",
            name: "KStudio",
            stack: "Rust · GPUI · Bun · libghostty-vt",
            summary: tr(
                en,
                "基于 Rust 与 GPUI 构建的原生桌面代码编辑器与 K 语言 IDE。融合 VS Code 工作台、IntelliJ IDEA 快捷键、自动发现 k.kcl 的 k lsp 与 13 种离线语言包，零微软遥测。",
                "Native Rust + GPUI desktop code editor and K Language IDE combining the VS Code workbench, IntelliJ IDEA shortcuts, k lsp integration, libghostty-vt terminal, and 13 offline language packs.",
            ),
            metrics: [
                tr(en, "K & KCL 原生支持", "K & KCL native"),
                tr(en, "IDEA 快捷键", "IDEA keymap"),
                tr(en, "13 种离线语言包", "13 language packs"),
            ],
            cmd: None,
            note: tr(en, "核心产品 · 原生桌面 IDE", "Core product · Native IDE"),
            href: &kstudio_href,
            external: false,
            cta: tr(en, "查看 KStudio 介绍", "About KStudio"),
        },
        Spec {
            id: "kwork",
            name: "KWork",
            stack: tr(
                en,
                "Rust · KUI · GPUI · 原生桌面",
                "Rust · KUI · GPUI · Native Desktop",
            ),
            summary: tr(
                en,
                "面向编程智能体的原生桌面工作台。直接复用 Claude Code、Codex、Antigravity 与 OpenCode 订阅，集同屏 Git Diff、离线 Whisper 语音与原生 Office 套件于一体。",
                "Native desktop workbench for coding agents. Reuses Claude Code, Codex, Antigravity, and OpenCode logins with side-by-side Git diffs, offline Whisper dictation, and embedded Office.",
            ),
            metrics: [
                tr(en, "自带现有订阅", "BYO subscriptions"),
                tr(en, "同屏 Git Diff", "Side-by-side diffs"),
                tr(en, "离线语音 + Office", "Offline voice + Office"),
            ],
            cmd: Some((
                "cargo install --locked --git https://github.com/kense-labs/Kar.git --bin kar",
                "cargo install … --bin kar",
            )),
            note: tr(en, "核心产品 · 桌面工作台", "Core product · Desktop client"),
            href: &kwork_href,
            external: false,
            cta: tr(en, "进入 KWork 官网", "Open KWork"),
        },
        Spec {
            id: "kui",
            name: "KUI",
            stack: "Rust · GPUI =0.3.10 · Desktop + WASM",
            summary: &kui_summary,
            metrics: [kui_m1.as_str(), "Desktop + Web", "kui add <id>"],
            cmd: Some((
                "cargo add kense-kui --rename kui --no-default-features",
                "cargo add kense-kui --rename kui …",
            )),
            note: "",
            href: &kui_href,
            external: false,
            cta: tr(en, "进入 KUI 组件站", "Open KUI"),
        },
        Spec {
            id: "klang",
            name: tr(en, "K 语言", "K Language"),
            stack: "klang v0.4 · 100% K 自举 · 0 C++",
            summary: tr(
                en,
                "内存安全的系统编程语言，编译器已 100% 用 K 自举且全仓零 C++ 依赖；编译期检查引用生命周期，覆盖本机 C、WASI、TinyCC 与 Apple Silicon 原生 AArch64 Mach-O 后端。",
                "Memory-safe systems language with a 100% K self-hosted compiler (0 C++), checked reference lifetimes, data stacks, and native C, WASI, TinyCC, and AArch64 Mach-O backends.",
            ),
            metrics: [
                tr(en, "100% K 自举", "100% self-hosted"),
                tr(en, "全仓 0 C++", "0 C++ repo"),
                tr(en, "401 生态库", "401 K libraries"),
            ],
            cmd: Some((
                "curl -fsSL https://raw.githubusercontent.com/kense-labs/klang/main/scripts/install.sh | sh",
                "curl -fsSL …/klang/…/install.sh | sh",
            )),
            note: "",
            href: klang_site(en),
            external: false,
            cta: tr(en, "打开 K 语言站点", "Open K Language"),
        },
        Spec {
            id: "krun",
            name: "KRun",
            stack: "v1.4 · Rust · libkrun · WHP / HVF / KVM",
            summary: tr(
                en,
                "跨平台硬件隔离 Linux 微虚拟机沙箱运行时，Windows WHP、macOS HVF、Linux x64/ARM64 KVM 四端核心 GA；153 ms 冷启动、约 1.2 ms 暖池隔离执行。",
                "Hardware-isolated Linux microVM sandbox runtime in Rust on WHP, HVF, and Linux x64/ARM64 KVM—no WSL or Docker, 153 ms cold boot and ~1.2 ms warm pool.",
            ),
            metrics: ["WHP · HVF · KVM", "1.2 ms warm", "9 TLA+ · 31 Kani"],
            cmd: None,
            note: tr(
                en,
                "核心产品 · 微虚拟机沙箱",
                "Core product · MicroVM sandbox",
            ),
            href: &krun_href,
            external: false,
            cta: tr(en, "查看 KRun 介绍", "About KRun"),
        },
        Spec {
            id: "kfik",
            name: "Kfik",
            stack: "Rust · HTTP / gRPC / WS / MCP",
            summary: tr(
                en,
                "Kense OS 的公共流量入口与 AI 原生网关。单一 Rust 二进制支持多协议路由、原子策略快照与基于 mTLS 的 KStack MaaS 凭据签发。",
                "Public traffic and AI gateway for Kense OS. One Rust binary for HTTP/gRPC/WS/SSE/MCP routing, atomic snapshots, and mTLS credentials for KStack MaaS.",
            ),
            metrics: ["HTTP · gRPC · WS", "mTLS · MaaS", "MCP · A2A"],
            cmd: Some((
                "curl -fsSL https://kense-labs.github.io/kfik/install.sh | sh",
                "curl -fsSL …/kfik/install.sh | sh",
            )),
            note: "",
            href: kfik_href,
            external: false,
            cta: tr(en, "打开 Kfik 站点", "Open Kfik"),
        },
    ];

    let mut cards = String::new();
    for s in specs {
        let ext = if s.external {
            r#" target="_blank" rel="noreferrer""#
        } else {
            ""
        };
        let left_foot = if let Some((cmd, cmd_short)) = s.cmd {
            copy_cmd_button(
                en,
                cmd,
                cmd_short,
                tr(en, "点击复制安装命令", "Click to copy command"),
                "",
                "kense-pop-copy",
            )
        } else {
            format!(r#"<span class="kense-pop-note">{}</span>"#, s.note)
        };
        cards.push_str(&format!(
            r#"<div class="kense-pop-card" data-popover-card="{id}" hidden>
  <div class="kense-pop-head" data-pop-domain="{id}">
    <span class="kense-pop-emblem">{emblem}</span>
    <div class="kense-pop-titles">
      <strong>{name}</strong>
      <span>{stack}</span>
    </div>
  </div>
  <p class="kense-pop-summary">{summary}</p>
  <div class="kense-pop-metrics"><span>{m0}</span><span>{m1}</span><span>{m2}</span></div>
  <div class="kense-pop-foot">{left_foot}<a class="kense-pop-link" href="{href}"{ext}>{cta}</a></div>
</div>"#,
            id = s.id,
            emblem = svg::product_emblem(s.id),
            name = s.name,
            stack = s.stack,
            summary = s.summary,
            m0 = s.metrics[0],
            m1 = s.metrics[1],
            m2 = s.metrics[2],
            href = s.href,
            cta = svg::action_content(s.cta),
        ));
    }

    format!(
        r#"<div class="kense-product-popover" id="kense-product-popover" data-kense-popover role="region" aria-label="{}" inert aria-hidden="true"><div class="kense-pop-arrow" aria-hidden="true"></div>{cards}</div>"#,
        tr(en, "产品概览", "Product overview")
    )
}

/// 3D perspective flip-card tooltip (`#kense-hero-hint`) anchored above the Hero inline product belt.
fn hero_flip_hint(en: bool) -> String {
    let count = component_count();
    let kui_desc = if en {
        format!(
            "{count} GPUI components sharing one Rust codebase across macOS, Windows, Linux desktop and WebAssembly."
        )
    } else {
        format!(
            "同一套 Rust 源码编译到 macOS、Windows、Linux 原生桌面与浏览器 WebAssembly，内置 {count} 个组件。"
        )
    };
    let entries = [
        (
            "kstack",
            "KStack",
            tr(en, "算力调度与模型服务", "40 MB · GPU Pool & MaaS"),
            tr(
                en,
                "把自有服务器与多云 GPU 接进同一个集群，启动前算清显存与选卡理由，一键部署推理服务。",
                "Pools bare-metal and cloud GPUs into one scheduler with upfront VRAM estimates and 1-click model serving.",
            ),
        ),
        (
            "kstudio",
            "KStudio",
            tr(
                en,
                "原生桌面代码编辑器 · K IDE",
                "Rust · GPUI · K Language IDE",
            ),
            tr(
                en,
                "基于 Rust + GPUI 的原生桌面 IDE，内置 K/KCL 与 k lsp 支持、IntelliJ IDEA 快捷键、libghostty-vt 终端与 13 种离线语言包。",
                "Native Rust + GPUI code editor with K/KCL & k lsp support, IntelliJ IDEA keymap, libghostty-vt terminal, and 13 offline language packs.",
            ),
        ),
        (
            "kwork",
            "KWork",
            tr(en, "桌面 Agent 工作台", "Rust · GPUI · Kar · Office"),
            tr(
                en,
                "面向编程智能体的原生桌面工作台，自带现有 CLI 订阅、同屏 Git Diff、离线 Whisper 听写与原生 Kantor Office 套件。",
                "Native desktop for coding agents with BYO CLI logins, side-by-side Git diffs, offline Whisper dictation, and embedded Kantor Office.",
            ),
        ),
        (
            "kui",
            "KUI",
            tr(en, "Rust + GPUI 组件库", "Desktop + WebAssembly"),
            kui_desc.as_str(),
        ),
        (
            "klang",
            tr(en, "K 语言", "K Language"),
            tr(
                en,
                "100% K 自举 · 全仓 0 C++",
                "Self-hosted · 0 C++ · Native & WASI",
            ),
            tr(
                en,
                "编译期检查引用生命周期，三阶段自举且全仓零 C++；覆盖本机 C、WASI、TinyCC 与原生 AArch64 Mach-O，并沉淀 401 个验证库。",
                "100% K self-hosted compiler with zero C++ dependencies, checked lifetimes, native C/WASI/TinyCC/AArch64 Mach-O backends, and 401 verified libraries.",
            ),
        ),
        (
            "krun",
            "KRun",
            "v1.4 · Rust · WHP / HVF / KVM",
            tr(
                en,
                "硬件隔离 Linux 微虚拟机沙箱运行时，四端核心 GA、153 ms 冷启动、1.2 ms 暖池执行，经 9 份 TLA+ 与 31 项 Kani 验证。",
                "Hardware-isolated Linux microVM sandbox on WHP, HVF, and x64/ARM64 KVM—153 ms cold boot, 1.2 ms warm pool, verified by 9 TLA+ specs & 31 Kani proofs.",
            ),
        ),
        (
            "kfik",
            "Kfik",
            "Rust · HTTP / gRPC / WS / MCP",
            tr(
                en,
                "Kense OS 公共流量与 AI 网关，单二进制涵盖数据面与控制面，原子校验快照并经 mTLS 路由至 KStack 模型服务。",
                "Public traffic and AI gateway for Kense OS with HTTP/gRPC/WS/SSE/MCP routing, atomic snapshots, and mTLS credentials for KStack MaaS.",
            ),
        ),
    ];

    let mut cards = String::new();
    for (idx, (domain, title, badge, copy)) in entries.into_iter().enumerate() {
        let hidden = if idx == 0 { "" } else { " hidden" };
        cards.push_str(&format!(
            r#"<div class="kense-hero-hint-card" data-hint-card="{domain}"{hidden}>
  <div class="kense-hero-hint-head" data-hint-domain="{domain}">
    <span class="kense-hero-hint-emblem">{emblem}</span>
    <div class="kense-hero-hint-titles">
      <p class="kense-hero-hint-title">{title}</p>
      <span class="kense-hero-hint-sub">{badge}</span>
    </div>
  </div>
  <p class="kense-hero-hint-copy">{copy}</p>
</div>"#,
            emblem = svg::product_emblem(domain),
        ));
    }

    format!(
        r#"<div class="kense-hero-hint" id="kense-hero-hint" data-hero-hint role="tooltip" aria-hidden="true">{cards}</div>"#
    )
}

/// Inline enameled product belt inside the Hero `<h1>` (`[data-hero-belt-region]`).
fn hero_solution_belt(en: bool, prefix: &str) -> String {
    let domains = [
        (
            "kstack",
            format!("{prefix}/#products-kstack"),
            false,
            tr(en, "KStack 模型算力", "KStack Compute"),
            "KStack",
            tr(
                en,
                "40 MB 异构 GPU 算力调度与一键模型推理平台",
                "40 MB heterogeneous GPU scheduler and /v1 model serving",
            ),
        ),
        (
            "kstudio",
            format!("{prefix}/#products-kstudio"),
            false,
            tr(en, "KStudio 代码编辑器", "KStudio IDE"),
            "KStudio",
            tr(
                en,
                "基于 Rust + GPUI 的原生桌面代码编辑器与 K 语言 IDE",
                "Native Rust + GPUI desktop code editor and K Language IDE",
            ),
        ),
        (
            "kwork",
            format!("{prefix}/kwork/"),
            false,
            tr(en, "KWork 桌面工作台", "KWork Desktop"),
            "KWork",
            tr(
                en,
                "面向编程智能体的原生桌面工作台，支持离线语音、Git Diff 与原生 Office",
                "Native desktop for coding agents with Git diffs, offline voice & Office",
            ),
        ),
        (
            "kui",
            format!("{prefix}/kui/"),
            false,
            tr(en, "KUI 跨端界面", "KUI Interface"),
            "KUI",
            tr(
                en,
                "一套 Rust + GPUI 源码构建桌面与浏览器界面",
                "Shared Rust + GPUI component library for desktop and web",
            ),
        ),
        (
            "klang",
            klang_site(en).to_string(),
            false,
            tr(en, "K 系统编程语言", "K Language"),
            tr(en, "K 语言", "K Language"),
            tr(
                en,
                "编译期引用生命周期检查与数据栈内存安全的系统编程语言",
                "Memory-safe systems language with checked lifetimes & C/WASI targets",
            ),
        ),
        (
            "krun",
            format!("{prefix}/#products-krun"),
            false,
            tr(en, "KRun 微虚拟机沙箱", "KRun MicroVM"),
            "KRun",
            tr(
                en,
                "跨平台硬件隔离 Linux 微虚拟机沙箱，原生支持 WHP、HVF 与 KVM",
                "Cross-platform hardware-isolated Linux microVM sandbox on WHP, HVF & KVM",
            ),
        ),
        (
            "kfik",
            format!("{prefix}/#products-kfik"),
            false,
            tr(en, "Kfik AI 流量网关", "Kfik AI Gateway"),
            "Kfik",
            tr(
                en,
                "Kense OS 公共流量与 AI 网关，支持多协议路由与 KStack MaaS mTLS 鉴权",
                "Public traffic & AI gateway for Kense OS with atomic snapshots & mTLS",
            ),
        ),
    ];

    let mut belt_items = String::new();
    for (idx, (id, href, external, phrase, prod, hint)) in domains.iter().enumerate() {
        let active = if idx == 0 { " data-active" } else { "" };
        let ext = if *external { "1" } else { "0" };
        belt_items.push_str(&format!(
            r#"<span class="kense-belt-word" data-belt-item="{id}" data-belt-index="{idx}" data-belt-href="{href}" data-belt-ext="{ext}" data-belt-prod="{prod}" data-belt-hint="{hint}" style="--belt-row:{idx}"{active}><span class="kense-belt-inner"><span class="kense-belt-logo">{emblem}</span><span class="kense-belt-phrase">{phrase}</span></span></span>"#,
            emblem = svg::product_emblem(id),
            hint = esc(hint),
        ));
    }

    let first = &domains[0];
    format!(
        r#"<span class="kense-belt-region" data-hero-belt-region>
  <a class="kense-belt-anchor" data-hero-solution-word data-domain="{id}" href="{href}" aria-label="{phrase} · {prod}" data-kense-hint="{hint}">
    <span class="kense-belt-inner">
      <span class="kense-belt-logo">{emblem}</span>
      <span class="kense-belt-phrase">{phrase}</span>
    </span>
  </a>
  <span class="kense-belt-drum" data-hero-belt aria-hidden="true">{belt_items}</span>
</span>"#,
        id = first.0,
        href = first.1,
        phrase = first.3,
        prod = first.4,
        hint = esc(first.5),
        emblem = svg::product_emblem(first.0),
    )
}

/// Bottom-viewport WebGL Liquid-Meniscus Command Dock (`[data-command-dock]`).
fn hero_command_dock(en: bool) -> String {
    let prompt = tr(
        en,
        "请阅读 https://kense-labs.github.io/llms.txt，检查当前项目的 Rust 与 GPUI 配置，并按说明接入所需的 KUI 组件。",
        "Read https://kense-labs.github.io/llms.txt, inspect this project's Rust and GPUI setup, and integrate the needed KUI components.",
    );
    let label = tr(
        en,
        "复制 KUI Agent 接入提示词",
        "Copy KUI coding-agent prompt",
    );
    let dock_btn = button(
        &format!(
            r#"class="kense-dock-btn" data-dock-button data-copy="{}" data-kind="prompt" data-kense-hint="{}" aria-label="{}""#,
            esc(prompt),
            esc(tr(
                en,
                "点击复制提示词，发给编程 Agent 自动接入 KUI 组件",
                "Click to copy prompt for your coding agent"
            )),
            esc(label),
        ),
        &format!(
            r#"<canvas class="kense-dock-shape" data-dock-shape aria-hidden="true"></canvas>
<span class="kense-dock-tag"><svg width="13" height="13" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 2.5 14.7 9.3 21.5 12l-6.8 2.7L12 21.5l-2.7-6.8L2.5 12l6.8-2.7L12 2.5Z"/></svg><span>AGENT</span></span>
<code class="kense-dock-cmd">{}</code>
<span class="kense-dock-icons" aria-hidden="true">
  <svg class="kense-dock-copy" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/></svg>
  <svg class="kense-dock-check" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5 9.5 17 19 7.5"/></svg>
</span>"#,
            tr(
                en,
                "发给编程 Agent · 自动读取 kense-labs.github.io/llms.txt",
                "Paste to your Agent · reads kense-labs.github.io/llms.txt"
            )
        ),
    );
    format!(
        r#"<div class="kense-command-dock" data-command-dock>{dock_btn}<span class="sr-only" data-dock-status aria-live="polite"></span></div>"#
    )
}

/// Unified in-place morphing companion bot (`#kense-guide`) with silky comet-ribbon flight trail.
fn guide_widget(en: bool) -> String {
    let prefix = path(en);
    let count = component_count();
    let ui_tag = format!("{count} UI");
    let open = tr(en, "打开 Kense 向导", "Open Kense guide");
    let close = tr(en, "收起 Kense 向导", "Close Kense guide");
    let name = tr(en, "Kense 向导", "Kense guide");

    let items = [
        (
            format!("{prefix}/#products"),
            "box",
            tr(en, "浏览七款核心产品", "Core Products"),
            "K · KRun · Kfik",
        ),
        (
            format!("{prefix}/#experience"),
            "terminal",
            tr(en, "在线点按体验 GPUI 面板", "Live GPUI Demo"),
            "WASM",
        ),
        (
            format!("{prefix}/#architecture"),
            "layers",
            tr(en, "七款产品怎么配合", "How They Fit"),
            "Stack",
        ),
        (
            format!("{prefix}/kui/"),
            "shield",
            tr(en, "进入 KUI 跨端组件站", "Open KUI"),
            ui_tag.as_str(),
        ),
        (
            format!("{prefix}/docs/"),
            "book",
            tr(en, "查看产品与技术文档", "Documentation"),
            "Docs",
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

fn docs_product_strip(en: bool, prefix: &str) -> String {
    let items = [
        ("kstack", "KStack", format!("{prefix}/docs/#kstack")),
        ("kstudio", "KStudio", format!("{prefix}/docs/#kstudio")),
        ("kwork", "KWork", format!("{prefix}/kwork/")),
        ("kui", "KUI", format!("{prefix}/kui/")),
        (
            "klang",
            tr(en, "K 语言", "K Language"),
            format!("{prefix}/docs/#klang"),
        ),
        ("krun", "KRun", format!("{prefix}/docs/#krun")),
        ("kfik", "Kfik", format!("{prefix}/docs/#kfik")),
    ];

    let mut out = String::from(
        r#"<div class="kense-product-strip" role="list" aria-label="Kense core products">"#,
    );
    for (id, label, href) in items {
        out.push_str(&format!(
            r#"<a class="kense-product-badge" role="listitem" href="{href}" data-product-badge="{id}">{}<span>{label}</span></a>"#,
            svg::product_emblem(id)
        ));
    }
    out.push_str("</div>");
    out
}

/// Renders the complete Kense flagship homepage (`/` and `/en/`).
pub fn page(en: bool, gpui_base: &str) -> String {
    let prefix = path(en);
    let count = component_count();
    let locale = if en { "en" } else { "zh" };
    let gpui_src = format!("{}/?story=kense-gateway&amp;lang={locale}", esc(gpui_base));
    let kui_cmd = "cargo add kense-kui --rename kui --no-default-features";

    // Section 1: Hero + Inline 4-Product Spring Belt + Heat-Flow Shader CTA + Command Dock
    let hero = format!(
        r##"<section class="kense-hero" data-kense-hero aria-labelledby="kense-hero-title">
  <div class="kense-hero-optics" data-kense-optics aria-hidden="true">
    <div class="kense-optics-glow"></div>
    <canvas class="kense-hero-floor" data-hero-floor width="160" height="96" hidden></canvas>
  </div>
  <div class="kense-intro" data-kense-intro data-intro-key="kense:home-intro:v1" hidden aria-hidden="true">
    <div class="kense-intro-backdrop"></div>
    <div class="kense-intro-word kense-intro-word--top" data-intro-word>KENSE</div>
    <div class="kense-intro-word kense-intro-word--bottom" data-intro-word data-intro-direction="right">STUDIO</div>
    <div class="kense-intro-stage">{draft}</div>
  </div>
  <div class="kense-hero-stage">
    <div class="kense-guide-home" data-kense-guide-home aria-hidden="true"></div>
    <h1 class="kense-hero-solution" id="kense-hero-title" data-intro-title>
      <span class="kense-solution-prefix">{h_prefix}</span>
      {belt}
      <span class="kense-solution-suffix">{h_suffix}</span>
    </h1>
    <p class="kense-hero-lead" data-intro-name>{lead}</p>
    <div class="kense-hero-actions">
      <a class="kense-pill kense-pill--heat" data-heat-flow href="{prefix}/#products" data-kense-hint="{h1_hint}" data-kense-body="{h1_body}">
        <canvas class="kense-heat-canvas" aria-hidden="true"></canvas>
        <span class="kense-pill-content">{explore}</span>
      </a>
      <a class="kense-pill kense-pill--secondary" href="{prefix}/kui/" data-product-badge="kui" data-kense-hint="{h2_hint}">{open_kui}</a>
      <a class="kense-pill kense-pill--ghost" href="{prefix}/docs/" data-kense-hint="{h3_hint}">{read_docs}</a>
    </div>
  </div>
  {dock}
  {flip_hint}
</section>"##,
        draft = svg::intro_draft(),
        h_prefix = tr(
            en,
            "从算力集群到桌面端的",
            "From GPU clusters to your desk,"
        ),
        belt = hero_solution_belt(en, prefix),
        h_suffix = tr(en, "自研软件栈", "built to work together"),
        lead = tr(
            en,
            "K 语言以 100% 自举编译器构建内存安全系统，KStack 调度多云异构 GPU，Kfik 负责边缘流量与 AI 网关，KRun 提供硬件隔离微虚拟机沙箱，KStudio 是 K 语言原生 IDE，KWork 驱动编程智能体桌面工作台，KUI 用同一份 Rust + GPUI 源码构建原生与网页界面。",
            "K builds memory-safe systems with a 100% self-hosted compiler, KStack schedules multi-cloud GPUs, Kfik routes edge & AI traffic, KRun isolates workloads in hardware microVMs, KStudio is our native GPUI IDE, KWork is the coding-agent desktop, and KUI builds native and web UI from one Rust + GPUI codebase."
        ),
        explore = svg::action_content(tr(en, "浏览核心产品", "Explore products")),
        open_kui = tr(en, "进入 KUI 组件站", "Open KUI"),
        read_docs = tr(en, "产品文档", "Documentation"),
        h1_hint = tr(
            en,
            "向下查看 KStack、KStudio、KWork、KUI、K 语言、KRun 与 Kfik",
            "Inspect KStack, KStudio, KWork, KUI, K, KRun, and Kfik"
        ),
        h1_body = tr(
            en,
            "可拖拽旋转每款产品的三维模型，鼠标移上去时小 Bot 会跳进模型。",
            "Drag any 3D model to orbit. Hovering sends the companion bot straight into the model."
        ),
        h2_hint = if en {
            format!("Open KUI: {count} desktop & WebAssembly GPUI controls")
        } else {
            format!("打开 KUI：{count} 个跨桌面与 Web 的 GPUI 组件")
        },
        h3_hint = tr(
            en,
            "查看全部七款核心产品文档与架构说明",
            "Browse documentation for all seven core products"
        ),
        dock = hero_command_dock(en),
        flip_hint = hero_flip_hint(en),
    );

    // Section 2: Seven Core Products (#products)
    let family = format!(
        r##"<section class="kense-section kense-opening-anchor" id="products" aria-labelledby="kense-family-title">
  <div class="kense-opening-backdrop" aria-hidden="true"></div>
  <div class="kense-shell">
    <div class="kense-section-head kense-section-head--center kense-reveal">
      <h2 id="kense-family-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kense-family">
      <article class="kense-family-item" id="products-kstack" data-family-berth="kstack" data-solid-entrance="pending">
        <div class="kense-solid" data-kense-solid="runtime" aria-hidden="true">{f_runtime}<canvas width="760" height="570"></canvas></div>
        <div class="kense-family-copy kense-reveal">
          <h3>{h_kstack}</h3>
          <p>{p_kstack}</p>
          <p class="kense-family-detail">{d_kstack}</p>
          <div class="kense-family-links">
            <a class="kense-pill kense-pill--outline" href="{prefix}/docs/#kstack" data-product-badge="kstack" data-kense-hint="{hint_kstack}">{act_kstack}</a>
            <a class="kense-inline-link" href="{prefix}/#experience" data-kense-hint="{hint_kstack_demo}">{act_kstack_demo}</a>
          </div>
        </div>
      </article>
      <article class="kense-family-item kense-family-item--reverse" id="products-kstudio" data-family-berth="kstudio" data-solid-entrance="pending">
        <div class="kense-solid" data-kense-solid="studio" aria-hidden="true">{f_studio}<canvas width="760" height="570"></canvas></div>
        <div class="kense-family-copy kense-reveal">
          <h3>{h_kstudio}</h3>
          <p>{p_kstudio}</p>
          <p class="kense-family-detail">{d_kstudio}</p>
          <div class="kense-family-links">
            <a class="kense-pill kense-pill--outline" href="{prefix}/docs/#kstudio" data-product-badge="kstudio" data-kense-hint="{hint_kstudio}">{act_kstudio}</a>
            <a class="kense-inline-link" href="https://github.com/kense-labs/kstudio/releases" target="_blank" rel="noreferrer" data-kense-hint="{hint_kstudio_rel}">{act_kstudio_rel}</a>
            <a class="kense-inline-link" href="https://github.com/kense-labs/kstudio" target="_blank" rel="noreferrer" data-kense-hint="{hint_kstudio_gh}">GitHub</a>
          </div>
        </div>
      </article>
      <article class="kense-family-item" id="products-kwork" data-family-berth="kwork" data-solid-entrance="pending">
        <div class="kense-solid" data-kense-solid="agent" aria-hidden="true">{f_agent}<canvas width="760" height="570"></canvas></div>
        <div class="kense-family-copy kense-reveal">
          <h3>{h_kwork}</h3>
          <p>{p_kwork}</p>
          <p class="kense-family-detail">{d_kwork}</p>
          <div class="kense-family-links">
            <a class="kense-pill kense-pill--outline" href="{prefix}/kwork/" data-product-badge="kwork" data-kense-hint="{hint_kwork}">{act_kwork}</a>
            <a class="kense-inline-link" href="{prefix}/kwork/download/" data-kense-hint="{hint_kwork_dl}">{act_kwork_dl}</a>
            <a class="kense-inline-link" href="{prefix}/#experience-interface" data-kense-hint="{hint_kwork_demo}">{act_kwork_demo}</a>
          </div>
        </div>
      </article>
      <article class="kense-family-item kense-family-item--reverse" id="products-kui" data-family-berth="kui" data-solid-entrance="pending">
        <div class="kense-solid" data-kense-solid="ui" aria-hidden="true">{f_ui}<canvas width="760" height="570"></canvas></div>
        <div class="kense-family-copy kense-reveal">
          <h3>{h_kui}</h3>
          <p>{p_kui}</p>
          <p class="kense-family-detail">{d_kui}</p>
          <div class="kense-family-links">
            <a class="kense-pill kense-pill--outline" href="{prefix}/kui/" data-product-badge="kui" data-kense-hint="{hint_kui}">{act_kui}</a>
            <a class="kense-inline-link" href="{prefix}/kui/components/button/" data-kense-hint="{hint_comp}">{act_comp}</a>
            <a class="kense-inline-link" href="{prefix}/kui/docs/installation/" data-kense-hint="{hint_install}">{act_install}</a>
          </div>
        </div>
      </article>
      <article class="kense-family-item" id="products-klang" data-family-berth="klang" data-solid-entrance="pending">
        <div class="kense-solid" data-kense-solid="klang" aria-hidden="true">{f_klang}<canvas width="760" height="570"></canvas></div>
        <div class="kense-family-copy kense-reveal">
          <h3>{h_klang}</h3>
          <p>{p_klang}</p>
          <p class="kense-family-detail">{d_klang}</p>
          <div class="kense-family-links">
            <a class="kense-pill kense-pill--outline" href="{klang_url}" data-product-badge="klang" data-kense-hint="{hint_klang}">{act_klang}</a>
            <a class="kense-inline-link" href="{prefix}/#experience-klang" data-kense-hint="{hint_klang_demo}">{act_klang_demo}</a>
            <a class="kense-inline-link" href="https://github.com/kense-labs/klang" target="_blank" rel="noreferrer" data-kense-hint="{hint_klang_gh}">GitHub</a>
          </div>
        </div>
      </article>
      <article class="kense-family-item kense-family-item--reverse" id="products-krun" data-family-berth="krun" data-solid-entrance="pending">
        <div class="kense-solid" data-kense-solid="krun" aria-hidden="true">{f_krun}<canvas width="760" height="570"></canvas></div>
        <div class="kense-family-copy kense-reveal">
          <h3>{h_krun}</h3>
          <p>{p_krun}</p>
          <p class="kense-family-detail">{d_krun}</p>
          <div class="kense-family-links">
            <a class="kense-pill kense-pill--outline" href="{prefix}/docs/#krun" data-product-badge="krun" data-kense-hint="{hint_krun}">{act_krun}</a>
            <a class="kense-inline-link" href="{prefix}/#experience-sandbox" data-kense-hint="{hint_krun_demo}">{act_krun_demo}</a>
            <a class="kense-inline-link" href="https://github.com/kense-labs/krun" target="_blank" rel="noreferrer" data-kense-hint="{hint_krun_gh}">GitHub</a>
          </div>
        </div>
      </article>
      <article class="kense-family-item" id="products-kfik" data-family-berth="kfik" data-solid-entrance="pending">
        <div class="kense-solid" data-kense-solid="kfik" aria-hidden="true">{f_kfik}<canvas width="760" height="570"></canvas></div>
        <div class="kense-family-copy kense-reveal">
          <h3>{h_kfik}</h3>
          <p>{p_kfik}</p>
          <p class="kense-family-detail">{d_kfik}</p>
          <div class="kense-family-links">
            <a class="kense-pill kense-pill--outline" href="https://kense-labs.github.io/kfik/" data-product-badge="kfik" data-kense-hint="{hint_kfik}">{act_kfik}</a>
            <a class="kense-inline-link" href="{prefix}/docs/#kfik" data-kense-hint="{hint_kfik_doc}">{act_kfik_doc}</a>
            <a class="kense-inline-link" href="https://github.com/kense-labs/kfik" target="_blank" rel="noreferrer" data-kense-hint="{hint_kfik_gh}">GitHub</a>
          </div>
        </div>
      </article>
    </div>
  </div>
</section>"##,
        title = tr(en, "七款核心产品", "Seven core products"),
        desc = tr(
            en,
            "每款产品都能单独拿来解决具体问题；放在一起时，从底层系统编程语言与异构 GPU 集群一直连到你桌上的原生窗口。",
            "Each product solves a concrete job on its own, and fits cleanly with the others from systems code and rack-scale GPUs to your desktop."
        ),
        f_runtime = svg::solid_fallback("runtime"),
        h_kstack = tr(
            en,
            "KStack · 算力调度与模型服务平台",
            "KStack · GPU Scheduling & Model Serving"
        ),
        p_kstack = tr(
            en,
            "整个服务端连同中英双语 Web 控制台只有 40 MB 左右。一条命令就能把自有机房服务器、租用的公有云实例、私有云虚拟机以及已有 Kubernetes 集群并进同一个算力池；NVIDIA、AMD、昇腾、平头哥 PPU、海光与 Apple Silicon 可以在同一集群里混合调度，用卡时借出、空闲时归还。",
            "A single ~40 MB binary with an embedded bilingual web console. Pool bare-metal GPU servers, cloud instances, private VMs, and existing Kubernetes clusters together across NVIDIA, AMD, Ascend, PPU, Hygon, and Apple Silicon."
        ),
        d_kstack = tr(
            en,
            "内置 392 个模型、1,235 份真机跑通的启动配置。启动前先算清权重与 KV cache 显存占用、说明选卡原因；支持单卡多模型切分（dGPU）、多机张量并行与 PD 分离，统一提供兼容 OpenAI 的 /v1 接口。",
            "Ships 1,235 hardware-tested launch specs across 392 models. Estimates VRAM before launch, explains GPU selection, and supports single-card dGPU sharing, multi-node parallelism, and an OpenAI-compatible /v1 gateway."
        ),
        act_kstack = svg::action_content(tr(en, "了解 KStack", "About KStack")),
        hint_kstack = tr(
            en,
            "KStack：单机实测纳管跨 7 地域 1,000+ 台 GPU 节点",
            "KStack: tested across 1,000+ GPU nodes in 7 regions"
        ),
        act_kstack_demo = tr(en, "体验选卡面板", "Try placement demo"),
        hint_kstack_demo = tr(
            en,
            "在下方 GPUI 面板中查看显存估算与选卡过程",
            "Test VRAM estimation and GPU selection below"
        ),
        f_studio = svg::solid_fallback("studio"),
        h_kstudio = tr(
            en,
            "KStudio · 原生桌面代码编辑器与 K 语言 IDE",
            "KStudio · Native K Language IDE & Code Editor"
        ),
        p_kstudio = tr(
            en,
            "基于 Rust 与 GPUI 构建的原生桌面代码编辑器，融合熟悉的 VS Code 工作台、Bun 扩展宿主与 libghostty-vt 终端，不含微软遥测服务。打开 .k 与 .kcl 项目即可使用离线语法高亮、代码片段与自动发现 k.kcl 的 k lsp 语言服务，直接在命令面板完成检查、JIT 运行与可执行文件构建。",
            "A native desktop code editor built with Rust and GPUI on the VS Code workbench with a Bun extension host and libghostty-vt terminal—with zero Microsoft telemetry. Ships offline K & KCL highlighting, snippets, automatic k.kcl discovery for k lsp, and one-command check, JIT run, and executable builds."
        ),
        d_kstudio = tr(
            en,
            "默认内置 IntelliJ IDEA 快捷键（连按两次 Shift 快速打开、⇧⌘A 查找操作、Shift+F6 重命名）、Material 文件图标与 Fira Code 字体，并自带 Kotlin、Zig、Elixir 高亮及英文加 13 种离线界面语言包。",
            "Includes IntelliJ IDEA keybindings (Double Shift, ⇧⌘A, ⇧⌘O, Shift+F6), Material file icons, Fira Code, built-in Kotlin/Zig/Elixir highlighting, and English plus 13 offline language packs."
        ),
        act_kstudio = svg::action_content(tr(en, "了解 KStudio", "About KStudio")),
        hint_kstudio = tr(
            en,
            "KStudio：Rust + GPUI 原生桌面 IDE，支持 K/KCL 与 13 种离线语言包",
            "KStudio: native Rust + GPUI IDE with K/KCL & 13 offline language packs"
        ),
        act_kstudio_rel = tr(en, "下载发行版", "Releases"),
        hint_kstudio_rel = tr(
            en,
            "查看 KStudio 最新 macOS 签名发行包与更新记录",
            "Download latest KStudio releases on GitHub"
        ),
        hint_kstudio_gh = tr(
            en,
            "查看 kense-labs/kstudio 源码与构建指南",
            "Inspect kense-labs/kstudio source and build guide"
        ),
        f_agent = svg::solid_fallback("agent"),
        h_kwork = tr(
            en,
            "KWork · 桌面 Agent 工作台",
            "KWork · Desktop Agent Workbench"
        ),
        p_kwork = tr(
            en,
            "日常跑任务、写代码用的桌面 Agent 客户端，界面用 KUI 与 GPUI 写成。按本地项目目录归档对话与历史，可接入 DeepSeek、OpenAI、OpenRouter 或本地模型服务，在输入框旁随时切换模型与推理档位。",
            "A desktop client for everyday agent tasks, built with KUI and GPUI. Organize sessions by workspace, connect DeepSeek, OpenAI, OpenRouter, or local endpoints, and switch models or reasoning effort inline."
        ),
        d_kwork = tr(
            en,
            "任务执行过程中的每一次工具调用与返回结果都一目了然，涉及写入或执行命令时弹出单次确认；周期性的巡检、整理与构建可以直接设为定时任务，跑完自动投递回会话。",
            "Inspect every tool call and output in real time, approve sensitive actions one by one, and turn recurring checks or builds into scheduled tasks delivered straight back to your workspace."
        ),
        act_kwork = svg::action_content(tr(en, "进入 KWork 官网", "Explore KWork")),
        hint_kwork = tr(
            en,
            "打开 KWork 官网：下载客户端、体验多智能体与原生 Office",
            "Open KWork site: download app, multi-agent harness & Office"
        ),
        act_kwork_dl = tr(en, "下载客户端", "Download app"),
        hint_kwork_dl = tr(
            en,
            "前往 KWork 下载页获取 macOS 安装包与 Kar CLI（Windows / Linux 开发中）",
            "Download KWork for macOS & Kar CLI (Windows & Linux in development)"
        ),
        act_kwork_demo = tr(en, "体验工作台", "Try workbench"),
        hint_kwork_demo = tr(
            en,
            "在下方 GPUI 面板中体验工具单次确认流程",
            "Test single-use tool approvals in the GPUI panel"
        ),
        f_ui = svg::solid_fallback("ui"),
        h_kui = tr(
            en,
            "KUI · 跨桌面与 Web 的 GPUI 组件库",
            "KUI · Cross-Platform GPUI Component Library"
        ),
        p_kui = tr(
            en,
            "一套 Rust 组件源码，同时编译运行在 macOS、Windows、Linux 原生桌面与浏览器 WebAssembly 中，不用把同一套界面用前端框架重写第二遍。底层交互状态与视觉主题清晰分开，网页上点按预览的就是实际装进工程里的代码。",
            "One Rust component codebase running natively on macOS, Windows, and Linux as well as WebAssembly in the browser, without maintaining a separate web UI fork. What you interact with in the gallery is the exact source you ship."
        ),
        d_kui = if en {
            format!(
                "Includes {count} components and full application screen templates. Add kense-kui via Cargo or copy individual component source into your repo with kui add."
            )
        } else {
            format!(
                "内置 {count} 个基础控件、复杂交互组件与完整应用页面模板。既可以通过 Cargo 作为库引入，也可以用 kui add 把所需源码直接拷进仓库自由定制。"
            )
        },
        act_kui = svg::action_content(tr(en, "进入 KUI 组件站", "Open KUI")),
        act_comp = if en {
            format!("Browse {count} components")
        } else {
            format!("浏览 {count} 个组件")
        },
        hint_kui = tr(
            en,
            "打开 KUI 产品站与实时画廊",
            "Open KUI product site & live gallery"
        ),
        hint_comp = tr(
            en,
            "直接在浏览器里点按试用全部 GPUI 组件",
            "Try all GPUI components live in the browser"
        ),
        act_install = tr(en, "安装说明", "Installation"),
        hint_install = tr(
            en,
            "查看 Cargo 引入与 kui add 源码安装步骤",
            "Read Cargo dependency and kui add setup steps"
        ),
        f_klang = svg::solid_fallback("klang"),
        h_klang = tr(
            en,
            "K 语言 · 100% 自举的内存安全系统编程语言",
            "K · Self-Hosted Memory-Safe Systems Language"
        ),
        p_klang = tr(
            en,
            "面向操作系统组件、云服务与 AI 基础设施设计的系统编程语言（命令行 k，源文件 .k）。编译器已 100% 使用 K 自举并通过三阶段不动点验证，全仓零 C++ 依赖；编译期检查引用生命周期并消除可证明安全的边界检查，局部可增长值在作用域退出即回收，没有垃圾回收停顿。",
            "A systems programming language for OS components, cloud services, and AI infrastructure (CLI k, .k source). Its compiler is 100% self-hosted in K through a 3-stage byte-identical bootstrap with zero C++ dependencies, checking reference lifetimes at compile time with scope-exit data stacks and zero GC pauses."
        ),
        d_klang = tr(
            en,
            "共享检查器覆盖本机 C 后端、WASI WebAssembly、TinyCC 进程内运行与 Apple Silicon 原生 AArch64 Mach-O 后端，并配可选纯 K Cordis 微内核；围绕 K 已沉淀 401 个核验实验库及 KBoot、K3s、KNix 等工程项目。",
            "One checker drives native C, WASI WebAssembly, in-process TinyCC, and an experimental pure-K Apple Silicon AArch64 Mach-O backend alongside the optional pure-K Cordis microkernel—powering 401 verified K libraries plus KBoot, K3s, and KNix."
        ),
        klang_url = klang_site(en),
        act_klang = svg::action_content(tr(en, "访问 K 语言站点", "Explore K Language")),
        hint_klang = tr(
            en,
            "打开 K 语言官网：架构图解、交互教程、语言参考与性能基准",
            "Open K language site: architecture, tutorial, reference & benchmarks"
        ),
        act_klang_demo = tr(en, "体验编译检查面板", "Try compiler demo"),
        hint_klang_demo = tr(
            en,
            "在下方 GPUI 面板中体验生命周期检查与多目标编译",
            "Test lifetime checks and target selection in the GPUI panel"
        ),
        hint_klang_gh = tr(
            en,
            "查看 kense-labs/klang 自举编译器与运行时仓库",
            "Inspect kense-labs/klang self-hosted compiler source on GitHub"
        ),
        f_krun = svg::solid_fallback("krun"),
        h_krun = tr(
            en,
            "KRun · 跨平台微虚拟机沙箱运行时",
            "KRun · Cross-Platform MicroVM Sandbox Runtime"
        ),
        p_krun = tr(
            en,
            "基于 Rust 与 libkrun 构建的硬件隔离 Linux 微虚拟机沙箱（v1.4.0），Windows x86_64（WHP）、macOS Apple Silicon（HVF）、Linux x86_64 与 Linux aarch64（KVM）四端均已核心 GA——零 WSL、零 Docker Desktop、零虚拟网卡驱动。冷启动低至 153 ms（预热后 10–34 ms），16 槽位 cgroup2 暖池延迟约 1.0–1.3 ms P50。",
            "A hardware-isolated Linux microVM sandbox runtime in Rust built on libkrun (v1.4.0), Core GA across Windows x86_64 (WHP), macOS Apple Silicon (HVF), Linux x86_64, and Linux aarch64 (KVM)—with zero WSL, Docker Desktop, or virtual network drivers. Cold boot starts at 153 ms (10–34 ms prewarmed) with 1.0–1.3 ms P50 execution in a 16-slot cgroup2 warm pool."
        ),
        d_krun = tr(
            en,
            "内置纯 Rust smoltcp 巨帧 NAT、防 DNS 重绑定与 DoT 防火墙，以及高达 2.2 GB/s 的二进制 FUSE-over-vsock 工作区挂载；提供零依赖 Rust / TypeScript / Python SDK、E2B 与 DeepSeek Harness 适配器，经 9 份 TLA+ 规约（43/43 变异命中）与 31 项 Kani 证明形式化验证。",
            "Ships pure-Rust smoltcp jumbo-frame NAT with DNS-rebinding & DoT firewalling, up to 2.2 GB/s binary FUSE-over-vsock workspaces, zero-dependency Rust/TypeScript/Python SDKs, E2B and DeepSeek Harness adapters, and formal verification across 9 TLA+ specs (43/43 mutants) and 31 Kani proofs."
        ),
        act_krun = svg::action_content(tr(en, "了解 KRun", "About KRun")),
        hint_krun = tr(
            en,
            "KRun v1.4.0：WHP / HVF / KVM 四端核心 GA 硬件隔离微虚拟机沙箱",
            "KRun v1.4.0: Core GA hardware-isolated microVMs on WHP, HVF & KVM"
        ),
        act_krun_demo = tr(en, "查看沙箱面板", "Try sandbox panel"),
        hint_krun_demo = tr(
            en,
            "在下方 GPUI 面板中查看 KRun 微虚拟机与隔离执行状态",
            "Inspect KRun MicroVMs & isolated runners in the live GPUI panel"
        ),
        hint_krun_gh = tr(
            en,
            "查看 kense-labs/krun 源码与 v1.4.0 发行归档",
            "Inspect kense-labs/krun source & v1.4.0 releases on GitHub"
        ),
        f_kfik = svg::solid_fallback("kfik"),
        h_kfik = tr(
            en,
            "Kfik · Kense OS 公共流量与 AI 网关",
            "Kfik · Public Traffic & AI Gateway"
        ),
        p_kfik = tr(
            en,
            "Kense OS 的公共流量入口与 AI 原生网关。单一 Rust 可执行文件同时提供数据面与控制面，原生支持 HTTP、gRPC、WebSocket、SSE、TCP 与 UDP 路由；单机模式读取本地 ACL 配置即可启动，托管模式下原子校验并热切换策略快照。",
            "The public traffic entry point and AI gateway for Kense OS. One Rust binary delivers both data and control planes across HTTP, gRPC, WebSocket, SSE, TCP, and UDP—serving local ACL routes standalone or atomically validating and applying managed policy snapshots."
        ),
        d_kfik = tr(
            en,
            "在边缘校验 Kense Key 并为目标服务签发短时效凭据，经 mTLS 身份认证路由至 KStack 模型推理副本；内置 control、registry、witness 与 recovery 子命令，覆盖租户限流、MCP / A2A JSON-RPC 与用量审计回执。",
            "Validates Kense Keys at the edge and issues short-lived scoped credentials over mTLS to KStack model replicas, with built-in control, registry, witness, and recovery subcommands, shared rate limiting, MCP & A2A JSON-RPC support, and idempotent usage receipts."
        ),
        act_kfik = svg::action_content(tr(en, "访问 Kfik 站点", "Open Kfik")),
        hint_kfik = tr(
            en,
            "打开 Kfik 官网与 Linux 一键安装脚本",
            "Open Kfik site and Linux installer"
        ),
        act_kfik_doc = tr(en, "产品说明", "Overview"),
        hint_kfik_doc = tr(
            en,
            "在文档中心查看 Kfik 与 KStack MaaS 配合说明",
            "Read Kfik & KStack MaaS overview in Docs"
        ),
        hint_kfik_gh = tr(
            en,
            "查看 kense-labs/kfik 源码、ACL 配置与部署指南",
            "Inspect kense-labs/kfik source, ACL config & deployment guides"
        ),
    );

    // Section 3: Interactive Live GPUI Studio Panel (#experience)
    let experience = format!(
        r##"<section class="kense-section kense-section--panel" id="experience" aria-labelledby="kense-exp-title">
  <div class="kense-shell">
    <div class="kense-section-head kense-section-head--center kense-reveal">
      <h2 id="kense-exp-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kense-tabs kense-reveal" data-kense-tabs role="tablist" aria-label="{tablist_label}">
      <span class="kense-tab-indicator" data-kense-tab-indicator aria-hidden="true"></span>
      {tab_gw}
      {tab_sb}
      {tab_ui}
      {tab_klang}
    </div>
    <div class="kense-exp-stage kense-reveal">
      <div class="kense-exp-copy-stack">
        <div id="experience-gateway" class="kense-exp-copy is-active" role="tabpanel" aria-labelledby="kense-tab-gateway" data-kense-panel="gateway" data-gpui-story="kense-gateway">
          <div class="kense-exp-copy-head">
            <div class="kense-exp-copy-lead">
              <h3>{gw_h}</h3>
              <p>{gw_p}</p>
            </div>
            <a class="kense-pill kense-pill--solid" href="{prefix}/docs/#kstack" data-product-badge="kstack" data-kense-hint="{gw_hint}">{gw_cta}</a>
          </div>
          <ul class="kense-exp-points">
            <li><p>{gw_b1}</p></li>
            <li><p>{gw_b2}</p></li>
            <li><p>{gw_b3}</p></li>
          </ul>
        </div>
        <div id="experience-sandbox" class="kense-exp-copy" role="tabpanel" aria-labelledby="kense-tab-sandbox" data-kense-panel="sandbox" data-gpui-story="kense-sandbox" hidden>
          <div class="kense-exp-copy-head">
            <div class="kense-exp-copy-lead">
              <h3>{sb_h}</h3>
              <p>{sb_p}</p>
            </div>
            <a class="kense-pill kense-pill--solid" href="{prefix}/docs/#krun" data-product-badge="krun" data-kense-hint="{sb_hint}">{sb_cta}</a>
          </div>
          <ul class="kense-exp-points">
            <li><p>{sb_b1}</p></li>
            <li><p>{sb_b2}</p></li>
            <li><p>{sb_b3}</p></li>
          </ul>
        </div>
        <div id="experience-interface" class="kense-exp-copy" role="tabpanel" aria-labelledby="kense-tab-interface" data-kense-panel="interface" data-gpui-story="kense-workbench" hidden>
          <div class="kense-exp-copy-head">
            <div class="kense-exp-copy-lead">
              <h3>{ui_h}</h3>
              <p>{ui_p}</p>
            </div>
            <a class="kense-pill kense-pill--solid" href="{prefix}/kwork/" data-product-badge="kwork" data-kense-hint="{ui_hint}">{ui_cta}</a>
          </div>
          <ul class="kense-exp-points">
            <li><p>{ui_b1}</p></li>
            <li><p>{ui_b2}</p></li>
            <li><p>{ui_b3}</p></li>
          </ul>
        </div>
        <div id="experience-klang" class="kense-exp-copy" role="tabpanel" aria-labelledby="kense-tab-klang" data-kense-panel="klang" data-gpui-story="kense-klang" hidden>
          <div class="kense-exp-copy-head">
            <div class="kense-exp-copy-lead">
              <h3>{kl_h}</h3>
              <p>{kl_p}</p>
            </div>
            <a class="kense-pill kense-pill--solid" href="{kl_url}" data-product-badge="klang" data-kense-hint="{kl_hint}">{kl_cta}</a>
          </div>
          <ul class="kense-exp-points">
            <li><p>{kl_b1}</p></li>
            <li><p>{kl_b2}</p></li>
            <li><p>{kl_b3}</p></li>
          </ul>
        </div>
      </div>
      <div class="kense-exp-media" data-kense-gpui-slot data-active-story="kense-gateway" data-locale="{locale}">
        <div class="kense-gpui-shell">
          <div class="kense-gpui-poster" aria-hidden="true"></div>
          <iframe allow="clipboard-write" class="rust-story kense-gpui-frame" data-kense-gpui-frame data-story="kense-gateway" data-story-key="kense-gateway" data-lang="{locale}" aria-label="{gpui_label}" data-src="{gpui_src}"></iframe>
        </div>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "直接在网页里点按试试真实的 GPUI 界面",
            "Try real Kense product interfaces right in your browser"
        ),
        desc = tr(
            en,
            "下方不是静态截图，而是编译成 WebAssembly 实时运行的真实产品界面。切换选项卡或直接点击窗口内的会话、算力节点、远程终端与编译器控件即可交互。",
            "Below is not a static screenshot—each window is a real Kense product workspace compiled to WebAssembly with Rust + GPUI. Switch tabs or interact directly with nodes, terminals, diffs, and compiler checks."
        ),
        tablist_label = tr(en, "核心产品交互演示", "Interactive product scenarios"),
        gpui_label = tr(en, "实时 GPUI 交互面板", "Live GPUI interactive panel"),
        tab_gw = button(
            &format!(
                r#"id="kense-tab-gateway" class="kense-tab is-active" role="tab" aria-selected="true" aria-controls="experience-gateway" data-kense-tab="gateway" data-gpui-story="kense-gateway" data-kense-hint="{}""#,
                tr(
                    en,
                    "切换至 KStack 显存估算与异构选卡工作台",
                    "Switch to KStack VRAM estimate & GPU placement console"
                )
            ),
            tr(en, "KStack 算力控制台", "KStack Console")
        ),
        tab_sb = button(
            &format!(
                r#"id="kense-tab-sandbox" class="kense-tab" role="tab" aria-selected="false" tabindex="-1" aria-controls="experience-sandbox" data-kense-tab="sandbox" data-gpui-story="kense-sandbox" data-kense-hint="{}""#,
                tr(
                    en,
                    "切换至 KRun 硬件微虚拟机与隔离执行面板",
                    "Switch to KRun hardware MicroVM & sandbox execution panel"
                )
            ),
            tr(en, "KRun 沙箱执行", "KRun Sandboxes")
        ),
        tab_ui = button(
            &format!(
                r#"id="kense-tab-interface" class="kense-tab" role="tab" aria-selected="false" tabindex="-1" aria-controls="experience-interface" data-kense-tab="interface" data-gpui-story="kense-workbench" data-kense-hint="{}""#,
                tr(
                    en,
                    "切换至 KWork 桌面会话、离线听写与 Git Diff 审阅工作台",
                    "Switch to KWork workspace, offline dictation & Git diff review"
                )
            ),
            tr(en, "KWork 桌面工作台", "KWork Workbench")
        ),
        tab_klang = button(
            &format!(
                r#"id="kense-tab-klang" class="kense-tab" role="tab" aria-selected="false" tabindex="-1" aria-controls="experience-klang" data-kense-tab="klang" data-gpui-story="kense-klang" data-kense-hint="{}""#,
                tr(
                    en,
                    "切换至 K 语言生命周期检查与多目标构建工作台",
                    "Switch to K lifetime verification & target build studio"
                )
            ),
            tr(en, "K 语言编译验证", "K Compiler")
        ),
        gw_h = tr(
            en,
            "先算清显存开销，再把模型放到合适的卡上",
            "Estimate memory upfront, then place each model on the right GPU"
        ),
        gw_p = tr(
            en,
            "不用反复猜启动参数。KStack 在拉起引擎前先估算权重、KV cache 与运行时开销，挑出匹配的加速卡并给出其余节点被排除的具体原因。",
            "No guessing engine flags by trial and error. KStack calculates weight, KV cache, and runtime memory before launch, picks matching GPUs, and explains why other cards were skipped."
        ),
        gw_b1 = tr(
            en,
            "NVIDIA、AMD、昇腾、平头哥 PPU、海光与 Apple Silicon 同池混部",
            "Mix NVIDIA, AMD, Ascend, PPU, Hygon, and Apple Silicon in one pool"
        ),
        gw_b2 = tr(
            en,
            "支持 dGPU 显存切分与休眠轮换，让多个模型安全共用一张卡",
            "Share a single card across models with dGPU quotas and sleep/wake"
        ),
        gw_b3 = tr(
            en,
            "统一暴露 /v1 兼容网关，自带按令牌统计与压测工具",
            "OpenAI-compatible /v1 gateway with per-key token accounting & benchmarks"
        ),
        gw_cta = svg::action_content(tr(en, "查看 KStack 详情", "About KStack")),
        gw_hint = tr(
            en,
            "查看 KStack 支持的模型与硬件范围",
            "Read KStack hardware & model specs"
        ),
        sb_h = tr(
            en,
            "把任务放进硬件隔离微虚拟机，毫秒级暖池跑完",
            "Run tasks inside hardware-isolated MicroVMs in milliseconds"
        ),
        sb_p = tr(
            en,
            "KRun 直接基于 WHP / HVF / KVM 启动独立 Linux 微虚拟机，无需 Docker 或 WSL；每个作业独占 cgroup2 暖池槽位与用户态防火墙，空闲自动冻结，恢复即接续现场。",
            "KRun boots sealed Linux microVMs directly on WHP, HVF, and KVM without Docker or WSL. Every job gets its own cgroup2 warm-pool slot and userspace firewall, pausing cleanly when idle."
        ),
        sb_b1 = tr(
            en,
            "Windows WHP、macOS HVF、Linux x64 与 ARM64 KVM 四端核心 GA，153 ms 冷启动",
            "Core GA across Windows WHP, macOS HVF, and Linux x64/ARM64 KVM with 153 ms cold boot"
        ),
        sb_b2 = tr(
            en,
            "16 槽位 cgroup2 暖池约 1.2 ms 调度延迟，FUSE-over-vsock 读速最高 2.2 GB/s",
            "16-slot cgroup2 warm pool (~1.2 ms P50) with up to 2.2 GB/s binary FUSE-over-vsock"
        ),
        sb_b3 = tr(
            en,
            "默认拦截宿主机私钥目录与 DNS 重绑定，经 9 份 TLA+ 与 31 项 Kani 证明验证",
            "Blocks host secret paths & DNS rebinding; verified by 9 TLA+ specs and 31 Kani proofs"
        ),
        sb_cta = svg::action_content(tr(en, "查看 KRun 详情", "About KRun")),
        sb_hint = tr(
            en,
            "查看 KRun v1.4.0 架构、SDK 与形式化验证说明",
            "Read KRun v1.4.0 architecture, SDKs, and formal verification"
        ),
        ui_h = tr(
            en,
            "会话、离线听写与 Git Diff 审阅同屏协作",
            "Conversations, offline dictation, and Git diff review in one workspace"
        ),
        ui_p = tr(
            en,
            "KWork 基于 KUI 构建原生桌面工作台：左侧切换本地目录会话与 Git 改动，中间流式对话并支持本地 Whisper 离线语音听写，右侧同屏审阅代码变更并一键起草审查。",
            "KWork is built on KUI as a native desktop workbench: browse workspace chats on the left, stream agent turns with offline Whisper dictation in the center, and review unified Git diffs side by side."
        ),
        ui_b1 = tr(
            en,
            "三栏桌面工作区：会话收件箱、结构化对话流与行级 Git Diff 同屏对照",
            "Three-pane desktop layout uniting chat inbox, structured turns, and unified Git diffs"
        ),
        ui_b2 = tr(
            en,
            "内置本地 Whisper 离线语音听写、Kantor 表格协同与多智能体运行时切换",
            "Built-in local Whisper dictation, Kantor spreadsheet sync, and runtime switcher"
        ),
        ui_b3 = tr(
            en,
            "界面全部由 KUI 组件渲染，同一套源码同时编译桌面端与 WebAssembly",
            "Every control is built with KUI and compiles from one source to desktop and WebAssembly"
        ),
        ui_cta = svg::action_content(tr(en, "进入 KWork 官网", "Open KWork site")),
        ui_hint = tr(
            en,
            "打开 KWork 官网并下载原生桌面客户端",
            "Open the KWork official site and download the desktop app"
        ),
        kl_h = tr(
            en,
            "100% K 自举编译器，编译期查清生命周期输出本机与 WASI",
            "100% self-hosted K compiler for native C, WASI, TinyCC & AArch64"
        ),
        kl_p = tr(
            en,
            "K 编译器已 100% 使用 K 自举且全仓零 C++ 依赖；局部可增长值放在地址稳定的数据栈上，作用域退出即回收，同一份检查结果覆盖本机 C、WASI、TinyCC 与 Apple Silicon 原生 AArch64 Mach-O。",
            "100% self-hosted in K with zero C++ dependencies. Growable local values live on address-stable data stacks reclaimed at scope exit, feeding native C, WASI, TinyCC, and AArch64 Mach-O."
        ),
        kl_b1 = tr(
            en,
            "三阶段逐字节不动点自举，编译期验证引用根、所有权转移与跨 await 存活值",
            "3-stage byte-identical self-host; checks reference roots, ownership & await lifetimes"
        ),
        kl_b2 = tr(
            en,
            "结合控制流与别名分析证明并消除边界检查（checkfree），直接对接 C ABI",
            "Proves checkfree bounds elimination and links directly with native C ABIs"
        ),
        kl_b3 = tr(
            en,
            "可选 100% 纯 K Cordis 微内核，配套 401 个核验 K 生态库及 KBoot / K3s / KNix",
            "Optional 100% pure-K Cordis microkernel plus 401 verified K libraries, KBoot, K3s & KNix"
        ),
        kl_url = klang_site(en),
        kl_cta = svg::action_content(tr(en, "访问 K 语言站点", "Open K Language")),
        kl_hint = tr(
            en,
            "打开 K 语言官网查看架构、语法规范与性能基准",
            "Open K language docs, spec, and benchmarks"
        ),
    );

    // Section 4: Borderless Porcelain Plinth Bento + 3D Bot-Fusion Sculptures (#capabilities)
    let capabilities = format!(
        r##"<section class="kense-section" id="capabilities" aria-labelledby="kense-cap-title">
  <div class="kense-shell">
    <div class="kense-section-head kense-section-head--center kense-reveal">
      <h2 id="kense-cap-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kense-bento" data-kense-bento>
      <article class="kense-bento-card kense-bento-card--wide" data-kense-tilt data-solid-entrance="pending">
        <div class="kense-tilt-surface" data-kense-tilt-surface>
          <div class="kense-bento-art">{r1}</div>
          <h3>{c1_h}</h3>
          <p>{c1_p}</p>
        </div>
      </article>
      <article class="kense-bento-card" data-kense-tilt data-solid-entrance="pending">
        <div class="kense-tilt-surface" data-kense-tilt-surface>
          <div class="kense-bento-art">{r2}</div>
          <h3>{c2_h}</h3>
          <p>{c2_p}</p>
        </div>
      </article>
      <article class="kense-bento-card" data-kense-tilt data-solid-entrance="pending">
        <div class="kense-tilt-surface" data-kense-tilt-surface>
          <div class="kense-bento-art">{r3}</div>
          <h3>{c3_h}</h3>
          <p>{c3_p}</p>
        </div>
      </article>
      <article class="kense-bento-card kense-bento-card--wide-end" data-kense-tilt data-solid-entrance="pending">
        <div class="kense-tilt-surface" data-kense-tilt-surface>
          <div class="kense-bento-art">{r4}</div>
          <h3>{c4_h}</h3>
          <p>{c4_p}</p>
        </div>
      </article>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "少造概念，把工程细节做扎实",
            "Practical details that hold up in daily use"
        ),
        desc = tr(
            en,
            "把最容易踩坑的四件事提前处理好：算清显存再启动、硬件隔离失败关闭、边缘一次鉴权原子切换、一套界面源码通吃桌面与网页。",
            "Four everyday details handled properly: upfront VRAM math, fail-closed hardware isolation, atomic edge mTLS routing, and one UI codebase across desktop and web."
        ),
        r1 = svg::bento_relief("vault-chain"),
        c1_h = tr(
            en,
            "启动前先把显存账算清",
            "Know the VRAM math before launch"
        ),
        c1_p = tr(
            en,
            "KStack 部署前直接列出模型权重、KV cache 和推理引擎各自占多少显存，哪张卡合适、哪张卡为什么排掉写得明明白白，省去报错后再回头排查。",
            "Before starting any engine, KStack shows exact memory needs for weights, KV cache, and overhead, plus which GPUs matched and why others were skipped."
        ),
        r2 = svg::bento_relief("fail-closed"),
        c2_h = tr(
            en,
            "硬件隔离，越界直接失败关闭",
            "Hardware-isolated & fail-closed"
        ),
        c2_p = tr(
            en,
            "自动执行的任务跑在 KRun 硬件隔离微虚拟机沙箱里，基于 WHP / HVF / KVM、cgroup2 与 smoltcp 防火墙严格隔开宿主机密钥；策略不满足时直接失败关闭，经 9 份 TLA+ 与 31 项 Kani 验证。",
            "Automated workloads run inside KRun hardware microVMs on WHP, HVF, and KVM with cgroup2 and smoltcp firewalling—failing closed when policy fails, verified by 9 TLA+ specs and 31 Kani proofs."
        ),
        r3 = svg::bento_relief("release-primitive"),
        c3_h = tr(
            en,
            "边缘一次鉴权，原子下发快照",
            "Edge auth once, atomic snapshots"
        ),
        c3_p = tr(
            en,
            "Kfik 在边缘校验 Kense Key 并签发短时效 mTLS 凭据直通 KStack 模型副本，主密钥绝不进入后端与沙箱；托管路由快照原子校验生效，不中断在线 HTTP / gRPC / SSE / MCP 流。",
            "Kfik validates Kense Keys once at the edge and issues short-lived mTLS credentials to KStack replicas—primary keys never enter backends or sandboxes, and policy snapshots apply atomically."
        ),
        r4 = svg::bento_relief("dual-runtime"),
        c4_h = tr(
            en,
            "一套 Rust 界面跑通桌面与网页",
            "One Rust UI across desktop and web"
        ),
        c4_p = if en {
            format!(
                "KUI, KStudio, and KWork share the same GPUI foundation: {count} controls written once in Rust and compiled to native desktop apps and browser WebAssembly."
            )
        } else {
            format!(
                "KUI、KStudio 与 KWork 共用同一套 Rust + GPUI 基础，{count} 个组件写一次即可编译成三端原生桌面程序与浏览器 WebAssembly 预览。"
            )
        },
    );

    // Section 5: Clean Product Collaboration Diagram + 4-Step Workflow (#architecture)
    let architecture = format!(
        r##"<section class="kense-section" id="architecture" aria-labelledby="kense-arch-title">
  <div class="kense-shell">
    <div class="kense-section-head kense-section-head--center kense-reveal">
      <h2 id="kense-arch-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kense-ecosystem kense-reveal" data-kense-flow role="group" aria-label="{eco_label}">
      <div class="kense-eco-labels" aria-hidden="true"><span>{left_lbl}</span><span>{right_lbl}</span></div>
      <div class="kense-eco-graph">
        <div class="kense-eco-col kense-eco-agents">
          <p class="kense-eco-mobile-label">{left_lbl}</p>
          <article class="kense-eco-card" data-product-badge="kstudio">
            <div class="kense-eco-card-head"><span class="kense-eco-icon">{ico_studio}</span><h3>{l1_h}</h3></div>
            <p class="kense-eco-tags">Rust · GPUI · K &amp; KCL · IDEA Keymap</p>
            <p class="kense-eco-note">{l1_n}</p>
          </article>
          <article class="kense-eco-card" data-product-badge="kwork">
            <div class="kense-eco-card-head"><span class="kense-eco-icon">{ico_work}</span><h3>{l2_h}</h3></div>
            <p class="kense-eco-tags">Kar · Git Diff · Offline Whisper · Office</p>
            <p class="kense-eco-note">{l2_n}</p>
          </article>
          <article class="kense-eco-card" data-product-badge="kui">
            <div class="kense-eco-card-head"><span class="kense-eco-icon">{ico_ui}</span><h3>{l3_h}</h3></div>
            <p class="kense-eco-tags">Rust · GPUI · Desktop + WebAssembly</p>
            <p class="kense-eco-note">{l3_n}</p>
          </article>
        </div>
        {conn_left}
        <div class="kense-eco-core-wrap">
          <div class="kense-eco-core">
            <span class="kense-eco-core-mark">{ico_kstack}</span>
            <strong>Kense</strong>
            <span>{core_sub}</span>
            <small>SSH · mTLS · Cordis · /v1</small>
          </div>
        </div>
        {conn_right}
        <div class="kense-eco-col kense-eco-supply">
          <p class="kense-eco-mobile-label">{right_lbl}</p>
          <article class="kense-eco-card" data-product-badge="kfik">
            <div class="kense-eco-card-head"><span class="kense-eco-icon">{ico_kfik_card}</span><h3>{r_kfik_h}</h3></div>
            <p class="kense-eco-tags">HTTP · gRPC · WS · MCP · mTLS</p>
            <p class="kense-eco-note">{r_kfik_n}</p>
            <a class="kense-inline-action" href="https://kense-labs.github.io/kfik/" data-product-badge="kfik">{r_kfik_cta}</a>
          </article>
          <article class="kense-eco-card" data-product-badge="kstack">
            <div class="kense-eco-card-head"><span class="kense-eco-icon">{ico_kstack_card}</span><h3>{r1_h}</h3></div>
            <p class="kense-eco-tags">NVIDIA · AMD · Ascend · PPU · Hygon · Apple</p>
            <p class="kense-eco-note">{r1_n}</p>
            <a class="kense-inline-action" href="{prefix}/docs/#kstack" data-product-badge="kstack">{r1_cta}</a>
          </article>
          <article class="kense-eco-card" data-product-badge="krun">
            <div class="kense-eco-card-head"><span class="kense-eco-icon">{ico_krun_card}</span><h3>{r_krun_h}</h3></div>
            <p class="kense-eco-tags">WHP · HVF · KVM x64/ARM64 · 1.2 ms</p>
            <p class="kense-eco-note">{r_krun_n}</p>
            <a class="kense-inline-action" href="{prefix}/docs/#krun" data-product-badge="krun">{r_krun_cta}</a>
          </article>
          <article class="kense-eco-card" data-product-badge="klang">
            <div class="kense-eco-card-head"><span class="kense-eco-icon">{ico_klang_card}</span><h3>{r_klang_h}</h3></div>
            <p class="kense-eco-tags">.k · 100% Self-Hosted · 0 C++ · Native</p>
            <p class="kense-eco-note">{r_klang_n}</p>
            <a class="kense-inline-action" href="{r_klang_href}" data-product-badge="klang">{r_klang_cta}</a>
          </article>
        </div>
      </div>
    </div>
    <div class="kense-transaction kense-reveal" data-kense-flow>
      <h3 class="kense-transaction-title">{proc_title}</h3>
      <div class="kense-process">
        <div class="kense-process-timeline" aria-hidden="true"><span class="kense-process-runner"><span class="kense-process-arrow"></span></span></div>
        <ol class="kense-process-steps">
          <li><span class="kense-process-node" style="--process-delay:0s" aria-hidden="true"></span><h4>{s1_h}</h4><p>{s1_p}</p></li>
          <li><span class="kense-process-node" style="--process-delay:1.7s" aria-hidden="true"></span><h4>{s2_h}</h4><p>{s2_p}</p></li>
          <li><span class="kense-process-node" style="--process-delay:3.4s" aria-hidden="true"></span><h4>{s3_h}</h4><p>{s3_p}</p></li>
          <li><span class="kense-process-node" style="--process-delay:5.1s" aria-hidden="true"></span><h4>{s4_h}</h4><p>{s4_p}</p></li>
        </ol>
      </div>
    </div>
  </div>
</section>"##,
        title = tr(en, "七款产品如何分工配合", "How the products fit together"),
        desc = tr(
            en,
            "桌面端用 KStudio 编写与调试 K 项目、用 KWork 驱动编程 Agent 工作台，界面由 KUI 构建；外部请求经 Kfik 网关鉴权并经 mTLS 路由至 KStack 算力池，执行环境由 KRun 微虚拟机隔离，底层系统与生态库用 K 语言编写。",
            "Write and debug K code in KStudio and run coding-agent workflows in KWork, built with KUI; route edge traffic through Kfik over mTLS into KStack GPU pools, isolate workloads in KRun microVMs, and build systems in K."
        ),
        eco_label = tr(
            en,
            "KStudio、KWork、KUI 与 Kfik、KStack、KRun、K 语言的配合关系",
            "How KStudio, KWork, KUI connect with Kfik, KStack, KRun, and K"
        ),
        left_lbl = tr(en, "桌面开发与跨端界面", "Desktop IDE, Agent & UI"),
        right_lbl = tr(
            en,
            "网关、算力、沙箱与系统语言",
            "Gateway, Compute, Sandbox & K"
        ),
        l1_h = tr(en, "KStudio · 原生代码编辑器", "KStudio · Native K IDE"),
        l1_n = tr(
            en,
            "基于 Rust + GPUI 与 RSCode，内置 K/KCL、k lsp、IDEA 快捷键与 13 种离线语言包",
            "Rust + GPUI desktop editor with K/KCL, k lsp, IDEA keymap, libghostty-vt & 13 language packs"
        ),
        l2_h = tr(
            en,
            "KWork · 桌面 Agent 工作台",
            "KWork · Coding Agent Desktop"
        ),
        l2_n = tr(
            en,
            "复用现有 CLI 订阅，集同屏 Git Diff、离线 Whisper 听写与原生 Office 于一体",
            "BYO CLI subscriptions with side-by-side Git diffs, offline Whisper dictation & Kantor Office"
        ),
        l3_h = tr(en, "KUI · 跨端组件库", "KUI · GPUI Component Kit"),
        l3_n = tr(
            en,
            "同一套 Rust 控件源码同时跑在原生桌面窗口与 Web 交互预览",
            "Shared Rust + GPUI controls powering native apps and browser previews"
        ),
        conn_left = svg::topology_connector(true),
        ico_studio = svg::product_emblem("kstudio"),
        ico_work = svg::product_emblem("kwork"),
        ico_ui = svg::product_emblem("kui"),
        ico_kstack = svg::product_emblem("kstack"),
        ico_kfik_card = svg::product_emblem("kfik"),
        ico_kstack_card = svg::product_emblem("kstack"),
        ico_krun_card = svg::product_emblem("krun"),
        ico_klang_card = svg::product_emblem("klang"),
        core_sub = tr(en, "连接协议", "Protocols"),
        conn_right = svg::topology_connector(false),
        r_kfik_h = tr(
            en,
            "Kfik · 公共流量与 AI 网关",
            "Kfik · Public & AI Gateway"
        ),
        r_kfik_n = tr(
            en,
            "边缘校验 Kense Key 并签发短时效凭据，经 mTLS 安全转发至后端推理与多协议服务",
            "Checks Kense Keys at the edge and routes HTTP, gRPC, WS, and MCP over mTLS"
        ),
        r_kfik_cta = svg::action_content(tr(en, "访问 Kfik 站点", "Open Kfik")),
        r1_h = tr(en, "KStack · 算力与模型平台", "KStack · GPU Pool & MaaS"),
        r1_n = tr(
            en,
            "把自有服务器与多云加速卡并入同一算力池，算清显存后一键提供 /v1 服务",
            "Pools bare-metal and cloud GPUs with upfront VRAM estimates and /v1 serving"
        ),
        r1_cta = svg::action_content(tr(en, "了解 KStack", "About KStack")),
        r_krun_h = tr(en, "KRun · 微虚拟机沙箱", "KRun · MicroVM Sandbox"),
        r_krun_n = tr(
            en,
            "在 WHP / HVF / KVM 上直接启动硬件隔离 Linux 微虚拟机，1.2 ms 暖池执行任务",
            "Hardware-isolated Linux microVMs on WHP, HVF, and KVM with 1.2 ms warm execution"
        ),
        r_krun_cta = svg::action_content(tr(en, "了解 KRun", "About KRun")),
        r_klang_h = tr(
            en,
            "K 语言 · 系统与服务组件",
            "K · Systems & Cordis Services"
        ),
        r_klang_n = tr(
            en,
            "用编译期生命周期检查与数据栈构建底层系统模块、WASI 组件与 Cordis 推理网关",
            "Builds memory-safe system modules, WASI commands, and Cordis gateways with checked lifetimes"
        ),
        r_klang_href = klang_site(en),
        r_klang_cta = svg::action_content(tr(en, "访问 K 语言站点", "Explore K Language")),
        proc_title = tr(en, "一次任务从发出到跑完", "How a task runs end to end"),
        s1_h = tr(en, "编写与发起任务", "Code & assign tasks"),
        s1_p = tr(
            en,
            "在 KStudio 里编辑并检查 K 项目，或在 KWork 当前工作区直接向编程 Agent 发出指令",
            "Edit and verify K code in KStudio, or send a coding task from your KWork workspace"
        ),
        s2_h = tr(en, "拉起隔离沙箱", "Start a clean MicroVM"),
        s2_p = tr(
            en,
            "按需在独立 KRun 硬件隔离微虚拟机沙箱中执行，隔开宿主机敏感目录",
            "Run commands inside an isolated KRun hardware MicroVM sandbox away from host secrets"
        ),
        s3_h = tr(en, "网关鉴权与推理调度", "Authenticate & route models"),
        s3_p = tr(
            en,
            "经 Kfik 边缘网关签发凭据并经 mTLS 路由至 KStack 就绪的加速卡实例，自动统计用量",
            "Kfik issues scoped mTLS credentials and routes inference to matched KStack GPU replicas"
        ),
        s4_h = tr(en, "确认并收回结果", "Review & deliver"),
        s4_p = tr(
            en,
            "关键操作经你确认后放行，代码改动与运行日志直接回到桌面窗口",
            "Approve sensitive steps once and receive code changes and logs in your window"
        ),
    );

    // Section 6: Real Engineering Numbers + Product Directory (#principles)
    let kui_dir_desc = if en {
        format!(
            "{count} Rust + GPUI components and screen templates shared across desktop and WebAssembly"
        )
    } else {
        format!("{count} 个跨桌面与浏览器 WebAssembly 共用源码的 Rust + GPUI 组件与页面模板")
    };
    let kui_dir_href = format!("{prefix}/kui/");
    let kstack_dir_href = format!("{prefix}/docs/#kstack");
    let kstudio_dir_href = format!("{prefix}/docs/#kstudio");
    let kwork_dir_href = format!("{prefix}/kwork/");
    let krun_dir_href = format!("{prefix}/docs/#krun");

    let directory_items = [
        (
            "kstack",
            "KStack",
            tr(en, "核心产品 · 算力与模型", "Product · Compute & MaaS"),
            tr(
                en,
                "40 MB 异构 GPU 算力池调度与模型即服务平台，内置 392 个模型启动配置",
                "40 MB heterogeneous GPU scheduler and /v1 model serving platform across clouds",
            ),
            kstack_dir_href.as_str(),
        ),
        (
            "kstudio",
            "KStudio",
            tr(en, "核心产品 · 原生桌面 IDE", "Product · Native IDE"),
            tr(
                en,
                "基于 Rust + GPUI 的原生桌面代码编辑器，支持 K/KCL、k lsp、IDEA 快捷键与 13 种离线语言包",
                "Native Rust + GPUI desktop IDE with K/KCL, k lsp, IDEA keymap, libghostty-vt & 13 language packs",
            ),
            kstudio_dir_href.as_str(),
        ),
        (
            "kwork",
            "KWork",
            tr(en, "核心产品 · 桌面工作台", "Product · Agent Desktop"),
            tr(
                en,
                "面向编程智能体的原生桌面工作台（v0.1.5），集成同屏 Git Diff、离线 Whisper 听写与 Kantor Office",
                "Native desktop for coding agents (v0.1.5) with side-by-side Git diffs, offline Whisper & Kantor Office",
            ),
            kwork_dir_href.as_str(),
        ),
        (
            "kui",
            "KUI",
            tr(en, "核心产品 · 跨端组件库", "Product · UI Library"),
            kui_dir_desc.as_str(),
            kui_dir_href.as_str(),
        ),
        (
            "klang",
            tr(en, "K 语言", "K Language"),
            tr(en, "核心产品 · 系统编程语言", "Product · Systems Language"),
            tr(
                en,
                "100% K 自举、零 C++ 的内存安全系统语言，支持本机 C、WASI、TinyCC 与原生 AArch64",
                "100% self-hosted (0 C++) memory-safe systems language for C, WASI, TinyCC & AArch64",
            ),
            klang_site(en),
        ),
        (
            "krun",
            "KRun",
            tr(en, "核心产品 · 微虚拟机沙箱", "Product · MicroVM Sandbox"),
            tr(
                en,
                "Rust + libkrun 跨平台硬件微虚拟机沙箱（v1.4.0，WHP / HVF / KVM 四端 GA，1.2 ms 暖池）",
                "Rust + libkrun hardware microVM sandbox (v1.4.0, Core GA on WHP / HVF / KVM, 1.2 ms warm)",
            ),
            krun_dir_href.as_str(),
        ),
        (
            "kfik",
            "Kfik",
            tr(en, "核心产品 · AI 流量网关", "Product · AI Gateway"),
            tr(
                en,
                "Kense OS 公共流量与 AI 网关，支持 HTTP/gRPC/WS/MCP 路由、原子快照与 mTLS 鉴权",
                "Public traffic & AI gateway for Kense OS with HTTP/gRPC/WS/MCP routing, snapshots & mTLS",
            ),
            "https://kense-labs.github.io/kfik/",
        ),
    ];

    let mut dir_rows = String::new();
    for (badge_id, name, role, summary, href) in directory_items {
        let row_hint = if en {
            format!("View {name} ({role})")
        } else {
            format!("查看 {name}（{role}）")
        };
        dir_rows.push_str(&format!(
            r#"<a class="kense-repo-row" href="{href}" data-product-badge="{badge_id}" data-kense-hint="{}"><span class="kense-repo-name">{}<span>{name}</span></span><span class="kense-repo-desc">{summary}</span><span class="kense-repo-stack">{role}</span><span class="kense-repo-go" aria-hidden="true">{}</span></a>"#,
            esc(&row_hint),
            svg::product_emblem(badge_id),
            icon("arrow", 14)
        ));
    }

    let principles = format!(
        r##"<section class="kense-section kense-future" id="principles" aria-labelledby="kense-future-title">
  <canvas class="kense-dot-field" data-kense-dots aria-hidden="true"></canvas>
  <div class="kense-shell">
    <div class="kense-section-head kense-section-head--center kense-reveal">
      <h2 id="kense-future-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kense-future-grid">
      <article class="kense-future-item kense-reveal"><h3><span>40 MB</span>{m1_h}</h3><p>{m1_p}</p></article>
      <article class="kense-future-item kense-reveal"><h3><span>1,235</span>{m2_h}</h3><p>{m2_p}</p></article>
      <article class="kense-future-item kense-reveal"><h3><span>1.2 ms</span>{m3_h}</h3><p>{m3_p}</p></article>
      <article class="kense-future-item kense-reveal"><h3><span>{count}</span>{m4_h}</h3><p>{m4_p}</p></article>
    </div>
    <div class="kense-repos kense-reveal" aria-labelledby="kense-repos-heading">
      <div class="kense-repos-head">
        <h3 id="kense-repos-heading">{dir_title}</h3>
        <a class="kense-repos-org" href="{prefix}/docs/">{dir_more} {arrow}</a>
      </div>
      <div class="kense-repos-list">{dir_rows}</div>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "轻量、直接，经得起真实机器规模检验",
            "Small binaries, tested on real machine fleets"
        ),
        desc = tr(
            en,
            "不堆厚重运行时依赖。从算力控制面到桌面客户端，每一层都做到单文件可部署、低内存占用和跟手的交互响应。",
            "No bloated runtime dependencies. From cluster control planes to desktop apps, built for small footprints and fast response."
        ),
        m1_h = tr(en, "KStack 服务端体积", "KStack server binary"),
        m1_p = tr(
            en,
            "单静态二进制内嵌双语控制台，阿里云演练单机纳管跨 7 地域 1,003 台 GPU 主机",
            "Single static binary with web UI; tested managing 1,003 GPU hosts across 7 regions"
        ),
        m2_h = tr(en, "真机验证启动规格", "Verified launch specs"),
        m2_p = tr(
            en,
            "覆盖 392 个模型与多厂商加速卡，镜像、引擎和参数均经真机跑通，选好即跑",
            "Covering 392 models across GPU vendors with known-good images, engines, and flags"
        ),
        m3_h = tr(en, "KRun 暖池隔离调度", "KRun warm-pool isolation"),
        m3_p = tr(
            en,
            "16 槽位 cgroup2 暖池实现三端 1.0–1.3 ms P50 硬件微虚拟机调度，经 9 份 TLA+ 与 31 项 Kani 验证",
            "16-slot cgroup2 warm pool delivers 1.0–1.3 ms P50 MicroVM runs, verified by 9 TLA+ specs & 31 Kani proofs"
        ),
        m4_h = tr(en, "跨桌面与 Web 组件", "Desktop & web controls"),
        m4_p = tr(
            en,
            "KUI 一套 Rust + GPUI 源码同时覆盖 macOS、Windows、Linux 与浏览器 WebAssembly",
            "Shared Rust + GPUI controls running natively on desktop and in browser WebAssembly"
        ),
        dir_title = tr(en, "全部产品一览", "Product directory"),
        dir_more = tr(en, "查看全部文档", "Full documentation"),
        arrow = icon("arrow", 14),
    );

    // Section 7: Fanned 3-Card Closing Deck (#start)
    let closing = format!(
        r##"<section class="kense-section kense-closing" id="start" aria-labelledby="kense-start-title">
  <div class="kense-shell">
    <div class="kense-section-head kense-section-head--center kense-reveal">
      <h2 id="kense-start-title">{title}</h2>
      <p>{desc}</p>
    </div>
    <div class="kense-access-routes">
      <article class="kense-reveal" data-access-card="os">
        <div class="kense-access-card">
          <h3>{a1_h}</h3>
          <p>{a1_p}</p>
          {art_os}
          <div class="kense-access-actions">
            <a class="kense-pill kense-pill--solid" href="{prefix}/docs/#kstack" data-product-badge="kstack">{a1_primary}</a>
            <a class="kense-inline-link" href="{a1_klang_href}" data-product-badge="klang">{a1_klang}</a>
          </div>
        </div>
      </article>
      <article class="kense-reveal" data-access-card="runtime">
        <div class="kense-access-card">
          <h3>{a2_h}</h3>
          <p>{a2_p}</p>
          {art_rt}
          <div class="kense-access-actions">
            <a class="kense-pill kense-pill--solid" href="{prefix}/docs/#kstudio" data-product-badge="kstudio">{a2_primary}</a>
            <a class="kense-inline-link" href="{prefix}/kwork/" data-product-badge="kwork">KWork</a>
          </div>
        </div>
      </article>
      <article class="kense-reveal" data-access-card="ui">
        <div class="kense-access-card">
          <h3>{a3_h}</h3>
          <p>{a3_p}</p>
          {art_ui}
          <div class="kense-access-actions">
            {btn_kui_copy}
            <a class="kense-inline-link" href="{prefix}/kui/" data-product-badge="kui">{a3_link}</a>
          </div>
        </div>
      </article>
    </div>
  </div>
</section>"##,
        title = tr(
            en,
            "按你手头的需求挑一款开始",
            "Start with what you need today"
        ),
        desc = tr(
            en,
            "可以把分散的 GPU 集群并成推理池、用 Kfik 接入边缘流量、用 KRun 在微虚拟机里隔离执行，也可以用 K 语言写系统组件、用 KStudio 与 KWork 写代码和驱动智能体，或者直接拿 KUI 写跨端界面。",
            "Pool scattered GPUs with KStack, route edge traffic with Kfik, isolate tasks in KRun microVMs, write systems code in K with KStudio, drive coding agents in KWork, or build Rust + GPUI interfaces with KUI."
        ),
        a1_h = tr(
            en,
            "算力、网关与系统 · KStack · Kfik · K",
            "Compute, gateway & K · KStack · Kfik"
        ),
        a1_p = tr(
            en,
            "用 KStack 统一调度异构 GPU 与模型服务，用 Kfik 承担边缘路由与 mTLS 凭据鉴权，并用 100% 自举的 K 语言构建高性能底层系统组件。",
            "Pool bare-metal and cloud GPUs in KStack, front them with Kfik's edge mTLS gateway, and build memory-safe systems modules in self-hosted K."
        ),
        art_os = svg::access_graphic("os"),
        a1_primary = svg::action_content(tr(en, "查看 KStack 说明", "KStack overview")),
        a1_klang_href = klang_site(en),
        a1_klang = tr(en, "K 语言", "K Language"),
        a2_h = tr(
            en,
            "代码编辑器、工作台与沙箱 · KStudio · KWork · KRun",
            "IDE, agent desktop & sandboxes · KStudio · KWork · KRun"
        ),
        a2_p = tr(
            en,
            "用 KStudio 原生编写与调试 K 项目，用 KWork 在桌面工作区驱动编程智能体并审阅 Diff，并用 KRun 在硬件微虚拟机沙箱中安全隔离执行。",
            "Write and debug K projects natively in KStudio, run coding agents with side-by-side diffs in KWork, and isolate execution inside KRun hardware microVMs."
        ),
        art_rt = svg::access_graphic("runtime"),
        a2_primary = svg::action_content(tr(en, "查看 KStudio 说明", "KStudio overview")),
        a3_h = tr(en, "构建跨端界面 · KUI", "Build native & web UI · KUI"),
        a3_p = if en {
            format!(
                "Add the kense-kui crate or copy component source with the kui CLI, and preview all {count} controls live in the browser."
            )
        } else {
            format!(
                "引入 kense-kui crate 或用 kui CLI 将所需组件源码拷进工程，直接在浏览器里预览全部 {count} 个组件。"
            )
        },
        art_ui = svg::access_graphic("ui"),
        btn_kui_copy = copy_cmd_button(
            en,
            kui_cmd,
            tr(en, "复制 cargo add", "Copy cargo add"),
            tr(
                en,
                "点击复制：安装 kense-kui 组件库",
                "Click to copy: install kense-kui"
            ),
            "",
            "kense-pill kense-pill--solid kense-access-copy"
        ),
        a3_link = tr(en, "打开 KUI", "Open KUI"),
    );

    format!(
        r#"<main class="kense-home" id="top">{hero}{family}{experience}{capabilities}{architecture}{principles}{closing}{popover}{guide}</main>"#,
        popover = product_popover(en),
        guide = guide_widget(en)
    )
}

/// Renders the `/docs/` and `/en/docs/` Kense Product Documentation Hub.
pub fn docs_hub(en: bool) -> String {
    let prefix = path(en);
    let count = component_count();
    let kui_doc_body = if en {
        format!(
            "Installation guide, {count} interactive component previews, 46 application screen templates, desktop/WASM platform notes, and coding-agent specs."
        )
    } else {
        format!(
            "同一套 Rust 源码覆盖三端原生桌面与浏览器 WebAssembly：包含安装指南、{count} 个实时交互组件、46 个页面模板及编程 Agent 接入说明。"
        )
    };

    let core_cards = [
        (
            "kstack",
            "kstack",
            format!("{prefix}/#products-kstack"),
            "KStack",
            tr(en, "40 MB · 异构算力与 MaaS", "40 MB · GPU Pool & MaaS"),
            tr(
                en,
                "把自有机房服务器、公有云实例、私有云虚拟机与已有 Kubernetes 集群并入同一个算力池，支持 NVIDIA、AMD、昇腾、平头哥 PPU、海光与 Apple Silicon 混部。内置 392 个模型、1,235 份真机验证启动规格，启动前估算显存并说明选卡原因，支持单卡 dGPU 显存切分、跨机并行、PD 分离与统一 /v1 网关。",
                "Unifies bare-metal servers, cloud instances, private VMs, and existing Kubernetes clusters across NVIDIA, AMD, Ascend, PPU, Hygon, and Apple Silicon. Ships 1,235 verified launch specs for 392 models with upfront VRAM estimation, single-GPU sharing (dGPU), multi-node parallelism, and an OpenAI-compatible /v1 gateway.",
            ),
            tr(
                en,
                "查看首页三维演示与选卡面板",
                "View 3D showcase & live demo",
            ),
        ),
        (
            "kstudio",
            "kstudio",
            "https://github.com/kense-labs/kstudio".to_string(),
            "KStudio",
            "Rust · GPUI · K IDE",
            tr(
                en,
                "基于 Rust 与 GPUI 构建的原生桌面代码编辑器与 K 语言 IDE（v1.150.0.1），采用 RSCode 架构、Bun 扩展宿主与 libghostty-vt 终端，不含微软遥测。支持 K / KCL 离线高亮、自动发现 k.kcl 的 k lsp、一键检查 / JIT / 构建、IntelliJ IDEA 快捷键、Material 图标、Fira Code 与 13 种离线语言包。",
                "Native Rust + GPUI desktop code editor and K Language IDE (v1.150.0.1) built on RSCode with a Bun extension host and libghostty-vt terminal—zero telemetry. Ships offline K/KCL syntax & snippets, automatic k.kcl discovery for k lsp, Check/JIT/Build commands, IntelliJ IDEA keymap, Material icons, Fira Code, and 13 offline language packs.",
            ),
            tr(en, "打开 KStudio 仓库与文档", "Open KStudio repo & docs"),
        ),
        (
            "kwork",
            "kwork",
            format!("{prefix}/kwork/"),
            "KWork",
            tr(
                en,
                "v0.1.5 · Rust · KUI · GPUI",
                "v0.1.5 · Rust · KUI · GPUI",
            ),
            tr(
                en,
                "面向编程智能体的原生桌面工作台。直接复用本机 Claude Code、Codex、Antigravity 与 OpenCode 登录态，集同屏 Git Diff 审查、独立 Git Worktree、内置 Whisper Base 离线语音听写与原生 Kantor Office 套件于一体。",
                "Native desktop workbench for coding agents built with KUI and GPUI. Reuses local Claude Code, Codex, Antigravity, and OpenCode subscriptions with side-by-side Git diffs, Git worktrees, offline Whisper Base dictation, and embedded Kantor Office.",
            ),
            tr(en, "进入 KWork 官网与下载页", "Open KWork site & downloads"),
        ),
        (
            "kui",
            "kui",
            format!("{prefix}/kui/docs/"),
            "KUI",
            tr(
                en,
                "GPUI · 桌面 + WebAssembly",
                "GPUI · Desktop + WebAssembly",
            ),
            kui_doc_body.as_str(),
            tr(en, "打开 KUI 完整文档", "Open KUI documentation"),
        ),
        (
            "klang",
            "klang",
            klang_site(en).to_string(),
            tr(en, "K 语言", "K Language"),
            "v0.4 · 100% K 自举 · 0 C++",
            tr(
                en,
                "内存安全的系统编程语言（命令行 k，源文件 .k）。编译器已 100% 使用 K 自举且全仓零 C++ 依赖，编译期检查引用生命周期并采用地址稳定数据栈；支持本机 C、WASI、TinyCC 与原生 Apple Silicon AArch64 后端、纯 K Cordis 微内核，配套 401 个核验库及 KBoot、K3s、KNix。",
                "Memory-safe systems programming language (CLI k, .k source). Its compiler is 100% self-hosted in K with zero C++ dependencies, checking lifetimes on address-stable data stacks. Ships native C, WASI, TinyCC, pure-K AArch64 Mach-O, Cordis microkernel, plus 401 verified libraries, KBoot, K3s, and KNix.",
            ),
            tr(en, "打开 K 语言完整文档", "Open K language docs"),
        ),
        (
            "krun",
            "krun",
            "https://github.com/kense-labs/krun".to_string(),
            "KRun",
            "v1.4 · WHP · HVF · KVM",
            tr(
                en,
                "基于 Rust 与 libkrun 的跨平台硬件微虚拟机沙箱（v1.4.0），Windows WHP、macOS HVF 与 Linux x64/ARM64 KVM 四端核心 GA，无需 WSL 或 Docker。153 ms 冷启动、16 槽位暖池约 1.2 ms 执行，内置 smoltcp NAT、2.2 GB/s FUSE-over-vsock 及 E2B 适配器，经 9 份 TLA+ 与 31 项 Kani 验证。",
                "Cross-platform hardware microVM sandbox in Rust on libkrun (v1.4.0), Core GA across Windows WHP, macOS HVF, and Linux x64/ARM64 KVM—zero WSL or Docker. Delivers 153 ms cold boot, ~1.2 ms 16-slot warm pool, smoltcp NAT, 2.2 GB/s FUSE-over-vsock, E2B adapters, and 9 TLA+ specs + 31 Kani proofs.",
            ),
            tr(en, "打开 KRun 仓库与文档", "Open KRun repository & docs"),
        ),
        (
            "kfik",
            "kfik",
            "https://kense-labs.github.io/kfik/".to_string(),
            "Kfik",
            "v1.1 · HTTP · gRPC · WS · MCP",
            tr(
                en,
                "Kense OS 的公共流量入口与 AI 原生网关（v1.1.1）。单一 Rust 可执行文件覆盖数据面与原生控制面，支持 HTTP、gRPC、WebSocket、SSE、TCP 与 UDP 路由及原子策略快照；面向 Kense MaaS 在边缘校验 Kense Key 并经 mTLS 向 KStack 签发短时效凭据，内置 control / registry / witness / recovery 子命令与 MCP / A2A JSON-RPC 支持。",
                "Public traffic entry point and AI gateway for Kense OS (v1.1.1). One Rust binary covers data and native control planes across HTTP, gRPC, WebSocket, SSE, TCP, and UDP with atomic snapshot validation. Validates Kense Keys at the edge and issues short-lived mTLS credentials to KStack MaaS, with built-in control, registry, witness, recovery, and MCP / A2A JSON-RPC support.",
            ),
            tr(en, "打开 Kfik 站点与安装说明", "Open Kfik site & installer"),
        ),
    ];

    let mut list = String::new();
    for (dom_id, badge_id, href, name, tag, body, cta) in core_cards {
        list.push_str(&format!(
            r#"<a class="kense-doc-card" id="{dom_id}" href="{href}"><div class="kense-doc-top"><span class="kense-doc-name">{}<span>{name}</span></span><span class="kense-doc-tag">{tag}</span></div><p>{body}</p><span class="kense-doc-cta">{}</span></a>"#,
            svg::product_emblem(badge_id),
            svg::action_content(cta)
        ));
    }

    format!(
        r#"<main class="kense-docs-hub"><section class="kense-docs-hero"><div class="kense-shell"><h1 class="motion-fade-up">{h1}</h1><p class="kense-docs-lead motion-fade-up motion-fade-up-delay-1">{lead}</p>{strip}</div></section><section class="kense-docs-section"><div class="kense-shell"><h2 class="kense-docs-group-title">{core_head}</h2><div class="kense-docs-grid motion-fade-up motion-fade-up-delay-2">{list}</div></div></section>{popover}</main>"#,
        h1 = tr(en, "产品文档", "Documentation"),
        lead = tr(
            en,
            "KStack、KStudio、KWork、KUI、K 语言、KRun 与 Kfik 七款核心产品的功能说明与文档入口。",
            "Overview and documentation entry points for KStack, KStudio, KWork, KUI, K, KRun, and Kfik."
        ),
        core_head = tr(en, "核心产品", "Core products"),
        strip = docs_product_strip(en, prefix),
        popover = product_popover(en),
    )
}
