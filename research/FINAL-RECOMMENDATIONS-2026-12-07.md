# Fleet-wide role analysis and owner decision, 2026-12-07

Question: with all three machines measured, which model should each role use? This closes the analysis started in
[MODEL-REFRESH-2026-12-07.md](MODEL-REFRESH-2026-12-07.md) (Lubuntu default forensics, GLM-5.4) and
[USAGE-STATS-ROLE-FIT-2026-12-07.md](USAGE-STATS-ROLE-FIT-2026-12-07.md) (Omarchy role fit). No config, snapshot or
README change was made during the research. The owner decision below supersedes its proposed overlay.

## 2026-12-07 owner decision — v46 bridge

The owner authorized this bridge on all three machines, not the historical
Opus-first overlay below:

```yaml
modelRoles:
  default: anthropic/claude-sonnet-5-5
retry:
  fallbackChains:
    default:
      - mistral/zai-glm-5-3
cycleOrder: [default, slow, sage]
```

GLM-5.3 is the sole configured `default` fallback, text-only and served from
the existing independent Mistral Vibe allowance; use `vision` for images if
on GLM. Do not deliberately route the bridge default to OpenAI. Opus remains
on `slow`/`plan`, Sonnet on `task`; all other roles, fallback chains and agent
bindings stay as in v45. `smol` is removed only from Ctrl+P because it duplicates
`default`. Do not add Fable to `critical`: it remains bound to `sage` for the
bridge, but the planned move off Max makes it unsuitable as gate insurance.
Use `reviewer` for routine PRs and reserve `critical` for genuinely irreversible
go/no-go decisions. This is operating guidance only; no `critical` agent or
chain change.

**Quota confound.** GLM's November 402s altered which models could actually
run, and many Opus turns followed deliberate switches or sweeps on long-lived
runs. The December post-reset switches still show a preference against staying
on GLM, but do not establish an Opus-over-Sonnet quality or capacity advantage.
One shared Max account, one point-in-time meter reading and API-equivalent
prices do not predict headroom on a different plan. The same caveat applies to
using current Plus observations to size Pro 100.

## Dec 14 checkpoint — proposed pilot, not approved deployment

Pilot ChatGPT Pro 100 + Claude Pro + existing Mistral capacity only after
verifying the actual plans, eligible routes and meters:

| Lane | Pilot candidate |
|---|---|
| `default` | Sol 6.2; compare with Sol 6.1 on matched main-session work |
| `task` | Sol 6.1 |
| `smol`, `vision` | Terra (6.1); confirm image delivery for `vision` |
| `tiny`, `widget`, `commit` | Luna |
| `plan` | Astra for scoped planning, not routine work |
| Depth | Opus selectively, including read-only depth; no blanket upgrade of workers |
| Review | Verify routes independent of the delivered producer; no Fable dependency anywhere in the pilot |
| `judge` | Jev and its existing chain unchanged |

Ordinary delegation is a scoped OMP `task`/scout dispatch. OMP `/vibe` fans
out via `good` (`@task`) and `fast` (`sonic` → `@tiny`); under the pilot these
would be Sol 6.1 and Luna, which must not be counted as independent Codex
capacity. Record that fan-out separately rather than extrapolating ordinary
delegation quotas from it. Mistral Vibe CLI is a different product and can
consume the same Mistral allowance as OMP's fallback.

1. Confirm provider entitlements and the allowed harness routes. Record the
   real 5h and weekly usage where available, and the Mistral console allowance;
   don't infer Mistral headroom from `omp usage`.
2. Use small representative probes: matched Sol main turns, ordinary delegation
   and a separate `/vibe` sample, Terra image handling, the Luna side lanes,
   scoped Astra/Opus work, and a review. Check event-delivered model IDs and
   providers rather than labels, requested IDs or reviewer self-reports. Record
   fallback, outcome, latency and meter movement; count concurrent fleet use.
3. Verify that review has a route independent of the actual producer family and
   provider, including after fallback. A same-pool or same-family reviewer is
   not proof of independent review. Jev remains a judge, not a substitute for
   that route.
4. Review results with the owner before rollout. If the routes, usable headroom
   or independent review are not confirmed, retain the bridge and revise the
   pilot. Nothing switches automatically on Dec 14.

## Historical v45 research — observations and superseded proposal

The material below records the original measurements and recommendation.
It is not current rollout guidance.

## Method

