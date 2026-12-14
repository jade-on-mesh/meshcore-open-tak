// MeshCore Open TAK: MECP messages received in channels and DMs, for the
// team map (pins), the full-screen MAYDAY alarm, and TAK (the gateway and
// the ATAK plugin). The connector adds them as they arrive.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'mecp.dart';

/// One received MECP message.
class MecpEvent {
  /// Unique per message (deduplicates repeats of the same message).
  final String key;

  /// Who sent it (channel sender name, or the DM contact).
  final String sender;

  /// Where it arrived: the channel's name, or the contact for a DM.
  final String where;

  final MecpMessage message;
  final DateTime at;

  /// A MAYDAY that alerted (MECP MAYDAY alerts on, not a drill, not muted).
  bool alarm = false;

  /// The full-screen alarm for it was dismissed.
  bool acknowledged = false;

  MecpEvent({
    required this.key,
    required this.sender,
    required this.where,
    required this.message,
    required this.at,
  });

  MecpPosition? get position => message.position;
}

class MecpFeed extends ChangeNotifier {
  MecpFeed._();
  static final MecpFeed instance = MecpFeed._();

  /// How long a received message stays on the map.
  static const keep = Duration(hours: 24);
  static const _max = 100;

  final List<MecpEvent> _events = [];
  final _added = StreamController<MecpEvent>.broadcast();

  /// Each new message, once (for TAK).
  Stream<MecpEvent> get added => _added.stream;

  /// Messages from the last [keep], oldest first.
  List<MecpEvent> get recent {
    final since = DateTime.now().subtract(keep);
    return [
      for (final e in _events)
        if (e.at.isAfter(since)) e,
    ];
  }

  /// Recent messages with a position (map pins).
  List<MecpEvent> get mapped => [
    for (final e in recent)
      if (e.position != null) e,
  ];

  /// MAYDAYs that alerted and haven't been dismissed, newest first.
  List<MecpEvent> get pendingAlarms => [
    for (final e in recent.reversed)
      if (e.alarm && !e.acknowledged) e,
  ];

  /// Adds a received message; false if it was already here.
  bool add(MecpEvent e) {
    if (_events.any((x) => x.key == e.key)) return false;
    _events.add(e);
    if (_events.length > _max) _events.removeAt(0);
    _added.add(e);
    notifyListeners();
    return true;
  }

  /// Marks the message [key] as a MAYDAY that alerted.
  void raiseAlarm(String key) {
    for (final e in _events) {
      if (e.key == key && !e.alarm) {
        e.alarm = true;
        notifyListeners();
      }
    }
  }

  void acknowledge(MecpEvent e) {
    if (e.acknowledged) return;
    e.acknowledged = true;
    notifyListeners();
  }

  /// Forgets everything (another radio connected; tests).
  @visibleForTesting
  void clear() {
    _events.clear();
    notifyListeners();
  }
}
