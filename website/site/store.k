// Bilingual Kense App Store (`/store/`, `/en/store/`, and `/store/apps/<id>/`).
// Kense Studio Edition: real interactive Pure-K WebGL 3D industrial sculptures (`solids.bin`),
// optical gradient floor, WebGL heat-flow capsule, liquid-meniscus command dock, borderless
// warm-porcelain plinths (`--plinth-bg`), interactive KAP v1 Playground, 30/30 conformance runner,
// KAP-01..10 spec, and monorepo scaffold generator.

namespace kui_site;

import std;
import os;
import json;
import kui_catalog.catalog;
import .util;
import .shell;

fn store_page_count(total_items: i64, page_size: i64) -> i64 {
    assert(total_items >= 0 && total_items <= 1000000);
    assert(page_size >= 1 && page_size <= 1000);
    if total_items == 0 { return 0; }
    let pages = (total_items + page_size - 1) / page_size;
    if pages < 1 { 1 } else if pages > total_items { total_items } else { pages }
}

fn store_clamp_limit(limit: i64, total: i64) -> i64 {
    assert(limit >= 0 && limit <= 1000000);
    assert(total >= 0 && total <= 1000000);
    if limit > total { total } else { limit }
}

fn store_is_valid_id_byte(b: u8) -> bool {
    (b >= 'a' && b <= 'z') || (b >= '0' && b <= '9') || b == '-'
}

fn store_is_valid_app_id(s: const u8[:]) -> bool {
    if s.len == 0 || s.len > 24 { return false; }
    if s[0] == '-' { return false; }
    for i in 0..s.len {
        if !store_is_valid_id_byte(s[i]) { return false; }
    }
    true
}

fn store_safe_inline_json(raw: const u8[:]) -> u8[>..] {
    let s1 = replace_all(raw, "</", "<\\/");
    replace_all(s1, "<!--", "<\\!--")
}

fn try_read_nonempty(path: const u8[:], out: u8[>..]&) -> bool {
    if is_dir(path) { return false; }
    out.resize(0);
    read_file(path, out) && out.len > 2
}

fn load_kstore_catalog(kui_root: const u8[:], site_root: const u8[:]) -> u8[>..] {
    var buf: u8[>..] = [];
    let parent = kui_catalog::parent_dir(kui_root);
    if parent.len > 0 {
        let live_pub = kui_catalog::path_join(parent, "kstore/web/public/catalog.json");
        if try_read_nonempty(live_pub, buf) && store_collect_app_ids(buf).len > 0 { return buf; }
        let live_gen = kui_catalog::path_join(parent, "kstore/web/src/generated/catalog.json");
        if try_read_nonempty(live_gen, buf) && store_collect_app_ids(buf).len > 0 { return buf; }
    }
    read_text(kui_catalog::path_join(site_root, "store/catalog.json"))
}

// Extract newline-separated validated app IDs from `kstore-catalog.json` so main.k
// can statically generate `/store/apps/<id>/index.html` and `/en/store/apps/<id>/index.html`.
fn store_collect_app_ids(catalog_json: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var nodes: json::Node[>..] = [];
    var data: u8[>..] = [];
    let root, err = json::parse(catalog_json, nodes, data);
    if err.len > 0 || !root { return out; }
    let apps .= json::member(root, "apps");
    if !apps { return out; }
    var item .= apps.first;
    while item {
        let id_node .= json::member(item, "id");
        let id, ok = json::as_string(id_node);
        if ok && store_is_valid_app_id(id) {
            out.append(id);
            out.push('\n');
        }
        item .= item.next;
    }
    out
}

fn store_search_icon() -> const u8[:] {
    "<svg class=\"ks-icon\" width=\"16\" height=\"16\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.85\" stroke-linecap=\"round\" stroke-linejoin=\"round\" aria-hidden=\"true\"><circle cx=\"11\" cy=\"11\" r=\"6.5\"/><path d=\"m16 16 4.5 4.5\"/></svg>"
}

fn store_arrow_svg() -> const u8[:] {
    "<svg class=\"kense-action-arrow\" width=\"22\" height=\"18\" viewBox=\"0 0 24 20\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\" aria-hidden=\"true\" focusable=\"false\"><path class=\"kense-action-shaft\" d=\"M3 10H19\"/><path class=\"kense-action-tip\" d=\"m3 6 4 4-4 4\"/></svg>"
}

fn store_copy_icons() -> const u8[:] {
    "<span class=\"kense-copy-mark\" aria-hidden=\"true\"><span class=\"kense-icon\"><svg width=\"15\" height=\"15\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><rect x=\"9\" y=\"9\" width=\"11\" height=\"11\" rx=\"2\"/><path d=\"M5 15V5a2 2 0 0 1 2-2h10\"/></svg></span><span class=\"kense-icon kense-icon-check\"><svg width=\"15\" height=\"15\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M5 12.5 9.5 17 19 7.5\"/></svg></span></span>"
}

