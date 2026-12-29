# Update test on an Android emulator
Installs an older signed APK, adds made-up data in it, installs the new APK over it and checks that nothing is lost. Then it walks through the app.
Runs in GitHub Actions (`.github/workflows/emulator.yml`): put `[emulator]` in a commit message that changes a file here, or start it by hand.
It uses APKs that earlier runs built (artifact ids in the workflow), so it never needs the signing key.

- `lib.py` taps, types, reads the screen, copies databases. `app.py` is this app's test: each `step` is one line in the report.
- `setup.sh` starts the phone (Android 14). `sheets.sh` puts the pictures into the job log.
- `fetch.py <owner/repo> <commit> <folder>` waits for a run and gives the report and the pictures.

An emulator can't show: Samsung's own settings and battery rules, the real camera, fingerprint, speed, and whether the copy on a real phone carries another signing key.
