# Mistral 5 adoption tests: vision and compaction, 2026-12-29 (v49)

Follows [TERRA-MISTRAL5-EVALUATION-2026-12-29.md](TERRA-MISTRAL5-EVALUATION-2026-12-29.md). The owner accepted
Mistral's Public Preview terms (no data-collection opt-out, silent updates) on 2026-12-29. Adopted in v49 as fallbacks:
Mistral 5 Flash in `default`, `smol` and `vision`; Mistral 5 Nano in `tiny`.

## Vision: Mistral 5 Flash vs Large 4

Seven generated screenshots with known answers, 39 scored fields per pass: settings UI, 24-row table, code, line chart,
10 px low-contrast IDs, before/after card, arrow diagram. Three passes per effort, no tools, omp 19.8.14 on Omarchy.
Every call was served by the requested model.

| Model, effort | Correct fields | Median s | Slowest s | List $ per image |
|---|---|---|---|---|
| Mistral 5 Flash, low | 113/117 | 2.7 | 5.6 | 0.0005 |
| Mistral 5 Flash, high | 114/117 | 2.9 | 5.1 | 0.0005 |
| Mistral Large 4, low | 113/117 | 4.3 | 8.0 | 0.0018 |
| Mistral Large 4, high | 114/117 | 6.1 | 112.8 | 0.0031 |
| Sonnet 5.6, low (one pass, reference) | 39/39 | 2.0 | 4.2 | 0.0117 |

- Both Mistral models failed the same field in all 6 passes: an ID mixing `0/O`, `1/l/I` and `5/S` in tiny grey text.
  Flash also got one build hash wrong; Large 4 missed one node in the arrow diagram.
- Verdict: equal accuracy, Flash faster and about 4-6x cheaper. Neither is reliable for copying ambiguous IDs.
- Limits: synthetic images, no photos, handwriting or full-page 4K screenshots.

## Compaction on Mistral 5 Flash

A third-party report said Mistral 5 emits tool calls when asked for a compaction summary. Two runs with the trigger
forced to 28k tokens each compacted once (`handoff`), stayed on Mistral 5 Flash, and returned all six facts correctly,
including those read before the compaction. n=2, short sessions. `mistral/mistral-5-flash` gets the same `f150000`
trigger as GLM-5.3, because its 1M window also ignores `extendedContext: false`.

## Revert

In `retry.fallbackChains`: `default` -> `mistral/zai-glm-5-3`; first hop of `smol` and `tiny` ->
`mistral/zai-glm-5-3-flash`; `vision` hop 2 -> `mistral/mistral-large-4`. Re-check when Mistral 5 reaches GA or gets a
retirement notice (preview models get 1 month).
