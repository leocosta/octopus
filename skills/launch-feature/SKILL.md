---
name: launch-feature
description: >
  Turn a completed feature (RM-NNN, spec or research path, or PR) into a
  multi-channel launch kit under docs/marketing/launches/: posts, email,
  WhatsApp, LP copy, commercial changelog, video script and optional images.
triggers:
  paths: ["docs/marketing/**", "docs/launches/**", "roadmap.md"]
  keywords: ["launch", "marketing", "announcement", "go-to-market", "channel"]
  tools: []
---

# Feature-to-Market Protocol

## Overview

This skill turns a completed feature into a publish-ready launch kit. It
resolves the feature reference, collects context (spec, research, commits),
applies a brand/voice override cascade, renders per-channel templates, and
optionally generates images using free providers. Beyond acquisition
channels (social posts, LP copy), it also covers lifecycle announcements —
email and WhatsApp — sent to an existing contact list, not only net-new
audience acquisition.

The skill composes with the existing `marketer` role for copywriting
judgment (hook choice, channel adaptation) — it does not duplicate that role.
This skill owns orchestration: ref resolution, override cascade, file writing,
and image generation.

## Invocation

```
/octopus:launch-feature <ref> [options]
```

**Arguments:**

- `<ref>` (required) — one of:
  - Roadmap ID: `RM-008`
  - Spec/research path: `docs/specs/automated-billing.md`
  - Pull request: `#123`, `PR-123`, or full GitHub URL

**Options:**

- `--channels=<list>` — comma-separated subset of
  `instagram,linkedin,x,email,whatsapp,lp,changelog,video`. Default: all
  applicable.
- `--dry-run` — print generated content to chat without creating files.
- `--no-images` — skip image generation even if a provider is configured.
- `--images-only` — regenerate only images; reuse existing text artifacts.
- `--angle=<label>` — force a specific hook/angle from the hooks override,
  bypassing automatic selection.
- `--force` — overwrite an existing launch directory for the same date/slug.

## Input Resolution

Resolve `<ref>` into a context bundle using this decision tree:

1. **Roadmap ID** — `<ref>` matches `^RM-\d+$`.
   - Read `docs/roadmap.md`. Extract the `### RM-NNN …` section (from the
     heading until the next `### ` or `---` separator).
   - Follow any `[Spec](...)`, `[Research](...)` links inside that section
     and read the linked documents.
   - Abort if the RM is not found; print the 5 nearest RM IDs.
2. **Path** — `<ref>` is a filesystem path that exists.
   - Read the file. If it mentions `RM-\d+`, also pull that roadmap entry.
3. **PR reference** — `<ref>` matches `^#?\d+$`, `^PR-\d+$`, or a GitHub URL.
   - Run `gh pr view <number> --json title,body,labels,commits,files`.
   - If `gh` is missing, fall back to `git log` scoped to the merge commit.
4. **Otherwise** — fuzzy-match across roadmap IDs and `docs/specs/*.md` file
   names; print the top 5 suggestions and exit.

Always augment the context with `git log --oneline -n 30 -- <resolved files>`
when file paths are known, so the kit reflects what actually changed.

If the current language cannot be inferred from `.octopus.yml` (`language:`
field), detect it from the resolved ref content (majority of the first 500
words).

## Override Cascade

For each of the override names — `brand`, `voice`, `audience`, `hashtags`,
`marketer-guide`, `marketer-hooks`, `caption-templates`,
`viral-content-ideas`, `video-script` — resolve the first path that exists:

1. `docs/marketing/<name>.md` (canonical Octopus location)
2. `docs/<NAME_UPPER>.md` where `NAME_UPPER` is the name uppercased with
   underscores (e.g. `SOCIAL_MEDIA_GUIDE.md`). This keeps compatibility with
   repos like Tatame that already have these files at the root of `docs/`.
3. Embedded default at `skills/launch-feature/templates/<name>.md` inside
   the Octopus installation.

Record which source was used per override in the launch-kit `README.md`
frontmatter (`overrides:` map) so the reviewer sees where each style decision
came from.

The `voice` override (whichever source resolves) tunes tone and structure
on top of a floor that never moves. Two shared fragments make that floor,
and they police different failures:

- `skills/_shared/substance-voice.md` — product-led, evidence-backed, no hype
  or manufactured urgency.
- `skills/_shared/human-voice.md` — no constructions that mark the copy as
  LLM-generated (significance inflation, copula avoidance, participle tails,
  negative parallelism, forced triads, generic upbeat endings).

Copy can clear the first and fail the second, which is the common case. A
repo's `voice` override customizes register and structure; it opts out of
neither.

## Output Assembly

Create `docs/marketing/launches/YYYY-MM-DD-<slug>/` in the target repository
where:

- `YYYY-MM-DD` is today's date (UTC or local, use `date -u +%F`).
- `<slug>` is derived from the feature title: lowercase ASCII, non-alphanumeric
  runs collapsed to `-`, trimmed to 40 chars. Example: "Card de consentimento
  de taxas" → `card-de-consentimento-de-taxas`.

If the directory already exists:
- Without `--force`: abort with an error message suggesting `--force` or a
  different slug (append a short discriminator).
