# The contributors, the repositories whose pages compze.net consists of, and what each of them publishes: its pages, on its
# branch published-pages, laid out by their addresses on compze.net, with the compze.net-pages.json that declares them.
#
# compze.net-pages.json, at the root of a contributor's repository, says where its pages are:
#   {
#     "pages": { "docs/tessaging": "website/Compze.Tessaging.Website/docs/tessaging" },             address on compze.net: folder or file here
#     "moved": { "/Compze/Tessaging/_docs/*": "/docs/tessaging/:splat" }       old address: new one, as in Cloudflare's _redirects
#   }

$publishedPagesBranch = 'published-pages'
$pagesDeclaration = 'compze.net-pages.json'
$websiteRepository = 'https://github.com/mlidbom/Compze.Website'
$websiteCheckout = (Resolve-Path "$PSScriptRoot/../..").Path

function Get-Contributors { Get-Content "$websiteCheckout/contributors.json" -Raw | ConvertFrom-Json }

# The address the checkout's origin is configured with. `git remote get-url` would apply url.<base>.insteadOf to it, with
# which the specifications put local repositories in the place of GitHub's.
function Get-RepositoryOf([string]$Checkout) {
    (git -C $Checkout config --get remote.origin.url) -replace '\.git$'
}

function Read-PagesDeclaration([string]$Folder) {
    $declaration = Get-Content -LiteralPath (Join-Path $Folder $pagesDeclaration) -Raw | ConvertFrom-Json -AsHashtable
    if (-not $declaration.pages) { throw "$Folder/$pagesDeclaration declares no pages." }
    $declaration
}

# Lays out the pages that the checkout declares by their addresses in $To, as its branch published-pages has them. Takes what
# the checkout has now, files not yet committed included, and nothing that it ignores.
function Copy-DeclaredPages([string]$Checkout, [string]$To) {
    $declaration = Read-PagesDeclaration $Checkout
    foreach ($address in $declaration.pages.Keys) {
        $source = $declaration.pages[$address]
        $files = git -C $Checkout -c core.quotePath=false ls-files --cached --others --exclude-standard -- $source |
            Where-Object { Test-Path -LiteralPath (Join-Path $Checkout $_) }
        if (-not $files) { throw "$pagesDeclaration in $Checkout declares $source, where there are no files." }
        foreach ($file in $files) {
            $target = Join-Path $To "$address$($file.Substring($source.Length))"
            New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
            Copy-Item -LiteralPath (Join-Path $Checkout $file) $target
        }
    }
    Copy-Item -LiteralPath (Join-Path $Checkout $pagesDeclaration) $To
}

# The commit each part of the site is at now: this repository's main, and each contributor's branch published-pages.
function Get-LatestSources {
    $sources = [ordered]@{ $websiteRepository = Get-Head $websiteRepository main }
    foreach ($contributor in Get-Contributors) { $sources[$contributor] = Get-Head $contributor $publishedPagesBranch }
    $sources
}

function Get-Head([string]$Repository, [string]$Branch) {
    $head = Find-Head $Repository $Branch
    if (-not $head) { throw "$Repository has no branch $Branch." }
    $head
}

function Find-Head([string]$Repository, [string]$Branch) {
    $head = git ls-remote $Repository "refs/heads/$Branch"
    if ($head) { ($head -split '\s')[0] }
}

function Get-FilesOfCommit([string]$Repository, [string]$Commit, [string]$To) {
    New-Item -ItemType Directory -Force $To | Out-Null
    git -C $To init --quiet
    git -C $To fetch --quiet --depth 1 $Repository $Commit
    git -C $To -c advice.detachedHead=false checkout --quiet FETCH_HEAD
    Remove-Item -Recurse -Force (Join-Path $To .git)
}
