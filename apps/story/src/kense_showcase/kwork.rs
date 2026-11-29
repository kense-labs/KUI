//! Pixel-accurate interactive KWork (`Kwrok`) Desktop Workbench (`kwrok-workbench.png`)
//! with 1:1 `KarWorkbench` spring pane geometry, sliding selection pills, tactile press physics,
//! popover menus, offline Whisper voice waveform, spring disclosures, and 60fps streaming replies.

use super::{
    icons::{
        claude_mark, codex_mark, file_diff_icon, kwork_sidebar_crest, opencode_mark, p_icon,
        sheet_icon,
    },
    is_dark, is_zh,
    motion::{
        MenuCorner, StreamClock, Tactile, ToastNotice, arrive, live_spinner, menu_option_row,
        morph_toggle_icon, pane_sash, pro_fold, pro_mark_selected, pro_pill_indicator,
        pro_selection_sensor, pro_spring_f32, pro_view_transition_fill, render_toast_notice,
        showcase_menu, voice_waveform,
    },
    tr,
};
use gpui::{prelude::*, *};
use kui::primitives::{
    editor::{EditEvent, Editor, InputMode},
    glyph::Glyph,
    pro_icons::ProIcon,
};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum RightTab {
    Diff,
    OfficeSheet,
    Terminal,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum DiffSubTab {
    Changes,
    History,
    PullRequest,
    Issues,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum ActiveMenu {
    Runtime,
    Branch,
}

#[derive(Clone)]
pub(super) struct FollowUpTurn {
    prompt: SharedString,
    agent: &'static str,
    reply: SharedString,
    stream: StreamClock,
}

pub(super) struct KWorkApp {
    pub(super) chat_idx: usize,
    pub(super) sidebar_open: bool,
    pub(super) right_open: bool,
    dock_wide: bool,
    pub(super) right_tab: RightTab,
    pub(super) sheet_tab_open: bool,
    term_tab_open: bool,
    pub(super) diff_sub: DiffSubTab,
    pub(super) diff_collapsed: bool,
    trace_open: bool,
    pub(super) hunk_staged: bool,
    pub(super) runtime_idx: usize,
    branch_idx: usize,
    active_menu: Option<ActiveMenu>,
    pub(super) whisper_active: bool,
    attachments: Vec<&'static str>,
    pub(super) inbox_view: bool,
    pub(super) follow_ups: [Vec<FollowUpTurn>; 3],
    pub(super) selected_row: usize,
    pub(super) sheet_ai_applied: bool,
    toast: Option<ToastNotice>,
    search_editor: Entity<Editor>,
    composer_editor: Entity<Editor>,
}

const RUNTIMES: [&str; 3] = ["Codex", "Claude Code", "OpenCode"];
const BRANCHES: [&str; 3] = ["main", "feat/reading-time", "release/0.23"];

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
            dock_wide: false,
            right_tab: RightTab::Diff,
            sheet_tab_open: false,
            term_tab_open: false,
            diff_sub: DiffSubTab::Changes,
            diff_collapsed: false,
            trace_open: false,
            hunk_staged: false,
            runtime_idx: 0,
            branch_idx: 0,
            active_menu: None,
            whisper_active: false,
            attachments: Vec::new(),
            inbox_view: false,
            follow_ups: [Vec::new(), Vec::new(), Vec::new()],
            selected_row: 0,
            sheet_ai_applied: true,
            toast: None,
            search_editor,
            composer_editor,
        }
    }

    fn show_toast(&mut self, text: impl Into<SharedString>, warning: bool, cx: &mut Context<Self>) {
        self.toast = Some(ToastNotice::show(text, warning, cx));
        cx.notify();
    }

    fn submit_follow_up(&mut self, w: &mut Window, cx: &mut Context<Self>) {
        let zh = is_zh(cx);
        let typed = self.composer_editor.read(cx).value().trim().to_owned();
        let has_attach = !self.attachments.is_empty();
        let attach_prefix = if has_attach {
            let joined = self.attachments.join(", ");
            self.attachments.clear();
            format!("[{joined}] ")
        } else {
            String::new()
        };
        let prompt: SharedString = if !typed.is_empty() {
            self.composer_editor
                .update(cx, |e, cx| e.set_value("", w, cx));
            format!("{attach_prefix}{typed}").into()
        } else {
            format!(
                "{attach_prefix}{}",
                tr(
                    zh,
                    "运行 cargo test 验证 0 词与 221 词边界断言。",
                    "Run cargo test to verify the 0-word and 221-word boundary assertions.",
                )
            )
            .into()
        };
        let agent = RUNTIMES[self.runtime_idx];
        let reply: SharedString = tr(
            zh,
            "已在工作区执行 cargo test reading_time：3 项边界断言（0 词 → 1 min、220 词 → 1 min、221 词 → 2 min）全部通过（0.14s），零警告。",
            "Ran cargo test reading_time in workspace: all 3 boundary assertions (0 → 1m, 220 → 1m, 221 → 2m) passed in 0.14s with zero warnings.",
        )
        .into();
        self.whisper_active = false;
        self.active_menu = None;
        self.follow_ups[self.chat_idx].push(FollowUpTurn {
            prompt,
            agent,
            reply,
            stream: StreamClock::start(0.24, 95., cx),
        });
        cx.notify();
    }

    fn runtime_mark_for(idx: usize, side: f32, ink: Hsla, dark: bool) -> AnyElement {
        match idx {
            0 => codex_mark(side, ink),
            1 => claude_mark(side),
            _ => opencode_mark(side, dark).into_any_element(),
        }
    }

    fn runtime_icon(&self, side: f32, ink: Hsla, dark: bool) -> AnyElement {
        Self::runtime_mark_for(self.runtime_idx, side, ink, dark)
    }

    fn render_sidebar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let side_bg = if dark { rgb(0x1b1b1e) } else { rgb(0xf4f4f5) };
        let border_c = if dark { rgb(0x252529) } else { rgb(0xe4e4e7) };
        let active_bg: Hsla = if dark {
            rgb(0x2a2b30).into()
        } else {
            rgb(0xffffff).into()
        };
        let hover_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.055)
        } else {
            hsla(0., 0., 0., 0.045)
        };
        let ink: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let text: Hsla = if dark {
            rgb(0xd4d4d8).into()
        } else {
            rgb(0x3f3f46).into()
        };
        let muted: Hsla = if dark {
            rgb(0x8e8e96).into()
        } else {
            rgb(0x71717a).into()
        };
        let pill_border = if dark {
            Some(hsla(0., 0., 1., 0.07))
        } else {
            Some(hsla(0., 0., 0., 0.06))
        };

        let git_lit = !self.inbox_view && self.right_open && self.right_tab == RightTab::Diff;
        let docs_lit =
            !self.inbox_view && self.right_open && self.right_tab == RightTab::OfficeSheet;
        let term_lit = !self.inbox_view && self.right_open && self.right_tab == RightTab::Terminal;

        // Shared sliding pill sensor across primary nav rows
        let nav_sensor = pro_selection_sensor();
        let nav_key = if self.inbox_view {
            "inbox"
        } else if docs_lit {
            "docs"
        } else if git_lit {
            "git"
        } else if term_lit {
            "more"
        } else {
            "chat"
        };

        let nav_item =
            |id: &'static str,
             icon: ProIcon,
             label: &'static str,
             selected: bool,
             sensor: &super::motion::ProSelectionSensor,
             on_press: fn(&mut Self, &mut Window, &mut Context<Self>)| {
                div()
                    .relative()
                    .w_full()
                    .when(selected, |d| d.child(pro_mark_selected(sensor)))
                    .child(
                        Tactile::ghost(id, hover_bg, transparent_black(), dark)
                            .w_full()
                            .h(px(30.))
                            .px(px(9.))
                            .radius(8.)
                            .gap(px(9.))
                            .text_size(px(12.5))
                            .ink(if selected { ink } else { text }, ink)
                            .on_press(cx, on_press)
                            .child(p_icon(icon, 15., if selected { ink } else { muted }))
                            .child(label),
                    )
            };

        // Shared sliding pill sensor across conversation threads
        let chat_sensor = pro_selection_sensor();
        let query = self.search_editor.read(cx).value().trim().to_lowercase();
        let chats: [(&str, Option<&str>); 3] = [
            ("Reading time", None),
            ("Field guide", Some("27m")),
            ("Release notes", Some("1h")),
        ];

        let any_chat_pill = !git_lit && !docs_lit && !term_lit && !self.inbox_view;
        let mut chat_rows =
            div()
                .relative()
                .flex()
                .flex_col()
                .gap(px(1.))
                .when(any_chat_pill, |d| {
                    d.child(pro_pill_indicator(
                        "kw-chat-pill",
                        format!("chat-{}", self.chat_idx),
                        chat_sensor.clone(),
                        8.,
                        active_bg,
                        pill_border,
                        !dark,
                    ))
                });

        for (idx, (title, age)) in chats.iter().enumerate() {
            if !query.is_empty() && !title.to_lowercase().contains(&query) {
                continue;
            }
            let active = self.chat_idx == idx;
            let row_lit = active && any_chat_pill;
            chat_rows = chat_rows.child(
                div()
                    .relative()
                    .w_full()
                    .when(row_lit, |d| d.child(pro_mark_selected(&chat_sensor)))
                    .child(
                        Tactile::ghost(("kw-chat-row", idx), hover_bg, transparent_black(), dark)
                            .w_full()
                            .h(px(30.))
                            .px(px(9.))
                            .radius(8.)
                            .justify_between()
                            .text_size(px(12.5))
                            .ink(if active { ink } else { text }, ink)
                            .on_press(cx, move |v, _, cx| {
                                v.chat_idx = idx;
                                v.inbox_view = false;
                                v.active_menu = None;
                                cx.notify();
                            })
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
                    ),
            );
        }

        let any_nav_pill = self.inbox_view || docs_lit || git_lit || term_lit;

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
                            .gap(px(6.))
                            .child(
                                Tactile::ghost("kw-sb-toggle", hover_bg, hover_bg, dark)
                                    .size(px(26.))
                                    .radius(6.)
                                    .justify_center()
                                    .tip(tr(zh, "收起侧栏", "Collapse sidebar"))
                                    .on_press(cx, |v, _, cx| {
                                        v.sidebar_open = !v.sidebar_open;
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::SidebarLeft, 15., muted)),
                            )
                            .child(
                                Tactile::ghost("kw-sb-back", hover_bg, hover_bg, dark)
                                    .size(px(26.))
                                    .radius(6.)
                                    .justify_center()
                                    .disabled(self.chat_idx == 0)
                                    .tip(tr(zh, "后退", "Back"))
                                    .on_press(cx, |v, _, cx| {
                                        v.chat_idx = v.chat_idx.saturating_sub(1);
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::ArrowLeft, 14., muted)),
                            )
                            .child(
                                Tactile::ghost("kw-sb-fwd", hover_bg, hover_bg, dark)
                                    .size(px(26.))
                                    .radius(6.)
                                    .justify_center()
                                    .disabled(self.chat_idx >= 2)
                                    .tip(tr(zh, "前进", "Forward"))
                                    .on_press(cx, |v, _, cx| {
                                        v.chat_idx = (v.chat_idx + 1).min(2);
                                        cx.notify();
                                    })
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
                                .hover(move |s| s.bg(hover_bg))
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
                    // Primary nav items (1:1 `kwrok-workbench.png` with sliding pill!)
                    .child(
                        div().px(px(8.)).child(
                            div()
                                .relative()
                                .flex()
                                .flex_col()
                                .gap(px(1.))
                                .when(any_nav_pill, |d| {
                                    d.child(pro_pill_indicator(
                                        "kw-nav-pill",
                                        nav_key,
                                        nav_sensor.clone(),
                                        8.,
                                        active_bg,
                                        pill_border,
                                        !dark,
                                    ))
                                })
                                .child(
                                    Tactile::ghost("kw-nav-new", hover_bg, hover_bg, dark)
                                        .w_full()
                                        .h(px(30.))
                                        .px(px(9.))
                                        .radius(8.)
                                        .gap(px(9.))
                                        .text_size(px(12.5))
                                        .ink(text, ink)
                                        .on_press(cx, |v, win, cx| {
                                            let zh = is_zh(cx);
                                            v.follow_ups[v.chat_idx].clear();
                                            v.inbox_view = false;
                                            v.composer_editor.update(cx, |e, cx| e.focus(win, cx));
                                            v.show_toast(
                                                tr(
                                                    zh,
                                                    "已开启新追问上下文",
                                                    "Ready for a fresh follow-up",
                                                ),
                                                false,
                                                cx,
                                            );
                                        })
                                        .child(p_icon(ProIcon::Plus, 15., muted))
                                        .child(tr(zh, "新建对话", "New chat")),
                                )
                                .child(nav_item(
                                    "kw-nav-inbox",
                                    ProIcon::Inbox,
                                    tr(zh, "收件箱", "Inbox"),
                                    self.inbox_view,
                                    &nav_sensor,
                                    |v, _, cx| {
                                        v.inbox_view = !v.inbox_view;
                                        cx.notify();
                                    },
                                ))
                                .child(nav_item(
                                    "kw-nav-docs",
                                    ProIcon::PageDoc,
                                    tr(zh, "文档", "Documents"),
                                    docs_lit,
                                    &nav_sensor,
                                    |v, _, cx| {
                                        v.inbox_view = false;
                                        v.right_open = true;
                                        v.sheet_tab_open = true;
                                        v.right_tab = RightTab::OfficeSheet;
                                        cx.notify();
                                    },
                                ))
                                .child(nav_item(
                                    "kw-nav-git",
                                    ProIcon::GitBranch,
                                    tr(zh, "Git 变更", "Git changes"),
                                    git_lit,
                                    &nav_sensor,
                                    |v, _, cx| {
                                        v.inbox_view = false;
                                        v.right_open = true;
                                        v.right_tab = RightTab::Diff;
                                        cx.notify();
                                    },
                                ))
                                .child(nav_item(
                                    "kw-nav-more",
                                    ProIcon::MoreHorizontal,
                                    tr(zh, "更多操作", "More actions"),
                                    term_lit,
                                    &nav_sensor,
                                    |v, _, cx| {
                                        v.inbox_view = false;
                                        v.right_open = true;
                                        v.term_tab_open = true;
                                        v.right_tab = RightTab::Terminal;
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
                div().border_t_1().border_color(border_c).p(px(4.)).child(
                    Tactile::ghost("kw-settings", hover_bg, hover_bg, dark)
                        .w_full()
                        .h(px(32.))
                        .px(px(13.))
                        .radius(7.)
                        .gap(px(9.))
                        .text_size(px(12.5))
                        .ink(text, ink)
                        .tip(tr(
                            zh,
                            "切换默认智能体运行时",
                            "Cycle default agent runtime",
                        ))
                        .on_press(cx, |v, _, cx| {
                            let zh = is_zh(cx);
                            v.runtime_idx = (v.runtime_idx + 1) % RUNTIMES.len();
                            let rt = RUNTIMES[v.runtime_idx];
                            v.show_toast(
                                if zh {
                                    format!("已切换默认智能体：{rt}")
                                } else {
                                    format!("Default runtime set to {rt}")
                                },
                                false,
                                cx,
                            );
                        })
                        .child(p_icon(ProIcon::Settings, 15., muted))
                        .child(tr(zh, "设置", "Settings")),
                ),
            )
    }

    fn render_chat_stage(
        &self,
        zh: bool,
        dark: bool,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let stage_bg = if dark { rgb(0x0c0c0e) } else { rgb(0xffffff) };
        let bubble_bg = if dark { rgb(0x212125) } else { rgb(0xededf0) };
        let code_bg: Hsla = if dark {
            rgb(0x1f2025).into()
        } else {
            rgb(0xf1f3f6).into()
        };
        let composer_bg = if dark { rgb(0x161619) } else { rgb(0xf6f6f8) };
        let composer_bd = if dark { rgb(0x2a2a30) } else { rgb(0xdadadd) };
        let hover_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.06)
        } else {
            hsla(0., 0., 0., 0.045)
        };
        let ink: Hsla = if dark {
            rgb(0xf5f5f7).into()
        } else {
            rgb(0x18181b).into()
        };
        let text: Hsla = if dark {
            rgb(0xe4e4e7).into()
        } else {
            rgb(0x27272a).into()
        };
        let muted: Hsla = if dark {
            rgb(0x8e8e96).into()
        } else {
            rgb(0x71717a).into()
        };
        let rule_c: Hsla = if dark {
            hsla(0., 0., 1., 0.09)
        } else {
            hsla(0., 0., 0., 0.09)
        };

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

        let mut thread_inner = div().w_full().flex().flex_col().gap(px(18.));

        // Smooth spring fold for Inbox banner (`pro_fold`)
        let inbox_banner = {
            let open_pr = cx.listener(|v, _: &ClickEvent, _, cx| {
                v.inbox_view = false;
                v.right_open = true;
                v.right_tab = RightTab::Diff;
                v.diff_sub = DiffSubTab::PullRequest;
                cx.notify();
            });
            pro_fold("kw-inbox-fold", self.inbox_view, 52., 0., move || {
                div()
                    .mb(px(4.))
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
                            .px(px(9.))
                            .py(px(3.5))
                            .rounded(px(6.))
                            .bg(rgb(0x3b5bdb))
                            .text_color(rgb(0xffffff))
                            .text_size(px(11.))
                            .font_weight(FontWeight::MEDIUM)
                            .on_click(open_pr)
                            .child(tr(zh, "打开 PR", "Open PR")),
                    )
                    .into_any_element()
            })
        };
        thread_inner = thread_inner.child(inbox_banner);

        // Right-aligned user bubble (exact `kwrok-workbench.png`!)
        thread_inner = thread_inner.child(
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

        // Interactive `用时 12s` disclosure (`KarWorkbench::disclosure_line` + `pro_fold`!)
        let took_label = match self.chat_idx {
            0 => tr(zh, "用时 12s", "Took 12s"),
            1 => tr(zh, "用时 9s", "Took 9s"),
            _ => tr(zh, "用时 7s", "Took 7s"),
        };
        let trace_disclosure = div()
            .flex()
            .flex_col()
            .child(
                Tactile::ghost("kw-trace-toggle", hover_bg, hover_bg, dark)
                    .ml(px(-7.))
                    .h(px(24.))
                    .px(px(7.))
                    .radius(6.)
                    .gap(px(5.))
                    .text_size(px(11.5))
                    .ink(muted, text)
                    .tip(tr(
                        zh,
                        "展开/收起智能体执行步骤",
                        "Toggle agent reasoning & tool steps",
                    ))
                    .on_press(cx, |v, _, cx| {
                        v.trace_open = !v.trace_open;
                        cx.notify();
                    })
                    .child(took_label)
                    .child(p_icon(
                        if self.trace_open {
                            ProIcon::ChevronDown
                        } else {
                            ProIcon::ChevronRight
                        },
                        11.,
                        muted.opacity(0.75),
                    )),
            )
            .child(pro_fold(
                "kw-trace-body",
                self.trace_open,
                68.,
                0.,
                move || {
                    div()
                        .pt(px(4.))
                        .pb(px(4.))
                        .ml(px(4.))
                        .pl(px(11.))
                        .border_l_1()
                        .border_color(rule_c)
                        .flex()
                        .flex_col()
                        .gap(px(3.5))
                        .font_family("Fira Code")
                        .text_size(px(11.))
                        .text_color(muted)
                        .child(tr(
                            zh,
                            "✓ 读取 src/reading_time.rs (1..24)",
                            "✓ Read src/reading_time.rs (1..24)",
                        ))
                        .child(tr(
                            zh,
                            "✓ 应用补丁 words.div_ceil(WORDS_PER_MINUTE).max(1)",
                            "✓ Patched words.div_ceil(WORDS_PER_MINUTE).max(1)",
                        ))
                        .child(tr(
                            zh,
                            "✓ cargo test --quiet · 3 passed (0.14s)",
                            "✓ cargo test --quiet · 3 passed (0.14s)",
                        ))
                        .into_any_element()
                },
            ));

        let agent_turn = if self.chat_idx == 0 {
            div()
                .flex()
                .flex_col()
                .gap(px(8.))
                .child(trace_disclosure)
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
                                    Tactile::soft("kw-inline-file", code_bg, ink, dark)
                                        .px(px(5.5))
                                        .py(px(1.))
                                        .radius(4.5)
                                        .font_family("Fira Code")
                                        .text_size(px(11.5))
                                        .line_height(px(16.))
                                        .tip(tr(zh, "在右侧查看 Diff", "Inspect diff on the right"))
                                        .on_press(cx, |v, _, cx| {
                                            let zh = is_zh(cx);
                                            v.right_open = true;
                                            v.right_tab = RightTab::Diff;
                                            v.diff_sub = DiffSubTab::Changes;
                                            v.diff_collapsed = false;
                                            v.show_toast(
                                                tr(
                                                    zh,
                                                    "已定位到 src/reading_time.rs 变更",
                                                    "Focused src/reading_time.rs diff",
                                                ),
                                                false,
                                                cx,
                                            );
                                        })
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
                .child(trace_disclosure)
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
                .child(trace_disclosure)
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
        thread_inner = thread_inner.child(agent_turn);

        // Live 60fps streaming follow-up turns (`arrive` + `StreamClock`!)
        for (f_idx, turn) in self.follow_ups[self.chat_idx].iter().enumerate() {
            let (thinking, shown_text, streaming) = turn.stream.sample(&turn.reply, w, cx);
            let q_bubble = div().flex().justify_end().child(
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
            );
            let a_block = div()
                .flex()
                .flex_col()
                .gap(px(6.))
                .child(
                    div()
                        .flex()
                        .items_center()
                        .gap(px(6.))
                        .text_size(px(11.))
                        .text_color(muted)
                        .when(streaming, |d| {
                            d.child(live_spinner(("kw-fup-spin", f_idx), true, 12., ink))
                        })
                        .child(if thinking {
                            format!(
                                "{} · {}",
                                turn.agent,
                                tr(
                                    zh,
                                    "正在思考并检查工作区…",
                                    "Thinking & inspecting workspace…"
                                )
                            )
                        } else if streaming {
                            format!("{} · {}", turn.agent, tr(zh, "正在生成回复…", "Streaming…"))
                        } else {
                            format!("{} · {}", turn.agent, tr(zh, "用时 1.4s", "Took 1.4s"))
                        }),
                )
                .when(!thinking, |d| {
                    d.child(
                        div()
                            .text_size(px(12.5))
                            .line_height(px(19.5))
                            .text_color(text)
                            .child(shown_text.to_owned()),
                    )
                });

            thread_inner = thread_inner
                .child(arrive(
                    q_bubble,
                    ("kw-arr-q", self.chat_idx * 32 + f_idx),
                    0,
                    4.,
                ))
                .child(arrive(
                    a_block,
                    ("kw-arr-a", self.chat_idx * 32 + f_idx),
                    40,
                    4.,
                ));
        }

        let thread = div()
            .flex_1()
            .min_h_0()
            .id("kw-chat-scroll")
            .overflow_y_scroll()
            .px(px(34.))
            .pt(px(18.))
            .pb(px(12.))
            .child(pro_view_transition_fill(
                "kw-stage-vtx",
                format!("chat-{}", self.chat_idx),
                thread_inner,
            ));

        // Attachment chip tray (`pro_fold` + `arrive`, 1:1 `KarWorkbench::render_attachment_tray`)
        let has_attachments = !self.attachments.is_empty();
        let attach_tray = {
            let weak = cx.weak_entity();
            let mut row = div()
                .pb(px(8.))
                .flex()
                .flex_wrap()
                .items_center()
                .gap(px(6.));
            for (i, &name) in self.attachments.iter().enumerate() {
                let weak_rm = weak.clone();
                let chip = div()
                    .h(px(24.))
                    .pl(px(7.))
                    .pr(px(4.))
                    .rounded(px(6.))
                    .bg(code_bg)
                    .border_1()
                    .border_color(rule_c)
                    .flex()
                    .items_center()
                    .gap(px(5.))
                    .font_family("Fira Code")
                    .text_size(px(11.))
                    .text_color(ink)
                    .child(p_icon(ProIcon::PageDoc, 12., muted))
                    .child(name)
                    .child(
                        div()
                            .id(("kw-rm-att", i))
                            .cursor_pointer()
                            .p(px(2.))
                            .rounded(px(4.))
                            .on_click(move |_, _, cx| {
                                let _ = weak_rm.update(cx, |v, cx| {
                                    v.attachments.retain(|&x| x != name);
                                    cx.notify();
                                });
                            })
                            .child(p_icon(ProIcon::Close, 10., muted)),
                    );
                row = row.child(arrive(chip, ("kw-att-chip", i), 0, 3.));
            }
            let row_el = row.into_any_element();
            pro_fold("kw-attach-fold", has_attachments, 32., 0., move || row_el)
        };

        // Floating runtime selector menu (`Codex` / `Claude Code` / `OpenCode`)
        let rt_menu_open = self.active_menu == Some(ActiveMenu::Runtime);
        let rt_rows: Vec<AnyElement> = RUNTIMES
            .iter()
            .enumerate()
            .map(|(i, &label)| {
                let lead = Self::runtime_mark_for(i, 14., ink, dark);
                menu_option_row(
                    ("kw-rt-opt", i),
                    Some(lead),
                    label,
                    self.runtime_idx == i,
                    dark,
                    cx,
                    move |v, _, cx| {
                        let zh = is_zh(cx);
                        v.runtime_idx = i;
                        v.active_menu = None;
                        v.show_toast(
                            if zh {
                                format!("当前对话智能体：{label}")
                            } else {
                                format!("Switched runtime to {label}")
                            },
                            false,
                            cx,
                        );
                    },
                )
            })
            .collect();
        let rt_popup = showcase_menu(
            "kw-rt-menu",
            rt_menu_open,
            MenuCorner::AboveEnd,
            168.,
            dark,
            rt_rows,
            cx,
            |v, _, cx| {
                v.active_menu = None;
                cx.notify();
            },
        );

        // Right-side composer controls: either live Whisper dictation waveform OR Runtime + Send!
        let right_composer_cluster: AnyElement = if self.whisper_active {
            div()
                .flex()
                .items_center()
                .gap(px(6.))
                .child(voice_waveform("kw-whisper-wave", rgb(0xef4444).into()))
                .child(
                    div()
                        .text_size(px(11.5))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(rgb(0xef4444))
                        .child(tr(zh, "听写中", "Listening")),
                )
                .child(
                    Tactile::ghost("kw-voice-cancel", hover_bg, hover_bg, dark)
                        .size(px(24.))
                        .radius(999.)
                        .justify_center()
                        .tip(tr(zh, "放弃录音", "Discard dictation"))
                        .on_press(cx, |v, win, cx| {
                            v.whisper_active = false;
                            v.composer_editor
                                .update(cx, |e, cx| e.set_value("", win, cx));
                            cx.notify();
                        })
                        .child(p_icon(ProIcon::Close, 13., muted)),
                )
                .child(
                    Tactile::primary(
                        "kw-send-btn",
                        rgb(0x3b5bdb).into(),
                        rgb(0xffffff).into(),
                        dark,
                    )
                    .selector("kw-send-btn")
                    .size(px(26.))
                    .radius(999.)
                    .justify_center()
                    .tip(tr(zh, "确认听写并发送", "Finish dictation & send"))
                    .on_press(cx, |v, win, cx| {
                        v.submit_follow_up(win, cx);
                    })
                    .child(p_icon(ProIcon::Check, 13.5, rgb(0xffffff))),
                )
                .into_any_element()
        } else {
            div()
                .flex()
                .items_center()
                .gap(px(8.))
                .child(
                    div()
                        .relative()
                        .child(
                            Tactile::ghost("kw-runtime-btn", hover_bg, hover_bg, dark)
                                .lit(rt_menu_open)
                                .px(px(6.))
                                .py(px(3.))
                                .radius(6.)
                                .gap(px(6.))
                                .text_size(px(12.))
                                .font_weight(FontWeight::MEDIUM)
                                .ink(ink, ink)
                                .tip(tr(zh, "选择智能体运行时", "Select agent runtime"))
                                .on_press(cx, |v, _, cx| {
                                    v.active_menu = if v.active_menu == Some(ActiveMenu::Runtime) {
                                        None
                                    } else {
                                        Some(ActiveMenu::Runtime)
                                    };
                                    cx.notify();
                                })
                                .child(self.runtime_icon(15., ink, dark))
                                .child(RUNTIMES[self.runtime_idx]),
                        )
                        .child(rt_popup),
                )
                .child(
                    Tactile::ghost("kw-cmp-more", hover_bg, hover_bg, dark)
                        .size(px(24.))
                        .radius(6.)
                        .justify_center()
                        .tip(tr(zh, "清空追问历史", "Reset follow-ups"))
                        .on_press(cx, |v, _, cx| {
                            v.follow_ups[v.chat_idx].clear();
                            cx.notify();
                        })
                        .child(p_icon(ProIcon::MoreHorizontal, 15., muted)),
                )
                .child(
                    Tactile::primary(
                        "kw-send-btn",
                        rgb(0x3b5bdb).into(),
                        rgb(0xffffff).into(),
                        dark,
                    )
                    .selector("kw-send-btn")
                    .size(px(26.))
                    .radius(999.)
                    .justify_center()
                    .tip(tr(zh, "发送追问 (Enter)", "Send follow-up (Enter)"))
                    .on_press(cx, |v, win, cx| {
                        v.submit_follow_up(win, cx);
                    })
                    .child(p_icon(ProIcon::ArrowUp, 14., rgb(0xffffff))),
                )
                .into_any_element()
        };

        div()
            .flex_1()
            .min_w(px(260.))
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
                                    Tactile::ghost("kw-reopen-sb", hover_bg, hover_bg, dark)
                                        .size(px(26.))
                                        .radius(6.)
                                        .justify_center()
                                        .tip(tr(zh, "展开侧栏", "Expand sidebar"))
                                        .on_press(cx, |v, _, cx| {
                                            v.sidebar_open = true;
                                            cx.notify();
                                        })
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
                                Tactile::ghost("kw-hdr-search", hover_bg, hover_bg, dark)
                                    .size(px(28.))
                                    .radius(6.)
                                    .justify_center()
                                    .tip(tr(zh, "搜索对话", "Search threads"))
                                    .on_press(cx, |v, win, cx| {
                                        v.sidebar_open = true;
                                        v.search_editor.update(cx, |e, cx| e.focus(win, cx));
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::Search, 15., muted)),
                            )
                            .child(
                                Tactile::ghost("kw-hdr-right-pane", hover_bg, hover_bg, dark)
                                    .lit(self.right_open)
                                    .size(px(28.))
                                    .radius(6.)
                                    .justify_center()
                                    .tip(tr(zh, "切换右侧面板", "Toggle right dock"))
                                    .on_press(cx, |v, _, cx| {
                                        v.right_open = !v.right_open;
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::SidebarRight, 15., muted)),
                            ),
                    ),
            )
            .child(thread)
            // Exact floating rounded-2xl composer (`kwrok-workbench.png`)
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
                                rgb(0xef4444)
                            } else {
                                composer_bd
                            })
                            .flex()
                            .flex_col()
                            .cursor(CursorStyle::IBeam)
                            .on_click(cx.listener(|v, _, win, cx| {
                                v.composer_editor.update(cx, |e, cx| e.focus(win, cx));
                            }))
                            .child(attach_tray)
                            .child(
                                div()
                                    .w_full()
                                    .h(px(22.))
                                    .mb(px(16.))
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
                                            .gap(px(8.))
                                            .child(
                                                Tactile::ghost("kw-attach", hover_bg, hover_bg, dark)
                                                    .size(px(24.))
                                                    .radius(5.)
                                                    .justify_center()
                                                    .tip(tr(zh, "附加工作区文件", "Attach workspace file"))
                                                    .on_press(cx, |v, win, cx| {
                                                        let candidate = if !v
                                                            .attachments
                                                            .contains(&"src/reading_time.rs")
                                                        {
                                                            "src/reading_time.rs"
                                                        } else {
                                                            "Notes.xlsx"
                                                        };
                                                        if !v.attachments.contains(&candidate) {
                                                            v.attachments.push(candidate);
                                                        }
                                                        v.composer_editor
                                                            .update(cx, |e, cx| e.focus(win, cx));
                                                        cx.notify();
                                                    })
                                                    .child(p_icon(ProIcon::Paperclip, 15., muted)),
                                            )
                                            .child(
                                                Tactile::ghost("kw-mic", hover_bg, hover_bg, dark)
                                                    .lit(self.whisper_active)
                                                    .size(px(24.))
                                                    .radius(5.)
                                                    .justify_center()
                                                    .tip(tr(
                                                        zh,
                                                        "离线 Whisper 语音听写",
                                                        "Offline Whisper dictation",
                                                    ))
                                                    .on_press(cx, move |v, win, cx| {
                                                        v.whisper_active = !v.whisper_active;
                                                        if v.whisper_active {
                                                            v.composer_editor.update(cx, |e, cx| {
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
                                                            });
                                                        }
                                                        cx.notify();
                                                    })
                                                    .child(p_icon(
                                                        ProIcon::Mic,
                                                        15.,
                                                        if self.whisper_active {
                                                            rgb(0xef4444).into()
                                                        } else {
                                                            muted
                                                        },
                                                    )),
                                            )
                                            .child(
                                                Tactile::ghost("kw-ctx-btn", hover_bg, hover_bg, dark)
                                                    .px(px(5.))
                                                    .py(px(2.))
                                                    .radius(5.)
                                                    .text_size(px(12.))
                                                    .ink(muted, ink)
                                                    .tip(tr(zh, "查看当前上下文变更", "Inspect active context diff"))
                                                    .on_press(cx, |v, _, cx| {
                                                        v.right_open = true;
                                                        v.right_tab = RightTab::Diff;
                                                        cx.notify();
                                                    })
                                                    .child("Context"),
                                            ),
                                    )
                                    .child(right_composer_cluster),
                            ),
                    ),
            )
    }

    fn render_right_inspector(
        &self,
        pane_w: f32,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let pane_bg = if dark { rgb(0x09090b) } else { rgb(0xfafafa) };
        let border_c: Hsla = if dark {
            rgb(0x1f1f23).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let tab_on: Hsla = if dark {
            rgb(0x19191d).into()
        } else {
            rgb(0xffffff).into()
        };
        let hover_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.06)
        } else {
            hsla(0., 0., 0., 0.045)
        };
        let ink: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let muted: Hsla = if dark {
            rgb(0x8e8e96).into()
        } else {
            rgb(0x71717a).into()
        };

        let body_key = match self.right_tab {
            RightTab::Diff => format!("diff-{:?}", self.diff_sub),
            RightTab::OfficeSheet => "sheet".to_owned(),
            RightTab::Terminal => "terminal".to_owned(),
        };
        let raw_body: AnyElement = match self.right_tab {
            RightTab::Diff => self.render_diff_pane(zh, dark, cx).into_any_element(),
            RightTab::OfficeSheet => self.render_office_pane(zh, dark, cx).into_any_element(),
            RightTab::Terminal => self.render_terminal_pane(zh, dark, cx).into_any_element(),
        };

        let diff_active = self.right_tab == RightTab::Diff;
        let sheet_active = self.right_tab == RightTab::OfficeSheet;
        let term_active = self.right_tab == RightTab::Terminal;

        let dock_sensor = pro_selection_sensor();
        let dock_key = match self.right_tab {
            RightTab::Diff => "diff",
            RightTab::OfficeSheet => "sheet",
            RightTab::Terminal => "term",
        };

        div()
            .w(px(pane_w))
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
                            .relative()
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(pro_pill_indicator(
                                "kw-dock-tab-pill",
                                dock_key,
                                dock_sensor.clone(),
                                7.,
                                tab_on,
                                Some(border_c),
                                !dark,
                            ))
                            .child(
                                div()
                                    .relative()
                                    .when(diff_active, |d| d.child(pro_mark_selected(&dock_sensor)))
                                    .child(
                                        Tactile::ghost(
                                            "kw-rtab-diff",
                                            hover_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .h(px(28.))
                                        .px(px(9.))
                                        .radius(7.)
                                        .gap(px(7.))
                                        .text_size(px(12.))
                                        .font_weight(FontWeight::MEDIUM)
                                        .ink(if diff_active { ink } else { muted }, ink)
                                        .on_press(cx, |v, _, cx| {
                                            v.right_tab = RightTab::Diff;
                                            cx.notify();
                                        })
                                        .child(file_diff_icon(
                                            14.,
                                            if diff_active { ink } else { muted },
                                        ))
                                        .child("Diff")
                                        .child(p_icon(
                                            ProIcon::Close,
                                            11.,
                                            muted,
                                        )),
                                    ),
                            )
                            .when(self.sheet_tab_open, |row| {
                                row.child(
                                    div()
                                        .relative()
                                        .when(sheet_active, |d| {
                                            d.child(pro_mark_selected(&dock_sensor))
                                        })
                                        .child(
                                            Tactile::ghost(
                                                "kw-rtab-sheet-open",
                                                hover_bg,
                                                transparent_black(),
                                                dark,
                                            )
                                            .h(px(28.))
                                            .px(px(9.))
                                            .radius(7.)
                                            .gap(px(6.))
                                            .text_size(px(12.))
                                            .font_weight(FontWeight::MEDIUM)
                                            .ink(if sheet_active { ink } else { muted }, ink)
                                            .on_press(cx, |v, _, cx| {
                                                v.right_tab = RightTab::OfficeSheet;
                                                cx.notify();
                                            })
                                            .child(sheet_icon(13., rgb(0x22c55e)))
                                            .child("Notes.xlsx"),
                                        ),
                                )
                            })
                            .when(self.term_tab_open, |row| {
                                row.child(
                                    div()
                                        .relative()
                                        .when(term_active, |d| {
                                            d.child(pro_mark_selected(&dock_sensor))
                                        })
                                        .child(
                                            Tactile::ghost(
                                                "kw-rtab-term-open",
                                                hover_bg,
                                                transparent_black(),
                                                dark,
                                            )
                                            .h(px(28.))
                                            .px(px(9.))
                                            .radius(7.)
                                            .gap(px(6.))
                                            .text_size(px(12.))
                                            .font_weight(FontWeight::MEDIUM)
                                            .ink(if term_active { ink } else { muted }, ink)
                                            .on_press(cx, |v, _, cx| {
                                                v.right_tab = RightTab::Terminal;
                                                cx.notify();
                                            })
                                            .child(p_icon(ProIcon::Terminal, 13., muted))
                                            .child(tr(zh, "终端", "Terminal")),
                                        ),
                                )
                            })
                            .child(
                                Tactile::ghost("kw-rtab-sheet", hover_bg, hover_bg, dark)
                                    .selector("kw-rtab-sheet")
                                    .size(px(26.))
                                    .radius(6.)
                                    .justify_center()
                                    .tip(tr(
                                        zh,
                                        "打开 Kantor 表格 / 切换标签",
                                        "Open Notes.xlsx sheet",
                                    ))
                                    .on_press(cx, |v, _, cx| {
                                        v.sheet_tab_open = true;
                                        v.right_tab = if v.right_tab == RightTab::Diff {
                                            RightTab::OfficeSheet
                                        } else {
                                            RightTab::Diff
                                        };
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::Plus, 14., muted)),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(
                                Tactile::ghost("kw-expand-right", hover_bg, hover_bg, dark)
                                    .lit(self.dock_wide)
                                    .size(px(26.))
                                    .radius(6.)
                                    .justify_center()
                                    .tip(if self.dock_wide {
                                        tr(zh, "恢复标准分栏宽度", "Restore standard split")
                                    } else {
                                        tr(zh, "加宽文档审阅分栏", "Widen review pane")
                                    })
                                    .on_press(cx, |v, _, cx| {
                                        v.dock_wide = !v.dock_wide;
                                        if v.dock_wide {
                                            v.sidebar_open = false;
                                        }
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::Expand, 13., muted)),
                            )
                            .child(
                                Tactile::ghost("kw-close-right", hover_bg, hover_bg, dark)
                                    .size(px(26.))
                                    .radius(6.)
                                    .justify_center()
                                    .tip(tr(zh, "收起右侧分栏", "Close right dock"))
                                    .on_press(cx, |v, _, cx| {
                                        v.right_open = false;
                                        cx.notify();
                                    })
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
                    .child(pro_view_transition_fill("kw-right-vtx", body_key, raw_body)),
            )
    }

    fn render_diff_pane(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg: Hsla = if dark {
            rgb(0x0f1013).into()
        } else {
            rgb(0xffffff).into()
        };
        let capsule_bg = if dark { rgb(0x141519) } else { rgb(0xededf0) };
        let pill_on: Hsla = if dark {
            rgb(0x25262c).into()
        } else {
            rgb(0xffffff).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x22232a).into()
        } else {
            rgb(0xe2e4e9).into()
        };
        let hover_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.06)
        } else {
            hsla(0., 0., 0., 0.045)
        };
        let ink: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let sub: Hsla = if dark {
            rgb(0xd4d4d8).into()
        } else {
            rgb(0x3f3f46).into()
        };
        let muted: Hsla = if dark {
            rgb(0x8e8e96).into()
        } else {
            rgb(0x71717a).into()
        };

        // Sliding pill indicator across `Changes 1 / History / PR / Issues`!
        let sub_sensor = pro_selection_sensor();
        let sub_key = match self.diff_sub {
            DiffSubTab::Changes => "chg",
            DiffSubTab::History => "his",
            DiffSubTab::PullRequest => "pr",
            DiffSubTab::Issues => "iss",
        };

        let sub_btn = |id: &'static str,
                       tab: DiffSubTab,
                       label: &'static str,
                       sensor: &super::motion::ProSelectionSensor,
                       cx: &Context<Self>| {
            let active = self.diff_sub == tab;
            div()
                .relative()
                .when(active, |d| d.child(pro_mark_selected(sensor)))
                .child(
                    Tactile::ghost(id, hover_bg, transparent_black(), dark)
                        .px(px(10.))
                        .py(px(4.))
                        .radius(6.)
                        .text_size(px(11.5))
                        .font_weight(if active {
                            FontWeight::SEMIBOLD
                        } else {
                            FontWeight::MEDIUM
                        })
                        .ink(if active { ink } else { muted }, ink)
                        .on_press(cx, move |v, _, cx| {
                            v.diff_sub = tab;
                            v.active_menu = None;
                            cx.notify();
                        })
                        .child(label),
                )
        };

        // Floating branch switcher menu (`main` / `feat/reading-time` / `release/0.23`)
        let br_menu_open = self.active_menu == Some(ActiveMenu::Branch);
        let br_rows: Vec<AnyElement> = BRANCHES
            .iter()
            .enumerate()
            .map(|(i, &b)| {
                menu_option_row(
                    ("kw-br-opt", i),
                    Some(p_icon(ProIcon::GitBranch, 13., muted)),
                    b,
                    self.branch_idx == i,
                    dark,
                    cx,
                    move |v, _, cx| {
                        let zh = is_zh(cx);
                        v.branch_idx = i;
                        v.active_menu = None;
                        v.show_toast(
                            if zh {
                                format!("已切换分支：{b}")
                            } else {
                                format!("Checked out branch {b}")
                            },
                            false,
                            cx,
                        );
                    },
                )
            })
            .collect();
        let br_popup = showcase_menu(
            "kw-br-menu",
            br_menu_open,
            MenuCorner::BelowEnd,
            174.,
            dark,
            br_rows,
            cx,
            |v, _, cx| {
                v.active_menu = None;
                cx.notify();
            },
        );

        let kw_c = if dark { rgb(0xc084fc) } else { rgb(0x7c3aed) };
        let num_c = if dark { rgb(0x60a5fa) } else { rgb(0x2563eb) };
        let attr_c = if dark { rgb(0xcbd5e1) } else { rgb(0x475569) };

        type DiffSpan = (&'static str, u8);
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
                let c: Hsla = match *tag {
                    1 => kw_c.into(),
                    2 => num_c.into(),
                    3 => attr_c.into(),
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
                    Tactile::ghost("kw-diff-hdr", hover_bg, transparent_black(), dark)
                        .w_full()
                        .h(px(36.))
                        .px(px(10.))
                        .radius(9.)
                        .justify_between()
                        .on_press(cx, |v, _, cx| {
                            v.diff_collapsed = !v.diff_collapsed;
                            cx.notify();
                        })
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
                                        .child(if self.hunk_staged { "✓" } else { "~" }),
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
                                .child(morph_toggle_icon(
                                    "kw-hunk-morph",
                                    [Glyph::Plus, Glyph::Check],
                                    self.hunk_staged,
                                    13.,
                                    if self.hunk_staged {
                                        rgb(0x4ade80).into()
                                    } else {
                                        muted
                                    },
                                    card_bg,
                                )),
                        ),
                )
                // Smooth spring height disclosure (`pro_fold`) on diff code hunk!
                .child(pro_fold(
                    "kw-diff-code-fold",
                    !self.diff_collapsed,
                    290.,
                    0.,
                    move || {
                        div()
                            .px(px(8.))
                            .pb(px(8.))
                            .child(code_box)
                            .into_any_element()
                    },
                ))
                .into_any_element(),
            DiffSubTab::History => {
                let commits = [
                    (
                        "a84d2c1",
                        "fix(notes): ceiling reading_time floor 1m",
                        "2m",
                        true,
                    ),
                    (
                        "593af07",
                        "feat(kantor): live xlsx formula sync",
                        "29m",
                        false,
                    ),
                    (
                        "11c08e4",
                        "feat(voice): offline whisper.cpp ptt",
                        "2h",
                        false,
                    ),
                    (
                        "8f204b9",
                        "chore(kar): multi-agent session bridge",
                        "1d",
                        false,
                    ),
                ];
                let mut list = div()
                    .p(px(10.))
                    .rounded(px(10.))
                    .bg(card_bg)
                    .border_1()
                    .border_color(border_c)
                    .flex()
                    .flex_col()
                    .gap(px(2.));
                for (i, (sha, msg, age, head)) in commits.into_iter().enumerate() {
                    list = list.child(
                        Tactile::ghost(("kw-commit-row", i), hover_bg, hover_bg, dark)
                            .w_full()
                            .px(px(8.))
                            .py(px(6.))
                            .radius(7.)
                            .justify_between()
                            .on_press(cx, move |v, _, cx| {
                                v.diff_sub = DiffSubTab::Changes;
                                v.show_toast(format!("Inspecting commit {sha}"), false, cx);
                            })
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(8.))
                                    .min_w_0()
                                    .child(div().size(px(7.)).rounded_full().bg(if head {
                                        rgb(0x3b82f6).into()
                                    } else {
                                        muted
                                    }))
                                    .child(
                                        div()
                                            .font_family("Fira Code")
                                            .text_size(px(10.5))
                                            .text_color(if head { ink } else { muted })
                                            .child(sha),
                                    )
                                    .child(
                                        div()
                                            .min_w_0()
                                            .truncate()
                                            .text_size(px(11.5))
                                            .text_color(if head { ink } else { sub })
                                            .child(msg),
                                    ),
                            )
                            .child(div().text_size(px(10.5)).text_color(muted).child(age)),
                    );
                }
                list.into_any_element()
            }
            DiffSubTab::PullRequest => div()
                .p(px(12.))
                .rounded(px(10.))
                .bg(card_bg)
                .border_1()
                .border_color(border_c)
                .flex()
                .flex_col()
                .gap(px(8.))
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
                .child(
                    div().pt(px(2.)).flex().child(
                        Tactile::primary(
                            "kw-pr-merge",
                            rgb(0x16a34a).into(),
                            rgb(0xffffff).into(),
                            dark,
                        )
                        .h(px(27.))
                        .px(px(10.))
                        .radius(6.)
                        .text_size(px(11.5))
                        .font_weight(FontWeight::MEDIUM)
                        .on_press(cx, |v, _, cx| {
                            let zh = is_zh(cx);
                            v.show_toast(
                                tr(
                                    zh,
                                    "✓ 已合并 PR #48 → main（Squash & Merge）",
                                    "✓ Merged PR #48 → main (Squash & Merge)",
                                ),
                                false,
                                cx,
                            );
                        })
                        .child(tr(zh, "Squash 并合并", "Squash & merge")),
                    ),
                )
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
            // Capsule tabs + `GitBranch main ChevronDown` (1:1 `kwrok-workbench.png` with sliding pill!)
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .gap(px(8.))
                    .child(
                        div()
                            .relative()
                            .p(px(3.))
                            .rounded(px(8.))
                            .bg(capsule_bg)
                            .flex()
                            .items_center()
                            .gap(px(2.))
                            .child(pro_pill_indicator(
                                "kw-dsub-pill",
                                sub_key,
                                sub_sensor.clone(),
                                6.,
                                pill_on,
                                Some(border_c),
                                !dark,
                            ))
                            .child(sub_btn(
                                "kw-dsub-chg",
                                DiffSubTab::Changes,
                                tr(zh, "更改 1", "Changes 1"),
                                &sub_sensor,
                                cx,
                            ))
                            .child(sub_btn(
                                "kw-dsub-his",
                                DiffSubTab::History,
                                tr(zh, "历史", "History"),
                                &sub_sensor,
                                cx,
                            ))
                            .child(sub_btn(
                                "kw-dsub-pr",
                                DiffSubTab::PullRequest,
                                "PR",
                                &sub_sensor,
                                cx,
                            ))
                            .child(sub_btn(
                                "kw-dsub-iss",
                                DiffSubTab::Issues,
                                tr(zh, "议题", "Issues"),
                                &sub_sensor,
                                cx,
                            )),
                    )
                    .child(
                        div()
                            .relative()
                            .child(
                                Tactile::ghost("kw-branch-btn", hover_bg, hover_bg, dark)
                                    .lit(br_menu_open)
                                    .px(px(6.))
                                    .py(px(3.))
                                    .radius(6.)
                                    .gap(px(5.))
                                    .text_size(px(12.))
                                    .font_weight(FontWeight::MEDIUM)
                                    .ink(sub, ink)
                                    .tip(tr(zh, "切换 Git 分支", "Switch Git branch"))
                                    .on_press(cx, |v, _, cx| {
                                        v.active_menu =
                                            if v.active_menu == Some(ActiveMenu::Branch) {
                                                None
                                            } else {
                                                Some(ActiveMenu::Branch)
                                            };
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::GitBranch, 13., sub))
                                    .child(BRANCHES[self.branch_idx])
                                    .child(p_icon(ProIcon::ChevronDown, 11., muted)),
                            )
                            .child(br_popup),
                    ),
            )
            // Borderless ghost action row (`Refresh`, `MoreHorizontal`, `Check`, `Draft review` — 1:1 `kwrok-workbench.png`!)
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .px(px(2.))
                    .child(
                        Tactile::ghost("kw-act-refresh", hover_bg, hover_bg, dark)
                            .size(px(26.))
                            .radius(6.)
                            .justify_center()
                            .tip(tr(zh, "刷新工作树状态", "Refresh working tree"))
                            .on_press(cx, |v, _, cx| {
                                let zh = is_zh(cx);
                                v.diff_collapsed = false;
                                v.show_toast(
                                    tr(zh, "已刷新 Git 工作树（1 个文件改动）", "Refreshed Git status (1 modified)"),
                                    false,
                                    cx,
                                );
                            })
                            .child(p_icon(ProIcon::Refresh, 14., sub)),
                    )
                    .child(
                        Tactile::ghost("kw-act-more", hover_bg, hover_bg, dark)
                            .size(px(26.))
                            .radius(6.)
                            .justify_center()
                            .tip(tr(zh, "折叠/展开全部变更", "Fold / unfold all hunks"))
                            .on_press(cx, |v, _, cx| {
                                v.diff_collapsed = !v.diff_collapsed;
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::MoreHorizontal, 14., sub)),
                    )
                    .child(
                        Tactile::ghost("kw-act-stage", hover_bg, hover_bg, dark)
                            .lit(self.hunk_staged)
                            .size(px(26.))
                            .radius(6.)
                            .justify_center()
                            .tip(if self.hunk_staged {
                                tr(zh, "取消暂存该文件", "Unstage file")
                            } else {
                                tr(zh, "暂存该文件 (git add)", "Stage file (git add)")
                            })
                            .on_press(cx, |v, _, cx| {
                                let zh = is_zh(cx);
                                v.hunk_staged = !v.hunk_staged;
                                let msg = if v.hunk_staged {
                                    tr(zh, "✓ 已暂存 src/reading_time.rs (+13 -1)", "✓ Staged src/reading_time.rs (+13 -1)")
                                } else {
                                    tr(zh, "已取消暂存 src/reading_time.rs", "Unstaged src/reading_time.rs")
                                };
                                v.show_toast(msg, false, cx);
                            })
                            .child(p_icon(
                                ProIcon::Check,
                                14.,
                                if self.hunk_staged {
                                    rgb(0x4ade80).into()
                                } else {
                                    sub
                                },
                            )),
                    )
                    .child(
                        Tactile::ghost("kw-act-draft-review", hover_bg, hover_bg, dark)
                            .px(px(7.))
                            .py(px(3.5))
                            .radius(6.)
                            .text_size(px(12.))
                            .font_weight(FontWeight::MEDIUM)
                            .ink(
                                if self.hunk_staged {
                                    rgb(0x4ade80).into()
                                } else {
                                    ink
                                },
                                ink,
                            )
                            .tip(tr(zh, "由当前智能体对改动起草行级审查", "Stream an AI code review in chat"))
                            .on_press(cx, move |v, win, cx| {
                                let zh = is_zh(cx);
                                let agent = RUNTIMES[v.runtime_idx];
                                v.inbox_view = false;
                                v.follow_ups[v.chat_idx].push(FollowUpTurn {
                                    prompt: tr(
                                        zh,
                                        "起草审查：检查 src/reading_time.rs (+13 -1) 的整数溢出与空笔记边界。",
                                        "Draft review: check src/reading_time.rs (+13 -1) for overflow and empty-note edge cases.",
                                    )
                                    .into(),
                                    agent,
                                    reply: tr(
                                        zh,
                                        "审查结论（LGTM）：`usize::div_ceil(220).max(1)` 无溢出隐患；0、220、221 三个临界点均被 `counts_partial_minutes` 完整覆盖，可直接合并。",
                                        "Review summary (LGTM): `usize::div_ceil(220).max(1)` is overflow-safe on all inputs, and `counts_partial_minutes` covers 0, 220, and 221 words cleanly.",
                                    )
                                    .into(),
                                    stream: StreamClock::start(0.24, 95., cx),
                                });
                                v.composer_editor.update(cx, |e, cx| e.focus(win, cx));
                                cx.notify();
                            })
                            .child(tr(zh, "起草审查", "Draft review")),
                    ),
            )
            .child(sub_content)
    }

    fn render_office_pane(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg: Hsla = if dark {
            rgb(0x101115).into()
        } else {
            rgb(0xffffff).into()
        };
        let hdr_bg = if dark { rgb(0x17181e) } else { rgb(0xf4f4f6) };
        let border_c = if dark { rgb(0x23242b) } else { rgb(0xe2e4e9) };
        let hover_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.05)
        } else {
            hsla(0., 0., 0., 0.035)
        };
        let sel_bg: Hsla = if dark {
            rgb(0x1c2538).into()
        } else {
            rgb(0xdbeafe).into()
        };
        let ink: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let sub: Hsla = if dark {
            rgb(0xa1a1aa).into()
        } else {
            rgb(0x52525b).into()
        };

        let row_num = self.selected_row + 2;
        let formula = if self.sheet_ai_applied {
            format!("=MAX(1, CEILING(C{row_num}/220, 1))")
        } else {
            format!("=INT(C{row_num}/220)")
        };

        let row_sensor = pro_selection_sensor();
        let mut rows_wrap = div().relative().flex().flex_col().child(pro_pill_indicator(
            "kw-sheet-row-pill",
            format!("r-{}", self.selected_row),
            row_sensor.clone(),
            0.,
            sel_bg,
            None,
            false,
        ));

        for (idx, r) in SHEET_ROWS.iter().enumerate() {
            let sel = self.selected_row == idx;
            let mins = if self.sheet_ai_applied {
                r.new_min
            } else {
                r.old_min
            };
            rows_wrap = rows_wrap.child(
                div()
                    .relative()
                    .border_b_1()
                    .border_color(border_c)
                    .when(sel, |d| d.child(pro_mark_selected(&row_sensor)))
                    .child(
                        Tactile::ghost(("kw-sheet-row", idx), hover_bg, transparent_black(), dark)
                            .w_full()
                            .px(px(10.))
                            .py(px(6.))
                            .radius(0.)
                            .text_size(px(11.5))
                            .on_press(cx, move |v, _, cx| {
                                v.selected_row = idx;
                                cx.notify();
                            })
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
                    ),
            );
        }

        let grid = div()
            .rounded(px(8.))
            .bg(card_bg)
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
            )
            .child(rows_wrap);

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
                            .child("Notes.xlsx · Kantor"),
                    )
                    .child(
                        Tactile::primary(
                            "kw-sheet-toggle",
                            rgb(0x3b5bdb).into(),
                            rgb(0xffffff).into(),
                            dark,
                        )
                        .px(px(9.))
                        .py(px(3.5))
                        .radius(6.)
                        .text_size(px(11.))
                        .font_weight(FontWeight::MEDIUM)
                        .on_press(cx, |v, _, cx| {
                            let zh = is_zh(cx);
                            v.sheet_ai_applied = !v.sheet_ai_applied;
                            let msg = if v.sheet_ai_applied {
                                tr(
                                    zh,
                                    "✓ 已同步 CEILING 向上取整公式（5 行）",
                                    "✓ Applied CEILING formula across 5 rows",
                                )
                            } else {
                                tr(
                                    zh,
                                    "已回退至旧公式 INT(C/220) 供对比",
                                    "Reverted to legacy INT(C/220) formula",
                                )
                            };
                            v.show_toast(msg, false, cx);
                        })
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

    fn render_terminal_pane(
        &self,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let bg = if dark { rgb(0x0d0e11) } else { rgb(0x18181b) };
        let border_c = if dark { rgb(0x23242b) } else { rgb(0x27272a) };
        div()
            .p(px(12.))
            .rounded(px(10.))
            .bg(bg)
            .border_1()
            .border_color(border_c)
            .flex()
            .flex_col()
            .gap(px(6.))
            .font_family("Fira Code")
            .text_size(px(11.))
            .text_color(rgb(0xe4e4e7))
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .pb(px(4.))
                    .child(div().text_color(rgb(0xa1a1aa)).child("~/Field-Notes · zsh"))
                    .child(
                        Tactile::primary(
                            "kw-term-rerun",
                            rgb(0x2563eb).into(),
                            rgb(0xffffff).into(),
                            true,
                        )
                        .px(px(8.))
                        .py(px(2.5))
                        .radius(5.)
                        .text_size(px(10.5))
                        .on_press(cx, |v, _, cx| {
                            let zh = is_zh(cx);
                            v.show_toast(
                                tr(
                                    zh,
                                    "✓ cargo test reading_time · 3 passed in 0.14s",
                                    "✓ cargo test reading_time · 3 passed in 0.14s",
                                ),
                                false,
                                cx,
                            );
                        })
                        .child(tr(
                            zh,
                            "▶ 重新运行测试",
                            "▶ Re-run cargo test",
                        )),
                    ),
            )
            .child(
                div()
                    .text_color(rgb(0x93c5fd))
                    .child("$ cargo test reading_time"),
            )
            .child(div().text_color(rgb(0xa1a1aa)).child("running 1 test"))
            .child(
                div()
                    .text_color(rgb(0x4ade80))
                    .child("test reading_time::tests::counts_partial_minutes ... ok"),
            )
            .child(
                div()
                    .text_color(rgb(0xe4e4e7))
                    .child("test result: ok. 1 passed; 0 failed; finished in 0.14s"),
            )
    }
}

