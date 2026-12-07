# Role fit from omp usage stats, 2026-12-07 (Omarchy, research only)

Question: can omp's own usage data show which model fits which role, so we benchmark only what the data cannot
answer? The owner pointed at the `omp stats` dashboard, the "Models" request-share bar chart. No config, snapshot,
README or auth change was made (planning-only exemption in the playbook).

## Question and method

- **Sources.** `~/.omp/stats.db` (opened read-only; `messages`, `tool_calls`, `user_messages`) joined to session
  transcripts under `~/.omp/agent/sessions`. stats.db has no role column, so roles come from each subagent
  transcript's `session_init` entry (`agent`, `modelRole`, `resolvedModel`, `retryFallback`): 2,263 of 2,343 subagent
  files carry it, and every in-window DB row mapped. Main-session model choice comes from the preceding
  `model_change` event. Prompt text was never read.
- **Window.** 2026-11-03..12-07, UTC days unless noted. P1 = Nov 3-18 (v38-v44 config), P2 = Nov 19-30 (v45 applied
  11-19, first Sol 6.2 call 15:25Z), P3 = Dec 1-7 (about 3 active days; Dec 7 is 12.5 h). "Turn" = one assistant
  call with `purpose IS NULL`; side channels (`purpose` set) are counted apart.
- **Per machine.** Omarchy only (118k requests since 2026-09-23). Lubuntu has its own DB (7% GLM main share, see
  [MODEL-REFRESH-2026-12-07.md](MODEL-REFRESH-2026-12-07.md)); the Mac is unmeasured. Quota is account-level, usage is not.
- **Cost** is omp's API-equivalent estimate at list price, not subscription quota and not what was billed. Only Mistral
  is real metered money.
- **Tools.** `scripts/role-fit-stats.py` (new, read-only, stdlib) reproduces these tables from stats.db (which already holds each run once; fork
  copies exist only among transcript files, and the script's guard for them prints 0 skipped) and prints section [2c]
  (task-worker model switches, runs started in the window); `scripts/default-usage.py`
  covers the default role. Evidence files were parallel stats-db, transcript and catalog analyses (role map, quality,
  perf/cost, choice, dashboard, elevation, critical hop, picker Int).

## What the dashboard and Tern show

- `omp stats` serves a local app, hash routes `#/<page>?range=<r>`; `range` = `1h 24h 2d 3d 7d 30d 90d all`;
  a missing or unknown value falls back to 24h. Pages: Overview, **Models**, Providers, Costs, Requests, Errors, Traces,
  Tools, Frustration, Projects, Gain, Spotlight.
- **Models** = request-share stacked bar over time (top 6 plus "Other (N)") and an All-models table (requests, cost,
  tokens, cache rate, error %, tokens/s, TTFT). Tools has model x tool; Frustration has per-model regex signals.
- `omp stats --json` and `--summary` are hard-wired to the 24h window (no `--range`): the "8 requests" first seen
  was the 24h window, not a bug. All-time data = the server with `?range=all`, or the DB.
- **No model x role cut.** Overview splits by agent type (`main|subagent`) and side-channel purpose, Models by model,
  never both. Role is not stored at all. Models also pools side channels (23,858 of 118,162 rows, 20.2%), so raw
  shares overstate default-role use; filter `purpose IS NULL`.
- **Tern 0.9.44** renders omp's dashboard in a browser block and has a bottom-bar usage-limit widget (provider
  quota, not per-model counts). Docs show no Tern-native per-model history page [INFERENCE: undocumented UI not ruled out].

## Volume by role (turns, Nov 3 - Dec 7)

| lane | turns | share of recorded calls |
|---|---|---|
| `task` subagents | 41,093 | 49.0% |
| side channels | 20,857 | 24.9% (60% is `find` on Jev) |
| main conversation | 11,505 | 13.7% |
| reviewer (`review`) | 4,087 | 4.9% |
| sonic (`tiny`) | 2,137 | 2.5% |
| critical | 2,001 | 2.4% |
| scout (`smol`) | 1,277 | 1.5% |
| sage / architect (`slow`) / security-reviewer | 392 / 336 / 236 | 0.5 / 0.4 / 0.3% |

