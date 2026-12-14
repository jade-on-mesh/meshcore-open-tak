// MeshCore Open TAK - how long a photo or voice transfer waits at its edges.
//
// Mirrored in Wadamesh (src/ui-touch/VoxFetch.cpp), which must make the same
// calls so a T-Deck and a phone behave alike.

import 'dart:math';

/// How long after posting a photo's announcement on a channel the push to the
/// radios in range starts: long enough for the announcement to have gone out
/// on the main mesh and been heard by them (one airtime, plus the radio's
/// queue and the listener's handling), and no longer.
///
/// [announceAir] is the announcement's airtime on the main mesh, or null when
/// the radio's settings aren't known.
Duration voxPushLead(Duration? announceAir) {
  if (announceAir == null) return const Duration(milliseconds: 1500);
  final ms = announceAir.inMilliseconds + 500;
  return Duration(milliseconds: ms.clamp(700, 1500));
}

/// After the last packet the sender meant to send has arrived with some
/// missing: how long to wait for stragglers before asking for the gaps.
///
/// Packets that came straight from the sender ([relayed] false: every one
/// heard at 0 hops) arrive in order, so once the last is in, the rest are
/// lost. Relayed ones can still be on their way through a repeater.
Duration voxGapRequestDelay({
  required bool relayed,
  required Duration packetGap,
  required Duration zeroHopGap,
}) => relayed
    ? packetGap + const Duration(milliseconds: 1000)
    : zeroHopGap + const Duration(milliseconds: 400);

/// While packets are flowing: how long without one before the transfer
/// counts as stalled (its tail lost) and the missing packets are asked for.
/// Three packet gaps (two lost in a row is common on a busy mesh), plus 1 s
/// for the sender's radio to clear its queue (it was 2.5 s). Two gaps asked
/// again too soon on lossy links and had packets sent twice. Mirrored in
/// Wadamesh (VoxFetch::stallWait).
///
Duration voxStallWait(Duration packetGap) =>
    packetGap * 3 + const Duration(milliseconds: 1000);

/// After a marked packet (0x58) saying [left] more of the answer are to come,
/// [gapMs] apart: how long before asking for what's missing. None left: the
/// answer is over, so at once (300 ms, for a relay of the last one still on
/// its way by another path). Else the time those packets should take and
/// one more gap, plus half a gap (at least 400 ms) for a repeater's wait:
/// a lost tail of one packet is asked for after about two gaps, not three
/// and a second. Mirrored in Wadamesh (VoxFetch::markedWait).
int voxMarkedWaitMs(int left, int gapMs) =>
    left <= 0 ? 300 : (left + 1) * gapMs + max(400, gapMs ~/ 2);

/// How long to wait after a marked packet before asking again: as
/// [voxMarkedWaitMs], but never longer than a stall ([voxStallWait]). The
/// next packet re-arms it, so a running answer is never cut short; one the
/// sender stopped part-way is asked for again in seconds rather than after
/// every gap it said was still to come (a Max clip whose burst stopped with
/// ~100 marked as left waited 3 min 36 s).
int voxMarkedStallWaitMs(int left, int gapMs) => min(
  voxMarkedWaitMs(left, gapMs),
  voxStallWait(Duration(milliseconds: gapMs)).inMilliseconds,
);

/// Even faster MediaMesh: how much longer an answer that has started
/// arriving could still be coming, so a request isn't asked again while
/// it's on the air: [asked] packets and the repair packets a holder adds for
/// loss (up to a third more, voxFountainNeededAt at 25%), [gapMs] apart from
/// the first one heard [sinceFirstMs] ago, and a second over. 0 when it
/// could be over. On a
/// lossy route (5-6 hops from Alley Cat, Dec 2026) a stall cut the first
/// answer off at 3 of 17 packets after 14.6 s, while the holder still had
/// 30 s of it to send; the next request then waited out a 50 s busy hold.
int voxAnswerLeftMs({
  required int asked,
  required int gapMs,
  required int sinceFirstMs,
}) {
  if (asked <= 1 || gapMs <= 0) return 0;
  final sent = asked + (asked + 2) ~/ 3;
  final left = (sent - 1) * gapMs + 1000 - sinceFirstMs;
  return left > 0 ? left : 0;
}

