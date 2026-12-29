# Re-running the model-role allocation

*In `research/`. Bare filenames such as `model-roles.yml` and `README.md` refer to the repo root,
one level up; the file map at the bottom gives explicit paths.*

This repo holds a **snapshot**, not a fixed answer. Subscriptions change, model lineups
change, workload mix changes — re-derive the allocation instead of copying `model-roles.yml`
blind once any of those have moved.

## Staleness check (do this first, before importing or updating anything)

`model-roles.yml` and `README.md` each carry a `Generated: YYYY-MM-DD · Snapshot version: N`
line. Before importing this config on a machine, or before treating it as current:

1. Compare that date to today. **Older than ~4-6 weeks → treat as stale.**
2. Regardless of date, treat it as stale **immediately** if: any subscription/plan changed,
   a provider was added or dropped, or the model catalog (`omp models`) looks meaningfully
   different from what's referenced in `model-roles.yml`.
3. If stale by either rule: **don't import as-is.** Tell me it looks stale and ask the
   subscription checklist below before applying anything. If it's still current, say so and
   proceed.
4. Whenever you do re-derive and update the files, bump `Snapshot version` by 1 and set
   `Generated` to today's date, in both `model-roles.yml` and `README.md`.

   **Planning-only exemption:** researching alternative subscriptions or generating
   an opt-in overlay without applying it is not a new live snapshot. Do not bump the
   root snapshot, rewrite current-setup claims, change existing auth, or run the
   apply/commit/push workflow for that work. See [SUBSCRIPTION-MIXES.md](SUBSCRIPTION-MIXES.md)
   for sourced four-provider SKUs and an isolated API-auth alternative. For selection
   behavior, follow [../instructions/SELECT-MODEL-MIX.md](../instructions/SELECT-MODEL-MIX.md)
   as the single instruction contract. Ask OMP for a preview with exact plans,
   workload, and budget; no root/config/auth changes or Fable requests. Offline
   reading sends no request, while asking OMP may consume its existing model allowance.

## One-shot preview request (paste into a fresh OMP session)

```text
Read instructions/SELECT-MODEL-MIX.md from this local clone and follow it.
Preview a full allocation, including the complete proposed overlay, without changing
files, config, agents, auth, subscriptions, or billing. My exact plans are:
[provider, product, tier, trial status, price, and authorized OMP/API route for each].
My workload is: [implementation/planning/architecture/research/vision volume and
concurrent machines]. My budget is: [subscription ceiling, separately funded API
budget, included-credit status, and no-spend/top-up constraints]. Inspect current
state, usage, and catalog read-only if available; ask only for material missing
information. Show all 15 roles, ordered fallbacks, agent bindings, rationale,
provenance/independence limits, and entitlement/budget caveats. If these are future
plans, complete the conditional preview and list unmet access/funding prerequisites
instead of silently reverting to today's setup. Compare Fable 5.1 with Opus 5.5
separately for plan and architect using web research only; do not send Fable or
additional selected-model probes/trial requests or claim unobserved performance/access.
```

Replace the bracketed descriptions with your facts; this is an ordinary request,
not a new command language. Preview is the default, and the existing optional
profile is not installed by asking. Using OMP can consume the currently selected
model's allowance. Applying an allocation is a separate, explicitly authorized
operation; the import/update steps below are not permission to apply a preview.

For the four-provider preview, the
[2026-10-08 web evaluation](FABLE-EVALUATION.md) retains **Opus 5.5 provisionally
for both plan and architect in the Anthropic-heavy alternative**. Fable 5.1 remains
a credible conditional choice: independent rubric/correctness counterevidence
prevents a universal Opus-winner claim, and no controlled direct OMP plan/read-only
architect head-to-head was found in the reviewed sources. Follow instruction step 5
for separate role criteria, effort tuning, and reversal/access/budget conditions.
Historical local Fable timing/depletion metrics are withdrawn because the requests
fell back to OpenAI; do not reuse them or demand unavailable Fable tests now.
This decision changes neither the live setup (v38) nor the run-only profile copy.

## Methodology

