import '../repositories/driver_repository.dart';

class LoadDriver {
  final DriverRepository repo;
  LoadDriver(this.repo);
  Future<List<dynamic>> call() => repo.loadDrivers();
}

class PendingRides {
  final DriverRepository repo;
  PendingRides(this.repo);
  Future<List<dynamic>> call() => repo.pendingRides();
}

class CompletedRides {
  final DriverRepository repo;
  CompletedRides(this.repo);
  Future<List<dynamic>> call() => repo.completedRides();
}

class ToggleAvailability {
  final DriverRepository repo;
  ToggleAvailability(this.repo);
  Future<bool> call(bool value) => repo.setAvailability(value);
}

class ShareLocation {
  final DriverRepository repo;
  ShareLocation(this.repo);
  Future<bool> call(double lat, double lng) => repo.updateLocation(lat, lng);
}

class AcceptRideUseCase {
  final DriverRepository repo;
  AcceptRideUseCase(this.repo);
  Future<String?> call(String rideId) => repo.acceptRide(rideId);
}

class DeclineRideUseCase {
  final DriverRepository repo;
  DeclineRideUseCase(this.repo);
  Future<String?> call(String rideId) => repo.declineRide(rideId);
}

class CompleteRideUseCase {
  final DriverRepository repo;
  CompleteRideUseCase(this.repo);
  Future<Map<String, dynamic>> call(String rideId, double fare) =>
      repo.completeRide(rideId, fare);
}
