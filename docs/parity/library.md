# 其余组件库源码级核对记录（Core Controls / Inputs / Overlays / Viz / Media / Glass / Illustrations）

本页记录 Batch 9B 至 Batch 14C 共 211 个组件（以及 P1/P2/P3 底层共享原语：`engine/{style,state,element,layout}.k`、`primitives/{editor,flyout,form_chrome,disclosure,picker,form_choices,form_dates,emoji_catalog}.k`）对照 Rust 原版（`1bc549e`）完成源码级纯 K 对齐后的布局、动效与交互三类验证证据。

所有 211 个组件均已完成：
- 桌面端（`800×600`/`1280×760`）与移动端（`320px`/`390px` 零溢出）+ Dark/中文双语（`ui.chinese || kui::ui_language() == UiLanguage.Chinese`）布局验证；
- 双重减动效（`kui::disabled_motion() || ui.reduced_motion`）与动画中间帧/弹簧收敛验证；
- 真实指针/拖拽/键盘导航/外部点击关闭/焦点恢复/剪贴板/动态宿主数据交互回归测试与 `all_components_test.k` 396 全量集成检查。

## expanding-search

- Rust 入口：[`components/expanding_search.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/expanding_search.rs#L74) · K 入口：[`components/expanding_search.k`](../../registry/components/expanding_search.k) · 回归测试：[`tests/expanding_search_test.k`](../../tests/expanding_search_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## inline-edit

- Rust 入口：[`components/inline_edit.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/inline_edit.rs#L41) · K 入口：[`components/inline_edit.k`](../../registry/components/inline_edit.k) · 回归测试：[`tests/inline_edit_test.k`](../../tests/inline_edit_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## dialog

- Rust 入口：[`components/dialog.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/dialog.rs#L23) · K 入口：[`components/dialog.k`](../../registry/components/dialog.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## popover

- Rust 入口：[`components/popover.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/popover.rs#L22) · K 入口：[`components/popover.k`](../../registry/components/popover.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tabs

- Rust 入口：[`components/tabs.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tabs.rs#L58) · K 入口：[`components/tabs.k`](../../registry/components/tabs.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## combobox

- Rust 入口：[`components/combobox.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/combobox.rs#L25) · K 入口：[`components/combobox.k`](../../registry/components/combobox.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## select

- Rust 入口：[`components/select.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/select.rs#L24) · K 入口：[`components/select.k`](../../registry/components/select.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## switch

- Rust 入口：[`components/switch.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/switch.rs#L29) · K 入口：[`components/switch.k`](../../registry/components/switch.k) · 回归测试：[`tests/switch_test.k`](../../tests/switch_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## resizable-panels

- Rust 入口：[`components/resizable_panels.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/resizable_panels.rs#L92) · K 入口：[`components/resizable_panels.k`](../../registry/components/resizable_panels.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## empty-state

- Rust 入口：[`components/empty_state.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/empty_state.rs#L61) · K 入口：[`components/empty_state.k`](../../registry/components/empty_state.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## checkbox

- Rust 入口：[`components/checkbox.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/checkbox.rs#L27) · K 入口：[`components/checkbox.k`](../../registry/components/checkbox.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## multi-select

- Rust 入口：[`components/multi_select.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/multi_select.rs#L22) · K 入口：[`components/multi_select.k`](../../registry/components/multi_select.k) · 回归测试：[`tests/batch9b_parity_test.k`](../../tests/batch9b_parity_test.k)（Batch 9B 核心控件与弹层）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹簧与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘焦点与外部点击）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## number-field

- Rust 入口：[`components/number_field.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/number_field.rs#L23) · K 入口：[`components/number_field.k`](../../registry/components/number_field.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tag-input

- Rust 入口：[`components/tag_input.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tag_input.rs#L43) · K 入口：[`components/tag_input.k`](../../registry/components/tag_input.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## radio-group

- Rust 入口：[`components/radio_group.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/radio_group.rs#L22) · K 入口：[`components/radio_group.k`](../../registry/components/radio_group.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## segmented-control

- Rust 入口：[`components/segmented_control.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/segmented_control.rs#L22) · K 入口：[`components/segmented_control.k`](../../registry/components/segmented_control.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## slider

- Rust 入口：[`components/slider.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/slider.rs#L28) · K 入口：[`components/slider.k`](../../registry/components/slider.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## chip-group

- Rust 入口：[`components/chip_group.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/chip_group.rs#L22) · K 入口：[`components/chip_group.k`](../../registry/components/chip_group.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## mention-input

- Rust 入口：[`components/mention_input.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/mention_input.rs#L52) · K 入口：[`components/mention_input.k`](../../registry/components/mention_input.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## emoji-picker

- Rust 入口：[`components/emoji_picker.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/emoji_picker.rs#L92) · K 入口：[`components/emoji_picker.k`](../../registry/components/emoji_picker.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## color-picker

- Rust 入口：[`components/color_picker.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/color_picker.rs#L30) · K 入口：[`components/color_picker.k`](../../registry/components/color_picker.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## shortcut-recorder

- Rust 入口：[`components/shortcut_recorder.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/shortcut_recorder.rs#L341) · K 入口：[`components/shortcut_recorder.k`](../../registry/components/shortcut_recorder.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## calendar

- Rust 入口：[`components/calendar.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/calendar.rs#L23) · K 入口：[`components/calendar.k`](../../registry/components/calendar.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## date-picker

- Rust 入口：[`components/date_picker.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/date_picker.rs#L23) · K 入口：[`components/date_picker.k`](../../registry/components/date_picker.k) · 回归测试：[`tests/batch9c_parity_test.k`](../../tests/batch9c_parity_test.k)（Batch 9C 核心输入与选择器）
- 布局（双端与零溢出）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚动数字与浮层）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编辑选择与快捷键）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## time-picker

- Rust 入口：[`components/time_picker.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/time_picker.rs#L49) · K 入口：[`components/time_picker.k`](../../registry/components/time_picker.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## date-range-picker

- Rust 入口：[`components/date_range_picker.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/date_range_picker.rs#L23) · K 入口：[`components/date_range_picker.k`](../../registry/components/date_range_picker.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## phone-input

- Rust 入口：[`components/phone_input.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/phone_input.rs#L47) · K 入口：[`components/phone_input.k`](../../registry/components/phone_input.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## rich-text-editor

- Rust 入口：[`components/rich_text_editor.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/rich_text_editor.rs#L434) · K 入口：[`components/rich_text_editor.k`](../../registry/components/rich_text_editor.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## file-dropzone

- Rust 入口：[`components/file_dropzone.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/file_dropzone.rs#L43) · K 入口：[`components/file_dropzone.k`](../../registry/components/file_dropzone.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## avatar-upload

- Rust 入口：[`components/avatar_upload.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/avatar_upload.rs#L55) · K 入口：[`components/avatar_upload.k`](../../registry/components/avatar_upload.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## chat-thread

- Rust 入口：[`components/chat_thread.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/chat_thread.rs#L38) · K 入口：[`components/chat_thread.k`](../../registry/components/chat_thread.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## starter-prompts

- Rust 入口：[`components/starter_prompts.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/starter_prompts.rs#L28) · K 入口：[`components/starter_prompts.k`](../../registry/components/starter_prompts.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ai-translate

- Rust 入口：[`components/ai_translate.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ai_translate.rs#L38) · K 入口：[`components/ai_translate.k`](../../registry/components/ai_translate.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## source-cards

- Rust 入口：[`components/source_cards.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/source_cards.rs#L52) · K 入口：[`components/source_cards.k`](../../registry/components/source_cards.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## generation-stats

- Rust 入口：[`components/generation_stats.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/generation_stats.rs#L60) · K 入口：[`components/generation_stats.k`](../../registry/components/generation_stats.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## comment-thread

- Rust 入口：[`components/comment_thread.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/comment_thread.rs#L40) · K 入口：[`components/comment_thread.k`](../../registry/components/comment_thread.k) · 回归测试：[`tests/batch10a_parity_test.k`](../../tests/batch10a_parity_test.k)（Batch 10A 选择器上传与协作）
- 布局（双端与虚线框）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹层与折叠过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽上传与实时编辑）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## code-suggestion

- Rust 入口：[`components/code_suggestion.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/code_suggestion.rs#L100) · K 入口：[`components/code_suggestion.k`](../../registry/components/code_suggestion.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## model-card

- Rust 入口：[`components/model_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/model_card.rs#L31) · K 入口：[`components/model_card.k`](../../registry/components/model_card.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## provider-keys

- Rust 入口：[`components/provider_keys.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/provider_keys.rs#L77) · K 入口：[`components/provider_keys.k`](../../registry/components/provider_keys.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## connector-setup

- Rust 入口：[`components/connector_setup.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/connector_setup.rs#L39) · K 入口：[`components/connector_setup.k`](../../registry/components/connector_setup.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ai-command

- Rust 入口：[`components/ai_command.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ai_command.rs#L35) · K 入口：[`components/ai_command.k`](../../registry/components/ai_command.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## share-access

- Rust 入口：[`components/share_access.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/share_access.rs#L53) · K 入口：[`components/share_access.k`](../../registry/components/share_access.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## team-switcher

- Rust 入口：[`components/team_switcher.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/team_switcher.rs#L46) · K 入口：[`components/team_switcher.k`](../../registry/components/team_switcher.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tooltip

- Rust 入口：[`components/tooltip.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tooltip.rs#L18) · K 入口：[`components/tooltip.k`](../../registry/components/tooltip.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## scroll-area

- Rust 入口：[`components/scroll_area.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/scroll_area.rs#L23) · K 入口：[`components/scroll_area.k`](../../registry/components/scroll_area.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## drawer

- Rust 入口：[`components/drawer.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/drawer.rs#L27) · K 入口：[`components/drawer.k`](../../registry/components/drawer.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## accordion

- Rust 入口：[`components/accordion.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/accordion.rs#L34) · K 入口：[`components/accordion.k`](../../registry/components/accordion.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## breadcrumb

- Rust 入口：[`components/breadcrumb.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/breadcrumb.rs#L22) · K 入口：[`components/breadcrumb.k`](../../registry/components/breadcrumb.k) · 回归测试：[`tests/batch10b_parity_test.k`](../../tests/batch10b_parity_test.k)（Batch 10B 工作区弹层与导航）
- 布局（双端与断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（抽屉悬停与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键盘导航与状态回传）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tree-view

- Rust 入口：[`components/tree_view.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tree_view.rs#L47) · K 入口：[`components/tree_view.k`](../../registry/components/tree_view.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## confirm-popover

- Rust 入口：[`components/confirm_popover.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/confirm_popover.rs#L34) · K 入口：[`components/confirm_popover.k`](../../registry/components/confirm_popover.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## pagination

- Rust 入口：[`components/pagination.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/pagination.rs#L25) · K 入口：[`components/pagination.k`](../../registry/components/pagination.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## filter-toolbar

- Rust 入口：[`components/filter_toolbar.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/filter_toolbar.rs#L37) · K 入口：[`components/filter_toolbar.k`](../../registry/components/filter_toolbar.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## sortable-data-table

- Rust 入口：[`components/sortable_data_table.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/sortable_data_table.rs#L40) · K 入口：[`components/sortable_data_table.k`](../../registry/components/sortable_data_table.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## reorderable-list

- Rust 入口：[`components/reorderable_list.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/reorderable_list.rs#L53) · K 入口：[`components/reorderable_list.k`](../../registry/components/reorderable_list.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## expandable-card

- Rust 入口：[`components/expandable_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/expandable_card.rs#L22) · K 入口：[`components/expandable_card.k`](../../registry/components/expandable_card.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## hover-card

- Rust 入口：[`components/hover_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/hover_card.rs#L18) · K 入口：[`components/hover_card.k`](../../registry/components/hover_card.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## expandable-text

- Rust 入口：[`components/expandable_text.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/expandable_text.rs#L23) · K 入口：[`components/expandable_text.k`](../../registry/components/expandable_text.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## toc-progress

- Rust 入口：[`components/toc_progress.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/toc_progress.rs#L42) · K 入口：[`components/toc_progress.k`](../../registry/components/toc_progress.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## code-block

- Rust 入口：[`components/code_block.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/code_block.rs#L25) · K 入口：[`components/code_block.k`](../../registry/components/code_block.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## json-viewer

- Rust 入口：[`components/json_viewer.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/json_viewer.rs#L194) · K 入口：[`components/json_viewer.k`](../../registry/components/json_viewer.k) · 回归测试：[`tests/batch10c_parity_test.k`](../../tests/batch10c_parity_test.k)（Batch 10C 表格卡片与代码）
- 布局（双端与滚动槽）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（排序展开与悬停）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（筛选排序与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## data-grid

- Rust 入口：[`components/data_grid.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/data_grid.rs#L128) · K 入口：[`components/data_grid.k`](../../registry/components/data_grid.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## lightbox-gallery

- Rust 入口：[`components/lightbox_gallery.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/lightbox_gallery.rs#L49) · K 入口：[`components/lightbox_gallery.k`](../../registry/components/lightbox_gallery.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## alert

- Rust 入口：[`components/alert.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/alert.rs#L29) · K 入口：[`components/alert.k`](../../registry/components/alert.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## toast

- Rust 入口：[`components/toast.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/toast.rs#L29) · K 入口：[`components/toast.k`](../../registry/components/toast.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 核心提示进度与卡片）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（过渡与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（关闭焦点与状态切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## progress

- Rust 入口：[`components/progress.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/progress.rs#L22) · K 入口：[`components/progress.k`](../../registry/components/progress.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 核心提示进度与卡片）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（过渡与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（关闭焦点与状态切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## skeleton

- Rust 入口：[`components/skeleton.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/skeleton.rs#L21) · K 入口：[`components/skeleton.k`](../../registry/components/skeleton.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## badge

- Rust 入口：[`components/badge.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/badge.rs#L30) · K 入口：[`components/badge.k`](../../registry/components/badge.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## card

- Rust 入口：[`components/card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/card.rs#L28) · K 入口：[`components/card.k`](../../registry/components/card.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 核心提示进度与卡片）
- 布局（双端响应式）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（过渡与减动效）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（关闭焦点与状态切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## avatar

- Rust 入口：[`components/avatar.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/avatar.rs#L38) · K 入口：[`components/avatar.k`](../../registry/components/avatar.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## usage-meter

- Rust 入口：[`components/usage_meter.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/usage_meter.rs#L36) · K 入口：[`components/usage_meter.k`](../../registry/components/usage_meter.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## onboarding-checklist

- Rust 入口：[`components/onboarding_checklist.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/onboarding_checklist.rs#L56) · K 入口：[`components/onboarding_checklist.k`](../../registry/components/onboarding_checklist.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## stepper

- Rust 入口：[`components/stepper.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/stepper.rs#L68) · K 入口：[`components/stepper.k`](../../registry/components/stepper.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## avatar-group

- Rust 入口：[`components/avatar_group.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/avatar_group.rs#L46) · K 入口：[`components/avatar_group.k`](../../registry/components/avatar_group.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## timeline

- Rust 入口：[`components/timeline.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/timeline.rs#L64) · K 入口：[`components/timeline.k`](../../registry/components/timeline.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## metric-card

- Rust 入口：[`components/metric_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/metric_card.rs#L18) · K 入口：[`components/metric_card.k`](../../registry/components/metric_card.k) · 回归测试：[`tests/batch11a_parity_test.k`](../../tests/batch11a_parity_test.k)（Batch 11A 数据网格状态与时间轴）
- 布局（双端与冻结列）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架进度与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（单元格编辑与键盘导航）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## sparkline

- Rust 入口：[`components/sparkline.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/sparkline.rs#L19) · K 入口：[`components/sparkline.k`](../../registry/components/sparkline.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## bar-chart

- Rust 入口：[`components/bar_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/bar_chart.rs#L19) · K 入口：[`components/bar_chart.k`](../../registry/components/bar_chart.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## activity-heatmap

- Rust 入口：[`components/activity_heatmap.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/activity_heatmap.rs#L19) · K 入口：[`components/activity_heatmap.k`](../../registry/components/activity_heatmap.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## line-chart

- Rust 入口：[`components/line_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/line_chart.rs#L19) · K 入口：[`components/line_chart.k`](../../registry/components/line_chart.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## donut-chart

- Rust 入口：[`components/donut_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/donut_chart.rs#L19) · K 入口：[`components/donut_chart.k`](../../registry/components/donut_chart.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## rating

- Rust 入口：[`components/rating.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/rating.rs#L88) · K 入口：[`components/rating.k`](../../registry/components/rating.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## billing-toggle

- Rust 入口：[`components/billing_toggle.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/billing_toggle.rs#L101) · K 入口：[`components/billing_toggle.k`](../../registry/components/billing_toggle.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## toggle-group

- Rust 入口：[`components/toggle_group.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/toggle_group.rs#L134) · K 入口：[`components/toggle_group.k`](../../registry/components/toggle_group.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## radio-cards

- Rust 入口：[`components/radio_cards.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/radio_cards.rs#L200) · K 入口：[`components/radio_cards.k`](../../registry/components/radio_cards.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## money-input

- Rust 入口：[`components/money_input.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/money_input.rs#L52) · K 入口：[`components/money_input.k`](../../registry/components/money_input.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## countdown

- Rust 入口：[`components/countdown.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/countdown.rs#L124) · K 入口：[`components/countdown.k`](../../registry/components/countdown.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## elastic-slider

- Rust 入口：[`components/elastic_slider.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/elastic_slider.rs#L28) · K 入口：[`components/elastic_slider.k`](../../registry/components/elastic_slider.k) · 回归测试：[`tests/batch11b_parity_test.k`](../../tests/batch11b_parity_test.k)（Batch 11B 图表评分与滑块）
- 布局（双端矢量坐标）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示变形与弹性）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（悬停读数与拖拽键盘）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## range-histogram-slider

- Rust 入口：[`components/range_histogram_slider.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/range_histogram_slider.rs#L55) · K 入口：[`components/range_histogram_slider.k`](../../registry/components/range_histogram_slider.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## announcement-bar

- Rust 入口：[`components/announcement_bar.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/announcement_bar.rs#L64) · K 入口：[`components/announcement_bar.k`](../../registry/components/announcement_bar.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## cookie-consent

- Rust 入口：[`components/cookie_consent.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/cookie_consent.rs#L72) · K 入口：[`components/cookie_consent.k`](../../registry/components/cookie_consent.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ruler-slider

- Rust 入口：[`components/ruler_slider.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ruler_slider.rs#L27) · K 入口：[`components/ruler_slider.k`](../../registry/components/ruler_slider.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## signature-pad

- Rust 入口：[`components/signature_pad.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/signature_pad.rs#L84) · K 入口：[`components/signature_pad.k`](../../registry/components/signature_pad.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## scrub-input

- Rust 入口：[`components/scrub_input.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/scrub_input.rs#L29) · K 入口：[`components/scrub_input.k`](../../registry/components/scrub_input.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## morph-select

- Rust 入口：[`components/morph_select.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/morph_select.rs#L80) · K 入口：[`components/morph_select.k`](../../registry/components/morph_select.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## undo-toast

- Rust 入口：[`components/undo_toast.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/undo_toast.rs#L80) · K 入口：[`components/undo_toast.k`](../../registry/components/undo_toast.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tree-table

- Rust 入口：[`components/tree_table.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tree_table.rs#L75) · K 入口：[`components/tree_table.k`](../../registry/components/tree_table.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## mega-menu-morph

- Rust 入口：[`components/mega_menu_morph.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/mega_menu_morph.rs#L164) · K 入口：[`components/mega_menu_morph.k`](../../registry/components/mega_menu_morph.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## glass-segmented

- Rust 入口：[`components/glass_segmented.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/glass_segmented.rs#L58) · K 入口：[`components/glass_segmented.k`](../../registry/components/glass_segmented.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## glass-menu

- Rust 入口：[`components/glass_menu.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/glass_menu.rs#L99) · K 入口：[`components/glass_menu.k`](../../registry/components/glass_menu.k) · 回归测试：[`tests/batch11c_parity_test.k`](../../tests/batch11c_parity_test.k)（Batch 11C 特化输入树表与毛玻璃）
- 布局（双端与毛玻璃）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（弹性拖拽与菜单）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（手写签名树表与撤销）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## presence-stack

- Rust 入口：[`components/presence_stack.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/presence_stack.rs#L109) · K 入口：[`components/presence_stack.k`](../../registry/components/presence_stack.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tldr-toggle

- Rust 入口：[`components/tldr_toggle.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tldr_toggle.rs#L110) · K 入口：[`components/tldr_toggle.k`](../../registry/components/tldr_toggle.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## smart-form-fill

- Rust 入口：[`components/smart_form_fill.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/smart_form_fill.rs#L118) · K 入口：[`components/smart_form_fill.k`](../../registry/components/smart_form_fill.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## enrich-column

- Rust 入口：[`components/enrich_column.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/enrich_column.rs#L122) · K 入口：[`components/enrich_column.k`](../../registry/components/enrich_column.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ticket-router

- Rust 入口：[`components/ticket_router.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ticket_router.rs#L207) · K 入口：[`components/ticket_router.k`](../../registry/components/ticket_router.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## reply-draft

- Rust 入口：[`components/reply_draft.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/reply_draft.rs#L101) · K 入口：[`components/reply_draft.k`](../../registry/components/reply_draft.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ask-your-data

- Rust 入口：[`components/ask_your_data.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ask_your_data.rs#L128) · K 入口：[`components/ask_your_data.k`](../../registry/components/ask_your_data.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## pii-redaction

- Rust 入口：[`components/pii_redaction.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/pii_redaction.rs#L485) · K 入口：[`components/pii_redaction.k`](../../registry/components/pii_redaction.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## booking-pill

- Rust 入口：[`components/booking_pill.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/booking_pill.rs#L108) · K 入口：[`components/booking_pill.k`](../../registry/components/booking_pill.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## date-reel

- Rust 入口：[`components/date_reel.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/date_reel.rs#L525) · K 入口：[`components/date_reel.k`](../../registry/components/date_reel.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## time-dial

- Rust 入口：[`components/time_dial.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/time_dial.rs#L272) · K 入口：[`components/time_dial.k`](../../registry/components/time_dial.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## gauge

- Rust 入口：[`components/gauge.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/gauge.rs#L47) · K 入口：[`components/gauge.k`](../../registry/components/gauge.k) · 回归测试：[`tests/batch12a_parity_test.k`](../../tests/batch12a_parity_test.k)（Batch 12A AI 微交互与表盘）
- 布局（双端与表盘刻度）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（滚筒旋转与闪光）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（审阅脱敏与拖拽调时）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## animated-counter

- Rust 入口：[`components/animated_counter.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/animated_counter.rs#L25) · K 入口：[`components/animated_counter.k`](../../registry/components/animated_counter.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## waffle-chart

- Rust 入口：[`components/waffle_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/waffle_chart.rs#L78) · K 入口：[`components/waffle_chart.k`](../../registry/components/waffle_chart.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## slope-chart

- Rust 入口：[`components/slope_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/slope_chart.rs#L98) · K 入口：[`components/slope_chart.k`](../../registry/components/slope_chart.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## radar-chart

- Rust 入口：[`components/radar_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/radar_chart.rs#L189) · K 入口：[`components/radar_chart.k`](../../registry/components/radar_chart.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## split-bar

- Rust 入口：[`components/split_bar.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/split_bar.rs#L73) · K 入口：[`components/split_bar.k`](../../registry/components/split_bar.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## race-bar-chart

- Rust 入口：[`components/race_bar_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/race_bar_chart.rs#L151) · K 入口：[`components/race_bar_chart.k`](../../registry/components/race_bar_chart.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## funnel-chart

- Rust 入口：[`components/funnel_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/funnel_chart.rs#L108) · K 入口：[`components/funnel_chart.k`](../../registry/components/funnel_chart.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## streamgraph

- Rust 入口：[`components/streamgraph.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/streamgraph.rs#L82) · K 入口：[`components/streamgraph.k`](../../registry/components/streamgraph.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## treemap

- Rust 入口：[`components/treemap.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/treemap.rs#L491) · K 入口：[`components/treemap.k`](../../registry/components/treemap.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## brush-chart

- Rust 入口：[`components/brush_chart.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/brush_chart.rs#L90) · K 入口：[`components/brush_chart.k`](../../registry/components/brush_chart.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ridgeline

- Rust 入口：[`components/ridgeline.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ridgeline.rs#L192) · K 入口：[`components/ridgeline.k`](../../registry/components/ridgeline.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## realtime-stream

- Rust 入口：[`components/realtime_stream.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/realtime_stream.rs#L249) · K 入口：[`components/realtime_stream.k`](../../registry/components/realtime_stream.k) · 回归测试：[`tests/batch12b_parity_test.k`](../../tests/batch12b_parity_test.k)（Batch 12B 高级数据可视化）
- 布局（双端矢量画布）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（揭示插值与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取刷选与键盘巡检）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## sunburst

- Rust 入口：[`components/sunburst.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/sunburst.rs#L173) · K 入口：[`components/sunburst.k`](../../registry/components/sunburst.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## sankey-flow

- Rust 入口：[`components/sankey_flow.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/sankey_flow.rs#L209) · K 入口：[`components/sankey_flow.k`](../../registry/components/sankey_flow.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## metric-ticker

- Rust 入口：[`components/metric_ticker.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/metric_ticker.rs#L318) · K 入口：[`components/metric_ticker.k`](../../registry/components/metric_ticker.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## activity-rings

- Rust 入口：[`components/activity_rings.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/activity_rings.rs#L94) · K 入口：[`components/activity_rings.k`](../../registry/components/activity_rings.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## model-training

- Rust 入口：[`components/model_training.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/model_training.rs#L59) · K 入口：[`components/model_training.k`](../../registry/components/model_training.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## multi-region-failover

- Rust 入口：[`components/multi_region_failover.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/multi_region_failover.rs#L107) · K 入口：[`components/multi_region_failover.k`](../../registry/components/multi_region_failover.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## data-flow

- Rust 入口：[`components/data_flow.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/data_flow.rs#L97) · K 入口：[`components/data_flow.k`](../../registry/components/data_flow.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## payment-flow

- Rust 入口：[`components/payment_flow.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/payment_flow.rs#L410) · K 入口：[`components/payment_flow.k`](../../registry/components/payment_flow.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## dns-resolution

- Rust 入口：[`components/dns_resolution.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/dns_resolution.rs#L293) · K 入口：[`components/dns_resolution.k`](../../registry/components/dns_resolution.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## vector-search

- Rust 入口：[`components/vector_search.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/vector_search.rs#L122) · K 入口：[`components/vector_search.k`](../../registry/components/vector_search.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## branch-graph

- Rust 入口：[`components/branch_graph.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/branch_graph.rs#L749) · K 入口：[`components/branch_graph.k`](../../registry/components/branch_graph.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## text-reveal

- Rust 入口：[`components/text_reveal.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/text_reveal.rs#L19) · K 入口：[`components/text_reveal.k`](../../registry/components/text_reveal.k) · 回归测试：[`tests/batch12c_parity_test.k`](../../tests/batch12c_parity_test.k)（Batch 12C 流图拓扑与文字揭示）
- 布局（双端拓朴布局）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（脉冲粒子与过渡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（钻取回放与键盘控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## in-view-title

- Rust 入口：[`components/in_view_title.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/in_view_title.rs#L32) · K 入口：[`components/in_view_title.k`](../../registry/components/in_view_title.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## text-morph

- Rust 入口：[`components/text_morph.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/text_morph.rs#L29) · K 入口：[`components/text_morph.k`](../../registry/components/text_morph.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## text-shimmer

- Rust 入口：[`components/text_shimmer.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/text_shimmer.rs#L80) · K 入口：[`components/text_shimmer.k`](../../registry/components/text_shimmer.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## slot-text

- Rust 入口：[`components/slot_text.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/slot_text.rs#L111) · K 入口：[`components/slot_text.k`](../../registry/components/slot_text.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## keycap-keyboard

- Rust 入口：[`components/keycap_keyboard.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/keycap_keyboard.rs#L294) · K 入口：[`components/keycap_keyboard.k`](../../registry/components/keycap_keyboard.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## typewriter-terminal

- Rust 入口：[`components/typewriter_terminal.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/typewriter_terminal.rs#L984) · K 入口：[`components/typewriter_terminal.k`](../../registry/components/typewriter_terminal.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## dot-grid

- Rust 入口：[`components/dot_grid.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/dot_grid.rs#L419) · K 入口：[`components/dot_grid.k`](../../registry/components/dot_grid.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## image-compare

- Rust 入口：[`components/image_compare.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/image_compare.rs#L45) · K 入口：[`components/image_compare.k`](../../registry/components/image_compare.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## carousel

- Rust 入口：[`components/carousel.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/carousel.rs#L75) · K 入口：[`components/carousel.k`](../../registry/components/carousel.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## card-stack

- Rust 入口：[`components/card_stack.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/card_stack.rs#L130) · K 入口：[`components/card_stack.k`](../../registry/components/card_stack.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## toast-stack

- Rust 入口：[`components/toast_stack.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/toast_stack.rs#L35) · K 入口：[`components/toast_stack.k`](../../registry/components/toast_stack.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## bottom-sheet

- Rust 入口：[`components/bottom_sheet.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/bottom_sheet.rs#L39) · K 入口：[`components/bottom_sheet.k`](../../registry/components/bottom_sheet.k) · 回归测试：[`tests/batch13a_parity_test.k`](../../tests/batch13a_parity_test.k)（Batch 13A 文字动效媒体与底表）
- 布局（双端与底表断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（字素弹簧与滑卡片）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（键入拖拽与手势回弹）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## sheet-stack

- Rust 入口：[`components/sheet_stack.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/sheet_stack.rs#L83) · K 入口：[`components/sheet_stack.k`](../../registry/components/sheet_stack.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## product-gallery

- Rust 入口：[`components/product_gallery.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/product_gallery.rs#L154) · K 入口：[`components/product_gallery.k`](../../registry/components/product_gallery.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## photo-grid

- Rust 入口：[`components/photo_grid.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/photo_grid.rs#L175) · K 入口：[`components/photo_grid.k`](../../registry/components/photo_grid.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## cover-flow

- Rust 入口：[`components/cover_flow.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/cover_flow.rs#L162) · K 入口：[`components/cover_flow.k`](../../registry/components/cover_flow.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## orbit-logos

- Rust 入口：[`components/orbit_logos.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/orbit_logos.rs#L244) · K 入口：[`components/orbit_logos.k`](../../registry/components/orbit_logos.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## voice-orb

- Rust 入口：[`components/voice_orb.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/voice_orb.rs#L35) · K 入口：[`components/voice_orb.k`](../../registry/components/voice_orb.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## now-playing

- Rust 入口：[`components/now_playing.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/now_playing.rs#L68) · K 入口：[`components/now_playing.k`](../../registry/components/now_playing.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## voice-recorder

- Rust 入口：[`components/voice_recorder.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/voice_recorder.rs#L134) · K 入口：[`components/voice_recorder.k`](../../registry/components/voice_recorder.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## dictation-button

- Rust 入口：[`components/dictation_button.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/dictation_button.rs#L65) · K 入口：[`components/dictation_button.k`](../../registry/components/dictation_button.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## speech-player

- Rust 入口：[`components/speech_player.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/speech_player.rs#L79) · K 入口：[`components/speech_player.k`](../../registry/components/speech_player.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## stretch-refresh

- Rust 入口：[`components/stretch_refresh.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/stretch_refresh.rs#L100) · K 入口：[`components/stretch_refresh.k`](../../registry/components/stretch_refresh.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## morph-loader

- Rust 入口：[`components/morph_loader.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/morph_loader.rs#L447) · K 入口：[`components/morph_loader.k`](../../registry/components/morph_loader.k) · 回归测试：[`tests/batch13b_parity_test.k`](../../tests/batch13b_parity_test.k)（Batch 13B 画廊音频与加载器）
- 布局（双端与全屏视图）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（声波光球与形变）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（缩放拖拽与音频控制）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## skeleton-morph

- Rust 入口：[`components/skeleton_morph.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/skeleton_morph.rs#L298) · K 入口：[`components/skeleton_morph.k`](../../registry/components/skeleton_morph.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## charge-session

- Rust 入口：[`components/charge_session.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/charge_session.rs#L297) · K 入口：[`components/charge_session.k`](../../registry/components/charge_session.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ticket-tear

- Rust 入口：[`components/ticket_tear.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ticket_tear.rs#L124) · K 入口：[`components/ticket_tear.k`](../../registry/components/ticket_tear.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ai-spark

- Rust 入口：[`components/ai_spark.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ai_spark.rs#L538) · K 入口：[`components/ai_spark.k`](../../registry/components/ai_spark.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## provider-status

- Rust 入口：[`components/provider_status.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/provider_status.rs#L158) · K 入口：[`components/provider_status.k`](../../registry/components/provider_status.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ghost-text

- Rust 入口：[`components/ghost_text.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ghost_text.rs#L69) · K 入口：[`components/ghost_text.k`](../../registry/components/ghost_text.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## response-feedback

- Rust 入口：[`components/response_feedback.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/response_feedback.rs#L54) · K 入口：[`components/response_feedback.k`](../../registry/components/response_feedback.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## agent-loop

- Rust 入口：[`components/agent_loop.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_loop.rs#L186) · K 入口：[`components/agent_loop.k`](../../registry/components/agent_loop.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## reasoning-tree

- Rust 入口：[`components/reasoning_tree.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/reasoning_tree.rs#L167) · K 入口：[`components/reasoning_tree.k`](../../registry/components/reasoning_tree.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## image-generation

- Rust 入口：[`components/image_generation.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/image_generation.rs#L153) · K 入口：[`components/image_generation.k`](../../registry/components/image_generation.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## speculative-decoding

- Rust 入口：[`components/speculative_decoding.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/speculative_decoding.rs#L371) · K 入口：[`components/speculative_decoding.k`](../../registry/components/speculative_decoding.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## image-reveal

- Rust 入口：[`components/image_reveal.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/image_reveal.rs#L36) · K 入口：[`components/image_reveal.k`](../../registry/components/image_reveal.k) · 回归测试：[`tests/batch13c_parity_test.k`](../../tests/batch13c_parity_test.k)（Batch 13C AI 微动效与生成视图）
- 布局（双端与响应式网格）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（骨架撕票与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（采纳反馈与键盘步进）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## prompt-cache

- Rust 入口：[`components/prompt_cache.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/prompt_cache.rs#L130) · K 入口：[`components/prompt_cache.k`](../../registry/components/prompt_cache.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## meeting-summary

- Rust 入口：[`components/meeting_summary.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/meeting_summary.rs#L130) · K 入口：[`components/meeting_summary.k`](../../registry/components/meeting_summary.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ai-workflow

- Rust 入口：[`components/ai_workflow.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ai_workflow.rs#L142) · K 入口：[`components/ai_workflow.k`](../../registry/components/ai_workflow.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## training-run

- Rust 入口：[`components/training_run.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/training_run.rs#L127) · K 入口：[`components/training_run.k`](../../registry/components/training_run.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## mixture-of-experts

- Rust 入口：[`components/mixture_of_experts.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/mixture_of_experts.rs#L80) · K 入口：[`components/mixture_of_experts.k`](../../registry/components/mixture_of_experts.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## agent-handoff

- Rust 入口：[`components/agent_handoff.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_handoff.rs#L118) · K 入口：[`components/agent_handoff.k`](../../registry/components/agent_handoff.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## llm-cost-calculator

- Rust 入口：[`components/llm_cost_calculator.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/llm_cost_calculator.rs#L138) · K 入口：[`components/llm_cost_calculator.k`](../../registry/components/llm_cost_calculator.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## agent-cursor

- Rust 入口：[`components/agent_cursor.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_cursor.rs#L97) · K 入口：[`components/agent_cursor.k`](../../registry/components/agent_cursor.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## link-unfurl

- Rust 入口：[`components/link_unfurl.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/link_unfurl.rs#L95) · K 入口：[`components/link_unfurl.k`](../../registry/components/link_unfurl.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tone-tuner

- Rust 入口：[`components/tone_tuner.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tone_tuner.rs#L152) · K 入口：[`components/tone_tuner.k`](../../registry/components/tone_tuner.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## ai-mascot

- Rust 入口：[`components/ai_mascot.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/ai_mascot.rs#L180) · K 入口：[`components/ai_mascot.k`](../../registry/components/ai_mascot.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## install-snippet

- Rust 入口：[`components/install_snippet.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/install_snippet.rs#L120) · K 入口：[`components/install_snippet.k`](../../registry/components/install_snippet.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## upgrade-prompt

- Rust 入口：[`components/upgrade_prompt.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/upgrade_prompt.rs#L192) · K 入口：[`components/upgrade_prompt.k`](../../registry/components/upgrade_prompt.k) · 回归测试：[`tests/batch14a_parity_test.k`](../../tests/batch14a_parity_test.k)（Batch 14A AI 工作流与增长模块）
- 布局（双端与多列断点）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（路由脉冲与折叠）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（编排计算与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## referral-card

- Rust 入口：[`components/referral_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/referral_card.rs#L339) · K 入口：[`components/referral_card.k`](../../registry/components/referral_card.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## trial-banner

- Rust 入口：[`components/trial_banner.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/trial_banner.rs#L161) · K 入口：[`components/trial_banner.k`](../../registry/components/trial_banner.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## live-visitors

- Rust 入口：[`components/live_visitors.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/live_visitors.rs#L466) · K 入口：[`components/live_visitors.k`](../../registry/components/live_visitors.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## social-proof-toast

- Rust 入口：[`components/social_proof_toast.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/social_proof_toast.rs#L270) · K 入口：[`components/social_proof_toast.k`](../../registry/components/social_proof_toast.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## share-sheet

- Rust 入口：[`components/share_sheet.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/share_sheet.rs#L253) · K 入口：[`components/share_sheet.k`](../../registry/components/share_sheet.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## morph-nav

- Rust 入口：[`components/morph_nav.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/morph_nav.rs#L312) · K 入口：[`components/morph_nav.k`](../../registry/components/morph_nav.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## dock

- Rust 入口：[`components/dock.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/dock.rs#L213) · K 入口：[`components/dock.k`](../../registry/components/dock.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## liquid-tab-bar

- Rust 入口：[`components/liquid_tab_bar.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/liquid_tab_bar.rs#L318) · K 入口：[`components/liquid_tab_bar.k`](../../registry/components/liquid_tab_bar.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## orbit-menu

- Rust 入口：[`components/orbit_menu.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/orbit_menu.rs#L154) · K 入口：[`components/orbit_menu.k`](../../registry/components/orbit_menu.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## glass-card

- Rust 入口：[`components/glass_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/glass_card.rs#L48) · K 入口：[`components/glass_card.k`](../../registry/components/glass_card.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## glass-tabbar

- Rust 入口：[`components/glass_tabbar.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/glass_tabbar.rs#L261) · K 入口：[`components/glass_tabbar.k`](../../registry/components/glass_tabbar.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## action-morph

- Rust 入口：[`components/action_morph.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/action_morph.rs#L308) · K 入口：[`components/action_morph.k`](../../registry/components/action_morph.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## wallet-stack

- Rust 入口：[`components/wallet_stack.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/wallet_stack.rs#L333) · K 入口：[`components/wallet_stack.k`](../../registry/components/wallet_stack.k) · 回归测试：[`tests/batch14b_parity_test.k`](../../tests/batch14b_parity_test.k)（Batch 14B 增长导航与液态玻璃）
- 布局（双端与液态胶囊）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（磁吸轨道与叠卡）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（拖拽重排与剪贴板）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## control-center

- Rust 入口：[`components/control_center.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/control_center.rs#L315) · K 入口：[`components/control_center.k`](../../registry/components/control_center.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## card-to-article

- Rust 入口：[`components/card_to_article.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/card_to_article.rs#L170) · K 入口：[`components/card_to_article.k`](../../registry/components/card_to_article.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## holo-card

- Rust 入口：[`components/holo_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/holo_card.rs#L286) · K 入口：[`components/holo_card.k`](../../registry/components/holo_card.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## gradient-floor

- Rust 入口：[`components/gradient_floor.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/gradient_floor.rs#L436) · K 入口：[`components/gradient_floor.k`](../../registry/components/gradient_floor.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## blur-crossfade

- Rust 入口：[`components/blur_crossfade.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/blur_crossfade.rs#L125) · K 入口：[`components/blur_crossfade.k`](../../registry/components/blur_crossfade.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## gradient-text

- Rust 入口：[`components/gradient_text.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/gradient_text.rs#L270) · K 入口：[`components/gradient_text.k`](../../registry/components/gradient_text.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## tilt-card

- Rust 入口：[`components/tilt_card.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tilt_card.rs#L805) · K 入口：[`components/tilt_card.k`](../../registry/components/tilt_card.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## glass-folder

- Rust 入口：[`components/glass_folder.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/glass_folder.rs#L771) · K 入口：[`components/glass_folder.k`](../../registry/components/glass_folder.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## model-menu

- Rust 入口：[`components/model_menu.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/model_menu.rs#L444) · K 入口：[`components/model_menu.k`](../../registry/components/model_menu.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## outreach-branches

- Rust 入口：[`components/outreach_branches.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/outreach_branches.rs#L458) · K 入口：[`components/outreach_branches.k`](../../registry/components/outreach_branches.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## progress-pill

- Rust 入口：[`components/progress_pill.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/progress_pill.rs#L302) · K 入口：[`components/progress_pill.k`](../../registry/components/progress_pill.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## project-flow

- Rust 入口：[`components/project_flow.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/project_flow.rs#L566) · K 入口：[`components/project_flow.k`](../../registry/components/project_flow.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## voice-capture

- Rust 入口：[`components/voice_capture.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/voice_capture.rs#L252) · K 入口：[`components/voice_capture.k`](../../registry/components/voice_capture.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。

## world-map

- Rust 入口：[`components/world_map.rs`](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/world_map.rs#L460) · K 入口：[`components/world_map.k`](../../registry/components/world_map.k) · 回归测试：[`tests/batch14c_parity_test.k`](../../tests/batch14c_parity_test.k)（Batch 14C 3D 倾斜玻璃与插画）
- 布局（双端与 3D 视口）：对照 Rust 源码对齐尺寸、间距、颜色、图标与窄屏响应式断点，验证桌面与 320px/390px 移动端零溢出及 Dark/中文双语。
- 动效（高光倾斜与粒子）：对齐弹簧/时钟/过渡曲线与中间帧推进，并在 `kui::disabled_motion() || ui.reduced_motion` 下即时收敛或保持非动画计时器正常运行。
- 交互（翻转展开与地图切换）：覆盖真实点击、输入、拖拽、键盘导航、浮层外部点击与 Escape 回焦等状态机转换，无固定演示下标或假交互。
