# GitHub Pages docs site

## Decision

Publish `docs/` and `designs/` as a Jekyll site at https://manikantanandam.github.io/apoorva-skip/ via `.github/workflows/pages.yml` (Pages source: GitHub Actions). Jekyll config, layout and landing page live in `site/`.

## Why

- A project Pages site is always served at `/<repo-name>`, so the URL ends in `apoorva-skip`. `/apoorva-billing` would need a repo with that name (none existed), or renaming this repo, which would break remotes and package pins.
- The workflow copies `site/`, `docs/` and `designs/` into one source folder, so the docs stay where they are and the repo layout is unchanged.
- Plugins (`jekyll-optional-front-matter`, `readme-index`, `relative-links`, `titles-from-headings`) let the existing Markdown render with no front matter and no link rewrites.
- Mermaid diagrams are rendered client-side from `site/_layouts/default.html`.

## Notes

- Navigation is a top bar (Docs, Firebase schema, Designs, Decisions, GitHub), collapsing behind a menu button on mobile. There is no sidebar: Docs and Decisions link to their index pages, which list every entry, so new docs and decision files appear there automatically.
- "Firebase schema" goes straight to `docs/12-firestore-data-model`. The home page card points there too.
- Presentation layer is progressive enhancement in `site/assets/enhance.js` (docs stay plain Markdown): right-rail TOC with scrollspy, callouts from blockquotes, severity pills, filterable/sortable tables, risk table → likelihood × impact heatmap, roadmap table → timeline, designs table → searchable screenshot gallery with lightbox, docs index → cards, prev/next, dark-mode toggle, and ⌘K search over `site/search.json` (built by Jekyll from page content). The home page has a hero, live stat counters, a layer stack and an animated sync flow.
- Not built locally (no Jekyll installed); verify via the workflow run.
