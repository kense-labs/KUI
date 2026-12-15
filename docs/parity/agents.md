# 智能体系统组件核对记录（Agent Systems）

本页记录 `registry/components/agent_*.k` 系列多智能体协作、监控、路由、状态机与实时引导组件对照 Rust 原版（`1bc549e`）的布局、动效与交互验证证据。所有组件均通过纯 K 回归测试、`verify-copies.sh` 独立安装编译以及 `1280×760` 桌面 / `390×760` 手机双端实机浏览器与点击/输入交互核对。

## agent-checkpoints

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_checkpoints.rs#L1-L1150) · [K 实现](../../registry/components/agent_checkpoints.k) · [回归测试](../../tests/agent_checkpoints_test.k)
- 对齐垂直蓝色检查点时间轨、Slack/GitHub/Notion/Figma 应用瓦片、当前步骤流光标题（`pro_shimmer_text`）、文件数与时间戳，支持动态分支与 `loading`/`empty`。
- 补齐点击历史检查点即时分叉出蓝色贝塞尔 `Attempt 2` 新分支（旧分支置灰标记 `Stopped` 并显示 `Rewind` 按钮）、`pro_rolling_value` 计数与成本滚动及减动效。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Read the brief` 实机分叉至 `5 checkpoints · $0.32 · Switched to Stripe Elements (Attempt 2)` 全部验证通过。

## agent-crew

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_crew.rs#L1-L1680) · [K 实现](../../registry/components/agent_crew.k) · [回归测试](../../tests/agent_crew_test.k)
- 补齐 Lead → Researcher/Coder/Reviewer → 子智能体多层级协作树、弯曲正交连接线与端口环点、Claude/OpenAI 品牌标、`Working`/`Idle` 徽章与移动端缩进单列垂直导轨。
- 补齐 `Send handoff` 实时脉冲传递与到达到光洗、旋转加载弧、`pro_view_transition` 遮罩详情弹窗、`Tools & handoff` 折叠与持久化 `kui::input_line` 消息输入框。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Send handoff`（`4 working`）再点击 `Researcher` 弹出完整指标/工具/暂停停止/消息对话框全部验证通过。

## agent-cursors

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_cursors.rs#L1-L1520) · [K 实现](../../registry/components/agent_cursors.k) · [回归测试](../../tests/agent_cursors_test.k)
- 对齐 `Doc`/`Table` 双视图切换、顶部 4 枚彩色环形头像（Claude/Gemini/Mistral/OpenAI）、`2 suggestions $0.64 Accept all` 操作条、文档删除线/新增建议高亮及代码段流式打字与协作表格。
- 补齐 4 个悬浮暗底彩色底发光指针标签（`Writer`/`Researcher`/`Designer`/`Coder`）平滑轨迹移动、代码行实时打字、点击 `Accept all` 一键采纳及减动效快照。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Table` 切换至协作交付物表格并验证 `Researcher`/`Coder` 指针同步定位全部通过。

## agent-findings

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_findings.rs#L1-L1240) · [K 实现](../../registry/components/agent_findings.k) · [回归测试](../../tests/agent_findings_test.k)
- 对齐 4 位审计/模糊测试/形式化验证/Gas 审查智能体进度行、2×2 严重度矩阵图标、底部 `LATEST FINDINGS` 列表与 `Next check` 步进按钮及移动端精准截断布局。
- 补齐点击 `Next check` 推进全部检查进度与弹簧条动画、`pro_fold` 展开严重度详情面板、重置按钮与 `loading`/`empty` 及减动效。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Next check`（`24 of 64 checks`）并展开 `Reentrancy in withdraw()` 显示 `Critical / Vault.sol:142` 详情全部通过验证。

## agent-fleet

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_fleet.rs#L1-L1480) · [K 实现](../../registry/components/agent_fleet.k) · [回归测试](../../tests/agent_fleet_test.k)
- 对齐左栏 4 位主管智能体与右栏级联子智能体（含嵌套二级 `QA verifier`）的弧形蓝色连接线、成本/耗时指标与移动端内嵌缩进垂直列表。
- 补齐选中主管高亮与非选中主管淡出、子智能体树平滑切换、旋转 `Running` 弧、`Steps`/`Answer` 交互弹层与减动效/RAF 门控。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Support lead` 实机切换右栏 4 个客服子智能体连接树全部验证通过。

## agent-graph

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_graph.rs#L1-L1560) · [K 实现](../../registry/components/agent_graph.k) · [回归测试](../../tests/agent_graph_test.k)
- 对齐中央 `Orchestrator` 径向环境光晕、周边 5 智能体 + 6 工具 + `You` 黑色 Kense 徽标节点拓扑、黄/蓝/绿圆角正交连线与底部图例，移动端自动切换短标签（`Lead`/`Research`/`Search`/`DB`）。
- 补齐 `Send burst` 实时调用脉冲沿着连线穿梭、点击待审批节点弹出带遮罩审批对话框（`Decline`/`Approve`）、`pro_rolling_value` 统计及减动效。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Writer` 节点弹出 `Needs you` 审批弹窗（含 SLA 确认提示与 `Decline`/`Approve` 按钮）全部验证通过。

## agent-lanes

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_lanes.rs#L1-L1821) · [K 实现](../../registry/components/agent_lanes.k) · [回归测试](../../tests/agent_lanes_test.k)
- 对齐 4 条时间轴泳道、`-25m .. now` 虚线网格与蓝线、已完成/运行中（对齐 Rust `.border_1()` + `2px` 蓝色前沿描边）/待确认任务块、跨泳道虚线交接箭头与工具图标，窄屏自动将待确认操作折叠为 `Needs you` 胶囊避免按钮裁切。
- 补齐行内 `Approve`/`Reject` 审批状态实时切换与 `pro_timed_toast` 反馈、任务块悬浮暗色详情浮层（含摘要要点与 `Open run →`）、跨关联任务聚光与 RAF/减动效门控。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Approve`（`3 running` + `Approved · Publish Stripe price IDs` 提示条）再点击 `Enterprise SLA benchmarks` 展开暗色浮层全部通过验证。

## agent-ledger

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_ledger.rs#L1-L1137) · [K 实现](../../registry/components/agent_ledger.k) · [回归测试](../../tests/agent_ledger_test.k)
- 补齐动态 `depends_on` 依赖图、按 `(age_secs, idx)` 最新优先排序、前置值删除线与内缩分割线、不可逆锁标（`Irreversible`）与窄屏 `< 480px` 折行计数及图标化撤销按钮。
- 修复 `compute_undo_blast` 跳过已撤销节点（防止穿过已撤销节点误传播影响面）与前置同帧交互，补齐撤销动态删除线、`pro_rolling_value`、`pro_spring_f32` 影响面高亮与自动消失提示条。
- 实机浏览器 `1280×760`、`390×760` 与悬停并点击第 2 行 `Undo`（出现动态删除线、`1 undone`、`Redo` 按钮与 `Undid mutation` 提示条）全部验证通过。

## agent-metro-map

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_metro_map.rs#L1-L2136) · [K 实现](../../registry/components/agent_metro_map.k) · [回归测试](../../tests/agent_metro_map_test.k)
- 对齐 6 条多色 45° 精确斜率地铁线（`Planner`/`Coder`/`Writer`/`Researcher`/`QA`/`Support`）、动态网格边界、全品牌头像与 `Step trains` 真实推进算法，移除固定写死站点与步进循环。
- 补齐已过站 `pro_check_draw`、等待签收光晕与前方脉冲、真实 `advance_trains()` 滑动（`0.55s`）、线路/站点模态框内点击空白不误关与 `Escape` 关闭及 `loading`/`empty`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Step trains` 推进列车再点击 `Sign-off` 打开 `QA · GPT-5.5` 线路详情弹窗（含手绘已过站勾与 `Here` 标记）全部验证通过。

