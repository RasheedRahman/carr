class Ride {
  final String rideId;
  final String pickupLocation;
  final String dropLocation;
  final double pickupLat;
  final double pickupLng;
  final double dropLat;
  final double dropLng;
  final String status;
  final double estimatedFare;
  final Map<String, dynamic>? driver;
  final int? etaMinutes;
  final double? distanceRemainingKm;

  Ride({
    required this.rideId,
    required this.pickupLocation,
    required this.dropLocation,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropLat,
    required this.dropLng,
    required this.status,
    required this.estimatedFare,
    this.driver,
    this.etaMinutes,
    this.distanceRemainingKm,
  });

  factory Ride.fromJson(Map<String, dynamic> json) => Ride(
        rideId: json['ride_id']?.toString() ?? '',
        pickupLocation: json['pickup_location']?.toString() ?? '',
        dropLocation: json['drop_location']?.toString() ?? '',
        pickupLat: (json['pickup_lat'] as num?)?.toDouble() ?? 0.0,
        pickupLng: (json['pickup_lng'] as num?)?.toDouble() ?? 0.0,
        dropLat: (json['drop_lat'] as num?)?.toDouble() ?? 0.0,
        dropLng: (json['drop_lng'] as num?)?.toDouble() ?? 0.0,
        status: json['status']?.toString() ?? '',
        estimatedFare: (json['estimated_fare'] as num?)?.toDouble() ?? 0.0,
        driver: json['driver'] is Map
            ? (json['driver'] as Map).cast<String, dynamic>()
            : null,
        etaMinutes: (json['eta_minutes'] as num?)?.toInt(),
        distanceRemainingKm:
            (json['distance_remaining_km'] as num?)?.toDouble(),
      );
}
