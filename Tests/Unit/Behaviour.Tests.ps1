# Behaviour tests: each test runs the whole script in a child process against fake modules (see Tests\Support\OZOFakes.psm1).
# Tests marked [1.0.0 bug] fail on version 1.0.0 of the script; run Tests\Invoke-UnitTests.ps1 -ScriptPath <copy of 1.0.0> to see them fail.

BeforeAll {
    # Load the helpers and write the fake modules
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    New-OZOTestModules
    $script:Directory = New-OZOTestDirectory
    $script:Members = @{ "S-1-5-21-1-2-3-2001" = @("S-1-5-21-1-2-3-1102", "S-1-5-21-1-2-3-1104") }
}

Describe "Item Detail and the Users and Groups sheets" {
    BeforeAll {
        $script:Run = Invoke-OZOScriptUnderTest -Items @("Finance", "Archive") -State @{
            Directory = $script:Directory
            Members   = $script:Members
            Summaries = @{
                Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101", "S-1-5-21-1-2-3-2001", "S-1-1-0", "S-1-5-32-544"); TotalSizeBytes = 2147483648 }
                Archive = @{ SIDs = @("S-1-5-21-1-2-3-1101") }
            }
        }
    }
    It "exits with 0 and writes the workbook to OutDir under the documented name" {
        $script:Run.ExitCode | Should -Be 0
        $script:Run.Sheets.Count | Should -BeGreaterThan 0
        ForEach ($Sheet in $script:Run.Sheets) { $Sheet.Path | Should -Be (Join-Path -Path $script:Run.Out -ChildPath "20261213120000-ozo-ad-windows-directory-users.xlsx") }
        Test-Path -LiteralPath (Join-Path -Path $script:Run.Out -ChildPath "20261213120000-ozo-ad-windows-directory-users.xlsx") | Should -BeTrue
    }
    It "writes one Item Detail row for each item, with the same columns as version 1.0.0" {
        $Rows = @(Get-OZOTestSheet -Run $script:Run -Name "Item Detail")
        $Rows.Count | Should -Be 2
        @($Rows[0].PSObject.Properties.Name) | Should -Be @("Name", "Path", "Last Modified", "Total size (GB)", "Long paths", "Problem paths", "Messages")
        @($Rows | ForEach-Object { $_.Name } | Sort-Object) | Should -Be @("Archive", "Finance")
        @($Rows | Where-Object { $_.Name -eq "Finance" })[0].Path | Should -Be (Join-Path -Path $script:Run.Share -ChildPath "Finance")
    }
    It "[1.0.0 bug] reports the total size in GB from the summary's totalSizeBytes" {
        # Version 1.0.0 read a totalSize property that OZOFiles never had, so the column was always 0
        $Row = @(Get-OZOTestSheet -Run $script:Run -Name "Item Detail" | Where-Object { $_.Name -eq "Finance" })[0]
        $Row.'Total size (GB)' | Should -Be 2
    }
    It "[1.0.0 bug] adds the recursive members of a group to the Users sheet" {
        # Version 1.0.0 called Get-ADUser -Ideneity, so no group member ever reached the Users sheet
        @(Get-OZOTestSheet -Run $script:Run -Name "Users" | ForEach-Object { $_.Account }) | Should -Contain "cbabbage"
    }
    It "lists each user once, sorted, with the version 1.0.0 columns, even when the user has access to several items" {
        $Rows = @(Get-OZOTestSheet -Run $script:Run -Name "Users")
        @($Rows[0].PSObject.Properties.Name) | Should -Be @("Last Name", "First Name", "Account", "Email Address")
        @($Rows | ForEach-Object { $_.Account }) | Should -Be @("cbabbage", "alovelace")
        @($Rows | Where-Object { $_.Account -eq "alovelace" })[0].'Email Address' | Should -Be "ada@contoso.com"
    }
    It "lists the group on the Groups sheet" {
        @(Get-OZOTestSheet -Run $script:Run -Name "Groups" | ForEach-Object { $_.'Group Name' }) | Should -Be @("Finance Readers")
    }
    It "expands the group recursively" {
        $Calls = @($script:Run.Lookups | Where-Object { $_.Name -eq "Get-ADGroupMember" })
        $Calls.Count | Should -Be 1
        $Calls[0].Data.Recursive | Should -Be "True"
    }
    It "notes a group member that isn't a user (a computer) on the item by its class, not as a failed user lookup (D7)" {
        $Row = @(Get-OZOTestSheet -Run $script:Run -Name "Item Detail" | Where-Object { $_.Name -eq "Finance" })[0]
        $Row.Messages | Should -Be "The Finance Readers [recursive] group has a member of class computer, which isn't listed on the Users sheet: CN=WS01,OU=Fake,DC=contoso,DC=com"
        $Row.Messages | Should -Not -BeLike "*unable to get SID*"
    }
    It "doesn't ask Get-ADUser for a group member that isn't a user (D7)" {
        @($script:Run.Lookups | Where-Object { $_.Name -eq "Get-ADUser" } | ForEach-Object { $_.Data.Identity }) | Should -Not -Contain "S-1-5-21-1-2-3-1104"
    }
    It "looks up only domain SIDs, not built-in or well-known ones" {
        $Filters = @($script:Run.Lookups | Where-Object { $_.Name -eq "Get-ADObject" } | ForEach-Object { $_.Data.LDAPFilter + $_.Data.Filter })
        $Filters.Count | Should -BeGreaterThan 0
        ($Filters -join " ") | Should -Not -Match 'S-1-1-0|S-1-5-32-544'
    }
    It "writes no Invalid Objects, Long Paths or Problem Paths sheet when there is nothing to list" {
        @($script:Run.Sheets | ForEach-Object { $_.Name } | Sort-Object) | Should -Be @("Groups", "Item Detail", "Users")
    }
    It "writes nothing to the pipeline" {
        $script:Run.StdOut.Trim() | Should -BeNullOrEmpty
    }
}