No subagent type exists for plan, vision, commit, advisor or widget, so they show up only in a main session or as a
side channel. API-equivalent cost over the window: task about $2.48k, main about $1.06k.

## Role-fit table

n = turns (side-channel calls where marked). Shares are primary / fallback-chain hops, P1 / P2 / P3 where they differ;
P1 primaries are judged against each file's own `session_init` (v38-v44), so Sol 6.1 counts as the review/critical primary there.
Quality signal = tool-call error from `tool_calls.is_error`. Numbers are lens-role-map's full attribution; lens-choice
mapped only 829 of 1,896 subagent transcripts (82% of subagent turns unmapped) and is used for tool mix only.

| binding | observed n | primary / fallback share | quality signal | verdict |
|---|---|---|---|---|
| `default` = GLM-5.3 (chain Sonnet) | 11,420 main turns; GLM 1,338 | GLM 11.7% of Nov-Dec main turns, 12.3% in Nov, 0 of 508 in Dec; last GLM main turn 11-27 06:07Z; Sonnet hop reached 8x (main) + 2x (task) | edit err 29.1% (n=86); TTFT p50 4.7 s, p90 22 s; 402 on 21 main + 3 sub turns | **not evaluable**: unavailable 11-13..~12-04 (owner; Vibe allowance exhausted via cache misses on long prompts, 11-10 alone $52.57) |
| `smol` = Sonnet 5.5 (agent scout) | 1,277 | 99.6 / 100 / 100%; GLM-Flash hop 0.4% (P1) | read-only; no edit data | supported (title lane is only 19% Sonnet, role not separable there) |
| `slow` = Opus 5.5 (agent architect) | architect 336; main `cycle:slow` 1,814 | architect 92.3 / 100%; Sol 6.1 hop 7.7% (P1) | Opus main edit err 9.7% (n=207), 0 manual switch-aways in about 6.1k turns | supported; Opus is also the owner's chair |
| `plan` = Opus 5.5 | 0 attributable | no subagent type, no `plan` model_change recorded | n/a | no data (indirect: Opus orchestrator profile) |
| `task` = Sonnet 5.5 | 41,093 | on Sonnet 80.4 / 67.6 / 60.8%; chain hop 4.5 / 0.9 / 0%; **Opus "temporary" 15.1 / 31.5 / 39.2%** | Sonnet sub edit err 22.0% (n=2,951) vs Opus 14.9% (n=952) | supported at start (100% of files begin on Sonnet), contradicted on turns: 25.0% are Opus |
| `vision` = Sonnet 5.5 | 0 | `mistral-large-4` hop never reached | 68 image attachments across all models, none role-tagged | no data |
| `commit`, `advisor` = Haiku:low | 0 | no purpose or subagent type | n/a | no data |
| `tiny` = Haiku:low (agent sonic) | sonic 2,137; job-caption 2,676; task-label 338 | sonic 88.7 / 100 / 96.5%; P1 11.3% GLM-Flash hop; caption/label 100% / 88% Haiku | 0% error on Haiku side channels; Haiku sub edit err 19.6% (n=194): not for edits | supported; later hops failed in task-label/title (GLM-Flash 9 of 9, grok-build 9 of 9, composer 6 of 7, n tiny, 402/403 window) |
| `widget` = Haiku:low | job-widget 1,542 | 100% Haiku | 0 errors (110 aborted) | supported [INFERENCE: purpose to role] |
| `judge` = Jev 1.14.0 | lane 14,308 (find 12,508, auto-thinking 963, judge_batch 634) | 14,155 on primary (98.9%); OpenRouter Jev 153 (1.1%) | 0% error, median 337 ms, $0.0002/req | supported; d1.2 never reached |
| `review` = Sol 6.2 (agent reviewer) | 4,087 | 95.4% (Sol 6.1, P1) / 93.4 / 100%; grok-4.7 hop 4.6 / 6.6 / 0% | Sol sub tool err 0.4% (n=16,521 calls), 4.4 calls/turn | supported |
| `security` = Sonnet 5.5 (agent security-reviewer) | 236 (6 files, one burst 11-19..30) | 100% | read-only | supported, thin; lens-choice's "no data" is a mapping gap |
| `critical` = Sol 6.2 | 2,001 (P3: 0) | 63.5% (Sol 6.1, P1) / 87.0%; hops 36.5 / 13.0%; P2 hop is grok-4.7 (103 turns, 7 events) | Sol read err 0.2-0.4% | supported, fragile: the chain has one hop and xAI returned 403 on 11-24..27 |
| `sage` = Fable 5.2 | 392 | 95.0 / 100 / 100% (P1 primary was Fable 5.1); Sol hop 5% (P1) | Fable-5.2 sub tool err 0.4% (n=476), 7.0% aborted (n=157), $0.29-0.37/turn | supported, small n |

