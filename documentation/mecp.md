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

**Cover the screen** (under it, off by default): a MAYDAY that alerts also sounds the full-screen alarm a team SOS uses, with the decoded message, **Acknowledge and track (Bloodhound)** when it has a position, and **Acknowledge**.

## On the map

Every MECP message with a position, from any channel or DM (muted ones too), is a pin on the map for 24 hours, in its severity's colour (`lib/mecp/mecp_feed.dart`, `lib/team/team_map.dart`). Tap it for who sent it, where, when, and the decoded message.

## To TAK

Received MECP goes to TAK in English (`lib/mecp/mecp_cot.dart`):

- **TAK gateway** (server or multicast, while it publishes): a marker in the severity's colour where the message has a position (stale after 24 hours), and a GeoChat line from the sender, "[#channel] MECP MAYDAY · Injury, Severe bleeding · 2 pax · 39.73920, -104.99030 · …", when GeoChat is on.
- **ATAK plugin** (app mode): the same marker and GeoChat line, put on ATAK's map, and a toast for a MAYDAY. The app sends them as `cotEvent` (bridge message 113); plugins from before it ignore it.

## Sending: SOS as MECP

**Also send an SOS as MECP on** (Team → Go live, off by default): pick a public or regional channel, and an SOS also goes out there once as an MECP MAYDAY anyone can read in any MECP client, `MECP/0/C01 P05 <lat>,<lon> ~<callsign> <note>` (send rescue, at GPS coordinates; without a fix just C01). Cancelling the SOS sends the all-clear there, `MECP/3/R07 ~<callsign>`. The callsign keeps letters, digits and `/`, at most 12; the line fits the channel's limit (MECP's is 200 bytes). Other team alerts (in contact, ring the bell, geofence) stay in the team (`lib/mecp/mecp_compose.dart`).

## Credits

The protocol and reference decoder are CC0. The language packs in `assets/mecp/` are from the MECP project, licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (MECP v1.5.0, mecp-org/MECP `75a8e3d`).
