# Google sign-in

## How it works
- iOS: native account sheet (`GoogleSignIn-iOS`, `AuthService.swift` `FirebaseAuthBackend.signInWithGoogle`), then `GoogleAuthProvider.credential` into Firebase Auth. The client ID is read from the active `FirebaseApp`, so the debug/production plist choice drives it.
- Android: Firebase's `OAuthProvider("google.com")` with `prompt=select_account`.
- A dismissed sheet throws `AuthServiceError.cancelled`; the view model shows nothing for it.
- `logout` also calls `GIDSignIn.signOut()` so the next sign-in shows the chooser.
- Flag `auth.google` now defaults to on in code (`AuthConfig.defaultValue`), so production works before Remote Config is deployed there.

## Environments (lessons from apoorva-gym-maintenance PRs #3, #5, #6)
- Debug and production share bundle ID / package `com.apoorva.app`. Both iOS plists and `google-services.json` must be registered for that same ID, or Google's redirect fails silently on a blank page.
- `Info.plist` lists the `REVERSED_CLIENT_ID` of both plists as URL schemes.
- Android production needs the release keystore SHA-1 (and the CI APK signing SHA-1) on the Firebase Android app, then a re-downloaded `google-services.json` (update `GOOGLE_SERVICE_JSON_PRODUCTION_B64`; the debug-Firebase CI APK reads `GOOGLE_SERVICE_JSON_DEBUG_B64`).
- Android has no runtime environment switch: one `google-services.json` per build.
- Android release fix: `android-apk.yml` used to generate a new debug keystore on every run, so each APK had a different SHA-1 and Google sign-in failed. It now restores a fixed keystore from secrets (`ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` for release; `ANDROID_DEBUG_KEYSTORE_B64` for the debug-Firebase CI APK) and logs the SHA-1. The SHA-1 of the keystore that signs a build must be on the Firebase Android app for that build's `google-services.json`.
- `proguard-rules.pro` keeps `com.google.firebase.auth.**` and `com.google.android.gms.auth.**` since release builds use R8.
- Play App Signing: if the AAB goes to Google Play, also add the Play Console "App signing key" SHA-1.

## Firebase console checklist (debug and production projects)
- Authentication > Sign-in method: Google enabled, support email set.
- iOS app `com.apoorva.app`; Android app `com.apoorva.app` with debug, release and CI SHA-1s.
- Plists contain `CLIENT_ID` / `REVERSED_CLIENT_ID` (checked: both do).

## Not done
- Sign in with Apple (App Store requires it when Google is offered on iOS; flag `auth.apple` stays off).
- Closed registrations (`auth.registrations_open` off): a first-time Google account is signed out right after sign-in (`AuthFlowViewModel.signInWithGoogle`), so the Firebase account may still exist; returning users are unaffected.
- Same-email collisions show a message to use the password; no automatic linking.
