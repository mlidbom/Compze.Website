<#
.SYNOPSIS
Builds compze.net as it would be with the pages, or the shared part, that a checkout has now

.DESCRIPTION
Without -PagesOf, it builds the site folder of this checkout with the pages that every contributor has published.

With -PagesOf, it builds a contributor's pages as they are in its checkout, uncommitted changes included, with the shared part of
this checkout and the other contributors' published pages. That checkout needs a compze.net-pages.json, and its repository to be
in contributors.json here.

It fails on a broken link, or anything else DocFX warns about, in what the checkout has. One in another repository's pages is a
warning: it's for that repository to correct.

.PARAMETER To
The folder for the built site, which is replaced. Without it the site is only checked, unless -Serve is given.

.PARAMETER Serve
Serves the built site at http://localhost:8080 until it is stopped with Ctrl+C.

.PARAMETER Incomplete
For the time before every contributor in contributors.json has published its pages: leaves out those that haven't, and makes every
broken link a warning.

.EXAMPLE
./Build-Site.ps1 -Serve
Shows the site with this checkout's changes to the shared part

.EXAMPLE
./Build-Site.ps1 -PagesOf C:\Dev\Compze.Tessaging
Checks the links in the pages that C:\Dev\Compze.Tessaging has now
#>
param([string]$PagesOf, [string]$To, [switch]$Serve, [switch]$Incomplete)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
. "$PSScriptRoot/lib/SiteBuild.ps1"

$work = New-TemporaryFolder
try {
    $builder = $websiteRepository
    $published = [ordered]@{}
    if ($PagesOf) {
        $builder = Get-RepositoryOf $PagesOf
        if ($builder -notin (Get-Contributors)) { throw "$builder, the origin of $PagesOf, isn't in $websiteCheckout/contributors.json." }
    }
    foreach ($contributor in Get-Contributors | Where-Object { $_ -ne $builder }) {
        if ($Incomplete -and -not (Find-Head $contributor $publishedPagesBranch)) { Write-Warning "$contributor hasn't published its pages yet."; continue }
        $published[$contributor] = Get-Head $contributor $publishedPagesBranch
    }
    $contributions = Get-Contributions $published "$work/contributions"
    if ($PagesOf) {
        $contributions[$builder] = "$work/pages"
        Copy-DeclaredPages (Resolve-Path $PagesOf).Path $contributions[$builder]
    }

    $warnings = @(Invoke-SiteBuild "$websiteCheckout/site" $contributions "$work/site")
    $elsewhere, $own = $warnings.Where({ $Incomplete -or ($_.Repository -and $_.Repository -ne $builder) }, 'Split')
    foreach ($warning in $elsewhere) { Write-Warning (Format-Warning $warning) }
    if ($own) { throw "The site has $($own.Count) problems in what $builder has:`n$(($own | ForEach-Object { Format-Warning $_ }) -join "`n")" }

    if ($To) {
        if (Test-Path -LiteralPath $To) { Remove-Item -Recurse -Force -LiteralPath $To }
        Copy-Item -Recurse "$work/site/_site" $To
    }
    if ($Serve) {
        Push-Location $websiteCheckout
        try { dotnet docfx serve "$work/site/_site" --port 8080 } finally { Pop-Location }
    }
} finally { Remove-Item -Recurse -Force $work }
