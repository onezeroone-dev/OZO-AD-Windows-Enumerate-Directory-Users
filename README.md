# OZO AD Windows Enumerate Directory Users
Reports which Active Directory users and groups have access to each item directly under a path.

## Description
The `ozo-ad-windows-enumerate-directory-users` script summarises each item directly under `Path` (typically the top-level folders of a file share), resolves the domain security identifiers (SIDs) in its access rules to Active Directory users and groups, expands each group's members recursively, and writes an Excel workbook to `OutDir`. It's for file-server and Active Directory administrators who want to know which folders are still in use and who can reach them.

Only domain SIDs (those starting `S-1-5-21-`) are resolved; built-in and well-known identities such as Everyone and BUILTIN\Users are left out. Hidden items directly under `Path` are skipped.

The workbook, named `<date and time>-ozo-ad-windows-directory-users.xlsx`, has up to six worksheets. The last three are written only when there is something to list.

|Worksheet|Contents|
|---------|--------|
|Item Detail|One row for each item directly under `Path`: its name, full path, the last write time of its newest child, its total size in gigabytes, whether it has long or problem paths, and any messages, such as a group whose members couldn't be read.|
|Users|Every user found, directly on an access rule or as a recursive member of a group, once each, disabled users included: last name, first name, account name and email address.|
|Groups|Every group found on an access rule, once each.|
|Invalid Objects|SIDs that no object in the domain has (for example from a legacy domain or a deleted account), SIDs whose lookup failed, and objects of classes other than user and group, such as computers, each with its messages.|
|Long Paths|Every path of 256 characters or more (the default of the OZOFiles module), with its length.|
|Problem Paths|Every path that couldn't be read, with its error message. The cause may be invalid characters, a long path or missing permissions.|

Recursive group members that aren't users, such as computers, are noted on the Item Detail worksheet with their object class rather than listed on the Users worksheet, so the Users worksheet can undercount who has access.