/// Even faster MediaMesh: how many of [missing] packets to ask for when
/// [held] repair packets are here already (they stand in for as many
/// missing packets, vox_fountain.dart), with one spare in case one of them
/// won't help. A holder sizes its answer to the list, so asking for all of
/// them sent 4-5x the repair packets needed (two logs, Dec 2026: 11 asked
/// for with 9 held, 2 needed).
///
/// [arrivalPct]: how much of the last answer came (voxArrivalPct). Holders
/// size repair packets for at most 25% loss, so on a route losing more the
/// ask grows to make up for it (needing 3 with half coming: 6), at most all
/// that's missing. A log from Dec 13 asked for 4 with 4 held on a route
/// where half came, and took 7 requests.
int voxRepairAwareAsk({
  required int missing,
  required int held,
  int arrivalPct = 100,
}) {
  if (missing <= 0) return 0;
  if (held <= 0) return missing;
  final need = missing - held + 1;
  if (need < 1) return 1;
  final pct = arrivalPct.clamp(voxMinArrivalPct, 100);
  final n = (need * 100 + pct - 1) ~/ pct;
  return n > missing ? missing : n;
}

/// The least of an answer [voxArrivalPct] counts as coming: below it, ask
/// for everything missing.
const int voxMinArrivalPct = 25;

/// How much of the last answer came, as a percentage: [gained] packets and
/// repair packets since a request for [asked]. 100 with no request yet.
int voxArrivalPct({required int gained, required int asked}) {
  if (asked <= 0) return 100;
  final p = gained * 100 ~/ asked;
  return p.clamp(voxMinArrivalPct, 100);
}

/// Packets and repair packets here, which a repair packet stands in for one
/// of, at most [total]: how far along a transfer is, for its stall budget
/// and whether a request brought anything. A transfer holding 5 of 17
/// packets and 9 repair packets (14 of 17) gave up as if it had 5 (Dec 13,
/// 2026).
int voxPiecesHeld({
  required int packets,
  required int repairs,
  required int total,
}) {
  final n = packets + repairs;
  return n > total ? total : n;
}

/// Packets in a row a burst or serve carries on through when the radio is
/// slow to confirm them. A busy MediaMesh holds a packet until the channel
/// is quiet, and the confirmation can come well after the app's 5 s; the
/// packet usually still goes out (a request "timed out" three times and all
/// three reached the sender 20 s later). Every burst of one Max clip was
/// abandoned this way. Only this many in a row stops it.
const int voxSlowConfirmsMax = 4;

/// The pause after a slow confirmation, for the radio's queue to drain.
const Duration voxSlowConfirmPause = Duration(seconds: 1);

/// How long a request waits for its first packet before asking again.
///
/// [trips]: the radio trips before the first packet lands (2 for a raw
/// request, 3 for one on the channel, 5 for a VR3 DM), each [hops] repeaters
/// long and taking [airMs] packets. On MediaMesh's fast packets (under
/// 400 ms) a channel request is only the request and the answer (2 trips),
/// and the margin is 2.5 s plus the sender's wait for the request's flood
/// to clear (voxFloodSettleMaxMs) rather than 8 s: a lost request was being
/// asked again 11-14 s later even direct or a hop away. A zero-hop request
/// is answered by the sender at once or a holder within 3 s. Mirrored in
/// Wadamesh (VoxFetch::waitFor).
///
/// Even faster MediaMesh ([even], MediaMesh's fast packets only): 400 ms a
/// hop beyond the two airtimes rather than 700, and a 1.5 s margin rather
/// than 2.5 s. On the analyzer (Dec 2026) a piece took about 0.7 s a hop on
/// 250 kHz, airtime and relay wait together, well inside 2 airtimes + 400 ms.
int voxAnswerWaitMs({
  required int trips,
  required int hops,
  required int airMs,
  bool zeroHop = false,
  bool channel = false,
  bool even = false,
}) {
  final fast = airMs < 400;
  final tight = even && fast;
  final hopMs = airMs * 2 + (tight ? 400 : 700);
  if (zeroHop) return 2 * hopMs + (fast ? (tight ? 2500 : 3500) : 6000);
  if (!fast) return trips * (hops + 1) * hopMs + 8000;
  final t = channel ? min(trips, 2) : trips;
  return t * (hops + 1) * hopMs +
      (tight ? 1500 : 2500) +
      (channel ? voxFloodSettleMaxMs(airMs, hops) : 0);
}

