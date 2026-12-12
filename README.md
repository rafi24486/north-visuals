# North Visuals

A macOS app that turns a script, a voiceover and a prompt into motion graphics videos, with a sequence timeline to fine-tune the result. By Muhaimenun Amin Rafi.

## Download

Get the latest `NorthVisuals-x.y.z.dmg` from **[Releases](../../releases)**, drag the app to Applications, and follow `How to open.txt` the first time.

Requires an Apple Silicon Mac (M1 or newer) on macOS 14 Sonoma or later.

## Status

| Phase | What it adds | Status |
| --- | --- | --- |
| 1. App shell | All five screens, Media bin with @mentions, Gemini key in Keychain, usage meter, built-in FFmpeg with test render, DMG builds on GitHub | In progress |
| 2. Generation | Gemini scene planning, Hyperframes rendering, timeline filled from scenes | Next |
| 3. Audio | WhisperX word timing, ClearVoice clean-up, captions | Planned |
| 4. Inspiration | yt-dlp downloads, Gemini video analysis, style profiles from references | Planned |
| 5. Polish | First-launch model download, updates, performance on 8 GB Macs | Planned |

## Build from source

Builds run automatically on GitHub Actions (`.github/workflows/build.yml`) on every push to `main`: the Swift package is compiled, packaged as `North Visuals.app` with FFmpeg inside, ad-hoc signed, and published as a DMG release.

Third-party licences: see `LICENSE-THIRD-PARTY.md`.