1. **Read current state first.**
   - `omp config get modelRoles --json` / `omp config get retry.fallbackChains --json` — what's live now.
   - `omp usage` — which providers are actually authenticated, and real quota pressure (5h/7d/weekly/daily windows, % used). This is ground truth; the model catalog (`omp models`) just shows what's technically reachable, not what's affordable.
   - **No `omp usage` meter for `mistral`, `openrouter`, or `typesafe`.** Plan/API keys without a quota report never appear there, and `retry.usageAwareFallback` excludes them. Check the console instead: Mistral at https://console.mistral.ai/codestral/cli ("View organization usage") and https://admin.mistral.ai/subscription; OpenRouter's credit balance in its dashboard (`/api/v1/credits`); TypeSafe's prepaid credit at console.typesafe.ai (Billing). Treat them as bounded, unmetered pools: Mistral as error-driven fallback hops plus the owner-chosen v38 `default` primary, TypeSafe (v37.1 `judge` primary, API key stored via `/login typesafe`) and OpenRouter (`judge` fallbacks only) as separately funded native judgment routes; see [MISTRAL-EVALUATION.md](MISTRAL-EVALUATION.md).
   - `omp models <provider>` for each authenticated provider — current model lineup, since names/tiers shift release to release (e.g. a vendor's "flagship/balanced/fast" naming ladder).
   - **Read observed usage before benchmarking.** Per machine (each `~/.omp/stats.db` is local): the `omp stats` dashboard (Models page, `range=all`; `omp stats --port 39517`, then `http://127.0.0.1:39517/#/models?range=all`) and `python3 ../scripts/role-fit-stats.py --since <date>`, which adds the role x model cut the dashboard lacks. Benchmark only roles with no usage data or a contested verdict. Method and 2026-12-07 Omarchy results: [USAGE-STATS-ROLE-FIT-2026-12-07.md](USAGE-STATS-ROLE-FIT-2026-12-07.md). Published-benchmark input: the model picker's `Int` column and Frontier chart (omp row `int` in `~/.omp/agent/models.db`, from Stencil's shared catalog, almost certainly the Artificial Analysis Intelligence Index [INFERENCE]; one general index per model, top-effort, scale drifts between catalog refreshes, so compare one snapshot only and never use it as a role-specific check); table and reproduce commands in the same doc.

2. **Resolve the subscription checklist below.** Use facts supplied in the request
   and read-only state; ask only for material missing information. Don't assume the
   mix from last time still holds.

3. **Classify roles by volume and cost-per-call, not by "which is best":**
   - `default` — highest volume, fires every turn. Needs the model best suited to the *actual* workload mix (see below), on a pool that can sustain constant use.
   - `task`/`smol` — high volume (subagent dispatch, background classification). Route to whichever pool has real headroom. `smol` also executes implementation after an opted-in prewalk, so do not evaluate it only on trivial/background work.
   - `slow`/`plan` — measure actual use, not assumed low frequency. `slow` may drive a whole difficult task or the opening of a prewalk; `/plan` remains useful when approval before implementation is required.
   - `architect` — no role since v36; the architect agent binds `@slow` (Opus 5.5 primary). The owner uses it frequently for technical reviews, not only rare RFCs. It shares Opus with `plan`; different role names are not independent model evidence. Use a distinct model deliberately when that matters.
   - `commit`, and any other rarely-invoked role — the safe place to actually exercise a login you're barely using (e.g. a cheap/bundled AI subscription with small credits), since low frequency ≈ low risk to a small pool.
   - `advisor` — if enabled, roughly **doubles** whatever pool it shares with `default` (it reviews every turn). Prefer a free/separate pool for it so enabling it later doesn't create new pressure on your scarcest account.
   - `vision` — occasional, multimodal. Free/generous pools are usually fine here.

4. **Match model *character* to workload, not just benchmark score.** If any of the workload is non-coding (writing for humans, research synthesis, business/creative output), check whether a provider's coding-branded product/API (e.g. an OpenAI "Codex"-specific endpoint, an agentic dev-tool mode) is known to skew toward technical/terse output outside of software tasks — that's a real, sourced effect, not just benchmark noise. Keep `default` (and anything that produces reader-facing prose) on whichever model is credibly rated for natural, plain-language writing.

5. **Prefer free/bundled multi-model proxies as pressure release, not as your primary daily driver** — they're usually one point-version behind flagship and can have volatile preview-tier quotas. Good for: `advisor`, fallback tiers, low-stakes roles. Risky as: the *primary* `default` model. Worked example: v37's fallback-only Mistral hops (five as of v37.2) ([MISTRAL-EVALUATION.md](MISTRAL-EVALUATION.md)). **Owner exception (v38, 2026-11-03):** the owner chose `mistral/zai-glm-5-3` as the `default` primary (measured faster than the former Gemini default; keeps the default off the Claude Max pool; see [DEFAULT-ROLE-EVALUATION.md](DEFAULT-ROLE-EVALUATION.md)). Do not propose this unprompted; it is acceptable only with a fallback chain to non-Mistral models including a 1M-context model (v38: Gemini 3.8 Flash -> Sonnet 5.5), pay-as-you-go off so exhaustion (HTTP 402) fails over, and the text-only image limitation accepted.

