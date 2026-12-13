# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── gmide.conditions.json              # Wave 50/51/Ops Wave 40–62 声明式模块执行条件与参数化输入策略（`policyHash: 739f3b0ac8b1a6f3`，Ops Wave 62 将 `world_gather.cooldownSec` 由 `480s` 提至 `600s` 并保留 `targetMineLevel=6` 及全部其余 12 项既有运营策略原样，`0` 可执行建议，打包时自动编译内嵌至 `_G.GM_MODULE_POLICY`）
├── gmide.economy.json                 # Wave 46 声明式游戏经济与消耗品策略图谱（P0 现金/霜星/钻石永久硬锁 + 用户 Dashboard Tab 6 规则，打包时自动编译内嵌至 `_G.GM_ECONOMY_POLICY`）
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致）
├── modules/whiteout/                  # 35 个共享业务与基础模块（Lua 5.2.4）
│   ├── common_anchors.lua             # 542 个无损 projection 多点色锚点（显式 capture + 9 区域 attach + strictRegion，0% 误触发；Wave 56.116 Ops Wave 81：新增 8 枚无损锚点——`explore_idle_chest_pill_green` 下半部抗光晕/抗抗锯齿静态绿 `领取` 胶囊（8/8 跨分辨率 TP, 0 FP）、`modal_march_troop_ratio_confirm_blue` (`sim=96`, 4/4 TP 拒斥 `无网络` 与 `确认退出游戏吗?`) + `modal_march_troop_ratio_dont_remind_box`（4/4 TP）、`intel_pin_completed_check_v2` 烈焰完成绿勾（0/1,042 FP）以及抗红闹钟高阶钉 `intel_pin_gold_swords` / `intel_pin_blue_swords_v2` / `intel_pin_purple_tent` / `intel_pin_purple_skull_v2`）
│   ├── common_nav.lua                 # 全局打断与通用返回/导航（Wave 56.116 Ops Wave 81 / `mumu2:ISS-1e6f5d4b`：针对 `btn_world_march_deploy_blue` 触发的零消费兵种配比提示窗（`矛兵人数过少`），新增 4 因子硬安全门控（近 3 轮派兵 + 零钻石/加速/商店锚点 + `modal_march_troop_ratio_confirm_blue` `sim=96` + `modal_march_troop_ratio_dont_remind_box`）先勾选 `[ ] 今日不再提示！` 再点右蓝 `出征`（其余任意 2 按钮确认窗仍严守左橙 `取消`）；同步为跨切片竞技场战后结果屏补充 `arena_combat_active_until_ts` 交接让行）
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.114 Ops Wave 79 / `mumu1:ISS-275cc162`：`readDailySnapshot` 判定 `snap.arena` 前交叉校验同行（`<=95*sy`）无 `quick_queue_daily_alliance_icon_v4/v3/v2/v1`，彻底防滑上 `联盟捐献` 误撞竞技场；叠加 Wave 56.92 同行校验与 Wave 56.86 `classifyBuilder1State`）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语（Wave 56.106：`exitFormation` 接入 `nav.isArenaChallengeList`）
│   ├── shared_march.lua               # S7 通用野外行军、免费体力与集结派兵共享原语（Wave 56.103 Ops Wave 68：`isWildernessLocked` 尊重 `tracker.wildernessUnlockedConfirmed` 并在野外/搜索/编队界面自动登记已解锁；叠加 Wave 56.98 确认弹窗退回 `"confirm_blocked"`）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语（Wave 56.86 在 `isEventHubScreen` 接入三端页签无关标题 `events_regular_title_3res` 并显式排除 `探险竞技场` 等非活动子屏，根治 720p/16:9 横滑后 Tab-1 `日历` 离屏导致的活动中心脱识；含 Wave 56.82 比例横滑与 Wave 56.77 P0 付费盾）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语（Wave 56.92 `ISS-542a9079`：`isCurrencyHazardPresent` 对正白名单联盟币确认窗 `alliance_shop_confirm_header`+`btn_alliance_shop_buy_coin` 放行 `btn_diamond_instant_yellow` 移交 `verifySlotCurrency`+`r.canSpend` 判裁，并新增 `state.selectCounts` 永禁二周期 `REPEATING_ACTION_LOOP`）
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（Wave 56.116 Ops Wave 81 / `mumu1:ISS-0ddea134` + `mumu2:ISS-1e6f5d4b` + `mumu1:ISS-94b1cce3` + `mumu2:ISS-50716ee1` + `exploration` 60%→100%：0 新增闭包局部变量，① `loop_qq_daily_act` 解除 `探险挂机收益` 领箱对 `allowExplore`/战败锁的门控，在战败锁定/禁用期直接内联免费领箱（`explore_idle_chest_pill_green` 或右象限 `tutorial_hand_dr`/`dl` 遮挡兜底 `qq_daily_explore_chest_tap_hand` → `btn_explore_claim_chest`，严禁点 `btn_explore_battle`！）退出 `<` 并重开快捷队列连扫 `仓库补给`/`丰盛的招待`，同时为未知子屏补 1 拍 `qq_daily_subscreen_settle`；② `shouldDeferGatherForStaminaTasks` 在持续确认阻塞 `streak>=3` 跨切片释放 `world_gather`，情报中段让行提早至 `58s/7.5rd` 确保 720p 云雾归城零截断；③ `autoloop_hub` 依据持久化 `arena_combat_active_until_ts` 优先派发 `arena_live_combat_resume` (`group="arena"`) 抢占 `explore_live_combat_resume`、接入 `maxArenaNextBattleSliceSec=45`，并配一次性 `wave56116_qq_intel_migrated_v2` 自愈旧版滞留锁；支持 `rt.getSoloModule()` 79 大离线回归单测套件 535 场景 100% 全绿）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.110 Ops Wave 75 / `mumu2_20261210_071707_4293`：`loop_alliance_action` 新增 `st.allianceOpened`/`st.cityHudWaitTicks`/`st.reenterRetries`（0 新增局部变量），若点「联盟」后遇里程碑现金包等全局打断退回主城连续 `>=2` 拍，有界回弹 `sEnter` 重试（`<2` 次，发 `alliance_reenter_after_interrupt`）消除假空访（`1E`），耗尽重试即刻 `reenterExhausted=true` 退窗防死循环；叠加 Wave 56.103 阶梯退避与 Wave 56.99 非死锁关窗）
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
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先与快捷队列训兵（Wave 56.111 Ops Wave 76 / `ISS-e3aaa6d8` `#152`：`tryGetMoreRefillStep` 新增 `resetGetMoreVisitState`（仅确认弹窗消失后清零）+ 粘性关窗锁与 `key("back")` → `key_back_retry` → `get_more_close_stuck_abort` 升级链（0 续耗箱、缺 `X` 即回退 `key("back")`、连续 2 次 `visit_cap` 耗尽封顶），`loop_quick_troops_train` 为 `btn_building_radial_train` 增加 1 拍 `barracks_radial_train_settle` 稳帧杜绝连点落兵营 `木材` 钮误弹满条 `获取更多`；叠加 Wave 56.103 补货后兵营 `<4` 稳帧）、领主指令、零钻补货与队列加速
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.111 接入 `tryGetMoreRefillStep` `close_stuck` 快退与无窗 `resetGetMoreVisitState`；叠加 Wave 56.89 多标签零钻补货与 Wave 56.79 安全雪地拖移严禁黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.116 Ops Wave 81：进入实战持久化 `arena_combat_active_until_ts` (+180s) 并导出 `sCombat` 供跨切片 `arena_live_combat_resume` 规范上报 `arena_battle_done(resumed=true)` 消除 `exploration` 误派空访，同时在 `elapsedSec > 45s` 时于第 2 场开战前优雅让行 `arena_next_battle_slice_yield`；叠加 Wave 56.114 稳帧与 Wave 56.106 零消费护栏）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.85 Ops Wave 50：并行上报规范契约事件 `shop_exchange_done` / `shop_free_refresh`，无安全槽无免费刷新退窗映射 `store_done` `reason="no_free_refresh"` 对齐 `gameProfile.js`；叠加 Wave 56.84 木/铁安全槽扩容、落指前红字价拦截、6 槽分格兜底、16:9 免费刷新与 Tab-1/Tab-2 切页，内置 `soloModule="store"` 10 场景单测；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/成长/章节领取、7 日签到/登录好礼、常规活动、VIP、邮件、丰收与欢宴、联盟红包（Wave 56.109 Ops Wave 74 / `ISS-df2a8fe1` `#147`：`registerCheckinFlow` 延长开窗等待 `delay+850`、首入 `登录好礼` 吸收 1 拍 `daily_checkin_panel_settle` (`450ms`) 后仅点安全左列免费金光（`x<=420`, 距 `US$0.99`/`史诗` `>450px`），校验领奖消散并支持同位 `<=2` 次吞点重试与 `<=4` 次跨天连领，顽固金光发 `daily_checkin_glow_persisted` 快退并入退避；叠加 Wave 56.107 VIP2 金盾与免费每日宝箱闭环及常规活动预算让行）
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（Wave 56.115 Ops Wave 80 / `mumu2:ISS-d58f2cde`：0 新增局部变量，① Priority 0e `onWorldBeastSearchUi` 排斥 `<` 与探险 UI 杜绝 `小队设置` 蓝 `一键上阵` 误判 `btn_world_search_blue` 假 `guide_march_queue_full_yield`；② Priority 3b1 接管无手势探险大厅，自循环允许时零闭窗直交 `explore_hub_handoff → loop_exp_hub`、晚切片/禁用时单 `<` 退 0 弹跳，独立模式直点 `btn_explore_battle`；叠加 Wave 56.114 `<` 子屏立断云雾稳帧）
│   ├── mod_intel.lua                  # 灯塔情报（Wave 56.116 Ops Wave 81 / `mumu1:ISS-94b1cce3` + `mumu2:ISS-1e6f5d4b` + `mumu2:ISS-50716ee1`：新增烈焰完成勾 `intel_pin_completed_check_v2` 优先领奖与抗红闹钟 `gold_swords`/`blue_swords_v2`/`purple_tent`/`purple_skull_v2` 钉；新增 `btn_intel_goto_view_blue` 单击 1 拍 `intel_goto_view_settle` 消除 2x 连点膨胀；新增 `btn_world_beast_attack_orange` 后 3 拍 `intel_march_deploy_wait`，静默满队掉回大地图即发 `intel_world_attack_no_deploy` 立即关闭仍悬停目标卡（`intel_reopen_after_no_deploy`）并置 `suppressWorldCardReentry` 杜绝 `loop_intel_map↔loop_intel_act` 乒乓、切零行军剑钉优先或规范 `march_queue_full` 退窗；未知确认窗取消后有界 1x 拉黑跳钉重扫；配合 `58s/7.5rd` 提前让行杜绝 720p `STUCK_IN_EXIT_STATE`）
│   ├── mod_research.lua               # 学院研究（Wave 56.111 接入 `tryGetMoreRefillStep` `close_stuck` 快退与无窗 `resetGetMoreVisitState`；叠加 Wave 56.108 节奏感知 `w61.shouldYieldMidFlow(r,68,6.0)` 与 Wave 56.105 `maxSliceResearchSec=36s`）
│   ├── mod_hero.lua                   # 英雄招募与养成（Wave 56.108 Ops Wave 73 / `mumu2_20261210_040713_eedb`：`sDetail` 干净详情页顶部（严格位于升星/故事/技能/获取更多子窗外，覆盖 `hero_star_up_exit` 返页与启动新子流前）及 `sRecruit` 完成首抽后均接入节奏感知 `shouldYieldForSliceBudget(72s/4.5rd)` 优雅回城统一写 `45s` 短冷；叠加 Wave 56.107 720p 关抽屉稳帧与翻页让行）
│   └── mod_exploration.lua            # 探险推图与挂机收益领取（Wave 56.116 Ops Wave 81：`findExploreIdleChest` 增补下半部抗光晕静态绿 `领取` 胶囊 `explore_idle_chest_pill_green` 并新增右象限 `tutorial_hand_dr`/`dl` 遮挡兜底 `explore_chest_tap_hand`（严格隔离底部 `btn_explore_battle`）；叠加 Wave 56.102 `tracker.qqExploreChestCapped` 与 Wave 56.90 竞技场战后脱出）
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.6.0 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY` + 全部模块）
    ├── whiteout-autoloop/             # v1.50.116 — 主力「自循环」自包含脚本（script.lua + manifest.json，Wave 56.116 / Ops Wave 81 / `mumu1:ISS-0ddea134` + `mumu2:ISS-1e6f5d4b` + `mumu1:ISS-94b1cce3` + `mumu2:ISS-50716ee1` + `exploration` 60%→100%：战败锁期间 `qq_daily` 内联免费领 `探险挂机收益` 宝箱（含右象限 `tutorial_hand_dr` 遮挡兜底）并重开连扫 + 4 因子零消费 `矛兵过少` 确认窗勾选 `今日不再提示！` 并点蓝 `出征` + 烈焰完成勾与抗红闹钟剑/帐/骷髅钉 + `goto_view` 单击稳帧、防乒乓静默满队回退与 `58s/7.5rd` 720p 归城裕度 + 跨切片 `arena_live_combat_resume` 持久所有权与第 2 场晚切片让行 + 一次性 `wave56116_qq_intel_migrated_v2`；542 锚点，79/79 套件 535/535 场景全绿，43/43 独立模块覆盖，`crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, `policyHash: f6ca01db1d6ac19e`）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+ / 1.4.0 Clean-VM Ready）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.116`，内嵌 `gmRuntime v2.6.0` + Wave 60 `ESC-65` 全量付费栏护盾 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `自循环.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线 + Wave 46 声明式经济策略门禁**：严格不点击任何消耗钻石或现金的按钮（`cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 永久 `hard_forbidden`），并在加速、商店、游荡商人、按需补货与英雄养成关键消耗点接入 `rt.canSpend()`/`rt.commitSpend()` 策略图谱门禁与 `[GM_TRACE] economy_spend` / `economy_spend_blocked` 遥测审计。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器），基于 `gmRuntime v2.6.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败指数退避、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning / 0 safety violation / `crossSliceGlobalCount = 0`）。
