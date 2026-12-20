// SourceCards (CitationShelf) — Browse references associated with an answer and inspect a source.
// Direct 1:1 pure-K port of upstream KUI `registry/src/components/source_cards.rs`
// and `apps/story/src/family_story/operations.rs` ("source-cards").

namespace kui_source_cards;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.ops_surface;

struct Citation {
    domain: u8[..64] = [],
    title: u8[..128] = [],
    passage: u8[..256] = [],
    url: u8[..256] = [],
}

fn make_citation(domain: const u8[:], title: const u8[:], passage: const u8[:], url: const u8[:]) -> Citation {
    var d: u8[..64] = [];
    d.append(domain[0..min(domain.len, 64)]);
    var t: u8[..128] = [];
    t.append(title[0..min(title.len, 128)]);
    var p: u8[..256] = [];
    p.append(passage[0..min(passage.len, 256)]);
    var u: u8[..256] = [];
    u.append(url[0..min(url.len, 256)]);
    Citation { domain: d, title: t, passage: p, url: u }
}

enum SearchState {
    Searching,
    Ready,
    Failed,
    Empty,
}

enum SourceEventKind {
    None,
    Open,
    Retry,
}

struct SourceEvent {
    kind: SourceEventKind = SourceEventKind.None,
    url: u8[..256] = [],
}

struct CitationShelf {
    id_str: const u8[:] = "source-cards",
    query: u8[..256] = [],
    sources: Citation[..32] = [],
    previous: Citation[..32] = [],
    state: SearchState = SearchState.Ready,
    show_all: bool = false,
    selected: i64 = -1,
    hover: i64 = -1,
    intent: i64 = -1,
    intent_start: f64 = -1.0,
    grid_open_prev: bool = false,
    grid_fold: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    grid_h: f32 = 180.0,
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr(ui: const kui_ui::Ui&, en: const u8[:], zh: const u8[:]) -> const u8[:] {
    if is_zh(ui) { zh } else { en }
}

fn copy_citations(dst: Citation[..32]&, src: const Citation[:]) {
    let n = min(src.len, 32);
    dst.resize(n, Citation {});
    var i: i64 = 0;
    while i < n {
        dst[i] = src[i];
        i += 1;
    }
}

fn new(id: const u8[:], query: const u8[:], sources: const Citation[:]) -> CitationShelf {
    var q: u8[..256] = [];
    q.append(query[0..min(query.len, 256)]);
    var out = CitationShelf {
        id_str: id,
        query: q,
        state: SearchState.Ready,
        show_all: false,
        selected: -1,
        hover: -1,
        intent: -1,
        intent_start: -1.0,
        grid_open_prev: sources.len > 0,
        grid_h: 180.0,
        ..
    };
    copy_citations(out.sources, sources);
    out.grid_fold.reset(if sources.len > 0 { 1.0 } else { 0.0 });
    out
}

fn cite(st: CitationShelf&, i: i64) {
    if i >= 0 && i < st.sources.len {
        st.selected = i;
        if i >= 3 { st.show_all = true; }
    }
}

fn set_sources(st: CitationShelf&, sources: const Citation[:]) {
    copy_citations(st.sources, sources);
}

fn int_to_str(v: i64) -> u8[..24] {
    var b: u8[..24] = [];
    format(b, v);
    b
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var count: i64 = 0;
    var in_word = false;
    var i: i64 = 0;
    while i < name.len && count < 2 {
        let b = name[i];
        let ws = b == 32 || b == 9 || b == 10 || b == 13;
        if ws {
            in_word = false;
            i += 1;
        } else {
            var clen: i64 = 1;
            if b >= 0xF0 { clen = 4; }
            else if b >= 0xE0 { clen = 3; }
            else if b >= 0xC0 { clen = 2; }
            if i + clen > name.len { clen = name.len - i; }
            if !in_word {
                in_word = true;
                if out.len + clen <= 16 {
                    out.append(name[i..i + clen]);
                }
                count += 1;
            }
            i += clen;
        }
    }
    out
}

fn ops_avatar(ui: kui_ui::Ui&, name: const u8[:], idx: i64, side: f32) -> kui_ui::El {
    let p = kui::paint_get();
    let hues: u32[5] = [0x8a65ac, 0x327982, 0xab6b49, 0x5f71a1, 0x997536];
    let c = kui_ui::rgb(hues[((idx % 5) + 5) % 5]);
    kui_ui::div(ui)
        .flex_none()
        .size(side)
        .rounded_full()
        .bg(c.opacity(0.18))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, utf8_initials(name)).text_size(10.0).text_color(p.ink))
}

