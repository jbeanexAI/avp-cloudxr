# avp-cloudxr

A personal setup for streaming SteamVR to Apple Vision Pro with Apple's Foveated Streaming (eye-tracked foveation),
using NVIDIA CloudXR on the PC. Separate from, and installed alongside, an ALVR setup.

## Pieces

| Piece | Where it comes from |
| --- | --- |
| visionOS app (Foveated Streaming client) | `client/` in this repo, built in Xcode with a paid Apple Developer account (the `com.apple.developer.foveated-streaming-session` capability) |
| Session endpoint (Bonjour discovery, QR pairing, starts CloudXR) | [apple/StreamingSession](https://github.com/apple/StreamingSession) Windows sample, pinned submodule, built by CI |
| SteamVR driver (SteamVR games and Lighthouse devices keep working) | [mbucchia/OpenVR-CloudXR](https://github.com/mbucchia/OpenVR-CloudXR), pinned submodule, built by CI |
| CloudXR runtime and Stream Manager | NVIDIA NGC, downloaded by the PC installer (pinned versions and SHA-256 in `deps.json`) |

Nothing third-party is committed here: the submodules point at upstream, CI builds them, and the
[releases](../../releases) carry only those builds. NVIDIA's runtime files are removed from the driver package and the
installer adds them from NVIDIA's own download.

## Build

- PC components: the `Windows PC components` workflow runs on pushes that touch `vendor/` or the workflow, or by hand
  (Actions → Run workflow). Each run publishes a `pc-<commit>-r<run>` pre-release.
- visionOS app: see `client/`. Signing identity (team, bundle ID) lives in a git-ignored `Override.xcconfig`.

## Licenses

This repo: MIT. StreamingSession and OpenVR-CloudXR: MIT (see their repos). NVIDIA CloudXR: NVIDIA's license, obtained
from NGC by the installer.
