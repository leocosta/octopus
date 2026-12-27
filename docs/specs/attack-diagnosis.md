# Spec: attack-diagnosis

## Metadata

| Field | Value |
|---|---|
| **Date** | 2026-12-26 |
| **Author** | Leonardo Costa |
| **Status** | Implemented |
| **RFC** | N/A |
| **Roadmap** | N/A |

## Problem Statement

When traffic looks suspicious, the question is "was this an attack?". Today the
answer comes from reading application logs by hand, spread over Loki, Axiom and
Datadog. The behaviour that matters (one client repeating the same call, or
walking through many ids) only shows when events are grouped by client over
time, which a line-by-line reading does not do.

`octopus investigate` takes exported logs and produces a diagnosis: what the
behaviour was, which evidence supports or contradicts an attack, and what is
missing to be sure.

## Goals

1. Give one of three verdicts: **likely attack**, **inconclusive**, or **likely
   legitimate**, each with evidence for and against.
2. Every number, timestamp and signal comes from deterministic code. The model
   only interprets.
3. The model never receives a raw identifier, credential or card number.
4. On the labelled test set, no attack is reported as likely legitimate and no
   legitimate case as likely attack. Inconclusive is an acceptable result for
   either.

## Non-Goals

- Reviewing code. A cause found in code goes to the `security` role.
- Blocking clients, alerting or real-time monitoring.
- Querying Loki, Axiom or Datadog directly. The first version reads files, so
  Octopus holds no production credentials and a run can be repeated on the same
  evidence.
- Attributing an attack to a person or group.

## Design

### Overview

```
exported files → normalise → filter period → pseudonymise + redact → detect
                                                                       │
             report.html ← render ← validate ← hypotheses (model) ← evidence pack
```

Everything except "hypotheses" is deterministic and runs without a model.

### Commands

```
octopus investigate run <file>... [--from <ts>] [--to <ts>] [--baseline <file>...]
                                  [--map <identity>=<field>]... [--title "<text>"]
octopus investigate render [--id <id>]       validate hypotheses.json, write the report
octopus investigate reveal <pseudonym> [--id <id>]
octopus investigate list
```

`run` stops after detection and already writes a complete report without
hypotheses. The skill then writes `hypotheses.json` and calls `render`. An
assistant is therefore optional.

### Input

- NDJSON, a JSON array, or the export envelope of each source. Files are read as
  a stream into a temporary SQLite file, so memory does not grow with the number
  of lines. A single JSON document spread over many lines is loaded whole.
- One adapter per source (Loki, Axiom, Datadog) unwraps the envelope. When the
  message itself is JSON, its fields are read too.
- The skill documents an export query per source. These are checked against each
  vendor's current documentation during implementation.
- `Coverage` is reported per source: period covered, event count, unparsed
  lines, gaps, and signs of truncation such as a round event count that ends
  before `--to`.

### Common event

| Field | Content |
|---|---|
| `ts` | UTC timestamp |
| `source`, `line` | File and line, so evidence can be traced back |
| `identities` | Every identity found, not a single elected one |
| `method`, `route`, `resource` | `/orders/123` → route `/orders/{id}`, resource `123` |
| `outcome` | success, denied, not found, client error, server error, unknown |
| `is_auth` | Login, OTP, token or password reset route |

### Finding the client

Fields are matched by known names first (`userId`, `customer_id`, `client_ip`,
`x-forwarded-for`, `user_agent`, `session_id`…), then by the shape of the value.

| Identity | Strength | Caveat |
|---|---|---|
| Authenticated user or customer id | Strong | On a failed login it is the **target**, not the author |
| Session, token, API key | Strong | May itself be stolen |
| IP address | Medium | May be a NAT or proxy. In a forwarding header only the last public hop counts: the client can forge the others |
| User agent | Weak | Only supports other evidence |

The report shows which field became which identity and on what share of events.
`--map` corrects a wrong guess. When only a user agent is available, or every IP
is private or belongs to one proxy, confidence is capped at low and the report
says why.

### Protecting data

- Sessions and tokens are reduced to a hash on reading, so `identities.json`
  holds no credential.
- Identifiers become stable pseudonyms (`ip-01`, `user-07`), so correlation
  survives. The mapping stays in `identities.json` (mode 600).
- Card numbers (Luhn-checked), national ids, emails, phone numbers, tokens,
  passwords and authorization headers are redacted in every remaining text.
- Free-text fields are dropped from the evidence pack unless a signal needs them.
- Routes and user agents are redacted too: ids and tokens appear in URLs.

### Logs written to mislead