Reading: the primary serves its role 93-100% of the time except `task` and `critical` (63.5% P1, 87.0% P2). Of 15 roles, 10 are
supported, 1 not evaluable (`default`: unavailable 11-13..~12-04), 4 have no data (plan, vision, commit, advisor). In this window Opus (not the default)
chairs the main session: 43.6% / 61.6% / 100% of main turns P1 / P2 / P3, via manual picks (3,852 temporary), the `slow`
cycle (1,814), and review/critical cycles that put Sol 6.2 on 1,293 P2 main turns. Sol and Grok main turns are scripted
review worktrees (99% sit in `-tmp*` folders), not interactive choices.

## Quality (edit tool, n >= 30)

| agent | model | edit n | edit err | top cause |
|---|---|---|---|---|
| main | GLM-5.3 | 86 | **29.1%** | anchor outside seen lines 64% |
| main | Opus 5.5 | 207 | 9.7% | |
| main | Sonnet 5.5 | 51 | 11.8% | n.s. vs Opus (p=0.65) |
| sub | Sonnet 5.5 | 2,951 | **22.0%** | anchor outside seen lines 61% |
| sub | Opus 5.5 | 952 | 14.9% | anchor outside seen lines 72% |
| sub | Haiku 5.5 | 194 | 19.6% | |
| sub | Sol 6.1 | 55 | 14.5% | |