6. **Every fallback chain entry should be a different provider than its primary** (and ideally different from the other fallback tiers too) — the point of a fallback chain is surviving one provider's outage/quota exhaustion, which a same-provider fallback doesn't protect against.

7. **Remember quota is usually account-level, not per-machine.** If this config runs on N machines concurrently, model load on any shared-login pool as N×, not 1×.

   Account for repeated reading, cached input, output, and thinking over the whole
   task rather than multiplying nominal per-call prices. Catalog API prices are
   not subscription-quota conversion factors. Avoid planner → executor handoffs
   solely as an assumed cost optimization; trial same-session prewalk instead.
   Keep independent subagents/reviews where isolation earns their context cost.

   v40 (2026-11-11, owner decision) imports one shared configuration with
   `extendedContext: false` on every machine, reversing the v29 "on everywhere"
   policy. Off only shrinks models that declare an extended window (Codex Sol/Luna,
   Haiku); 1M-window models such as GLM-5.3 need a per-model
   `compaction.modelThresholds` trigger instead (see `OWNER-NOTES.md`'s extended-context
   section). Compare quota over a full reset cycle, compaction frequency, lost
   constraints, and rework before changing either.

8. **Cap evaluation burn on live meters.** Read `omp usage` before a benchmark; stop when any
   meter a live chain depends on has moved 20 points, or run on an account no chain uses.
   Record before/after readings in the evaluation. (The 2026-11-10 review benchmark took
   Argon from 2.5% to 91.4%, leaving `critical` without its first fallback for that week.)

9. **Only after explicit authorization to update the live setup: apply, verify, ship.**
   ```bash
   omp config set modelRoles '{...}'
   omp config set retry.fallbackChains '{...}'
   omp config get modelRoles --json   # verify
   omp config get retry.fallbackChains --json   # verify
   ```
   Update `model-roles.yml`, `CHANGELOG.md`, `README.md`, and (for dated evidence) `OWNER-NOTES.md` in this repo to match exactly what's live, run
   `scripts/check-live.sh` on every machine (all `OK`), commit, push. Then update the GitHub repository
   description so it names the new snapshot version and still matches the README (role count, logins):
   `gh repo edit --description "..."`, checked with `gh repo view --json description`. The description is
   GitHub metadata, not a file, so a push alone leaves it stale (it said v40 until v42).

## Subscription checklist (ask only for material missing facts)

