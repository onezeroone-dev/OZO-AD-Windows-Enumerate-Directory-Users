# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

## Environment and commands

- There is **no test suite** and no test command yet. Proposed: `Invoke-Pester -Path ./tests -ExcludeTagFilter Lab` from the repo root. **Verified** (2026-12-04): no tests in the repo.
- Lint: `Invoke-ScriptAnalyzer -Path . -Recurse`. On 2026-12-04 (PSScriptAnalyzer 1.25.0, PowerShell 7.6.10): 6 findings, all `PSAvoidTrailingWhitespace` (Information). **Verified**. It sees little inside classes, where all logic lives. **Inferred**.
- Parses cleanly in PowerShell 7.6.10. **Verified** (2026-12-04).
- On `ZA-XPS-8940` (2026-12-04): OZO 1.7.0, OZOFiles 1.1.0, OZOLogger 1.1.0, Pester 6.2.0, PSScriptAnalyzer 1.25.0 installed; **ActiveDirectory and ImportExcel are not**. **Verified** (`Get-Module -ListAvailable`).

## Architecture and key facts

- One file, 265 lines, version 1.0.0, `#Requires -Modules ActiveDirectory,ImportExcel,OZO (>= 1.6.0),OZOFiles,OZOLogger -Version 5.1`. **Verified** (read 2026-12-04).
- Classes: `OZOMain` (validate `OutDir`, iterate top-level children of `Path`, write workbook), `OZOChildItem` (calls `Get-OZODirectorySummary` from OZOFiles, keeps SIDs starting `S-1-5-21`, expands groups with `Get-ADGroupMember -Recursive`), `OZOADObject` (resolves a SID with `Get-ADObject`, then `Get-ADUser` or `Get-ADGroup`). **Verified**.
- Only the **top-level** items of `Path` become report rows; deeper content is summarised by `Get-OZODirectorySummary`. **Verified** for the script; what the summary covers is **Inferred** until OZOFiles is read.
- Workbook sheets: "Item Detail", "Users", "Groups", and when non-empty "Invalid Objects", "Long Paths", "Problem Paths". README calls them "Item&Detail", "Invalid SIDs" and so on, and documents a `LongLength` parameter that doesn't exist. **Verified**.
- The workbook contains names, account names and email addresses. **Verified**.

## Pitfalls and fixes

- Line 164: `Get-ADUser -Ideneity` (typo). Every call fails with a parameter-binding error, is caught, and becomes a message, so **no recursive group member is ever added** to the Users sheet. **Verified** by reading; the effect is **Inferred** (high confidence).
- Line 207: `$this.Validates -eq $false` compares instead of assigning (same bug as OZO-AD-Active-Users-Report line 64). **Verified**.
- Line 196 and its `Catch` (210-213): a SID that matches nothing returns `$null` without throwing, the `Switch` on `$null` objectClass hits the default branch, and line 207's bug leaves `Validates` true; an exception also leaves it true. So unresolved SIDs (the "legacy domain" case the README promises to report) are **not** reported as invalid. **Inferred** from PowerShell semantics; test it.
- Line 196: `Get-ADObject -Filter {objectSid -eq $this.objectSID}`. **Hypothesis**: the AD filter parser can't evaluate `$this.objectSID`. Test in the lab.
- Line 161: `Get-ADGroupMember -Recursive` is outside any `Try`, fails on groups with foreign security principals or (through AD Web Services limits) very large groups, and runs again for the same group under every top-level folder. **Inferred**.
- `PSScriptInfo` URIs (lines 10, 11, 16, 29) say `Enumrate`, so the Gallery's project, licence and release-notes links are broken. **Verified** by reading; the 404s are **Inferred**.
- `ValidateEnvironment` checks only that `OutDir` exists, not that it's writable, and never checks `Path`. **Verified**.

## Developed expertise

- Domain account and group SIDs start `S-1-5-21-`; built-in principals (`S-1-5-32-*`, `S-1-1-0` Everyone, `S-1-5-11` Authenticated Users) are skipped by the filter on line 153, so a folder open to Everyone shows no users. **Inferred**; worth stating in the README.

## Hypotheses to test

- The filter hypothesis and the invalid-SID path above, as mocked unit tests and lab tests.
