//! Pixel-accurate interactive K Language VS Code Workbench (`K for Visual Studio Code` + `k lsp`).

use super::{
    icons::{box_icon, klang_mark, p_icon},
    is_dark, is_zh, tr, traffic_lights,
};
use gpui::{prelude::*, *};
use kui::primitives::{
    editor::{EditEvent, Editor, InputMode},
    pro_icons::ProIcon,
};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum BottomTab {
    Problems,
    LspOutput,
    Terminal,
}

#[derive(Clone, Copy)]
enum Tok {
    Plain,
    Kw,
    Ty,
    Num,
    Str,
    Cmt,
    Err,
}

pub(super) struct KlangIdeApp {
    pub(super) file_idx: usize,
    pub(super) selected_line: usize,
    pub(super) inlay_hints: bool,
    pub(super) inject_e0312: bool,
    pub(super) bottom_tab: BottomTab,
    pub(super) run_count: usize,
    pub(super) term_lines: Vec<SharedString>,
    pub(super) lsp_lines: Vec<SharedString>,
    term_editor: Entity<Editor>,
}

struct KLine {
    spans: &'static [(Tok, &'static str)],
    inlay: Option<&'static str>,
    lens: Option<(&'static str, bool)>,
}

struct KSourceFile {
    path: &'static str,
    folder: &'static str,
    name: &'static str,
    symbol: &'static str,
    outline: [&'static str; 4],
    lines: [KLine; 12],
    jit_cmd: &'static str,
    jit_out: &'static str,
}

const FILES: [KSourceFile; 3] = [
    KSourceFile {
        path: "bench/klang/graph_csr.k",
        folder: "bench › klang",
        name: "graph_csr.k",
        symbol: "checkfree fn bfs",
        outline: [
            "Vertex  (u32 in dist)",
            "EdgeEnd  (upto out)",
            "bfs(src, start)",
            "main()",
        ],
        lines: [
            KLine {
                spans: &[(
                    Tok::Cmt,
                    "// CSR breadth-first search · 0 runtime bounds checks",
                )],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "var "),
                    (Tok::Plain, "dist: "),
                    (Tok::Ty, "i32"),
                    (Tok::Plain, "[>..] = [];"),
                ],
                inlay: Some("  // data-stack arena"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "type "),
                    (Tok::Ty, "Vertex"),
                    (Tok::Plain, " = "),
                    (Tok::Ty, "u32 "),
                    (Tok::Kw, "in "),
                    (Tok::Plain, "dist;"),
                ],
                inlay: Some("  // 0 <= v < dist.len"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "var "),
                    (Tok::Plain, "out: "),
                    (Tok::Ty, "Vertex"),
                    (Tok::Plain, "[>..] = [];  "),
                    (Tok::Kw, "type "),
                    (Tok::Ty, "EdgeEnd"),
                    (Tok::Plain, " = "),
                    (Tok::Ty, "u32 "),
                    (Tok::Kw, "upto "),
                    (Tok::Plain, "out;"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "checkfree fn "),
                    (Tok::Plain, "bfs(src: "),
                    (Tok::Ty, "Vertex"),
                    (Tok::Plain, ", start: "),
                    (Tok::Ty, "EdgeEnd"),
                    (Tok::Plain, "[>..]&) -> "),
                    (Tok::Ty, "i64"),
                    (Tok::Plain, " {"),
                ],
                inlay: None,
                lens: Some((
                    "1 instantiation  |  checkfree verified (0 bounds checks)",
                    false,
                )),
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    "),
                    (Tok::Kw, "assert"),
                    (Tok::Plain, "(start.len > dist.len);"),
                ],
                inlay: Some("  // proves start[u + 1]"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    dist[src] = "),
                    (Tok::Num, "0"),
                    (Tok::Plain, "; q.push(src);"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    "),
                    (Tok::Kw, "for "),
                    (Tok::Plain, "k "),
                    (Tok::Kw, "in "),
                    (Tok::Plain, "start[u]..start[u "),
                    (Tok::Kw, "as "),
                    (Tok::Ty, "i64"),
                    (Tok::Plain, " + "),
                    (Tok::Num, "1"),
                    (Tok::Plain, "] {"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "        "),
                    (Tok::Kw, "let "),
                    (Tok::Plain, "w = out[k];"),
                ],
                inlay: Some(": Vertex"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "        "),
                    (Tok::Kw, "if "),
                    (Tok::Plain, "dist[w] < "),
                    (Tok::Num, "0"),
                    (Tok::Plain, " { dist[w] = d + "),
                    (Tok::Num, "1"),
                    (Tok::Plain, "; q.push(w); }"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[(Tok::Plain, "    } }")],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "fn "),
                    (Tok::Plain, "main() { print(bfs("),
                    (Tok::Num, "0"),
                    (Tok::Plain, ", start)); }"),
                ],
                inlay: None,
                lens: Some(("Run with JIT  |  Generate C", true)),
            },
        ],
        jit_cmd: "$ k run --jit bench/klang/graph_csr.k",
        jit_out: "TinyCC JIT (14 ms) -> 9,000,000 edges · BFS checksum 49810422 (54.2 ms, 1.00x C++)",
    },
    KSourceFile {
        path: "samples/02_memory.k",
        folder: "samples",
        name: "02_memory.k",
        symbol: "fn main",
        outline: [
            "Item  { id, weight }",
            "items  Item[>..]",
            "first  Item&",
            "main()",
        ],
        lines: [
            KLine {
                spans: &[(
                    Tok::Cmt,
                    "// Data-stack arena: O(1) scope-exit pointer reset, 0 malloc/free",
                )],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "struct "),
                    (Tok::Ty, "Item"),
                    (Tok::Plain, " { id: "),
                    (Tok::Ty, "i32"),
                    (Tok::Plain, ", weight: "),
                    (Tok::Ty, "f32"),
                    (Tok::Plain, " }"),
                ],
                inlay: Some("  // 8 bytes flat"),
                lens: None,
            },
            KLine {
                spans: &[(Tok::Kw, "fn "), (Tok::Plain, "main() {")],
                inlay: None,
                lens: Some(("Run with JIT  |  Generate C", true)),
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    "),
                    (Tok::Kw, "var "),
                    (Tok::Plain, "items: "),
                    (Tok::Ty, "Item"),
                    (Tok::Plain, "[>..] = [];"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    "),
                    (Tok::Kw, "let "),
                    (Tok::Plain, "first = items.push("),
                    (Tok::Ty, "Item"),
                    (Tok::Plain, " { "),
                    (Tok::Num, "1"),
                    (Tok::Plain, ", "),
                    (Tok::Num, "0.5"),
                    (Tok::Plain, " });"),
                ],
                inlay: Some(": Item&"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    "),
                    (Tok::Kw, "for "),
                    (Tok::Plain, "i "),
                    (Tok::Kw, "in "),
                    (Tok::Num, "2"),
                    (Tok::Plain, ".."),
                    (Tok::Num, "100001"),
                    (Tok::Plain, " { items.push("),
                    (Tok::Ty, "Item"),
                    (Tok::Plain, " { i, "),
                    (Tok::Num, "0.5"),
                    (Tok::Plain, " }); }"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    first.weight = "),
                    (Tok::Num, "99.5"),
                    (Tok::Plain, ";"),
                ],
                inlay: Some("  // valid across 100k pushes"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    "),
                    (Tok::Kw, "for "),
                    (Tok::Plain, "round "),
                    (Tok::Kw, "in "),
                    (Tok::Num, "3"),
                    (Tok::Plain, " {"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "        "),
                    (Tok::Kw, "var "),
                    (Tok::Plain, "scratch: "),
                    (Tok::Ty, "u8"),
                    (Tok::Plain, "[>..] = [];"),
                ],
                inlay: Some("  // O(1) sp reset at '}'"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "        scratch.push("),
                    (Tok::Num, "42"),
                    (Tok::Plain, ");"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[(Tok::Plain, "    }")],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    print(items.len, "),
                    (Tok::Str, "\" items\""),
                    (Tok::Plain, "); }"),
                ],
                inlay: None,
                lens: None,
            },
        ],
        jit_cmd: "$ k run --jit samples/02_memory.k",
        jit_out: "100000 items, first=99.5 | 3x scratch frames freed in 0 ns (0 malloc / 0 free)",
    },
    KSourceFile {
        path: "bench/klang/respond.k",
        folder: "bench › klang",
        name: "respond.k",
        symbol: "fn render",
        outline: [
            "Item  { sku, qty }",
            "Resp  { id, items }",
            "render(out, r)",
            "main()",
        ],
        lines: [
            KLine {
                spans: &[(
                    Tok::Cmt,
                    "// Wire-packed DTO: varint slices inline in 1 contiguous block",
                )],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "struct "),
                    (Tok::Ty, "Item"),
                    (Tok::Plain, " { sku: "),
                    (Tok::Ty, "u8"),
                    (Tok::Plain, "[varint], qty: "),
                    (Tok::Ty, "varint"),
                    (Tok::Plain, " }"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "struct "),
                    (Tok::Ty, "Resp"),
                    (Tok::Plain, " { id: "),
                    (Tok::Ty, "varint"),
                    (Tok::Plain, ", user: "),
                    (Tok::Ty, "u8"),
                    (Tok::Plain, "[varint], items: "),
                    (Tok::Ty, "Item"),
                    (Tok::Plain, "[varint] }"),
                ],
                inlay: Some("  // 0 heap pointers"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Kw, "fn "),
                    (Tok::Plain, "render(out: "),
                    (Tok::Ty, "u8"),
                    (Tok::Plain, "[>..]&, r: "),
                    (Tok::Ty, "Resp"),
                    (Tok::Plain, "&) {"),
                ],
                inlay: None,
                lens: Some(("2 references", false)),
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    out.append("),
                    (Tok::Str, "\"{\\\"id\\\":\""),
                    (Tok::Plain, ");"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[(Tok::Plain, "    emit_int(out, r.id);")],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    out.append("),
                    (Tok::Str, "\",\\\"user\\\":\""),
                    (Tok::Plain, ");"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[(Tok::Plain, "    emit_str(out, r.user[..]);")],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    "),
                    (Tok::Kw, "for "),
                    (Tok::Plain, "it "),
                    (Tok::Kw, "in "),
                    (Tok::Plain, "r.items { emit_item(out, it); }"),
                ],
                inlay: Some("  // sequential L1 scan"),
                lens: None,
            },
            KLine {
                spans: &[
                    (Tok::Plain, "    out.append("),
                    (Tok::Str, "\"]}\""),
                    (Tok::Plain, ");"),
                ],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[(Tok::Plain, "}")],
                inlay: None,
                lens: None,
            },
            KLine {
                spans: &[(Tok::Kw, "fn "), (Tok::Plain, "main() { run_bench(); }")],
                inlay: None,
                lens: Some(("Run with JIT  |  Generate C", true)),
            },
        ],
        jit_cmd: "$ k run --jit bench/klang/respond.k",
        jit_out: "400,000 JSON DTO responses built & freed -> 41.8 ms (2.6x faster than heap DTO)",
    },
];

