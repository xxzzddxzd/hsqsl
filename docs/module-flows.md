# `hsqsl` (`whiteout-autoloop`) 全模块执行流程与 Lv.1→Lv.25 自治架构规范

> **对应代码基线**：**`whiteout-autoloop v1.50.136`**（Wave 56.136 / Ops Wave 101 CRITICAL P0 — **`mumu3` EN 严重红线工单 `ISS-e1048c34` (`ZERO_SPEND_CASH_SHOP_NAVIGATION::loop_hero_detail`) 跨语言根治**：① **英文无损 `modal_get_more_header` (`Obtain more`) 实机像素落地 (`locales/en/anchors.lua` + `locales/en/strings.json`, 0 条语言分支)**：将原仅挂 `textKey` 占位、实机回落中文 `获取更多` 像素导致英文 `Obtain more` 弹窗 0% 命中的 `modal_get_more_header`，升级为由无损 `forensic_2178bf88ff.png` 经 `anchor_extract` 提取的全 10 点 `localGradient==0` 英文像素（`capture={720,1280}`, `attach="center"`, `strictRegion=true`, `y=100..200` 贯通单签/多签；Tier-2 全库 373 帧跨三端双语锁 **1/1 TP `score=1.00`, 0/372 FP `0.00%`**，`zh-Hans` 像素原样不动），同步向 `locales/en/strings.json` 补齐实机标题 `"Obtain more"`；② **英雄详情 P0 防误入储值中心三层护盾与失败闭环 (`mod_hero.lua`)**：复盘实机 `mumu3_20261214_235427_c1ad` R31→R34（及 `212711_1f22`、`224304_1605`）证实：慢速 720p 连续 `spend_item.hero_xp` (`afterMs=650ms`) 在经验耗尽后超前点击陈旧红点触发延迟弹出的 `Obtain more`（其右上 `💎 [+]` 与故事钮 `(680,45)` 重叠、礼包行 `Go` 与升星钮 `(615,872)` 重叠），紧随零稳帧落指直入 `Top-up Center: Starter Booster Pack`！现将 `spend_item.hero_xp` 控速至 `delay+450`（`tryLevelUpRedDot` 升至 `delay+350` 并补全零消费弹窗排斥）、在 `heroLevelTaps > 0` 收尾后强制插入 2 拍零点击 `hero_levelup_post_settle` (`750ms×2`) 屏障再允许点故事/升星/技能/切英雄、`sDetail` Section 0 升级为「双语 `modal_get_more_header` + 纯视觉无 `<` 暗幕 `modal_get_more_close_x` 兜底 + 无叉失败闭环 `key:back`」1 拍即关永不穿透、并增补 2 拍 `hero_star_up_enter_settle` / `hero_story_enter_settle` 杜绝慢 720p 切屏误点；③ **附加 P0 聊天关窗防过冲 (`common_nav.lua`)**：`btn_chat_close_x` 改用 `not onCityOrWorldHud` + `M.dismissModalCloseX`（`afterMs=delay+750`, `maxTries=2`, 2 拍稳帧后升级 `key:back`），根绝慢 720p 连续 `(682,44)` 关窗溢出主城右上 `💎 [+]` 误入储值中心；`gmRuntime v2.6.0`，共 `35` 核心 Lua 模块、**`563` 无损视觉锚点**（202 `universal` + 17 双语 `localized` + 344 遗留冻结 `<=344`，38/38 P0 零消费护盾 `zeroSpendGapCount=0`）；**`crossSliceGlobalCount: 0`** + **`gmide.economy.json` 原样未改动**！）
> **适配游戏、三分辨率与双语矩阵**：《寒霜启示录 / 无尽冬日 / Whiteout Survival》（`com.gof.global`），支持 **`zh-Hans` + `en`** 双语（统一单包 `package.preload["__gm_i18n_bundle"]`），锚点基准 `1440×3200`（20:9 实体机），运行时通过短边缩放锁定 + 9 区域 `attach` + `strictRegion` 确定性自适应 **`1440×3200`**、**`1440×2560`**（16:9 模拟器）与 **`720×1280`**（`0.5×` 低分辨率模拟器，含中文 `mumu2` 与英文 `mumu3`）。
> **零消费铁律（动静双防 + 策略图谱硬锁 + 跨语言完备门禁）**：全模块严禁点击任何消耗真实货币或钻石的按钮（首充礼包、Lv.10–25 里程碑 `US$` 现金礼包、储值中心 / Top-Up Center、黄色「立即完成 / Instant Finish」、黄色「购买并使用 / Buy & Use」、底部「一键补齐所有 / Auto-Fill All」、队列2雇佣 / 2nd Builder、联盟科技左侧钻石捐献、红字 `0` 钥匙抽卡等）；`gmide.economy.json` 永久锁定 `cat.cash_premium` / `currency.real_cash` / `currency.frost_star` / `currency.diamond` / `currency.diamond_instant` 为 `hard_forbidden`；全部 38 枚 P0 零消费护盾通过 `enforceI18nGate` 跨语言完备性硬门禁（`zeroSpendGapCount = 0`），全部打包脚本通过 `gmIDEv2` `luaLint52`（`zero_spend_v1`）零消费静态审计（`0 violation`）。

---

## 人工审阅说明

本文档旨在让您**不看 Lua 代码**就能逐模块核对脚本对游戏界面与机制的理解是否正确。所有附图均取自真实设备无损截图（`phone 1440×3200`、`mumu1 1440×2560`、`mumu2 720×1280`），并按实际代码命中的锚点像素框与 `tapOffset` 精确标注。

### 图例颜色规范
- **红框 + 黄色圆点 + 编号徽章（①②③）**：脚本实际点击目标区域与精确落点坐标。
- **青框（识）**：界面识别锚点或前置状态检测区域（只判断不点击，或仅作辅助参考）。
- **橙色虚线框（? / !）**：历史审阅基线标记的疑似偏差/优化点（Waves 54–56 已修复的条目均在对应图注与文末总表中明确标注 `✅ 已落地`）。
- **紫红色虚线框（禁）**：**零消费 / 误触禁区**（脚本代码已主动屏蔽或需重点防误触区域）。

### 如何直接批注修正
您可以采用以下任意一种方式直接编辑本文件（[docs/module-flows.md](file:///home/antigravity/xxzzddxzd/hsqsl/docs/module-flows.md)），完成后把文档交回系统即可自动同步修改 Lua 脚本与锚点：
1. **在各模块 YAML 代码块末尾的 `review_notes` 字段直接填写意见**（推荐，便于程序化解析）：
   ```yaml
   review_notes: "[策略确认] 日常自循环改为仅抽免费，银/金钥匙囤积留给最强王国活动"
   ```
2. **在流程链或步骤旁直接插入行内标注**：例如 `[调整: maxExploreBattles=3]` 或 `[删除此步]`。
3. **在文末《Top 14 疑似理解偏差与优化审阅总表》中对剩余待确认项勾选 `[x]` 并写明期望策略**。

---

## 全局模块总览表（Master Module Overview · `v1.50.136`）

> 入口脚本：[自循环.lua](file:///home/antigravity/xxzzddxzd/hsqsl/自循环.lua)（`whiteout-autoloop v1.50.136`，`maxRounds=180`、`onMaxRounds="succeed"`、`maxIdleRounds=18`、`tickDelayMs=350`、`actionDelayMs=650`，**`zh-Hans` + `en` 统一双语包** + **`gmEngine 1.4.0` Clean-VM `rt.persist` Ready (`crossSliceGlobalCount: 0`, `undefinedGlobalReadCount: 0`)** + **`gmide.profile.json`** + **`gmide.i18n-debt.json` (344 <= 344)** + **`gmide.economy.json` Wave 46 策略门禁** + **`gmide.conditions.json` 条件策略 (`739f3b0ac8b1a6f3`)** + **Wave 60 `ESC-65` 全量付费栏安全护盾** + **Wave 89 `ESC-146` `rt.applyQaClearCooldowns`**）
> 配置文件：[gmide.profile.json](file:///home/antigravity/xxzzddxzd/hsqsl/gmide.profile.json) · [gmide.i18n-debt.json](file:///home/antigravity/xxzzddxzd/hsqsl/gmide.i18n-debt.json) · [gmide.economy.json](file:///home/antigravity/xxzzddxzd/hsqsl/gmide.economy.json) · [gmide.conditions.json](file:///home/antigravity/xxzzddxzd/hsqsl/gmide.conditions.json)
> 主调度器：[mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua) · 锚点库：[common_anchors.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_anchors.lua)（`563` 锚点：202 `universal` + 17 双语 `localized` + 344 遗留冻结 `<=344`） · 多语言覆盖：[locales/en/anchors.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/locales/en/anchors.lua) / [locales/en/strings.json](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/locales/en/strings.json) / [locales/zh-Hans/strings.json](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/locales/zh-Hans/strings.json)

| 优先级 | 调度模块 / 业务单元 | 所属源文件 | 冷却（轮次 / 持久化秒） | 主城入口触发条件 | 核心状态机 | 当前状态 | Waves 50–56.136 演进 / 待确认点 |
| :-: | :--- | :--- | :--- | :--- | :--- | :-: | :--- |
| **全局** | 全局打断 & 零消费逃逸 | [common_nav.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_nav.lua) | 每帧前置（无冷却） | 任意画面前置拦截 | `installGlobalInterrupts` + `M.isInCity` + `M.isMailScreen`（排斥英雄列表/招募）+ `M.isArenaScreen`（排斥 `btn_explore_battle*` 含 Boss 通用钮与 `explore_idle_chest*`）+ `M.isPreQuickQueuePadlocked` + `M.hasQuickQueueTab`/`M.isQuickQueueOpen` + `tryBackOrClose`（`tapBackArrowOrKey` `<` 与 `key:back` 均升级至 2 拍 `dismiss_settle`、`btn_chat_close_x` 升级 `not onCityOrWorldHud` + `dismissModalCloseX` 防 `(682,44)` 过冲主城 `💎 [+]`、`onExploreDeploy` 纵深排斥英雄列表/招募、`close_power_modal`/`close_temp_info_modal` 严先于 `modal_wilderness_explore_close_x`）+ `confirmWildernessUnlocked` + `dismissModalCloseX` + `tryTapSubscreenTutorialHand` | **已加固(W56.136)** | **W56.136 (Ops Wave 101 P0)：`btn_chat_close_x` 升级 `not onCityOrWorldHud` + `M.dismissModalCloseX` (`afterMs=delay+750`, `maxTries=2`, 2 拍稳帧后 `key:back`) 根绝慢 720p 连点 `(682,44)` 溢出主城 `💎 [+]` 误入储值中心；叠加 W56.135 `M.isArenaScreen` Boss 关排斥与 W56.134 横幅门控** |
| **共享 S5** | 左侧快捷队列三标签状态感知 (`shared_queue`) | [shared_queue.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_queue.lua) | 按消费模块调度（`soloModule="queue"` 时直入三段式归位单测） | 由 `mod_arena`/`mod_autoloop`/`mod_city_ops`/`mod_research`/`shared_accel`/`mod_bank_embassy` 复用；`soloModule="queue"` 自主城 HUD 三段式归位驱动 | `openDrawer`/`closeDrawer` + `switchTab("city"\|"wilderness"\|"daily")` + `classifyBuilder1State` + `hasDailyTabRedDot` + `readCitySnapshot`/`readDailySnapshot` + `jumpToQueueRow` | **已加固(W56.114)** | **W56.114 (Ops Wave 79 / `mumu1:ISS-275cc162`)：`readDailySnapshot` 在判定 `snap.arena="ready"/"done"` 前交叉校验同行（`<=95*sy`）无 `quick_queue_daily_alliance_icon_v4/v3/v2/v1` 命中，双层防滑上 `联盟捐献` 劫持竞技场；叠加 W56.92 同行校验与 W56.86 `classifyBuilder1State`** |
| **共享 S6** | 通用英雄与兵种编队原语 (`shared_formation`) | [shared_formation.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_formation.lua) | 按消费模块调度（`soloModule="formation"` 时直入三段式归位单测） | 由 `mod_arena` / `mod_exploration` / `shared_march` 复用；`soloModule="formation"` 时自主城 HUD 三段式归位驱动 | `detectMode` + `stepDeployAndCommit` (`dryCommit`/`captureEvidence`) + `exitFormation`（接入 `nav.isArenaChallengeList`）；单测 `homing_to_city → formation_solo_enter → formation_solo_act → formation_homing_exit` | **已加固(W56.106)** | **W56.106 (`exitFormation` 接入 `nav.isArenaChallengeList` 兼容无宝箱 `挑战列表`)**；叠加 W56.43 三端 L3 `dryCommit` 全绿上线 |
| **共享 S7** | 通用野外行军、免费体力与集结派兵 (`shared_march`) | [shared_march.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_march.lua) | 按消费模块调度（`soloModule="march"` 时直入三段式归位单测） | 由 `mod_gather` 及后续集结/讨伐模块复用；`soloModule="march"` 自主城 HUD 切野外三段式归位驱动 | `isOnWorldMap`/`isMarchDeployScreen`（显式排斥英雄列表 `hero_list_sort_dropdown`/招募 `hero_recruit_preview_icon`/探险）/`isMarchQueueFull`/`isWildernessLocked`/`isMarchSpendHazard` + `tryFreeStaminaCan` + `stepMarchDeploy` + `stepRallyJoinOrSearch` + `exitToCity` | **已加固(W56.133)** | **W56.133 (Ops Wave 98)：`isMarchDeployScreen` 补齐纯视觉 `hero_list_sort_dropdown` 与 `hero_recruit_preview_icon` 跨语言排斥；叠加 W56.132/W56.103/W56.98 护盾** |
| **共享 S8** | 通用免费加速弹窗安全加速器 (`shared_accel`) | [shared_accel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_accel.lua) | 按消费模块调度（`soloModule="accel"` 时直入三段式归位单测） | 由 `mod_city_ops` / `mod_accel_ops` / `mod_guide` / `mod_research` 复用；`soloModule="accel"` 自主城 HUD 快捷队列拉起 | `resolveSpeedupPolicyTarget` + `isAccelModalOpen` + `isDiamondSpeedupHazard` + `stepAccelerate`(`r.canSpend`/`r.commitSpend` + `{ commit = true }`) + `exitAccelModal`；单测 `homing_to_city → accel_solo_enter → accel_solo_act → accel_homing_exit` | **已加固(W56.68)** | **W56.68 (`ISS-0fef1ed4` / Wave 46)：接入 `r.canSpend`/`r.commitSpend` 加速用途×边策略门禁（`speedup.build`/`research`/`heal`/`train`/`general`），被策略禁用时即刻发 `economy_spend_blocked` + `accel_policy_denied` 并零消耗退出；`mod_accel_ops`/`mod_city_ops`/`mod_guide`/`mod_research`/`mod_autoloop` 全链路前置阻断防弹窗反复弹跳** |
| **共享 S9** | 通用活动红点与免费领奖原语 (`shared_event_claim`) | [shared_event_claim.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_event_claim.lua) | 按消费模块调度（`soloModule="event_claim"` 时直入三段式归位单测） | 由 `mod_daily.registerEventsFlow` 及 `mod_ranked_events` 复用；`soloModule="event_claim"` 自主城 HUD 三段式归位驱动 | `isEventHubScreen` + `hasEventHudEntry` + `isPaidPassHazardPresent` + `stepClaim` (`dryCommit`/`captureEvidence`) + `exitEventHub`；单测 `homing_to_city → event_claim_solo_enter → event_claim_solo_act → event_claim_homing_exit` | **已加固(W56.86)** | **W56.86 (Ops Wave 51 / `mumu2_20261208_165235_a626`)：`isEventHubScreen` 新增三端页签无关标题 `events_regular_title_3res`（并显式排除 `探险竞技场` `arena_screen_header_720p` 等非活动子屏），彻底消除横滑后 Tab-1 `日历` 离屏导致的活动中心失识超时；叠加 W56.82 比例横滑** |
| **共享 S10** | 零氪商店安全买手与免费刷新原语 (`shared_shop`) | [shared_shop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_shop.lua) | 按消费模块调度（`soloModule="shop"` 时直入三段式归位单测） | 由 `mod_alliance` 与 `mod_store` 复用；`soloModule="shop"` 自主城 HUD 三段式归位驱动 | `isShopScreen` + `isCurrencyHazardPresent` + `verifySlotCurrency`(正白名单 fail-closed) + `tryFreeRefresh` + `stepBuy`(`r.canSpend`/`r.commitSpend` + `state.selectCounts` 单品防弹跳) + `exitShop`；单测 `homing_to_city → shop_solo_enter → shop_solo_act → shop_homing_exit` | **已加固(W56.92)** | **W56.92 (`ISS-542a9079` #120)：`stepBuy` 新增 `state.selectCounts` 单品选中上限（仅在真实购买/切签/刷新后清零），若确认窗被全局打断关闭即发 `shop_item_dismissed_skip` 跳过该卡，从数学上杜绝二周期 `REPEATING_ACTION_LOOP`；保留 W56.68 全量策略门禁** |
| **23** | 游荡商人 / 神秘商店 (`store` / `N_store`) | [mod_store.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_store.lua) | `1800` 轮 / `14400s` (4h) | 快捷队列已解锁 + `allowStore` 低优先级周期巡检 / `store_resume`（含 `神秘商店`/`VIP商店` 接管） | `loop_store_enter`（命中 `store_tab_vendor_inactive` 自动切 Tab1/Tab2 `游荡商人` `<=2` 次）→ `loop_store_act`(`stepVendorStore` 复用 `shared_shop` + `resource.meat`/`wood`/`coal`/`iron` 逐槽门禁 + 落指前红字不可负担拦截与分槽扫描) → `loop_store_exit`；单测 `homing_to_city → store_solo_enter → store_solo_act → store_homing_exit` | **已加固(W56.85)** | **W56.85 (Ops Wave 50)：兑换与免费刷新并行上报规范契约事件 `shop_exchange_done` / `shop_free_refresh`，无安全槽无免费刷新退窗映射 `store_done` `reason="no_free_refresh"` 对齐 `gameProfile.js`（叠加 W56.84 木/铁槽、红字价拦截与 Tab1/Tab2 切页）** |
| **P0** | 四向手势 & 实时战斗/胜利/竞技场抢占 | [mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua) | 手势同 `guide`（主城 HUD 受限解堵 `<3` 次）；战斗/胜利/竞技场无冷却 | `tutorial_hand_dl/dr/down/ul/up/ur`、`explore_combat_pause/auto_btn`、`btn_explore_return_city`/`next_stage`、`arena_screen_header*` | 抢占切入 `follow_guide` / `furnace_climb` / 主城 HUD P0 安全手势解堵 (`unblock_city_tutorial_hand`) / `loop_exp_combat` / 竞技场优先接管 (`arena_resume` 严格先于 `explore_resume`) | **已加固(W56.90)** | **W56.90 (Ops Wave 55 / `ISS-2894008e`)：在 `exploreDefeatLocked` 或 `guide` 冷却导致主城 HUD 强制引导手势（`里程碑->雪国相册`、`仓库补给宝箱`）被忽略并阻断全部 HUD 点击时，由 P0 安全守卫分支 `unblock_city_tutorial_hand`（`<3` 次，严拒加速/钻石轮盘、顶栏/右上付费栏、右下边缘及战败探险钮）即时解堵并将跟进子屏上限提至 4 步；保留 W56.81 `arena_resume` 优先消歧** |
| **1** | 幸存者到达 / 紧急引导 (`guide_urgent`) | [mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua) | `2` 轮 / `0s` | `modal_survivor_arrival_goto` 或四向强制手势 | `follow_guide` → `chapter_tasks` / `wait_construction` | 稳定 | W52 `wait_construction` 写 `180s` `_G.GM_CONSTRUCTION_BUSY_UNTIL_TS` 并完整退城 |
| **2** | 背包资源补货 (`bag_resource_refill`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `25` 轮 / `210s`（同步设 `bag` `10` 轮/`180s`） | 建设/研究/训练/医务所触发 `tracker.needResourceRefill` | `tryGetMoreRefillStep`(跨 1/2/3/4 签满条识别+粘性关窗锁与 `key:back` 升级+抗灰提示多标签切签+零钻绿批量/使用) → `bag_enter` → `bag_act` (`refillMode`) → `bag_exit` | **已加固(W56.111)** | **W56.111 (Ops Wave 76 / `ISS-e3aaa6d8` `#152`)：升级 `get_more_bar_satisfied_green` 为右端绿条+`🔄`联合锚点（12/12 TP 覆盖单签与多签、0/2,044 FP 杜绝 Row-1 绿 `使用` 与 93% 残条误判）；新增 `resetGetMoreVisitState`（仅确认弹窗消失后清零）与粘性关窗锁（闭窗失败绝不续耗箱，自动升级 `key:back` → `key_back_retry` → `get_more_close_stuck_abort` 快退，连续 2 次 `visit_cap` 封顶耗尽）** |
| **3** | 领主指令多连颁布 (`chief_orders`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `1800` 轮 / 策略 `3600s`（空访指数退避 `3600→7200→14400s`，持久化 `cond_cd:chief_orders`） | 仅主城 `hud_btn_chief_orders_red` 红点激活且 `rt.shouldRun("chief_orders")` 通过（严禁无红点进入） | `enter` → `shelf` ↔ `detail`（最多 `4` 条）→ `exit` | **已加固(W56.75)** | **W56.75 (`ISS-8e0197bd` / `hsqsl#79`)：新增 `gmide.conditions.json` `chief_orders` (`cooldownSec=3600`) 声明式策略，移除 `hud_btn_chief_orders` 无红点回退点击，入页强检 `rt.shouldRun("chief_orders", { anyAnchors = { "hud_btn_chief_orders_red" } })`，空访/全冷却/未解锁持久化 `>=3600s` (`1h→2h→4h`) 且受 `autoloop_standby_wake` 保护（+ `solo_chief_orders` 5 场景）** |
| **4** | 大熔炉优先建设链 (`furnace_climb`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `25` 轮 / `210s`（加速允许忙态 `360→540→720s`；禁加速忙态 `1200→1800→2400→3000→3600s`；结构性空访含 `furnace_furniture_drawer_empty` `300→600→1200s` 落盘 `furnace_last_empty_reason` 不被无关 `guide` 进展抹除；前置兵营训兵 `300→600→900→1200s` + `3600s` 兵营暂缓锁） | 快捷队列（受 `isPreQuickQueuePadlocked` 与严格解锁溯源门控，左缘回退单调封顶 `<=3` 击且 2 访无抽屉自动驱逐脏 `qq_unlocked`）/ 居中直点 / 温度标牌 `温度说明→>>`（3 拍慢帧稳帧 + 暖炉无 `>>` 自动安全退窗 `close_temp_info_modal` 并缓存 600s 跳过、寒潮/暴风雪自动旁路） | `open`(闭合菱形适中步幅 `PRE_QQ_PANS` `ne→nw→sw→se` + Stage-6 第 2 滑后居中探点 + Pre-QQ 开家具抽屉直入 `sAct` + 单调 `st.qqEdgeFallbackTaps` 封顶 + 迟到温度弹窗兜底闭窗) → `act`(纯视觉 `btn_furniture_cta_blue_universal` + 底栏 `city_ops_building_upgrade` 遥测 + 零进展 `reopenCount>=2` 熔断 + 排斥家具抽屉 `btn_prereq_goto_blue` + 忙碌钻/电轮盘退让 + 纯燃煤自动点火 + `tryGetMoreRefillStep`) → `exit`（规范 `furnace_furniture_drawer_empty`，上限 `65` 步） | **已加固(W56.132)** | **W56.132 (Ops Wave 97 / `mumu3:ISS-715f49a8`)：3 拍 `temp_badge_modal_settle` + `modal_temp_info_marker` 安全闭窗与 600s 暖炉跳过缓存 + 闭合菱形适中步幅 `PRE_QQ_PANS` (`ne→nw→sw→se`) 补齐 Stage-6 二滑后探点与开抽屉直入 `sAct` + 接入 `btn_furniture_cta_blue_universal`/底栏升级遥测与 `furnace_furniture_drawer_empty` 结构性退避（清除 0 参 `onBusy()`）；叠加 W56.130 脏锁驱逐与保护** |
| **5** | 学院科技研究 (`research`) | [mod_research.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_research.lua) | `60` 轮 / 策略 `300s`（开工即写忙锁，加速允许 `300→480→600s` 不变 / `speedup.research` 禁消升频 `1200→1800→2400→3000→3600s`；无可研/前置锁指数退避 `600→1200→1800s`；晚切片 `>=36s` 或余 `<18` 轮延后下切片；扫树中段 `>=68s` 或余 `<=6` 轮优雅让行仅冷 `45s`） | 左侧快捷队列可见（`hasQuickQueueTab`）、`academy_research` 策略启用且满足切片预算（`maxSliceResearchSec=36`/`minSliceResearchRemainRounds=18`） | `enter`(逐帧检签 + 消签稳帧切 Tab 1 + 跳建筑后详情窗直交 `sTree`/离城关窗 `research_enter_dismiss_modal`/2 拍 `research_open_settle`) → `tree`(视觉扫描 + 已证前置锁定页签连空 2 滑提前停滑 `research_scroll_early_stop` + 切签/续滑前 `shouldYieldForSliceBudget` 优雅让行 `research_slice_budget_yield` → `sExit` + 共享 `tryGetMoreRefillStep`) → `exit` | **已加固(W56.111)** | **W56.111：处理 `tryGetMoreRefillStep` `close_stuck` 快退并在无窗帧调用 `resetGetMoreVisitState`；叠加 W56.105 36s 晚切片预算与中段优雅让行** |
| **6** | 快捷队列部队训练 (`quick_troops`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `45` 轮 / `180s`（加速允许 `300→480→600s` 不变 / `speedup.train` 禁消升频 `1500→1800→2400→3000→3600s` + 同切片防重复待机唤醒；大熔炉前置训兵冻结期暂停派发） | 左侧快捷队列可见（`hasQuickQueueTab`）且未处 `furnace_prereq_troops_hold_until_ts` 冻结期 | `queue` → `train`(收兵/点选/`btn_building_radial_train` 1 拍 `barracks_radial_train_settle` 稳帧防连点落兵营 `木材` 钮/下区引导手势认训/`tryGetMoreRefillStep`单&多签满条秒闭与粘性关窗升级/补货后 `barracksNoBtnTicks < 4` 淡入缓冲/进度条校验) → `exit`（最多 3 兵营） | **已加固(W56.111)** | **W56.111 (Ops Wave 76 / `ISS-e3aaa6d8` `#152`)：① 为 `btn_building_radial_train` 增加 1 拍 `barracks_radial_train_settle` 稳帧与 `<2` 击上限，防止慢帧期连点 `(987,1713)`/`(494,859)` 落到兵营同位 `木材` 成本按钮误弹满条 `获取更多`；② 接入跨单/多签 `get_more_bar_satisfied_green` 与粘性关窗锁 `key:back` 升级，彻底根治 47 箱连烧与 `REPEATING_ACTION_LOOP`；叠加 W56.104 忙锁阶梯** |
| **6b** | 医务所伤兵免费治疗 (`hospital`) | [mod_hospital.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hospital.lua) | `60` 轮 / `300s`（空访/缺货指数退避 `600→1200→1800s`） | 仅主城可见 `signal_city_hospital_wounded_bubble` 或已处于医务所界面 (`hospital_resume`)（**健康城 0 开销**） | `enter` → `act`(`tryGetMoreRefillStep`多标签补货与粘性关窗快退 / `快速选择` → 免费蓝 `治疗` → 自动回城点联盟互助) → `exit` | **已加固(W56.111)** | **W56.111：处理 `tryGetMoreRefillStep` `close_stuck` 快退并在无窗帧调用 `resetGetMoreVisitState`；叠加 W56.89 多标签零钻补货与 W56.79 右上付费栏安全雪地拖移** |
| **1b1** | 城门幸存者抵达接纳 (`survivors_arrival`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `60` 轮 / `180s`（不受工作岗位 `900s` 无空缺冷却阻塞） | **Priority 1b1（紧随 `hospital`，严先于 `qq_daily_sweep`、主线与采集公平通道）**：主城左上出现 `signal_hud_survivor_arrive_card` | `loop_survivors_enter` → `loop_survivors_arrive`（`8` 拍慢 720p 运镜宽限 + 不透明纯视觉 `modal_survivor_arrive_banner` + 双纯视觉安全区 `btn_welcome_survivors_blue`/`_720p`/横幅相对中点 `dy=+1514*s` + 1 拍 `survivors_arrive_settle` + `<=2` 次吞点重试不重复计数 + `arriveModalTicks>=5` 有界退窗）→ `loop_survivors_exit`（未知退键 2 拍间隔防退出确认窗过冲） | **已加固(W56.134)** | **W56.134 (Ops Wave 99 / `mumu3:ISS-10511fac`)：将 `modal_survivor_arrive_banner`（不透明雪地行者内画）、`btn_welcome_survivors_blue`（顶边等宽安全区）与 `btn_welcome_survivors_blue_720p`（底棱等宽安全区）全部升级为 Tier-0 纯视觉 `universal`（668 帧全库锁均 3/3 TP, 0/665 FP，遗留债务 347→344）；修复 `resolvePanelScale(r)` 恒用 `r.getScale()` 并校准 `dy=+1514*s`，扩容运镜等待 6→8 拍与 `sExit` 2 拍间隔防过冲；叠加 W56.119 死循环修复与 W56.95 Priority 1b1 提权** |
| **1c / 7** | 主线章节任务优先 (`guide_chapter_priority`) | [mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua) | `12` 轮 / `0s`（探险前置加锁底栏有界施工冷却 `60→120→180→300s` + 有界空访退避 `90→150→240s`；中后期 Lv.16+ 保留 2h `guide_quest_needs_builder_until_ts`、`1200→3600s` 施工锁与 `300→600→1200s` 空访退避；探险大厅交接 `60s`、英雄屏交接 `60s` 且有效英雄进展 `hero_progress_wakes_guide` 即刻唤醒主线、英雄空访落盘 `guide_hero_handoff_empty_until_ts` 600s 防循环；`march_queue_full` 对齐 `gatherCd` (`600s`)；可领奖横幅豁免） | **Priority 1c（先于采集公平通道）**、Priority 2f 与待机唤醒均受 `isGuideConstructionBusyLocked` + `isGuideExploreBlocked` + `guideBlockedOnMarchFull` + 探险晚切片四守卫（可领奖横幅豁免） | `follow_guide`（Priority 0f 英雄详情红点先于手势直交 `hero_screen_handoff` 走 `commitSpend("item.hero_xp")` + Priority 1 主城手势点后置位 `guide_quest_pan_settle` 吸收慢 720p 加载 + Priority 3f 英雄列表/详情零回弹交接 `hero_screen_handoff` 或防循环单 `<` 退 `hero_screen_deferred` + Priority 7 首击卷轴 2 拍稳帧与居中探点 + 纯视觉 `btn_furniture_cta_blue_universal`） / `chapter_tasks` / `wait_construction` | **已加固(W56.133)** | **W56.133 (Ops Wave 98 / `mumu3:ISS-0089af36`)：① Priority 0f/3f 新增英雄列表/详情零回弹交接 `hero_screen_handoff`（唤醒陈旧 `hero` 退避，英雄进展 `hero_progress_wakes_guide` 反向秒醒主线，空访落盘 600s `guide_hero_handoff_empty_until_ts` 退让 `hero_screen_deferred`）；② 主城 `tutorial_hand_dl/ul` 点后置位 `guide_quest_pan_settle` 防慢 720p 开英雄屏误点卷轴；叠加 W56.128 居中探点与纯视觉家具 CTA** |
| **1b1b / 8** | 每日任务与成长任务 (`missions`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `180s`（空访指数退避 `1800→3600→7200s` + `cond_cd:daily_missions`；晚切片 `quick_modal` `68s/6rd`） | **Priority 1b1b（紧随 `survivors_arrival`，严先于 `qq_daily_sweep`、主线与 `gather`/`intel` 公平通道）**：`signal_hud_missions_badge_v3` / `_v2` / 主锚点（且未处 `cond_cd:daily_missions` 退避；待机唤醒同步支持 `_v3`） | `enter` → `claim`（3 签 `章节任务→每日任务→成长任务` 全清 + `一键领取` + 金卡主线 `btn_main_quest_claim_green` + 2/3 签 `missions_tab_growth_inactive_red`）→ `exit` | **已加固(W56.117)** | **W56.117 (Ops Wave 82 / `mumu2:ISS-b61d58c8`)：将信号门控快领主城任务（~5–8 轮/10–18s）从 Priority 2a 提权至 Priority 1b1b（严先于 `qq_daily_sweep`→`hero`、`guide_chapter_priority` 与 `gather`/`intel` 公平通道），彻底根除重型多步流程占满切片引发的连续 `hub_late_slice_deferred` 饿死（留足 ~70s 供 `qq_daily_sweep`/`intel` 同切片续跑、无红点 0 开销），并补齐待机唤醒 `consider("missions")` 对 `signal_hud_missions_badge_v3` 的识别；叠加 W56.93 3 签全清** |
| **9** | 联盟红包 (`red_packet`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `120s` | 主城出现 `signal_hud_red_packet` | `enter` → `claim` → `exit` | 稳定 | 单次进聊天开 1 个免费钻石红包卡片 |
| **10** | 邮件多标签一键领取 (`mail`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `120` 轮 / `180s` | `signal_hud_mail_badge` / `_v2` / `_v3` | `enter` → `claim`(20:9 + 16:9/720p 红点多标签遍历 ≤4 + 主城掉点重试 1x + 详情子屏回退 `daily_mail_detail_back` ≤2) → `exit` | **已加固(W56.101)** | **W56.101 (Ops Wave 66 / `mumu1` `b431`)：`loop_mail_claim` 识别误入单封邮件详情子屏（`inMailSubscreen and not onMail`）后经 `nav.tapBackArrowOrKey` 有界 `<2` 次回退至邮件列表（发 `daily_mail_detail_back` 并重置 `waitTicks=0`）直接领取，彻底根治空退；叠加 W56.92 多签红点与主城掉点重试** |
| **11** | VIP 每日点数与免费宝箱 (`vip`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `240s`（成功领点数/免费宝箱后落盘 `14400s` 4h 锁 `vip_daily_claimed_until_ts` 并发 `vip_daily_claimed_cooldown`；空访/已领付费红点指数退避 `3600→7200→14400s`；晚切片 `>=72s` 延后下切片） | `signal_hud_vip_red`（未处 `isVipDailyClaimedLocked` 且满足 `maxSliceVipSec=72` 预算） | `enter`(`hud_btn_vip` → `hud_btn_vip_active_gold` → `signal_hud_vip_red`) → `claim`(`btn_vip_daily_points_red` + 受 `isVipSpendHazardOpen` 护盾保护的 `btn_vip_daily_free_chest_green` + 安全左下 `(120,3060,bottom)` 退 `prompt_tap_to_exit` 奖幅 + 规范 `daily_vip_done`) → `exit` | **已加固(W56.107)** | **W56.107 (Ops Wave 72 + Pillar 2C/2D Addendum)：提取金色激活态 `hud_btn_vip_active_gold`（73/73 TP score=1.0 贯通 720p/20:9、0 FP）与免费每日 VIP 宝箱 `btn_vip_daily_free_chest_green`（`attach="bottom_right"`, `y2=815` 距 `US$9.99` `>=190px/@720p`, 0 FP），收紧 `hud_btn_vip`（`similarity=92` 消除雪顶 FP），串联三入口回退、左下安全区退奖幅、规范 `daily_vip_done`、`vip_daily_claimed_cooldown` `14400s`（+ `qaExtraLocks.vip`）、`EMPTY_BACKOFF_SCHEDULE.vip={3600,7200,14400}` 与 `72s` 晚切片守卫** |
| **12** | 7日签到 & 登录好礼 (`checkin`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `240s`（空访/纯付费红点指数退避 `1800→3600→7200s` + `emptyLock`） | `signal_hud_7day_red` / `signal_hud_7day_calendar_red` | `enter`(`delay+850`) → `claim`（最多 2 拍淡入缓冲 `daily_checkin_open_settle` → 首入 `登录好礼` 1 拍 `daily_checkin_panel_settle` (`450ms`) → 仅左列跨相位免费金光 `btn_login_gift_free_glow_16x9` / `_glow` / `_day1_free` 有界重检连领 `<=2` 同位/`<=4` 总次，严禁触碰 `US$0.99` 与右列 `史诗`）→ `exit` | **已加固(W56.110)** | **W56.110 (Ops Wave 75)：升级 `btn_login_gift_free_glow_16x9` 为跨动画相位/图标无关的右外缘金光（`0xFFEC92`, `tapOffset={-85,48}` 落正中 `x=280`，3/3 golden TP 含 Day-3 双相位与 Day-1、8/8 total TP、0/2,316 FP）+ 独立 `solo_checkin_scenarios.json`；叠加 W56.109 双层防停滞与稳帧连领** |
| **13** | 丰收与欢宴季节活动 (`harvest_feast`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `120` 轮 / `240s` | `signal_hud_harvest_feast_red` | `enter` → `claim`（菜单/战令/许愿屋/委托）→ `exit` | 稳定 | 仅覆盖当前季节主题，换季后需更新锚点；W56.110 补齐独立 `solo_harvest_feast_scenarios.json` |
| **1b1c / 14** | 联盟五连流水线 (`alliance`) | [mod_alliance.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_alliance.lua) | `120` 轮 / `180s`（`gated_standby` 与 `alliance.chest` 空访均按 `1800→3600→5400s` 阶梯升频，任意有效产出清零；`tech_donate` OCR>=20 + `21600s` 6h、`chest` `300s`、`help` `180s`、`warehouse`/`shop` `43200s` + `skipWhenCurrencyDenied:true`；晚切片 `city_queue 64s/7rd` 延后即写 `alliance_late_deferred_ts` 下切片提权） | **Priority 1b1c（紧随 `missions`、严先于 `qq_daily_sweep`/主线/`gather`/`intel` 公平通道）**：`signal_hud_alliance_red` 或浮动绿色握手互助气泡 `btn_city_embassy_help_bubble` (`"hud_help_bubble"`)，或曾被晚切片延后/超 `1800s` 未派发且 `hasAnyDueSubflow` 为真；Priority 2c 兜底非热信号周期窗 | `enter` ↔ `action`(未入盟屏且连续 `>=2` 拍停留主城有界回弹 `reenterRetries<2` 重进) → `宝箱` → `科技(OCR>=20, ≤25次)` → `互助` → `领地仓库(跨分辨率防死锁关窗+6拍超时12h落盘退避)` → `商店(联盟币策略放行时)` | **已加固(W56.118)** | **W56.118 (Ops Wave 83 / `mumu2:ISS-179dad76`)：`hasAnyDueSubflow` 增补主城握手气泡 `btn_city_embassy_help_bubble` (`"hud_help_bubble"`) 解决气泡遮挡红点漏判，并将热信号/曾延后或超 30m 未派发的 `alliance` 提权至 Priority 1b1c（严先于 `qq_daily_sweep`/主线/`gather`/`intel` 公平通道、保留全量策略/经济/`gated_standby`/64s 晚切片守卫）终结连续 15 趟饿死；叠加 W56.110 打断回弹重入** |
| **15** | 英雄大厅：招募+碎片+养成+故事 (`hero`) | [mod_hero.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hero.lua) | `120` 轮 / 策略 `600s`（空访指数退避 `900→1800→3600s`；空技能页退避 `1800→3600→7200s`；招募子冷却策略 `600s`；接受 `guide` `hero_screen_handoff` 即刻唤醒，真实进展反向唤醒主线 `hero_progress_wakes_guide`） | `signal_hud_hero_red`、`guide` `hero_screen_handoff`（`hero_resume`）、单次去重 `postDefeatHeroCheck` 或 `qq_daily_handoff` | `enter` → `list` → `recruit`（慢 720p `recruitObserved`/`recruitEnterSettle<=4×750ms` `hero_recruit_enter_settle` 过渡稳帧 + 纯视觉 `hero_recruit_preview_icon`）→ `detail`（Section 0 双语 `modal_get_more_header` + 纯视觉 `modal_get_more_close_x` 兜底 + 失败闭环 `key:back` 秒关 `Obtain more`/`获取更多` + `spend_item.hero_xp` 控速 `delay+450` + 2 拍零点击 `hero_levelup_post_settle` 屏障严防误点故事 `(680,45)`/`💎 [+]` 与升星 `(615,872)`/`Packs->Go` + 2 拍 `hero_star_up_enter_settle`/`hero_story_enter_settle` + 慢 720p `hero_detail_enter_settle` + 纯视觉 `hero_levelup_red_dot` + `st.inStarUpScreen` 跨语言升星收口）→ `exit`（2 层栈上限 `14` 轮） | **已加固(W56.136 P0)** | **W56.136 (Ops Wave 101 CRITICAL P0 / `mumu3:ISS-e1048c34`)：① `locales/en/anchors.lua` 落地无损英文 `modal_get_more_header` (`Obtain more`, 373 帧 1/1 TP, 0/372 FP)；② `spend_item.hero_xp` 控速 `delay+450`（`tryLevelUpRedDot` `delay+350`）+ 零消费弹窗排斥 + 2 拍零点击 `hero_levelup_post_settle` 屏障彻底隔断经验耗尽迟弹 `Obtain more` 遭故事 `(680,45)`/升星 `(615,872)` 误点入储值中心；③ Section 0 补齐纯视觉 `modal_get_more_close_x` 兜底与无叉 `key:back` 失败闭环；④ 补齐 2 拍 `hero_star_up_enter_settle`/`hero_story_enter_settle`；叠加 W56.133 双向唤醒与慢 720p 稳帧** |
| **16** | 常规活动巡检 (`events` / `regular_events`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `900` 轮 / 策略 `1800s` (30m；全扫无免费项 `7200s` 2h 退避；空访/付费页签退避 `3600→5400→7200s` + `cond_cd:regular_events` 联动 `ranked_events`；节奏感知晚切片 `>=50s` 或余 `<10rd` 延后；中段 `>=72s` 或余 `<=4.0rd` 优雅让行仅冷 `45s`) | `signal_hud_events_regular_red` / `_16x9`、`rt.shouldRun("regular_events")` 通过且满足节奏感知 `maxSliceEventsSec=50/10rd` 预算 | `enter` → `claim`（`shouldYieldForSliceBudget(72s/4.0rd)` 预算检查 + 三端标题识别 + P0 付费页签盾 + 绿钮 + 发光箱 + 红点标签）→ `exit` | **已加固(W56.119)** | **W56.119 (Ops Wave 84 / `SUB100_OPT::events` / `mumu2_155130_57e2`)：将晚切片门控由 `62s/7rd` 收紧至节奏感知 `50s/10rd`（留足 `>=22s` 裕量于中段让行 `72s/4.0rd` 前），避免重型前置任务后强入常规活动触发零领 `events_slice_budget_yield`** |
| **17** | 背包常规清理 (`bag`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `90` 轮 / `180s` | `signal_hud_bag_red`（受 `quick_modal` `68s/6rd` 门控） | `enter` → `act`（切「其他」红点使用宝箱）→ `exit` | 稳定 | `refillMode=false` 时不开资源箱，仅清理「其他」标签免费礼包 |
| **18** | 野外灯塔情报 (`intel`) | [mod_intel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_intel.lua) | `150` 轮 / 派兵后 `1500s`（纯 0 钉待机 `7200s` 2h 且同步 `al_cd_intel=7200s`；仅余不可胜钉 `intel_only_unwinnable_pins` 阶梯锁 `1800→3600→7200s` 同步设 `intel_cleared_until_ts` 立即解锁采集；体力枯竭 `1800s`；与 `world_gather` 跨模块统一满队连击 `900→1800→2700→3600s`；出征确认阻塞 `240→480→720→900s`；跨切片 `intel_deadlock_wake_for_gather` 600s 内 `<=2` 次无清盘熔断 `600s`；节奏感知晚切片 `>=56s` 或余 `<9rd`/`<15` 轮延后；中段 `>=50s` 或余 `<=9.0rd` 预提交 `intel_done` 优雅回城仅冷 `45s`） | 野外已解锁且未处于野外/队列满/体力枯竭/不可胜锁/出征确认阻塞锁定且满足节奏感知切片预算（`prioritizeStaminaBeforeGather` 优先于长采集） | `enter`(暴风雪 `hud_world_btn` 2 拍重试 + 切世界上限 3 + 弹窗打断重切 + 实证解锁 `confirmWildernessUnlocked`) → `map`(优先双完成勾 `intel_pin_completed_check`/`_v2` + 7 枚历史 20:9 钉封顶 `y2=2360` 绝不误扫底部探照灯绿条 + 零行军抗闹钟剑钉 + `pendingUnwinnablePinSkip` 拉黑重扫 + `50s/9.0rd` 预提交优雅让行) → `act`(`btn_intel_goto_view_blue` 单击稳帧 + `btn_world_march_deploy_blue` 前强制检 `march_low_win_chance_red` 红字 `本次出征胜算较低` 零损兵退回 + `btn_world_beast_attack_orange` 3 拍满队稳帧) → `exit`(5 拍 `intel_city_return_settle`) | **已加固(W56.118)** | **W56.118 (Ops Wave 83 / `mumu2:ISS-8023b03c`)：① 新增无损 `march_low_win_chance_red`（红字 `本次出征胜算较低`）于出征前拦截不可胜自杀出征、拉黑重扫剩余可胜钉并在仅余不可胜钉时预落盘 `1800→3600→7200s` `intel_unwinnable_until_ts` + 解锁采集；② 7 枚历史 20:9 `intel_pin_*` 封顶 `y2=2360` + `strictRegion=true` 根除底部 `[7] 87/90` 探照灯绿条 `(218,1077)` FP；③ 情报让行收紧 `50s/9.0rd` 并在 `sExit` 前预提交 `intel_done`；④ `intel_deadlock_wake_for_gather` 增设 600s 内 `<=2` 次无清盘抑制 `intel_deadlock_wake_suppressed` 永禁跨切片宏循环** |
| **1a / 1d / 19** | 野外四队资源采集 & 降级打野 (`world_gather`) | [mod_gather.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_gather.lua) | `120` 轮 / 策略 `600s`（`base>=600` 长采连续满队 4 阶退避 `900→1800→2700→3600s` `6.0x` 上限 `3600s`，与 `intel` 跨模块共享连击，成功派兵或实时 `used<max` 清零双键；`base<600` 保留 `{1.0..3.0}`；节奏感知晚切片 `>=56s` 或余 `<8rd`/`<15` 轮延后下切片；主线预留槽与出征确认阻塞让行冷却 `<=240s` 不设 `march_queue_full_until_ts`；缺货唤醒 `600s`；`>=900s` 公平通道） | 野外已解锁且未锁野外/行军满且满足节奏感知切片预算（`maxSliceGatherSec=56/8rd`）；**Priority 1a 缺货紧急唤醒** + **Priority 1d 900s 反饿死公平通道（居 Priority 1c 主线之后）** + Priority 2e 常规通道；同切片 `intel` 先行或持续确认阻塞 `streak>=3` 跨切片解锁采集 | `enter`(切野外云雾等待 `maxEnterTicks 7→12` 心跳 2/5/8/10 + 搜索前 `行军 X/Y` 满队短路 + `used<max` 立即清双连击 + `guide` 1 槽预留让行 + `confirmWildernessUnlocked`) → `search` ↔ `act` → `exit`(`world_transition_timeout` 首次见 `hud_city_btn` 且 0 派兵单次回切 `sEnter` + `st.reachedWorld` 守卫严防误锁 `wilderness_locked`) | **已加固(W56.116)** | **W56.116 (Ops Wave 81)：`shouldDeferGatherForStaminaTasks` 在持续确认阻塞 `intel_march_confirm_blocked_streak>=3` 时跨切片解锁 `world_gather` 防止 15m 饿死；叠加 W56.108 节奏感知与 W56.107 `{900..3600}`** |
| **20** | 探险挂机与推图 (`explore` / `explore_red`) | [mod_exploration.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_exploration.lua) | `90` 轮 / 策略 `900s`（挂机箱策略 `idleChestMinHours=8h`=`28800s`，经 `qq_daily_handoff` 满箱直跳时一次性豁免；空箱退避 `1800s`；`hub_wait_timeout` 按 `not chestClaimedThisFlow` 触发 `300→600→1200s` 空访退避；战败指数退避 `300→14400s` 且按连败累计战力点 `2/5/8/12` 解锁；推图受节奏感知 `>42s/12rd` 门控、收箱受 `fast_hud 74s/4rd` 门控） | `signal_hud_explore_red`、`hud_btn_explore` 或 `qq_daily_handoff -> sExpEnter` | `enter` → `hub`（`explore_idle_chest_pill_green` + `btn_explore_battle` / 纯视觉常规关 `btn_explore_battle_universal` / 纯视觉 Boss 关 `btn_explore_battle_boss_universal` + 去耦合 `rawExploreHubHeader` 未知关安全回退）→ `deploy`（纯视觉底缝 `btn_explore_quick_deploy` + `btn_explore_fight_start`）→ `combat` → `exit` | **已加固(W56.135)** | **W56.135 (Ops Wave 100 / `mumu3:ISS-b2756b5f` `#200`)：① 新增零文字/零背景纯视觉 Tier-0 `universal` Boss 关 CTA `btn_explore_battle_boss_universal`（568 帧全库锁 5/5 TP `score=1.00` 贯通 EN 720p 第 5 关 + ZH 1440p 第 175 关, 0/563 FP）并全链路接入 `mod_exploration`/`mod_autoloop`/`mod_guide` 及 `isArenaScreen` 排斥；② `btn_explore_battle_boss_fallback` 改用 `rawExploreHubHeader` 脱离 `arena_screen_header_16x9` 英文顶栏误中（严守真实竞技场/英雄/HUD 排斥）；③ `st.hubWait>=9` 改检 `not st.chestClaimedThisFlow` 根治跳过箱冷却后空退零退避循环** |
| **21** | 探险/万国远征竞技场每日免费挑战 (`arena`) | [mod_arena.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_arena.lua) | `1800` 轮 / `3600s`（`0/5` 耗尽或未解锁直锁 `21600s`；空访退避 `3600→10800→21600s`；第 2 场开战前 `elapsedSec > 45s` 优雅让行 `arena_next_battle_slice_yield`） | 低优先级（核心 F25 支柱下方）；左侧快捷队列可见（`hasQuickQueueTab`）→ Tab 3「日常」红点自门控 (`quick_queue_arena_icon` + `quick_queue_arena_go_red` + 同行联盟互斥校验) 或 `arena_resume` / 跨切片 `arena_live_combat_resume`（由 `arena_combat_active_until_ts` 持久驱动，抢占 `explore_live_combat_resume`） | `enter`(快捷队列 Tab 3 日常) → `hub`(首入 `arena_enter_qq_daily` 吸收 1 拍 `450ms` `arena_enter_settle` + 第 2 场前 `elapsedSec>45s` 让行 → `nav.isArenaChallengeList` 挑第 5/4 行弱敌) → `pick`(SLG `进攻阵容配置` 蓝「开始战斗」或 5 英雄 `一键上阵`+`战斗`) → `combat`(临界区持久化 `arena_combat_active_until_ts` +180s + `nav.isArenaResultScreen` 胜/败安全底点退屏上报 `arena_battle_done(outcome,resumed)` 并清持久锁) → `exit` | **已加固(W56.116)** | **W56.116 (Ops Wave 81 / `exploration` 60%→100%)：进入实战持久化 `arena_combat_active_until_ts` (+180s) 并导出 `sCombat`，跨切片实时战斗与结果屏均直入 `arena_live_combat_resume` (`group="arena"`) 规范计入 `arena_battle_done(resumed=true)`；同步增补 `maxArenaNextBattleSliceSec=45` 第 2 场前优雅让行（`arena_next_battle_slice_yield`）防止切片尾截断；叠加 W56.114 稳帧与 W56.106 零消费护盾** |
| **24** | 排行榜每日免费点赞 (`rank` / `N_rank`) | [mod_rank.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_rank.lua) | `3600` 轮 / `43200s` (12h 持久化每日冷却) | 低优先级（快捷队列已解锁 + `allowRank` 且未处 12h 持久化冷却）或 `rank_resume` | `loop_rank_enter` → `loop_rank_act`(领主档案 → `排行榜` → `个人实力`/`大熔炉等级` → 榜一档案 → 红心点赞 `{ commit = true }`) → `loop_rank_exit`(`<` + 右上 `X` 一步回城)；单测 `homing_to_city → rank_solo_enter → rank_solo_act → rank_homing_exit` | **已加固(W56.80)** | **W56.80 (Ops Wave 45)：重采无背景红心 `rank_other_profile_heart_btn` (`capture={1440,2560}`, `4/4 TP score=1.0` 贯通 20:9/16:9/720p, 0% FP) 根治 16:9/720p `rank_heart_unavailable` 漏点，并在 `isSafeRankTap` 增补 `bottom_right` 投影保护相邻 `赠礼` `>=24px` + 6 场景 `solo_rank`（含 16:9 单测）** |
| **25** | 商队护送 / 雪原商路 / 镖车 (`truckescort` / `N_truck`) | [mod_truck.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_truck.lua) | `1800` 轮 / `14400s` (4h 派车/未解锁退避；满槽运行 `3600s` 1h) | **主城 HUD 自门控**：仅当无损 `hud_truck_escort_btn` (`main_icon_2426001`) 现身且未处冷却时触发（低本未解锁 0 点击零开销！）或 `truck_resume`（**严禁冷接管通用确认窗**） | `loop_truck_enter` → `loop_truck_act`(完成宝箱气泡/免费收奖 → 道路绿 `+` 开出发窗 → 免费蓝 `护送`置位 `departTapped=true` → 仅当 `departTapped==true` 且零加速/商城风险时点非 SSR 蓝 `确定` `{ commit = true }`) → `loop_truck_exit`(`key:back` + `<` 一步回城)；单测 `homing_to_city → truck_solo_enter → truck_solo_act → truck_homing_exit` | **已加固(W56.96 P0)** | **W56.96 P0 CRITICAL (`mumu1_20261209_130558_bf1e`)：从 `isAnyTruckScreen` 彻底剔除通用橙/蓝缝 `isTruckConfirmModal` 杜绝 `truck_resume` 冷接管非货车弹窗误入商城；`stepTruckEscort` 强制要求同趟已点 `truck_btn_depart_blue` (`state.departTapped==true`) 且零 `btn_speedup_use_blue`/商城/钻石/雇佣风险共存方准点击 `truck_btn_confirm_depart_blue`；叠加 W56.80 P0 硬禁 `BtnRefresh` 与 PvP 页签** |
| **26** | 联盟总动员领奖与白名单接单 (`mobilization` / `N_mobilization`) | [mod_mobilization.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_mobilization.lua) | `1800` 轮 / 独立 `3600s` (1h 活跃活动正常/无安全单；确认未开 `14400s` 4h；单测退窗同步覆写过期未开锁；永不受 `regular_events` 阻断) | 低优先级：`allowMobilization` + `rt.shouldRun("mobilization")` + 独立冷却到期 + `M.findEventsHubEntry`（无红点 `hud_btn_events_regular` 优先）+ QQ/联盟入口（或 `mobilization_resume`） | `loop_mobilization_enter`(`常规活动` 横滑寻标 `mobilization_tab_inactive`) → `loop_mobilization_act`(`BtnMilestone` 礼盒红点 → `一键领取` → 板面 `领取` → 活跃倒计时条守卫 `mobilization_task_active_timer` → 白名单安全卡含金/紫/蓝野兽+未占生肉 → `isBuyConfirmGuardActive` & P0 `rejectQuestRefreshZone` (`tx<=704*sx`) 双护盾 + 优先纯视觉 `mobilization_quest_accept_blue_v2` 蓝 `接受`/`Accept`) → `loop_mobilization_exit`；单测 `homing_to_city → mobilization_solo_enter → mobilization_solo_act → mobilization_homing_exit` | **已加固(W56.131)** | **W56.131 (Ops Wave 96 / `mumu1:ISS-70f2c194` & `ISS-7167ccba`)：① 收紧 `mobilization_buy_confirm_guard` `{610,425,670,490}` 并新增 `isBuyConfirmGuardActive`（排斥任务详情与退出确认窗，并修复 `M.isSpendHazardPresent` 绕过）；② 新增零文字纯视觉 Tier-0 `universal` `mobilization_quest_accept_blue_v2`（376 帧 7/7 TP `score=1.00`, 0/369 FP）与 P0 护盾 #5 `rejectQuestRefreshZone` (`tx<=704*sx`) 硬禁左橙钮 `刷新任务`；③ 联动 `common_nav.lua` 彻底根治 `modal_exit_game_cancel_orange_v2 -> modal_exit_game_cancel_orange` 二周期震荡（Wave 96 双语 7 场景 + `solo_mobilization` 10 场景全绿）** |
| **保底** | 战败后熔炉追赶 / 快捷日常巡检 / 轮换防饿死与全冷却优雅收尾 | [mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua) | 通用节奏感知晚切片门控覆盖全部主城新派发（`research 36s/12rd`、`explore 42s/12rd`、`intel 56s/9rd`、`gather 56s/8rd`、`hero 60s/8rd`、`events/periodic 62s/7rd`、`city_queue 64s/7rd`、`quick_modal 68s/6rd`、`fast_hud 74s/4rd`，严禁门控 `*_resume`）；待机 `6` 拍（~18–20s）轮换唤醒受 `maxSliceStandbyWakeSec=68/6rd` 及候选分级门控抑制（`standby_wake_late_slice_suppressed`）；`qq_daily_sweep` 晚切片 `>=68s/6rd` 延后，单趟最多重开 `3` 次（`reopenAfterTodo < 3`），`claimed>0`/交接冷 `600s`、瞬态受限冷 `900s`、晚切片延后冷 `35s`、纯长策略/0 红点待机冷 `1800s`、未知子屏空退 `900→1800→3600s`；`autoloop_cooldowns_restored` 显式上报 `qq_daily` 剩余秒数 | 所有常规模块处于冷却或无触发信号；`qq_daily_sweep` 由 `hud_quick_queue_tab_red` 驱动且受节奏感知 `maxSliceQqDailySec=68/6rd` 门控 | `autoloop_hub` Phase 3（含 `arena_live_combat_resume` 抢占 `explore_live_combat_resume`、统一 `onExploreUiQuick` 与 `onArenaOrExploreHeader`）+ `sQqDailyAct`(内联免费领 `探险挂机收益` 满箱（战败锁/禁用期点 `explore_idle_chest_pill_green` 或右象限 `tutorial_hand_dr`/`dl` 遮挡兜底 `qq_daily_explore_chest_tap_hand`→`btn_explore_claim_chest`，严禁点 `btn_explore_battle`，领毕退 `<` 重开 `qq_daily_reopen_after_explore_chest` 连扫 `仓库补给`/`丰盛的招待`）+ 1 拍 `qq_daily_subscreen_settle` 未知子屏淡入守卫 + `qq_daily_reopen_after_warehouse`/`_activity`/`_feast`/`_instant` + `sExpEnter` 交接 + Priority 3 联盟（3c）先于竞技场（3d）+ 多行受限逗号保真 `w62.addQqDailyGatedReason`) | **已加固(W56.116)** | **W56.116 (Ops Wave 81 / `mumu1:ISS-0ddea134`)：① `loop_qq_daily_act` 解除 `探险挂机收益` 领箱对 `allowExplore`/战败锁的门控，在战败锁定/禁用期直接内联免费领箱（`explore_idle_chest_pill_green` 或右象限 `tutorial_hand_dr`/`dl` 遮挡兜底 `qq_daily_explore_chest_tap_hand` → `btn_explore_claim_chest`, 0 战斗点击）退出 `<` 并重开快捷队列同趟连扫 `仓库补给`/`丰盛的招待`；② 未知 `<` 子屏增补 1 拍 `qq_daily_subscreen_settle` 淡入稳帧；③ `autoloop_hub` 优先派发跨切片 `arena_live_combat_resume` 并配一次性 `wave56116_qq_intel_migrated_v2`（`wave56116_stale_locks_migrated`）清旧 `explore_chest_empty_until_ts`/`qq_daily`/`intel` 滞留锁（0 新增闭包局部变量）** |

### 主城 HUD 全模块入口总览图（Plate 01）

![主城 HUD 13 大模块入口与零消费禁区](./assets/flows/01_city_hud_entries.png)

**Plate 01 编号图注（`phone 1440×3200` 实机截图）**：
- **① 左侧快捷队列标签**（`hud_quick_queue_tab_red`）：Lv.7+ 大熔炉升级、学院研究、三兵营训练的确定性跳转入口（Lv.1–Lv.6 无快捷队列时自动改走顶部温度标牌 `hud_temp_badge` → `>>`）。
- **② 顶部 VIP 入口**（`hud_btn_vip` / `signal_hud_vip_red`）：触发 VIP 每日点数领取。
- **③ 右上 常规活动**（`signal_hud_events_regular_red`）：触发常规活动红点与发光里程碑宝箱巡检。
- **④ 右上 登录好礼/7日签到**（`signal_hud_7day_calendar_red`）：触发签到/登录好礼领取。
- **⑤ 右上 丰收与欢宴**（`signal_hud_harvest_feast_red`）：触发季节活动流水线。
- **⑥ 右下 领主指令**（`hud_btn_chief_orders_red`）：触发单趟多连颁布（≤4 条，施工忙态跳过 `加速建造`）。
- **⑦ 右下 邮件**（`hud_btn_mail` / `signal_hud_mail_badge_v3`）：触发多标签红点巡检与一键领取。
- **⑧ 左下 主线章节卷轴**（`quest_scroll_icon`）：触发章节任务与主线引导；上方另有底部任务入口 `hud_btn_missions`。
- **⑨ 底部 探险**（`hud_btn_explore` / `signal_hud_explore_red`）：进入探险挂机宝箱与实时战斗接管推图。
- **⑩ 底部 英雄**（`hud_btn_hero` / `signal_hud_hero_red`）：进入双布局招募、碎片免费解锁与红点养成。
- **⑪ 底部 背包**（`hud_btn_bag` / `signal_hud_bag_red`）：资源箱安全补货或「其他」标签红点清理。
- **⑫ 底部 联盟**（`hud_btn_alliance`）：进入联盟宝箱、科技、互助、商店四连流水线。
- **⑬ 底部 野外**（`hud_world_btn`）：切换世界地图执行灯塔情报与 4 队连发资源采集。
- **禁（紫红框）**：顶部「每日特惠/商城」、右侧「超值活动」、底部「商店」——脚本零消费保护，绝不点击。

---

## 主城 Lv.1 → Lv.25 全周期自循环能力矩阵（F1–F25 架构保障）

`whiteout-autoloop v1.50.135` 面向《寒霜启示录》**从 Day-0 建号（大熔炉 Lv.1）一路无人值守演进至大熔炉 Lv.25** 的完整生命周期设计，结合 **`gmRuntime v2.6.0`（内嵌 Wave 60 `ESC-65` 全量付费栏安全护盾 + Wave 89 `ESC-146` `rt.applyQaClearCooldowns`）**三分辨率锚点内核、**100% `gmEngine 1.4.0` Clean-VM 磁盘持久化 `rt.persist` (`crossSliceGlobalCount: 0`, `undefinedGlobalReadCount: 0`)**、**Wave 46 声明式游戏经济策略图谱（`gmide.economy.json` → `_G.GM_ECONOMY_POLICY` + `rt.canSpend`/`rt.commitSpend` 全链路消费门禁）**、**Wave 50/51/Ops Wave 42/59/61–100 运营条件策略（`gmide.conditions.json` 实时编译 `policyHash: 739f3b0ac8b1a6f3` → `_G.GM_MODULE_POLICY`）**与 **`gmIDEv2` 平台运维保障层**，消除不同炉龄阶段界面布局变化、弹窗干扰、资源断档与沉默零产出瓶颈：
- **Wave 56.135（Ops Wave 100 — `mumu3` EN 工单 `ISS-b2756b5f` / `hsqsl#200` `INEFFECTIVE_VISIT_LOOP::explore::exploration_complete` 探险 Boss 关纯视觉跨语言与空退退避三联根治）**：
  - **[Fix 1 — Tier-0 纯视觉 `universal` Boss 关 CTA `btn_explore_battle_boss_universal` 与 `isArenaScreen` 排斥 (`common_anchors.lua` + `common_nav.lua` + `mod_exploration.lua` + `mod_autoloop.lua` + `mod_guide.lua`, 0 条语言分支)]**：实机无损采图 `mumu3_w100_explore_hub.png`（EN 720p Stage 5 Boss）与 `mumu1` 1440×2560 Stage 175 Boss 联合证实三层叠加根因：① Boss 关（每 5 关）以放大的居中橙红骷髅六边形（`0xD15220` + 白骷髅）替代常规橙色胶囊，导致 `btn_explore_battle_universal`（仅匹配橙胶囊）与 `btn_explore_battle`（采样中文字 `探险`）双漏识；② `arena_screen_header_16x9` 误中较宽的英文 `Exploration` 顶栏 `(176,53)` 令 `nav.isArenaScreen()=true`→`hasExploreHubHeader()=false`，直接盲化了 Wave 56.133 兜底；现经 `anchor_extract` 提取纯视觉零文字/零背景/零宝箱色 `btn_explore_battle_boss_universal`（`capture={720,1280}`, `attach="bottom"`, `strictRegion=true`, 全点 `localGradient<=2`，Tier-2 全库 568 帧三分辨率双语锁 **5/5 TP `score=1.00`, 0/563 FP `0.00% FP`**，债务维持 `344<=344`），同步接入 `mod_exploration`（`M.register`/`sEnter`/`sHub`/`sCombat`）、`mod_autoloop`（`EXPLORE_SUBSCREEN_ANCHORS`/`onExploreHubForQq`/`onExploreUiQuick`）、`mod_guide`（4 处）及 `common_nav.isArenaScreen`（同步排斥 `explore_idle_chest*`、100% 保留真实竞技场唯一锚点）与 `tryTapSubscreenTutorialHand`。
  - **[Fix 2 — `btn_explore_battle_boss_fallback` 去耦合 + `hub_wait_timeout` `not st.chestClaimedThisFlow` 空访退避修复 (`mod_exploration.lua`)]**：① `sHub` 兜底改用 `rawExploreHubHeader`（`explore_hub_header`/`_720p`）并严守全部真实竞技场（`arena_main_banner_marker`/`arena_main_reward_icon`/`arena_screen_header_720p`/`arena_screen_header`/`btn_arena_challenge_blue`）、英雄屏与主城 HUD 排斥，杜绝未来新关卡徽章被 `arena_screen_header_16x9` 误盲；② `st.hubWait >= 9` 超时检查由 `not st.chestDone` 修正为 `not st.chestClaimedThisFlow`，解决挂机箱因 8h 冷却跳过（`explore_chest_cooldown_skip` 置 `st.chestDone=true`）后空等退出漏调 `onBlocked(r, "hub_wait_timeout")` 导致 `autoloop_standby_wake` 每 2 分钟反复空进探险的问题；新增双语 5 场景 `solo_autoloop_wave100_scenarios.json` + 英文 3 场景 `locales/en/solo_autoloop_wave100_en_scenarios.json`。
- **Wave 56.134（Ops Wave 99 — `mumu3` EN 工单 `ISS-10511fac` `PROGRESSION_BOTTLENECK::SURVIVOR_ARRIVAL_UNACCEPTED::survivors` 跨语言纯视觉根治）**：
  - **[Fix 1 — 三枚纯视觉 Tier-0 `universal` 幸存者抵达锚点升级与历史债务缩减 (`common_anchors.lua` + `gmide.i18n-debt.json`, 0 条语言分支)]**：实机无损采图 `mumu3_w99_survivor_arrive_modal.png`（EN 1 幸存者夜间虚化背景）并与中文 4/5 幸存者无损帧像素对比证实：① 旧 `modal_survivor_arrive_banner` 顶部两角偏移 `±306|-178`（720p `y=191..213`）落于不透明雪山画框之外的半透明天空区，昼/夜主城背景变化（夜间 `0x1D1C1D` vs 基准 `0x474851`，通道差 52）导致 `mumu3` 全程漏识并在 `loop_survivors_arrive` 空等 6 拍超时进 1200s 退避；② 旧 `btn_welcome_survivors_blue` 采样中文字形像素在英文 `Welcome in` 漏识，而旧 `btn_welcome_survivors_blue_720p` 误采白字区非纯安全区。现经 `anchor_extract` 跨 EN 1 人 + ZH 4 人 + ZH 5 人三帧重采为 3 枚零文字零透明背景 Tier-0 `universal` 锚点（`capture={720,1280}`, `attach="center"`, `strictRegion=true`）：`modal_survivor_arrive_banner`（雪地行者不透明内画 `y=280..400`）、`btn_welcome_survivors_blue`（顶边 sky-blue 窄带 + 左外浅蓝卡等宽安全区 `y=1042..1048`，0 文字像素，排斥更宽的镖车 `护送` 钮与更低的专属装备钮）及互补底棱 `btn_welcome_survivors_blue_720p`（底棱 `y=1102..1108` + 左外浅蓝卡等宽安全区）；Tier-2 全库 668 帧（三分辨率双语）单次锁定三锚均达 **3/3 TP `score=1.00`, 0/665 FP (`0.00% FP`)**，全部移出 `gmide.i18n-debt.json`（债务 `347 → 344 <= 345`）。
  - **[Fix 2 — 横幅门控 `welcome_modal_interrupt` + `resolvePanelScale(r)` 真 1440 基准缩放 + 慢 720p 运镜/退窗稳帧 (`common_nav.lua` + `mod_city_ops.lua`)]**：① `common_nav.lua` 在 `autoloop_hub`/`*survivors*` 态外严格以唯一零消费 `modal_survivor_arrive_banner` 门控 `welcome_modal_interrupt`（即使横幅本身置位 `inSubscreen=true` 亦正常放行自发抵达窗）并双联支持 `btn_welcome_survivors_blue`/`_720p`，从根源杜绝无文字安全区蓝钮在任何未知弹窗误触发；② `mod_city_ops.lua` 修复 `resolvePanelScale(r)` 恒用 `r.getScale()`（真实 `devW/1440` 缩放，根治 `capture={720,1280}` 锚点 `m.scaleX` 2× 错位），校准横幅相对兜底 `dy=+1514*s`（720p `(360,1074)` / 16:9 `(720,2148)` / 20:9 `(720,2468)` 0px 误差），将慢 720p 运镜等待 `arriveWaitTicks` 由 `6→8` 拍（`500ms`），并将 `sExit` `survivors_exit_unknown_back` 升级为 2 拍间隔（`tick==2|5`, `delay+900`）根治退窗过冲误弹 `Quit game?`；新增双语 5 场景 `solo_autoloop_wave99_scenarios.json` + 英文 3 场景 `locales/en/solo_autoloop_wave99_en_scenarios.json`。
- **Wave 56.132（Ops Wave 97 Round 6 — `mumu3` EN 阻塞工单 `ISS-715f49a8` / `hsqsl#194` `INEFFECTIVE_VISIT_LOOP::furnace::furnace_not_centered_yield` 确定性终极收敛）**：
  - **[Fix 1 — 3 枚零文字纯视觉 Tier-0 `universal` 锚点 + 温度/实力弹窗专责闭窗 + 2 拍/+2 轮 720p `tapBackArrowOrKey`/`dismissModalCloseX` 稳帧 (`common_anchors.lua` + `common_nav.lua`, 0 条语言分支)]**：新增 `modal_temp_info_marker`（207 帧 **2/2 TP `score=1.00`, 0/205 FP**）、抗外圈青色脉冲光晕的内部实力钮 `modal_bonus_overview_power_btn`（仅采钮内 `≡` 与下方静态分隔/表头，207 帧三分辨率双语锁光晕+静态双帧 **2/2 TP `score=1.00`, 0/205 FP `0.00% FP`**）及 `modal_power_breakdown_marker`（`[!]`+雪顶+浅蓝熔炉卡，207 帧 **1/1 TP `score=1.00`, 0/206 FP**），在 `tryBackOrClose` 先于 `modal_wilderness_explore_close_x` 接入 `close_power_modal`/`close_temp_info_modal`；同时将 `tapBackArrowOrKey` 与 `dismissModalCloseX` 同步升级至 **2 拍 `dismiss_settle` + `+2` 轮宽容窗**（QA 全 89 轮零退出游戏确认窗过冲）。
  - **[Fix 2 — Pre-QQ 2 拍 ~5.4s 抽屉稳帧 + 迟到抽屉捕获 + 家具有效升级遥测/干净退场 + 零消费 `战力→建筑实力提升` 传送 (`mod_city_ops.lua` + `mod_autoloop.lua`, 0 新增闭包局部变量)]**：① 全量 Pre-QQ 建筑探测（直接/左上/滑后探点/传送后探点）均升级至 `postFurnaceTapWait=2` × `1550ms` + `afterMs=delay+1150`（~5.4s 实时宽限，快机首拍零延迟短路，彻底根治 `192654_8bff` r30→r35 抽屉延迟滑出！）且 `powerJumpStage` 首行及超时前优先检查 `hasFurnaceUi/hasAnyBuildUi -> sAct`；② `loop_furnace_act` 点击 `btn_furniture_cta_blue_universal` 等家具升级钮规范上报 `city_ops_building_upgrade(kind="furniture")` + 累加 `summary.cityUpgradesStarted`、移除错误 `st.justStartedPrereqBuild` 并以 `furnace_furniture_upgraded` 干净收尾绝不回弹 `furnace_not_centered_yield`；③ 实证有效左上战力徽章 `(370,150,top_left)` → `modal_bonus_overview_power_btn` → `modal_power_breakdown_marker`（`1100ms`×3 ≈ 5.2s）一步零消费传送直达可升建筑，兜底单滑 `563–576px/600ms` (`afterMs=delay+1900`) 杜绝绕边公转。
  - **[Fix 3 — 近 P0 EN 英雄/招募屏 `gather_resume` & `btn_world_search_blue` 误触四层防线 (`common_anchors.lua` + `mod_city_ops.lua` + `shared_march.lua` + `mod_gather.lua` + `mod_autoloop.lua`)]**：收紧 `btn_world_gather_deploy_blue` 至右下 `region={940,2984,1401,3166}` + `strictRegion`/`minScore=0.96`/`capture={1440,3200}`（0/61 EN FP）、严排 `<` 子屏 `btn_world_search_blue`、`shared_march.isMarchDeployScreen` 与 `gather_resume` 全量排斥英雄/招募/探险屏；新增 11 场景双语 `solo_autoloop_wave97_scenarios.json` + 5 场景英文 `locales/en/solo_autoloop_wave97_en_scenarios.json`（`zh-Hans` **93/93 套件 633/633 场景** + `en` **99/99 套件 656/656 场景** = **192/192 套件 1,289/1,289 场景 100% 全绿**！）。
- **Wave 56.131（Ops Wave 96 — `mumu1` 工单 `ISS-70f2c194` & `ISS-7167ccba` `STAGNATION_OSCILLATION::loop_mobilization_act::modal_exit_game_cancel_orange` 联盟总动员 `公共任务`/`专属任务` 误触 `刷新任务` 根治）**：
  - **[Fix 1 — Layer-1 锚点几何收紧 + 零文字纯视觉 Tier-0 `universal` `mobilization_quest_accept_blue_v2` (`common_anchors.lua`, 0 条语言分支)]**：`mumu1_20261214_152624_2149`（`1440x2560`）实证：`loop_mobilization_act` 点开安全野兽卡弹出 `公共任务` 详情窗（左橙钮 `刷新任务` 位于 `y=1627@1440p` / `813.5@720p`，较标准确认弹窗低 `37.5px@720p`）后，宽区域 `modal_exit_game_cancel_orange_v2` 误命中 `刷新任务` 触发刷新确认窗，随即 `modal_exit_game_cancel_orange @(514,1574)` 点左橙 `取消` 回到 `公共任务`，形成 8 轮周期-2 震荡。现：① 将 `modal_exit_game_cancel_orange_v2` 区域收紧至 `{245,725,360,800}`（Tier-2 全库 377 帧三分辨率双语锁 **5/5 TP `score=1.00`, 0/372 FP `0.00% FP`**，100% 保留中/英退出游戏与确认取消弹窗并彻底拒绝任务详情 `刷新任务`）；② 收紧 `mobilization_buy_confirm_guard` 区域至 `{610,425,670,490}`（中文全库 0/327 FP，零误触更宽的 `公共任务`）；③ 将纯视觉紫币 `mobilization_quest_modal_marker` 晋升为 `localeScope="universal"`（377 帧 **7/7 TP `score=1.00`, 0/370 FP**，遗留债务由 `350 → 349`）；④ 经 `anchor_extract` 新增零文字纯视觉 `mobilization_quest_accept_blue_v2`（全点位于钮心右侧 `>=+91px` + 弹窗底部投影，全库 376 帧 **7/7 TP `score=1.00`, 0/369 FP**，覆盖 2 钮右侧与 1 钮居中跨三端双语）。
  - **[Fix 2 — Layer-2 全局打断/退窗门控 + `mod_mobilization` `isBuyConfirmGuardActive` & P0 `rejectQuestRefreshZone` (`common_nav.lua` + `mod_mobilization.lua`)]**：① `common_nav.lua` 在 `findExitOrConfirmCancelAnchor` 与 `installGlobalInterrupts` `inSubscreen` 中严格排斥 `mobilization_quest_modal_marker`，并在 `tryBackOrClose` 新增 `close_mobilization_quest_modal` 优先经 `mobilization_quest_modal_close_x` 一步闭窗（零 `key:back`，完美覆盖 QA 启动残留弹窗恢复）；② `mod_mobilization.lua` 新增 `isBuyConfirmGuardActive`（排斥任务详情与标准退出确认窗并修复 `M.isSpendHazardPresent` 下游 `sharedEventClaim.isPaidPassHazardPresent(list)` 绕过漏洞）、P0 护盾 #5 `rejectQuestRefreshZone`（`tx <= 704*sx` 硬禁左橙钮 `刷新任务` 区域）并优先使用 `mobilization_quest_accept_blue_v2`；新增 5 场景双语 `solo_autoloop_wave96_scenarios.json` + 2 场景英文 `locales/en/solo_autoloop_wave96_en_scenarios.json`（`zh-Hans` **92/92 套件 622/622 场景** + `en` **97/97 套件 640/640 场景** 100% 全绿！）。
- **Wave 56.130（Ops Wave 95 — `mumu3` EN 工单 `ISS-51b59cbf` / `hsqsl#192` `INEFFECTIVE_VISIT_LOOP::furnace::quick_queue_tab_timeout` 五联根治）**：
  - **[Fix 1 — 纯视觉 Tier-0 `universal` Slot 5 `Alliance` 底栏锁 `hud_bottom_nav_alliance_padlock` 与严格快捷队列解锁溯源 (`common_anchors.lua` + `common_nav.lua`, 0 条语言分支)]**：`mumu3_20261214_144207_dc91` R32、`144852_5dc4`、`145826_4fb6`、`150019_e273` 与 `150212_b75f` 全链路追踪实证：大熔炉 Lv.4 解锁 `Exploration`/`Heroes` 后 `hud_bottom_nav_explore_padlock` 消失（`preExploreEarlyGame=false`），但快捷队列与联盟仍未解锁（至 Lv.7 方开）；`144207` R32 中孤立 `quick_queue_close_arrow` 误命中野外弹窗过渡帧导致 `isQuickQueueOpen` 污染持久化 `qq_unlocked=1`，引发后续全部 `furnace_post_defeat_growth` 误走左缘 3 连盲点（在 `150212` 误点民居 1 抽屉）并撞暖炉无 `>>` 的 `Temperature` 弹窗退出 `quick_queue_tab_timeout`。现提取底栏第 5 格纯视觉无文字锁 `hud_bottom_nav_alliance_padlock`（全库 331 帧三分辨率双语锁 **25/25 TP `score=1.00`, 0/306 FP `0.00% FP`**，贯通 Lv.1–Lv.6 晴/霜）并新增 `nav.isPreQuickQueuePadlocked` 统一门控 `markQuickQueueUnlocked`/`isQuickQueueKnownUnlocked`/`hasQuickQueueRedDot`/`hasQuickQueueTab`/`openQuickQueue`/`isQuickQueueOpen`；同时收紧解锁溯源，强制仅当真实展开的快捷队列页签/抽屉特征（`strongQqOpen`）或高特异性非暗/暮红点边签命中时准许写盘 `qq_unlocked=1`，孤立 `quick_queue_close_arrow*` 与暗/暮签永不污染。
  - **[Fix 2 — 入城自愈清理脏 `qq_unlocked` + 2 访自愈驱逐 + 单调左缘点击封顶 + 清除幽灵 1200s 施工锁 + 保护结构性 `furnace` 空访退避 (`mod_city_ops.lua` + `mod_autoloop.lua`, 0 新增闭包局部变量)]**：① `mod_autoloop.lua` 新增 `w62.syncPreQuickQueueState` 入城见底栏锁即刻清理历史脏 `qq_unlocked`（发 `pre_qq_bogus_lock_cleared`）并补齐 `rank`/`mobilization`/`quick_troops` `isQuickQueueKnownUnlocked(r, tracker, anchors)` 传参；② `loop_furnace_open` 新增单调 `st.qqEdgeFallbackTaps` 封顶（左缘误开建筑抽屉即置 `3` 绝不在 `furnace_climb_wrong_screen_recenter` 重放 3 击，10 动作压降至 ≤3–4 动作），连续 2 访无抽屉触发 `quick_queue_tab_timeout` 自动驱逐脏锁（`qq_stale_unlock_evicted`）；③ 移除 `quick_queue_tab_timeout`/`furnace_not_centered_yield`/`non_build_screen_yield` 误调 0 参 `onBusy()` 彻底根除幽灵 1200s `construction_busy_until_ts` 锁；④ 持久化 `furnace_last_empty_reason` 与 `w62.isFurnaceStructuralEmptyLocked`，使无关 `guide` 建房进展（`guide_build_progress`/`hub_yield_sync`）仅清施工忙锁而保留 `furnace` 结构性空访退避与 `streak`（发 `furnace_empty_backoff_preserved`）；新增 5 场景双语 `solo_autoloop_wave95_scenarios.json` + 2 场景英文 `locales/en/solo_autoloop_wave95_en_scenarios.json`（`zh-Hans` 91/91 套件 617/617 场景 + `en` 95/95 套件 633/633 场景全绿！）。
- **Wave 56.129（Ops Wave 94 — `mumu3` EN 阻塞工单 `ISS-84b69bd4` / `hsqsl#190` 大熔炉 Lv.4 冰谷 3D 过场动画超时与多段剧情中断计数根治）**：
  - **[Fix 1 — `autoloop_hub` 无 HUD 3D 过场动画 4×4 RGB 运动感知稳帧与跨切片单次优雅让行 (`mod_autoloop.lua`, 0 新增闭包局部变量, 0 `_G` 全局变量, 0 条语言分支)]**：`mumu3_20261214_141425_8780` 与实机只读观察 `wave94_mumu3_obs.png` 实证：大熔炉 Lv.3→Lv.4 完工后触发无 HUD/无 `Skip` 不可交互的 3D 冰谷雪车幸存者抵达过场（`issue_c1_runtime_error.png`，`maxFrozenStreak=0` 持续动态渲染），在 720p 软件渲染 MuMu 上演进耗时 >57s 才自动切入 Sean 英文对话（`wave94_mumu3_obs.png` 含 `Skip ▶|`，实测 `locales/en/anchors.lua:btn_skip_snow` 全库 179 帧 4/4 TP `score=1.00`, `0/175 FP`），而旧 `unknownScreenSettleTicks <= 14` (~47s) 不区分静止卡屏与动态 3D 过场，在 57.3s 提前 `FAILED_EXIT: autoloop_unknown_screen_stuck`。现于 `w62` 增设 16 点全屏 4×4 RGB 采样 `sampleUnknownScreenSig`/`countUnknownSigDelta`（单点通道差 `>=18` 且 `changedPts >= 4` 并以 `unknownPrevSig` 排斥 A↔B 闪烁）：真动态前向 3D 过场清零 `unknownStaticTicks` 并发 `autoloop_cutscene_animation_wait`/`autoloop_cutscene_animation_settle`，演进至 `CUTSCENE_SLICE_YIELD_SEC` (`74s`, 自适应 `sliceWindowSec-16`) 或 `MAX_ANIM_UNKNOWN_TOTAL_TICKS` (`26`) 时经 `rt.persist` 检查 `cutscene_yield_streak < 1` 最多跨切片优雅让行 **1 次**（`checkpoint("cutscene_animation_wait")` + `autoloop_cutscene_slice_yield` → `SUCC_EXIT: autoloop_animated_cutscene_slice_yield`，累计 ~148s 双切片耐心且绝不触发 `ZERO_TRANSITION_TIMEOUT`），若连续 2 切片仍未恢复则确定性 `FAILED_EXIT: animated_cutscene_cap` 绝不掩盖坏死动画；静止与 A↔B 闪烁未知弹窗仍严格于 14 静帧 (~35–45s) 快速失败零回归！
  - **[Fix 2 — 剧情跳过 / 对话推进 / 幸存者抵达 / 章节奖励全局中断同步更新 `tracker.lastInterruptActionRound` (`common_nav.lua`)]**：修复 `mumu3_20261214_044450_7397` R38→R39 中 `btn_skip*` 命中后未刷新 `lastInterruptActionRound` 导致次拍沿用旧 `unknownScreenSettleTicks` 误发 `autoloop_unknown_screen_final_back` 的隐患；现同步覆盖 `btn_skip`/`btn_skip_snow`/`btn_skip_day`、`dialogue_next_arrow`、`modal_survivor_sick_choice_confirm`、`btn_welcome_survivors_blue` 与 `banner_chapter_reward`，并在回到主城/模块派发/成功退窗/有效中断时同步清理 `cutscene_yield_streak`；新增 5 场景双语 `solo_autoloop_wave94_scenarios.json` 与 2 场景英文 `locales/en/solo_autoloop_wave94_en_scenarios.json`。
- **Wave 56.128（Ops Wave 93 — `mumu3` EN 阻塞工单 `ISS-c3aea351` / `hsqsl#189` 主线运镜停滞与厨屋多级家具连升封顶双根治）**：
  - **[Fix 1 — 主城卷轴运镜稳帧 `guide_quest_pan_settle`、分流居中探点与前置防停滞退让 (`mod_guide.lua` + `mod_autoloop.lua`, 0 条语言分支)]**：`mumu3_20261214_131737_f630`（及 `63b2`/`cfe3`）与实机受控单点实验实证：点击 `quest_scroll_icon` `(145,1117)` 后慢速 720p 运镜+开厨屋抽屉耗时 ~1.5–2.8s（`+1200ms` 仍见主城 HUD，`+3200ms` 无二击即自动展开厨屋抽屉），而旧 `delay+450` (~1.1s) 次拍即连点重启运镜并在 R4/R7 以 `guide_centered_building (360,565)` 反复点中厨屋下方空雪，推高 `ineffective_tap streak=5` 触发 `MID_CYCLE_STAGNATION`。现将主城 `quest_scroll_icon`/`quest_tracker_banner` 延迟提至 `delay+950` 且首击后吸收最多 2 拍静默运镜稳帧（`guide_quest_pan_settle`, `850ms`/拍，不扣 `guideRounds`）；若仍停留主城，Attempt 1 保留 `(720,1450)`（100% 兼容 Wave 61/65 Lv.16+ 建筑），Attempt 2 分流至上中 `(720,1060)`（720p `(360,370)` 直击放大厨屋），第 4 击仍未离城即在 `stagnantWarnActions=4` 前发 `guide_quest_unresponsive_yield` 并交有界退避 `quest_tracker_unresponsive_yield`，彻底消除 `MID_CYCLE_STAGNATION::follow_guide::quest_scroll_icon`。
  - **[Fix 2 — 纯视觉 Tier-0 `universal` `btn_furniture_cta_blue_universal`、10 点 RGB 进展感知家具连升与 `btn_prereq_goto_blue` 家具抽屉排斥 (`common_anchors.lua` + `mod_guide.lua` + `mod_city_ops.lua`)]**：实证厨屋 Lv.2 升级需连续 8–11 次同位家具蓝钮点击（`Upgrade` + `Next`），且每次升级发光动画耗时 ~1.2–1.5s；旧字形锚点随木料数字抖动、`delay+250` 过短叠点、且固定 `unifiedCap=4` 在仅升 2–4 级时即误触发 `guide_furniture_same_spot_capped` 并退出加罚 90→150→240s 空访冷却（同时 `cfe3` R13 中 `mod_city_ops` `btn_prereq_goto_blue` 穿透家具抽屉误点同一蓝钮）。现经 `anchor_extract` 提取零文字/零图标左缘亮蓝纯视觉 `btn_furniture_cta_blue_universal`（全库 179 帧三分辨率双语锁 `6/6 TP score=1.00`, `0/173 FP`，含厨屋 100% 灰钮与 1440×3200 加速弹窗负例）优先接入 `tryFurnitureAction`（`delay+750` + 全量零消费弹窗守卫）；新增跨三分辨率底部锚定 10 点静态抽屉 RGB 签名 `sampleFurnitureCardSignature`，在 `not hasHeaderUpgrade` 下实证进度条/家具图/属性栏变化即重置同位连击（`guide_furniture_progress_detected`，记 `_guideBuildProgressInVisit=true`，单访硬顶 16 击），真无响应仍严守 `cap=3/4`；并将 `mod_city_ops.lua` Step 3 `btn_prereq_goto_blue` 显式排除 `inFurnitureDrawer`；新增 6 场景双语 `solo_autoloop_wave93_scenarios.json`。
- **Wave 56.127（Ops Wave 92 — `mumu3` 英文主线建筑升本闭环与探险前置 `guide`/`furnace` 有界空访退避根治）**：
  - **[Fix 1 — 纯视觉 Tier-0 `universal` 建筑头栏 `Upgrade`/`升级` 与底部居中 `Upgrade`/`Build`/`升级`/`建造` CTA (`common_anchors.lua` + `mod_guide.lua` + `mod_city_ops.lua` + `mod_autoloop.lua`, 0 条语言分支)]**：离线诊断 `mumu3` 英文 Cookhouse Lv.1 家具满级抽屉与升级需求页实证：旧 `btn_building_header_upgrade` 含中文白字偏移 `25|23|0xFCFCFC` 且 `minScore=0.85` 易跨页误触 `missions_3tab_chapter`，而 `btn_build_bottom_v2`/`btn_upgrade_bottom` 依赖中文字形在英文 Cookhouse 升级页漏识。现经 `anchor_extract` 提取零文字纯视觉 Tier-0 `universal` `btn_building_header_upgrade_universal`（左圆帽亮蓝 `0x4FA5FC` + 青边 `0x97E5FD` + 头栏 `0x6288C2`，`tapOffset={74,0}` 正中按钮；Tier-2 全库 179 帧锁 `8/8 TP score=1.00` 含 `1440x3200` 2.0× 验证、`0/171 FP`，0% 误命中民居 `50%`/`43%` 绿进度条与章节窗）与 `btn_upgrade_bottom_blue`（底部居中蓝钮左圆帽 + 浅蓝底板 `0xD2DBEB`，免疫中心手势遮挡；全库 179 帧锁 `4/4 TP score=1.00` 贯通中/英升级与建造页、`0/175 FP`，0% 误命中幸存者抵达窗与联盟争霸赛）；在 `mod_guide.lua`（`tryFurnitureAction` + Priority 4b `guide_building_header_upgrade_tap`）、`mod_city_ops.lua`（`furnace_climb`）与 `mod_autoloop.lua`（`guide_resume`）均严控 `btn_building_header_upgrade_universal` 仅于 `onAnyFurnitureDrawer and not onFurnaceSheetBack` 触发，永不误点升级页右上 `返回`/`Back`。
  - **[Fix 2 — 探险前置 `guide`/`furnace` 空访退避封顶 `90→150→240s` 与入城历史 `1200s` 压平 (`mod_autoloop.lua`, 0 新增闭包局部变量)]**：`mumu3_20261214_115630_7067` R45–R48 与 `113550_424d` R12–R15 实证：早中期家具升级 6–8s 倒计时期间抽屉无新蓝钮触发 2 次退出弹跳（`guide_recovery_bounce_yield`），`markEmptyBackoff("guide", ...)` 沿用中后期 `{300,600,1200}` 直接落盘 20 分钟 `1200s` 锁（含 `al_eu_guide`、`al_cd_guide`、`cond_cd:guide_progression`），导致家具 2 秒后完工仍空等 10 切片（20m）。现新增 `w62.PRE_EXPLORE_EMPTY_BACKOFF_SCHEDULE={90,150,240}` / `PRE_EXPLORE_EMPTY_BACKOFF_MAX_SEC=240` 在 `tracker.preExploreEarlyGame==true` 时有界约束 `guide`/`furnace` 全部空访退避路径（带 `preExplore` 遥测字段），并新增 `w62.clampPreExploreEmptyLocks` 于确认加锁主城入场幂等压平升级前遗留的 `>240s` `al_eu_*`、`cond_cd:guide_progression` 与非施工忙 `al_cd_*`（发 `pre_explore_empty_backoff_clamped`，严守既有 `<=300s` 施工忙锁，且中后期 Lv.16+ 非加锁号 100% 保持 `300→600→1200s` / `600→1200→1800s` 原策略零回归！）；新增 8 场景双语 `solo_autoloop_wave92_scenarios.json`，`zh-Hans` `88/88`（`601/601`）+ `en` `90/90`（`613/613`）全绿！
- **Wave 56.126（Ops Wave 91 — `mumu3` Ch.1–Ch.5 探险前置主线长锁疏通、`wait_construction` 零双递增与真实引导升建清陈旧忙锁闭环）**：
  - **[Fix 1 — 消除 `wait_construction` 及全 `mod_guide` 路径施工忙锁双递增 (`mod_guide.lua` + `mod_autoloop.lua`)]**：`mumu3_20261214_101429_1a1b` R25+R28 实证：`wait_construction` 进 `waitExiting` 时调 `onConstructionBusy(r)`（发 `source="guide_construction_busy"`, `streak=4`, `cooldownSec=3000`），退城后 `maybeYield("construction_background_yield")` 再经 `onYield` 调 `markConstructionBusy`（发 `source="construction_background_yield"`, `streak=5`, `cooldownSec=3600`），且 `construction_busy_speedup_modal`/`header_upgrade_busy_yield` 存在同源双调。现以 `markGuideConstructionBusyOnce` + `tracker._guideConstructionBusyMarkedInVisit` 统一去重全路径，单次施工忙态严格仅记录一次、仅增一次 `streak`。
  - **[Fix 2 — 探险前置 Ch.1–Ch.5 加锁底栏有界施工冷却 `60→120→180→300s` 与历史过长锁入城压平 (`mod_autoloop.lua`, 0 新增闭包局部变量)]**：新增 `w62.syncPreExploreState`（仅当活体命中 `hud_bottom_nav_explore_padlock` 且无 `hud_btn_explore`/`hud_btn_hero`/`hud_btn_alliance`/快捷队列/野外解锁标志时置 `tracker.preExploreEarlyGame=true`，探险解锁即刻清零）及 `PRE_EXPLORE_CONSTRUCTION_BUSY_SCHEDULE={60,120,180,300}`（5m 封顶）/`PRE_EXPLORE_GUIDE_QUEST_NEEDS_BUILDER_TTL_SEC=300`；主城入场调用 `w62.clampPreExploreConstructionLocks` 将历史遗留 >300s 的 `construction_busy_until_ts`/`guide_construction_busy_until_ts`/`guide_quest_needs_builder_until_ts`/`al_cd_{guide,furnace}` 幂等压平至 `<=300s`（发 `pre_explore_construction_busy_clamped`）；中后期 Lv.16+ 非加锁账号 100% 原样保留 `CONSTRUCTION_BUSY_SCHEDULE_DENIED={1200,1800,2400,3000,3600}` 与 `7200s` 策略。
  - **[Fix 3 — 真实 `follow_guide` 升建进展与完工即清陈旧忙锁并重置 `streak` (`mod_guide.lua` + `mod_autoloop.lua`)]**：`mumu3_20261214_101624_0780` R7–R28 实证：`follow_guide` 经 `quest_tracker_banner` 领完 `Shelter 2 Lv.3` 后打开 `Coal Mine` 点击 `btn_build_bottom` 完成 `Lv.1→Lv.2` 并因 `budget_expired` 返回，但前序陈旧 1h `construction_busy_until_ts`/`guide_quest_needs_builder_until_ts`（`streak=5`）未被清除，导致后续 10+ 切片 20 分钟 0 动作空转。现 Priority 4（`btn_build_bottom`/`_v2`/`btn_upgrade_bottom`）与 Priority 4c 登记 `guide_building_upgrade_tap`/`summary.cityUpgradesStarted`/`tracker._guideBuildProgressInVisit`（遇满队列/缺货自动回滚）、`chapter_tasks` 领奖即清陈旧 `guide_quest_needs_builder_until_ts` 且 2 拍 `building_header_upgrade_settle` 不扣 `guideRounds`；新建后遇 `wait_construction` 将陈旧 `streak` 归 `1`，而无忙退返（`budget_expired`、`construction_done`）立即调用 `w62.clearStaleConstructionBusyLocks` 清除陈旧忙锁并发 `construction_busy_cleared`，同时保留 Wave 64 新建 `streak=1` 锁（`construction_busy_streak_preserved`）。
  - **[Fix 4 — QA `mumu3_20261214_110124_f221` 实机三连修复 (`common_nav.lua` + `mod_guide.lua` + `mod_city_ops.lua` + `mod_autoloop.lua`)]**：① `common_nav.lua` 对 `modal_march_queue_full_header` 增补探险前置加锁、城内抽屉/弹窗（`hud_temp_badge`/`_frost`/家具抽屉/幸存者面板）与纯主城状态（`loop_survivors_assign` 等）全面排斥，`mod_guide.lua` 在探险前置主动清除假 `tracker.marchQueueFull`，`mod_autoloop.lua` 入城即清历史脏 `march_queue_full_until_ts`/`guide_world_quest_needs_march_until_ts`/`qq_unlocked`（发 `pre_explore_bogus_locks_cleared`）彻底根治 R35→R50 假 600s 行军满锁；② `mod_guide.lua` `tryFurnitureAction` 跨 6 家具蓝钮统一空间同位计数（`±45px@720p`，头栏 `btn_building_header_upgrade` 可见时封顶 `3` 击、否则 `4` 击，发 `guide_furniture_same_spot_capped`），根除煤矿抽屉 R14–R19 切锚空转饿死升本直交 `btn_building_header_upgrade → btn_build_bottom`；③ `common_nav.lua` 新增 `clearQuickQueueUnlocked` 并在 `isQuickQueueKnownUnlocked`/`markQuickQueueUnlocked`/`hasQuickQueueRedDot` 加锁排斥、`mod_autoloop.lua` 探险前置无快捷队列且主线卷轴可见时礼让 Priority 1 `furnace_climb`、`mod_city_ops.lua` 三处 `furnace_temp_badge_jump` 优先直点实测 `hud_temp_badge`/`_frost`/`_blizzard`（720p 精准落 `(358,89)` 替代 `(362,139)`，无锚按比例回退 `280`/`184`）；新增跨分辨率双语 11 场景 `solo_autoloop_wave91_scenarios.json`，`zh-Hans` `87/87`（`593/593`）+ `en` `89/89`（`605/605`）全绿！（注：离线审计同步确认 `mumu3` 探险前置英文主城未读 `Mail (3)` 因未解锁聊天栏下移 ~65px 且 6 枚邮件内页锚点全为历史中文单语债务无英文覆盖，严禁离线盲启，待实机采图后再闭环英文邮件领取。）
- **Wave 56.125（Ops Wave 90 — `mumu3:ISS-7d5d8747` 英文 `Confirmation / Quit game?` 弹窗震荡根治与 Ch.3/Ch.4 民居家具抽屉 `btn_goto_blue` 推进闭环）**：
  - **[Fix 1 — 纯视觉 Tier-0 `universal` `modal_exit_game_cancel_orange_v2`、零 `key:back` 震荡与抽屉稳帧守卫 (`common_anchors.lua` + `common_nav.lua` + `mod_intel.lua` + `mod_gather.lua` + `shared_march.lua` + `mod_city_ops.lua` + `mod_guide.lua`)]**：`mumu3_20261214_081830_5223`（`720x1280`, `en`）实证：旧 `modal_exit_game_cancel_orange` 锚点落于 `x=257` 正中更宽的英文 `Cancel` 字符，导致 `Confirmation / Quit game?` 弹窗穿透 Priority-0 全局打断落入 `tryBackOrClose` `modal_close_x_mid`，在慢速 720p 上反复 `tap X -> dismiss_settle -> key:back` 触发 4 轮周期-2 震荡（`ineffective_tap streak=7`）。现通过 `anchor_extract` 提取零文字纯视觉 Tier-0 `universal` `modal_exit_game_cancel_orange_v2`（全点采样纯橙/纯蓝按钮内区+红角标+浅蓝底板，`tapOffset={-101,8}` 精准落于左侧橙色 `Cancel`/`取消` 中心，严禁右侧蓝色 `Confirm`/`确定`；Tier-2 全库 310 帧三分辨率双语锁 `3/3 TP score=1.00`, `0/307 FP = 0.00%`），导出零语言分支共享辅助 `nav.findExitOrConfirmCancelAnchor` 同步接入 Priority-0 `installGlobalInterrupts`（含 1 拍 `dismiss_settle` 稳帧）、Layer-2 `tryBackOrClose`（严先于 `modal_close_x_mid`，永不退化 `key:back` 震荡）及全链路行军确认守卫；并加固建筑抽屉退出分支（增补 `not M.isInCity` 守卫并将首击 `exit_building_drawer_top`/`dismiss_building_drawer` 稳帧延迟提至 `delay+750`/`delay+650` 防慢速 720p 过早发送 `key:back`）。
  - **[Fix 2 — Ch.3/Ch.4 民居家具抽屉 `_guideAwaitingTransition` 立即清零与有界 `btn_goto_blue` 蓝钮承接 (`mod_guide.lua`)]**：`cycle_1_traces.jsonl` R9–R20 实证：`quest_scroll_icon` 置位 `_guideAwaitingTransition=true` 后直接打开民居 2 家具抽屉（`building_tab_furniture_active_border`）连升 3 次（`btn_furniture_upgrade_blue`），随后英文右侧蓝钮切至仅由 `btn_goto_blue @(608,705)` 命中的状态，却因 `_guideAwaitingTransition` 未清零空转 6 拍（~8s）`guide_cloud_transition_settle` 并落入 `exit_building_drawer_top -> exit_building_drawer_key_back -> guide_empty_visit_backoff (600s)`。现进入/操作 `inFurnitureDrawer`/`onAnyFurnitureDrawer` 立即清零 `_guideAwaitingTransition`/`_guideCloudSettleTicks`，并在 `tryFurnitureAction` 末位对 `inFurnitureDrawer` 严控零消费/零钻石/零加速/零补货风险且限高 `byBottom∈[950,1350]` 承接 `btn_goto_blue`（`streak<4`，发 `guide_furniture_goto_cta`），无 `if locale ==` 分支打通全语言民居家具 `Next`/`Upgrade`/`Build`/`Go` 推进；新增跨分辨率双语 6 场景 `solo_autoloop_wave90_scenarios.json`，`zh-Hans` `86/86`（`582/582`）+ `en` `88/88`（`594/594`）全绿！
- **Wave 56.124（Ops Wave 89 — `mumu2:ISS-8f1c30ea` `CROSS_SLICE_MACRO_LOOP` 临界胜算灯塔情报 Boss 双层根治与全语言跨切片重复未清钉熔断）**：
  - **[Layer 1 — `march_uncertain_win_chance_white` 冰白警戒文案拦截与跨切片坐标持久化黑名单 (`common_anchors.lua` + `locales/{zh-Hans,en}/` + `mod_intel.lua`)]**：`mumu2` 连续 4 切片（`065746`/`070023`/`070249`/`070520`）及实机复现实证：Lv.4 金骷髅 `新手悬赏：19号`（`#4868 X:770 Y:972`，推荐战力 `516,171` vs 编队 `424,842`）行军编队页显示的并非红字 `本次出征胜算较低`（`march_low_win_chance_red`），而是冰白警戒文案 `本次出征胜负难料，请谨慎`，导致每次放行出征后均战败伤兵（战力 `-388`、返体力 `280→290`、情报停滞 `36%`）并反复饿死同图其余 9 枚可胜情报钉。现通过 `anchor_extract` 提取 `march_uncertain_win_chance_white`（`localeScope="localized"` + `locales/en/anchors.lua`/`strings.json` `textKey` 语义对齐，`1/1 TP score=1.00`, `0/1,629 FP = 0.00%` 贯通 1,630 帧全库，0 误命中绿/红胜算文案），与 `march_low_win_chance_red` 共同于 `btn_world_march_deploy_blue` 前拦截，并将不可胜坐标持久化入 `intel_pin_blacklist`（`1800→3600→7200s`），确保后续切片零损耗跳过该钉并清扫全部剩余可胜钉（同时在 `pendingUnwinnablePinSkip` 期间遇预算让行不再误将剩余 9 枚可胜钉整图锁死 1800s）。
  - **[Layer 2 — 零语言分支跨切片重复未清图钉熔断器 `pinGuard` 与 60s 在途宽限保护 (`mod_intel.lua` + `mod_autoloop.lua`, 0 新增闭包局部变量)]**：无论中/英文或任何未捕获新战败形态，`mod_intel.lua` 经 `rt.persist` 追踪同一 `(pinName, px, py)` 连续出征记录（`intel_march_pin_{x,y,ts,count,name}`）：① `<60s` 在途宽限内发 `intel_pin_inflight_skip`，仅余在途钉时以 `intel_march_inflight_wait`（`mod_autoloop.lua` 短冷却 `65s`）退城，不假置空图也不误拉黑；② 弹窗回滚（体力不足/队列满/确认窗）自动恢复 `prevMarchPinSnap` 快照，`intel_claim_pin` 领勾与 `allPinsCleared` 清图自动清理对应记录；③ 同坐标过 `60s` 宽限仍连续 `>=2` 次未清除时直接在情报图触发 `intel_pin_repeat_nonclearing_blacklist`（`1800→3600→7200s`，0 点击出征）并切换其余可胜钉，若全图仅余黑名单钉则提交 `intel_only_unwinnable_pins` 立即解锁 `world_gather`；新增双语 6 场景 `solo_autoloop_wave89_scenarios.json`，`zh-Hans` `85/85`（`576/576`）+ `en` `87/87`（`588/588`）全绿！
- **Wave 56.123（Ops Wave 88 — `mumu3:ISS-f7cd632c` 暴风雪霜冻 `hud_world_btn` 瞬时遮挡误判离城循环、探险前置假快捷队列与建筑家具抽屉有界逃逸根治）**：
  - **[Fix 1 — `hud_bottom_nav_explore_padlock` 纳入主城底栏识别与探险前置快捷队列排斥 (`common_nav.lua` + `mod_autoloop.lua`, 0 新增局部变量)]**：`mumu3_20261214_064236_3ad4`（及前序 `ddf9`/`6dc5`/`ab89`）实证：探险前置 Ch1–Ch3 账号无 `hud_btn_explore`/`hud_btn_hero`，暴风雪（`-54.9°F`/`-62.1°F`）屏幕右侧冰霜动画周期性遮挡右下 `hud_world_btn`（`x: 641→640→639→MISS`）后，`M.isInCity()` 误返 `false`，触发 `dismiss_simple_building_drawer` 交替点击 `(320,260)`（直落厨屋 1 打开其抽屉再由 `exit_building_drawer_top` 关闭形成 11 拍 `REPEATING_ACTION_LOOP`）与 `key:back`（在净主城误弹退出游戏弹窗 `modal_close_x_mid`）。现将全库 `12/12 TP, 0/157 FP` 的纯视觉 `universal` `hud_bottom_nav_explore_padlock` 接入 `M.isInCity`、`installGlobalInterrupts`（`hasBottomNavHud`/`onCityOrTutorial`）、`tryBackOrClose`（`hasCityBottomHud`/家具抽屉排斥）与 `mod_autoloop.lua`（`anyHudNow`/`anyHudMarker`/`wilderness_locked_cooldown`），并在 `M.hasQuickQueueTab`/`M.isQuickQueueOpen` 排斥加锁底栏根除民居 2 暗门柱误命中 `hud_quick_queue_tab_dark`（消除 `762d`/`8a85`/`d8ec` 误派 `research`/`quick_troops`）。
  - **[Fix 2 — 纯视觉 Tier-0 `universal` `building_tab_furniture_active_border` 与有界协同抽屉逃逸 (`common_anchors.lua` + `common_nav.lua` + `mod_autoloop.lua` + `mod_city_ops.lua` + `mod_guide.lua` + `mod_hero.lua`)]**：提取无文字安全区左边缘锚点 `building_tab_furniture_active_border`（深蓝底栏边缘 `0x384B6C` + 亮蓝激活签 `0xC5DAFA..0xDBEEFD`, `2/2 TP score=1.00`, `0/167 FP` 贯通 169 帧全库，免疫熔炉 `Enabled` 胶囊）全链路接入防 `furnace_resume` 劫持英文民居抽屉；`tryBackOrClose` 以共享 `tracker.drawerDismissEpisodeTries`（仅净主城清零）统一协同家具抽屉与简版抽屉逃逸——1:`(640,520)` → 2:`key:back (950ms)` → 3:替补雪地 `(940,420, attach="top")`（避开居中民居/厨屋且严居右付费栏左侧）→ 4:`key:back (950ms)` → 5..6:静默稳帧心跳（0 动作）→ 7+:`drawer_dismiss_exhausted` 直入 `mod_autoloop.lua` 有界静默稳帧，数学上永禁 ≥9 拍 `REPEATING_ACTION_LOOP`；新增跨语言 5 场景 `solo_autoloop_wave88_scenarios.json`，`zh-Hans` `84/84` + `en` `86/86` 全绿！
- **Wave 56.122（Ops Wave 87 — `mumu3:ISS-0e63f5c6` 幸存者状态强引导/属性详情签停滞与 `tutorial_hand_down` 民居误判根治 + `mumu3:ISS-c40ed001` 探险前置加锁野外遥测闭环）**：
  - **[Fix 1 — `mumu3:ISS-0e63f5c6` `MID_CYCLE_STAGNATION::autoloop_hub::tutorial_hand_down` 三联根治 (`common_anchors.lua` + `common_nav.lua` + `mod_city_ops.lua` + `mod_autoloop.lua`)]**：`mumu3_20261214_055129_9f97` 实证：① `tutorial_hand_down`（旧 `similarity=86` 无 `minScore`/`fallback=false`）在 720p 主城民居 2 木墙 `(196,549)` 连续误触 5 拍（R1/R31/R45/R50/R51）反复误开民居抽屉→收紧至 `similarity=90, minScore=0.95, fallback=false, capture={1440,3200}`（全库 300 PNG 0 FP）；② `loop_survivors_assign` 首访关闭 Step 1 提示后落入 Step 2 暗幕（遮暗 `survivors_panel_overview_marker`）空等 6 拍超时返 `autoloop_hub`，随后强制 `tutorial_hand_dl` 指向右下 `Details`/`属性详情` 签（`bx=1062..1088 > 1050`）遭 `inBottomRightPaidZone` 连续拒绝 5 拍并穿透至 `dismiss_simple_building_drawer` 5 连点雪致 `ineffective_tap streak=5`。现提取纯视觉 Tier-0 `universal` `survivors_panel_details_marker`（`1/1 TP, 0/299 FP`）并将 `survivors_panel_overview_marker`/`survivors_assign_plus_blue` 晋升 `universal`（`gmide.i18n-debt.json` 债务由 `352 → 350`）；`common_nav.lua` 对零消费 `onSurvivorsPanel` 豁免 `allowBottomRight`、新增 `Survivor Status` 专责解手势/退窗分支（`key:back` 交替顶中点雪，严守右侧 `首充` 护盾）并为 `dismiss_simple_building_drawer` 增补偶数拍 `key:back` 升级；`mod_city_ops.lua` `registerSurvivorsFlow` 补齐 Step-2 暗幕提示安全点击、`Details` 签回切 `Status` 签及 `sExit` 兜底退键；`mod_autoloop.lua` `survivors_resume` 同步识别 `Details` 签（0 新增局部变量）。
  - **[Fix 2 — `mumu3:ISS-c40ed001` `PROGRESSION_BOTTLENECK::LOW_DISPATCH_COVERAGE::gather` 探险前置底栏锁事实遥测 (`common_anchors.lua` + `mod_autoloop.lua`, 0 新增局部变量)]**：提取纯视觉 Tier-0 `universal` `hud_bottom_nav_explore_padlock`（`7/7 TP` 贯通 Ch1–Ch3 晴/霜 720p 主城底栏锁、`0/292 FP` 覆盖 299 PNG）；当主城 `not worldUnlocked` 且见该底栏锁时，每切片单次上报非持久化 `wilderness_locked_cooldown`（`cooldownSec=0, reason="pre_explore_bottom_nav_padlocked", preExplorePadlock=true`），不浪费任何点击且探险解锁即刻唤醒 `gather` 无滞留锁；新增 5 场景 `locales/en/solo_autoloop_wave87_en_scenarios.json`，`zh-Hans` `83/83` + `en` `85/85` 全绿！
- **Wave 56.120（Ops Wave 85 — `mumu2:ISS-39538ae1` `#170` `常规活动 → 联盟争霸赛` `banner_recruit_reward` 8 连击停滞与三端常规活动隔离根治）**：
  - **[Fix 1 — `prompt_recruit_tap_exit`/`banner_recruit_reward` 全局打断子屏排斥守卫与 3 击上限熔断 (`common_nav.lua`, 0 新增局部变量)]**：`mumu2_20261214_013517_80d7` 实证 `loop_events_claim` 领完 1 项并横滑切至 `联盟争霸赛` 后，`events_regular_title_3res` `(164,43)` 与 `无尽试炼` 红点 `event_tab_inactive_red_dot_16x9` `(649,113)` 均精确可见，但 `installGlobalInterrupts` 中唯一无守卫的 `banner_recruit_reward`（全语料 1,572 PNG 实证仅此 1 处场景误命中）在蓝色 `联盟争霸赛` 横幅 `(366,246)` 连续拦截 8 拍（R18–R25）致 `MID_CYCLE_STAGNATION (streak=7)`。现为 `prompt_recruit_tap_exit`/`banner_recruit_reward` 补齐 `not inSubscreen and not onCityOrWorldHud and not hasBottomNavHud and not onHeroDetail and not onBuildingSheet and not hasHighModalX` 守卫（刻意**不加** `not hasTopBackArrow`，确保三端保留亮 `<` 箭头的真实英雄招募奖励页及暗幕邮件/任务一键领取奖幅继续 1 击秒退），并增设 `tracker.recruitRewardTapStreak < 3` 连续上限（超限发 `recruit_reward_banner_cap_yield` 让权回退，严低于 `stagnantWarnActions=4`）防未来未知蓝横幅停滞。
  - **[Fix 2 — 三端常规活动识别对齐与 `btn_build_bottom_v2` (`报名`) / `tutorial_hand_ul` 隔离 (`common_nav.lua` + `mod_autoloop.lua`, 0 新增闭包局部变量)]**：① 统一 `onRegularEvents`（补齐横滑后 `events_regular_title_3res`）、`inSubscreen`（前置 `onRegularEvents` 并补齐 `events_regular_screen_header_16x9`）、`isVipScreen`（补齐 `_16x9`）与 `tryBackOrClose` `onRegularEventsSubscreen`（扩展至三端并排除 `onArenaSubscreen`，在 720p/16:9 横滑 `联盟争霸赛` 上同样抑制规则书 `tutorial_hand_ul` 震荡）；② `onBuildingSheet` 前置 `not inSubscreen` 消除子屏每拍 15+ 无效探测与 `btn_build_bottom_v2` 误命中 `联盟争霸赛` 底部蓝 `报名` 钮 `(350,1223)`；③ `mod_autoloop.lua` 于 `onConstructionOrUpgradeSheet`/`furnace_resume`/`guide_resume` 排除 `onRegularEventsQuick`，杜绝跨切片唤醒在 `联盟争霸赛` 上误派 `follow_guide` 点 `报名`；新增 6 场景 `solo_autoloop_wave85_scenarios.json`，全库 **`83/83` 套件 `565/565` 场景 100% 全绿**！
- **Wave 56.119（Ops Wave 84 — `mumu2:ISS-a503dc90` `loop_survivors_arrive` 死计数器超时根治 + `SUB100_OPT::hero` & `SUB100_OPT::events` 晚切片与浏览提效）**：
  - **[Task 1 — `mumu2:ISS-a503dc90` `STATE_IDLE_TIMEOUT::loop_survivors_arrive` 根治 (`common_anchors.lua` + `mod_city_ops.lua`)]**：修复 `sArrive` 在 `modal_survivor_arrive_banner` 滞留时每拍无条件清零 `arriveWaitTicks=0` 导致计数锁死在 `1` 烧穿 18 轮 `maxIdleRounds` 的死循环；现独立追踪 `arriveModalTicks`/`arriveAcceptRetries`（横幅可见期间永不重置），首击后吸收 1 拍 `survivors_arrive_settle`，对入场动画吞点执行最多 2 次重试（3 次总击、零重复计入 `summary.survivorsAssigned`/`survivors_arrival_accepted`/`onArrivalAccepted`），`arriveModalTicks>=5` 时优雅退入 `sExit`；加固 `btn_welcome_survivors_blue`（显式 `capture={1440,3200}`, `strictRegion=true`, `minScore=0.95`, `fallback=false`），新增无损 720p `btn_welcome_survivors_blue_720p`（`attach="center"`, `strictRegion=true`, 0% FP），并将受唯一横幅门控的相对兜底中点校准为 `dy=+1546*s`（720p 精确命中 `(360,1075)`）。
  - **[Task 2 — `SUB100_OPT::hero` 晚切片预算收紧、待机早醒风暴拦截与翻页稳帧消除 (`mod_autoloop.lua` + `mod_hero.lua`, 0 新增闭包局部变量)]**：① 默认 `maxSliceHeroSec` 由 `60→44`、`minNeedRounds` 由 `8→12`（距 `72s/4.5rd` 中段让行留足 `>=28s` 裕量，消除 `151654_d278`/`183130_24b6` 零巡检让行）；② `autoloop_standby_wake` 禁止在 `hero_skills_empty_until_ts > os.time()` 且 `not isReady("hero_recruit")` 时强醒 `hero`（终结 `235437_c771`/`235631_176b` 每 2 分钟早醒风暴，保留常规 Priority 2c2 调度与招募就绪唤醒）；③ `mod_hero.lua` 在 `st.heroBrowseCount > 0` 或任意 Hero Detail 控件已可见时跳过 `hero_detail_fade_settle`（仅首次开页且无控件时最多吸收 1 拍），节省特训营共鸣翻页 ~24s 直达 `hero_detail_done` 与空访退避，并将 `hero_return_attr_tab` 左移居中至 `x=260` 兼顾 3 签与 2 签。
  - **[Task 3 — `SUB100_OPT::events` 晚切片预算收紧 (`mod_autoloop.lua`)]**：默认 `maxSliceEventsSec` 由 `62→50`、`minNeedRounds` 由 `7→10`（距 `72s/4.0rd` 中段让行留足 `>=22s` 裕量，消除 `155130_57e2` 晚入零领让行）；新增 8 场景 `solo_autoloop_wave84_scenarios.json` 并同步 Wave 72 默认阈值断言，全库 **`82/82` 套件 `559/559` 场景 100% 全绿**！
- **Wave 56.117（Ops Wave 82 — `mumu2:ISS-b61d58c8` `MISSIONS_RED_DOT_PERSISTENT` 调度防饿死提权 + `mumu1` `intel_battle_victory_banner` 主城 HUD 防误触加固）**：
  - **[Fix 1 — `missions` 信号门控提权 Priority 1b1b 与待机唤醒 `badge_v3` 一致性 (`mod_autoloop.lua`，`mumu2:ISS-b61d58c8` / `084330_469c` & `083611_f366`)]**：在 `mumu2` 720p 连续 9+ 切片中，`signal_hud_missions_badge_v3` 每趟均稳定命中且 `missions` 零冷却，但因位于 Priority 2a、落后于重型多步 `qq_daily_sweep`（→`hero` 69–75s）与野外 `gather`/`intel` 公平通道（`intel_deadlock_wake_for_gather` 72–86s 连占多切片），返城后每次皆触 `elapsedSec >= 68s` → `hub_late_slice_deferred`（`missionsDispatches=0` 持续 28m+）。现将信号门控快领主城任务（~5–8 轮 / 10–18s）提权至 **Priority 1b1b**（紧随 `survivors_arrival`，严先于 `qq_daily_sweep`、`guide_chapter_priority` 与 `gather`/`intel` 公平通道，保留 `w61.checkHubLateSlice(r, "missions", "quick_modal", "priority_1b1b")` 晚切片安全并留足 ~70s 同切片余量供 `qq_daily_sweep`/`intel` 立即续跑，无红点或冷却期 0 开销），同时为待机唤醒 `consider("missions")` 补齐 `signal_hud_missions_badge_v3` 一致性（0 新增闭包局部变量）。
  - **[Fix 2 — `intel_battle_victory_banner` 主城/野外 HUD 与子屏防误触加固 (`common_nav.lua` + `mod_intel.lua`，`mumu1_20261213_082813_ffe5` R48)]**：在 `installGlobalInterrupts` 对 `intel_battle_victory_banner` 补齐 `not onCityOrWorldHud and not hasBottomNavHud and not hasCityBtn and not hasWorldBtn and not hasTopBackArrow and not inSubscreen and not onHeroDetail and not onBuildingSheet` 排斥守卫（0 新增局部变量），并在 `mod_intel.lua` `sAct` 同步增补 `not nav.isOnCityOrWorldHud` + `not btn_top_left_back_arrow` 纵深守卫，彻底根除 16:9 主城厨房屋顶 `(759,935)` 误触发 `intel_battle_victory_exit` 点底栏（`y=2401`），完整保留三端真实暗幕胜利退屏；新增 7 场景 `solo_autoloop_wave82_scenarios.json`，全库 **`80/80` 套件 `542/542` 场景 100% 全绿**！
- **Wave 56.115（Ops Wave 80 — `mumu2:ISS-d58f2cde` 主线探险大厅交接与 `小队设置` 双误判根治 + `mumu1:ISS-d12dbb9e` 快捷日常冷却分级、`qq_daily` 恢复遥测与多行 `gatedReason` 精准归因）**：
  - **[Fix 1A — 探险大厅无手势接管、探险晚切片主线防漏派与统一子屏直入 (`mod_guide.lua` + `mod_autoloop.lua`，`mumu2:ISS-d58f2cde` `145309_3d2d` r10–r19)]**：① `mod_autoloop.lua` Priority 1c、Priority 2f 与待机 `consider("guide")` 在 `w62.isGuideQuestNeedsExplore()` 生效且无可见可领奖横幅时接入 `w61.checkExploreLateSlice(r, "guide_chapter_priority")`，防止 `explore_late_slice_deferred` 触发后下拍立即把 `follow_guide` 派入第 150 关探险任务；② `mod_guide.lua` Priority 3b1（紧随 `modExplore.isActive`）识别无手势探险大厅（`explore_hub_header`/`explore_hub_header_720p`/`btn_explore_battle`，排除竞技场），在自循环模式下查询注入的 `opts.shouldDeferExploreHub(r)`——受限/晚切片时单击 `<` 退出（`guide_explore_hub_deferred` + `35s`/`300s` 冷却，**0 弹跳恢复**），允许时**不关闭探险大厅**直接交接 `explore_hub_handoff`（落盘 `guide_quest_needs_explore_until_ts`、清 `explore` 冷却/空锁并设 `guide` 60s 冷却），独立模式点击 `btn_explore_battle`；③ `autoloop_hub` 于 `onArenaSubscreen` 之后统一接管 `onExploreUiQuick`：战败锁定/禁用单 `<` 退（`explore_defeat_exit`/`explore_disabled_exit`）、`小队设置` 直入 `loop_exp_deploy`（晚切片单 `<` 退）、探险大厅直入 `loop_exp_hub`（零闭窗承接挂机箱+推图+统一战败连败同步，晚切片单 `<` 退）。
  - **[Fix 1B — `小队设置` 蓝 `一键上阵` 误判 `btn_world_search_blue` 与 `hero_list_header` 劫持 `hero_resume` 双重根治 (`mod_guide.lua` + `mod_autoloop.lua`，`mumu2_20261210_152539_3be2` r25–r30)]**：① `mod_guide.lua` Priority 0e 为 `onWorldBeastSearchUi` 补齐 `not hasTopBackArrowGuide and not modExplore.isActive` 及 `btn_explore_quick_deploy`/`explore_hub_header*` 排斥（0 新增局部变量），根治 `小队设置` 上蓝 `一键上阵` 误命中 `btn_world_search_blue` 触发假 `guide_march_queue_full_yield` 污染 `guide_world_quest_needs_march_until_ts` 并抛弃 `小队设置`；② `mod_autoloop.lua` 将 `onExploreUiQuick` 并入 `onArenaOrExploreHeader`（同步在 `furnace_resume` 排除 `onExploreUiQuick`），彻底杜绝 `小队设置`/探险大厅/实时战斗被 `hero_list_header` 误命中劫持进 `hero_resume` → `hero_slice_budget_yield`（`D` 深空）！
  - **[Fix 2 — `qq_daily_sweep` 冷却分级、`autoloop_cooldowns_restored.qq_daily` 遥测与多行 `gatedReason` 精准保真 (`mod_autoloop.lua`，`mumu1:ISS-d12dbb9e`)]**：① `restoredPersistedSummary` 纳入活跃 `qq_daily_checked_until_ts` 剩余秒数，在 `autoloop_cooldowns_restored.qq_daily` 显式上报；② 重排 Priority 3b 情报 `gatedReason` 优先级为 `isMarchQueueFullLocked()` → `isIntelMarchConfirmBlocked()` → `intelQueueFullCooling` → `intel_stamina_low`，并引入 `w62.addQqDailyGatedReason`（0 新增闭包局部变量）跨滑屏逗号聚合所有不同非晚切片受限行原因（单行不变，多行输出如 `alliance_tech_donate_cooldown,march_queue_full` 契合 `progressionMetrics.js` `split(/[,;|]+/)`）；③ 冷却精细分级：`claimed > 0` 与全部交接降至 `600s`（10m，严低于 `900s` `QUICK_QUEUE_DAILY_RED_DOT_PERSISTENT` 阈值且提速 50% 复扫）、瞬态受限（`march_queue_full`/`intel_march_confirm_blocked`/`intel_stamina_low`/`arena_handoff_cooldown`）设为 `900s`（15m）、晚切片延后维持 `35s`、纯长策略/0 红点/未知红点维持 `1800s`，并配一次性 `wave56115_qq_daily_migrated` 清空升级前孤立旧锁；新增 10 场景 `solo_autoloop_wave80_scenarios.json` 并同步 `wave59` 多行归因断言，全库 **`78/78` 套件 `520/520` 场景 100% 全绿**！
- **Wave 56.114（Ops Wave 79 — `mumu1:ISS-275cc162` 快捷日常竞技场误判 + `mumu1:ISS-f9f9ddb8` 主线子屏云雾空转 + `mumu2:ISS-4b70ee97` 主线探险战败冷却同步三项根治）**：
  - **[Fix 1 — 滑上 `联盟捐献` 误判 `quick_queue_arena_icon` 劫持 `to_arena` 与竞技场瞬态退城三层根治 (`common_anchors.lua` + `mod_autoloop.lua` + `shared_queue.lua` + `mod_arena.lua`，`mumu1:ISS-275cc162`)]**：旧版 `quick_queue_arena_icon` 采样通用蓝圆外圈 + 单白点（`56|28|0xFDFDFF`），在 `mumu1_20261210_132052_e35a` R33–R36 下滑后于滑上顶槽的 `联盟捐献` `(57,833)` 满额误命中（`w67_mumu1_04`/`w70_mumu1_03` 确定性复现），劫持进入 `qq_daily_handoff:to_arena` 并遮蔽 `灯塔情报` 触发 `returned_to_city` + 3600s 空退。现：① 经 `anchor_extract` 重采 12 点霜冻免疫盾剑内核 `quick_queue_arena_icon`（`mainColor="0x4080D4"`, `x∈[78,112]@1440p`/`[39,56]@720p`, `region={76,680,134,850}`, `capture={1440,2560}`, `attach="left"`, `similarity=92`, `minScore=0.95`, `strictRegion=true`, `fallback=false`），Tier-2 全语料实证 **27/27 + 5/5 golden = 32/32 TP score=1.0**（贯通 20:9/16:9/720p 含 `-69.9°C` 极寒），**0/2,093 + 0/124 golden = 0.00% FP 跨 2,249 PNG**（拒斥全部滑上 `联盟捐献` 与 Tab 2 `返回中`）；② `mod_autoloop.lua` Priority 3 调序 **联盟捐献（3c）严先于竞技场（3d）**且竞技场仅限未滑顶屏（`qqDaily.scrollDownTries == 0`）；③ `shared_queue.lua` `readDailySnapshot` 判定 `snap.arena` 前交叉校验同行（`<=95*sy`）无 `quick_queue_daily_alliance_icon_v4/v3/v2/v1`；④ `mod_arena.lua` `sHub` 在 `arena_enter_qq_daily` 后增补有界 1 拍 `arena_enter_settle` (`450ms`) 稳帧防瞬态 `returned_to_city`。
  - **[Fix 2 — `follow_guide` 全屏子屏零延迟跳出 `guide_cloud_transition_settle` (`mod_guide.lua`，`mumu1:ISS-f9f9ddb8`)]**：`_guideAwaitingTransition` 退出判定增补复用既有 `hasTopBackArrowGuide`（0 新增局部变量），点击 `quest_scroll_icon` 直接打开含 `<` 返回箭头的全屏子屏（研究/联盟/英雄等）时第 0 拍即清空过场标记，消除 6 拍（~8s）无效云雾心跳空转。
  - **[Fix 3 — `follow_guide → exploration_battle` 战败强制续写主线探险冷却 (`mod_autoloop.lua`，`mumu2:ISS-4b70ee97`)]**：`recordExploreDefeat(r, source)` 显式识别 `source == "guide_explore_hook" or source == "guide_explore_hook_post_interrupt"`，即便历史 4h `guide_quest_needs_explore_until_ts` TTL 已过期亦强制持久化同步 `guide_explore_blocked_until_ts` 与 `guide_quest_needs_explore_until_ts`（`math.max(curUntil, now + GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC)`）并置 `guideSynced = true`、`guideCooldownSec = remSec`（且跨切片 `explore_defeat_cooldown_restored` 无缝继承 `guideSynced = true`），根治 `mumu2` 第 150 关连败循环；新增 `solo_autoloop_wave79_scenarios.json` 6 场景全覆盖三项修复，全库 **`77/77` 套件 `510/510` 场景 100% 全绿**！
- **Wave 56.113（Ops Wave 78 — `mumu2:ISS-dbb2e226` `QUICK_QUEUE_DAILY_RED_DOT_PERSISTENT` 快捷队列日常红点双故障根治）**：
  - **[Failure Mode B — 背景免疫 `qq_daily_feast_modal_marker` 重采与 `qq_daily_themed_settle` 淡入稳帧 (`common_anchors.lua` + `mod_autoloop.lua`，根治 `mumu2_20261210_121136_9307` `unhandled_themed_subscreen`)]**：实机无损取证（`w78_mumu2_04_feast_t0.png`、`w78_mumu2_05_feast_t1.png`）发现旧版 `qq_daily_feast_modal_marker` 的 `110|-90|0x3A3C47` 与 `-110|30|0x7A4937` 采样点落在大厨帕特里克帽外模糊半透明主城背景上，当主城背景由暗建筑切为蓝雪时 `0/2` 漏识（而 `btn_qq_daily_feast_claim_green` `2/2` 满命中），导致 `sQqDailyAct` 立刻走 `qq_daily_dismiss_themed_subscreen` 丢弃免费 +120 体力！现经 `anchor_extract` 严格锁定大厨 100% 不透明帽/红帽带/额头/金胡须区域重采 `qq_daily_feast_modal_marker`（`mainColor="0xC9832D"`, `region={509,464,666,786}`, `capture={1440,2560}`, `attach="center"`, `similarity=90`, `minScore=0.95`, `strictRegion=true`, `fallback=false`），Tier-2 全语料实证 **5/5 TP score=1.0**（贯通 720p `t0`/`t1` + 1440p 领前/领后），**0/2,090 + 0/127 golden_corpus = 0.00% FP（跨 2,222 张无损 PNG）**；同步在 `sQqDailyAct` `qq_daily_dismiss_themed_subscreen` 前增补 1 拍有界淡入稳帧（`qqDaily.themedSettleTicks < 1`, `heartbeat("qq_daily_themed_settle")`, `500ms`），同步兼容 `mod_bank_embassy.lua`。
  - **[Failure Mode A — `-69.9°C` 极寒免疫行图标 + `findRowIconInBand`/`redRows` 短边缩放修复 + 1 拍雪花/回弹稳帧 (`common_anchors.lua` + `mod_autoloop.lua`，根治 `eb54`/`de5e`/`64c3` `daily_standby_unactionable_red`)]**：实机无损捕捉 `-49.9°C → -69.9°C` 暴风雪切换帧（`w78_mumu2_02` → `w78_mumu2_03`）实证左缘冰锥右扩至 `x≈44@720p` 同步击穿旧版 `alliance_icon_v3`（`x=41..44`）与 `intel_icon_v2`（`sim=92` + `x=30`），叠加 `findRowIconInBand` 与 `redRows` 扫描器误用 `math.min(devW/capW, devH/capH)`（在 720p/16:9 上将 `{1440,3200}` 锚点误算为 `0.4x`/`0.8x` 产生最高 117px `capY` 漂移）。现：① 新增 `quick_queue_daily_alliance_icon_v4`（`mainColor="0x4481D5"`, `x∈[93,117]@1440p` 严避冰锥并锚定右掌 `-10|19` + 右下白袖口 `-3|35` 排斥 Tab 1 `盾兵`/`射手`，Tier-2 **48/48 + 3/3 golden = 51/51 TP score=1.0, 0/2,047 + 0/124 golden = 0.00% FP**）与 `quick_queue_daily_intel_icon_v3`（`mainColor="0xFFFFFF"`, `capture={720,1280}`, `region={30,340,48,900}`, 未结霜白横杠+蓝缝内核，Tier-2 **20/20 + 4/4 golden = 24/24 TP score=1.0, 0/2,075 + 0/123 golden = 0.00% FP**）；② 修正 `findRowIconInBand` 与 `redRows` 短边缩放 `(devW<=devH) and (devW/capW) or (devH/capH)` 对齐 `gmRuntime.defaultUniformScale`；③ 串联 `alliance_v4→v3→v2→v1` 与 `intel_v3→v2→v1`，增补有界 1 拍雪花/回弹稳帧（`qq_daily_row_icon_settle`, 每滑屏最多 1 次、单访最多 2 次，0 新增闭包局部变量，真未知红点仍保留 `daily_standby_unactionable_red`）并将 `scrollDailyTabDown` 滑后稳帧由 `delay+250` 提至 `delay+450`；新增 `solo_autoloop_wave78_scenarios.json` 6 场景全覆盖正反向回归，全库 **`76/76` 套件 `504/504` 场景 100% 全绿**！
- **Wave 56.112（Ops Wave 77 — `mumu1:ISS-a0f9d998` `#153` & `ISS-c37795f1` 2 按钮部队编队确认窗二周期情报震荡与 `CROSS_SLICE_MACRO_LOOP` 三层根治）**：
  - **[Layer 1 — 加固 `btn_speedup_use_blue` 恢复 `common_nav` 退窗打断 (`common_anchors.lua`)]**：根治旧版 5 像素 `btn_speedup_use_blue`（`0x4DA0F5`, `sim=88`, 无 `capture`/`minScore`/`strictRegion`）在 `mumu1 1440×2560` 2 按钮部队编队 `确认` 弹窗右蓝 `出征` `(1022,1575)` 处误命中导致 `onSpeedupOrUpgradeForExitGuard=true` 彻底屏蔽 `modal_exit_game_cancel_orange` 的根因；经 `anchor_extract` 联合取样加速弹窗 `使用`（`0x0A75EA`）+ 下方居中 `一键使用` 顶边（`-180|82`, `-45|82`）+ 右下浅蓝背景（`180|82|0xDAE6F7`，严避 MIUI KM 悬浮球 `x<=1163`），`region={780,1800,1140,2150}`、`capture={1440,3200}`、`attach="center"`、`similarity=90`、`minScore=0.95`、`fallback=false`、`strictRegion=true`、`tapOffset={52,-74}`；Tier-2 全语料实证 **4/4 TP score=1.0, 0/2,081 FP + 0/123 golden_corpus FP (0.00% FP)**，且 `onSpeedupOrUpgradeForExitGuard` 全部 7 锚点在 3 帧确认窗取证图上均 **0/3 FP**！
  - **[Layer 2 — 居中加固 `btn_world_beast_attack_orange` 消除左橙 `取消` 误命中 (`common_anchors.lua`)]**：根治旧版宽区域 5 像素 `btn_world_beast_attack_orange`（`region={440,1250,1000,2720}`, 无 `strictRegion`/`capture`/`minScore`）在 2 按钮 `确认` 弹窗左橙 `取消` `(436,1598)` 处误命中驱动二周期 `btn_world_march_deploy_blue → btn_world_beast_attack_orange` 震荡（7 轮 46 次虚增派兵）及付费礼包横幅误命中；经 `anchor_extract` 居中锁定 `攻击` 钮（`region={630,1450,810,2680}`, `capture={1440,3200}`, `attach="center"`, `similarity=90`, `minScore=0.95`, `fallback=false`, `strictRegion=true`, `tapOffset={15,0}`, 联锚上方卡片浅蓝 `-206|-71|0xF0FAFF` 与橙钮边缘并避开可变体力数字）；Tier-2 全语料实证三端 **10/10 TP score=1.0**（贯通 20:9/16:9/720p 上/下浮卡与常规/悬赏野兽）且 **0/2,075 FP + 0/124 golden_corpus FP (0.00% FP)**！
  - **[Layer 3 — 2 按钮确认窗纵深护盾与左橙 `取消` 直退兜底 (`mod_intel.lua` + `mod_gather.lua` + `mod_city_ops.lua` + `mod_guide.lua` + `shared_march.lua`)]**：保持 100% P0 零消费 fail-closed 红线（严禁点击任何 2 按钮 `确认` 窗右蓝按钮！），在 `mod_intel.lua`（0 新增顶层局部变量）的 `hasActiveTaskUi` 与 `sAct` Step 3（及同胞 `mod_gather`/`mod_city_ops`/`mod_guide`/`shared_march` 全部 `btn_world_beast_attack_orange` 调用点）增补 `not modal_exit_game_cancel_orange` 护盾，并在 `handleStaminaOrQueueFullModal` 新增兜底：若 `st.lastDispatchType=="march"` 后 `<=4` 轮仍见 `modal_exit_game_cancel_orange`（如全局打断曾 settle/延迟），即刻直点左橙 `取消`（`dismiss_march_deploy_confirm_direct`）、回滚虚增派兵计数并持久化 `intel_march_confirm_blocked_until_ts` (`240→480→720→900s`) 优雅退城放行 `world_gather`；新增 `solo_autoloop_wave77_scenarios.json` 4 场景全覆盖三层修复与正向回归，全库 **`75/75` 套件 `498/498` 场景 100% 全绿**！
- **Wave 56.111（Ops Wave 76 — `mumu1:ISS-e3aaa6d8` `#152` `获取更多` 单签满条跨分辨率识别 + 粘性关窗锁与 `key:back` 升级 + 兵营轮盘训兵稳帧防误触）**：
  - **[Layer 1 — 跨布局抗误判 `get_more_bar_satisfied_green` (`common_anchors.lua`)]**：根治旧版 `region={1000,620,1300,890}` 三大缺陷（`y1=620` 彻底盲视单签满条 `y=543@16:9`/`272@720p`、`y2=890` + `x2=1300` 误命中 Row-1 绿 `使用` `(1271,790)`、左移误判 `clean_62dc49eabe.png` 93% 残条 `x=516`），经 `anchor_extract` 联合取样进度条右端绿尖（`0x1CC145`）+ 下深灰边框（`-33|26|0x5C7389`）+ 右侧 `🔄` 刷新图标（`100|6|0xFFFFFF`, `67|26|0x89A4D6`, `100|-26|0x7C91BA`, `50|-19|0xC5D5ED`），`region={1145,480,1255,865}`、`capture={1440,2560}`、`attach="center"`、`strictRegion=true`、`similarity=90`、`minScore=0.96`、`fallback=false`；Tier-2 全语料（`2,056` 张跨 16:9/720p/20:9 无损截图）实证 **12/12 TP score=1.0**（贯通单签与 2/3/4 签、抗 `您已获得...` 灰条）且 **0/2,044 FP (0.00% FP)**；同步为 `modal_get_more_close_x` 补齐显式 `capture={1440,3200}`。
  - **[Layer 2 — 粘性关窗锁、非重置访问状态与 `key:back` 升级 (`mod_city_ops.lua` + `mod_research.lua` + `mod_hospital.lua`)]**：新增共享 `M.resetGetMoreVisitState(tracker)` 仅在 `modal_get_more_header` 确认消失（含 `loop_quick_troops_train`/`loop_furnace_act`/`mod_research`/`mod_hospital` 无窗分支及跨轮连续性检查 `curRound - prevSeenRound > 1`）时清零计数与关窗状态，彻底根除旧版点击 `X` 前即清空 `getMoreUsesInVisit = 0` 导致的 47 箱无限续烧；引入 `performInitialClose`（`X` 闭窗 `afterMs=delay+550`，缺 `X` 时首次即回退 `key("back")`）与粘性关窗锁 `tracker.getMoreClosingReason`/`getMoreCloseAttempts`：一旦触发闭窗（`all_satisfied`/`visit_cap`/`empty`）且下轮 `modal_get_more_header` 仍在，严禁再进 `commitSpend`，依次升级 `key("back")`（Attempt 2）→ `key_back_retry`（Attempt 3）→ `get_more_close_stuck_abort`（Attempt 4，`close_stuck` 快退逃逸），并对 30 轮内连续 2 次 `visit_cap` 实施耗尽封顶（`capStreak >= 2`）。
  - **[Layer 3 — 兵营轮盘 `btn_building_radial_train` 1 拍稳帧防误触 `木材` 成本钮 (`mod_city_ops.lua`)]**：在 `loop_quick_troops_train` 引入 `st.radialTrainTappedSettle` + `st.radialTrainTries < 2`（`afterMs = delay + 950`，下帧滞留发 `heartbeat("barracks_radial_train_settle")` + `r.sleep(650)` 0 点击，0 新增局部变量），根治 16:9/720p 慢淡入期连点 `(987,1713)`/`(494,859)` 落到兵营同位 `木材` 成本行误弹满条 `获取更多`；新增 `solo_autoloop_wave76_scenarios.json` 5 场景全覆盖三分辨率与零消费护盾，全库 **`74/74` 套件 `494/494` 场景 100% 全绿**！
- **Wave 56.110（Ops Wave 75 — `mumu2` 联盟弹窗打断主城重入恢复 + `登录好礼` Day-3 跨相位无损金光 + 43/43 全模块独立离线 Solo 单测覆盖）**：
  - **[Deliverable 1 — 联盟弹窗打断后主城重入恢复 (`mod_alliance.lua`，根治 `mumu2_20261210_071707_4293` `1E` 空访)]**：`registerAllianceFlow` 新增 `st.allianceOpened`、`st.cityHudWaitTicks` 与 `st.reenterRetries`（全部挂入既有 `st` 表，0 新增 Lua 局部变量）；任意联盟主屏/子屏命中立即置位 `st.allianceOpened = true` 并清零 `st.cityHudWaitTicks`；若 `hud_btn_alliance` 点击后被里程碑现金礼包等全局打断（`modal_milestone_pack_close_x`）退回主城 HUD，当 `not st.allianceOpened` 且 `nav.isInCity(r, anchors)` 连续成立 `>=2` 拍（过滤 1 拍切页抖动）时有界回弹 `sEnter` 重试（`st.reenterRetries < 2`，发 `[GM_TRACE] alliance_reenter_after_interrupt { retries, waitTicks }`），跨回弹保留 `st.reenterRetries` 防死循环，耗尽 2 次重入后即刻发 `daily_alliance_status { status = "visited", reenterExhausted = true }` 退至 `sExit` 并在 `resetFlow()` 清零。
  - **[Deliverable 2 — `登录好礼` 跨动画相位无损金光 (`common_anchors.lua`，Ops Wave 74 QA 遗留)]**：经 `gm-tool anchor_extract` 联合 `issue_2871fb1520.png`（hit phase）与 `qa_glow_phase_miss_7e0efffa25.png`（miss phase）提取右外缘金光锚点升级 `btn_login_gift_free_glow_16x9`（`mainColor="0xFFEC92"`, `region={160,1140,420,2480}`, `capture={1440,2560}`, `attach="top_left"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, `tapOffset={-85,48}` 落点图标正中 `x=280`，距付费 `史诗` 列 `>480px`、距 `US$0.99` `>755px`）；Tier-2 全语料实证 **3/3 golden TP**（Day-3 双相位像素级同点 `(365,1612)` + Day-1 紫色 100 钻 `(365,1224)`，score=1.0）、**8/8 total TP**、**0/2,316 FP (0.00% FP)** 贯通 20:9/16:9/720p；同步更新 Wave 48 / Wave 74 合成帧。
  - **[Deliverable 3 — 看板 43/43 (100%) 独立离线 Solo 单测覆盖 (`drafts/whiteout-autoloop/solo_*_scenarios.json`)]**：零膨胀 `mod_autoloop.lua`（全部经 `autoloop_hub` + `SKILL_PARAMS` 隔离驱动），补齐最后 11 个无独立套件模块（`furnace`/`bag`/`arena`/`missions`/`checkin`/`vip`/`harvest_feast`/`red_packet`/`hospital`/`mail`/`nav`）及 `solo_autoloop_wave75_scenarios.json`（31 个零消费守护新场景），全库 **`73/73` 套件 `489/489` 场景 100% 全绿**！
- **Wave 56.109（Ops Wave 74 — `mumu1:ISS-df2a8fe1` `#147` `登录好礼` Day-5 `prompt_hero_continue_blue` 误命中停滞与开窗吞点/领奖校验全链路根治）**：
  - **[Layer 1 — 锚点精确收紧 (`common_anchors.lua`)]**：收紧 `prompt_hero_continue_blue`（`region={496,3080,944,3167}`, `capture={1440,3200}`, `attach="bottom"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`），16:9 映射底区 `[2440..2527]` 较 `登录好礼` 第 5 天误命中点 `(737,2414)` 低 `26px`（Tier-2 全语料实证 **0/1,917 FP**，0 `ANCHOR_OFFSET_BOUNDS` 提示），同时完整保留三端真实全屏英雄揭示命中（`phone (819,3129)`、`mumu1 (795,2489)`、`mumu2 (360,1242)`）；同步复核 `btn_login_gift_free_glow_16x9` **3/3 TP score=1.0, 0/1,914 FP**。
  - **[Layer 2 — 全局打断纵深护盾 (`common_nav.lua`)]**：与上方 `prompt_tap_to_exit` 对齐，为全屏揭示继续锚点 `prompt_hero_continue_purple`/`prompt_hero_continue_blue`/`prompt_troop_unlock_continue` 补齐 `not inSubscreen and not hasBottomNavHud and not hasTopBackArrow and not onBuildingSheet` 守卫（保留 `prompt_recruit_tap_exit`/`banner_recruit_reward` 原样兼容带 `<` 奖励箱页），0 新增局部变量。
  - **[Layer 3 — `登录好礼` 开窗稳帧与有界校验连领 (`mod_daily.lua`)]**：`registerCheckinFlow` 延长点击日历红点等待至 `delay+850`，首入 `登录好礼` 吸收 1 拍 `daily_checkin_panel_settle` (`450ms`) 防滚动/淡入动画吞点；左列安全免费金光（严控 `x<=420`，距 `US$0.99` 与 `史诗` 付费列 `>450px`）改为经 `tracker.tapMatch` 点击并校验下帧金光消散，支持吞点重试（同位 `<=2` 次）与跨天连领（总计 `<=4` 次），若顽固金光 2 击仍不消散则发 `daily_checkin_glow_persisted` 快退并入 `already_claimed` 退避杜绝停滞；新增 `solo_autoloop_wave74_scenarios.json` 6 场景，全库 **`61/61` 套件 `458/458` 场景 100% 全绿**！
- **Wave 56.107（Ops Wave 72 + Pillar 2C/2D VIP2 Addendum — 消除剩余切片尾截断 + `mumu2` 金色激活态 `V VIP2` 无损识别与免费每日 VIP 宝箱闭环 + `qq_daily_handoff→hero` 关抽屉稳帧 + 探险连败阶梯战力点阈值解锁 + Lv.5+ 持续满队列 60m 升频）**：
  - **[Pillar 1 — 消除剩余中段切片尾截断 (`mod_autoloop.lua` + `mod_daily.lua` + `mod_hero.lua` + `entry.lua`，解决 `mumu1:a778#c2`, `mumu2:051d#c1`, `mumu2:5334#c1`)]**：① 在既有 `w61` 表内新增 4 组零顶层局部变量的晚切片守卫：`maxSliceEventsSec=66`（`events_late_slice_deferred` 门控 Priority 2d + 待机唤醒）、`maxSliceVipSec=72`（`vip_late_slice_deferred` 门控 Priority 2b + 待机唤醒）、`maxSliceHeroSec=64`（`hero_late_slice_deferred` 门控 Priority 2c2 + `qq_daily_handoff→hero` 35s 短冷延迟 + 待机唤醒）、`maxSliceStandbyWakeSec=76`（`standby_wake_late_slice_suppressed` 抑制 `<14s` 剩余切片内的所有待机清冷却唤醒）；② 在 `mod_daily.registerEventsFlow`（`sClaim` 进 `stepClaim` 前）与 `mod_hero.registerFlow`（`sList` 新卡前与 `sDetail` 进 `hero_browse_next` 前）接入 `shouldYieldForSliceBudget`（`>=76s` 或余 `<=5` 轮），发 `events_slice_budget_yield`/`hero_slice_budget_yield` 优雅回城，0 产时清长冷却仅写 `45s` 短冷不中毒空访锁。
  - **[Pillar 2 + 2C/2D Addendum — `mumu2` 金色激活态 `V VIP2` 无损检测、免费每日宝箱闭环与已领/付费红点退避 (`common_anchors.lua` + `mod_daily.lua` + `mod_autoloop.lua`，解决 `mumu2_20261210_025000_23d9` 与总表 #14)]**：① 经 `anchor_extract` 提取 100% 数字与红点无关的金色 `V` 盾锚点 `hud_btn_vip_active_gold`（`capture={720,1280}`, `attach="top"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, `tapOffset={46,-9}`），Tier 2 全语料实证 **73/73 TP score=1.0**（贯通 `mumu2 720×1280` 35 帧 + `phone 1440×3200` 38 帧）、**0/2,014 + 0/122 golden_corpus = 0.00% FP**；② 审计加固灰态 `hud_btn_vip`（`region={896,108,960,296}`, `similarity=92`, `strictRegion=true`, `minScore=0.95`, `fallback=false`），彻底根除 `mumu2_20261210_005141_61b4` `y=135` 雪顶 FP 且保留 1,473/1,473 灰 VIP 0 异常点；③ 提取免费每日 VIP 宝箱（`VIP每日免费礼包`）无损绿钮 `btn_vip_daily_free_chest_green`（`capture={720,1280}`, `attach="bottom_right"`, `region={520,755,615,815}`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, `tapOffset={15,39}`，严格截顶 `y2=815` 距下方黄色 `US$9.99` `BtnBuy` `>=190px/@720p` 与 `>=380px/@1440p`，全语料 + `golden_corpus` **0% FP**）；④ `registerVipFlow` `sEnter` 串联 `hud_btn_vip → hud_btn_vip_active_gold → signal_hud_vip_red`，`sClaim` 依次领取 `btn_vip_daily_points_red` 与受 `isVipSpendHazardOpen` 守卫保护的 `btn_vip_daily_free_chest_green`（带 1 拍 `450ms` 奖幅稳帧），领后奖幅 `prompt_tap_to_exit`/`banner_chapter_reward` 严格经安全左下空边 `(120,3060,attach="bottom")`（`720p` 落点 `(60,1210)` 距 `20:57:46` `>=144px`、距 `US$9.99` `>=442px`）点退（发 `daily_vip_dismiss_reward_banner`）并统一输出规范 `daily_vip_done`；⑤ 任意免费 VIP 领取成功经 `onClaimed` 落盘 `14400s` (4h) `vip_daily_claimed_until_ts`（发 `vip_daily_claimed_cooldown`，门控 Priority 2b 与 `standby_wake` 并纳入 `qaAliases.vip`/`qaExtraLocks.vip`），已领付费红点空访通过 `EMPTY_BACKOFF_SCHEDULE.vip = {3600,7200,14400}` 阶梯退避。
  - **[Pillar 3 — `qq_daily_handoff → hero` 720p 关抽屉稳帧修复 (`mod_hero.lua` + `mod_autoloop.lua`，解决 `mumu2:59a4`/`fbf5`)]**：① `mod_hero` `sEnter` 检测到 `nav.isQuickQueueOpen` 先关抽屉（`hero_enter_close_quick_queue`, `<3`, 不递增 `enterMisses`），增补 `signal_hud_hero_red` 二级入口回退，且在主城 HUD 缺 `hud_btn_hero` 时先以 `450ms` 稳帧吸收 4 拍（见 `hud_btn_explore`）或 5 拍（左下遮罩未退）再判 `locked_or_absent`；② `qq_daily_handoff→hero` 关抽屉等待延至 `delay + 550`。
  - **[Pillar 4 — `mumu1` 探险战败冷却按连败战力点阶梯解锁与连败计数保留 (`mod_autoloop.lua` `w62`，解决 `mumu1:d1c9`)]**：① 按单切片英雄战力加权增量（`Star*3 + Gear*3 + Skill*2 + Level*1`）累加至 `rt.persist` 键 `explore_defeat_upgrade_pts`，需达到连败阶梯阈值（streak 1/2/3/4+ 分别需 `2/5/8/12` 点）才解锁活跃 `explore_defeat_until_ts`，未达标时发 `explore_defeat_upgrade_progress` 保留锁定；② `clearExploreDefeatCooldown("hero_upgraded")` 完整保留 `explore_defeat_streak`（仅真实 `victory` 清零），杜绝重挑再败后连败 `7→3→4 (3600s)` 坍塌，并于 `recordExploreDefeat`/`victory`/`qaExtraLocks.explore` 清理 `explore_defeat_upgrade_pts`。
  - **[Pillar 5 — 持续满队列 60m 升频与 `qq_daily_handoff→intel` 满队连击护盾 (`mod_autoloop.lua` + `mod_gather.lua`)]**：① `w62.INTEL_MARCH_QUEUE_FULL_SCHEDULE` 升至 `{900,1800,2700,3600}`、`mod_gather.recordQueueFullBackoff` 在 `base>=600` 升至 `{1.5,3.0,4.5,6.0}` 上限 `3600s`（保留首遇 `900s` 与 `base<600` 100% 不变）；② `qq_daily_handoff→intel` 当 `intel_march_queue_full_streak >= 1` 且 `not isReady("intel")` 时尊重剩余冷却（`gatedReason="march_queue_full"`）；新增 `solo_autoloop_wave72_scenarios.json` 16 场景全覆盖 5 大支柱与 Pillar 2C/2D VIP2 补丁，全库 **`59/59` 套件 `440/440` 场景六组合全绿**！
- **Wave 56.106（Ops Wave 71 — P0 主动零消费加固：竞技场 `挑战列表` 不变标题头与战败 `失败` 结算屏 + `common_nav` `btn_confirm_green`/`btn_confirm_blue` 多层护盾 + `mod_gather` 慢云雾恢复 + `qq_daily_sweep` 72s 晚切片守卫）**：
  - **[Pillar 1 — P0 主动零消费加固：竞技场 `挑战列表` & 战败 `失败` 屏 (`common_anchors.lua` + `common_nav.lua` + `mod_arena.lua` + `mod_autoloop.lua` + `mod_exploration.lua` + `mod_city_ops.lua` + `shared_formation.lua`，根治 `mumu2_20261210_003212_bd98` C1–C2)]**：① 经 `anchor_extract` 提取完全独立于底部可变 `每日挑战` 宝箱及对手行的 `挑战列表` 居中蓝底白字标题锚点 `modal_arena_list_title_header`（`capture={1440,3200}`, `attach="center"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`，Tier 2 全语料实证 **9/9 TP score=1.0** 贯通 `1440×3200` + `1440×2560`，**0 FP** 排斥全部其他蓝头弹窗）及玩家无关的竞技场战败 `arena_result_defeat_vs_badge`（`#003563` 深蓝战败底色 + 冰白 `VS` 徽章，`capture={720,1280}`, `attach="center"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`，Tier 2 全语料实证 **4/4 TP score=1.0** 贯通 `720×1280` + `1440×2560`，**0 FP** 严格排斥胜利/探险战败/主城 HUD）；② `common_nav.lua` 新增集中判定 `isArenaChallengeList`（标题头 / 宝箱头 / `modal_upgrade_close_x`+交叉剑三重冗余，严格排除主城/野外 HUD）与 `isArenaResultScreen`（统一识别胜利/战败并返回 `outcome="victory"|"defeat"`），双双纳入 `inSubscreen` 并硬禁通用 `btn_confirm_green` 于任何 `modal_upgrade_close_x` 弹窗或竞技场上下文（同步屏蔽 `btn_confirm_blue` 于竞技场上下文），全局结算打断统一安全点底部 `点击任意位置退出` `(720,3085,attach="bottom")` 远离橙色 `获得传说英雄` 现金促销条；③ 全量传播至 `mod_arena`/`mod_autoloop`/`mod_exploration`/`mod_city_ops`/`shared_formation`，`mod_arena` 胜/败均即刻退出 `arena_combat` 临界区并上报 `arena_battle_done(outcome="victory"|"defeat")`，`mod_autoloop` 于 `onArenaSubscreen` 后新增冷却 `挑战列表` fail-closed 护盾（立即由 `modal_upgrade_close_x` 发 `close_arena_challenge_list_guard` 或 `key:back` 闭窗，杜绝落入通用恢复误触 `btn_confirm_green`）。
  - **[Pillar 2 — `mod_gather` 慢野外云雾过渡修复 (`mod_gather.lua`，`mumu1_20261210_002701_4aa4`) & `qq_daily_sweep` 晚切片预算守卫 (`mod_autoloop.lua`，`mumu2_20261210_004359_2929`)]**：① `mod_gather` 将切野外 `maxEnterTicks` 由 `7` 提至 `12`（心跳 2/5/8/10 拍），未达野外超时标注 `world_transition_timeout`，并在 `sExit` 首次见 `hud_city_btn` 且 `dispatchedInVisit == 0` 时单次无缝回切 `sEnter`（发 `world_gather_transition_recovered`），根治慢云雾空访；② 于既有 `w61` 表内新增 `maxSliceQqDailySec = 72` 与 `checkQqDailyLateSlice(r, source)`（0 新增顶层局部变量，尊重 `slicePeriodicBudgetEnabled`，发 `qq_daily_late_slice_deferred`）门控 `priority_1b2`/`priority_2d2` 两个 `qq_daily_sweep` 派发点；新增 `solo_autoloop_wave71_scenarios.json` 11 场景跨分辨率零消费与效率回归，全库 **`58/58` 套件 `424/424` 场景六组合全绿**！
- **Wave 56.105（Ops Wave 70 — `丰盛的招待` 免费 +120 体力宴弹窗全链路闭环 + `events_regular_screen_header` 720p 主城 HUD 0 FP 加固 + `research` 36s 派发预算与扫树中段优雅让行）**：
  - **[Priority 1 — `丰盛的招待` 100% 免费每日体力宴闭环 (`common_anchors.lua` + `mod_autoloop.lua` + `mod_bank_embassy.lua`，解决 `mumu1:ISS-5cdab445`/`ISS-f42f914d` & `mumu2:ISS-95c34ae2`)]**：经 `anchor_extract` 从无损 `w70_mumu1_04_feast_subscreen.png` 提取大厨帕特里克静态上身肖像（白厨师帽+红帽带+金胡须，完全避开动态盖罩与 `领主体力+120` 飘条）`qq_daily_feast_modal_marker` 及居中免费绿 `领取` 钮 `btn_qq_daily_feast_claim_green`（`capture={1440,2560}`, `attach="center"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`），Tier 2 全语料实证双锚点均达 **7/7 TP score=1.0**（贯通 `phone 1440×3200` 4 帧 + `mumu1 1440×2560` 2 帧 + `mumu2 720×1280` 1 帧）与 **0/2,107 + 0/122 golden_corpus = 0.00% FP**；在 `sQqDailyAct` 置于 `btn_top_left_back_arrow`/`unhandled_themed_subscreen` 之前严格门控领取（发 `qq_daily_feast_claimed` + `qq_daily_todo_claimed(source="feast_stamina")`，无绿钮 1 拍稳帧后安全点左上幕布退窗上报 `feast_no_claimable`，领后吸收最多 2 拍 `qq_daily_feast_post_settle` 自动消散或安全退幕，回城红点犹在发 `qq_daily_reopen_after_feast` 重开快捷队列，并排除 `instant_city_claim` 与仓库守卫防止重复计数）；同步在 `mod_bank_embassy.lua` 增补 `isFeastModalOpen` 与尊重 `dryCommit` 的 `tapWhitelistedCommit` 领取/安全退幕。
  - **[Priority 2 — `events_regular_screen_header` 720p 主城 HUD 误命中根治 (`common_anchors.lua`)]**：针对 `mumu2_20261209_232726_7204` (`720×1280`) 主城 HUD `(93,94)` 误命中，为 `events_regular_screen_header` 补齐显式 `capture={1440,3200}`、`strictRegion=true`、`minScore=0.95`、`fallback=false` 与 `similarity=92`（完整保留原色值兼容所有离线用例），Tier 2 全语料实证 **32/32 + 9/9 golden_corpus = 41/41 TP score=1.0** 且 **0/2,082 + 0/113 golden_corpus = 0.00% FP**（彻底清除全部 720p 误命中）。
  - **[Priority 3 — 消除 `research` 扫树中段切片截断 (`mod_autoloop.lua` + `mod_research.lua`，解决 `mumu2_20261209_233821_53c7`)]**：将 `w61.maxSliceResearchSec` 默认由 `45s` 收紧至 `36s`（保留 `opts.maxSliceResearchSec` 覆写），并向 `modResearch.registerFlow` 透传 `shouldYieldForSliceBudget`（`elapsed >= 68s` 或 `sliceMaxRounds >= 35 and remainRounds <= 6`）与 `onSliceBudgetYield`；`mod_research.lua` 在 `loop_research_tree` 切下一标签或对已发现锁点/已滑页签继续滑屏前检测到预算将尽，即发 `research_slice_budget_yield` 并切入 `sExit` 干净回城，上报 `visitEffectiveness.js` 忙中性退因 `prereq_locked_slice_budget`/`slice_budget_busy` 且仅写 `45s` 无毒短冷却（跳过 `research_empty_visit_backoff`），下切片即刻鲜扫剩余页签；新增 `solo_autoloop_wave70_scenarios.json` 9 场景回归，全库 **`57/57` 套件 `413/413` 场景六组合全绿**！
- **Wave 56.104（Ops Wave 69 — 50-Run 巡检效率与截断治理：策略禁加速忙锁阶梯对齐实测耗时 + 跨模块统一 `march_queue_full` 连击与 `intel_all_claimed` 同步 + `research`/`world_gather`/`qq_daily` 晚切片守卫与前置锁页签提前停滑 + `explore_defeat_cooldown_restored` Wave 98 遥测对齐）**：
  - **[Pillar 1 — 提升巡检效率：精准调高策略禁加速忙锁阶梯 (`mod_autoloop.lua`)]**：100% 原样保留加速允许阶梯（`CONSTRUCTION_BUSY_SCHEDULE = {360,540,720}`、`RESEARCH_BUSY_SCHEDULE = {300,480,600}`、`TROOPS_BUSY_SCHEDULE = {300,480,600}`），仅在 `w62` 调高策略禁加速忙锁阶梯以贴合实测中后期批次耗时（`mumu2` 26m / `mumu1` 34–40m 训兵与 40–180m 科技/城建）：`TROOPS_BUSY_SCHEDULE_DENIED = {1500,1800,2400,3000,3600}`（25m→60m）、`RESEARCH_BUSY_SCHEDULE_DENIED = {1200,1800,2400,3000,3600}`（20m→60m）、`CONSTRUCTION_BUSY_SCHEDULE_DENIED = {1200,1800,2400,3000,3600}`（20m→60m）；`w62.refreshDeniedSiblingBusyLock` 自动复用新阶梯，且任意同胞打开快捷队列见到空闲/可收绿勾仍通过 `inspectOpenQuickQueueHandoff` 即刻唤醒。
  - **[Pillar 2 — 统一 `march_queue_full` 跨模块连击、Lv.5+ 满队退避升级与 `intel_all_claimed` 同步 (`mod_gather.lua` + `mod_autoloop.lua` + `mod_guide.lua`)]**：① `mod_gather.recordQueueFullBackoff` 与 `sIntelEnter.onQueueFull` 均以 `math.max(gather_queue_full_streak, intel_march_queue_full_streak) + 1` 递增并双向写回双键，杜绝 `intel`↔`gather` 交替满队互置连击回 1；② `INTEL_MARCH_QUEUE_FULL_SCHEDULE` 升级至 `{900,1200,1500,1800,2400}`，`mod_gather` 在 `base >= 600`（Lv.5+ 长采集策略）升级至 `{1.5,2.0,2.5,3.0,4.0}` 上限 `2400s`（`base < 600` 保持 `{1.0..3.0}` 不变），任一真实领/派或世界 HUD `used < max`（`mod_gather`/`mod_autoloop`/`mod_guide`）及 `qaExtraLocks` 同步清零双键；③ `intel_all_claimed` 增补 `markCooldown("intel", 3600, 7200)` 对齐 `al_cd_intel` 与 `intel_empty_until_ts`（附 `alCdSec`/`alCdSynced` 遥测）。
  - **[Pillar 3 — 消除 `research` 与 `world_gather` 切片尾截断 (`mod_autoloop.lua` + `mod_research.lua` + `entry.lua`)]**：① 在现有 `w61` 表内新增零顶层局部变量的 `w61.checkResearchLateSlice`（默认 `maxSliceResearchSec=45` / `minSliceResearchRemainRounds=18`，发 `research_late_slice_deferred`）与 `w61.checkGatherLateSlice`（默认 `maxSliceGatherSec=58` / `minSliceGatherRemainRounds=15`，发 `gather_late_slice_deferred`），门控主派发与 `autoloop_standby_wake` 短路评估，并在 `qq_daily_sweep` Tab 3 `灯塔情报` 交接接入 `checkIntelLateSlice(r, "qq_daily_handoff")`（0 领奖仅冷 `35s` 不烧 `900s`/`1800s` 冷却），同步在 `entry.lua`/`自循环.lua` 透传 6 项可选 `SKILL_PARAMS`；② `mod_research.lua` 追踪每页签连续零亮候选滑屏 `emptyScrollStreak` 与 `hadCandidateOnScroll`，在已确认前置锁定（`locked >= 1`、`started == 0`、`scrollIdx >= 2`、`emptyScrollStreak >= 2`）时发 `research_scroll_early_stop` 提前停滑并即刻落盘页签锁（当 `locked == 0` 时 100% 保留全部 4 次滑屏确保不漏深层 Tier III/IV 节点）。
  - **[Pillar 4 — `explore_defeat_cooldown_restored` 遥测对齐 Wave 98 `ESC-174` (`mod_autoloop.lua`)]**：在 `w61.restoredDefeatGuideSynced` 记录启动恢复是否联动 `guide`，在 `explore_defeat_cooldown_restored` 显式输出 `guideSynced`、`guideCooldownSec` 与条件 `guideCooldownRounds`（联动时 `>=120`、非联动时 `0`）；新增 `solo_autoloop_wave69_scenarios.json` 16 场景（覆盖三分辨率 `1440×2560`/`720×1280`/`1440×3200` 与全 4 支柱），全库 **`56/56` 套件 `404/404` 场景六组合全绿**！
- **Wave 56.103（Ops Wave 68 — `mumu1_20261209_210901_b5fd` 已解锁账号防误锁 `wilderness_locked` 10m + `qq_daily_sweep` 仓库平移稳帧、无损 `warehouse_supply_chest_bubble`、720p 庆祝弹窗内联关闭与即时领奖重开 + `mumu2` `b5b7` `guide_quest_needs_explore_until_ts` 持久化全长同步 + 联盟门控/空箱 `{1800,3600,5400}` 阶梯退避与补货后兵营稳帧 `<4`）**：
  - **[Fix 1 — `mumu1_20261209_210901_b5fd` 消除已解锁账号误触发 10 分钟 `wilderness_locked` 锁定 (`common_nav.lua` + `shared_march.lua` + `mod_intel.lua` + `mod_gather.lua` + `mod_favorites.lua` + `mod_autoloop.lua`)]**：① 新增 `nav.confirmWildernessUnlocked(r, tracker)`，凡在本切片观测到世界地图（`hud_city_btn`）、情报界面、世界搜索、出征编队或收藏夹界面，即置瞬态零全局 `tracker.wildernessUnlockedConfirmed = true` 并清 `tracker.wildernessLocked` 与陈旧 `wilderness_locked_until_ts`；② `common_nav.tryBackOrClose` 的 `modal_wilderness_explore_close_x` 分支仍安全关闭大熔炉温度等弹窗，但一旦 `tracker.wildernessUnlockedConfirmed == true` 绝不触发 `wilderness_locked_cooldown` (600s) 或置位 `wildernessLocked`/`wildernessModalJustClosed`；③ `mod_intel`/`mod_gather`/`mod_favorites` 追踪单访 `st.reachedWorld`，在 `sEnter`/`sExit` 门控 `inWorldEntry` 并在 `commitIntelDoneOnce`/`finishFlow` 严防已解锁或有产出访问输出 `"wilderness_locked"`（完整保留 Pre-Lv.6 未解锁新号的真实锁定）；④ `mod_intel` `sExit` 将 `cityReturnSettleTicks` 上限由 `< 3` 提至 `< 5`（`5 × 450ms`，完整吸收 4 拍长云雾），并将 `dismiss_intel_modal_backdrop` 点击由 `(720, 200)`（直压 `hud_temp_badge`！）迁至安全非 HUD 左上雪地 `(200, 360, attach="top")`。
  - **[Fix 2 — `mumu1` `53fb`/`ff27`/`e15e` & `mumu2` `bed6` `qq_daily_sweep` 仓库平移稳帧、悬浮宝箱直点、720p 庆祝弹窗内联关闭与即时领奖重开 (`common_anchors.lua` + `mod_autoloop.lua`)]**：① 从无损帧提取 `warehouse_supply_chest_bubble`（`capture={1440,2560}`, `attach="center"`, `strictRegion=true`, `tapOffset={-12,5}`，覆盖木箱中下体+铁箍+气泡白角以避开选中态 `仓库` 文字遮挡；Tier 2 全语料实证 **`25/25 TP score=1.0`** 贯通 `1440×2560`/`720×1280` 霜冻帧，**`0/2,015` + `0/122 golden_corpus` = `0.00% FP`**）；② `sQqDailyAct` 在 `taps > qqDaily.claims` 且于主城 HUD 时，立即点击 `tutorial_hand_dl`（`source="tutorial_hand"`）或 `warehouse_supply_chest_bubble`（`source="chest_bubble"`），未见时先稳等 1 拍 `heartbeat("qq_daily_city_todo_settle")` (`550ms`, `cityTodoSettleTicks < 1`) 再落入 `instant_city_claim`；③ 镜像 `activityClaimed`，在 `warehouseHandTapped == true` 且离主城/无 HUD 标志且 720p 漏识 `warehouse_supply_reward_girl` 时，有界 `< 2` 次内联点退 `(720, 450, attach="top")`（`qq_daily_warehouse_reward_dismissed`, `source="unrecognized_overlay"`），严防误走 `qq_daily_dismiss_themed_subscreen` 中断重开；④ 确认 `instant_city_claim` 后若 `reopenAfterTodo < 3`、`not instantReopenDone` 且 `nav.hasQuickQueueRedDot` 为真，单次安全重开（`qq_daily_reopen_after_instant`）扫清并发剩余免费行。
  - **[Fix 3 — `mumu2_20261209_212701_b5b7` 根治 `guide_yield:explore_defeat_cooldown` 重复忙弹跳 (`mod_autoloop.lua` + `mod_guide.lua`)]**：① 镜像 `w62.isGuideQuestNeedsBuilder()`，新增 4h 持久化键 `guide_quest_needs_explore_until_ts`（`w62.GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC = 14400`，在 `guide` 让行 `explore_defeat_cooldown`/`explore_defeat_yield` 时写入，于探险胜利/`clearExploreDefeatCooldown("victory")`/非探险主线让行/`guide_chapter_claimed`/QA 清冷却时清零）；② 在启动恢复与 `recordExploreDefeat()` 中，凡 `isGuideExploreBlocked() or w62.isGuideQuestNeedsExplore()`（且无 `hasVisibleClaimableQuestReward`）即同步将 `guide_explore_blocked_until_ts` 与 `guide` 冷却延伸至全长 `remSec`（`3600s–14400s`，移除人为 `1800s` 截断）；③ 在 `autoloop_hub` `curIntelYield`（及 `curFurnaceYield`）产出钩子补齐 `not isGuideExploreBlocked()` 与 `not isGuideConstructionBusyLocked()` 守卫，不再误清活跃主线探险/施工锁。
  - **[Fix 4 — `mumu1` `53fb`/`e15e` 联盟门控/空箱阶梯退避 (`mod_autoloop.lua` + `mod_alliance.lua`) + `mumu2` `b5b7` 补货后兵营稳帧 (`mod_city_ops.lua`)]**：① 新增持久化 `alliance_gated_standby_streak` 与 `alliance_chest_empty_streak`（`{ 1800, 3600, 5400 }`），将升频冷却同步透传至 `alliance_pipeline` 与 `alliance.chest`，并在任意有效联盟领箱/捐献/互助/仓库/购店产出或 `curAllianceYield` 增长时立即清零双连击；② `mod_city_ops` `quick_troops` 将补货后兵营 `maxNoBtnSettle` 由 `3` 提至 `4`（+1 拍 `400ms` 淡出稳帧）；新增 `solo_autoloop_wave68_scenarios.json` 9 场景（覆盖 `1440×2560`/`720×1280` 与 Wave 91 `ESC-154` 遥测断言），全库 **`55/55` 套件 `388/388` 场景六组合全绿**！
- **Wave 56.102（Ops Wave 67 — `mumu1:ISS-fc52ca88` + `mumu2_201310_28dc` `活跃激励` 金箱 `attach="bottom"` 三端修复 & `qq_daily_sweep` 多行重开 `<3` + 庆祝弹窗内联关闭 + `mumu2` `193755_2821` `sExploreEnter → sExpEnter` 拼写根治与 VIP1 7h 满箱绕过 8h 冷却）**：
  - **[Fix 1 — `mumu1:ISS-fc52ca88` & `mumu2_201310_28dc` `qq_daily_sweep` `活跃激励` 三端金箱锚定、多行重开与庆祝弹窗内联关闭 (`common_anchors.lua` + `mod_autoloop.lua`)]**：① Unity 布局中金色 `个人活跃激励宝箱` 卡片底锚于两条蓝色 `积分获取途径` 之上，将 `btn_alliance_activity_personal_chest_gold` 的 `attach` 由 `"center"` 修正为 `"bottom"`，消除 `1440×2560` 下偏 320px / `720×1280` 下偏 160px 导致的双模拟器 100% 漏点与 `activity_no_claimable` 3600s 饿死；两阶段全语料 `anchor_batch_verify` 实证 **`3/3 TP (score=1.0)` 贯通 `1440×3200`/`1440×2560`/`720×1280`**，**`0/2,012`（`monitor/`+`explore/`）+ `0/120`（`golden_corpus/`）= `0.00% FP`**；② 将 `qqDaily.reopenAfterTodo` 上限由 `< 1` 提至 `< 3`（同步覆盖 `qq_daily_reopen_after_warehouse` 与 `qq_daily_reopen_after_activity`，并在抽屉打开确认处重置 `qqDaily.openTries = 0` 使重开滑入稳帧生效），并发就绪的 `每日活跃激励` + `仓库补给` + `丰盛的招待` + `灯塔情报` 一趟清扫无饿死；③ 新增有界内联领奖庆祝弹窗关闭（`qqDaily.activityClaimed == true` 且离主城/离抽屉/无 `alliance_activity_screen_marker` 且 `activityDismissTicks < 2` 时，安全点击顶中 `(720, 450, attach="top", label="qq_daily_activity_reward_dismiss")`，发 `qq_daily_activity_reward_dismissed`，并在 `resetQqDaily`/领箱/重开时清零），并统一在所有 `qq_daily_sweep_done` 路径补齐 `emptyStreak` 遥测字段。
  - **[Fix 2 — `mumu2` `193755_2821` `qq_daily_handoff -> explore` `sExploreEnter` 拼写根治与 VIP1 7h 满箱一次性绕过 (`mod_autoloop.lua` + `mod_exploration.lua`)]**：① 根治 `sQqDailyAct` 2803 行未声明全局拼写错误 `return sExploreEnter` → `return sExpEnter`（原返回 `nil` 导致滞留 `loop_qq_daily_act` 并误发 `drawer_open_standby` 丢弃已达上限探险箱）；② 交接前立即删除过期 `explore_chest_empty_until_ts` 并置瞬态零全局标记 `tracker.qqExploreChestCapped = true`；③ 在 `mod_exploration.lua` `sHub` 挂机箱冷却检查处，当 `tracker and tracker.qqExploreChestCapped` 为真时一次性绕过 `isExploreChestReady(r)`（发 `explore_chest_qq_capped_override`，使 VIP1 7h 满箱不被默认 `idleChestMinHours=8h` 跳过），并于 `recordExploreChestClaimed`、`explore_chest_empty`、关窗及 `resetFlow` 及时清零；新增 `solo_autoloop_wave67_scenarios.json` 6 场景（覆盖 `1440×2560`/`720×1280`/`1440×3200` 与 Wave 91 `ESC-154` 遥测断言），全库 **`54/54` 套件 `379/379` 场景六组合全绿**！
- **Wave 56.101（Ops Wave 66 — `academy_research`/`mail` 子屏进出加固 + `mumu2:ISS-f480eae4` 情报确认阻塞升频与零倒置同切片采集解锁 + `mumu1` 情报满队列 5 阶 `1800s` 冷却同步与回城云雾稳帧）**：
  - **[Fix 1 — `academy_research` 进树弹窗/过场守卫 & `mail` 详情子屏回退领取 (`mod_research.lua` + `mod_daily.lua`)]**：① 针对 `mumu1_20261209_190431_2f7c` (r4–r10)，`loop_research_enter` 在 `st.jumpedToBuilding == true` 后新增三道守卫：(a) 若离城已可见科技详情窗（`btn_research_start_blue`/`_720p`/`btn_research_prereq_goto_blue`/`research_modal_maxed_badge`）直接发 `research_enter_node_modal_handoff` 切入 `sTree`；(b) 若离城被通用关窗 `X`（`modal_upgrade_close_x`/`modal_wilderness_explore_close_x`）遮挡 `research_screen_marker`，有界 `<2` 次调 `nav.tryBackOrClose`（发 `research_enter_dismiss_modal`）且不推进 `st.phase`，次帧即检出科技树进入 `sTree`；(c) 仅在主城 HUD 才允许点击 `research_claim_bubble`/`research_radial_retry`，点轮盘后离城先稳等最多 2 拍 `heartbeat("research_open_settle")`，根治 `exited_to_city (tried=0)`；② 针对 `mumu1_20261209_183906_b431` (r2–r14)，`loop_mail_claim` 识别误入单封邮件详情子屏（`inMailSubscreen and not onMail`）后有界 `<2` 次调 `nav.tapBackArrowOrKey` 退回列表（发 `daily_mail_detail_back` 并清零 `waitTicks`），直接回到收件箱一键领取避免空退。
  - **[Fix 2 — `mumu2:ISS-f480eae4` (`LOW_DISPATCH_COVERAGE::gather`) & `intel` `march_deploy_confirm_blocked` 阶梯升频与零倒置同切片采集解锁 (`mod_intel.lua` + `mod_autoloop.lua`)]**：① 持久化 `intel_march_confirm_blocked_streak` 至 `rt.persist`（0 `_G` 全局），按 `{ 240, 480, 720, 900 }` 阶梯退避（干净完结无确认阻塞及 `qaExtraLocks.intel` 即清零），全程同步 `intel_march_confirm_blocked_until_ts`、`intel_march_deploy_confirm_blocked`、`intel_march_deploy_confirm_cooldown` 与 `intel` 冷却；② 新增切片内零全局标记 `tracker.intelRanThisSlice`：仅当本切片 `intel` 已先行派发并遇兵力不足确认弹窗退回（`isIntelMarchConfirmBlocked()`）时，`shouldDeferGatherForStaminaTasks` 放行同切片 `world_gather` 派发（发 `gather_unlocked_after_intel_confirm_blocked { lane, streak, cooldownSec }`，严格保证 `firstIntelIndex < firstGatherDispatchIndex` 零 `WILDERNESS_ORDER_INVERSION`），后续新切片在锁期内保持延迟保序。
  - **[Fix 3 — `mumu1` `intel` `march_queue_full` 升阶冷却同步 / 5 阶 `1800s` & 回城 3 拍云雾稳帧 (`mod_intel.lua` + `mod_autoloop.lua`)]**：① 将 `INTEL_MARCH_QUEUE_FULL_SCHEDULE` 扩展为 5 阶 `{ 600, 900, 1200, 1500, 1800 }` 并令 `onQueueFull` 返回 `(cdSec, streak)`，在 `mod_intel.lua` 发 `intel_march_queue_full_exit` 前即刻同步更新 `fullSec` 与 `st.queueFullCooldownSec`，彻底消除 `mumu1` `e256`/`d1cc` 陈旧 `600s` 遥测；② `loop_intel_exit` 在点击 `hud_city_btn` 后立即置 `st.awaitingCityReturn = true` 并稳等最多 3 拍 `heartbeat("intel_city_return_settle")` (`500ms`/拍) 再允许 `dismiss_intel_modal_backdrop` / `key("back")`，杜绝云雾过场误发返回键弹出退出游戏确认窗；新增 `solo_autoloop_wave66_scenarios.json` 12 场景（含 Wave 91 `ESC-154` 遥测断言），全库 **`53/53` 套件 `373/373` 场景六组合全绿**！
- **Wave 56.100（Ops Wave 65 + P0 `mumu2` `2c24` 轮盘零耗钻三层防护 / 主线居中建筑清过场+忙轮盘退让+章节先领后交 + 熔炉前置训兵忙锁升频与待机/QQ交接门控 + 情报满队阶梯退避与采集 5 阶 `1800s` 上限 + 锚点卫生加固）**：
  - **[P0 CRITICAL — `mumu2` `2c24` / `p0_hazard_fp_1f16a02090.png` 建筑轮盘 `立即完成 (💎)` vs `升级` 三层互斥硬防护 & `phone:ISS-4fc5e394` (`#142`) 无网络闪屏重连 (`common_anchors.lua` + `mod_city_ops.lua` + `common_nav.lua`)]**：① Layer 1 重采 `btn_building_radial_upgrade`（`mumu1_radial.png` + `qa_verify_a05628fe5f.png` 纯上箭头 T 字区 + `strictRegion = true` + `{640,1710,920,1920}`，`9/9 TP, 0 FP` 严排 `详情`/`里程碑`/`联盟宝箱`/`立即完成`）；② Layer 2 在 `tryCityUpgradeStep`、`isRadialTrainingBlocked`、`tryTapGuideHandOrRadialUpgrade` 全链路强制先检 `btn_building_radial_instant_diamond`/`_lightning`（移除错误的 `not inCityHud` 门控），任意 `立即完成`/`加速` 可见时绝不信任/点击 `btn_building_radial_upgrade`；③ Layer 3 去背景重采 `btn_building_radial_instant_lightning`（`{560,2000,720,2220}`，`19/19 TP, 0 FP` 贯通 720p 雪地/16:9/20:9）；④ 针对 `phone:ISS-4fc5e394` (`#142`) 新增卡内无 KM 浮标遮挡与背景免疫的 `modal_network_offline_splash_reconnect`（`x=635..805` 跨 `无网络` 标题+卡片体+双蓝钮中缝，`tapOffset={315,350}` 直击右侧 `[重新连接]` `(1034,1915)`），在 `common_nav.lua` `game_loading_splash_logo` 之前优先触发首拍恢复。
  - **[Target 1 — `mumu2` `ff8f` R14–R45 `guide` `no_action_yield` 根治与 `chapter_tasks` 先领后交 (`mod_guide.lua` + `mod_city_ops.lua`)]**：① `guide_centered_building_tap` 立即清零 `tracker._guideAwaitingTransition` 与 `_guideCloudSettleTicks`，消除居中点击城内建筑后误触发 6 轮 / 11s `guide_cloud_transition_settle`；② `mod_city_ops.tryCityUpgradeStep` 在无 `<` 时先检 `btn_building_radial_instant_diamond` / `btn_building_radial_instant_lightning`，发 `city_ops_radial_training_blocked` 并点击安全雪地 `(640, 520, attach="top")` 零触钻关闭轮盘，按兵营/施工置 `radial_training_busy` 或 `radial_speedup_busy` 供 `follow_guide` 即刻让行 `troop_training_busy`/`construction_background_yield`（同步在 `furnace_climb` 规范收口 `prereq_training_busy`）；③ `follow_guide` 补齐 3 签任务弹窗联证（`missions_tab_chapter_active` / `missions_tab_daily_active`），`chapter_tasks` 在非日常签时先领取可见章节绿钮（`btn_claim_all_green`/`btn_claim_green`/`btn_mission_claim_green`，发 `guide_chapter_claimed` 计 `S`）后再交接 `missions_modal_handoff` 绝不抢领日常签。
  - **[Target 2 — `furnace` `prereq_training_busy` 持久化升频 + `standby_wake`/QQ 交接门控 (`mod_autoloop.lua`)]**：新增 `rt.persist` 键 `furnace_prereq_training_busy_until_ts` 与 `furnace_prereq_training_busy_streak`（`w62.isFurnacePrereqTrainingBusyLocked`）；当 `speedup.train`/`speedup.build` 策略禁消时按 `w62.FURNACE_PREREQ_TRAINING_BUSY_SCHEDULE_DENIED = { 300, 600, 900, 1200 }` 升频（允许加速时保持 `180s`），随 `clearFurnacePrereqTroopsHold`（开工/干净退出）及 `qaExtraLocks.furnace` 清零；同步门控 `autoloop_standby_wake`、`autoloop_hub` 与 `inspectOpenQuickQueueHandoff`（`b1IdleNow` 保留 `furnace` 冷却，Step 3 跳过 `research→furnace` 交接并发 `qq_handoff_furnace_prereq_training_skipped`）。
  - **[Target 3 — `intel` `march_queue_full` 连续升频 & `world_gather` 5 阶 `1800s` 上限 (`mod_autoloop.lua` + `mod_gather.lua`)]**：① `intel` `onQueueFull` 引入持久化 `intel_march_queue_full_streak`（`{ 600, 900, 1200, 1500 }`，遥测携带 `streak`，任意 `onFinish` 有效领奖/派兵与 `qaExtraLocks.intel` 即刻清零）；② `mod_gather.recordQueueFullBackoff` 扩展至 `{ 1.0, 1.5, 2.0, 2.5, 3.0 }`（streak 4 保持 `1500s`，streak >=5 达 `1800s` 30m 上限，成功派兵即清零）。
  - **[Target 4 — 锚点卫生加固 (`common_anchors.lua` + `common_nav.lua`) & 全量离线回归]**：① 经 `anchor_extract` 从 `trials_achievement_popup/feature_bdd4b8cb58.png` 重采抗伤害数字变化的 `trials_achievement_popup_marker`（跨蓝标题栏 + 暖黄 `"个人历史最高单次伤害："` 横幅），两阶段全库 `anchor_batch_verify` 实证 **`2/2 TP (score=1.0)`、`0/1,926 FP`**，同步在 `common_nav.lua` 将 `onTrialsPopup` 隔离于主城/野外 HUD 与 `alliance_territory_screen_marker` 之外；② 在 `common_nav.lua` 为 `hero_starup_screen_header` 补齐 `hasTopBackArrow and not onCityOrWorldHudNow` 守卫对齐 `mod_autoloop.lua`（本地无英雄升星正向帧，严守红线未动其色值）；新增 `solo_autoloop_wave65_scenarios.json` 14 场景（含 2 组 `2c24` P0 互斥 + `phone:ISS-4fc5e394` `#142` 无网络闪屏重连实证）跨 720p/16:9/20:9 全库 **`52/52` 套件 `361/361` 场景六组合全绿**！
- **Wave 56.99（Ops Wave 64 / 情报暴风雪重试 + 三队列忙锁连击防清零与禁加速升频/临期续期 + `mumu2` 联盟领地仓库 720p 适配与超时 12h 退避 + `qq_daily_sweep` 内联退屏与指数退避 + 采集 `2.5x/1500s` 与战败空英雄守卫）**：
  - **[Fix 1 — `mumu2` `ea8a` 灯塔情报暴风雪 `hud_world_btn` 瞬隐重试与非空 `world_switch_busy` (`mod_intel.lua` + `mod_autoloop.lua`)]**：补齐与 `mod_gather.lua` 同构的 `st.worldBtnMissTicks`（主城命中 `nav.isInCity` 但 `hud_world_btn` 瞬隐时重试最多 2 拍 `intel_world_btn_retry` / `450ms`）；若重试仍失败且 `st.worldSwitches == 0`，置 `st.exitReason = "world_switch_busy"`（`commitIntelDoneOnce` 按非空处理 `wasEmpty = false`，绝不误触发 `1500s` `intel_empty_visit_backoff`），并在 `onFinish` 落盘短冷却 `60s`（发 `intel_world_switch_busy_cooldown`）。
  - **[Fix 2 — 三队列忙锁连击双重置清零根治 + 策略禁加速升频 + Tab-1 临期忙锁续期 (`mod_autoloop.lua`)]**：① `autoloop_hub` 中 `curCityUpgrades`/`curResearchYield`/`curTroopsYield` 仅在对应 `is*BusyLocked()` 未生效时调用 `resetBusyStreak`，彻底修复 `upgrade_started_speedup_denied`/`research_started`/`troops` 刚置 `streak=1` 次帧即被清回 `0` 的缺陷（新增 `*_busy_streak_preserved` 遥测）；② 仅抬升策略禁加速阶梯（`CONSTRUCTION/RESEARCH: 600→900→1200→1800→2400s`、`TROOPS: 600→900→1200→1500→1800s`，允许加速阶梯 100% 原样保留）；③ 在 `inspectOpenQuickQueueHandoff` 新增 `w62.refreshDeniedSiblingBusyLock`，当 Tab-1 已开且策略禁加速的兄弟队列显式忙碌而余锁 `<300s` 时，将其续期至当前禁消下限（`>=600s`）且不虚增连击（发 `qq_sync_sibling_busy_refresh`）。
  - **[Fix 3 — `mumu2` `alliance:warehouse` 无限重入与 `ISS-ce9996de` (`#141`) 720p 弹窗死锁根治 (`mod_alliance.lua` + `common_anchors.lua` + `mod_autoloop.lua`)]**：① 在 `mod_alliance.lua` `sAction` 等待分支新增 `st.territoryOpened and not st.warehouseDone and st.waitTicks >= 6` 强制落盘 `12h` `alliance_warehouse_ts` + `cond_cd:alliance.territory_warehouse`，发 `alliance_warehouse_timeout_backoff` 并关闭 `alliance:warehouse` 子流（`reason = "territory_wait_timeout"`）；② 放宽 `alliance_territory_screen_marker`（`y1: 944→760`，收紧 `y2: 1426→1250` 同步消除 720p 主城误报）与 `btn_alliance_territory_warehouse`（`y1: 634→470`），全库两阶段 `anchor_batch_verify` 实证 **`8/8 TP`（2 `phone` + 6 `mumu2`, `score=1.0`）、`0/1,910 FP`**；③ 新增跨分辨率防死锁 `M.dismissWarehouseModal`（依次尝试 `modal_get_more_close_x` → `mobilization_milestone_modal_close_x` → `modal_upgrade_close_x` → `nav.tryBackOrClose` → `r.key("back")`，720p `(661,171)` 与 20:9 `(1323,731)` 均 `score=1.0`，严禁忽略失败返回值空转），贯通 `stepTerritoryWarehouse`、`sAction`（限次 `warehouseCloseTries`）、`sExit`、单测退出与 `autoloop_hub` 冷却态关窗兜底。
  - **[Fix 4 — `qq_daily_sweep` 5 分钟空转与主题子屏内联关闭 (`mod_autoloop.lua`)]**：将 `sQqDailyAct` 中 `0` 领奖固定 `300s` 冷却替换为 `rt.persist` 指数退避 `qq_daily_empty_streak`（`{ 900, 1800, 3600 }`，领奖或交接即清零并纳入 `qaExtraLocks.qq_daily`）；点绿勾误入无标准 `<` 主题子屏且无主城/野外 HUD 标志时，按屏幕纵横比内联点击左上返回 `(92, isTall20x9 and 205 or 80)`（`qq_daily_dismiss_themed_subscreen`）并规范收口 `reason = "unhandled_themed_subscreen"`。
  - **[Fix 5 — `world_gather` 满队 `2.5x/1500s` 上限 + `postDefeatHeroCheck` 空英雄守卫 (`mod_gather.lua` + `mod_autoloop.lua`)]**：`recordQueueFullBackoff` 连续满队列乘数升级为 `{ 1.0, 1.5, 2.0, 2.5 }` 上限 `1500s`（25m，成功派兵即清零）；`armPostDefeatHeroCheck` 与 Priority 2c2 仅在 `isReady("hero_recruit")` 时允许 `postDefeatHeroCheck` 绕过 `signal_hud_hero_red`，否则直接落盘 `post_defeat_hero_checked_ts` 跳过空英雄巡检；新增 `solo_autoloop_wave64_scenarios.json` 13 场景（含 `ISS-ce9996de` `#141` 720p 高弹窗 `X` 与 `key:back` 兜底实证），全库 **`51/51` 套件 `347/347` 场景六组合全绿**！
- **Wave 56.98（Ops Wave 63 / `mumu2:ISS-0bfb3b36` `#140` 出征二次确认弹窗二周期循环全链路根治 + `standby_wake` 晚切片防误发）**：
  - **[主阻塞 `mumu2:ISS-0bfb3b36` (`#140`) — 全局确认窗触发源归因 (`common_nav.lua`)]**：`installGlobalInterrupts` 在安全点击左橙 `取消`（`modal_exit_game_cancel_orange`，P0 零消费硬红线严禁碰右蓝钮）时将 `triggerAnchor = tracker.lastName` 记入 `recovery` 遥测；当 `triggerAnchor` 为 `btn_world_march_deploy_blue` 或 `btn_world_gather_deploy_blue` 时，递增 `tracker.marchDeployConfirmDismisses` 并登记 `lastMarchConfirmDismissRound`/`lastMarchConfirmAnchor`，同时完全不影响普通退游弹窗与加速溢出关闭逻辑。
  - **[情报确认阻塞回滚与 240s 边界冷却 (`mod_intel.lua` + `mod_autoloop.lua`)]**：`handleStaminaOrQueueFullModal`（位于 `sMap`/`sAct`/`sExit` 顶部）感知 `marchDeployConfirmDismisses >= 1` 后，立即回滚假 `dispatched`/`tasksDone`/`summary`、落盘 240s `intel_march_confirm_blocked_until_ts`（防切片中段截断失忆）、发 `intel_march_deploy_confirm_blocked` + `intel_march_deploy_confirm_cooldown`，经 `<` 干净退编队不再重拍 `出征` 且绝不伪造 `staminaLow`/`allPinsCleared`；`mod_autoloop` 全通道（`canWakeIntelForGatherDeferral`/`shortage_wake`/`fairness`/`priority_2e`/`qq_daily`/`guide intel_handoff`/`standby_wake`）严守 `isIntelMarchConfirmBlocked()` 并纳入 `qaExtraLocks.intel`（`rt.applyQaClearCooldowns`）。
  - **[采集、共享行军与城建/主线出征确认回滚 (`shared_march.lua` + `mod_gather.lua` + `mod_city_ops.lua` + `mod_guide.lua`)]**：`shared_march.stepMarchDeploy` 落指出征后记录 `tracker.recordTap` 并在确认弹窗退回后返回 `"confirm_blocked"`；`mod_gather` 于 `sAct`/`sExit` 回滚假 `gatherDispatched`/`worldMarchesSent`/`worldBeastHunts` 并回调 240s `gather_march_deploy_confirm_cooldown`（零误判空访）；`mod_city_ops` 回滚假出征/打野统计、`<` 退编队并设 `lastCityOpsAction="blocked"`，`mod_guide` 在 `budget_expired` 与手势分支前及 `tryCityUpgradeStep` 后规范让行 `march_deploy_confirm_blocked`（240s `guide_march_deploy_confirm_cooldown`）。
  - **[`mumu1` `standby_wake` 晚切片防误发打磨 (`mod_autoloop.lua`)]**：`standby_wake` 在调用 `checkIntelLateSlice(r, "standby_wake")` 前先短路校验 `isPolicyModuleEnabled`/`isIntelMarchConfirmBlocked`/`standbyWokenInSlice`/`isPolicyCooldownActive`/`isReady`/`isEmptyLocked`/`isIntelEmptyLocked`/`isIntelStaminaLow`，彻底消除 `intel_all_claimed` 空锁后误发 `intel_late_slice_deferred`；新增 `solo_autoloop_wave63_scenarios.json` 7 场景，全库 `50/50` 套件 `334/334` 场景六组合全绿！
- **Wave 56.97（Ops Wave 62 / Wave 89 `ESC-146` `rt.applyQaClearCooldowns` + `guide` 施工失忆锁与满队对齐 + 禁加速三队列阶梯升频 + `world_gather` 600s 策略对齐 + `mumu1:ISS-ca275541` `#139` 滞留阻塞轮盘防乒乓）**：
  - **[Target 1 — Wave 89 (`ESC-146`) `rt.applyQaClearCooldowns` 规范接入 (`mod_autoloop.lua`)]**：以规范 `rt.applyQaClearCooldowns(qaCooldownMap, { aliases, persistPrefixes = { "al_cd_", "al_eu_", "al_es_" }, onClear })` 替换手写 56 行 `shouldClearQaCooldown` 循环，覆盖无 `al_cd_*` 但存在独立锁（`research_busy_until_ts`、`guide_quest_needs_builder_until_ts`、`march_queue_full_until_ts`、`alliance_warehouse_ts`/`alliance_apply_ts`、`*_busy_streak`、`cond_cd:*`）的全部场景，`stable` 零开销空操作（`0` trace / `0` 写盘）。
  - **[Target 2 — `phone` & `mumu2` `guide` 施工失忆连撞根治 (`mod_autoloop.lua`)]**：`markConstructionBusy(..., { fromGuide = true })` 持久化 2h `guide_quest_needs_builder_until_ts`（`construction_busy_until_ts` 到期时不误删，在 `b1IdleNow`/`prereq_training_busy`/`city_upgrade_started`/加速收获/任意非建筑 `guide` 让行/QA 清理时即刻清零）；`furnace` 续刷忙锁时自动同步重锁 `guide_construction_busy_until_ts` 与 `guide` 冷却，根除 `phone` 10/10 失忆撞 `builder_queue_full`（全程豁免 `hasVisibleClaimableQuestReward` 可领奖横幅，且零影响 `mumu1` Lv.6 野外打野等非建筑任务）。
  - **[Target 3 — `mumu1` `guide` `march_queue_full` 12 连撞根治 (`mod_autoloop.lua`)]**：`guide` `onYield("march_queue_full")` 显式持久化 `guide_world_quest_needs_march_until_ts`、清理建筑任务标记并将 `guide` 冷却对齐完整 `gatherCd`（发 `guideCooldownSec`），同步在 `guide_progress` 兜底派发、Priority 1c 及待机唤醒补齐 `(not guideBlockedOnMarchFull or hasVisibleClaimableQuestReward)` 守卫。
  - **[Target 4 — 禁加速三队列连续忙锁阶梯升频 (`mod_autoloop.lua`)]**：保持加速允许时的短上限（`{360,540,720}`/`{300,480,600}`），仅在对应 `speedup.build`/`speedup.research`/`speedup.train` 被 `gmide.economy.json` 禁用或耗尽时于连忙第 3–5 档平滑升频（建造 `360→540→720→1200→1800s`、研究 `300→480→720→1200→1800s`、训兵 `300→480→720→1080→1500s`），保留 1–2 档及空闲/开工瞬间清零机制。
  - **[Target 5 — Dashboard 条件审计对齐 (`gmide.conditions.json` `policyHash: 739f3b0ac8b1a6f3`)]**：通过 `module_conditions_set` 将 `world_gather.cooldownSec` 从 `480s` 提至 `600s`（`0` 可执行建议，完整保留 `targetMineLevel=6`、其余 12 项运营覆盖与 `gmide.economy.json` 原样）。
  - **[Target 7 — `mumu1:ISS-ca275541` (`#139`, `mod_city_ops.lua`)]**：在 `registerFurnaceClimbFlow` 新增 `isStaleBlockedRadial(r)` 识别被 `tutorial_hand_dl` 遮挡的 `btn_building_radial_instant_lightning` 滞留轮盘，于 `loop_furnace_open`/`loop_furnace_act` 单次安全点击雪地 `(200,1400)` 关闭零触钻且拒绝跌回 `sAct` 乒乓，并设零进展 `furnace_climb_loop_reopen` 上限 `reopenCount >= 2` 熔断彻底消除 `STATE_IDLE_TIMEOUT`；新增 `solo_autoloop_wave62_scenarios.json` 13 场景，全库 `49/49` 套件 `327/327` 场景六组合全绿！
- **Wave 56.96（Ops Wave 61 / 经济↔条件 `skipWhenCurrencyDenied` 非停用门控对齐 + 学院快捷队列内缩防死区与消签稳切 + 情报晚切片护盾/退窗前预提交/弹窗打断重切世界 + 施工忙期待机不唤醒 `guide`）**：
  - **[Target 1 — 经济↔模块条件对齐 (`gmide.conditions.json` `policyHash: 57350fcb888b7c7f` + `mod_alliance.lua` + `mod_accel_ops.lua` + `mod_autoloop.lua`)]**：对 `alliance.shop` 与 `accel_ops` 通过 `module_conditions_set` 写入非停用 `params.skipWhenCurrencyDenied: true`（完整保留全部 11 项既有运营策略与 `gmide.economy.json` 原样，Dashboard `ECONOMY_CURRENCY_DENIED_MODULE_ACTIVE` 清零）；`mod_alliance` 显式联检该参数与 `r.canSpend("currency.alliance_coin")`，`mod_autoloop` 通过 `modAccelOps.shouldSkipForDeniedCurrency` 在全加速禁用期于主城静默跳过零空访（不落盘持久冷却，任意加速重新允许后秒级自动恢复），保留 `mod_accel_ops` 入口自有守卫。
  - **[Target 2 — `academy_research` `deepEmpty` (`phone_20261209_121729_60d7` `common_anchors.lua` + `common_nav.lua` + `mod_research.lua`)]**：`hud_quick_queue_tab_red`/`hud_quick_queue_tab_frost_red` `tapOffset.x` 内缩至 `-17`/`-19`（落点 `x≈38..40` @1440w / `x≈20` @720w，避开 MIUI `0..30px` 左侧边返回手势死区），`tapQuickQueueEdgeFallback` 重试坐标收紧在 `[34..42]` 实心内区；`loop_research_enter` 逐帧校验 `nav.hasQuickQueueTab`，左签消失后严禁盲点 `left_edge_fallback` 关抽屉而是稳帧+切 Tab 1 `城镇`，闭态第 2 拍即刻升阶实按。
  - **[Target 3 — `lighthouse_intel` `deepEmpty` (`mumu1_20261209_120105_f935` + `mumu2_20261209_122833_2843` `common_nav.lua` + `mod_intel.lua` + `mod_autoloop.lua`)]**：主城派发接入晚切片预算护盾（`intel_late_slice_deferred`，`maxSliceIntelSec=60`/`minSliceIntelRemainRounds=15`，维持 Stamina-First 采集延后）；`loop_intel_map` 确认 0 钉清图后预提交 `commitIntelDoneOnce("intel_all_claimed")` 与 7200s 冷却（`staminaLow=false`，`finishFlow` 去重并保留 `intel_exit_blocked`）；`dismissModalCloseX` 写入 `tracker.lastInterruptActionRound`，`loop_intel_enter` 切世界重试上限提至 `3` 并在全局弹窗打断后自动退次重切（`intel_world_switch_interrupt_retry`）。
  - **[Target 4 — `phone` `effectiveVisitRate` 与 `ISS-4e0e273d` (`phone_20261209_122314_effb` `mod_autoloop.lua`)]**：移除 `autoloop_standby_wake` `standbyTicks >= 12` 施工忙期无条件唤醒 `guide`（仅当 `quest_tracker_banner`/`banner_chapter_reward` 可领奖横幅可见时放行），对齐 `markConstructionBusy(fromGuide=true)` 完整 `remSec` 并在 Priority 1c/`guide_progress` 校验 `isGuideConstructionBusyLocked()`（保留 Wave 59 非建筑任务放行）。
  - **[Target 5 — `mumu1:ISS-5a85aa0f` 轮盘加速策略禁消即刻忙态让行 (`mumu1_20261209_124730_bab1` `mod_city_ops.lua` + `mod_guide.lua`)]**：`tryCityUpgradeStep` 命中 `btn_building_radial_speedup` 且 `speedup.build` 策略禁消/耗尽时返回 `lastCityOpsAction="radial_speedup_busy"`（消除漏传跌落回 `quest_scroll_icon` 触发 `MID_CYCLE_STAGNATION`），`follow_guide` 即刻记录施工忙锁并让行 `construction_background_yield`，`loop_furnace_act` 同步以 `furnace_climb_queue_busy` 退窗。
  - **[Target 6 — P0 CRITICAL `truck_resume` 通用确认窗防误入商城硬锁 (`mumu1_20261209_130558_bf1e` `mod_truck.lua` + `mod_autoloop.lua`) & `qaClearCooldownModules` 清理对齐]**：从 `modTruck.isAnyTruckScreen` 彻底剔除通用橙/蓝缝 `isTruckConfirmModal`，严禁 `truck_resume` 冷接管非货车弹窗；`mod_truck.stepTruckEscort` 强制要求同趟已点 `truck_btn_depart_blue`（`state.departTapped == true`）且零 `btn_speedup_use_blue`/商城/钻石/雇佣风险共存方准点击 `truck_btn_confirm_depart_blue`；同步接入 `rt.shouldClearQaCooldown` 清理 `mod_autoloop` 持久化冷却（仅 candidate QA 显式传参生效）；新增 `solo_autoloop_wave61_scenarios.json` 12 场景，全库 `48/48` 套件 `314/314` 场景六组合全绿！
- **Wave 56.95（Ops Wave 60 / 常规活动货车严禁误入竞技场 + `仓库` 建造卡 `btn_build_bottom_v2` 解除误锁与无箭头 `试用15分钟` 零消费蒙版关闭 + 野外编队出征先于升级与 `world_beast_hunt_dispatched` 计产 + Priority 1b1 幸存者抵达反饿死）**：
  - **[Fix 1 — `arena_daily_free` & `phone_20261209_111830_06ed` (`common_anchors.lua` + `common_nav.lua` + `mod_arena.lua` + `mod_autoloop.lua`)]**：在 `common_nav.isArenaScreen`、`mod_arena.isArenaHub` 与 `mod_autoloop` `onArenaScreenQuick`/`onArenaSubscreen` 显式排除常规活动与货车页签（`events_regular_screen_header`/`_16x9`、`truck_ongoing_screen_marker`、`truck_btn_record_bottom`、`onRegularEventsQuick`），并以烈焰橙横幅（`0xD8641D`）+ 礼盒像素重采 `arena_main_reward_icon`，彻底根治 `常规活动 -> 霜雪商路 / 我的货车` 误判 `arena_resume` 导致的 `challenge_unavailable` 空访退避。
  - **[Fix 2 — `guide_progression` & `mumu2` `f253`/`cd7c`/`ea4d`/`2372` (`common_anchors.lua` + `common_nav.lua` + `mod_guide.lua` + `mod_city_ops.lua` + `mod_autoloop.lua`)]**：(2A) 在 `mod_guide`（`onExploreOrHero`/`onHeroList`）、`mod_city_ops`、`common_nav.isConstructionSheet` 与 `mod_autoloop` 要求 `btn_hero_recruit_entry` 伴生 `<` 返回箭头，解除 `仓库` 建造卡 `btn_build_bottom_v2`（`建造 00:00:01`）被误锁导致的 6 轮 `guide_cloud_transition_settle` + `dismiss_simple_building_drawer` 弹跳；(2B) 提取只读零消费守卫 `modal_hire_builder_trial_guard`（`secondqueue_bg_001` `attach="center"`，与绿色 `试用15分钟` 零重叠），全局打断与 `tryBackOrClose` 严格通过左上暗背景 `(200,140)` / `key:back` 关闭（永不触碰绿色 `试用15分钟`）并置位 `tracker.builderQueueFull=true`，使 `follow_guide`/`furnace_climb`/`autoloop_hub` 规范落盘施工忙锁并以忙态 `builder_queue_full` 收口（绝不计入 `empty_backoff`）。
  - **[Fix 3 — Wave 59 结转编队优先级与 `beastHuntsDispatched` (`mod_city_ops.lua` + `mod_guide.lua`)]**：在 `mod_city_ops.tryCityUpgradeStep` 将野外编队 `btn_world_march_deploy_blue` 提升至 `btn_upgrade_bottom_right_blue` 之前并阻断编队屏误点伪升级；落指后记录 `worldMarchDispatched`/`_guideWorldMarchSent`、清零 `_guideAwaitingWorldCard` 消除 `sentMarch=false` 空退，并在 `city_ops_world_beast_attack` 后的出征中同步上报 `world_beast_hunt_dispatched` 精确计入 `progressionMetrics.js` `yields.beastHuntsDispatched`。
  - **[Fix 4 — `ISS-2d1ea79a` `SURVIVOR_ARRIVAL_UNACCEPTED::survivors` (`mod_autoloop.lua`)]**：将快 2 击 `signal_hud_survivor_arrive_card`（`survivors_arrival`）提权至 Priority 1b1（紧随 `hospital_heal`，严先于 `qq_daily_sweep`、`guide_chapter_priority` 与 `gather`/`intel` 公平通道），彻底根除多轮主城巡检饿死城门幸存者抵达；新增 `solo_autoloop_wave60_scenarios.json` 8 场景，全库 `47/47` 套件 `302/302` 场景六组合全绿！
- **Wave 56.94（Ops Wave 59 / 主线施工忙锁解耦 + 主线优先于采集反饿死与 1 槽预留 + MuMu 城野长云雾/搜兽平移缓冲与野外 `行军 X/Y` 前置满队短路 + `qq_daily_sweep` 已知门控行对齐 `daily_standby` + `alliance.shop` 联盟币经济门禁双端前置）**：
  - **[Objective 1 — `ISS-5cd2fccb` `mumu1` `QUEST_TRACKER_STALLED::guide` (`mod_autoloop.lua` + `mod_guide.lua` + `mod_city_ops.lua` + `mod_gather.lua`)]**：(a) 拆出实证主线施工锁 `guide_construction_busy_until_ts`（仅当 `guide` 自身命中建筑升级忙态时落盘），使 `restoredConstructionBusy`、`markConstructionBusy` 与 `autoloop_standby_wake` 不再因 `furnace_climb` 的 3h+ 大使馆/熔炉施工锁误锁/饿死非建筑主线任务（`击杀1只6级野兽`），同步修复待机兜底 `guideDefeatAllowed`；(b) 将 `Priority 1c`（`guide_chapter_priority`）提升至 `Priority 1d`（`world_gather` 公平通道）之前，导出 `modGather.readWorldMarchQueueRatio` 在陈旧 `march_queue_full_until_ts` 截断前优先以实屏 `行军 X/Y` OCR 判定（`used < max` 如 `1/2` 即刻清除陈旧 `march_queue_full_until_ts` 并上报 `guide_world_march_slot_open` 放行打野；`used >= max` 如 `2/2` 发 `guide_world_march_queue_full` + 规范待机 `march_queue_full` 零搜索回城并持久化 `guide_world_quest_needs_march_until_ts`），并在 `mod_gather.lua` 中对活跃野外主线动态预留 `1` 个行军槽（`world_gather_queue_busy` + `onQueueReserved` 唤醒 `guide` 而不误锁 `march_queue_full_until_ts`）；(c) 按实测 MuMu 云雾（`>3.7s`）与 48km/Lv.4 平移（`2.0–3.5s`）延长缓冲：`guide_cloud_transition_settle <= 6` 拍 × `1000ms`（约 `8–9s`）、`world_return_cloud_settle <= 6` 拍 × `1000ms`（约 `8–9s`）、`guide_world_card_settle <= 4` 拍（`2.6s`，世界手势与 `world_beast_prereq_goto_blue` 后重武装）及搜兽 `world_search_pan_settle <= 2` 拍，且全部静默缓冲均豁免 `guideRounds` 预算。
  - **[Objective 2 — `mumu1_20261209_073313_afaa` `qq_daily_sweep` (`mod_autoloop.lua`)]**：在 `qq_daily_sweep_done` 仅剩已知门控行（`gatedKnownRowRed=true, unhandledRowRed=false`）时统一上报 `reason="daily_standby"`（完整保留 `gatedKnownRowRed`/`gatedReason` 字段供遥测观察，未知红点仍保持 `daily_standby_unactionable_red`），100% 对齐 `gameProfile.js` 中性待机映射。
  - **[Objective 2b — L0 Addendum `alliance.shop` 联盟币经济门禁 (`mod_alliance.lua` + `gmide.conditions.json`)]**：在 `mod_alliance.hasAnyDueSubflow` (`shopDue`) 与联盟中心 step ⑤ (`btn_alliance_shop_tile`) 双端动态联检 `r.canSpend("currency.alliance_coin", { context = "alliance_shop_gate", allowWhenUnconfigured = true })`，当 `gmide.economy.json` 禁用联盟币（`policyHash: f6ca01db1d6ac19e`）时主城无红点绝不进入联盟中心、中心内直接发 `module_condition_skipped (reason="economy_policy_denied")` 跳过商店入口零点击；新增 `solo_autoloop_wave59_scenarios.json` 8 场景，全库 `46/46` 套件 `294/294` 场景六组合全绿！
- **Wave 56.93（Ops Wave 58 / 主线引导云雾过渡缓冲与搜兽前置 `前往` 直跳 + 3 签任务全扫 + 快捷队列日常多红点同行 ROI 消歧与防霜冻情报 + `phone` 20:9 快捷队列关闭手柄重标与零氪 `背包` 逃逸）**：
  - **[Pillar 1 — `ISS-31ab6181` `mumu1`+`mumu2` `QUEST_TRACKER_STALLED::guide` (`common_anchors.lua` + `mod_city_ops.lua` + `mod_guide.lua` + `common_nav.lua` + `mod_autoloop.lua`)]**：(a) 点击 `quest_scroll_icon`/`quest_tracker_banner` 后吸收最多 4 拍 `guide_cloud_transition_settle`（`700ms`，不累计 `noActionRounds`），`return_from_world_map` 后吸收最多 3 拍 `world_return_cloud_settle` 消除 2.5–3.5s 城↔野白雾过渡导致的 `no_action_yield` 与误点左上角；(b) 从 `w58_mumu1_04b_search_retry.png` 提取 `world_beast_prereq_goto_blue`（Tier 2 `1/1 TP, 0/1,612 = 0.00% FP`），允许在搜兽抽屉上方直接点击蓝 `前往`（`<=2` 次）1 拍直跳 `等级4 洞斑鬣狗`（`攻击 10`）并保留 `-` 降级与 `march_queue_full` 守卫；(c) 新增实证持久化锁 `guide_explore_blocked_until_ts`，解除非探险主线卷轴（`击杀1只6级野兽`、`建造仓库`）被 3h 探险战败冷却误饿死，同时一旦 `follow_guide` 落入探险页立即 `<` 退出加锁并屏蔽战败期探险手势。
  - **[Pillar 2 — `ISS-e55cfc94` `mumu1` `MISSIONS_RED_DOT_PERSISTENT::missions` (`common_anchors.lua` + `mod_daily.lua`)]**：修复 `mod_daily.lua:885` `or anchors.missions_tab_daily_inactive` 表真值缺陷，从 `w58_mumu1_06/07/08` 提取 `missions_tab_daily_inactive_3tab`（Tier 2 `4/4 TP, 0/1,609 = 0.00% FP`）与接缝锁 `missions_tab_chapter_active`（0% FP），在 3 签第 9 章弹窗中自动执行 `章节任务 → 每日任务 → 成长任务` 全量领奖清扫。
  - **[Pillar 3 — `ISS-605840e5` `mumu2` 720p & `phone` 20:9 `qq_daily_sweep` (`common_anchors.lua` + `mod_autoloop.lua`)]**：将 `quick_queue_daily_row_go_red` 上界 `y1` 由 `1220→1140` 补齐上滑行盲区（严守在竞技场下方），新增跨三分辨率握手图标 `quick_queue_daily_alliance_icon_v2`（`12/12 TP` 贯 `1440×2560`/`720×1280`/`1440×3200`, 零误撞竞技场/情报）与内圈无霜 `quick_queue_daily_intel_icon_v2`（`region.y1=940`，抗 `-49.9°C` 霜冻），并将 Priority 3 升级为最多 4 行多红点扫描 + 严格逐行 ROI `findRowIconInBand`，彻底根除竞技场顶行遮蔽 `联盟捐献` 与门控行遮蔽同屏可执行行。
  - **[Pillar 4 — `ISS-34623135` `phone` `#123` `autoloop_quick_queue_close_stuck` (`common_anchors.lua` + `common_nav.lua`)]**：从 `w58_phone_01_live.png` 重标 20:9 `quick_queue_close_arrow_20x9`（`9/9 TP`, 0% FP），将 Try 6 升级为 `140ms` 中部实按（`quick_queue_close_long_press`），并在 Try 7 增补有界 1 次零消费主城底栏 `hud_btn_bag` 子屏切换逃逸（`close_quick_queue_subscreen_escape` 折叠快捷队列后 `<` 干净回城，严禁主城发 `key:back`）；新增 `solo_autoloop_wave58_scenarios.json` 7 场景，全库 `45/45` 套件 `286/286` 场景六组合全绿！
- **Wave 56.92（Ops Wave 57 / 三端任务卷轴红点与成长/主线全清 + 16:9/720p 邮件多标签红点切签与掉点重试 + 快捷队列日常下滑竞技场守卫/史诗招募/联盟防碰撞/仓库补给防饿死竞技场）**：
  - **[Pillar 1 — `missions` 红点滞留三联根治 (`ISS-a4ba434c` `mumu1` + `ISS-8fba3413` `phone`) (`common_anchors.lua` + `mod_daily.lua` + `mod_autoloop.lua`)]**：(a) 新增完全不依赖背景雪地/发光条与数字笔画的 `signal_hud_missions_badge_v3`（仅锁不透明卷轴+左右红圈缘，贯通 `1440×3200`/`1440×2560`/`720×1280` 含 `-69.9°C` 霜冻与 `1`/`2`+ 角标）；(b) 重构 `missions_tab_growth_inactive_red`（`region={580,2240,960,2450}`, Tier 2 `10/10 TP, 0/1,483 = 0.00% FP` 同时命中 `phone` 2 签 `x≈667` 与 `mumu1`/`mumu2` 3 签 `x≈900`）；(c) 新增锁定暖金主线卡底色 `0xEECE83` 的 `btn_main_quest_claim_green`（`y=959..1181`, Tier 2 `1/1 TP, 0/1,506 = 0.00% FP` 零误触 `获取更多` `使用`）；(d) 移除 `mod_daily.lua` `st.claimed==0` 限制，使日常任务领完后单趟必检 `成长任务` 并一并领取主线/支线奖励。
  - **[Pillar 2 — `mail_claim` 16:9/720p 切签与掉点重试 (`mumu1` `mail_claim` 0% + `phone_024910`) (`common_anchors.lua` + `common_nav.lua` + `mod_daily.lua`)]**：提取左半红圈缘无数字依赖的 `mail_tab_inactive_red_dot_16x9`（`y=145..265` 规避 `phone` 顶部 128px 刘海偏置，Tier 2 `7/7 TP, 0/1,486 = 0.00% FP`）与唯一第 5 签 `mail_screen_header_16x9`（`收藏` 签，Tier 2 `7/7 TP, 0/1,510 = 0.00% FP`）接入 `nav.isMailScreen`/`isBagScreen` 与 `registerMailFlow`；并在 `loop_mail_claim` 增补 1 次主城掉点重试 `daily_mail_reopen_retry`。
  - **[Pillar 3 — `qq_daily_sweep` 下滑竞技场误撞、史诗招募、720p 联盟防碰撞、`每日活跃激励`&`仓库补给`内联收奖与零幽灵计次 (`ISS-250404ad` `mumu2` + `ISS-06162e19` `phone`) (`common_anchors.lua` + `shared_queue.lua` + `mod_autoloop.lua`)]**：(a) `shared_queue.readDailySnapshot` 与 `loop_qq_daily_act` 均强制要求 `quick_queue_arena_icon` 与 `quick_queue_arena_go_red` 同行（`<=95*sy` 且 `scrollDownTries==0`），彻底根除 `mumu2` 下滑后顶槽非竞技场行 5/5 误撞 `loop_arena_enter → hub_timeout`；(b) 新增 `quick_queue_daily_epic_recruit_icon`（Tier 2 `13/13 TP, 0/1,480 FP`）与 `_720p`（Tier 2 `3/3 TP, 0/1,490 FP`）并将非竞技场顶槽行传入 Priority 3，下滑 `史诗招募` 顺滑交接英雄招募；(c) Priority 3 按 `recruit`/`epic_recruit` → `intel` → `arena` → `alliance` 唯一图标优先登记 `claimedIconYs` 且 `hasDailyRowGoRedNearY` 脱离扫描序依赖；(d) 提取 `alliance_activity_screen_marker` + `btn_alliance_activity_personal_chest_gold`（各 Tier 2 `1/1 TP, 0/1,517 FP`）与 `warehouse_supply_reward_girl`（Tier 2 `1/1 TP, 0/1,492 FP`），在 `loop_qq_daily_act` 内联领取免费 `每日活跃激励` 金箱（`个人活跃激励宝箱`）与 `仓库补给` 宝箱并限 1 次重开快捷队列（`qq_daily_reopen_after_activity`/`_warehouse`）消除 15 分钟饿死；若落入未识子屏则 `<` 干净退回并记 `claimed=0, cooldownSec=300, reason="unhandled_todo_subscreen"` 杜绝幽灵计次！
  - **[Pillar 4 — `ISS-542a9079` (#120 `mumu2` `loop_alliance_action` `REPEATING_ACTION_LOOP` 与 `mumu2_052014` `STATE_STUCK_ZERO_ACTION` 根治) (`common_nav.lua` + `shared_shop.lua` + `mod_alliance.lua`)]**：`common_nav.lua` 与 `shared_shop.isCurrencyHazardPresent` 均仅在同时命中 `alliance_shop_confirm_header` 与正白名单银蓝币钮 `btn_alliance_shop_buy_coin` 时放行 `btn_diamond_instant_yellow` 交由 `verifySlotCurrency`+`r.canSpend` 判裁（其余钻石/现金弹窗仍即刻闭窗），`shared_shop.stepBuy` 新增按单品有界 `state.selectCounts` 守卫（`shop_item_dismissed_skip`）永禁二周期 `select/back` 死循环，且 `mod_alliance.lua` 遇 `shop_hazard_blocked` 或确认窗未关时先闭 `modal_close_x_mid`/`key:back` 并直转 `sExit` 杜绝 0 动作冻结；新增 `solo_autoloop_wave57_scenarios.json` 12 场景全绿！
- **Wave 56.91（Ops Wave 56 / `phone` `-70°C` 熄灭大熔炉纯燃煤自动点火 + 快捷队列兜底降级 `guarded_temp_jump` + `盾兵营` 前置训兵冻结锁 + `mumu1` `qq_daily_sweep` 已知门控红点规范待机 + 竞技场退出防误进 `hero_resume`）**：
  - **[Pillar 1 — `phone` `furnace_climb` 极寒熄灭点火、`-70°C` 快捷队列兜底降级与 `Lv.16→17 盾兵营` 防饿死 (`common_anchors.lua` + `common_nav.lua` + `mod_city_ops.lua` + `mod_autoloop.lua`)]**：(a) 实机巡检确认 `phone` `-70°C` 极寒与幸存者生病源于 `大熔炉 Lv.16` 处于 `熔炉状态 熄灭 / 开关 Off`（`2.7M` 煤未燃；仅点 `开关` 即刻回温 `-13.8°C` 且 `0` 耗钻），提取 `furnace_power_switch_off` + 只读 `furnace_status_extinguished`（Tier 2 全语料 1,469 PNG 实测 `10/10 = 100% TP` 贯通 `1440×3200` 与 `720×1280`、`0/1,459 = 0.00% FP`）并在 `loop_furnace_act` 增加单趟限 1 次零氪纯燃煤自动点火守卫 `furnace_climb_auto_ignite_coal`（严禁触碰 `最大功率` 或付费/耗钻钮）；(b) 提取极寒 `-70°C` 霜冻快捷队列红点锚点 `hud_quick_queue_tab_frost_red`（`213/213 TP` 贯 `20:9`/`720p`, `0/1,256 = 0.00% FP`），并在 `loop_furnace_open` 边缘兜底 3 次失败后限 1 次（`not st.tempJumpTried`）降级至 `guarded_temp_jump`（顶中温度标牌 → `modal_temp_info_jump_furnace` 直达大熔炉），消除 `phone_20261209_011650_bd57` `quick_queue_tab_timeout` 空访且双败时保持严格有界退出；(c) 新增价位无关只读闪电锚点 `btn_building_radial_instant_lightning`（`11/11 TP`, `0/1,458 = 0.00% FP`）嵌入 `isRadialTrainingBlocked`（及 `common_nav.tryTapSubscreenTutorialHand`）先于 `tutorial_hand_dl` 零弹窗退出 `prereq_training_busy`（且前置 `前往` 已直达时跳过冗余 `温度说明` 绕行）；新增 `select_prereq_after_collect` 收兵气泡单次跟进点；并在 `mod_autoloop` 持久化 3600s `furnace_prereq_troops_hold_until_ts`（`furnace_prereq_troops_hold_set`/`cleared` + `troops_deferred_for_furnace_prereq`）暂停 `quick_troops`/`barracks_resume`/`qq_open_handoff`/`autoloop_standby_wake` 直至升炉开工或 Builder-1 忙/清洁退出。
  - **[Pillar 2 — `mumu1_20261209_011713_cd72` `qq_daily_sweep` 已知门控红点规范待机 (`mod_autoloop.lua`)]**：`loop_qq_daily_act` 先按 `hasDailyRowGoRedNearY` 匹配安全行图标（招募/灯塔情报/联盟捐献/竞技场），仅在无任何已知行匹配时置 `sawUnhandledRowRed = true`；受策略/冷却/`march_queue_full`/`intel_stamina_low` 等正常门控的已知行置 `sawGatedKnownRowRed = true` + `gatedReason`，在保持最多 2 次下拉扫完折下绿勾的同时以规范 `qq_daily_sweep_done { reason="daily_standby", unhandledRowRed=false, gatedKnownRowRed=true }` 收口（真正未知红点仍保留 `daily_standby_unactionable_red`）。
  - **[Pillar 3 — Ops Wave 55 Backlog #2：竞技场退出 `btn_hero_recruit_entry_right` 误进 `hero_resume` 双层根治 (`common_anchors.lua` + `common_nav.lua` + `mod_autoloop.lua`)]**：(1) 收紧 `btn_hero_recruit_entry_right` 至右半 `英雄招募`（`x1=884` + 顶部深蓝底 `-174|-38|0x003565` + 白字笔画 + 右蓝缘 `x=1319`；Tier 2 全语料 1,469 PNG 实测 `17/17 = 100% TP` 贯 `1440×3200`/`720×1280` 且 `0/1,452 = 0.00% FP`，彻底消除 `1440×2560` / `720×1280` 竞技场居中 `挑战` 与 `进攻阵容配置` `开始战斗` 误命中）；(2) 加固 `nav.isArenaScreen` 使 720p `research_screen_marker` 误击不再压制 `arena_screen_header_720p`，并在 `mod_autoloop` `onHeroScreen` 及 `nav.isConstructionSheet` 纵深排除竞技场/探险头标；新增 `solo_autoloop_wave56_scenarios.json` 9 场景回归（总计 `43/43` 套件 `267/267` 场景四组合全绿）。
- **Wave 56.90（Ops Wave 55 / `ISS-2894008e` P0 守卫主城 HUD 强制引导手势解堵器 + `phone` `1440×3200` 抗 KM/无障碍悬浮球前置 `[ 前往 ]` CTA + `ISS-fd6e9ef2` 跨切片竞技场战后脱出守卫）**：
  - **[Pillar 1 — `ISS-2894008e` 主城 HUD 强制引导手势 P0 安全解堵 (`common_nav.lua` + `mod_autoloop.lua`)]**：根治 `exploreDefeatLocked`（3h 战败冷却）或 `guide` 冷却期间主城 HUD 弹出强制引导手势（如 `mumu1` `里程碑 -> 雪国相册` 与 `phone` `仓库补给宝箱`）时射线遮罩阻断全部 HUD 点击导致 5 节点空访的缺陷；扩展 `nav.tryTapSubscreenTutorialHand` 支持 `{ allowCityHud = true, blockExploreBtn = exploreDefeatLocked }` 并在 `autoloop_hub` 新增受限解堵分支（上限 `cityHudHandUnblockTries < 3`、落指 `+950ms` 子屏淡入缓冲，切子屏/野外或手势消失后自动复位，发射 `recovery { reason="unblock_city_tutorial_hand" }`），P0 严拒加速/钻石轮盘与加速/`获取更多` 弹窗、顶栏（`byTop < 220`）、右上付费/活动栏（`bx > 1140, byTop < 1050`）、右下边缘（`bx > 1050, byBottom < 520`）及战败锁左下探险钮（`bx < 260, byBottom < 260`），并将跟进子屏引导步数上限提至 `4` (`_fromCityHudTutorial`)。
  - **[Pillar 2 — `phone` `1440×3200` 抗悬浮球前置 `[ 前往 ]` (`common_anchors.lua` + `mod_city_ops.lua` + `common_nav.lua` + `mod_autoloop.lua`)]**：针对 Android 右缘悬浮无障碍圆球（`x ≈ 1275..1440, y ≈ 2115..2285`）遮挡 `大熔炉 Lv.16` 升级面板第 1 行 `盾兵营 等级 16 ❌ [ 前往 ]` 右半边导致 `btn_prereq_goto_blue` / `_720p` 双双失配并触发 `furnace_climb_upgrade_sheet_no_action_break`，无损提取左半锚点 `btn_prereq_goto_blue_left`（红 `❌` + 左蓝缘 + 白字 `前` 严控 `x <= 1192`，`tapOffset = {80, -11}` 落于左中 `x = 1180` 距无障碍球 `>=95px`；Tier 2 全语料 1,417 PNG 实测 `6/6 = 100% TP` 覆 `1440×3200` 与 `720×1280` 且 `0/1,411 = 0.00% FP`、对 `[ 获得更多 ]` 0 误触）并全链路接入城建/导航/调度层；同时核验底栏 `升级` CTA（`btn_upgrade_bottom_right_blue` + `btn_furnace_speedup_left_half`）与居中建筑升级弹窗（`btn_modal_upgrade_blue`）均完全避开悬浮球并兼容 `1d 06:45:14` 长计时器。
  - **[Pillar 3 — `ISS-fd6e9ef2` (`hsqsl#118`) 跨切片竞技场战后脱出守卫 (`mod_exploration.lua`)]**：根治上一切片在竞技场战斗中结束、新切片因共用 `explore_combat_pause_btn` 接入 `loop_exp_combat` 后战毕落入 `挑战列表` (`modal_arena_list_header`) 在 `exploration_combat` 临界区静默滞留 73s 触发 `VISUAL_FREEZE` 的缺陷；在 `loop_exp_combat` 与 `guide_explore_hook` 立即识别 `nav.isArenaScreen` / `modal_arena_list_header`，即刻退出临界区并发 `explore_stopped { reason="returned_to_arena" }` 切 `sExit` 顺次关闭 `modal_upgrade_close_x` 与 `<` 返回主城（零冻结、零误罚 `exploreDefeatLocked`）；新增 `solo_autoloop_wave55_scenarios.json` 6 场景回归（总计 `42/42` 套件 `258/258` 场景四组合全绿）。
- **Wave 56.88（Ops Wave 53 / 三端 100% 闭环收口：`trap_joy`/`auto_rally`/`merc_duel` 退窗前落盘与 3 端联盟磁贴 + 周期联盟 `<72s` 晚切片守卫 + `qq_daily_sweep`→`missions` 防误派与规范待机 + `mumu1` `quick_troops` 双缺陷修复与同切片 QQ 待机唤醒去重）**：
  - **[Target 1 — 联盟周期子流闭环 & 3 端磁贴 (`mod_trap_joy.lua` + `mod_auto_rally.lua` + `mod_merc_duel.lua` + `common_anchors.lua` + `mod_autoloop.lua`)]**：(1) 三个周期模块进入 `sExit` 前即刻通过 `nav.persistSet` 持久化冷却（`trap_joy_done_ts` 3h、`auto_rally_enabled_ts` 7.5h、`merc_duel_done_ts` 3h，并在 `mod_autoloop` 开机恢复）且同步上报规范忙锁事件（`trap_joy_locked`/`trap_not_open`/`joy_not_open`/`auto_rally_locked`/`merc_not_open`/`duel_not_open`），杜绝 90s 切片尾截断导致 `empty_exit` (`D`)；(2) 放宽 `btn_alliance_territory_tile` (`y1: 1639→1480`) 与 `btn_alliance_war_tile` (`y1: 1364→1200`) 覆盖 16:9 (`y=1603/1312`) 与 720p (`y=801/656`) 无刘海 `-138px` 偏移，实测三端 100% TP、全语料 0% FP；(3) `mod_autoloop` 新增周期联盟晚切片预算守卫（`elapsedSec < 72s`，延后发 `periodic_late_slice_deferred`），避免在剩余 `<18s` 时启动 `auto_rally`/`bank_embassy`/`trap_joy`/`merc_duel`/`mobilization` 4 步子屏。
  - **[Target 2 — `qq_daily_sweep`→`missions` 误派 `deepEmpty` 根治 (`mod_autoloop.lua` + `mod_daily.lua`)]**：(1) `loop_qq_daily_act` 在点击 `btn_qq_daily_todo_claim_green` (`每日活跃激励`) 跳转 `missions_header_daily` 后仅当检测到绿领钮或成长红点时交接 `sMissionsEnter`，否则当场 `<` 退回主城（`closedSubscreen="missions_empty"`）并设 `lastQqDailyExitRound` 护栏；`autoloop_hub` 对 `emptyLock` 或 `justFromQqDaily` 无领钮的任务窗直接 `<` 闭窗不派发 `missions_resume`；(2) `mod_daily.registerMissionsFlow` 在真实识别日常+成长两页且 `claimed==0` 时于 `daily_missions_done`/`growth_missions_done` 规范上报 `reason="all_already_claimed"`（未识窗/超时仍走 `feature_skipped` 不掩盖真实故障）。
  - **[Target 3 — `mumu1` `quick_troops` 双缺陷修复 & 同切片 QQ 待机唤醒去重 (`mod_city_ops.lua` + `mod_autoloop.lua`)]**：(1) 兵营界面 (`barracks_screen_marker`) 点击下区 (`hpy>=1900*sy`) 引导手势 `tutorial_hand_*` 时置 `st.trainTapped=true`，下一帧 `barracks_training_progress_bar` 正确记功 `quick_troops_started` (`trained=1`)；(2) 拆离独立 `st.barracksNoBtnTicks`（`modal_get_more_header` 补货后给予 `<3` 拍缓冲、常规 `<2` 拍，且 `maxEnterTicks` 增至 `7` 拍）避免与补货后兵营淡入 `st.ticks` 串扰提前空退 `quick_troops_barracks_no_btn`；(3) `registerQuickTroopsFlow` 补齐 `onBusy`/`onDone` 对 `barracks_already_training` 写入持久化 `>=300s` `troops_busy_cooldown`，同时 `dispatchTo` 与 `mark*Busy` 将同切片已派发的 QQ 三支柱 (`furnace`/`research`/`troops`) 记入 `standbyWokenInSlice`，杜绝 `autoloop_standby_wake` 12s 后重唤同一 QQ 模块；经 `ocr_probe` 核实 `alliance.tech_donate` 16:9 OCR 区域 `[1315,1748,1406,1814]` 精准读出 `"25"` (`conf=0.869`)，无红点时 `ocr_unreadable` 为正确 fail-closed 跳过；新增 `solo_autoloop_wave53_scenarios.json` 8 场景（共 `40/40` 套件 `244/244` 场景四组合全绿）。
- **Wave 56.86（Ops Wave 51 / 全节点 100% 闭环 `events`/`ranked_events` + `mumu2` `explore` 切片时长预算根治 `truncatedTail` + `mumu1` 建造队列1进度条锚点消歧、升级后策略禁加速静默秒退与三队列连续忙锁阶梯退避）**：
  - **[Pillar 1 — `events` / `ranked_events` 100% 节点健康闭环 (`shared_event_claim.lua` + `mod_daily.lua` + `mod_ranked_events.lua` + `mod_autoloop.lua`)]**：(1) `sharedEventClaim.isEventHubScreen` 新增三端页签无关标题 `events_regular_title_3res`（并显式排除 `探险竞技场` `nav.isArenaScreen` 等非活动子屏），彻底根治 `mumu2_20261208_165235_a626` 横滑后 Tab-1 `日历` 离屏导致的 4 拍 `daily_events_wait` 超时；(2) `mod_daily.registerEventsFlow` 与 `mod_ranked_events` 仅在 `stepClaim` 真实完成全页扫描无免费项（`status=="event_claim_empty" and detail=="no_free_claims" and claimed==0`）时上报规范 `reason="no_claimable"` 并回写 `>=7200s` (2h) `event_hub_paid_or_empty_until_ts` 联动退避（保持 `duration_cap` 与 `waitTicks` 超时未掩盖）；(3) 完整对齐 `mod_ranked_events.stepRankedEventClaim` 与 `shared_event_claim.stepClaim` 全部真实返回码（`tab_switched`/`tab_swiped`/`dismissed_banner`/`paid_hazard_skipped`/`event_claim_done`/`event_claim_empty`）。
  - **[Pillar 2 — `mumu2` `explore` `truncatedTail` 根治 (`mod_autoloop.lua` + `mod_exploration.lua`)]**：(1) `mod_autoloop` 追踪切片耗时（`sliceStartTs`/`getSliceElapsedSec`），当距切片启动 `>42s` 且挂机箱未就绪时在主派发与 `standby_wake` 延后探险推图（`explore_late_slice_deferred`，挂机箱就绪则进场仅收箱并于 `sHub` 延后推图），避免 90s 切片中段开战被截断；(2) `mod_exploration` (`sCombat` & `M.register`) 在战斗胜利且切片耗时 `>40s` 时主动发 `explore_next_stage_slice_yield` 并点 `btn_explore_return_city` 优雅回城不续下关，同时将战时轮询由 `2000ms` 收紧至 `1200ms`（上限 `65` 拍）提速 40% 结算检测。
  - **[Pillar 3 — `mumu1` Builder-1 进度条消歧、升级后策略禁加速静默快退与三队列连续忙锁阶梯退避 (`common_anchors.lua` + `shared_queue.lua` + `mod_city_ops.lua` + `mod_research.lua` + `mod_autoloop.lua`)]**：(1) 全语料 1,771 PNG 审计发现旧 `quick_queue_builder1_busy_go` 仅采样蓝圆按钮会 100% 误命中真实空闲 Builder-1（`p5_phone_accel_ops_02_qq_open.png`、`mumu1_164307`/`164839`/`165421`）；现无损提取三端建造进度条锚点 `quick_queue_builder1_progress_green`（`27/27 TP`, `0/6` 空闲 FP, `0/1,743` 非 QQ FP）与 `quick_queue_builder1_progress_track`（`24/24 TP`, `0/6` 空闲 FP, `0/1,743` 非 QQ FP）并抽离统一 `sharedQueue.classifyBuilder1State` 覆顶 `shared_queue`/`mod_city_ops`/`mod_research`/`mod_autoloop`（进度条优先于红点防忙态叠红点误判，无进度条+红点判空闲彻底修复空闲蓝圈误锁！）；(2) `loop_furnace_act` 在 `city_ops_building_upgrade` 真实开工回主城无缺货且 `speedup.build` 被策略禁用时即刻收口 `upgrade_started_speedup_denied` 并静默落盘 `furnace_post_upgrade_busy_lock`（避开 2 轮回滚窗保住 `S` 产出，消除 `mumu1_165805_2510` 5 轮冗余重开）；(3) 全 `rt.persist` 连续忙锁阶梯退避（建造 `360→540→720s`、研究/训兵 `300→480→600s`，真实开工或 QQ 观测空闲/完成立即清零）+ `inspectOpenQuickQueueHandoff` 三队列双向跨同步；新增 `solo_autoloop_wave51_scenarios.json` 10 场景 + `solo_exploration_scenarios.json` 1 场景（共 `38/38` 套件 `225/225` 场景四组合全绿）。
- **Wave 56.85（Ops Wave 50 / `ISS-8e1ff34b` `hsqsl#113` 野外采集阻断根治 + Wave 69 `ESC-93` 离线单测校准 + `mumu2` 研究闭环与跨切片刷页根治 + `mod_store` 规范遥测 + `checkin` 1 帧淡入缓冲 + `mumu1` QQ 研究忙锁同步与野外采集提效）**：
  - **[`ISS-8e1ff34b` / `hsqsl#113` `world_gather` 连续深空访根治 (`mod_gather.lua`)]**：(1) 新增三端实机校验通过的野外左上 `行军 X/Y` OCR 探测（`MARCH_RATIO_OCR_SPEC_20x9` / `_16x9`，7/7 无损 PNG 实测 `0.83–0.88` 置信度覆盖 20:9/16:9/720p 展开/折叠态且 0 行军雪地零误报），进入野外首拍即判满队列（如 `2/2`）并短路发 `march_queue_full` + 阶梯冷却直退主城（`B` 忙锁，0 搜索误点），同步受 `autoloop_standby_wake` 锁保护；(2) `loop_gather_act` 检测 `btn_world_search_blue` 提交 2 拍后仍驻留（外圈雪原“未找到目标”）时，自动执行 `effectiveMineLevel - 1` 降级（`6→5→4→1`）、按资源 1h 持久化可达上限（`gather_max_mine_lvl_<res>`）并回 `loop_gather_search` 点 `-` 重搜，彻底消除 Lv.6 空搜超时。
  - **[Wave 69 `ESC-93` 7 处离线单测坐标 1:1 区域校准]**：校准 `solo_bank_embassy`/`solo_merc_duel`/`solo_rank`/`solo_trap_joy` 中 `btn_instant_finish_diamond_bottom`（`y: 2412→3052`）、`solo_gather`/`solo_march` 中 `world_btn_search_magnifier_day`（`y: 1750→2390`）与 `solo_autoloop_wave42` 中 `quick_queue_drawer_marker`（`(140,730)→(447,564)`），匹配 Wave 69 严格区域裁剪，恢复全量 4 组门禁 100% 全绿。
  - **[`ISS-6ccce534` / `hsqsl#114` & `mumu2` 学院研究五项根治 (`mod_research.lua` + `mod_autoloop.lua`)]**：(1) 研究开工 (`reason="started"`) 立即回调 `onBusy(r, "research_started", 300)` 并在 `curResearchYield` 兜底补锁，彻底根治 `phone_160640_8975` 经 `qq_open_handoff` 开工 1 轮后立即冗余重派再开侧栏的问题；(2) `markResearchStarted` 仅删除当前页签锁 `research_tab_locked_until_v1_<currentTab>`，避免 Tab 2 经济研究开工误清 Tab 1 学院前置 3600s 缓存；(3) `loop_research_tree` 捕获 `btn_research_prereq_goto_blue` 存在但 `modal_upgrade_close_x` 瞬时被遮挡的科技前置窗（`research_modal_close_x_fallback` + `key:back` 恢复继续扫描而非早退），并在 `btn_top_left_back_arrow` 可见时禁止盲点树中区 `(640,520)`（根治 `mumu2_145848`）；(4) 移除 `emitTabScanSummary` 中 `not st.builder1Idle` 限制，灰锁无亮候选页签在跳转学院升级前亦统一发 `research_tab_skipped`（`all_remaining_prereq_locked` + `cachedTtlSec=1800`，根治 `mumu2_150248` `research:tab3`）；(5) 分标签前置锁跨切片持久保留（含 Builder 1 缺货持续空闲场景），仅在 `research_builder1_was_busy == 1` 真实完成施工时自动失效，三签全锁直在快捷队列收口 `all_tabs_cached_qq` 并拉长连续 `onAcademyPrereqJump` 冷却至 `180s→600s`，彻底消除跨切片 35 轮刷页空转与尾部截断。
  - **[`mod_store` 规范遥测与 `checkin` 1 帧淡入缓冲 (`mod_store.lua` + `mod_daily.lua`)]**：`mod_store` 在兑换与免费刷新时并行上报 `shop_exchange_done` / `shop_free_refresh`，无安全槽无免费刷新退窗映射 `store_done` `reason="no_free_refresh"`（策略拒绝映射 `"policy_denied"`），即刻对齐 `gameProfile.js`；`mod_daily.registerCheckinFlow` 在点击 `signal_hud_7day_calendar_red` 后于 `loop_checkin_claim` 增补最多 2 拍 `daily_checkin_open_settle` 缓冲消除 `mumu1_145058` 1 帧淡入竞态，且纯付费/已领退窗统一上报 `reason="already_claimed"`。
  - **[`mumu1` `effRate` 提效 (`mod_autoloop.lua` + `mod_gather.lua` + `shared_march.lua` + `common_anchors.lua`)]**：`inspectOpenQuickQueueHandoff` 在 Tab 1 已开时跨模块同步 `research_busy_cooldown`（`qq_sync_research_busy_<caller>`, `300s`），彻底消除 `mumu1_152023` `furnace→research` 冗余二次开关侧栏；无损提取三端抗雪世界放大镜 `world_btn_search_magnifier_16x9`（`20/20 TP` 贯通 20:9/16:9/720p 含 `-50°C` 暴风雪，`0/1,716 FP`），收紧切野外云雾等待（`700ms`/上限 7 拍），并新增连续 `march_queue_full` 阶梯退避（`480s→720s→960s`，成功派兵即清零）；新增 `solo_autoloop_wave50_scenarios.json` 11 场景回归（总计 `37/37` 套件 `214/214` 场景四组合全绿）。
- **Wave 56.84（Ops Wave 49 / `ISS-17f135a6` 快捷队列日常红点折叠滚动清扫与跨模块忙态同步 + `mod_store` 游荡商人木/铁安全槽扩容、16:9 免费刷新、Tab-1 切页与落指前红字价拦截）**：
  - **[`ISS-17f135a6` `QUICK_QUEUE_RED_DOT_CHURN` 根治]**：实机 `mumu1` 取证确认快捷队列红点源自 Tab 3 `日常` 首屏折下方的 `每日活跃激励 可领取` 免费绿勾与 `灯塔情报 情报数量3` 红点，叠加旧版 `quick_queue_tab_daily_active` 采样半透明 `野外` 标签受雪地背景偏移漏判、`sQqDailyAct` 从未向下滚动以及 `research`/`troops` 在 Tab 1 目击 `quick_queue_builder1_busy_go` 时未同步 `construction_busy_until_ts` 导致 7 轮后待机唤醒 `furnace_climb` 重复开关侧边栏。现无损提取 100% 不透明背景免疫 `quick_queue_tab_daily_active_opaque`（18/18 TP 贯通 20:9/16:9/720p 含 `-50°C` 暴风雪，0/1,723 FP）；新增 `nav.scrollQuickQueueDailyDown` / `sharedQueue.scrollDailyTabDown` 接入 `loop_qq_daily_act`（最多下拉 2 次直达折下方免费绿勾与情报红点）、`hasDailyRowGoRedNearY` 多行红点 Y 带消歧与 `daily_standby_unactionable_red` (`1800s`) 防空转退避；在 `inspectOpenQuickQueueHandoff` 同步 Tab 1 实测忙锁（`construction_busy_until_ts` 480s / `research_busy_until_ts` 600s / `troops_busy_until_ts` 300s），并将 Tab-1 忙态下的 `qq_daily_sweep` 提至 Priority 1b2 + 增补一次性升级迁移 `wave5684_qq_daily_store_migrated`。
  - **[`mod_store` 游荡商人全基础资源槽与 16:9 完整闭环]**：新增无损 0%-FP `store_vendor_price_wood_safe`（1/1 TP, 0/1,740 FP，同时命中 `3,000`/`400K`）、`store_vendor_price_iron_safe`（1/1 TP, 0/1,738 非商店 FP，0 钻石误触）及落指前红字价拦截 `store_vendor_price_unaffordable_red`（6/6 游荡/神秘红字 TP + 5 帧 3 端联盟商店红字 TP）；放宽 16:9 `btn_store_vendor_free_refresh`（`y1: 589→420`，6/6 TP 含 16:9 `y=530`, 0/1,735 FP）、`store_vendor_price_meat_safe`/`coal_safe`（`y1: 1280→1180`）与 `store_tab_vendor_inactive`（`x1: 464→20`, 2/2 TP 贯通 Tab 1 `VIP商店→游荡商人` 与 Tab 2 `神秘商店→游荡商人`, 0/1,739 FP）；`mod_store.lua` 落指前先查红字（0 误触、0 假计 `economy_spend`）、遇不可负担/阻塞槽自动分 6 格兜底扫描同币种可买槽（`STORE_SLOT_BANDS`），免费刷新成功后立即清零 `blockedSlotKeys`；新增 `solo_autoloop_wave49_scenarios.json` 4 场景 + `solo_store_scenarios.json` 4 场景（共 `36/36` 套件 `203/203` 场景双全绿）。
- **Wave 56.83（Ops Wave 48 / `ISS-2831f785` 2 体力情报闭环 + `ISS-f25af54c` GH #110 搜索灯误触与死钉黑名单 + `ISS-b206d631` GH #111 `登录好礼` 16:9 免费金光与纯付费退避 + `ISS-2f8db2ae` 解堵 + `ISS-c2cef60b` 技能遥测 + 3 端训兵轮盘 + 暴风雪 QQ 日常页签 + P0 `秘宝三选一` 1 轮退窗）**：
  - **[`ISS-2831f785` 2 体力情报死循环根治 + 2h 已验空图节奏]**：针对 `mumu2` 仅剩 2 体力（<12）点 `btn_intel_rescue_green` 后立刻切回 `loop_intel_map`、次帧弹出 `modal_get_more_header` ("获取更多体力") 未被 `sMap`/`sExit` 拦截导致假记 `dispatched=1` 并陷入每 17 轮无限重入饿死 `world_gather` 的缺陷，在 `mod_intel.lua` 抽离共享 `handleStaminaOrQueueFullModal(r)` 并置于 `sMap`/`sAct`/`sExit` 顶部：立即捕获 `modal_get_more_header`/`modal_march_queue_full_header`、回滚 `<=2` 轮内的未确认派兵计数、持久化 `intel_stamina_low_until_ts` 与 `intel_cleared_until_ts` (`1800s`)、零消费关窗并保证 `finalReason="stamina_low"`，即刻放行 `world_gather`。同时将已验纯 0 钉空图持久化周期提至 `7200s` (2h) 并在 `mod_autoloop.lua` `isIntelClearedForGather`/`canWakeIntelForGatherDeferral` 严格尊重 `intel_empty_until_ts`（Tab 3 `日常` 情报红点仍即时清锁）；重采含浅蓝加速弹窗背景的 `btn_speedup_oneclick_blue`（15/15 TP, 0/1,687 FP）根除对情报 `前往查看` 的被动误触。
  - **[`ISS-f25af54c` GH #110 搜索灯图钉误触 & `sAct` 死钉漏入 `skipCoords` 根治 + `ISS-2f8db2ae` 解堵]**：全部 16 枚 `intel_pin_*` 锚点底界封顶至搜索灯栏之上（`y2<=2520` @ 20:9 / `y2<=2160` @ 16:9 / `y2<=1080` @ 720p），收紧 `intel_pin_grey_tent`（4/4 TP, 0/1,698 FP）与重采 `intel_pin_grey_swords`（0 误触 `探照灯` 弹窗与进度条），新增 0%-FP `intel_pin_gold_tent`（2/2 TP, 0/1,700 FP）与 `intel_pin_blue_tent`（45/45 实景情报图, 0/1,657 非目标 FP）；修复 `mod_intel.lua` `sAct` 静置 5 拍仍停留在 `isIntelScreen` 时因 `st.actTicks==0` 漏将坐标写入 `st.skipCoords` 的漏洞并封顶 `<=3` 次无卡弹跳，同步解除 `mumu2` `ISS-2f8db2ae` 幸存者到达卡抢占阻塞。
  - **[`ISS-b206d631` GH #111 `mumu1` 16:9 `登录好礼` 左列免费金光 + 纯付费红点退避]**：实机诊断 `mumu1` 确认第 1 天左列 `免费` 栏有未领发光 100 钻，因旧 `btn_login_gift_*` 使用 `attach="left"` 在 16:9 上偏 320px 且无 `onEmptyVisit` 退避导致每 2.5 分钟空进 6 连环；现提取 0%-FP 图标无关金光底边 `btn_login_gift_free_glow_16x9`（`1/1 TP, 0/1,718 FP`, `attach="top_left"`, 严格限定左列 `x=160..420` 距 `US$0.99` 与 `史诗` 付费列 `>600px`），并在 `mod_daily.lua` + `mod_autoloop.lua` 接入 `daily_checkin_done` 与 `markEmptyBackoff("checkin", 1800, 3600, {1800, 3600, 7200})` 彻底阻断纯付费红点待机唤醒。
  - **[3 端背景免疫 `btn_building_radial_train` + `-50°C` 暴风雪日常页签 QQ 恢复 + P0 `秘宝三选一` 1 轮零消费退窗 + `ISS-c2cef60b` 技能产出遥测]**：重采纯蓝六边形+白头盔内部的 `btn_building_radial_train`（`capture={1440,2560}`, `attach="center"`, `x1=905` 避开 `加速`，21/21 TP 贯通 20:9/16:9/720p, 0/1,681 FP）；在 `common_nav.lua` `isQuickQueueOpen` 纳入 4 枚 0%-闭城误触日常/行项锚点并加 `mod_research.lua` 暴风雪切页兜底；无损提取 `modal_promo_mibao_3pick1_close_x`（11/11 TP, 0/1,691 FP，右上金叉 `1340,565`）接入全局打断与 `tryBackOrClose`；`mod_hero.lua` `btn_hero_skill_upgrade_blue` 改为 `afterMs=0` 落指即刻发 `hero_skill_up` 再休眠 `delay+420`；新增 `solo_autoloop_wave48_scenarios.json` 9 项确定性回归场景（共 `35/35` 套件 `195/195` 场景双全绿）。
- **Wave 56.82（Ops Wave 47 / `ISS-9c1243ea` GH #107 + `ISS-eb0f7db6` GH #108 同轮自旋根治 + 快捷队列三端关/开加固 + `furnace_climb` 边缘手势修复 + `regular_events` 720p 标签栏横滑修正）**：
  - **[`ISS-9c1243ea` + `ISS-eb0f7db6` `INTRA_ROUND_SPIN_LOOP` 彻底根除]**：根因系快捷队列展开且 `hud_world_btn` 单帧闪烁漏检时，`autoloop_hub` 将 `checkCitySubscreen` 误置为 `true` 并遍历 45+ 个子界面谓词，每个谓词重复调用 `nav.isOnCityOrWorldHud → isInCity → isQuickQueueOpen` 引发单轮 124–141 次 `find_hit`（`hud_btn_explore`×41–47 + QQ 锚点×41–47）。现于 `common_nav.lua` 增加挂在 `rt` 实例上的零全局同轮缓存 `r._navRoundCache`（按 `(r._round, _G.GM_HIT_COUNT)` 自动失效，100% Clean-VM）、让 `M.isOnCityOrWorldHud` 在快捷队列展开时返回 `true`，并在 `mod_autoloop.lua` `autoloop_hub` 对 `quickQueueOpen` 首行短路直接走关闭链路，单轮 `find_hit` 压降至 `<=4` 次（`hud_world_btn` 同步由 7–10 次/轮压至 1 次/轮）。
  - **[跨三分辨率快捷队列关闭升级 + 主城 QQ 展开态硬禁 `key:back`]**：`nav.closeQuickQueue` 新增基于 6 枚不透明 QQ 标签/抽屉锚点实测偏移的 `<` 句柄精准推导（20:9 `(926,1489)`、16:9 `(926,1100)`、720p `(463,550)`），补齐 16:9/720p 原先偏低 70px/35px 的固定回退坐标，并支持 4 级升级关闭（居中点→内上90ms→内下100ms→左滑收起 + 1.5s 静置 + 末次复试）；`tryBackOrClose` 与 `autoloop_hub` 在主城底栏可见的真实 QQ 展开态下**严禁**降级到 `(640,520)` 或 `key:back`（杜绝主城触发 `"确认退出游戏吗？"` 退出循环）。
  - **[`furnace_climb` / `quick_troops` / `research` 避开 Android 左侧边缘手势]**：新增跨三分辨率 `nav.tapQuickQueueEdgeFallback`（`x=38..46` @ 1440w / `19..23` @ 720w 严格避开 Android/MIUI `0..24px` 左侧返回手势禁区；20:9 `y=1490` / 16:9 `y=1100` / 720p `y=550`），并将 `hud_quick_queue_tab_snow` `tapOffset` 调至 `{-5,-10}`；`loop_furnace_open` `phase 2` 仅在确实存在建筑轮盘 (`hasAnyBuildUi`) 时才点 `(640,520)`，否则直接 90ms 重试打开快捷队列（修复 `phone_face` R44–R47 空访）。
  - **[`regular_events` 720p/16:9 标签栏横滑 Y 坐标修正 + 历史审计确认]**：修复 `shared_event_claim.lua` 将 `r.swipe` 硬编码 `y=420`（720p 落于 `y=210` 海报区，偏离真实顶栏 `y=141` 整整 70px，致 `mumu2 2005` 标签栏未滚动并乒乓重访 `x=620/421`），改为优先使用实测 `state.lastTabBarY` 并按 20:9(`410`)/16:9(`282`)/720p(`141`) 精确映射，同时将 `hasVisitedTab` 容差修正为全局 1440 缩放 `r.getScale()`；审计确认 `ISS-c2c5b174`（采集/情报体力死锁）与 `ISS-59dbc071`（720p 幸存者抵达卡）已在实机 `mumu2_20261208_101838_93ba` 完整封口；新增 `solo_autoloop_wave47_scenarios.json` 6 项确定性回归场景（共 `34/34` 套件 `186/186` 场景双全绿）。
- **Wave 56.81（Ops Wave 46 / `N_store` 切页+煤炭兑换 + `daily_missions` 成长解遮蔽与 `一键领取` + `hero` `KM` 遮挡左翻回退 + `arena>explore` 消歧 + `quick_troops` 收兵节拍 + `research` `ISS-cb5fe970`）**：
  - **[`N_store` `神秘商店 → 游荡商人` 自动切页 + 煤炭资源安全兑换]**：针对 Lv.15+ 主城 `商店` 默认落入 Tab 1 `神秘商店` 导致 `store_non_vendor_abort`（`phone d197`），从 `w46_phone_store.png` 与 `w46_phone_store_vendor.png` 无损提取 0%-FP `store_tab_vendor_inactive`（1/1 TP, 0/1,590 FP，零误触激活态/`竞技商店`/`VIP商店`/720p HUD）及 `store_vendor_price_coal_safe`（命中全部 3 个煤炭槽 `134K`/`40,000`/`100K`, 0/1,590 FP, 0 钻石/红字误触）；`mod_store.lua` 生产与单测 `sEnter` 均支持 `<=2` 次平滑切页，`SAFE_RESOURCE_SLOT_ANCHORS` 按槽精确绑定 `resource.meat`/`resource.coal` 的 `r.canSpend`+`r.commitSpend` 门禁，`mod_autoloop.lua` 支持在 `神秘商店` 跨切片直接接管切页。
  - **[`daily_missions` 成长页签解遮蔽 + 绿底 `一键领取`]**：修复 `mumu2 653c` 中点击 `成长任务` 切页后因共享蓝顶栏 `missions_header_daily` 仍命中导致 `onDailyTab` 持续为真、遮蔽成长任务领奖器的缺陷；无损提取三端 0%-FP 绿底 `一键领取` `btn_missions_claim_all_green`（2/2 TP 覆盖 1440p+720p, 0/1,578 FP，零误触竞技场 `免费刷新` 与 P0 `雇佣队列 / 试用15分钟`），并放宽 `missions_tab_daily_active` `x1: 1009→760`（14/14 TP 统一覆盖 2/3 标签布局, 0/1,577 FP），回退探测坐标修正为 `(590, 2635)`。
  - **[`hero` `KM` 遮挡左箭头回退 (`hero_detail_prev_arrow`) + 3 标签 `装备` 红点识别]**：针对 `phone 4547` 右侧 `KM` 悬浮球遮挡 `hero_detail_next_arrow` 致 `browsed=0` 空退，无损提取三分辨率 0%-FP 左侧 `<` 箭头 `hero_detail_prev_arrow`（23/23 TP 贯通 20:9/16:9/720p, 0/1,568 FP）及 `hero_detail_tab_equip_red_3tab`（1/1 TP, 0/1,590 FP）；`mod_hero.lua` `sDetail` 遇 `>` 不可见时自动降级 `<` 并锁定单趟 `st.browseDir` 严防 `>`/`<` 乒乓往返，同时清晰记录 `hero_detail_equip_red_seen`（交由 `mod_hero_equip` 专责处理）。
  - **[`arena>explore` 防御性消歧 + `explore_hub` 双冷却快退 + `quick_troops` 收兵节拍 + `research` `ISS-cb5fe970`]**：`mod_autoloop.lua` 将 `onArenaSubscreen` (`arena_resume`) 提前至 `onTeamSetup` (`explore_resume`) 之前并加 `not onArenaScreenQuick and not onArenaSubscreen` 护栏；`mod_exploration.lua` `sHub` 在挂机箱与持久化战败双冷却同时生效时首拍即发 `explore_cooldown_skip`→`explore_done` 退出；`mod_city_ops.lua` 为 `quick_queue_troop_done_check` 增补「收兵→`650ms` 缓冲→最多 3 次点选开轮盘」节拍；`mod_research.lua` 将 `quick_queue_cached` 的 `onBusy` 冷却封顶 `<=600s` 并置 `st.wasBusy=true`（保留真实 3600s 前置缓存），避免 Builder 1 完工后饿死科研 45 分钟（+8 项单测场景，共 `33/33` 套件 `180/180` 场景在 `entry.lua` 与 `candidate/script.lua` 双全绿）。
- **Wave 56.80（Ops Wave 45 / 16:9+720p 遗留闭环 + `ISS-a876392d`/`ISS-2605e41d`/`ISS-6e563a29` + `N_rank`/`N_truck` + `ESC-68`）**：
  - **[`lighthouse_intel` 16:9 与高阶图钉全覆盖 + `ISS-6e563a29` 防死锁]**：实机 `mumu1_10_intel_map.png` 捕获并提取 5 枚 0%-FP 16:9/高阶情报图钉（`intel_pin_gold_skull` 火焰金骷髅、`intel_pin_purple_skull` 紫骷髅、`intel_pin_blue_swords` 蓝双剑、`intel_pin_blue_skull_16x9`、`intel_pin_green_skull_16x9`）优先接入 `mod_intel.lua` `PIN_DISPATCH_ORDER`，根治 16:9 满图 8 钉漏扫误判 `allPinsCleared` 问题；真 0 钉已验空图持久化 `3600s` 并上报 `intel_all_claimed`。同时对齐 `intel` `onQueueFull` 持久化冷却至 `march_queue_full_until_ts`（杜绝残留 1500s 旧冷却），并在 `shortage_wake`/`fairness`/`priority_2e` 增补 `canWakeIntelForGatherDeferral`：当 `world_gather` 因 `intel_cleared_until_ts` 未置位被延迟而 `intel` 仅卡在通用旧冷却时，即刻清旧冷却并派发 `intel` 完成体力任务后无缝放行 `world_gather`，根除 `ISS-6e563a29` 双双饿死 15 轮的死锁。
  - **[`ISS-a876392d` / `ISS-2605e41d` 快捷队列日常清扫防竞态与竞技场 `5/5` 复位直通]**：在 `loop_qq_daily_enter` 增补 3 拍暴风雪标签遮挡缓冲、在 `loop_qq_daily_act` 增补 4 拍抽屉滑入动画缓冲（根治 `mumu1 054141`/`mumu2 051645` 首拍即退并毒化 `1800s` 冷却的问题），放宽 16:9 无红点 `hud_quick_queue_tab`/`_snow` `y1=1360`；当 Tab 3 `日常` 出现实景 `quick_queue_arena_go_red` (`挑战次数5/5`) 时主动清除跨日旧 `emptyLock("arena")`（配 600s 防抖锁）直通免费竞技场。
  - **[`N_rank` 三分辨率红心 / 原生 720p 他人档案与竞技场 16:9/720p 加固]**：重采无背景 `rank_other_profile_heart_btn`（`capture={1440,2560}`, 贯通 20:9/16:9/720p, 0% FP）并新增原生 720p `rank_other_profile_bottom_bar_720p` (`issue_3cfda4689d.png`) 与 `arena_screen_header_720p` (`issue_a093d07f6c.png`)；修复 `isArenaScreen` 不再被 `explore_hub_header` `探险` 前缀抑制，`modal_alliance_switch_close_x` 排除 `inSubscreen`/`modal_arena_list_header` 防 16:9 竞技场选敌被误关，`explore_battle_defeat_return_city` 排除领主/排行档案防误触；`mod_player.lua` 新增 `player_btn_rank_bottom` 与抗霜冻头像兜底。
  - **[`N_truck` 非 SSR 确认弹窗、完成货车领奖与 `ISS-ef6f80b0`/`ISS-2a6c1aa0` 联盟红包加固]**：提取 `truck_btn_confirm_depart_blue`（仅点右蓝 `确定`）与 `truck_slot_reward_chest` 自动收奖；为 `mod_daily.registerRedPacketFlow` 增补 `350ms` 休眠与 10 拍聊天滑入缓冲、`btn_chat_close_x` 闭页、`red_packet_done` 与 `600→1200→1800s` 空访退避；叠加 `qq_daily` 挂机箱直通 `sExploreEnter`、`chief_order_standby`、`daily_alliance_wait` 慢载缓冲与 `ESC-68` 双全绿（`33/33` 套件 `172/172` 场景）。
- **Wave 56.79（Ops Wave 44 / P0 `ISS-3ad1173b` + P1 `ISS-ca2c20a3` + `ISS-a715c8c2` + `ISS-85253521` + `ISS-0f8fdb46`）**：
  - **[P0 `ISS-3ad1173b` / `hsqsl#102`] 浮动主城气泡付费栏禁区护盾与安全平移**：在 `common_nav.lua` 新增 `isCityBubbleInHudExclusionZone`/`findSafeCityBubble`/`tapSafeCityBubble`，全面排除右上两列活动/付费栏（`x >= 0.67*W, y <= 0.44*H` 覆盖 `超值活动`/`登录好礼`/`首充`/`秘宝二选一`/`常规活动`/`钓鱼锦标赛` 等）、顶栏钻石/商城、底栏与左右边缘并叠加内嵌 Wave 60 `ESC-65` `rt.isInHudPaidRail`；`mod_hospital.lua` 遇医务所伤兵气泡位于付费栏内时拒绝点击，改由中区安全雪地向左下平移最多 2 次拉出医务所后再治疗，仍遮挡则 0 误触退避；同步保护 `mod_accel_ops.lua` 与 `mod_city_ops.lua` 所有浮动气泡。
  - **[`ISS-ca2c20a3` / `hsqsl#98`] 左侧快捷队列统一红点闭环与 16:9 日常红点清扫**：新增 6 枚 0%-FP 锚点（16:9/720p `quick_queue_tab_daily_active_16x9`、三分辨率抗 `-69.9°C` 暴风雪 `quick_queue_tab_daily_red`、`quick_queue_daily_row_go_red`、`quick_queue_daily_recruit_icon`、`quick_queue_daily_intel_icon`、`quick_queue_daily_alliance_icon`），放宽 `btn_qq_daily_todo_claim_green` (`y1: 1280→1000` 修复 16:9 Row 2 `探险挂机收益` 1px 裁切！) 与 `quick_queue_arena_go_red` (`y1: 1000→940`)；在 `mod_autoloop.lua` 新增 `inspectOpenQuickQueueHandoff`（Tab 1 忙态不关栏直接交接至 `troops`/`research`/`furnace` 或 Tab 3 `日常`）与 `loop_qq_daily_enter/act` 零消费日常红点清扫（1 键领免费绿勾并安全转交免费竞技场/招募/情报/捐献），彻底根除 2 拍开→关空转。
  - **[`ISS-a715c8c2` / `hsqsl#100`] 邮件无变红点退避与持久化队列忙锁根治跨切片宏循环**：`mod_daily.lua` 在回城后若 `signal_hud_mail_badge` 仍未消失且未切页则发 `daily_mail_badge_unchanged` 并触发 `600→1200→2400s` 持久化退避；`furnace`（策略禁建筑加速时写 480s `construction_busy_until_ts`）、`troops`（300s `troops_busy_until_ts`）与 `research`（300s `research_busy_until_ts`）全部持久化忙锁并纳入 `autoloop_hub` 与 `autoloop_standby_wake` 守卫（策略禁建筑加速时永不在待机保底强行唤醒升炉）。
  - **[`ISS-85253521` / `hsqsl#103`] 科研树触底检测根除三拍重复滑动循环**：`mod_research.lua` 在每次垂直滑屏前快照可见 `research_node_unmaxed` 坐标，滑后若所有可见坐标位移 `<= 28px`（如 `mumu1` 经济页 `铁矿产量I` `(789,1502)` 触底回弹）即刻发射 `research_scroll_bottom_reached` 并直接切至下一页，同时新增跨滚动同点去重（`research_duplicate_node_skipped`）与战斗标签 X 左移至 `1130` 增厚顶栏钻石 `+` 安全净距。
  - **[`ISS-0f8fdb46` / `hsqsl#99`] 野外「体力任务优先、长耗时采集后置」调度编排**：`mod_intel.lua` 在情报清零（`all_pins_cleared` 1500s）、体力耗尽（`stamina_depleted` 1800s）或未解锁（3600s）时持久化 `intel_cleared_until_ts`，并在命中 `maxTasks` 仍有潜在任务时发 `hasMorePotential`；`mod_autoloop.lua` 统一在 `shortage_wake`、`fairness`、`priority_2e` 与 `autoloop_standby_wake` 执行 `prioritizeStaminaBeforeGather`（默认 `true`），体力任务未清前优先派发 `intel` 并延迟长耗时采集，清空/耗尽体力后立即无缝放行 `world_gather`（新增 `solo_autoloop_wave44` 6 场景 + `solo_research` 1 场景，**33/33 套件 167/167 场景全绿**）。
- **Wave 56.78（Ops Wave 43 / Phase 2 叶子模块扩张 `34/39 → 36/39` = 92.3% — 新增 `N_rank` + `N_truck`）**：
  - **新增 `N_rank`（`modules/whiteout/mod_rank.lua` · 排行榜每日免费点赞）**：由 Lead `phone` Lv.15（`1440×3200`, `wave43_01_live_hud.png`, `wave43_rank_01..05.png`）实机捕获无损帧并提取 `M.RANK` 9 枚跨分辨率锚点（含抗 `-50°C/-70°C` 暴风雪霜冻的三分辨率 `rank_hud_chief_avatar_frost`、跨区无关 `个人实力`/`大熔炉等级` 盾牌顶与榜一金章 `rank_sublist_screen_marker`、区别自己与他人的 `rank_other_profile_bottom_bar` 及 1 步直退主城的 `rank_btn_close_x`）；经 `{ commit = true }` + `captureEvidence("rank_before_commit")` 安全点击榜一 `playerotherpanel` 红心点赞，P0 硬隔离相邻 `赠礼` (`[1105..1235, 1515..1680]`) 与 `BtnReName`，`rt.persist` 持久化 `>=12h` (`43200s`) 每日冷却并配套 5 场景 `solo_rank_scenarios.json`。
  - **新增 `N_truck`（`modules/whiteout/mod_truck.lua` · 商队护送 / 雪原商路 / 镖车）**：经 `sprite_locate_and_anchor` 与无损实机帧（`wave43_truck_01..05.png`）确认主城右下装甲雪地货车入口 `main_icon_2426001` (`LobbyCenterTruckEscortItem`)，提取 `M.TRUCK` 6 枚跨分辨率锚点；主城 HUD 自门控（低本无图标即发 `truck_not_open` 4h 退避、0 浪费点击），入页后可领免费到达奖或点道路闲置绿 `+` (`truck_slot_plus_green`) 打开出发窗，仅点击免费蓝 `护送` (`truck_btn_depart_blue`, `{ commit = true }`, `truck_dispatched`)；**P0 永久硬禁 `BtnRefresh` (`[1100..1340, 1100..1410]` 券/钻刷新)** 与 `他人货车`/`仇敌货车` 页签，满槽运行自动写 `1h` 冷却 (`truck_locked`) 并配套 5 场景 `solo_truck_scenarios.json`（总计 `32/32` 套件 `160/160` 场景全绿）。
- **Wave 56.77（Ops Wave 42 / P1 `ISS-bac21c24` + P1 `ISS-fce37b84` + `<85%` `world_gather` & `research:tab1`）**：
  - **P1 `ISS-bac21c24`（`hsqsl#87` `regular_events` 16:9 付费页签 5 分钟重入根治 + 声明式策略接入）**：经 `module_conditions_set` 在 `gmide.conditions.json` 更新 `regular_events`（`cooldownSec: 180 → 1800s / 30m`，`policyHash: 592b96b46b647b2c`，原样保留全部 11 项既有运营覆盖）；在 `mod_daily.lua` 新增 `readRegularEventsPolicy`、`rt.shouldRun("regular_events")`、`rt.getModuleParam` 与 `rt.markModuleCondition`，领奖后写 `>=1800s` 检查冷却、无免费可领或触发付费/耗钻页签盾（新增 `hazard_turntable_paid_spin_yellow` + `btn_buy_use_yellow`）即刻零消费退出（`paid_tab_policy_denied`）并持久化 `>=3600s`（`3600→5400→7200s`）退避至 `cond_cd:regular_events` + `al_eu_events` + `event_hub_paid_or_empty_until_ts`，同时在 `mod_autoloop.lua` 与 `mod_ranked_events.lua` 联动门控，彻底根治 `mumu1` `events` 退避 5 分钟后由 `ranked_events` 再次踩入同一 `signal_hud_events_regular_red_16x9` 付费页签的空访问题。
  - **P1 `ISS-fce37b84`（`hsqsl#85` `mumu2` 720p `daily_missions` 空访治理）**：为 `registerMissionsFlow` 增加 `dailyFadeSettleTicks`（首拍淡入等待）、`growthSwitchSettleTicks`（修复 `001618` r8→r9 切 `成长任务` 后 `missions_header_daily` 残留 1 帧提前退出）、空日常单次探测相邻 `成长任务` 标签（`missions_tab_growth_probe`）及 `sEnter` 2 拍 720p 闪烁容错；将 `EMPTY_BACKOFF_SCHEDULE.missions` 由 `{300,600,1200}` 升级至 `{1800,3600,7200}` 并同步 `cond_cd:daily_missions`（领奖即清零），避免未标定活跃度宝箱常亮红点引起的高频空访。
  - **`world_gather` 720p 可靠性修复（`mumu2 005318_72ad` + `114507_b83e`）**：从 `720×1280` 无损帧提取 `world_btn_search_magnifier_720p`（`capture={720,1280}`, `attach="bottom_left"`, `strictRegion=true`，全量 1,404 图 **13/13 TP 覆盖三分辨率、0/1,391 = 0.00% FP**）；在 `mod_gather.lua` 新增入图前 `queue_full` 忙态判断、主城 `hud_world_btn` 2 拍防闪烁重试（根治 `114507` 首拍即退）、野外首现 `hud_city_btn` 1 拍动画缓冲与 `loop_gather_search` 1 次自动重开放大镜（`world_gather_reopen_search`，根治 `005318` 首点丢失）。
  - **`research:tab1` 灰锁归类与保锁修复（`mumu1 113324`/`113701`/`235906`）**：停止在 `mod_autoloop.lua` 城建刚开建（`cityUpgradesStarted`、Builder 1 转忙）时误删 `research_prereq_locked_until_ts_v2` 与 `research_tab_locked_until_v1_*`（仍由 `mod_research.lua` 在 Builder 1 空闲/开研时自动清零），延长忙态分标签缓存至 `3600s`（含满锁 Tab 2），并对 `candidates==0` 且已视觉验证 `btn_research_prereq_goto_blue`（`locked>=1`, `greySeen>=1`）的纯灰锁页签发射 `research_tab_skipped` 归类合法 `busy_lock`（`solo_autoloop_wave42` 9 场景回归，`30/30` 套件 `150/150` 全绿）。
- **Wave 56.76（Ops Wave 41 / P0/P1 `ISS-df6635c9` + P1 `ISS-a9331f6c` + Wave 54 `<100%` `furnace`/`troops`/`research` + P0 `modal_upgrade_close_x` & `ESC-50` 护盾）**：
  - **P0/P1 `ISS-df6635c9`（`hsqsl#82` `mumu1` `loop_survivors_assign` `CROSS_SLICE_MACRO_LOOP` + P0 `loop_survivors_exit` 右侧 `首充` 付费栏穿透根治）**：旧版 `sAssign` 每趟固定盲点 1 次说明提示 + 第 1 页 5 行×2 次（顶 4 行全满灰 `+`，底行 `铁矿厂` 被底栏 `状态` 半裁切无法生效）+ 翻页后 3 行×2 次 = 19 轮耗时超 20s，叠加 `autoloop_standby_wake` 提前唤醒导致切片在第 51 轮翻页处截断并跨 3 切片重复循环（94.4% 重合）；且 `loop_survivors_exit` 原使用最多 2 次硬编码右缘关 `×` 点击 `(1372*s, my-314*s)`（16:9 落点 `(1372,706)` 正压主城 HUD `首充` 图标 `x=1270..1400, y=625..755`），面板首拍开始退场时第 2 拍直接穿透点开 `首次充值赠送 娜塔莉亚 SSR`。现：① 从无损 `1440×2560` 提取 0%-FP 蓝色可分配 `+` 锚点 `survivors_assign_plus_blue`（`x=1215..1375, y=1180..2265`, `capture={1440,2560}`, `attach="center"`, `sim=91, minScore=0.96, strictRegion=true`，全量 1,290 图 **9/9 TP, 0/567 HUD FP**）；`sAssign` 仅点击真实蓝 `+`（每行封顶 `<=4` 次、总点击 `<=10` 次、总轮次 `<=14` 轮，首访提示 `survivors_intro_dismissed` 持久化一次性关闭）；② **P0 彻底移除 `loop_survivors_exit` 右缘裸点**，改为首选安全硬件 `r.key("back", { afterMs = delay + 650 })`（`st.exitTicks <= 2` 及 `>= 4`），仅在第 3 拍兜底点击顶部居中暗遮罩 `(720*s, 120*s)`（严禁 `x > 1100`）并加 `exitTicks < 6` 上限；③ `mod_autoloop.lua` `onNoVacancy` 同步写 `setEmptyUntil("survivors", os.time() + 900)`（抵达卡片与城建升级自动清零）彻底阻断 `autoloop_standby_wake` 满岗重复唤醒。
  - **P1 `ISS-a9331f6c`（`hsqsl#83` `modal_march_queue_full_header` / `intel_march_queue_full_exit` `CROSS_SLICE_MACRO_LOOP` 根治）**：定位双根因——① `mod_intel.lua` 遇行军队列满时硬编码 `120s` 冷却（短于 ~140s 监控切片间隔导致跨切片 93.3% 重复循环，且在 `mumu1` C2 R50 倒灌覆盖 `world_gather` 已写的 `480s` 锁），同时误置 `staminaLow=true` 且未设置 `exitReason="march_queue_full"` 与 `onQueueFull` 回调；② `mod_autoloop.lua` 主城 Priority 2e `intel` 派发分支遗漏 `not marchQueueFullLocked` 守卫（`phone` C1 R65 与 `mumu1` C2 R41 在采集刚触 `480s` 队列满锁后仍直派 `intel`），且 `guide` `intel_handoff` / `march_queue_full` 亦未对齐 `>=480s`。现已全链路统一：`mod_intel.lua` 改用策略感知 `math.max(480, world_gather.cooldownSec)` 不缩短持久化 `march_queue_full_until_ts`、明确上报 `reason="march_queue_full"` (`staminaLow=false`, `marchQueueFull=true`) 归类合法 `busy_lock`、在 `sMap` 领完免费 `✓` 图钉后若处于队列满冷却即刻跳出不派兵，并立即触发 `onQueueFull` 联动锁定 `intel` + `gather`；`mod_autoloop.lua` 在 Priority 2e `intel` 派发与 `guide` `intel_handoff` 严守 `not marchQueueFullLocked` 并统一 `guide` 队列满退避至 `>=480s`。
  - **Wave 54 `<100%` `furnace` / `troops` / `research` 暴风雪与快捷队列三连修**：提取 0%-FP `-50°C` 暴风雪快捷队列红点 `hud_quick_queue_tab_blizzard_red`（命中 `phone 7974` 与 `mumu2` `-49.9°C` 暴风雪）及抗霜冻右侧 `城镇` 激活态 `quick_queue_tab_city_active_frost`（`x>=169` 避开 `x<100` 左缘冰霜滤镜，全量 1,290 图 **26/26 TP, 0 FP**）；`common_nav.lua` 新增 `markQuickQueueUnlocked`/`isQuickQueueKnownUnlocked`（`qq_unlocked=1` 持久化，彻底杜绝 Lv.7+ 账号在暴风雪下错走 Pre-QQ 盲点科研所 `furnace_not_centered_yield`）、`isQuickQueueCityTabActive` 与锚点相对 `trySwitchQuickQueueToCityTab`（修复 `mumu2 e66a`/`phone c09f`/`phone d3ad` `日常` 页切回超时）；`mod_city_ops.lua` 分离 `troops` `st.openTries` 与 `st.ticks` 并补左边缘回退消除 `mumu2 9cf0` `qq_absent` 与 `phone dedf/8355` `orient_timeout`；`mod_research.lua` 新增自动失效分标签前置锁缓存 `research_tab_locked_until_v1_<tab>`（Builder 1 空闲/开研/城建升级即刻清零，跳过纯灰锁标签时发射 `research_tab_skipped`）；修复 `mod_autoloop.lua` `allowFurnaceClimb=false` 布尔判空缺陷（`solo_intel` 10 场景 + `solo_autoloop_wave41` 10 场景，`29/29` 套件 `141/141` 场景全绿）。
  - **P0 安全护盾双重加固（`modal_upgrade_close_x` + Wave 54 `ESC-50`）**：重构 `modal_upgrade_close_x`（旧版仅 5 个泛化淡蓝点且无白 `×` 与 `strictRegion`，在 `mumu2 039a` `(659,335)`/`(688,287)`、`mumu2 9024` `(699,309)` 及 `phone` `(1391,931)`/`(1402,884)` 右侧付费/活动栏频发误触），新版包含清晰白 `×` 笔画 (`0xC5DCFF`)、钢蓝标题栏与浅蓝正文底边 (`0xDAE6F7`)、`sim=91`/`minScore=0.95`/`strictRegion=true`/`capture={1440,3200}`，全量 1,290 图（含 567 张 HUD 帧）命中 80 张真实升级/科研/加速/满队列弹窗且 **0/567 = 0.00% HUD/付费栏误触**；同时通过 `skill_build_package(channel="candidate")` 打包内嵌 Wave 54 `ESC-50` `gmRuntime.lua` `rt.tapAnchor` 惰性 HUD 探针双保险。
- **Wave 56.75（Ops Wave 40 / `ISS-8e0197bd` + `ISS-e0b3a299` + `ISS-0733aebd` — 领主指令 `>=3600s` 声明式门控 + 联盟无红点/仓库收敛与待机守卫 + 720p 主线引导联盟科技零弹跳与持久化退避）**：
  - **`ISS-8e0197bd`（`hsqsl#79` `chief_orders` 145/169 空访根治）**：经 `module_conditions_set` 在 `gmide.conditions.json` 新增 `chief_orders`（`enabled=true`, `cooldownSec=3600`，`policyHash: fcd8520f61bf1b55`，100% 原样保留全部 L0 Wave 51 覆盖）；`mod_city_ops.lua` 移除无红点 `hud_btn_chief_orders` 回退点击，入口强检 `rt.shouldRun("chief_orders", { anyAnchors = { "hud_btn_chief_orders_red" } })`，空访/全冷却/未解锁持久化 `>=3600s` (`3600→7200→14400s`) 且成功颁布后持久化 `3600s` `cond_cd:chief_orders`，新增 5 场景 `solo_chief_orders_scenarios.json` 覆盖正向、无红点零点击、空书架持久化、施工忙跳过加速建造及零钻中止。
  - **`ISS-e0b3a299`（`hsqsl#75` `alliance` 无红点连进 15+ 轮与待机误唤醒根治）**：定位双根因——① `mod_alliance.hasAnyDueSubflow` 遗漏检查旧键 `alliance_warehouse_ts` 且 16:9/720p 未命中 `btn_alliance_territory_tile` 时未收敛写 `cond_cd:alliance.territory_warehouse` 导致 `whDue` 永真；② `hasAnyDueSubflow` 未在首行拦截 `cond_cd:alliance_pipeline` (`1800s` `gated_standby`)、允许无红点 `chest`/`help` 周期探测，且 `autoloop_standby_wake` 未校验 `cond_cd:*` 导致 `mumu1` 在 `gated_standby` 仅 6 轮后被再次唤醒。现已全面收敛 `getWarehouseCooldownRemaining` + `tile_unavailable` 12h 冷却 + 首行拦截 `alliance_pipeline` 冷却 + `onGatedStandby` 与 `autoloop_standby_wake` 通用 `isPolicyCooldownActive` 守卫（100% 保留 L0 `alliance.tech_donate` `minDonationsToEnter=20` / `refillCooldownSec=21600`，+3 项 `solo_alliance` Wave 40 回归）。
  - **`ISS-0733aebd`（`hsqsl#78` `mumu2` 720p `guide` `INEFFECTIVE_VISIT_LOOP` 根治）**：在 `mod_guide.lua` 新增 Priority `3b4` 识别 `nav.isAllianceTechScreen` (`alliance_tech_screen_header*`)，联盟科技冷却时首拍即刻 `<` 退出并写 `alliance_tech_cooldown_yield`（`600→1200→1800s` + `cond_cd:guide_progression`，0 停滞弹跳），就绪时无损交接 `alliance_tech_handoff`；同时根除 `mod_autoloop.lua` 中 `daily_mail_claimed`（策略禁加速时 `newSpeedupsHarvested` 未校验 `canSpend`）与 `missionsClaimed` 跨切片误清 `guide` 空访锁与连击（`streak 2→1`）的根因（+ `solo_guide` 2 场景 & `solo_autoloop_wave40` 3 项全链路待机/持久化回归，`28/28` 套件 `130/130` 场景全绿）。
- **Wave 56.74（Ops Wave 39 / `ISS-c58e484d` 3 标签页英雄 `hero:skills` 循环根治 + L0 Wave 51 运营策略 `d41f386e2481422a` 全链路接入）**：
  - **`ISS-c58e484d`（`phone 1440×3200` 3 标签页 `hero:skills` `INEFFECTIVE_SUBFLOW_LOOP` 根治）**：根因是 Wave 56.39 仅放宽了非激活态 `hero_detail_tab_skill_red`（`x1=850`），遗漏了激活态 `hero_detail_tab_skill_active_red`（仍锁 `x=[1329,1421]` 且右侧偏移 `21|26|0x224267` 在 3 标签页中段被 `装备` 标签占据），导致 `phone` 进入中段 `技能` 页后永远判无红点立即退回 `属性` 形成 0 升级空循环。现通过 `anchor_extract` 提取 8 点无文字干扰白底激活标签+顶白高光+深蓝天幕+红点锚点 `hero_detail_tab_skill_active_red_3tab`（`region={760,2974,975,3130}`, `capture={1440,3200}`, `attach="bottom"`, `sim=91`, `minScore=0.95`, `strictRegion=true`，0 像素落于 `装备` 标签，2/2 TP score=1.00，Tier 2 全量 1,137 张三分辨率语料 **0/1,137 = 0.00% FP**）；同步在 `mod_hero.lua` 新增 `rt.persist` 空技能页指数退避 `hero_skills_empty_until_ts`（`1800→3600→7200s`，升级即清零）、全路径成对 `rt.enterSubflow`/`rt.exitSubflow("hero:skills", { outcome = "effective" | "busy" })`、`wave5674_hero_skills_migrated` 一次性清旧空退避与 6 场景 `solo_hero_scenarios.json`。
  - **L0 Wave 51 运营策略全链路接入（`gmide.conditions.json` 100% 原样保留，L0 `63d0fe46a28c1368` / Wave 52 实时编译 `d41f386e2481422a`，`needsRebuild=false / in_sync`）**：`mod_exploration.lua` + `mod_autoloop.lua` 统一经 `modExplore.readExplorePolicy` 接入 `cooldownSec=900`、`idleChestMinHours=6`（`21600s`）与 `allowStagePush`（+ 4 场景 `solo_exploration_scenarios.json`）；`mod_gather.lua` + `mod_autoloop.lua` 接入 `world_gather.cooldownSec=300` 覆盖满队列/忙态/常规派发（+ `solo_gather` 300s 回归）；`mod_hero.lua` + `mod_autoloop.lua` 接入 `hero_hall_and_recruit.cooldownSec=600` 与 `params.minKeysToRecruit=1`；`mod_alliance.lua` 接入 `alliance.tech_donate` `minDonationsToEnter=20` / `refillCooldownSec=21600`（6h）与 `chest`/`help` 动态策略冷却（+ 2 项 `solo_alliance` Wave 51 回归）。
- **Wave 56.73（Ops Wave 38 / `ISS-85b2b1a2` + `ISS-db1e1385` + `ISS-bf9d4650` — 720p `modal_get_more_header` 误触根治 + 三端研究 Tab 1 反饿死 + 情报加高卡回退修复）**：
  - **`ISS-85b2b1a2`（`modal_get_more_header` 720p/16:9/20:9 弹窗误触根治）**：旧版 `modal_get_more_header` 仅含 1 个白字点与泛化蓝条色且纵向延至 `y2=744`，导致 720p 科研详情弹窗（`y=197..203`）、16:9 科研详情（`y=392..403`）、720p 联盟弹窗（`y=194`）及 20:9/720p `单次伤害成就`（`y=698`/`153`）误判触发 `ZERO_SPEND_MODAL_HAZARD_TAP`（实测 0 钻消耗）。现从三分辨率无损真样本重提 12 点高对比度签名：覆盖 `获取更多` 四字全部 6 处纯白 `0xFFFFFF` 笔画、2 处字间蓝缝（`-68|10`、`64|0`）、2 处四字外侧纯蓝边界（`±162|0`，排斥 5–6 字标题）及左侧纯蓝栏位（`-540|0`，正面击穿科研详情左上 `(!)` 信息图标），配合显式 `capture={1440,3200}`、`attach="center"`、`strictRegion=true`、`sim=91` 与紧致纵向搜索区 `region={145,540,915,720}`（映射 16:9 `220..400` / 720p `110..200`，兼容全部点位落于区域内）；Tier 2 全量 1,132 张三分辨率语料验证 **15/15 TP (100.00%)、0/1,117 FP (0.00%)**。
  - **`ISS-db1e1385`（研究 Tab 1 饿死根治）**：重构 56px 紧凑无图标遮挡 `research_node_unmaxed`（35/35 TP, 0% FP）、顶带 `y1=560`、版本化 `research_maxed_nodes_v2`（1800s TTL）/ `research_prereq_locked_until_ts_v2` + `wave5673_research_intel_migrated` 一次性清旧锁与 `soloModule="research"` 6 场景回归。
  - **`ISS-bf9d4650`（情报 `intel_goto_view` 漏斗加固）**：加宽 `btn_intel_goto_view_blue` 至 `y2=2400` 适配加高蓝骷髅卡，并将 `modal_intel_card_header_720p` 回退点击改为水平居中多高度（`2140→2255→2088`）消除右漂。
- **Wave 56.71（Ops Wave 36 / `ISS-fa713592` (`hsqsl#48`) + `ISS-d63726f2` (`hsqsl#51`) + `ISS-60c8c1e2` + `ISS-f88b9c42` + P0 `modal_alliance_switch_close_x` 野外零消费护盾）**：
  - **P0 `modal_alliance_switch_close_x` 野外付费栏零误触根治**：重提 `modal_alliance_switch_close_x` 至蓝底 `温馨提示` 顶栏 + 顶栏外深蓝暗遮罩 + 浅蓝卡面，收紧短位移 `tapOffset={447,-39}` 直落右上 `×`（全量 828 图 **3/3 TP, 0/825 = 0.00% FP**），全仓所有调用点严格排除主城/野外 HUD；并在 `common_nav.dismissModalCloseX` 新增顶层防御护栏，若主城/野外 HUD 可见且任何关闭 `×` 落点落入右上付费栏（`bx > 1140, byTop < 920`，覆盖商城/`+`/超值活动/首充），直接拒点并发射 `modal_close_paid_rail_blocked`。
  - **双端强制手势 `tutorial_hand_up`（情报 Lv.6 英雄图钉）+ 全屏 `tutorial_hand_ur`（野外警戒塔 `0:00:02`）**：全量 828 图验证 `tutorial_hand_up` **6/6 TP, 0/808 FP**、`tutorial_hand_ur` **8/8 TP, 0/820 FP**（`mumu1 1440×2560` + `mumu2 720×1280` 均为 `score=1.0`，`tapOffset={180,-132}` 覆盖手势往复动画中心）；`common_nav.tryTapSubscreenTutorialHand` 支持 `allowWorldMap=true` 且在野外严格封锁右上付费栏 `bx > 1140, byTop < 850` 与右下付费栏 `bx > 1050, byBottom < 520`（警戒塔 `bx~1320, byTop~1080` 安全通过）；`mod_autoloop.lua` 跨冷却直派 `intel_tutorial_hand` 并在野外即刻解阻塞强制手势。
  - **`mod_intel.lua` 三段解阻塞 + 双有界防死锁**：`sMap` 在情报页优先级 0 先于常规图钉解阻塞手势，在野外亦先解阻塞 `tutorial_hand_ur` 并将 `hud_world_btn_intel` 重进封顶于 `st.intelReopenTries <= 2`（超限发 `intel_reopen_blocked` 优雅退 `sExit`，根除 `mumu1` 27 连点死锁）；`sAct` 5b 承接子页与野外后续手势；`sExit` 先检情报/野外手势，且 `tapBackArrowOrKey` 与 `hud_city_btn` 重试均封顶 `<= 3` 次（超限发 `intel_exit_blocked_bail`）；新增 7 场景 `solo_intel_scenarios.json`。
  - **Wave 49 `toLuaLiteral()` 离线策略覆盖对齐**：`solo_accel` / `solo_accel_ops` / `solo_shop` / `solo_store` 接入点号/冒号键 `SKILL_PARAMS.economyPolicy` 运行时测试覆盖（`21/21` 套件 = `88/88` 场景全绿），同时保持生产 `gmide.economy.json` 100% 原样不变（`policyHash: 81c8d3a8c31a9c82`、`speedupsUsed: 0`）。
- **Wave 56.70（Ops Wave 35 / `ISS-3a7bacfe` + `ISS-45805357` — `mumu1` 待机快捷队列循环与熔炉有限居中停滞误报双修）**：
  - **`ISS-3a7bacfe`**：在 `mod_autoloop.lua` 引入切片内局部状态 `standbyWokenInSlice` 与 `qqStandbyWakesInSlice`（0 `_G` 全局变量）：禁止在同一切片内二次待机唤醒已唤醒过的冷却模块；将快捷队列三线（`furnace`/`research`/`troops`）待机唤醒总量封顶于 `<= 2` 次（最多 4 次 `hud_quick_queue_tab_* ↔ quick_queue_close_arrow` 开合，远低于 `mumuMonitor` 9 次 `REPEATING_ACTION_LOOP` 阈值）；当上次待机唤醒为快捷队列模块时，排序优先挑选非快捷队列候选打断连续开合；当三队列均忙达封顶且无非快捷队列候选时，于 `standbyTicks >= 12`（~30s）安全写 `standby_idle` 检查点并 `SUCC_EXIT (autoloop_standby_all_cooldown)`。
  - **`ISS-45805357`**：在 `mod_city_ops.lua` `loop_furnace_open` 严格有限的一次性 `st.centeringFurnace` 居中流水线（`st.triedFurnaceFirst = true`）各推进节点（`pan_se` `1→2`、`pan_sw`/`preQqPanSpec` `3→4`、`furnace_climb_direct_fallback` + `clear_non_furnace_radial` 与 `timeout_fallback`）调用 `r.resetStagnation()`，确保主城 HUD 在滑屏居中与安全回退快捷队列期间保持 `screen_stagnant` 最大 `streak <= 2`，不再于成功打开快捷队列时误触 `MID_CYCLE_STAGNATION (streak=5)`。
- **Wave 56.69（Ops Wave 34 / `ISS-2dcc1bab` + `ISS-a3acab7f` + P0 `ISS-6072306a` / `hsqsl#43` + 720p 科研防暴风雪/灰锁/MAX 加固）**：
  - **P0 `获取更多` 三层零消费防劫持护盾（`ISS-6072306a` / `hsqsl#43`）**：① `autoloop_hub` 顶部单次计算 `onGetMoreModal`，若未由 `furnace_resume` 合法接管则立即经 `modal_get_more_close_x`（兜底 `key("back")`）关闭并返回，彻底禁止向 `explore_resume`/`guide_resume`/`missions_resume`/`alliance_resume`/`barracks_resume`/`research_resume`/`bag_resume` 漏穿；② `mod_exploration.lua` 的 `isActive`/`isNonCombatUiPresent`/`sEnter`/`sHub`/`sDeploy` 均在任意点击前先检 `modal_get_more_header` 并立即关闭退回；③ `common_anchors.lua` 根因重提 `btn_explore_battle`（2 字 `探险` 纯蓝侧翼 + 描边，0% 误中 6 字 `一键补齐所有`）与 `explore_idle_chest`/`explore_idle_chest_720p`（木箱金属扣 + 绿底 `领取` 复合锚点，0% 误中绿 `使用` 钮），实机 P0 负帧 `issue_5e24d06560.png` 与全量 500 图 0.00% FP；
  - **消除 `autoloop_hub` 野外 `hud_city_btn` x62 `INTRA_ROUND_SPIN_LOOP`（`ISS-2dcc1bab` / `hsqsl#42`）**：在 `autoloop_hub` 入口单次计算 `onWorldMapHud` 与 `checkCitySubscreen`，门控全部 30+ 城内子页面谓词（同时保留野外手势、`gather_resume`、`guide_resume`、`intel_resume`、`red_packet_resume` 与 `return_from_world_map`），并在 `common_nav.lua` `installGlobalInterrupts` / `tryBackOrClose` 单次复用 `hasWorldBtn`/`hasCityBtn`/`onCityOrWorldHud`，野外单轮 `hud_city_btn` 查找由 `62` 次降至 `<= 5` 次；
  - **根治 `mumu2` 采集饿死与 `shortage_wake_gather` 失效（`ISS-a3acab7f`）**：通过 `rt.persist` 持久化 `gather_urgent_wake_until_ts`（`600s`）与 `last_gather_dispatch_ts`，在主城调度增设 **Priority 1a 缺货紧急采集通道**（紧随熔炉之后、抢先科研/训兵/引导/日常/联盟/情报）及 **Priority 1d 反饿死公平采集通道**（医务所之后、主线引导/日常之前，`>= 900s` 未派发必调度），保障 720p 慢机稳定供血；
  - **720p 学院研究防暴风雪误触 + 灰锁/MAX 精准识别**：收紧 `research_screen_marker` (`strictRegion=true/minScore=0.95/capture={1440,3200}`) 并引入 `nav.isResearchScreen`（排除主城/野外 HUD 且要求 `<` 返回箭头）阻断 `暴风雪持续中` 横幅误触空滑地图；新增 0%-FP 锚点 `research_node_locked_grey_720p` 与 `research_modal_maxed_badge`，支持 MAX 弹窗精准计入 `maxed` 并在点击过 MAX 节点后仍继续扫描并探测灰锁前置节点，向 `progressionMetrics.js` 准确输出 `research_tab_scan_summary`。
- **Wave 56.68（Ops Wave 33 / `ISS-0fef1ed4` / `hsqsl#34`）**：保留用户在 Dashboard Tab 6 保存的 `gmide.economy.json` 原样（所有 6 类加速禁用，P0 现金/霜星/钻石永久 `hard_forbidden`），全面接入运行时 `rt.canSpend`/`rt.commitSpend` 消费门禁：
  - **加速零泄漏与防弹窗弹跳**：`shared_accel.lua`、`mod_accel_ops.lua`、`mod_city_ops.lua`（含快捷队列忙队跳检、辐射菜单、大熔炉加速页与加速弹窗）、`mod_research.lua`、`mod_guide.lua` 与 `mod_autoloop.lua`（`newSpeedupsHarvested` 唤醒守卫）全链路门控，被策略禁用时即刻发射 `economy_spend_blocked` (`hardForbidden=false`) 并安全跳过，零加速消耗、零弹窗空转；
  - **商店与商人按去向边门控**：`shared_shop.lua` 货架与确认弹窗双阶段门控 `currency.alliance_coin` 及去向边（`edge:alliance_coin->speedup.build.5m/1h`, `edge:alliance_coin->speedup.research.1h`），`mod_store.lua` 门控 `resource.meat`（`context="nomadic_merchant"`）同时保留 0 成本绿底 `免费刷新`；
  - **按需资源补给与背包箱子**：`mod_city_ops.lua` 与 `mod_research.lua` 的 `获取更多` 绿批/单用接入 `resource.<res>.box_10k`/`box_1k`（`context="shortage_refill"`），背包主动开箱接入 `edge:<res>_box_10k-><res>`（`whiteout-default` 默认拒绝主动开箱，非补货「其他」礼包走 `item.alliance_chest`）；
  - **英雄招募、经验升级与装备强化**：`mod_hero.lua` 接入 `item.silver_key`/`item.gold_key`（`edge:*_key->hero_shard`）与 `item.hero_xp`（`edge:hero_xp->hero_growth`）；`mod_hero_equip.lua` 对耗石强化锚点（`opts.safeEnhanceAnchors`）接入 `item.hero_gear_stone`（`edge:hero_gear_stone->hero_growth`），保留非破坏性 `快速穿戴` 与 Lv.15+ 免费专属装备激活；
  - **720p 兵营防误触加固（`ISS-858a1306` / `hsqsl#35`）**：收紧 `explore_skill_tutorial_tip`（`sim=93 / minScore=0.96 / fallback=false / strictRegion=true / capture={1440,3200}`，0 FP on `720×1280` 矛兵营训练页），并在 `mod_exploration.lua` 与 `mod_autoloop.lua` 增补兵营/返回箭头/弹窗结构性隔离，确保兵营训练忙态页校验 `speedup.train` 策略后直接经左上 `<` 安全退城、绝不误触左下黄「立即完成 💎」。

```mermaid
flowchart LR
    S1["Lv.1-Lv.6 新手开荒 (无快捷队列)"] --> S2["Lv.7-Lv.12 解锁快捷队列 / 野外 / 灯塔 / 联盟"]
    S2 --> S3["Lv.13-Lv.19 特训营双布局 / 视觉科技 / 4队采集"]
    S3 --> S4["Lv.20-Lv.25 千万级资源 / 长周期加速冲刺"]
    P1["gmIDEv2 Wave 6 平台层: appHealthGuard + auto_transient_recovery + progressionMetrics + luaLint52"] -.-> S1
    P1 -.-> S2
    P1 -.-> S3
    P1 -.-> S4
```

### F1–F25 四阶段业务自治能力对照表

| 炉龄阶段 | 核心解锁特征与痛点 | 主力 Lua 模块 | 关键视觉锚点（`359` 库） | 冷却与防卡死机制 | 零消费硬护栏 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Lv.1–Lv.6**<br>新手开荒无快捷队列（Day-0 / F1–F6） | 左侧快捷队列未解锁、家具建造/幸存者分配密集、野外未解锁弹窗高频、剧情过场与强引导手势频繁 | [mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua) · [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) (`furnace_climb` Pre-QQ) · [mod_exploration.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_exploration.lua) · [common_nav.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_nav.lua) | `quest_scroll_icon` · `quest_tracker_banner` · `tutorial_hand_dl/dr/down` · `btn_furniture_build_blue_720p` · `hud_temp_badge` / `hud_temp_badge_frost` · `btn_temp_info_goto_furnace` (`>>`) · `btn_skip`/`_snow`/`_day` · `modal_wilderness_explore_close_x` | `guide=12轮/0s`（预算 `18` 轮）；`wait_construction` 写 `180s` `_G.GM_CONSTRUCTION_BUSY_UNTIL_TS` 并完整退城；野外未解锁锁 `300s` `_G.GM_WILDERNESS_LOCKED_UNTIL_TS`；探险战败跨切片锁 `300s/200轮`；安全雪地 `(640,520)` 退抽屉 | P0 逃逸首充与储值中心；严禁点黄色 `立即完成` / `雇佣队列2`；Pre-QQ 进熔炉绝不触碰 `开关`/`最大功率`；战败页绝不跟手势 |
| **Lv.7–Lv.12**<br>解锁快捷队列 / 野外 / 灯塔 / 联盟（F7–F12） | 解锁左侧快捷队列、野外地图与 Lv.7 营救强制手势 `↖`、联盟四连、领主指令、邮件/常规活动与 Lv.10+ 现金里程碑包 | [mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua) · [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) · [mod_intel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_intel.lua) · [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) · [mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua) | `hud_quick_queue_tab*` · `quick_queue_builder1_idle/busy_go` · `tutorial_hand_ul` (`↖`) · `modal_milestone_pack_close_x` · `modal_survey_close_x` · `btn_get_more_batch_green_large`/`_green` · `btn_world_search_level_minus` (`-`) · `mail_tab_inactive_red_dot` · `explore_combat_pause/auto_btn` | 快捷队列解锁后 `guide` 让出升至 `55轮/180s` 防抢占；`furnace=25轮/210s`（忙态 `240s`）；`troops=45轮/180s`；`alliance/mail/events/gather=180s`；`intel=210s`；`close_speedup_modal` 零加速断路器（`ISS-5a842a5b`）；`standbyTicks>=6` 按 `lastStandbyWakeKey` 轮换唤醒 | P0 秒关 Lv.10–25 `US$` 里程碑现金包；问卷调查 1 拍关红缎带 X；联盟禁买礼包「前往」/ 禁钻捐 / 禁月卡「查看」/ 商店锁银蓝币；灯塔体力不足即退 |
| **Lv.13–Lv.19**<br>解锁特训营 / 多队列采集 / 高阶科技（F13–F19） | 英雄列表新增「特训营」导致招募钮右移、科技树自动滚动令静态坐标失效、3–4 条行军队列空闲、活动积分宝箱常亮红点 | [mod_research.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_research.lua) · [mod_hero.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hero.lua) · [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) (`world_gather` / `chief_orders`) · [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `research_node_unmaxed`（12 格视觉扫描）· `btn_hero_recruit_entry_right` · `hero_card_recruitable_green` · `btn_recruit_gold_key_x1` · `hero_levelup_red_dot`（720p 兼容）· `hero_starup_btn_red_dot` · `world_search_tab_meat` · `event_milestone_chest_glow` | `research=60轮/210s`（前置升科研所清 `furnace` 冷却、无可研 `90轮/240s`）；`hero=120轮/180s`（空抽子冷却 `15轮/180s`、EXP 不足断路、入口漏检 2 拍直通养成）；`chief_orders=360轮/240s`（施工忙门控跳过 `加速建造`）；`world_gather` 单趟连发 ≤4 队 | 钥匙 `sim=92` 锁金属图标+白字且确认弹窗双门控 + 2 拍断路器（`ISS-7d76ab50`）；升星仅认专用红点与全绿条；EXP/技能遇 `获取更多` 立刻关 X；科技树绝不碰黄色 `立即完成` |
| **Lv.20–Lv.25**<br>千万级资源与长周期加速冲刺（F20–F25） | 单次升炉耗时数小时至数天、前置链加深（使馆/兵营/科研所/城墙）、千万级煤木肉铁消耗易触发超仓警示、高阶里程碑现金包频弹 | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) (`furnace_climb` / `bag` / `world_gather` / `chief_orders`) · [mod_research.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_research.lua) · [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) (`alliance` 周商店 `-40%` 加速 / `mail` / `events`) | `btn_get_more_batch_green_large`/`_green`（精准零钻 `×N` 补齐）· `modal_bag_res_limit_warn` → `btn_bag_warn_proceed_blue` · `btn_building_alliance_help_bubble_city` · `btn_research_alliance_help_blue` · `btn_speedup_use_blue` · `alliance_shop_item_1h_build`/`_research` · `modal_milestone_pack_close_x` | `newSpeedupsHarvested` 跨模块联动（邮件/活动/任务/情报获得新加速立即清 `_G.GM_CONSTRUCTION_BUSY_UNTIL_TS` 与 `speedupsExhausted` 回炉加速）；4 队连发 + `lastShortageResource` 稀缺优先持续供血；全冷却待机 `≥12` 拍兜底重检 | 「获取更多」严禁黄色 `购买并使用` 与底部 `一键补齐所有`；背包严禁点左上钻石袋；加速弹窗用尽蓝钮即关 X 绝不碰黄色 `立即完成` 与「获取更多」；P0 秒关高本 `US$` 礼包 |

### `gmIDEv2` Wave 6 平台级无人值守保障层

除客户端 Lua 状态机外，`gmIDEv2` 控制平面在 Wave 6 引入了 4 项工程级保障组件，覆盖 **7×24 小时进程自愈、云桥抖动消警、沉默零产出监测与构建期零消费静态门禁**：

| 平台保障组件 | 源码位置 | 核心工作机制与参数 | 解决的 F1–F25 无人值守风险 |
| :--- | :--- | :--- | :--- |
| **`appHealthGuard`**<br>前台闪退 / 后台自拉起 | [appHealthGuard.js](file:///home/antigravity/xxzzddxzd/gmIDE/v2/mcp/lib/appHealthGuard.js) | 每轮巡检通过 ADB `dumpsys window displays`/`activity top` + `pidof com.gof.global` 探测前台存活；发现闪退或切后台自动执行 `monkey -p com.gof.global -c android.intent.category.LAUNCHER 1` 并等待 `bootSettleMs=12000ms` 稳定；冷却 `relaunchCooldownSec=180s`，连续拉起超 `maxConsecutiveRelaunches=3` 时升级为 `APP_CRASH_LOOP` 告警 | 消除长周期挂机期间游戏 OOM 闪退、系统弹窗挤后台导致的整夜停摆 |
| **`auto_transient_recovery`**<br>瞬态故障自动自愈销单 | [mumuWatchLoop.js](file:///home/antigravity/xxzzddxzd/gmIDE/v2/mcp/mumuWatchLoop.js) · [mumuMonitor.js](file:///home/antigravity/xxzzddxzd/gmIDE/v2/mcp/lib/mumuMonitor.js) | 针对云桥/引擎瞬态异常（`SCRIPT_START_TIMEOUT`、`BRIDGE_DISCONNECTED_MID_RUN`、瞬态 `ENGINE_UNREACHABLE` / `ENGINE_BUSY_NOT_IDLE`），只要下一轮巡检切片干净通过（`issuesCount=0`、无断连），自动以 `resolvedBy="auto_transient_recovery"` 闭环消警；严格保留真实脚本缺陷（如 `REPEATING_ACTION_LOOP`）不误销单 | 防止夜间短暂网络/云桥抖动导致误报警或误暂停巡检，同时不掩盖真实循环 Bug |
| **`progressionMetrics`**<br>推进 KPI 与沉默卡点告警 | [progressionMetrics.js](file:///home/antigravity/xxzzddxzd/gmIDE/v2/mcp/lib/progressionMetrics.js) | 消费每轮 `[GM_TRACE]` 统计 22 项核心推进产出（升炉/前置跳转/开研/训兵/4队采集/批量补货/碎片解锁/领主指令等）与 7 类合法忙态锁（`construction_busy`、`research_busy`、`barracks_busy`、`march_queue_full`、`wilderness_locked`、`explore_defeat_cooldown`、`intel_stamina_low`），滚动持久化近 `50` 轮至 `progression.json`；在近 `15` 轮窗口自动检测 **`MODULE_ZERO_YIELD`**（`research/furnace/troops/gather/intel/hero` 派发 `≥3` 次且 `0` 产出、`0` 合法忙态锁）与 **`LOW_DISPATCH_COVERAGE`**（近 `≥5` 周期核心支柱未锁定却 `0` 派发） | 精准暴露「脚本表面不报错、不卡死，但某核心模块长期零产出」的隐性退化（例如旧版科技盲探或特训营按钮右移失配） |
| **`luaLint52`**<br>零消费静态安全审计 | [luaLint52.js](file:///home/antigravity/xxzzddxzd/gmIDE/v2/mcp/lib/luaLint52.js) · [skillPackager.js](file:///home/antigravity/xxzzddxzd/gmIDE/v2/mcp/lib/skillPackager.js) | 打包前除真实宿主 `lua5.2`（5.2.4）编译与锚点存在性交叉校验外，自动运行 `auditZeroSpendSafety`（策略 `zero_spend_v1`），静态扫描全部 `r.tapAnchor` / `rt.tapAnchor` / `tracker.tapMatch` 调用，拦截一切直接点击付费/耗钻锚点的违规（`ZERO_SPEND_FORBIDDEN_TAP`），仅放行 `_close_x`/`_cancel` 关窗控件或带明确恢复上下文的 `modal_*` 关窗守卫 | 在代码合并与打包发布前从编译静态层面死守「零充值、零误花钻石」安全底线（全库 6 个 Skill Package 均为 `0 violation`） |

---

## 架构层 A：主调度器 (`mod_autoloop.lua`)

- **源文件**：[mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua)
- **执行流程链**：
  `每轮进入 autoloop_hub → [Phase 0a] 检测四方向强制教学手势 (tutorial_hand_dl/dr/down/ul，非探险战败锁) 优先抢占 → [Phase 0b · Wave 54 实时战斗接管] 检测探险战斗 HUD (explore_combat_pause_btn / explore_combat_auto_btn)，无视 explore 冷却直接切入 loop_exp_combat 保持心跳 → [Phase 1] 若不在主城 HUD，按 17 个子界面特征就地续跑（或 tryBackOrClose / 比例自适应返回角 / 安全雪地 (640,520) / Android 返回回城）→ [Phase 2] 在干净主城 HUD 先响应 newSpeedupsHarvested（自动清施工忙锁）与 resourcesRefilled（清建造/研究/训练冷却），再按 22 级严格优先级派发首个就绪模块并设双层冷却(轮次+持久化秒) → [Phase 3] 全部冷却时进入 2.5s 待机心跳，连续 6 拍(约 18–20s)按 lastStandbyWakeKey 轮换唤醒最短非硬锁模块（严格遵守野外锁/战败锁/180s施工忙锁，仅 ≥12 拍 ≈36s 无替代模块时兜底重检）`

```yaml
module: autoloop_hub
source: modules/whiteout/mod_autoloop.lua
trigger: 脚本入口默认状态，所有业务子模块结束后均返回 autoloop_hub
cooldown_mechanism:
  round_cooldown: 轮次冷却 (默认 90 轮；guide=12 轮；furnace=25 轮；research=60 轮；troops=45 轮)
  persisted_ttl_sec: >
    跨脚本重跑保留在 _G.GM_AUTOLOOP_COOLDOWNS：
    red_packet=120s; bag/troops/missions/mail/alliance/hero/hero_recruit/events/gather/explore=180s;
    furnace/bag_refill/research/intel=210s; chief_orders/vip/checkin/harvest_feast=240s
  hard_locks:
    wilderness_lock: 600s (_G.GM_WILDERNESS_LOCKED_UNTIL_TS，遇到未解锁弹窗或切野外 15s 内晚到弹窗即锁定 intel & world_gather)
    explore_defeat_lock: 300s & 200轮 (_G.GM_EXPLORE_DEFEAT_UNTIL_TS，同步锁 guide 120轮/300s；Wave 56.17 ISS-998ad7e7 / ISS-c53b2d75：仅当 hero 未处于空访退避锁且 _G.GM_POST_DEFEAT_HERO_CHECKED_TS ~= defeatTs 时才清 hero 冷却并置单次 postDefeatHeroCheck=true)
    construction_busy_lock: 180s (_G.GM_CONSTRUCTION_BUSY_UNTIL_TS，Wave 52 新增：施工忙态同步锁 guide & furnace，领到新加速 newSpeedupsHarvested 时清 furnace/guide 锁但严禁清 hero 空访锁)
    empty_visit_lock: >
      Wave 56.17 (ISS-998ad7e7 / ISS-c53b2d75): isReady(key) 严格优先检查 isEmptyLocked(key)；
      覆盖 intel/guide (300→900→1800s)、alliance/vip (360→720→1440s)、furnace/gather/hero/chief_orders/bag/missions/explore (300→600→1200s)
phases:
  - phase: 0
    name: 强制教学手势 & 实时探险战斗抢占
    condition: >
      0a: 非探险战败锁 且 检测到 tutorial_hand_dl/dr/down/ul → 切 follow_guide / furnace_climb / tryTapSubscreenTutorialHand；
      0b: [Wave 54 ISS-83690de1] 非主城且非竞技场检测到 explore_combat_pause_btn / explore_combat_auto_btn → 无视冷却直接接管 loop_exp_combat
  - phase: 1
    name: 17 类子界面就地恢复 (Sub-Screen Resume)
    order:
      - chief_orders_resume (领主指令书架/详情，maxEnacts=4 + 施工忙门控 + 空访退避)
      - furnace_resume (大熔炉/建设/加速弹窗，严格屏蔽 VIP/背包/英雄列表/英雄详情获取更多/家具抽屉)
      - hero_resume (英雄列表含特训营右移版/可招募碎片/招募/详情/升星，屏蔽聊天/家具抽屉/冷却中的招募页)
      - gather_resume (野外采集卡片/搜索，单趟至多 4 队连发)
      - guide_resume (章节弹窗/幸存者到达/建筑抽屉，屏蔽小队/探险/英雄/背包/施工页)
      - barracks_resume (兵营训练页/环形训练菜单)
      - research_resume (科技研究页，视觉非 MAX 扫描器)
      - alliance_resume (联盟中心/宝箱/科技/互助/商店/加入联盟)
      - events_resume (常规活动页，含发光里程碑宝箱)
      - harvest_feast_resume (丰收与欢宴页)
      - red_packet_resume (聊天红包卡片/开启弹窗)
      - intel_resume (灯塔情报地图)
      - explore_resume / guide_explore_resume (探险主页/小队/战斗/胜利)
      - mail_resume / vip_resume / checkin_resume / missions_resume / bag_resume
    fallback: >
      若仍不在主城 HUD → tryBackOrClose → 首日序章检测(含 hud_temp_badge_frost) →
      [Wave 53 ISS-8a8f3bb5] 无任何 HUD 标志时比例自适应点左上返回角 (20:9 为 y=205 / 16:9 为 y=80，绝不误触体力栏) →
      安全雪地 (640, 520) → Android Back
  - phase: 2
    name: 主城 22 级优先派发
    priority_chain: >
      1.guide_urgent → 2.bag_resource_refill → 3.chief_orders_rush_build → 4.furnace_climb →
      4a.shortage_wake(intel/gather) → 5.research → 6.quick_troops → 6b.hospital →
      1b1.survivors_arrival → 1b1b.missions(signal_hud_missions_badge_v3/v1/v2) →
      1b1c.alliance(hud_red_badge/hud_help_bubble/deferred_or_overdue) →
      1b2.qq_daily_sweep → 1c.guide_chapter_priority → 1d.fairness(intel/world_gather) →
      9.red_packet → 10.mail → 11.vip → 12.checkin → 13.harvest_feast → 14.alliance(scheduled) →
      15.hero → 16.events → 17.bag → 18.intel → 19.world_gather → 20.guide_progress →
      21.explore_red/explore → 22.furnace_post_defeat_growth
  - phase: 3
    name: 待机与 Wave 49/52/56.17 轮换防饿死及优雅收尾
    action: >
      每拍休眠 2500ms；standbyTicks >= 6 时选择剩余冷却最短、未硬锁（严格避开 wilderness_locked / explore_defeat / construction_busy / isEmptyLocked）
      且轮换避开 lastStandbyWakeKey 的模块清冷却唤醒；仅当 standbyTicks >= 12 且无其他候选时允许兜底重检 furnace/guide；
      [Wave 56.17] 当全部模块均处于空访/战败硬锁 (#candidates == 0) 且 standbyTicks >= 24 (~65-75s) 且本切片已有真实动作 (sliceHits > 0) 时，
      发射 standby_idle checkpoint + autoloop_standby_slice_complete 并以 SUCC_EXIT 优雅退出，避免触发 120s 心跳超时。
zero_spend_guard: 所有子模块退出统一回 hub，付费页面先由全局打断 P0 拦截
review_notes: "" # <-- Wave 52-56.17 已加固施工忙 180s 锁、空访锁强门控 (ISS-998ad7e7 / ISS-c53b2d75)、全冷却优雅收尾、实时战斗抢占与比例自适应返回
```

### 待人工确认策略点
- **[待确认 · 联盟模块无红点也会周期进入]**：优先级 14 的 `alliance` 仅检查 `hud_btn_alliance` 是否存在（不要求红点），每 180s 会进一次联盟中心跑完「宝箱→科技→互助→商店」。好处是能持续刷联盟互助币与周商店 `-40%` 折扣加速（保障 Lv.20–25 加速供给），缺点是无事时也会多一次进出。

---

## 架构层 B：全局打断、安全退出与锚点库 (`common_nav.lua` & `common_anchors.lua`)

- **源文件**：[common_nav.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_nav.lua) · [common_anchors.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_anchors.lua)
- **306 个视觉锚点分布（v1.50.6，相对 v1.50.5 新增 `btn_hero_detail_recruit_blue`，并重校准三分辨率 `vip_screen_header`/`btn_vip_daily_points_red` 与收紧 `signal_hud_vip_red`）**：`POPUPS (38)` · `NAV (18)` · `GUIDE (24)` · `DAILY (66)` · `EXPLORATION (12)` · `HERO (26)` · `AUTOLOOP (10)` · `CITY_OPS (93)` · `RESEARCH (5)` · `INTEL (14)`。
- **全局打断执行链（每帧在任何状态执行前先检查）**：
  `1. 客服 WebView 逃逸 (webview_customer_support_top) → 2. 无网络重连仅点右侧「重新连接」(modal_network_reconnect_right，绝不点左侧联系客服) → 3. [P0零消费] 首充弹窗点右上X (modal_first_topup_close_x/banner) → 4. [P0零消费 · Wave 54 新增] Lv.10–25 里程碑/传说英雄现金礼包弹窗仅点右上白叉 (modal_milestone_pack_close_x，tapOffset={0,0}) → 5. [P0零消费] 储值中心返回 (modal_cash_shop_header) → 6. 剧情跳过([Wave 54] btn_skip / btn_skip_snow / 16:9 日间 btn_skip_day，y1=110) / 对话推进(dialogue_next_arrow，连点上限2) → 7. [零消费 · Wave 54 收紧] 雇佣队列2 (排除常规活动与返回箭头) / 行军队列已满关闭并置标记 → 8. 探险战败直接点居中「返回城镇」(explore_battle_defeat_banner，Wave 50 兼容 4 行横幅) → 9. 通用确认/欢迎幸存者(Wave 55.1 排除英雄详情/子界面)/黄色耗钻弹窗关X → 10. 章节奖励/点击空白退出/英雄继续/招募收获/评分弹窗 → 11. 联盟招募浮条/VIP连登/[Wave 56 新增] 问卷调查 1 拍关红缎带 X (modal_survey_close_x)/回归弹窗(排除主城野外 HUD)/5类促销弹窗/暴风雪弹窗关X → 12. 情报胜利返城(Wave 55.3 探险实时战斗中不抢断 + Wave 56.117 排斥主城/野外 HUD、底栏、`<`、子屏/英雄/建筑页消除厨房屋顶误触) & 竞技场结算继续`

```yaml
module: global_interrupts_and_nav
source: modules/whiteout/common_nav.lua
trigger: 运行时每一帧在所有状态机之前自动运行 (rt.onInterrupt)
interrupt_priority:
  - level: 1
    screen: 客服网页 (webview_customer_support_top)
    action: 交替发送 Android Back 与点击左上返回角
  - level: 2
    screen: 网络断线弹窗 (modal_network_reconnect_right，要求无顶部返回箭头)
    action: 仅点右侧「重新连接」，严禁点左侧「联系客服」
  - level: 3
    screen: P0 零消费 — 首次充值赠送 (modal_first_topup_close_x / modal_first_topup_banner)
    action: 点右上角 X（兜底 top_right (1268, 146)）
  - level: 4
    screen: P0 零消费 — Lv.10–Lv.25 里程碑 / 传说英雄现金礼包 (modal_milestone_pack_close_x，Wave 54)
    action: 仅 tapMatch 命中的右上白叉 (tapOffset={0,0})，绝不触碰卡片正文或底部黄色 US$ 购买按钮
  - level: 5
    screen: P0 零消费 — 储值中心 (modal_cash_shop_header)
    action: 点左上返回箭头 (btn_top_left_back_arrow) 或 Android Back
  - level: 6
    screen: 剧情过场与对话 (Wave 54 Gap #11)
    action: 排除章节页与返回箭头，跨全分辨率 (y1=110) 优先点「跳过」(btn_skip / btn_skip_snow / btn_skip_day)，其次点对话三角 (dialogue_next_arrow，防连点上限 2)
  - level: 7
    screen: 零消费队列拦截 (modal_hire_builder_queue / modal_march_queue_full_header)
    action: 排除常规活动页与返回箭头后关闭弹窗，分别置位 tracker.builderQueueFull / tracker.marchQueueFull
  - level: 8
    screen: 探险战败横幅 (explore_battle_defeat_banner，Wave 50 4 行适配)
    action: 点底部居中「返回城镇」并置 tracker.exploreDefeated=true + 300s _G.GM_EXPLORE_DEFEAT_UNTIL_TS，绝不跟随战败页引导手势
  - level: 9-12
    screen: 确认弹窗 / 奖励横幅 / 评分 / 问卷调查 (modal_survey_close_x，Wave 56) / 5类礼包促销 / 暴风雪 / 情报胜利 / 竞技场结算
    action: 1 拍关问卷调查红缎带 X；仅领取免费奖励，遇黄色耗钻弹窗 (btn_diamond_instant_yellow) 立即点 X；探险实时战斗中不抢断胜利横幅
safe_exit_cascade: >
  tryBackOrClose 安全退场瀑布：收起快捷队列 → [Wave 53] modal_get_more_header 优先点 modal_get_more_close_x（早于 panel_back 防误触礼包购买）→
  面板/熔炉返回 → 情报/VIP 专有返回 → [Wave 52/55.3] 加速弹窗专有 close_speedup_modal（排在野外未解锁窗之前，无免费蓝钮置 speedupClosedEmpty=true）→
  野外未解锁窗(记 300s 锁) → 升级/总览/问卷/里程碑礼包 X（[Wave 55.3] modal_upgrade_close_x 先尝试解堵聚光灯手势如温度说明 >>）→
  聊天专有右上 X（[Wave 54 Gap #13] 严格排除邮件/联盟互助/联盟宝箱）→ [Wave 56.6 ISS-f7188aa2] 普通子界面及 `常规活动` 优先点左上返回箭头 `btn_top_left_back_arrow` 一步退城，仅在返回箭头失效后回退四方向子界面强制手势解堵（上限 `< 2` 次，消除 `联盟争霸赛` 规则书周期-2 振荡）→ [Wave 54 Gap #06] 建筑/施工抽屉安全雪地 (640, 520, attach="top") → 返回城镇 (hud_city_btn)
zero_spend_guard: P0 最高优先级拦截首充、Lv.10–25 里程碑现金包与储值中心；四方向手势解堵严格屏蔽付费坐标带
review_notes: "" # <-- Wave 52-56.6 已落地 P0 里程碑礼包关闭、问卷调查 1 拍关、16:9 跳过、空加速断路、子界面返回优先与跨屏误触收紧
```

### 目标按钮与界面标注图（Plates 02、03、04）

![P0 零消费逃逸：首充与储值中心](./assets/flows/02_interrupt_zero_spend_p0.png)

**Plate 02 图注（零消费 P0 逃逸，`mumu1 1440×2560` & `phone 1440×3200`）**：
- **左图（首次充值赠送）**：识别顶部横幅 `modal_first_topup_banner` → **①** 点右上红叉 `modal_first_topup_close_x`；底部绿色充值按钮（`US$0.99`）划为紫红禁区（Wave 54 同级新增 `modal_milestone_pack_close_x` 拦截 F10–F25 里程碑 `US$` 礼包）。
- **右图（储值中心）**：识别顶部标题 `modal_cash_shop_header` → **①** 点左上返回箭头 `btn_top_left_back_arrow`；下方全部付费礼包（`US$0.99` ~ `US$99.99`）划为紫红禁区。

![全局自愈：无网络重连与子界面强制手势解堵](./assets/flows/03_interrupt_reconnect_hand.png)

**Plate 03 图注（全局自愈，`mumu2 720×1280` & `mumu1 1440×2560`）**：
- **左图（无网络弹窗）**：**①** 仅点击右侧蓝钮「重新连接」（`modal_network_reconnect_right`）；左侧「联系客服」为禁区，防止跳入 WebView。
- **右图（民意信箱强制手势）**：当新手教程强行锁定在子界面（如民意信箱、温度说明 `>>`、Lv.7 野外/灯塔营救）且返回箭头被遮罩禁用时，调用 `tryTapSubscreenTutorialHand` 点 **①** 四方向手势（`tutorial_hand_dl/dr/down/ul`）解堵，完成后再点 **②** 左上返回。

![剧情对话跳过与聊天窗口专用关闭](./assets/flows/04_interrupt_dialogue_chat.png)

**Plate 04 图注（剧情对话与聊天退出 — Wave 54 修复对照，`mumu1 1440×2560` & `mumu2 720×1280`）**：
- **左图（剧情过场 `1440×2560`）**：**①** `dialogue_next_arrow` 逐句推进；橙色虚框（**Wave 54 Gap #11 已修**）`btn_skip`/`btn_skip_snow` 顶部搜索区已放宽至 `y1=110` 并新增 16:9 日间 `btn_skip_day`，可直接 1 拍跳过！
- **右图（聊天窗口）**：识别底部「联盟/世界」标签 `chat_screen_marker` → **①** 点右上专用关闭叉 `btn_chat_close_x`（Wave 54 Gap #13 已严格排除邮件/联盟互助/联盟宝箱页）。

### 演进状态（Wave 54 / Wave 56）
- **[已落地 · Wave 54 & Wave 56]** 16:9 剧情「跳过」漏检（Gap #11）、`modal_hire_builder_queue` 在常规活动页误判与 `btn_chat_close_x` 过宽命中（Gap #13）、Lv.10–25 里程碑现金包（`modal_milestone_pack_close_x`）、问卷调查 1 拍关（`modal_survey_close_x`）与 Lv.7 `tutorial_hand_ul`（`↖`）均已全面修复。

---

## 架构层 C：S6 通用英雄与兵种编队共享原语 (`shared_formation.lua`)

- **源文件**：[shared_formation.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_formation.lua)（Wave 56.43 / Col 0 Leaf-First Campaign #1 / `ISS-d447b25b`）
- **核心能力与复用方**：
  - `detectMode(r, anchors)`：统一识别 3 类编队/派兵界面 —— `slg_formation`（SLG 进攻阵容配置 `arena_slg_formation_marker`）、`hero_pick`（5 英雄小队设置 `btn_explore_fight_start` / `btn_explore_quick_deploy`）、`march_deploy`（野外行军出征 `btn_world_gather_deploy_blue` / `btn_world_march_deploy_blue`）。
  - `stepDeployAndCommit(r, anchors, state, opts)`：统一执行一键上阵/平均配置、可选编队槽位钩子（`presetSlot`）、提交前取证 `r.captureEvidence("formation_before_commit")` 与不可逆终态提交 `r.tapAnchor(..., { commit = true })`；在 PR #48 `dryCommit = true` 预演模式下精准拦截落指发出 `dry_commit_target` 而不消耗竞技场/体力次数。
  - `exitFormation(r, anchors, nav, tracker)`：无残留退回主城 HUD。
  - `registerSoloTestFlow(rt, tracker, anchors, opts)`：仅在 `soloModule == "formation"` / `"shared_formation"` 时激活的 PR #48 **三段式归位单测驱动**（Phase 0 `homing_to_city` ≤8 步 → Phase 1 `formation_solo_enter` 探险入口拉起编队 + `formation_solo_act` 预演提交 → Phase 2 `formation_homing_exit` 强制复原主城 HUD），对 24/7 正常自循环零侵入。
  - **已接入复用模块**：`mod_arena.lua`（`sPick`）、`mod_exploration.lua`（`M.register` 引导战斗钩子 + `sDeploy`）。

```yaml
module: shared_formation
source: modules/whiteout/shared_formation.lua
status: stable
trigger: 共享原语（由 mod_arena / mod_exploration 复用；soloModule="formation" 时自动进入三段式归位单测）
primitives:
  - detectMode: slg_formation | hero_pick | march_deploy
  - stepDeployAndCommit: quick-deploy/equalize + optional presetSlot + captureEvidence + commit=true (dryCommit-safe)
  - exitFormation: clean back-out without residual modals
  - registerSoloTestFlow: homing_to_city (<=8) -> formation_solo_enter -> formation_solo_act -> formation_homing_exit -> SUCC_EXIT
zero_spend_guard: 严格零付费/零耗钻；严禁点击全部撤回或任何钻石/现金按钮
review_notes: "✅ 已落地（Wave 56.43 / ISS-d447b25b）：Col 0 共享叶子 S6_formation 建成并通过 PR #48 L1 四场景离线单测与 strict 零消费门禁。"
```

---

## 架构层 D：S9 通用活动红点与免费领奖共享原语 (`shared_event_claim.lua`)

- **源文件**：[shared_event_claim.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_event_claim.lua)（Wave 56.44 / Col 0 Leaf-First Campaign #2 / `ISS-8da85b0b`）
- **核心能力与复用方**：
  - `isEventHubScreen(r, anchors)` & `hasEventHudEntry(r, anchors)`：跨分辨率 20:9 + 16:9/720p 无刘海常规活动识页与入口检测（新增 `events_regular_screen_header_16x9`、`btn_event_claim_green_16x9`、`event_tab_inactive_red_dot_16x9`、`signal_hud_events_regular_red_16x9`）。
  - `isPaidPassHazardPresent(r, anchors, opts)`：P0 付费战令 / 现金包 / 储值中心 / 钻石按钮硬拦截，配合 `freeColumnMaxX` 与 `>= 24px` 坐标安全距校验杜绝越界误触。
  - `stepClaim(r, anchors, state, opts)`：配置化扫描免费绿「领取」（`btn_event_claim_green_16x9` / `btn_event_claim_green` / `btn_claim_green` / `btn_mission_claim_green`）、免费发光宝箱（`event_milestone_chest_glow`）与未访红点子标签（`event_tab_inactive_red_dot` / `_16x9`），所有不可逆领取带 `{ commit = true }`（全面支持 PR #48 `dryCommit` + `captureEvidence`），严格受限于 `maxClaims`/`maxChestClaims`/`maxTabSwitches`/`maxDurationSec`，空态/完结写持久化时间戳。
  - `registerSoloTestFlow(rt, tracker, anchors, opts)`：仅在 `soloModule == "event_claim"` / `"shared_event_claim"` 时激活的 PR #48 三段式归位单测驱动（`homing_to_city` → `event_claim_solo_enter` → `event_claim_solo_act` → `event_claim_homing_exit` → `SUCC_EXIT`）。
  - **已接入复用模块**：`mod_daily.lua`（`registerEventsFlow`）。

```yaml
module: shared_event_claim
source: modules/whiteout/shared_event_claim.lua
status: stable
trigger: 共享原语（由 mod_daily.registerEventsFlow 及后续冲榜/节日模块复用；soloModule="event_claim" 时进入三段式归位单测）
primitives:
  - isEventHubScreen / hasEventHudEntry: 20:9 + 16:9/720p cross-res event hub & HUD entry detection
  - isPaidPassHazardPresent: P0 paid battle-pass / US$ / diamond hazard shield
  - stepClaim: free green claims + glowing chests + red-dot tabs + bounded swipe + commit=true (dryCommit-safe)
  - registerSoloTestFlow: homing_to_city (<=8) -> event_claim_solo_enter -> event_claim_solo_act -> event_claim_homing_exit -> SUCC_EXIT
zero_spend_guard: 严格屏蔽右侧付费战令列、US$/现金礼包、储值中心与黄色钻石按钮，且强制 >=24px 禁区安全距
review_notes: "✅ 已落地（Wave 56.44 / ISS-8da85b0b）：Col 0 共享叶子 S9_event_claim 建成并通过 PR #48 L1 四场景离线单测与 strict 零消费门禁。"
```

---

## 架构层 E：S10 零氪商店安全买手与免费刷新共享原语 (`shared_shop.lua`)

- **源文件**：[shared_shop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_shop.lua)（Wave 56.45 / Col 0 Leaf-First Campaign #3 / `ISS-c0330fb1`）
- **核心能力与 P0 零消费货币铁律（Fail-Closed）**：
  - `isShopScreen(r, anchors, opts)` & `isCurrencyHazardPresent(r, anchors, opts)`：严格识别商店界面并拦截钻石按钮（`btn_diamond_instant_yellow`）、`US$` 现金礼包、储值中心与右上 `+` 充值区，强制 `>= 24px` 禁区安全距。
  - `verifySlotCurrency(r, anchors, opts)`：正白名单 fail-closed 校验 —— 必须同时命中确认窗标题（`alliance_shop_confirm_header`）+ 显式白名单非钻货币按钮（如银蓝联盟币 `btn_alliance_shop_buy_coin`）且无任何消费风险才允许落指；无法辨认货币立即 fail-closed 跳过并发 `shop_hazard_blocked`。
  - `tryFreeRefresh(r, anchors, state, opts)`：通用 0 钻免费刷新原语 —— 仅接受显式无损免费刷新白名单锚点，带 `{ commit = true }` 支持 `dryCommit` 拦截，绝不触碰黄色钻石刷新。
  - `stepBuy(r, anchors, nav, tracker, state, opts)` & `exitShop(r, anchors, nav, tracker, opts)`：选品 → 确认窗正白名单核验 → `r.captureEvidence("shop_before_commit")` → `{ commit = true }` 购买 → `modal_get_more_header` 余额不足回滚并优雅退场（`shop_insufficient_tokens`）→ 可选切「本周」`-40%` 页签 → 保留 `ISS-b9e30fc3` 720p `nav.tapBackArrowOrKey` 硬件返回升级退屏。
  - `registerSoloTestFlow(rt, tracker, anchors, opts)`：仅在 `soloModule == "shop"` / `"shared_shop"` 时激活的 PR #48 三段式归位单测驱动（`homing_to_city` 含 `homing_key_back_fallback` → `shop_solo_enter` 经联盟中心进联盟商店并优雅拦截换盟窗/无盟 → `shop_solo_act` → `shop_homing_exit` → `SUCC_EXIT`）。
  - **已接入复用模块**：`mod_daily.lua`（`registerAllianceFlow` 联盟商店段）。

```yaml
module: shared_shop
source: modules/whiteout/shared_shop.lua
status: stable
trigger: 共享原语（由 mod_daily.registerAllianceFlow 联盟商店及后续商店模块复用；soloModule="shop" 时进入三段式归位单测）
primitives:
  - isShopScreen / isCurrencyHazardPresent: shop detection + fail-closed diamond/US$/top-up/+ hazard shield
  - verifySlotCurrency: strict positive non-diamond currency whitelist verification (fail-closed)
  - tryFreeRefresh: 0-diamond free refresh with explicit whitelist + commit=true
  - stepBuy / exitShop: whitelisted buy with captureEvidence + commit=true + insufficient-token rollback + ISS-b9e30fc3 exit
  - registerSoloTestFlow: homing_to_city (<=8) -> shop_solo_enter -> shop_solo_act -> shop_homing_exit -> SUCC_EXIT
zero_spend_guard: P0 铁律：严格正白名单非钻货币/免费，未知货币即刻 fail-closed (shop_hazard_blocked)，全购买/刷新均带 commit=true 与 >=24px 禁区安全距
review_notes: "✅ 已落地（Wave 56.45 / ISS-c0330fb1）：Col 0 共享叶子 S10_shop 建成并通过 PR #48 L1 四场景（含状态作用域 spendHazards）与 strict 零消费门禁。"
```

---

## 架构层 F：S8 通用免费加速弹窗安全加速器共享原语 (`shared_accel.lua`)

- **源文件**：[shared_accel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_accel.lua)（Wave 56.46 / Col 0 Leaf-First Campaign #4 / `ISS-c957a416`）
- **核心能力与 P0 零耗钻加速铁律（Fail-Closed）**：
  - `isAccelModalOpen(r, anchors, opts)`：跨分辨率识别加速弹窗（`建造加速` / `士兵训练加速` / `研究加速` / `治疗加速`：`modal_speedup_empty_prompt` / `modal_speedup_header` / `btn_speedup_use_blue` / `btn_speedup_oneclick_blue`，严格排除主城/野外 HUD）。
  - `isDiamondSpeedupHazard(r, anchors, opts)`：区分阻塞式全屏钻石/现金弹窗（立即 fail-closed 停发 `accel_hazard_blocked`）与加速弹窗左下角共位黄钮「立即完成 💎」（通过左侧半区几何护栏 + 动态 `btn_instant_finish_diamond_bottom` 距离校验强制 `>= 24px` 隔离）。
  - `stepAccelerate(r, anchors, nav, tracker, state, opts)` & `exitAccelModal(...)`：正白名单只点免费蓝「使用」（`btn_speedup_use_blue`），全部不可逆加速券消耗带 `{ commit = true }` + `r.captureEvidence("accel_before_commit")` 支持 PR #48 `dryCommit` 拦截；遇到 `modal_speedup_empty_prompt` 或无免费券即刻发 `accel_no_free_coupons` 写 `r.persistSet` 并经 `modal_upgrade_close_x` / `key("back")` 优雅退场。
  - `registerSoloTestFlow(rt, tracker, anchors, opts)`：仅在 `soloModule == "accel"` / `"shared_accel"` 时激活的 PR #48 三段式归位单测驱动（`homing_to_city` 含 `homing_key_back_fallback` → `accel_solo_enter` 经快捷队列跳忙队列开加速窗，无忙队列发 `accel_no_active_queue` 秒退 → `accel_solo_act` `{ commit = true, maxUses = 1 }` → `accel_homing_exit` → `SUCC_EXIT`）。
  - **已接入复用模块**：`mod_city_ops.lua`（建造/训练加速步骤）、`mod_accel_ops.lua`（四线免费加速编排器）。

```yaml
module: shared_accel
source: modules/whiteout/shared_accel.lua
status: stable
trigger: 共享原语（由 mod_city_ops 建造/训练加速及后续科技/医务所加速复用；soloModule="accel" 时进入三段式归位单测）
primitives:
  - isAccelModalOpen / isDiamondSpeedupHazard: cross-res speedup modal detection + fail-closed diamond/US$ hazard shield
  - stepAccelerate / exitAccelModal: whitelisted free blue 使用 with captureEvidence + commit=true + >=24px left-diamond exclusion + clean empty exit
  - registerSoloTestFlow: homing_to_city (<=8) -> accel_solo_enter -> accel_solo_act -> accel_homing_exit -> SUCC_EXIT
zero_spend_guard: P0 铁律：严禁点击黄色「立即完成 💎」/「购买并使用」，强制 >=24px 安全距与无券秒退 accel_no_free_coupons
review_notes: "✅ 已落地（Wave 56.46 / ISS-c957a416）：Col 0 共享叶子 S8_accel 建成并通过 PR #48 L1 四场景（含状态作用域 spendHazards）与 strict 零消费门禁。"
```

---

## 架构层 G：S5 左侧快捷队列三标签状态感知共享原语 (`shared_queue.lua`)

- **源文件**：[shared_queue.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_queue.lua)（Wave 56.47 / Col 0 Leaf-First Campaign #5 · 9/10 共享叶子 / `ISS-cd8f0967`）
- **核心能力与 P0 零消费护栏**：
  - `hasQuickQueueTab(r, anchors)` & `isDrawerOpen(r, anchors)` & `openDrawer`/`closeDrawer`：统一判断快捷队列是否解锁（低本未解锁发 `queue_not_unlocked` 写持久化冷却优雅退场）并安全开关抽屉。
  - `switchTab(r, anchors, "city" | "wilderness" | "daily")`：跨三分辨率在「城镇」「野外」「日常」三标签间确定性切换。
  - `readCitySnapshot(r, anchors)` / `readWildernessSnapshot(r, anchors)` / `readDailySnapshot(r, anchors)`：结构化读取建造队列1、学院科研、兵营训兵、医务所伤兵气泡、野外行军队列、日常竞技场红点与第 2 队列雇佣风险标志。
  - `jumpToQueueRow(r, anchors, targetAnchor, opts)`：严格白名单跳转，支持 `{ commit = true }` + `r.captureEvidence("queue_before_commit")` 供 PR #48 `dryCommit` 拦截，几何与弹窗双防硬屏蔽第 2 建造队列黄色雇佣按钮 (`>= 24px`)。
  - `registerSoloTestFlow(rt, tracker, anchors, opts)`：仅在 `soloModule == "queue"` / `"shared_queue"` 时激活的 PR #48 三段式归位单测驱动（`homing_to_city` → `queue_solo_enter` → `queue_solo_act` 读取城镇+日常快照并做安全跳转预演 → `queue_homing_exit` → `SUCC_EXIT`）。
  - **已接入复用模块**：`mod_arena.lua`（`sEnter` 日常标签入口）、`shared_accel.lua`（`accel_solo_enter` 忙队列跳转）、`mod_accel_ops.lua`（四线忙队列优先级读取与跳转）。

```yaml
module: shared_queue
source: modules/whiteout/shared_queue.lua
status: stable
trigger: 共享原语（由 mod_arena / shared_accel 复用；soloModule="queue" 时进入三段式归位单测）
primitives:
  - hasQuickQueueTab / isDrawerOpen / openDrawer / closeDrawer: drawer lifecycle + low-Furnace queue_not_unlocked guard
  - switchTab: cross-res 3-tab switching (city | wilderness | daily)
  - readCitySnapshot / readWildernessSnapshot / readDailySnapshot: structured queue status probes
  - jumpToQueueRow: whitelisted jump with captureEvidence + commit=true + >=24px 2nd-builder-hire hard shield
  - registerSoloTestFlow: homing_to_city (<=8) -> queue_solo_enter -> queue_solo_act -> queue_homing_exit -> SUCC_EXIT
zero_spend_guard: P0 铁律：只读探测 + 白名单安全跳转，硬隔离第 2 建造队列黄色雇佣区与钻石按钮（>=24px）
review_notes: "✅ 已落地（Wave 56.47 / ISS-cd8f0967）：9/10 Col 0 共享叶子 S5_queue 建成并通过 PR #48 L1 四场景与 strict 零消费门禁。"
```

---

## 架构层 H：S7 通用野外行军、免费体力与集结派兵共享原语 (`shared_march.lua`)

- **源文件**：[shared_march.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_march.lua)（Wave 56.48 / Col 0 Leaf-First Campaign #6 · **10/10 共享基础设施叶子全收官** / `ISS-a9ff65cc`）
- **核心能力与 P0 零消费行军铁律（Fail-Closed）**：
  - `isOnWorldMap` / `isMarchDeployScreen`（复用 `shared_formation.detectMode` 并严排兵营 `isBarracksScreen`）/ `isMarchQueueFull`（复用 `shared_queue.readWildernessSnapshot`）/ `isWildernessLocked` / `isMarchSpendHazard`。
  - `tryFreeStaminaCan(r, anchors, state, opts)`：严格正白名单免费背包体力罐头补充（带 `{ commit = true }` + `captureEvidence("march_before_stamina_can")`），无免费罐头即刻发 `march_stamina_low_no_free` 绝不点钻石买体力。
  - `stepMarchDeploy(r, anchors, nav, tracker, state, opts)` & `stepRallyJoinOrSearch(...)` & `exitToCity(...)`：统一野外搜索/选点/集结加入与出征提交（`btn_world_gather_deploy_blue` / `btn_world_march_deploy_blue` 全带 `{ commit = true }` + `captureEvidence("march_before_commit")` 支持 PR #48 `dryCommit`），队列满自动写 `180s` 冷却并无残留退回主城。
  - `registerSoloTestFlow(rt, tracker, anchors, opts)`：仅在 `soloModule == "march"` / `"shared_march"` 时激活的 PR #48 三段式归位单测驱动（`homing_to_city` → `march_solo_enter` 切野外→放大镜→搜索→目标点 → `march_solo_act` `{ commit = true }` → `march_homing_exit` 经 `hud_city_btn` 回主城 → `SUCC_EXIT`）。
  - **已接入复用模块**：`mod_city_ops.lua`（`registerWorldGatherFlow` 出征与满队退场）。

```yaml
module: shared_march
source: modules/whiteout/shared_march.lua
status: stable
trigger: 共享原语（由 mod_city_ops.registerWorldGatherFlow 及后续集结/讨伐模块复用；soloModule="march" 时进入三段式归位单测）
primitives:
  - isOnWorldMap / isMarchDeployScreen / isMarchQueueFull / isWildernessLocked / isMarchSpendHazard
  - tryFreeStaminaCan: strict whitelisted free backpack stamina can with commit=true (fail-closed)
  - stepMarchDeploy / stepRallyJoinOrSearch / exitToCity: unified world search/rally/deploy with captureEvidence + commit=true
  - registerSoloTestFlow: homing_to_city (<=8) -> march_solo_enter -> march_solo_act -> march_homing_exit -> SUCC_EXIT
zero_spend_guard: P0 铁律：全出征与免费体力罐头带 commit=true，严禁钻石买体力/钻加速行军/召回令/现金弹窗（>=24px）
review_notes: "✅ 已落地（Wave 56.48 / ISS-a9ff65cc）：10/10 共享叶子全收官 S7_march 建成并通过 PR #48 L1 四场景与 strict 零消费门禁。"
```

---

## 业务模块详解（全 21 个子模块）

---

### 模块 23：游荡商人 / 神秘商店零消费兑换 (`mod_store.lua` / `N_store`)

- **源文件**：[mod_store.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_store.lua)（Wave 56.49 / Phase 2 首个新业务模块 / `ISS-6ab1341b`，组合复用 `S10_shop` [shared_shop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_shop.lua)）
- **核心流程与 P0 零耗钻铁律**：
  - 主城底部 `hud_btn_bag` 与 `hud_btn_alliance` 中点直达 `商店`，若默认落入 `VIP商店`（低本 Tab 1 为 `游荡商人`）或 `神秘商店`（Lv.15+ Tab 2 为 `游荡商人`），由 `store_tab_vendor_inactive` 自动切页至 `游荡商人`（`ui_panel_store_storevendorpanel`），并以 `store_vendor_screen_marker` 强核验；未解锁或非游荡页立即退回并写 `>= 4h` 冷却。
  - **正白名单可负担 4 种基础资源兑换 + 落指前红字价拦截**：按序扫描 `store_vendor_price_meat_safe`（`resource.meat`）、`store_vendor_price_wood_safe`（`resource.wood`）、`store_vendor_price_coal_safe`（`resource.coal`）、`store_vendor_price_iron_safe`（`resource.iron`），绝不匹配蓝色钻石 `💎`；落指前先在对应槽位价格框内检索 `store_vendor_price_unaffordable_red`，若为红字买不起则 0 误触跳过并经 `STORE_SLOT_BANDS` 分格扫描同币种其余可负担槽位；全操作经 `r.canSpend`+`r.commitSpend`（`{ commit = true }`）+ `captureEvidence("store_before_commit")` 与 `delay + 950ms` 重扫，配同槽防卡护栏（`sameSlotStreak >= 2`，免费刷新后自动清零）。
  - **严格绿底 0 钻免费刷新**：组合调用 `shared_shop.tryFreeRefresh`，仅点击亮绿 `btn_store_vendor_free_refresh`（`y1=420` 贯通 20:9 `y=668` 与 16:9 `y=530`，`{ commit = true }`），绝不触碰黄色钻石付费刷新与右上角 `+`。
  - **单测驱动**：`soloModule == "store"` / `"nomadic_merchant"` / `"mysterious_store"` 激活 PR #48 三段式归位单测（`10/10` 场景，含 16:9 VIP 切页、木/铁安全槽、红字槽跳过分格兜底与 `y=530` 免费刷新）。

```yaml
module: store
source: modules/whiteout/mod_store.lua
status: stable
trigger: 低优先级周期巡检（快捷队列已解锁 + 4h 持久化冷却，绝不饿死主城 F25 支柱；soloModule="store" 直入三段式归位单测）
anchors:
  - store_vendor_screen_marker (M.STORE, 2/2 TP, 0 FP)
  - store_tab_vendor_inactive (M.STORE, bottom, Tab1+Tab2 2/2 TP, 0/1,739 FP)
  - btn_store_vendor_free_refresh (M.STORE, top_right, y1=420, 6/6 TP incl. 16:9 y=530, 0/1,735 FP)
  - store_vendor_price_meat_safe (M.STORE, top, 4/4 TP, 0/1,737 FP)
  - store_vendor_price_wood_safe (M.STORE, top, 1/1 TP, 0/1,740 FP)
  - store_vendor_price_coal_safe (M.STORE, top, 1/1 TP, 0/1,740 FP)
  - store_vendor_price_iron_safe (M.STORE, top, 1/1 TP, 0/1,738 non-shop FP)
  - store_vendor_price_unaffordable_red (M.STORE, top, 6/6 store red TP + 5 Alliance Shop red TP; per-slot scoped pre-tap guard)
zero_spend_guard: P0 铁律：仅买正白名单可负担基础资源槽（落指前红字拦截）与绿底免费刷新，全操作带 commit=true，严禁钻石槽/黄刷新/现金包（>=24px）
review_notes: "✅ 已加固（Wave 56.84 / Ops Wave 49）：补齐木/铁安全槽、落指前红字不可负担拦截、6 槽分格兜底、16:9 免费刷新与 Tab-1/Tab-2 游荡商人切页，10/10 单测全绿。"
```

---

### 模块 25：周期冲榜 & 宠物/转盘免费领奖 (`mod_ranked_events.lua` / `N_ranked_events`)

- **源文件**：[mod_ranked_events.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_ranked_events.lua)（Wave 56.53 / Phase 2 #5 / `ISS-4baea864`，组合复用 `S9_event_claim` [shared_event_claim.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_event_claim.lua)）
- **核心流程与 P0 零耗钻铁律**：
  - 经 `shared_event_claim.hasEventHudEntry` 进常规活动中心（绝不点 `超值活动` / `储值` / 宝石礼包），复用 `shared_event_claim.stepClaim` 扫描红点页签与免费阶段箱/积分奖（`{ commit = true }`，发 `ranked_event_claimed` / `milestone_chest_claimed`）。
  - **P0 幸运大转盘付费抽主动拦截**：通过 `hazard_turntable_paid_spin_yellow`（`0/499` FP）主动识别 `0` 幸运币时的黄色 `转动1次 [🪙 1]` 付费抽按钮并即刻跳过（`ranked_events_paid_tab_skipped`），同时屏蔽 `最强王国` 商店车、`幸运币补给`、战令右列与顶部 `+`（`>= 24px` 净距），全部领完后写 `>= 3h` (`10800s`) 持久化冷却。
  - **单测驱动**：`soloModule == "ranked_events"` / `"mod_ranked_events"` 激活 PR #48 三段式归位单测（`homing_to_city` → `ranked_events_solo_enter` → `ranked_events_solo_act` → `ranked_events_homing_exit` → `SUCC_EXIT`）。

```yaml
module: ranked_events
source: modules/whiteout/mod_ranked_events.lua
status: stable
trigger: 低优先级周期巡检（快捷队列已解锁 + 3h 持久化冷却；soloModule="ranked_events" 直入三段式归位单测）
anchors:
  - ranked_event_svs_stage_marker (M.DAILY, center, 2/2 TP, 0/498 FP)
  - ranked_event_turntable_marker (M.DAILY, center, 1/1 TP, 0/499 FP)
  - hazard_turntable_paid_spin_yellow (M.DAILY, bottom_left P0 GUARD ONLY, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：仅领免费阶段箱与积分奖，主动跳过黄色付费转盘抽与付费战令/商店（>=24px），全领取带 commit=true
review_notes: "✅ 已落地（Wave 56.53 / ISS-4baea864）：N_ranked_events 组合 S9_event_claim 建成并通过 PR #48 L1 四场景与 strict 零消费门禁。"
```

---

### 模块 26：联盟 8 小时自动加入集结开启与定时续期 (`mod_auto_rally.lua` / `N_auto_rally`)

- **源文件**：[mod_auto_rally.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_auto_rally.lua)（Wave 56.54 / Phase 2 #6 / `ISS-6639e52a` — **26 / 39 = 66.7% 里程碑！**）
- **核心流程与 P0 零耗钻铁律**：
  - 主城点底部「联盟」(`hud_btn_alliance`) → 「联盟战争」(`btn_alliance_war_tile`) → 底部蓝「自动加入」(`btn_alliance_war_auto_join`) → 识别 `worldmarchautojoinsettingpanel` (`auto_rally_setting_marker`)。
  - **幂等双态**：未开启时右侧显示亮蓝「开启」(`btn_auto_rally_enable_blue`, `x=1005, y=2580`)，经 `captureEvidence("auto_rally_before_commit")` + `{ commit = true }` 开启并发 `auto_rally_enabled` / `auto_rally_renewed` + 写 7.5h (`27000s`) 持久化续期冷却；已开启时右侧「开启」置灰不命中，绝不误触左侧「停止」钮，直接发 `auto_rally_already_active` + 关 X 退城。
  - **P0 零消费与容错**：严禁触碰 `BtnShop`、VIP/行军队列雇佣、钻石加速/召回令及左侧「停止」(`>= 24px`)；无盟或低本未解锁优雅发 `auto_rally_no_alliance` / `auto_rally_locked` 退避。
  - **单测驱动**：`soloModule == "auto_rally"` / `"mod_auto_rally"` 激活 PR #48 三段式归位单测（`homing_to_city` → `auto_rally_solo_enter` → `auto_rally_solo_act` → `auto_rally_homing_exit` → `SUCC_EXIT`）。

```yaml
module: auto_rally
source: modules/whiteout/mod_auto_rally.lua
status: stable
trigger: 低优先级 7.5h (27000s) 定时巡检续期（soloModule="auto_rally" 直入三段式归位单测）
anchors:
  - btn_alliance_war_tile (M.DAILY, top_left, 5/5 TP, 0 FP)
  - alliance_war_screen_marker (M.DAILY, top_right, 2/2 TP, 0/498 FP)
  - btn_alliance_war_auto_join (M.DAILY, bottom, 2/2 TP, 0/498 FP)
  - auto_rally_setting_marker (M.DAILY, center, 1/1 TP, 0/499 FP)
  - btn_auto_rally_enable_blue (M.DAILY, center, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：仅在未开启时点右侧蓝「开启」(commit=true)，已开启绝不点左「停止」，严禁 BtnShop / 钻买体力与行军队列 (>=24px)
review_notes: "✅ 已落地（Wave 56.54 / ISS-6639e52a）：N_auto_rally 建成推动全模块地图达 26/39 = 66.7% 里程碑！"
```

---

### 模块 27：大使馆互助、日常待办绿勾免费领与零存钻银行护栏 (`mod_bank_embassy.lua` / `N_bank_embassy`)

- **源文件**：[mod_bank_embassy.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_bank_embassy.lua)（Wave 56.55 / Phase 2 #7 / `ISS-d7e35e8d` — **27 / 39 = 69.2%!**，组合复用 `S5_queue` [shared_queue.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_queue.lua)）
- **核心流程与 P0 零耗钻铁律**：
  - 主城发现大使馆互助绿色握手气泡 (`btn_city_embassy_help_bubble`) 时经 `{ commit = true }` 一键免费互助 (`embassy_helped`)；展开快捷队列切至 Tab 3「日常」(`quick_queue_tab_daily_active`)，仅点免费绿色勾号按钮 (`btn_qq_daily_todo_claim_green`：每日活跃激励/仓库补给/丰盛的招待，绝不误触竞技场蓝箭头 `💎 5/5`)。
  - **Wave 56.105 (`丰盛的招待` 免费 +120 体力宴)**：若点击日常绿勾后打开 `qq_daily_feast_modal_marker`（`M.isFeastModalOpen`），在 `todoClaims > 0`（或单测 `allowDirectFeast`）时经 `tapWhitelistedCommit("btn_qq_daily_feast_claim_green")` 安全领取或 `dryCommit` 预演（发 `feast_stamina_claimed` / `feast_stamina_dry_commit`），无绿钮或退窗阶段经左上幕布安全退出，0 消费 0 滞留。
  - 若处于「城镇增益」(`city_buff_screen_marker`) 仅只读巡检发 `buff_overview_inspected` 立即退出（绝不碰付费护盾/随机迁城）；银行默认硬锁 **`allowBankDeposit = false`**（发 `bank_deposit_blocked_zero_spend`，绝不扣减主城钻石余额），完成后写 `>= 4h` (`14400s`) 持久化冷却。
  - **单测驱动**：`soloModule == "bank_embassy"` / `"mod_bank_embassy"` 激活 PR #48 三段式归位单测（`homing_to_city` → `bank_embassy_solo_enter` → `bank_embassy_solo_act` → `bank_embassy_homing_exit` → `SUCC_EXIT`）。

```yaml
module: bank_embassy
source: modules/whiteout/mod_bank_embassy.lua
status: stable
trigger: 低优先级 4h (14400s) 定时内政巡检（soloModule="bank_embassy" 直入三段式归位单测）
anchors:
  - btn_city_embassy_help_bubble (M.DAILY, bottom_right, cross-res 5/5 TP, 0 FP)
  - btn_qq_daily_todo_claim_green (M.DAILY, left, cross-res 5/5 TP, 0 FP)
  - qq_daily_feast_modal_marker (M.DAILY, center, 3-res 7/7 TP, 0/2,107+0/122 FP)
  - btn_qq_daily_feast_claim_green (M.DAILY, center, 3-res 7/7 TP, 0/2,107+0/122 FP)
  - city_buff_screen_marker (M.DAILY, top_left, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：allowBankDeposit=false 默认严禁锁钻存款，严禁付费城增护盾/迁城/Top-Up，btn_qq_daily_feast_claim_green 严格门控于 qq_daily_feast_modal_marker 下，全领取带 commit=true (>=24px)
review_notes: "✅ 已落地（Wave 56.55 + Wave 56.105）：新增 `丰盛的招待` 免费 +120 体力弹窗 `dryCommit` 兼容领取与安全退幕！"
```

---

### 模块 28：领主档案与 F22+ 统帅装备/宝石 (`mod_player.lua` / `N_player`)

- **源文件**：[mod_player.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_player.lua)（Wave 56.56 / Phase 2 #8 / `ISS-6f2cc729` — **28 / 39 = 71.8% 突破 70% 里程碑！**）
- **核心流程与 P0 零耗钻铁律**：
  - 主城点左上领主头像 (`hud_chief_avatar_top_left`，跨分辨率验证 `phone` 20:9 + `mumu1` 16:9 无刘海 `0%` FP) 进入「领主档案」(`player_main_screen_marker`)。
  - F22+ 统帅装备/宝石及免费档案领奖经 `{ commit = true }` + `captureEvidence("player_before_commit")` 安全执行；前 22 本装备未解锁时发 `player_profile_checked` + `player_gear_locked` 并写 `>= 6h` (`21600s`) 持久化冷却优雅退城（0 空转）。
  - **P0 硬禁区**：严格禁止触碰 **`BtnReName` 铅笔改名钮** (`[1180..1340, 1765..1920]` 耗钻改名)、顶部钻石 `+`、付费头像框/礼包与钻买体力/材料 (`>= 24px`)。
  - **单测驱动**：`soloModule == "player"` / `"mod_player"` 激活 PR #48 三段式归位单测（`homing_to_city` → `player_solo_enter` → `player_solo_act` → `player_homing_exit` → `SUCC_EXIT`）。

```yaml
module: player
source: modules/whiteout/mod_player.lua
status: stable
trigger: 低优先级 6h (21600s) 领主档案与统帅装备巡检（soloModule="player" 直入三段式归位单测）
anchors:
  - hud_chief_avatar_top_left (M.DAILY, top_left, cross-res 5/5 TP, 0 FP)
  - player_main_screen_marker (M.DAILY, center, 3/3 TP, 0/497 FP)
  - player_troops_overview_marker (M.DAILY, top_left, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：严禁 BtnReName 钻改名 / 钻买体力 / 付费头像框 / 材料钻补齐，全升级带 commit=true (>=24px)
review_notes: "✅ 已落地（Wave 56.56 / ISS-6f2cc729）：N_player 建成突破 70% 里程碑达 28/39 = 71.8% + 101 runtime edges！"
```

---

### 模块 29：巨熊狩猎（狩猎陷阱）与疯狂乔伊 (`mod_trap_joy.lua` / `N_trap_joy`)

- **源文件**：[mod_trap_joy.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_trap_joy.lua)（Wave 56.58 / Phase 2 #9 / `ISS-40ad78c1` — **29 / 39 = 74.4%!**，100% `rt.persist` Clean-VM Ready，组合 `shared_march` & `shared_event_claim`）
- **核心流程与 P0 零耗钻/禁官阶误触铁律**：
  - 主城 → 底部「联盟」(`hud_btn_alliance`) → 「联盟领地」(`btn_alliance_territory_tile`) → Tab 3「特殊建筑」(`(1015, 365, top_right)`) 识别 `狩猎陷阱1/2` (`trap_special_building_icon` / `trap_cooldown_timer_marker`)。
  - 仅在白名单免费成就箱/免费箭矢强化存在时经 `{ commit = true }` + `captureEvidence("trap_joy_before_commit")` 安全领取；非活动窗口/冷却中优雅发 `trap_not_open` / `joy_not_open`（无盟发 `trap_joy_locked`）并写 3h (`10800s`) `rt.persist` 冷却退城。
  - **P0 硬禁区**：严禁触碰联盟活动商店、钻买箭矢、钻迁城/秒疗及 R4/R5 官阶开启巨熊按钮 (`>= 24px`)。
  - **单测驱动**：`soloModule == "trap_joy"` / `"mod_trap_joy"` 激活 PR #48 三段式归位单测（`homing_to_city` → `trap_joy_solo_enter` → `trap_joy_solo_act` → `trap_joy_homing_exit` → `SUCC_EXIT`）。

```yaml
module: trap_joy
source: modules/whiteout/mod_trap_joy.lua
status: stable
trigger: 低优先级 3h (10800s) 联盟活动窗口巡检（soloModule="trap_joy" 直入三段式归位单测）
anchors:
  - trap_special_building_icon (M.DAILY, top_left, 1/1 TP, 0/499 FP)
  - trap_cooldown_timer_marker (M.DAILY, top_left, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：严禁活动商店/钻买箭矢/钻迁城/R4开启，全领奖带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.58 / ISS-40ad78c1）：N_trap_joy 建成达 29/39 = 74.4% + 106 runtime edges + Clean-VM 0 globals！"
```

---

### 模块 30：雇佣兵荣耀与联盟争霸赛/联盟对决 (`mod_merc_duel.lua` / `N_merc_duel`)

- **源文件**：[mod_merc_duel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_merc_duel.lua)（Wave 56.59 / Phase 2 #10 / `ISS-fd177f37` — **30 / 39 = 76.9% 四分之三里程碑达成！**，100% `rt.persist` Clean-VM Ready，组合 `shared_march` & `shared_event_claim`）
- **核心流程与 P0 零耗钻铁律**：
  - 主城 → 右上「常规活动」(`hud_btn_events_top`) → Tab 3「联盟争霸赛」(`alliance_duel_tab_icon`) → 确认 `alliance_duel_screen_marker`（红骑士雕像）。
  - 仅在白名单免费积分箱/免费求助领奖存在时经 `{ commit = true }` + `captureEvidence("merc_duel_before_commit")` 安全领取；整备期或非窗口期优雅发 `merc_not_open` / `duel_not_open`（无盟发 `merc_duel_locked`）并写 3h (`10800s`) `rt.persist` 冷却退城。
  - **P0 硬禁区**：严禁触碰联盟争霸赛左侧活动商店车 (`[100..255, 2240..2410]`)、钻买体力、付费复活/加速礼包与转盘付费抽 (`>= 24px`)。
  - **单测驱动**：`soloModule == "merc_duel"` / `"mod_merc_duel"` 激活 PR #48 三段式归位单测（`homing_to_city` → `merc_duel_solo_enter` → `merc_duel_solo_act` → `merc_duel_homing_exit` → `SUCC_EXIT`）。

```yaml
module: merc_duel
source: modules/whiteout/mod_merc_duel.lua
status: stable
trigger: 低优先级 3h (10800s) 雇佣兵与联盟对决巡检（soloModule="merc_duel" 直入三段式归位单测）
anchors:
  - alliance_duel_tab_icon (M.DAILY, top_right, 2/2 TP, 0/498 FP)
  - alliance_duel_screen_marker (M.DAILY, center, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：严禁左侧活动商店车/钻买体力/付费复活/转盘付费抽，全领奖带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.59 / ISS-fd177f37）：N_merc_duel 建成突破 30/39 = 76.9% 四分之三里程碑 + 109 runtime edges + Clean-VM 0 globals！"
```

---

### 模块 31：四线免费加速闭环编排器（建/研/训/治） (`mod_accel_ops.lua` / `N_accel_ops`)

- **源文件**：[mod_accel_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_accel_ops.lua)（Wave 56.60 / Phase 2 #11 / `ISS-ae4942b2` — **31 / 39 = 79.5% 建成 + 114 runtime edges！**，100% `rt.persist` Clean-VM Ready，组合 `shared_queue` (`S5_queue`) + `shared_accel` (`S8_accel`) + `common_nav` (`rt.persist`)）
- **四线优先级与核心流程**：
  1. **医务所治疗 (`hospital`)** → 检测医务所治疗加速 CTA 或主城伤兵气泡 → `accel_ops_hospital_boosted`
  2. **建造 / 大熔炉 (`build`)** → 快捷队列 `城镇` `quick_queue_builder1_busy_go`（严格排除空闲与二队雇佣）→ 径向/面板加速 → `accel_ops_build_boosted`
  3. **学院科技 (`research`)** → 快捷队列 `城镇` `quick_queue_research_busy_go`（0/296 FP，含暗进度条特征严格排除空闲科研行）→ `btn_building_radial_speedup` → `研究加速` → `accel_ops_research_boosted`
  4. **兵营训兵 (`troops`)** → 快捷队列 `城镇` `quick_queue_troop_busy_go`（0/295 FP，`y1=1431 >= 26px` 隔离二队雇佣区）→ `btn_building_radial_speedup` → `士兵训练加速` → `accel_ops_troops_boosted`
- **P0 零耗钻加速铁律与遥测**：
  - 全部免费蓝钮「使用」消耗严格委托 `shared_accel.stepAccelerate` 并携带 `{ commit = true }` + `r.captureEvidence("accel_ops_before_commit")`，单趟上限 `maxSpeedupsPerVisit = 6`（单测 `1`）与溢出确认自动熔断。
  - **P0 硬禁区 (`>= 24px`)**：严禁触碰加速窗左侧黄色「立即完成 💎」(`btn_diamond_instant_yellow` / `btn_instant_finish_diamond_bottom`)、黄色「购买并使用」(`btn_buy_use_yellow`)、底部「一键补齐所有」、建筑径向 `⚡ 立即完成` (`[490..700, 2020..2260]`)、医务所 `BtnCompleteNow` 与二队雇佣 (`modal_hire_builder_queue` / `[660..875, 1265..1405]`)。
  - 每次免费加速输出 `accel_ops_speedup_used` + 对应分线事件；空背包/全空闲/低本未解锁立即经 `shared_accel.exitAccelModal` 关闭弹窗，输出 `accel_ops_no_speedups` / `accel_ops_no_active_queue` / `accel_ops_locked` 并持久化 `1800s`–`3600s` `rt.persist` 冷却 (`accel_ops_done_ts`)。
  - **单测驱动**：`soloModule == "accel_ops"` / `"mod_accel_ops"` 激活 PR #48 三段式归位单测（`homing_to_city` → `accel_ops_solo_enter` → `accel_ops_solo_act` → `accel_ops_homing_exit` → `SUCC_EXIT`）。

```yaml
module: accel_ops
source: modules/whiteout/mod_accel_ops.lua
status: stable
trigger: 低优先级 30m–60m (1800s–3600s) 四线免费加速巡检（医务所→建造→科研→训兵；soloModule="accel_ops" 直入三段式归位单测）
anchors:
  - quick_queue_troop_busy_go (M.CITY_OPS, left, 5/5 TP, 0/295 FP, y1=1431 >= 26px below 2nd Queue Hire)
  - quick_queue_research_busy_go (M.CITY_OPS, left, 4/4 TP, 0/296 FP)
zero_spend_guard: P0 铁律：严禁黄底立即完成💎/购买并使用/一键补齐所有/径向⚡立即完成/医务所BtnCompleteNow/二队雇佣，全消耗带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.60 / ISS-ae4942b2）：N_accel_ops 建成达 31/39 = 79.5% + 114 runtime edges + Clean-VM 0 globals！"
```

---

### 模块 32：野外坐标收藏夹巡检与安全跳转 (`mod_favorites.lua` / `N_favorites`)

- **源文件**：[mod_favorites.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_favorites.lua)（Wave 56.61 / Phase 2 #12 / `ISS-d710ef55` — **80%+ 里程碑突破：32 / 39 = 82.1% 建成 + 118 runtime edges！**，100% `rt.persist` Clean-VM Ready，组合 `common_nav` (`S1_hub`/`S2_nav`) + `shared_march` (`S7_march`)）
- **核心流程（Lead `phone` `1440×3200` `wave26_phone_01..07.png` 实证）**：
  1. 主城 HUD → `hud_world_btn` 切野外地图（冷切野外给足 `12` 拍×`500ms` 过渡等待）→ 点击底部坐标栏右侧金色星标按钮 `world_btn_favorites_star`（`(995, 2770)`，`bottom` 锚定）进入「收藏夹」`ui_panel_favorites_favoritebookmarkpanel`（`favorites_panel_screen_marker`，5 标签页：`全部`/`中立`/`友好`/`敌对`/`联盟`）。
  2. **非空收藏行安全跳转**：命中 `favorites_bookmark_row_jump`（卡片蓝底分享六边形 `mail_icon_003` + 冰白卡片内框，`tapOffset = { -768, 15 }` 精准落点左侧蓝色下划线坐标 `X:... Y:...`，距离右侧删除/编辑/分享/勾选按钮 `>= 395px`，全行含 720p 下半屏收藏行无误伤）→ 经 `{ commit = true }` + `r.captureEvidence("favorites_before_commit")` 安全平移地图镜头并输出单条去重 `favorites_jumped`（1 跳 = 1 计数）。
  3. **空列表 / 未解锁优雅退避**：命中 `favorites_empty_marker`（`暂无标签` 六瓣雪花水印，绝不伪造 `favorites_synced`）发 `favorites_empty`；野外或星标未解锁发 `favorites_locked`；全部路径均通过 `nav.persistSet(r, "favorites_done_ts", os.time())` 持久化 `4h` (`14400s`) 冷却后经 `<` 与 `hud_city_btn`（含切回主城 4 拍×`500ms` 静默缓冲，绝不提前发 `key: back` 误弹确认窗）干净返回主城。
- **P0 零消费与反误删铁律 (`>= 24px`)**：
  - 严禁触碰行内右侧删除 `BtnDel` (`[875..975]`)、底部批量删除 `BtnDelete` (`[428..1013, 2957..3146]`)、编辑 `BtnEdit` (`[1020..1125]`)、分享 `BtnShare` (`[1175..1275]`)、勾选 `BtnTick` (`[1280..1360]` / `[1314..1404, 3000..3090]`)、详情页高迁/迁城 `BtnTran` (`[1160..1340, 1700..1860]`) 以及一切钻石/现金弹窗。
  - **单测驱动**：`soloModule == "favorites"` / `"world_favorites"` / `"mod_favorites"` 激活 PR #48 三段式归位单测（`homing_to_city` → `favorites_solo_enter` → `favorites_solo_act` → `favorites_homing_exit` → `SUCC_EXIT`）。

```yaml
module: favorites
source: modules/whiteout/mod_favorites.lua
status: stable
trigger: 低优先级 4h (14400s) 野外坐标收藏夹巡检（soloModule="favorites" / "world_favorites" 直入三段式归位单测）
anchors:
  - world_btn_favorites_star (M.FAVORITES, bottom, 5/5 TP, 0/495 FP)
  - favorites_panel_screen_marker (M.FAVORITES, top, 3/3 TP, 0/497 FP)
  - favorites_bookmark_row_jump (M.FAVORITES, top_right, tapOffset={-768,15}, 2/2 TP, 0/498 FP)
  - favorites_empty_marker (M.FAVORITES, center, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：严禁 BtnDel/BtnDelete 误删、BtnTran 迁城、BtnEdit/BtnShare/BtnTick 及任何钻石/现金弹窗，跳转带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.61 / ISS-d710ef55）：N_favorites 突破 80%+ 里程碑达 32/39 = 82.1% + 118 runtime edges + Clean-VM 0 globals！"
```

---

### 模块 33：跨日活动统筹与资源囤/冲策略编排 (`mod_macro_plan.lua` / `N_macro_plan`)

- **源文件**：[mod_macro_plan.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_macro_plan.lua)（Wave 56.62 / Phase 2 #13 / `ISS-20d3cdcd` — **33 / 39 = 84.6% 建成 + 122 runtime edges！**，100% `rt.persist` Clean-VM Ready，组合 `common_nav` (`S1_hub`/`S2_nav`) + `shared_event_claim` (`S9_event_claim`)，并向 `mod_accel_ops` 与 `mod_autoloop` 暴露只读策略接口 `getStrategy` / `shouldHoardSpeedups` / `isPushTarget` / `getPolicySnapshot`）
- **核心流程（Lead `phone` `1440×3200` `wave27_phone_01..09.png` 实证）**：
  1. 主城 HUD → 无红点依赖的三分辨率 `常规活动` 入口 `hud_btn_events_regular`（严格位于 `超值活动` 上方；同时兼容 `signal_hud_events_regular_red`/`_16x9`）→ 冷开活动中心给足 `12` 拍×`500ms` 过渡等待。
  2. **限时冲榜主题探测与日历同步**：跨 20:9 / 16:9 / 720p 无刘海全页签由 `events_regular_title_3res` 识别常规活动页，按无损视觉锚点探测当期主题（`最强王国` `mostlords_svs` / `最强领主` `mostlords_hall` / `联盟争霸赛` `alliance_duel` / `幸运大转盘` `hero_wheel` / 默认 `normal_growth`）；若顶部标签栏自动右滚隐藏了 Tab 1 `日历`，按屏幕纵横比在标签栏内有界右滑最多 `3` 次（`x: 220→990`，20:9 `y=408` / 16:9&720p `y=290`，严距右上钻石栏 `>=50px`/`>=35px`）露出 `日历`，再经 `{ commit = true }` + `r.captureEvidence("macro_plan_before_commit")` 安全点击 `event_calendar_tab_icon` 完成跨日策略同步。
  3. **跨日策略持久化与防饿死保障**：全量通过 `rt.persist` 写入 `macro_plan_mode` / `macro_plan_theme` / `macro_plan_day_key` / `macro_plan_last_probe_ts` / `macro_plan_hoard_speedups` / `macro_plan_push_targets` / `macro_plan_done_ts`（`45m–60m` 冷却）；无冲榜期自动落回 `normal_growth`（`hoardSpeedups = false`），`mod_accel_ops` 只读参考且绝不阻塞日常 F25 与医务所治疗。
  4. **精确去重遥测与安全退城**：单次同步仅发 1 条 `macro_plan_dispatched`（配审计事件 `macro_plan_theme_applied`）；冷却/已同步发 `macro_plan_standby`；活动中心未解锁发 `macro_plan_locked`；退出 `<` 含 `4` 拍×`500ms` 回城缓冲绝不提前触发 `key: back` 退出窗。
- **P0 零消费铁律 (`>= 24px`)**：
  - 严禁触碰 `超值活动` (`[1210..1435, 540..735]`)、右上钻石 `+`/储值中心 (`[1040..1440, 0..255]`)、`最强王国` 右上活动商店车 (`[1210..1410, 670..840]`)、幸运大转盘底栏黄钮 (`hazard_turntable_paid_spin_yellow`)、`BtnCompleteNow` 以及一切现金礼包。
  - **单测驱动**：`soloModule == "macro_plan"` / `"mod_macro_plan"` 激活 PR #48 三段式归位单测（`homing_to_city` → `macro_plan_solo_enter` → `macro_plan_solo_act` → `macro_plan_homing_exit` → `SUCC_EXIT`）。

```yaml
module: macro_plan
source: modules/whiteout/mod_macro_plan.lua
status: stable
trigger: 低优先级 45m–60m (2700s–3600s) 跨日活动中心与日历策略同步（soloModule="macro_plan" 直入三段式归位单测）
anchors:
  - hud_btn_events_regular (M.MACRO_PLAN, top_right, red-dot-free 3-res, 4/4 TP, 0/18 subscreen FP)
  - event_calendar_tab_icon (M.MACRO_PLAN, top_left, 8/8 TP, 0/492 FP)
  - event_calendar_today_pill_marker (M.MACRO_PLAN, top, 5/5 TP, 0/495 FP)
  - events_regular_title_3res (M.MACRO_PLAN, top_left, 3-res tab-invariant 常规活动 header, 19/19 TP, 0/481 FP)
  - mostlords_hall_screen_marker (M.MACRO_PLAN, top_left, 最强领主 Hall of Chiefs, 1/1 TP, 0/499 FP)
zero_spend_guard: P0 铁律：严禁超值活动/右上储值/SvS商店车/转盘黄钮/BtnCompleteNow/现金礼包，日历同步带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.62 / ISS-20d3cdcd）：N_macro_plan 建成达 33/39 = 84.6% + 122 runtime edges + Clean-VM 0 globals！"
```

---

### 模块 34：无尽试炼免费领奖与战斗编排 (`mod_trials.lua` / `N_trials`)

- **源文件**：[mod_trials.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_trials.lua)（Wave 56.63 / Phase 2 #14 / `ISS-34fee430` — **34 / 39 = 87.2% 建成 + 127 runtime edges！**，100% `rt.persist` Clean-VM Ready，组合 `common_nav` (`S1_hub`/`S2_nav`) + `shared_formation` (`S6_formation`) + `shared_event_claim` (`S9_event_claim`)）
- **核心流程（Lead `phone` Lv.15 `1440×3200` `wave28_phone_01..10.png` & `mumu1` `1440×2560` `feature_89d86bf896.png` 实证）**：
  1. 主城 HUD → 无红点依赖的三分辨率 `常规活动` (`hud_btn_events_regular`) → 确认 `events_regular_title_3res` → 在顶部标签栏安全区内双向有界滑动（`x: 990→220` / `220→990`，20:9 `y=408` / 16:9&720p `y=290`，严距右上钻石栏 `>=50px`/`>=35px`）露出并点击 `trials_tab_icon`（`无尽试炼` 蓝甲风吼者图标，`tapOffset = { -8, 4 }` 落于标签下半部）。
  2. **子页巡检、免费领奖与战斗编队**：命中 `endlesstrialsubpanel`（`trials_subpanel_achievement_trophy` / `trials_btn_daily_task`）后，经 `{ commit = true }` + `r.captureEvidence("trials_before_commit")` 安全打开 `每日挑战`（`BtnTask`）与 `单次伤害成就`（`BtnAchievement`），复用 `S9_event_claim` 领取免费绿色 `领取`（单次发 1 条去重 `trial_reward_claimed`）；FC2+ 战斗编队页复用 `S6_formation` 派兵（单次发 1 条 `trial_battle_started`）。
  3. **未达火晶 2 级 / 次数用尽 / 未解锁优雅退避**：火晶 2 级未开放或 `0/3` 无可领奖励时发 `trials_not_open`（或领完发 `trials_attempts_done`；年轻区无该页签发 `trials_locked`），持久化 `4h` (`14400s`) `rt.persist` 冷却后经 `BtnClose` 与 `<`（含 `4` 拍回城缓冲）干净返回主城。
- **P0 零消费铁律 (`>= 24px`)**：
  - `endlesstrial` 域本身 `zeroSpendPanels: 0, spendControls: 0`；模块仍强制屏蔽 `超值活动`、右上钻石 `+`/储值中心、SvS 商店车、钻石复活/买次数、转盘黄钮与现金礼包（`>= 24px`）。
  - **单测驱动**：`soloModule == "trials"` / `"endlesstrial"` / `"mod_trials"` 激活 PR #48 三段式归位单测（`homing_to_city` → `trials_solo_enter` → `trials_solo_act` → `trials_homing_exit` → `SUCC_EXIT`）。

```yaml
module: trials
source: modules/whiteout/mod_trials.lua
status: stable
trigger: 低优先级 4h (14400s) 无尽试炼免费领奖与试炼巡检（soloModule="trials" 直入三段式归位单测）
anchors:
  - trials_tab_icon (M.TRIALS, top, 3-res Windhowler tab icon, 10/10 TP, 0/540 FP)
  - trials_subpanel_achievement_trophy (M.TRIALS, bottom_left, Tier-A endlesstrial_btn_602, 3/3 TP, 0/547 FP)
  - trials_btn_daily_task (M.TRIALS, bottom_left, BtnTask 每日挑战, 3/3 TP, 0/547 FP)
  - trials_task_popup_marker (M.TRIALS, center, 每日挑战 popup + BtnClose X, 1/1 TP, 0/549 FP)
  - trials_achievement_popup_marker (M.TRIALS, center, 单次伤害成就 popup + BtnClose X, 1/1 TP, 0/549 FP)
zero_spend_guard: P0 铁律：严禁超值活动/右上储值/SvS商店车/钻石复活买次数/转盘黄钮/现金礼包，核心动作带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.63 / ISS-34fee430）：N_trials 建成达 34/39 = 87.2% + 127 runtime edges + Clean-VM 0 globals！"
```

---

### 模块 35：排行榜每日免费点赞 (`mod_rank.lua` / `N_rank`)

- **源文件**：[mod_rank.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_rank.lua)（Wave 56.78 / Ops Wave 43 — **35 / 39 = 89.7% 建成！**，100% `rt.persist` Clean-VM Ready，组合 `common_nav` (`S1_hub`/`S2_nav`)）
- **核心流程（Lead `phone` Lv.15 `1440×3200` `wave43_01_live_hud.png` & `wave43_rank_01..05.png` 实证）**：
  1. 主城 HUD 左上角领主头像（抗 `-50°C/-70°C` 霜冻三分辨率锚点 `rank_hud_chief_avatar_frost`，兜底 `hud_chief_avatar_top_left`）→ 进入 `领主档案` (`playermainpanel`)。
  2. 点击底栏 `排行榜` 奖杯钮 (`player_btn_rank_bottom`, `(900, 3105)`) → 进入 `排行榜` (`rankpanel`, `rank_main_screen_marker`)。
  3. 点击跨区无关的个人子榜蓝盾顶部（优先 `rank_card_personal_power` `个人实力`，备选 `rank_card_furnace_level` `大熔炉等级`）→ 进入 `ranklstpanel` (`rank_sublist_screen_marker` 榜一金章)。
  4. 点击 `rank_sublist_screen_marker`（相对偏移 `tapOffset = { 103, 397 }` 精准落于榜一立绘）→ 进入他人 `领主档案` (`playerotherpanel`，由 `rank_other_profile_bottom_bar` 严格区别于己方档案)。
  5. 仅点击右侧红心点赞钮 (`rank_other_profile_heart_btn`, `(1330, 1580)`, `{ commit = true }` + `captureEvidence("rank_before_commit")`) → 持久化 `>= 12h` (`43200s`) `rank_done_ts` 冷却，依次点 `<` (`btn_top_left_back_arrow`) 与 `X` (`rank_btn_close_x`) 干净一步直退主城 HUD。
- **P0 零消费铁律 (`>= 24px`)**：
  - 严禁触碰相邻 **`赠礼`** (`[1105..1235, 1515..1680]`，实测红心落点净距 `>= 93px`)、己方 `BtnReName` 改名铅笔 (`[1180..1340, 1765..1920]`)、右上钻石 `+`/储值车及一切付费弹窗。
  - **单测驱动**：`soloModule == "rank"` / `"rank_like"` / `"leaderboard"` / `"mod_rank"` 激活 PR #48 三段式归位单测（`solo_rank_scenarios.json` 5 场景全绿）。

```yaml
module: rank
source: modules/whiteout/mod_rank.lua
status: stable
trigger: 低优先级 12h (43200s) 排行榜每日免费点赞（soloModule="rank" 直入三段式归位单测）
anchors:
  - rank_hud_chief_avatar_frost (M.RANK, top_left, 3-res frost-resilient Chief Avatar)
  - player_btn_rank_bottom (M.RANK, bottom, 领主档案底栏排行榜按钮)
  - rank_main_screen_marker (M.RANK, top_left, 本王国激活页签头)
  - rank_card_personal_power (M.RANK, top, 跨区无关个人实力盾牌顶)
  - rank_card_furnace_level (M.RANK, top, 跨区无关大熔炉等级盾牌顶)
  - rank_sublist_screen_marker (M.RANK, top, 榜一金章 + tapOffset 直点榜一立绘)
  - rank_btn_close_x (M.RANK, top_right, 排行榜右上 X 一步直退主城)
  - rank_other_profile_bottom_bar (M.RANK, bottom_left, 他人档案底栏唯一标识)
  - rank_other_profile_heart_btn (M.RANK, right, 他人档案红心点赞钮, commit=true)
zero_spend_guard: P0 铁律：严禁赠礼([1105..1235,1515..1680])/BtnReName/右上钻石+/现金礼包，红心点赞带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.78 / Ops Wave 43）：N_rank 建成达 35/39，Clean-VM 0 globals，5/5 solo_rank 场景全绿！"
```

---

### 模块 36：商队护送 / 雪原商路 / 镖车 (`mod_truck.lua` / `N_truck`)

- **源文件**：[mod_truck.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_truck.lua)（Wave 56.78 / Ops Wave 43 — **36 / 39 = 92.3% 建成！**，100% `rt.persist` Clean-VM Ready，组合 `common_nav` (`S1_hub`/`S2_nav`)）
- **核心流程（Lead `phone` Lv.15 `1440×3200` `wave43_00..99`, `wave43_truck_01..05.png` 实证）**：
  1. **主城 HUD 零开销自门控**：仅当无损 `hud_truck_escort_btn`（几何校验 `atlas_ui_main/main_icon_2426001` / `LobbyCenterTruckEscortItem`）现身于右下邮件左侧时才触发；低本/未解锁账号（如 `mumu1`/`mumu2`）直接发出 `truck_not_open` (`truck_not_unlocked`) 并写 `4h` (`14400s`) 持久化退避，**0 浪费点击**！
  2. 进入 `常规活动 → 雪原商路` (`truckescortactivityongoingsubpanel`：`truck_ongoing_screen_marker` / `truck_btn_record_bottom`)：若有免费到达领奖绿钮先安全领取 (`truck_reward_claimed`)；随后扫描双车位道路寻找闲置亮绿 `+` (`truck_slot_plus_green`，同时覆盖车位 1 `(475, 1875)` 与车位 2 `(965, 1875)`)。
  3. 点绿 `+` 打开出发弹窗 (`truckescorttruckdeparturepanel`, `truck_departure_modal_marker` 兼容 N/R/SR/SSR 全品质) → **仅点击底部居中免费蓝色 `护送` (`truck_btn_depart_blue`, `(720, 2448)`, `{ commit = true }` + `captureEvidence("truck_before_commit")`)**，发射 `truck_dispatched` 并持久化 `4h` (`14400s`) 冷却！
  4. 若双车位均在运输中（无绿 `+`）或每日 4 次耗尽 → 发射 `truck_locked` (`truck_active_running`) 并持久化 `1h` (`3600s`) 冷却；退出经 `key:back`（关闭无 `X` 出发弹窗）与 `<` (`btn_top_left_back_arrow`) 一步直退主城 HUD。
- **P0 零消费铁律 (`>= 24px`)**：
  - **永久硬禁 `BtnRefresh` (`[1100..1340, 1100..1410]`, 中心 `(1216, 1255)`)**：首次免费引导后即转为刷新券/钻石消费，脚本永不点击刷新！
  - 严禁点击右上钻石 `+` (`x>=1040, y<=560`) 及 `他人货车`/`仇敌货车` (`[510..1350, 560..720]`) 页签。
  - **单测驱动**：`soloModule == "truck"` / `"truckescort"` / `"truck_escort"` / `"mod_truck"` 激活 PR #48 三段式归位单测（`solo_truck_scenarios.json` 5 场景全绿）。

```yaml
module: truckescort
source: modules/whiteout/mod_truck.lua
status: stable
trigger: 主城 HUD 自门控 (hud_truck_escort_btn 现身且未处 1h/4h 冷却；soloModule="truck" 直入三段式归位单测)
anchors:
  - hud_truck_escort_btn (M.TRUCK, bottom_right, main_icon_2426001 装甲货车入口, 低本 0% FP)
  - truck_ongoing_screen_marker (M.TRUCK, top_left, 我的货车激活蓝页签)
  - truck_btn_record_bottom (M.TRUCK, bottom_left, 记录按钮辅助标识)
  - truck_slot_plus_green (M.TRUCK, center, 道路闲置绿 + 覆盖槽位 1 & 2)
  - truck_departure_modal_marker (M.TRUCK, center, 护卫队蓝齿轮全品质标识)
  - truck_btn_depart_blue (M.TRUCK, center, 免费蓝护送按钮, commit=true)
zero_spend_guard: P0 铁律：永久硬禁 BtnRefresh([1100..1340,1100..1410] 券/钻刷新)、右上钻石+与他人/仇敌货车页签，护送带 commit=true (>=24px)，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.78 / Ops Wave 43）：N_truck 建成达 36/39 = 92.3%，Clean-VM 0 globals，5/5 solo_truck 场景全绿！"
```

---

### 模块 37：联盟总动员零消费领奖与白名单安全接单闭环 (`mod_mobilization.lua` / `N_mobilization`)

- **源文件**：[mod_mobilization.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_mobilization.lua)（Wave 56.87 / Ops Wave 52 — **37 / 39 = 94.9% 建成！**，100% `rt.persist` Clean-VM Ready，组合 `common_nav` (`S1_hub`/`S2_nav`) 与 `shared_event_claim` (`S9_event_claim`)）
- **核心流程（三端 Mode B 无损实证：`phone` 15 页签 + `mumu1` 9 页签阴性证据；`mumu2` `720×1280` `mumu2_01..10b.png` 活盘全流程实拍，`16,804→16,804` 钻 delta=0）**：
  1. **抗暴风雪无红点入口、独立冷却与页签横滑定位**：不受 `regular_events` `isEventHubBackoffLocked` 阻断，由独立 `rt.persist` `mobilization_done_ts` + `rt.shouldRun("mobilization")` 驱动；通过 `M.findEventsHubEntry` 优先命中无红点三端抗暴风雪 `hud_btn_events_regular`（再回退红点信号，首拍未见允许 1 拍重检且绝不对 `no_events_hud_entry` 误写 4h 锁）；进入 `常规活动` 后在顶部页签栏最多横滑 3 次寻找紫奖杯未激活页签 `mobilization_tab_inactive`（不依赖红点、0/1,811 FP），仅在确认扫完未见 (`tab_not_found`) 时写 **4h (`14400s`)** 持久化冷却！
  2. **免费联盟里程碑领奖 (`commit = true`) + 奖励弹窗收口**：抵达主板（由抗跑马灯紫券栏 `mobilization_screen_marker` 识别，11/11 TP, 0/1,811 FP）后，若横幅右下礼盒红点 `mobilization_milestone_btn_red` 亮起，打开统一双列 `联盟里程碑` 弹窗（`mobilization_milestone_modal_marker` 0% FP）→ 点击底部绿色 `一键领取` (`mobilization_milestone_claim_all_green`, `{ commit = true }` + `captureEvidence("mobilization_before_milestone_claim")`) → 发射 `mobilization_reward_claimed` → 自动消去领后 `恭喜获得 / 点击空白处继续` (`prompt_tap_to_exit` / `banner_chapter_reward`) 奖励覆盖层并点右上 `X` 回到主板。
  3. **双屏障白名单安全接单 (`commit = true`)**：
     - **第一屏障（板面白名单）**：仅扫描零消费非加速白名单任务图标 — 金卡 `专属` 野兽 (`mobilization_task_wolf_exclusive`: `击杀20只野兽`)、紫卡 `公共` 野兽 (`mobilization_task_wolf_public`) 与未占生肉采集 (`mobilization_task_gather_meat_safe`，通过左下洁净角排除盟友头像占单)，最多下滑 1 次；自动跳过全部加速箭任务卡、盟友已占卡、蓝钻堆与礼包卡。
     - **第二屏障（弹窗复核）**：点开安全卡后先确认纯视觉 Tier-0 `universal` `mobilization_quest_modal_marker`（紫色总动员币 + 浅蓝底，377 帧 7/7 TP, 0/370 FP；同时于 `common_nav.lua` `findExitOrConfirmCancelAnchor` 与 `inSubscreen` 阻断 `modal_exit_game_cancel_orange*` 误点左橙钮 `刷新任务`），经 `isBuyConfirmGuardActive`（排斥任务详情与退出确认窗，无 `sharedEventClaim` 绕过）与 `M.isQuestDetailHazardPresent` 严格复核无 `mobilization_hazard_gem_card` / `mobilization_hazard_gift_card` / `mobilization_buy_confirm_guard` / 全局付费锚点，再经 P0 护盾 #5 `rejectQuestRefreshZone` (`tx <= 704*sx`) 优先点击零文字纯视觉 `mobilization_quest_accept_blue_v2`（376 帧 7/7 TP, 0/369 FP，回退 `mobilization_quest_accept_blue`，`{ commit = true }` + `captureEvidence("mobilization_before_task_accept")`）发射 `mobilization_task_accepted`；若弹窗无蓝 `接受`/`Accept`（已有进行中任务），点 `X` 退出并写 `mobilization_no_tasks` + **1h (`3600s`)** 活跃活动冷却，永不空循环。
- **P0 零消费铁律 (`>= 24px`)**：
  - 永久硬禁 `可接次数` 旁蓝 `+` (`BtnAdd`, `[464..610, 1010..1156]` @ 1440w + notchY — 首次免费后即转为钻石 `购买确认` `BtnBuy`！)、右上紫券绿 `+` (`[980..1380, 1010..1156]`)、右上钻石 `+`、任务详情左橙钮 `刷新任务`（`rejectQuestRefreshZone`: `tx <= 704*sx` + Layer-1/2 `modal_exit_game_cancel_orange_v2` 消歧）、`消耗10,000个钻石` 钻堆卡与 `购买礼包` 礼盒卡；若意外出现真实 `购买确认` (`isBuyConfirmGuardActive`) 即刻发 `mobilization_hazard_blocked` 并点 `X` 退窗。
  - **单测驱动**：`soloModule == "mobilization"` / `"alliancemobilization"` / `"mod_mobilization"` 激活 PR #48 三段式归位单测（`solo_mobilization_scenarios.json` 10 场景 + Wave 96 `solo_autoloop_wave96_scenarios.json` 5 场景 + `locales/en/solo_autoloop_wave96_en_scenarios.json` 2 场景双语全绿）。

```yaml
module: mobilization
source: modules/whiteout/mod_mobilization.lua
status: stable
trigger: 低优先级独立冷却 (allowMobilization + rt.shouldRun("mobilization") + M.findEventsHubEntry 无红点优先 + 1h/4h rt.persist，永不受 regular_events 退避阻断；soloModule="mobilization" 直入三段式归位单测)
anchors:
  - hud_btn_events_regular (M.MACRO_PLAN, top_right, 三端抗暴风雪无红点常规活动入口)
  - mobilization_tab_inactive (M.MOBILIZATION, top, 紫奖杯未激活页签, 5/5 TP, 0/1,811 FP)
  - mobilization_screen_marker (M.MOBILIZATION, top, 抗跑马灯紫券栏主板标识, 11/11 TP, 0/1,811 FP)
  - mobilization_milestone_btn_red (M.MOBILIZATION, top_right, 横幅右下里程碑礼盒红点, 11/11 TP, 0/1,811 FP)
  - mobilization_milestone_modal_marker (M.MOBILIZATION, center, 联盟里程碑双列弹窗领态/分数不变左上 `!`+蓝标标识, sim=92)
  - mobilization_milestone_claim_all_green (M.MOBILIZATION, center, 联盟里程碑底中绿一键领取, commit=true)
  - mobilization_task_wolf_exclusive / mobilization_task_wolf_public / mobilization_task_wolf_blue / mobilization_task_gather_meat_safe (M.MOBILIZATION, top, 白名单安全零耗单, 0% FP)
  - mobilization_task_active_timer (M.MOBILIZATION, top, 板面活跃任务倒计时条守卫)
  - mobilization_hazard_gem_card / mobilization_hazard_gift_card / mobilization_buy_confirm_guard (M.MOBILIZATION, P0 耗钻/礼包/购买确认护盾; buy_confirm 区域收紧 {610,425,670,490})
  - mobilization_quest_modal_marker (M.MOBILIZATION, center, Tier-0 universal 任务详情紫币标识, 377 帧 7/7 TP, 0/370 FP)
  - mobilization_quest_accept_blue_v2 / mobilization_quest_accept_blue / mobilization_quest_modal_close_x (M.MOBILIZATION, center, Tier-0 universal 零文字蓝接受 376 帧 7/7 TP 0/369 FP + 兼容旧锚 + X 闭窗, commit=true)
zero_spend_guard: P0 双屏障铁律：硬禁 BtnAdd 买次数/绿+买券/左橙钮刷新(tx<=704*sx)/耗钻卡/礼包卡/策略禁加速单 (>=24px)，一键领取与接受均带 commit=true，crossSliceGlobalCount=0
review_notes: "✅ 已落地（Wave 56.131 / Ops Wave 96）：根治 mumu1:ISS-70f2c194 任务详情左橙钮刷新与取消确认二周期震荡，新增零文字纯视觉 mobilization_quest_accept_blue_v2，Clean-VM 0 globals，双语全矩阵 100% 全绿！"
```

---

### 模块 01：主线 / 章节引导与建筑家具升级 (`mod_guide.lua`)

- **源文件**：[mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua)
- **执行流程链**：
  `主城点击左下卷轴 (quest_scroll_icon) / 任务横幅 (quest_tracker_banner) → 若打开章节弹窗 (chapter_tasks)：优先连点「一键领取」(btn_claim_all_green) / 绿色「领取」(btn_claim_green) → 其次点蓝色「前往」(btn_goto_blue) → 否则点 X 关闭 (chapter_dialog_close) → 返回 follow_guide 按优先级处理：建造中切 wait_construction（[Wave 52 ISS-f7f64254] 尝试 1 次免费建造加速后，若加速用尽或已进入倒计时，写入 180s 持久化 _G.GM_CONSTRUCTION_BUSY_UNTIL_TS 并通过 waitExiting 完整退回主城再让出，绝不误判 construction_done）→ [Wave 50 ISS-94249dc2] 探险战败横幅或跨切片战败锁立即退出探险界面并让出 → 家具抽屉内优先点建造/升级 CTA (btn_furniture_upgrade/build/build_720p/action/next) → 跟随四方向强制教学手势 (tutorial_hand_dl → [Wave 56] tutorial_hand_ul ↖ Lv.7 野外/灯塔营救 → tutorial_hand_dr → tutorial_hand_down) → 幸存者到达前往 → 英雄招募免费或银/金钥匙 (modHero.tryFreeOrKeyRecruit，含 2 拍零钻确认断路器) → 建筑底栏建造/升级 → 委托 modCityOps.tryCityUpgradeStep → 建筑内幸存者分配(+号) → [Wave 54 Gap #06] 点击安全雪地 (640, 520) 退抽屉回城`

```yaml
module: guide_progression
source: modules/whiteout/mod_guide.lua
trigger:
  - 紧急触发 (P1): modal_survivor_arrival_goto 或 tutorial_hand_dl/dr/down/ul
  - 优先触发 (P7): quest_scroll_icon 可见，或前期无快捷队列时 quest_tracker_banner 可见
  - 兜底触发 (P20): 其他高优任务均冷却且 guide 就绪
cooldown:
  normal: 12 轮 / 0s
  on_construction_busy: 75 轮 / 180s (持久化 _G.GM_CONSTRUCTION_BUSY_UNTIL_TS，同步锁 guide & furnace，新加速入账自动清锁)
  on_yield_with_quick_queue: 55 轮 / 180s (预算 18 轮耗尽让位给熔炉/日常)
  on_recruit_no_free_key: guide 45 轮/120s + hero_recruit 30 轮/120s
  on_furniture_drawer_blocked: 35 轮 / 90s
  on_explore_defeat: max(guideCD, 120 轮) / 300s (跨切片持久化 _G.GM_EXPLORE_DEFEAT_UNTIL_TS)
states:
  - state: follow_guide
    priority_steps:
      - step: 1
        screen: 建造中 / 队列满 / 探险战败锁
        action: 队列满或检测到 btn_instant_finish_diamond_bottom / icon_upgrade_cancel_red / 加速页 → 转 wait_construction 写 180s 施工忙锁并退城让出；探险战败/锁定立即退回主城让出
      - step: 2
        screen: 建筑家具抽屉 (building_tab_furniture_active)
        action: 抢在 tutorial_hand_dr 之前先点 btn_furniture_upgrade_blue / btn_furniture_build_blue / btn_furniture_build_blue_720p / btn_furniture_action_blue / btn_furniture_next_blue
      - step: 3
        screen: 四方向强制教学手势
        action: 按顺序点击 tutorial_hand_dl → [Wave 56] tutorial_hand_ul (↖ Lv.7 野外/灯塔) → tutorial_hand_dr (家具抽屉内限 1 次) → tutorial_hand_down
      - step: 4
        screen: 章节弹窗 / 探险战斗 / 幸存者到达 / 英雄招募
        action: 分别转 chapter_tasks、exploration_battle、点击 modal_survivor_arrival_goto、调用 modHero.tryFreeOrKeyRecruit(cap=2，含银/金单多抽与 2 拍零钻确认断路器)
      - step: 5
        screen: 空地建造 / 建筑详情 / 熔炉前置链
        action: 点 btn_build_bottom / btn_build_bottom_v2 / btn_upgrade_bottom / btn_building_header_upgrade (限2次) → 调用 modCityOps.tryCityUpgradeStep
      - step: 6
        screen: 幸存者标签页 (building_tab_furniture_inactive)
        action: 有空位点绿色+号 (btn_survivor_assign_plus_green)；已满(btn_survivor_assigned_minus)点安全雪地 (640, 520, attach="top") 退抽屉
      - step: 7
        screen: 主城 HUD
        action: 点 quest_scroll_icon（连点2次仍在主城则点居中建筑 (720, 1450)）或 quest_tracker_banner
  - state: chapter_tasks
    steps:
      - "1. 优先点 btn_claim_all_green (章节一键领取) 与 btn_claim_green (绿色领取)"
      - "2. 其次点 btn_goto_blue (蓝色前往) → 回到 follow_guide"
      - "3. 无可点则点 chapter_dialog_close 关闭并让出"
  - state: wait_construction
    steps:
      - "1. 尝试点 1 次免费「建造加速」(btn_furnace_speedup_bottom_right / left_half) 消耗免费蓝色加速道具"
      - "2. [Wave 52 ISS-f7f64254] 加速用尽或进入倒计时后调用 onConstructionBusy 写入 180s _G.GM_CONSTRUCTION_BUSY_UNTIL_TS，并进入 waitExiting 连续安全退回主城 HUD 再让出（防止加速弹窗盖住底层取消红叉误判 construction_done）"
exit_condition: 达成预算轮数(18轮)、建造忙(180s锁)、训练忙(`troop_training_busy`)、灯塔情报转交(`intel_handoff`/`intel_waiting_refresh`)、连续2次无进展回收断路(`guide_recovery_bounce_yield`/`upgrade_modal_no_action_yield`)、无免费钥匙、探险战败或抽屉无响应时平滑让回 autoloop_hub
zero_spend_guard: 遇 btn_instant_finish_diamond_bottom / 雇佣队列2 / 空 `士兵训练加速` 绝不点耗钻钮；招募只认绿色免费与白字钥匙；绝不碰黄色钻钮
review_notes: "" # <-- Wave 52/54/56.5 已修复 wait_construction 180s 锁、安全雪地退抽屉、忙兵营手势前退出、灯塔情报直交与通用 2 次回收断路器
```

#### 目标按钮与界面标注图（Plates 05、06）

![章节任务弹窗流程](./assets/flows/05_guide_chapter_tasks.png)

**Plate 05 图注（章节任务弹窗，`mumu2 720×1280`）**：
- **识**：顶部标题 `chapter_header_title`。
- **① 绿色「领取」**（`btn_claim_green`）：最优先连续领取已完成子任务。
- **② 蓝色「前往」**（`btn_goto_blue`）：无「领取」时点击跳转对应建筑/功能并切回 `follow_guide`。
- **③ 底部章节「一键领取」**（`btn_claim_all_green`）：本章节全部完成后领取章节大奖。
- **④ 右上 X**（`chapter_dialog_close`）：无可执行项时关闭弹窗。

![家具抽屉对比：民居 Lv.1 与医务室 Lv.4](./assets/flows/06_guide_furniture_infirmary.png)

**Plate 06 图注（建筑家具抽屉，`mumu2 720×1280`）**：
- **左图（民居 Lv.1 家具页）**：**①** 点击右下蓝色「升级」（`btn_furniture_upgrade_blue`）；**②** 已满/完成时点击安全雪地收起抽屉。
- **右图（医务室 Lv.4 家具页 — Wave 49 / Wave 54 修复对照）**：
  - **①** `btn_furniture_build_blue_720p` 在 `inFurnitureDrawer` 时优先于手势执行，稳定命中「建造」。
  - **禁/冲突区**：`tutorial_hand_dr` 指向左上方不可点击的 `55%` 进度条，由 `drawerHandTapped` 限制最多试 1 次即退出让出。
  - **橙色虚框（Wave 54 Gap #06 已修）**：全模块退抽屉点击点已由 `(720, 340)` 下移至安全雪地 **`(640, 520, attach="top")`**，完全避开顶部 `4/16` 幸存者状态栏与温度标牌！

---

### 模块 02：大熔炉优先建设链 (`mod_city_ops.lua :: registerFurnaceClimbFlow`)

- **源文件**：[mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L913-L1760)
- **执行流程链**：
  `[路径 A · Lv.7+ 快捷队列] 主城打开左侧快捷队列 (openQuickQueue) → 切「城镇」标签 → 若队列1空闲 (quick_queue_builder1_idle_go)：先收起抽屉尝试定位大熔炉（SSE 滑动 + 点中心 → SW 修正 + 点中心），未直接开炉则回退点快捷队列「队列1空闲」跳至系统推荐建筑 → 若队列1忙但仍有加速道具：跳至在建建筑点免费联盟互助气泡 (btn_building_alliance_help_bubble_city) → 开免费「建造加速」连续点蓝色「使用」(btn_speedup_use_blue，最多 80 次) → [Wave 55.3 ISS-5a842a5b] 无加速关 X (close_speedup_modal) 同步置位 tracker.speedupClosedEmpty=true 与 speedupsExhausted=true，由 sAct 顶层断路器立即记忙态让出（绝不陷入 点大熔炉 → 点环形加速 → 关空加速窗 死循环！）`
  `[路径 B · Wave 55/56 Pre-QQ 低炉龄 Lv.1–Lv.6 无快捷队列通道] 主城点击顶部温度标牌 (hud_temp_badge / hud_temp_badge_frost) → 若打开「温度说明」弹窗，优先推进聚光灯手势或直接点击跳转按钮 btn_temp_info_goto_furnace (>>) 居中打开大熔炉抽屉（严格仅点 btn_furnace_drawer_upgrade，绝不触碰开关/最大功率）→ 否则执行确定性中心探测 + SSE/SW 找炉 → 进入升级页后：有前置未满足则点「前往」(btn_prereq_goto_blue，捕获 wasPrereqGoto 精准跟随目标建筑) 追升前置，满足则点右下蓝色「升级」(btn_upgrade_bottom_right_blue / btn_modal_upgrade_blue) → 资源不足优先在「获取更多」内点左侧零钻绿色批量钮 (btn_get_more_batch_green_large/_green) 或转背包补货 → 退回主城（安全雪地 (640, 520) 清除残留环形菜单）`

```yaml
module: furnace_climb
source: modules/whiteout/mod_city_ops.lua (registerFurnaceClimbFlow)
trigger: 主城可见快捷队列 / 镜头已居中熔炉或建筑 / 低本温度标牌可达 / 战败后成长保底 (P4 & P22)
cooldown:
  normal: 25 轮 / 210s
  on_busy: 30 轮 (有新加速收获) 或 75 轮 / 240s (加速耗尽等待倒计时；同时联动 180s _G.GM_CONSTRUCTION_BUSY_UNTIL_TS)
  on_done: 25 轮 / 180s
budget_steps: 65
steps:
  - step: 1
    screen: 主城 HUD / 左侧快捷队列 / Pre-QQ 温度标牌
    action: >
      Lv.7+ 打开快捷队列切「城镇」判队列1空闲/忙（禁点队列2）；
      [Wave 55/56] Lv.1–Lv.6 无快捷队列时点 hud_temp_badge / hud_temp_badge_frost →
      遇「温度说明」点 btn_temp_info_goto_furnace (>>) 直跳居中大熔炉（每趟限 1 次，绝不碰开关/最大功率），失败再走中心+SSE/SW 探测
    anchor: hud_quick_queue_tab* / hud_temp_badge / hud_temp_badge_frost / btn_temp_info_goto_furnace
  - step: 2
    screen: 大熔炉定位阶段 (centeringFurnace)
    action: 队列1空闲时优先直连大熔炉（SSE 滑动 + 点中心 → SW 修正 + 点中心）；若误触英雄招募气泡则免费抽 1 次或返回；失败则回退点队列1空闲跳转
    anchor: btn_furnace_drawer_upgrade
  - step: 3
    screen: 在建建筑 / 加速弹窗
    action: >
      优先点免费联盟互助握手气泡；再点免费「建造加速」→ 仅连点蓝色「使用」(btn_speedup_use_blue)；
      [Wave 55.3 ISS-5a842a5b] 无蓝钮关 X (close_speedup_modal) 立即置 speedupClosedEmpty=true 触发顶层忙态断路器直接让出
    anchor: btn_building_alliance_help_bubble_city / btn_furnace_speedup_bottom_right / modal_speedup_header / btn_speedup_use_blue
  - step: 4
    screen: 升级详情页 / 环形菜单
    action: 依次检查：环形「升级」→ 右下蓝色「升级」→ 弹窗蓝色「升级」→ 前置条件「前往」(捕获 wasPrereqGoto) → 空地「建造」→ 建筑家具升级(限3次防死循环)
    anchor: btn_building_radial_upgrade / btn_upgrade_bottom_right_blue / btn_modal_upgrade_blue / btn_prereq_goto_blue / btn_build_bottom
  - step: 5
    screen: 退场清理 (sExit)
    action: 若残留环形菜单遮挡了左侧快捷队列，点安全雪地 (640, 520, attach="top") 清除后回 hub
exit_condition: 队列1施工中且加速用尽(含 speedupClosedEmpty 断路)、资源耗尽触发背包补货、遇雇佣队列2、或达 65 步上限
zero_spend_guard: 绝不点「队列2 购买队列」、绝不点黄色「立即完成」、绝不点加速弹窗内「获取更多」、绝不触碰大熔炉功率开关
review_notes: "" # <-- Wave 55/56 已打通 Lv.1-6 温度标牌/>> 直跳大熔炉与空加速忙态断路器；可按需批注加速道具保留策略(总表 #14)
```

#### 目标按钮与界面标注图（Plate 07）

![大熔炉升级抽屉与建造加速零耗钻护栏](./assets/flows/07_city_furnace_speedup.png)

**Plate 07 图注（`mumu1 1440×2560` & `mumu2 720×1280`）**：
- **左图（大熔炉抽屉）**：**①** 点击右下蓝色「升级」（`btn_furnace_drawer_upgrade`）进入熔炉升级/前置检查页（Wave 55/56 低本无快捷队列时通过顶部 `hud_temp_badge` → `btn_temp_info_goto_furnace` `>>` 确定性直达）；**识** 标记大熔炉中心位置 `(720, 1480)`。
- **右图（建造加速弹窗）**：识别标题 `modal_speedup_header` → 当无可用蓝色「使用」加速道具时，**①** 立即点击右上 X（`modal_upgrade_close_x` / `close_speedup_modal`），标记 `speedupsExhausted=true` 与 `speedupClosedEmpty=true` 触发 Wave 55.3 忙态断路器干净退出；中部蓝色「获取更多」与底部黄色「立即完成 233钻」均为**紫红零消费禁区**。

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · 加速道具使用策略（总表 #14）]**：当前一旦进入 `modal_speedup_header`，脚本会连续点击蓝色 `btn_speedup_use_blue`（最多 80 次）把所有通用/建造加速全部用光，直到无蓝钮才停。请确认：**是否希望保留加速道具（如仅用于大熔炉，或存着冲最强王国 SVS 活动）**，而非见建筑就用光？

---

### 模块 03：资源不足「获取更多」精准批量补货与背包安全补货 (`mod_city_ops.lua :: registerBagFlow`)

- **源文件**：[mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L19-L87) · [registerBagFlow](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L477-L696)
- **执行流程链**：
  - **路径 A（弹窗内零钻精准批量补货 `modal_get_more_header` — Wave 54 Gap #03 已落地！）**：`检测到「获取更多」弹窗（严排 btn_diamond_instant_yellow）→ [最优先] 点击左侧零耗钻绿色批量补齐按钮 (btn_get_more_batch_green_large / btn_get_more_batch_green，即「×54」「×107」等精准凑齐缺口数量的零钻绿钮，单趟上限 4 次，发出 shortage_batch_refill 遥测！建设与学院研究双链路共用) → 若无批量绿钮，再回退右侧单箱绿色「使用」(大箱 btn_get_more_use_green_large ≤6 次；小箱 btn_get_more_use_green ≤2 次) → 用尽或达上限点右上 X (modal_get_more_close_x，Wave 53 置于 tryBackOrClose 最高优先防止误击「礼包购买」) → 置 tracker.needResourceRefill=true 让出到主城`
  - **路径 B（背包安全补货 `bag_resource_refill`，P2 最高业务优先级）**：`主城点底部「背包」(hud_btn_bag) → 按安全白名单顺序选中资源箱 (10K补给箱×2 → 10K煤/铁 → 1K煤/铁 → 100煤/铁 → 10K木/肉) → 点行内 MAX 按钮 (btn_bag_inline_max_blue) → 点蓝色「使用」(btn_bag_inline_use_blue / right_blue) → 若弹出仓库保护「警示」倒计时 (modal_bag_res_limit_warn)，等待倒计时结束点蓝色「坚持使用」(btn_bag_warn_proceed_blue) → 最多开 6 组资源箱 → 返回主城并清空 furnace/research/troops 冷却`
  - **路径 C（背包常规红点清理 `bag`，P17）**：`主城点背包红点 (signal_hud_bag_red) → 不开资源箱，直接切「其他」红点标签 (bag_tab_other_red) → 点击安全宝箱/礼包蓝色「使用」→ 返回主城`

```yaml
module: resource_shortage_and_bag
source: modules/whiteout/mod_city_ops.lua (tryCityUpgradeStep L19-L87 & registerBagFlow L477-L696)
trigger:
  refill_mode: 升级/研究/训练弹出资源不足置位 tracker.needResourceRefill (P2)
  normal_bag_mode: 主城出现 signal_hud_bag_red (P17)
cooldown:
  bag_resource_refill: 25 轮 / 210s (成功补货后立即清空 furnace、research、troops 冷却)
  bag_normal: 90 轮 / 180s
safe_crate_whitelist:
  - bag_item_res_chest_10k (×2)
  - bag_item_coal_10k / bag_item_iron_10k
  - bag_item_coal_1k / bag_item_iron_1k
  - bag_item_coal_100 / bag_item_iron_100
  - bag_item_wood_10k / bag_item_meat_10k
steps:
  - step: 1
    screen: 资源不足「获取更多」弹窗 (modal_get_more_header)
    action: >
      [Wave 54 Gap #03] 最优先点左侧零钻绿色批量钮 (btn_get_more_batch_green_large / btn_get_more_batch_green，×N 精准凑齐缺口，上限 4 次) →
      回退右侧单箱绿钮 (大箱 ≤6 次 / 小箱 ≤2 次) → 耗尽点 modal_get_more_close_x 转背包补货
    anchor: btn_get_more_batch_green_large / btn_get_more_batch_green / btn_get_more_use_green_large / modal_get_more_close_x
  - step: 2
    screen: 背包界面 (isBagScreen)
    action: refillMode 仅从安全白名单挑箱 → 点 MAX → 点蓝色「使用」；常规模式切「其他」红点标签使用非钻道具
    anchor: bag_item_* / btn_bag_inline_max_blue / btn_bag_inline_use_blue / bag_tab_other_red
  - step: 3
    screen: 仓库保护上限「警示」弹窗 (modal_bag_res_limit_warn)
    action: 轮询等待倒计时按钮变蓝，仅点「坚持使用」(btn_bag_warn_proceed_blue)
exit_condition: 批量补足缺口 / 背包补货达 6 组 / 总使用达 8 次 / 无白名单资源箱 → 返回主城
zero_spend_guard: >
  获取更多严禁点黄色「购买并使用」/ 黄色钻钮与底部「一键补齐所有」；
  Wave 56.73 (`ISS-85b2b1a2`) 已将 `modal_get_more_header` 加固为四字 6 纯白笔画 + 2 字间蓝缝 + ±162 四字外缘 + `-540|0` 左栏无 `(!)` 图标 12 点签名与 `region={145,540,915,720}`（全量 1,132 图 15/15 TP、0.00% FP），杜绝科研/成就/联盟弹窗误判。
  背包严禁选中顶部钻石袋，refillMode 下未显式选中白名单箱子时拒绝点「使用」
review_notes: "" # <-- Wave 54 (Gap #03) 已全面启用左侧零钻绿色批量按钮 (×N)，兼顾精准补货与防仓库溢出
```

#### 目标按钮与界面标注图（Plate 08）

![资源不足获取更多弹窗与背包安全补货流程](./assets/flows/08_city_shortage_bag.png)

**Plate 08 图注（`phone 1440×3200` 实机截图 — Wave 54 修复对照）**：
- **左图（资源不足「获取更多」弹窗）**：
  - **橙色虚框（Wave 54 Gap #03 已修 · 现为最高优先）**：左侧零钻绿色批量按钮 `×54` / `×107` 现由 **`btn_get_more_batch_green_large` / `btn_get_more_batch_green`** 最优先点击（单趟 ≤4 次），1 拍精准补齐缺口且不超仓溢出！
  - **① 右侧绿钮「使用」**（`btn_get_more_use_green_large`）：仅在无批量绿钮时作为保底回退（≤6 次）。
  - **② 右上红叉**（`modal_get_more_close_x`）：耗尽后关窗转背包补货（Wave 53 防误击右侧「前往/礼包购买」）。
  - **紫红禁区**：黄色「购买并使用（耗钻）」与底部蓝色「一键补齐所有（含钻）」，严禁点击。
- **右图（背包界面）**：
  - **禁（紫红框）**：左上角 100 钻石袋与随机钻石袋，严禁选中。
  - **① 白名单安全资源箱**（如 `bag_item_wood_10k`）→ **② 行内 MAX 按钮**（`btn_bag_inline_max_blue`）→ **③ 蓝色「使用」**（`btn_bag_inline_use_blue`）→ **④ 左上返回**（`btn_top_left_back_arrow`）；右上角 **识** 为非补货模式下的「其他」红点标签（`bag_tab_other_red`）。

---

### 模块 04：领主指令多连颁布 (`mod_city_ops.lua :: registerChiefOrderFlow`)

- **源文件**：[mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L2105-L2367)
- **执行流程链（Wave 56 Gap #12 / #14a 已落地！）**：
  `主城检测到天平图标红点 (hud_btn_chief_orders_red) → 点击进入领主指令书架 (chief_orders_screen_marker) → [Wave 56 单趟多发 ≤4 条 & 施工忙门控] 按顺序循环检查就绪红点指令：① 加速建造 (rush_build — 严格受 isConstructionBusy() 门控：若队列1正在施工或 furnace 在冷却则自动跳过，绝不浪费 5 分钟 -20% Buff！) → ② 立即生产 (instant_prod) → ③ 高效工作 (efficient_work) → ④ 节日庆典 (festivities) → 点进就绪指令详情页 → 点击消耗免费民意⭐的蓝色「颁布」钮 (btn_chief_order_enact*_blue) → 颁布成功后若 enactedCount < maxEnacts(4)，自动点左上返回回到书架 (sShelf) 继续颁布下一条就绪指令 → 全部就绪指令颁布完毕或达 4 条上限后退出回城`

```yaml
module: chief_orders
source: modules/whiteout/mod_city_ops.lua (registerChiefOrderFlow / readChiefOrdersPolicy)
trigger: 仅主城出现 hud_btn_chief_orders_red 且 rt.shouldRun("chief_orders") 通过（严禁无红点进入）
cooldown: 策略 3600s（Wave 56.75 空访/全冷却/未解锁指数退避 3600→7200→14400s，双持久化至 cond_cd:chief_orders 与 al_eu_chief_orders，受 autoloop_standby_wake 守卫）
max_enacts_per_visit: 4 # Wave 56 (Gap #12 / #14a): 单趟返回书架连放全部就绪免费指令
construction_busy_gate: "autoloop 注入 isConstructionBusy = furnaceBusyWaitingSpeedup or isConstructionBusyLocked() or not isReady('furnace')，忙态跳过 rush_build"
order_priority:
  - 1. 加速建造 (chief_order_rush_build_ready, -20%建造耗时5分钟；仅非施工忙态颁布)
  - 2. 立即生产 (chief_order_instant_prod_ready, 立刻产出5天资源)
  - 3. 高效工作 (chief_order_efficient_work_ready, 提升效率)
  - 4. 节日庆典 (chief_order_festivities_ready, 提升心情)
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ⑥ / Plate 09 右下角)
    action: 强检 rt.shouldRun("chief_orders", { anyAnchors = { "hud_btn_chief_orders_red" } })，仅点击红点态天平图标 hud_btn_chief_orders_red（严禁点击无红点 hud_btn_chief_orders）
  - step: 2
    screen: 领主指令书架 (chief_orders_screen_marker)
    action: 按上述顺序点击下一个未尝试且带就绪红点的指令卷轴（施工忙态自动跳过 rush_build）
  - step: 3
    screen: 指令详情页 (chief_order_*_detail)
    action: 点击蓝色⭐民意「颁布」钮 (btn_chief_order_enact_blue / star_blue / 50k_star_blue / festivities_blue) → 若 enactedCount < 4 点左上返回回到 sShelf 连发下一条
  - step: 4
    screen: 退回主城 (sExit)
    action: 若遇新手强制手势先解堵，再点左上返回回主城；回城后持久化 >=3600s cond_cd:chief_orders 冷却
exit_condition: 单趟颁布满 4 条、或书架无剩余就绪红点、或民意不足/冷却中
zero_spend_guard: 仅认蓝色⭐民意按钮，遇获取更多/资源不足/黄色钻钮立即中止退出
review_notes: "" # <-- Wave 56.75 (ISS-8e0197bd) 已接入 gmide.conditions.json 3600s 策略门控 + 严格红点入口 + 1h→2h→4h 持久化退避
```

#### 目标按钮位置参考与演进状态
- 主城入口天平红点见 **Plate 01 编号 ⑥**（`hud_btn_chief_orders_red`，右下角邮件按钮上方）与 **Plate 09 右下青框**。
- **[已落地 · Wave 56 / Wave 56.75]** 彻底解决了旧版「单次仅颁布 1 条即退出」「建筑施工中白白浪费加速建造 Buff」与「非可颁布红点导致反复空进」问题。

---

### 模块 05：兵营部队训练：快捷队列 + 子界面恢复 (`mod_city_ops.lua`)

- **源文件**：[registerQuickTroopsFlow](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L698-L911) · [registerBarracksFlow](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L396-L475)
- **执行流程链**：
  `主城打开左侧快捷队列 (openQuickQueue) → 切「城镇」标签 → 优先点已完成待收兵项 (quick_queue_troop_done_check)，否则点空闲兵营 (quick_queue_troop_idle_go) → 镜头跳到兵营后：若刚收完兵点屏幕中心 (720,1540) 呼出环形菜单 → 点环形「训练」(btn_building_radial_train) → 若兵营尚未建造则点空地「建造」(btn_build_bottom；若遇队列满则置 skipTopUnbuilt 并回退找射手营 quick_queue_marksman_idle_go) → 进入训练页 (barracks_screen_marker) 点右下蓝色「训练」(btn_troop_train_blue) → 退回主城并循环最多 3 座兵营（盾兵/矛兵/射手）`

```yaml
module: quick_troops_and_barracks
source: modules/whiteout/mod_city_ops.lua (registerQuickTroopsFlow & registerBarracksFlow)
trigger:
  quick_troops (P6): 主城可见快捷队列 (hasQuickQueueTab)
  barracks_resume (Phase 1): 停留在兵营训练页或环形训练菜单时立刻续跑
cooldown:
  quick_troops: 45 轮 / 180s
  barracks_resume: 6 轮 / 0s
max_barracks_per_visit: 3 (盾兵营 / 矛兵营 / 射手营)
params (gmide.conditions.json / _G.GM_MODULE_POLICY):
  targetTroopTier: 0 # Wave 56.72 (Wave 50): 0 = 默认训练最高已解锁等级（0 额外点击）；1~10 = 自动选中/左滑切换至对应兵阶再点蓝色「训练」
  troopTypeFocus: all
  allowTrainingSpeedups: false
steps:
  - step: 1
    screen: 左侧快捷队列「城镇」页
    action: 优先点「已完成✓」收兵，其次点「空闲中」跳兵营（均忙则关闭退出）
    anchor: quick_queue_troop_done_check / quick_queue_troop_idle_go / quick_queue_marksman_idle_go
  - step: 2
    screen: 兵营环形菜单 (参考 Plate 09)
    action: 点环形「训练」按钮（无环形时先点建筑中心 (720,1540) 收兵/选中）
    anchor: btn_building_radial_train
  - step: 3
    screen: 兵营训练页 (barracks_screen_marker)
    action: 若 `targetTroopTier > 0` 则先选中目标兵阶（>5 时左滑兵阶条），再点击右下蓝色「训练」(btn_troop_train_blue)；遇资源不足触发获取更多或背包补货
    anchor: btn_troop_train_blue
  - step: 4
    screen: 返回主城循环
    action: 返回主城后若 trainedThisVisit < 3 且未缺资源，自动重开快捷队列训下一个空闲兵营
exit_condition: 3 座兵营全部在训练中、资源不足、或完成 3 次训练
zero_spend_guard: 绝不点左侧黄色「立即完成」；遇资源不足仅走安全绿箱/背包
review_notes: "" # <-- Wave 56.72 已接入 `targetTroopTier` 参数与 `solo_quick_troops_scenarios.json` 单测
```

#### 目标按钮与界面标注图（Plate 09）

![快捷队列跳转盾兵营环形菜单](./assets/flows/09_city_barracks_radial.png)

**Plate 09 图注（`phone 1440×3200` 实机截图）**：
- **① 左侧快捷队列标签**（`hud_quick_queue_tab_red`）：从任意位置确定性跳转到已完成或空闲的兵营。
- **② 环形「升级」**（`btn_building_radial_upgrade`）：由大熔炉前置链或升级流程点击。
- **③ 环形「训练」**（`btn_building_radial_train`；图中同时有 `tutorial_hand_dl` 引导手势指向）：进入盾兵/矛兵/射手训练页。
- **识（右下角）**：领主指令入口 `hud_btn_chief_orders_red`。

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · 低级兵「晋升」机制]**：解锁高阶兵种后，游戏支持将低级兵晋升为当前最高级兵种（按钮位于兵种左侧箭头），当前脚本始终直接点默认最高级兵种的蓝色「训练」，不会自动晋升低阶兵。

---

### 模块 06：探险/万国远征竞技场 (`mod_arena.lua :: registerArenaFlow`)

- **源文件**：[mod_arena.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_arena.lua)（Wave 56.42 / `ISS-e08d9c03` 独立模块化升级，原 `mod_city_ops.lua` 竞技场分支仅作引导态兜底）
- **执行流程链（Wave 56.42 · 已在 `phone 1440×3200` 实机验证首胜 `0/5→1/5` + 全库 `245` 帧 3 分辨率 0 误报锁定）**：
  `主城低优先级调度 (allowArena=true, 核心 F25 支柱下方，仅快捷队列已解锁时触发；支持 rt.getSoloModule("arena") 隔离) → 打开左侧快捷队列 (openQuickQueue) → 锚点相对切换至 Tab 3「日常」(quick_queue_tab_daily_active) → 双重校验第 1 行「竞技场」盾剑图标 (quick_queue_arena_icon) + 红点前往箭头 (quick_queue_arena_go_red)（若 Tab 3 不存在或竞技场缺席/无红点即刻关抽屉发出 arena_locked / arena_daily_done 并锁定 >=6h 21600s，0 滑屏 0 浪费）→ 1 拍直达「探险竞技场 / 万国远征竞技场」(nav.isArenaScreen: arena_main_banner_marker / arena_main_reward_icon / arena_screen_header*) → 跳过首访巴希提对话 (dialogue_next_arrow) 及首次防守布阵强引导 → 单趟 battles < 2 时点底部蓝色「挑战」(btn_arena_challenge_blue) 打开「挑战列表」(modal_arena_list_header) → 优先选底部第 5 行低战力对手 (btn_arena_fight_swords_row5 避右侧 KM 浮窗 / btn_arena_fight_swords) 或第 4 行 (btn_arena_fight_swords_row4) → 阵型页双模式：SLG「进攻阵容配置」(arena_slg_formation_marker) 点右下蓝色「开始战斗」(btn_arena_slg_fight_blue，空阵时点平均配置) 或 5 英雄布阵页 (ui_panel_arena_arenapickpanel) 点「一键上阵」(btn_explore_quick_deploy) + 绿色「战斗」(btn_explore_fight_start) → 进入 arena_combat 临界区心跳等待（<=24×1.5s）→ 结算秒返挑战列表或识别 arena_result_vs_badge 点底部退出并发出 arena_battle_done → 打满 2 场后关闭挑战列表并点左上返回回主城`

```yaml
module: arena_daily_free
source: modules/whiteout/mod_arena.lua (registerArenaFlow)
trigger: >
  主动低优先级日常调度（P21，核心 F25 支柱下方；依赖 hasQuickQueueTab）+ Phase 1 子界面就地续跑 (arena_resume)；
  入口通过左侧快捷队列 Tab 3「日常」红点自门控 (quick_queue_arena_icon + quick_queue_arena_go_red)
max_free_battles_per_run: 2
cooldowns:
  normal_visit: 1800 轮 / 3600s
  daily_done_or_locked: 3600 轮 / 21600s (>= 6h)
  empty_backoff: [3600, 10800, 21600]
states:
  - state: loop_arena_enter
    action: 开左侧快捷队列 → 切 Tab 3「日常」(quick_queue_tab_daily_active) → 双锁 quick_queue_arena_icon + quick_queue_arena_go_red 直达竞技场；无红点/缺席/Tab 3 未解锁即发 arena_daily_done / arena_locked 并锁 >=6h
  - state: loop_arena_hub
    action: 识别 ArenaMainPanel (arena_main_banner_marker/reward_icon/header*) 或挑战列表 (modal_arena_list_header)；跳过巴希提对话与首次防守教程；场次 < 2 时点 btn_arena_challenge_blue → 挑底部最弱对手 (btn_arena_fight_swords_row5 / btn_arena_fight_swords / _row4)
  - state: loop_arena_pick
    action: SLG 进攻阵容配置 (arena_slg_formation_marker) 点蓝色开始战斗 (btn_arena_slg_fight_blue)，或 5 英雄布阵点 btn_explore_quick_deploy → btn_explore_fight_start → 记 summary.arenaBattles + 进入 arena_combat 临界区
  - state: loop_arena_combat
    action: 临界区心跳等待（<=24×1.5s）→ 秒返挑战列表或识别 arena_result_vs_badge 点底部退出发 arena_battle_done → 续战至多 2 场或转退出
  - state: loop_arena_exit
    action: 离开临界区 → 关挑战列表 (modal_upgrade_close_x) / 关快捷队列 / 点左上返回箭头 (tapBackArrowOrKey) 回主城并输出 arena_done
zero_spend_guards:
  - P0 严禁点击右上竞技场商店 BtnShop (top_right @[1300,276..415]，即便带红点) 及相邻 BtnReward
  - P0 严禁点击挑战列表 `+` 买次数按钮 (FreeGroup/Button) 与刷新按钮 (BtnClick / BtnClickNub)
  - 双重免费门控：快捷队列「日常」红点自门控 + 任意状态遇 btn_diamond_instant_yellow 立即关窗并发 arena_daily_done 锁 >=6h
  - 单趟限 <=2 场，不饿死熔炉/科技/训兵/采集等 F25 核心支柱
review_notes: "✅ 已落地（Wave 56.42 / ISS-e08d9c03）：已升级为独立主动日常模块 mod_arena.lua（Tab 3 日常红点自门控 + 双兼容 SLG 进攻阵容配置/5英雄布阵 + 单趟 <=2 场 + 0/5 或未解锁 >=6h 冷却 + 严守零消费红线）。"
```

---

### 模块 07：学院科技研究 (`mod_research.lua`)

- **源文件**：[mod_research.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_research.lua)
- **执行流程链（Wave 55 重构 · 已在 `phone` F13+ 实机验证）**：
  `主城打开左侧快捷队列 (openQuickQueue) → 切「城镇」→ 检查「科技研究 空闲中」(quick_queue_research_idle_go)（同时记录队列1是否空闲 builder1Idle；若研究中则发出 research_busy 干净关闭退出）→ 跳转科研所点固定右侧环形坐标 (975, 2085) 打开「科技研究」树 (research_screen_marker) → [Wave 55 视觉非 MAX 扫描器] 彻底废除旧版 16 静态坐标盲探，按顺序遍历「发展 (265,365) → 经济 (720,365) → 战斗 (1175,365)」三棵科技树：在当前视口用 3 列 × 4 纵向带（12 格 VISUAL_SCAN_BANDS）视觉定位未满级已解锁节点 (research_node_unmaxed，自动跳过 MAX 与灰锁节点，按 tab:scroll:qx:qy 90px 量化去重) → 当前屏扫完则有界纵向滚动 (720,2250 → 720,1050，每标签最多 MAX_SCROLLS_PER_TAB=2 次) → 点开节点弹窗有蓝色「研究」(btn_research_start_blue，严排黄色钻钮) 即点击开始 → 停留 1 拍捕获「获取更多」(优先左侧零钻绿色批量钮 btn_get_more_batch_green_large/_green 最多 4 次，再回退单箱绿钮 ≤6 次或转背包) / 底部免费「联盟互助」(btn_research_alliance_help_blue) / 免费研究加速弹窗 (btn_speedup_use_blue，最多 MAX_FREE_RESEARCH_SPEEDUPS=8 次，严守 0 钻石) → 若三树扫完均被科研所等级前置锁定且队列1空闲，则重开前置节点点「前往」(btn_research_prereq_goto_blue) 跳去升级科研所并清空 furnace 冷却 → 返回主城`

```yaml
module: academy_research
source: modules/whiteout/mod_research.lua
trigger: 主城可见左侧快捷队列 (P5；Phase 1 在研究页直接恢复)
cooldown:
  normal: 60 轮 / 210s
  on_no_eligible_tech: 指数退避 600s → 1200s → 1800s (EMPTY_BACKOFF_SCHEDULE.research + emptyLock 防待机提前唤醒；全前置锁且队列1施工忙时写 1h `_G.GM_RESEARCH_PREREQ_LOCKED_UNTIL_TS` 快捷队列零浪费秒退缓存，队列1空闲或 `cityUpgradesStarted` 即秒清锁)
  on_academy_prereq_jump: research 设 15 轮 / 60s，并立即清空 furnace 冷却去升科研所
visual_scanner: # Wave 55 + Wave 56.69/56.72 + Wave 56.73 (ISS-db1e1385 RESEARCH_TAB_STARVATION)
  anchor: research_node_unmaxed (56px 紧凑无图标遮挡右下蓝边 `0x017DC3` + 窄 `k/n` 胶囊几何 `134px` vs `MAX` `160px`，`sim=91` 严隔胶囊内底与画布，`tapOffset={-64,-75}`；全 975 张三分辨率语料 35/35 TP 0% FP)
  grid_bands: 12 (3 列 × 4 纵向带 VISUAL_SCAN_BANDS，顶带 y1=560 覆盖 `1440×3200`/`1440×2560`/`720×1280` 顶行未满节点，attach="center")
  maxed_cache: research_maxed_nodes_v2 (1800s TTL，且每次 `research_started` 自动清空防止 Tier 自动滚动后坐标桶脏缓存)
  prereq_cache: research_prereq_locked_until_ts_v2 (版本化前置锁丢弃 v1.50.72 脏锁 + `mod_autoloop` `wave5673_research_intel_migrated` 一次性升级清旧退避；`opts.ignorePrereqCache=true` 供 `soloModule="research"` 实机验证直入科技树)
  tabs: [发展 (265,365), 经济 (720,365), 战斗 (1175,365)]
  max_scrolls_per_tab: 4 (swipe 720,2250 -> 720,1050)
  max_free_research_speedups: 8 (btn_speedup_use_blue ONLY)
  solo_test: soloModule="research" (6 场景 `solo_research_scenarios.json`：Tab 1 `0/3` 1440×3200、Tab 1 `1/3` 1440×2560、Tab 1 `0/3` 720×1280 `btn_research_start_blue_720p`、P0 黄钻 `立即完成` 拒点守卫、Solo 忽略活跃 v2 前置锁直入、主循环升级忽略旧版 v1 前置锁)
  telemetry_alignment: 发出 research_started / research_busy / research_tab_scan_summary / research_prereq_locked_builder_busy / research_done 对齐 progressionMetrics & visitEffectiveness
steps:
  - step: 1
    screen: 快捷队列「城镇」页
    action: 同步探测 quick_queue_builder1_idle_go / quick_queue_builder1_busy_go；若 quick_queue_research_idle_go 出现且处于 1h 前置锁缓存同时队列1仍施工忙，立即发出 research_prereq_locked_builder_busy 关闭快捷队列退出（省去 ~33 次无效树扫描）；队列1空闲即清缓存并跳转科研所；研究中则 emit research_busy 收起退出
  - step: 2
    screen: 科研所环形菜单 (参考 Plate 17 左图)
    action: 点固定右侧坐标 (975, 2085, attach="center") 开科技树（第2拍点中心 (720,1450) 收已完成科技气泡，第3拍重试）
  - step: 3
    screen: 科技研究树 (research_screen_marker，参考 Plate 17 右图)
    action: >
      视觉扫描 12 个网格带 (y1=560..2940) 定位未尝试的 research_node_unmaxed（56px 窄胶囊+蓝边锚点天然跳过全部 MAX 与灰锁节点，免疫 `器材优化` 显微镜 / `工具改良` 箱盖顶部溢出与 `木材采集` 原木遮挡）→
      当前视口无节点则纵向滚动（每标签最多 4 次，scroll>=2 无开研无锁时以双分辨率 `research_node_locked_grey*` 灰锁探针确认前置锁）→ 依次扫完发展 / 经济 / 战斗三树并输出 `research_tab_scan_summary`
  - step: 4
    screen: 科技详情弹窗 / 获取更多 / 免费加速
    action: >
      有右半屏 `btn_research_start_blue` / `btn_research_start_blue_720p`（`px >= 0.48*devW` 且无 `btn_diamond_instant_yellow`）则点研究 → 遇获取更多优先左侧零钻绿色批量钮 (btn_get_more_batch_green_large/_green，≤8次) →
      下1拍点免费「联盟互助」(btn_research_alliance_help_blue) → 若开加速弹窗仅点免费蓝色「使用」(≤8次，受 `r.commitSpend` 策略门控)
  - step: 5
    screen: 前置科研所等级不足（队列1空闲 vs 施工忙）
    action: 三树遍历完毕后若队列1空闲则切回前置标签/滚动位并用 research_node_unmaxed + tapMatch 重开节点点 btn_research_prereq_goto_blue 跳转升级科研所；若队列1施工忙且全部未满级节点均被前置锁，发出 research_prereq_locked_builder_busy + research_done(reason="prereq_locked_builder_busy") 并进入 600→1200→1800s 退避
exit_condition: 成功开启研究(+互助/免费加速)、已在研究中(research_busy)、全前置锁等待队列1(prereq_locked_builder_busy)、资源不足转背包、跳转升科研所、或三树均无可研
zero_spend_guard: 绝不点黄色「立即完成」，绝不使用钻石补资源，加速窗仅点安全蓝钮「使用」
review_notes: "" # <-- Wave 56.73 (Ops Wave 38 / ISS-db1e1385) 已根治三端 Tab 1 饿死与 720p MAX 误触，补齐 4 场景跨三分辨率 solo_research 回归
```

#### 目标按钮与界面标注图（Plate 17）

![科研所环形入口与科技研究树 16 点盲探落空可视化](./assets/flows/17_research_academy_tree.png)

**Plate 17 图注（`phone 1440×3200` 实机截图 — Wave 55 / Wave 56.73 修复对照）**：
- **左图（科研所环形菜单）**：**①** 左侧快捷队列跳转科研所 → **②** 点击固定坐标 `(975, 2085)` 打开研究树（命中「研究」按钮）。
- **右图（科技研究「发展」树 — 历史 16 点盲探 vs Wave 55 / Wave 56.73 视觉扫描对照）**：
  - **① 发展 `(265,365)`** · **② 经济 `(720,365)`** · **③ 战斗 `(1175,365)`** · **④ 左上返回** · **识 `research_screen_marker`**。
  - **Wave 56.73 (`ISS-db1e1385`) 彻底根治三端 Tab 1 饿死**：原 `research_node_unmaxed` 含顶部 `0|-228`（被 Tab 1 `器材优化` 显微镜与 `工具改良` 箱盖遮挡）及 `sim=86` 容差=35（在 720p 混淆 `MAX` 胶囊与画布），现已重提为 56px 无图标遮挡蓝边+窄 `k/n` 胶囊锚点（35/35 TP, 0% FP）并配合 `VISUAL_SCAN_BANDS` `y1=560` 与 1800s TTL 自清 `research_maxed_nodes_v2` 缓存！

#### 演进状态（Wave 56.73）
- **[已落地 · Wave 56.73]** `ISS-db1e1385` 三端 Tab 1 `0/3` & `1/3` 视觉扫描器全面升级（35/35 TP, 0/940 FP）+ 1800s TTL 自清 `research_maxed_nodes_v2` 缓存 + `soloModule="research"` 4 场景离线单测全绿。

---

### 模块 08：每日任务与成长任务 (`mod_daily.lua :: registerMissionsFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L937-L1135)
- **执行流程链**：
  `主城检测任务红点 (Priority 1b1b: signal_hud_missions_badge_v3 / 主锚点 / _v2，严先于 qq_daily_sweep、主线与 gather/intel 公平通道) → 点击底部任务图标 (hud_btn_missions / badge) → 若落在「每日任务」页 (missions_header_daily / missions_tab_daily_active)：连续点击绿色「一键领取」/「领取」(btn_missions_claim_all_green / btn_mission_claim_green，上限 10 次) → 探测或切入「成长任务」标签 (missions_tab_growth_inactive_red) 继续点绿色「领取」/主线金卡「领取」→ 若打开的是 Lv.4 仅章节弹窗 (chapter_dialog_close) 则顺手领完 btn_claim_green 后跳过 → 返回主城`

```yaml
module: daily_missions
source: modules/whiteout/mod_daily.lua (registerMissionsFlow)
trigger: 主城出现 signal_hud_missions_badge_v3 / 主锚点 / _v2 (Priority 1b1b，严先于 qq_daily_sweep、guide_chapter_priority 与 gather/intel 公平通道，受 rt.shouldRun("daily_missions") / cond_cd:daily_missions 与 quick_modal 68s/6rd 晚切片守卫门控；待机唤醒同步识别 badge_v3)
cooldown: 90 轮 / 180s（空访持久化指数退避 1800→3600→7200s，领奖即清零）
max_claims_per_visit: 10
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 左下任务区)
    action: 经 rt.shouldRun("daily_missions") 校验后点击 hud_btn_missions / signal_hud_missions_badge_v3 / 主锚点 / _v2（允许 2 拍防 720p 闪烁）
  - step: 2
    screen: 每日任务页 (missions_header_daily，显式排除野外探索锁定弹窗)
    action: 连续点击绿色「领取」(btn_mission_claim_green / btn_claim_green，无按钮时吸收 1 拍 720p 淡入等待)
  - step: 3
    screen: 成长任务标签切换
    action: 若 missions_tab_growth_inactive_red 存在或日常空领则切换至成长页（吸收 1 拍切页缓冲防 missions_header_daily 残留误退）并继续领绿色「领取」
  - step: 4
    screen: 退回主城 (sExit)
    action: tryBackOrClose 返回主城（第 8 轮发 Android Back，上限 10 轮），空访时持久化 >=1800s 退避至 al_eu_missions 与 cond_cd:daily_missions
exit_condition: 每日与成长两页均无绿色「领取」按钮或达 10 次上限 → 回到主城
zero_spend_guard: 仅点绿色「领取」，不点「前往」也不碰付费内容
review_notes: "" # <-- Wave 56.77 (ISS-fce37b84) 已加固 720p 淡入/切页等待、空日常成长页探测与 30m->1h->2h 退避；顶部活跃度进度宝箱待实机无损 PNG 抓帧标定（总表 #14）
```

#### 疑似理解偏差 / 待人工确认点
- **[待实机无损抓帧 · 活跃度顶部里程碑宝箱（总表 #14）]**：目前代码只点击任务列表中的绿色 `btn_mission_claim_green`；为坚持「无实机无损 PNG 截图绝不盲猜锚点」红线，顶部进度条活跃度宝箱（40/80/120/160/200）将在捕获可领发光无损帧后补充锚点。

---

### 模块 09：邮件多标签一键领取 (`mod_daily.lua :: registerMailFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L27-L183)
- **执行流程链**：
  `主城检测邮件红点 (signal_hud_mail_badge / _v2 / _v3) → 点击右下邮件按钮 (hud_btn_mail) → 识别邮件页 (nav.isMailScreen) → 点击右下角「一键已读&领取」(btn_mail_claim_all，同步置位 newSpeedupsHarvested=true 清除施工加速耗尽锁) → [Wave 56 新增多标签红点遍历] 扫描顶部未访问的红点邮件标签 (mail_tab_inactive_red_dot，按 x 坐标 ±85px 去重，最多切换 4 个标签覆盖 战争/联盟/系统/报告)，每切一页重置 claimTapped=false 继续一键领取 → 全部红点标签清空后点左上返回箭头 (btn_top_left_back_arrow) 回主城`

```yaml
module: mail_claim
source: modules/whiteout/mod_daily.lua (registerMailFlow)
trigger: 主城出现 signal_hud_mail_badge / _v2 / _v3 (P10)
cooldown: 120 轮 / 180s
max_tab_switches: 4 # Wave 56 (Gap #07): 自动遍历顶部未访问红点标签 (x ±85px 去重)
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ⑦)
    action: 点击 hud_btn_mail 进入邮件
  - step: 2
    screen: 邮件界面 (mail_screen_header，参考 Plate 10 左图)
    action: 点「一键已读&领取」(btn_mail_claim_all，同步置 newSpeedupsHarvested=true) → 扫描 mail_tab_inactive_red_dot 切换下一未读标签继续一键领取（最多 4 次）
  - step: 3
    screen: 返回主城
    action: 全部红点标签清空或达上限后转 sExit，点击 btn_top_left_back_arrow 回城
exit_condition: 全部带红点标签领取完毕、或出现 mail_empty_text、或无可用按钮
zero_spend_guard: 纯领取免费邮件附件
review_notes: "" # <-- Wave 56 (Gap #07) 已落地多标签红点巡检与逐页一键领取
```

#### 目标按钮与界面标注图（Plate 10 左图；右图为模块 13 常规活动）

![邮件一键领取与常规活动红点巡检](./assets/flows/10_daily_mail_events.png)

**Plate 10 左图图注（邮件模块 — Wave 56 修复对照，`phone 1440×3200`）**：
- **识**：左上角标题「邮件」（`mail_screen_header`）。
- **① 右下「一键已读&领取」**（`btn_mail_claim_all`）：每切到一个红点标签即点击领取并同步刷新 `newSpeedupsHarvested=true`。
- **② 左上返回**（`btn_top_left_back_arrow`）：全标签清空后返回主城。
- **橙色虚框（Wave 56 已修）**：顶部 `战争` / `联盟` / `系统` / `报告` 等未读红点标签现已由 **`mail_tab_inactive_red_dot`** 自动遍历切换（最多 4 个标签，±85px 去重），彻底解决多标签漏领附件与主城邮件红点常亮问题！

---

### 模块 10：7日签到与登录好礼 (`mod_daily.lua :: registerCheckinFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L273-L505)
- **执行流程链**：
  `主城检测 7 日签到/登录好礼红点 (signal_hud_7day_red / signal_hud_7day_calendar_red) → 点击入口 (hud_btn_7day_checkin 或 signal_hud_7day_calendar_red, afterMs=delay+850) → 情况 A（进入「登录好礼」页 login_gifts_free_header）：先吸收 1 拍开窗稳帧 daily_checkin_panel_settle (450ms) → 仅在安全左列免费区 (x<=420) 点击发光免费档 (btn_login_gift_free_glow_16x9 / _glow / _day1_free，支持吞点重试<=2同位与跨天连领<=4总次，校验金光消散；顽固未消发 daily_checkin_glow_persisted 快退并入 already_claimed 退避) 后左上返回 → 情况 B（弹出 7 日签到横幅 checkin_7day_banner）：点绿色「领取」(btn_7day_claim_green) 后关闭横幅 → 返回主城`

```yaml
module: checkin_and_login_gifts
source: modules/whiteout/mod_daily.lua (registerCheckinFlow)
trigger: 主城出现 signal_hud_7day_red 或 signal_hud_7day_calendar_red (P12)
cooldown: 90 轮 / 240s（空访/纯付费红点指数退避 1800→3600→7200s）
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ④)
    action: 优先点 hud_btn_7day_checkin，否则点右上日历红点 signal_hud_7day_calendar_red (delay+850)
  - step: 2
    screen: 登录好礼页 (login_gifts_free_header) 或 7日签到横幅 (checkin_7day_banner)
    action: 登录好礼页首入稳帧 1 拍 (daily_checkin_panel_settle 450ms)，仅在左列免费区点 btn_login_gift_free_glow_16x9 / _glow / day1_free 并校验消散（同位<=2次，总计<=4次）；横幅页点 btn_7day_claim_green (最多1次)
  - step: 3
    screen: 退回主城
    action: 点左上返回箭头或点击横幅外部关闭 → 返回主城
exit_condition: 免费金光全部领完消散、达到同位重试上限(<=2)或界面无免费可领钮
zero_spend_guard: 严禁点击 US$0.99 付费解锁与右列史诗付费档位（左列跨相位锚点严格 x<=420，tapOffset={-85,48} 落点正中 x=280 距付费史诗 >480px、距 US$0.99 >755px）
review_notes: "Wave 56.110 已落地：btn_login_gift_free_glow_16x9 升级跨相位右外缘金光（Day-3 双相位 + Day-1 3/3 golden TP, 0/2,316 FP）并补齐独立 solo_checkin_scenarios.json；叠加 Wave 56.109 跨天连领与防停滞护盾"
```

---

### 模块 11：VIP 每日点数与免费宝箱领取 (`mod_daily.lua :: registerVipFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L465-L719)
- **执行流程链**：
  `主城检测 VIP 红点 (signal_hud_vip_red，未处 vip_daily_claimed_until_ts 4h 锁且满足 maxSliceVipSec=72 预算) → 按序点击顶部 VIP 图标 (hud_btn_vip → hud_btn_vip_active_gold → signal_hud_vip_red) → 若弹出北极熊「连续登录天数」弹窗先点 X 关闭 (modal_vip_login_days_close_x / modal_vip_login_close_x) → 在 VIP 界面 (nav.isVipScreen) 依次点击带红点的每日 VIP 点数「领取」(btn_vip_daily_points_red) 与受 isVipSpendHazardOpen 零消费守卫保护的免费每日 VIP 宝箱绿钮 (btn_vip_daily_free_chest_green，含 1 拍 450ms 稳帧) → 若弹出领奖横幅 (prompt_tap_to_exit / banner_chapter_reward) 经安全左下空边 (120, 3060, attach="bottom") 点退 (daily_vip_dismiss_reward_banner，远离 20:57:46 与 US$9.99) → 输出规范 daily_vip_done，经 btn_top_left_back_arrow 回主城；成功领取后通过 onClaimed 写入 14400s vip_daily_claimed_cooldown，空访/已领付费红点按 EMPTY_BACKOFF_SCHEDULE.vip = {3600, 7200, 14400} 阶梯退避`

```yaml
module: vip_daily_points
source: modules/whiteout/mod_daily.lua (registerVipFlow)
trigger: 主城出现 signal_hud_vip_red (P11，未处 vip_daily_claimed_until_ts 4h 锁且满足 maxSliceVipSec=72)
cooldown: 90 轮 / 240s（成功领点数/免费宝箱落盘 14400s vip_daily_claimed_cooldown；空访/已领付费红点 3600→7200→14400s）
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ②)
    action: 依次尝试 hud_btn_vip → hud_btn_vip_active_gold → signal_hud_vip_red
  - step: 2
    screen: VIP 界面 (nav.isVipScreen)
    action: 先关闭「连续登录天数」弹窗 → 点 btn_vip_daily_points_red 领每日 VIP 经验 → 受 isVipSpendHazardOpen 守卫点 btn_vip_daily_free_chest_green 领 VIP 每日免费宝箱（1 拍 450ms 稳帧）→ 奖幅 prompt_tap_to_exit/banner_chapter_reward 经安全左下 (120,3060,bottom) 点退 → 发规范 daily_vip_done
  - step: 3
    screen: 退回主城
    action: VIP 页退出第 1 拍直接点 btn_top_left_back_arrow（防止其他弹窗锚点抢占）
exit_condition: 已领取点数/免费宝箱（写入 14400s 锁）或无免费可领钮（发 daily_vip_done reason="already_claimed" + 3600→7200→14400s 退避）→ 返回主城
zero_spend_guard: 绝不点击消耗钻石激活 VIP、底部 20:57:46 或 US$9.99 购买 VIP 付费礼包按钮（btn_vip_daily_free_chest_green 严格限域 y2=815，退奖点 (120,3060,bottom) 远离底部付费区）
review_notes: "" # <-- Wave 56.107 Addendum 已落地 VIP 每日免费宝箱（总表 #14）
```

#### 演进状态（Wave 56.107 Addendum）
- **[✅ 已落地 · Wave 56.107 Addendum（Ops Wave 72 Pillar 2C/2D，总表 #14）]**：经无损帧 `w72_mumu2_vip2_screen.png` 提取 `btn_vip_daily_free_chest_green`（`attach="bottom_right"`, `region={520,755,615,815}`, `strictRegion=true`, `minScore=0.95`, `fallback=false`，距下方黄色 `US$9.99` `BtnBuy` `>=190px/@720p`，全语料 + `golden_corpus` `0 FP`），配合安全左下 `(120,3060,bottom)` 退 `prompt_tap_to_exit` 奖幅、规范 `daily_vip_done`、`vip_daily_claimed_cooldown` `14400s`（4h）与 `EMPTY_BACKOFF_SCHEDULE.vip = {3600,7200,14400}` 完成 VIP2 每日免费宝箱零消费闭环。

---

### 模块 12：联盟中心五连流水线：宝箱 → 科技 → 互助 → 领地仓库 → 商店 & 无盟自动申盟 (`mod_alliance.lua` / `M_alliance`)

- **源文件**：[mod_alliance.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_alliance.lua)（Wave 56.50 / `ISS-3cedd887` 独立抽离深化，组合复用 `S10_shop` [shared_shop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_shop.lua)；`mod_daily.lua` 保留薄重导出兼容）
- **执行流程链**：
  `主城点底部「联盟」(hud_btn_alliance) → 若未入盟 (modal_alliance_welcome_banner / alliance_join_screen_marker) 则经 stepUnalliedAutoApply 点免费绿色「加入」(btn_alliance_join_green, { commit = true }, 发 alliance_apply_sent + >=30m 冷却，P0 严禁「建立联盟」) → 已入盟在联盟中心按 5 步顺序串联执行：①「联盟宝箱」免费绿领(战利品+盟友赠礼) → ②「联盟科技」仅右侧蓝钮免费资源捐献(严禁左黄钻) → ③「联盟互助」免费绿「全部帮助」→ ④「联盟领地」(btn_alliance_territory_tile) →「查看仓库」(btn_alliance_territory_warehouse) 免费绿领({ commit = true }, 发 alliance_warehouse_claimed / alliance_warehouse_empty + 12h 冷却) → ⑤「联盟商店」复用 shared_shop.stepBuy 银蓝联盟币白名单购加速 → 返回主城；支持 soloModule="alliance" 三段式归位单测`

```yaml
module: alliance_pipeline
source: modules/whiteout/mod_alliance.lua
status: stable
trigger: 主城 `modAlliance.hasAnyDueSubflow` 门控（`signal_hud_alliance_red` 红标或商店/领地仓库 12h 窗口到期或周期巡检到期才进；全子项在冷却内主城零空进；soloModule="alliance" 支持 8 场景归位+Wave 50 门控单测）
cooldown:
  alliance_pipeline: 120 轮 / 180s（全子项条件跳过时置 1800s 周期巡检冷却）
  alliance.tech_donate: 27000s (7.5h 蓄满冷却；未满 25 跳过且记录 module_condition_skipped)
  alliance.chest: 300s（无宝箱空退 1800s，严格门控 `signal_alliance_chest_red`）
  alliance.help: 180s（无待助空退 600s，严格门控 `signal_alliance_help_red`）
  alliance.territory_warehouse: 43200s (12h)
  alliance.shop: 43200s (12h；空店/币不足 7200s 退避，风险熔断 3600s 退避)
params (gmide.conditions.json / _G.GM_MODULE_POLICY):
  alliance.tech_donate.minDonationsToEnter: 25 # Wave 56.72: 跨分辨率相对 `btn_alliance_tech_tile` OCR 识别红标次数 >= 25 才进入
  alliance.tech_donate.maxDonationsPerVisit: 25
  alliance.tech_donate.refillCooldownSec: 27000
  alliance.chest.maxChestClaims: 10
  alliance.territory_warehouse.warehouseCooldownHours: 12
  alliance.shop.maxShopBuys: 6
  shop_item_priority:
    - alliance_shop_item_5m_build (今日 & 本周)
    - alliance_shop_item_1h_build (今日 & 本周 -40%)
    - alliance_shop_item_1h_research (仅在切到「本周」后买，保留联盟币优先买建造加速)
steps:
  - step: 1
    screen: 联盟中心 (参考 Plate 11 左图)
    action: 五大子项各自独立调用 `rt.shouldRun(...)` 与 `rt.enterSubflow`/`rt.exitSubflow` 标准化遥测，未达标项发 `module_condition_skipped` 零点击跳过
    anchor: signal_alliance_chest_red / btn_alliance_tech_tile (OCR>=25) / signal_alliance_help_red / btn_alliance_territory_tile / btn_alliance_shop_tile
  - step: 2
    screen: 联盟宝箱 (alliance_chest_screen_header，参考 Plate 12 左图)
    action: 仅当 `signal_alliance_chest_red` 亮起才进，点绿「一键领取/领取」→ 切「盟友赠礼」再领免费箱 → 返回联盟中心（严禁点蓝色买礼包「前往」）
  - step: 3
    screen: 联盟科技 (nav.isAllianceTechScreen，参考 Plate 11 右图)
    action: 仅当 OCR 满 25 次（或弹窗内 `次数：X/25` 达标）才进；优先点绿拇指推荐科技 `alliance_tech_recommend_thumb`，无推荐时自动回退点未满级金框科技 `alliance_tech_node_donatable` → 仅点右侧蓝色资源捐献 `btn_alliance_tech_donate_blue` (`attach="center"`, 0/500 FP, <=25次) → 捐满设 7.5h 持久化冷却并关 X 返回
    anchor: alliance_tech_recommend_thumb / alliance_tech_node_donatable / btn_alliance_tech_donate_blue
  - step: 4
    screen: 联盟互助 (alliance_help_screen_header，参考 Plate 12 右图)
    action: 仅当 `signal_alliance_help_red` 亮起才进，点底部绿色「全部帮助」→ 返回联盟中心（严禁点月卡蓝色「查看」）
  - step: 5
    screen: 联盟商店 (alliance_shop_screen_header)
    action: 12h 周期窗口触发，先扫「今日」买建造加速 → 切「本周」买 -40% 建造/研究加速 → 弹窗仅点银蓝联盟币图标确认钮 `btn_alliance_shop_buy_coin` (无价格数字像素、全 3 分辨率 0/500 FP)，购完设 12h 冷却、空店设 2h 退避
exit_condition: 达标子项全部完成（或全项门控跳过 / 未入盟）→ 退回主城
zero_spend_guard: >
  宝箱禁点买礼包「前往」；科技严限右半屏 `x >= 0.50*W` 蓝钮，禁点左侧黄色钻石捐献；
  互助禁点月卡「查看」；商店确认仅锁银蓝联盟币图标，遇「获取更多」立即关 X
review_notes: "Wave 56.118 (Ops Wave 83 / mumu2:ISS-179dad76) 已落地：hasAnyDueSubflow 增补主城浮动绿色握手互助气泡 btn_city_embassy_help_bubble ('hud_help_bubble')，并将热信号/曾被晚切片延后或超 30m 未派发的 alliance 提权至 Priority 1b1c（严先于 qq_daily_sweep/主线/gather/intel 公平通道）；叠加 Wave 56.110 打断回弹重试与 Wave 56.72 声明式条件/OCR/子流程遥测"
```

#### 目标按钮与界面标注图（Plates 11、12）

![联盟中心四步流水线与联盟科技推荐捐献](./assets/flows/11_daily_alliance_hub_tech.png)

**Plate 11 图注（`phone 1440×3200` 实机截图）**：
- **左图（联盟中心）**：按严格顺序 **①** `btn_alliance_chest_tile` → **②** `btn_alliance_tech_tile` → **③** `btn_alliance_help_tile` → **④** `btn_alliance_shop_tile` → **⑤** `btn_top_left_back_arrow`。
- **右图（联盟科技）**：识别标题 `alliance_tech_screen_header` → **①** 点击带绿色大拇指的推荐科技 `alliance_tech_recommend_thumb` → 弹窗内仅点右侧蓝色资源捐献（≤25 次）→ **②** 返回联盟中心。

![联盟宝箱双标签免费领与联盟互助禁区保护](./assets/flows/12_daily_alliance_chest_help.png)

**Plate 12 图注（`phone 1440×3200` 实机截图）**：
- **左图（联盟宝箱）**：**①** 「战利品宝箱」页领免费绿钮 → **②** 切「盟友赠礼」再领免费箱 → **③** 返回；中部蓝色「前往」（购买礼包发盟友箱）为**紫红禁区**。
- **右图（联盟互助）**：**①** 有待助项时点底部绿色「全部帮助」→ **②** 返回进入联盟商店；中上方蓝色「查看」（月卡自动互助特权）为**紫红禁区**。

---

### 模块 13：常规活动红点与发光里程碑宝箱巡检 (`mod_daily.lua :: registerEventsFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L1137-L1322)
- **执行流程链**：
  `主城检测右上「常规活动」红点 (signal_hud_events_regular_red) → 点击进入常规活动页 (events_regular_screen_header) → 在当前标签页优先连点绿色「领取」(btn_event_claim_green) → [Wave 56 新增] 扫描并点击带金色光芒光晕的可领取阶段积分宝箱 (event_milestone_chest_glow，单趟最多 6 个宝箱，与绿钮合并计入上限 12 次，同步置位 newSpeedupsHarvested=true) → 依次点击顶部未访问过的红点标签 (event_tab_inactive_red_dot，按 x 坐标 ±85px 去重，最多切换 4 次) → 顶部标签栏向左滑动 1 次 (1200,420 → 300,420) 继续检查隐藏在右侧的红点标签 → 全部扫完点左上返回回主城`

```yaml
module: regular_events
source: modules/whiteout/mod_daily.lua (registerEventsFlow) + shared_event_claim.lua + mod_ranked_events.lua
trigger: 主城出现 signal_hud_events_regular_red / _16x9 且 rt.shouldRun("regular_events") 通过 (P16)
cooldown: 900 轮 / 策略 1800s (30m；无免费可领或遇付费/耗钻页签持久化 3600→5400→7200s 退避并联动冷却 ranked_events)
limits:
  max_event_claims: 12
  max_milestone_chest_claims: 6 # Wave 56 (Gap #05): event_milestone_chest_glow 发光里程碑宝箱上限
  max_tab_switches: 4
  tab_bar_left_swipes: 1
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ③)
    action: 经 rt.shouldRun("regular_events") 与 event_hub_paid_or_empty_until_ts 门控校验后点击 signal_hud_events_regular_red / _16x9
  - step: 2
    screen: 常规活动页 (events_regular_screen_header / _16x9，参考 Plate 10 右图)
    action: >
      0. P0 付费/耗钻页签硬盾优先检查（btn_instant_finish_diamond_bottom / hazard_turntable_paid_spin_yellow / btn_buy_use_yellow / modal_cash_shop_header 等，命中即零点击退出并记 paid_tab_policy_denied + >=3600s 退避）→
      1. 连点绿色「领取」(btn_event_claim_green / _16x9) →
      2. 点击带金色光晕的就绪里程碑宝箱 (event_milestone_chest_glow，≤6次，同时置 newSpeedupsHarvested=true) →
      3. 切换未访问的 event_tab_inactive_red_dot / _16x9 → 左滑顶部栏 1 次继续扫
  - step: 3
    screen: 退回主城
    action: 点击 btn_top_left_back_arrow 回主城；领奖后写 >=1800s 检查冷却，零领/付费页签写 >=3600s 退避（cond_cd:regular_events + al_eu_events + ranked_events 联动）
exit_condition: 命中 P0 付费页签硬盾、切满 4 个标签或滑完后无未访问红点 / 达总领取上限 → 返回主城
zero_spend_guard: 绝不点击任何「前往」、转盘付费抽、黄色耗钻钮或付费礼包档位；只认绿色「领取」与金色发光光晕宝箱
review_notes: "" # <-- Wave 56.77 (ISS-bac21c24 / hsqsl#87) 已接入 30m 策略冷却、>=1h 持久化退避、rt.shouldRun/rt.getModuleParam 与 ranked_events 联动耦合
```

#### 目标按钮与界面标注图（参考前文 Plate 10 右图）
- **Plate 10 右图图注（常规活动 — Wave 56 修复对照，`phone 1440×3200`）**：
  - **识**：`events_regular_screen_header`（「常规活动」标题）。
  - **① 顶部红点标签**（`event_tab_inactive_red_dot`）：依次切换查看。
  - **② 左上返回**（`btn_top_left_back_arrow`）：巡检完毕退出。
  - **橙色虚框（Wave 56 已修）**：针对「最强王国」等活动中的**发光阶段积分宝箱**（145K / 996K / 3.5M），Wave 56 新增金色光芒光晕锚点 **`event_milestone_chest_glow`**，单趟自动领取最多 6 个就绪宝箱并同步清除施工加速耗尽标记！

---

### 模块 14：丰收与欢宴季节活动 (`mod_daily.lua :: registerHarvestFeastFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L1328-L1577)
- **执行流程链**：
  `主城检测右上「丰收与欢宴」红点 (signal_hud_harvest_feast_red) → 点击进入季节活动中心 (harvest_feast_screen_header) → 在活动内按以下严格零消费顺序巡检：①「丰饶盛宴菜单」点「全部使用」(btn_harvest_feast_use_all) 消耗免费食材袋 → ②「美食大集结」战令仅点左侧免费列发光奖励 (harvest_feast_pass_free_glow，锁定 x=272..528 绝不碰中右付费列) → ③「喀莎的许愿屋」领 10 抽里程碑宝箱 (+3000免费钻 hf_wish_milestone_10_ready) → 消耗已拥有的免费白字许愿券 x1 (btn_hf_wish_ticket_x1，绝不碰红字 0 券或加号买券) → ④ 切「委托」子标签 (hf_subtab_commissions_red) 领绿色「领取」(btn_hf_commission_claim_green) 后切回许愿屋花掉刚领的券 → 按需依次切过「菜单」「战令」「许愿屋」标签 → 点活动专用返回 (btn_harvest_feast_back) 回主城`

```yaml
module: seasonal_harvest_feast
source: modules/whiteout/mod_daily.lua (registerHarvestFeastFlow)
trigger: 主城出现 signal_hud_harvest_feast_red (P13)
cooldown: 120 轮 / 240s
max_claims_per_visit: 16
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ⑤)
    action: 点击 signal_hud_harvest_feast_red
  - step: 2
    screen: 丰收与欢宴活动内 (harvest_feast_screen_header)
    action: >
      1. 菜单「全部使用」→ 2. 战令最左免费列发光奖励 → 3. 许愿屋10抽里程碑箱 →
      4. 已拥有白字许愿券 x1 → 5. 委托绿色「领取」→ 领完委托切回许愿屋继续抽免费券
  - step: 3
    screen: 退回主城
    action: 点 btn_harvest_feast_back 返回主城
exit_condition: 3 大子页签巡检完毕且无可领免费项 / 达 16 次上限
zero_spend_guard: 战令锚点坐标硬锁左侧免费列 x=272..528；许愿券 sim=92 硬锁蓝券+白字 x1，严禁点付费战令/礼包/买券+号
review_notes: "" # <-- 可批注：季节活动结束后是否应停用或替换为新季节活动
```

---

### 模块 15：联盟红包 (`mod_daily.lua :: registerRedPacketFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L1579-L1718)
- **执行流程链**：
  `主城检测底部聊天栏旁红包图标 (signal_hud_red_packet) → 点击打开联盟聊天 → 点击聊天流中的「熔炉升级红包」卡片 (chat_red_packet_card) → 点击橙色「开启」按钮 (btn_red_packet_open_orange) 领取免费钻石 → 点红包关闭叉 (modal_red_packet_close_x) → 通过 tryBackOrClose (btn_chat_close_x) 关闭聊天回主城`

```yaml
module: alliance_red_packet
source: modules/whiteout/mod_daily.lua (registerRedPacketFlow)
trigger: 主城出现 signal_hud_red_packet (P9)
cooldown: 90 轮 / 120s
steps:
  - step: 1
    screen: 主城 HUD
    action: 点击 signal_hud_red_packet 进入联盟聊天
  - step: 2
    screen: 联盟聊天界面
    action: 点击红包卡片 (chat_red_packet_card) → 点橙色「开启」(btn_red_packet_open_orange) → 关红包弹窗 (modal_red_packet_close_x)
  - step: 3
    screen: 退回主城
    action: 关闭聊天窗口 (btn_chat_close_x) 返回主城
exit_condition: 成功开启 1 个红包或聊天内无红包卡片
zero_spend_guard: 仅抢盟友发送的免费钻石红包，绝不发红包
review_notes: "" # <-- 可批注：连续有多个盟友红包时是否希望一次抢完再退聊天？
```

---

### 模块 16：英雄大厅：招募、养成、特训营共鸣与英雄装备 (`mod_hero.lua` + `mod_hero_equip.lua` / `M_hero`)

- **源文件**：[mod_hero.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hero.lua) · [mod_hero_equip.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hero_equip.lua)（Wave 56.52 / `ISS-1ab453ba` 新增特训营共鸣 & 英雄装备深化模块 + 修复全舰队 `[hero]` 零产出）
- **执行流程链**：
  `主城点底部「英雄」(hud_btn_hero) → [mod_hero] 碎片解锁 → 免费/白字钥匙招募 → 优先点红点英雄 (hero_list_red_dot)，无红点时首访自动点左上 1 号主力英雄卡 (hero_list_top_card_inspect) 捕获绿箭头 XP 升级与技能红点（满级/无资源则触发 hero_all_capped_or_empty 与 900→1800→3600s 阶梯退避）→ [mod_hero_equip] 周期低优先级巡检（>=4h 冷却）：进「特训营」(btn_hero_drill_camp_entry) → 确认 hero_drill_screen_marker → 仅点第 1 排已解锁免费白色「+」槽位 (btn_hero_drill_empty_plus, { commit = true }，P0 严禁下排锁定挂锁付费槽) 或 15 本解锁后装备穿戴强化（15 本前识别 hero_detail_tab_equip_locked 优雅退避）；支持 soloModule="hero_equip" 三段式归位单测`

```yaml
module: hero_equip
source: modules/whiteout/mod_hero_equip.lua
status: stable
trigger: 周期低优先级巡检（快捷队列已解锁 + 4h 持久化冷却；soloModule="hero_equip" 直入三段式归位单测）
anchors:
  - btn_hero_drill_camp_entry (M.HERO, bottom_left)
  - hero_drill_screen_marker (M.HERO, bottom, 0/499 FP)
  - btn_hero_drill_empty_plus (M.HERO, bottom Row-1 y=2320..2530, 0/499 FP)
  - hero_detail_tab_equip_locked (M.HERO, bottom_right, 0/499 FP)
zero_spend_guard: P0 铁律：仅分配第 1 排已解锁免费白色「+」槽位与 Lv.15+ 免费装备穿戴强化，全不可逆点击带 commit=true，严禁下排锁定挂锁付费槽/升星基金/0 钥匙钻抽
review_notes: "✅ 已落地（Wave 56.52 / ISS-1ab453ba）：M_hero 特训营共鸣 & 装备模块独立上线并修复全舰队 hero 零产出。"
```

```yaml
module: hero_hall_and_recruit
source: modules/whiteout/mod_hero.lua
status: stable
trigger: 主城出现 signal_hud_hero_red 或 探险战败后置位 tracker.postDefeatHeroCheck (P15)；特训营/装备低优先级 4h 周期巡检；soloModule="hero_equip" 直入三段式归位单测
cooldown:
  hero_module: 120 轮 / 180s（空访指数退避 900→1800→3600s）
  hero_equip_module: 1800 轮 / 14400s (4h)
  hero_recruit_subcooldown: 无可免费/钥匙抽时设 15 轮 / 180s（follow_guide 让出时设 30 轮 / 120s）
limits_in_autoloop:
  max_shard_unlocks: 3 # Wave 55: hero_card_recruitable_green 碎片免费解锁
  max_free_recruits: 3
  max_key_recruits: 3 (独立 whiteout-daily 脚本设为 0，仅抽免费)
  max_key_confirm_tries: 2 # Wave 51 (ISS-7d76ab50): 使用确认弹窗断路器
  max_hero_browse: 4
  max_levelups_per_hero: 15
  max_starups_per_hero: 6
  max_skillups_per_hero: 6
steps:
  - step: 1
    screen: 英雄列表 (hero_list_header，参考 Plate 13 左图)
    action: >
      1. 优先解锁绿色「可招募」碎片卡片 (hero_card_recruitable_green) →
      2. 双布局点击 btn_hero_recruit_entry_right (特训营右移版) / btn_hero_recruit_entry (居中版)，连续 2 拍未中则直通养成 →
      3. 招募完毕点 hero_list_red_dot 进详情
  - step: 2
    screen: 英雄招募 (hero_recruit_screen_marker / _v2，参考 Plate 13 右图 & Plate 14 右图)
    action: >
      1. 绿色免费 (btn_recruit_free_green) →
      2. 银钥匙多抽 (btn_recruit_silver_key_multi) →
      3. 金钥匙多抽 (btn_recruit_gold_key_multi) →
      4. 银钥匙 x2/x1 (btn_recruit_silver_key_x2 / _x1) →
      5. [Wave 55] 金钥匙单抽 (btn_recruit_gold_key_x1) →
      6. 若弹使用确认点 btn_hero_key_confirm_yellow (双零钻门控 + 2 拍断路器) → 动画超时点底部 (720,3110) 跳过 → 左上返回列表
  - step: 3
    screen: 英雄详情 (hero_detail_tab_attr，参考 Plate 14 左图)
    action: >
      1. 升级 (hero_levelup_red_dot 兼容 720p；遇 EXP 获取更多立刻关 X 置 heroLevelShortage) →
      2. [Wave 55 零盲跳] 仅检测到专用 hero_starup_btn_red_dot 才进升星页(且仅绿条满格点升星) →
      3. 技能红点遍历 6 槽 → 点 hero_detail_next_arrow 切下一位(最多 4 位)
exit_condition: 招募完成且英雄列表无红点 / 浏览满 4 位 → 退回主城
zero_spend_guard: >
  钥匙锚点 sim=92 硬锁金属钥匙图标+白色数字，绝不命中红字 x1/x10(0把钥匙)或钻石购买；
  tryTapKeyConfirm 严格排除 btn_diamond_instant_yellow / 储值中心 / 首充弹窗且最多 2 拍断路；
  升星仅认专用红点且碎片条全绿；EXP/技能遇「获取更多」立即关 X 中止
review_notes: "" # <-- Wave 51/55 已彻底解决特训营右移、金钥匙 x1、720p 红点与盲跳升星；唯一待策略确认项见总表 #04（是否囤钥匙留给活动）
```

#### 目标按钮与界面标注图（Plates 13、14）

![英雄列表双按钮右移失配与英雄招募 Wave 49 银钥匙修复](./assets/flows/13_hero_list_recruit_keys.png)

**Plate 13 图注（`phone 1440×3200` 实机截图）**：
- **左图（英雄列表 — Wave 55 修复对照）**：
  - **识**：`hero_list_header`；**①** `hero_list_red_dot` 点选带红点英雄进详情（Wave 55 同时支持绿色 `hero_card_recruitable_green` 碎片免费解锁）。
  - **橙色虚框 `!` vs `?`（Wave 55 已修）**：已新增右移版 **`btn_hero_recruit_entry_right`** 完整覆盖中后期解锁「特训营」后的右侧「英雄招募」按钮，并保留前期居中版 `btn_hero_recruit_entry` 实现双布局兼容；同时加入 `hero_recruit_entry_miss_fallback`（2 拍未中直接转红点养成）与 `btn_furnace_speedup_bottom_right` 英雄页隔离，彻底根除 `hero_list_wait` 空退与加速按钮误触！
- **右图（英雄招募，持有 2 把银钥匙）**：
  - **识**：`hero_recruit_screen_marker_v2`（「高级招募」标题区，覆盖全分辨率）。
  - **①** `btn_recruit_silver_key_x1`（白字 `x1`），配 Wave 51 重标定 `btn_hero_key_confirm_yellow` 零钻断路器。
  - **②** 银钥匙多抽区域（需 ≥10 把或对应多抽档位才亮白字）。
  - **禁（紫红框）**：下方史诗招募红字 `x1`（持有 0 把金钥匙），严禁点击（防弹钻石购买）。
  - **③** 左上返回并设招募冷却。

![英雄详情养成流程与免费加金钥匙招募对比](./assets/flows/14_hero_detail_free_recruit.png)

**Plate 14 图注（`mumu2 720×1280` 实机截图）**：
- **左图（英雄详情 — Wave 55 修复对照）**：
  - **① 蓝色「升级」**（`btn_hero_levelup_blue` + 720p 兼容 `hero_levelup_red_dot`，含 EXP 不足断路器）· **② 专用升星红点**（Wave 55 已由盲偏移 `hero_detail_tab_attr_red` 替换为专用 **`hero_starup_btn_red_dot`**，零盲跳！）· **③ 技能标签红点**（`hero_detail_tab_skill_red`）· **④ 切下一英雄**（`hero_detail_next_arrow`）。
- **右图（英雄招募：同时有免费 + 3 银钥匙 + 1 金钥匙 — Wave 55 修复对照）**：
  - **① 优先绿色「免费」**（`btn_recruit_free_green`）→ **② 银钥匙多抽 `×3`**（`btn_recruit_silver_key_multi`）。
  - **橙色虚框（Wave 55 已修）**：已补齐史诗招募白字 **`btn_recruit_gold_key_x1`** 单抽锚点！
  - **禁（紫红框）**：右侧红字 `x10`（不足 10 把金钥匙），严禁点击。

#### 演进状态与待人工确认策略
- **[已落地 · Wave 51 / Wave 55]** 特训营右移双布局 `btn_hero_recruit_entry_right`、`hero_card_recruitable_green` 碎片免费解锁、`btn_recruit_gold_key_x1` 金钥匙单抽、`btn_hero_key_confirm_yellow` 2 拍零钻断路器、720p 升级红点 + EXP 不足断路器及 `hero_starup_btn_red_dot` 零盲跳升星已全部落地。
- **[待人工策略拍板 · 钥匙囤积偏好（总表 #04）]**：请确认日常自循环是否希望继续自动花掉白字银/金钥匙（默认 `maxKeyRecruits=3`），还是改为囤积留给 SVS / 冻土之王活动（仅抽免费与主线任务）；另英雄详情内页招募入口待后续实机无损 PNG 抓帧标定。

---

### 模块 17：探险推图与挂机宝箱 (`mod_exploration.lua`)

- **源文件**：[mod_exploration.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_exploration.lua)
- **执行流程链**：
  `主城检测探险红点 (signal_hud_explore_red) 或点击底部「探险」(hud_btn_explore) → 进入「探险」主页 (explore_hub_header / explore_hub_header_720p) → [阶段1·挂机宝箱] 若有绿色「领取」挂机宝箱气泡 (explore_idle_chest / explore_idle_chest_720p / explore_idle_chest_full / explore_idle_chest_pill_green)，点开后点绿色「领取」(btn_explore_claim_chest)（若已空则点右上 X modal_close_x_upper）→ [阶段2·推图] 若非 chestOnly 且胜场 < maxBattles（自循环默认 1 场），点底部蓝色「探险 / Explore」(btn_explore_battle / 纯视觉常规关 btn_explore_battle_universal / 纯视觉 Boss 关 btn_explore_battle_boss_universal，未知徽章兜底 rawExploreHubHeader 防 arena_screen_header_16x9 误盲；若 9 拍超时且 battlesWon==0 且 not chestClaimedThisFlow 则强制触发 onBlocked("hub_wait_timeout") 退避) → 进入「小队设置」(sDeploy)：最多点 1 次「一键上阵」(btn_explore_quick_deploy) → 点绿色「战斗」(btn_explore_fight_start) → [Wave 54 + Wave 56.21 实时战斗临界区接管] 进入战斗等待 (sCombat)：通过 explore_combat_pause_btn / explore_combat_auto_btn 识别实机战斗态（含调度器 Phase 0 跨切片直接接管 explore_live_combat_resume 及已展开胜利页 explore_victory_resume），进入 Wave 8 临界区 beginCritical("exploration_combat") 并执行 heartbeat("exploration_combat") + sleep(1200)；战斗结束、暂停钮消失后若胜利/奖励渐变尚未亮出按钮，在第 2 与第 4 拍点击安全上中奖杯区 (720,900,attach="center", label="explore_victory_anim_skip") 快进动画，全出口（胜/负/回城/回主页/回布阵/超时）严格配对 endCritical("exploration_combat") 零泄漏 → [结算] 胜利由本地直接处理，达上限点「返回城镇」(btn_explore_return_city) 并记录 15s 胜利宽限期，未达上限点「继续探险」(btn_explore_next_stage)；**战败**直接点「返回城镇」并写入 300s/200 轮跨切片硬锁！`

```yaml
module: exploration
source: modules/whiteout/mod_exploration.lua (isInLiveCombat, registerFlow & register)
trigger:
  live_combat_or_victory_resume (Phase 0): 检测到 explore_combat_pause_btn / explore_combat_auto_btn 或已展开胜利页 btn_explore_return_city / btn_explore_next_stage 无视冷却立即接管 loop_exp_combat
  explore_red (P21a): 主城出现 signal_hud_explore_red
  explore (P21b): 主城出现 hud_btn_explore 且未处于战败冷却
cooldown:
  normal: 90 轮 / 180s
  on_defeat: explore 硬锁 200 轮 / 300s (_G.GM_EXPLORE_DEFEAT_UNTIL_TS 跨切片持久化)；guide 锁 max(guideCD, 120轮) / 300s；Wave 56.17 仅在 hero 未处于空访锁且本次战败尚未检视 (_G.GM_POST_DEFEAT_HERO_CHECKED_TS ~= defeatTs) 时清 hero 冷却并置单次 postDefeatHeroCheck=true
  on_blocked_bounce: 200 轮 / 240s (连续 2 次点「探险」未进布阵页或布阵无响应)
limits:
  max_battles_in_autoloop: 1 (独立 whiteout-daily 为 chestOnly=true，只领宝箱不打关)
  combat_timeout_sec: 90 (45 拍 × 2000ms 心跳，严守 gmRuntime maxHeartbeatSec=120；战后允许额外 5 拍含第 2/4 拍跳帧)
steps:
  - step: 1
    screen: 探险主页 (explore_hub_header / explore_hub_header_720p，参考 Plate 15 左图)
    action: 先点 explore_idle_chest → 弹窗点 btn_explore_claim_chest → 再点底部蓝色「探险」(btn_explore_battle)
  - step: 2
    screen: 小队设置 (参考 Plate 15 右图)
    action: 最多点 1 次 btn_explore_quick_deploy → 点绿色「战斗」(btn_explore_fight_start)
  - step: 3
    screen: 实时战斗与结算 (参考 Plate 16)
    action: >
      1. 战斗中由 explore_combat_pause_btn / explore_combat_auto_btn 进入 beginCritical("exploration_combat") 并锁定实时战斗心跳（防误退出），遇技能教学提示自动点 →
      2. [Wave 56.21 ISS-5b2fb3fc] 战斗刚结束暂停钮消失时，第 2/4 拍点击安全上中 (720,900,attach="center", label="explore_victory_anim_skip") 跳过 12s 奖励渐变 →
      3. 胜利达上限先 emit explore_battle_win 并 endCritical("exploration_combat") 再点 btn_explore_return_city (否则点 btn_explore_next_stage)，并写 lastExploreVictoryAt (15s 防误判战败) →
      4. 战败（含 4 行横幅与无胜利直返主城兜底）配对 endCritical 并直接返城触发 300s 跨切片战败硬锁（单次去重计数）
exit_condition: 宝箱已领且胜场达上限 / 战败 / 入场被阻 → 返回主城（所有出口均释放 exploration_combat 临界区）
zero_spend_guard: 战败界面严禁跟随引导手势（防止跳转付费英雄礼包或死循环推图）；动画跳帧落点严格位于上中奖杯中性区
review_notes: "" # <-- Wave 50/54/55/56.21 (ISS-5b2fb3fc) 已完成临界区保护、战后奖励渐变安全跳帧与已展开胜利页冷却绕过接管；可按需调整 maxExploreBattles
```

#### 目标按钮与界面标注图（Plates 15、16）

![探险主页挂机宝箱与小队设置布阵战斗](./assets/flows/15_explore_hub_deploy.png)

**Plate 15 图注（`mumu2 720×1280` & `mumu1 1440×2560`）**：
- **左图（探险主页）**：**①** 右下挂机宝箱「领取」（`explore_idle_chest`）→ **②** 底部蓝色「探险」（`btn_explore_battle`）→ **③** 左上返回（`btn_top_left_back_arrow`）。
- **右图（小队设置）**：**①** 最多点 1 次「一键上阵」（`btn_explore_quick_deploy`）→ **②** 绿色「战斗」（`btn_explore_fight_start`）；**识** 异常回退用左上返回箭头。

![探险胜利返城与探险战败300秒冷却保护](./assets/flows/16_explore_victory_defeat.png)

**Plate 16 图注（`mumu1 1440×2560` & `mumu2 720×1280`）**：
- **左图（探险胜利）**：**①** 达 `maxBattles`（自循环为 `1`）点「返回城镇」（`btn_explore_return_city`）；**②** 未达上限点「继续探险」（`btn_explore_next_stage`）。
- **右图（探险战败）**：**①** 全局打断最高优先点击居中「返回城镇」（`explore_battle_defeat_banner`，Wave 50 已适配 4 行战败提示）并触发跨切片持久化 300s 战败冷却；**禁（紫红框）** 严禁跟随战败页右侧「升级英雄/前往」引导手势；**识** 提示战败后自动清空英雄模块冷却优先养成。

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · 单次推图上限 `maxBattles=1`]**：在 `whiteout-autoloop` 中，每次进探险打赢 **1 关**就会退回主城并冷却 `180s`（防止长时间霸占循环）。若您希望新号前期一口气推多关直到打不过为止，可通过参数 `maxExploreBattles` 调高（例如 `3~5` 关）。

---

### 模块 18：野外灯塔情报 (`mod_intel.lua`)

- **源文件**：[mod_intel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_intel.lua)
- **执行流程链**：
  `前提：野外已解锁且未处于 600s 野外锁定 → 主城点右下「野外」(hud_world_btn) 切至世界地图（若弹出「野外探索」未解锁弹窗 modal_wilderness_explore_close_x，立即点 X 关闭并锁野外 600s！）→ 在世界地图点右下灯塔「情报」图标 (hud_world_btn_intel) → 进入情报地图 (intel_screen_marker) → [优先级0 · Wave 56.71] 若存在强制教学手势（含向上指 `tutorial_hand_up` 指向金色英雄头像图钉等）先经零消费守卫 `nav.tryTapSubscreenTutorialHand` 解阻塞（上限 `< 4`）并切入 `sAct` 承接对话/详情卡 → [优先级1] 点带绿色对勾✓的已完成图钉领取奖励 (intel_pin_completed_check) → [优先级2] 按顺序派驻未跳过的图钉：绿帐篷营救 → 灰帐篷 → 蓝骷髅 → 绿骷髅 → 灰骷髅 → 绿双剑 → 灰双剑 → 点进详情后依次点「前往查看」(btn_intel_goto_view_blue) → 绿「营救」(btn_intel_rescue_green) / 蓝「探险」(btn_intel_explore_blue) / 橙「攻击」(btn_world_beast_attack_orange) → 进布阵/出征点蓝「出征」(btn_world_march_deploy_blue) 或一键上阵+战斗（`sAct` 亦承接后续手势）→ 最多完成 6 个任务，或遇行军队列满 / 体力不足弹窗即中止 → `sExit` 先检手势解阻塞且 `tapBackArrowOrKey` 封顶 `<= 3` 次（超限发 `intel_exit_blocked_bail` 安全退出杜绝停滞）→ 点右下「城镇」(hud_city_btn) 返回主城`

```yaml
module: lighthouse_intel
source: modules/whiteout/mod_intel.lua
trigger: worldUnlocked 且未处于 wilderness_locked_until_ts 或 march_queue_full_until_ts 锁定 (P18；情报页出现强制手势时 autoloop_hub 直接触发 intel_tutorial_hand 恢复；soloModule="intel" 直入三段式归位单测)
cooldown:
  normal: 150 轮 / 210s
  on_march_queue_full: ">= 480s (策略感知 math.max(480, world_gather.cooldownSec)，不缩短既有 march_queue_full_until_ts，并经 onQueueFull 联动锁定 intel + gather)"
  on_wilderness_locked: 600s 硬锁 (同步跳过 world_gather；含 2 拍 650ms 切野外静默等待与 15s lastWorldSwitchTs 晚到捕锁)
max_tasks_per_visit: 6
pin_priority:
  - -1. 强制教学手势解阻塞 (tutorial_hand_up / dl / dr / down / ul，经 inTopRightCashZone & inBottomRightPaidZone 零消费守卫，单趟 < 4 次)
  - 0. 已完成打勾图钉 (intel_pin_completed_check，领取奖励并重置加速耗尽标记；领完后若 march_queue_full_until_ts 生效则直接退城不派兵)
  - 1. 绿/灰帐篷幸存者营救 (intel_pin_green_tent / grey_tent)
  - 2. 蓝/绿/灰骷髅野兽 (intel_pin_blue_skull / green_skull / grey_skull)
  - 3. 绿/灰双剑探险 (intel_pin_green_swords / grey_swords)
steps:
  - step: 1
    screen: 主城 HUD → 野外地图 (参考 Plate 18 左图 & 右图)
    action: 点 hud_world_btn（静默等待最多 2 拍 650ms 防慢机早退并写 lastWorldSwitchTs）→ 若弹未解锁窗点 X 锁 600s 并以 reason="wilderness_locked" 退出 → 否则点右下灯塔情报 hud_world_btn_intel
  - step: 2
    screen: 情报地图 (intel_screen_marker)
    action: 先解阻塞强制教学手势 (tutorial_hand_up 等，切 sAct 承接对话/卡片) → 领全部 ✓ 图钉 → 若行军队列满锁生效则发射 intel_march_queue_full_skip_dispatch 直接退城 → 否则按优先级点选未跳过图钉（同坐标卡 2 拍自动加入 skipCoords 跳过）
  - step: 3
    screen: 情报详情 / 世界目标 / 出征 / 探险战
    action: 依次点前往查看（`btn_intel_goto_view_blue` `y2=2400` 直覆标准 `y~2156` 与高阶加高蓝骷髅卡 `y~2255`；若被浮窗遮挡则 `modal_intel_card_header_720p` 水平居中 `x=720` 按 `2140→2255→2088` 步进点击杜绝右漂）→ 营救 / 探险 / 攻击 → 出征(或一键上阵+战斗) → 承接 5b 后续强制手势 → 遇行军队列满 (`modal_march_queue_full_header`) 持久化 `>=480s` 冷却、触发 `onQueueFull` 并发射 `intel_march_queue_full_exit` 优雅退城 → 完成后重回情报页继续直到上限 6 个
  - step: 4
    screen: 退回主城
    action: sExit 先检手势解阻塞，tapBackArrowOrKey 重试封顶 <= 3 次（超限发 intel_exit_blocked_bail 优雅退出），否则点右下「城镇」(hud_city_btn) 返回主城
exit_condition: 完成 6 个情报、无剩余图钉（写入跨切片 300s `intel_empty_until_ts` + 联动 `guide` 空跑退避防 `ISS-19123920` 循环）、行军队列满（`reason="march_queue_full"`，`>=480s` 策略化忙态锁不归为空跑）、野外未解锁（`wilderness_locked`）、情报页强制不可退兜底（`intel_exit_blocked`）、或体力不足触发零耗钻中止；Wave 56.76 (`ISS-a9331f6c`) 统一 `>=480s` 满队列退避与主城 P2e 阻断，`solo_intel_scenarios.json` 扩充至 10 场景全绿
zero_spend_guard: 体力不足弹出「获取更多」/资源不足/黄色钻钮时立即关闭并置 staminaLow=true 退出；手势解阻塞严格禁入右上体力 `+` 现金区 (`bx > 1140 && byTop < 220`) 与右下付费栏，绝不用钻买体力
review_notes: "Wave 56.124 (Ops Wave 89 / mumu2:ISS-8f1c30ea) 已落地：双层根治不可胜灯塔情报 Boss 跨切片宏循环——Layer 1 新增无损 localized 锚点 march_uncertain_win_chance_white（冰白『本次出征胜负难料，请谨慎』+ EN textKey 语义覆齐，1/1 TP, 0/1,629 FP），与 march_low_win_chance_red 联合拦截并持久化不可胜坐标至 intel_pin_blacklist (1800->3600->7200s)；Layer 2 新增零语言分支跨切片重复未清图钉熔断器 pinGuard（60s 在途宽限 + intel_march_inflight_wait 65s 短冷却 + 弹窗回滚恢复 + >=2 次未清即情报图零点击拉黑并切换其余可胜钉或提交 intel_only_unwinnable_pins 解锁采集）；叠加 Wave 56.118/56.117/56.116 加固"
```

---

### 模块 19：野外资源采集与野兽搜索 (`mod_city_ops.lua :: registerWorldGatherFlow`)

- **源文件**：[mod_gather.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_gather.lua)（Wave 56.51 / `ISS-8a2498cc` 独立抽离深化，组合复用 `S7_march` [shared_march.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_march.lua) + `S5_queue` [shared_queue.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/shared_queue.lua)；`mod_city_ops.lua` 保留薄重导出兼容）
- **执行流程链**：
  `前提：野外已解锁且未处于 600s 野外锁定 → 主城点右下「野外」(hud_world_btn) → 世界地图点左下放大镜「搜索」→ 选四类资源（煤/木/肉/铁，稀缺优先 + 四元轮换）或「野兽」标签 (world_search_tab_beast，同步感知 Lv.14 自动狩猎入口 btn_world_auto_hunt_entry) → 点「搜索」→ 矿点「采集」或野兽「攻击」→ 经 shared_march.stepMarchDeploy ({ commit = true }) 派兵出征（连发至多 4 队，遇队列满写 180s 冷却退城）→ 支持 soloModule="gather" 三段式归位单测`

```yaml
module: world_gather
source: modules/whiteout/mod_gather.lua
status: stable
trigger: worldUnlocked 且未处于 _G.GM_WILDERNESS_LOCKED_UNTIL_TS 锁定 (P19；soloModule="gather" 直入三段式归位单测)
cooldown:
  normal: 120 轮 / 180s
  on_wilderness_locked: 600s 硬锁 (同步跳过 intel；含 2 拍 650ms 切野外静默等待与 15s lastWorldSwitchTs 晚到捕锁)
max_marches_per_visit: 4 # Wave 56: 单趟留在世界地图连发至多 4 支空闲采集队（按 reserveMarchSlots 自动预留）
params (gmide.conditions.json / _G.GM_MODULE_POLICY):
  targetMineLevel: 6 # Wave 56.72 (Wave 50): 采集 n 级矿（1..8），跨 3 分辨率 OCR 读取白色等级胶囊 `[1150,2715,1290,2785]` (`attach="bottom"`) 自动点 `+`/`-` 校对
  resourcePriority: auto_balanced # auto_balanced | coal | iron | wood | meat
  reserveMarchSlots: 0 # 预留给灯塔/集结的行军队列数
resource_rotation: [煤矿 (coal), 木材 (wood), 生肉 (meat), 铁矿 (iron)] # Wave 56 新增 world_search_tab_meat
scarce_resource_priority: 首队优先采集 tracker.lastShortageResource (SHORTAGE_TAB_MAP: coal/wood/meat/iron)，次优先 `resourcePriority` 参数
beast_prereq_step_down:
  anchor: btn_world_search_level_minus
  max_step_downs: 3 # Wave 56 (Gap #08): 遇前置等级锁自动点击 `-` 降级并重搜
steps:
  - step: 1
    screen: 主城 HUD → 野外地图 (参考 Plate 18 左图)
    action: 点 hud_world_btn 切野外（静默等待最多 2 拍 650ms 防 720p 慢机早退并写 lastWorldSwitchTs；若弹未解锁弹窗锁 600s 并以 wilderness_locked 退出）→ 点左下放大镜 world_btn_search_magnifier
  - step: 2
    screen: 野外搜索抽屉 (参考 Plate 18 中图)
    action: 若首选资源未露出则左滑底部栏 → 优先选稀缺资源或 `resourcePriority` 参数指定矿种 → OCR 校准矿点等级至 `targetMineLevel`（点 `+` (975,2746) / `-` (132,2746) `attach="bottom"`）→ 点蓝色「搜索」(btn_world_search_blue)
  - step: 3
    screen: 资源矿点卡片 → 出征页
    action: 点蓝色「采集」(btn_world_gather_blue) → 点蓝色「出征」(btn_world_gather_deploy_blue / btn_world_march_deploy_blue) → 若 dispatchedInVisit < effectiveMaxMarches 回到 step 1 连发下一队；遇队列满/队列忙保留 queue_full/queue_busy 原因中止
  - step: 4
    screen: 退回主城
    action: 若停留在搜索/矿点遮罩先点 (180,720) 关闭，再点右下「城镇」(hud_city_btn) 回城并保留 wilderness_locked/queue_full/queue_busy 退出原因
exit_condition: 派满采集队、或所有行军队列正忙(queue_full/queue_busy)、或野外未解锁(wilderness_locked)、或遇零耗钻中止
zero_spend_guard: 绝不点击雇佣额外行军队列、绝不花钻买体力/加速；遇「获取更多」/「资源不足」/黄色钻钮或队列满立即关闭退出
review_notes: "" # <-- Wave 56.72 (Wave 50) 已接入 `targetMineLevel`/`resourcePriority`/`reserveMarchSlots` 与跨 3 分辨率 OCR 校对
```

#### 目标按钮与界面标注图（Plate 18）

![野外地图情报与采集入口、野兽搜索前置卡点、野外未解锁300秒锁定](./assets/flows/18_world_intel_gather_lock.png)

**Plate 18 图注（`phone 1440×3200` & `mumu2 720×1280` 三联实机图）**：
- **左图（野外地图）**：**①** 灯塔情报（`hud_world_btn_intel`）· **②** 左下放大镜（`world_btn_search_magnifier`）· **③** 右下返回城镇（`hud_city_btn`）；**识** 左侧显示 `2/2` 队列均在采集中（脚本连发至满队列会干净退出不硬点）。
- **中图（野外搜索抽屉 — Wave 56 修复对照）**：**①** 蓝色「搜索」（`btn_world_search_blue`）；**识** 下方资源栏供采集模块左滑选择 **煤/木/肉/铁** 四类资源（Wave 56 新增 `world_search_tab_meat`）；**橙色虚框（Wave 56 已修）** 针对主线「必须先击败4级的野兽!」前置等级锁，Wave 56 新增等级滑条左侧 **`btn_world_search_level_minus`（`-`）** 自动降级（最多 3 级）再重搜击杀。
- **右图（野外未解锁弹窗）**：低本未建灯塔前切野外会弹「野外探索」提示窗，**①** 点右上 X（`modal_wilderness_explore_close_x`）关闭并写入 **600s 野外硬锁**（Wave 56.22 新增 2 拍切野外静默等待 + 15s `lastWorldSwitchTs` 晚到捕锁），避免慢机漏捕与反复白切。

#### 演进状态（Wave 56 / Wave 56.22）
- **[已落地 · Wave 56]** 野兽搜索前置等级锁已支持点击 `btn_world_search_level_minus` 自动降级（最多 `3` 级）；野外采集已将 `world_search_tab_meat`（生肉）纳入四元轮换，支持稀缺缺口优先与单趟最多 `4` 支行军队列连发。
- **[已加固 · Wave 56.22 (`ISS-3baadf30`)]** `world_gather` / `intel` 点 `hud_world_btn` 后增补最多 2 拍 `650ms` 静默等待 + `tracker.lastWorldSwitchTs` 15s 晚到捕锁（`600s`），全出口保留 `wilderness_locked`/`queue_full`/`queue_busy` 原因，并修复 `common_nav` `exit_building_drawer_idle` 落点至安全雪地 `(520,460,attach="top")` 杜绝 720p 误触 `生存者试炼`。

---

## 模块 21：医务所伤兵免费治疗 (`hospital`) · `Wave 56.40 (ISS-c46e8c68)`

- **源文件**：[mod_hospital.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hospital.lua) (`registerHospitalFlow`) + [common_anchors.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_anchors.lua) (`M.HOSPITAL`，`4` 个无损锚点)
- **入口触发策略（严格保守、零干扰 F25 支柱）**：
  - 仅在以下两种确定性条件下触发，**绝不在健康主城盲滑屏寻找军医所**：
    1. **主城伤兵气泡信号**：主城视角内出现绷带伤兵气泡 `signal_city_hospital_wounded_bubble`（`allowHospital` 开启且未处于冷却/空访锁）→ 调度 `loop_hospital_enter` 点击气泡进入 `ui_panel_hospital_hospitalmainpanel`。
    2. **界面恢复 (`hospital_resume`)**：切片启动时已位于医务所 `hospital_screen_marker` (`main_icon_014`) → 直接切入 `loop_hospital_act` 完成免费治疗并退回主城。
- **状态机与零消费铁律**：
  1. `loop_hospital_enter`：命中 `nav.isHospitalScreen` 直入 `loop_hospital_act`；否则在主城点击 `signal_city_hospital_wounded_bubble`（若气泡消失则记 `hospital_no_wounded` 并退避）。
  2. `loop_hospital_act`：
     - **缺货零钻补货**：若点击 `治疗` 后弹出 `modal_get_more_header`，仅调用 `modCityOps.tryCityUpgradeStep(..., { skipTrain = true })` 执行左侧免费批量补货 `×N`；无箱时记 `hospital_resource_shortage` 并唤醒定向采集 `shortage_wake_gather`。
     - **两步免费开治**：入页时滑块默认为 `0` 且 `治疗` 灰显 → 先点左下蓝色 `快速选择` (`btn_hospital_quick_select_blue`) 填满滑块 → 下拍点右下亮蓝 `治疗 🕒` (`btn_hospital_cure_blue`，严格限定 `x=879..1406`，**P0 严禁触碰底部中央黄色 `BtnCompleteNow`「立即完成」**)。
     - **开治确认与顺手联盟互助**：点击 `治疗` 后实机自动返回主城并出现绿色 `[+]` 进度条与联盟互助握手气泡；确认后记录 `hospital_heal_started` (`summary.hospitalHealsStarted++`)，若主城可见 `btn_building_alliance_help_bubble_city` 则免费点 1 次 `hospital_alliance_help` 加速治疗。
     - **治疗中忙态保护**：若已处于治疗中（检测到进度条或加速钮且无蓝 `治疗`），绝不点加速或黄色 `立即完成`，记录 `hospital_already_healing` 后由 `<` 安全退回主城。
     - **0 伤兵秒退退避**：若 `快速选择` 后仍无蓝 `治疗` 且非治疗中，记录 `hospital_no_wounded` 并触发指数退避 `600 → 1200 → 1800s`，由 `<` 安全退回主城。
  3. `loop_hospital_exit`：优先 `btn_top_left_back_arrow` 返回主城，并输出结构化 `hospital_done({ reason, healed })`。

---

## 附：独立脚本与 `whiteout-autoloop` 参数差异速查（v1.50.41 体系）

| 脚本入口 / 打包版本 | 差异化参数 | 说明 |
| :--- | :--- | :--- |
| [自循环.lua](file:///home/antigravity/xxzzddxzd/hsqsl/自循环.lua) (`whiteout-autoloop v1.50.41`) | `allowBag=false` · `allowSurvivors=true` · `allowHospital=true` · `guide`（720p `btn_world_search_blue` + 升级弹窗秒关 + 空返退避）· `furnace`（Pre-QQ 极寒温度标牌回炉 + `<=2` 滑屏）· `troops`（`y1=2150` 严隔离升级弹窗）· `hero` · `alliance` · `research` · `mail` · `missions` · `intel` · `maxMarches=4` · `standbyGracefulExit` | 24 小时长期无人值守主循环（F1–F25 全周期） |
| [drafts/whiteout-daily/entry.lua](file:///home/antigravity/xxzzddxzd/hsqsl/drafts/whiteout-daily/entry.lua) (`v1.49.36`) | `modHero` 设为 `recruitOnly=true` (`maxKeyRecruits=0`)；`modExplore` 设为 `chestOnly=true` | 轻量日常串行链：只抽免费卡、只领挂机箱，不自动消耗钥匙也不推图 |
| [drafts/whiteout-auto-guide/entry.lua](file:///home/antigravity/xxzzddxzd/hsqsl/drafts/whiteout-auto-guide/entry.lua) (`v2.52.36`) | 无 `returnState`，建完进入 `wait_construction` 持续等待；不主动跑常规日常 | 专注新号前期纯推主线章节 |
| [drafts/whiteout-exploration/entry.lua](file:///home/antigravity/xxzzddxzd/hsqsl/drafts/whiteout-exploration/entry.lua) (`v1.12.36`) / [whiteout-hero](file:///home/antigravity/xxzzddxzd/hsqsl/drafts/whiteout-hero/entry.lua) (`v1.12.36`) | 独立单域入口，共享 `modules/whiteout/*` 与 `gmRuntime v2.6.0` | 定向调试或单模块回归验证 |

---

## Top 14 疑似理解偏差与优化审阅总表（v1.50.41 同步状态）

> Waves 52–56.41 已将 Top 14 中 **12 项核心缺陷全部工程落地并通过实机/单测回归**（标记 `[x]`），并在 **Wave 56.41（Ops Wave 6 Fleet Stabilization Sweep：`ISS-2ff4ea8f` + `ISS-5f5bbe6a` + `ISS-d6d33234` + `ISS-08bae35e`）** 清零双模拟器遗留阻塞项（收紧 `btn_troop_train_blue` `y1=2150` + 隔离 `barracks_resume` 升级弹窗 + 无响应升级弹窗秒关；Pre-QQ `hud_temp_badge_blizzard` 优先回炉 + 滑屏 `<=2` 防停滞；720p `btn_world_search_blue` 搜索 + 野外 1 拍静默等待 + 空返 `guide` 指数退避，全库 `11` 模块 / `346` 锚点），承接 Wave 56.40（Ops Wave 5 P4 Pilot `hospital`）及 Waves 56.37–39；剩余 **未勾选 `[ ]` 项** 仅为**用户策略偏好**与 **3 项严格等待实机无损 PNG 抓帧标定的低风险扩展项**（坚持「无实机无损截图绝不盲猜锚点」红线），您可直接勾选并批注期望策略：

- [x] ✅ **已落地（Wave 55）** **#01 [P0 严重 · 英雄列表]** 中后期出现「特训营」导致底部「英雄招募」右移失配（见 **Plate 13 左图**）→ *已改*：新增右移版 `btn_hero_recruit_entry_right` 兼容双布局 + `hero_recruit_entry_miss_fallback`（2 拍未中直通养成防饿死）+ 加强 `btn_furnace_speedup_bottom_right` 英雄页门控。
- [x] ✅ **已落地（Wave 55）** **#02 [P0 严重 · 学院科技研究]** `mod_research.lua` 16 个静态坐标盲探失配（见 **Plate 17 右图**）→ *已改*：重构为 **`research_node_unmaxed` 3×4 网格视觉扫描器**，跨 `发展`/`经济`/`战斗` 有界滚动（每标签 ≤2 次），自动跳过 `MAX` 与灰锁节点，并闭环零钻批量补货 + 联盟互助 + 免费加速（`phone` F13+ 实机已验证）。
- [x] ✅ **已落地（Wave 54）** **#03 [高 · 资源不足「获取更多」]** 忽略左侧零钻绿色批量按钮 `×54`/`×107`（见 **Plate 08 左图**）→ *已改*：在建设与科技研究统一优先点击 **`btn_get_more_batch_green_large` / `btn_get_more_batch_green`**（单趟 ≤4 次，发出 `shortage_batch_refill`），精准零耗钻补齐缺口且不超仓浪费安全箱。
- [ ] **#04 [高 · 英雄招募钥匙策略 — ⚖️ 技术已落地（Wave 51/55），待用户囤钥匙策略确认]** Wave 51 已重标定 `btn_hero_key_confirm_yellow` 并加 2 拍零钻断路器（`ISS-7d76ab50`），Wave 55 已补齐 **`btn_recruit_gold_key_x1`** 金钥匙单抽与 **`hero_card_recruitable_green`** 碎片免费解锁（见 **Plate 14 右图**）。*待人工拍板*：日常自循环是保持当前「自动消耗白字银/金钥匙（`maxKeyRecruits=3`）」，还是改为**囤积银/金钥匙留给最强王国/冻土之王活动**（仅主线任务允许花 1 把）？**人工批注**：` `
- [x] ✅ **已落地（Wave 56）** **#05 [高 · 常规活动发光宝箱]** 无法领取「最强王国」等发光里程碑积分宝箱（见 **Plate 10 右图**）→ *已改*：新增金色光芒光晕锚点 **`event_milestone_chest_glow`**，单趟最多领取 6 个发光宝箱并刷新 `newSpeedupsHarvested`（未达标宝箱 0 误触、严格 0 消费）。
- [x] ✅ **已落地（Wave 54）** **#06 [高 · 家具抽屉退场点击点]** `(720, 340)` 在 `720×1280` 过贴近顶部 `4/16` 幸存者栏（见 **Plate 06 右图**）→ *已改*：`common_nav.lua`、`mod_guide.lua`、`mod_city_ops.lua`、`mod_autoloop.lua` 全链路下移至安全雪地 **`(640, 520, attach="top")`**。
- [x] ✅ **已落地（Wave 56）** **#07 [中 · 邮件 5 标签切换]** 仅点 1 次「一键已读&领取」不切标签（见 **Plate 10 左图**）→ *已改*：新增 **`mail_tab_inactive_red_dot`** 自动遍历未访问红点标签（按 `x ±85px` 去重，最多切换 4 个标签覆盖 `战争`/`联盟`/`系统`/`报告`），逐标签一键领取并刷新加速状态。
- [x] ✅ **已落地（Wave 56）** **#08 [中 · 野外野兽前置等级锁]** 搜 6 级野兽弹「必须先击败 4 级的野兽」仅重试退出（见 **Plate 18 中图**）→ *已改*：新增 **`btn_world_search_level_minus`（`-`）** 自动降级（最多 3 级）并重搜击杀解锁前置等级。
- [x] ✅ **已落地（Wave 49/52/56.17）** **#09 [中 · 全冷却待机唤醒策略]** Wave 49 引入 `standbyTicks >= 6`（~18–20s）防饿死唤醒；Wave 52（`ISS-f7f64254`）进一步加固 **`_G.GM_CONSTRUCTION_BUSY_UNTIL_TS` 180s 施工忙硬锁** 与 **`lastStandbyWakeKey` 轮换唤醒**（仅 `≥12` 拍 ≈36s 无替代模块时兜底重检）；**Wave 56.17（`ISS-998ad7e7` / `ISS-c53b2d75`）新增 `standbyTicks >= 24` 且 `sliceHits > 0` 全冷却优雅 `SUCC_EXIT` 收尾，根治 120s 心跳超时**。
- [x] ✅ **已落地（Wave 55）** **#10 [中 · 英雄详情 720p 红点与盲跳升星]** 720p `hero_levelup_red_dot` 漏检且 `hero_detail_tab_attr_red` 盲偏移跳升星（见 **Plate 14 左图**）→ *已改*：加固 720p 升级红点 + 新增 Hero EXP 不足断路器（`heroLevelShortage` 防 `升级 → 获取更多` 死循环）+ 专用 **`hero_starup_btn_red_dot`** 严格门控升星（零盲跳）。
- [x] ✅ **已落地（Wave 54）** **#11 [中 · 16:9 剧情「跳过」漏检]** `1440×2560` 右上「跳过 ⏭」偏高超出搜索区（见 **Plate 04 左图**）→ *已改*：`btn_skip` / `btn_skip_snow` 顶部搜索区放宽至 `y1=110` 并新增 16:9 日间 **`btn_skip_day`**，配 `not hasTopBackArrow` 门控。
- [x] ✅ **已落地（Wave 56）** **#12 [中 · 领主指令连放与时机]** 单次仅颁布 1 条即退出且可能在施工中浪费「加速建造」→ *已改*：支持单趟连续颁布最多 **`maxEnacts = 4`** 条就绪免费指令，且由调度器注入 **`isConstructionBusy`** 回调门控，施工忙态自动跳过 `加速建造` 不浪费 Buff。
- [x] ✅ **已落地（Wave 54/56）** **#13 [中 · 跨屏锚点误判收紧]** `常规活动` 误判 `modal_hire_builder_queue`、`btn_chat_close_x` 在邮件/联盟页过宽命中等 → *已改*：全线收紧 `modal_hire_builder_queue`（排除常规活动/返回箭头）、`btn_chat_close_x`（排除邮件/联盟互助/联盟宝箱）、`btn_welcome_survivors_blue`（排除英雄/子界面）、`modal_return_welcome_x`（排除主城/野外 HUD，配 `modal_survey_close_x` 优先关闭问卷）。
- [ ] **#14 [低 · 扩展功能与待实机抓帧标定项 — 📸 子项 ① 与野外采集已分别于 Wave 56.107 Addendum / Wave 56 落地，其余 2 项待无损抓帧 / 人工确认]**
  - [x] ✅ **已落地（Wave 56）** **野外采集扩展**：已纳入 `world_search_tab_meat`（生肉）四元轮换 + 稀缺缺口优先 + 单趟最多 `4` 支行军队列连发。
  - [x] ✅ **已落地（Wave 56.107 Addendum）** **VIP 每日免费宝箱**：已从实机无损帧标定 `btn_vip_daily_free_chest_green`（`attach="bottom_right"`, `y2=815` 距 `US$9.99` `>=190px/@720p`, 0 FP），配合安全左下 `(120,3060,bottom)` 退奖幅、规范 `daily_vip_done`、`vip_daily_claimed_cooldown` `14400s` 与 `EMPTY_BACKOFF_SCHEDULE.vip={3600,7200,14400}` 完成零消费闭环。
  - [ ] **待实机无损 PNG 抓帧 ② · 每日任务顶部活跃度宝箱（40/80/120/160/200）**：需采集可领取发光状态无损帧以标定锚点，避免盲点坐标。**人工批注**：` `
  - [ ] **待实机无损 PNG 抓帧 ③ · 英雄内页招募入口 & 可选策略**：英雄内页招募按钮待无损抓帧核验；「竞技场」主动每日模块已于 **Wave 56.42 (`ISS-e08d9c03` / `mod_arena.lua`)** 落地（快捷队列 Tab 3 日常红点自门控 + 单趟 `<=2` 场 + `0/5`/未解锁锁 `>=6h`）；另请确认「建造/通用加速道具」是否保留只给大熔炉。**人工批注**：` `

