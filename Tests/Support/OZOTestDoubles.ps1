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
    OZO             = @("Get-OZO8601Date", "Test-OZOProcessScript")
    OZOFiles        = @("Get-OZODirectorySummary", "Test-OZOPath")
    OZOLogger       = @("New-OZOLogger")
    OZOStrings      = @("ConvertTo-OZOExcelLiteral")
}
# Set the commands that the fake modules take, unchanged, from the development copies of the real modules, because they only compute and reach no system: module name, then the repository folder and the commands
$script:OZODevCommands = [Ordered]@{
    OZO        = @{ Repository = "OZO-PowerShell-Module"; Commands = @("Test-OZOProcessScript") }
    OZOStrings = @{ Repository = "OZOStrings-PowerShell-Module"; Commands = @("ConvertTo-OZOExcelLiteral") }
}

# Get-OZODevModulePath function
Function Get-OZODevModulePath {
    <#
        .SYNOPSIS
        Returns the manifest of a module's development copy, and throws unless it exists and is at least the version that the script's #Requires statement names.
        .DESCRIPTION
        Looks in the folder named by the environment variable OZO_DEV_MODULE_ROOT, or else beside this repository (the Orchestrator layout), so the tests never fall back to a copy installed from the PowerShell Gallery.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param ([Parameter(Mandatory = $true)][String]$Name)
    # Set the folder that holds the development repositories, from OZO_DEV_MODULE_ROOT or else the folder above this repository
    $Root = $env:OZO_DEV_MODULE_ROOT
    If ([String]::IsNullOrEmpty($Root)) { $Root = [System.IO.Path]::GetFullPath((Join-Path -Path $script:OZORepoRoot -ChildPath "..")) }
    # Set the path of the module's manifest in its repository
    $Manifest = Join-Path -Path $Root -ChildPath ($script:OZODevCommands[$Name].Repository + "\" + $Name + "\" + $Name + ".psd1")
    # Determine if the manifest is missing; throw if it is
    If ((Test-Path -LiteralPath $Manifest -PathType Leaf) -eq $false) { throw ("The development copy of " + $Name + " isn't at " + $Manifest + ". Clone its repository beside this one, on its development branch, or set OZO_DEV_MODULE_ROOT to the folder that holds it.") }
    # Get the module's entries in the script's #Requires statement and the version of the development copy
    $Required = @([System.Management.Automation.Language.Parser]::ParseFile((Join-Path -Path $script:OZORepoRoot -ChildPath $script:OZOScriptName), [ref]$null, [ref]$null).ScriptRequirements.RequiredModules | Where-Object { $_.Name -eq $Name })
    $Version = [Version](Import-PowerShellDataFile -LiteralPath $Manifest).ModuleVersion
    # Determine if the development copy is older than the minimum that the script requires; throw if it is
    If ($Required.Count -eq 1 -and $null -ne $Required[0].Version -and $Version -lt $Required[0].Version) { throw ("The development copy of " + $Name + " at " + $Manifest + " is version " + $Version + "; the script requires " + $Required[0].Version + ".") }
    # Return
    return $Manifest
}

# Get-OZODevCommandText function
Function Get-OZODevCommandText {
    <#
        .SYNOPSIS
        Returns the definitions of a module's commands, as written in its development copy.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param ([Parameter(Mandatory = $true)][String]$Name)
    # Parse the development copy's module file
    $Module = [System.IO.Path]::ChangeExtension((Get-OZODevModulePath -Name $Name), ".psm1")
    $Ast = [System.Management.Automation.Language.Parser]::ParseFile($Module, [ref]$null, [ref]$null)
    # Iterate over the commands that the fake takes from the module; collect the text of each definition
    $Text = ForEach ($Command in $script:OZODevCommands[$Name].Commands) {
        # Find the command's definition
        $Found = @($Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $Node.Name -eq $Command }, $false))
        # Determine if the module defines the command other than once; throw if it does
        If ($Found.Count -ne 1) { throw ("The development copy of " + $Name + " defines " + $Command + " " + $Found.Count + " times, not once.") }
        # Output the definition's text
        $Found[0].Extent.Text
    }
    # Return
    return ($Text -join "`r`n`r`n")
}

# Get-OZOTestModulePath function
Function Get-OZOTestModulePath {
    <#
        .SYNOPSIS
        Returns a PSModulePath of the given folders followed only by PowerShell's own module folders; PowerShell 7 puts its user and Program Files folders first, and Windows PowerShell 5.1 its Program Files folder, unless they are listed, so they are listed here for the tests that check them for installed modules.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param ([Parameter(Mandatory = $false)][AllowEmptyCollection()][String[]]$Folder = @())
    # Start with the given folders
    $ModulePath = @($Folder)
    # Determine if this is PowerShell 7
    If ($PSVersionTable.PSEdition -eq "Core") {
        # PowerShell 7; list its user and Program Files folders
        $ModulePath += (Join-Path -Path ([Environment]::GetFolderPath("MyDocuments")) -ChildPath "PowerShell\Modules")
        $ModulePath += (Join-Path -Path $env:ProgramFiles -ChildPath "PowerShell\Modules")
    } Else {
        # Windows PowerShell 5.1; list its Program Files folder
        $ModulePath += (Join-Path -Path $env:ProgramFiles -ChildPath "WindowsPowerShell\Modules")
    }
    # Add PowerShell's own module folder
    $ModulePath += (Join-Path -Path $PSHOME -ChildPath "Modules")
    # Return
    return ($ModulePath -join ";")
}

