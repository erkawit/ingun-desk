<p align="center"><img src="design/logo.png" width="260" alt="IngUn Desk"></p>

# IngUn Desk

รีโมตเดสก์ท็อปที่เบาและไว ใช้ข้ามกันได้ระหว่าง Windows, macOS, Linux และ Android
Light, fast remote desktop between Windows, macOS, Linux and Android.

เว็บไซต์และตัวติดตั้ง / Website and downloads: <https://ingun-desk.vercel.app>

## How it works

- `lib/core/link.dart`: a caller proves the password with SPAKE2, so nobody on the way can guess it from what they see. All further messages are sealed with AES-GCM.
- `lib/core/meet.dart`, `lib/core/lan.dart`: two devices find each other over Supabase Realtime by ID, or over the local network (port 47820, TCP and UDP). Only the sealed set-up messages pass through the meeting server.
- `lib/core/host.dart`, `lib/core/client.dart`: picture, sound, input, chat, clipboard and files go straight between the devices over WebRTC, which encrypts them.
- `lib/core/input/`: mouse and keyboard on each system. Android uses an accessibility service, Wayland the desktop's own portal.
- `lib/setup/`: the installer's screens on Windows, Mac and Linux. `lib/updates.dart`: updates inside the app.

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
| Vercel | `TURN_KEY_ID`, `TURN_KEY_TOKEN` | Cloudflare TURN, for networks that allow no direct connection. |

### Release

Raise `version` in `pubspec.yaml`, write both CHANGELOGs, merge, and publish a GitHub release with the tag `v1.0.0`. The workflow attaches the files. Then update `website/release.js`.

## Limits

- The installers for Windows and Mac carry no paid certificate, so both systems warn once.
- Windows does not let the app control its sign-in screen and administrator prompts.
- A Mac's sound is not sent.
- Android asks on the phone each time before the screen is shared.
- Without TURN, some mobile networks cannot be reached directly.

## Credits

[Flutter](https://flutter.dev), [flutter_webrtc](https://github.com/flutter-webrtc/flutter-webrtc) with libwebrtc, [nativeapi](https://pub.dev/packages/nativeapi), [Pointy Castle](https://pub.dev/packages/pointycastle), and the font [Anuphan](https://github.com/cadsondemak/anuphan) (SIL OFL 1.1). The app lists every licence under Settings.