## agent-monitor

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_monitor.rs#L1-L2154) · [K 实现](../../registry/components/agent_monitor.k) · [十组回归测试](../../tests/agent_monitor_test.k)
- 补齐可折叠迷你顶栏（最新步去重、悬停无位移上浮与 `pro_popover_presence` 工具提示）、展开态 406px 卡片、等宽截断命令框、`w_pct` 比例时间条、`mx(-4)` 已完成步骤与无边框四格事实表及 `loading`/`empty`。
- 修复 `format_step_duration` 四舍五入（`1850ms → 1.9s`）与真实暂停累计时钟（暂停冻结不归零、恢复续计 6.5s 自动完结），接入 `pro_shimmer_text`/`pro_fold`/`pro_rolling_value` 与 `Return` 批准/`Escape` 关抽屉或拒绝。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Approve` 从 `Needs you` 实机切换至 `Running`（`$0.059`、流光标题 `Publishing release v3.2.0`、`Pause`/`Cancel`）全部验证通过。

## agent-overlap-map

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_overlap_map.rs#L1-L1843) · [K 实现](../../registry/components/agent_overlap_map.k) · [九组回归测试](../../tests/agent_overlap_map_test.k)
- 补齐动态多方冲突模型、`first_word_name` Emoji 剥离、实测自动宽度冲突胶囊、无边框工具标、18 段虚线低严重度三次贝塞尔连线、`< 580px` 移动端单列排布与全部解决后隐藏筛选栏。
- 补齐 `pro_pill_indicator` 筛选滑块、非相关节点 `0.28`/`0.25` 透明度弹簧淡出、模态框 `.inset_0()` 遮罩关闭与框内防误关、`Escape` 键盘关闭及 `loading`/`empty`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Needs a decision` 实机过滤为 3 条红色冲突（5 名相关协作者动态收敛）全部验证通过。

## agent-queue

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_queue.rs#L1-L2536) · [K 实现](../../registry/components/agent_queue.k) · [八组回归测试](../../tests/agent_queue_test.k)
- 对齐 6 任务默认队列与实时 `step_simulation()` 引擎（含自动完成、第 11 拍瞬时重试、第 14 拍自动限流倒计时、48 样本滚动深度与背压黄色区间），移动端堆叠排布杜绝重叠。
- 修复 `cancel_job` 不误增 `failed_total`、`+ Urgent` 无上限插队排序、`promote_job` 真正置顶、非激活泳道 `0.46` 弹簧淡出、比例 `w_pct` 工作条与 Gouraud 垂直渐变紫色深度面积图。
- 实机浏览器 `1280×760`、`390×760` 与点击 `+ Urgent`（队首插入 `VIP escalation #503`、`QUEUE 4`）再点击 `Rate limit`（切换琥珀色 `Rate limited · 5s`、`THROUGHPUT 0 /min`）全部通过验证。

## agent-recap

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_recap.rs#L1-L1579) · [K 实现](../../registry/components/agent_recap.k) · [八组回归测试](../../tests/agent_recap_test.k)
- 移除 8 条位掩码上限支持 48 条动态事件与 `Role.Status` 播报区，补齐 `140` 采样高斯峰曲线 + Gouraud 垂直渐变面积、`< 640px` 移动端单列堆叠与 `loading`/`empty`。
- 修复曲线 `0 -> 1` 揭示门控（按 `replay_ms` 推进并隐藏未揭示峰点）、修复图表峰点与下方三栏卡片双向悬停/点击聚光及暗色浮窗提示、方形 `pro_check_draw(18)` 与 `pro_timed_toast`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Approve`（卡片切换绿勾 `Approved + Undo`、顶栏更新 `4 done · 1 need you`、曲线亮起峰点浮窗与底部确认吐司）全部验证通过。

## agent-router

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_router.rs#L1-L2364) · [K 实现](../../registry/components/agent_router.k) · [十组回归测试](../../tests/agent_router_test.k)
- 对齐无外框透明顶层画布、286px 入口与路由卡、3 专家队列 + 右侧 `Human` 水平橙色升级连线与环点、动态多标签/任意专家数与移动端纵向无连线堆叠。
- 补齐真实 `1.45s` 两段式路由飞行状态机（自动由 `Routing` 落地为 `Routed` 并触发目标专家顶部 `0.95s` 渐变到达光洗）、按稳定请求 ID 重路由防 `simulate_incoming` 下标错位、双向悬停聚光与两步 `Escape`。
- 实机浏览器 `1280×760`、`390×760` 验证 1.45s 自动落地 `Billing` 光洗，并点击 `Refund for order #4821` 打开 4 路置信度评分与 `Reroute` 弹窗全部通过。

