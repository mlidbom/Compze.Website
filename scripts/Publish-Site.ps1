<#
.SYNOPSIS
Publishes compze.net to Cloudflare, from this repository's main and every contributor's published pages

.DESCRIPTION
Cloudflare serves the site from its Worker compze-net, as site/wrangler.jsonc says. Wrangler reads the Worker's key from
CLOUDFLARE_API_TOKEN.

Several contributors can publish at the same moment, each in a run of its own that knows nothing of the others. A run that
started earlier can then replace the site of a later one with an older site. So the site says in built-from.json which commits it
is built from, and each run goes on until the site is built from the latest commit of every part: the run that publishes last
always checks after it has published.

A broken link doesn't stop it: each contributor's own were found by Publish-Pages.ps1 before its pages got here. What is left is
links to what another contributor has changed since, and these are warnings.
#>
param([uri]$Site = 'https://compze.net/')
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
. "$PSScriptRoot/lib/SiteBuild.ps1"
. "$PSScriptRoot/lib/HttpReads.ps1"

function Get-ServedSources {
    $response = InvokeHttpRead "${Site}built-from.json?read=$([guid]::NewGuid())" -SkipHttpErrorCheck -TimeoutSec 30
    if ($response.StatusCode -eq 404) { return $null } # Until December 2026 the site didn't say.
    if ($response.StatusCode -ne 200) { throw "$Site responded with $($response.StatusCode) when asked what it is built from." }
    # As text: PowerShell gives the content of some types as bytes.
    ($response.Content -is [byte[]] ? [Text.Encoding]::UTF8.GetString($response.Content) : $response.Content).Trim()
}

function Publish-SiteBuiltFrom([System.Collections.IDictionary]$Sources) {
    $work = New-TemporaryFolder
    try {
        Get-FilesOfCommit $websiteRepository $Sources[$websiteRepository] "$work/website"
        $warnings = Invoke-SiteBuild "$work/website/site" (Get-Contributions $Sources "$work/contributions") "$work/site"
        foreach ($warning in $warnings) { Write-Warning (Format-Warning $warning) }
        $Sources | ConvertTo-Json -Compress | Set-Content "$work/site/_site/built-from.json"
        npx --yes wrangler@4.177.0 deploy --config "$work/site/wrangler.jsonc"
    } finally { Remove-Item -Recurse -Force $work }
}

foreach ($attempt in 1..5) {
    $sources = Get-LatestSources
    $latest = $sources | ConvertTo-Json -Compress
    if ((Get-ServedSources) -eq $latest) { Write-Host "$Site is built from the latest commit of every part: $latest"; return }

    Publish-SiteBuiltFrom $sources

    $deadline = [datetime]::UtcNow.AddMinutes(1)
    while ((Get-ServedSources) -ne $latest -and [datetime]::UtcNow -lt $deadline) { Start-Sleep -Seconds 2 }
}
throw "$Site still isn't built from the latest commit of every part, after publishing it 5 times."
