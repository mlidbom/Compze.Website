# Compze.Website

Builds and publishes [compze.net](https://compze.net/), the documentation of the Compze libraries.

Each repository that documents something there, a **contributor**, has its own pages, and publishes them itself. This repository has
what they share: the front page, Concepts, the news, the navigation and the look, in [site](site), and the scripts and the workflow
that build the site and publish it.

| Contributor | Pages |
|---|---|
| [Compze](https://github.com/mlidbom/Compze) | Teventive, type ids and serialized data |
| [Compze.Tessaging](https://github.com/mlidbom/Compze.Tessaging) | Tessaging and Typermedia |

## How the site is published

1. A contributor publishes its pages to its branch `published-pages`, which contains nothing else. Its releases do that.
2. The site is assembled from this repository's `main` and every contributor's `published-pages`, built with
   [DocFX](https://dotnet.github.io/docfx/), and published to Cloudflare. A push to `main` here does that too.

[publish.yml](.github/workflows/publish.yml) does both, in the contributor's own workflow run. So contributors can publish at the
same moment, without knowing of each other: [Publish-Site.ps1](scripts/Publish-Site.ps1) says how the site still ends up with the
pages of all of them. <https://compze.net/built-from.json> says which commits the site is built from.

**Broken links:** pages with a broken link aren't published. When a change breaks a link in another repository's pages, the run
warns of it, and publishes: that repository corrects its page.

## Contributing pages from a repository

1. **Declare the pages** in `compze.net-pages.json`, at the repository's root. `pages` has the address of each folder or page on
   compze.net, and where it is in the repository. `moved` has the old addresses of pages that have moved, which released packages
   may still link to, as in [Cloudflare's `_redirects`](https://developers.cloudflare.com/workers/static-assets/redirects/).

   ```json
   {
     "pages": { "docs/tessaging": "website/Compze.Tessaging.Website/docs/tessaging" },
     "moved": { "/Compze/Tessaging/_docs/*": "/docs/tessaging/:splat" }
   }
   ```

   A page links to any other page by its address: `[Concepts](~/docs/concepts.md)`.
2. **Add the repository** to [contributors.json](contributors.json), and its section to the navigation, [site/toc.yml](site/toc.yml).
3. **Give the repository the secret** `COMPZE_NET_PUBLISHING_KEY`, the key that may update compze.net's Worker at Cloudflare.
4. **Call the workflow** from the one that releases, and from one that can be started by hand:

   ```yaml
     pages:
       permissions:
         contents: write
       uses: mlidbom/Compze.Website/.github/workflows/publish.yml@main
       secrets:
         publishing-key: ${{ secrets.COMPZE_NET_PUBLISHING_KEY }}
   ```

   It publishes the pages of the commit it runs on. To correct a page between releases, run it on a branch with the correction on
   top of the released commit, so that the pages don't describe what isn't released.

The first pages of contributors that link to each other are published by hand, with `Publish-Pages.ps1 -Incomplete`.

## Building the site on your machine

[Build-Site.ps1](scripts/Build-Site.ps1) needs PowerShell 7 and the .NET SDK. A contributor runs it from a clone of this repository's
`main`.

```powershell
./scripts/Build-Site.ps1 -Serve                               # with this checkout's changes to the shared part
./scripts/Build-Site.ps1 -PagesOf C:\Dev\Compze.Tessaging     # checks the links of the pages that a contributor's checkout has
```

The [specifications](specifications) of the scripts, which need Pester 5 or later, run with `./specifications/Run-Specifications.ps1`.

## License

Apache-2.0: see LICENSE.txt.
