//! Generate the organization site and independently fetchable KUI document fragments.
mod brand_marks;
mod company;
mod controls;
mod cover;
mod docs;
mod kwork;
mod shell;
#[path = "../../syntax.rs"]
mod syntax;
use anyhow::{Context, Result, bail};
use sha2::{Digest, Sha256};
use std::{
    env, fs,
    path::{Path, PathBuf},
};
use syntax::escape as esc;

fn put(path: PathBuf, data: impl AsRef<[u8]>) -> Result<()> {
    fs::create_dir_all(path.parent().unwrap())?;
    fs::write(&path, data).with_context(|| format!("write {}", path.display()))
}
fn tree(from: &Path, to: &Path) -> Result<()> {
    for entry in walkdir::WalkDir::new(from) {
        let entry = entry?;
        if entry.file_type().is_file() {
            let path = to.join(entry.path().strip_prefix(from)?);
            fs::create_dir_all(path.parent().unwrap())?;
            fs::copy(entry.path(), path)?;
        }
    }
    Ok(())
}
fn page(html: String, en: bool, stamp: &str, includes: &str) -> String {
    let tools = format!(
        r#"<div id="site-copy-status" role="status" aria-live="polite"></div><dialog id="site-manual-copy" aria-labelledby="copy-help"><h2 id="copy-help">{}</h2><p>{}</p><textarea readonly aria-labelledby="copy-help"></textarea>{}</dialog>"#,
        if en {
            "Copy selected text"
        } else {
            "复制选中的文字"
        },
        if en {
            "Clipboard access is unavailable. Copy the selected text below."
        } else {
            "浏览器无法写入剪贴板，请手动复制下方选中的文字。"
        },
        controls::button("data-close-copy", if en { "Done" } else { "完成" })
    );
    html.replacen("<!--site-assets-->", includes, 1)
        .replacen(
            "</head>",
            &format!(r#"<meta name="kui-pages" content="{stamp}"></head>"#),
            1,
        )
        .replacen("</body>", &(tools + "</body>"), 1)
}
fn main() -> Result<()> {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap();
    let out: PathBuf = env::args_os()
        .nth(1)
        .context("usage: kui-site OUTPUT CLIENT_BINDINGS")?
        .into();
    let pkg: PathBuf = env::args_os()
        .nth(2)
        .context("missing wasm-bindgen output directory")?
        .into();
    let public = root.join("public");
    let rev = fs::read_to_string(public.join("stories/revision.txt"))
        .context("build the GPUI web preview first")?;
    let rev = rev.trim();
    if !public
        .join(format!("stories/v/{rev}/pkg/kui_web_bg.wasm"))
        .is_file()
    {
        bail!("missing GPUI preview")
    }
    let kense_rev = fs::read_to_string(public.join("stories/kense-revision.txt"))
        .ok()
        .map(|s| s.trim().to_owned())
        .filter(|r| {
            !r.is_empty()
                && public
                    .join(format!("stories/kense/{r}/pkg/kui_web_bg.wasm"))
                    .is_file()
        });
    let kense_base = match &kense_rev {
        Some(kr) => format!("/stories/kense/{kr}"),
        None => format!("/stories/v/{rev}"),
    };
    tree(&public, &out)?;
    let assets = out.join("assets");
    let mut hash = Sha256::new();
    for file in ["site.js", "site_bg.wasm"] {
        hash.update(fs::read(pkg.join(file))?);
    }
    let client_hash = &hex::encode(hash.finalize())[..16];
    let client = assets.join(format!("client/{client_hash}"));
    tree(&pkg, &client)?;
    put(
        client.join("boot.js"),
        "import init from './site.js';\ninit().catch(error => console.error('KUI', error));\n",
    )?;
    let css = [
        include_str!("../assets/controls.css"),
        shell::CSS,
        docs::CSS,
        cover::CSS,
        company::CSS,
        kwork::CSS,
    ]
    .join("\n");
    let css_file = format!(
        "site-{}.css",
        &hex::encode(Sha256::digest(css.as_bytes()))[..16]
    );
    put(assets.join(&css_file), &css)?;
    let includes = format!(
        r#"<link rel="stylesheet" href="/assets/{css_file}"><link rel="modulepreload" href="/assets/client/{client_hash}/site.js"><script type="module" src="/assets/client/{client_hash}/boot.js"></script>"#
    );
    let ids = docs::ids();
    let expected: std::collections::BTreeSet<_> = kui_catalog::items()
        .filter_map(|(id, _, _)| (id != "kui-foundation").then_some(id.to_string()))
        .collect();
    if expected != ids.iter().cloned().collect() || expected.len() != ids.len() {
        bail!("document and registry ids do not match");
    }
    let mut fragments = vec![];
    let mut digest = Sha256::new();
    digest.update(rev);
    digest.update(client_hash);
    for en in [false, true] {
        for id in &ids {
            let html = docs::article(id, en, rev);
            let data = serde_json::to_vec(
                &serde_json::json!({"id":id,"lang":if en{"en"}else{"zh"},"title":docs::title(id,en),"description":docs::description(id,en),"html":html}),
            )?;
            digest.update(&data);
            fragments.push((en, id, data));
        }
    }
    let stamp = hex::encode(digest.finalize());
    let stamp = &stamp[..16];
    for en in [false, true] {
        let lang = if en { "en" } else { "zh" };
        let mut bundle = std::collections::BTreeMap::new();
        for (_, id, data) in fragments.iter().filter(|(locale, _, _)| *locale == en) {
            put(assets.join(format!("pages/{stamp}/{lang}/{id}.json")), data)?;
            bundle.insert(id.as_str(), std::str::from_utf8(data)?);
        }
        put(
            assets.join(format!("pages/{stamp}/{lang}.json")),
            serde_json::to_vec(&bundle)?,
        )?;
        let docs_includes = format!(
            r#"{includes}<link rel="modulepreload" href="/stories/v/{rev}/preview.js"><link rel="modulepreload" href="/stories/v/{rev}/pkg/kui_web.js"><link rel="preload" as="fetch" crossorigin="anonymous" href="/assets/pages/{stamp}/{lang}.json">"#
        );
        let company_includes = format!(
            r#"{includes}<link rel="modulepreload" href="{kense_base}/preview.js"><link rel="modulepreload" href="{kense_base}/pkg/kui_web.js">"#
        );
        let cover_includes = format!(
            r#"{includes}<link rel="modulepreload" href="/stories/v/{rev}/preview.js"><link rel="modulepreload" href="/stories/v/{rev}/pkg/kui_web.js">"#
        );
        let warm_includes = format!(
            r#"{includes}<link rel="modulepreload" href="/stories/v/{rev}/preview.js"><link rel="modulepreload" href="/stories/v/{rev}/pkg/kui_web.js"><link rel="prefetch" href="/stories/v/{rev}/pkg/kui_web_bg.wasm">"#
        );
        let base = if en { out.join("en") } else { out.clone() };
        let write =
            |path: &str, body: String, title: &str, description: &str, kind: shell::SiteKind| {
                let origin = if en {
                    "https://kense-labs.github.io/en/"
                } else {
                    "https://kense-labs.github.io/"
                };
                let canonical = if path.is_empty() {
                    origin.to_string()
                } else {
                    format!("{origin}{path}/")
                };
                let page_includes = if path.is_empty() || path == "kwork" {
                    &company_includes
                } else if path == "kui" {
                    &cover_includes
                } else if path.starts_with("kui/components/") {
                    &docs_includes
                } else if path.starts_with("kui/") {
                    &warm_includes
                } else {
                    &includes
                };
                put(
                    base.join(path).join("index.html"),
                    page(
                        shell::wrap(&body, title, description, &canonical, en, kind),
                        en,
                        stamp,
                        page_includes,
                    ),
                )
            };
        write(
            "",
            company::page(en, &kense_base),
            "Kense",
            if en {
                "Kense builds K, KStack, Kfik, KRun, KStudio, KWork, and KUI: a self-hosted memory-safe systems language, GPU scheduling, AI gateway, hardware microVM sandbox, native K IDE, coding-agent desktop, and cross-platform GPUI interfaces."
            } else {
                "Kense 开发 K 语言、KStack、Kfik、KRun、KStudio、KWork 与 KUI：涵盖自举系统编程语言、异构 GPU 调度、AI 流量网关、硬件微虚拟机沙箱、原生代码编辑器、桌面 Agent 工作台及跨端 GPUI 组件库。"
            },
            shell::SiteKind::Company,
        )?;
        write(
            "docs",
            company::docs_hub(en),
            if en {
                "Docs · Kense"
            } else {
                "文档 · Kense"
            },
            if en {
                "Product documentation for KStack, KStudio, KWork, KUI, K, KRun, and Kfik."
            } else {
                "Kense 产品文档中心：KStack、KStudio、KWork、KUI、K 语言、KRun 与 Kfik 功能说明与文档入口。"
            },
            shell::SiteKind::Company,
        )?;
        write(
            "kwork",
            kwork::page(en, &kense_base),
            if en {
                "KWork — The native desktop for coding agents"
            } else {
                "KWork — 面向编程智能体的原生桌面工作台"
            },
            if en {
                "KWork is a native Rust + GPUI desktop workbench for coding agents with BYO CLI subscriptions, side-by-side Git diffs, offline Whisper voice dictation, and embedded Office editors."
            } else {
                "KWork 是基于 Rust、GPUI 与 KUI 构建的原生编程智能体桌面工作台，支持复用现有订阅、同屏 Git Diff 审查、离线 Whisper 语音听写与内嵌原生 Office 套件。"
            },
            shell::SiteKind::Kwork,
        )?;
        write(
            "kwork/download",
            kwork::download_page(en),
            if en {
                "Download KWork · macOS & CLI (Windows / Linux in development)"
            } else {
                "下载 KWork · macOS 与命令行（Windows / Linux 开发中）"
            },
            if en {
                "Download KWork native Rust + GPUI desktop installer for macOS or install the Kar CLI via Cargo. Windows and Linux desktop builds are in development."
            } else {
                "下载 KWork macOS 原生桌面安装包，或通过 Cargo 安装 Kar 命令行工具；Windows 与 Linux 桌面端正在开发中。"
            },
            shell::SiteKind::Kwork,
        )?;
        write(
            "kui",
            cover::page(en, rev),
            "KUI",
            if en {
                "Build native and web interfaces with the KUI component library for Rust and GPUI."
            } else {
                "用 KUI 的 Rust 和 GPUI 组件构建桌面和 Web 界面。"
            },
            shell::SiteKind::Kui,
        )?;
        for (route, section) in [
            ("kui/library", "library"),
            ("kui/docs", "docs"),
            ("kui/docs/installation", "installation"),
            ("kui/ai", "ai"),
        ] {
            write(
                route,
                docs::page(section, en, rev),
                docs::title(section, en),
                docs::description(section, en),
                shell::SiteKind::Kui,
            )?;
        }
        for id in &ids {
            write(
                &format!("kui/components/{id}"),
                docs::page(id, en, rev),
                docs::title(id, en),
                docs::description(id, en),
                shell::SiteKind::Kui,
            )?;
        }
        let prefix = if en { "/en" } else { "" };
        for (from, to) in [
            ("docs/installation", "kui/docs/installation"),
            ("library", "kui/library"),
            ("components", "kui/library"),
            ("components/button", "kui/components/button"),
            ("ai", "kui/ai"),
        ] {
            let href = format!("{prefix}/{to}/");
            put(
                base.join(from).join("index.html"),
                format!(
                    r#"<!doctype html><meta charset=utf-8><meta http-equiv=refresh content="0;url={href}"><link rel=canonical href="{href}"><a href="{href}">KUI</a>"#
                ),
            )?;
        }
    }
    put(out.join(".nojekyll"), "")?;
    put(
        out.join("site-release.txt"),
        env::var("KUI_RELEASE").unwrap_or_else(|_| stamp.to_owned()),
    )?;
    println!(
        "Generated Kense, KUI and {} bilingual components in {}",
        ids.len(),
        out.display()
    );
    Ok(())
}
