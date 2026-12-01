class Driver {
  final String id;
  final String name;
  final String? phone;
  final bool isAvailable;
  final double? lastLat;
  final double? lastLng;
  final String? vehicleType;
  final String? vehicleNumber;
  final double? rating;

  Driver(
      {required this.id,
      required this.name,
      this.phone,
      this.isAvailable = false,
      this.lastLat,
      this.lastLng,
      this.vehicleType,
      this.vehicleNumber,
      this.rating});

  factory Driver.fromJson(Map<String, dynamic> json) => Driver(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        phone: json['phone']?.toString(),
        isAvailable: json['is_available'] == true,
        lastLat: (json['last_lat'] as num?)?.toDouble(),
        lastLng: (json['last_lng'] as num?)?.toDouble(),
        vehicleType: json['vehicle_type']?.toString(),
        vehicleNumber: json['vehicle_number']?.toString(),
        rating: (json['rating'] as num?)?.toDouble(),
      );
}
