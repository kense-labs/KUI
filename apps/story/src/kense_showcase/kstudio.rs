//! Pixel-accurate interactive KStudio Multi-Machine GPUI Hub (`50-main-overview.png` & `62-entity-session.png`).

use super::{
    icons::{
        box_icon, claude_mark, codex_app_badge, gauge_icon, github_mark, handoff_icon,
        kense_prism_mark, laptop_icon, monitor_icon, opencode_mark, p_icon, power_icon,
        server_icon, spinner_icon, workflow_icon,
    },
    is_dark, is_zh, tr,
};
use gpui::{prelude::*, *};
use kui::primitives::{
    editor::{EditEvent, Editor, InputMode},
    pro_icons::ProIcon,
};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum StudioView {
    Overview,
    Session(usize),
    RuntimeBoxes,
    Runners,
}

#[derive(Clone, Copy)]
enum DeviceKind {
    Monitor,
    Server,
    Laptop,
}

pub(super) struct KStudioApp {
    pub(super) view: StudioView,
    pub(super) alerts_resolved: [bool; 3],
    pub(super) session_logs: [Vec<(SharedString, Option<SharedString>)>; 3],
    pub(super) session_agent: [&'static str; 3],
    pub(super) box_paused: [bool; 3],
    pty_editor: Entity<Editor>,
}

struct MachineSpec {
    name: &'static str,
    os_zh: &'static str,
    os_en: &'static str,
    kind: DeviceKind,
    cpu: u32,
    mem: u32,
    disk_zh: &'static str,
    disk_en: &'static str,
    session_idx: Option<usize>,
}

const MACHINES: [MachineSpec; 6] = [
    MachineSpec {
        name: "Forge",
        os_zh: "macOS 26 · arm64",
        os_en: "macOS 26 · arm64",
        kind: DeviceKind::Monitor,
        cpu: 37,
        mem: 41,
        disk_zh: "1.2 TB",
        disk_en: "1.2 TB",
        session_idx: Some(0),
    },
    MachineSpec {
        name: "sandbox",
        os_zh: "Ubuntu 24.04 · Forge 上的容器",
        os_en: "Ubuntu 24.04 · Container on Forge",
        kind: DeviceKind::Server,
        cpu: 8,
        mem: 14,
        disk_zh: "1.2 TB",
        disk_en: "1.2 TB",
        session_idx: None,
    },
    MachineSpec {
        name: "Orbit",
        os_zh: "macOS 26 · arm64",
        os_en: "macOS 26 · arm64",
        kind: DeviceKind::Monitor,
        cpu: 33,
        mem: 52,
        disk_zh: "203 GB",
        disk_en: "203 GB",
        session_idx: Some(1),
    },
    MachineSpec {
        name: "Beacon",
        os_zh: "Ubuntu 24.04 · x64",
        os_en: "Ubuntu 24.04 · x64",
        kind: DeviceKind::Server,
        cpu: 29,
        mem: 22,
        disk_zh: "1.6 TB",
        disk_en: "1.6 TB",
        session_idx: Some(2),
    },
    MachineSpec {
        name: "win-test",
        os_zh: "Windows 11 · Beacon 上的虚拟机",
        os_en: "Windows 11 · VM on Beacon",
        kind: DeviceKind::Monitor,
        cpu: 1,
        mem: 38,
        disk_zh: "38 GB",
        disk_en: "38 GB",
        session_idx: None,
    },
    MachineSpec {
        name: "Pebble",
        os_zh: "Fedora Linux 42 · x64",
        os_en: "Fedora Linux 42 · x64",
        kind: DeviceKind::Laptop,
        cpu: 2,
        mem: 37,
        disk_zh: "512 GB",
        disk_en: "512 GB",
        session_idx: None,
    },
];

impl KStudioApp {
    pub(super) fn new(w: &mut Window, cx: &mut Context<Self>) -> Self {
        let zh = is_zh(cx);
        let pty_editor = cx.new(|cx| {
            let mut e = Editor::new(
                tr(zh, "输入终端指令...", "Send prompt to remote session..."),
                InputMode::Single,
                w,
                cx,
            );
            e.font_size = 12.0;
            e.set_placeholder(tr(
                zh,
                "输入指令回车发送至远端 PTY...",
                "Type command and press Enter...",
            ));
            e
        });
        cx.subscribe_in(&pty_editor, w, |this, _, ev: &EditEvent, win, cx| {
            if matches!(ev, EditEvent::Submitted)
                && let StudioView::Session(idx) = this.view
            {
                let cmd = this.pty_editor.read(cx).value().trim().to_owned();
                if !cmd.is_empty() {
                    this.pty_editor.update(cx, |e, cx| e.set_value("", win, cx));
                    this.session_logs[idx].push((
                        format!("Bash({cmd})").into(),
                        Some("✓ exit 0 (0.4s)".into()),
                    ));
                    cx.notify();
                }
            }
        })
        .detach();

        Self {
            view: StudioView::Overview,
            alerts_resolved: [false, false, false],
            session_agent: ["Claude Code", "Codex", "OpenCode"],
            session_logs: [
                vec![
                    (
                        "读取(e2e/checkout.spec.ts)".into(),
                        Some("已读取 84 行".into()),
                    ),
                    (
                        "applyCoupon() 目前在税后计算折扣，但测试期望税前计算。我将把折扣步骤移到计税之前。"
                            .into(),
                        None,
                    ),
                    (
                        "更新(src/cart/applyCoupon.ts)".into(),
                        Some("已更新：新增 3 行，删除 2 行".into()),
                    ),
                    (
                        "Bash(npm test -- e2e/checkout.spec.ts)".into(),
                        Some("✓ 12 项通过 (4.1 秒)".into()),
                    ),
                ],
                vec![
                    (
                        "读取(ios/CheckoutViewModel.swift)".into(),
                        Some("已读取 142 行".into()),
                    ),
                    (
                        "等待确认：执行 xcodebuild test -scheme OrbitApp".into(),
                        Some("KSandbox 已隔离 ~/.ssh".into()),
                    ),
                ],
                vec![
                    (
                        "更新(internal/gateway/ratelimit.go)".into(),
                        Some("新增 19 行".into()),
                    ),
                    (
                        "Bash(go test ./internal/gateway/...)".into(),
                        Some("✓ PASS (1.8s)".into()),
                    ),
                ],
            ],
            box_paused: [false, true, false],
            pty_editor,
        }
    }

