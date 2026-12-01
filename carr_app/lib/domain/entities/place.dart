class Place {
  final String title;
  final double lat;
  final double lng;

  Place({required this.title, required this.lat, required this.lng});

  factory Place.fromJson(Map<String, dynamic> json) => Place(
        title: json['title']?.toString() ?? '',
        lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
        lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      );
}
