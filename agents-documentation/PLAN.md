# Plan

## Goal

The script is understood, reviewed, fixed where needed, documented to the One Zero One (OZO) house style, and covered by a Pester suite that runs on a workstation (real temporary folders, AD and Excel mocked) plus lab-only tests, so its reports can be trusted and future releases don't break existing callers.

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [~] **M1: Understand the project**: behaviour and dependency contracts recorded in KNOWLEDGE.md. First read done 2026-12-04. Plan: [plans/ozo-ad-windows-enumerate-directory-users-onboarding-plan-1.md](plans/ozo-ad-windows-enumerate-directory-users-onboarding-plan-1.md), section 1.
- [ ] **M2: Initial code review**: Pshelly's review grouped must fix / should fix / consider. Plan section 2.
- [ ] **M3: Comments and documentation pass with Commela**: plan section 3.
- [ ] **M4: Automated test suite**: none exists (critical). Plan section 4.

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozo-ad-windows-enumerate-directory-users-onboarding-plan-1.md` | Draft | Written by Pshelly 2026-12-04; awaiting the human's approval. |
