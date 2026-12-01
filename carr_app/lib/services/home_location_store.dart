import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/place.dart';

class HomeLocationStore {
  static const _homeKey = 'carr_home_location';
  static const _recentsKey = 'carr_recent_locations';

  static Future<Place?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_homeKey);
      if (raw == null) return null;
      return Place.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(Place place) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_homeKey, jsonEncode(_toJson(place)));
    final recentItems = await recents();
    final merged = [
      place,
      ...recentItems.where((p) => p.title != place.title),
    ].take(5).toList();
    await prefs.setString(
      _recentsKey,
      jsonEncode(merged.map(_toJson).toList()),
    );
  }

  static Future<List<Place>> recents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_recentsKey);
      if (raw == null) return [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => Place.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Map<String, dynamic> _toJson(Place place) => {
        'label': place.label,
        'subtitle': place.subtitle,
        'lat': place.lat,
        'lng': place.lng,
      };
}
