// MeshCore Open TAK: an MECP message (lib/mecp/mecp.dart) in a chat bubble,
// in plain language from the MECP language packs.

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../mecp/mecp.dart';
import '../mecp/mecp_codebook.dart';
import '../mecp/mecp_feed.dart';
import '../screens/coordinate_map_screen.dart';
import '../theme/mesh_theme.dart';

/// The colours of an MECP severity (§6.1: red, orange, amber, blue), with a
/// text colour that reads on each in light and dark themes.
(Color, Color) mecpSeverityColors(MecpSeverity s) => switch (s) {
  MecpSeverity.mayday => (const Color(0xFFC62828), Colors.white),
  MecpSeverity.urgent => (const Color(0xFFEF6C00), Colors.white),
  MecpSeverity.safety => (const Color(0xFFFFB300), Colors.black),
  MecpSeverity.routine => (const Color(0xFF1565C0), Colors.white),
};

/// A decoded MECP message: its severity, what each code means, the values
/// in its freetext, the rest of the freetext, and the line as sent.
class MecpCard extends StatelessWidget {
  final MecpMessage message;

  /// The bubble's text colour and size.
  final Color textColor;
  final double fontSize;

  const MecpCard({
    super.key,
    required this.message,
    required this.textColor,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final pack = MecpCodebook.packFor(
      locale.languageCode,
      locale.scriptCode ?? locale.countryCode,
    );
    final ready = MecpCodebook.cached(pack);
    if (ready != null) return _body(context, ready);
    return FutureBuilder<MecpCodebook>(
      future: MecpCodebook.load(pack),
      builder: (context, snap) => snap.hasData
          ? _body(context, snap.data!)
          : Text(
              message.canonical,
              style: MeshTheme.mono(color: textColor, fontSize: fontSize),
            ),
    );
  }

  Widget _body(BuildContext context, MecpCodebook book) {
    final l10n = context.l10n;
    final m = message;
    final (bg, fg) = mecpSeverityColors(m.severity);
    final body = TextStyle(color: textColor, fontSize: fontSize);
    final dim = TextStyle(
      color: textColor.withValues(alpha: 0.72),
      fontSize: fontSize * 0.85,
    );

    Widget chip(String text, Color b, Color f) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: b,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: f,
          fontSize: fontSize * 0.85,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );

    Widget row(IconData icon, String text, {VoidCallback? onTap}) {
      final line = Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 6),
              child: Icon(icon, size: fontSize * 1.1, color: textColor),
            ),
            Flexible(
              child: Text(
                text,
                style: onTap == null
                    ? body
                    : body.copyWith(decoration: TextDecoration.underline),
              ),
            ),
          ],
        ),
      );
      return onTap == null ? line : InkWell(onTap: onTap, child: line);
    }

    final pos = m.position;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            chip(book.severityName(m.severityLevel), bg, fg),
            if (m.isDrill)
              chip(l10n.mecp_drill, Colors.blueGrey.shade700, Colors.white),
          ],
        ),
        const SizedBox(height: 4),
        for (final code in m.codes)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: book.meaning(code) ?? book.unknownCode,
                    style: body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: '  $code', style: dim),
                ],
              ),
            ),
          ),
        if (m.pax != null) row(Icons.group_outlined, l10n.mecp_people(m.pax!)),
        if (pos != null)
          row(
            Icons.place_outlined,
            '${pos.lat.toStringAsFixed(5)}, ${pos.lon.toStringAsFixed(5)}',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CoordinateMapScreen(
                  latitude: pos.lat,
                  longitude: pos.lon,
                  label: book.severityName(m.severityLevel),
                ),
              ),
            ),
          ),
        if (m.timestamp != null)
          row(Icons.schedule, l10n.mecp_senderTime(m.timestamp!)),
        if (m.durationMinutes != null)
          row(
            Icons.timer_outlined,
            l10n.mecp_eta(mecpDuration(m.durationMinutes!)),
          ),
        if (m.callsign != null)
          row(Icons.badge_outlined, l10n.mecp_from(m.callsign!)),
        if (m.reference != null) row(Icons.tag, m.reference!),
        if (m.appDesignator != null)
          row(Icons.apps_outlined, l10n.mecp_app(m.appDesignator!)),
        if (m.freetext.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(m.freetext, style: body),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            m.language == null
                ? 'MECP'
                : 'MECP · ${l10n.mecp_language(m.language!)}',
            style: dim,
          ),
        ),
      ],
    );
  }
}

/// An MECP duration in SI units: "45 min", "2 h", "1 h 30 min", "2 d".
String mecpDuration(int minutes) {
  if (minutes % 1440 == 0) return '${minutes ~/ 1440} d';
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, min = minutes % 60;
  return min == 0 ? '$h h' : '$h h $min min';
}

/// A received MECP message (a map pin) in a bottom sheet: who sent it,
/// where, when, and the decoded card.
Future<void> showMecpSheet(BuildContext context, MecpEvent e) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final time = MaterialLocalizations.of(
          ctx,
        ).formatTimeOfDay(TimeOfDay.fromDateTime(e.at.toLocal()));
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.where == e.sender ? e.sender : '${e.sender} · ${e.where}',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                Text(
                  time,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                MecpCard(
                  message: e.message,
                  textColor: scheme.onSurface,
                  fontSize: 15,
                ),
              ],
            ),
          ),
        );
      },
    );