- Window 2026-11-03..12-07 UTC; P1 Nov 3-18, P2 Nov 19-30 (v45 from 11-19), P3 Dec 1-7.
- Same read-only scripts on every machine: `scripts/role-fit-stats.py --since 2026-11-03 --split 2026-11-19,2026-12-01`,
  `scripts/default-usage.py` (since 11-03, 12-01, 12-04), `scripts/omp-spend.sh mistral`. Run from the Mac, piped over
  ssh to Omarchy and Lubuntu (`ssh HOST 'python3 - ...' < scripts/...`), so every machine ran the same script version.
- The Mac's `stats.db` had not been synced since 2026-10-02 and Lubuntu's since 2026-08-25. Both were synced with
  `omp stats --summary` before measuring (Mac 23,113 -> 43,211 rows, Lubuntu 1,391 -> 76,347). Omarchy's DB was
  current (max 12:35Z) and was not touched.
- Two live probes on the Mac (tiny spend): `mistral/zai-glm-5-3` and `mistral/zai-glm-5-4`, `--thinking low`.
- Six adversarial reviewers then tried to refute each draft recommendation against the raw outputs and the three DBs.
  All six returned AMEND, none REFUTED; their corrections are folded in below.
- Cost is omp's API-equivalent at list price. Only Mistral is metered money; Anthropic, Plus and X are flat-rate.

## Fleet state