## Prerequisites
- Windows, with Windows PowerShell 5.1 or later.
- The ActiveDirectory module, part of the [Remote Server Administration Tools (RSAT)](https://learn.microsoft.com/troubleshoot/windows-server/system-management-components/remote-server-administration-tools).
- The [ImportExcel](https://github.com/dfinke/ImportExcel) module. Version 7.8.5 or later is recommended: with it, text that looks like a web address is written as plain text, not as a link.
- The [OZO](https://github.com/onezeroone-dev/OZO-PowerShell-Module) module, version 1.10.0 or later, the [OZOFiles](https://github.com/onezeroone-dev/OZOFiles-PowerShell-Module) and [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module) modules, and the [OZOStrings](https://github.com/onezeroone-dev/OZOStrings-PowerShell-Module) module, version 1.5.0 or later.
- An account that can read `Path` and everything under it, and read the domain. The script doesn't need to run elevated.

## Installation
This script is published to the [PowerShell Gallery](https://learn.microsoft.com/powershell/gallery/overview). The commands below install the modules and the script for all users, in the Program Files folder, so that a scheduled task or another administrator account can use them too. Run them in an Administrator PowerShell session; the script itself doesn't need one.

With PowerShellGet 2.x, the version included with Windows PowerShell 5.1:

```powershell
Install-Module -Name ImportExcel, OZO, OZOFiles, OZOLogger, OZOStrings -Scope AllUsers
Install-Script -Name ozo-ad-windows-enumerate-directory-users -Scope AllUsers
```

With PSResourceGet, included with PowerShell 7.4 and later:

```powershell
Install-PSResource -Name ImportExcel, OZO, OZOFiles, OZOLogger, OZOStrings -Scope AllUsers
Install-PSResource -Name ozo-ad-windows-enumerate-directory-users -Scope AllUsers
```

## Syntax
```powershell
ozo-ad-windows-enumerate-directory-users
    [-OutDir <String>]
    [-Path <String>]
    [-WhatIf]
    [-Confirm]
    [<CommonParameters>]
```

## Parameters
|Parameter|Description|Required|
|---------|-----------|--------|
|`OutDir`|Specifies the folder for the Excel report. The default is the current location.|No|
|`Path`|Specifies the path to inspect. Each item directly under it becomes a row in the report. The default is the current location.|No|
|`WhatIf`|Shows what would happen if the script runs. The checks still run, Active Directory is still read and messages are still logged, but no report is written.|No|
|`Confirm`|Prompts you for confirmation before writing the Excel report.|No|

Write the report outside the path you're inspecting, to a folder that only the people who need it can open. Both parameters default to the current location, so a run started from inside a share writes the report into that share, where its users may be able to read it and the next run will list it. When `OutDir` is `Path` or a folder under it, the script logs a warning and carries on.

## Examples
### Example 1: Report on a file share
```powershell
ozo-ad-windows-enumerate-directory-users -Path "\\server\share" -OutDir "C:\Reports"
```

This command reports on each top-level item of `\\server\share` and writes the workbook to `C:\Reports`.

### Example 2: See what would be written
```powershell
ozo-ad-windows-enumerate-directory-users -Path "D:\Shares\Finance" -OutDir "C:\Reports" -WhatIf
```

This command runs the checks, reads Active Directory and shows the path of the workbook that would be written, without writing it.

## Outputs
The script writes no objects to the pipeline. It writes one Excel workbook to `OutDir`, logs its messages to the Windows Event Log through the OZOLogger module, and sets these exit codes:

|Code|Meaning|
|----|-------|
|`0`|Success. This includes a run with `-WhatIf`, which writes no workbook, and a run where `Path` holds no items, which logs a warning and writes no workbook. SIDs that can't be resolved and groups whose members can't be read are reported in the workbook and aren't failures.|
|`1`|Failure: `OutDir` isn't an existing, writable folder, `Path` doesn't exist or can't be listed, the workbook can't be written, or an unexpected error stopped the script. Version 1.0.0 always exited with `0`.|
|`3010`|Not used. This is the One Zero One code for "restart needed"; the script never needs a restart.|

## Notes
- The script changes nothing in Active Directory or on the file system, apart from writing the workbook and a temporary file that checks `OutDir` is writable. It reports only what the account running it can read.
- Messages are logged even with `-WhatIf`, because writing to the event log doesn't support it.
- Item names and Active Directory values that start with `=`, `+`, `-`, `@`, a tab or a carriage return are written as plain text, so Excel never runs them as formulas or turns them into numbers.
- If the output folder's name contains `[` or `]`, the report is written normally and Excel opens it, but ImportExcel 7.8.10 can't read it back: `Import-Excel` and `Open-ExcelPackage` treat the path as a wildcard pattern and report that the file can't be found.

## Personal data
The workbook lists the names, account names and email addresses of everyone with access to the items under `Path`, and the event log holds paths and group names. Whoever runs the script is responsible for this data: make sure there is a lawful basis for collecting it, keep the workbook where only the people doing the review can open it, and delete it once the review is done. The script sends nothing anywhere else, and its author receives none of this data.

## Running the tests
The unit tests are in the `Tests` folder and use [Pester](https://pester.dev) 5.5 or later. They run the script in child processes where the ActiveDirectory, ImportExcel, OZO, OZOFiles, OZOLogger and OZOStrings modules are all fakes, so they need no domain, never read Active Directory and never write to the event log; they refuse to run in an elevated session. The functions the script takes from the OZO and OZOStrings modules are read from their development copies, which must be cloned beside this repository (or in the folder named by the `OZO_DEV_MODULE_ROOT` environment variable); the tests never use copies installed from the PowerShell Gallery. One test file checks the real ImportExcel module when it is installed, and is skipped when it isn't. From the repository root, in a session that isn't elevated, run them in both Windows PowerShell 5.1 and PowerShell 7:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
```

To check the code with [PSScriptAnalyzer](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/overview), run:

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

## Changelog
See [the OZO AD Windows Enumerate Directory Users change log](CHANGELOG.md). To report a security problem, see [the security policy](SECURITY.md).

## License
Copyright (C) 2025-2026 Andy Lievertz.

This script is free software, released under the [GNU General Public License, version 2 only (GPL-2.0-only)](LICENSE). It comes with no warranty, to the extent permitted by law; see sections 11 and 12 of the licence.

## Trademarks
Microsoft, Active Directory, Excel, PowerShell and Windows are trademarks of the Microsoft group of companies. Claude and Claude Code are trademarks of Anthropic. This project isn't affiliated with, sponsored by or endorsed by any of these organisations; their names are used only to identify the software that the script works with or was built with.

## Acknowledgements
Special thanks to my employer, [Sonic Healthcare USA](https://sonichealthcareusa.com), who supports the growth of my PowerShell skillset and enables me to contribute portions of my work product to the PowerShell community.

This project was developed with Claude (Anthropic) through Claude Code, working as a consultant alongside the agents Pshelly (PowerShell code and tests), PaulBlart (security review), Commela (comments and documentation), Contesta (test audits and independent test runs), Linny (Active Directory lab testing) and Lawra (licensing review). The consultant and the agents are all Claude, run through Claude Code with different instructions. The maintainer, Andy Lievertz, directed and reviewed all of this work and remains responsible for it.
