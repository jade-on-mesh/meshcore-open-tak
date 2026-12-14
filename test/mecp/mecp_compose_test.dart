import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_open/mecp/mecp.dart';
import 'package:meshcore_open/mecp/mecp_compose.dart';

void main() {
  test('an SOS with a position decodes as a MAYDAY at that position', () {
    final line = mecpSosLine(
      lat: 47.6062,
      lon: -122.3321,
      callsign: 'Jade T1000',
      note: 'twisted ankle\non the trail',
    );
    expect(
      line,
      'MECP/0/C01 P05 47.60620,-122.33210 ~JADET1000 twisted ankle on the trail',
    );
    final m = MecpMessage.tryParse(line)!;
    expect(m.severity, MecpSeverity.mayday);
    expect(m.codes, ['C01', 'P05']);
    expect(m.position!.lat, 47.6062);
    expect(m.position!.lon, -122.3321);
    expect(m.callsign, 'JADET1000');
    expect(m.freetext, 'twisted ankle on the trail');
  });

  test('no position, no callsign', () {
    expect(mecpSosLine(callsign: '🏳️‍⚧️'), 'MECP/0/C01');
    expect(MecpMessage.tryParse(mecpSosLine())!.codes, ['C01']);
  });

  test('fits the byte limit without splitting a character', () {
    final line = mecpSosLine(
      lat: 1,
      lon: 2,
      callsign: 'A',
      note: 'é' * 300,
      maxBytes: 120,
    );
    expect(utf8.encode(line).length, lessThanOrEqualTo(120));
    expect(MecpMessage.tryParse(line), isNotNull);
  });

  test('callsigns: letters, digits and slashes, at most 12', () {
    expect(mecpCallsign('oe7abc/p'), 'OE7ABC/P');
    expect(mecpCallsign('A very long callsign'), 'AVERYLONGCAL');
    expect(mecpCallsign('///'), isNull);
  });

  test('the all-clear', () {
    final m = MecpMessage.tryParse(mecpAllClearLine(callsign: 'Jade'))!;
    expect(m.severity, MecpSeverity.routine);
    expect(m.codes, ['R07']);
    expect(m.callsign, 'JADE');
  });
}
