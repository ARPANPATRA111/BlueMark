# BlueMark

Classroom attendance in seconds, over Bluetooth Low Energy.

- **Students** open the app and tap **Check in**, or are checked in automatically when attendance opens.
- **Teachers** tap a class, watch names appear, and tap **Done**.
- **Admins** approve teachers, keep the roster, and can reset attendance codes.

It works offline, in English, Español, हिन्दी and العربية, at large text sizes and with screen readers.

## How it works

Each student's phone broadcasts a rotating, anonymous token (a 128-bit service UUID that changes every 30 s), derived from a per-student key. The teacher's phone verifies tokens against the class roster without anything identifying being sent over the air. Details are in [Docs/wireless_communication_technology.md](Docs/wireless_communication_technology.md), and the review and design rationale are in [Docs/review_and_plan.md](Docs/review_and_plan.md).

| Layer | Choice |
|-------|--------|
| UI | Flutter, iOS-style minimal design system (`lib/core/theme`, `lib/core/widgets`) |
| State | Riverpod 2 |
| Local | Hive (offline-first) |
| Cloud | Firebase Auth + Cloud Firestore |
| BLE | In-app native bridge: Kotlin (`android/.../BleBridge.kt`) and Swift (`ios/Runner/AppDelegate.swift`) |

## Quick start

1. Install Flutter (stable) and run `flutter pub get`.
2. **Without Firebase**, the app runs in demo mode: data stays on the device and it uses a public demo key. That's fine for trying the UI, not for real classes.
3. **With Firebase:**
   - Create a Firebase project and enable **Email/Password** sign-in and **Cloud Firestore**.
   - Android: copy `android/app/google-services.example.json` to `android/app/google-services.json` and fill in your values (the file is git-ignored).
   - iOS: add `ios/Runner/GoogleService-Info.plist` (git-ignored).
   - Deploy the security rules and indexes:
     ```sh
     firebase deploy --only firestore:rules,firestore:indexes
     ```
4. Run on **physical devices**. Emulators can't advertise over BLE.

### First-time setup in the app

1. An admin chooses **Create account → Admin** and picks an institution code (for example `GREENFIELD`).
2. Teachers and students sign up with that code. The admin approves teachers in **People** (or **Overview**).
3. When a teacher or admin opens the app, students are activated automatically.

## Permissions

| Platform | Student | Teacher |
|----------|---------|---------|
| Android 12+ | Bluetooth (nearby devices) | Bluetooth (nearby devices); **no location** |
| Android 8–11 | none at runtime | Location permission and Location ON (OS requirement for BLE scans) |
| iOS | Bluetooth | Bluetooth |

iOS students keep BlueMark open while checking in, because iOS hides Bluetooth service data from other phones while an app is in the background.

## Small, battery-friendly builds

```sh
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols   # Play Store
```

- 10 runtime dependencies, with no BLE, notification or image-picker plugins.
- R8 shrinking without blanket `-keep` rules.
- Radios are time-boxed: student check-in ≤ 3 min, teacher scan ≤ 10 min, and the scan pauses in the background.

## Anti-proxy class code

By default the teacher's live screen shows a 4-digit code that changes every 30 s. Students type it once, and it is mixed into their Bluetooth token, so a phone that is merely nearby (carried in for a friend) doesn't count. Teachers can switch it off in **Settings → Require class code**.

## Tests

```sh
flutter test                                   # unit, widget, layout sweep and end-to-end flows
cd firestore-tests && npm install && npm run emulator:test   # security rules (needs Java 21)
flutter test integration_test -d <device>      # live Firebase flow on a phone/emulator
```

- **Protocol:** test vectors shared with the Kotlin implementation, class-code gating, and replay rejection.
- **Flows:** end-to-end student and teacher flows against a simulated BLE radio, covering check-in, code entry, verification, manual add, exclude/undo, save and history.
- **Accessibility:** layout at 200 % text in every language (including RTL), contrast and semantics.
- **Layout sweep:** every screen, sheet and dialog of the real app at 200 % text on a 320 pt phone, in all four languages.
- **Security rules:** 44 emulator tests covering role escalation, roll-number takeover and changes, key access, and receipts. `firestore-tests/live-smoke.mjs` re-runs the key attacks against the deployed project.
- **Integration:** `integration_test/firebase_flow_test.dart` runs sign-up, approval, key provisioning, the session, sync and receipts against live Firebase on a device.
- **Brand:** the Android vector icons and splash are checked against the Flutter painter, so they can't drift apart (see [Docs/brand.md](Docs/brand.md)).

CI (`.github/workflows/ci.yml`) runs all of this, plus a release APK build, on every push.

## License

[MIT](LICENSE)
