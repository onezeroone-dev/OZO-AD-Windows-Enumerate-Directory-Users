# Decisions

Append-only. Newest at the bottom. To change a decision, add a new entry that
supersedes the old one, and note that in the old entry.

## D1: Work on branch development for onboarding (2026-12-04)

- **Decision:** All onboarding work for this repo happens on the `development` branch.
- **Alternatives:** Working on `main`, or a dedicated `onboarding` branch.
- **Why:** Decided by the human 2026-12-04. Keeps `main` matching what's released while agents add documentation and, later, tests and fixes. The human squash-merges into `main`.
- **Revisit if:** The human sets up a different branching model for this repo.

## D2: Version 1.1.0, with exit codes and -WhatIf (2026-12-13)

- **Decision:** The M2 fixes ship as 1.1.0 (minor), not 1.0.1: besides bug fixes, the script now exits with 1 on failure and `-WhatIf` writes no workbook, which callers can see. Parameter names, defaults, worksheet names and column names are unchanged.
- **Alternatives:** 1.0.1 (fixes only); 2.0.0.
- **Why:** releases-and-publishing.md (minor for backwards-compatible changes); OZO Windows Event Log Provider Setup made the same exit-code change as 1.1.0. Decided by Pshelly while the human was asleep.
- **For the human to review.**

## D3: Failure means the run couldn't do its job; report content isn't failure (2026-12-13)

- **Decision:** Exit 1 only when OutDir isn't an existing, writable file-system folder, Path doesn't exist or can't be listed, the workbook can't be written, or an unexpected error stops the script. Invalid SIDs, unreadable items, failed group expansions and an empty Path exit 0 (the empty Path keeps its 1.0.0 warning and writes no workbook).
- **Alternatives:** Exit 1 when any item has a message (as OZO AD Manage Directory Objects does for failed entries).
- **Why:** The workbook exists to report those problems; a scheduled run that found an orphaned SID did its job. Least surprise for 1.0.0 callers, which always saw 0.
- **For the human to review.**

## D4: Plan questions answered with the backwards-compatible choice (2026-12-13)

The human was asleep and asked for best reasoning. Each is **for the human to review**; each "proposal" would be an opt-in switch or a later decision, not done.

- **Built-in and well-known principals (Everyone, Authenticated Users, BUILTIN\Users):** still left out, as in 1.0.0. Proposal: an opt-in switch that lists them on Item Detail, since "open to everyone" is what readers most need.
- **Hidden top-level items:** still skipped (`Get-ChildItem` without `-Force`), as in 1.0.0; OZOFiles skips hidden items below too. Proposal: opt-in `-IncludeHidden`.
- **"Messasges" column on Invalid Objects:** ~~spelling kept, because a consumer may read columns by name~~. **Reversed by the human, 2026-12-16:** renamed to "Messages" in 1.1.1; the human accepted the output change, and CHANGELOG 1.1.1 tells anyone reading the old column name to update.
- **"Total size (GB)":** now correct (it was always 0) but not rounded. Proposal: round to 2 decimals.
- **Objects of classes other than user and group** (computers, gMSAs, inetOrgPerson, foreign security principals) found directly on an ACL now appear on Invalid Objects as "ObjectClass X is not handled". This is what 1.0.0's code meant (`$this.Validates -eq $false` was meant to be an assignment); in practice 1.0.0 dropped them silently. Proposal: list computers and service accounts on their own sheet, and treat inetOrgPerson as a user.
- **Group members that aren't users** (computers) still produce a message on Item Detail, as 1.0.0 meant to (Get-ADUser fails for them).
- **SID lookup** now uses `Get-ADObject -LDAPFilter "(objectSid=<SID>)"` with the SID parsed by `SecurityIdentifier` first, instead of `-Filter {objectSid -eq $this.objectSID}`, whose evaluation of `$this.objectSID` was never verified. String SIDs in LDAP filters are accepted by Active Directory (Inferred, not lab-tested): **verify in the AD lab before release.**
- **Path:** a path that exists literally is listed with `-LiteralPath` (brackets work); a path that only matches as a wildcard pattern is still listed with `-Path`, as 1.0.0 did.
- **`-WhatIf`:** now writes no workbook and `-Confirm` asks once before writing it (1.0.0 declared `SupportsShouldProcess` but never called `ShouldProcess`). AD is still read and messages logged.
- **OZOFiles minimum version:** not raised. 1.0.0 and 1.1.0 of OZOFiles have known `Get-OZODirectorySummary` bugs (sizes count folders, `Validates` never False, failures on ALL APPLICATION PACKAGES). Proposal: require OZOFiles 1.2.0 in `#Requires`.
- **Caching AD lookups across items:** not done (no output change, but a larger edit). Proposal: cache resolved SIDs and group expansions; matters only on large shares (share size still unknown).
- **Licence and copyright line:** left as they are, as asked (`.COPYRIGHT` still says "GPL version 2.0", no copyright line, no GPL notice in `.NOTES`). copyright-and-licensing.md says older repos get the house wording when next touched: for the human and Lawra.

