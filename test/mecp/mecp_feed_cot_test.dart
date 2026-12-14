import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_open/mecp/mecp.dart';
import 'package:meshcore_open/mecp/mecp_cot.dart';
import 'package:meshcore_open/mecp/mecp_feed.dart';
import 'package:meshcore_open/team/tak/cot.dart';

MecpEvent _event(String text, {String key = 'k1'}) => MecpEvent(
  key: key,
  sender: 'Ev6Super',
  where: '#mediamesh',
  message: MecpMessage.tryParse(text)!,
  at: DateTime(2026, 12, 14, 9),
);

void main() {
  setUp(MecpFeed.instance.clear);

  test('the feed keeps each message once, and pins those with a position', () {
    final feed = MecpFeed.instance;
    final added = <MecpEvent>[];
    final sub = feed.added.listen(added.add);
    final e = _event('MECP/0/M01 2pax 39.7392,-104.9903');
    final now = MecpEvent(
      key: 'k1',
      sender: e.sender,
      where: e.where,
      message: e.message,
      at: DateTime.now(),
    );
    expect(feed.add(now), isTrue);
    expect(feed.add(now), isFalse);
    feed.add(
      MecpEvent(
        key: 'k2',
        sender: 'x',
        where: 'x',
        message: MecpMessage.tryParse('MECP/3/R06')!,
        at: DateTime.now(),
      ),
    );
    expect(feed.recent, hasLength(2));
    expect(feed.mapped, hasLength(1));
    expect(feed.pendingAlarms, isEmpty);
    feed.raiseAlarm('k1');
    expect(feed.pendingAlarms.single.key, 'k1');
    feed.acknowledge(now);
    expect(feed.pendingAlarms, isEmpty);
    return Future<void>.delayed(Duration.zero, () {
      expect(added, hasLength(2));
      return sub.cancel();
    });
  });

  test('CoT: a coloured marker and a GeoChat line', () {
    final e = _event('MECP/0/M01 M06 2pax 39.7392,-104.9903 trail head');
    final xml = mecpCot(e);
    expect(xml, hasLength(2));
    final marker = parseCot(xml[0])!;
    expect(marker.type, 'b-m-p-s-m');
    expect(marker.lat, closeTo(39.7392, 1e-6));
    expect(marker.colorArgb! & 0xFFFFFFFF, 0xFFC62828);
    final chat = parseCot(xml[1])!;
    expect(chat.type, 'b-t-f');
    expect(
      chat.remarks,
      '[#mediamesh] MECP MAYDAY · M01, M06 · 2 pax · '
      '39.73920, -104.99030 · trail head',
    );
  });

  test('CoT: no position, GeoChat only; GeoChat off, nothing', () {
    final e = _event('MECP/2/W01 storm coming');
    expect(mecpCot(e), hasLength(1));
    expect(mecpCot(e, geoChat: false), isEmpty);
  });
}
