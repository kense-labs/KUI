//! Pixel-accurate interactive KWork (`Kwrok`) Desktop Workbench (`kwrok-workbench.png`).

use super::{
    icons::{
        claude_mark, codex_mark, file_diff_icon, kwork_sidebar_crest, opencode_mark, p_icon,
        sheet_icon,
    },
    is_dark, is_zh, tr,
};
use gpui::{prelude::*, *};
use kui::primitives::{
    editor::{EditEvent, Editor, InputMode},
    pro_icons::ProIcon,
};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum RightTab {
    Diff,
    OfficeSheet,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum DiffSubTab {
    Changes,
    History,
    PullRequest,
    Issues,
}

#[derive(Clone)]
pub(super) struct FollowUpTurn {
    prompt: SharedString,
    agent: &'static str,
    reply: SharedString,
}

pub(super) struct KWorkApp {
    pub(super) chat_idx: usize,
    pub(super) sidebar_open: bool,
    pub(super) right_open: bool,
    pub(super) right_tab: RightTab,
    pub(super) sheet_tab_open: bool,
    pub(super) diff_sub: DiffSubTab,
    pub(super) diff_collapsed: bool,
    pub(super) hunk_staged: bool,
    pub(super) runtime_idx: usize,
    pub(super) whisper_active: bool,
    pub(super) inbox_view: bool,
    pub(super) follow_ups: [Vec<FollowUpTurn>; 3],
    pub(super) selected_row: usize,
    pub(super) sheet_ai_applied: bool,
    search_editor: Entity<Editor>,
    composer_editor: Entity<Editor>,
}

const RUNTIMES: [&str; 3] = ["Codex", "Claude Code", "OpenCode"];

struct SheetRow {
    id: &'static str,
    title_zh: &'static str,
    title_en: &'static str,
    words: u32,
    old_min: u32,
    new_min: u32,
}

const SHEET_ROWS: [SheetRow; 5] = [
    SheetRow {
        id: "FN-01",
        title_zh: "山谷气象站速记",
        title_en: "Station quick note",
        words: 0,
        old_min: 0,
        new_min: 1,
    },
    SheetRow {
        id: "FN-02",
        title_zh: "高原站点采样记录",
        title_en: "Alpine sample log",
        words: 148,
        old_min: 0,
        new_min: 1,
    },
    SheetRow {
        id: "FN-03",
        title_zh: "气压计漂移校准",
        title_en: "Barometer drift check",
        words: 220,
        old_min: 1,
        new_min: 1,
    },
    SheetRow {
        id: "FN-04",
        title_zh: "河谷水文周报",
        title_en: "Valley hydrology digest",
        words: 221,
        old_min: 1,
        new_min: 2,
    },
    SheetRow {
        id: "FN-05",
        title_zh: "年度设备巡检清单",
        title_en: "Annual rig inspection",
        words: 690,
        old_min: 3,
        new_min: 4,
    },
];

impl KWorkApp {
    pub(super) fn new(w: &mut Window, cx: &mut Context<Self>) -> Self {
        let zh = is_zh(cx);
        let search_editor = cx.new(|cx| {
            let mut e = Editor::new(tr(zh, "搜索", "Search"), InputMode::Search, w, cx);
            e.font_size = 12.5;
            e.set_placeholder(tr(zh, "搜索", "Search"));
            e
        });
        let composer_editor = cx.new(|cx| {
            let mut e = Editor::new(
                tr(zh, "继续追问...", "Ask a follow-up..."),
                InputMode::Single,
                w,
                cx,
            );
            e.font_size = 13.0;
            e.set_placeholder(tr(zh, "继续追问...", "Ask a follow-up..."));
            e
        });
        cx.subscribe_in(&composer_editor, w, |this, _, ev: &EditEvent, win, cx| {
            if matches!(ev, EditEvent::Submitted) {
                this.submit_follow_up(win, cx);
            }
        })
        .detach();
        cx.subscribe(&search_editor, |_, _, _: &EditEvent, cx| cx.notify())
            .detach();

        Self {
            chat_idx: 0,
            sidebar_open: true,
            right_open: true,
            right_tab: RightTab::Diff,
            sheet_tab_open: false,
            diff_sub: DiffSubTab::Changes,
            diff_collapsed: false,
            hunk_staged: false,
            runtime_idx: 0,
            whisper_active: false,
            inbox_view: false,
            follow_ups: [Vec::new(), Vec::new(), Vec::new()],
            selected_row: 0,
            sheet_ai_applied: true,
            search_editor,
            composer_editor,
        }
    }

    fn submit_follow_up(&mut self, w: &mut Window, cx: &mut Context<Self>) {
        let zh = is_zh(cx);
        let typed = self.composer_editor.read(cx).value().trim().to_owned();
        let prompt: SharedString = if !typed.is_empty() {
            self.composer_editor
                .update(cx, |e, cx| e.set_value("", w, cx));
            typed.into()
        } else {
            tr(
                zh,
                "运行 cargo test 验证 0 词与 221 词边界断言。",
                "Run cargo test to verify the 0-word and 221-word boundary assertions.",
            )
            .into()
        };
        let agent = RUNTIMES[self.runtime_idx];
        let reply: SharedString = tr(
            zh,
            "已在工作区执行 cargo test reading_time：全部断言通过（0.14s），无警告。",
            "Ran cargo test reading_time in workspace: all assertions passed in 0.14s with zero warnings.",
        )
        .into();
        self.whisper_active = false;
        self.follow_ups[self.chat_idx].push(FollowUpTurn {
            prompt,
            agent,
            reply,
        });
        cx.notify();
    }

    fn runtime_icon(&self, side: f32, ink: Hsla, dark: bool) -> AnyElement {
        match self.runtime_idx {
            0 => codex_mark(side, ink),
            1 => claude_mark(side),
            _ => opencode_mark(side, dark).into_any_element(),
        }
    }

    fn render_sidebar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let side_bg = if dark { rgb(0x1b1b1e) } else { rgb(0xf4f4f5) };
        let border_c = if dark { rgb(0x252529) } else { rgb(0xe4e4e7) };
        let active_bg = if dark { rgb(0x2a2b30) } else { rgb(0xffffff) };
        let hover_bg = if dark { rgb(0x222327) } else { rgb(0xeaecef) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let text = if dark { rgb(0xd4d4d8) } else { rgb(0x3f3f46) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let git_lit = !self.inbox_view && self.right_open && self.right_tab == RightTab::Diff;
        let docs_lit =
            !self.inbox_view && self.right_open && self.right_tab == RightTab::OfficeSheet;

        let nav_row = |id: &'static str, icon: ProIcon, label: &'static str, selected: bool| {
            div()
                .id(id)
                .cursor_pointer()
                .h(px(30.))
                .px(px(9.))
                .rounded(px(8.))
                .bg(if selected {
                    active_bg
                } else {
                    rgba(0x00000000)
                })
                .hover(move |s| if selected { s } else { s.bg(hover_bg) })
                .flex()
                .items_center()
                .gap(px(9.))
                .text_size(px(12.5))
                .text_color(if selected { ink } else { text })
                .child(p_icon(icon, 15., if selected { ink } else { muted }))
                .child(label)
        };

        let query = self.search_editor.read(cx).value().trim().to_lowercase();
        let chats: [(&str, Option<&str>); 3] = [
            ("Reading time", None),
            ("Field guide", Some("27m")),
            ("Release notes", Some("1h")),
        ];

        let mut chat_rows = div().flex().flex_col().gap(px(1.));
        for (idx, (title, age)) in chats.iter().enumerate() {
            if !query.is_empty() && !title.to_lowercase().contains(&query) {
                continue;
            }
            let active = self.chat_idx == idx;
            let row_lit = active && !git_lit && !docs_lit && !self.inbox_view;
            chat_rows = chat_rows.child(
                div()
                    .id(("kw-chat-row", idx))
                    .cursor_pointer()
                    .h(px(30.))
                    .px(px(9.))
                    .rounded(px(8.))
                    .bg(if row_lit { active_bg } else { rgba(0x00000000) })
                    .hover(move |s| if row_lit { s } else { s.bg(hover_bg) })
                    .flex()
                    .items_center()
                    .justify_between()
                    .text_size(px(12.5))
                    .text_color(if active { ink } else { text })
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.chat_idx = idx;
                        v.inbox_view = false;
                        cx.notify();
                    }))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(9.))
                            .child(codex_mark(15., if active { ink } else { text }))
                            .child(*title),
                    )
                    .child(if active {
                        div().size(px(6.)).rounded_full().bg(ink).into_any_element()
                    } else if let Some(t) = age {
                        div()
                            .text_size(px(11.))
                            .text_color(muted)
                            .child(*t)
                            .into_any_element()
                    } else {
                        div().into_any_element()
                    }),
            );
        }

        div()
            .relative()
            .w(px(206.))
            .flex_none()
            .h_full()
            .bg(side_bg)
            .border_r_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            .justify_between()
            .child(kwork_sidebar_crest(dark))
            .child(
                div()
                    .relative()
                    .flex()
                    .flex_col()
                    // Exact KWrok titlebar row (`SidebarLeft`, `ArrowLeft`, `ArrowRight`)
                    .child(
                        div()
                            .h(px(40.))
                            .pl(px(62.))
                            .pr(px(10.))
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .child(
                                div()
                                    .id("kw-sb-toggle")
                                    .cursor_pointer()
                                    .p(px(4.))
                                    .rounded(px(6.))
                                    .hover(move |s| s.bg(hover_bg))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.sidebar_open = !v.sidebar_open;
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::SidebarLeft, 15., muted)),
                            )
                            .child(
                                div()
                                    .id("kw-sb-back")
                                    .cursor_pointer()
                                    .p(px(4.))
                                    .rounded(px(6.))
                                    .hover(move |s| s.bg(hover_bg))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.chat_idx = v.chat_idx.saturating_sub(1);
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::ArrowLeft, 14., muted)),
                            )
                            .child(
                                div()
                                    .id("kw-sb-fwd")
                                    .cursor_pointer()
                                    .p(px(4.))
                                    .rounded(px(6.))
                                    .hover(move |s| s.bg(hover_bg))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.chat_idx = (v.chat_idx + 1).min(2);
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::ArrowRight, 14., muted)),
                            ),
                    )
                    // Search field (`ProIcon::Search` + live `Editor`)
                    .child(
                        div().px(px(8.)).pb(px(4.)).child(
                            div()
                                .id("kw-search-row")
                                .h(px(30.))
                                .px(px(9.))
                                .rounded(px(8.))
                                .flex()
                                .items_center()
                                .gap(px(9.))
                                .cursor(CursorStyle::IBeam)
                                .on_click(cx.listener(|v, _, win, cx| {
                                    v.search_editor.update(cx, |e, cx| e.focus(win, cx));
                                }))
                                .child(p_icon(ProIcon::Search, 15., muted))
                                .child(
                                    div()
                                        .flex_1()
                                        .min_w_0()
                                        .h(px(20.))
                                        .text_color(ink)
                                        .child(self.search_editor.clone()),
                                ),
                        ),
                    )
                    // Primary nav items (1:1 `kwrok-workbench.png`)
                    .child(
                        div()
                            .px(px(8.))
                            .flex()
                            .flex_col()
                            .gap(px(1.))
                            .child(
                                nav_row(
                                    "kw-nav-new",
                                    ProIcon::Plus,
                                    tr(zh, "新建对话", "New chat"),
                                    false,
                                )
                                .on_click(cx.listener(
                                    |v, _, win, cx| {
                                        v.follow_ups[v.chat_idx].clear();
                                        v.inbox_view = false;
                                        v.composer_editor.update(cx, |e, cx| e.focus(win, cx));
                                        cx.notify();
                                    },
                                )),
                            )
                            .child(
                                nav_row(
                                    "kw-nav-inbox",
                                    ProIcon::Inbox,
                                    tr(zh, "收件箱", "Inbox"),
                                    self.inbox_view,
                                )
                                .on_click(cx.listener(
                                    |v, _, _, cx| {
                                        v.inbox_view = !v.inbox_view;
                                        cx.notify();
                                    },
                                )),
                            )
                            .child(
                                nav_row(
                                    "kw-nav-docs",
                                    ProIcon::PageDoc,
                                    tr(zh, "文档", "Documents"),
                                    docs_lit,
                                )
                                .on_click(cx.listener(
                                    |v, _, _, cx| {
                                        v.inbox_view = false;
                                        v.right_open = true;
                                        v.sheet_tab_open = true;
                                        v.right_tab = RightTab::OfficeSheet;
                                        cx.notify();
                                    },
                                )),
                            )
                            .child(
                                nav_row(
                                    "kw-nav-git",
                                    ProIcon::GitBranch,
                                    tr(zh, "Git 变更", "Git changes"),
                                    git_lit,
                                )
                                .on_click(cx.listener(
                                    |v, _, _, cx| {
                                        v.inbox_view = false;
                                        v.right_open = true;
                                        v.right_tab = RightTab::Diff;
                                        cx.notify();
                                    },
                                )),
                            )
                            .child(
                                nav_row(
                                    "kw-nav-more",
                                    ProIcon::MoreHorizontal,
                                    tr(zh, "更多操作", "More actions"),
                                    false,
                                )
                                .on_click(cx.listener(
                                    |v, _, _, cx| {
                                        v.right_open = !v.right_open;
                                        cx.notify();
                                    },
                                )),
                            ),
                    )
                    // Chats section header (`Chats` + `ProIcon::Folder` on right!)
                    .child(
                        div()
                            .mt(px(14.))
                            .px(px(17.))
                            .pb(px(4.))
                            .flex()
                            .items_center()
                            .justify_between()
                            .child(
                                div()
                                    .text_size(px(11.5))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(muted)
                                    .child(tr(zh, "对话", "Chats")),
                            )
                            .child(p_icon(ProIcon::Folder, 14., muted)),
                    )
                    .child(div().px(px(8.)).child(chat_rows)),
            )
            // Bottom Settings row (`ProIcon::Settings` + `Settings`)
            .child(
                div()
                    .id("kw-settings")
                    .cursor_pointer()
                    .relative()
                    .h(px(40.))
                    .px(px(17.))
                    .border_t_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .gap(px(9.))
                    .text_size(px(12.5))
                    .text_color(text)
                    .hover(move |s| s.bg(hover_bg))
                    .on_click(cx.listener(|v, _, _, cx| {
                        v.runtime_idx = (v.runtime_idx + 1) % RUNTIMES.len();
                        cx.notify();
                    }))
                    .child(p_icon(ProIcon::Settings, 15., muted))
                    .child(tr(zh, "设置", "Settings")),
            )
    }

    fn render_chat_stage(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let stage_bg = if dark { rgb(0x0c0c0e) } else { rgb(0xffffff) };
        let bubble_bg = if dark { rgb(0x212125) } else { rgb(0xededf0) };
        let code_bg = if dark { rgb(0x1f2025) } else { rgb(0xf1f3f6) };
        let composer_bg = if dark { rgb(0x161619) } else { rgb(0xf6f6f8) };
        let composer_bd = if dark { rgb(0x2a2a30) } else { rgb(0xdadadd) };
        let hover_bg = if dark { rgb(0x1d1d22) } else { rgb(0xf1f1f4) };
        let ink = if dark { rgb(0xf5f5f7) } else { rgb(0x18181b) };
        let text = if dark { rgb(0xe4e4e7) } else { rgb(0x27272a) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let chat_title = match self.chat_idx {
            0 => "Reading time",
            1 => "Field guide",
            _ => "Release notes",
        };

        let user_prompt = match self.chat_idx {
            0 => tr(
                zh,
                "把阅读时长向上取整到下一分钟。哪怕最短的现场笔记，也至少显示 1 分钟阅读。",
                "Round reading time up to the next minute. Even the shortest field note should show a one-minute read.",
            ),
            1 => tr(
                zh,
                "把现场笔记字数与阅读时长同步进 Notes.xlsx，并核对 0 词笔记的显示。",
                "Sync field-note word counts into Notes.xlsx and verify zero-word notes show 1 min.",
            ),
            _ => tr(
                zh,
                "根据 main 分支最近提交生成桌面工作台更新说明。",
                "Draft the desktop workbench release notes from recent commits on main.",
            ),
        };

        let mut thread = div()
            .flex_1()
            .min_h_0()
            .id("kw-chat-scroll")
            .overflow_y_scroll()
            .px(px(34.))
            .pt(px(18.))
            .pb(px(12.))
            .flex()
            .flex_col()
            .gap(px(18.));

        if self.inbox_view {
            thread = thread.child(
                div()
                    .p(px(12.))
                    .rounded(px(10.))
                    .bg(composer_bg)
                    .border_1()
                    .border_color(composer_bd)
                    .flex()
                    .items_center()
                    .justify_between()
                    .text_size(px(12.))
                    .child(div().text_color(ink).child(tr(
                        zh,
                        "收件箱 · PR #48 reading_time.rs (+13 -1) 等待审阅确认",
                        "Inbox · PR #48 reading_time.rs (+13 -1) ready for review",
                    )))
                    .child(
                        div()
                            .id("kw-inbox-review")
                            .cursor_pointer()
                            .px(px(8.))
                            .py(px(3.))
                            .rounded(px(6.))
                            .bg(rgb(0x3b5bdb))
                            .text_color(rgb(0xffffff))
                            .text_size(px(11.))
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.inbox_view = false;
                                v.right_open = true;
                                v.right_tab = RightTab::Diff;
                                v.diff_sub = DiffSubTab::PullRequest;
                                cx.notify();
                            }))
                            .child(tr(zh, "打开 PR", "Open PR")),
                    ),
            );
        }

        // Right-aligned user bubble (exact `kwrok-workbench.png`!)
        thread = thread.child(
            div().flex().justify_end().child(
                div()
                    .max_w(px(340.))
                    .px(px(14.))
                    .py(px(10.))
                    .rounded(px(12.))
                    .bg(bubble_bg)
                    .text_size(px(12.5))
                    .line_height(px(19.))
                    .text_color(ink)
                    .child(user_prompt),
            ),
        );

        // Agent response body (exact `kwrok-workbench.png`!)
        let agent_turn = if self.chat_idx == 0 {
            div()
                .flex()
                .flex_col()
                .gap(px(10.))
                .child(
                    div()
                        .text_size(px(11.5))
                        .text_color(muted)
                        .child(tr(zh, "用时 12s", "Took 12s")),
                )
                .child(
                    div()
                        .flex()
                        .flex_col()
                        .gap(px(2.))
                        .text_size(px(12.5))
                        .line_height(px(20.))
                        .text_color(text)
                        .child(
                            div()
                                .flex()
                                .flex_wrap()
                                .items_center()
                                .gap(px(4.))
                                .child(tr(
                                    zh,
                                    "已更新",
                                    "Updated the reading-time estimate in",
                                ))
                                .child(
                                    div()
                                        .id("kw-inline-file")
                                        .cursor_pointer()
                                        .px(px(5.))
                                        .py(px(1.))
                                        .rounded(px(4.))
                                        .bg(code_bg)
                                        .font_family("Fira Code")
                                        .text_size(px(11.5))
                                        .line_height(px(16.))
                                        .text_color(ink)
                                        .on_click(cx.listener(|v, _, _, cx| {
                                            v.right_open = true;
                                            v.right_tab = RightTab::Diff;
                                            v.diff_sub = DiffSubTab::Changes;
                                            v.diff_collapsed = false;
                                            cx.notify();
                                        }))
                                        .child("reading_time.rs"),
                                )
                                .child(tr(
                                    zh,
                                    "中的阅读时长估算。短笔记现在保持",
                                    ". Short notes",
                                )),
                        )
                        .child(tr(
                            zh,
                            "1 分钟，较长笔记按每分钟 220 词向上取整。",
                            "now stay at one minute, and longer notes round up at 220 words per minute.",
                        )),
                )
                .child(
                    div()
                        .pt(px(2.))
                        .text_size(px(12.5))
                        .font_weight(FontWeight::BOLD)
                        .text_color(ink)
                        .child(tr(zh, "边界检查", "Boundary checks")),
                )
                .child(
                    div()
                        .pl(px(8.))
                        .flex()
                        .flex_col()
                        .gap(px(5.))
                        .text_size(px(12.5))
                        .text_color(text)
                        .child(tr(zh, "• 空笔记 → 1 min", "• Empty note → 1 min"))
                        .child(tr(zh, "• 220 词 → 1 min", "• 220 words → 1 min"))
                        .child(tr(zh, "• 221 词 → 2 min", "• 221 words → 2 min")),
                )
                .child(
                    div()
                        .pt(px(2.))
                        .text_size(px(12.5))
                        .text_color(text)
                        .child(tr(
                            zh,
                            "新增回归测试已通过。",
                            "The new regression test passes.",
                        )),
                )
        } else if self.chat_idx == 1 {
            div()
                .flex()
                .flex_col()
                .gap(px(8.))
                .child(div().text_size(px(11.5)).text_color(muted).child(tr(zh, "用时 9s", "Took 9s")))
                .child(
                    div()
                        .text_size(px(12.5))
                        .line_height(px(20.))
                        .text_color(text)
                        .child(tr(
                            zh,
                            "已把 5 条采样记录同步至 Notes.xlsx，点击左侧「文档」或右侧「+」即可查看表格公式。",
                            "Synced 5 field records into Notes.xlsx. Click Documents or '+' on the right tab bar to inspect formulas.",
                        )),
                )
        } else {
            div()
                .flex()
                .flex_col()
                .gap(px(8.))
                .child(div().text_size(px(11.5)).text_color(muted).child(tr(zh, "用时 7s", "Took 7s")))
                .child(
                    div()
                        .text_size(px(12.5))
                        .line_height(px(20.))
                        .text_color(text)
                        .child(tr(
                            zh,
                            "已汇总最近 6 次提交：统一多智能体对话、行级 Git Diff 审查与离线语音听写。",
                            "Drafted release notes from the last 6 commits on main.",
                        )),
                )
        };
        thread = thread.child(agent_turn);

        for (f_idx, turn) in self.follow_ups[self.chat_idx].iter().enumerate() {
            thread = thread
                .child(
                    div().flex().justify_end().child(
                        div()
                            .id(("kw-fup-q", f_idx))
                            .max_w(px(340.))
                            .px(px(13.))
                            .py(px(9.))
                            .rounded(px(12.))
                            .bg(bubble_bg)
                            .text_size(px(12.5))
                            .text_color(ink)
                            .child(turn.prompt.clone()),
                    ),
                )
                .child(
                    div()
                        .flex()
                        .flex_col()
                        .gap(px(5.))
                        .child(
                            div()
                                .text_size(px(11.))
                                .text_color(muted)
                                .child(format!("{} · Took 2s", turn.agent)),
                        )
                        .child(
                            div()
                                .text_size(px(12.5))
                                .line_height(px(19.5))
                                .text_color(text)
                                .child(turn.reply.clone()),
                        ),
                );
        }

        div()
            .flex_1()
            .min_w(px(280.))
            .h_full()
            .bg(stage_bg)
            .flex()
            .flex_col()
            .justify_between()
            // Seamless top header (`Field Notes / Reading time` + `Search` & `SidebarRight`)
            .child(
                div()
                    .h(px(40.))
                    .px(px(16.))
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(7.))
                            .text_size(px(12.5))
                            .when(!self.sidebar_open, |d| {
                                d.child(
                                    div()
                                        .id("kw-reopen-sb")
                                        .cursor_pointer()
                                        .p(px(4.))
                                        .rounded(px(5.))
                                        .hover(move |s| s.bg(hover_bg))
                                        .on_click(cx.listener(|v, _, _, cx| {
                                            v.sidebar_open = true;
                                            cx.notify();
                                        }))
                                        .child(p_icon(ProIcon::SidebarLeft, 15., muted)),
                                )
                            })
                            .child(div().text_color(muted).child("Field Notes"))
                            .child(div().text_color(muted.opacity(0.6)).child("/"))
                            .child(
                                div()
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(ink)
                                    .child(chat_title),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(
                                div()
                                    .id("kw-hdr-search")
                                    .cursor_pointer()
                                    .p(px(5.))
                                    .rounded(px(6.))
                                    .hover(move |s| s.bg(hover_bg))
                                    .on_click(cx.listener(|v, _, win, cx| {
                                        v.sidebar_open = true;
                                        v.search_editor.update(cx, |e, cx| e.focus(win, cx));
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::Search, 15., muted)),
                            )
                            .child(
                                div()
                                    .id("kw-hdr-right-pane")
                                    .cursor_pointer()
                                    .p(px(5.))
                                    .rounded(px(6.))
                                    .hover(move |s| s.bg(hover_bg))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.right_open = !v.right_open;
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::SidebarRight, 15., muted)),
                            ),
                    ),
            )
            .child(thread)
            // Exact floating rounded-2xl composer (`kwrok-workbench.png` — NO clutter chips above!)
            .child(
                div()
                    .px(px(28.))
                    .pb(px(16.))
                    .pt(px(4.))
                    .child(
                        div()
                            .id("kw-composer-card")
                            .px(px(14.))
                            .pt(px(12.))
                            .pb(px(10.))
                            .rounded(px(16.))
                            .bg(composer_bg)
                            .border_1()
                            .border_color(if self.whisper_active {
                                rgb(0x4779e9)
                            } else {
                                composer_bd
                            })
                            .flex()
                            .flex_col()
                            .gap(px(18.))
                            .cursor(CursorStyle::IBeam)
                            .on_click(cx.listener(|v, _, win, cx| {
                                v.composer_editor.update(cx, |e, cx| e.focus(win, cx));
                            }))
                            .child(
                                div()
                                    .w_full()
                                    .h(px(22.))
                                    .text_color(ink)
                                    .child(self.composer_editor.clone()),
                            )
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .child(
                                        // Bottom-left: Paperclip + Mic + Context
                                        div()
                                            .flex()
                                            .items_center()
                                            .gap(px(10.))
                                            .child(
                                                div()
                                                    .id("kw-attach")
                                                    .cursor_pointer()
                                                    .p(px(3.))
                                                    .rounded(px(5.))
                                                    .hover(move |s| s.bg(hover_bg))
                                                    .on_click(cx.listener(|v, _, win, cx| {
                                                        v.composer_editor.update(cx, |e, cx| {
                                                            e.set_value(
                                                                "@src/reading_time.rs ",
                                                                win,
                                                                cx,
                                                            );
                                                            e.focus(win, cx);
                                                        });
                                                    }))
                                                    .child(p_icon(ProIcon::Paperclip, 15., muted)),
                                            )
                                            .child(
                                                div()
                                                    .id("kw-mic")
                                                    .cursor_pointer()
                                                    .p(px(3.))
                                                    .rounded(px(5.))
                                                    .hover(move |s| s.bg(hover_bg))
                                                    .on_click(cx.listener(move |v, _, win, cx| {
                                                        v.whisper_active = !v.whisper_active;
                                                        if v.whisper_active {
                                                            v.composer_editor.update(
                                                                cx,
                                                                |e, cx| {
                                                                    e.set_value(
                                                                        tr(
                                                                            zh,
                                                                            "再补一条 440 词等于 2 分钟的断言测试",
                                                                            "Also add an assertion for 440 words -> 2 min",
                                                                        ),
                                                                        win,
                                                                        cx,
                                                                    );
                                                                    e.focus(win, cx);
                                                                },
                                                            );
                                                        }
                                                        cx.notify();
                                                    }))
                                                    .child(p_icon(
                                                        ProIcon::Mic,
                                                        15.,
                                                        if self.whisper_active {
                                                            rgb(0xef4444)
                                                        } else {
                                                            muted
                                                        },
                                                    )),
                                            )
                                            .child(
                                                div()
                                                    .id("kw-ctx-btn")
                                                    .cursor_pointer()
                                                    .text_size(px(12.))
                                                    .text_color(muted)
                                                    .on_click(cx.listener(|v, _, _, cx| {
                                                        v.right_open = true;
                                                        v.right_tab = RightTab::Diff;
                                                        cx.notify();
                                                    }))
                                                    .child(tr(zh, "Context", "Context")),
                                            ),
                                    )
                                    .child(
                                        // Bottom-right: Runtime mark + name, MoreHorizontal, blue ArrowUp circle
                                        div()
                                            .flex()
                                            .items_center()
                                            .gap(px(10.))
                                            .child(
                                                div()
                                                    .id("kw-runtime-btn")
                                                    .cursor_pointer()
                                                    .px(px(6.))
                                                    .py(px(3.))
                                                    .rounded(px(6.))
                                                    .hover(move |s| s.bg(hover_bg))
                                                    .flex()
                                                    .items_center()
                                                    .gap(px(6.))
                                                    .text_size(px(12.))
                                                    .font_weight(FontWeight::MEDIUM)
                                                    .text_color(ink)
                                                    .on_click(cx.listener(|v, _, _, cx| {
                                                        v.runtime_idx =
                                                            (v.runtime_idx + 1) % RUNTIMES.len();
                                                        cx.notify();
                                                    }))
                                                    .child(self.runtime_icon(
                                                        15.,
                                                        ink.into(),
                                                        dark,
                                                    ))
                                                    .child(RUNTIMES[self.runtime_idx]),
                                            )
                                            .child(p_icon(ProIcon::MoreHorizontal, 15., muted))
                                            .child(
                                                div()
                                                    .id("kw-send-btn")
                                                    .debug_selector(|| "kw-send-btn".into())
                                                    .cursor_pointer()
                                                    .size(px(26.))
                                                    .rounded_full()
                                                    .bg(rgb(0x3b5bdb))
                                                    .flex()
                                                    .items_center()
                                                    .justify_center()
                                                    .on_click(cx.listener(|v, _, win, cx| {
                                                        v.submit_follow_up(win, cx);
                                                    }))
                                                    .child(p_icon(
                                                        ProIcon::ArrowUp,
                                                        14.,
                                                        rgb(0xffffff),
                                                    )),
                                            ),
                                    ),
                            ),
                    ),
            )
    }

    fn render_right_inspector(
        &self,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let pane_bg = if dark { rgb(0x09090b) } else { rgb(0xfafafa) };
        let border_c = if dark { rgb(0x1f1f23) } else { rgb(0xe4e4e7) };
        let tab_on = if dark { rgb(0x19191d) } else { rgb(0xffffff) };
        let hover_bg = if dark { rgb(0x16161a) } else { rgb(0xf1f1f4) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let body: AnyElement = match self.right_tab {
            RightTab::Diff => self.render_diff_pane(zh, dark, cx).into_any_element(),
            RightTab::OfficeSheet => self.render_office_pane(zh, dark, cx).into_any_element(),
        };

        let diff_active = self.right_tab == RightTab::Diff;
        let sheet_active = self.right_tab == RightTab::OfficeSheet;

        div()
            .w(px(396.))
            .flex_none()
            .h_full()
            .bg(pane_bg)
            .border_l_1()
            .border_color(border_c)
            .flex()
            .flex_col()
            // Top tab strip (`[± Diff ×]  +` on left, `Expand` + `SidebarRight` on right — exact `kwrok-workbench.png`!)
            .child(
                div()
                    .h(px(40.))
                    .px(px(10.))
                    .border_b_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(
                                div()
                                    .id("kw-rtab-diff")
                                    .cursor_pointer()
                                    .h(px(28.))
                                    .px(px(9.))
                                    .rounded(px(7.))
                                    .bg(if diff_active {
                                        tab_on
                                    } else {
                                        rgba(0x00000000)
                                    })
                                    .border_1()
                                    .border_color(if diff_active {
                                        border_c
                                    } else {
                                        rgba(0x00000000)
                                    })
                                    .flex()
                                    .items_center()
                                    .gap(px(7.))
                                    .text_size(px(12.))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(if diff_active { ink } else { muted })
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.right_tab = RightTab::Diff;
                                        cx.notify();
                                    }))
                                    .child(file_diff_icon(
                                        14.,
                                        if diff_active { ink } else { muted },
                                    ))
                                    .child("Diff")
                                    .child(p_icon(ProIcon::Close, 11., muted)),
                            )
                            .when(self.sheet_tab_open, |row| {
                                row.child(
                                    div()
                                        .id("kw-rtab-sheet-open")
                                        .cursor_pointer()
                                        .h(px(28.))
                                        .px(px(9.))
                                        .rounded(px(7.))
                                        .bg(if sheet_active {
                                            tab_on
                                        } else {
                                            rgba(0x00000000)
                                        })
                                        .border_1()
                                        .border_color(if sheet_active {
                                            border_c
                                        } else {
                                            rgba(0x00000000)
                                        })
                                        .flex()
                                        .items_center()
                                        .gap(px(6.))
                                        .text_size(px(12.))
                                        .text_color(if sheet_active { ink } else { muted })
                                        .on_click(cx.listener(|v, _, _, cx| {
                                            v.right_tab = RightTab::OfficeSheet;
                                            cx.notify();
                                        }))
                                        .child(sheet_icon(13., rgb(0x22c55e)))
                                        .child("Notes.xlsx"),
                                )
                            })
                            .child(
                                div()
                                    .id("kw-rtab-sheet")
                                    .debug_selector(|| "kw-rtab-sheet".into())
                                    .cursor_pointer()
                                    .size(px(26.))
                                    .rounded(px(6.))
                                    .hover(move |s| s.bg(hover_bg))
                                    .flex()
                                    .items_center()
                                    .justify_center()
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.sheet_tab_open = true;
                                        v.right_tab = if v.right_tab == RightTab::Diff {
                                            RightTab::OfficeSheet
                                        } else {
                                            RightTab::Diff
                                        };
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::Plus, 14., muted)),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(div().p(px(5.)).rounded(px(6.)).child(p_icon(
                                ProIcon::Expand,
                                13.,
                                muted,
                            )))
                            .child(
                                div()
                                    .id("kw-close-right")
                                    .cursor_pointer()
                                    .p(px(5.))
                                    .rounded(px(6.))
                                    .hover(move |s| s.bg(hover_bg))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.right_open = false;
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::SidebarRight, 14., muted)),
                            ),
                    ),
            )
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .id("kw-right-scroll")
                    .overflow_y_scroll()
                    .px(px(12.))
                    .py(px(10.))
                    .child(body),
            )
    }

    fn render_diff_pane(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg = if dark { rgb(0x0f1013) } else { rgb(0xffffff) };
        let capsule_bg = if dark { rgb(0x141519) } else { rgb(0xededf0) };
        let pill_on = if dark { rgb(0x25262c) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x22232a) } else { rgb(0xe2e4e9) };
        let hover_bg = if dark { rgb(0x1a1b20) } else { rgb(0xf1f1f4) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xd4d4d8) } else { rgb(0x3f3f46) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let sub_btn = |id: &'static str, tab: DiffSubTab, label: &'static str| {
            let active = self.diff_sub == tab;
            div()
                .id(id)
                .cursor_pointer()
                .px(px(10.))
                .py(px(4.))
                .rounded(px(6.))
                .bg(if active { pill_on } else { rgba(0x00000000) })
                .text_size(px(11.5))
                .font_weight(if active {
                    FontWeight::SEMIBOLD
                } else {
                    FontWeight::NORMAL
                })
                .text_color(if active { ink } else { muted })
                .on_click(cx.listener(move |v, _, _, cx| {
                    v.diff_sub = tab;
                    cx.notify();
                }))
                .child(label)
        };

        let kw_c = if dark { rgb(0xc084fc) } else { rgb(0x7c3aed) };
        let num_c = if dark { rgb(0x60a5fa) } else { rgb(0x2563eb) };
        let attr_c = if dark { rgb(0xcbd5e1) } else { rgb(0x475569) };

        type DiffSpan = (&'static str, u8); // 0 = ink, 1 = keyword, 2 = number, 3 = attr
        let diff_lines: [(&str, &str, &[DiffSpan], i32); 14] = [
            ("5", "-", &[("    words / WORDS_PER_MINUTE", 0)], -1),
            (
                "5",
                "+",
                &[
                    ("    words.div_ceil(WORDS_PER_MINUTE).max(", 0),
                    ("1", 2),
                    (")", 0),
                ],
                1,
            ),
            ("6", "+", &[("}", 0)], 1),
            ("7", "+", &[("", 0)], 1),
            ("8", "+", &[("#[cfg(test)]", 3)], 1),
            ("9", "+", &[("mod", 1), (" tests {", 0)], 1),
            (
                "10",
                "+",
                &[("    ", 0), ("use ", 1), ("super", 1), ("::minutes;", 0)],
                1,
            ),
            ("11", "+", &[("", 0)], 1),
            ("12", "+", &[("    #[test]", 3)], 1),
            (
                "13",
                "+",
                &[("    ", 0), ("fn ", 1), ("counts_partial_minutes() {", 0)],
                1,
            ),
            (
                "14",
                "+",
                &[
                    ("        assert_eq!(minutes(", 0),
                    ("0", 2),
                    ("), ", 0),
                    ("1", 2),
                    (");", 0),
                ],
                1,
            ),
            (
                "15",
                "+",
                &[
                    ("        assert_eq!(minutes(", 0),
                    ("220", 2),
                    ("), ", 0),
                    ("1", 2),
                    (");", 0),
                ],
                1,
            ),
            (
                "16",
                "+",
                &[
                    ("        assert_eq!(minutes(", 0),
                    ("221", 2),
                    ("), ", 0),
                    ("2", 2),
                    (");", 0),
                ],
                1,
            ),
            ("17", "+", &[("    }", 0)], 1),
        ];

        let mut code_box = div()
            .rounded(px(8.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            .child(
                div()
                    .h(px(30.))
                    .px(px(10.))
                    .bg(if dark { rgb(0x141519) } else { rgb(0xf4f4f6) })
                    .border_b_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .font_family("Fira Code")
                    .text_size(px(11.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(p_icon(ProIcon::PageDoc, 13., muted))
                            .child(div().text_color(ink).child("src/reading_time.rs")),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(5.))
                            .child(div().text_color(rgb(0x4ade80)).child("+13"))
                            .child(div().text_color(rgb(0xf87171)).child("-1")),
                    ),
            );

        for (ln, sign, spans, kind) in diff_lines {
            let row_bg = if kind < 0 {
                if dark { rgb(0x2b1518) } else { rgb(0xfee2e2) }
            } else if dark {
                rgb(0x102417)
            } else {
                rgb(0xdcfce7)
            };
            let sign_c = if kind < 0 {
                rgb(0xf87171)
            } else {
                rgb(0x4ade80)
            };
            let mut tok_row = div().flex().items_center();
            for (txt, tag) in spans {
                let c = match *tag {
                    1 => kw_c,
                    2 => num_c,
                    3 => attr_c,
                    _ => ink,
                };
                tok_row = tok_row.child(div().text_color(c).child(*txt));
            }
            code_box = code_box.child(
                div()
                    .px(px(10.))
                    .py(px(1.5))
                    .bg(row_bg)
                    .flex()
                    .items_center()
                    .font_family("Fira Code")
                    .text_size(px(11.))
                    .line_height(px(17.))
                    .child(div().w(px(22.)).flex_none().text_color(muted).child(ln))
                    .child(div().w(px(14.)).flex_none().text_color(sign_c).child(sign))
                    .child(tok_row),
            );
        }

        let sub_content: AnyElement = match self.diff_sub {
            DiffSubTab::Changes => div()
                .rounded(px(10.))
                .bg(card_bg)
                .border_1()
                .border_color(border_c)
                .flex()
                .flex_col()
                .child(
                    div()
                        .id("kw-diff-hdr")
                        .cursor_pointer()
                        .h(px(36.))
                        .px(px(10.))
                        .flex()
                        .items_center()
                        .justify_between()
                        .on_click(cx.listener(|v, _, _, cx| {
                            v.diff_collapsed = !v.diff_collapsed;
                            cx.notify();
                        }))
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(7.))
                                .text_size(px(12.))
                                .child(p_icon(
                                    if self.diff_collapsed {
                                        ProIcon::ChevronRight
                                    } else {
                                        ProIcon::ChevronDown
                                    },
                                    12.,
                                    muted,
                                ))
                                .child(
                                    div()
                                        .size(px(15.))
                                        .rounded(px(3.5))
                                        .border_1()
                                        .border_color(rgb(0xf59e0b))
                                        .flex()
                                        .items_center()
                                        .justify_center()
                                        .font_family("Fira Code")
                                        .text_size(px(10.))
                                        .text_color(rgb(0xf59e0b))
                                        .child("~"),
                                )
                                .child(
                                    div()
                                        .font_weight(FontWeight::SEMIBOLD)
                                        .text_color(ink)
                                        .child("reading_time.rs"),
                                )
                                .child(div().text_color(muted).child("src")),
                        )
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(6.))
                                .font_family("Fira Code")
                                .text_size(px(11.))
                                .child(div().text_color(rgb(0x4ade80)).child("+13"))
                                .child(div().text_color(rgb(0xf87171)).child("-1"))
                                .child(p_icon(ProIcon::ExternalArrow, 12., muted))
                                .child(p_icon(ProIcon::Plus, 12., muted)),
                        ),
                )
                .when(!self.diff_collapsed, |d| {
                    d.child(div().px(px(8.)).pb(px(8.)).child(code_box))
                })
                .into_any_element(),
            DiffSubTab::History => div()
                .p(px(12.))
                .rounded(px(10.))
                .bg(card_bg)
                .border_1()
                .border_color(border_c)
                .flex()
                .flex_col()
                .gap(px(8.))
                .font_family("Fira Code")
                .text_size(px(11.))
                .child(
                    div()
                        .text_color(ink)
                        .child("a84d2c1  fix(notes): ceiling reading_time floor 1m"),
                )
                .child(
                    div()
                        .text_color(sub)
                        .child("593af07  feat(kantor): live xlsx formula sync"),
                )
                .child(
                    div()
                        .text_color(sub)
                        .child("11c08e4  feat(voice): offline whisper.cpp ptt"),
                )
                .into_any_element(),
            DiffSubTab::PullRequest => div()
                .p(px(12.))
                .rounded(px(10.))
                .bg(card_bg)
                .border_1()
                .border_color(border_c)
                .flex()
                .flex_col()
                .gap(px(6.))
                .text_size(px(12.))
                .child(
                    div()
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(ink)
                        .child("PR #48 · Round reading time up to 1 min"),
                )
                .child(div().text_color(rgb(0x4ade80)).child(tr(
                    zh,
                    "✓ CI 2/2 通过 · 可合并至 main",
                    "✓ CI 2/2 green · Ready to merge",
                )))
                .into_any_element(),
            DiffSubTab::Issues => div()
                .p(px(12.))
                .rounded(px(10.))
                .bg(card_bg)
                .border_1()
                .border_color(border_c)
                .flex()
                .flex_col()
                .gap(px(6.))
                .text_size(px(12.))
                .child(
                    div()
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(ink)
                        .child("#19 Short field notes display 0 min read"),
                )
                .child(div().text_color(muted).child(tr(
                    zh,
                    "关联当前补丁，合并后自动关闭。",
                    "Closes automatically when PR #48 merges.",
                )))
                .into_any_element(),
        };

        div()
            .flex()
            .flex_col()
            .gap(px(10.))
            // Capsule tabs + `GitBranch main ChevronDown` (1:1 `kwrok-workbench.png`!)
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(10.))
                    .child(
                        div()
                            .p(px(3.))
                            .rounded(px(8.))
                            .bg(capsule_bg)
                            .flex()
                            .items_center()
                            .gap(px(2.))
                            .child(sub_btn(
                                "kw-dsub-chg",
                                DiffSubTab::Changes,
                                tr(zh, "更改 1", "Changes 1"),
                            ))
                            .child(sub_btn(
                                "kw-dsub-his",
                                DiffSubTab::History,
                                tr(zh, "历史", "History"),
                            ))
                            .child(sub_btn("kw-dsub-pr", DiffSubTab::PullRequest, "PR"))
                            .child(sub_btn(
                                "kw-dsub-iss",
                                DiffSubTab::Issues,
                                tr(zh, "议题", "Issues"),
                            )),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(5.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(sub)
                            .child(p_icon(ProIcon::GitBranch, 13., sub))
                            .child("main")
                            .child(p_icon(ProIcon::ChevronDown, 11., muted)),
                    ),
            )
            // Borderless ghost action row (`Refresh`, `MoreHorizontal`, `Check`, `Draft review` — 1:1 `kwrok-workbench.png`!)
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(10.))
                    .px(px(2.))
                    .child(
                        div()
                            .id("kw-act-refresh")
                            .cursor_pointer()
                            .p(px(4.))
                            .rounded(px(5.))
                            .hover(move |s| s.bg(hover_bg))
                            .on_click(cx.listener(|_, _, _, cx| cx.notify()))
                            .child(p_icon(ProIcon::Refresh, 14., sub)),
                    )
                    .child(p_icon(ProIcon::MoreHorizontal, 14., sub))
                    .child(
                        div()
                            .id("kw-act-stage")
                            .cursor_pointer()
                            .p(px(4.))
                            .rounded(px(5.))
                            .hover(move |s| s.bg(hover_bg))
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.hunk_staged = !v.hunk_staged;
                                cx.notify();
                            }))
                            .child(p_icon(
                                ProIcon::Check,
                                14.,
                                if self.hunk_staged {
                                    rgb(0x4ade80)
                                } else {
                                    sub
                                },
                            )),
                    )
                    .child(
                        div()
                            .id("kw-act-draft-review")
                            .cursor_pointer()
                            .px(px(6.))
                            .py(px(3.))
                            .rounded(px(5.))
                            .hover(move |s| s.bg(hover_bg))
                            .text_size(px(12.))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(if self.hunk_staged {
                                rgb(0x4ade80)
                            } else {
                                ink
                            })
                            .on_click(cx.listener(move |v, _, win, cx| {
                                v.composer_editor.update(cx, |e, cx| {
                                    e.set_value(
                                        tr(
                                            zh,
                                            "请审查 src/reading_time.rs (+13 -1) 的边界测试与取整逻辑",
                                            "Draft a code review for src/reading_time.rs (+13 -1)",
                                        ),
                                        win,
                                        cx,
                                    );
                                    e.focus(win, cx);
                                });
                                cx.notify();
                            }))
                            .child(tr(zh, "起草审查", "Draft review")),
                    ),
            )
            .child(sub_content)
    }

    fn render_office_pane(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg = if dark { rgb(0x101115) } else { rgb(0xffffff) };
        let hdr_bg = if dark { rgb(0x17181e) } else { rgb(0xf4f4f6) };
        let border_c = if dark { rgb(0x23242b) } else { rgb(0xe2e4e9) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };

        let row_num = self.selected_row + 2;
        let formula = if self.sheet_ai_applied {
            format!("=MAX(1, CEILING(C{row_num}/220, 1))")
        } else {
            format!("=INT(C{row_num}/220)")
        };

        let mut grid = div()
            .rounded(px(8.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            .child(
                div()
                    .px(px(10.))
                    .py(px(6.))
                    .bg(hdr_bg)
                    .border_b_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .text_size(px(11.))
                    .text_color(sub)
                    .child(div().w(px(52.)).font_family("Fira Code").child("A · ID"))
                    .child(
                        div()
                            .flex_1()
                            .child(tr(zh, "B · 现场笔记", "B · Field Note")),
                    )
                    .child(div().w(px(58.)).font_family("Fira Code").child("C · Words"))
                    .child(div().w(px(58.)).font_family("Fira Code").child("D · Min")),
            );

        for (idx, r) in SHEET_ROWS.iter().enumerate() {
            let sel = self.selected_row == idx;
            let mins = if self.sheet_ai_applied {
                r.new_min
            } else {
                r.old_min
            };
            grid = grid.child(
                div()
                    .id(("kw-sheet-row", idx))
                    .cursor_pointer()
                    .px(px(10.))
                    .py(px(6.))
                    .bg(if sel {
                        if dark { rgb(0x1c2538) } else { rgb(0xdbeafe) }
                    } else {
                        card_bg
                    })
                    .border_b_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .text_size(px(11.5))
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.selected_row = idx;
                        cx.notify();
                    }))
                    .child(
                        div()
                            .w(px(52.))
                            .font_family("Fira Code")
                            .text_size(px(10.5))
                            .text_color(sub)
                            .child(r.id),
                    )
                    .child(
                        div()
                            .flex_1()
                            .text_color(ink)
                            .child(tr(zh, r.title_zh, r.title_en)),
                    )
                    .child(
                        div()
                            .w(px(58.))
                            .font_family("Fira Code")
                            .text_color(sub)
                            .child(format!("{}", r.words)),
                    )
                    .child(
                        div()
                            .w(px(58.))
                            .font_family("Fira Code")
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(if mins == 0 {
                                rgb(0xf87171)
                            } else {
                                rgb(0x4ade80)
                            })
                            .child(format!("{mins} min")),
                    ),
            );
        }

        div()
            .flex()
            .flex_col()
            .gap(px(10.))
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(ink)
                            .child(sheet_icon(14., rgb(0x22c55e)))
                            .child("Notes.xlsx"),
                    )
                    .child(
                        div()
                            .id("kw-sheet-toggle")
                            .cursor_pointer()
                            .px(px(8.))
                            .py(px(3.))
                            .rounded(px(6.))
                            .bg(rgb(0x3b5bdb))
                            .text_size(px(11.))
                            .text_color(rgb(0xffffff))
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.sheet_ai_applied = !v.sheet_ai_applied;
                                cx.notify();
                            }))
                            .child(if self.sheet_ai_applied {
                                tr(zh, "对比旧公式", "Compare old")
                            } else {
                                tr(zh, "应用新公式", "Apply fix")
                            }),
                    ),
            )
            .child(
                div()
                    .px(px(10.))
                    .py(px(6.))
                    .rounded(px(7.))
                    .bg(hdr_bg)
                    .border_1()
                    .border_color(border_c)
                    .font_family("Fira Code")
                    .text_size(px(11.))
                    .text_color(ink)
                    .child(format!("D{row_num}  fx  {formula}")),
            )
            .child(grid)
    }
}

impl Render for KWorkApp {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = is_zh(cx);
        let dark = is_dark(cx);
        let border_c = if dark { rgb(0x222328) } else { rgb(0xe4e4e7) };

        div()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .when(self.sidebar_open, |d| {
                d.child(self.render_sidebar(zh, dark, cx))
            })
            .child(self.render_chat_stage(zh, dark, cx))
            .when(self.right_open, |d| {
                d.child(self.render_right_inspector(zh, dark, cx))
            })
    }
}
