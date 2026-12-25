# Runs the specification files at the same time, each in a process of its own, and fails if any of them does.
$ErrorActionPreference = 'Stop'
$failed = Get-ChildItem $PSScriptRoot -Filter *.Tests.ps1 | ForEach-Object -Parallel {
    $output = pwsh -NoProfile -Command {
        param($File)
        Import-Module Pester -MinimumVersion 5.0
        $configuration = New-PesterConfiguration
        $configuration.Run.Path = $File
        $configuration.Run.Throw = $true
        $configuration.Output.Verbosity = 'Detailed'
        Invoke-Pester -Configuration $configuration
    } -args $_.FullName 2>&1
    if ($LASTEXITCODE -ne 0) { $_.Name }
    $output | Out-Host
}
if ($failed) { throw "Failed: $($failed -join ', ')" }
