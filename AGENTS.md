# AGENTS.md — `hsqsl` (`com.gof.global` / Whiteout Survival) Project Governance

> Project-level governance rules layered on top of `gmIDE/v2/skills/system-first-script-triage/SKILL.md` (Section 0) and `gmIDE/v2/contracts/agent-roles.md`.
> These project rules refine `hsqsl` redlines and workflows and NEVER weaken the core rule that the L0 Main Session is strictly read-only on `hsqsl/`.

## 1. Main-Session Read-Only Boundary & Role Ownership

- **L0 System Architect (Main Session) is STRICTLY READ-ONLY on `hsqsl/`**:
  - L0 may inspect Lua files, `docs/module-flows.md`, telemetry, and screenshots, issue system-level directives, or request emergency stop-loss pauses.
  - L0 MUST NEVER directly edit, patch, commit, or push `hsqsl/`, nor pass hand-diagnosed Lua patches to subagents to bypass autonomous triage.
- **L1 Script Factory Supervisor (`gmide-script-supervisor`)**:
  - Exempt control-loop lead responsible for autonomous triage (`inbox.json` + `progression_report`), dispatching work to L2 specialists, promoting verified builds (`skill_promote_candidate`), and committing/pushing QA-verified `hsqsl/` changes to `origin/main`.
- **L2 Script Engineer (`gmide-script-engineer`)**:
  - Owns edits under `modules/whiteout/`, `drafts/`, `自循环.lua`, `docs/module-flows.md`, and `channel: "candidate"` builds. NEVER edits `gmIDE/v2/`.
- **L2 QA Watcher (`gmide-qa-watcher`)**:
  - Strictly read-only on `.lua` source files. Independently verifies `channel: "candidate"` builds on live devices, visually inspects lossless PNGs, archives unique forensic frames (`corpus_archive`), and resolves issues (`mumu_resolve_issue`).

## 2. Zero-Spend & Zero-Diamond Safety Redlines (`com.gof.global`)

- **P0 Hard Prohibition**: Scripts MUST NEVER tap any real-money (`US$` / cash) or diamond-spending button, including:
  - First-purchase gifts, Lv.10–25 milestone cash packs, Top-Up Center (`储值中心`), Daily Deals / Value Packs / Paid Shops.
  - Yellow diamond "Instant Finish" (`立即完成`), yellow "Buy & Use" (`购买并使用`), bottom "Auto-Fill All" (`一键补齐所有`), 2nd Construction Queue hire, Alliance Tech left diamond donate, or 0-key hero recruitment.
- **Static & Runtime Enforcement**:
  - Every modified Lua file and built package MUST pass `lua_lint_52` (`zero_spend_v1`, 0 errors / 0 warnings / 0 safety violations) and `lua_dry_run`.
  - Any accidental tap or unguarded risk toward a spend/diamond button is an automatic **CRITICAL P0** halt and immediate escalation.

## 3. Fleet Role Split & Device / Account Isolation

| Target | Device / Port | Resolution | Primary Role |
| :--- | :--- | :--- | :--- |
| `phone` | `a748e4f4` (`:19900`) | `1440×3200` (20:9 native baseline) | Primary **New-Script & New-Module Authoring Device** (lead progression account; Mode B recording & new mechanic capture). |
| `mumu1` | `127.0.0.1:16416` (`:19901`) | `1440×2560` (16:9) | **24/7 Flow Verification, Cross-Resolution QA & Continuous Self-Healing Patrol**. |
| `mumu2` | `127.0.0.1:16449` (`:19902`) | `720×1280` (0.5×) | **24/7 Low-Res Flow Verification, Cross-Resolution QA & Continuous Self-Healing Patrol**. |

- **Per-Device Mutual Exclusion**: At most ONE agent or watcher may drive a given device at any time. Manage all detached watchers exclusively via `bash v2/scripts/cloud-fleet.sh` (`start`/`pause`/`resume`/`stop`/`status`/`watchdog-start`). Pause ONLY the target device during active authoring or QA (`cloud-fleet.sh pause <target> "<reason>"`); keep healthy sibling devices patrolling `stable`.
- **Account Mutual Exclusion**: NEVER run two devices concurrently if they share the same in-game account (prevents cross-device kickout loops). Use in-game server switching rather than emulator cloning when new progression accounts are needed.

## 4. Dual-Channel Release Workflow (`candidate` → `stable`)

1. **Build to Candidate ONLY**: L2 Script Engineer MUST package changes with `skill_build_package(..., channel: "candidate")`, writing `packages/<pkg>/candidate/script.lua` without disrupting healthy 24/7 patrol devices subscribed to `stable`.
   - Keep `packages/*/candidate/` and `packages/*/.previous/` gitignored in `.gitignore`.
2. **Independent L2 QA Verification**: Independent L2 `gmide-qa-watcher` verifies `channel: "candidate"` according to `verificationTrack` (`fast_track`: offline checks + 1 targeted live cycle; `full_track`: >=2 live cycles + cross-res sibling check), visually inspects lossless PNGs (confirming 0 diamond/cash spend), archives unique forensic PNGs, and calls `mumu_resolve_issue` with `verifiedRunId`.
3. **Atomic Promotion & Commit**: Only after independent L2 QA sign-off does L1 Supervisor run `skill_promote_candidate(packageDir, verifiedRunId)` (preserving `.previous/` rollback), resume paused target(s), and commit/push verified `hsqsl/` changes to `origin/main`.
4. **Top-Level Entry Sync**: Keep `自循环.lua` byte-identical to `drafts/whiteout-autoloop/自循环.lua` (and synced with `drafts/whiteout-autoloop/entry.lua` version metadata).

## 5. Anchor, Telemetry & Documentation Rules

- **Deterministic Lossless Anchors (`modules/whiteout/common_anchors.lua`)**:
  - Never hand-guess hex colors. Every anchor MUST be extracted via `anchor_extract` from a lossless `projection` PNG, declare explicit `capture` and 9-zone `attach` (plus `strictRegion` where needed for 16:9 / 0.5× safety), and pass two-tier `anchor_batch_verify` (Tier 1 exploratory `maxImages: 60–80`; Tier 2 single full-corpus lock before packaging). No ad-hoc Python PNG scanners.
  - All Lua code MUST be strictly Lua 5.2.4 compatible and use `gmRuntime v2.6.0` primitives (`rt.persist`, `rt.commitSpend` / Economy Policy Gate, `rt.checkpoint`, `rt.beginCritical`/`endCritical`, structured `[GM_TRACE]` telemetry).
- **Telemetry & Progression Hygiene**:
  - Preserve structured `[GM_TRACE]` events and module yield/backoff counters so `gm-tool --progression-report`, `gm-tool --fleet-status`, and `PROGRESSION_BOTTLENECK` soft tickets remain accurate.
  - Monitor/inbox state lives in `gmIDE/v2/workspace/monitor/<target>/` (never committed into `hsqsl/`).
- **`docs/module-flows.md` Sync Requirement**:
  - Any behavioral change to module routing, priority, cooldowns, anchor flow, or newly added modules MUST update `docs/module-flows.md` (and `README.md` version/summary when releasing a new version) in the same verified commit so human-readable flow docs remain authoritative.
