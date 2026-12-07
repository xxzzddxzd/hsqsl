# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── gmide.conditions.json              # Wave 50/51 声明式模块执行条件与参数化输入策略（L0 保存 `63d0fe46a28c1368` / Wave 52 实时编译 `policyHash: d41f386e2481422a`：`alliance.tech_donate` OCR >= 20 + 6h 冷却、`world_gather` 300s 冷却 + `targetMineLevel`、`exploration` 6h 挂机箱 + 900s 冷却 + `allowStagePush`、`hero_hall_and_recruit` 600s 冷却 + `minKeysToRecruit`、`quick_troops_and_barracks.targetTroopTier`，打包时自动编译内嵌至 `_G.GM_MODULE_POLICY`）
├── gmide.economy.json                 # Wave 46 声明式游戏经济与消耗品策略图谱（P0 现金/霜星/钻石永久硬锁 + 用户 Dashboard Tab 6 规则，打包时自动编译内嵌至 `_G.GM_ECONOMY_POLICY`）
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 32 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 426 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；含 Wave 56.74 `ISS-c58e484d` 3 标签页英雄详情激活态 `技能` 红点 `hero_detail_tab_skill_active_red_3tab` 2/2 TP score=1.00 全量 1,137 图 0.00% FP；Wave 56.73 `ISS-85b2b1a2` `modal_get_more_header` 15/15 TP 0% FP、`ISS-db1e1385` `research_node_unmaxed` 35/35 TP 0% FP 与 `ISS-bf9d4650` `btn_intel_goto_view_blue` `y2=2400` 0% FP）
│   ├── common_nav.lua                 # 全局打断与通用返回/导航 + Wave 56.57 (`ISS-d8736dfa`) `gmEngine 1.4.0` Clean-VM 磁盘持久化 (`nav.persistGet/Set/Delete/All`，全仓 `crossSliceGlobalCount = 0`) + Wave 56.71 P0 `dismissModalCloseX` 主城/野外右上付费栏拒点护盾 (`modal_close_paid_rail_blocked`) 与 `tutorial_hand_up`/`tutorial_hand_ur` 零消费守卫解阻塞
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（`mod_arena`、`shared_accel`、`mod_gather`、`mod_bank_embassy` 与 `mod_accel_ops` 已接入复用）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语
│   ├── shared_march.lua               # S7 通用野外行军、免费体力罐头与集结派兵共享原语
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（Wave 56.74 动态接入 `rt.getModulePolicy` 驱动 `exploration`/`world_gather`/`hero_hall_and_recruit`/`quick_troops_and_barracks` 开关与持久化冷却 + 一次性 `wave5674_hero_skills_migrated` 清旧空退避 + 接入 `soloModule="hero"`/`"exploration"`；支持 `rt.getSoloModule()` 二十五大三段式归位与参数化单测）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.74 接入 Wave 51 `alliance.tech_donate` OCR>=20 + 6h `21600s` 蓄满冷却与 `chest`/`help` 动态策略冷却；保留五子项独立门控与标准 `rt.enterSubflow`/`rt.exitSubflow`）
│   ├── mod_gather.lua                 # M_gather 独立野外采集与打野模块（Wave 56.74 接入 `world_gather.cooldownSec` `300s` 至行军满队列/忙态退避；Wave 56.72 接入 `targetMineLevel` 跨 3 分辨率 OCR 矿级校对、`resourcePriority` 与 `reserveMarchSlots` 参数）
│   ├── mod_hero_equip.lua             # M_hero Lv.15+ 英雄装备（`快速穿戴`/`专属装备激活`/免费经验强化，严禁 `一键脱下` 与 `前往获取`，完整兼容 Lv.<15 `equip_tab_padlock_lv15` 6h 退避）与特训营共鸣模块（Wave 56.52 + Wave 56.65 `ISS-bc51e6f5`）
│   ├── mod_ranked_events.lua          # N_ranked_events 周期冲榜（最强王国/发展冲刺）与转盘免费领奖模块（Wave 56.53）
│   ├── mod_auto_rally.lua             # N_auto_rally 联盟 8 小时自动加入集结开启与定时续期模块（Wave 56.54）
│   ├── mod_bank_embassy.lua           # N_bank_embassy 大使馆互助、快捷队列日常待办绿勾免费领与银行零存钻护栏模块（Wave 56.55）
│   ├── mod_player.lua                 # N_player 领主档案与 F22+ 统帅装备/宝石模块（Wave 56.56）
│   ├── mod_trap_joy.lua               # N_trap_joy 巨熊狩猎（狩猎陷阱）与疯狂乔伊模块（Wave 56.58）
│   ├── mod_merc_duel.lua              # N_merc_duel 雇佣兵荣耀与联盟争霸赛/联盟对决模块（Wave 56.59）
│   ├── mod_accel_ops.lua              # N_accel_ops 四线免费加速闭环模块（Wave 56.60 Phase 2 #11 `ISS-ae4942b2`）
│   ├── mod_favorites.lua              # N_favorites 野外坐标收藏夹巡检与安全跳转模块（Wave 56.61 Phase 2 #12 `ISS-d710ef55`）
│   ├── mod_macro_plan.lua             # N_macro_plan L4 跨日活动统筹与资源囤/冲策略编排模块（Wave 56.62 Phase 2 #13 `ISS-20d3cdcd`）
│   ├── mod_trials.lua                 # N_trials 无尽试炼免费领奖与试炼编排模块（Wave 56.63 Phase 2 #14 `ISS-34fee430` — **34/39 = 87.2% + 127 runtime edges！**：组合 `common_nav` + `shared_formation` + `shared_event_claim`，新增 5 个 0%-FP 无损 `M.TRIALS` 锚点，安全双向滑动顶部标签栏 (`x: 220..990, y=408/290`) 直达 `无尽试炼`，安全巡检 `每日挑战` (`{ commit = true }`) 与 `单次伤害成就` 免费领奖，火晶 2 级未开放/无奖励优雅退避 `trials_not_open`/`trials_locked` + 4h `rt.persist` 冷却，内置 `soloModule="trials"` 三段式归位单测驱动）
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先（Pre-QQ 优先点温度标牌回炉 + Wave 56.51 `ISS-497c2f24` 720p 快捷队列城镇页回切 + 闲置建队空加速即刻发 `furnace_climb_queue_busy` 让出 + 加速溢出撤回熔断）、快捷队列、幸存者抵达接纳、野外采集兼容重导出（主体已独立至 `mod_gather.lua`）、领主指令、按需零钻批量补货与队列加速（复用 `shared_accel`）
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.40 P4 Pilot `ISS-c46e8c68`：主城伤兵气泡/子页恢复 → `快速选择` → 免费蓝色 `治疗` → 自动回城顺手点免费联盟互助气泡；零伤兵指数退避 `600→1200→1800s`、治疗中忙态保护、缺货零钻批量补货/唤醒采集；P0 严禁点击黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.42–43 `ISS-e08d9c03` + `S6_formation`：左侧快捷队列 Tab 3「日常」红点自门控直达 `ArenaMainPanel` → 跳过首访对话/强制防守 → 挑底部第 5/4 行低战力对手 → 复用 `shared_formation` 双兼容 SLG `进攻阵容配置` 蓝「开始战斗」与 5 英雄布阵且支持 `dryCommit` 预演，单趟限 `<=2` 场；`0/5` 或未解锁直锁 `>=6h`；P0 严禁点 `BtnShop`、`+` 与刷新）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.49 Phase 2 #1 `ISS-6ab1341b`：组合 `shared_shop`，仅兑换正白名单可负担基础资源槽位 `store_vendor_price_meat_safe` 与严格绿底 `免费刷新` `btn_store_vendor_free_refresh`，全不可逆点击带 `{ commit = true }` + `captureEvidence("store_before_commit")` 每次落指后重扫防新刷钻石槽误触，长冷却 `>=4h`，内置 `soloModule="store"` 三段式归位单测驱动；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/章节任务领取（慢速 720p `waitTicks>=9` 450ms 节流 + `chapter_header_title` 双按钮领取）、VIP、邮件多标签红点巡检（`bag_screen_marker` 误判硬隔离 + `mail_empty_visit_backoff` 防待机循环）、联盟中心兼容重导出（主体已独立至 `mod_alliance.lua`）、常规活动/丰收与欢宴/红包
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（含 720p 建筑顶栏 `升级` 2 拍静默等待、升级弹窗无响应即刻关 `modal_upgrade_close_x` 让出防 6 轮空转、野外任务 1 拍卡片静默等待与空返 `world_returned_city` 退避分离、分栏升级页直通升级、`获取更多` 空退即时关窗让出与建造加速弹窗零消耗即时闭环）与 Day-0 流程
│   ├── mod_intel.lua                  # 灯塔情报（Wave 56.73 `ISS-bf9d4650` 加宽 `btn_intel_goto_view_blue` `y2=2400` 适配高阶加高蓝骷髅情报卡 + `modal_intel_card_header_720p` 居中多高度 `2140→2255→2088` 回退消除 `+150px` 右漂 + `solo_intel` 9 场景回归；Wave 56.71 `ISS-fa713592` 情报+野外强制手势零消费解阻塞 + 有界重开与退出防停滞）
│   ├── mod_research.lua               # 学院研究（Wave 56.73 `ISS-db1e1385` 重构 56px 紧凑无图标遮挡 `research_node_unmaxed` 彻底解决三端「发展」Tab 1 `0/3`/`1/3` 漏检与 720p `MAX` 误触 + `VISUAL_SCAN_BANDS` 顶带 `y1=560` + 版本化 `research_maxed_nodes_v2`/`research_prereq_locked_until_ts_v2` 缓存与 `ignorePrereqCache` + `soloModule="research"` 6 场景跨三分辨率单测；含灰锁探测、零钻批量补货、联盟互助、免费加速与前置跳转）
│   ├── mod_hero.lua                   # 英雄招募（Wave 56.74 接入 `hero_hall_and_recruit` `cooldownSec=600`/`minKeysToRecruit` 策略与 `soloModule="hero"` 6 场景回归；跨切片持久化 `hero_recruit` 冷却防重复空进 + 兼容特训营双布局/免费/银金单多抽 + 可招募碎片解锁）、720p/1440p 升级/升星/技能（Wave 56.74 `ISS-c58e484d` 新增 3 标签页激活态 `技能` 红点 `hero_detail_tab_skill_active_red_3tab` + `rt.persist` 空技能页退避 `hero_skills_empty_until_ts` + 成对 `rt.enterSubflow`/`rt.exitSubflow("hero:skills")` 遥测，根治 3 标签页技能页空进空出循环）、红点门控零消费英雄故事与 `bottom_right` 翻页
│   └── mod_exploration.lua            # 探险推图与挂机收益领取（Wave 56.74 接入 `exploration` `cooldownSec=900`/`idleChestMinHours=6` (`21600s`)/`allowStagePush` 策略与 `soloModule="exploration"` 4 场景回归；Wave 56.69 P0 `ISS-6072306a` `modal_get_more_header` 三段强拦截 + `shared_formation` 布阵与实时战斗临界区心跳）
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.6.0 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY` + 全部模块）
    ├── whiteout-autoloop/             # v1.50.74 — 主力「自循环」自包含脚本（script.lua + manifest.json，Wave 56.74 / Ops Wave 39：`ISS-c58e484d` 新增 3 标签页激活态 `技能` 红点 `hero_detail_tab_skill_active_red_3tab` 全量 1,137 图 0.00% FP + `rt.persist` 空技能退避 `hero_skills_empty_until_ts` + 成对 `enterSubflow`/`exitSubflow("hero:skills")` 根治 20:9 技能页循环；全面接入 Wave 51 运营策略 `d41f386e2481422a`（原样保留 L0 `gmide.conditions.json` `63d0fe46a28c1368`）覆盖 `exploration` 6h/900s/`allowStagePush`、`world_gather` 300s、`hero_hall_and_recruit` 600s/`minKeysToRecruit` 与 `alliance.tech_donate` >=20/6h，25/25 套件 117/117 场景全绿）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+ / 1.4.0 Clean-VM Ready）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.74`，内嵌 `gmRuntime v2.6.0` + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `自循环.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线 + Wave 46 声明式经济策略门禁**：严格不点击任何消耗钻石或现金的按钮（`cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 永久 `hard_forbidden`），并在加速、商店、游荡商人、按需补货与英雄养成关键消耗点接入 `rt.canSpend()`/`rt.commitSpend()` 策略图谱门禁与 `[GM_TRACE] economy_spend` / `economy_spend_blocked` 遥测审计。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.6.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败指数退避、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning / 0 safety violation / `crossSliceGlobalCount = 0`）。