impl Render for KWorkApp {
    fn render(&mut self, w: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = is_zh(cx);
        let dark = is_dark(cx);
        let border_c: Hsla = if dark {
            rgb(0x222328).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let grip_c: Hsla = if dark {
            rgb(0xa1a1aa).into()
        } else {
            rgb(0x52525b).into()
        };

        // Smooth critically-damped `0.26s` width springs for Sidebar & Right Dock (`KarWorkbench::SHELL_SETTLE`)
        let sb_target = if self.sidebar_open { 206. } else { 0. };
        let sb_w = pro_spring_f32("kw-sb-width", sb_target, 0.26, w, cx).max(0.);

        let dock_open_w = if self.dock_wide { 500. } else { 396. };
        let dock_target = if self.right_open { dock_open_w } else { 0. };
        let dock_w = pro_spring_f32("kw-dock-width", dock_target, 0.26, w, cx).max(0.);

        let sb_alpha = (sb_w / 206.).clamp(0., 1.);
        let dock_alpha = (dock_w / dock_open_w).clamp(0., 1.);

        div()
            .relative()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .when(sb_w > 0.5, |d| {
                d.child(
                    div()
                        .w(px(sb_w))
                        .h_full()
                        .flex_none()
                        .overflow_hidden()
                        .opacity(sb_alpha)
                        .child(self.render_sidebar(zh, dark, cx)),
                )
                .child(pane_sash(
                    "kw-sash-left",
                    true,
                    transparent_black(),
                    grip_c,
                    tr(zh, "点击折叠侧栏", "Click to fold sidebar"),
                    cx,
                    |v, _, cx| {
                        v.sidebar_open = !v.sidebar_open;
                        cx.notify();
                    },
                ))
            })
            .child(self.render_chat_stage(zh, dark, w, cx))
            .when(dock_w > 0.5, |d| {
                d.child(pane_sash(
                    "kw-sash-right",
                    false,
                    transparent_black(),
                    grip_c,
                    tr(zh, "点击收起右侧分栏", "Click to fold right dock"),
                    cx,
                    |v, _, cx| {
                        v.right_open = !v.right_open;
                        cx.notify();
                    },
                ))
                .child(
                    div()
                        .w(px(dock_w))
                        .h_full()
                        .flex_none()
                        .overflow_hidden()
                        .opacity(dock_alpha)
                        .child(self.render_right_inspector(dock_open_w, zh, dark, cx)),
                )
            })
            .child(render_toast_notice(self.toast.as_ref(), dark, w, cx))
    }
}