- Pairs found in free text only fill in what the record lacks; they never
  replace a logged field.
- Lines are joined by request id only when they are two halves of one request.
- A login that answers 200 with a failure in its text counts as failed. When the
  same route never refuses a login in the logs, "all succeeded" is not an explanation.
- One unreadable record is counted and skipped.

### Detection

A client is evaluated on each identity it has, in a sliding window.

| Signal | Rule | Default |
|---|---|---|
| `brute-force` | Same client, same call, same resource; stronger on auth routes with failures | 30 in 5 min |
| `enumeration` | Same client and route, many distinct resources; stronger with 403/404 | 30 in 5 min |
| `credential-stuffing` | One IP or agent, many target accounts, few attempts each | 30 accounts in 5 min |
| `distributed-brute-force` | One target account, failures from many IPs | 10 IPs in 5 min |
| `resource-burst` | Same client across many distinct routes | 30 routes in 5 min |
| `success-after-failures` | Successful login after a run of failures | 5 failures |
| `login-failure-surge` | All clients together: failed logins from 10 or more addresses | 30 in 5 min |
| `missing-route-surge` | All clients together: distinct routes that do not exist, from 10 or more addresses | 30 in 5 min |
| `known-tool` | User agent published for an attack tool | 1 call |
| `slow-credential-stuffing` | Over a day, one address refused on accounts that never get in from it | 10 accounts in 24 h |
| `slow-distributed-brute-force` | Over a day, one account refused from many addresses. One user agent on all of them weakens it | 10 addresses in 24 h |
| `slow-enumeration` | Over a day, one client refused on different resources of a route. An attack only when the ids are consecutive | 30 resources in 24 h |
| `registration-surge` | All clients together: sign-ups accepted, from 10 or more addresses. An attack only when above the baseline and from addresses that do nothing else | 30 in 5 min |
| `limit-evasion` | Calls limited on one address and taken over within 15 min by addresses with at most 3 calls, all sharing a user agent that few others have | 2 addresses |
| `account-change` | With a baseline: a known account, routes new for it, from an address new for it | 3 routes |

The two surges leave out clients already reported on their own. They need a second
observation like any other volume: accounts that never try again from the same
address, or routes that never worked asked by addresses that load nothing else.
An outage, a broken release and dead links weaken them.

`account-change` needs 20 calls of the account in the baseline. Routes that
more than three known accounts start to use from their usual addresses, more than
three of them too, are a release and do not count. It is never an attack
alone: the verdict stays inconclusive and points to the account's owner.

A known tool counts as an observation, never as volume. Bursts of varying size
with steady pauses, the pace of an AI agent, are shown as a hint and do not
count toward the verdict.

The defaults are a starting point to calibrate with real cases. They can be
overridden per route in `.octopus.yml`. With `--baseline`, the report also states
how far each client is from the normal period.

Legitimate patterns are detected with the same rigour: fixed intervals (job,
health check, polling), retries of the same resource after a 5xx, and declared
crawlers. A user agent alone never proves a crawler.

### Verdict

| Verdict | Condition |
|---|---|
| Likely attack | Unusual volume plus an independent observation, and no legitimate pattern fits; or a login that worked after refused volume |
| Likely legitimate | A legitimate pattern explains every signal, and coverage is complete |
| Inconclusive | Anything else; the report names the data that would settle it |

Several volume signals over the same calls count once. What makes a second,
independent observation is a different kind of fact: the server refused the calls,
the ids are consecutive, a login worked after the failures, or the volume is far
above the baseline.

An innocent pattern either *explains* a signal (the data shows it) or only
*weakens* it (plausible, but it looks the same as an attack). A weakened signal is
inconclusive. One client failing on one account is the main case: an app stuck
with an old password cannot be told from a brute force until a login succeeds.

The absence of
signals is not proof: with none, the verdict is inconclusive and the report says
"no signal found in the period". `success-after-failures` always
goes to the top as "check first", whatever the verdict.

The code computes the verdict. The model can argue for another one in the text,
but cannot change it.

### Role of the model

It receives the evidence pack (signals, counts, selected redacted events) and
writes `hypotheses.json`: hypotheses with evidence for and against, and next
steps. `render` rejects a hypothesis that cites no evidence id, or an unknown
one.

Log content is written by whoever made the request, including an attacker. The
skill treats it as data: it is delimited in the pack, long values are cut, and
the skill runs no command and follows no link found in it.

### Output

```
~/.config/octopus/investigations/<repo>-<path checksum>/<YYYY-MM-DD>-<slug>/
  report.html       default report
  findings.json     signals, counts, cited events, coverage
  hypotheses.json   written by the skill
  identities.json   pseudonym → real value, local only
```