impl KlangIdeApp {
    pub(super) fn new(w: &mut Window, cx: &mut Context<Self>) -> Self {
        let zh = is_zh(cx);
        let term_editor = cx.new(|cx| {
            let mut e = Editor::new("k command", InputMode::Single, w, cx);
            e.font_size = 11.0;
            e.set_placeholder(tr(
                zh,
                "输入 k run --jit 或 k check 回车执行...",
                "Type `k run --jit` or `k check` and press Enter...",
            ));
            e
        });
        cx.subscribe_in(&term_editor, w, |this, _, ev: &EditEvent, win, cx| {
            if matches!(ev, EditEvent::Submitted) {
                let cmd = this.term_editor.read(cx).value().trim().to_owned();
                if !cmd.is_empty() {
                    this.term_editor
                        .update(cx, |e, cx| e.set_value("", win, cx));
                    this.term_lines.push(format!("$ {cmd}").into());
                    if cmd.contains("check") {
                        this.term_lines.push(
                            "[ok] k check: 0 errors, 0 warnings · escape & bounds proofs verified"
                                .into(),
                        );
                    } else {
                        this.run_jit();
                    }
                    cx.notify();
                }
            }
        })
        .detach();

        Self {
            file_idx: 0,
            selected_line: 4,
            inlay_hints: true,
            inject_e0312: false,
            bottom_tab: BottomTab::Terminal,
            run_count: 1,
            term_lines: vec![
                "$ k lsp --version".into(),
                "k 0.4.2 language-server · entryFile = bench/klang/graph_csr.k".into(),
                "$ k check --diagnostics json bench/klang/graph_csr.k".into(),
                "[ok] 0 errors, 0 warnings · checkfree fn bfs verified (0 bounds checks)".into(),
            ],
            lsp_lines: vec![
                "[Info  - 10:14:02] Starting k lsp server on workspace klang...".into(),
                "[Info  - 10:14:02] Indexed 3 files in 3.8 ms".into(),
                "[Proof - graph_csr.k:5] out[k] proven in-bounds via `EdgeEnd = u32 upto out`"
                    .into(),
                "[Proof - graph_csr.k:9] 0 escaping data-stack references".into(),
            ],
            term_editor,
        }
    }

