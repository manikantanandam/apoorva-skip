# Security scanning (GitHub Security & quality tab)

## Status (2026-11-28)

- **Dependabot alerts**: enabled.
- **Dependabot security updates**: enabled — opens PRs for vulnerable deps, no auto-merge. Review and merge manually; auto-upgrading can break features.
- **Secret scanning + push protection**: enabled.
- **CodeQL code scanning**: disabled.

## Why CodeQL is off

GitHub's CodeQL default setup was misconfigured to language `python`, but the repo has no real Python code (one unrelated script at `designs/_src/generate.py`). This caused a persistent "Code scanning configuration error" on the Security and quality overview, even though the workflow runs themselves succeeded. Swift isn't a CodeQL-supported language, and generated Kotlin is off-limits to edit/analyze per the root `CLAUDE.md`, so there's no real code for CodeQL to scan here. Turned off rather than chasing the config error.

## Where alerts show up

- Repo → Security and quality tab → Findings → Dependabot / Secret scanning.
- GitHub also emails the repo owner for new alerts (check https://github.com/settings/notifications).
- Push protection blocks `git push` directly in the terminal if a secret is detected — no alert needed for that case.