## agent-sequence

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_sequence.rs#L1-L2335) · [K 实现](../../registry/components/agent_sequence.k) · [十一组回归测试](../../tests/agent_sequence_test.k)
- 补齐 `compute_sequence_layout`（按最后匹配栏 `rfind` 合并、闭合激活栏最小高度 10px、过滤无效参与者）、`agent_ord` 配色与 `agent_pixel_cells` 像素点阵、末列自调用左翻、圆角 `PAR`/`RETRY` 框与激活栏及移动端紧凑首字母胶囊。
- 修复底层 `registry/engine/path.k` `stroke_into` 正向绕序统一，确保全部实心调用三角箭头零镂空清晰填充；补齐整行点击/悬停、回复消息联动聚光、`0.58s` 重播、完整方向键/Home/End/Return/Escape 导航与等宽多行详情卡。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Find the cause` 聚光 `Lead → Researcher` 并打开等宽多行消息卡片（`Call · PAR · Sent 0:03 · Took 6.6s`）全部验证通过。

## agent-state-machine

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_state_machine.rs#L1-L2200) · [K 实现](../../registry/components/agent_state_machine.k) · [八组回归测试](../../tests/agent_state_machine_test.k)
- 补齐 5 分支正交连线几何（含同行向后底绕 `x1 < x0` 与 `has_spine_under` 动态底部留白）、动态行列尺寸、无多余 `Step` 按钮的纯净顶栏、状态详情弹窗完整 **`tools` 工具芯片行**、`format_count` 与 `loading`/`empty`。
- 以真实停留计时替换 9s 假循环时钟、补齐 10 段弧长渐变彗尾脉冲、通用累计转移/访问次数与耗时更新、统一正向绕序实心三角箭头及弹窗内防误关与 `Escape` 关闭。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Calling tool` 打开完整状态检查器（含 `GitHub`/`Notion` 工具芯片行与 3 条可触发出口转移）全部验证通过。

## agent-steering

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_steering.rs#L1-L1651) · [K 实现](../../registry/components/agent_steering.k) · [回归测试](../../tests/agent_steering_test.k)
- 彻底移除 3 预设点击循环器，改用 `catalog.k` 允许的持久化 `kui::Editor` + `kui::input_line`（`Return` 排队下一步、`Cmd/Ctrl+Return` 立即打断、`Escape` 分级关闭/清空/失焦）与真实键帽提示；补齐 460px 卡片、裸 15px 标题星标、脉冲状态圆点、`1.85 rad` 旋转弧、每步独立持久备注（推进步骤不再清空或瞬移）。
- 补齐暂停保留累计时钟、`7.5s` `auto_tick` 自动推进、空队列与 `Done` 状态 `pro_fold` 折叠、`Chat` 模式下禁用并淡出（`0.42`）策略按钮、上方悬浮 `168px` 纵向 `Policy` 弹层与移动端 `< 400px` 紧凑两行底栏。
- 实机浏览器 `1280×760`、`390×760` 实机键入 `"Keep indexes online"` 回车排入 `QUEUED FOR THE NEXT STEP 2` 并点击 `Ask on risk` 验证上方悬浮策略菜单全部通过。

## agent-timing

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_timing.rs#L1-L1480) · [K 实现](../../registry/components/agent_timing.k) · [回归测试](../../tests/agent_timing_test.k)
- 对齐 6 条角色时间轴泳道（`You`/`Lead`/`Coder`/`Tester`/`Reviewer`/`Docs`）、时间标尺与蓝线、彩色片段条、跨泳道正交交接连线、等待指示与移动端紧凑标签。
- 补齐片段悬停/点击时间刷选竖线（实时更新 `0:14` 时间胶囊）与锚定悬浮详情卡（`Coder · Tool call · edit_file · 0:12 - 0:19 · 6.4s`）、重播动效与减动效门控。
- 实机浏览器 `1280×760`、`390×760` 与悬停点击 `edit_file` 打开悬浮卡片并联动移动时间刷选线全部通过。

## agent-trail

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_trail.rs#L1-L1320) · [K 实现](../../registry/components/agent_trail.k) · [回归测试](../../tests/agent_trail_test.k)
- 对齐垂直蓝色轨迹连接轨、步骤状态圆点与旋转进度、子工具行（文件名与 `+18 -3` 统计）、`3/5` 进度条与 `Approval` 待确认徽章及双端边距。
- 补齐点击步骤通过 `pro_fold` 平滑展开/折叠工具明细与待审批操作区（`Decline` / `✓ Approve`）、审批推进状态流转与 `loading`/`empty`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Open a pull request` 展开审批抽屉验证 `Decline`/`Approve` 按钮全部通过。

## agent-tree

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_tree.rs#L1-L1540) · [K 实现](../../registry/components/agent_tree.k) · [回归测试](../../tests/agent_tree_test.k)
- 对齐多层级树状编排画布（`Orchestrator` → `Researcher`/`Writer`/`Coder` → `Scraper`/`Analyst`/`Stripe verifier`）、正交树状连线、节点成本/耗时与折叠计数、`+ Step spend` 与移动端单列缩进树。
- 补齐折叠/展开分支过渡、`+ Step spend` 滚动累计金额与时间、点击节点弹出带遮罩审批模态框（自身成本/分支成本/耗时/琥珀提示与 `Reject`/`Approve`）与 `Escape` 关闭。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Writer` 打开暗色遮罩详情与审批弹窗全部通过。

## agent-workbench

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/agent_workbench.rs#L1-L1420) · [K 实现](../../registry/components/agent_workbench.k) · [回归测试](../../tests/agent_workbench_test.k)
- 对齐用户请求卡、中央 `Assistant` 工作卡（带实况步骤进度）、右侧 `Uploaded files` 列表与底部 `Gmail`/`Google Calendar`/`Google Drive` 全彩品牌连接卡及弯曲流动连接线，移动端单列流畅堆叠。
- 补齐连接线流动脉冲与激活高亮、点击工具卡上方弹出锚定详情浮层（权限/日历/上次触达与关闭按钮）、点击外部与 `Escape` 关闭。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Google Calendar` 弹出无遮挡悬浮详情浮层全部通过。

## approval-card

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/approval_card.rs#L1-L1280) · [K 实现](../../registry/components/approval_card.k) · [回归测试](../../tests/approval_card_test.k)
- 对齐气泡引导句、风险徽章（`Medium risk`）、彩色重叠头像堆叠、邮件摘要表与底部 `Always allow this action` 勾选框、`Deny (Esc)` / `Approve` 按钮及真实 `kui::Editor` 备注编辑支持。
- 补齐批准/拒绝后丝滑收折为已决策紧凑胶囊（`Send campaign email · Approved · Always · ↺ Undo`）与右下角 `pro_timed_toast`（`Approved & always allowed`）、快捷键 `Escape` 及撤销复位。
- 实机浏览器 `1280×760`、`390×760` 与勾选 `Always allow this action` 并点击 `Approve` 实机收折为紧凑胶囊与确认吐司全部通过。

## approval-gates

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/approval_gates.rs#L1-L1480) · [K 实现](../../registry/components/approval_gates.k) · [回归测试](../../tests/approval_gates_test.k)
- 对齐顶栏队列统计（`WAITING ON YOU`/`DECIDED`/`RUN`）、阻断审批卡（红绿代码 Diff、分页 `< 1 of 2 >`、`Full context` 折叠、`Edit`/`Reject`/`Approve`）与下方已决列表。
- 补齐点击 `Edit` 切换为真实持久 `kui::Editor`（`EDIT BEFORE APPROVING · ⌘↵ TO APPROVE`），实时编辑代码并将主按钮切换为 `Approve changes`，支持分页切门与折叠详情。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Edit` 键入 ` — grandfathered until Q4` 实时渲染光标并更新为 `Approve changes` 全部通过。

