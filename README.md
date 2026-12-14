# 寒霜启示录（Whiteout Survival / `com.gof.global`）gmIDEv2 自动化脚本库

基于 **gmIDEv2** 架构（**Lua 5.2.4** + **`gmRuntime v2.4.0`** 微内核 + 无损 `projection` 9 区域跨分辨率多点找色锚点）构建的《寒霜启示录》模块化与自包含自动化脚本集合。

## 目录结构

```text
.
├── gmide.conditions.json              # Wave 50/51/Ops Wave 40–62 声明式模块执行条件与参数化输入策略（`policyHash: 739f3b0ac8b1a6f3`，Ops Wave 62 将 `world_gather.cooldownSec` 由 `480s` 提至 `600s` 并保留 `targetMineLevel=6` 及全部其余 12 项既有运营策略原样，`0` 可执行建议，打包时自动编译内嵌至 `_G.GM_MODULE_POLICY`）
├── gmide.economy.json                 # Wave 46 声明式游戏经济与消耗品策略图谱（P0 现金/霜星/钻石永久硬锁 + 用户 Dashboard Tab 6 规则，打包时自动编译内嵌至 `_G.GM_ECONOMY_POLICY`）
├── gmide.profile.json                 # Wave 56.121 (Ops Wave 86) 声明式多语言游戏配置（v1.0，`defaultLocale: "zh-Hans"`, `supportedLocales: ["zh-Hans", "en"]` + 全量跨语言 P0 零消费关键词表）
├── gmide.i18n-debt.json               # Wave 56.122 (Ops Wave 87) 历史单语遗留锚点冻结白名单（只减不增硬门禁；Wave 56.133 降至 347 枚 <= 348, `debtGrowthCount = 0`）
├── 自循环.lua                         # 顶层主入口（与 drafts/whiteout-autoloop/自循环.lua 字节一致，`v1.50.133`）
├── modules/whiteout/                  # 35 个共享业务与基础模块（Lua 5.2.4，业务状态机 0 条 `if locale ==` 分支）+ 模块化 `locales/` 覆盖层
│   ├── locales/                       # Wave 56.121 (Ops Wave 86) 声明式多语言词典与最小覆盖锚点（自动编译内嵌至 `package.preload["__gm_i18n_bundle"]`，0 全局变量）
│   │   ├── zh-Hans/strings.json       # 中文权威语义词典（24 键：10 项文本型 P0 零消费护盾 + 核心 UI 动作 + 情报胜算预警）
│   │   └── en/                        # 英文 `strings.json`（24 键）+ `anchors.lua`（10 项迟发 P0 零消费护盾 + 1 项情报临界胜算预警 `textKey` 语义覆盖零捏造色值 + 6 枚实机 `mumu3` 720p 无损提取并经全库锁 0.00% FP 验证的英文像素覆盖：`btn_skip`、`btn_skip_snow`、`btn_panel_back`、`chapter_header_title`、`btn_claim_all_green`、`btn_hero_recruit_entry`）
│   ├── common_anchors.lua             # 562 个无损 projection 多点色锚点（Wave 56.133 Ops Wave 98：全量 38 枚 P0 零消费护盾 100% 跨语言覆齐 `zeroSpendGapCount = 0`、198 枚纯视觉 Tier-0 `universal` 与 17 枚完整双语 `localized` 锚点——升级 `btn_explore_quick_deploy` 为零文字零梯度底缝（1/1 TP, 0/690 FP），新增零文字纯视觉 `hero_list_sort_dropdown`（6/6 TP, 0/685 FP）、`hero_recruit_preview_icon`（2/2 TP, 0/689 FP）与 `btn_explore_battle_universal`（6/6 TP 贯通中英 1440p/720p, 0/693 FP），微调 `tutorial_hand_dl` `sim=91->89`（4/4 EN TP, 0 新 FP），遗留债务降至 347<=348 只减不增）
│   ├── common_nav.lua                 # 全局打断与通用返回/导航（Wave 56.133 Ops Wave 98：`tapBackArrowOrKey` `key:back` 同步升级至 2 拍 `dismiss_settle` 根治慢 720p 退城过冲弹出退出游戏确认窗，`isMailScreen` 排斥英雄列表/招募杜绝 `btn_mail_claim_all` EN FP，`isArenaScreen` 排斥 `btn_explore_battle*`；全量接入纯视觉 `hero_list_sort_dropdown`/`hero_recruit_preview_icon`）
│   ├── shared_queue.lua               # S5 左侧快捷队列三标签状态感知与安全跳转原语（Wave 56.114 Ops Wave 79 / `mumu1:ISS-275cc162`：`readDailySnapshot` 判定 `snap.arena` 前交叉校验同行（`<=95*sy`）无 `quick_queue_daily_alliance_icon_v4/v3/v2/v1`，彻底防滑上 `联盟捐献` 误撞竞技场；叠加 Wave 56.92 同行校验与 Wave 56.86 `classifyBuilder1State`）
│   ├── shared_formation.lua           # S6 通用英雄与兵种编队共享原语（Wave 56.106：`exitFormation` 接入 `nav.isArenaChallengeList`）
│   ├── shared_march.lua               # S7 通用野外行军、免费体力与集结派兵共享原语（Wave 56.133 Ops Wave 98：`isMarchDeployScreen` 同步接入纯视觉 `hero_list_sort_dropdown` 与 `hero_recruit_preview_icon` 排斥英雄列表/招募；叠加 W56.132/W56.103/W56.98 护盾）
│   ├── shared_accel.lua               # S8 通用免费加速弹窗安全加速器共享原语
│   ├── shared_event_claim.lua         # S9 通用活动红点与免费领奖原语（Wave 56.86 在 `isEventHubScreen` 接入三端页签无关标题 `events_regular_title_3res` 并显式排除 `探险竞技场` 等非活动子屏，根治 720p/16:9 横滑后 Tab-1 `日历` 离屏导致的活动中心脱识；含 Wave 56.82 比例横滑与 Wave 56.77 P0 付费盾）
│   ├── shared_shop.lua                # S10 零氪商店安全买手与免费刷新共享原语（Wave 56.92 `ISS-542a9079`：`isCurrencyHazardPresent` 对正白名单联盟币确认窗 `alliance_shop_confirm_header`+`btn_alliance_shop_buy_coin` 放行 `btn_diamond_instant_yellow` 移交 `verifySlotCurrency`+`r.canSpend` 判裁，并新增 `state.selectCounts` 永禁二周期 `REPEATING_ACTION_LOOP`）
│   ├── mod_autoloop.lua               # 「自循环」感知调度器（Wave 56.133 Ops Wave 98 / `mumu3:ISS-0089af36`：0 新增闭包局部变量、0 条语言分支，接入纯视觉 `hero_list_sort_dropdown`/`hero_recruit_preview_icon`/`btn_explore_battle_universal` 与 `guide -> hero_screen_handoff`/`hero_screen_deferred` 双向交接、英雄有效进展秒醒主线 `hero_progress_wakes_guide` 及空访 600s 防循环冷却；支持 `zh-Hans` 94/94（639）+ `en` 101/101（668）= 195/195（1,307/1,307）双语离线回归矩阵 100% 全绿）
│   ├── mod_alliance.lua               # M_alliance 独立联盟中心、领地仓库与无盟自动申盟模块（Wave 56.118 Ops Wave 83 / `mumu2:ISS-179dad76`：`hasAnyDueSubflow` 新增主城浮动绿色握手互助气泡 `btn_city_embassy_help_bubble`（返回 `"hud_help_bubble"`），解决 720p 浮动互助/宝箱气泡物理遮挡 `signal_hud_alliance_red` 导致的漏判；叠加 Wave 56.110 打断回弹重试、Wave 56.103 阶梯退避与 Wave 56.99 非死锁关窗）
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
│   ├── mod_mobilization.lua           # N_mobilization 联盟总动员零消费领奖与白名单安全接单闭环（Wave 56.131 Ops Wave 96 / `mumu1:ISS-70f2c194` — **37/39 = 94.9%**：新增 `isBuyConfirmGuardActive` 严格排斥 `mobilization_quest_modal_marker` 与退出取消确认窗（并修复 `isSpendHazardPresent` 下游绕过），新增 P0 护盾 #5 `rejectQuestRefreshZone` (`tx<=704*sx`) 硬禁左橙钮 `刷新任务`，接单优先使用零文字纯视觉 Tier-0 `universal` `mobilization_quest_accept_blue_v2`；叠加 Wave 56.89 活跃倒计时条守卫 `mobilization_task_active_timer`、蓝色野兽卡与 1h 活跃冷却；`solo_mobilization` 10 场景 + Wave 96 双语 7 场景全绿）
│   ├── mod_city_ops.lua               # 城内建设、熔炉优先、幸存者抵达与快捷队列训兵（Wave 56.132 Ops Wave 97 R6 / `mumu3:ISS-715f49a8`：Pre-QQ 确定性寻炉终极收敛——① 全量 Pre-QQ 建筑探测/滑后探点均配 2 拍 `furnace_drawer_settle` (`1550ms` + `delay+1150` ≈ 5.4s 实时宽限，快机首拍零延迟短路) 且 `powerJumpStage` 遇迟到抽屉 `hasAnyBuildUi` 直转 `sAct` 绝不误关；② 家具升级 CTA 规范上报 `city_ops_building_upgrade(kind="furniture")` + 累加 `cityUpgradesStarted` 并以 `furnace_furniture_upgraded` 干净收尾绝不回弹 `furnace_not_centered_yield`；③ 实证有效战力徽章 `(370,150)` 经抗光晕 `modal_bonus_overview_power_btn`→`modal_power_breakdown_marker` (`1100ms`×3 ≈ 5.2s) 零消费传送直达可升建筑，兜底单滑 `563–576px/600ms` (`afterMs=delay+1900`) 杜绝绕边公转）、领主指令、零钻补货与队列加速
│   ├── mod_hospital.lua               # 医务所伤兵免费治疗（Wave 56.111 接入 `tryGetMoreRefillStep` `close_stuck` 快退与无窗 `resetGetMoreVisitState`；叠加 Wave 56.89 多标签零钻补货与 Wave 56.79 安全雪地拖移严禁黄色 `立即完成`）
│   ├── mod_arena.lua                  # 探险/万国远征竞技场每日免费挑战（Wave 56.116 Ops Wave 81：进入实战持久化 `arena_combat_active_until_ts` (+180s) 并导出 `sCombat` 供跨切片 `arena_live_combat_resume` 规范上报 `arena_battle_done(resumed=true)` 消除 `exploration` 误派空访，同时在 `elapsedSec > 45s` 时于第 2 场开战前优雅让行 `arena_next_battle_slice_yield`；叠加 Wave 56.114 稳帧与 Wave 56.106 零消费护栏）
│   ├── mod_store.lua                  # N_store 游荡商人 / 神秘商店零消费兑换（Wave 56.85 Ops Wave 50：并行上报规范契约事件 `shop_exchange_done` / `shop_free_refresh`，无安全槽无免费刷新退窗映射 `store_done` `reason="no_free_refresh"` 对齐 `gameProfile.js`；叠加 Wave 56.84 木/铁安全槽扩容、落指前红字价拦截、6 槽分格兜底、16:9 免费刷新与 Tab-1/Tab-2 切页，内置 `soloModule="store"` 10 场景单测；P0 严禁点钻石槽/付费刷新/`+`）
│   ├── mod_daily.lua                  # 每日任务/成长/章节领取、7 日签到/登录好礼、常规活动、VIP、邮件、丰收与欢宴、联盟红包（Wave 56.109 Ops Wave 74 / `ISS-df2a8fe1` `#147`：`registerCheckinFlow` 延长开窗等待 `delay+850`、首入 `登录好礼` 吸收 1 拍 `daily_checkin_panel_settle` (`450ms`) 后仅点安全左列免费金光（`x<=420`, 距 `US$0.99`/`史诗` `>450px`），校验领奖消散并支持同位 `<=2` 次吞点重试与 `<=4` 次跨天连领，顽固金光发 `daily_checkin_glow_persisted` 快退并入退避；叠加 Wave 56.107 VIP2 金盾与免费每日宝箱闭环及常规活动预算让行）
│   ├── mod_guide.lua                  # 新手/章节引导、建筑前置自动追踪（Wave 56.133 Ops Wave 98 / `mumu3:ISS-0089af36`：① Priority 0f 英雄详情红点先于手势直交 `hero_screen_handoff` 经 `commitSpend("item.hero_xp")` 升级；② Priority 3f 英雄列表/详情零回弹交接 `hero_screen_handoff`（唤醒陈旧冷却）或防循环单 `<` 退 `hero_screen_deferred`；③ 主城手势点后置位 `guide_quest_pan_settle` 吸收慢 720p 开英雄屏延迟防杂点卷轴；叠加 W56.128 居中探点与纯视觉家具 CTA）
│   ├── mod_intel.lua                  # 灯塔情报（Wave 56.124 Ops Wave 89 / `mumu2:ISS-8f1c30ea`：双层根治不可胜情报 Boss 跨切片宏循环——Layer 1 `sAct` 出征前联检无损 `march_low_win_chance_red` + `march_uncertain_win_chance_white`（冰白 `本次出征胜负难料，请谨慎`），命中即落盘持久化 `intel_pin_blacklist`（`1800→3600→7200s`）并 `<` 退回重扫剩余可胜钉；Layer 2 零语言分支 `pinGuard` 跨切片追踪 `(pinName, px, py)` 出征计数（含 60s 在途宽限 `intel_march_inflight_wait`、弹窗回滚恢复与领勾清理），同坐标 `>=2` 次过宽限未清即情报图零点击拉黑并切余钉或提交 `intel_only_unwinnable_pins` 立即解锁采集；叠加 Wave 56.118/56.117/56.116 加固）
│   ├── mod_research.lua               # 学院研究（Wave 56.111 接入 `tryGetMoreRefillStep` `close_stuck` 快退与无窗 `resetGetMoreVisitState`；叠加 Wave 56.108 节奏感知 `w61.shouldYieldMidFlow(r,68,6.0)` 与 Wave 56.105 `maxSliceResearchSec=36s`）
│   ├── mod_hero.lua                   # 英雄招募与养成（Wave 56.133 Ops Wave 98 / `mumu3:ISS-0089af36`：新增跨语言 `isOnHeroList`/`isOnHeroDetail` 与 `hero_recruit_preview_icon` 招募识别、`sRecruit`/`sDetail` 慢 720p 入页过渡稳帧（`<=4×750ms` `hero_recruit_enter_settle`/`hero_detail_enter_settle` 根治未渲完回弹/秒退）、`tryLevelUpRedDot` 纯视觉 `hero_levelup_red_dot` 兜底及 `st.inStarUpScreen` 跨语言升星安全收口；叠加 W56.119 跳过冗余淡入与节奏让行）
│   └── mod_exploration.lua            # 探险推图与挂机收益领取（Wave 56.133 Ops Wave 98：`sHub` 接入纯视觉 `btn_explore_battle_universal`（6/6 TP, 0/693 FP 贯通中英常关）与确认标题 Boss 关安全回退，根治 EN 探险大厅 7s `explore_hub_wait` 空退；叠加 W56.116 `explore_idle_chest_pill_green` 与 W56.90 竞技场战后脱出）
├── drafts/                            # 各功能技能源码入口（供 gmIDEv2 luaBundler 打包）
│   ├── whiteout-autoloop/             # 自循环（entry.lua & 自循环.lua）
│   ├── whiteout-auto-guide/           # 章节/熔炉主线引导
│   ├── whiteout-daily/                # 日常清扫
│   ├── whiteout-exploration/          # 探险
│   └── whiteout-hero/                 # 英雄养成
└── packages/                          # 开箱即用的单文件自包含 Skill Packages（已内嵌 gmRuntime v2.6.0 + `package.preload["__gm_i18n_bundle"]` + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY` + 全部模块）
    ├── whiteout-autoloop/             # v1.50.133 — 主力「自循环」多语言自包含脚本（Wave 56.133 / Ops Wave 98：`mumu3` 工单 `ISS-0089af36` / GH #199 纯视觉英雄列表/招募/探险大厅/编队底缝 + EN `Recruit Hero` 覆盖 + 慢 720p 招募/详情入页稳帧 + `guide -> hero_screen_handoff` 双向交接 + `key:back` 2 拍稳帧——562 锚点，198 Tier-0 `universal` + 17 `localized`，38/38 P0 零消费覆盖，债务 `347<=348`，`zh-Hans` 94/94 (639) + `en` 101/101 (668) = 195/195 (1,307) 全绿，`crossSliceGlobalCount = 0`）
    ├── whiteout-auto-guide/           # v2.52.36 — 引导/升炉自包含脚本
    ├── whiteout-daily/                # v1.49.36 — 日常清扫自包含脚本
    ├── whiteout-exploration/          # v1.12.36 — 探险自包含脚本
    ├── whiteout-hero/                 # v1.12.36 — 英雄养成自包含脚本
    └── whiteout-pet-treasure/         # v2.0.0  — 宠物寻宝自包含脚本