Describe "Invalid Objects sheet" {
    BeforeAll {
        $script:Run = Invoke-OZOScriptUnderTest -State @{
            Directory   = $script:Directory
            Members     = $script:Members
            LookupFails = @("S-1-5-21-9-9-9-3000")
            Summaries   = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1103", "S-1-5-21-9-9-9-1500", "S-1-5-21-9-9-9-3000", "S-1-5-21-1-2-3-1104") } }
        }
        $script:Invalid = @(Get-OZOTestSheet -Run $script:Run -Name "Invalid Objects")
        Function Get-InvalidMessage { Param ([String]$Sid) @($script:Invalid | Where-Object { $_.SID -eq $Sid } | ForEach-Object { $_.Messages }) -join "; " }
    }
    It "exits with 0, because invalid SIDs are report content, not failures" {
        $script:Run.ExitCode | Should -Be 0
    }
    It "[1.1.1] names the Invalid Objects columns SID and Messages (1.0.0 spelt it 'Messasges')" {
        @($script:Invalid[0].PSObject.Properties.Name) | Should -Be @("SID", "Messages")
    }
    It "lists a disabled user on the Users sheet only, not on Invalid Objects (D7)" {
        @($script:Invalid | Where-Object { $_.SID -eq "S-1-5-21-1-2-3-1103" }).Count | Should -Be 0
        @(Get-OZOTestSheet -Run $script:Run -Name "Users" | ForEach-Object { $_.Account }) | Should -Contain "ghopper"
    }
    It "[1.0.0 bug] lists a SID that no object in the domain has" {
        Get-InvalidMessage -Sid "S-1-5-21-9-9-9-1500" | Should -BeLike "No object with this SID was found in the domain*"
    }
    It "[1.0.0 bug] lists a SID whose lookup failed, with the error" {
        Get-InvalidMessage -Sid "S-1-5-21-9-9-9-3000" | Should -BeLike "Unable to get AD object. Error message is: Unable to contact the server*"
    }
    It "[1.0.0 bug] lists an object whose class isn't user or group" {
        Get-InvalidMessage -Sid "S-1-5-21-1-2-3-1104" | Should -Be "ObjectClass computer is not handled"
    }
    It "looks SIDs up with an LDAP filter on objectSid" {
        @($script:Run.Lookups | Where-Object { $_.Name -eq "Get-ADObject" } | ForEach-Object { $_.Data.LDAPFilter }) | Should -Contain "(objectSid=S-1-5-21-9-9-9-1500)"
    }
    It "lists a SID found under two items only once" {
        $Run = Invoke-OZOScriptUnderTest -Items @("Finance", "Archive") -State @{
            Directory = $script:Directory
            Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-9-9-9-1500") }; Archive = @{ SIDs = @("S-1-5-21-9-9-9-1500") } }
        }
        $Run.ExitCode | Should -Be 0
        $Rows = @(Get-OZOTestSheet -Run $Run -Name "Invalid Objects" | Where-Object { $_.SID -eq "S-1-5-21-9-9-9-1500" })
        $Rows.Count | Should -Be 1
    }
    It "lists a disabled user reached only through a group on the Users sheet only, and writes no Invalid Objects sheet (D7)" {
        $Run = Invoke-OZOScriptUnderTest -State @{
            Directory = $script:Directory
            Members   = @{ "S-1-5-21-1-2-3-2001" = @("S-1-5-21-1-2-3-1102", "S-1-5-21-1-2-3-1103") }
            Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-2001") } }
        }
        $Run.ExitCode | Should -Be 0
        @(Get-OZOTestSheet -Run $Run -Name "Users" | ForEach-Object { $_.Account }) | Should -Contain "ghopper"
        @($Run.Sheets | ForEach-Object { $_.Name }) | Should -Not -Contain "Invalid Objects"
    }
    It "notes a user group member whose Get-ADUser lookup fails on the item, and leaves it off Users" {
        $Run = Invoke-OZOScriptUnderTest -State @{
            Directory = $script:Directory
            Members   = @{ "S-1-5-21-1-2-3-2001" = @("S-1-5-21-1-2-3-1102") }
            UserFails = @("S-1-5-21-1-2-3-1102")
            Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-2001") } }
        }
        $Run.ExitCode | Should -Be 0
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail")[0].Messages | Should -BeLike "*Finance Readers [[]recursive] group members, unable to get SID for user with DN CN=Charles Babbage,OU=Fake,DC=contoso,DC=com. Error message is: A referral was returned*"
        @(Get-OZOTestSheet -Run $Run -Name "Users" | ForEach-Object { $_.Account }) | Should -Not -Contain "cbabbage"
    }
    It "looks up a group member of class inetOrgPerson as a user, which then lands on Invalid Objects as an unhandled class (D4 proposal, unchanged)" {
        $Directory = New-OZOTestDirectory
        $Directory["S-1-5-21-1-2-3-1106"] = @{ Class = "inetOrgPerson"; Name = "Mary Jackson"; Sam = "mjackson"; Given = "Mary"; Surname = "Jackson"; Enabled = $true }
        $Run = Invoke-OZOScriptUnderTest -State @{
            Directory = $Directory
            Members   = @{ "S-1-5-21-1-2-3-2001" = @("S-1-5-21-1-2-3-1106") }
            Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-2001") } }
        }
        $Run.ExitCode | Should -Be 0
        @($Run.Lookups | Where-Object { $_.Name -eq "Get-ADUser" } | ForEach-Object { $_.Data.Identity }) | Should -Contain "S-1-5-21-1-2-3-1106"
        $Rows = @(Get-OZOTestSheet -Run $Run -Name "Invalid Objects" | Where-Object { $_.SID -eq "S-1-5-21-1-2-3-1106" })
        $Rows.Count | Should -Be 1
        $Rows[0].Messages | Should -Be "ObjectClass inetOrgPerson is not handled"
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail")[0].Messages | Should -Not -BeLike "*member of class*"
    }
}