## autonomy-dial

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/autonomy_dial.rs#L1-L1190) · [K 实现](../../registry/components/autonomy_dial.k) · [回归测试](../../tests/autonomy_dial_test.k)
- 对齐 3 档自主度滑槽（`Always ask`/`If risky`/`Full auto`）、`Runs on its own` 与 `Asks you first` 双动态分组（带 `Risky`/`Destructive` 徽章与全彩应用图标）及锁标不可越权项。
- 补齐真实 `direct_touch` 滑轨拖动与点击切档、`pro_pill_indicator` 滑动胶囊与分组实时重排及空分组占位（`Nothing runs without asking`）。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Always ask` 实机将 5 项动作移至 `Asks you first (6)` 并清空自动运行组全部通过。

## away-summary

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/away_summary.rs#L1-L1260) · [K 实现](../../registry/components/away_summary.k) · [回归测试](../../tests/away_summary_test.k)
- 对齐对话气泡上下文、离线汇总卡（时长、`1 needs you · 1 failed · 6 done` 统计、带操作按钮的任务行、`Show 3 more` / `✓ Got it`）与底部真实 `kui::Editor` 回复框。
- 补齐点击 `Show 3 more` 平滑展开剩余 3 项并切换 `Show less`、行内 `Approve`/`Retry`/`View` 实时状态反馈、`Got it` 确认与真实输入发送。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Show 3 more` 展开全部 8 项任务并翻转为 `Show less` 全部通过。

## collaboration-stream

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/collaboration_stream.rs#L1-L1520) · [K 实现](../../registry/components/collaboration_stream.k) · [回归测试](../../tests/collaboration_stream_test.k)
- 对齐顶部参与者筛选条（`Everyone`/`You`/`Orchestrator`/`Researcher`/`Writer` + `Live` 状态）、消息卡片（`Handoff`/`Question for you` 徽章、附件芯片、`Details`/`Reply`/`Answer`）与底部真实 `kui::Editor` `@mention` 输入栏。
- 补齐点击 `Answer` 聚焦输入框并绑定定向回复、键入回复回车发送后标记 `✓ Answered` 并弹出 `Sent to collaboration stream` 吐司、筛选切换与详情折叠。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Answer` 键入文本发送并验证 `✓ Answered` 徽章与确认吐司全部通过。

## commit-trail

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/commit_trail.rs#L1-L1350) · [K 实现](../../registry/components/commit_trail.k) · [回归测试](../../tests/commit_trail_test.k)
- 对齐分支选择器（`main v`）、提交计数、多轨道 SVG 提交拓扑图（含合入分支弧线与 `Committing`/`Release`/`Fix` 徽章）、行内代码胶囊与真实 `clipboard` 1.8 秒复制回执。
- 补齐点击分支下拉打开锚定悬浮菜单（`main ✓`/`invoice-pdf`/`tax-rates`）、切换分支刷新拓扑、复制 SHA 与点击外部/Escape 关闭。
- 实机浏览器 `1280×760`、`390×760` 与点击 `main` 弹出悬浮分支选择器菜单全部通过。

## conflict-radar

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/conflict_radar.rs#L1-L1240) · [K 实现](../../registry/components/conflict_radar.k) · [回归测试](../../tests/conflict_radar_test.k)
- 对齐并行工作矩阵（文件列 × `Checkout`/`Stripe v2`/`Retries` 智能体列）、更改/冲突/保留图例、`2 conflicts left` 计数与底部 `Pick one implementation` 冲突裁决双卡。
- 补齐点击任意冲突文件行或底栏药丸即时切换当前裁决面板（行号、更改摘要与对应双方智能体）、点击采纳更新矩阵状态与剩余冲突计数。
- 实机浏览器 `1280×760`、`390×760` 与点击 `stripe.ts` 切换底部冲突对比卡至 `src/lib/stripe.ts L18-70`（`Stripe v2` vs `Retries`）全部通过。

## context-compaction

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/context_compaction.rs#L1-L1320) · [K 实现](../../registry/components/context_compaction.k) · [回归测试](../../tests/context_compaction_test.k)
- 对齐深色上下文配额卡、多段彩色配额条（含 `compacts at 160K` 阈值标尺与 `Near limit 82%` 警示）、分类明细行（`System prompt`/`14 tools`/对话/检索/文件）与底部 `+ Turn`/`Compact now` 按钮。
- 补齐点击 `Compact now` 真实压缩旧轮次（`164.8K -> 38.7K`、`82% -> 19%`、`saved 126.1K`），生成可展开 `Compacted summary · 5 entries` 并出现 `Reset` 按钮。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Compact now` 实机压缩至 19% 并展开摘要明细全部通过。

