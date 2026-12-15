-- modules/whiteout/locales/en/anchors.lua
-- English (`en`) declarative anchor overlays for Whiteout Survival (`com.gof.global`).
-- Wave 86 (`v1.50.121`):
--   - Text-bearing P0 zero-spend guards use semantic `textKey` coverage (never fabricated hex!)
--     until the corresponding late-game English modal is captured live on an English account.
--   - Live-captured English Chapter 1 / early city anchors use deterministic `anchor_extract`
--     pixels verified via `anchor_batch_verify` (0% FP across Golden Corpus).
-- Unspecified fields (`attach`, `capture`, `similarity`, `minScore`, `localeScope`, `spendGuard`)
-- are shallow-inherited from `modules/whiteout/common_anchors.lua` by `gmRuntime`.

return {
    -- ==================== P0 Zero-Spend Text-Bearing Guards (Semantic textKey) ====================
    -- Pending live English unlock on Chapter-1 mumu3 (ZERO fabricated hex colors!):
    btn_diamond_instant_yellow = {
        textKey = "guard.btn_diamond_instant_yellow",
    },
    modal_promo_harvest_blessing_x = {
        textKey = "guard.modal_promo_harvest_blessing_x",
    },
    modal_cash_shop_header = {
        textKey = "guard.modal_cash_shop_header",
    },
    modal_first_topup_banner = {
        textKey = "guard.modal_first_topup_banner",
    },
    alliance_shop_screen_header = {
        textKey = "guard.alliance_shop_screen_header",
    },
    alliance_shop_screen_header_16x9 = {
        textKey = "guard.alliance_shop_screen_header_16x9",
    },
    alliance_shop_confirm_header = {
        textKey = "guard.alliance_shop_confirm_header",
    },
    hazard_turntable_paid_spin_yellow = {
        textKey = "guard.hazard_turntable_paid_spin_yellow",
    },
    modal_speedup_header = {
        textKey = "guard.modal_speedup_header",
    },
    -- Wave 56.138 (Ops Wave 103 / mumu3:ISS-1c989788 P0): Hardened EN `Obtain more` header extracted via
    -- anchor_extract from lossless golden_corpus/locales/en/720x1280/modal_obtain_more_gold_key/forensic_2178bf88ff.png
    -- (16 points, ALL localGradient==0: inter-word blue gap `(368,140)`, far-left header bar `(-233,12)`, left/right
    -- outer-width text-midline blue margins `(-104,7)/(-115,16)/(+88,14)/(+99,16)` rejecting wider titles like
    -- `Chapter Missions` / `Growth Missions` / `Bonus Overview`, sentence-case blue guards above lowercase `m`/`o`
    -- `(+19,-4)/(+45,-4)` vs tall capital `O` `(-91,-2)`, plus 8 pure-white `0xFFFFFF` glyph interiors across
    -- `O/b/t/a/i/m/o/e`; capture={720,1280}, attach="center", strictRegion=true, region={320,124,416,200} covers
    -- 1-tab/multi-tab across 720p/16:9/20:9 while excluding higher Missions headers at y=107..113;
    -- Tier-2 full-corpus 382-PNG lock across 720p/16:9/20:9 + EN/ZH: 1/1 TP score=1.00 @(368,140), 0/381 FP 0.00%).
    modal_get_more_header = {
        textKey = "guard.modal_get_more_header",
        mainColor = "0x6288C2",
        offsets = "-233|12|0x6288C2,-104|7|0x6288C2,-115|16|0x6288C2,88|14|0x6288C2,99|16|0x6288C2,19|-4|0x6288C2,45|-4|0x6288C2,-91|-2|0xFFFFFF,-91|6|0xFFFFFF,-77|2|0xFFFFFF,-52|9|0xFFFFFF,-32|7|0xFFFFFF,19|9|0xFFFFFF,45|9|0xFFFFFF,73|2|0xFFFFFF",
        region = { 320, 124, 416, 200 },
        similarity = 91,
        minScore = 0.96,
        fallback = false,
        strictRegion = true,
        tapOffset = { 0, 0 },
        capture = { 720, 1280 },
        attach = "center",
    },

    -- ==================== Live-Verified English Pixel Overrides (720x1280 mumu3) ====================
    -- Extracted via anchor_extract from golden_corpus/locales/en/720x1280/ch1_intro_dialogue/explore_9be0f99847.png
    -- English top-right `Skip ▶|` cutscene button (1/1 TP score=1.00, 0/79 FP across Golden Corpus).
    btn_skip = {
        mainColor = "0x173981",
        offsets = "23|16|0xFFFFFF,-46|37|0x434B8A,-35|-5|0x233D83,46|0|0x173981,-12|32|0x444C8A,23|-5|0x173981,46|37|0x444B8B,12|37|0x444C8A",
        region = { 552, 50, 712, 140 },
        similarity = 91,
        minScore = 0.96,
        fallback = false,
        strictRegion = true,
        tapOffset = { 0, 16 },
        capture = { 720, 1280 },
        attach = "top_right",
    },
    -- Extracted via anchor_extract from golden_corpus/locales/en/720x1280/ch1_cookhouse_build_sheet/explore_44d2591135.png
    -- English building sheet blue `Back` button (Tier-2 full-corpus locked: 1/1 TP score=1.00, 0/152 FP across 153 Golden Corpus PNGs).
    btn_panel_back = {
        mainColor = "0x4FA5FC",
        offsets = "-63|35|0x2E5192,-16|12|0xFEFEFE,63|-11|0x426CB0,32|29|0x469EF9,-63|0|0x4FA5FC,63|24|0x4FA5FC,32|0|0x4FA5FC,-47|18|0x4FA5FC,-32|0|0x4FA5FC",
        region = { 504, 486, 712, 582 },
        similarity = 91,
        minScore = 0.96,
        fallback = false,
        strictRegion = true,
        tapOffset = { 0, 12 },
        capture = { 720, 1280 },
        attach = "bottom_right",
    },
    -- Cross-frame extracted via anchor_extract across 3 English Skip cutscenes (sunset, snow, black):
    -- explore_9be0f99847.png + issue_5fe3c40817.png + explore_9785543510.png (3/3 TP score=1.00, 0/77 FP).
    btn_skip_snow = {
        mainColor = "0x1F3B7F",
        offsets = "46|16|0xFFFFFF,23|27|0xFDFDFE,-12|16|0xFEFEFE,46|11|0xFFFFFF,46|21|0xFFFFFF,23|16|0xFEFEFE,23|21|0xFDFDFE,35|21|0x8A93B5",
        region = { 552, 50, 712, 140 },
        similarity = 88,
        minScore = 0.95,
        fallback = false,
        strictRegion = true,
        tapOffset = { 23, 16 },
        capture = { 720, 1280 },
        attach = "top_right",
    },
    -- Extracted via anchor_extract from golden_corpus/locales/en/720x1280/ch1_chapter_missions_modal/explore_96141add95.png
    -- English `Chapter Missions` modal blue header bar (1/1 TP score=1.00, 0/79 FP across Golden Corpus).
    chapter_header_title = {
        mainColor = "0x6288C2",
        offsets = "100|-17|0xFFFFFF,-100|-31|0x5375A7,-50|-4|0x45628F,50|-31|0x6288C2,-25|-31|0x6288C2,50|5|0x6288C2,-100|5|0x6288C2,-25|5|0x6288C2",
        region = { 204, 86, 516, 168 },
        similarity = 91,
        minScore = 0.96,
        fallback = false,
        strictRegion = true,
        tapOffset = { 0, -13 },
        capture = { 720, 1280 },
        attach = "center",
    },
    -- Extracted via anchor_extract from golden_corpus/locales/en/720x1280/ch1_chapter_missions_modal/explore_96141add95.png
    -- English Chapter Missions golden-rimmed green `Claim All` CTA (1/1 TP score=1.00, 0/79 FP across Golden Corpus).
    btn_claim_all_green = {
        mainColor = "0x25B756",
        offsets = "-41|18|0xFEFEFE,54|37|0x548D2B,54|-13|0x31B756,14|31|0x25B756,41|31|0x19A23F,-54|-7|0x25B756,27|-7|0x25B756,-27|-7|0x25B756",
        region = { 504, 960, 688, 1060 },
        similarity = 91,
        minScore = 0.96,
        fallback = false,
        strictRegion = true,
        tapOffset = { 0, 12 },
        capture = { 720, 1280 },
        attach = "center",
    },

    -- Wave 56.133 (Ops Wave 98 / mumu3:ISS-0089af36): Extracted via anchor_extract from wave98_06_heroes_list_clean.png
    -- + wave98_03b_heroes_list.png (720x1280 EN) with negative discrimination against Explore Hub, Survivors Arrived, and
    -- Hero Detail: centered bottom blue `Recruit Hero` button on Heroes List navy canvas (2/2 EN TP + 3/3 zh-Hans Hero List
    -- TP, 0/686 non-hero FP across 691 corpus PNGs; works with or without red dot!).
    btn_hero_recruit_entry = {
        mainColor = "0x4FA5FC",
        offsets = "-135|22|0x003161,68|-22|0xFEFEFE,-68|-66|0x053584,135|11|0x429CF8,-68|0|0x4FA5FC,0|-55|0x4FA5FC,135|-66|0x053584,-135|-66|0x053584,-135|-22|0x4FA5FC",
        region = { 154, 1136, 566, 1279 },
        similarity = 91,
        minScore = 0.96,
        fallback = false,
        strictRegion = true,
        tapOffset = { 0, -23 },
        capture = { 720, 1280 },
        attach = "bottom",
    },

    -- ==================== Wave 89 Localized Intel Guard (Semantic textKey) ====================
    -- Pending live English late-game March Formation capture (ZERO fabricated hex colors; universal Layer-2
    -- cross-slice repeat-pin circuit breaker in mod_intel.lua protects all locales deterministically!).
    march_uncertain_win_chance_white = {
        textKey = "intel.march_uncertain_win_chance",
    },
}
