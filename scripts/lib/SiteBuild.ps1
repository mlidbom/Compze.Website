# Assembles compze.net in one folder, from this repository's site folder and the contributors' pages, and builds it with DocFX.
. "$PSScriptRoot/Contributors.ps1"

# Assembles the site in $To, and builds it into $To/_site. $Contributions has each contributor's pages, laid out by address:
# contributor -> folder. Returns the broken links and DocFX's other warnings, each with the repository whose file it is in.
function Invoke-SiteBuild([string]$Site, [System.Collections.IDictionary]$Contributions, [string]$To) {
    $repositoryOfFile = @{}
    $editAddresses = [ordered]@{}
    $redirects = [ordered]@{}

    foreach ($file in Add-FilesToSite $Site $To $websiteRepository $repositoryOfFile) { $editAddresses[$file] = "$websiteRepository/blob/main/site/$file" }

    foreach ($contributor in $Contributions.Keys) {
        $declaration = Read-PagesDeclaration $Contributions[$contributor]
        foreach ($file in Add-FilesToSite $Contributions[$contributor] $To $contributor $repositoryOfFile) {
            $address = $declaration.pages.Keys | Where-Object { $file -eq $_ -or $file.StartsWith("$_/") } | Select-Object -First 1
            $editAddresses[$file] = "$contributor/blob/main/$($declaration.pages[$address])$($file.Substring($address.Length))"
        }
        if ($declaration.moved) { foreach ($old in $declaration.moved.Keys) { $redirects[$old] = $declaration.moved[$old] } }
    }

    Set-EditAddresses $To $editAddresses
    $warnings = Invoke-DocFX $To
    Write-Redirects (Join-Path $To _site) $redirects
    $warnings | ForEach-Object {
        [pscustomobject]@{ Repository = $_.File ? $repositoryOfFile[$_.File] : $null; File = $_.File; Line = $_.Line; Message = $_.Message }
    }
}

# Returns the address of each file it added.
function Add-FilesToSite([string]$From, [string]$To, [string]$Repository, [hashtable]$RepositoryOfFile) {
    foreach ($file in Get-ChildItem -LiteralPath $From -Recurse -File) {
        $address = [IO.Path]::GetRelativePath($From, $file.FullName).Replace('\', '/')
        if ($address -eq $pagesDeclaration) { continue }
        if ($RepositoryOfFile[$address]) { throw "Both $($RepositoryOfFile[$address]) and $Repository have a file for $address." }
        $target = Join-Path $To $address
        New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
        Copy-Item -LiteralPath $file.FullName $target
        $RepositoryOfFile[$address] = $Repository
        $address
    }
}

# What each page's "Edit this page" leads to. DocFX would look for it in the git repository a page is in, and finds none here.
function Set-EditAddresses([string]$Assembled, [System.Collections.IDictionary]$EditAddresses) {
    $pages = [ordered]@{}
    foreach ($file in $EditAddresses.Keys | Where-Object { $_ -like '*.md' } | Sort-Object) { $pages[$file] = $EditAddresses[$file] }
    $configuration = Get-Content "$Assembled/docfx.json" -Raw | ConvertFrom-Json -AsHashtable
    $configuration.build.fileMetadata = @{ docurl = $pages }
    $configuration | ConvertTo-Json -Depth 20 | Set-Content "$Assembled/docfx.json"
}

function Invoke-DocFX([string]$Assembled) {
    $log = "$Assembled/docfx.log.json"
    Push-Location $websiteCheckout # .config/dotnet-tools.json, there, has the version of DocFX.
    try {
        $PSNativeCommandUseErrorActionPreference = $false
        $output = dotnet tool restore 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Couldn't install DocFX:`n$($output -join "`n")" }
        $output = dotnet docfx build "$Assembled/docfx.json" --logLevel warning --log $log 2>&1
        if ($LASTEXITCODE -ne 0) { throw "DocFX failed:`n$($output -join "`n")" }
    } finally { Pop-Location }

    Get-Content $log | Where-Object { $_ } | ConvertFrom-Json | Where-Object severity -in warning, error | ForEach-Object {
        $file = "$($_.file)".Replace('\', '/')
        if ([IO.Path]::IsPathRooted($file)) { $file = [IO.Path]::GetRelativePath($Assembled, $file).Replace('\', '/') }
        [pscustomobject]@{ File = $file; Line = $_.line; Message = $_.message }
    }
}

# Cloudflare serves each file at its own address only. The front page has a second one, /, and GitHub Pages, which served the
# site until December 2026, also answered for each page without its .html. The first matching line applies.
function Write-Redirects([string]$BuiltSite, [System.Collections.IDictionary]$Moved) {
    $pages = Get-ChildItem $BuiltSite -Recurse -Filter *.html | ForEach-Object { [IO.Path]::GetRelativePath($BuiltSite, $_.FullName).Replace('\', '/') }
    @('/ /index.html 200') + ($pages | ForEach-Object { "/$($_ -replace '\.html$') /$_ 301" }) + ($Moved.Keys | ForEach-Object { "$_ $($Moved[$_]) 301" }) |
        Set-Content -LiteralPath (Join-Path $BuiltSite _redirects)
}

# Fetches each contributor's published pages, at the commits in $Sources, into a folder of their own: contributor -> folder.
function Get-Contributions([System.Collections.IDictionary]$Sources, [string]$To) {
    $contributions = [ordered]@{}
    foreach ($contributor in $Sources.Keys | Where-Object { $_ -ne $websiteRepository }) {
        $contributions[$contributor] = Join-Path $To ($contributor -replace '^.*/')
        Get-FilesOfCommit $contributor $Sources[$contributor] $contributions[$contributor]
    }
    $contributions
}

function New-TemporaryFolder {
    $folder = Join-Path ([IO.Path]::GetTempPath()) "compze.net-$([guid]::NewGuid())"
    (New-Item -ItemType Directory $folder).FullName
}

function Format-Warning($Warning) { "$($Warning.Repository) $($Warning.File)($($Warning.Line)): $($Warning.Message)" }
