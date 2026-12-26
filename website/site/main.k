// Generate the bilingual Kense landing site (`website/dist`) and the standalone KUI site & docs (`website/dist-kui`) in pure K.

import std;
import os;
import json;
import kgpui;
import kui;
import kui.html;
import kui_catalog;
import kui_catalog.catalog;
import kui_catalog.sha256;
import .syntax;
import .util;
import .controls;
import .brand_marks;
import .shell;
import .cover;
import .company;
import .product_docs;
import .kgame;
import .store;
import .docs;
import .solids_mesh;

fn put_file(path: const u8[:], data: const u8[:]) {
    let parent = kui_catalog::parent_dir(path);
    let _ = kui_catalog::ensure_dir_all(parent);
    if !write_file(path, data) {
        abort(str("kui-site: failed writing ", path));
    }
}

fn copy_file_exact(src: const u8[:], dst: const u8[:]) {
    var buf: u8[>..] = [];
    if !read_file(src, buf) { return; }
    put_file(dst, buf);
}

fn copy_tree_depth(src: const u8[:], dst: const u8[:], depth: i32) {
    if depth <= 0 || !is_dir(src) { return; }
    let _ = kui_catalog::ensure_dir_all(dst);
    var listing: u8[>..] = [];
    if !list_dir(src, listing) { return; }
    var start: i64 = 0;
    for i in 0..listing.len {
        if listing[i] == '\n' {
            let name = listing[start..i];
            start = i + 1;
            if name.len == 0 { continue; }
            let sf = kui_catalog::path_join(src, name);
            let df = kui_catalog::path_join(dst, name);
            if is_dir(sf) {
                if depth > 1 {
                    var sub: u8[>..] = [];
                    if list_dir(sf, sub) {
                        let _ = kui_catalog::ensure_dir_all(df);
                        var s2: i64 = 0;
                        for j in 0..sub.len {
                            if sub[j] == '\n' {
                                let n2 = sub[s2..j];
                                s2 = j + 1;
                                if n2.len == 0 { continue; }
                                let sf2 = kui_catalog::path_join(sf, n2);
                                let df2 = kui_catalog::path_join(df, n2);
                                if is_dir(sf2) {
                                    var sub2: u8[>..] = [];
                                    if list_dir(sf2, sub2) {
                                        let _ = kui_catalog::ensure_dir_all(df2);
                                        var s3: i64 = 0;
                                        for k in 0..sub2.len {
                                            if sub2[k] == '\n' {
                                                let n3 = sub2[s3..k];
                                                s3 = k + 1;
                                                if n3.len == 0 { continue; }
                                                let sf3 = kui_catalog::path_join(sf2, n3);
                                                let df3 = kui_catalog::path_join(df2, n3);
                                                if !is_dir(sf3) { copy_file_exact(sf3, df3); }
                                            }
                                        }
                                    }
                                } else {
                                    copy_file_exact(sf2, df2);
                                }
                            }
                        }
                    }
                }
            } else {
                copy_file_exact(sf, df);
            }
        }
    }
}

fn redirect_html(target: const u8[:], label: const u8[:]) -> u8[>..] {
    let esc_t = kui_site::esc(target);
    str(
        "<!doctype html><meta charset=\"utf-8\"><title>", kui_site::esc(label),
        "</title><link rel=\"canonical\" href=\"", esc_t,
        "\"><script>location.replace(\"", esc_t, "\"+location.search+location.hash)</script>",
        "<meta http-equiv=\"refresh\" content=\"0;url=", esc_t,
        "\"><a href=\"", esc_t, "\">", kui_site::esc(label), "</a>\n"
    )
}

fn decorate_page(html_in: const u8[:], en: bool, stamp: const u8[:], includes: const u8[:]) -> u8[>..] {
    let tools = str(
        "<div id=\"site-copy-status\" role=\"status\" aria-live=\"polite\"></div><dialog id=\"site-manual-copy\" aria-labelledby=\"copy-help\"><h2 id=\"copy-help\">",
        kui_site::tr(en, "Copy selected text", "复制选中的文字"),
        "</h2><p>",
        kui_site::tr(en, "Clipboard access is unavailable. Copy the selected text below.", "浏览器无法写入剪贴板，请手动复制下方选中的文字。"),
        "</p><textarea readonly aria-labelledby=\"copy-help\"></textarea>",
        kui_site::ctrl_button("data-close-copy", kui_site::tr(en, "Done", "完成")),
        "</dialog>"
    );
    let h1 = kui_site::replace_once(html_in, "<!--site-assets-->", includes);
    let h2 = kui_site::replace_once(h1, "</head>", str("<meta name=\"kui-pages\" content=\"", stamp, "\"></head>"));
    kui_site::replace_once(h2, "</body>", str(tools, "</body>"))
}

