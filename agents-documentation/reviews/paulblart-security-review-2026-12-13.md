# Security review: OZO AD Windows Enumerate Directory Users 1.1.0

Reviewer: PaulBlart (security). Date: 2026-12-13. Branch `development`, uncommitted 1.1.0 by Pshelly. Read-only review; no code changed.

## Verdict

No critical, high or medium findings. 1.1.0 is safe to commit from a security point of view. Two low findings and three informational notes below; none needs operator friction to fix. Publishing still waits on the AD lab check named in STATUS.md (a correctness check, not a security one).

## Scope and method

- Read in full: `ozo-ad-windows-enumerate-directory-users.ps1`, `README.md`, `SECURITY.md`, `agents-documentation/STATUS.md`, `Tests/Invoke-UnitTests.ps1`, `Tests/Support/OZOTestDoubles.ps1`.
- Sampled: `Tests/Support/OZOFakes.psm1` (header, load guard, helpers), `Tests/Unit/Script.Tests.ps1` (command allow-list), installed `OZOLogger` 1.2.1 and `OZOFiles` 1.2.0 (event channel; directory walk), ImportExcel `Public/Export-Excel.ps1` on GitHub master (formula handling).
- Ran: `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1` -> 0 findings. `git log --all -p` grep for password/apikey/NuGetApiKey/secret/token -> no hits.
- Not available: gitleaks, osv-scanner (not installed). ImportExcel isn't installed on this workstation, so its version wasn't checked locally. Real AD not exercised (lab check pending).

## Threat model (short)

- **Asset:** the workbook (who can reach which top-level folder, plus names, account names, email addresses); the operator's session, which can read the whole share and the domain.
- **Who runs it:** a file-server or AD administrator, interactively or as a scheduled task. It doesn't need elevation: reading ACLs and AD uses the account's ordinary rights.
- **Untrusted inputs:** item names under `Path` (anyone with create rights on the share can choose them), ACL SIDs, AD attribute values (names, emails, group names), error text. `Path` and `OutDir` are operator input, not a trust boundary.
- **Not an attack surface:** no network listener, no credentials handled, no writes to AD or the file system other than the workbook and the `Test-OZOPath` probe file.

## Pshelly's claims, checked

- **Read-only:** confirmed. Only `Get-AD*`, `Get-ChildItem`, `Get-Item`, `Test-Path`, `Get-OZODirectorySummary` (read) and `Export-Excel` (the workbook). `Test-OZOPath -Writable` creates and immediately deletes a temporary file in `OutDir` (documented in OZOFiles).
- **LDAP filter (`ozo-ad-windows-enumerate-directory-users.ps1:348-349`):** confirmed safe (CWE-90 mitigated). `SecurityIdentifier::new()` throws on anything that isn't a well-formed SID, and `.Value` is the canonical `S-1-...` form, digits and dashes only, so no LDAP metacharacter can reach the filter. The `-Like "S-1-5-21*"` pre-filter at :292 is not the control; the parse is.
- **Event log:** confirmed it carries paths, group names, DNs and AD/file error text, no credentials. OZOLogger 1.2.1 writes to `One Zero One/Operational`, or `Microsoft-Windows-PowerShell/Operational` event 4100 when that provider is missing. SECURITY.md already states this as an accepted risk; the wording is accurate enough (I haven't verified each channel's read ACL on this machine, so "usually" is the right word).
- **`-LiteralPath` with `-Path` wildcard fallback (:133-143, :154-160):** no security impact. A wildcard only widens what the operator asked to list; it can't run code or cross a privilege boundary.

## Findings

### L1 (low): spreadsheet formula injection from item names

- **Where:** `ozo-ad-windows-enumerate-directory-users.ps1:219` and `:222` (`"Name" = $_.childItem.Name`), exported at `:224`. Same mechanism, less reachable: AD-sourced columns at `:226-229` (Users) and `:231` (Groups).
- **Weakness:** CWE-1236, Improper Neutralization of Formula Elements in a CSV/spreadsheet file.
- **Verified mechanism:** ImportExcel's `Export-Excel` writes any string starting with `=` as a cell formula (`elseif ($v[0] -eq '=') { ...Formula = ($v -replace '^=', '') }`); no parameter turns this off (`-NoNumberConversion` and `-NoHyperLinkConversion` don't cover it). Read from GitHub master, not from an installed copy.
- **Attack path:** someone with create rights at the top of an audited share makes a folder named, for example, `=HYPERLINK(...)` built from `CHAR()` calls (Windows forbids `"` in names, but `CHAR()`, `&` and parentheses are allowed). When the administrator opens the workbook in Excel, the formula evaluates in the administrator's session: a deceptive link, a misleading value, or a formula that tries to send other cells to a URL. Users can't normally rename themselves or groups in AD, so the AD columns need a delegated or compromised account.
- **Impact:** limited. Modern Excel blocks DDE by default and warns on most external content; the data in the workbook (names, accounts, emails) is mostly readable by any domain user anyway. Likelihood is low: many shares don't let ordinary users create items at the top level.
- **Fix direction (no operator friction):** before export, neutralise text values that start with `=` (and, for good measure, `+`, `-`, `@`) in the item Name column and the AD-sourced columns, for example by prefixing a single quote or writing those cells as text. The full `Path` columns start with a drive letter or `\\` and are safe as they are. Owner: **Pshelly**. Test (Contesta audits): a fake item named `=1+1` must reach the Item Detail sheet as the literal text `=1+1`; the test fails on 1.1.0 if the fake `Export-Excel` records formula-looking strings, so the fake may need to mimic the `=` rule.

