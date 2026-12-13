# Status: resume here

Last handoff: 2026-12-13 (consultant, with Pshelly, PaulBlart, Lawra and Commela)

Version **1.1.0** is on `development`, brought to the house standard on 2026-12-13 while the human slept; the human approved the onboarding plan the same day (DECISIONS D6). Open questions were decided on the human's behalf in [DECISIONS.md](DECISIONS.md) D2-D5, each marked **For the human to review**. Not released or published.

## Done

- Pshelly (M2): the group-member typo, the always-zero size column, unresolved SIDs not being flagged, crashes on a failing group or summary, bracketed paths, missing checks of OutDir and Path, `-WhatIf` and exit codes are fixed, with strict mode and full help (KNOWLEDGE.md, "Fixed in 1.1.0").
- Pshelly (M4): Pester suite of **61 tests** runs the real script against fake modules and passes on Windows PowerShell 5.1 and PowerShell 7 (2026-12-13). 28 of the first 52 fail on 1.0.0, including every test titled `[1.0.0 bug]`; the 7 L1/L2 tests fail without the fixes. PSScriptAnalyzer: 0 findings at Warning or Error.
- PaulBlart's review ([reviews/paulblart-security-review-2026-12-13.md](reviews/paulblart-security-review-2026-12-13.md)): no critical, high or medium findings. **L1** formula injection (CWE-1236) fixed: formula-like text wrapped in a `StringBuilder` so it's written literally, `-NoHyperLinkConversion '*'` when ImportExcel supports it; verified against real ImportExcel 7.8.10. **L2** a warning when OutDir is inside Path. Both in D5.
- Lawra: standard GPL-2.0-only wording, copyright line `2025-2026`, License, Trademarks and Personal data sections. Commela: README and help pass (M3).

## Blocker

None. Not to be published until the SID lookup is checked in the AD lab (step 1).

## Next steps

1. **AD lab check (Linny; ask session orchestrator-77 for the lab first):**
   - `Get-ADObject -LDAPFilter "(objectSid=S-1-5-21-...)"` finds both users and groups.
   - An orphaned or foreign SID lands on the Invalid Objects sheet.
   - `Get-ADUser -Identity <ADPrincipal from Get-ADGroupMember>` works.
   - The exit code is 1 on failure with the real ImportExcel loaded (the `SetShouldExit` guard can't be tested with a fake).
   Any failure goes back to Pshelly with the exact error text.
2. **Contesta:** audit and official run (the code is maturing): `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1` and `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`. If it doesn't happen before release, take her out of the README credits.
3. **The human reviews:** D2-D5 and the copyright start year 2025.

## Done but unverified

- Everything is tested only against fakes, apart from the L1 cell behaviour (real ImportExcel 7.8.10). Real AD and real OZOFiles haven't been run.

## Open questions

- D2-D5, start year 2025 (step 3).
- Share sizes (decides whether caching AD lookups matters).
- Who receives the workbook (personal data).
- The proposals in DECISIONS.md D4.
