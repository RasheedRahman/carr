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

class ApiService {
  /// Where the backend lives. Comes from `--dart-define=API_URL=...` when it is
  /// passed, but can also be changed at runtime from the login screen, because
  /// Android Studio's Run does not forward dart-defines and `localhost` on a
  /// phone points at the phone itself.
  static String baseUrl = const String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://localhost:8000',
  );
  static const String _baseUrlKey = 'carr_api_base_url';
  static String? token;
  static Map<String, dynamic>? currentCustomer;
  static const String _tokenKey = 'carr_token';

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

  static Future<void> _persistToken(String? value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value == null) {
        await prefs.remove(_tokenKey);
      } else {
        await prefs.setString(_tokenKey, value);
      }
    } catch (_) {}
  }

  static String _errorDetail(http.Response res, String fallback) {
    try {
      final data = jsonDecode(res.body);
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static String wsUrl(String path) {
    final wsBase = baseUrl.replaceFirst('http', 'ws');
    return '$wsBase$path';
  }

  static Future<String?> login(String email, String password) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/auth/token'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'username': email, 'password': password},
      );
      if (res.statusCode == 200) {
        token = jsonDecode(res.body)['access_token'] as String;
        await _persistToken(token);
        await fetchMe();
        return null;
      }
      return 'Invalid email or password';
    } catch (e) {
      return 'Cannot reach server. Is the backend running?';
    }
  }

  static Future<String?> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    ImagePayload? profilePicture,
  }) async {
    try {
      if (profilePicture != null) {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse('$baseUrl/auth/register/customer'),
        )
          ..fields['name'] = name
          ..fields['email'] = email
          ..fields['phone'] = phone
          ..fields['password'] = password
          ..files.add(
            http.MultipartFile.fromBytes(
              'profile_picture',
              profilePicture.bytes,
              filename: profilePicture.name,
              contentType: MediaType(
                'image',
                (profilePicture.mimeType ??
                        ImagePayload.mimeFor(profilePicture.name))
                    .split('/')
                    .last,
              ),
            ),
          );
        final streamed = await request.send();
        if (streamed.statusCode == 200) {
          return await login(email, password);
        }
        final body = await streamed.stream.bytesToString();
        return _errorDetail(
          http.Response(body, streamed.statusCode),
          'Registration failed',
        );
      }
      final res = await http.post(
        Uri.parse('$baseUrl/auth/register/customer'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'email': email,
          'phone': phone,
          'password': password
        }),
      );
      if (res.statusCode == 200) {
        return await login(email, password);
      }
      return _errorDetail(res, 'Registration failed');
    } catch (e) {
      return 'Cannot reach server. Is the backend running?';
    }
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
      return {
        'error': _errorDetail(
            http.Response(body, streamed.statusCode), 'Upload failed')
      };
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>> updateProfilePicture(String url) async {
    try {
      final uri = Uri.parse('$baseUrl/customers/me').replace(
        queryParameters: {'profile_picture_url': url},
      );
      final res = await http.patch(uri, headers: _headers);
      if (res.statusCode == 200) return {'message': 'Profile updated'};
      return {
        'error': _errorDetail(res, 'Could not update profile picture'),
      };
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<void> fetchMe() async {
    try {
      final res =
          await http.get(Uri.parse('$baseUrl/customers/me'), headers: _headers);
      if (res.statusCode == 200) {
        currentCustomer = jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
  }

  static Future<List<dynamic>> searchPlaces(String query) async {
    try {
      final res = await http.get(
        Uri.parse(
            '$baseUrl/places/search?q=${Uri.encodeQueryComponent(query)}'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body)['results'] as List<dynamic>?) ?? [];
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>?> reverseGeocode(
      double lat, double lng) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/places/reverse?lat=$lat&lng=$lng'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> estimateRide({
    required double pickupLat,
    required double pickupLng,
    required double dropLat,
    required double dropLng,
    required String rideType,
    String vehicleCategory = 'sedan',
  }) async {
    try {
      final res = await http.get(
        Uri.parse(
          '$baseUrl/rides/estimate?pickup_lat=$pickupLat&pickup_lng=$pickupLng'
          '&drop_lat=$dropLat&drop_lng=$dropLng&ride_type=$rideType'
          '&vehicle_category=$vehicleCategory',
        ),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {'error': 'Could not estimate fare (${res.statusCode})'};
    } catch (_) {
      return {'error': 'Cannot reach server. Is the backend running?'};
    }
  }

  static Future<Map<String, dynamic>> nearbyDrivers({
    required double pickupLat,
    required double pickupLng,
    required double dropLat,
    required double dropLng,
    required String rideType,
    String vehicleCategory = 'sedan',
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/drivers/nearby').replace(
        queryParameters: {
          'pickup_lat': '$pickupLat',
          'pickup_lng': '$pickupLng',
          'drop_lat': '$dropLat',
          'drop_lng': '$dropLng',
          'ride_type': rideType,
          'vehicle_category': vehicleCategory,
        },
      );
      final res = await http.get(uri, headers: _headers);
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {
        'error':
            _errorDetail(res, 'Could not find drivers (${res.statusCode})'),
      };
    } catch (_) {
      return {'error': 'Cannot reach server. Is the backend running?'};
    }
  }

  static Future<Map<String, dynamic>> bookRide({
    required String pickup,
    required String drop,
    String? pickupTitle,
    String? dropTitle,
    required double pickupLat,
    required double pickupLng,
    required double dropLat,
    required double dropLng,
    required String rideType,
    required double fare,
    required String payment,
    double? distanceKm,
    int? durationMinutes,
    DateTime? scheduledFor,
    String? targetDriverId,
    double? offeredFare,
    bool autoMatch = false,
    String vehicleCategory = 'sedan',
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/'),
        headers: _headers,
        body: jsonEncode({
          'pickup_location': pickup,
          'drop_location': drop,
          if (pickupTitle != null) 'pickup_title': pickupTitle,
          if (dropTitle != null) 'drop_title': dropTitle,
          'pickup_lat': pickupLat,
          'pickup_lng': pickupLng,
          'drop_lat': dropLat,
          'drop_lng': dropLng,
          'ride_type': rideType,
          'vehicle_category': vehicleCategory,
          'estimated_fare': fare,
          'distance_km': distanceKm,
          'duration_minutes': durationMinutes,
          'payment_method': payment,
          if (scheduledFor != null)
            'scheduled_for': scheduledFor.toUtc().toIso8601String(),
          if (targetDriverId != null) 'target_driver_id': targetDriverId,
          if (offeredFare != null) 'offered_fare': offeredFare,
          if (autoMatch) 'auto_match': true,
        }),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return data;
      }
      if (res.statusCode == 401) {
        return {'error': 'Session expired. Sign in again.'};
      }
      return {
        'error': _errorDetail(res, 'Booking failed (${res.statusCode})'),
      };
    } catch (e) {
      return {'error': 'Cannot reach server. Is the backend running?'};
    }
  }

  static Future<Map<String, dynamic>?> rideTracking(String rideId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/rides/$rideId/tracking'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> rideRoute(String rideId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/rides/$rideId/route'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> payRide(String rideId) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/pay'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {
        'error': _errorDetail(res, 'Payment failed (${res.statusCode})'),
      };
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>> cancelRide(String rideId) async {
    try {
      final res = await http.patch(
        Uri.parse('$baseUrl/rides/$rideId/cancel?reason=Customer cancelled'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {
        'error': _errorDetail(res, 'Could not cancel ride (${res.statusCode})'),
      };
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>> rateRide(
    String rideId,
    int rating,
    String? comment,
  ) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/rate'),
        headers: _headers,
        body: jsonEncode({
          'rating': rating,
          if (comment != null && comment.trim().isNotEmpty)
            'comment': comment.trim(),
        }),
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {'error': 'Could not submit rating (${res.statusCode})'};
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>> sendSos(
    String rideId, {
    String? description,
    double? lat,
    double? lng,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/sos'),
        headers: _headers,
        body: jsonEncode({
          'type': 'sos',
          if (description != null && description.trim().isNotEmpty)
            'description': description.trim(),
          if (lat != null) 'lat': lat,
          if (lng != null) 'lng': lng,
        }),
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {'error': 'Could not send SOS (${res.statusCode})'};
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  /// Reports a sensor-suspected crash. The backend records one accident
  /// incident per ride, so calling this twice is harmless.
  static Future<Map<String, dynamic>> reportAccident(
    String rideId, {
    double? lat,
    double? lng,
    double? speedBeforeKmh,
    double? speedAfterKmh,
    double? impactG,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/accident'),
        headers: _headers,
        body: jsonEncode({
          if (lat != null) 'lat': lat,
          if (lng != null) 'lng': lng,
          if (speedBeforeKmh != null) 'speed_before_kmh': speedBeforeKmh,
          if (speedAfterKmh != null) 'speed_after_kmh': speedAfterKmh,
          if (impactG != null) 'impact_g': impactG,
        }),
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {'error': 'Could not send alert (${res.statusCode})'};
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>> rideStream(String rideId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/rides/$rideId/stream'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {
        'error': _errorDetail(res, 'Live video unavailable (${res.statusCode})')
      };
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>> createShareLink(String rideId) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/rides/$rideId/share'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
      return {'error': 'Could not create share link (${res.statusCode})'};
    } catch (_) {
      return {'error': 'Cannot reach server.'};
    }
  }

  static Future<Map<String, dynamic>?> wallet() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/customers/me/wallet'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map).cast<String, dynamic>();
      }
    } catch (_) {}
    return null;
  }

  static Future<List<dynamic>> drivers() async {
    try {
      final res =
          await http.get(Uri.parse('$baseUrl/drivers/'), headers: _headers);
      if (res.statusCode == 200) return jsonDecode(res.body) as List<dynamic>;
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<List<dynamic>> getBanners() async {
    try {
      final res = await http.get(
          Uri.parse('$baseUrl/banners?audience=customer'),
          headers: _headers);
      if (res.statusCode == 200) return jsonDecode(res.body) as List<dynamic>;
    } catch (_) {}
    return [];
  }

  static Future<List<dynamic>> myRides() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/rides/my-rides'),
          headers: _headers);
      if (res.statusCode == 200) return jsonDecode(res.body) as List<dynamic>;
      return [];
    } catch (_) {
      return [];
    }
  }

  static void logout() {
    token = null;
    currentCustomer = null;
    _persistToken(null);
  }
}
