# Status: resume here

**Released: v1.1.2** (2026-12-18, PR #4, merge `94aafb4`, https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/releases/tag/v1.1.2): fixes the Gallery package, which never listed ImportExcel as a dependency (it was in `.EXTERNALMODULEDEPENDENCIES`). Contesta green and sound (99 on 7; 93 pass, 6 skip on 5.1). **On the PowerShell Gallery, signed and verified (2026-12-18):** OZO-Publish-PowerShell 2.1.0 `-VerifyOnly` says Verified, and the nuspec lists ImportExcel, OZO, OZOFiles, OZOLogger and OZOStrings. Nothing is waiting. Optional: unlist 1.1.1 and older (their packages don't install ImportExcel), the human's call. Docs nit (Contesta): KNOWLEDGE.md line 10 still says 93 tests; the suite has 99.

**Released: v1.1.1** (2026-12-18, PR #3, merge `ec235ca`, https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/releases/tag/v1.1.1),
consolidation Phase 4. **On the PowerShell Gallery, signed and verified**
(2026-12-18): the human published it with OZO-Publish-PowerShell 2.0.2; the
tool's `-VerifyOnly` says Verified, and the consultant's nupkg check passed
(id, version, Valid Sectigo signature with timestamp, script equal to the tag).

**1.1.1 on `development` (2026-12-16, not released):** Phase 2 of the Orchestrator function consolidation (`~/Git/Orchestrator/claude/plans/orchestrator-function-consolidation-plan-1.md`). The script uses OZO 1.10.0 and OZOStrings 1.5.0 (a new prerequisite) instead of its own copies; see CHANGELOG 1.1.1 and LOG.md. The human decided (2026-12-16) to rename the Invalid Objects column header from "Messasges" to "Messages" in 1.1.1; done, with a CHANGELOG line (DECISIONS.md, LOG.md). Tests (2026-12-16): 98 passed, 0 skipped with ImportExcel 7.8.10 on 7.6.11 and on 5.1. Next: Contesta audit; AD lab check of the workbook cells (Phase 3); release only after OZO 1.10.0 and OZOStrings 1.5.0 are on the Gallery (publication party); Commela for the README and help wording.

**v1.1.0 is released and on the PowerShell Gallery, signed and verified (2026-12-13):** the Gallery nupkg has the right ID and version, its signature is Valid with the recorded thumbprint `19427FB7...529D` and timestamped, and the script matches `git archive` of tag v1.1.0. This cycle is finished; nothing is waiting. The sections below describe the work before release.

Last handoff: 2026-12-13, third pass (consultant, with Contesta and Linny)

Version **1.1.0** is on `development`, brought to the house standard on 2026-12-13. The human reviewed and approved D2-D5 the same day and chose Linny's two proposals (DECISIONS D7, implemented; tests 72, Contesta green and sound; AD lab run 2 passed). **Ready for merge-release**, which the human asked for right after this handoff; then the human signs and publishes 1.1.0.

## Done

- Pshelly (M2): the group-member typo, the always-zero size column, unresolved SIDs not being flagged, crashes on a failing group or summary, bracketed paths, missing checks of OutDir and Path, `-WhatIf` and exit codes are fixed, with strict mode and full help (KNOWLEDGE.md, "Fixed in 1.1.0").
- D7 (consultant, 2026-12-13): disabled users on Users only; non-user group members noted by class. Suite now **72 tests** (Contesta D7 audit in LOG.md).
- Pshelly (M4): Pester suite of **69 tests** (61, plus 8 Pshelly added after Contesta's first audit) runs the real script against fake modules and passes on Windows PowerShell 5.1 and PowerShell 7 (2026-12-13). 28 of the first 52 fail on 1.0.0, including every test titled `[1.0.0 bug]`; the 7 L1/L2 tests fail without the fixes. PSScriptAnalyzer: 0 findings at Warning or Error.
- PaulBlart's review ([reviews/paulblart-security-review-2026-12-13.md](reviews/paulblart-security-review-2026-12-13.md)): no critical, high or medium findings. **L1** formula injection (CWE-1236) fixed: formula-like text wrapped in a `StringBuilder` so it's written literally, `-NoHyperLinkConversion '*'` when ImportExcel supports it; verified against real ImportExcel 7.8.10. **L2** a warning when OutDir is inside Path. Both in D5.
- Lawra: standard GPL-2.0-only wording, copyright line `2025-2026`, License, Trademarks and Personal data sections. Commela: README and help pass (M3).

## Contesta audit, 2026-12-13

- **Verdict: green and sound, with gaps.** Official run at `50800e4`, unelevated, Pester 6.2.0: WinPS 5.1.26100.9818 exit 0, pwsh 7.6.11 exit 0; 61 passed, 0 failed, 0 skipped on each. No hollow tests found. The fakes match Linny's lab run (computer member fails `Get-ADUser`; deleted and foreign SIDs return nothing; disabled user on both Users and Invalid Objects).
- Mutants (temp copies, pwsh): 25 tried, 18 killed, 7 survived. Survivors M10/M11 (a `Get-ADGroup`/`Get-ADUser` failure after the object was found isn't tested; the fakes can't produce it), M12/M21 (the same invalid SID or group under two items isn't de-duplicated in any test), M14 (`exit 1` removed: only `-File` runs are tested, no in-process `& script` caller checks `$LASTEXITCODE`), M20 (member de-duplication isn't observable), M07 (`@` wrapping; equivalent with ImportExcel 7.8.10, which writes `@` text literally anyway).
- **Correction:** the `SetShouldExit` guard **is** proven with the fakes: removing it (M13) fails 6 tests on 5.1 and 7. KNOWLEDGE.md "Known test gaps" and the comment at `Tests/Unit/Behaviour.Tests.ps1:314` are out of date.
- Missing tests for **Pshelly**: M10/M11, M12/M21 and M14 above, and a disabled user who is reached only through a group.
- **Re-audit, same day: green and sound, gaps closed.** Pshelly's 8 new tests (uncommitted, script unchanged at `50800e4`): 69 passed, 0 failed, 0 skipped on WinPS 5.1.26100.9818 and pwsh 7.6.11, exit 0 both. M10, M11, M12, M14 and M21 re-run on BOM-free temp copies: each killed on 5.1 and 7, by exactly its new test. No hollow tests; `UserFails`/`GroupFails` add a case that Linny's lab didn't produce (a found object that then can't be read), so it's plausible but not lab-checked. Still surviving: M20 (not observable) and M07 (equivalent).
- **D7 re-audit, 2026-12-13: green and sound.** Uncommitted D7 change on `development`, unelevated, Pester 6.2.0: 72 passed, 0 failed, 0 skipped on WinPS 5.1.26100.9818 and pwsh 7.6.11, exit 0 both (after the D7-M6 test below; 71 before it). The four (D7) tests and the inetOrgPerson test aren't hollow: D7-M1 (disabled branch restored), D7-M2 (class check dropped), D7-M3 (empty guard flipped), D7-M4 (`continue` removed, also on 5.1) and D7-M5 (inetOrgPerson dropped from the list) each killed. The fake change is honest (Get-ADUser returns inetOrgPerson, a subclass of user; Inferred from the AD schema, not lab-checked). D7-M6 (the group-loop `Get-ADUser` catch message deleted) survived at first, because its only test had been the computer case; the consultant's new test ("notes a user group member whose Get-ADUser lookup fails...") now kills it, alone, on 5.1 and 7. Survivor: D7-M3b (empty-class guard removed; no fixture has an empty class, and the real cmdlet always fills it). Accepted as an untested defensive guard.

## Blocker

None. The AD lab check of the SID lookup passed (Linny, 2026-12-13, LOG.md).

## Next steps

1. ~~The human reviews~~: done 2026-12-13 (DECISIONS D7). The two proposals are implemented; Contesta re-audited green and sound, 72 on 5.1 and 7.
2. **Optional, Lawra:** a quick look at the README Acknowledgements (Linny's name added).
3. **Merge-release** when the human says so; then the human signs and publishes 1.1.0 to the Gallery. Ready from the test side: Contesta green and sound (72, after D7), AD lab run passed (before D7; the D7 changes are unit-tested only).

## Done but unverified

- D7 (disabled users, non-user group members): AD lab run 2 passed on 5.1 and 7 (Linny, 2026-12-13, LOG.md); `Get-ADUser` reading inetOrgPerson is now Verified.

- AD lab run 2026-12-13 (Linny, LOG.md): every check passed on 5.1 and 7 (SID lookup finds users and groups; deleted and foreign SIDs on Invalid Objects; `Get-ADUser` on group members; exit codes 0/1 with real ImportExcel; end-to-end workbook; bracketed OutDir). Not covered: `-WhatIf`/`-Confirm`, large groups, foreign-security-principal members, a UNC Path.
- The fakes' `UserFails`/`GroupFails` case (object found, then `Get-ADUser`/`Get-ADGroup` throws) is plausible but not produced in the lab.
- README note "Excel opens it normally" for a bracketed folder: from Linny's report, not recorded in a run; the ImportExcel read-back failure was seen in the sibling repo OZO-AD-Active-Users-Report and is inferred here (same library).

## Follow-ups for a later cycle (not blocking 1.1.0)

- When no groups are found, the Groups sheet is written empty with no header row, so `Import-Excel` on it errors "No column headers found" (`ozo-ad-windows-enumerate-directory-users.ps1:272`; Linny, lab run 2; predates D7). Write the header or skip the sheet: the human decides.
- Treat inetOrgPerson as a user (D4 proposal): now known to work with `Get-ADUser`, so the change would be small.

## Open questions

- ~~D2-D5, start year 2025, and Linny's two proposals~~: decided by the human 2026-12-13 (DECISIONS D7): all approved; disabled users on Users only; non-user group members noted by class (implemented).
- Share sizes (decides whether caching AD lookups matters); who receives the workbook (personal data); the proposals in DECISIONS.md D4.
