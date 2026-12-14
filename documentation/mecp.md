# MECP emergency messages

[MECP](https://github.com/mecp-org/MECP) (Mesh Emergency Communication Protocol) is a compact plain-text format for emergency and status messages on LoRa meshes, read by several clients (MeshCore Companion, mesh-client, Wadamesh's MECP app, REM, MeshCore TAK Bridge). A message is one line of at most 200 bytes:

```
MECP/<severity>/<codes> [freetext]
MECP/0/M01 M06 2pax 39.7392,-104.9903
```

That one is MAYDAY: injury and severe bleeding, two people, at 39.7392, -104.9903.

## Reading MECP

A channel or direct message that is an MECP line shows decoded in its bubble (`lib/widgets/mecp_card.dart`):

- **Severity** as a coloured tag: MAYDAY (red), URGENT (orange), SAFETY (amber), ROUTINE (blue). A message with code D01 also carries a **DRILL** tag.
- **Each code** in plain language, in the app's language when MECP has a pack for it (21 languages; others show English), with the code beside it. A code the pack doesn't know shows "Unknown code".
- **What the freetext carries**: people (`2pax`), position (tap it for the map), time (`@0630`, in the sender's local time: the message has no time zone), ETA (with code R03), callsign (`~OE7ABC`), reference (`#basecamp`), app designator (with a Private Use `U` code), and the language hint.
- **The rest of the freetext** as written.

Decoding follows MECP v1.5.0 (`lib/mecp/mecp.dart`, a port of the reference decoder) and passes the spec's 143 conformance vectors (`test/mecp/`).

## MAYDAY alerts

**MECP MAYDAY alerts** (App Settings → Notifications, on by default): an MECP MAYDAY in a channel or direct message alerts like a team SOS, at alarm importance, with the codes, people and position in the notification. It alerts even in a channel set to Mentions only, but not in a muted channel, and not for a drill (D01). A sender's MAYDAY alerts at most once a minute.

## Not yet

Passing decoded MECP to the TAK gateway and ATAK plugin, and sending MECP (for example with SOS on a public channel), are not done yet ([#305](https://github.com/jade-on-mesh/meshcore-open-tak/issues/305)).

## Credits

The protocol and reference decoder are CC0. The language packs in `assets/mecp/` are from the MECP project, licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (MECP v1.5.0, mecp-org/MECP `75a8e3d`).
