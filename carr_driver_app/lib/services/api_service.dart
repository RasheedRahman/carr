import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ImagePayload {
  final List<int> bytes;
  final String name;
  final String? mimeType;
  const ImagePayload({required this.bytes, required this.name, this.mimeType});

  static String mimeFor(String name) {
    final ext = name.split('.').last.toLowerCase();
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }
}

class DriverApiService {
  /// Where the backend lives. Comes from `--dart-define=API_URL=...` when it is
  /// passed, but can also be changed at runtime from the login screen, because
  /// Android Studio's Run does not forward dart-defines and `localhost` on a
  /// phone points at the phone itself.
  static String baseUrl = const String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://localhost:8000',
  );
  static const String _tokenKey = 'carr_driver_token';
  static const String _baseUrlKey = 'carr_api_base_url';
  static Map<String, dynamic>? driver;
  static String? token;

  static String? get driverId => driver?['id'] as String?;

  static bool _entryComplete(Map<String, dynamic>? entry) {
    if (entry == null) return false;
    for (final field in ['base_fare', 'per_km', 'per_minute', 'surge_max']) {
      final value = double.tryParse(entry[field]?.toString() ?? '') ?? 0;
      if (value <= 0) return false;
    }
    return true;
  }

  static bool _legacyComplete(Map<String, dynamic> data, String prefix) {
    final values = [
      double.tryParse(data['rate_base_fare_$prefix']?.toString() ?? '') ?? 0,
      double.tryParse(data['rate_per_km_$prefix']?.toString() ?? '') ?? 0,
      double.tryParse(data['rate_per_min_$prefix']?.toString() ?? '') ?? 0,
      double.tryParse(data['rate_surge_max_$prefix']?.toString() ?? '') ?? 0,
    ];
    return values.every((v) => v > 0);
  }

  static Future<bool> ratesComplete() async {
    if (token == null) return true;
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/drivers/me/rates'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (res.statusCode != 200) return true;
      final data = (jsonDecode(res.body) as Map).cast<String, dynamic>();
      // Company drivers live off the company card or Carr global rates.
      if (data['rates_editable'] != true) return true;
      final category = (data['vehicle_category'] as String?) ?? 'sedan';
      final card = (data['rate_card'] as Map?)?.cast<String, dynamic>() ?? {};
      bool complete = _entryComplete(
            (card['${category}_local'] as Map?)?.cast<String, dynamic>()) ||
          _legacyComplete(data, 'local');
      if (category != 'bike' && category != 'auto') {
        complete = complete &&
            (_entryComplete(
                    (card['${category}_city_to_city'] as Map?)
                        ?.cast<String, dynamic>()) ||
                _legacyComplete(data, 'city'));
      }
      return complete;
    } catch (_) {
      // Network hiccup: don't block going online.
      return true;
    }
  }

  static String errorDetail(http.Response res, String fallback) =>
      _errorDetail(res, fallback);

  static String _errorDetail(http.Response res, String fallback) {
    try {
      final data = jsonDecode(res.body);
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  static String wsUrl(String path) {
    final wsBase = baseUrl.replaceFirst('http', 'ws');
    return '$wsBase$path';
  }

  static Future<Map<String, dynamic>> uploadImage(ImagePayload payload) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/files/image'),
      )
        ..headers['Authorization'] = 'Bearer ${token ?? ''}'
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            payload.bytes,
            filename: payload.name,
            contentType: MediaType(
              'image',
              (payload.mimeType ?? ImagePayload.mimeFor(payload.name))
                  .split('/')
                  .last,
            ),
          ),
        );
      final streamed = await request.send();
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode == 200) {
        return (jsonDecode(body) as Map).cast<String, dynamic>();
      }
      return {'error': 'Upload failed (${streamed.statusCode})'};
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>> updateProfilePicture(String url) async {
    try {
      final res = await http.patch(
        Uri.parse('$baseUrl/drivers/me'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token'
        },
        body: jsonEncode({'profile_picture_url': url}),
      );
      if (res.statusCode == 200) return {'message': 'Profile updated'};
      return {'error': _errorDetail(res, 'Could not update profile')};
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<void> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      token = prefs.getString(_tokenKey);
      final saved = prefs.getString(_baseUrlKey);
      if (saved != null && saved.isNotEmpty) baseUrl = saved;
    } catch (_) {}
  }

  /// Persists a user-supplied backend address so it survives restarts.
  static Future<void> setBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    baseUrl = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_baseUrlKey, cleaned);
    } catch (_) {}
  }

  static Future<void> loadDriver() async {
    if (token != null && token!.isNotEmpty) {
      await loadDriverFromToken();
      return;
    }
    try {
      final res = await http.get(Uri.parse('$baseUrl/drivers/'));
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        if (list.isNotEmpty) {
          driver = (list.firstWhere((d) => d['is_available'] == true,
                  orElse: () => list.first) as Map)
              .cast<String, dynamic>();
        }
      }
    } catch (_) {}
  }

  static Future<void> setToken(String t) async {
    token = t;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, t);
    } catch (_) {}
  }

  static Future<void> logout() async {
    token = null;
    driver = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
    } catch (_) {}
  }

  static Future<void> loadDriverFromToken() async {
    if (token == null || token!.isEmpty) return;
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/drivers/me'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) {
        driver = (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
    } catch (_) {}
  }

  static Future<bool> setAvailability(bool value) async {
    if (driverId == null) return false;
    try {
      final res = await http.patch(
        Uri.parse(
            '$baseUrl/drivers/$driverId/availability?is_available=$value'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token'
        },
      );
      if (res.statusCode == 200) {
        driver?['is_available'] = value;
        return true;
      }
    } catch (_) {}
    return false;
  }

  static Future<bool> updateLocation(double lat, double lng) async {
    if (driverId == null) return false;
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/drivers/$driverId/location'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token'
        },
        body: jsonEncode({'lat': lat, 'lng': lng}),
      );
      if (res.statusCode == 200) {
        driver?['last_lat'] = lat;
        driver?['last_lng'] = lng;
        return true;
      }
    } catch (_) {}
    return false;
  }

  static Future<Map<String, dynamic>?> rideRoute(String rideId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/rides/$rideId/route'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
    } catch (_) {}
    return null;
  }

  static Future<List<dynamic>> pendingRides() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/rides/pending?driver_id=$driverId'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) return jsonDecode(res.body) as List<dynamic>;
    } catch (_) {}
    return [];
  }

  static Future<String?> declineRide(String rideId) async {
    if (driverId == null) return 'No driver profile found.';
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/decline'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token'
        },
        body: jsonEncode({'driver_id': driverId}),
      );
      if (res.statusCode == 200) return null;
      return _errorDetail(res, 'Could not decline ride (${res.statusCode})');
    } catch (_) {
      return 'Cannot reach server.';
    }
  }

  static Future<String?> acceptRide(String rideId) async {
    if (driverId == null) return 'No driver profile found. Start the backend.';
    try {
      final res = await http.patch(
        Uri.parse('$baseUrl/rides/$rideId/accept?driver_id=$driverId'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) return null;
      return _errorDetail(res, 'Could not accept ride (${res.statusCode})');
    } catch (_) {
      return 'Cannot reach server.';
    }
  }

  static Future<Map<String, dynamic>> startLiveStream(String rideId) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/stream/start'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {
        'error': _errorDetail(
            res, 'Could not start live video (${res.statusCode})')
      };
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<void> stopLiveStream(String rideId) async {
    try {
      await http.post(
        Uri.parse('$baseUrl/rides/$rideId/stream/stop'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
    } catch (_) {}
  }

  static Future<String?> verifyRidePin(String rideId, String pin) async {
    if (driverId == null) return 'No driver profile found.';
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/verify-pin'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token'
        },
        body: jsonEncode({'driver_id': driverId, 'pin': pin}),
      );
      if (res.statusCode == 200) return null;
      return _errorDetail(res, 'Could not start ride (${res.statusCode})');
    } catch (_) {}
    return 'Cannot reach server.';
  }

  static Future<Map<String, dynamic>> completeRide(
      String rideId, double fare) async {
    if (driverId == null) return {'error': 'No driver profile.'};
    try {
      final res = await http.patch(
        Uri.parse(
            '$baseUrl/rides/$rideId/complete?final_fare=$fare&driver_id=$driverId'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {
        'error': _errorDetail(res, 'Could not complete ride (${res.statusCode})')
      };
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<String?> rateCustomer(
      String rideId, int rating, String? comment) async {
    if (driverId == null) return 'No driver profile.';
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/rate-customer'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token'
        },
        body: jsonEncode({
          'rating': rating,
          'comment': comment,
          'driver_id': driverId,
        }),
      );
      if (res.statusCode == 200) return null;
      return 'Could not submit rating (${res.statusCode})';
    } catch (_) {
      return 'Cannot reach server.';
    }
  }

  static Future<List<dynamic>> getBanners() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/banners?audience=driver'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) return jsonDecode(res.body) as List<dynamic>;
    } catch (_) {}
    return [];
  }

  static Future<List<dynamic>> completedRides() async {
    if (driverId == null) return [];
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/drivers/$driverId/rides?status_filter=completed'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) return jsonDecode(res.body) as List<dynamic>;
    } catch (_) {}
    return [];
  }
}
