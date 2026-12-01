import 'package:flutter/foundation.dart' show debugPrint;
import 'package:geolocator/geolocator.dart';

class LocationService {
  static Future<Position?> currentPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      Position? last;
      try {
        last = await Geolocator.getLastKnownPosition();
      } catch (e) {
        debugPrint('getLastKnownPosition unavailable: $e');
      }
      if (last != null) return last;

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 5),
        ),
      );
    } catch (e) {
      debugPrint('getCurrentPosition failed: $e');
      return null;
    }
  }
}
