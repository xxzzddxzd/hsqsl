# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── gmide.conditions.json              # Wave 50/51/Ops Wave 40–42 声明式模块执行条件与参数化输入策略（`policyHash: 592b96b46b647b2c`，原样保留全部 11 项既有运营策略并新增 `regular_events` 1800s 30m 检查冷却与 >=1h 退避说明：`alliance.tech_donate` OCR >= 20 + 6h 冷却、`world_gather` 480s 冷却 + `targetMineLevel=6`、`exploration` 8h 挂机箱 + 900s 冷却 + `allowStagePush`、`hero_hall_and_recruit` 600s 冷却 + `minKeysToRecruit`、`quick_troops_and_barracks.targetTroopTier`、`chief_orders` 3600s 冷却与红点门控、`academy_research` 300s 冷却、`regular_events` 1800s 冷却，打包时自动编译内嵌至 `_G.GM_MODULE_POLICY`）
├── gmide.economy.json                 # Wave 46 声明式游戏经济与消耗品策略图谱（P0 现金/霜星/钻石永久硬锁 + 用户 Dashboard Tab 6 规则，打包时自动编译内嵌至 `_G.GM_ECONOMY_POLICY`）
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 34 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 460 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；含 Wave 56.80 Ops Wave 45 新增 9 枚实机无损锚点：5 枚 16:9/高阶情报图钉、非 SSR 货车确认弹窗 `truck_btn_confirm_depart_blue`、完成货车领奖气泡 `truck_slot_reward_chest`、原生 720p 竞技场底栏 `arena_screen_header_720p` 与原生 720p 他人档案底栏 `rank_other_profile_bottom_bar_720p`，及三分辨率无背景 `rank_other_profile_heart_btn` 与 16:9 快捷队列无红点顶界 `y1=1360`）
│   ├── common_nav.lua                 # 全局打断与通用返回/导航 + Wave 56.80 护盾加固（`modal_alliance_switch_close_x` 严格排除 `inSubscreen`/`modal_arena_list_header` 防 16:9 竞技场选敌被误关、`explore_battle_defeat_return_city` 排除领主/排行档案、`isArenaScreen` 优先识别 `arena_screen_header_720p` 防 `探险` 前缀误判）+ Wave 56.79 P0 `ISS-3ad1173b` 浮动主城气泡 HUD 付费栏禁区掩码 + Clean-VM `rt.persist` (`crossSliceGlobalCount = 0`)
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.79 接入跨分辨率 `nav.isQuickQueueDailyTabActive`/`trySwitchQuickQueueToDailyTab` 与 `hasDailyTabRedDot` + `readDailySnapshot` 免费绿勾/日常红点识别；Wave 56.76 抗 `-50°C` 暴风雪切页）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语
│   ├── shared_march.lua               # S7 通用野外行军、免费体力与集结派兵共享原语（Wave 56.77 接入 `world_btn_search_magnifier_720p`）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语（Wave 56.77 增补 `hazard_turntable_paid_spin_yellow` + `btn_buy_use_yellow` P0 盾与 `event_hub_paid_or_empty_until_ts` 持久化）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（Wave 56.80 Ops Wave 45：加固 `loop_qq_daily_enter/act` 暴风雪 3 拍入页/4 拍滑入缓冲杜绝 1800s 误毒、实景 `quick_queue_arena_go_red` (`5/5`) 清除旧竞技场空锁实现 `ISS-a876392d`/`ISS-2605e41d` 闭环、`rank` 接入 `isQuickQueueKnownUnlocked` 与一次性 `wave5680_rank_qq_intel_migrated` 旧锁迁移；叠加 Wave 56.79 快捷队列零关页交接、持久化队列忙锁与体力任务优先编排；支持 `rt.getSoloModule()` 三十三大离线回归单测套件在源码与编译包双 100% 全绿）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.80 `daily_alliance_wait` 增补 `350ms` 节拍休眠与 `waitTicks>=10` 防止模拟器网络慢帧提前误退；保留 Wave 56.75 `gated_standby` 1800s、`territory_warehouse` 12h 收敛与 L0 `alliance.tech_donate` OCR>=20 + 6h `21600s` 蓄满冷却）
│   ├── mod_gather.lua                 # M_gather 独立野外采集与打野模块（Wave 56.77 新增 `world_btn_search_magnifier_720p`、入图前 `queue_full` 忙态判断、主城 `hud_world_btn` 2 拍防闪烁重试、野外 1 拍动画缓冲与 `loop_gather_search` 1 次自动重开放大镜；接入 `world_gather.cooldownSec` `480s` 与 `targetMineLevel=6` 跨 3 分辨率 OCR 矿级校对）
│   ├── mod_hero_equip.lua             # M_hero Lv.15+ 英雄装备（`快速穿戴`/`专属装备激活`/免费经验强化，严禁 `一键脱下` 与 `前往获取`，完整兼容 Lv.<15 `equip_tab_padlock_lv15` 6h 退避）与特训营共鸣模块（Wave 56.52 + Wave 56.65 `ISS-bc51e6f5`）
│   ├── mod_ranked_events.lua          # N_ranked_events 周期冲榜（最强王国/发展冲刺）与转盘免费领奖模块（Wave 56.77 联动遵守 `regular_events` 退避冷却，付费页签上报 `paid_tab_policy_denied` 并回写 `>=3600s` 活动中心退避）
│   ├── mod_auto_rally.lua             # N_auto_rally 联盟 8 小时自动加入集结开启与定时续期模块（Wave 56.54）
│   ├── mod_bank_embassy.lua           # N_bank_embassy 大使馆互助、快捷队列日常待办绿勾免费领与银行零存钻护栏模块（Wave 56.55）
│   ├── mod_player.lua                 # N_player 领主档案与 F22+ 统帅装备/宝石模块（Wave 56.80：`isPlayerProfileScreen` 新增 `player_btn_rank_bottom` 识别并排除他人档案，同步兼容抗霜冻头像 `rank_hud_chief_avatar_frost`，彻底修复 Lv.7–14 未解锁 `礼物展柜` 账号空访退出的 `unknown` 问题）
│   ├── mod_trap_joy.lua               # N_trap_joy 巨熊狩猎（狩猎陷阱）与疯狂乔伊模块（Wave 56.58）
│   ├── mod_merc_duel.lua              # N_merc_duel 雇佣兵荣耀与联盟争霸赛/联盟对决模块（Wave 56.59）
│   ├── mod_accel_ops.lua              # N_accel_ops 四线免费加速闭环模块（Wave 56.60 Phase 2 #11 `ISS-ae4942b2`）
│   ├── mod_favorites.lua              # N_favorites 野外坐标收藏夹巡检与安全跳转模块（Wave 56.61 Phase 2 #12 `ISS-d710ef55`）
│   ├── mod_macro_plan.lua             # N_macro_plan L4 跨日活动统筹与资源囤/冲策略编排模块（Wave 56.62 Phase 2 #13 `ISS-20d3cdcd`）
│   ├── mod_trials.lua                 # N_trials 无尽试炼免费领奖与试炼编排模块（Wave 56.63 Phase 2 #14 `ISS-34fee430` — 34/39）
│   ├── mod_rank.lua                   # N_rank 排行榜每日免费点赞模块（Wave 56.80 Ops Wave 45：重采三分辨率无背景 `rank_other_profile_heart_btn` 命中 20:9/16:9/720p 4/4 TP、`isSafeRankTap` 补齐 `bottom_right` 投影确保三端 `赠礼` `>=24px` 护盾精确无漂移；`soloModule="rank"` 6 场景含 16:9 跨分辨率单测）
│   ├── mod_truck.lua                  # N_truck 商队护送 / 雪原商路 / 镖车模块（Wave 56.80 Ops Wave 45 — **36/39 = 92.3%**：新增实机采集非 SSR 低品质二次确认弹窗 `truck_btn_confirm_depart_blue`（仅点免费蓝 `确定`）与完成货车黄金宝箱气泡 `truck_slot_reward_chest` 自动收奖，实现两步无损发车确认，P0 永久硬禁 `BtnRefresh` 刷新与 PvP 页签 + `soloModule="truck"` 7 场景单测）
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先与快捷队列训兵（Wave 56.80 领主指令已验证书架全冷却/施工忙态发射 `chief_order_standby` 诚实归类合法待机；含 Wave 56.79 `onQuickQueueBusyHandoff` 零关页转交、持久化忙锁与 `nav.tapSafeCityBubble` 付费栏护盾）、领主指令、零钻补货与队列加速
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.79 P0 `ISS-3ad1173b`：接入 `nav.findSafeCityBubble`/`tapSafeCityBubble` 彻底禁点右上付费/活动栏内伤兵气泡，被遮挡时安全拖移中区雪地 <=2 次将医务所拉出至中屏后再治，仍被遮挡则零误触退避；P0 严禁点击黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.42–43 `ISS-e08d9c03` + `S6_formation` + Wave 56.79 16:9/720p `quick_queue_tab_daily_active_16x9` 识别修复：Tab 3「日常」红点自门控直达 `ArenaMainPanel` → 挑弱敌 → 复用 `shared_formation`，单趟限 `<=2` 场；P0 严禁点 `BtnShop`、`+` 与刷新）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.49 Phase 2 #1 `ISS-6ab1341b`：组合 `shared_shop`，仅兑换正白名单可负担基础资源槽位 `store_vendor_price_meat_safe` 与严格绿底 `免费刷新` `btn_store_vendor_free_refresh`，全不可逆点击带 `{ commit = true }` + `captureEvidence("store_before_commit")` 每次落指后重扫防新刷钻石槽误触，长冷却 `>=4h`，内置 `soloModule="store"` 三段式归位单测驱动；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/成长/章节领取（Wave 56.77 `ISS-fce37b84` 720p 淡入/切页缓冲与退避）、常规活动（Wave 56.77 `ISS-bac21c24` 30m 冷却与付费页签盾）、VIP、邮件多标签一键领取（Wave 56.79 `ISS-a715c8c2`）、丰收与欢宴、联盟红包（Wave 56.80 `ISS-ef6f80b0`/`ISS-2a6c1aa0` 增加 350ms 休眠 + 10 拍聊天滑入缓冲、`btn_chat_close_x` 闭页、`red_packet_done` 与 `600→1200→1800s` 空访退避）
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（Wave 56.75 `ISS-0733aebd` 新增 Priority `3b4` 识别 720p/20:9 `nav.isAllianceTechScreen` 冷却零停滞即刻退避或就绪无损交接 `alliance_tech_handoff`，配合 `mod_autoloop` 持久化 `cond_cd:guide_progression` 彻底消除联盟科技弹跳循环；内置 `soloModule="guide"` 回归单测）与 Day-0 流程
│   ├── mod_intel.lua                  # 灯塔情报（Wave 56.80 新增 5 枚 0%-FP 16:9 与高阶图钉锚点 `intel_pin_gold_skull`/`purple_skull`/`blue_swords`/`blue_skull_16x9`/`green_skull_16x9` 优先派发，彻底解决 16:9 满图 8 钉漏扫问题，纯空图 `clearedTtl` 延至 `3600s` 并上报 `intel_all_claimed`；保留 Wave 56.79 `prioritizeStaminaBeforeGather` 与行军队列满 `>=480s` 联动锁）
│   ├── mod_research.lua               # 学院研究（Wave 56.79 `ISS-85253521` 划动前记录可见未满科技坐标，触底无位移 `<=28px` 即发 `research_scroll_bottom_reached` 秒切下页彻底根除三拍重复循环，并接入快捷队列零关页交接；含 Wave 56.77 忙态分标签 `3600s` 缓存与灰锁 `busy_lock`）
│   ├── mod_hero.lua                   # 英雄招募（Wave 56.74 接入 `hero_hall_and_recruit` `cooldownSec=600`/`minKeysToRecruit` 策略与 `soloModule="hero"` 6 场景回归；跨切片持久化 `hero_recruit` 冷却防重复空进 + 兼容特训营双布局/免费/银金单多抽 + 可招募碎片解锁）、720p/1440p 升级/升星/技能（Wave 56.74 `ISS-c58e484d` 新增 3 标签页激活态 `技能` 红点 `hero_detail_tab_skill_active_red_3tab` + `rt.persist` 空技能页退避 `hero_skills_empty_until_ts` + 成对 `rt.enterSubflow`/`rt.exitSubflow("hero:skills")` 遥测，根治 3 标签页技能页空进空出循环）、红点门控零消费英雄故事与 `bottom_right` 翻页
│   └── mod_exploration.lua            # 探险推图与挂机收益领取（Wave 56.74 接入 `exploration` `cooldownSec=900`/`idleChestMinHours=6` (`21600s`)/`allowStagePush` 策略与 `soloModule="exploration"` 4 场景回归；Wave 56.69 P0 `ISS-6072306a` `modal_get_more_header` 三段强拦截 + `shared_formation` 布阵与实时战斗临界区心跳）
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.6.0 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY` + 全部模块）
    ├── whiteout-autoloop/             # v1.50.79 — 主力「自循环」自包含脚本（script.lua + manifest.json，Wave 56.79 / Ops Wave 44：P0 `ISS-3ad1173b` 浮动气泡付费栏护盾 + `ISS-ca2c20a3` 快捷队列零关页交接与 16:9 日常红点清扫 + `ISS-a715c8c2` 跨切片宏循环根治 + `ISS-85253521` 科研触底防环 + `ISS-0f8fdb46` 野外体力任务优先编排；451 锚点，33/33 套件 167/167 场景全绿，`crossSliceGlobalCount = 0`）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+ / 1.4.0 Clean-VM Ready）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.79`，内嵌 `gmRuntime v2.6.0` + Wave 60 `ESC-65` 全量付费栏护盾 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `自循环.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线 + Wave 46 声明式经济策略门禁**：严格不点击任何消耗钻石或现金的按钮（`cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 永久 `hard_forbidden`），并在加速、商店、游荡商人、按需补货与英雄养成关键消耗点接入 `rt.canSpend()`/`rt.commitSpend()` 策略图谱门禁与 `[GM_TRACE] economy_spend` / `economy_spend_blocked` 遥测审计。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.6.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败指数退避、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning / 0 safety violation / `crossSliceGlobalCount = 0`）。
