# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 22 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 372 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；含 Wave 56.52 英雄特训营/装备锁 4 锚点 `btn_hero_drill_camp_entry` / `hero_drill_screen_marker` / `btn_hero_drill_empty_plus` / `hero_detail_tab_equip_locked`、Wave 56.51 野外野兽/自动狩猎 2 锚点、Wave 56.50 联盟领地/仓库 4 锚点、Wave 56.49 游荡商人 `M.STORE` 3 锚点与 P0 收紧 `modal_exit_game_cancel_orange` (`sim=92, minScore=0.98`, 0/500 FP)、16:9 快捷队列与 Tab 3「日常」竞技场红点自门控 + SLG `进攻阵容配置` / Row 5 低战力 `M.ARENA` 9 锚点、16:9/720p 无刘海常规活动 4 锚点、收紧 `btn_prereq_goto_blue` (`y1=2000`)、无刘海科研所与联盟中心/4 子页 16:9 静态标头、换盟推荐弹窗关 X、医务所 `M.HOSPITAL` 与灯塔情报锚点）
│   ├── common_nav.lua                 # 全局打断（P0 确认退出游戏左橙「取消」拦截含 1 轮 `dismiss_settle` 防连点护栏 + Wave 56.49 P0 `ISS-52d06449` 严禁在加速/升级/钻石弹窗上触发并记录 `speedupOverflowDismisses`、断网重连、P0 加载/重连启动页纯心跳等待、首次充值赠送/里程碑现金礼包/储值中心 P0 逃逸、不活跃换盟推荐 `温馨提示` P0 关 X 拦截、问卷调查红缎带 X 关闭、16:9 剧情跳过、暴风雪/新解锁/活动/升级祝贺/探险战败退出）与通用返回/导航（含 `isStoreScreen`、`isArenaScreen`、`isHospitalScreen`、`isQuickQueueOpen`、`chapter_dialog_close` 严排明屏 HUD 等）
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.47 Col 0 Leaf-First `ISS-cd8f0967`：统一开关抽屉 `openDrawer`/`closeDrawer`、三标签切换 `switchTab("city"|"wilderness"|"daily")`、城市/野外/日常结构化队列快照读取 `readCitySnapshot`/`readWildernessSnapshot`/`readDailySnapshot`、带 `{ commit = true }` 与 `>=24px` 禁雇佣第 2 队列硬隔离的安全跳转 `jumpToQueueRow`，内置 `soloModule="queue"` 三段式归位单测驱动；`mod_arena`、`shared_accel` 与 `mod_gather` 已接入复用）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语（Wave 56.43 Col 0 Leaf-First `ISS-d447b25b`：统一 `slg_formation` SLG 进攻阵容配置 / `hero_pick` 5 英雄小队设置 / `march_deploy` 出征识别 `detectMode`、一键上阵/均衡与 `dryCommit`/`captureEvidence` 预演提交 `stepDeployAndCommit`、无残留退屏 `exitFormation`，以及 `soloModule="formation"` 专属 PR #48 三段式归位单测驱动 `registerSoloTestFlow`；零消费）
│   ├── shared_march.lua               # S7 通用野外行军、免费体力罐头与集结派兵共享原语（Wave 56.48 Col 0 Leaf-First 10/10 共享叶子收官 `ISS-a9ff65cc`：组合 `shared_formation` 与 `shared_queue`，统一野外行军出征 `stepMarchDeploy`（全出征与免费体力罐头 `tryFreeStaminaCan` 均带 `{ commit = true }` + `captureEvidence("march_before_commit")` 支持 PR #48 `dryCommit`，严禁钻买体力/钻加速行军/召回令且强制 `>=24px` 安全距）、野外搜索与集结加入 `stepRallyJoinOrSearch`、`exitToCity`，内置 `soloModule="march"` 三段式归位单测驱动；`mod_gather` 已接入复用）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语（Wave 56.46 Col 0 Leaf-First `ISS-c957a416`：P0 严格正白名单 fail-closed 只点免费蓝「使用」`btn_speedup_use_blue` 并带 `{ commit = true }` + `captureEvidence("accel_before_commit")` 支持 PR #48 `dryCommit`，几何与动态双防 `>=24px` 远离左下黄「立即完成 💎」/「购买并使用」，无免费券即刻发 `accel_no_free_coupons` 写冷却优雅关窗，内置 `soloModule="accel"` 三段式归位单测驱动；`mod_city_ops` 已接入复用）
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语（Wave 56.44 Col 0 Leaf-First `ISS-8da85b0b`：配置化扫描免费绿「领取」与发光宝箱 + 跨分辨率 20:9/16:9/720p 红点切页、所有不可逆领取带 `{ commit = true }` 支持 PR #48 `dryCommit` 与 `captureEvidence`、硬拦截付费战令右列/`US$`/钻石禁区且保证 `>=24px` 安全距，内置 `soloModule="event_claim"` 三段式归位单测驱动 `registerSoloTestFlow`；`mod_daily.registerEventsFlow` 已接入复用）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语（Wave 56.45 Col 0 Leaf-First `ISS-c0330fb1`：P0 严格正白名单 fail-closed 货币校验 `verifySlotCurrency` 只花免费/指定非钻代币如银蓝联盟币 `btn_alliance_shop_buy_coin`，硬禁钻石/`US$`/霜星/右上 `+` 且强制 `>=24px` 安全距，全部购买与 0 钻免费刷新 `tryFreeRefresh` 均带 `{ commit = true }` + `captureEvidence("shop_before_commit")` 支持 PR #48 `dryCommit` 视觉复核，内置 `soloModule="shop"` 三段式归位单测驱动；`mod_alliance` 与 `mod_store` 已接入复用）
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（支持 `rt.getSoloModule()` 十大三段式归位单测 `formation`/`event_claim`/`shop`/`accel`/`queue`/`march`/`store`/`alliance`/`gather`/`hero_equip` 与 `allowFurnace`/`allowStore`/`allowHeroEquip` 开关；含 Wave 56.52 `hero` 满级空访指数退避 `900->1800->3600s` 与 `hero_equip_resume`）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.50 Phase 2 #2 `ISS-3cedd887`：自 `mod_daily` 抽离独立并深化，串联联盟宝箱/零钻联盟科技右侧蓝钮捐献/全员一键互助/领地仓库 `allianceterritory` 每日免费领取 (`{ commit = true }`, 12h 冷却)/复用 `S10_shop` 联盟商店，无盟时安全自动申请推荐活跃盟 (`alliance_apply_sent`, `>=30m` 冷却，P0 严禁「建立联盟」耗钻)；内置 `soloModule="alliance"` 三段式归位单测驱动）
│   ├── mod_gather.lua                 # M_gather 独立野外采集与打野模块（Wave 56.51 Phase 2 #3 `ISS-8a2498cc`：自 `mod_city_ops` 抽离独立并组合 `shared_march` + `shared_queue`，支持稀缺资源优先四矿连发、`野兽` 狩猎 (`world_search_tab_beast` / `world_beast_hunt_dispatched`) 与 Lv.14 `自动狩猎` 入口感知 (`btn_world_auto_hunt_entry`)，全出征带 `{ commit = true }`，严禁钻买体力/召回/高级迁城；内置 `soloModule="gather"` 三段式归位单测驱动）
│   ├── mod_hero_equip.lua             # M_hero 英雄特训营共鸣与英雄装备深化模块（Wave 56.52 Phase 2 #4 `ISS-1ab453ba`：仅分配第 1 排已解锁免费白色 `+` 槽位 `btn_hero_drill_empty_plus` (`{ commit = true }`, `y=2320..2530` 严禁下排锁定挂锁付费槽) 与 Lv.15+ 装备穿戴强化及前 15 本锁检测 `hero_detail_tab_equip_locked`，长冷却 `>=4h`，内置 `soloModule="hero_equip"` 三段式归位单测驱动；P0 严禁 0 钥匙钻抽/升星基金/钻清冷却）
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先（Pre-QQ 优先点温度标牌回炉 + Wave 56.51 `ISS-497c2f24` 720p 快捷队列城镇页回切 + 闲置建队空加速即刻发 `furnace_climb_queue_busy` 让出 + 加速溢出撤回熔断）、快捷队列、幸存者抵达接纳、野外采集兼容重导出（主体已独立至 `mod_gather.lua`）、领主指令、按需零钻批量补货与队列加速（复用 `shared_accel`）
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.40 P4 Pilot `ISS-c46e8c68`：主城伤兵气泡/子页恢复 → `快速选择` → 免费蓝色 `治疗` → 自动回城顺手点免费联盟互助气泡；零伤兵指数退避 `600→1200→1800s`、治疗中忙态保护、缺货零钻批量补货/唤醒采集；P0 严禁点击黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.42–43 `ISS-e08d9c03` + `S6_formation`：左侧快捷队列 Tab 3「日常」红点自门控直达 `ArenaMainPanel` → 跳过首访对话/强制防守 → 挑底部第 5/4 行低战力对手 → 复用 `shared_formation` 双兼容 SLG `进攻阵容配置` 蓝「开始战斗」与 5 英雄布阵且支持 `dryCommit` 预演，单趟限 `<=2` 场；`0/5` 或未解锁直锁 `>=6h`；P0 严禁点 `BtnShop`、`+` 与刷新）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.49 Phase 2 #1 `ISS-6ab1341b`：组合 `shared_shop`，仅兑换正白名单可负担基础资源槽位 `store_vendor_price_meat_safe` 与严格绿底 `免费刷新` `btn_store_vendor_free_refresh`，全不可逆点击带 `{ commit = true }` + `captureEvidence("store_before_commit")` 每次落指后重扫防新刷钻石槽误触，长冷却 `>=4h`，内置 `soloModule="store"` 三段式归位单测驱动；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/章节任务领取（慢速 720p `waitTicks>=9` 450ms 节流 + `chapter_header_title` 双按钮领取）、VIP、邮件多标签红点巡检（`bag_screen_marker` 误判硬隔离 + `mail_empty_visit_backoff` 防待机循环）、联盟中心兼容重导出（主体已独立至 `mod_alliance.lua`）、常规活动/丰收与欢宴/红包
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
    ├── whiteout-autoloop/             # v1.50.52 — 主力「自循环」自包含脚本（script.lua + manifest.json）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.52`，内嵌 `gmRuntime v2.6.0`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `drafts/*/entry.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线**：严格不点击任何消耗钻石或现金的按钮（建造加速/二队雇佣/资源购买/商店付费项均通过显式锚点与护栏隔离，储值中心 P0 即时返回退出）。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.4.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败冷却、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning）。
