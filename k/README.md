# KUI 的 K 语言迁移

[kgpui](https://github.com/kense-labs/kgpui) 是可独立导入的 K 包。原生和浏览器样例共用 [gallery.k](gallery.k)、[kui.k](kui/kui.k) 与同一套布局、事件分发和绘制命令。两条样例路径均不链接 Rust GPUI。现有 Rust registry、CLI、网站和正式宿主仍负责发布。

## 独立库接入

[桌面入口](independent_story.k) 从 [kense-labs/kgpui](https://github.com/kense-labs/kgpui/tree/6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d) 按完整提交号拉取源码，使用 K 工具链的 gfx、ui 包。运行 `k independent_story.k` 打开示例，运行 `python3 independent_test.py` 在没有仓内 kgpui 和平台桥接文件的临时目录中验证 13 个使用方测试以及桌面交互。首次运行需要能从 GitHub 拉取依赖。

KUI 的 K 入口统一使用 [kgpui.import](kgpui.import) 中的固定版本。桌面独立示例用 kgpui 解析 LatinMedium，并按字素回退到 Fira Code。桌面渲染器按需上传字形图集，示例在切换主题时检查新增字形上传量为零。安装 HarfBuzz 命令行工具后可运行 `python3 compare_fonts.py`，逐样本对照五个字体文件的字形、UTF-8 索引、字宽和偏移。SDL、Core Text、原生辅助功能和浏览器集成测试所需的宿主代码位于 [hosts](hosts)。独立库目前提供 K 语义树和字素布局，仍缺系统级无障碍发布与完整平台塑形。Rust 发布链保持可用。

运行 `python3 pin_kgpui.py` 检查所有导入声明。升级时执行 `python3 pin_kgpui.py <完整提交号>`，再运行 `python3 independent_test.py` 和 `python3 package_test.py`。

[双窗口入口](independent_windows.k) 使用独立库的 `kgpui.windows`。在本目录执行 `mkdir -p ../target/kgpui && k build independent_windows.k -o ../target/kgpui/independent_windows`，然后运行 `../target/kgpui/independent_windows`。两个原生窗口分别使用一个子进程，父进程统一管理计数与主题。运行 `python3 independent_test.py` 会在隔离目录内构建这个入口并验证双窗口交互。旧 SDL 样例仍承担跨窗口拖放和输入法组合测试。

## 运行和验证

在本目录运行。已用 K v0.1.0 验证。纯逻辑测试无需图形设备。

```sh
k --debug kgpui_test.k
k --debug test.k
k story.k
k field_story.k
./build-sdl.sh
../target/kgpui/windows
../target/kgpui/ime_story
../target/kgpui/textarea_story
k --debug story.k -- --smoke
./verify.sh
```

第一行计数，第二行通过 Switch 切换主题，第三行清零。Tab、Shift+Tab 移动焦点，空格或 Return 激活。加载状态可聚焦且禁止激活，禁用状态跳过 Tab。桌面样例可传入 `-- --reduce-motion` 停止动画，按 R 清零，Esc 退出。缩小窗口可验证滚动与焦点跟随。

[verify.sh](verify.sh) 顺序执行格式检查、核心、任务轮转、相对和绝对定位、边距、混合轨道与密集网格、容器查询、列表差分与复用、Unicode、编辑器、剪贴板、Button、Switch、Input、Textarea、Popover、ImageReveal、AnimatedCounter、AppShell、AgentTasks、Inbox、图标和曲线测试、后台线程优先级、取消与窗口迁移、编译基准、原生编译和九帧离屏交互、多窗口路由、多点触摸、跨窗口拖放、组合输入、WASI 构建、Chromium 交互、CBMC 与 TLC。构建输出写入临时目录。所需依赖如下。

- K gfx 和 ui 原生包及可用图形设备。WASI SDK 通过 WASI_SDK_PATH 指定，也会查找本仓库 target/kgpui/wasi-sdk。当前机器使用校验过的 WASI SDK 35，位于忽略的 target 目录，清理后需重新提供。
- 多窗口和组合输入样例需要与 K gfx 匹配的 SDL3 头文件。设置 SDL3_INCLUDE_DIR 指向包含 SDL3/SDL.h 的目录。脚本默认查找工作区 klang/build/_deps/k_sdl-src/include。当前使用 SDL 3.4.16 与 K 自带的静态库，未单独链接系统 SDL。
- Node、Playwright 和已安装的 Chromium。可通过 NODE_PATH 提供 Playwright，脚本也会查找工作区已有的 kstudio/node_modules。
- rustc 用于 [动效差分](compare_motion.py)。[布局差分](compare_layout.py) 和 [Pro 与品牌图标差分](compare-pro.sh) 还需要 Cargo 和已缓存的 Taffy、resvg 依赖，按工作区锁定版本离线构建。应用构建无需 Rust。
- Python 3、CBMC 和 Java 21、TLA+ tools。可通过 CBMC、JAVA、TLA2TOOLS_JAR 指定位置。默认查找 PATH、用户目录中的 Kani 0.68.0、Homebrew JDK 21 和工作区 kact/build/tla2tools.jar。验证工具不会修改这些依赖。

按以下方式构建浏览器样例并启动本地静态服务，再访问 http://127.0.0.1:8080/ 。

```sh
./build-web.sh
python3 -m http.server 8080 --bind 127.0.0.1 --directory ../target/kgpui/web
```

[浏览器宿主](web/story.js) 在支持 WebAssembly Promise Integration 时通过挂起标准输入读取，保留同一份 K 模型和元素树。兼容路径复用编译后的模块，每次事件创建实例，传递上一帧的模型与交互状态。两者都通过标准输出接收绘制指令。文本字段以 Base64 传输，目前按单行绘制。Chromium 测试分别验证两种路径，检查常驻路径 250 次连续激活只创建一个实例。

单行输入框有 [桌面入口](field_story.k) 与浏览器入口 /field.html，共用 [field.k](kui/field.k)。Web 通过 DOM 输入框接收按键、选区与组合输入，提交后由 K 计算字素位置并绘制。此示例使用每事件实例，最多 2048 个 UTF-16 码元。field_story 使用 gfx 提交字符事件。[ime_story](ime_story.k) 使用 SDL3 的组合输入、候选区定位及提交事件。测试通过 SDL 队列注入预编辑、中文提交、批量文件和文本拖放。两个宿主的单行输入框用 K 定位拖入文本的字素边界，拒绝多行文本。浏览器通过 Chromium 拖放协议检查插入与撤销，无法使用原生 insertText 命令时回退到 setRangeText，该回退路径未验证原生撤销。macOS 冒烟测试读取“中”和“文”的绘制像素，真实输入法候选窗和完整字库覆盖仍待验证。Popover 已有非模态定位和交互回归，视觉和动效未验收。

两端使用同一份 LatinMedium.ttf。macOS 示例使用 Core Text 排版 14px 单行文字。gfx/ui 的后备路径按字体 hhea 和 unitsPerEm 换算 Nuklear 高度。Web 使用独立的 DOM 按钮提供名称、禁用、忙碌和激活语义。Button 的加载指示器使用与 Rust 相同的 32 个路径点和 0.8 秒周期，可向 mount 传入标签测量宽度。Switch 支持中途反向与减少动态效果。基础图标由 sync_glyphs.py 从 registry 的 62 个 Glyph 生成，支持通用笔画插值。70 个 Pro 图标的数据由 [sync_pro.py](sync_pro.py) 生成，源自 KUI 的 Hugeicons Free 数据，见 [MIT 许可](kui/HUGEICONS-LICENSE.txt)。专用图标动效、完整的悬停与切换动效、原生无障碍桥接仍待补齐。双宿主交互测试不代表外观与 Rust 实现完全一致。

## 性能与绘制检查

在桌面 story 中按 F2 开关检查器，或传入 `-- --inspect`。移动指针时，终端输出元素 ID、父节点、完整边界、可见边界和滚动范围。每 120 帧输出 CPU 耗时、场景重建次数、命令条数和场景字节缓冲长度。Web story 聚焦后按 F2，在开发者控制台查看当前点的检查结果。两端的 Button 样例通过 advance 处理激活动作和 Switch 动画定时器，浏览器兼容模式跨实例保存下一次唤醒时间。桌面和浏览器常驻模式对同一控件内不改变交互状态的移动复用场景。动画帧、布局变化和真实操作仍需更新。

运行 `k build bench.k -o ../target/kgpui/bench` 后执行该程序。计时涵盖单实体通知、连续追加字符、100 万行等高和混合行高列表的插删、等高列表的可见区间查询与 1 万个节点的滚动。程序检查访问行数和计算结果，耗时仅作本机参考。虚拟列表计时不含建索引和绘制。滚动只计布局与命中更新。正反向各 160 组嵌套滚动回归还会将每组的 60 个目标与完整重排逐一比较。

[Switch 动效检查](compare_motion.py) 提取 Rust 的 Slide::sample、Switch::tint 和缓动函数，模拟 0、70、137 和 426 毫秒触发切换，再逐毫秒核对 2101 个位置、速度、着色进度和动画标志。未比较 Rust 整帧渲染。运行时由宿主调用 feedback 更新悬停和按压目标。

端到端检查将原生离屏绘制的 160×160 场景与 Chromium 对同一命令流的渲染逐像素对照，覆盖双向渐变、裁剪、路径、共享采样的图标和曲线、文字与选区、圆角和重复纹理。测试要求平均 RGB 绝对误差小于 2，单像素任一通道差超过 16 的像素数小于 256。这些阈值用于两种 K 宿主的回归测试，不作为组件验收标准。

## 包和迁移清单

独立项目可以直接导入 kgpui 和本目录下的 kui，也可复制源码。在本目录执行以下命令创建一个新的依赖目录，仅复制选中的 KUI 模块、本地依赖、kgpui 导入声明和许可。已存在的目标会被拒绝。控件参数可选 button、switch、input、textarea、popover、image-reveal、animated-counter、app-shell、glyph、pro-icon 和 brand-mark。用到的字体和字体许可由应用提供。

```sh
python3 package.py ../target/kgpui/example/deps button switch
```

在 example/main.k 中使用 deps/kgpui.import 的导入声明，再从子目录导入 kui。模块名和应用目录同名时 K 会报告歧义，因此保留 deps 这一层。

```klang
import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./deps/kui";

fn main() {
    let button = kui::Button { 1, "Save", kui::Variant.Primary, kui::Size.Md, false, false };
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 100, kgpui::Style { .. });
    assert(button.mount(tree, root) == 1);
}
```

运行 `python3 migration.py --output ../target/kgpui/migration.csv` 核对已发布的 catalog、各条目及内嵌源码。按依赖层级排序，同一层优先列出被其他条目依赖较多的组件。当前有 1 个基础包、320 个仅依赖基础包的组件和 76 个复合组件。可加 `--component input` 查看单项依赖闭包。可用 `--dependents-of app-shell` 反向查找直接和间接受影响的条目。indicators 列依据文件中的标识符估算可能涉及的子系统，含共享依赖。该列不能证明实际调用或替代完成度。example 列仅列出已接入样例或测试的源码。

## 工作量和优先级

[目录入口](../tools/catalog/src/lib.rs) 的 ITEMS 有 33 项，其中一项为 kui-foundation。[扩展清单](../tools/catalog/src/library.rs) 的 LIBRARY 有 364 项。合并去重后共 396 个组件及 1 个基础包。以下直接依赖数只统计 LIBRARY，未包含入口中通过 match 单独组装的依赖和传递依赖。

| 依赖 | 直接使用项数 | 对迁移的影响 |
| --- | ---: | --- |
| control / family | 358 / 349 | 先提取尺寸、输入、测量、阶段时钟与动效契约 |
| glyph / pro_icons | 187 / 160 | 统一路径绘制、资源嵌入和缩放 |
| unicode-segmentation / editor | 133 / 125 | 提前验证字素边界、选区、中文输入法和剪贴板 |
| flyout | 64 | 验证浮层定位、遮挡、焦点恢复和外部点击 |
| app-shell | 45 | 在布局和滚动稳定后迁移复合页面 |

## 后续交付

按 [kgpui 验收顺序](https://github.com/kense-labs/kgpui) 补齐运行时。组件先覆盖 Button、Switch、Input、Textarea、Popover、ImageReveal、AnimatedCounter、AppShell，分别验证自然尺寸与动画、受控状态、中文编辑、换行与拖动缩放、浮层与焦点恢复、异步图片预览与重试、数字轮进位与反向滚动、页面导航和检查器联动。按相同主题、字体、尺寸、输入和时间点对照 Rust story，保留静态截图与连续帧差异。

批量迁移以 catalog 物化结果为依据。先迁移无组件依赖的叶子，再迁移复合组件和 app-shell。沿用原 ID，记录每项的 K 源码、依赖、平台验证和缺口。在空项目验证按需安装的依赖闭包，并对库式与复制源码两种用法运行相同测试。待 CLI、模板、文档、预览和双端回归覆盖对应组件后切换默认入口。

## 触摸和跨窗口交互

[双窗口示例](windows.k) 中，从一个窗口的计数按钮拖至另一个窗口的按钮会复制当前计数。窗口关闭或失焦会取消拖放。测试在隐藏窗口中注入 SDL 事件，覆盖跨窗口复制、高位触点 ID、模拟鼠标去重、最小化和完全遮挡时的重绘抑制。两个不可见状态分别解除后，窗口才会消费待绘帧。[可见性模型](verification/Visibility.tla) 在两个窗口上检查隐藏期间不会绘制、遗留指针捕获或丢失待绘请求。窗口外坐标按 SDL 报告的客户区位置换算，多个重叠目标按应用窗口链表查找，未验证系统层叠顺序、跨屏缩放和外部应用。

浏览器两种运行模式都通过 K 处理触摸。Chromium 测试注入单指滚动、双指缩放与旋转、取消和后续点击。示例将位移用于滚动，缩放与旋转结果供应用读取，未改变按钮尺寸。

## Pro 图标

每个持久控件可持有一个 [ProRaster](kui/pro.k)。调用 paint_cached 时传入方形边界、颜色、唯一的正整数纹理键与设备缩放比例。首次绘制用 K 展开路径，按每像素 16 个样本计算覆盖率。尺寸或图标变化时重新栅格化，仅颜色变化时复用透明度。一个场景内同一键只表示一个版本。缓存的生命周期应与该纹理键一致。

运行 `./compare-pro.sh` 对照原始 Rust 枚举中的全部 70 个图标。在 48×48 像素下要求原生 K 与 WASM 的透明度逐像素相同。按 0 到 255 计，单个图标与 GPUI 锁定的 resvg 的平均绝对偏差需小于 3，偏差超过 64 的像素少于 16 个。另与 Chromium 原始 SVG 以及四倍分辨率采样的结果分别比较，要求两者平均偏差均小于 5，四倍采样后没有偏差超过 64 的像素。直接渲染时边缘覆盖率会因曲线细分和抗锯齿不同而变化。

## 品牌图标

[BrandRaster](kui/brand.k) 按品牌、设备像素尺寸和主题复用栅格结果。paint_brand 接收名称、深色主题开关、裁剪框、方形目标、纹理键与缩放比例。每个缓存应使用独立的正整数纹理键。Kense 使用两张原始 72×72 PNG，其余 27 个图标直接解析 SVG。运行 `python3 sync_brand.py --check` 检查资源同步。独立打包会保留[来源说明](kui/BRAND-MARKS.md)与[许可证](kui/LOBE-ICONS-LICENSE.txt)。

`./compare-pro.sh` 同时验证两种主题下的 56 张品牌图。要求 K 原生与 Chromium WASM 的 RGBA 字节完全一致。与 Rust 原始资源和着色函数对照时按预乘通道计算，每张 SVG 的平均绝对误差需小于 0.7，单通道误差最多 64，PNG 的误差必须为零。运行 `python3 compare_png.py` 可单独验证位深、交错、行过滤、压缩方式、分段数据和错误处理。

## 布局验证

运行 `python3 compare_layout.py --hosts`，分别用 K 调试模式、原生编译版和 Chromium WASM 对照 GPUI 使用的 Taffy，每种执行方式检查 360 组布局中 645,120 个矩形的未取整坐标及宽高。另测网格区域的百分比高度、Flex 换行后的交叉轴百分比、嵌套容器自动高度与基线、自动与分数轨道混排、可换行子项的最小和最大内容宽度、跨列和多层网格尺寸传递、两轴整组对齐、横纵两种 Flex 方向的自动高度和固定高度、双轴反转、嵌套换行以及 Grid 和 Flex 相互嵌套时的基线传递。分数轨道用例包括权重总和小于 1、部分轨道触及下限后重新分配、由内容决定高度的网格、跨行与重叠跨度，以及从右向左排列。加上 `--hosts` 也会在原生版和 Chromium 中执行 grid_test 和 position_test，覆盖百万行固定周期、隐式轨道、滚动、双轴间距及基线对齐。省略该选项只运行调试模式的布局差分。运行 `k --debug position_test.k` 检查滚动、命中、嵌套换行，并按行和按列各对照 120 组逐格搜索结果。双端绘制用例通过从右向左排列的双列网格放置品牌图标，其中一个图标按网格线绝对定位，并在 Chromium 中读取桌面截图与 Canvas 的相同区域。

## 单行混合文字

[双向文本回归](reorder_test.k) 在原生和 WASI 上逐项对照 Unicode 17 的字符嵌入级别和视觉顺序，共 861,948 个方向组合。用 `python3 bidi_tables.py <Unicode数据目录> <输出目录>` 可从 Unicode 17 的 `DerivedBidiClass.txt`、`BidiBrackets.txt`、`BidiMirroring.txt`、`BidiCharacterTest.txt` 和 `BidiTest.txt` 重新生成属性表与测试数据。脚本核对五份文件的 SHA-256。字素换行、零宽控制符、点击和选区另由 [visual_test.k](visual_test.k) 覆盖。

[K 字素边界](field_web.k) 以 UTF-16 偏移传给[浏览器测量器](web/geometry.js)，在完整 DOM 文本节点上读取各字素的视觉范围，按折叠选区位置判断方向，并将千分之一逻辑像素精度的坐标传回 WASM。宿主保留 DOM 输入、键盘选区和组合输入，K 处理选区背景、光标、水平滚动和拖入命中。涉及双向文本的歧义边界，折叠选区可能因浏览器而异。

macOS 上运行 `k --debug shaping_test.k` 检查 Core Text、中文、彩色表情、嵌套基线和缓存。原生与 Chromium 分别检查 14px 和 28px 的 H 字形底部，允许一像素误差。`./verify.sh` 会额外对照 [Chromium 与 Core Text](compare_text.cjs) 的字素视觉顺序，检查每个样本两侧的拖入位置和不连续选区。测试按字素序号对照，不要求系统后备字体的像素完全相同。

## 段落方向

Input 和 Textarea 桌面示例与浏览器示例均启用自动段落方向。浏览器可切换输入元素的 `dir` 属性为 `auto`、`rtl` 或 `ltr`。行内方向、对齐、光标与选择范围随方向重新计算。单行输入框的 offset 表示从内容框左边缘向左的位移，短 RTL 文本右对齐时可为负。全量测试对照 712 组 Core Text 与 Chromium 的单行字形顺序和拖放命中，并检查混排文本跨行方向与选择。

## 多行文字与 Textarea

[桌面入口](textarea_story.k) 和 [Web 入口](textarea_web.k) 共用 [Textarea](kui/textarea.k)。运行 `k --debug textarea_test.k` 检查硬换行、自动折行、混合方向文字、跨行选区、滚动及高度限制。

运行 `./build-sdl.sh` 后执行 `../target/kgpui/textarea_story --smoke`，通过 SDL 注入回车、第二行中文组合输入、方向键、拖动缩放和撤销，并读取渲染像素。运行 `./build-web.sh` 后可在示例站点打开 `/textarea.html`。浏览器通过原生 textarea 接收输入，组合输入期间显示原生文本，提交后恢复 K 绘制。示例上限为 2048 个 UTF-16 码元。文本变化时，K 通过标准输出请求整段和逐行的字形位置，浏览器通过同步 WASI 标准输入返回测量值。一次输入在同一个实例里完成多轮断行、测量和绘制。重复的行按文本和相对字素边界复用测量值。光标移动复用已确认的行边界。泰语、老挝语、高棉语和缅甸语使用系统词典提供断点候选，K 过滤不满足字素约束的候选。`./verify.sh` 包含 [Chromium 交互测试](compare_textarea.cjs)，覆盖跨越缩放手柄的拖选、表情删除和键盘调高。

目前示例固定为 400 × 360，仍需补齐占位文字、校验提示过渡、原生可访问性和真实系统输入法候选窗验证。

## ImageReveal

[控件实现](kui/reveal.k) 接收宿主提供的 RGBA 图片、进度和任务编号。每个新任务调用 begin_reveal，并使用不同的编号以隔离仍在途的旧回调。set_preview 和 finish_reveal 在复制数据前检查尺寸，失败和完成后拒绝该任务的更新。重试由宿主响应，控件自身不发起网络请求。绘制时复用尺寸、配色、图片和进度都未改变的像素缓存。

在本目录运行 `k reveal_story.k`，或在 `./build-web.sh` 之后打开示例站点的 `/reveal.html`。本地任务首次失败，点击 Retry 或聚焦后按回车即可重试。两端都使用随仓库提供的 PNG。桌面示例保留任务状态，浏览器示例使用 WASI 命令模式按当前时间重放本地事件。

`k --debug reveal_test.k` 检查迟到更新、错误状态、缓存、像素和尺寸。`python3 compare_motion.py` 比较 2,101 个 Rust 和 K 的逐毫秒样本，包括进度、速度、噪点、动画活动标志及任务编号判定。完整验证还会运行桌面离屏测试、Chromium 键盘重试测试、[CBMC 判断条件检查](verification/reveal.c) 和 [TLC 回调顺序模型](verification/Reveal.tla)。模型覆盖三个不复用编号的任务和可重复到达的回调，检查迟到结果、终态冻结和重新开始时的清理。

当前示例使用英文文案、最近邻图片采样和实色进度标签。仍需补齐本地化、原生可访问性、与 Rust story 的逐帧视觉对照，以及正式宿主集成。

## AnimatedCounter

在本目录运行 `k --debug counter_story.k`，按回车切换余额。运行 `./build-web.sh` 后从本地 HTTP 服务打开 `counter.html`，选择 Next balance。浏览器支持键盘操作、减少动态效果和完整金额的无障碍名称。

[计数器](kui/counter.k) 按小数位对齐各轮。创建时指定小数位数，随后通过 set_value 传入新值和单调毫秒时间。切换目标时保留位置和速度。启用 animate_on_view 后，首次可见面积达到 60% 才开始分列滚动。paint_counter 的返回值指示是否继续请求动画帧。CounterMetrics 由宿主按实际字体测量。渐隐按主题纯色背景混色，复杂背景的透明度合成、字重切换和桌面辅助技术接入仍待完成。

[差分测试](compare_motion.py) 从注册表抽取 Rust 原函数，逐项比较 3,647 个格式化金额和 2,030 组双向轮位。[CBMC 检查](verification/counter.c) 对重新居中后的全部整数轮位 −10,000 至 10,000、十个目标数字和两个方向，验证到达目标且位移不超过九格。该检查不覆盖浮点弹簧或完整渲染。

## AppShell 迁移顺序

`python3 migration.py --dependents-of app-shell` 列出的 45 个条目中，41 个的自有源码出现 bind_page 和导航事件，21 个出现 bind_panel 和面板开关事件，9 个出现返回事件。这些数字用于安排兼容测试，按条目统计源码标识符，同一条目只计一次。

1. 先实现页面绑定与事件订阅，确保渲染子页面时不持有外壳的可变借用。用 agent-tasks 验证页面、检查器和面板关闭的联动。
2. 对照 [Rust 外壳](../registry/src/components/app_shell.rs) 在 679、680、859、860 像素宽度下检查移动抽屉、常驻侧栏和检查器。拖动时直接跟随指针，双击分别复位到 272 和 360 像素。验证隐藏面板不会清空用户的开启偏好。
3. 覆盖导航分组、工作区切换、命令输入、标签页及 Inset 和 Flat 布局，再逐项复查 45 个使用方。保留现有 Rust 入口直至各宿主行为通过验收。

## AppShell 样例与边界

执行 `k --debug shell_story.k` 打开桌面样例。浏览器运行 `./build-web.sh` 后从构建目录的本地 HTTP 服务打开 `shell.html`。拖动两侧分隔线可调整宽度，双击可复位。在 Memory 页面，宿主隐藏检查器。返回 Tasks 后，检查器恢复到用户先前选择的开关状态。浏览器缩窄到 680 像素以下可测试抽屉、遮罩及 Escape 关闭。

[外壳模块](kui/shell.k) 将页面和检查器绑定到带代数的实体句柄。宿主先读取模型快照，再组合页面和外壳。导航事件携带当前列表的条目索引，宿主可从条目读取稳定的 id 和本地化文本。应用更换分组时应同步更新当前选中项。外壳保留 701 至 714 以及 720 加图标路径起点的纹理键，子页面应使用其他键。浏览器样例按帧调用 WASI 命令，桌面样例保留订阅及场景。

[同步程序](sync_shell.py) 提取 5 套预设的 36 个导航项、图标、分组标题与计数，执行 `python3 sync_shell.py --check` 检查差异。[差分测试](compare_motion.py) 在减少动态效果模式下，使用 Rust 实际断点判断、宽度目标和拖动限制，比较 704 组输入下 K 调试执行及原生编译的结果。浮点宽度条件另有 [CBMC 检查](verification/shell.c)。

当前示例使用 Agent 导航和本地页面，尚未迁移完整 agent-tasks。丰富资料预览、完整辅助功能树和 Rust 整帧对照仍需完成。

桌面用 `k --debug shell_story.k -- --chat`，浏览器用 `shell.html#chat` 查看引导卡片。四个勾选项按完成数量显示 0%、13%、50%、75% 和 100%。空白工作标签的地址框支持编辑和切换标签后恢复内容，与 Rust 示例一样，回车不会发起导航。菜单在关闭动画期间保留图层，立即停止接收输入。

### 菜单、命令面板与工作标签

运行 `k --debug shell_story.k -- --flat` 或打开 `shell.html#flat` 可以查看 48 像素的 Flat 顶栏。选择左上角的工作区名称可以切换工作区。用户菜单有偏好设置、集成和工作区设置三个目标，导航索引依次位于预设列表之后。用 shell_route 获取显示名称。

按 ⌘K 或 Ctrl+K 打开命令面板。按方向键选择，回车打开，Escape 关闭。命令面板按当前语言的标签做子串匹配，仅折叠 ASCII 字母大小写，最多显示前七项。桌面和浏览器共享 [K 筛选逻辑](kui/shell_menu.k)。桌面使用 kgpui 的 Editor，浏览器将原生输入框的文本传给 WASM。

[工作区](kui/work.k) 的空白页提供三个工具和四个资料预览。终端、网页、笔记、文档和表格展示注册表示例内容。它们不访问外部网站或执行命令。选择已打开的工具会激活对应标签。关闭最后一页时会收起面板并保留一个空白页。当前表格和长文本使用简化排版，较窄的列会裁剪内容。

[标签差分程序](tabs_trace.k) 用相同种子驱动 K 和 Rust 的状态转换，检查 4,096 次操作后的工具序列、选中项和面板开关。空白页按类型比较，不比较 Rust 的临时标签名。[Tabs 模型](verification/Tabs.tla) 限定四页与三个工具，检查选中项有效、工具唯一、打开工具后取得焦点以及最后一页关闭后的状态。CBMC 另从 K 编译产物抽取 menu_step 和 after_close，检查空列表、循环选择、逆向恢复及关闭后的索引。

macOS 运行 [浏览器回归](web_test.cjs) 时会生成八张 1100×640 的桌面截图和一张 1440×640 的桌面截图，覆盖 Inset 初始页、Flat 笔记页、AgentTasks 列表及其文档和表格、Inbox 的任务详情、表格和选项预览。Chromium 独立运行 K WASM，打开同一页面。[整帧检查](compare_shell_pixels.cjs) 将两端的画面分成侧栏、主页面、工作区三个区域。宽屏 Inbox 会分别检查列表和问题区。带回复框的画面使用浏览器合成截图，包含 DOM 输入框。各区域 RGB 通道平均绝对误差要求小于 3，任一通道偏差超过 64 的像素占比小于 2%，并检查深色像素数量，避免空白帧通过。这些阈值是本地回归基线，覆盖 K 的两个宿主。

## AgentTasks

桌面执行 `k --debug shell_story.k -- --tasks`，浏览器打开 `/shell.html#tasks`。两端从 [同一份任务数据](task_data.k) 构建界面，运行 `python3 sync_tasks.py --check` 可核对 Rust 示例中的任务、步骤和待处理问题。该示例有 11 个任务，初始有 9 个进行中的任务、5 个待处理问题。

[任务模型](kui/tasks.k) 用稳定索引保存任务和事件。批量导入时先调用 `new_task`，再用 `add_step` 和 `add_ask` 填充刚创建的任务。导入结束调用 `visible_groups`。每次处理事件后，宿主应清空 `events`。分组保留创建顺序，列表仅绘制可见行。按 J、K 选择任务，方向键在分组与任务间移动或折叠分组，Home 和 End 定位首尾，回车或空格确认。审批按钮会推进步骤，其他问题通过 Decide 进入 Inbox。

[差分测试](compare_tasks.py) 在 16 组输入中逐步比较 K 和 Rust 方法的可见分组、任务顺序、计数、进度及事件数量。CBMC 检查 K 生成的状态分类代码。[TLA+ 模型](verification/AgentTasks.tla) 在三个步骤、两个问题的范围内检查计数、取消和审批顺序。

按 N、C 或 New task 展开创建栏。选择项目后按回车或 Create 提交，空白标题不会提交，Esc 先关闭项目菜单再收起创建栏。成功后创建栏保留，输入清空。浏览器按帧恢复新增任务和按顺序记录的操作。状态只在当前示例页面内保存，刷新页面或切换示例会清空状态。创建后可通过 Show agents 暂停、恢复或取消任务。操作记录和决策在检查器内按时间倒序显示。

文档和 JSON 预览使用宿主测量的字形边界，由 K 计算换行。表格按单元格排列，附件标签支持复用、切换和关闭。[Composer 模型](verification/Composer.tla) 限定三个新任务与两个项目，检查项目菜单、恢复顺序、重复提交和项目归属。CBMC 检查 K 的 Unicode 空白字符判定，Rust 差分测试另比较五次创建尝试。

当前示例采用单行创建栏，较窄的表格会裁剪较长的单元格。待验证范围包括创建栏与列表动画、完整语义树和 Rust 整帧对照。

## Inbox

从上面的 AgentTasks 示例进入 Inbox。扣除侧栏和检查器后，主内容区宽度达到 620 像素时，列表和问题并排。列表宽 268 像素，主内容区达到 740 像素后改为 320 像素。列表、问题和检查器各自滚动。窄屏使用 Back to inbox 返回列表。按 J、K 或上下方向键切换问题，左右方向键切换 Open 和 Done。数字键选择选项，R 或 / 聚焦回复框，回车提交，L 稍后处理，U 重新打开。审批项支持 A 和 D。View task 打开关联任务，可查看步骤、文档、表格、代码和文件夹。检查器支持选择、关闭和新增标签，从建议列表打开文件时会优先复用同名标签。关闭最后一个标签会收起面板，下次打开时恢复任务标签。选择不同选项可对比摘要、优缺点和三种线框预览。表格支持选择单元格、查看坐标和数值汇总。文件夹支持按名称排序、搜索和快速预览，搜索框和回复框分别保存文本。勾选文档清单会产生 `ArtifactChanged` 事件。页面使用 [Rust 注册表生成的示例数据](inbox_data.k)。

[差分程序](compare_inbox.py) 使用相同种子比较 1,024 次决策、延后或重开之后的记录顺序、答复标签与选择，另比较 2,048 次检查器操作后的标签顺序和活动位置。Rust 参考程序提取注册表中的状态变更逻辑，跳过 GPUI 通知和窗口更新。[Inbox 模型](verification/Inbox.tla) 在四条记录范围内检查顺序中无丢失或重复、选择始终有效以及移到首尾的规则。[检查器模型](verification/InboxTabs.tla) 在最多四个标签、三份文件范围内检查文件唯一性、打开时的焦点和关闭最后一个标签后的恢复。CBMC 从 K 生成代码验证答复最后一项后的选择、关闭标签后的索引以及列表断点和阅读区最小宽度。调用 `compact_inbox` 前应消费并清空事件队列，压缩后应从最新状态获取标签和回复偏移。

Inbox 与 AgentTasks 使用各自的样例状态，Decide 依据任务名称导航。示例尚未把回复同步到任务执行器。完整编辑和动画仍需补齐。
