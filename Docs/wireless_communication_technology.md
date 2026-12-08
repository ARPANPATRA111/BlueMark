# Wireless Communication Technology in BlueMark

## 1) Problem Statement

Manual attendance is slow, error-prone, and easy to manipulate when done with paper sheets, QR screenshots, or one-time codes.

What this app is trying to achieve:

- Mark classroom attendance automatically with minimal friction.
- Avoid long queues and repeated manual entry.
- Work even when internet is unstable.
- Keep attendance data tenant-scoped and role-controlled.
- Give both teacher and student live visibility of attendance state.

In simple terms:

- Student phone says "I am here" over short-range wireless.
- Teacher phone listens and collects nearby student identities.
- Teacher confirms and saves.
- Data syncs safely to cloud and appears in student timeline.

---

## 2) Why BLE Is Used (Wireless Choice)

The app uses Bluetooth Low Energy (BLE) as the primary wireless channel because it is:

- Available on almost all phones.
- Low power compared to classic Bluetooth.
- Suitable for short-range presence detection in classrooms.
- Fast enough for repeated scan/advertise cycles.

The app does not rely on phone-to-phone pairing. It uses BLE advertisement packets, which are lightweight broadcast frames.

---

## 3) End-to-End Application Architecture

### 3.1 Student Side

- Signs up once (name, institution code, roll number); there is no second form.
- Taps **Check in**, or is checked in automatically when attendance opens.
- Broadcasts a rotating token for at most 3 minutes through the native bridge.
- Sees "You're present" the moment the teacher saves.

### 3.2 Teacher Side

- Manages their own classes; taps one to start.
- Scans BLE broadcasts in real time; verified names appear and stay.
- Excludes (with undo) or adds from the roster, then taps **Done**.
- Saves instantly offline; sync and session close happen in the background.

### 3.3 Admin and Tenant Layer

- Tenant-scoped user and class management.
- Role-based access model (`admin`, `teacher`, `student`).
- Firestore rules + indexes support multi-tenant boundaries.

### 3.4 Local + Cloud Data Strategy

- Local first: Hive is used for profile, sessions, directory, and attendance buffer.
- Cloud sync: Firestore + Firebase Auth.
- If network is unavailable, attendance is still saved locally and retried later.

---

## 4) BLE Protocol Design (v2 — rotating ephemeral IDs)

> v1 (`BAT:<ROLL>|<SLOT>|<SIG>` in manufacturer data) was retired. It could not
> work on iOS, because iOS cannot advertise manufacturer data. It did not fit in a legacy advert
> for longer roll numbers, and it fell back to accepting unsigned packets.
> See `Docs/review_and_plan.md` §2.1.

## 4.1 Packet

One 128-bit **service UUID**, which both iOS and Android can advertise:

```text
B1 4D 02 ‖ EID (13 bytes)          → 3 (flags) + 18 = 21 of 31 advert bytes
└magic┘ └version
```

## 4.2 Derivation

```text
tenantKey  : 32 random bytes per institution (Firestore, staff-only)
studentKey = HMAC-SHA256(tenantKey,  "BM2/student/" + ROLL)
slot       = floor(unixMillis / 30 000)
EID        = HMAC-SHA256(studentKey, "BM2/eid/" + uint32_be(slot) [+ classCode])[0..13]
```

### Class code (anti-proxy)

Bluetooth only proves that a *phone* is in range, not that its owner is. Someone could carry a friend's phone, or relay the signal. When the teacher requires a class code (the default):

- The teacher's screen shows a 4-digit code that changes every 30 s:
  `code = HMAC-SHA256(sessionSecret, "BM2/code/" + uint32_be(slot)) mod 10000`.
  The `sessionSecret` is 16 random bytes that never leave the teacher's phone.
- The student types it, and it is mixed into every token the phone broadcasts.
- The teacher accepts only tokens bound to one of the last 3 codes (about 90 s to read and type).
  A phone that is merely nearby, or a token relayed from elsewhere without the current code, is rejected.
- The session document carries `requiresCode`, so student apps know to ask.