- **Per provider you have a login for**: exact plan/tier and price? (e.g. Anthropic Free / Pro $20 / Max 5x $100 / Max 20x $200 / Team; OpenAI Free / Plus $20 / Pro $100 / Pro $200 / Team; Google — which product and tier, storage-plan vs AI-specific subscription vs a free preview program; xAI — bundled-with-social-app tier vs standalone SuperGrok Lite/Standard/Heavy; Mistral — which plan, and which key: a `/login mistral` plan key bills the plan's monthly Mistral Vibe budget, a console-created key bills pay-as-you-go/Free; TypeSafe — prepaid credit balance behind the `/login typesafe` API key (v37.1 uses it only as the `judge` primary); OpenRouter — prepaid credit balance (v37.1 uses it only for `judge` fallbacks); any others: Groq, DeepSeek, Perplexity, local models via Ollama/LM Studio/llama.cpp?)
- **Providers with no `omp usage` meter** (Mistral, OpenRouter, TypeSafe): where do you check the remaining allowance or credit, and what happens at exhaustion? (Mistral plan key: monthly reset, HTTP 402 `billing_vibe_budget_exhausted`; `judge` route: TypeSafe and OpenRouter are separately funded prepaid balances; judgments and `find` fail rather than degrade only if every native in the chain fails.) Do other tools share the same budget (e.g. the Mistral Vibe CLI)?
- **Anything added or dropped** since the last pass?
- **Has the workload mix changed?** More/less pure coding vs. research-and-writing vs. design/vision work? New repos with different characteristics (e.g. much heavier subagent/parallel-task usage, or a lot more image/design review)?
- **Any role currently causing pain** — hitting rate limits, feels slow, tone/output quality feels off for what it's used for?
- **Budget constraint still "no new spend,"** or open to upgrading one specific tier now?
- **Any provider to avoid or deprioritize** (privacy, cost-control, reliability complaints)?
- **Multiple machines active concurrently**, or mostly one-at-a-time? (Changes how aggressively to treat shared quota as scarce.)

## Files in this repo

The importable overlay and README are at the root. Selection instructions live in
`instructions/`; source research and rationale live in `research/` (this folder).

Root — the importable config:
- `../model-roles.yml` — model roles, agent bindings, retry policies/chains, cycle order, compaction thresholds, `extendedContext: false`, `defaultThinkingLevel`, and `update.auto: false`. Merge all supplied keys into `config.yml`; `omp --config ./model-roles.yml` applies a run-only overlay, not a persistent install. Check a machine with `../scripts/check-live.sh`.
- `../CHANGELOG.md` — per-version history and rationale (moved out of the YAML header in v40).
- `../README.md` — the compact entry point: per-role reasoning for the built-in roles, swaps by login,
  judge routes, optional custom roles, install/verify, and instructions another user's OMP can follow.
- `../OWNER-NOTES.md` — the owner's dated evidence moved out of the README on 2026-11-13: capacity/meter
  table, incident notes, Mistral EDU billing, extended-context analysis, Haiku and Antigravity notes,
  and the daily workflow.
- No `models.yml` overlay ships: the former `models-overlay.yml` (an OpenRouter Gemini 3.8 Flash
  `maxTokens` override no role or chain used) was removed in v40. Check whether a newly-added
  fallback model needs a `models.yml` override before assuming `model-roles.yml` is a complete import.

Optional planning instructions:
- `../instructions/SELECT-MODEL-MIX.md` — the single behavior contract for OMP to
  preview a subscription/workload/budget-aware allocation; not a standalone program.
  A run-only overlay (`--config`) is not authentication isolation: follow the notes' API-credit,
  isolated-profile, provider-permission, and Console spending prerequisites before any run.

`research/` — methodology and point-in-time investigations:
- `RESEARCH-PLAYBOOK.md` — this file.
- `SUBSCRIPTION-MIXES.md` — 2026-10-08 major OpenAI/Anthropic/Google/SpaceX-xAI-X SKUs,
  sourced prices and missing-price caveats, recommended paying-tier mixes, instruction
  usage, historical (pre-v36) 17-role Anthropic-heavy map, and safe API-auth/budget prerequisites.
- `GEMINI-QUOTA-OPTIONS.md` — point-in-time investigation into Gemini/Antigravity quota burnout
  options; superseded in part by later `vision` decisions (v31 onward) and the v36 designer removal — see its own
  addendum before treating its recommendation as current.
- `META-MUSE-EVALUATION.md` — point-in-time evaluation of the `meta` provider (Muse Spark 1.2 /
  1.2-contributor), 2026-08-25. Research-only, no local benchmark. Conclusion: not adopted in any
  role; the Contributor tier's discount is paid for with permission to train on submitted prompts
  and completions, and a plain API key is excluded from `usageAwareFallback`. Read it before
  re-litigating "should we add the cheap Meta model somewhere".
- `MISTRAL-EVALUATION.md` — 2026-11-03 · v37/v37.1: Mistral EDU (student Pro) plan and the judge-role regression. Plan/billing facts (plan key bills the monthly Mistral Vibe budget; no `omp usage` meter; exhaustion = HTTP 402), model inventory and OMP catalog gaps, Artificial Analysis comparison, live OMP probe matrix, the four fallback-only GLM hops adopted (`smol`/`tiny` GLM-5.3 Flash, `task`/`review` GLM-5.3; plus the v37.2 `vision` Large 4 hop) and what was not adopted, plus the judge fix (v36's TypeSafe primary had no credential; v37 moved to OpenRouter Jev natives; v37.1 after the TypeSafe login runs direct `typesafe/jev-1.14.0` with OpenRouter Jev and Liquid d1.1 as fallbacks, failover chain walk verified) and revert steps. Read it before adding another Mistral model or changing `judge`.
- `DEFAULT-ROLE-EVALUATION.md` — 2026-11-03 · v38: the `default` role decision. Usage forensics (how long sessions stay on the default, context sizes), live OMP latency/tool-task probes, benchmarks, Mistral repricing against the corrected $150/mo Vibe Code allowance, options considered, and the owner's choice of `mistral/zai-glm-5-3` primary with a Gemini 3.8 Flash -> Sonnet 5.5 chain, plus the text-only image limitation and revert path. Read it before changing the `default` primary or chain.
- `TASK-ROLE-EVALUATION.md` — 2026-11-03: evaluation of the `task` role (subagent default): Sonnet 5.5 (current) vs GLM-5.3 (`mistral/zai-glm-5-3`) vs Gemini 3.8 Flash (`google-antigravity/gemini-3.8-flash`). Workload mix and repricing, synthetic hidden-test benchmark, real past-task replays, GLM subagent integration, research/verification quality, and the Google meter model. Owner decision 2026-11-03: keep Sonnet 5.5; `model-roles.yml` unchanged. Read it before changing the `task` primary or chain.
- `MISTRAL-LINEUP-BENCHMARK.md` — 2026-11-10: the latest canonical Mistral-hosted models (Large 4, GLM-5.3 / Flash, DeepSeek V4.1 Flash, Medium 3.5, Small 4, Codestral, Ministral, OCR 4.1, Voxtral), what each is for, raw-API TTFT/decode speed, and coding/tool/reasoning/vision/OCR/FIM tests; no image-generation endpoint. Plus the 2026-11-10 fleet audit (omarchy + Lubuntu sessions and meters) with Opus and Sol reviews of the proposed fallback edits. Recommendations recorded, not applied.
- `REVIEW-ROLE-EVALUATION.md` — 2026-11-10: should `review`/`critical`/`default` use Gemini 4 Argon instead of Sol 6.1? Contamination-free benchmark on 11 real regressing PRs (diff-only and repo modes, blind Opus grading), Argon weekly-meter cost per review, and the decision to keep Sol. Also records omp's disputed Codex meter tripping the usage preflight, and omp 18.18.6 dropping `google-antigravity` on omarchy (`update.auto: true`). Read it before moving `review` or `critical`.
- `HYDROGEN-EVALUATION.md` — 2026-11-13 · v42: should Gemini 4 Hydrogen replace Gemini 3.8 Flash / 3.5 Flash-Lite in the Google fallback hops? Online comparison (Artificial Analysis, Terminal-Bench, vendor and HN evidence), OMP retest on omp 18.20.0 (n=5 per cell, fresh dirs, bare ids under `auto`: Hydrogen high 21.2 s / 6 turns vs 3.8 Flash 62.5 s / 13 turns), the `:minimal`/`:off` HTTP 400 silent-fallback hazard, the 45-day retirement-notice risk, and the Mistral 402 incident found during the retest. Owner decision: Hydrogen in `default`, `task`, and `smol` hops only; `vision`/`advisor` stay on 3.8 Flash. Read it before touching a Hydrogen hop or adding a thinking suffix to one.
- `MODEL-REFRESH-2026-11-19.md` — 2026-11-19 · v45: catalog refresh after omp 19.0.0. Per-model newer-version verdicts (only `gpt-6.2-sol` and `liquid/d1.2` upgraded; `security` hop stays on Sol 6.1 for 6.2's tighter cyber safeguards), Artificial Analysis Coding-Agent-Index regression flag, Liquid d1.1/d1.2/d1.2-ultra routing probe, why Astra/Mythos 5.2 are not adopted, and the repeated Mistral 402. Read it before swapping a Sol hop or the judge's last-resort hop.
- `MODEL-REFRESH-2026-12-07.md` — 2026-12-07 · research only, no snapshot change: refresh after omp 19.4.8. `mistral/zai-glm-5-4` exists but returns 403 `api_key_scope_not_allowed` on the vibe-scope key, also after a fresh `/login mistral` (all `default` turns would fall to Sonnet); other GLM-5.4 routes (second Mistral provider on a console key, OpenRouter, Z.ai plan); GLM-5.3 re-probe (6.3 s, 580 ms TTFT, 99.9% cache at 30k/103k); default-role forensics on Lubuntu (launch pad, 7% of turns; Vibe allowance exhausted 11-12/13 to 11-30) with `../scripts/default-usage.py` to repeat them on Omarchy and the Mac; Anthropic meter weekly peaks; `gpt-6.1-terra` as an optional hop; the open default options. Read it before swapping any `zai-glm-5-3` entry or changing the default.
- `MODEL-REFRESH-2026-12-29.md` — 2026-12-29 · v47: Anthropic/OpenAI refresh on omp 19.8.14. Sonnet/Opus 5.5 -> 5.6; `gpt-6-luna` kept (`gpt-5.6-luna` is the older line, tried and reverted); Haiku 5.5, Fable 5.2, Sol 6.2/6.1 already newest. Entitlement probes (Omarchy for OpenAI, Lubuntu for Anthropic), secondary-source regression caveats, expired Omarchy Anthropic login, and revert notes. Read it before touching an Anthropic or Luna entry.
- `TERRA-MISTRAL5-EVALUATION-2026-12-29.md` — 2026-12-29 · v48: GPT-6.1 Terra replaces Luna in `smol` only; OMP bug-fix probes of Terra, Mistral 5 Flash/Nano, GLM-5.3 and GLM-5.3 Flash; Terra-first order and Mistral 5 hops evaluated but not applied (Public Preview data terms). Read it before changing the `smol` chain or adding a Mistral 5 model.
- `MISTRAL5-VISION-2026-12-29.md` — 2026-12-29 · v49: Mistral 5 Flash vs Large 4 on seven scored screenshots, a forced-compaction check on Flash, the owner's acceptance of preview data terms, and the revert steps. Read it before changing a Mistral 5 or `vision` hop.
- `USAGE-STATS-ROLE-FIT-2026-12-07.md` — 2026-12-07 · research only, no snapshot change: which model served which role on Omarchy (2026-11-03..12-07), from omp's `stats.db` plus transcript attribution, with `../scripts/role-fit-stats.py` to repeat it per machine. What the `omp stats` dashboard and Tern show (Models request-share chart, 24h-only CLI, no model x role cut), volume by role, a role-fit table for all 15 roles and the agent bindings (10 supported, `default` not evaluable because GLM-5.3 was unavailable 11-13..~12-04 per the owner, 4 no data), edit-error quality table (Sonnet subagents 22% vs Opus 15%; GLM-5.3 29%, n=86), cost and load, never-used chain entries, and candidate changes for the owner (none applied). Also: the Opus-elevation verdict (owner manual switches of `task` workers: 58 unique transcript runs, 59 of 525 by the stats.db script, no evidence of better outcomes, about $516-624 premium, keep `task` on Sonnet); the model picker `Int` and Frontier chart source (omp `int` from Stencil's catalog, AA-derived [INFERENCE]) with an Int and blended-$/M table for configured models and candidates; and a recommended second `critical` fallback hop (`anthropic/claude-fable-5-2` after grok-4.7; not applied, needs v46 and owner approval) with the PR-review-harness root cause. Read it before benchmarking a role that already has usage data.
- `FINAL-RECOMMENDATIONS-2026-12-07.md` — 2026-12-07 · research only, not applied: the closing fleet-wide role verdict (Mac, Lubuntu, Omarchy measured with the same scripts after syncing each `stats.db`). GLM-5.3 worked from 12-01 and is still left within seconds in about 80% of sessions; GLM-5.4 still 403; pooled task edit error Opus 15.9% vs Sonnet 20.9%, driven by Omarchy; the 11-27 fleet-wide outage. Recommends `default` -> Opus 5.5 (chain Sol 6.2 -> Grok 4.7 -> GLM-5.3), `cycleOrder` `[default, smol, sage]`, `critical` hop 2 Fable 5.2 with an `agents/critical.md` same-provider flag, `task` kept on Sonnet without sweeps, everything else kept; includes the v46 overlay delta and revert. Read it before applying v46.
- `ARCHITECT-CRITICAL-AGENTS.md` — original dispatch investigation, with a v29 addendum for the review-oriented architect and its verification.
- `FABLE-EVALUATION.md` — 2026-10-08 web-only Fable 5.1 versus Opus 5.5 comparison for plan and architect: official/independent evidence, correctness counterevidence, effort/cost/latency limits, provisional Opus defaults, and conditional Fable reversal/access criteria. Historical local Fable speed/depletion claims are withdrawn after OpenAI fallback invalidated their model identity.
- `THINKING-PARTNER-ROLE.md` — 2026-09-04 · v19: architecture, multi-agent debate (Architect vs Slow), and allocation for the `sage` Thinking Partner role, defusing the Anthropic 429 credits_required failure mode on Fable.
- `SAGE-CREATIVE-INSTRUCTIONS.md` — 2026-09-04 · v19.1: cognitive divergence operators, anti-slop defect catalogs, and subtractive taste architecture for `sage` (Thinking Partner), adapted from Anshu Chimala's Apple R&D AI creativity methodology.

Adding a new investigation? Put it in `research/`, register it in this list, and link it from
`../OWNER-NOTES.md`'s rationale section (and from `../README.md` only if it changes a role's reasoning).