```

## 快速使用

直接将自包含脚本下发至 Android **`gmEngine`（v1.2.6+ / 1.4.0 Clean-VM Ready）** 运行即可，无需外部依赖文件：

- 主力自循环脚本：[packages/whiteout-autoloop/script.lua](packages/whiteout-autoloop/script.lua)（`v1.50.133`，内嵌 `gmRuntime v2.6.0` + 统一双语 `zh-Hans`/`en` `__gm_i18n_bundle` + Wave 60 `ESC-65` 全量付费栏护盾 + `_G.GM_ECONOMY_POLICY` + `_G.GM_MODULE_POLICY`）
- 也可在 gmIDEv2 中通过 `skill_build_package` 对 `自循环.lua` 与 `modules/whiteout/*.lua` 重新打包。

## 核心工程特性

- **零付费/零钻石硬安全红线 + Wave 46 声明式经济策略门禁 + Wave 86 跨语言零消费完备性门禁**：严格不点击任何消耗钻石或现金的按钮（`cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 永久 `hard_forbidden`），全部 38 枚零消费护盾锚点通过 `enforceI18nGate` 跨语言完备性审计（`zeroSpendGapCount = 0`），全部打包脚本通过 `gmIDEv2` `luaLint52`（`zero_spend_v1`）零消费静态审计（`0 violation`）。
- **声明式多语言架构（`zh-Hans` + `en`，零业务语言分支）**：通过 `gmide.profile.json`、`gmide.i18n-debt.json` 与 `modules/whiteout/locales/<lang>/{strings.json,anchors.lua}` 解耦多语言词典与像素覆盖，`gmRuntime` 运行时经 `GM_TARGET_LOCALE` 无侵入解析，业务状态机（`modules/whiteout/*.lua`）保持 `0` 条 `if locale == ...` 分支。
- **跨分辨率与多端适配**：
  - 基准分辨率：`1440×3200`（20:9 实体机）
  - 跨分辨率适配：`1440×2560`（16:9 MuMu 模拟器）与 `720×1280`（0.5x 低分辨率模拟器，含中文 `mumu2` 与英文 `mumu3`），基于 `gmRuntime v2.6.0` 短边缩放锁定 + 9 区域 `attach` 映射 + 缩放感知 `margin`/`strictRegion` 与跨分辨率防误触护栏（已在 Day-0 新号与中后期账号验证）
- **确定性自愈与断网恢复**：内置 `无网络 -> 重新连接`、`客服支持 WebView` 逃逸、`储值中心` P0 逃逸、`暴风雪` / `野外探索` / `聊天` 弹窗与子界面退出、探险战败指数退避、退出循环上限、K=8 环形视觉停滞检测（Stagnation Watchdog）与 `[GM_TRACE]` 结构化遥测。
- **Lua 5.2.4 严格合规**：全部源码与打包产物通过真实 `lua5.2` 语法编译与 `lua_lint_52` 静态检查（0 error / 0 warning / 0 safety violation / `crossSliceGlobalCount = 0`）。