## context-map

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/context_map.rs#L1-L1560) · [K 实现](../../registry/components/context_map.k) · [回归测试](../../tests/context_map_test.k)
- 对齐深色矩形树图（Treemap）上下文可视化（`System prompt`/`Tool definitions`/`Project mem`/`cart.ts`/`Chat · 14 turns`/`Test run`/`Free space`）、顶栏 `+ Turn`/`Compact` 与配额读数。
- 补齐点击 `Compact` 切换至 `Before | After` 对比视图（`137.2k -> 73.7k / 37%`、`Saved 63.5K`）、悬停矩形块弹出锚定详情浮层（文件类型/占比/路径与行数）与 `Reset`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Compact` 再悬停 `cart.ts` 显示浮窗提示全部通过。

## cost-waterfall

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/cost_waterfall.rs#L1-L1620) · [K 实现](../../registry/components/cost_waterfall.k) · [回归测试](../../tests/cost_waterfall_test.k)
- 对齐深色运行成本瀑布图、顶栏 `Cost | Tokens | Live` 切换、三项汇总指标（总成本/总 Token/最高耗步）、嵌套步骤甘特时间轴与右侧 `IN`/`OUT`/`COST`/`TIME` 数值列。
- 补齐点击 `Tokens` 动态切换坐标轴标尺（`0 .. 20k .. 40k`）与最高指标读数，点击任意步骤展开行内 `PROMPT`/`RESPONSE` 折叠详情抽屉。
- 实机浏览器 `1280×760`、`390×760` 与切换 `Tokens` 并展开 `Synthesize pricing matrix` 详情抽屉全部通过。

## decision-card

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/decision_card.rs#L1-L1380) · [K 实现](../../registry/components/decision_card.k) · [回归测试](../../tests/decision_card_test.k)
- 对齐队列进度条（`< 1 / 3 > · Later`）、数字快捷键选项列表（`1..4` + `Recommended` 徽章 + `5 Other — type your own...`）与双真实持久 `kui::Editor`（自定义选项编辑框 + 底部追问指挥框）。
- 补齐点击 `Other` 激活真实编辑器、键入自定义方案并显示发送箭头、翻页切题、数字键快选与提交反馈。
- 实机浏览器 `1280×760`、`390×760` 与点击 `5 Other` 键入 `"Use NATS JetStream"` 实时渲染光标与发送按钮全部通过。

## decision-tree

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/decision_tree.rs#L1-L1620) · [K 实现](../../registry/components/decision_tree.k) · [回归测试](../../tests/decision_tree_test.k)
- 对齐三列分支决策树（事件源卡 → 1–4 级主分支 → 次级子分支）、实测边界锚定的正交连接线、`High risk`/`Agent's pick` 徽章与底部快捷键说明。
- 补齐点击 `4 Other...` 展开真实 `kui::Editor` 自定义输入卡并同步淡出其他未选分支、键入 `"Canary rollback to 5% traffic"` 激活 `✓ Confirm`、支持键盘 `1-4` 与 `F` 标记。
- 实机浏览器 `1280×760`、`390×760` 与点击 `4 Other...` 键入自定义策略并验证其余分支平滑淡出全部通过。

## delegate-board

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/delegate_board.rs#L1-L1480) · [K 实现](../../registry/components/delegate_board.k) · [回归测试](../../tests/delegate_board_test.k)
- 对齐双栏委派看板（左侧 `Unassigned` 待分派队列 + 右侧 `Researcher`/`Writer`/`Coder`/`Ops` 智能体队列与单价/预计完工时间）、`Auto` 自动分配开关与队列总价统计。
- 补齐真实跨栏拖拽委派（含预估增量成本/时间蓝色提示条与队列顺序修正）、`Auto` 切换与队列重算。
- 实机浏览器 `1280×760`、`390×760` 与拖拽 `Fix flaky checkout test` 至 `Coder`（`Unassigned 4 -> 3`、队尾入列、总价 `$2.16 -> $3.36`）全部通过。

## diff-timeline

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/diff_timeline.rs#L1-L1440) · [K 实现](../../registry/components/diff_timeline.k) · [回归测试](../../tests/diff_timeline_test.k)
- 对齐累计增删双折线图（垂直渐变填充面积 + 阶梯折线）、6 文件红绿比例变更条、底栏图例与 `Replay` 按钮。
- 补齐图表鼠标刷选/点击定位竖线与时间胶囊（`2:48`）、锚定悬浮文件差异浮层（`components/pricing-table.tsx · Added +56 | Removed -19` 与等宽代码片段）及重播动效。
- 实机浏览器 `1280×760`、`390×760` 与点击刷选 `2:48` 弹出等宽 Diff 浮层全部通过。

## fallback-chain

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/fallback_chain.rs#L1-L1460) · [K 实现](../../registry/components/fallback_chain.k) · [回归测试](../../tests/fallback_chain_test.k)
- 对齐点阵底板、`Request` → 4 模型供应商链（`Claude Sonnet 4.5`/`GPT-5.4`/`Gemini 2.5 Pro`/`DeepSeek V3`）→ `Response` 的弯曲故障转移拓扑与移动端紧凑垂直堆叠。
- 补齐实时重试尝试状态机、红/蓝动态脉冲沿转移曲线穿梭、点击故障/尝试中节点展示行内 `Restore` 操作与 `Replay` 重播。
- 实机浏览器 `1280×760`、`390×760` 与点击 `GPT-5.4` 触发行内 `Restore` 胶囊并高亮活动链路全部通过。

## fan-out-grid

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/fan_out_grid.rs#L1-L1420) · [K 实现](../../registry/components/fan_out_grid.k) · [回归测试](../../tests/fan_out_grid_test.k)
- 对齐 240 并发任务网格（绿完成/蓝运行/黄重试/红失败）、顶栏进度/成本/剩余时间与底栏统计及 `Retry 5 failed` 按钮。
- 补齐真实坐标指针命中计算、2D 方向键导航、点击单元格钉住 `252px` 悬浮详情卡（`resend.com #2 · Done · worker-12 · 977ms · $0.020 · Pinned · click cell or Esc to release`）与 `Escape` 释放。
- 实机浏览器 `1280×760`、`390×760` 与点击 `#2` 单元格钉住悬浮详情卡全部通过。

## flow-builder

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/flow_builder.rs#L1-L1950) · [K 实现](../../registry/components/flow_builder.k) · [回归测试](../../tests/flow_builder_test.k)
- 对齐自顶向下自动化流程画布、递归 `FlowArena` 与条件分支（`If / else` → `Enterprise` / `Self-serve`）、品牌步骤卡、实况状态徽章与 `Test flow`/`Stop` 控制栏。
- 补齐步间 `+` 插入菜单（模板新建步骤）、分支提级删除（branch-lift）、撤销栈（`Undo`）与逐步执行测试状态机。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Stop` 切换为 `▷ Test run` 显露全部步间 `+` 插入钮并点击选中步骤（底栏显示 `Selected signup · ⌥↑↓ reorder · ⌫ remove`）全部通过。

## handoff-swimlanes

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/handoff_swimlanes.rs#L1-L2650) · [K 实现](../../registry/components/handoff_swimlanes.k) · [回归测试](../../tests/handoff_swimlanes_test.k)
- 对齐 6 条角色泳道（`You`/`Planner`/`Coder`/`Writer`/`Reviewer`/`Vercel`）、拓扑 DAG 分列与破环算法、菱形人工审批门（`104×18` 完整无截断 `Approve deploy` 胶囊）与圆角跨泳道正交连线。
- 补齐点击节点/审批门弹出零布局跳动的锚定浮层（上下游 `From`/`To` 链路与 `Reject`/`✓ Approve`）、门控审批后动态放行下游节点与完成后显示 `Replay`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Approve deploy` 胶囊打开完整浮层并核对 `Approve deploy` 文字零截断全部通过。