    fn device_icon(kind: DeviceKind, side: f32, color: Hsla) -> AnyElement {
        match kind {
            DeviceKind::Monitor => monitor_icon(side, color),
            DeviceKind::Server => server_icon(side, color),
            DeviceKind::Laptop => laptop_icon(side, color),
        }
    }

    fn l_branch(border_c: Rgba) -> Div {
        div()
            .w(px(7.))
            .h(px(8.))
            .mb(px(3.))
            .border_l_1()
            .border_b_1()
            .border_color(border_c)
    }

    fn render_titlebar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let bar_bg = if dark { rgb(0x0d0d0f) } else { rgb(0xf4f4f5) };
        let border_c = if dark { rgb(0x1f1f23) } else { rgb(0xe4e4e7) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };
        let dot_c = if dark { rgb(0x343439) } else { rgb(0xd4d4d8) };

        let dot = || div().size(px(10.)).rounded_full().bg(dot_c);

        let crumb: AnyElement = match self.view {
            StudioView::Overview => div()
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(ink)
                .child(tr(zh, "概览", "Overview"))
                .into_any_element(),
            StudioView::Session(idx) => {
                let title = match idx {
                    0 => "Checkout fix",
                    1 => "Codex · ios-app",
                    _ => "OpenCode · api",
                };
                div()
                    .flex()
                    .items_center()
                    .gap(px(5.))
                    .child(div().text_color(muted).child(tr(zh, "会话", "Sessions")))
                    .child(div().text_color(muted).child("›"))
                    .child(
                        div()
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(ink)
                            .child(title),
                    )
                    .into_any_element()
            }
            StudioView::RuntimeBoxes => div()
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(ink)
                .child(tr(zh, "容器与微虚拟机", "Containers & VMs"))
                .into_any_element(),
            StudioView::Runners => div()
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(ink)
                .child(tr(zh, "Runner 任务", "Runner Jobs"))
                .into_any_element(),
        };

