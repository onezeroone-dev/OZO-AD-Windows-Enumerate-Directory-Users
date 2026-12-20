# Session log

## 2026-12-19 (README credit: Claude only)

Agents: the consultant, Commela (README edit), Lawra (wording review).
- Acknowledgements in the root README now credits Claude (Anthropic) and Claude Code only,
  not individual agents (the human's decision; wording rules in Orchestrator
  `claude/agents/commela.md`). Contributors below stays the internal record.
- Documentation only; no tests run. Before a release, check the credit's versions
  ("Version N was" versus "and later") still match.

## 2026-12-18 (consultant: 1.1.2 published and verified)

- Agents: consultant. The human published 1.1.2 to the PowerShell Gallery. OZO-Publish-PowerShell 2.1.0 `-VerifyOnly`: Verified (package matches tag `v1.1.2`, every code file signed by the configured certificate), exit 0, and its module dependency check passed. The downloaded nupkg's nuspec lists ImportExcel, OZO, OZOFiles, OZOLogger and OZOStrings, so `Install-Script` now installs ImportExcel. Nothing waits in this repo.

## 2026-12-18 (consultant: release v1.1.2)

- Merged PR #4 (squash `94aafb4`), tag and public release v1.1.2: https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/releases/tag/v1.1.2. `development` rebuilt from `main`. Next: the human publishes with OZO-Publish-PowerShell; the consultant runs `-VerifyOnly` and checks that the nupkg lists ImportExcel.

## 2026-12-18 (Contesta: pre-merge run and audit of 1.1.2 at `7b22ef6`; green and sound)

- Agents: Contesta. Code and tests not edited. Sibling dev modules on `development`: OZO-PowerShell-Module `b99a57e`, OZOStrings-PowerShell-Module `9e1c452`. ImportExcel 7.8.10 scratch copy first on `PSModulePath`; unelevated; Windows 11 10.0.26300, Pester 6.2.0.
- Documented commands from the repo root: **pwsh 7.6.11: 99 passed, 0 skipped, exit 0. WinPS 5.1.26100.10248: 93 passed, 6 skipped, exit 0.** The 6 are the `#Requires` refusal and real-module `-File` tests, skipped because OZO 1.10.0 and OZOStrings 1.5.0 are installed for all users; they ran and passed on 7 here and on 5.1 at `3cd9aee`, and the script differs from `3cd9aee` only in `.VERSION` and `.EXTERNALMODULEDEPENDENCIES`, so acceptable for this release. A later change to `#Requires` needs a 5.1 host without those copies.
- New test is sound: 15 mutants of the metadata (scratch copies, oracle `Test-ScriptFileInfo`, PowerShellGet 2.2.5). Killed: X01 re-add ImportExcel, X02 GroupPolicy external not required, X03 empty list, X04 space separator, X05 `, ` separator, X06 line removed, X07 OZO external, X08 `;` separator, X09 `+` separator, X11 GroupPolicy required not external, X14 new Gallery module required, X15 key in another case (false alarm: PowerShellGet accepts it). Survived, all equivalent (PowerShellGet reads the same): X10 second duplicate line, X12 GroupPolicy required and external, X13 `activedirectory` lower case. X01 and X04 also killed on 5.1.
- Docs: KNOWLEDGE.md line 10 still describes 1.1.1's 93 tests; the suite has 99.

## 2026-12-18 (1.1.2 on `development`: ImportExcel missing from the Gallery package)

- Agents: Pshelly (the human approved the fix). Every published version (1.0.0, 1.1.0, 1.1.1) listed ImportExcel in PSScriptInfo `.EXTERNALMODULEDEPENDENCIES`. PowerShellGet 2.2.5 leaves external modules out of the nuspec `<dependencies>` (`ValidateAndGet-ScriptDependencies`), so `Install-Script` never installed ImportExcel, and the script refused at `#Requires` (exit 1, nothing run). Verified from the downloaded nupkgs; the `-Version 5.1` on the `#Requires` line is harmless.
- Fixed: `.EXTERNALMODULEDEPENDENCIES ActiveDirectory`, `.VERSION 1.1.2`, CHANGELOG row. ActiveDirectory must stay external: the Gallery has an unrelated `ActiveDirectory` 0.0.1 package.
- New test `Tests/Unit/Script.Tests.ps1`, "[1.1.2] lists as external only ...": failed on the 1.1.1 line ("Expected $null or empty, but got 'ImportExcel'"), passes now.
- Suite, unelevated, ImportExcel 7.8.10 scratch copy first on PSModulePath, Pester 6.2.0: **99 passed on 7.6.11**; **93 passed, 6 skipped on 5.1** (the `#Requires` refusal tests: OZO 1.10.0 and OZOStrings 1.5.0 are now installed in `C:\Program Files\WindowsPowerShell\Modules`). PSScriptAnalyzer with the settings file: 0 findings.
- Next: Contesta's run, then merge-release and publish 1.1.2; check that the new nupkg lists ImportExcel.

