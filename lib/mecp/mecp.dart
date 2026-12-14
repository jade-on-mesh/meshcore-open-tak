// MECP (Mesh Emergency Communication Protocol) v1.5.0 decoder.
//
// A port of the reference decoder in the MECP repository
// (scripts/check-freetext.mjs, CC0): https://github.com/mecp-org/MECP
// Checked against its conformance vectors (test/mecp/mecp_test.dart).

/// The severity levels, 0 (MAYDAY) to 3 (ROUTINE).
enum MecpSeverity { mayday, urgent, safety, routine }

/// A GPS fix carried in an MECP message.
class MecpPosition {
  final double lat;
  final double lon;
  const MecpPosition(this.lat, this.lon);
}

/// A decoded MECP message: severity, codes, the conventions found in its
/// freetext, and the freetext left over (§6.6 rule 3).
class MecpMessage {
  final int severityLevel;
  final List<String> codes;

  /// The freetext as received.
  final String rawFreetext;

  /// The freetext with every decoded convention removed, spaces collapsed.
  final String freetext;

  final String? appDesignator;
  final MecpPosition? position;

  /// "HH:MM", in the sender's local time (the message carries no zone).
  final String? timestamp;
  final String? language;
  final String? callsign;
  final String? reference;
  final int? pax;

  /// ETA in minutes (only with code R03).
  final int? durationMinutes;

  /// The GPS digits as written, for the canonical form.
  final (String, String)? _gpsDigits;

  const MecpMessage._({
    required this.severityLevel,
    required this.codes,
    required this.rawFreetext,
    required this.freetext,
    this.appDesignator,
    this.position,
    this.timestamp,
    this.language,
    this.callsign,
    this.reference,
    this.pax,
    this.durationMinutes,
    (String, String)? gpsDigits,
  }) : _gpsDigits = gpsDigits;

  MecpSeverity get severity => MecpSeverity.values[severityLevel];

  /// A drill or test (D01): not a real emergency, whatever the severity.
  bool get isDrill => codes.contains('D01');

  /// Every decoded convention value, keyed as in the conformance vectors.
  Map<String, Object> get values => {
    if (appDesignator != null) 'appDesignator': appDesignator!,
    if (position != null) 'gps': {'lat': position!.lat, 'lon': position!.lon},
    if (timestamp != null) 'timestamp': timestamp!,
    if (language != null) 'language': language!,
    if (callsign != null) 'callsign': callsign!,
    if (reference != null) 'reference': reference!,
    if (pax != null) 'pax': pax!,
    if (durationMinutes != null) 'duration': durationMinutes!,
  };

  /// The §6.6 canonical form.
  String get canonical {
    final parts = <String>[
      'MECP/$severityLevel/${([...codes]..sort()).join(' ')}',
      if (appDesignator != null) appDesignator!,
      if (_gpsDigits != null)
        '${_canonicalCoordinate(_gpsDigits.$1)},'
            '${_canonicalCoordinate(_gpsDigits.$2)}',
      if (timestamp != null) '@${timestamp!.replaceAll(':', '')}',
      if (language != null) '@$language',
      if (callsign != null) '~$callsign',
      if (reference != null) '#$reference',
      if (pax != null) '${pax}pax',
      if (durationMinutes != null) _canonicalDuration(durationMinutes!),
      if (freetext.isNotEmpty) freetext,
    ];
    return parts.join(' ');
  }

  /// [text] as an MECP message, or null if it isn't one.
  static MecpMessage? tryParse(String text) => _decode(text);

  /// Whether [text] could be an MECP message (cheap check before parsing).
  static bool looksLike(String text) => text.startsWith('MECP/');
}

// ---------------------------------------------------------------------------
// The decoder. Indices are UTF-16 code units, as in the reference.

/// §6.1 rule 4: the boundary class B.
const String _b =
    '[\\t\\n\\f\\r ,.;:!?\'"()\\[\\]{}'
    '\\u00A0\\u1680\\u2000-\\u200A\\u202F\\u205F\\u3000'
    '\\u060C\\u061B\\u061F\\u06D4'
    '\\u00AB\\u00BB\\u2013\\u2014\\u2018-\\u201D\\u2026'
    '\\u3001\\u3002\\u300C-\\u300F\\u3010\\u3011'
    '\\uFF01\\uFF08\\uFF09\\uFF0C\\uFF0E\\uFF1A\\uFF1B\\uFF1F]';
final RegExp _bOne = RegExp('^$_b\$');

final RegExp _messageRe = RegExp(
  '^MECP/([0-3])/([A-Z][0-9]{2}(?: [A-Z][0-9]{2})*)'
  '(?: ([^ \\t\\n\\f\\r\\u0085\\u2028\\u2029]'
  '(?:[^\\n\\f\\r\\u0085\\u2028\\u2029]*[^ \\t\\n\\f\\r\\u0085\\u2028\\u2029])?))?\$',
);

