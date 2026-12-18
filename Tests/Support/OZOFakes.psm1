<#
    .SYNOPSIS
    Fakes of every external command that ozo-ad-windows-enumerate-directory-users.ps1 calls.
    .DESCRIPTION
    New-OZOTestModules (in OZOTestDoubles.ps1) copies this file into one fake module for each module in the script's #Requires statement. The script then runs, unchanged, in a child process that loads the fakes instead of the real modules, so it can't reach a real domain, the real event log or the real directory summary.

    Each fake appends a record to the file named by the OZO_TEST_LOG environment variable, as one line of JSON. The file named by OZO_TEST_STATE is a JSON object that describes the fake domain and file system:

    - Directory: an object keyed by SID; each value has Class (user, group, computer and so on), Name, Sam, Given, Surname, Email and Enabled. A SID that isn't listed isn't found.
    - Members: an object keyed by group SID; each value lists the SIDs that Get-ADGroupMember -Recursive returns.
    - Summaries: an object keyed by the name of an item under Path; each value has SIDs, TotalSizeBytes, Validates (default true), LongPaths (full paths), ProblemPaths (objects with Path and Error) and Throws (true to make Get-OZODirectorySummary throw).
    - LookupFails: SIDs whose Get-ADObject lookup throws. MemberFails: group SIDs whose Get-ADGroupMember throws.
    - UserFails, GroupFails: SIDs whose Get-ADUser or Get-ADGroup throws, even though Get-ADObject finds the object.
    - UnwritableFolders: Test-OZOPath -Writable returns False for these full paths; * stands for every folder.
    - ExportFails, DateFails: true to make Export-Excel write an error, or Get-OZO8601Date throw.
    - ExportWithoutNoHyperLinkConversion: true to fake an ImportExcel older than 7.8.5, whose Export-Excel has no NoHyperLinkConversion parameter.

    The fake Export-Excel records each cell as the real one (ImportExcel 7.8.10) writes it: a string starting with = becomes an object with Formula, a string that is a well-formed absolute URI becomes an object with Hyperlink (unless NoHyperLinkConversion is *), a number-like string becomes a number, and any other object that isn't a value type becomes the text of its ToString().

    To the OZO and OZOStrings copies, New-OZOTestModules appends the functions that the script takes from those modules (Test-OZOProcessScript and ConvertTo-OZOExcelLiteral), unchanged from their development copies.

    Each module calls a function while it loads, as the real ImportExcel does, which can make PowerShell ignore the code that a script run with -File gives to exit.
#>

# Parameters
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The fakes change nothing; they record calls.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'The fakes accept -WhatIf as the real commands do.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'The fakes keep the real commands parameters so that the script binds them as it does in production.')]
Param ()

# Stop loading if the child process wasn't started by the test suite
If ([String]::IsNullOrEmpty($env:OZO_TEST_LOG) -Or [String]::IsNullOrEmpty($env:OZO_TEST_STATE)) { throw "OZOFakes is only for the unit tests." }

# Read the state of the fake domain
$script:State = (Get-Content -LiteralPath $env:OZO_TEST_STATE -Raw | ConvertFrom-Json)

# A fake AD principal, as Get-ADGroupMember returns it; like the real one, it converts to its distinguished name
Class OZOFakeADPrincipal {
    [String] $distinguishedName
    [String] $name
    [String] $objectClass
    [System.Security.Principal.SecurityIdentifier] $SID
    OZOFakeADPrincipal([String]$Sid, [String]$Class, [String]$Name) {
        $this.SID = [System.Security.Principal.SecurityIdentifier]::new($Sid)
        $this.objectClass = $Class
        $this.name = $Name
        $this.distinguishedName = ("CN=" + $Name + ",OU=Fake,DC=contoso,DC=com")
    }
    [String] ToString() { return $this.distinguishedName }
}

