//! Pixel-accurate interactive KStack Zeron Cluster Console (`App.tsx`, `AppSidebar.tsx`, `DeployPage.tsx`, `DashboardPage.tsx`).

use super::{
    icons::{
        box_icon, cloud_icon, flask_icon, gauge_icon, gpu_icon, heart_icon, kstack_mark,
        logout_icon, p_icon, server_icon, workflow_icon,
    },
    is_dark, is_zh, tr,
};
use gpui::{prelude::*, *};
use kui::primitives::{
    editor::{Editor, InputMode},
    pro_icons::ProIcon,
};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum NavPage {
    Overview,
    Monitor,
    Scheduling,
    Clouds,
    Nodes,
    Gpus,
    Models,
    Deploy,
    Deployments,
    Playground,
    ApiTokens,
}

#[derive(Clone)]
pub(super) struct DeploymentRow {
    name: SharedString,
    model: SharedString,
    engine: &'static str,
    public_name: SharedString,
    node: &'static str,
    sleeping: bool,
}

pub(super) struct KStackConsole {
    pub(super) page: NavPage,
    nav_collapsed: bool,
    assistant_open: bool,
    quick_mode: bool,
    pub(super) model_idx: usize,
    pub(super) chip_idx: usize,
    topo_idx: usize,
    pub(super) dgpu_share: bool,
    pub(super) gpu_mask: [bool; 8],
    pub(super) deployments: Vec<DeploymentRow>,
    pub(super) token_count: usize,
    name_editor: Entity<Editor>,
}

struct ModelPreset {
    id: &'static str,
    pub_name: &'static str,
    weight_gib: f32,
    engine_gib: f32,
    image: &'static str,
}

const MODELS: [ModelPreset; 4] = [
    ModelPreset {
        id: "Qwen/Qwen3-32B",
        pub_name: "qwen3-32b",
        weight_gib: 32.4,
        engine_gib: 3.6,
        image: "gpuworks/gpuworks-runner:cuda13.0-vllm0.30.0",
    },
    ModelPreset {
        id: "deepseek-ai/DeepSeek-R1-Distill-70B",
        pub_name: "deepseek-r1-70b",
        weight_gib: 39.8,
        engine_gib: 4.2,
        image: "gpuworks/gpuworks-runner:cuda13.0-sglang0.4.6",
    },
    ModelPreset {
        id: "Qwen/Qwen3-8B",
        pub_name: "qwen3-8b",
        weight_gib: 8.2,
        engine_gib: 2.0,
        image: "gpuworks/gpuworks-runner:cann8.1-vllm-ascend",
    },
    ModelPreset {
        id: "THUDM/GLM-4.5-Air",
        pub_name: "glm-4.5-air",
        weight_gib: 22.0,
        engine_gib: 3.1,
        image: "gpuworks/gpuworks-runner:ppu-sglang-mooncake",
    },
];

struct ChipPreset {
    zh_name: &'static str,
    en_name: &'static str,
    vram_gib: f32,
    node_name: &'static str,
}

const CHIPS: [ChipPreset; 4] = [
    ChipPreset {
        zh_name: "NVIDIA H800 · 80 GiB",
        en_name: "NVIDIA H800 · 80 GiB",
        vram_gib: 80.0,
        node_name: "hz-gpu-node-04",
    },
    ChipPreset {
        zh_name: "华为 Ascend 910C · 64 GiB",
        en_name: "Huawei Ascend 910C · 64 GiB",
        vram_gib: 64.0,
        node_name: "bj-ascend-02",
    },
    ChipPreset {
        zh_name: "平头哥 PPU ZW810E · 96 GiB",
        en_name: "T-Head PPU ZW810E · 96 GiB",
        vram_gib: 96.0,
        node_name: "sh-ppu-node-09",
    },
    ChipPreset {
        zh_name: "AMD MI300X · 192 GiB",
        en_name: "AMD MI300X · 192 GiB",
        vram_gib: 192.0,
        node_name: "sg-mi300x-01",
    },
];

impl KStackConsole {
    pub(super) fn new(w: &mut Window, cx: &mut Context<Self>) -> Self {
        let name_editor = cx.new(|cx| {
            let mut e = Editor::new("Deployment name", InputMode::Single, w, cx);
            e.font_size = 12.0;
            e.set_value("my-qwen", w, cx);
            e.set_placeholder("my-qwen");
            e
        });
        Self {
            page: NavPage::Deploy,
            nav_collapsed: false,
            assistant_open: false,
            quick_mode: true,
            model_idx: 0,
            chip_idx: 0,
            topo_idx: 0,
            dgpu_share: false,
            gpu_mask: [true, false, false, false, false, false, false, false],
            deployments: vec![
                DeploymentRow {
                    name: "qwen3-prod".into(),
                    model: "Qwen/Qwen3-32B".into(),
                    engine: "vllm · NIXL",
                    public_name: "qwen3-32b".into(),
                    node: "hz-gpu-node-04",
                    sleeping: false,
                },
                DeploymentRow {
                    name: "r1-ascend".into(),
                    model: "DeepSeek-R1-Distill-32B".into(),
                    engine: "vllm-ascend",
                    public_name: "deepseek-r1".into(),
                    node: "bj-ascend-02",
                    sleeping: false,
                },
                DeploymentRow {
                    name: "embed-bge-m3".into(),
                    model: "BAAI/bge-m3".into(),
                    engine: "sglang · dGPU",
                    public_name: "bge-m3".into(),
                    node: "hz-gpu-node-04",
                    sleeping: true,
                },
            ],
            token_count: 4,
            name_editor,
        }
    }

    fn selected_gpu_count(&self) -> usize {
        self.gpu_mask.iter().filter(|&&on| on).count().max(1)
    }

