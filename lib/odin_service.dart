import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'alarm.dart';

class OdinService {
  OdinService({http.Client? client}) : _client = client ?? http.Client();

  /// Skal være http, ikke https. beredskabsID=0000 er hele landet.
  static final feedUrl = Uri.parse(
    'http://www.odin.dk/RSS/RSS.aspx?beredskabsID=0000',
  );

  static const _alarmsKey = 'alarms';
  static const _updatedKey = 'updated';
  static const _favoritesKey = 'favorites';
  static const _hideRoutineKey = 'hideRoutine';
  static const _onlyFavoritesKey = 'onlyFavorites';

  /// Feedet har kun de seneste 20, så vi gemmer selv lidt historik.
  static const _maxStored = 300;

  final http.Client _client;

  Future<List<Alarm>> fetch() async {
    final response = await _client
        .get(feedUrl)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', feedUrl);
    }
    return parseFeed(response.bodyBytes);
  }

  static List<Alarm> merge(List<Alarm> fresh, List<Alarm> stored) {
    final byId = {
      for (final a in [...stored, ...fresh]) a.id: a,
    };
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final all = byId.values.toList()
      ..sort((a, b) => (b.time ?? epoch).compareTo(a.time ?? epoch));
    return all.take(_maxStored).toList();
  }

  Future<({List<Alarm> alarms, DateTime? updated})> loadStored() async {
    final prefs = await SharedPreferences.getInstance();
    final updated = prefs.getInt(_updatedKey);
    final raw = prefs.getString(_alarmsKey);
    return (
      alarms: [
        if (raw != null)
          for (final j in jsonDecode(raw) as List)
            Alarm.fromJson(j as Map<String, dynamic>),
      ],
      updated: updated == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(updated),
    );
  }

  Future<void> store(List<Alarm> alarms, DateTime updated) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _alarmsKey,
      jsonEncode([for (final a in alarms) a.toJson()]),
    );
    await prefs.setInt(_updatedKey, updated.millisecondsSinceEpoch);
  }

  Future<({Set<String> favorites, bool hideRoutine, bool onlyFavorites})>
  loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      favorites: (prefs.getStringList(_favoritesKey) ?? []).toSet(),
      hideRoutine: prefs.getBool(_hideRoutineKey) ?? false,
      onlyFavorites: prefs.getBool(_onlyFavoritesKey) ?? false,
    );
  }

  Future<void> saveSettings({
    required Set<String> favorites,
    required bool hideRoutine,
    required bool onlyFavorites,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoritesKey, favorites.toList());
    await prefs.setBool(_hideRoutineKey, hideRoutine);
    await prefs.setBool(_onlyFavoritesKey, onlyFavorites);
  }
}
