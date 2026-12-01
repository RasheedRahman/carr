import '../../services/api_service.dart';
import '../../domain/repositories/driver_repository.dart';

class DriverRepositoryImpl implements DriverRepository {
  @override
  Future<List<dynamic>> loadDrivers() async {
    await DriverApiService.loadDriver();
    final driver = DriverApiService.driver;
    return driver == null ? [] : [driver];
  }

  @override
  Future<bool> setAvailability(bool value) =>
      DriverApiService.setAvailability(value);

  @override
  Future<bool> updateLocation(double lat, double lng) =>
      DriverApiService.updateLocation(lat, lng);

  @override
  Future<List<dynamic>> pendingRides() => DriverApiService.pendingRides();

  @override
  Future<String?> acceptRide(String rideId) =>
      DriverApiService.acceptRide(rideId);

  @override
  Future<String?> declineRide(String rideId) =>
      DriverApiService.declineRide(rideId);

  @override
  Future<Map<String, dynamic>> completeRide(String rideId, double fare) =>
      DriverApiService.completeRide(rideId, fare);

  @override
  Future<List<dynamic>> completedRides() => DriverApiService.completedRides();
}