fn strip_www(domain: const u8[:]) -> const u8[:] {
    if domain.len >= 4 && domain[0] == 'w' && domain[1] == 'w' && domain[2] == 'w' && domain[3] == '.' {
        return domain[4..domain.len];
    }
    domain
}

fn site_mark(ui: kui_ui::Ui&, domain: const u8[:], idx: i64, fallback_side: f32) -> kui_ui::El {
    let p = kui::paint_get();
    let d = strip_www(domain);
    if d == "stripe.com" { return kui::brand_mark_el(ui, kui::BrandMark.Stripe, 15.0, p.ink); }
    if d == "github.com" { return kui::brand_mark_el(ui, kui::BrandMark.GitHub, 15.0, p.ink); }
    if d == "vercel.com" { return kui::brand_mark_el(ui, kui::BrandMark.Vercel, 15.0, p.ink); }
    if d == "linear.app" { return kui::brand_mark_el(ui, kui::BrandMark.Linear, 15.0, p.ink); }
    if d == "figma.com" { return kui::brand_mark_el(ui, kui::BrandMark.Figma, 15.0, p.ink); }
    ops_avatar(ui, domain, idx, fallback_side)
}

fn ops_rect_badge(ui: kui_ui::Ui&, label: const u8[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    kui_ui::div(ui)
        .flex_none()
        .px_pad(6.0)
        .rounded(r)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .child(kui_ui::text_el(ui, label).text_size(11.0).text_color(p.ink).whitespace_nowrap())
}

fn card_id(id_str: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id_str), "citation"), i)
}

fn more_btn_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "more")
}

fn open_btn_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "open")
}

fn retry_btn_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "retry")
}

