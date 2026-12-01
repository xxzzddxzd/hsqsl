# `hsqsl` (`whiteout-autoloop`) 全模块执行流程与可视化人工审阅规范

> **对应代码基线**：`whiteout-autoloop v1.47.0`（Wave 49，共 `10` 个核心 Lua 模块、`283` 个视觉锚点、`20` 个主调度入口 / `19` 个业务子流；文中已明确标出相对 `v1.46.3` 的 Wave 49 增量改动）
> **适配游戏与基准分辨率**：《无尽冬日 / Whiteout Survival》（`com.gof.global`），锚点基准 `1440×3200`，运行时通过 `attach` 分区自适应 `1440×2560`（16:9）与 `720×1280`（720p）。
> **零消费铁律**：全模块严禁点击任何消耗真实货币或钻石的按钮（首充礼包、储值中心、黄色「立即完成」、黄色「购买并使用」、一键补齐含钻、队列2雇佣、联盟科技左侧钻石捐献、红字 `0` 钥匙抽卡等）。

---

## 人工审阅说明

本文档旨在让您**不看 Lua 代码**就能逐模块核对脚本对游戏界面与机制的理解是否正确。所有附图均取自真实设备无损截图（`phone 1440×3200`、`mumu1 1440×2560`、`mumu2 720×1280`），并按实际代码命中的锚点像素框与 `tapOffset` 精确标注。

### 图例颜色规范
- **红框 + 黄色圆点 + 编号徽章（①②③）**：脚本实际点击目标区域与精确落点坐标。
- **青框（识）**：界面识别锚点或前置状态检测区域（只判断不点击，或仅作辅助参考）。
- **橙色虚线框（? / !）**：当前代码已发现的**疑似理解偏差 / 漏检 / 待人工确认点**。
- **紫红色虚线框（禁）**：**零消费 / 误触禁区**（脚本代码已主动屏蔽或需重点防误触区域）。

