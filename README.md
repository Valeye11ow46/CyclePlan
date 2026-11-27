# CyclePlan 0.1 — native iPad prototype
Requires iPadOS 17 or later. Default FTP 300 W. No network or account required inside the app.

## Build from Windows
1. Extract this ZIP. Install Git for Windows and create a private GitHub repository named CyclePlan (empty, no README).
2. Open Git Bash in the extracted CyclePlan folder. Run the following, replacing YOURNAME with your GitHub username:
```
git init -b main
git add .
git commit -m "Initial CyclePlan"
git remote add origin https://github.com/YOURNAME/CyclePlan.git
git push -u origin main
```
If Git requests your identity, configure user.name and user.email first. GitHub authentication may open a browser. Using Git preserves the hidden .github workflow folder.
3. On GitHub open Actions > Build CyclePlan IPA. The push triggers a build; alternatively select Run workflow. Check the build log if it fails.
4. Download CyclePlan-IPA from the successful run's Artifacts section and extract the downloaded ZIP to obtain CyclePlan.ipa. A generated Xcode project is also available as an artifact. The project specification is project.yml (XcodeGen).
5. Install AltServer Classic on Windows using https://altstore.io/ and follow its Windows setup instructions. Install AltStore Classic onto your connected iPad. Enable Developer Mode if prompted. Transfer the IPA to Files on the iPad, then open AltStore > My Apps > + and choose it. AltStore handles signing. Refresh before the free signing period expires (normally seven days).

## Scope and limitations
This is an uncompiled prototype, not a verified IPA. Swift syntax was parsed on Linux; SwiftUI type checking, device installation and behavior need macOS CI and iPad testing. No app icon asset is supplied. Calendar is weekly; reschedule via the date picker, not drag and drop. Fitness uses exponential 42/7 day averages initialized at zero; planned TSS uses fourth-power interval estimates, not rolling normalized power. Imported stress uses average power and is editable. Basic FIT parser supports common record/session fields, not all FIT variants, compressed timestamp reconstruction or CRC validation. XML imports support common TCX/GPX timestamps and power tags. Power records assume evenly spaced samples and are approximate when recordings have gaps. No GPS maps, distance analytics, cloud sync, automatic Garmin/Strava sync or backups. Data is stored locally as JSON. Test with copies of activity files. ZWO export uses steady-state steps. Race events support A/B/C priorities. Appearance supports system/light/dark.