    fn run_jit(&mut self) {
        let f = &FILES[self.file_idx];
        self.run_count += 1;
        if self.inject_e0312 {
            self.bottom_tab = BottomTab::Problems;
            return;
        }
        self.bottom_tab = BottomTab::Terminal;
        self.term_lines.push(f.jit_cmd.into());
        self.term_lines.push(f.jit_out.into());
    }

    fn emit_c(&mut self) {
        let f = &FILES[self.file_idx];
        if self.inject_e0312 {
            self.bottom_tab = BottomTab::Problems;
            return;
        }
        self.bottom_tab = BottomTab::Terminal;
        self.term_lines
            .push(format!("$ k -o build/{}.c {}", f.name, f.path).into());
        self.term_lines
            .push("[ok] Emitted freestanding C99 (0 runtime malloc symbols)".into());
    }

    fn tok_color(tok: Tok, dark: bool) -> Rgba {
        match (tok, dark) {
            (Tok::Plain, true) => rgb(0xd4d4d4),
            (Tok::Plain, false) => rgb(0x1f2328),
            (Tok::Kw, true) => rgb(0x569cd6),
            (Tok::Kw, false) => rgb(0x0000ff),
            (Tok::Ty, true) => rgb(0x4ec9b0),
            (Tok::Ty, false) => rgb(0x267f99),
            (Tok::Num, true) => rgb(0xb5cea8),
            (Tok::Num, false) => rgb(0x098658),
            (Tok::Str, true) => rgb(0xce9178),
            (Tok::Str, false) => rgb(0xa31515),
            (Tok::Cmt, true) => rgb(0x6a9955),
            (Tok::Cmt, false) => rgb(0x008000),
            (Tok::Err, _) => rgb(0xf87171),
        }
    }