fn sha256_prefix16(data: const u8[:]) -> u8[>..] {
    var hex: u8[>..] = [];
    kui_sha256::sha256_hex(data, hex);
    str(hex[0..16])
}

fn write_route_page(
    base: const u8[:],
    route_path: const u8[:],
    body: const u8[:],
    title: const u8[:],
    desc: const u8[:],
    en: bool,
    kind: kui_site::SiteKind,
    appearance_js: const u8[:],
    stamp: const u8[:],
    page_includes: const u8[:],
) {
    let origin = if kind == kui_site::SiteKind.Kui {
        if en { "https://kense-labs.github.io/KUI/en/" } else { "https://kense-labs.github.io/KUI/" }
    } else {
        if en { "https://kense-labs.github.io/en/" } else { "https://kense-labs.github.io/" }
    };
    let canonical = if route_path.len == 0 { str(origin) } else { str(origin, route_path, "/") };
    let wrapped = kui_site::shell_wrap(body, title, desc, canonical, en, kind, appearance_js);
    let final_html = decorate_page(wrapped, en, stamp, page_includes);
    let out_dir = if route_path.len == 0 { str(base) } else { kui_catalog::path_join(base, route_path) };
    put_file(kui_catalog::path_join(out_dir, "index.html"), final_html);
}

fn emit_client_bundle(client_root: const u8[:], assets_dir: const u8[:], client_hash: const u8[:], solids_bin: const u8[:]) {
    let client_files: (const u8[:])[8] = [
        "site.js",
        "solids.js",
        "company_fx.js",
        "kgame_fx.js",
        "cover_fx.js",
        "intro_nav.js",
        "store_fx.js",
        "store_kap.js",
    ];
    let client_dir = kui_catalog::path_join(assets_dir, str("client/", client_hash));
    put_file(kui_catalog::path_join(client_dir, "solids.bin"), solids_bin);
    for jf in client_files {
        let content = kui_site::read_text(kui_catalog::path_join(client_root, jf));
        put_file(kui_catalog::path_join(client_dir, jf), content);
    }
    put_file(
        kui_catalog::path_join(client_dir, "boot.js"),
        "import init from './site.js';\ninit();\n"
    );
}