/// The gap to expect between a transfer's packets: the timing model's
/// [model] until a few have come in ([samples] gaps measured), then twice the
/// gap they actually came at ([seen], smoothed), never under [floor] (one
/// zero-hop gap) and at most three times the model. A transfer sent faster
/// than the model assumes has its lost tail asked for again in seconds rather
/// than tens of seconds; one sent slower is waited for. The model is this
/// radio's own airtime, and a sender's can be over twice as long: a Keymind
/// Cascade radio sharing one LoRa chip between the main mesh and radio2 sends
/// radio2 packets with a preamble long enough for a radio listening part of
/// the time (338-391 ms a packet where another radio sends 157 ms), and
/// paces its answers for that.
Duration voxBurstGap({
  required Duration model,
  required Duration seen,
  required int samples,
  required Duration floor,
}) {
  if (samples < 3) return model;
  var g = seen * 2;
  if (g < floor) g = floor;
  final cap = model * 3;
  return g < cap ? g : cap;
}

/// A holder that isn't the sender answers only once the clip's packets have
/// been off the air a while (voice_service.dart _waitForAirQuiet: four
/// zero-hop gaps, at least 2 s) and waits at most this long for that.
const int voxHolderAirWaitMaxMs = 20000;

/// From the air going quiet to a holder's first packet.
const int voxHolderAnswerLeadMs = 3000;

/// How long without a packet of a clip counts as its air being quiet.
int voxAirQuietMs(int zeroHopGapMs) => max(2000, zeroHopGapMs * 4);

/// A request that has had no answer yet, timing out while the clip's packets
/// are still on the air ([sinceHeardMs] ago, from anyone): holders are still
/// waiting for quiet, so asking again now only adds another answer to the
/// same air. How long to hold before asking, or null to ask now: once the air
/// has been quiet for [quietMs] and a holder's lead, or the request is
/// [sinceAskedMs] old past what a holder ever waits. A Max clip's receiver
/// asked four more times while a holder sat out the air this way, and the
/// answers it drew collided with that holder's.
int? voxAirHoldMs({
  required int sinceHeardMs,
  required int sinceAskedMs,
  required int quietMs,
}) {
  if (sinceAskedMs > voxHolderAirWaitMaxMs + quietMs + voxHolderAnswerLeadMs) {
    return null;
  }
  final wait = quietMs + voxHolderAnswerLeadMs - sinceHeardMs;
  return wait > 0 ? wait : null;
}

/// Packets of a photo or clip nobody here asked for (pushed by the sender, or
/// sent for another listener) stopped arriving with some missing: ask for the
/// rest when at least half is already here.
bool voxShouldFinishPassive({required int received, required int total}) =>
    total > 0 && received < total && received * 2 >= total;

/// How long a listener waits after a channel photo's announcement before
/// asking for its first two packets (its thumbnail) alone: past the
/// sender's push (voxPushLead, at most 1.5 s, and the packets' airtime), then
/// spread over [voxThumbProbeSpreadMs] so one listener's ask, answered on
/// the channel, serves the rest. Mirrored in Wadamesh (VoxFetch::kThumbProbe*).
const int voxThumbProbeChannelWaitMs = 4000;
const int voxThumbProbeSpreadMs = 4000;

/// The same for a photo sent in a DM, which nobody pushes.
const int voxThumbProbeDirectWaitMs = 1500;

/// Asks for the thumbnail at most this many times, [voxThumbProbeRetryMs]
/// (plus up to [voxThumbProbeSpreadMs]) apart, while it hasn't come. Then the
/// bubble just offers the download.
const int voxThumbProbeTries = 3;
const int voxThumbProbeRetryMs = 8000;

/// Listen before talk on MediaMesh. A photo or voice packet waits while a
/// radio2 packet from someone else was heard lately: until radio2 has been
/// quiet for one packet's airtime plus a random part of another (so two that
/// both waited don't then collide), at most [voxLbtMaxWaitMs] in all, after
/// which it goes anyway rather than never. Mirrored in Wadamesh
/// (MediaMeshCore.h lbtQuietMs / lbtHold).
const int voxLbtMaxWaitMs = 20000;

