# iOS release (friends' iPhones)

We have no Mac. iOS builds must run on a cloud Mac. Same Flutter code.

## Readiness checklist
| Item | Status |
|---|---|
| Bundle id `com.splitmate.splitmateFlutter` (no `com.example`) | done. Android uses `com.splitmate.splitmate_flutter`; underscores are not allowed on iOS, so the two differ on purpose. |
| Display name "SplitMate" (Info.plist) | done (was "Splitmate Flutter") |
| `NSContactsUsageDescription` (flutter_contacts) | done |
| Other plugin permissions (share_plus, shared_preferences, drift) | none needed |
| Deployment target iOS 13.0 | done. share_plus 13 needs 13.0. flutter_contacts min not confirmed online; if the cloud build complains, raise to 14.0 in `project.pbxproj` (3 places). |
| App icons (all sizes in AppIcon.appiconset) | present. Check they are the SplitMate icon, not the Flutter default. No flutter_launcher_icons config. |
| Inter font | done: bundled by pubspec assets, works on iOS. |
| Podfile | not in repo. Flutter creates it on the first `flutter build ios` on the Mac. Fine. |
| `codemagic.yaml` | written at `splitmate_flutter/codemagic.yaml` (fill in the Apple ID of the app) |
| Apple Developer account, certificates, App Store Connect app | needs user |
| Not tested on a real iPhone | needs user (first TestFlight build) |

## Options compared
| Option | Cost | Pros | Cons |
|---|---|---|---|
| A. Codemagic + TestFlight | $99/yr Apple; Codemagic free 500 Mac min/month | No Mac. Friends install via TestFlight link, apps last 90 days per build. Auto signing. Up to 10,000 testers. | Needs the $99. Test builds need Apple review once (beta review, usually about a day). |
| B. GitHub Actions macOS + fastlane | $99/yr Apple; Actions free minutes (Mac minutes count 10x on private repos) | Same result as A | Much more setup (fastlane match, secrets). Not worth it. |
| C. Borrow a Mac, free Apple ID sideload | $0 | Cheap for 1 or 2 phones | Apps expire after 7 days, phone must be re-plugged, max 3 apps per Apple ID. Bad for many friends. |
| D. Newer options | | Codemagic is also the Flutter-official CI. Apple's EU alt-stores need a paid account too. | Nothing cheaper that works for several friends found. |

## Recommended: A, Codemagic + TestFlight
Cost: $99/year (Apple). Codemagic free tier is enough for a small app.

### Steps (you do)
1. Create an Apple ID with two-factor on (skip if you have one).
2. Enroll in the Apple Developer Program: developer.apple.com/programs, $99/yr, individual. Approval can take 1 to 2 days.
3. In the developer portal, Identifiers: add an App ID with bundle id `com.splitmate.splitmateFlutter`.
4. In App Store Connect, My Apps: New App. Name SplitMate, that bundle id, any SKU. Note the numeric Apple ID (App Information) and put it in `codemagic.yaml` (`APP_STORE_APPLE_ID`).
5. App Store Connect, Users and Access, Integrations, Keys: create an API key (role App Manager). Download the .p8 (once only), note Key ID and Issuer ID.
6. Push the repo to GitHub (private is fine; ask Claude before pushing).
7. Sign up at codemagic.io with GitHub, add the repo, choose "codemagic.yaml" config.
8. Codemagic, Teams, Integrations, App Store Connect: add the key with the name `splitmate_asc`.
9. Codemagic, code signing identities: let it auto-manage (bundle id above), or generate in the workflow settings.
10. Start the build for workflow `ios-testflight`. First build takes about 10 to 15 minutes.
11. App Store Connect, TestFlight: add friends as testers by email (internal needs them as users; external uses a public link and one beta review). Friends install the TestFlight app, then SplitMate.
12. Fill in "Test information" and the export-compliance answer (uses no special encryption: No).

### Notes
- Data is local per phone (drift). Friends' groups will not sync between phones; confirm this is acceptable.
- Re-upload before 90 days; each new build needs a higher build number (the yaml does this).
- iOS UI has not been checked on a device. Expect small fixes (safe area, keyboard).
- Prices change; check codemagic.io/pricing before relying on the free tier.
