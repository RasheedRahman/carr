import '../repositories/ride_repository.dart';

class EstimateRide {
  final RideRepository repo;
  EstimateRide(this.repo);

  Future<Map<String, dynamic>> call(
          {required double pickupLat,
          required double pickupLng,
          required double dropLat,
          required double dropLng,
          required String rideType,
          String vehicleCategory = 'sedan'}) =>
      repo.estimateRide(
          pickupLat: pickupLat,
          pickupLng: pickupLng,
          dropLat: dropLat,
          dropLng: dropLng,
          rideType: rideType,
          vehicleCategory: vehicleCategory);
}

class BookRide {
  final RideRepository repo;
  BookRide(this.repo);

  Future<Map<String, dynamic>> call(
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
      repo.bookRide(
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
}

class MyRides {
  final RideRepository repo;
  MyRides(this.repo);

  Future<List<dynamic>> call() => repo.myRides();
}

class RideTracking {
  final RideRepository repo;
  RideTracking(this.repo);

  Future<Map<String, dynamic>?> call(String rideId) =>
      repo.rideTracking(rideId);
}

class LoadRideRoute {
  final RideRepository repo;
  LoadRideRoute(this.repo);

  Future<Map<String, dynamic>?> call(String rideId) => repo.rideRoute(rideId);
}

class CancelRide {
  final RideRepository repo;
  CancelRide(this.repo);

  Future<Map<String, dynamic>> call(String rideId) => repo.cancelRide(rideId);
}

class PayRide {
  final RideRepository repo;
  PayRide(this.repo);

  Future<Map<String, dynamic>> call(String rideId) => repo.payRide(rideId);
}

class RateRide {
  final RideRepository repo;
  RateRide(this.repo);

  Future<Map<String, dynamic>> call(
          String rideId, int rating, String? comment) =>
      repo.rateRide(rideId, rating, comment);
}

class SendRideSos {
  final RideRepository repo;
  SendRideSos(this.repo);

  Future<Map<String, dynamic>> call(String rideId,
          {String? description, double? lat, double? lng}) =>
      repo.sendSos(rideId, description: description, lat: lat, lng: lng);
}

class CreateRideShareLink {
  final RideRepository repo;
  CreateRideShareLink(this.repo);

  Future<Map<String, dynamic>> call(String rideId) =>
      repo.createShareLink(rideId);
}

class SearchPlaces {
  final RideRepository repo;
  SearchPlaces(this.repo);

  Future<List<dynamic>> call(String query) => repo.searchPlaces(query);
}

class ReverseGeocode {
  final RideRepository repo;
  ReverseGeocode(this.repo);

  Future<Map<String, dynamic>?> call(double lat, double lng) =>
      repo.reverseGeocode(lat, lng);
}
