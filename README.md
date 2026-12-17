# KUI

**English** · [简体中文](README.zh-CN.md) · [MIT](LICENSE)

KUI is a cross-platform UI component kit written in pure [K](https://github.com/kense-labs/klang) on top of official [KGPUI](https://github.com/kense-labs/KGPUI). One component source drives native desktop GPUs (Metal, Vulkan, D3D12) and WebAssembly previews, ships 397 MIT-licensed components and installs either as a K package or as owned source files via CLI. Explore the [live gallery](https://kense-labs.github.io/kui/).

[Build and test](#build-and-test) · [First component](#first-component) · [Architecture](#architecture) · [Delivery and tooling](#delivery-and-tooling) · [Diagram atlas](docs/architecture/README.md)

## Build and test

Install the [K](https://github.com/kense-labs/klang) compiler (`>= 0.8.0`). [k.kcl](k.kcl) fetches official `kense-labs/KGPUI` (`^1.1.2`) automatically without vendoring engine code. Building the browser WebAssembly preview via [scripts/build-web.sh](scripts/build-web.sh) also requires a WASI sysroot (`clang` and `wasm-ld`).

```sh
git clone https://github.com/kense-labs/KUI.git
cd KUI
k audit
k test --locked tests/
k run --locked templates/app/main.k
```

`k audit` validates the locked dependency graph against official `kgpui ^1.1.2`. `k test --locked tests/` executes all 193 headless suites covering the engine bridge, foundation, primitives and all 397 components. `k run --locked templates/app/main.k` renders a starter frame and prints `KUI starter rendered ... draw ops cleanly.` Run [scripts/verify-all.sh](scripts/verify-all.sh) to execute the full release gate, including registry SHA-256 parity checks, copy-source CLI verification, WASM export and static site checks.

## First component

See [templates/app/main.k](templates/app/main.k) for the minimal runnable starter. It initializes KUI on official `KGPUI`, composes a primary button and a switch inside a themed container, runs one layout pass and emits a deterministic `DrawList`.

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

## Architecture

KUI separates the `KGPUI` engine bridge, design foundation, shared primitives and components into explicit layers so desktop windows and browser canvases render from the same source.

![KUI architecture and module boundaries](docs/architecture/architecture.svg)

[Architecture atlas and module flows](docs/architecture/README.md) · [Frame lifecycle](docs/architecture/frame.svg) · [Delivery workflow](docs/architecture/workflow.svg)

| Layer | Responsibility |
| --- | --- |
| [Engine bridge](registry/engine) | `kui_ui` canvas, geometry, spring motion, layout bridge, `DrawList`, SVG paths and WASM host exports |
| [Foundation](registry/foundation) | Semantic tokens, dark and light themes, typography scale, motion curves and `kui::init` |
| [Primitives](registry/primitives) | 30 reusable interaction, form, disclosure, flyout, menu, navigation, picker, icon and plot modules |
| [Components](registry/components) | 397 MIT-licensed components composed from foundation tokens and shared primitives |
| [Public interface](registry/kui.k) | Single package facade re-exporting `kgpui`, `kui_ui`, foundation, primitives and core controls |
| [Hosts and tooling](apps) | Native desktop [story](apps/story) gallery, browser [web](apps/web) WASM host, [tools](tools) and [website](website) |

Each frame begins with `ui.begin_frame`, renders components into `kgpui::Tree`, resolves flex bounds and hit-testing and finishes with `kui_ui::finish_frame` to emit a platform-neutral `DrawList`. Native desktop windows ([apps/story](apps/story)) and the browser WASM host ([apps/web](apps/web)) present those exact commands without DOM rewrites. See [DESIGN.md](DESIGN.md) and [docs/PRIMITIVES.md](docs/PRIMITIVES.md).

## Delivery and tooling

- **Library or owned source.** Depend on `kui` directly in `k.kcl`, or run `kui init && kui add button switch tabs` via [tools/cli](tools/cli) to copy verified component source files into your own repository.
- **Preview equals source.** [tools/registry-build](tools/registry-build) hashes every registry item (`SHA-256`) and verifies that native stories, WebAssembly previews and static site pages match the authoritative source in [registry/components](registry/components).
- **Agent-ready catalog.** [llms.txt](llms.txt), per-component specifications in [docs/items](docs/items) and the [skills/kui](skills/kui) guide let coding agents inspect component APIs and install components deterministically.

## Contributing

For component or engine changes, add or update headless cases under [tests](tests) and run `k test --locked tests/` plus [scripts/verify-all.sh](scripts/verify-all.sh). Keep [registry](registry) as the single source of truth; never hand-edit generated preview or site outputs.

## License

[MIT License](LICENSE) · Copyright © 2026 Kense Labs.