# Returns the state value of a key as an array
Function Get-FakeState {
    Param ([String]$Key)
    If ($null -ne $script:State.PSObject.Properties[$Key]) { return @($script:State.$Key) }
    return @()
}

# Returns the entry for a name in a keyed state object, or null
Function Get-FakeEntry {
    Param ([String]$Key, [String]$Name)
    If ($null -eq $script:State.PSObject.Properties[$Key]) { return $null }
    $Property = $script:State.$Key.PSObject.Properties[$Name]
    If ($null -eq $Property) { return $null }
    return $Property.Value
}

# Returns a property of a state entry, or a default
Function Get-FakeValue {
    Param ($Entry, [String]$Name, $Default)
    If ($null -ne $Entry -and $null -ne $Entry.PSObject.Properties[$Name]) { return $Entry.$Name }
    return $Default
}

# Records a call or a log message
Function Add-FakeRecord {
    Param ([String]$Kind, [String]$Name, [System.Collections.IDictionary]$Data)
    $Values = @{}
    ForEach ($Key in $Data.Keys) { $Values[$Key] = [String]$Data[$Key] }
    $Line = ([PSCustomObject]@{ Kind = $Kind; Name = $Name; Data = $Values } | ConvertTo-Json -Compress -Depth 5)
    [System.IO.File]::AppendAllText($env:OZO_TEST_LOG, ($Line + "`n"))
}

# Finds a directory object by SID and throws as the real commands do when it isn't found
Function Get-FakeDirectoryObject {
    Param ([String]$Sid, [String[]]$Classes)
    $Entry = Get-FakeEntry -Key "Directory" -Name $Sid
    If ($null -eq $Entry -or ($Classes.Count -gt 0 -and $Classes -notcontains (Get-FakeValue -Entry $Entry -Name "Class" -Default ""))) { throw ("Cannot find an object with identity: '" + $Sid + "' under: 'DC=contoso,DC=com'.") }
    return $Entry
}

