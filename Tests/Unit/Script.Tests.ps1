# Static tests of the script file: test safety, metadata, help and code checks.

BeforeAll {
    # Load the helpers, then parse the script and read its text
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:Tokens = $null
    $script:ParseErrors = $null
    $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:OZOScriptPath, [ref]$script:Tokens, [ref]$script:ParseErrors)
    $script:Text = Get-Content -LiteralPath $script:OZOScriptPath -Raw
    $script:Commands = @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.CommandAst] }, $true))
}

Describe "Test safety" {
    It "fakes every command that the script calls, except ones that are known to be harmless" {
        $Harmless = @("ForEach-Object", "Get-ChildItem", "Get-Item", "Join-Path", "Select-Object", "Set-StrictMode", "Sort-Object", "Test-Path", "Where-Object", "Get-Location", "Get-Command", "Convert-Path")
        $Fakes = @($script:OZOFakeModules.Values | ForEach-Object { $_ })
        $Names = @($script:Commands | ForEach-Object { $_.GetCommandName() } | Where-Object { $null -ne $_ } | Sort-Object -Unique)
        $Names.Count | Should -BeGreaterThan 10
        @($Names | Where-Object { $Harmless -notcontains $_ -and $Fakes -notcontains $_ }) | Should -BeNullOrEmpty
        @($script:Commands | Where-Object { $null -eq $_.GetCommandName() }).Count | Should -Be 0
    }
    It "calls nothing that runs text as code, starts a process or writes outside the report" {
        $script:Text | Should -Not -Match 'Invoke-Expression|\biex\b|Start-Process|Diagnostics\.Process|WriteAll|Remove-Item|Set-Acl|New-Item'
    }
    It "refuses to load the fakes outside the test suite" {
        { Import-Module -Name $script:OZOFakesPath -ErrorAction Stop } | Should -Throw "*only for the unit tests*"
    }
    It "has fake Export-Excel write cells as ImportExcel 7.8.10 does, without NoHyperLinkConversion, so the CWE-1236 tests can fail" {
        # Loads the fakes in this session with their own log and state, and reads back the one row they record as JSON, which keeps a number as a number
        $Names = @("OZO_TEST_LOG", "OZO_TEST_STATE", "OZO_TEST_ROOT")
        $Old = @{}
        ForEach ($Name in $Names) { $Old[$Name] = [Environment]::GetEnvironmentVariable($Name) }
        $Folder = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().ToString("N"))
        $null = New-Item -ItemType Directory -Path $Folder
        $env:OZO_TEST_LOG = Join-Path -Path $Folder -ChildPath "calls.log"
        $env:OZO_TEST_STATE = Join-Path -Path $Folder -ChildPath "state.json"
        $env:OZO_TEST_ROOT = [System.IO.Path]::GetFullPath([String]$TestDrive)
        Set-Content -LiteralPath $env:OZO_TEST_STATE -Value "{}" -Encoding Ascii
        Try {
            Import-Module -Name $script:OZOFakesPath -Force -ErrorAction Stop
            [PSCustomObject]@{ A = "-5"; B = "https://example.invalid/"; C = "=1+1"; D = "Denver" } | OZOFakes\Export-Excel -Path (Join-Path -Path $Folder -ChildPath "fake.xlsx") -WorksheetName "Control"
            $Record = @(Get-Content -LiteralPath $env:OZO_TEST_LOG | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.Kind -eq "Sheet" })
        } Finally {
            Remove-Module -Name "OZOFakes" -Force -ErrorAction SilentlyContinue
            ForEach ($Name in $Names) { [Environment]::SetEnvironmentVariable($Name, $Old[$Name]) }
        }
        $Record.Count | Should -Be 1
        $Record[0].Data.NoHyperLinkConversion | Should -BeNullOrEmpty
        # The fake wrote -5 as a Double; JSON keeps it as a number, not text, though Windows PowerShell 5.1 reads it back as Int32
        $Record[0].Data.Rows | Should -Match '^\{"A":-5(\.0)?,'
        $Cells = $Record[0].Data.Rows | ConvertFrom-Json
        $Cells.A | Should -BeOfType [System.ValueType]
        $Cells.A | Should -Be -5
        $Cells.B.Hyperlink | Should -BeExactly "https://example.invalid/"
        $Cells.C.Formula | Should -BeExactly "1+1"
        $Cells.D | Should -BeExactly "Denver"
    }
}

