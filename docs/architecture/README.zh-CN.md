# KUI 架构图集

[KUI](../../README.zh-CN.md) · [English](README.md) · **简体中文** · [设计系统](../../DESIGN.md) · [原语清单](../PRIMITIVES.md)

总览图展示纯 K 组件注册表如何构建在官方 `kense-labs/KGPUI` 之上，并与桌面宿主、Web 宿主和工具链衔接。各编号流程均从左向右阅读，蓝色描边表示产出物或校验节点，虚线框表示模块边界。

| 图纸 | 范围 | 源码入口 | 矢量图 |
| --- | --- | --- | --- |
| [00 · 组件库整体架构](#a00) | 分层注册表、引擎桥接与工具链 | [registry/kui.k](../../registry/kui.k) | [architecture.zh-CN.svg](architecture.zh-CN.svg) |
| [01 · 单帧生命周期](#a01) | 单帧输入采集、布局与 DrawList 绘制 | [registry/engine](../../registry/engine) | [frame.zh-CN.svg](frame.zh-CN.svg) |
| [02 · 交付工作流](#a02) | 注册表 SHA-256 校验与源码拷贝 CLI | [tools/registry-build](../../tools/registry-build) | [workflow.zh-CN.svg](workflow.zh-CN.svg) |

<a id="a00"></a>
## 00 · 组件库整体架构

[registry/kui.k](../../registry/kui.k) · [registry/foundation](../../registry/foundation) · [registry/primitives](../../registry/primitives) · [registry/components](../../registry/components)

![KUI 整体架构与模块边界](architecture.zh-CN.svg)

<a id="a01"></a>
## 01 · 单帧生命周期

[registry/engine](../../registry/engine) · [apps/story](../../apps/story) · [apps/web](../../apps/web)

![KUI 单帧渲染生命周期](frame.zh-CN.svg)

<a id="a02"></a>
## 02 · 交付工作流

[tools/cli](../../tools/cli) · [tools/registry-build](../../tools/registry-build) · [scripts/verify-all.sh](../../scripts/verify-all.sh)

![KUI 交付与一致性验证工作流](workflow.zh-CN.svg)
