---
name: audit-security
model: sonnet
description: Security audit checklist for AI agent configurations, environment variables, and project dependencies
triggers:
  paths: []
  keywords: ["auth", "jwt", "oauth", "secret", "password", "credential"]
  tools: []
pre_pass:
  file_patterns: "auth|jwt|oauth|secret|token|password|credential|permission|role|middleware|\\.env|login|signup|session|cookie"
  line_patterns: "password|secret|Bearer|Authorization|SQL|querySelector"
  content_any_path: true
---

# Security Scan

## File Discovery

Resolve the scope deterministically before any analysis (RM-172):

```bash
octopus audit-scope audit-security --base <base> --ref <ref>
```

Branch on the marker it prints, and do not second-guess it:

- `skip` — no file touches auth or secrets, or adds a line that looks like a
  hardcoded secret or an injection. Print the reason and stop.
- `cached` — an identical diff was already audited. Print the report that
  follows the marker and stop.
- `scoped` — audit **only** the diff that follows, then persist the result:
  `octopus audit-scope audit-security --write <key> --from <report-file>`

## When to Use

- After initial project setup or Octopus configuration
- Before deploying to production
- When adding new MCP servers or integrations
- Periodic security review (monthly recommended)
- After a team member change (rotate credentials)

## Audit Areas

### 1. Environment Variables & Secrets

**Check for exposed secrets:**
- Scan all files for hardcoded API keys, tokens, passwords
- Patterns to look for: `sk-`, `ghp_`, `Bearer`, `api_key=`, `password=`
- Verify `.env.octopus` and `.env*.local` are in `.gitignore`
- Check git history for accidentally committed secrets

```bash
# Search for potential secrets in codebase
grep -rn "sk-\|ghp_\|api_key\|secret_key\|password\s*=" --include="*.ts" --include="*.cs" --include="*.py" .
```

**Verify secret management:**
- [ ] All secrets loaded from environment variables
- [ ] `.env.octopus` files are in `.gitignore`
- [ ] No secrets in committed configuration files
- [ ] Required secrets validated at application startup

### 2. Agent Configuration (CLAUDE.md, AGENTS.md)

**Check for:**
- [ ] No secrets or tokens in agent instructions
- [ ] No overly permissive tool permissions
- [ ] No instructions that bypass security checks
- [ ] No prompt injection vulnerabilities in templates

### 3. MCP Server Security

**Review each MCP server in settings.json:**
- [ ] Server source is trusted and maintained
- [ ] Environment variables for tokens use `${VAR}` syntax (not hardcoded)
- [ ] HTTP-based MCP servers use HTTPS
- [ ] Server permissions are scoped appropriately (read-only when possible)

### 4. Claude Code Settings (settings.json)

**Check permissions:**
- [ ] `permissions` are not overly broad
- [ ] No `dangerouslySkipPermissions` or equivalent
- [ ] Hook scripts don't execute arbitrary user input
- [ ] Auto-approved tools are reviewed and justified

### 5. Hook Security

**Review hook scripts for:**
- [ ] No command injection vulnerabilities (unquoted variables in shell)
- [ ] No use of `eval` with external input
- [ ] Scripts validate input before processing
- [ ] Timeouts are set to prevent runaway processes

### 6. Dependency Vulnerabilities

**Run dependency audits:**

```bash
# Node.js
npm audit

# .NET
dotnet list package --vulnerable

# Python
pip-audit  # or: safety check
```

- [ ] No critical/high vulnerabilities in dependencies
- [ ] Audit runs in CI pipeline
- [ ] Lock files are committed (package-lock.json, packages.lock.json, uv.lock)

### 7. Git & Repository Security

- [ ] Branch protection rules are enabled on main
- [ ] No force-push to main/master
- [ ] Signed commits enabled (recommended)
- [ ] `.gitignore` includes all generated and sensitive files

### 8. Injection

The scoped diff includes any file whose added lines build a query, a command or
markup from a value, whatever its path. For each one, trace where the value
comes from:

- [ ] SQL/NoSQL uses bound parameters (a tagged template that binds is fine)
- [ ] Shell commands take an argument list, not an interpolated string
- [ ] No `eval` / `new Function` over external input
- [ ] HTML set from a value is escaped or sanitized

A value that cannot come from outside is not a finding; say why.

## Severity Classification

| Severity | Description | Action |
|----------|-------------|--------|
| **Critical** | Exposed secrets, no auth on endpoints | Fix immediately |
| **High** | Injection, missing input validation, overly permissive configs | Fix before deploy |
| **Medium** | Missing dependency audit, stale credentials | Fix within sprint |
| **Low** | Missing branch protection, unsigned commits | Track in backlog |

## Output Format

```
Security Scan Report
====================
Date: YYYY-MM-DD
Score: B (72/100)

CRITICAL (0)
  (none)

HIGH (2)
  [H1] .env.octopus not in .gitignore — secrets may be committed
  [H2] MCP server 'notion' uses hardcoded token in settings.json

MEDIUM (1)
  [M1] No npm audit in CI pipeline

LOW (1)
  [L1] Branch protection not configured on main

Recommendations:
  1. Add .env.octopus to .gitignore immediately
  2. Move Notion token to environment variable
  3. Add `npm audit` step to CI workflow
  4. Enable branch protection rules
```
## Model tier

This audit is mechanical — it pattern-matches a diff against a fixed
checklist, not deep reasoning. Run it on the **cheapest model tier**
(`--model haiku` / each assistant's cheapest). Reserve frontier models
for the `architect`/`dba`/`security` roles that adjudicate the findings
(RM-130).