Describe "Users and groups that Get-ADObject finds but can't be read" {
    BeforeAll {
        $script:Run = Invoke-OZOScriptUnderTest -State @{
            Directory  = $script:Directory
            Members    = $script:Members
            UserFails  = @("S-1-5-21-1-2-3-1101")
            GroupFails = @("S-1-5-21-1-2-3-2001")
            Summaries  = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101", "S-1-5-21-1-2-3-2001") } }
        }
        $script:Invalid = @(Get-OZOTestSheet -Run $script:Run -Name "Invalid Objects")
    }
    It "exits with 0, because they are report content, not failures" {
        $script:Run.ExitCode | Should -Be 0
    }
    It "lists the user on Invalid Objects with the Get-ADUser error" {
        $Rows = @($script:Invalid | Where-Object { $_.SID -eq "S-1-5-21-1-2-3-1101" })
        $Rows.Count | Should -Be 1
        $Rows[0].Messages | Should -BeLike "Unable to get AD user object. Error message is: A referral was returned*"
    }
    It "lists the group on Invalid Objects with the Get-ADGroup error" {
        $Rows = @($script:Invalid | Where-Object { $_.SID -eq "S-1-5-21-1-2-3-2001" })
        $Rows.Count | Should -Be 1
        $Rows[0].Messages | Should -BeLike "Unable to get AD group object. Error message is: A referral was returned*"
    }
    It "doesn't expand the group or list its members" {
        @($script:Run.Lookups | Where-Object { $_.Name -eq "Get-ADGroupMember" }).Count | Should -Be 0
        @(Get-OZOTestSheet -Run $script:Run -Name "Users" | ForEach-Object { $_.Account }) | Should -Not -Contain "cbabbage"
        @(Get-OZOTestSheet -Run $script:Run -Name "Groups").Count | Should -Be 0
    }
}

Describe "A group found under two items" {
    It "lists the group once on Groups and each member once on Users" {
        $Run = Invoke-OZOScriptUnderTest -Items @("Finance", "Archive") -State @{
            Directory = $script:Directory
            Members   = $script:Members
            Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-2001") }; Archive = @{ SIDs = @("S-1-5-21-1-2-3-2001") } }
        }
        $Run.ExitCode | Should -Be 0
        @(Get-OZOTestSheet -Run $Run -Name "Groups" | ForEach-Object { $_.'Group Name' }) | Should -Be @("Finance Readers")
        @(Get-OZOTestSheet -Run $Run -Name "Users" | ForEach-Object { $_.Account }) | Should -Be @("cbabbage")
    }
}