    fn render_explorer(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        // Exact VS Code `Default Dark Modern` (`#181818` ActivityBar & SideBar, `#2b2b2b` border, `#0078d4` accent)
        let bar_bg = if dark { rgb(0x181818) } else { rgb(0xf8f8f8) };
        let border_c = if dark { rgb(0x2b2b2b) } else { rgb(0xe5e5e5) };
        let sel_bg = if dark { rgb(0x37373d) } else { rgb(0xe4e6f1) };
        let hover_bg = if dark { rgb(0x2a2d2e) } else { rgb(0xededf0) };
        let ink = if dark { rgb(0xcccccc) } else { rgb(0x3b3b3b) };
        let bright = if dark { rgb(0xffffff) } else { rgb(0x111111) };
        let muted = if dark { rgb(0x858585) } else { rgb(0x71717a) };

        let mut file_rows = div().flex().flex_col().gap(px(1.));
        for (idx, f) in FILES.iter().enumerate() {
            let active = self.file_idx == idx;
            file_rows = file_rows.child(
                div()
                    .id(("kl-exp-file", idx))
                    .cursor_pointer()
                    .h(px(24.))
                    .px(px(14.))
                    .bg(if active { sel_bg } else { rgba(0x00000000) })
                    .hover(move |s| if active { s } else { s.bg(hover_bg) })
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .text_size(px(11.5))
                    .text_color(if active { bright } else { ink })
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.file_idx = idx;
                        v.selected_line = 2;
                        cx.notify();
                    }))
                    // Verbatim `klang/vscode/fileicons/klang-dark-icon.svg`!
                    .child(klang_mark(
                        13.,
                        if dark { rgb(0xe5e5e5) } else { rgb(0x1f1f1f) },
                    ))
                    .child(
                        div()
                            .font_family("Fira Code")
                            .text_size(px(11.))
                            .child(f.name),
                    ),
            );
        }

        let cur = &FILES[self.file_idx];
        let mut outline_rows = div().flex().flex_col().gap(px(1.));
        for (o_idx, sym) in cur.outline.iter().enumerate() {
            let is_fn = sym.contains('(') && !sym.contains("u32") && !sym.contains("upto");
            outline_rows = outline_rows.child(
                div()
                    .id(("kl-outline-sym", o_idx))
                    .cursor_pointer()
                    .h(px(22.))
                    .px(px(12.))
                    .overflow_hidden()
                    .hover(move |s| s.bg(hover_bg))
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .font_family("Fira Code")
                    .text_size(px(10.))
                    .text_color(ink)
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.selected_line = (o_idx * 3 + 2).min(11);
                        cx.notify();
                    }))
                    .child(p_icon(
                        if is_fn { ProIcon::Code } else { ProIcon::Grid },
                        11.5,
                        if is_fn { rgb(0xb180d7) } else { rgb(0x4ec9b0) },
                    ))
                    .child(*sym),
            );
        }

        div()
            .flex()
            .h_full()
            // 42px VS Code Activity Bar with vector icons (`Copy`, `Search`, `GitBranch`, `Play`, `Extensions`, `Settings`)
            .child(
                div()
                    .w(px(42.))
                    .flex_none()
                    .h_full()
                    .bg(bar_bg)
                    .border_r_1()
                    .border_color(border_c)
                    .py(px(8.))
                    .flex()
                    .flex_col()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .w_full()
                            .flex()
                            .flex_col()
                            .items_center()
                            .gap(px(12.))
                            .child(
                                div()
                                    .w_full()
                                    .h(px(32.))
                                    .border_l_2()
                                    .border_color(rgb(0x0078d4))
                                    .flex()
                                    .items_center()
                                    .justify_center()
                                    .child(p_icon(ProIcon::Copy, 17., bright)),
                            )
                            .child(p_icon(ProIcon::Search, 17., muted))
                            .child(p_icon(ProIcon::GitBranch, 17., muted))
                            .child(
                                div()
                                    .id("kl-act-run")
                                    .cursor_pointer()
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.run_jit();
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::Play, 17., muted)),
                            )
                            .child(box_icon(17., muted)),
                    )
                    .child(p_icon(ProIcon::Settings, 17., muted)),
            )
            // 184px VS Code Primary Side Bar (`EXPLORER` + `OUTLINE`)
            .child(
                div()
                    .w(px(184.))
                    .flex_none()
                    .h_full()
                    .bg(bar_bg)
                    .border_r_1()
                    .border_color(border_c)
                    .py(px(8.))
                    .flex()
                    .flex_col()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap(px(4.))
                            .child(
                                div()
                                    .px(px(12.))
                                    .pb(px(2.))
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(10.))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(muted)
                                    .child(tr(zh, "资源管理器", "EXPLORER"))
                                    .child(p_icon(ProIcon::MoreHorizontal, 13., muted)),
                            )
                            .child(
                                div()
                                    .px(px(8.))
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .text_size(px(10.5))
                                    .font_weight(FontWeight::BOLD)
                                    .text_color(ink)
                                    .child(p_icon(ProIcon::ChevronDown, 11., muted))
                                    .child("KLANG"),
                            )
                            .child(file_rows)
                            .child(div().my(px(4.)).h(px(1.)).bg(border_c))
                            .child(
                                div()
                                    .px(px(8.))
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .text_size(px(10.5))
                                    .font_weight(FontWeight::BOLD)
                                    .text_color(ink)
                                    .child(p_icon(ProIcon::ChevronDown, 11., muted))
                                    .child(tr(zh, "大纲 · OUTLINE", "OUTLINE")),
                            )
                            .child(outline_rows),
                    )
                    .child(
                        div()
                            .mx(px(8.))
                            .px(px(8.))
                            .py(px(5.))
                            .rounded(px(5.))
                            .border_1()
                            .border_color(border_c)
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .font_family("Fira Code")
                            .text_size(px(9.5))
                            .text_color(muted)
                            .child(div().size(px(6.)).rounded_full().bg(rgb(0x22c55e)))
                            .child("klang-language.vsix"),
                    ),
            )
    }

    fn render_editor_and_panel(
        &self,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let ed_bg = if dark { rgb(0x1f1f1f) } else { rgb(0xffffff) };
        let strip_bg = if dark { rgb(0x181818) } else { rgb(0xf8f8f8) };
        let border_c = if dark { rgb(0x2b2b2b) } else { rgb(0xe5e5e5) };
        let sel_line_bg = if dark { rgb(0x282828) } else { rgb(0xf3f6fc) };
        let inlay_bg = if dark { rgb(0x2d2d30) } else { rgb(0xeef2f6) };
        let ink = if dark { rgb(0xcccccc) } else { rgb(0x3b3b3b) };
        let bright = if dark { rgb(0xffffff) } else { rgb(0x111111) };
        let muted = if dark { rgb(0x858585) } else { rgb(0x71717a) };

        let cur = &FILES[self.file_idx];

        // VS Code Editor Tabs (`#181818` inactive, `#1f1f1f` active with `#0078d4` 1px top accent)
        let mut tabs = div().flex().items_center();
        for (idx, f) in FILES.iter().enumerate() {
            let active = self.file_idx == idx;
            tabs = tabs.child(
                div()
                    .id(("kl-ed-tab", idx))
                    .cursor_pointer()
                    .h(px(33.))
                    .px(px(12.))
                    .bg(if active { ed_bg } else { strip_bg })
                    .border_r_1()
                    .border_color(border_c)
                    .border_t_2()
                    .border_color(if active {
                        rgb(0x0078d4)
                    } else {
                        rgba(0x00000000)
                    })
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .font_family("Fira Code")
                    .text_size(px(11.))
                    .text_color(if active { bright } else { muted })
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.file_idx = idx;
                        cx.notify();
                    }))
                    .child(klang_mark(12.5, if active { bright } else { muted }))
                    .child(f.name),
            );
        }

        // Editor lines with inline `k lsp` CodeLenses (`vscode/README.md` line 28) & Inlay Hints!
        let mut code_rows = div()
            .flex_1()
            .min_h_0()
            .id("kl-code-scroll")
            .overflow_y_scroll()
            .py(px(4.))
            .flex()
            .flex_col();

        for (ln_idx, line) in cur.lines.iter().enumerate() {
            // Optional `k lsp` CodeLens above declaration (`1 instantiation` or `▶ Run | Generate C`)
            if let Some((lens_txt, is_run)) = line.lens {
                code_rows = code_rows.child(
                    div()
                        .id(("kl-inline-lens", ln_idx))
                        .cursor_pointer()
                        .pl(px(46.))
                        .pt(px(2.))
                        .font_family("Fira Code")
                        .text_size(px(9.5))
                        .text_color(if dark { rgb(0x9ca3af) } else { rgb(0x64748b) })
                        .on_click(cx.listener(move |v, _, _, cx| {
                            if is_run {
                                v.run_jit();
                            } else {
                                v.bottom_tab = BottomTab::LspOutput;
                            }
                            cx.notify();
                        }))
                        .child(lens_txt),
                );
            }

            let selected = self.selected_line == ln_idx;
            let is_err_line = self.inject_e0312 && ln_idx == 8;
            let row_bg = if is_err_line {
                rgba(0xf43f5e26)
            } else if selected {
                sel_line_bg
            } else {
                rgba(0x00000000)
            };

            let mut span_row = div().flex().items_center();
            if is_err_line {
                span_row = span_row.child(div().text_color(Self::tok_color(Tok::Err, dark)).child(
                    "        return &scratch[0];  // ~~~~ error[E0312]: escapes data-stack frame",
                ));
            } else {
                for (tok, txt) in line.spans {
                    span_row =
                        span_row.child(div().text_color(Self::tok_color(*tok, dark)).child(*txt));
                }
                if self.inlay_hints
                    && let Some(hint) = line.inlay
                {
                    span_row = span_row.child(
                        div()
                            .ml(px(6.))
                            .px(px(4.))
                            .rounded(px(3.))
                            .bg(inlay_bg)
                            .text_size(px(9.5))
                            .text_color(muted)
                            .child(hint),
                    );
                }
            }

            code_rows = code_rows.child(
                div()
                    .id(("kl-code-ln", ln_idx))
                    .cursor_pointer()
                    .px(px(12.))
                    .py(px(1.5))
                    .bg(row_bg)
                    .flex()
                    .items_center()
                    .gap(px(12.))
                    .font_family("Fira Code")
                    .text_size(px(11.))
                    .line_height(px(16.5))
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.selected_line = ln_idx;
                        cx.notify();
                    }))
                    .child(
                        div()
                            .w(px(22.))
                            .flex_none()
                            .text_color(muted)
                            .child(format!("{:>2}", ln_idx + 1)),
                    )
                    .child(span_row),
            );
        }

        // Bottom Panel (`PROBLEMS` | `OUTPUT` | `TERMINAL`)
        let p_tab = |id: &'static str, tab: BottomTab, label: SharedString| {
            let active = self.bottom_tab == tab;
            div()
                .id(id)
                .cursor_pointer()
                .h(px(28.))
                .px(px(4.))
                .border_b_1()
                .border_color(if active {
                    rgb(0x0078d4)
                } else {
                    rgba(0x00000000)
                })
                .flex()
                .items_center()
                .text_size(px(10.5))
                .text_color(if active { bright } else { muted })
                .on_click(cx.listener(move |v, _, _, cx| {
                    v.bottom_tab = tab;
                    cx.notify();
                }))
                .child(label)
        };

        let prob_label: SharedString = if self.inject_e0312 {
            tr(zh, "问题 1", "PROBLEMS 1").into()
        } else {
            tr(zh, "问题 0", "PROBLEMS 0").into()
        };

        let panel_body: AnyElement = match self.bottom_tab {
            BottomTab::Problems => {
                if self.inject_e0312 {
                    div()
                        .flex()
                        .flex_col()
                        .gap(px(6.))
                        .font_family("Fira Code")
                        .text_size(px(10.5))
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(6.))
                                .text_color(rgb(0xf87171))
                                .child(p_icon(ProIcon::AlertTriangle, 12.5, rgb(0xf87171)))
                                .child(format!(
                                    "{}:9:16  error[E0312]: reference into local data-stack frame `scratch` cannot escape",
                                    cur.path
                                )),
                        )
                        .child(
                            div()
                                .pl(px(18.))
                                .flex()
                                .items_center()
                                .gap(px(10.))
                                .child(
                                    div()
                                        .text_color(muted)
                                        .child("related: `scratch` resets data-stack pointer in O(1) at scope exit"),
                                )
                                .child(
                                    div()
                                        .id("kl-quickfix-e0312")
                                        .debug_selector(|| "kl-quickfix-e0312".into())
                                        .cursor_pointer()
                                        .px(px(7.))
                                        .py(px(2.))
                                        .rounded(px(4.))
                                        .bg(rgb(0x0078d4))
                                        .text_color(rgb(0xffffff))
                                        .font_weight(FontWeight::SEMIBOLD)
                                        .on_click(cx.listener(|v, _, _, cx| {
                                            v.inject_e0312 = false;
                                            cx.notify();
                                        }))
                                        .font_family(if zh {
                                            "KUI Story Sans"
                                        } else {
                                            "KUI Preview Latin"
                                        })
                                        .child(tr(zh, "快速修复 Quick Fix", "Quick Fix E0312")),
                                ),
                        )
                        .into_any_element()
                } else {
                    div()
                        .flex()
                        .items_center()
                        .gap(px(6.))
                        .text_size(px(11.))
                        .text_color(rgb(0x34d399))
                        .child(p_icon(ProIcon::Check, 13., rgb(0x34d399)))
                        .child(tr(
                            zh,
                            "工作区未检测到问题：k lsp 已验证 0 个越出引用与 checkfree 无越界访问。",
                            "No problems have been detected in the workspace (0 escaping refs, 0 bounds checks).",
                        ))
                        .into_any_element()
                }
            }
            BottomTab::LspOutput => {
                let mut col = div()
                    .flex()
                    .flex_col()
                    .gap(px(3.))
                    .font_family("Fira Code")
                    .text_size(px(10.));
                for l in &self.lsp_lines {
                    col = col.child(div().text_color(ink).child(l.clone()));
                }
                col.into_any_element()
            }
            BottomTab::Terminal => {
                let mut col = div()
                    .flex()
                    .flex_col()
                    .gap(px(3.))
                    .font_family("Fira Code")
                    .text_size(px(10.));
                let start = self.term_lines.len().saturating_sub(4);
                for l in &self.term_lines[start..] {
                    let c = if l.starts_with('$') {
                        rgb(0x60a5fa)
                    } else if l.starts_with("[ok]") || l.contains("1.00x") || l.contains("0 malloc")
                    {
                        rgb(0x34d399)
                    } else {
                        ink
                    };
                    col = col.child(div().text_color(c).child(l.clone()));
                }
                // Live typable terminal prompt (`$ ` + `Editor`)!
                col = col.child(
                    div()
                        .id("kl-term-input-row")
                        .pt(px(2.))
                        .flex()
                        .items_center()
                        .gap(px(6.))
                        .cursor(CursorStyle::IBeam)
                        .on_click(cx.listener(|v, _, win, cx| {
                            v.term_editor.update(cx, |e, cx| e.focus(win, cx));
                        }))
                        .child(div().text_color(rgb(0x34d399)).child("$"))
                        .child(
                            div()
                                .flex_1()
                                .min_w_0()
                                .h(px(18.))
                                .text_color(bright)
                                .child(self.term_editor.clone()),
                        ),
                );
                col.into_any_element()
            }
        };

        div()
            .flex_1()
            .min_w_0()
            .h_full()
            .bg(ed_bg)
            .flex()
            .flex_col()
            // 1. Editor Tabs + VS Code Play / Actions toolbar (`vscode/README.md` line 61: "The editor's play button...")
            .child(
                div()
                    .h(px(33.))
                    .pr(px(8.))
                    .bg(strip_bg)
                    .border_b_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(tabs)
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(
                                div()
                                    .id("kl-lens-jit")
                                    .debug_selector(|| "kl-lens-jit".into())
                                    .cursor_pointer()
                                    .h(px(22.))
                                    .px(px(7.))
                                    .rounded(px(4.))
                                    .bg(if dark { rgb(0x26262a) } else { rgb(0xe8eef5) })
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .font_family("Fira Code")
                                    .text_size(px(10.))
                                    .text_color(rgb(0x34d399))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.run_jit();
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::Play, 11.5, rgb(0x34d399)))
                                    .child("Run JIT"),
                            )
                            .child(
                                div()
                                    .id("kl-lens-wasi")
                                    .cursor_pointer()
                                    .h(px(22.))
                                    .px(px(7.))
                                    .rounded(px(4.))
                                    .border_1()
                                    .border_color(border_c)
                                    .flex()
                                    .items_center()
                                    .font_family("Fira Code")
                                    .text_size(px(10.))
                                    .text_color(ink)
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.emit_c();
                                        cx.notify();
                                    }))
                                    .child("Emit C99"),
                            )
                            .child(
                                div()
                                    .id("kl-lens-e0312")
                                    .debug_selector(|| "kl-lens-e0312".into())
                                    .cursor_pointer()
                                    .h(px(22.))
                                    .px(px(7.))
                                    .rounded(px(4.))
                                    .bg(if self.inject_e0312 {
                                        rgba(0x22c55e28)
                                    } else {
                                        rgba(0xf43f5e24)
                                    })
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .text_size(px(10.5))
                                    .text_color(if self.inject_e0312 {
                                        rgb(0x4ade80)
                                    } else {
                                        rgb(0xfb7185)
                                    })
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.inject_e0312 = !v.inject_e0312;
                                        v.bottom_tab = BottomTab::Problems;
                                        cx.notify();
                                    }))
                                    .child(p_icon(
                                        if self.inject_e0312 {
                                            ProIcon::Check
                                        } else {
                                            ProIcon::AlertTriangle
                                        },
                                        11.,
                                        if self.inject_e0312 {
                                            rgb(0x4ade80)
                                        } else {
                                            rgb(0xfb7185)
                                        },
                                    ))
                                    .child(if self.inject_e0312 {
                                        tr(zh, "修复 E0312", "Fix E0312")
                                    } else {
                                        tr(zh, "测试 E0312", "Test E0312")
                                    }),
                            ),
                    ),
            )
            // 2. VS Code Breadcrumb Bar (`bench › klang › K graph_csr.k › checkfree fn bfs` + Inlay toggle)
            .child(
                div()
                    .h(px(22.))
                    .px(px(12.))
                    .bg(ed_bg)
                    .border_b_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .font_family("Fira Code")
                    .text_size(px(10.))
                    .text_color(muted)
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(5.))
                            .child(cur.folder)
                            .child("›")
                            .child(klang_mark(10.5, ink))
                            .child(div().text_color(ink).child(cur.name))
                            .child("›")
                            .child(cur.symbol),
                    )
                    .child(
                        div()
                            .id("kl-lens-hints")
                            .cursor_pointer()
                            .text_color(if self.inlay_hints {
                                rgb(0x4ec9b0)
                            } else {
                                muted
                            })
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.inlay_hints = !v.inlay_hints;
                                cx.notify();
                            }))
                            .child(if self.inlay_hints {
                                "Inlay Hints: ON"
                            } else {
                                "Inlay Hints: OFF"
                            }),
                    ),
            )
            // 3. Code buffer
            .child(code_rows)
            // 4. VS Code Bottom Panel
            .child(
                div()
                    .h(px(138.))
                    .flex_none()
                    .bg(strip_bg)
                    .border_t_1()
                    .border_color(border_c)
                    .flex()
                    .flex_col()
                    .child(
                        div()
                            .px(px(12.))
                            .border_b_1()
                            .border_color(border_c)
                            .flex()
                            .items_center()
                            .gap(px(14.))
                            .child(p_tab("kl-ptab-prob", BottomTab::Problems, prob_label))
                            .child(p_tab(
                                "kl-ptab-lsp",
                                BottomTab::LspOutput,
                                "OUTPUT · K".into(),
                            ))
                            .child(p_tab(
                                "kl-ptab-term",
                                BottomTab::Terminal,
                                tr(zh, "终端 TERMINAL", "TERMINAL").into(),
                            )),
                    )
                    .child(
                        div()
                            .flex_1()
                            .min_h_0()
                            .id("kl-panel-scroll")
                            .overflow_y_scroll()
                            .px(px(12.))
                            .py(px(7.))
                            .child(panel_body),
                    ),
            )
    }
}

