# Security policy

## Supported versions
Only the latest release of OZO AD Windows Enumerate Directory Users on the PowerShell Gallery gets security fixes. A fix comes as a new release there; to get it, run `Update-Script -Name ozo-ad-windows-enumerate-directory-users`.

## Reporting a vulnerability
Please report security problems privately, not in a public issue:

- **Preferred:** use GitHub's private vulnerability reporting: on this repository's **Security** tab, select **Report a vulnerability**.
- **Or by email:** alievertz@onezeroone.dev.

Say which release you used, what you found and how to reproduce it. Remove user names, computer names, share paths and anything else that identifies people or computers from the logs, workbooks and screenshots you send. This is a one-person project maintained in spare time: reports are read and answered as soon as possible, but there's no guaranteed response time, and fixes come with no warranty (see the [LICENSE](LICENSE)).

## Risks accepted by design
Reports about these alone aren't treated as vulnerabilities.

- **The workbook contains personal data.** It lists the names, account names and email addresses of everyone with access to the items under `Path`, and the paths themselves. Whoever can read the workbook can read that. Write it outside the share being inspected, to a folder that only the people who need it can open, and delete it once the review is done. The script logs a warning when `OutDir` is `Path` or a folder under it.
- **The script reads with the rights of whoever runs it.** It doesn't need to run elevated. It changes nothing in Active Directory or on the file system, apart from writing the workbook and a temporary file that checks `OutDir` is writable, but it can only report what that account can read: items and folders that the account can't read are listed as problem paths or have empty summaries.
- **Messages go to the Windows Event Log**, through OZOLogger, and include paths and error text. Any local user can usually read that log.

A way around one of these is still worth reporting: for example, a way to make the script change something in Active Directory or on the file system other than writing its workbook, or to make it run code taken from a file name, a path or an Active Directory value.
