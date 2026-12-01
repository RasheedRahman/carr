abstract class DriverRepository {
  Future<List<dynamic>> loadDrivers();
  Future<bool> setAvailability(bool value);
  Future<bool> updateLocation(double lat, double lng);
  Future<List<dynamic>> pendingRides();
  Future<String?> acceptRide(String rideId);
  Future<String?> declineRide(String rideId);
  Future<Map<String, dynamic>> completeRide(String rideId, double fare);
  Future<List<dynamic>> completedRides();
}
