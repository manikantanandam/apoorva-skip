# Local lint pre-commit hook (issue #216)

## Decision (2026-12-05)

- Opt-in hook in `.githooks/pre-commit`, enabled by `scripts/install-hooks.sh` (sets `core.hooksPath`). Undo with `git config --unset core.hooksPath`.
- Linter is **SwiftLint**, not swift-format (the earlier note in `docs/07` said swift-format). `scripts/install-tools.sh` installs it via Homebrew.
- Baseline `.swiftlint.yml` at repo root disables noisy size/naming rules so existing code passes; tighten over time (overlaps issue #214).
- The hook first runs `swiftlint --fix` on staged `.swift` files and re-stages them (files with unstaged edits are skipped), then lints with `--strict`. Violations that can't be auto-fixed still block the commit.
- The hook only touches staged files. If swiftlint isn't installed it prints a hint and lets the commit through. Bypass once with `--no-verify`.
- CI: a `lint` job in `ci.yml` (SwiftLint container, pinned to the local version) runs `--strict` first. `detect-modules` (and so tests, coverage, Sonar) and `ui-tests` need it, so nothing else runs until lint passes.
- A repo-wide `swiftlint --fix` plus disabling five non-fixable rules (see `.swiftlint.yml`) made the repo lint clean so the gate can be strict.