String _stripLineEnding(String s) {
  if (s.endsWith('\r\n')) return s.substring(0, s.length - 2);
  if (s.endsWith('\n') || s.endsWith('\r')) {
    return s.substring(0, s.length - 1);
  }
  return s;
}

/// One found convention: its match, where its token starts and ends in the
/// freetext, and the start of its first value group.
class _Found {
  final RegExpMatch m;
  final int index; // the match's start in the freetext (incl. boundary)
  final int lo;
  final int hi;

  /// Groups of the convention's own pattern (1-based, as in the reference).
  final List<String?> g;
  _Found(this.m, this.index, this.lo, this.hi, this.g);
}

typedef _Validate =
    bool Function(List<String?> g, int group1Start, String unclaimed);

/// A compiled convention pattern. [prefixGroups] is how many capturing
/// groups precede the reference's group 1 in [pattern] (added so the start of
/// group 1 can be worked out: Dart reports no group offsets).
class _Pat {
  final RegExp re;
  final int prefixGroups;
  final int groups;
  _Pat(String pattern, {this.prefixGroups = 0, required this.groups})
    : re = RegExp('(^|$_b)(?:$pattern)($_b|\$)');
}

/// The first match of [p] in [freetext] that passes [validate] and doesn't
/// overlap a claimed character (rules 5 to 7). Like the reference, it
/// searches the text after each failed match as a new string, so `^` in a
/// pattern means the start of that search.
_Found? _firstValid(
  _Pat p,
  String freetext,
  Set<int> claimed,
  _Validate? validate,
) {
  final unclaimed = String.fromCharCodes([
    for (var i = 0; i < freetext.length; i++)
      claimed.contains(i) ? 0x20 : freetext.codeUnitAt(i),
  ]);
  var pos = 0;
  while (pos <= freetext.length) {
    final slice = freetext.substring(pos);
    final m = p.re.firstMatch(slice);
    if (m == null) return null;
    final abs = pos + m.start;
    final full = m[0]!;
    final leftB = m[1]!;
    final rightB = m[m.groupCount]!;
    var lo = abs;
    var hi = abs + full.length;
    if (full.isNotEmpty && _bOne.hasMatch(full[0])) lo += 1;
    if (hi > lo && _bOne.hasMatch(full[full.length - 1])) hi -= 1;
    final usedRightB = full.isNotEmpty && _bOne.hasMatch(full[full.length - 1]);
    final resume = [
      abs + full.length - (usedRightB ? 1 : 0),
      abs + 1,
    ].reduce((a, b) => a > b ? a : b);

    // Groups of the convention's own pattern, after the boundary group and
    // the helper prefix groups.
    final g = <String?>[full];
    for (var i = 0; i < p.groups; i++) {
      g.add(m[2 + p.prefixGroups + i]);
    }
    var group1Start = abs + leftB.length;
    for (var i = 0; i < p.prefixGroups; i++) {
      group1Start += (m[2 + i] ?? '').length;
    }

    var overlaps = false;
    for (var i = lo; i < hi; i++) {
      if (claimed.contains(i)) {
        overlaps = true;
        break;
      }
    }
    if (overlaps ||
        (validate != null && !validate(g, group1Start, unclaimed))) {
      pos = resume;
      continue;
    }
    assert(rightB.length <= 1);
    return _Found(m, abs, lo, hi, g);
  }
  return null;
}

bool _isDigit(String? c) =>
    c != null &&
    c.isNotEmpty &&
    c.codeUnitAt(0) >= 0x30 &&
    c.codeUnitAt(0) <= 0x39;

String? _at(String s, int i) => i >= 0 && i < s.length ? s[i] : null;

bool _isDecimalFraction(String t, int group1Start) {
  final before = _at(t, group1Start - 1);
  return (before == '.' || before == ',') && _isDigit(_at(t, group1Start - 2));
}

final RegExp _minuteRe = RegExp(r'^[0-5][0-9]$');
final RegExp _hourBeforeRe = RegExp(r'(?:^|[^0-9])([01]?[0-9]|2[0-3])$');

bool _isColonClockMinutes(String t, int group1Start, String digits) {
  if (_at(t, group1Start - 1) != ':') return false;
  if (!_minuteRe.hasMatch(digits)) return false;
  return _hourBeforeRe.hasMatch(t.substring(0, group1Start - 1));
}

String _normaliseReference(String tag) =>
    _asciiLower(tag).replaceAll(RegExp(r'[_-]+'), '-');

