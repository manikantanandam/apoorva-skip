# skip-ui pin

## Finding
- `main` push CI (run 52277399685) failed in Test ApoorvaFeatureFlags: `skip-ui` `ScrollPhase.swift:75` "unable to type-check this expression".
- Library packages declare `skip-fuse-ui` with `from:`, and CI resolves fresh into `.spm-cache`, so it picked up a newer `skip-ui` (1.69.x). The app's `Package.resolved` still pins 1.66.3.
- Test ApoorvaModules and UI Tests also failed; their logs showed no `error:` line, so a shared cause is unconfirmed.

## Decision
- Pin `skip-ui` to exactly 1.66.3 in `app/Package.swift` and in the ApoorvaFeatureFlags, ApoorvaModules and ApoorvaAppCore manifests.
- Raise the pin together with `app/Package.resolved` when upgrading Skip.

## Status
Not built or run. Check the next CI run.
