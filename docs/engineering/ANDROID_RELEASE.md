# Android release build

Sign the app with your own key before anyone installs it. Without `android/key.properties`, release builds are debug-signed: do not share those.

## 1. Create the keystore (once)

Keep it outside the repo. `keytool` ships with the JDK and asks for the password itself. PowerShell:

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\keys"
keytool -genkeypair -v -keystore "$env:USERPROFILE\keys\splitmate-upload.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

**Back up the keystore file and its password somewhere safe.** If either is lost, the installed app can no longer be updated.

## 2. Add `splitmate_flutter/android/key.properties`

Git ignores it. Use forward slashes in `storeFile`, also on Windows.

```properties
storeFile=C:/Users/<you>/keys/splitmate-upload.jks
storePassword=<store password>
keyAlias=upload
keyPassword=<key password>
```

## 3. Build (in `splitmate_flutter/`)

```powershell
flutter build apk --release --dart-define-from-file=supabase.env.json
```

Sync is off without `--dart-define-from-file`. The APK is in `build/app/outputs/flutter-apk/`.

To check which key is used, run `./gradlew signingReport` in `android/`: the `release` variant must not show the debug keystore.

## Phones that already have a debug-signed build

Android will not install the release-signed build over it. On that phone: sign in and sync (or export), uninstall once, then install the new build. Uninstalling deletes the data on the phone. Only sync brings it back; a CSV/PDF export cannot be imported.

## Test on your own phone

Connect the Samsung by USB, then in `splitmate_flutter/`:

```powershell
flutter pub get
flutter run --release --dart-define-from-file=supabase.env.json
```

This builds, installs and opens the app. It works without your own signing key. An older SplitMate on the phone keeps its data, so old sample groups stay; the empty start shows only on a fresh install. `supabase.env.json` is not in git: keep a private copy.
