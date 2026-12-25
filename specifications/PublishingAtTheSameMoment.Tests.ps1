# Run with Invoke-Pester (Pester 5 or later). Everything outside this repository is a local stand-in: see StandIns.ps1.

BeforeAll {
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $true
    . "$PSScriptRoot/StandIns.ps1"
    $standIns = New-StandIns
}

AfterAll { Remove-StandIns $standIns }

Describe 'When two contributors publish at the same moment, and the one that started first is the last to reach Cloudflare' {
    BeforeAll {
        $publishSite = { param($Script, $Site, $WaitsFor) if ($WaitsFor) { $env:DEPLOYMENT_WAITS_FOR = $WaitsFor }; & $Script -Site $Site 3>$null 6>&1 }
        $goAhead = "$($standIns.Root)/go-ahead"

        Push-Files $standIns Compze @{ 'src/_docs/taggregates.md' = "# Taggregates`n`nWritten by the first" }
        & "$($standIns.Scripts)/Publish-Pages.ps1" -Of $standIns.Compze
        $first = Start-Job $publishSite -ArgumentList "$($standIns.Scripts)/Publish-Site.ps1", $standIns.Site, $goAhead
        $deadline = [datetime]::UtcNow.AddMinutes(1)
        while (-not (Test-Path "$goAhead.waiting")) {
            if ([datetime]::UtcNow -gt $deadline -or $first.State -ne 'Running') { throw "The first never got to deploying: $(Receive-Job $first)" }
            Start-Sleep -Milliseconds 100
        }

        Push-Files $standIns Compze.Tessaging @{ 'src/Compze.Tessaging/_docs/delivery.md' = "# Delivery`n`nWritten by the second" }
        & "$($standIns.Scripts)/Publish-Pages.ps1" -Of $standIns.Tessaging
        & "$($standIns.Scripts)/Publish-Site.ps1" -Site $standIns.Site
        $afterTheSecond = Get-Page $standIns docs/tessaging/delivery.html

        New-Item $goAhead | Out-Null
        $first | Wait-Job -Timeout 120 | Receive-Job
    }
    It 'the second had published its pages before the first replaced them' { $afterTheSecond | Should -Match 'Written by the second' }
    It 'the site ends up with the pages of both' {
        Get-Page $standIns docs/taggregates.html | Should -Match 'Written by the first'
        Get-Page $standIns docs/tessaging/delivery.html | Should -Match 'Written by the second'
    }
    It 'both succeed' { $first.State | Should -Be Completed }
}
