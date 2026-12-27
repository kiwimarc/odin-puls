import 'dart:convert';

import 'package:xml/xml.dart';

enum AlarmKind { fire, rescue, pollution, gas, routine, other }

class Alarm {
  const Alarm({
    required this.beredskab,
    required this.station,
    required this.message,
    required this.time,
  });

  final String beredskab;
  final String station;
  final String message;

  /// Null hvis feedet ikke har et tidspunkt, vi kan læse.
  final DateTime? time;

  String get id =>
      '$beredskab|$station|$message|${time?.millisecondsSinceEpoch}';

  String get stationKey => '$beredskab|$station';

  /// De nøgler i [favorites], der dækker alarmens station.
  Set<String> favoriteKeys(Set<String> favorites) {
    final typed = anyBeredskabKey(station).toLowerCase();
    return {
      for (final key in favorites)
        if (key == stationKey ||
            (station.isNotEmpty && key.toLowerCase() == typed))
          key,
    };
  }

  AlarmKind get kind {
    final m = message.toLowerCase();
    if (_routine.hasMatch(m)) return AlarmKind.routine;
    if (m.contains('forurening')) return AlarmKind.pollution;
    if (m.startsWith('gas')) return AlarmKind.gas;
    if (_rescue.hasMatch(m)) return AlarmKind.rescue;
    if (m.contains('brand')) return AlarmKind.fire;
    return AlarmKind.other;
  }

  Map<String, dynamic> toJson() => {
    'b': beredskab,
    's': station,
    'm': message,
    't': time?.millisecondsSinceEpoch,
  };

  factory Alarm.fromJson(Map<String, dynamic> j) => Alarm(
    beredskab: j['b'] as String,
    station: j['s'] as String,
    message: j['m'] as String,
    time: j['t'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['t'] as int),
  );
}

/// Favorit, som brugeren selv har skrevet. Gælder stationsnavnet i alle
/// beredskaber, uanset store og små bogstaver.
String anyBeredskabKey(String station) => '|$station';

final _routine = RegExp(r'eftersyn|forespørgsel|^prøve|^springtæppe|øvelse');
final _rescue = RegExp(r'fuh|^redn|fastklemt|ulykke|^person|elevator|^fly');
final _description = RegExp(
  r'Førstemelding:\s*([\s\S]*?)\s*Station:\s*([\s\S]*)$',
  caseSensitive: false,
);
final _rfc822 = RegExp(
  r'(\d{1,2}) ([A-Za-z]{3})[a-z]* (\d{4}) (\d{1,2}):(\d{2})(?::(\d{2}))?\s*(GMT|UTC|Z|[+-]\d{4})?',
);
final _danish = RegExp(
  r'(\d{1,2})[-./](\d{1,2})[-./](\d{4}) (\d{1,2})[:.](\d{2})(?:[:.](\d{2}))?',
);

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'maj': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'okt': 10,
  'nov': 11,
  'dec': 12,
};

/// Kaster [FormatException], hvis svaret ikke er et RSS-feed.
List<Alarm> parseFeed(List<int> bytes) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(_decode(bytes).trim());
  } on XmlException catch (e) {
    throw FormatException('Ikke gyldig XML: ${e.message}');
  }
  if (doc.findAllElements('channel').isEmpty) {
    throw const FormatException('Svaret er ikke et RSS-feed');
  }

  return [for (final item in doc.findAllElements('item')) _parseItem(item)];
}

Alarm _parseItem(XmlElement item) {
  String text(String tag) => _clean(item.getElement(tag)?.innerText ?? '');

  final description = text('description');
  final match = _description.firstMatch(description);
  final message = match?.group(1) ?? description;

  return Alarm(
    beredskab: text('title'),
    station: match?.group(2) ?? '',
    message: message.isEmpty ? 'Udrykning' : message,
    time: parseTime(text('pubDate')) ?? parseTime(text('comments')),
  );
}

DateTime? parseTime(String value) {
  final r = _rfc822.firstMatch(value);
  if (r != null) {
    final month = _months[r.group(2)!.toLowerCase()];
    if (month == null) return null;
    final parts = [
      for (final i in [3, 1, 4, 5, 6]) int.parse(r.group(i) ?? '0'),
    ];
    final zone = r.group(7);
    // Uden tidszone er tiden dansk lokaltid.
    if (zone == null) {
      return DateTime(parts[0], month, parts[1], parts[2], parts[3], parts[4]);
    }
    var utc = DateTime.utc(
      parts[0],
      month,
      parts[1],
      parts[2],
      parts[3],
      parts[4],
    );
    if (zone.length == 5) {
      final offset = Duration(
        hours: int.parse(zone.substring(1, 3)),
        minutes: int.parse(zone.substring(3)),
      );
      utc = zone.startsWith('+') ? utc.subtract(offset) : utc.add(offset);
    }
    return utc.toLocal();
  }

  final d = _danish.firstMatch(value);
  if (d == null) return null;
  int part(int i) => int.parse(d.group(i) ?? '0');
  return DateTime(part(3), part(2), part(1), part(4), part(5), part(6));
}

String _clean(String s) => s
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _decode(List<int> bytes) {
  final head = latin1.decode(bytes.take(200).toList()).toLowerCase();
  final isLatin = head.contains('iso-8859-1') || head.contains('windows-1252');
  return isLatin
      ? latin1.decode(bytes)
      : utf8.decode(bytes, allowMalformed: true);
}
