import '../../services/api_service.dart';
import '../../domain/repositories/ride_repository.dart';

class RideRepositoryImpl implements RideRepository {
  @override
  Future<List<dynamic>> myRides() => ApiService.myRides();

  @override
  Future<Map<String, dynamic>> estimateRide(
          {required double pickupLat,
          required double pickupLng,
          required double dropLat,
          required double dropLng,
          required String rideType,
          String vehicleCategory = 'sedan'}) =>
      ApiService.estimateRide(
          pickupLat: pickupLat,
          pickupLng: pickupLng,
          dropLat: dropLat,
          dropLng: dropLng,
          rideType: rideType,
          vehicleCategory: vehicleCategory);

  @override
  Future<Map<String, dynamic>> bookRide(
          {required String pickup,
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
          String vehicleCategory = 'sedan'}) =>
      ApiService.bookRide(
          pickup: pickup,
          drop: drop,
          pickupTitle: pickupTitle,
          dropTitle: dropTitle,
          pickupLat: pickupLat,
          pickupLng: pickupLng,
          dropLat: dropLat,
          dropLng: dropLng,
          rideType: rideType,
          fare: fare,
          payment: payment,
          distanceKm: distanceKm,
          durationMinutes: durationMinutes,
          scheduledFor: scheduledFor,
          vehicleCategory: vehicleCategory);

  @override
  Future<Map<String, dynamic>?> rideTracking(String rideId) =>
      ApiService.rideTracking(rideId);

  @override
  Future<Map<String, dynamic>?> rideRoute(String rideId) =>
      ApiService.rideRoute(rideId);

  @override
  Future<Map<String, dynamic>> cancelRide(String rideId) =>
      ApiService.cancelRide(rideId);

  @override
  Future<Map<String, dynamic>> payRide(String rideId) =>
      ApiService.payRide(rideId);

  @override
  Future<Map<String, dynamic>> rateRide(
          String rideId, int rating, String? comment) =>
      ApiService.rateRide(rideId, rating, comment);

  @override
  Future<Map<String, dynamic>> sendSos(String rideId,
          {String? description, double? lat, double? lng}) =>
      ApiService.sendSos(rideId, description: description, lat: lat, lng: lng);

  @override
  Future<Map<String, dynamic>> createShareLink(String rideId) =>
      ApiService.createShareLink(rideId);

  @override
  Future<List<dynamic>> searchPlaces(String query) =>
      ApiService.searchPlaces(query);

  @override
  Future<Map<String, dynamic>?> reverseGeocode(double lat, double lng) =>
      ApiService.reverseGeocode(lat, lng);
}
