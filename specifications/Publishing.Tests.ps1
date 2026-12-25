# Run with Invoke-Pester (Pester 5 or later). Everything outside this repository is a local stand-in: see StandIns.ps1.

BeforeAll {
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $true
    . "$PSScriptRoot/StandIns.ps1"
    $standIns = New-StandIns
}

AfterAll { Remove-StandIns $standIns }

Describe 'After every contributor has published its pages' {
    It 'the site has each page at its declared address' {
        Get-Page $standIns docs/taggregates.html | Should -Match '<h1 id="taggregates">'
        Get-Page $standIns docs/tessaging/delivery.html | Should -Match 'First edition'
    }
    It 'a page links to where its contributor edits it' {
        Get-Page $standIns docs/tessaging/delivery.html | Should -Match 'https://github.com/mlidbom/Compze.Tessaging/blob/main/src/Compze.Tessaging/_docs/delivery.md'
        Get-Page $standIns docs/taggregates.html | Should -Match 'https://github.com/mlidbom/Compze/blob/main/src/_docs/taggregates.md'
        Get-Page $standIns index.html | Should -Match 'https://github.com/mlidbom/Compze.Website/blob/main/site/index.md'
    }
    It 'the old addresses that a contributor declares lead to its pages' {
        Get-Page $standIns _redirects | Should -Match '(?m)^/old/tessaging/\* /docs/tessaging/:splat 301\r?$'
    }
}

Describe 'When a contributor publishes pages with a broken link' {
    It 'publishes nothing, and names the page and the link' {
        $before = Get-PublishedPages $standIns Compze.Tessaging
        Push-Files $standIns Compze.Tessaging @{ 'src/Compze.Tessaging/_docs/broken.md' = "# Broken`n`n[Nowhere](nowhere.md)" }
        { & "$($standIns.Scripts)/Publish-Pages.ps1" -Of $standIns.Tessaging } | Should -Throw '*docs/tessaging/broken.md*nowhere.md*'
        Get-PublishedPages $standIns Compze.Tessaging | Should -Be $before
    }
    AfterAll {
        Remove-Item "$($standIns.Tessaging)/src/Compze.Tessaging/_docs/broken.md"
        Push-Files $standIns Compze.Tessaging @{}
    }
}

Describe "When a contributor renames a heading that another contributor's page links to" {
    BeforeAll {
        Push-Files $standIns Compze.Tessaging @{ 'src/Compze.Tessaging/_docs/delivery.md' = "# Delivery`n`n## Exactly in order`n`nSecond edition" }
        $warnings = & "$($standIns.Scripts)/Publish-Pages.ps1" -Of $standIns.Tessaging 3>&1 6>$null
        & "$($standIns.Scripts)/Publish-Site.ps1" -Site $standIns.Site 3>$null
    }
    It 'is published' { Get-Page $standIns docs/tessaging/delivery.html | Should -Match 'Second edition' }
    It "a warning names the other contributor's page" { "$warnings" | Should -Match 'https://github.com/mlidbom/Compze docs/taggregates.md' }
}

Describe 'When the job of an earlier commit is run again' {
    It 'the pages of the later commit stay published' {
        $before = Get-PublishedPages $standIns Compze.Tessaging
        $latest = git -C $standIns.Tessaging rev-parse HEAD
        git -C $standIns.Tessaging checkout --quiet HEAD~1
        try { & "$($standIns.Scripts)/Publish-Pages.ps1" -Of $standIns.Tessaging 3>$null } finally { git -C $standIns.Tessaging checkout --quiet main }
        git -C $standIns.Tessaging rev-parse HEAD | Should -Be $latest
        Get-PublishedPages $standIns Compze.Tessaging | Should -Be $before
    }
}
