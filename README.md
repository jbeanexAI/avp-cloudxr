# avp-cloudxr

A personal setup for streaming SteamVR to Apple Vision Pro with Apple's Foveated Streaming (eye-tracked foveation),
using NVIDIA CloudXR on the PC. Separate from, and installed alongside, an ALVR setup.

## Pieces

| Piece | Where it comes from |
| --- | --- |
| visionOS app (Foveated Streaming client) | `client/` in this repo, built in Xcode with a paid Apple Developer account (the `com.apple.developer.foveated-streaming-session` capability) |
| Session endpoint (Bonjour discovery, QR pairing, starts CloudXR) | [apple/StreamingSession](https://github.com/apple/StreamingSession) Windows sample, pinned submodule, built by CI |
| SteamVR driver (SteamVR games and Lighthouse devices keep working) | [jbeanexAI/OpenVR-CloudXR](https://github.com/jbeanexAI/OpenVR-CloudXR/tree/avp) branch `avp`: [mbucchia/OpenVR-CloudXR](https://github.com/mbucchia/OpenVR-CloudXR) plus a PS VR2 Sense finger skeleton and the controller input that AVP Stream sends. Pinned submodule, built by CI |
| CloudXR runtime and Stream Manager | NVIDIA NGC, downloaded by the PC installer (pinned versions and SHA-256 in `deps.json`) |

Nothing third-party is committed here: the submodules point at upstream (the SteamVR driver at a fork carrying the
changes above), CI builds them, and the [releases](../../releases) carry only those builds. NVIDIA's runtime files are
removed from the driver package and the installer adds them from NVIDIA's own download.

## Build

- PC components: the `Windows PC components` workflow runs on pushes that touch `vendor/`, `pc/`, `deps.json` or the
  workflow, or by hand (Actions → Run workflow). Each run publishes a `pc-<commit>-r<run>` pre-release with the two
  builds, the `pc/` scripts, `deps.json` and `SHA256SUMS.txt`.
- visionOS app: `client/` (XcodeGen project, visionOS 27). Put the signing identity in a git-ignored
  `client/Config/Override.xcconfig`:

  ```
  DEVELOPMENT_TEAM = <team ID>
  APP_BUNDLE_ID = <your bundle ID>
  ```

  then `xcodegen generate` in `client/` and run the `AVPStream` scheme on the headset. Automatic signing adds the
  Foveated Streaming capability to the App ID; it is a standard capability for paid accounts, with no request to Apple.

## Install on the PC

In PowerShell as your normal user:

```powershell
iwr -UseBasicParsing https://raw.githubusercontent.com/jbeanexAI/avp-cloudxr/main/pc/install.ps1 -OutFile $env:TEMP\avp-install.ps1
powershell -ExecutionPolicy Bypass -File $env:TEMP\avp-install.ps1
```

This installs into `C:\avp-cloudxr` (`-Root` to change) from the newest `pc-*` release (`-Tag` to pin one), fetching
NVIDIA's runtime and Stream Manager from NGC and checking every file's SHA-256. It does not register anything with
SteamVR, so ALVR keeps working as before. Re-run it to update.

## Switching between ALVR and CloudXR

Both scripts need SteamVR closed and back up `steamvr.vrsettings` before changing it.

- `C:\avp-cloudxr\use-cloudxr.ps1` registers the CloudXR driver and disables ALVR's (`driver_alvr_server.enable =
  false`). Lighthouse devices and Space Calibrator stay as they are.
- `C:\avp-cloudxr\use-alvr.ps1` unregisters the CloudXR driver and re-enables ALVR's.

To stream with CloudXR:

1. Start `C:\avp-cloudxr\endpoint\FoveatedStreamingSample.exe`. Allow it and CloudXR through Windows Firewall on
   private networks when asked. It warns that the active OpenXR runtime isn't CloudXR: ignore that and don't press
   Fix, which would switch every OpenXR app on the PC to CloudXR. The SteamVR driver loads CloudXR from its own folder.
2. Open AVP Stream on the headset and connect (QR pairing the first time).
3. Start SteamVR.

Space Calibrator needs its own calibration in this mode, since CloudXR's tracking origin isn't ALVR's.

## Face tracking

While streaming, AVP Stream serves the Persona camera the same way the ALVR fork's face capture does (port 9960,
Bonjour `_alvrface._tcp`), so the desktop face tracker and VRCFaceTracking work unchanged. Toggle it in the Face tab.

## PS VR2 Sense extras

CloudXR streams the Sense controllers as Oculus Touch controllers, without grip touch, Options, Create or battery
levels. AVP Stream reads those with GameController and sends them to the SteamVR driver over a Foveated Streaming
message channel (Controllers tab, on by default); the driver also infers a finger skeleton from the touch sensors, so
VRChat curls the fingers. The driver's SteamVR settings `enable_controller_skeleton` and `enable_headset_input` turn
either part off.

## Status

Builds: the PC components (CI) and the visionOS app (`xcodebuild`, unsigned) build. Not yet run end to end on a PC and
headset.

## Licenses

This repo: MIT. StreamingSession and OpenVR-CloudXR: MIT (see their repos). NVIDIA CloudXR: NVIDIA's license, obtained
from NGC by the installer.