# ActiveDirectory
Function Get-ADObject {
    [CmdletBinding()]
    Param ($Filter, [String]$LDAPFilter, $Identity, [String[]]$Properties)
    If ($PSBoundParameters.ContainsKey("LDAPFilter")) {
        Add-FakeRecord -Kind "Lookup" -Name "Get-ADObject" -Data @{ LDAPFilter = $LDAPFilter }
        If ($LDAPFilter -notmatch '^\(objectSid=(S-1-[0-9-]+)\)$') { throw ("The fake Get-ADObject doesn't understand the LDAP filter " + $LDAPFilter) }
        $Sid = $Matches[1]
    } ElseIf ($PSBoundParameters.ContainsKey("Filter")) {
        # Version 1.0.0 uses -Filter {objectSid -eq $this.objectSID}; find the caller's $this in the call stack
        Add-FakeRecord -Kind "Lookup" -Name "Get-ADObject" -Data @{ Filter = [String]$Filter }
        $CallerThis = $null
        ForEach ($Frame in Get-PSCallStack) { If ($null -eq $CallerThis) { $CallerThis = $Frame.GetFrameVariables()["this"].Value } }
        If ($null -eq $CallerThis) { throw "The fake Get-ADObject could not find the caller's SID." }
        $Sid = $CallerThis.objectSID
    } Else {
        throw "The fake Get-ADObject needs -LDAPFilter or -Filter."
    }
    If ((Get-FakeState -Key "LookupFails") -contains $Sid) { throw "Unable to contact the server. This may be because this server does not exist, it is currently down, or it does not have the Active Directory Web Services running." }
    $Entry = Get-FakeEntry -Key "Directory" -Name $Sid
    If ($null -eq $Entry) { return }
    $Name = Get-FakeValue -Entry $Entry -Name "Name" -Default $Sid
    return [PSCustomObject]@{ DistinguishedName = ("CN=" + $Name + ",OU=Fake,DC=contoso,DC=com"); Name = $Name; objectClass = (Get-FakeValue -Entry $Entry -Name "Class" -Default "user"); ObjectGUID = [Guid]::NewGuid() }
}
Function Get-ADUser {
    [CmdletBinding()]
    Param ([Parameter(Mandatory = $true, Position = 0)]$Identity, [String[]]$Properties)
    # Like the real one, takes a principal or a SID string, and throws when the user isn't found (computers aren't users here; inetOrgPerson, a subclass of user, is)
    $Sid = If ($Identity -is [OZOFakeADPrincipal]) { $Identity.SID.Value } Else { [String]$Identity }
    Add-FakeRecord -Kind "Lookup" -Name "Get-ADUser" -Data @{ Identity = $Sid; Properties = ($Properties -join ",") }
    If ((Get-FakeState -Key "UserFails") -contains $Sid) { throw "A referral was returned from the server." }
    $Entry = Get-FakeDirectoryObject -Sid $Sid -Classes @("user", "inetOrgPerson")
    $Name = Get-FakeValue -Entry $Entry -Name "Name" -Default $Sid
    return [PSCustomObject]@{
        DistinguishedName = ("CN=" + $Name + ",OU=Fake,DC=contoso,DC=com")
        Enabled           = [Boolean](Get-FakeValue -Entry $Entry -Name "Enabled" -Default $true)
        EmailAddress      = (Get-FakeValue -Entry $Entry -Name "Email" -Default $null)
        GivenName         = (Get-FakeValue -Entry $Entry -Name "Given" -Default $null)
        Name              = $Name
        SamAccountName    = (Get-FakeValue -Entry $Entry -Name "Sam" -Default $Name)
        SID               = [System.Security.Principal.SecurityIdentifier]::new($Sid)
        Surname           = (Get-FakeValue -Entry $Entry -Name "Surname" -Default $null)
    }
}
Function Get-ADGroup {
    [CmdletBinding()]
    Param ([Parameter(Mandatory = $true, Position = 0)]$Identity, [String[]]$Properties)
    Add-FakeRecord -Kind "Lookup" -Name "Get-ADGroup" -Data @{ Identity = [String]$Identity }
    If ((Get-FakeState -Key "GroupFails") -contains [String]$Identity) { throw "A referral was returned from the server." }
    $Entry = Get-FakeDirectoryObject -Sid ([String]$Identity) -Classes @("group")
    return [PSCustomObject]@{ Name = (Get-FakeValue -Entry $Entry -Name "Name" -Default ([String]$Identity)); SID = [System.Security.Principal.SecurityIdentifier]::new([String]$Identity) }
}
Function Get-ADGroupMember {
    [CmdletBinding()]
    Param ([Parameter(Mandatory = $true, Position = 0)]$Identity, [Switch]$Recursive)
    Add-FakeRecord -Kind "Lookup" -Name "Get-ADGroupMember" -Data @{ Identity = [String]$Identity; Recursive = [String][Boolean]$Recursive }
    If ((Get-FakeState -Key "MemberFails") -contains [String]$Identity) { throw "The size limit for this request was exceeded." }
    ForEach ($Sid in @(Get-FakeEntry -Key "Members" -Name ([String]$Identity))) {
        If ($null -eq $Sid) { continue }
        $Entry = Get-FakeEntry -Key "Directory" -Name $Sid
        [OZOFakeADPrincipal]::new($Sid, (Get-FakeValue -Entry $Entry -Name "Class" -Default "user"), (Get-FakeValue -Entry $Entry -Name "Name" -Default $Sid))
    }
}

