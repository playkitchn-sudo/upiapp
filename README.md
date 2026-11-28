# UPI Spend Tracker

Personal Android app that sits in front of PhonePe and BHIM. Every payment
starts here: scan the QR, see balance and budget left, pick a category, then
the app hands the payment to the UPI app and records the result. The app never
moves money itself.

- Flutter **3.50.1** stable (pinned in `.fvmrc`), Dart 3.14
- Android only. `applicationId` = `com.afsal.upispendtracker` (do not change)
- Permissions: camera only. No internet, SMS, contacts or location in release builds.

## Current build: handoff test

This first build answers the spec's "Test these first" questions before the
rest of the app is built. It scans a UPI QR (or takes a typed UPI ID), opens
PhonePe or BHIM pinned by package, and logs exactly what comes back.

### Test steps (use ₹1 amounts)

1. Install the APK and open **UPI Spend Tracker**. Tap the centre **Scan** button and allow the camera.
2. **Merchant QR, PhonePe**: tap **Scan**, scan a shop's QR, enter ₹1, tap *Pay with PhonePe*,
   finish with your PIN. On return, answer *Did money actually leave your account?*
3. Repeat step 2 with **BHIM**.
4. **Personal UPI ID**: type a friend's or your own second UPI ID in
   *Pay to UPI ID* on the home screen, pay ₹1 via PhonePe, then via BHIM. Note any warning or
   refusal the UPI app shows.
5. **Cancel and failure**: start a payment and press back inside the UPI app
   without paying. Then try one with a wrong PIN.
6. **Fixed-amount QR**: scan a QR that already has an amount (e.g. a dynamic
   QR from a shop's billing screen, or generate one with your own UPI ID in
   PhonePe's *Receive money* with an amount). The amount field must be locked.
7. **Killed app**: start a payment, then swipe this app away from recents
   before returning. Reopen it: it must ask *Did the payment go through?*
8. Open **History** (bottom left), tap the copy icon and paste the log into the project thread.

## Layout

- `lib/upi/` UPI link parsing/building (amounts in integer paise), result
  interpretation, and the platform channel.
- `android/app/src/main/kotlin/.../MainActivity.kt` launches the UPI app with
  `startActivityForResult` and returns all result extras.
- `lib/spike/` the handoff test screens. Replaced by the v1 screens later.

## Develop

```
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
