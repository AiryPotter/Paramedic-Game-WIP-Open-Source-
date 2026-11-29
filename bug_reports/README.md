# Paramedic Simulator — Bug Report Registry

This directory is the canonical home for reproducible gameplay, stability, input, physics, rendering, and platform defects.

## Report format

Create one Markdown file per report using:

`BUG-YYYY-MM-DD-NNN-short-description.md`

Each report should include:
- Summary and severity
- Build / platform / scene
- Preconditions
- Steps to reproduce
- Expected result
- Actual result
- Evidence
- Relevant systems / suspected areas (clearly marked as unconfirmed)
- Diagnostic information still required
- Acceptance criteria
- Resolution / verification history

Do not mark a suspected cause as confirmed until it is reproduced and supported by logs, debugger output, or code-level evidence.

## Reports

| ID | Summary | Status |
|---|---|---|
| [BUG-2026-11-28-001](BUG-2026-11-28-001-ambulance-driving-input-no-motion.md) | Ambulance acceleration does not move the vehicle/player camera or loaded patient/stretcher | Fixed in the repo (Claude Code, 2026-11-28) — iPad verification pending |