### "Teacher sees you"

Every 4 s the teacher's phone writes `active_sessions/{id}/seen/{ROLL}` for newly detected students. The student's phone listens to its own marker and **switches the radio off immediately**, without waiting for the teacher to tap Done. If a student isn't detected within 45 s while using a code, the app suggests re-checking the code.

- The advert contains **no roll number**, and the token changes every 30 s, so a student can't be tracked.
- Students hold only their **own** `studentKey`, so one student can't forge another's token.
- Tokens older or newer than ±1 slot are rejected, which limits the replay window to about 90 s.
- Identical implementations exist in Dart (`lib/services/ble_protocol.dart`),
  Kotlin (`BlueMarkToken.kt`) and Swift (`AppDelegate.swift`), pinned by shared
  test vectors in `test/services/ble_protocol_test.dart`.

## 4.3 Verification (teacher)

1. The scanner hears a service UUID with the `B1 4D 02` prefix. On Android this is filtered in
   the Bluetooth controller with a UUID mask, so the app is only woken for BlueMark packets.
2. Native code coalesces packets into one batch per 500 ms (max RSSI per token).
3. `EidResolver` looks the token up in a precomputed `EID → roll` table for the
   roster across slots `now-1 … now+1`.
4. Valid students are added once and **stay present** (sticky). Unknown tokens
   are only counted, as "not recognised nearby".

## 4.4 Key distribution (no backend)

| Path | Read | Write |
|------|------|-------|
| `tenants/{t}/secure/ble` | teacher, admin | created on first use by staff; rotated by admin |
| `tenants/{t}/ble_keys/{ROLL}` | that student (only once their roster entry is linked to their account), staff | staff (auto-provisioned on every roster sync) |

Students cache their key in Hive, so check-in works offline afterwards.

## 4.5 Native bridge

Method channel `bluemark/ble` and event channel `bluemark/ble/events`:

- `startAdvertising{studentKey, slotSeconds, durationSeconds}` starts a time-boxed broadcast. Android runs it as a
  short foreground service; iOS uses `CBPeripheralManager`. Rotation happens natively.
- `stopAdvertising`, `startScan{lowLatency}`, `stopScan`, `getState`, `requestEnable`.
- Events: `{type: state, …}` and `{type: scan, tokens: [Uint8List], rssi: [int]}`.

---

## 5) Detailed Runtime Flow

## 5.1 Student check-in

1. The app watches `active_sessions`. When a class opens attendance and the app
   is on screen, it checks in automatically; otherwise the student taps **Check in**.
2. Permissions: Android 12+ asks for Bluetooth Advertise/Connect only (no location). Android ≤ 11 needs nothing at
   runtime, and iOS shows its own prompt.
3. The phone broadcasts for **at most 3 minutes**, and stops as soon as the student's
   attendance receipt arrives. Android also posts a short "You're marked present" notice.

## 5.2 Teacher session

1. Tap a class. The app loads the key and roster (from cache if offline), provisions
   keys for new students, and marks the session open.
2. The scan runs in low-latency mode only while the screen is visible. It pauses in the
   background and auto-pauses after 10 minutes.
3. Tap a name to exclude it (with undo); **Add** picks from the roster.
4. **Done** saves locally and returns immediately; upload happens in the background.

## 5.3 Save and sync

1. The record is saved to Hive with audit entries for exclusions and manual adds.
2. Sync is single-flight and time-boxed (20 s per record), and retries on connectivity.
3. The upload writes the record, per-student receipts and `lastAttendance*` fields,
   then closes the session.

---

## 6) Reliability & Battery

- **Hardware filtering** (Android `ScanFilter` with a UUID mask) and **native batching**:
  Dart handles about two events per second instead of one per packet.
- **Sticky presence**: brief radio dropouts never remove a verified student.
- **Time-boxed radios**: student ≤ 3 min per check-in; teacher scan ≤ 10 min,
  only while visible.
- **Range presets** (Near / Classroom / Large hall → −70 / −85 / −98 dBm)
  replace raw RSSI tuning.

Platform constraints:

