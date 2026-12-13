<#
    .SYNOPSIS
    Helpers for the ozo-ad-windows-enumerate-directory-users unit tests, which run the script in a child process where every external module is a fake.
    .DESCRIPTION
    Dot-source this script in a BeforeAll block, call New-OZOTestModules once, then run the script with Invoke-OZOScriptUnderTest as often as needed.

    Three safeguards keep the tests away from a real domain and the real machine: this script throws when it's loaded in an elevated session; the child process gets a PSModulePath that starts with the fake modules; and New-OZOTestModules throws, before any test runs, unless every faked command resolves to a fake in that child process. Script.Tests.ps1 also fails if the script calls a command that is neither faked nor known to be harmless.

    Set the environment variable OZO_TEST_SCRIPT to the full path of another copy of the script to run the tests against it, for example to show which tests fail on version 1.0.0.
#>

# Parameters
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helpers; they write only under the Pester TestDrive.')]
Param ()

# Determine if the session is elevated
If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
    # Session is elevated; throw, because the tests never need Administrator rights
    throw "Run the unit tests in a session that isn't elevated. They use fakes and never need Administrator rights."
}

# Set the path of the script under test
$script:OZOScriptName = "ozo-ad-windows-enumerate-directory-users.ps1"
$script:OZORepoRoot = [System.IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath "..\.."))
$script:OZOScriptPath = Join-Path -Path $script:OZORepoRoot -ChildPath $script:OZOScriptName
# Determine if another copy of the script is to be tested
If ([String]::IsNullOrEmpty($env:OZO_TEST_SCRIPT) -eq $false) {
    # Another copy is to be tested; use it
    $script:OZOScriptPath = $env:OZO_TEST_SCRIPT
}
# Set the path of the fakes
$script:OZOFakesPath = (Join-Path -Path $PSScriptRoot -ChildPath "OZOFakes.psm1")
# Set the fake modules, and the commands that each one exports
$script:OZOFakeModules = [Ordered]@{
    ActiveDirectory = @("Get-ADObject", "Get-ADUser", "Get-ADGroup", "Get-ADGroupMember")
    ImportExcel     = @("Export-Excel")
    OZO             = @("Get-OZO8601Date")
    OZOFiles        = @("Get-OZODirectorySummary", "Test-OZOPath")
    OZOLogger       = @("New-OZOLogger")
}

Function Start-OZOTestProcess {
    <#
        .SYNOPSIS
        Runs a script file in a new process of the same PowerShell edition, with the fake modules first on PSModulePath, and returns its exit code and output.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param (
        [Parameter(Mandatory = $true)][String]$Path,
        [Parameter(Mandatory = $false)][String[]]$ArgumentList = @(),
        [Parameter(Mandatory = $true)][String]$LogPath,
        [Parameter(Mandatory = $true)][String]$StatePath,
        [Parameter(Mandatory = $true)][String]$WorkingDirectory
    )
    # Set the module path: the fakes first, then PowerShell's own folders; PowerShell 7 puts its user and Program Files folders first unless they are listed
    $ModulePath = @((Join-Path -Path $TestDrive -ChildPath "Modules"))
    If ($PSVersionTable.PSEdition -eq "Core") {
        $ModulePath += (Join-Path -Path ([Environment]::GetFolderPath("MyDocuments")) -ChildPath "PowerShell\Modules")
        $ModulePath += (Join-Path -Path $env:ProgramFiles -ChildPath "PowerShell\Modules")
    }
    $ModulePath += (Join-Path -Path $PSHOME -ChildPath "Modules")
    # Set up the process
    $StartInfo = New-Object -TypeName System.Diagnostics.ProcessStartInfo
    $StartInfo.FileName = (Get-Process -Id $PID).Path
    $StartInfo.Arguments = ((@("-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", $Path) + $ArgumentList | ForEach-Object { '"' + $_ + '"' }) -join " ")
    $StartInfo.WorkingDirectory = $WorkingDirectory
    $StartInfo.UseShellExecute = $false
    $StartInfo.CreateNoWindow = $true
    $StartInfo.RedirectStandardOutput = $true
    $StartInfo.RedirectStandardError = $true
    $StartInfo.EnvironmentVariables["PSModulePath"] = ($ModulePath -join ";")
    $StartInfo.EnvironmentVariables["OZO_TEST_LOG"] = $LogPath
    $StartInfo.EnvironmentVariables["OZO_TEST_STATE"] = $StatePath
    $StartInfo.EnvironmentVariables["OZO_TEST_ROOT"] = [System.IO.Path]::GetFullPath([String]$TestDrive)
    # Run the process; read its output asynchronously, so a full pipe can't block it
    $Process = [System.Diagnostics.Process]::Start($StartInfo)
    $OutTask = $Process.StandardOutput.ReadToEndAsync()
    $ErrTask = $Process.StandardError.ReadToEndAsync()
    # Determine if the process doesn't finish in time
    If ($Process.WaitForExit(120000) -eq $false) {
        # Process didn't finish; stop it and throw
        $Process.Kill()
        throw "The script didn't finish in 120 seconds."
    }
    $Process.WaitForExit()
    return [PSCustomObject]@{ ExitCode = $Process.ExitCode; StdOut = $OutTask.Result; StdErr = $ErrTask.Result }
}

