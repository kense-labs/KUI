# KUI

[English](README.md) · **简体中文** · [MIT](LICENSE)

KUI 是用纯 [K](https://github.com/kense-labs/klang) 编写、基于官方 [KGPUI](https://github.com/kense-labs/KGPUI) 的跨端界面组件库。同一份组件源码同时驱动桌面原生 GPU（Metal、Vulkan、D3D12）与浏览器 WebAssembly 预览，内置 397 个 MIT 开源组件，既可作为 K 依赖包引入，也支持通过 CLI 以源码拷贝方式接入，可在线浏览[交互画廊](https://kense-labs.github.io/kui/)。

[构建与测试](#构建与测试) · [第一个组件](#第一个组件) · [组件库架构](#组件库架构) · [分发与工具链](#分发与工具链) · [架构图集](docs/architecture/README.zh-CN.md)

## 构建与测试

构建需要 [K](https://github.com/kense-labs/klang) 编译器（`>= 0.8.0`）。[k.kcl](k.kcl) 会自动拉取官方 `kense-labs/KGPUI`（`^1.1.2`），无需在仓库内打包引擎源码。若需通过 [scripts/build-web.sh](scripts/build-web.sh) 编译浏览器 WebAssembly 预览，还需准备 WASI sysroot（`clang` 与 `wasm-ld`）。

```sh
git clone https://github.com/kense-labs/KUI.git
cd KUI
k audit
k test --locked tests/
k run --locked templates/app/main.k
```

`k audit` 会根据 `k.lock` 校验 `kgpui ^1.1.2` 依赖图。`k test --locked tests/` 运行全部 193 套无头测试，覆盖引擎桥接层、基础层、原语层与全部 397 个组件。`k run --locked templates/app/main.k` 会渲染一帧最小示例并输出 `KUI starter rendered ... draw ops cleanly.`。运行 [scripts/verify-all.sh](scripts/verify-all.sh) 可执行完整发布门禁，包括注册表 SHA-256 校验、CLI 源码拷贝验证、WASM 导出与静态站点检查。

## 第一个组件

最小可运行示例位于 [templates/app/main.k](templates/app/main.k)。它在官方 `KGPUI` 上初始化 KUI，在带主题背景的容器中组合一个主按钮与开关，完成一次布局计算并输出确定性的 `DrawList`。

```k
import std;
import os;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.button.button;
import kui.components.switch;

fn main() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    var sw = kui_switch::new("alerts", "Release alerts", true);
    ui.begin_frame(640.0, 360.0, 1.0);
    let btn, _ = kui::button("launch").primary().label("Launch KUI").render(ui);
    let sw_el, _ = sw.render(ui);
    let root = kui_ui::div(ui)
        .size_full().p(24.0).flex_col().gap(16.0)
        .bg(kui::theme_global().tokens.colors.background)
        .child(kui_ui::text_el(ui, "KUI Starter").text_size(20.0).font_semibold()
            .text_color(kui::theme_global().tokens.colors.foreground))
        .child(btn)
        .child(sw_el);
    kui_ui::finish_frame(ui, dl, root.idx);
    write_stdout(str("KUI starter rendered ", dl.ops.len, " draw ops cleanly.\n"));
}
```

```sh
k run --locked templates/app/main.k
```

## 组件库架构

KUI 将 `KGPUI` 引擎桥接、设计基础层、共享原语与组件清晰分层，确保桌面原生窗口与浏览器画布渲染自同一份组件源码。

![KUI 整体架构与模块边界](docs/architecture/architecture.zh-CN.svg)

[架构图集与核心流程](docs/architecture/README.zh-CN.md) · [单帧生命周期](docs/architecture/frame.zh-CN.svg) · [交付工作流](docs/architecture/workflow.zh-CN.svg)

| 架构分层 | 职责 |
| --- | --- |
| [引擎桥接层](registry/engine) | `kui_ui` 画布、几何、弹簧动效、布局桥接、`DrawList`、SVG 矢量路径与 WASM 宿主导出 |
| [设计基础层](registry/foundation) | 语义色彩变量、深浅主题、字号阶梯、动效曲线与 `kui::init` |
| [共享原语层](registry/primitives) | 30 个可复用交互、表单、展开、浮层、菜单、导航、选择器、图标与图表原语模块 |
| [组件库](registry/components) | 397 个基于基础层与共享原语构建的 MIT 开源组件 |
| [公开入口](registry/kui.k) | 统一包入口，重导出 `kgpui`、`kui_ui`、基础层、原语层与核心控件 |
| [宿主与工具链](apps) | 桌面原生 [story](apps/story) 画廊、浏览器 [web](apps/web) WASM 宿主、[tools](tools) 与 [website](website) |

每一帧从 `ui.begin_frame` 开始，将组件树写入 `kgpui::Tree`，完成弹性布局计算与命中测试后，由 `kui_ui::finish_frame` 生成平台无关的 `DrawList`。桌面原生窗口（[apps/story](apps/story)）与浏览器 WASM 宿主（[apps/web](apps/web)）直接呈现同一份绘制指令，无需另写一套 DOM 组件。详见 [DESIGN.md](DESIGN.md) 与 [docs/PRIMITIVES.md](docs/PRIMITIVES.md)。

## 分发与工具链

- **依赖包或源码拷贝**　可在 `k.kcl` 中直接依赖 `kui`，也可通过 [tools/cli](tools/cli) 执行 `kui init && kui add button switch tabs`，将经过校验的组件源码拷贝到自己的项目中自由维护。
- **预览即源码**　[tools/registry-build](tools/registry-build) 为每个注册表组件计算 `SHA-256` 校验和，确保桌面故事画廊、浏览器 WASM 预览与静态文档站均严格对应 [registry/components](registry/components) 中的唯一权威源码。
- **面向智能体的目录**　[llms.txt](llms.txt)、[docs/items](docs/items) 中的逐组件规格文档以及 [skills/kui](skills/kui) 指南，方便编程智能体直接检索组件 API 并按规范安装组件。

## 参与开发

修改组件或引擎桥接代码时，请在 [tests](tests) 中补充无头测试用例，并运行 `k test --locked tests/` 与 [scripts/verify-all.sh](scripts/verify-all.sh)。请始终以 [registry](registry) 为唯一源码来源，不要手工修改生成的预览或站点产物。

## 许可证

[MIT 许可证](LICENSE) · Copyright © 2026 Kense Labs.
