// Bilingual KGame official product site (`/kgame/`) and download hub (`/kgame/download/`).
// Pure-K loader for the KGame templates (`kgame/*.html`).

namespace kui_site;

import std;
import kui_catalog.catalog;
import .util;

fn kgame_page(site_root: const u8[:], en: bool, gpui_base: const u8[:]) -> u8[>..] {
    let fname = if en { "kgame/page_en.html" } else { "kgame/page_zh.html" };
    let tmpl = read_text(kui_catalog::path_join(site_root, fname));
    replace_all(tmpl, "{gpui_base}", gpui_base)
}

fn kgame_download_page(site_root: const u8[:], en: bool) -> u8[>..] {
    let fname = if en { "kgame/download_en.html" } else { "kgame/download_zh.html" };
    read_text(kui_catalog::path_join(site_root, fname))
}
