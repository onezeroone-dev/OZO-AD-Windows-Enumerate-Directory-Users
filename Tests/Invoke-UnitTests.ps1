<#
    .SYNOPSIS
    Runs the ozo-ad-windows-enumerate-directory-users unit tests.
    .DESCRIPTION
    Imports Pester 5.5 or later explicitly, because Windows PowerShell 5.1 ships with Pester 3.4, then runs every test in the Tests\Unit folder. The behaviour tests run the script in child processes where every external module (ActiveDirectory, ImportExcel, OZO, OZOFiles, OZOLogger and OZOStrings) is a fake, so they need no domain, no Remote Server Administration Tools and no elevation, and never read Active Directory or write to the event log. The fake OZO and OZOStrings modules hold the functions the script takes from them, copied unchanged from the development copies of those modules, which must be cloned beside this repository or in the folder named by OZO_DEV_MODULE_ROOT. ImportExcel.Tests.ps1 checks the real ImportExcel, and is skipped when it isn't installed. Run the script in both PowerShell 7 and Windows PowerShell 5.1.

    The script exits with 0 only when the whole run passed. Otherwise it exits with the number of failed tests, containers and blocks (at least 1), so a test file that fails to load also fails the run. It writes a warning naming each skipped test, with its reason, without changing the exit code. It refuses to run in an elevated session, exiting with 1.
    .PARAMETER Output
    Specifies the Pester output verbosity: None, Normal, Detailed or Diagnostic. The default is Normal.
    .PARAMETER ScriptPath
    Runs the tests against another copy of the script, for example version 1.0.0, to show which bugs the tests catch. Expect failures.
    .EXAMPLE
    pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
    Runs the unit tests in PowerShell 7.
    .EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
    Runs the unit tests in Windows PowerShell 5.1.
#>

# Parameters
[CmdletBinding()]
Param (
    [Parameter(Mandatory = $false)][ValidateSet("None", "Normal", "Detailed", "Diagnostic")][String]$Output = "Normal",
    [Parameter(Mandatory = $false)][String]$ScriptPath = ""
)
# Determine if the session is elevated
If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
    # Session is elevated; refuse to run, because the tests use fakes and never need Administrator rights
    Write-Error -Message "Run the unit tests in a session that isn't elevated. They use fakes and never need Administrator rights." -ErrorAction Continue
    exit 1
}
# Determine if another copy of the script was named; the helpers read it from the environment
If ([String]::IsNullOrEmpty($ScriptPath) -eq $false) {
    # Another copy was named; use its full path
    $env:OZO_TEST_SCRIPT = (Resolve-Path -LiteralPath $ScriptPath -ErrorAction Stop).ProviderPath
} Else {
    # No copy was named; test the script in the repository
    $env:OZO_TEST_SCRIPT = $null
}
# Import Pester 5.5 or later; Windows PowerShell 5.1 ships with Pester 3.4
Import-Module -Name Pester -MinimumVersion 5.5.0 -ErrorAction Stop
# Configure Pester to run the unit tests
$Configuration = New-PesterConfiguration
$Configuration.Run.Path = (Join-Path -Path $PSScriptRoot -ChildPath "Unit")
$Configuration.Run.PassThru = $true
$Configuration.Output.Verbosity = $Output
# Run the tests
$Result = Invoke-Pester -Configuration $Configuration
# Iterate over the skipped tests; warn about each one, so a skip is never silent, without changing the exit code
ForEach ($Test in @($Result.Skipped | Where-Object { $null -ne $_ })) {
    # Get the reason that Set-ItResult -Skipped -Because recorded
    $Reason = (@($Test.ErrorRecord | Where-Object { $null -ne $_ } | ForEach-Object { $_.Exception.Message -replace '^is skipped(, because |$)', '' } | Where-Object { [String]::IsNullOrWhiteSpace($_) -eq $false }) -join "; ")
    # Determine if no reason was recorded
    If ([String]::IsNullOrEmpty($Reason) -eq $true) {
        # No reason; say so
        $Reason = "no reason given"
    }
    # Warn, naming the test and the reason
    Write-Warning -Message ("Skipped: " + $Test.ExpandedPath + " (" + $Reason + ")")
}
# Report the PowerShell and Pester versions in the verbose stream
Write-Verbose -Message ("PowerShell " + $PSVersionTable.PSVersion + ", Pester " + (Get-Module -Name Pester).Version)
# Determine if the run did not pass; a container that fails to load leaves its tests uncounted, so FailedCount alone can be 0
If ($Result.Result -ne "Passed") {
    # Run did not pass; exit with the number of failed tests, containers and blocks, and at least 1
    exit ([Math]::Max(1, ($Result.FailedCount + $Result.FailedContainersCount + $Result.FailedBlocksCount)))
}
# Run passed; exit with 0
exit 0
