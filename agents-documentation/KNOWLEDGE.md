# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

## Environment and commands

- **Unit tests** (2026-12-13): `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1` and `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1` from the repo root, unelevated. 69 tests (2026-12-13, after Contesta's audit gaps), all passing on 5.1 and 7 with Pester 6.2.0. **Verified**. `-ScriptPath <copy>` runs them against another copy: against 1.0.0 (`git show 7e7ba69:ozo-ad-windows-enumerate-directory-users.ps1`), 39 of the 69 fail (pwsh, 2026-12-13), including every test titled `[1.0.0 bug]`. **Verified**.
- **Test design:** the behaviour tests run the real script with `-File` in a child process whose PSModulePath starts with fake ActiveDirectory, ImportExcel, OZO, OZOFiles and OZOLogger modules (`Tests/Support/OZOFakes.psm1`, state in JSON, calls recorded as JSON lines), modelled on OZO-AD-Manage-Delegations. A probe refuses to run the tests unless every faked command resolves to a fake; RSAT ActiveDirectory **is** installed on ZA-XPS-8940 now (1.0.1.0, seen 2026-12-13), so that probe matters. `Script.Tests.ps1` fails if the script calls a command that is neither faked nor on a harmless list.
- **Unit tests, 1.1.2** (2026-12-18, Contesta: green and sound at `7b22ef6`), 99 tests, Pester 6.2.0, ImportExcel 7.8.10 on PSModulePath: on 7.6.11, 99 passed; on 5.1.26100, 93 passed and 6 skipped (the `#Requires` and real-module tests, skipped because OZO 1.10.0 and OZOStrings 1.5.0 are now installed for all users on the workstation; run them on a 5.1 host without those, such as a lab VM, after any change to `#Requires` or the exit-code path). The new `[1.1.2]` test pins `.EXTERNALMODULEDEPENDENCIES` to non-Gallery modules only. **Verified**.
- **Unit tests, 1.1.1** (2026-12-16, after Contesta's audit gaps), 93 tests, Pester 6.2.0: on 7.6.11, 84 passed and 9 skipped (ImportExcel not installed), or 93 passed with ImportExcel 7.8.10 on PSModulePath (saved to a scratch folder, not installed); on 5.1.26100, 78 passed and 15 skipped, or 87 passed and 6 skipped with ImportExcel. The 6 are the `#Requires` tests, skipped because OZO 1.9.1 and OZOStrings 1.4.0 are installed in `C:\Program Files\WindowsPowerShell\Modules`, which a 5.1 child process always searches. **Verified**. **Needs the development copies of OZO and OZOStrings** beside this repo (`..\OZO-PowerShell-Module`, `..\OZOStrings-PowerShell-Module`, on `development`) or in `$env:OZO_DEV_MODULE_ROOT`: `New-OZOTestModules` copies `Test-OZOProcessScript` and `ConvertTo-OZOExcelLiteral` from them, unchanged, into the fake OZO and OZOStrings modules, and throws if a copy is missing or older than the script's `#Requires`. `Behaviour.Tests.ps1` also runs the script with the real development OZO and OZOStrings (fakes for the rest), and checks that OZO 1.9.1, OZOStrings 1.4.0 or no OZOStrings stops it with exit 1 before it runs. `ImportExcel.Tests.ps1` (PaulBlart's request) writes through the real `ConvertTo-OZOExcelLiteral` and real `Export-Excel` and reads the cells back; skipped without ImportExcel.
- **The `SetShouldExit` guard is tested:** each fake module calls a function while loading, as ImportExcel does, and that reproduces the exit-code quirk, so removing the guard makes the failing `-File` runs exit 0 (Contesta's M13, 6 tests fail on 5.1 and 7). **Verified** 2026-12-13. A caller that runs the script with `&` relies on `exit 1` instead; one test covers it.
- **Known test gaps:** `Path` that exists but can't be listed isn't tested (needs ACLs); `-Confirm` isn't tested (child runs are `-NonInteractive`); the LDAP filter is checked only for its text, not against AD.
- Lint (2026-12-13): `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1` reports 0 at Warning or Error (1.25.0); 4 Information (PSUseOutputTypeCorrectly) in the test fakes only. Old baseline: `Invoke-ScriptAnalyzer -Path . -Recurse`. On 2026-12-04 (PSScriptAnalyzer 1.25.0, PowerShell 7.6.10): 6 findings, all `PSAvoidTrailingWhitespace` (Information). **Verified**. It sees little inside classes, where all logic lives. **Inferred**.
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

## Fixed in 1.1.0 (2026-12-13, Pshelly, M2)

Each has a test titled `[1.0.0 bug]` in `Tests/Unit/` that fails on 1.0.0. **Verified** on 5.1 and 7 with the fakes; not lab-tested.

- `-Ideneity` typo: group members now reach the Users sheet.
- `$this.Validates -eq $false`: now an assignment; unhandled classes go to Invalid Objects.
- Unresolved SIDs and failed lookups now go to Invalid Objects ("No object with this SID was found in the domain..." / "Unable to get AD object...").
- `Get-ADGroupMember` and `Get-OZODirectorySummary` failures are caught per group or item and noted on Item Detail; before, the exception escaped the constructor and no workbook was written.
- **"Total size (GB)" was always 0:** the script read `totalSize`, but OZOFiles has only ever had `totalSizeBytes` (checked in OZOFiles 1.0.0 to 1.2.0 source). **Verified**.
- Path with `[`/`]` now listed literally; OutDir checked as an existing, writable file-system folder (`Test-OZOPath -Writable -WhatIf:$false`); Path checked to exist.
- Exit codes 0/1 with the `SetShouldExit` guard from OZO-AD-Manage-Directory-Objects; `-WhatIf`/`-Confirm` around the workbook; PSScriptInfo URIs (`Enumrate`); help and HelpMessage; `Set-StrictMode -Version Latest`.
- **Strict mode trap found here:** member enumeration such as `$this.childItems.adObjects` throws "property cannot be found" under `Set-StrictMode -Version Latest` when every inner list is empty (5.1 and 7). The script now loops explicitly (`GetADObjects`, `GetSummaryPaths`). **Verified** by probe.

## ImportExcel cell rules (L1, 2026-12-13)

- `Export-Excel` (7.8.10) turns a string starting with `=` into a formula, a well-formed absolute URI into a hyperlink (unless `-NoHyperLinkConversion '*'`, added in 7.8.5) and a number-like string into a number; any other non-string, non-value-type object is written as its `ToString()` text with none of those conversions. The script wraps formula-like strings in a `StringBuilder` for that reason. **Verified** against real 7.8.10 on 5.1 and 7, and in source. The fake `Export-Excel` in `Tests/Support/OZOFakes.psm1` mimics these rules.

## Still open (outside 1.1.0)

- `Get-OZODirectorySummary` treats `[`/`]` in a top-level item's name as wildcards (OZOFiles; documented there). Items with such names get empty summaries. **Inferred** from OZOFiles 1.2.0 source.
- See DECISIONS.md D4 for proposals awaiting the human.