## inline-diff

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/inline_diff.rs#L1-L1340) · [K 实现](../../registry/components/inline_diff.k) · [回归测试](../../tests/inline_diff_test.k)
- 对齐深色 AI 建议编辑卡、动态规划 LCS 词级差异算法（`diff_words`）、1px 删除线旧文本 + 绿底新文本高亮与底部计数/前后导航/`Reject all`/`Accept all` 工具栏。
- 补齐点击/导航定位建议时下方丝滑跟随弹出暗色操作胶囊（`✓ Accept [Y] | × Reject [N]`）、`0.38s` 采纳落地过渡与 `[Y]/[N]` 键盘快审。
- 实机浏览器 `1280×760`、`390×760` 与点击首条建议弹出锚定 `Accept Y / Reject N` 操作胶囊全部通过。

## judge-bracket

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/judge_bracket.rs#L1-L1540) · [K 实现](../../registry/components/judge_bracket.k) · [回归测试](../../tests/judge_bracket_test.k)
- 对齐 2/4/8 种子淘汰赛锦标赛树（`Quarterfinal`/`Semifinal`/`Final`）、双遍几何连线、模型对决卡与下方双栏代码 Diff 评审面板。
- 补齐点击任意轮次对阵组（如 `Quarterfinal 2`：`Row lock` vs `No retries`）实时高亮蓝框并同步切换下方双模型代码评审面板，支持晋级推进与评审状态流转。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Quarterfinal 2` 高亮对阵并切换下方对比代码面板全部通过。

## memory-graph

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/memory_graph.rs#L1-L1560) · [K 实现](../../registry/components/memory_graph.k) · [回归测试](../../tests/memory_graph_test.k)
- 对齐左栏 4 条记忆卡 → 中央 `Assistant`（含 `Gradient Floor` 背景光洗与多色应用标）→ 右栏 5 条工具来源卡的对称连线拓扑与分页示例切换，统一全彩 SVG 图标并修正 Stripe 排序。
- 补齐点击任意记忆/工具节点弹出锚定悬浮检查器（类型/召回状态/使用次数、`Use this memory` 实时开关与 `Forget` 按钮）、连线高亮与 `Escape` 关闭。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Prefers short answers` 打开悬浮记忆检查器全部通过。

## memory-panel

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/memory_panel.rs#L1-L1480) · [K 实现](../../registry/components/memory_panel.k) · [回归测试](../../tests/memory_panel_test.k)
- 对齐深色记忆管理面板、全局 `Use memory` 开关、分类标签栏（`All`/`Preferences`/`Work`/`Projects`/`People`）与搜索、暂停状态徽章、三组真实持久 `kui::Editor`（新建/行内编辑/搜索）及底部汇总。
- 补齐点击 `+ New memory` 展开真实编辑器与分类选择条、键入新记忆实时显示光标与 `Cancel`/`✓ Save`、删除后 5.5 秒定时撤销托盘（Undo tray）。
- 实机浏览器 `1280×760`、`390×760` 与点击 `+ New memory` 键入 `"Prefer pure K over FFI"` 并核对分类药丸与保存按钮全部通过。

## model-router

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/model_router.rs#L1-L1620) · [K 实现](../../registry/components/model_router.k) · [回归测试](../../tests/model_router_test.k)
- 对齐 492px 网关分流卡、34 段三次 S 形弹簧带宽丝带画布、`$/1K tokens` 滚动混合单价、`Cost`/`Balanced`/`Quality` 预设、精确 `f64` 权重归一化表格、`Fallback` 开关与 `196px` 悬浮模型选择器。
- 补齐切换预设时丝带宽度与混合成本平滑过渡、脏状态显示 `Revert` 与 `Deploy policy` 主按钮、点击发布递增策略版本并弹出 `Deployed Policy v15 to chat-prod` 自动消失吐司。
- 实机浏览器 `1280×760`、`390×760` 与切换 `Quality`（`$0.0046 -> $0.0088`、`58%/28%/8%/6%`）再点击 `Deploy policy`（`Policy v15` + 确认吐司）全部通过。

## parallel-attempts

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/parallel_attempts.rs#L1-L1280) · [K 实现](../../registry/components/parallel_attempts.k) · [回归测试](../../tests/parallel_attempts_test.k)
- 对齐深色多模型并行求解对比卡（动态 1..N 候选行、`Best`/`Using`/`Failed` 徽章、评分/耗时/成本与 `Re-run`）及下方等宽语法着色彩色补丁 Diff 面板。
- 补齐悬停行高亮胶囊、点击切换活动候选（`GPT-5` 获得 `✓ Using` 徽章并实时切换底部补丁为 `tests/checkout_webhook.rs — GPT-5`）、重跑动画与减动效。
- 实机浏览器 `1280×760`、`390×760` 与点击 `GPT-5` 实时切换 `✓ Using` 标记与底部等宽补丁内容全部通过。

## permission-request

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/permission_request.rs#L1-L1320) · [K 实现](../../registry/components/permission_request.k) · [回归测试](../../tests/permission_request_test.k)
- 对齐 3 级风险等级（Safe / Risky / Destructive，且 Destructive 禁止 `Always`）、展开式文件影响列表（含等宽 Diff 预览）、`Once`/`1 hour`/`Always` 范围滑槽与 `Deny (Esc)` / `Allow` 操作栏。
- 补齐切换范围动态更新主按钮文案与说明、批准后丝滑收折为已授权紧凑胶囊（`Always allowed · push to main · Active until revoked · Revoke`）+ 右下角吐司，支持 `Revoke` 恢复与键盘操作。
- 实机浏览器 `1280×760`、`390×760` 与切换 `Always` 并点击 `Allow always` 收折为紧凑授权条与确认吐司全部通过。

