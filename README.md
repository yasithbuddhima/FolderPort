# FolderPort

FolderPort is an Android app for browsing files on an SFTP server. Connect once, then open the app to go straight to your starting folder.

## What you can do

- Browse, search, and sort files in a dark list or grid view.
- Open files in Android apps, save a local copy, or share a copy.
- Upload one or more files to the current server folder. Files with an existing name are skipped.
- Connect with a password or SSH private key. FolderPort saves the connection on your device and checks the server’s SSH fingerprint when it reconnects.

## Connect to your server

You’ll need an existing SFTP server, its address and port, and a username with a password or SSH private key.

1. Open FolderPort and tap **Set up server**.
2. Enter the server address, port, and sign-in details. SFTP commonly uses port `22`. Leave **Starting folder** empty to open the server account’s home folder.
3. Tap **Connect**. Compare the fingerprint with the one from your server administrator before trusting it.
4. Tap a file to open it. Use its menu to **Save a copy** or **Share**, or tap **Upload** to add files to the current folder.

## Build from source

Install [Flutter](https://docs.flutter.dev/get-started/install) 3.38 or newer and set up the [Android toolchain](https://docs.flutter.dev/platform-integration/android/setup) with Android SDK Platform 36 and JDK 17 or newer. Run `flutter doctor` to check your setup.

```sh
git clone https://github.com/yasithbuddhima/FolderPort.git
cd FolderPort
flutter pub get
flutter run
```

To build a debug APK for local installation, run `flutter build apk --debug`. The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.

See the [release guide](play-store/release.md) for signing an Android App Bundle and the [privacy policy](docs/privacy-policy.md) for how FolderPort handles files and credentials.

## Support

FolderPort is maintained by [yasithbuddhima](https://github.com/yasithbuddhima). Report bugs or request features in [GitHub Issues](https://github.com/yasithbuddhima/FolderPort/issues). Include your Android version and steps to reproduce the issue. Keep credentials and private files out of issue reports.