    /// Exact `.app-header` (`44px`, `background: var(--surface-base)` — `styles.css` lines 164–203).
    fn render_topbar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let base_bg = if dark { rgb(0x1b1b1b) } else { rgb(0xf5f5f5) };
        let sec_bg = if dark { rgb(0x292929) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x363636) } else { rgb(0xdcdcdc) };
        let hover_bg = if dark { rgb(0x2a2a2a) } else { rgb(0xeaeaea) };
        let ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };
        let muted = if dark { rgb(0xb8b8b8) } else { rgb(0x525252) };

        div()
            .h(px(44.))
            .w_full()
            .flex_none()
            .px(px(14.))
            .bg(base_bg)
            .flex()
            .items_center()
            .justify_between()
            // `.app-header-start` -> `Brand` (`kstack_mark` + `KStack` + hairline sep + console title)
            .child(
                div()
                    .id("ks-brand-home")
                    .cursor_pointer()
                    .flex()
                    .items_center()
                    .gap(px(9.))
                    .on_click(cx.listener(|v, _, _, cx| {
                        v.page = NavPage::Overview;
                        cx.notify();
                    }))
                    .child(kstack_mark(20., dark))
                    .child(
                        div()
                            .text_size(px(15.))
                            .font_weight(FontWeight::BOLD)
                            .text_color(ink)
                            .child("KStack"),
                    )
                    .child(div().w(px(1.)).h(px(14.)).bg(border_c))
                    .child(div().text_size(px(12.)).text_color(muted).child(tr(
                        zh,
                        "异构算力与推理控制台",
                        "Inference Cluster Console",
                    ))),
            )
            // `.app-header-actions`: NoticeBell + `AssistantHeaderButton` + Language + UserMenu
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(8.))
                    .text_size(px(12.))
                    .text_color(muted)
                    .child(
                        div()
                            .p(px(5.))
                            .rounded(px(6.))
                            .hover(move |s| s.bg(hover_bg))
                            .child(p_icon(ProIcon::Bell, 14.5, muted)),
                    )
                    // Exact `AssistantHeaderButton` (`App.tsx` lines 171–180: hairline secondary button!)
                    .child(
                        div()
                            .id("ks-ai-assistant-btn")
                            .cursor_pointer()
                            .h(px(28.))
                            .px(px(10.))
                            .rounded(px(6.))
                            .bg(if self.assistant_open { ink } else { sec_bg })
                            .border_1()
                            .border_color(border_c)
                            .flex()
                            .items_center()
                            .gap(px(5.))
                            .text_size(px(11.5))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(if self.assistant_open {
                                if dark { rgb(0x111111) } else { rgb(0xffffff) }
                            } else {
                                ink
                            })
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.assistant_open = !v.assistant_open;
                                cx.notify();
                            }))
                            .child(p_icon(
                                ProIcon::Sparkles,
                                13.,
                                if self.assistant_open {
                                    if dark { rgb(0x111111) } else { rgb(0xffffff) }
                                } else {
                                    ink
                                },
                            ))
                            .child(tr(zh, "AI 助手", "Assistant")),
                    )
                    .child(
                        div()
                            .px(px(6.))
                            .py(px(4.))
                            .rounded(px(6.))
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .child(p_icon(ProIcon::Globe, 13.5, muted))
                            .child(tr(zh, "中文", "EN")),
                    )
                    .child(
                        div()
                            .px(px(6.))
                            .py(px(4.))
                            .rounded(px(6.))
                            .flex()
                            .items_center()
                            .gap(px(5.))
                            .child(p_icon(ProIcon::User, 13.5, muted))
                            .child("admin"),
                    )
                    .child(logout_icon(13.5, muted)),
            )
    }

    fn nav_icon(page: NavPage, color: Hsla) -> AnyElement {
        match page {
            NavPage::Overview => gauge_icon(14.5, color),
            NavPage::Monitor => heart_icon(14.5, color),
            NavPage::Scheduling => workflow_icon(14.5, color),
            NavPage::Clouds => cloud_icon(14.5, color),
            NavPage::Nodes => server_icon(14.5, color),
            NavPage::Gpus => gpu_icon(14.5, color),
            NavPage::Models => box_icon(14.5, color),
            NavPage::Deploy | NavPage::Deployments => p_icon(ProIcon::List, 14.5, color),
            NavPage::Playground => flask_icon(14.5, color),
            NavPage::ApiTokens => p_icon(ProIcon::KeyLock, 14.5, color),
        }
    }

    /// Exact `AppSidebar.tsx` + `navigation.tsx` (same `--surface-base` grey, no right border, footer collapse button).
    fn render_sidebar(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let sb_bg = if dark { rgb(0x1b1b1b) } else { rgb(0xf5f5f5) };
        let border_c = if dark { rgb(0x2e2e2e) } else { rgb(0xe2e2e2) };
        let group_c = if dark { rgb(0x8a8a8a) } else { rgb(0x737373) };
        let row_ink = if dark { rgb(0xd4d4d4) } else { rgb(0x333333) };
        let icon_c = if dark { rgb(0xa3a3a3) } else { rgb(0x666666) };
        // Exact `tokens.ts` line 151: `itemSelectedBg: colors.borderSoft`, `itemSelectedColor: colors.ink`
        let act_bg = if dark { rgb(0x2d2d2d) } else { rgb(0xe6e6e6) };
        let act_ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };
        let hover_bg = if dark { rgb(0x242424) } else { rgb(0xededed) };

        type NavGroup = (
            Option<(&'static str, &'static str)>,
            &'static [(NavPage, &'static str, &'static str)],
        );
        // Exact `navigation.tsx` lines 33–69!
        let groups: &[NavGroup] = &[
            (None, &[(NavPage::Overview, "概览", "Overview")]),
            (
                Some(("观测与分析", "Observability")),
                &[
                    (NavPage::Monitor, "监控中心", "Monitor"),
                    (NavPage::Scheduling, "调度拓扑", "Scheduling"),
                ],
            ),
            (
                Some(("计算资源", "Compute")),
                &[
                    (NavPage::Clouds, "外部平台", "Platforms"),
                    (NavPage::Nodes, "计算节点", "Nodes"),
                    (NavPage::Gpus, "GPU 设备", "GPUs"),
                ],
            ),
            (
                Some(("模型与镜像", "Models")),
                &[(NavPage::Models, "模型目录", "Models")],
            ),
            (
                Some(("推理服务", "Inference")),
                &[
                    (NavPage::Deploy, "创建部署", "Deploy"),
                    (NavPage::Deployments, "部署列表", "Deployments"),
                    (NavPage::Playground, "试验场", "Playground"),
                ],
            ),
            (
                Some(("平台管理", "Admin")),
                &[(NavPage::ApiTokens, "API 令牌", "API Keys")],
            ),
        ];

        let mut list = div()
            .flex_1()
            .min_h_0()
            .id("ks-side-scroll")
            .overflow_y_scroll()
            .px(px(8.))
            .pt(px(2.))
            .flex()
            .flex_col()
            .gap(px(8.));

        for (g_idx, (grp_lbl, rows)) in groups.iter().enumerate() {
            let mut sec = div().flex().flex_col().gap(px(2.));
            if !self.nav_collapsed
                && let Some((gzh, gen_s)) = grp_lbl
            {
                sec = sec.child(
                    div()
                        .px(px(9.))
                        .pb(px(1.))
                        .text_size(px(10.5))
                        .text_color(group_c)
                        .child(tr(zh, gzh, gen_s)),
                );
            }
            for (r_idx, (page, lzh, len)) in rows.iter().enumerate() {
                let active = self.page == *page;
                let target = *page;
                let nav_sel = format!("kstack-nav-{}-{}", g_idx, r_idx);
                let ic = Self::nav_icon(
                    target,
                    if active {
                        act_ink.into()
                    } else {
                        icon_c.into()
                    },
                );
                sec = sec.child(
                    div()
                        .id(("kstack-nav", g_idx * 10 + r_idx))
                        .debug_selector(move || nav_sel.clone())
                        .cursor_pointer()
                        .h(px(30.))
                        .px(px(9.))
                        .rounded(px(8.))
                        .flex()
                        .items_center()
                        .gap(px(8.))
                        .bg(if active { act_bg } else { rgba(0x00000000) })
                        .text_color(if active { act_ink } else { row_ink })
                        .font_weight(if active {
                            FontWeight::MEDIUM
                        } else {
                            FontWeight::NORMAL
                        })
                        .hover(move |s| if active { s } else { s.bg(hover_bg) })
                        .on_click(cx.listener(move |v, _, _, cx| {
                            v.page = target;
                            cx.notify();
                        }))
                        .child(ic)
                        .when(!self.nav_collapsed, |d| {
                            d.child(div().text_size(px(12.)).child(tr(zh, lzh, len)))
                        }),
                );
            }
            list = list.child(sec);
        }

        div()
            .w(px(if self.nav_collapsed { 48. } else { 182. }))
            .h_full()
            .flex_none()
            .bg(sb_bg)
            .flex()
            .flex_col()
            .justify_between()
            .child(list)
            // Exact `SidebarFooter` (`AppSidebar.tsx` lines 72–86)
            .child(
                div()
                    .mx(px(8.))
                    .pt(px(6.))
                    .pb(px(10.))
                    .border_t_1()
                    .border_color(border_c)
                    .child(
                        div()
                            .id("ks-collapse-nav")
                            .cursor_pointer()
                            .h(px(28.))
                            .px(px(8.))
                            .rounded(px(6.))
                            .hover(move |s| s.bg(hover_bg))
                            .flex()
                            .items_center()
                            .gap(px(8.))
                            .text_size(px(11.5))
                            .text_color(group_c)
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.nav_collapsed = !v.nav_collapsed;
                                cx.notify();
                            }))
                            .child(p_icon(ProIcon::SidebarLeft, 14., icon_c))
                            .when(!self.nav_collapsed, |d| {
                                d.child(tr(zh, "收起导航", "Collapse"))
                            }),
                    ),
            )
    }

    /// Exact `PageHeader.tsx` + `styles.css` lines 218–226 (`4×18` vertical brand bar before `18px/600` title!).
    fn page_header(
        crumb: Option<&str>,
        title: &str,
        desc: &str,
        right: Option<AnyElement>,
        dark: bool,
    ) -> Div {
        let brand_c = if dark { rgb(0xf2f2f2) } else { rgb(0x1a1a1a) };
        let ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };
        let muted = if dark { rgb(0xa3a3a3) } else { rgb(0x666666) };

        div()
            .flex()
            .items_start()
            .justify_between()
            .gap(px(12.))
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap(px(3.))
                    .when_some(crumb, |d, c| {
                        d.child(
                            div()
                                .text_size(px(11.))
                                .text_color(muted)
                                .child(c.to_owned()),
                        )
                    })
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(8.))
                            .child(div().w(px(4.)).h(px(17.)).rounded(px(2.)).bg(brand_c))
                            .child(
                                div()
                                    .text_size(px(16.5))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(ink)
                                    .child(title.to_owned()),
                            ),
                    )
                    .child(
                        div()
                            .text_size(px(11.5))
                            .text_color(muted)
                            .child(desc.to_owned()),
                    ),
            )
            .when_some(right, |d, el| d.child(el))
    }

    fn render_deploy_page(&self, zh: bool, dark: bool, cx: &mut Context<Self>) -> impl IntoElement {
        let card_bg = if dark { rgb(0x252525) } else { rgb(0xffffff) };
        let tray_bg = if dark { rgb(0x1b1b1b) } else { rgb(0xf5f5f5) };
        let input_bg = if dark { rgb(0x1b1b1b) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x383838) } else { rgb(0xe2e2e2) };
        let brand_bg = if dark { rgb(0xf2f2f2) } else { rgb(0x1a1a1a) };
        let brand_fg = if dark { rgb(0x111111) } else { rgb(0xffffff) };
        let muted = if dark { rgb(0xa3a3a3) } else { rgb(0x666666) };
        let ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };

        let model = &MODELS[self.model_idx];
        let chip = &CHIPS[self.chip_idx];
        let gpus = self.selected_gpu_count() as f32;
        let cap_per_gpu = if self.dgpu_share {
            chip.vram_gib * 0.60
        } else {
            chip.vram_gib
        };
        let total_cap = cap_per_gpu * gpus;
        let required = model.weight_gib + model.engine_gib;
        let kv_pool = (total_cap - required).max(0.0);
        let fits = total_cap >= required + 4.0;

        // Zeron Segmented (`tokens.ts` lines 167–173: `trackBg: colors.canvas`, `itemSelectedBg: colors.primary`)
        let mode_switch = div()
            .p(px(2.))
            .rounded(px(7.))
            .bg(tray_bg)
            .border_1()
            .border_color(border_c)
            .flex()
            .items_center()
            .gap(px(2.))
            .child(
                div()
                    .id("ks-mode-quick")
                    .cursor_pointer()
                    .px(px(10.))
                    .py(px(4.))
                    .rounded(px(5.))
                    .bg(if self.quick_mode {
                        brand_bg
                    } else {
                        rgba(0x00000000)
                    })
                    .text_size(px(11.5))
                    .font_weight(FontWeight::MEDIUM)
                    .text_color(if self.quick_mode { brand_fg } else { muted })
                    .on_click(cx.listener(|v, _, _, cx| {
                        v.quick_mode = true;
                        cx.notify();
                    }))
                    .child(tr(zh, "快捷部署", "Quick")),
            )
            .child(
                div()
                    .id("ks-mode-expert")
                    .cursor_pointer()
                    .px(px(10.))
                    .py(px(4.))
                    .rounded(px(5.))
                    .bg(if !self.quick_mode {
                        brand_bg
                    } else {
                        rgba(0x00000000)
                    })
                    .text_size(px(11.5))
                    .font_weight(FontWeight::MEDIUM)
                    .text_color(if !self.quick_mode { brand_fg } else { muted })
                    .on_click(cx.listener(|v, _, _, cx| {
                        v.quick_mode = false;
                        cx.notify();
                    }))
                    .child(tr(zh, "专家部署", "Expert")),
            )
            .into_any_element();

        let modes = [
            (
                tr(zh, "自动选择", "Auto Select"),
                tr(zh, "按显存与拓扑匹配", "Match VRAM & topo"),
            ),
            (
                tr(zh, "手动指定", "Manual Pin"),
                tr(zh, "选择节点与 GPU", "Pick node & GPUs"),
            ),
            (
                tr(zh, "多机协同", "Multi-Node"),
                tr(zh, "2 台计算节点", "2 compute nodes"),
            ),
            (
                tr(zh, "PD 分离", "PD Disagg"),
                tr(zh, "Prefill / Decode", "Prefill / Decode"),
            ),
        ];
        let mut mode_cards = div().flex().flex_wrap().gap(px(6.));
        for (idx, (t1, t2)) in modes.iter().enumerate() {
            let sel = self.topo_idx == idx;
            mode_cards = mode_cards.child(
                div()
                    .id(("ks-topo-card", idx))
                    .cursor_pointer()
                    .px(px(9.))
                    .py(px(6.))
                    .rounded(px(6.))
                    .bg(if sel { tray_bg } else { input_bg })
                    .border_1()
                    .border_color(if sel { brand_bg } else { border_c })
                    .flex()
                    .flex_col()
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.topo_idx = idx;
                        if idx >= 2 {
                            v.gpu_mask[1] = true;
                        }
                        cx.notify();
                    }))
                    .child(
                        div()
                            .text_size(px(11.5))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(ink)
                            .child(*t1),
                    )
                    .child(div().text_size(px(10.)).text_color(muted).child(*t2)),
            );
        }

        let mut gpu_slots = div().flex().items_center().gap(px(4.));
        for g in 0..8usize {
            let on = self.gpu_mask[g];
            gpu_slots = gpu_slots.child(
                div()
                    .id(("ks-gpu-slot", g))
                    .cursor_pointer()
                    .size(px(21.))
                    .rounded(px(4.))
                    .bg(if on { brand_bg } else { input_bg })
                    .border_1()
                    .border_color(if on { brand_bg } else { border_c })
                    .flex()
                    .items_center()
                    .justify_center()
                    .font_family("Fira Code")
                    .text_size(px(10.))
                    .text_color(if on { brand_fg } else { muted })
                    .on_click(cx.listener(move |v, _, _, cx| {
                        v.gpu_mask[g] = !v.gpu_mask[g];
                        if v.gpu_mask.iter().all(|&x| !x) {
                            v.gpu_mask[g] = true;
                        }
                        cx.notify();
                    }))
                    .child(format!("{g}")),
            );
        }

        let w_ratio = (model.weight_gib / total_cap).clamp(0.08, 0.80);
        let e_ratio = (model.engine_gib / total_cap).clamp(0.05, 0.16);
        let k_ratio = (1.0 - w_ratio - e_ratio).max(0.04);

        let req_label = |txt: &'static str| {
            div()
                .flex()
                .items_center()
                .gap(px(3.))
                .text_size(px(11.5))
                .child(div().text_color(rgb(0xef4444)).child("*"))
                .child(div().text_color(ink).child(txt))
        };

        // `.deploy-config-layout`: Left `.deploy-config-inputs` + Right `264px` `.deploy-config-evaluation` (`deployLayout.css`!)
        div()
            .flex()
            .flex_col()
            .gap(px(12.))
            .child(Self::page_header(
                Some(tr(zh, "推理服务 / 部署列表 / 创建部署", "Inference / Deployments / Create")),
                tr(zh, "创建部署", "Deploy Model"),
                tr(
                    zh,
                    "选择模型与目标芯片，启动前自动评估权重、引擎开销与 KV Cache 显存容量",
                    "Select model and target accelerator; pre-validate weights, runtime overhead, and KV cache",
                ),
                Some(mode_switch),
                dark,
            ))
            .child(
                div()
                    .flex()
                    .items_start()
                    .gap(px(12.))
                    // Left `.deploy-config-inputs`
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .flex()
                            .flex_col()
                            .gap(px(10.))
                            // Card 1: Basic Configuration
                            .child(
                                div()
                                    .p(px(13.))
                                    .rounded(px(8.))
                                    .bg(card_bg)
                                    .border_1()
                                    .border_color(border_c)
                                    .flex()
                                    .flex_col()
                                    .gap(px(10.))
                                    .child(
                                        div()
                                            .text_size(px(13.))
                                            .font_weight(FontWeight::SEMIBOLD)
                                            .text_color(ink)
                                            .child(tr(zh, "基础配置", "Basic Configuration")),
                                    )
                                    .child(
                                        div()
                                            .flex()
                                            .gap(px(10.))
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(4.))
                                                    .child(req_label(tr(zh, "模型", "Model")))
                                                    .child(
                                                        div()
                                                            .id("ks-sel-model")
                                                            .cursor_pointer()
                                                            .h(px(32.))
                                                            .px(px(10.))
                                                            .rounded(px(6.))
                                                            .bg(input_bg)
                                                            .border_1()
                                                            .border_color(border_c)
                                                            .flex()
                                                            .items_center()
                                                            .justify_between()
                                                            .on_click(cx.listener(|v, _, _, cx| {
                                                                v.model_idx =
                                                                    (v.model_idx + 1) % MODELS.len();
                                                                cx.notify();
                                                            }))
                                                            .child(
                                                                div()
                                                                    .font_family("Fira Code")
                                                                    .text_size(px(11.5))
                                                                    .text_color(ink)
                                                                    .child(model.id),
                                                            )
                                                            .child(p_icon(
                                                                ProIcon::ChevronDown,
                                                                12.,
                                                                muted,
                                                            )),
                                                    ),
                                            )
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(4.))
                                                    .child(req_label(tr(zh, "目标芯片", "Target Chip")))
                                                    .child(
                                                        div()
                                                            .id("ks-sel-chip")
                                                            .cursor_pointer()
                                                            .h(px(32.))
                                                            .px(px(10.))
                                                            .rounded(px(6.))
                                                            .bg(input_bg)
                                                            .border_1()
                                                            .border_color(border_c)
                                                            .flex()
                                                            .items_center()
                                                            .justify_between()
                                                            .on_click(cx.listener(|v, _, _, cx| {
                                                                v.chip_idx =
                                                                    (v.chip_idx + 1) % CHIPS.len();
                                                                cx.notify();
                                                            }))
                                                            .child(
                                                                div()
                                                                    .text_size(px(11.5))
                                                                    .text_color(ink)
                                                                    .child(tr(
                                                                        zh,
                                                                        chip.zh_name,
                                                                        chip.en_name,
                                                                    )),
                                                            )
                                                            .child(p_icon(
                                                                ProIcon::ChevronDown,
                                                                12.,
                                                                muted,
                                                            )),
                                                    ),
                                            ),
                                    )
                                    .child(
                                        div()
                                            .flex()
                                            .gap(px(10.))
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(4.))
                                                    .child(req_label(tr(zh, "部署名称", "Name")))
                                                    .child(
                                                        div()
                                                            .id("ks-name-box")
                                                            .h(px(32.))
                                                            .px(px(10.))
                                                            .rounded(px(6.))
                                                            .bg(input_bg)
                                                            .border_1()
                                                            .border_color(border_c)
                                                            .flex()
                                                            .items_center()
                                                            .cursor(CursorStyle::IBeam)
                                                            .on_click(cx.listener(|v, _, win, cx| {
                                                                v.name_editor.update(cx, |e, cx| {
                                                                    e.focus(win, cx)
                                                                });
                                                            }))
                                                            .child(
                                                                div()
                                                                    .flex_1()
                                                                    .min_w_0()
                                                                    .h(px(20.))
                                                                    .text_color(ink)
                                                                    .child(self.name_editor.clone()),
                                                            ),
                                                    ),
                                            )
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(4.))
                                                    .child(
                                                        div()
                                                            .text_size(px(11.5))
                                                            .text_color(ink)
                                                            .child(tr(zh, "对外模型名", "Served ID")),
                                                    )
                                                    .child(
                                                        div()
                                                            .h(px(32.))
                                                            .px(px(10.))
                                                            .rounded(px(6.))
                                                            .bg(input_bg)
                                                            .border_1()
                                                            .border_color(border_c)
                                                            .flex()
                                                            .items_center()
                                                            .font_family("Fira Code")
                                                            .text_size(px(11.5))
                                                            .text_color(muted)
                                                            .child(model.pub_name),
                                                    ),
                                            ),
                                    ),
                            )
                            // Card 2: Node & GPU Placement
                            .child(
                                div()
                                    .p(px(13.))
                                    .rounded(px(8.))
                                    .bg(card_bg)
                                    .border_1()
                                    .border_color(border_c)
                                    .flex()
                                    .flex_col()
                                    .gap(px(9.))
                                    .child(
                                        div()
                                            .flex()
                                            .items_center()
                                            .justify_between()
                                            .child(
                                                div()
                                                    .text_size(px(13.))
                                                    .font_weight(FontWeight::SEMIBOLD)
                                                    .text_color(ink)
                                                    .child(tr(zh, "节点与加速卡调度", "Node & GPU Placement")),
                                            )
                                            .child(
                                                div()
                                                    .font_family("Fira Code")
                                                    .text_size(px(10.5))
                                                    .text_color(muted)
                                                    .child(model.image),
                                            ),
                                    )
                                    .child(mode_cards)
                                    .child(
                                        div()
                                            .p(px(9.))
                                            .rounded(px(6.))
                                            .bg(tray_bg)
                                            .border_1()
                                            .border_color(border_c)
                                            .flex()
                                            .items_center()
                                            .justify_between()
                                            .gap(px(8.))
                                            .child(
                                                div()
                                                    .flex()
                                                    .items_center()
                                                    .gap(px(7.))
                                                    .child(server_icon(14., ink))
                                                    .child(
                                                        div()
                                                            .font_family("Fira Code")
                                                            .text_size(px(11.5))
                                                            .font_weight(FontWeight::SEMIBOLD)
                                                            .text_color(ink)
                                                            .child(chip.node_name),
                                                    )
                                                    .child(
                                                        div()
                                                            .text_size(px(10.5))
                                                            .text_color(rgb(0x22c55e))
                                                            .child(tr(zh, "已匹配", "Matched")),
                                                    ),
                                            )
                                            .child(gpu_slots),
                                    ),
                            ),
                    )
                    // Right `.deploy-config-evaluation` (`DeployStepSummary.tsx` + `VRAMBreakdown`)
                    .child(
                        div()
                            .w(px(254.))
                            .flex_none()
                            .p(px(13.))
                            .rounded(px(8.))
                            .bg(card_bg)
                            .border_1()
                            .border_color(border_c)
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
                                            .text_size(px(13.))
                                            .font_weight(FontWeight::BOLD)
                                            .text_color(ink)
                                            .child(tr(zh, "配置评估", "Evaluation")),
                                    )
                                    .child(
                                        div()
                                            .px(px(6.))
                                            .py(px(1.5))
                                            .rounded(px(4.))
                                            .bg(if fits {
                                                rgba(0x22c55e22)
                                            } else {
                                                rgba(0xef444422)
                                            })
                                            .text_size(px(10.5))
                                            .font_weight(FontWeight::SEMIBOLD)
                                            .text_color(if fits {
                                                rgb(0x22c55e)
                                            } else {
                                                rgb(0xf87171)
                                            })
                                            .child(if fits {
                                                tr(zh, "✓ 校验通过", "✓ Passed")
                                            } else {
                                                tr(zh, "! 显存不足", "! Insufficient")
                                            }),
                                    ),
                            )
                            // Stacked `VRAMBreakdown` (`chart-2` `#22d3ee`, `chart-5` `#a78bfa`, `chart-4` `#34d399`)
                            .child(
                                div()
                                    .w_full()
                                    .h(px(8.))
                                    .rounded_full()
                                    .overflow_hidden()
                                    .flex()
                                    .child(div().h_full().w(relative(w_ratio)).bg(rgb(0x06b6d4)))
                                    .child(div().h_full().w(relative(e_ratio)).bg(rgb(0x8b5cf6)))
                                    .child(div().h_full().w(relative(k_ratio)).bg(rgb(0x10b981))),
                            )
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .gap(px(4.))
                                    .text_size(px(11.))
                                    .child(
                                        div()
                                            .flex()
                                            .justify_between()
                                            .text_color(muted)
                                            .child(tr(zh, "模型权重", "Weights"))
                                            .child(
                                                div()
                                                    .font_family("Fira Code")
                                                    .text_color(ink)
                                                    .child(format!("{:.1} GiB", model.weight_gib)),
                                            ),
                                    )
                                    .child(
                                        div()
                                            .flex()
                                            .justify_between()
                                            .text_color(muted)
                                            .child("KV Cache")
                                            .child(
                                                div()
                                                    .font_family("Fira Code")
                                                    .text_color(rgb(0x10b981))
                                                    .child(format!("{:.1} GiB", kv_pool)),
                                            ),
                                    )
                                    .child(
                                        div()
                                            .flex()
                                            .justify_between()
                                            .text_color(muted)
                                            .child(tr(zh, "可用上限", "Budget"))
                                            .child(
                                                div()
                                                    .font_family("Fira Code")
                                                    .text_color(ink)
                                                    .child(format!("{:.0} GiB", total_cap)),
                                            ),
                                    ),
                            )
                            .child(
                                div()
                                    .id("ks-dgpu-toggle")
                                    .cursor_pointer()
                                    .p(px(7.))
                                    .rounded(px(6.))
                                    .bg(tray_bg)
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(11.))
                                    .text_color(muted)
                                    .on_click(cx.listener(|v, _, _, cx| {
                                        v.dgpu_share = !v.dgpu_share;
                                        cx.notify();
                                    }))
                                    .child(tr(zh, "dGPU 60% 显存配额", "dGPU 60% quota"))
                                    .child(
                                        div()
                                            .font_family("Fira Code")
                                            .font_weight(FontWeight::BOLD)
                                            .text_color(if self.dgpu_share { ink } else { muted })
                                            .child(if self.dgpu_share { "ON" } else { "OFF" }),
                                    ),
                            )
                            .child(
                                div()
                                    .id("ks-launch-btn")
                                    .debug_selector(|| "ks-launch-btn".into())
                                    .cursor_pointer()
                                    .h(px(32.))
                                    .rounded(px(6.))
                                    .bg(brand_bg)
                                    .flex()
                                    .items_center()
                                    .justify_center()
                                    .text_size(px(12.))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(brand_fg)
                                    .on_click(cx.listener(move |v, _, _, cx| {
                                        if !fits {
                                            v.gpu_mask[1] = true;
                                            cx.notify();
                                            return;
                                        }
                                        let m = &MODELS[v.model_idx];
                                        let c = &CHIPS[v.chip_idx];
                                        let custom =
                                            v.name_editor.read(cx).value().trim().to_owned();
                                        let row_name = if custom.is_empty() {
                                            format!("{}-{}", m.pub_name, v.deployments.len() + 1)
                                        } else {
                                            custom
                                        };
                                        v.deployments.insert(
                                            0,
                                            DeploymentRow {
                                                name: row_name.into(),
                                                model: m.id.into(),
                                                engine: if v.dgpu_share {
                                                    "vllm · dGPU"
                                                } else {
                                                    "vllm · NIXL"
                                                },
                                                public_name: m.pub_name.into(),
                                                node: c.node_name,
                                                sleeping: false,
                                            },
                                        );
                                        v.page = NavPage::Deployments;
                                        cx.notify();
                                    }))
                                    .child(if fits {
                                        tr(zh, "创建推理部署", "Create Deployment")
                                    } else {
                                        tr(zh, "扩容至 2 张 GPU", "Add 2nd GPU")
                                    }),
                            ),
                    ),
            )
    }

    /// Exact `DashboardPage.tsx` + `OverviewParts.tsx` (`Block` grey tray `rounded-2xl` -> `Panel` `rounded-xl`).
    fn render_overview_page(&self, zh: bool, dark: bool) -> impl IntoElement {
        let tray_bg = if dark { rgb(0x171717) } else { rgb(0xf4f4f5) };
        let panel_bg = if dark { rgb(0x242424) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x333333) } else { rgb(0xe4e4e7) };
        let muted = if dark { rgb(0xa3a3a3) } else { rgb(0x666666) };
        let ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };

        let running_cnt = self.deployments.iter().filter(|d| !d.sleeping).count();
        let total_dep = self.deployments.len();
        let dep_s = format!("{running_cnt} / {total_dep}");

        // Exact `.monitor-signal-grid` (`styles.css` lines 25–95: 4 signal tiles with status dot + 22px tabular value!)
        let signals = [
            (
                tr(zh, "就绪副本", "Ready Replicas"),
                dep_s.as_str(),
                rgb(0x10b981),
                tr(zh, "全部通过 /v1 健康探针", "All /v1 probes healthy"),
            ),
            (
                tr(zh, "请求吞吐", "Request Rate"),
                "48.2 req/s",
                rgb(0x06b6d4),
                "Input 8,420 / Output 5,130 tok/s",
            ),
            (
                tr(zh, "首字延迟 P50", "TTFT P50"),
                "142 ms",
                rgb(0x10b981),
                tr(zh, "过去 6h 窗口稳定", "6h window steady"),
            ),
            (
                tr(zh, "集群总显存", "Fleet VRAM"),
                "320.9 TiB",
                rgb(0x8b5cf6),
                tr(zh, "1,003 节点 · 4,012 张卡", "1,003 nodes · 4,012 GPUs"),
            ),
        ];

        let mut sig_row = div().flex().gap(px(8.));
        for (lbl, val, dot_c, detail) in signals {
            sig_row = sig_row.child(
                div()
                    .flex_1()
                    .p(px(10.))
                    .rounded(px(8.))
                    .bg(panel_bg)
                    .border_1()
                    .border_color(border_c)
                    .flex()
                    .flex_col()
                    .gap(px(4.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(div().size(px(7.)).rounded_full().bg(dot_c))
                            .child(div().text_size(px(11.)).text_color(muted).child(lbl)),
                    )
                    .child(
                        div()
                            .font_family("Fira Code")
                            .text_size(px(18.))
                            .font_weight(FontWeight::BOLD)
                            .text_color(ink)
                            .child(val.to_owned()),
                    )
                    .child(div().text_size(px(10.5)).text_color(muted).child(detail)),
            );
        }

        // Vendor capacity rows (`OverviewParts.tsx` `vendorGroups`)
        let vendors = [
            (
                "NVIDIA H800 / A100",
                "2,400 GPUs · 192.0 TiB",
                0.72_f32,
                rgb(0x10b981),
            ),
            (
                "Huawei Ascend 910C",
                "960 NPUs · 61.4 TiB",
                0.58,
                rgb(0x06b6d4),
            ),
            (
                "T-Head PPU + AMD MI300X",
                "652 XPUs · 67.5 TiB",
                0.44,
                rgb(0x8b5cf6),
            ),
        ];

        div()
            .flex()
            .flex_col()
            .gap(px(12.))
            .child(Self::page_header(
                None,
                tr(zh, "概览", "Overview"),
                tr(
                    zh,
                    "集群实时推理信号、异构加速卡占用分布与存储健康状态",
                    "Live serving signals, heterogeneous card occupancy, and cluster capacity",
                ),
                None,
                dark,
            ))
            // `Block` 1: Serving Signals
            .child(
                div()
                    .p(px(10.))
                    .rounded(px(12.))
                    .bg(tray_bg)
                    .border_1()
                    .border_color(border_c)
                    .flex()
                    .flex_col()
                    .gap(px(8.))
                    .child(
                        div()
                            .px(px(4.))
                            .text_size(px(12.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(ink)
                            .child(tr(zh, "推理服务信号 (6h)", "Serving Signals (6h)")),
                    )
                    .child(sig_row),
            )
            // `Block` 2: Heterogeneous Fleet Composition
            .child(
                div()
                    .p(px(12.))
                    .rounded(px(12.))
                    .bg(panel_bg)
                    .border_1()
                    .border_color(border_c)
                    .flex()
                    .flex_col()
                    .gap(px(8.))
                    .child(
                        div()
                            .text_size(px(12.5))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(ink)
                            .child(tr(zh, "异构厂商算力分布", "Fleet Capacity by Vendor")),
                    )
                    .children(vendors.into_iter().map(|(name, cap, ratio, bar_c)| {
                        div()
                            .flex()
                            .flex_col()
                            .gap(px(4.))
                            .child(
                                div()
                                    .flex()
                                    .justify_between()
                                    .text_size(px(11.))
                                    .child(
                                        div()
                                            .font_weight(FontWeight::MEDIUM)
                                            .text_color(ink)
                                            .child(name),
                                    )
                                    .child(
                                        div().font_family("Fira Code").text_color(muted).child(cap),
                                    ),
                            )
                            .child(
                                div()
                                    .w_full()
                                    .h(px(6.))
                                    .rounded_full()
                                    .bg(tray_bg)
                                    .overflow_hidden()
                                    .child(div().h_full().w(relative(ratio)).bg(bar_c)),
                            )
                    })),
            )
    }

    fn render_deployments_page(
        &self,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let card_bg = if dark { rgb(0x252525) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x383838) } else { rgb(0xe2e2e2) };
        let brand_bg = if dark { rgb(0xf2f2f2) } else { rgb(0x1a1a1a) };
        let brand_fg = if dark { rgb(0x111111) } else { rgb(0xffffff) };
        let muted = if dark { rgb(0xa3a3a3) } else { rgb(0x666666) };
        let ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };

        let new_btn = div()
            .id("ks-dep-new")
            .cursor_pointer()
            .h(px(30.))
            .px(px(12.))
            .rounded(px(6.))
            .bg(brand_bg)
            .flex()
            .items_center()
            .gap(px(5.))
            .text_size(px(11.5))
            .font_weight(FontWeight::SEMIBOLD)
            .text_color(brand_fg)
            .on_click(cx.listener(|v, _, _, cx| {
                v.page = NavPage::Deploy;
                cx.notify();
            }))
            .child(p_icon(ProIcon::Plus, 12., brand_fg))
            .child(tr(zh, "创建部署", "Deploy Model"))
            .into_any_element();

        let mut rows = div().flex().flex_col();
        for (idx, dep) in self.deployments.iter().enumerate() {
            let sleeping = dep.sleeping;
            rows = rows.child(
                div()
                    .px(px(12.))
                    .py(px(9.))
                    .border_t_1()
                    .border_color(border_c)
                    .flex()
                    .items_center()
                    .justify_between()
                    .gap(px(8.))
                    .text_size(px(11.5))
                    .child(
                        div()
                            .w(px(120.))
                            .font_family("Fira Code")
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(ink)
                            .child(dep.name.clone()),
                    )
                    .child(
                        div()
                            .flex_1()
                            .font_family("Fira Code")
                            .text_color(muted)
                            .child(format!("{} -> {}", dep.model, dep.public_name)),
                    )
                    .child(div().w(px(100.)).text_color(muted).child(dep.engine))
                    .child(
                        div()
                            .w(px(108.))
                            .font_family("Fira Code")
                            .text_color(muted)
                            .child(dep.node),
                    )
                    .child(
                        div()
                            .w(px(68.))
                            .text_color(if sleeping {
                                rgb(0xf59e0b)
                            } else {
                                rgb(0x22c55e)
                            })
                            .child(if sleeping {
                                tr(zh, "已休眠", "Asleep")
                            } else {
                                tr(zh, "运行中", "Running")
                            }),
                    )
                    .child(
                        div()
                            .id(("ks-sleep-btn", idx))
                            .cursor_pointer()
                            .px(px(8.))
                            .py(px(3.))
                            .rounded(px(5.))
                            .border_1()
                            .border_color(border_c)
                            .text_size(px(11.))
                            .text_color(ink)
                            .on_click(cx.listener(move |v, _, _, cx| {
                                if let Some(d) = v.deployments.get_mut(idx) {
                                    d.sleeping = !d.sleeping;
                                }
                                cx.notify();
                            }))
                            .child(if sleeping {
                                tr(zh, "唤醒", "Wake")
                            } else {
                                tr(zh, "休眠让卡", "Sleep")
                            }),
                    ),
            );
        }

        div()
            .flex()
            .flex_col()
            .gap(px(12.))
            .child(Self::page_header(
                None,
                tr(zh, "部署列表", "Deployments"),
                tr(
                    zh,
                    "管理在线推理实例、统一 /v1 路由模型名与单卡休眠轮换",
                    "Manage active /v1 endpoints, served model names, and GPU sleep/wake sharing",
                ),
                Some(new_btn),
                dark,
            ))
            .child(
                div()
                    .rounded(px(8.))
                    .bg(card_bg)
                    .border_1()
                    .border_color(border_c)
                    .overflow_hidden()
                    .child(rows),
            )
    }

    fn render_secondary_page(
        &self,
        zh: bool,
        dark: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let card_bg = if dark { rgb(0x252525) } else { rgb(0xffffff) };
        let sub_bg = if dark { rgb(0x1b1b1b) } else { rgb(0xf5f5f5) };
        let border_c = if dark { rgb(0x383838) } else { rgb(0xe2e2e2) };
        let brand_bg = if dark { rgb(0xf2f2f2) } else { rgb(0x1a1a1a) };
        let brand_fg = if dark { rgb(0x111111) } else { rgb(0xffffff) };
        let muted = if dark { rgb(0xa3a3a3) } else { rgb(0x666666) };
        let ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };

        match self.page {
            NavPage::Playground => div()
                .flex()
                .flex_col()
                .gap(px(12.))
                .child(Self::page_header(
                    None,
                    tr(zh, "试验场", "Playground"),
                    tr(zh, "直连统一 /v1/chat/completions 网关验证首字延迟与吞吐", "Verify /v1/chat/completions latency and token throughput"),
                    None,
                    dark,
                ))
                .child(
                    div()
                        .p(px(14.))
                        .rounded(px(8.))
                        .bg(card_bg)
                        .border_1()
                        .border_color(border_c)
                        .flex()
                        .flex_col()
                        .gap(px(8.))
                        .child(
                            div()
                                .font_family("Fira Code")
                                .text_size(px(11.))
                                .text_color(rgb(0x22c55e))
                                .child("POST /v1/chat/completions · model=\"qwen3-32b\" · TTFT 142ms · 156.4 tok/s"),
                        )
                        .child(
                            div()
                                .p(px(10.))
                                .rounded(px(6.))
                                .bg(sub_bg)
                                .text_size(px(12.))
                                .text_color(ink)
                                .child(tr(
                                    zh,
                                    "已完成显存预算核对：单张 H800 80GiB 开启 dGPU 配额后可同时稳定运行 qwen3-32b 与 bge-m3。",
                                    "VRAM verified: single H800 80GiB with dGPU quota serves qwen3-32b and bge-m3 concurrently.",
                                )),
                        ),
                ),
            NavPage::ApiTokens => div()
                .flex()
                .flex_col()
                .gap(px(12.))
                .child(Self::page_header(
                    None,
                    tr(zh, "API 令牌", "API Keys"),
                    tr(zh, "签发 gw-... 访问密钥并按令牌统计输入与输出词元", "Issue gw-... keys with prompt/completion token accounting"),
                    Some(
                        div()
                            .id("ks-add-tok")
                            .cursor_pointer()
                            .h(px(28.))
                            .px(px(10.))
                            .rounded(px(6.))
                            .bg(brand_bg)
                            .flex()
                            .items_center()
                            .text_size(px(11.5))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(brand_fg)
                            .on_click(cx.listener(|v, _, _, cx| {
                                v.token_count += 1;
                                cx.notify();
                            }))
                            .child(tr(zh, "+ 创建令牌", "+ Create Key"))
                            .into_any_element(),
                    ),
                    dark,
                ))
                .child(
                    div()
                        .p(px(12.))
                        .rounded(px(8.))
                        .bg(card_bg)
                        .border_1()
                        .border_color(border_c)
                        .font_family("Fira Code")
                        .text_size(px(11.5))
                        .text_color(ink)
                        .child(format!(
                            "Active keys: {} · gw-prod-kwork-9f2a... (14.8M tokens)",
                            self.token_count
                        )),
                ),
            _ => div()
                .flex()
                .flex_col()
                .gap(px(12.))
                .child(Self::page_header(
                    None,
                    tr(zh, "异构计算节点与模型目录", "Compute Nodes & Verified Catalog"),
                    tr(zh, "392 个模型 · 1,235 份真机验证启动规格", "392 models · 1,235 hardware-verified launch specs"),
                    None,
                    dark,
                ))
                .child(
                    div()
                        .p(px(12.))
                        .rounded(px(8.))
                        .bg(card_bg)
                        .border_1()
                        .border_color(border_c)
                        .flex()
                        .flex_col()
                        .gap(px(6.))
                        .children(CHIPS.iter().map(|c| {
                            div()
                                .p(px(8.))
                                .rounded(px(6.))
                                .bg(sub_bg)
                                .flex()
                                .items_center()
                                .justify_between()
                                .child(
                                    div()
                                        .font_family("Fira Code")
                                        .text_size(px(11.5))
                                        .font_weight(FontWeight::SEMIBOLD)
                                        .text_color(ink)
                                        .child(c.node_name),
                                )
                                .child(
                                    div()
                                        .text_size(px(11.5))
                                        .text_color(muted)
                                        .child(tr(zh, c.zh_name, c.en_name)),
                                )
                                .child(
                                    div()
                                        .text_size(px(11.))
                                        .text_color(rgb(0x22c55e))
                                        .child(tr(zh, "● 在线", "● Online")),
                                )
                        })),
                ),
        }
    }
}

