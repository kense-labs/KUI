//! Interactive KStudio multi-machine GPUI hub with native spring physics and streaming PTYs.

use super::{
    icons::{
        box_icon, claude_mark, codex_app_badge, gauge_icon, github_mark, handoff_icon,
        kense_prism_mark, laptop_icon, monitor_icon, opencode_mark, p_icon, power_icon,
        server_icon, spinner_icon, workflow_icon,
    },
    is_dark, is_zh,
    motion::{
        MenuCorner, StreamClock, Tactile, ToastNotice, live_spinner, menu_option_row,
        morph_toggle_icon, pane_sash, pro_fold, pro_mark_selected, pro_modal_appear,
        pro_pill_indicator, pro_selection_sensor, pro_spring_bar, pro_spring_f32,
        pro_view_transition_fill, render_toast_notice, showcase_menu,
    },
    tr,
};
use gpui::{prelude::*, *};
use kui::{
    components::pro_chrome::{pro_mix_color, pro_presence},
    primitives::{
        editor::{EditEvent, Editor, InputMode},
        glyph::Glyph,
        pro_icons::ProIcon,
    },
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
    runner_online: [bool; 4],
    alerts_more_open: bool,
    sidebar_open: bool,
    settings_open: bool,
    ssh_mux: bool,
    auto_pause_boxes: bool,
    actions_menu_open: bool,
    attach_copied: bool,
    new_session_modal_open: bool,
    modal_machine: usize,
    modal_agent: usize,
    telemetry_tick: u32,
    stream_session: Option<usize>,
    last_stream: StreamClock,
    toast: Option<ToastNotice>,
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

const AGENTS: [&str; 3] = ["Claude Code", "Codex", "OpenCode"];

const MODAL_MACHINES: [(&str, &str, &str, DeviceKind); 3] = [
    (
        "Forge",
        "macOS 26 · arm64",
        "/Users/ci/code/checkout",
        DeviceKind::Monitor,
    ),
    (
        "Orbit",
        "macOS 26 · arm64",
        "/Users/ci/code/ios-app",
        DeviceKind::Monitor,
    ),
    (
        "Beacon",
        "Ubuntu 24.04 · x64",
        "/srv/acme/gateway-api",
        DeviceKind::Server,
    ),
];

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
                    let out = if is_zh(cx) {
                        "✓ exit 0 (0.4s) · 远端 PTY 输出已同步"
                    } else {
                        "✓ exit 0 (0.4s) · remote PTY synced"
                    };
                    this.push_streamed_log(idx, format!("Bash({cmd})"), out, cx);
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
                        Some("KRun 微虚拟机已隔离 ~/.ssh".into()),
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
            runner_online: [true, false, true, true],
            alerts_more_open: false,
            sidebar_open: true,
            settings_open: false,
            ssh_mux: true,
            auto_pause_boxes: true,
            actions_menu_open: false,
            attach_copied: false,
            new_session_modal_open: false,
            modal_machine: 0,
            modal_agent: 0,
            telemetry_tick: 0,
            stream_session: None,
            last_stream: StreamClock::finished(),
            toast: None,
            pty_editor,
        }
    }

    fn bump_telemetry(&mut self) {
        self.telemetry_tick = self.telemetry_tick.wrapping_add(1);
    }

    fn machine_telemetry(&self, m_idx: usize) -> (u32, u32) {
        let m = &MACHINES[m_idx];
        if self.telemetry_tick == 0 {
            return (m.cpu, m.mem);
        }
        let seed = (self.telemetry_tick as usize)
            .wrapping_mul(5)
            .wrapping_add(m_idx * 7);
        let d_cpu = ((seed % 15) as i32) - 5;
        let d_mem = (((seed / 3) % 9) as i32) - 3;
        let cpu = (m.cpu as i32 + d_cpu).clamp(2, 95) as u32;
        let mem = (m.mem as i32 + d_mem).clamp(8, 92) as u32;
        (cpu, mem)
    }

    fn session_machine_index(session_idx: usize) -> usize {
        match session_idx {
            0 => 0,
            1 => 2,
            _ => 3,
        }
    }

    fn push_streamed_log(
        &mut self,
        idx: usize,
        head: impl Into<SharedString>,
        detail: impl Into<SharedString>,
        cx: &mut Context<Self>,
    ) {
        self.session_logs[idx].push((head.into(), Some(detail.into())));
        self.stream_session = Some(idx);
        self.last_stream = StreamClock::start(0.24, 95., cx);
        self.bump_telemetry();
        cx.notify();
    }

    fn perform_handoff(&mut self, idx: usize, cx: &mut Context<Self>) {
        let prev = self.session_agent[idx];
        let next = match prev {
            "Claude Code" => "Codex",
            "Codex" => "OpenCode",
            _ => "Claude Code",
        };
        self.session_agent[idx] = next;
        let zh = is_zh(cx);
        let detail = if zh {
            format!("✓ 已保留远端目录、Git 状态与终端上下文，由 {next} 无缝接管")
        } else {
            format!("✓ Preserved remote cwd, git worktree & PTY context; {next} resumed")
        };
        self.session_logs[idx].push((format!("Handoff -> {next}").into(), Some(detail.into())));
        self.stream_session = Some(idx);
        self.last_stream = StreamClock::start(0.24, 95., cx);
        self.bump_telemetry();
        let notice = if zh {
            format!("✓ 已将上下文无损交接至 {next}")
        } else {
            format!("✓ Context seamlessly handed off to {next}")
        };
        self.toast = Some(ToastNotice::show(notice, false, cx));
        cx.notify();
    }

    fn device_icon(kind: DeviceKind, side: f32, color: Hsla) -> AnyElement {
        match kind {
            DeviceKind::Monitor => monitor_icon(side, color),
            DeviceKind::Server => server_icon(side, color),
            DeviceKind::Laptop => laptop_icon(side, color),
        }
    }

    fn agent_mark(agent: &str, side: f32, dark: bool) -> AnyElement {
        match agent {
            "Codex" => codex_app_badge(side).into_any_element(),
            "OpenCode" => opencode_mark(side * 0.92, dark).into_any_element(),
            _ => claude_mark(side),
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

    fn render_titlebar(
        &self,
        side_w: f32,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let bar_bg = if dark { rgb(0x0d0d0f) } else { rgb(0xf4f4f5) };
        let border_c = if dark { rgb(0x1f1f23) } else { rgb(0xe4e4e7) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };
        let dot_c = if dark { rgb(0x343439) } else { rgb(0xd4d4d8) };
        let hov_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.08)
        } else {
            hsla(0., 0., 0., 0.06)
        };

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

        let left_w = (45. + side_w).max(88.);
        let rail_title = match self.view {
            StudioView::RuntimeBoxes => tr(zh, "KRun 沙箱", "KRun MicroVMs"),
            _ => tr(zh, "开发", "Coding"),
        };

        div()
            .h(px(34.))
            .w_full()
            .bg(bar_bg)
            .border_b_1()
            .border_color(border_c)
            .flex()
            .items_center()
            .child(
                div()
                    .w(px(left_w))
                    .h_full()
                    .flex_none()
                    .px(px(12.))
                    .border_r_1()
                    .border_color(border_c)
                    .overflow_hidden()
                    .flex()
                    .items_center()
                    .gap(px(14.))
                    .child(
                        div()
                            .flex()
                            .flex_none()
                            .items_center()
                            .gap(px(6.))
                            .child(dot())
                            .child(dot())
                            .child(dot()),
                    )
                    .when(side_w > 72., |d| {
                        d.child(
                            div()
                                .opacity(((side_w - 72.) / 70.).clamp(0., 1.))
                                .text_size(px(12.))
                                .font_weight(FontWeight::SEMIBOLD)
                                .text_color(ink)
                                .whitespace_nowrap()
                                .child(rail_title),
                        )
                    }),
            )
            .child(
                div()
                    .flex_1()
                    .px(px(10.))
                    .flex()
                    .items_center()
                    .justify_between()
                    .text_size(px(12.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(
                                Tactile::ghost("kst-tb-home", hov_bg, hov_bg, dark)
                                    .size(px(24.))
                                    .radius(5.)
                                    .justify_center()
                                    .lit(!self.sidebar_open)
                                    .tip(tr(zh, "折叠 / 展开侧边栏", "Toggle sidebar"))
                                    .on_press(cx, |v, _, cx| {
                                        v.sidebar_open = !v.sidebar_open;
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::SidebarLeft, 14., muted)),
                            )
                            .child(
                                Tactile::ghost("kst-tb-back", hov_bg, hov_bg, dark)
                                    .size(px(24.))
                                    .radius(5.)
                                    .justify_center()
                                    .tip(tr(zh, "返回概览", "Back to Overview"))
                                    .on_press(cx, |v, _, cx| {
                                        v.view = StudioView::Overview;
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::ArrowLeft, 13., muted)),
                            )
                            .child(
                                Tactile::ghost("kst-tb-fwd", hov_bg, hov_bg, dark)
                                    .size(px(24.))
                                    .radius(5.)
                                    .justify_center()
                                    .tip(tr(zh, "进入活跃会话", "Open active session"))
                                    .on_press(cx, |v, _, cx| {
                                        v.view = StudioView::Session(0);
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::ArrowRight, 13., muted)),
                            )
                            .child(div().pl(px(4.)).child(crumb)),
                    )
                    .child(
                        Tactile::ghost("kst-tb-term", hov_bg, hov_bg, dark)
                            .size(px(24.))
                            .radius(5.)
                            .justify_center()
                            .tip(tr(zh, "新建远端会话", "New remote session"))
                            .on_press(cx, |v, _, cx| {
                                v.new_session_modal_open = true;
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Terminal, 14., muted)),
                    ),
            )
    }

    fn render_activity_bar(
        &self,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let bg = if dark { rgb(0x0d0d0f) } else { rgb(0xf4f4f5) };
        let border_c = if dark { rgb(0x1f1f23) } else { rgb(0xe4e4e7) };
        let sel_bg: Hsla = if dark {
            rgb(0x25252a).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let hov_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.08)
        } else {
            hsla(0., 0., 0., 0.06)
        };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let main_lit = matches!(self.view, StudioView::Overview | StudioView::Session(_));
        let box_lit = self.view == StudioView::RuntimeBoxes;
        let run_lit = self.view == StudioView::Runners;
        let rail_key = if box_lit {
            "rail-box"
        } else if run_lit {
            "rail-run"
        } else {
            "rail-dev"
        };
        let rail_sensor = pro_selection_sensor();

        let settings_rows = vec![
            menu_option_row(
                "kst-set-mux",
                Some(p_icon(ProIcon::Bolt, 13., muted)),
                tr(zh, "SSH ControlMaster 多路复用", "SSH ControlMaster mux"),
                self.ssh_mux,
                dark,
                cx,
                |v, _, cx| {
                    v.ssh_mux = !v.ssh_mux;
                    v.settings_open = false;
                    let zh = is_zh(cx);
                    let msg = if v.ssh_mux {
                        tr(
                            zh,
                            "✓ 已启用 SSH 多路复用连接池",
                            "✓ SSH multiplexing enabled",
                        )
                    } else {
                        tr(
                            zh,
                            "已切换为独立 SSH 会话连接",
                            "Switched to standalone SSH connections",
                        )
                    };
                    v.toast = Some(ToastNotice::show(msg, false, cx));
                    cx.notify();
                },
            ),
            menu_option_row(
                "kst-set-autopause",
                Some(box_icon(13., muted)),
                tr(
                    zh,
                    "KRun 微虚拟机空闲 15 分钟自动休眠",
                    "Auto-pause idle KRun MicroVMs (15m)",
                ),
                self.auto_pause_boxes,
                dark,
                cx,
                |v, _, cx| {
                    v.auto_pause_boxes = !v.auto_pause_boxes;
                    v.settings_open = false;
                    let zh = is_zh(cx);
                    let msg = if v.auto_pause_boxes {
                        tr(
                            zh,
                            "✓ KRun 空闲自动休眠已开启",
                            "✓ KRun idle auto-pause enabled",
                        )
                    } else {
                        tr(
                            zh,
                            "KRun 微虚拟机将保持常驻唤醒",
                            "KRun MicroVMs will stay awake",
                        )
                    };
                    v.toast = Some(ToastNotice::show(msg, false, cx));
                    cx.notify();
                },
            ),
            menu_option_row(
                "kst-set-probe",
                Some(gauge_icon(13., muted)),
                tr(zh, "立即刷新全部机器遥测", "Refresh fleet telemetry now"),
                false,
                dark,
                cx,
                |v, _, cx| {
                    v.settings_open = false;
                    v.bump_telemetry();
                    let zh = is_zh(cx);
                    v.toast = Some(ToastNotice::show(
                        tr(
                            zh,
                            "✓ 已同步 9 台机器 CPU / 内存实时遥测",
                            "✓ Synced live telemetry across 9 machines",
                        ),
                        false,
                        cx,
                    ));
                    cx.notify();
                },
            ),
        ];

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
                        Tactile::ghost("kst-rail-logo", hov_bg, transparent_black(), dark)
                            .size(px(30.))
                            .radius(7.)
                            .justify_center()
                            .tip("KStudio")
                            .on_press(cx, |v, _, cx| {
                                v.view = StudioView::Overview;
                                cx.notify();
                            })
                            .child(kense_prism_mark(20., cx)),
                    )
                    .child(
                        div()
                            .relative()
                            .flex()
                            .flex_col()
                            .items_center()
                            .gap(px(6.))
                            .child(pro_pill_indicator(
                                "kst-rail-pill",
                                rail_key,
                                rail_sensor.clone(),
                                7.,
                                sel_bg,
                                None,
                                false,
                            ))
                            .child(
                                Tactile::ghost("kst-rail-term", hov_bg, transparent_black(), dark)
                                    .size(px(30.))
                                    .radius(7.)
                                    .justify_center()
                                    .tip(tr(zh, "开发", "Coding"))
                                    .on_press(cx, |v, _, cx| {
                                        v.view = StudioView::Overview;
                                        cx.notify();
                                    })
                                    .when(main_lit, |d| d.child(pro_mark_selected(&rail_sensor)))
                                    .child(p_icon(
                                        ProIcon::Terminal,
                                        15.,
                                        if main_lit { ink } else { muted },
                                    )),
                            )
                            .child(
                                Tactile::ghost("kst-rail-box", hov_bg, transparent_black(), dark)
                                    .size(px(30.))
                                    .radius(7.)
                                    .justify_center()
                                    .tip(tr(zh, "KRun 沙箱", "KRun MicroVMs"))
                                    .on_press(cx, |v, _, cx| {
                                        v.view = StudioView::RuntimeBoxes;
                                        cx.notify();
                                    })
                                    .when(box_lit, |d| d.child(pro_mark_selected(&rail_sensor)))
                                    .child(box_icon(15., if box_lit { ink } else { muted })),
                            )
                            .child(
                                Tactile::ghost("kst-rail-wf", hov_bg, transparent_black(), dark)
                                    .size(px(30.))
                                    .radius(7.)
                                    .justify_center()
                                    .tip(tr(zh, "运行器队列", "Runner Queue"))
                                    .on_press(cx, |v, _, cx| {
                                        v.view = StudioView::Runners;
                                        cx.notify();
                                    })
                                    .when(run_lit, |d| d.child(pro_mark_selected(&rail_sensor)))
                                    .child(workflow_icon(15., if run_lit { ink } else { muted })),
                            ),
                    ),
            )
            .child(
                div()
                    .relative()
                    .child(
                        Tactile::ghost("kst-rail-settings", hov_bg, sel_bg, dark)
                            .size(px(30.))
                            .radius(7.)
                            .justify_center()
                            .lit(self.settings_open)
                            .tip(tr(zh, "设置", "Settings"))
                            .on_press(cx, |v, _, cx| {
                                v.settings_open = !v.settings_open;
                                cx.notify();
                            })
                            .child(p_icon(
                                ProIcon::Settings,
                                15.,
                                if self.settings_open { ink } else { muted },
                            )),
                    )
                    .child(showcase_menu(
                        "kst-settings-pop",
                        self.settings_open,
                        MenuCorner::AboveStart,
                        232.,
                        dark,
                        settings_rows,
                        cx,
                        |v, _, cx| {
                            v.settings_open = false;
                            cx.notify();
                        },
                    )),
            )
    }

    fn render_sidebar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let bg = if dark { rgb(0x121215) } else { rgb(0xf8f8fa) };
        let border_c = if dark { rgb(0x1f1f23) } else { rgb(0xe4e4e7) };
        let guide_c = if dark { rgb(0x27272c) } else { rgb(0xd4d4d8) };
        let act_bg: Hsla = if dark {
            rgb(0x242429).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let hov_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.06)
        } else {
            hsla(0., 0., 0., 0.045)
        };
        let badge_bg = if dark { rgb(0x232328) } else { rgb(0xe4e4e7) };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let text = if dark { rgb(0xd4d4d8) } else { rgb(0x3f3f46) };
        let muted = if dark { rgb(0x8e8e96) } else { rgb(0x71717a) };

        let side_sensor = pro_selection_sensor();
        let side_key = match self.view {
            StudioView::Overview => "side-ov",
            StudioView::Runners => "side-runners",
            StudioView::RuntimeBoxes => "side-boxes",
            StudioView::Session(0) => "side-s0",
            StudioView::Session(1) => "side-s1",
            StudioView::Session(_) => "side-s2",
        };

        let nav_row = |id: &'static str,
                       icon: AnyElement,
                       label: &'static str,
                       active: bool,
                       badge: Option<&'static str>,
                       target: StudioView,
                       cx: &mut Context<Self>| {
            Tactile::ghost(id, hov_bg, transparent_black(), dark)
                .w_full()
                .h(px(26.))
                .px(px(8.))
                .radius(6.)
                .justify_between()
                .text_size(px(11.5))
                .text_color(if active { ink } else { text })
                .on_press(cx, move |v, _, cx| {
                    v.view = target;
                    cx.notify();
                })
                .when(active, |d| d.child(pro_mark_selected(&side_sensor)))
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

        let s0_active = self.view == StudioView::Session(0);
        let s1_active = self.view == StudioView::Session(1);
        let s2_active = self.view == StudioView::Session(2);
        let box_active = self.view == StudioView::RuntimeBoxes;

        div()
            .w(px(195.))
            .flex_none()
            .h_full()
            .bg(bg)
            .id("kst-side-scroll")
            .overflow_y_scroll()
            .p(px(8.))
            .child(
                div()
                    .relative()
                    .w_full()
                    .flex()
                    .flex_col()
                    .gap(px(8.))
                    .child(pro_pill_indicator(
                        "kst-side-pill",
                        side_key,
                        side_sensor.clone(),
                        6.,
                        act_bg,
                        None,
                        false,
                    ))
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
                            .child(nav_row(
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
                            .child(nav_row(
                                "kst-nav-usage",
                                gauge_icon(13., muted),
                                tr(zh, "AI 用量", "AI Usage"),
                                false,
                                None,
                                StudioView::Overview,
                                cx,
                            ))
                            .child(nav_row(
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
                            .child(nav_row(
                                "kst-nav-runners",
                                workflow_icon(
                                    13.,
                                    if self.view == StudioView::Runners {
                                        ink
                                    } else {
                                        muted
                                    },
                                ),
                                tr(zh, "Runner 任务", "Runner Jobs"),
                                self.view == StudioView::Runners,
                                Some("6"),
                                StudioView::Runners,
                                cx,
                            ))
                            .child(nav_row(
                                "kst-nav-agents",
                                box_icon(13., muted),
                                tr(zh, "智能体任务", "Agent Tasks"),
                                false,
                                Some("1"),
                                StudioView::RuntimeBoxes,
                                cx,
                            ))
                            .child(nav_row(
                                "kst-nav-gh",
                                github_mark(12.5, muted),
                                "GitHub",
                                false,
                                None,
                                StudioView::Runners,
                                cx,
                            )),
                    )
                    // Group: 执行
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
                            .child(nav_row(
                                "kst-nav-batch",
                                p_icon(ProIcon::Bolt, 13., muted),
                                tr(zh, "批量执行", "Batch Run"),
                                false,
                                None,
                                StudioView::Runners,
                                cx,
                            ))
                            .child(nav_row(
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
                        Tactile::outlined_card(
                            "kst-side-search",
                            if dark {
                                rgb(0x0a0a0c).into()
                            } else {
                                rgb(0xffffff).into()
                            },
                            hov_bg,
                            border_c.into(),
                            muted.into(),
                            dark,
                        )
                        .elevated(false)
                        .w_full()
                        .h(px(26.))
                        .px(px(8.))
                        .radius(6.)
                        .justify_between()
                        .text_size(px(11.))
                        .text_color(muted)
                        .on_press(cx, |v, _, cx| {
                            v.new_session_modal_open = true;
                            cx.notify();
                        })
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
                    // Group: 机器 9
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap(px(3.))
                            .child(
                                div()
                                    .px(px(6.))
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(10.5))
                                    .text_color(muted)
                                    .child(tr(zh, "机器 9", "Machines 9"))
                                    .child(
                                        Tactile::ghost(
                                            "kst-tree-add",
                                            hov_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .size(px(18.))
                                        .radius(4.)
                                        .justify_center()
                                        .tip(tr(zh, "新建远端会话", "New Session"))
                                        .on_press(cx, |v, _, cx| {
                                            v.new_session_modal_open = true;
                                            cx.notify();
                                        })
                                        .child(p_icon(
                                            ProIcon::Plus,
                                            11.,
                                            muted,
                                        )),
                                    ),
                            )
                            // Forge + children
                            .child(
                                Tactile::ghost("kst-host-forge", hov_bg, transparent_black(), dark)
                                    .w_full()
                                    .px(px(4.))
                                    .py(px(2.))
                                    .radius(5.)
                                    .gap(px(6.))
                                    .on_press(cx, |v, _, cx| {
                                        v.view = StudioView::Session(0);
                                        cx.notify();
                                    })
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
                                        Tactile::ghost(
                                            "kst-tree-s0",
                                            hov_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .selector("kst-tree-s0")
                                        .w_full()
                                        .px(px(6.))
                                        .py(px(3.))
                                        .radius(5.)
                                        .justify_between()
                                        .text_size(px(11.))
                                        .text_color(ink)
                                        .on_press(cx, |v, _, cx| {
                                            v.view = StudioView::Session(0);
                                            cx.notify();
                                        })
                                        .when(s0_active, |d| {
                                            d.child(pro_mark_selected(&side_sensor))
                                        })
                                        .child(
                                            div()
                                                .flex()
                                                .items_center()
                                                .gap(px(5.))
                                                .child(Self::agent_mark(
                                                    self.session_agent[0],
                                                    12.,
                                                    dark,
                                                ))
                                                .child("Checkout fix"),
                                        )
                                        .child(spinner_icon(10.5, muted)),
                                    )
                                    .child(
                                        Tactile::ghost(
                                            "kst-tree-shell0",
                                            hov_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .w_full()
                                        .px(px(6.))
                                        .py(px(2.))
                                        .radius(5.)
                                        .gap(px(5.))
                                        .text_size(px(11.))
                                        .text_color(muted)
                                        .on_press(cx, |v, _, cx| {
                                            v.view = StudioView::Session(0);
                                            cx.notify();
                                        })
                                        .child(p_icon(ProIcon::Terminal, 11.5, muted))
                                        .child("Shell · checkout"),
                                    )
                                    .child(
                                        Tactile::ghost(
                                            "kst-tree-box0",
                                            hov_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .w_full()
                                        .px(px(6.))
                                        .py(px(2.))
                                        .radius(5.)
                                        .justify_between()
                                        .text_size(px(10.5))
                                        .text_color(if box_active { ink } else { muted })
                                        .on_press(cx, |v, _, cx| {
                                            v.view = StudioView::RuntimeBoxes;
                                            cx.notify();
                                        })
                                        .when(box_active, |d| {
                                            d.child(pro_mark_selected(&side_sensor))
                                        })
                                        .child("sandbox")
                                        .child(tr(zh, "容器", "Box")),
                                    ),
                            )
                            // Orbit + children
                            .child(
                                Tactile::ghost("kst-host-orbit", hov_bg, transparent_black(), dark)
                                    .w_full()
                                    .px(px(4.))
                                    .py(px(2.))
                                    .radius(5.)
                                    .gap(px(6.))
                                    .on_press(cx, |v, _, cx| {
                                        v.view = StudioView::Session(1);
                                        cx.notify();
                                    })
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
                                        Tactile::ghost(
                                            "kst-tree-s1",
                                            hov_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .w_full()
                                        .px(px(6.))
                                        .py(px(3.))
                                        .radius(5.)
                                        .justify_between()
                                        .text_size(px(11.))
                                        .text_color(ink)
                                        .on_press(cx, |v, _, cx| {
                                            v.view = StudioView::Session(1);
                                            cx.notify();
                                        })
                                        .when(s1_active, |d| {
                                            d.child(pro_mark_selected(&side_sensor))
                                        })
                                        .child(
                                            div()
                                                .flex()
                                                .items_center()
                                                .gap(px(5.))
                                                .child(Self::agent_mark(
                                                    self.session_agent[1],
                                                    12.,
                                                    dark,
                                                ))
                                                .child("Codex · ios-app"),
                                        )
                                        .child(div().size(px(5.)).rounded_full().bg(ink)),
                                    ),
                            )
                            // Beacon + children
                            .child(
                                Tactile::ghost(
                                    "kst-host-beacon",
                                    hov_bg,
                                    transparent_black(),
                                    dark,
                                )
                                .w_full()
                                .px(px(4.))
                                .py(px(2.))
                                .radius(5.)
                                .gap(px(6.))
                                .on_press(cx, |v, _, cx| {
                                    v.view = StudioView::Session(2);
                                    cx.notify();
                                })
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
                                        Tactile::ghost(
                                            "kst-tree-s2",
                                            hov_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .w_full()
                                        .px(px(6.))
                                        .py(px(3.))
                                        .radius(5.)
                                        .justify_between()
                                        .text_size(px(11.))
                                        .text_color(ink)
                                        .on_press(cx, |v, _, cx| {
                                            v.view = StudioView::Session(2);
                                            cx.notify();
                                        })
                                        .when(s2_active, |d| {
                                            d.child(pro_mark_selected(&side_sensor))
                                        })
                                        .child(
                                            div()
                                                .flex()
                                                .items_center()
                                                .gap(px(5.))
                                                .child(Self::agent_mark(
                                                    self.session_agent[2],
                                                    12.,
                                                    dark,
                                                ))
                                                .child("OpenCode · api"),
                                        )
                                        .child(spinner_icon(10.5, muted)),
                                    ),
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
    ) -> Tactile {
        let card_bg: Hsla = if dark {
            rgb(0x121215).into()
        } else {
            rgb(0xffffff).into()
        };
        let card_hov: Hsla = if dark {
            rgb(0x18181d).into()
        } else {
            rgb(0xfafafb).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x222227).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let border_hov: Hsla = if dark {
            rgb(0x3f3f48).into()
        } else {
            rgb(0xa1a1aa).into()
        };
        let track_c: Hsla = if dark {
            rgb(0x26262c).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let bar_fill: Hsla = if dark {
            rgb(0xe4e4e7).into()
        } else {
            rgb(0x18181b).into()
        };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let (cpu_pct, mem_pct) = self.machine_telemetry(m_idx);
        let session_opt = m.session_idx;

        let body: Div = match m_idx {
            0 => div()
                .w_full()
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
                                .child(Self::agent_mark(self.session_agent[0], 12., dark))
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
                .w_full()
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
                                .child(Self::agent_mark(self.session_agent[1], 12., dark))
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
                .w_full()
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
                                .child(Self::agent_mark(self.session_agent[2], 12., dark))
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
            5 => div()
                .w_full()
                .h(px(56.))
                .flex()
                .flex_col()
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
                                .text_color(sub)
                                .child(workflow_icon(11.5, muted))
                                .child(tr(zh, "1 个 Runner", "1 runner")),
                        )
                        .child(div().text_color(muted).child(tr(zh, "空闲", "Idle"))),
                ),
            _ => div()
                .w_full()
                .h(px(56.))
                .text_size(px(11.))
                .text_color(muted)
                .child(tr(
                    zh,
                    "暂无运行项。可在此启动智能体。",
                    "No active sessions. Click to launch.",
                )),
        };

        let meter = |bar_id: ElementId, lbl: String, val: String, ratio: f32| {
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
                .child(pro_spring_bar(
                    bar_id,
                    ratio.clamp(0.05, 1.0),
                    2.5,
                    99.,
                    track_c,
                    bar_fill,
                ))
        };

        Tactile::outlined_card(
            ("kst-mcard", m_idx),
            card_bg,
            card_hov,
            border_c,
            border_hov,
            dark,
        )
        .radius(8.)
        .flex_1()
        .min_w_0()
        .p(px(12.))
        .flex_col()
        .items_stretch()
        .gap(px(10.))
        .on_press(cx, move |v, _, cx| {
            if let Some(s_idx) = session_opt {
                v.view = StudioView::Session(s_idx);
            } else {
                v.modal_machine = if m_idx == 1 { 0 } else { 2 };
                v.new_session_modal_open = true;
            }
            cx.notify();
        })
        .child(
            div()
                .w_full()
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
        .child(
            div()
                .w_full()
                .pt(px(2.))
                .flex()
                .items_center()
                .gap(px(8.))
                .child(meter(
                    ("kst-mbar-cpu", m_idx).into(),
                    "CPU".into(),
                    format!("{cpu_pct}%"),
                    cpu_pct as f32 / 100.0,
                ))
                .child(meter(
                    ("kst-mbar-mem", m_idx).into(),
                    tr(zh, "内存", "RAM").into(),
                    format!("{mem_pct}%"),
                    mem_pct as f32 / 100.0,
                ))
                .child(meter(
                    ("kst-mbar-dsk", m_idx).into(),
                    tr(zh, "磁盘", "Disk").into(),
                    tr(zh, m.disk_zh, m.disk_en).into(),
                    0.36,
                )),
        )
    }

    fn render_overview(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg = if dark { rgb(0x121215) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x222227) } else { rgb(0xe4e4e7) };
        let div_c = if dark { rgb(0x1c1c21) } else { rgb(0xededf0) };
        let hov_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.06)
        } else {
            hsla(0., 0., 0., 0.04)
        };
        let chip_bg: Hsla = if dark {
            rgb(0x1d1d22).into()
        } else {
            rgb(0xf4f4f5).into()
        };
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
                tr(
                    zh,
                    "✓ 已通过 SSH 唤醒并重启 forge-03 Runner 服务",
                    "✓ Restarted forge-03 runner daemon over SSH",
                ),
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
                tr(
                    zh,
                    "✓ 已将 Beacon GPU Runner 挂载至 acme/models 队列",
                    "✓ Assigned Beacon GPU runner to acme/models queue",
                ),
            ),
            (
                tr(zh, "Vault 的磁盘空间不足", "Vault is low on disk space"),
                tr(
                    zh,
                    "磁盘空间不足：总容量 4.0 TB，剩余 41 GB。Runner 缓存会随时间增长。",
                    "Low disk space: 41 GB free of 4.0 TB.",
                ),
                tr(zh, "查看机器", "Inspect host"),
                tr(
                    zh,
                    "✓ 已清理 Vault 过期 Runner 缓存 (释放 142 GB)",
                    "✓ Pruned stale runner caches on Vault (142 GB freed)",
                ),
            ),
        ];

        let all_resolved = self.alerts_resolved.iter().all(|&r| r);

        let mut alert_card = div()
            .rounded(px(8.))
            .bg(card_bg)
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col();

        for (idx, (title, detail, action_lbl, resolve_msg)) in alerts.into_iter().enumerate() {
            let resolved = self.alerts_resolved[idx];
            let row_el = div()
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
                        .child(p_icon(ProIcon::AlertTriangle, 14., rgb(0xfbbf24)))
                        .child(
                            div()
                                .flex()
                                .flex_col()
                                .child(
                                    div()
                                        .text_size(px(12.))
                                        .font_weight(FontWeight::MEDIUM)
                                        .text_color(ink)
                                        .child(title),
                                )
                                .child(div().text_size(px(11.)).text_color(muted).child(detail)),
                        ),
                )
                .child(
                    Tactile::soft(("kst-alert-act", idx), chip_bg, sub.into(), dark)
                        .h(px(24.))
                        .px(px(9.))
                        .radius(5.)
                        .text_size(px(11.))
                        .on_press(cx, move |v, _, cx| {
                            v.alerts_resolved[idx] = true;
                            if idx == 0 {
                                v.runner_online[1] = true;
                            }
                            v.bump_telemetry();
                            v.toast = Some(ToastNotice::show(resolve_msg, false, cx));
                            cx.notify();
                        })
                        .child(action_lbl),
                )
                .into_any_element();

            alert_card = alert_card.child(pro_fold(
                ("kst-alert-fold", idx),
                !resolved,
                46.,
                0.,
                move || row_el,
            ));
        }

        let extra_rows = div()
            .flex()
            .flex_col()
            .child(
                div()
                    .px(px(14.))
                    .py(px(7.))
                    .border_b_1()
                    .border_color(div_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .text_size(px(11.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(8.))
                            .text_color(sub)
                            .child(p_icon(ProIcon::Clock, 12.5, muted))
                            .child(tr(
                                zh,
                                "box-cuda-eval 已在空闲 15 分钟后自动休眠",
                                "box-cuda-eval auto-paused after 15m idle",
                            )),
                    )
                    .child(
                        Tactile::ghost("kst-extra-wake", hov_bg, transparent_black(), dark)
                            .px(px(7.))
                            .py(px(2.))
                            .radius(4.)
                            .text_color(ink)
                            .on_press(cx, |v, _, cx| {
                                v.box_paused[1] = false;
                                v.view = StudioView::RuntimeBoxes;
                                cx.notify();
                            })
                            .child(tr(zh, "查看容器", "Open boxes")),
                    ),
            )
            .child(
                div()
                    .px(px(14.))
                    .py(px(7.))
                    .border_b_1()
                    .border_color(div_c)
                    .flex()
                    .items_center()
                    .gap(px(8.))
                    .text_size(px(11.))
                    .text_color(sub)
                    .child(p_icon(ProIcon::Check, 12.5, rgb(0x4ade80)))
                    .child(tr(
                        zh,
                        "Tailscale SSH 证书轮换已完成 (Forge, Orbit, Beacon)",
                        "Tailscale SSH key rotation completed across 3 hosts",
                    )),
            )
            .into_any_element();

        alert_card = alert_card
            .child(pro_fold(
                "kst-alert-extra",
                self.alerts_more_open,
                68.,
                0.,
                move || extra_rows,
            ))
            .child(
                Tactile::ghost("kst-alert-more", hov_bg, transparent_black(), dark)
                    .w_full()
                    .px(px(14.))
                    .py(px(6.))
                    .radius(0.)
                    .text_size(px(11.))
                    .text_color(sub)
                    .on_press(cx, |v, _, cx| {
                        v.alerts_more_open = !v.alerts_more_open;
                        cx.notify();
                    })
                    .child(if self.alerts_more_open {
                        tr(zh, "收起附加通知", "Show less")
                    } else {
                        tr(zh, "显示另外 2 项", "Show 2 more")
                    }),
            );

        let alert_card_el = alert_card.into_any_element();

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

        let pri_fill: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let pri_ink: Hsla = if dark {
            rgb(0x09090b).into()
        } else {
            rgb(0xffffff).into()
        };

        div()
            .flex()
            .flex_col()
            .gap(px(12.))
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
                                    .flex()
                                    .items_center()
                                    .gap(px(8.))
                                    .child(
                                        div()
                                            .text_size(px(10.5))
                                            .text_color(muted)
                                            .child(if self.telemetry_tick == 0 {
                                                tr(zh, "更新于 11 秒前", "Updated 11s ago")
                                            } else {
                                                tr(zh, "刚刚更新 · SSH 遥测已同步", "Updated just now · telemetry synced")
                                            }),
                                    )
                                    .child(
                                        Tactile::ghost(
                                            "kst-ov-refresh",
                                            hov_bg,
                                            transparent_black(),
                                            dark,
                                        )
                                        .px(px(6.))
                                        .py(px(1.))
                                        .radius(4.)
                                        .text_size(px(10.5))
                                        .text_color(sub)
                                        .tip(tr(zh, "重新扫描机器与告警状态", "Re-scan machines & alerts"))
                                        .on_press(cx, |v, _, cx| {
                                            v.bump_telemetry();
                                            if v.alerts_resolved.iter().all(|&r| r) {
                                                v.alerts_resolved = [false, false, false];
                                            }
                                            let zh = is_zh(cx);
                                            v.toast = Some(ToastNotice::show(
                                                tr(zh, "✓ 已刷新机器集群遥测状态", "✓ Fleet telemetry refreshed"),
                                                false,
                                                cx,
                                            ));
                                            cx.notify();
                                        })
                                        .child(tr(zh, "↻ 刷新遥测", "↻ Refresh")),
                                    ),
                            ),
                    )
                    .child(
                        Tactile::primary("kst-new-session", pri_fill, pri_ink, dark)
                            .h(px(30.))
                            .px(px(12.))
                            .radius(7.)
                            .gap(px(6.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .on_press(cx, |v, _, cx| {
                                v.new_session_modal_open = true;
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Plus, 13., pri_ink))
                            .child(tr(zh, "新建会话", "New Session")),
                    ),
            )
            .child(pro_fold(
                "kst-alert-banner",
                !all_resolved,
                164.,
                12.,
                move || alert_card_el,
            ))
            .child(row1)
            .child(row2)
    }

    fn render_session(
        &self,
        idx: usize,
        zh: bool,
        dark: bool,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let border_c: Hsla = if dark {
            rgb(0x232329).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let border_hov: Hsla = if dark {
            rgb(0x3f3f48).into()
        } else {
            rgb(0xa1a1aa).into()
        };
        let btn_bg: Hsla = if dark {
            rgb(0x1a1a1f).into()
        } else {
            rgb(0xf4f4f5).into()
        };
        let btn_hov: Hsla = if dark {
            rgb(0x24242b).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let hov_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.08)
        } else {
            hsla(0., 0., 0., 0.05)
        };
        let stage_bg: Hsla = if dark {
            rgb(0x09090b).into()
        } else {
            rgb(0xffffff).into()
        };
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
        let stream_clock = self.last_stream;
        let active_stream_here = self.stream_session == Some(idx);
        let logs = &self.session_logs[idx];
        let total_logs = logs.len();
        let mut any_streaming = false;

        let mut transcript = div()
            .flex()
            .flex_col()
            .gap(px(10.))
            .text_size(px(11.5))
            .child(div().text_color(ink).child(prompt_line));

        for (i, (head, child_opt)) in logs.iter().enumerate() {
            let is_last = active_stream_here && i + 1 == total_logs;
            let full_out = child_opt.as_deref().unwrap_or("");
            let (thinking, shown_out, streaming) = if is_last && !full_out.is_empty() {
                stream_clock.sample(full_out, w, cx)
            } else {
                (false, full_out, false)
            };
            if streaming {
                any_streaming = true;
            }

            let lead_dot: AnyElement = if streaming {
                live_spinner(("kst-log-spin", i), true, 11., rgb(0xd97757).into())
            } else {
                div()
                    .size(px(6.))
                    .rounded_full()
                    .bg(rgb(0x4ade80))
                    .into_any_element()
            };

            let mut item = div().flex().flex_col().gap(px(3.)).child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(7.))
                    .child(lead_dot)
                    .child(div().text_color(ink).child(head.clone())),
            );

            if thinking {
                item = item.child(
                    div()
                        .pl(px(14.))
                        .flex()
                        .items_center()
                        .gap(px(6.))
                        .child(Self::l_branch(muted))
                        .child(live_spinner(
                            ("kst-think-spin", i),
                            true,
                            11.,
                            rgb(0xd97757).into(),
                        ))
                        .child(
                            div()
                                .font_family("Fira Code")
                                .text_size(px(11.))
                                .text_color(rgb(0xd97757))
                                .child(tr(
                                    zh,
                                    "✳ 正在远端执行… (Thinking / Executing…)",
                                    "✳ Thinking / Executing…",
                                )),
                        ),
                );
            } else if let Some(ch) = child_opt {
                let display_line: SharedString = if streaming {
                    format!("{shown_out}▍").into()
                } else {
                    ch.clone()
                };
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
                                .child(display_line),
                        ),
                );
            }
            transcript = transcript.child(item);
        }

        let action_rows = vec![
            menu_option_row(
                "kst-act-status",
                Some(p_icon(ProIcon::Terminal, 13., sub)),
                tr(
                    zh,
                    "检查工作树状态 (git status -sb)",
                    "Check git status -sb",
                ),
                false,
                dark,
                cx,
                move |v, _, cx| {
                    v.actions_menu_open = false;
                    v.push_streamed_log(
                        idx,
                        "Bash(git status -sb)",
                        "✓ ## main...origin/main · working tree clean",
                        cx,
                    );
                },
            ),
            menu_option_row(
                "kst-act-commit",
                Some(p_icon(ProIcon::Check, 13., rgb(0x4ade80))),
                tr(
                    zh,
                    "自动提交改动并运行回归测试",
                    "Commit fix & run regression suite",
                ),
                false,
                dark,
                cx,
                move |v, _, cx| {
                    v.actions_menu_open = false;
                    let zh = is_zh(cx);
                    v.push_streamed_log(
                        idx,
                        "Bash(git commit -am 'fix: pre-tax coupon' && npm test)",
                        tr(
                            zh,
                            "✓ [main 8f4c21a] 14 项测试全部通过 (2.3s)",
                            "✓ [main 8f4c21a] 14/14 specs passed (2.3s)",
                        ),
                        cx,
                    );
                    v.toast = Some(ToastNotice::show(
                        tr(
                            zh,
                            "✓ 已在远端提交更改并通过测试",
                            "✓ Committed & verified on remote",
                        ),
                        false,
                        cx,
                    ));
                },
            ),
            menu_option_row(
                "kst-act-pr",
                Some(github_mark(13., sub)),
                tr(
                    zh,
                    "创建 GitHub 拉取请求 (gh pr create)",
                    "Create Pull Request (gh pr)",
                ),
                false,
                dark,
                cx,
                move |v, _, cx| {
                    v.actions_menu_open = false;
                    let zh = is_zh(cx);
                    v.push_streamed_log(
                        idx,
                        "Bash(gh pr create --fill)",
                        "✓ https://github.com/acme/checkout/pull/419",
                        cx,
                    );
                    v.toast = Some(ToastNotice::show(
                        tr(zh, "✓ 已创建拉取请求 #419", "✓ Opened Pull Request #419"),
                        false,
                        cx,
                    ));
                },
            ),
        ];

        let quick_cmds: [(&str, &str, &str, &str); 3] = [
            (
                "kst-qcmd-test",
                "$ npm test",
                "Bash(npm test -- e2e/checkout.spec.ts)",
                "✓ 14 passed, 0 failed (1.8s) · pre-tax discount verified",
            ),
            (
                "kst-qcmd-diff",
                "$ git diff --stat",
                "Bash(git diff --stat)",
                "✓ src/cart/applyCoupon.ts | 5 +++-- (1 file changed)",
            ),
            (
                "kst-qcmd-snap",
                "$ krun status",
                "Bash(krun pool status --warm)",
                "✓ 16 warm cgroup2 slots ready (1.2ms P50 wake)",
            ),
        ];

        let banner_border = match agent {
            "Codex" => rgb(0x4361ee),
            "OpenCode" => {
                if dark {
                    rgb(0x52525b)
                } else {
                    rgb(0xa1a1aa)
                }
            }
            _ => rgb(0x9a4a24),
        };
        let banner_star = match agent {
            "Codex" => rgb(0x60a5fa),
            "OpenCode" => rgb(0x4ade80),
            _ => rgb(0xd97757),
        };

        div()
            .size_full()
            .min_h_0()
            .flex()
            .flex_col()
            .child(
                div()
                    .id("kst-sess-scroll")
                    .flex_1()
                    .min_h_0()
                    .overflow_y_scroll()
                    .px(px(16.))
                    .py(px(12.))
                    .flex()
                    .flex_col()
                    .gap(px(11.))
                    // Session Header (`62-entity-session.png`)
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
                                    .child(Self::agent_mark(agent, 22., dark))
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
                                            .text_color(if any_streaming {
                                                rgb(0xd97757)
                                            } else {
                                                sub
                                            })
                                            .child(if any_streaming {
                                                live_spinner(
                                                    "kst-hdr-live-spin",
                                                    true,
                                                    12.,
                                                    rgb(0xd97757).into(),
                                                )
                                            } else {
                                                spinner_icon(12., sub)
                                            })
                                            .child(if any_streaming {
                                                tr(zh, "流式输出中", "Streaming")
                                            } else {
                                                tr(zh, "工作中", "Working")
                                            }),
                                    )
                                    .child(
                                        div()
                                            .relative()
                                            .child(
                                                Tactile::outlined_card(
                                                    "kst-sess-act",
                                                    btn_bg,
                                                    btn_hov,
                                                    border_c,
                                                    border_hov,
                                                    dark,
                                                )
                                                .h(px(28.))
                                                .px(px(10.))
                                                .radius(6.)
                                                .gap(px(5.))
                                                .text_size(px(11.5))
                                                .text_color(ink)
                                                .tip(tr(
                                                    zh,
                                                    "向智能体下发快捷工程指令",
                                                    "Run quick agent workflow",
                                                ))
                                                .on_press(cx, |v, _, cx| {
                                                    v.actions_menu_open = !v.actions_menu_open;
                                                    cx.notify();
                                                })
                                                .child(p_icon(ProIcon::Bolt, 12.5, ink))
                                                .child(tr(zh, "操作", "Actions")),
                                            )
                                            .child(showcase_menu(
                                                "kst-sess-act-menu",
                                                self.actions_menu_open,
                                                MenuCorner::BelowEnd,
                                                254.,
                                                dark,
                                                action_rows,
                                                cx,
                                                |v, _, cx| {
                                                    v.actions_menu_open = false;
                                                    cx.notify();
                                                },
                                            )),
                                    )
                                    .child(
                                        Tactile::outlined_card(
                                            "kst-handoff",
                                            btn_bg,
                                            btn_hov,
                                            border_c,
                                            border_hov,
                                            dark,
                                        )
                                        .selector("kst-handoff")
                                        .h(px(28.))
                                        .px(px(10.))
                                        .radius(6.)
                                        .gap(px(5.))
                                        .text_size(px(11.5))
                                        .text_color(ink)
                                        .tip(tr(
                                            zh,
                                            "无损保留工作目录与终端上下文并切换智能体",
                                            "Hand off live PTY & git context to next agent",
                                        ))
                                        .on_press(cx, move |v, _, cx| {
                                            v.perform_handoff(idx, cx);
                                        })
                                        .child(handoff_icon(13., ink))
                                        .child(tr(zh, "跨智能体交接", "Handoff")),
                                    )
                                    .child(
                                        Tactile::ghost("kst-sess-copy", hov_bg, hov_bg, dark)
                                            .size(px(28.))
                                            .radius(6.)
                                            .justify_center()
                                            .tip(tr(zh, "复制远端接入命令", "Copy attach command"))
                                            .on_press(cx, move |v, _, cx| {
                                                v.attach_copied = !v.attach_copied;
                                                let zh = is_zh(cx);
                                                v.toast = Some(ToastNotice::show(
                                                    if zh {
                                                        format!(
                                                            "✓ 已复制接入命令: kstudio attach {machine}/s{idx}"
                                                        )
                                                    } else {
                                                        format!(
                                                            "✓ Copied: kstudio attach {machine}/s{idx}"
                                                        )
                                                    },
                                                    false,
                                                    cx,
                                                ));
                                                cx.notify();
                                            })
                                            .child(morph_toggle_icon(
                                                "kst-copy-morph",
                                                [Glyph::Copy, Glyph::Check],
                                                self.attach_copied,
                                                13.,
                                                if self.attach_copied {
                                                    rgb(0x4ade80).into()
                                                } else {
                                                    muted.into()
                                                },
                                                stage_bg,
                                            )),
                                    )
                                    .child(
                                        Tactile::ghost("kst-sess-code", hov_bg, hov_bg, dark)
                                            .size(px(28.))
                                            .radius(6.)
                                            .justify_center()
                                            .tip(tr(zh, "在远端编辑器中打开", "Open in remote editor"))
                                            .on_press(cx, move |v, _, cx| {
                                                let zh = is_zh(cx);
                                                v.toast = Some(ToastNotice::show(
                                                    if zh {
                                                        format!("✓ 已通过 Remote-SSH 打开 {cwd}")
                                                    } else {
                                                        format!("✓ Opened {cwd} via Remote-SSH")
                                                    },
                                                    false,
                                                    cx,
                                                ));
                                                cx.notify();
                                            })
                                            .child(p_icon(ProIcon::Code, 13., muted)),
                                    )
                                    .child(
                                        Tactile::ghost(
                                            "kst-sess-stop",
                                            hsla(0., 0.84, 0.65, 0.14),
                                            hsla(0., 0.84, 0.65, 0.18),
                                            dark,
                                        )
                                        .h(px(28.))
                                        .px(px(9.))
                                        .radius(6.)
                                        .gap(px(5.))
                                        .text_size(px(11.5))
                                        .text_color(rgb(0xf87171))
                                        .tip(tr(zh, "分离并返回集群概览", "Detach to Overview"))
                                        .on_press(cx, |v, _, cx| {
                                            v.view = StudioView::Overview;
                                            cx.notify();
                                        })
                                        .child(power_icon(12.5, rgb(0xf87171)))
                                        .child(tr(zh, "结束", "End")),
                                    ),
                            ),
                    )
                    // Agent welcome box (`62-entity-session.png`)
                    .child(
                        div()
                            .w(px(410.))
                            .px(px(12.))
                            .py(px(8.))
                            .rounded(px(4.))
                            .border_1()
                            .border_color(banner_border)
                            .text_size(px(11.5))
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(6.))
                                    .child(div().text_color(banner_star).child("*"))
                                    .child(div().text_color(ink).child(format!(
                                        "{} {agent}!",
                                        tr(zh, "欢迎使用", "Welcome to")
                                    ))),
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
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .text_size(px(11.5))
                            .text_color(rgb(0xd97757))
                            .child(live_spinner(
                                "kst-prompt-spin",
                                any_streaming,
                                11.,
                                rgb(0xd97757).into(),
                            ))
                            .child(if any_streaming {
                                tr(
                                    zh,
                                    "正在同步远端 PTY 输出流…  (SSH ControlMaster · 60fps)",
                                    "Streaming remote PTY output…  (SSH ControlMaster · 60fps)",
                                )
                            } else {
                                tr(
                                    zh,
                                    "正在思考...  (12 秒 · 1.2k 令牌 · 按 Esc 中断)",
                                    "Thinking...  (12s · 1.2k tokens · Esc to interrupt)",
                                )
                            }),
                    )
                    // Terminal prompt input box (`> ` + typable `Editor`) + Quick PTY Command Chips
                    .child(
                        div()
                            .flex()
                            .flex_wrap()
                            .items_center()
                            .gap(px(8.))
                            .child(
                                div()
                                    .id("kst-pty-box")
                                    .w(px(390.))
                                    .h(px(30.))
                                    .px(px(10.))
                                    .rounded(px(4.))
                                    .border_1()
                                    .border_color(if dark {
                                        rgb(0x52525b)
                                    } else {
                                        rgb(0xd4d4d8)
                                    })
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
                            .children(quick_cmds.into_iter().map(|(cid, chip_lbl, head, out)| {
                                Tactile::soft(cid, btn_bg, sub.into(), dark)
                                    .outlined(border_c, border_hov)
                                    .h(px(26.))
                                    .px(px(9.))
                                    .radius(5.)
                                    .font_family("Fira Code")
                                    .text_size(px(10.5))
                                    .on_press(cx, move |v, _, cx| {
                                        v.push_streamed_log(idx, head, out, cx);
                                    })
                                    .child(chip_lbl)
                            })),
                    )
                    .child(div().text_size(px(11.)).text_color(muted).child(tr(
                        zh,
                        "? 查看快捷键 · 点击右侧指令芯片可实时流式执行",
                        "? for shortcuts · click quick chips to stream remote PTY commands",
                    ))),
            )
            .child(self.render_session_status_bar(idx, zh, dark))
    }

    fn render_session_status_bar(&self, idx: usize, zh: bool, dark: bool) -> impl IntoElement {
        let bar_bg = if dark { rgb(0x0d0d10) } else { rgb(0xf8f8fa) };
        let border_c = if dark { rgb(0x1f1f24) } else { rgb(0xe4e4e7) };
        let track_c: Hsla = if dark {
            rgb(0x27272e).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let cpu_fill: Hsla = rgb(0x60a5fa).into();
        let mem_fill: Hsla = rgb(0x34d399).into();
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let m_idx = Self::session_machine_index(idx);
        let m = &MACHINES[m_idx];
        let (cpu_pct, mem_pct) = self.machine_telemetry(m_idx);
        let agent = self.session_agent[idx];

        div()
            .h(px(28.))
            .w_full()
            .flex_none()
            .px(px(14.))
            .bg(bar_bg)
            .border_t_1()
            .border_color(border_c)
            .flex()
            .items_center()
            .justify_between()
            .font_family("Fira Code")
            .text_size(px(10.5))
            .text_color(muted)
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(10.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(5.))
                            .text_color(sub)
                            .child(div().size(px(6.)).rounded_full().bg(rgb(0x4ade80)))
                            .child(if self.ssh_mux {
                                format!("SSH·mux {} (12ms)", m.name)
                            } else {
                                format!("SSH {} (18ms)", m.name)
                            }),
                    )
                    .child(div().child("·"))
                    .child(div().text_color(sub).child(agent))
                    .child(div().child("·"))
                    .child(div().child(tr(zh, m.os_zh, m.os_en))),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(14.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(div().child(format!("CPU {cpu_pct}%")))
                            .child(div().w(px(52.)).child(pro_spring_bar(
                                ("kst-sb-cpu", idx),
                                cpu_pct as f32 / 100.0,
                                3.5,
                                99.,
                                track_c,
                                cpu_fill,
                            ))),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(div().child(format!("{} {mem_pct}%", tr(zh, "内存", "RAM"))))
                            .child(div().w(px(52.)).child(pro_spring_bar(
                                ("kst-sb-mem", idx),
                                mem_pct as f32 / 100.0,
                                3.5,
                                99.,
                                track_c,
                                mem_fill,
                            ))),
                    )
                    .child(div().child("PTY 132×38")),
            )
    }

    fn render_boxes_view(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg: Hsla = if dark {
            rgb(0x121215).into()
        } else {
            rgb(0xffffff).into()
        };
        let card_hov: Hsla = if dark {
            rgb(0x17171c).into()
        } else {
            rgb(0xfafafb).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x222227).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let border_hov: Hsla = if dark {
            rgb(0x3f3f48).into()
        } else {
            rgb(0xa1a1aa).into()
        };
        let track_c: Hsla = if dark {
            rgb(0x26262c).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let rows = [
            (
                "box-checkout-pr48",
                "Forge · libkrun MicroVM · 4 vCPU · 8 GiB",
                "acme/checkout · fix/pretax-coupon",
                "19ms warm start",
                0.46_f32,
                0usize,
            ),
            (
                "krun-cuda-eval",
                "Beacon · libkrun KVM · offline net",
                "acme/models · eval/int4-quant",
                "Auto-paused",
                0.18_f32,
                2usize,
            ),
            (
                "box-ios-sim",
                "Orbit · libkrun MicroVM · 2 vCPU · 4 GiB",
                "acme/ios-app · feat/storekit2",
                "Running",
                0.62_f32,
                1usize,
            ),
        ];

        let pri_fill: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let pri_ink: Hsla = if dark {
            rgb(0x09090b).into()
        } else {
            rgb(0xffffff).into()
        };

        div()
            .flex()
            .flex_col()
            .gap(px(12.))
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
                                    .text_size(px(18.))
                                    .font_weight(FontWeight::BOLD)
                                    .text_color(ink)
                                    .child(tr(
                                        zh,
                                        "KRun 硬件隔离微虚拟机沙箱",
                                        "KRun Hardware MicroVM Sandboxes",
                                    )),
                            )
                            .child(
                                div().text_size(px(11.5)).text_color(sub).child(tr(
                                    zh,
                                    "基于 WHP / HVF / KVM 与 16 槽位 cgroup2 暖池；1.2 ms 隔离调度与 FUSE-over-vsock 工作区挂载",
                                    "Hardware-isolated libkrun MicroVMs on WHP / HVF / KVM; 1.2ms warm pool & FUSE-over-vsock",
                                )),
                            ),
                    )
                    .child(
                        Tactile::primary("kst-box-new", pri_fill, pri_ink, dark)
                            .h(px(30.))
                            .px(px(12.))
                            .radius(7.)
                            .gap(px(6.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .on_press(cx, |v, _, cx| {
                                v.new_session_modal_open = true;
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Plus, 13., pri_ink))
                            .child(tr(zh, "新建任务箱", "New Box")),
                    ),
            )
            .children(
                rows.into_iter()
                    .enumerate()
                    .map(|(i, (name, spec, branch, state, load, target_sess))| {
                        let paused = self.box_paused[i];
                        let active_load = if paused { 0.04 } else { load };
                        let toggle_ink: Hsla = if paused {
                            rgb(0xfbbf24).into()
                        } else {
                            rgb(0x4ade80).into()
                        };
                        let toggle_bg = pro_mix_color(card_bg, toggle_ink, 0.10);

                        Tactile::outlined_card(
                            ("kst-box-card", i),
                            card_bg,
                            card_hov,
                            border_c,
                            border_hov,
                            dark,
                        )
                        .radius(8.)
                        .p(px(12.))
                        .flex_col()
                        .items_stretch()
                        .gap(px(9.))
                        .on_press(cx, move |v, _, cx| {
                            v.view = StudioView::Session(target_sess);
                            cx.notify();
                        })
                        .child(
                            div()
                                .w_full()
                                .flex()
                                .items_center()
                                .justify_between()
                                .child(
                                    div()
                                        .flex()
                                        .items_center()
                                        .gap(px(10.))
                                        .child(box_icon(
                                            17.,
                                            if paused {
                                                Hsla::from(muted)
                                            } else {
                                                rgb(0xf59e0b).into()
                                            },
                                        ))
                                        .child(
                                            div()
                                                .flex()
                                                .flex_col()
                                                .gap(px(1.))
                                                .child(
                                                    div()
                                                        .font_family("Fira Code")
                                                        .text_size(px(12.5))
                                                        .font_weight(FontWeight::BOLD)
                                                        .text_color(ink)
                                                        .child(name),
                                                )
                                                .child(
                                                    div()
                                                        .text_size(px(11.))
                                                        .text_color(sub)
                                                        .child(spec),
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
                                                .on_mouse_down(MouseButton::Left, |_, _, cx| {
                                                    cx.stop_propagation()
                                                })
                                                .child(
                                                    Tactile::soft(("kst-box-open", i), card_hov, ink.into(), dark)
                                                        .outlined(border_c, border_hov)
                                                        .h(px(27.))
                                                        .px(px(10.))
                                                        .radius(6.)
                                                        .gap(px(5.))
                                                        .text_size(px(11.))
                                                        .on_press(cx, move |v, _, cx| {
                                                            cx.stop_propagation();
                                                            v.box_paused[i] = false;
                                                            v.view = StudioView::Session(target_sess);
                                                            cx.notify();
                                                        })
                                                        .child(p_icon(ProIcon::Terminal, 12., sub))
                                                        .child(tr(zh, "进入终端", "Attach")),
                                                ),
                                        )
                                        .child(
                                            div()
                                                .on_mouse_down(MouseButton::Left, |_, _, cx| {
                                                    cx.stop_propagation()
                                                })
                                                .child(
                                                    Tactile::soft(
                                                        ("kst-box-btn", i),
                                                        toggle_bg,
                                                        toggle_ink,
                                                        dark,
                                                    )
                                                    .outlined(
                                                        toggle_ink.opacity(0.32),
                                                        toggle_ink.opacity(0.65),
                                                    )
                                                    .h(px(27.))
                                                    .px(px(10.))
                                                    .radius(6.)
                                                    .gap(px(6.))
                                                    .text_size(px(11.))
                                                    .on_press(cx, move |v, _, cx| {
                                                        cx.stop_propagation();
                                                        v.box_paused[i] = !v.box_paused[i];
                                                        v.bump_telemetry();
                                                        let now_paused = v.box_paused[i];
                                                        let msg = match (now_paused, is_zh(cx)) {
                                                            (true, true) => format!(
                                                                "⏸ 已冻结 {name} 内存快照并释放算力"
                                                            ),
                                                            (true, false) => format!(
                                                                "⏸ Paused {name} (CoW memory snapshot saved)"
                                                            ),
                                                            (false, true) => format!(
                                                                "▶ 已在 19ms 内唤醒 {name} 微虚拟机"
                                                            ),
                                                            (false, false) => format!(
                                                                "▶ Woke {name} MicroVM in 19ms"
                                                            ),
                                                        };
                                                        v.toast = Some(ToastNotice::show(
                                                            msg, false, cx,
                                                        ));
                                                        cx.notify();
                                                    })
                                                    .child(morph_toggle_icon(
                                                        ("kst-box-morph", i),
                                                        [Glyph::Play, Glyph::Pause],
                                                        !paused,
                                                        12.,
                                                        toggle_ink,
                                                        toggle_bg,
                                                    ))
                                                    .child(if paused {
                                                        tr(zh, "已休眠 · 唤醒", "Paused · Wake")
                                                    } else {
                                                        state
                                                    }),
                                                ),
                                        ),
                                ),
                        )
                        .child(
                            div()
                                .w_full()
                                .flex()
                                .items_center()
                                .justify_between()
                                .gap(px(14.))
                                .text_size(px(10.5))
                                .text_color(muted)
                                .child(div().font_family("Fira Code").child(branch))
                                .child(
                                    div()
                                        .w(px(150.))
                                        .flex()
                                        .items_center()
                                        .gap(px(7.))
                                        .child(div().child(if paused {
                                            "0% vCPU"
                                        } else {
                                            "Active"
                                        }))
                                        .child(div().flex_1().child(pro_spring_bar(
                                            ("kst-box-bar", i),
                                            active_load,
                                            3.,
                                            99.,
                                            track_c,
                                            toggle_ink,
                                        ))),
                                ),
                        )
                    }),
            )
    }

    fn render_runners_view(
        &self,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let card_bg: Hsla = if dark {
            rgb(0x121215).into()
        } else {
            rgb(0xffffff).into()
        };
        let card_hov: Hsla = if dark {
            rgb(0x17171c).into()
        } else {
            rgb(0xfafafb).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x222227).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let border_hov: Hsla = if dark {
            rgb(0x3f3f48).into()
        } else {
            rgb(0xa1a1aa).into()
        };
        let track_c: Hsla = if dark {
            rgb(0x26262c).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let runners = [
            (
                "forge-01",
                "Forge · macOS-arm64, xcode-16",
                "acme/checkout · e2e-playwright (#842)",
                0.74_f32,
                0usize,
            ),
            (
                "forge-03",
                "Forge · macOS-arm64, krun",
                "Idle · awaiting workflow_dispatch",
                0.38_f32,
                0usize,
            ),
            (
                "orbit-xcode-01",
                "Orbit · macOS-arm64, ios-sim",
                "acme/ios-app · storekit-verify (#319)",
                0.66_f32,
                1usize,
            ),
            (
                "beacon-gpu-01",
                "Beacon · linux-x64, gpu, cuda-12",
                "acme/models · train (small) (#108)",
                0.88_f32,
                2usize,
            ),
        ];

        let pri_fill: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let pri_ink: Hsla = if dark {
            rgb(0x09090b).into()
        } else {
            rgb(0xffffff).into()
        };

        let online_count = self.runner_online.iter().filter(|&&on| on).count() + 5;

        div()
            .flex()
            .flex_col()
            .gap(px(12.))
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
                                    .text_size(px(18.))
                                    .font_weight(FontWeight::BOLD)
                                    .text_color(ink)
                                    .child(if zh {
                                        format!("自建 GitHub Runner 队列 ({online_count} 台在线)")
                                    } else {
                                        format!("Self-Hosted GitHub Runners ({online_count} online)")
                                    }),
                            )
                            .child(div().text_size(px(11.5)).text_color(sub).child(tr(
                                zh,
                                "跨 macOS 与 Linux 裸金属节点的低延迟 CI 执行池，每次构建在全新一次性 KRun 微虚拟机隔离运行",
                                "Ephemeral KRun MicroVM CI runners across macOS & Linux fleet nodes",
                            ))),
                    )
                    .child(
                        Tactile::primary("kst-run-wakeall", pri_fill, pri_ink, dark)
                            .h(px(30.))
                            .px(px(12.))
                            .radius(7.)
                            .gap(px(6.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .on_press(cx, |v, _, cx| {
                                v.runner_online = [true; 4];
                                v.alerts_resolved[0] = true;
                                v.alerts_resolved[1] = true;
                                v.bump_telemetry();
                                let zh = is_zh(cx);
                                v.toast = Some(ToastNotice::show(
                                    tr(
                                        zh,
                                        "✓ 已唤醒全部离线 Runner 并调度排队任务",
                                        "✓ All fleet runners online & queued jobs scheduled",
                                    ),
                                    false,
                                    cx,
                                ));
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Bolt, 13., pri_ink))
                            .child(tr(zh, "调度全部 Runner", "Wake All Runners")),
                    ),
            )
            .children(
                runners
                    .into_iter()
                    .enumerate()
                    .map(|(i, (name, labels, job, load, sess_idx))| {
                        let online = self.runner_online[i];
                        let tone: Hsla = if online {
                            rgb(0x4ade80).into()
                        } else {
                            rgb(0xfbbf24).into()
                        };

                        Tactile::outlined_card(
                            ("kst-runner-card", i),
                            card_bg,
                            card_hov,
                            border_c,
                            border_hov,
                            dark,
                        )
                        .radius(8.)
                        .p(px(11.))
                        .justify_between()
                        .on_press(cx, move |v, _, cx| {
                            v.view = StudioView::Session(sess_idx);
                            cx.notify();
                        })
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(10.))
                                .child(workflow_icon(16., tone))
                                .child(
                                    div()
                                        .flex()
                                        .flex_col()
                                        .gap(px(1.))
                                        .child(
                                            div()
                                                .flex()
                                                .items_center()
                                                .gap(px(8.))
                                                .child(
                                                    div()
                                                        .font_family("Fira Code")
                                                        .text_size(px(12.))
                                                        .font_weight(FontWeight::BOLD)
                                                        .text_color(ink)
                                                        .child(name),
                                                )
                                                .child(
                                                    div()
                                                        .font_family("Fira Code")
                                                        .text_size(px(10.5))
                                                        .text_color(muted)
                                                        .child(labels),
                                                ),
                                        )
                                        .child(
                                            div()
                                                .text_size(px(11.))
                                                .text_color(sub)
                                                .child(if online {
                                                    job
                                                } else {
                                                    tr(zh, "服务未运行 · 点击右侧启动", "Service stopped · click Start")
                                                }),
                                        ),
                                ),
                        )
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(10.))
                                .child(
                                    div().w(px(86.)).child(pro_spring_bar(
                                        ("kst-run-bar", i),
                                        if online { load } else { 0.04 },
                                        3.,
                                        99.,
                                        track_c,
                                        tone,
                                    )),
                                )
                                .child(
                                    div()
                                        .on_mouse_down(MouseButton::Left, |_, _, cx| {
                                            cx.stop_propagation()
                                        })
                                        .child(
                                            Tactile::soft(
                                                ("kst-run-act", i),
                                                pro_mix_color(card_bg, tone, 0.10),
                                                tone,
                                                dark,
                                            )
                                            .outlined(tone.opacity(0.32), tone.opacity(0.65))
                                            .h(px(26.))
                                            .px(px(10.))
                                            .radius(6.)
                                            .gap(px(5.))
                                            .text_size(px(11.))
                                            .on_press(cx, move |v, _, cx| {
                                                cx.stop_propagation();
                                                v.runner_online[i] = !v.runner_online[i];
                                                v.bump_telemetry();
                                                let now_on = v.runner_online[i];
                                                let msg = match (now_on, is_zh(cx)) {
                                                    (true, true) => {
                                                        format!("▶ Runner {name} 已上线并开始接收任务")
                                                    }
                                                    (true, false) => {
                                                        format!("▶ Runner {name} started & listening")
                                                    }
                                                    (false, true) => {
                                                        format!("⏸ Runner {name} 已安全排空并暂停")
                                                    }
                                                    (false, false) => {
                                                        format!("⏸ Runner {name} drained & paused")
                                                    }
                                                };
                                                v.toast = Some(ToastNotice::show(msg, false, cx));
                                                cx.notify();
                                            })
                                            .child(morph_toggle_icon(
                                                ("kst-run-morph", i),
                                                [Glyph::Play, Glyph::Pause],
                                                online,
                                                11.5,
                                                tone,
                                                card_bg,
                                            ))
                                            .child(if online {
                                                tr(zh, "运行中", "Online")
                                            } else {
                                                tr(zh, "启动", "Start")
                                            }),
                                        ),
                                ),
                        )
                    }),
            )
    }

    fn render_new_session_modal(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> AnyElement {
        let modal_open = self.new_session_modal_open;
        let card_bg: Hsla = if dark {
            rgb(0x141418).into()
        } else {
            rgb(0xffffff).into()
        };
        let track_bg: Hsla = if dark {
            rgb(0x0b0b0e).into()
        } else {
            rgb(0xf4f4f5).into()
        };
        let pill_bg: Hsla = if dark {
            rgb(0x25252c).into()
        } else {
            rgb(0xffffff).into()
        };
        let border_c: Hsla = if dark {
            rgb(0x2a2a32).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let hov_bg: Hsla = if dark {
            hsla(0., 0., 1., 0.07)
        } else {
            hsla(0., 0., 0., 0.045)
        };
        let pri_fill: Hsla = if dark {
            rgb(0xf4f4f5).into()
        } else {
            rgb(0x18181b).into()
        };
        let pri_ink: Hsla = if dark {
            rgb(0x09090b).into()
        } else {
            rgb(0xffffff).into()
        };
        let ink = if dark { rgb(0xf4f4f5) } else { rgb(0x18181b) };
        let sub = if dark { rgb(0xa1a1aa) } else { rgb(0x52525b) };
        let muted = if dark { rgb(0x71717a) } else { rgb(0x9ca3af) };

        let mach_sensor = pro_selection_sensor();
        let agent_sensor = pro_selection_sensor();
        let sel_mach = self.modal_machine.min(2);
        let sel_agent = self.modal_agent.min(2);
        let (_, mach_os, mach_cwd, _) = MODAL_MACHINES[sel_mach];

        let mach_strip =
            div()
                .relative()
                .p(px(3.))
                .rounded(px(8.))
                .bg(track_bg)
                .border_1()
                .border_color(border_c)
                .flex()
                .items_center()
                .gap(px(3.))
                .child(pro_pill_indicator(
                    "kst-ns-mach-pill",
                    format!("m-{sel_mach}"),
                    mach_sensor.clone(),
                    6.,
                    pill_bg,
                    Some(border_c),
                    true,
                ))
                .children(MODAL_MACHINES.into_iter().enumerate().map(
                    |(i, (m_name, _, _, kind))| {
                        let active = sel_mach == i;
                        Tactile::ghost(("kst-ns-m", i), hov_bg, transparent_black(), dark)
                            .flex_1()
                            .h(px(30.))
                            .radius(6.)
                            .justify_center()
                            .gap(px(6.))
                            .text_size(px(12.))
                            .font_weight(if active {
                                FontWeight::SEMIBOLD
                            } else {
                                FontWeight::NORMAL
                            })
                            .text_color(if active { ink } else { sub })
                            .on_press(cx, move |v, _, cx| {
                                v.modal_machine = i;
                                cx.notify();
                            })
                            .when(active, |d| d.child(pro_mark_selected(&mach_sensor)))
                            .child(Self::device_icon(
                                kind,
                                13.,
                                if active { ink.into() } else { muted.into() },
                            ))
                            .child(m_name)
                    },
                ));

        let agent_strip = div()
            .relative()
            .p(px(3.))
            .rounded(px(8.))
            .bg(track_bg)
            .border_1()
            .border_color(border_c)
            .flex()
            .items_center()
            .gap(px(3.))
            .child(pro_pill_indicator(
                "kst-ns-agent-pill",
                format!("a-{sel_agent}"),
                agent_sensor.clone(),
                6.,
                pill_bg,
                Some(border_c),
                true,
            ))
            .children(AGENTS.into_iter().enumerate().map(|(i, a_name)| {
                let active = sel_agent == i;
                Tactile::ghost(("kst-ns-a", i), hov_bg, transparent_black(), dark)
                    .flex_1()
                    .h(px(30.))
                    .radius(6.)
                    .justify_center()
                    .gap(px(6.))
                    .text_size(px(11.5))
                    .font_weight(if active {
                        FontWeight::SEMIBOLD
                    } else {
                        FontWeight::NORMAL
                    })
                    .text_color(if active { ink } else { sub })
                    .on_press(cx, move |v, _, cx| {
                        v.modal_agent = i;
                        cx.notify();
                    })
                    .when(active, |d| d.child(pro_mark_selected(&agent_sensor)))
                    .child(Self::agent_mark(a_name, 12.5, dark))
                    .child(a_name)
            }));

        let dialog_card = div()
            .id("kst-ns-dialog")
            .w(px(430.))
            .p(px(16.))
            .rounded(px(10.))
            .bg(card_bg)
            .border_1()
            .border_color(border_c)
            .shadow_lg()
            .on_mouse_down(MouseButton::Left, |_, _, cx| cx.stop_propagation())
            .flex()
            .flex_col()
            .gap(px(12.))
            .child(
                div()
                    .flex()
                    .items_start()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap(px(2.))
                            .child(
                                div()
                                    .text_size(px(14.5))
                                    .font_weight(FontWeight::BOLD)
                                    .text_color(ink)
                                    .child(tr(zh, "新建远端智能体会话", "New Remote Agent Session")),
                            )
                            .child(div().text_size(px(11.)).text_color(muted).child(tr(
                                zh,
                                "通过 SSH 多路复用在目标机器启动持久化 PTY 会话",
                                "Start a persistent PTY agent session over multiplexed SSH",
                            ))),
                    )
                    .child(
                        Tactile::ghost("kst-ns-close", hov_bg, hov_bg, dark)
                            .size(px(24.))
                            .radius(6.)
                            .justify_center()
                            .on_press(cx, |v, _, cx| {
                                v.new_session_modal_open = false;
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Close, 13., muted)),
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
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(sub)
                            .child(tr(zh, "目标机器", "Target Machine")),
                    )
                    .child(mach_strip),
            )
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap(px(5.))
                    .child(
                        div()
                            .text_size(px(11.))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(sub)
                            .child(tr(zh, "智能体 CLI", "Agent CLI")),
                    )
                    .child(agent_strip),
            )
            .child(
                div()
                    .px(px(10.))
                    .py(px(7.))
                    .rounded(px(6.))
                    .bg(track_bg)
                    .border_1()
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
                            .text_color(ink)
                            .child(p_icon(ProIcon::Folder, 12., muted))
                            .child(mach_cwd),
                    )
                    .child(div().text_size(px(10.)).text_color(muted).child(mach_os)),
            )
            .child(
                div()
                    .pt(px(2.))
                    .flex()
                    .items_center()
                    .justify_end()
                    .gap(px(8.))
                    .child(
                        Tactile::ghost("kst-ns-cancel", hov_bg, hov_bg, dark)
                            .h(px(30.))
                            .px(px(12.))
                            .radius(7.)
                            .text_size(px(12.))
                            .text_color(sub)
                            .on_press(cx, |v, _, cx| {
                                v.new_session_modal_open = false;
                                cx.notify();
                            })
                            .child(tr(zh, "取消", "Cancel")),
                    )
                    .child(
                        Tactile::primary("kst-ns-launch", pri_fill, pri_ink, dark)
                            .h(px(30.))
                            .px(px(14.))
                            .radius(7.)
                            .gap(px(6.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .on_press(cx, |v, _, cx| {
                                let target_idx = v.modal_machine.min(2);
                                let chosen_agent = AGENTS[v.modal_agent.min(2)];
                                let host_name = MODAL_MACHINES[target_idx].0;
                                v.session_agent[target_idx] = chosen_agent;
                                v.new_session_modal_open = false;
                                v.view = StudioView::Session(target_idx);
                                let zh = is_zh(cx);
                                let log_detail = if zh {
                                    format!(
                                        "✓ 已在 {host_name} 上挂载远端 PTY 会话 ({chosen_agent})"
                                    )
                                } else {
                                    format!(
                                        "✓ Attached remote PTY session on {host_name} ({chosen_agent})"
                                    )
                                };
                                v.push_streamed_log(
                                    target_idx,
                                    format!("Attach({chosen_agent} @ {host_name})"),
                                    log_detail,
                                    cx,
                                );
                                let toast_msg = if zh {
                                    format!(
                                        "✓ 已在 {host_name} 启动 {chosen_agent} 远端会话"
                                    )
                                } else {
                                    format!(
                                        "✓ Launched {chosen_agent} session on {host_name}"
                                    )
                                };
                                v.toast = Some(ToastNotice::show(toast_msg, false, cx));
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Terminal, 13., pri_ink))
                            .child(tr(zh, "启动远端会话", "Launch Remote Session")),
                    ),
            );

        let dismiss = cx.listener(|v, _: &MouseDownEvent, _, cx| {
            v.new_session_modal_open = false;
            cx.notify();
        });

        pro_presence("kst-ns-pres", modal_open, 0.22, 0.15, move |amt| {
            div()
                .id("kst-ns-backdrop")
                .absolute()
                .inset_0()
                .opacity(amt)
                .when(modal_open, |d| {
                    d.occlude().on_mouse_down(MouseButton::Left, dismiss)
                })
                .child(pro_modal_appear(
                    "kst-ns-appear",
                    "ns-dialog",
                    if dark { 0.56 } else { 0.34 },
                    dialog_card,
                ))
                .into_any_element()
        })
    }
}