- With `--force`: overwrite files inside, but preserve `images/` unless
  `--images-only` is passed.

For each selected channel, read the matching template under
`skills/launch-feature/templates/channels/<name>.md`, fill every `{{PLACEHOLDER}}`
with content grounded in the resolved feature context, and write it to the
launch directory.

- For the `email` channel specifically: also fill
  `skills/launch-feature/templates/channels/email.html.tmpl` from the brand
  tokens in `templates/brand.yml` (override at `docs/marketing/brand.yml` in
  the target repo) and write the result as `email.html` alongside `email.md`.
  Append the `utm_source`/`utm_medium`/`utm_campaign_prefix` tokens to every
  link in both files, and always include the unsubscribe link and company
  address in the footer.
- For the `whatsapp` channel: append UTM tokens to `{{CTA_URL_WITH_UTM}}` the
  same way. `utm_source`/`utm_medium` should reflect the channel rather than
  reusing the email default — `brand.yml`'s `utm_source: "email"` applies to
  the `email` and `email.html` files only; for WhatsApp use
  `utm_source=whatsapp` (and a channel-appropriate `utm_medium`, e.g.
  `lifecycle`).

**Placeholder rules:**

- Never leave a placeholder literal in the output.
- If a placeholder has no grounded answer, remove the whole line or block and
  add a `<!-- TODO: <what's missing> -->` comment nearby.
- `{{ANGLE}}` must come from `marketer-hooks` (override or default); pick
  one angle and reuse it across all channels for coherence.
- `{{LANGUAGE}}` is the detected language (e.g. `pt-BR`, `en`).

**README.md assembly:**

Always write `README.md` last, after every other file is generated. Fill the
`overrides:` map with the source used per override name (one of: the absolute
repo path, or `embedded` when the default was used).

**Channel selection:**

- Default: all channels whose override source exists OR whose embedded default
  exists, EXCEPT `video-script.md` which requires a `video-script` override
  in the target repo (embedded default alone is not enough to produce a video
  script — the repo-specific style matters too much).
- Channels include `whatsapp` (a lifecycle channel, single template); the
  `email` channel emits two files — `email.md` (copy) and `email.html`
  (send-ready, rendered from `templates/brand.yml`).
- With `--channels=<list>`: only those channels, regardless of override
  presence.

**Substance lint:** after every selected channel file is written, run
`bash skills/_shared/substance-lint.sh docs/marketing/launches/YYYY-MM-DD-<slug>/`
and revise any file it flags before handing the kit to the reviewer. The
lint is advisory (exit 0); it will not block the run. Findings come labelled:
a `[hype]` hit means name the concrete outcome or number, or cut the line; a
`[tell]` hit means the phrasing marks the copy as generated — rewrite it per
`skills/_shared/human-voice.md`.

**Audit pass:** the lint catches only what regex can see. After it is clean,
read the drafted copy once more and answer, in a few words:

> What makes this obviously AI-generated?

Then revise against that answer. Do not skip this when the lint is clean —
the structural tells (every post the same silhouette, uniform sentence
rhythm, perfectly balanced sections) are invisible to the lint by
construction. The value of this pass is that it is adversarial rather than
generative: the draft came from one pass, and a second generative pass would
reproduce the same habits.

## Image Generation

Run after all text artifacts are written, unless `--no-images` is set. Skip
entirely when `--channels` excludes every image-bearing surface.

Providers, in order: Gemini when `GEMINI_API_KEY` is set, then Pollinations.ai
(`image.pollinations.ai`, no key), then prompts only. Read
`skills/launch-feature/image-generation.md` for the calls, the aspect ratios per
file and how to inject the brand into the prompt.

## Errors

Fail fast and print an actionable message. Common cases:

- **Unresolvable `<ref>`** → print the 5 nearest matches (RM IDs, spec
  filenames) and exit before creating any files.
- **Not in a git repo** → abort with "run inside a git repository".
- **Launch directory already exists** → abort unless `--force` is passed.
- **Both image providers fail** → continue, emit `image-prompts.md` only,
  record `images_provider: none` in the kit README.
- **`jq` or `curl` missing** → skip image generation gracefully, warn the
  user, continue with text artifacts.

## Composition with marketer role

The `marketer` role (see `roles/marketer.md`) owns copywriting
judgment. When this skill needs to choose a hook, adapt a message for a
specific channel, or resolve an ambiguous brief, invoke the role's guidance:

- For the `email` and `whatsapp` channels, first follow
  `templates/email-saas-framework.md` (override at
  `docs/marketing/email-saas-framework.md` in the target repo; subject-line
  formulas, benefit-over-feature framing, and the "what changed / why it
  matters / what to do" body structure), then compose the final copy with
  the `marketer` role for judgment.

- Use its "Operating Principles" to decide between hook candidates.
- Use its "Audience and Inputs" checklist to decide whether to ask the user
  before generating instead of inventing.
- Never contradict the role's approval-gate rule: the launch kit is a
  draft until the reviewer signs off.

This skill is orchestration; the role is voice. Do not duplicate the role's
guidance in this skill — reference it when needed.
