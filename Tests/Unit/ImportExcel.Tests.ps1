<#
    .SYNOPSIS
    Checks ConvertTo-OZOExcelLiteral, and the cell rules that the fake Export-Excel copies, against the real ImportExcel module.
    .DESCRIPTION
    Writes cells through the real ConvertTo-OZOExcelLiteral, from the development copy of OZOStrings, and the real Export-Excel, then reads the workbook back, to pin how ImportExcel writes a StringBuilder. The other tests use a fake Export-Excel that copies the rules of ImportExcel 7.8.10; this file checks those rules against the installed ImportExcel. The tests are skipped when ImportExcel isn't installed. The file uses no fake modules and reaches no domain; the workbooks are written under the TestDrive.
    .NOTES
    PaulBlart asked for this test during the function consolidation in December 2026.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between BeforeAll and It.')]
Param ()

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:ImportExcel = @(Get-Module -ListAvailable -Name ImportExcel | Sort-Object -Property Version -Descending)
    If ($script:ImportExcel.Count -gt 0) {
        Import-Module -Name $script:ImportExcel[0].Path -Force -ErrorAction Stop
        Import-Module -Name (Get-OZODevModulePath -Name OZOStrings) -Force -ErrorAction Stop
    }
    # Export-OZOTestWorkbook function; writes one row through the guard, as the script does (with NoGuard, without the guard and without NoHyperLinkConversion), and returns the worksheet's cells in row 2, keyed by column name
    Function Export-OZOTestWorkbook ([Hashtable]$Values, [Switch]$NoGuard) {
        $Path = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().ToString("N") + ".xlsx")
        $Row = [PSCustomObject]$Values
        If ($NoGuard -eq $false) {
            ForEach ($Property in $Row.PSObject.Properties) { $Property.Value = (OZOStrings\ConvertTo-OZOExcelLiteral -Value $Property.Value) }
        }
        $Parameters = @{ Path = $Path; WorksheetName = "Report" }
        If ($NoGuard -eq $false -and (Get-Command -Name "Export-Excel").Parameters.ContainsKey("NoHyperLinkConversion")) { $Parameters["NoHyperLinkConversion"] = "*" }
        $Row | Export-Excel @Parameters -ErrorAction Stop
        $Package = Open-ExcelPackage -Path $Path
        Try {
            $Sheet = $Package.Workbook.Worksheets["Report"]
            $Cells = @{}
            For ($Column = 1; $Column -le $Values.Count; $Column++) {
                $Cell = $Sheet.Cells[2, $Column]
                $Cells[[String]$Sheet.Cells[1, $Column].Value] = [PSCustomObject]@{ Value = $Cell.Value; Text = $Cell.Text; Formula = $Cell.Formula; Hyperlink = $Cell.Hyperlink }
            }
            return $Cells
        } Finally {
            Close-ExcelPackage -ExcelPackage $Package -NoSave
        }
    }
}

AfterAll {
    Remove-Module -Name OZOStrings, ImportExcel -Force -ErrorAction SilentlyContinue
}

Describe "The real Export-Excel, with ConvertTo-OZOExcelLiteral (CWE-1236)" {
    BeforeEach {
        If ($script:ImportExcel.Count -eq 0) { Set-ItResult -Skipped -Because "ImportExcel isn't installed" }
    }
    It "writes <Label> as plain text, with no formula and no hyperlink" -ForEach @(
        @{ Label = "=1+1"; Text = "=1+1" }
        @{ Label = "@SUM(A1)"; Text = "@SUM(A1)" }
        @{ Label = "+1+1"; Text = "+1+1" }
        @{ Label = "-5"; Text = "-5" }
        @{ Label = "https://example.invalid/"; Text = "https://example.invalid/" }
        @{ Label = "a tab then 5"; Text = "`t5" }
        @{ Label = "a carriage return then 5"; Text = "`r5" }
    ) {
        $Cells = Export-OZOTestWorkbook -Values @{ Office = $Text }
        $Cells["Office"].Formula | Should -BeNullOrEmpty
        $Cells["Office"].Hyperlink | Should -BeNullOrEmpty
        $Cells["Office"].Value | Should -BeOfType [String]
        # A workbook's XML is read back with each carriage return as a line feed, so "`r5" comes back as "`n5", still text
        $Cells["Office"].Value | Should -BeExactly ($Text -replace "`r", "`n")
    }
    # ImportExcel 7.8.10 writes +1+1 and @SUM(A1) as plain text even without the guard, so their rows above can't fail; this test shows that the other rows can
    It "writes a formula, a hyperlink and numbers without the guards, so the test above can fail" {
        $Cells = Export-OZOTestWorkbook -Values @{ Office = "=1+1"; Web = "https://example.invalid/"; Minus = "-5"; Tab = "`t5"; Return = "`r5" } -NoGuard
        $Cells["Office"].Formula | Should -Not -BeNullOrEmpty
        $Cells["Web"].Hyperlink | Should -Not -BeNullOrEmpty
        $Cells["Minus"].Value | Should -BeOfType [Double]
        $Cells["Minus"].Value | Should -Be -5
        $Cells["Tab"].Value | Should -BeOfType [Double]
        $Cells["Tab"].Value | Should -Be 5
        $Cells["Return"].Value | Should -BeOfType [Double]
        $Cells["Return"].Value | Should -Be 5
    }
    It "keeps dates, numbers and ordinary text as they were, through the guard" {
        $Date = [DateTime]::new(2026, 12, 13, 9, 30, 0)
        $Cells = Export-OZOTestWorkbook -Values @{ Changed = $Date; Days = 40; Office = "Denver" }
        $Cells["Changed"].Value | Should -BeOfType [DateTime]
        $Cells["Changed"].Value | Should -Be $Date
        $Cells["Days"].Value | Should -Be 40
        $Cells["Office"].Value | Should -BeExactly "Denver"
    }
}
