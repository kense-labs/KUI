// Bilingual Kense homepage.
// Pure-K loader for the Kense company landing templates (`company/page_*.html`).

namespace kui_site;

import std;
import kui_catalog.catalog;
import .util;

fn company_page(site_root: const u8[:], en: bool, gpui_base: const u8[:]) -> u8[>..] {
    let fname = if en { "company/page_en.html" } else { "company/page_zh.html" };
    let tmpl = read_text(kui_catalog::path_join(site_root, fname));
    replace_all(tmpl, "{gpui_base}", gpui_base)
}
