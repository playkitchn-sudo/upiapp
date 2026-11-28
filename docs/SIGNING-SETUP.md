# One-time signing key setup (about 5 minutes)

The release APK must be signed with the same key forever, or Android refuses to
install updates over the old version. Keep the key and passwords yourself; never
share them in chat or commit them.

## 1. Create the key (on your computer, needs Java/Android Studio)

```
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias upload
```

Pick a strong password and write it in your password manager. Back up
`upload-keystore.jks` somewhere safe (e.g. Google Drive + USB). If you lose it,
you have to uninstall the app (losing local data) to install a new build.

## 2. Turn it into text for GitHub

- macOS/Linux: `base64 -i upload-keystore.jks | tr -d '\n' > keystore.txt`
- Windows PowerShell: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks")) > keystore.txt`

## 3. Add four repository secrets

GitHub repo → Settings → Secrets and variables → Actions → New repository secret

| Name | Value |
|---|---|
| ANDROID_KEYSTORE_BASE64 | contents of keystore.txt |
| ANDROID_KEYSTORE_PASSWORD | your keystore password |
| ANDROID_KEY_ALIAS | upload |
| ANDROID_KEY_PASSWORD | your key password (same as keystore if you just pressed Enter) |

Then delete keystore.txt.

## 4. Release

Push a tag like `v0.1.0` (or ask Claude to). GitHub Actions builds the signed
APK and attaches it to a Release. On your phone, open the Release page, download
the APK, and allow "Install unknown apps" for your browser the first time.
