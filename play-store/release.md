# FolderPort release guide

## Android App Bundle on Windows

Use Java 17 or newer, Flutter 3.38 or newer, and Android SDK Platform 36. Open a Windows-local checkout or extract the source to a local Windows directory for the release build. Keep the current application ID, `dev.yasithbuddhima.folderport`, when creating the Play listing because Play uses it to identify future updates.

1. Generate an upload key with the JDK’s `keytool`. Choose passwords at the prompts and back up the keystore in a private location.

   ```powershell
   keytool -genkeypair -v -keystore "$env:USERPROFILE/.android/folderport-upload.jks" -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Copy `android/key.properties.example` to `android/key.properties` and fill in your actual values. Use forward slashes in the Windows keystore path.
3. Resolve packages, check the source, and build the release bundle in the project directory.

   ```powershell
   flutter pub get
   flutter analyze
   flutter build appbundle --release
   jarsigner -verify build/app/outputs/bundle/release/app-release.aab
   ```

4. Verify that `jarsigner` reports a signed, verified archive and that it uses your upload certificate. Upload the bundle to Play Console and enroll in Play App Signing. [Flutter release signing](https://docs.flutter.dev/deployment/android), [Google Play target API requirements](https://developer.android.com/google/play/requirements/target-sdk)
5. Check the Play Console App Bundle Explorer’s 16 KB page-size compatibility report and test on a compatible Android environment. [Android 16 KB compatibility](https://developer.android.com/guide/practices/page-sizes)

## Store submission

1. Publish the [privacy policy](../docs/privacy-policy.md) at a public HTTPS address. If using GitHub Pages, set the source to `main` and `/docs`, then use the deployed `/privacy-policy.html` URL.
2. Add the [store listing](listing-en-US.md), public support email, icon, feature graphic, and at least two actual Android screenshots. Use a demo SFTP server and hide credentials. [Google Play asset requirements](https://support.google.com/googleplay/android-developer/answer/9866151)
3. Complete [App content and Data safety](app-content.md). Put the dedicated SFTP review credentials in the private App access form.
4. Test on an internal track. Verify onboarding, password and SSH key auth, a changed host fingerprint, automatic reopening, opening and saving from Android’s file picker, uploads to a writable folder, duplicate upload names, sharing, and forgetting a server.
5. If the personal Play developer account was created after November 13, 2023, run a closed test with at least 12 testers opted in continuously for 14 days before applying for production access. [Google Play testing requirement](https://support.google.com/googleplay/android-developer/answer/14151465)
6. Submit the tested release for review. Increment the build number in `pubspec.yaml` for every subsequent upload.
