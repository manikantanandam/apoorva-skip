# ApoorvaAdminCore

Logic for the macOS-only admin console (`docs/decisions/admin-app.md`). macOS 14+ only, no Skip plugin.

## Depends on
- `ApoorvaModels` (`AppUser`, `AppUserRole`)
- `ApoorvaServices` (`FirestoreStoring` and the Firebase services, reused as-is)
- `ManiLogger`

## Layout
- `Environment/AdminEnvironment.swift` — production / staging / emulator, and whether writes need strict confirmation.
- `Access/AdminAccessPolicy.swift` — client-side `super_admin` gate (rules in `firebase/firestore.rules` enforce it).

Phases 2+ add org/user management, the data browser, the migration engine and reports here.
