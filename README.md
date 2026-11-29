# Pause (UPI Spend Tracker)

Personal Android app that sits in front of PhonePe and BHIM. Every payment
starts here: scan the QR, see the balance, pick a type and category, then the
app hands the payment to the UPI app and records the result. The app never
moves money itself, and nothing leaves the phone: there is no server.

- Flutter **3.50.1** stable (pinned in `.fvmrc`), Dart 3.14
- Android only, minSdk 24. `applicationId` = `com.afsal.upispendtracker` (do not change)
- Permissions: camera, and READ_SMS for bank alerts. Build the Play Store
  version with `-Ppause.sms=false` to leave SMS out entirely.

## Security

- All data lives in one SQLCipher-encrypted database. Its 256-bit key is made
  on the phone and kept in Android Keystore-backed storage.
- Android backup and device transfer are off, and screenshots and the
  recent-apps preview are blocked (FLAG_SECURE).
- Backup files (`lib/backup/backup.dart`) are AES-256-GCM, with the key from a
  backup password via Argon2id. Not yet reachable from a screen.
- Bank SMS are read on the phone only, from the time of setup onwards.

## v1 test steps (use ₹1 amounts)

1. Install the APK, open **Pause**, and go through setup: name, bank balance
   (turn on *Read bank SMS* to fill it from your last bank alert), budget, fixed costs.
2. **Scan & pay**: tap the centre button, scan a shop QR, enter ₹1, pick a
   category, tap Pay. The balance should roll down, then PhonePe opens.
   Finish with your PIN. Back in Pause, Home shows the new balance.
3. Pay a ₹1 to the same shop again: the type and category should already be picked.
4. **Pay UPI ID** with a friend's UPI ID, as Lent. It should appear under **Owes me**.
5. **Cancel**: start a payment and press back inside PhonePe. The balance rolls back and nothing is recorded.
6. **Killed app**: start a payment, swipe Pause away from recents, then reopen it. It asks *Did the payment go through?*
7. **Bank SMS**: after a payment, the bank alert should not count it twice.
   Pay someone from PhonePe directly: when you reopen Pause it should appear in History.
8. **History**: search, expand a row, change its category with the pencil.
9. **Insights**, **Add money**, **Correct**, **Invested**, **Fixed**: check the numbers add up.

## Layout

- `lib/upi/` UPI link parsing/building (amounts in integer paise), result interpretation, platform channel.
- `lib/data/` models and the encrypted database. `lib/state/app_state.dart` all app rules.
- `lib/logic/stats.dart` month totals, habits, insights. `lib/sms/` bank SMS parser and channel.
- `lib/ui/` screens. `lib/theme/tokens.dart` colours and type.
- `android/app/src/main/kotlin/.../MainActivity.kt` UPI handoff, SMS inbox reading, FLAG_SECURE.

## Develop

```
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
