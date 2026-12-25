# Stand-ins for GitHub and Cloudflare, so that the scripts run unchanged, entirely on this machine, on a site of a few pages:
# - GitHub: a folder of bare repositories, which git uses in place of https://github.com/mlidbom/
# - Cloudflare: a folder that a local web server serves, and an npx.ps1 that `wrangler deploy` ends up in, first in PATH
# - The site: this repository's scripts and DocFX configuration, with other pages, whose links don't change with the real ones

function New-StandIns {
    # Not Pester's TestDrive, which deletes at the end of each block what was created in it, commits included.
    $root = (Join-Path ([IO.Path]::GetTempPath()) "compze.net-specification-$([guid]::NewGuid())").Replace('\', '/')
    $standIns = [pscustomobject]@{
        Root = $root; GitHub = "$root/github"; Checkouts = "$root/checkouts"; Served = "$root/served"
        Scripts = "$root/checkouts/Compze.Website/scripts"; Compze = "$root/checkouts/Compze"; Tessaging = "$root/checkouts/Compze.Tessaging"
        Site = $null; Server = $null
    }
    foreach ($folder in $standIns.GitHub, "$($standIns.Checkouts)/Compze.Website", $standIns.Served, "$root/path") { New-Item -ItemType Directory -Force $folder | Out-Null }

    $settings = [ordered]@{
        "url.$($standIns.GitHub)/.insteadOf" = 'https://github.com/mlidbom/'
        'user.name' = 'Specification'; 'user.email' = 'specification@example.com'; 'core.autocrlf' = 'false'
    }
    $env:GIT_CONFIG_COUNT = $settings.Count
    $index = 0
    foreach ($setting in $settings.Keys) {
        Set-Item "Env:GIT_CONFIG_KEY_$index" $setting
        Set-Item "Env:GIT_CONFIG_VALUE_$index" $settings[$setting]
        $index++
    }

    # What it deploys replaces the served site at once, as Cloudflare does. With the variable DEPLOYMENT_WAITS_FOR it first
    # creates that file's .waiting, and waits for the file itself.
    Set-Content "$root/path/npx.ps1" @"
`$ErrorActionPreference = 'Stop'
`$configuration = `$args[`$args.IndexOf('--config') + 1]
if (`$env:DEPLOYMENT_WAITS_FOR) {
    New-Item "`$env:DEPLOYMENT_WAITS_FOR.waiting" | Out-Null
    while (-not (Test-Path `$env:DEPLOYMENT_WAITS_FOR)) { Start-Sleep -Milliseconds 100 }
    Remove-Item Env:DEPLOYMENT_WAITS_FOR
}
`$deployment = "$root/deployment-`$([guid]::NewGuid())"
Copy-Item -Recurse (Join-Path (Split-Path `$configuration) _site) `$deployment
Set-Content "$($standIns.Served)/current" `$deployment
"@
    $env:PATH = "$root/path$([IO.Path]::PathSeparator)$env:PATH"

    $port = Get-Random -Minimum 20000 -Maximum 40000
    $standIns.Site = "http://localhost:$port/"
    $standIns.Server = Start-ThreadJob -ArgumentList $standIns.Site, "$($standIns.Served)/current" {
        param($Address, $Current)
        $listener = [System.Net.HttpListener]::new()
        $listener.Prefixes.Add($Address)
        $listener.Start()
        try {
            while ($true) {
                $request = $listener.GetContextAsync()
                while (-not $request.Wait(200)) { }
                $context = $request.Result
                $file = if (Test-Path $Current) { "$(Get-Content $Current)$($context.Request.Url.AbsolutePath)" }
                if ($file -and (Test-Path -LiteralPath $file -PathType Leaf)) {
                    $content = [IO.File]::ReadAllBytes($file)
                    $context.Response.ContentType = 'text/plain; charset=utf-8' # Without a type, PowerShell reads the content as bytes.
                    $context.Response.OutputStream.Write($content, 0, $content.Length)
                } else { $context.Response.StatusCode = 404 }
                $context.Response.Close()
            }
        } finally { $listener.Stop() }
    }

    Copy-Item -Recurse "$PSScriptRoot/../scripts" "$($standIns.Checkouts)/Compze.Website/scripts" -Container
    Push-Files $standIns Compze.Website @{
        'contributors.json'            = '[ "https://github.com/mlidbom/Compze", "https://github.com/mlidbom/Compze.Tessaging" ]'
        '.config/dotnet-tools.json'    = Get-Content "$PSScriptRoot/../.config/dotnet-tools.json" -Raw
        'site/docfx.json'              = Get-Content "$PSScriptRoot/../site/docfx.json" -Raw
        'site/wrangler.jsonc'          = '{}'
        'site/template/public/main.js' = 'export default {}'
        'site/index.md'                = "# Front page`n`n[Taggregates](~/docs/taggregates.md)"
        'site/toc.yml'                 = "- name: Front page`n  href: index.md"
    }
    Push-Files $standIns Compze @{
        'compze.net-pages.json'    = '{ "pages": { "docs/taggregates.md": "src/_docs/taggregates.md" } }'
        'src/_docs/taggregates.md' = "# Taggregates`n`n[Delivery](~/docs/tessaging/delivery.md#in-order)"
    }
    Push-Files $standIns Compze.Tessaging @{
        'compze.net-pages.json'                  = '{ "pages": { "docs/tessaging": "src/Compze.Tessaging/_docs" }, "moved": { "/old/tessaging/*": "/docs/tessaging/:splat" } }'
        'src/Compze.Tessaging/_docs/delivery.md' = "# Delivery`n`n## In order`n`nFirst edition"
    }
    & "$($standIns.Scripts)/Publish-Pages.ps1" -Of $standIns.Compze -Incomplete 3>$null 6>$null
    & "$($standIns.Scripts)/Publish-Pages.ps1" -Of $standIns.Tessaging 6>$null
    & "$($standIns.Scripts)/Publish-Site.ps1" -Site $standIns.Site 6>$null
    $standIns
}

function Remove-StandIns($StandIns) {
    $StandIns.Server | Stop-Job -PassThru | Remove-Job
    Get-ChildItem Env:GIT_CONFIG_* | Remove-Item
    $env:PATH = $env:PATH.Substring($env:PATH.IndexOf([IO.Path]::PathSeparator) + 1)
    Remove-Item -Recurse -Force $StandIns.Root
}

# Creates the repository if there is none, writes the files into its checkout, and pushes them to its main.
function Push-Files($StandIns, [string]$Repository, [hashtable]$Files) {
    $checkout = "$($StandIns.Checkouts)/$Repository"
    if (-not (Test-Path "$checkout/.git")) {
        git init --quiet --bare --initial-branch main "$($StandIns.GitHub)/$Repository"
        git init --quiet --initial-branch main $checkout
        git -C $checkout remote add origin "https://github.com/mlidbom/$Repository"
    }
    foreach ($file in $Files.Keys) {
        New-Item -ItemType Directory -Force (Split-Path "$checkout/$file") | Out-Null
        Set-Content "$checkout/$file" $Files[$file]
    }
    git -C $checkout add --all
    git -C $checkout commit --quiet --message "Change $($Files.Keys -join ', ')"
    git -C $checkout push --quiet origin main
}

function Get-Page($StandIns, [string]$Address) { (Invoke-WebRequest "$($StandIns.Site)$Address").Content }

function Get-PublishedPages($StandIns, [string]$Repository) { git --git-dir="$($StandIns.GitHub)/$Repository" rev-parse published-pages }
