# Agent documentation: OZO AD Windows Enumerate Directory Users

A PowerShell script (`ozo-ad-windows-enumerate-directory-users.ps1`, published to the PowerShell Gallery as `ozo-ad-windows-enumerate-directory-users`) that walks each top-level item under a path (typically a file share), resolves the domain SIDs in its permissions to AD users and groups (expanding groups recursively), and writes an Excel workbook of users, email addresses, groups, sizes, last-modified dates, long paths and problem paths, to show which folders are in use and by whom.

These files carry project state between sessions. They're written for an
agent, but they're readable by the operator. They're maintained by the
`handoff` skill.

## Reading order for a new session

1. [STATUS.md](STATUS.md): where things stand and what to do next. Start here.
2. [PLAN.md](PLAN.md): goals and milestones, done and pending.
3. [KNOWLEDGE.md](KNOWLEDGE.md): facts, commands, pitfalls and expertise.
4. [DECISIONS.md](DECISIONS.md): why things are the way they are.
5. [SOURCES.md](SOURCES.md): research references.
6. [LOG.md](LOG.md): session history, if you need more context.

Approved plans are kept in [plans/](plans/), named
`<project>-<subject>-plan-<variant>.md`.

## Other project docs

- [../README.md](../README.md): description, worksheets, prerequisites, installation, syntax, parameters, examples, exit codes, personal data and how to run the tests.
- [../CHANGELOG.md](../CHANGELOG.md): 1.0.0 (2025-05-20) and 1.1.0 (unreleased).
- [../SECURITY.md](../SECURITY.md): supported versions, how to report a vulnerability, and risks accepted by design.
- [../LICENSE](../LICENSE): GNU General Public License, version 2 only (GPL-2.0-only).
- [../Tests/](../Tests/): Pester unit suite, run with `Tests/Invoke-UnitTests.ps1`.
- [../ozo-ad-windows-enumerate-directory-users.ps1](../ozo-ad-windows-enumerate-directory-users.ps1): the whole program.

## Contributors

Agents who have worked on this project, with their role. Each handoff adds
anyone new. Commela builds the credits in the repo's root README from this
list, so keep it accurate and don't remove past contributors.

- Claude (consultant): onboarding setup and coordination
- Pshelly: PowerShell expert; onboarding plan, code review and fixes (1.1.0), unit test suite, tests closing Contesta's audit gaps; the switch to the OZO and OZOStrings module functions and its tests (1.1.1)
- PaulBlart: security review of 1.1.0; asked for the test against the real ImportExcel (1.1.1)
- Lawra: licensing review and licence wording
- Commela: comments, help and documentation (M3); wording pass (1.1.1)
- Contesta: test audit and official run of 1.1.0 (green and sound, 69 tests, after Pshelly closed the gaps); test audit of 1.1.1
- Linny: Active Directory lab run with real AD and ImportExcel 7.8.10 (1.1.0)
