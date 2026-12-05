# Image Messages

MeshCore Open can send a highly compressed image as channel GRP_DATA packets. Unlike a GIF reference or URL preview, the compressed image bytes travel over the mesh. A compatible recipient reconstructs them locally using the image model.

> **MeshCore Open TAK** sends and draws only [AI sketch HD](#ai-sketch-hd-meshcore-open-tak). MeshCore Open's ~150-byte AI sketch (ft32, described in the sections below) is no longer offered: the photo sheet now offers Mesh photos only, App Settings no longer has its switch or model downloads, and one received from another app reads "Old-style AI sketch: this app only draws AI sketch HD". Its code stays in place, unused, so upstream syncs stay clean.

## Requirements and setup

- Companion firmware version code **11 or later** (identified in the connector as v1.15.0) for the current channel-data layout.
- A native runtime with a working ONNX backend. The web build has no image codec backend, and neither does a native build made without ONNX Runtime (see below).
- The image model bundle installed through App Settings → Image model, and Enable image messages turned on.
- Enough storage for the roughly 1 GB bundle and enough available memory for reconstruction, which can peak above 2 GB. Actual latency and memory usage depend on hardware.

Downloads use the configured Hugging Face model bundle, support resume, and verify file checksums. App Settings shows that bundle as one model row — name, size, and status — the same row used for translation models. Download the model while internet is available. Once installed, encoding and reconstruction run locally; photos are not uploaded for inference. Compatible recipients need the same supported codec/model format.

### Builds without ONNX Runtime

`scripts/onnx.sh off` builds the app with a pure-Dart stub in place of `flutter_onnxruntime`, so no platform downloads or bundles ORT ([how to build](../README.md#building-without-onnx-runtime)). In that build image messages are unavailable, exactly as on web: the image button and Settings explain that the build has no ONNX Runtime, the model cannot be downloaded, and received images cannot be reconstructed. `scripts/onnx.sh on` restores the default build. The app detects the stub because its `OnnxRuntime()` constructor throws (`imageCodecRuntimeAvailable` in [image_codec_backend.dart](../lib/services/image_codec_backend.dart)).

## Send an image

1. Open a chat, tap **⊕**, then **Send a photo**, and choose **AI sketch**. (MeshCore Open TAK no longer has a separate **Send low-res image over radio** entry; received images still show.)
2. Pick a photo from your gallery.
3. Wait for the preview. The sheet shows **What recipients see**: the photo encoded and then decoded on your device, which is the picture recipients reconstruct. Switch to **Original** to compare.
4. If the reconstruction got something wrong, tap **Try another version**. Each version encodes the whole photo with a tiny, invisible change of framing, and the model reconstructs each one a little differently. Tap the version you want to send; the packet count and time on air follow your choice. Up to six versions can be made, one at a time.
5. Review transmitted bytes, packet count, and estimated send duration. Estimates use the current radio settings and are unavailable if those settings are unknown.
6. Choose whether to include a recovery packet, then send. The chat shows per-packet progress, and your own copy of the image shows the version you chose.

After sending, your image shows how many times repeaters were heard passing it on, like a channel message (Packet info lists each packet). If repeaters passed on some packets but not others, the missing ones are sent once more automatically.

On a device that cannot decode, the sheet shows the original photo with a note instead, and versions are not offered. Each new version costs one encode and one decode, so it can take a few seconds on older phones.

The current build ships one quality/model setting: **ft32**, with a 512×512 codec reconstruction and metadata used to restore a supported aspect ratio. Reserved rate/resolution codes are not additional selectable quality options.

The result is a lossy, AI-reconstructed image and can differ materially from the original. It is labeled accordingly. Send confirmation describes companion acceptance of packets, not end-to-end proof that every recipient reconstructed the image.

## Receive, reconstruct, and save

Chunks are reassembled into an image entry in channel chat. An image's chunks carry only the first 2 bytes of its sender's key, so the bubble names the sender from your contacts or the nodes you've heard. MeshCore Open TAK also sends the sender's name in a small packet of its own just before an AI sketch (HD or not), so receivers running Open TAK show the name even for a sender they've never heard advertise. Images from other apps, from senders you haven't heard, still read "Node 2108". A partially received stream is retained for up to 60 seconds before expiry. An optional XOR parity packet can recover **one missing data chunk**, provided the parity and other required chunks arrive; it does not guarantee delivery.

With Process images automatically enabled, complete images are queued for local reconstruction. Automatic decoding runs only while the app is in the foreground, one image at a time, with at most 3 images queued; when more arrive, the newest 3 are kept and the rest wait for a tap. Otherwise, tap an image entry to process it. Download/enable the model if prompted. A failed reconstruction can be retried; missing chunks and inference errors are different failures.

Tap a reconstructed image to inspect it. Long-press or right-click its chat bubble for Copy (copies sender, timestamp, byte/packet summary, and the AI-reconstruction caption when decoded), Packet info, Delete, and Save (available once decoded). Copying raw image pixels to the clipboard is not supported—use Save image to export or share the PNG with its provenance caption—and AEIC images cannot be re-sent by pasting text into the composer because they travel as binary `GRP_DATA` chunks. Deletion is local. Encoded streams and reconstructed images are persisted in application storage, capped at 200 images, 64 MB, and 30 days, plus a limit of 400 image entries (including ones waiting to be decoded and your own sent images once their data has expired). When the cap is reached, the oldest reconstructed images are evicted first and show "Image no longer stored"; they can be decoded again while their small encoded stream remains. Past 30 days the stream is removed too.

## Other image features

[GIFs and URL image previews](additional-features.md#url-image-previews) transmit references and fetch image content over the internet. They do not use this mesh image transport.

## Implementation reference

[image_chunk_transport.dart](../lib/services/image_chunk_transport.dart) defines the wire layout, capacities, metadata, and recovery algorithm. The current transport uses command 62, response 27, and data type `0xAE1C`. See the [protocol reference](ble-protocol.md#regions-and-image-data) and [fixture regeneration guide](../tools/aeic/README.md).

## Mesh photo detail (MeshCore Open TAK)

Mesh photos (AV1, formerly "VOX photos") come in three sizes. The encoder picks the resolution and quality that look best within each byte budget:

| Choice | Bytes | Packets | Air at 250 kHz SF7 | |
|---|---|---|---|---|
| Standard | 2.7 KB | 18 | ~3 s | Default |
| More detail | 5.5 KB | 36 | ~5 s | |
| Sharp | 11 KB | 71 | ~11 s | About twice the resolution |

Sharp is meant for a fast MediaMesh preset. Wadamesh radios need the build that accepts up to 96 packets per photo to show it (older builds take 64).

**In plain words.** A Mesh photo goes out as a short text, `VI1:<id>:14:<packets>:<aspect> IMAGE`, then any caption. The word `IMAGE` tells people on clients that don't know the code what it is, like a talk's `PTT`; a Mimi voice message says `VOICE`. A Codec2 voice message (`VE3:`) stays bare, because MeshCore SAR, where that format comes from, can't play one with anything after it. Older versions of the app and Wadamesh TAK show the word as part of the caption.

**On every app.** Mesh photos are sent and shown on Android, Windows, macOS and
Linux. On a computer, the photo button opens a file chooser (there is no
camera there). The encoder is libaom, built for each platform from the same
pinned source:
- Android: `libvox_av1.so` in the APK.
- Windows: `vox_av1.dll` beside the app.
- Linux: `lib/libvox_av1.so` in the bundle.
- macOS: the `vox_av1` pod, universal (arm64 + x86_64). Intel Macs encode
  more slowly, without SIMD.

The source is `third_party/vox_av1/vox_av1.c`.

**Voice messages on a computer.** Recording uses the computer's microphone:
- Windows: works as it is.
- macOS: asks for microphone permission the first time.
- Linux: needs PulseAudio's tools (`sudo apt install pulseaudio-utils`, which
  works with PipeWire too).

Voice uses Codec2, which the Windows, macOS and Linux builds include.

## Video messages (MeshCore Open TAK)

Send a short clip from the chat's **+** menu: **Send a video**, then record one or choose one from the gallery. The sheet shows and plays exactly what the receiver will get, sound included.

| Choice | Bytes | Packets | Longest clip | Air at 250 kHz SF7 |
|---|---|---|---|---|
| Quick | 11 KB | 71 | 6 s | ~11 s |
| Clear | 22 KB | 141 | 10 s | ~23 s |
| Max | 38.5 KB | 247 | 15 s | ~40 s |
| SuperMax | 3 × 38.5 KB | 3 × 247 | ~4.5 s | ~2 min |

Max is the same size as a Super Sharp photo: the most one transfer can carry. Clips are small (a 10 s clip at Max is about 160×120 at 12 frames a second) and the app picks the size and frame rate for the length and choice. The sound is coded like a voice message (Mimi, or Codec2 without the Mimi model); turn **Sound** off to give the picture all the bytes. A longer clip sends its first part. **SuperMax** is four times Max's resolution at Max's frame rate: frames 512 px on the long side (Max's largest is 256), at 12 frames a second. One Max-sized transfer holds only about 1.5 s of that, so SuperMax goes in up to three transfers ("parts"), each Max's size: about 4.5 s in all. Each part is a run of the clip coded on its own, so the bubble plays the first part as soon as it is in and carries on into the next as it arrives (it waits on the last frame, with a spinner, if it gets there first). The first part is the one announced; it holds the thumbnail, all the sound and the other parts' packet counts, and after it the app asks for the second part, then the third, the same way (with **Fast MediaMesh** on, for both at once, so the sender goes straight from one to the next) (tap **Get the rest** if a part stalls). A clip short enough for one part is sent as before. The clip is read again at that size the first time SuperMax is chosen. SuperMax clips need this version of the app to play; older versions say the video isn't in a format they read.

Before encoding, **Steady and clean up** (on by default) takes out hand shake and camera grain, so the bytes go to the scene; on a shaky test clip it halved the size at the same quality. It trims up to 6% from each edge to steady a shaky clip and adds nothing. When the clip has faces or text, **Sharpen faces and text** spends more of the bytes on them and softens the background slightly, as for photos.

**AI views when watching (display only).** The full-screen player has two switches, remembered for next time:

- **Smooth motion** makes up the frames in between the ones that were sent (RIFE 4.9, about 21 MB, downloaded once), so a 6 or 12 fps clip plays at about 24. The in-between frames are guesses: fast movement can smear or warp. The player says so while it's on.
- **Enhance** sharpens every frame 2x with the photo enhancer (Real-ESRGAN, about 5 MB). It can invent detail, and fine detail can shimmer from frame to frame. The player says so while it's on.

Both run on the phone after the clip has arrived and can take a while on long clips (a progress bar shows). The clip as received is what's kept and forwarded; the chat bubble always plays it as sent.

A video goes out as `VV1:<id>:15:<packets>:<seconds> VIDEO`, then any caption, and travels like a photo, on MediaMesh where photos go there. The bubble shows the first frame as soon as the first two packets arrive; tap to download, tap again to play, or open it full screen. Videos are sent from Android and iPhone (record or pick) and from Windows, macOS and Linux (pick a file; Linux reads it with the `ffmpeg` program, which needs to be installed), and play on every app that shows Mesh photos. Wadamesh standalones and older versions of the app show the text.

**Data Audio** (App Settings → Image messages; off by default): a photo or video arriving sounds like a 2400 bps modem: Mesh photos and videos, and AI sketch HD photos (each new packet the reassembler takes, `ImageStreamReassembler.onPacket` in `main.dart`). Its first packet plays the connect handshake (the 2100 Hz answer tone, then the warble), and every new packet after it a short burst of its own bytes, sent as a V.22bis modem would (scrambled, 16-QAM at 600 baud on the 2400 Hz carrier, the other side's idle carrier at 1200 Hz under it). Bursts that would start more than 2 s late are dropped, so the sound keeps up with the radio, and it stays quiet while you record or a voice clip plays (`lib/vox/modem_sound.dart`).

## Voice restorer (MeshCore Open TAK)

Codec2 sounds buzzy and robotic, and it carries speech only up to 4 kHz, so
the "s", "f" and "t" sounds and the air in a voice are missing. With the **AI
voice restorer** downloaded, Codec2 clips play with the whole voice rebuilt, at
48 kHz.

- **Turn it on.** It's fetched on Wi-Fi the first time the app opens. Or: voice
  settings (the voice diagnostics sheet) → **AI voice restorer** → **Get**
  (about 28 MB, once). Then **Restore Codec2 voice (AI)** switches it on and
  off; long-press it to delete the model.
- **What it changes.** Only playback on this device. The sound is generated by
  the model from what Codec2 carried, so it can be slightly wrong. The clip
  that's stored, served to others and forwarded is unchanged, and the record
  sheet's preview plays what radios will hear, without the restorer. Mimi clips
  are already wideband and play as they are.
- **Model.** LavaSR's bandwidth-extension enhancer (a Vocos network,
  Apache-2.0, Yatharth Sharma, from the ONNX export by Topping1/LavaSR-ONNX),
  fine-tuned on Codec2 itself with `tools/voice-training` (VCTK speech,
  CC-BY-4.0, 378,673 steps). `scripts/models/voice_bwe_to_onnx.py` wraps it
  with its signal processing (6x upsampling, STFT, mel features and the inverse
  STFT; the 4 kHz merge off) into one graph that takes 8 kHz samples and
  returns 48 kHz. It is published as the `voice-restorer-onnx-v1` release,
  checked by SHA-256.
- **How long.** ONNX Runtime on the CPU, about 20x faster than real time on two
  cores, so a 20-second clip takes a second or so before it plays; the result
  is kept with the clip's decoded audio.
- **Where.** Android, Windows, macOS and Linux. Not on the web build.
- **It replaced the voice enhancer**, which only filled in the treble
  (`voice-bwe-onnx-v1`). Phones that had downloaded it delete it.
- **Training your own.** `tools/voice-training` is a kit for a gaming PC (on
  Windows, unzip it and double-click START.bat). It trains the restorer, and
  the tiny net Wadamesh TAK standalones can use for Brighter voice.

## Saving a Mesh photo (MeshCore Open TAK)

**Save photo** is in a photo message's long-press menu (once it has fully
arrived) and as the save button in its full-screen viewer. Phones get the share
sheet (Save Image on iOS; Photos, Files or another app on Android); desktops
get a save dialog. It saves a PNG at the photo's received size, with its
caption as the share text.

From the viewer it saves the view on screen. An enhanced view (below) is saved
as `meshcore-photo-ai-enhanced-….png`, with "AI-enhanced from a mesh photo:
details may be invented." as its share text, so it never passes for the photo
as sent; the photo as sent is `meshcore-photo-….png`.

## Enhance (MeshCore Open TAK)

In the full-screen viewer of a Mesh photo, the sparkle button shows the photo
**enhanced** by an AI super-resolution model on the phone or computer: 4x, for
every level up to Super Sharp, so a Super Sharp photo (1024 pixels on the long
side) comes out about 4K (4096 pixels). Nothing more is sent over the mesh.
Tap it again for the photo as sent.

**Sharp and Super Sharp photos open enhanced** on their own (a photo of 50 or
more packets) once the model is on the device: the photo shows as sent with
"Enhancing… N%" while it works, then the enhanced view. Without the model they
open as sent; nothing is downloaded without asking.

- **Model.** Real-ESRGAN `realesr-general-x4v3` (BSD-3-Clause, Xintao Wang),
  about 5 MB, downloaded the first time from this repo's `upscale-onnx-v2`
  release after a prompt, and checked by SHA-256. A device that has v1 (no 2x
  output) fetches v2 on its own. `scripts/models/realesr_to_onnx.py` rebuilds
  the file from the authors' weights without PyTorch, and the **Photo enhancer
  model** workflow publishes it.
- **What it changes.** Only what the viewer shows, and what Save saves from
  it. The stored photo, the chat bubble and a forwarded photo stay as received. The enhanced view is labelled
  "AI-enhanced view: details may be invented": the model sharpens edges and
  textures, and small text, faces and numbers can come out wrong.
- **How.** ONNX Runtime on the CPU, in 160-pixel tiles with 32 pixels of
  overlap, so memory stays small and the tiles join without seams. Photos take the
  model's full 4x output (`output`); the 2x output (`output_x2`, 2x2
  averaged) is for video frames. The work is the same either way; a Super
  Sharp photo takes some seconds and its 4K result about 50 MB of memory
  while it's open.
- **Where.** Android, Windows, macOS and Linux. Not on the web build.

## AI sketch HD (MeshCore Open TAK)

> The photo picker no longer offers AI sketch HD: photos go out as Mesh photos. Received AI sketch HD photos are still drawn, and "ask for the rest" still works; the sending code stays in place, unused.

AI sketch HD was MeshCore Open TAK's other photo option beside Mesh photos, AEIC-SE at the `ft2` rate point (it replaced the ~150-byte AI sketch). A 512×512 photo becomes about 1–2 KB (8–15 packets with parity), far closer to the original than the old AI sketch, at roughly half a Mesh photo's airtime. A received one whose model isn't downloaded reads "AI sketch HD received: download the model to see it", and **Set up** opens the AI sketch HD screen; where the app has no codec (the web), it reads "AI sketch HD can't be drawn on this device".

- **Codec.** [mikecarper/AEIC](https://github.com/mikecarper/AEIC/tree/main/mobile)'s ncnn program, built for arm64 by `tool/build_aeic_hd_android.sh` and shipped in the APK. It loads one model stage at a time, so decoding peaks around 550 MB rather than the ONNX decoder's ~2.2 GB, but takes minutes rather than a second. ncnn is built with CPU-specific fast paths off so every phone computes the entropy model identically.
- **Model.** About 1.9 GB (1,052 files), downloaded from App Settings → Image messages → AI sketch HD (or the received photo's **Set up**). It is a GitHub release (`aeic-ncnn-ft2-512-v1`) built by `.github/workflows/aeic-ncnn-models.yml` from the authors' `AEIC_SE_ft2.pkl`, SD-Turbo's UNet and AdcSR's half decoder. **Check this device** encodes the export's sample photo and requires byte-identical output to the reference codec, then decodes it and compares against the reference picture.
- **iPhone.** iOS doesn't let an app start a program, so the iPhone app links the same program in as a library (`tool/build_aeic_hd_ios.sh`, `third_party/aeic_hd`) and runs it on a background isolate (`lib/vox/aeic_hd_ios_ffi.dart`): its `main` is renamed and called with the same arguments, its output goes to a log file the app reads for progress, and each model stage runs in-process as on Windows. Cancelling takes effect at the next model stage. The model pack is kept out of iCloud and device backups. `.github/workflows/aeic-hd-ios.yml` runs the self-test on the same in-app code built for a Mac, and checks the iPhone build carries it.
- **Where it runs.** Android, iPhone, Windows, macOS and Linux (x86_64). The desktop apps carry the same codec program, built by `tool/build_aeic_hd_desktop.sh` with every CPU-specific fast path off (SSE2 only on x86, plain NEON on ARM), so a computer's photos encode byte-identical to a phone's; on Windows each model stage runs in the app's codec process rather than a child of its own. `.github/workflows/aeic-hd-desktop.yml` runs the self-test above on all three. A computer draws a received photo in one to two minutes.
- **Wire.** Same image messages (channel GRP_DATA, OTP DMs). Rate code 2 in the chunk-0 metadata byte marks AI sketch HD, so receivers route it to this codec; builds without it report an unsupported format. The payload is the reference bitstream without its 12-byte size header. Partial images are now kept for 3 minutes, because an HD photo on a slow preset takes more than a minute to arrive.
- **Getting the rest.** A receiver missing packets asks for them on MediaMesh, and whoever holds the whole photo resends just those (`lib/vox/aeic_hd_repair.dart`). The app does this by itself: when a photo times out incomplete, or no packet of it has come for 45 seconds, it asks, one photo at a time, waiting 10 s, 30 s, 1 min, 2 min and then every 5 min between tries, until the photo is whole. It waits while the radio is disconnected, keeps going after a restart (the packets it had are saved), and stops after six tries in a row that bring no new packet (about a quarter of an hour), or for photos more than a day old. A resent packet only fills a photo this phone is missing pieces of: answers to someone else's request, for a photo already here or never here, are ignored. Before, once the finished photo had been forgotten (3 minutes), each answer made another copy of it in the chat, so one phone retrying every 5 minutes filled #mediamesh with the same photo. The bubble shows "Getting the rest automatically · try N" with **Stop**; **Ask for the rest** (on the bubble, or in its long-press menu) asks at once and starts it again.
- **Not on radios.** Wadamesh ignores AEIC image messages of either kind.
