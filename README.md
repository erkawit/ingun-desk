<p align="center"><img src="design/logo.png" width="260" alt="IngUn Desk"></p>

# IngUn Desk

รีโมตเดสก์ท็อปที่เบาและไวสำหรับ Windows, macOS และ Linux ควบคุมได้จากมือถือ Android ด้วย
Light, fast remote desktop for Windows, macOS and Linux, also from an Android phone.

เว็บไซต์และตัวติดตั้ง / Website and downloads: <https://ingun-desk.vercel.app>

## How it works

- `lib/core/link.dart`: a caller proves the password with SPAKE2, so nobody on the way can guess it from what they see. All further messages are sealed with AES-GCM.
- `lib/core/meet.dart`, `lib/core/lan.dart`: two devices find each other over Supabase Realtime by ID, or over the local network (port 47820, TCP and UDP). Only the sealed set-up messages pass through the meeting server.
- `lib/core/host.dart`, `lib/core/client.dart`: picture, sound, input, chat, clipboard and files go straight between the devices over WebRTC, which encrypts them.
- `lib/core/machine.dart`: the ten-digit ID, see below. `lib/core/account.dart`, `server/account.sql`: the optional IngUn account, which keeps favorites and history.
- `lib/core/input/`: mouse and keyboard on each system. Wayland uses the desktop's own portal. Android has none: a phone only controls computers, and `tool/ci/android.sh` fails if the APK asks for more.
- `lib/setup/`: the installer's screens on Windows, Mac and Linux. `lib/updates.dart`: updates inside the app.

## The ID of a device

The ID is computed from a number that the machine already has, so nothing extra has to survive an uninstall. A register (`desk_claim` in `server/account.sql`) then confirms it. If another machine has the same ID, the register gives out a free one, and gives this machine the same one again after a new installation. It keeps the ID and a hash, never the machine's number.

| System | Taken from | A new ID comes with |
| --- | --- | --- |
| Windows | UUID and serial numbers of the main board | another main board. Where a maker left the UUID out: a new installation of Windows |
| macOS | hardware UUID | another logic board |
| Linux | `/etc/machine-id`, or the board's serial number on ARM boards | a new installation of Linux |
| Android | `ANDROID_ID` | a factory reset, or an APK signed with another key |

People who share one computer share its ID.

## The IngUn account

One account for every IngUn app. Each app keeps its things in the same table under a name of its own (`sync('desk', …)`), so another app needs no change to the database. Passwords of devices never leave the device.

To set up another server: create a Supabase project, run `server/account.sql`, deploy `server/functions/signup` as an Edge Function without `verify_jwt`, and set the variables below. That function creates accounts without a letter to confirm the address, because Supabase's built-in mail reaches only the project's own team. Once the project has custom SMTP, set `ACCOUNT_MAIL` and delete the function: the app then uses Supabase's own sign-up, which confirms addresses.

## Build

Flutter 3.50.4.

```sh
flutter pub get
flutter test
flutter build windows|macos|linux|apk --release
```

`installer/` packs the results, and `.github/workflows/build.yml` shows every step. On any system `ingun-desk --check=report.json` connects the app to itself and tries everything once.

### Settings of a build

| Where | Name | For |
| --- | --- | --- |
| Actions secret | `INGUN_SIGNING_KEY` | Signs the APK. PKCS#8, base64; belongs to `android/signing/cert.pem`. Without it Android updates cannot be installed over older versions. |
| Vercel | `MEET_URL`, `MEET_KEY` | Another Supabase project as the meeting server. Apps pick it up within hours. |
| Vercel | `ACCOUNT_URL`, `ACCOUNT_KEY` | Another Supabase project for accounts and IDs. |
| Vercel | `ACCOUNT_MAIL` | `1` once that project sends mail through its own SMTP server; the app then offers to replace a forgotten password. |
| Vercel | `TURN_KEY_ID`, `TURN_KEY_TOKEN` | Cloudflare TURN, for networks that allow no direct connection. |

### Release

Raise `version` in `pubspec.yaml`, write both CHANGELOGs, merge, and publish a GitHub release with the tag, such as `v1.0.1`. The workflow attaches the files. Then update `website/release.js`.

## Limits

- The installers for Windows and Mac carry no paid certificate, so both systems warn once.
- Windows does not let the app control its sign-in screen and administrator prompts.
- A Mac's sound is not sent.
- Nobody can connect to a phone; it only controls.
- Whoever may exchange files reaches all files of the account that runs the app, except the app's own settings.
- Without TURN, some mobile networks cannot be reached directly.

## Credits

[Flutter](https://flutter.dev), [flutter_webrtc](https://github.com/flutter-webrtc/flutter-webrtc) with libwebrtc, [nativeapi](https://pub.dev/packages/nativeapi), [Pointy Castle](https://pub.dev/packages/pointycastle), and the font [Anuphan](https://github.com/cadsondemak/anuphan) (SIL OFL 1.1). The app lists every licence under Settings.