All three machines: omp 19.4.8, v45 live, all 11 `check-live` keys OK (Lubuntu and Omarchy compared key by key
against the Mac's `model-roles.yml`, since Lubuntu has no ruby).

| | Mac | Lubuntu | Omarchy |
|---|---:|---:|---:|
| main turns (window) | 3,088 | 5,421 | 11,518 |
| Opus 5.5 share of main turns | 74.3% | 60.7% | Nov 51.0%, Dec 99.7% |
| GLM-5.3 share of main turns | 2.5% | 6.9% | Nov 12.3%, Dec 0.3% |
| sessions started on `default` / with a real default turn | 19 / 3 | 43 / 11 | 60 / 10 |
| median seconds to first switch | 10 | 34 | 36 |
| `task` runs switched Sonnet -> Opus by the owner | 66 of 230 | 10 of 354 | 58 of 525 (+1 to Terra) |
| Opus turns after those switches, API-eq | $263.91 | $34.72 | $1,037.30 |
| Mistral omp-recorded, Nov / Dec 1-7 | $0.44 / $0.25 | $13.89 / $1.01 | $107.00 / $0.02 |
| 402 `billing_vibe_budget_exhausted` turns | 20 (11-13..27) | 26 (11-13..28) | 24 (11-13..27) |

- The Mac's Gemini 3.8 Flash main turns (9.5%) are manual picks on 11-04..11-13, before v44 removed Google.
  Whole-window model shares mix the v42-v44 and v45 eras.
- Meters, Mac, 2026-12-07 13:41Z: Anthropic Max 5x 5h 45% / 7d 14% / Fable 7d 0%; Codex Plus 0% / 0%; xAI weekly 28%.

## What the new data settles

1. **GLM-5.3 has worked since 12-01.** On the Mac the probe was delivered by `mistral/zai-glm-5-3` with no 402
   (TTFT 985 ms). Paid calls ran on 12-01 (Mac, 32 calls) and 12-01..02 (Lubuntu, 56 calls). No machine logged a 402 in
   December. The owner's "about 12-04" is when it was noticed. The allowance reset on the 1st as documented.
2. **GLM-5.4 is still blocked.** The Mac probe got the same 403 `api_key_scope_not_allowed` (scope `vibe`) and fell
   back to Sonnet.
3. **The default is a launch pad on every machine, also when GLM works.**
   - 122 sessions started on `default`; 24 (19.7%) had a real default turn.
   - Since 12-01, with GLM available: 22 started on default and 4 stayed (18%).
   - Since 12-04: 8 started, 1 stayed, and that one was a 2-turn test that moved to Opus after 6 s.
   - The first switches the owner chose (picker `temporary`, or Ctrl+P `slow`) go to Opus about 55 times and to
     Sonnet about 22 times. This tally is from the reviewer's session-log count; 27 further first switches were automatic
     402 fallbacks and are excluded.
   - About 1 session in 5 does stay on GLM on purpose. Omarchy has 1,073 turns cycled to `role:default`.
4. **The November Mistral exhaustion was Omarchy's.** The fleet recorded $121.33 in November, of which Omarchy
   was $107.00 (11-10 alone $52.57, with 690 of 766 calls above 150k prompt tokens). That was before v38.1's `f150000`
   compaction trigger. Afterwards the trigger holds context near 150k: Lubuntu's default-turn context peaked at 150,039.
   The Mac and Lubuntu combined spent $14.33. December fleet spend is $1.28.
5. **Task workers: the Opus switches show a small edit gain, mostly on one machine.**
   - Pooled subagent edit-tool error is Opus 15.9% (242 of 1,518) vs Sonnet 20.9% (888 of 4,238), -5.0 pts, z = -4.2.
   - The gain comes from Omarchy: -7.1 pts, 3,903 of the 5,756 edit calls. The Mac shows -1.6 pts (n.s.) and Lubuntu
     +2.9 pts (Opus n=75, n.s.).
   - On the Mac and Lubuntu, Sonnet's edit error in runs the owner later switched was 27.0% (30 of 111), against
     17.8% in runs never switched. So some switches were reactive. Regression to the mean can produce the same pattern,
     and the data cannot separate the two.
   - Completion and re-dispatch differences exist only for Omarchy, and there are none.
   - The switches continue in December: Omarchy 683 of 1,752 task turns (39%), Lubuntu 60 of 2,628.
6. **`critical` traffic.** None on any machine after 11-28. On Lubuntu, 3 P1 runs were 100% fallback (Argon 429,
   then GLM), and v44 has since removed Argon. The Mac has none. On Omarchy, the 3 sessions that died (Codex limited,
   then xAI 403 "out of credits", 11-24/25) were PR-review harness runs, which already break the agent's own
   "not for routine PR review" rule.
7. **One correlated outage, 11-27, on all three machines.** Anthropic returned 429 on Haiku, Sonnet and Opus
   (retry-after up to 1,254 s), Codex returned `usage_limit_reached` and xAI returned 403 on the same day. No chain
   order survives that. It is the one fleet-wide 429 day in 35.
8. **Dormant roles.** Fleet-wide there are 2 `image-describe` calls (the `vision` path), 0 `commit`, 0 `advisor`
   (disabled), 0 `generate_image`, and no `plan` mode trace. The judge, Haiku side channels and `sage` are healthy on
   every machine.

## Original recommendations (superseded)

| # | Role / setting | Recommendation | Change? |
|---|---|---|---|
| 1 | `default` | `anthropic/claude-opus-5-5`, chain `openai-codex/gpt-6.2-sol` -> `xai-oauth/grok-4.7` -> `mistral/zai-glm-5-3` | **change** |
| 2 | `cycleOrder` | `[default, smol, sage]` (`slow` would equal `default`) | **change** (with 1) |
| 3 | `critical` chain | `xai-oauth/grok-4.7` -> `anthropic/claude-fable-5-2` | **change** |
| 4 | `agents/critical.md` | flag same-provider review and require the runtime-delivered reviewer id | **change** (with 3) |
| 5 | `task` | keep Sonnet 5.5; no blanket sweeps to Opus | keep + habit |
| 6 | `smol`, `slow`, `plan`, `review`, `security`, `sage`, `tiny`, `widget`, `commit`, `advisor`, `judge`, `vision` | keep as v45 | keep |
| 7 | Mistral entries | keep GLM-5.3 (default hop 3, task/review hops), GLM-5.3 Flash, Large 4, the `f150000` trigger | keep |
| 8 | Inert chain keys / idle hops | keep `claude-fable-5`/`-5-1` chains, Large 4, Liquid d1.2 | keep |
| 9 | Not adopted | GLM-5.4 (403), `gpt-6.1-terra`, Opus as `task` primary | - |
| 10 | Machine-local | Mac: add `auth.accountPolicies` `reservePct: 0` for `openai-codex`, matching Lubuntu | owner, per machine |
| 11 | Outside the repo | point Omarchy's `/tmp/omp-review-pr*` harness at `reviewer`, not `critical` | owner, Omarchy |

### 1. `default` -> Opus 5.5

**Why.** It matches what the owner already does. About 80% of sessions leave GLM, mostly within seconds and mostly
to Opus. That stayed true in December while GLM worked. Opus is also the owner's measured chair: 0 manual switch-aways
in about 6.1k Omarchy turns, and main-session edit error of 9.3-11.9% on every machine.

**Cost.** The owner's v38 rationale, "keep the default off the Claude pool", has no surviving capacity evidence:
- In the 11-23 week the default ran on its Sonnet fallback, and the Anthropic 7d peak stayed within the October range
  ([MODEL-REFRESH](MODEL-REFRESH-2026-12-07.md)).
- The 11-27 429s were driven by Omarchy's Opus use, not by the default.
- Moving the sessions that do stay on GLM to Opus costs about $0.11 vs $0.008 per turn API-equivalent. On Omarchy's
  1,340 GLM turns that is about +$180 (+24% of its Opus main spend). That falls on a flat Max plan whose 7d meter
  reads 14%.

**Chain.** OMP gives a model shared by several roles the `default` chain unless the session is on one of those roles
(`omp://settings.md`, fallback chain selection). Today a `/model` Opus session falls back through `slow`'s chain.
After this change it falls back through `default`'s. The proposed chain therefore keeps `slow`'s order (Sol 6.2, then
Grok 4.7) and adds GLM-5.3 as a third provider. The `f150000` trigger already covers that GLM hop.
- An Opus context above 150k compacts at once when it lands on GLM.
- GLM is text-only; images still route through `vision` first (`images.questionRouting: auto`).
- No thinking pin is needed: Opus already runs under `auto`, and bare hops inherit the level.
- A chain that runs out appends the default model, so the `review` chain's tail rescue becomes Opus instead of
  Sonnet [INFERENCE from the P1 walk into the then-default GLM]. That is a same-family review, so treat it as
  non-independent.

**What it does not change.** Side channels (composer-prediction, recap, cache-warm) follow the active model, not
`default`. `prewalk` is off on every machine, so `prewalk.from: @default` is inert.

**Rejected alternative: keep GLM-5.3.** It is harmless now (the guard holds, $1.28 in December). But it costs a manual
switch in about 80% of sessions, and GLM's quality evidence is mixed: Omarchy edit error 29.1% (n=86), Lubuntu 5.1%
tool error. Choose it only to keep Claude off the first turn on principle. If GLM stays, the GLM-5.4 question also
stays open: it needs Mistral to add 5.4 to the vibe scope, or a console key in a second provider.

### 2. `cycleOrder` -> `[default, smol, sage]`

With `default` on Opus, `slow` duplicates it in the Ctrl+P cycle. Putting `smol` (Sonnet) next to `default` gives a
one-key route to the owner's second choice. On the Mac in December that was Sonnet 46 turns vs Opus 10. The `slow`
role stays for `architect` and `@slow`.

### 3-4. `critical`: add Fable 5.2 as hop 2, and make the independence check honest

- **Treat it as insurance, not a fix.** The observed dead sessions were harness runs that #11 removes, and no
  machine has critical traffic in December. On 11-27 Anthropic was down too.
- **Fable over Opus.** After #1, Opus is the producer of most main-session work. As the reviewer it would be
  SAME-MODEL and would cap verdicts at GO-WITH-CONDITIONS. Fable is a different model (Int 64.8 vs 59.1) on a
  separate idle sub-meter, and it was 100% primary for `sage` in December (Omarchy, 91 turns).
- **What it gives up.**
  - It drops the v33-v36 "strictly non-Anthropic" rule. Since v44 removed Google, no third non-Anthropic,
    non-OpenAI provider is left that was observed up.
  - A Fable session walks Fable's own model-level chain, so the effective tail is Fable -> Opus.
  - The independence enum in `agents/critical.md` compares model ids only, so Fable reviewing Opus work can return an
    unconditional GO.
  - Self-reported `reviewerModel` was stale in 10 of 10 multi-hop verdicts.
- **Agent edit that goes with it.** When the reviewer's provider equals the producer's, list "same-provider
  correlation" under `unverified`. Take the reviewer id from the runtime-delivered model, not the model's
  self-report.

### 5. `task`: keep Sonnet 5.5, stop blanket sweeps

- Opus as primary would double the price of the largest lane (49% of Omarchy's recorded calls) for a -5-point
  edit-error gain. That gain is recoverable by retry and comes almost entirely from one machine.
- The switches cost $1,335.93 API-equivalent (about $668 premium at Opus's 2x list price, assuming the same turn
  count). They fell in the heaviest Anthropic week, the only one with a 429.
- Rule:
  - Elevate a single worker reactively when its edits keep failing. The Mac and Lubuntu pre-switch 27% suggests the
    owner already does this, and that part is fine.
  - Do not sweep live workers. Omarchy is still doing this: 39% of December task turns.
- To settle Sonnet vs Opus for good, randomise the next 30+ long-lived workers and score an external outcome (parent
  accepts without re-dispatch, tests pass).

### 6. Keep the rest of v45

| role | evidence (fleet) |
|---|---|
| `smol` Sonnet (scout) | 99.6-100% primary on Omarchy and Lubuntu; the Mac's 19.6% P2 fallback is two bursts (11-24, 11-27 outage) served by Luna, so the chain worked |
| `slow` / `plan` Opus | `architect` 92-100% primary on all machines; `plan` has no trace |
| `review` Sol 6.2 -> Grok 4.7 -> GLM-5.3 | Sol sub tool error 0.4-1.3%; Omarchy's 191 P2 Grok turns come from 6 of 228 files; GLM is worse in that slot (7.9% vs Grok 1.2% sub error). #11 adds harness load here |
| `security` Sonnet -> Sol 6.1 -> Grok 4.7 | 236 Omarchy turns, 100% primary; thin |
| `sage` Fable 5.2 | 95-100% primary, 0-0.4% tool error on all machines |
| `tiny` / `widget` Haiku:low | caption and widget 99-100% Haiku, 0 errors on every machine; Lubuntu's 38 sonic Sol turns are parent-model inheritance after a 12-02 Opus -> Sol fallback, not a Haiku failure |
| `commit` / `advisor` Haiku:low | 0 calls fleet-wide (`advisor` disabled); kept on absence of evidence |
| `judge` Jev 1.14.0 chain | 0 errors on every machine; OpenRouter Jev 1.13 served 77 judge calls on Omarchy (dates unread, Omarchy offline at the end) |
| `vision` Sonnet -> Sol 6.2 -> Large 4 -> Grok 4.7 | 2 `image-describe` calls fleet-wide; the chain was never walked. With an Opus default, `vision` is used even less |

### 7-9. Chains and non-adoptions

- Large 4 (vision hop) and Liquid d1.2 (judge hop) were never reached on any machine. They are last resorts, so idle
  is expected. Luna, Grok Build and Composer are reached rarely; they are not idle.
- Keep the `claude-fable-5` and `claude-fable-5-1` model-level chains. Without them, an explicit `--model` on either
  would get the `default` chain, and server-side fallback is off and targets `claude-opus-5`.
- GLM-5.4: 403 on the vibe key. `gpt-6.1-terra`: never a role or hop (5 incidental Omarchy calls). Opus for `task`:
  see #5.

## Original v46 proposal (superseded, never applied)

```yaml
modelRoles:
  default: anthropic/claude-opus-5-5
retry:
  fallbackChains:
    default:
      - openai-codex/gpt-6.2-sol
      - xai-oauth/grok-4.7
      - mistral/zai-glm-5-3
    critical:
      - xai-oauth/grok-4.7
      - anthropic/claude-fable-5-2
cycleOrder: [default, smol, sage]
```

Header and README updates go with it: the `anthropic` line gains `default`, and the `mistral` line loses "default
primary". #4 is an `agents/critical.md` edit.

**Revert:** `default: mistral/zai-glm-5-3` with chain `[anthropic/claude-sonnet-5-5]`, `critical` chain
`[xai-oauth/grok-4.7]`, and `cycleOrder: [smol, default, slow, sage]`.

## Limits

- Omarchy stopped answering ssh at the end of the run. Its last figures come from the saved outputs, and the dates of
  its 77 Jev 1.13 judge calls were not read.
- Edit-tool error measures friction, not correctness. Selection and immortal-time bias apply to the switch analysis.
- Opus 5 has 77 turns / $36.16 in both the Omarchy and the Lubuntu outputs. It may be a double count; no total here
  depends on it.
- The December Vibe usage figure at admin.mistral.ai was not read.
- All three machines share one Anthropic account, so the Mac's meter reading is account-level.
- The web-search side channel uses the role-less `claude-haiku-4-5-20251001` (Mac 425 calls, $2.49). No role
  controls it.

## Original re-check suggestions (historical)

- After any v46: a week of `scripts/default-usage.py` on each machine. Success = no manual first switch on most
  sessions, and the Anthropic 7d peak stays at or below .89.
- GLM-5.4 vibe entitlement monthly (only matters if the default stays on GLM).
- Opus 5.6 / Haiku 5.6 around 2026-12-21; Grok 4.8 around 2026-12-14.