Describe "Groups whose members can't be read" {
    It "[1.0.0 bug] records the error on the item and still reports every item" {
        # In version 1.0.0 the error escaped the constructor, so no workbook was written
        $Run = Invoke-OZOScriptUnderTest -Items @("Finance", "Archive") -State @{
            Directory   = $script:Directory
            Members     = $script:Members
            MemberFails = @("S-1-5-21-1-2-3-2002")
            Summaries   = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-2002") }; Archive = @{ SIDs = @("S-1-5-21-1-2-3-1101") } }
        }
        $Run.ExitCode | Should -Be 0
        $Rows = @(Get-OZOTestSheet -Run $Run -Name "Item Detail")
        $Rows.Count | Should -Be 2
        @($Rows | Where-Object { $_.Name -eq "Finance" })[0].Messages | Should -BeLike "Unable to get the ``[recursive``] members of the Huge Group group. Error message is: The size limit*"
        @(Get-OZOTestSheet -Run $Run -Name "Groups" | ForEach-Object { $_.'Group Name' }) | Should -Be @("Huge Group")
    }
}

Describe "Directory summaries" {
    It "writes the Long Paths and Problem Paths sheets when the summaries list such paths" {
        $Run = Invoke-OZOScriptUnderTest -State @{
            Directory = $script:Directory
            Summaries = @{ Finance = @{ LongPaths = @("C:\L\" + ("x" * 260)); ProblemPaths = @(@{ Path = "C:\P\bad"; Error = "Access is denied." }) } }
        }
        $Run.ExitCode | Should -Be 0
        $Long = @(Get-OZOTestSheet -Run $Run -Name "Long Paths")
        $Long.Count | Should -Be 1
        $Long[0].'Path Length' | Should -Be 265
        $Problem = @(Get-OZOTestSheet -Run $Run -Name "Problem Paths")
        $Problem[0].Path | Should -Be "C:\P\bad"
        $Problem[0].'Error Message' | Should -Be "Access is denied."
        $Row = @(Get-OZOTestSheet -Run $Run -Name "Item Detail")[0]
        $Row.'Long paths' | Should -BeTrue
        $Row.'Problem paths' | Should -BeTrue
    }
    It "[1.1.1] writes a problem path's error message that starts with <Label> as text, which ConvertTo-OZOExcelLiteral guards (CWE-1236)" -ForEach @(
        @{ Label = "="; Text = "=HYPERLINK(""http://example.com"",""Click"")" }
        @{ Label = "- and a number"; Text = "-5" }
    ) {
        $Run = Invoke-OZOScriptUnderTest -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ ProblemPaths = @(@{ Path = "C:\P\bad"; Error = $Text }) } } }
        $Run.ExitCode | Should -Be 0
        $Problem = @(Get-OZOTestSheet -Run $Run -Name "Problem Paths")
        $Problem.Count | Should -Be 1
        $Problem[0].'Error Message' | Should -BeOfType [String]
        $Problem[0].'Error Message' | Should -BeExactly $Text
    }
    It "notes on the item when the summary reports that it can't be read" {
        $Run = Invoke-OZOScriptUnderTest -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ Validates = $false } } }
        $Run.ExitCode | Should -Be 0
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail")[0].Messages | Should -Be "Unable to read this item, so its summary is empty."
    }
    It "[1.0.0 bug] carries on with the other items when a summary throws" {
        $Run = Invoke-OZOScriptUnderTest -Items @("Finance", "Archive") -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ Throws = $true }; Archive = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 0
        $Rows = @(Get-OZOTestSheet -Run $Run -Name "Item Detail")
        $Rows.Count | Should -Be 2
        @($Rows | Where-Object { $_.Name -eq "Finance" })[0].Messages | Should -BeLike "Unable to get the directory summary*The summary failed*"
        @(Get-OZOTestSheet -Run $Run -Name "Users" | ForEach-Object { $_.Account }) | Should -Be @("alovelace")
    }
    It "writes the workbook without strict-mode errors when no item has a domain SID" {
        $Run = Invoke-OZOScriptUnderTest -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ SIDs = @("S-1-1-0") } } }
        $Run.ExitCode | Should -Be 0
        $Run.StdErr | Should -BeNullOrEmpty
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail").Count | Should -Be 1
    }
}

