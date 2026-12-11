# No-organization state

## Decision
A signed-in user with a profile but no selected org is no longer forced into onboarding.

- `SessionPhaseReducer` returns `.noOrganization(userId:)` (key `noOrg:<uid>`) instead of `.needsOrgSetup(.chooseVertical)`.
- `AppCoordinator.apply` maps it to the normal `.home` tab shell, with no sync or periodic sync.
- Home, Bills and Customers show `NoOrganizationView` ("No organization available" + "Create organization").
- "Create organization" opens `OnboardingCoordinator(root: .chooseVertical)` in a full-screen cover. When the org is created the phase becomes `.ready`, the tabs are rebuilt and the cover goes away.
- More hides the Sell/Stock/Money/People groups, Switch staff and Admin; Settings hides the Shop section. Settings → Account → Logout stays reachable.
- The New bill button is hidden without an org.

## Skip during setup
- Choose vertical, Your shop and Pick a look each show "Skip for now" (`SkipSetupButton`, id `onboarding.skip`).
- First-time user (`.needsProfile`): `AppCoordinator.skipOrgSetup()` creates an org-less profile (`createProfile(... organization: nil)`); the session listener then moves to `.noOrganization` and Home.
- User who already has a profile (setup opened from the empty state): Skip closes the cover via `OnboardingCoordinator.onDismiss`.
- No local flag is stored: the org-less profile doc is the record, so relaunch lands on Home.

## Unchanged
`.needsProfile`, and an org whose setup is incomplete (`setupCompletedAt == nil`), still go through onboarding.

## Open items
- Nil-org reads in `AppSession` (store key `apoorva.store.none`) and the repositories return empty or no-op results; not audited further.
- No UI test yet (iOS scenario plus Maestro twin are required by `scripts/check-ui-test-parity.sh`).