String _asciiLower(String s) => String.fromCharCodes(
  s.codeUnits.map((c) => c >= 0x41 && c <= 0x5A ? c + 32 : c),
);

String _asciiUpper(String s) => String.fromCharCodes(
  s.codeUnits.map((c) => c >= 0x61 && c <= 0x7A ? c - 32 : c),
);

final _paxPat = _Pat(
  '(0*)([1-9][0-9]*) ?[Pp][Aa][Xx]',
  prefixGroups: 1,
  groups: 1,
);
final _gpsPat = _Pat(
  r'([+-]?[0-9]+\.[0-9]+), ?([+-]?[0-9]+\.[0-9]+)',
  groups: 2,
);
final _timePat = _Pat('@([01]?[0-9]|2[0-3]):?([0-5][0-9])', groups: 2);
final _langPat = _Pat('@([A-Za-z]{2,3}(?:[-_][A-Za-z0-9]{2,8})*)', groups: 1);
final _callPat = _Pat('~([A-Za-z0-9]+(?:/[A-Za-z0-9]+)*)', groups: 1);
final _refPat = _Pat('#([A-Za-z0-9_-]+)', groups: 1);
final _appPat = _Pat('^([a-z][a-z0-9-]{0,31})', groups: 1);
const _eta = '((?:[Ee][Tt][Aa] ?)?)';
final _durPats = <(String, _Pat)>[
  (
    'hm',
    _Pat(
      '$_eta([0-9]+) ?[Hh] ?([0-9]+) ?[Mm][Ii][Nn]',
      prefixGroups: 1,
      groups: 2,
    ),
  ),
  ('h', _Pat('$_eta([0-9]+) ?[Hh]', prefixGroups: 1, groups: 1)),
  ('min', _Pat('$_eta([0-9]+) ?[Mm][Ii][Nn]', prefixGroups: 1, groups: 1)),
  ('d', _Pat('$_eta([0-9]+) ?[Dd]', prefixGroups: 1, groups: 1)),
  ('bare', _Pat('^$_eta([0-9]+)([.,][0-9]+)?', prefixGroups: 1, groups: 2)),
];

final RegExp _refEncodeRe = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final RegExp _uCodeRe = RegExp(r'^U[0-9]{2}$');

/// A digit string as a number; a run too long for an int counts as huge.
int _num(String digits) => int.tryParse(digits) ?? (1 << 53);

int _minutes(String kind, List<String?> g) {
  final a = _num(g[1]!);
  final b = kind == 'hm' && g.length > 2 && g[2] != null ? _num(g[2]!) : 0;
  return switch (kind) {
    'hm' => a * 60 + b,
    'h' => a * 60,
    'd' => a * 1440,
    _ => a,
  };
}

