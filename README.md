# GosTune

Lightweight, serverless, ad-free Flutter music player powered by YouTube Music InnerTube (`WEB_REMIX` + `IOS` + `TVHTML5`/Piped) and `just_audio` + `audio_service`.

## Features
- **Zero Server**: Runs 100% on-device with no backend, no API keys, and no ads.
- **YT Music Recommendations**: Home feed (`FEmusic_home`), Moods & Genres (`FEmusic_moods_and_genres`), and infinite `next` + `automix` radio queues.
- **Native Android & iOS Audio**: Background & lock-screen playback, media notification controls, Bluetooth/headset button support.
- **Synced Lyrics**: Automatic LRC synced lyrics via `lrclib.net` with InnerTube fallback.
- **Local Library**: Instant liked songs, play history, and search history stored on-device.

## Build APK Locally
```bash
flutter pub get
flutter build apk --release --split-per-abi
```
Output APKs appear in `build/app/outputs/flutter-apk/`. Or push this folder to GitHub and run the included **Build GosTune Android APK** workflow.
