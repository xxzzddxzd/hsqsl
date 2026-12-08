# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── gmide.conditions.json              # Wave 50/51/Ops Wave 40–42 声明式模块执行条件与参数化输入策略（`policyHash: 592b96b46b647b2c`，原样保留全部 11 项既有运营策略并新增 `regular_events` 1800s 30m 检查冷却与 >=1h 退避说明：`alliance.tech_donate` OCR >= 20 + 6h 冷却、`world_gather` 480s 冷却 + `targetMineLevel=6`、`exploration` 8h 挂机箱 + 900s 冷却 + `allowStagePush`、`hero_hall_and_recruit` 600s 冷却 + `minKeysToRecruit`、`quick_troops_and_barracks.targetTroopTier`、`chief_orders` 3600s 冷却与红点门控、`academy_research` 300s 冷却、`regular_events` 1800s 冷却，打包时自动编译内嵌至 `_G.GM_MODULE_POLICY`）
├── gmide.economy.json                 # Wave 46 声明式游戏经济与消耗品策略图谱（P0 现金/霜星/钻石永久硬锁 + 用户 Dashboard Tab 6 规则，打包时自动编译内嵌至 `_G.GM_ECONOMY_POLICY`）
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 34 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 474 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；含 Wave 56.85 Ops Wave 50 新增三端抗雪世界地图搜索放大镜 `world_btn_search_magnifier_16x9` `20/20 TP, 0/1,716 FP`，及 Wave 56.84 `quick_queue_tab_daily_active_opaque`、`store_vendor_price_wood_safe`/`iron_safe`/`unaffordable_red`）
│   ├── common_nav.lua                 # 全局打断与通用返回/导航 + Wave 56.84 接入背景免疫 `quick_queue_tab_daily_active_opaque` 与 `scrollQuickQueueDailyDown`（Tab 3 `日常` 折下方下拉，三端 `<` 句柄偏移同步）；保留 Wave 56.83 `秘宝三选一` P0 1 轮退窗、Wave 56.82 `r._navRoundCache` 同轮零全局找色缓存与 Clean-VM `rt.persist` (`crossSliceGlobalCount = 0`)
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.84 新增 `scrollDailyTabDown` 穿透折下方 `每日活跃激励`/`灯塔情报` 红点；含 Wave 56.79 `isQuickQueueDailyTabActive`/`hasDailyTabRedDot` 与抗 `-50°C` 暴风雪切页）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语
│   ├── shared_march.lua               # S7 通用野外行军、免费体力与集结派兵共享原语（Wave 56.85 接入三端抗雪 `world_btn_search_magnifier_16x9`；含 Wave 56.77 `_720p`）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语（Wave 56.82 修复 720p/16:9 活动标签栏横滑落于 `y=210` 海报区缺陷，改为实测 `lastTabBarY` / 比例映射 `410/282/141` 并修正 `hasVisitedTab` 全局缩放；含 Wave 56.77 P0 付费盾与退避持久化）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（Wave 56.85 Ops Wave 50：`inspectOpenQuickQueueHandoff` 在 Tab 1 已开时跨模块同步 `research_busy_cooldown` 消除 `furnace→research` 冗余二次开侧栏，研究开工即写 `research_started` 忙锁根治 1 轮后重复派发，追踪 `research_builder1_was_busy` 精准清除学院前置锁并将连续 `academy_prereq_jump` 冷却提至 `180s→600s`，同步衔接 `world_gather` 连续满队列阶梯退避；支持 `rt.getSoloModule()` 37 大离线回归单测套件 214 场景在源码与编译包四组合 100% 全绿）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.80 `daily_alliance_wait` 增补 `350ms` 节拍休眠与 `waitTicks>=10` 防止模拟器网络慢帧提前误退；保留 Wave 56.75 `gated_standby` 1800s、`territory_warehouse` 12h 收敛与 L0 `alliance.tech_donate` OCR>=20 + 6h `21600s` 蓄满冷却）
│   ├── mod_gather.lua                 # M_gather 独立野外采集与打野模块（Wave 56.85 Ops Wave 50 / `ISS-8e1ff34b` `hsqsl#113`：新增三端 `行军 X/Y` OCR 搜索前满队列短路（`2/2` 即刻上报 `march_queue_full` 零搜索收口）、搜索无结果 2 拍自动降级 `6→5→4→1` 与 1h 分资源可达上限缓存、三端抗雪 `world_btn_search_magnifier_16x9` 零缓冲命中、云雾等待 `700ms`/上限 7 拍与连续 `march_queue_full` 阶梯退避 `480s→720s→960s`）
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
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先与快捷队列训兵（Wave 56.82 接入跨三端避边缘手势 `nav.tapQuickQueueEdgeFallback` 并优化 `loop_furnace_open` phase-2 仅在轮盘可见时清雪；含 Wave 56.81 `quick_queue_troop_done_check` 收兵→缓冲→点选节拍与 Wave 56.79 快捷队列交接）、领主指令、零钻补货与队列加速
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.79 P0 `ISS-3ad1173b`：接入 `nav.findSafeCityBubble`/`tapSafeCityBubble` 彻底禁点右上付费/活动栏内伤兵气泡，被遮挡时安全拖移中区雪地 <=2 次将医务所拉出至中屏后再治，仍被遮挡则零误触退避；P0 严禁点击黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.42–43 `ISS-e08d9c03` + `S6_formation` + Wave 56.79 16:9/720p `quick_queue_tab_daily_active_16x9` 识别修复：Tab 3「日常」红点自门控直达 `ArenaMainPanel` → 挑弱敌 → 复用 `shared_formation`，单趟限 `<=2` 场；P0 严禁点 `BtnShop`、`+` 与刷新）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.85 Ops Wave 50：并行上报规范契约事件 `shop_exchange_done` / `shop_free_refresh`，无安全槽无免费刷新退窗映射 `store_done` `reason="no_free_refresh"` 对齐 `gameProfile.js`；叠加 Wave 56.84 木/铁安全槽扩容、落指前红字价拦截、6 槽分格兜底、16:9 免费刷新与 Tab-1/Tab-2 切页，内置 `soloModule="store"` 10 场景单测；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/成长/章节领取（Wave 56.81 成长页无遮蔽与三端 `一键领取`）、7 日签到/登录好礼（Wave 56.85 Ops Wave 50：点击 `signal_hud_7day_calendar_red` 后在 `loop_checkin_claim` 增补最多 2 拍 `daily_checkin_open_settle` 淡入缓冲消除 1 帧滞后误退，纯付费/已领退窗统一上报 `reason="already_claimed"`；含 Wave 56.83 16:9 免费金光）、常规活动、VIP、邮件、丰收与欢宴、联盟红包
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（Wave 56.75 `ISS-0733aebd` 新增 Priority `3b4` 识别 720p/20:9 `nav.isAllianceTechScreen` 冷却零停滞即刻退避或就绪无损交接 `alliance_tech_handoff`，配合 `mod_autoloop` 持久化 `cond_cd:guide_progression` 彻底消除联盟科技弹跳循环；内置 `soloModule="guide"` 回归单测）与 Day-0 流程
│   ├── mod_intel.lua                  # 灯塔情报（Wave 56.83 Ops Wave 48：`ISS-2831f785` 抽离共享 `handleStaminaOrQueueFullModal` 覆顶 `sMap`/`sAct`/`sExit` 拦截 2 体力 `modal_get_more_header` 并回滚未确认派兵、持久化 1800s 体力冷却与 `stamina_low` 放行采集；`ISS-f25af54c` 补齐金/蓝帐篷图钉、全部 `intel_pin_*` 底界封顶高于搜索灯栏并修复 `sAct` 死钉静置后必入 `skipCoords` 与 `<=3` 弹跳上限；纯空图持久化 `7200s` 2h 节奏）
│   ├── mod_research.lua               # 学院研究（Wave 56.85 Ops Wave 50 / `ISS-6ccce534` `hsqsl#114`：开工 `started` 即刻回调 `onBusy(300s)` 消除 1 轮后冗余重派，`markResearchStarted` 仅清除当前页签锁保留同级已锁页签（如 Tab 1）；修复 `btn_research_prereq_goto_blue` 可见而关闭叉瞬时遮挡时的闭窗恢复并禁止可见 `<` 时盲点画布中区，灰锁 Tab 3 统一发 `research_tab_skipped`，分标签前置缓存跨切片持久化且三签全锁直在 QQ 收口 `all_tabs_cached_qq`）
│   ├── mod_hero.lua                   # 英雄招募与养成（Wave 56.83 `ISS-c2cef60b` 技能升级 `btn_hero_skill_upgrade_blue` 改为 `afterMs=0` 落指即刻上报 `hero_skill_up` 再休眠 `delay+420`，避免切片尾截断丢失产出遥测；含 Wave 56.81 `hero_detail_prev_arrow` 与 3 标签装备红点）
│   └── mod_exploration.lua            # 探险推图与挂机收益领取（Wave 56.81 `loop_exp_hub` 增补持久化战败冷却双冷却首拍快退与显式 `explore_cooldown_skip`/`explore_done` 遥测；含 Wave 56.74 `exploration` 策略、Wave 56.69 `modal_get_more_header` P0 盾与实时战斗临界区心跳）
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.6.0 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY` + 全部模块）
    ├── whiteout-autoloop/             # v1.50.85 — 主力「自循环」自包含脚本（script.lua + manifest.json，Wave 56.85 / Ops Wave 50：`ISS-8e1ff34b` `hsqsl#113` 野外 `行军 X/Y` 搜索前满队列短路 + 搜索无结果 `6→5→4→1` 自动降级 + `ISS-6ccce534` `hsqsl#114` 研究开工即设 `research_started` 300s 忙锁且仅清当前页签锁 + Wave 69 `ESC-93` 7 处单测坐标校准 + `mod_research` 遮挡前置窗恢复/Tab-3 `research_tab_skipped`/跨切片分签缓存 + `mod_store` 规范遥测 + `mod_daily` 签到 2 拍淡入缓冲 + `mumu1` QQ 忙锁同步与三端抗雪 `world_btn_search_magnifier_16x9`；474 锚点，37/37 套件 214/214 场景四组合全绿，`crossSliceGlobalCount = 0`）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+ / 1.4.0 Clean-VM Ready）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.85`，内嵌 `gmRuntime v2.6.0` + Wave 60 `ESC-65` 全量付费栏护盾 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `自循环.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线 + Wave 46 声明式经济策略门禁**：严格不点击任何消耗钻石或现金的按钮（`cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 永久 `hard_forbidden`），并在加速、商店、游荡商人、按需补货与英雄养成关键消耗点接入 `rt.canSpend()`/`rt.commitSpend()` 策略图谱门禁与 `[GM_TRACE] economy_spend` / `economy_spend_blocked` 遥测审计。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.6.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败指数退避、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning / 0 safety violation / `crossSliceGlobalCount = 0`）。