fn store_page(en: bool, catalog_json: const u8[:]) -> u8[>..] {
    let lang_attr = tr(en, "en", "zh");
    let store_prefix = if en { "/en/store" } else { "/store" };
    let safe_json = store_safe_inline_json(catalog_json);
    let _ = store_page_count(16, 24);
    let _ = store_clamp_limit(24, 16);

    var out: u8[>..] = [];
    out.append(str(
        "<main class=\"kense-store-page\" id=\"top\" data-kstore-root data-mode=\"index\" data-lang=\"", lang_attr,
        "\" data-store-prefix=\"", store_prefix, "\" data-catalog-url=\"/assets/kstore-catalog.json\">\n"
    ));

    // =========================================================================
    // 1. Studio Kinetic Optical Hero + Floating Pure-K WebGL 3D App Dock
    // =========================================================================
    out.append("<section class=\"kense-hero ks-hero\" data-kense-hero aria-labelledby=\"ks-hero-title\">\n");
    out.append("  <div class=\"kense-hero-optics\" data-kense-optics aria-hidden=\"true\">\n");
    out.append("    <div class=\"kense-optics-glow\"></div>\n");
    out.append("    <canvas class=\"kense-hero-floor\" data-hero-floor width=\"160\" height=\"96\" hidden></canvas>\n");
    out.append("  </div>\n");
    out.append("  <div class=\"kense-shell ks-hero-grid\">\n");
    out.append("    <div class=\"ks-hero-pitch\">\n");
    out.append(str(
        "      <p class=\"kense-family-layer ks-hero-kicker\">KStore · kense-os.kap.v1</p>\n",
        "      <h1 id=\"ks-hero-title\" class=\"ks-hero-title\">",
        tr(en, "Kense App Store", "Kense 应用商店"),
        "</h1>\n",
        "      <p class=\"ks-hero-lead\">",
        tr(
            en,
            "Verified pure-K applications for humans and agents. Every package carries k verify formal proofs, KAP&#8209;07 archive approval, and deterministic JSONL execution inside an offline KNix sandbox.",
            "面向人机协同的可信纯 K 应用目录。每款应用经 k verify 形式化证明、KAP&#8209;07 摘要审批，并在离线 KNix 沙箱内通过确定性 JSONL 协议运行。"
        ),
        "</p>\n"
    ));

    // Sculpted Capsule Search Combobox (`/` shortcut + live suggestions)
    out.append("      <form role=\"search\" action=\"#apps\" method=\"get\" class=\"ks-hero-search\" data-ks-hero-search>\n");
    out.append(str("        <label class=\"sr-only\" for=\"ks-hero-q\">", tr(en, "Search KStore apps, categories, or KAP actions", "搜索 KStore 应用、分类或 KAP 动作"), "</label>\n"));
    out.append(str(
        "        ", store_search_icon(),
        "<input id=\"ks-hero-q\" name=\"q\" type=\"search\" placeholder=\"",
        tr(en, "Search apps, actions, or subsystems", "搜索应用、动作或子系统"),
        "\" autocomplete=\"off\" role=\"combobox\" aria-autocomplete=\"list\" aria-expanded=\"false\" aria-controls=\"ks-suggest\">",
        "<kbd class=\"ks-kbd\" aria-hidden=\"true\">/</kbd>\n"
    ));
    out.append(str("        <ul id=\"ks-suggest\" class=\"ks-suggest\" role=\"listbox\" aria-label=\"", tr(en, "Matching applications", "匹配的应用"), "\" hidden></ul>\n"));
    out.append("      </form>\n");

    // Signature Kense WebGL Heat-Flow Primary Capsule + Outline Secondary Pill
    out.append("      <div class=\"ks-hero-actions\">\n");
    out.append(str(
        "        <a class=\"kense-pill kense-pill--heat\" data-heat-flow href=\"#apps\">",
        "<canvas class=\"kense-heat-canvas\" aria-hidden=\"true\"></canvas>",
        "<span class=\"kense-pill-content\"><span class=\"kense-action-content\"><span class=\"kense-action-label\" data-ks-browse-label>",
        tr(en, "Browse all apps", "浏览全部应用"),
        "</span>", store_arrow_svg(), "</span></span></a>\n"
    ));
    out.append(str(
        "        <a class=\"kense-pill kense-pill--outline\" href=\"#protocol\"><span>",
        tr(en, "KAP&nbsp;v1 &amp; Publish", "KAP&nbsp;v1 协议与上架"), "</span></a>\n"
    ));
    out.append("      </div>\n");

    // Quiet Monochrome Spec Summary (zero boxed KPI dashboard clutter, zero orphan wrap dots)
    out.append(str(
        "      <p class=\"ks-hero-spec\" aria-label=\"", tr(en, "Catalog metrics", "目录指标"), "\">",
        "<span class=\"ks-spec-item\"><strong data-ks-stat=\"apps\">16</strong><span>", tr(en, "apps", "款应用"), "</span></span>",
        "<span class=\"ks-spec-item\"><strong data-ks-stat=\"categories\">8</strong><span>", tr(en, "categories", "大分类"), "</span></span>",
        "<span class=\"ks-spec-item\"><strong data-ks-stat=\"actions\">23</strong><span>", tr(en, "KAP actions", "项 KAP 动作"), "</span></span>",
        "<span class=\"ks-spec-item\"><strong data-ks-stat=\"conformance\">30</strong><span>", tr(en, "vectors", "一致性用例"), "</span></span>",
        "<span class=\"ks-spec-item\"><strong data-ks-stat=\"contracts\">56</strong><span>", tr(en, "proofs", "形式化契约"), "</span></span>",
        "</p>\n"
    ));
    out.append("    </div>\n");

    // Right Column: Unframed Interactive WebGL PBR 3D App Dock (`solids.bin` scene: `agent`)
    out.append("    <div class=\"ks-hero-stage\" data-solid-entrance=\"pending\">\n");
    out.append("      <div class=\"kense-solid ks-hero-solid\" data-kense-solid=\"agent\" aria-hidden=\"true\">\n");
    out.append("        <svg class=\"kense-solid-fallback\" viewBox=\"0 0 440 330\" fill=\"none\" aria-hidden=\"true\">\n");
    out.append("          <ellipse cx=\"220\" cy=\"276\" rx=\"152\" ry=\"18\" fill=\"currentColor\" opacity=\"0.06\"/>\n");
    out.append("          <rect x=\"96\" y=\"74\" width=\"84\" height=\"148\" rx=\"10\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/>\n");
    out.append("          <rect x=\"178\" y=\"56\" width=\"84\" height=\"166\" rx=\"10\" fill=\"#2563EB\" opacity=\"0.9\"/>\n");
    out.append("          <rect x=\"260\" y=\"82\" width=\"84\" height=\"140\" rx=\"10\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/>\n");
    out.append("          <path d=\"M78 138h92l16-18h176v126a16 16 0 0 1-16 16H94a16 16 0 0 1-16-16Z\" fill=\"var(--surface-muted)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/>\n");
    out.append("        </svg>\n");
    out.append("        <canvas width=\"760\" height=\"570\"></canvas>\n");
    out.append("      </div>\n");
    out.append(str(
        "      <div class=\"ks-hero-picks-bar\" aria-label=\"", tr(en, "Featured quick launch", "精选快速试跑"), "\">\n",
        "        <span class=\"ks-hero-picks-label\">", tr(en, "Featured", "精选直达"), "</span>\n",
        "        <div class=\"ks-hero-picks\" data-ks-picks></div>\n",
        "      </div>\n"
    ));
    out.append("    </div>\n");
    out.append("  </div>\n");

    // Bottom Floating WebGL Liquid-Meniscus Command Dock (exact Kense homepage component)
    out.append("  <div class=\"kense-command-dock\" data-command-dock>");
    out.append(str(
        "<button type=\"button\" data-kui-control=\"button\" data-variant=\"secondary\" style=\"--kui-height:44px;--kui-radius:8px\" class=\"kense-dock-btn\" data-dock-button ",
        "data-copy=\"git clone git@github.com:kense-labs/kstore.git && cd kstore && make check\" data-kind=\"command\" ",
        "aria-label=\"", tr(en, "Copy KStore quickstart command", "复制 KStore 快速验证命令"), "\">",
        "<canvas class=\"kense-dock-shape\" data-dock-shape aria-hidden=\"true\"></canvas>",
        "<span class=\"kense-dock-tag\"><span>kstore</span></span>",
        "<code class=\"kense-dock-cmd\">git clone git@github.com:kense-labs/kstore.git &amp;&amp; cd kstore &amp;&amp; make check</code>",
        "<span class=\"kense-dock-icons\" aria-hidden=\"true\">",
        "<svg class=\"kense-dock-copy\" width=\"17\" height=\"17\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><rect x=\"9\" y=\"9\" width=\"11\" height=\"11\" rx=\"2\"/><path d=\"M5 15V5a2 2 0 0 1 2-2h10\"/></svg>",
        "<svg class=\"kense-dock-check\" width=\"17\" height=\"17\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M5 12.5 9.5 17 19 7.5\"/></svg>",
        "</span></button><span class=\"sr-only\" data-dock-status aria-live=\"polite\"></span></div>\n"
    ));
    out.append("</section>\n");

    // =========================================================================
    // 2. Main Application Catalog (`#apps`) — Porcelain Plinth Grid & Table
    // =========================================================================
    out.append("<section id=\"apps\" class=\"kense-section kense-opening-anchor ks-catalog-section\" aria-labelledby=\"apps-title\">\n");
    out.append("  <div class=\"kense-opening-backdrop\" aria-hidden=\"true\"></div>\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <div class=\"kense-section-head kense-section-head--center kense-reveal\">\n");
    out.append(str("      <h2 id=\"apps-title\">", tr(en, "Application Catalog", "应用目录"), "</h2>\n"));
    out.append(str(
        "      <p>",
        tr(
            en,
            "Filter by category, runtime profile, or tags. Open any application to run live KAP&nbsp;v1 payloads and verify all conformance vectors in the browser.",
            "按分类、运行形态或能力标签检索；点击任意应用即可在浏览器中直接试跑 KAP&nbsp;v1 载荷与一致性测试。"
        ),
        "</p>\n"
    ));
    out.append("    </div>\n");

    // Category Capsule Bar + Single-Row Studio Filter Bar
    out.append("    <div class=\"ks-filters\">\n");
    out.append(str("      <div class=\"ks-cats\" role=\"group\" aria-label=\"", tr(en, "Category", "应用分类"), "\" data-ks-cats></div>\n"));
    out.append("      <div class=\"ks-filter-bar\">\n");
    out.append("        <form class=\"ks-filter-search\" role=\"search\" action=\"#apps\" method=\"get\" data-ks-filter-form>\n");
    out.append(str("          <label class=\"sr-only\" for=\"ks-filter\">", tr(en, "Search the catalog", "搜索应用目录"), "</label>\n"));
    out.append(str("          ", store_search_icon(), "<input id=\"ks-filter\" name=\"q\" type=\"search\" placeholder=\"", tr(en, "Filter apps, actions, or tags", "筛选应用名称、动作 ID 或标签"), "\" autocomplete=\"off\">\n"));
    out.append("        </form>\n");

    out.append(str("        <div class=\"ks-profile-chips\" role=\"group\" aria-label=\"", tr(en, "Runtime profile", "运行形态筛选"), "\" data-ks-profiles>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"all\" aria-pressed=\"true\">", tr(en, "All", "全部"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"featured\" aria-pressed=\"false\">", tr(en, "Featured", "精选"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"offline\" aria-pressed=\"false\">", tr(en, "Offline", "离线"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"multi-action\" aria-pressed=\"false\">", tr(en, "Multi-Action", "多动作"), "</button>\n"));
    out.append("        </div>\n");

    out.append("        <div class=\"ks-feats\" data-ks-feats>\n");
    out.append(str(
        "          <button type=\"button\" id=\"ks-feats-btn\" class=\"ks-feats-btn\" aria-haspopup=\"dialog\" aria-expanded=\"false\" aria-controls=\"ks-feats-panel\"><span>",
        tr(en, "Tags", "标签"),
        "</span><span id=\"ks-feats-n\" class=\"ks-feats-count\" hidden></span>",
        shell_icon("chevron", 13), "</button>\n"
    ));
    out.append(str(
        "          <div id=\"ks-feats-panel\" class=\"ks-feats-panel\" role=\"dialog\" aria-label=\"",
        tr(en, "Filter by tag", "按标签筛选"), "\" hidden>\n"
    ));
    out.append(str("            <input id=\"ks-feats-find\" type=\"search\" placeholder=\"", tr(en, "Find a tag", "搜索标签"), "\" autocomplete=\"off\" aria-label=\"", tr(en, "Find a tag", "搜索标签"), "\">\n"));
    out.append(str("            <div class=\"ks-feats-list\" role=\"group\" aria-label=\"", tr(en, "Tags", "标签"), "\" data-ks-feats-list></div>\n"));
    out.append("          </div>\n");
    out.append("        </div>\n");

    out.append(str(
        "        <label class=\"ks-sort\"><span>", tr(en, "Sort", "排序"), "</span>",
        "<select id=\"ks-sort\">",
        "<option value=\"suggested\">", tr(en, "Suggested", "推荐排序"), "</option>",
        "<option value=\"contracts\">", tr(en, "Most proofs", "契约最多"), "</option>",
        "<option value=\"actions\">", tr(en, "Most actions", "动作最多"), "</option>",
        "<option value=\"conformance\">", tr(en, "Most tests", "用例最多"), "</option>",
        "<option value=\"name\">", tr(en, "Name A–Z", "名称 A–Z"), "</option>",
        "</select></label>\n"
    ));

    out.append(str("        <div class=\"ks-view-switch\" role=\"group\" aria-label=\"", tr(en, "Display mode", "展示视图"), "\" data-ks-view-switch>\n"));
    out.append(str("          <button type=\"button\" data-view=\"grid\" aria-pressed=\"true\" title=\"", tr(en, "Card grid", "卡片视图"), "\">", tr(en, "Cards", "卡片"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-view=\"table\" aria-pressed=\"false\" title=\"", tr(en, "Compact table", "表格视图"), "\">", tr(en, "Table", "表格"), "</button>\n"));
    out.append("        </div>\n");
    out.append("      </div>\n");
    out.append(str("      <div id=\"ks-picked\" class=\"ks-picked\" role=\"group\" aria-label=\"", tr(en, "Selected filters", "已选筛选条件"), "\" hidden></div>\n"));
    out.append("    </div>\n");

    // Status Row
    out.append("    <div class=\"ks-status-row\">\n");
    out.append(str("      <p id=\"ks-count\" class=\"ks-shown\" aria-live=\"polite\">", tr(en, "Loading applications…", "正在加载应用目录…"), "</p>\n"));
    out.append(str("      <button type=\"button\" id=\"ks-reset-all\" class=\"ks-reset-link\" hidden>", tr(en, "Clear filters", "清空筛选"), "</button>\n"));
    out.append("    </div>\n");

    // Porcelain Plinth Grid & Table
    out.append("    <div class=\"ks-grid\" id=\"ks-grid\" data-ks-grid></div>\n");
    out.append("    <div class=\"ks-table-wrap\" id=\"ks-table-wrap\" data-ks-table hidden></div>\n");

    out.append(str("    <div class=\"ks-more-row\"><button type=\"button\" id=\"ks-more\" class=\"kense-pill kense-pill--outline\" hidden>", tr(en, "Show more", "加载更多"), "</button></div>\n"));
    out.append(str(
        "    <div id=\"ks-empty\" class=\"ks-empty\" hidden><h3>", tr(en, "No matching applications", "未找到匹配的应用"), "</h3><p>",
        tr(en, "Try another keyword, clear active filters, or scaffold a new KAP v1 package below.", "请尝试更换关键词、重置筛选条件，或在下方直接生成新的 KAP v1 应用脚手架。"),
        "</p><div class=\"ks-empty-actions\"><button type=\"button\" class=\"kense-pill kense-pill--outline\" data-ks-empty-reset>",
        tr(en, "Reset filters", "重置筛选"),
        "</button><a class=\"kense-pill kense-pill--solid\" href=\"#submit\" data-ks-jump-submit>",
        tr(en, "Build app scaffold ↓", "生成应用脚手架 ↓"), "</a></div></div>\n"
    ));
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 3. Kense 3D Porcelain Bento (`#guarantees`) — 4 Real WebGL Matte-Clay Solids
    // =========================================================================
    out.append("<section id=\"guarantees\" class=\"kense-section ks-bento-section\" aria-labelledby=\"ks-bento-title\">\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <div class=\"kense-section-head kense-section-head--center kense-reveal\">\n");
    out.append(str("      <h2 id=\"ks-bento-title\">", tr(en, "Verified Runtime Architecture", "可信运行时与沙箱保证"), "</h2>\n"));
    out.append(str(
        "      <p>",
        tr(
            en,
            "Archive-bound approval, offline KNix isolation, live conformance verification, and typed JSONL invocation.",
            "完整归档摘要审批、离线 KNix 进程隔离、浏览器实时一致性校验与人机统一的强类型协议。"
        ),
        "</p>\n"
    ));
    out.append("    </div>\n");
    out.append("    <div class=\"kense-bento\" data-kense-bento>\n");

    // Card 1 (Wide): clay-vault
    out.append("      <article class=\"kense-bento-card kense-bento-card--wide\" data-kense-tilt data-solid-entrance=\"pending\">\n");
    out.append("        <div class=\"kense-tilt-surface\" data-kense-tilt-surface>\n");
    out.append("          <div class=\"kense-bento-art\"><div class=\"kense-clay-stage\" data-kense-solid=\"clay-vault\" aria-hidden=\"true\">\n");
    out.append("            <svg class=\"kense-solid-fallback\" viewBox=\"0 0 380 220\" fill=\"none\" aria-hidden=\"true\" focusable=\"false\"><ellipse cx=\"190\" cy=\"194\" rx=\"134\" ry=\"12\" fill=\"currentColor\" opacity=\"0.055\"/><circle cx=\"96\" cy=\"110\" r=\"24\" stroke=\"var(--border-strong)\" stroke-width=\"8\"/><rect x=\"120\" y=\"105\" width=\"44\" height=\"10\" rx=\"4\" fill=\"var(--border-strong)\"/><rect x=\"164\" y=\"48\" width=\"52\" height=\"124\" rx=\"14\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><rect x=\"228\" y=\"74\" width=\"76\" height=\"72\" rx=\"12\" fill=\"#10B981\" opacity=\"0.88\"/></svg>\n");
    out.append("            <canvas width=\"560\" height=\"340\"></canvas>\n");
    out.append("          </div></div>\n");
    out.append(str("          <h3>", tr(en, "KAP-07 Archive Approval & Rollback", "KAP-07 归档摘要审批与原子回滚"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Every .kapp release is pinned to its full archive SHA-256 and Ed25519 signature before desktop approval, with atomic receipt swaps on upgrade or rollback.", "每款应用包以完整归档 SHA-256 与 Ed25519 签名绑定桌面审批，升级与回滚原子切换且全量重新核验。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    // Card 2: clay-shield
    out.append("      <article class=\"kense-bento-card\" data-kense-tilt data-solid-entrance=\"pending\">\n");
    out.append("        <div class=\"kense-tilt-surface\" data-kense-tilt-surface>\n");
    out.append("          <div class=\"kense-bento-art\"><div class=\"kense-clay-stage\" data-kense-solid=\"clay-shield\" aria-hidden=\"true\">\n");
    out.append("            <svg class=\"kense-solid-fallback\" viewBox=\"0 0 320 220\" fill=\"none\" aria-hidden=\"true\" focusable=\"false\"><ellipse cx=\"160\" cy=\"194\" rx=\"96\" ry=\"12\" fill=\"currentColor\" opacity=\"0.06\"/><path d=\"M126 92V66a34 34 0 0 1 68 0v26\" stroke=\"var(--ink)\" stroke-width=\"10\" stroke-linecap=\"round\"/><rect x=\"96\" y=\"86\" width=\"128\" height=\"94\" rx=\"20\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><circle cx=\"160\" cy=\"132\" r=\"14\" fill=\"#10B981\"/></svg>\n");
    out.append("            <canvas width=\"480\" height=\"340\"></canvas>\n");
    out.append("          </div></div>\n");
    out.append(str("          <h3>", tr(en, "Offline KNix Zero-Permission Sandbox", "离线 KNix 零权限沙箱"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Zero ambient network or host credential access. Unknown fields and undeclared permissions fail closed inside isolated KNix processes.", "默认零网络、零宿主机凭证暴露；未声明权限与未知字段均在独立 KNix 沙箱中默认拒绝。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    // Card 3: clay-release
    out.append("      <article class=\"kense-bento-card\" data-kense-tilt data-solid-entrance=\"pending\">\n");
    out.append("        <div class=\"kense-tilt-surface\" data-kense-tilt-surface>\n");
    out.append("          <div class=\"kense-bento-art\"><div class=\"kense-clay-stage\" data-kense-solid=\"clay-release\" aria-hidden=\"true\">\n");
    out.append("            <svg class=\"kense-solid-fallback\" viewBox=\"0 0 320 220\" fill=\"none\" aria-hidden=\"true\" focusable=\"false\"><ellipse cx=\"160\" cy=\"194\" rx=\"112\" ry=\"12\" fill=\"currentColor\" opacity=\"0.055\"/><rect x=\"56\" y=\"54\" width=\"208\" height=\"118\" rx=\"18\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><rect x=\"78\" y=\"72\" width=\"44\" height=\"44\" rx=\"8\" fill=\"var(--surface-muted)\"/><rect x=\"138\" y=\"64\" width=\"44\" height=\"52\" rx=\"8\" fill=\"#2563EB\"/><rect x=\"198\" y=\"72\" width=\"44\" height=\"44\" rx=\"8\" fill=\"#10B981\"/></svg>\n");
    out.append("            <canvas width=\"480\" height=\"340\"></canvas>\n");
    out.append("          </div></div>\n");
    out.append(str("          <h3>", tr(en, "Browser Playground & Conformance", "浏览器试跑与一致性回归"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Open any app to send live JSON payloads over KAP v1 and execute all 30 real conformance vectors directly in the browser.", "点击任意应用即可直接发送 KAP v1 载荷并一键跑通全部 30 组真实一致性测试向量。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    // Card 4 (Wide-end): clay-rust
    out.append("      <article class=\"kense-bento-card kense-bento-card--wide-end\" data-kense-tilt data-solid-entrance=\"pending\">\n");
    out.append("        <div class=\"kense-tilt-surface\" data-kense-tilt-surface>\n");
    out.append("          <div class=\"kense-bento-art\"><div class=\"kense-clay-stage\" data-kense-solid=\"clay-rust\" aria-hidden=\"true\">\n");
    out.append("            <svg class=\"kense-solid-fallback\" viewBox=\"0 0 380 220\" fill=\"none\" aria-hidden=\"true\" focusable=\"false\"><ellipse cx=\"190\" cy=\"194\" rx=\"138\" ry=\"12\" fill=\"currentColor\" opacity=\"0.055\"/><rect x=\"58\" y=\"52\" width=\"152\" height=\"106\" rx=\"14\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><rect x=\"228\" y=\"56\" width=\"90\" height=\"122\" rx=\"14\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/></svg>\n");
    out.append("            <canvas width=\"560\" height=\"340\"></canvas>\n");
    out.append("          </div></div>\n");
    out.append(str("          <h3>", tr(en, "Native k verify Proofs & Agent Schemas", "原生 k verify 证明与智能体直连"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Closed JSON Schema 2020-12 contracts and built-in SMT proofs let Kense CLI and coding agents invoke every action semantically—zero GUI scraping.", "封闭 JSON Schema 2020-12 与内建 SMT 契约证明，让命令行与 AI 智能体按语义直连调用，彻底告别界面模拟点击。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    out.append("    </div>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 4. Protocol, CLI & Publish Studio (`#protocol`) — Dot-Matrix + 3D `kact`
    //    + 4-Node Chevron Timeline + Sliding-Indicator Kense Tabs Workbench
    // =========================================================================
    out.append("<section id=\"protocol\" class=\"kense-section kense-section--panel kense-future ks-protocol-section\" aria-labelledby=\"ks-proto-title\">\n");
    out.append("  <canvas class=\"kense-dot-field\" data-kense-dots aria-hidden=\"true\"></canvas>\n");
    out.append("  <div class=\"kense-shell\">\n");

    // Alternating 3D Hardware Showcase (`kact` solid)
    out.append("    <article class=\"kense-family-item ks-proto-hero\" data-solid-entrance=\"pending\">\n");
    out.append("      <div class=\"kense-solid\" data-kense-solid=\"kact\" aria-hidden=\"true\">\n");
    out.append("        <svg class=\"kense-solid-fallback\" viewBox=\"0 0 440 330\" fill=\"none\" aria-hidden=\"true\"><ellipse cx=\"222\" cy=\"274\" rx=\"152\" ry=\"18\" fill=\"currentColor\" opacity=\"0.06\"/><rect x=\"92\" y=\"62\" width=\"236\" height=\"158\" rx=\"16\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><rect x=\"108\" y=\"80\" width=\"204\" height=\"122\" rx=\"10\" fill=\"var(--surface-muted)\" stroke=\"var(--border)\" stroke-width=\"1\"/><rect x=\"294\" y=\"132\" width=\"82\" height=\"82\" rx=\"16\" fill=\"#0284C7\" opacity=\"0.92\"/></svg>\n");
    out.append("        <canvas width=\"760\" height=\"570\"></canvas>\n");
    out.append("      </div>\n");
    out.append("      <div class=\"kense-family-copy kense-reveal\">\n");
    out.append(str("        <p class=\"kense-family-layer\">", tr(en, "Open Registry · Admission & Publishing", "开放应用目录 · 协议与上架"), "</p>\n"));
    out.append(str("        <h2 id=\"ks-proto-title\" class=\"ks-proto-h2\">", tr(en, "Install via CLI, invoke from agents, or publish to KStore.", "命令行一键接入，或提交纯 K 应用上架。"), "</h2>\n"));
    out.append(str(
        "        <p>",
        tr(
            en,
            "Every package submitted to kense-labs/kstore passes three automated admission gates: closed Schema catalog validation, native k verify SMT proofs, and live 8-frame JSONL conformance execution.",
            "提交至 kense-labs/kstore 的应用均通过三道自动门禁：封闭 Schema 目录校验、原生 k verify 形式化证明以及真实 8 帧 JSONL 握手一致性验收。"
        ),
        "</p>\n"
    ));
    out.append("        <div class=\"kense-family-links\">\n");
    out.append(str(
        "          <a class=\"kense-pill kense-pill--outline\" href=\"https://github.com/kense-labs/kstore/pulls\" target=\"_blank\" rel=\"noreferrer\">",
        "<span class=\"kense-action-content\"><span class=\"kense-action-label\">", tr(en, "Open PR on kstore", "前往 kstore 提 PR"), "</span>", store_arrow_svg(), "</span></a>\n"
    ));
    out.append(str(
        "          <a class=\"kense-inline-link\" href=\"/assets/kstore-catalog.json\" target=\"_blank\" rel=\"noreferrer\">",
        tr(en, "Inspect catalog.json", "查看 catalog.json"), "</a>\n"
    ));
    out.append("        </div>\n");
    out.append("      </div>\n");
    out.append("    </article>\n");

    // 4-Node Animated Chevron-Runner KAP Lifecycle Timeline (exact Kense homepage component)
    out.append("    <div class=\"kense-transaction kense-reveal ks-lifecycle\" data-kense-flow>\n");
    out.append(str("      <h3 class=\"kense-transaction-title\">", tr(en, "End-to-End KAP v1 Lifecycle", "KAP v1 端到端生命周期"), "</h3>\n"));
    out.append("      <div class=\"kense-process\">\n");
    out.append("        <div class=\"kense-process-timeline\" aria-hidden=\"true\"><span class=\"kense-process-runner\"><span class=\"kense-process-arrow\"></span></span></div>\n");
    out.append("        <ol class=\"kense-process-steps\">\n");
    out.append(str("          <li><span class=\"kense-process-node\" style=\"--process-delay:0s\" aria-hidden=\"true\"></span><h4>", tr(en, "Discover", "能力发现"), "</h4><p>", tr(en, "Inspect closed JSON Schema 2020&#8209;12 actions via kap.describe.", "通过 kap.describe 读取封闭 Schema 与类型化错误码"), "</p></li>\n"));
    out.append(str("          <li><span class=\"kense-process-node\" style=\"--process-delay:1.7s\" aria-hidden=\"true\"></span><h4>", tr(en, "Approve", "摘要审批"), "</h4><p>", tr(en, "KAP&#8209;07 binds desktop approval to full archive SHA&#8209;256.", "KAP&#8209;07 绑定完整归档 SHA&#8209;256 与发布者签名授权"), "</p></li>\n"));
    out.append(str("          <li><span class=\"kense-process-node\" style=\"--process-delay:3.4s\" aria-hidden=\"true\"></span><h4>", tr(en, "Execute", "离线执行"), "</h4><p>", tr(en, "Run deterministic 1 MiB JSONL frames in an offline KNix sandbox.", "在离线 KNix 进程内以 1 MiB 限帧 JSONL 确定性执行"), "</p></li>\n"));
    out.append(str("          <li><span class=\"kense-process-node\" style=\"--process-delay:5.1s\" aria-hidden=\"true\"></span><h4>", tr(en, "Verify", "形式化门禁"), "</h4><p>", tr(en, "Prove contracts with k verify and replay all conformance vectors.", "通过 k verify 内置证明并全量回归 conformance 用例"), "</p></li>\n"));
    out.append("        </ol>\n");
    out.append("      </div>\n");
    out.append("    </div>\n");

    // Kense Sliding-Indicator Pill Tabs + Rounded 24px Workbench Stage
    out.append("    <div class=\"ks-workbench\" id=\"cli\">\n");
    out.append(str("      <div class=\"kense-tabs\" role=\"tablist\" aria-label=\"", tr(en, "Developer & Protocol Workbench", "开发者接入与协议工作台"), "\" data-kense-tabs>\n"));
    out.append("        <span class=\"kense-tab-indicator\" aria-hidden=\"true\"></span>\n");
    out.append(str("        <button type=\"button\" class=\"kense-tab is-active\" role=\"tab\" aria-selected=\"true\" tabindex=\"0\" data-kense-tab=\"cli\">", tr(en, "CLI & Agent", "CLI 与智能体"), "</button>\n"));
    out.append(str("        <button type=\"button\" class=\"kense-tab\" role=\"tab\" aria-selected=\"false\" tabindex=\"-1\" data-kense-tab=\"submit\">", tr(en, "App Scaffold", "上架脚手架"), "</button>\n"));
    out.append(str("        <button type=\"button\" class=\"kense-tab\" role=\"tab\" aria-selected=\"false\" tabindex=\"-1\" data-kense-tab=\"icons\">", tr(en, "Icon Spec", "图标规范"), "</button>\n"));
    out.append(str("        <button type=\"button\" class=\"kense-tab\" role=\"tab\" aria-selected=\"false\" tabindex=\"-1\" data-kense-tab=\"rules\">", tr(en, "KAP-01..10", "KAP-01..10 规范"), "</button>\n"));
    out.append(str("        <button type=\"button\" class=\"kense-tab\" role=\"tab\" aria-selected=\"false\" tabindex=\"-1\" data-kense-tab=\"handshake\">", tr(en, "8-Frame Handshake", "8 帧握手协议"), "</button>\n"));
    out.append("      </div>\n");

    out.append("      <div class=\"kense-exp-stage ks-wb-stage\">\n");

    // Panel 1: CLI & Agent Presets
    out.append("        <div class=\"ks-wb-panel is-active\" data-kense-panel=\"cli\" data-ks-install-panel>\n");
    out.append("          <div class=\"ks-wb-bar\">\n");
    out.append("            <div class=\"ks-sub-tabs\" role=\"tablist\">\n");
    out.append(str("              <button type=\"button\" class=\"ks-sub-tab\" role=\"tab\" aria-selected=\"true\" data-install-tab=\"kense\">Kense OS CLI</button>\n"));
    out.append(str("              <button type=\"button\" class=\"ks-sub-tab\" role=\"tab\" aria-selected=\"false\" data-install-tab=\"source\">", tr(en, "Source & Verify", "源码与证明"), "</button>\n"));
    out.append(str("              <button type=\"button\" class=\"ks-sub-tab\" role=\"tab\" aria-selected=\"false\" data-install-tab=\"agent\">", tr(en, "AI Agent JSONL", "智能体调用"), "</button>\n"));
    out.append(str("              <button type=\"button\" class=\"ks-sub-tab\" role=\"tab\" aria-selected=\"false\" data-install-tab=\"api\">Catalog API</button>\n"));
    out.append("            </div>\n");
    out.append(str("            <button type=\"button\" class=\"ks-copy-btn\" data-ks-install-copy data-copy=\"\" data-kind=\"command\" data-spring-copy>", store_copy_icons(), "<span>", tr(en, "Copy", "复制"), "</span></button>\n"));
    out.append("          </div>\n");
    out.append("          <pre class=\"ks-code-block ks-code-block--stage\" data-ks-install-pre></pre>\n");
    out.append("          <p class=\"ks-cli-note\" data-ks-install-note></p>\n");
    out.append("        </div>\n");

    // Panel 2: Interactive Submit App Scaffold Builder (`#submit`)
    out.append("        <div id=\"submit\" class=\"ks-wb-panel\" data-kense-panel=\"submit\" hidden>\n");
    out.append("          <div class=\"ks-submit-controls\">\n");
    out.append(str("            <div class=\"ks-submit-field\"><label>", tr(en, "Target category", "目标分类"), "</label><div class=\"ks-submit-cats\" data-ks-submit-cats></div></div>\n"));
    out.append(str(
        "            <div class=\"ks-submit-field\"><label for=\"ks-submit-id\">", tr(en, "Application ID (a-z, 0-9, hyphen, <= 24 chars)", "应用 ID（小写字母、数字、连字符，≤ 24 字符）"),
        "</label><div class=\"ks-submit-id-row\"><input id=\"ks-submit-id\" type=\"text\" value=\"my-kap-app\" spellcheck=\"false\" autocomplete=\"off\"><span class=\"ks-path-tag\" data-ks-submit-status>apps/office/my-kap-app/</span></div></div>\n"
    ));
    out.append("          </div>\n");
    out.append("          <div class=\"ks-submit-outputs\">\n");
    out.append(str("            <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\">", tr(en, "1. Monorepo scaffold & three gates", "1. 目录脚手架与三道门禁验收"), "</span><button type=\"button\" class=\"ks-copy-btn\" data-ks-submit-cmd-copy data-copy=\"\" data-kind=\"command\" data-spring-copy>", store_copy_icons(), "<span>", tr(en, "Copy", "复制"), "</span></button></div><pre class=\"ks-code-block ks-code-block--wrap\" data-ks-submit-cmd></pre></div>\n"));
    out.append(str("            <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\" data-ks-submit-meta-label>2. apps/office/my-kap-app/store.json</span><button type=\"button\" class=\"ks-copy-btn\" data-ks-submit-json-copy data-copy=\"\" data-kind=\"text\" data-spring-copy>", store_copy_icons(), "<span>", tr(en, "Copy", "复制"), "</span></button></div><pre class=\"ks-code-block\" data-ks-submit-json></pre></div>\n"));
    out.append("          </div>\n");
    out.append("          <div class=\"ks-gates-grid\">\n");
    out.append(str("            <div class=\"ks-gate-card\"><strong>", tr(en, "Gate 1 · Catalog & Schema", "门禁 1 · 目录与封闭 Schema"), "</strong><p>", tr(en, "build-catalog.mjs --check verifies category placement, closed JSON Schema 2020-12, zero orphan actions, and bilingual metadata.", "校验分类归属、封闭 JSON Schema 2020-12、无孤立动作及完整双语元数据。"), "</p></div>\n"));
    out.append(str("            <div class=\"ks-gate-card\"><strong>", tr(en, "Gate 2 · Formal Proofs", "门禁 2 · 原生 K 形式化证明"), "</strong><p>", tr(en, "k verify src/main.k --solver builtin --stats passes with zero counterexamples, unknowns, or vacuous proofs.", "k verify 内置求解器验证通过，零反例、零未知、零空证明。"), "</p></div>\n"));
    out.append(str("            <div class=\"ks-gate-card\"><strong>", tr(en, "Gate 3 · Live Conformance", "门禁 3 · KAP v1 实机一致性"), "</strong><p>", tr(en, "verify-apps.mjs builds the Pure-K binary and executes every conformance vector over the real 8-frame JSONL handshake.", "编译纯 K 二进制并通过真实 8 帧 JSONL 握手跑通全部 conformance.json 用例。"), "</p></div>\n"));
    out.append("          </div>\n");
    out.append("        </div>\n");

    // Panel 3: Application Icon Specification (`Kense App Icon v1` / `ICON-01..06`)
    out.append("        <div id=\"icon-spec\" class=\"ks-wb-panel\" data-kense-panel=\"icons\" hidden data-ks-icon-spec></div>\n");

    // Panel 4: KAP-01 .. KAP-10 Rules Table
    out.append("        <div class=\"ks-wb-panel\" data-kense-panel=\"rules\" hidden><div class=\"ks-table-wrap ks-table-wrap--flush\" data-ks-rules-table></div></div>\n");

    // Panel 5: 8-Frame Handshake & .kapp Layout
    out.append("        <div class=\"ks-wb-panel\" data-kense-panel=\"handshake\" hidden>\n");
    out.append("          <div class=\"ks-submit-outputs\">\n");
    out.append(str(
        "            <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\">", tr(en, "Canonical .kapp Package Layout", "标准 .kapp 应用包目录结构"), "</span></div>",
        "<pre class=\"ks-code-block\">apps/&lt;category&gt;/&lt;app-id&gt;/\n├── k.kcl                           # Pure-K package (zero vendor/)\n├── store.json                      # KStore catalog metadata (zh/en)\n├── src/main.k                      # Pure-K KAP v1 binary + requires/ensures\n└── package/\n    ├── manifest.json               # kense-os.app.v2 + kense-os.kap.v1\n    ├── assets/icon.svg             # 64×64 Kense App Icon SVG (&lt;= 16 KiB)\n    ├── capabilities.json           # Typed actions, errors &amp; examples\n    ├── features.json               # UI-to-action-to-test traceability\n    ├── permissions.json            # Explicit permissions ([] offline)\n    ├── schemas/*.json              # Closed JSON Schema 2020-12 subset\n    ├── tests/conformance.json      # Executable conformance vectors\n    └── docs/{user.md,agent.md}     # Human &amp; AI Agent guides</pre></div>\n"
    ));
    out.append(str(
        "            <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\">", tr(en, "8-Frame UTF-8 JSONL Control Handshake (<= 1 MiB)", "标准 8 帧 UTF-8 JSONL 控制握手（≤ 1 MiB）"), "</span></div>",
        "<pre class=\"ks-code-block\">{\"protocol\":\"kense-os.kap.v1\",\"requestId\":1,\"method\":\"kap.hello\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":2,\"method\":\"kap.describe\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":3,\"method\":\"kap.health\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":4,\"method\":\"kap.state\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":5,\"method\":\"kap.events\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":6,\"method\":\"kap.validate\",\"params\":{\"action\":\"...\",\"input\":{}}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":7,\"method\":\"kap.invoke\",\"params\":{\"action\":\"...\",\"input\":{}}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":8,\"method\":\"kap.shutdown\",\"params\":{}}</pre></div>\n"
    ));
    out.append("          </div>\n");
    out.append("        </div>\n");

    out.append("      </div>\n");
    out.append("    </div>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 5. Interactive 4-Tab App Detail Dialog (`#ks-detail-modal`)
    // =========================================================================
    out.append(str(
        "<dialog id=\"ks-detail-modal\" class=\"ks-modal\" aria-labelledby=\"ks-modal-title\" data-ks-modal>\n",
        "  <div class=\"ks-modal-shell\">\n",
        "    <div class=\"ks-modal-topbar\">\n",
        "      <nav class=\"ks-modal-crumb\" aria-label=\"", tr(en, "Breadcrumb", "导航路径"), "\" data-ks-modal-crumb></nav>\n",
        "      <div class=\"ks-modal-topbar-actions\">\n",
        "        <a class=\"ks-modal-permalink\" data-ks-modal-permalink href=\"#\">", tr(en, "Full page ↗", "独立详情页 ↗"), "</a>\n",
        "        <button type=\"button\" class=\"ks-modal-close\" data-ks-modal-close aria-label=\"", tr(en, "Close dialog", "关闭详情"), "\"><svg width=\"16\" height=\"16\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\"><path d=\"M6 6l12 12M18 6 6 18\"/></svg></button>\n",
        "      </div>\n",
        "    </div>\n",
        "    <div class=\"ks-modal-body\" data-ks-modal-body></div>\n",
        "  </div>\n",
        "</dialog>\n"
    ));

    out.append(str("<script type=\"application/json\" id=\"kstore-catalog-data\">", safe_json, "</script>\n"));
    out.append("</main>\n");
    out
}

// Standalone SEO-friendly App Detail Page (`/store/apps/<id>/` & `/en/store/apps/<id>/`).
fn store_app_page(en: bool, app_id: const u8[:], catalog_json: const u8[:]) -> u8[>..] {
    let lang_attr = tr(en, "en", "zh");
    let store_prefix = if en { "/en/store" } else { "/store" };
    let safe_json = store_safe_inline_json(catalog_json);
    let esc_id = esc(app_id);

    var out: u8[>..] = [];
    out.append(str(
        "<main class=\"kense-store-page kense-store-app-page\" id=\"top\" data-kstore-root data-mode=\"detail\" data-app-id=\"", esc_id,
        "\" data-lang=\"", lang_attr, "\" data-store-prefix=\"", store_prefix, "\" data-catalog-url=\"/assets/kstore-catalog.json\">\n"
    ));
    out.append("  <div class=\"kense-shell ks-standalone-wrap\">\n");
    out.append(str(
        "    <nav class=\"ks-standalone-crumb\" aria-label=\"", tr(en, "Breadcrumb", "导航路径"), "\" data-ks-standalone-crumb>",
        "<a href=\"", store_prefix, "/#apps\">", tr(en, "Store", "商店"), "</a><span>/</span><strong>", esc_id, "</strong></nav>\n"
    ));
    out.append("    <div class=\"ks-standalone-body\" data-ks-standalone-body></div>\n");
    out.append(str(
        "    <section class=\"ks-related-section\" data-ks-related hidden><h2>",
        tr(en, "More in this category", "同分类更多应用"), "</h2><div class=\"ks-grid\" data-ks-related-grid></div></section>\n"
    ));
    out.append("  </div>\n");
    out.append(str("<script type=\"application/json\" id=\"kstore-catalog-data\">", safe_json, "</script>\n"));
    out.append("</main>\n");
    out
}