Function New-OZOTestModules {
    <#
        .SYNOPSIS
        Writes the fake modules under the Pester TestDrive, and throws unless a child process resolves every faked command to them.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'It creates several modules.')]
    [CmdletBinding()]
    Param ()
    $Root = Join-Path -Path $TestDrive -ChildPath "Modules"
    # Iterate over the modules to write each one
    ForEach ($ModuleName in $script:OZOFakeModules.Keys) {
        $Folder = Join-Path -Path $Root -ChildPath $ModuleName
        $null = New-Item -ItemType Directory -Path $Folder -Force
        Copy-Item -LiteralPath $script:OZOFakesPath -Destination (Join-Path -Path $Folder -ChildPath ($ModuleName + ".psm1"))
        New-ModuleManifest -Path (Join-Path -Path $Folder -ChildPath ($ModuleName + ".psd1")) -RootModule ($ModuleName + ".psm1") -ModuleVersion "99.0.0" -FunctionsToExport $script:OZOFakeModules[$ModuleName] -CmdletsToExport @() -AliasesToExport @() -VariablesToExport @()
    }
    # Write a probe that imports the modules as the script's #Requires does, and names every command that isn't a fake
    $Commands = @($script:OZOFakeModules.Values | ForEach-Object { $_ })
    $Probe = Join-Path -Path $TestDrive -ChildPath "probe.ps1"
    Set-Content -LiteralPath $Probe -Encoding Ascii -Value @(
        ("Import-Module -Name " + ($script:OZOFakeModules.Keys -join ",") + " -ErrorAction Stop"),
        ("ForEach (`$Name in @('" + ($Commands -join "','") + "')) {"),
        "    `$Command = Get-Command -Name `$Name -ErrorAction SilentlyContinue",
        ("    If (`$null -eq `$Command -or `$Command.CommandType -ne 'Function' -or `$Command.Module.ModuleBase -notlike '" + $Root + "\*') { Write-Output `$Name }"),
        "}",
        "Write-Output 'PROBE COMPLETE'"
    )
    $State = Join-Path -Path $TestDrive -ChildPath "probe.json"
    Set-Content -LiteralPath $State -Value "{}" -Encoding Ascii
    $Result = Start-OZOTestProcess -Path $Probe -LogPath (Join-Path -Path $TestDrive -ChildPath "probe.log") -StatePath $State -WorkingDirectory ([String]$TestDrive)
    # Determine if any command isn't a fake
    If ($Result.StdOut.Trim() -ne "PROBE COMPLETE") {
        # At least one command isn't a fake; throw, so no test runs
        throw ("These commands don't resolve to the fakes, so the tests can't run safely: " + $Result.StdOut + $Result.StdErr)
    }
}