Describe "Path" {
    It "[1.0.0 bug] reports on a path whose name contains brackets" {
        # Version 1.0.0 listed the path as a wildcard pattern, so "Share [1]" matched nothing
        $Run = Invoke-OZOScriptUnderTest -ShareName "Share [1]" -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 0
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail" | ForEach-Object { $_.Name }) | Should -Be @("Finance")
    }
    It "still accepts a wildcard pattern, as version 1.0.0 did" {
        $Run = Invoke-OZOScriptUnderTest -Items @("Finance", "Archive") -ArgumentList @("-Path", "{Share}\F*", "-OutDir", "{Out}") -State @{ Directory = $script:Directory }
        $Run.ExitCode | Should -Be 0
        $Run.Sheets.Count | Should -BeGreaterThan 0
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail" | ForEach-Object { $_.Name }) | Should -Be @("Finance")
    }
    It "[1.0.0 bug] exits with 1 and logs an error when the path doesn't exist" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @("-Path", "{Run}\Missing", "-OutDir", "{Out}") -State @{ Directory = $script:Directory }
        $Run.ExitCode | Should -Be 1
        @($Run.Log | Where-Object { $_.Level -eq "Error" } | ForEach-Object { $_.Message }) | Should -Contain ("Path " + (Join-Path -Path $Run.Run -ChildPath "Missing") + " does not exist or is inaccessible.")
        $Run.Sheets.Count | Should -Be 0
    }
    It "sets LASTEXITCODE to 1 for a calling script that runs it with the call operator, when the path doesn't exist" {
        # Only a script started with -File gets the SetShouldExit guard; a calling script relies on exit 1
        $Folder = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().ToString("N"))
        $Out = Join-Path -Path $Folder -ChildPath "Out"
        $null = New-Item -ItemType Directory -Path $Out -Force
        $State = Join-Path -Path $Folder -ChildPath "state.json"
        Set-Content -LiteralPath $State -Value (@{ Directory = $script:Directory } | ConvertTo-Json -Depth 6) -Encoding Ascii
        $Wrapper = Join-Path -Path $Folder -ChildPath "caller.ps1"
        Set-Content -LiteralPath $Wrapper -Encoding Ascii -Value @(
            "`$global:LASTEXITCODE = 42",
            ("& '" + ($script:OZOScriptPath -replace "'", "''") + "' -Path '" + ((Join-Path -Path $Folder -ChildPath "Missing") -replace "'", "''") + "' -OutDir '" + ($Out -replace "'", "''") + "'"),
            "Write-Output (""LASTEXITCODE="" + `$LASTEXITCODE)",
            "exit `$LASTEXITCODE"
        )
        $Result = Start-OZOTestProcess -Path $Wrapper -LogPath (Join-Path -Path $Folder -ChildPath "calls.log") -StatePath $State -WorkingDirectory $Folder
        $Result.StdOut | Should -BeLike "*LASTEXITCODE=1*"
        $Result.ExitCode | Should -Be 1
    }
    It "leaves the exit code to a calling script with another name, run with -File, that runs it with the call operator when the path doesn't exist" {
        # The SetShouldExit guard is only for the process's own -File target; the calling script ends without exit, so its process exits with 0 unless the script under test set the code
        $Folder = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().ToString("N"))
        $Out = Join-Path -Path $Folder -ChildPath "Out"
        $null = New-Item -ItemType Directory -Path $Out -Force
        $Copy = Join-Path -Path $Folder -ChildPath $script:OZOScriptName
        Copy-Item -LiteralPath $script:OZOScriptPath -Destination $Copy
        $State = Join-Path -Path $Folder -ChildPath "state.json"
        Set-Content -LiteralPath $State -Value (@{ Directory = $script:Directory } | ConvertTo-Json -Depth 6) -Encoding Ascii
        $LogPath = Join-Path -Path $Folder -ChildPath "calls.log"
        $Wrapper = Join-Path -Path $Folder -ChildPath "caller.ps1"
        Set-Content -LiteralPath $Wrapper -Encoding Ascii -Value @(
            ("& '" + ($Copy -replace "'", "''") + "' -Path '" + ((Join-Path -Path $Folder -ChildPath "Missing") -replace "'", "''") + "' -OutDir '" + ($Out -replace "'", "''") + "'"),
            "Write-Output (""LASTEXITCODE="" + `$LASTEXITCODE)"
        )
        $Result = Start-OZOTestProcess -Path $Wrapper -LogPath $LogPath -StatePath $State -WorkingDirectory $Folder
        $Result.StdOut | Should -BeLike "*LASTEXITCODE=1*"
        $Result.ExitCode | Should -Be 0
        # Canary: the fake logger recorded the error, so the script ran against the fakes
        @(Get-Content -LiteralPath $LogPath | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.Kind -eq "Log" -and $_.Name -eq "Error" }).Count | Should -BeGreaterThan 0
    }
    It "logs a warning, writes no workbook and exits with 0 when the path holds no items" {
        $Run = Invoke-OZOScriptUnderTest -Items @() -State @{ Directory = $script:Directory }
        $Run.ExitCode | Should -Be 0
        @($Run.Log | Where-Object { $_.Level -eq "Warning" } | ForEach-Object { $_.Message }) | Should -Be @("No child items were processed.")
        $Run.Sheets.Count | Should -Be 0
    }
    It "uses the current location for Path and OutDir by default" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @() -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 0
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail" | ForEach-Object { $_.Name }) | Should -Be @("Finance")
        $Run.Sheets[0].Path | Should -Be (Join-Path -Path $Run.Share -ChildPath "20261213120000-ozo-ad-windows-directory-users.xlsx")
    }
}