        div()
            .h(px(34.))
            .w_full()
            .bg(bar_bg)
            .border_b_1()
            .border_color(border_c)
            .flex()
            .items_center()
            // Left header spanning rail (44px) + sidebar (196px) = 240px (`50-main-overview.png`)
            .child(
                div()
                    .w(px(240.))
                    .h_full()
                    .flex_none()
                    .px(px(12.))
                    .border_r_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .gap(px(14.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(dot())
                            .child(dot())
                            .child(dot()),
                    )
                    .child(
                        div()
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(ink)
                            .child(tr(zh, "开发", "Coding")),
                    ),
            )
            // Main stage breadcrumb toolbar
            .child(
                div()
                    .flex_1()
                    .px(px(12.))
                    .flex()
                    .items_center()
                    .justify_between()
                    .text_size(px(12.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .child(
                                div()
                                    .id("kst-tb-home")
                                    .cursor_pointer()
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.view = StudioView::Overview;
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::SidebarLeft, 14., muted)),
                            )
                            .child(
                                div()
                                    .id("kst-tb-back")
                                    .cursor_pointer()
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.view = StudioView::Overview;
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::ArrowLeft, 13., muted)),
                            )
                            .child(
                                div()
                                    .id("kst-tb-fwd")
                                    .cursor_pointer()
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.view = StudioView::Session(0);
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::ArrowRight, 13., muted)),
                            )
                            .child(crumb),
                    )
                    .child(
                        div()
                            .id("kst-tb-term")
                            .cursor_pointer()
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.view = StudioView::Session(0);
                                cx.notify();
                            }))
                            .child(p_icon(ProIcon::Terminal, 14., muted)),
                    ),
            )
    }

    fn render_activity_bar(&self, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let bg = if dark { rgb(0x0d0d0f) } else { rgb(0xf4f4f5) };
        let border_c = if dark { rgb(0x1f1f23) } else { rgb(0xe4e4e7) };
        let sel_bg = if dark { rgb(0x25252a) } else { rgb(0xe4e4e7) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let main_lit = matches!(self.view, StudioView::Overview | StudioView::Session(_));
        let box_lit = self.view == StudioView::RuntimeBoxes;
        let run_lit = self.view == StudioView::Runners;

        div()
            .w(px(44.))
            .flex_none()
            .h_full()
            .bg(bg)
            .border_r_1()
            .border_color(border_c)
            .py(px(10.))
            .flex()
            .flex_col()
            .items_center()
            .justify_between()
            .child(
                div()
                    .flex()
                    .flex_col()
                    .items_center()
                    .gap(px(8.))
                    .child(
                        div()
                            .id("kst-rail-logo")
                            .cursor_pointer()
                            .pb(px(4.))
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.view = StudioView::Overview;
                                cx.notify();
                            }))
                            .child(kense_prism_mark(20., cx)),
                    )
                    .child(
                        div()
                            .id("kst-rail-term")
                            .cursor_pointer()
                            .size(px(30.))
                            .rounded(px(7.))
                            .bg(if main_lit { sel_bg } else { rgba(0x00000000) })
                            .flex()
                            .items_center()
                            .justify_center()
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.view = StudioView::Overview;
                                cx.notify();
                            }))
                            .child(p_icon(
                                ProIcon::Terminal,
                                15.,
                                if main_lit { ink } else { muted },
                            )),
                    )
                    .child(
                        div()
                            .id("kst-rail-box")
                            .cursor_pointer()
                            .size(px(30.))
                            .rounded(px(7.))
                            .bg(if box_lit { sel_bg } else { rgba(0x00000000) })
                            .flex()
                            .items_center()
                            .justify_center()
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.view = StudioView::RuntimeBoxes;
                                cx.notify();
                            }))
                            .child(box_icon(15., if box_lit { ink } else { muted })),
                    )
                    .child(
                        div()
                            .id("kst-rail-wf")
                            .cursor_pointer()
                            .size(px(30.))
                            .rounded(px(7.))
                            .bg(if run_lit { sel_bg } else { rgba(0x00000000) })
                            .flex()
                            .items_center()
                            .justify_center()
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.view = StudioView::Runners;
                                cx.notify();
                            }))
                            .child(workflow_icon(15., if run_lit { ink } else { muted })),
                    ),
            )
            .child(p_icon(ProIcon::Settings, 15., muted))
    }

    fn render_sidebar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let bg = if dark { rgb(0x121215) } else { rgb(0xf8f8fa) };
        let border_c = if dark { rgb(0x1f1f23) } else { rgb(0xe4e4e7) };
        let guide_c = if dark { rgb(0x27272c) } else { rgb(0xd4d4d8) };
        let act_bg = if dark { rgb(0x242429) } else { rgb(0xe4e4e7) };
        let badge_bg = if dark { rgb(0x232328) } else { rgb(0xe4e4e7) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let text = if dark { rgb(0xd4d4d8) } else { rgb(0x3f3f46) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let row = |id: &'static str,
                   icon: AnyElement,
                   label: &'static str,
                   active: bool,
                   badge: Option<&'static str>,
                   target: StudioView,
                   cx: &mut Context<Self>| {
            div()
                .id(id)
                .cursor_pointer()
                .h(px(26.))
                .px(px(8.))
                .rounded(px(6.))
                .bg(if active { act_bg } else { rgba(0x00000000) })
                .flex()
                .items_center()
                .justify_between()
                .text_size(px(11.5))
                .text_color(if active { ink } else { text })
                .on_click(cx.listener(move |v, _, _, cx| {
                    v.view = target;
                    cx.notify();
                }))
                .child(
                    div()
                        .flex()
                        .items_center()
                        .gap(px(7.))
                        .child(icon)
                        .child(label),
                )
                .when_some(badge, |d, b| {
                    d.child(
                        div()
                            .px(px(5.))
                            .rounded_full()
                            .bg(badge_bg)
                            .text_size(px(10.))
                            .text_color(muted)
                            .child(b),
                    )
                })
        };

        div()
            .w(px(196.))
            .flex_none()
            .h_full()
            .bg(bg)
            .border_r_1()
            .border_color(border_c)
            .id("kst-side-scroll")
            .overflow_y_scroll()
            .p(px(8.))
            .flex()
            .flex_col()
            .gap(px(8.))
            // Group: 总览
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap(px(1.))
                    .child(
                        div()
                            .px(px(8.))
                            .pb(px(2.))
                            .text_size(px(10.))
                            .text_color(muted)
                            .child(tr(zh, "总览", "Overview")),
                    )
                    .child(row(
                        "kst-nav-ov",
                        gauge_icon(
                            13.,
                            if self.view == StudioView::Overview {
                                ink
                            } else {
                                muted
                            },
                        ),
                        tr(zh, "概览", "Overview"),
                        self.view == StudioView::Overview,
                        None,
                        StudioView::Overview,
                        cx,
                    ))
                    .child(row(
                        "kst-nav-usage",
                        gauge_icon(13., muted),
                        tr(zh, "AI 用量", "AI Usage"),
                        false,
                        None,
                        StudioView::Overview,
                        cx,
                    ))
                    .child(row(
                        "kst-nav-logs",
                        p_icon(ProIcon::Activity, 13., muted),
                        tr(zh, "操作记录", "Activity"),
                        false,
                        None,
                        StudioView::Session(0),
                        cx,
                    )),
            )
            // Group: 工作负载
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap(px(1.))
                    .child(
                        div()
                            .px(px(8.))
                            .pb(px(2.))
                            .text_size(px(10.))
                            .text_color(muted)
                            .child(tr(zh, "工作负载", "Workloads")),
                    )
                    .child(row(
                        "kst-nav-runners",
                        workflow_icon(13., muted),
                        tr(zh, "Runner 任务", "Runner Jobs"),
                        self.view == StudioView::Runners,
                        Some("6"),
                        StudioView::Runners,
                        cx,
                    ))
                    .child(row(
                        "kst-nav-agents",
                        box_icon(13., muted),
                        tr(zh, "智能体任务", "Agent Tasks"),
                        false,
                        Some("1"),
                        StudioView::Session(0),
                        cx,
                    ))
                    .child(row(
                        "kst-nav-gh",
                        github_mark(12.5, muted),
                        "GitHub",
                        false,
                        None,
                        StudioView::Runners,
                        cx,
                    )),
            )
            // Group: 执行 (`50-main-overview.png`)
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap(px(1.))
                    .child(
                        div()
                            .px(px(8.))
                            .pb(px(2.))
                            .text_size(px(10.))
                            .text_color(muted)
                            .child(tr(zh, "执行", "Execution")),
                    )
                    .child(row(
                        "kst-nav-batch",
                        p_icon(ProIcon::Bolt, 13., muted),
                        tr(zh, "批量执行", "Batch Run"),
                        false,
                        None,
                        StudioView::Runners,
                        cx,
                    ))
                    .child(row(
                        "kst-nav-cron",
                        p_icon(ProIcon::Clock, 13., muted),
                        tr(zh, "定时任务", "Schedules"),
                        false,
                        None,
                        StudioView::Runners,
                        cx,
                    )),
            )
            // Search box (`搜索` + `/`)
            .child(
                div()
                    .h(px(26.))
                    .px(px(8.))
                    .rounded(px(6.))
                    .bg(if dark { rgb(0x0a0a0c) } else { rgb(0xffffff) })
                    .border_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .text_size(px(11.))
                    .text_color(muted)
                    .child(tr(zh, "搜索", "Search"))
                    .child(
                        div()
                            .px(px(4.))
                            .rounded(px(3.))
                            .bg(badge_bg)
                            .font_family("Fira Code")
                            .text_size(px(9.5))
                            .child("/"),
                    ),
            )
            // Group: 机器 9 (`50-main-overview.png` exact tree!)
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap(px(4.))
                    .child(
                        div()
                            .px(px(6.))
                            .flex()
                            .items_center()
                            .justify_between()
                            .text_size(px(10.5))
                            .text_color(muted)
                            .child(tr(zh, "机器 9", "Machines 9"))
                            .child(p_icon(ProIcon::Plus, 11., muted)),
                    )
                    // Forge + children
                    .child(
                        div()
                            .px(px(4.))
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(monitor_icon(13., muted))
                            .child(div().size(px(5.)).rounded_full().bg(rgb(0x4ade80)))
                            .child(
                                div()
                                    .text_size(px(11.5))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(ink)
                                    .child("Forge"),
                            ),
                    )
                    .child(
                        div()
                            .ml(px(10.))
                            .pl(px(7.))
                            .border_l_1()
                            .border_color(guide_c)
                            .flex()
                            .flex_col()
                            .gap(px(2.))
                            .child(
                                div()
                                    .id("kst-tree-s0")
                                    .debug_selector(|| "kst-tree-s0".into())
                                    .cursor_pointer()
                                    .px(px(6.))
                                    .py(px(3.))
                                    .rounded(px(5.))
                                    .bg(if self.view == StudioView::Session(0) {
                                        act_bg
                                    } else {
                                        rgba(0x00000000)
                                    })
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(11.))
                                    .text_color(ink)
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.view = StudioView::Session(0);
                                        cx.notify();
                                    }))
                                    .child(
                                        div()
                                            .flex()
                                            .items_center()
                                            .gap(px(5.))
                                            .child(claude_mark(12.))
                                            .child("Checkout fix"),
                                    )
                                    .child(spinner_icon(10.5, muted)),
                            )
                            .child(
                                div()
                                    .px(px(6.))
                                    .py(px(2.))
                                    .flex()
                                    .items_center()
                                    .gap(px(5.))
                                    .text_size(px(11.))
                                    .text_color(muted)
                                    .child(p_icon(ProIcon::Terminal, 11.5, muted))
                                    .child("Shell · checkout"),
                            )
                            .child(
                                div()
                                    .px(px(6.))
                                    .py(px(2.))
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(10.5))
                                    .text_color(muted)
                                    .child("sandbox")
                                    .child(tr(zh, "容器", "Box")),
                            ),
                    )
                    // Orbit + children
                    .child(
                        div()
                            .pt(px(2.))
                            .px(px(4.))
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(monitor_icon(13., muted))
                            .child(div().size(px(5.)).rounded_full().bg(rgb(0x4ade80)))
                            .child(
                                div()
                                    .text_size(px(11.5))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(ink)
                                    .child("Orbit"),
                            ),
                    )
                    .child(
                        div()
                            .ml(px(10.))
                            .pl(px(7.))
                            .border_l_1()
                            .border_color(guide_c)
                            .child(
                                div()
                                    .id("kst-tree-s1")
                                    .cursor_pointer()
                                    .px(px(6.))
                                    .py(px(3.))
                                    .rounded(px(5.))
                                    .bg(if self.view == StudioView::Session(1) {
                                        act_bg
                                    } else {
                                        rgba(0x00000000)
                                    })
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(11.))
                                    .text_color(ink)
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.view = StudioView::Session(1);
                                        cx.notify();
                                    }))
                                    .child(
                                        div()
                                            .flex()
                                            .items_center()
                                            .gap(px(5.))
                                            .child(codex_app_badge(12.))
                                            .child("Codex · ios-app"),
                                    )
                                    .child(div().size(px(5.)).rounded_full().bg(ink)),
                            ),
                    )
                    // Beacon + children
                    .child(
                        div()
                            .pt(px(2.))
                            .px(px(4.))
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(server_icon(13., muted))
                            .child(div().size(px(5.)).rounded_full().bg(rgb(0x4ade80)))
                            .child(
                                div()
                                    .text_size(px(11.5))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(ink)
                                    .child("Beacon"),
                            ),
                    )
                    .child(
                        div()
                            .ml(px(10.))
                            .pl(px(7.))
                            .border_l_1()
                            .border_color(guide_c)
                            .child(
                                div()
                                    .id("kst-tree-s2")
                                    .cursor_pointer()
                                    .px(px(6.))
                                    .py(px(3.))
                                    .rounded(px(5.))
                                    .bg(if self.view == StudioView::Session(2) {
                                        act_bg
                                    } else {
                                        rgba(0x00000000)
                                    })
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(11.))
                                    .text_color(ink)
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.view = StudioView::Session(2);
                                        cx.notify();
                                    }))
                                    .child(
                                        div()
                                            .flex()
                                            .items_center()
                                            .gap(px(5.))
                                            .child(opencode_mark(11., dark))
                                            .child("OpenCode · api"),
                                    )
                                    .child(spinner_icon(10.5, muted)),
                            ),
                    ),
            )
    }

    fn render_machine_card(
        &self,
        m_idx: usize,
        m: &MachineSpec,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> Div {
        let card_bg = if dark { rgb(0x121215) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x222227) } else { rgb(0xe4e4e7) };
        let track_c = if dark { rgb(0x26262c) } else { rgb(0xe4e4e7) };
        let bar_fill = if dark { rgb(0xe4e4e7) } else { rgb(0x18181b) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let target_session = m.session_idx.unwrap_or(0);

        let body: Div = match m_idx {
            0 => div()
                .h(px(56.))
                .flex()
                .flex_col()
                .gap(px(4.))
                .text_size(px(11.))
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
                                .text_color(ink)
                                .child(claude_mark(12.))
                                .child("Checkout fix"),
                        )
                        .child(
                            div()
                                .text_color(sub)
                                .child(tr(zh, "正在工作...", "Working...")),
                        ),
                )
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
                                .text_color(sub)
                                .child(p_icon(ProIcon::Terminal, 11.5, muted))
                                .child("Shell · checkout"),
                        )
                        .child(div().text_color(muted).child(tr(zh, "空闲", "Idle"))),
                )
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
                                .text_color(sub)
                                .child(workflow_icon(11.5, muted))
                                .child(tr(zh, "3 个 Runner", "3 runners")),
                        )
                        .child(div().text_color(sub).child(tr(zh, "2 个忙碌", "2 busy"))),
                ),
            2 => div()
                .h(px(56.))
                .flex()
                .flex_col()
                .gap(px(4.))
                .text_size(px(11.))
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
                                .text_color(ink)
                                .child(codex_app_badge(12.))
                                .child("Codex · ios-app"),
                        )
                        .child(div().text_color(rgb(0xfbbf24)).child(tr(
                            zh,
                            "等待你处理",
                            "Waiting for you",
                        ))),
                )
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
                                .text_color(sub)
                                .child(workflow_icon(11.5, muted))
                                .child(tr(zh, "2 个 Runner", "2 runners")),
                        )
                        .child(div().text_color(sub).child(tr(zh, "1 个忙碌", "1 busy"))),
                ),
            3 => div()
                .h(px(56.))
                .flex()
                .flex_col()
                .gap(px(4.))
                .text_size(px(11.))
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
                                .text_color(ink)
                                .child(opencode_mark(11., dark))
                                .child("OpenCode · api"),
                        )
                        .child(
                            div()
                                .text_color(sub)
                                .child(tr(zh, "正在工作...", "Working...")),
                        ),
                )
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
                                .text_color(ink)
                                .child(claude_mark(12.))
                                .child("Add rate limit headers"),
                        )
                        .child(
                            div()
                                .text_color(sub)
                                .child(tr(zh, "正在工作...", "Working...")),
                        ),
                )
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
                                .text_color(sub)
                                .child(workflow_icon(11.5, muted))
                                .child(tr(zh, "1 个 Runner", "1 runner")),
                        )
                        .child(div().text_color(sub).child(tr(zh, "1 个忙碌", "1 busy"))),
                ),
            5 => div().h(px(56.)).flex().flex_col().text_size(px(11.)).child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .text_color(sub)
                            .child(workflow_icon(11.5, muted))
                            .child(tr(zh, "1 个 Runner", "1 runner")),
                    )
                    .child(div().text_color(muted).child(tr(zh, "空闲", "Idle"))),
            ),
            _ => div()
                .h(px(56.))
                .text_size(px(11.))
                .text_color(muted)
                .child(tr(
                    zh,
                    "暂无运行项。可在此启动智能体。",
                    "No active sessions. Click to launch.",
                )),
        };

        let meter = |lbl: String, val: String, ratio: f32| {
            div()
                .flex_1()
                .min_w_0()
                .flex()
                .flex_col()
                .gap(px(4.))
                .child(
                    div()
                        .flex()
                        .items_center()
                        .justify_between()
                        .text_size(px(9.5))
                        .child(div().text_color(muted).child(lbl))
                        .child(div().font_family("Fira Code").text_color(sub).child(val)),
                )
                .child(
                    div()
                        .w_full()
                        .h(px(2.5))
                        .rounded_full()
                        .bg(track_c)
                        .overflow_hidden()
                        .child(
                            div()
                                .h_full()
                                .w(relative(ratio.clamp(0.05, 1.0)))
                                .bg(bar_fill),
                        ),
                )
        };

        div()
            .flex_1()
            .min_w_0()
            .p(px(12.))
            .rounded(px(8.))
            .bg(card_bg)
            .border_1()
            .border_color(border_c)
            .flex()
            .flex_col()
            .gap(px(10.))
            .child(
                div()
                    .id(("kst-mcard", m_idx))
                    .cursor_pointer()
                    .flex()
                    .flex_col()
                    .gap(px(10.))
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.view = StudioView::Session(target_session);
                        cx.notify();
                    }))
                    // Header: Monitor/Server/Laptop icon + Name + OS + green Online dot
                    .child(
                        div()
                            .flex()
                            .items_start()
                            .justify_between()
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(8.))
                                    .child(Self::device_icon(m.kind, 18., sub.into()))
                                    .child(
                                        div()
                                            .flex()
                                            .flex_col()
                                            .child(
                                                div()
                                                    .text_size(px(12.5))
                                                    .font_weight(FontWeight::BOLD)
                                                    .text_color(ink)
                                                    .child(m.name),
                                            )
                                            .child(
                                                div()
                                                    .text_size(px(10.5))
                                                    .text_color(muted)
                                                    .child(tr(zh, m.os_zh, m.os_en)),
                                            ),
                                    ),
                            )
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(5.))
                                    .text_size(px(10.5))
                                    .text_color(sub)
                                    .child(div().size(px(6.)).rounded_full().bg(rgb(0x4ade80)))
                                    .child(tr(zh, "在线", "Online")),
                            ),
                    )
                    .child(body)
                    // 3 side-by-side CPU / Memory / Disk meters (`50-main-overview.png`)
                    .child(
                        div()
                            .pt(px(2.))
                            .flex()
                            .items_center()
                            .gap(px(8.))
                            .child(meter(
                                "CPU".into(),
                                format!("{}%", m.cpu),
                                m.cpu as f32 / 100.0,
                            ))
                            .child(meter(
                                tr(zh, "内存", "RAM").into(),
                                format!("{}%", m.mem),
                                m.mem as f32 / 100.0,
                            ))
                            .child(meter(
                                tr(zh, "磁盘", "Disk").into(),
                                tr(zh, m.disk_zh, m.disk_en).into(),
                                0.36,
                            )),
                    ),
            )
    }

    fn render_overview(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg = if dark { rgb(0x121215) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x222227) } else { rgb(0xe4e4e7) };
        let div_c = if dark { rgb(0x1c1c21) } else { rgb(0xededf0) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let alerts = [
            (
                tr(zh, "forge-03 已离线", "forge-03 is offline"),
                tr(
                    zh,
                    "forge-03 已安装但未运行。",
                    "forge-03 is installed on Forge, not running.",
                ),
                tr(zh, "查看 Runner", "Inspect runner"),
            ),
            (
                tr(
                    zh,
                    "“train (small)”找不到可用的 Runner",
                    "\"train (small)\" has no matching runner",
                ),
                tr(
                    zh,
                    "已在 acme/models 中排队 6 分钟。没有 Runner 带有 gpu 标签。",
                    "Queued 6m in acme/models. No online runner has the gpu label.",
                ),
                tr(zh, "查看队列", "View queue"),
            ),
            (
                tr(zh, "Vault 的磁盘空间不足", "Vault is low on disk space"),
                tr(
                    zh,
                    "磁盘空间不足：总容量 4.0 TB，剩余 41 GB。Runner 缓存会随时间增长。",
                    "Low disk space: 41 GB free of 4.0 TB.",
                ),
                tr(zh, "查看机器", "Inspect host"),
            ),
        ];

        let mut alert_card = div()
            .rounded(px(8.))
            .bg(card_bg)
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col();

        for (idx, (title, detail, action_lbl)) in alerts.iter().enumerate() {
            let resolved = self.alerts_resolved[idx];
            alert_card = alert_card.child(
                div()
                    .px(px(14.))
                    .py(px(8.))
                    .border_b_1()
                    .border_color(div_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .gap(px(10.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .child(p_icon(
                                if resolved {
                                    ProIcon::Check
                                } else {
                                    ProIcon::AlertTriangle
                                },
                                14.,
                                if resolved {
                                    rgb(0x4ade80)
                                } else {
                                    rgb(0xfbbf24)
                                },
                            ))
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .child(
                                        div()
                                            .text_size(px(12.))
                                            .font_weight(FontWeight::MEDIUM)
                                            .text_color(ink)
                                            .child(*title),
                                    )
                                    .child(
                                        div().text_size(px(11.)).text_color(muted).child(*detail),
                                    ),
                            ),
                    )
                    .child(
                        div()
                            .id(("kst-alert-act", idx))
                            .cursor_pointer()
                            .text_size(px(11.5))
                            .text_color(if resolved { rgb(0x4ade80) } else { sub })
                            .on_click(cx.listener(move |v, _, _, cx| {
                                v.alerts_resolved[idx] = !v.alerts_resolved[idx];
                                cx.notify();
                            }))
                            .child(if resolved {
                                tr(zh, "已处理", "Resolved")
                            } else {
                                *action_lbl
                            }),
                    ),
            );
        }
        alert_card = alert_card.child(
            div()
                .px(px(14.))
                .py(px(6.))
                .text_size(px(11.))
                .text_color(sub)
                .child(tr(zh, "显示另外 2 项", "Show 2 more")),
        );

        // Exact 3-column × 2-row Machine Grid (`50-main-overview.png`)!
        let row1 = div()
            .flex()
            .gap(px(10.))
            .child(self.render_machine_card(0, &MACHINES[0], zh, dark, cx))
            .child(self.render_machine_card(1, &MACHINES[1], zh, dark, cx))
            .child(self.render_machine_card(2, &MACHINES[2], zh, dark, cx));
        let row2 = div()
            .flex()
            .gap(px(10.))
            .child(self.render_machine_card(3, &MACHINES[3], zh, dark, cx))
            .child(self.render_machine_card(4, &MACHINES[4], zh, dark, cx))
            .child(self.render_machine_card(5, &MACHINES[5], zh, dark, cx));

        div()
            .flex()
            .flex_col()
            .gap(px(12.))
            // Header: `早上好` + `[>_ 新建会话]` solid white button (`50-main-overview.png`)
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap(px(2.))
                            .child(
                                div()
                                    .text_size(px(20.))
                                    .font_weight(FontWeight::BOLD)
                                    .text_color(ink)
                                    .child(tr(zh, "早上好", "Good morning")),
                            )
                            .child(
                                div()
                                    .text_size(px(11.5))
                                    .text_color(sub)
                                    .child(tr(
                                        zh,
                                        "9 台机器 · 8 台在线 · 3 个智能体正在工作 · 1 项等待你处理 · 8 个 Runner 中 4 个忙碌",
                                        "9 machines · 8 online · 3 agents working · 1 waiting for you · 4 of 8 runners busy",
                                    )),
                            )
                            .child(
                                div()
                                    .text_size(px(10.5))
                                    .text_color(muted)
                                    .child(tr(zh, "更新于 11 秒前", "Updated 11s ago")),
                            ),
                    )
                    .child(
                        div()
                            .id("kst-new-session")
                            .cursor_pointer()
                            .h(px(30.))
                            .px(px(12.))
                            .rounded(px(7.))
                            .bg(if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) })
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(if dark { rgb(0x09090b) } else { rgb(0xffffff) })
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.view = StudioView::Session(0);
                                cx.notify();
                            }))
                            .child(p_icon(
                                ProIcon::Terminal,
                                13.5,
                                if dark { rgb(0x09090b) } else { rgb(0xffffff) },
                            ))
                            .child(tr(zh, "新建会话", "New Session")),
                    ),
            )
            .child(alert_card)
            .child(row1)
            .child(row2)
    }

    fn render_session(
        &self,
        idx: usize,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let border_c = if dark { rgb(0x232329) } else { rgb(0xe4e4e7) };
        let btn_bg = if dark { rgb(0x1a1a1f) } else { rgb(0xf4f4f5) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let (title, machine, cwd, prompt_line) = match idx {
            0 => (
                "Checkout fix",
                "Forge",
                "/Users/ci/code/checkout",
                "> 修复偶发失败的结账测试",
            ),
            1 => (
                "Codex · ios-app",
                "Orbit",
                "/Users/ci/code/ios-app",
                "> 为 iOS 结账页接入沙箱回执校验",
            ),
            _ => (
                "OpenCode · api",
                "Beacon",
                "/srv/acme/gateway-api",
                "> 为网关补充速率限制响应头 X-RateLimit-Remaining",
            ),
        };
        let agent = self.session_agent[idx];

        let mut transcript = div()
            .flex()
            .flex_col()
            .gap(px(10.))
            .text_size(px(11.5))
            .child(div().text_color(ink).child(prompt_line));

        for (head, child_opt) in &self.session_logs[idx] {
            let mut item = div().flex().flex_col().gap(px(3.)).child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(7.))
                    .child(div().size(px(6.)).rounded_full().bg(rgb(0x4ade80)))
                    .child(div().text_color(ink).child(head.clone())),
            );
            if let Some(ch) = child_opt {
                item = item.child(
                    div()
                        .pl(px(14.))
                        .flex()
                        .items_center()
                        .gap(px(6.))
                        .child(Self::l_branch(muted))
                        .child(
                            div()
                                .text_color(if ch.starts_with('✓') {
                                    rgb(0x4ade80)
                                } else {
                                    sub
                                })
                                .child(ch.clone()),
                        ),
                );
            }
            transcript = transcript.child(item);
        }

        div()
            .flex()
            .flex_col()
            .gap(px(12.))
            // Exact `62-entity-session.png` session header!
            .child(
                div()
                    .pb(px(10.))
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
                            .child(claude_mark(22.))
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .gap(px(2.))
                                    .child(
                                        div()
                                            .text_size(px(13.5))
                                            .font_weight(FontWeight::BOLD)
                                            .text_color(ink)
                                            .child(title),
                                    )
                                    .child(
                                        div()
                                            .flex()
                                            .items_center()
                                            .gap(px(6.))
                                            .font_family("Fira Code")
                                            .text_size(px(11.))
                                            .text_color(muted)
                                            .child(format!("{agent} · {machine}"))
                                            .child(p_icon(ProIcon::Folder, 11.5, muted))
                                            .child(cwd),
                                    ),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(
                                div()
                                    .mr(px(4.))
                                    .flex()
                                    .items_center()
                                    .gap(px(5.))
                                    .text_size(px(11.5))
                                    .text_color(sub)
                                    .child(spinner_icon(12., sub))
                                    .child(tr(zh, "工作中", "Working")),
                            )
                            .child(
                                div()
                                    .id("kst-sess-act")
                                    .cursor_pointer()
                                    .h(px(28.))
                                    .px(px(10.))
                                    .rounded(px(6.))
                                    .bg(btn_bg)
                                    .border_1()
                                    .border_color(border_c)
                                    .flex()
                                    .items_center()
                                    .gap(px(5.))
                                    .text_size(px(11.5))
                                    .text_color(ink)
                                    .on_click(cx.listener(move |v, _, _, cx| {
                                        v.session_logs[idx].push((
                                            "Bash(git status -sb)".into(),
                                            Some("✓ clean working tree".into()),
                                        ));
                                        cx.notify();
                                    }))
                                    .child(p_icon(ProIcon::Bolt, 12.5, ink))
                                    .child(tr(zh, "操作", "Actions")),
                            )
                            .child(
                                div()
                                    .id("kst-handoff")
                                    .debug_selector(|| "kst-handoff".into())
                                    .cursor_pointer()
                                    .h(px(28.))
                                    .px(px(10.))
                                    .rounded(px(6.))
                                    .bg(btn_bg)
                                    .border_1()
                                    .border_color(border_c)
                                    .flex()
                                    .items_center()
                                    .gap(px(5.))
                                    .text_size(px(11.5))
                                    .text_color(ink)
                                    .on_click(cx.listener(move |v, _, _, cx| {
                                        let next = if v.session_agent[idx] == "Claude Code" {
                                            "Codex"
                                        } else {
                                            "Claude Code"
                                        };
                                        v.session_agent[idx] = next;
                                        v.session_logs[idx].push((
                                            format!("Handoff -> {next}").into(),
                                            Some("✓ 已保留远端目录与终端上下文".into()),
                                        ));
                                        cx.notify();
                                    }))
                                    .child(handoff_icon(13., ink))
                                    .child(tr(zh, "交接", "Handoff")),
                            )
                            .child(div().p(px(5.)).child(p_icon(ProIcon::Copy, 13., muted)))
                            .child(div().p(px(5.)).child(p_icon(ProIcon::Code, 13., muted)))
                            .child(
                                div()
                                    .id("kst-sess-stop")
                                    .cursor_pointer()
                                    .h(px(28.))
                                    .px(px(9.))
                                    .rounded(px(6.))
                                    .flex()
                                    .items_center()
                                    .gap(px(5.))
                                    .text_size(px(11.5))
                                    .text_color(rgb(0xf87171))
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.view = StudioView::Overview;
                                        cx.notify();
                                    }))
                                    .child(power_icon(12.5, rgb(0xf87171)))
                                    .child(tr(zh, "结束", "End")),
                            ),
                    ),
            )
            // Exact orange Claude Code welcome box (`62-entity-session.png`)!
            .child(
                div()
                    .w(px(390.))
                    .px(px(12.))
                    .py(px(8.))
                    .rounded(px(4.))
                    .border_1()
                    .border_color(rgb(0x9a4a24))
                    .text_size(px(11.5))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(div().text_color(rgb(0xd97757)).child("*"))
                            .child(
                                div().text_color(ink).child(format!(
                                    "{} {agent}!",
                                    tr(zh, "欢迎使用", "Welcome to")
                                )),
                            ),
                    )
                    .child(
                        div()
                            .pl(px(12.))
                            .font_family("Fira Code")
                            .text_size(px(11.))
                            .text_color(sub)
                            .child(format!("cwd: {cwd}")),
                    ),
            )
            .child(transcript)
            .child(
                div()
                    .text_size(px(11.5))
                    .text_color(rgb(0xd97757))
                    .child(tr(
                        zh,
                        "* 正在思考...  (12 秒 · 1.2k 令牌 · 按 Esc 中断)",
                        "* Thinking...  (12s · 1.2k tokens · Esc to interrupt)",
                    )),
            )
            // Exact terminal prompt input box (`> ` + typable `Editor`)
            .child(
                div()
                    .id("kst-pty-box")
                    .w(px(390.))
                    .h(px(30.))
                    .px(px(10.))
                    .rounded(px(3.))
                    .border_1()
                    .border_color(if dark { rgb(0x52525b) } else { rgb(0xd4d4d8) })
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .font_family("Fira Code")
                    .text_size(px(12.))
                    .cursor(CursorStyle::IBeam)
                    .on_click(cx.listener(|v, _, win, cx| {
                        v.pty_editor.update(cx, |e, cx| e.focus(win, cx));
                    }))
                    .child(div().text_color(ink).child(">"))
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .h(px(20.))
                            .text_color(ink)
                            .child(self.pty_editor.clone()),
                    ),
            )
            .child(div().text_size(px(11.)).text_color(muted).child(tr(
                zh,
                "? 查看快捷键",
                "? for shortcuts",
            )))
    }

    fn render_aux_view(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg = if dark { rgb(0x121215) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x222227) } else { rgb(0xe4e4e7) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };

        let rows = [
            (
                "box-checkout-pr48",
                "Forge · libkrun MicroVM · 4 vCPU · 8 GiB",
                "19ms warm start",
            ),
            (
                "box-cuda-eval",
                "Beacon · OCI + KSandbox · deny-all net",
                "Auto-paused",
            ),
            (
                "box-ios-sim",
                "Orbit · libkrun MicroVM · 2 vCPU · 4 GiB",
                "Running",
            ),
        ];

        div()
            .flex()
            .flex_col()
            .gap(px(10.))
            .child(
                div()
                    .text_size(px(18.))
                    .font_weight(FontWeight::BOLD)
                    .text_color(ink)
                    .child(if self.view == StudioView::RuntimeBoxes {
                        tr(zh, "kbox 容器与轻量微虚拟机", "kbox Containers & MicroVMs")
                    } else {
                        tr(
                            zh,
                            "自建 GitHub Runner 队列 (8 台在线)",
                            "Self-Hosted GitHub Runners",
                        )
                    }),
            )
            .children(rows.iter().enumerate().map(|(i, (name, spec, state))| {
                let paused = self.box_paused[i];
                div()
                    .p(px(12.))
                    .rounded(px(8.))
                    .bg(card_bg)
                    .border_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .child(box_icon(16., sub))
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .child(
                                        div()
                                            .font_family("Fira Code")
                                            .text_size(px(12.))
                                            .font_weight(FontWeight::BOLD)
                                            .text_color(ink)
                                            .child(*name),
                                    )
                                    .child(div().text_size(px(11.)).text_color(sub).child(*spec)),
                            ),
                    )
                    .child(
                        div()
                            .id(("kst-box-btn", i))
                            .cursor_pointer()
                            .px(px(10.))
                            .py(px(4.))
                            .rounded(px(6.))
                            .border_1()
                            .border_color(border_c)
                            .text_size(px(11.))
                            .text_color(if paused { rgb(0xfbbf24) } else { rgb(0x4ade80) })
                            .on_click(cx.listener(move |v, _, _, cx| {
                                v.box_paused[i] = !v.box_paused[i];
                                cx.notify();
                            }))
                            .child(if paused {
                                tr(zh, "已休眠 · 点击唤醒", "Paused · Wake")
                            } else {
                                *state
                            }),
                    )
            }))
    }
}

impl Render for KStudioApp {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = is_zh(cx);
        let dark = is_dark(cx);
        let stage_bg = if dark { rgb(0x09090b) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x222328) } else { rgb(0xe4e4e7) };

        let stage: AnyElement = match self.view {
            StudioView::Overview => self.render_overview(zh, dark, cx).into_any_element(),
            StudioView::Session(idx) => self.render_session(idx, zh, dark, cx).into_any_element(),
            _ => self.render_aux_view(zh, dark, cx).into_any_element(),
        };

        div()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            .bg(stage_bg)
            .child(self.render_titlebar(zh, dark, cx))
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .child(self.render_activity_bar(dark, cx))
                    .child(self.render_sidebar(zh, dark, cx))
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .min_h_0()
                            .id("kst-stage-scroll")
                            .overflow_y_scroll()
                            .px(px(16.))
                            .py(px(14.))
                            .child(stage),
                    ),
            )
    }
}