MecpMessage? _decode(String input) {
  final env = _messageRe.firstMatch(_stripLineEnding(input));
  if (env == null) return null;
  final severity = int.parse(env[1]!);
  final codes = env[2]!.split(' ');
  final t = env[3] ?? '';
  final claimed = <int>{};
  void claim(_Found f) {
    for (var i = f.lo; i < f.hi; i++) {
      claimed.add(i);
    }
  }

  String? app;
  MecpPosition? position;
  (String, String)? gpsDigits;
  String? timestamp, language, callsign, reference;
  int? pax, duration;

  // §6.1 rule 5 order: app designator, GPS, timestamp, language, callsign,
  // reference, person count, duration.
  if (codes.any(_uCodeRe.hasMatch)) {
    final f = _firstValid(_appPat, t, claimed, null);
    if (f != null && f.index == 0) {
      app = f.g[1];
      claim(f);
    }
  }

  final gps = _firstValid(_gpsPat, t, claimed, (g, _, _) {
    final lat = double.tryParse(g[1]!);
    final lon = double.tryParse(g[2]!);
    return lat != null &&
        lon != null &&
        lat.isFinite &&
        lon.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180;
  });
  if (gps != null) {
    position = MecpPosition(double.parse(gps.g[1]!), double.parse(gps.g[2]!));
    gpsDigits = (gps.g[1]!, gps.g[2]!);
    claim(gps);
  }

  final time = _firstValid(_timePat, t, claimed, null);
  if (time != null) {
    timestamp =
        '${int.parse(time.g[1]!).toString().padLeft(2, '0')}:${time.g[2]}';
    claim(time);
  }

  final lang = _firstValid(_langPat, t, claimed, null);
  if (lang != null) {
    language = _asciiLower(lang.g[1]!).replaceAll('_', '-');
    claim(lang);
  }

  final call = _firstValid(
    _callPat,
    t,
    claimed,
    (g, _, _) => g[1]!.length <= 12,
  );
  if (call != null) {
    callsign = _asciiUpper(call.g[1]!);
    claim(call);
  }

  final ref = _firstValid(
    _refPat,
    t,
    claimed,
    (g, _, _) => _refEncodeRe.hasMatch(_normaliseReference(g[1]!)),
  );
  if (ref != null) {
    reference = _normaliseReference(ref.g[1]!);
    claim(ref);
  }

  final p = _firstValid(_paxPat, t, claimed, (g, group1Start, u) {
    // The guards apply to the whole number, leading zeros included.
    var start = group1Start;
    while (_at(u, start - 1) == '0') {
      start -= 1;
    }
    final number = u.substring(start, group1Start + g[1]!.length);
    if (_isDecimalFraction(u, start)) return false;
    if (_isColonClockMinutes(u, start, number)) return false;
    return true;
  });
  if (p != null) {
    pax = _num(p.g[1]!);
    claim(p);
  }

  if (codes.contains('R03')) {
    _Found? best;
    String? bestKind;
    for (final (kind, pat) in _durPats) {
      if (best != null && kind == 'bare') continue;
      final f = _firstValid(pat, t, claimed, (g, group1Start, u) {
        if (_minutes(kind, g) < 1) return false;
        if (_isColonClockMinutes(u, group1Start, g[1]!)) return false;
        if (kind == 'bare') {
          if (g[2] != null) return false;
          final end = group1Start + g[1]!.length;
          final sep = _at(u, end);
          final next = _at(u, end + 1);
          if ((sep == '.' || sep == ',') && _isDigit(next)) return false;
          if (sep == ':' &&
              RegExp(r'^[0-5][0-9]').hasMatch(u.substring(end + 1))) {
            return false;
          }
          return true;
        }
        return !_isDecimalFraction(u, group1Start);
      });
      if (f != null && (best == null || f.index < best.index)) {
        best = f;
        bestKind = kind;
      }
    }
    if (best != null) {
      duration = _minutes(bestKind!, best.g);
      claim(best);
    }
  }

  final rest = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    if (!claimed.contains(i)) rest.writeCharCode(t.codeUnitAt(i));
  }
  final freetext = rest
      .toString()
      .replaceAll(
        RegExp('[\\t \\u00A0\\u1680\\u2000-\\u200A\\u202F\\u205F\\u3000]+'),
        ' ',
      )
      .replaceAll(RegExp(r'^ | $'), '');

  return MecpMessage._(
    severityLevel: severity,
    codes: codes,
    rawFreetext: t,
    freetext: freetext,
    appDesignator: app,
    position: position,
    timestamp: timestamp,
    language: language,
    callsign: callsign,
    reference: reference,
    pax: pax,
    durationMinutes: duration,
    gpsDigits: gpsDigits,
  );
}

String _canonicalDuration(int minutes) {
  if (minutes % 1440 == 0) return '${minutes ~/ 1440}d';
  if (minutes % 60 == 0) return '${minutes ~/ 60}h';
  if (minutes > 60) return '${minutes ~/ 60}h${minutes % 60}min';
  return '${minutes}min';
}

/// §6.6: a coordinate as written, rounded to 6 fractional digits half away
/// from zero; no `+`, no leading zeros, no trailing fractional zeros (one
/// kept), no `-` on a value that rounds to zero.
String _canonicalCoordinate(String digits) {
  var s = digits;
  var negative = false;
  if (s.startsWith('+')) s = s.substring(1);
  if (s.startsWith('-')) {
    negative = true;
    s = s.substring(1);
  }
  final dot = s.indexOf('.');
  var intPart = s.substring(0, dot);
  var frac = s.substring(dot + 1);
  if (frac.length > 6) {
    final roundUp = frac.codeUnitAt(6) >= 0x35;
    frac = frac.substring(0, 6);
    if (roundUp) {
      // Add one in the sixth fractional place, carrying into the integer.
      final all = (intPart + frac).split('').map(int.parse).toList();
      var i = all.length - 1;
      while (i >= 0) {
        if (all[i] == 9) {
          all[i] = 0;
          i--;
        } else {
          all[i]++;
          break;
        }
      }
      var joined = all.join();
      if (i < 0) joined = '1$joined';
      intPart = joined.substring(0, joined.length - 6);
      frac = joined.substring(joined.length - 6);
    }
  }
  intPart = intPart.replaceFirst(RegExp(r'^0+(?=[0-9])'), '');
  if (intPart.isEmpty) intPart = '0';
  frac = frac.replaceFirst(RegExp(r'0+$'), '');
  if (frac.isEmpty) frac = '0';
  final isZero = intPart == '0' && frac == '0';
  return '${negative && !isZero ? '-' : ''}$intPart.$frac';
}