Describe "OutDir" {
    It "[1.0.0 bug] exits with 1 and writes nothing when OutDir doesn't exist" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @("-Path", "{Share}", "-OutDir", "{Run}\Missing") -State @{ Directory = $script:Directory }
        $Run.ExitCode | Should -Be 1
        @($Run.Log | Where-Object { $_.Level -eq "Error" } | ForEach-Object { $_.Message }) | Should -Contain "Output directory is invalid or inaccessible."
        $Run.Sheets.Count | Should -Be 0
        @($Run.Lookups | Where-Object { $_.Name -like "Get-AD*" }).Count | Should -Be 0
    }
    It "[1.0.0 bug] exits with 1 when OutDir is a file, logging why, before reading Active Directory" {
        # Version 1.0.0 also exited with 1 here, but only because Export-Excel threw out of the constructor after every lookup
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @("-Path", "{Share}", "-OutDir", "{Run}\state.json") -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 1
        $Run.Sheets.Count | Should -Be 0
        @($Run.Log | Where-Object { $_.Level -eq "Error" } | ForEach-Object { $_.Message }) | Should -Contain "Output directory is invalid or inaccessible."
        @($Run.Lookups | Where-Object { $_.Name -like "Get-AD*" }).Count | Should -Be 0
    }
    It "[1.0.0 bug] exits with 1 when OutDir isn't writable, testing it even with -WhatIf" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @("-Path", "{Share}", "-OutDir", "{Out}", "-WhatIf") -State @{ Directory = $script:Directory; UnwritableFolders = @("*") }
        $Run.ExitCode | Should -Be 1
        @($Run.Log | Where-Object { $_.Level -eq "Error" } | ForEach-Object { $_.Message }) | Should -Contain ("Output directory " + $Run.Out + " is not writable.")
        @($Run.Lookups | Where-Object { $_.Name -eq "Test-OZOPath" })[0].Data.WhatIf | Should -Be "False"
    }
    It "logs every problem when both OutDir and Path are invalid" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @("-Path", "{Run}\NoPath", "-OutDir", "{Run}\NoOut") -State @{ Directory = $script:Directory }
        $Run.ExitCode | Should -Be 1
        @($Run.Log | Where-Object { $_.Level -eq "Error" }).Count | Should -Be 2
    }
}