fn render(st: CitationShelf&, ui: kui_ui::Ui&) -> kui_ui::El, SourceEvent {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let radius_md = kui::theme_global().tokens.radius.md;
    let r_surf = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id_str);
    let grid_inner_id = kui_ui::eid_child(base, "grid-inner");
    let more_id = more_btn_id(st.id_str);
    let open_id = open_btn_id(st.id_str);
    let retry_id = retry_btn_id(st.id_str);

    var emitted = SourceEvent {};

    // Retain previous sources while folding out so collapse animates smoothly.
    if st.sources.len > 0 {
        copy_citations(st.previous, st.sources);
    }
    let has_sources = st.sources.len > 0;
    let target: f32 = if has_sources { 1.0 } else { 0.0 };
    if st.grid_open_prev != has_sources {
        st.grid_open_prev = has_sources;
        st.grid_fold.duration(target, 0.21, rm);
    }
    let fold_amt_raw, fold_moving = st.grid_fold.value(rm);
    let fold_amt = kui_ui::clamp01(fold_amt_raw);
    if fold_moving { ui.request_animation_frame(); }
    let grid_mounted = has_sources || fold_amt > 0.001;
    if !grid_mounted {
        st.previous.resize(0, Citation {});
    }

    let measured_h = ui.bounds_of(grid_inner_id).size.height;
    if measured_h > 0.5 {
        st.grid_h = measured_h;
    }

    let shown_len: i64 = if has_sources { st.sources.len } else { st.previous.len };
    let prev_n_shown: i64 = if st.show_all { shown_len } else { min(shown_len, 3) };

    // Handle clicks & 320ms hover-intent delay BEFORE rendering cards and detail box.
    if ui.was_clicked(more_id) {
        st.show_all = !st.show_all;
    }
    if ui.was_clicked(retry_id) && st.state == SearchState.Failed {
        st.state = SearchState.Searching;
        emitted = SourceEvent { kind: SourceEventKind.Retry, .. };
    }

    var hovered_now: i64 = -1;
    var ci_check: i64 = 0;
    while ci_check < prev_n_shown {
        let cid = card_id(st.id_str, ci_check);
        if ui.was_clicked(cid) {
            st.cite(ci_check);
        }
        if ui.is_hovered(cid) {
            hovered_now = ci_check;
        }
        ci_check += 1;
    }
    let n_shown: i64 = if st.show_all { shown_len } else { min(shown_len, 3) };

    let now = kui_ui::now_secs();
    if hovered_now >= 0 {
        if st.hover >= 0 {
            st.intent = hovered_now;
            st.hover = hovered_now;
            st.intent_start = -1.0;
        } else if st.intent != hovered_now {
            st.intent = hovered_now;
            st.intent_start = now;
            ui.request_animation_frame();
        } else if st.intent_start >= 0.0 && (now - st.intent_start) >= 0.32 {
            st.hover = hovered_now;
        } else {
            ui.request_animation_frame();
        }
    } else if st.intent >= 0 {
        st.intent = -1;
        st.hover = -1;
        st.intent_start = -1.0;
    }

    let current: i64 = if st.hover >= 0 { st.hover } else { st.selected };
    if ui.was_clicked(open_id) && current >= 0 && current < st.sources.len {
        emitted = SourceEvent {
            kind: SourceEventKind.Open,
            url: st.sources[current].url,
        };
    }

    let state_lbl = match st.state {
        Searching => tr(ui, "Searching", "搜索中"),
        Ready => tr(ui, "Sources", "引用来源"),
        Failed => tr(ui, "Search failed", "搜索失败"),
        Empty => tr(ui, "No results", "无搜索结果"),
    };

    var meta_row = kui_ui::div(ui).w_full().min_w(0.0).flex_row().items_center().gap(6.0);
    if st.state == SearchState.Searching {
        meta_row = meta_row.child(kui::glyph_icon(ui, kui::Glyph.Search, 14.0, p.secondary));
    }
    meta_row = meta_row
        .child(kui::ops_note(ui, state_lbl).whitespace_nowrap())
        .child(ops_rect_badge(ui, int_to_str(st.sources.len)));
    if st.state == SearchState.Searching && st.sources.len > 0 {
        meta_row = meta_row.child(
            kui_ui::div(ui).flex_1().min_w(0.0)
                .child(kui::ops_note(ui, st.query).w_full().truncate())
        );
    }

    var panel = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(522.0)
        .p(24.0)
        .rounded(radius_md)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(kui_ui::text_el(ui, st.query).min_w(0.0).text_size(16.0).line_height(22.0).font_semibold().text_color(p.ink))
        .child(meta_row);

    // Citation grid wrapped in Fold
    if grid_mounted {
        let total_cards: i64 = n_shown + (if shown_len > 3 { 1 } else { 0 });
        let cols: i64 = if ui.viewport_w < 380.0 { 1 } else { 2 };
        let rows_n: i64 = if total_cards > 0 { (total_cards + cols - 1) / cols } else { 0 };
        var grid = kui_ui::div(ui).id_u64(grid_inner_id).w_full().min_w(0.0).flex_col().gap(8.0);

        var ri: i64 = 0;
        while ri < rows_n {
            var line = kui_ui::div(ui).w_full().min_w(0.0).flex_row().items_stretch().gap(8.0);
            var ci: i64 = 0;
            while ci < cols {
                let slot = ri * cols + ci;
                if slot < n_shown {
                    let c = if has_sources { st.sources[slot] } else { st.previous[slot] };
                    let cid = card_id(st.id_str, slot);
                    let is_cur = current == slot;
                    line = line.child(
                        kui_ui::div(ui)
                            .id_u64(cid)
                            .role(kgpui::Role.Button)
                            .aria_label(c.title)
                            .tab_index(0)
                            .flex_1()
                            .min_w(0.0)
                            .min_h(84.0)
                            .p(12.0)
                            .rounded(r_surf)
                            .bg(kgpui::transparent_black())
                            .hover_bg(p.hover)
                            .border_1()
                            .border_color(if is_cur { p.ink } else { p.line })
                            .flex_col()
                            .items_start()
                            .gap(8.0)
                            .cursor_pointer()
                            .focus_ring(p.focus)
                            .child(
                                kui_ui::div(ui)
                                    .w_full()
                                    .min_w(0.0)
                                    .flex_row()
                                    .items_center()
                                    .gap(8.0)
                                    .child(site_mark(ui, c.domain, slot, 20.0))
                                    .child(kui_ui::div(ui).flex_1().min_w(0.0).child(kui::ops_note(ui, c.domain).w_full().truncate()))
                                    .child(ops_rect_badge(ui, int_to_str(slot + 1)))
                            )
                            .child(kui_ui::text_el(ui, c.title).min_w(0.0).text_size(14.0).line_height(20.0).text_color(p.ink))
                    );
                } else if slot == n_shown && shown_len > 3 {
                    var more_card = kui_ui::div(ui)
                        .id_u64(more_id)
                        .role(kgpui::Role.Button)
                        .aria_label(tr(ui, "More sources", "更多来源"))
                        .tab_index(0)
                        .flex_1()
                        .min_w(0.0)
                        .min_h(84.0)
                        .p(12.0)
                        .rounded(r_surf)
                        .bg(kgpui::transparent_black())
                        .hover_bg(p.hover)
                        .border_1()
                        .border_color(p.line)
                        .flex_col()
                        .items_start()
                        .gap(8.0)
                        .cursor_pointer()
                        .focus_ring(p.focus);
                    if !st.show_all {
                        var mini = kui_ui::div(ui).flex_row().items_center().gap(4.0);
                        let end_m = min(shown_len, 6);
                        var mi: i64 = 3;
                        while mi < end_m {
                            let ms = if has_sources { st.sources[mi] } else { st.previous[mi] };
                            mini = mini.child(site_mark(ui, ms.domain, mi, 16.0));
                            mi += 1;
                        }
                        var more_title: u8[..48] = [];
                        more_title.append("+");
                        more_title.append(int_to_str(shown_len - 3));
                        more_title.append(" ");
                        more_title.append(tr(ui, "more", "个来源"));

                        var joined: u8[>..] = [];
                        var ji: i64 = 3;
                        while ji < shown_len {
                            if ji > 3 { joined.append(", "); }
                            let js = if has_sources { st.sources[ji] } else { st.previous[ji] };
                            joined.append(js.domain);
                            ji += 1;
                        }
                        more_card = more_card
                            .child(mini)
                            .child(kui::ops_title(ui, more_title))
                            .child(kui::ops_note(ui, joined).w_full().truncate());
                    } else {
                        more_card = more_card.child(kui::ops_title(ui, tr(ui, "Show less", "收起")));
                    }
                    line = line.child(more_card);
                }
                ci += 1;
            }
            grid = grid.child(line);
            ri += 1;
        }

        let fold_shell = kui_ui::div(ui)
            .mt(-12.0 * (1.0 - fold_amt))
            .w_full()
            .flex_none()
            .when(fold_amt < 0.999) { it.h(st.grid_h * fold_amt).overflow_hidden() }
            .opacity(fold_amt)
            .child(grid);
        panel = panel.child(fold_shell);
    }

    // Selected / hovered detail box
    if current >= 0 && current < st.sources.len {
        let sel = st.sources[current];
        panel = panel.child(
            kui_ui::div(ui)
                .w_full()
                .min_w(0.0)
                .p(10.0)
                .rounded(radius_md)
                .bg(p.stage)
                .flex_col()
                .items_start()
                .gap(8.0)
                .child(kui::ops_title(ui, sel.title))
                .child(kui::ops_note(ui, sel.passage))
                .child(kui::ops_text_action(ui, open_id, tr(ui, "Open source", "打开来源"), false))
        );
    }

    // Failed state Retry button
    if st.state == SearchState.Failed {
        panel = panel.child(
            kui_ui::div(ui).flex_row().items_center()
                .child(kui::ops_text_action(ui, retry_id, tr(ui, "Retry", "重试"), false))
        );
    }

    return panel, emitted;
}

