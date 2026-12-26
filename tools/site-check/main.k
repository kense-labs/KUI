// Pure-K Static Website Integrity Verifier (`kui-site-check`).
// Verifies BOTH:
//   1. Kense main landing site (`website/dist` -> https://kense-labs.github.io/)
//   2. Standalone KUI website & docs (`website/dist-kui` -> https://kense-labs.github.io/KUI/)

import std;
import os;
import json;
import kui_catalog;
import kui_catalog.catalog;

fn str_contains(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if hay.len < needle.len { return false; }
    for i in 0..(hay.len - needle.len + 1) {
        if hay[i..(i + needle.len)] == needle { return true; }
    }
    false
}

fn ends_with(s: const u8[:], suf: const u8[:]) -> bool {
    if s.len < suf.len { return false; }
    s[s.len - suf.len..s.len] == suf
}

fn starts_with(s: const u8[:], pre: const u8[:]) -> bool {
    if s.len < pre.len { return false; }
    s[0..pre.len] == pre
}

fn is_regular_file(path: const u8[:]) -> bool {
    if is_dir(path) { return false; }
    var probe: u8[>..] = [];
    read_file(path, probe)
}

fn check_nonempty_file(path: const u8[:]) -> i64 {
    if !is_regular_file(path) {
        write_stderr(str("error: missing required file: ", path, "\n"));
        exit(1);
    }
    var buf: u8[>..] = [];
    if !read_file(path, buf) || buf.len == 0 {
        write_stderr(str("error: empty or unreadable file: ", path, "\n"));
        exit(1);
    }
    buf.len
}

fn check_absent_file(path: const u8[:]) {
    if is_regular_file(path) {
        write_stderr(str("error: forbidden file still present in output: ", path, "\n"));
        exit(1);
    }
}

fn check_frames(dist: const u8[:], id: const u8[:]) {
    let variants: (const u8[:])[4] = [".light.json", ".dark.json", ".zh.light.json", ".zh.dark.json"];
    for suffix in variants {
        let _ = check_nonempty_file(kui_catalog::path_join(dist, str("stories/v/kui-k/frames/", id, suffix)));
    }
}

fn check_css_and_client(dist: const u8[:]) -> i64, i64 {
    let assets_dir = kui_catalog::path_join(dist, "assets");
    var listing: u8[>..] = [];
    var css_size: i64 = 0;
    if list_dir(assets_dir, listing) {
        var st: i64 = 0;
        for i in 0..listing.len {
            if listing[i] == '\n' {
                let name = listing[st..i];
                st = i + 1;
                if starts_with(name, "site-") && ends_with(name, ".css") {
                    css_size = check_nonempty_file(kui_catalog::path_join(assets_dir, name));
                }
            }
        }
    }
    if css_size < 150000 {
        write_stderr(str("error: missing or truncated bundled assets/site-*.css in ", dist, "\n"));
        exit(1);
    }

    let client_root = kui_catalog::path_join(assets_dir, "client");
    var clist: u8[>..] = [];
    var found_boot = false;
    var solids_bytes: i64 = 0;
    if list_dir(client_root, clist) {
        var st: i64 = 0;
        for i in 0..clist.len {
            if clist[i] == '\n' {
                let hdir = clist[st..i];
                st = i + 1;
                if hdir.len == 0 { continue; }
                let boot_p = kui_catalog::path_join(kui_catalog::path_join(client_root, hdir), "boot.js");
                let sol_p = kui_catalog::path_join(kui_catalog::path_join(client_root, hdir), "solids.bin");
                if is_regular_file(boot_p) {
                    let _ = check_nonempty_file(boot_p);
                    found_boot = true;
                }
                if is_regular_file(sol_p) {
                    solids_bytes = check_nonempty_file(sol_p);
                }
            }
        }
    }
    if !found_boot {
        write_stderr(str("error: missing assets/client/*/boot.js in ", dist, "\n"));
        exit(1);
    }
    if solids_bytes < 50000 {
        write_stderr(str("error: missing or truncated pure-K assets/client/*/solids.bin in ", dist, "\n"));
        exit(1);
    }
    return css_size, solids_bytes;
}