Describe "Formula and hyperlink text in the workbook (CWE-1236)" {
    BeforeAll {
        # Item names and AD-sourced values that start with =, +, - or @, or look like a URL
        $Directory = New-OZOTestDirectory
        $Directory["S-1-5-21-1-2-3-1105"] = @{ Class = "user"; Name = "Evil User"; Sam = "=cmd|calc"; Given = "@SUM(1)"; Surname = "-7"; Email = "https://phish.example/login"; Enabled = $true }
        $Directory["S-1-5-21-1-2-3-2003"] = @{ Class = "group"; Name = "=Evil Group" }
        $script:Run = Invoke-OZOScriptUnderTest -Items @("=1+1", "+1", "-5", "@x", "Plain") -State @{
            Directory = $Directory
            Summaries = @{ "=1+1" = @{ SIDs = @("S-1-5-21-1-2-3-1105", "S-1-5-21-1-2-3-2003") } }
        }
    }
    It "exits with 0" {
        $script:Run.ExitCode | Should -Be 0
    }
    It "writes an item named =1+1 as the literal text =1+1, not as a formula" {
        $Names = @(Get-OZOTestSheet -Run $script:Run -Name "Item Detail" | ForEach-Object { $_.Name })
        ForEach ($Name in $Names) { $Name | Should -BeOfType [String] }
        @($Names | Sort-Object) | Should -Be @(@("=1+1", "+1", "-5", "@x", "Plain") | Sort-Object)
    }
    It "writes user values that start with =, +, - or @ as literal text" {
        $Row = @(Get-OZOTestSheet -Run $script:Run -Name "Users" | Where-Object { $_.Account -eq "=cmd|calc" })
        $Row.Count | Should -Be 1
        $Row[0].Account | Should -BeOfType [String]
        $Row[0].'First Name' | Should -Be "@SUM(1)"
        $Row[0].'Last Name' | Should -BeOfType [String]
        $Row[0].'Last Name' | Should -BeExactly "-7"
    }
    It "writes a group name that starts with = as literal text" {
        @(Get-OZOTestSheet -Run $script:Run -Name "Groups" | ForEach-Object { $_.'Group Name' }) | Should -Be @("=Evil Group")
    }
    It "writes URL-like text as plain text, not as a hyperlink, on every sheet" {
        $Row = @(Get-OZOTestSheet -Run $script:Run -Name "Users" | Where-Object { $_.Account -eq "=cmd|calc" })[0]
        $Row.'Email Address' | Should -BeOfType [String]
        $Row.'Email Address' | Should -Be "https://phish.example/login"
        ForEach ($Sheet in $script:Run.Sheets) { $Sheet.NoHyperLinkConversion | Should -Be "*" }
    }
    It "still writes the workbook, with the neutralised text, when ImportExcel is too old to have NoHyperLinkConversion" {
        $Run = Invoke-OZOScriptUnderTest -Items @("=1+1") -State @{ Directory = $script:Directory; ExportWithoutNoHyperLinkConversion = "true"; Summaries = @{ "=1+1" = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 0
        $Run.StdErr | Should -BeNullOrEmpty
        @(Get-OZOTestSheet -Run $Run -Name "Item Detail")[0].Name | Should -Be "=1+1"
        ForEach ($Sheet in $Run.Sheets) { $Sheet.NoHyperLinkConversion | Should -BeNullOrEmpty }
    }
}

Describe "Text starting with a tab or a carriage return (1.1.1)" {
    It "[1.1.1] writes a user value that starts with a <Label> as text, which ConvertTo-OZOExcelLiteral guards, so number-like text stays text" -ForEach @(
        @{ Label = "tab"; Text = "`t5" }
        @{ Label = "carriage return"; Text = "`r5" }
    ) {
        $Directory = New-OZOTestDirectory
        $Directory["S-1-5-21-1-2-3-1105"] = @{ Class = "user"; Name = "Tab User"; Sam = "tuser"; Given = $Text; Surname = "User"; Enabled = $true }
        $Run = Invoke-OZOScriptUnderTest -State @{ Directory = $Directory; Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1105") } } }
        $Run.ExitCode | Should -Be 0
        $Row = @(Get-OZOTestSheet -Run $Run -Name "Users" | Where-Object { $_.Account -eq "tuser" })
        $Row.Count | Should -Be 1
        $Row[0].'First Name' | Should -BeOfType [String]
        $Row[0].'First Name' | Should -BeExactly $Text
    }
}

Describe "The module path that the child processes get" {
    It "lists every folder that a child process of this PowerShell searches, so the check for installed modules below sees them all" {
        $Expected = @((Get-OZOTestModulePath) -split ";")
        $OldPath = $env:PSModulePath
        Try {
            $env:PSModulePath = ($Expected -join ";")
            $Child = @(& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -Command '$env:PSModulePath') -join ";"
        } Finally {
            $env:PSModulePath = $OldPath
        }
        @($Child -split ";" | Where-Object { $_ -ne "" }).Count | Should -BeGreaterThan 0
        @($Child -split ";" | Where-Object { $_ -ne "" -and $Expected -notcontains $_.TrimEnd("\") }) | Should -BeNullOrEmpty
    }
}

Describe "Exit codes with -File, for the modules in #Requires" {
    BeforeAll {
        $script:Summary = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101") } }
    }
    It "exits with 1, without running, when <Label>" -ForEach @(
        @{ Label = "OZO is 1.9.1, older than 1.10.0"; Without = @(); Version = @{ OZO = "1.9.1" }; Name = "OZO" }
        @{ Label = "OZOStrings is 1.4.0, older than 1.5.0"; Without = @(); Version = @{ OZOStrings = "1.4.0" }; Name = "OZOStrings" }
        @{ Label = "OZOStrings isn't installed"; Without = @("OZOStrings"); Version = @{}; Name = "OZOStrings" }
    ) {
        $Root = New-OZOTestModuleRoot -Without $Without -Version $Version
        # A copy that meets the minimum in any folder the child searches (Windows PowerShell 5.1 adds Program Files) would answer #Requires instead; older copies can't, so they don't stop the test
        $Qualifying = @(Get-OZOQualifyingModule -ModulePath (Get-OZOTestModulePath -Folder $Root) -Except $Root)
        If ($Qualifying.Count -gt 0) { Set-ItResult -Skipped -Because ("a copy that meets the minimum is installed where the child process looks: " + ($Qualifying -join ", ")) }
        $Run = Invoke-OZOScriptUnderTest -State @{ Directory = $script:Directory; Summaries = $script:Summary } -ModuleRoot $Root
        $Run.ExitCode | Should -Be 1
        # No fake was called and nothing was logged, because PowerShell refused to start the script
        $Run.Records.Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $Run.Out).Count | Should -Be 0
        ($Run.StdOut + $Run.StdErr) | Should -Match ("\b" + $Name + "\b")
    }
    It "runs with the real OZO and OZOStrings from their development repositories, and exits with <Code> when <Label>" -ForEach @(
        @{ Label = "the report succeeds"; Extra = @{}; Code = 0 }
        @{ Label = "the workbook can't be written"; Extra = @{ ExportFails = "true" }; Code = 1 }
        @{ Label = "the path doesn't exist"; Extra = @{ Missing = $true }; Code = 1 }
    ) {
        $Fakes = New-OZOTestModuleRoot -Without "OZO", "OZOStrings"
        $Real = @("OZO", "OZOStrings" | ForEach-Object { Split-Path -Path (Split-Path -Path (Get-OZODevModulePath -Name $_) -Parent) -Parent })
        $State = @{ Directory = $script:Directory; Summaries = $script:Summary }
        If ($Extra.ContainsKey("ExportFails")) { $State["ExportFails"] = $Extra["ExportFails"] }
        $Arguments = @("-Path", "{Share}", "-OutDir", "{Out}")
        If ($Extra.ContainsKey("Missing")) { $Arguments = @("-Path", "{Run}\Missing", "-OutDir", "{Out}") }
        $Qualifying = @(Get-OZOQualifyingModule -ModulePath (Get-OZOTestModulePath -Folder (@($Fakes) + $Real)) -Except (@($Fakes) + $Real))
        If ($Qualifying.Count -gt 0) { Set-ItResult -Skipped -Because ("a copy that meets the minimum is installed where the child process looks: " + ($Qualifying -join ", ")) }
        $Run = Invoke-OZOScriptUnderTest -ArgumentList $Arguments -State $State -ModuleRoot (@($Fakes) + $Real)
        $Run.ExitCode | Should -Be $Code
        # Canary: the fake logger answered, so the script ran against the fakes of the other modules
        @($Run.Log | Where-Object { $_.Message -eq "Starting process." }).Count | Should -Be 1
        If ($Code -eq 0) { @(Get-ChildItem -LiteralPath $Run.Out -Filter "*.xlsx").Count | Should -Be 1 }
    }
}

Describe "Warning when OutDir is inside Path" {
    BeforeAll {
        $script:Message = "Output directory * is inside Path *, so the users of Path may be able to read the report*"
        Function Get-OutDirWarning { Param ($Run) @($Run.Log | Where-Object { $_.Level -eq "Warning" -and $_.Message -like $script:Message }) }
    }
    It "logs a warning, and still writes the report, when OutDir is Path (the defaults)" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @() -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 0
        $Warning = @(Get-OutDirWarning -Run $Run)
        $Warning.Count | Should -Be 1
        $Warning[0].Message | Should -Be ("Output directory " + $Run.Share + " is inside Path " + $Run.Share + ", so the users of Path may be able to read the report, and the next run will list it. Consider writing the report outside the path being inspected.")
        $Run.Sheets.Count | Should -BeGreaterThan 0
    }
    It "logs a warning when OutDir is a folder under Path" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @("-Path", "{Share}", "-OutDir", "{Share}\Finance") -State @{ Directory = $script:Directory }
        $Run.ExitCode | Should -Be 0
        @(Get-OutDirWarning -Run $Run).Count | Should -Be 1
    }
    It "logs no warning when OutDir is outside Path, even when its name starts with Path's name" {
        # Path is {Run}\Ou and OutDir is {Run}\Out
        $Run = Invoke-OZOScriptUnderTest -ShareName "Ou" -State @{ Directory = $script:Directory }
        $Run.ExitCode | Should -Be 0
        @($Run.Log | Where-Object { $_.Level -eq "Warning" }).Count | Should -Be 0
    }
}

Describe "Writing the report" {
    It "[1.0.0 bug] exits with 1 and logs an error when the workbook can't be written" {
        $Run = Invoke-OZOScriptUnderTest -State @{ Directory = $script:Directory; ExportFails = "true"; Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 1
        @($Run.Log | Where-Object { $_.Level -eq "Error" } | ForEach-Object { $_.Message }) -join "`n" | Should -BeLike "Unable to write the report to *being used by another process*"
    }
    It "[1.0.0 bug] reads Active Directory but writes no workbook with -WhatIf, and exits with 0" {
        $Run = Invoke-OZOScriptUnderTest -ArgumentList @("-Path", "{Share}", "-OutDir", "{Out}", "-WhatIf") -State @{ Directory = $script:Directory; Summaries = @{ Finance = @{ SIDs = @("S-1-5-21-1-2-3-1101") } } }
        $Run.ExitCode | Should -Be 0
        $Run.Sheets.Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $Run.Out).Count | Should -Be 0
        @($Run.Lookups | Where-Object { $_.Name -eq "Get-ADUser" }).Count | Should -Be 1
        $Run.StdOut | Should -BeLike "*What if:*Export Excel report*"
    }
    It "exits with 1 and reports the error when an unexpected error stops the script" {
        # Version 1.0.0 also exited with 1 here; the fakes call a function while loading, as ImportExcel does, so without the SetShouldExit guard this and the other failing -File runs exit with 0
        $Run = Invoke-OZOScriptUnderTest -State @{ Directory = $script:Directory; DateFails = "true" }
        $Run.ExitCode | Should -Be 1
        $Run.StdErr | Should -BeLike "*The date can't be read*"
    }
}
