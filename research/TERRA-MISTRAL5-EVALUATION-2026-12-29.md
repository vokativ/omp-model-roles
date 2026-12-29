# GPT-6.1 Terra and Mistral 5, 2026-12-29 (v48)

Applied in v48: `openai-codex/gpt-6.1-terra` replaces `openai-codex/gpt-6-luna` in the `smol` chain only.
Not applied in v48: moving Terra ahead of GLM-5.3 Flash, and any Mistral 5 hop. **Superseded by v49 the same day:** the
owner accepted the preview terms and Mistral 5 was adopted, see [MISTRAL5-VISION-2026-12-29.md](MISTRAL5-VISION-2026-12-29.md).

## Published evidence

Artificial Analysis (independent), read 2026-12-29. Intelligence Index v5.1.1; Coding Agent Index v2.1, where each model
runs in a different harness (12-22 snapshot, via a secondary mirror).

| Model | Intelligence, max effort | Coding Agent | API $/M in / cached / out |
|---|---|---|---|
| GPT-6.1 Terra | 47 (low 25, medium 34, high 38) | 48.6 | 1.00 / 0.05 / 5.00 |
| Mistral 5 Flash | 37 | 43.1 | 0.21 / 0.025 / 0.60 |
| Mistral 5 Nano | 34 | 31.3 | 0.105 / 0.0125 / 0.30 |
| GLM-5.3 Flash | 26 | 38.9 | 0.15 / 0.03 / 0.50 |
| GPT-6 Luna | 24 (low 9, medium 16, high 19) | 25.9 | 0.10 / 0.01 / 0.50 |
| Mistral Large 4 (high) | 24 | 40.6 | not collected |
| GLM-5.3 | N/A | 40.1 | 1.40 / 0.14 / 4.40 |

Sources: [Terra vs Luna](https://artificialanalysis.ai/models/comparisons/gpt-6-1-terra-vs-gpt-6-luna),
[Mistral 5 Flash](https://artificialanalysis.ai/models/mistral-5-0-flash),
[Coding Agent mirror](https://atlas.kevinhu.io/benchmarks/aa-coding-agent-index-v2-1).

Plus quota ([OpenAI pricing](https://learn.chatgpt.com/docs/pricing), vendor): Terra 35-285 local messages per 5h, Luna
350-3,000; Terra costs 10x Luna's credits per input or output token and half of Sol 6.2's.

## OMP probes (Omarchy, omp 19.8.14)

Task: fix a two-file LRU/TTL cache and memoizer to match their docstrings, scored by 9 hidden checks. Check `i`
(keyword-argument order) is not stated in the docstrings, so missing it is not counted as a real miss. The first
batch (3 runs per model at `high`) did not log which check failed. Every run was served by the requested model.

| Model | Runs (high + low) | Score of 9, high; low | Runs with a real miss | Tool errors | Wall s |
|---|---|---|---|---|---|
| Mistral 5 Flash | 3 + 3 | 9 9 9; 9 9 9 | 0 | 4 | 39-87 |
| Mistral 5 Nano | 3 + 3 | 9 9 9; 8 9 9 | 0 | 1 | 44-84 |
| GPT-6.1 Terra | 5 + 2 | 8 8 8 8 8; 8 8 | 0 of the 4 logged; other 3 missed one unlogged check | 0 | 43-77 |
| GLM-5.3 | 3 + 0 | 9 9 8 | unknown for the 8 | 7 | 34-58 |
| GLM-5.3 Flash | 5 + 3 | 6 8 8 8 8; 5 8 7 | at least 3 of 8 | 40 | 35-111 |

- List-price cost per run: Mistral 5 Flash about $0.01, Nano $0.006-0.012, Terra $0.017-0.038, GLM-5.3 $0.06-0.08,
  GLM-5.3 Flash $0.010-0.042.
- Plus 5h meter went from 1% to 9% across about 9 Terra bug fixes (whole-account reading, so an upper bound).
- Commit subject, `low`, n=3, median wall: Haiku 1.6 s, GLM-5.3 Flash 1.9 s, Luna 2.0 s, Nano 2.5 s. All usable.
- Simple bar-chart image, `low`, n=2: Mistral 5 Flash, Nano and Large 4 all correct.
- Both Mistral 5 models accept `minimal`, `low`, `medium`, `high`, `xhigh` and `auto` on the plan key. No 400 or 403.
- One small Python task: directional only. No long-context, long-session or compaction test was run.

## Findings

- **Terra vs GLM-5.3 Flash in `smol`:** Terra first on quality. A wrong edit from GLM Flash is not an error, so the
  chain does not catch it. Against: when Anthropic is exhausted, Plus also carries `slow`, `plan`, `task` and `vision`.
  Plus is metered, so `usageAwareFallback` can skip it when low; Mistral is not.
- **Mistral 5 fits as fallbacks, not primaries:** Flash for the GLM-5.3 Flash hop in `smol`, the GLM-5.3 hop in
  `default` (Flash reads images, GLM-5.3 does not) and possibly the Large 4 hop in `vision`; Nano for the GLM-5.3 Flash
  hop in `tiny`. If Mistral 5 Flash is adopted in `smol`, keep it ahead of Terra: separate pool, no real misses here.
- **Not proposed:** `commit` and `advisor` (Luna is fine), `task` and `review` (GLM-5.3 did well; Flash untested there).

## Blocking caveat: Public Preview terms

Mistral 5 Flash and Nano are Public Preview (released 2026-12-17). Per
[Mistral's lifecycle policy](https://docs.mistral.ai/inference/model-lifecycle), preview models do not support data
collection opt-out or Zero Data Retention, allow silent updates, may be retired before GA, and get 1 month's notice.
GLM-5.3, GLM-5.3 Flash and Large 4 are GA. Owner approval is needed before a hop sends repository content to them.

Other limits: a third-party report says both models regularly emit tool calls when asked for a compaction summary
([maki #2043](https://github.com/tontinton/maki/pull/2043)). Mistral says third-party harness use counts toward the API
allowance, not Vibe ([subscriptions](https://docs.mistral.ai/admin/billing-usage/subscriptions)); which one this key
draws from was not checked, and it affects the existing GLM hops equally.