- Android 12+: `BLUETOOTH_SCAN` is declared `neverForLocation`, so neither GPS nor location permission is needed.
- Android ≤ 11: teachers still need location permission and Location Services ON to scan.
- iOS: service UUIDs move to an "overflow" area in the background, where other
  phones can't see them. iOS students keep BlueMark open for the few seconds a
  check-in takes, and the app says so.

---

## 7) Security Model

Controls in place:

- Rotating, per-student HMAC tokens. No unsigned fallback.
- Random 32-byte institution key, rotatable by admins ("Reset attendance codes").
- Firestore rules: no self-assigned roles; an admin can only be created with a new
  institution. A roll number typed at sign-up grants nothing until the roster entry is
  linked to that account, and an entry already linked to someone else can't be claimed.
  Roll numbers can't be edited afterwards. All of this is covered by 44 emulator tests in `firestore-tests/`.
- Rotating class code mixed into tokens (see above), on by default.
- `allowBackup=false` on Android so cached keys don't move to other devices.

Known limits (next steps):

- A friend physically in class can still type the code on an absent student's phone.
  Closing that needs device binding plus attestation (Play Integrity / DeviceCheck) or a
  biometric check, which require a backend.
- Whoever signs up first with a roll number links it. Admins can pre-add rosters,
  and unlink or deactivate a wrong account.
- No server-issued nonce yet (needs a backend function).

---

## 8) Cloud and Collection-Level Data View

Main Firestore paths (tenant-scoped):

- `users/{uid}`
- `tenants/{tenantId}/students/{roll}`
- `tenants/{tenantId}/attendance/{recordId}`
- `tenants/{tenantId}/attendance_receipts/{receiptId}`
- `tenants/{tenantId}/active_sessions/{classId}`

Data lifecycle:

- Local create first.
- Cloud sync second.
- Student timeline stream consumes receipt records.

---

## 9) Product Progress Status

## 9.1 Implemented and Working

- BLE protocol v2 (rotating per-student tokens) on Android and iOS.
- Native advertise/scan bridge with hardware filtering; no BLE plugin.
- Session creation, duplicate-warning flow, and close-session flow.
- Manual override support in teacher review sheet.
- Offline-first attendance buffer with later sync.
- Real-time student status/timeline updates.
- Multi-tenant role-aware Firebase structure.

## 9.2 Partially Implemented / Operationally Sensitive

- Key rotation is one tap for admins; phones pick up new codes when online.
- BLE reliability depends on OEM battery/location policies.
- Cloud sync retries exist, but failure observability can be improved.

## 9.3 Next Progress Milestones

- Enterprise identity and stronger auth controls.
- Nonce-based attendance handshake.
- Better admin observability and analytics.
- Broader hardware-matrix reliability testing.

---

## 10) Practical Deployment Guidance

For stable classroom operation:

- Use physical devices (not emulators).
- Keep Bluetooth ON on both student and teacher devices.
- Android 11 and older teacher phones need Location Services ON to scan.
- Disable aggressive battery restrictions for this app.
- Test with real classroom density before institution-wide rollout.

---

## 11) Credential Safety Incident Handling (Current)

A Firebase Android config file (`google-services.json`) was exposed previously in a public commit.

Remediation direction in repository:

- Track-safe template is provided at `android/app/google-services.example.json`.
- Real `android/app/google-services.json` is now intended to be local-only.
- Git ignore rules were hardened to block this and related credential files.

Operational reminder:

- Any leaked API/service credential must be rotated or revoked in Google Cloud/Firebase Console.
- History rewrite and force-push are required to remove leaked artifacts from public commit history.

---

## 12) Quick Glossary

- BLE: Bluetooth Low Energy, short-range low-power wireless.
- RSSI: Signal strength indicator used for proximity filtering.
- Service UUID: 128-bit identifier in the advert; carries the rotating token.
- EID: Ephemeral ID, the 13-byte rotating part of the token.
- Slot: 30-second time window used to derive tokens.
- Tenant: Institution-level data partition.
- Receipt: Student-facing attendance record generated during sync.