- **`report.html`** reuses the `status-page` renderer: a new `investigation` mode
  in `cli/lib/status-page-render.py`, with its page shell, styles and escaping.
  One file, light and dark, no scripts, no external assets. The footer, today
  fixed to "status-page", becomes a parameter.
- **Sections:** verdict and confidence; check first; evidence; hypotheses;
  timeline, with an inline SVG of events per minute; client identification;
  coverage and gaps; next steps.
- **Terminal:** the verdict, the signals and the report path.
- The report holds pseudonyms only, so it can be shared. `reveal` prints a real
  value locally and the skill never calls it.
- Location and write guard follow `octopus incident --private`: never inside a
  repository, links on the path refused.

### Hand-off

- **Confirmed incident:** propose `octopus incident new "<title>" --sev <n>
  --private`, and run it only on confirmation. `--private` must be repeated on
  every later `update`, `close` and `postmortem`; without it the command looks
  in the tracked `docs/incidents/`.
- **Cause in code:** hand the route and the evidence ids to the `security` role.

### Migration / Backward Compatibility

Additive. The existing `status-page` modes keep their output.

## Implementation Plan

1. `cli/lib/investigate.py`: adapters, common event, identities, redaction.
2. Detection, legitimate patterns, verdict, `findings.json`.
3. `status-page-render.py`: `investigation` mode and footer parameter.
4. `cli/lib/investigate.sh` and its entry in `commands.default`.
5. `skills/attack-diagnosis/SKILL.md`, `commands/attack-diagnosis.md`, bundle.
6. Site pages in English and pt-BR.

## Context for Agents

**Implementing roles**: backend-developer, security (review), tech-writer
**Related ADRs**: ADR-007 (generic code in Octopus, private data outside it)
**Skills needed**: test-tdd, status-page, incident-response
**Bundle**: `tech-lead` (existing), beside `incident-response`

**Constraints**:
- Python standard library only, run with `python3 -I`
- No network access in any subcommand
- Examples and fixtures use synthetic data and generic names

## Testing Strategy

`tests/test_investigate.sh`, with logs generated at run time:

- **Attacks:** each signal in the table, plus one low-and-slow case that must be
  inconclusive rather than legitimate.
- **Look-alikes:** polling, retry after 5xx, office behind one NAT, load test,
  crawler, a user who mistypes a password.
- **Adapters:** the same traffic exported from each source gives the same
  findings.
- **Data protection:** planted identifiers, cards and tokens appear in no file
  except `identities.json`.
- **Hostile logs:** HTML and instructions in a user agent stay inert text.
- **Report:** no script or external asset; uncited hypotheses rejected.
- **Scale:** a large generated file stays within a fixed memory limit.

## Risks

- **Low-and-slow attacks** below the daily limits, or whose calls all succeed, stay
  hidden. The baseline comparison helps; otherwise the verdict must be inconclusive.
- **Redaction misses** an unusual format. Dropping free text by default limits
  the exposure.
- **Wrong identity guess** skews every signal, hence the visible mapping.

## Open Questions

1. Are 30 repetitions in 5 minutes a fair default for the busiest legitimate
   client?

## Changelog

- **2026-12-26** — Initial draft, approved
- **2026-12-27** — Reads CSV and Excel tables and gzip files, with column names in
  English, Portuguese and Spanish. A date order that cannot be told, a table with
  only the day and mixed sources without a time zone stop the run instead of being
  guessed. Totals and rows that do not fit the header are reported as gaps.
- **2026-12-27** — Added the internal report (`--with-addresses`) with the real
  addresses, and country and network from the log or from local MaxMind DB files.
  Only the country code reaches the shareable report: a network can name a company.
  Places never count towards the verdict.
- **2026-12-27** — Added the three slow signals, the story of each reported client
  and the list of checks. The slow window counts refusals only, since over a day
  almost any client is busy. A story follows an entered account only to addresses
  it had never used, so that its owner's calls are left out.
- **2026-12-27** — Added `registration-surge`, `limit-evasion`, the list of
  sign-ups and the grouping of scans that found nothing. Every rule compares with
  the traffic of the same logs, never with one product: route names, limits and
  fields that are particular to an application belong in `--map` and `.octopus.yml`.
- **2026-12-26** — Added `account-change`, for leaked credentials
- **2026-12-26** — Skill renamed from `log-investigation` to `attack-diagnosis`;
  added the two surges, known tools and the pace of an agent
- **2026-12-26** — Implemented. The rule for independent observations was made
  precise, and the store is a temporary SQLite file