impl Render for KStudioApp {
    fn render(&mut self, w: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = is_zh(cx);
        let dark = is_dark(cx);
        let stage_bg = if dark { rgb(0x09090b) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x222328) } else { rgb(0xe4e4e7) };
        let sash_line: Hsla = if dark {
            rgb(0x1f1f23).into()
        } else {
            rgb(0xe4e4e7).into()
        };
        let sash_grip: Hsla = if dark {
            rgb(0xa1a1aa).into()
        } else {
            rgb(0x52525b).into()
        };

        let target_side_w = if self.sidebar_open { 195. } else { 0. };
        let side_w = pro_spring_f32("kst-sidebar-w", target_side_w, 0.26, w, cx).clamp(0., 195.);

        let view_key: SharedString = match self.view {
            StudioView::Overview => "kst-v-overview".into(),
            StudioView::Session(idx) => format!("kst-v-session-{idx}").into(),
            StudioView::RuntimeBoxes => "kst-v-boxes".into(),
            StudioView::Runners => "kst-v-runners".into(),
        };

        let stage_body: AnyElement = match self.view {
            StudioView::Overview => div()
                .id("kst-ov-scroll")
                .size_full()
                .overflow_y_scroll()
                .px(px(16.))
                .py(px(14.))
                .child(self.render_overview(zh, dark, cx))
                .into_any_element(),
            StudioView::Session(idx) => {
                self.render_session(idx, zh, dark, w, cx).into_any_element()
            }
            StudioView::RuntimeBoxes => div()
                .id("kst-boxes-scroll")
                .size_full()
                .overflow_y_scroll()
                .px(px(16.))
                .py(px(14.))
                .child(self.render_boxes_view(zh, dark, cx))
                .into_any_element(),
            StudioView::Runners => div()
                .id("kst-runners-scroll")
                .size_full()
                .overflow_y_scroll()
                .px(px(16.))
                .py(px(14.))
                .child(self.render_runners_view(zh, dark, cx))
                .into_any_element(),
        };

        let modal_layer = self.render_new_session_modal(zh, dark, cx);
        let toast_layer = render_toast_notice(self.toast.as_ref(), dark, w, cx);

        div()
            .relative()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            .bg(stage_bg)
            .child(self.render_titlebar(side_w, zh, dark, cx))
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .child(self.render_activity_bar(zh, dark, cx))
                    .when(side_w > 0.5, |d| {
                        d.child(
                            div()
                                .w(px(side_w))
                                .h_full()
                                .flex_none()
                                .overflow_hidden()
                                .opacity((side_w / 140.).clamp(0., 1.))
                                .child(self.render_sidebar(zh, dark, cx)),
                        )
                    })
                    .child(pane_sash(
                        "kst-side-sash",
                        !self.sidebar_open,
                        sash_line,
                        sash_grip,
                        tr(zh, "折叠 / 展开侧边栏", "Toggle sidebar"),
                        cx,
                        |v, _, cx| {
                            v.sidebar_open = !v.sidebar_open;
                            cx.notify();
                        },
                    ))
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .min_h_0()
                            .child(pro_view_transition_fill(
                                "kst-stage-vtx",
                                view_key,
                                stage_body,
                            )),
                    ),
            )
            .child(modal_layer)
            .child(toast_layer)
    }
}
