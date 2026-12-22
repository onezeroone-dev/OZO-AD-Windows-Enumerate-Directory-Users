# OZO AD Windows Enumerate Directory Users: onboarding plan (variant 1)

Status: **Done** 2026-12-13. M1 to M4 finished and v1.1.0 released; the lab tests and later work are in STATUS.md.

Author: Pshelly, 2026-12-04.

The script is read-only against AD and the file system and writes one Excel
workbook. Its value is in being right about who has access, so the review
focuses on correctness of SID resolution and group expansion. The `-OutDir`
and `-Path` parameters and the existing sheet names must keep working.

## 1. Read and understand the project (M1)

Read in this order:

1. `README.md`: the promised sheets and parameters.
2. `ozo-ad-windows-enumerate-directory-users.ps1`: `OZOMain`, then
   `OZOChildItem`, then `OZOADObject`.
3. `Get-OZODirectorySummary` in OZOFiles 1.1.0 (installed locally) and the
   OZO helpers it uses: what it returns, whether it recurses, how it reads
   ACLs, and how it records long and problem paths.

Questions to answer and record in KNOWLEDGE.md:

- Does `objectSIDs` hold only explicit ACEs, or inherited ones too? Owner SIDs?
- Is "Last Modified" the newest write time anywhere below the item?
- How should built-in and well-known principals (Everyone, Authenticated
  Users, BUILTIN\Users) appear? Today they're silently dropped.
- What do users in trusted domains and foreign security principals look like?
- How big are the shares it's used on? Ask the human.

## 2. Initial code review by Pshelly (M2)

Scope: the script, its help and `PSScriptInfo`. OZOFiles issues go in an
"outside scope" list.

What I'll run: `Invoke-ScriptAnalyzer -Path . -Recurse` (baseline 2026-12-04:
6 Information, trailing whitespace only), the parser on 5.1 and 7,
`Test-ScriptFileInfo`. Manual checks: error handling, `$null` handling in
`Switch`, AD filter syntax, caching of repeated AD lookups, output design,
exit codes, and the README-versus-code contract.

Findings from the first read, to confirm:

**Must fix**

- `ozo-ad-windows-enumerate-directory-users.ps1:164`: `-Ideneity` typo; no
  recursive group member ever reaches the Users sheet. Fix: `-Identity`, and
  handle non-user members (computers, contacts) by object class rather than
  failing.
- `:207`: `$this.Validates -eq $false` should be an assignment.
- `:196-213`: unresolved SIDs (null result or exception) aren't marked
  invalid, so the Invalid Objects sheet misses exactly the legacy-domain SIDs
  it exists for. Also use a variable, not `$this.objectSID`, in the filter.
- `:161`: `Get-ADGroupMember -Recursive` unguarded.
- Exit code always 0.

**Should fix**

- `:10,11,16,29`: `Enumrate` in every `PSScriptInfo` and help URI (broken
  Gallery links).
- `:74`: check `OutDir` is writable (as the other scripts do with
  `Test-OZOPath -Writable`) and that `Path` exists.
- Cache resolved SIDs and group expansions across child items; the same
  groups are expanded under every folder.
- `:88`: `Get-ChildItem` without `-Force` skips hidden items; no error
  handling for unreadable paths.
- `SupportsShouldProcess` declared, never used (read-only script).
- No `.SYNOPSIS` beyond "See description."; no `.EXAMPLE`; no `Set-StrictMode`.

**Consider**

- Report well-known principals (Everyone and similar) on the Item Detail
  sheet, since "open to everyone" is the answer the reader most needs.
- Round "Total size (GB)".

## 3. Comments and documentation pass with Commela (M3)

Commela should look at:

- Comments against the OZO house style (several methods lack the `# METHODS:`
  labels used in the sister scripts; "recusrively", "configuation",
  "Messasges" column header on line 115).
- README: sheet names that don't match the code ("Item&Detail", "Invalid
  SIDs"), "six tabs", the nonexistent `LongLength` parameter, usage block
  showing optional parameters as required, a note on personal data in the
  workbook, and a credits section.
- Help: real `.SYNOPSIS`, a runnable `.EXAMPLE`, `.OUTPUTS`.

## 4. Automated test suite (M4)

**CRITICAL finding: there is no automated test suite.** Per the global
testing standard this stays with the critical findings until fixed.

Proposed Pester 5+ suite (Pester 6.2.0 is on the workstation):

- `tests/Unit/`: runs anywhere. Build a small folder tree in `TestDrive:`
  for real `Get-ChildItem` behaviour, and mock `Get-OZODirectorySummary` to
  return chosen SIDs, plus `Get-ADObject`, `Get-ADUser`, `Get-ADGroup`,
  `Get-ADGroupMember` and `Export-Excel` (ActiveDirectory and ImportExcel
  aren't installed on `ZA-XPS-8940`, so define stubs first). Cases:
  - user SID, group SID with nested members, disabled user;
  - SID that resolves to nothing, SID lookup that throws (both on the
    Invalid Objects sheet);
  - group containing a computer account;
  - non-domain SIDs ignored (or reported, if that's changed);
  - long and problem paths produce their sheets only when present;
  - `OutDir` missing or unwritable; `Path` missing; empty `Path`.
- Each must-fix bug gets a test that fails on the current code first.
- `tests/Lab/` tagged `Lab`: a share on the lab DC with known ACLs, nested
  groups and an orphaned SID, checked against the workbook
  (`~/Git/Orchestrator/claude/labs/ozo-ad-lab.md`). Excluded by default. Not
  started for this onboarding.

## Teammates

- **Lawra**: the workbook lists names, account names and email addresses of
  everyone with access to a share. She should advise on personal-data
  handling and a README note before the next release.
- **Linny**: how file-share ACLs are usually structured (AGDLP, nested
  groups, SID history after migrations), so the report answers the questions
  administrators actually ask.
- **Commela**: M3.
- **Contesta**: runs and audits the suite once it's meant to be complete.
