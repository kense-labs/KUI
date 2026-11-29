//! Pixel-accurate interactive K Language VS Code Workbench (`K for Visual Studio Code` + `k lsp`).

use super::{
    icons::{box_icon, klang_mark, p_icon},
    is_dark, is_zh,
    motion::{
        MenuCorner, StreamClock, Tactile, ToastNotice, live_spinner, menu_option_row, pane_sash,
        pro_fold, pro_mark_selected, pro_pill_indicator, pro_selection_sensor, pro_spring_f32,
        pro_underline_indicator, pro_view_transition, pro_view_transition_fill,
        render_toast_notice, showcase_menu,
    },
    tr, traffic_lights,
};
use gpui::{prelude::*, *};
use kui::{
    components::pro_chrome::pro_mix_color,
    primitives::{
        editor::{EditEvent, Editor, InputMode},
        pro_icons::ProIcon,
    },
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

#[derive(Clone)]
struct ExecViewState {
    thinking: bool,
    streaming: bool,
    prefix: SharedString,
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
    sidebar_open: bool,
    activity_idx: usize,
    files_open: bool,
    outline_open: bool,
    palette_open: bool,
    exec_stream: StreamClock,
    exec_stage_label: SharedString,
    toast: Option<ToastNotice>,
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
    outline_lines: [usize; 4],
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
        outline_lines: [2, 3, 4, 11],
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
                lens: Some(("▶ Run with JIT  |  Generate C", true)),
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
        outline_lines: [1, 3, 4, 2],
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
                lens: Some(("▶ Run with JIT  |  Generate C", true)),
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
        outline_lines: [1, 2, 3, 11],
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
                lens: Some(("▶ Run with JIT  |  Generate C", true)),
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
                        let zh = is_zh(cx);
                        this.bottom_tab = BottomTab::Terminal;
                        this.term_lines.push(
                            "[ok] k check: 0 errors, 0 warnings · escape & bounds proofs verified"
                                .into(),
                        );
                        this.exec_stage_label = tr(
                            zh,
                            "k lsp 正在验证逃逸与边界证明…",
                            "Verifying escape & bounds proofs…",
                        )
                        .into();
                        this.exec_stream = StreamClock::start(0.22, 110., cx);
                        this.toast = Some(ToastNotice::show(
                            tr(
                                zh,
                                "k check 验证通过 · 0 越界检查",
                                "k check passed · 0 bounds checks",
                            ),
                            false,
                            cx,
                        ));
                    } else if cmd.contains("emit") || cmd.contains("-o") || cmd.contains("wasi") {
                        this.emit_c(cx);
                    } else {
                        this.run_jit(cx);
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
            sidebar_open: true,
            activity_idx: 0,
            files_open: true,
            outline_open: true,
            palette_open: false,
            exec_stream: StreamClock::finished(),
            exec_stage_label: "Compiling & running via TinyCC JIT…".into(),
            toast: None,
            term_editor,
        }
    }

    fn run_jit(&mut self, cx: &mut Context<Self>) {
        let zh = is_zh(cx);
        let f = &FILES[self.file_idx];
        self.run_count += 1;
        if self.inject_e0312 {
            self.bottom_tab = BottomTab::Problems;
            self.toast = Some(ToastNotice::show(
                tr(
                    zh,
                    "编译中止：请先修复 E0312 生命周期逃逸",
                    "JIT aborted: resolve E0312 escaping reference first",
                ),
                true,
                cx,
            ));
            return;
        }
        self.bottom_tab = BottomTab::Terminal;
        self.term_lines.push(f.jit_cmd.into());
        self.term_lines.push(f.jit_out.into());
        self.exec_stage_label = tr(
            zh,
            "正在通过 TinyCC JIT 编译运行…",
            "Compiling & running via TinyCC JIT…",
        )
        .into();
        self.exec_stream = StreamClock::start(0.22, 110., cx);
        self.toast = Some(ToastNotice::show(
            tr(
                zh,
                "TinyCC JIT 执行完成 · 0 越界检查",
                "TinyCC JIT finished · 0 bounds checks",
            ),
            false,
            cx,
        ));
    }

    fn emit_c(&mut self, cx: &mut Context<Self>) {
        let zh = is_zh(cx);
        let f = &FILES[self.file_idx];
        if self.inject_e0312 {
            self.bottom_tab = BottomTab::Problems;
            self.toast = Some(ToastNotice::show(
                tr(
                    zh,
                    "导出中止：存在 E0312 作用域逃逸错误",
                    "Emit aborted: E0312 scope escape detected",
                ),
                true,
                cx,
            ));
            return;
        }
        self.bottom_tab = BottomTab::Terminal;
        self.term_lines
            .push(format!("$ k -o build/{}.c --target c99,wasi {}", f.name, f.path).into());
        self.term_lines
            .push("[ok] Emitted freestanding C99 + WASI (0 runtime malloc symbols)".into());
        self.exec_stage_label = tr(
            zh,
            "正在导出独立 C99 / WASI 目标码…",
            "Emitting freestanding C99 / WASI…",
        )
        .into();
        self.exec_stream = StreamClock::start(0.22, 110., cx);
        self.toast = Some(ToastNotice::show(
            tr(
                zh,
                "已导出独立 C99 / WASI · 0 malloc 符号",
                "Emitted freestanding C99 / WASI · 0 malloc symbols",
            ),
            false,
            cx,
        ));
    }

    fn apply_quick_fix(&mut self, cx: &mut Context<Self>) {
        let zh = is_zh(cx);
        self.inject_e0312 = false;
        self.lsp_lines.push(
            format!(
                "[QuickFix - {}:9] Hoisted buffer to caller frame · 0 escaping refs",
                FILES[self.file_idx].name
            )
            .into(),
        );
        self.toast = Some(ToastNotice::show(
            tr(
                zh,
                "已修复 E0312 生命周期逃逸 · k check 通过",
                "Resolved E0312 lifetime escape · k check passed",
            ),
            false,
            cx,
        ));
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

    fn render_titlebar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let chrome_bg: Hsla = if dark {
            rgb(0x181818).into()
        } else {
            rgb(0xf8f8f8).into()
        };
        let search_bg: Hsla = if dark {
            rgb(0x242424).into()
        } else {
            rgb(0xededf0).into()
        };
        let hover_bg: Hsla = if dark {
            rgb(0x2a2d2e).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x2b2b2b).into()
        } else {
            rgb(0xe5e5e5).into()
        };
        let ink: Hsla = if dark {
            rgb(0xcccccc).into()
        } else {
            rgb(0x3b3b3b).into()
        };
        let muted: Hsla = if dark {
            rgb(0x858585).into()
        } else {
            rgb(0x71717a).into()
        };
        let cur = &FILES[self.file_idx];

        let mut quick_rows: Vec<AnyElement> = FILES
            .iter()
            .enumerate()
            .map(|(idx, f)| {
                menu_option_row(
                    ("kl-qopen-file", idx),
                    Some(klang_mark(
                        12.5,
                        if dark { rgb(0xe5e5e5) } else { rgb(0x1f1f1f) },
                    )),
                    format!("{}  ·  {}", f.name, f.folder),
                    self.file_idx == idx,
                    dark,
                    cx,
                    move |v, _, cx| {
                        v.file_idx = idx;
                        v.selected_line = FILES[idx].outline_lines[2];
                        v.palette_open = false;
                        cx.notify();
                    },
                )
            })
            .collect();
        quick_rows.push(menu_option_row(
            "kl-qopen-jit",
            Some(p_icon(ProIcon::Play, 12.5, rgb(0x34d399))),
            tr(zh, "K: 运行 TinyCC JIT", "K: Run with TinyCC JIT"),
            false,
            dark,
            cx,
            |v, _, cx| {
                v.palette_open = false;
                v.run_jit(cx);
                cx.notify();
            },
        ));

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
                    .gap(px(6.))
                    .child(div().mr(px(4.)).child(traffic_lights()))
                    .child(
                        Tactile::ghost("kl-nav-prev", hover_bg, hover_bg, dark)
                            .size(px(20.))
                            .radius(4.)
                            .justify_center()
                            .tip(tr(zh, "上一个源文件", "Previous File"))
                            .on_press(cx, |v, _, cx| {
                                v.file_idx = (v.file_idx + FILES.len() - 1) % FILES.len();
                                v.selected_line = FILES[v.file_idx].outline_lines[2];
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::ArrowLeft, 12., muted)),
                    )
                    .child(
                        Tactile::ghost("kl-nav-next", hover_bg, hover_bg, dark)
                            .size(px(20.))
                            .radius(4.)
                            .justify_center()
                            .tip(tr(zh, "下一个源文件", "Next File"))
                            .on_press(cx, |v, _, cx| {
                                v.file_idx = (v.file_idx + 1) % FILES.len();
                                v.selected_line = FILES[v.file_idx].outline_lines[2];
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::ArrowRight, 12., muted)),
                    ),
            )
            .child(
                div()
                    .relative()
                    .child(
                        Tactile::outlined_card(
                            "kl-cmd-center",
                            search_bg,
                            hover_bg,
                            border_c,
                            rgb(0x0078d4).into(),
                            dark,
                        )
                        .w(px(280.))
                        .h(px(20.))
                        .radius(5.)
                        .elevated(false)
                        .justify_center()
                        .gap(px(6.))
                        .font_family("Fira Code")
                        .text_size(px(10.5))
                        .text_color(ink)
                        .tip(tr(
                            zh,
                            "快速打开文件与命令 (⌘P)",
                            "Quick Open & Commands (⌘P)",
                        ))
                        .on_press(cx, |v, _, cx| {
                            v.palette_open = !v.palette_open;
                            cx.notify();
                        })
                        .child(p_icon(ProIcon::Search, 11.5, muted))
                        .child(format!("klang — {}", cur.name)),
                    )
                    .child(showcase_menu(
                        "kl-cmd-menu",
                        self.palette_open,
                        MenuCorner::BelowStart,
                        280.,
                        dark,
                        quick_rows,
                        cx,
                        |v, _, cx| {
                            v.palette_open = false;
                            cx.notify();
                        },
                    )),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(4.))
                    .child(
                        Tactile::ghost("kl-toggle-sb", hover_bg, hover_bg, dark)
                            .size(px(22.))
                            .radius(4.)
                            .justify_center()
                            .tip(tr(zh, "切换主侧边栏 (⌘B)", "Toggle Primary Side Bar (⌘B)"))
                            .on_press(cx, |v, _, cx| {
                                v.sidebar_open = !v.sidebar_open;
                                cx.notify();
                            })
                            .child(p_icon(
                                ProIcon::SidebarLeft,
                                13.,
                                if self.sidebar_open { ink } else { muted },
                            )),
                    )
                    .child(
                        Tactile::ghost("kl-cycle-panel", hover_bg, hover_bg, dark)
                            .size(px(22.))
                            .radius(4.)
                            .justify_center()
                            .tip(tr(zh, "切换底部面板视图 (⌘J)", "Cycle Bottom Panel (⌘J)"))
                            .on_press(cx, |v, _, cx| {
                                v.bottom_tab = match v.bottom_tab {
                                    BottomTab::Problems => BottomTab::LspOutput,
                                    BottomTab::LspOutput => BottomTab::Terminal,
                                    BottomTab::Terminal => BottomTab::Problems,
                                };
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::SidebarRight, 13., muted)),
                    ),
            )
    }

    fn render_sidebar_content(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> AnyElement {
        let border_c: Hsla = if dark {
            rgb(0x2b2b2b).into()
        } else {
            rgb(0xe5e5e5).into()
        };
        let sel_bg: Hsla = if dark {
            rgb(0x37373d).into()
        } else {
            rgb(0xe4e6f1).into()
        };
        let hover_bg: Hsla = if dark {
            rgb(0x2a2d2e).into()
        } else {
            rgb(0xededf0).into()
        };
        let ink: Hsla = if dark {
            rgb(0xcccccc).into()
        } else {
            rgb(0x3b3b3b).into()
        };
        let bright: Hsla = if dark {
            rgb(0xffffff).into()
        } else {
            rgb(0x111111).into()
        };
        let muted: Hsla = if dark {
            rgb(0x858585).into()
        } else {
            rgb(0x71717a).into()
        };

        if self.activity_idx == 1 {
            let hits: [(usize, usize, &'static str, &'static str); 3] = [
                (0, 4, "graph_csr.k:5", "checkfree fn bfs(src: Vertex, ...)"),
                (1, 8, "02_memory.k:9", "var scratch: u8[>..] = [];"),
                (2, 2, "respond.k:3", "struct Resp { id: varint, ... }"),
            ];
            let mut list = div().px(px(6.)).flex().flex_col().gap(px(3.));
            for (h_idx, (f_i, ln_i, loc, snippet)) in hits.into_iter().enumerate() {
                list = list.child(
                    Tactile::ghost(("kl-search-hit", h_idx), hover_bg, sel_bg, dark)
                        .w_full()
                        .px(px(8.))
                        .py(px(5.))
                        .radius(5.)
                        .flex_col()
                        .items_start()
                        .gap(px(2.))
                        .on_press(cx, move |v, _, cx| {
                            v.file_idx = f_i;
                            v.selected_line = ln_i;
                            cx.notify();
                        })
                        .child(
                            div()
                                .font_family("Fira Code")
                                .text_size(px(10.))
                                .font_weight(FontWeight::SEMIBOLD)
                                .text_color(bright)
                                .child(loc),
                        )
                        .child(
                            div()
                                .w_full()
                                .truncate()
                                .font_family("Fira Code")
                                .text_size(px(9.5))
                                .text_color(muted)
                                .child(snippet),
                        ),
                );
            }
            return div()
                .flex()
                .flex_col()
                .gap(px(6.))
                .child(
                    div()
                        .px(px(12.))
                        .text_size(px(10.))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(muted)
                        .child(tr(zh, "全局搜索 · SEARCH", "SEARCH · 3 PROOFS")),
                )
                .child(list)
                .into_any_element();
        }

        if self.activity_idx == 2 {
            let mut list = div().px(px(6.)).flex().flex_col().gap(px(2.));
            for (idx, f) in FILES.iter().enumerate() {
                list = list.child(
                    Tactile::ghost(("kl-git-row", idx), hover_bg, sel_bg, dark)
                        .w_full()
                        .h(px(24.))
                        .px(px(8.))
                        .radius(5.)
                        .justify_between()
                        .on_press(cx, move |v, _, cx| {
                            v.file_idx = idx;
                            cx.notify();
                        })
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(6.))
                                .font_family("Fira Code")
                                .text_size(px(10.5))
                                .text_color(ink)
                                .child(klang_mark(
                                    12.,
                                    if dark { rgb(0xe5e5e5) } else { rgb(0x1f1f1f) },
                                ))
                                .child(f.name),
                        )
                        .child(
                            div()
                                .font_family("Fira Code")
                                .text_size(px(9.5))
                                .text_color(rgb(0x34d399))
                                .child("M"),
                        ),
                );
            }
            return div()
                .flex()
                .flex_col()
                .gap(px(6.))
                .child(
                    div()
                        .px(px(12.))
                        .text_size(px(10.))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(muted)
                        .child(tr(zh, "源代码管理 · main*", "SOURCE CONTROL · main*")),
                )
                .child(list)
                .into_any_element();
        }

        if self.activity_idx == 4 {
            return div()
                .px(px(10.))
                .flex()
                .flex_col()
                .gap(px(8.))
                .child(
                    div()
                        .text_size(px(10.))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(muted)
                        .child(tr(zh, "已安装扩展 · EXTENSIONS", "EXTENSIONS · INSTALLED")),
                )
                .child(
                    Tactile::outlined_card(
                        "kl-ext-card",
                        hover_bg.opacity(0.45),
                        hover_bg,
                        border_c,
                        rgb(0x0078d4).into(),
                        dark,
                    )
                    .w_full()
                    .p(px(8.))
                    .radius(6.)
                    .flex_col()
                    .items_start()
                    .gap(px(4.))
                    .on_press(cx, |v, _, cx| {
                        v.bottom_tab = BottomTab::LspOutput;
                        cx.notify();
                    })
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_size(px(11.))
                            .text_color(bright)
                            .child(klang_mark(13., rgb(0x0078d4)))
                            .child("K for VS Code"),
                    )
                    .child(
                        div()
                            .text_size(px(9.5))
                            .text_color(muted)
                            .child("v0.4.2 · k lsp + TinyCC JIT + checkfree"),
                    ),
                )
                .into_any_element();
        }

        // Default `activity_idx == 0`: Authentic VS Code `EXPLORER` + `OUTLINE`
        let file_sensor = pro_selection_sensor();
        let mut file_rows = div()
            .relative()
            .px(px(4.))
            .flex()
            .flex_col()
            .gap(px(1.))
            .child(pro_pill_indicator(
                "kl-exp-file-pill",
                format!("file-{}", self.file_idx),
                file_sensor.clone(),
                5.,
                sel_bg,
                None,
                false,
            ));

        for (idx, f) in FILES.iter().enumerate() {
            let active = self.file_idx == idx;
            let has_err = active && self.inject_e0312;
            file_rows = file_rows.child(
                Tactile::ghost(("kl-exp-file", idx), hover_bg, transparent_black(), dark)
                    .w_full()
                    .h(px(24.))
                    .px(px(10.))
                    .radius(5.)
                    .justify_between()
                    .on_press(cx, move |v, _, cx| {
                        v.file_idx = idx;
                        v.selected_line = FILES[idx].outline_lines[2];
                        cx.notify();
                    })
                    .when(active, |d| d.child(pro_mark_selected(&file_sensor)))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .text_color(if has_err {
                                rgb(0xf87171).into()
                            } else if active {
                                bright
                            } else {
                                ink
                            })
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
                    )
                    .when(has_err, |d| {
                        d.child(
                            div()
                                .font_family("Fira Code")
                                .text_size(px(9.5))
                                .font_weight(FontWeight::BOLD)
                                .text_color(rgb(0xf87171))
                                .child("1"),
                        )
                    }),
            );
        }

        let cur = &FILES[self.file_idx];
        let active_outline_idx = cur
            .outline_lines
            .iter()
            .position(|&ln| ln == self.selected_line);
        let outline_sensor = pro_selection_sensor();
        let mut outline_rows = div()
            .relative()
            .px(px(4.))
            .flex()
            .flex_col()
            .gap(px(1.))
            .when_some(active_outline_idx, |d, a_idx| {
                d.child(pro_pill_indicator(
                    "kl-outline-pill",
                    format!("f{}-sym{}", self.file_idx, a_idx),
                    outline_sensor.clone(),
                    4.,
                    sel_bg.opacity(0.75),
                    None,
                    false,
                ))
            });

        for (o_idx, sym) in cur.outline.iter().enumerate() {
            let is_fn = sym.contains('(') && !sym.contains("u32") && !sym.contains("upto");
            let target_ln = cur.outline_lines[o_idx];
            let sym_active = active_outline_idx == Some(o_idx);
            outline_rows = outline_rows.child(
                Tactile::ghost(
                    ("kl-outline-sym", o_idx),
                    hover_bg,
                    transparent_black(),
                    dark,
                )
                .w_full()
                .h(px(22.))
                .px(px(8.))
                .radius(4.)
                .gap(px(6.))
                .font_family("Fira Code")
                .text_size(px(10.))
                .text_color(if sym_active { bright } else { ink })
                .tip(format!("Ln {}", target_ln + 1))
                .on_press(cx, move |v, _, cx| {
                    v.selected_line = target_ln;
                    cx.notify();
                })
                .when(sym_active, |d| d.child(pro_mark_selected(&outline_sensor)))
                .child(p_icon(
                    if is_fn { ProIcon::Code } else { ProIcon::Grid },
                    11.5,
                    if is_fn { rgb(0xb180d7) } else { rgb(0x4ec9b0) },
                ))
                .child(div().min_w_0().truncate().child(*sym)),
            );
        }

        let file_rows_el = file_rows.into_any_element();
        let outline_rows_el = outline_rows.into_any_element();

        div()
            .h_full()
            .flex()
            .flex_col()
            .justify_between()
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap(px(3.))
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
                        Tactile::ghost("kl-sec-files", hover_bg, transparent_black(), dark)
                            .mx(px(4.))
                            .px(px(4.))
                            .h(px(20.))
                            .radius(4.)
                            .gap(px(4.))
                            .text_size(px(10.5))
                            .font_weight(FontWeight::BOLD)
                            .text_color(ink)
                            .on_press(cx, |v, _, cx| {
                                v.files_open = !v.files_open;
                                cx.notify();
                            })
                            .child(p_icon(
                                if self.files_open {
                                    ProIcon::ChevronDown
                                } else {
                                    ProIcon::ChevronRight
                                },
                                11.,
                                muted,
                            ))
                            .child("KLANG"),
                    )
                    .child(pro_fold(
                        "kl-fold-files",
                        self.files_open,
                        76.,
                        0.,
                        move || file_rows_el,
                    ))
                    .child(div().my(px(4.)).h(px(1.)).bg(border_c))
                    .child(
                        Tactile::ghost("kl-sec-outline", hover_bg, transparent_black(), dark)
                            .mx(px(4.))
                            .px(px(4.))
                            .h(px(20.))
                            .radius(4.)
                            .gap(px(4.))
                            .text_size(px(10.5))
                            .font_weight(FontWeight::BOLD)
                            .text_color(ink)
                            .on_press(cx, |v, _, cx| {
                                v.outline_open = !v.outline_open;
                                cx.notify();
                            })
                            .child(p_icon(
                                if self.outline_open {
                                    ProIcon::ChevronDown
                                } else {
                                    ProIcon::ChevronRight
                                },
                                11.,
                                muted,
                            ))
                            .child(tr(zh, "大纲 · OUTLINE", "OUTLINE")),
                    )
                    .child(pro_fold(
                        "kl-fold-outline",
                        self.outline_open,
                        92.,
                        0.,
                        move || outline_rows_el,
                    )),
            )
            .child(
                Tactile::outlined_card(
                    "kl-vsix-pill",
                    transparent_black(),
                    hover_bg,
                    border_c,
                    rgb(0x22c55e).into(),
                    dark,
                )
                .mx(px(8.))
                .px(px(8.))
                .py(px(5.))
                .radius(5.)
                .elevated(false)
                .gap(px(6.))
                .font_family("Fira Code")
                .text_size(px(9.5))
                .text_color(muted)
                .tip(tr(
                    zh,
                    "查看 k lsp 语言服务器日志",
                    "Inspect k lsp server output",
                ))
                .on_press(cx, |v, _, cx| {
                    v.bottom_tab = BottomTab::LspOutput;
                    cx.notify();
                })
                .child(div().size(px(6.)).rounded_full().bg(rgb(0x22c55e)))
                .child("klang-language.vsix"),
            )
            .into_any_element()
    }

    fn render_explorer(
        &self,
        zh: bool,
        dark: bool,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let bar_bg: Hsla = if dark {
            rgb(0x181818).into()
        } else {
            rgb(0xf8f8f8).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x2b2b2b).into()
        } else {
            rgb(0xe5e5e5).into()
        };
        let hover_bg: Hsla = if dark {
            rgb(0x2a2d2e).into()
        } else {
            rgb(0xededf0).into()
        };
        let bright: Hsla = if dark {
            rgb(0xffffff).into()
        } else {
            rgb(0x111111).into()
        };
        let muted: Hsla = if dark {
            rgb(0x858585).into()
        } else {
            rgb(0x71717a).into()
        };

        let sb_t =
            pro_spring_f32("kl-sidebar-w", f32::from(self.sidebar_open), 0.24, w, cx).clamp(0., 1.);

        let act_edge_sensor = pro_selection_sensor();
        let act_pill_sensor = pro_selection_sensor();
        let act_key = format!("act-{}-{}", self.activity_idx, u8::from(self.sidebar_open));

        let act_btn = |idx: usize,
                       id: &'static str,
                       tip_s: &'static str,
                       icon_el: AnyElement,
                       is_run: bool,
                       cx: &Context<Self>| {
            let selected = !is_run && self.sidebar_open && self.activity_idx == idx;
            Tactile::ghost(id, hover_bg, transparent_black(), dark)
                .w(px(36.))
                .h(px(32.))
                .radius(6.)
                .justify_center()
                .tip(tip_s)
                .on_press(cx, move |v, _, cx| {
                    if is_run {
                        v.run_jit(cx);
                    } else if v.activity_idx == idx && v.sidebar_open {
                        v.sidebar_open = false;
                    } else {
                        v.activity_idx = idx;
                        v.sidebar_open = true;
                    }
                    cx.notify();
                })
                .when(selected, |d| {
                    d.child(pro_mark_selected(&act_pill_sensor)).child(
                        div()
                            .absolute()
                            .left(px(-3.))
                            .top(px(5.))
                            .bottom(px(5.))
                            .w(px(2.5))
                            .child(pro_mark_selected(&act_edge_sensor)),
                    )
                })
                .child(icon_el)
        };

        let act_col = div()
            .relative()
            .w_full()
            .flex()
            .flex_col()
            .items_center()
            .gap(px(8.))
            .when(self.sidebar_open, |d| {
                d.child(pro_pill_indicator(
                    "kl-act-bg-pill",
                    act_key.clone(),
                    act_pill_sensor.clone(),
                    6.,
                    Hsla::from(rgb(0x0078d4)).opacity(if dark { 0.16 } else { 0.10 }),
                    None,
                    false,
                ))
                .child(pro_pill_indicator(
                    "kl-act-edge-pill",
                    act_key,
                    act_edge_sensor.clone(),
                    2.,
                    rgb(0x0078d4).into(),
                    None,
                    false,
                ))
            })
            .child(act_btn(
                0,
                "kl-act-exp",
                tr(zh, "资源管理器 (⇧⌘E)", "Explorer (⇧⌘E)"),
                p_icon(
                    ProIcon::Copy,
                    17.,
                    if self.sidebar_open && self.activity_idx == 0 {
                        bright
                    } else {
                        muted
                    },
                ),
                false,
                cx,
            ))
            .child(act_btn(
                1,
                "kl-act-search",
                tr(zh, "全局搜索 (⇧⌘F)", "Search (⇧⌘F)"),
                p_icon(
                    ProIcon::Search,
                    17.,
                    if self.sidebar_open && self.activity_idx == 1 {
                        bright
                    } else {
                        muted
                    },
                ),
                false,
                cx,
            ))
            .child(act_btn(
                2,
                "kl-act-git",
                tr(zh, "源代码管理 · main* (⌃⇧G)", "Source Control · main*"),
                p_icon(
                    ProIcon::GitBranch,
                    17.,
                    if self.sidebar_open && self.activity_idx == 2 {
                        bright
                    } else {
                        muted
                    },
                ),
                false,
                cx,
            ))
            .child(act_btn(
                3,
                "kl-act-run",
                tr(zh, "运行 TinyCC JIT (F5)", "Run with TinyCC JIT (F5)"),
                p_icon(ProIcon::Play, 17., muted),
                true,
                cx,
            ))
            .child(act_btn(
                4,
                "kl-act-ext",
                tr(
                    zh,
                    "扩展 · klang-language.vsix",
                    "Extensions · K for VS Code",
                ),
                box_icon(
                    17.,
                    if self.sidebar_open && self.activity_idx == 4 {
                        bright
                    } else {
                        muted
                    },
                ),
                false,
                cx,
            ));

        let sb_body = pro_view_transition_fill(
            "kl-sb-vtx",
            format!("sb-{}", self.activity_idx),
            self.render_sidebar_content(zh, dark, cx),
        );

        div()
            .flex()
            .h_full()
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
                    .child(act_col)
                    .child(
                        Tactile::ghost("kl-act-settings", hover_bg, hover_bg, dark)
                            .size(px(32.))
                            .radius(6.)
                            .justify_center()
                            .tip(tr(zh, "切换内联类型推导提示", "Toggle k lsp Inlay Hints"))
                            .on_press(cx, |v, _, cx| {
                                v.inlay_hints = !v.inlay_hints;
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Settings, 17., muted)),
                    ),
            )
            .when(sb_t > 0.004, |d| {
                d.child(
                    div()
                        .w(px((183. * sb_t).round()))
                        .flex_none()
                        .h_full()
                        .bg(bar_bg)
                        .overflow_hidden()
                        .child(
                            div()
                                .w(px(183.))
                                .h_full()
                                .py(px(8.))
                                .opacity(sb_t)
                                .child(sb_body),
                        ),
                )
            })
            .child(pane_sash(
                "kl-sidebar-sash",
                !self.sidebar_open,
                border_c,
                rgb(0x0078d4).into(),
                tr(zh, "折叠 / 展开侧边栏", "Collapse / Expand Side Bar"),
                cx,
                |v, _, cx| {
                    v.sidebar_open = !v.sidebar_open;
                    cx.notify();
                },
            ))
    }

    fn render_bottom_panel(
        &self,
        zh: bool,
        dark: bool,
        exec: ExecViewState,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let strip_bg: Hsla = if dark {
            rgb(0x181818).into()
        } else {
            rgb(0xf8f8f8).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x2b2b2b).into()
        } else {
            rgb(0xe5e5e5).into()
        };
        let hover_bg: Hsla = if dark {
            rgb(0x2a2d2e).into()
        } else {
            rgb(0xededf0).into()
        };
        let ink: Hsla = if dark {
            rgb(0xcccccc).into()
        } else {
            rgb(0x3b3b3b).into()
        };
        let bright: Hsla = if dark {
            rgb(0xffffff).into()
        } else {
            rgb(0x111111).into()
        };
        let muted: Hsla = if dark {
            rgb(0x858585).into()
        } else {
            rgb(0x71717a).into()
        };
        let cur = &FILES[self.file_idx];

        let ptab_sensor = pro_selection_sensor();
        let p_tab = |id: &'static str,
                     tab: BottomTab,
                     label: SharedString,
                     badge: Option<(SharedString, Hsla, Hsla)>,
                     cx: &Context<Self>| {
            let active = self.bottom_tab == tab;
            Tactile::ghost(id, hover_bg, transparent_black(), dark)
                .h(px(28.))
                .px(px(6.))
                .radius(4.)
                .gap(px(5.))
                .text_size(px(10.5))
                .text_color(if active { bright } else { muted })
                .on_press(cx, move |v, _, cx| {
                    v.bottom_tab = tab;
                    cx.notify();
                })
                .when(active, |d| d.child(pro_mark_selected(&ptab_sensor)))
                .child(label)
                .when_some(badge, |d, (b_txt, b_bg, b_fg)| {
                    d.child(
                        div()
                            .px(px(5.))
                            .h(px(15.))
                            .rounded_full()
                            .bg(b_bg)
                            .flex()
                            .items_center()
                            .justify_center()
                            .font_family("Fira Code")
                            .text_size(px(9.5))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(b_fg)
                            .child(b_txt),
                    )
                })
        };

        let prob_badge: (SharedString, Hsla, Hsla) = if self.inject_e0312 {
            ("1".into(), rgb(0xef4444).into(), rgb(0xffffff).into())
        } else {
            (
                "0".into(),
                if dark {
                    rgb(0x2d2d30).into()
                } else {
                    rgb(0xe4e4e7).into()
                },
                muted,
            )
        };

        let panel_inner: AnyElement = match self.bottom_tab {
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
                                        .min_w_0()
                                        .truncate()
                                        .text_color(muted)
                                        .child("related: `scratch` resets data-stack pointer in O(1) at scope exit"),
                                )
                                .child(
                                    Tactile::primary(
                                        "kl-quickfix-e0312",
                                        rgb(0x0078d4).into(),
                                        rgb(0xffffff).into(),
                                        dark,
                                    )
                                    .selector("kl-quickfix-e0312")
                                    .flex_none()
                                    .h(px(22.))
                                    .px(px(8.))
                                    .radius(4.)
                                    .gap(px(4.))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .font_family(if zh {
                                        "KUI Story Sans"
                                    } else {
                                        "KUI Preview Latin"
                                    })
                                    .tip(tr(
                                        zh,
                                        "将临时缓冲提升至调用方数据栈帧",
                                        "Hoist buffer into caller data-stack arena",
                                    ))
                                    .on_press(cx, |v, _, cx| {
                                        v.apply_quick_fix(cx);
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::Sparkles, 11., rgb(0xffffff)))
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
                let start = self.lsp_lines.len().saturating_sub(5);
                for l in &self.lsp_lines[start..] {
                    let c: Hsla = if l.starts_with("[QuickFix") || l.starts_with("[Proof") {
                        rgb(0x34d399).into()
                    } else {
                        ink
                    };
                    col = col.child(div().text_color(c).child(l.clone()));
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
                let visible = &self.term_lines[start..];
                let last_idx = visible.len().saturating_sub(1);
                for (i, l) in visible.iter().enumerate() {
                    let is_active_tail = i == last_idx && (exec.thinking || exec.streaming);
                    if is_active_tail && exec.thinking {
                        col = col.child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(6.))
                                .text_color(rgb(0x34d399))
                                .child(live_spinner(
                                    "kl-term-exec-spin",
                                    true,
                                    11.,
                                    rgb(0x34d399).into(),
                                ))
                                .child(self.exec_stage_label.clone()),
                        );
                    } else if is_active_tail && exec.streaming {
                        col = col.child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(3.))
                                .text_color(rgb(0x34d399))
                                .child(exec.prefix.clone())
                                .child(div().w(px(5.5)).h(px(11.)).bg(rgb(0x34d399))),
                        );
                    } else {
                        let c: Hsla = if l.starts_with('$') {
                            rgb(0x60a5fa).into()
                        } else if l.starts_with("[ok]")
                            || l.contains("1.00x")
                            || l.contains("0 malloc")
                            || l.contains("2.6x")
                        {
                            rgb(0x34d399).into()
                        } else {
                            ink
                        };
                        col = col.child(div().text_color(c).child(l.clone()));
                    }
                }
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
                    .justify_between()
                    .child(
                        div()
                            .relative()
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .child(p_tab(
                                "kl-ptab-prob",
                                BottomTab::Problems,
                                tr(zh, "问题 PROBLEMS", "PROBLEMS").into(),
                                Some(prob_badge),
                                cx,
                            ))
                            .child(p_tab(
                                "kl-ptab-lsp",
                                BottomTab::LspOutput,
                                "OUTPUT · k lsp".into(),
                                None,
                                cx,
                            ))
                            .child(p_tab(
                                "kl-ptab-term",
                                BottomTab::Terminal,
                                tr(zh, "终端 TERMINAL", "TERMINAL").into(),
                                None,
                                cx,
                            ))
                            .child(pro_underline_indicator(
                                "kl-ptab-uline",
                                format!("{:?}", self.bottom_tab),
                                ptab_sensor.clone(),
                                2.,
                                rgb(0x0078d4).into(),
                            )),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(
                                Tactile::ghost("kl-panel-check", hover_bg, hover_bg, dark)
                                    .size(px(20.))
                                    .radius(4.)
                                    .justify_center()
                                    .tip(tr(zh, "运行 k check 静态证明", "Run `k check` Verifier"))
                                    .on_press(cx, |v, _, cx| {
                                        let zh = is_zh(cx);
                                        v.bottom_tab = BottomTab::Terminal;
                                        v.term_lines.push(
                                            format!(
                                                "$ k check {}",
                                                FILES[v.file_idx].path
                                            )
                                            .into(),
                                        );
                                        v.term_lines.push(
                                            "[ok] 0 errors, 0 warnings · escape & bounds proofs verified"
                                                .into(),
                                        );
                                        v.exec_stage_label = tr(
                                            zh,
                                            "k lsp 正在验证逃逸与边界证明…",
                                            "Verifying escape & bounds proofs…",
                                        )
                                        .into();
                                        v.exec_stream = StreamClock::start(0.22, 110., cx);
                                        v.toast = Some(ToastNotice::show(
                                            tr(
                                                zh,
                                                "k check 验证通过 · 0 逃逸引用",
                                                "k check passed · 0 escaping refs",
                                            ),
                                            false,
                                            cx,
                                        ));
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::Check, 11.5, muted)),
                            )
                            .child(
                                Tactile::ghost("kl-panel-clear", hover_bg, hover_bg, dark)
                                    .size(px(20.))
                                    .radius(4.)
                                    .justify_center()
                                    .tip(tr(zh, "清空终端输出", "Clear Terminal"))
                                    .on_press(cx, |v, _, cx| {
                                        v.term_lines.truncate(2);
                                        v.exec_stream = StreamClock::finished();
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::Trash, 11.5, muted)),
                            ),
                    ),
            )
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .id("kl-panel-scroll")
                    .overflow_y_scroll()
                    .px(px(12.))
                    .py(px(7.))
                    .child(pro_view_transition(
                        "kl-panel-vtx",
                        format!("{:?}-{}", self.bottom_tab, self.file_idx),
                        panel_inner,
                    )),
            )
    }

    fn render_editor_and_panel(
        &self,
        zh: bool,
        dark: bool,
        exec: ExecViewState,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let ed_bg: Hsla = if dark {
            rgb(0x1f1f1f).into()
        } else {
            rgb(0xffffff).into()
        };
        let strip_bg: Hsla = if dark {
            rgb(0x181818).into()
        } else {
            rgb(0xf8f8f8).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x2b2b2b).into()
        } else {
            rgb(0xe5e5e5).into()
        };
        let hover_bg: Hsla = if dark {
            rgb(0x2a2d2e).into()
        } else {
            rgb(0xededf0).into()
        };
        let sel_line_bg: Hsla = if dark {
            rgb(0x282828).into()
        } else {
            rgb(0xf3f6fc).into()
        };
        let inlay_bg: Hsla = if dark {
            rgb(0x2d2d30).into()
        } else {
            rgb(0xeef2f6).into()
        };
        let ink: Hsla = if dark {
            rgb(0xcccccc).into()
        } else {
            rgb(0x3b3b3b).into()
        };
        let bright: Hsla = if dark {
            rgb(0xffffff).into()
        } else {
            rgb(0x111111).into()
        };
        let muted: Hsla = if dark {
            rgb(0x858585).into()
        } else {
            rgb(0x71717a).into()
        };

        let inlay_t = pro_spring_f32("kl-inlay-spring", f32::from(self.inlay_hints), 0.22, w, cx)
            .clamp(0., 1.);

        let cur = &FILES[self.file_idx];

        // 1. VS Code Editor Tabs with sliding active tab surface + sliding `#0078d4` underline
        let tab_sensor = pro_selection_sensor();
        let mut tabs = div()
            .relative()
            .h_full()
            .flex()
            .items_center()
            .child(pro_pill_indicator(
                "kl-ed-tab-bg",
                format!("tab-{}", self.file_idx),
                tab_sensor.clone(),
                0.,
                ed_bg,
                None,
                false,
            ));

        for (idx, f) in FILES.iter().enumerate() {
            let active = self.file_idx == idx;
            tabs = tabs.child(
                Tactile::ghost(("kl-ed-tab", idx), hover_bg, transparent_black(), dark)
                    .h(px(33.))
                    .px(px(12.))
                    .radius(0.)
                    .border_r_1()
                    .border_color(border_c)
                    .gap(px(6.))
                    .font_family("Fira Code")
                    .text_size(px(11.))
                    .text_color(if active { bright } else { muted })
                    .tip(f.path)
                    .on_press(cx, move |v, _, cx| {
                        v.file_idx = idx;
                        v.selected_line = FILES[idx].outline_lines[2];
                        cx.notify();
                    })
                    .when(active, |d| d.child(pro_mark_selected(&tab_sensor)))
                    .child(klang_mark(12.5, if active { bright } else { muted }))
                    .child(f.name),
            );
        }
        tabs = tabs.child(pro_underline_indicator(
            "kl-ed-tab-uline",
            format!("tab-{}", self.file_idx),
            tab_sensor.clone(),
            2.,
            rgb(0x0078d4).into(),
        ));

        // 2. Code lines with sliding active-line pill, Tactile CodeLenses, animated Inlay Hints & `pro_fold` Peek Problem
        let line_sensor = pro_selection_sensor();
        let show_sel_pill = !(self.inject_e0312 && self.selected_line == 8);
        let mut line_list =
            div()
                .relative()
                .py(px(4.))
                .flex()
                .flex_col()
                .when(show_sel_pill, |d| {
                    d.child(pro_pill_indicator(
                        "kl-code-line-pill",
                        format!("f{}-ln{}", self.file_idx, self.selected_line),
                        line_sensor.clone(),
                        2.,
                        sel_line_bg,
                        None,
                        false,
                    ))
                });

        for (ln_idx, line) in cur.lines.iter().enumerate() {
            if let Some((lens_txt, is_run)) = line.lens {
                line_list = line_list.child(
                    div().pl(px(42.)).pt(px(1.)).flex().items_center().child(
                        Tactile::ghost(("kl-inline-lens", ln_idx), hover_bg, hover_bg, dark)
                            .px(px(5.))
                            .h(px(15.))
                            .radius(3.)
                            .font_family("Fira Code")
                            .text_size(px(9.5))
                            .text_color(if dark { rgb(0x9ca3af) } else { rgb(0x64748b) })
                            .tip(if is_run {
                                tr(zh, "立即编译并运行当前源文件", "Run file via TinyCC JIT")
                            } else {
                                tr(zh, "查看 k lsp 边界证明详情", "Inspect k lsp proof output")
                            })
                            .on_press(cx, move |v, _, cx| {
                                if is_run {
                                    v.run_jit(cx);
                                } else {
                                    v.bottom_tab = BottomTab::LspOutput;
                                }
                                cx.notify();
                            })
                            .child(lens_txt),
                    ),
                );
            }

            let selected = self.selected_line == ln_idx;
            let is_err_line = self.inject_e0312 && ln_idx == 8;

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
                if inlay_t > 0.005
                    && let Some(hint) = line.inlay
                {
                    span_row = span_row.child(
                        div()
                            .ml(px(2. + 4. * inlay_t))
                            .px(px(4.))
                            .rounded(px(3.))
                            .bg(inlay_bg)
                            .opacity(inlay_t)
                            .text_size(px(9.5))
                            .text_color(muted)
                            .child(hint),
                    );
                }
            }

            line_list = line_list.child(
                Tactile::ghost(
                    ("kl-code-ln", ln_idx),
                    hover_bg.opacity(0.45),
                    transparent_black(),
                    dark,
                )
                .w_full()
                .px(px(12.))
                .py(px(1.5))
                .radius(0.)
                .when(is_err_line, |d| {
                    d.fills(rgba(0xf43f5e26).into(), rgba(0xf43f5e36).into())
                })
                .gap(px(12.))
                .font_family("Fira Code")
                .text_size(px(11.))
                .line_height(px(16.5))
                .on_press(cx, move |v, _, cx| {
                    v.selected_line = ln_idx;
                    cx.notify();
                })
                .when(selected && !is_err_line, |d| {
                    d.child(pro_mark_selected(&line_sensor))
                })
                .child(
                    div()
                        .w(px(22.))
                        .flex_none()
                        .text_color(if selected { bright } else { muted })
                        .child(format!("{:>2}", ln_idx + 1)),
                )
                .child(span_row),
            );

            // Inline VS Code Peek Problem Banner (`pro_fold` smooth spring unfold right beneath line 9!)
            if ln_idx == 8 {
                let peek_bg: Hsla = if dark {
                    rgba(0x7f1d1d42).into()
                } else {
                    rgba(0xfee2e2d8).into()
                };
                let peek_fg: Hsla = if dark {
                    rgb(0xfca5a5).into()
                } else {
                    rgb(0xb91c1c).into()
                };
                let peek_qf = Tactile::soft(
                    "kl-peek-qf-btn",
                    Hsla::from(rgb(0x0078d4)).opacity(if dark { 0.24 } else { 0.14 }),
                    if dark {
                        rgb(0x60a5fa).into()
                    } else {
                        rgb(0x0078d4).into()
                    },
                    dark,
                )
                .flex_none()
                .h(px(18.))
                .px(px(6.))
                .radius(4.)
                .gap(px(4.))
                .font_family(if zh {
                    "KUI Story Sans"
                } else {
                    "KUI Preview Latin"
                })
                .text_size(px(9.5))
                .font_weight(FontWeight::SEMIBOLD)
                .on_press(cx, |v, _, cx| {
                    v.apply_quick_fix(cx);
                    cx.notify();
                })
                .child(p_icon(
                    ProIcon::Sparkles,
                    10.,
                    if dark { rgb(0x60a5fa) } else { rgb(0x0078d4) },
                ))
                .child(tr(zh, "💡 快速修复 Quick Fix", "💡 Quick Fix available"))
                .into_any_element();

                line_list = line_list.child(pro_fold(
                    "kl-e0312-peek",
                    self.inject_e0312,
                    24.,
                    0.,
                    move || {
                        div()
                            .h(px(24.))
                            .pl(px(46.))
                            .pr(px(12.))
                            .bg(peek_bg)
                            .border_l_2()
                            .border_color(rgb(0xf43f5e))
                            .flex()
                            .items_center()
                            .justify_between()
                            .gap(px(8.))
                            .font_family("Fira Code")
                            .text_size(px(9.5))
                            .text_color(peek_fg)
                            .child(
                                div()
                                    .min_w_0()
                                    .truncate()
                                    .flex()
                                    .items_center()
                                    .gap(px(6.))
                                    .child(p_icon(ProIcon::AlertTriangle, 11., rgb(0xf87171)))
                                    .child(
                                        "error[E0312]: reference escapes lexical data-stack scope",
                                    ),
                            )
                            .child(peek_qf)
                            .into_any_element()
                    },
                ));
            }
        }

        let code_viewport = div()
            .flex_1()
            .min_h_0()
            .id("kl-code-scroll")
            .overflow_y_scroll()
            .child(pro_view_transition(
                "kl-file-vtx",
                format!("ed-file-{}", self.file_idx),
                line_list,
            ));

        let jit_rest: Hsla = if dark {
            rgb(0x26262a).into()
        } else {
            rgb(0xe8eef5).into()
        };
        let e0312_rest: Hsla = if self.inject_e0312 {
            rgba(0x22c55e28).into()
        } else {
            rgba(0xf43f5e24).into()
        };
        let e0312_fg: Hsla = if self.inject_e0312 {
            rgb(0x4ade80).into()
        } else {
            rgb(0xfb7185).into()
        };

        // Capsule switch track/thumb colors for `Inlay Hints` (`radius.full` per DESIGN.md capsule rule)
        let sw_off: Hsla = if dark {
            rgb(0x3a3a3f).into()
        } else {
            rgb(0xd4d4d8).into()
        };
        let sw_track = pro_mix_color(sw_off, rgb(0x4ec9b0).into(), inlay_t);
        let sw_thumb_x = 1.5 + 8.5 * inlay_t;

        div()
            .flex_1()
            .min_w_0()
            .h_full()
            .bg(ed_bg)
            .flex()
            .flex_col()
            // 1. Editor Tabs + VS Code Play / Actions toolbar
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
                                Tactile::soft("kl-lens-jit", jit_rest, rgb(0x34d399).into(), dark)
                                    .selector("kl-lens-jit")
                                    .h(px(22.))
                                    .px(px(7.))
                                    .radius(4.)
                                    .gap(px(4.))
                                    .font_family("Fira Code")
                                    .text_size(px(10.))
                                    .tip(tr(
                                        zh,
                                        "14ms TinyCC 内存即时编译运行",
                                        "Compile & run in-memory via TinyCC JIT",
                                    ))
                                    .on_press(cx, |v, _, cx| {
                                        v.run_jit(cx);
                                        cx.notify();
                                    })
                                    .child(if exec.thinking {
                                        live_spinner(
                                            "kl-btn-jit-spin",
                                            true,
                                            11.,
                                            rgb(0x34d399).into(),
                                        )
                                    } else {
                                        p_icon(ProIcon::Play, 11.5, rgb(0x34d399))
                                    })
                                    .child("Run with JIT"),
                            )
                            .child(
                                Tactile::ghost("kl-lens-wasi", hover_bg, hover_bg, dark)
                                    .outlined(border_c, rgb(0x0078d4).into())
                                    .elevated(true)
                                    .h(px(22.))
                                    .px(px(7.))
                                    .radius(4.)
                                    .font_family("Fira Code")
                                    .text_size(px(10.))
                                    .text_color(ink)
                                    .tip(tr(
                                        zh,
                                        "生成零分配独立 C99 / WASI 模块",
                                        "Emit freestanding C99 / WASI target",
                                    ))
                                    .on_press(cx, |v, _, cx| {
                                        v.emit_c(cx);
                                        cx.notify();
                                    })
                                    .child("Emit C99 / WASI"),
                            )
                            .child(
                                Tactile::soft("kl-lens-e0312", e0312_rest, e0312_fg, dark)
                                    .selector("kl-lens-e0312")
                                    .h(px(22.))
                                    .px(px(7.))
                                    .radius(4.)
                                    .gap(px(4.))
                                    .text_size(px(10.5))
                                    .tip(tr(
                                        zh,
                                        "注入 / 修复 E0312 数据栈逃逸诊断",
                                        "Inject / Fix E0312 escape diagnostic",
                                    ))
                                    .on_press(cx, |v, _, cx| {
                                        let zh = is_zh(cx);
                                        v.inject_e0312 = !v.inject_e0312;
                                        v.bottom_tab = BottomTab::Problems;
                                        if v.inject_e0312 {
                                            v.selected_line = 8;
                                            v.toast = Some(ToastNotice::show(
                                                tr(
                                                    zh,
                                                    "检测到 E0312：局部数据栈引用逃逸词法作用域",
                                                    "error[E0312]: reference escapes data-stack scope",
                                                ),
                                                true,
                                                cx,
                                            ));
                                        } else {
                                            v.toast = Some(ToastNotice::show(
                                                tr(
                                                    zh,
                                                    "已修复 E0312 生命周期逃逸 · k check 通过",
                                                    "Resolved E0312 lifetime escape · k check passed",
                                                ),
                                                false,
                                                cx,
                                            ));
                                        }
                                        cx.notify();
                                    })
                                    .child(p_icon(
                                        if self.inject_e0312 {
                                            ProIcon::Check
                                        } else {
                                            ProIcon::AlertTriangle
                                        },
                                        11.,
                                        e0312_fg,
                                    ))
                                    .child(if self.inject_e0312 {
                                        tr(zh, "修复 E0312", "Fix E0312")
                                    } else {
                                        tr(zh, "测试 E0312", "Test E0312")
                                    }),
                            ),
                    ),
            )
            // 2. VS Code Breadcrumb Bar + Capsule `Inlay Hints` Switch Pill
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
                            .gap(px(4.))
                            .child(cur.folder)
                            .child("›")
                            .child(
                                Tactile::ghost("kl-crumb-file", hover_bg, hover_bg, dark)
                                    .h(px(18.))
                                    .px(px(4.))
                                    .radius(3.)
                                    .gap(px(4.))
                                    .text_color(ink)
                                    .on_press(cx, |v, _, cx| {
                                        v.selected_line = 0;
                                        cx.notify();
                                    })
                                    .child(klang_mark(10.5, ink))
                                    .child(cur.name),
                            )
                            .child("›")
                            .child(
                                Tactile::ghost("kl-crumb-sym", hover_bg, hover_bg, dark)
                                    .h(px(18.))
                                    .px(px(4.))
                                    .radius(3.)
                                    .text_color(muted)
                                    .on_press(cx, |v, _, cx| {
                                        v.selected_line = FILES[v.file_idx].outline_lines[2];
                                        cx.notify();
                                    })
                                    .child(cur.symbol),
                            ),
                    )
                    .child(
                        Tactile::ghost("kl-lens-hints", hover_bg, transparent_black(), dark)
                            .h(px(18.))
                            .pl(px(5.))
                            .pr(px(7.))
                            .radius(999.)
                            .gap(px(5.))
                            .text_color(pro_mix_color(muted, rgb(0x4ec9b0).into(), inlay_t))
                            .tip(tr(
                                zh,
                                "平滑切换类型推导与 checkfree 证明注解",
                                "Toggle inline type & checkfree proof hints",
                            ))
                            .on_press(cx, |v, _, cx| {
                                v.inlay_hints = !v.inlay_hints;
                                cx.notify();
                            })
                            .child(
                                div()
                                    .w(px(20.))
                                    .h(px(11.))
                                    .relative()
                                    .rounded_full()
                                    .bg(sw_track)
                                    .child(
                                        div()
                                            .absolute()
                                            .top(px(1.5))
                                            .left(px(sw_thumb_x))
                                            .size(px(8.))
                                            .rounded_full()
                                            .bg(rgb(0xffffff)),
                                    ),
                            )
                            .child("Inlay Hints"),
                    ),
            )
            // 3. Code buffer
            .child(code_viewport)
            // 4. VS Code Bottom Panel
            .child(self.render_bottom_panel(zh, dark, exec, cx))
    }

    fn render_status_bar(
        &self,
        dark: bool,
        exec: ExecViewState,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let chrome_bg: Hsla = if dark {
            rgb(0x181818).into()
        } else {
            rgb(0xf8f8f8).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x2b2b2b).into()
        } else {
            rgb(0xe5e5e5).into()
        };
        let ink: Hsla = if dark {
            rgb(0xcccccc).into()
        } else {
            rgb(0x3b3b3b).into()
        };
        let hover_w: Hsla = hsla(0., 0., 1., 0.14);

        let err_t = pro_spring_f32("kl-status-err-t", f32::from(self.inject_e0312), 0.22, w, cx)
            .clamp(0., 1.);
        let bar_bg = pro_mix_color(chrome_bg, rgb(0x991b1b).into(), err_t);
        let bar_fg = pro_mix_color(ink, rgb(0xffffff).into(), err_t);
        let busy = exec.thinking || exec.streaming;

        div()
            .h(px(22.))
            .pr(px(10.))
            .bg(bar_bg)
            .border_t_1()
            .border_color(border_c)
            .flex()
            .items_center()
            .justify_between()
            .font_family("Fira Code")
            .text_size(px(10.))
            .text_color(bar_fg)
            .child(
                div()
                    .h_full()
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .child(
                        Tactile::primary(
                            "kl-status-remote",
                            rgb(0x0078d4).into(),
                            rgb(0xffffff).into(),
                            dark,
                        )
                        .h_full()
                        .px(px(8.))
                        .radius(0.)
                        .elevated(false)
                        .on_press(cx, |v, _, cx| {
                            v.bottom_tab = BottomTab::LspOutput;
                            cx.notify();
                        })
                        .child("><"),
                    )
                    .child(
                        Tactile::ghost("kl-status-branch", hover_w, hover_w, dark)
                            .h(px(20.))
                            .px(px(5.))
                            .radius(3.)
                            .gap(px(4.))
                            .on_press(cx, |v, _, cx| {
                                v.activity_idx = 2;
                                v.sidebar_open = true;
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::GitBranch, 11., bar_fg))
                            .child("main*"),
                    )
                    .child(
                        Tactile::ghost("kl-status-check", hover_w, hover_w, dark)
                            .h(px(20.))
                            .px(px(5.))
                            .radius(3.)
                            .gap(px(4.))
                            .on_press(cx, |v, _, cx| {
                                v.bottom_tab = BottomTab::Problems;
                                cx.notify();
                            })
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
                        Tactile::ghost("kl-status-run", hover_w, hover_w, dark)
                            .h(px(20.))
                            .px(px(5.))
                            .radius(3.)
                            .gap(px(5.))
                            .on_press(cx, |v, _, cx| {
                                v.run_jit(cx);
                                cx.notify();
                            })
                            .child(if busy {
                                live_spinner(
                                    "kl-status-exec-spin",
                                    true,
                                    10.5,
                                    if self.inject_e0312 {
                                        rgb(0xffffff).into()
                                    } else {
                                        rgb(0x34d399).into()
                                    },
                                )
                            } else {
                                p_icon(ProIcon::Play, 10.5, bar_fg)
                            })
                            .child(if exec.thinking {
                                self.exec_stage_label.clone()
                            } else if exec.streaming {
                                format!("Running (#{})…", self.run_count).into()
                            } else {
                                format!("Run (#{})", self.run_count).into()
                            }),
                    ),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(10.))
                    .child(
                        Tactile::ghost("kl-status-ln", hover_w, hover_w, dark)
                            .h(px(20.))
                            .px(px(4.))
                            .radius(3.)
                            .on_press(cx, |v, _, cx| {
                                v.selected_line = (v.selected_line + 1) % 12;
                                cx.notify();
                            })
                            .child(format!("Ln {}, Col 1", self.selected_line + 1)),
                    )
                    .child("Spaces: 4")
                    .child("UTF-8")
                    .child("K"),
            )
    }
}

impl Render for KlangIdeApp {
    fn render(&mut self, w: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = is_zh(cx);
        let dark = is_dark(cx);
        let border_c: Hsla = if dark {
            rgb(0x2b2b2b).into()
        } else {
            rgb(0xe5e5e5).into()
        };

        let last_out = self.term_lines.last().cloned().unwrap_or_default();
        let (thinking, prefix_s, streaming) = self.exec_stream.sample(last_out.as_ref(), w, cx);
        let exec = ExecViewState {
            thinking,
            streaming,
            prefix: prefix_s.to_owned().into(),
        };

        div()
            .relative()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            .child(self.render_titlebar(zh, dark, cx))
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .child(self.render_explorer(zh, dark, w, cx))
                    .child(self.render_editor_and_panel(zh, dark, exec.clone(), w, cx)),
            )
            .child(self.render_status_bar(dark, exec, w, cx))
            .child(render_toast_notice(self.toast.as_ref(), dark, w, cx))
    }
}
