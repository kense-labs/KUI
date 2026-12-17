# KUI architecture atlas

[KUI](../../README.md) · **English** · [简体中文](README.zh-CN.md) · [Design system](../../DESIGN.md) · [Primitives](../PRIMITIVES.md)

The overview sheet shows how the pure-K component registry sits on top of official `kense-labs/KGPUI` and connects to the hosts and tooling. Read each numbered workflow from left to right. Blue outlines mark outputs or verified artifacts, dashed boxes mark module boundaries.

| Sheet | Scope | Source | Vector |
| --- | --- | --- | --- |
| [00 · UI kit architecture](#a00) | Layered registry, engine bridge and tooling | [registry/kui.k](../../registry/kui.k) | [architecture.svg](architecture.svg) |
| [01 · Frame lifecycle](#a01) | Single-frame input, layout and DrawList pass | [registry/engine](../../registry/engine) | [frame.svg](frame.svg) |
| [02 · Delivery workflow](#a02) | Registry SHA-256 verification and copy-source CLI | [tools/registry-build](../../tools/registry-build) | [workflow.svg](workflow.svg) |

<a id="a00"></a>
## 00 · UI kit architecture

[registry/kui.k](../../registry/kui.k) · [registry/foundation](../../registry/foundation) · [registry/primitives](../../registry/primitives) · [registry/components](../../registry/components)

![KUI architecture and module boundaries](architecture.svg)

<a id="a01"></a>
## 01 · Frame lifecycle

[registry/engine](../../registry/engine) · [apps/story](../../apps/story) · [apps/web](../../apps/web)

![KUI single-frame render lifecycle](frame.svg)

<a id="a02"></a>
## 02 · Delivery workflow

[tools/cli](../../tools/cli) · [tools/registry-build](../../tools/registry-build) · [scripts/verify-all.sh](../../scripts/verify-all.sh)

![KUI delivery and preview verification workflow](workflow.svg)
