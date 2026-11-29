//! Pixel-accurate interactive KStack Zeron Cluster Console (`App.tsx`, `AppSidebar.tsx`, `DeployPage.tsx`, `DashboardPage.tsx`).

use super::{
    icons::{
        box_icon, cloud_icon, flask_icon, gauge_icon, gpu_icon, heart_icon, kstack_mark,
        logout_icon, p_icon, server_icon, workflow_icon,
    },
    is_dark, is_zh,
    motion::{
        MenuCorner, StreamClock, Tactile, ToastNotice, live_spinner, menu_option_row, pro_fold,
        pro_mark_selected, pro_pill_indicator, pro_selection_sensor, pro_spring_bar,
        pro_spring_f32, pro_switch, pro_trend_canvas, pro_view_transition_fill,
        render_toast_notice, showcase_menu,
    },
    tr,
};
use gpui::{prelude::*, *};
use kui::{
    components::pro_chrome::{pro_rolling_number, pro_swap_label},
    primitives::{
        editor::{EditEvent, Editor, InputMode},
        pro_icons::ProIcon,
    },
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

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum OpenMenu {
    Model,
    Chip,
    User,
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

#[derive(Clone)]
struct PlaygroundTurn {
    prompt: SharedString,
    model_id: &'static str,
    ttft_ms: u32,
    tok_per_s: f32,
    reply_zh: SharedString,
    reply_en: SharedString,
    stream: StreamClock,
}

#[derive(Clone)]
struct AssistantTurn {
    prompt: SharedString,
    tool_step: &'static str,
    reply_zh: SharedString,
    reply_en: SharedString,
    stream: StreamClock,
}

#[derive(Clone)]
struct ApiKeyRow {
    name: SharedString,
    prefix: SharedString,
    scope: &'static str,
    tokens: &'static str,
}

pub(super) struct KStackConsole {
    pub(super) page: NavPage,
    nav_collapsed: bool,
    assistant_open: bool,
    quick_mode: bool,
    pub(super) model_idx: usize,
    pub(super) chip_idx: usize,
    topo_idx: usize,
    engine_idx: usize,
    kv_fp8: bool,
    pub(super) dgpu_share: bool,
    pub(super) gpu_mask: [bool; 8],
    pub(super) deployments: Vec<DeploymentRow>,
    pub(super) token_count: usize,
    open_menu: Option<OpenMenu>,
    lang_override: Option<bool>,
    overview_sig_idx: usize,
    overview_win_idx: usize,
    monitor_win_idx: usize,
    monitor_tab_idx: usize,
    pg_model_idx: usize,
    pg_turns: Vec<PlaygroundTurn>,
    ai_turns: Vec<AssistantTurn>,
    api_keys: Vec<ApiKeyRow>,
    toast: Option<ToastNotice>,
    name_editor: Entity<Editor>,
    pg_editor: Entity<Editor>,
    ai_editor: Entity<Editor>,
}

struct ModelPreset {
    id: &'static str,
    short: &'static str,
    pub_name: &'static str,
    weight_gib: f32,
    engine_gib: f32,
    kv_base_gib: f32,
    image: &'static str,
}

const MODELS: [ModelPreset; 4] = [
    ModelPreset {
        id: "Qwen/Qwen3-32B",
        short: "Qwen3-32B",
        pub_name: "qwen3-32b",
        weight_gib: 32.4,
        engine_gib: 3.6,
        kv_base_gib: 26.0,
        image: "gpuworks/gpuworks-runner:cuda13.0-vllm0.30.0",
    },
    ModelPreset {
        id: "deepseek-ai/DeepSeek-R1-Distill-70B",
        short: "DeepSeek-R1-70B",
        pub_name: "deepseek-r1-70b",
        weight_gib: 39.8,
        engine_gib: 4.2,
        kv_base_gib: 28.0,
        image: "gpuworks/gpuworks-runner:cuda13.0-sglang0.4.6",
    },
    ModelPreset {
        id: "Qwen/Qwen3-8B",
        short: "Qwen3-8B",
        pub_name: "qwen3-8b",
        weight_gib: 8.2,
        engine_gib: 2.0,
        kv_base_gib: 18.0,
        image: "gpuworks/gpuworks-runner:cann8.1-vllm-ascend",
    },
    ModelPreset {
        id: "THUDM/GLM-4.5-Air",
        short: "GLM-4.5-Air",
        pub_name: "glm-4.5-air",
        weight_gib: 22.0,
        engine_gib: 3.1,
        kv_base_gib: 22.0,
        image: "gpuworks/gpuworks-runner:ppu-sglang-mooncake",
    },
];

struct ChipPreset {
    card_zh: &'static str,
    card_en: &'static str,
    spec: &'static str,
    zh_name: &'static str,
    en_name: &'static str,
    vram_gib: f32,
    node_name: &'static str,
}

const CHIPS: [ChipPreset; 4] = [
    ChipPreset {
        card_zh: "NVIDIA H800",
        card_en: "NVIDIA H800",
        spec: "80 GiB · Hopper",
        zh_name: "NVIDIA H800 · 80 GiB",
        en_name: "NVIDIA H800 · 80 GiB",
        vram_gib: 80.0,
        node_name: "hz-gpu-node-04",
    },
    ChipPreset {
        card_zh: "华为昇腾 910C",
        card_en: "Ascend 910C",
        spec: "64 GiB · CANN",
        zh_name: "华为 Ascend 910C · 64 GiB",
        en_name: "Huawei Ascend 910C · 64 GiB",
        vram_gib: 64.0,
        node_name: "bj-ascend-02",
    },
    ChipPreset {
        card_zh: "平头哥 PPU",
        card_en: "T-Head PPU",
        spec: "96 GiB · ZW810E",
        zh_name: "平头哥 PPU ZW810E · 96 GiB",
        en_name: "T-Head PPU ZW810E · 96 GiB",
        vram_gib: 96.0,
        node_name: "sh-ppu-node-09",
    },
    ChipPreset {
        card_zh: "AMD MI300X",
        card_en: "AMD MI300X",
        spec: "192 GiB · ROCm",
        zh_name: "AMD MI300X · 192 GiB",
        en_name: "AMD MI300X · 192 GiB",
        vram_gib: 192.0,
        node_name: "sg-mi300x-01",
    },
];

const ENGINES: [(&str, &str); 3] = [
    (
        "vLLM 0.30 · NIXL",
        "--gpu-memory-utilization 0.92 --enable-prefix-caching",
    ),
    (
        "SGLang 0.4.6 · Radix",
        "--mem-fraction-static 0.90 --chunked-prefill-size 8192",
    ),
    (
        "Mooncake · PD 分离",
        "--kv-transfer-config mooncake-rdma --disagg-prefill",
    ),
];

#[derive(Clone, Copy)]
struct ZeronTheme {
    dark: bool,
    shell_bg: Hsla,
    floating_bg: Hsla,
    card_bg: Hsla,
    tray_bg: Hsla,
    input_bg: Hsla,
    sec_bg: Hsla,
    border: Hsla,
    shell_border: Hsla,
    hover_bg: Hsla,
    nav_hover: Hsla,
    nav_act_bg: Hsla,
    brand_bg: Hsla,
    brand_fg: Hsla,
    ink: Hsla,
    row_ink: Hsla,
    muted: Hsla,
    group_ink: Hsla,
    icon_ink: Hsla,
    blue: Hsla,
    amber: Hsla,
    emerald: Hsla,
    cyan: Hsla,
    violet: Hsla,
    danger: Hsla,
}

impl ZeronTheme {
    fn get(dark: bool) -> Self {
        if dark {
            Self {
                dark: true,
                shell_bg: rgb(0x1b1b1b).into(),
                floating_bg: rgb(0x1f1f1f).into(),
                card_bg: rgb(0x252525).into(),
                tray_bg: rgb(0x1b1b1b).into(),
                input_bg: rgb(0x1b1b1b).into(),
                sec_bg: rgb(0x292929).into(),
                border: rgb(0x383838).into(),
                shell_border: rgb(0x2f2f2f).into(),
                hover_bg: rgb(0x2c2c2c).into(),
                nav_hover: rgb(0x252525).into(),
                nav_act_bg: rgb(0x2e2e2e).into(),
                brand_bg: rgb(0xf2f2f2).into(),
                brand_fg: rgb(0x111111).into(),
                ink: rgb(0xf9f9f9).into(),
                row_ink: rgb(0xd4d4d4).into(),
                muted: rgb(0xa3a3a3).into(),
                group_ink: rgb(0x8a8a8a).into(),
                icon_ink: rgb(0xa3a3a3).into(),
                blue: rgb(0x3b82f6).into(),
                amber: rgb(0xfbbf24).into(),
                emerald: rgb(0x34d399).into(),
                cyan: rgb(0x22d3ee).into(),
                violet: rgb(0xa78bfa).into(),
                danger: rgb(0xf87171).into(),
            }
        } else {
            Self {
                dark: false,
                shell_bg: rgb(0xf5f5f5).into(),
                floating_bg: rgb(0xffffff).into(),
                card_bg: rgb(0xffffff).into(),
                tray_bg: rgb(0xf5f5f5).into(),
                input_bg: rgb(0xffffff).into(),
                sec_bg: rgb(0xffffff).into(),
                border: rgb(0xe2e2e2).into(),
                shell_border: rgb(0xe0e0e0).into(),
                hover_bg: rgb(0xeaeaea).into(),
                nav_hover: rgb(0xebebeb).into(),
                nav_act_bg: rgb(0xe6e6e6).into(),
                brand_bg: rgb(0x1a1a1a).into(),
                brand_fg: rgb(0xffffff).into(),
                ink: rgb(0x0a0a0a).into(),
                row_ink: rgb(0x333333).into(),
                muted: rgb(0x666666).into(),
                group_ink: rgb(0x737373).into(),
                icon_ink: rgb(0x666666).into(),
                blue: rgb(0x2563eb).into(),
                amber: rgb(0xf59e0b).into(),
                emerald: rgb(0x10b981).into(),
                cyan: rgb(0x06b6d4).into(),
                violet: rgb(0x8b5cf6).into(),
                danger: rgb(0xef4444).into(),
            }
        }
    }
}

impl KStackConsole {
    pub(super) fn new(w: &mut Window, cx: &mut Context<Self>) -> Self {
        let zh = is_zh(cx);
        let name_editor = cx.new(|cx| {
            let mut e = Editor::new("Deployment name", InputMode::Single, w, cx);
            e.font_size = 12.0;
            e.set_value("my-qwen", w, cx);
            e.set_placeholder("my-qwen");
            e
        });
        let pg_editor = cx.new(|cx| {
            let mut e = Editor::new("Playground prompt", InputMode::Single, w, cx);
            e.font_size = 12.0;
            e.set_placeholder(tr(
                zh,
                "输入测试消息发送到 /v1/chat/completions...",
                "Send a test prompt to /v1/chat/completions...",
            ));
            e
        });
        let ai_editor = cx.new(|cx| {
            let mut e = Editor::new("Assistant prompt", InputMode::Single, w, cx);
            e.font_size = 11.5;
            e.set_placeholder(tr(
                zh,
                "询问显存预算、调度拓扑或实例故障...",
                "Ask about VRAM fit, topology, or pods...",
            ));
            e
        });

        cx.subscribe_in(&pg_editor, w, |this, _, ev: &EditEvent, win, cx| {
            if matches!(ev, EditEvent::Submitted) {
                this.submit_playground_custom(win, cx);
            }
        })
        .detach();
        cx.subscribe_in(&ai_editor, w, |this, _, ev: &EditEvent, win, cx| {
            if matches!(ev, EditEvent::Submitted) {
                this.submit_assistant_custom(win, cx);
            }
        })
        .detach();

        Self {
            page: NavPage::Deploy,
            nav_collapsed: false,
            assistant_open: false,
            quick_mode: true,
            model_idx: 0,
            chip_idx: 0,
            topo_idx: 0,
            engine_idx: 0,
            kv_fp8: false,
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
            open_menu: None,
            lang_override: None,
            overview_sig_idx: 0,
            overview_win_idx: 1,
            monitor_win_idx: 2,
            monitor_tab_idx: 0,
            pg_model_idx: 0,
            pg_turns: vec![PlaygroundTurn {
                prompt: "核对单张 H800 开启 dGPU 60% 配额后的并发上下文预算".into(),
                model_id: "qwen3-32b",
                ttft_ms: 142,
                tok_per_s: 156.4,
                reply_zh: "已完成显存预算核对：单张 H800 80GiB 开启 dGPU 60% 配额（48.0 GiB）后，Qwen3-32B 权重占 32.4 GiB、引擎开销 3.6 GiB、KV 缓存池保留 12.0 GiB，可与 bge-m3 稳定共享同卡运行。".into(),
                reply_en: "VRAM verified: single H800 80GiB with 60% dGPU quota (48.0 GiB) allocates 32.4 GiB weights, 3.6 GiB engine overhead, and 12.0 GiB KV cache pool, co-serving qwen3-32b and bge-m3 cleanly.".into(),
                stream: StreamClock::finished(),
            }],
            ai_turns: Vec::new(),
            api_keys: vec![
                ApiKeyRow {
                    name: "kwork-prod-gateway".into(),
                    prefix: "gw-prod-kwork-9f2a...".into(),
                    scope: "/v1/chat, /v1/embeddings",
                    tokens: "14.8M tok",
                },
                ApiKeyRow {
                    name: "kstudio-eval-runner".into(),
                    prefix: "gw-eval-studio-4c81...".into(),
                    scope: "/v1/chat/completions",
                    tokens: "6.2M tok",
                },
                ApiKeyRow {
                    name: "ci-smoke-canary".into(),
                    prefix: "gw-ci-canary-71b0...".into(),
                    scope: "read + inference",
                    tokens: "1.9M tok",
                },
                ApiKeyRow {
                    name: "ascend-bench-pool".into(),
                    prefix: "gw-npu-bench-3d09...".into(),
                    scope: "deepseek-r1",
                    tokens: "940K tok",
                },
            ],
            toast: None,
            name_editor,
            pg_editor,
            ai_editor,
        }
    }

    fn effective_zh(&self, cx: &App) -> bool {
        self.lang_override.unwrap_or_else(|| is_zh(cx))
    }

    fn selected_gpu_count(&self) -> usize {
        self.gpu_mask.iter().filter(|&&on| on).count().max(1)
    }

    fn push_playground_preset(&mut self, preset_idx: usize, cx: &mut Context<Self>) {
        let model_id = MODELS[self.pg_model_idx].pub_name;
        let (prompt, ttft_ms, tok_per_s, reply_zh, reply_en) = match preset_idx {
            0 => (
                "估算 DeepSeek-R1-Distill-70B 双卡 H800 TP=2 最大并发请求数",
                128,
                168.2,
                "TP=2 双卡 H800（共 160 GiB）下：模型权重分片 19.9 GiB/卡，NCCL + CUDA Graph 预留 2.4 GiB/卡，剩余 115.4 GiB KV 缓存池在 32K 上下文下可支撑 64 路无抢占并发流式输出，P50 首字延迟 128ms。",
                "On 2× H800 TP=2 (160 GiB total): sharded weights use 19.9 GiB/GPU, NCCL + CUDA Graph reserve 2.4 GiB/GPU, leaving 115.4 GiB KV cache for 64 concurrent 32K streams at 128ms P50 TTFT.",
            ),
            1 => (
                "生成 Mooncake PD 分离路由配置（Prefill 2 卡 + Decode 4 卡）",
                116,
                194.8,
                "已生成 PD 分离路由拓扑：Prefill 池绑定 hz-gpu-node-04 [0,1]（chunked-prefill 16K），Decode 池绑定 [2..5] 并启用 RDMA 零拷贝 KV 传输（NIXL），长文本吞吐提升 2.3x 且 TPOT 稳定在 14.2ms。",
                "Generated PD-disaggregated routing: Prefill pinned to hz-gpu-node-04 [0,1] (16K chunked prefill) and Decode pinned to [2..5] over NIXL RDMA zero-copy KV transfer, boosting throughput 2.3x at 14.2ms TPOT.",
            ),
            _ => (
                "压测 /v1/chat/completions 网关流式词元吞吐与健康探针",
                94,
                212.5,
                "网关流式探针通过：HTTP/2 SSE 首包 94ms，连续 128 词元零抖动输出（212.5 tok/s），后端实例 qwen3-prod KV 命中率 84.6%，未触发抢占或重计算。",
                "Gateway SSE probe passed: 94ms first token, 212.5 tok/s jitter-free stream across 128 tokens, 84.6% prefix-cache hit rate on qwen3-prod with zero preemptions.",
            ),
        };
        self.pg_turns.push(PlaygroundTurn {
            prompt: prompt.into(),
            model_id,
            ttft_ms,
            tok_per_s,
            reply_zh: reply_zh.into(),
            reply_en: reply_en.into(),
            stream: StreamClock::start(0.20, 110.0, cx),
        });
        cx.notify();
    }

    fn submit_playground_custom(&mut self, w: &mut Window, cx: &mut Context<Self>) {
        let typed = self.pg_editor.read(cx).value().trim().to_owned();
        if typed.is_empty() {
            let next = self.pg_turns.len() % 3;
            self.push_playground_preset(next, cx);
            return;
        }
        self.pg_editor.update(cx, |e, cx| e.set_value("", w, cx));
        let model_id = MODELS[self.pg_model_idx].pub_name;
        let reply_zh = format!(
            "[{model_id}] 已通过统一 /v1/chat/completions 路由响应“{typed}”：Prefix Cache 命中 3,072 tokens，KV 池余量充足，流式解码速率 174.6 tok/s。"
        );
        let reply_en = format!(
            "[{model_id}] Served \"{typed}\" via /v1/chat/completions: 3,072 prefix-cached tokens hit, ample KV headroom, streaming decode at 174.6 tok/s."
        );
        self.pg_turns.push(PlaygroundTurn {
            prompt: typed.into(),
            model_id,
            ttft_ms: 118,
            tok_per_s: 174.6,
            reply_zh: reply_zh.into(),
            reply_en: reply_en.into(),
            stream: StreamClock::start(0.20, 112.0, cx),
        });
        cx.notify();
    }

    fn push_assistant_preset(&mut self, preset_idx: usize, cx: &mut Context<Self>) {
        let (prompt, step, reply_zh, reply_en) = match preset_idx {
            0 => (
                "估算 DeepSeek-R1 70B 显存",
                "POST /api/v1/deployments/evaluate · DeepSeek-R1-70B",
                "测算结论：DeepSeek-R1-Distill-70B 权重需 39.8 GiB + SGLang 运行时 4.2 GiB（启动下限 44.0 GiB）。单张 H800 80GiB 可留 36.0 GiB KV 缓存（约 42K tokens）；若开启 60% dGPU 切分则建议勾选 2 张卡（TP=2）。",
                "Fit report: DeepSeek-R1-Distill-70B requires 39.8 GiB weights + 4.2 GiB SGLang reserve (44.0 GiB min). Single H800 80GiB leaves 36.0 GiB KV pool (~42K tokens); with 60% dGPU slicing, select 2 GPUs (TP=2).",
            ),
            1 => (
                "排查 Ascend 910C 亲和性",
                "GET /api/v1/nodes/bj-ascend-02/topology · HCCS",
                "拓扑检查通过：节点 bj-ascend-02 搭载 8× 昇腾 910C（64 GiB/NPU），HCCS 环网带宽 392 GB/s，镜像 cann8.1-vllm-ascend 已预拉取至本地 NVMe 缓存，建议按偶数槽位 [0,1] 或 [0..3] 分配以对齐 NUMA 亲和域。",
                "Topology healthy: bj-ascend-02 hosts 8× Ascend 910C (64 GiB/NPU) over 392 GB/s HCCS rings with cann8.1-vllm-ascend pre-cached on local NVMe. Pin even pairs [0,1] or [0..3] for NUMA alignment.",
            ),
            _ => (
                "规划 H800 dGPU 双模型混部",
                "GET /api/v1/scheduling/bins · hz-gpu-node-04",
                "混部建议：hz-gpu-node-04 卡 0 开启 dGPU 60% 配额（48 GiB）运行 qwen3-32b，剩余 32 GiB 可同时唤醒 embed-bge-m3（仅需 4.8 GiB），单卡利用率提升至 88% 且互不抢占显存页。",
                "Co-serving plan: enable 60% dGPU quota (48 GiB) on hz-gpu-node-04 GPU 0 for qwen3-32b and wake embed-bge-m3 (4.8 GiB) in the remaining 32 GiB partition—88% card utilization with hard VRAM isolation.",
            ),
        };
        self.ai_turns.push(AssistantTurn {
            prompt: prompt.into(),
            tool_step: step,
            reply_zh: reply_zh.into(),
            reply_en: reply_en.into(),
            stream: StreamClock::start(0.26, 98.0, cx),
        });
        cx.notify();
    }

    fn submit_assistant_custom(&mut self, w: &mut Window, cx: &mut Context<Self>) {
        let typed = self.ai_editor.read(cx).value().trim().to_owned();
        if typed.is_empty() {
            let next = self.ai_turns.len() % 3;
            self.push_assistant_preset(next, cx);
            return;
        }
        self.ai_editor.update(cx, |e, cx| e.set_value("", w, cx));
        let m = &MODELS[self.model_idx];
        let c = &CHIPS[self.chip_idx];
        let gpus = self.selected_gpu_count();
        let reply_zh = format!(
            "已结合当前草稿（{} · {} ×{} 卡）核对“{}”：节点 {} RDMA/NVLink 链路健康，建议保留 8% 显存裕量以吸收长序列峰值。",
            m.short, c.card_zh, gpus, typed, c.node_name
        );
        let reply_en = format!(
            "Checked \"{}\" against draft ({} on {} ×{}): {} fabric links are healthy; keep 8% VRAM headroom for bursty prefills.",
            typed, m.short, c.card_en, gpus, c.node_name
        );
        self.ai_turns.push(AssistantTurn {
            prompt: typed.into(),
            tool_step: "GET /api/v1/cluster/diagnostics · live",
            reply_zh: reply_zh.into(),
            reply_en: reply_en.into(),
            stream: StreamClock::start(0.24, 102.0, cx),
        });
        cx.notify();
    }

    /// Exact `.app-header` (`44px`, `background: var(--surface-base)` — `styles.css` lines 164–203).
    fn render_topbar(&self, zh: bool, t: ZeronTheme, cx: &mut Context<Self>) -> impl IntoElement {
        let user_menu_open = self.open_menu == Some(OpenMenu::User);
        let user_rows = vec![
            menu_option_row(
                "ks-umenu-role",
                Some(p_icon(ProIcon::User, 13., t.ink)),
                tr(zh, "admin · 平台运维管理员", "admin · Platform SRE"),
                true,
                t.dark,
                cx,
                |v, _, cx| {
                    v.open_menu = None;
                    cx.notify();
                },
            ),
            menu_option_row(
                "ks-umenu-tokens",
                Some(p_icon(ProIcon::KeyLock, 13., t.muted)),
                tr(zh, "API 令牌与配额计量", "API Keys & Quotas"),
                self.page == NavPage::ApiTokens,
                t.dark,
                cx,
                |v, _, cx| {
                    v.open_menu = None;
                    v.page = NavPage::ApiTokens;
                    cx.notify();
                },
            ),
            menu_option_row(
                "ks-umenu-collapse",
                Some(p_icon(ProIcon::SidebarLeft, 13., t.muted)),
                tr(zh, "切换左侧导航栏宽度", "Toggle Sidebar Rail"),
                self.nav_collapsed,
                t.dark,
                cx,
                |v, _, cx| {
                    v.open_menu = None;
                    v.nav_collapsed = !v.nav_collapsed;
                    cx.notify();
                },
            ),
        ];

        let ai_fg = if self.assistant_open {
            t.brand_fg
        } else {
            t.ink
        };

        div()
            .h(px(44.))
            .w_full()
            .flex_none()
            .px(px(14.))
            .bg(t.shell_bg)
            .flex()
            .items_center()
            .justify_between()
            // `.app-header-start` -> `Brand` (`kstack_mark` + `KStack` + hairline sep + console title)
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .child(
                        Tactile::ghost("ks-top-collapse", t.hover_bg, t.nav_act_bg, t.dark)
                            .size(px(28.))
                            .radius(6.)
                            .justify_center()
                            .lit(self.nav_collapsed)
                            .tip(tr(zh, "折叠 / 展开导航栏", "Collapse / Expand Sidebar"))
                            .on_press(cx, |v, _, cx| {
                                v.nav_collapsed = !v.nav_collapsed;
                                cx.notify();
                            })
                            .child(p_icon(
                                if self.nav_collapsed {
                                    ProIcon::SidebarRight
                                } else {
                                    ProIcon::SidebarLeft
                                },
                                14.5,
                                t.muted,
                            )),
                    )
                    .child(
                        Tactile::ghost("ks-brand-home", t.hover_bg, transparent_black(), t.dark)
                            .h(px(30.))
                            .px(px(6.))
                            .radius(6.)
                            .gap(px(9.))
                            .tip(tr(zh, "返回集群概览", "Back to Cluster Overview"))
                            .on_press(cx, |v, _, cx| {
                                v.open_menu = None;
                                v.page = NavPage::Overview;
                                cx.notify();
                            })
                            .child(kstack_mark(20., t.dark))
                            .child(
                                div()
                                    .text_size(px(15.))
                                    .font_weight(FontWeight::BOLD)
                                    .text_color(t.ink)
                                    .child("KStack"),
                            )
                            .child(div().w(px(1.)).h(px(14.)).bg(t.border))
                            .child(div().text_size(px(12.)).text_color(t.muted).child(tr(
                                zh,
                                "异构算力与推理控制台",
                                "Inference Cluster Console",
                            ))),
                    ),
            )
            // `.app-header-actions`: NoticeBell + `AssistantHeaderButton` + Language + UserMenu
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .text_size(px(12.))
                    .text_color(t.muted)
                    .child(
                        Tactile::ghost("ks-bell-btn", t.hover_bg, transparent_black(), t.dark)
                            .size(px(28.))
                            .radius(6.)
                            .justify_center()
                            .tip(tr(
                                zh,
                                "集群事件通知 · 0 告警",
                                "Cluster Notices · 0 Alerts",
                            ))
                            .on_press(cx, |v, _, cx| {
                                let zh = v.effective_zh(cx);
                                v.toast = Some(ToastNotice::show(
                                    tr(
                                        zh,
                                        "✓ 集群健康巡检正常：4 个异构算力池在线",
                                        "✓ Cluster healthy: all 4 accelerator pools online",
                                    ),
                                    false,
                                    cx,
                                ));
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Bell, 14.5, t.muted))
                            .child(
                                div()
                                    .absolute()
                                    .top(px(5.))
                                    .right(px(5.))
                                    .size(px(5.5))
                                    .rounded_full()
                                    .bg(t.emerald),
                            ),
                    )
                    // Exact `AssistantHeaderButton` (`App.tsx` lines 171–180: hairline secondary button!)
                    .child(
                        Tactile::outlined_card(
                            "ks-ai-assistant-btn",
                            t.sec_bg,
                            t.hover_bg,
                            t.border,
                            t.brand_bg,
                            t.dark,
                        )
                        .h(px(28.))
                        .px(px(10.))
                        .radius(6.)
                        .gap(px(5.))
                        .lit(self.assistant_open)
                        .lit_fill(t.brand_bg)
                        .tip(tr(
                            zh,
                            "AI 运维助手 (显存评估与亲和性诊断)",
                            "KStack AI Ops Assistant",
                        ))
                        .on_press(cx, |v, _, cx| {
                            v.open_menu = None;
                            v.assistant_open = !v.assistant_open;
                            cx.notify();
                        })
                        .child(p_icon(ProIcon::Sparkles, 13., ai_fg))
                        .child(
                            div()
                                .text_size(px(11.5))
                                .font_weight(FontWeight::MEDIUM)
                                .text_color(ai_fg)
                                .child(tr(zh, "AI 助手", "Assistant")),
                        ),
                    )
                    .child(
                        Tactile::ghost("ks-lang-btn", t.hover_bg, transparent_black(), t.dark)
                            .h(px(28.))
                            .px(px(7.))
                            .radius(6.)
                            .gap(px(4.))
                            .tip(tr(zh, "切换中 / 英文界面", "Toggle ZH / EN"))
                            .on_press(cx, |v, _, cx| {
                                let next_zh = !v.effective_zh(cx);
                                v.lang_override = Some(next_zh);
                                v.toast = Some(ToastNotice::show(
                                    if next_zh {
                                        "✓ 已切换界面语言为简体中文"
                                    } else {
                                        "✓ Switched console language to English"
                                    },
                                    false,
                                    cx,
                                ));
                                cx.notify();
                            })
                            .child(p_icon(ProIcon::Globe, 13.5, t.muted))
                            .child(
                                div()
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(t.row_ink)
                                    .child(tr(zh, "中文", "EN")),
                            ),
                    )
                    .child(
                        div()
                            .relative()
                            .child(
                                Tactile::ghost("ks-user-btn", t.hover_bg, t.nav_act_bg, t.dark)
                                    .h(px(28.))
                                    .px(px(7.))
                                    .radius(6.)
                                    .gap(px(5.))
                                    .lit(user_menu_open)
                                    .tip(tr(zh, "当前管理员账户", "Signed-in SRE account"))
                                    .on_press(cx, |v, _, cx| {
                                        v.open_menu = if v.open_menu == Some(OpenMenu::User) {
                                            None
                                        } else {
                                            Some(OpenMenu::User)
                                        };
                                        cx.notify();
                                    })
                                    .child(p_icon(ProIcon::User, 13.5, t.muted))
                                    .child(div().text_color(t.row_ink).child("admin"))
                                    .child(p_icon(ProIcon::ChevronDown, 11., t.muted)),
                            )
                            .child(showcase_menu(
                                "ks-user-menu",
                                user_menu_open,
                                MenuCorner::BelowEnd,
                                196.,
                                t.dark,
                                user_rows,
                                cx,
                                |v, _, cx| {
                                    v.open_menu = None;
                                    cx.notify();
                                },
                            )),
                    )
                    .child(
                        Tactile::ghost("ks-logout-btn", t.hover_bg, transparent_black(), t.dark)
                            .size(px(26.))
                            .radius(6.)
                            .justify_center()
                            .tip(tr(zh, "会话受保护 (演示环境)", "Session active (Demo)"))
                            .on_press(cx, |v, _, cx| {
                                let zh = v.effective_zh(cx);
                                v.toast = Some(ToastNotice::show(
                                    tr(
                                        zh,
                                        "演示环境保持 admin 会话在线",
                                        "Demo session remains active as admin",
                                    ),
                                    false,
                                    cx,
                                ));
                                cx.notify();
                            })
                            .child(logout_icon(13.5, t.muted)),
                    ),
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

    /// Exact `AppSidebar.tsx` + `navigation.tsx` with `pro_spring_f32` width (`192px <-> 52px`)
    /// and liquid `pro_pill_indicator` gliding across all 11 navigation items.
    fn render_sidebar(
        &self,
        zh: bool,
        t: ZeronTheme,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let target_w = if self.nav_collapsed { 52.0 } else { 192.0 };
        let sb_w = pro_spring_f32("ks-sidebar-width", target_w, 0.26, w, cx);
        let expand_t = ((sb_w - 52.0) / (192.0 - 52.0)).clamp(0.0, 1.0);
        let show_labels = expand_t > 0.22;
        let label_alpha = ((expand_t - 0.22) / 0.78).clamp(0.0, 1.0);

        type NavGroup = (
            Option<(&'static str, &'static str)>,
            &'static [(NavPage, &'static str, &'static str)],
        );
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

        let nav_sensor = pro_selection_sensor();
        let mut nav_stack =
            div()
                .relative()
                .flex()
                .flex_col()
                .gap(px(7.))
                .child(pro_pill_indicator(
                    "ks-nav-pill",
                    format!("{:?}", self.page),
                    nav_sensor.clone(),
                    8.,
                    t.nav_act_bg,
                    None,
                    false,
                ));

        for (g_idx, (grp_lbl, rows)) in groups.iter().enumerate() {
            let mut sec = div().flex().flex_col().gap(px(2.));
            if show_labels && let Some((gzh, gen_s)) = grp_lbl {
                sec = sec.child(
                    div()
                        .px(px(9.))
                        .pb(px(1.))
                        .opacity(label_alpha)
                        .overflow_hidden()
                        .whitespace_nowrap()
                        .text_size(px(10.5))
                        .text_color(t.group_ink)
                        .child(tr(zh, gzh, gen_s)),
                );
            }
            for (r_idx, (page, lzh, len)) in rows.iter().enumerate() {
                let active = self.page == *page;
                let target = *page;
                let nav_sel = format!("kstack-nav-{g_idx}-{r_idx}");
                let label_str = tr(zh, lzh, len);
                let ic = Self::nav_icon(target, if active { t.ink } else { t.icon_ink });

                let mut item = Tactile::ghost(
                    ("kstack-nav", g_idx * 10 + r_idx),
                    t.nav_hover,
                    transparent_black(),
                    t.dark,
                )
                .selector(nav_sel)
                .w_full()
                .h(px(29.))
                .px(px(if self.nav_collapsed && expand_t < 0.35 {
                    10.
                } else {
                    9.
                }))
                .radius(8.)
                .gap(px(8.))
                .overflow_hidden()
                .on_press(cx, move |v, _, cx| {
                    v.open_menu = None;
                    v.page = target;
                    cx.notify();
                });

                if self.nav_collapsed {
                    item = item.tip(label_str);
                }

                item = item
                    .when(active, |d| d.child(pro_mark_selected(&nav_sensor)))
                    .child(div().relative().flex_none().child(ic))
                    .when(show_labels, |d| {
                        d.child(
                            div()
                                .relative()
                                .opacity(label_alpha)
                                .whitespace_nowrap()
                                .text_size(px(12.))
                                .font_weight(if active {
                                    FontWeight::MEDIUM
                                } else {
                                    FontWeight::NORMAL
                                })
                                .text_color(if active { t.ink } else { t.row_ink })
                                .child(label_str),
                        )
                    });

                sec = sec.child(item);
            }
            nav_stack = nav_stack.child(sec);
        }

        let collapse_label = if self.nav_collapsed {
            tr(zh, "展开导航", "Expand")
        } else {
            tr(zh, "收起导航", "Collapse")
        };
        let mut collapse_btn =
            Tactile::ghost("ks-collapse-nav", t.nav_hover, transparent_black(), t.dark)
                .w_full()
                .h(px(28.))
                .px(px(8.))
                .radius(6.)
                .gap(px(8.))
                .overflow_hidden()
                .on_press(cx, |v, _, cx| {
                    v.nav_collapsed = !v.nav_collapsed;
                    cx.notify();
                })
                .child(p_icon(
                    if self.nav_collapsed {
                        ProIcon::SidebarRight
                    } else {
                        ProIcon::SidebarLeft
                    },
                    14.,
                    t.icon_ink,
                ))
                .when(show_labels, |d| {
                    d.child(
                        div()
                            .opacity(label_alpha)
                            .whitespace_nowrap()
                            .text_size(px(11.5))
                            .text_color(t.group_ink)
                            .child(collapse_label),
                    )
                });
        if self.nav_collapsed {
            collapse_btn = collapse_btn.tip(collapse_label);
        }

        div()
            .w(px(sb_w))
            .h_full()
            .flex_none()
            .bg(t.shell_bg)
            .overflow_hidden()
            .flex()
            .flex_col()
            .justify_between()
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .id("ks-side-scroll")
                    .overflow_y_scroll()
                    .px(px(8.))
                    .pt(px(2.))
                    .child(nav_stack),
            )
            // Exact `SidebarFooter` (`AppSidebar.tsx` lines 72–86)
            .child(
                div()
                    .mx(px(8.))
                    .pt(px(6.))
                    .pb(px(10.))
                    .border_t_1()
                    .border_color(t.shell_border)
                    .child(collapse_btn),
            )
    }

    /// Exact `PageHeader.tsx` + `styles.css` lines 218–226 (`4×18` vertical brand bar before `18px/600` title!).
    fn page_header(
        crumb: Option<&str>,
        title: &str,
        desc: &str,
        right: Option<AnyElement>,
        t: ZeronTheme,
    ) -> Div {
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
                                .text_color(t.muted)
                                .child(c.to_owned()),
                        )
                    })
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(8.))
                            .child(div().w(px(4.)).h(px(17.)).rounded(px(2.)).bg(t.brand_bg))
                            .child(
                                div()
                                    .text_size(px(16.5))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(t.ink)
                                    .child(title.to_owned()),
                            ),
                    )
                    .child(
                        div()
                            .text_size(px(11.5))
                            .text_color(t.muted)
                            .child(desc.to_owned()),
                    ),
            )
            .when_some(right, |d, el| d.child(el))
    }

    fn render_deploy_page(
        &self,
        zh: bool,
        t: ZeronTheme,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let model = &MODELS[self.model_idx];
        let chip = &CHIPS[self.chip_idx];
        let gpus = self.selected_gpu_count() as f32;
        let cap_per_gpu = if self.dgpu_share {
            chip.vram_gib * 0.60
        } else {
            chip.vram_gib
        };
        let total_cap = (cap_per_gpu * gpus).max(16.0);
        let weight_gib = model.weight_gib;
        let engine_gib = model.engine_gib * (1.0 + 0.10 * (gpus - 1.0));
        let required = weight_gib + engine_gib;
        let kv_factor = if self.kv_fp8 { 0.62 } else { 1.0 };
        let headroom = (total_cap * 0.92 - required).max(0.0);
        let kv_pool = headroom.min(model.kv_base_gib * kv_factor * (0.72 + 0.28 * gpus));
        let fits = total_cap >= required + 4.0;
        let used_gib = (required + kv_pool).min(total_cap);
        let util_pct = ((used_gib / total_cap) * 100.0).clamp(6.0, 99.0);

        // 1. Liquid capsule `快捷模式 / 专家模式` segmented toggle (`pro_pill_indicator` + `radius.full`)
        let mode_sensor = pro_selection_sensor();
        let mode_switch = div()
            .relative()
            .p(px(2.))
            .rounded_full()
            .bg(t.tray_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .items_center()
            .gap(px(2.))
            .child(pro_pill_indicator(
                "ks-mode-pill",
                if self.quick_mode { "quick" } else { "expert" },
                mode_sensor.clone(),
                999.,
                t.brand_bg,
                None,
                true,
            ))
            .child(
                Tactile::ghost("ks-mode-quick", t.hover_bg, transparent_black(), t.dark)
                    .px(px(11.))
                    .py(px(4.))
                    .radius(999.)
                    .on_press(cx, |v, _, cx| {
                        v.quick_mode = true;
                        cx.notify();
                    })
                    .when(self.quick_mode, |d| {
                        d.child(pro_mark_selected(&mode_sensor))
                    })
                    .child(
                        div()
                            .relative()
                            .text_size(px(11.5))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(if self.quick_mode { t.brand_fg } else { t.muted })
                            .child(tr(zh, "快捷模式", "Quick Mode")),
                    ),
            )
            .child(
                Tactile::ghost("ks-mode-expert", t.hover_bg, transparent_black(), t.dark)
                    .px(px(11.))
                    .py(px(4.))
                    .radius(999.)
                    .on_press(cx, |v, _, cx| {
                        v.quick_mode = false;
                        cx.notify();
                    })
                    .when(!self.quick_mode, |d| {
                        d.child(pro_mark_selected(&mode_sensor))
                    })
                    .child(
                        div()
                            .relative()
                            .text_size(px(11.5))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(if !self.quick_mode {
                                t.brand_fg
                            } else {
                                t.muted
                            })
                            .child(tr(zh, "专家模式", "Expert Mode")),
                    ),
            )
            .into_any_element();

        // 2. Model dropdown menu + preset cards (`pro_pill_indicator`)
        let model_menu_open = self.open_menu == Some(OpenMenu::Model);
        let model_menu_rows: Vec<AnyElement> = MODELS
            .iter()
            .enumerate()
            .map(|(idx, m)| {
                menu_option_row(
                    ("ks-mopt", idx),
                    Some(box_icon(13., t.muted)),
                    format!("{} ({:.1} GiB)", m.id, m.weight_gib),
                    self.model_idx == idx,
                    t.dark,
                    cx,
                    move |v, _, cx| {
                        v.model_idx = idx;
                        v.open_menu = None;
                        cx.notify();
                    },
                )
            })
            .collect();

        let chip_menu_open = self.open_menu == Some(OpenMenu::Chip);
        let chip_menu_rows: Vec<AnyElement> = CHIPS
            .iter()
            .enumerate()
            .map(|(idx, c)| {
                menu_option_row(
                    ("ks-copt", idx),
                    Some(gpu_icon(13., t.muted)),
                    tr(zh, c.zh_name, c.en_name),
                    self.chip_idx == idx,
                    t.dark,
                    cx,
                    move |v, _, cx| {
                        v.chip_idx = idx;
                        v.open_menu = None;
                        cx.notify();
                    },
                )
            })
            .collect();

        let model_sensor = pro_selection_sensor();
        let mut model_presets = div()
            .relative()
            .p(px(2.))
            .rounded(px(7.))
            .bg(t.tray_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .items_center()
            .gap(px(3.))
            .child(pro_pill_indicator(
                "ks-model-preset-pill",
                format!("m-{}", self.model_idx),
                model_sensor.clone(),
                5.,
                t.card_bg,
                Some(t.brand_bg),
                true,
            ));
        for (idx, mp) in MODELS.iter().enumerate() {
            let sel = self.model_idx == idx;
            model_presets = model_presets.child(
                Tactile::ghost(("ks-mpreset", idx), t.hover_bg, transparent_black(), t.dark)
                    .flex_1()
                    .h(px(24.))
                    .px(px(6.))
                    .radius(5.)
                    .justify_center()
                    .tip(format!("{} · {:.1} GiB", mp.id, mp.weight_gib))
                    .on_press(cx, move |v, _, cx| {
                        v.model_idx = idx;
                        v.open_menu = None;
                        cx.notify();
                    })
                    .when(sel, |d| d.child(pro_mark_selected(&model_sensor)))
                    .child(
                        div()
                            .relative()
                            .font_family("Fira Code")
                            .text_size(px(10.5))
                            .font_weight(if sel {
                                FontWeight::SEMIBOLD
                            } else {
                                FontWeight::NORMAL
                            })
                            .text_color(if sel { t.ink } else { t.muted })
                            .truncate()
                            .child(mp.short),
                    ),
            );
        }

        // 3. Chip vendor cards (`NVIDIA H800`, `华为昇腾 910C`, `平头哥 PPU`, `AMD MI300X`) with liquid pill!
        let chip_sensor = pro_selection_sensor();
        let mut vendor_cards = div()
            .relative()
            .flex()
            .gap(px(6.))
            .child(pro_pill_indicator(
                "ks-vendor-pill",
                format!("c-{}", self.chip_idx),
                chip_sensor.clone(),
                6.,
                t.tray_bg,
                Some(t.brand_bg),
                true,
            ));
        for (idx, cp) in CHIPS.iter().enumerate() {
            let sel = self.chip_idx == idx;
            vendor_cards = vendor_cards.child(
                Tactile::outlined_card(
                    ("ks-vendor-card", idx),
                    if sel { transparent_black() } else { t.input_bg },
                    t.hover_bg,
                    if sel { transparent_black() } else { t.border },
                    t.brand_bg,
                    t.dark,
                )
                .flex_1()
                .min_w_0()
                .px(px(8.))
                .py(px(5.))
                .radius(6.)
                .elevated(!sel)
                .flex_col()
                .items_start()
                .gap(px(1.))
                .tip(format!(
                    "{} · {}",
                    tr(zh, cp.zh_name, cp.en_name),
                    cp.node_name
                ))
                .on_press(cx, move |v, _, cx| {
                    v.chip_idx = idx;
                    v.open_menu = None;
                    cx.notify();
                })
                .when(sel, |d| d.child(pro_mark_selected(&chip_sensor)))
                .child(
                    div()
                        .relative()
                        .w_full()
                        .truncate()
                        .text_size(px(11.))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(t.ink)
                        .child(tr(zh, cp.card_zh, cp.card_en)),
                )
                .child(
                    div()
                        .relative()
                        .w_full()
                        .truncate()
                        .font_family("Fira Code")
                        .text_size(px(9.5))
                        .text_color(t.muted)
                        .child(cp.spec),
                ),
            );
        }

        // 4. Placement topology cards (`pro_pill_indicator` + `Tactile`)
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
        let topo_sensor = pro_selection_sensor();
        let mut mode_cards = div()
            .relative()
            .flex()
            .gap(px(6.))
            .child(pro_pill_indicator(
                "ks-topo-pill",
                format!("topo-{}", self.topo_idx),
                topo_sensor.clone(),
                6.,
                t.tray_bg,
                Some(t.brand_bg),
                true,
            ));
        for (idx, (t1, t2)) in modes.iter().enumerate() {
            let sel = self.topo_idx == idx;
            mode_cards = mode_cards.child(
                Tactile::outlined_card(
                    ("ks-topo-card", idx),
                    if sel { transparent_black() } else { t.input_bg },
                    t.hover_bg,
                    if sel { transparent_black() } else { t.border },
                    t.brand_bg,
                    t.dark,
                )
                .flex_1()
                .min_w_0()
                .px(px(8.))
                .py(px(5.))
                .radius(6.)
                .elevated(!sel)
                .flex_col()
                .items_start()
                .on_press(cx, move |v, _, cx| {
                    v.topo_idx = idx;
                    if idx >= 2 {
                        v.gpu_mask[1] = true;
                    }
                    cx.notify();
                })
                .when(sel, |d| d.child(pro_mark_selected(&topo_sensor)))
                .child(
                    div()
                        .relative()
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(t.ink)
                        .child(*t1),
                )
                .child(
                    div()
                        .relative()
                        .text_size(px(10.))
                        .text_color(t.muted)
                        .truncate()
                        .child(*t2),
                ),
            );
        }

        // 5. `[0..7]` GPU slot tactile pills
        let mut gpu_slots = div().flex().items_center().gap(px(4.));
        for g in 0..8usize {
            let on = self.gpu_mask[g];
            gpu_slots = gpu_slots.child(
                Tactile::outlined_card(
                    ("ks-gpu-slot", g),
                    t.input_bg,
                    t.hover_bg,
                    t.border,
                    t.brand_bg,
                    t.dark,
                )
                .size(px(22.))
                .radius(4.)
                .justify_center()
                .lit(on)
                .lit_fill(t.brand_bg)
                .tip(format!("GPU #{g} · {:.0} GiB", cap_per_gpu))
                .on_press(cx, move |v, _, cx| {
                    v.gpu_mask[g] = !v.gpu_mask[g];
                    if v.gpu_mask.iter().all(|&x| !x) {
                        v.gpu_mask[g] = true;
                    }
                    cx.notify();
                })
                .child(
                    div()
                        .font_family("Fira Code")
                        .text_size(px(10.))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(if on { t.brand_fg } else { t.muted })
                        .child(format!("{g}")),
                ),
            );
        }

        // 6. Expert mode fold-down controls (`pro_fold` 0.24s measured-height spring)
        let eng_sensor = pro_selection_sensor();
        let mut eng_strip = div()
            .relative()
            .p(px(2.))
            .rounded_full()
            .bg(t.card_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .items_center()
            .gap(px(2.))
            .child(pro_pill_indicator(
                "ks-eng-pill",
                format!("eng-{}", self.engine_idx),
                eng_sensor.clone(),
                999.,
                t.brand_bg,
                None,
                false,
            ));
        for (e_idx, (ename, _)) in ENGINES.iter().enumerate() {
            let sel = self.engine_idx == e_idx;
            eng_strip = eng_strip.child(
                Tactile::ghost(
                    ("ks-eng-opt", e_idx),
                    t.hover_bg,
                    transparent_black(),
                    t.dark,
                )
                .px(px(9.))
                .py(px(3.))
                .radius(999.)
                .on_press(cx, move |v, _, cx| {
                    v.engine_idx = e_idx;
                    if e_idx == 2 {
                        v.topo_idx = 3;
                        v.gpu_mask[1] = true;
                    }
                    cx.notify();
                })
                .when(sel, |d| d.child(pro_mark_selected(&eng_sensor)))
                .child(
                    div()
                        .relative()
                        .text_size(px(10.5))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(if sel { t.brand_fg } else { t.muted })
                        .child(*ename),
                ),
            );
        }

        let tp_count = self.selected_gpu_count();
        let cmd_preview = format!(
            "vllm serve {} --served-model-name {} --tp {} {}{}",
            model.id,
            model.pub_name,
            tp_count,
            ENGINES[self.engine_idx].1,
            if self.kv_fp8 {
                " --kv-cache-dtype fp8"
            } else {
                ""
            }
        );
        let fp8_switch = pro_switch(
            "ks-kv-fp8-sw",
            tr(zh, "FP8 KV 缓存量化", "FP8 KV Cache"),
            self.kv_fp8,
            cx,
            |v, _, cx| {
                v.kv_fp8 = !v.kv_fp8;
                cx.notify();
            },
        );
        let expert_card = div()
            .p(px(10.))
            .rounded(px(7.))
            .bg(t.tray_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .flex_col()
            .gap(px(7.))
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .gap(px(8.))
                    .child(eng_strip)
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .text_size(px(11.))
                            .text_color(t.muted)
                            .child(tr(zh, "KV FP8 压缩", "KV FP8"))
                            .child(fp8_switch),
                    ),
            )
            .child(
                div()
                    .px(px(8.))
                    .py(px(5.))
                    .rounded(px(5.))
                    .bg(t.card_bg)
                    .border_1()
                    .border_color(t.border)
                    .font_family("Fira Code")
                    .text_size(px(10.))
                    .text_color(t.row_ink)
                    .truncate()
                    .child(cmd_preview),
            );

        // 7. Spring-animated 3-segment VRAM bar (`0.34s` spring)
        let w_ratio = (weight_gib / total_cap).clamp(0.06, 0.90);
        let e_ratio = (engine_gib / total_cap).clamp(0.03, (0.96 - w_ratio).max(0.03));
        let k_ratio = if fits {
            (kv_pool / total_cap).clamp(0.04, (0.97 - w_ratio - e_ratio).max(0.0))
        } else {
            (1.0 - w_ratio - e_ratio).max(0.0)
        };

        let anim_w = pro_spring_f32("ks-vram-seg-w", w_ratio, 0.34, w, cx).clamp(0.0, 0.94);
        let anim_e = pro_spring_f32("ks-vram-seg-e", e_ratio, 0.34, w, cx)
            .clamp(0.0, (0.98 - anim_w).max(0.0));
        let anim_k = pro_spring_f32("ks-vram-seg-k", k_ratio, 0.34, w, cx)
            .clamp(0.0, (1.0 - anim_w - anim_e).max(0.0));

        let req_label = |txt: &'static str| {
            div()
                .flex()
                .items_center()
                .gap(px(3.))
                .text_size(px(11.))
                .child(div().text_color(t.danger).child("*"))
                .child(div().text_color(t.ink).child(txt))
        };

        let vram_legend_row =
            |id_key: &'static str, dot_c: Hsla, label: &'static str, gib: f32, val_c: Hsla| {
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .text_size(px(11.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .text_color(t.muted)
                            .child(div().size(px(7.)).rounded(px(2.)).bg(dot_c))
                            .child(label),
                    )
                    .child(div().font_family("Fira Code").child(pro_rolling_number(
                        id_key,
                        f64::from(gib),
                        1,
                        "",
                        " GiB",
                        11.,
                        FontWeight::MEDIUM,
                        val_c,
                    )))
            };

        div()
            .flex()
            .flex_col()
            .gap(px(10.))
            .child(Self::page_header(
                Some(tr(
                    zh,
                    "推理服务 / 部署列表 / 创建部署",
                    "Inference / Deployments / Create",
                )),
                tr(zh, "创建部署", "Deploy Model"),
                tr(
                    zh,
                    "选择模型与目标芯片，启动前自动评估权重、引擎开销与 KV Cache 显存容量",
                    "Select model and target accelerator; pre-validate weights, runtime overhead, and KV cache",
                ),
                Some(mode_switch),
                t,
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
                            .gap(px(9.))
                            // Card 1: Basic Configuration
                            .child(
                                div()
                                    .p(px(11.))
                                    .rounded(px(8.))
                                    .bg(t.card_bg)
                                    .border_1()
                                    .border_color(t.border)
                                    .flex()
                                    .flex_col()
                                    .gap(px(8.))
                                    .child(
                                        div()
                                            .flex()
                                            .items_center()
                                            .justify_between()
                                            .child(
                                                div()
                                                    .text_size(px(12.5))
                                                    .font_weight(FontWeight::SEMIBOLD)
                                                    .text_color(t.ink)
                                                    .child(tr(zh, "基础配置", "Basic Configuration")),
                                            )
                                            .child(
                                                div()
                                                    .text_size(px(10.5))
                                                    .text_color(t.emerald)
                                                    .child(tr(
                                                        zh,
                                                        "● 已应用真机验证规格",
                                                        "● Verified launch spec",
                                                    )),
                                            ),
                                    )
                                    .child(
                                        div()
                                            .flex()
                                            .gap(px(10.))
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .min_w_0()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(3.))
                                                    .child(req_label(tr(zh, "模型", "Model")))
                                                    .child(
                                                        div()
                                                            .relative()
                                                            .child(
                                                                Tactile::outlined_card(
                                                                    "ks-sel-model",
                                                                    t.input_bg,
                                                                    t.hover_bg,
                                                                    t.border,
                                                                    t.brand_bg,
                                                                    t.dark,
                                                                )
                                                                .w_full()
                                                                .h(px(30.))
                                                                .px(px(10.))
                                                                .radius(6.)
                                                                .elevated(false)
                                                                .justify_between()
                                                                .on_press(cx, |v, _, cx| {
                                                                    v.open_menu = if v.open_menu
                                                                        == Some(OpenMenu::Model)
                                                                    {
                                                                        None
                                                                    } else {
                                                                        Some(OpenMenu::Model)
                                                                    };
                                                                    cx.notify();
                                                                })
                                                                .child(
                                                                    div()
                                                                        .min_w_0()
                                                                        .truncate()
                                                                        .font_family("Fira Code")
                                                                        .text_size(px(11.))
                                                                        .text_color(t.ink)
                                                                        .child(model.id),
                                                                )
                                                                .child(p_icon(
                                                                    ProIcon::ChevronDown,
                                                                    12.,
                                                                    t.muted,
                                                                )),
                                                            )
                                                            .child(showcase_menu(
                                                                "ks-model-menu",
                                                                model_menu_open,
                                                                MenuCorner::BelowStart,
                                                                278.,
                                                                t.dark,
                                                                model_menu_rows,
                                                                cx,
                                                                |v, _, cx| {
                                                                    v.open_menu = None;
                                                                    cx.notify();
                                                                },
                                                            )),
                                                    ),
                                            )
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .min_w_0()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(3.))
                                                    .child(req_label(tr(zh, "目标芯片", "Target Chip")))
                                                    .child(
                                                        div()
                                                            .relative()
                                                            .child(
                                                                Tactile::outlined_card(
                                                                    "ks-sel-chip",
                                                                    t.input_bg,
                                                                    t.hover_bg,
                                                                    t.border,
                                                                    t.brand_bg,
                                                                    t.dark,
                                                                )
                                                                .w_full()
                                                                .h(px(30.))
                                                                .px(px(10.))
                                                                .radius(6.)
                                                                .elevated(false)
                                                                .justify_between()
                                                                .on_press(cx, |v, _, cx| {
                                                                    v.open_menu = if v.open_menu
                                                                        == Some(OpenMenu::Chip)
                                                                    {
                                                                        None
                                                                    } else {
                                                                        Some(OpenMenu::Chip)
                                                                    };
                                                                    cx.notify();
                                                                })
                                                                .child(
                                                                    div()
                                                                        .min_w_0()
                                                                        .truncate()
                                                                        .text_size(px(11.))
                                                                        .text_color(t.ink)
                                                                        .child(tr(
                                                                            zh,
                                                                            chip.zh_name,
                                                                            chip.en_name,
                                                                        )),
                                                                )
                                                                .child(p_icon(
                                                                    ProIcon::ChevronDown,
                                                                    12.,
                                                                    t.muted,
                                                                )),
                                                            )
                                                            .child(showcase_menu(
                                                                "ks-chip-menu",
                                                                chip_menu_open,
                                                                MenuCorner::BelowEnd,
                                                                246.,
                                                                t.dark,
                                                                chip_menu_rows,
                                                                cx,
                                                                |v, _, cx| {
                                                                    v.open_menu = None;
                                                                    cx.notify();
                                                                },
                                                            )),
                                                    ),
                                            ),
                                    )
                                    .child(model_presets)
                                    .child(vendor_cards)
                                    .child(
                                        div()
                                            .flex()
                                            .gap(px(10.))
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .min_w_0()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(3.))
                                                    .child(req_label(tr(zh, "部署名称", "Name")))
                                                    .child(
                                                        div()
                                                            .id("ks-name-box")
                                                            .h(px(30.))
                                                            .px(px(10.))
                                                            .rounded(px(6.))
                                                            .bg(t.input_bg)
                                                            .border_1()
                                                            .border_color(t.border)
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
                                                                    .h(px(19.))
                                                                    .text_color(t.ink)
                                                                    .child(self.name_editor.clone()),
                                                            ),
                                                    ),
                                            )
                                            .child(
                                                div()
                                                    .flex_1()
                                                    .min_w_0()
                                                    .flex()
                                                    .flex_col()
                                                    .gap(px(3.))
                                                    .child(
                                                        div()
                                                            .text_size(px(11.))
                                                            .text_color(t.ink)
                                                            .child(tr(zh, "对外模型名", "Served ID")),
                                                    )
                                                    .child(
                                                        div()
                                                            .h(px(30.))
                                                            .px(px(10.))
                                                            .rounded(px(6.))
                                                            .bg(t.input_bg)
                                                            .border_1()
                                                            .border_color(t.border)
                                                            .flex()
                                                            .items_center()
                                                            .font_family("Fira Code")
                                                            .text_size(px(11.))
                                                            .text_color(t.muted)
                                                            .child(model.pub_name),
                                                    ),
                                            ),
                                    ),
                            )
                            // Card 2: Node & GPU Placement + `pro_fold` Expert Controls
                            .child(
                                div()
                                    .p(px(11.))
                                    .rounded(px(8.))
                                    .bg(t.card_bg)
                                    .border_1()
                                    .border_color(t.border)
                                    .flex()
                                    .flex_col()
                                    .gap(px(8.))
                                    .child(
                                        div()
                                            .flex()
                                            .items_center()
                                            .justify_between()
                                            .gap(px(8.))
                                            .child(
                                                div()
                                                    .text_size(px(12.5))
                                                    .font_weight(FontWeight::SEMIBOLD)
                                                    .text_color(t.ink)
                                                    .child(tr(
                                                        zh,
                                                        "节点与加速卡调度",
                                                        "Node & GPU Placement",
                                                    )),
                                            )
                                            .child(
                                                div()
                                                    .min_w_0()
                                                    .truncate()
                                                    .font_family("Fira Code")
                                                    .text_size(px(10.))
                                                    .text_color(t.muted)
                                                    .child(model.image),
                                            ),
                                    )
                                    .child(mode_cards)
                                    .child(
                                        div()
                                            .p(px(8.))
                                            .rounded(px(6.))
                                            .bg(t.tray_bg)
                                            .border_1()
                                            .border_color(t.border)
                                            .flex()
                                            .items_center()
                                            .justify_between()
                                            .gap(px(8.))
                                            .child(
                                                div()
                                                    .flex()
                                                    .items_center()
                                                    .gap(px(7.))
                                                    .child(server_icon(14., t.ink))
                                                    .child(
                                                        div()
                                                            .font_family("Fira Code")
                                                            .text_size(px(11.))
                                                            .font_weight(FontWeight::SEMIBOLD)
                                                            .text_color(t.ink)
                                                            .child(chip.node_name),
                                                    )
                                                    .child(
                                                        div()
                                                            .text_size(px(10.5))
                                                            .text_color(t.emerald)
                                                            .child(tr(zh, "已匹配", "Matched")),
                                                    ),
                                            )
                                            .child(gpu_slots),
                                    )
                                    .child(pro_fold(
                                        "ks-expert-fold",
                                        !self.quick_mode,
                                        76.,
                                        8.,
                                        move || expert_card.into_any_element(),
                                    )),
                            ),
                    )
                    // Right `.deploy-config-evaluation` (`DeployStepSummary.tsx` + `VRAMBreakdown`)
                    .child(
                        div()
                            .w(px(262.))
                            .flex_none()
                            .p(px(12.))
                            .rounded(px(8.))
                            .bg(t.card_bg)
                            .border_1()
                            .border_color(t.border)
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
                                            .font_weight(FontWeight::BOLD)
                                            .text_color(t.ink)
                                            .child(tr(zh, "配置评估", "Evaluation")),
                                    )
                                    .child(
                                        div()
                                            .px(px(6.))
                                            .py(px(1.5))
                                            .rounded(px(4.))
                                            .bg(if fits {
                                                t.emerald.opacity(0.14)
                                            } else {
                                                t.danger.opacity(0.15)
                                            })
                                            .child(pro_swap_label(
                                                "ks-fit-badge",
                                                if fits {
                                                    tr(zh, "✓ 校验通过", "✓ Passed")
                                                } else {
                                                    tr(zh, "! 显存不足", "! Insufficient")
                                                },
                                                10.5,
                                                FontWeight::SEMIBOLD,
                                                if fits { t.emerald } else { t.danger },
                                            )),
                                    ),
                            )
                            // Utilization header + rolling percentage
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .text_size(px(10.5))
                                    .text_color(t.muted)
                                    .child(tr(zh, "显存预算占用", "Estimated VRAM"))
                                    .child(
                                        div().font_family("Fira Code").child(pro_rolling_number(
                                            "ks-vram-util-pct",
                                            f64::from(util_pct),
                                            0,
                                            "",
                                            "%",
                                            11.,
                                            FontWeight::SEMIBOLD,
                                            if fits { t.ink } else { t.danger },
                                        )),
                                    ),
                            )
                            // Spring-animated 3-segment VRAM bar (`模型权重` blue, `推理引擎开销` amber, `KV 缓存池` emerald)
                            .child(
                                div()
                                    .w_full()
                                    .h(px(10.))
                                    .rounded_full()
                                    .bg(t.tray_bg)
                                    .border_1()
                                    .border_color(t.border)
                                    .overflow_hidden()
                                    .flex()
                                    .child(div().h_full().w(relative(anim_w)).bg(t.blue))
                                    .child(div().h_full().w(relative(anim_e)).bg(t.amber))
                                    .child(div().h_full().w(relative(anim_k)).bg(if fits {
                                        t.emerald
                                    } else {
                                        t.danger
                                    })),
                            )
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .gap(px(4.))
                                    .child(vram_legend_row(
                                        "ks-vr-w",
                                        t.blue,
                                        tr(zh, "模型权重", "Model Weights"),
                                        weight_gib,
                                        t.ink,
                                    ))
                                    .child(vram_legend_row(
                                        "ks-vr-e",
                                        t.amber,
                                        tr(zh, "推理引擎开销", "Engine Overhead"),
                                        engine_gib,
                                        t.ink,
                                    ))
                                    .child(vram_legend_row(
                                        "ks-vr-k",
                                        t.emerald,
                                        tr(zh, "KV 缓存池", "KV Cache Pool"),
                                        kv_pool,
                                        t.emerald,
                                    ))
                                    .child(
                                        div()
                                            .pt(px(2.))
                                            .border_t_1()
                                            .border_color(t.border)
                                            .flex()
                                            .items_center()
                                            .justify_between()
                                            .text_size(px(11.))
                                            .text_color(t.muted)
                                            .child(tr(zh, "可用上限", "VRAM Budget"))
                                            .child(
                                                div().font_family("Fira Code").child(
                                                    pro_rolling_number(
                                                        "ks-vr-cap",
                                                        f64::from(total_cap),
                                                        0,
                                                        "",
                                                        " GiB",
                                                        11.,
                                                        FontWeight::SEMIBOLD,
                                                        t.ink,
                                                    ),
                                                ),
                                            ),
                                    ),
                            )
                            // Capsule `pro_switch` for `单卡 dGPU 显存切分`
                            .child(
                                div()
                                    .px(px(8.))
                                    .py(px(6.))
                                    .rounded(px(6.))
                                    .bg(t.tray_bg)
                                    .border_1()
                                    .border_color(t.border)
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .gap(px(8.))
                                    .child(
                                        div()
                                            .id("ks-dgpu-label")
                                            .flex_1()
                                            .min_w_0()
                                            .cursor_pointer()
                                            .text_size(px(11.))
                                            .text_color(t.row_ink)
                                            .on_click(cx.listener(|v, _, _, cx| {
                                                v.dgpu_share = !v.dgpu_share;
                                                cx.notify();
                                            }))
                                            .child(tr(
                                                zh,
                                                "单卡 dGPU 显存切分",
                                                "Single-GPU dGPU Split",
                                            )),
                                    )
                                    .child(pro_switch(
                                        "ks-dgpu-switch",
                                        tr(zh, "单卡 dGPU 显存切分", "Single-GPU dGPU Split"),
                                        self.dgpu_share,
                                        cx,
                                        |v, _, cx| {
                                            v.dgpu_share = !v.dgpu_share;
                                            cx.notify();
                                        },
                                    )),
                            )
                            // Primary Launch CTA (`ks-launch-btn` selector preserved!)
                            .child(
                                Tactile::primary("ks-launch-btn", t.brand_bg, t.brand_fg, t.dark)
                                    .selector("ks-launch-btn")
                                    .w_full()
                                    .h(px(32.))
                                    .radius(6.)
                                    .justify_center()
                                    .on_press(cx, move |v, _, cx| {
                                        let zh = v.effective_zh(cx);
                                        if !fits {
                                            v.gpu_mask[1] = true;
                                            v.toast = Some(ToastNotice::show(
                                                tr(
                                                    zh,
                                                    "✓ 已自动勾选第 2 张 GPU 以满足显存预算",
                                                    "✓ Enabled 2nd GPU slot to satisfy VRAM fit",
                                                ),
                                                false,
                                                cx,
                                            ));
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
                                        v.toast = Some(ToastNotice::show(
                                            tr(
                                                zh,
                                                "✓ 已创建推理部署并分配 GPU 槽位",
                                                "✓ Created inference deployment & allocated GPUs",
                                            ),
                                            false,
                                            cx,
                                        ));
                                        v.page = NavPage::Deployments;
                                        cx.notify();
                                    })
                                    .child(pro_swap_label(
                                        "ks-launch-lbl",
                                        if fits {
                                            tr(zh, "创建推理部署", "Create Deployment")
                                        } else {
                                            tr(zh, "扩容至 2 张 GPU", "Add 2nd GPU")
                                        },
                                        12.,
                                        FontWeight::SEMIBOLD,
                                        t.brand_fg,
                                    )),
                            ),
                    ),
            )
    }

    /// Exact `DashboardPage.tsx` + `OverviewParts.tsx` with clickable signal tiles,
    /// series-morphing `pro_trend_canvas` sparkline, and `pro_spring_bar` vendor bars.
    fn render_overview_page(
        &self,
        zh: bool,
        t: ZeronTheme,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let tray_bg: Hsla = if t.dark {
            rgb(0x171717).into()
        } else {
            rgb(0xf4f4f5).into()
        };
        let running_cnt = self.deployments.iter().filter(|d| !d.sleeping).count();
        let total_dep = self.deployments.len();
        let dep_s = format!("{running_cnt} / {total_dep}");

        let signals: [(&str, String, Hsla, &str); 4] = [
            (
                tr(zh, "就绪副本", "Ready Replicas"),
                dep_s,
                t.emerald,
                tr(zh, "全部通过 /v1 健康探针", "All /v1 probes healthy"),
            ),
            (
                tr(zh, "请求吞吐", "Request Rate"),
                "48.2 req/s".to_owned(),
                t.cyan,
                "Input 8,420 / Output 5,130 tok/s",
            ),
            (
                tr(zh, "首字延迟 P50", "TTFT P50"),
                "142 ms".to_owned(),
                t.emerald,
                tr(zh, "过去 6h 窗口稳定", "6h window steady"),
            ),
            (
                tr(zh, "集群总显存", "Fleet VRAM"),
                "320.9 TiB".to_owned(),
                t.violet,
                tr(zh, "1,003 节点 · 4,012 张卡", "1,003 nodes · 4,012 GPUs"),
            ),
        ];

        let sig_sensor = pro_selection_sensor();
        let mut sig_row = div()
            .relative()
            .flex()
            .gap(px(8.))
            .child(pro_pill_indicator(
                "ks-ov-sig-pill",
                format!("sig-{}", self.overview_sig_idx),
                sig_sensor.clone(),
                8.,
                t.card_bg,
                Some(t.brand_bg),
                true,
            ));
        for (idx, (lbl, val, dot_c, detail)) in signals.iter().enumerate() {
            let sel = self.overview_sig_idx == idx;
            sig_row = sig_row.child(
                Tactile::outlined_card(
                    ("ks-ov-sig", idx),
                    if sel { transparent_black() } else { t.card_bg },
                    t.hover_bg,
                    if sel { transparent_black() } else { t.border },
                    t.brand_bg,
                    t.dark,
                )
                .flex_1()
                .min_w_0()
                .p(px(10.))
                .radius(8.)
                .elevated(!sel)
                .flex_col()
                .items_start()
                .gap(px(4.))
                .on_press(cx, move |v, _, cx| {
                    v.overview_sig_idx = idx;
                    cx.notify();
                })
                .when(sel, |d| d.child(pro_mark_selected(&sig_sensor)))
                .child(
                    div()
                        .relative()
                        .flex()
                        .items_center()
                        .gap(px(6.))
                        .child(div().size(px(7.)).rounded_full().bg(*dot_c))
                        .child(div().text_size(px(11.)).text_color(t.muted).child(*lbl)),
                )
                .child(
                    div()
                        .relative()
                        .font_family("Fira Code")
                        .text_size(px(17.5))
                        .font_weight(FontWeight::BOLD)
                        .text_color(t.ink)
                        .child(val.clone()),
                )
                .child(
                    div()
                        .relative()
                        .w_full()
                        .truncate()
                        .text_size(px(10.5))
                        .text_color(t.muted)
                        .child(*detail),
                ),
            );
        }

        let win_sensor = pro_selection_sensor();
        let windows = ["1h", "6h", "24h"];
        let mut win_strip = div()
            .relative()
            .p(px(2.))
            .rounded_full()
            .bg(t.card_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .items_center()
            .gap(px(2.))
            .child(pro_pill_indicator(
                "ks-ov-win-pill",
                format!("ow-{}", self.overview_win_idx),
                win_sensor.clone(),
                999.,
                t.brand_bg,
                None,
                false,
            ));
        for (w_idx, w_lbl) in windows.iter().enumerate() {
            let sel = self.overview_win_idx == w_idx;
            win_strip = win_strip.child(
                Tactile::ghost(
                    ("ks-ov-win", w_idx),
                    t.hover_bg,
                    transparent_black(),
                    t.dark,
                )
                .px(px(8.))
                .py(px(2.5))
                .radius(999.)
                .on_press(cx, move |v, _, cx| {
                    v.overview_win_idx = w_idx;
                    cx.notify();
                })
                .when(sel, |d| d.child(pro_mark_selected(&win_sensor)))
                .child(
                    div()
                        .relative()
                        .font_family("Fira Code")
                        .text_size(px(10.5))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(if sel { t.brand_fg } else { t.muted })
                        .child(*w_lbl),
                ),
            );
        }

        let (series, cmp_series, chart_color, chart_caption) =
            match (self.overview_sig_idx, self.overview_win_idx) {
                (0, _) => (
                    vec![92., 94., 96., 96., 98., 100., 100., 100., 99., 100.],
                    Some(vec![90., 91., 92., 94., 95., 96., 96., 97., 98., 98.]),
                    t.emerald,
                    tr(
                        zh,
                        "在线副本健康率 (%) · 零掉线",
                        "Ready replica availability (%)",
                    ),
                ),
                (1, 0) => (
                    vec![38., 42., 45., 41., 47., 52., 49., 54., 48., 51.],
                    Some(vec![29., 31., 34., 33., 36., 39., 37., 40., 38., 39.]),
                    t.cyan,
                    tr(
                        zh,
                        "实时请求吞吐 (req/s) vs 基线",
                        "Live Request Rate (req/s) vs baseline",
                    ),
                ),
                (1, 2) => (
                    vec![22., 19., 24., 35., 46., 54., 58., 51., 44., 48.],
                    Some(vec![20., 18., 22., 30., 41., 47., 50., 45., 40., 43.]),
                    t.cyan,
                    tr(
                        zh,
                        "24h 请求吞吐峰值曲线 (req/s)",
                        "24h Request Rate curve (req/s)",
                    ),
                ),
                (1, _) => (
                    vec![31., 35., 39., 44., 42., 49., 53., 47., 46., 48.2],
                    Some(vec![26., 28., 31., 35., 34., 38., 41., 39., 38., 40.]),
                    t.cyan,
                    tr(
                        zh,
                        "6h 词元生成与请求吞吐趋势",
                        "6h token & request throughput",
                    ),
                ),
                (2, 0) => (
                    vec![156., 149., 144., 151., 139., 136., 142., 138., 140., 142.],
                    Some(vec![
                        210., 204., 198., 205., 192., 188., 195., 190., 191., 194.,
                    ]),
                    t.emerald,
                    tr(
                        zh,
                        "首字延迟 TTFT P50 / P95 (ms)",
                        "TTFT P50 vs P95 latency (ms)",
                    ),
                ),
                (2, _) => (
                    vec![168., 162., 155., 148., 152., 145., 141., 144., 139., 142.],
                    Some(vec![
                        228., 219., 212., 206., 209., 199., 195., 198., 192., 195.,
                    ]),
                    t.emerald,
                    tr(
                        zh,
                        "首字延迟 TTFT P50 / P95 稳态曲线 (ms)",
                        "TTFT P50 / P95 steady window (ms)",
                    ),
                ),
                _ => (
                    vec![264., 272., 281., 290., 296., 304., 312., 316., 319., 320.9],
                    Some(vec![
                        240., 248., 252., 260., 268., 275., 282., 288., 291., 295.,
                    ]),
                    t.violet,
                    tr(zh, "集群已分配显存容量 (TiB)", "Allocated Fleet VRAM (TiB)"),
                ),
            };

        let vendors = [
            (
                "ov-v0",
                "NVIDIA H800 / A100",
                "2,400 GPUs · 192.0 TiB",
                0.72_f32,
                t.emerald,
            ),
            (
                "ov-v1",
                "Huawei Ascend 910C",
                "960 NPUs · 61.4 TiB",
                0.58,
                t.cyan,
            ),
            (
                "ov-v2",
                "T-Head PPU + AMD MI300X",
                "652 XPUs · 67.5 TiB",
                0.44,
                t.violet,
            ),
        ];

        div()
            .flex()
            .flex_col()
            .gap(px(11.))
            .child(Self::page_header(
                None,
                tr(zh, "概览", "Overview"),
                tr(
                    zh,
                    "集群实时推理信号、异构加速卡占用分布与存储健康状态",
                    "Live serving signals, heterogeneous card occupancy, and cluster capacity",
                ),
                Some(win_strip.into_any_element()),
                t,
            ))
            // `Block` 1: Serving Signals + Morphing Sparkline
            .child(
                div()
                    .p(px(10.))
                    .rounded(px(12.))
                    .bg(tray_bg)
                    .border_1()
                    .border_color(t.border)
                    .flex()
                    .flex_col()
                    .gap(px(8.))
                    .child(
                        div()
                            .px(px(4.))
                            .flex()
                            .items_center()
                            .justify_between()
                            .child(
                                div()
                                    .text_size(px(12.))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(t.ink)
                                    .child(tr(zh, "推理服务信号", "Serving Signals")),
                            )
                            .child(
                                div()
                                    .text_size(px(11.))
                                    .text_color(t.muted)
                                    .child(chart_caption),
                            ),
                    )
                    .child(sig_row)
                    .child(
                        div()
                            .id("ks-ov-trend-card")
                            .px(px(10.))
                            .py(px(6.))
                            .rounded(px(8.))
                            .bg(t.card_bg)
                            .border_1()
                            .border_color(t.border)
                            .child(pro_trend_canvas(
                                series,
                                cmp_series,
                                chart_color,
                                0.16,
                                1.0,
                                68.,
                            )),
                    ),
            )
            // `Block` 2: Heterogeneous Fleet Composition (`pro_spring_bar`)
            .child(
                div()
                    .p(px(12.))
                    .rounded(px(12.))
                    .bg(t.card_bg)
                    .border_1()
                    .border_color(t.border)
                    .flex()
                    .flex_col()
                    .gap(px(8.))
                    .child(
                        div()
                            .text_size(px(12.5))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(t.ink)
                            .child(tr(zh, "异构厂商算力分布", "Fleet Capacity by Vendor")),
                    )
                    .children(vendors.into_iter().map(|(id_k, name, cap, ratio, bar_c)| {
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
                                            .text_color(t.ink)
                                            .child(name),
                                    )
                                    .child(
                                        div()
                                            .font_family("Fira Code")
                                            .text_color(t.muted)
                                            .child(cap),
                                    ),
                            )
                            .child(pro_spring_bar(id_k, ratio, 6., 999., tray_bg, bar_c))
                    })),
            )
    }

    /// Dedicated `MonitorPage.tsx` with time-range & metric pill strips + morphing `pro_trend_canvas`.
    fn render_monitor_page(
        &self,
        zh: bool,
        t: ZeronTheme,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let win_sensor = pro_selection_sensor();
        let ranges = ["15m", "1h", "6h", "24h"];
        let mut range_bar = div()
            .relative()
            .p(px(2.))
            .rounded_full()
            .bg(t.tray_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .items_center()
            .gap(px(2.))
            .child(pro_pill_indicator(
                "ks-mon-win-pill",
                format!("mw-{}", self.monitor_win_idx),
                win_sensor.clone(),
                999.,
                t.brand_bg,
                None,
                false,
            ));
        for (idx, lbl) in ranges.iter().enumerate() {
            let sel = self.monitor_win_idx == idx;
            range_bar = range_bar.child(
                Tactile::ghost(("ks-mon-rng", idx), t.hover_bg, transparent_black(), t.dark)
                    .px(px(9.))
                    .py(px(3.))
                    .radius(999.)
                    .on_press(cx, move |v, _, cx| {
                        v.monitor_win_idx = idx;
                        cx.notify();
                    })
                    .when(sel, |d| d.child(pro_mark_selected(&win_sensor)))
                    .child(
                        div()
                            .relative()
                            .font_family("Fira Code")
                            .text_size(px(10.5))
                            .text_color(if sel { t.brand_fg } else { t.muted })
                            .child(*lbl),
                    ),
            );
        }

        let tab_sensor = pro_selection_sensor();
        let tabs = [
            tr(zh, "集群词元吞吐 (tok/s)", "Cluster Tokens/s"),
            tr(zh, "首字与解码延迟 (TTFT)", "TTFT & TPOT Latency"),
            tr(zh, "KV 缓存池水位 (%)", "KV Cache Occupancy"),
        ];
        let mut metric_tabs = div()
            .relative()
            .p(px(2.))
            .rounded(px(7.))
            .bg(t.tray_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .items_center()
            .gap(px(3.))
            .child(pro_pill_indicator(
                "ks-mon-tab-pill",
                format!("mt-{}", self.monitor_tab_idx),
                tab_sensor.clone(),
                5.,
                t.card_bg,
                Some(t.border),
                true,
            ));
        for (idx, lbl) in tabs.iter().enumerate() {
            let sel = self.monitor_tab_idx == idx;
            metric_tabs = metric_tabs.child(
                Tactile::ghost(("ks-mon-tab", idx), t.hover_bg, transparent_black(), t.dark)
                    .px(px(10.))
                    .py(px(4.))
                    .radius(5.)
                    .on_press(cx, move |v, _, cx| {
                        v.monitor_tab_idx = idx;
                        cx.notify();
                    })
                    .when(sel, |d| d.child(pro_mark_selected(&tab_sensor)))
                    .child(
                        div()
                            .relative()
                            .text_size(px(11.5))
                            .font_weight(if sel {
                                FontWeight::SEMIBOLD
                            } else {
                                FontWeight::NORMAL
                            })
                            .text_color(if sel { t.ink } else { t.muted })
                            .child(*lbl),
                    ),
            );
        }

        let bump = (self.monitor_win_idx as f32) * 6.5;
        let (vals, cmp, color, summary) = match self.monitor_tab_idx {
            0 => (
                vec![
                    7200. + bump * 40.,
                    7850.,
                    8120.,
                    7940.,
                    8420.,
                    8890.,
                    8610.,
                    9120. - bump * 25.,
                    8760.,
                    8950.,
                ],
                Some(vec![
                    4300., 4680., 4920., 4810., 5130., 5420., 5290., 5580., 5310., 5490.,
                ]),
                t.cyan,
                "Prompt 8,950 tok/s · Generation 5,490 tok/s · 0.00% 5xx",
            ),
            1 => (
                vec![
                    164. - bump,
                    158.,
                    149.,
                    152.,
                    144.,
                    138.,
                    141.,
                    136. + bump,
                    140.,
                    142.,
                ],
                Some(vec![
                    228., 220., 208., 214., 202., 196., 198., 191., 195., 197.,
                ]),
                t.emerald,
                "TTFT P50 142 ms · P95 197 ms · TPOT P50 14.8 ms",
            ),
            _ => (
                vec![
                    54. + bump * 0.4,
                    58.,
                    63.,
                    67.,
                    64.,
                    71.,
                    74.,
                    69.,
                    72.,
                    70.5,
                ],
                Some(vec![48., 50., 53., 55., 54., 58., 60., 57., 59., 58.]),
                t.violet,
                "Active KV Blocks 70.5% · Prefix Cache Hit 84.6% · Preemptions 0/s",
            ),
        };

        div()
            .flex()
            .flex_col()
            .gap(px(11.))
            .child(Self::page_header(
                None,
                tr(zh, "监控中心", "Service Monitor"),
                tr(
                    zh,
                    "网关词元吞吐、首字延迟分位数与在线服务健康探针",
                    "Cluster token throughput, TTFT quantiles, and live /v1 service probes",
                ),
                Some(range_bar.into_any_element()),
                t,
            ))
            .child(
                div()
                    .p(px(12.))
                    .rounded(px(10.))
                    .bg(t.card_bg)
                    .border_1()
                    .border_color(t.border)
                    .flex()
                    .flex_col()
                    .gap(px(10.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .justify_between()
                            .gap(px(8.))
                            .child(metric_tabs)
                            .child(
                                div()
                                    .font_family("Fira Code")
                                    .text_size(px(10.5))
                                    .text_color(t.muted)
                                    .child(summary),
                            ),
                    )
                    .child(
                        div()
                            .id("ks-mon-chart")
                            .child(pro_trend_canvas(vals, cmp, color, 0.18, 1.0, 118.)),
                    ),
            )
            .child(
                div()
                    .rounded(px(8.))
                    .bg(t.card_bg)
                    .border_1()
                    .border_color(t.border)
                    .overflow_hidden()
                    .children(self.deployments.iter().enumerate().map(|(i, dep)| {
                        div()
                            .px(px(12.))
                            .py(px(8.))
                            .when(i > 0, |d| d.border_t_1().border_color(t.border))
                            .flex()
                            .items_center()
                            .justify_between()
                            .text_size(px(11.5))
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(8.))
                                    .child(div().size(px(7.)).rounded_full().bg(if dep.sleeping {
                                        t.amber
                                    } else {
                                        t.emerald
                                    }))
                                    .child(
                                        div()
                                            .font_family("Fira Code")
                                            .font_weight(FontWeight::SEMIBOLD)
                                            .text_color(t.ink)
                                            .child(dep.name.clone()),
                                    )
                                    .child(
                                        div()
                                            .font_family("Fira Code")
                                            .text_color(t.muted)
                                            .child(dep.node),
                                    ),
                            )
                            .child(
                                div()
                                    .font_family("Fira Code")
                                    .text_size(px(11.))
                                    .text_color(if dep.sleeping { t.amber } else { t.emerald })
                                    .child(if dep.sleeping {
                                        tr(zh, "已休眠 (0 GiB 占用)", "Sleeping (0 GiB)")
                                    } else {
                                        "HTTP 200 · TTFT 138ms"
                                    }),
                            )
                    })),
            )
    }

    fn render_deployments_page(
        &self,
        zh: bool,
        t: ZeronTheme,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let new_btn = Tactile::primary("ks-dep-new", t.brand_bg, t.brand_fg, t.dark)
            .h(px(30.))
            .px(px(12.))
            .radius(6.)
            .gap(px(5.))
            .on_press(cx, |v, _, cx| {
                v.page = NavPage::Deploy;
                cx.notify();
            })
            .child(p_icon(ProIcon::Plus, 12., t.brand_fg))
            .child(
                div()
                    .text_size(px(11.5))
                    .font_weight(FontWeight::SEMIBOLD)
                    .child(tr(zh, "创建部署", "Deploy Model")),
            )
            .into_any_element();

        let mut rows = div().flex().flex_col();
        for (idx, dep) in self.deployments.iter().enumerate() {
            let sleeping = dep.sleeping;
            let dep_name = dep.name.clone();
            rows = rows.child(
                div()
                    .px(px(12.))
                    .py(px(9.))
                    .when(idx > 0, |d| d.border_t_1().border_color(t.border))
                    .flex()
                    .items_center()
                    .justify_between()
                    .gap(px(8.))
                    .text_size(px(11.5))
                    .child(
                        div()
                            .w(px(124.))
                            .font_family("Fira Code")
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(t.ink)
                            .truncate()
                            .child(dep.name.clone()),
                    )
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .truncate()
                            .font_family("Fira Code")
                            .text_color(t.muted)
                            .child(format!("{} -> {}", dep.model, dep.public_name)),
                    )
                    .child(div().w(px(98.)).text_color(t.muted).child(dep.engine))
                    .child(
                        div()
                            .w(px(108.))
                            .font_family("Fira Code")
                            .text_color(t.muted)
                            .child(dep.node),
                    )
                    .child(div().w(px(68.)).child(pro_swap_label(
                        ("ks-dep-st", idx),
                        if sleeping {
                            tr(zh, "已休眠", "Asleep")
                        } else {
                            tr(zh, "运行中", "Running")
                        },
                        11.5,
                        FontWeight::MEDIUM,
                        if sleeping { t.amber } else { t.emerald },
                    )))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(
                                Tactile::ghost(
                                    ("ks-dep-try", idx),
                                    t.hover_bg,
                                    transparent_black(),
                                    t.dark,
                                )
                                .px(px(7.))
                                .py(px(3.))
                                .radius(5.)
                                .tip(tr(zh, "在试验场验证此模型", "Open in Playground"))
                                .on_press(cx, move |v, _, cx| {
                                    v.page = NavPage::Playground;
                                    v.push_playground_preset(idx % 3, cx);
                                })
                                .child(
                                    div()
                                        .text_size(px(11.))
                                        .text_color(t.muted)
                                        .child(tr(zh, "对话", "Chat")),
                                ),
                            )
                            .child(
                                Tactile::outlined_card(
                                    ("ks-sleep-btn", idx),
                                    t.card_bg,
                                    t.hover_bg,
                                    t.border,
                                    t.brand_bg,
                                    t.dark,
                                )
                                .px(px(9.))
                                .py(px(3.5))
                                .radius(5.)
                                .lit(sleeping)
                                .lit_fill(t.amber.opacity(0.14))
                                .on_press(cx, move |v, _, cx| {
                                    let zh = v.effective_zh(cx);
                                    let mut now_sleeping = false;
                                    if let Some(d) = v.deployments.get_mut(idx) {
                                        d.sleeping = !d.sleeping;
                                        now_sleeping = d.sleeping;
                                    }
                                    let msg = if now_sleeping {
                                        format!(
                                            "{} {}",
                                            dep_name,
                                            tr(
                                                zh,
                                                "已休眠让出 GPU 显存槽位",
                                                "slept & yielded GPU VRAM"
                                            )
                                        )
                                    } else {
                                        format!(
                                            "✓ {} {}",
                                            dep_name,
                                            tr(
                                                zh,
                                                "已唤醒并恢复 /v1 路由",
                                                "woken & restored to /v1 router"
                                            )
                                        )
                                    };
                                    v.toast = Some(ToastNotice::show(msg, now_sleeping, cx));
                                    cx.notify();
                                })
                                .child(
                                    div()
                                        .text_size(px(11.))
                                        .font_weight(FontWeight::MEDIUM)
                                        .text_color(if sleeping { t.amber } else { t.ink })
                                        .child(if sleeping {
                                            tr(zh, "唤醒", "Wake")
                                        } else {
                                            tr(zh, "休眠让卡", "Sleep")
                                        }),
                                ),
                            ),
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
                t,
            ))
            .child(
                div()
                    .rounded(px(8.))
                    .bg(t.card_bg)
                    .border_1()
                    .border_color(t.border)
                    .overflow_hidden()
                    .child(rows),
            )
    }

    /// Interactive `PlaygroundPage.tsx` (`试验场`) with 60fps `StreamClock` token streaming.
    fn render_playground_page(
        &self,
        zh: bool,
        t: ZeronTheme,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let m_sensor = pro_selection_sensor();
        let mut model_bar = div()
            .relative()
            .p(px(2.))
            .rounded_full()
            .bg(t.tray_bg)
            .border_1()
            .border_color(t.border)
            .flex()
            .items_center()
            .gap(px(2.))
            .child(pro_pill_indicator(
                "ks-pg-model-pill",
                format!("pgm-{}", self.pg_model_idx),
                m_sensor.clone(),
                999.,
                t.brand_bg,
                None,
                false,
            ));
        for (idx, mp) in MODELS.iter().enumerate() {
            let sel = self.pg_model_idx == idx;
            model_bar = model_bar.child(
                Tactile::ghost(("ks-pg-mod", idx), t.hover_bg, transparent_black(), t.dark)
                    .px(px(9.))
                    .py(px(3.))
                    .radius(999.)
                    .on_press(cx, move |v, _, cx| {
                        v.pg_model_idx = idx;
                        cx.notify();
                    })
                    .when(sel, |d| d.child(pro_mark_selected(&m_sensor)))
                    .child(
                        div()
                            .relative()
                            .font_family("Fira Code")
                            .text_size(px(10.5))
                            .text_color(if sel { t.brand_fg } else { t.muted })
                            .child(mp.pub_name),
                    ),
            );
        }

        let quick_prompts = [
            tr(
                zh,
                "估算 DeepSeek-R1 TP=2 并发",
                "Estimate R1 TP=2 concurrency",
            ),
            tr(zh, "生成 Mooncake PD 分离配置", "Mooncake PD disagg config"),
            tr(zh, "压测 /v1 首字延迟与吞吐", "Benchmark /v1 TTFT & tok/s"),
        ];
        let mut chips_row = div().flex().flex_wrap().gap(px(6.));
        for (p_idx, p_lbl) in quick_prompts.iter().enumerate() {
            chips_row = chips_row.child(
                Tactile::outlined_card(
                    ("ks-pg-chip", p_idx),
                    t.card_bg,
                    t.hover_bg,
                    t.border,
                    t.brand_bg,
                    t.dark,
                )
                .px(px(9.))
                .py(px(4.))
                .radius(999.)
                .gap(px(5.))
                .on_press(cx, move |v, _, cx| {
                    v.push_playground_preset(p_idx, cx);
                })
                .child(p_icon(ProIcon::Bolt, 11.5, t.cyan))
                .child(div().text_size(px(11.)).text_color(t.row_ink).child(*p_lbl)),
            );
        }

        let mut turns_col = div().flex().flex_col().gap(px(8.));
        for (idx, turn) in self.pg_turns.iter().enumerate() {
            let full = tr(zh, turn.reply_zh.as_ref(), turn.reply_en.as_ref());
            let (thinking, visible, streaming) = turn.stream.sample(full, w, cx);
            turns_col = turns_col.child(
                div()
                    .p(px(11.))
                    .rounded(px(8.))
                    .bg(t.card_bg)
                    .border_1()
                    .border_color(t.border)
                    .flex()
                    .flex_col()
                    .gap(px(7.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .justify_between()
                            .gap(px(8.))
                            .child(
                                div()
                                    .px(px(8.))
                                    .py(px(3.))
                                    .rounded(px(6.))
                                    .bg(t.brand_bg)
                                    .text_size(px(11.))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(t.brand_fg)
                                    .child(turn.prompt.clone()),
                            )
                            .child(
                                div()
                                    .font_family("Fira Code")
                                    .text_size(px(10.5))
                                    .text_color(t.emerald)
                                    .child(format!(
                                        "model=\"{}\" · TTFT {}ms · {:.1} tok/s",
                                        turn.model_id, turn.ttft_ms, turn.tok_per_s
                                    )),
                            ),
                    )
                    .child(if thinking {
                        div()
                            .p(px(9.))
                            .rounded(px(6.))
                            .bg(t.tray_bg)
                            .flex()
                            .items_center()
                            .gap(px(7.))
                            .text_size(px(11.5))
                            .text_color(t.muted)
                            .child(live_spinner(("ks-pg-spin", idx), true, 13., t.cyan))
                            .child(tr(
                                zh,
                                "正在建立 SSE 流并执行 Prefill...",
                                "Connecting SSE stream & running prefill...",
                            ))
                            .into_any_element()
                    } else {
                        div()
                            .p(px(9.))
                            .rounded(px(6.))
                            .bg(t.tray_bg)
                            .text_size(px(12.))
                            .line_height(px(18.))
                            .text_color(t.ink)
                            .child(if streaming {
                                format!("{visible} ▍")
                            } else {
                                visible.to_owned()
                            })
                            .into_any_element()
                    }),
            );
        }

        div()
            .flex()
            .flex_col()
            .gap(px(10.))
            .child(Self::page_header(
                None,
                tr(zh, "试验场", "Playground"),
                tr(
                    zh,
                    "直连统一 /v1/chat/completions 网关实时验证首字延迟与流式词元吞吐",
                    "Stream live /v1/chat/completions responses to verify TTFT and token throughput",
                ),
                Some(model_bar.into_any_element()),
                t,
            ))
            .child(chips_row)
            .child(turns_col)
            .child(
                div()
                    .p(px(8.))
                    .rounded(px(8.))
                    .bg(t.card_bg)
                    .border_1()
                    .border_color(t.border)
                    .flex()
                    .items_center()
                    .gap(px(8.))
                    .child(
                        div()
                            .id("ks-pg-input-box")
                            .flex_1()
                            .min_w_0()
                            .h(px(30.))
                            .px(px(10.))
                            .rounded(px(6.))
                            .bg(t.input_bg)
                            .border_1()
                            .border_color(t.border)
                            .flex()
                            .items_center()
                            .cursor(CursorStyle::IBeam)
                            .on_click(cx.listener(|v, _, win, cx| {
                                v.pg_editor.update(cx, |e, cx| e.focus(win, cx));
                            }))
                            .child(
                                div()
                                    .flex_1()
                                    .min_w_0()
                                    .h(px(19.))
                                    .text_color(t.ink)
                                    .child(self.pg_editor.clone()),
                            ),
                    )
                    .child(
                        Tactile::primary("ks-pg-send", t.brand_bg, t.brand_fg, t.dark)
                            .h(px(30.))
                            .px(px(12.))
                            .radius(6.)
                            .gap(px(5.))
                            .on_press(cx, |v, win, cx| {
                                v.submit_playground_custom(win, cx);
                            })
                            .child(p_icon(ProIcon::ArrowUp, 13., t.brand_fg))
                            .child(
                                div()
                                    .text_size(px(11.5))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .child(tr(zh, "发送流式请求", "Stream")),
                            ),
                    ),
            )
    }

    fn render_secondary_page(
        &self,
        zh: bool,
        t: ZeronTheme,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        match self.page {
            NavPage::ApiTokens => {
                let add_btn = Tactile::primary("ks-add-tok", t.brand_bg, t.brand_fg, t.dark)
                    .h(px(29.))
                    .px(px(11.))
                    .radius(6.)
                    .gap(px(5.))
                    .on_press(cx, |v, _, cx| {
                        let zh = v.effective_zh(cx);
                        v.token_count += 1;
                        let n = v.token_count;
                        v.api_keys.insert(
                            0,
                            ApiKeyRow {
                                name: format!("service-key-{n}").into(),
                                prefix: format!("gw-live-kstack-{n:02x}a8...").into(),
                                scope: "/v1/chat/completions",
                                tokens: "0 tok (new)",
                            },
                        );
                        v.toast = Some(ToastNotice::show(
                            tr(
                                zh,
                                "✓ 已签发新网关 API 令牌并开启词元计量",
                                "✓ Issued new gateway API key with token accounting",
                            ),
                            false,
                            cx,
                        ));
                        cx.notify();
                    })
                    .child(p_icon(ProIcon::Plus, 12., t.brand_fg))
                    .child(
                        div()
                            .text_size(px(11.5))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child(tr(zh, "创建令牌", "Create Key")),
                    )
                    .into_any_element();

                div()
                    .flex()
                    .flex_col()
                    .gap(px(11.))
                    .child(Self::page_header(
                        None,
                        tr(zh, "API 令牌", "API Keys"),
                        tr(
                            zh,
                            "签发 gw-... 访问密钥并按令牌统计输入与输出词元",
                            "Issue gw-... keys with prompt/completion token accounting",
                        ),
                        Some(add_btn),
                        t,
                    ))
                    .child(
                        div()
                            .rounded(px(8.))
                            .bg(t.card_bg)
                            .border_1()
                            .border_color(t.border)
                            .overflow_hidden()
                            .children(self.api_keys.iter().enumerate().map(|(idx, row)| {
                                let pfx = row.prefix.clone();
                                div()
                                    .px(px(12.))
                                    .py(px(8.5))
                                    .when(idx > 0, |d| d.border_t_1().border_color(t.border))
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .gap(px(8.))
                                    .text_size(px(11.5))
                                    .child(
                                        div()
                                            .w(px(150.))
                                            .font_weight(FontWeight::SEMIBOLD)
                                            .text_color(t.ink)
                                            .child(row.name.clone()),
                                    )
                                    .child(
                                        div()
                                            .flex_1()
                                            .font_family("Fira Code")
                                            .text_color(t.muted)
                                            .child(row.prefix.clone()),
                                    )
                                    .child(div().w(px(140.)).text_color(t.muted).child(row.scope))
                                    .child(
                                        div()
                                            .w(px(90.))
                                            .font_family("Fira Code")
                                            .text_color(t.ink)
                                            .child(row.tokens),
                                    )
                                    .child(
                                        Tactile::ghost(
                                            ("ks-copy-tok", idx),
                                            t.hover_bg,
                                            transparent_black(),
                                            t.dark,
                                        )
                                        .size(px(26.))
                                        .radius(5.)
                                        .justify_center()
                                        .tip(tr(zh, "复制密钥前缀", "Copy key prefix"))
                                        .on_press(cx, move |v, _, cx| {
                                            let zh = v.effective_zh(cx);
                                            v.toast = Some(ToastNotice::show(
                                                format!(
                                                    "✓ {} {}",
                                                    tr(zh, "已复制令牌", "Copied key"),
                                                    pfx
                                                ),
                                                false,
                                                cx,
                                            ));
                                            cx.notify();
                                        })
                                        .child(p_icon(ProIcon::Copy, 13., t.muted)),
                                    )
                            })),
                    )
            }
            NavPage::Models => div()
                .flex()
                .flex_col()
                .gap(px(11.))
                .child(Self::page_header(
                    None,
                    tr(zh, "模型目录", "Verified Model Catalog"),
                    tr(
                        zh,
                        "392 个模型 · 1,235 份真机验证启动规格，点击一键带入创建部署",
                        "392 models · 1,235 hardware-verified launch specs; click to prefill deployment",
                    ),
                    None,
                    t,
                ))
                .child(
                    div()
                        .flex()
                        .flex_col()
                        .gap(px(7.))
                        .children(MODELS.iter().enumerate().map(|(idx, m)| {
                            Tactile::outlined_card(
                                ("ks-cat-model", idx),
                                t.card_bg,
                                t.hover_bg,
                                t.border,
                                t.brand_bg,
                                t.dark,
                            )
                            .w_full()
                            .p(px(11.))
                            .radius(8.)
                            .justify_between()
                            .on_press(cx, move |v, _, cx| {
                                v.model_idx = idx;
                                v.page = NavPage::Deploy;
                                cx.notify();
                            })
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(10.))
                                    .child(box_icon(16., t.cyan))
                                    .child(
                                        div()
                                            .flex()
                                            .flex_col()
                                            .gap(px(2.))
                                            .child(
                                                div()
                                                    .font_family("Fira Code")
                                                    .text_size(px(12.))
                                                    .font_weight(FontWeight::SEMIBOLD)
                                                    .text_color(t.ink)
                                                    .child(m.id),
                                            )
                                            .child(
                                                div()
                                                    .font_family("Fira Code")
                                                    .text_size(px(10.5))
                                                    .text_color(t.muted)
                                                    .child(m.image),
                                            ),
                                    ),
                            )
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(10.))
                                    .child(
                                        div()
                                            .font_family("Fira Code")
                                            .text_size(px(11.))
                                            .text_color(t.muted)
                                            .child(format!("{:.1} GiB", m.weight_gib)),
                                    )
                                    .child(
                                        div()
                                            .px(px(8.))
                                            .py(px(3.))
                                            .rounded(px(5.))
                                            .bg(t.brand_bg)
                                            .text_size(px(11.))
                                            .font_weight(FontWeight::MEDIUM)
                                            .text_color(t.brand_fg)
                                            .child(tr(zh, "一键部署 →", "Deploy →")),
                                    ),
                            )
                        })),
                ),
            _ => {
                let (title, desc) = match self.page {
                    NavPage::Scheduling => (
                        tr(zh, "调度拓扑", "Scheduling & Placement"),
                        tr(
                            zh,
                            "NUMA / NVLink / HCCS 亲和性域与 dGPU 分片实时水位",
                            "NUMA / NVLink / HCCS affinity domains and live dGPU partition watermarks",
                        ),
                    ),
                    NavPage::Clouds => (
                        tr(zh, "外部平台", "External Cloud Providers"),
                        tr(
                            zh,
                            "纳管 Kubernetes 集群、私有云与多区域异构算力池",
                            "Connected Kubernetes clusters, private clouds, and multi-region GPU pools",
                        ),
                    ),
                    NavPage::Gpus => (
                        tr(zh, "GPU 设备", "Heterogeneous Accelerators"),
                        tr(
                            zh,
                            "单卡显存构成、ECC 健康检查与进程级算力利用率",
                            "Per-card VRAM composition, ECC health checks, and SM/AICore utilization",
                        ),
                    ),
                    _ => (
                        tr(zh, "计算节点", "Compute Nodes"),
                        tr(
                            zh,
                            "在线推理节点硬件拓扑，点击节点直接指定部署目标",
                            "Online inference nodes & fabric health; click any node to target deployment",
                        ),
                    ),
                };

                div()
                    .flex()
                    .flex_col()
                    .gap(px(11.))
                    .child(Self::page_header(None, title, desc, None, t))
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap(px(7.))
                            .children(CHIPS.iter().enumerate().map(|(idx, c)| {
                                let load = [0.76_f32, 0.58, 0.44, 0.62][idx];
                                Tactile::outlined_card(
                                    ("ks-node-row", idx),
                                    t.card_bg,
                                    t.hover_bg,
                                    t.border,
                                    t.brand_bg,
                                    t.dark,
                                )
                                .w_full()
                                .p(px(11.))
                                .radius(8.)
                                .justify_between()
                                .gap(px(12.))
                                .on_press(cx, move |v, _, cx| {
                                    v.chip_idx = idx;
                                    v.topo_idx = 1;
                                    v.page = NavPage::Deploy;
                                    cx.notify();
                                })
                                .child(
                                    div()
                                        .w(px(150.))
                                        .flex()
                                        .items_center()
                                        .gap(px(8.))
                                        .child(server_icon(14.5, t.ink))
                                        .child(
                                            div()
                                                .font_family("Fira Code")
                                                .text_size(px(11.5))
                                                .font_weight(FontWeight::SEMIBOLD)
                                                .text_color(t.ink)
                                                .child(c.node_name),
                                        ),
                                )
                                .child(
                                    div()
                                        .flex_1()
                                        .text_size(px(11.5))
                                        .text_color(t.muted)
                                        .child(format!("8× {}", tr(zh, c.zh_name, c.en_name))),
                                )
                                .child(div().w(px(130.)).child(pro_spring_bar(
                                    ("ks-node-bar", idx),
                                    load,
                                    6.,
                                    999.,
                                    t.tray_bg,
                                    t.emerald,
                                )))
                                .child(
                                    div()
                                        .text_size(px(11.))
                                        .font_weight(FontWeight::MEDIUM)
                                        .text_color(t.emerald)
                                        .child(tr(zh, "● 在线 · 调度 →", "● Online · Target →")),
                                )
                            })),
                    )
            }
        }
    }

    /// Spring-sliding Right `AI 运维助手` Drawer (`pro_spring_f32` width `0px <-> 268px`)
    /// with clickable diagnostic chips & 60fps `StreamClock` streaming answers.
    fn render_assistant_drawer(
        &self,
        zh: bool,
        t: ZeronTheme,
        w: &mut Window,
        cx: &mut Context<Self>,
    ) -> AnyElement {
        let target_w = if self.assistant_open { 268.0 } else { 0.0 };
        let drawer_w = pro_spring_f32("ks-ai-drawer-width", target_w, 0.28, w, cx);
        if drawer_w <= 0.5 {
            return div().into_any_element();
        }
        let fade = (drawer_w / 200.0).clamp(0.0, 1.0);
        let model = &MODELS[self.model_idx];
        let chip = &CHIPS[self.chip_idx];

        let diag_chips = [
            tr(
                zh,
                "估算 DeepSeek-R1 70B 显存",
                "Estimate DeepSeek-R1 70B VRAM",
            ),
            tr(zh, "排查 Ascend 910C 亲和性", "Check Ascend 910C Affinity"),
            tr(zh, "规划 H800 dGPU 双模型混部", "Plan H800 dGPU Co-serving"),
        ];

        let mut prompt_list = div().flex().flex_col().gap(px(5.));
        for (idx, lbl) in diag_chips.iter().enumerate() {
            prompt_list = prompt_list.child(
                Tactile::outlined_card(
                    ("ks-ai-chip", idx),
                    t.tray_bg,
                    t.hover_bg,
                    t.border,
                    t.brand_bg,
                    t.dark,
                )
                .w_full()
                .px(px(9.))
                .py(px(5.5))
                .radius(6.)
                .elevated(false)
                .gap(px(6.))
                .on_press(cx, move |v, _, cx| {
                    v.push_assistant_preset(idx, cx);
                })
                .child(p_icon(ProIcon::Sparkles, 12., t.cyan))
                .child(
                    div()
                        .flex_1()
                        .min_w_0()
                        .truncate()
                        .text_size(px(11.))
                        .text_color(t.ink)
                        .child(*lbl),
                ),
            );
        }

        let mut thread_body = div().flex().flex_col().gap(px(8.));
        if self.ai_turns.is_empty() {
            thread_body = thread_body.child(
                div()
                    .p(px(9.))
                    .rounded(px(7.))
                    .bg(t.tray_bg)
                    .border_1()
                    .border_color(t.border)
                    .flex()
                    .flex_col()
                    .gap(px(4.))
                    .child(
                        div()
                            .text_size(px(11.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(t.ink)
                            .child(tr(zh, "当前页智能巡检", "Current Page Insight")),
                    )
                    .child(
                        div()
                            .text_size(px(10.5))
                            .line_height(px(16.))
                            .text_color(t.muted)
                            .child(format!(
                                "{} {} ({})",
                                chip.node_name,
                                tr(zh, "已就绪 · 当前选择", "ready · draft"),
                                model.short
                            )),
                    ),
            );
        } else {
            for (idx, turn) in self.ai_turns.iter().enumerate() {
                let full = tr(zh, turn.reply_zh.as_ref(), turn.reply_en.as_ref());
                let (thinking, visible, streaming) = turn.stream.sample(full, w, cx);
                thread_body = thread_body.child(
                    div()
                        .flex()
                        .flex_col()
                        .gap(px(5.))
                        .child(
                            div()
                                .ml_auto()
                                .px(px(8.))
                                .py(px(4.))
                                .rounded(px(7.))
                                .bg(t.brand_bg)
                                .text_size(px(10.5))
                                .text_color(t.brand_fg)
                                .child(turn.prompt.clone()),
                        )
                        .child(
                            div()
                                .font_family("Fira Code")
                                .text_size(px(9.5))
                                .text_color(t.emerald)
                                .truncate()
                                .child(format!("✓ {}", turn.tool_step)),
                        )
                        .child(if thinking {
                            div()
                                .p(px(8.))
                                .rounded(px(6.))
                                .bg(t.tray_bg)
                                .flex()
                                .items_center()
                                .gap(px(6.))
                                .text_size(px(10.5))
                                .text_color(t.muted)
                                .child(live_spinner(("ks-ai-spin", idx), true, 12., t.cyan))
                                .child(tr(
                                    zh,
                                    "正在采集节点拓扑与显存...",
                                    "Sampling topology & VRAM...",
                                ))
                                .into_any_element()
                        } else {
                            div()
                                .p(px(8.5))
                                .rounded(px(6.))
                                .bg(t.tray_bg)
                                .border_1()
                                .border_color(t.border)
                                .text_size(px(11.))
                                .line_height(px(16.5))
                                .text_color(t.ink)
                                .child(if streaming {
                                    format!("{visible} ▍")
                                } else {
                                    visible.to_owned()
                                })
                                .into_any_element()
                        }),
                );
            }
        }

        div()
            .w(px(drawer_w))
            .flex_none()
            .h_full()
            .overflow_hidden()
            .border_l_1()
            .border_color(t.shell_border)
            .bg(t.floating_bg)
            .child(
                div()
                    .w(px(268.))
                    .flex_none()
                    .h_full()
                    .opacity(fade)
                    .flex()
                    .flex_col()
                    // Drawer header
                    .child(
                        div()
                            .h(px(40.))
                            .px(px(12.))
                            .border_b_1()
                            .border_color(t.border)
                            .flex()
                            .items_center()
                            .justify_between()
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(6.))
                                    .child(p_icon(ProIcon::Sparkles, 13.5, t.ink))
                                    .child(
                                        div()
                                            .text_size(px(12.))
                                            .font_weight(FontWeight::BOLD)
                                            .text_color(t.ink)
                                            .child(tr(zh, "AI 运维助手", "AI Ops Assistant")),
                                    ),
                            )
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(4.))
                                    .when(!self.ai_turns.is_empty(), |d| {
                                        d.child(
                                            Tactile::ghost(
                                                "ks-ai-clear",
                                                t.hover_bg,
                                                transparent_black(),
                                                t.dark,
                                            )
                                            .size(px(24.))
                                            .radius(5.)
                                            .justify_center()
                                            .tip(tr(zh, "清空会话", "Reset thread"))
                                            .on_press(cx, |v, _, cx| {
                                                v.ai_turns.clear();
                                                cx.notify();
                                            })
                                            .child(p_icon(ProIcon::Refresh, 12., t.muted)),
                                        )
                                    })
                                    .child(
                                        Tactile::ghost(
                                            "ks-ai-close",
                                            t.hover_bg,
                                            transparent_black(),
                                            t.dark,
                                        )
                                        .size(px(24.))
                                        .radius(5.)
                                        .justify_center()
                                        .on_press(cx, |v, _, cx| {
                                            v.assistant_open = false;
                                            cx.notify();
                                        })
                                        .child(p_icon(
                                            ProIcon::Close,
                                            12.5,
                                            t.muted,
                                        )),
                                    ),
                            ),
                    )
                    // Scrollable body
                    .child(
                        div()
                            .flex_1()
                            .min_h_0()
                            .id("ks-ai-scroll")
                            .overflow_y_scroll()
                            .p(px(11.))
                            .flex()
                            .flex_col()
                            .gap(px(9.))
                            .child(prompt_list)
                            .child(thread_body),
                    )
                    // Composer footer
                    .child(
                        div()
                            .p(px(9.))
                            .border_t_1()
                            .border_color(t.border)
                            .flex()
                            .items_center()
                            .gap(px(6.))
                            .child(
                                div()
                                    .id("ks-ai-input-box")
                                    .flex_1()
                                    .min_w_0()
                                    .h(px(28.))
                                    .px(px(8.))
                                    .rounded(px(6.))
                                    .bg(t.input_bg)
                                    .border_1()
                                    .border_color(t.border)
                                    .flex()
                                    .items_center()
                                    .cursor(CursorStyle::IBeam)
                                    .on_click(cx.listener(|v, _, win, cx| {
                                        v.ai_editor.update(cx, |e, cx| e.focus(win, cx));
                                    }))
                                    .child(
                                        div()
                                            .flex_1()
                                            .min_w_0()
                                            .h(px(18.))
                                            .text_color(t.ink)
                                            .child(self.ai_editor.clone()),
                                    ),
                            )
                            .child(
                                Tactile::primary("ks-ai-send", t.brand_bg, t.brand_fg, t.dark)
                                    .size(px(28.))
                                    .radius(6.)
                                    .justify_center()
                                    .on_press(cx, |v, win, cx| {
                                        v.submit_assistant_custom(win, cx);
                                    })
                                    .child(p_icon(ProIcon::ArrowUp, 13., t.brand_fg)),
                            ),
                    ),
            )
            .into_any_element()
    }
}