// ---------------------------------------------------------------------------
// Story / Showcase Demo (matches KUI apps/story/src/family_story/operations.rs)
// ---------------------------------------------------------------------------

struct DemoState {
    shelf: CitationShelf = CitationShelf {},
    init_searching: bool = false,
    init_start: f64 = -1.0,
    retry_pending: bool = false,
    retry_start: f64 = -1.0,
    opened_url: u8[..256] = [],
}

var preview_states: DemoState[>..] = [];

fn sample_sources(ui: const kui_ui::Ui&, dst: Citation[..32]&) {
    dst.resize(7, Citation {});
    dst[0] = make_citation(
        "stripe.com",
        tr(ui, "Check the webhook signatures", "检查 Webhook 签名"),
        tr(ui, "Use the unchanged raw request body to verify the signature.", "使用未经转换的原始请求体验证签名。"),
        "https://docs.stripe.com/webhooks/signature",
    );
    dst[1] = make_citation(
        "mozilla.org",
        "Request: text()",
        tr(ui, "Read the request body as UTF-8 text.", "将请求体读取为 UTF-8 文本。"),
        "https://developer.mozilla.org/en-US/docs/Web/API/Request/text",
    );
    dst[2] = make_citation(
        "github.com",
        tr(ui, "Verifying signatures in App Router", "在 App Router 中验证签名"),
        tr(ui, "Check your route handler and signing secret.", "检查路由处理程序和签名密钥。"),
        "https://github.com/stripe/stripe-node",
    );
    dst[3] = make_citation(
        "vercel.com",
        "Vercel Functions",
        tr(ui, "Read the incoming Request in the handler.", "在处理程序中读取传入的 Request。"),
        "https://vercel.com/docs/functions",
    );
    dst[4] = make_citation(
        "linear.app",
        tr(ui, "Troubleshoot a webhook", "排查 Webhook"),
        tr(ui, "Inspect the delivery and signing details.", "检查投递和签名详情。"),
        "https://linear.app/docs/api-and-webhooks",
    );
    dst[5] = make_citation(
        "w3.org",
        "Web API",
        tr(ui, "Reference material for web requests.", "网页请求参考资料。"),
        "https://www.w3.org/",
    );
    dst[6] = make_citation(
        "figma.com",
        "Webhooks",
        tr(ui, "Compare webhook payload and delivery details.", "对比 Webhook 请求和投递详情。"),
        "https://developers.figma.com/docs/rest-api/webhooks/",
    );
}