# Get-OZORequiredVersion function
Function Get-OZORequiredVersion {
    <#
        .SYNOPSIS
        Returns the minimum version of a module that the repository's script names in its #Requires statement, or $null if it names none.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([Version])]
    Param ([Parameter(Mandatory = $true)][String]$Name)
    # Get the module's entries in the script's #Requires statement
    $Required = @([System.Management.Automation.Language.Parser]::ParseFile((Join-Path -Path $script:OZORepoRoot -ChildPath $script:OZOScriptName), [ref]$null, [ref]$null).ScriptRequirements.RequiredModules | Where-Object { $_.Name -eq $Name })
    # Determine if there is exactly one entry; return its version (which is $null if it names none)
    If ($Required.Count -eq 1) { return $Required[0].Version }
    # Return
    return $null
}

# Get-OZOChildModulePath function
Function Get-OZOChildModulePath {
    <#
        .SYNOPSIS
        Returns the folders that a child process given this PSModulePath really searches, because Windows PowerShell 5.1 adds its Program Files folder and PowerShell 7 its own folders.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String[]])]
    Param ([Parameter(Mandatory = $true)][String]$ModulePath)
    # Ask a child process of this PowerShell for its module path, then restore this one
    $OldPath = $env:PSModulePath
    Try {
        $env:PSModulePath = $ModulePath
        $Text = & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command '$env:PSModulePath'
    } Finally {
        $env:PSModulePath = $OldPath
    }
    # Return
    return @(([String]$Text).Trim() -split ";" | Where-Object { [String]::IsNullOrWhiteSpace($_) -eq $false })
}

# Get-OZOQualifyingModule function
Function Get-OZOQualifyingModule {
    <#
        .SYNOPSIS
        Returns each copy of OZO or OZOStrings, at least the version that the script requires, in the folders that a child process given this PSModulePath searches, leaving out the folders in Except.
        .DESCRIPTION
        Such a copy would answer the script's #Requires statement in place of the copies a test chooses. Older copies can't, so they aren't returned. Throws if the script's #Requires statement gives no minimum version for either module, because a version compared with $null is always greater and every copy would wrongly qualify.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param ([Parameter(Mandatory = $true)][String]$ModulePath, [Parameter(Mandatory = $false)][String[]]$Except = @())
    # Iterate over the folders the child searches, leaving out those in Except
    ForEach ($Folder in (Get-OZOChildModulePath -ModulePath $ModulePath)) {
        If ($Except -contains $Folder) { Continue }
        ForEach ($Name in @("OZO", "OZOStrings")) {
            $Minimum = Get-OZORequiredVersion -Name $Name
            # Determine if a minimum version was read from #Requires; throw if not
            If ($null -eq $Minimum) { throw ("The script's #Requires statement gives no minimum version for " + $Name + ", so the check for qualifying copies can't run.") }
            # Iterate over the copies of the module in this folder; return each one that meets the minimum
            ForEach ($Manifest in @(Get-ChildItem -LiteralPath (Join-Path -Path $Folder -ChildPath $Name) -Filter ($Name + ".psd1") -Recurse -Depth 1 -ErrorAction SilentlyContinue)) {
                $Version = [Version](Import-PowerShellDataFile -LiteralPath $Manifest.FullName).ModuleVersion
                If ($Version -ge $Minimum) { $Manifest.FullName + " (" + $Version + ")" }
            }
        }
    }
}

