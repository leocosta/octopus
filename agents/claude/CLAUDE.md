# Project Configuration

## Core Standards
{{CORE}}

## Language Rules
{{RULES}}

## Skills
{{SKILLS}}

## Roadmap & Backlog

- When starting any non-trivial feature, check `docs/roadmap.md` for an open item (RM-NNN)
- To conduct a structured brainstorming session and capture improvement ideas: `/octopus:doc-research`
- Research sessions are saved in `docs/research/`; the consolidated backlog lives in `docs/roadmap.md`

## Claude-Specific Behavior

### After Every Correction

When you fix a mistake or learn something new about how this project should work,
end your response with: "Update your CLAUDE.md so you don't make that mistake again."
Then update the CLAUDE.md immediately. This is how the team's guidelines improve over time.

### Plan Before Complex Tasks

Say in a sentence or two what you will do, then do it. First enter plan mode and wait
for approval only when:
- Viable approaches differ materially and the request doesn't settle which
- The change is hard to undo, or alters a public contract, stored data, auth, or money
- The user asks for a plan or how best to approach something

File count is not a reason to stop, nor is an approach the user already approved.

### Code Quality After Changes

After completing code changes, append `/simplify` to review the modified code for
reuse, quality, and efficiency before declaring the task done.

---

<!-- Add project-specific Claude instructions below this line -->
<!-- Examples: preferred libraries, confirmation rules, response language -->
