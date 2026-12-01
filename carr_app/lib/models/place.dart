class Place {
  final String label;
  final String subtitle;
  final double lat;
  final double lng;

  const Place({
    required this.label,
    required this.subtitle,
    required this.lat,
    required this.lng,
  });

  factory Place.fromJson(Map<String, dynamic> json) => Place(
        label: (json['label'] ?? '').toString(),
        subtitle: (json['subtitle'] ?? '').toString(),
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
      );

  String get title => label.isNotEmpty ? label : subtitle;
  String get description => subtitle.isNotEmpty ? subtitle : label;
  String get fullAddress => subtitle.isNotEmpty ? subtitle : label;
}