int voxLbtQuietMs(int packetAirMs, int rnd) {
  final air = packetAirMs > 0 ? packetAirMs : 100;
  return air + 50 + rnd % (air ~/ 2 + 1);
}

/// Whether to hold a packet now: radio2 heard [sinceHeardMs] ago (null:
/// never), waiting [waitedMs] so far.
bool voxLbtHold({
  required int? sinceHeardMs,
  required int quietMs,
  required int waitedMs,
}) =>
    sinceHeardMs != null &&
    sinceHeardMs < quietMs &&
    waitedMs < voxLbtMaxWaitMs;

/// Repair packets are sized for at most this loss (percent): more than that
/// is a listener on a poor link of its own, better served by asking again
/// than by sizing every answer for it (2026-11-24: answers sized for 40%
/// flooded the channel). Mirrored in Wadamesh (VoxFountain.h kMaxLossPct).
const int voxLossCapPct = 25;

/// A post's extra parity: listeners' reports in the last half hour count,
/// at most this loss (percent).
const int voxPushLossWindowMs = 30 * 60 * 1000;
const int voxPushLossCapPct = 20;

/// A clip's holder that isn't its author waits this long (plus up to
/// [voxHolderSpreadMs]) before answering a request on a channel, and then
/// only if the author hasn't answered meanwhile: one answer, not two.
const int voxHolderWaitMs = 2500;
const int voxHolderSpreadMs = 2000;

/// Fetch requests one transfer may make: a photo of hundreds of packets over
/// many hops loses some on most passes, so the budget grows with its size
/// (49 for a 234-packet Super Sharp). Mirrored in Wadamesh (VoxFetch.h
/// attemptBudget / stallBudget / stallBackoff).
const int voxMaxAttempts = 15;
const int voxMaxStalls = 3;

///
/// Even faster MediaMesh ([even]): half as many again, since each request
/// is asked sooner and after a shorter backoff.
int voxAttemptBudget(int total, {bool even = false}) {
  final b = max(voxMaxAttempts, 10 + total ~/ 6);
  return even ? b * 3 ~/ 2 : b;
}

/// Fetch requests in a row that may bring nothing before giving up. With far
/// fewer than all the packets missing the sender is there and the link
/// works: keep at it rather than stop a packet or two short.
///
/// Even faster MediaMesh ([even]): two more each (5 rather than 3 with
/// little here). In the MediaMeshLab, a quarter of repair packets up front
/// and 5 asks took clips arriving whole from 45% to 62%.
int voxStallBudget(int received, int total, {bool even = false}) {
  final more = even ? 2 : 0;
  if (received <= 0 || total <= 0) return voxMaxStalls + more;
  if (received * 10 >= total * 9 || total - received <= 4) return 8 + more;
  if (received * 2 >= total) return 5 + more;
  return voxMaxStalls + more;
}

/// Each fetch request in a row that brought nothing waits longer for its
/// answer: up to 3x over the first four (a long or busy route is slow, not
/// gone), then half as long again each time, at most 4 minutes. Requests
/// repeated at the same pace kept failing the same way (attempts 4-11 of one
/// clip came every 25-60 s), and each one is airtime on a busy channel.
///
/// Even faster MediaMesh ([even]): up to 2x over the first four, then a
/// quarter longer each time, at most [voxStallBackoffEvenCap]. MediaMesh's
/// airtime is nearly all free (the analyzer, Dec 2026), and the slowest
/// tenth of photos took about an hour, nearly all of it these waits.
Duration voxStallBackoff(Duration wait, int stalls, {bool even = false}) {
  if (even) {
    var d = wait + wait * min(stalls, 4) ~/ 4;
    for (var i = 4; i < stalls && d < voxStallBackoffEvenCap; i++) {
      d = d * 5 ~/ 4;
    }
    return d < voxStallBackoffEvenCap ? d : voxStallBackoffEvenCap;
  }
  var d = wait + wait * min(stalls, 4) ~/ 2;
  for (var i = 4; i < stalls && d < voxStallBackoffCap; i++) {
    d = d * 3 ~/ 2;
  }
  return d < voxStallBackoffCap || stalls <= 4 ? d : voxStallBackoffCap;
}