Describe "Script file" {
    It "parses without errors" {
        $script:ParseErrors | Should -BeNullOrEmpty
    }
    It "is ASCII with CRLF line endings, without control characters or trailing whitespace" {
        $Bytes = [System.IO.File]::ReadAllBytes($script:OZOScriptPath)
        @($Bytes | Where-Object { $_ -gt 126 -or ($_ -lt 32 -and $_ -ne 10 -and $_ -ne 13) }).Count | Should -Be 0
        $LF = @($Bytes | Where-Object { $_ -eq 10 }).Count
        $LF | Should -BeGreaterThan 0
        @($Bytes | Where-Object { $_ -eq 13 }).Count | Should -Be $LF
        @(Get-Content -LiteralPath $script:OZOScriptPath | Where-Object { $_ -match '[ \t]+$' }).Count | Should -Be 0
    }
    It "requires the version 1.0.0 modules, with OZO 1.10.0, and OZOStrings 1.5.0 for the functions it takes from them" {
        @($script:Ast.ScriptRequirements.RequiredModules | ForEach-Object { ($_.Name + " " + $_.Version).Trim() }) | Should -Be @("ActiveDirectory", "ImportExcel", "OZO 1.10.0", "OZOFiles", "OZOLogger", "OZOStrings 1.5.0")
        $script:Ast.ScriptRequirements.RequiredPSVersion | Should -Be ([Version]"5.1")
        $script:Text | Should -Match "OZO \(1\.10\.0 or later\)"
        $script:Text | Should -Match "OZOStrings \(1\.5\.0 or later\)"
    }
    It "[1.1.2] lists as external only the modules that aren't on the PowerShell Gallery, so installing the script installs the rest (1.1.1 listed ImportExcel)" {
        # PowerShellGet leaves every module named in .EXTERNALMODULEDEPENDENCIES out of the package's dependencies, so Install-Script never installs it; the PowerShell Gallery has an unrelated package named ActiveDirectory, so ActiveDirectory must stay external
        $NotOnGallery = @("ActiveDirectory", "DFSN", "DFSR", "Dism", "GroupPolicy")
        $Line = [Regex]::Match($script:Text, '(?m)^[ \t]*\.EXTERNALMODULEDEPENDENCIES[ \t]*(.*?)[ \t]*\r?$')
        $Line.Success | Should -BeTrue
        $External = @($Line.Groups[1].Value -split "," | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })
        $Required = @($script:Ast.ScriptRequirements.RequiredModules | ForEach-Object { $_.Name })
        # Every external module is a required module that isn't on the PowerShell Gallery, and every required module that isn't on the Gallery is external
        @($External | Where-Object { $NotOnGallery -notcontains $_ -or $Required -notcontains $_ }) | Should -BeNullOrEmpty
        @($Required | Where-Object { $NotOnGallery -contains $_ -and $External -notcontains $_ }) | Should -BeNullOrEmpty
        # The required modules that aren't external become the package's dependencies
        @($Required | Where-Object { $External -notcontains $_ }) | Should -Be @("ImportExcel", "OZO", "OZOFiles", "OZOLogger", "OZOStrings")
    }
    It "uses the modules' functions instead of its own copies of them" {
        @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.FunctionMemberAst] }, $true) | ForEach-Object { $_.Name }) | Should -Not -Contain "ExcelText"
        $script:Text | Should -Not -Match "GetCommandLineArgs"
        @($script:Commands | Where-Object { $_.GetCommandName() -eq "Test-OZOProcessScript" } | ForEach-Object { $_.Extent.Text }) | Should -Be @('Test-OZOProcessScript -ScriptPath $PSCommandPath')
        @($script:Commands | Where-Object { $_.GetCommandName() -eq "ConvertTo-OZOExcelLiteral" }).Count | Should -Be 11
        # The script still sets the exit code itself, which a module function must not do
        $script:Text | Should -Match '\$Host\.SetShouldExit\(1\)'
    }
    It "[1.1.1] passes the Messages cell on Item Detail through ConvertTo-OZOExcelLiteral (CWE-1236)" {
        # Both Item Detail rows (with and without a directory summary) build a Messages key
        $Pairs = @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.HashtableAst] }, $true) | ForEach-Object { $_.KeyValuePairs } | Where-Object { $_.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $_.Item1.Value -eq "Messages" })
        $Pairs.Count | Should -Be 2
        ForEach ($Pair in $Pairs) { $Pair.Item2.Extent.Text | Should -BeExactly '(ConvertTo-OZOExcelLiteral -Value ($_.Messages -Join "; "))' }
    }
    It "[1.1.1] passes the Messages cell on Invalid Objects through ConvertTo-OZOExcelLiteral, after Select-Object -Unique (CWE-1236)" {
        # The messages can't start with untrusted text today (see the next test), so this pins the guard itself
        $Pipelines = @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.PipelineAst] -and $Node.Extent.Text -match 'WorksheetName "Invalid Objects"' }, $true))
        $Pipelines.Count | Should -Be 1
        $Pipelines[0].Extent.Text | Should -Match ([Regex]::Escape('Select-Object -Unique -Property') + '.*' + [Regex]::Escape('Select-Object -Property "SID",@{Name="Messages";Expression={(ConvertTo-OZOExcelLiteral -Value $_.Messages)}} | Export-Excel'))
    }
    It "[1.1.1] starts every message that it records with fixed script text, not a formula character, so a name never opens a Messages cell" {
        # A message that started with a name or an error text would rely on the guard above alone; this pins the second line of defence
        $Adds = @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $Node.Member.Extent.Text -eq "Add" -and $Node.Expression.Extent.Text -eq '$this.Messages' }, $true))
        $Adds.Count | Should -BeGreaterThan 0
        ForEach ($Add in $Adds) { $Add.Arguments[0].Extent.Text | Should -Match '^\(?"[^=+\-@"]' }
    }
    It "sets strict mode" {
        $script:Text | Should -Match '(?m)^Set-StrictMode -Version Latest\r?$'
    }
    It "passes -ErrorAction Stop to every Active Directory call and every Export-Excel call" {
        $Calls = @($script:Commands | Where-Object { @("Get-ADObject", "Get-ADUser", "Get-ADGroup", "Get-ADGroupMember", "Export-Excel") -contains $_.GetCommandName() })
        $Calls.Count | Should -Be 11
        ForEach ($Call in $Calls) { $Call.Extent.Text | Should -Match '-ErrorAction Stop' }
    }
    It "writes the report only after ShouldProcess" {
        $script:Text | Should -Match 'scriptCmdlet\.ShouldProcess\(\$this\.excelPath,"Export Excel report"\)'
    }
}