impl Render for KStackConsole {
    fn render(&mut self, w: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let zh = self.effective_zh(cx);
        let dark = is_dark(cx);
        let t = ZeronTheme::get(dark);

        let topbar = self.render_topbar(zh, t, cx).into_any_element();
        let sidebar = self.render_sidebar(zh, t, w, cx).into_any_element();
        let body: AnyElement = match self.page {
            NavPage::Deploy => self.render_deploy_page(zh, t, w, cx).into_any_element(),
            NavPage::Overview => self.render_overview_page(zh, t, cx).into_any_element(),
            NavPage::Monitor => self.render_monitor_page(zh, t, cx).into_any_element(),
            NavPage::Deployments => self.render_deployments_page(zh, t, cx).into_any_element(),
            NavPage::Playground => self.render_playground_page(zh, t, w, cx).into_any_element(),
            _ => self.render_secondary_page(zh, t, cx).into_any_element(),
        };
        let ai_drawer = self
            .render_assistant_drawer(zh, t, w, cx)
            .into_any_element();
        let toast = self.toast.clone();
        let toast_el = render_toast_notice(toast.as_ref(), dark, w, cx);

        div()
            .relative()
            .size_full()
            .rounded(px(10.))
            .border_1()
            .border_color(t.shell_border)
            .overflow_hidden()
            .flex()
            .flex_col()
            .bg(t.shell_bg)
            .child(topbar)
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .child(sidebar)
                    // Exact `.app-content` (`styles.css` line 212: white/dark rounded-12px panel inset 10px from right & bottom!)
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .min_h_0()
                            .mr(px(10.))
                            .mb(px(10.))
                            .rounded(px(12.))
                            .bg(t.floating_bg)
                            .border_1()
                            .border_color(t.shell_border)
                            .overflow_hidden()
                            .flex()
                            .child(
                                div().flex_1().min_w_0().min_h_0().flex().flex_col().child(
                                    pro_view_transition_fill(
                                        "ks-page-vtx",
                                        format!("{:?}", self.page),
                                        div()
                                            .flex_1()
                                            .min_w_0()
                                            .min_h_0()
                                            .id("ks-stage-scroll")
                                            .overflow_y_scroll()
                                            .px(px(18.))
                                            .py(px(14.))
                                            .child(body),
                                    ),
                                ),
                            )
                            .child(ai_drawer),
                    ),
            )
            .child(toast_el)
    }
}