const Duration voxStallBackoffCap = Duration(minutes: 4);

/// The longest a request waits with Even faster MediaMesh.
const Duration voxStallBackoffEvenCap = Duration(minutes: 1);

/// A stock repeater's relay of a flooded packet: its random wait (up to 2.5
/// airtimes, maybe at a slower coding rate: the 1.15) and the airtime itself.
int voxRelayMs(int airMs) => (airMs + 2.5 * airMs * 1.15).round();

/// The base gap between flooded channel packets: our airtime, a 1-hop
/// repeater's longest wait and its relay (four airtimes) and a little. At
/// least 400 ms (it was 800, from the main mesh's slow packets: on 250 kHz
/// MediaMesh that wasted a fifth of a direct transfer).
int voxFloodBaseGapMs(int airMs) => max(400, airMs * 4 + 150);

/// Fast MediaMesh: our airtime, one repeater's average relay
/// wait and its relay (about 2.4 airtimes) and a little. A repeater's copy
/// can still meet our next packet at a listener hearing both; the pace slows
/// when answers lose a third, and repair packets mend the rest.
int voxFloodFastBaseGapMs(int airMs) => max(400, (airMs * 2.4).round() + 150);

/// The slowest an answer's flooded packets go (twice the base gap), and what
/// a listener expects at first: it never calls a transfer stalled that is
/// only being sent slowly. Packets that come faster shorten its wait.
int voxFloodSlowGapMs(int airMs) => 2 * voxFloodBaseGapMs(airMs);

/// Adaptive spacing: how long to wait after sending a packet that took
/// [spent] to go to the radio, for the next to follow [gap] after it.
Duration voxGapAfterSend(Duration gap, Duration spent) {
  final wait = gap - spent;
  return wait.isNegative ? Duration.zero : wait;
}

/// Adaptive spacing: an answer of at most this many packets (a repair, a
/// few missing packets) goes before bigger ones queued ahead of it.
const int voxSmallAnswerPackets = 40;

/// Which of the answers waiting (their sizes, in the order they came) goes
/// next. With [voiceFirst] (the send queue), voice clips' answers ([voice])
/// go before photos' and videos': a few seconds of speech shouldn't wait
/// minutes behind a photo. Then, with [smallFirst] (adaptive spacing), the
/// first small one (a repair, a few missing packets); else the first.
/// Mirrored in Wadamesh (VoxServe::tick).
int voxPickServe(
  List<int> sizes, {
  List<bool>? voice,
  bool voiceFirst = false,
  bool smallFirst = true,
}) {
  var from = List<int>.generate(sizes.length, (i) => i);
  if (voiceFirst && voice != null) {
    final voices = [
      for (final i in from)
        if (i < voice.length && voice[i]) i,
    ];
    if (voices.isNotEmpty) from = voices;
  }
  if (smallFirst) {
    for (final i in from) {
      if (sizes[i] <= voxSmallAnswerPackets) return i;
    }
  }
  return from.isEmpty ? 0 : from.first;
}

/// Adaptive spacing: the tightest an answer's gap may learn (1.6 airtimes
/// and a little, at least 300 ms).
int voxFloodAdaptiveFloorMs(int airMs) => max(300, (airMs * 1.6).round() + 150);

/// Adaptive spacing: after an answer at a gap lost packets because of the
/// spacing, the gap stays 10% above it this long.
const int voxFloodAdaptiveHoldMs = 30 * 60 * 1000;

/// Adaptive spacing: a listener's loss rising this many points over what it
/// lost at a wider gap is the spacing's doing.
const int voxFloodAdaptiveRisePct = 7;

/// What a listener lost at the widest gap it has reported on lately (its
/// baseline, adaptive spacing).
class _ListenerLoss {
  _ListenerLoss(this.gap, this.pct);
  int gap;
  int pct;
}

