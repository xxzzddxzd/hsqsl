# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── gmide.conditions.json              # Wave 50/51/Ops Wave 40–62 声明式模块执行条件与参数化输入策略（`policyHash: 739f3b0ac8b1a6f3`，Ops Wave 62 将 `world_gather.cooldownSec` 由 `480s` 提至 `600s` 并保留 `targetMineLevel=6` 及全部其余 12 项既有运营策略原样，`0` 可执行建议，打包时自动编译内嵌至 `_G.GM_MODULE_POLICY`）
├── gmide.economy.json                 # Wave 46 声明式游戏经济与消耗品策略图谱（P0 现金/霜星/钻石永久硬锁 + 用户 Dashboard Tab 6 规则，打包时自动编译内嵌至 `_G.GM_ECONOMY_POLICY`）
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 35 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 531 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；Wave 56.107 Ops Wave 72 + Pillar 2C/2D Addendum：新增数字/红点无关金色激活态 VIP 锚点 `hud_btn_vip_active_gold`（`capture={720,1280}`, `attach="top"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, `tapOffset={46,-9}`，Tier 2 全语料实证 **73/73 TP score=1.0** 贯通 `mumu2 720×1280` + `phone 1440×3200`、**0/2,014 + 0/122 golden_corpus = 0.00% FP**），新增免费每日 VIP 宝箱（`VIP每日免费礼包`）绿钮 `btn_vip_daily_free_chest_green`（`capture={720,1280}`, `attach="bottom_right"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, `y2=815` 距 `US$9.99` `BtnBuy` `>=190px/@720p`、全语料 + `golden_corpus` **0% FP**），并审计收紧 `hud_btn_vip`（`similarity=92`, `strictRegion=true`, `minScore=0.95`, `fallback=false`，消除 `y=135` 雪顶 FP，1,473/1,473 灰 VIP 0 异常点）！）
│   ├── common_nav.lua                 # 全局打断与通用返回/导航（Wave 56.106 Ops Wave 71 / `mumu2_20261210_003212_bd98` P0 零消费加固：新增集中判定 `isArenaChallengeList`（标题头/宝箱头/`modal_upgrade_close_x`+交叉剑三重冗余，严格排除主城/野外 HUD）与 `isArenaResultScreen`（统一识别胜利/战败返回 `outcome="victory"|"defeat"`），双双纳入 `inSubscreen` 并严格禁止通用 `btn_confirm_green` 在任意 `modal_upgrade_close_x`/竞技场上下文触发（同步屏蔽 `btn_confirm_blue` 于竞技场上下文），全局结算打断统一安全点底部 `点击任意位置退出` `(720,3085,attach="bottom")` 远离橙色 `获得传说英雄` 付费条；叠加 Wave 56.103 `confirmWildernessUnlocked`）
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.92 Ops Wave 57：`readDailySnapshot` 强制要求 `quick_queue_arena_icon` 与 `quick_queue_arena_go_red` 同行 (`<=95*sy`) 根治 720p 下滑后非竞技场行误撞竞技场；叠加 Wave 56.86 `classifyBuilder1State` 与 Wave 56.84 `scrollDailyTabDown`）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语（Wave 56.106：`exitFormation` 接入 `nav.isArenaChallengeList`）
│   ├── shared_march.lua               # S7 通用野外行军、免费体力与集结派兵共享原语（Wave 56.103 Ops Wave 68：`isWildernessLocked` 尊重 `tracker.wildernessUnlockedConfirmed` 并在野外/搜索/编队界面自动登记已解锁；叠加 Wave 56.98 确认弹窗退回 `"confirm_blocked"`）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语（Wave 56.86 在 `isEventHubScreen` 接入三端页签无关标题 `events_regular_title_3res` 并显式排除 `探险竞技场` 等非活动子屏，根治 720p/16:9 横滑后 Tab-1 `日历` 离屏导致的活动中心脱识；含 Wave 56.82 比例横滑与 Wave 56.77 P0 付费盾）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语（Wave 56.92 `ISS-542a9079`：`isCurrencyHazardPresent` 对正白名单联盟币确认窗 `alliance_shop_confirm_header`+`btn_alliance_shop_buy_coin` 放行 `btn_diamond_instant_yellow` 移交 `verifySlotCurrency`+`r.canSpend` 判裁，并新增 `state.selectCounts` 永禁二周期 `REPEATING_ACTION_LOOP`）
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（Wave 56.107 Ops Wave 72 + Pillar 2C/2D Addendum：① `w61` 补齐 `events(66s)`/`vip(72s)`/`hero(64s)`/`standby_wake(76s)` 晚切片守卫（0 新增顶层局部变量）及 `events`/`hero` 中段 `>=76s` 优雅让行短冷 `45s`；② `w62` 引入连败阶梯探险战力升级点 `explore_defeat_upgrade_pts`（2/5/8/12 点）且 `hero_upgraded` 解锁保留 `explore_defeat_streak`，新增 `isVipDailyClaimedLocked` + `vip_daily_claimed_cooldown`（`14400s` 持久化 `vip_daily_claimed_until_ts` 门控 Priority 2b & `standby_wake` + `qaExtraLocks.vip`）；③ `INTEL_MARCH_QUEUE_FULL_SCHEDULE` 升至 `{900,1800,2700,3600}`、`EMPTY_BACKOFF_SCHEDULE.vip={3600,7200,14400}`、`qq_daily_handoff→hero` 关抽屉延至 `delay+550` 且 `qq_daily_handoff→intel` 尊重满队连击冷却；支持 `rt.getSoloModule()` 59 大离线回归单测套件 440 场景六组合 100% 全绿）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.103 Ops Wave 68 / `mumu1` `53fb`/`e15e`：`alliance.chest` 空访接入 `alliance_chest_empty_streak` `{1800,3600,5400}` 阶梯退避并同步透传 `alliance_gated_standby_streak` 升频冷却至 `alliance_pipeline`，任意联盟有效产出立即清零双连击；叠加 Wave 56.99 非死锁 `dismissWarehouseModal` 与 12h 超时退避）
│   ├── mod_gather.lua                 # M_gather 独立野外采集与打野模块（Wave 56.107 Ops Wave 72：`recordQueueFullBackoff` 在 `base>=600` 升级至 `{1.5,3.0,4.5,6.0}` 上限 `3600s`（`900→1800→2700→3600s`，`base<600` 保持不变）；叠加 Wave 56.106 慢云雾 `maxEnterTicks 7→12` 与 `sExit→sEnter` 单次恢复）
│   ├── mod_hero_equip.lua             # M_hero Lv.15+ 英雄装备（`快速穿戴`/`专属装备激活`/免费经验强化，严禁 `一键脱下` 与 `前往获取`，完整兼容 Lv.<15 `equip_tab_padlock_lv15` 6h 退避）与特训营共鸣模块（Wave 56.52 + Wave 56.65 `ISS-bc51e6f5`）
│   ├── mod_ranked_events.lua          # N_ranked_events 周期冲榜（最强王国/发展冲刺）与转盘免费领奖模块（Wave 56.86 完整对齐 `shared_event_claim.stepClaim` 返回码 `tab_switched`/`tab_swiped`/`dismissed_banner`/`paid_hazard_skipped`/`event_claim_done`/`event_claim_empty`，全扫无免费项规范上报 `reason="no_claimable"` 并回写 `>=2h` 联动退避，保留 `duration_cap` 与超时未掩盖）
│   ├── mod_auto_rally.lua             # N_auto_rally 联盟 8 小时自动加入集结开启与定时续期模块（Wave 56.88：改用 Clean-VM `nav.persistSet` 并在切入 `sExit` 前即刻落盘 `auto_rally_enabled_ts` 与规范 `auto_rally_locked` 遥测，防止切片尾截断误判 `empty_exit`）
│   ├── mod_bank_embassy.lua           # N_bank_embassy 大使馆互助、快捷队列日常待办绿勾免费领与银行零存钻护栏模块（Wave 56.105 Ops Wave 70：新增 `isFeastModalOpen` 与 `stepBankEmbassy` 经 `tapWhitelistedCommit` 安全领取/预演 `丰盛的招待`（严格尊重 `dryCommit`）或安全退幕，确保 4h 周期流落入宴会弹窗亦 0 滞留 0 消费）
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
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先与快捷队列训兵（Wave 56.103 Ops Wave 68 / `mumu2` `b5b7`：补货后兵营 `maxNoBtnSettle` 由 `3` 提至 `4`（+1 拍 `400ms` 淡出稳帧）；叠加 Wave 56.100 P0 零耗钻互斥前置与 Wave 56.98 确认弹窗回滚）、领主指令、零钻补货与队列加速
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.89 接入共享 `modCityOps.tryGetMoreRefillStep` 多标签抗提示零钻补货；保留 Wave 56.79 P0 `ISS-3ad1173b` 安全雪地拖移避开右上付费栏与严禁黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.106 Ops Wave 71 / `mumu2_20261210_003212_bd98`：全状态接入 `nav.isArenaChallengeList` 与 `nav.isArenaResultScreen`，战败与胜利均即刻退出 `arena_combat` 临界区并仅点安全底部 `(720,3085,attach="bottom")` 退屏上报 `arena_battle_done(outcome="victory"|"defeat")`；叠加 Wave 56.95 常规活动/货车互斥与 P0 零消费护栏）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.85 Ops Wave 50：并行上报规范契约事件 `shop_exchange_done` / `shop_free_refresh`，无安全槽无免费刷新退窗映射 `store_done` `reason="no_free_refresh"` 对齐 `gameProfile.js`；叠加 Wave 56.84 木/铁安全槽扩容、落指前红字价拦截、6 槽分格兜底、16:9 免费刷新与 Tab-1/Tab-2 切页，内置 `soloModule="store"` 10 场景单测；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/成长/章节领取、7 日签到/登录好礼、常规活动、VIP、邮件、丰收与欢宴、联盟红包（Wave 56.107 Ops Wave 72 + Pillar 2C/2D Addendum：`registerVipFlow` `sEnter` 串联 `hud_btn_vip→hud_btn_vip_active_gold→signal_hud_vip_red` 支持金色激活态 VIP，`sClaim` 新增受 `isVipSpendHazardOpen` 守卫的免费每日 VIP 宝箱 `btn_vip_daily_free_chest_green`、安全左下 `(120,3060,bottom)` 退奖横幅 `prompt_tap_to_exit`（`daily_vip_dismiss_reward_banner`）、规范 `daily_vip_done` 遥测与 `onClaimed` 回调；`registerEventsFlow` `sClaim` 接入 `shouldYieldForSliceBudget` 优雅让行短冷 `45s`；叠加 Wave 56.101 邮件详情子屏回退领取）
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（Wave 56.104 Ops Wave 69：实时 `used<max` 放行与野外派兵同步清零 `gather_queue_full_streak` 与 `intel_march_queue_full_streak`；叠加 Wave 56.103 `guide_chapter_claimed` 清探险任务标记）
│   ├── mod_intel.lua                  # 灯塔情报（Wave 56.103 Ops Wave 68 / `mumu1_20261209_210901_b5fd`：追踪 `st.reachedWorld` + `nav.confirmWildernessUnlocked` 杜绝已解锁账号退出误锁 `wilderness_locked` 10m；`sExit` 回城云雾稳帧提至 `cityReturnSettleTicks < 5` (`5×450ms`) 并将 `dismiss_intel_modal_backdrop` 迁离 `hud_temp_badge` 至安全左上雪地 `(200,360,attach="top")`；叠加 Wave 56.101 确认阻塞阶梯退避与 5 阶满队同步）
│   ├── mod_research.lua               # 学院研究（Wave 56.105 Ops Wave 70 / `mumu2_20261209_233821_53c7`：在 `loop_research_tree` 切下一标签或继续滑屏前接入 `opts.shouldYieldForSliceBudget`，预算将尽时发 `research_slice_budget_yield` 并经 `sExit` 干净回城，输出忙中性无毒退因 `prereq_locked_slice_budget`/`slice_budget_busy` 仅写 `45s` 短冷却供下切片鲜扫；叠加 Wave 56.104 前置锁定页签提前停滑 `research_scroll_early_stop`）
│   ├── mod_hero.lua                   # 英雄招募与养成（Wave 56.107 Ops Wave 72：`sEnter` 关滞留快捷队列不扣 `enterMisses` + `signal_hud_hero_red` 兜底 + 4/5 拍 450ms 主城稳帧根治 720p `qq_daily_handoff→hero` 误跳；`sList`/`sDetail` 接入 `shouldYieldForSliceBudget` 翻页前优雅回城仅冷 `45s`；叠加 Wave 56.83 技能升级落指即报）
│   └── mod_exploration.lua            # 探险推图与挂机收益领取（Wave 56.102 Ops Wave 67 / `mumu2` `193755_2821`：`sHub` 挂机箱冷却检查接入瞬态 `tracker.qqExploreChestCapped` 一次性绕过 `isExploreChestReady(r)`（发 `explore_chest_qq_capped_override`，使 VIP1 7h 满箱不被 `idleChestMinHours=8h` 跳过），并于领箱/空箱/关窗/`resetFlow` 清零；叠加 Wave 56.90 竞技场战后脱出与 Wave 56.87 `explore_idle_chest_full`）
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.6.0 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY` + 全部模块）
    ├── whiteout-autoloop/             # v1.50.107 — 主力「自循环」自包含脚本（script.lua + manifest.json，Wave 56.107 / Ops Wave 72 + Pillar 2C/2D Addendum：5 大支柱尾截断清除与可靠性加固 — `events`/`vip`/`hero`/`standby_wake` 晚切片守卫及 `events`/`hero` 中段预算优雅让行 + 无损金色 `hud_btn_vip_active_gold`（73/73 TP 0 FP）与加固 `hud_btn_vip` + 免费每日 VIP 宝箱 `btn_vip_daily_free_chest_green` / 安全左下 `prompt_tap_to_exit` 退奖 / 规范 `daily_vip_done` / `vip_daily_claimed_cooldown` 14400s / `EMPTY_BACKOFF_SCHEDULE.vip={3600,7200,14400}` + `qq_daily_handoff→hero` 关抽屉稳帧 + 连败阶梯探险战力升级点 `explore_defeat_upgrade_pts` 保留连败计数 + Lv.5+ 持续满队 `{900,1800,2700,3600}` 与 `qq_daily_handoff→intel` 满队连击冷却护盾；531 锚点，59/59 套件 440/440 场景六组合全绿，`crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, `policyHash: 739f3b0ac8b1a6f3`）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+ / 1.4.0 Clean-VM Ready）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.107`，内嵌 `gmRuntime v2.6.0` + Wave 60 `ESC-65` 全量付费栏护盾 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `自循环.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线 + Wave 46 声明式经济策略门禁**：严格不点击任何消耗钻石或现金的按钮（`cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 永久 `hard_forbidden`），并在加速、商店、游荡商人、按需补货与英雄养成关键消耗点接入 `rt.canSpend()`/`rt.commitSpend()` 策略图谱门禁与 `[GM_TRACE] economy_spend` / `economy_spend_blocked` 遥测审计。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.6.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败指数退避、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning / 0 safety violation / `crossSliceGlobalCount = 0`）。
