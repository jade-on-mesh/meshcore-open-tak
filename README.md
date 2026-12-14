# MeshCore Open TAK

**A fork of [MeshCore Open](https://github.com/zjs81/meshcore-open) for team operations over LoRa mesh: ATAK-style team awareness, TAK Server interop, voice and photo messages.**

It needs **Keymind Cascade 1.18 or later** on the companion radio: voice and photos travel on its MediaMesh radio (`radio2`), which stock MeshCore companion firmware doesn't have. (Formerly MeshCore Open VOX; internal code names still say "vox".)

### Get the app

<a href="https://testflight.apple.com/join/TB4jspvT"><img src="assets/badges/badge_testflight.svg" height="48" alt="Join the beta on TestFlight"></a>
<a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22com.jadeonmesh.meshcore_open_vox%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Fjade-on-mesh%2Fmeshcore-open-tak%22%2C%22author%22%3A%22jade-on-mesh%22%2C%22name%22%3A%22MeshCore%20Open%20TAK%22%2C%22additionalSettings%22%3A%22%7B%5C%22includePrereleases%5C%22%3Afalse%2C%5C%22fallbackToOlderReleases%5C%22%3Atrue%2C%5C%22verifyLatestTag%5C%22%3Atrue%2C%5C%22useLatestAssetDateAsReleaseDate%5C%22%3Atrue%2C%5C%22releaseDateAsVersion%5C%22%3Atrue%2C%5C%22apkFilterRegEx%5C%22%3A%5C%22%5Emeshcore-open-tak%5C%5C%5C%5C.apk%24%5C%22%7D%22%7D"><img src="assets/badges/badge_obtainium_trimmed.png" height="48" alt="Get it on Obtainium"></a>

| Platform | How |
| --- | --- |
| iPhone and iPad (iOS 16.4+) | [Join the TestFlight beta](https://testflight.apple.com/join/TB4jspvT). Updates arrive through TestFlight. |
| Android (arm64) | [Add to Obtainium](https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22com.jadeonmesh.meshcore_open_vox%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Fjade-on-mesh%2Fmeshcore-open-tak%22%2C%22author%22%3A%22jade-on-mesh%22%2C%22name%22%3A%22MeshCore%20Open%20TAK%22%2C%22additionalSettings%22%3A%22%7B%5C%22includePrereleases%5C%22%3Afalse%2C%5C%22fallbackToOlderReleases%5C%22%3Atrue%2C%5C%22verifyLatestTag%5C%22%3Atrue%2C%5C%22useLatestAssetDateAsReleaseDate%5C%22%3Atrue%2C%5C%22releaseDateAsVersion%5C%22%3Atrue%2C%5C%22apkFilterRegEx%5C%22%3A%5C%22%5Emeshcore-open-tak%5C%5C%5C%5C.apk%24%5C%22%7D%22%7D) to get every build as an update, or download [meshcore-open-tak.apk](https://github.com/jade-on-mesh/meshcore-open-tak/releases/download/latest-build/meshcore-open-tak.apk). |
| Windows, macOS, Linux | Installers on the [latest release](https://github.com/jade-on-mesh/meshcore-open-tak/releases/latest), which also has the iPhone `.ipa` for AltStore or SideStore. |

To go back to an earlier build, open Settings → App updates → *Install an earlier version*; the last three builds are kept on the [previous builds](https://github.com/jade-on-mesh/meshcore-open-tak/releases/tag/previous-builds) release. Windows, macOS and Linux install it like an update. Android can't install an older build over a newer one, so the app saves it to Downloads and walks you through backing up, uninstalling and reinstalling. On iPhone, TestFlight lists earlier builds itself.

Flash the companion radio with Keymind Cascade from the [MediaMesh Flasher](https://cascadiamesh.org/mediamesh-flasher/).

### What it adds

| Feature | Status |
| --- | --- |
| Voice messages in DMs and channels, pulled on demand: **Mimi** neural codec (~1.1 kb/s, natural-sounding; 223 MB one-time model download) or Codec2 (1200, 1600 or 3200 bps) | ✅ |
| Codec2 clips in the standard VE3 wire format | ✅ |
| Photo messages (AV1, 1× or 2× a voice message's airtime) | ✅ |
| Team awareness: live positions with ATAK roles and team colours, trails, smart position updates (phone GPS, radio fallback) | ✅ |
| Alerts: SOS/911, In Contact, Ring the Bell, with a full-screen alarm | ✅ |
| Tactical pins (last known point, staging, clue, hazard, LZ, …) with photo, video or voice attachments; Quick Pic and Quick Video drop one where you are | ✅ |
| SALUTE reports in a condensed card format | ✅ |
| Range and bearing, Bloodhound tracking | ✅ |
| TAK Server gateway (CoT over TLS or TCP, ATAK data package import) and local ATAK multicast | ✅ |
| CASEVAC 9-line, routes, geofences, drawing, GeoChat bridge | ✅ |
| ATAK plugin (`atak-plugin/`): ATAK users on the same team, through this app or straight to the radio | ✅ |
| One-time-pad DMs and channels, wire-compatible with the Lua OTP app and Wadamesh-tak | ✅ |
| MediaMesh: photos and voice on the radio's second frequency (`radio2`), kept off the main mesh | ✅ |
| Offline maps: MeshCore Open's tile cache, plus MBTiles map packs and download-the-area | ✅ |

### How voice works

1. You record up to 20 s. It is encoded with Mimi (~1.1 kb/s) or Codec2 at 1200, 1600 or 3200 bps (1200 is 150 bytes/s) and split into ≤156-byte packets, which are kept on your phone.
2. Only a short text envelope such as `VE3:1ps9wxb:1:k:j` goes out over the mesh.
3. A listener taps the bubble. Their app sends a small binary fetch request to you over its known direct route, and your app streams the packets back as raw data. Missing packets are re-requested.

Audio is therefore only transmitted to people who actually want to hear it, which keeps channel airtime sane. Details: [docs/vox-voice.md](docs/vox-voice.md).

If there's no direct route, VOX sets one up with a silent DM. In channels, where the sender may not be a contact, the request and audio are flooded on the channel instead, and everyone on the channel who taps the clip gets it from that one transfer. Channel fallback needs companion firmware v1.15+. Direct transfers work over 1-, 2- and 3-byte path hashes, so both phones need an app version with that support when the route between them uses multi-byte hashes. Please be mindful of duty-cycle limits on shared regional meshes. Photos and voice only go out on [MediaMesh](documentation/media-mesh.md) (the radio's `radio2`), never on the main mesh.

### Licensing

VOX is MIT, like MeshCore Open. Codec2 (`third_party/codec2`, LGPL-2.1) is built as a separate shared library on Android. The VE3 implementation was written from MeshCore SAR's published protocol documentation; no MeshCore SAR code is included. The MECP language packs in `assets/mecp/` are from [mecp-org/MECP](https://github.com/mecp-org/MECP), CC BY 4.0 (the protocol itself is CC0).

### Keeping up with upstream

```sh
git remote add upstream https://github.com/zjs81/meshcore-open.git
git fetch upstream && git merge upstream/main
```

---

# MeshCore Open

Open-source Flutter client for MeshCore LoRa mesh networking devices.

## Overview

MeshCore Open is a cross-platform application for communicating with MeshCore LoRa mesh radios over Bluetooth Low Energy (BLE), USB serial, or TCP. The app enables long-range, off-grid communication through peer-to-peer messaging, public channels, and mesh networking capabilities.

**Website:** [meshcoreopen.org](https://meshcoreopen.org/) · **Network map:** [map.meshcoreopen.org](https://map.meshcoreopen.org/)

<a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/zjs81/meshcore-open">
        <img src="assets/badges/badge_obtainium.png" height="80" align="center" alt="Get it on Obtainium"/>
</a>

The [web client](https://meshcoreopen.org/install/web/) connects over Bluetooth (Web Bluetooth) or USB (Web Serial), whichever the browser offers: both in Chrome and Edge, only USB in Firefox 151 and later on a computer. Safari and the iOS browsers offer neither, and Connect a radio says so. TCP is not available in the browser.

## Install and first use

Use the [installation website](https://meshcoreopen.org/) for available downloads, Obtainium, and the web client. Building from source is covered below.

1. Use a radio running Keymind Cascade 1.18 or later companion firmware, with the transport you intend to use.
2. Open the app, scan for BLE devices or select USB/TCP, and connect.
3. After synchronization, open a channel to broadcast or open Contacts to send a direct message. Peers need compatible radio settings; channels need the same PSK.

See the [user documentation](documentation/README.md), [connection guide](documentation/scanner-and-connection.md), and [troubleshooting](documentation/troubleshooting.md).

## Screenshots

<table>
  <tr>
    <td><img src="docs/screenshots/contacts.jpg" alt="Contact list" width="200"/><br/><p align="center"><b>Contacts</b></p></td>
    <td><img src="docs/screenshots/chat1.jpg" alt="Direct message conversation" width="200"/><br/><p align="center"><b>Chat</b></p></td>
    <td><img src="docs/screenshots/chat2.jpg" alt="Message reactions" width="200"/><br/><p align="center"><b>Reactions</b></p></td>
    <td><img src="docs/screenshots/map.jpg" alt="Mesh node map" width="200"/><br/><p align="center"><b>Map</b></p></td>
    <td><img src="docs/screenshots/channels.jpg" alt="Channel list" width="200"/><br/><p align="center"><b>Channels</b></p></td>
  </tr>
</table>

## Features

### Core Functionality

- **Direct Messaging**: Private encrypted conversations with individual contacts
- **Channels**: Public, hashtag, private, and community channels
- **Mesh Images**: Send compressed images in channel chat with optional recovery packets ([guide](documentation/image-messages.md))
- **Message Filter**: Hide spam and repeated channel messages with your own rules and on-device learning ([guide](documentation/message-filter.md))
- **Regions**: Scope channel floods and reply using a message’s known region ([guide](documentation/regions.md))
- **Translation**: Optional on-device incoming and pre-send translation
- **Contact Management**: Organize contacts, track last seen times, and manage conversation history
- **Contact Groups**: Create custom groups to organize your mesh network contacts
- **Message Reactions**: React to messages with emoji responses
- **Message Replies**: Thread conversations with inline reply functionality
- **Android Auto & Watches**: Reply from the notification shade and Wear OS/Galaxy watches, or hear messages and reply by voice in Android Auto (optional build flag) ([guide](documentation/notifications.md#android-auto))
- **Channel Muting**: Mute a channel from its chat screen, the channel list, or its notification

### Mesh Network

- **Path Visualization**: View routing paths and signal quality for each contact
- **Route Management**: Manual path overriding and automatic route rotation
- **Signal Metrics**: Real-time SNR (Signal-to-Noise Ratio) tracking
- **Node Discovery**: Automatic detection of nearby mesh nodes
- **Repeater Support**: Connect to and manage repeater nodes for extended range

### Map & Location

- **Live Map View**: Real-time visualization of mesh network nodes on an interactive map
- **Node Filtering**: Filter by node type (chat, repeater, sensor) and time range
- **Location Sharing**: Share GPS coordinates and custom markers with contacts
- **Offline Maps**: Download map tiles for offline use in remote areas using a configured Stadia Maps source and API key; see [map setup](documentation/map-and-location.md)
- **MGRS Coordinates**: Support for Military Grid Reference System coordinate format

### Device Management

- **BLE, USB, TCP Connection**: Scan and connect to MeshCore devices via Bluetooth, USB or TCP
- **Device Settings**: Configure radio parameters, power settings, and network options
- **Battery Monitoring**: Real-time battery status with chemistry-specific voltage curves

### Repeater Hub

- **CLI Access**: Full command-line interface to repeater nodes
- **Settings Management**: Configure repeater behavior, power limits, and network settings
- **Statistics Dashboard**: View repeater traffic, connected clients, and system health
- **Remote Management**: Administer repeaters from anywhere on the mesh network

## Technical Details

### Architecture

- **Framework**: Flutter, pinned to an exact release in `pubspec.yaml` (`environment.flutter`); Dart SDK constraint `^3.9.2`
- **State Management**: Provider pattern with ChangeNotifier
- **BLE Protocol**: Nordic UART Service (NUS) over Bluetooth Low Energy
- **Storage**: JSON in SharedPreferences for messages and contacts; files for models, images, and map caches
- **Encryption**: End-to-end encryption for private messages using the MeshCore protocol

### Platform Support

| Feature            | Android (ARM64) | iOS (16.4+) | Linux | Windows | macOS |                Web                |
|--------------------|:-----------------:|:---------:|:-----:|:-------:|:-----:|:---------------------------------:|
| BLE companion      | ✅                | ✅        | ✅   | ✅      | ✅    | ✅<br>(Web Bluetooth, Chromium)   |
| USB companion      | ✅                | ❌        | ✅   | ✅      | ✅    | ✅<br>(Web Serial, Chromium and Firefox desktop) |
| TCP companion      | ✅                | ✅        | ✅   | ✅      | ✅    | ❌                                |
| Core Functionality | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Mesh Network       | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Map & Location     | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Device Management  | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Repeater Hub       | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Notification replies | ✅<br>(incl. watches; Android Auto optional) | ❌ | ❌ | ❌ | ❌ | ❌                              |
| Voice messages     | ✅                | ✅        | ✅   | ✅      | ✅    | ❌                                |
| Photo messages     | ✅                | ✅        | ✅   | ✅      | ✅    | ❌                                |
| Video messages: send | ✅<br>(record or pick) | ✅<br>(record or pick) | ✅<br>(pick a file; needs ffmpeg) | ✅<br>(pick a file) | ✅<br>(pick a file) | ❌ |
| Video messages: play | ✅              | ✅        | ✅   | ✅      | ✅    | ❌                                |
| AI sketch HD photos | ✅               | ❌        | ✅<br>(x86_64) | ✅ | ✅    | ❌                                |

The matrix describes implemented functionality, not a guarantee that every feature has been tested on every device. Web device connections use Web Bluetooth or Web Serial and need a secure origin. The app checks for each API rather than the browser's name: the USB tab needs Web Serial and the Bluetooth tab needs Web Bluetooth; where Web Bluetooth is there but switched off, the Bluetooth tab says so instead of offering Scan. Web Bluetooth is on by default in Chrome on Windows, macOS, ChromeOS and Android and in Edge on Windows and macOS; on Linux and in Brave it is behind a browser flag. The browser asks which radio to use after every page load, and pairing is done by the system or the browser. Image inference and translation require native runtimes and are unavailable on web. Android APKs currently include only `arm64-v8a`; the minimum Android API follows the Flutter SDK used to build.

### Dependencies

| Package | Purpose |
|---------|---------|
| flutter_blue_plus | Bluetooth Low Energy communication |
| provider | State management |
| shared_preferences | Local key-value storage (scoped per device) |
| flutter_map | Interactive map display |
| latlong2 | Geographic coordinate handling |
| flutter_local_notifications | Background notification support |
| pointycastle | Cryptographic operations |
| llamadart | On-device LLM message translation |
| intl | Internationalization and date formatting |

## Getting Started

### Prerequisites

- Flutter SDK at exactly the version in `pubspec.yaml` under `environment.flutter`. `flutter pub get` refuses any other version; run `flutter upgrade` or check out that release.
- Android Studio / Xcode (for mobile development)
- A MeshCore-compatible LoRa device

### Build from source

1. **Clone the repository**

   ```bash
   git clone https://github.com/zjs81/meshcore-open.git
   cd meshcore-open
   ```

2. **Install dependencies**

   ```bash
   flutter pub get
   ```

3. **Run the app**

   ```bash
   flutter run
   ```

### Building without ONNX Runtime

ONNX Runtime (ORT) runs only the [image message](documentation/image-messages.md) codec, and every platform build fetches it: Linux and Windows from GitHub releases, Android from Maven Central, iOS and macOS from CocoaPods/SwiftPM. If those downloads fail, build without it:

```bash
scripts/onnx.sh off      # stub flutter_onnxruntime, then flutter pub get
flutter build apk --release   # or linux, windows, ios, macos
scripts/onnx.sh on       # back to the default build
```

`off` writes a git-ignored `pubspec_overrides.yaml` that points `flutter_onnxruntime` at the pure-Dart stub in `third_party/flutter_onnxruntime_stub`, so no native plugin or ORT library is built, downloaded or bundled. On Windows without bash, create that file by hand:

```yaml
dependency_overrides:
  flutter_onnxruntime:
    path: third_party/flutter_onnxruntime_stub
```

Image messages are then unavailable: the app cannot send them or reconstruct received ones, and Settings says the build has no ONNX Runtime. Everything else is unchanged. While the override is active, `flutter pub get` also rewrites the committed plugin registrants (`linux/`, `windows/`, `macos/Flutter/`); switch back before committing. Linux builds in CI (`.github/workflows/build.yml`) currently use this mode because the ORT Linux release downloads are unavailable.

### Linux AppImage

`flutter build linux --release` produces the regular Flutter bundle and an
AppImage on supported Linux architectures. The x86_64 artifact is
`build/linux/x64/release/meshcore-open-x86_64.AppImage`; the ARM64 artifact is
`build/linux/arm64/release/meshcore-open-aarch64.AppImage`. Debug and Profile
builds do not produce AppImages.
Both use Ubuntu 24.04 as the packaging baseline; older distributions are not
guaranteed.

For a bundle-only build, including other architectures:

```bash
MESHCORE_BUILD_APPIMAGE=0 flutter build linux --release
```

On Ubuntu 24.04, install the packaging prerequisites alongside Flutter's build
dependencies:

```bash
sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev \
   librsvg2-dev libgirepository1.0-dev libgtk-3-bin libgdk-pixbuf2.0-bin \
   libgdk-pixbuf-2.0-dev dpkg-dev patchelf binutils curl jq file desktop-file-utils xdg-user-dirs libgpg-error0
```

The build automatically downloads checksum-verified architecture-matched
linuxdeploy, its GTK plugin, appimagetool, and an AppImage runtime. Pins are in
`scripts/appimage-tools.json`; the cache is under
`${XDG_CACHE_HOME:-$HOME/.cache}/meshcore-open/appimage/`. Packaging can reuse
valid cached tools offline, but Flutter dependencies and native-library
downloads must also be available. A packaging failure fails the enabled build,
without publishing a stale image as a new artifact.

GitHub Actions builds ARM64 on a native `ubuntu-24.04-arm` runner. Flutter's
Linux release SDK archive is x64-only, so that job bootstraps the pinned Flutter
release from its source revision in `scripts/appimage-tools.json`. Flutter does not support x64-to-ARM64 Linux
cross-builds; use an ARM64 Linux host to build the ARM64 bundle locally. The
ARM64 AppImage is CI-built and hardware validation on a Raspberry Pi 5 is still
needed for graphics, BLE, USB and inference behavior.

Hosts with newer glibc than the pinned baseline (2.39 for Ubuntu 24.04),
including Ubuntu 26.04 runners under `ubuntu-latest`, use the same isolated
Ubuntu rebuild as Nix. A usable Podman or Docker engine is required on those
hosts. Rootless Podman preserves your UID/GID with `--userns=keep-id`, so the
container can write the host-owned output and cache directories. The original
native bundle is retained. Custom targets, obfuscation and split-debug-info
require a bundle-only build when container rebuilding is needed.

The image includes Flutter assets, native plugins, ONNX Runtime and the
transitive redistributable runtime libraries. Packaging audits every bundled
ELF and fails if a portable dependency resolves from the build host instead of
the AppDir. Host display-stack libraries (X11/XCB/Wayland) and graphics drivers
remain external so they stay ABI-compatible with the system's EGL/GL driver.
The image also relies on host glibc/the ELF loader, BlueZ services and USB
permissions; downloaded inference models and user data are not included. The
GTK packaging plugin uses X11, so Wayland sessions need XWayland. The host needs
compatible graphics libraries (`libgl1`, `libegl1`, and `libgles2` on Ubuntu).
Launch normally, or without
FUSE by extracting:

```bash
./build/linux/x64/release/meshcore-open-x86_64.AppImage --appimage-extract-and-run
```

### Linux with Nix

Enter the development shell from the repository root:

```bash
nix develop
flutter --version
pkg-config --exists gtk+-3.0 glib-2.0 gio-2.0 sysprof-capture-4
flutter pub get
flutter build linux --debug
flutter build linux --profile
```

The shell does not provide Flutter, because `pubspec.yaml` pins an exact
release that nixpkgs may not package yet. Put that Flutter SDK on PATH before
entering the shell; the shell warns when it is missing or the wrong version.
The Linux shell provides wrapped Clang
compilers, native headers and libraries, and Sysprof capture development files.
Android SDK warnings do not prevent Linux builds.

Release AppImage builds inside `nix develop` require a usable Podman or Docker
engine on the host. The install hook automatically rebuilds in a pinned Ubuntu
container to avoid shipping Nix store dependencies, while keeping the native
Nix bundle intact. The first build downloads a container image and Flutter SDK;
later builds reuse the image and dependency caches. No privileged package
installation is performed on the host. The container uses the SDK pin in
`scripts/appimage-tools.json` and the current source tree, including local
changes and the resolved `pubspec.lock`. Custom Dart defines and build
name/number are forwarded; custom targets, obfuscation and split-debug-info
require a bundle-only build. Use `MESHCORE_BUILD_APPIMAGE=0` to opt out when no
container engine is available. On NixOS, use the distribution's `appimage-run`
support when needed to launch downloaded AppImages.

If an SDK or toolchain update leaves CMake using an old compiler or install
prefix, remove the affected generated cache, for example
`rm -f build/linux/x64/profile/CMakeCache.txt`, and rebuild. If widget tests
report that `ink_sparkle.frag` cannot be decoded after an SDK update, remove
the generated `build/unit_test_assets` directory and rerun `flutter test`.

Launch the profile bundle from a graphical session (replace `x64` with `arm64`
on ARM Linux):

```bash
build/linux/x64/profile/bundle/meshcore_open
```

To record with Sysprof, launch the app through the recorder and press Ctrl+C
when finished. Use a new capture filename for each recording:

```bash
sysprof-cli meshcore.syscap -- build/linux/x64/profile/bundle/meshcore_open
sysprof meshcore.syscap
```

CPU stack sampling requires host support for kernel perf events and appropriate
permissions, potentially through the Sysprof system service and polkit. The Nix
shell supplies tools and libraries, not system services or permission changes.
If Sysprof reports `Permission denied` opening perf events, ask the host
administrator to configure profiling access. A file being created does not
prove CPU samples were recorded; check the recording diagnostics and contents.
For an unprivileged capture smoke test only, use
`sysprof-cli --no-sysprofd --no-perf smoke.syscap -- build/linux/x64/profile/bundle/meshcore_open`;
this intentionally excludes CPU stack sampling.

To update the package pin, run `nix flake update nixpkgs`, review the lockfile
diff, and repeat both Linux builds, analysis, and tests before committing it.
Keep the updated lockfile with the shell configuration for reproducibility.

### Web (self-host)

Use a Chromium browser for Bluetooth and USB, or Firefox on a computer for USB. Device APIs are origin-gated, so serve the build over HTTPS.

```bash
flutter precache --web
dart run scripts/web_fallback_fonts.dart
flutter build web --release --no-web-resources-cdn
```

Then serve `build/web/` from your own host. See [install/web](https://meshcoreopen.org/install/web/) for browser support and caveats.

The app then loads its rendering engine and all its fonts from your host, so visitors' browsers never contact Google's servers. The script downloads the fallback fonts Flutter would load from `fonts.gstatic.com` (emoji and scripts such as Chinese, Japanese, Korean, Arabic or Thai) into `web/fallback-fonts/`, checked against the SHA-256 checksum list in `scripts/web-fallback-fonts.json` (see [troubleshooting](documentation/troubleshooting.md#text-shows-as-boxes-in-the-browser)).

When the Flutter pin in `pubspec.yaml` changes, CI fails until the checksum list matches the new release:

1. With the new Flutter on PATH, run `flutter precache --web`.
2. Run `dart run scripts/web_fallback_fonts.dart --update` to rewrite the checksum list in `scripts/web-fallback-fonts.json`.
3. Run `dart run scripts/web_fallback_fonts.dart`, then check emoji and Chinese text in a web build.
4. Commit the checksum list with the new pin.

In browsers without a built-in QR code reader, such as Firefox, the QR scanners use the zxing-wasm decoder from `web/zxing-wasm/` (see its [README](web/zxing-wasm/README.md)), served from your host instead of jsDelivr. They work without internet access as long as your host is reachable, or once the decoder has loaded or is cached.

### Building for Release

**Android APK:**

```bash
flutter build apk --release
```

**iOS:**

```bash
flutter build ios --release
```

**GitHub Releases:**

Pushing a release tag (`BETA-*`, `PRE-BETA-*`, `Alpha*`, `RELEASE-*`, or
`v*`), or publishing a GitHub Release with a new tag, runs CI and attaches
these files to that tag's release:

- `meshcore-open-<version>-linux-x86_64.AppImage`
- `meshcore-open-<version>-linux-aarch64.AppImage`
- `meshcore-open-<version>-windows-x64.zip`
- `meshcore-open-<version>-macos.zip` (unsigned, built without ONNX Runtime)
- `meshcore-open-<version>-web.zip` (the web build, for self-hosting)
- `meshcore-open-nix-flake.tar.gz`, a Nix flake that installs that release's
  AppImage on x86_64 and aarch64 Linux:
  `nix run "https://github.com/zjs81/meshcore-open/releases/download/<tag>/meshcore-open-nix-flake.tar.gz"`
- `SHA256SUMS.txt`, the checksums of the files above

A platform that fails to build is left out and the rest are still attached.
If the tag has no release yet, CI creates one with generated notes. CI then
adds a Downloads section with the web app and Nix links to the release notes,
and redeploys GitHub Pages so the hosted web app at
<https://zjs81.github.io/meshcore-open/app/> runs the new release. Android and
iOS builds are not attached. Re-running the workflow replaces the existing
assets.

## Project Structure

```
lib/
├── main.dart                    # App entry point
├── connector/
│   ├── meshcore_connector.dart  # BLE communication & state management
│   ├── meshcore_protocol.dart   # Protocol definitions & frame parsing
│   └── meshcore_uuids.dart      # NUS UUIDs; reference name prefixes (not filters)
├── screens/
│   ├── connect_screen.dart      # Connect a radio: Bluetooth, USB and TCP tabs (home screen)
│   ├── scanner_screen.dart      # Bluetooth tab: device scanning
│   ├── contacts_screen.dart     # Contact list
│   ├── chat_screen.dart         # Direct messaging
│   ├── channels_screen.dart     # Public channels
│   ├── map_screen.dart          # Network visualization map
│   ├── settings_screen.dart     # Device settings
│   └── repeater_hub_screen.dart # Repeater management
├── models/
│   ├── contact.dart             # Contact data model
│   ├── message.dart             # Message data structure
│   └── channel.dart             # Channel definitions
├── services/
│   ├── notification_service.dart      # Local OS notifications
│   ├── message_retry_service.dart     # Automatic message retry
│   ├── background_service.dart        # Background radio connection
│   └── map_tile_cache_service.dart    # Offline map storage
└── storage/
    ├── message_store.dart       # Message persistence
    ├── contact_store.dart       # Contact persistence
    └── unread_store.dart        # Unread message tracking
```

## BLE Protocol

### Nordic UART Service (NUS)

- **Service UUID**: `6e400001-b5a3-f393-e0a9-e50e24dcca9e`
- **RX Characteristic**: `6e400002-b5a3-f393-e0a9-e50e24dcca9e` (Write to device)
- **TX Characteristic**: `6e400003-b5a3-f393-e0a9-e50e24dcca9e` (Notify from device)

### Device Discovery

BLE scanning filters on the Nordic UART Service UUID, so devices with custom names can be found. Known name prefixes in `lib/connector/meshcore_uuids.dart` are reference values, not discovery filters.

### Message Format

Messages are transmitted as binary frames using a custom protocol optimized for LoRa transmission. See the [protocol reference](documentation/ble-protocol.md) for frame definitions.

## Configuration

### App Settings

- **Theme**: System default, light, or dark mode
- **Language**: Use one of 19 languages (English, Chinese, French, Spanish, Portuguese, German, Dutch, Polish, Swedish, Italian, Slovak, Czech, Slovenian, Bulgarian, Russian, Ukrainian, Hungarian, Japanese, Korean)
- **Notifications**: Configurable for messages, channels, and node advertisements; per-channel muting; reply, mark-as-read, and mute actions on Android notifications and watches (reply and mark-as-read in Android Auto when built with `--android-project-arg=androidAuto=true`); mark-as-read and mute buttons on web
- **Battery Chemistry**: Support for NMC, LiFePO4, LiPo, and LiPo HV battery types
- **Message Retry**: Automatic retry with configurable path clearing

### Device Settings

- **Radio Power**: Transmit power adjustment within the connected device’s supported range
- **Frequency**: LoRa frequency configuration
- **Bandwidth**: Channel bandwidth selection
- **Spreading Factor**: Range vs. speed trade-off
- **Flood Scope**: Region selection for channel floods

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) before starting a contribution. Discuss changes in an issue first and base PRs on `dev`.

Run the checks used by CI:

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

### Development Guidelines

- Follow the Flutter style guide
- Use Material 3 design components
- Write clear commit messages
- Test on the platforms affected by your change before submitting PRs

### Code Style

- Prefer `StatelessWidget` with `Consumer` for reactive UI
- Use `const` constructors where possible
- Keep functions small and focused
- Avoid premature abstractions
- Run dart format on all changes before submitting

## Support

For issues, questions, or feature requests, please open an issue on GitHub:
<https://github.com/zjs81/meshcore-open/issues>

## Donate

If you find MeshCore Open useful and would like to support development, you can donate Solana or other Solana tokens:

**Solana Address:** `F15YanjZj96YTBtKJYgNa8RLQLCZkx5CEwogPWkqXeoQ`


**Monero Address:** `453TxnpUqjkJtXxzdjMsrgERNkBRXEGamPbpC45ENrvKAk9tH7kZbxWF82Hz66etgDZyXFPEBU2JUEqhLeJyWt9kBvTVy5m`

**Bitcoin Address:** `bc1qh45x28v8dslcg4v4upmqd9g0mvc3lnyffmyzr5`

Your support helps maintain and improve this open-source project!

## License

MeshCore Open is available under the [MIT License](LICENSE).

## Acknowledgments

- Built with [Flutter](https://flutter.dev/)
- Map tiles from [OpenStreetMap](https://www.openstreetmap.org/)

## SWHID and Archive badge

[![SWH](https://archive.softwareheritage.org/badge/origin/https://github.com/zjs81/meshcore-open/)](https://archive.softwareheritage.org/browse/origin/?origin_url=https://github.com/zjs81/meshcore-open)
[![SWH](https://archive.softwareheritage.org/badge/swh:1:dir:d37a80b06359730864150ad2aeadd46cce9abd55/)](https://archive.softwareheritage.org/swh:1:dir:d37a80b06359730864150ad2aeadd46cce9abd55;origin=https://github.com/zjs81/meshcore-open;visit=swh:1:snp:47656c4b55ab40a689ff8d2f045196725f05096b;anchor=swh:1:rev:0fe250230905fdd05dbedc0f546736990beacf53)