/// How an answer on a channel is paced, learnt from what the requests that
/// follow it still lack, so it is fast where the mesh is clear and slows
/// where it isn't, for a listener 0 hops away or 20. Mirrored in Wadamesh
/// (VoxServe's FloodPace).
///
/// - The gap between packets starts at the base gap (for a listener two or
///   more hops away, at least the average time for our packet to clear the
///   next two repeaters), grows by half when an answer lost a third or more,
///   and shrinks by a fifth when it lost almost none, between the base gap
///   and [voxFloodSlowGapMs].
/// - Before answering, a relay's time per hop the request came, up to two:
///   the request's own flood is still being relayed around us, by repeaters
///   we may not hear but our next hop does, and packets sent into it die.
///   An answer whose first packet was lost while later ones came adds a
///   relay, up to four; one whose first packet came takes one off.
///
/// Many listeners may ask about the same answer. Losses on one listener's
/// own poor link are its own; a pace that's too fast loses packets for
/// everyone. So one listener who got nearly all of an answer counts for
/// more than any number who didn't: it speeds the pace up (undoing a slowing
/// that answer caused), and after it no report slows it. Each answer moves
/// the pace at most once each way.
class VoxFloodPace {
  VoxFloodPace(this.airMs, {this.fast = false})
    : _gapMs = fast ? voxFloodFastBaseGapMs(airMs) : voxFloodBaseGapMs(airMs);

  int airMs;
  int _gapMs;
  int _extraRelays = 0;

  /// Fast MediaMesh: the share of an answer's packets (percent, 0-40) that
  /// the worst-placed listener reporting on it lost lately. Repair packets
  /// are sized for it (voxFountainPassShare), so far listeners finish
  /// without asking again. A report of more loss raises it at once; the
  /// first report on each answer that saw less brings it a quarter down.
  int lossPct = 0;

  /// Each listener's latest loss (percent) on our answers, and when it
  /// reported it: repair packets for a listener are sized for its own loss
  /// ([lossFor]), and a post's extra parity for what several report
  /// ([pushLossPct]).
  final Map<String, ({int pct, int atMs})> _lossBy = {};

  /// The loss to size [who]'s repair packets for: its own latest report,
  /// else the channel's, at most [voxLossCapPct].
  int lossFor(String who) {
    final own = _lossBy[who];
    return min(own?.pct ?? lossPct, voxLossCapPct);
  }