## D5: Workbook text written literally; warning when OutDir is inside Path (2026-12-13)

- **Decision (L1, CWE-1236):** before `Export-Excel`, a string that starts with `=`, `+`, `-` or `@` in the Item Detail Name column, the Users columns or the Groups column is wrapped in a `System.Text.StringBuilder`. ImportExcel writes any non-string object as the text of its `ToString()`, skipping its formula (`=`), hyperlink and number conversions, so the cell holds exactly the original text. Every `Export-Excel` call also gets `-NoHyperLinkConversion '*'`, but only when the installed `Export-Excel` has that parameter (added in ImportExcel 7.8.5, December 2022), so older ImportExcel versions keep working.
- **Alternatives:** prefixing a single quote (OWASP's CSV advice): in an .xlsx file the quote becomes part of the visible text, so names would change; setting cells through EPPlus after export (more code); no change.
- **Verified:** with ImportExcel 7.8.10 (saved to a temporary folder, not installed), on 5.1 and 7: a wrapped `=1+1`, `-5` and `@x` are String cells with no formula, and a URL with `-NoHyperLinkConversion '*'` has no hyperlink; an unwrapped `=2+2` becomes a formula.
- **Visible output changes, for the human to review:** a name like `=1+1` now shows as text instead of a formula result; a name that looks like a number with a sign (`-5`, `+1`) is now text instead of a number; text that is a full URL (for example an email-address field holding `https://...`) is now plain text, not a blue link. Column names, sheets, parameters and defaults are unchanged.
- **Decision (L2):** a Warning is logged (OZOLogger, as the other warnings) when the resolved OutDir is Path or a folder under it; nothing else changes and the defaults stay. Only a Path that exists literally is checked (a wildcard pattern isn't), and the comparison is textual, so a mapped drive and the UNC path of the same share aren't recognised as the same place.
- **For the human to review** (the warning is new event-log output).

## D6: The human approved the onboarding plan (2026-12-13)

- **Decision:** 2026-12-13: the human approved the onboarding plan (all unapproved plans approved, said 2026-12-13); the consultant decided open questions on the human's behalf, entries marked 'For the human to review'.
- **Why:** the human asked for the work to go ahead on best reasoning; D2-D5 record each choice so the human can reverse any of them.

## D7: The human approved D2-D5; disabled users on Users only; non-user group members noted by class (2026-12-13)

- **Decision:** The human approved every decision marked **For the human to review** (D2-D5) as recommended, and the copyright start year 2025. Those entries stand as written; the "For the human to review" marks in them are now settled by this entry. The opt-in proposals in D4 stay proposals.
- **Disabled users (Linny's lab proposal):** the human chose "Users only". A disabled user is listed on the Users sheet like any other and is no longer also on Invalid Objects ("User is disabled" is gone). Visible change: a run whose only invalid object was a disabled user writes no Invalid Objects sheet.
- **Group members that aren't users (Linny's lab proposal):** the human chose to check the object first. A recursive group member whose `objectClass` isn't `user` or `inetOrgPerson` is no longer passed to `Get-ADUser`; Item Detail gets "The <group> [recursive] group has a member of class <class>, which isn't listed on the Users sheet: <DN>" instead of "unable to get SID for user with DN ...". An empty `objectClass` keeps the old path. An `inetOrgPerson` member is still looked up as a user and then, as before, lands on Invalid Objects as "ObjectClass inetOrgPerson is not handled" (D4 proposal, unchanged).
- **Alternatives:** disabled users on Invalid Objects only; rewording the message without checking the class.
- **Why:** The human's review, 2026-12-13. Tests: four new or changed tests in `Tests/Unit/Behaviour.Tests.ps1` marked (D7) fail on the previous script; one pins the inetOrgPerson path.