# ImportExcel
# Returns a cell value as the real Export-Excel (ImportExcel 7.8.10, Public/Export-Excel.ps1) would write it, in the same order of checks; -notcontains, because -ne on an array filters it, and an array holding only $null is False, which turned both conversions off
Function ConvertTo-FakeCell {
    Param ($Value, [String[]]$NoHyperLinkConversion, [String[]]$NoNumberConversion)
    If ($null -eq $Value -or $Value -is [System.ValueType]) { return $Value }
    If ($Value -isnot [String]) { return $Value.ToString() }
    If ($Value.Length -gt 0 -and $Value[0] -eq '=') { return [PSCustomObject]@{ Formula = ($Value -replace '^=', '') } }
    If (@($NoHyperLinkConversion) -notcontains '*' -and [System.Uri]::IsWellFormedUriString($Value, [System.UriKind]::Absolute)) { return [PSCustomObject]@{ Hyperlink = $Value } }
    $Number = $null
    If (@($NoNumberConversion) -notcontains '*' -and $Value -match '\d' -and [Double]::TryParse($Value, [System.Globalization.NumberStyles]::Any, [System.Globalization.NumberFormatInfo]::CurrentInfo, [Ref]$Number)) { return $Number }
    return $Value
}

# Records the rows of a worksheet, cell by cell, and writes a placeholder file
Function Invoke-FakeExport {
    Param ($Rows, [String]$WorksheetName, [String]$Path, [System.Collections.IDictionary]$Bound)
    If ((Get-FakeState -Key "ExportFails") -contains "true") { Write-Error -Message "The process cannot access the file because it is being used by another process."; return }
    # Write a file, only in the tests' own folder, and fail as the real one does when the folder doesn't exist
    $Full = [System.IO.Path]::GetFullPath($Path)
    If ($Full.StartsWith($env:OZO_TEST_ROOT.TrimEnd("\") + "\", [StringComparison]::OrdinalIgnoreCase) -eq $false) { throw ("The fake Export-Excel refused a path outside the tests' folder: " + $Path) }
    If ((Test-Path -LiteralPath ([System.IO.Path]::GetDirectoryName($Full)) -PathType Container) -eq $false) { throw ("Could not find a part of the path '" + $Full + "'.") }
    [System.IO.File]::WriteAllText($Full, "fake")
    $NoLink = @($Bound["NoHyperLinkConversion"])
    $NoNumber = @($Bound["NoNumberConversion"])
    $Cells = @($Rows | ForEach-Object {
        $Row = [Ordered]@{}
        ForEach ($Property in $_.PSObject.Properties) { $Row[$Property.Name] = ConvertTo-FakeCell -Value $Property.Value -NoHyperLinkConversion $NoLink -NoNumberConversion $NoNumber }
        [PSCustomObject]$Row | ConvertTo-Json -Compress -Depth 3
    })
    Add-FakeRecord -Kind "Sheet" -Name $WorksheetName -Data @{ Path = $Full; NoHyperLinkConversion = ($NoLink -join ","); Rows = ($Cells -join "`n") }
}

# Determine if the fake ImportExcel is older than 7.8.5
If ((Get-FakeState -Key "ExportWithoutNoHyperLinkConversion") -contains "true") {
    # Older; Export-Excel has no NoHyperLinkConversion parameter
    Function Export-Excel {
        [CmdletBinding()]
        Param ([Parameter(ValueFromPipeline = $true)]$InputObject, [String]$WorksheetName, [String]$Path, [String[]]$NoNumberConversion)
        Begin { $Rows = [System.Collections.Generic.List[Object]]::new() }
        Process { If ($null -ne $InputObject) { $Rows.Add($InputObject) } }
        End { Invoke-FakeExport -Rows $Rows -WorksheetName $WorksheetName -Path $Path -Bound $PSBoundParameters }
    }
} Else {
    # Current
    Function Export-Excel {
        [CmdletBinding()]
        Param ([Parameter(ValueFromPipeline = $true)]$InputObject, [String]$WorksheetName, [String]$Path, [String[]]$NoNumberConversion, [String[]]$NoHyperLinkConversion)
        Begin { $Rows = [System.Collections.Generic.List[Object]]::new() }
        Process { If ($null -ne $InputObject) { $Rows.Add($InputObject) } }
        End { Invoke-FakeExport -Rows $Rows -WorksheetName $WorksheetName -Path $Path -Bound $PSBoundParameters }
    }
}

# OZO
Function Get-OZO8601Date {
    [CmdletBinding()]
    Param ([Switch]$Pretty, [Switch]$Time)
    If ((Get-FakeState -Key "DateFails") -contains "true") { throw "The date can't be read." }
    If ($Time) { return "20261213120000" }
    return "20261213"
}

# OZOFiles
Function Get-OZODirectorySummary {
    [CmdletBinding()]
    Param ([Int32]$LongLength = 256, [Parameter(Mandatory = $true)][String]$Path)
    Add-FakeRecord -Kind "Lookup" -Name "Get-OZODirectorySummary" -Data @{ Path = $Path }
    $Entry = Get-FakeEntry -Key "Summaries" -Name ([System.IO.Path]::GetFileName($Path))
    If ([Boolean](Get-FakeValue -Entry $Entry -Name "Throws" -Default $false)) { throw "The summary failed." }
    # Like the real OZODirectorySummary, has exactly these properties
    $Long = [System.Collections.Generic.List[Object]]::new()
    ForEach ($Item in @(Get-FakeValue -Entry $Entry -Name "LongPaths" -Default @())) { If ($null -ne $Item) { $Long.Add([PSCustomObject]@{ FullName = [String]$Item }) } }
    $Problem = [System.Collections.Generic.List[Object]]::new()
    ForEach ($Item in @(Get-FakeValue -Entry $Entry -Name "ProblemPaths" -Default @())) { If ($null -ne $Item) { $Problem.Add([PSCustomObject]@{ FullName = [String]$Item.Path; ErrorMessage = [String]$Item.Error }) } }
    $Sids = [System.Collections.Generic.List[String]]::new()
    ForEach ($Sid in @(Get-FakeValue -Entry $Entry -Name "SIDs" -Default @())) { If ($null -ne $Sid) { $Sids.Add([String]$Sid) } }
    return [PSCustomObject]@{
        Validates            = [Boolean](Get-FakeValue -Entry $Entry -Name "Validates" -Default $true)
        newestChildWriteTime = [DateTime]"2026-12-01T08:30:00"
        longLength           = $LongLength
        totalSizeBytes       = [Int64](Get-FakeValue -Entry $Entry -Name "TotalSizeBytes" -Default 0)
        Path                 = $Path
        longPaths            = $Long
        problemPaths         = $Problem
        objectSIDs           = $Sids
    }
}
Function Test-OZOPath {
    # Like the real one, reports "not writable" with -WhatIf
    [CmdletBinding(SupportsShouldProcess = $true)]
    Param ([String]$Path, [Switch]$Writable)
    Add-FakeRecord -Kind "Lookup" -Name "Test-OZOPath" -Data @{ Path = $Path; Writable = [String][Boolean]$Writable; WhatIf = [String][Boolean]$WhatIfPreference }
    If ($WhatIfPreference -eq $true) { return $false }
    If ((Test-Path -LiteralPath $Path) -eq $false) { return $false }
    $Unwritable = @(Get-FakeState -Key "UnwritableFolders")
    return ($Unwritable -notcontains $Path -and $Unwritable -notcontains "*")
}

# OZOLogger
Function New-OZOLogger {
    [CmdletBinding()]
    Param ()
    $Logger = [PSCustomObject]@{ Name = "FakeLogger" }
    $Logger | Add-Member -MemberType NoteProperty -Name AddRecord -Value ${function:Add-FakeRecord}
    $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value { Param ([String]$Message, [String]$Level) & $this.AddRecord -Kind "Log" -Name $Level -Data @{ Message = $Message } }
    return $Logger
}

# Call a function while the module loads, as the real ImportExcel does
$null = Get-FakeState -Key "Loading"