  /// Extra parity on a post: the loss listeners reported in the last
  /// [voxPushLossWindowMs], the second-worst of them, at most
  /// [voxPushLossCapPct]; none with fewer than two reports. One listener on
  /// a poor link of its own doesn't size every post.
  int pushLossPct({int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final recent = [
      for (final e in _lossBy.values)
        if (now - e.atMs <= voxPushLossWindowMs) e.pct,
    ]..sort((a, b) => b.compareTo(a));
    if (recent.length < 2) return 0;
    return min(recent[1], voxPushLossCapPct);
  }

  /// Fast MediaMesh: start at [voxFloodFastBaseGapMs] and learn
  /// down to it, not the base gap. The losses that follow an answer still
  /// slow it (by half, up to the slow gap), and repair packets mend what a
  /// tighter pace loses.
  bool fast;

  int get _base =>
      fast ? voxFloodFastBaseGapMs(airMs) : voxFloodBaseGapMs(airMs);

  /// Adaptive spacing (with [fast]): one learnt gap, from the fast base gap
  /// down to [voxFloodAdaptiveFloorMs], moved by each listener's own losses,
  /// not by hop counts (in a dense mesh a listener next door can be 3 hops
  /// away, and what limits the spacing is how many repeaters relay each
  /// packet, which no hop count says).
  /// - A listener lost under 3% of an answer: down a tenth (once per
  ///   answer, and not if the spacing already cost a listener on it).
  /// - A listener losing [voxFloodAdaptiveRisePct] points more than it did
  ///   at its widest recent gap: the spacing's doing, so up a quarter (by
  ///   half if it lost a third), and the gap stays 10% above the one that
  ///   lost for [voxFloodAdaptiveHoldMs].
  /// - A listener that lost as much at a wider gap is on a poor link of its
  ///   own: the gap stays, and repair packets sized for it cover it.
  /// - A listener not heard from before that loses 10% or more: up a
  ///   quarter, with no hold, as there's nothing yet to tell spacing from
  ///   link.
  /// Off: the single gap above, as before (the mediamesh-gold-2026-11-18
  /// branch).
  bool adaptive = false;

  bool get _adaptiveOn => fast && adaptive;
  int _adAir = -1;
  int _adGap = 0;
  int _adFailed = 0;
  int _adHoldUntil = 0;
  final Map<String, _ListenerLoss> _listeners = {};

  void _adaptiveInit() {
    if (_adAir == airMs) return;
    _adAir = airMs;
    _adGap = _base;
    _adFailed = 0;
    _adHoldUntil = 0;
    _listeners.clear();
  }

  int _adFloor(int nowMs) {
    _adaptiveInit();
    var floor = voxFloodAdaptiveFloorMs(airMs);
    if (nowMs < _adHoldUntil) floor = max(floor, _adFailed * 11 ~/ 10);
    return min(floor, voxFloodSlowGapMs(airMs));
  }

  /// The learnt gap and hold, to keep across restarts (one line), and back.
  /// A line saved at another airtime is ignored.
  String saveAdaptive() {
    _adaptiveInit();
    return [airMs, _adGap, _adFailed, _adHoldUntil].join(',');
  }

  void restoreAdaptive(String? line) {
    final v = line?.split(',').map(int.tryParse).toList();
    if (v == null || v.length != 4 || v.any((x) => x == null)) return;
    if (v[0] != airMs) return;
    _adaptiveInit();
    _adGap = v[1]!;
    _adFailed = v[2]!;
    _adHoldUntil = v[3]!;
  }

  /// For the log.
  String get adaptiveNote => _adaptiveOn ? ' (adaptive)' : '';

  /// The base gap, or for a listener 2+ hops away the average time for our
  /// packet to clear the next two repeaters (three airtimes and two relay
  /// waits of 1.25 airtimes at 1.15), whichever is longer. Fast: the fast
  /// base gap for any hop count.
  int fastGapMs(int hops) => hops < 2 || fast
      ? _base
      : max(voxFloodBaseGapMs(airMs), (airMs * (3 + 2 * 1.25 * 1.15)).round());

  /// The gap now, for a listener [hops] away.
  int gapMs(int hops, {int? nowMs}) {
    if (_adaptiveOn) {
      _adaptiveInit();
      final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
      return _adGap.clamp(_adFloor(now), voxFloodSlowGapMs(airMs));
    }
    return _gapMs.clamp(fastGapMs(hops), voxFloodSlowGapMs(airMs));
  }

  /// The wait before answering a request that came [hops] repeaters.
  /// (voxFloodSettleMaxMs is the longest it can be.)
  int settleMs(int hops) => hops <= 0
      ? 0
      : (min(hops, 2) + _extraRelays).clamp(0, 4) * voxRelayMs(airMs);

  /// A listener's request that followed [answer]: [missing] is what it still
  /// lacks; [who] is the listener (its key), for adaptive spacing. True when
  /// it moved the adaptive gap (worth saving).
  bool feedback(
    VoxFloodAnswer answer,
    Set<int> missing, {
    String? who,
    int? nowMs,
  }) {
    final sent = answer.sent;
    if (sent.isEmpty) return false;
    final lost = sent.where(missing.contains).length;
    final moved = _adaptiveOn && _adapt(answer, lost, who, nowMs);
    final pct = min(lost * 100 ~/ sent.length, 40);
    if (who != null) {
      _lossBy.remove(who);
      _lossBy[who] = (
        pct: pct,
        atMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
      );
      if (_lossBy.length > 64) _lossBy.remove(_lossBy.keys.first);
    }
    if (pct > lossPct) {
      lossPct = pct;
    } else if (!answer._lossSeen) {
      lossPct = (lossPct * 3 + pct) ~/ 4;
    }
    answer._lossSeen = true;
    if (lost * 10 < sent.length) {
      if (!answer._clean) {
        answer._clean = true;
        if (answer._slowed) _gapMs = _gapMs * 2 ~/ 3;
        _gapMs = max(_gapMs * 4 ~/ 5, _base);
      }
    } else if (lost * 3 >= sent.length && !answer._clean && !answer._slowed) {
      answer._slowed = true;
      _gapMs = min(_gapMs * 3 ~/ 2, voxFloodSlowGapMs(airMs));
    }
    if (sent.length < 2) return moved;
    final firstLost = missing.contains(sent.first);
    if (!firstLost) {
      if (!answer._firstCame) {
        answer._firstCame = true;
        if (answer._settleUp) _extraRelays--;
        _extraRelays = max(_extraRelays - 1, 0);
      }
    } else if (!answer._firstCame &&
        !answer._settleUp &&
        sent.skip(1).any((i) => !missing.contains(i))) {
      answer._settleUp = true;
      _extraRelays = min(_extraRelays + 1, 2);
    }
    return moved;
  }

  /// Adaptive spacing: [lost] of [answer]'s packets were missing for
  /// listener [who] (null: not known, so no baseline). At most one move each
  /// way per answer; a rise after a fall on the same answer wins.
  bool _adapt(VoxFloodAnswer answer, int lost, String? who, int? nowMs) {
    _adaptiveInit();
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final n = answer.sent.length;
    final pct = lost * 100 ~/ n;
    final at = answer.gapMs > 0 ? answer.gapMs : _adGap;
    final base = who == null ? null : _listeners[who];
    // Whether this loss is the spacing's: more than this listener lost at a
    // wider gap, or (nothing to compare with yet) 10% or more.
    bool spacing;
    if (base == null) {
      spacing = pct >= 10;
    } else if (at < base.gap) {
      spacing = pct - base.pct >= voxFloodAdaptiveRisePct && pct >= 3;
    } else {
      // As wide as its baseline or wider: a poor link if it loses here too.
      spacing = false;
    }
    if (who != null) {
      if (base == null || at >= base.gap) {
        _listeners[who] = _ListenerLoss(at, pct);
      }
      if (_listeners.length > 64) _listeners.remove(_listeners.keys.first);
    }
    if (spacing) {
      if (answer._adaptUp) return false;
      answer._adaptUp = true;
      if (base != null) {
        // Proven the spacing's: hold above it (a first report proves
        // nothing, and a poor link mustn't hold everyone back).
        _adFailed = now < _adHoldUntil ? max(_adFailed, at) : at;
        _adHoldUntil = now + voxFloodAdaptiveHoldMs;
      }
      final up = pct * 3 >= 100 ? _adGap * 3 ~/ 2 : _adGap * 5 ~/ 4;
      _adGap = min(max(up, _adFloor(now)), voxFloodSlowGapMs(airMs));
      return true;
    }
    if (pct < 3 && !answer._adaptDown && !answer._adaptUp) {
      answer._adaptDown = true;
      final down = max(_adGap * 9 ~/ 10, _adFloor(now));
      if (down == _adGap) return false;
      _adGap = down;
      return true;
    }
    return false;
  }
}

class VoxFloodAnswer {
  VoxFloodAnswer(this.sent, {this.gapMs = 0});
  final List<int> sent;

