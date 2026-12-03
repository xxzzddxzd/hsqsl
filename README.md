# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 18 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 359 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；含 16:9 快捷队列与 Tab 3「日常」竞技场红点自门控 + SLG `进攻阵容配置` / Row 5 低战力 `M.ARENA` 9 锚点、16:9/720p 无刘海常规活动 `events_regular_screen_header_16x9` / `btn_event_claim_green_16x9` / `event_tab_inactive_red_dot_16x9` / `signal_hud_events_regular_red_16x9` 4 锚点、收紧 `btn_prereq_goto_blue` (`y1=2000, strictRegion=true`) 隔离 720p 建筑顶栏 `返回` (`ISS-9253d345`)、无刘海科研所与联盟中心/4 子页 16:9 静态标头、换盟推荐弹窗关 X、多兵营底部标签页训练/进度条（`y1=2150` 严隔离升级弹窗）、极寒温度标牌 `hud_temp_badge_blizzard`、红点门控零消费英雄故事子路径、3 标签英雄详情与 `bottom_right` 翻页零漂移对齐、医务所伤兵免费治疗 `M.HOSPITAL` 锚点组、幸存者抵达接纳与防吐司遮挡灯塔情报锚点）
│   ├── common_nav.lua                 # 全局打断（P0 确认退出游戏左橙「取消」拦截含 1 轮 `dismiss_settle` 防连点护栏、断网重连、P0 加载/重连启动页 `game_loading_splash_logo` 纯心跳等待与 70s `gameplayHits` 分流让出/卡死显式告警、首次充值赠送/里程碑现金礼包/储值中心 P0 逃逸、不活跃换盟推荐 `温馨提示` P0 关 X 拦截绝不误点绿「加入」、问卷调查红缎带 X 关闭、16:9 剧情跳过、暴风雪弹窗、新解锁、活动弹窗、升级祝贺、探险战败退出）与通用返回/导航（含四方向强制教程手势 dl/dr/down/ul 解堵及竞技场零消费 `防守`/`保存` 强制教程直通、高危关窗 X / 返回箭头与硬件 `key("back")` 双向 1 轮 `dismiss_settle` + `chapter_dialog_close` 严排 `onCityOrWorldHud` 防 720p 野外误触 `超值活动` (`ISS-22f2b1aa`) + 暗屏关窗 X 隔离明屏主城/野外 HUD + `maxTries=2` 防循环 + 仅主城清 `clearDismissGuards` + 野外 `hud_city_btn`→`key("back")` 脱困 + `isQuickQueueOpen` 含 `日常` 页与野外锚点叶子隔离 + 跨分辨率 `isArenaScreen` 跨字体横幅识页并隔离野外 `出征` + 联盟子页检测器 + 医务所界面隔离 `isHospitalScreen` + 英雄故事弹窗关 X、15s `lastWorldSwitchTs` 野外未解锁捕锁 600s、家具抽屉隔离、安全雪地退抽屉 `(520,460)`）
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.47 Col 0 Leaf-First `ISS-cd8f0967`：统一开关抽屉 `openDrawer`/`closeDrawer`、三标签切换 `switchTab("city"|"wilderness"|"daily")`、城市/野外/日常结构化队列快照读取 `readCitySnapshot`/`readWildernessSnapshot`/`readDailySnapshot`、带 `{ commit = true }` 与 `>=24px` 禁雇佣第 2 队列硬隔离的安全跳转 `jumpToQueueRow`，内置 `soloModule="queue"` 三段式归位单测驱动；`mod_arena` 与 `shared_accel` 已接入复用）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语（Wave 56.43 Col 0 Leaf-First `ISS-d447b25b`：统一 `slg_formation` SLG 进攻阵容配置 / `hero_pick` 5 英雄小队设置 / `march_deploy` 出征识别 `detectMode`、一键上阵/均衡与 `dryCommit`/`captureEvidence` 预演提交 `stepDeployAndCommit`、无残留退屏 `exitFormation`，以及 `soloModule="formation"` 专属 PR #48 三段式归位单测驱动 `registerSoloTestFlow`；零消费）
│   ├── shared_march.lua               # S7 通用野外行军、免费体力罐头与集结派兵共享原语（Wave 56.48 Col 0 Leaf-First 10/10 共享叶子收官 `ISS-a9ff65cc`：组合 `shared_formation` 与 `shared_queue`，统一野外行军出征 `stepMarchDeploy`（全出征与免费体力罐头 `tryFreeStaminaCan` 均带 `{ commit = true }` + `captureEvidence("march_before_commit")` 支持 PR #48 `dryCommit`，严禁钻买体力/钻加速行军/召回令且强制 `>=24px` 安全距）、野外搜索与集结加入 `stepRallyJoinOrSearch`、`exitToCity`，内置 `soloModule="march"` 三段式归位单测驱动；`mod_city_ops` `registerWorldGatherFlow` 已接入复用）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语（Wave 56.46 Col 0 Leaf-First `ISS-c957a416`：P0 严格正白名单 fail-closed 只点免费蓝「使用」`btn_speedup_use_blue` 并带 `{ commit = true }` + `captureEvidence("accel_before_commit")` 支持 PR #48 `dryCommit`，几何与动态双防 `>=24px` 远离左下黄「立即完成 💎」/「购买并使用」，无免费券即刻发 `accel_no_free_coupons` 写冷却优雅关窗，内置 `soloModule="accel"` 三段式归位单测驱动；`mod_city_ops` 已接入复用）
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费里程碑领奖原语（Wave 56.44 Col 0 Leaf-First `ISS-8da85b0b`：配置化扫描免费绿「领取」与发光宝箱 + 跨分辨率 20:9/16:9/720p 红点切页、所有不可逆领取带 `{ commit = true }` 支持 PR #48 `dryCommit` 与 `captureEvidence`、硬拦截付费战令右列/`US$`/钻石禁区且保证 `>=24px` 安全距，内置 `soloModule="event_claim"` 三段式归位单测驱动 `registerSoloTestFlow`；`mod_daily.registerEventsFlow` 已接入复用）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语（Wave 56.45 Col 0 Leaf-First `ISS-c0330fb1`：P0 严格正白名单 fail-closed 货币校验 `verifySlotCurrency` 只花免费/指定非钻代币如银蓝联盟币 `btn_alliance_shop_buy_coin`，硬禁钻石/`US$`/霜星/右上 `+` 且强制 `>=24px` 安全距，全部购买与 0 钻免费刷新 `tryFreeRefresh` 均带 `{ commit = true }` + `captureEvidence("shop_before_commit")` 支持 PR #48 `dryCommit` 视觉复核，内置 `soloModule="shop"` 三段式归位单测驱动；`mod_daily.registerAllianceFlow` 联盟商店已接入复用）
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（根据屏幕实时可办事项、探险实时战斗/胜利页与竞技场 `防守→一键上阵→保存` 强制教程自动路由；支持 `rt.getSoloModule()` 单模块 QA 隔离（含 `soloModule="formation"` / `"event_claim"` / `"shop"` / `"accel"` / `"queue"` / `"march"` 六大共享叶子三段式归位单测）与 `allowFurnace` 别名；含 `research_screen_handoff` 锁态升级 `guide` 指数退避 (`ISS-59b89693`)、建设/训兵/医务所缺货即刻唤醒定向野外采集 `shortage_wake_gather`、保守信号触发医务所免费治疗、跨分辨率常规活动巡检、低优先级每日竞技场主动清扫与 `arena_resume`、`barracks_resume`/`hero_resume` 隔离 F9 建造里程碑页与 `dispatchTo` 停滞缓冲重置、全模块严格空访指数退避门控、默认禁用主动进背包 `allowBag=false`、未知子界面逃逸、施工忙 `guide_resume` 门控与全冷却优雅收尾）
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先（Pre-QQ 优先点温度标牌 `hud_temp_badge`/`frost`/`blizzard` 回炉且雪地滑屏严格 `<=2` 次防停滞 + Wave 56.47 `ISS-7352564c`/`ISS-b35a1e14` 闲置建队空加速关窗/跳转上限即刻 `furnace_climb_speedup_empty_yield` 让出杜绝周期-4 振荡）、快捷队列（兼容 2+ 兵营底部标签页上移布局 + 训兵后校验/补货/忙态遥测）、零消费幸存者抵达接纳与空岗自动分配、四队连发野外采集、野兽搜索前置 `-` 自动降级、领主指令单趟多发、按需资源不足左侧零钻批量补货、队列加速（复用 `shared_accel` 严守 0 钻石）、<6m 免费完成、联盟帮助与建筑弹窗
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.40 P4 Pilot `ISS-c46e8c68`：主城伤兵气泡/子页恢复 → `快速选择` → 免费蓝色 `治疗` → 自动回城顺手点免费联盟互助气泡；零伤兵指数退避 `600→1200→1800s`、治疗中忙态保护、缺货零钻批量补货/唤醒采集；P0 严禁点击黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.42–43 `ISS-e08d9c03` + `S6_formation`：左侧快捷队列 Tab 3「日常」红点自门控直达 `ArenaMainPanel` → 跳过首访对话/强制防守 → 挑底部第 5/4 行低战力对手 → 复用 `shared_formation` 双兼容 SLG `进攻阵容配置` 蓝「开始战斗」与 5 英雄布阵且支持 `dryCommit` 预演，单趟限 `<=2` 场；`0/5` 或未解锁直锁 `>=6h`；P0 严禁点 `BtnShop`、`+` 与刷新）
│   ├── mod_daily.lua                  # 每日任务/章节任务领取（慢速 720p `waitTicks>=9` 450ms 节流 + `chapter_header_title` 双按钮领取）、VIP、邮件多标签红点巡检（`bag_screen_marker` 误判硬隔离 + `mail_empty_visit_backoff` 防待机循环）、联盟中心四卡跨分辨率识别（`top_right`/`top_left` + 4 子页 `*_16x9` 静态标头 + `盟友赠礼`↔`战利品宝箱` 双向切页零消费领取 + Wave 56.43 `ISS-b9e30fc3` 商店/宝箱/科技/互助返回经 `nav.tapBackArrowOrKey` 升级硬件返回键并完结转 `sExit`）、常规活动/丰收与欢宴/红包
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（含 720p 建筑顶栏 `升级` 2 拍静默等待、升级弹窗无响应即刻关 `modal_upgrade_close_x` 让出防 6 轮空转、野外任务 1 拍卡片静默等待与空返 `world_returned_city` 退避分离、分栏升级页直通升级、`获取更多` 空退即时关窗让出与建造加速弹窗零消耗即时闭环）与 Day-0 流程
│   ├── mod_intel.lua                  # 灯塔情报（防吐司遮挡 `modal_intel_card_header_720p` + 720p/1440p 双 CTA、`pinOpenSettleTicks<5`、`intel_world_card_wait<6` 防跳野外后漏单、城镇 `hud_world_btn_intel` 误触隔离、`sExit` 暗背景+返回键脱困）
│   ├── mod_research.lua               # 学院研究（16:9 快捷队列全对齐 + 锚点相对 `发展`/`经济`/`战斗` 切页 + 视觉扫描非 MAX 可研节点 + 滚动 + 零钻批量补货 + 联盟互助 + 免费加速 + 前置跳转重定位）
│   ├── mod_hero.lua                   # 英雄招募（跨切片持久化 `hero_recruit` 冷却防重复空进 + 兼容特训营双布局/免费/银金单多抽 + 可招募碎片解锁）、720p/1440p 升级/升星/技能（兼容 2/3 标签页 `hero_detail_tab_attr_3tab` + 放宽 `hero_detail_tab_skill_red`）、红点门控零消费英雄故事 `btn_hero_story_red`→多章节免费 100💎 宝箱领取→关 `×` 与 `bottom_right` 跨分辨率零漂移翻页
│   └── mod_exploration.lua            # 探险推图（复用 `shared_formation` 布阵/开战并支持 `dryCommit` 预演 + 720p 挂机箱 1 拍渲染等待与迟到弹窗接管、`deployHubLagTicks<4` 兼容慢速 720p、实时战斗临界区心跳、战后动画安全跳帧与战败 300s 冷却锁）与挂机收益领取
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.5.0 + 全部模块）
    ├── whiteout-autoloop/             # v1.50.48 — 主力「自循环」自包含脚本（script.lua + manifest.json）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.48`，内嵌 `gmRuntime v2.6.0`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `drafts/*/entry.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线**：严格不点击任何消耗钻石或现金的按钮（建造加速/二队雇佣/资源购买/商店付费项均通过显式锚点与护栏隔离，储值中心 P0 即时返回退出）。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.4.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败冷却、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning）。
