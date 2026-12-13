# Plan

## Goal

The script is understood, reviewed, fixed where needed, documented to the One Zero One (OZO) house style, and covered by a Pester suite that runs on a workstation (real temporary folders, AD and Excel mocked) plus lab-only tests, so its reports can be trusted and future releases don't break existing callers.

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [x] **M1: Understand the project**: behaviour and dependency contracts recorded in KNOWLEDGE.md. First read done 2026-12-04; plan approved by the human 2026-12-13 (DECISIONS D6). Plan: [plans/ozo-ad-windows-enumerate-directory-users-onboarding-plan-1.md](plans/ozo-ad-windows-enumerate-directory-users-onboarding-plan-1.md), section 1.
- [x] **M2: Initial code review**: done 2026-12-13 by Pshelly; fixes in 1.1.0 (KNOWLEDGE.md, "Fixed in 1.1.0"). Lab check of the SID lookup still to do. Plan section 2.
- [x] **M3: Comments and documentation pass with Commela**: done 2026-12-13 by Commela, with Lawra's licence wording. Plan section 3.
- [~] **M4: Automated test suite**: unit suite done 2026-12-13 (61 tests after PaulBlart's L1/L2, 5.1 and 7); awaiting Contesta's audit; lab tests not started. Plan section 4.

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozo-ad-windows-enumerate-directory-users-onboarding-plan-1.md` | Approved 2026-12-13 | Written by Pshelly 2026-12-04; approved by the human 2026-12-13 (DECISIONS D6); M2-M4 carried out 2026-12-13. |