  /// The gap it was sent at (adaptive spacing).
  final int gapMs;
  bool _adaptDown = false;
  bool _adaptUp = false;
  bool _clean = false;
  bool _slowed = false;
  bool _firstCame = false;
  bool _settleUp = false;
  bool _lossSeen = false;
}

/// Fast MediaMesh: a request timing out while its own transfer is still on
/// the air (a packet of it heard [sinceHeardMs] ago, voxSameTransfer: the
/// sender sending another part of the clip to another listener, or this
/// one's repair or parity packets) waits for it to go quiet for [quietMs]
/// rather than ask again. The sender answers one request after another, so
/// asking again would only queue; and each request floods the main mesh,
/// where every repeater scanning radio2 misses radio2 packets while it
/// relays one. Other clips on the air don't hold it. Null to ask now; never
/// past [voxBusyAirHoldMaxMs] after asking ([voxBusyAirHoldMaxEvenMs] with
/// Even faster MediaMesh, [even]).
int? voxBusyAirHoldMs({
  required int sinceHeardMs,
  required int sinceAskedMs,
  required int quietMs,
  bool even = false,
}) {
  if (sinceAskedMs > (even ? voxBusyAirHoldMaxEvenMs : voxBusyAirHoldMaxMs)) {
    return null;
  }
  final wait = quietMs - sinceHeardMs;
  return wait > 0 ? wait : null;
}

const int voxBusyAirHoldMaxMs = 180000;
const int voxBusyAirHoldMaxEvenMs = 60000;

/// The longest a sender waits before answering a request that came [hops]
/// repeaters (VoxFloodPace.settleMs with everything it can learn).
int voxFloodSettleMaxMs(int airMs, int hops) =>
    hops <= 0 ? 0 : 4 * voxRelayMs(airMs);
