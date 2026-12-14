// MECP language packs (assets/mecp/, from https://github.com/mecp-org/MECP,
// CC BY 4.0): what each code and severity means, in 21 languages.

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// One language pack: severity names and code meanings.
class MecpCodebook {
  final String language;
  final Map<String, String> _codes;
  final Map<String, String> _severityLocal;
  final Map<String, String> _categories;
  final String unknownCode;

  MecpCodebook._(
    this.language,
    this._codes,
    this._severityLocal,
    this._categories,
    this.unknownCode,
  );

  factory MecpCodebook.fromJson(Map<String, dynamic> j) {
    Map<String, String> strings(Object? m) => {
      for (final e in ((m as Map?) ?? const {}).entries)
        '${e.key}': e.value is Map
            ? '${(e.value as Map)['local'] ?? (e.value as Map)['name']}'
            : '${e.value}',
    };
    return MecpCodebook._(
      '${j['language']}',
      strings(j['codes']),
      strings(j['severities']),
      strings(j['categories']),
      '${(j['ui'] as Map?)?['unknown_code'] ?? 'Unknown code'}',
    );
  }

  /// What [code] means, or null for a code this pack doesn't know (a newer
  /// code, or Private Use `U..`).
  String? meaning(String code) => _codes[code];

  /// The severity's short name ("MAYDAY").
  String severityName(int level) => _severityLocal['$level'] ?? '$level';

  /// The category a code belongs to ("Medical").
  String? category(String code) =>
      code.isEmpty ? null : _categories[code.substring(0, 1)];

  static const _packs = {
    'cs',
    'de',
    'el',
    'en',
    'es',
    'fa',
    'fr',
    'it',
    'ja',
    'nl',
    'no',
    'pl',
    'pt',
    'ru',
    'sk',
    'sr',
    'sv',
    'tr',
    'uk',
    'zh-cn',
    'zh-tw',
  };

  /// The pack for an app locale ("de", "pt_PT", "zh"), English if there is
  /// none.
  static String packFor(String languageCode, [String? countryOrScript]) {
    final lang = languageCode.toLowerCase();
    if (lang == 'zh') {
      final c = (countryOrScript ?? '').toLowerCase();
      return c == 'tw' || c == 'hk' || c == 'hant' ? 'zh-tw' : 'zh-cn';
    }
    if (lang == 'nb' || lang == 'nn') return 'no';
    return _packs.contains(lang) ? lang : 'en';
  }

  static final Map<String, MecpCodebook> _loaded = {};
  static final Map<String, Future<MecpCodebook>> _loading = {};

  /// The pack [pack] if already loaded.
  static MecpCodebook? cached(String pack) => _loaded[pack];

  /// Loads pack [pack] (once).
  static Future<MecpCodebook> load(String pack) {
    final have = _loaded[pack];
    if (have != null) return Future.value(have);
    return _loading[pack] ??= rootBundle
        .loadString('assets/mecp/$pack.json')
        .then(
          (s) => _loaded[pack] = MecpCodebook.fromJson(
            jsonDecode(s) as Map<String, dynamic>,
          ),
        );
  }
}
