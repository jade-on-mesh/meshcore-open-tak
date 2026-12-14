# Image Messages

MeshCore Open can send a highly compressed image as channel GRP_DATA packets. Unlike a GIF reference or URL preview, the compressed image bytes travel over the mesh. A compatible recipient reconstructs them locally using the image model.

> **MeshCore Open TAK** sends and draws only [AI sketch HD](#ai-sketch-hd-meshcore-open-tak). MeshCore Open's ~150-byte AI sketch (ft32, described in the sections below) is no longer offered: the photo sheet now offers Mesh photos only, App Settings no longer has its switch or model downloads, and one received from another app reads "Old-style AI sketch: this app only draws AI sketch HD". Its code stays in place, unused, so upstream syncs stay clean.

Image messages are not available in the web app ([why](#not-in-the-web-app)).

## Requirements and setup

- Companion firmware version code **11 or later** (identified in the connector as v1.15.0) for the current channel-data layout.
- A native runtime with a working ONNX backend. A native build made without ONNX Runtime has none (see below).
- The image model bundle installed through App Settings → Image messages, and Enable image messages turned on.
- Enough storage for the roughly 1 GB bundle and enough available memory for reconstruction, which can peak above 2 GB. Actual latency and memory usage depend on hardware.

Downloads use the configured Hugging Face model bundle, support resume, and verify file checksums. App Settings shows that bundle as one model row — name, size, and status — the same row used for translation models. Download the model while internet is available. Once installed, encoding and reconstruction run locally; photos are not uploaded for inference. Compatible recipients need the same supported codec/model format.

### Builds without ONNX Runtime

`scripts/onnx.sh off` builds the app with a pure-Dart stub in place of `flutter_onnxruntime`, so no platform downloads or bundles ORT ([how to build](../README.md#building-without-onnx-runtime)). In that build image messages are unavailable: the image action and Settings explain that the build has no ONNX Runtime, the model cannot be downloaded, and received images cannot be reconstructed. `scripts/onnx.sh on` restores the default build. The app detects the stub because its `OnnxRuntime()` constructor throws (`imageCodecRuntimeAvailable` in [image_codec_backend.dart](../lib/services/image_codec_backend.dart)).

### Not in the web app

The web app hides the image message switch and model in App Settings and the image action in channel chats, and it ignores image packets it receives, as the apps do with the switch off. The image model is a download of about 1 GB, and reconstructing an image needs about 2.2 to 2.4 GiB of memory, more than browsers handle well. This may be checked again later.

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

Tap a reconstructed image to inspect it. Long-press or right-click its chat bubble (or click **More options** beside it with a mouse) for Copy (copies sender, timestamp, byte/packet summary, and the AI-reconstruction caption when decoded), Packet info, Delete, and Save (available once decoded). Copying raw image pixels to the clipboard is not supported—use Save image to export or share the PNG with its provenance caption—and AEIC images cannot be re-sent by pasting text into the composer because they travel as binary `GRP_DATA` chunks. Deletion is local. Encoded streams and reconstructed images are persisted in application storage, capped at 200 images, 64 MB, and 30 days, plus a limit of 400 image entries (including ones waiting to be decoded and your own sent images once their data has expired). When the cap is reached, the oldest reconstructed images are evicted first and show "Image no longer stored"; they can be decoded again while their small encoded stream remains. Past 30 days the stream is removed too.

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

**Data Audio** (App Settings → Image messages; off by default): a photo or video arriving sounds like a 2400 bps modem: Mesh photos and videos, and AI sketch HD photos (each new packet the reassembler takes, `ImageStreamReassembler.onPacket` in `main.dart`). Its first packet plays the connect handshake (the 2100 Hz answer tone, then the warble), and every new packet after it a short burst of its own bytes, sent as a V.22bis modem would (scrambled, 16-QAM at 600 baud on the 2400 Hz carrier, the other side's idle carrier at 1200 Hz under it). Each burst is the packet's first 0.45 s (135 bytes), and bursts that would start more than 2 s late are dropped, so the sound keeps up with the radio. It stays quiet while you record or a voice clip plays (`lib/vox/modem_sound.dart`).

**Play every byte** (under Data Audio, off by default) plays all of each packet's data at the modem's own 300 bytes a second, as a real modem would have sent it: a photo of a few KB is 10 to 15 seconds of modem hiss after the handshake. Packets that arrive faster than that wait their turn, up to 30 s behind the radio before one is dropped.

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

## MCOimg (v3 raster and v4 vector/text)

MCOimg is a second, independent image format for icons, pixel art, diagrams,
annotations and simple illustrations. It is **not** an AI reconstruction: MCOimg
v3 is a lossless indexed raster and MCOimg v4 is an editable vector/mixed
document. It needs no model download, no ONNX runtime and no network, so it is
available in the web app too. AEIC (above) remains the choice for photographs;
the app never silently switches between AEIC and MCOimg.

### Wire format

- **Binary channels:** one `GRP_DATA` packet (`0x06`) through companion command
  `62` / response `27`, app data type `0x0120`, MCOimg content subtype `0x01`,
  format version nibble `0x03` (v3) or `0x04` (v4). The app payload is
  `senderNameLen(uleb128) | senderName(utf8) | subtypeVersion(1) | body`.
- **Text fallback and direct messages:** a standalone whole-message token,
  `im3:` + Base91(`0x13 | v3Body`) or `im4:` + Base91(`v4Body`). Text images
  travel as ordinary channel or direct messages with the usual delivery, ACK and
  routing behaviour.

A message is only treated as an image when the **entire** message is a valid
token. Captions, links, extra words, surrounding whitespace or invalid Base91
leave the message as ordinary text. The encoded text is opaque: it is never
re-compressed (SMAZ), transliterated (Cyr2Lat), translated or linkified, and the
same rule applies to every retry of one logical send.

### Single-packet budgeting

MCOimg sends **exactly one application packet per image**: no fragmentation, no
parity packet and no separate marker message. (A single application packet is
not a single physical transmission — existing DM retries and repeater
forwarding still apply, and no image-specific retries are added.)

- The binary channel budget is **163 bytes** of channel app payload, minus the
  ULEB128 sender-name length, the UTF-8 sender-name bytes and the one subtype
  byte. The spec and newer firmware (`MAX_GROUP_DATA_LENGTH`) allow 165, but
  v1.15 companion radios (172-byte frames) refuse to send, and silently drop
  on receive, channel data over 163 bytes, so the app stays at 163 for every
  radio. Until the radio
  name is known the budget assumes a 31-byte name (as channel text does) and
  binary Send stays disabled; an empty name is never sent.
- Text budgets come from the shared protocol helpers for channel text and direct
  messages. Base91 length depends on the encoded bits, so fit is always judged on
  the final string length, never an expansion ratio.
- The airtime is a **local one-packet estimate** for this radio's settings
  (unknown when they are not known). It counts the whole packet: header and
  path length (2 bytes), region transport codes on a scoped flood (4), path
  bytes on a direct DM route, the channel hash (1) or DM destination and source
  hashes (2), the MAC (2) and the encrypted plaintext padded to 16-byte blocks.
  The plaintext is `dataType(2) | length(1) | app payload` for binary images,
  `timestamp(4) | flags(1) | "name: " | token` for channel text and
  `timestamp(4) | flags(1) | token` for DMs.
- Oversize images cannot be sent: the preview shows the bytes over the budget
  and "Does not fit" instead of a packet count.

### Creating and sending

1. In a chat, tap **+** and choose **Draw image (MCOimg)**.
2. Draw on the canvas (see [Editor](#editor)) or **Import a picture**. The
   import refuses files over 40 MB and checks the size a picture declares
   before decoding it: large JPEGs are decoded at a reduced scale, other
   formats over about 16 million pixels are refused. Only the first frame of
   an animation is used, and JPEG orientation is applied. The import screen
   offers:
   - **Crop**: drag the rectangle or its corners; the shape is locked to the
     picture's (Original), Square, or Free.
   - **Size and colors**: the longest side (8–256), every reference palette
     by name, **Pixel art** scaling (nearest pixel, exact colors) or
     **Photo** scaling (area average), and optional dithering. A picture with
     64 colors or fewer starts as pixel art, in the smallest palette that
     holds every one of its colors exactly, when there is one; other pictures
     start as photos at 64 pixels.
   - **Transparency**, for pictures with see-through pixels: MCOimg pixels are
     either fully transparent or solid, so partly see-through pixels become
     transparent below the chosen opacity, or everything is blended onto a
     background color. Opaque pixels never use the transparent color.
   - **Preview**: the cropped original beside the decoded result, with its
     size, palette, version, transport, bytes and estimated one-packet
     airtime. The preview updates in the background a moment after each
     change.

   The import keeps the chosen palette and size when they fit. When they
   don't, it tries the same colors in a smaller palette, then fewer colors or
   a smaller size, picks the closest-looking result that fits, and says which
   it used. **Try harder** searches with stronger compression until you cancel
   it. If nothing fits, the preview shows how many bytes over it is; **Use in
   editor** still takes the picture into the editor to simplify, and in
   channels **Send as a photo instead** switches to the photo sender.
3. Choose **Preview & send**. The preview encodes in the background and picks
   the smallest valid equivalent encoding for the transport: binary channel
   data when the radio supports it (firmware code 11+), otherwise `im3:`/`im4:`
   text — and in direct messages always text. Pure raster drawings get v3 and
   v4, preferring v3 on a tie. Drawings with lines, shapes or text are sent as
   v4 so they stay editable; **Flatten to v3** turns them into pixels and is
   only used when picked.
4. The preview lists the format, transport, bytes used, packet count and
   estimated airtime. The quick (Normal) encoding can be sent as soon as it
   shows. On phones and desktop a stronger (High) encoding keeps running in the
   background and replaces it if it is smaller before you send; it can take a
   long time and is stopped when the preview closes. The preview re-encodes
   when the radio name, connection or transport changes, and Send stays
   disabled while encoding, while the image does not fit, or if the encoded
   bytes don't decode back. An image that does not fit offers **Optimize to fit**,
   which returns to the editor with the smaller version.
5. Send re-checks the size against the current connection, gives the image a
   fresh nonce and emits exactly one channel datagram or one text message.
   **Keep editing**, a refused send or a radio error returns to the editor
   with the drawing kept; a snackbar says what happened. Nothing is resent
   automatically. A binary channel image shows as pending in the chat and is
   marked sent or failed when the radio answers; a failed one offers
   **Retry**, which sends the same image again with a fresh nonce. Leaving the
   editor with changes asks before discarding the drawing.

### Editor

A new drawing starts at 16 × 16 pixels in the Master 16 palette; the 128 × 128
preset suits shapes and text. **Canvas size** offers 8–256 presets and any
width × height from 1 to 256; existing pixels are resampled and shapes scale
with the canvas. **Palette** lists every reference palette by name with its
colors; switching moves pixels and shapes to the nearest colors of the new
palette. An imported picture keeps its original, so size and palette changes
re-quantise from it until you paint on the pixels.

- **Pixel tools:** pencil (a fast stroke leaves no gaps, a tap paints one
  pixel), eraser, fill bucket (exact color match) and eyedropper (picks the
  color shown: a shape on top, else the pixel). The eraser makes pixels
  transparent: the first erase reserves one unused palette color as the
  transparent color and removes the canvas background, so v3 and v4 show the
  same see-through pixels. If every palette color is already in the picture,
  the eraser says so.
- **Shape tools:** dot, line, rectangle, ellipse (drag its box), path (tap the
  corners, then **Finish path** or Enter) and curve (a quadratic curve whose
  depth can be changed or flipped once selected). New shapes use the line
  color, fill color (or no fill), line width and **Closed shape** option.
- **Text:** tap to place a text box; set the text, size, alignment and box
  width. Text is checked with the MCOtxt encoder as you type. Tap existing
  text with the text tool, or select it, to edit it. Glyphs are not sent, so
  other apps may draw the letters differently.
- **Select and move:** tap a shape to select it, drag to move it, and use the
  bar under the canvas to recolor it (pick a swatch), change its width, hide,
  reorder or delete it. **Layers** (a sheet on phones, a side panel on wide
  screens) lists the pixel layer and every shape top first; the pixel layer
  can sit above or below any shape. Hidden layers stay editable but are not
  sent.
- **Custom color** mixes any RGB color and shows the nearest palette color
  it maps to. Drawings with shapes or text may use at most 64 colors (the v4
  limit); the editor refuses a 65th.
- Every gesture or action is one undo step. Pinch, the scroll wheel or the
  zoom buttons zoom; two fingers, the middle or right mouse button or the
  **Move view** tool pan; **Fit to view** resets. The pixel grid can be turned
  off in the menu. **Clear** and leaving with changes ask first.
- Keyboard: Ctrl+Z undo, Ctrl+Shift+Z or Ctrl+Y redo, Delete removes the
  selection, Enter finishes a path, Esc deselects, 0 fits the view, + and −
  zoom, and one key per tool (V select, H move view, B pencil, E eraser,
  G fill, I eyedropper, D dot, L line, R rectangle, O ellipse, P path,
  C curve, T text).
- Under the canvas the editor shows the drawing's encoded size, measured in
  the background a quarter second after each change: for example
  `MCOimg v3 · 48 / 160 bytes · fits` or `… · 12 over` for the chat's
  transport, or only the body size when opened without one. When the drawing
  does not fit, **Optimize to fit** offers a smaller version as one undoable
  change.

### Receiving and viewing

Binary MCOimg images are decoded from the `0x0120` envelope and shown in the
channel with the sender, time, hop count and SNR; text images are recognised
from their stored `im3:`/`im4:` token, in channels and direct messages alike.
Only a message that is exactly one token and decodes fully counts as an image;
anything else, including a malformed token, stays ordinary text. A token or
binary image in a format this version can't draw (an unknown version or codec
feature) shows "Unsupported image format", with the original text kept for
text images.

Thumbnails keep the picture's shape over a transparency checkerboard. Tap one
to open it full screen, where you can pinch or scroll to zoom. Images can be
saved as PNG (a save dialog on desktop, the share sheet elsewhere) and copied
as their standard `im3:`/`im4:` text, also for binary images, so other MCOimg
clients can paste them. A v4 image sent as a reply shows "Reply to <name>".
Raster images sample nearest-neighbour; vector documents are drawn with the
specified geometry and clipping. Each image is decoded once and cached; saved
history decodes in the background.

Received images follow channel text: they count as unread, notify as "Image
received" (never the encoded text), respect mute and mentions-only, and show as
"Image" in the channel list preview and count when sorting channels by latest
message. The
message filter treats images as images, not words: text rules, repeat
detection and learned spam never hide them, but a sender rule hides images
from that sender name. Image tokens are never translated.

Your own binary images appear in the chat at once with their local send
status; a send that fails stays in the chat marked "Not sent" with a Retry
button. Binary images are saved per radio with the channel's history:
channel-history backups include them, and deleting the channel removes them.

The envelope sender name is a claimed display name, not a public-key
authenticated identity, and is not matched to a contact by name. Received
binary data is untrusted: the decoder applies size and work limits and a
malformed or unsupported stream shows a placeholder instead of crashing. V4 is
experimental; its reference implementations may change incompatibly, and text
figures and antialiasing can look different across compatible clients.

### Provenance and limitations

The v3/v4 codecs and the MCOtxt runtime are vendored from an MIT-licensed
upstream fork at a pinned revision; see
[third_party/mcoimg/NOTICE.md](../third_party/mcoimg/NOTICE.md). MCOtxt language
tables for EN, RU, UK, BE, DE, FR and IT are bundled and work offline. The
effective `GRP_DATA` capacity on real firmware, the MCOtxt table hashes, and
cross-client appearance must be verified on hardware; this document does not
claim untested interoperability.