fn main() {
    let argv = args();
    var dist_kense: const u8[:] = "website/dist";
    var dist_kui: const u8[:] = "website/dist-kui";
    var kense_only = false;
    var pos: i64 = 0;
    for i in 1..argv.len {
        if argv[i] == "--kense-only" {
            kense_only = true;
        } else if pos == 0 {
            dist_kense = argv[i];
            pos += 1;
        } else if pos == 1 {
            dist_kui = argv[i];
            pos += 1;
        }
    }

    if !is_dir(dist_kense) {
        write_stderr(str("error: missing Kense dist directory: ", dist_kense, "\n"));
        exit(1);
    }
    if !kense_only && !is_dir(dist_kui) {
        write_stderr(str("error: missing KUI dist directory: ", dist_kui, "\n"));
        exit(1);
    }

    // =========================================================================
    // 1. Verify Kense main landing site (`website/dist`) — ZERO 396-component WASM bloat!
    // =========================================================================
    let kense_required: (const u8[:])[15] = [
        "index.html",
        "en/index.html",
        "store/index.html",
        "en/store/index.html",
        "store/apps/brief-kit/index.html",
        "en/store/apps/brief-kit/index.html",
        "assets/kstore-catalog.json",
        "kgame/index.html",
        "en/kgame/index.html",
        "kgame/download/index.html",
        "en/kgame/download/index.html",
        "kui/index.html",
        "en/kui/index.html",
        "docs/kui/index.html",
        "en/docs/kui/index.html",
    ];
    for rel in kense_required {
        let _ = check_nonempty_file(kui_catalog::path_join(dist_kense, rel));
    }

    // Ensure Kense main site does NOT self-contain other products' docs or KUI 396-component WASM/catalog
    let kense_forbidden: (const u8[:])[16] = [
        "docs/index.html",
        "en/docs/index.html",
        "docs/kstack/index.html",
        "docs/kfik/index.html",
        "docs/klang/index.html",
        "docs/kstudio/index.html",
        "docs/kgame/index.html",
        "docs/krun/index.html",
        "docs/llms.txt",
        "assets/docs-search-zh.json",
        "assets/docs-search-en.json",
        "kui/library/index.html",
        "kui/components/button/index.html",
        "r/catalog.json",
        "stories/v/kui-k/kui_web.wasm",
        "stories/v/kui-k/index.html",
    ];
    for rel in kense_forbidden {
        check_absent_file(kui_catalog::path_join(dist_kense, rel));
    }

    let kense_css_size, kense_solids = check_css_and_client(dist_kense);

    var home_zh: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kense, "index.html"), home_zh);
    if !str_contains(home_zh, "lang=\"zh-CN\"") || !str_contains(home_zh, "data-kense-solid") {
        write_stderr("error: Kense index.html missing expected home markers\n");
        exit(1);
    }
    if !str_contains(home_zh, "data-kense-nav-cluster") || !str_contains(home_zh, "kense-mega-products") || !str_contains(home_zh, "data-kense-menu-toggle=\"products\"") || !str_contains(home_zh, "data-kense-nav-veil") || !str_contains(home_zh, "href=\"/store/\"") || !str_contains(home_zh, "href=\"/#capabilities\"") || !str_contains(home_zh, "href=\"/#architecture\"") {
        write_stderr("error: Kense index.html missing expected topbar horizontal navigation\n");
        exit(1);
    }
    if str_contains(home_zh, "id=\"start\"") || str_contains(home_zh, "href=\"/#start\"") || str_contains(home_zh, "id=\"principles\"") || str_contains(home_zh, "kense-mega-head") {
        write_stderr("error: Kense index.html still contains removed #start, #principles, or mega-head\n");
        exit(1);
    }
    if str_contains(home_zh, "kense-mega-developers") || str_contains(home_zh, "data-kense-menu-toggle=\"developers\"") {
        write_stderr("error: Kense index.html still contains removed Developers topbar menu\n");
        exit(1);
    }
    if str_contains(home_zh, "id=\"experience\"") || str_contains(home_zh, "href=\"/#experience") {
        write_stderr("error: Kense index.html still contains removed #experience section or links\n");
        exit(1);
    }
    if str_contains(home_zh, "href=\"/docs/") || str_contains(home_zh, "href=\"/kui/") {
        write_stderr("error: Kense index.html still contains legacy /docs/ or /kui/ links\n");
        exit(1);
    }
    if !str_contains(home_zh, "https://kense-labs.github.io/KUI/") {
        write_stderr("error: Kense index.html missing link to standalone KUI site\n");
        exit(1);
    }
    if !str_contains(home_zh, "id=\"products-kstudio\"") || !str_contains(home_zh, "data-kense-solid=\"studio\"") || !str_contains(home_zh, "https://github.com/kense-labs/kstudio") {
        write_stderr("error: Kense index.html missing KStudio product card, 3D solid, or GitHub link\n");
        exit(1);
    }
    if !str_contains(home_zh, "id=\"products-ktrade\"") || !str_contains(home_zh, "data-kense-solid=\"kcode\"") || !str_contains(home_zh, "https://kense-labs.github.io/ktrade/") {
        write_stderr("error: Kense index.html missing KTrade product card, 3D solid, or site link\n");
        exit(1);
    }
    if !str_contains(home_zh, "id=\"products-kact\"") || !str_contains(home_zh, "data-kense-solid=\"kact\"") || !str_contains(home_zh, "https://kense-labs.github.io/kact/") {
        write_stderr("error: Kense index.html missing KAct product card, 3D solid, or site link\n");
        exit(1);
    }
    if !str_contains(home_zh, "https://kense-labs.github.io/kstack-docs/README.zh-CN.html") || str_contains(home_zh, "href=\"/#products-kstack\"") {
        write_stderr("error: Kense index.html must link KStack to https://kense-labs.github.io/kstack-docs/README.zh-CN.html\n");
        exit(1);
    }
    if !str_contains(home_zh, "kense-eco-foundation") || !str_contains(home_zh, "kense-eco-more") || !str_contains(home_zh, "https://kense-labs.github.io/kboot/README.zh-CN.html") || !str_contains(home_zh, "https://kense-labs.github.io/kfik/README.zh-CN.html") || !str_contains(home_zh, "id=\"products-kboot\"") || !str_contains(home_zh, "data-kense-solid=\"kboot\"") || !str_contains(home_zh, "id=\"products-k3s\"") || !str_contains(home_zh, "data-kense-solid=\"k3s\"") || !str_contains(home_zh, "https://kense-labs.github.io/k3s/README.zh-CN.html") || !str_contains(home_zh, "产品应用") || !str_contains(home_zh, "基础设施") || !str_contains(home_zh, "工程底座") {
        write_stderr("error: Kense index.html missing aligned 3-layer nav/products/architecture or KBoot/K3s/Kfik links\n");
        exit(1);
    }

    var home_en: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kense, "en/index.html"), home_en);
    if !str_contains(home_en, "lang=\"en\"") || !str_contains(home_en, "data-kense-nav-cluster") || !str_contains(home_en, "kense-mega-products") || !str_contains(home_en, "href=\"/en/store/\"") || !str_contains(home_en, "href=\"/en/#capabilities\"") || !str_contains(home_en, "href=\"/en/#architecture\"") || !str_contains(home_en, "id=\"products-kstudio\"") || !str_contains(home_en, "data-kense-solid=\"studio\"") || !str_contains(home_en, "id=\"products-ktrade\"") || !str_contains(home_en, "https://kense-labs.github.io/ktrade/?lang=en") || !str_contains(home_en, "id=\"products-kact\"") || !str_contains(home_en, "data-kense-solid=\"kact\"") || !str_contains(home_en, "https://kense-labs.github.io/kact/en/") || !str_contains(home_en, "id=\"products-kboot\"") || !str_contains(home_en, "data-kense-solid=\"kboot\"") || !str_contains(home_en, "id=\"products-k3s\"") || !str_contains(home_en, "data-kense-solid=\"k3s\"") || !str_contains(home_en, "https://kense-labs.github.io/k3s/") || !str_contains(home_en, "Applications") || !str_contains(home_en, "Infrastructure") || !str_contains(home_en, "Engineering Foundation") || str_contains(home_en, "kense-mega-head") || !str_contains(home_en, "https://kense-labs.github.io/kstack-docs/") || !str_contains(home_en, "kense-eco-foundation") || !str_contains(home_en, "kense-eco-more") || !str_contains(home_en, "https://kense-labs.github.io/kboot/") || !str_contains(home_en, "https://kense-labs.github.io/kfik/") || str_contains(home_en, "href=\"/en/#products-kstack\"") || str_contains(home_en, "id=\"start\"") || str_contains(home_en, "href=\"/en/#start\"") || str_contains(home_en, "id=\"principles\"") || str_contains(home_en, "kense-mega-developers") || str_contains(home_en, "id=\"experience\"") || str_contains(home_en, "href=\"/en/#experience") || str_contains(home_en, "href=\"/en/docs/") || str_contains(home_en, "href=\"/en/kui/") {
        write_stderr("error: Kense en/index.html failed clean navigation checks\n");
        exit(1);
    }

    var store_zh: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kense, "store/index.html"), store_zh);
    if !str_contains(store_zh, "lang=\"zh-CN\"") || !str_contains(store_zh, "data-kstore-root") || !str_contains(store_zh, "id=\"apps\"") || !str_contains(store_zh, "id=\"kstore-catalog-data\"") || !str_contains(store_zh, "data-kense-solid=\"agent\"") || !str_contains(store_zh, "data-hero-floor") || !str_contains(store_zh, "href=\"/store/\" aria-current=\"page\"") {
        write_stderr("error: Kense store/index.html missing expected store markers\n");
        exit(1);
    }
    var store_en: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kense, "en/store/index.html"), store_en);
    if !str_contains(store_en, "lang=\"en\"") || !str_contains(store_en, "data-kstore-root") || !str_contains(store_en, "id=\"apps\"") || !str_contains(store_en, "id=\"kstore-catalog-data\"") || !str_contains(store_en, "data-kense-solid=\"agent\"") || !str_contains(store_en, "data-hero-floor") || !str_contains(store_en, "href=\"/en/store/\" aria-current=\"page\"") {
        write_stderr("error: Kense en/store/index.html missing expected store markers\n");
        exit(1);
    }

    var kui_redir: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kense, "kui/index.html"), kui_redir);
    if !str_contains(kui_redir, "https://kense-labs.github.io/KUI/") {
        write_stderr("error: Kense kui/index.html must redirect to https://kense-labs.github.io/KUI/\n");
        exit(1);
    }

    if kense_only {
        write_stdout(str(
            "ok: website/dist (Kense landing + KStore + KGame, CSS=", kense_css_size,
            " B, solids.bin=", kense_solids, " B, 0 embedded docs, 0 WASM bloat) verified!\n"
        ));
        return;
    }

    // =========================================================================
    // 2. Verify standalone KUI website & docs (`website/dist-kui`)
    // =========================================================================
    let kui_required: (const u8[:])[19] = [
        "index.html",
        "en/index.html",
        "library/index.html",
        "en/library/index.html",
        "ai/index.html",
        "en/ai/index.html",
        "docs/index.html",
        "en/docs/index.html",
        "docs/installation/index.html",
        "en/docs/installation/index.html",
        "docs/llms.txt",
        "llms.txt",
        "r/catalog.json",
        "r/_preview_hashes.json",
        "stories/v/kui-k/index.html",
        "stories/v/kui-k/preview.js",
        "stories/v/kui-k/kui_web.wasm",
        "stories/v/kui-k/fonts/KUIStorySans.ttf",
        "stories/v/kui-k/frames/gallery.light.json",
    ];
    for rel in kui_required {
        let _ = check_nonempty_file(kui_catalog::path_join(dist_kui, rel));
    }

    let kui_css_size, _ = check_css_and_client(dist_kui);

    // Check SPA bundles under dist-kui/assets/pages/<stamp>/{zh,en}.json
    let kui_assets = kui_catalog::path_join(dist_kui, "assets");
    let pages_root = kui_catalog::path_join(kui_assets, "pages");
    var plist: u8[>..] = [];
    var spa_zh_count: i64 = 0;
    var spa_en_count: i64 = 0;
    if list_dir(pages_root, plist) {
        var st: i64 = 0;
        for i in 0..plist.len {
            if plist[i] == '\n' {
                let stamp = plist[st..i];
                st = i + 1;
                if stamp.len == 0 { continue; }
                let sdir = kui_catalog::path_join(pages_root, stamp);
                let zh_p = kui_catalog::path_join(sdir, "zh.json");
                let en_p = kui_catalog::path_join(sdir, "en.json");
                if is_regular_file(zh_p) && is_regular_file(en_p) {
                    var zh_raw: u8[>..] = [];
                    var en_raw: u8[>..] = [];
                    let _ = read_file(zh_p, zh_raw);
                    let _ = read_file(en_p, en_raw);
                    var zn: json::Node[>..] = [];
                    var zd: u8[>..] = [];
                    let zr, zerr = json::parse(zh_raw, zn, zd);
                    if zerr.len == 0 && zr {
                        var c .= zr.first;
                        while c { spa_zh_count += 1; c .= c.next; }
                    }
                    var en_nodes: json::Node[>..] = [];
                    var ed: u8[>..] = [];
                    let er, eerr = json::parse(en_raw, en_nodes, ed);
                    if eerr.len == 0 && er {
                        var c .= er.first;
                        while c { spa_en_count += 1; c .= c.next; }
                    }
                }
            }
        }
    }
    if spa_zh_count < 395 || spa_en_count < 395 {
        write_stderr(str("error: expected >= 395 SPA docs entries in dist-kui, got zh=", spa_zh_count, " en=", spa_en_count, "\n"));
        exit(1);
    }

    // Check r/catalog.json (397 entries) and all 396 component pages under components/<id>/
    var cat_raw: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kui, "r/catalog.json"), cat_raw);
    var cat_nodes: json::Node[>..] = [];
    var cat_dec: u8[>..] = [];
    let cat_root, cerr = json::parse(cat_raw, cat_nodes, cat_dec);
    if cerr.len > 0 || !cat_root {
        write_stderr("error: invalid dist-kui/r/catalog.json\n");
        exit(1);
    }
    var mobile_raw: u8[>..] = [];
    if !read_file(kui_catalog::path_join(dist_kui, "stories/v/kui-k/frames/mobile.txt"), mobile_raw) {
        write_stderr("error: missing mobile preview manifest in dist-kui\n");
        exit(1);
    }
    let mobile_list = str("\n", mobile_raw, "\n");
    var mobile_count: i64 = 0;
    var cat_count: i64 = 0;
    var item .= cat_root.first;
    while item {
        cat_count += 1;
        let name_n .= json::member(item, "name");
        let cid, ok = json::as_string(name_n);
        if !ok || cid.len == 0 {
            write_stderr("error: catalog entry missing name\n");
            exit(1);
        }
        let _ = check_nonempty_file(kui_catalog::path_join(dist_kui, str("r/", cid, ".json")));
        let _ = check_nonempty_file(kui_catalog::path_join(dist_kui, str("md/", cid, ".md")));
        check_frames(dist_kui, cid);
        if str_contains(mobile_list, str("\n", cid, "\n")) {
            check_frames(dist_kui, str(cid, ".mobile"));
            mobile_count += 1;
        }
        if cid != "kui-foundation" {
            let _ = check_nonempty_file(kui_catalog::path_join(dist_kui, str("components/", cid, "/index.html")));
            let _ = check_nonempty_file(kui_catalog::path_join(dist_kui, str("en/components/", cid, "/index.html")));
        }
        item .= item.next;
    }
    if cat_count != 397 {
        write_stderr(str("error: expected 397 catalog items in dist-kui, found ", cat_count, "\n"));
        exit(1);
    }
    if mobile_count < 111 {
        write_stderr(str("error: expected at least 111 mobile previews, found ", mobile_count, "\n"));
        exit(1);
    }

    var hash_raw: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kui, "r/_preview_hashes.json"), hash_raw);
    var h_nodes: json::Node[>..] = [];
    var h_dec: u8[>..] = [];
    let h_root, herr = json::parse(hash_raw, h_nodes, h_dec);
    var hash_count: i64 = 0;
    if herr.len == 0 && h_root {
        var c .= h_root.first;
        while c { hash_count += 1; c .= c.next; }
    }
    if hash_count < 400 {
        write_stderr(str("error: expected >= 400 SHA-256 hashes, found ", hash_count, "\n"));
        exit(1);
    }

    // Content assertions for KUI standalone site
    var cover_zh: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kui, "index.html"), cover_zh);
    if !str_contains(cover_zh, "mission-control") || !str_contains(cover_zh, "glow-keyboard") || !str_contains(cover_zh, "<meta name=\"kui-base\" content=\"/KUI\">") {
        write_stderr("error: dist-kui/index.html missing flagship story or /KUI base markers\n");
        exit(1);
    }
    if str_contains(cover_zh, "id=\"cover-guide\"") || str_contains(cover_zh, "kense-mega-developers") {
        write_stderr("error: dist-kui/index.html contains removed cover-guide or legacy developers menu\n");
        exit(1);
    }
    if !str_contains(cover_zh, "data-kense-nav-cluster") || !str_contains(cover_zh, "kense-mega-products") || !str_contains(cover_zh, "footer-company-shell") {
        write_stderr("error: dist-kui/index.html missing unified Kense topnav mega-menu or footer\n");
        exit(1);
    }
    if !str_contains(cover_zh, "id=\"k-btt-fab\"") || !str_contains(cover_zh, "k-btt-ring-fill") {
        write_stderr("error: dist-kui/index.html missing scroll progress back-to-top FAB\n");
        exit(1);
    }

    var btn_zh: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kui, "components/button/index.html"), btn_zh);
    if !str_contains(btn_zh, "data-preview-mode=\"mobile\"") || !str_contains(btn_zh, "data-accent-value=\"blue\"") || !str_contains(btn_zh, "/KUI/stories/v/kui-k/") {
        write_stderr("error: dist-kui/components/button/index.html missing expected preview controls or /KUI story base\n");
        exit(1);
    }
    if !str_contains(btn_zh, "data-kense-nav-cluster") || !str_contains(btn_zh, "kense-mega-products") || !str_contains(btn_zh, "footer-company-shell") || !str_contains(btn_zh, "id=\"k-btt-fab\"") {
        write_stderr("error: dist-kui/components/button/index.html missing unified Kense nav, footer, or back-to-top FAB\n");
        exit(1);
    }

    var btn_en: u8[>..] = [];
    let _ = read_file(kui_catalog::path_join(dist_kui, "en/components/button/index.html"), btn_en);
    if !str_contains(btn_en, "lang=\"en\"") || !str_contains(btn_en, "Button") {
        write_stderr("error: dist-kui/en/components/button/index.html missing English markers\n");
        exit(1);
    }

    // Verify bilingual KUI guide pages stay inside the unified docs-frame shell (no separate kpd-shell layout)
    let guide_rel: (const u8[:])[3] = ["docs/index.html", "docs/installation/index.html", "ai/index.html"];
    for rel_zh in guide_rel {
        let rel_en = str("en/", rel_zh);
        var pd_zh: u8[>..] = [];
        let _ = read_file(kui_catalog::path_join(dist_kui, rel_zh), pd_zh);
        if !str_contains(pd_zh, "class=\"docs-frame\"") || !str_contains(pd_zh, "data-docs-sidebar") || str_contains(pd_zh, "class=\"kpd-shell\"") || !str_contains(pd_zh, "id=\"k-btt-fab\"") || !str_contains(pd_zh, "lang=\"zh-CN\"") || !str_contains(pd_zh, "<meta name=\"kui-base\" content=\"/KUI\">") {
            write_stderr(str("error: dist-kui/", rel_zh, " failed unified docs-frame shell checks\n"));
            exit(1);
        }
        var pd_en: u8[>..] = [];
        let _ = read_file(kui_catalog::path_join(dist_kui, rel_en), pd_en);
        if !str_contains(pd_en, "class=\"docs-frame\"") || !str_contains(pd_en, "data-docs-sidebar") || str_contains(pd_en, "class=\"kpd-shell\"") || !str_contains(pd_en, "lang=\"en\"") {
            write_stderr(str("error: dist-kui/", rel_en, " failed English unified docs-frame shell checks\n"));
            exit(1);
        }
    }

    write_stdout(str(
        "ok: website/dist (Kense landing, CSS=", kense_css_size, " B, solids.bin=", kense_solids,
        " B, 0 embedded docs) + website/dist-kui (standalone KUI site & docs, CSS=", kui_css_size,
        " B, ", spa_zh_count, " SPA fragments, ", cat_count, " r/*.json, ", hash_count,
        " SHA-256 hashes, ", mobile_count, " mobile previews) verified!\n"
    ));
}
