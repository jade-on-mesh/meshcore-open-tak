// MeshCore Open TAK: a received MECP message (lib/mecp/) as Cursor-on-Target
// for TAK: a marker in its severity's colour where it has a position, and a
// GeoChat line, both in English (TAK has no language of its own here).

import '../team/tak/cot.dart';
import '../widgets/mecp_card.dart' show mecpDuration, mecpSeverityColors;
import 'mecp.dart';
import 'mecp_codebook.dart';
import 'mecp_feed.dart';

/// The message as one line of English: "MECP MAYDAY · Injury, Severe
/// bleeding · 2 pax · 39.73920, -104.99030 · …". With no language pack
/// ([book] null), the codes stay as codes.
String mecpPlainText(MecpEvent e, MecpCodebook? book) {
  final m = e.message;
  final sev =
      book?.severityName(m.severityLevel) ??
      const ['MAYDAY', 'URGENT', 'SAFETY', 'ROUTINE'][m.severityLevel];
  final pos = m.position;
  return [
    'MECP $sev${m.isDrill ? ' (drill)' : ''}',
    [for (final c in m.codes) book?.meaning(c) ?? c].join(', '),
    if (m.pax != null) '${m.pax} pax',
    if (pos != null)
      '${pos.lat.toStringAsFixed(5)}, ${pos.lon.toStringAsFixed(5)}',
    if (m.timestamp != null) '@${m.timestamp} (sender local)',
    if (m.durationMinutes != null) 'ETA ${mecpDuration(m.durationMinutes!)}',
    if (m.callsign != null) '~${m.callsign}',
    if (m.reference != null) '#${m.reference}',
    if (m.freetext.isNotEmpty) m.freetext,
  ].join(' · ');
}

/// A short stable id from [s] (FNV-1a, 32 bits), for CoT uids.
String _id(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(16);
}

int _signed32(int v) => v >= 0x80000000 ? v - 0x100000000 : v;

/// The CoT uid of the marker for [e].
String mecpMarkerUid(MecpEvent e) => 'VOX-MECP-${_id(e.key)}';

/// CoT events for [e]: its marker (with a position) and, with [geoChat],
/// a GeoChat line from its sender.
List<String> mecpCot(MecpEvent e, {MecpCodebook? book, bool geoChat = true}) {
  final text = mecpPlainText(e, book);
  final pos = e.position;
  final (color, _) = mecpSeverityColors(e.message.severity);
  final sev =
      book?.severityName(e.message.severityLevel) ??
      const ['MAYDAY', 'URGENT', 'SAFETY', 'ROUTINE'][e.message.severityLevel];
  return [
    if (pos != null)
      cotEvent(
        uid: mecpMarkerUid(e),
        type: 'b-m-p-s-m',
        how: 'h-g-i-g-o',
        lat: pos.lat,
        lon: pos.lon,
        time: e.at,
        staleAfter: MecpFeed.keep,
        detail: (b) {
          b.element('contact', attributes: {'callsign': '$sev ${e.sender}'});
          b.element(
            'color',
            attributes: {'argb': '${_signed32(color.toARGB32())}'},
          );
          b.element('archive');
          b.element('remarks', nest: '${e.where}: $text');
        },
      ),
    if (geoChat)
      cotGeoChat(
        senderUid: 'VOX-MECP-S-${_id(e.sender)}',
        senderCallsign: e.sender,
        text: e.where == e.sender ? text : '[${e.where}] $text',
        messageId: 'vox-mecp-${_id(e.key)}',
        lat: pos?.lat ?? 0,
        lon: pos?.lon ?? 0,
        time: e.at,
      ),
  ];
}
