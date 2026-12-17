# Gur Dalali App (Flutter)

Offline-first Android + Windows Flutter starter app for gur (jaggery) bag brokerage.

## Included
- Add gur deals with date, buyer, seller, bag count, weight per bag and rate per quintal.
- Deal value = (bags × kg per bag ÷ 100) × rate per quintal.
- Brokerage = ₹0.70 per bag from buyer + ₹0.70 per bag from seller.
- Separate buyer/seller received-payment fields and outstanding balance.
- Local SQLite storage; no GST.
- Current-month PDF report with print dialog; share PDF to WhatsApp or other apps.
- Hindi/English toggle.

Broker name: ASHISH PALIWAL.

## Build Android APK
Install Flutter SDK and Android Studio. First generate the native platform folders, then fetch packages:
```bash
flutter create --platforms=android,windows .
flutter pub get
flutter doctor
flutter build apk --release
```
APK output:
`build/app/outputs/flutter-apk/app-release.apk`

## Run on Windows
Enable Windows desktop in Flutter, then:
```bash
flutter config --enable-windows-desktop
flutter create --platforms=windows .
flutter pub get
flutter run -d windows
```
For Windows desktop SQLite, the Windows build may require the standard `sqflite_common_ffi` setup; Android is the primary configured target in this starter.

## Important
This is a starter version. Test calculations and PDF output with sample deals before using it for business records. Keep regular backups of your device data.


## Build APK using only an Android phone (GitHub Actions)

1. Sign in to GitHub using your Gmail address at https://github.com (create a free account if needed).
2. Create a new repository named `gur-dalali` and set it to Public or Private.
3. In the repository, choose **Add file → Upload files** and upload the contents of this ZIP (including the hidden `.github/workflows/build-apk.yml` folder). If your phone's file picker hides dot-folders, create the workflow file in GitHub using **Add file → Create new file** with path `.github/workflows/build-apk.yml`, then paste the workflow contents from this project.
4. Commit the files to the `main` branch. The workflow should start automatically. If it does not, open **Actions → Build GUR DALALI APK → Run workflow**.
5. When the run is green, open that run, scroll to **Artifacts**, and download `gur-dalali-release-apk`. Extract the ZIP to get `app-release.apk`.
6. Tap the APK on your phone to install. Android may ask you to allow installation from that browser/file manager.

This cloud build requires a GitHub account and internet. Do not share your Gmail password or GitHub login details with anyone.


## Added: Single Party Ledger
Open the Party Ledger button on the home screen to view each buyer/seller party separately. Tap a party to see its deal-wise brokerage charged, amount received, and outstanding balance. Each deal is attributed to the buyer and seller separately at ₹0.70 per bag.
