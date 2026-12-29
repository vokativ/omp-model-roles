# Model refresh, 2026-12-29 (v47)

Question: update the OpenAI and Anthropic models in the snapshot to the latest where possible.
Scope: only OpenAI and Anthropic entries; no Google/xAI/Mistral/judge changes. Method: `omp models`
on omp 19.8.14, live entitlement probes, and a short web pass. Meters before: Codex Plus 5h 0% /
7d 3%; Anthropic Max 5x (Lubuntu) 5h 0% / 7d 12%.

## Verdicts

| Snapshot v46 entry | Newer available | Verdict | Why |
|---|---|---|---|
| `anthropic/claude-sonnet-5-5` (default/smol/task/vision/security) | `claude-sonnet-5-6` (released 12-22) | **Swap to 5.6** | Entitled and answering on Lubuntu. AA Intelligence Index v5.1: 59 vs 52 for 5.5 ([sentientarc](https://sentientarc.com/blog/claude-opus-5-6-and-sonnet-5-6), secondary). Same price ([Anthropic](https://www.anthropic.com/claude-opus-5-6-and-sonnet-5-6), vendor). |
| `anthropic/claude-opus-5-5` (slow/plan, Fable model-level chains ×3) | `claude-opus-5-6` | **Swap to 5.6** | Entitled on Lubuntu. AA v5.1 first at 65 (max effort); Terminal-Bench-Science 79.3% vs 58.7% ([llm-stats](https://llm-stats.com/blog/research/claude-opus-5-6-sonnet-5-6-launch), secondary). Same price. |
| `anthropic/claude-haiku-5-5` (commit/advisor/tiny/widget) | none | Keep | No Haiku 5.6 in the catalog. |
| `anthropic/claude-fable-5-2` (sage) | none | Keep | Latest Fable. |
| `openai-codex/gpt-6.2-sol` (review/critical primaries; slow/plan/task/vision/sage hops) | `gpt-6.3-astra` only (different tier; no 6.3 Sol) | Keep | No newer Sol in the catalog; Astra is not a Sol substitute. `gpt-5.6-sol` exists for ChatGPT Work but is not in the omp Codex catalog. |
| `openai-codex/gpt-6.1-sol` (security hop) | none | Keep | |
| `openai-codex/gpt-6-luna` (smol/commit/advisor/tiny hops) | `gpt-5.6-luna` | **Swap to 5.6-luna** | Entitled and answering on Plus (probe, 2026-12-29). OpenAI's current Luna line is GPT-5.6 Sol/Terra/Luna; GPT-5.6 Luna remains available in Work and Codex ([OpenAI Help](https://help.openai.com/en/articles/20001354-gpt-5-6-in-chatgpt-codex-and-the-api), vendor). 272K context, same thinking levels. |

Not adopted: `gpt-6.3-astra` (no role uses Astra), `gpt-6.1-terra` (still no OMP probe, see
[MODEL-REFRESH-2026-12-07.md](MODEL-REFRESH-2026-12-07.md)).

## Probes (2026-12-29)

- `openai-codex/gpt-5.6-luna`, `gpt-6.3-astra`, `gpt-6.2-sol`: all answered with their own model
  id on this machine (`--thinking low`, "Reply with exactly: ok").
- `anthropic/claude-sonnet-5-6`, `claude-opus-5-6`, `claude-haiku-5-5`: answered with their own
  model id on Lubuntu over ssh (the Omarchy Anthropic login is expired, see below).
- `anthropic/claude-fable-5-2`: one probe answered as Fable 5.2; a second fell back to Opus 5.5
  (`retry_fallback_succeeded`, transient — the model-level chain absorbed it). No config change.

## Risks and caveats

- **Opus/Sonnet 5.6 regressions:** below 5.5 on documents/slides/spreadsheets and on long
  thousands-of-file jobs ([satyajit](https://ai.satyajit.si/articles/claude-opus-5-6), secondary);
  Anthropic self-reports a few regressions too ([llm-stats](https://llm-stats.com/blog/research/claude-opus-5-6-sonnet-5-6-launch)).
  Max effort doubles cost without score gain ([Vals AI](https://www.vals.ai/research/claude-opus-sonnet-5-6-evaluation));
  `defaultThinkingLevel: auto` stays.
- No OMP review/tool benchmark was run for 5.6 or 5.6-luna (entitlement probes only). Revert to
  5.5 / 6-luna per role if output quality regresses.
- **Anthropic login was expired on Omarchy** (disabled 4d15h); the owner re-logged in mid-apply and
  `claude-opus-5-6` then answered on Omarchy. Lubuntu's token warned of expiry within ~9h of the apply.
- Mac not updated (not requested).
- Luna lineage note: OpenAI's naming mixes GPT-5.6 and GPT-6.x lines; `gpt-5.6-luna` is the
  current cheap Codex Luna per OpenAI's Help Center and the only newer Luna in the catalog.
