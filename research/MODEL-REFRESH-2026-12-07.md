# Model refresh, 2026-12-07 (research only, no snapshot change)

Question: since the v45 refresh (2026-11-19), is anything newer for the models we use, can GLM-5.3 be replaced by
GLM-5.4 (now on Mistral), and should GLM-5.4 become the default? Method: `omp models refresh` on omp 19.4.8, three
web-research passes (Mistral/Z.ai; OpenAI; Anthropic + xAI + judges), a 29-run omp probe, and usage forensics over
2026-11-03..12-07. "Vendor-reported" means no independent confirmation. No config, snapshot, or README change was
made (planning-only exemption in the playbook).

## Verdicts

| Current / candidate | Newer or relevant | Verdict | Why |
|---|---|---|---|
| `mistral/zai-glm-5-3` (default, task/review hops) | `zai-glm-5-4` (Mistral day-zero 2026-12-02) | **Keep; do not swap** | 403 on the vibe-scope key, see next section. |
| `mistral/zai-glm-5-3-flash` | none (no 5.4 Flash/Air on official pages) | Keep | Z.ai says a larger model comes "soon" ([blog](https://z.ai/blog/glm-5.4)). |
| `mistral/mistral-large-4` | none | Keep | |
| `mistral/zai-glm-5-4` (candidate) | n/a | **Blocked** | Entitlement, not quality. Same price ($1.4 / $0.14 / $4.4), image input, 1M context ([Mistral](https://mistral.ai/news/glm-5-4), vendor). |
| `openai-codex/gpt-6.2-sol` | none (no 6.3, no 6.2 Terra/Luna) | Keep | AA's −3 Coding Agent Index flag from 11-19 is unrevisited; still no OMP review benchmark. |
| `openai-codex/gpt-6.1-sol` (security hop) | none | Keep | 6.2 safeguards unchanged and tight ([OpenAI](https://deploymentsafety.openai.com/gpt-6-2-astra-sol/cybersecurity-trusted-access-for-cyber), vendor). |
| `openai-codex/gpt-6-luna` | none | Keep | |
| `openai-codex/gpt-6.1-terra` (unused) | released 2026-10-26, missed in v45; $1/$5 per M | **Optional mid-cost hop, not adopted** | AA Coding Agent Index: Terra 48, 6.1 Sol 54, Luna 31 (independent, [AA](https://artificialanalysis.ai/articles/gpt-6-1-terra-pushes-the-cost-efficiency-frontier)). About 10x Luna's token price and Plus quota use, so not a Luna replacement. Needs an OMP probe first. |
| `claude-opus-5-5`, `sonnet-5-5`, `haiku-5-5`, `fable-5-2` | none; Opus 5.6 unconfirmed | Keep | Anthropic "paused the general release of new frontier models" ([Amodei essay](https://darioamodei.com/post/we-must-pace-the-frontier-part-2), vendor, quoted via an aggregator). |
| `xai-oauth/grok-4.7`, `grok-build`, `grok-composer-2.5-fast` | Grok 4.8 not released | Keep | No ID, price or benchmark as of Dec 2-3 ([aiprimetech](https://aiprimetech.io/blog/grok-4-8-xai-models-explained/), independent aggregator). |
| `typesafe/jev-1.14.0` + fallbacks; `openrouter/liquid/d1.2` | none | Keep | Jev 1.14 and d1.2 are newest ([Jev](https://docs.typesafe.ai/models), [Liquid](https://docs.liquid.ai/lfm/models/d1), vendor docs). |

## GLM-5.4 on the plan key

Exact error, reproduced by the orchestrator and the probe: `omp -p --no-session --mode json --model mistral/zai-glm-5-4 --thinking low "Reply with exactly: ok"` returns

`403 Model zai-glm-5-4 is not available for API key with scope APIKeyScope.vibe (type=api_key_scope_not_allowed param=1912)`

about 0.3 s after the request; then `retry_fallback_applied` -> `anthropic/claude-sonnet-5-5` answered. `omp models`
lists the model, but listing is not entitlement. A 5.4 primary would therefore send every `default` turn to the
Sonnet fallback and kill the `task`/`review` hops.

**After a fresh `/login mistral` (owner, 2026-12-07 evening):** same 403, same `APIKeyScope.vibe`. `/login mistral` mints
a vibe-scope key by design, so re-logging in cannot change this; only Mistral adding GLM-5.4 to the Vibe scope can.

Probe facts (omp 19.4.8, `--thinking high`, n=3 tool runs, small fixture; all 8 "GLM-5.4" runs were Sonnet fallbacks and
measure nothing about 5.4):
- GLM-5.3 re-measured: tool wall median **6.3 s** (5.3-7.1), TTFT **580 ms**; matches the earlier 7.6 s / 643 ms within
  noise. 3/3 verified. Sonnet 5.5 baseline 9.4 s, 1135 ms.
- Cache: GLM-5.3 hit **99.9%** on calls 2-3 at both ~30k and ~103k tokens (cacheRead 30,080 and 103,040+). The
  prefix-cache misses in [MISTRAL-BUDGET-2026-11.md](MISTRAL-BUDGET-2026-11.md) (2026-11-11) were intermittent and on
  180-480k prompts, so 3 calls at 103k did not reproduce them but do not rule them out.
- Chat n=2: one run contradicted itself in the risk paragraph (said `median([1,2,3,4])` gives 2.5 "by luck"; it gives
  2.0). Directional only.
- Image: 5.3 is text-only; `read` answered through an unidentified vision sidecar.
- `mistral/zai-glm-latest` and `mistral/glm-5-latest` work; [INFERENCE from catalog name] they are 5.3 aliases.
- Spend about $0.60 list; Mistral share $0.27 of the Vibe allowance. No 402/429 in the streams.

Independent view of 5.4 (Artificial Analysis v5.0.2, via [AA](https://artificialanalysis.ai/models/glm-5-4) and
[orcarouter](https://www.orcarouter.ai/blog/glm-5-4-aa-score-42), secondary): Intelligence Index 42 vs 32 for 5.3,
vs Opus 5.5 59.1 and GPT-6.2 Astra 61.8; time per task 15.1 vs 23.6 min. Always-on thinking (`medium`, `none`, `xhigh`
error; use low/high/max) and heavy verbosity ([atomicagent](https://atomicagent.io/blog/glm-5-4-vs-deepseek-v4/),
secondary). Vibe allowance coverage for 5.4 is unconfirmed by Mistral.

Other routes to GLM-5.4, none probed:
- **Second Mistral provider with a console key.** OMP supports a full custom provider (own id, `baseUrl`, `apiKey`;
  `omp://models.md`, "Full custom provider"), so a `mistral-api/zai-glm-5-4` entry can sit beside the vibe-scope
  `mistral` login without replacing it. A chain `mistral-api/zai-glm-5-4` -> `mistral/zai-glm-5-3` -> Sonnet would spend
  the separate $15 Included API usage first. Unknown: whether a console key is allowed GLM-5.4, whether the $15 covers
  third-party models, and what an exhausted API pool returns with PAYG off. Needs an owner-created key and one probe.
- **OpenRouter** lists `openrouter/z-ai/glm-5.4` ($1.4 / $4.4, cached $0.26, images). The OpenRouter key is prepaid credit
  funded for `judge` fallbacks only; a default there is real per-token spend with no monthly cap.
- **Z.ai Coding Plan** has had 5.4 since 11-23 ([blog](https://z.ai/blog/glm-5.4), vendor): a new paid subscription.
- Any 5.4 entry needs an effort pin (`:low`/`:high`/`:max`): `defaultThinkingLevel: auto` can send `medium`, which 5.4
  rejects.

## Should the default be GLM-5.4?

Not now, and the data says 5.3 vs 5.4 is not the real default problem. Lubuntu forensics (Omarchy is measured in
"Omarchy results" below; the Mac is unmeasured):
- **The default is a launch pad.** `zai-glm-5-3` is 7.0% of main turns (372 of ~5,310). 43 of 51 main sessions started on
  it, 11 ran a real GLM turn, 36 left; median 29 s to first switch. First-switch targets (48): Sonnet 5.5 22, Opus 5.5 12,
  Hydrogen 8, Gemini 3.8 Flash 4. Sessions starting on GLM spent 9% of turns on it.
- **Allowance, not quality.** 26 `billing_vibe_budget_exhausted` 402s in 17 sessions, 11-13..11-28. On 11-13 the default
  fell to Hydrogen / Gemini 3.8 Flash (pre-v44 chain, 159 / 24 turns); from 11-14 to 11-30 it ran on Sonnet (338 fallback
turns, 37% of all Sonnet turns). Pool ran out 11-13, driven by Omarchy (measured, see "Omarchy results": about $105 of
$108.69 recorded there by the first 402). None since 12-01. Lubuntu projects about $4.5 for December.
- **No quality failure seen.** 3 aborts in 372 turns (0.8%); edit errors 2/23, same as Opus (7.6%) at this n; no switch
  followed a GLM error.
- **Image gap, smaller than it looks.** The recurring "[Image] fill up the cart" workflow is ~12 of 43 GLM-start sessions,
  but only 4 image events in 2 sessions reached GLM (both hit a 402 that turn); in the rest the owner switched model before
  sending the image. An image-capable default would remove that switch; whether the owner would stay on it for
  browser-heavy cart work is unmeasured.
- If entitled, 5.4 is a like-for-like upgrade of the launch pad (same price, +10 AA, sees images), conditional on an OMP
  probe. It is not a model to stay on for heavy coding (42 vs Opus 59).

Anthropic meter weekly peaks (this machine, account-level; 5h / 7d), week starting:

| Week | 5h | 7d | Note |
|---|---|---|---|
| 10-12 | .94 | .64 | |
| 10-19 | .92 | .83 | |
| 10-26 | .55 | .51 | |
| 11-02 | .77 | .72 | |
| 11-09 | .65 | .72 | |
| 11-16 | .67 | .57 | |
| 11-23 | .90 | .89 | default on Sonnet fallback (Mistral 402) |
| 11-30 | .65 | .73 | |

The 11-23 week (default on Sonnet) is within the October range (10-19: 7d .83; 5h .94 and .92 in October), so 2.5 weeks of
Sonnet-as-default did not clearly raise Claude load. That weakens "keep the default off the Claude pool" as a capacity
argument; it remains the owner's stated preference. Current (12-07): 5h 4%, 7d 8%.

## Omarchy results (2026-12-07)

Run locally on Omarchy (omp 19.4.8), window 2026-11-03..12-08 UTC. Per-role fit from the same data:
[USAGE-STATS-ROLE-FIT-2026-12-07.md](USAGE-STATS-ROLE-FIT-2026-12-07.md).

`scripts/default-usage.py` (main sessions, same window; Lubuntu column from the section above):

| | Omarchy | Lubuntu |
|---|---|---|
| Nov main turns by model | Opus 5.5 51.0%, Sol 6.2 12.3%, GLM-5.3 12.3%, Sonnet 5.5 9.9% (n=10,912) | GLM 7.0% (372 of ~5,310) |
| Dec main turns | Opus 5.5 100% (508 turns); GLM 0 | n/a |
| Main sessions started on default / with a real default turn | 57 of 83 / 9 | 43 of 51 / 11 |
| Median seconds to first switch | 36 (Dec: 11) | 29 |
| `402 billing_vibe_budget_exhausted` | 11-13..11-27 (24 turns: 21 main, 3 sub) | 11-13..11-28 |

- First-switch targets (Omarchy): Opus 5.5 35, Sonnet 5.5 11, Gemini 3.8 Flash 4, other 3.
- GLM context on default turns: p50 273k, p90 477k tokens; 993 turns above 150k, 885 above 200k; 0 compactions on GLM.
- Opus, not GLM, is the Omarchy main chair; the default is a launch pad here too.
- **Owner statement (2026-12-07): GLM-5.3 was unusable from mid-November until about 2026-12-04** because the Mistral Vibe
  allowance ran out through bad prompt caching. So the Omarchy November-December numbers (GLM 0 of 508 Dec main turns,
  36 s launch pad, 402 on 11-13..11-27) describe an unavailable default, not a rejection of it. Omarchy's stats.db has no
  Mistral request 11-28..12-07, so the ~12-04 recovery is not visible there; the default question needs fresh December
  data on all machines. Details: [default row and Decision 1](USAGE-STATS-ROLE-FIT-2026-12-07.md#role-fit-table).
- Related findings in the same doc: owner manual Sonnet-to-Opus switches of `task` workers had no measured outcome gain
  ([Were the Opus switches warranted?](USAGE-STATS-ROLE-FIT-2026-12-07.md#were-the-opus-switches-warranted)); the picker
  Int and Frontier chart source ([Model picker Int](USAGE-STATS-ROLE-FIT-2026-12-07.md#model-picker-int-and-frontier-chart));
  a recommended second `critical` fallback hop, not applied
  ([Second fallback for `critical`](USAGE-STATS-ROLE-FIT-2026-12-07.md#second-fallback-for-critical-recommendation-not-applied)).

**Mistral spend (omp-recorded, `scripts/omp-spend.sh mistral`):**

| | Nov | Dec 1-7 |
|---|---:|---:|
| Lubuntu | $12.33 | $1.01 |
| Omarchy | about $105 | $0.00 |

- Omarchy 11-10 alone was $52.57, with 690 of its 766 calls over 150k prompt tokens; 95.5% of the month came from
  `phone-based-agent`. Omarchy crossed $100 on 11-10 and saw its first 402 on 11-13.
- **Measured, replacing the earlier inference:** fleet November is Lubuntu $12.33 + Omarchy about $105, about $117,
  and Omarchy alone had recorded $105.07 against the $108.69 cap at the first 402. Omarchy drove the exhaustion. The
  Mac is still unmeasured, so $117 is a floor.
- `scripts/omp-spend.sh` exits 123 when a provider has no calls in the window (an xargs/grep no-match) but prints the
  correct $0.00 total.

**Probes and meters, Omarchy, 2026-12-07:**
- GLM-5.4: same `403 ... api_key_scope_not_allowed`; the run fell back to Sonnet 5.5.
- `scripts/check-live.sh`: all 11 keys OK.
- `omp usage` (evening): Anthropic Max 5x 5h 17% / 7d 10%; Codex Plus 0% / 0%; xAI SuperGrok weekly 28%.

## Not verified

- Mistral dashboard (admin.mistral.ai) unread: no December Vibe usage figure; no confirmation 5.4 is inside the Vibe allowance.
- The Mac is unmeasured, so fleet spend is a lower bound (Lubuntu + Omarchy only). State on 2026-12-07 from Lubuntu:
  both `active` on Tailscale; `ssh nemanja@nemanja-omarchy` -> `Permission denied (publickey)` (no Lubuntu key
  authorized there; Omarchy was then measured by running the scripts locally), `tailscale ssh` -> unknown host key; the
  Mac -> port 22 `Connection refused` (Remote Login off), `tailscale ssh` closed. Run the analysis locally on the Mac
  (see "Run on the other machines").
- No GLM-5.4 run exists: TTFT, cache, image and edit behaviour untested.
- Anthropic Max-plan claims (Max $100/5x, "Ultra" rename, Fable "up to half your weekly limit") are secondary
  ([intuitionlabs](https://intuitionlabs.ai/articles/claude-max-plan-pricing-usage-limits)); claude.com/pricing was not fetched.
- AA figures for GPT-6.2 Sol, Hydrogen, Sonnet 5.5 on 5.4 comparisons were not found; no 5.4 prose-quality evidence.
- `scripts/check-live.sh` was run on Omarchy only (all 11 OK); not on Lubuntu (needs ruby, absent) or the Mac.

## Re-check

- GLM-5.4 vibe entitlement, monthly or when Mistral announces it:
  `omp -p --no-session --mode json --model mistral/zai-glm-5-4 --thinking low "Reply with exactly: ok"` (success = no 403 and
  `message_end` reads `mistral/zai-glm-5-4`). Then a no-`medium` effort pin and an OMP tool/cache/image probe.
- Grok 4.8 around 2026-12-14; `grok-build` / `grok-composer-2.5-fast` ids still resolve after the Cursor merge (Nov 30)
  and the next omp update.
- Opus 5.6 / Haiku 5.6 around 2026-12-21; re-check Mistral docs for GLM-5.3 / 5.3 Flash deprecation in 2-4 weeks.
- December Vibe usage and Omarchy's December omp spend (decision trigger below).

## Run on the other machines

The Lubuntu numbers above come from `scripts/default-usage.py` (read-only, stdlib Python 3.9+; prints tables, no prompt
text). On Omarchy and the Mac, after `git pull`:

```bash
python3 scripts/default-usage.py --since 2026-11-03            # this machine, Nov and Dec split by month
python3 scripts/role-fit-stats.py --since 2026-11-03             # per-role model fit, this machine
scripts/omp-spend.sh mistral 2026-12-01                          # December Mistral spend per day
omp -p --no-session --mode json --model mistral/zai-glm-5-4 --thinking low "Reply with exactly: ok" | grep -c 'api_key_scope_not_allowed'   # >0 = still blocked
```

Compare their sections (2) 402 dates, (4) Mistral spend, and (1) default share with Lubuntu's. Add the December Vibe Code
figure from https://admin.mistral.ai/subscription. Baselines (omp-recorded Mistral): Lubuntu Nov $12.33, Dec 1-7 $1.01;
Omarchy Nov about $105, Dec 1-7 $0.

## Decision

**Superseded 2026-12-07 (later the same day):** all three machines are now measured, and the default options below are
closed in [FINAL-RECOMMENDATIONS-2026-12-07.md](FINAL-RECOMMENDATIONS-2026-12-07.md): GLM-5.3 worked from 12-01 (no
December 402 anywhere), it stays a launch pad when available, and the recommendation is an Opus 5.5 `default` (not
applied).

- No change, no snapshot bump. Keep every `zai-glm-5-3` entry, `zai-glm-5-3-flash`, `mistral-large-4`. The requested
  GLM-5.3 -> 5.4 swap is blocked by the 403, also after a fresh login.
- Keep `mistral/zai-glm-5-3` as default for now. If GLM-5.4 becomes entitled on the Vibe key, it is a like-for-like
  upgrade of the launch pad (same price, +10 AA, sees images), after an OMP probe and with an effort pin.
- Open for the owner, once the Mac number is in: (a) keep GLM-5.3; (b) GLM-5.4 through a second Mistral
  provider on a console key (the $15 API allowance first, then GLM-5.3 on Vibe); (c) GLM-5.3 Flash default (image input,
  about 9x cheaper, AA 27.8 vs 31.7; `DEFAULT-ROLE-EVALUATION.md`'s own trigger for a text-only default that annoys);
  (d) Sonnet 5.5 primary with GLM-5.3 behind it; (e) GLM-5.4 on OpenRouter credit. If December's Vibe usage is on
  track to exhaust again, (a) is off the table: either cap Omarchy's Mistral use or pick (c) or (d).
- Omarchy numbers are in: December Mistral spend is $0 on Omarchy (Dec 1-7; Lubuntu $1.01) and its default turns are 0 of
  508, but that is not evidence the allowance is safe: per the owner GLM-5.3 was unusable until about 12-04, so December
  traffic never exercised it. Option (a) stays allowed by the trigger above only until fresh December data exists. The
  November exhaustion was one Omarchy habit (a 12-hour `phone-based-agent` run on 11-10, cache misses on long prompts), so
  it can recur without notice; the v38.1 `f150000` compaction cap is the existing guard.
- GLM quality evidence is weaker on Omarchy than on Lubuntu: edit errors 29.1% (25 of 86) vs Lubuntu's 2 of 23, and the
  owner leaves the default in a median 36 s. See [USAGE-STATS-ROLE-FIT-2026-12-07.md](USAGE-STATS-ROLE-FIT-2026-12-07.md).
  The decision still waits on the Mac and the owner.
- OpenAI, Anthropic, xAI, judge: keep all; `gpt-6.1-terra` is an optional hop pending a probe.