## plan-vs-actual

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/plan_vs_actual.rs#L1-L1540) · [K 实现](../../registry/components/plan_vs_actual.k) · [回归测试](../../tests/plan_vs_actual_test.k)
- 对齐响应式计划对比实际甘特图（齐平双色分段计划/实际条、超时琥珀段、`Plan 2:55`/`ETA 3:21` 竖标尺、修正计划总成本计算与移动端紧凑行）。
- 补齐悬停/点击任务行绘制紫色依赖折线（`Draft the copy → Build the layout`）、时间轴刷选与底部展开详情条（`PLANNED`/`ACTUAL / ETA`/`COST`/`DEPENDS ON`）及 `Replay` 重播。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Build the layout` 亮起紫色依赖连线并展开底部详细对比栏全部通过。

## rate-limit-planner

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/rate_limit_planner.rs#L1-L1827) · [K 实现](../../registry/components/rate_limit_planner.k) · [回归测试](../../tests/rate_limit_planner_test.k)
- 补齐完整可复用 API（`LimitHealth`/`PlannedRun`/`LoadSummary`/`compute_load_summary`/`RateLimitPlanner`、`loading`/`empty` 与动态无限增删）、响应式宽度与 390px 移动端步长刻度、`linear_gradient` 垂直渐变负荷填充与红色 `-45°` 细斜线超限填充。
- 补齐真实鼠标拖拽调时（10 分钟吸附与 `0.01s`/`0.38s` 弹簧）、图表悬停刷选准星与 `pro_popover_presence` 浮窗、泳道悬停聚光、键盘 `Left`/`Right`（±15m / Shift ±60m）与 `Delete` 移除、`pro_rolling_value`/`pro_check_draw`/悬浮 `pro_timed_toast`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Spread out` 平滑错峰重排 3 条可移动任务至 `✓ Under limit · peak 67%`（`Peak 80k · 15:50`）并弹出暗底吐司全部通过。

## reasoning-summary

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/reasoning_summary.rs#L1-L1701) · [K 实现](../../registry/components/reasoning_summary.k) · [回归测试](../../tests/reasoning_summary_test.k)
- 补齐完整公开类型与构建器（`ReasonKind`/`EffortLevel`/`ReasonStep`/`ReasonModel`/`ReasonSource`/`ReasoningSummary`）、428px 响应式卡片与比例认知条、模型首字母回退与 Steps 抽屉内 12px `pro_app_artwork` 模型标及 `fmt_tok` 百万级 `M` 格式。
- 补齐认知条/分类药丸/模型行三向悬停联动高亮、`pro_shimmer_text`、`pro_rolling_value`、`pro_check_draw`、`pro_fold` 模型与 Sources/Steps 抽屉折叠、修复间隙与 `extra > 0` 边界及 `loading`/`empty`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Claude Opus 4.6` 展开模型明细抽屉（`Anthropic · medium effort · 18.4k in · 1.9k out · $0.086`）并同步聚光认知条全部通过。

## repo-map

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/repo_map.rs#L1-L1908) · [K 实现](../../registry/components/repo_map.k) · [回归测试](../../tests/repo_map_test.k)
- 补齐多编辑记录 `RepoFile`（单文件多 `RepoEdit`）、`with_depth`/响应式 `756px` 矩形树图、`agent_avatar` 实况脉冲徽章与 22px 浮动图钉、已落定瓦片 12px `pro_check_draw` 及文件夹标题联动淡出。
- 以零布局跳动的双向悬浮 `264px` 暗色检视浮窗替换静态底框，补齐逐文件 `hop_timestamps` 自底向上填色、`routes[idx % 3]` 通用多步模拟、修复双轴最小圆角计算、悬停预览与完整方向键/`Home`/`End`/`Escape` 导航。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Step agents` 推进变更（`10 of 23 files changed`）再点击 `session.ts` 弹出不透明 `264px` 悬浮详情卡（`src/lib/session.ts · 240 LOC`）全部通过。

## response-stream

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/response_stream.rs#L1-L1546) · [K 实现](../../registry/components/response_stream.k) · [回归测试](../../tests/response_stream_test.k)
- 补齐真实 Markdown/段落/围栏代码块解析器 `parse_stream_segments`、默认状态严格对齐 Rust（`interactive_controls: false`、`chips: []`）、`540px` 卡片与 `< 380px` 移动端缩进、等宽代码块及 `shadow_xs` 对话气泡。
- 修复闪烁蓝光标内联紧随末词（不再漂移至右边缘）、修复减动效下不冻结流式输出、接入真实 `primitives/clipboard.k` 1.8s 复制回执、`Escape` 停止、多条动态 `ResponseBend`/芯片折叠与悬浮 `pro_timed_toast`。
- 实机浏览器 `1280×760`、`390×760` 实机验证流式推进穿越等宽 `ts` 代码块并保持内联光标紧随 `"Second, ramp |"` 与 Rust 像素对齐全部通过。

## review-center

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/review_center.rs#L1-L3266) · [K 实现](../../registry/components/review_center.k) · [回归测试](../../tests/review_center_test.k)
- 补齐完整双栏高通量审查工作台（桌面 `296px` 风险排序队列 + `564px` 双滚动舞台、`< 640px` 堆叠与 `< 440px` 紧凑断点）、`High risk` 标签、全部多项存疑标记（`1/2 flagged`）、第 2 来源 `queue/worker.ts`、仅着重 `"28m"` 与 SLA `>= 23` 琥珀阈值。
- 彻底替换假编辑框，接入真实持久多行 `kui::Editor` + `primitives/clipboard.k`（按当前项 `editable_seed` 初始化并支持 `⌘↵` 保存批准与 `Esc` 取消）、多级 LIFO 撤销栈、`StampGhost` 360ms 盖章退场与全套单键快捷键（`A/E/R/1..4/S/J/K/F/Z`）。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Edit` 打开真实多行编辑器并键入 `" // verified"` 实时切换 `✓ Save & approve` / `Cancel` 全部通过。

## root-cause-tree

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/root_cause_tree.rs#L1-L2009) · [K 实现](../../registry/components/root_cause_tree.k) · [回归测试](../../tests/root_cause_tree_test.k)
- 补齐通用递归 Arena OR/AND 因果故障树评估与布局、对齐默认 `demo_step = 0`（`Investigating`）、`720px` 桌面树图与 `< 580px` 窄屏缩进列表、真实 Stripe/GitHub `pro_app_artwork`（排除态 `0.55` 退化图标）、多文件芯片与完整 4 行等宽折行 Diff。
- 补齐圆角 `pro_connector_pulse`（8px 圆角 + 上行高亮彗尾 + 排除虚线）、关联因果链悬停聚光弹簧、`Escape` 清除选中、悬浮 `pro_timed_toast`、`loading`/`empty` 及准确中文计数（`12 项中 4 项失败`）。
- 实机浏览器 `1280×760`、`390×760` 与连续点击 `Step check` 排除 `Stripe errors`/`Stale fixtures`、点亮 `Coupon ignored → Sent as amount` 并展开完整 4 行等宽 Diff 全部通过。

## run-controls

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/run_controls.rs#L1-L1846) · [K 实现](../../registry/components/run_controls.k) · [回归测试](../../tests/run_controls_test.k)
- 彻底替换静态假输入框，接入真实 `kui::Editor` + `primitives/clipboard.k`（运行中回车实时纠偏、`⌥↵` 入队、空闲态发送新轮、执行排队消息使用其真实文案），补齐 `520px` 卡片、`< 420px` 移动端紧凑底栏与 `340px` 滚动日志区。
- 补齐紧随末词的内联 7×14 块状光标及 Stopped/Error 2×14 截断竖标、零高度跳动 `.overlay()` 权限悬浮菜单（`Ask first` / `Auto edits` / `Full access`）、`Chat | Act` `pro_pill_indicator` 与方向键切换、`Escape` 停流及减动效继续流式推进。
- 实机浏览器 `1280×760`、`390×760` 与点击真实输入框键入 `"Add a pastry stop in Belem"` 回车即时在流式正文内联注入蓝色纠偏胶囊全部通过。

## running-now

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/running_now.rs#L1-L1276) · [K 实现](../../registry/components/running_now.k) · [回归测试](../../tests/running_now_test.k)
- 补齐完整动态任务 API（移除 5 项位图上限）、`RunningNowAlign.Start/End`、`header_chrome` 开关、`< 380px` 超窄屏胶囊压缩（`3 · 1 ^`）与 `292px` 滚动列表、28px 触发药丸与 8px 空心指示环、全完成态 `"No tasks running"` 及单复数 `"needs you"/"need you"`。
- 补齐 15px `pro_progress_ring`（0.34s 弹簧）、`pro_popover_presence` 与 `404↔64` 舞台弹簧、`pro_fold` 子步骤、`any_done` 才显 Reset、减动效下仍推进 `live_tick` 与吐司到期及完整键盘 `Up`/`Down`/`Return`/`Escape` 导航。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Refund review` 的 `Open` 实机推进至 `2/3 · Issue stripe credit` 并刷新顶栏胶囊为 `3 running ^` 全部通过。