Function Invoke-OZOScriptUnderTest {
    <#
        .SYNOPSIS
        Runs the script in a child process against a fake domain, and returns what it did.
        .DESCRIPTION
        Creates a run folder in TestDrive with a Share folder (holding one folder for each name in Items) and an Out folder, then runs the script. By default the arguments are -Path <Share> -OutDir <Out>; with ArgumentList, only those arguments are passed, and the tokens {Share}, {Out} and {Run} are replaced with the full paths. The working directory is the Share folder unless WorkingDirectory names another token.

        Returns an object with ExitCode, StdOut, StdErr, Records, Lookups, Log (Level and Message), Sheets (Name, Path, NoHyperLinkConversion and Rows), Share, Out and Run.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param (
        [Parameter(Mandatory = $false)][Hashtable]$State = @{},
        [Parameter(Mandatory = $false)][String[]]$Items = @("Finance"),
        [Parameter(Mandatory = $false)][String]$ShareName = "Share",
        [Parameter(Mandatory = $false)][String[]]$ArgumentList,
        [Parameter(Mandatory = $false)][ValidateSet("Share", "Out", "Run")][String]$WorkingDirectory = "Share"
    )
    # Create the folders for this run
    $Run = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().ToString("N"))
    $Share = Join-Path -Path $Run -ChildPath $ShareName
    $Out = Join-Path -Path $Run -ChildPath "Out"
    $null = New-Item -ItemType Directory -Path $Out -Force
    $null = [System.IO.Directory]::CreateDirectory($Share)
    ForEach ($Item in $Items) { $null = [System.IO.Directory]::CreateDirectory((Join-Path -Path $Share -ChildPath $Item)) }
    $LogPath = Join-Path -Path $Run -ChildPath "calls.log"
    $StatePath = Join-Path -Path $Run -ChildPath "state.json"
    Set-Content -LiteralPath $StatePath -Value ($State | ConvertTo-Json -Depth 6) -Encoding Ascii
    # Set the arguments
    $Tokens = @{ "{Share}" = $Share; "{Out}" = $Out; "{Run}" = $Run }
    If ($PSBoundParameters.ContainsKey("ArgumentList")) {
        $Arguments = @($ArgumentList | ForEach-Object { $Value = $_; ForEach ($Key in $Tokens.Keys) { $Value = $Value.Replace($Key, $Tokens[$Key]) }; $Value })
    } Else {
        $Arguments = @("-Path", $Share, "-OutDir", $Out)
    }
    # Run the script
    $Result = Start-OZOTestProcess -Path $script:OZOScriptPath -ArgumentList $Arguments -LogPath $LogPath -StatePath $StatePath -WorkingDirectory $Tokens[("{" + $WorkingDirectory + "}")]
    # Read the records
    $Records = @()
    If ((Test-Path -LiteralPath $LogPath) -eq $true) { $Records = @(Get-Content -LiteralPath $LogPath -Encoding UTF8 | Where-Object { $_ -ne "" } | ForEach-Object { $_ | ConvertFrom-Json }) }
    # Turn the rows of each worksheet, recorded as one line of JSON each, back into objects
    $Sheets = @($Records | Where-Object { $_.Kind -eq "Sheet" } | ForEach-Object {
        [PSCustomObject]@{ Name = $_.Name; Path = $_.Data.Path; NoHyperLinkConversion = $_.Data.NoHyperLinkConversion; Rows = @($_.Data.Rows -split "`n" | Where-Object { $_ -ne "" } | ForEach-Object { $_ | ConvertFrom-Json }) }
    })
    return [PSCustomObject]@{
        ExitCode = $Result.ExitCode
        StdOut   = $Result.StdOut
        StdErr   = $Result.StdErr
        Records  = $Records
        Lookups  = @($Records | Where-Object { $_.Kind -eq "Lookup" })
        Log      = @($Records | Where-Object { $_.Kind -eq "Log" } | ForEach-Object { [PSCustomObject]@{ Level = $_.Name; Message = $_.Data.Message } })
        Sheets   = $Sheets
        Share    = $Share
        Out      = $Out
        Run      = $Run
    }
}

Function Get-OZOTestSheet {
    <#
        .SYNOPSIS
        Returns the rows of the named worksheet in a run, or nothing if the worksheet wasn't written.
    #>
    [CmdletBinding()]
    Param ([Parameter(Mandatory = $true)]$Run, [Parameter(Mandatory = $true)][String]$Name)
    $Sheet = @($Run.Sheets | Where-Object { $_.Name -eq $Name })
    If ($Sheet.Count -gt 1) { throw ("Worksheet " + $Name + " was written " + $Sheet.Count + " times.") }
    If ($Sheet.Count -eq 1) { return $Sheet[0].Rows }
}

Function New-OZOTestDirectory {
    <#
        .SYNOPSIS
        Returns the standard fake directory: users, a disabled user, a group with members, a nested member that is a computer, and a group whose members can't be read.
    #>
    [CmdletBinding()]
    [OutputType([Hashtable])]
    Param ()
    return @{
        "S-1-5-21-1-2-3-1101" = @{ Class = "user"; Name = "Ada Lovelace"; Sam = "alovelace"; Given = "Ada"; Surname = "Lovelace"; Email = "ada@contoso.com"; Enabled = $true }
        "S-1-5-21-1-2-3-1102" = @{ Class = "user"; Name = "Charles Babbage"; Sam = "cbabbage"; Given = "Charles"; Surname = "Babbage"; Email = "charles@contoso.com"; Enabled = $true }
        "S-1-5-21-1-2-3-1103" = @{ Class = "user"; Name = "Grace Hopper"; Sam = "ghopper"; Given = "Grace"; Surname = "Hopper"; Email = "grace@contoso.com"; Enabled = $false }
        "S-1-5-21-1-2-3-1104" = @{ Class = "computer"; Name = "WS01"; Sam = "WS01$" }
        "S-1-5-21-1-2-3-2001" = @{ Class = "group"; Name = "Finance Readers" }
        "S-1-5-21-1-2-3-2002" = @{ Class = "group"; Name = "Huge Group" }
    }
}