Describe "PSScriptInfo, parameters and help" {
    BeforeAll {
        $script:Help = Get-Help -Name $script:OZOScriptPath -Full
        $script:Changelog = Get-Content -LiteralPath (Join-Path -Path $script:OZORepoRoot -ChildPath "CHANGELOG.md")
    }
    It "passes Test-ScriptFileInfo" {
        If ($null -eq (Get-Command -Name Test-ScriptFileInfo -ErrorAction SilentlyContinue)) { Set-ItResult -Skipped -Because "PowerShellGet's Test-ScriptFileInfo isn't installed" }
        { Test-ScriptFileInfo -Path $script:OZOScriptPath -ErrorAction Stop } | Should -Not -Throw
    }
    It "keeps the GUID and has a version that matches the newest change log row" {
        $script:Text | Should -Match '(?m)^    \.GUID 7465a5f8-752f-4b68-a91c-b681bc639e81\r?$'
        $Row = @($script:Changelog | Where-Object { $_ -match '^\|\d{4}-[A-Z][a-z]{2}-\d{2}\|' })[0]
        $Version = ($Row -split '\|')[2]
        $script:Text | Should -Match ('(?m)^    \.VERSION ' + [Regex]::Escape($Version) + '\r?$')
    }
    It "[1.0.0 bug] links to the repository by its real name" {
        $script:Text | Should -Not -Match 'Enumrate'
        @([Regex]::Matches($script:Text, 'https://github\.com/onezeroone-dev/OZO-AD-Windows-Enumerate-Directory-Users')).Count | Should -Be 4
    }
    It "keeps OutDir and Path as optional string parameters, in that order" {
        $Parameters = $script:Ast.ParamBlock.Parameters
        @($Parameters | ForEach-Object { $_.Name.VariablePath.UserPath }) | Should -Be @("OutDir", "Path")
        ForEach ($Parameter in $Parameters) {
            $Parameter.StaticType | Should -Be ([String])
            $Parameter.Extent.Text | Should -Match 'Mandatory=\$false'
            $Parameter.DefaultValue.Extent.Text | Should -Be '(Get-Location)'
        }
    }
    It "[1.0.0 bug] has a HelpMessage for each parameter that matches its .PARAMETER help" {
        ForEach ($Parameter in $script:Ast.ParamBlock.Parameters) {
            $Name = $Parameter.Name.VariablePath.UserPath
            $Attribute = @($Parameter.Attributes | Where-Object { $_.TypeName.Name -eq "Parameter" })[0]
            $HelpMessage = @($Attribute.NamedArguments | Where-Object { $_.ArgumentName -eq "HelpMessage" })[0].Argument.Value
            $HelpMessage | Should -Not -BeNullOrEmpty
            $Description = ((@($script:Help.parameters.parameter | Where-Object { $_.name -eq $Name })[0].description | Out-String -Width 4096) -replace '\s+', ' ').Trim()
            $Description | Should -Be $HelpMessage -Because $Name
        }
    }
    It "supports -WhatIf and -Confirm" {
        @($script:Ast.ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq "CmdletBinding" })[0].Extent.Text | Should -Match 'SupportsShouldProcess'
    }
    It "[1.0.0 bug] has a synopsis, examples and help for WhatIf and Confirm" {
        $script:Help.Synopsis | Should -Not -Match "See description"
        $script:Help.Synopsis | Should -Match "Active Directory"
        @($script:Help.examples.example).Count | Should -BeGreaterOrEqual 2
        ForEach ($Name in @("WhatIf", "Confirm")) {
            (@($script:Help.parameters.parameter | Where-Object { $_.name -eq $Name })[0].description | Out-String) | Should -Not -BeNullOrEmpty -Because $Name
        }
    }
}

Describe "PSScriptAnalyzer" {
    It "reports nothing at Warning or Error with the repository settings" {
        If ($null -eq (Get-Module -ListAvailable -Name PSScriptAnalyzer)) { Set-ItResult -Skipped -Because "PSScriptAnalyzer isn't installed" }
        $Results = @(Invoke-ScriptAnalyzer -Path $script:OZORepoRoot -Recurse -Settings (Join-Path -Path $script:OZORepoRoot -ChildPath "PSScriptAnalyzerSettings.psd1"))
        ($Results | ForEach-Object { $_.ScriptName + ":" + $_.Line + " " + $_.RuleName }) -join "; " | Should -BeNullOrEmpty
    }
}
