abstract class RideRepository {
  Future<List<dynamic>> myRides();
  Future<Map<String, dynamic>> estimateRide(
      {required double pickupLat,
      required double pickupLng,
      required double dropLat,
      required double dropLng,
       required String rideType,
       String vehicleCategory = 'sedan'});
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
      String vehicleCategory = 'sedan'});
  Future<Map<String, dynamic>?> rideTracking(String rideId);
  Future<Map<String, dynamic>?> rideRoute(String rideId);
  Future<Map<String, dynamic>> cancelRide(String rideId);
  Future<Map<String, dynamic>> payRide(String rideId);
  Future<Map<String, dynamic>> rateRide(
      String rideId, int rating, String? comment);
  Future<Map<String, dynamic>> sendSos(String rideId,
      {String? description, double? lat, double? lng});
  Future<Map<String, dynamic>> createShareLink(String rideId);
  Future<List<dynamic>> searchPlaces(String query);
  Future<Map<String, dynamic>?> reverseGeocode(double lat, double lng);
}