- GLM vs Opus main z=4.2; Sonnet vs Opus sub 22.0% vs 14.9%, z=4.7. Opus sub drifted Nov 14.1% to Dec 17.5% (n=723, 229).
  Errors cluster by session (top 10 sessions hold 31% of Sonnet's 649), so the CIs are optimistic.
- **Sol is the cleanest read-only model**: tool err 0.4% (6.2) / 0.8% (6.1) at n=16.5k / 6.6k, and 4.4 / 3.0 calls per
  turn against 1.3 for Sonnet. Sol 6.2 issued only 17 `edit` calls, so this says nothing about editing.
- The dominant failure is "anchor outside seen lines": the model edits lines it did not read. It is recoverable by retry.
  `ast_edit` has no rows in `tool_calls`. Non-quota turn errors are about 0 everywhere.
- Lubuntu's GLM edit errors were 2 of 23. Omarchy's 25 of 86 is the larger sample, so the "no quality failure" line in
  [MODEL-REFRESH-2026-12-07.md](MODEL-REFRESH-2026-12-07.md) holds on Lubuntu only.
- Owner behaviour: Opus 0 manual switch-aways in about 6.1k turns; GLM is usually left before its first turn
  (see the launch-pad bullet below). Frustration regex signals show no difference (Opus 2.1% of 432 messages, GLM 0 of 81, Fisher p=0.37).

## Cost and load

API-equivalent estimate by provider and month, stats.db, UTC+8 buckets, Dec = 12-01..12-07:

| provider | Oct | Nov | Dec |
|---|---:|---:|---:|
| anthropic | 806.11 | 3,819.18 | 309.02 |
| openai-codex | 158.76 | 240.05 | 5.94 |
| google-antigravity | 140.33 | 23.24 | 0 |
| xai-oauth | 18.95 | 61.50 | 0.30 |
| mistral | 0 | 105.49 | 0 |
| typesafe (Jev) | 0.25 | 3.10 | 0.01 |
| all | 1,124.40 | 4,252.93 | 315.26 |

`default-usage.py` (transcripts, from 11-03 UTC, deduplicated) gives Nov $3,727.55 and Dec $259.83 for main + subagent;
window and scope differ from the table above, so do not add them.

- **Anthropic Nov $ by bucket**: Sonnet sub 41.2% (58% of requests, 70% of output tokens), Opus sub 30.7%, Opus main 22.7%.
  Dec: Opus sub $118 exceeds Opus main $80.
- **Opus "temporary" elevation of `task` subagents.** 10,275 task turns ran on Opus in the window (stats.db) although the `task`
  chain never lists it: about 25% of task turns and about 45% of task API-equivalent cost. Script section [2c] (DB-anchored,
  runs started in the window): 525 task runs, 59 switched (11.2%; 58 to Opus, 1 to Terra), median 50 assistant turns before
  the switch (p10 4, p90 244), Opus after the switch 9,592 turns, $1,037.30 = 44.5% of the $2,330.03 those runs cost. The
  total (10,275) is larger than the run-started-in-window counts because it includes runs started before 11-03; the
  transcript-based analysis below (unique runs started in the window) counts 9,523 Opus turns, $1,032 = 48.8% of $2,116.
  In that analysis all 454 in-window task runs start on Sonnet and 58 carry a mid-run `model_change` role `temporary`
  (57 to Opus, 1 to Terra). Cause:
  **owner manual switches** (owner statement, 2026-12-07, confirmed). Transcripts show sweeps: 36 switch events, 12 sweeps
  covering 34 switches 6-10 s apart, 88% of live task workers switched at those moments [INFERENCE: one-by-one human or
  script action, consistent with the owner's statement]. See "Were the Opus switches warranted?" below.
- **11-27 Anthropic 429 episode** (the only one in 35 days): 14 `rate_limit_error` 14:09-14:22 +08 (9 Sonnet sub, 5
  Opus main), retry-after 433-1,254 s. The preceding 5 h was $122.6 API-equivalent; the 5 h peak without a 429 was $166.7.
  The limit is not a fixed API-equivalent $/window [INFERENCE: weighted by Opus or tokens]. Codex and xAI errors
  ended the same afternoon.
- Peak week 11-23: $1,146 API-equivalent; Opus subagents ran $95-220/day on 11-21..11-25.
- **Mistral**: $105.49 in Nov, 95.5% from one project on this machine, 50% on 11-10 alone ($52.57); $0 in Dec. Owner
  statement (2026-12-07): GLM-5.3 was unusable from mid-November until about 2026-12-04 because the Mistral Vibe allowance
  ran out through bad prompt caching. The Omarchy stats.db has no Mistral request of any kind 11-28..12-07, so the ~12-04
  recovery is not visible here.
- **The default is a launch pad.** Nov-Dec: 57 of 83 main sessions started on default, 9 had a real default turn;
  first switch median 36 s (Nov 48 of 74, 56 s; Dec 9 of 9, 0 real turns, 11 s). Targets: Opus 35, Sonnet 11,
  Gemini 3.8 Flash 4. The lens-quality transcript scan found 49 of 56 GLM-start sessions left before any GLM turn. GLM context p50 273k, p90 477k; 885 turns above 200k.
  Because GLM was unavailable from 11-13, the late-November and December launch-pad counts reflect an unavailable
  default, not a rejection of it.

### Were the Opus switches warranted?

Source: transcript analysis of `task` subagent files joined to stats.db (window 11-03..12-07, structure only, no prompt
text). Owner statement (2026-12-07): the owner manually switched task workers from Sonnet to Opus out of worry about
outcomes and is unsure it was warranted. Cost is API-equivalent, not billing.

Verdict: **no evidence the switches improved outcomes; fewer failed edits is the only measured gain.**

| question | finding |
|---|---|
| Unique runs | 860 task files, 607 unique runs: 253 files (29%) are fork copies. stats.db already ingests each run once (0 of 1,179 in-window subagent files with DB turns share a first assistant responseId). In window 454 unique runs: **58 switched (57 to Opus, 1 to Terra), 396 never switched**. |
| Timing | median 45 Sonnet turns and 26.7 min before the switch; 15 of 57 within 10 turns, 33 of 57 after 30+ turns. Not purely pre-emptive nor reactive. |
| Which runs | switched runs are the long-lived ones: median life 119 min vs 4.4; switched share 4% under 20 min, 27-40% at 20-360 min, 75% above 6 h. Sweeps (12 events, 34 switches) hit live workers regardless of state. |
| Trouble before switch | none visible: Sonnet pre-switch tool err 3.2% vs 2.8% never-switched; edit err 21.2% vs 20.8%; no retry loops; only 3 of 58 switches had an API error within 30 min. |
| After switch (edit err) | Opus 13.8% vs 24.7% for never-switched Sonnet in 60+ min runs (diff 10.9 pts, CI [3.7, 19.1]); same-file Sonnet-pre 21.3% vs Opus 13.8%; paired per-file test n.s. (n=11, p=0.23). Opus all-lives 15.2%. |
| Completion | 57/57 switched vs 392/396 never-switched (the 4 are 3 runs still open on 12-07 plus 1 errored yield). |
| Re-dispatch within 90 min | 8.8% switched vs 10.4% never-switched; too few to claim a difference. |
| Cost | Opus after switch (transcript-based): 9,523 turns, **$1,032** API-equivalent = 48.8% of task spend, 28.2% of Anthropic total (script [2c], DB-anchored: 9,592 turns, $1,037.30 = 44.5% of $2,330.03 for 525 runs); exactly 2.00x Sonnet rates, so premium about **$516-624** (Sonnet-turn counterfactual). Avoided edit retries worth about $5-20. |
| 11-27 429 | not caused by the switches: in the 5 h before the first 429 the elevated workers had 11 turns and $4.5 of the account's $122.6. |

Limits: selection (long-lived workers, swept while alive), immortal-time bias, tool errors measure friction not
correctness, and correctness or acceptance of the final reports is unobservable. Absence of evidence of harm from Sonnet is
not evidence that Sonnet matches Opus on these tasks. Only 4 switched runs are from December.

Recommendation (not applied; no config change): keep `task` on Sonnet; do not sweep live workers. Elevate only a specific
long-lived, edit-heavy worker with persistent edit failures (guardrail to adopt and measure, not a validated rule: such
triggers did not separate switched from never-switched runs). If outcomes still worry the owner, test it properly:
randomise Sonnet vs Opus on the next 30+ long-lived workers and score with an external outcome check (parent accepts
without re-dispatch; tests pass).

## Dead or near-dead chain entries

| entry | where | calls Nov 3 - Dec 7 |
|---|---|---|
| `mistral/mistral-large-4` | `vision` hop | 0 |
| `openrouter/liquid/d1.2` | `judge` hop 3 | 0 |
| `anthropic/claude-fable-5` | model-level chain key | 0 (5-1 served 233 as the old `sage` primary) |
| `openai-codex/gpt-6-luna` | smol/commit/advisor/tiny hop | 6 |
| `xai-oauth/grok-composer-2.5-fast` | tiny/widget last hop | 10 (6 of 7 task-label calls errored) |
| `xai-oauth/grok-build` | smol/task/commit/advisor last hop | 18, mostly errors |

Last-resort hops are meant to be idle, so idleness is not evidence against them; this table says only that they are
unvalidated here. GLM-5.3 Flash served 18 calls after 11-19. Models seen outside v45: `claude-haiku-4-5-20251001`
(web-search side channel, 410 calls), `claude-opus-5` (owner picks, 83), Opus-as-task above.

## Model picker Int and Frontier chart

The Tern model picker's `Int` column and its `Frontier` chart (Int vs $/M) are the second visual the owner meant
(owner statement, 2026-12-07).

- **Source.** `Int` = the omp model row field `int` (`Math.round(int)` is shown). omp reads it from Stencil's shared
  catalog `https://catalog.stencil.so/models.json.zstd` (fetched with an ETag, 2 h TTL, `omp models refresh` forces it) and
  persists it in `~/.omp/agent/models.db` (`model_cache`); Tern only draws it. The feed carries no publisher, version or date.
  Upstream is almost certainly the Artificial Analysis Intelligence Index [INFERENCE: repo-quoted AA values match to the
  decimal, e.g. Opus 5.5 59.1, Hydrogen xhigh 54; omp issue #10934 records the same attribution gap].
- **Chart.** x = blended price `(3*in + out)/4` $/M on a log scale, y = Int, dot size = tokens/s, "Assigned" = models that
  hold a role; the line is a Pareto front (nothing cheaper and smarter).

| model | Int | blended $/M | note |
|---|---:|---:|---|
| anthropic/claude-fable-5-2 | 64.8 | 16 | `sage` primary |
| anthropic/claude-opus-5-5 | 59.1 | 8 | `slow`, `plan` |
| openai-codex/gpt-6.2-sol | 57.3 | 4 | `review`, `critical` primary |
| anthropic/claude-sonnet-5-5 | 54.7 | 4 | `task`, `smol`, `vision` |
| openai-codex/gpt-6.1-sol | 54.7 | 4 | security hop |
| openai-codex/gpt-6.1-terra | 51.4 | 2 | unused |
| anthropic/claude-haiku-5-5 | 36.5 | 0.2 | `tiny`, `commit`, `advisor`, `widget` |
| xai-oauth/grok-4.7 | 35.4 | 3 | hop 1 of review/critical/plan/slow/sage chains |
| mistral/zai-glm-5-3 | 31.6 | 2.15 | `default` |
| openai-codex/gpt-6-luna | 27.9 | 0.2 | hop (Int was 21.4 on 11-03) |
| mistral/zai-glm-5-3-flash | 27.7 | 0.237 | hop |
| mistral/mistral-large-4 | 26.1 | 1.05 | `vision` hop 2, never used |
| mistral/zai-glm-5-4 (candidate, 403 on vibe key) | 41.7 | 2.15 | |
| openrouter/google/gemini-4-neon (candidate) | 61.5 | 6 | |
| openrouter/google/gemini-4-hydrogen (candidate) | 54.1 | 3 | |
| openrouter/minimax/minimax-m4 (candidate) | 46.7 | 1.375 | |

No Int for `grok-build`, `grok-composer-2.5-fast`, `typesafe/jev-*` and `openrouter/liquid/d1.2`: they have no point on the
chart. Prices are list prices; Anthropic, Plus, X Premium and Vibe are flat-rate, so $/M is a comparison unit only.

Use:
- Int is one general index, not role-specific, and probably each model's top-effort score; the effort actually run
  (`haiku-5-5:low`, `auto`) scores lower [INFERENCE]. The scale drifts between catalog refreshes (Luna 21.4 on 11-03, 27.9
  now), so compare numbers from one snapshot only. It complements usage data and does not replace role-specific checks.
- Observations: Grok 4.7 (35.4) is the hop-1 fallback for the slow, plan, review, critical and sage chains and scores
  far below their primaries (Opus 59.1, Sol 57.3, Fable 64.8). Mistral Large 4 (26.1) is the weakest configured hop
  (`vision` hop 2, never used).

Reproduce (read-only; prices as omp resolves them: `omp models --json --kind all`):

```bash
sqlite3 -readonly ~/.omp/agent/models.db "select models from model_cache where provider_id='anthropic' and materialization_policy like 'app-%'" \
  | jq -r '.[]|select(.int!=null)|[.id,.int,.tps,.cost.input,.cost.output]|@tsv'      # per provider_id; Codex rows use 'openai-codex:models-v2:<ver>'
curl -sS -H 'Accept: application/zstd, application/json' https://catalog.stencil.so/models.json.zstd | zstd -dc > /tmp/models.json
jq -c '.anthropic.models["claude-opus-5-5"]' /tmp/models.json                          # {"cost":..,"int":59.1,"tps":116.3,...}
```

Models whose cache row lacks `int` (for example `mistral/zai-glm-5-3`) get it at runtime from omp's catalog metrics index
(normalised id match); their values in the table are an emulation of that [INFERENCE].

## Second fallback for `critical` (recommendation, not applied)

Evidence: stats.db, subagent transcripts and the cached catalog, 2026-11-03..12-07 12:35Z; no model requests.

- Current chain `openai-codex/gpt-6.2-sol` -> `xai-oauth/grok-4.7`. **23 fallback sessions in 8 incidents.** 7 fell back in
  P2 (all 11-23..25), and 3 of those 7 died with no verdict: Codex was usage-limited and xAI returned 403 "run out of
  credits" (11-24 16:19Z, 11-24 23:00Z, 11-25 02:18Z). P1's 16 fallback sessions all finished (8 walked past the recorded
  chain into GLM-5.3 [INFERENCE: omp appends the then-default model]).
- At those moments Anthropic was observed up in all 23 windows (0 errors in the dead ones); Mistral answered 402 in every P2
  window (0 of 7 covered); OpenRouter chat availability is unobserved (only Jev judge traffic).
- **Harness traffic.** 57 of 58 P2 sessions and 71 of 128 critical sessions are `/tmp/omp-review-pr*` PR-review harness
  runs, against the agent's own "not for routine PR review" rule. They pass a strict schema with no `provenance`, so the
  independence enum is not emitted at all, and they caused all P2 Codex exhaustion on `critical`. No critical traffic since 11-28.
- **Independence enum** (`agents/critical.md`) compares concrete model ids only: reviewer id equal to producer id =
  SAME-MODEL, which caps the verdict at GO-WITH-CONDITIONS. Self-reported `reviewerModel` was stale in 10 of 10
  GLM-served verdicts (it named `grok-4.7`) [INFERENCE: stale runtime metadata after a multi-hop switch].

| hop-2 candidate | covers 3 dead sessions | Int | independence | policy conflict | est. cost as hop 2 (API-eq) |
|---|---|---:|---|---|---|
| anthropic/claude-fable-5-2 | 3/3 (Anthropic up) | 64.8 | different model id from Opus/Sonnet producers; SAME-MODEL only vs `sage`; separate "Claude 7 Day (Fable)" meter at 0% on 12-07 | breaks "strictly non-Anthropic" (v33-v36) | about $16 over the P2 stretch |
| anthropic/claude-opus-5-5 | 3/3 | 59.1 | SAME-MODEL whenever Opus produced the work (the owner's usual chair) | same | about $9 |
| mistral/zai-glm-5-3 | 0/3 (402) | 31.6 | independent | v37 "No Mistral model in critical"; shares the exhausted Vibe pool | about $4-5 |
| mistral/mistral-large-4 | 0/3 | 26.1 | independent | same; never called in window | about $1.7 |
| openrouter/google/gemini-4-neon | unobserved | 61.5 | independent | real per-token spend, new credential surface for a gate | not estimated |

Recommendation (not applied): chain `[xai-oauth/grok-4.7, anthropic/claude-fable-5-2]`. Fable is the strongest available
model, is not the producer model for Opus/Sonnet work so the gate keeps its full verdict range, draws an idle separate
weekly meter, and Anthropic was up in every observed fallback window; if Fable itself fails, its model-level chain already
continues to Opus. This consciously amends the v33-v36 "strictly non-Anthropic" rule: since v44 removed Google there is no
third non-Anthropic, non-OpenAI provider that was observed up. Alternative: Opus 5.5 (cheaper, 59.1, better measured
record, but SAME-MODEL against Opus-produced work).

Separate root-cause fix: point the PR-review harness at `reviewer` (or a dedicated role) instead of `critical`. Applying
either change is a v46 with the AGENTS.md checklist, after owner approval.

## Limits

- One machine; P3 is thin and Dec 7 partial; counts drift by tens of rows (the DB is live).
- API-equivalent cost, not quota; `omp usage` Max-plan weights are unknown.
- Role is inferred: subagent type from `session_init`, side-channel role from purpose [INFERENCE]. `commit`, `advisor`,
  `vision` and `plan` leave no trace. P1 "primary" is each file's own config, not the repo YAML.
- Edit-error comparisons mix tool usage (Sol, Grok and Fable barely edit); `bash` 21.6% on Sol 6.2 main is orchestration (n=97).
- The 429 mechanism is not determined. The elevation cause is owner manual switches (confirmed); whether the switches were
  warranted is not decidable from structure (final-report correctness is unobservable). Int values are AA-derived
  [INFERENCE] and one index per model.

## How to repeat on the Mac

```bash
git pull
omp stats --summary                                              # once, if ~/.omp/stats.db is absent (builds it)
python3 scripts/role-fit-stats.py --since 2026-11-03 --split 2026-11-19,2026-12-01   # P1/P2/P3; --until, --db, --sessions
python3 scripts/default-usage.py --since 2026-11-03
omp stats --port 39517   # then open http://127.0.0.1:39517/#/models?range=all
sqlite3 -readonly ~/.omp/agent/models.db "select models from model_cache where provider_id='anthropic' and materialization_policy like 'app-%'" \
  | jq -r '.[]|select(.int!=null)|[.id,.int,.cost.input,.cost.output]|@tsv'   # picker Int per model (see Model picker section)
```

Do not copy another machine's DB. Do not click "Classify with judge" in the dashboard: it spends model tokens.
`omp stats` writes new session rows into stats.db itself (a sync, not a model request).

## Decision

**Superseded 2026-12-07 (later the same day):** the fleet-wide answer, with the Mac and Lubuntu measured and each item
below re-tested by adversarial review, is [FINAL-RECOMMENDATIONS-2026-12-07.md](FINAL-RECOMMENDATIONS-2026-12-07.md).

Research only. No config change, no snapshot bump. Candidate changes the data suggests, for the owner (none applied):

1. **The `default` question is not evaluable yet.** GLM-5.3 was unavailable 11-13..~12-04 (owner; Vibe allowance exhausted
   via cache misses on long prompts, 11-10 alone $52.57), so the Omarchy numbers (0 of 508 Dec turns, 36 s launch pad)
   reflect an unavailable default, not a rejection. The Omarchy stats.db has no Mistral attempt 11-28..12-07, so the ~12-04
   recovery is not visible; the v38.1 `f150000` compaction cap is the existing guard against the long-prompt burn. Decide
   5.3 vs 5.4 vs Flash with fresh data from December onward on all machines. The GLM 29% edit-error fact (n=86) stands.
2. **Keep `task` on Sonnet; do not sweep live workers to Opus.** The Opus elevation was owner manual switches (about $516-624
   premium, $1,032 API-equivalent, 28.2% of Anthropic spend) with no evidence of better outcomes beyond fewer failed edits.
   Elevate only a specific long-lived, edit-heavy worker with persistent edit failures, or randomise Sonnet vs Opus on the
   next 30+ long-lived workers with an external outcome check.
3. **`critical`: add a second hop, `anthropic/claude-fable-5-2` after grok-4.7** (recommendation; amends the "strictly
   non-Anthropic" rule; alternative Opus 5.5), and move the PR-review harness off `critical`. Applying = v46 after owner approval.
4. **Keep the Haiku and Jev side channels**: 0% error, 4,218 Haiku UI calls, 14,155 Jev calls for $3.10.
5. **Benchmark only** `vision`, `commit`, `advisor`, `plan` (no data) and the unvalidated last-resort hops if wanted.
6. **Int/Frontier check**: Grok 4.7 (Int 35.4) is the hop-1 fallback for five chains and Mistral Large 4 (26.1) is the weakest
   hop; Int is a general index, so confirm with a role-specific check before changing either.