### 如何直接批注修正
您可以采用以下任意一种方式直接编辑本文件（[docs/module-flows.md](file:///home/antigravity/xxzzddxzd/hsqsl/docs/module-flows.md)），完成后把文档交回系统即可自动同步修改 Lua 脚本与锚点：
1. **在各模块 YAML 代码块末尾的 `review_notes` 字段直接填写意见**（推荐，便于程序化解析）：
   ```yaml
   review_notes: "[修正] 资源不足弹窗优先点左侧绿色批量按钮(×54/×107)，无需限制只点6次单箱"
   ```
2. **在流程链或步骤旁直接插入行内标注**：例如 `[修正: 每日邮件需要依次切换战争/联盟/系统三个标签]` 或 `[删除此步]`。
3. **在文末《Top 14 疑似理解偏差审阅总表》中勾选复选框 `[x]` 并写明期望策略**。

---

## 全局模块总览表（Master Module Overview）

> 入口脚本：[自循环.lua](file:///home/antigravity/xxzzddxzd/hsqsl/自循环.lua)（`maxRounds=180`、`onMaxRounds="succeed"`、`maxIdleRounds=18`、`tickDelayMs=350`、`actionDelayMs=650`）
> 主调度器：[mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua)

| 优先级 | 调度模块 / 业务单元 | 所属源文件 | 冷却（轮次 / 持久化秒） | 主城入口触发条件 | 核心状态机 | 当前状态 | 关键疑似偏差 / 待确认点 |
| :-: | :--- | :--- | :--- | :--- | :--- | :-: | :--- |
| **全局** | 全局打断 & 零消费逃逸 | [common_nav.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_nav.lua) | 每帧前置（无冷却） | 任意画面前置拦截 | `registerGlobalInterrupts` + `tryBackOrClose` | 稳定 | `1440×2560` 剧情 `跳过` 坐标偏高漏检；`常规活动`偶发误判 `雇佣队列` |
| **P0** | 强制教学手势抢占 (`tutorial_hand`) | [mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua) | 同 `guide` / `furnace` | 出现 `tutorial_hand_dl/dr/down` 且非探险战败锁 | 抢占切入 `follow_guide` / `furnace_climb` | 已修(W49) | Wave 49 已防医务室 55% 进度条手势死循环，待确认是否还有其他装饰性手势 |
| **1** | 幸存者到达 / 紧急引导 (`guide_urgent`) | [mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua) | `2` 轮 / `0s` | `modal_survivor_arrival_goto` 或强制手势 | `follow_guide` → `chapter_tasks` / `wait_construction` | 稳定 | 无重大阻塞 |
| **2** | 背包资源补货 (`bag_resource_refill`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `25` 轮 / `210s`（同步设 `bag` `10` 轮/`180s`） | 建设/研究/训练触发 `tracker.needResourceRefill` | `bag_enter` → `bag_act` (`refillMode`) → `bag_exit` | 需优化 | 「获取更多」未点绿色批量按钮（`×54`/`×107`），被迫高频退出切背包 |
| **3** | 领主指令 (`chief_orders`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `360` 轮 / `240s` | 主城出现 `hud_btn_chief_orders_red` | `enter` → `shelf` → `detail` → `exit` | 需确认 | 单次仅颁布 1 条即退出；`加速建造`对已开建项目无效；偶发红点漏检 |
| **4** | 大熔炉优先建设链 (`furnace_climb`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `25` 轮 / `210s`（忙态 `30~75` 轮/`240s`） | 快捷队列可用或镜头居中建筑或无引导 | `open` → `act` → `exit`（上限 `65` 步） | 稳定 | 依赖两次固定方向滑动找大熔炉；`建筑加速`仅点单次「使用」未批量 |
| **5** | 学院科技研究 (`research`) | [mod_research.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_research.lua) | `60` 轮 / `210s`（无可研 `90` 轮/`240s`） | 左侧快捷队列可见（`hasQuickQueueTab`） | `enter` → `tree` → `exit` | **严重偏差** | **16 个静态坐标盲探落空或点中 `MAX` 节点，漏掉可研科技！** |
| **6** | 快捷队列部队训练 (`quick_troops`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `45` 轮 / `180s` | 左侧快捷队列可见（`hasQuickQueueTab`） | `queue` → `train` → `exit`（最多 3 兵营） | 稳定 | 未建兵营遇队列满时仅回退一次射手营；不会主动点「晋升」 |
| **7** | 主线章节任务优先 (`guide_chapter_priority`) | [mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua) | `12` 轮 / `0s`（让出时 `35~55` 轮/`90~180s`） | 出现 `quest_scroll_icon` 或前期 `quest_tracker_banner` | `follow_guide` / `chapter_tasks` / `wait_construction` | 已修(W49) | Wave 49 已修 720p 医务室建造 & 银钥匙招募；退抽屉 `(720,340)` 逼近幸存者栏 |
| **8** | 每日任务与成长任务 (`missions`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `180s` | `signal_hud_missions_badge` / `_v2` | `enter` → `claim` → `exit` | 稳定 | 未点击每日活跃度顶部进度宝箱（仅点列表绿色 `领取`） |
| **9** | 联盟红包 (`red_packet`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `120s` | 主城出现 `signal_hud_red_packet` | `enter` → `claim` → `exit` | 稳定 | 单次进聊天仅开 1 个红包卡片 |
| **10** | 邮件一键领取 (`mail`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `120` 轮 / `180s` | `signal_hud_mail_badge` / `_v2` / `_v3` | `enter` → `claim` → `exit` | 待确认 | **5 个邮件标签存在多红点，代码只点 1 次「一键已读&领取」未切标签** |
| **11** | VIP 每日点数 (`vip`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `240s` | `signal_hud_vip_red` | `enter` → `claim` → `exit` | 稳定 | 仅领每日 VIP 点数，不领左侧每日免费 VIP 宝箱（待确认是否需要） |
| **12** | 7日签到 & 登录好礼 (`checkin`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `90` 轮 / `240s` | `signal_hud_7day_red` / `signal_hud_7day_calendar_red` | `enter` → `claim` → `exit` | 稳定 | 兼容 7 日签到横幅与 `登录好礼` 页，单次仅领 1 项 |
| **13** | 丰收与欢宴季节活动 (`harvest_feast`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `120` 轮 / `240s` | `signal_hud_harvest_feast_red` | `enter` → `claim`（菜单/战令/许愿屋/委托）→ `exit` | 稳定 | 仅覆盖当前季节主题，换季后需更新锚点 |
| **14** | 联盟四连流水线 (`alliance`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `120` 轮 / `180s` | `hud_btn_alliance` 可见（**无红点门控**） | `宝箱` → `科技(≤25次)` → `互助` → `商店(今日+本周)` | 稳定 | 即使联盟无红点，每 180s 仍会进联盟巡检一次（保证互助与商店购买） |
| **15** | 英雄大厅：招募+养成 (`hero`) | [mod_hero.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hero.lua) | `120` 轮 / `180s`（招募子冷却 `15~30` 轮/`120s`） | `signal_hud_hero_red` 或 `postDefeatHeroCheck` | `enter` → `list` → `recruit` → `detail`(升级/升星/技能) → `exit` | **严重偏差** | **中后期出现「特训营」导致「英雄招募」按钮右移完全失配；金钥匙缺单抽 `x1`；720p 升级红点漏检** |
| **16** | 常规活动巡检 (`events`) | [mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua) | `120` 轮 / `180s` | `signal_hud_events_regular_red` | `enter` → `claim`（红点标签 + 左滑1次）→ `exit` | 需优化 | **无法领取发光的里程碑积分宝箱（无绿色「领取」字样），红点常亮** |
| **17** | 背包常规清理 (`bag`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `90` 轮 / `180s` | `signal_hud_bag_red` | `enter` → `act`（切「其他」红点使用宝箱）→ `exit` | 稳定 | `refillMode=false` 时不主动开资源箱，仅清理「其他」标签可开启礼包 |
| **18** | 野外灯塔情报 (`intel`) | [mod_intel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_intel.lua) | `150` 轮 / `210s`（未解锁锁 `300s`） | 野外已解锁且未处于野外锁定期 | `enter` → `map`（领 `✓` / 派驻图钉）→ `act` → `exit` | 稳定 | 最多处理 `6` 个情报；仅在遇未解锁弹窗时锁 `300s` |
| **19** | 野外资源采集 (`world_gather`) | [mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua) | `120` 轮 / `180s`（未解锁锁 `300s`） | 野外已解锁且未处于野外锁定期 | `enter` → `search`（轮换煤/铁/木）→ `act` → `exit` | 待确认 | 主线杀野兽任务若目标等级未解锁（如 6 级需先打 4 级），不会自动点 `-` 降级 |
| **20** | 探险挂机与推图 (`explore` / `explore_red`) | [mod_exploration.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_exploration.lua) | `90` 轮 / `180s`（战败硬锁 `200` 轮/`300s`） | `signal_hud_explore_red` 或 `hud_btn_explore` | `enter` → `hub`（宝箱→探险）→ `deploy` → `combat` → `exit` | 稳定 | 自循环每次最多打 `1` 关；战败立即清英雄冷却促其先养成再战 |
| **保底** | 战败后熔炉追赶 / 全冷却待机唤醒 | [mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua) | 待机 `6` 拍（~18–20s）后唤醒最短冷却模块 | 所有常规模块处于冷却或无触发信号 | `autoloop_hub` Phase 3 (`standbyTicks >= 6`) | 已修(W49) | Wave 49 修复了 `v1.46.3` 长达 `85s` 无操作待机问题，请确认唤醒间隔是否合适 |

### 主城 HUD 全模块入口总览图（Plate 01）

![主城 HUD 13 大模块入口与零消费禁区](./assets/flows/01_city_hud_entries.png)

**Plate 01 编号图注（`phone 1440×3200` 实机截图）**：
- **① 左侧快捷队列标签**（`hud_quick_queue_tab_red`）：大熔炉升级、学院研究、三兵营训练的确定性跳转入口。
- **② 顶部 VIP 入口**（`hud_btn_vip` / `signal_hud_vip_red`）：触发 VIP 每日点数领取。
- **③ 右上 常规活动**（`signal_hud_events_regular_red`）：触发常规活动红点巡检。
- **④ 右上 登录好礼/7日签到**（`signal_hud_7day_calendar_red`）：触发签到/登录好礼领取。
- **⑤ 右上 丰收与欢宴**（`signal_hud_harvest_feast_red`）：触发季节活动流水线。
- **⑥ 右下 领主指令**（`hud_btn_chief_orders_red`）：触发「加速建造/立即生产/节日/高效工作」。
- **⑦ 右下 邮件**（`hud_btn_mail` / `signal_hud_mail_badge_v3`）：触发邮件一键领取。
- **⑧ 左下 主线章节卷轴**（`quest_scroll_icon`）：触发章节任务与主线引导；上方另有底部任务入口 `hud_btn_missions`。
- **⑨ 底部 探险**（`hud_btn_explore` / `signal_hud_explore_red`）：进入探险挂机宝箱与推图。
- **⑩ 底部 英雄**（`hud_btn_hero` / `signal_hud_hero_red`）：进入英雄列表、招募、升级/升星/技能。
- **⑪ 底部 背包**（`hud_btn_bag` / `signal_hud_bag_red`）：资源箱补货或「其他」标签红点清理。
- **⑫ 底部 联盟**（`hud_btn_alliance`）：进入联盟宝箱、科技、互助、商店四连流水线。
- **⑬ 底部 野外**（`hud_world_btn`）：切换世界地图执行灯塔情报与资源采集。
- **禁（紫红框）**：顶部「每日特惠/商城」、右侧「超值活动」、底部「商店」——脚本零消费保护，绝不点击。

---

## 架构层 A：主调度器 (`mod_autoloop.lua`)

- **源文件**：[mod_autoloop.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_autoloop.lua)
- **执行流程链**：
  `每轮进入 autoloop_hub → [Phase 0] 检测强制教学手势(非探险战败锁)优先抢占 → [Phase 1] 若不在主城 HUD，按 17 个子界面特征就地续跑(或 tryBackOrClose / 顶部空白 / Android 返回回城) → [Phase 2] 在干净主城 HUD 按 22 级严格优先级派发首个就绪模块并设双层冷却(轮次+持久化秒) → [Phase 3] 全部冷却时进入 2.5s 待机心跳，连续 6 拍(约 18–20s)触发 Wave 49 防饿死唤醒(跳过野外锁与探险战败锁，唤醒剩余冷却最短的合法模块)`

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
    wilderness_lock: 300s (_G.GM_WILDERNESS_LOCKED_UNTIL_TS，遇到未解锁弹窗即锁定 intel & world_gather)
    explore_defeat_lock: 300s & 200轮 (_G.GM_EXPLORE_DEFEAT_UNTIL_TS，同时清空 hero 冷却并置 postDefeatHeroCheck=true)
phases:
  - phase: 0
    name: 强制教学手势抢占
    condition: 非探险战败锁 且 检测到 tutorial_hand_dl/dr/down
    action: 允许引导→follow_guide；否则→furnace_climb；子界面未命中→nav.tryTapSubscreenTutorialHand
  - phase: 1
    name: 17 类子界面就地恢复 (Sub-Screen Resume)
    order:
      - chief_orders_resume (领主指令书架/详情)
      - furnace_resume (大熔炉/建设/加速弹窗，屏蔽 VIP/背包/英雄/家具抽屉)
      - hero_resume (英雄列表/招募/详情/升星，屏蔽聊天/家具抽屉/冷却中的招募页)
      - gather_resume (野外采集卡片/搜索)
      - guide_resume (章节弹窗/幸存者到达/建筑抽屉，屏蔽小队/探险/英雄/背包/升级页)
      - barracks_resume (兵营训练页/环形训练菜单)
      - research_resume (科技研究页)
      - alliance_resume (联盟中心/宝箱/科技/互助/商店/加入联盟)
      - events_resume (常规活动页)
      - harvest_feast_resume (丰收与欢宴页)
      - red_packet_resume (聊天红包卡片/开启弹窗)
      - intel_resume (灯塔情报地图)
      - explore_resume / guide_explore_resume (探险主页/小队/战斗/胜利)
      - mail_resume / vip_resume / checkin_resume / missions_resume / bag_resume
    fallback: 若仍不在主城 HUD → tryBackOrClose → 首日序章检测 → 点(85,210) → 点(1260,720) → Android Back
  - phase: 2
    name: 主城 22 级优先派发
    priority_chain: >
      1.guide_urgent → 2.bag_resource_refill → 3.chief_orders_rush_build → 4.furnace_climb →
      5.research → 6.quick_troops → 7.guide_chapter_priority → 8.missions → 9.red_packet →
      10.mail → 11.vip → 12.checkin → 13.harvest_feast → 14.alliance → 15.hero →
      16.events → 17.bag → 18.intel → 19.world_gather → 20.guide_progress →
      21.explore_red/explore → 22.furnace_post_defeat_growth
  - phase: 3
    name: 待机与 Wave 49 防饿死唤醒
    action: 每拍休眠 2500ms；standbyTicks >= 6 时选择剩余冷却最短且未硬锁的就绪模块清冷却并唤醒
zero_spend_guard: 所有子模块退出统一回 hub，付费页面先由全局打断拦截
review_notes: "" # <-- 可批注：例如调整模块优先级、冷却秒数、待机唤醒阈值(当前6拍≈18-20s)
```

### 疑似理解偏差 / 待人工确认点
- **[待确认 · 全冷却待机节奏]**：`v1.46.3` 在所有模块进入 180–240s 冷却后会连续空转待机达 `85s` 以上；Wave 49 已加入 `standbyTicks >= 6`（约 18–20 秒）自动唤醒最短冷却模块。请确认：您更希望**每 ~20 秒就主动巡检一轮**，还是**完全无事时允许长待机以降低点击频率**？
- **[待确认 · 联盟模块无红点也会周期进入]**：优先级 14 的 `alliance` 仅检查 `hud_btn_alliance` 是否存在（不要求红点），每 180s 会进一次联盟中心跑完「宝箱→科技→互助→商店」。好处是能持续刷联盟互助币与商店折扣加速，缺点是无事时也会多一次进出。

---

## 架构层 B：全局打断、安全退出与锚点库 (`common_nav.lua` & `common_anchors.lua`)

- **源文件**：[common_nav.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_nav.lua) · [common_anchors.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/common_anchors.lua)
- **283 个视觉锚点分布**：`POPUPS (34)` · `NAV (16)` · `GUIDE (23)` · `DAILY (64)` · `EXPLORATION (10)` · `HERO (20)` · `AUTOLOOP (10)` · `CITY_OPS (88)` · `RESEARCH (4)` · `INTEL (14)`。
- **全局打断执行链（每帧在任何状态执行前先检查）**：
  `1. 客服 WebView 逃逸 (webview_customer_support_top) → 2. 无网络重连仅点右侧「重新连接」(modal_network_reconnect_right，绝不点左侧联系客服) → 3. [P0零消费] 首充弹窗点右上X (modal_first_topup_close_x/banner) → 4. [P0零消费] 储值中心返回 (modal_cash_shop_header) → 5. 剧情跳过(btn_skip/btn_skip_snow) / 对话推进(dialogue_next_arrow，连点上限2) → 6. [零消费] 雇佣队列2 / 行军队列已满关闭并置标记 → 7. 探险战败直接点居中「返回城镇」(explore_battle_defeat_banner) → 8. 通用确认/欢迎幸存者/黄色耗钻弹窗关X → 9. 章节奖励/点击空白退出/英雄继续/招募收获/评分弹窗 → 10. 联盟招募浮条/VIP连登/回归/5类促销弹窗/暴风雪弹窗关X → 11. 情报胜利返城 & 竞技场结算继续`

```yaml
module: global_interrupts_and_nav
source: modules/whiteout/common_nav.lua
trigger: 运行时每一帧在所有状态机之前自动运行 (rt.interrupt)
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
    screen: P0 零消费 — 储值中心 (modal_cash_shop_header)
    action: 点左上返回箭头 (btn_top_left_back_arrow) 或 Android Back
  - level: 5
    screen: 剧情过场与对话
    action: 优先点「跳过」(btn_skip / btn_skip_snow)，其次点对话三角 (dialogue_next_arrow，防连点上限 2)
  - level: 6
    screen: 零消费队列拦截 (modal_hire_builder_queue / modal_march_queue_full_header)
    action: 关闭弹窗并分别置位 tracker.builderQueueFull / tracker.marchQueueFull
  - level: 7
    screen: 探险战败横幅 (explore_battle_defeat_banner)
    action: 点底部居中「返回城镇」并置 tracker.exploreDefeated=true，绝不跟随战败页引导手势
  - level: 8-11
    screen: 确认弹窗 / 奖励横幅 / 评分 / 5类礼包促销 / 暴风雪 / 情报胜利 / 竞技场结算
    action: 仅关闭或领取免费奖励，遇黄色耗钻弹窗 (btn_diamond_instant_yellow) 立即点 X
safe_exit_cascade: >
  tryBackOrClose 共 22 级回退：未解锁野外弹窗(记300s锁) → 聊天专有右上X → 幸存者总览X →
  资源不足/获取更多X → 加速/建筑升级X → 中/上/章节弹窗X → 通用左上返回箭头 →
  子界面内强制教学手势解堵(屏蔽右下付费栏 x>1050,y>1800 与右上充值栏 x>1140,y<220) →
  收起快捷队列 → 建筑抽屉顶部空白(720,340) → 世界地图搜索遮罩关闭 → 返回城镇(hud_city_btn)
zero_spend_guard: P0 最高优先级拦截首充与储值中心；强制手势解堵屏蔽付费坐标带
review_notes: "" # <-- 可批注：例如补充其他会弹出的付费礼包/干扰弹窗
```

### 目标按钮与界面标注图（Plates 02、03、04）

![P0 零消费逃逸：首充与储值中心](./assets/flows/02_interrupt_zero_spend_p0.png)

**Plate 02 图注（零消费 P0 逃逸，`mumu1 1440×2560` & `phone 1440×3200`）**：
- **左图（首次充值赠送）**：识别顶部横幅 `modal_first_topup_banner` → **①** 点右上红叉 `modal_first_topup_close_x`；底部绿色充值按钮（`US$0.99`）划为紫红禁区。
- **右图（储值中心）**：识别顶部标题 `modal_cash_shop_header` → **①** 点左上返回箭头 `btn_top_left_back_arrow`；下方全部付费礼包（`US$0.99` ~ `US$99.99`）划为紫红禁区。

![全局自愈：无网络重连与子界面强制手势解堵](./assets/flows/03_interrupt_reconnect_hand.png)

**Plate 03 图注（全局自愈，`mumu2 720×1280` & `mumu1 1440×2560`）**：
- **左图（无网络弹窗）**：**①** 仅点击右侧蓝钮「重新连接」（`modal_network_reconnect_right`）；左侧「联系客服」为禁区，防止跳入 WebView。
- **右图（民意信箱强制手势）**：当新手教程强行锁定在子界面（如民意信箱）且返回箭头被遮罩禁用时，调用 `tryTapSubscreenTutorialHand` 点 **①** `tutorial_hand_dl` 解堵，完成后再点 **②** 左上返回。

![剧情对话跳过与聊天窗口专用关闭](./assets/flows/04_interrupt_dialogue_chat.png)

**Plate 04 图注（剧情对话与聊天退出，`mumu1 1440×2560` & `mumu2 720×1280`）**：
- **左图（剧情过场 `1440×2560`）**：**①** `dialogue_next_arrow` 逐句推进；橙色虚框标出 **16:9 屏幕右上角「跳过 ⏭」位置偏高漏检**。
- **右图（聊天窗口）**：识别底部「联盟/世界」标签 `chat_screen_marker` → **①** 点右上专用关闭叉 `btn_chat_close_x`（防止误触消息流或发送按钮）。

### 疑似理解偏差 / 待人工确认点
- **[中 · 16:9 剧情「跳过」漏检]**：Plate 04 左图实测 `1440×2560` 的右上「跳过 ⏭」位于 `y≈130..245`，高于当前锚点 `btn_skip`/`btn_skip_snow` 的查找区（`y=259..401`），导致 16:9 屏幕只能靠 `dialogue_next_arrow` 一句句慢慢点完。
- **[中 · 偶发跨屏误触]**：`phone` 实机日志曾出现 `modal_hire_builder_queue` 在「常规活动」界面误判（已可加非活动页门控）；另 `btn_chat_close_x` 在邮件/联盟宝箱/联盟互助页也会命中右上角关闭钮（在退出瀑布中无害，但语义较宽）。

---

## 业务模块详解（全 19 个子模块）

---

### 模块 01：主线 / 章节引导与建筑家具升级 (`mod_guide.lua`)

- **源文件**：[mod_guide.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_guide.lua)
- **执行流程链**：
  `主城点击左下卷轴 (quest_scroll_icon) / 任务横幅 (quest_tracker_banner) → 若打开章节弹窗 (chapter_tasks)：优先连点绿色「领取」(btn_claim_green) → 其次点蓝色「前往」(btn_goto_blue) → 完成后点「一键领取」(btn_claim_all_green) → 否则点 X 关闭 (chapter_dialog_close) → 返回 follow_guide 按优先级处理：建造中切 wait_construction → [Wave49] 家具抽屉内优先点建造/升级 CTA (btn_furniture_upgrade/build/build_720p/action/next) → 跟随强制教学手势 (tutorial_hand_dl/dr/down) → 幸存者到达前往 → 英雄招募免费或银/金钥匙 (modHero.tryFreeOrKeyRecruit) → 建筑底栏建造/升级 → 委托 modCityOps.tryCityUpgradeStep → 建筑内幸存者分配(+号) → 退出抽屉回城`

```yaml
module: guide_progression
source: modules/whiteout/mod_guide.lua
trigger:
  - 紧急触发 (P1): modal_survivor_arrival_goto 或 tutorial_hand_dl/dr/down
  - 优先触发 (P7): quest_scroll_icon 可见，或前期无快捷队列时 quest_tracker_banner 可见
  - 兜底触发 (P20): 其他高优任务均冷却且 guide 就绪
cooldown:
  normal: 12 轮 / 0s
  on_yield_with_quick_queue: 55 轮 / 180s (预算 18 轮耗尽让位给熔炉/日常)
  on_recruit_no_free_key: guide 45 轮/120s + hero_recruit 30 轮/120s
  on_furniture_drawer_blocked: 35 轮 / 90s
  on_explore_defeat: max(guideCD, 90 轮) / 300s
states:
  - state: follow_guide
    priority_steps:
      - step: 1
        screen: 建造中 / 队列满
        action: 检测到 builderQueueFull 或 btn_instant_finish_diamond_bottom / icon_upgrade_cancel_red → 转 wait_construction 或让回 hub
      - step: 2
        screen: 建筑家具抽屉 (building_tab_furniture_active)
        action: "[Wave 49] 抢在 tutorial_hand_dr 之前先点 btn_furniture_upgrade_blue / btn_furniture_build_blue / btn_furniture_build_blue_720p / btn_furniture_action_blue / btn_furniture_next_blue"
      - step: 3
        screen: 强制教学手势
        action: 按顺序点击 tutorial_hand_dl → tutorial_hand_dr (家具抽屉内若点1次无变化则退出让出) → tutorial_hand_down
      - step: 4
        screen: 章节弹窗 / 探险战斗 / 幸存者到达 / 英雄招募
        action: 分别转 chapter_tasks、exploration_battle、点击 modal_survivor_arrival_goto、调用 modHero.tryFreeOrKeyRecruit(cap=2)（无免费/钥匙则退回并设冷却）
      - step: 5
        screen: 空地建造 / 建筑详情 / 熔炉前置链
        action: 点 btn_build_bottom / btn_build_bottom_v2 / btn_upgrade_bottom / btn_building_header_upgrade (限2次) → 调用 modCityOps.tryCityUpgradeStep
      - step: 6
        screen: 幸存者标签页 (building_tab_furniture_inactive)
        action: 有空位点绿色+号 (btn_survivor_assign_plus_green)；已满(btn_survivor_assigned_minus)点顶部空白 (720, 340) 退抽屉
      - step: 7
        screen: 主城 HUD
        action: 点 quest_scroll_icon（连点2次仍在主城则点居中建筑 (720, 1450)）或 quest_tracker_banner
  - state: chapter_tasks
    steps:
      - "1. 优先连点 btn_claim_green (绿色领取)"
      - "2. 其次点 btn_goto_blue (蓝色前往) → 回到 follow_guide"
      - "3. 点 btn_claim_all_green (章节奖励一键领取)"
      - "4. 无可点则点 chapter_dialog_close 关闭"
  - state: wait_construction
    steps:
      - "先尝试点1次免费「建造加速」(btn_furnace_speedup_bottom_right / left_half) 使用免费加速道具"
      - "若加速用尽或已进入倒计时：autoloop 模式下立即关闭并让出 (yield) 给其他模块，绝不干等或花钻"
exit_condition: 达成预算轮数(18轮)、建造忙、无免费钥匙、探险战败或抽屉无响应时平滑让回 autoloop_hub
zero_spend_guard: 遇 btn_instant_finish_diamond_bottom / 雇佣队列2 绝不点击；招募只认绿色免费与白字钥匙
review_notes: "" # <-- 可批注：例如确认家具升级优先级、是否希望主线引导让位给大熔炉等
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
- **左图（民居 Lv.1 家具页）**：**①** 点击右下蓝色「升级」（`btn_furniture_upgrade_blue`）；**②** 已满/完成时点击顶部安全区 `(720, 340)` 收起抽屉。
- **右图（医务室 Lv.4 家具页 — Wave 49 修复复盘）**：
  - **①** Wave 49 新增 `btn_furniture_build_blue_720p` 且在 `inFurnitureDrawer` 时优先于手势执行，成功点中「建造」。
  - **禁/冲突区**：`tutorial_hand_dr` 实际指向左上方不可点击的 `55%` 完成度进度条（`v1.46.3` 曾因此死循环，Wave 49 已通过 `drawerHandTapped` 限制最多试 1 次即退出）。
  - **橙色虚框（待确认）**：退抽屉点顶部的坐标 `(720, 340)` 在 720p/16:9 上极度贴近顶部 `4/16` 幸存者状态栏，容易误开「幸存者总览」弹窗。

#### 疑似理解偏差 / 待人工确认点
- **[高 · 退建筑抽屉点击点位置风险]**：`mod_guide.lua` 与 `common_nav.lua` 退出建筑抽屉时点击 `(720, 340, attach="top")`，在 `720×1280` 等 16:9 屏幕非常接近顶部 `4/16` 幸存者信息栏（见 Plate 06 右图橙框），建议人工确认是否应改为更低处的雪地空白（如 `y≈520`）或统一按 Android 返回键。
- **[已修待验 · Wave 49 两项修复]**：(1) 医务室 Lv.4 720p 蓝色「建造」按钮已补充专用锚点并排在手势之前；(2) `follow_guide` 跳进「英雄招募」现已调用 `modHero.tryFreeOrKeyRecruit`，会消耗拥有的银钥匙 `x1`（见模块 16）。

---

### 模块 02：大熔炉优先建设链 (`mod_city_ops.lua :: registerFurnaceClimbFlow`)

- **源文件**：[mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L847-L1604)
- **执行流程链**：
  `主城打开左侧快捷队列 (openQuickQueue) → 切「城镇」标签 (quick_queue_tab_city_inactive) → 若队列1空闲 (quick_queue_builder1_idle_go)：先收起抽屉尝试定位大熔炉（朝东南滑找炉→点 (720,1500)→朝西南修正→点 (720,1520)），若未直接开炉则回退点快捷队列「队列1空闲」跳至系统推荐建筑 → 若队列1忙但仍有加速道具：跳至在建建筑点免费联盟互助气泡 (btn_building_alliance_help_bubble_city) → 开免费「建造加速」(btn_furnace_speedup_bottom_right) 连续点蓝色「使用」(btn_speedup_use_blue，最多 80 次) → 无加速关 X 记 speedupsExhausted 并让出 → 若空闲进入升级页：有前置未满足则点「前往」(btn_prereq_goto_blue) 追升级前置建筑，满足则点右下蓝色「升级」(btn_upgrade_bottom_right_blue / btn_modal_upgrade_blue) → 资源不足转「获取更多」或标记背包补货 → 退回主城`

```yaml
module: furnace_climb
source: modules/whiteout/mod_city_ops.lua (registerFurnaceClimbFlow)
trigger: 主城可见快捷队列 / 镜头已居中熔炉或建筑 / 非新手引导期 (P4；战败后成长保底 P22)
cooldown:
  normal: 25 轮 / 210s
  on_busy: 30 轮 (有新加速收获) 或 75 轮 / 240s (加速耗尽等待倒计时)
  on_done: 25 轮 / 180s
budget_steps: 65
steps:
  - step: 1
    screen: 主城 HUD / 左侧快捷队列
    action: 打开快捷队列 → 切「城镇」→ 判「队列1」空闲或施工中（严禁点「队列2 购买队列」）
    anchor: hud_quick_queue_tab_red / quick_queue_tab_city_inactive / quick_queue_builder1_idle_go / quick_queue_builder1_busy_go
  - step: 2
    screen: 大熔炉定位阶段 (centeringFurnace)
    action: 队列1空闲时优先尝试直连大熔炉（SSE 滑动 + 点中心 → SW 滑动修正 + 点中心）；若误触英雄招募气泡则免费抽1次或返回；失败则回退点队列1空闲跳转
    anchor: btn_furnace_drawer_upgrade
  - step: 3
    screen: 在建建筑 / 加速弹窗
    action: 优先点免费联盟互助握手气泡；再点免费「建造加速」→ 仅连点蓝色「使用」(btn_speedup_use_blue)，耗尽立刻关 X (modal_upgrade_close_x)
    anchor: btn_building_alliance_help_bubble_city / btn_furnace_speedup_bottom_right / modal_speedup_header / btn_speedup_use_blue
  - step: 4
    screen: 升级详情页 / 环形菜单
    action: 依次检查：环形「升级」→ 右下蓝色「升级」→ 弹窗蓝色「升级」→ 前置条件「前往」→ 空地「建造」→ 建筑家具升级(限3次防死循环)
    anchor: btn_building_radial_upgrade / btn_upgrade_bottom_right_blue / btn_modal_upgrade_blue / btn_prereq_goto_blue / btn_build_bottom
  - step: 5
    screen: 退场清理 (sExit)
    action: 若残留环形菜单遮挡了左侧快捷队列，点顶部雪地 (720, 340) 清除后回 hub
exit_condition: 队列1施工中且加速用尽、资源耗尽触发背包补货、遇雇佣队列2、或达 65 步上限
zero_spend_guard: 绝不点「队列2 购买队列」、绝不点黄色「立即完成」、绝不点加速弹窗内「获取更多」
review_notes: "" # <-- 可批注：例如大熔炉优先级、是否希望保留通用加速道具不自动用光
```

#### 目标按钮与界面标注图（Plate 07）

![大熔炉升级抽屉与建造加速零耗钻护栏](./assets/flows/07_city_furnace_speedup.png)

**Plate 07 图注（`mumu1 1440×2560` & `mumu2 720×1280`）**：
- **左图（大熔炉抽屉）**：**①** 点击右下蓝色「升级」（`btn_furnace_drawer_upgrade`）进入熔炉升级/前置检查页；**识** 标记大熔炉中心位置 `(720, 1480)`。
- **右图（建造加速弹窗）**：识别标题 `modal_speedup_header` → 当无可用蓝色「使用」加速道具时，**①** 立即点击右上 X（`modal_upgrade_close_x`）并标记 `speedupsExhausted=true`；中部蓝色「获取更多」与底部黄色「立即完成 233钻」均为**紫红零消费禁区**。

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · 加速道具使用策略]**：当前一旦进入 `modal_speedup_header`，脚本会连续点击蓝色 `btn_speedup_use_blue`（最多 80 次）把所有通用/建造加速全部用光，直到无蓝钮才停。请确认：**是否希望保留加速道具（如仅用于大熔炉，或存着冲最强王国 SVS 活动）**，而非见建筑就用光？
- **[待确认 · 盲滑找大熔炉稳定性]**：主城镜头偏移后，`centeringFurnace` 依赖两次固定方向滑动（SSE + SW）加中心点选来找大熔炉，若地图被滑至边缘可能点空后回退至「队列1推荐建筑」（往往不是大熔炉）。

---

### 模块 03：资源不足「获取更多」与背包安全补货 (`mod_city_ops.lua :: registerBagFlow`)

- **源文件**：[mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L19-L53) · [registerBagFlow](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L415-L632)
- **执行流程链**：
  - **路径 A（弹窗内临时补货 `modal_get_more_header`）**：`检测到「获取更多」弹窗 → 优先点右侧绿色「使用」(大箱 btn_get_more_use_green_large 最多 6 次；小箱 btn_get_more_use_green 最多 2 次) → 达 6 次上限或无绿钮即点右上 X (modal_get_more_close_x) → 置 tracker.needResourceRefill=true 让出到主城`
  - **路径 B（背包安全补货 `bag_resource_refill`，P2 最高业务优先级）**：`主城点底部「背包」(hud_btn_bag) → 按安全白名单顺序选中资源箱 (10K补给箱×2 → 10K煤/铁 → 1K煤/铁 → 100煤/铁 → 10K木/肉) → 点行内 MAX 按钮 (btn_bag_inline_max_blue) → 点蓝色「使用」(btn_bag_inline_use_blue / right_blue) → 若弹出仓库保护「警示」倒计时 (modal_bag_res_limit_warn)，等待倒计时结束点蓝色「坚持使用」(btn_bag_warn_proceed_blue) → 最多开 6 组资源箱 → 返回主城并清空 furnace/research/troops 冷却`
  - **路径 C（背包常规红点清理 `bag`，P17）**：`主城点背包红点 (signal_hud_bag_red) → 不开资源箱，直接切「其他」红点标签 (bag_tab_other_red) → 点击安全宝箱/礼包蓝色「使用」→ 返回主城`

```yaml
module: resource_shortage_and_bag
source: modules/whiteout/mod_city_ops.lua (tryCityUpgradeStep & registerBagFlow)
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
    action: 仅点右侧单箱绿色「使用」(上限 6 次)，满次或用尽点 X 转背包补货
    anchor: btn_get_more_use_green_large / btn_get_more_use_green / modal_get_more_close_x
  - step: 2
    screen: 背包界面 (isBagScreen)
    action: refillMode 仅从安全白名单挑箱 → 点 MAX → 点蓝色「使用」；常规模式切「其他」红点标签使用非钻道具
    anchor: bag_item_* / btn_bag_inline_max_blue / btn_bag_inline_use_blue / bag_tab_other_red
  - step: 3
    screen: 仓库保护上限「警示」弹窗 (modal_bag_res_limit_warn)
    action: 轮询等待倒计时按钮变蓝，仅点「坚持使用」(btn_bag_warn_proceed_blue)
exit_condition: 补货达 6 组 / 总使用达 8 次 / 无白名单资源箱 → 返回主城
zero_spend_guard: >
  获取更多严禁点黄色「购买并使用」与底部「一键补齐所有」；
  背包严禁选中顶部钻石袋，refillMode 下未显式选中白名单箱子时拒绝点「使用」
review_notes: "" # <-- 可批注：重点确认是否启用「获取更多」左侧绿色批量按钮 (×54/×107)
```

#### 目标按钮与界面标注图（Plate 08）

![资源不足获取更多弹窗与背包安全补货流程](./assets/flows/08_city_shortage_bag.png)

**Plate 08 图注（`phone 1440×3200` 实机截图）**：
- **左图（资源不足「获取更多」弹窗）**：
  - **① 右侧绿钮「使用」**（`btn_get_more_use_green_large`）：当前脚本每次只点此单箱按钮（上限 6 次）。
  - **② 右上红叉**（`modal_get_more_close_x`）：点满 6 次或绿钮消失后关窗切背包。
  - **橙色虚框（高优疑点）**：左侧绿色 `×54` / `×107`（正好凑齐缺口数量且完全零耗钻！）未被脚本利用。
  - **紫红禁区**：黄色「购买并使用（耗钻）」与底部蓝色「一键补齐所有（含钻）」，严禁点击。
- **右图（背包界面）**：
  - **禁（紫红框）**：左上角 100 钻石袋与随机钻石袋，严禁选中。
  - **① 白名单安全资源箱**（如 `bag_item_wood_10k`）→ **② 行内 MAX 按钮**（`btn_bag_inline_max_blue`）→ **③ 蓝色「使用」**（`btn_bag_inline_use_blue`）→ **④ 左上返回**（`btn_top_left_back_arrow`）；右上角 **识** 为非补货模式下的「其他」红点标签（`bag_tab_other_red`）。

#### 疑似理解偏差 / 待人工确认点
- **[高 · 「获取更多」未利用零钻绿色批量按钮]**：如 Plate 08 左图所示，当缺少 100 万生肉时，弹窗里自带**左侧绿色批量按钮（`×54` / `×107`）**，点一次即可零耗钻精准补足缺口，比点右侧单箱 `使用` 6 次再退到背包把整堆 10K 箱全 MAX 开光（导致资源溢出仓库保护线、容易被掠夺）要安全高效得多！建议人工确认：**是否改为优先点左侧绿色批量钮？**

---

### 模块 04：领主指令 (`mod_city_ops.lua :: registerChiefOrderFlow`)

- **源文件**：[mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L1904-L2123)
- **执行流程链**：
  `主城检测到天平图标红点 (hud_btn_chief_orders_red) → 点击进入领主指令书架 (chief_orders_screen_marker) → 按固定顺序检查就绪红点指令：① 加速建造 (rush_build) → ② 立即生产 (instant_prod) → ③ 节日庆典 (festivities) → ④ 高效工作 (efficient_work) → 点进首个就绪指令详情页 → 点击消耗免费民意⭐的蓝色「颁布」钮 (btn_chief_order_enact*_blue) → 颁布 1 条后直接退出回城`

```yaml
module: chief_orders
source: modules/whiteout/mod_city_ops.lua (registerChiefOrderFlow)
trigger: 主城出现 hud_btn_chief_orders_red (P3，排在大熔炉之前，意图先开 -20% 加速建造)
cooldown: 360 轮 / 240s
order_priority:
  - 1. 加速建造 (chief_order_rush_build_ready, -20%建造耗时5分钟)
  - 2. 立即生产 (chief_order_instant_prod_ready, 立刻产出5天资源)
  - 3. 节日庆典 (chief_order_festivities_ready, 提升心情)
  - 4. 高效工作 (chief_order_efficient_work_ready, 提升效率)
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ⑥ / Plate 09 右下角)
    action: 点击右下天平「领主指令」图标 (hud_btn_chief_orders_red / hud_btn_chief_orders)
  - step: 2
    screen: 领主指令书架 (chief_orders_screen_marker)
    action: 按上述顺序点击首个带就绪红点的指令卷轴
  - step: 3
    screen: 指令详情页 (chief_order_*_detail)
    action: 点击蓝色⭐民意「颁布」钮 (btn_chief_order_enact_blue / star_blue / 50k_star_blue / festivities_blue)
  - step: 4
    screen: 退回主城 (sExit)
    action: 若遇新手强制手势先解堵，再点左上返回回主城
exit_condition: 成功颁布 1 条指令、或书架无任何就绪红点、或民意不足/冷却中
zero_spend_guard: 仅认蓝色⭐民意按钮，遇获取更多/资源不足/黄色钻钮立即中止退出
review_notes: "" # <-- 可批注：例如是否应在单次进入中连续颁布多条就绪指令、是否加双倍工时等
```

#### 目标按钮位置参考
- 主城入口天平红点见 **Plate 01 编号 ⑥**（`hud_btn_chief_orders_red`，右下角邮件按钮上方）与 **Plate 09 右下青框**。

#### 疑似理解偏差 / 待人工确认点
- **[中 · 单次进入仅颁布 1 条即退出]**：`registerChiefOrderFlow` 在第 2083 行颁布完 1 条指令后立即 `return sExit`，不会返回书架继续颁布其他就绪指令（如同时就绪「加速建造」+「立即生产」+「高效工作」时，需等 240s 冷却后才能再放下一条）。
- **[中 · 触发红点偶发漏检 & 生效时机]**：在 `phone 1440×3200` 截图中偶见天平红点已亮但 `hud_btn_chief_orders_red` 未命中；此外，游戏机制中「加速建造」仅对**颁布后 5 分钟内新开始的建造**生效，若此时队列 1 正在施工中（长耗时升级），提前放「加速建造」会被白白浪费！

---

### 模块 05：兵营部队训练：快捷队列 + 子界面恢复 (`mod_city_ops.lua`)

- **源文件**：[registerQuickTroopsFlow](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L636-L845) · [registerBarracksFlow](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L334-L410)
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
    action: 点击右下蓝色「训练」(btn_troop_train_blue)；遇资源不足触发获取更多或背包补货
    anchor: btn_troop_train_blue
  - step: 4
    screen: 返回主城循环
    action: 返回主城后若 trainedThisVisit < 3 且未缺资源，自动重开快捷队列训下一个空闲兵营
exit_condition: 3 座兵营全部在训练中、资源不足、或完成 3 次训练
zero_spend_guard: 绝不点左侧黄色「立即完成」；遇资源不足仅走安全绿箱/背包
review_notes: "" # <-- 可批注：例如是否需要在训练前优先「晋升」低级士兵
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

### 模块 06：竞技场 (`mod_city_ops.lua :: tryCityUpgradeStep` 竞技场分支)

- **源文件**：[mod_city_ops.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L78-L156)
- **执行流程链**：
  `仅当引导/跳转进入「万国探险竞技场」(arena_screen_header) 时触发 → 每日免费挑战次数未满 2 次时点蓝色「挑战」(btn_arena_challenge_blue) → 打开「挑战列表」(modal_arena_list_header) → 点击底部第 5 行（最弱对手）的双剑按钮 (btn_arena_fight_swords) → 进入布阵页点 1 次「一键上阵」(btn_explore_quick_deploy) → 点绿色「战斗」(btn_explore_fight_start) → 等待战斗结束（最多 20×1.5s 心跳）→ 全局打断识别结算页 (arena_result_vs_badge) 点底部退出 → 打满 2 场后点左上返回回城`

```yaml
module: arena_subflow
source: modules/whiteout/mod_city_ops.lua (tryCityUpgradeStep lines 78-156)
trigger: 被动触发（仅当其他流程进入 arena_screen_header / modal_arena_list_header 时执行；autoloop_hub 无独立主城入口）
max_free_battles_per_run: 2
steps:
  - step: 1
    screen: 万国探险竞技场主页 (arena_screen_header)
    action: 场次 < 2 时点击蓝色「挑战」(btn_arena_challenge_blue)，否则左上返回
  - step: 2
    screen: 挑战列表弹窗 (modal_arena_list_header)
    action: 固定挑战最弱对手（btn_arena_fight_swords），打满则点 X 关闭
  - step: 3
    screen: 小队布阵 → 战斗 → 结算
    action: 点1次 btn_explore_quick_deploy → 点 btn_explore_fight_start → 心跳等待 → 全局打断识别 arena_result_vs_badge 退出
exit_condition: 打满 2 场免费挑战后返回主城
zero_spend_guard: 限制每次最多 2 场免费挑战（游戏每日免费 5 次），绝不购买挑战次数
review_notes: "" # <-- 可批注：是否希望把竞技场做成每日主动入口（从地图/建筑进入打满5次免费）？
```

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · 无主动每日入口]**：目前竞技场逻辑只挂在 `tryCityUpgradeStep` 里被动响应（比如误点到竞技场或主线跳转过去时才打 2 场），`autoloop_hub` 不会主动去打每天的 5 次免费竞技场。请确认是否需要加为主动日常模块。

---

### 模块 07：学院科技研究 (`mod_research.lua`)

- **源文件**：[mod_research.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_research.lua)
- **执行流程链**：
  `主城打开左侧快捷队列 (openQuickQueue) → 切「城镇」→ 检查「科技研究 空闲中」(quick_queue_research_idle_go)（同时记录队列1是否空闲 builder1Idle）→ 点击跳转科研所 → 点击固定右侧环形坐标 (975, 2085) 打开「科技研究」树 (research_screen_marker) → 按静态表 CANDIDATE_NODES 依次切换 3 个标签（发展 (265,365) / 经济 (720,365) / 战斗 (1175,365)）并盲点 16 个固定坐标 → 若打开的科技弹窗有蓝色「研究」(btn_research_start_blue)：点击开始研究 → 停留 1 拍捕获「获取更多」(补安全绿箱) 或底部免费「联盟互助」(btn_research_alliance_help_blue) → 否则关闭弹窗试下一点；若 16 点全因前置锁定且队列1空闲，则点「前往」(btn_research_prereq_goto_blue) 跳去升级科研所并清大熔炉冷却 → 返回主城`

```yaml
module: academy_research
source: modules/whiteout/mod_research.lua
trigger: 主城可见左侧快捷队列 (P5；Phase 1 在研究页直接恢复)
cooldown:
  normal: 60 轮 / 210s
  on_no_eligible_tech: 90 轮 / 240s
  on_academy_prereq_jump: research 设 15 轮 / 60s，并立即清空 furnace 冷却去升科研所
steps:
  - step: 1
    screen: 快捷队列「城镇」页
    action: 仅当 quick_queue_research_idle_go 出现时跳转科研所；研究中/未解锁则直接收起退出
  - step: 2
    screen: 科研所环形菜单 (参考 Plate 17 左图)
    action: 点固定右侧坐标 (975, 2085, attach="center") 开科技树（第2拍点中心 (720,1450) 收已完成科技气泡，第3拍重试）
  - step: 3
    screen: 科技研究树 (research_screen_marker，参考 Plate 17 右图)
    action: >
      依次遍历 16 个静态坐标 CANDIDATE_NODES：
      发展(265,365) 6点 [(720,1800),(280,740),(1160,740),(720,1280),(280,2340),(1160,2340)] →
      经济(720,365) 5点 → 战斗(1175,365) 5点
  - step: 4
    screen: 科技详情弹窗
    action: 有 btn_research_start_blue 则点研究 → 下1拍若出 btn_research_alliance_help_blue 立即点免费互助；缺资源则用安全绿箱(≤6次)或转背包
  - step: 5
    screen: 前置科研所等级不足且队列1空闲
    action: 16点遍历完毕后点 btn_research_prereq_goto_blue 跳转升级科研所
exit_condition: 成功开启研究(+互助)、资源不足转背包、跳转升科研所、或 16 点均不可研
zero_spend_guard: 绝不点黄色「立即完成」，绝不使用钻石补资源
review_notes: "" # <-- 强烈建议审阅：Plate 17 右图证实静态 16 点盲探已落空，建议改为视觉识别未满级节点(如 0/3、1/3 蓝/绿进度条)
```

#### 目标按钮与界面标注图（Plate 17）

![科研所环形入口与科技研究树 16 点盲探落空可视化](./assets/flows/17_research_academy_tree.png)

**Plate 17 图注（`phone 1440×3200` 实机截图）**：
- **左图（科研所环形菜单）**：**①** 左侧快捷队列跳转科研所 → **②** 点击固定坐标 `(975, 2085)` 打开研究树（图中正好命中「研究」按钮）。
- **右图（科技研究「发展」树 — 严重偏差实证）**：
  - **① 发展 `(265,365)`** · **② 经济 `(720,365)`** · **③ 战斗 `(1175,365)`** · **④ 左上返回** · **识 `research_screen_marker`**。
  - **6 个青色探针圆点（`P1~P6`）实测结果**：游戏打开「发展」树后会自动居中滚动到当前进度，导致脚本写死的 6 个点 **`P1 (720,1800)`、`P2 (280,740)`、`P3 (1160,740)`、`P5 (280,2340)`、`P6 (1160,2340)` 全部点在蓝色空白背景上，`P4 (720,1280)` 点在已满级的「工具改良II (MAX)」上**！而画面中央明明有 3 个可直接研究的节点——**「病房扩建II (1/3)」、「兵营扩建II (1/3)」、「器材优化II (0/3)」**——全部被完美错过！

#### 疑似理解偏差 / 待人工确认点
- **[P0/严重 · 静态坐标盲探彻底失配]**：如 Plate 17 右图所示，科技树会随进度自动滚动，且奇偶行节点列数（单列居中 vs 左右双列）交替变化，写死的 `CANDIDATE_NODES` 无法适应中后期科技树。**建议改方案**：改为视觉查找未满级/可研究节点特征（例如暗蓝未锁的 `x/3` 或 `x/5` 进度框、或扫描树中发光可研图标），并支持轻滑上下两屏。

---

### 模块 08：每日任务与成长任务 (`mod_daily.lua :: registerMissionsFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L906-L1101)
- **执行流程链**：
  `主城检测任务红点 (signal_hud_missions_badge / _v2) → 点击底部任务图标 (hud_btn_missions) → 若落在「每日任务」页 (missions_header_daily / missions_tab_daily_active)：连续点击绿色「领取」(btn_mission_claim_green，上限 10 次) → 若「成长任务」标签有红点 (missions_tab_growth_inactive_red) 则切换过去继续点绿色「领取」→ 若打开的是 Lv.4 仅章节弹窗 (chapter_dialog_close) 则顺手领完 btn_claim_green 后跳过 → 返回主城`

```yaml
module: daily_missions
source: modules/whiteout/mod_daily.lua (registerMissionsFlow)
trigger: 主城出现 signal_hud_missions_badge 或 signal_hud_missions_badge_v2 (P8)
cooldown: 90 轮 / 180s
max_claims_per_visit: 10
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 左下任务区)
    action: 点击 hud_btn_missions / signal_hud_missions_badge / _v2
  - step: 2
    screen: 每日任务页 (missions_header_daily，显式排除野外探索锁定弹窗)
    action: 连续点击绿色「领取」(btn_mission_claim_green，每次同时重置 speedupsExhausted=false)
  - step: 3
    screen: 成长任务标签切换
    action: 若 missions_tab_growth_inactive_red 存在则切换过去继续领绿色「领取」；若刚进来落在成长页则先领再切回每日标签
  - step: 4
    screen: 退回主城 (sExit)
    action: tryBackOrClose 返回主城（第 8 轮发 Android Back，上限 10 轮）
exit_condition: 每日与成长两页均无绿色「领取」按钮或达 10 次上限 → 回到主城
zero_spend_guard: 仅点绿色「领取」，不点「前往」也不碰付费内容
review_notes: "" # <-- 可批注：请确认是否需要补充领取每日任务顶部的活跃度进度宝箱(40/80/120/160/200点)
```

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · 活跃度顶部里程碑宝箱]**：目前代码只点击任务列表中的绿色 `btn_mission_claim_green`，**没有专门去点击顶部进度条上可开启的活跃度宝箱**（40/80/120/160/200 活跃度箱子，含钻石与黄金钥匙）。如果游戏里点「领取」不会自动开顶部宝箱，这部分高价值免费奖励会被漏领！

---

### 模块 09：邮件一键领取 (`mod_daily.lua :: registerMailFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L26-L155)
- **执行流程链**：
  `主城检测邮件红点 (signal_hud_mail_badge / _v2 / _v3) → 点击右下邮件按钮 (hud_btn_mail) → 识别邮件页 (nav.isMailScreen) → 点击右下角「一键已读&领取」(btn_mail_claim_all，仅点 1 次) → 点左上返回箭头 (btn_top_left_back_arrow) 回主城`

```yaml
module: mail_claim
source: modules/whiteout/mod_daily.lua (registerMailFlow)
trigger: 主城出现 signal_hud_mail_badge / _v2 / _v3 (P10)
cooldown: 120 轮 / 180s
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ⑦)
    action: 点击 hud_btn_mail 进入邮件
  - step: 2
    screen: 邮件界面 (mail_screen_header，参考 Plate 10 左图)
    action: 若未点过且 btn_mail_claim_all 可见，点击 1 次「一键已读&领取」；顺带重置 speedupsExhausted=false
  - step: 3
    screen: 返回主城
    action: st.claimTapped=true 后下一拍即转 sExit，点击 btn_top_left_back_arrow 回城
exit_condition: 已点过 1 次一键领取，或出现 mail_empty_text，或按钮消失
zero_spend_guard: 纯领取免费邮件附件
review_notes: "" # <-- 请人工确认：游戏内「一键已读&领取」是跨全部5个标签生效，还是只领当前标签？
```

#### 目标按钮与界面标注图（Plate 10 左图；右图为模块 13 常规活动）

![邮件一键领取与常规活动红点巡检](./assets/flows/10_daily_mail_events.png)

**Plate 10 左图图注（邮件模块，`phone 1440×3200`）**：
- **识**：左上角标题「邮件」（`mail_screen_header`）。
- **① 右下「一键已读&领取」**（`btn_mail_claim_all`）：当前脚本只点击 1 次即退出。
- **② 左上返回**（`btn_top_left_back_arrow`）：返回主城。
- **橙色虚框（待确认）**：顶部共有 5 个标签（`战争` / `联盟` / `系统` / `报告` / `收藏`），截图中多个标签同时带有未读红点，但当前脚本不切换任何标签。

#### 疑似理解偏差 / 待人工确认点
- **[中 · 邮件 5 标签是否需要逐一切换]**：在《无尽冬日》中，邮件右下角的「一键已读&领取」通常**只对当前选中的标签生效**（例如停在「系统」时不会把「联盟」「报告」里的奖励邮件也领掉，导致主城邮件红点一直不消）。请人工确认游戏实际行为：若确实仅作用于当前标签，则应补充遍历带红点标签并逐个点「一键已读&领取」。

---

### 模块 10：7日签到与登录好礼 (`mod_daily.lua :: registerCheckinFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L157-L305)
- **执行流程链**：
  `主城检测 7 日签到/登录好礼红点 (signal_hud_7day_red / signal_hud_7day_calendar_red) → 点击入口 (hud_btn_7day_checkin 或 signal_hud_7day_calendar_red) → 情况 A（进入「登录好礼」页 login_gifts_free_header）：点击发光免费档 (btn_login_gift_free_glow / btn_login_gift_day1_free) 后左上返回 → 情况 B（弹出 7 日签到横幅 checkin_7day_banner）：点绿色「领取」(btn_7day_claim_green) 后关闭横幅 → 返回主城`

```yaml
module: checkin_and_login_gifts
source: modules/whiteout/mod_daily.lua (registerCheckinFlow)
trigger: 主城出现 signal_hud_7day_red 或 signal_hud_7day_calendar_red (P12)
cooldown: 90 轮 / 240s
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ④)
    action: 优先点 hud_btn_7day_checkin，否则点右上日历红点 signal_hud_7day_calendar_red
  - step: 2
    screen: 登录好礼页 (login_gifts_free_header) 或 7日签到横幅 (checkin_7day_banner)
    action: 登录好礼页点 btn_login_gift_free_glow / day1_free (最多1次)；横幅页点 btn_7day_claim_green (最多1次)
  - step: 3
    screen: 退回主城
    action: 点左上返回箭头或点击横幅外部关闭 → 返回主城
exit_condition: 成功领取 1 次或界面无免费可领钮
zero_spend_guard: 严禁点击付费补签或储值档位
review_notes: "" # <-- 可批注：例如跨天累积可领多档时是否需要去掉“仅领1次”限制
```

---

### 模块 11：VIP 每日点数领取 (`mod_daily.lua :: registerVipFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L307-L462)
- **执行流程链**：
  `主城检测 VIP 红点 (signal_hud_vip_red) → 点击顶部 VIP 图标 (hud_btn_vip) → 若弹出北极熊「连续登录天数」弹窗先点 X 关闭 (modal_vip_login_days_close_x / modal_vip_login_close_x) → 在 VIP 界面 (nav.isVipScreen) 点击带红点的每日 VIP 点数「领取」(btn_vip_daily_points_red) → 直接点左上返回箭头 (btn_top_left_back_arrow) 回主城`

```yaml
module: vip_daily_points
source: modules/whiteout/mod_daily.lua (registerVipFlow)
trigger: 主城出现 signal_hud_vip_red (P11)
cooldown: 90 轮 / 240s
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ②)
    action: 点击 hud_btn_vip
  - step: 2
    screen: VIP 界面 (nav.isVipScreen)
    action: 先关闭「连续登录天数」弹窗 → 点 1 次 btn_vip_daily_points_red 领免费 VIP 经验
  - step: 3
    screen: 退回主城
    action: VIP 页退出第 1 拍直接点 btn_top_left_back_arrow（防止其他弹窗锚点抢占）
exit_condition: 已领取 1 次或无红点按钮 → 返回主城
zero_spend_guard: 绝不点击消耗钻石激活 VIP 或购买 VIP 付费礼包的按钮
review_notes: "" # <-- 可批注：是否需要顺带领取 VIP 页面下方的「每日免费 VIP 宝箱」？
```

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · VIP 每日免费宝箱]**：VIP 界面除了右上角「免费 VIP 点数」外，下方通常还有一个每天可免费领 1 次的 **VIP 每日免费宝箱**（免费送资源/英雄经验/加速），当前只点了 `btn_vip_daily_points_red`，未点下方每日宝箱。

---

### 模块 12：联盟中心四连流水线：宝箱 → 科技 → 互助 → 商店 (`mod_daily.lua :: registerAllianceFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L464-L904)
- **执行流程链**：
  `主城点底部「联盟」(hud_btn_alliance，无红点门控) → 若未入盟 (alliance_join_screen_marker) 且开启 autoJoinOpen 则点顶部开放联盟绿色「加入」→ 已入盟在联盟中心按 4 步顺序串联执行：①「联盟宝箱」(btn_alliance_chest_tile)：战利品宝箱点绿「一键领取/领取」→ 切「盟友赠礼」(alliance_chest_tab_gifts_inactive) 再领（绝不点付费买礼包「前往」）→ 返回联盟中心 → ②「联盟科技」(btn_alliance_tech_tile，未缺资源时)：点带绿拇指的推荐科技 (alliance_tech_recommend_thumb) → 仅连点右侧蓝色资源捐献 (btn_alliance_tech_donate_blue，最多 25 次，绝不点左侧黄色钻石捐献) → 关弹窗返回联盟中心 → ③「联盟互助」(btn_alliance_help_tile)：仅点底部绿色「全部帮助」(btn_alliance_help_all_green，赚取每日 2000 联盟币，绝不点月卡「查看」) → 返回联盟中心 → ④「联盟商店」(btn_alliance_shop_tile)：用银蓝色联盟币购买 5m/1h 建造加速 → 切「本周」周商店 (alliance_shop_tab_weekly_inactive) 优先买 -40% 1h 建造/研究加速（上限 6 次，确认框仅点银蓝联盟币钮 btn_alliance_shop_buy_coin；若联盟币不足弹「获取更多」立即关 X 并回滚计数）→ 返回主城`

```yaml
module: alliance_pipeline
source: modules/whiteout/mod_daily.lua (registerAllianceFlow)
trigger: 主城可见 hud_btn_alliance (P14；不要求红点，周期性进入)
cooldown: 120 轮 / 180s
limits:
  max_chest_claims: 10
  max_tech_donations: 25
  max_shop_buys: 6
  shop_item_priority:
    - alliance_shop_item_5m_build (今日 & 本周)
    - alliance_shop_item_1h_build (今日 & 本周 -40%)
    - alliance_shop_item_1h_research (仅在切到「本周」后买，保留联盟币优先买建造加速)
steps:
  - step: 1
    screen: 联盟中心 (参考 Plate 11 左图)
    action: 依次进入 ① 联盟宝箱 → ② 联盟科技 → ③ 联盟互助 → ④ 联盟商店 → ⑤ 返回主城
    anchor: btn_alliance_chest_tile → btn_alliance_tech_tile → btn_alliance_help_tile → btn_alliance_shop_tile
  - step: 2
    screen: 联盟宝箱 (alliance_chest_screen_header，参考 Plate 12 左图)
    action: 点绿「一键领取/领取」→ 切「盟友赠礼」再领免费箱 → 返回联盟中心（严禁点蓝色买礼包「前往」）
  - step: 3
    screen: 联盟科技 (nav.isAllianceTechScreen，参考 Plate 11 右图)
    action: 点绿拇指推荐科技 → 仅点右侧蓝色资源捐献(≤25次) → 捐满变灰关 X → 返回联盟中心
    anchor: alliance_tech_recommend_thumb / btn_alliance_tech_donate_blue
  - step: 4
    screen: 联盟互助 (alliance_help_screen_header，参考 Plate 12 右图)
    action: 有待助项点底部绿色「全部帮助」→ 返回联盟中心（严禁点月卡蓝色「查看」）
  - step: 5
    screen: 联盟商店 (alliance_shop_screen_header)
    action: 先扫「今日」买建造加速 → 切「本周」买 -40% 建造/研究加速 → 弹窗仅点银蓝联盟币确认钮 (btn_alliance_shop_buy_coin)
exit_condition: 四大子项全部完成（或未入盟）→ 退回主城
zero_spend_guard: >
  宝箱禁点买礼包「前往」；科技禁点左侧黄色钻石捐献；
  互助禁点月卡「查看」；商店确认仅锁银蓝联盟币图标，遇「获取更多」立即关 X
review_notes: "" # <-- 可批注：例如是否还希望在联盟商店购买高迁/体力罐/护盾，或调整是否无红点也每180s进联盟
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

### 模块 13：常规活动红点巡检 (`mod_daily.lua :: registerEventsFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L1103-L1269)
- **执行流程链**：
  `主城检测右上「常规活动」红点 (signal_hud_events_regular_red) → 点击进入常规活动页 (events_regular_screen_header) → 在当前标签页连点绿色「领取」(btn_event_claim_green，上限 12 次) → 依次点击顶部未访问过的红点标签 (event_tab_inactive_red_dot，按 x 坐标 ±85px 去重，最多切换 4 次) → 顶部标签栏向左滑动 1 次 (1200,420 → 300,420) 继续检查隐藏在右侧的红点标签 → 全部扫完点左上返回回主城`

```yaml
module: regular_events
source: modules/whiteout/mod_daily.lua (registerEventsFlow)
trigger: 主城出现 signal_hud_events_regular_red (P16)
cooldown: 120 轮 / 180s
limits:
  max_event_claims: 12
  max_tab_switches: 4
  tab_bar_left_swipes: 1
steps:
  - step: 1
    screen: 主城 HUD (参考 Plate 01 ③)
    action: 点击 signal_hud_events_regular_red
  - step: 2
    screen: 常规活动页 (events_regular_screen_header，参考 Plate 10 右图)
    action: 仅点绿色「领取」(btn_event_claim_green) → 点未访问的 event_tab_inactive_red_dot → 左滑顶部栏 1 次继续扫
  - step: 3
    screen: 退回主城
    action: 点击 btn_top_left_back_arrow 回主城
exit_condition: 切满 4 个标签或滑完后无未访问红点 → 返回主城
zero_spend_guard: 绝不点击任何「前往」或付费礼包档位，只认绿色「领取」
review_notes: "" # <-- 请重点审阅 Plate 10 右图：是否需要支持点击发光的阶段积分宝箱(如最强王国联盟积分箱)？
```

#### 目标按钮与界面标注图（参考前文 Plate 10 右图）
- **Plate 10 右图图注（常规活动，`phone 1440×3200`）**：
  - **识**：`events_regular_screen_header`（「常规活动」标题）。
  - **① 顶部红点标签**（`event_tab_inactive_red_dot`）：依次切换查看。
  - **② 左上返回**（`btn_top_left_back_arrow`）：巡检完毕退出。
  - **橙色虚框（高优疑点）**：画面下方「最强王国」等活动中的**发光阶段积分宝箱**（145K / 996K / 3.5M，带可领取特效但没有绿色「领取」字样按钮），当前脚本完全不识别，导致奖励漏领且主城「常规活动」红点常亮！

---

### 模块 14：丰收与欢宴季节活动 (`mod_daily.lua :: registerHarvestFeastFlow`)

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L1271-L1522)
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

- **源文件**：[mod_daily.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_daily.lua#L1524-L1662)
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

### 模块 16：英雄大厅：招募、升级、升星与技能 (`mod_hero.lua`)

- **源文件**：[mod_hero.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_hero.lua)
- **执行流程链**：
  `主城检测英雄红点 (signal_hud_hero_red) 或探险战败触发 (postDefeatHeroCheck) → 点底部「英雄」(hud_btn_hero) → 进入「英雄列表」(hero_list_header) → [阶段1·招募] 若招募未冷却，点底部「英雄招募」(btn_hero_recruit_entry) → 在「英雄招募」页 (hero_recruit_screen_marker / Wave49 新增 _v2) 先点绿色「免费」(btn_recruit_free_green，上限 3 次) → 再用已拥有的白字钥匙抽卡：银钥匙多抽 (btn_recruit_silver_key_multi) → 金钥匙多抽 (btn_recruit_gold_key_multi) → [Wave49 新增] 银钥匙单抽 (btn_recruit_silver_key_x1)（上限 3 次，若弹「使用确认」仅在 pendingKeyConfirm=true 时点 btn_hero_key_confirm_yellow）→ 无可抽则设招募冷却并退回英雄列表 → [阶段2·养成] 在英雄列表点带红点的英雄头像 (hero_list_red_dot) → 进入「英雄详情」循环浏览最多 4 位英雄：先点带红点蓝色「升级」(btn_hero_levelup_blue，上限 15 次/英雄) → 若属性/升星区有红点 (hero_detail_tab_attr_red) 点入「升星预览」(hero_starup_screen_header)，仅当绿色碎片条满格 (hero_starup_bar_full_green) 时点蓝色「升星」(上限 6 次/英雄) → 若「技能」标签有红点 (hero_detail_tab_skill_red) 切技能页依次点 6 个技能槽 + 升级 (btn_hero_skill_upgrade_blue，上限 6 次/英雄，遇「获取更多」立刻关 X) → 点右侧箭头 (hero_detail_next_arrow) 切下一位英雄 → 返回主城（若有实际养成提升且此前处于探险战败锁，自动提前解锁探险！）`

```yaml
module: hero_hall_and_recruit
source: modules/whiteout/mod_hero.lua (registerFlow & tryFreeOrKeyRecruit)
trigger: 主城出现 signal_hud_hero_red 或 探险战败后置位 tracker.postDefeatHeroCheck (P15)
cooldown:
  hero_module: 120 轮 / 180s
  hero_recruit_subcooldown: 无可免费/钥匙抽时设 15 轮（follow_guide 让出时设 30 轮 / 120s）
limits_in_autoloop:
  max_free_recruits: 3
  max_key_recruits: 3 (独立 whiteout-daily 脚本设为 0，仅抽免费)
  max_hero_browse: 4
  max_levelups_per_hero: 15
  max_starups_per_hero: 6
  max_skillups_per_hero: 6
steps:
  - step: 1
    screen: 英雄列表 (hero_list_header，参考 Plate 13 左图)
    action: 先尝试点 btn_hero_recruit_entry 进招募；招募完成后点 hero_list_red_dot 进详情
  - step: 2
    screen: 英雄招募 (hero_recruit_screen_marker / _v2，参考 Plate 13 右图 & Plate 14 右图)
    action: >
      1. 绿色免费 (btn_recruit_free_green) →
      2. 银钥匙多抽 (btn_recruit_silver_key_multi) →
      3. 金钥匙多抽 (btn_recruit_gold_key_multi) →
      4. [Wave 49] 银钥匙单抽 (btn_recruit_silver_key_x1) →
      5. 若弹使用确认点 btn_hero_key_confirm_yellow → 动画超时点底部 (720,3110) 跳过 → 左上返回列表
  - step: 3
    screen: 英雄详情 (hero_detail_tab_attr，参考 Plate 14 左图)
    action: 红点升级 → 升星(仅绿条满格) → 技能红点(遍历 6 槽) → 点 hero_detail_next_arrow 切下一位(最多4位)
exit_condition: 招募完成且英雄列表无红点 / 浏览满 4 位 → 退回主城
zero_spend_guard: >
  钥匙锚点 sim=92 硬锁金属钥匙图标+白色数字，绝不命中红字 x1/x10(0把钥匙)或钻石购买；
  升星仅当碎片条全绿才点；技能遇「获取更多」立即关 X 跳过
review_notes: "" # <-- 强烈建议重点审阅以下 3 大偏差：特训营右移失配、金钥匙x1缺口、是否自动消耗钥匙
```

#### 目标按钮与界面标注图（Plates 13、14）

![英雄列表双按钮右移失配与英雄招募 Wave 49 银钥匙修复](./assets/flows/13_hero_list_recruit_keys.png)

**Plate 13 图注（`phone 1440×3200` 实机截图）**：
- **左图（英雄列表 — P0 严重失配实证）**：
  - **识**：`hero_list_header`；**①** `hero_list_red_dot` 点选带红点英雄进详情。
  - **橙色虚框 `!`（原锚点区 `x=416..1012`）** vs **橙色虚框 `?`（实机按钮区 `x=745..1405`）**：账号中后期解锁左侧**「特训营」**按钮后，原本居中的「英雄招募」按钮整体**向右移动约 350px**，导致 `btn_hero_recruit_entry` 完全找不到了！结果 `hero_list` 卡 5 拍 `hero_list_wait` 直接退出，**甚至连列表里的红点英雄都来不及升级**；更糟的是右移后的蓝色按钮还偶发触发 `btn_furnace_speedup_bottom_right` 误判！
- **右图（英雄招募，持有 2 把银钥匙）**：
  - **识**：Wave 49 新增 `hero_recruit_screen_marker_v2`（「高级招募」标题区，覆盖全分辨率）。
  - **①** Wave 49 新增 `btn_recruit_silver_key_x1`（白字 `x1`），已解决 `v1.46.3` 持有 2 把银钥匙却不抽卡的问题。
  - **②** 银钥匙多抽区域（需 ≥10 把或对应多抽档位才亮白字）。
  - **禁（紫红框）**：下方史诗招募红字 `x1`（持有 0 把金钥匙），严禁点击（防弹钻石购买）。
  - **③** 左上返回并设招募冷却。

![英雄详情养成流程与免费加金钥匙招募对比](./assets/flows/14_hero_detail_free_recruit.png)

**Plate 14 图注（`mumu2 720×1280` 实机截图）**：
- **左图（英雄详情）**：
  - **① 蓝色「升级」**（`btn_hero_levelup_blue`）· **② 属性红点偏移进升星**（`hero_detail_tab_attr_red`）· **③ 技能标签红点**（`hero_detail_tab_skill_red`）· **④ 切下一英雄**（`hero_detail_next_arrow`）。
  - **橙色虚框（待确认）**：720p 下「升级」按钮右上角红点清晰可见，但 `hero_levelup_red_dot` 模板未能命中。
- **右图（英雄招募：同时有免费 + 3 银钥匙 + 1 金钥匙）**：
  - **① 优先绿色「免费」**（`btn_recruit_free_green`）→ **② 银钥匙多抽 `×3`**（`btn_recruit_silver_key_multi`）。
  - **橙色虚框（高优疑点）**：史诗招募左钮持有 **1 把金钥匙（白字 `x1`）**，但代码目前仅有 `btn_recruit_gold_key_multi`（十连），**缺少 `btn_recruit_gold_key_x1` 单抽锚点**！
  - **禁（紫红框）**：右侧红字 `x10`（不足 10 把金钥匙），严禁点击。

#### 疑似理解偏差 / 待人工确认点
- **[P0/严重 · 中后期「特训营」导致英雄招募按钮右移失配]**：见 Plate 13 左图，这是当前中后期账号最严重的功能阻塞之一——必须为右移后的「英雄招募」补充双布局锚点（如 `btn_hero_recruit_entry_right`），否则一解锁特训营整个英雄模块就会在 `hero_list_wait` 空等 5 拍退出！
- **[高 · 钥匙消耗策略 & 金钥匙 `x1` 缺口]**：请人工明确策略——① 银/金钥匙是希望**有就立刻抽掉（并补上金钥匙单抽 `x1`）**，还是**囤积起来留给最强王国/冻土之王活动**（只抽每天免费次数）？② `follow_guide` 里的主线「招募1次」任务当然应该允许消耗 1 把银钥匙，但日常自循环是否也要自动花光钥匙？
- **[中 · 英雄详情 720p 红点漏检与盲偏移升星]**：720p 下 `hero_levelup_red_dot` 偶发漏检导致不升级；且当底部「属性」标签的红点仅来自升级（而非升星）时，`hero_detail_tab_attr_red` 仍会固定偏移点进升星页白跑一趟。

---

### 模块 17：探险推图与挂机宝箱 (`mod_exploration.lua`)

- **源文件**：[mod_exploration.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_exploration.lua)
- **执行流程链**：
  `主城检测探险红点 (signal_hud_explore_red) 或点击底部「探险」(hud_btn_explore) → 进入「探险」主页 (explore_hub_header) → [阶段1·挂机宝箱] 若有绿色「领取」挂机宝箱气泡 (explore_idle_chest)，点开后点绿色「领取」(btn_explore_claim_chest)（若已空则点右上 X modal_close_x_upper）→ [阶段2·推图] 若非 chestOnly 且胜场 < maxBattles（自循环默认 1 场），点底部蓝色「探险」(btn_explore_battle) → 进入「小队设置」(sDeploy)：最多点 1 次「一键上阵」(btn_explore_quick_deploy) → 点绿色「战斗」(btn_explore_fight_start) → 进入战斗等待 (sCombat，每秒心跳最多 60s，途中若遇技能教学提示 explore_skill_tutorial_tip 自动点击) → [结算] 胜利且达上限点「返回城镇」(btn_explore_return_city)，未达上限点「继续探险」(btn_explore_next_stage)；**战败**时由全局打断或本地直接点「返回城镇」(explore_battle_defeat_banner)，立即对探险挂 `300s / 200 轮` 硬冷却，对引导挂 `300s / 90 轮` 冷却，并**立刻清空英雄大厅冷却**（置 `postDefeatHeroCheck=true`），待英雄养成升级后再重战！`

```yaml
module: exploration
source: modules/whiteout/mod_exploration.lua (registerFlow & register)
trigger:
  explore_red (P21a): 主城出现 signal_hud_explore_red
  explore (P21b): 主城出现 hud_btn_explore 且未处于战败冷却
cooldown:
  normal: 90 轮 / 180s
  on_defeat: explore 硬锁 200 轮 / 300s；guide 锁 max(guideCD, 90轮) / 300s；同时清空 hero 冷却并置 postDefeatHeroCheck=true
  on_blocked_bounce: 60 轮 / 180s (连续 2 次点「探险」未进布阵页)
limits:
  max_battles_in_autoloop: 1 (独立 whiteout-daily 为 chestOnly=true，只领宝箱不打关)
  combat_timeout_sec: 60
steps:
  - step: 1
    screen: 探险主页 (explore_hub_header，参考 Plate 15 左图)
    action: 先点 explore_idle_chest → 弹窗点 btn_explore_claim_chest → 再点底部蓝色「探险」(btn_explore_battle)
  - step: 2
    screen: 小队设置 (参考 Plate 15 右图)
    action: 最多点 1 次 btn_explore_quick_deploy → 点绿色「战斗」(btn_explore_fight_start)
  - step: 3
    screen: 战斗与结算 (参考 Plate 16)
    action: 战斗中点技能教学提示 → 胜利达上限点 btn_explore_return_city (否则点 btn_explore_next_stage)；战败直接点 explore_battle_defeat_banner 返回城镇并触发 300s 战败硬锁
exit_condition: 宝箱已领且胜场达上限 / 战败 / 入场被阻 → 返回主城
zero_spend_guard: 战败界面严禁跟随引导手势（防止跳转付费英雄礼包或死循环推图）
review_notes: "" # <-- 可批注：例如战败冷却 300s 是否合适、单次自循环是否希望连续推多关直到战败
```

#### 目标按钮与界面标注图（Plates 15、16）

![探险主页挂机宝箱与小队设置布阵战斗](./assets/flows/15_explore_hub_deploy.png)

**Plate 15 图注（`mumu2 720×1280` & `mumu1 1440×2560`）**：
- **左图（探险主页）**：**①** 右下挂机宝箱「领取」（`explore_idle_chest`）→ **②** 底部蓝色「探险」（`btn_explore_battle`）→ **③** 左上返回（`btn_top_left_back_arrow`）。
- **右图（小队设置）**：**①** 最多点 1 次「一键上阵」（`btn_explore_quick_deploy`）→ **②** 绿色「战斗」（`btn_explore_fight_start`）；**识** 异常回退用左上返回箭头。

![探险胜利返城与探险战败300秒冷却保护](./assets/flows/16_explore_victory_defeat.png)

**Plate 16 图注（`mumu1 1440×2560` & `mumu2 720×1280`）**：
- **左图（探险胜利）**：**①** 达 `maxBattles`（自循环为 `1`）点「返回城镇」（`btn_explore_return_city`）；**②** 未达上限点「继续探险」（`btn_explore_next_stage`）。
- **右图（探险战败）**：**①** 全局打断最高优先点击居中「返回城镇」（`explore_battle_defeat_banner`）并触发 300s 战败冷却；**禁（紫红框）** 严禁跟随战败页右侧「升级英雄/前往」引导手势；**识** 提示战败后自动清空英雄模块冷却优先养成。

#### 疑似理解偏差 / 待人工确认点
- **[待确认 · 单次推图上限 `maxBattles=1`]**：在 `whiteout-autoloop` 中，每次进探险打赢 **1 关**就会退回主城并冷却 `180s`（防止长时间霸占循环）。若您希望新号前期一口气推多关直到打不过为止，可以把 `maxExploreBattles` 调高（例如 `3~5` 关）。

---

### 模块 18：野外灯塔情报 (`mod_intel.lua`)

- **源文件**：[mod_intel.lua](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_intel.lua)
- **执行流程链**：
  `前提：野外已解锁且未处于 300s 野外锁定 → 主城点右下「野外」(hud_world_btn) 切至世界地图（若弹出「野外探索」未解锁弹窗 modal_wilderness_explore_close_x，立即点 X 关闭并锁野外 300s！）→ 在世界地图点右下灯塔「情报」图标 (hud_world_btn_intel) → 进入情报地图 (intel_screen_marker) → [优先级1] 优先点带绿色对勾✓的已完成图钉领取奖励 (intel_pin_completed_check) → [优先级2] 按顺序派驻未跳过的图钉：绿帐篷营救 → 灰帐篷 → 蓝骷髅 → 绿骷髅 → 灰骷髅 → 绿双剑 → 灰双剑 → 点进详情后依次点「前往查看」(btn_intel_goto_view_blue) → 绿「营救」(btn_intel_rescue_green) / 蓝「探险」(btn_intel_explore_blue) / 橙「攻击」(btn_world_beast_attack_orange) → 进布阵/出征点蓝「出征」(btn_world_march_deploy_blue) 或一键上阵+战斗 → 最多完成 6 个任务，或遇行军队列满 / 体力不足弹窗即中止 → 点右下「城镇」(hud_city_btn) 返回主城`

```yaml
module: lighthouse_intel
source: modules/whiteout/mod_intel.lua
trigger: worldUnlocked 且未处于 _G.GM_WILDERNESS_LOCKED_UNTIL_TS 锁定 (P18)
cooldown:
  normal: 150 轮 / 210s
  on_wilderness_locked: 300s 硬锁 (同步跳过 world_gather)
max_tasks_per_visit: 6
pin_priority:
  - 0. 已完成打勾图钉 (intel_pin_completed_check，领取奖励并重置加速耗尽标记)
  - 1. 绿/灰帐篷幸存者营救 (intel_pin_green_tent / grey_tent)
  - 2. 蓝/绿/灰骷髅野兽 (intel_pin_blue_skull / green_skull / grey_skull)
  - 3. 绿/灰双剑探险 (intel_pin_green_swords / grey_swords)
steps:
  - step: 1
    screen: 主城 HUD → 野外地图 (参考 Plate 18 左图 & 右图)
    action: 点 hud_world_btn → 若弹未解锁窗点 X 锁 300s → 否则点右下灯塔情报 hud_world_btn_intel
  - step: 2
    screen: 情报地图 (intel_screen_marker)
    action: 先领全部 ✓ 图钉 → 按优先级点选未跳过图钉（同坐标卡 2 拍自动加入 skipCoords 跳过）
  - step: 3
    screen: 情报详情 / 世界目标 / 出征 / 探险战
    action: 依次点前往查看 → 营救 / 探险 / 攻击 → 出征(或一键上阵+战斗) → 完成后重回情报页继续直到上限 6 个
  - step: 4
    screen: 退回主城
    action: 点右下「城镇」(hud_city_btn) 返回主城（同时缓存 cameraCenteredOnFurnace=true）
exit_condition: 完成 6 个情报、无剩余图钉、行军队列满、或体力不足触发零耗钻中止
zero_spend_guard: 体力不足弹出「获取更多」/资源不足/黄色钻钮时立即关闭并置 staminaLow=true 退出，绝不用钻买体力
review_notes: "" # <-- 可批注：例如是否允许消耗背包里免费送的体力罐头（当前完全不吃罐头只用自然体力）
```

---

### 模块 19：野外资源采集与野兽搜索 (`mod_city_ops.lua :: registerWorldGatherFlow`)

- **源文件**：[registerWorldGatherFlow](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L1606-L1902) · [野兽搜索分支](file:///home/antigravity/xxzzddxzd/hsqsl/modules/whiteout/mod_city_ops.lua#L182-L225)
- **执行流程链**：
  `前提：野外已解锁且未处于 300s 野外锁定 → 主城点右下「野外」(hud_world_btn)（遇未解锁弹窗点 X 锁 300s）→ 世界地图点左下放大镜「搜索」(world_btn_search_magnifier) → 若资源标签未露出则左滑底部资源栏 (1200,2455 → 200,2455) → 按 tracker.gatherRotation 轮换选中资源类型（煤矿 world_search_tab_coal → 铁矿 world_search_tab_iron → 木材 world_search_tab_wood）→ 点蓝色「搜索」(btn_world_search_blue) → 定位到资源矿点后点矿点卡片蓝色「采集」(btn_world_gather_blue) → 若跳转至出征页则点蓝色「出征」(btn_world_gather_deploy_blue / btn_world_march_deploy_blue) 并推进轮换计数；若所有行军队列已满（弹「行军队列已满」或点采集留在地图）则跳过退出 → 点右下「城镇」(hud_city_btn) 返回主城`

```yaml
module: world_gather
source: modules/whiteout/mod_city_ops.lua (registerWorldGatherFlow)
trigger: worldUnlocked 且未处于 _G.GM_WILDERNESS_LOCKED_UNTIL_TS 锁定 (P19)
cooldown:
  normal: 120 轮 / 180s
  on_wilderness_locked: 300s 硬锁 (同步跳过 intel)
resource_rotation: [煤矿 (coal), 铁矿 (iron), 木材 (wood)] # 未包含生肉(meat)
steps:
  - step: 1
    screen: 主城 HUD → 野外地图 (参考 Plate 18 左图)
    action: 点 hud_world_btn 切野外 → 点左下放大镜 world_btn_search_magnifier
  - step: 2
    screen: 野外搜索抽屉 (参考 Plate 18 中图)
    action: 若未见煤/铁/木标签则左滑底部栏 → 按轮换选矿 → 点蓝色「搜索」(btn_world_search_blue)
  - step: 3
    screen: 资源矿点卡片 → 出征页
    action: 点蓝色「采集」(btn_world_gather_blue) → 点蓝色「出征」(btn_world_gather_deploy_blue) → 若行军队列满则跳过
  - step: 4
    screen: 退回主城
    action: 若停留在搜索/矿点遮罩先点 (180,720) 关闭，再点右下「城镇」(hud_city_btn) 回城
exit_condition: 成功派出 1 支采集队、或所有行军队列正忙、或野外未解锁
zero_spend_guard: 绝不点击雇佣额外行军队列、绝不花钻买体力/加速；遇队列满由全局打断关窗并中止
review_notes: "" # <-- 请审阅：① 采集轮换是否需要加入「生肉」？② 单次出城是否应派满所有空闲行军队列而非只派1队？③ 野兽搜索前置等级锁是否应自动点「-」降级？
```

#### 目标按钮与界面标注图（Plate 18）

![野外地图情报与采集入口、野兽搜索前置卡点、野外未解锁300秒锁定](./assets/flows/18_world_intel_gather_lock.png)

**Plate 18 图注（`phone 1440×3200` & `mumu2 720×1280` 三联实机图）**：
- **左图（野外地图）**：**①** 灯塔情报（`hud_world_btn_intel`）· **②** 左下放大镜（`world_btn_search_magnifier`）· **③** 右下返回城镇（`hud_city_btn`）；**识** 左侧显示 `2/2` 队列均在采集中（脚本遇到队列满会干净退出不硬点）。
- **中图（野外搜索抽屉 — 主线杀野兽卡点实证）**：**①** 蓝色「搜索」（`btn_world_search_blue`）；**识** 下方资源栏供采集模块左滑选择煤/铁/木；**橙色虚框（待确认疑点）** 主线任务跳转搜「6级野兽」时，屏幕中央弹出红字提示 **「必须先击败4级的野兽!」**，当前代码仅连点 2 次「搜索」后触发 `worldSearchStuck` 退出，**不会自动点等级滑条左侧的 `-` 按钮降级去打 4 级 → 5 级野兽**！
- **右图（野外未解锁弹窗）**：低本未建灯塔前切野外会弹「野外探索」提示窗，**①** 点右上 X（`modal_wilderness_explore_close_x`）关闭并写入 **300s 野外硬锁**，避免反复白切。

#### 疑似理解偏差 / 待人工确认点
- **[中 · 野兽搜索未解锁前置等级不会自动降级]**：见 Plate 18 中图，任务要求击杀 6 级野兽时，若账号只打到 3 级，游戏强制要求先打 4 级 → 5 级才能解锁 6 级搜索。建议人工确认是否增加「检测到红字锁/搜索不跳转时点 `-` 降级搜索并击杀」的逻辑。
- **[待确认 · 采集不含「生肉」且单次仅派 1 队]**：`RESOURCE_TABS` 仅轮换 `煤/铁/木`（缺 `生肉`），且每次进野外只派 1 支队就回城，若同时有 2–3 支空闲行军队列需等待下一轮 180s 冷却才能再派第 2 队。

---

## 附：独立脚本与 `whiteout-autoloop` 参数差异速查

| 脚本入口 | 差异化参数 | 说明 |
| :--- | :--- | :--- |
| [自循环.lua](file:///home/antigravity/xxzzddxzd/hsqsl/自循环.lua) (`whiteout-autoloop`) | `maxExploreBattles=1` · `maxFreeRecruits=3` · `maxKeyRecruits=3` · `exploreDefeatCooldown=300s/200轮` · `wildernessLock=300s` · `alliance` 无红点门控 | 24 小时长期无人值守主循环 |
| [drafts/whiteout-daily/entry.lua](file:///home/antigravity/xxzzddxzd/hsqsl/drafts/whiteout-daily/entry.lua) | `modHero` 设为 `recruitOnly=true` (`maxKeyRecruits=0`)；`modExplore` 设为 `chestOnly=true` | 轻量日常串行链：只抽免费卡、只领挂机箱，不自动消耗钥匙也不推图 |
| [drafts/whiteout-auto-guide/entry.lua](file:///home/antigravity/xxzzddxzd/hsqsl/drafts/whiteout-auto-guide/entry.lua) | 无 `returnState`，建完进入 `wait_construction` 持续等待；不主动跑常规日常 | 专注新号前期纯推主线章节 |

---

## Top 14 疑似理解偏差与优化审阅总表（请直接勾选与批注）

> 请在每条前的 `[ ]` 中勾选 `[x]` 表示确认修改，并在冒号后写下您的具体期望策略：

- [ ] **#01 [P0 严重 · 英雄列表]** 中后期出现「特训营」导致底部「英雄招募」右移失配（见 **Plate 13 左图**），卡 `hero_list_wait` 5 拍退出且偶发误触发加速按钮 → *拟改*：新增右移版 `btn_hero_recruit_entry_right` 锚点并兼容双布局；同时加强 `btn_furnace_speedup_bottom_right` 非英雄页门控。**人工批注**：` `
- [ ] **#02 [P0 严重 · 学院科技研究]** `mod_research.lua` 16 个静态坐标在自动滚动后的科技树上大量点空或点中 `MAX` 节点，漏掉可研节点（见 **Plate 17 右图**）→ *拟改*：改为视觉识别未满级进度条/可研节点图标，并支持轻滑上下屏。**人工批注**：` `
- [ ] **#03 [高 · 资源不足「获取更多」]** 当前仅点右侧单箱绿色「使用」（最多 6 次）即切背包全 MAX 开箱，忽略了左侧零钻绿色批量按钮 `×54`/`×107`（见 **Plate 08 左图**）→ *拟改*：优先点击左侧绿色批量补齐钮，既零耗钻又不浪费背包安全资源箱。**人工批注**：` `
- [ ] **#04 [高 · 英雄招募钥匙策略]** Wave 49 已补银钥匙单抽 `x1`，但史诗招募 **金钥匙单抽 `x1`** 仍缺失（见 **Plate 14 右图**）；请确认日常循环是否自动花银/金钥匙，还是囤着留给活动。**人工批注**：` `
- [ ] **#05 [高 · 常规活动发光宝箱]** 常规活动仅点绿色「领取」字样按钮，无法领取「最强王国」等发光里程碑积分宝箱（见 **Plate 10 右图**），导致奖励漏领与红点常亮 → *拟改*：补充发光可领宝箱视觉识别与点击。**人工批注**：` `
- [ ] **#06 [高 · 家具抽屉退场点击点]** 退建筑抽屉点击 `(720, 340)` 在 `720×1280` 屏幕太贴近顶部 `4/16` 幸存者栏（见 **Plate 06 右图**），易误开幸存者总览 → *拟改*：下移至安全雪地区或优先使用关闭/返回。**人工批注**：` `
- [ ] **#07 [中 · 邮件 5 标签切换]** `mod_daily` 仅点 1 次「一键已读&领取」不切标签（见 **Plate 10 左图**），若游戏内仅清理当前标签则会漏领其他标签附件 → *拟改*：确认机制后补充遍历顶部红点标签。**人工批注**：` `
- [ ] **#08 [中 · 野外野兽前置等级锁]** 搜 6 级野兽弹出「必须先击败 4 级的野兽」时只会重试退出（见 **Plate 18 中图**）→ *拟改*：点 `-` 号自动降级搜并击杀解锁前置等级。**人工批注**：` `
- [ ] **#09 [中 · 全冷却待机唤醒策略]** Wave 49 已将 `v1.46.3` 的 `85s` 长待机改为 `6` 拍（~18–20s）唤醒最短冷却模块 → *待确认*：18–20s 唤醒节奏与各模块 `180~240s` 冷却秒数是否符合预期。**人工批注**：` `
- [ ] **#10 [中 · 英雄详情 720p 红点与盲跳升星]** 720p `hero_levelup_red_dot` 偶发漏检（见 **Plate 14 左图**），且仅升级红点也会盲偏移点进升星页 → *拟改*：补充 720p 升级红点兼容，升级红点消失后再判断升星。**人工批注**：` `
- [ ] **#11 [中 · 16:9 剧情「跳过」漏检]** `1440×2560` 屏幕右上「跳过 ⏭」偏高（`y≈130..245`）超出当前查找区（见 **Plate 04 左图**），只能逐句点击推进 → *拟改*：放宽 `btn_skip`/`btn_skip_snow` 的顶部搜索区域。**人工批注**：` `
- [ ] **#12 [中 · 领主指令连放与时机]** 当前单次只颁布 1 条即退出，且可能在建筑队列施工中白放「加速建造」→ *拟改*：支持一次颁布所有就绪指令，并尽量在确认队列 1 空闲前再放「加速建造」。**人工批注**：` `
- [ ] **#13 [中 · 跨屏锚点误判收紧]** 实机曾见「常规活动」误判 `modal_hire_builder_queue`，以及 `btn_chat_close_x` 在邮件/联盟页过宽命中 → *拟改*：收紧活动页门控与聊天关叉前提。**人工批注**：` `
- [ ] **#14 [低 · 扩展功能取舍]** 请确认是否需要补充：① 每日任务顶部活跃度宝箱；② VIP 每日免费宝箱；③ 竞技场主动打满 5 次免费；④ 野外采集纳入「生肉」并单次派满所有空闲行军队列；⑤ 加速道具是否保留只给大熔炉。**人工批注**：` `
