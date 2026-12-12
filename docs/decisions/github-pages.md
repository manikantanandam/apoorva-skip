# GitHub Pages docs site

## Decision

Publish `docs/` and `designs/` as a Jekyll site at https://manikantanandam.github.io/apoorva-skip/ via `.github/workflows/pages.yml` (Pages source: GitHub Actions). Jekyll config, layout and landing page live in `site/`.

## Why

- A project Pages site is always served at `/<repo-name>`, so the URL ends in `apoorva-skip`. `/apoorva-billing` would need a repo with that name (none existed), or renaming this repo, which would break remotes and package pins.
- The workflow copies `site/`, `docs/` and `designs/` into one source folder, so the docs stay where they are and the repo layout is unchanged.
- Plugins (`jekyll-optional-front-matter`, `readme-index`, `relative-links`, `titles-from-headings`) let the existing Markdown render with no front matter and no link rewrites.
- Mermaid diagrams are rendered client-side from `site/_layouts/default.html`.

## Notes

- The sidebar is generated from `docs/` pages, so new docs and decision files appear automatically.
- The sidebar has its own "Firebase" section whose "Firebase schema" link goes to `docs/12-firestore-data-model`; that doc is left out of the generic Docs list. The home page card points there too.
- Not built locally (no Jekyll installed); verify via the workflow run.
