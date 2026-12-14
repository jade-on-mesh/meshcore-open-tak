import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_open/mecp/mecp.dart';

/// MECP v1.5.0's conformance vectors (freetext/tests.json in
/// https://github.com/mecp-org/MECP, CC0): what each input decodes to, the
/// freetext left over, and its canonical form.
void main() {
  final cases = (jsonDecode(File('test/mecp/tests.json').readAsStringSync())
          as List)
      .cast<Map<String, dynamic>>();

  test('the vectors are there', () => expect(cases, hasLength(143)));

  for (final c in cases) {
    final title = c['title'] as String;
    final input = c['input'] as String;
    test(title, () {
      final m = MecpMessage.tryParse(input);
      final expectValues = c['expect'] as Map<String, dynamic>?;
      if (expectValues == null) {
        expect(m, isNull, reason: 'not an MECP message');
        return;
      }
      expect(m, isNotNull);
      final want = {
        for (final e in expectValues.entries)
          if (e.value != null) e.key: e.value,
      };
      expect(_plain(m!.values), _plain(want), reason: 'decoded values');
      final message = c['message'] as Map<String, dynamic>;
      expect(m.severityLevel, message['severity']);
      expect(m.codes, message['codes']);
      expect(m.freetext, message['freetext'], reason: 'remaining freetext');
      expect(m.canonical, c['canonical'], reason: 'canonical form');
      // The canonical form is stable.
      expect(MecpMessage.tryParse(m.canonical)!.canonical, m.canonical);
    });
  }

  test('severity, drill and position', () {
    final m = MecpMessage.tryParse(
      'MECP/0/M01 M06 2pax 39.7392,-104.9903',
    )!;
    expect(m.severity, MecpSeverity.mayday);
    expect(m.isDrill, isFalse);
    expect(m.pax, 2);
    expect(m.position!.lat, 39.7392);
    expect(m.position!.lon, -104.9903);
    expect(
      MecpMessage.tryParse('MECP/0/D01 M01 This is a training exercise')!
          .isDrill,
      isTrue,
    );
    expect(MecpMessage.tryParse('hello MECP/0/M01'), isNull);
  });
}

/// JSON-shaped values with numbers compared as doubles (1 == 1.0).
Object? _plain(Object? v) => switch (v) {
  final Map m => {for (final e in m.entries) e.key: _plain(e.value)},
  final num n => n.toDouble(),
  _ => v,
};
