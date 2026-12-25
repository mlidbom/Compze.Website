<#
.SYNOPSIS
Publishes a contributor's pages, as its checked out commit has them, to its branch published-pages

.DESCRIPTION
The site itself is then published by Publish-Site.ps1, which takes every contributor's pages from there.

Fails, and publishes nothing, when the site would have a broken link in these pages. Does nothing when the pages published last
are of a later commit, so that rerunning an old release's job doesn't bring back its pages.

.PARAMETER Incomplete
For the time before every contributor has published its pages, as for Build-Site.ps1: contributors that link to each other can't
have their first pages published otherwise.
#>
param([Parameter(Mandatory)][string]$Of, [switch]$Incomplete)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
. "$PSScriptRoot/lib/SiteBuild.ps1"

$checkout = (Resolve-Path $Of).Path
$commit = git -C $checkout rev-parse HEAD
$uncommitted = git -C $checkout status --porcelain
if ($uncommitted) { throw "$checkout has uncommitted changes, and only a commit's pages can be published:`n$($uncommitted -join "`n")" }

function Test-IsAncestor([string]$Ancestor, [string]$Descendant) {
    $PSNativeCommandUseErrorActionPreference = $false
    git -C $checkout merge-base --is-ancestor $Ancestor $Descendant
    if ($LASTEXITCODE -gt 1) { throw "Couldn't compare commit $Ancestor with commit $Descendant in $checkout, which needs its whole history." }
    $LASTEXITCODE -eq 0
}

$previous = if (git -C $checkout ls-remote origin "refs/heads/$publishedPagesBranch") {
    git -C $checkout fetch --quiet origin "refs/heads/$publishedPagesBranch"
    git -C $checkout rev-parse FETCH_HEAD
}
if ($previous) {
    $publishedCommit = git -C $checkout log -1 --format='%(trailers:key=Pages-of,valueonly,separator=)' $previous
    # A correction made on a branch may be in no branch that this checkout has.
    git -C $checkout fetch --quiet origin $publishedCommit
    if ($publishedCommit -ne $commit -and (Test-IsAncestor $commit $publishedCommit)) {
        Write-Host "The pages of the later commit $publishedCommit are published already."
        return
    }
}

& "$PSScriptRoot/Build-Site.ps1" -PagesOf $checkout -Incomplete:$Incomplete

$work = New-TemporaryFolder
$env:GIT_INDEX_FILE = Join-Path $work index
try {
    Copy-DeclaredPages $checkout "$work/pages"
    git -C "$work/pages" --git-dir=$(git -C $checkout rev-parse --absolute-git-dir) --work-tree="$work/pages" -c core.safecrlf=false add --all --force .
    $tree = git -C $checkout write-tree
    if ($previous -and $tree -eq (git -C $checkout rev-parse "$previous^{tree}")) { Write-Host 'The pages are the same as those published last.'; return }
    $message = "The pages of $(git -C $checkout log -1 --format='%h: %s')`n`nPages-of: $commit"
    $published = git -C $checkout commit-tree $tree @($previous ? @('-p', $previous) : @()) -m $message
    git -C $checkout push --quiet origin "${published}:refs/heads/$publishedPagesBranch"
} finally {
    Remove-Item Env:GIT_INDEX_FILE
    Remove-Item -Recurse -Force $work
}
Write-Host "Published the pages of $commit to $publishedPagesBranch."
