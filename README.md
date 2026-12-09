# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── gmide.conditions.json              # Wave 50/51/Ops Wave 40–62 声明式模块执行条件与参数化输入策略（`policyHash: 739f3b0ac8b1a6f3`，Ops Wave 62 将 `world_gather.cooldownSec` 由 `480s` 提至 `600s` 并保留 `targetMineLevel=6` 及全部其余 12 项既有运营策略原样，`0` 可执行建议，打包时自动编译内嵌至 `_G.GM_MODULE_POLICY`）
├── gmide.economy.json                 # Wave 46 声明式游戏经济与消耗品策略图谱（P0 现金/霜星/钻石永久硬锁 + 用户 Dashboard Tab 6 规则，打包时自动编译内嵌至 `_G.GM_ECONOMY_POLICY`）
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 35 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 524 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；Wave 56.102 Ops Wave 67 / `mumu1:ISS-fc52ca88` + `mumu2_201310_28dc`：修正 `btn_alliance_activity_personal_chest_gold` `attach="center"→"bottom"` 对齐 Unity 底部布局，Tier 2 全语料实证 `3/3 TP score=1.0` 贯通 `1440×3200`/`1440×2560`/`720×1280`、`0/2,012 + 0/120 golden_corpus = 0.00% FP`；叠加 Wave 56.100 P0 轮盘与无网络重连锚点）
│   ├── common_nav.lua                 # 全局打断与通用返回/导航（Wave 56.100 Ops Wave 65 + `phone:ISS-4fc5e394` `#142`：在 `game_loading_splash_logo` 前接入无 KM 遮挡 `modal_network_offline_splash_reconnect`（避开主城/野外 HUD、返回箭头与商城）首拍点击 `重新连接`；为 `hero_starup_screen_header` 补齐 `hasTopBackArrow and not onCityOrWorldHudNow` 守卫并隔离 `onTrialsPopup`）
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.92 Ops Wave 57：`readDailySnapshot` 强制要求 `quick_queue_arena_icon` 与 `quick_queue_arena_go_red` 同行 (`<=95*sy`) 根治 720p 下滑后非竞技场行误撞竞技场；叠加 Wave 56.86 `classifyBuilder1State` 与 Wave 56.84 `scrollDailyTabDown`）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语
│   ├── shared_march.lua               # S7 通用野外行军、免费体力与集结派兵共享原语（Wave 56.98 Ops Wave 63：`stepMarchDeploy` 出征后登记 `tracker.recordTap` 并在确认弹窗退回后返回 `"confirm_blocked"` 防二周期循环；叠加 Wave 56.85 抗雪放大镜）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语（Wave 56.86 在 `isEventHubScreen` 接入三端页签无关标题 `events_regular_title_3res` 并显式排除 `探险竞技场` 等非活动子屏，根治 720p/16:9 横滑后 Tab-1 `日历` 离屏导致的活动中心脱识；含 Wave 56.82 比例横滑与 Wave 56.77 P0 付费盾）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语（Wave 56.92 `ISS-542a9079`：`isCurrencyHazardPresent` 对正白名单联盟币确认窗 `alliance_shop_confirm_header`+`btn_alliance_shop_buy_coin` 放行 `btn_diamond_instant_yellow` 移交 `verifySlotCurrency`+`r.canSpend` 判裁，并新增 `state.selectCounts` 永禁二周期 `REPEATING_ACTION_LOOP`）
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（Wave 56.102 Ops Wave 67：`qq_daily_sweep` 将 `reopenAfterTodo` 上限由 `<1` 提至 `<3` 并增补 `activityDismissTicks < 2` 安全顶中 `(720,450)` 领奖庆祝弹窗内联关闭（`qq_daily_activity_reward_dismissed`），单趟清扫并发免费行；修正 `sQqDailyAct` 2803 行 `return sExploreEnter → return sExpEnter` 拼写缺陷，交接前清 `explore_chest_empty_until_ts` 并置瞬态 `tracker.qqExploreChestCapped=true` 杜绝 `drawer_open_standby`；叠加 Wave 56.101 情报确认阻塞阶梯退避与同切片零倒置采集解锁；支持 `rt.getSoloModule()` 54 大离线回归单测套件 379 场景六组合 100% 全绿）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.99 Ops Wave 64 / `ISS-ce9996de` `#141`：新增非死锁 `M.dismissWarehouseModal`（`modal_get_more_close_x` → `mobilization_milestone_modal_close_x` → `modal_upgrade_close_x` → `tryBackOrClose` → `key:back`，720p `(661,171)` & 20:9 `(1323,731)` `score=1.0`）根治 720p `联盟仓库` 关窗 18 轮空转，并增补 `territoryOpened and not warehouseDone` 等待 `>=6` 拍 `12h` 强制落盘退避 `territory_wait_timeout`；叠加 Wave 56.96 联盟币动态联检）
│   ├── mod_gather.lua                 # M_gather 独立野外采集与打野模块（Wave 56.100 Ops Wave 65：`recordQueueFullBackoff` 连续满队列阶梯退避扩至 5 阶 `{1.0,1.5,2.0,2.5,3.0}`，streak 4 维持 `1500s`、streak >=5 达 `1800s` 30m 上限并于成功派兵清零；叠加 Wave 56.98 确认弹窗假派兵回滚与 Wave 56.94 1 槽预留）
│   ├── mod_hero_equip.lua             # M_hero Lv.15+ 英雄装备（`快速穿戴`/`专属装备激活`/免费经验强化，严禁 `一键脱下` 与 `前往获取`，完整兼容 Lv.<15 `equip_tab_padlock_lv15` 6h 退避）与特训营共鸣模块（Wave 56.52 + Wave 56.65 `ISS-bc51e6f5`）
│   ├── mod_ranked_events.lua          # N_ranked_events 周期冲榜（最强王国/发展冲刺）与转盘免费领奖模块（Wave 56.86 完整对齐 `shared_event_claim.stepClaim` 返回码 `tab_switched`/`tab_swiped`/`dismissed_banner`/`paid_hazard_skipped`/`event_claim_done`/`event_claim_empty`，全扫无免费项规范上报 `reason="no_claimable"` 并回写 `>=2h` 联动退避，保留 `duration_cap` 与超时未掩盖）
│   ├── mod_auto_rally.lua             # N_auto_rally 联盟 8 小时自动加入集结开启与定时续期模块（Wave 56.88：改用 Clean-VM `nav.persistSet` 并在切入 `sExit` 前即刻落盘 `auto_rally_enabled_ts` 与规范 `auto_rally_locked` 遥测，防止切片尾截断误判 `empty_exit`）
│   ├── mod_bank_embassy.lua           # N_bank_embassy 大使馆互助、快捷队列日常待办绿勾免费领与银行零存钻护栏模块（Wave 56.55）
│   ├── mod_player.lua                 # N_player 领主档案与 F22+ 统帅装备/宝石模块（Wave 56.80：`isPlayerProfileScreen` 新增 `player_btn_rank_bottom` 识别并排除他人档案，同步兼容抗霜冻头像 `rank_hud_chief_avatar_frost`，彻底修复 Lv.7–14 未解锁 `礼物展柜` 账号空访退出的 `unknown` 问题）
│   ├── mod_trap_joy.lua               # N_trap_joy 巨熊狩猎（狩猎陷阱）与疯狂乔伊模块（Wave 56.88：切入 `sExit` 前即刻落盘 `trap_joy_done_ts` 3h 冷却并上报规范 `trap_joy_locked`/`trap_not_open`/`joy_not_open`，配合 3 端放宽 `btn_alliance_territory_tile` 根治 16:9/720p 漏识与切片尾 `empty_exit`）
│   ├── mod_merc_duel.lua              # N_merc_duel 雇佣兵荣耀与联盟争霸赛/联盟对决模块（Wave 56.88：切入 `sExit` 前即刻落盘 `merc_duel_done_ts` 3h 冷却并上报规范 `merc_not_open`/`duel_not_open`，杜绝切片尾截断误判 `empty_exit`）
│   ├── mod_accel_ops.lua              # N_accel_ops 四线免费加速闭环模块（Wave 56.96 Ops Wave 61：新增 `shouldSkipForDeniedCurrency` 联检 `params.skipWhenCurrencyDenied` 与 `isAnySpeedupLineAllowed`，供 `autoloop_hub` 全加速禁用期静默跳过且任意加速放行秒恢复；保留入口自有策略守卫）
│   ├── mod_favorites.lua              # N_favorites 野外坐标收藏夹巡检与安全跳转模块（Wave 56.61 Phase 2 #12 `ISS-d710ef55`）
│   ├── mod_macro_plan.lua             # N_macro_plan L4 跨日活动统筹与资源囤/冲策略编排模块（Wave 56.62 Phase 2 #13 `ISS-20d3cdcd`）
│   ├── mod_trials.lua                 # N_trials 无尽试炼免费领奖与试炼编排模块（Wave 56.63 Phase 2 #14 `ISS-34fee430` — 34/39）
│   ├── mod_rank.lua                   # N_rank 排行榜每日免费点赞模块（Wave 56.80 Ops Wave 45：重采三分辨率无背景 `rank_other_profile_heart_btn` 命中 20:9/16:9/720p 4/4 TP、`isSafeRankTap` 补齐 `bottom_right` 投影确保三端 `赠礼` `>=24px` 护盾精确无漂移；`soloModule="rank"` 6 场景含 16:9 跨分辨率单测）
│   ├── mod_truck.lua                  # N_truck 商队护送 / 雪原商路 / 镖车模块（Wave 56.96 P0 CRITICAL `mumu1_20261209_130558_bf1e`：从 `isAnyTruckScreen` 彻底剔除通用橙/蓝缝 `isTruckConfirmModal` 杜绝 `truck_resume` 冷接管非货车弹窗误入商城，强制要求 `state.departTapped==true` 且零 `btn_speedup_use_blue`/商城/钻石/雇佣风险共存方准点击 `truck_btn_confirm_depart_blue`；叠加 Wave 56.80 P0 永久硬禁 `BtnRefresh` 与 PvP 页签 + `soloModule="truck"` 7 场景单测）
│   ├── mod_mobilization.lua           # N_mobilization 联盟总动员零消费领奖与白名单安全接单闭环（Wave 56.89 Ops Wave 54 — **37/39 = 94.9%**：新增板面活跃倒计时条守卫 `mobilization_task_active_timer` 在已接单时直接跳过扫卡零暴露 `放弃` 弹窗且不阻断 `BtnMilestone`/板面领奖、白名单新增蓝色公共野兽卡 `mobilization_task_wolf_blue` (`+30`)、活跃活动冷却由 `10800s` (3h) 缩短至 `3600s` (1h) 并保持未开 `14400s` (4h)、单测退窗同步覆写过期未开锁；`soloModule="mobilization"` 10 场景单测全绿）
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先与快捷队列训兵（Wave 56.100 Ops Wave 65 P0 零耗钻互斥前置：`tryCityUpgradeStep` / `isRadialTrainingBlocked` / `tryTapGuideHandOrRadialUpgrade` 全链路强制先检 `btn_building_radial_instant_diamond`/`_lightning` 且移除误伤 `not inCityHud` 门控，`立即完成`/`加速` 可见时绝不信任或点击 `btn_building_radial_upgrade`，统一点击安全雪地 `(640,520)` 关闭并发 `city_ops_radial_training_blocked`；叠加 Wave 56.98 确认弹窗回滚）、领主指令、零钻补货与队列加速
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.89 接入共享 `modCityOps.tryGetMoreRefillStep` 多标签抗提示零钻补货；保留 Wave 56.79 P0 `ISS-3ad1173b` 安全雪地拖移避开右上付费栏与严禁黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.95 Ops Wave 60：`isArenaHub` 显式排除常规活动与货车界面配合重采橙框 `arena_main_reward_icon` 根除 `常规活动 -> 霜雪商路` 误判空访；叠加 Wave 56.42–43/56.79 Tab 3 红点自门控与 P0 零消费护栏）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.85 Ops Wave 50：并行上报规范契约事件 `shop_exchange_done` / `shop_free_refresh`，无安全槽无免费刷新退窗映射 `store_done` `reason="no_free_refresh"` 对齐 `gameProfile.js`；叠加 Wave 56.84 木/铁安全槽扩容、落指前红字价拦截、6 槽分格兜底、16:9 免费刷新与 Tab-1/Tab-2 切页，内置 `soloModule="store"` 10 场景单测；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/成长/章节领取、7 日签到/登录好礼、常规活动、VIP、邮件、丰收与欢宴、联盟红包（Wave 56.101 Ops Wave 66 / `mumu1` `b431`：`loop_mail_claim` 识别误入单封邮件详情子屏 `inMailSubscreen and not onMail` 后有界 `<2` 次调 `nav.tapBackArrowOrKey` 退回列表发 `daily_mail_detail_back` 并立即一键领取，根治空退；叠加 Wave 56.92 16:9/720p 多签红点与主城掉点重试）
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（Wave 56.100 Ops Wave 65：`guide_centered_building_tap` 清零 `_guideAwaitingTransition`/`_guideCloudSettleTicks` 消除 11s 误等云雾过场，`follow_guide` 消费 `radial_training_busy` 即刻让行 `troop_training_busy` 杜绝 `no_action_yield`；`chapter_tasks` 补齐 3 签联证并在 `missions_modal_handoff` 前先领可见章节绿钮发 `guide_chapter_claimed` = `S` 且绝不抢领日常签；叠加 Wave 56.98 确认阻塞让行）
│   ├── mod_intel.lua                  # 灯塔情报（Wave 56.101 Ops Wave 66：`march_deploy_confirm_blocked` 升级为 `rt.persist` 阶梯退避 `{240,480,720,900}` 干净完结清零；`handleStaminaOrQueueFullModal` 回写 `onQueueFull` 返回的升阶 `cdSec`/`streak` 同步 `intel_march_queue_full_exit` 消除陈旧 `600s`；`sExit` 点 `hud_city_btn` 后增设 3 拍 `intel_city_return_settle` 云雾过渡稳帧防止半途 `key:back` 弹出退出游戏窗；叠加 Wave 56.99 暴风雪重试与 `world_switch_busy`）
│   ├── mod_research.lua               # 学院研究（Wave 56.101 Ops Wave 66 / `mumu1` `2f7c`：`loop_research_enter` 在跳科研所后①可见科技详情窗直交 `sTree`（`research_enter_node_modal_handoff`）、②离城遇通用关窗 `X` 有界 `<2` 闭窗不增 `phase`（`research_enter_dismiss_modal`）使次帧顺入科技树、③`research_claim_bubble`/`research_radial_retry` 仅限主城且点轮盘后离城稳等最多 2 拍 `research_open_settle`；叠加 Wave 56.96 快捷队列稳帧）
│   ├── mod_hero.lua                   # 英雄招募与养成（Wave 56.83 `ISS-c2cef60b` 技能升级 `btn_hero_skill_upgrade_blue` 改为 `afterMs=0` 落指即刻上报 `hero_skill_up` 再休眠 `delay+420`，避免切片尾截断丢失产出遥测；含 Wave 56.81 `hero_detail_prev_arrow` 与 3 标签装备红点）
│   └── mod_exploration.lua            # 探险推图与挂机收益领取（Wave 56.102 Ops Wave 67 / `mumu2` `193755_2821`：`sHub` 挂机箱冷却检查接入瞬态 `tracker.qqExploreChestCapped` 一次性绕过 `isExploreChestReady(r)`（发 `explore_chest_qq_capped_override`，使 VIP1 7h 满箱不被 `idleChestMinHours=8h` 跳过），并于领箱/空箱/关窗/`resetFlow` 清零；叠加 Wave 56.90 竞技场战后脱出与 Wave 56.87 `explore_idle_chest_full`）
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.6.0 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY` + 全部模块）
    ├── whiteout-autoloop/             # v1.50.102 — 主力「自循环」自包含脚本（script.lua + manifest.json，Wave 56.102 / Ops Wave 67：`mumu1:ISS-fc52ca88` + `mumu2_201310_28dc` `活跃激励` 金箱 `attach="bottom"` 三端修复（`3/3 TP, 0/2,012 + 0/120 FP`）+ `qq_daily_sweep` 多行重开 `<3` & 领奖庆祝弹窗内联关闭 + `mumu2` `193755_2821` `sExploreEnter → sExpEnter` 拼写根治与 VIP1 7h 满箱绕过 8h 冷却；524 锚点，54/54 套件 379/379 场景六组合全绿，`crossSliceGlobalCount = 0`，`policyHash: 739f3b0ac8b1a6f3`）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+ / 1.4.0 Clean-VM Ready）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.102`，内嵌 `gmRuntime v2.6.0` + Wave 60 `ESC-65` 全量付费栏护盾 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `自循环.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线 + Wave 46 声明式经济策略门禁**：严格不点击任何消耗钻石或现金的按钮（`cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 永久 `hard_forbidden`），并在加速、商店、游荡商人、按需补货与英雄养成关键消耗点接入 `rt.canSpend()`/`rt.commitSpend()` 策略图谱门禁与 `[GM_TRACE] economy_spend` / `economy_spend_blocked` 遥测审计。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.6.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败指数退避、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning / 0 safety violation / `crossSliceGlobalCount = 0`）。
