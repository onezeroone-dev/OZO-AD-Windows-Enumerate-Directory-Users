# Status: resume here

Last handoff: 2026-12-13, second pass (consultant, with Linny, Contesta, Pshelly and Commela)

Version **1.1.0** is on `development`, brought to the house standard on 2026-12-13 while the human slept; the human approved the onboarding plan the same day (DECISIONS D6). Open questions were decided on the human's behalf in [DECISIONS.md](DECISIONS.md) D2-D5, each marked **For the human to review**. Not released or published.

## Done

- Pshelly (M2): the group-member typo, the always-zero size column, unresolved SIDs not being flagged, crashes on a failing group or summary, bracketed paths, missing checks of OutDir and Path, `-WhatIf` and exit codes are fixed, with strict mode and full help (KNOWLEDGE.md, "Fixed in 1.1.0").
- Pshelly (M4): Pester suite of **69 tests** (61, plus 8 Pshelly added after Contesta's first audit) runs the real script against fake modules and passes on Windows PowerShell 5.1 and PowerShell 7 (2026-12-13). 28 of the first 52 fail on 1.0.0, including every test titled `[1.0.0 bug]`; the 7 L1/L2 tests fail without the fixes. PSScriptAnalyzer: 0 findings at Warning or Error.
- PaulBlart's review ([reviews/paulblart-security-review-2026-12-13.md](reviews/paulblart-security-review-2026-12-13.md)): no critical, high or medium findings. **L1** formula injection (CWE-1236) fixed: formula-like text wrapped in a `StringBuilder` so it's written literally, `-NoHyperLinkConversion '*'` when ImportExcel supports it; verified against real ImportExcel 7.8.10. **L2** a warning when OutDir is inside Path. Both in D5.
- Lawra: standard GPL-2.0-only wording, copyright line `2025-2026`, License, Trademarks and Personal data sections. Commela: README and help pass (M3).

## Contesta audit, 2026-12-13

- **Verdict: green and sound, with gaps.** Official run at `50800e4`, unelevated, Pester 6.2.0: WinPS 5.1.26100.9818 exit 0, pwsh 7.6.11 exit 0; 61 passed, 0 failed, 0 skipped on each. No hollow tests found. The fakes match Linny's lab run (computer member fails `Get-ADUser`; deleted and foreign SIDs return nothing; disabled user on both Users and Invalid Objects).
- Mutants (temp copies, pwsh): 25 tried, 18 killed, 7 survived. Survivors M10/M11 (a `Get-ADGroup`/`Get-ADUser` failure after the object was found isn't tested; the fakes can't produce it), M12/M21 (the same invalid SID or group under two items isn't de-duplicated in any test), M14 (`exit 1` removed: only `-File` runs are tested, no in-process `& script` caller checks `$LASTEXITCODE`), M20 (member de-duplication isn't observable), M07 (`@` wrapping; equivalent with ImportExcel 7.8.10, which writes `@` text literally anyway).
- **Correction:** the `SetShouldExit` guard **is** proven with the fakes: removing it (M13) fails 6 tests on 5.1 and 7. KNOWLEDGE.md "Known test gaps" and the comment at `Tests/Unit/Behaviour.Tests.ps1:314` are out of date.
- Missing tests for **Pshelly**: M10/M11, M12/M21 and M14 above, and a disabled user who is reached only through a group.
- **Re-audit, same day: green and sound, gaps closed.** Pshelly's 8 new tests (uncommitted, script unchanged at `50800e4`): 69 passed, 0 failed, 0 skipped on WinPS 5.1.26100.9818 and pwsh 7.6.11, exit 0 both. M10, M11, M12, M14 and M21 re-run on BOM-free temp copies: each killed on 5.1 and 7, by exactly its new test. No hollow tests; `UserFails`/`GroupFails` add a case that Linny's lab didn't produce (a found object that then can't be read), so it's plausible but not lab-checked. Still surviving: M20 (not observable) and M07 (equivalent).

## Blocker

None. The AD lab check of the SID lookup passed (Linny, 2026-12-13, LOG.md).

## Next steps

1. **The human reviews:** D2-D5, the copyright start year 2025, and the two behaviour proposals under Open questions (from Linny's lab run).
2. **Optional, Lawra:** a quick look at the README Acknowledgements (Linny's name added).
3. **Merge-release** when the human says so; then the human signs and publishes 1.1.0 to the Gallery. Ready from the test side: Contesta green and sound (69, gaps closed), AD lab run passed.

## Done but unverified

- AD lab run 2026-12-13 (Linny, LOG.md): every check passed on 5.1 and 7 (SID lookup finds users and groups; deleted and foreign SIDs on Invalid Objects; `Get-ADUser` on group members; exit codes 0/1 with real ImportExcel; end-to-end workbook; bracketed OutDir). Not covered: `-WhatIf`/`-Confirm`, large groups, foreign-security-principal members, a UNC Path.
- The fakes' `UserFails`/`GroupFails` case (object found, then `Get-ADUser`/`Get-ADGroup` throws) is plausible but not produced in the lab.
- README note "Excel opens it normally" for a bracketed folder: from Linny's report, not recorded in a run; the ImportExcel read-back failure was seen in the sibling repo OZO-AD-Active-Users-Report and is inferred here (same library).

## Open questions

- D2-D5, start year 2025.
- **Proposal (changes workbook content, the human decides):** disabled users are listed on Users as well as Invalid Objects (`ozo-ad-windows-enumerate-directory-users.ps1:267`; 1.0.0 seems the same).
- **Proposal:** computer members of a group go to `Get-ADUser` and log "unable to get SID for user with DN CN=<computer>..." (`:355-367`), which reads like a fault; computers with access appear nowhere else. Check `objectClass` first or reword.
- Share sizes (decides whether caching AD lookups matters); who receives the workbook (personal data); the proposals in DECISIONS.md D4.
