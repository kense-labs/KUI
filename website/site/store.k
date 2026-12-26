// Bilingual Kense App Store (`/store/`, `/en/store/`, and `/store/apps/<id>/`).
// Hosts KStore (`kense-labs/kstore`) applications with Rustyard-inspired layout,
// interactive KAP v1 Playground, conformance test runner, protocol spec, and scaffold builder
// — 100% consistent with Kense main-site visual tokens, theme reveal wipe, and accent presets.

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
    "<svg class=\"ks-icon\" width=\"17\" height=\"17\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.85\" stroke-linecap=\"round\" stroke-linejoin=\"round\" aria-hidden=\"true\"><circle cx=\"11\" cy=\"11\" r=\"6.5\"/><path d=\"m16 16 4.5 4.5\"/></svg>"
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
    // 1. Hero Split: Store Pitch + Live Search Combobox | Featured Picks Window
    // =========================================================================
    out.append("<section class=\"ks-hero\" aria-labelledby=\"ks-hero-title\">\n");
    out.append("  <div class=\"kense-shell ks-hero-grid\">\n");
    out.append("    <div class=\"ks-hero-pitch\">\n");
    out.append(str(
        "      <a class=\"ks-eyebrow\" href=\"https://github.com/kense-labs/kstore\" target=\"_blank\" rel=\"noreferrer\">",
        "<span class=\"ks-eyebrow-dot\" aria-hidden=\"true\"></span>",
        "<span>KStore · kense-os.kap.v1</span>",
        "<span class=\"ks-eyebrow-sep\" aria-hidden=\"true\">·</span>",
        "<span>", tr(en, "Open Registry", "开源应用目录"), " ↗</span></a>\n"
    ));
    out.append(str(
        "      <h1 id=\"ks-hero-title\" class=\"ks-hero-title\">",
        tr(en, "Kense App Store<br><span>built for humans and agents.</span>", "Kense 应用商店<br><span>面向人类与智能体的可信应用目录。</span>"),
        "</h1>\n"
    ));
    out.append(str(
        "      <p class=\"ks-hero-lead\">",
        tr(
            en,
            "Discover, try live in the browser, and install verified KStore applications running inside the Kense OS Subsystem (KRun + KNix) — with KAP v1 JSONL schemas, zero-permission offline sandboxes, and built-in SMT formal proofs.",
            "浏览、在线试跑并安装托管于 KStore 的可信纯 K 应用。每款应用运行于 Kense OS 子系统（KRun + KNix）离线沙箱，具备标准 KAP v1 协议、显式权限边界与 k verify 形式化证明。"
        ),
        "</p>\n"
    ));

    // Hero Search Combobox (`/` shortcut + live suggestions)
    out.append("      <form role=\"search\" action=\"#apps\" method=\"get\" class=\"ks-hero-search\" data-ks-hero-search>\n");
    out.append(str("        <label class=\"sr-only\" for=\"ks-hero-q\">", tr(en, "Search KStore apps, categories, or KAP actions", "搜索 KStore 应用、分类或 KAP 动作"), "</label>\n"));
    out.append(str(
        "        ", store_search_icon(),
        "<input id=\"ks-hero-q\" name=\"q\" type=\"search\" placeholder=\"",
        tr(en, "Search apps, KAP actions, or subsystems — e.g. ledger, cron, cidr", "搜索应用、KAP 动作或子系统，例如 ledger、cron、cidr"),
        "\" autocomplete=\"off\" role=\"combobox\" aria-autocomplete=\"list\" aria-expanded=\"false\" aria-controls=\"ks-suggest\">",
        "<kbd class=\"ks-kbd\" aria-hidden=\"true\">/</kbd>\n"
    ));
    out.append(str("        <ul id=\"ks-suggest\" class=\"ks-suggest\" role=\"listbox\" aria-label=\"", tr(en, "Matching applications", "匹配的应用"), "\" hidden></ul>\n"));
    out.append("      </form>\n");

    // Hero CTAs
    out.append("      <div class=\"ks-hero-actions\">\n");
    out.append(str(
        "        <a class=\"kense-pill kense-pill--solid\" href=\"#apps\"><span class=\"kense-action-content\"><span class=\"kense-action-label\" data-ks-browse-label>",
        tr(en, "Browse all apps", "浏览全部应用"),
        "</span>", store_arrow_svg(), "</span></a>\n"
    ));
    out.append(str(
        "        <a class=\"kense-pill kense-pill--secondary\" href=\"#protocol\"><span>",
        tr(en, "KAP v1 & Submit App", "KAP v1 协议与上架"), "</span></a>\n"
    ));
    out.append("      </div>\n");
    out.append("    </div>\n");

    // Right Column: Featured Picks Window
    out.append("    <section class=\"ks-picks-window\" aria-labelledby=\"ks-picks-title\">\n");
    out.append(str(
        "      <div class=\"ks-picks-head\"><h2 id=\"ks-picks-title\">",
        tr(en, "Featured in KStore", "KStore 精选应用"),
        "</h2><a href=\"#apps\" data-ks-see-all>", tr(en, "See all", "查看全部"), "</a></div>\n"
    ));
    out.append("      <ul class=\"ks-picks-list\" data-ks-picks></ul>\n");
    out.append("      <div class=\"ks-picks-foot\">\n");
    out.append("        <div class=\"ks-picks-cli\"><span class=\"ks-cli-prompt\" aria-hidden=\"true\">$</span><code>git clone git@github.com:kense-labs/kstore.git &amp;&amp; cd kstore &amp;&amp; make check</code></div>\n");
    out.append(str(
        "        <button type=\"button\" class=\"ks-copy-btn\" data-copy=\"git clone git@github.com:kense-labs/kstore.git && cd kstore && make check\" data-kind=\"command\" aria-label=\"",
        tr(en, "Copy KStore quickstart command", "复制 KStore 快速开始命令"),
        "\" title=\"", tr(en, "Copy command", "复制命令"), "\">",
        store_copy_icons(), "<span>", tr(en, "Copy", "复制"), "</span></button>\n"
    ));
    out.append("      </div>\n");
    out.append("    </section>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 2. Catalog Stats Strip (5 live metrics)
    // =========================================================================
    out.append(str("<section class=\"ks-stats-section\" aria-label=\"", tr(en, "Catalog overview", "目录统计概览"), "\">\n"));
    out.append("  <div class=\"kense-shell ks-stats-grid\">\n");
    out.append(str("    <a class=\"ks-stat-card\" href=\"#apps\"><span class=\"ks-stat-num\" data-ks-stat=\"apps\">16</span><span class=\"ks-stat-label\">", tr(en, "Verified KStore apps", "已验证 KStore 应用"), "</span></a>\n"));
    out.append(str("    <a class=\"ks-stat-card\" href=\"#apps\"><span class=\"ks-stat-num\" data-ks-stat=\"categories\">8</span><span class=\"ks-stat-label\">", tr(en, "Canonical categories", "标准应用分类"), "</span></a>\n"));
    out.append(str("    <div class=\"ks-stat-card\"><span class=\"ks-stat-num\" data-ks-stat=\"actions\">23</span><span class=\"ks-stat-label\">", tr(en, "Typed KAP v1 actions", "强类型 KAP v1 动作"), "</span></div>\n"));
    out.append(str("    <div class=\"ks-stat-card\"><span class=\"ks-stat-num\" data-ks-stat=\"conformance\">30</span><span class=\"ks-stat-label\">", tr(en, "Executable test vectors", "可执行一致性用例"), "</span></div>\n"));
    out.append(str("    <a class=\"ks-stat-card\" href=\"https://github.com/kense-labs/kstore\" target=\"_blank\" rel=\"noreferrer\"><span class=\"ks-stat-num\" data-ks-stat=\"contracts\">56</span><span class=\"ks-stat-label\">", tr(en, "SMT formal contracts →", "SMT 形式化契约 →"), "</span></a>\n"));
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 3. Quick-Install & Agent Integration Band (`#cli` — mirrors Rustyard `#app`)
    // =========================================================================
    out.append("<section id=\"cli\" class=\"ks-cli-section\" aria-labelledby=\"ks-cli-title\">\n");
    out.append("  <div class=\"kense-shell ks-cli-card\">\n");
    out.append("    <div class=\"ks-cli-copy\">\n");
    out.append(str("      <p class=\"ks-open-kicker\">", tr(en, "Kense OS Subsystem · KRun + KNix", "Kense OS 子系统 · KRun + KNix"), "</p>\n"));
    out.append(str("      <h2 id=\"ks-cli-title\">", tr(en, "Verify, approve, and invoke from CLI or AI agents.", "命令行一键审批安装，或交由 AI 智能体直接调用。"), "</h2>\n"));
    out.append(str("      <p>", tr(en, "Every KStore package is explicitly approved by full archive SHA-256 (KAP-07) and executes inside an offline KNix sandbox with deterministic JSONL control frames.", "每款应用均遵循 KAP-07 完整归档 SHA-256 桌面审批，在离线 KNix 进程沙箱内以标准 JSONL 控制帧确定性执行，无任何屏幕点击模拟或隐式权限。"), "</p>\n"));
    out.append("    </div>\n");
    out.append("    <div class=\"ks-cli-panel\" data-ks-install-panel>\n");
    out.append("      <div class=\"ks-detail-tabs\">\n");
    out.append("        <div class=\"ks-tab-group\" role=\"tablist\">\n");
    out.append(str("          <button type=\"button\" class=\"ks-tab-btn\" role=\"tab\" aria-selected=\"true\" data-install-tab=\"kense\">Kense OS CLI</button>\n"));
    out.append(str("          <button type=\"button\" class=\"ks-tab-btn\" role=\"tab\" aria-selected=\"false\" data-install-tab=\"source\">", tr(en, "Source & Verify", "源码与证明"), "</button>\n"));
    out.append(str("          <button type=\"button\" class=\"ks-tab-btn\" role=\"tab\" aria-selected=\"false\" data-install-tab=\"agent\">", tr(en, "AI Agent JSONL", "智能体调用"), "</button>\n"));
    out.append(str("          <button type=\"button\" class=\"ks-tab-btn\" role=\"tab\" aria-selected=\"false\" data-install-tab=\"api\">Catalog API</button>\n"));
    out.append("        </div>\n");
    out.append(str("        <button type=\"button\" class=\"ks-copy-btn\" data-ks-install-copy data-copy=\"\" data-kind=\"command\">", store_copy_icons(), "<span>", tr(en, "Copy", "复制"), "</span></button>\n"));
    out.append("      </div>\n");
    out.append("      <pre class=\"ks-code-block\" data-ks-install-pre></pre>\n");
    out.append("      <p class=\"ks-cli-note\" data-ks-install-note></p>\n");
    out.append("    </div>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 4. Subsystem Swaps Strip (`#ecosystems` — mirrors Rustyard `#swaps`)
    // =========================================================================
    out.append("<section id=\"ecosystems\" class=\"ks-swaps-section\" aria-labelledby=\"ks-swaps-title\">\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <div class=\"ks-section-bar\">\n");
    out.append(str("      <div><h2 id=\"ks-swaps-title\">", tr(en, "Matched to every Kense subsystem", "按 Kense 子系统与工作流匹配应用"), "</h2><p>", tr(en, "Jump straight from your subsystem or workflow into its verified KStore packages.", "点击任一场景卡片，直接筛选对应分类或打开应用在线试跑。"), "</p></div>\n"));
    out.append(str("      <a class=\"ks-section-link\" href=\"#apps\">", tr(en, "View full catalog ↓", "查看完整目录 ↓"), "</a>\n"));
    out.append("    </div>\n");
    out.append("    <div class=\"ks-swaps-grid\" data-ks-swaps></div>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 5. Two-Column Ranked Shelves
    // =========================================================================
    out.append(str("<section class=\"ks-shelves-section\" aria-label=\"", tr(en, "Curated rankings", "精选榜单"), "\">\n"));
    out.append("  <div class=\"kense-shell ks-shelves-grid\">\n");
    out.append(str("    <div class=\"ks-shelf-card\"><div class=\"ks-shelf-head\"><h2>", tr(en, "Most formally verified", "高契约验证榜单"), "</h2><span class=\"ks-shelf-sub\">k verify · SMT</span></div><ol class=\"ks-rank-list\" data-ks-rank-verified></ol></div>\n"));
    out.append(str("    <div class=\"ks-shelf-card\"><div class=\"ks-shelf-head\"><h2>", tr(en, "Rich KAP v1 capabilities", "高频 KAP 能力榜单"), "</h2><span class=\"ks-shelf-sub\">kense-os.kap.v1</span></div><ol class=\"ks-rank-list\" data-ks-rank-actions></ol></div>\n"));
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 6. Main Interactive Catalog (`#apps`) — Rustyard `#apps` Full Parity
    // =========================================================================
    out.append("<section id=\"apps\" class=\"ks-catalog-section\" aria-labelledby=\"apps-title\">\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <div class=\"ks-catalog-head\">\n");
    out.append(str(
        "      <h2 id=\"apps-title\" class=\"ks-catalog-title\">",
        tr(en, "The catalog,<br><span>filtered your way.</span>", "应用目录，<br><span>按你的方式筛选。</span>"),
        "</h2>\n"
    ));
    out.append(str(
        "      <p class=\"ks-catalog-trust\">",
        tr(
            en,
            "Every package in KStore ships with explicit permissions, deterministic KAP v1 JSONL schemas, executable conformance vectors, and k verify formal contracts.",
            "KStore 中每个应用包均包含显式权限清单、确定性 KAP v1 JSONL 协议、可执行一致性测试向量以及 k verify 形式化契约。"
        ),
        "</p>\n"
    ));
    out.append("    </div>\n");

    // Filter Toolbar
    out.append("    <div class=\"ks-filters\">\n");
    out.append("      <div class=\"ks-filter-bar\">\n");
    out.append("        <form class=\"ks-filter-search\" role=\"search\" action=\"#apps\" method=\"get\" data-ks-filter-form>\n");
    out.append(str("          <label class=\"sr-only\" for=\"ks-filter\">", tr(en, "Search the catalog", "搜索应用目录"), "</label>\n"));
    out.append(str("          ", store_search_icon(), "<input id=\"ks-filter\" name=\"q\" type=\"search\" placeholder=\"", tr(en, "Search apps, actions, tags, or subsystems", "搜索应用名称、动作 ID、标签或子系统"), "\" autocomplete=\"off\">\n"));
    out.append("        </form>\n");

    // Runtime / Profile Chips
    out.append(str("        <div class=\"ks-profile-chips\" role=\"group\" aria-label=\"", tr(en, "Runtime profile", "运行形态筛选"), "\" data-ks-profiles>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"all\" aria-pressed=\"true\">", tr(en, "All", "全部"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"featured\" aria-pressed=\"false\">", tr(en, "Featured", "精选"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"offline\" aria-pressed=\"false\">", tr(en, "Offline · 0 Net", "离线零权限"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"multi-action\" aria-pressed=\"false\">", tr(en, "Multi-Action", "多动作"), "</button>\n"));
    out.append("        </div>\n");

    // Multi-Select Tags Popover
    out.append("        <div class=\"ks-feats\" data-ks-feats>\n");
    out.append(str(
        "          <button type=\"button\" id=\"ks-feats-btn\" class=\"ks-feats-btn\" aria-haspopup=\"dialog\" aria-expanded=\"false\" aria-controls=\"ks-feats-panel\"><span>",
        tr(en, "Tags", "标签筛选"),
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

    // Sort Select
    out.append(str(
        "        <label class=\"ks-sort\"><span>", tr(en, "Sort", "排序"), "</span>",
        "<select id=\"ks-sort\">",
        "<option value=\"suggested\">", tr(en, "Suggested", "推荐排序"), "</option>",
        "<option value=\"contracts\">", tr(en, "Most contracts", "契约最多"), "</option>",
        "<option value=\"actions\">", tr(en, "Most actions", "动作最多"), "</option>",
        "<option value=\"conformance\">", tr(en, "Most tests", "测试最多"), "</option>",
        "<option value=\"name\">", tr(en, "Name A–Z", "名称 A–Z"), "</option>",
        "</select></label>\n"
    ));

    // View Switcher (Grid vs Compact Table)
    out.append(str("        <div class=\"ks-view-switch\" role=\"group\" aria-label=\"", tr(en, "Display mode", "展示视图"), "\" data-ks-view-switch>\n"));
    out.append(str("          <button type=\"button\" data-view=\"grid\" aria-pressed=\"true\" title=\"", tr(en, "Card grid", "卡片视图"), "\">", tr(en, "Cards", "卡片"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-view=\"table\" aria-pressed=\"false\" title=\"", tr(en, "Compact table", "表格视图"), "\">", tr(en, "Table", "表格"), "</button>\n"));
    out.append("        </div>\n");
    out.append("      </div>\n");

    // Category Tiles Grid (All + 8 canonical KStore categories)
    out.append(str("      <div class=\"ks-cats\" role=\"group\" aria-label=\"", tr(en, "Category", "应用分类"), "\" data-ks-cats></div>\n"));
    out.append(str("      <div id=\"ks-picked\" class=\"ks-picked\" role=\"group\" aria-label=\"", tr(en, "Selected filters", "已选筛选条件"), "\" hidden></div>\n"));
    out.append("    </div>\n");

    // Status Row
    out.append("    <div class=\"ks-status-row\">\n");
    out.append(str("      <p id=\"ks-count\" class=\"ks-shown\" aria-live=\"polite\">", tr(en, "Loading applications…", "正在加载应用目录…"), "</p>\n"));
    out.append(str("      <button type=\"button\" id=\"ks-reset-all\" class=\"ks-reset-link\" hidden>", tr(en, "Clear all filters", "清空筛选条件"), "</button>\n"));
    out.append("    </div>\n");

    // App Cards Grid + Compact Table Container
    out.append("    <div class=\"ks-grid\" id=\"ks-grid\" data-ks-grid></div>\n");
    out.append("    <div class=\"ks-table-wrap\" id=\"ks-table-wrap\" data-ks-table hidden></div>\n");

    // Pagination + Empty State
    out.append(str("    <div class=\"ks-more-row\"><button type=\"button\" id=\"ks-more\" class=\"kense-pill kense-pill--secondary\" hidden>", tr(en, "Show more", "加载更多"), "</button></div>\n"));
    out.append(str(
        "    <div id=\"ks-empty\" class=\"ks-empty\" hidden><h3>", tr(en, "No matching applications", "未找到匹配的应用"), "</h3><p>",
        tr(en, "Try another keyword, clear active filters, or submit a new KAP v1 package to KStore.", "请尝试更换关键词、重置筛选条件，或向 KStore 提交新的 KAP v1 应用包。"),
        "</p><div class=\"ks-empty-actions\"><button type=\"button\" class=\"kense-pill kense-pill--secondary\" data-ks-empty-reset>",
        tr(en, "Reset filters", "重置筛选"),
        "</button><a class=\"kense-pill kense-pill--solid\" href=\"#submit\">",
        tr(en, "Build app scaffold ↓", "生成应用脚手架 ↓"), "</a></div></div>\n"
    ));
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 7. KAP v1 Protocol (KAP-01..10) & Interactive Submit App Scaffold Builder
    // =========================================================================
    out.append("<section id=\"protocol\" class=\"ks-protocol-section\" aria-labelledby=\"ks-proto-title\">\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <div class=\"ks-section-bar\">\n");
    out.append(str("      <div><p class=\"ks-open-kicker\">", tr(en, "Open Registry · Admission & Publishing", "开放准入规范 · 一键上架"), "</p><h2 id=\"ks-proto-title\">", tr(en, "KAP v1 protocol & interactive app scaffold", "KAP v1 准入协议与交互式应用脚手架"), "</h2></div>\n"));
    out.append("      <div class=\"ks-tab-group\" role=\"tablist\" data-ks-proto-tabs>\n");
    out.append(str("        <button type=\"button\" class=\"ks-tab-btn\" role=\"tab\" aria-selected=\"true\" data-proto-tab=\"submit\">", tr(en, "Submit to KStore", "提交应用脚手架"), "</button>\n"));
    out.append(str("        <button type=\"button\" class=\"ks-tab-btn\" role=\"tab\" aria-selected=\"false\" data-proto-tab=\"rules\">", tr(en, "KAP-01 .. KAP-10 Rules", "KAP-01..10 规范"), "</button>\n"));
    out.append(str("        <button type=\"button\" class=\"ks-tab-btn\" role=\"tab\" aria-selected=\"false\" data-proto-tab=\"handshake\">", tr(en, "8-Frame Handshake", "8 帧 JSONL 握手"), "</button>\n"));
    out.append("      </div>\n");
    out.append("    </div>\n");

    // Panel A: Interactive Submit Scaffold Builder (`#submit`)
    out.append("    <div id=\"submit\" class=\"ks-proto-panel\" data-proto-panel=\"submit\">\n");
    out.append("      <div class=\"ks-submit-controls\">\n");
    out.append(str("        <div class=\"ks-submit-field\"><label>", tr(en, "Target category", "目标分类"), "</label><div class=\"ks-submit-cats\" data-ks-submit-cats></div></div>\n"));
    out.append(str(
        "        <div class=\"ks-submit-field\"><label for=\"ks-submit-id\">", tr(en, "Application ID (a-z, 0-9, hyphen, <= 24 chars)", "应用 ID（小写字母、数字、连字符，≤ 24 字符）"),
        "</label><div class=\"ks-submit-id-row\"><input id=\"ks-submit-id\" type=\"text\" value=\"my-kap-app\" spellcheck=\"false\" autocomplete=\"off\"><span class=\"ks-badge ks-badge--verified\" data-ks-submit-status>apps/office/my-kap-app/</span></div></div>\n"
    ));
    out.append("      </div>\n");
    out.append("      <div class=\"ks-submit-outputs\">\n");
    out.append(str("        <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\">", tr(en, "1. Monorepo scaffold & verification gate", "1. 目录脚手架与三道门禁验收"), "</span><button type=\"button\" class=\"ks-copy-btn\" data-ks-submit-cmd-copy data-copy=\"\" data-kind=\"command\">", store_copy_icons(), "<span>", tr(en, "Copy", "复制"), "</span></button></div><pre class=\"ks-code-block\" data-ks-submit-cmd></pre></div>\n"));
    out.append(str("        <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\" data-ks-submit-meta-label>2. apps/office/my-kap-app/store.json</span><button type=\"button\" class=\"ks-copy-btn\" data-ks-submit-json-copy data-copy=\"\" data-kind=\"text\">", store_copy_icons(), "<span>", tr(en, "Copy", "复制"), "</span></button></div><pre class=\"ks-code-block\" data-ks-submit-json></pre></div>\n"));
    out.append("      </div>\n");
    out.append("      <div class=\"ks-gates-grid\">\n");
    out.append(str("        <div class=\"ks-gate-card\"><strong>", tr(en, "Gate 1 · Catalog & Schema", "门禁 1 · 目录与封闭 Schema"), "</strong><p>", tr(en, "node scripts/build-catalog.mjs --check enforces category placement, closed JSON Schema 2020-12, zero orphan actions, and bilingual metadata.", "校验分类归属、封闭 JSON Schema 2020-12、无孤立动作以及完整双语文档元数据。"), "</p></div>\n"));
    out.append(str("        <div class=\"ks-gate-card\"><strong>", tr(en, "Gate 2 · Native K Formal Proofs", "门禁 2 · 原生 K 形式化证明"), "</strong><p>", tr(en, "k verify src/main.k --solver builtin --stats must pass with zero counterexamples, unknowns, or vacuous proofs.", "必须通过 k verify 内置求解器验证，零反例、零未知、零空证明。"), "</p></div>\n"));
    out.append(str("        <div class=\"ks-gate-card\"><strong>", tr(en, "Gate 3 · Live KAP v1 Conformance", "门禁 3 · KAP v1 实机一致性"), "</strong><p>", tr(en, "node scripts/verify-apps.mjs compiles the Pure-K binary and executes every conformance vector over the real 8-frame JSONL handshake.", "编译纯 K 二进制并通过真实 8 帧 JSONL 握手跑通全部 conformance.json 测试向量。"), "</p></div>\n"));
    out.append("      </div>\n");
    out.append("      <div class=\"ks-open-actions\" style=\"margin-top:16px\">\n");
    out.append(str("        <a class=\"kense-pill kense-pill--solid\" href=\"https://github.com/kense-labs/kstore/pulls\" target=\"_blank\" rel=\"noreferrer\">", shell_icon("github", 15), "<span>", tr(en, "Open PR on kense-labs/kstore ↗", "前往 kense-labs/kstore 提 PR ↗"), "</span></a>\n"));
    out.append(str("        <a class=\"kense-pill kense-pill--secondary\" href=\"/assets/kstore-catalog.json\" target=\"_blank\" rel=\"noreferrer\"><span>", tr(en, "Inspect catalog.json", "查看目录索引 JSON"), "</span></a>\n"));
    out.append("      </div>\n");
    out.append("    </div>\n");

    // Panel B: KAP-01 .. KAP-10 Rules Table (hydrated by store_fx.js)
    out.append("    <div class=\"ks-proto-panel\" data-proto-panel=\"rules\" hidden><div class=\"ks-table-wrap\" data-ks-rules-table></div></div>\n");

    // Panel C: 8-Frame Handshake & .kapp Layout
    out.append("    <div class=\"ks-proto-panel\" data-proto-panel=\"handshake\" hidden>\n");
    out.append("      <div class=\"ks-submit-outputs\">\n");
    out.append(str(
        "        <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\">", tr(en, "Canonical .kapp Package Layout", "标准 .kapp 应用包目录结构"), "</span></div>",
        "<pre class=\"ks-code-block\">apps/&lt;category&gt;/&lt;app-id&gt;/\n├── k.kcl                           # Pure-K package (zero vendor/)\n├── store.json                      # KStore catalog metadata (zh/en)\n├── src/main.k                      # Pure-K KAP v1 binary + requires/ensures\n└── package/\n    ├── manifest.json               # kense-os.app.v2 + kense-os.kap.v1\n    ├── capabilities.json           # Typed actions, errors &amp; examples\n    ├── features.json               # UI-to-action-to-test traceability\n    ├── permissions.json            # Explicit permissions ([] offline)\n    ├── schemas/*.json              # Closed JSON Schema 2020-12 subset\n    ├── tests/conformance.json      # Executable conformance vectors\n    └── docs/{user.md,agent.md}     # Human &amp; AI Agent guides</pre></div>\n"
    ));
    out.append(str(
        "        <div class=\"ks-detail-box\"><div class=\"ks-detail-tabs\"><span class=\"ks-box-label\">", tr(en, "8-Frame UTF-8 JSONL Control Handshake (<= 1 MiB)", "标准 8 帧 UTF-8 JSONL 控制握手（≤ 1 MiB）"), "</span></div>",
        "<pre class=\"ks-code-block\">{\"protocol\":\"kense-os.kap.v1\",\"requestId\":1,\"method\":\"kap.hello\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":2,\"method\":\"kap.describe\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":3,\"method\":\"kap.health\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":4,\"method\":\"kap.state\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":5,\"method\":\"kap.events\",\"params\":{}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":6,\"method\":\"kap.validate\",\"params\":{\"action\":\"...\",\"input\":{}}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":7,\"method\":\"kap.invoke\",\"params\":{\"action\":\"...\",\"input\":{}}}\n{\"protocol\":\"kense-os.kap.v1\",\"requestId\":8,\"method\":\"kap.shutdown\",\"params\":{}}</pre></div>\n"
    ));
    out.append("      </div>\n");
    out.append("    </div>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 8. Interactive 4-Tab App Detail Dialog (`#ks-detail-modal`)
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

// Standalone SEO-friendly App Detail Page (`/store/apps/<id>/` & `/en/store/apps/<id>/`),
// mirroring `rustyard.store/apps/<id>/` with full 4-tab Playground, Schemas, Conformance & Docs.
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