# New-OZOTestModuleRoot function
Function New-OZOTestModuleRoot {
    <#
        .SYNOPSIS
        Copies the fake modules to a new folder under the TestDrive, leaving out the modules named in Without and giving each module named in Version (a hashtable of name and version) that version, and returns the folder.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param ([Parameter(Mandatory = $false)][String[]]$Without = @(), [Parameter(Mandatory = $false)][Hashtable]$Version = @{})
    # Set the fake modules folder and a new folder beside it
    $Source = Join-Path -Path $TestDrive -ChildPath "Modules"
    $Root = Join-Path -Path $TestDrive -ChildPath ("Modules-" + [Guid]::NewGuid().ToString("N"))
    # Create the new folder first, so it exists even if every module is left out
    $null = New-Item -ItemType Directory -Path $Root -Force
    # Iterate over the fake modules; copy each one that isn't left out, with its new version if one is given
    ForEach ($ModuleName in $script:OZOFakeModules.Keys) {
        If ($Without -contains $ModuleName) { Continue }
        Copy-Item -LiteralPath (Join-Path -Path $Source -ChildPath $ModuleName) -Destination (Join-Path -Path $Root -ChildPath $ModuleName) -Recurse -Force
        If ($Version.ContainsKey($ModuleName)) { New-ModuleManifest -Path (Join-Path -Path $Root -ChildPath ($ModuleName + "\" + $ModuleName + ".psd1")) -RootModule ($ModuleName + ".psm1") -ModuleVersion $Version[$ModuleName] -FunctionsToExport $script:OZOFakeModules[$ModuleName] -CmdletsToExport @() -AliasesToExport @() -VariablesToExport @() }
    }
    # Return
    return $Root
}

# Start-OZOTestProcess function
Function Start-OZOTestProcess {
    <#
        .SYNOPSIS
        Runs a script file in a new process of the same PowerShell edition, with the fake modules first on PSModulePath, and returns its exit code and output.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param (
        [Parameter(Mandatory = $true)][String]$Path,
        [Parameter(Mandatory = $false)][String[]]$ArgumentList = @(),
        [Parameter(Mandatory = $true)][String]$LogPath,
        [Parameter(Mandatory = $true)][String]$StatePath,
        [Parameter(Mandatory = $true)][String]$WorkingDirectory,
        [Parameter(Mandatory = $false)][String[]]$ModuleRoot = @((Join-Path -Path $TestDrive -ChildPath "Modules"))
    )
    # Set the module path: the fakes (or the folders in ModuleRoot) first, then PowerShell's own folders
    $ModulePath = Get-OZOTestModulePath -Folder $ModuleRoot
    # Set up the process
    $StartInfo = New-Object -TypeName System.Diagnostics.ProcessStartInfo
    $StartInfo.FileName = (Get-Process -Id $PID).Path
    $StartInfo.Arguments = ((@("-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", $Path) + $ArgumentList | ForEach-Object { '"' + $_ + '"' }) -join " ")
    $StartInfo.WorkingDirectory = $WorkingDirectory
    $StartInfo.UseShellExecute = $false
    $StartInfo.CreateNoWindow = $true
    $StartInfo.RedirectStandardOutput = $true
    $StartInfo.RedirectStandardError = $true
    $StartInfo.EnvironmentVariables["PSModulePath"] = $ModulePath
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

# New-OZOTestModules function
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
        # Determine if the fake takes commands from the module's development copy; append them
        If ($script:OZODevCommands.Contains($ModuleName)) { [System.IO.File]::AppendAllText((Join-Path -Path $Folder -ChildPath ($ModuleName + ".psm1")), ("`r`n# Taken unchanged from the development copy of " + $ModuleName + "`r`n" + (Get-OZODevCommandText -Name $ModuleName) + "`r`n")) }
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

# Invoke-OZOScriptUnderTest function
Function Invoke-OZOScriptUnderTest {
    <#
        .SYNOPSIS
        Runs the script in a child process against a fake domain, and returns what it did.
        .DESCRIPTION
        Creates a run folder in TestDrive with a Share folder (holding one folder for each name in Items) and an Out folder, then runs the script. By default the arguments are -Path <Share> -OutDir <Out>; with ArgumentList, only those arguments are passed, and the tokens {Share}, {Out} and {Run} are replaced with the full paths. The working directory is the Share folder unless WorkingDirectory names another token.

        ModuleRoot replaces the fake modules folder on the child's PSModulePath, for example with other versions of the modules. Returns an object with ExitCode, StdOut, StdErr, Records, Lookups, Log (Level and Message), Sheets (Name, Path, NoHyperLinkConversion and Rows), Share, Out and Run.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param (
        [Parameter(Mandatory = $false)][Hashtable]$State = @{},
        [Parameter(Mandatory = $false)][String[]]$Items = @("Finance"),
        [Parameter(Mandatory = $false)][String]$ShareName = "Share",
        [Parameter(Mandatory = $false)][String[]]$ArgumentList,
        [Parameter(Mandatory = $false)][ValidateSet("Share", "Out", "Run")][String]$WorkingDirectory = "Share",
        [Parameter(Mandatory = $false)][String[]]$ModuleRoot = @((Join-Path -Path $TestDrive -ChildPath "Modules"))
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
    $Result = Start-OZOTestProcess -Path $script:OZOScriptPath -ArgumentList $Arguments -LogPath $LogPath -StatePath $StatePath -WorkingDirectory $Tokens[("{" + $WorkingDirectory + "}")] -ModuleRoot $ModuleRoot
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

# Get-OZOTestSheet function
Function Get-OZOTestSheet {
    <#
        .SYNOPSIS
        Returns the rows of the named worksheet in a run, or nothing if the worksheet wasn't written.
    #>

    # Parameters
    [CmdletBinding()]
    Param ([Parameter(Mandatory = $true)]$Run, [Parameter(Mandatory = $true)][String]$Name)
    $Sheet = @($Run.Sheets | Where-Object { $_.Name -eq $Name })
    If ($Sheet.Count -gt 1) { throw ("Worksheet " + $Name + " was written " + $Sheet.Count + " times.") }
    If ($Sheet.Count -eq 1) { return $Sheet[0].Rows }
}

# New-OZOTestDirectory function
Function New-OZOTestDirectory {
    <#
        .SYNOPSIS
        Returns the standard fake directory: users, a disabled user, a group with members, a nested member that is a computer, and a group whose members can't be read.
    #>

    # Parameters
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
