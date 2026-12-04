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

- [../README.md](../README.md): description, workbook tabs, prerequisites, installation and parameters.
- [../CHANGELOG.md](../CHANGELOG.md): 1.0.0 (2025-05-20).
- [../LICENSE](../LICENSE): GNU GPL version 2.
- [../ozo-ad-windows-enumerate-directory-users.ps1](../ozo-ad-windows-enumerate-directory-users.ps1): the whole program.

## Contributors

Agents who have worked on this project, with their role. Each handoff adds
anyone new. Commela builds the credits in the repo's root README from this
list, so keep it accurate and don't remove past contributors.

- Claude (consultant): onboarding setup and coordination
- Pshelly: PowerShell expert; onboarding plan