fn demo_mode_id(idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_hash("demo:source-cards:mode"), idx)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    var dk: u8[..48] = [];
    format(dk, "demo:source_cards:s", slot);
    let reset = kui_ui::begin_demo(ui, dk, true);
    let _slot_idx = slot;
    while preview_states.len <= _slot_idx { preview_states.push(DemoState {}); }
    let ds .= preview_states[_slot_idx];
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();

    if reset {
        var samples: Citation[..32] = [];
        sample_sources(ui, samples);
        ds.shelf = new(
            "source-cards",
            tr(
                ui,
                "Why does my Stripe webhook fail signature verification in a Next.js route handler?",
                "为什么 Stripe Webhook 在 Next.js 路由中无法通过签名验证？",
            ),
            samples,
        );
        ds.shelf.state = if rm { SearchState.Ready } else { SearchState.Searching };
        ds.init_searching = !rm;
        ds.init_start = kui_ui::now_secs();
        ds.retry_pending = false;
        ds.retry_start = -1.0;
        ds.opened_url.resize(0);
    }

    let now = kui_ui::now_secs();
    // Initial 1500ms Searching -> Ready transition matching operations.rs
    if ds.init_searching {
        if rm || (now - ds.init_start) >= 1.5 {
            if ds.shelf.state == SearchState.Searching && ds.shelf.sources.len > 0 {
                ds.shelf.state = SearchState.Ready;
            }
            ds.init_searching = false;
        } else {
            ui.request_animation_frame();
        }
    }

    // Retry 350ms Searching -> Ready transition matching operations.rs
    if ds.retry_pending {
        if rm || (now - ds.retry_start) >= 0.35 {
            if ds.shelf.state == SearchState.Searching && ds.shelf.sources.len == 0 {
                sample_sources(ui, ds.shelf.sources);
                ds.shelf.state = SearchState.Ready;
            }
            ds.retry_pending = false;
        } else {
            ui.request_animation_frame();
        }
    }

    // Mode options (Live / Failed / No results)
    if ui.was_clicked(demo_mode_id(0)) {
        sample_sources(ui, ds.shelf.sources);
        ds.shelf.state = SearchState.Ready;
        ds.init_searching = false;
        ds.retry_pending = false;
    }
    if ui.was_clicked(demo_mode_id(1)) {
        ds.shelf.sources.resize(0, Citation {});
        ds.shelf.state = SearchState.Failed;
        ds.init_searching = false;
        ds.retry_pending = false;
    }
    if ui.was_clicked(demo_mode_id(2)) {
        ds.shelf.sources.resize(0, Citation {});
        ds.shelf.state = SearchState.Empty;
        ds.init_searching = false;
        ds.retry_pending = false;
    }

    let shelf_el, ev = ds.shelf.render(ui);
    match ev.kind {
        Open => {
            ds.opened_url.resize(0);
            ds.opened_url.append(ev.url);
        },
        Retry => {
            ds.retry_pending = true;
            ds.retry_start = kui_ui::now_secs();
            ui.request_animation_frame();
        },
        None => {},
    }

    let mode_labels: const u8[:][3] = [
        tr(ui, "Live", "实时"),
        tr(ui, "Failed", "失败"),
        tr(ui, "No results", "无结果"),
    ];
    let active_mode: i64 = match ds.shelf.state {
        Failed => 1,
        Empty => 2,
        _ => 0,
    };
    var mode_bar = kui_ui::div(ui).flex_row().flex_wrap().items_center().justify_center().gap(6.0);
    var mi: i64 = 0;
    while mi < 3 {
        let act = active_mode == mi;
        mode_bar = mode_bar.child(
            kui_ui::div(ui)
                .id_u64(demo_mode_id(mi))
                .role(kgpui::Role.Button)
                .aria_label(mode_labels[mi])
                .tab_index(0)
                .h(30.0)
                .px_pad(11.0)
                .flex_none()
                .rounded(r_surf)
                .bg(if act { p.hover } else { p.panel })
                .hover_bg(p.hover)
                .border_1()
                .border_color(if act { p.faint } else { p.line })
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, mode_labels[mi]).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        );
        mi += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(mode_bar)
        .child(shelf_el)
}
