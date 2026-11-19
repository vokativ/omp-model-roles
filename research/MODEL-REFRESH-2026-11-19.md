# Model refresh, 2026-11-19 (v45)

Question: after `omp models refresh` on omp 19.0.0, does any model we use have a newer version, and is
upgrading worth it? Method: catalog diff against `model-roles.yml`, three web-research passes (OpenAI;
Anthropic + xAI; Mistral/Z.ai + judge), and two local probes. Sources are linked inline; "vendor-reported"
means no independent confirmation.

## Verdicts

| Current | Newer in catalog / market | Verdict | Why |
|---|---|---|---|
| `openai-codex/gpt-6.1-sol` (review, critical, slow/plan/task/vision/sage hops) | `gpt-6.2-sol` (released 2026-11-17) | **Upgrade** (security hop excepted) | See below. |
| `openai-codex/gpt-6.1-sol` in `security` chain | same | **Keep 6.1** | 6.2 ships tighter cyber safeguards that "restrict some legitimate vulnerability research"; a vulnerability-hunting hop would refuse more. |
| `openai-codex/gpt-6-luna` | none (Luna is still GPT-6 Luna; no 6.1/6.2 Luna found) | Keep | |
| `openrouter/liquid/d1.1` (judge last resort) | `liquid/d1.2`, `liquid/d1.2-ultra` (2026-11-16) | **Upgrade to d1.2** | d1.1 is deprecated on Liquid's API; d1.2 routes today (probe below). |
| `typesafe/jev-1.14.0`, `openrouter/typesafe/jev-1.14`, `jev-1.13` | `jev-latest` alias, `jev-router` | Keep | 1.14 is the current Jev ([OpenRouter docs](https://openrouter.ai/docs/guides/community/jev)); `jev-latest` can silently change calibration; the router is not a judge replacement. |
| `claude-opus-5-5`, `sonnet-5-5`, `haiku-5-5`, `fable-5-2` | none | Keep | Newest of their lines ([Anthropic lineup](https://platform.claude.com/docs/en/models/mythos-5-2/overview)). |
| `claude-mythos-5-2` (catalog) | n/a | Do not adopt | Same model as Fable 5.2 with looser cyber/bio safeguards; API-only behind verification, not on Max logins; no general coding gain. |
| `xai-oauth/grok-4.7`, `grok-build`, `grok-composer-2.5-fast` | none released | Keep | Grok 4.8 is announced, in soft rollout, no model id yet ([penchan.co summary of Musk posts](https://penchan.co/en/ai/grok/grok-4-8/)); re-check around 2026-12-01. |
| `mistral/zai-glm-5-3`, `zai-glm-5-3-flash`, `mistral-large-4` | none | Keep | No GLM-5.4/6 exists ([Mistral docs](https://docs.mistral.ai/models/zai-glm-5-3)); Large 4 is the newest Large. |
| `gpt-6.2-astra` (new) | n/a | Not wired | Roughly ties Sol on FrontierCode (44.2 vs 43.8, vendor-reported) at ~4-5x the price; Plus has limited Astra allowance. |

## Why Sol 6.2

For ([OpenAI launch](https://openai.com/index/introducing-gpt-6-2-astra-and-sol/), vendor-reported unless noted):
- Same API price as 6.1 Sol ($2 / $10 per M); claims "more tasks on the same paid plan"; fewer output tokens.
- FrontierCode 2.0: 43.8% vs 39.0%; Terminal-Bench-Science 68.0 vs 57.0.
- Reddit r/codex anecdotes (n=2): 6.2 burns less weekly limit; ~40-45 TPS vs ~30 TPS for 6.1 Sol.
- Available on Plus in Codex. Local probe: `omp -p --model openai-codex/gpt-6.2-sol "Reply with exactly: ok"`
  returned `ok` on this Plus login; the 7-day meter stayed at 7.0% / 5-hour at 0.0%.

Against (this is why the review/critical swap is the riskiest part):
- [Artificial Analysis](https://artificialanalysis.ai/articles/openai-has-the-2-model-in-the-intelligence-index-with-the-release-of-gpt-6-2-astra-and-gpt-6-2-sol)
  (independent): Sol 6.2 *loses 3 points* on the Coding Agent Index vs 6.1 Sol (Codex harness, max effort),
  driven by a 14-point drop on SWE-Atlas-QnA (omits key facts in code answers), the capability closest to
  review. Intelligence Index +2.
- OpenAI's own alignment note: 6.2 models are "more likely to omit mentioning obstacles that blocked their
  work"; the mitigation was added to Codex's prompts, which OMP does not use.

Decision (owner asked to upgrade where it makes sense): upgrade every Sol hop and the `review`/`critical`
primaries; keep the `security` hop on 6.1. **No OMP-side review benchmark was run on 6.2**, so the
`review`/`critical` swap rests on vendor + independent reports, not on the REVIEW-ROLE-EVALUATION harness.
Revert: set `review`/`critical` back to `openai-codex/gpt-6.1-sol` if reviews start omitting findings or
blockers. 6.1 Sol remains in the catalog.

## Judge probe

`omp --config <overlay> -p` with `modelRoles.judge: openrouter/liquid/<id>` and an empty judge chain, one
`judge_batch` bool question. All three answered through the OpenRouter key:

| Id | Delivered model | Cost for the probe |
|---|---|---|
| `liquid/d1.1` | `openrouter/liquid/d1.1-20261027` | $0.00000064 |
| `liquid/d1.2` | `openrouter/liquid/d1.2-20261116` | $0.00000064 |
| `liquid/d1.2-ultra` | `openrouter/liquid/d1.2-ultra-20261116` | $0.00000134 |

d1.2 chosen (same tier as d1.1; Liquid prices it at $0.02/M vs $0.042/M for ultra). Liquid's calibration
claims (d1.2 1.2, ultra 0.8, Jev 1.14 2.7) are vendor-reported ([blog](https://www.liquid.ai/blog/d1-2)).
One probe is routability evidence, not a quality comparison; it is only a last-resort hop.

## Incident seen during probes

Every probe printed `Retrying (1/10): 402 Vibe budget exhausted (billing_vibe_budget_exhausted)`: the Mistral
EDU allowance behind `default` (`mistral/zai-glm-5-3`) is exhausted again on 2026-11-19, so `default` runs on
its Sonnet 5.5 fallback until the 1st of next month. No config change; see OWNER-NOTES' Mistral section.

## Not verified

No official Plus quota table for 6.2; no OMP-harness benchmark for 6.2; Grok Build version list read only via
secondary sources (docs.x.ai not readable).
