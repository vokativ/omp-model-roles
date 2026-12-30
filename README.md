# OMP model roles: a reasoned setup you can adapt

**Snapshot: 2026-12-29 · v51**. Stale after ~4-6 weeks, or right away if
a model below is missing from `omp models`.

This is the owner's [OMP](https://github.com/can1357/oh-my-pi) role and fallback configuration
([model-roles.yml](model-roles.yml)), with the reasoning behind every pick. It assumes seven logins.
If your subscriptions differ, don't copy it as-is: keep the reasoning and swap the models, as
described below. The **built-in roles** are the part worth reusing. The **custom roles** and agents
fit the owner's own workflow and are optional.

## Quick start: let your OMP do it

Open OMP in a clone of this repo and paste:

```text
Read README.md and follow its "Instructions for OMP" section. My subscriptions are:
<e.g. Claude Pro, ChatGPT Plus, no Google, no API keys>. Propose my setup, ask me
whether I want the optional custom roles, and apply nothing until I confirm.
```

## Instructions for OMP

1. **Inventory, read-only:** run `omp usage`, `omp models`, `omp models --kind judge`,
   `omp models --kind image`, `omp config get modelRoles --json`, and
   `omp config get retry.fallbackChains --json`. Only providers that show up there are usable.
2. **Built-in roles:** for each row of [the reference setup](#the-reference-setup-built-in-roles),
   keep the model if the user has its login. Otherwise follow
   [Swapping models by login](#swapping-models-by-login), and keep the [principles](#principles).
   If a referenced model is no longer in the catalog, substitute the closest current model from
   the same provider and tier, and say so.
3. **Custom roles:** explain [the optional custom roles](#optional-the-owners-custom-roles) in
   one line each, and include them only if the user says yes.
4. **Propose:** show the user's complete overlay as YAML in the same shape as `model-roles.yml`,
   with one line of reasoning per role and a list of everything dropped or substituted.
5. **Apply only after explicit confirmation:** merge the keys into the user's `config.yml`
   (see [Install](#install)) without touching unrelated settings. Never change logins, buy
   plans, or add API credit. Then run [Verify](#verify).

## Principles

- **Put the heavy roles on the biggest pool.** Each subscription has its own 5-hour/weekly meters.
  Here Claude Pro is the largest pool, but a small one, so Opus is pinned to medium effort and `smol`
  runs on Mistral. Frequent, cheap work (commit messages, titles, widgets)
  goes to small models so it doesn't drain the expensive pool.
- **Alternate providers in a fallback chain.** Hops on the same provider share one quota, so a
  depleted meter would take them all out together. Most chains use one entry per provider.
- **Match the tier.** Deep roles fall back to the depth model on each other subscription; cheap
  roles fall back to cheap models.
- **Review with a different model family than the author.** Claude writes the code, GPT reviews
  it (see the custom roles).
- **Measure in OMP, not on leaderboards.** Speeds below come from OMP tool-task probes on the
  owner's machine; the evidence is in [OWNER-NOTES.md](OWNER-NOTES.md) and `research/`.
- **Let OMP skip depleted accounts.** `retry.usageAwareFallback: true` with
  `usageReservePolicy: auto` skips an account that is near its limit before calling it.

## The reference setup (built-in roles)

| Role | Used by OMP for | Primary → fallbacks | Why |
|---|---|---|---|
| `default` | the main session | Sonnet 5.6 → Sol 6.2 → Mistral 5 Flash (`mistral/mistral-5-flash`) | Sonnet handles everyday work; Sol is the strong backup when Claude Pro runs out, and Mistral 5 Flash is the last resort. All three read images and use separate quotas. |
| `smol` | prewalk / plan-yolo execution target, agents bound to `@smol` | Mistral 5 Flash → Sonnet 5.6 → GPT-6.1 Terra → Grok 4.7 | Here `smol` implements after Opus has planned, so it needs a capable model. Mistral 5 Flash keeps that load off Claude Pro ([probes](research/TERRA-MISTRAL5-EVALUATION-2026-12-29.md)). |
| `slow` | deep reasoning (`@slow`), the `architect` agent | Opus 5.6 (medium) → Sol 6.2 → Grok 4.7 | Strongest depth model; medium effort limits quota burn on Claude Pro. Each fallback is the depth model of another subscription. |
| `plan` | the model used while plan mode is active | same chain as `slow` | Planning gets the same depth as `slow`. |
| `task` | `task` subagents | Sonnet 5.6 → Sol 6.2 → GLM-5.3 → Grok 4.7 | Kept over GLM-5.3 and Gemini 3.8 Flash after a head-to-head ([research](research/TASK-ROLE-EVALUATION.md)). |
| `vision` | inspecting images via `read` when the session model is text-only | Sonnet 5.6 → Sol 6.2 → Mistral 5 Flash → Grok 4.7 | Sonnet handles images natively, and so does `default`'s fallback. Mistral 5 Flash matched Large 4 on accuracy and was faster and cheaper ([test](research/MISTRAL5-VISION-2026-12-29.md)). |
| `commit` | `omp commit` messages | Haiku 5.5 (low) → Luna → Grok 4.7 | 5.6 s vs 44.8 s for Grok Build on the same commit. Short, bounded work. |
| `tiny` | session titles and small jobs; `sonic` subagents (override below) | Haiku 5.5 (low) → Mistral 5 Nano → Luna → Grok Composer 2.5 Fast | Cheapest capable model for frequent tiny calls. |
| `widget` | live widgets for background jobs | Haiku 5.5 (low) → Grok Composer 2.5 Fast | If unassigned, it resolves like `smol` (Mistral 5 Flash), which is more than status widgets need. |
| `advisor` | the per-turn advisor, **only if `advisor.enabled`** (off by default and here) | Haiku 5.5 (low) → Luna → Grok 4.7 | A cheap reviewer. It does nothing unless you enable it. |
| `judge` | semantic `find`, the `auto` thinking level, auto-prewalk, `judge()` in eval, smart stop detection | TypeSafe Jev 1.14 → OpenRouter Jev 1.14 → Jev 1.13 → Liquid d1.2 | Needs a native judgment API. No chat subscription includes one; see [Judge options](#judge-options). |

Overrides: `task.agentModelOverrides.sonic: "@tiny"` sends bundled `sonic` workers to Haiku
instead of Sonnet.

Other settings in the overlay:
- `extendedContext: false` caps Codex Sol at 500K, Luna at 272K, and Haiku at 100K to limit quota
  burn; 1M-context models are unaffected.
- `compaction.modelThresholds` compacts GLM-5.3 and Mistral 5 Flash at 150k, because turning off extended context
  doesn't shrink their 1M windows.
- `defaultThinkingLevel: auto` lets the judge pick the thinking effort per prompt.
- `update.auto: false` because an automatic update (omp 18.18.6) once dropped the
  `google-antigravity` provider; update deliberately instead.
- `generate_image.enabled: true` turns on image generation; no `image` role is set, so OMP picks the image model itself.
- `cycleOrder` sets the Ctrl+P order: `default`, `slow`, `sage`. `smol` stays available as a role but is omitted from the cycle because it shares `default`'s primary.

## Swapping models by login

| Login (owner's plan) | What it carries here | Without it |
|---|---|---|
| `anthropic` (Claude Pro) | `default`/`task`/`vision`/`security` on Sonnet, `slow`/`plan`/`sage` on Opus, `commit`/`advisor`/`tiny`/`widget` on Haiku | `default`/`slow`/`plan`/`vision` → Sol; `task` → Sol or GLM-5.3; `smol` → Mistral 5 Flash or Terra; `commit`/`advisor`/`tiny`/`widget` → Luna or Mistral 5 Nano. For optional `sage`/`security`, pick a replacement or omit the role. Remove the `anthropic/*` fallback entries and model-level chains. Claude Pro has a fifth of Max 5x's limits; on Max, `smol` can go back to Sonnet and `sage` to Fable. |
| `openai-codex` (ChatGPT Plus, $20) | `review`/`critical` primaries, Sol fallback hops, Terra in `smol`, Luna in `commit`/`advisor`/`tiny` | For `review`/`critical`, use Grok 4.7 or omit the roles. Remove the Codex hops from all chains. |
| `xai-oauth` (X Premium, $8) | last hop of most chains | Delete those hops. |
| `mistral` (Education plan, $5.99) | Mistral 5 Flash as `smol` primary and `default`/`vision` fallback, Mistral 5 Nano for `tiny`, GLM-5.3 for `task`/`review`. Mistral 5 is in Public Preview, which [has no data-collection opt-out](https://docs.mistral.ai/inference/model-lifecycle); if that matters to you, use GLM-5.3, GLM-5.3 Flash and Large 4 instead. | `smol` → Sonnet or Terra. Remove the `mistral/*` hops and compaction thresholds. |
| `typesafe` (prepaid API key) | `judge` primary | `judge` → `openrouter/typesafe/jev-1.14` (same price), or one of the other [judge routes](#judge-options). |
| `openrouter` (prepaid API key) | `judge` fallbacks only | Delete them and keep `judge` on TypeSafe alone. |

## Judge options

Judge models answer typed questions with calibrated probabilities. They bill input tokens only,
and **no chat subscription includes one**: ChatGPT Plus/Codex, Claude, and Google AI
Pro/Antigravity logins expose zero judge models. Pick one route and verify it with
`omp models --kind judge`.

| Route | Selector | Billed to | Input price |
|---|---|---|---|
| TypeSafe | `typesafe/jev-1.14.0` (this setup's primary) | TypeSafe prepaid key | $0.042/M |
| OpenRouter | `openrouter/typesafe/jev-1.14`, `…/jev-1.13` (this setup's fallbacks) | OpenRouter prepaid key | $0.042/M |
| OpenRouter | `openrouter/openai/gpt-6-luna-decisions`, `openrouter/google/gemini-decision-1` | OpenRouter prepaid key | $0.10/M |
| OpenAI direct | `openai/gpt-6-luna-decisions` | `OPENAI_API_KEY` (platform billing, separate from ChatGPT) | $0.10/M |
| Google direct | `google/gemini-decision-1` | `GEMINI_API_KEY` from AI Studio (separate from Google AI Pro) | $0.10/M, or a free tier |
| Others | Cloudflare Workers AI Clef, Liquid, Nace | their own keys | see `omp models --kind judge` |

Judges are cheap: the owner's OpenRouter key spent $0.06 from 2026-11-01 to 11-13, with judge
fallbacks as its only configured use. Without any native judge, semantic `find` and
auto-prewalk stay off.

## Optional: the owner's custom roles

These fit one workflow: Claude writes the code, a different model family reviews it, and a
thinking partner on Opus. Skip them unless you want that workflow.

| Role / agent | Model → fallbacks | Purpose |
|---|---|---|
| `review` + bundled `reviewer` (`task.agentModelOverrides.reviewer: "@review"`) | Sol 6.2 → Grok 4.7 → GLM-5.3 | PR/diff review by a family other than the author's ([evaluation](research/REVIEW-ROLE-EVALUATION.md); Sol 6.2 swap: [refresh](research/MODEL-REFRESH-2026-11-19.md)) |
| `security` + bundled `security-reviewer` | Sonnet 5.6 → Sol 6.1 → Grok 4.7 | vulnerability hunting; the hop stays on 6.1 because 6.2 ships tighter cyber safeguards (more refusals) |
| `critical` + [agents/critical.md](agents/critical.md) | Sol 6.2 → Grok 4.7 | adversarial go/no-go before releases, migrations, and destructive commands; use `reviewer` for routine PRs |
| `sage` + [agents/sage.md](agents/sage.md) | Opus 5.6 (medium) → Sol 6.2 → Grok 4.7 | thinking partner; was on Fable, which needs Claude Max or paid credits |
| [agents/architect.md](agents/architect.md) | binds to `@slow` (no extra role) | read-only design/implementation review |

**To skip them:** remove `review`, `security`, `critical`, and `sage` from `modelRoles`. Remove their
chains and the three `anthropic/claude-fable-*` chains from `retry.fallbackChains`. Remove
`reviewer` and `security-reviewer` from `task.agentModelOverrides` (keep `sonic`), and drop `sage`
from `cycleOrder`. **To take them:** also copy `agents/*.md` to `~/.omp/agent/agents/`.

## Install

1. Log in to each provider you kept (`/login <provider>`). `omp usage` shows meters for
   `anthropic`, `openai-codex`, `google-antigravity`, and `xai-oauth`. `mistral`, `typesafe`, and
   `openrouter` have no meter; check them with `omp models mistral` and `omp models --kind judge`.
2. Optional trial without installing: `omp --config ./model-roles.yml`. This only works with all
   seven logins, or with an edited copy.
3. Run `omp config path`, open `config.yml`, and merge the top-level keys from your (edited)
   `model-roles.yml`. Keep unrelated settings.
4. Restart running `omp` sessions; they keep cached routes until then.

## Verify

```bash
omp config get modelRoles --json
omp config get retry.fallbackChains --json
omp models --kind judge        # your judge primary must be listed
omp models --kind image        # if generate_image is on
./scripts/check-live.sh        # unedited import only: OK per key (needs ruby + jq)
```

Every selector in your config should appear in `omp models` output.

## Repo map

```
model-roles.yml        the overlay (import this)
agents/                custom agents: architect, critical, sage (optional)
OWNER-NOTES.md         owner's evidence and history: meters, incidents, probes, plan billing, daily workflow
CHANGELOG.md           per-version history of model-roles.yml
research/              dated investigations; RESEARCH-PLAYBOOK.md re-derives the setup from scratch
instructions/SELECT-MODEL-MIX.md   stricter preview-only contract for four-provider mixes (last updated for v38)
scripts/check-live.sh  diff model-roles.yml against the live config
scripts/omp-spend.sh   per-day recorded spend for one provider from session logs
scripts/omp-wt/        Git worktree helper for parallel OMP sessions (see its README)
```

## License

Distributed under the **GNU General Public License v3.0 only** (`GPL-3.0-only`); see [`LICENSE`](LICENSE).
