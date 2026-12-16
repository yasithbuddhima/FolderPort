# Play Console App content

Confirm these answers against the exact release bundle you upload.

## App access

Choose the restricted-access option if review requires an SFTP connection. Give reviewers a publicly reachable, dedicated SFTP demo account with non-sensitive example files and a writable test folder. Provide the host, port, username, password, starting folder, writable folder, and expected SHA-256 host fingerprint in the private App access form. Keep that account usable throughout review and subsequent reviews. Keep the credentials out of the GitHub repository and public store listing.

Reviewer instructions

1. Open FolderPort and choose **Set up server**.
2. Enter the supplied host, port, username, password, and starting folder. Keep **Password** selected.
3. Tap **Connect**. Compare the displayed SSH fingerprint to the one in the review instructions, then tap **Trust key** if it matches.
4. Open a sample folder. Tap a file to launch an Android viewer or choose **Save a copy** or **Share** from its menu.
5. Open the writable test folder and tap **Upload**. Choose a sample file in Android’s picker and check that it appears in the folder.
6. Relaunch FolderPort to check that it reconnects and opens the saved starting folder.

## Data safety

Suggested answers for the current build, where FolderPort connects directly to a server selected by the user and the developer has no intermediary or telemetry service.

- **Data collected** can be declared as **No** when the only off-device transfers are encrypted direct connections to the user’s chosen server and the developer cannot read the traffic.
- **Data shared** can be declared as **No** under the user-initiated transfer exception for files explicitly opened or shared through Android or uploaded to the chosen server.
- On-device settings and cached file copies are covered in the privacy policy. The configured server receives authentication and filesystem requests, as well as files the user chooses to upload. A viewer or share destination can receive the chosen file.
- Reassess these answers if the release adds a hosted server, analytics, advertising, diagnostics uploads, or other data transfers. [Google Play Data safety definitions and exceptions](https://support.google.com/googleplay/android-developer/answer/10787469)

## Other declarations

- **Ads** is **No** for the current source.
- The app itself creates no account. It uses an existing account on the selected SFTP server.
- Complete the content rating questionnaire and choose an accurate target audience in Play Console.
- Use a public, HTTPS privacy URL and check it opens while signed out. The same policy is also available in the app. [Google Play user data policy](https://support.google.com/googleplay/android-developer/answer/18977446)