impl Render for KStackConsole {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = is_zh(cx);
        let dark = is_dark(cx);
        // Exact Zeron tokens (`zeron.generated.ts`: `--surface-base` `#1b1b1b`/`#f5f5f5`, `--surface-floating` `#1f1f1f`/`#ffffff`)
        let shell_bg = if dark { rgb(0x1b1b1b) } else { rgb(0xf5f5f5) };
        let floating_bg = if dark { rgb(0x1f1f1f) } else { rgb(0xffffff) };
        let border_c = if dark { rgb(0x2f2f2f) } else { rgb(0xe0e0e0) };
        let ink = if dark { rgb(0xf9f9f9) } else { rgb(0x0a0a0a) };
        let muted = if dark { rgb(0xa3a3a3) } else { rgb(0x666666) };

        let body: AnyElement = match self.page {
            NavPage::Deploy => self.render_deploy_page(zh, dark, cx).into_any_element(),
            NavPage::Overview => self.render_overview_page(zh, dark).into_any_element(),
            NavPage::Deployments => self
                .render_deployments_page(zh, dark, cx)
                .into_any_element(),
            _ => self.render_secondary_page(zh, dark, cx).into_any_element(),
        };

        div()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(border_c)
            .overflow_hidden()
            .flex()
            .flex_col()
            .bg(shell_bg)
            .child(self.render_topbar(zh, dark, cx))
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .child(self.render_sidebar(zh, dark, cx))
                    // Exact `.app-content` (`styles.css` line 212: white/dark rounded-12px panel inset 10px from right & bottom!)
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .min_h_0()
                            .mr(px(10.))
                            .mb(px(10.))
                            .rounded(px(12.))
                            .bg(floating_bg)
                            .border_1()
                            .border_color(border_c)
                            .overflow_hidden()
                            .flex()
                            .child(
                                div()
                                    .flex_1()
                                    .min_w_0()
                                    .min_h_0()
                                    .id("ks-stage-scroll")
                                    .overflow_y_scroll()
                                    .px(px(18.))
                                    .py(px(14.))
                                    .child(body),
                            )
                            // Optional resident `AssistantPanel` (`App.tsx` line 164)
                            .when(self.assistant_open, |d| {
                                d.child(
                                    div()
                                        .w(px(210.))
                                        .flex_none()
                                        .h_full()
                                        .border_l_1()
                                        .border_color(border_c)
                                        .p(px(12.))
                                        .flex()
                                        .flex_col()
                                        .gap(px(8.))
                                        .child(
                                            div()
                                                .text_size(px(12.5))
                                                .font_weight(FontWeight::BOLD)
                                                .text_color(ink)
                                                .child(tr(zh, "KStack AI 助手", "KStack Assistant")),
                                        )
                                        .child(
                                            div()
                                                .text_size(px(11.))
                                                .line_height(px(17.))
                                                .text_color(muted)
                                                .child(tr(
                                                    zh,
                                                    "建议：hz-gpu-node-04 当前空闲 76 GiB，部署 Qwen3-32B 后仍保留 44 GiB KV Cache。",
                                                    "hz-gpu-node-04 has 76 GiB free; Qwen3-32B leaves 44 GiB for KV cache.",
                                                )),
                                        ),
                                )
                            }),
                    ),
            )
    }
}