fn main() {
    let argv = args();
    var root: const u8[:] = ".";
    var kense_only = false;
    var i: i64 = 1;
    while i < argv.len {
        if argv[i] == "--root" && i + 1 < argv.len {
            root = argv[i + 1];
            i += 2;
        } else if argv[i] == "--kense-only" {
            kense_only = true;
            i += 1;
        } else {
            i += 1;
        }
    }

    let site_root = kui_catalog::path_join(root, "website/site");
    let public_root = kui_catalog::path_join(root, "website/public");
    let client_root = kui_catalog::path_join(root, "website/client");
    let web_root = kui_catalog::path_join(root, "apps/web/www");
    let rev: const u8[:] = "kui-k";

    // Output 1: Kense main website (landing page + KStore + KGame showcase; ZERO 396-component WASM!)
    let out_kense = kui_catalog::path_join(root, "website/dist");
    let assets_kense = kui_catalog::path_join(out_kense, "assets");
    let _ = kui_catalog::ensure_dir_all(out_kense);
    let _ = kui_catalog::ensure_dir_all(assets_kense);

    // Output 2: KUI standalone GitHub Pages site (`https://kense-labs.github.io/KUI/`)
    let out_kui = kui_catalog::path_join(root, "website/dist-kui");
    let assets_kui = kui_catalog::path_join(out_kui, "assets");
    if !kense_only {
        let _ = kui_catalog::ensure_dir_all(out_kui);
        let _ = kui_catalog::ensure_dir_all(assets_kui);
    }

    // 1. Copy public assets
    // Kense main site: static assets, favicon, robots ONLY (NO md/, r/, llms.txt, NO 396-component WASM/frames!)
    copy_tree_depth(kui_catalog::path_join(public_root, "assets"), assets_kense, 3);
    copy_file_exact(kui_catalog::path_join(public_root, "favicon.ico"), kui_catalog::path_join(out_kense, "favicon.ico"));
    copy_file_exact(kui_catalog::path_join(public_root, "robots.txt"), kui_catalog::path_join(out_kense, "robots.txt"));

    // KUI standalone site: full public tree (assets, favicon, robots, llms.txt, r/, md/, preview/) + 396-component WASM story runtime
    if !kense_only {
        copy_tree_depth(public_root, out_kui, 3);
        let kui_story_dir = kui_catalog::path_join(out_kui, str("stories/v/", rev));
        let _ = kui_catalog::ensure_dir_all(kui_story_dir);
        copy_tree_depth(web_root, kui_story_dir, 2);
        let entry = kui_site::read_text(kui_catalog::path_join(web_root, "index.html"));
        let legacy = kui_site::replace_all(entry, "<head>", str("<head><base href=\"", kui_site::kui_site_base(), "/stories/v/", rev, "/\">"));
        put_file(kui_catalog::path_join(out_kui, "preview/index.html"), legacy);
    }

    // 2. Generate pure-K binary 3D solids pack (`solids.bin`) & emit client bundle into both sites
    var solids_bin: u8[>..] = [];
    kui_site::export_solids_bin(solids_bin);

    let client_files: (const u8[:])[8] = [
        "site.js",
        "solids.js",
        "company_fx.js",
        "kgame_fx.js",
        "cover_fx.js",
        "intro_nav.js",
        "store_fx.js",
        "store_kap.js",
    ];
    var client_concat: u8[>..] = [];
    client_concat.append(solids_bin);
    for jf in client_files {
        client_concat.append(kui_site::read_text(kui_catalog::path_join(client_root, jf)));
    }
    let client_hash = sha256_prefix16(client_concat);
    emit_client_bundle(client_root, assets_kense, client_hash, solids_bin);
    if !kense_only {
        emit_client_bundle(client_root, assets_kui, client_hash, solids_bin);
    }

    // 3. Concatenate CSS -> /assets/site-<hash>.css (Kense) & /KUI/assets/site-<hash>.css (KUI with /KUI/assets/ URLs)
    var css: u8[>..] = [];
    let css_files: (const u8[:])[8] = [
        "assets/controls.css",
        "shell/shell.css",
        "docs/docs.css",
        "cover/cover.css",
        "company/company.css",
        "company/product_docs.css",
        "kgame/kgame.css",
        "store/store.css",
    ];
    for cf in css_files {
        if css.len > 0 { css.push('\n'); }
        css.append(kui_site::read_text(kui_catalog::path_join(site_root, cf)));
    }
    let css_hash = sha256_prefix16(css);
    let css_file = str("site-", css_hash, ".css");
    put_file(kui_catalog::path_join(assets_kense, css_file), css);

    let kui_css = kui_site::replace_all(css, "url(\"/assets/", str("url(\"", kui_site::kui_site_base(), "/assets/"));
    let kui_css_hash = sha256_prefix16(kui_css);
    let kui_css_file = str("site-", kui_css_hash, ".css");
    if !kense_only {
        put_file(kui_catalog::path_join(assets_kui, kui_css_file), kui_css);
    }

    let appearance_js = kui_site::read_text(kui_catalog::path_join(site_root, "shell/appearance.js"));
    let kense_includes = str(
        "<link rel=\"stylesheet\" href=\"/assets/", css_file,
        "\"><link rel=\"modulepreload\" href=\"/assets/client/", client_hash,
        "/site.js\"><script type=\"module\" src=\"/assets/client/", client_hash, "/boot.js\"></script>"
    );
    let kui_base_url = kui_site::kui_site_base();
    let kui_includes = str(
        "<link rel=\"stylesheet\" href=\"", kui_base_url, "/assets/", kui_css_file,
        "\"><link rel=\"modulepreload\" href=\"", kui_base_url, "/assets/client/", client_hash,
        "/site.js\"><script type=\"module\" src=\"", kui_base_url, "/assets/client/", client_hash, "/boot.js\"></script>"
    );

    // 4. Load all 36 localized KUI component documentation JSONs + labels.json (skipped in --kense-only mode)
    var db = kui_site::DocsDb { .. };
    if !kense_only {
        kui_site::load_docs_db(site_root, db);
    }

    // 5. Compute deterministic SPA stamp
    var stamp_seed: u8[>..] = [];
    stamp_seed.append(rev);
    stamp_seed.append(client_hash);
    stamp_seed.append(kui_css_hash);
    let stamp = sha256_prefix16(stamp_seed);
    let kense_gpui_base = str("/stories/v/", rev);

    // 5b. Load KStore catalog (prefers sibling ../kstore/web/public/catalog.json, falls back to website/site/store/catalog.json)
    let store_catalog = kui_site::load_kstore_catalog(root, site_root);
    let store_app_ids = kui_site::store_collect_app_ids(store_catalog);
    put_file(kui_catalog::path_join(assets_kense, "kstore-catalog.json"), store_catalog);

    let locales: bool[2] = [false, true];
    var kense_pages: i64 = 0;
    var kui_pages: i64 = 0;
    var kui_docs_llms_md: u8[>..] = [];
    kui_docs_llms_md.append("# KUI Documentation Index\n\n> Standalone bilingual documentation for KUI (pure-K + official KGPUI v1.1.2).\n> Each page is available as clean Markdown below (English mirror under `/KUI/en/docs/...`).\n");

    for en in locales {
        let lang = if en { "en" } else { "zh" };
        let kense_base = if en { kui_catalog::path_join(out_kense, "en") } else { str(out_kense) };
        let kui_base = if en { kui_catalog::path_join(out_kui, "en") } else { str(out_kui) };
        let _ = kui_catalog::ensure_dir_all(kense_base);
        if !kense_only {
            let _ = kui_catalog::ensure_dir_all(kui_base);
        }

        // =================================================================
        // A. KENSE MAIN WEBSITE (`website/dist` -> https://kense-labs.github.io/)
        //    Landing page + product website navigation + KGame showcase ONLY.
        //    Zero self-contained product docs, zero embedded KUI catalog.
        // =================================================================
        write_route_page(
            kense_base, "", kui_site::company_page(site_root, en, kense_gpui_base),
            "Kense",
            kui_site::tr(en,
                "Kense builds a vertically integrated software stack across Applications (KStudio, KStore, KTrade, KGame, KX, KOffice, Koko), Infrastructure (Kfik, KStack, K3s, KRun, KFS, KMQ), and Engineering Foundation (K Language, KAct, KBoot, KUI, KGPUI).",
                "Kense 构建全栈自研软件生态：产品应用（KStudio、KStore、KTrade、KGame、KX、KOffice、Koko）、基础设施（Kfik、KStack、K3s、KRun、KFS、KMQ）与工程底座（K 语言、KAct、KBoot、KUI、KGPUI）。"
            ),
            en, kui_site::SiteKind.Company, appearance_js, stamp, kense_includes
        );
        kense_pages += 1;

        write_route_page(
            kense_base, "store", kui_site::store_page(en, store_catalog),
            kui_site::tr(en, "Kense App Store — Curated Desktop & Agent Applications", "Kense 应用商店 — 精选桌面与智能体应用目录"),
            kui_site::tr(en,
                "Browse, filter, try live, and install security-reviewed KStore applications across productivity, finance, dev, games, AI, and security.",
                "浏览、在线体验并安装经过安全审核与隔离验证的 KStore 桌面与智能体应用，覆盖办公、金融、研发、游戏、智能体与安全等分类。"
            ),
            en, kui_site::SiteKind.Store, appearance_js, stamp, kense_includes
        );
        kense_pages += 1;

        // Emit dedicated static bilingual per-app pages (`/store/apps/<id>/` & `/en/store/apps/<id>/`)
        var aid_st: i64 = 0;
        for ai in 0..store_app_ids.len {
            if store_app_ids[ai] == '\n' {
                let aid = store_app_ids[aid_st..ai];
                aid_st = ai + 1;
                if aid.len == 0 { continue; }
                write_route_page(
                    kense_base, str("store/apps/", aid), kui_site::store_app_page(en, aid, store_catalog),
                    str(aid, kui_site::tr(en, " · Kense Store", " · Kense 应用商店")),
                    kui_site::tr(en,
                        "Inspect KAP v1 actions, run live in the browser Playground, verify conformance vectors, and install from KStore.",
                        "查看应用 KAP v1 能力动作、在线试跑、运行一致性测试向量并获取 Kense OS 审批安装命令。"
                    ),
                    en, kui_site::SiteKind.Store, appearance_js, stamp, kense_includes
                );
                kense_pages += 1;
            }
        }

        write_route_page(
            kense_base, "kgame", kui_site::kgame_page(site_root, en, kense_gpui_base),
            kui_site::tr(en, "KGame — Native macOS studio for making games with AI agents", "KGame — 原生 macOS AI 游戏创作工作台"),
            kui_site::tr(en,
                "Create and playtest 2D and 3D games with AI agents, KX simulation, and KRun. Ships five playable templates, 60 genres, 4-pane Studio board, and automated gameplay tests.",
                "纯 K 与 KGPUI 打造的原生 macOS 游戏创作工作台，内置五款开箱即玩 KX 原型、60 种 2D/3D 类型、工作室四分屏智能体看板与 KRun 自动化试玩回归。"
            ),
            en, kui_site::SiteKind.Kgame, appearance_js, stamp, kense_includes
        );
        kense_pages += 1;

        write_route_page(
            kense_base, "kgame/download", kui_site::kgame_download_page(site_root, en),
            kui_site::tr(en, "Download KGame · macOS & Starters", "下载 KGame · macOS 与独立模板包"),
            kui_site::tr(en,
                "Download the KGame macOS Apple Silicon DMG installer or standalone starter games archive.",
                "下载 KGame macOS Apple Silicon 原生安装包或独立游戏模板包。"
            ),
            en, kui_site::SiteKind.Kgame, appearance_js, stamp, kense_includes
        );
        kense_pages += 1;

        // Lightweight redirect stubs on Kense main site (preserves legacy bookmarks & publish.yml check)
        let kense_prefix = if en { "/en" } else { "" };
        let kui_abs = kui_site::kui_abs_prefix(en);
        put_file(kui_catalog::path_join(kense_base, "kui/index.html"), redirect_html(str(kui_abs, "/"), "KUI"));
        put_file(kui_catalog::path_join(kense_base, "docs/kui/index.html"), redirect_html(str(kui_abs, "/docs/"), "KUI Docs"));
        put_file(kui_catalog::path_join(kense_base, "kwork/index.html"), redirect_html(str(kense_prefix, "/kgame/"), "KGame"));
        put_file(kui_catalog::path_join(kense_base, "kwork/download/index.html"), redirect_html(str(kense_prefix, "/kgame/download/"), "KGame"));

        // =================================================================
        // B. KUI STANDALONE WEBSITE & DOCS (`website/dist-kui` -> https://kense-labs.github.io/KUI/)
        // =================================================================
        if kense_only { continue; }
        var bundle: u8[>..] = [];
        bundle.push('{');
        var frag: u8[>..] = [];
        for idx in 0..db.entries.len {
            let cid = kui_site::db_str(db, db.entries[idx].id);
            let art = kui_site::docs_article(db, cid, en, rev);
            frag.resize(0);
            frag.append("{\"id\":");
            json::format_string(frag, cid);
            frag.append(",\"lang\":");
            json::format_string(frag, lang);
            frag.append(",\"title\":");
            json::format_string(frag, kui_site::docs_title(db, cid, en));
            frag.append(",\"description\":");
            json::format_string(frag, kui_site::docs_description(db, cid, en));
            frag.append(",\"html\":");
            json::format_string(frag, art);
            frag.push('}');
            put_file(kui_catalog::path_join(assets_kui, str("pages/", stamp, "/", lang, "/", cid, ".json")), frag);
            if idx > 0 { bundle.push(','); }
            json::format_string(bundle, cid);
            bundle.push(':');
            json::format_string(bundle, frag);
        }
        bundle.push('}');
        put_file(kui_catalog::path_join(assets_kui, str("pages/", stamp, "/", lang, ".json")), bundle);

        let kui_docs_includes = str(
            kui_includes,
            "<link rel=\"preload\" as=\"fetch\" crossorigin=\"anonymous\" href=\"", kui_base_url, "/assets/pages/", stamp, "/", lang, ".json\">"
        );

        // KUI Landing (/KUI/ and /KUI/en/)
        write_route_page(
            kui_base, "", kui_site::cover_page(site_root, en, rev),
            "KUI",
            kui_site::tr(en,
                "Build native and web interfaces with the KUI component library in K.",
                "用 KUI 的 K 语言原生组件构建桌面和 Web 界面。"
            ),
            en, kui_site::SiteKind.Kui, appearance_js, stamp, kui_includes
        );
        kui_pages += 1;

        // KUI Guide routes (/KUI/library/, /KUI/docs/, /KUI/docs/installation/, /KUI/ai/) — all in one unified docs-frame shell
        let guide_sections: (const u8[:])[4] = ["library", "docs", "installation", "ai"];
        let guide_paths: (const u8[:])[4] = ["library", "docs", "docs/installation", "ai"];
        for gi in 0..4 {
            let sec = guide_sections[gi];
            write_route_page(
                kui_base, guide_paths[gi], kui_site::docs_page(db, sec, en, rev),
                kui_site::docs_title(db, sec, en),
                kui_site::docs_description(db, sec, en),
                en, kui_site::SiteKind.Kui, appearance_js, stamp, kui_docs_includes
            );
            kui_pages += 1;
        }

        // All 396 KUI component reference pages (/KUI/components/<id>/)
        for idx in 0..db.entries.len {
            let cid = kui_site::db_str(db, db.entries[idx].id);
            write_route_page(
                kui_base, str("components/", cid), kui_site::docs_page(db, cid, en, rev),
                kui_site::docs_title(db, cid, en),
                kui_site::docs_description(db, cid, en),
                en, kui_site::SiteKind.Kui, appearance_js, stamp, kui_docs_includes
            );
            kui_pages += 1;
        }

        // Convenience redirects within KUI standalone site (keep all routes inside the unified docs-frame shell)
        let kui_pre = kui_site::kui_lang_prefix(en);
        put_file(kui_catalog::path_join(kui_base, "docs/quickstart/index.html"), redirect_html(str(kui_pre, "/docs/installation/"), "KUI Installation"));
        put_file(kui_catalog::path_join(kui_base, "docs/architecture/index.html"), redirect_html(str(kui_pre, "/docs/"), "KUI Docs"));
        put_file(kui_catalog::path_join(kui_base, "docs/reference/index.html"), redirect_html(str(kui_pre, "/docs/"), "KUI Docs"));
        put_file(kui_catalog::path_join(kui_base, "docs/troubleshooting/index.html"), redirect_html(str(kui_pre, "/docs/"), "KUI Docs"));
        put_file(kui_catalog::path_join(kui_base, "docs/kui/index.html"), redirect_html(str(kui_pre, "/docs/"), "KUI Docs"));
        put_file(kui_catalog::path_join(kui_base, "kui/index.html"), redirect_html(str(kui_pre, "/"), "KUI"));
        put_file(kui_catalog::path_join(kui_base, "kui/library/index.html"), redirect_html(str(kui_pre, "/library/"), "KUI Library"));
        put_file(kui_catalog::path_join(kui_base, "kui/ai/index.html"), redirect_html(str(kui_pre, "/ai/"), "KUI AI Guide"));
        put_file(kui_catalog::path_join(kui_base, "kui/docs/index.html"), redirect_html(str(kui_pre, "/docs/"), "KUI Docs"));
        put_file(kui_catalog::path_join(kui_base, "components/index.html"), redirect_html(str(kui_pre, "/library/"), "KUI Library"));
    }

    // Root convenience /zh/ redirects & metadata markers
    put_file(kui_catalog::path_join(out_kense, "zh/index.html"), redirect_html("/", "Kense"));
    put_file(kui_catalog::path_join(out_kense, ".nojekyll"), "");
    put_file(kui_catalog::path_join(out_kense, "site-release.txt"), stamp);

    if kense_only {
        write_stdout(str("ok: generated Kense main site only (", kense_pages, " pages -> website/dist, css=", css_file, ")\n"));
        return;
    }

    put_file(kui_catalog::path_join(out_kui, "zh/index.html"), redirect_html(str(kui_base_url, "/"), "KUI"));
    put_file(kui_catalog::path_join(out_kui, "docs/llms.txt"), kui_docs_llms_md);
    put_file(kui_catalog::path_join(out_kui, ".nojekyll"), "");
    put_file(kui_catalog::path_join(out_kui, "site-release.txt"), stamp);

    write_stdout(str(
        "ok: generated Kense main site (", kense_pages, " pages -> website/dist) + standalone KUI site & docs (",
        kui_pages, " pages, ", db.entries.len, " components -> website/dist-kui, css=", css_file, ")\n"
    ));
}
