#Requires -Modules ActiveDirectory,ImportExcel,@{ModuleName="OZO";ModuleVersion="1.6.0"},OZOFiles,OZOLogger -Version 5.1

<#PSScriptInfo
    .VERSION 1.1.0
    .GUID 7465a5f8-752f-4b68-a91c-b681bc639e81
    .AUTHOR Andy Lievertz <alievertz@onezeroone.dev>
    .COMPANYNAME One Zero One
    .COPYRIGHT Copyright (C) 2025-2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).
    .TAGS
    .LICENSEURI https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/blob/main/LICENSE
    .PROJECTURI https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users
    .ICONURI
    .EXTERNALMODULEDEPENDENCIES ActiveDirectory,ImportExcel
    .REQUIREDSCRIPTS
    .EXTERNALSCRIPTDEPENDENCIES
    .RELEASENOTES https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/blob/main/CHANGELOG.md
#>

<#
    .SYNOPSIS
    Reports which Active Directory users and groups have access to each item directly under a path.
    .DESCRIPTION
    The ozo-ad-windows-enumerate-directory-users script summarises each item directly under Path (typically the top-level folders of a file share) with Get-OZODirectorySummary, resolves the domain security identifiers (SIDs) in its access rules to Active Directory users and groups, expands each group's members recursively, and writes an Excel workbook to OutDir.

    The workbook has the worksheets Item Detail (one row for each item, with its last write time, total size, whether it has long or problem paths, and any messages), Users and Groups, and, only when there is something to list, Invalid Objects (SIDs that can't be resolved in the domain, SIDs whose lookup failed, and objects of classes other than user and group), Long Paths and Problem Paths. Only domain SIDs (S-1-5-21-...) are resolved; built-in and well-known identities such as Everyone and BUILTIN\Users are left out.

    The script exits with code 1 if OutDir isn't an existing, writable folder, Path doesn't exist or can't be listed, the workbook can't be written, or an unexpected error stops it. A SID that can't be resolved, or a group whose members can't be read, is reported in the workbook and isn't a failure. When Path holds no items, the script logs a warning, writes no workbook and exits with code 0.
    .PARAMETER OutDir
    Specifies the folder for the Excel report. The default is the current location.
    .PARAMETER Path
    Specifies the path to inspect. Each item directly under it becomes a row in the report. The default is the current location.
    .PARAMETER WhatIf
    Shows what would happen if the script runs. The checks still run, Active Directory is still read and messages are still logged, but no report is written.
    .PARAMETER Confirm
    Prompts you for confirmation before writing the Excel report.
    .EXAMPLE
    ozo-ad-windows-enumerate-directory-users -Path "\\server\share" -OutDir "C:\Reports"
    Reports on each top-level item of \\server\share and writes the workbook to C:\Reports.
    .EXAMPLE
    ozo-ad-windows-enumerate-directory-users
    Reports on each item in the current location and writes the workbook there, logging a warning that the report is inside Path.
    .EXAMPLE
    ozo-ad-windows-enumerate-directory-users -Path "D:\Shares\Finance" -WhatIf
    Runs the checks and reads Active Directory, and shows the path of the workbook that would be written, without writing it.
    .INPUTS
    None. You can't pipe objects to this script.
    .OUTPUTS
    None. The script writes no objects to the pipeline; it writes one Excel workbook named <date and time>-ozo-ad-windows-directory-users.xlsx to OutDir.
    .LINK
    https://github.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users/blob/main/README.md
    .NOTES
    Requires Windows PowerShell 5.1 or later and the ActiveDirectory module (part of the Remote Server Administration Tools), ImportExcel, OZO (1.6.0 or later), OZOFiles and OZOLogger modules. Run it as a user who can read Path and everything under it, and read the domain.

    The workbook lists the names, account names and email addresses of everyone with access, so treat it as personal data. Write it outside Path, to a folder that only the people who need it can open, and delete it once the review is done; the script logs a warning when OutDir is Path or a folder under it.

    Messages are written through OZOLogger to the Windows Event Log. Writing to the event log doesn't support -WhatIf, so messages are logged even with -WhatIf.

    Exit codes: 0 for success, 1 for failure. The script never needs a restart, so it never exits with 3010.

    Copyright (C) 2025-2026 Andy Lievertz. SPDX-License-Identifier: GPL-2.0-only. This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
#>

# PARAMETERS
[CmdletBinding(SupportsShouldProcess = $true)] Param (
    [Parameter(Mandatory=$false,HelpMessage="Specifies the folder for the Excel report. The default is the current location.")][String]$OutDir = (Get-Location),
    [Parameter(Mandatory=$false,HelpMessage="Specifies the path to inspect. Each item directly under it becomes a row in the report. The default is the current location.")][String]$Path = (Get-Location)
)

# Use strict mode
Set-StrictMode -Version Latest

# CLASSES
# OZOMain class
Class OZOMain {
    # PROPERTIES: Booleans, Strings
    [Boolean] $Success   = $true
    [Boolean] $Validates = $true
    [String]  $excelPath = $null
    [String]  $outDir    = $null
    [String]  $Path      = $null
    # PROPERTIES: Booleans; useLiteralPath is True when Path names an existing item literally, and False when it only matches as a wildcard pattern
    [Boolean] $useLiteralPath = $true
    # PROPERTIES: PSCustomObjects
    [PSCustomObject] $ozoLogger = $null
    # PROPERTIES: PSCmdlets
    [System.Management.Automation.PSCmdlet] $scriptCmdlet = $null
    # PROPERTIES: Lists
    [System.Collections.Generic.List[PSCustomObject]] $childItems = @()
    # METHODS: Constructor method
    OZOMain($OutDir,$Path,$ScriptCmdlet) {
        # Set properties
        $this.outDir       = $OutDir
        $this.Path         = $Path
        $this.scriptCmdlet = $ScriptCmdlet
        # Create a logger
        $this.ozoLogger = (New-OZOLogger)
        # Log a process start message
        $this.ozoLogger.Write("Starting process.","Information")
        # Determine if the configuration is valid
        If (($this.ValidateEnvironment()) -eq $true) {
            # Configuration is valid; warn if the report would be written inside Path
            $this.WarnIfOutDirInsidePath()
            # Determine if the child items can be listed
            If ($this.GetChildItems() -eq $true) {
                # Child items were listed; report
                $this.Report()
            }
        } Else {
            # Configuration is not valid; set Validates and Success
            $this.Validates = $false
            $this.Success   = $false
        }
        # Log a process end message
        $this.ozoLogger.Write(("Process complete."),"Information")
    }
    # METHODS: Environment validation method; checks every setting and logs each problem
    Hidden [Boolean] ValidateEnvironment() {
        # Control variable
        [Boolean] $Return = $true
        # Determine if the outDir is an existing folder in the file system
        If ((Test-Path -LiteralPath $this.outDir -PathType Container) -eq $true -And (Get-Item -LiteralPath $this.outDir).PSProvider.Name -eq "FileSystem") {
            # Output directory exists; use its full path, and determine if it is writable (the probe runs even with -WhatIf, so that -WhatIf reports a real problem)
            $this.outDir = (Get-Item -LiteralPath $this.outDir).FullName
            If ((Test-OZOPath -Path $this.outDir -Writable -WhatIf:$false) -eq $true) {
                # Output directory is writable; set the Excel path
                $this.excelPath = (Join-Path -Path $this.outDir -ChildPath ((Get-OZO8601Date -Time) + "-ozo-ad-windows-directory-users.xlsx"))
            } Else {
                # Output directory is not writable; report
                $this.ozoLogger.Write(("Output directory " + $this.outDir + " is not writable."),"Error")
                $Return = $false
            }
        } Else {
            # Output directory does not exist or is not in the file system; report
            $this.ozoLogger.Write(("Output directory is invalid or inaccessible."),"Error")
            $Return = $false
        }
        # Determine if the Path names an existing item literally
        If ((Test-Path -LiteralPath $this.Path) -eq $true) {
            # Path names an existing item; list it literally, so that names with brackets work
            $this.useLiteralPath = $true
        # ElseIf determine if Path matches as a wildcard pattern
        } ElseIf ((Test-Path -Path $this.Path) -eq $true) {
            # Path matches as a wildcard pattern, which version 1.0.0 accepted; keep listing it that way
            $this.useLiteralPath = $false
        } Else {
            # Path does not exist; report
            $this.ozoLogger.Write(("Path " + $this.Path + " does not exist or is inaccessible."),"Error")
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: WarnIfOutDirInsidePath method; logs a warning when OutDir is Path or a folder under it, where the users of Path may be able to read the report
    Hidden [Void] WarnIfOutDirInsidePath() {
        # Determine if Path names an existing item literally (a wildcard pattern isn't checked)
        If ($this.useLiteralPath -eq $true) {
            # Path names an existing item; try to compare the full paths
            Try {
                [String] $fullPath   = (Convert-Path -LiteralPath $this.Path -ErrorAction Stop).TrimEnd("\")
                [String] $fullOutDir = $this.outDir.TrimEnd("\")
                # Success; determine if OutDir is Path or is under it
                If ($fullOutDir -eq $fullPath -Or $fullOutDir.StartsWith(($fullPath + "\"),[System.StringComparison]::OrdinalIgnoreCase) -eq $true) {
                    # OutDir is inside Path; warn
                    $this.ozoLogger.Write(("Output directory " + $this.outDir + " is inside Path " + $fullPath + ", so the users of Path may be able to read the report, and the next run will list it. Consider writing the report outside the path being inspected."),"Warning")
                }
            } Catch {
                # Failure; the check is only advisory, so carry on without it
                $this.ozoLogger.Write(("Unable to check whether the output directory is inside Path. Error message is: " + $_),"Warning")
            }
        }
    }
    # METHODS: ExcelText method; wraps a string starting with =, +, - or @ in a StringBuilder, which Export-Excel writes as the literal text of its ToString() instead of a formula or number, so Excel never runs it (CWE-1236)
    Hidden static [Object] ExcelText([Object]$Value) {
        # Determine if the value is a string that starts with a formula character
        If ($Value -is [String] -And $Value -Match '^[=+\-@]') {
            # Value starts with a formula character; return it wrapped
            return [System.Text.StringBuilder]::new($Value)
        }
        # Return the value unchanged
        return $Value
    }
    # METHODS: GetChildItems method; returns False if the path can't be listed
    Hidden [Boolean] GetChildItems() {
        # Control variable
        [Boolean] $Return = $true
        # Try to list the child items
        Try {
            # Determine if Path is to be listed literally
            If ($this.useLiteralPath -eq $true) {
                # Path names an existing item; list it literally
                $Items = @(Get-ChildItem -LiteralPath $this.Path -ErrorAction Stop)
            } Else {
                # Path is a wildcard pattern; list it as a pattern
                $Items = @(Get-ChildItem -Path $this.Path -ErrorAction Stop)
            }
            # Success; iterate over the child items
            ForEach ($childItem in $Items) {
                # Add an OZOChildItem object to the childItems list
                $this.childItems.Add(([OZOChildItem]::new($childItem)))
            }
        } Catch {
            # Failure; report
            $this.ozoLogger.Write(("Unable to list the items in " + $this.Path + ". Error message is: " + $_),"Error")
            $this.Success = $false
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: GetADObjects method; returns the AD objects of every child item, without member enumeration, which strict mode refuses when every list is empty
    Hidden [System.Collections.Generic.List[PSCustomObject]] GetADObjects() {
        # Control variable
        [System.Collections.Generic.List[PSCustomObject]] $Return = @()
        # Iterate over the child items and their AD objects; collect each AD object
        ForEach ($ozoChildItem in $this.childItems) {
            ForEach ($adObject in $ozoChildItem.adObjects) { $Return.Add($adObject) }
        }
        # Return
        return $Return
    }
    # METHODS: GetSummaryPaths method; returns the long paths or the problem paths of every child item
    Hidden [System.Collections.Generic.List[PSCustomObject]] GetSummaryPaths([String]$Name) {
        # Control variable
        [System.Collections.Generic.List[PSCustomObject]] $Return = @()
        # Iterate over the child items that have a directory summary; collect their entries
        ForEach ($ozoChildItem in ($this.childItems | Where-Object {$null -ne $_.ozoDirectorySummary})) {
            ForEach ($pathItem in @($ozoChildItem.ozoDirectorySummary.$Name)) {
                # Determine if the entry is not null; add it
                If ($null -ne $pathItem) { $Return.Add($pathItem) }
            }
        }
        # Return
        return $Return
    }
    # METHODS: Report method
    Hidden [Void] Report() {
        # Determine if any child items were listed
        If ($this.childItems.Count -gt 0) {
            # Child items were listed; determine if the report may be written (with -WhatIf, it isn't; with -Confirm, the operator is asked)
            If ($this.scriptCmdlet.ShouldProcess($this.excelPath,"Export Excel report") -eq $true) {
                # Report may be written; try to write it
                Try {
                    # Get the AD objects, long paths and problem paths of every child item
                    $adObjects    = $this.GetADObjects()
                    $longPaths    = $this.GetSummaryPaths("longPaths")
                    $problemPaths = $this.GetSummaryPaths("problemPaths")
                    # Set the Export-Excel parameters; determine if this version of ImportExcel can be told not to turn URL-like text into hyperlinks (ImportExcel 7.8.5 and later)
                    $exportParameters = @{Path = $this.excelPath}
                    If ((Get-Command -Name "Export-Excel").Parameters.ContainsKey("NoHyperLinkConversion") -eq $true) {
                        # Parameter is supported; write URL-like text as plain text in every column
                        $exportParameters["NoHyperLinkConversion"] = "*"
                    }
                    # Produce the Item Detail sheet
                    $this.childItems | ForEach-Object {
                        # Get the directory summary, which is null if it couldn't be read
                        $ozoDirectorySummary = $_.ozoDirectorySummary
                        # Determine if the summary is null
                        If ($null -eq $ozoDirectorySummary) {
                            # Summary is null; leave its columns empty
                            [PSCustomObject][Ordered]@{"Name" = [OZOMain]::ExcelText($_.childItem.Name); "Path" = $null; "Last Modified" = $null; "Total size (GB)" = $null; "Long paths" = $false; "Problem paths" = $false; "Messages" = ($_.Messages -Join "; ")}
                        } Else {
                            # Summary is not null; fill its columns
                            [PSCustomObject][Ordered]@{"Name" = [OZOMain]::ExcelText($_.childItem.Name); "Path" = $ozoDirectorySummary.Path; "Last Modified" = $ozoDirectorySummary.newestChildWriteTime; "Total size (GB)" = ($ozoDirectorySummary.totalSizeBytes / 1073741824); "Long paths" = (@($ozoDirectorySummary.longPaths).Count -gt 0); "Problem paths" = (@($ozoDirectorySummary.problemPaths).Count -gt 0); "Messages" = ($_.Messages -Join "; ")}
                        }
                    } | Export-Excel -WorksheetName "Item Detail" @exportParameters -ErrorAction Stop
                    # Produce the sheet detailing all unique users found for all child items (Select-Object -Unique compares the plain values, so the AD-sourced text is made literal afterwards)
                    $adObjects | Where-Object {$null -ne $_.adUser} | Select-Object -Unique -Property @{Name="Last Name";Expression={$_.adUser.Surname}},
                    @{Name="First Name";Expression={$_.adUser.GivenName}},
                    @{Name="Account";Expression={$_.adUser.SamAccountName}},
                    @{Name="Email Address";Expression={$_.adUser.EmailAddress}} | Sort-Object -Property "Last Name","First Name","Account" | Select-Object -Property @{Name="Last Name";Expression={[OZOMain]::ExcelText($_."Last Name")}},@{Name="First Name";Expression={[OZOMain]::ExcelText($_."First Name")}},@{Name="Account";Expression={[OZOMain]::ExcelText($_.Account)}},@{Name="Email Address";Expression={[OZOMain]::ExcelText($_."Email Address")}} | Export-Excel -WorksheetName "Users" @exportParameters -ErrorAction Stop
                    # Produce the sheet detailing all unique groups found for all items
                    $adObjects | Where-Object {$null -ne $_.adGroup} | Select-Object -Unique -Property @{Name="Group Name";Expression={$_.adGroup.Name}} | Select-Object -Property @{Name="Group Name";Expression={[OZOMain]::ExcelText($_."Group Name")}} | Export-Excel -WorksheetName "Groups" @exportParameters -ErrorAction Stop
                    # Determine if there are any invalid objects
                    If (@($adObjects | Where-Object {$_.Validates -eq $false}).Count -gt 0) {
                        # Invalid objects exist; produce the Invalid Objects sheet of unique SIDs (the Messasges column name is kept as version 1.0.0 wrote it)
                        $adObjects | Where-Object {$_.Validates -eq $false} | Select-Object -Unique -Property @{Name="SID";Expression={$_.objectSID}},@{Name="Messasges";Expression={$_.Messages -Join "; "}} | Export-Excel -WorksheetName "Invalid Objects" @exportParameters -ErrorAction Stop
                    }
                    # Determine if there are any long paths
                    If ($longPaths.Count -gt 0) {
                        # Long paths exist; produce the Long Paths sheet
                        $longPaths | Select-Object -Property @{Name="Path";Expression={$_.FullName}},@{Name="Path Length";Expression={$_.FullName.Length}} | Export-Excel -WorksheetName "Long Paths" @exportParameters -ErrorAction Stop
                    }
                    # Determine if there are any problem paths
                    If ($problemPaths.Count -gt 0) {
                        # Problem paths exist; produce the Problem Paths sheet
                        $problemPaths | Select-Object -Property @{Name="Path";Expression={$_.FullName}},@{Name="Error Message";Expression={$_.ErrorMessage}} | Export-Excel -WorksheetName "Problem Paths" @exportParameters -ErrorAction Stop
                    }
                    # Success; log the path of the report
                    $this.ozoLogger.Write(("Wrote the report to " + $this.excelPath + "."),"Information")
                } Catch {
                    # Failure; report
                    $this.ozoLogger.Write(("Unable to write the report to " + $this.excelPath + ". Error message is: " + $_),"Error")
                    $this.Success = $false
                }
            }
        } Else {
            # No child items were listed; warn
            $this.ozoLogger.Write("No child items were processed.","Warning")
        }
    }
}

# OZOChildItem class
Class OZOChildItem {
    # PROPERTIES: FileSystemInfo
    [System.IO.FileSystemInfo] $childItem = $null
    # PROPERTIES: PSCustomObjects
    [PSCustomObject] $ozoDirectorySummary = $null
    # PROPERTIES: PSCustomObject Lists
    [System.Collections.Generic.List[PSCustomObject]] $adObjects = @()
    # PROPERTIES: String Lists
    [System.Collections.Generic.List[String]]         $Messages  = @()
    # METHODS: Constructor method
    OZOChildItem($ChildItem) {
        # Set properties
        $this.childItem = $ChildItem
        # Try to get the directory summary; folders under the item that can't be listed are written to the error stream by Get-OZODirectorySummary, and don't stop it
        Try {
            $this.ozoDirectorySummary = (Get-OZODirectorySummary -Path $this.childItem.FullName)
            # Success; determine if the summary reports that the item can't be read
            If ($null -ne $this.ozoDirectorySummary -And $this.ozoDirectorySummary.Validates -eq $false) {
                # Item can't be read; report
                $this.Messages.Add("Unable to read this item, so its summary is empty.")
            }
        } Catch {
            # Failure; report
            $this.Messages.Add(("Unable to get the directory summary. Error message is: " + $_))
        }
        # Determine if there is a directory summary
        If ($null -ne $this.ozoDirectorySummary) {
            # Summary exists; iterate over its SIDs
            ForEach ($objectSID in @($this.ozoDirectorySummary.objectSIDs)) {
                # Determine if the SID is a domain SID
                If ($objectSID -Like "S-1-5-21*") {
                    # SID is a domain SID; add an OZOADObject to the adObjects list
                    $this.adObjects.Add(([OZOADObject]::new($objectSID)))
                }
            }
        }
        # Iterate over the valid adObjects that contain an AD group; add each group's users
        ForEach ($adObject in @($this.adObjects | Where-Object {$_.Validates -eq $true -And $null -ne $_.adGroup})) {
            # Set the members to null, which they stay if they can't be read
            $groupMembers = $null
            # Try to get the members of the group, recursively
            Try {
                $groupMembers = @(Get-ADGroupMember -Identity $adObject.objectSID -Recursive -ErrorAction Stop)
                # Success
            } Catch {
                # Failure; report, and carry on with the next group
                $this.Messages.Add(("Unable to get the [recursive] members of the " + $adObject.adGroup.Name + " group. Error message is: " + $_))
            }
            # Determine if the members were read
            If ($null -ne $groupMembers) {
                # Members were read; iterate over them
                ForEach ($groupMember in $groupMembers) {
                    # Get the member's most specific object class; empty if it isn't known, in which case the member is treated as a user, as in version 1.0.0
                    [String] $memberClass = $groupMember.objectClass
                    # Determine if the member is of a class other than user and inetOrgPerson (the classes Get-ADUser reads)
                    If ($memberClass -ne "" -And @("user","inetOrgPerson") -NotContains $memberClass) {
                        # Member isn't a user, such as a computer; report it plainly rather than as a failed user lookup
                        $this.Messages.Add(("The " + $adObject.adGroup.Name + " [recursive] group has a member of class " + $memberClass + ", which isn't listed on the Users sheet: " + $groupMember))
                        continue
                    }
                    # Member is a user; try to get its SID
                    Try {
                        [String] $userSID = (Get-ADUser -Identity $groupMember -ErrorAction Stop).SID
                        # Success; determine if adObjects does not already contain this SID
                        If (@($this.adObjects | ForEach-Object {$_.objectSID}) -NotContains $userSID) {
                            # adObjects does not already contain an object with this SID; add it
                            $this.adObjects.Add(([OZOADObject]::new($userSID)))
                        }
                    } Catch {
                        # Failure; report
                        $this.Messages.Add(("While processing the " + $adObject.adGroup.Name + " [recursive] group members, unable to get SID for user with DN " + $groupMember + ". Error message is: " + $_))
                    }
                }
            }
        }
    }
}

# OZOADObject class
Class OZOADObject {
    # PROPERTIES: Booleans, Strings
    [Boolean] $Validates = $true
    [String]  $objectSID = $null
    # PROPERTIES: PSCustomObjects
    [PSCustomObject] $adGroup  = $null
    [PSCustomObject] $adObject = $null
    [PSCustomObject] $adUser   = $null
    # PROPERTIES: String Lists
    [System.Collections.Generic.List[String]] $Messages = @()
    # METHODS: Constructor method
    OZOADObject($ObjectSID) {
        # Set properties
        $this.objectSID = $ObjectSID
        # Try to get the AD object
        Try {
            # Parse the SID, so that only a well-formed SID reaches the LDAP filter
            [String] $sidValue = ([System.Security.Principal.SecurityIdentifier]::new($this.objectSID)).Value
            $this.adObject = (Get-ADObject -LDAPFilter ("(objectSid=" + $sidValue + ")") -ErrorAction Stop)
            # Success; determine if no object has this SID
            If ($null -eq $this.adObject) {
                # No object has this SID; report and set Validates
                $this.Messages.Add("No object with this SID was found in the domain. It may belong to another domain or to a deleted object.")
                $this.Validates = $false
            } Else {
                # Object exists; switch on objectClass to get the user or group
                Switch ($this.adObject.objectClass) {
                    "user" {
                        # Object is a user; get the AD user
                        $this.Validates = $this.GetADUser()
                    }
                    "group" {
                        # Object is a group; get the AD group
                        $this.Validates = $this.GetADGroup()
                    }
                    default {
                        # Object is another class; report and set Validates
                        $this.Messages.Add(("ObjectClass " + $this.adObject.objectClass + " is not handled"))
                        $this.Validates = $false
                    }
                }
            }
        } Catch {
            # Failure; report and set Validates
            $this.Messages.Add(("Unable to get AD object. Error message is: " + $_))
            $this.Validates = $false
        }
    }
    # METHODS: GetADUser method
    Hidden [Boolean] GetADUser() {
        # Control variable
        [Boolean] $Return = $true
        # Determine if the object is valid, not null and of class user
        If ($this.Validates -eq $true -And $null -ne $this.adObject -And $this.adObject.objectClass -eq "user") {
            # Object is a valid user; try to get the AD user
            Try {
                $this.adUser = (Get-ADUser -Identity $this.objectSID -Properties SamAccountName,GivenName,Surname,EmailAddress -ErrorAction Stop)
                # Success; a disabled user is listed on the Users sheet like any other, not on Invalid Objects
            } Catch {
                # Failure; report and set return
                $this.Messages.Add(("Unable to get AD user object. Error message is: " + $_))
                $Return = $false
            }
            # Set the group to null
            $this.adGroup = $null
        }
        # Return
        return $Return
    }
    # METHODS: GetADGroup method
    Hidden [Boolean] GetADGroup() {
        # Control variable
        [Boolean] $Return = $true
        # Determine if the object is valid, not null and of class group
        If ($this.Validates -eq $true -And $null -ne $this.adObject -And $this.adObject.objectClass -eq "group") {
            # Object is a valid group; try to get the AD group
            Try {
                $this.adGroup = (Get-ADGroup -Identity $this.objectSID -ErrorAction Stop)
                # Success
            } Catch {
                # Failure; report and set return
                $this.Messages.Add(("Unable to get AD group object. Error message is: " + $_))
                $Return = $false
            }
            # Set the user to null
            $this.adUser = $null
        }
        # Return
        return $Return
    }
}

# MAIN
# Variables; Problem is an unexpected error, if any
[OZOMain] $ozoMain = $null
$Problem = $null
# Try to create an OZOMain object; the constructor runs the whole process
Try {
    $ozoMain = [OZOMain]::new($OutDir,$Path,$PSCmdlet)
    # Success
} Catch {
    # Failure; keep the error, because an exception that escapes a class constructor would otherwise let the script run on and exit with 0
    $Problem = $_
}
# Determine if the process failed
If ($null -eq $ozoMain -Or $ozoMain.Success -eq $false) {
    # Process failed; get the first script named on the command line, which is the script that this PowerShell process was started to run, if any
    [String] $startedScript = ([Environment]::GetCommandLineArgs() | Where-Object { $_ -Like "*.ps1" } | Select-Object -First 1)
    # Determine if it is this script and the process was not started with -NoExit
    If ($startedScript -Match ('(^|[\\/])' + [Regex]::Escape((Split-Path -Path $PSCommandPath -Leaf)) + '$') -And @([Environment]::GetCommandLineArgs() | Where-Object { $_ -Match '^[-/]+noe' }).Count -eq 0) {
        # Process was started to run this script; set its exit code, because loading ImportExcel through #Requires makes PowerShell ignore the code given to exit
        $Host.SetShouldExit(1)
    }
    # Determine if an unexpected error stopped the process
    If ($null -ne $Problem) {
        # Unexpected error stopped the process; report it as this script's own error, which a calling script can catch, after setting the exit code for one that doesn't
        $global:LASTEXITCODE = 1
        $PSCmdlet.ThrowTerminatingError($Problem)
    }
    # Exit with a non-zero code so callers such as scheduled tasks can detect the failure
    exit 1
}