impl Render for KlangIdeApp {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = is_zh(cx);
        let dark = is_dark(cx);
        let chrome_bg = if dark { rgb(0x181818) } else { rgb(0xf8f8f8) };
        let search_bg = if dark { rgb(0x242424) } else { rgb(0xededf0) };
        let border_c = if dark { rgb(0x2b2b2b) } else { rgb(0xe5e5e5) };
        let ink = if dark { rgb(0xcccccc) } else { rgb(0x3b3b3b) };
        let muted = if dark { rgb(0x858585) } else { rgb(0x71717a) };

        let cur = &FILES[self.file_idx];

        div()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            // Exact VS Code Modern Titlebar (`traffic_lights` + centered command center search bar)
            .child(
                div()
                    .h(px(30.))
                    .px(px(12.))
                    .bg(chrome_bg)
                    .border_b_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .child(traffic_lights())
                            .child(p_icon(ProIcon::ArrowLeft, 12.5, muted))
                            .child(p_icon(ProIcon::ArrowRight, 12.5, muted)),
                    )
                    .child(
                        div()
                            .w(px(280.))
                            .h(px(20.))
                            .rounded(px(5.))
                            .bg(search_bg)
                            .border_1()
                            .border_color(border_c)
                            .flex()
                            .items_center()
                            .justify_center()
                            .gap(px(6.))
                            .font_family("Fira Code")
                            .text_size(px(10.5))
                            .text_color(ink)
                            .child(p_icon(ProIcon::Search, 11.5, muted))
                            .child(format!("klang — {}", cur.name)),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(p_icon(ProIcon::SidebarLeft, 13., muted))
                            .child(p_icon(ProIcon::SidebarRight, 13., muted)),
                    ),
            )
            // Main Workbench
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .child(self.render_explorer(zh, dark, cx))
                    .child(self.render_editor_and_panel(zh, dark, cx)),
            )
            // Exact VS Code Modern Status Bar (`vscode/README.md` lines 50–57: `✓ K` / `K: 1 errors` + `▶ Run`)
            .child(
                div()
                    .h(px(22.))
                    .pr(px(10.))
                    .bg(if self.inject_e0312 {
                        rgb(0x991b1b)
                    } else {
                        chrome_bg
                    })
                    .border_t_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .font_family("Fira Code")
                    .text_size(px(10.))
                    .text_color(if self.inject_e0312 {
                        rgb(0xffffff)
                    } else {
                        ink
                    })
                    .child(
                        div()
                            .h_full()
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .child(
                                div()
                                    .h_full()
                                    .px(px(8.))
                                    .bg(rgb(0x0078d4))
                                    .flex()
                                    .items_center()
                                    .text_color(rgb(0xffffff))
                                    .child("><"),
                            )
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .child(p_icon(
                                        ProIcon::GitBranch,
                                        11.,
                                        if self.inject_e0312 {
                                            rgb(0xffffff)
                                        } else {
                                            ink
                                        },
                                    ))
                                    .child("main*"),
                            )
                            .child(
                                div()
                                    .id("kl-status-check")
                                    .cursor_pointer()
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.bottom_tab = BottomTab::Problems;
                                        cx.notify();
                                    }))
                                    .child(p_icon(
                                        if self.inject_e0312 {
                                            ProIcon::Close
                                        } else {
                                            ProIcon::Check
                                        },
                                        11.,
                                        if self.inject_e0312 {
                                            rgb(0xffffff)
                                        } else {
                                            rgb(0x34d399)
                                        },
                                    ))
                                    .child(if self.inject_e0312 { "K: 1 error" } else { "K" }),
                            )
                            .child(
                                div()
                                    .id("kl-status-run")
                                    .cursor_pointer()
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.run_jit();
                                        cx.notify();
                                    }))
                                    .child(p_icon(
                                        ProIcon::Play,
                                        10.5,
                                        if self.inject_e0312 {
                                            rgb(0xffffff)
                                        } else {
                                            ink
                                        },
                                    ))
                                    .child(format!("Run (#{})", self.run_count)),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(12.))
                            .child(format!("Ln {}, Col 1", self.selected_line + 1))
                            .child("Spaces: 4")
                            .child("UTF-8")
                            .child("K"),
                    ),
            )
    }
}
