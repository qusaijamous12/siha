# Saha

Saha is a bilingual Flutter app for managing health records, daily reminders, and doctor visits on Android and iOS.

## Test with Firebase locally

Install Flutter, the Firebase CLI, Node.js 20 or later, and Java for the Firestore emulator. Start the emulators from the repository root.

```sh
flutter pub get
firebase emulators:start --only auth,firestore --project demo-saha
```

In another terminal, create the local doctor account and launch the app.

```sh
node tool/firebase_emulator.mjs seed-doctor
flutter run --dart-define=FIREBASE_EMULATOR=true
```

| Account | How to sign in | Role |
| --- | --- | --- |
| Patient | Select **Create account** and enter a fresh email and password. | `user` |
| Test doctor | Use `doctor@saha.test` and `SahaDoctorTest123!` after running the seed command. | `doctor` |

The app reaches the emulators at `127.0.0.1` from the iOS simulator and `10.0.2.2` from the standard Android emulator. Set `--dart-define=FIREBASE_EMULATOR_HOST=<host>` to override the address. Emulator mode is available in debug builds. The seed command only connects to the local `demo-saha` emulators. It is safe to rerun after an emulator restart.

## Patient and doctor workflows

- **My health** saves medicines, reminders, tracked conditions, and check-in history in the patient's own Firestore account. **Home** shows daily progress, in-app reminders while the app is open, and the next appointment.
- **Doctors** lists provisioned doctors and shows their bookable times in the device's time zone. Booking reserves the slot for one patient. Either participant can cancel a future appointment, which releases the slot.
- **Messages** lets patients start a conversation and doctors reply from their workspace. Conversations appear in the inbox after the first message. The conversation screen displays the latest 100 messages.
- **Doctor workspace** gives doctors access to their appointments and conversations. Medicines and check-ins remain private to the patient.
- **Explore the demo** opens the original sample experience. Demo medicines, appointments, and messages stay in memory. Sample check-in history is stored on the device. Accounts previously created in the frontend-only version are device-local and do not carry over to Firebase.

**Health check-in** opens for patients after sign-in and when the app returns from the background. Select diabetes, high blood pressure, or both. The app compares each measurement with the last reading of its kind. Blood sugar comparisons use the same meal timing.

**Condition trends** (under **My health**) charts the most recent 30 entries per series. Blood sugar has separate before- and after-meal series, and blood pressure shows systolic and diastolic values. The demo flags changes of at least 30 mg/dL for glucose, 20 mmHg systolic or 10 mmHg diastolic for pressure. These are demo thresholds for highlighting changes to review. The check-in shows general reference ranges and different guidance for high and severely high readings. For non-urgent high readings, it includes hydration guidance for blood sugar and remeasurement and low-salt food guidance for blood pressure. See [CDC blood sugar guidance](https://www.cdc.gov/diabetes/treatment/index.html), [AHA home pressure monitoring](https://www.heart.org/en/health-topics/high-blood-pressure/understanding-blood-pressure-readings/monitoring-your-blood-pressure-at-home), and [AHA guidance on salt](https://www.heart.org/en/health-topics/high-blood-pressure/changes-you-can-make-to-manage-high-blood-pressure/shaking-the-salt-habit-to-lower-high-blood-pressure).

## Connect to the configured Firebase project

The app uses the Android and iOS configuration for `siha-9ff08` when launched without the emulator flag. In that project, enable **Email/Password** in Authentication and create the default Cloud Firestore database. Deploy the repository's rules to the intended project.

```sh
firebase deploy --only firestore:rules --project siha-9ff08
flutter run
```

Public registration can create only an `accounts/{uid}` document with role `user`. The rules prevent clients from changing roles. The `siha_admin` dashboard uses a separate Firebase Auth session to create a doctor’s identity, then writes the doctor account and directory entry together using the administrator session. These writes require the `admin` custom claim and proof from the new identity. Supported specialties are `family`, `cardiology`, `dermatology`, and `physiotherapy`. [Firebase Authentication setup](https://firebase.google.com/docs/auth/flutter/start) · [Cloud Firestore setup](https://firebase.google.com/docs/firestore/quickstart?platform=flutter)

## Run the admin dashboard

From this project, install the dependencies for admin bootstrap and start the Auth and Firestore emulators. Keep the emulator terminal open.

```sh
npm --prefix functions ci
firebase emulators:start --only auth,firestore --project demo-saha
```

In a second terminal in this project, run `node functions/bootstrap-admin.js --local` to create the local admin sign-in. Open the separate `siha_admin` project and run `flutter run -d chrome --dart-define=FIREBASE_EMULATOR=true`. Use **Create doctor** in the dashboard, then sign in with the new doctor's credentials in the mobile app. Use `node tool/firebase_emulator.mjs spark-smoke` to verify the administrative permissions and provisioning flow.

## Verify

Run the Flutter analyzer and widget tests. With the local emulators already running and the doctor seeded, run the backend smoke test and the mobile integration test.

```sh
flutter analyze
flutter test
node tool/firebase_emulator.mjs smoke
flutter test integration_test/firebase_flow_test.dart -d <device-id> --dart-define=FIREBASE_EMULATOR=true
```

The check-in labels use general adult references and are for a demo with fictional readings. See [CDC blood sugar targets](https://www.cdc.gov/diabetes/treatment/index.html), [CDC guidance on low blood sugar](https://www.cdc.gov/diabetes/treatment/treatment-low-blood-sugar-hypoglycemia.html), [CDC guidance on diabetic ketoacidosis](https://www.cdc.gov/diabetes/about/diabetic-ketoacidosis.html), [AHA blood pressure categories](https://www.heart.org/en/health-topics/high-blood-pressure/understanding-blood-pressure-readings), and [AHA guidance on low blood pressure](https://www.heart.org/en/health-topics/high-blood-pressure/the-facts-about-high-blood-pressure/low-blood-pressure-when-blood-pressure-is-too-low).

## Illustration

The built-in image generator created `assets/images/care-heart.png` with the following prompt.

> Use case: illustration-story. Asset: transparent cutout for the right side of a premium bilingual health app card. Render a single cohesive small sculptural still life: an ivory heart with a small deep-green embossed ECG pulse, supported by a polished pale jade rounded plinth with one tiny pale chartreuse medical plus floating nearby. The objects feel like soft matte ceramic with subtle satin highlights, light from upper left. Three-quarter front view, clean modern healthcare product illustration, calm, simple, uncluttered. Center the whole cluster in a square canvas, large enough to read at 120 pixels, isolated on a truly transparent alpha background, very modest contact shadow. No people, letters, numbers, watermark, text, or opaque floor.