## scheduled-runs

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/scheduled_runs.rs#L1-L2050) · [K 实现](../../registry/components/scheduled_runs.k) · [回归测试](../../tests/scheduled_runs_test.k)
- 补齐任意 `days × sessions` 动态装箱算法 `plan_week`、修正正反单元格底色（未来 `well_bg` / 过去透明）、边框胶囊日头（`TUE 27 / WED 28 / THU 29`）、满宽 `-45°` 禁用斜线画布、左侧 `220×510` 滚动栈、详情副标题与 `{where_s}` 拆分检视栏及精确 Rust 示例任务（无第 4 次点击重置 Bug）。
- 修复 `can_drop` 容量判据（`cap - used >= min_piece`）与单元格点击前置守卫（杜绝向满格/过去格投放），补齐 `dx=-16, dy=-5` 封顶 `0.45s` 交错飞入、目标格悬停蓝光、切手动无冗余吐司及 `pro_timed_toast`。
- 实机浏览器 `1280×760`、`390×760` 核对落定后 9 卡满不透明度与 Rust 一致，并点击 `Manual` + `Add task` 实机退回 8 项至左侧滚动栈且入队 `"Harden webhook signature check (35%)"` 吐司全部通过。

## tool-access-map

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/tool_access_map.rs#L1-L2362) · [K 实现](../../registry/components/tool_access_map.k) · [回归测试](../../tests/tool_access_map_test.k)
- 统一左右 9 枚工具卡为对称 `46px` 高 / `58px` 步距（连线严格对准卡片中心）、补齐 `Last call` / 旋转 `Running` / 红色 `Failed` / `{n} ×` 徽章与 `< 540px` 移动端纵向堆叠，修正圆角 `pro_connector_pulse` 彗尾方向为 **Hub → Tool** 且无权限侧呈现关闭态。
- 在调用详情抽屉接入真实多行 `kui::Editor` + `primitives/clipboard.k`（`INPUT (EDITABLE)`、`Reset`、`Run modified`、`⌘↵`），并修复 5 项严重缺陷：返回不清空重放记录、重放克隆当前选中调用而非 `#0`、打开工具默认选中最新调用、减动效立即完结重放、单数 `"1 call"`。
- 实机浏览器 `1280×760`、`390×760` 与点击 `GitHub` 打开完整调用抽屉（自动选中最新 `520ms` `@ 0:34`、展示真实可编辑输入区与 `OUTPUT` / `▷ Replay`）全部通过。

## trace-waterfall

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/trace_waterfall.rs#L1-L2637) · [K 实现](../../registry/components/trace_waterfall.k) · [回归测试](../../tests/trace_waterfall_test.k)
- 彻底移除写死 11 跨度与固定统计，实现通用 3 遍动态追踪树汇总（动态计算总耗时/费用/Token/最慢节点/折叠子节点微标），并补齐 `< 560px` 堆叠 + 3×2 指标折行与 `< 360px` 紧凑断点。
- 修复横轴与条形对齐缺陷：将耗时/费用/Token 标注及 `15px` `SLOWEST` 胶囊内联渲染于共享测量宽度的时间轴轨道内，整行悬停包含缩进箭头，补齐 18px 水平渐变条端辉光、带卡片描边顶点的 `now` 线、`span.model` 与条件 I/O 列、`>= 60s` 与 `$0.0020` 格式及完整键盘折叠导航。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Tokens` 切换 Token 视图核对全部条形与 `SLOWEST` 胶囊沿 `0s..12s` 横轴严格齐平全部通过。

## voice-session

- [Rust 实现](https://github.com/kense-labs/KUI/blob/1bc549e/registry/src/components/voice_session.rs#L1-L1798) · [K 实现](../../registry/components/voice_session.k) · [回归测试](../../tests/voice_session_test.k)
- 对齐 `480px` 卡片与 `< 400px` 移动端紧凑模式（隐藏副标题、左侧 22px 纯图标、隐藏 `"voice to voice"` 与底栏图标），以零布局跳动 `.overlay()` 浮层替换内联设置菜单（`210px`）与反色静音间隔提示框（`186px`），并将静音徽章与预算竖线改为精确比例定位。
- 以真实 52 格 90ms 滚动环形缓冲波形与 `find_silence_gap` 替换静态假波形，彻底修复暂停重置 `01:39` 与恢复时钟跳变、修复打断写死 7 词，补齐减动效继续推进 90ms 采样与吐司到期、双级 `Escape` 及 `200..=3000ms` 预算钳位。
- 实机浏览器 `1280×760`、`390×760` 与点击 `Barge in` 实机切换至 `Turn 6 · Thinking` 并保留已播报词数与内联 `Interrupted` 标记全部通过。
