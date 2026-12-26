// Bilingual Kense App Store (`/store/`, `/en/store/`, and `/store/apps/<id>/`).
// Clean Kense Studio Edition storefront: interactive Pure-K WebGL 3D sculptures (`solids.bin`),
// optical gradient floor, WebGL heat-flow CTA, category icons, 64x64 Kense sculpted app emblems,
// borderless porcelain plinth catalog, live in-browser app try-out, and a quiet developer submit footer.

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
    // 1. Studio Optical Hero + Floating Pure-K WebGL 3D App Dock
    // =========================================================================
    out.append("<section class=\"kense-hero ks-hero\" data-kense-hero aria-labelledby=\"ks-hero-title\">\n");
    out.append("  <div class=\"kense-hero-optics\" data-kense-optics aria-hidden=\"true\">\n");
    out.append("    <div class=\"kense-optics-glow\"></div>\n");
    out.append("    <canvas class=\"kense-hero-floor\" data-hero-floor width=\"160\" height=\"96\" hidden></canvas>\n");
    out.append("  </div>\n");
    out.append("  <div class=\"kense-shell ks-hero-grid\">\n");
    out.append("    <div class=\"ks-hero-pitch\">\n");
    out.append(str(
        "      <p class=\"kense-family-layer ks-hero-kicker\">Kense Store</p>\n",
        "      <h1 id=\"ks-hero-title\" class=\"ks-hero-title\">",
        tr(en, "Kense App Store", "Kense 应用商店"),
        "</h1>\n",
        "      <p class=\"ks-hero-lead\">",
        tr(
            en,
            "Curated desktop and agent applications—security-reviewed, offline-sandboxed, ready to try online or install in one click.",
            "精选可信桌面与智能体应用。每款应用均经过安全审核与隔离验证，打开即可在线体验或一键安装使用。"
        ),
        "</p>\n"
    ));

    // Sculpted Capsule Search Combobox (`/` shortcut + live suggestions)
    out.append("      <form role=\"search\" action=\"#apps\" method=\"get\" class=\"ks-hero-search\" data-ks-hero-search>\n");
    out.append(str("        <label class=\"sr-only\" for=\"ks-hero-q\">", tr(en, "Search apps, categories, or features", "搜索应用、分类或功能"), "</label>\n"));
    out.append(str(
        "        ", store_search_icon(),
        "<input id=\"ks-hero-q\" name=\"q\" type=\"search\" placeholder=\"",
        tr(en, "Search apps, categories, or features", "搜索应用、分类或功能"),
        "\" autocomplete=\"off\" role=\"combobox\" aria-autocomplete=\"list\" aria-expanded=\"false\" aria-controls=\"ks-suggest\">",
        "<kbd class=\"ks-kbd\" aria-hidden=\"true\">/</kbd>\n"
    ));
    out.append(str("        <ul id=\"ks-suggest\" class=\"ks-suggest\" role=\"listbox\" aria-label=\"", tr(en, "Matching applications", "匹配的应用"), "\" hidden></ul>\n"));
    out.append("      </form>\n");

    // Signature Kense WebGL Heat-Flow Primary Capsule + Secondary Publish Link
    out.append("      <div class=\"ks-hero-actions\">\n");
    out.append(str(
        "        <a class=\"kense-pill kense-pill--heat\" data-heat-flow href=\"#apps\">",
        "<canvas class=\"kense-heat-canvas\" aria-hidden=\"true\"></canvas>",
        "<span class=\"kense-pill-content\"><span class=\"kense-action-content\"><span class=\"kense-action-label\" data-ks-browse-label>",
        tr(en, "Browse all apps", "浏览全部应用"),
        "</span>", store_arrow_svg(), "</span></span></a>\n"
    ));
    out.append(str(
        "        <a class=\"kense-pill kense-pill--outline\" href=\"#publish\"><span>",
        tr(en, "Submit an App", "提交应用"), "</span></a>\n"
    ));
    out.append("      </div>\n");

    // Calm Human Store Summary
    out.append(str(
        "      <p class=\"ks-hero-spec\" aria-label=\"", tr(en, "Store summary", "商店概览"), "\">",
        "<span class=\"ks-spec-item\"><strong data-ks-stat=\"apps\">16</strong><span>", tr(en, "verified apps", "款精选应用"), "</span></span>",
        "<span class=\"ks-spec-item\"><strong data-ks-stat=\"categories\">8</strong><span>", tr(en, "categories", "大分类"), "</span></span>",
        "<span class=\"ks-spec-item\"><span>", tr(en, "Free · Offline sandboxed", "开源免费 · 离线安全运行"), "</span></span>",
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
        "      <div class=\"ks-hero-picks-bar\" aria-label=\"", tr(en, "Featured quick launch", "精选直达"), "\">\n",
        "        <span class=\"ks-hero-picks-label\">", tr(en, "Featured", "精选直达"), "</span>\n",
        "        <div class=\"ks-hero-picks\" data-ks-picks></div>\n",
        "      </div>\n"
    ));
    out.append("    </div>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 2. Main Application Catalog (`#apps`) — Category Icons + Porcelain Cards
    // =========================================================================
    out.append("<section id=\"apps\" class=\"kense-section kense-opening-anchor ks-catalog-section\" aria-labelledby=\"apps-title\">\n");
    out.append("  <div class=\"kense-opening-backdrop\" aria-hidden=\"true\"></div>\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <div class=\"kense-section-head kense-section-head--center kense-reveal\">\n");
    out.append(str("      <h2 id=\"apps-title\">", tr(en, "All Applications", "全部应用"), "</h2>\n"));
    out.append(str(
        "      <p>",
        tr(
            en,
            "Browse by category or keyword. Open any app to view details, try it live, or install it.",
            "按分类或关键词快速查找，点击任意应用即可查看详情、在线体验或安装使用。"
        ),
        "</p>\n"
    ));
    out.append("    </div>\n");

    // Category Capsule Bar + Clean Single-Row Filter Bar
    out.append("    <div class=\"ks-filters\">\n");
    out.append(str("      <div class=\"ks-cats\" role=\"group\" aria-label=\"", tr(en, "Category", "应用分类"), "\" data-ks-cats></div>\n"));
    out.append("      <div class=\"ks-filter-bar\">\n");
    out.append("        <form class=\"ks-filter-search\" role=\"search\" action=\"#apps\" method=\"get\" data-ks-filter-form>\n");
    out.append(str("          <label class=\"sr-only\" for=\"ks-filter\">", tr(en, "Filter applications", "筛选应用"), "</label>\n"));
    out.append(str("          ", store_search_icon(), "<input id=\"ks-filter\" name=\"q\" type=\"search\" placeholder=\"", tr(en, "Filter by name, feature, or tag", "按名称、功能或标签筛选"), "\" autocomplete=\"off\">\n"));
    out.append("        </form>\n");

    out.append(str("        <div class=\"ks-profile-chips\" role=\"group\" aria-label=\"", tr(en, "Quick filter", "快捷筛选"), "\" data-ks-profiles>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"all\" aria-pressed=\"true\">", tr(en, "All", "全部"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"featured\" aria-pressed=\"false\">", tr(en, "Featured", "精选"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-profile=\"offline\" aria-pressed=\"false\">", tr(en, "Offline", "离线可用"), "</button>\n"));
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
        "<option value=\"suggested\">", tr(en, "Recommended", "推荐排序"), "</option>",
        "<option value=\"actions\">", tr(en, "Most features", "功能最多"), "</option>",
        "<option value=\"name\">", tr(en, "Name A–Z", "名称 A–Z"), "</option>",
        "</select></label>\n"
    ));

    out.append(str("        <div class=\"ks-view-switch\" role=\"group\" aria-label=\"", tr(en, "Display mode", "展示视图"), "\" data-ks-view-switch>\n"));
    out.append(str("          <button type=\"button\" data-view=\"grid\" aria-pressed=\"true\" title=\"", tr(en, "Card grid", "卡片视图"), "\">", tr(en, "Cards", "卡片"), "</button>\n"));
    out.append(str("          <button type=\"button\" data-view=\"table\" aria-pressed=\"false\" title=\"", tr(en, "Compact list", "列表视图"), "\">", tr(en, "List", "列表"), "</button>\n"));
    out.append("        </div>\n");
    out.append("      </div>\n");
    out.append(str("      <div id=\"ks-picked\" class=\"ks-picked\" role=\"group\" aria-label=\"", tr(en, "Selected filters", "已选筛选条件"), "\" hidden></div>\n"));
    out.append("    </div>\n");

    // Status Row
    out.append("    <div class=\"ks-status-row\">\n");
    out.append(str("      <p id=\"ks-count\" class=\"ks-shown\" aria-live=\"polite\">", tr(en, "Loading applications…", "正在加载应用…"), "</p>\n"));
    out.append(str("      <button type=\"button\" id=\"ks-reset-all\" class=\"ks-reset-link\" hidden>", tr(en, "Clear filters", "清空筛选"), "</button>\n"));
    out.append("    </div>\n");

    // Porcelain Plinth Grid & List
    out.append("    <div class=\"ks-grid\" id=\"ks-grid\" data-ks-grid></div>\n");
    out.append("    <div class=\"ks-table-wrap\" id=\"ks-table-wrap\" data-ks-table hidden></div>\n");

    out.append(str("    <div class=\"ks-more-row\"><button type=\"button\" id=\"ks-more\" class=\"kense-pill kense-pill--outline\" hidden>", tr(en, "Show more", "加载更多"), "</button></div>\n"));
    out.append(str(
        "    <div id=\"ks-empty\" class=\"ks-empty\" hidden><h3>", tr(en, "No matching applications", "未找到匹配的应用"), "</h3><p>",
        tr(en, "Try another keyword or clear active filters to browse the full catalog.", "试试更换关键词或清空筛选条件，浏览全部商店应用。"),
        "</p><div class=\"ks-empty-actions\"><button type=\"button\" class=\"kense-pill kense-pill--outline\" data-ks-empty-reset>",
        tr(en, "Reset filters", "重置筛选"),
        "</button></div></div>\n"
    ));
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 3. Kense 3D Porcelain Bento (`#guarantees`) — Plain-Language Store Promise
    // =========================================================================
    out.append("<section id=\"guarantees\" class=\"kense-section ks-bento-section\" aria-labelledby=\"ks-bento-title\">\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <div class=\"kense-section-head kense-section-head--center kense-reveal\">\n");
    out.append(str("      <h2 id=\"ks-bento-title\">", tr(en, "Built for Peace of Mind", "安心体验每一款应用"), "</h2>\n"));
    out.append(str(
        "      <p>",
        tr(
            en,
            "Reviewed before release, isolated by default, and ready to try right in your browser.",
            "每一款上架应用都经过独立审核、隐私隔离与在线试用验证。"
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
    out.append(str("          <h3>", tr(en, "Verified & Signed Releases", "安全审核与签名保障"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Every release is reviewed and integrity-signed before publishing, with clean upgrades and instant rollback.", "每款上架应用均经过独立审核与完整签名，安装升级全程可追溯，随时一键回滚。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    // Card 2: clay-shield
    out.append("      <article class=\"kense-bento-card\" data-kense-tilt data-solid-entrance=\"pending\">\n");
    out.append("        <div class=\"kense-tilt-surface\" data-kense-tilt-surface>\n");
    out.append("          <div class=\"kense-bento-art\"><div class=\"kense-clay-stage\" data-kense-solid=\"clay-shield\" aria-hidden=\"true\">\n");
    out.append("            <svg class=\"kense-solid-fallback\" viewBox=\"0 0 320 220\" fill=\"none\" aria-hidden=\"true\" focusable=\"false\"><ellipse cx=\"160\" cy=\"194\" rx=\"96\" ry=\"12\" fill=\"currentColor\" opacity=\"0.06\"/><path d=\"M126 92V66a34 34 0 0 1 68 0v26\" stroke=\"var(--ink)\" stroke-width=\"10\" stroke-linecap=\"round\"/><rect x=\"96\" y=\"86\" width=\"128\" height=\"94\" rx=\"20\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><circle cx=\"160\" cy=\"132\" r=\"14\" fill=\"#10B981\"/></svg>\n");
    out.append("            <canvas width=\"480\" height=\"340\"></canvas>\n");
    out.append("          </div></div>\n");
    out.append(str("          <h3>", tr(en, "Private & Offline by Default", "离线隐私，零多余权限"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Apps run locally in an isolated sandbox with zero ambient network access or exposure to your personal credentials.", "应用在本地隔离沙箱内独立运行，默认不联网、不触碰宿主机隐私文件与个人凭证。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    // Card 3: clay-release
    out.append("      <article class=\"kense-bento-card\" data-kense-tilt data-solid-entrance=\"pending\">\n");
    out.append("        <div class=\"kense-tilt-surface\" data-kense-tilt-surface>\n");
    out.append("          <div class=\"kense-bento-art\"><div class=\"kense-clay-stage\" data-kense-solid=\"clay-release\" aria-hidden=\"true\">\n");
    out.append("            <svg class=\"kense-solid-fallback\" viewBox=\"0 0 320 220\" fill=\"none\" aria-hidden=\"true\" focusable=\"false\"><ellipse cx=\"160\" cy=\"194\" rx=\"112\" ry=\"12\" fill=\"currentColor\" opacity=\"0.055\"/><rect x=\"56\" y=\"54\" width=\"208\" height=\"118\" rx=\"18\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><rect x=\"78\" y=\"72\" width=\"44\" height=\"44\" rx=\"8\" fill=\"var(--surface-muted)\"/><rect x=\"138\" y=\"64\" width=\"44\" height=\"52\" rx=\"8\" fill=\"#2563EB\"/><rect x=\"198\" y=\"72\" width=\"44\" height=\"44\" rx=\"8\" fill=\"#10B981\"/></svg>\n");
    out.append("            <canvas width=\"480\" height=\"340\"></canvas>\n");
    out.append("          </div></div>\n");
    out.append(str("          <h3>", tr(en, "Try Instantly in Browser", "无需安装，打开即试"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Click any listing to test its features live right here before deciding to install it on your machine.", "点击任意应用即可在页面内直接试用核心能力，确认顺手后再安装到本地。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    // Card 4 (Wide-end): clay-rust
    out.append("      <article class=\"kense-bento-card kense-bento-card--wide-end\" data-kense-tilt data-solid-entrance=\"pending\">\n");
    out.append("        <div class=\"kense-tilt-surface\" data-kense-tilt-surface>\n");
    out.append("          <div class=\"kense-bento-art\"><div class=\"kense-clay-stage\" data-kense-solid=\"clay-rust\" aria-hidden=\"true\">\n");
    out.append("            <svg class=\"kense-solid-fallback\" viewBox=\"0 0 380 220\" fill=\"none\" aria-hidden=\"true\" focusable=\"false\"><ellipse cx=\"190\" cy=\"194\" rx=\"138\" ry=\"12\" fill=\"currentColor\" opacity=\"0.055\"/><rect x=\"58\" y=\"52\" width=\"152\" height=\"106\" rx=\"14\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><rect x=\"228\" y=\"56\" width=\"90\" height=\"122\" rx=\"14\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/></svg>\n");
    out.append("            <canvas width=\"560\" height=\"340\"></canvas>\n");
    out.append("          </div></div>\n");
    out.append(str("          <h3>", tr(en, "Made for Humans & AI Assistants", "人与智能体共用一套应用"), "</h3>\n"));
    out.append(str("          <p>", tr(en, "Every app works seamlessly for everyday desktop use and can also be invoked directly by your AI assistants.", "既支持日常桌面操作，也能直接交由你的 AI 助手按需调用，无缝融入个人工作流。"), "</p>\n"));
    out.append("        </div>\n");
    out.append("      </article>\n");

    out.append("    </div>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 4. Compact Studio Publish Invitation (`#publish`) — Zero Technical Clutter
    // =========================================================================
    out.append("<section id=\"publish\" class=\"kense-section kense-section--panel kense-future ks-publish-section\" aria-labelledby=\"ks-publish-title\">\n");
    out.append("  <canvas class=\"kense-dot-field\" data-kense-dots aria-hidden=\"true\"></canvas>\n");
    out.append("  <div class=\"kense-shell\">\n");
    out.append("    <article class=\"kense-family-item ks-proto-hero\" data-solid-entrance=\"pending\">\n");
    out.append("      <div class=\"kense-solid\" data-kense-solid=\"kact\" aria-hidden=\"true\">\n");
    out.append("        <svg class=\"kense-solid-fallback\" viewBox=\"0 0 440 330\" fill=\"none\" aria-hidden=\"true\"><ellipse cx=\"222\" cy=\"274\" rx=\"152\" ry=\"18\" fill=\"currentColor\" opacity=\"0.06\"/><rect x=\"92\" y=\"62\" width=\"236\" height=\"158\" rx=\"16\" fill=\"var(--surface)\" stroke=\"var(--border-strong)\" stroke-width=\"1.2\"/><rect x=\"108\" y=\"80\" width=\"204\" height=\"122\" rx=\"10\" fill=\"var(--surface-muted)\" stroke=\"var(--border)\" stroke-width=\"1\"/><rect x=\"294\" y=\"132\" width=\"82\" height=\"82\" rx=\"16\" fill=\"#0284C7\" opacity=\"0.92\"/></svg>\n");
    out.append("        <canvas width=\"760\" height=\"570\"></canvas>\n");
    out.append("      </div>\n");
    out.append("      <div class=\"kense-family-copy\">\n");
    out.append(str("        <p class=\"kense-family-layer\">", tr(en, "For Developers", "开发者上架"), "</p>\n"));
    out.append(str("        <h2 id=\"ks-publish-title\" class=\"ks-proto-h2\">", tr(en, "Publish your app to Kense Store.", "将你的应用发布到 Kense 商店"), "</h2>\n"));
    out.append(str(
        "        <p>",
        tr(
            en,
            "Open and free for all builders. Package your app with a 64×64 SVG icon and submit a pull request to kense-labs/kstore—automated checks handle review and listing.",
            "面向所有开发者免费开放。准备好应用包与 64×64 标准 SVG 图标，向 kense-labs/kstore 提交 PR，通过自动审核后即可同步上架。"
        ),
        "</p>\n"
    ));
    out.append("        <div class=\"kense-family-links\">\n");
    out.append(str(
        "          <a class=\"kense-pill kense-pill--outline\" href=\"https://github.com/kense-labs/kstore\" target=\"_blank\" rel=\"noreferrer\">",
        "<span class=\"kense-action-content\"><span class=\"kense-action-label\">", tr(en, "Submit on GitHub", "前往 GitHub 提交应用"), "</span>", store_arrow_svg(), "</span></a>\n"
    ));
    out.append(str(
        "          <a class=\"kense-inline-link\" href=\"https://github.com/kense-labs/kstore/blob/main/CONTRIBUTING.md\" target=\"_blank\" rel=\"noreferrer\">",
        tr(en, "Submission & Icon Guide", "上架与图标规范"), "</a>\n"
    ));
    out.append("        </div>\n");
    out.append("      </div>\n");
    out.append("    </article>\n");
    out.append("  </div>\n");
    out.append("</section>\n");

    // =========================================================================
    // 5. Interactive App Detail & Live Try-Out Dialog (`#ks-detail-modal`)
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