### L2 (low): defaults can drop the workbook into the share being audited

- **Where:** `ozo-ad-windows-enumerate-directory-users.ps1:63-64`: both `OutDir` and `Path` default to the current location.
- **Weakness:** CWE-276/CWE-200 by default configuration (exposure of the report to the audited audience).
- **Attack path:** an operator runs `cd \\server\share; ozo-ad-windows-enumerate-directory-users`. The workbook lands in the share root, inherits its ACL, and every user of the share can read who has access to what (and the next run lists it as an item).
- **Impact:** low; operator error, and most of the content is readable from AD anyway, but it does reveal the access map and problem paths.
- **Fix direction:** changing the default would break backwards compatibility, so don't. Log a Warning (no prompt, no failure) when `OutDir` is `Path` or under it, and say "write the workbook outside the share" in the README. Owner: **Pshelly** (warning), **Commela** (README).

### I1 (informational): module scope in the README (the cross-repo pattern)

- **Applies here, partly.** `README.md:17-27` tells the operator to use an Administrator PowerShell but runs `Install-Module`/`Install-Script` without `-Scope`. PowerShellGet 1.x defaults to AllUsers there; PowerShellGet 2.x and PSResourceGet default to CurrentUser, so the result depends on the version. This script doesn't need elevation, but it is typically run by a privileged admin account or a scheduled task under a service account, which won't see modules installed in another profile, and a privileged account shouldn't load modules from a user-writable folder.
- **Fix direction:** add `-Scope AllUsers` to both commands, matching the Administrator prompt the README already asks for, and add a line that the script itself needn't run elevated. Owner: **Commela**.

### I2 (informational): test harness safety: sound

- Refuses elevated sessions (`Tests/Invoke-UnitTests.ps1`, `Tests/Support/OZOTestDoubles.ps1` top).
- Child processes get a PSModulePath with the fakes first (`OZOTestDoubles.ps1`, `Start-OZOTestProcess`); the RSAT ActiveDirectory module in `$PSHOME\Modules` comes after them.
- `New-OZOTestModules` runs a probe that imports the modules the same way and throws, before any test, unless each faked command is a function from the TestDrive fakes.
- `OZOFakes.psm1` refuses to load without `OZO_TEST_LOG`/`OZO_TEST_STATE`, and `Script.Tests.ps1` fails if the script calls a command that is neither faked nor on the harmless list.
- I see no way for a fake to fall through to the real `Get-AD*` cmdlets. Residual: the harmless list must be kept current when the script gains commands; the static test enforces that.

### I3 (informational): dependencies

- `#Requires` pins only `OZO` 1.6.0 as a minimum; ImportExcel, OZOFiles and OZOLogger are unpinned, which is normal for a Gallery script. No known-vulnerable version checked: osv-scanner unavailable, and ImportExcel isn't installed here. No action requested.

## Outside the scope of this review

- `OZOFiles` `Get-OZODirectorySummary` uses `Get-ChildItem -Recurse`. Whether Windows PowerShell 5.1 follows junctions there (a loop or an inflated summary from a planted link) is from memory and unverified; worth a look in the OZOFiles repo, not here.
- Report completeness, not security: recursive members that aren't users (computers, gMSAs, foreign security principals) go to Messages, not to Users, so the Users sheet can undercount who has access. Worth one line in the README.

## For Commela

- `README.md:17-27`: add `-Scope AllUsers` to `Install-Module` and `Install-Script`; say the script needn't run elevated (I1).
- Advise writing the workbook outside the audited share (L2).

## For Lawra

- The workbook and the event log hold personal data (names, account names, emails, DNs). SECURITY.md lists both as accepted risks by design; please confirm that wording, and the advice to restrict and delete the workbook, meets the GDPR points you're already reviewing. No breach or CRA duty arises from these findings.