## 2026-12-18 (release v1.1.1, consolidation Phase 4)

- Agents: consultant (merge-release; the human approved the draft).
- Squash-merged `development` into `main` (PR #3, merge `ec235ca`); release v1.1.1: https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/releases/tag/v1.1.1. `development` rebuilt from `main`.
- Next: the human publishes with OZO-Publish-PowerShell 2.0.2; the consultant verifies.

Newest first. Use 3–6 lines per session.

## 2026-12-17 (Contesta: pre-publication re-run at `3cd9aee`; green)

- Agents: Contesta. Code and tests not edited. Sibling dev modules: OZO-PowerShell-Module `ae7fc37`, OZOStrings-PowerShell-Module `ae1c814` (D12 guard), both `development`.
- Official run, unelevated, the documented commands from the repo root, with ImportExcel 7.8.10 (saved, not installed, in `%LOCALAPPDATA%\Temp\ozo-importexcel-scratch`) added to `PSModulePath`: **98 passed on Windows PowerShell 5.1.26100.10248 and PowerShell 7.6.11** (Pester 6.2.0, Windows 11 10.0.26300), exit 0, none skipped. All 9 real-ImportExcel tests ran.
- Refusal: with only OZO 1.9.1 and OZOStrings 1.4.0 installed, the `#Requires` exit-code tests (`Tests/Unit/Behaviour.Tests.ps1:459`, `:479`) ran (none skipped) and passed.

## 2026-12-16 AD lab run, consolidation Phase 3 (Linny)

- Script 1.1.1 at `f24295b`, run on the AD lab **DC** (Windows Server 2025, WinPS 5.1.26100.1591; the client was busy) with ImportExcel 7.8.10, OZOLogger 1.2.1 and the dev OZO 1.10.0 (`4a3d60d`), OZOFiles 1.3.0 (`8ed31d2`) and OZOStrings 1.5.0 (`2159252`) for all users. Test tree and objects in a temporary OU, deleted afterwards. **All checks pass.**
- **Invalid Objects header reads `SID`, `Messages`** (B1 `Messages`, not `Messasges`); the row is a deleted user's SID with "No object with this SID was found in the domain...".
- Guard, read back with `[OfficeOpenXml.ExcelPackage]`: Item Detail names `=1+1`, `+SUM(1,2)`, `-2+3`, `@SUM(A1)`; Users Last/First Name `=1+1`, `+SUM(1,2)`, `@At`, `-Minus`, Email `https://example.invalid/mail1` and `=mail@example.invalid`; Groups `@P3 Group`: all String cells with the literal text, empty `.Formula`, no `.Hyperlink`. Ordinary values unchanged (`Ordinary`, paths, DateTime, Double, Boolean cells). A computer in the group was noted on Item Detail as designed.
- Exit codes (`-File`): success 0; `-WhatIf` 0, no file; missing OutDir 1; missing Path 1. Log: `Starting process.`, `Wrote the report to ...`, `Process complete.`

## 2026-12-16 Invalid Objects column renamed to "Messages"

- Agents: Pshelly (briefed by the consultant).
- The human decided to fix the `Messasges` header typo in 1.1.1 (the open question below is answered). Script, tests and CHANGELOG 1.1.1 updated; DECISIONS.md D4 entry marked reversed. `ConvertTo-OZOExcelLiteral` and the `Select-Object -Unique` order are unchanged. The column test asserts `@("SID","Messages")` and fails on the old code.
- Tests, with ImportExcel 7.8.10 and the development OZO and OZOStrings: 98 passed, 0 skipped on 7.6.11 and on 5.1. Against the old script, 8 fail (every test that reads the column), including the column test. PSScriptAnalyzer clean.

## 2026-12-16 Guards for the Invalid Objects and Problem Paths messages; version-aware 5.1 skip

- Agents: Pshelly (briefed by the consultant).
- Problem Paths `Error Message` (raw exception text) and Invalid Objects `Messasges` now go through `ConvertTo-OZOExcelLiteral`; the latter after `Select-Object -Unique`. CHANGELOG 1.1.1 has a line for the Error Message cell. New tests fail on the old code: an error message starting with `=` or `-5` stays text; the Invalid Objects guard is pinned in `Script.Tests.ps1`.
- ~~**For the human:** the Invalid Objects column header is spelled `Messasges` (a typo since 1.0.0). It's kept, because renaming it would change the output; fixing it needs your decision.~~ Answered 2026-12-16: the human chose to rename it to `Messages` in 1.1.1 (entry above).
- The `-File` exit-code tests now skip only for an installed copy that meets the `#Requires` minimum (`Get-OZOQualifyingModule`, which throws if no minimum is read, as in OZO-AD-Manage-Directory-Objects), so they run on 5.1 here.
- Tests: 98 passed with ImportExcel 7.8.10, 89 passed and 9 skipped without, on 7.6.11 and 5.1. PSScriptAnalyzer clean.

## 2026-12-16 Commela's follow-ups: Messages guard and test-double fix

- Agents: Pshelly (briefed by the consultant).
- Item Detail `Messages` cell now goes through `ConvertTo-OZOExcelLiteral`. Every message the script records starts with fixed script text, so the workbook doesn't change (no CHANGELOG line); the guard is defence in depth. New `Script.Tests.ps1` tests: the cell is guarded (fails on the old code) and every `$this.Messages.Add` argument starts with fixed text, not a formula character.
- `New-OZOTestModuleRoot` creates its folder before the loop, so it exists even when every module is left out.
- Tests: 95 passed (7.6.11) and 89 passed, 6 skipped (5.1, installed OZO copies) with ImportExcel 7.8.10; 86 passed, 9 skipped (7) and 80 passed, 15 skipped (5.1) without. PSScriptAnalyzer clean.

## 2026-12-16 Function consolidation, Phase 2 (1.1.1)

- Agents: Pshelly (briefed by the consultant)
- Replaced `ExcelText` and the inline `-File` test with OZOStrings 1.5.0 `ConvertTo-OZOExcelLiteral` and OZO 1.10.0 `Test-OZOProcessScript`; `#Requires` OZO 1.10.0 and OZOStrings 1.5.0 (new). Cells starting with tab or CR are now wrapped too (CHANGELOG).
- Tests: dev-module functions copied into the fakes; `#Requires` version tests; real-module run; PaulBlart's real ImportExcel test. Fixed a test-double bug: the fake `Export-Excel` compared arrays with `-ne` (`@($null) -ne '*'` is False), so it never turned number-like text into numbers or made hyperlinks without `NoHyperLinkConversion`; now `-notcontains`. 81 passed, 7 skipped on 7.6.11 and 5.1; 88 passed with ImportExcel 7.8.10. PSScriptAnalyzer clean.

## 2026-12-13 Gallery publish verified

- Agents: consultant
- The human signed and published 1.1.0; the consultant checked the Gallery nupkg (ID, version, Valid signature with thumbprint 19427FB7...529D, timestamped) against `git archive` of v1.1.0: match. AD lab VMs shut down.

## 2026-12-13 Release v1.1.0 (merge-release)

- Agents: consultant
- PR #2 squash-merged to main (ca375c1); release v1.1.0: https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/releases/tag/v1.1.0. development rebuilt from main.
- Next: the human signs and publishes 1.1.0 to the PowerShell Gallery; then the consultant verifies it.

## 2026-12-13 Third pass: the human's review and D7 (handoff)

- Agents: consultant, Contesta, Linny
- The human approved D2-D5 and start year 2025, and chose Linny's two proposals (D7): disabled users on Users only; non-user group members noted by class, not passed to Get-ADUser. Consultant implemented and wrote the tests (fake Get-ADUser now reads inetOrgPerson).
- Contesta D7 audit: green and sound, 72 on 5.1 and 7. Mutants: D7-M1 (disabled branch restored) killed; D7-M2 (class check dropped) killed; D7-M3 (empty guard flipped) killed; D7-M3b (empty guard removed) survived, accepted (defensive; real objectClass always set); D7-M4 (`continue` removed) killed; D7-M5 (inetOrgPerson out of the list) killed; D7-M6 (group-loop catch message deleted) survived, then killed by the consultant's new test.
- Linny's AD lab run 2 passed (entry below). Next: merge-release (the human asked for it after this handoff); the human signs and publishes 1.1.0.

## 2026-12-13 AD lab run 2 (Linny, D7)

- Working-tree script (uncommitted D7 changes, SHA-256 `BA5A448D...24793E99E`, same on client) on the AD lab client, WinPS 5.1 and pwsh 7.6.11, real AD and ImportExcel 7.8.10. Test OU with `D7 Outer` = {enabled user, `D7 Inner` = {disabled user, computer}} and `D7 IOP` = {inetOrgPerson}; deleted afterwards. **All checks pass** on 5.1 and 7.
- Group folder: Users has the enabled and the disabled user; Item Detail: "The D7 Outer [recursive] group has a member of class computer, which isn't listed on the Users sheet: CN=D7-COMP,..."; no "unable to get SID" message. Disabled user not on Invalid Objects (only the inetOrgPerson SID, "ObjectClass inetOrgPerson is not handled", as D7 says). A folder whose only ACE is the disabled user: no Invalid Objects sheet.
- Real `Get-ADGroupMember -Recursive` returns `objectClass` `computer` for a computer, `user` for users, `inetOrgPerson` for an inetOrgPerson (fakes confirmed). `Get-ADUser` reads an inetOrgPerson by name and by its ADPrincipal (**Verified**, was Inferred).
- Exit codes (`-File`): success 0/0; missing OutDir 1/1; missing Path 1/1 (5.1/7); no workbook on failure.
- Seen, not a D7 change: when no groups are found the Groups sheet is written empty (no header row), so `Import-Excel` on it errors "No column headers found".

## 2026-12-13 Second pass (handoff)

- Agents: consultant, Linny, Contesta, Pshelly, Commela
- AD lab run passed (Linny); Contesta audit green and sound with gaps (M10, M11, M12, M14, M21 survived; M07, M20 equivalent), Pshelly added 8 tests (69), re-audit green and sound, all five killed; Commela README note and credits.
- Next: the human reviews D2-D5 and Linny's two behaviour proposals; merge-release.


## 2026-12-13 Credits and Notes (Commela)

- Docs only. README Notes: bullet on `[`/`]` in OutDir (ImportExcel 7.8.10 can't read the report back; source Linny, `claude/labs/ozo-ad-lab.md` and OZO-AD-Active-Users-Report LOG). Credits: Linny added to README and Contributors; Contesta's "audit still to come" replaced; Pshelly's audit-gap tests noted. README test commands match KNOWLEDGE.md. Not committed.

## 2026-12-13 Contesta re-audit

- Official run (uncommitted tests, script at `50800e4`, unelevated): 69/69 passed on WinPS 5.1 and pwsh 7, exit 0 both. M10/M11/M12/M14/M21 each killed on 5.1 and 7 by its new test. Verdict: green and sound, gaps closed. Not committed.

## 2026-12-13 Audit gaps closed (Pshelly)

- Tests only, script unchanged. Fakes: `UserFails`/`GroupFails`. 8 new tests: Get-ADUser/Get-ADGroup failing after Get-ADObject found the object (M10/M11), the same orphaned SID and the same group under two items (M12/M21), an `&` caller's `$LASTEXITCODE` (M14), a disabled user reached only through a group; the wildcard test now checks only `Finance` is listed.
- 69/69 pass on WinPS 5.1 and pwsh 7, exit 0 both; PSScriptAnalyzer 0 at Warning/Error. Each new test fails against its mutant (temp copies, 5.1 and 7); M13 rerun confirms the `SetShouldExit` guard is tested; KNOWLEDGE.md, the test comment and powershell-pitfalls.md corrected. Contesta's audit not yet rerun. Not committed.

## 2026-12-13 Contesta audit

- Official run at `50800e4`, unelevated: 61/61 passed on WinPS 5.1 and pwsh 7, exit 0 both. Verdict green and sound, with gaps. 25 mutants: 18 killed, 7 survived (M07, M10, M11, M12, M14, M20, M21); missing tests for Pshelly in STATUS.md. The `SetShouldExit` guard is tested after all (M13 killed by 6 tests). Not committed.

## 2026-12-13 AD lab run (Linny)

- Script at `50800e4` (development), run on the AD lab client (Windows 11, WinPS 5.1.26100.1591 and pwsh 7.6.11, RSAT AD 1.0.1.0, ImportExcel 7.8.10, OZO 1.9.1, OZOAD 1.1.1, OZOFiles 1.2.0, OZOLogger 1.2.1) against `contoso.com`. Test objects in a temporary OU, deleted afterwards. **All checks pass** on 5.1 and 7.
- `Get-ADObject -LDAPFilter "(objectSid=<sid>)"`: user SID -> `user lt-user1`, group SID -> `group LT Group A`; deleted user's SID and a foreign SID (`S-1-5-21-1111111111-2222222222-3333333333-1001`) -> `$null`, no error. Both land on Invalid Objects with "No object with this SID was found in the domain...".
- `Get-ADUser -Identity <ADPrincipal from Get-ADGroupMember -Recursive>`: works for users (incl. a user nested through a second group). A **computer** member fails ("Cannot find an object with identity: 'CN=WIN-4AEOJJVTM8K,...'"); the script notes it on Item Detail and carries on (expected; computers aren't listed anywhere else).
- Exit codes, `-File`: success 0 (`powershell.exe`, `pwsh`); bad OutDir 1/1; missing Path 1/1. Control: the same copy with `$Host.SetShouldExit(1)` removed exits **0** on failure under both, so the guard is needed and works.
- End-to-end on a 5-item tree: sheets Item Detail, Users, Groups, Invalid Objects as expected; item `=1+1` stored as a string, 0 formula cells. OutDir `Out [x]` (brackets) works, all four sheets written. Disabled users appear on both Users and Invalid Objects (as 1.0.0's filter does; noted for Pshelly).

## 2026-12-13 (handoff)

- Agents: consultant, Pshelly, PaulBlart, Lawra, Commela
- PaulBlart: no critical, high or medium findings; L1 formula injection fixed (StringBuilder, verified against real ImportExcel 7.8.10), L2 warning when OutDir is under Path. 61 tests pass on 5.1 and 7.
- Lawra: standard licence wording, start year 2025. Commela: README and help pass (M3). The human approved the onboarding plan (D6).
- Next: AD lab check of the SID lookup (Linny; ask orchestrator-77 for the lab); Contesta audit; the human reviews D2-D5 and the start year.
## 2026-12-13 (later)

- Agents: Pshelly (PaulBlart's L1 and L2)
- L1: formula-like text (`=`, `+`, `-`, `@`) in item names and AD columns written literally; `-NoHyperLinkConversion '*'` when ImportExcel supports it. Verified against real ImportExcel 7.8.10. L2: warning when OutDir is inside Path. DECISIONS D5.
- 61 tests pass on 5.1 and 7; the 7 new L1/L2 tests that should, fail without the fixes. Fake Export-Excel now mimics the real cell rules. Not committed.

## 2026-12-13

- Agents: Pshelly (called by the consultant while the human slept)
- M2: reviewed and fixed the script; version 1.1.0, CHANGELOG row, README exit-code and test sections, SECURITY.md, PSScriptAnalyzerSettings.psd1. Parameters, defaults, sheet and column names unchanged.
- M4: Tests/ suite (fake modules in child processes, after OZO-AD-Manage-Delegations): 52 passed on 5.1 and 7; against 1.0.0, 28 fail. PSScriptAnalyzer clean at Warning/Error.
- Plan questions decided conservatively in DECISIONS.md D2-D4, for the human to review. Nothing committed.

## 2026-12-04

- Agents: consultant, Pshelly
- Onboarding: Pshelly read the README, CHANGELOG and script; ran PSScriptAnalyzer (6 Information findings, trailing whitespace) and the parser (clean).
- Created `agents-documentation/` and the onboarding plan; added the agent-documentation pointer to the repo-root `CLAUDE.md`.
- No code or project docs changed. Main findings: no test suite (critical), `-Ideneity` typo drops all recursive group members, unresolved SIDs not flagged, broken `PSScriptInfo` links, README tabs and parameters out of step with the code.
